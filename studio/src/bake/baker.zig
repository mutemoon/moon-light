//! High-to-Low Poly Character Baker:
//!   ANSUR II CharSpec -> L1 Bones -> L2 Muscles -> L3 Fat -> L5 XPBD Skin Wrap (LOD2)
//!   -> High-res Normal/FaceProxy/CavityAO/Edge baking onto Low-poly topology
//!   -> A-Pose -> Game Hanging Bind Pose -> Guofeng Hair + Garments + Weapon -> `sk.Vertex` blob.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const ansur = @import("../core/ansur2.zig");
const qm = @import("../core/quadmesh.zig");
const subdiv = @import("../core/subdiv.zig");
const jobs = @import("../core/jobs.zig");
const body = @import("../skin/body.zig");
const head = @import("../skin/head.zig");
const skin_wrap = @import("../skin/wrap.zig");
const anat_sys = @import("../anatomy/system.zig");
const anat_bones = @import("../anatomy/bones/mod.zig");
const anat_muscles = @import("../anatomy/muscles/mod.zig");
const anat_tissues = @import("../anatomy/tissues/mod.zig");
const ba = @import("../anatomy/anchors.zig");
const pose_mod = @import("../anatomy/pose.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const hair_gf = @import("hair_guofeng.zig");
const garment = @import("garment.zig");
const weapons = @import("weapons.zig");
const modular_bodies = @import("modular_bodies.zig");

const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const BakeMesh = mu.BakeMesh;

pub const BakedOutput = struct {
    verts: []hs.BakeVertex,
    indices: []u32,
};

const BakedAttr = struct {
    pos: Vec3,
    n: Vec3,
    ao: f32,
    edge: f32,
};

fn safeNorm(v: Vec3, fallback: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-10) v.mul(1.0 / @sqrt(l2)) else fallback;
}

fn transformPt(m: Mat4, p: Vec3) Vec3 {
    const r = m.apply(p);
    return Vec3.init(r[0], r[1], r[2]);
}

fn transformDir(m: Mat4, d: Vec3) Vec3 {
    return safeNorm(Vec3.init(
        m.m[0] * d.x + m.m[4] * d.y + m.m[8] * d.z,
        m.m[1] * d.x + m.m[5] * d.y + m.m[9] * d.z,
        m.m[2] * d.x + m.m[6] * d.y + m.m[10] * d.z,
    ), Vec3.init(0, 1, 0));
}

const PreparedBody = struct {
    sp: spec.CharSpec,
    base: qm.QuadMesh,
    lod1: qm.QuadMesh,
    attrs: []BakedAttr,
    hr: hs.HangRig,

    fn deinit(self: *PreparedBody, gpa: std.mem.Allocator) void {
        gpa.free(self.attrs);
        self.lod1.deinit();
        self.base.deinit();
    }
};

fn prepareBody(gpa: std.mem.Allocator, ap: anytype, rig_height: f32) !PreparedBody {
    const sp = ansur.deriveFromParams(ap);

    // 1. Build manifold base cage + LOD1 + LOD2 (subdiv preserves 0..nv and 0..nv1 vertex indices 1:1!)
    var base = qm.QuadMesh.init(gpa);
    errdefer base.deinit();
    const bres = try body.buildBody(&base, sp);
    try head.buildHead(&base, sp, bres.neck_ring);

    var lod1 = try subdiv.subdivide(gpa, &base, 1);
    errdefer lod1.deinit();
    var lod2 = try subdiv.subdivide(gpa, &lod1, 1);
    defer lod2.deinit();

    // 2. Build Studio A-pose L1-L3 anatomy & run XPBD zero-penetration wrap on LOD2
    var dummy = qm.QuadMesh.init(gpa);
    defer dummy.deinit();
    const pr = pose_mod.applyPose(&dummy, sp, .a_pose);
    const atlas = ansur.LandmarkAtlas.init(sp, pr, pr.y_shift);

    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    var anchors: ba.OsteoAnchors = undefined;
    try anat_bones.buildDetailedSkeleton(&bones_mesh, &anat, &atlas, .all, &anchors);

    var snapper = try ba.BoneCortexSnapper.init(gpa, &bones_mesh);
    defer snapper.deinit();
    var muscles_mesh = qm.QuadMesh.init(gpa);
    defer muscles_mesh.deinit();
    _ = try anat_muscles.buildDetailedMuscles(&muscles_mesh, &anat, &atlas, &anchors, &snapper, .all);

    var surf_snapper = try ba.TissueSurfaceSnapper.init(gpa, &bones_mesh, &muscles_mesh);
    defer surf_snapper.deinit();
    try anat_tissues.buildFatAndVesselsAttached(&anat, &atlas, &anchors, &surf_snapper, null);

    var fat_mesh = qm.QuadMesh.init(gpa);
    defer fat_mesh.deinit();
    try anat.meshLayers(&fat_mesh, .{ .bone = false, .muscle = false, .fat = true, .vessel = false }, false);

    var grid = try anat.buildTissueGrid(true);
    defer grid.deinit();
    _ = try skin_wrap.shrinkWrapToAnatomyEx(gpa, &lod2, &bones_mesh, &muscles_mesh, &fat_mesh, &grid, sp, .{
        .prebuilt_bvh = &surf_snapper.bvh,
        .full_audit = false,
        .substeps = 12,
        .polish_rounds = 3,
    });

    // 3. Bake smooth normals, facial proxy normals, cavity AO & edge curvature on high-res LOD2
    const attrs = try bakeHighResAttrs(gpa, &lod2, sp, pr);
    errdefer gpa.free(attrs);

    // 4. Compute A-pose -> Game hanging bind pose skinning transform
    var hr = hs.HangRig.build(sp, rig_height);
    var min_y: f32 = 999.0;
    for (0..lod2.verts.items.len) |vi| {
        const v = lod2.verts.items[vi];
        const p_hang = skinPoint(&hr, v, attrs[vi].pos);
        if (p_hang.y < min_y) min_y = p_hang.y;
    }
    if (min_y < 900.0 and @abs(min_y) < 0.05) {
        hr = hr.withGround(min_y);
    }

    return .{ .sp = sp, .base = base, .lod1 = lod1, .attrs = attrs, .hr = hr };
}

/// Evaluates Studio A-Pose anatomy once, wraps LOD2 skin, bakes smooth/proxy normals + cavity AO + curvature,
/// transforms into Game hanging bind pose, and emits BOTH LOD0 (close-up) and LOD1 (gameplay) with Guofeng hair, garments & weapon.
pub fn bakeHeroPair(gpa: std.mem.Allocator, id: hs.HeroId) ![2]BakedOutput {
    const prof = hs.profileOf(id);
    var prep = try prepareBody(gpa, prof.params, prof.rig_height);
    defer prep.deinit(gpa);

    const pivots = hs.computeGamePivots(id);
    var pair: [2]BakedOutput = undefined;
    for (0..2) |li| {
        const lod_level: u8 = @intCast(li);
        var out = BakeMesh.init(gpa);
        errdefer out.deinit();

        const target_body = if (lod_level == 0) &prep.lod1 else &prep.base;
        try emitBakedSkin(&out, target_body, prep.attrs, prof, prep.sp, &prep.hr, lod_level == 1);
        if (lod_level == 1) {
            try emitBakedEyes(&out, &prep.lod1, prep.attrs, prof, &prep.hr);
        }
        try hair_gf.buildHair(&out, prof, prep.sp, prep.hr);
        try garment.buildGarments(&out, prof, prep.sp, prep.hr, lod_level);
        try weapons.buildWeapon(&out, prof, pivots);

        pair[li] = .{
            .verts = try out.verts.toOwnedSlice(gpa),
            .indices = try out.indices.toOwnedSlice(gpa),
        };
    }
    return pair;
}

/// Bakes a weaponless, hairless modular base body archetype with GPU `pal_slot` tags for 160-hero customization.
pub fn bakeModularBody(gpa: std.mem.Allocator, arch: hs.BodyArchetype) ![2]BakedOutput {
    const prof = hs.archetypeProfile(arch);
    var prep = try prepareBody(gpa, prof.params, prof.rig_height);
    defer prep.deinit(gpa);

    var pair: [2]BakedOutput = undefined;
    for (0..2) |li| {
        const lod_level: u8 = @intCast(li);
        var out = BakeMesh.init(gpa);
        errdefer out.deinit();

        const target_body = if (lod_level == 0) &prep.lod1 else &prep.base;
        try emitModularSkin(&out, target_body, prep.attrs, arch, prof, prep.sp, &prep.hr, lod_level == 1);
        if (lod_level == 1) {
            try emitModularEyes(&out, &prep.lod1, prep.attrs, prof, &prep.hr);
        }
        try modular_bodies.buildArchetypeOutfit(&out, arch, prep.sp, prep.hr, lod_level);

        pair[li] = .{
            .verts = try out.verts.toOwnedSlice(gpa),
            .indices = try out.indices.toOwnedSlice(gpa),
        };
    }
    return pair;
}

pub fn bakeHero(gpa: std.mem.Allocator, id: hs.HeroId, lod_level: u8) !BakedOutput {
    const pair = try bakeHeroPair(gpa, id);
    const keep: usize = if (lod_level == 0) 0 else 1;
    const drop: usize = 1 - keep;
    gpa.free(pair[drop].verts);
    gpa.free(pair[drop].indices);
    return pair[keep];
}

fn bakeHighResAttrs(gpa: std.mem.Allocator, mesh: *const qm.QuadMesh, sp: spec.CharSpec, pr: pose_mod.PoseResult) ![]BakedAttr {
    const nv = mesh.verts.items.len;
    const geo_n = try gpa.alloc(Vec3, nv);
    defer gpa.free(geo_n);
    @memset(geo_n, Vec3{});

    const nbr_sum = try gpa.alloc(Vec3, nv);
    defer gpa.free(nbr_sum);
    @memset(nbr_sum, Vec3{});
    const nbr_cnt = try gpa.alloc(f32, nv);
    defer gpa.free(nbr_cnt);
    @memset(nbr_cnt, 0);

    // Track primary region per vertex for facial proxy normal smoothing
    const vert_reg = try gpa.alloc(spec.Region, nv);
    defer gpa.free(vert_reg);
    @memset(vert_reg, .body_skin);

    for (mesh.quads.items) |q| {
        const p0 = mesh.verts.items[q.v[0]].pos;
        const p1 = mesh.verts.items[q.v[1]].pos;
        const p2 = mesh.verts.items[q.v[2]].pos;
        const p3 = mesh.verts.items[q.v[3]].pos;
        const n = p1.sub(p0).cross(p2.sub(p0)).add(p2.sub(p0).cross(p3.sub(p0)));
        for (0..4) |i| {
            const vi = q.v[i];
            const vn = q.v[(i + 1) % 4];
            geo_n[vi] = geo_n[vi].add(n);
            nbr_sum[vi] = nbr_sum[vi].add(mesh.verts.items[vn].pos);
            nbr_cnt[vi] += 1.0;
            nbr_sum[vn] = nbr_sum[vn].add(mesh.verts.items[vi].pos);
            nbr_cnt[vn] += 1.0;
            if (q.region != .body_skin) vert_reg[vi] = q.region;
        }
    }

    const attrs = try gpa.alloc(BakedAttr, nv);
    const proxy_center = pr.head_center.sub(pr.head_fwd.mul(0.028)).add(pr.head_up.mul(0.008));

    const Ctx = struct {
        verts: []const qm.Vertex,
        geo_n: []const Vec3,
        nbr_sum: []const Vec3,
        nbr_cnt: []const f32,
        reg: []const spec.Region,
        out: []BakedAttr,
        sp: spec.CharSpec,
        proxy_center: Vec3,
        head_fwd: Vec3,
    };
    var ctx: Ctx = .{
        .verts = mesh.verts.items,
        .geo_n = geo_n,
        .nbr_sum = nbr_sum,
        .nbr_cnt = nbr_cnt,
        .reg = vert_reg,
        .out = attrs,
        .sp = sp,
        .proxy_center = proxy_center,
        .head_fwd = pr.head_fwd,
    };
    const work = struct {
        fn run(c: *Ctx, s: usize, e: usize) void {
            for (s..e) |i| {
                const p = c.verts[i].pos;
                const gn = safeNorm(c.geo_n[i], Vec3.init(0, 1, 0));
                var sn = gn;
                var ao: f32 = 1.0;
                var edge: f32 = 0.5;

                if (c.nbr_cnt[i] > 0.5) {
                    const avg = c.nbr_sum[i].mul(1.0 / c.nbr_cnt[i]);
                    const conc = avg.sub(p).dot(gn);
                    const neck_sm_w = c.sp.stylize_anime * std.math.clamp((p.y - (c.sp.y_clavicle - 0.020)) / 0.040, 0.0, 1.0);
                    const conc_k: f32 = 70.0 * (1.0 - 0.55 * neck_sm_w);
                    ao = std.math.clamp(1.0 - @max(0.0, conc * conc_k), 0.48, 1.0);
                    // Convexity: negative conc means vertex sticks out (ridge/edge), positive means crease
                    edge = std.math.clamp(0.5 - conc * 32.0, 0.0, 1.0);
                }

                // Soft under-chin ambient occlusion
                const neck_dy = p.y - (c.sp.y_chin - 0.015);
                if (neck_dy < 0.015 and neck_dy > -0.055 and @abs(p.x) < 0.055 and p.z > -0.02) {
                    const under_chin = @exp(-std.math.pow(f32, (neck_dy + 0.012) / 0.022, 2.0));
                    ao *= (1.0 - 0.28 * under_chin);
                }

                // Anime facial proxy normal (spherical smooth shading eliminates nose/cheek cel artifacts!)
                const r = c.reg[i];
                if (r == .face_skin or r == .lip) {
                    var d = p.sub(c.proxy_center);
                    d.y *= 0.72;
                    const pn = safeNorm(d, c.head_fwd);
                    const jaw_fade = std.math.clamp((p.y - (c.sp.y_chin + 0.002)) / 0.024, 0.0, 1.0);
                    const jaw_smooth = jaw_fade * jaw_fade * (3.0 - 2.0 * jaw_fade);
                    const proxy_w = (0.25 + 0.65 * c.sp.stylize_anime) * jaw_smooth;
                    sn = safeNorm(pn.mul(proxy_w).add(gn.mul(1.0 - proxy_w)), gn);
                    ao = 1.0;
                }
                c.out[i] = .{ .pos = p, .n = sn, .ao = ao, .edge = edge };
            }
        }
    }.run;
    jobs.parallelFor(nv, 512, Ctx, &ctx, work);
    return attrs;
}

fn skinPoint(hr: *const hs.HangRig, v: qm.Vertex, p: Vec3) Vec3 {
    var acc = Vec3{};
    var wsum: f32 = 0;
    for (0..4) |k| {
        const w = v.weights[k];
        if (w <= 1e-5) continue;
        acc = acc.add(transformPt(hr.studio_mats[v.bones[k]], p).mul(w));
        wsum += w;
    }
    return if (wsum > 1e-5) acc.mul(1.0 / wsum) else p;
}

fn skinDir(hr: *const hs.HangRig, v: qm.Vertex, n: Vec3) Vec3 {
    var acc = Vec3{};
    var wsum: f32 = 0;
    for (0..4) |k| {
        const w = v.weights[k];
        if (w <= 1e-5) continue;
        acc = acc.add(transformDir(hr.studio_mats[v.bones[k]], n).mul(w));
        wsum += w;
    }
    return if (wsum > 1e-5) safeNorm(acc, n) else n;
}

fn remapBones(v: qm.Vertex) struct { b0: u8, b1: u8, w0: u8 } {
    var gb: [4]u8 = .{ 0, 0, 0, 0 };
    var gw: [4]f32 = .{ 0, 0, 0, 0 };
    var n: usize = 0;
    for (0..4) |k| {
        const w = v.weights[k];
        if (w <= 1e-5) continue;
        const sb: spec.Bone = @enumFromInt(v.bones[k]);
        const b = @intFromEnum(hs.HangRig.studioBoneToGame(sb));
        var found = false;
        for (0..n) |j| {
            if (gb[j] == b) {
                gw[j] += w;
                found = true;
                break;
            }
        }
        if (!found) {
            gb[n] = b;
            gw[n] = w;
            n += 1;
        }
    }
    if (n == 0) return .{ .b0 = 0, .b1 = 0, .w0 = 255 };
    // Sort top 2 weights
    for (0..@min(n, 2)) |s| {
        var best = s;
        for (s + 1..n) |j| if (gw[j] > gw[best]) {
            best = j;
        };
        if (best != s) {
            std.mem.swap(u8, &gb[s], &gb[best]);
            std.mem.swap(f32, &gw[s], &gw[best]);
        }
    }
    if (n == 1) return .{ .b0 = gb[0], .b1 = gb[0], .w0 = 255 };
    const tot = @max(gw[0] + gw[1], 1e-6);
    const w0_u: u8 = @intFromFloat(std.math.clamp(gw[0] / tot, 0.0, 1.0) * 255.0);
    return .{ .b0 = gb[0], .b1 = gb[1], .w0 = w0_u };
}

fn regionVertexStyle(reg: spec.Region, v: qm.Vertex, prof: hs.HeroProfile) struct {
    col: [3]f32,
    emissive: f32,
    metal: f32,
    rough: f32,
    mat_id: u8,
    fam_id: u8,
} {
    const pal = prof.pal;
    return switch (reg) {
        .face_skin, .body_skin => .{
            // Add subtle cheek blush on face_skin
            .col = if (reg == .face_skin and v.extra > 0.01) mu.mix3(pal.skin, .{ 0.96, 0.56, 0.52 }, v.extra * 0.24) else pal.skin,
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.45,
            .mat_id = hs.MatId.anime_skin,
            .fam_id = hs.Fam.anime_skin,
        },
        .lip => .{
            .col = mu.mix3(pal.skin, .{ 0.72, 0.30, 0.28 }, if (v.spec < 0.1) 0.45 else 0.75),
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.38,
            .mat_id = hs.MatId.anime_skin,
            .fam_id = hs.Fam.anime_skin,
        },
        .eye_sclera => .{
            .col = .{ 0.90, 0.90, 0.94 },
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.15,
            .mat_id = hs.MatId.anime_eye,
            .fam_id = hs.Fam.anime_eye,
        },
        .eye_iris => blk: {
            // Procedural jewel-like anime iris color baked per vertex from UV (zero texture sampling!)
            const nx = (v.uv[0] - 0.5) * 2.0;
            const ny = (v.uv[1] - 0.5) * 2.0;
            const r = @sqrt(nx * nx + ny * ny);
            const vt = std.math.clamp((ny + 0.75) / 1.5, 0.0, 1.0);
            var col = mu.mix3(pal.eye_top, pal.eye_bot, vt);
            // Dark central pupil + crisp limbal outer ring + anime catchlight
            if (r < 0.34) col = mu.mul3(pal.eye_top, 0.45);
            if (r > 0.76) col = mu.mul3(pal.eye_top, 0.55);
            const hl1 = @sqrt((nx + 0.32) * (nx + 0.32) + (ny + 0.32) * (ny + 0.32));
            if (hl1 < 0.24) col = .{ 1.0, 0.99, 0.97 };
            break :blk .{
                .col = col,
                .emissive = 0.08,
                .metal = 0.0,
                .rough = 0.12,
                .mat_id = hs.MatId.anime_eye,
                .fam_id = hs.Fam.anime_eye,
            };
        },
        .eyelash, .eyebrow => .{
            .col = pal.hair,
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.40,
            .mat_id = hs.MatId.anime_hair,
            .fam_id = hs.Fam.anime_hair,
        },
        else => .{
            .col = pal.skin,
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.50,
            .mat_id = hs.MatId.anime_skin,
            .fam_id = hs.Fam.anime_skin,
        },
    };
}

fn isEyeFeature(reg: spec.Region) bool {
    return reg == .eye_sclera or reg == .eye_iris or reg == .eyelash or reg == .eyebrow;
}

fn emitBakedSkin(
    out: *BakeMesh,
    mesh: *const qm.QuadMesh,
    attrs: []const BakedAttr,
    prof: hs.HeroProfile,
    sp: spec.CharSpec,
    hr: *const hs.HangRig,
    skip_eyes: bool,
) !void {
    // Emit per-quad vertices (keeps sharp region boundaries like face_skin <-> lip <-> body_skin clean)
    for (mesh.quads.items) |q| {
        if (skip_eyes and isEyeFeature(q.region)) continue;
        const base_v: u32 = @intCast(out.verts.items.len);
        for (0..4) |ci| {
            const vi = q.v[ci];
            const v = mesh.verts.items[vi];
            const a = attrs[vi];
            const p_hang = skinPoint(hr, v, a.pos);
            const n_hang = skinDir(hr, v, a.n);
            var pg = hr.toGame(p_hang);
            const ng = hs.studioDirToGame(n_hang);
            const rb = remapBones(v);
            var st = regionVertexStyle(q.region, v, prof);
            const gb: hs.GameBone = @enumFromInt(rb.b0);
            const is_hand = gb == .hand_l or gb == .hand_r;
            const below_collar = pg.y < (sp.y_clavicle + 0.015) * hr.scale;
            if (!isEyeFeature(q.region) and !is_hand and (q.region == .body_skin or below_collar) and gb != .head and (below_collar or gb != .neck)) {
                pg = pg.sub(ng.mul(0.022));
                st = .{ .col = prof.pal.cloth_drk, .emissive = 0.0, .metal = 0.0, .rough = 0.72, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
            }
            _ = try out.addVert(.{
                .p = .{ pg.x, pg.y, pg.z },
                .n = .{ ng.x, ng.y, ng.z },
                .color = mu.colorBytes(st.col, st.emissive),
                .mat = .{ mu.u8f(st.metal), mu.u8f(st.rough), mu.u8f(a.ao), mu.u8f(a.edge) },
                .bones = .{ rb.b0, rb.b1, st.mat_id, st.fam_id },
                .weights = .{ rb.w0, 255 - rb.w0, 0, 0 },
            });
        }
        try out.addQuad(base_v + 0, base_v + 1, base_v + 2, base_v + 3);
    }
}

fn emitBakedEyes(
    out: *BakeMesh,
    lod1_mesh: *const qm.QuadMesh,
    attrs: []const BakedAttr,
    prof: hs.HeroProfile,
    hr: *const hs.HangRig,
) !void {
    for (lod1_mesh.quads.items) |q| {
        if (!isEyeFeature(q.region)) continue;
        const base_v: u32 = @intCast(out.verts.items.len);
        for (0..4) |ci| {
            const vi = q.v[ci];
            const v = lod1_mesh.verts.items[vi];
            const a = attrs[vi];
            const p_hang = skinPoint(hr, v, a.pos);
            const n_hang = skinDir(hr, v, a.n);
            const pg = hr.toGame(p_hang);
            const ng = hs.studioDirToGame(n_hang);
            const st = regionVertexStyle(q.region, v, prof);
            _ = try out.addVert(.{
                .p = .{ pg.x, pg.y, pg.z },
                .n = .{ ng.x, ng.y, ng.z },
                .color = mu.colorBytes(st.col, st.emissive),
                .mat = .{ mu.u8f(st.metal), mu.u8f(st.rough), mu.u8f(a.ao), mu.u8f(a.edge) },
                .bones = .{ @intFromEnum(hs.GameBone.head), @intFromEnum(hs.GameBone.head), st.mat_id, st.fam_id },
                .weights = .{ 255, 0, 0, 0 },
            });
        }
        try out.addQuad(base_v + 0, base_v + 1, base_v + 2, base_v + 3);
    }
}

fn modularRegionStyle(reg: spec.Region, v: qm.Vertex) struct {
    col: [3]f32,
    emissive: f32,
    metal: f32,
    rough: f32,
    mat_id: u8,
    fam_id: u8,
    pal_slot: u8,
} {
    return switch (reg) {
        .face_skin, .body_skin => .{
            .col = if (reg == .face_skin and v.extra > 0.01) mu.mix3(.{ 1, 1, 1 }, .{ 0.96, 0.56, 0.52 }, v.extra * 0.24) else .{ 1, 1, 1 },
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.45,
            .mat_id = hs.MatId.anime_skin,
            .fam_id = hs.Fam.anime_skin,
            .pal_slot = 1,
        },
        .lip => .{
            .col = mu.mix3(.{ 1, 1, 1 }, .{ 0.72, 0.30, 0.28 }, if (v.spec < 0.1) 0.45 else 0.75),
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.38,
            .mat_id = hs.MatId.anime_skin,
            .fam_id = hs.Fam.anime_skin,
            .pal_slot = 1,
        },
        .eye_sclera => .{
            .col = .{ 0.90, 0.90, 0.94 },
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.15,
            .mat_id = hs.MatId.anime_eye,
            .fam_id = hs.Fam.anime_eye,
            .pal_slot = 0,
        },
        .eye_iris => blk: {
            const nx = (v.uv[0] - 0.5) * 2.0;
            const ny = (v.uv[1] - 0.5) * 2.0;
            const r = @sqrt(nx * nx + ny * ny);
            const vt = std.math.clamp((ny + 0.75) / 1.5, 0.0, 1.0);
            var lum = 0.55 + 0.45 * vt;
            if (r < 0.34 or r > 0.76) lum *= 0.45;
            var col = [3]f32{ lum, lum, lum };
            var pslot: u8 = 9;
            const hl1 = @sqrt((nx + 0.32) * (nx + 0.32) + (ny + 0.32) * (ny + 0.32));
            if (hl1 < 0.24) {
                col = .{ 1.0, 0.99, 0.97 };
                pslot = 0;
            }
            break :blk .{
                .col = col,
                .emissive = 0.08,
                .metal = 0.0,
                .rough = 0.12,
                .mat_id = hs.MatId.anime_eye,
                .fam_id = hs.Fam.anime_eye,
                .pal_slot = pslot,
            };
        },
        .eyelash, .eyebrow => .{
            .col = .{ 1, 1, 1 },
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.40,
            .mat_id = hs.MatId.anime_hair,
            .fam_id = hs.Fam.anime_hair,
            .pal_slot = 2,
        },
        else => .{
            .col = .{ 1, 1, 1 },
            .emissive = 0.0,
            .metal = 0.0,
            .rough = 0.50,
            .mat_id = hs.MatId.anime_skin,
            .fam_id = hs.Fam.anime_skin,
            .pal_slot = 1,
        },
    };
}

fn isExposedSkinBone(arch: hs.BodyArchetype, gb: hs.GameBone) bool {
    return switch (gb) {
        .head, .neck, .hand_l, .hand_r => true,
        .fore_l, .fore_r => switch (arch) {
            .body_female_slim, .body_female_robe, .body_male_agile, .body_beast, .body_floating => true,
            else => false,
        },
        .arm_l, .arm_r => switch (arch) {
            .body_female_slim, .body_beast => true,
            else => false,
        },
        .thigh_l, .thigh_r => arch == .body_female_slim,
        .chest, .spine => arch == .body_beast,
        else => false,
    };
}

fn emitModularSkin(
    out: *BakeMesh,
    mesh: *const qm.QuadMesh,
    attrs: []const BakedAttr,
    arch: hs.BodyArchetype,
    prof: hs.ArchetypeProfile,
    sp: spec.CharSpec,
    hr: *const hs.HangRig,
    skip_eyes: bool,
) !void {
    _ = prof;
    for (mesh.quads.items) |q| {
        if (skip_eyes and isEyeFeature(q.region)) continue;
        const base_v: u32 = @intCast(out.verts.items.len);
        for (0..4) |ci| {
            const vi = q.v[ci];
            const v = mesh.verts.items[vi];
            const a = attrs[vi];
            const p_hang = skinPoint(hr, v, a.pos);
            const n_hang = skinDir(hr, v, a.n);
            var pg = hr.toGame(p_hang);
            const ng = hs.studioDirToGame(n_hang);
            const rb = remapBones(v);
            var st = modularRegionStyle(q.region, v);
            const gb: hs.GameBone = @enumFromInt(rb.b0);
            const below_collar = pg.y < (sp.y_clavicle + 0.015) * hr.scale;
            if (!isEyeFeature(q.region) and (q.region == .body_skin or below_collar) and !isExposedSkinBone(arch, gb)) {
                const is_torso = (gb == .hips or gb == .spine or gb == .chest);
                if (is_torso) pg = pg.sub(ng.mul(0.005));
                st = .{ .col = .{ 1, 1, 1 }, .emissive = 0.0, .metal = 0.0, .rough = 0.68, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth, .pal_slot = 6 };
            }
            _ = try out.addVert(.{
                .p = .{ pg.x, pg.y, pg.z },
                .n = .{ ng.x, ng.y, ng.z },
                .color = mu.colorBytes(st.col, st.emissive),
                .mat = .{ mu.u8f(st.metal), mu.u8f(st.rough), mu.u8f(a.ao), mu.u8f(a.edge) },
                .bones = .{ rb.b0, rb.b1, st.mat_id, st.fam_id },
                .weights = .{ rb.w0, 255 - rb.w0, st.pal_slot, 0 },
            });
        }
        try out.addQuad(base_v + 0, base_v + 1, base_v + 2, base_v + 3);
    }
}

fn emitModularEyes(
    out: *BakeMesh,
    lod1_mesh: *const qm.QuadMesh,
    attrs: []const BakedAttr,
    prof: hs.ArchetypeProfile,
    hr: *const hs.HangRig,
) !void {
    _ = prof;
    for (lod1_mesh.quads.items) |q| {
        if (!isEyeFeature(q.region)) continue;
        const base_v: u32 = @intCast(out.verts.items.len);
        for (0..4) |ci| {
            const vi = q.v[ci];
            const v = lod1_mesh.verts.items[vi];
            const a = attrs[vi];
            const p_hang = skinPoint(hr, v, a.pos);
            const n_hang = skinDir(hr, v, a.n);
            const pg = hr.toGame(p_hang);
            const ng = hs.studioDirToGame(n_hang);
            const st = modularRegionStyle(q.region, v);
            _ = try out.addVert(.{
                .p = .{ pg.x, pg.y, pg.z },
                .n = .{ ng.x, ng.y, ng.z },
                .color = mu.colorBytes(st.col, st.emissive),
                .mat = .{ mu.u8f(st.metal), mu.u8f(st.rough), mu.u8f(a.ao), mu.u8f(a.edge) },
                .bones = .{ @intFromEnum(hs.GameBone.head), @intFromEnum(hs.GameBone.head), st.mat_id, st.fam_id },
                .weights = .{ 255, 0, st.pal_slot, 0 },
            });
        }
        try out.addQuad(base_v + 0, base_v + 1, base_v + 2, base_v + 3);
    }
}

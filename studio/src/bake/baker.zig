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

pub const BakedOutput = hs.BakedOutput;

const BakedAttr = struct { pos: Vec3, n: Vec3, ao: f32, edge: f32 };

fn safeNorm(v: Vec3, fallback: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-10) v.mul(1.0 / @sqrt(l2)) else fallback;
}

fn transformPt(m: Mat4, p: Vec3) Vec3 {
    const r = m.apply(p);
    return Vec3.init(r[0], r[1], r[2]);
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

    var base = qm.QuadMesh.init(gpa);
    errdefer base.deinit();
    const bres = try body.buildBody(&base, sp);
    try head.buildHead(&base, sp, bres.neck_ring);

    var lod1 = try subdiv.subdivide(gpa, &base, 1);
    errdefer lod1.deinit();
    var lod2 = try subdiv.subdivide(gpa, &lod1, 1);
    defer lod2.deinit();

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

    const attrs = try bakeHighResAttrs(gpa, &lod2, sp, pr);
    errdefer gpa.free(attrs);

    var hr = hs.HangRig.build(sp, rig_height);
    var min_y: f32 = 999.0;
    for (0..lod2.verts.items.len) |vi| {
        const p_hang = skinXform(&hr, lod2.verts.items[vi], attrs[vi].pos, null).p;
        if (p_hang.y < min_y) min_y = p_hang.y;
    }
    if (min_y < 900.0 and @abs(min_y) < 0.05) hr = hr.withGround(min_y);
    return .{ .sp = sp, .base = base, .lod1 = lod1, .attrs = attrs, .hr = hr };
}

fn bakeWith(gpa: std.mem.Allocator, ap: anytype, rig_height: f32, pal_opt: ?hs.Palette, arch_opt: ?hs.BodyArchetype, ctx: anytype, comptime extra_fn: fn (*BakeMesh, *const PreparedBody, @TypeOf(ctx), u8) anyerror!void) ![2]BakedOutput {
    var prep = try prepareBody(gpa, ap, rig_height);
    defer prep.deinit(gpa);
    var pair: [2]BakedOutput = undefined;
    for (0..2) |li| {
        const lod_level: u8 = @intCast(li);
        var out = BakeMesh.init(gpa);
        errdefer out.deinit();
        const target_body = if (lod_level == 0) &prep.lod1 else &prep.base;
        try emitSkinQuads(&out, target_body, prep.attrs, prep.sp, &prep.hr, pal_opt, arch_opt, false, lod_level == 1);
        if (lod_level == 1) try emitSkinQuads(&out, &prep.lod1, prep.attrs, prep.sp, &prep.hr, pal_opt, arch_opt, true, false);
        try extra_fn(&out, &prep, ctx, lod_level);
        pair[li] = .{ .verts = try out.verts.toOwnedSlice(gpa), .indices = try out.indices.toOwnedSlice(gpa) };
    }
    return pair;
}

pub fn bakeHeroPair(gpa: std.mem.Allocator, id: hs.HeroId) ![2]BakedOutput {
    const prof = hs.profileOf(id);
    const pivots = hs.computeGamePivots(id);
    const Ctx = struct { prof: hs.HeroProfile, pivots: [hs.game_bone_count][3]f32 };
    const F = struct {
        fn run(out: *BakeMesh, prep: *const PreparedBody, c: Ctx, lod: u8) !void {
            try hair_gf.buildHair(out, c.prof, prep.sp, prep.hr);
            try garment.buildGarments(out, c.prof, prep.sp, prep.hr, lod);
            try weapons.buildWeapon(out, c.prof, c.pivots);
        }
    };
    return bakeWith(gpa, prof.params, prof.rig_height, prof.pal, null, Ctx{ .prof = prof, .pivots = pivots }, F.run);
}

pub fn bakeModularBody(gpa: std.mem.Allocator, arch: hs.BodyArchetype) ![2]BakedOutput {
    const prof = hs.archetypeProfile(arch);
    const F = struct {
        fn run(out: *BakeMesh, prep: *const PreparedBody, a: hs.BodyArchetype, lod: u8) !void {
            try modular_bodies.buildArchetypeOutfit(out, a, prep.sp, prep.hr, lod);
        }
    };
    return bakeWith(gpa, prof.params, prof.rig_height, null, arch, arch, F.run);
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
    const vert_reg = try gpa.alloc(spec.Region, nv);
    defer gpa.free(vert_reg);
    @memset(vert_reg, .body_skin);

    for (mesh.quads.items) |q| {
        const v = mesh.verts.items;
        const p0 = v[q.v[0]].pos;
        const p2 = v[q.v[2]].pos;
        const n = v[q.v[1]].pos.sub(p0).cross(p2.sub(p0)).add(p2.sub(p0).cross(v[q.v[3]].pos.sub(p0)));
        for (0..4) |i| {
            const vi = q.v[i];
            const vn = q.v[(i + 1) % 4];
            geo_n[vi] = geo_n[vi].add(n);
            nbr_sum[vi] = nbr_sum[vi].add(v[vn].pos);
            nbr_cnt[vi] += 1.0;
            nbr_sum[vn] = nbr_sum[vn].add(v[vi].pos);
            nbr_cnt[vn] += 1.0;
            if (q.region != .body_skin) vert_reg[vi] = q.region;
        }
    }

    const attrs = try gpa.alloc(BakedAttr, nv);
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
        fn run(c: *@This(), s: usize, e: usize) void {
            for (s..e) |i| {
                const p = c.verts[i].pos;
                const gn = safeNorm(c.geo_n[i], Vec3.init(0, 1, 0));
                var sn = gn;
                var ao: f32 = 1.0;
                var edge: f32 = 0.5;
                if (c.nbr_cnt[i] > 0.5) {
                    const conc = c.nbr_sum[i].mul(1.0 / c.nbr_cnt[i]).sub(p).dot(gn);
                    const neck_sm_w = c.sp.stylize_anime * std.math.clamp((p.y - (c.sp.y_clavicle - 0.020)) / 0.040, 0.0, 1.0);
                    ao = std.math.clamp(1.0 - @max(0.0, conc * (70.0 * (1.0 - 0.55 * neck_sm_w))), 0.48, 1.0);
                    edge = std.math.clamp(0.5 - conc * 32.0, 0.0, 1.0);
                }
                const neck_dy = p.y - (c.sp.y_chin - 0.015);
                if (neck_dy < 0.015 and neck_dy > -0.055 and @abs(p.x) < 0.055 and p.z > -0.02) {
                    ao *= (1.0 - 0.28 * @exp(-std.math.pow(f32, (neck_dy + 0.012) / 0.022, 2.0)));
                }
                if (c.reg[i] == .face_skin or c.reg[i] == .lip) {
                    var d = p.sub(c.proxy_center);
                    d.y *= 0.72;
                    const jf = std.math.clamp((p.y - (c.sp.y_chin + 0.002)) / 0.024, 0.0, 1.0);
                    const pw = (0.25 + 0.65 * c.sp.stylize_anime) * (jf * jf * (3.0 - 2.0 * jf));
                    sn = safeNorm(safeNorm(d, c.head_fwd).mul(pw).add(gn.mul(1.0 - pw)), gn);
                    ao = 1.0;
                }
                c.out[i] = .{ .pos = p, .n = sn, .ao = ao, .edge = edge };
            }
        }
    };
    var ctx: Ctx = .{ .verts = mesh.verts.items, .geo_n = geo_n, .nbr_sum = nbr_sum, .nbr_cnt = nbr_cnt, .reg = vert_reg, .out = attrs, .sp = sp, .proxy_center = pr.head_center.sub(pr.head_fwd.mul(0.028)).add(pr.head_up.mul(0.008)), .head_fwd = pr.head_fwd };
    jobs.parallelFor(nv, 512, Ctx, &ctx, Ctx.run);
    return attrs;
}

fn skinXform(hr: *const hs.HangRig, v: qm.Vertex, p: Vec3, n_opt: ?Vec3) struct { p: Vec3, n: Vec3 } {
    var ap = Vec3{};
    var an = Vec3{};
    var wsum: f32 = 0;
    for (0..4) |k| {
        const w = v.weights[k];
        if (w <= 1e-5) continue;
        const m = hr.studio_mats[v.bones[k]];
        ap = ap.add(transformPt(m, p).mul(w));
        if (n_opt) |d| {
            const td = safeNorm(Vec3.init(m.m[0] * d.x + m.m[4] * d.y + m.m[8] * d.z, m.m[1] * d.x + m.m[5] * d.y + m.m[9] * d.z, m.m[2] * d.x + m.m[6] * d.y + m.m[10] * d.z), Vec3.init(0, 1, 0));
            an = an.add(td.mul(w));
        }
        wsum += w;
    }
    const pout = if (wsum > 1e-5) ap.mul(1.0 / wsum) else p;
    const nout = if (n_opt) |d| (if (wsum > 1e-5) safeNorm(an, d) else d) else Vec3{};
    return .{ .p = pout, .n = nout };
}

fn remapBones(v: qm.Vertex) struct { b0: u8, b1: u8, w0: u8 } {
    var gb: [4]u8 = .{ 0, 0, 0, 0 };
    var gw: [4]f32 = .{ 0, 0, 0, 0 };
    var n: usize = 0;
    for (0..4) |k| {
        const w = v.weights[k];
        if (w <= 1e-5) continue;
        const sb: spec.Bone = @fromBackingInt(@intCast(v.bones[k]));
        const b = @backingInt(hs.HangRig.studioBoneToGame(sb));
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

fn regionStyle(reg: spec.Region, v: qm.Vertex, pal_opt: ?hs.Palette) mu.PartStyle {
    const base_skin = if (pal_opt) |pal| pal.skin else [3]f32{ 1, 1, 1 };
    const slot_skin: u8 = if (pal_opt == null) 1 else 0;
    return switch (reg) {
        .face_skin, .body_skin => .{ .col = if (reg == .face_skin and v.extra > 0.01) mu.mix3(base_skin, .{ 0.96, 0.56, 0.52 }, v.extra * 0.24) else base_skin, .rough = 0.45, .mat_id = hs.MatId.anime_skin, .fam_id = hs.Fam.anime_skin, .pal_slot = slot_skin },
        .lip => .{ .col = mu.mix3(base_skin, .{ 0.72, 0.30, 0.28 }, if (v.spec < 0.1) 0.45 else 0.75), .rough = 0.38, .mat_id = hs.MatId.anime_skin, .fam_id = hs.Fam.anime_skin, .pal_slot = slot_skin },
        .eye_sclera => .{ .col = .{ 0.90, 0.90, 0.94 }, .rough = 0.15, .mat_id = hs.MatId.anime_eye, .fam_id = hs.Fam.anime_eye },
        .eye_iris => blk: {
            const nx = (v.uv[0] - 0.5) * 2.0;
            const ny = (v.uv[1] - 0.5) * 2.0;
            const r = @sqrt(nx * nx + ny * ny);
            const vt = std.math.clamp((ny + 0.75) / 1.5, 0.0, 1.0);
            const hl = @sqrt((nx + 0.32) * (nx + 0.32) + (ny + 0.32) * (ny + 0.32)) < 0.24;
            const lum = (0.55 + 0.45 * vt) * (if (r < 0.34 or r > 0.76) @as(f32, 0.45) else 1.0);
            const col: [3]f32 = if (hl) .{ 1.0, 0.99, 0.97 } else if (pal_opt) |pal| (if (r < 0.34) mu.mul3(pal.eye_top, 0.45) else if (r > 0.76) mu.mul3(pal.eye_top, 0.55) else mu.mix3(pal.eye_top, pal.eye_bot, vt)) else .{ lum, lum, lum };
            break :blk .{ .col = col, .emissive = 0.08, .rough = 0.12, .mat_id = hs.MatId.anime_eye, .fam_id = hs.Fam.anime_eye, .pal_slot = if (hl or pal_opt != null) 0 else 9 };
        },
        .eyelash, .eyebrow => .{ .col = if (pal_opt) |pal| pal.hair else .{ 1, 1, 1 }, .rough = 0.40, .mat_id = hs.MatId.anime_hair, .fam_id = hs.Fam.anime_hair, .pal_slot = if (pal_opt == null) 2 else 0 },
        else => .{ .col = base_skin, .rough = 0.50, .mat_id = hs.MatId.anime_skin, .fam_id = hs.Fam.anime_skin, .pal_slot = slot_skin },
    };
}

fn isExposedSkinBone(arch: hs.BodyArchetype, gb: hs.GameBone) bool {
    return switch (gb) {
        .head, .neck, .hand_l, .hand_r => true,
        .fore_l, .fore_r => arch == .body_female_slim or arch == .body_female_robe or arch == .body_male_agile or arch == .body_beast or arch == .body_floating,
        .arm_l, .arm_r => arch == .body_female_slim or arch == .body_beast,
        .thigh_l, .thigh_r => arch == .body_female_slim,
        .chest, .spine => arch == .body_beast,
        else => false,
    };
}

fn emitSkinQuads(out: *BakeMesh, mesh: *const qm.QuadMesh, attrs: []const BakedAttr, sp: spec.CharSpec, hr: *const hs.HangRig, pal_opt: ?hs.Palette, arch_opt: ?hs.BodyArchetype, eyes_only: bool, skip_eyes: bool) !void {
    for (mesh.quads.items) |q| {
        const is_eye = (q.region == .eye_sclera or q.region == .eye_iris or q.region == .eyelash or q.region == .eyebrow);
        if ((eyes_only and !is_eye) or (skip_eyes and is_eye)) continue;
        const base_v: u32 = @intCast(out.verts.items.len);
        for (0..4) |ci| {
            const vi = q.v[ci];
            const v = mesh.verts.items[vi];
            const a = attrs[vi];
            const xf = skinXform(hr, v, a.pos, a.n);
            var pg = hr.toGame(xf.p);
            const ng = hs.studioDirToGame(xf.n);
            var st = regionStyle(q.region, v, pal_opt);

            var b0: u8 = @backingInt(hs.GameBone.head);
            var b1: u8 = b0;
            var w0: u8 = 255;
            if (!eyes_only) {
                const rb = remapBones(v);
                b0 = rb.b0;
                b1 = rb.b1;
                w0 = rb.w0;
                const gb: hs.GameBone = @fromBackingInt(@intCast(b0));
                const below_collar = pg.y < (sp.y_clavicle + 0.015) * hr.scale;
                if (pal_opt) |pal| {
                    if (q.region == .face_skin and ng.x > 0.25) {
                        const dy = @abs(pg.y - sp.yEye() * hr.scale) / @max(sp.head_h * 0.28 * hr.scale, 0.02);
                        const hud_w = std.math.clamp(1.0 - dy * dy, 0.0, 1.0) * std.math.clamp((ng.x - 0.25) / 0.75, 0.0, 1.0);
                        if (hud_w > 0.01) {
                            st.col = mu.mix3(st.col, mu.mix3(pal.accent, .{ 0.82, 0.94, 1.0 }, 0.55), hud_w * 0.22);
                            st.emissive = @max(st.emissive, hud_w * 0.26);
                        }
                    }
                    if (!is_eye and !(gb == .hand_l or gb == .hand_r) and (q.region == .body_skin or below_collar) and gb != .head and (below_collar or gb != .neck)) {
                        pg = pg.sub(ng.mul(0.022));
                        st = .{ .col = pal.cloth_drk, .rough = 0.72, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
                    }
                } else if (arch_opt) |arch| {
                    if (!is_eye and (q.region == .body_skin or below_collar) and !isExposedSkinBone(arch, gb)) {
                        if (gb == .hips or gb == .spine or gb == .chest) pg = pg.sub(ng.mul(0.005));
                        st = .{ .col = .{ 1, 1, 1 }, .rough = 0.68, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth, .pal_slot = 6 };
                    }
                }
            }
            _ = try out.addVert(.{ .p = .{ pg.x, pg.y, pg.z }, .n = hs.packNormal(ng.x, ng.y, ng.z), .color = mu.colorBytes(st.col, st.emissive), .mat = .{ mu.u8f(st.metal), mu.u8f(st.rough), mu.u8f(a.ao), mu.u8f(a.edge) }, .bones = .{ b0, b1, st.mat_id, st.fam_id }, .weights = .{ w0, 255 - w0, st.pal_slot, 0 } });
        }
        try out.addQuad(base_v + 0, base_v + 1, base_v + 2, base_v + 3);
    }
}

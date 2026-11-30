//! Multi-Layer Stylized Anime 3-Render-2 & Anatomical Atlas Compiler (`pipeline/compiler.zig`):
//! Packs L1-L4 Internal Anatomy (Bones, Muscles+Tendons, Fat Pads, Vessels) + L5-L6 Physically-Wrapped Skin
//! + Studio Floor into ONE indexed GPU buffer with exact index ranges for independent layer peeling & X-Ray glass skin!
//!
//! Optimized with:
//!   - Independent per-layer compiled cache (`LayerCompiled`) so editing Fat/Skin NEVER recompiles Bones/Muscles!
//!   - 24-thread parallel vertex attribute & normal computation (`core/jobs.zig`)
//!   - Zero wasted `AutoHashMap` position welding on Bones/Fat/Vessels (only Skin & Muscle need welded smooth normals!)
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const jobs = @import("../core/jobs.zig");
const pose_mod = @import("../anatomy/pose.zig");
const Vec3 = math.Vec3;
const CharSpec = spec.CharSpec;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;

pub const StudioVertex = extern struct {
    pos: [3]f32,
    geo_n: [3]f32,
    shade_n: [3]f32,
    smooth_n: [3]f32,
    uv: [2]f32,
    quad_uv: [2]f32,
    color: [4]f32, // rgb albedo, a = cavity AO
    meta: [4]f32, // x = region, y = outline_w, z = spec, w = blush/extra
};

pub const IndexRange = struct {
    offset: u32 = 0,
    count: u32 = 0,
};

pub const LayerCompiled = struct {
    verts: []StudioVertex = &.{},
    indices: []u32 = &.{},

    pub fn deinit(self: *LayerCompiled, gpa: std.mem.Allocator) void {
        if (self.verts.len > 0) gpa.free(self.verts);
        if (self.indices.len > 0) gpa.free(self.indices);
        self.* = .{};
    }
};

pub const CompiledMesh = struct {
    gpa: std.mem.Allocator,
    verts: []StudioVertex,
    indices: []u32,
    /// Per-layer exact index slices so renderer & interactive viewer can toggle ANY layer with zero rebuild!
    bone_range: IndexRange = .{},
    muscle_range: IndexRange = .{}, // muscles + tendons
    fat_range: IndexRange = .{},
    vessel_range: IndexRange = .{},
    skin_range: IndexRange = .{}, // physically wrapped L5/L6 skin + eyes + hair
    stage_range: IndexRange = .{},
    char_index_count: u32 = 0,
    quad_count: usize = 0,
    vert_count_logical: usize = 0,

    pub fn deinit(self: *CompiledMesh) void {
        if (self.verts.len > 0) self.gpa.free(self.verts);
        if (self.indices.len > 0) self.gpa.free(self.indices);
    }
};

const PosKey = struct { x: i32, y: i32, z: i32 };
fn quantizePos(p: Vec3) PosKey {
    return .{
        .x = @intFromFloat(@round(p.x * 2000.0)),
        .y = @intFromFloat(@round(p.y * 2000.0)),
        .z = @intFromFloat(@round(p.z * 2000.0)),
    };
}

/// Compiles a single anatomical layer into a standalone `LayerCompiled` buffer (indices start at 0).
/// `weld_normals = true` only needed for Skin (for smooth colored outlines & jawline) and Muscles.
pub fn compileSingleLayer(
    gpa: std.mem.Allocator,
    mesh: *const QuadMesh,
    sp: CharSpec,
    pr: pose_mod.PoseResult,
    weld_normals: bool,
    y_shift: f32,
) !LayerCompiled {
    const nv = mesh.verts.items.len;
    const nq = mesh.quads.items.len;
    if (nq == 0 or nv == 0) return .{};

    const geo_normals = try gpa.alloc(Vec3, nv);
    defer gpa.free(geo_normals);
    @memset(geo_normals, .{});
    const nbr_sum = try gpa.alloc(Vec3, nv);
    defer gpa.free(nbr_sum);
    @memset(nbr_sum, .{});
    const nbr_cnt = try gpa.alloc(f32, nv);
    defer gpa.free(nbr_cnt);
    @memset(nbr_cnt, 0);

    for (mesh.quads.items) |q| {
        const p0 = mesh.verts.items[q.v[0]].pos;
        const p1 = mesh.verts.items[q.v[1]].pos;
        const p2 = mesh.verts.items[q.v[2]].pos;
        const p3 = mesh.verts.items[q.v[3]].pos;
        const n = p1.sub(p0).cross(p2.sub(p0)).add(p2.sub(p0).cross(p3.sub(p0)));
        for (0..4) |i| {
            const vi = q.v[i];
            const vn = q.v[(i + 1) % 4];
            geo_normals[vi] = geo_normals[vi].add(n);
            nbr_sum[vi] = nbr_sum[vi].add(mesh.verts.items[vn].pos);
            nbr_cnt[vi] += 1.0;
            nbr_sum[vn] = nbr_sum[vn].add(mesh.verts.items[vi].pos);
            nbr_cnt[vn] += 1.0;
        }
    }

    // Parallel normalize + cavity AO
    const cavity_ao = try gpa.alloc(f32, nv);
    defer gpa.free(cavity_ao);
    {
        const PrepCtx = struct {
            verts: []const qm.Vertex,
            geo_n: []Vec3,
            nbr_sum: []const Vec3,
            nbr_cnt: []const f32,
            ao_out: []f32,
            sp: CharSpec,
            y_shift: f32,
        };
        var pctx: PrepCtx = .{
            .verts = mesh.verts.items,
            .geo_n = geo_normals,
            .nbr_sum = nbr_sum,
            .nbr_cnt = nbr_cnt,
            .ao_out = cavity_ao,
            .sp = sp,
            .y_shift = y_shift,
        };
        const prepWork = struct {
            fn run(c: *PrepCtx, s: usize, e: usize) void {
                for (s..e) |i| {
                    const gn = if (c.geo_n[i].dot(c.geo_n[i]) > 1e-10) c.geo_n[i].norm() else Vec3.init(0, 1, 0);
                    c.geo_n[i] = gn;
                    var ao: f32 = 1.0;
                    const p = c.verts[i].pos;
                    const py_world = p.y + c.y_shift;
                    const neck_sm_w = c.sp.stylize_anime * std.math.clamp((py_world - (c.sp.y_clavicle - 0.020)) / 0.040, 0.0, 1.0);
                    if (c.nbr_cnt[i] > 0.5) {
                        const avg = c.nbr_sum[i].mul(1.0 / c.nbr_cnt[i]);
                        const conc = avg.sub(p).dot(gn);
                        const conc_k: f32 = 75.0 * (1.0 - 0.58 * neck_sm_w);
                        ao = std.math.clamp(1.0 - @max(0.0, conc * conc_k), 0.42, 1.0);
                    }
                    const neck_dy = py_world - (c.sp.y_chin - 0.015);
                    if (neck_dy < 0.015 and neck_dy > -0.055 and @abs(p.x) < 0.055 and p.z > -0.02) {
                        const under_chin = @exp(-std.math.pow(f32, (neck_dy + 0.012) / 0.022, 2.0));
                        ao *= (1.0 - 0.34 * under_chin);
                    }
                    c.ao_out[i] = ao;
                }
            }
        }.run;
        jobs.parallelFor(nv, 512, PrepCtx, &pctx, prepWork);
    }

    // Optional welded smooth normals (only for Skin / Muscle!)
    const smooth_normals = try gpa.alloc(Vec3, nv);
    defer gpa.free(smooth_normals);
    if (weld_normals) {
        var welded = std.AutoHashMap(PosKey, Vec3).init(gpa);
        defer welded.deinit();
        try welded.ensureTotalCapacity(@intCast(nv));
        for (0..nv) |i| {
            const key = quantizePos(mesh.verts.items[i].pos);
            const gop = try welded.getOrPut(key);
            if (!gop.found_existing) gop.value_ptr.* = geo_normals[i] else gop.value_ptr.* = gop.value_ptr.*.add(geo_normals[i]);
        }
        var wit = welded.valueIterator();
        while (wit.next()) |vn| vn.* = if (vn.dot(vn.*) > 1e-10) vn.norm() else Vec3.init(0, 1, 0);
        for (0..nv) |i| {
            smooth_normals[i] = welded.get(quantizePos(mesh.verts.items[i].pos)) orelse geo_normals[i];
        }
    } else {
        @memcpy(smooth_normals, geo_normals);
    }

    const verts_out = try gpa.alloc(StudioVertex, nq * 4);
    errdefer gpa.free(verts_out);
    const indices_out = try gpa.alloc(u32, nq * 6);
    errdefer gpa.free(indices_out);

    const proxy_center = pr.head_center.sub(pr.head_fwd.mul(0.028)).add(pr.head_up.mul(0.008));

    // Parallel quad emission (zero allocations, 100% deterministic vertex/index layout!)
    {
        const EmitCtx = struct {
            verts_in: []const qm.Vertex,
            quads_in: []const qm.Quad,
            geo_n: []const Vec3,
            sm_n: []const Vec3,
            ao_in: []const f32,
            verts_out: []StudioVertex,
            indices_out: []u32,
            sp: CharSpec,
            pr: pose_mod.PoseResult,
            proxy_center: Vec3,
            y_shift: f32,
        };
        var ectx: EmitCtx = .{
            .verts_in = mesh.verts.items,
            .quads_in = mesh.quads.items,
            .geo_n = geo_normals,
            .sm_n = smooth_normals,
            .ao_in = cavity_ao,
            .verts_out = verts_out,
            .indices_out = indices_out,
            .sp = sp,
            .pr = pr,
            .proxy_center = proxy_center,
            .y_shift = y_shift,
        };
        const emitWork = struct {
            fn run(c: *EmitCtx, s: usize, e: usize) void {
                const quvs = [4][2]f32{ .{ 0, 0 }, .{ 1, 0 }, .{ 1, 1 }, .{ 0, 1 } };
                for (s..e) |qi| {
                    const q = c.quads_in[qi];
                    const reg_col = c.sp.regionColor(q.region);
                    const reg_f: f32 = @floatFromInt(@intFromEnum(q.region));
                    const base_v: u32 = @intCast(qi * 4);
                    const base_i: usize = qi * 6;

                    for (0..4) |ci| {
                        const vi = q.v[ci];
                        const v = c.verts_in[vi];
                        const wp = Vec3.init(v.pos.x, v.pos.y + c.y_shift, v.pos.z);
                        const gn = c.geo_n[vi];
                        const sm_n = c.sm_n[vi];

                        var sn = gn;
                        if (q.region == .face_skin or q.region == .lip) {
                            var d = wp.sub(c.proxy_center);
                            d.y *= 0.72;
                            const pn = if (d.dot(d) > 1e-8) d.norm() else c.pr.head_fwd;
                            const jaw_fade = std.math.clamp((wp.y - (c.sp.y_chin + 0.002)) / 0.024, 0.0, 1.0);
                            const jaw_smooth = jaw_fade * jaw_fade * (3.0 - 2.0 * jaw_fade);
                            const base_gn = gn.mul(0.75).add(sm_n.mul(0.25)).norm();
                            const proxy_w = (0.25 + 0.65 * c.sp.stylize_anime) * jaw_smooth;
                            sn = pn.mul(proxy_w).add(base_gn.mul(1.0 - proxy_w)).norm();
                        } else if (q.region == .body_skin) {
                            const neck_sm = c.sp.stylize_anime * std.math.clamp((wp.y - (c.sp.y_clavicle - 0.025)) / 0.045, 0.0, 1.0);
                            const sm_w = 0.25 + 0.62 * neck_sm;
                            sn = gn.mul(1.0 - sm_w).add(sm_n.mul(sm_w)).norm();
                        } else if (q.region == .muscle or q.region == .tendon) {
                            sn = gn.mul(0.82).add(sm_n.mul(0.18)).norm();
                        }

                        const ao = if (q.region == .face_skin or q.region == .eye_sclera or q.region == .eye_iris)
                            1.0
                        else if (q.region == .bone and v.extra > 0.05)
                            std.math.clamp(c.ao_in[vi] * 0.40 + v.extra * 0.60, 0.22, 1.0)
                        else if (q.region == .muscle or q.region == .tendon)
                            std.math.clamp(c.ao_in[vi] * 0.48 + std.math.clamp(v.spec, 0.45, 1.0) * 0.52, 0.34, 1.0)
                        else
                            c.ao_in[vi];

                        const v_col: [4]f32 = if (q.region == .muscle or q.region == .tendon)
                            .{ v.weights[0], v.weights[1], v.weights[2], ao }
                        else
                            .{ reg_col[0], reg_col[1], reg_col[2], ao };

                        c.verts_out[qi * 4 + ci] = .{
                            .pos = .{ wp.x, wp.y, wp.z },
                            .geo_n = .{ gn.x, gn.y, gn.z },
                            .shade_n = .{ sn.x, sn.y, sn.z },
                            .smooth_n = .{ sm_n.x, sm_n.y, sm_n.z },
                            .uv = v.uv,
                            .quad_uv = quvs[ci],
                            .color = v_col,
                            .meta = .{ reg_f, v.outline_w, v.spec, v.extra },
                        };
                    }
                    c.indices_out[base_i + 0] = base_v + 0;
                    c.indices_out[base_i + 1] = base_v + 1;
                    c.indices_out[base_i + 2] = base_v + 2;
                    c.indices_out[base_i + 3] = base_v + 0;
                    c.indices_out[base_i + 4] = base_v + 2;
                    c.indices_out[base_i + 5] = base_v + 3;
                }
            }
        }.run;
        jobs.parallelFor(nq, 512, EmitCtx, &ectx, emitWork);
    }

    return .{ .verts = verts_out, .indices = indices_out };
}

pub fn buildStageLayer(gpa: std.mem.Allocator, include_stage: bool) !LayerCompiled {
    if (!include_stage) return .{};
    const verts = try gpa.alloc(StudioVertex, 4);
    errdefer gpa.free(verts);
    const indices = try gpa.alloc(u32, 6);
    errdefer gpa.free(indices);
    const r: f32 = 3.5;
    const pts = [4][3]f32{ .{ -r, 0, r }, .{ r, 0, r }, .{ r, 0, -r }, .{ -r, 0, -r } };
    const quvs = [4][2]f32{ .{ 0, 0 }, .{ 1, 0 }, .{ 1, 1 }, .{ 0, 1 } };
    for (0..4) |ci| {
        verts[ci] = .{
            .pos = pts[ci],
            .geo_n = .{ 0, 1, 0 },
            .shade_n = .{ 0, 1, 0 },
            .smooth_n = .{ 0, 1, 0 },
            .uv = quvs[ci],
            .quad_uv = quvs[ci],
            .color = .{ 0.84, 0.86, 0.90, 1.0 },
            .meta = .{ @floatFromInt(@intFromEnum(Region.stage)), 0, 0, 0 },
        };
    }
    indices[0] = 0;
    indices[1] = 1;
    indices[2] = 2;
    indices[3] = 0;
    indices[4] = 2;
    indices[5] = 3;
    return .{ .verts = verts, .indices = indices };
}

/// Packs 5 pre-compiled layers + optional studio floor into a single GPU-ready `CompiledMesh` via fast parallel copy!
pub fn packLayers(
    gpa: std.mem.Allocator,
    bone_l: *const LayerCompiled,
    musc_l: *const LayerCompiled,
    fat_l: *const LayerCompiled,
    ves_l: *const LayerCompiled,
    skin_l: *const LayerCompiled,
    skin_quad_count: usize,
    skin_vert_count: usize,
    include_stage: bool,
) !CompiledMesh {
    const stage_v: usize = if (include_stage) 4 else 0;
    const stage_i: usize = if (include_stage) 6 else 0;
    const tot_v = bone_l.verts.len + musc_l.verts.len + fat_l.verts.len + ves_l.verts.len + skin_l.verts.len + stage_v;
    const tot_i = bone_l.indices.len + musc_l.indices.len + fat_l.indices.len + ves_l.indices.len + skin_l.indices.len + stage_i;

    const verts = try gpa.alloc(StudioVertex, tot_v);
    errdefer gpa.free(verts);
    const indices = try gpa.alloc(u32, tot_i);
    errdefer gpa.free(indices);

    const layers = [5]*const LayerCompiled{ bone_l, musc_l, fat_l, ves_l, skin_l };
    var ranges: [5]IndexRange = undefined;
    var v_off: usize = 0;
    var i_off: usize = 0;

    for (layers, 0..) |ly, li| {
        ranges[li] = .{ .offset = @intCast(i_off), .count = @intCast(ly.indices.len) };
        if (ly.verts.len > 0) {
            @memcpy(verts[v_off .. v_off + ly.verts.len], ly.verts);
            const v_base: u32 = @intCast(v_off);
            const dst_idx = indices[i_off .. i_off + ly.indices.len];
            if (v_base == 0) {
                @memcpy(dst_idx, ly.indices);
            } else {
                const ShiftCtx = struct { src: []const u32, dst: []u32, off: u32 };
                var sctx: ShiftCtx = .{ .src = ly.indices, .dst = dst_idx, .off = v_base };
                const shiftWork = struct {
                    fn run(c: *ShiftCtx, s: usize, e: usize) void {
                        for (s..e) |k| c.dst[k] = c.src[k] + c.off;
                    }
                }.run;
                jobs.parallelFor(ly.indices.len, 16384, ShiftCtx, &sctx, shiftWork);
            }
            v_off += ly.verts.len;
            i_off += ly.indices.len;
        }
    }

    const char_ic: u32 = @intCast(i_off);
    var r_stage: IndexRange = .{ .offset = char_ic, .count = 0 };
    if (include_stage) {
        const sb: u32 = @intCast(v_off);
        const r: f32 = 3.5;
        const pts = [4][3]f32{ .{ -r, 0, r }, .{ r, 0, r }, .{ r, 0, -r }, .{ -r, 0, -r } };
        const quvs = [4][2]f32{ .{ 0, 0 }, .{ 1, 0 }, .{ 1, 1 }, .{ 0, 1 } };
        for (0..4) |ci| {
            verts[v_off + ci] = .{
                .pos = pts[ci],
                .geo_n = .{ 0, 1, 0 },
                .shade_n = .{ 0, 1, 0 },
                .smooth_n = .{ 0, 1, 0 },
                .uv = quvs[ci],
                .quad_uv = quvs[ci],
                .color = .{ 0.84, 0.86, 0.90, 1.0 },
                .meta = .{ @floatFromInt(@intFromEnum(Region.stage)), 0, 0, 0 },
            };
        }
        indices[i_off + 0] = sb + 0;
        indices[i_off + 1] = sb + 1;
        indices[i_off + 2] = sb + 2;
        indices[i_off + 3] = sb + 0;
        indices[i_off + 4] = sb + 2;
        indices[i_off + 5] = sb + 3;
        r_stage = .{ .offset = char_ic, .count = 6 };
    }

    return .{
        .gpa = gpa,
        .verts = verts,
        .indices = indices,
        .bone_range = ranges[0],
        .muscle_range = ranges[1],
        .fat_range = ranges[2],
        .vessel_range = ranges[3],
        .skin_range = ranges[4],
        .stage_range = r_stage,
        .char_index_count = char_ic,
        .quad_count = skin_quad_count,
        .vert_count_logical = skin_vert_count,
    };
}

/// One-shot convenience wrapper compiling all 5 layers cleanly (used by `studio-look` headless builds).
pub fn compileLayered(
    gpa: std.mem.Allocator,
    bones_m: *const QuadMesh,
    muscles_m: *const QuadMesh,
    fat_m: *const QuadMesh,
    vessels_m: *const QuadMesh,
    skin_m: *const QuadMesh,
    sp: CharSpec,
    pr: pose_mod.PoseResult,
    include_stage: bool,
) !CompiledMesh {
    var l_bone = try compileSingleLayer(gpa, bones_m, sp, pr, false, 0.0);
    defer l_bone.deinit(gpa);
    var l_musc = try compileSingleLayer(gpa, muscles_m, sp, pr, false, 0.0);
    defer l_musc.deinit(gpa);
    var l_fat = try compileSingleLayer(gpa, fat_m, sp, pr, false, 0.0);
    defer l_fat.deinit(gpa);
    var l_ves = try compileSingleLayer(gpa, vessels_m, sp, pr, false, 0.0);
    defer l_ves.deinit(gpa);
    var l_skin = try compileSingleLayer(gpa, skin_m, sp, pr, true, 0.0);
    defer l_skin.deinit(gpa);
    return packLayers(gpa, &l_bone, &l_musc, &l_fat, &l_ves, &l_skin, skin_m.quads.items.len, skin_m.verts.items.len, include_stage);
}

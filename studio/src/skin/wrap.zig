const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const jobs = @import("../core/jobs.zig");
const sys = @import("../anatomy/system.zig");
const bvh_mod = @import("../anatomy/bvh.zig");
const sh = @import("shared.zig");
const Vec3 = math.Vec3;
const CharSpec = spec.CharSpec;
const Bone = spec.Bone;
const AnatPart = spec.AnatPart;
const QuadMesh = qm.QuadMesh;
const TissueGrid = sys.TissueGrid;
const PartBarrierBvh = bvh_mod.PartBarrierBvh;
const smoothstep = sh.smoothstep;
const gauss = sh.gauss;
const safeNorm = sh.safeNorm;

pub const GpuWrapInput = struct {
    mesh: *QuadMesh,
    bvh: *const PartBarrierBvh,
    extra_bvh: ?*const PartBarrierBvh,
    bvh_gen: u64,
    grid: *const TissueGrid,
    active: []const bool,
    bio: []const VertexBio,
    orig_pos: []const Vec3,
    orig_norm: []const Vec3,
    edges: []const XpbdEdge,
    adj_off: []const u32,
    deg: []const u32,
    adj: []const u32,
    sp: CharSpec,
    substeps: usize,
    polish_rounds: usize,
};

pub const GpuWrapHook = struct {
    ctx: *anyopaque,
    solve_fn: *const fn (ctx: *anyopaque, inp: *const GpuWrapInput) anyerror!void,
};

pub const WrapOptions = struct {
    prebuilt_bvh: ?*const PartBarrierBvh = null,
    bvh_gen: u64 = 0,
    gpu_hook: ?GpuWrapHook = null,
    full_audit: bool = true,
    substeps: usize = 16,
    polish_rounds: usize = 4,
};

pub const WrapStats = struct {
    wrapped_verts: usize = 0,
    mean_tissue_gap_mm: f32 = 0,
    max_penetration_mm: f32 = 0,
    bone_supported_verts: usize = 0,
    exposed_bone_verts: usize = 0,
    max_bone_poke_mm: f32 = 0,
    worst_poke_y: f32 = 0,
    exposed_muscle_verts: usize = 0,
    max_muscle_poke_mm: f32 = 0,
};

fn allocZero(comptime T: type, gpa: std.mem.Allocator, n: usize, val: T) ![]T {
    const buf = try gpa.alloc(T, n);
    @memset(buf, val);
    return buf;
}

inline fn quadCross(v: []const qm.Vertex, q: [4]u32) Vec3 {
    return v[q[2]].pos.sub(v[q[0]].pos).cross(v[q[3]].pos.sub(v[q[1]].pos));
}

fn computeVertexNormals(mesh: *const QuadMesh, vnorm: []Vec3) void {
    @memset(vnorm, Vec3{});
    for (mesh.quads.items) |q| {
        const fn_v = quadCross(mesh.verts.items, q.v);
        for (q.v) |vi| vnorm[vi] = vnorm[vi].add(fn_v);
    }
    const Ctx = struct {
        vnorm: []Vec3,
        fn run(c: *@This(), s: usize, e: usize) void {
            for (s..e) |i| c.vnorm[i] = safeNorm(c.vnorm[i], Vec3.init(0, 1, 0));
        }
    };
    var nctx: Ctx = .{ .vnorm = vnorm };
    jobs.parallelFor(mesh.verts.items.len, 1024, Ctx, &nctx, Ctx.run);
}

fn Csr(comptime T: type) type {
    return struct {
        offsets: []u32 = &.{},
        counts: []u32,
        items: []T = &.{},
        fn init(gpa: std.mem.Allocator, n: usize) !@This() {
            return .{ .counts = try allocZero(u32, gpa, n, 0) };
        }
        fn prepare(self: *@This(), gpa: std.mem.Allocator) ![]u32 {
            const offsets = try gpa.alloc(u32, self.counts.len);
            errdefer gpa.free(offsets);
            const sum = sh.prefixSum(self.counts, offsets);
            const items = try gpa.alloc(T, @max(sum, 1));
            errdefer gpa.free(items);
            self.offsets = offsets;
            self.items = items;
            return try gpa.dupe(u32, offsets);
        }
        fn push(self: *@This(), cur: []u32, cell: usize, val: T) void {
            self.items[cur[cell]] = val;
            cur[cell] += 1;
        }
        fn slice(self: @This(), cell: usize) []const T {
            const off = self.offsets[cell];
            return self.items[off .. off + self.counts[cell]];
        }
        fn deinit(self: @This(), gpa: std.mem.Allocator) void {
            if (self.offsets.len > 0) gpa.free(self.offsets);
            gpa.free(self.counts);
            if (self.items.len > 0) gpa.free(self.items);
        }
    };
}

const PointGrid = struct {
    gpa: std.mem.Allocator,
    pts: []Vec3,
    norms: []Vec3,
    csr: Csr(u32),
    bmin: Vec3,
    inv_cell: f32,
    nx: usize,
    ny: usize,
    nz: usize,

    inline fn axisCell(val: f32, lo: f32, inv: f32, lim: usize) usize {
        return @intFromFloat(std.math.clamp(@floor((val - lo) * inv), 0, @as(f32, @floatFromInt(lim - 1))));
    }

    inline fn axisRange(val: f32, lo: f32, inv: f32, n: usize) [2]usize {
        const c: i32 = @intFromFloat(@floor((val - lo) * inv));
        const lim: i32 = @intCast(n - 1);
        return .{ @intCast(@max(0, @min(lim, c - 2))), @intCast(@max(0, @min(lim, c + 2))) };
    }

    fn ptCell(p: Vec3, bmin: Vec3, inv: f32, nx: usize, ny: usize, nz: usize) usize {
        return (axisCell(p.y, bmin.y, inv, ny) * nz + axisCell(p.z, bmin.z, inv, nz)) * nx + axisCell(p.x, bmin.x, inv, nx);
    }

    fn buildFromMesh(gpa: std.mem.Allocator, mesh: *const QuadMesh, vnorm: []const Vec3, active_in: ?[]const bool) !PointGrid {
        const nv = mesh.verts.items.len;
        var local_act: ?[]bool = null;
        defer if (local_act) |la| gpa.free(la);
        const act: []const bool = if (active_in) |a| a else blk: {
            const la = try allocZero(bool, gpa, nv, false);
            local_act = la;
            for (mesh.quads.items) |q| if (ClosedSkinWinding.isClosedBodyRegion(q.region)) for (q.v) |vi| {
                la[vi] = true;
            };
            break :blk la;
        };
        var n_act: usize = 0;
        for (act) |a| n_act += @intFromBool(a);
        const pts = try gpa.alloc(Vec3, n_act);
        errdefer gpa.free(pts);
        const norms = try gpa.alloc(Vec3, n_act);
        errdefer gpa.free(norms);
        var wi: usize = 0;
        for (0..nv) |i| if (act[i]) {
            pts[wi] = mesh.verts.items[i].pos;
            norms[wi] = vnorm[i];
            wi += 1;
        };

        var bmin = if (pts.len == 0) Vec3.init(-0.5, 0, -0.5) else Vec3.init(1e9, 1e9, 1e9);
        var bmax = if (pts.len == 0) Vec3.init(0.5, 2.0, 0.5) else Vec3.init(-1e9, -1e9, -1e9);
        for (pts) |p| {
            bmin = .{ .x = @min(bmin.x, p.x), .y = @min(bmin.y, p.y), .z = @min(bmin.z, p.z) };
            bmax = .{ .x = @max(bmax.x, p.x), .y = @max(bmax.y, p.y), .z = @max(bmax.z, p.z) };
        }
        const cell_size: f32 = 0.025;
        bmin = bmin.sub(Vec3.init(cell_size, cell_size, cell_size));
        bmax = bmax.add(Vec3.init(cell_size, cell_size, cell_size));

        const inv = 1.0 / cell_size;
        const nx: usize = @max(1, @min(96, @as(usize, @intFromFloat(@ceil((bmax.x - bmin.x) * inv)))));
        const ny: usize = @max(1, @min(140, @as(usize, @intFromFloat(@ceil((bmax.y - bmin.y) * inv)))));
        const nz: usize = @max(1, @min(64, @as(usize, @intFromFloat(@ceil((bmax.z - bmin.z) * inv)))));
        var csr = try Csr(u32).init(gpa, nx * ny * nz);
        errdefer csr.deinit(gpa);
        for (pts) |p| csr.counts[ptCell(p, bmin, inv, nx, ny, nz)] += 1;

        const cur = try csr.prepare(gpa);
        defer gpa.free(cur);
        for (pts, 0..) |p, pi| csr.push(cur, ptCell(p, bmin, inv, nx, ny, nz), @intCast(pi));
        return .{ .gpa = gpa, .pts = pts, .norms = norms, .csr = csr, .bmin = bmin, .inv_cell = inv, .nx = nx, .ny = ny, .nz = nz };
    }

    fn deinit(self: *PointGrid) void {
        self.gpa.free(self.pts);
        self.gpa.free(self.norms);
        self.csr.deinit(self.gpa);
    }

    fn nearestSkinInfo(self: *const PointGrid, bp: Vec3) struct { found: bool, pos: Vec3, norm: Vec3, dist: f32 } {
        const xr = axisRange(bp.x, self.bmin.x, self.inv_cell, self.nx);
        const yr = axisRange(bp.y, self.bmin.y, self.inv_cell, self.ny);
        const zr = axisRange(bp.z, self.bmin.z, self.inv_cell, self.nz);
        var best_d2: f32 = 1e6;
        var best_pos = Vec3{};
        var best_norm = Vec3.init(0, 1, 0);
        var found = false;
        for (yr[0]..yr[1] + 1) |iy| for (zr[0]..zr[1] + 1) |iz| for (xr[0]..xr[1] + 1) |ix| {
            for (self.csr.slice((iy * self.nz + iz) * self.nx + ix)) |si| {
                const rel = bp.sub(self.pts[si]);
                const d2 = rel.dot(rel);
                if (d2 < best_d2) {
                    best_d2 = d2;
                    best_pos = self.pts[si];
                    best_norm = self.norms[si];
                    found = true;
                }
            }
        };
        return .{ .found = found, .pos = best_pos, .norm = best_norm, .dist = @sqrt(best_d2) };
    }
};

const SkinTri = struct { a: Vec3, b: Vec3, c: Vec3 };

const ClosedSkinWinding = struct {
    gpa: std.mem.Allocator,
    tris: std.ArrayList(SkinTri) = .empty,
    csr: Csr(u32),
    y_min: f32,
    z_min: f32,
    inv_y: f32,
    inv_z: f32,
    ny: usize,
    nz: usize,

    fn isClosedBodyRegion(r: spec.Region) bool {
        return r == .body_skin or r == .face_skin or r == .cloth_pri or r == .cloth_sec or r == .cloth_drk or r == .gold;
    }

    fn triCellSpan(t: SkinTri, y_min: f32, z_min: f32, inv_y: f32, inv_z: f32, ny: usize, nz: usize) [4]usize {
        return .{
            PointGrid.axisCell(@min(t.a.y, @min(t.b.y, t.c.y)), y_min, inv_y, ny),
            PointGrid.axisCell(@max(t.a.y, @max(t.b.y, t.c.y)), y_min, inv_y, ny),
            PointGrid.axisCell(@min(t.a.z, @min(t.b.z, t.c.z)), z_min, inv_z, nz),
            PointGrid.axisCell(@max(t.a.z, @max(t.b.z, t.c.z)), z_min, inv_z, nz),
        };
    }

    fn build(gpa: std.mem.Allocator, skin: *const QuadMesh) !ClosedSkinWinding {
        var tris: std.ArrayList(SkinTri) = .empty;
        errdefer tris.deinit(gpa);
        var y_min: f32 = 1e9;
        var y_max: f32 = -1e9;
        var z_min: f32 = 1e9;
        var z_max: f32 = -1e9;
        const v = skin.verts.items;
        for (skin.quads.items) |q| {
            if (!isClosedBodyRegion(q.region)) continue;
            const ps = [4]Vec3{ v[q.v[0]].pos, v[q.v[1]].pos, v[q.v[2]].pos, v[q.v[3]].pos };
            for (ps) |p| {
                y_min = @min(y_min, p.y);
                y_max = @max(y_max, p.y);
                z_min = @min(z_min, p.z);
                z_max = @max(z_max, p.z);
            }
            try tris.append(gpa, .{ .a = ps[0], .b = ps[1], .c = ps[2] });
            try tris.append(gpa, .{ .a = ps[0], .b = ps[2], .c = ps[3] });
        }
        y_min -= 0.02;
        y_max += 0.02;
        z_min -= 0.02;
        z_max += 0.02;

        const ny: usize = 64;
        const nz: usize = 32;
        const inv_y = @as(f32, @floatFromInt(ny)) / @max(y_max - y_min, 0.2);
        const inv_z = @as(f32, @floatFromInt(nz)) / @max(z_max - z_min, 0.1);
        var csr = try Csr(u32).init(gpa, ny * nz);
        errdefer csr.deinit(gpa);
        for (tris.items) |t| {
            const sp = triCellSpan(t, y_min, z_min, inv_y, inv_z, ny, nz);
            for (sp[0]..sp[1] + 1) |iy| for (sp[2]..sp[3] + 1) |iz| {
                csr.counts[iy * nz + iz] += 1;
            };
        }
        const cur = try csr.prepare(gpa);
        defer gpa.free(cur);
        for (tris.items, 0..) |t, ti| {
            const sp = triCellSpan(t, y_min, z_min, inv_y, inv_z, ny, nz);
            for (sp[0]..sp[1] + 1) |iy| for (sp[2]..sp[3] + 1) |iz| csr.push(cur, iy * nz + iz, @intCast(ti));
        }
        return .{ .gpa = gpa, .tris = tris, .csr = csr, .y_min = y_min, .z_min = z_min, .inv_y = inv_y, .inv_z = inv_z, .ny = ny, .nz = nz };
    }

    fn deinit(self: *ClosedSkinWinding) void {
        self.tris.deinit(self.gpa);
        self.csr.deinit(self.gpa);
    }

    fn rayWinding(self: *const ClosedSkinWinding, px: f32, py: f32, pz: f32, dir_pos_x: bool) i32 {
        const fy = (py - self.y_min) * self.inv_y;
        const fz = (pz - self.z_min) * self.inv_z;
        if (fy < 0 or fy >= @as(f32, @floatFromInt(self.ny)) or fz < 0 or fz >= @as(f32, @floatFromInt(self.nz))) return 0;
        const cell = @as(usize, @intFromFloat(@floor(fy))) * self.nz + @as(usize, @intFromFloat(@floor(fz)));
        var winding: i32 = 0;
        for (self.csr.slice(cell)) |ti| {
            const tri = self.tris.items[ti];
            const ay = tri.a.y - py;
            const az = tri.a.z - pz;
            const by = tri.b.y - py;
            const bz = tri.b.z - pz;
            const cy = tri.c.y - py;
            const cz = tri.c.z - pz;
            const e0 = by * cz - bz * cy;
            const e1 = cy * az - cz * ay;
            const e2 = ay * bz - az * by;
            if ((e0 > 0 and e1 > 0 and e2 > 0) or (e0 < 0 and e1 < 0 and e2 < 0)) {
                const area = e0 + e1 + e2;
                if (@abs(area) > 1e-12) {
                    const x_hit = (e0 * tri.a.x + e1 * tri.b.x + e2 * tri.c.x) / area;
                    if (dir_pos_x and x_hit > px) {
                        winding += if (area > 0) @as(i32, 1) else -1;
                    } else if (!dir_pos_x and x_hit < px) {
                        winding += if (area < 0) @as(i32, 1) else -1;
                    }
                }
            }
        }
        return winding;
    }

    fn isInside(self: *const ClosedSkinWinding, p: Vec3) bool {
        const w0: u32 = if (self.rayWinding(p.x, p.y + 1.37e-5, p.z + 2.91e-5, true) > 0) 1 else 0;
        const w1: u32 = if (self.rayWinding(p.x, p.y - 2.13e-5, p.z + 1.73e-5, false) > 0) 1 else 0;
        const w2: u32 = if (self.rayWinding(p.x, p.y + 3.19e-5, p.z - 2.47e-5, true) > 0) 1 else 0;
        return (w0 + w1 + w2) >= 2;
    }
};

const SkinSurf = struct {
    grid: PointGrid,
    winding: ClosedSkinWinding,
    fn build(gpa: std.mem.Allocator, mesh: *const QuadMesh, vnorm: []const Vec3, active_in: ?[]const bool) !SkinSurf {
        var grid = try PointGrid.buildFromMesh(gpa, mesh, vnorm, active_in);
        errdefer grid.deinit();
        return .{ .grid = grid, .winding = try ClosedSkinWinding.build(gpa, mesh) };
    }
    fn deinit(self: *SkinSurf) void {
        self.grid.deinit();
        self.winding.deinit();
    }
};

pub const XpbdEdge = struct {
    a: u32,
    b: u32,
    rest_len: f32,
    stiff: f32,
    is_diag: bool,
};

pub const VertexBio = struct {
    part_mask: u16,
    ligament_pin: f32,
    adipose_w: f32,
    laxity_w: f32,
    face_lock: f32,
    collar_bridge: f32,
    is_extremity: bool,
    extremity_w: f32,
    ankle_taut_w: f32,
    sole_w: f32,
    toe_w: f32,
    env_w: f32,
    fat_t: f32,
};

fn computeVertexBio(v: qm.Vertex, n0: Vec3, sp: CharSpec, is_face_vert: bool) VertexBio {
    const p = v.pos;
    const b0: Bone = @fromBackingInt(@intCast(v.bones[0]));
    const b1: Bone = @fromBackingInt(@intCast(v.bones[1]));
    const p0 = spec.boneToPart(b0);
    var mask: u16 = spec.partBit(p0) | (if (v.weights[1] > 0.05) spec.partBit(spec.boneToPart(b1)) else 0);
    const SideRule = struct { d: Bone, pr: Bone, thr: f32, limb: AnatPart, end: AnatPart };
    for ([4]SideRule{
        .{ .d = .hand_l, .pr = .forearm_l, .thr = sp.y_hip_wide + 0.14, .limb = .arm_l, .end = .hand_l },
        .{ .d = .hand_r, .pr = .forearm_r, .thr = sp.y_hip_wide + 0.14, .limb = .arm_r, .end = .hand_r },
        .{ .d = .foot_l, .pr = .shin_l, .thr = sp.y_ankle + 0.085, .limb = .leg_l, .end = .foot_l },
        .{ .d = .foot_r, .pr = .shin_r, .thr = sp.y_ankle + 0.085, .limb = .leg_r, .end = .foot_r },
    }) |sr| {
        if (b0 == sr.d or (b0 == sr.pr and p.y < sr.thr)) mask |= spec.partBit(sr.limb) | spec.partBit(sr.end);
    }
    if (b0 == .neck or (b0 == .head and p.y < sp.yEye()) or
        ((b0 == .chest or b0 == .clavicle_l or b0 == .clavicle_r) and p.y > sp.y_clavicle - 0.045) or
        ((b0 == .upper_arm_l or b0 == .upper_arm_r) and p.y > sp.y_clavicle - 0.025)) mask |= spec.partBit(.head_neck) | spec.partBit(.torso);
    if ((b0 == .thigh_l or b0 == .thigh_r) and p.y > sp.y_crotch - 0.035) mask |= spec.partBit(.torso);
    if (b0 == .pelvis and p.y < sp.y_iliac + 0.015) {
        mask |= if (p.x > 0.008) spec.partBit(.leg_l) else if (p.x < -0.008) spec.partBit(.leg_r) else spec.partBit(.leg_l) | spec.partBit(.leg_r);
    }
    if ((b0 == .upper_arm_l or b0 == .upper_arm_r) and p.y > sp.y_axilla + 0.010) mask |= spec.partBit(.torso);
    if ((b0 == .chest or b0 == .clavicle_l or b0 == .clavicle_r) and p.y > sp.y_axilla + 0.014 and @abs(p.x) > sp.chest_rx * 0.65) {
        mask |= if (p.x >= 0) spec.partBit(.arm_l) else spec.partBit(.arm_r);
    }

    const is_hand = (b0 == .hand_l or b0 == .hand_r);
    const is_foot_b = (b0 == .foot_l or b0 == .foot_r);
    const is_leg_or_foot = is_foot_b or b0 == .shin_l or b0 == .shin_r;
    const ext_leg_w: f32 = if (is_leg_or_foot) smoothstep(0.36, 0.22, v.uv[1]) else 0.0;
    const extremity_w: f32 = if (is_hand) 1.0 else ext_leg_w;
    const is_extremity = (extremity_w > 0.35);
    const is_foot = (is_foot_b or ext_leg_w > 0.50);
    const toe_w: f32 = if (is_foot_b) smoothstep(0.075, 0.058, v.uv[1]) else 0.0;
    const med_arch_w: f32 = if (is_foot_b) smoothstep(0.078, 0.098, v.uv[1]) * smoothstep(0.134, 0.112, v.uv[1]) * smoothstep(0.52, 0.24, v.uv[0]) else 0.0;
    const heel_cup: f32 = if (is_foot_b) smoothstep(0.162, 0.138, v.uv[1]) * smoothstep(0.28, 0.78, -n0.z - 0.45 * n0.y) else 0.0;
    const plantar_pad: f32 = if (is_foot_b) smoothstep(-0.14, -0.62, n0.y) * smoothstep(0.162, 0.132, v.uv[1]) else 0.0;
    const sole_w: f32 = (@max(plantar_pad, 0.74 * heel_cup) * (1.0 - 0.80 * med_arch_w) * (1.0 - 0.55 * toe_w));
    const ankle_taut_w: f32 = if (is_leg_or_foot) @max(med_arch_w, smoothstep(0.34, 0.24, v.uv[1]) * smoothstep(0.066, 0.096, v.uv[1]) * (1.0 - 0.88 * sole_w)) else 0.0;

    var lig: f32 = 0.06;
    lig = @max(lig, 0.78 * gauss(p.y - sp.y_clavicle, 0.036));
    lig = @max(lig, 0.45 * gauss(p.y - sp.y_iliac, 0.052) * smoothstep(0.05, 0.13, @abs(p.x)));
    lig = @max(lig, 0.74 * gauss(p.y - sp.y_knee, 0.050) * smoothstep(-0.1, 0.6, n0.z));
    lig = @max(lig, 0.80 * smoothstep(sp.y_ankle + 0.065, sp.y_ankle, p.y));
    if (is_hand) lig = @max(lig, 0.88);
    if (p0 == .arm_l or p0 == .arm_r) lig = @max(lig, 0.72 * smoothstep(sp.y_hip_wide + 0.16, sp.y_hip_wide + 0.04, p.y));
    if (b0 == .head) {
        if (p.y > sp.yEye() - 0.005) lig = @max(lig, 0.92);
        lig = @max(lig, 0.70 * gauss(p.y - (sp.yEye() - 0.015), 0.026));
    }

    const fem = 1.0 - sp.sex;
    const is_arm_any = (p0 == .arm_l or p0 == .arm_r or p0 == .hand_l or p0 == .hand_r);
    var adip: f32 = 0.35;
    if (is_hand) {
        adip = 0.06;
    } else if (is_arm_any) {
        const upper_k = smoothstep(sp.y_waist + 0.01, sp.y_axilla - 0.02, p.y);
        const wrist_fade = smoothstep(sp.y_hip_wide + 0.02, sp.y_waist - 0.02, p.y);
        adip = (0.14 + 0.58 * upper_k * (0.55 + 0.45 * smoothstep(-0.25, 0.80, -n0.z))) * wrist_fade * (0.85 + 0.22 * fem);
    } else if (b0 == .head or b0 == .neck) {
        adip = 0.08 + (0.42 + 0.16 * fem) * smoothstep(sp.yEye() + 0.01, sp.y_chin - 0.02, p.y) * smoothstep(-0.2, 0.7, n0.z);
    } else {
        const bust_w = gauss(p.y - sp.y_bust, 0.075) * smoothstep(0.10, 0.75, n0.z);
        const belly_w = gauss(p.y - (sp.y_waist - 0.032), 0.088) * smoothstep(-0.10, 0.80, n0.z);
        const flank_w = gauss(p.y - (sp.y_waist - 0.015), 0.080) * smoothstep(0.30, 0.90, @abs(n0.x));
        const hip_glute_w = gauss(p.y - (sp.y_hip_wide - 0.015), 0.105) * smoothstep(-0.20, 0.85, -n0.z + 0.45 * @abs(n0.x));
        const back_w = gauss(p.y - sp.y_underbust, 0.090) * smoothstep(0.20, 0.85, -n0.z);
        const thigh_bell = gauss(p.y - (sp.y_crotch * 0.58 + sp.y_knee * 0.42), 0.135) * smoothstep(sp.y_knee + 0.02, sp.y_knee + 0.14, p.y);
        const calf_bell = gauss(p.y - sp.y_calf_peak, 0.095) * smoothstep(sp.y_ankle + 0.02, sp.y_ankle + 0.12, p.y) * (0.35 + 0.65 * smoothstep(-0.1, 0.8, -n0.z));
        adip = (0.28 + (0.22 + 0.95 * fem) * bust_w + (0.65 + 0.85 * sp.sex) * belly_w + (0.55 + 0.65 * sp.sex) * flank_w + (0.45 + 0.82 * fem) * hip_glute_w + 0.40 * back_w + (0.42 + 0.34 * fem) * thigh_bell + 0.30 * calf_bell) * smoothstep(sp.y_ankle * 0.65, sp.y_ankle + 0.06, p.y);
        adip *= (1.0 - 0.55 * gauss(p.y - sp.y_clavicle, 0.026));
        adip *= (1.0 - 0.68 * gauss(p.y - sp.y_knee, 0.036) * smoothstep(0.05, 0.75, n0.z));
        adip = @max(adip, 0.22 * sole_w);
    }

    var lax: f32 = (1.0 - lig);
    if (is_hand or is_foot) lax *= 0.08 else if (is_arm_any) {
        const upper_triceps = smoothstep(sp.y_waist + 0.01, sp.y_axilla - 0.03, p.y) * smoothstep(-0.25, 0.75, -n0.z + 0.35 * (-n0.y));
        lax = std.math.clamp(lax * smoothstep(sp.y_hip_wide + 0.04, sp.y_waist + 0.04, p.y) * (0.25 + 0.85 * upper_triceps), 0.0, 1.0);
    } else if (b0 == .head or b0 == .neck)
        lax = std.math.clamp(lax * (0.18 + 0.88 * smoothstep(sp.yEye() - 0.015, sp.y_chin - 0.025, p.y) * smoothstep(-0.1, 0.8, n0.z)), 0.0, 1.0)
    else {
        const belly_apron = gauss(p.y - (sp.y_waist - 0.048), 0.105) * smoothstep(-0.20, 0.80, n0.z + 0.35 * @abs(n0.x));
        const bust_ptosis = gauss(p.y - (sp.y_bust - 0.022), 0.082) * smoothstep(0.05, 0.80, n0.z) * (0.45 + 0.55 * fem);
        const glute_droop = gauss(p.y - (sp.y_hip_wide - 0.025), 0.105) * smoothstep(0.05, 0.85, -n0.z);
        const thigh_soft = gauss(p.y - (sp.y_crotch * 0.56 + sp.y_knee * 0.44), 0.155) * smoothstep(sp.y_knee - 0.02, sp.y_knee + 0.16, p.y);
        const supra_knee = gauss(p.y - (sp.y_knee + 0.075), 0.070) * smoothstep(-0.05, 0.80, n0.z);
        lax = std.math.clamp(lax * (0.18 + 0.85 * belly_apron + 0.74 * bust_ptosis + 0.62 * glute_droop + 0.28 * thigh_soft + 0.22 * supra_knee) * (0.32 + 0.68 * smoothstep(sp.y_ankle + 0.04, sp.y_knee - 0.04, p.y)), 0.0, 1.0);
    }

    var face_lock: f32 = 0.0;
    if (b0 == .head or is_face_vert) {
        const not_under_chin = smoothstep(-0.52, -0.08, n0.y);
        face_lock = if (sp.stylize_anime > 0.35)
            std.math.clamp(smoothstep(0.10, 0.55, n0.z) * smoothstep(sp.y_chin + 0.002, sp.yMouth() + 0.010, p.y) * not_under_chin * sp.stylize_anime, 0.0, 1.0)
        else
            std.math.clamp(smoothstep(sp.y_chin + 0.006, sp.yMouth() - 0.002, p.y) * smoothstep(0.26, 0.68, n0.z) * not_under_chin * 0.88, 0.0, 1.0);
    }

    const collar_band = gauss(p.y - (sp.y_clavicle * 0.45 + sp.y_neck_base * 0.55), 0.042) * (1.0 - smoothstep(sp.shoulder_x * 0.72, sp.shoulder_x * 1.04, @abs(p.x)));
    const cervical_sleeve = gauss(p.y - (sp.y_neck_base * 0.46 + sp.y_chin * 0.54), 0.052) *
        (1.0 - smoothstep(sp.neck_rx * 1.30, sp.shoulder_x * 0.92, @abs(p.x))) * ((0.58 - 0.22 * sp.sex) * (1.0 - sp.stylize_anime) + 0.86 * sp.stylize_anime);
    const collar_bridge = std.math.clamp(@max(collar_band, cervical_sleeve), 0.0, 1.0);
    lax *= (1.0 - 0.68 * collar_band);

    const hk = sp.height / 1.629;
    var env_w: f32 = 0.0;
    var fat_t: f32 = 0.0;
    if (!is_arm_any and b0 != .head and b0 != .neck and !is_extremity and collar_bridge < 0.05 and face_lock < 0.05 and
        (b0 == .pelvis or b0 == .spine_low or b0 == .spine_mid or b0 == .thigh_l or b0 == .thigh_r))
    {
        env_w = smoothstep(sp.y_knee + 0.04 * hk, sp.y_knee + 0.14 * hk, p.y) * (1.0 - smoothstep(sp.y_waist, sp.y_underbust - 0.01 * hk, p.y));
        const back = smoothstep(0.05, 0.75, -n0.z);
        const depot = 0.012 + (0.030 + 0.020 * fem) * gauss(p.y - (sp.y_crotch + 0.020 * hk), 0.050 * hk) * back +
            (0.012 + 0.010 * fem) * gauss(p.y - sp.y_hip_wide, 0.055 * hk) * back +
            0.016 * fem * gauss(p.y - (sp.y_hip_joint - 0.025 * hk), 0.060 * hk) * smoothstep(0.35, 0.90, @abs(n0.x)) +
            0.008 * smoothstep(sp.y_knee + 0.06 * hk, sp.y_crotch - 0.04 * hk, p.y);
        fat_t = (0.0020 + sp.body_fat_pct * depot) * (1.0 + 0.25 * sp.stylize_anime);
    }

    return .{ .part_mask = mask, .ligament_pin = std.math.clamp(lig, 0.0, 1.0), .adipose_w = adip, .laxity_w = lax, .face_lock = face_lock, .collar_bridge = collar_bridge, .is_extremity = is_extremity, .extremity_w = extremity_w, .ankle_taut_w = ankle_taut_w, .sole_w = sole_w, .toe_w = toe_w, .env_w = env_w, .fat_t = fat_t };
}

fn solveEnvelope(gpa: std.mem.Allocator, mesh: *QuadMesh, ctx: *SolverCtx) !bool {
    const nv = mesh.verts.items.len;
    const r = try allocZero(f32, gpa, nv, 0);
    defer gpa.free(r);
    ctx.env_r = r;
    ctx.par(nv, 256, SolverCtx.runEnv);

    const tight = std.math.clamp(ctx.sp.skin_tightness, 0.0, 1.0);
    const hug = (1.0 - std.math.clamp(ctx.sp.stylize_anime, 0.0, 1.0)) * (0.25 + 0.55 * tight);
    const u = try gpa.alloc(f32, nv);
    defer gpa.free(u);
    const tgt = try gpa.alloc(f32, nv);
    defer gpa.free(tgt);
    for (0..nv) |i| {
        tgt[i] = hug * r[i] + (1.0 - hug) * @max(r[i], 0.0);
        u[i] = @max(tgt[i], r[i]);
    }
    const deg = try allocZero(f32, gpa, nv, 0);
    defer gpa.free(deg);
    for (mesh.quads.items) |q| if (ClosedSkinWinding.isClosedBodyRegion(q.region)) for (0..4) |e| {
        deg[q.v[e]] += 2.0;
    };
    const acc = try gpa.alloc(f32, nv);
    defer gpa.free(acc);
    for (0..360) |_| {
        for (0..5) |_| {
            @memset(acc, 0);
            for (mesh.quads.items) |q| if (ClosedSkinWinding.isClosedBodyRegion(q.region)) for (0..4) |e| {
                const a = q.v[e];
                const b = q.v[(e + 1) % 4];
                acc[a] += u[b];
                acc[b] += u[a];
            };
            for (0..nv) |i| if (ctx.bio[i].env_w > 0.0 and deg[i] >= 0.5) {
                u[i] = acc[i] / deg[i];
            };
        }
        for (0..nv) |i| {
            const ew = ctx.bio[i].env_w;
            if (ew <= 0.0) continue;
            const anchored = u[i] * ew;
            u[i] = @max(r[i] * ew, anchored + 0.012 * (tgt[i] * ew - anchored));
        }
    }
    var any_env = false;
    for (0..nv) |i| {
        const ew = ctx.bio[i].env_w;
        if (ew <= 0.0) continue;
        any_env = true;
        mesh.verts.items[i].pos = mesh.verts.items[i].pos.add(ctx.orig_norm[i].mul(u[i]));
        ctx.bio[i].face_lock = @max(ctx.bio[i].face_lock, 0.90 * ew);
    }
    return any_env;
}

inline fn blendPushNorm(a: Vec3, b: Vec3, min_dot: f32, w: f32, fb: Vec3) Vec3 {
    return if (a.dot(b) > min_dot) safeNorm(a.mul(w).add(b.mul(1.0 - w)), fb) else b;
}

inline fn rayPushPos(bvh: *const PartBarrierBvh, extra_bvh: ?*const PartBarrierBvh, p: *Vec3, n_ref: Vec3, mask: u16, max_ray: f32, s_m: f32, b_m: f32, scale: f32, thr: f32, max_push: f32) bool {
    const rhit = bvh.queryOutwardRayWithExtra(extra_bvh, mask, p.*, n_ref, max_ray);
    var req: f32 = 0.0;
    if (rhit.soft_hit) req = @max(req, (rhit.soft_t + s_m) * scale);
    if (rhit.bone_hit) req = @max(req, (rhit.bone_t + b_m) * scale);
    if (req <= thr) return false;
    p.* = p.*.add(n_ref.mul(@min(req, max_push)));
    return true;
}

const BarrierRes = struct { p: Vec3, bone_prox: f32, surf_d: f32, surf_n: Vec3, needs_ray: bool };

inline fn projectOntoBarrier(bvh: *const PartBarrierBvh, extra_bvh: ?*const PartBarrierBvh, p_in: Vec3, n_ref: Vec3, bio: VertexBio, bone_margin: f32, soft_margin: f32, do_ray: bool) BarrierRes {
    var p = p_in;
    const max_ray: f32 = 0.044 - 0.028 * bio.extremity_w - 0.0095 * bio.toe_w - 0.010 * bio.collar_bridge;
    const ray_hit_any = do_ray and rayPushPos(bvh, extra_bvh, &p, n_ref, bio.part_mask, max_ray, soft_margin, bone_margin, 1.0, 0.0001, 0.036);

    const hit = bvh.queryPartsWithExtra(extra_bvh, bio.part_mask, p, n_ref, 0.024);
    var d_min: f32 = 1e6;
    var n_min: Vec3 = n_ref;
    if (hit.bone.found) {
        d_min = hit.bone.signed_dist;
        n_min = hit.bone.normal;
    }
    if (hit.soft.found and hit.soft.signed_dist < d_min) {
        d_min = hit.soft.signed_dist;
        n_min = hit.soft.normal;
    }
    const bone_prox: f32 = if (hit.bone.found) std.math.clamp(1.0 - @max(hit.bone.signed_dist - @min(d_min, hit.bone.signed_dist), 0.0) / 0.016, 0.0, 1.0) else 0.0;

    var pushed_close = false;
    if (hit.soft.found and hit.soft.signed_dist < soft_margin) {
        const push_n = blendPushNorm(hit.soft.normal, n_ref, 0.25, 0.72, n_ref);
        const proj_out = hit.soft.closest.add(push_n.mul(soft_margin)).sub(p).dot(push_n);
        if (proj_out > 0.0) {
            p = p.add(push_n.mul(@min(proj_out, 0.018)));
            pushed_close = true;
        }
    }
    if (hit.bone.found) {
        const sd_now = p.sub(hit.bone.closest).dot(hit.bone.normal);
        if (sd_now < bone_margin and hit.bone.signed_dist < bone_margin + 0.002) {
            const push_n = blendPushNorm(hit.bone.normal, n_ref, 0.25, 0.78, n_ref);
            const req = bone_margin - sd_now;
            if (req > 0.0) {
                p = p.add(push_n.mul(@min(req, 0.022)));
                pushed_close = true;
            }
        }
    }
    return .{ .p = p, .bone_prox = bone_prox, .surf_d = d_min, .surf_n = n_min, .needs_ray = ray_hit_any or pushed_close or (d_min < @max(bone_margin, soft_margin) + 0.003) };
}

inline fn bioMargin(base: f32, ext_k: f32, ank_k: f32, sole_k: f32, extra_k: f32, toe_0: f32, toe_1: f32, toe_extra: f32, extra_pad: f32, bi: VertexBio) f32 {
    const m = base * (1.0 - ext_k * bi.extremity_w) - ank_k * bi.ankle_taut_w + extra_pad * extra_k * bi.extremity_w + sole_k * bi.sole_w;
    return m * (1.0 - bi.toe_w) + ((toe_0 + toe_1 * bi.sole_w) + extra_pad * toe_extra) * bi.toe_w;
}

inline fn refNormal(v_n: Vec3, o_n: Vec3, blend: bool) Vec3 {
    if (v_n.dot(o_n) <= 0.50) return o_n;
    return if (blend) safeNorm(o_n.mul(0.65).add(v_n.mul(0.35)), o_n) else v_n;
}

inline fn voronoiPush(p: *Vec3, n_ref: Vec3, hit: anytype, margin: f32, n_blend: f32, max_push: f32, moved: *bool, any_push: *bool) void {
    if (!hit.found or hit.signed_dist >= margin) return;
    const pn = blendPushNorm(hit.normal, n_ref, -0.10, n_blend, hit.normal);
    const req = ((margin - hit.signed_dist) / @max(pn.dot(hit.normal), 0.35)) * 1.05;
    if (req > 0.00012) {
        p.* = p.add(pn.mul(@min(req, max_push)));
        moved.* = true;
        any_push.* = true;
    }
}

const EdgeGather = struct { other: u32, rest_len: f32, stiff: f32, is_diag: bool };
const AuditVertRes = struct { active: bool = false, bone_sup: bool = false, gap: f32 = 0, pen: f32 = 0 };
const PokeChunk = struct { count: usize = 0, max_poke: f32 = 0, worst_y: f32 = 0 };

const SolverCtx = struct {
    verts: []qm.Vertex,
    tmp: []Vec3 = &.{},
    copy_dst: []Vec3 = &.{},
    active: []const bool = &.{},
    is_face: []const bool = &.{},
    bio: []VertexBio = &.{},
    orig_pos: []const Vec3 = &.{},
    orig_norm: []const Vec3 = &.{},
    vnorm: []Vec3 = &.{},
    env_r: []f32 = &.{},
    ray_needed: ?[]u8 = null,
    bvh: *const PartBarrierBvh = undefined,
    extra_bvh: ?*const PartBarrierBvh = null,
    grid: *const TissueGrid = undefined,
    sp: CharSpec = undefined,
    e_csr: Csr(EdgeGather) = .{ .counts = &.{} },
    adj_csr: Csr(u32) = .{ .counts = &.{} },
    q_csr: Csr([4]u32) = .{ .counts = &.{} },
    audit_out: []AuditVertRes = &.{},
    tight: f32 = 0,
    laxity: f32 = 0,
    fat_excess: f32 = 0,
    bone_min: f32 = 0.0026,
    soft_min: f32 = 0.0022,
    anneal: f32 = 1,
    periodic_ray: bool = false,
    force_ray: bool = false,
    bone_base: f32 = 0,
    soft_base: f32 = 0,
    steps: usize = 0,
    query_radius: f32 = 0,
    use_audit_norm: bool = false,
    lam: f32 = 0,
    sign_m: f32 = 1,
    ank_k: f32 = 0,
    collar_c: f32 = 0,
    toe_c: f32 = 0,

    fn par(c: *SolverCtx, n: usize, chunk: usize, comptime f: fn (*SolverCtx, usize, usize) void) void {
        jobs.parallelFor(n, chunk, SolverCtx, c, f);
    }

    fn runCopy(c: *SolverCtx, s: usize, e: usize) void {
        for (s..e) |i| c.copy_dst[i] = c.verts[i].pos;
    }

    fn copyPos(c: *SolverCtx, dst: []Vec3) void {
        c.copy_dst = dst;
        c.par(c.verts.len, 512, runCopy);
    }

    fn runBio(c: *SolverCtx, s: usize, e: usize) void {
        for (s..e) |i| c.bio[i] = computeVertexBio(c.verts[i], c.orig_norm[i], c.sp, c.is_face[i]);
    }

    fn runEnv(c: *SolverCtx, s: usize, e: usize) void {
        for (s..e) |i| {
            const bi = c.bio[i];
            if (!c.active[i] or bi.env_w <= 0.0) continue;
            const p = c.verts[i].pos;
            const n = c.orig_norm[i];
            const t = bi.fat_t + 0.0012;
            const k = 0.010 + 0.40 * bi.fat_t;
            const mask: u16 = spec.partBit(.torso) |
                (if (p.x > 0.006) spec.partBit(.leg_l) else if (p.x < -0.006) spec.partBit(.leg_r) else spec.partBit(.leg_l) | spec.partBit(.leg_r));
            var u: f32 = 0;
            for (0..3) |_| {
                const ev = c.grid.evalEnvelope(p.add(n.mul(u)), mask, k);
                if (ev.d > 1e5) break;
                u += std.math.clamp(t - ev.d, -0.03, 0.03);
            }
            c.env_r[i] = std.math.clamp(u, -0.044, 0.05);
        }
    }

    fn runFastNorm(c: *SolverCtx, s: usize, e: usize) void {
        for (s..e) |i| {
            var acc = Vec3{};
            for (c.q_csr.slice(i)) |q| acc = acc.add(quadCross(c.verts, q));
            c.vnorm[i] = safeNorm(acc, Vec3.init(0, 1, 0));
        }
    }

    fn runStrict(c: *SolverCtx, s: usize, e: usize) void {
        const extra_pad = @max(c.bone_base - 0.0026, 0.0);
        for (s..e) |i| {
            if (!c.active[i]) continue;
            const bi = c.bio[i];
            if (!c.use_audit_norm and bi.env_w > 0.5) continue;
            const b_cont = bioMargin(c.bone_base, 0.34, 0.00025, 0.0022, 0.75, 0.0012, 0.0008, 0.55, extra_pad, bi);
            const s_cont = bioMargin(c.soft_base, 0.34, 0.00020, 0.0018, 0.70, 0.0010, 0.0006, 0.50, extra_pad, bi);
            const b_m = if (c.use_audit_norm) b_cont * (1.0 - bi.extremity_w) + 0.00030 * bi.extremity_w else b_cont;
            const s_m = if (c.use_audit_norm) s_cont * (1.0 - bi.extremity_w) + 0.00025 * bi.extremity_w else s_cont;
            const max_ray: f32 = 0.044 - 0.028 * bi.extremity_w - 0.0095 * bi.toe_w - 0.010 * bi.collar_bridge;
            const q_rad: f32 = if (!c.use_audit_norm and bi.toe_w > 0.35) @min(c.query_radius, 0.0095) else c.query_radius;

            var p = c.verts[i].pos;
            const n_ref = refNormal(c.vnorm[i], c.orig_norm[i], !c.use_audit_norm);
            const do_ray = c.force_ray or (if (c.ray_needed) |rn| rn[i] != 0 else true);
            var any_ray_push = false;
            if (do_ray) for (0..2) |_| {
                if (!rayPushPos(c.bvh, c.extra_bvh, &p, n_ref, bi.part_mask, max_ray, s_m, b_m, 1.03, 0.00012, 0.042)) break;
                any_ray_push = true;
            };
            var any_vor_push = false;
            var min_sd: f32 = 1e6;
            for (0..c.steps) |_| {
                const hit = c.bvh.queryPartsWithExtra(c.extra_bvh, bi.part_mask, p, n_ref, q_rad);
                var moved = false;
                if (hit.soft.found) min_sd = @min(min_sd, hit.soft.signed_dist);
                if (hit.bone.found) min_sd = @min(min_sd, hit.bone.signed_dist);
                voronoiPush(&p, n_ref, hit.soft, s_m, 0.85, 0.020, &moved, &any_vor_push);
                voronoiPush(&p, n_ref, hit.bone, b_m, 0.88, 0.022, &moved, &any_vor_push);
                if (!moved) break;
            }
            if (c.ray_needed) |rn| rn[i] = if (any_ray_push or any_vor_push or min_sd < @max(b_m, s_m) + 0.003) 1 else 0;
            c.verts[i].pos = p;
        }
    }

    fn runExt(c: *SolverCtx, s: usize, e: usize) void {
        const rn = c.ray_needed.?;
        for (s..e) |i| {
            if (!c.active[i]) continue;
            const bi = c.bio[i];
            const mob = 1.0 - bi.face_lock;
            const n_ref = refNormal(c.vnorm[i], c.orig_norm[i], true);
            const bm = bioMargin(c.bone_min, 0.35, 0.00025, 0.0022, 0.0, 0.0012, 0.0008, 0.0, 0.0, bi);
            const sm = bioMargin(c.soft_min, 0.35, 0.00020, 0.0018, 0.0, 0.0010, 0.0006, 0.0, 0.0, bi);

            const br = projectOntoBarrier(c.bvh, c.extra_bvh, c.verts[i].pos, n_ref, bi, bm, sm, c.periodic_ray or (rn[i] != 0));
            var p = br.p;
            rn[i] = if (br.needs_ray) 1 else 0;

            if (mob > 0.01) {
                const d_eff = if (bi.extremity_w > 0.98 or br.surf_d < 0.0025)
                    br.surf_d
                else
                    @min(br.surf_d, c.grid.evalForParts(p, bi.part_mask).d) * (1.0 - bi.extremity_w) + br.surf_d * bi.extremity_w;
                const fat_thick = bi.adipose_w * (1.0 - 0.55 * c.sp.stylize_anime) * (0.048 * std.math.pow(f32, c.fat_excess, 1.08)) * (1.0 - 0.72 * br.bone_prox);
                const anime_pad: f32 = 0.0014 * (1.0 - 0.85 * @max(bi.ankle_taut_w, bi.toe_w));
                const target_d = bm + fat_thick + anime_pad * c.sp.stylize_anime * (1.0 - br.bone_prox);
                const ext_adh = ((1.0 - 0.36 * bi.extremity_w + 0.24 * bi.ankle_taut_w) * (1.0 - 0.88 * bi.sole_w)) * (1.0 - bi.toe_w) + 0.28 * bi.toe_w;
                const fascia_adh = (0.045 + 0.18 * c.tight) * (1.0 - 0.84 * c.laxity * bi.laxity_w) * ext_adh * (1.0 - 0.88 * bi.collar_bridge);
                if (d_eff > target_d and d_eff < 0.044) {
                    const pull_n = blendPushNorm(br.surf_n, n_ref, 0.25, 0.50, n_ref);
                    p = p.sub(pull_n.mul(@min(d_eff - target_d, 0.0065) * fascia_adh * mob * c.anneal));
                } else if (d_eff < target_d and fat_thick > 0.0045 and !bi.is_extremity) {
                    p = p.add(n_ref.mul(@min(target_d - d_eff, 0.0055) * (0.24 + 0.26 * (1.0 - c.tight)) * mob * c.anneal));
                }
                if (bi.collar_bridge > 0.05) {
                    const dp = c.orig_pos[i].sub(p);
                    p = p.add(dp.sub(n_ref.mul(@min(0.0, dp.dot(n_ref)) * 0.92)).mul(bi.collar_bridge * 0.12 * c.anneal));
                }
                if (bi.sole_w > 0.05) p = p.add(c.orig_pos[i].sub(p).mul(bi.sole_w * 0.22 * c.anneal));

                const grav_lax = c.laxity * bi.laxity_w * 0.0036;
                const grav_step = (grav_lax + @max(c.sp.body_fat_pct - 0.24, 0.0) * bi.adipose_w * (1.0 - bi.ligament_pin) * 0.0045) * mob * c.anneal;
                if (grav_step > 1e-6) {
                    p.y -= grav_step;
                    const drape_w = smoothstep(0.15, 0.50, c.laxity) * smoothstep(0.22, 0.72, bi.laxity_w);
                    if (drape_w > 1e-4) {
                        const drape_out = grav_lax * 0.34 * drape_w * @max(0.0, 1.0 - @abs(n_ref.y));
                        p = p.add(Vec3.init(n_ref.x * drape_out, 0.0, n_ref.z * drape_out));
                    }
                }
                const pin_ramp = smoothstep(0.18, 0.72, bi.ligament_pin);
                if (pin_ramp > 1e-4 and (c.laxity > 0.1 or c.fat_excess > 0.15)) {
                    p = p.add(c.orig_pos[i].sub(p).mul(pin_ramp * (0.04 + 0.14 * c.laxity) * c.anneal));
                }
                if (bi.face_lock > 0.05) p = p.add(c.orig_pos[i].sub(p).mul(bi.face_lock * 0.65));
            }
            c.verts[i].pos = p;
        }
    }

    fn runEdge(c: *SolverCtx, s: usize, e: usize) void {
        const fat_ex = @max(c.sp.body_fat_pct - 0.22, 0.0);
        for (s..e) |i| {
            const bi = c.bio[i];
            const ma = 1.0 - bi.face_lock;
            if (!c.active[i] or ma <= 0.01) continue;
            const pa = c.tmp[i];
            var adx = Vec3{};
            var aw: f32 = 0.0;
            for (c.e_csr.slice(i)) |eg| {
                const diff = c.tmp[eg.other].sub(pa);
                const dist = @sqrt(diff.dot(diff));
                if (dist < 1e-7) continue;
                const bj = c.bio[eg.other];
                const lax_avg = 0.5 * (bi.laxity_w + bj.laxity_w);
                const rest_scale = 1.0 - 0.055 * c.tight * (1.0 - c.laxity) * (1.0 - 0.38 * (bi.collar_bridge + bj.collar_bridge)) + 0.15 * c.laxity * lax_avg + 0.16 * fat_ex * 0.5 * (bi.adipose_w + bj.adipose_w);
                const err = dist - eg.rest_len * std.math.clamp(rest_scale, 0.88, 1.32);
                const w_e = eg.stiff * (if (err < 0.0 and !eg.is_diag and c.laxity > 0.20) (1.0 - 0.68 * c.laxity * lax_avg) else 1.0);
                adx = adx.add(diff.mul((err / dist) * 0.5 * w_e * ma));
                aw += w_e;
            }
            if (aw > 1e-6) c.verts[i].pos = pa.add(adx.mul(1.0 / @max(aw, 1.0)));
        }
    }

    fn avgNbr(c: *const SolverCtx, i: usize) Vec3 {
        var avg = Vec3{};
        for (c.adj_csr.slice(i)) |ni| avg = avg.add(c.tmp[ni]);
        return avg.mul(1.0 / @as(f32, @floatFromInt(c.adj_csr.counts[i])));
    }

    fn runTaubin(c: *SolverCtx, s: usize, e: usize) void {
        for (s..e) |i| {
            const bi = c.bio[i];
            if (!c.active[i] or c.adj_csr.counts[i] == 0 or bi.face_lock > 0.5) continue;
            const base_s = 1.0 - 0.24 * bi.extremity_w + c.ank_k * @max(bi.ankle_taut_w, bi.sole_w);
            const ext_s = base_s * (1.0 - bi.toe_w) + c.toe_c * bi.toe_w;
            const local_l = @max(c.lam, c.collar_c * bi.collar_bridge) * c.sign_m;
            c.verts[i].pos = c.tmp[i].add(c.avgNbr(i).sub(c.tmp[i]).mul(local_l * ext_s * (1.0 - bi.face_lock)));
        }
    }

    fn runCol(c: *SolverCtx, s: usize, e: usize) void {
        for (s..e) |i| {
            if (!c.active[i] or c.adj_csr.counts[i] == 0 or c.bio[i].face_lock > 0.5) continue;
            const cw = smoothstep(0.02, 0.45, c.bio[i].collar_bridge);
            if (cw <= 1e-4) continue;
            const d = c.avgNbr(i).sub(c.tmp[i]);
            c.verts[i].pos = c.tmp[i].add(d.sub(c.vnorm[i].mul(d.dot(c.vnorm[i]))).mul(0.35 * cw));
        }
    }

    fn runAudit(c: *SolverCtx, s: usize, e: usize) void {
        for (s..e) |i| {
            if (!c.active[i]) {
                c.audit_out[i] = .{};
                continue;
            }
            const hit = c.bvh.queryPartsWithExtra(c.extra_bvh, c.bio[i].part_mask, c.verts[i].pos, refNormal(c.vnorm[i], c.orig_norm[i], false), 0.036);
            var d_hard: f32 = 0.036;
            if (hit.bone.found) d_hard = @min(d_hard, hit.bone.signed_dist);
            if (hit.soft.found) d_hard = @min(d_hard, hit.soft.signed_dist);
            c.audit_out[i] = .{ .active = true, .bone_sup = hit.bone.found and hit.bone.signed_dist < 0.012, .gap = @abs(d_hard - c.bone_min), .pen = if (d_hard < 0.0) -d_hard else 0.0 };
        }
    }

    fn taubinPass(c: *SolverCtx, rounds: usize, lam: f32, neg_sign: f32, ank_k: f32, collar_c: f32, toe_c: f32) void {
        c.lam = lam;
        c.ank_k = ank_k;
        c.collar_c = collar_c;
        c.toe_c = toe_c;
        for (0..rounds) |_| for ([2]f32{ 1.0, neg_sign }) |sm| {
            c.sign_m = sm;
            c.copyPos(c.tmp);
            c.par(c.verts.len, 512, runTaubin);
        };
    }

    fn strictBarrier(c: *SolverCtx, ray_buf: ?[]u8, force_ray: bool, b_base: f32, s_base: f32, steps: usize, q_rad: f32, audit_norm: bool) void {
        c.ray_needed = ray_buf;
        c.force_ray = force_ray;
        c.bone_base = b_base;
        c.soft_base = s_base;
        c.steps = steps;
        c.query_radius = q_rad;
        c.use_audit_norm = audit_norm;
        c.par(c.verts.len, 64, runStrict);
    }
};

fn auditPokeChunks(verts: []const qm.Vertex, surf: *const SkinSurf) PokeChunk {
    const Ctx = struct {
        verts: []const qm.Vertex,
        surf: *const SkinSurf,
        chunks: []PokeChunk,
        fn run(c: *@This(), ci0: usize, ci1: usize) void {
            for (ci0..ci1) |ci| {
                const s = (ci * c.verts.len) / c.chunks.len;
                const e = ((ci + 1) * c.verts.len) / c.chunks.len;
                var res: PokeChunk = .{};
                for (c.verts[s..e]) |v| if (!c.surf.winding.isInside(v.pos)) {
                    const info = c.surf.grid.nearestSkinInfo(v.pos);
                    if (info.found and info.dist > 0.0012) {
                        res.count += 1;
                        if (info.dist > res.max_poke) res = .{ .count = res.count, .max_poke = info.dist, .worst_y = v.pos.y };
                    }
                };
                c.chunks[ci] = res;
            }
        }
    };
    var chunks: [64]PokeChunk = @splat(.{});
    var ctx: Ctx = .{ .verts = verts, .surf = surf, .chunks = &chunks };
    jobs.parallelFor(chunks.len, 1, Ctx, &ctx, Ctx.run);
    var out: PokeChunk = .{};
    for (chunks) |ch| {
        out.count += ch.count;
        if (ch.max_poke > out.max_poke) {
            out.max_poke = ch.max_poke;
            out.worst_y = ch.worst_y;
        }
    }
    return out;
}

pub fn shrinkWrapToAnatomy(gpa: std.mem.Allocator, mesh: *QuadMesh, bones_mesh: *const QuadMesh, muscles_mesh: *const QuadMesh, fat_mesh: *const QuadMesh, grid: *const TissueGrid, sp: CharSpec) !WrapStats {
    return shrinkWrapToAnatomyEx(gpa, mesh, bones_mesh, muscles_mesh, fat_mesh, grid, sp, .{});
}

pub fn shrinkWrapToAnatomyEx(gpa: std.mem.Allocator, mesh: *QuadMesh, bones_mesh: *const QuadMesh, muscles_mesh: *const QuadMesh, fat_mesh: *const QuadMesh, grid: *const TissueGrid, sp: CharSpec, opts: WrapOptions) !WrapStats {
    const nv = mesh.verts.items.len;
    var owned_bvh: ?PartBarrierBvh = null;
    defer if (owned_bvh) |*b| b.deinit();
    var owned_fat_bvh: ?PartBarrierBvh = null;
    defer if (owned_fat_bvh) |*fb| fb.deinit();

    const bvh_ptr: *const PartBarrierBvh = if (opts.prebuilt_bvh) |pb| blk: {
        if (sp.stylize_anime > 0.5) owned_fat_bvh = try PartBarrierBvh.buildSingle(gpa, fat_mesh, .fat);
        break :blk pb;
    } else blk: {
        owned_bvh = try PartBarrierBvh.build(gpa, bones_mesh, muscles_mesh, if (sp.stylize_anime > 0.5) fat_mesh else null);
        break :blk &owned_bvh.?;
    };
    const extra_bvh: ?*const PartBarrierBvh = if (owned_fat_bvh) |*fb| fb else null;

    const active = try allocZero(bool, gpa, nv, false);
    defer gpa.free(active);
    const is_face_vert = try allocZero(bool, gpa, nv, false);
    defer gpa.free(is_face_vert);
    for (mesh.quads.items) |q| {
        const is_closed = ClosedSkinWinding.isClosedBodyRegion(q.region);
        for (q.v) |vi| {
            if (is_closed) active[vi] = true;
            if (q.region == .face_skin or q.region == .lip) is_face_vert[vi] = true;
        }
    }

    const orig_pos = try gpa.alloc(Vec3, nv);
    defer gpa.free(orig_pos);
    const orig_norm = try gpa.alloc(Vec3, nv);
    defer gpa.free(orig_norm);
    computeVertexNormals(mesh, orig_norm);
    const vnorm = try gpa.dupe(Vec3, orig_norm);
    defer gpa.free(vnorm);
    const bio = try gpa.alloc(VertexBio, nv);
    defer gpa.free(bio);

    var ctx: SolverCtx = .{
        .verts = mesh.verts.items,
        .active = active,
        .is_face = is_face_vert,
        .bio = bio,
        .orig_pos = orig_pos,
        .orig_norm = orig_norm,
        .vnorm = vnorm,
        .bvh = bvh_ptr,
        .extra_bvh = extra_bvh,
        .grid = grid,
        .sp = sp,
        .tight = std.math.clamp(sp.skin_tightness, 0.0, 1.0),
        .laxity = std.math.clamp(sp.skin_laxity, 0.0, 1.0),
        .fat_excess = @max(sp.body_fat_pct - 0.075, 0.0),
    };
    ctx.copyPos(orig_pos);
    ctx.par(nv, 512, SolverCtx.runBio);

    const any_env = try solveEnvelope(gpa, mesh, &ctx);
    ctx.copyPos(orig_pos);
    computeVertexNormals(mesh, orig_norm);
    @memcpy(vnorm, orig_norm);

    var adj_csr = try Csr(u32).init(gpa, nv);
    defer adj_csr.deinit(gpa);
    var edges: std.ArrayList(XpbdEdge) = .empty;
    defer edges.deinit(gpa);
    try edges.ensureTotalCapacity(gpa, mesh.quads.items.len * 4);
    const EdgeKey = struct { a: u32, b: u32 };
    var seen_edge = std.AutoHashMap(EdgeKey, void).init(gpa);
    defer seen_edge.deinit();
    for (mesh.quads.items) |q| {
        if (!ClosedSkinWinding.isClosedBodyRegion(q.region)) continue;
        for (0..4) |e| {
            const u = q.v[e];
            const w = q.v[(e + 1) % 4];
            adj_csr.counts[u] += 1;
            adj_csr.counts[w] += 1;
            const gop = try seen_edge.getOrPut(if (u < w) .{ .a = u, .b = w } else .{ .a = w, .b = u });
            if (!gop.found_existing) try edges.append(gpa, .{ .a = u, .b = w, .rest_len = @max(sh.vecLen(orig_pos[u].sub(orig_pos[w])), 1e-5), .stiff = 0.42, .is_diag = false });
        }
        for ([2][2]u32{ .{ q.v[0], q.v[2] }, .{ q.v[1], q.v[3] } }) |dg| {
            try edges.append(gpa, .{ .a = dg[0], .b = dg[1], .rest_len = @max(sh.vecLen(orig_pos[dg[0]].sub(orig_pos[dg[1]])), 1e-5), .stiff = 0.14, .is_diag = true });
        }
    }
    const adj_cur = try adj_csr.prepare(gpa);
    defer gpa.free(adj_cur);
    for (mesh.quads.items) |q| if (ClosedSkinWinding.isClosedBodyRegion(q.region)) for (0..4) |e| {
        const a = q.v[e];
        const b = q.v[(e + 1) % 4];
        adj_csr.push(adj_cur, a, b);
        adj_csr.push(adj_cur, b, a);
    };

    const tmp_pos = try gpa.alloc(Vec3, nv);
    defer gpa.free(tmp_pos);
    ctx.tmp = tmp_pos;
    ctx.adj_csr = adj_csr;

    const bend_k = std.math.clamp(sp.skin_bend_stiffness, 0.05, 1.0);

    var solved_on_gpu = false;
    if (if (any_env) null else opts.gpu_hook) |hook| {
        const gpu_in: GpuWrapInput = .{ .mesh = mesh, .bvh = bvh_ptr, .extra_bvh = extra_bvh, .bvh_gen = opts.bvh_gen, .grid = grid, .active = active, .bio = bio, .orig_pos = orig_pos, .orig_norm = orig_norm, .edges = edges.items, .adj_off = adj_csr.offsets, .deg = adj_csr.counts, .adj = adj_csr.items, .sp = sp, .substeps = opts.substeps, .polish_rounds = opts.polish_rounds };
        if (hook.solve_fn(hook.ctx, &gpu_in)) {
            solved_on_gpu = true;
            computeVertexNormals(mesh, vnorm);
        } else |err| std.debug.print("[GPU Wrap fallback -> CPU] {s}\n", .{@errorName(err)});
    }

    if (!solved_on_gpu) {
        var e_csr = try Csr(EdgeGather).init(gpa, nv);
        defer e_csr.deinit(gpa);
        for (edges.items) |ed| {
            e_csr.counts[ed.a] += 1;
            e_csr.counts[ed.b] += 1;
        }
        const e_cur = try e_csr.prepare(gpa);
        defer gpa.free(e_cur);
        for (edges.items) |ed| {
            e_csr.push(e_cur, ed.a, .{ .other = ed.b, .rest_len = ed.rest_len, .stiff = ed.stiff, .is_diag = ed.is_diag });
            e_csr.push(e_cur, ed.b, .{ .other = ed.a, .rest_len = ed.rest_len, .stiff = ed.stiff, .is_diag = ed.is_diag });
        }

        var q_csr = try Csr([4]u32).init(gpa, nv);
        defer q_csr.deinit(gpa);
        for (mesh.quads.items) |q| for (q.v) |vi| {
            q_csr.counts[vi] += 1;
        };
        const q_cur = try q_csr.prepare(gpa);
        defer gpa.free(q_cur);
        for (mesh.quads.items) |q| for (q.v) |vi| q_csr.push(q_cur, vi, q.v);

        const ray_needed = try allocZero(u8, gpa, nv, 1);
        defer gpa.free(ray_needed);
        ctx.e_csr = e_csr;
        ctx.q_csr = q_csr;

        const n_substeps: usize = @max(opts.substeps, 1);
        const bend_rounds: usize = if (bend_k > 0.65) 3 else if (bend_k > 0.30) 2 else 1;
        for (0..n_substeps) |sub| {
            const anneal = 1.0 - 0.55 * (@as(f32, @floatFromInt(sub)) / @as(f32, @floatFromInt(n_substeps)));
            const periodic_ray = (sub == 0) or (sub + 1 == n_substeps) or ((sub % 4) == 0);
            if (sub % 2 == 0) ctx.par(nv, 512, SolverCtx.runFastNorm);
            ctx.ray_needed = ray_needed;
            ctx.periodic_ray = periodic_ray;
            ctx.anneal = anneal;
            ctx.par(nv, 64, SolverCtx.runExt);
            ctx.copyPos(tmp_pos);
            ctx.par(nv, 256, SolverCtx.runEdge);
            ctx.taubinPass(bend_rounds, (0.14 + 0.30 * bend_k) * anneal, -1.03, 0.14, 0.34 * anneal, 0.28);
            ctx.strictBarrier(ray_needed, periodic_ray, ctx.bone_min, ctx.soft_min, 2, 0.012, false);
        }

        for (0..opts.polish_rounds) |it| {
            const decay = 1.0 - @as(f32, @floatFromInt(it)) * 0.14;
            ctx.par(nv, 512, SolverCtx.runFastNorm);
            ctx.strictBarrier(ray_needed, (it == 0), ctx.bone_min + 0.0007, ctx.soft_min + 0.0007, 4, 0.015, false);
            ctx.taubinPass(2, (0.24 + 0.24 * bend_k) * decay, -1.02, 0.16, 0.36 * decay, 0.22);
        }
        ctx.par(nv, 512, SolverCtx.runFastNorm);
        ctx.strictBarrier(ray_needed, true, ctx.bone_min, ctx.soft_min, 12, 0.036, true);

        for (0..4) |_| {
            ctx.par(nv, 512, SolverCtx.runFastNorm);
            ctx.copyPos(tmp_pos);
            ctx.par(nv, 512, SolverCtx.runCol);
        }
        ctx.par(nv, 512, SolverCtx.runFastNorm);
        ctx.strictBarrier(null, true, ctx.bone_min, ctx.soft_min, 12, 0.036, true);
    }

    if (!opts.full_audit) {
        var wrapped_fast: usize = 0;
        for (active) |a| wrapped_fast += @intFromBool(a);
        return .{ .wrapped_verts = wrapped_fast };
    }

    const ares = try gpa.alloc(AuditVertRes, nv);
    defer gpa.free(ares);
    ctx.audit_out = ares;
    ctx.par(nv, 128, SolverCtx.runAudit);
    var wrapped_cnt: usize = 0;
    var bone_cnt: usize = 0;
    var gap_sum: f32 = 0;
    var max_pen: f32 = 0;
    for (ares) |r| if (r.active) {
        wrapped_cnt += 1;
        if (r.bone_sup) bone_cnt += 1;
        gap_sum += r.gap;
        if (r.pen > max_pen) max_pen = r.pen;
    };

    var surf = try SkinSurf.build(gpa, mesh, vnorm, active);
    defer surf.deinit();
    const bone_res = auditPokeChunks(bones_mesh.verts.items, &surf);
    const musc_res = auditPokeChunks(muscles_mesh.verts.items, &surf);

    return .{
        .wrapped_verts = wrapped_cnt,
        .mean_tissue_gap_mm = if (wrapped_cnt > 0) (gap_sum / @as(f32, @floatFromInt(wrapped_cnt))) * 1000.0 else 0,
        .max_penetration_mm = max_pen * 1000.0,
        .bone_supported_verts = bone_cnt,
        .exposed_bone_verts = bone_res.count,
        .max_bone_poke_mm = bone_res.max_poke * 1000.0,
        .worst_poke_y = bone_res.worst_y,
        .exposed_muscle_verts = musc_res.count,
        .max_muscle_poke_mm = musc_res.max_poke * 1000.0,
    };
}

pub fn seatVesselsInsideSkin(gpa: std.mem.Allocator, anat: *sys.AnatomyScene, skin: *const QuadMesh) !void {
    const vnorm = try gpa.alloc(Vec3, skin.verts.items.len);
    defer gpa.free(vnorm);
    computeVertexNormals(skin, vnorm);
    var surf = try SkinSurf.build(gpa, skin, vnorm, null);
    defer surf.deinit();

    const target_depth: f32 = 0.0068;
    for (anat.strands.items) |*st| {
        if (st.layer != .vessel) continue;
        for (0..3) |_| {
            for (0..st.n_pts) |i| {
                const info = surf.grid.nearestSkinInfo(st.pts[i]);
                if (!info.found) continue;
                const d_req = target_depth + st.ru[i];
                if (!surf.winding.isInside(st.pts[i])) {
                    st.pts[i] = info.pos.sub(info.norm.mul(d_req));
                } else if (info.dist < d_req) {
                    st.pts[i] = st.pts[i].sub(info.norm.mul(d_req - info.dist));
                }
            }
            if (st.n_pts >= 2) for (0..st.n_pts - 1) |i| for ([3]f32{ 0.25, 0.50, 0.75 }) |frac| {
                const sample = st.pts[i].mul(1.0 - frac).add(st.pts[i + 1].mul(frac));
                const info = surf.grid.nearestSkinInfo(sample);
                if (!info.found) continue;
                const r_s = st.ru[i] * (1.0 - frac) + st.ru[i + 1] * frac;
                const inside = surf.winding.isInside(sample);
                if (!inside or info.dist < target_depth + r_s) {
                    const push = if (!inside) (info.dist + target_depth + r_s) else ((target_depth + r_s) - info.dist);
                    st.pts[i] = st.pts[i].sub(info.norm.mul(push * (1.0 - frac) * 0.90));
                    st.pts[i + 1] = st.pts[i + 1].sub(info.norm.mul(push * frac * 0.90));
                }
            };
        }
    }
}

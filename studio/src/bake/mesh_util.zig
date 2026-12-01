//! Shared manifold quad-strip, tube, and ribbon builders emitting Game-space `BakeVertex` triangles.
const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const Vec3 = math.Vec3;
const BakeVertex = hs.BakeVertex;
const GameBone = hs.GameBone;

pub const BakeMesh = struct {
    gpa: std.mem.Allocator,
    verts: std.ArrayList(BakeVertex) = .empty,
    indices: std.ArrayList(u32) = .empty,

    pub fn init(gpa: std.mem.Allocator) BakeMesh {
        return .{ .gpa = gpa };
    }

    pub fn deinit(self: *BakeMesh) void {
        self.verts.deinit(self.gpa);
        self.indices.deinit(self.gpa);
    }

    pub fn addVert(self: *BakeMesh, v: BakeVertex) !u32 {
        const id: u32 = @intCast(self.verts.items.len);
        try self.verts.append(self.gpa, v);
        return id;
    }

    pub fn addQuad(self: *BakeMesh, a: u32, b: u32, c: u32, d: u32) !void {
        try self.indices.appendSlice(self.gpa, &.{ a, b, c, a, c, d });
    }
};

pub fn u8f(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0.0, 1.0) * 255.0);
}

pub fn linToSrgbByte(lin: f32) u8 {
    const s = std.math.pow(f32, std.math.clamp(lin, 0.0, 1.0), 1.0 / 2.2);
    return u8f(s);
}

pub fn colorBytes(lin_rgb: [3]f32, emissive: f32) [4]u8 {
    return .{ linToSrgbByte(lin_rgb[0]), linToSrgbByte(lin_rgb[1]), linToSrgbByte(lin_rgb[2]), u8f(emissive) };
}

pub fn mix3(a: [3]f32, b: [3]f32, t: f32) [3]f32 {
    const u = std.math.clamp(t, 0.0, 1.0);
    return .{ a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u };
}

pub fn mul3(a: [3]f32, k: f32) [3]f32 {
    return .{ a[0] * k, a[1] * k, a[2] * k };
}

pub const PartStyle = struct {
    col: [3]f32,
    emissive: f32 = 0.0,
    metal: f32 = 0.0,
    rough: f32 = 0.55,
    ao: f32 = 0.92,
    edge: f32 = 0.52,
    mat_id: u8 = hs.MatId.anime_cloth,
    fam_id: u8 = hs.Fam.anime_cloth,
    team_frac: f32 = 0.0,
};

pub fn makeVertex(p: Vec3, n: Vec3, st: PartStyle, b0: GameBone, w0: f32, b1: GameBone) BakeVertex {
    const nn = if (n.dot(n) > 1e-10) n.norm() else Vec3.init(0, 1, 0);
    const w0_u = u8f(w0);
    return .{
        .p = .{ p.x, p.y, p.z },
        .n = .{ nn.x, nn.y, nn.z },
        .color = colorBytes(st.col, st.emissive),
        .mat = .{ u8f(st.metal), u8f(st.rough), u8f(st.ao), u8f(st.edge) },
        .bones = .{ @intFromEnum(b0), @intFromEnum(b1), st.mat_id, st.fam_id },
        .weights = .{ w0_u, 255 - w0_u, 0, u8f(st.team_frac) },
    };
}

/// Emits a closed-ring lofted tube along `rings` (each ring is center + radii + normal bias + bone blend).
pub const RingSpec = struct {
    center: Vec3,
    rx: f32, // Game +X (front/back)
    rz: f32, // Game +Z (right/left)
    tilt_z: f32 = 0.0, // pitch in XY plane
    st: PartStyle,
    b0: GameBone,
    w0: f32 = 1.0,
    b1: GameBone = .hips,
    /// Optional asymmetry along theta (cos = +X front, sin = +Z right).
    flare_front: f32 = 0.0,
    flare_back: f32 = 0.0,
};

pub fn addLoftedTube(out: *BakeMesh, rings: []const RingSpec, segs: usize, cap_top: bool, cap_bot: bool) !void {
    if (rings.len < 2 or segs < 3) return;
    const base_v: u32 = @intCast(out.verts.items.len);
    const stride: u32 = @intCast(segs);

    for (rings) |rg| {
        const ct = @cos(rg.tilt_z);
        const st_a = @sin(rg.tilt_z);
        for (0..segs) |si| {
            const ang = @as(f32, @floatFromInt(si)) * std.math.tau / @as(f32, @floatFromInt(segs));
            const ca = @cos(ang);
            const sa = @sin(ang);
            const fl = if (ca > 0) rg.flare_front * ca else rg.flare_back * (-ca);
            const lx = ca * (rg.rx + fl);
            const lz = sa * rg.rz;
            const p = Vec3.init(
                rg.center.x + lx * ct,
                rg.center.y + lx * st_a,
                rg.center.z + lz,
            );
            const n = Vec3.init(ca / @max(rg.rx, 0.01) * ct, ca / @max(rg.rx, 0.01) * st_a, sa / @max(rg.rz, 0.01)).norm();
            _ = try out.addVert(makeVertex(p, n, rg.st, rg.b0, rg.w0, rg.b1));
        }
    }

    for (0..rings.len - 1) |ri| {
        const r0 = base_v + @as(u32, @intCast(ri)) * stride;
        const r1 = r0 + stride;
        for (0..segs) |si| {
            const sn: u32 = @intCast((si + 1) % segs);
            const s0: u32 = @intCast(si);
            try out.addQuad(r0 + s0, r0 + sn, r1 + sn, r1 + s0);
        }
    }

    if (cap_bot) {
        const rg = rings[0];
        const c_id = try out.addVert(makeVertex(rg.center, Vec3.init(0, -1, 0), rg.st, rg.b0, rg.w0, rg.b1));
        for (0..segs) |si| {
            const s0: u32 = @intCast(si);
            const sn: u32 = @intCast((si + 1) % segs);
            try out.indices.appendSlice(out.gpa, &.{ c_id, base_v + sn, base_v + s0 });
        }
    }
    if (cap_top) {
        const rg = rings[rings.len - 1];
        const r_top = base_v + @as(u32, @intCast(rings.len - 1)) * stride;
        const c_id = try out.addVert(makeVertex(rg.center, Vec3.init(0, 1, 0), rg.st, rg.b0, rg.w0, rg.b1));
        for (0..segs) |si| {
            const s0: u32 = @intCast(si);
            const sn: u32 = @intCast((si + 1) % segs);
            try out.indices.appendSlice(out.gpa, &.{ c_id, r_top + s0, r_top + sn });
        }
    }
}

/// Emits a solid extruded curved plate/ribbon (with front + back thickness so it never shows backface holes).
pub const RibbonNode = struct {
    p: Vec3,
    right: Vec3,
    half_w: f32,
    thick: f32,
    st: PartStyle,
    b0: GameBone,
    w0: f32 = 1.0,
    b1: GameBone = .chest,
};

pub fn addThickRibbon(out: *BakeMesh, nodes: []const RibbonNode) !void {
    if (nodes.len < 2) return;
    const base_v: u32 = @intCast(out.verts.items.len);
    // 4 verts per node: front-left, front-right, back-right, back-left
    for (nodes, 0..) |nd, i| {
        const tang = if (i + 1 < nodes.len)
            nodes[i + 1].p.sub(nd.p).norm()
        else
            nd.p.sub(nodes[i - 1].p).norm();
        const r = nd.right.norm();
        const n = tang.cross(r).norm();
        const fl = nd.p.sub(r.mul(nd.half_w)).add(n.mul(nd.thick * 0.5));
        const fr = nd.p.add(r.mul(nd.half_w)).add(n.mul(nd.thick * 0.5));
        const br = nd.p.add(r.mul(nd.half_w)).sub(n.mul(nd.thick * 0.5));
        const bl = nd.p.sub(r.mul(nd.half_w)).sub(n.mul(nd.thick * 0.5));
        _ = try out.addVert(makeVertex(fl, n.sub(r.mul(0.25)), nd.st, nd.b0, nd.w0, nd.b1));
        _ = try out.addVert(makeVertex(fr, n.add(r.mul(0.25)), nd.st, nd.b0, nd.w0, nd.b1));
        _ = try out.addVert(makeVertex(br, n.mul(-1).add(r.mul(0.25)), nd.st, nd.b0, nd.w0, nd.b1));
        _ = try out.addVert(makeVertex(bl, n.mul(-1).sub(r.mul(0.25)), nd.st, nd.b0, nd.w0, nd.b1));
    }

    for (0..nodes.len - 1) |i| {
        const a = base_v + @as(u32, @intCast(i)) * 4;
        const b = a + 4;
        for (0..4) |side| {
            const s0: u32 = @intCast(side);
            const s1: u32 = @intCast((side + 1) % 4);
            try out.addQuad(a + s0, a + s1, b + s1, b + s0);
        }
    }
    // End caps
    try out.addQuad(base_v + 0, base_v + 3, base_v + 2, base_v + 1);
    const e = base_v + @as(u32, @intCast(nodes.len - 1)) * 4;
    try out.addQuad(e + 0, e + 1, e + 2, e + 3);
}

/// Emits an oriented rounded box / slab in Game bind space.
pub fn addBox(
    out: *BakeMesh,
    center: Vec3,
    axis_x: Vec3,
    axis_y: Vec3,
    half: [3]f32,
    st: PartStyle,
    b: GameBone,
) !void {
    const ax = axis_x.norm();
    const ay_raw = axis_y.sub(ax.mul(axis_y.dot(ax)));
    const ay = if (ay_raw.dot(ay_raw) > 1e-8) ay_raw.norm() else Vec3.init(0, 1, 0);
    const az = ax.cross(ay).norm();

    const signs = [8][3]f32{
        .{ -1, -1, -1 }, .{ 1, -1, -1 }, .{ 1, 1, -1 }, .{ -1, 1, -1 },
        .{ -1, -1, 1 },  .{ 1, -1, 1 },  .{ 1, 1, 1 },  .{ -1, 1, 1 },
    };
    var corners: [8]Vec3 = undefined;
    for (signs, 0..) |sg, i| {
        corners[i] = center
            .add(ax.mul(sg[0] * half[0]))
            .add(ay.mul(sg[1] * half[1]))
            .add(az.mul(sg[2] * half[2]));
    }
    const faces = [6]struct { idx: [4]usize, n: Vec3 }{
        .{ .idx = .{ 1, 2, 6, 5 }, .n = ax }, // +X
        .{ .idx = .{ 4, 7, 3, 0 }, .n = ax.mul(-1) }, // -X
        .{ .idx = .{ 3, 7, 6, 2 }, .n = ay }, // +Y
        .{ .idx = .{ 0, 1, 5, 4 }, .n = ay.mul(-1) }, // -Y
        .{ .idx = .{ 4, 5, 6, 7 }, .n = az }, // +Z
        .{ .idx = .{ 0, 3, 2, 1 }, .n = az.mul(-1) }, // -Z
    };
    for (faces) |f| {
        const base_v: u32 = @intCast(out.verts.items.len);
        for (f.idx) |ci| {
            _ = try out.addVert(makeVertex(corners[ci], f.n, st, b, 1.0, b));
        }
        try out.addQuad(base_v + 0, base_v + 1, base_v + 2, base_v + 3);
    }
}

/// Emits a tapered polygonal prism / blade / horn along a spine of points.
pub fn addOctPrism(
    out: *BakeMesh,
    p0: Vec3,
    p1: Vec3,
    r0: [2]f32, // (front/back X, side Z)
    r1: [2]f32,
    segs: usize,
    st: PartStyle,
    b: GameBone,
) !void {
    const rings = [2]RingSpec{
        .{ .center = p0, .rx = r0[0], .rz = r0[1], .st = st, .b0 = b },
        .{ .center = p1, .rx = r1[0], .rz = r1[1], .st = st, .b0 = b },
    };
    try addLoftedTube(out, &rings, segs, true, true);
}

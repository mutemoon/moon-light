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

    pub fn addTri(self: *BakeMesh, a: u32, b: u32, c: u32) !void {
        try self.indices.appendSlice(self.gpa, &.{ a, b, c });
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
    pal_slot: u8 = 0,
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
        .weights = .{ w0_u, 255 - w0_u, st.pal_slot, u8f(st.team_frac) },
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

/// Emits a tapered polygonal prism oriented along an arbitrary axis `p0 -> p1`.
pub fn addOrientedPrism(
    out: *BakeMesh,
    p0: Vec3,
    p1: Vec3,
    ref_dir: Vec3,
    r0: [2]f32,
    r1: [2]f32,
    segs: usize,
    st: PartStyle,
    b: GameBone,
) !void {
    if (segs < 3) return;
    const diff = p1.sub(p0);
    if (diff.dot(diff) < 1e-10) return;
    const axis = diff.norm();
    const u_raw = ref_dir.sub(axis.mul(ref_dir.dot(axis)));
    const u = if (u_raw.dot(u_raw) > 1e-8) u_raw.norm() else blk: {
        const fb = if (@abs(axis.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
        break :blk fb.sub(axis.mul(fb.dot(axis))).norm();
    };
    const v = axis.cross(u).norm();

    const base_v: u32 = @intCast(out.verts.items.len);
    const stride: u32 = @intCast(segs);
    const centers = [2]Vec3{ p0, p1 };
    const radii = [2][2]f32{ r0, r1 };
    for (0..2) |ri| {
        for (0..segs) |si| {
            const ang = (@as(f32, @floatFromInt(si)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(segs));
            const ca = @cos(ang);
            const sa = @sin(ang);
            const p = centers[ri].add(u.mul(ca * radii[ri][0])).add(v.mul(sa * radii[ri][1]));
            const n = u.mul(ca / @max(radii[ri][0], 0.005)).add(v.mul(sa / @max(radii[ri][1], 0.005))).norm();
            _ = try out.addVert(makeVertex(p, n, st, b, 1.0, b));
        }
    }
    for (0..segs) |si| {
        const s0: u32 = @intCast(si);
        const sn: u32 = @intCast((si + 1) % segs);
        try out.addQuad(base_v + s0, base_v + sn, base_v + stride + sn, base_v + stride + s0);
    }
    // Crisp flat-normal end caps
    const c0 = try out.addVert(makeVertex(p0, axis.mul(-1), st, b, 1.0, b));
    const cap0_base: u32 = @intCast(out.verts.items.len);
    for (0..segs) |si| {
        const ang = (@as(f32, @floatFromInt(si)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(segs));
        const p = p0.add(u.mul(@cos(ang) * r0[0])).add(v.mul(@sin(ang) * r0[1]));
        _ = try out.addVert(makeVertex(p, axis.mul(-1), st, b, 1.0, b));
    }
    for (0..segs) |si| {
        const s0: u32 = @intCast(si);
        const sn: u32 = @intCast((si + 1) % segs);
        try out.addTri(c0, cap0_base + sn, cap0_base + s0);
    }
    const c1 = try out.addVert(makeVertex(p1, axis, st, b, 1.0, b));
    const cap1_base: u32 = @intCast(out.verts.items.len);
    for (0..segs) |si| {
        const ang = (@as(f32, @floatFromInt(si)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(segs));
        const p = p1.add(u.mul(@cos(ang) * r1[0])).add(v.mul(@sin(ang) * r1[1]));
        _ = try out.addVert(makeVertex(p, axis, st, b, 1.0, b));
    }
    for (0..segs) |si| {
        const s0: u32 = @intCast(si);
        const sn: u32 = @intCast((si + 1) % segs);
        try out.addTri(c1, cap1_base + s0, cap1_base + sn);
    }
}

/// Two-sided ribbon with crisp split materials for outer (`+n`) and inner (`-n`) surfaces (zero color bleed).
pub const TwoFaceNode = struct {
    p: Vec3,
    right: Vec3,
    half_w: f32,
    thick: f32,
    st_front: PartStyle,
    st_back: PartStyle,
    st_edge: PartStyle,
    b0: GameBone,
    w0: f32 = 1.0,
    b1: GameBone = .chest,
    /// Optional center outward arch (+n) for curved flowing mantles.
    arch: f32 = 0.0,
};

pub fn addTwoFaceRibbon(out: *BakeMesh, nodes: []const TwoFaceNode) !void {
    if (nodes.len < 2) return;
    // 3 columns across width (left, mid, right) so arched cloaks read smoothly without flat creases.
    const cols: usize = 3;
    const base_f: u32 = @intCast(out.verts.items.len);
    for (nodes, 0..) |nd, i| {
        const tang = if (i + 1 < nodes.len) nodes[i + 1].p.sub(nd.p).norm() else nd.p.sub(nodes[i - 1].p).norm();
        const r = nd.right.norm();
        const n = tang.cross(r).norm();
        const ts = [3]f32{ -1.0, 0.0, 1.0 };
        for (ts) |t| {
            const lift = nd.arch * (1.0 - t * t);
            const p = nd.p.add(r.mul(t * nd.half_w)).add(n.mul(nd.thick * 0.5 + lift));
            const nn = n.add(r.mul(t * 0.22)).norm();
            _ = try out.addVert(makeVertex(p, nn, nd.st_front, nd.b0, nd.w0, nd.b1));
        }
    }
    const base_b: u32 = @intCast(out.verts.items.len);
    for (nodes, 0..) |nd, i| {
        const tang = if (i + 1 < nodes.len) nodes[i + 1].p.sub(nd.p).norm() else nd.p.sub(nodes[i - 1].p).norm();
        const r = nd.right.norm();
        const n = tang.cross(r).norm();
        const ts = [3]f32{ -1.0, 0.0, 1.0 };
        for (ts) |t| {
            const lift = nd.arch * (1.0 - t * t);
            const p = nd.p.add(r.mul(t * nd.half_w)).add(n.mul(-nd.thick * 0.5 + lift));
            const nn = n.mul(-1).add(r.mul(t * 0.22)).norm();
            _ = try out.addVert(makeVertex(p, nn, nd.st_back, nd.b0, nd.w0, nd.b1));
        }
    }
    const base_e: u32 = @intCast(out.verts.items.len);
    for (nodes, 0..) |nd, i| {
        const tang = if (i + 1 < nodes.len) nodes[i + 1].p.sub(nd.p).norm() else nd.p.sub(nodes[i - 1].p).norm();
        const r = nd.right.norm();
        const n = tang.cross(r).norm();
        const fl = nd.p.sub(r.mul(nd.half_w)).add(n.mul(nd.thick * 0.5));
        const bl = nd.p.sub(r.mul(nd.half_w)).sub(n.mul(nd.thick * 0.5));
        const fr = nd.p.add(r.mul(nd.half_w)).add(n.mul(nd.thick * 0.5));
        const br = nd.p.add(r.mul(nd.half_w)).sub(n.mul(nd.thick * 0.5));
        _ = try out.addVert(makeVertex(fl, r.mul(-1), nd.st_edge, nd.b0, nd.w0, nd.b1));
        _ = try out.addVert(makeVertex(bl, r.mul(-1), nd.st_edge, nd.b0, nd.w0, nd.b1));
        _ = try out.addVert(makeVertex(fr, r, nd.st_edge, nd.b0, nd.w0, nd.b1));
        _ = try out.addVert(makeVertex(br, r, nd.st_edge, nd.b0, nd.w0, nd.b1));
    }

    const c32: u32 = @intCast(cols);
    for (0..nodes.len - 1) |i| {
        const f0 = base_f + @as(u32, @intCast(i)) * c32;
        const f1 = f0 + c32;
        const b0 = base_b + @as(u32, @intCast(i)) * c32;
        const b1 = b0 + c32;
        for (0..cols - 1) |ci| {
            const c = @as(u32, @intCast(ci));
            try out.addQuad(f0 + c, f1 + c, f1 + c + 1, f0 + c + 1);
            try out.addQuad(b0 + c, b0 + c + 1, b1 + c + 1, b1 + c);
        }
        const e0 = base_e + @as(u32, @intCast(i)) * 4;
        const e1 = e0 + 4;
        try out.addQuad(e0 + 0, e0 + 1, e1 + 1, e1 + 0); // left rim (-r)
        try out.addQuad(e0 + 2, e1 + 2, e1 + 3, e0 + 3); // right rim (+r)
    }
    // Bottom edge strip closing the hem cleanly
    const last: u32 = @intCast(nodes.len - 1);
    const fl_b = base_f + last * c32;
    const bl_b = base_b + last * c32;
    for (0..cols - 1) |ci| {
        const c = @as(u32, @intCast(ci));
        try out.addQuad(fl_b + c, bl_b + c, bl_b + c + 1, fl_b + c + 1);
    }
}

/// Emits a sharp 4-faceted 3D diamond crystal protruding along `+out_n`.
pub fn addFacetedGem(
    out: *BakeMesh,
    center: Vec3,
    out_n: Vec3,
    up: Vec3,
    half_w: f32,
    half_h: f32,
    depth: f32,
    st: PartStyle,
    b: GameBone,
) !void {
    const n = out_n.norm();
    const u_raw = up.sub(n.mul(up.dot(n)));
    const u = if (u_raw.dot(u_raw) > 1e-8) u_raw.norm() else Vec3.init(0, 1, 0);
    const r = u.cross(n).norm();
    const pts = [4]Vec3{
        center.add(u.mul(half_h)),
        center.sub(r.mul(half_w)),
        center.sub(u.mul(half_h)),
        center.add(r.mul(half_w)),
    };
    const apex = center.add(n.mul(depth));
    for (0..4) |i| {
        const p1 = pts[i];
        const p2 = pts[(i + 1) % 4];
        const fnrm = p1.sub(apex).cross(p2.sub(apex)).norm();
        const v0 = try out.addVert(makeVertex(apex, fnrm, st, b, 1.0, b));
        const v1 = try out.addVert(makeVertex(p1, fnrm, st, b, 1.0, b));
        const v2 = try out.addVert(makeVertex(p2, fnrm, st, b, 1.0, b));
        try out.addTri(v0, v1, v2);
    }
}

/// Emits a double-beveled elongated diamond shield monolith with bronze outer border, dark inner facets, and glowing amber diamond core.
pub fn addDiamondShield(
    out: *BakeMesh,
    center: Vec3,
    out_n: Vec3,
    up: Vec3,
    half_w: f32,
    half_h: f32,
    half_t: f32,
    st_body: PartStyle,
    st_frame: PartStyle,
    st_core: PartStyle,
    b: GameBone,
) !void {
    const n = out_n.norm();
    const u_raw = up.sub(n.mul(up.dot(n)));
    const u = if (u_raw.dot(u_raw) > 1e-8) u_raw.norm() else Vec3.init(0, 1, 0);
    const r = u.cross(n).norm();
    const dirs = [4]Vec3{
        u.mul(half_h),
        r.mul(-half_w),
        u.mul(-half_h),
        r.mul(half_w),
    };
    const inner_k: f32 = 0.72;
    const frame_t = half_t * 0.55;
    // Outer beveled bronze perimeter frame (front + back bevels meeting at sharp diamond edge)
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const sn = n.mul(side);
        for (0..4) |i| {
            const j = (i + 1) % 4;
            const o0 = center.add(dirs[i]);
            const o1 = center.add(dirs[j]);
            const in0 = center.add(dirs[i].mul(inner_k)).add(sn.mul(frame_t));
            const in1 = center.add(dirs[j].mul(inner_k)).add(sn.mul(frame_t));
            const fnrm = if (side > 0) o1.sub(o0).cross(in0.sub(o0)).norm() else in0.sub(o0).cross(o1.sub(o0)).norm();
            const v0 = try out.addVert(makeVertex(o0, fnrm, st_frame, b, 1.0, b));
            const v1 = try out.addVert(makeVertex(o1, fnrm, st_frame, b, 1.0, b));
            const v2 = try out.addVert(makeVertex(in1, fnrm, st_frame, b, 1.0, b));
            const v3 = try out.addVert(makeVertex(in0, fnrm, st_frame, b, 1.0, b));
            if (side > 0) try out.addQuad(v0, v1, v2, v3) else try out.addQuad(v0, v3, v2, v1);

            // Inner dark obsidian diamond sloping smoothly to raised center ridge
            const apex = center.add(sn.mul(half_t));
            const bnrm = if (side > 0) in0.sub(apex).cross(in1.sub(apex)).norm() else in1.sub(apex).cross(in0.sub(apex)).norm();
            const bv0 = try out.addVert(makeVertex(apex, bnrm, st_body, b, 1.0, b));
            const bv1 = try out.addVert(makeVertex(in0, bnrm, st_body, b, 1.0, b));
            const bv2 = try out.addVert(makeVertex(in1, bnrm, st_body, b, 1.0, b));
            if (side > 0) try out.addTri(bv0, bv1, bv2) else try out.addTri(bv0, bv2, bv1);
        }
        // Faceted glowing amber diamond core protruding cleanly on both sides
        try addFacetedGem(out, center.add(sn.mul(half_t * 0.72)), sn, u, half_w * 0.34, half_h * 0.32, half_t * 0.85, st_core, b);
    }
}

pub const addTwoSidedRibbon = addTwoFaceRibbon;

pub fn addCylinderLimb(out: *BakeMesh, p0: Vec3, p1: Vec3, r0: [2]f32, r1: [2]f32, segs: usize, st: PartStyle, b: GameBone) !void {
    try addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), r0, r1, segs, st, b);
}

pub fn addSphere(out: *BakeMesh, center: Vec3, r: f32, segs: usize, st: PartStyle, b: GameBone) !void {
    const rings = [_]RingSpec{
        .{ .center = center.add(Vec3.init(0, -0.96 * r, 0)), .rx = 0.22 * r, .rz = 0.22 * r, .st = st, .b0 = b },
        .{ .center = center.add(Vec3.init(0, -0.66 * r, 0)), .rx = 0.75 * r, .rz = 0.75 * r, .st = st, .b0 = b },
        .{ .center = center, .rx = r, .rz = r, .st = st, .b0 = b },
        .{ .center = center.add(Vec3.init(0, 0.66 * r, 0)), .rx = 0.75 * r, .rz = 0.75 * r, .st = st, .b0 = b },
        .{ .center = center.add(Vec3.init(0, 0.96 * r, 0)), .rx = 0.22 * r, .rz = 0.22 * r, .st = st, .b0 = b },
    };
    try addLoftedTube(out, &rings, segs, true, true);
}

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

pub fn v3(x: f32, y: f32, z: f32) Vec3 {
    return Vec3.init(x, y, z);
}

pub fn shade(k: f32) [3]f32 {
    const lin = std.math.pow(f32, k, 2.2);
    return .{ lin, lin, lin };
}

pub fn slotStyle(slot: u8, mul: f32, metal: f32, rough: f32, ao: f32, edge: f32, team: f32, emissive: f32, base_mat: u8, base_fam: u8) PartStyle {
    const fam_id: u8 = if (emissive > 0.05) hs.Fam.glow else if (metal > 0.4) hs.Fam.anime_metal else if (slot == 1) hs.Fam.anime_skin else base_fam;
    const mat_id: u8 = if (emissive > 0.05) hs.MatId.anime_glow else if (team > 0.1) hs.MatId.anime_cloth_team else if (metal > 0.4) hs.MatId.anime_metal else if (slot == 1) hs.MatId.anime_skin else base_mat;
    return .{ .col = shade(mul), .emissive = emissive, .metal = metal, .rough = rough, .ao = ao, .edge = edge, .mat_id = mat_id, .fam_id = fam_id, .team_frac = team, .pal_slot = slot };
}

pub fn modSlot(slot: u8, mul: f32, metal: f32, rough: f32, edge: f32, em: f32, team: f32, is_hair: bool) PartStyle {
    return slotStyle(slot, mul, metal, rough, 0.94, edge, team, em, if (is_hair) hs.MatId.anime_hair else hs.MatId.anime_cloth, if (is_hair) hs.Fam.anime_hair else hs.Fam.anime_cloth);
}

pub fn bakePair(gpa: std.mem.Allocator, ctx: anytype, build_fn: fn (*BakeMesh, @TypeOf(ctx), u8) anyerror!void) ![2]hs.BakedOutput {
    var pair: [2]hs.BakedOutput = undefined;
    for (0..2) |li| {
        var out = BakeMesh.init(gpa);
        errdefer out.deinit();
        try build_fn(&out, ctx, @intCast(li));
        pair[li] = .{ .verts = try out.verts.toOwnedSlice(gpa), .indices = try out.indices.toOwnedSlice(gpa) };
    }
    return pair;
}

pub fn orthoFrame(axis_in: Vec3, ref_in: Vec3) struct { n: Vec3, u: Vec3, v: Vec3 } {
    const n = axis_in.norm();
    const u_raw = ref_in.sub(n.mul(ref_in.dot(n)));
    const u = if (u_raw.dot(u_raw) > 1e-8) u_raw.norm() else blk: {
        const fb = if (@abs(n.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
        break :blk fb.sub(n.mul(fb.dot(n))).norm();
    };
    return .{ .n = n, .u = u, .v = n.cross(u).norm() };
}

fn ribbonFrame(nodes: anytype, i: usize) struct { r: Vec3, n: Vec3 } {
    const nd = nodes[i];
    const tang = if (i + 1 < nodes.len) nodes[i + 1].p.sub(nd.p).norm() else nd.p.sub(nodes[i - 1].p).norm();
    const r = nd.right.norm();
    return .{ .r = r, .n = tang.cross(r).norm() };
}

pub const PartStyle = struct { col: [3]f32, emissive: f32 = 0.0, metal: f32 = 0.0, rough: f32 = 0.55, ao: f32 = 0.92, edge: f32 = 0.52, mat_id: u8 = hs.MatId.anime_cloth, fam_id: u8 = hs.Fam.anime_cloth, team_frac: f32 = 0.0, pal_slot: u8 = 0 };

pub fn makeVertex(p: Vec3, n: Vec3, st: PartStyle, b0: GameBone, w0: f32, b1: GameBone) BakeVertex {
    const nn = if (n.dot(n) > 1e-10) n.norm() else Vec3.init(0, 1, 0);
    const w0_u = u8f(w0);
    return .{ .p = .{ p.x, p.y, p.z }, .n = hs.packNormal(nn.x, nn.y, nn.z), .color = colorBytes(st.col, st.emissive), .mat = .{ u8f(st.metal), u8f(st.rough), u8f(st.ao), u8f(st.edge) }, .bones = .{ @backingInt(b0), @backingInt(b1), st.mat_id, st.fam_id }, .weights = .{ w0_u, 255 - w0_u, st.pal_slot, u8f(st.team_frac) } };
}

pub const RingSpec = struct { center: Vec3, rx: f32, rz: f32, tilt_z: f32 = 0.0, st: PartStyle, b0: GameBone, w0: f32 = 1.0, b1: GameBone = .hips, flare_front: f32 = 0.0, flare_back: f32 = 0.0 };

fn addFanTris(out: *BakeMesh, c_id: u32, r_base: u32, segs: usize, rev: bool) !void {
    for (0..segs) |si| {
        const s0: u32 = @intCast(si);
        const sn: u32 = @intCast((si + 1) % segs);
        try out.indices.appendSlice(out.gpa, if (rev) &.{ c_id, r_base + sn, r_base + s0 } else &.{ c_id, r_base + s0, r_base + sn });
    }
}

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
            const p = Vec3.init(rg.center.x + lx * ct, rg.center.y + lx * st_a, rg.center.z + sa * rg.rz);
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
    for ([2]struct { do: bool, idx: usize, ny: f32, r_base: u32 }{
        .{ .do = cap_bot, .idx = 0, .ny = -1, .r_base = base_v },
        .{ .do = cap_top, .idx = rings.len - 1, .ny = 1, .r_base = base_v + @as(u32, @intCast(rings.len - 1)) * stride },
    }) |cp| if (cp.do) {
        const rg = rings[cp.idx];
        const c_id = try out.addVert(makeVertex(rg.center, Vec3.init(0, cp.ny, 0), rg.st, rg.b0, rg.w0, rg.b1));
        try addFanTris(out, c_id, cp.r_base, segs, cp.ny < 0);
    };
}

pub const RibbonNode = struct { p: Vec3, right: Vec3, half_w: f32, thick: f32, st: PartStyle, b0: GameBone, w0: f32 = 1.0, b1: GameBone = .chest };

pub fn addThickRibbon(out: *BakeMesh, nodes: []const RibbonNode) !void {
    if (nodes.len < 2) return;
    const base_v: u32 = @intCast(out.verts.items.len);
    for (nodes, 0..) |nd, i| {
        const rf = ribbonFrame(nodes, i);
        const r = rf.r;
        const n = rf.n;
        const pts = [4]Vec3{ nd.p.sub(r.mul(nd.half_w)).add(n.mul(nd.thick * 0.5)), nd.p.add(r.mul(nd.half_w)).add(n.mul(nd.thick * 0.5)), nd.p.add(r.mul(nd.half_w)).sub(n.mul(nd.thick * 0.5)), nd.p.sub(r.mul(nd.half_w)).sub(n.mul(nd.thick * 0.5)) };
        const nrms = [4]Vec3{ n.sub(r.mul(0.25)), n.add(r.mul(0.25)), n.mul(-1).add(r.mul(0.25)), n.mul(-1).sub(r.mul(0.25)) };
        for (0..4) |k| _ = try out.addVert(makeVertex(pts[k], nrms[k], nd.st, nd.b0, nd.w0, nd.b1));
    }
    for (0..nodes.len - 1) |i| {
        const a = base_v + @as(u32, @intCast(i)) * 4;
        for (0..4) |side| {
            const s0: u32 = @intCast(side);
            const s1: u32 = @intCast((side + 1) % 4);
            try out.addQuad(a + s0, a + s1, a + 4 + s1, a + 4 + s0);
        }
    }
    try out.addQuad(base_v + 0, base_v + 3, base_v + 2, base_v + 1);
    const e = base_v + @as(u32, @intCast(nodes.len - 1)) * 4;
    try out.addQuad(e + 0, e + 1, e + 2, e + 3);
}

pub fn addBox(out: *BakeMesh, center: Vec3, axis_x: Vec3, axis_y: Vec3, half: [3]f32, st: PartStyle, b: GameBone) !void {
    const fr = orthoFrame(axis_x, axis_y);
    const signs = [8][3]f32{ .{ -1, -1, -1 }, .{ 1, -1, -1 }, .{ 1, 1, -1 }, .{ -1, 1, -1 }, .{ -1, -1, 1 }, .{ 1, -1, 1 }, .{ 1, 1, 1 }, .{ -1, 1, 1 } };
    var corners: [8]Vec3 = undefined;
    for (signs, 0..) |sg, i| corners[i] = center.add(fr.n.mul(sg[0] * half[0])).add(fr.u.mul(sg[1] * half[1])).add(fr.v.mul(sg[2] * half[2]));
    const faces = [6]struct { idx: [4]usize, n: Vec3 }{
        .{ .idx = .{ 1, 2, 6, 5 }, .n = fr.n }, .{ .idx = .{ 4, 7, 3, 0 }, .n = fr.n.mul(-1) },
        .{ .idx = .{ 3, 7, 6, 2 }, .n = fr.u }, .{ .idx = .{ 0, 1, 5, 4 }, .n = fr.u.mul(-1) },
        .{ .idx = .{ 4, 5, 6, 7 }, .n = fr.v }, .{ .idx = .{ 0, 3, 2, 1 }, .n = fr.v.mul(-1) },
    };
    for (faces) |f| {
        const base_v: u32 = @intCast(out.verts.items.len);
        for (f.idx) |ci| _ = try out.addVert(makeVertex(corners[ci], f.n, st, b, 1.0, b));
        try out.addQuad(base_v, base_v + 1, base_v + 2, base_v + 3);
    }
}

pub fn addOctPrism(out: *BakeMesh, p0: Vec3, p1: Vec3, r0: [2]f32, r1: [2]f32, segs: usize, st: PartStyle, b: GameBone) !void {
    try addLoftedTube(out, &.{ .{ .center = p0, .rx = r0[0], .rz = r0[1], .st = st, .b0 = b }, .{ .center = p1, .rx = r1[0], .rz = r1[1], .st = st, .b0 = b } }, segs, true, true);
}

pub fn addOrientedPrism(out: *BakeMesh, p0: Vec3, p1: Vec3, ref_dir: Vec3, r0: [2]f32, r1: [2]f32, segs: usize, st: PartStyle, b: GameBone) !void {
    if (segs < 3) return;
    const diff = p1.sub(p0);
    if (diff.dot(diff) < 1e-10) return;
    const fr = orthoFrame(diff, ref_dir);
    const base_v: u32 = @intCast(out.verts.items.len);
    const stride: u32 = @intCast(segs);
    const caps = [2]struct { p: Vec3, r: [2]f32, s: f32 }{ .{ .p = p0, .r = r0, .s = -1 }, .{ .p = p1, .r = r1, .s = 1 } };
    for (caps) |cp| for (0..segs) |si| {
        const ang = (@as(f32, @floatFromInt(si)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(segs));
        const ca = @cos(ang);
        const sa = @sin(ang);
        const p = cp.p.add(fr.u.mul(ca * cp.r[0])).add(fr.v.mul(sa * cp.r[1]));
        const n = fr.u.mul(ca / @max(cp.r[0], 0.005)).add(fr.v.mul(sa / @max(cp.r[1], 0.005))).norm();
        _ = try out.addVert(makeVertex(p, n, st, b, 1.0, b));
    };
    for (0..segs) |si| {
        const s0: u32 = @intCast(si);
        const sn: u32 = @intCast((si + 1) % segs);
        try out.addQuad(base_v + s0, base_v + sn, base_v + stride + sn, base_v + stride + s0);
    }
    for (caps) |cp| {
        const cn = fr.n.mul(cp.s);
        const c_v = try out.addVert(makeVertex(cp.p, cn, st, b, 1.0, b));
        const cap_base: u32 = @intCast(out.verts.items.len);
        for (0..segs) |si| {
            const ang = (@as(f32, @floatFromInt(si)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(segs));
            _ = try out.addVert(makeVertex(cp.p.add(fr.u.mul(@cos(ang) * cp.r[0])).add(fr.v.mul(@sin(ang) * cp.r[1])), cn, st, b, 1.0, b));
        }
        try addFanTris(out, c_v, cap_base, segs, cp.s < 0);
    }
}

pub const TwoFaceNode = struct { p: Vec3, right: Vec3, half_w: f32, thick: f32, st_front: PartStyle, st_back: PartStyle, st_edge: PartStyle, b0: GameBone, w0: f32 = 1.0, b1: GameBone = .chest, arch: f32 = 0.0 };

pub fn addTwoFaceRibbon(out: *BakeMesh, nodes: []const TwoFaceNode) !void {
    if (nodes.len < 2) return;
    var face_base: [2]u32 = undefined;
    for ([2]f32{ 1, -1 }, 0..) |fs, fi| {
        face_base[fi] = @intCast(out.verts.items.len);
        for (nodes, 0..) |nd, i| {
            const rf = ribbonFrame(nodes, i);
            const st = if (fs > 0) nd.st_front else nd.st_back;
            for ([3]f32{ -1.0, 0.0, 1.0 }) |t| {
                const p = nd.p.add(rf.r.mul(t * nd.half_w)).add(rf.n.mul(fs * nd.thick * 0.5 + nd.arch * (1.0 - t * t)));
                _ = try out.addVert(makeVertex(p, rf.n.mul(fs).add(rf.r.mul(t * 0.22)).norm(), st, nd.b0, nd.w0, nd.b1));
            }
        }
    }
    const base_e: u32 = @intCast(out.verts.items.len);
    for (nodes, 0..) |nd, i| {
        const rf = ribbonFrame(nodes, i);
        for ([2]f32{ -1, 1 }) |rs| for ([2]f32{ 1, -1 }) |ns| {
            _ = try out.addVert(makeVertex(nd.p.add(rf.r.mul(rs * nd.half_w)).add(rf.n.mul(ns * nd.thick * 0.5)), rf.r.mul(rs), nd.st_edge, nd.b0, nd.w0, nd.b1));
        };
    }
    for (0..nodes.len - 1) |i| {
        const f0 = face_base[0] + @as(u32, @intCast(i)) * 3;
        const b0 = face_base[1] + @as(u32, @intCast(i)) * 3;
        for (0..2) |ci| {
            const c: u32 = @intCast(ci);
            try out.addQuad(f0 + c, f0 + 3 + c, f0 + 3 + c + 1, f0 + c + 1);
            try out.addQuad(b0 + c, b0 + c + 1, b0 + 3 + c + 1, b0 + 3 + c);
        }
        const e0 = base_e + @as(u32, @intCast(i)) * 4;
        try out.addQuad(e0, e0 + 1, e0 + 5, e0 + 4);
        try out.addQuad(e0 + 2, e0 + 6, e0 + 7, e0 + 3);
    }
    const last: u32 = @intCast(nodes.len - 1);
    for (0..2) |ci| {
        const c: u32 = @intCast(ci);
        try out.addQuad(face_base[0] + last * 3 + c, face_base[1] + last * 3 + c, face_base[1] + last * 3 + c + 1, face_base[0] + last * 3 + c + 1);
    }
}

fn addPyrFace(out: *BakeMesh, apex: Vec3, p1: Vec3, p2: Vec3, st: PartStyle, b: GameBone, rev: bool) !void {
    const fnrm = if (!rev) p1.sub(apex).cross(p2.sub(apex)).norm() else p2.sub(apex).cross(p1.sub(apex)).norm();
    const v0 = try out.addVert(makeVertex(apex, fnrm, st, b, 1.0, b));
    _ = try out.addVert(makeVertex(p1, fnrm, st, b, 1.0, b));
    _ = try out.addVert(makeVertex(p2, fnrm, st, b, 1.0, b));
    if (!rev) try out.addTri(v0, v0 + 1, v0 + 2) else try out.addTri(v0, v0 + 2, v0 + 1);
}

pub fn addFacetedGem(out: *BakeMesh, center: Vec3, out_n: Vec3, up: Vec3, half_w: f32, half_h: f32, depth: f32, st: PartStyle, b: GameBone) !void {
    const fr = orthoFrame(out_n, up);
    const r = fr.v.mul(-1);
    const pts = [4]Vec3{ center.add(fr.u.mul(half_h)), center.sub(r.mul(half_w)), center.sub(fr.u.mul(half_h)), center.add(r.mul(half_w)) };
    const apex = center.add(fr.n.mul(depth));
    for (0..4) |i| try addPyrFace(out, apex, pts[i], pts[(i + 1) % 4], st, b, false);
}

pub fn addDiamondShield(out: *BakeMesh, center: Vec3, out_n: Vec3, up: Vec3, half_w: f32, half_h: f32, half_t: f32, st_body: PartStyle, st_frame: PartStyle, st_core: PartStyle, b: GameBone) !void {
    const fr = orthoFrame(out_n, up);
    const r = fr.v.mul(-1);
    const dirs = [4]Vec3{ fr.u.mul(half_h), r.mul(-half_w), fr.u.mul(-half_h), r.mul(half_w) };
    const frame_t = half_t * 0.55;
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const sn = fr.n.mul(side);
        for (0..4) |i| {
            const j = (i + 1) % 4;
            const o0 = center.add(dirs[i]);
            const o1 = center.add(dirs[j]);
            const in0 = center.add(dirs[i].mul(0.72)).add(sn.mul(frame_t));
            const in1 = center.add(dirs[j].mul(0.72)).add(sn.mul(frame_t));
            const fnrm = if (side > 0) o1.sub(o0).cross(in0.sub(o0)).norm() else in0.sub(o0).cross(o1.sub(o0)).norm();
            const v0 = try out.addVert(makeVertex(o0, fnrm, st_frame, b, 1.0, b));
            _ = try out.addVert(makeVertex(o1, fnrm, st_frame, b, 1.0, b));
            _ = try out.addVert(makeVertex(in1, fnrm, st_frame, b, 1.0, b));
            _ = try out.addVert(makeVertex(in0, fnrm, st_frame, b, 1.0, b));
            if (side > 0) try out.addQuad(v0, v0 + 1, v0 + 2, v0 + 3) else try out.addQuad(v0, v0 + 3, v0 + 2, v0 + 1);
            try addPyrFace(out, center.add(sn.mul(half_t)), in0, in1, st_body, b, side <= 0);
        }
        try addFacetedGem(out, center.add(sn.mul(half_t * 0.72)), sn, fr.u, half_w * 0.34, half_h * 0.32, half_t * 0.85, st_core, b);
    }
}

pub const addTwoSidedRibbon = addTwoFaceRibbon;

pub fn addCylinderLimb(out: *BakeMesh, p0: Vec3, p1: Vec3, r0: [2]f32, r1: [2]f32, segs: usize, st: PartStyle, b: GameBone) !void {
    try addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), r0, r1, segs, st, b);
}

pub fn addSphere(out: *BakeMesh, center: Vec3, r: f32, segs: usize, st: PartStyle, b: GameBone) !void {
    try addLoftedTube(out, &.{
        .{ .center = center.add(Vec3.init(0, -0.96 * r, 0)), .rx = 0.22 * r, .rz = 0.22 * r, .st = st, .b0 = b },
        .{ .center = center.add(Vec3.init(0, -0.66 * r, 0)), .rx = 0.75 * r, .rz = 0.75 * r, .st = st, .b0 = b },
        .{ .center = center, .rx = r, .rz = r, .st = st, .b0 = b },
        .{ .center = center.add(Vec3.init(0, 0.66 * r, 0)), .rx = 0.75 * r, .rz = 0.75 * r, .st = st, .b0 = b },
        .{ .center = center.add(Vec3.init(0, 0.96 * r, 0)), .rx = 0.22 * r, .rz = 0.22 * r, .st = st, .b0 = b },
    }, segs, true, true);
}

pub const SymAxis = enum(u2) { none, x, z };
pub const ShapeKind = enum { oct, opri, box, sph, gem };

pub const ShapeOp = struct { kind: ShapeKind, p0: [3]f32, p1: [3]f32 = .{ 0, 0, 0 }, d2: [3]f32 = .{ 0, 1, 0 }, r0: [2]f32 = .{ 0, 0 }, r1: [2]f32 = .{ 0, 0 }, d3: [3]f32 = .{ 0, 0, 0 }, segs: u8 = 0, role: u8, bone: u8 = 0, sym: SymAxis = .none };

pub inline fn sOct(p0: [3]f32, p1: [3]f32, r0: [2]f32, r1: [2]f32, segs: u8, role: u8) ShapeOp {
    return .{ .kind = .oct, .p0 = p0, .p1 = p1, .r0 = r0, .r1 = r1, .segs = segs, .role = role };
}
pub inline fn sOpri(p0: [3]f32, p1: [3]f32, ref: [3]f32, r0: [2]f32, r1: [2]f32, segs: u8, role: u8) ShapeOp {
    return .{ .kind = .opri, .p0 = p0, .p1 = p1, .d2 = ref, .r0 = r0, .r1 = r1, .segs = segs, .role = role };
}
pub inline fn sBox(c: [3]f32, ax: [3]f32, ay: [3]f32, h: [3]f32, role: u8) ShapeOp {
    return .{ .kind = .box, .p0 = c, .p1 = ax, .d2 = ay, .d3 = h, .role = role };
}
pub inline fn sSph(c: [3]f32, r: f32, segs: u8, role: u8) ShapeOp {
    return .{ .kind = .sph, .p0 = c, .r0 = .{ r, 0 }, .segs = segs, .role = role };
}
pub inline fn sGem(c: [3]f32, n: [3]f32, up: [3]f32, hw: f32, hh: f32, d: f32, role: u8) ShapeOp {
    return .{ .kind = .gem, .p0 = c, .p1 = n, .d2 = up, .d3 = .{ hw, hh, d }, .role = role };
}
pub inline fn withBone(op: ShapeOp, bone: GameBone) ShapeOp {
    var out = op;
    out.bone = @backingInt(bone);
    return out;
}
pub inline fn mX(op: ShapeOp) ShapeOp {
    var out = op;
    out.sym = .x;
    return out;
}
pub inline fn mZ(op: ShapeOp) ShapeOp {
    var out = op;
    out.sym = .z;
    return out;
}

pub fn emitShapes(out: *BakeMesh, ops: []const ShapeOp, styles: []const PartStyle, seg_s6: usize, bone_override: ?GameBone) !void {
    try emitShapesAt(out, ops, styles, Vec3{}, seg_s6, bone_override);
}

pub fn emitShapesAt(out: *BakeMesh, ops: []const ShapeOp, styles: []const PartStyle, origin: Vec3, seg_s6: usize, bone_override: ?GameBone) !void {
    for (ops) |op| {
        const st = styles[op.role];
        const segs: usize = if (op.segs == 0) seg_s6 else op.segs;
        const b: GameBone = bone_override orelse @fromBackingInt(op.bone);
        const sides: []const f32 = if (op.sym != .none) &.{ -1, 1 } else &.{1};
        for (sides) |sd| {
            const sx: f32 = if (op.sym == .x) sd else 1;
            const sz: f32 = if (op.sym == .z) sd else 1;
            const a = origin.add(v3(op.p0[0] * sx, op.p0[1], op.p0[2] * sz));
            const c = v3(op.p1[0] * sx, op.p1[1], op.p1[2] * sz);
            const d = v3(op.d2[0] * sx, op.d2[1], op.d2[2] * sz);
            switch (op.kind) {
                .oct => try addOctPrism(out, a, origin.add(c), op.r0, op.r1, segs, st, b),
                .opri => try addOrientedPrism(out, a, origin.add(c), d, op.r0, op.r1, segs, st, b),
                .box => try addBox(out, a, c, d, op.d3, st, b),
                .sph => try addSphere(out, a, op.r0[0], segs, st, b),
                .gem => try addFacetedGem(out, a, c, d, op.d3[0], op.d3[1], op.d3[2], st, b),
            }
        }
    }
}

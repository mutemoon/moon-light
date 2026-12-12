const std = @import("std");
const mesh_mod = @import("mesh.zig");
const chunker = @import("chunker.zig");
const sk = @import("../skeleton.zig");
const Vec2 = mesh_mod.Vec2;
const Vec3 = mesh_mod.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;

pub const SegFrame = struct { d: Vec3, len: f32, fwd: Vec3, right: Vec3, up: Vec3 };
pub const UvQuad = struct { Vec2, f32, Vec2, f32, Vec2, f32, Vec2, f32, f32, f32, Surf };
pub const PanelSpec = struct { center: Vec3 = Vec3.init(0, 0, 0), w: f32, h: f32, thick: f32 = 0.045, rim: f32 = 0.055, cols: usize = 0, rows: usize = 0, spine_w: f32 = 0, back_s: Surf, frame_s: Surf, face_s: Surf, face_back_s: ?Surf = null, back_top_s: ?Surf = null };
pub const RebarGridSpec = struct { origin: Vec3, out_dir: Vec3, span_dir: Vec3, reach: f32, height: f32, layer_offset: f32 = 0.26, n_horiz: usize = 5, n_vert: usize = 3, n_ties: usize = 0, rod_r: f32 = 0.025, use_beam: bool = false, overpass: bool = false, seed: u32 = 0, surf_a: Surf, surf_b: Surf };
pub const BoxCmd = struct { x: f32, y: f32, z: f32, hx: f32, hy: f32, hz: f32, side: Surf, top: ?Surf = null, bev: f32 = 0, five: bool = false, chamfer: bool = false };
pub const CylCmd = struct { x: f32 = 0, z: f32 = 0, y0: f32, y1: f32, r0: f32, r1: f32, segs: usize, bev: f32, side: Surf, top: ?Surf = null };
pub const ArcCmd = struct { r0: f32, r1: f32, a0: f32, a1: f32, y0: f32, y1: f32, segs: usize, side: Surf, top: ?Surf = null };

pub fn bx(x: f32, y: f32, z: f32, hx: f32, hy: f32, hz: f32, side: Surf, top: ?Surf, bev: f32) BoxCmd {
    return .{ .x = x, .y = y, .z = z, .hx = hx, .hy = hy, .hz = hz, .side = side, .top = top, .bev = bev };
}
pub fn b5(x: f32, y: f32, z: f32, hx: f32, hy: f32, hz: f32, side: Surf, top: ?Surf) BoxCmd {
    return .{ .x = x, .y = y, .z = z, .hx = hx, .hy = hy, .hz = hz, .side = side, .top = top, .five = true };
}
pub fn bc(x: f32, y: f32, z: f32, hx: f32, hy: f32, hz: f32, bev: f32, side: Surf, top: ?Surf) BoxCmd {
    return .{ .x = x, .y = y, .z = z, .hx = hx, .hy = hy, .hz = hz, .side = side, .top = top, .bev = bev, .chamfer = true };
}
pub fn cy(x: f32, z: f32, y0: f32, y1: f32, r0: f32, r1: f32, segs: usize, bev: f32, side: Surf, top: ?Surf) CylCmd {
    return .{ .x = x, .z = z, .y0 = y0, .y1 = y1, .r0 = r0, .r1 = r1, .segs = segs, .bev = bev, .side = side, .top = top };
}
pub fn ar(r0: f32, r1: f32, a0: f32, a1: f32, y0: f32, y1: f32, segs: usize, side: Surf, top: ?Surf) ArcCmd {
    return .{ .r0 = r0, .r1 = r1, .a0 = a0, .a1 = a1, .y0 = y0, .y1 = y1, .segs = segs, .side = side, .top = top };
}
pub fn v3(x: f32, y: f32, z: f32) Vec3 {
    return Vec3.init(x, y, z);
}
pub const y_up = Vec3.init(0, 1, 0);
pub const s_lumen = mesh_mod.sf(.lumen, null, 1.0, 1.0);
pub const s_crim = mesh_mod.sf(.ms_crimson, null, 1.0, 1.0);
pub const s_lamp = mesh_mod.sf(.lamp, null, 1.0, 1.0);
pub const sf = mesh_mod.sf;
pub fn s2w(d: Vec2) Vec3 {
    return v3(d.x, 0.0, -d.y);
}
pub fn sfE(m: mesh_mod.Mat, b: ?mesh_mod.Band, u: f32, ao: f32, edge: f32) Surf {
    return .{ .mat = m, .band = b, .u_scale = u, .ao = ao, .edge = edge };
}
pub fn lerp3(a: Vec3, b: Vec3, t: f32) Vec3 {
    return v3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t);
}
pub fn basisAz(ax: Vec3) struct { ax: Vec3, ay: Vec3, az: Vec3 } {
    var azr = ax.cross(y_up);
    if (azr.dot(azr) < 1e-6) azr = v3(0, 0, 1);
    const az = azr.norm();
    return .{ .ax = ax, .ay = az.cross(ax).norm(), .az = az };
}
pub fn xformSim(m: *CadMesh, start_v: usize, sim_p: Vec2, y: f32, yaw: f32) void {
    m.transformRange(start_v, chunker.simToWorld(sim_p, y), yaw);
}
pub fn xformBoxes(m: *CadMesh, sim_p: Vec2, y: f32, yaw: f32, cmds: []const BoxCmd) !void {
    const vs = m.verts.items.len;
    try addBoxes(m, cmds);
    xformSim(m, vs, sim_p, y, yaw);
}
pub fn xformBox(m: *CadMesh, sim_p: Vec2, y: f32, yaw: f32, b: BoxCmd) !void {
    try xformBoxes(m, sim_p, y, yaw, &.{b});
}
pub fn triRod(m: *CadMesh, p0: Vec3, p1: Vec3, radius: f32, s: Surf) !void {
    try addRod(m, p0, p1, radius * 1.12, 3, false, s);
}
pub fn bm(m: *CadMesh, p0: Vec3, p1: Vec3, w: f32, h: f32, s: Surf) !void {
    return addBeam(m, p0, p1, w, h, y_up, s);
}
pub fn ibm(m: *CadMesh, p0: Vec3, p1: Vec3, w: f32, d: f32, t: f32, s: Surf) !void {
    return addIBeam(m, p0, p1, w, d, t, y_up, s);
}
pub fn simP3(p: Vec2, y: f32) Vec3 {
    return chunker.simToWorld(p, y);
}
fn cPt(c: Vec2, d: Vec3, r: f32, y: f32) Vec3 {
    return v3(c.x + d.x * r, y, c.y + d.z * r);
}

const box_faces = [6][4]u3{ .{ 4, 5, 6, 7 }, .{ 1, 0, 3, 2 }, .{ 5, 1, 2, 6 }, .{ 0, 4, 7, 3 }, .{ 7, 6, 2, 3 }, .{ 0, 1, 5, 4 } };
const beam_sides = [4]struct { a_first: bool, i0: u2, i1: u2 }{ .{ .a_first = false, .i0 = 0, .i1 = 3 }, .{ .a_first = true, .i0 = 1, .i1 = 2 }, .{ .a_first = false, .i0 = 3, .i1 = 2 }, .{ .a_first = true, .i0 = 0, .i1 = 1 } };

pub fn hash1(x: f32, y: f32, seed: u32) f32 {
    const s = @sin(x * 127.1 + y * 311.7 + @as(f32, @floatFromInt(seed)) * 17.3) * 43758.547;
    return s - @floor(s);
}
pub fn segFrame(p0: Vec3, p1: Vec3, up_hint: Vec3, min_len: f32) ?SegFrame {
    const d = p1.sub(p0);
    const len = d.len();
    if (len < min_len) return null;
    const fwd = d.mul(1.0 / len);
    var right = fwd.cross(up_hint);
    if (right.dot(right) < 1e-6) right = fwd.cross(v3(1, 0, 0));
    right = right.norm();
    return .{ .d = d, .len = len, .fwd = fwd, .right = right, .up = right.cross(fwd).norm() };
}
pub fn concreteSide(side: Surf, h_span: f32) struct { surf: Surf, u_scale: f32 } {
    const h = @max(h_span, 0.05);
    var s = side;
    if (side.isConcrete4x1() and side.v_sub[0] == 0.0 and side.v_sub[1] == 1.0 and h < 1.85) s.v_sub = .{ 1.0 - std.math.clamp(h / 2.40, 0.14, 1.0), 1.0 };
    return .{ .surf = s, .u_scale = if (side.isConcrete4x1()) @max(4.0 * (h / @max(s.v_sub[1] - s.v_sub[0], 0.05)), 0.25) else @max(side.u_scale, 0.05) };
}
pub fn concreteTop(top: Surf, adjust: bool) struct { surf: Surf, clean: bool } {
    if (!adjust) return .{ .surf = top, .clean = false };
    var s = top;
    const clean = top.band == .concrete_panel and top.v_sub[0] == 0.0 and top.v_sub[1] == 1.0;
    if (clean) s.v_sub = .{ 0.22, 0.78 };
    return .{ .surf = s, .clean = clean };
}
pub fn addWallStrip(m: *CadMesh, a: Vec2, b: Vec2, ya0: f32, yb0: f32, ya1: f32, yb1: f32, ua: f32, ub: f32, s: Surf) !void {
    try m.addQuadUV(simP3(a, ya0), simP3(b, yb0), simP3(b, yb1), simP3(a, ya1), ua, ub, s);
}
pub fn addSimQuad(m: *CadMesh, a: Vec2, ya: f32, b: Vec2, yb: f32, c: Vec2, yc: f32, d: Vec2, yd: f32, s: Surf) !void {
    try m.addQuad(simP3(a, ya), simP3(b, yb), simP3(c, yc), simP3(d, yd), s);
}
pub fn addQuadsUV(m: *CadMesh, qs: []const UvQuad) !void {
    for (qs) |q| try m.addQuadUV(simP3(q[0], q[1]), simP3(q[2], q[3]), simP3(q[4], q[5]), simP3(q[6], q[7]), q[8], q[9], q[10]);
}
pub fn addBoxes(m: *CadMesh, cmds: []const BoxCmd) !void {
    for (cmds) |b| {
        const t = b.top orelse b.side;
        if (b.chamfer) try addChamferCapBox(m, v3(b.x, b.y, b.z), v3(b.hx, b.hy, b.hz), b.bev, b.side, t) else if (b.five) try addBox5(m, v3(b.x, b.y, b.z), v3(b.hx, b.hy, b.hz), b.side, t) else try m.addBoxBeveled(v3(b.x, b.y, b.z), v3(b.hx, b.hy, b.hz), b.bev, b.side, t);
    }
}
pub fn addCyls(m: *CadMesh, off: Vec2, cmds: []const CylCmd) !void {
    for (cmds) |c| try addCylinder(m, .{ .x = off.x + c.x, .y = off.y + c.z }, c.y0, c.y1, c.r0, c.r1, c.segs, c.bev, c.side, c.top orelse c.side);
}
pub fn addArcs(m: *CadMesh, c: Vec2, cmds: []const ArcCmd) !void {
    for (cmds) |a| try addArcRing(m, c, a.r0, a.r1, a.a0, a.a1, a.y0, a.y1, a.segs, a.side, a.top orelse a.side);
}
fn simXZ(gpa: std.mem.Allocator, pts: []const Vec2) ![]Vec2 {
    const xz = try gpa.alloc(Vec2, pts.len);
    for (pts, 0..) |p, i| xz[i] = chunker.simToXZ(p);
    return xz;
}
pub fn simPolyCap(gpa: std.mem.Allocator, m: *CadMesh, pts: []const Vec2, y: f32, top: Surf, adjust_panel: bool) !void {
    const xz = try simXZ(gpa, pts);
    defer gpa.free(xz);
    try addPolyCap(gpa, m, xz, y, top, adjust_panel);
}
pub fn simExtrude(gpa: std.mem.Allocator, m: *CadMesh, pts: []const Vec2, y0: f32, y1: f32, side: Surf, top: Surf) !void {
    const xz = try simXZ(gpa, pts);
    defer gpa.free(xz);
    try addExtrudePoly(gpa, m, xz, y0, y1, side, top);
}

pub fn addBeam(m: *CadMesh, p0: Vec3, p1: Vec3, w: f32, h: f32, up_hint: Vec3, s: Surf) !void {
    const f = segFrame(p0, p1, up_hint, 1e-4) orelse return;
    const right = f.right.mul(w * 0.5);
    const up = f.up.mul(h * 0.5);
    const a = [4]Vec3{ p0.sub(right).sub(up), p0.add(right).sub(up), p0.add(right).add(up), p0.sub(right).add(up) };
    const b = [4]Vec3{ p1.sub(right).sub(up), p1.add(right).sub(up), p1.add(right).add(up), p1.sub(right).add(up) };
    const ub = f.len / @max(s.u_scale, 0.05);
    for (beam_sides) |fs| if (fs.a_first) try m.addQuadUV(a[fs.i0], b[fs.i0], b[fs.i1], a[fs.i1], 0, ub, s) else try m.addQuadUV(b[fs.i0], a[fs.i0], a[fs.i1], b[fs.i1], 0, ub, s);
    try m.addQuad(a[0], a[1], a[2], a[3], s);
    try m.addQuad(b[1], b[0], b[3], b[2], s);
}

pub fn addIBeam(m: *CadMesh, p0: Vec3, p1: Vec3, width: f32, depth: f32, thick: f32, up_hint: Vec3, s: Surf) !void {
    const f = segFrame(p0, p1, up_hint, 1e-4) orelse return;
    const off = f.up.mul((depth - thick) * 0.5);
    try addBeam(m, p0.add(off), p1.add(off), width, thick, f.up, s);
    try addBeam(m, p0.sub(off), p1.sub(off), width, thick, f.up, s);
    try addBeam(m, p0, p1, thick * 0.85, depth - thick * 1.8, f.up, s);
}

pub fn addTruss(m: *CadMesh, p0: Vec3, p1: Vec3, width: f32, height: f32, chord_t: f32, bays: usize, s: Surf) !void {
    if (bays == 0) return;
    const f = segFrame(p0, p1, y_up, 0.05) orelse return;
    const right = f.right.mul(width * 0.5);
    const up = f.up.mul(height * 0.5);
    const corners = [4]Vec3{ right.mul(-1).sub(up), right.sub(up), right.add(up), right.mul(-1).add(up) };
    for (corners) |c| try addBeam(m, p0.add(c), p1.add(c), chord_t, chord_t, y_up, s);
    const bt = chord_t * 0.65;
    for (0..bays) |bi| {
        const a = p0.add(f.d.mul(@as(f32, @floatFromInt(bi)) / @as(f32, @floatFromInt(bays))));
        const b = p0.add(f.d.mul(@as(f32, @floatFromInt(bi + 1)) / @as(f32, @floatFromInt(bays))));
        for (0..4) |ci| {
            try addBeam(m, a.add(corners[ci]), a.add(corners[(ci + 1) % 4]), bt, bt, f.fwd, s);
            try addBeam(m, a.add(corners[(ci + (bi & 1)) % 4]), b.add(corners[(ci + 1 - (bi & 1)) % 4]), bt, bt, f.fwd, s);
        }
    }
}

pub fn addCylinder(m: *CadMesh, center_xz: Vec2, y0: f32, y1: f32, r_bot: f32, r_top: f32, segs: usize, bevel: f32, side: Surf, top: Surf) !void {
    if (segs < 3 or y1 <= y0) return;
    const bv = @min(bevel, @min(r_top * 0.35, (y1 - y0) * 0.35));
    const ym = y1 - bv;
    const side_c = concreteSide(side, ym - y0);
    const u_step = (std.math.tau * 0.5 * (r_bot + r_top) / @as(f32, @floatFromInt(segs))) / side_c.u_scale;
    var bev_s = top;
    bev_s.edge = @min(1.0, top.edge + 0.22);
    const top_cap = concreteTop(top, true).surf;
    const vb = top_cap.vBounds();
    for (0..segs) |i| {
        const a0 = @as(f32, @floatFromInt(i)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const a1 = @as(f32, @floatFromInt(i + 1)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const n0 = v3(@cos(a0), 0, @sin(a0));
        const n1 = v3(@cos(a1), 0, @sin(a1));
        const ua = @as(f32, @floatFromInt(i)) * u_step;
        const m0 = cPt(center_xz, n0, r_top, ym);
        const m1 = cPt(center_xz, n1, r_top, ym);
        try m.addSmoothQuad(cPt(center_xz, n1, r_bot, y0), cPt(center_xz, n0, r_bot, y0), m0, m1, n1, n0, ua, ua + u_step, side_c.surf);
        const t0 = cPt(center_xz, n0, r_top - bv, y1);
        const t1 = cPt(center_xz, n1, r_top - bv, y1);
        if (bv > 0.001) try m.addQuad(m1, m0, t0, t1, bev_s);
        try m.addTri(v3(center_xz.x, y1, center_xz.y), t1, t0, .{ 0.5, (vb[0] + vb[1]) * 0.5 }, .{ ua, vb[0] }, .{ ua + u_step, vb[0] }, top_cap);
    }
}

pub fn addArcRing(m: *CadMesh, center_xz: Vec2, r0: f32, r1: f32, a0: f32, a1: f32, y0: f32, y1: f32, segs: usize, side: Surf, top: Surf) !void {
    if (segs == 0 or r1 <= r0 or y1 <= y0) return;
    const side_c = concreteSide(side, y1 - y0);
    const top_adj = concreteTop(top, true).surf;
    const da = (a1 - a0) / @as(f32, @floatFromInt(segs));
    const u_out = @abs(da) * r1 / side_c.u_scale;
    const u_in = @abs(da) * r0 / side_c.u_scale;
    const u_top = @abs(da) * (0.5 * (r0 + r1)) / (if (top.isConcrete4x1()) @max(4.0 * (@max(r1 - r0, 0.55) / @max(top_adj.v_sub[1] - top_adj.v_sub[0], 0.05)), 0.25) else @max(top.u_scale, 0.05));
    for (0..segs) |i| {
        const fi: f32 = @floatFromInt(i);
        const d0 = v3(@cos(a0 + da * fi), 0, @sin(a0 + da * fi));
        const d1 = v3(@cos(a0 + da * (fi + 1)), 0, @sin(a0 + da * (fi + 1)));
        const it0 = cPt(center_xz, d0, r0, y1);
        const it1 = cPt(center_xz, d1, r0, y1);
        const ot0 = cPt(center_xz, d0, r1, y1);
        const ot1 = cPt(center_xz, d1, r1, y1);
        try m.addSmoothQuad(cPt(center_xz, d1, r1, y0), cPt(center_xz, d0, r1, y0), ot0, ot1, d1, d0, fi * u_out, (fi + 1) * u_out, side_c.surf);
        try m.addSmoothQuad(cPt(center_xz, d0, r0, y0), cPt(center_xz, d1, r0, y0), it1, it0, d0.mul(-1), d1.mul(-1), fi * u_in, (fi + 1) * u_in, side_c.surf);
        try m.addQuadUV(it0, it1, ot1, ot0, fi * u_top, (fi + 1) * u_top, top_adj);
    }
    if (@abs(a1 - a0) < std.math.tau - 0.01) for ([2]struct { ang: f32, ra: f32, rb: f32 }{ .{ .ang = a0, .ra = r1, .rb = r0 }, .{ .ang = a1, .ra = r0, .rb = r1 } }) |cap| {
        const dir = v3(@cos(cap.ang), 0, @sin(cap.ang));
        try m.addQuad(cPt(center_xz, dir, cap.ra, y0), cPt(center_xz, dir, cap.rb, y0), cPt(center_xz, dir, cap.rb, y1), cPt(center_xz, dir, cap.ra, y1), side);
    };
}

pub fn addPolyCap(gpa: std.mem.Allocator, m: *CadMesh, pts: []const Vec2, y: f32, top: Surf, adjust_panel: bool) !void {
    if (pts.len < 3) return;
    const rev = polyArea2(pts) > 0;
    var ring: std.ArrayList(usize) = .empty;
    defer ring.deinit(gpa);
    try ring.ensureTotalCapacity(gpa, pts.len);
    var min_z: f32 = 1e9;
    var max_z: f32 = -1e9;
    for (pts, 0..) |p, i| {
        min_z = @min(min_z, p.y);
        max_z = @max(max_z, p.y);
        ring.appendAssumeCapacity(if (rev) pts.len - 1 - i else i);
    }
    const span_z = @max(max_z - min_z, 0.25);
    const tc = concreteTop(top, adjust_panel);
    const vb = tc.surf.vBounds();
    const pf: f32 = if (tc.clean) 0.02 else 0.14;
    const v_pad = (vb[1] - vb[0]) * pf;
    const v_lo = vb[0] + v_pad;
    const v_span = (vb[1] - v_pad) - v_lo;
    const us = if (adjust_panel and top.isConcrete4x1()) @max((tc.surf.v_sub[1] - tc.surf.v_sub[0]) * (1.0 - 2.0 * pf), 0.05) / @max(4.0 * span_z, 0.5) else 1.0 / @max(top.u_scale, 0.05);
    var guard: usize = pts.len * pts.len;
    while (ring.items.len > 2 and guard > 0) : (guard -= 1) {
        var clipped = false;
        const n = ring.items.len;
        for (0..n) |i| {
            const ia = ring.items[(i + n - 1) % n];
            const ib = ring.items[i];
            const ic = ring.items[(i + 1) % n];
            const a = pts[ia];
            const b = pts[ib];
            const c = pts[ic];
            if (cross2(a, b, c) >= -1e-6 or for (ring.items) |k| {
                if (k != ia and k != ib and k != ic and ptInTri2(pts[k], a, b, c)) break true;
            } else false) continue;
            try m.addTri(v3(a.x, y, a.y), v3(b.x, y, b.y), v3(c.x, y, c.y), .{ a.x * us, v_lo + v_span * std.math.clamp((a.y - min_z) / span_z, 0.0, 1.0) }, .{ b.x * us, v_lo + v_span * std.math.clamp((b.y - min_z) / span_z, 0.0, 1.0) }, .{ c.x * us, v_lo + v_span * std.math.clamp((c.y - min_z) / span_z, 0.0, 1.0) }, tc.surf);
            _ = ring.orderedRemove(i);
            clipped = true;
            break;
        }
        if (!clipped) break;
    }
}

pub fn addExtrudePoly(gpa: std.mem.Allocator, m: *CadMesh, pts: []const Vec2, y0: f32, y1: f32, side: Surf, top: Surf) !void {
    if (pts.len < 3 or y1 <= y0) return;
    const rev = polyArea2(pts) > 0;
    const side_c = concreteSide(side, y1 - y0);
    var u_acc: f32 = 0;
    for (0..pts.len) |i| {
        const idx0 = if (rev) pts.len - 1 - i else i;
        const p0 = pts[idx0];
        const p1 = pts[if (rev) (if (idx0 == 0) pts.len - 1 else idx0 - 1) else (i + 1) % pts.len];
        const du = @sqrt((p1.x - p0.x) * (p1.x - p0.x) + (p1.y - p0.y) * (p1.y - p0.y)) / side_c.u_scale;
        try m.addQuadUV(v3(p0.x, y0, p0.y), v3(p1.x, y0, p1.y), v3(p1.x, y1, p1.y), v3(p0.x, y1, p0.y), u_acc, u_acc + du, side_c.surf);
        u_acc += du;
    }
    try addPolyCap(gpa, m, pts, y1, top, true);
}

pub fn addPipe(m: *CadMesh, pts: []const Vec3, radius: f32, segs: usize, flange_every: usize, s: Surf) !void {
    try pipeImpl(m, pts, radius, segs, flange_every, false, false, s, s);
}
pub fn addFlangedPipe(m: *CadMesh, pts: []const Vec3, radius: f32, segs: usize, flange_every: usize, pipe_s: Surf, flange_s: Surf) !void {
    try pipeImpl(m, pts, radius, segs, flange_every, true, true, pipe_s, flange_s);
}
fn ringVec(f: SegFrame, k: usize, segs: usize) Vec3 {
    const a = @as(f32, @floatFromInt(k)) * std.math.tau / @as(f32, @floatFromInt(segs));
    return f.right.mul(@cos(a)).add(f.up.mul(@sin(a)));
}
fn pipeImpl(m: *CadMesh, pts: []const Vec3, radius: f32, segs: usize, flange_every: usize, cap_flanges: bool, clamp_fw: bool, pipe_s: Surf, flange_s: Surf) !void {
    if (pts.len < 2 or segs < 3) return;
    var u_acc: f32 = 0;
    for (0..pts.len - 1) |si| {
        const f = segFrame(pts[si], pts[si + 1], y_up, 1e-4) orelse continue;
        const p0 = pts[si];
        const p1 = pts[si + 1];
        const du = f.len / @max(pipe_s.u_scale, 0.05);
        for (0..segs) |k| {
            const n0 = ringVec(f, k, segs);
            const n1 = ringVec(f, k + 1, segs);
            try m.addSmoothQuad(p0.add(n1.mul(radius)), p0.add(n0.mul(radius)), p1.add(n0.mul(radius)), p1.add(n1.mul(radius)), n1, n0, u_acc, u_acc + du, pipe_s);
        }
        if (flange_every > 0 and (si % flange_every == 0)) {
            const fm = p0.add(f.fwd.mul(f.len * 0.5));
            const fr = radius * 1.24;
            const fw = if (clamp_fw) std.math.clamp(radius * 0.34, 0.08, @min(f.len * 0.24, 0.24)) else @min(f.len * 0.14, radius * 0.45);
            const f0 = fm.sub(f.fwd.mul(fw * 0.5));
            const f1 = fm.add(f.fwd.mul(fw * 0.5));
            for (0..segs) |k| {
                const n0 = ringVec(f, k, segs);
                const n1 = ringVec(f, k + 1, segs);
                try m.addQuad(f0.add(n0.mul(fr)), f1.add(n0.mul(fr)), f1.add(n1.mul(fr)), f0.add(n1.mul(fr)), flange_s);
                if (cap_flanges) {
                    try m.addQuad(f0.add(n1.mul(radius)), f0.add(n0.mul(radius)), f0.add(n0.mul(fr)), f0.add(n1.mul(fr)), flange_s);
                    try m.addQuad(f1.add(n0.mul(radius)), f1.add(n1.mul(radius)), f1.add(n1.mul(fr)), f1.add(n0.mul(fr)), flange_s);
                }
            }
        }
        u_acc += du;
    }
}

pub fn addRod(m: *CadMesh, p0: Vec3, p1: Vec3, radius: f32, comptime segs: usize, smooth: bool, s: Surf) !void {
    const f = segFrame(p0, p1, y_up, 1e-4) orelse return;
    const ub = f.len / @max(s.u_scale, 0.05);
    inline for (0..segs) |k| {
        const a0 = @as(f32, @floatFromInt(k)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const a1 = @as(f32, @floatFromInt((k + 1) % segs)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const n0 = f.right.mul(@cos(a0)).add(f.up.mul(@sin(a0)));
        const n1 = f.right.mul(@cos(a1)).add(f.up.mul(@sin(a1)));
        if (smooth) try m.addSmoothQuad(p0.add(n1.mul(radius)), p0.add(n0.mul(radius)), p1.add(n0.mul(radius)), p1.add(n1.mul(radius)), n1, n0, 0.0, ub, s) else try m.addQuadUV(p0.add(n1.mul(radius)), p0.add(n0.mul(radius)), p1.add(n0.mul(radius)), p1.add(n1.mul(radius)), 0.0, ub, s);
    }
}

pub fn addCable(m: *CadMesh, p0: Vec3, p1: Vec3, sag: f32, radius: f32, steps: usize, s: Surf) !void {
    try addCableDrape(m, p0, p1, sag, v3(0, 0, 0), radius, steps, 5, true, s);
}
pub fn addCableDrape(m: *CadMesh, p0: Vec3, p1: Vec3, sag: f32, lat_drape: Vec3, radius: f32, steps: usize, comptime segs: usize, continuous_u: bool, s: Surf) !void {
    if (steps < 2) return;
    var buf: [32]Vec3 = undefined;
    const n = @min(steps + 1, buf.len);
    for (0..n) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        const arc = 4.0 * t * (1.0 - t);
        buf[i] = p0.add(p1.sub(p0).mul(t)).add(lat_drape.mul(arc)).sub(v3(0, sag * arc, 0));
    }
    if (continuous_u) try addPipe(m, buf[0..n], radius, segs, 0, s) else for (0..n - 1) |i| try addRod(m, buf[i], buf[i + 1], radius, segs, true, s);
}

pub fn addStairs(m: *CadMesh, p0: Vec3, p1: Vec3, width: f32, steps: usize, tread: Surf, curb: Surf) !void {
    if (steps == 0) return;
    const horiz = v3(p1.x - p0.x, 0, p1.z - p0.z);
    const run = horiz.len();
    const rise = p1.y - p0.y;
    if (run < 0.05 or rise <= 0.01) return;
    const fwd = horiz.mul(1.0 / run);
    const right = fwd.cross(y_up).norm();
    const hw = width * 0.5;
    const dr = run / @as(f32, @floatFromInt(steps));
    const dh = rise / @as(f32, @floatFromInt(steps));
    const r = v3(right.x * hw, 0, right.z * hw);
    for (0..steps) |i| {
        const fi: f32 = @floatFromInt(i);
        const yb = p0.y + fi * dh;
        const yt = yb + dh;
        const f = p0.add(fwd.mul(fi * dr));
        const bk = p0.add(fwd.mul((fi + 1.0) * dr));
        const tl = v3(f.x - r.x, yt, f.z - r.z);
        const tr = v3(f.x + r.x, yt, f.z + r.z);
        try m.addQuad(v3(f.x - r.x, yb, f.z - r.z), v3(f.x + r.x, yb, f.z + r.z), tr, tl, tread);
        try m.addQuad(tl, tr, v3(bk.x + r.x, yt, bk.z + r.z), v3(bk.x - r.x, yt, bk.z - r.z), tread);
    }
    for ([_]f32{ -1.0, 1.0 }) |sd| try bm(m, p0.add(right.mul(sd * (hw + 0.11)).add(v3(0, 0.16, 0))), p1.add(right.mul(sd * (hw + 0.11)).add(v3(0, 0.16, 0))), 0.22, 0.34, curb);
}

pub fn addBox5(m: *CadMesh, center: Vec3, half: Vec3, side: Surf, top: Surf) !void {
    try addOrientedBox(m, center, v3(1, 0, 0), y_up, v3(0, 0, 1), half, side, top, false);
}
fn emitHexa(m: *CadMesh, c: [8]Vec3, count: usize, side: Surf, top: Surf) !void {
    for (box_faces[0..count], 0..) |f, fi| try m.addQuad(c[f[0]], c[f[1]], c[f[2]], c[f[3]], if (fi == 4) top else side);
}
pub fn addOrientedBox(m: *CadMesh, center: Vec3, ax_x: Vec3, ax_y: Vec3, ax_z: Vec3, half: Vec3, side: Surf, top: Surf, with_bottom: bool) !void {
    const dx = ax_x.mul(half.x);
    const dy = ax_y.mul(half.y);
    const dz = ax_z.mul(half.z);
    try emitHexa(m, .{ center.sub(dx).sub(dy).sub(dz), center.add(dx).sub(dy).sub(dz), center.add(dx).add(dy).sub(dz), center.sub(dx).add(dy).sub(dz), center.sub(dx).sub(dy).add(dz), center.add(dx).sub(dy).add(dz), center.add(dx).add(dy).add(dz), center.sub(dx).add(dy).add(dz) }, if (with_bottom) 6 else 5, side, top);
}
pub fn addChamferCapBox(m: *CadMesh, center: Vec3, half: Vec3, bevel: f32, side: Surf, top: Surf) !void {
    const b = @min(bevel, @min(half.x, @min(half.y, half.z)) * 0.42);
    if (b < 0.002) return addBox5(m, center, half, side, top);
    var bev_s = top;
    bev_s.edge = @min(1.0, top.edge + 0.22);
    var ring: [3][4]Vec3 = undefined;
    for ([3][2]f32{ .{ center.y - half.y, 0 }, .{ center.y + half.y - b, 0 }, .{ center.y + half.y, b } }, 0..) |rc, ri| ring[ri] = .{ v3(center.x - half.x + rc[1], rc[0], center.z - half.z + rc[1]), v3(center.x + half.x - rc[1], rc[0], center.z - half.z + rc[1]), v3(center.x + half.x - rc[1], rc[0], center.z + half.z - rc[1]), v3(center.x - half.x + rc[1], rc[0], center.z + half.z - rc[1]) };
    for ([4][2]u2{ .{ 3, 2 }, .{ 1, 0 }, .{ 2, 1 }, .{ 0, 3 } }) |e| {
        try m.addQuad(ring[0][e[0]], ring[0][e[1]], ring[1][e[1]], ring[1][e[0]], side);
        try m.addQuad(ring[1][e[0]], ring[1][e[1]], ring[2][e[1]], ring[2][e[0]], bev_s);
    }
    try m.addQuad(ring[2][3], ring[2][2], ring[2][1], ring[2][0], top);
}
pub fn addTrapezoidButtress(m: *CadMesh, half_w: f32, y_bot: f32, y_top: f32, z_back: f32, z_bot_out: f32, z_top_out: f32, side: Surf, top: Surf) !void {
    if (y_top <= y_bot + 0.05) return;
    const v = [8]Vec3{ v3(half_w, y_bot, z_bot_out), v3(-half_w, y_bot, z_bot_out), v3(half_w, y_top, z_top_out), v3(-half_w, y_top, z_top_out), v3(half_w, y_bot, z_back), v3(-half_w, y_bot, z_back), v3(half_w, y_top, z_back), v3(-half_w, y_top, z_back) };
    for ([4][4]u3{ .{ 0, 1, 3, 2 }, .{ 4, 0, 2, 6 }, .{ 1, 5, 7, 3 }, .{ 7, 6, 2, 3 } }, 0..) |f, i| try m.addQuad(v[f[0]], v[f[1]], v[f[2]], v[f[3]], if (i == 3) top else side);
}
pub fn addBuriedShard(m: *CadMesh, hx: f32, y_bot: f32, y_top: f32, hz: f32, taper: [4]f32, side: Surf, top: Surf) !void {
    try emitHexa(m, .{ v3(-hx, y_bot, -hz), v3(hx, y_bot, -hz), v3(hx * (0.70 + 0.22 * taper[1]), y_top, -hz * (0.68 + 0.22 * taper[2])), v3(-hx * (0.68 + 0.22 * taper[0]), y_top, -hz * (0.68 + 0.22 * taper[2])), v3(-hx, y_bot, hz), v3(hx, y_bot, hz), v3(hx * (0.70 + 0.22 * taper[1]), y_top, hz * (0.66 + 0.24 * taper[3])), v3(-hx * (0.68 + 0.22 * taper[0]), y_top, hz * (0.66 + 0.24 * taper[3])) }, 5, side, top);
}
pub fn addFramedPanel(m: *CadMesh, s: PanelSpec) !void {
    const hw = s.w * 0.5;
    const hh = s.h * 0.5;
    const t = s.thick;
    const r = s.rim;
    const c = s.center;
    try m.addBox(c.add(v3(0, -t * 0.5, 0)), v3(hw, t * 0.5, hh), s.back_s, s.back_top_s orelse s.frame_s);
    for ([4]Vec3{ v3(0, t * 0.45, hh - r * 0.5), v3(0, t * 0.45, -hh + r * 0.5), v3(-hw + r * 0.5, t * 0.45, 0), v3(hw - r * 0.5, t * 0.45, 0) }, [4]Vec3{ v3(hw, t * 0.55, r * 0.5), v3(hw, t * 0.55, r * 0.5), v3(r * 0.5, t * 0.55, hh), v3(r * 0.5, t * 0.55, hh) }) |o, h| try addBox5(m, c.add(o), h, s.frame_s, s.frame_s);
    try addBox5(m, c.add(v3(0, t * 0.28, 0)), v3(hw - r, t * 0.32, hh - r), s.face_back_s orelse s.back_s, s.face_s);
    if (s.cols > 1) for (1..s.cols) |ci| try addBox5(m, c.add(v3((@as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(s.cols)) - 0.5) * (s.w - r * 2.0), t * 0.58, 0)), v3(0.022, 0.014, hh - r), s.frame_s, s.frame_s);
    if (s.rows > 1) for (1..s.rows) |ri| try addBox5(m, c.add(v3(0, t * 0.58, (@as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(s.rows)) - 0.5) * (s.h - r * 2.0))), v3(hw - r, 0.014, 0.020), s.frame_s, s.frame_s);
    if (s.spine_w > 0) try addBox5(m, c.add(v3(0, t * 0.64, 0)), v3(s.spine_w, 0.022, hh - r * 0.5), s.frame_s, s.frame_s);
}

const RebarCfg = struct { f2: f32, y2: f32, s2: u32, b0: f32, b1: f32, f3: f32, y3: f32, s3: u32, r0: f32, rs: f32, db: f32, vb: f32, dt: f32, vt: f32, ft: f32, rk: f32, vk: f32, tk: f32 };
const rebar_cfgs = [2]RebarCfg{
    .{ .f2 = 5.7, .y2 = 3.9, .s2 = 19, .b0 = 0.55, .b1 = 0.45, .f3 = 6.7, .y3 = 4.3, .s3 = 41, .r0 = 0.20, .rs = 0.24, .db = 0.48, .vb = 0.14, .dt = 0.50, .vt = 0.18, .ft = 0.14, .rk = 0.88, .vk = 0.84, .tk = 1.1 },
    .{ .f2 = 4.7, .y2 = 3.3, .s2 = 11, .b0 = 0.52, .b1 = 0.48, .f3 = 6.1, .y3 = 2.7, .s3 = 23, .r0 = 0.18, .rs = 0.21, .db = 0.44, .vb = 0.18, .dt = 0.48, .vt = 0.22, .ft = 0.18, .rk = 0.024 / 0.028, .vk = 0.024 / 0.028, .tk = 0.55 },
};
pub fn addWeldedRebarGrid(m: *CadMesh, spec: RebarGridSpec) !void {
    const fwd = spec.out_dir.norm();
    const span_raw = spec.span_dir.sub(fwd.mul(spec.span_dir.dot(fwd)));
    const span = if (span_raw.dot(span_raw) > 1e-6) span_raw.norm() else v3(0, 0, 1);
    const o = spec.overpass;
    const k = rebar_cfgs[@intFromBool(o)];
    for (0..2) |layer| {
        const l_orig = spec.origin.add(span.mul((if (o) (if (layer == 0) @as(f32, -0.5) else 0.5) else (if (layer == 0) @as(f32, -1.0) else 1.0)) * spec.layer_offset));
        const l_seed = if (o) spec.seed + @as(u32, if (layer == 0) 19 else 71) else spec.seed +% @as(u32, @intCast(layer)) * 97;
        const rod_s = if (layer == 0) spec.surf_a else spec.surf_b;
        for (0..spec.n_horiz) |hi| {
            const fi: f32 = @floatFromInt(hi);
            const fh = (fi / @as(f32, @floatFromInt(@max(spec.n_horiz, 2) - 1)) - 0.5) * spec.height;
            const h1 = hash1(fi * 2.3, if (o) 0.9 else 1.1, l_seed);
            const h2 = hash1(fi * k.f2, k.y2, l_seed + k.s2);
            const bar_len = spec.reach * (k.b0 + k.b1 * h1);
            const p0 = if (o) l_orig.add(v3(0, fh, 0)).add(span.mul((h2 - 0.5) * 0.12)) else l_orig.add(v3(0, fh, 0)).sub(fwd.mul(0.28));
            const p1 = if (o) p0.add(fwd.mul(bar_len * 0.62)) else p0.add(fwd.mul(bar_len * 0.68)).add(span.mul((h2 - 0.5) * 0.08));
            const p2 = if (o) p1.add(fwd.mul(bar_len * 0.38)).add(v3(0, (h1 - 0.62) * 0.30, 0)).add(span.mul((h2 - 0.5) * 0.16)) else p1.add(fwd.mul(bar_len * 0.36)).add(span.mul((h2 - 0.5) * 0.24)).sub(v3(0, 0.08 + h1 * 0.24, 0));
            try emitRebarSeg(m, p0, p1, spec.rod_r, y_up, spec.use_beam, rod_s);
            try emitRebarSeg(m, p1, p2, spec.rod_r * k.rk, y_up, spec.use_beam, rod_s);
        }
        for (0..spec.n_vert) |vi| {
            const vf: f32 = @floatFromInt(vi);
            const h3 = hash1(vf * k.f3, k.y3, l_seed + k.s3);
            const base = l_orig.add(fwd.mul(spec.reach * (k.r0 + vf * k.rs)));
            try emitRebarSeg(m, base.sub(v3(0, spec.height * (k.db + k.vb * h3), 0)), base.add(v3(0, spec.height * (k.dt + k.vt * (1.0 - h3)), 0)).add(fwd.mul((h3 - 0.5) * k.ft)), spec.rod_r * k.vk, span, spec.use_beam, rod_s);
        }
    }
    for (0..spec.n_ties) |ti| {
        const mid = spec.origin.add(fwd.mul(spec.reach * 0.36)).add(v3(0, (@as(f32, @floatFromInt(ti)) - @as(f32, @floatFromInt(spec.n_ties - 1)) * 0.5) * (spec.height * 0.34), 0));
        try emitRebarSeg(m, mid.sub(span.mul(spec.layer_offset * k.tk)), mid.add(span.mul(spec.layer_offset * k.tk)), spec.rod_r * k.vk, y_up, spec.use_beam, spec.surf_a);
    }
}
fn emitRebarSeg(m: *CadMesh, p0: Vec3, p1: Vec3, radius: f32, up_hint: Vec3, use_beam: bool, s: Surf) !void {
    if (use_beam) try addBeam(m, p0, p1, radius, radius, up_hint, s) else try addRod(m, p0, p1, radius, 3, false, s);
}
pub fn transformRange3D(m: *CadMesh, start_v: usize, offset: Vec3, yaw: f32, pitch: f32, roll: f32) void {
    const e = [6]f32{ @cos(yaw), @sin(yaw), @cos(pitch), @sin(pitch), @cos(roll), @sin(roll) };
    for (m.verts.items[start_v..]) |*vt| {
        const rp = rotEuler(vt.p, e);
        vt.p = .{ rp[0] + offset.x, rp[1] + offset.y, rp[2] + offset.z };
        const rn = rotEuler(sk.unpackNormal(vt.n), e);
        vt.n = sk.packNormal(rn[0], rn[1], rn[2]);
        if (vt.tan[3] != 0) {
            const rt = rotEuler(.{ @as(f32, @floatFromInt(vt.tan[0])) / 127.0, @as(f32, @floatFromInt(vt.tan[1])) / 127.0, @as(f32, @floatFromInt(vt.tan[2])) / 127.0 }, e);
            vt.tan = sk.packTangent(rt[0], rt[1], rt[2], @as(f32, @floatFromInt(vt.tan[3])) / 127.0);
        }
    }
}
fn rotEuler(v: [3]f32, e: [6]f32) [3]f32 {
    const x1 = v[0] * e[4] - v[1] * e[5];
    const y1 = v[0] * e[5] + v[1] * e[4];
    const z2 = -y1 * e[3] + v[2] * e[2];
    return .{ x1 * e[0] + z2 * e[1], y1 * e[2] + v[2] * e[3], -x1 * e[1] + z2 * e[0] };
}
fn polyArea2(pts: []const Vec2) f32 {
    var a2: f32 = 0;
    for (0..pts.len) |i| a2 += pts[i].x * pts[(i + 1) % pts.len].y - pts[(i + 1) % pts.len].x * pts[i].y;
    return a2;
}
fn cross2(a: Vec2, b: Vec2, c: Vec2) f32 {
    return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
}
fn ptInTri2(p: Vec2, a: Vec2, b: Vec2, c: Vec2) bool {
    const c1 = cross2(a, b, p);
    const c2 = cross2(b, c, p);
    const c3 = cross2(c, a, p);
    return (c1 <= 0 and c2 <= 0 and c3 <= 0) or (c1 >= 0 and c2 >= 0 and c3 >= 0);
}

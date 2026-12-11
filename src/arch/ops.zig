const std = @import("std");
const mesh_mod = @import("mesh.zig");
const Vec2 = mesh_mod.Vec2;
const Vec3 = mesh_mod.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;

pub fn addBeam(m: *CadMesh, p0: Vec3, p1: Vec3, w: f32, h: f32, up_hint: Vec3, s: Surf) !void {
    const d = p1.sub(p0);
    const len = d.len();
    if (len < 1e-4) return;
    const fwd = d.mul(1.0 / len);
    var right = fwd.cross(up_hint);
    if (right.dot(right) < 1e-6) right = fwd.cross(Vec3.init(1, 0, 0));
    right = right.norm().mul(w * 0.5);
    const up = right.norm().cross(fwd).norm().mul(h * 0.5);

    const a0 = p0.sub(right).sub(up);
    const a1 = p0.add(right).sub(up);
    const a2 = p0.add(right).add(up);
    const a3 = p0.sub(right).add(up);
    const b0 = p1.sub(right).sub(up);
    const b1 = p1.add(right).sub(up);
    const b2 = p1.add(right).add(up);
    const b3 = p1.sub(right).add(up);
    const ub = len / @max(s.u_scale, 0.05);
    try m.addQuadUV(b0, a0, a3, b3, 0, ub, s);
    try m.addQuadUV(a1, b1, b2, a2, 0, ub, s);
    try m.addQuadUV(b3, a3, a2, b2, 0, ub, s);
    try m.addQuadUV(a0, b0, b1, a1, 0, ub, s);
    try m.addQuad(a0, a1, a2, a3, s);
    try m.addQuad(b1, b0, b3, b2, s);
}

pub fn addIBeam(m: *CadMesh, p0: Vec3, p1: Vec3, width: f32, depth: f32, thick: f32, up_hint: Vec3, s: Surf) !void {
    const d = p1.sub(p0);
    const len = d.len();
    if (len < 1e-4) return;
    const fwd = d.mul(1.0 / len);
    var right = fwd.cross(up_hint);
    if (right.dot(right) < 1e-6) right = fwd.cross(Vec3.init(1, 0, 0));
    right = right.norm();
    const up = right.cross(fwd).norm();
    const off = up.mul((depth - thick) * 0.5);
    try addBeam(m, p0.add(off), p1.add(off), width, thick, up, s);
    try addBeam(m, p0.sub(off), p1.sub(off), width, thick, up, s);
    try addBeam(m, p0, p1, thick * 0.85, depth - thick * 1.8, up, s);
}

pub fn addTruss(m: *CadMesh, p0: Vec3, p1: Vec3, width: f32, height: f32, chord_t: f32, bays: usize, s: Surf) !void {
    const d = p1.sub(p0);
    const len = d.len();
    if (len < 0.05 or bays == 0) return;
    const fwd = d.mul(1.0 / len);
    var right = fwd.cross(Vec3.init(0, 1, 0));
    if (right.dot(right) < 1e-6) right = fwd.cross(Vec3.init(1, 0, 0));
    right = right.norm().mul(width * 0.5);
    const up = right.norm().cross(fwd).norm().mul(height * 0.5);
    const corners = [4]Vec3{
        right.mul(-1).sub(up),
        right.sub(up),
        right.add(up),
        right.mul(-1).add(up),
    };
    for (corners) |c| try addBeam(m, p0.add(c), p1.add(c), chord_t, chord_t, Vec3.init(0, 1, 0), s);
    const brace_t = chord_t * 0.65;
    for (0..bays) |bi| {
        const t0 = @as(f32, @floatFromInt(bi)) / @as(f32, @floatFromInt(bays));
        const t1 = @as(f32, @floatFromInt(bi + 1)) / @as(f32, @floatFromInt(bays));
        const a = p0.add(d.mul(t0));
        const b = p0.add(d.mul(t1));
        for (0..4) |ci| {
            const cj = (ci + 1) % 4;
            const c0 = corners[ci];
            const c1 = corners[cj];
            try addBeam(m, a.add(c0), a.add(c1), brace_t, brace_t, fwd, s);
            if ((bi & 1) == 0) {
                try addBeam(m, a.add(c0), b.add(c1), brace_t, brace_t, fwd, s);
            } else {
                try addBeam(m, a.add(c1), b.add(c0), brace_t, brace_t, fwd, s);
            }
        }
    }
}

pub fn addCylinder(m: *CadMesh, center_xz: Vec2, y0: f32, y1: f32, r_bot: f32, r_top: f32, segs: usize, bevel: f32, side: Surf, top: Surf) !void {
    if (segs < 3 or y1 <= y0) return;
    const bv = @min(bevel, @min(r_top * 0.35, (y1 - y0) * 0.35));
    const ym = y1 - bv;
    const rt_in = r_top - bv;
    const h_cyl = @max(ym - y0, 0.05);
    var side_adj = side;
    if (side.isConcrete4x1() and side.v_sub[0] == 0.0 and side.v_sub[1] == 1.0 and h_cyl < 1.85) {
        const frac = std.math.clamp(h_cyl / 2.40, 0.14, 1.0);
        side_adj.v_sub = .{ 1.0 - frac, 1.0 };
    }
    const v_span_c = @max(side_adj.v_sub[1] - side_adj.v_sub[0], 0.05);
    const eff_u_scale = if (side.isConcrete4x1()) @max(4.0 * (h_cyl / v_span_c), 0.25) else @max(side.u_scale, 0.05);
    const circ = std.math.tau * 0.5 * (r_bot + r_top);
    const u_step = (circ / @as(f32, @floatFromInt(segs))) / eff_u_scale;
    var bev_s = top;
    bev_s.edge = @min(1.0, top.edge + 0.22);

    for (0..segs) |i| {
        const a0 = @as(f32, @floatFromInt(i)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const a1 = @as(f32, @floatFromInt(i + 1)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const n0 = Vec3.init(@cos(a0), 0, @sin(a0));
        const n1 = Vec3.init(@cos(a1), 0, @sin(a1));
        const b0 = Vec3.init(center_xz.x + n0.x * r_bot, y0, center_xz.y + n0.z * r_bot);
        const b1 = Vec3.init(center_xz.x + n1.x * r_bot, y0, center_xz.y + n1.z * r_bot);
        const m0 = Vec3.init(center_xz.x + n0.x * r_top, ym, center_xz.y + n0.z * r_top);
        const m1 = Vec3.init(center_xz.x + n1.x * r_top, ym, center_xz.y + n1.z * r_top);
        const ua = @as(f32, @floatFromInt(i)) * u_step;
        try m.addSmoothQuad(b1, b0, m0, m1, n1, n0, ua, ua + u_step, side_adj);
        const t0 = Vec3.init(center_xz.x + n0.x * rt_in, y1, center_xz.y + n0.z * rt_in);
        const t1 = Vec3.init(center_xz.x + n1.x * rt_in, y1, center_xz.y + n1.z * rt_in);
        if (bv > 0.001) {
            try m.addQuad(m1, m0, t0, t1, bev_s);
        }
        const tc = Vec3.init(center_xz.x, y1, center_xz.y);
        var top_cap = top;
        if (top.band == .concrete_panel and top.v_sub[0] == 0.0 and top.v_sub[1] == 1.0) {
            top_cap.v_sub = .{ 0.22, 0.78 };
        }
        const vb = top_cap.vBounds();
        try m.addTri(tc, t1, t0, .{ 0.5, (vb[0] + vb[1]) * 0.5 }, .{ ua, vb[0] }, .{ ua + u_step, vb[0] }, top_cap);
    }
}

pub fn addArcRing(m: *CadMesh, center_xz: Vec2, r0: f32, r1: f32, a0: f32, a1: f32, y0: f32, y1: f32, segs: usize, side: Surf, top: Surf) !void {
    if (segs == 0 or r1 <= r0 or y1 <= y0) return;
    const h_arc = @max(y1 - y0, 0.05);
    var side_adj = side;
    if (side.isConcrete4x1() and side.v_sub[0] == 0.0 and side.v_sub[1] == 1.0 and h_arc < 1.85) {
        const frac = std.math.clamp(h_arc / 2.40, 0.14, 1.0);
        side_adj.v_sub = .{ 1.0 - frac, 1.0 };
    }
    const v_span_a = @max(side_adj.v_sub[1] - side_adj.v_sub[0], 0.05);
    const u_sc_side = if (side.isConcrete4x1()) @max(4.0 * (h_arc / v_span_a), 0.25) else @max(side.u_scale, 0.05);
    var top_adj = top;
    if (top.band == .concrete_panel and top.v_sub[0] == 0.0 and top.v_sub[1] == 1.0) {
        top_adj.v_sub = .{ 0.22, 0.78 };
    }
    const v_span_t = @max(top_adj.v_sub[1] - top_adj.v_sub[0], 0.05);
    const dr_arc = @max(r1 - r0, 0.10);
    const u_sc_top = if (top.isConcrete4x1()) @max(4.0 * (@max(dr_arc, 0.55) / v_span_t), 0.25) else @max(top.u_scale, 0.05);
    const da = (a1 - a0) / @as(f32, @floatFromInt(segs));
    const u_out = @abs(da) * r1 / u_sc_side;
    const u_in = @abs(da) * r0 / u_sc_side;
    const u_top = @abs(da) * (0.5 * (r0 + r1)) / u_sc_top;
    for (0..segs) |i| {
        const ang0 = a0 + da * @as(f32, @floatFromInt(i));
        const ang1 = a0 + da * @as(f32, @floatFromInt(i + 1));
        const d0 = Vec3.init(@cos(ang0), 0, @sin(ang0));
        const d1 = Vec3.init(@cos(ang1), 0, @sin(ang1));
        const ib0 = Vec3.init(center_xz.x + d0.x * r0, y0, center_xz.y + d0.z * r0);
        const ib1 = Vec3.init(center_xz.x + d1.x * r0, y0, center_xz.y + d1.z * r0);
        const it0 = Vec3.init(center_xz.x + d0.x * r0, y1, center_xz.y + d0.z * r0);
        const it1 = Vec3.init(center_xz.x + d1.x * r0, y1, center_xz.y + d1.z * r0);
        const ob0 = Vec3.init(center_xz.x + d0.x * r1, y0, center_xz.y + d0.z * r1);
        const ob1 = Vec3.init(center_xz.x + d1.x * r1, y0, center_xz.y + d1.z * r1);
        const ot0 = Vec3.init(center_xz.x + d0.x * r1, y1, center_xz.y + d0.z * r1);
        const ot1 = Vec3.init(center_xz.x + d1.x * r1, y1, center_xz.y + d1.z * r1);
        const fi: f32 = @floatFromInt(i);
        try m.addSmoothQuad(ob1, ob0, ot0, ot1, d1, d0, fi * u_out, (fi + 1) * u_out, side_adj);
        try m.addSmoothQuad(ib0, ib1, it1, it0, d0.mul(-1), d1.mul(-1), fi * u_in, (fi + 1) * u_in, side_adj);
        try m.addQuadUV(it0, it1, ot1, ot0, fi * u_top, (fi + 1) * u_top, top_adj);
    }
    if (@abs(a1 - a0) < std.math.tau - 0.01) {
        const d0 = Vec3.init(@cos(a0), 0, @sin(a0));
        const d1 = Vec3.init(@cos(a1), 0, @sin(a1));
        try m.addQuad(
            Vec3.init(center_xz.x + d0.x * r1, y0, center_xz.y + d0.z * r1),
            Vec3.init(center_xz.x + d0.x * r0, y0, center_xz.y + d0.z * r0),
            Vec3.init(center_xz.x + d0.x * r0, y1, center_xz.y + d0.z * r0),
            Vec3.init(center_xz.x + d0.x * r1, y1, center_xz.y + d0.z * r1),
            side,
        );
        try m.addQuad(
            Vec3.init(center_xz.x + d1.x * r0, y0, center_xz.y + d1.z * r0),
            Vec3.init(center_xz.x + d1.x * r1, y0, center_xz.y + d1.z * r1),
            Vec3.init(center_xz.x + d1.x * r1, y1, center_xz.y + d1.z * r1),
            Vec3.init(center_xz.x + d1.x * r0, y1, center_xz.y + d1.z * r0),
            side,
        );
    }
}

pub fn addExtrudePoly(gpa: std.mem.Allocator, m: *CadMesh, pts: []const Vec2, y0: f32, y1: f32, side: Surf, top: Surf) !void {
    if (pts.len < 3 or y1 <= y0) return;
    var area2: f32 = 0;
    for (0..pts.len) |i| {
        const a = pts[i];
        const b = pts[(i + 1) % pts.len];
        area2 += a.x * b.y - b.x * a.y;
    }
    const rev = area2 > 0;
    const h_ext = @max(y1 - y0, 0.05);
    var side_adj = side;
    if (side.isConcrete4x1() and side.v_sub[0] == 0.0 and side.v_sub[1] == 1.0 and h_ext < 1.85) {
        const frac = std.math.clamp(h_ext / 2.40, 0.14, 1.0);
        side_adj.v_sub = .{ 1.0 - frac, 1.0 };
    }
    const v_span_e = @max(side_adj.v_sub[1] - side_adj.v_sub[0], 0.05);
    const u_sc_ext = if (side.isConcrete4x1()) @max(4.0 * (h_ext / v_span_e), 0.25) else @max(side.u_scale, 0.05);
    var u_acc: f32 = 0;
    for (0..pts.len) |i| {
        const idx0 = if (rev) pts.len - 1 - i else i;
        const idx1 = if (rev) (if (idx0 == 0) pts.len - 1 else idx0 - 1) else (i + 1) % pts.len;
        const p0 = pts[idx0];
        const p1 = pts[idx1];
        const seg_len = @sqrt((p1.x - p0.x) * (p1.x - p0.x) + (p1.y - p0.y) * (p1.y - p0.y));
        const du = seg_len / u_sc_ext;
        try m.addQuadUV(
            Vec3.init(p0.x, y0, p0.y),
            Vec3.init(p1.x, y0, p1.y),
            Vec3.init(p1.x, y1, p1.y),
            Vec3.init(p0.x, y1, p0.y),
            u_acc,
            u_acc + du,
            side_adj,
        );
        u_acc += du;
    }
    var ring: std.ArrayList(usize) = .empty;
    defer ring.deinit(gpa);
    try ring.ensureTotalCapacity(gpa, pts.len);
    var min_z: f32 = 1e9;
    var max_z: f32 = -1e9;
    for (pts) |p| {
        min_z = @min(min_z, p.y);
        max_z = @max(max_z, p.y);
    }
    const span_z = @max(max_z - min_z, 0.25);
    for (0..pts.len) |i| ring.appendAssumeCapacity(if (rev) pts.len - 1 - i else i);
    var top_adj = top;
    const clean_panel = top.band == .concrete_panel and top.v_sub[0] == 0.0 and top.v_sub[1] == 1.0;
    if (clean_panel) top_adj.v_sub = .{ 0.22, 0.78 };
    const vb = top_adj.vBounds();
    const pad_frac: f32 = if (clean_panel) 0.02 else 0.14;
    const v_pad = (vb[1] - vb[0]) * pad_frac;
    const v_lo = vb[0] + v_pad;
    const v_hi = vb[1] - v_pad;
    const v_span = v_hi - v_lo;
    const v_band_frac = @max((top_adj.v_sub[1] - top_adj.v_sub[0]) * (1.0 - 2.0 * pad_frac), 0.05);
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
            if (cross2(a, b, c) >= -1e-6) continue;
            var inside = false;
            for (ring.items) |k| {
                if (k == ia or k == ib or k == ic) continue;
                if (ptInTri2(pts[k], a, b, c)) {
                    inside = true;
                    break;
                }
            }
            if (inside) continue;
            const us = if (top.isConcrete4x1()) v_band_frac / @max(4.0 * span_z, 0.5) else 1.0 / @max(top.u_scale, 0.05);
            const va = v_lo + v_span * std.math.clamp((a.y - min_z) / span_z, 0.0, 1.0);
            const vb_ = v_lo + v_span * std.math.clamp((b.y - min_z) / span_z, 0.0, 1.0);
            const vc = v_lo + v_span * std.math.clamp((c.y - min_z) / span_z, 0.0, 1.0);
            try m.addTri(
                Vec3.init(a.x, y1, a.y),
                Vec3.init(b.x, y1, b.y),
                Vec3.init(c.x, y1, c.y),
                .{ a.x * us, va },
                .{ b.x * us, vb_ },
                .{ c.x * us, vc },
                top_adj,
            );
            _ = ring.orderedRemove(i);
            clipped = true;
            break;
        }
        if (!clipped) break;
    }
}

pub fn addPipe(m: *CadMesh, pts: []const Vec3, radius: f32, segs: usize, flange_every: usize, s: Surf) !void {
    if (pts.len < 2 or segs < 4) return;
    var u_acc: f32 = 0;
    for (0..pts.len - 1) |si| {
        const p0 = pts[si];
        const p1 = pts[si + 1];
        const d = p1.sub(p0);
        const len = d.len();
        if (len < 1e-4) continue;
        const fwd = d.mul(1.0 / len);
        var u_ax = fwd.cross(Vec3.init(0, 1, 0));
        if (u_ax.dot(u_ax) < 1e-6) u_ax = fwd.cross(Vec3.init(1, 0, 0));
        u_ax = u_ax.norm();
        const v_ax = u_ax.cross(fwd).norm();
        const du = len / @max(s.u_scale, 0.05);
        for (0..segs) |k| {
            const a0 = @as(f32, @floatFromInt(k)) * std.math.tau / @as(f32, @floatFromInt(segs));
            const a1 = @as(f32, @floatFromInt(k + 1)) * std.math.tau / @as(f32, @floatFromInt(segs));
            const n0 = u_ax.mul(@cos(a0)).add(v_ax.mul(@sin(a0)));
            const n1 = u_ax.mul(@cos(a1)).add(v_ax.mul(@sin(a1)));
            try m.addSmoothQuad(
                p0.add(n1.mul(radius)),
                p0.add(n0.mul(radius)),
                p1.add(n0.mul(radius)),
                p1.add(n1.mul(radius)),
                n1,
                n0,
                u_acc,
                u_acc + du,
                s,
            );
        }
        if (flange_every > 0 and (si % flange_every == 0)) {
            const fm = p0.add(fwd.mul(len * 0.5));
            const fr = radius * 1.24;
            const fw = @min(len * 0.14, radius * 0.45);
            const f0 = fm.sub(fwd.mul(fw * 0.5));
            const f1 = fm.add(fwd.mul(fw * 0.5));
            for (0..segs) |k| {
                const a0 = @as(f32, @floatFromInt(k)) * std.math.tau / @as(f32, @floatFromInt(segs));
                const a1 = @as(f32, @floatFromInt(k + 1)) * std.math.tau / @as(f32, @floatFromInt(segs));
                const n0 = u_ax.mul(@cos(a0)).add(v_ax.mul(@sin(a0)));
                const n1 = u_ax.mul(@cos(a1)).add(v_ax.mul(@sin(a1)));
                try m.addQuad(f0.add(n0.mul(fr)), f1.add(n0.mul(fr)), f1.add(n1.mul(fr)), f0.add(n1.mul(fr)), s);
            }
        }
        u_acc += du;
    }
}

pub fn addCable(m: *CadMesh, p0: Vec3, p1: Vec3, sag: f32, radius: f32, steps: usize, s: Surf) !void {
    if (steps < 2) return;
    var buf: [32]Vec3 = undefined;
    const n = @min(steps + 1, buf.len);
    for (0..n) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        var pt = p0.add(p1.sub(p0).mul(t));
        pt.y -= 4.0 * sag * t * (1.0 - t);
        buf[i] = pt;
    }
    try addPipe(m, buf[0..n], radius, 5, 0, s);
}

pub fn addStairs(m: *CadMesh, p0: Vec3, p1: Vec3, width: f32, steps: usize, tread: Surf, curb: Surf) !void {
    if (steps == 0) return;
    const horiz = Vec3.init(p1.x - p0.x, 0, p1.z - p0.z);
    const run = horiz.len();
    const rise = p1.y - p0.y;
    if (run < 0.05 or rise <= 0.01) return;
    const fwd = horiz.mul(1.0 / run);
    const right = fwd.cross(Vec3.init(0, 1, 0)).norm();
    const hw = width * 0.5;
    const dr = run / @as(f32, @floatFromInt(steps));
    const dh = rise / @as(f32, @floatFromInt(steps));
    for (0..steps) |i| {
        const fi: f32 = @floatFromInt(i);
        const y_bot = p0.y + fi * dh;
        const y_top = y_bot + dh;
        const front = p0.add(fwd.mul(fi * dr));
        const back = p0.add(fwd.mul((fi + 1.0) * dr));
        const fl = Vec3.init(front.x - right.x * hw, y_bot, front.z - right.z * hw);
        const fr = Vec3.init(front.x + right.x * hw, y_bot, front.z + right.z * hw);
        const tl = Vec3.init(front.x - right.x * hw, y_top, front.z - right.z * hw);
        const tr = Vec3.init(front.x + right.x * hw, y_top, front.z + right.z * hw);
        const bl = Vec3.init(back.x - right.x * hw, y_top, back.z - right.z * hw);
        const br = Vec3.init(back.x + right.x * hw, y_top, back.z + right.z * hw);
        try m.addQuad(fl, fr, tr, tl, tread);
        try m.addQuad(tl, tr, br, bl, tread);
    }
    const curb_w: f32 = 0.22;
    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const c0 = p0.add(right.mul(sd * (hw + curb_w * 0.5))).add(Vec3.init(0, 0.16, 0));
        const c1 = p1.add(right.mul(sd * (hw + curb_w * 0.5))).add(Vec3.init(0, 0.16, 0));
        try addBeam(m, c0, c1, curb_w, 0.34, Vec3.init(0, 1, 0), curb);
    }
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

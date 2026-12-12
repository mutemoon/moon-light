const k = @import("vfx_zon_kit.zig");
pub const TraceCfg = struct { ds: f32, clamp_step: f32, min_sl: f32, max_pts: usize, rad_origin: ?k.Vec2 = null, max_rad: f32 = 0, close_dist: f32 };
pub const WallArm = struct { pts: [64]k.Vec2 = @splat(.{}), normals: [64]k.Vec2 = @splat(.{}), arc: [64]f32 = @splat(0), len: usize = 0, closed: bool = false };
var wcontours: [8]struct { valid: bool = false, wall_id: u16 = 0, seed_qx: i32 = 0, seed_qy: i32 = 0, arm_cw: WallArm = .{}, arm_ccw: WallArm = .{} } = @splat(.{});
var wcontour_next: usize = 0;

pub fn reset() void {
    wcontours = @splat(.{});
    wcontour_next = 0;
}
pub fn snapToWall(seed_m: k.Vec2) k.Vec2 {
    var p0 = seed_m;
    for (0..12) |_| {
        const w = k.game.map.terrain.wall(p0);
        if (@abs(w) < 0.05) break;
        p0 = p0.sub(k.wallGrad(p0).mul(k.std.math.clamp(w, -0.5, 0.5)));
    }
    return p0;
}
pub fn traceWallArm(start: k.Vec2, sign: f32, stop_pt: ?k.Vec2, cfg: TraceCfg) WallArm {
    var arm: WallArm = .{ .len = 1 };
    arm.pts[0] = start;
    arm.normals[0] = k.wallGrad(start);
    while (arm.len < @min(cfg.max_pts, arm.pts.len)) {
        const prev = arm.pts[arm.len - 1];
        const np = arm.normals[arm.len - 1];
        var next = prev.add(k.Vec2.init(-np.y * sign, np.x * sign).mul(cfg.ds));
        for (0..3) |_| next = next.sub(k.wallGrad(next).mul(k.std.math.clamp(k.game.map.terrain.wall(next), -cfg.clamp_step, cfg.clamp_step)));
        if (cfg.rad_origin) |org| if (next.dist(org) > cfg.max_rad) break;
        const sl = next.dist(prev);
        if (sl < cfg.min_sl) break;
        arm.arc[arm.len] = arm.arc[arm.len - 1] + sl;
        arm.pts[arm.len] = next;
        arm.normals[arm.len] = k.wallGrad(next);
        arm.len += 1;
        if ((arm.len > 4 and next.dist(start) < cfg.close_dist) or (stop_pt != null and arm.len > 2 and next.dist(stop_pt.?) < cfg.close_dist)) {
            arm.closed = true;
            break;
        }
    }
    return arm;
}
pub fn renderWallContourMist(s: *const k.zon.Slot, v: *k.Vfx, b: k.Builder, f: *const k.game.field.Field, fd: k.zon.FieldVfx, elapsed: f32, seed_m: k.Vec2, col: [3]f32, col2: [3]f32, ring_c: [3]f32, ground_c: [3]f32, emit_c: [3]f32, tx_opt: ?k.vfx.Tex) bool {
    const qx: i32 = @intFromFloat(@round(seed_m.x * 2.0));
    const qy: i32 = @intFromFloat(@round(seed_m.y * 2.0));
    const wc = for (&wcontours) |*c| {
        if (c.valid and c.wall_id == f.wall_id and c.seed_qx == qx and c.seed_qy == qy) break c;
    } else blk: {
        const p0 = snapToWall(seed_m);
        const cfg: TraceCfg = .{ .ds = 0.9, .clamp_step = 0.6, .min_sl = 0.15, .max_pts = 64, .close_dist = 0.9 * 1.15 };
        const cw = traceWallArm(p0, 1.0, null, cfg);
        const slot = &wcontours[wcontour_next % wcontours.len];
        wcontour_next +%= 1;
        slot.* = .{ .valid = true, .wall_id = f.wall_id, .seed_qx = qx, .seed_qy = qy, .arm_cw = cw, .arm_ccw = traceWallArm(p0, -1.0, if (cw.len > 2) cw.pts[cw.len - 1] else null, cfg) };
        break :blk slot;
    };
    const wave_dist: f32 = if (f.spread_speed > 0.01) elapsed * (f.spread_speed * k.toM) else 999.0;
    const band_w: f32 = @max(f.radius * k.toM, 1.4);
    const etx_opt = k.plainOr(s, fd.emit_tex, 0.3, 0.4, fd.toon, tx_opt);
    for ([_]*const WallArm{ &wc.arm_cw, &wc.arm_ccw }) |arm| {
        if (arm.len < 2) continue;
        var tip_pos: ?k.Vec2 = null;
        for (0..arm.len - 1) |i| {
            if (arm.arc[i] > wave_dist) break;
            const p0 = arm.pts[i];
            const n0 = arm.normals[i];
            const t_end = k.std.math.clamp((wave_dist - arm.arc[i]) / @max(arm.arc[i + 1] - arm.arc[i], 0.1), 0, 1);
            const q1 = p0.lerp(arm.pts[i + 1], t_end);
            const qn1 = n0.lerp(arm.normals[i + 1], t_end);
            const edge_k = k.std.math.clamp((wave_dist - arm.arc[i]) / 1.4, 0.25, 1.0);
            const uv0 = arm.arc[i] * 0.24 - v.time * fd.scroll[0];
            const uv1 = (arm.arc[i] + (arm.arc[i + 1] - arm.arc[i]) * t_end) * 0.24 - v.time * fd.scroll[0];
            const o0 = p0.add(n0.mul(band_w));
            const o1 = q1.add(qn1.mul(band_w));
            const ctr = p0.lerp(o1, 0.5);
            k.vfx.addQuadRibbon(b, k.at(p0, 0.06), k.at(o0, 0.06), k.at(q1, 0.06), k.at(o1, 0.06), uv0, uv1, .{ k.style.ink[0], k.style.ink[1], k.style.ink[2], 0.56 * edge_k });
            _ = k.vfx.addRibbon(b, k.at(p0, 0.10), k.at(o0, 0.10), k.at(q1, 0.10), k.at(o1, 0.10), uv0, uv1, .{ ground_c[0], ground_c[1], ground_c[2], fd.ground_a * edge_k }, k.vfx.txPack(tx_opt), [4]f32{ 0.25, 0, 0, 1 }, .{ ctr.x, k.state.gy(p0) + 0.1, -ctr.y, 0.18 }, k.vfx.txPack2(tx_opt));
            const c0 = p0.add(n0.mul(band_w * 0.18));
            const c1 = q1.add(qn1.mul(band_w * 0.18));
            _ = k.vfx.addRibbon(b, k.at(c0, 0.05), k.at(c0, fd.h), k.at(c1, 0.05), k.at(c1, fd.h), uv0, uv1, .{ col[0], col[1], col[2], fd.wall_a * edge_k }, k.vfx.txPack(tx_opt), [4]f32{ 0.30, 0, 0, 1 }, .{ ctr.x, k.state.gy(p0) + fd.h * 0.5, -ctr.y, 0.25 }, k.vfx.txPack2(tx_opt));
            if (fd.perimeter_ring and fd.ring_a > 0.01) {
                const seg_o = o1.sub(o0);
                if (seg_o.len() > 0.04) k.vfx.addQuadBand(b, o0, .init(-seg_o.y / seg_o.len(), seg_o.x / seg_o.len()), fd.ring_w, k.state.gy(o0) + 0.12, o1, .init(-seg_o.y / seg_o.len(), seg_o.x / seg_o.len()), fd.ring_w, k.state.gy(o1) + 0.12, uv0, uv1, .{ ring_c[0], ring_c[1], ring_c[2], fd.ring_a * edge_k });
            }
            if (arm.arc[i + 1] > wave_dist) tip_pos = q1.add(qn1.mul(band_w * 0.45)) else if ((i % 4 == 0) and etx_opt != null) v.emit(.{ .kind = .glow, .n = v.rate(4.0, 1.0 / 60.0), .p = k.at(p0.add(n0.mul(band_w * 0.42)), 0.35), .jitter = 0.45, .flat = true, .up = 1.4, .life = .{ 0.35, 0.65 }, .s0 = fd.emit_size, .s1 = fd.emit_size * 0.35, .col = emit_c, .col2 = col2, .alpha = 0.72, .add = fd.emit_add, .tex = etx_opt });
        }
        if (tip_pos) |tp| if (wave_dist < arm.arc[arm.len - 1]) {
            v.part1(k.at(tp, 0.55), 0.45, k.k3(ring_c, 2.3));
            b.light(k.at(tp, 0.75), k.k3(col, 2.2), 5.0);
            if (etx_opt) |etx| v.emit(.{ .kind = .glow, .n = 2, .p = k.at(tp, 0.4), .jitter = 0.35, .up = 1.6, .life = .{ 0.22, 0.42 }, .s0 = fd.emit_size * 1.4, .s1 = fd.emit_size * 0.4, .col = ring_c, .col2 = col, .alpha = 0.88, .add = fd.emit_add, .tex = etx });
        };
    }
    return true;
}

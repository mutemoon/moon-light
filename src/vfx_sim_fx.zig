const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const style = @import("style.zig");
const state = @import("view_state.zig");
const vfx = @import("vfx.zig");
const zon_wall = @import("vfx_zon_wall.zig");
const Builder = @import("gfx/builder.zig").Builder;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const to_m: f32 = 1.0 / game.map.unit_per_m;

fn bezStep(p0: Vec2, p1: Vec2, p2: Vec2, t: f32, prev: *Vec2) ?struct { a: Vec2, b: Vec2, seg: Vec2, len: f32, r2: Vec2 } {
    const cur = p0.mul((1 - t) * (1 - t)).add(p1.mul(2 * (1 - t) * t)).add(p2.mul(t * t));
    const a = prev.*;
    prev.* = cur;
    const seg = cur.sub(a);
    const sl = seg.len();
    return if (sl > 0.04) .{ .a = a, .b = cur, .seg = seg, .len = sl, .r2 = .init(-seg.y / sl, seg.x / sl) } else null;
}
fn fxHash(a: usize) f32 {
    var x: u64 = a *% 0x9E3779B97F4A7C15;
    x ^= x >> 31;
    x *%= 0xBF58476D1CE4E5B9;
    return @as(f32, @floatFromInt((x ^ (x >> 29)) % 4096)) / 4096;
}
fn segVec(f: anytype, p: Vec2, cap: f32) struct { ang: f32, len: f32, mid: Vec2, fwd: Vec2 } {
    const p2 = f.to.mul(to_m);
    const has_to = (f.to.x != 0 or f.to.y != 0) and p2.dist(p) > 0.15;
    const ang = if (has_to) p2.sub(p).angle() else f.dir;
    const len = @min(if (has_to) p2.dist(p) else @max(f.radius * to_m, 0.8), cap);
    const fwd = Vec2.fromAngle(ang);
    return .{ .ang = ang, .len = len, .mid = p.add(fwd.mul(len * 0.5)), .fwd = fwd };
}
fn coneHalf(w: f32) f32 {
    return if (w > 0.05 and w < std.math.pi) (if (w > 1.35) w * 0.5 else w) else 0.55;
}
fn dotP(b: Builder, p: Vec3, sz: f32, col: [3]f32, mul: f32, a: f32, ax: Vec3, kind: f32, t: f32) void {
    vfx.addParticle(b, false, .{ p.x, p.y, p.z, sz }, .{ col[0] * mul, col[1] * mul, col[2] * mul, a }, .{ ax.x, ax.y, ax.z, 0 }, [4]f32{ kind, 0, t, 1 }, .{ -1, 0, 0, 0 }, .{ -1, 0, 0, 1 });
}
fn emitSeg(b: Builder, p0: Vec3, p1: Vec3, w: f32, col: [3]f32, mul: f32, a: f32, t: f32) void {
    dotP(b, p0.add(p1).mul(0.5), w, col, mul, a, p1.sub(p0).mul(0.5), 1, t);
}
fn drawBolt(b: Builder, p0: Vec3, p1: Vec3, nseg: usize, jx_s: f32, jy_s: f32, jz_s: f32, w_out: f32, w_in: f32, col: [3]f32, fade: f32, t: f32, seed: usize, branch: bool) void {
    var cur = p0;
    for (0..nseg) |si| {
        const f1 = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(nseg));
        const tp = if (si + 1 == nseg) 0 else @sin(f1 * std.math.pi);
        const nxt: Vec3 = .init(p0.x + (p1.x - p0.x) * f1 + (fxHash(seed + si * 7) - 0.5) * jx_s * tp, p0.y + (p1.y - p0.y) * f1 + (fxHash(seed + si * 11 + 3) - 0.5) * jy_s * tp, p0.z + (p1.z - p0.z) * f1 + (fxHash(seed + si * (if (branch) @as(usize, 11) else 13) + (if (branch) @as(usize, 5) else 9)) - 0.5) * jz_s * tp);
        emitSeg(b, cur, nxt, w_out, col, 2.2 * fade, fade, t);
        emitSeg(b, cur, nxt, w_in, style.moon, (if (branch) @as(f32, 2.6) else 2.5) * fade, fade, t);
        if (branch and (si == 4 or si == 7 or si == 9)) emitSeg(b, nxt, nxt.add(.init((fxHash(seed + si * 19) - 0.5) * 2.4, -1.4, (fxHash(seed + si * 23) - 0.5) * 2.4)), 0.08 * (1.0 - 0.5 * t), col, 1.9 * fade, fade * 0.85, t);
        cur = nxt;
    }
}
pub fn draw(g: *game.Game, b: Builder, alpha: f32, flat_ground: bool) void {
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |row| {
        const f = row.get(.fx);
        const p = row.get(.pos).p.mul(to_m);
        const R = f.radius * to_m;
        const t = std.math.clamp((f.t + alpha * game.dt) / @max(f.dur, 0.01), 0, 1);
        const rail_col = if (f.team == state.side) f.color else style.ui.bad;
        const py0 = if (flat_ground) 0 else state.gy(p);
        switch (f.kind) {
            .ring => {
                b.ring(p, @min(R, 9.0) * (1 - t) + 0.1, 0.10, f.color, 1 - t);
                b.decalX(p, @min(R, 9.0), @min(R, 9.0), f.color, (1 - t) * 0.5, .glow, 0, 0, 0.06, 1, t, 0);
            },
            .burst => {
                const br = @min(R, 7.5);
                b.decalX(p, br * 1.15, br * 1.15, f.color, (1 - t) * 0.80, .shock, 0, 0, 0.07, 1, t, 0);
                for (0..10) |i| {
                    const a = fxHash(i) * std.math.tau;
                    const d = br * 0.75 * @sqrt(fxHash(i + 9));
                    dotP(b, .init(p.x + @cos(a) * d, py0 + 0.6 + t * 2, -p.y + @sin(a) * d), 0.05, f.color, 2, 1 - t, .init(0, 0.9 * (1 - t) + 0.1, 0), 1, t);
                }
            },
            .cone => {
                const cr = @min(@max(R, 0.8), 14.0);
                b.decalX(p, cr, cr, f.color, (1 - t) * 0.55, .cone, f.dir, coneHalf(f.width), 0.06, 1, t, 0);
                b.decalX(p, cr, cr, f.color, (1 - t) * 0.82, .arc, f.dir, coneHalf(f.width), 0.07, 1, t, 0);
            },
            .beam, .arrow => {
                const sg = segVec(f, p, 24.0);
                const hw = std.math.clamp(if (f.width > 1.0 and f.width < 350.0) f.width * to_m * 0.65 else if ((f.to.x != 0 or f.to.y != 0) and f.to.mul(to_m).dist(p) > 0.15) R else @min(R * 0.35, 1.5), 0.22, 2.2);
                const asc: f32 = if (f.kind == .beam) 0.75 else 0.65;
                b.decalX(sg.mid, sg.len * 0.5, hw, f.color, (1 - t) * asc, .strip, sg.ang, 0, 0.12, 1, t, 0);
                b.decalX(sg.mid, sg.len * 0.5, hw * 0.36, style.moon, (1 - t) * asc * 0.72, .strip, sg.ang, 0, 0.15, 1, t, 0);
            },
            .telegraph_rect => {
                const sg = segVec(f, p, 36.0);
                const hw = std.math.clamp(f.width * to_m, 0.25, 4.0);
                b.decalX(sg.mid, sg.len * 0.5, hw, style.ink, 0.34, .strip, sg.ang, 0, 0.05, 0, 0, 0);
                vfx.drawRectRails(b, p, p.add(sg.fwd.mul(sg.len)), sg.mid, sg.len * 0.5, hw, sg.ang, 0.075, 0.06, rail_col, 0.75 + 0.25 * t, t);
                b.decalX(sg.mid, sg.len * 0.5, 0.04 + 0.12 * t, style.moon, 0.25 + 0.65 * t, .strip, sg.ang, 0, 0.07, 1, t, 0);
            },
            .telegraph_ring => {
                const rr = @min(@max(R, 0.4), 12.0);
                b.decalX(p, rr, rr, style.ink, 0.30, .disc, 0, 0, 0.05, 0, 0, 0);
                b.ring(p, rr, 0.09, rail_col, 0.80 + 0.20 * t);
                b.ring(p, @max(rr * t, 0.12), 0.06, style.moon, 0.45 + 0.45 * t);
                if (f.inner > 0) b.ring(p, @min(f.inner * to_m, rr), 0.08, style.moon, 0.70 + 0.25 * t);
            },
            .telegraph_cone => {
                const cr = @min(@max(R, 0.8), 16.0);
                const ha = coneHalf(f.width);
                b.decalX(p, cr, cr, style.ink, 0.30, .cone, f.dir, ha, 0.05, 0, 0, 0);
                b.decalX(p, cr * t, cr * t, rail_col, 0.32 + 0.35 * t, .cone, f.dir, ha, 0.06, 1, t, 0);
                b.decalX(p, cr, cr, rail_col, 0.85, .arc, f.dir, ha, 0.07, 1, t, 0);
                for ([_]f32{ f.dir + ha, f.dir - ha }) |ra| b.decalX(p.add(Vec2.fromAngle(ra).mul(cr * 0.5)), cr * 0.5, 0.065, rail_col, 0.85, .strip, ra, 0, 0.06, 1, t, 0);
            },
            .telegraph_crescent => {
                const cr = @min(@max(R, 0.8), 14.0);
                const hw = std.math.clamp(f.width * to_m * 0.5, 0.35, 2.2);
                const arc_c = p.sub(Vec2.fromAngle(f.dir).mul(cr));
                const r_out = cr + hw;
                const frac = std.math.clamp(@max(cr - hw, 0.25) / r_out, 0.12, 0.94);
                b.decalX(arc_c, r_out, r_out, style.ink, 0.42, .arc_band, f.dir, 0.85, 0.05, 0, 0, frac);
                b.decalX(arc_c, r_out, r_out, rail_col, 0.78 + 0.18 * t, .arc_band, f.dir, 0.85, 0.06, 1, t, frac);
                if (f.inner > 0) b.decalX(arc_c, r_out, r_out, rail_col, 0.92, .arc_band, f.dir, std.math.clamp(@min(f.inner * to_m, cr) / cr, 0.18, 0.85 * 0.62), 0.068, 1, 1.0, frac);
            },
            .sky_bolt => {
                const br = std.math.clamp(R, 0.7, 3.2);
                const fade = 1.0 - t * t;
                drawBolt(b, .init(p.x, py0 + 13.5, -p.y), .init(p.x, py0 + 0.1, -p.y), 12, 1.6, 0, 1.6, 0.24 * (1.0 - 0.45 * t), 0.10 * (1.0 - 0.45 * t), f.color, fade, t, @intFromFloat(@abs(p.x * 37.0 + p.y * 53.0)), true);
                b.decalX(p, br * 1.15, br * 1.15, f.color, fade * 0.88, .shock, 0, 0, 0.08, 1, t, 0);
                b.ring(p, br * (0.35 + 0.65 * t), 0.11, style.moon, fade * 0.90);
                b.light(.init(p.x, py0 + 2.2, -p.y), vfx.k3(f.color, 2.4 * fade), 6.5);
            },
            .telegraph_bezier => {
                const p2 = f.to.mul(to_m);
                const hw = std.math.clamp(f.width * to_m, 0.25, 3.0);
                var prev = p;
                for (0..16) |si| if (bezStep(p, f.mid.mul(to_m), p2, @as(f32, @floatFromInt(si + 1)) / 16.0, &prev)) |s| {
                    const mid_s = s.a.lerp(s.b, 0.5);
                    const sa = s.seg.angle();
                    b.decalX(mid_s, s.len * 0.56, hw, style.ink, 0.34, .strip, sa, 0, 0.05, 0, 0, 0);
                    b.decalX(mid_s, s.len * 0.56, hw * (0.2 + 0.7 * t), rail_col, 0.28 + 0.38 * t, .strip, sa, 0, 0.055, 1, t, 0);
                    for ([_]Vec2{ mid_s.add(s.r2.mul(hw)), mid_s.sub(s.r2.mul(hw)) }) |rp| b.decalX(rp, s.len * 0.56, 0.075, rail_col, 0.85, .strip, sa, 0, 0.06, 1, t, 0);
                };
                if (f.inner > 0) b.ring(p2, @min(f.inner * to_m, 10.0), 0.09, rail_col, 0.85);
            },
            .bezier_arc => {
                const p1 = f.mid.mul(to_m);
                const hw = std.math.clamp(f.width * to_m, 0.16, 2.2);
                const yy: f32 = if (f.up > 0) f.up else 0.72;
                const fade = 1.0 - t * t;
                var prev = p;
                for (0..18) |si| {
                    const tu0 = @as(f32, @floatFromInt(si)) / 18.0;
                    if (tu0 > @min(t * 2.4, 1.0)) break;
                    const tu1 = @as(f32, @floatFromInt(si + 1)) / 18.0;
                    if (bezStep(p, p1, f.to.mul(to_m), @min(tu1, @min(t * 2.4, 1.0)), &prev)) |s| {
                        const wt = hw * @sin(std.math.clamp((tu0 + tu1) * 0.5, 0.05, 0.95) * std.math.pi) * (1.0 - 0.35 * t);
                        vfx.addQuadBand(b, s.a, s.r2, wt, py0 + yy, s.b, s.r2, wt, py0 + yy, tu0, tu1, .{ f.color[0] * 1.4, f.color[1] * 1.4, f.color[2] * 1.4, fade * 0.92 });
                        vfx.addQuadBand(b, s.a, s.r2, wt * 0.38, py0 + yy + 0.02, s.b, s.r2, wt * 0.38, py0 + yy + 0.02, tu0, tu1, .{ style.moon[0] * 1.6, style.moon[1] * 1.6, style.moon[2] * 1.6, fade * 0.96 });
                    }
                }
                b.light(.init(p1.x, py0 + yy + 0.6, -p1.y), vfx.k3(f.color, 1.8 * fade), 5.5);
            },
            .arc_bolt => {
                const dst2 = f.to.mul(to_m);
                const sy: f32 = if (f.up > 0) f.up else 1.5;
                const dy: f32 = if (f.inner > 0) f.inner else 1.0;
                const fade = 1.0 - t * t;
                drawBolt(b, .init(p.x, sy, -p.y), .init(dst2.x, dy, -dst2.y), 10, 0.9, 0.6, 0.9, 0.16 * (1.0 - 0.35 * t), 0.07 * (1.0 - 0.35 * t), f.color, fade, t, @intFromFloat(@abs(p.x * 31.0 + dst2.y * 47.0)), false);
                b.light(.init((p.x + dst2.x) * 0.5, (sy + dy) * 0.5, -(p.y + dst2.y) * 0.5), vfx.k3(f.color, 2.0 * fade), 4.5);
            },
            .sky_drop => {
                const from2 = if (f.to.x != 0 or f.to.y != 0) f.to.mul(to_m) else p.sub(Vec2.fromAngle(f.dir).mul(3.5));
                const y0: f32 = if (f.up > 0) f.up else 12.0;
                const sc = std.math.clamp(R, 0.25, 1.8);
                if (t < 0.90) {
                    const ft = @min(t / 0.82, 1.0);
                    const cp = from2.lerp(p, ft);
                    const tp2 = from2.lerp(p, @max(0.0, ft - 0.18));
                    emitSeg(b, .init(cp.x, py0 + y0 + (0.25 - y0) * ft, -cp.y), .init(tp2.x, py0 + y0 + (0.25 - y0) * @max(0.0, ft - 0.18), -tp2.y), sc * 0.42, f.color, 2.4, 0.94, ft);
                    dotP(b, .init(cp.x, py0 + y0 + (0.25 - y0) * ft, -cp.y), sc * 0.48, style.moon, 2.6, 0.98, .{}, 0, ft);
                    b.decalX(p, sc * (0.4 + 0.5 * ft), sc * (0.4 + 0.5 * ft), f.color, 0.42 + 0.35 * ft, .glow, 0, 0, 0.06, 1, ft, 0);
                }
                if (t >= 0.78) {
                    const it = std.math.clamp((t - 0.78) / 0.22, 0, 1);
                    b.decalX(p, sc * (0.9 + 1.4 * it), sc * (0.9 + 1.4 * it), f.color, (1.0 - it) * 0.92, .shock, 0, 0, 0.08, 1, it, 0);
                    dotP(b, .init(p.x, py0 + 1.4, -p.y), sc * 0.38, style.moon, 2.8 * (1.0 - it), 1.0 - it, .init(0, 1.5, 0), 1, it);
                }
                b.light(.init(p.x, py0 + 1.5, -p.y), vfx.k3(f.color, 2.0 * (if (t < 0.85) @as(f32, 1.0) else std.math.clamp((1.0 - t) / 0.15, 0, 1))), 5.5);
            },
            .telegraph_laser => {
                const to_m_p = if (f.to.x != 0 or f.to.y != 0) f.to.mul(to_m) else p.add(Vec2.fromAngle(f.dir).mul(@max(R, 2.0)));
                const yy = if (f.up > 0) f.up else 0.9;
                const lw = if (f.width > 0) std.math.clamp(f.width * to_m, 0.02, 0.16) else 0.032;
                const fade = 0.85 * (1.0 - 0.2 * t);
                emitSeg(b, .init(p.x, py0 + yy, -p.y), .init(to_m_p.x, py0 + yy, -to_m_p.y), lw, rail_col, 2.4 * fade, fade, t);
                dotP(b, .init(p.x, py0 + yy, -p.y), lw * 3.0, rail_col, 2.6 * fade, fade, .{}, 0, t);
            },
            .wall_contour => {
                const rad = std.math.clamp(R, 2.5, 9.0);
                const elapsed_s = f.t + alpha * game.dt;
                const fade = 0.90 * std.math.clamp(@max(f.dur - elapsed_s, 0.0) / @min(@max(f.dur, 0.01), 1.5), 0, 1);
                const sweep_dist = @max(rad * 2.5 * std.math.clamp(elapsed_s * 4.5, 0, 1), 1.5);
                const start_p = zon_wall.snapToWall(p);
                var cw_end: ?Vec2 = null;
                for ([_]f32{ 1.0, -1.0 }) |sign| {
                    const arm = zon_wall.traceWallArm(start_p, sign, cw_end, .{ .ds = 0.45, .clamp_step = 0.5, .min_sl = 0.12, .max_pts = 48, .rad_origin = p, .max_rad = rad, .close_dist = 0.6 });
                    if (sign > 0 and arm.len > 2) cw_end = arm.pts[arm.len - 1];
                    if (arm.len < 2) continue;
                    var mnorms: [48]Vec2 = undefined;
                    for (0..arm.len) |vi| {
                        const d_seg = if (vi == 0) arm.pts[1].sub(arm.pts[0]) else if (vi + 1 == arm.len) arm.pts[vi].sub(arm.pts[vi - 1]) else arm.pts[vi + 1].sub(arm.pts[vi - 1]);
                        mnorms[vi] = if (d_seg.len() < 1e-4) arm.normals[vi] else Vec2.init(-d_seg.y / d_seg.len() * sign, d_seg.x / d_seg.len() * sign);
                    }
                    for (0..arm.len - 1) |si| {
                        if (arm.arc[si] > sweep_dist) break;
                        const et = std.math.clamp((sweep_dist - arm.arc[si]) / @max(arm.arc[si + 1] - arm.arc[si], 0.08), 0, 1);
                        const q0 = arm.pts[si];
                        const q1 = q0.lerp(arm.pts[si + 1], et);
                        const taper: f32 = if (arm.closed) 1.0 else std.math.clamp((rad - q0.lerp(q1, 0.5).dist(p)) / 1.5, 0.0, 1.0);
                        const mn1 = mnorms[si].lerp(mnorms[si + 1], et);
                        const wy0 = if (flat_ground) 0.14 else state.gy(q0) + 0.14;
                        const wy1 = if (flat_ground) 0.14 else state.gy(q1) + 0.14;
                        inline for (.{ .{ 0.24, 1.4, 0.42, 0.0 }, .{ 0.085, 2.4, 0.96, 0.02 } }) |ly| vfx.addQuadBand(b, q0, mnorms[si], ly[0], wy0 + ly[3], q1, mn1, ly[0], wy1 + ly[3], -1.0, -1.0, .{ f.color[0] * ly[1], f.color[1] * ly[1], f.color[2] * ly[1], fade * taper * ly[2] });
                    }
                }
            },
        }
    }
}

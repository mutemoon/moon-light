//! Shared simulation `comp.Fx` marker and telegraph renderer (live game view & look-vfx stage).
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const style = @import("style.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const map = game.map;
const to_m: f32 = 1.0 / map.unit_per_m;

fn evalQBez(p0: Vec2, p1: Vec2, p2: Vec2, t: f32) Vec2 {
    const u = 1.0 - t;
    return p0.mul(u * u).add(p1.mul(2.0 * u * t)).add(p2.mul(t * t));
}

fn fxHash(a: usize) f32 {
    var x: u64 = a *% 0x9E3779B97F4A7C15;
    x ^= x >> 31;
    x *%= 0xBF58476D1CE4E5B9;
    x ^= x >> 29;
    return @as(f32, @floatFromInt(x % 4096)) / 4096;
}

pub fn draw(g: *game.Game, b: Builder, alpha: f32, flat_ground: bool) void {
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |row| {
        const f = row.get(.fx);
        const p = row.get(.pos).p.mul(to_m);
        const R = f.radius * to_m;
        const t = std.math.clamp((f.t + alpha * game.dt) / @max(f.dur, 0.01), 0, 1);
        switch (f.kind) {
            .ring => {
                const rr = @min(R, 9.0);
                b.ring(p, rr * (1 - t) + 0.1, 0.10, f.color, 1 - t);
                b.decalX(p, rr, rr, f.color, (1 - t) * 0.5, .glow, 0, 0, 0.06, 1, t, 0);
            },
            .burst => {
                const br = @min(R, 7.5);
                b.decalX(p, br * 1.15, br * 1.15, f.color, (1 - t) * 0.80, .shock, 0, 0, 0.07, 1, t, 0);
                const py0 = if (flat_ground) 0 else state.gy(p);
                for (0..10) |i| {
                    const a = fxHash(i) * std.math.tau;
                    const d = br * 0.75 * @sqrt(fxHash(i + 9));
                    b.s.particles.append(b.gpa, .{
                        .pos_size = .{ p.x + @cos(a) * d, py0 + 0.6 + t * 2, -p.y + @sin(a) * d, 0.05 },
                        .color = .{ f.color[0] * 2, f.color[1] * 2, f.color[2] * 2, 1 - t },
                        .axis = .{ 0, 0.9 * (1 - t) + 0.1, 0, 0 },
                        .param = .{ 1, 0, t, 1 },
                    }) catch {};
                }
            },
            .cone => {
                const cr = @min(@max(R, 0.8), 14.0);
                const half_ang = if (f.width > 0.05 and f.width < std.math.pi)
                    (if (f.width > 1.35) f.width * 0.5 else f.width)
                else
                    0.55;
                b.decalX(p, cr, cr, f.color, (1 - t) * 0.55, .cone, f.dir, half_ang, 0.06, 1, t, 0);
                b.decalX(p, cr, cr, f.color, (1 - t) * 0.82, .arc, f.dir, half_ang, 0.07, 1, t, 0);
            },
            .beam, .arrow => {
                const p2 = f.to.mul(to_m);
                const has_to = (f.to.x != 0 or f.to.y != 0) and p2.dist(p) > 0.15;
                const ang = if (has_to) p2.sub(p).angle() else f.dir;
                const len = @min(if (has_to) p2.dist(p) else @max(R, 0.8), 24.0);
                const mid = p.add(Vec2.fromAngle(ang).mul(len * 0.5));
                const raw_w = if (f.width > 1.0 and f.width < 350.0) f.width * to_m * 0.65 else if (has_to) R else @min(R * 0.35, 1.5);
                const hw = std.math.clamp(raw_w, 0.22, 2.2);
                const alpha_scale: f32 = if (f.kind == .beam) 0.75 else 0.65;
                b.decalX(mid, len * 0.5, hw, f.color, (1 - t) * alpha_scale, .strip, ang, 0, 0.12, 1, t, 0);
                b.decalX(mid, len * 0.5, hw * 0.36, style.moon, (1 - t) * alpha_scale * 0.72, .strip, ang, 0, 0.15, 1, t, 0);
            },
            .telegraph_rect => {
                const rail_col = if (f.team == state.side) f.color else style.ui.bad;
                const p2 = f.to.mul(to_m);
                const has_to = (f.to.x != 0 or f.to.y != 0) and p2.dist(p) > 0.15;
                const ang = if (has_to) p2.sub(p).angle() else f.dir;
                const len = @min(if (has_to) p2.dist(p) else @max(R, 0.8), 36.0);
                const hw = std.math.clamp(f.width * to_m, 0.25, 4.0);
                const fwd2 = Vec2.fromAngle(ang);
                const right2 = Vec2.init(-fwd2.y, fwd2.x);
                const mid = p.add(fwd2.mul(len * 0.5));
                const end_p = p.add(fwd2.mul(len));
                b.decalX(mid, len * 0.5, hw, style.ink, 0.34, .strip, ang, 0, 0.05, 0, 0, 0);
                b.decalX(mid.add(right2.mul(hw)), len * 0.5, 0.075, rail_col, 0.75 + 0.25 * t, .strip, ang, 0, 0.06, 1, t, 0);
                b.decalX(mid.sub(right2.mul(hw)), len * 0.5, 0.075, rail_col, 0.75 + 0.25 * t, .strip, ang, 0, 0.06, 1, t, 0);
                b.decalX(p, hw, 0.075, rail_col, 0.75 + 0.25 * t, .strip, ang + std.math.pi * 0.5, 0, 0.06, 1, t, 0);
                b.decalX(end_p, hw, 0.075, rail_col, 0.75 + 0.25 * t, .strip, ang + std.math.pi * 0.5, 0, 0.06, 1, t, 0);
                b.decalX(mid, len * 0.5, 0.04 + 0.12 * t, style.moon, 0.25 + 0.65 * t, .strip, ang, 0, 0.07, 1, t, 0);
            },
            .telegraph_ring => {
                const rail_col = if (f.team == state.side) f.color else style.ui.bad;
                const rr = @min(@max(R, 0.4), 12.0);
                b.decalX(p, rr, rr, style.ink, 0.30, .disc, 0, 0, 0.05, 0, 0, 0);
                b.ring(p, rr, 0.09, rail_col, 0.80 + 0.20 * t);
                b.ring(p, @max(rr * t, 0.12), 0.06, style.moon, 0.45 + 0.45 * t);
                if (f.inner > 0) b.ring(p, @min(f.inner * to_m, rr), 0.08, style.moon, 0.70 + 0.25 * t);
            },
            .telegraph_cone => {
                const rail_col = if (f.team == state.side) f.color else style.ui.bad;
                const cr = @min(@max(R, 0.8), 16.0);
                const half_ang = if (f.width > 0.05 and f.width < std.math.pi) (if (f.width > 1.35) f.width * 0.5 else f.width) else 0.55;
                b.decalX(p, cr, cr, style.ink, 0.30, .cone, f.dir, half_ang, 0.05, 0, 0, 0);
                b.decalX(p, cr * t, cr * t, rail_col, 0.32 + 0.35 * t, .cone, f.dir, half_ang, 0.06, 1, t, 0);
                b.decalX(p, cr, cr, rail_col, 0.85, .arc, f.dir, half_ang, 0.07, 1, t, 0);
                for ([_]f32{ f.dir + half_ang, f.dir - half_ang }) |ra| {
                    b.decalX(p.add(Vec2.fromAngle(ra).mul(cr * 0.5)), cr * 0.5, 0.065, rail_col, 0.85, .strip, ra, 0, 0.06, 1, t, 0);
                }
            },
            .telegraph_crescent => {
                const rail_col = if (f.team == state.side) f.color else style.ui.bad;
                const cr = @min(@max(R, 0.8), 14.0);
                const hw = std.math.clamp(f.width * to_m * 0.5, 0.35, 2.2);
                const half_ang: f32 = 0.85;
                const fwd2 = Vec2.fromAngle(f.dir);
                const arc_c = p.sub(fwd2.mul(cr));
                const r_out = cr + hw;
                const r_in = @max(cr - hw, 0.25);
                const r_in_frac = std.math.clamp(r_in / r_out, 0.12, 0.94);
                b.decalX(arc_c, r_out, r_out, style.ink, 0.42, .arc_band, f.dir, half_ang, 0.05, 0, 0, r_in_frac);
                b.decalX(arc_c, r_out, r_out, rail_col, 0.78 + 0.18 * t, .arc_band, f.dir, half_ang, 0.06, 1, t, r_in_frac);
                if (f.inner > 0) {
                    const ir = @min(f.inner * to_m, cr);
                    const inner_half = std.math.clamp(ir / cr, 0.18, half_ang * 0.62);
                    b.decalX(arc_c, r_out, r_out, rail_col, 0.92, .arc_band, f.dir, inner_half, 0.068, 1, 1.0, r_in_frac);
                }
            },
            .sky_bolt => {
                const py0 = if (flat_ground) 0 else state.gy(p);
                const br = std.math.clamp(R, 0.7, 3.2);
                const fade = 1.0 - t * t;
                const nseg: usize = 12;
                const top_h: f32 = 13.5;
                var prev_x: f32 = p.x;
                var prev_y: f32 = py0 + top_h;
                var prev_z: f32 = -p.y;
                const seed: usize = @intFromFloat(@abs(p.x * 37.0 + p.y * 53.0));
                for (0..nseg) |si| {
                    const f1 = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(nseg));
                    const ny = py0 + top_h * (1.0 - f1) + 0.1 * f1;
                    const taper = @sin(f1 * std.math.pi);
                    const jx = if (si + 1 == nseg) 0.0 else (fxHash(seed + si * 7) - 0.5) * 1.6 * taper;
                    const jz = if (si + 1 == nseg) 0.0 else (fxHash(seed + si * 11 + 5) - 0.5) * 1.6 * taper;
                    const nx = p.x + jx;
                    const nz = -p.y + jz;
                    const mx = (prev_x + nx) * 0.5;
                    const my = (prev_y + ny) * 0.5;
                    const mz = (prev_z + nz) * 0.5;
                    const hx = (nx - prev_x) * 0.5;
                    const hy = (ny - prev_y) * 0.5;
                    const hz = (nz - prev_z) * 0.5;
                    b.s.particles.append(b.gpa, .{
                        .pos_size = .{ mx, my, mz, 0.24 * (1.0 - 0.45 * t) },
                        .color = .{ f.color[0] * 2.2 * fade, f.color[1] * 2.2 * fade, f.color[2] * 2.2 * fade, fade },
                        .axis = .{ hx, hy, hz, 0 },
                        .param = .{ 1, 0, t, 1 },
                    }) catch {};
                    b.s.particles.append(b.gpa, .{
                        .pos_size = .{ mx, my, mz, 0.10 * (1.0 - 0.45 * t) },
                        .color = .{ style.moon[0] * 2.6 * fade, style.moon[1] * 2.6 * fade, style.moon[2] * 2.6 * fade, fade },
                        .axis = .{ hx, hy, hz, 0 },
                        .param = .{ 1, 0, t, 1 },
                    }) catch {};
                    if (si == 4 or si == 7 or si == 9) {
                        const bx = nx + (fxHash(seed + si * 19) - 0.5) * 2.4;
                        const by = ny - 1.4;
                        const bz = nz + (fxHash(seed + si * 23) - 0.5) * 2.4;
                        b.s.particles.append(b.gpa, .{
                            .pos_size = .{ (nx + bx) * 0.5, (ny + by) * 0.5, (nz + bz) * 0.5, 0.08 * (1.0 - 0.5 * t) },
                            .color = .{ f.color[0] * 1.9 * fade, f.color[1] * 1.9 * fade, f.color[2] * 1.9 * fade, fade * 0.85 },
                            .axis = .{ (bx - nx) * 0.5, (by - ny) * 0.5, (bz - nz) * 0.5, 0 },
                            .param = .{ 1, 0, t, 1 },
                        }) catch {};
                    }
                    prev_x = nx;
                    prev_y = ny;
                    prev_z = nz;
                }
                b.decalX(p, br * 1.15, br * 1.15, f.color, fade * 0.88, .shock, 0, 0, 0.08, 1, t, 0);
                b.ring(p, br * (0.35 + 0.65 * t), 0.11, style.moon, fade * 0.90);
                b.light(.init(p.x, py0 + 2.2, -p.y), .{ f.color[0] * 2.4 * fade, f.color[1] * 2.4 * fade, f.color[2] * 2.4 * fade }, 6.5);
            },
            .telegraph_bezier => {
                const rail_col = if (f.team == state.side) f.color else style.ui.bad;
                const p1 = f.mid.mul(to_m);
                const p2 = f.to.mul(to_m);
                const hw = std.math.clamp(f.width * to_m, 0.25, 3.0);
                const nseg: usize = 16;
                var prev = p;
                for (0..nseg) |si| {
                    const u = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(nseg));
                    const cur = evalQBez(p, p1, p2, u);
                    const seg = cur.sub(prev);
                    const sl = seg.len();
                    if (sl > 0.04) {
                        const mid_s = prev.lerp(cur, 0.5);
                        const sa = seg.angle();
                        const right2 = Vec2.init(-seg.y / sl, seg.x / sl);
                        b.decalX(mid_s, sl * 0.56, hw, style.ink, 0.34, .strip, sa, 0, 0.05, 0, 0, 0);
                        b.decalX(mid_s, sl * 0.56, hw * (0.2 + 0.7 * t), rail_col, 0.28 + 0.38 * t, .strip, sa, 0, 0.055, 1, t, 0);
                        b.decalX(mid_s.add(right2.mul(hw)), sl * 0.56, 0.075, rail_col, 0.85, .strip, sa, 0, 0.06, 1, t, 0);
                        b.decalX(mid_s.sub(right2.mul(hw)), sl * 0.56, 0.075, rail_col, 0.85, .strip, sa, 0, 0.06, 1, t, 0);
                    }
                    prev = cur;
                }
                if (f.inner > 0) b.ring(p2, @min(f.inner * to_m, 10.0), 0.09, rail_col, 0.85);
            },
            .bezier_arc => {
                const p1 = f.mid.mul(to_m);
                const p2 = f.to.mul(to_m);
                const hw = std.math.clamp(f.width * to_m, 0.16, 2.2);
                const yy: f32 = if (f.up > 0) f.up else 0.72;
                const fade = 1.0 - t * t;
                const t_max = @min(t * 2.4, 1.0);
                const nseg: usize = 18;
                const py0 = if (flat_ground) 0 else state.gy(p);
                var prev = p;
                for (0..nseg) |si| {
                    const tu0 = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(nseg));
                    const tu1 = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(nseg));
                    if (tu0 > t_max) break;
                    const c1 = evalQBez(p, p1, p2, @min(tu1, t_max));
                    const seg = c1.sub(prev);
                    const sl = seg.len();
                    if (sl > 0.04) {
                        const r2 = Vec2.init(-seg.y / sl, seg.x / sl);
                        const w_taper = hw * @sin(std.math.clamp((tu0 + tu1) * 0.5, 0.05, 0.95) * std.math.pi) * (1.0 - 0.35 * t);
                        const a0: Vec3 = .init(prev.x + r2.x * w_taper, py0 + yy, -(prev.y + r2.y * w_taper));
                        const b0: Vec3 = .init(prev.x - r2.x * w_taper, py0 + yy, -(prev.y - r2.y * w_taper));
                        const c0: Vec3 = .init(c1.x + r2.x * w_taper, py0 + yy, -(c1.y + r2.y * w_taper));
                        const d0: Vec3 = .init(c1.x - r2.x * w_taper, py0 + yy, -(c1.y - r2.y * w_taper));
                        b.s.ribbons.append(b.gpa, .{
                            .a = .{ a0.x, a0.y, a0.z, tu0 },
                            .b = .{ b0.x, b0.y, b0.z, tu0 },
                            .c = .{ c0.x, c0.y, c0.z, tu1 },
                            .d = .{ d0.x, d0.y, d0.z, tu1 },
                            .color = .{ f.color[0] * 1.4, f.color[1] * 1.4, f.color[2] * 1.4, fade * 0.92 },
                        }) catch {};
                        const cw = w_taper * 0.38;
                        const a1: Vec3 = .init(prev.x + r2.x * cw, py0 + yy + 0.02, -(prev.y + r2.y * cw));
                        const b1: Vec3 = .init(prev.x - r2.x * cw, py0 + yy + 0.02, -(prev.y - r2.y * cw));
                        const c2: Vec3 = .init(c1.x + r2.x * cw, py0 + yy + 0.02, -(c1.y + r2.y * cw));
                        const d1: Vec3 = .init(c1.x - r2.x * cw, py0 + yy + 0.02, -(c1.y - r2.y * cw));
                        b.s.ribbons.append(b.gpa, .{
                            .a = .{ a1.x, a1.y, a1.z, tu0 },
                            .b = .{ b1.x, b1.y, b1.z, tu0 },
                            .c = .{ c2.x, c2.y, c2.z, tu1 },
                            .d = .{ d1.x, d1.y, d1.z, tu1 },
                            .color = .{ style.moon[0] * 1.6, style.moon[1] * 1.6, style.moon[2] * 1.6, fade * 0.96 },
                        }) catch {};
                    }
                    prev = c1;
                }
                b.light(.init(p1.x, py0 + yy + 0.6, -p1.y), .{ f.color[0] * 1.8 * fade, f.color[1] * 1.8 * fade, f.color[2] * 1.8 * fade }, 5.5);
            },
            .arc_bolt => {
                const dst2 = f.to.mul(to_m);
                const sy: f32 = if (f.up > 0) f.up else 1.5;
                const dy: f32 = if (f.inner > 0) f.inner else 1.0;
                const fade = 1.0 - t * t;
                const nseg: usize = 10;
                const seed: usize = @intFromFloat(@abs(p.x * 31.0 + dst2.y * 47.0));
                var px0 = p.x;
                var py_cur = sy;
                var pz0 = -p.y;
                for (0..nseg) |si| {
                    const f1 = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(nseg));
                    const taper = @sin(f1 * std.math.pi);
                    const jx = if (si + 1 == nseg) 0.0 else (fxHash(seed + si * 7) - 0.5) * 0.9 * taper;
                    const jy = if (si + 1 == nseg) 0.0 else (fxHash(seed + si * 11 + 3) - 0.5) * 0.6 * taper;
                    const jz = if (si + 1 == nseg) 0.0 else (fxHash(seed + si * 13 + 9) - 0.5) * 0.9 * taper;
                    const nx = p.x + (dst2.x - p.x) * f1 + jx;
                    const ny = sy + (dy - sy) * f1 + jy;
                    const nz = -p.y + (-dst2.y + p.y) * f1 + jz;
                    const mx = (px0 + nx) * 0.5;
                    const my = (py_cur + ny) * 0.5;
                    const mz = (pz0 + nz) * 0.5;
                    const hx = (nx - px0) * 0.5;
                    const hy = (ny - py_cur) * 0.5;
                    const hz = (nz - pz0) * 0.5;
                    b.s.particles.append(b.gpa, .{
                        .pos_size = .{ mx, my, mz, 0.16 * (1.0 - 0.35 * t) },
                        .color = .{ f.color[0] * 2.2 * fade, f.color[1] * 2.2 * fade, f.color[2] * 2.2 * fade, fade },
                        .axis = .{ hx, hy, hz, 0 },
                        .param = .{ 1, 0, t, 1 },
                    }) catch {};
                    b.s.particles.append(b.gpa, .{
                        .pos_size = .{ mx, my, mz, 0.07 * (1.0 - 0.35 * t) },
                        .color = .{ style.moon[0] * 2.5 * fade, style.moon[1] * 2.5 * fade, style.moon[2] * 2.5 * fade, fade },
                        .axis = .{ hx, hy, hz, 0 },
                        .param = .{ 1, 0, t, 1 },
                    }) catch {};
                    px0 = nx;
                    py_cur = ny;
                    pz0 = nz;
                }
                b.light(.init((p.x + dst2.x) * 0.5, (sy + dy) * 0.5, -(p.y + dst2.y) * 0.5), .{ f.color[0] * 2.0 * fade, f.color[1] * 2.0 * fade, f.color[2] * 2.0 * fade }, 4.5);
            },
            .sky_drop => {
                const py0 = if (flat_ground) 0 else state.gy(p);
                const from2 = if (f.to.x != 0 or f.to.y != 0) f.to.mul(to_m) else p.sub(Vec2.fromAngle(f.dir).mul(3.5));
                const y0: f32 = if (f.up > 0) f.up else 12.0;
                const sc = std.math.clamp(f.radius * to_m, 0.25, 1.8);
                const fade = if (t < 0.85) @as(f32, 1.0) else std.math.clamp((1.0 - t) / 0.15, 0, 1);
                if (t < 0.90) {
                    const ft = @min(t / 0.82, 1.0);
                    const cp = from2.lerp(p, ft);
                    const cy = y0 + (0.25 - y0) * ft;
                    const tp2 = from2.lerp(p, @max(0.0, ft - 0.18));
                    const ty = y0 + (0.25 - y0) * @max(0.0, ft - 0.18);
                    const mx = (cp.x + tp2.x) * 0.5;
                    const my = (py0 + cy + py0 + ty) * 0.5;
                    const mz = -(cp.y + tp2.y) * 0.5;
                    b.s.particles.append(b.gpa, .{
                        .pos_size = .{ mx, my, mz, sc * 0.42 },
                        .color = .{ f.color[0] * 2.4, f.color[1] * 2.4, f.color[2] * 2.4, 0.94 },
                        .axis = .{ (tp2.x - cp.x) * 0.5, (ty - cy) * 0.5, -(tp2.y - cp.y) * 0.5, 0 },
                        .param = .{ 1, 0, ft, 1 },
                    }) catch {};
                    b.s.particles.append(b.gpa, .{
                        .pos_size = .{ cp.x, py0 + cy, -cp.y, sc * 0.48 },
                        .color = .{ style.moon[0] * 2.6, style.moon[1] * 2.6, style.moon[2] * 2.6, 0.98 },
                        .axis = .{ 0, 0, 0, 0 },
                        .param = .{ 0, 0, ft, 1 },
                    }) catch {};
                    b.decalX(p, sc * (0.4 + 0.5 * ft), sc * (0.4 + 0.5 * ft), f.color, 0.42 + 0.35 * ft, .glow, 0, 0, 0.06, 1, ft, 0);
                }
                if (t >= 0.78) {
                    const it = std.math.clamp((t - 0.78) / 0.22, 0, 1);
                    b.decalX(p, sc * (0.9 + 1.4 * it), sc * (0.9 + 1.4 * it), f.color, (1.0 - it) * 0.92, .shock, 0, 0, 0.08, 1, it, 0);
                    b.s.particles.append(b.gpa, .{
                        .pos_size = .{ p.x, py0 + 1.4, -p.y, sc * 0.38 },
                        .color = .{ style.moon[0] * 2.8 * (1.0 - it), style.moon[1] * 2.8 * (1.0 - it), style.moon[2] * 2.8 * (1.0 - it), 1.0 - it },
                        .axis = .{ 0, 1.5, 0, 0 },
                        .param = .{ 1, 0, it, 1 },
                    }) catch {};
                }
                b.light(.init(p.x, py0 + 1.5, -p.y), .{ f.color[0] * 2.0 * fade, f.color[1] * 2.0 * fade, f.color[2] * 2.0 * fade }, 5.5);
            },
            .telegraph_laser => {
                const to_m_p = if (f.to.x != 0 or f.to.y != 0) f.to.mul(to_m) else p.add(Vec2.fromAngle(f.dir).mul(@max(f.radius * to_m, 2.0)));
                const seg = to_m_p.sub(p);
                const yy = if (f.up > 0) f.up else 0.9;
                const py0 = if (flat_ground) 0 else state.gy(p);
                const lw = if (f.width > 0) std.math.clamp(f.width * to_m, 0.02, 0.16) else 0.032;
                const col = if (f.team == state.side) f.color else style.ui.bad;
                const fade = 0.85 * (1.0 - 0.2 * t);
                b.s.particles.append(b.gpa, .{
                    .pos_size = .{ (p.x + to_m_p.x) * 0.5, py0 + yy, -(p.y + to_m_p.y) * 0.5, lw },
                    .color = .{ col[0] * 2.4 * fade, col[1] * 2.4 * fade, col[2] * 2.4 * fade, fade },
                    .axis = .{ seg.x * 0.5, 0, -seg.y * 0.5, 0 },
                    .param = .{ 1, 0, t, 1 },
                }) catch {};
                b.s.particles.append(b.gpa, .{
                    .pos_size = .{ p.x, py0 + yy, -p.y, lw * 3.0 },
                    .color = .{ col[0] * 2.6 * fade, col[1] * 2.6 * fade, col[2] * 2.6 * fade, fade },
                    .axis = .{ 0, 0, 0, 0 },
                    .param = .{ 0, 0, t, 1 },
                }) catch {};
            },
            .wall_contour => {
                const rad = std.math.clamp(f.radius * to_m, 2.5, 9.0);
                const elapsed_s = f.t + alpha * game.dt;
                const rem_s = @max(f.dur - elapsed_s, 0.0);
                const fade = 0.90 * std.math.clamp(rem_s / @min(@max(f.dur, 0.01), 1.5), 0, 1);
                const sweep_dist = @max(rad * 2.5 * std.math.clamp(elapsed_s * 4.5, 0, 1), 1.5);
                const e_grad: f32 = 0.25;
                const ds: f32 = 0.45;
                const wGrad = struct {
                    fn grad(q: Vec2) Vec2 {
                        const gx = game.map.terrain.wall(.{ .x = q.x + e_grad, .y = q.y }) - game.map.terrain.wall(.{ .x = q.x - e_grad, .y = q.y });
                        const gy = game.map.terrain.wall(.{ .x = q.x, .y = q.y + e_grad }) - game.map.terrain.wall(.{ .x = q.x, .y = q.y - e_grad });
                        const l = @sqrt(gx * gx + gy * gy);
                        return if (l < 1e-4) Vec2.init(1, 0) else Vec2.init(gx / l, gy / l);
                    }
                }.grad;
                var start_p = p;
                for (0..12) |_| {
                    const w = game.map.terrain.wall(start_p);
                    if (@abs(w) < 0.05) break;
                    start_p = start_p.sub(wGrad(start_p).mul(std.math.clamp(w, -0.5, 0.5)));
                }
                var cw_end: ?Vec2 = null;
                for ([_]f32{ 1.0, -1.0 }) |sign| {
                    var pts: [48]Vec2 = undefined;
                    var norms: [48]Vec2 = undefined;
                    var arcs: [48]f32 = undefined;
                    pts[0] = start_p;
                    norms[0] = wGrad(start_p);
                    arcs[0] = 0;
                    var len: usize = 1;
                    var cur_arc: f32 = 0;
                    var closed = false;
                    while (len < pts.len) {
                        const n_prev = norms[len - 1];
                        const tang = Vec2.init(-n_prev.y * sign, n_prev.x * sign);
                        var nxt = pts[len - 1].add(tang.mul(ds));
                        for (0..3) |_| {
                            const w = game.map.terrain.wall(nxt);
                            nxt = nxt.sub(wGrad(nxt).mul(std.math.clamp(w, -0.5, 0.5)));
                        }
                        if (nxt.dist(p) > rad) break;
                        const sl = nxt.dist(pts[len - 1]);
                        if (sl < 0.12) break;
                        cur_arc += sl;
                        pts[len] = nxt;
                        norms[len] = wGrad(nxt);
                        arcs[len] = cur_arc;
                        len += 1;
                        if (len > 4 and nxt.dist(start_p) < 0.6) {
                            closed = true;
                            break;
                        }
                        if (cw_end) |ce| if (len > 2 and nxt.dist(ce) < 0.6) {
                            closed = true;
                            break;
                        };
                    }
                    if (sign > 0 and len > 2) cw_end = pts[len - 1];
                    if (len < 2) continue;
                    // Mitered outward normals at each joint along the boundary polyline.
                    var mnorms: [48]Vec2 = undefined;
                    for (0..len) |vi| {
                        const d_seg = if (vi == 0) pts[1].sub(pts[0]) else if (vi + 1 == len) pts[vi].sub(pts[vi - 1]) else pts[vi + 1].sub(pts[vi - 1]);
                        const dl = d_seg.len();
                        const sn = if (dl < 1e-4) norms[vi] else Vec2.init(-d_seg.y / dl * sign, d_seg.x / dl * sign);
                        mnorms[vi] = sn;
                    }
                    for (0..len - 1) |si| {
                        if (arcs[si] > sweep_dist) break;
                        const seg_end_t = std.math.clamp((sweep_dist - arcs[si]) / @max(arcs[si + 1] - arcs[si], 0.08), 0, 1);
                        const q0 = pts[si];
                        const q1 = pts[si].lerp(pts[si + 1], seg_end_t);
                        const d_mid = q0.lerp(q1, 0.5).dist(p);
                        const end_taper: f32 = if (closed) 1.0 else std.math.clamp((rad - d_mid) / 1.5, 0.0, 1.0);
                        const mn0 = mnorms[si];
                        const mn1 = mnorms[si].lerp(mnorms[si + 1], seg_end_t);
                        const py0 = if (flat_ground) 0.14 else state.gy(q0) + 0.14;
                        const py1 = if (flat_ground) 0.14 else state.gy(q1) + 0.14;
                        inline for (.{ .{ 0.24, 1.4, 0.42 }, .{ 0.085, 2.4, 0.96 } }) |layer| {
                            const hw_l = layer[0];
                            const lum_l = layer[1];
                            const a_l = layer[2];
                            const seg_a = fade * end_taper * a_l;
                            const dy_l: f32 = if (lum_l > 2.0) 0.02 else 0.0;
                            b.s.ribbons.append(b.gpa, .{
                                .a = .{ q0.x + mn0.x * hw_l, py0 + dy_l, -(q0.y + mn0.y * hw_l), -1.0 },
                                .b = .{ q0.x - mn0.x * hw_l, py0 + dy_l, -(q0.y - mn0.y * hw_l), -1.0 },
                                .c = .{ q1.x + mn1.x * hw_l, py1 + dy_l, -(q1.y + mn1.y * hw_l), -1.0 },
                                .d = .{ q1.x - mn1.x * hw_l, py1 + dy_l, -(q1.y - mn1.y * hw_l), -1.0 },
                                .color = .{ f.color[0] * lum_l, f.color[1] * lum_l, f.color[2] * lum_l, seg_a },
                            }) catch {};
                        }
                    }
                }
            },
        }
    }
}

//! 弦 (Cord): 3D 踢腿光刃丝带、双切真伤蓄力环与十字真伤斩、弧扫外圈甜区弧、悬索银丝、3D 六柱月牢结界。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_camille.zig");
const style = @import("style.zig");
const data = game.data;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;
const wm = vfx.wm;
const mm = vfx.mm;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const hue = style.hue[@intFromEnum(data.HeroKind.camille)];
const T = vfx.vt.camille;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});
const gold = style.gold;
const moon = style.moon;

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .camille_e => v.splinter(at(p, 1.0), dir3(c.dir), 4.2, 0.08, k3(moon, 1.5), 0.16, .cut),
        .camille_r => {
            v.splinter(at(p, 0.9), .init(0, 1, 0), 2.8, 0.14, k3(hue, 1.6), 0.22, .cut);
            v.flash(at(p, 1.3), 1.3, hue, 0.22);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    const p = wm(c.p);
    if (c.a.style == .camille_w) {
        const rr = mm(c.a.range);
        const arc_half = @max(c.a.radius - 0.05, 0.1);
        v.mark(.{ .p = p, .r = rr, .ry = rr, .dur = 0.65, .col = style.ink, .a = 0.44, .kind = .cone, .rot = c.dir, .param = c.a.radius, .add = 0 });
        v.mark(.{ .p = p, .r = rr, .ry = rr, .dur = 0.34, .col = m3(hue, moon, 0.50), .a = 0.92, .kind = .arc_band, .rot = c.dir, .param = c.a.radius, .seed = data.camille.w_inner_r / c.a.range, .add = 1, .height = 0.07 });
        v.arc(p, rr, c.dir, arc_half, 0.26, k3(hue, 1.5), 0.85, 0.90);
        v.arc(p, rr * 0.88, c.dir, arc_half, 0.16, moon, 1.15, 0.70);
        v.arc(p, mm(data.camille.w_inner_r), c.dir, arc_half, 0.20, style.slate, 0.40, 0.40);
        for (0..7) |i| {
            const f = @as(f32, @floatFromInt(i)) / 3.0 - 1.0;
            const sa = c.dir + f * arc_half * 0.85;
            const sp = p.add(Vec2.fromAngle(sa).mul(rr * (0.65 + 0.28 * v.rnd())));
            v.emit(.{ .kind = .sliver, .n = 2, .p = at(sp, 0.75), .jitter = 0.15, .dir = dir3(c.dir + pi * 0.5), .speed = .{ 4, 8 }, .drag = 6, .life = .{ 0.16, 0.26 }, .s0 = 0.045, .col = k3(hue, 1.7), .col2 = moon, .stretch = 0.06 });
        }
        v.light(at(p.add(Vec2.fromAngle(c.dir).mul(rr * 0.6)), 0.9), k3(hue, 1.9), 5.0, 0.28);
        v.bump(p, 0.16);
    }
}

pub fn area(v: *Vfx, e: anytype) void {
    _ = v;
    _ = e;
}

pub fn kit(v: *Vfx, g: *game.Game, k: anytype) void {
    const p = wm(k.p);
    const to = wm(k.to);
    const d = to.sub(p);
    const ang = if (d.len() > 0.05) d.angle() else 0;
    switch (k.tag) {
        .camille_q => {
            if (k.seg == 1) {
                v.splinter(at(p, 1.0), dir3(ang), 2.2, 0.14, k3(hue, 1.5), 0.18, .cut);
                v.sprite(at(p.add(Vec2.fromAngle(ang).mul(1.2)), 1.0), tx(T, .snip, .{ .erode = 0.5 }), 0.6, 1.5, 0.18, k3(hue, 1.15), 1, 0);
                v.flash(at(p, 1.0), 0.9, hue, 0.14);
                v.flecks(at(p, 1.0), dir3(ang), 6, moon, 6.0);
            } else {
                v.anims.get(k.src).play(&clips.q2);
                if (k.seg >= 3) {
                    v.splinter(at(p, 1.0), dir3(ang + 0.55), 2.8, 0.18, k3(moon, 1.7), 0.24, .cut);
                    v.splinter(at(p, 1.0), dir3(ang - 0.55), 2.8, 0.18, k3(gold, 1.6), 0.24, .cut);
                    for ([_]f32{ 0.55, -0.55 }) |da| v.stamp(p.add(Vec2.fromAngle(ang + da).mul(1.4)), 1.5, 0.5, ang + da, tx(T, .snip_true, .{}), 0.35, k3(m3(gold, moon, 0.3), 1.05), 1.0, 0);
                    v.emit(.{ .kind = .star, .n = 8, .p = at(p, 1.05), .jitter = 0.35, .up = 1.4, .drag = 2.2, .life = .{ 0.25, 0.45 }, .s0 = 0.16, .col = k3(gold, 1.7), .col2 = moon });
                    v.flash(at(p, 1.0), 1.35, m3(moon, gold, 0.5), 0.20);
                    v.light(at(p, 1.1), k3(gold, 2.2), 5.0, 0.30);
                    v.bump(p, 0.24);
                } else {
                    v.splinter(at(p, 1.0), dir3(ang), 2.4, 0.16, k3(hue, 1.5), 0.20, .cut);
                    v.sprite(at(p.add(Vec2.fromAngle(ang).mul(1.1)), 1.0), tx(T, .snip, .{ .erode = 0.5 }), 0.6, 1.4, 0.18, k3(hue, 1.15), 1, 0);
                    v.flecks(at(p, 1.0), dir3(ang), 6, hue, 6.0);
                    v.flash(at(p, 1.0), 1.0, hue, 0.16);
                }
            }
        },
        .camille_hook => {
            if (k.seg == 0) {
                if (d.len() > 0.05) v.splinter(at(p, 1.0), dir3(ang), d.len(), 0.10, k3(moon, 1.5), 0.20, .cut);
                if (d.len() > 0.05) v.stamp(p.lerp(to, 0.5), d.len() * 0.5, 0.3, ang, tx(T, .rope, .{}), 0.35, m3(hue, moon, 0.35), 0.9, 0);
                v.sprite(at(to, 1.1), tx(T, .rope_hook, .{ .erode = 0.5 }), 0.5, 1.2, 0.2, k3(hue, 1.15), 1, 0.3);
                v.flash(at(to, 1.1), 1.1, m3(moon, hue, 0.5), 0.18);
            } else if (k.seg == 1) {
                v.anims.get(k.src).play(&clips.e_dive);
                if (d.len() > 0.05) {
                    v.splinter(at(p, 1.0), dir3(ang), d.len(), 0.14, k3(hue, 1.7), 0.26, .cut);
                    v.mark(.{ .p = p.lerp(to, 0.5), .r = d.len() * 0.5, .ry = 0.35, .dur = 0.28, .col = hue, .a = 0.72, .kind = .trail, .rot = ang, .add = 1 });
                }
                v.mist(p, 0.4, 6, 2.5);
                v.emit(.{ .kind = .smoke, .n = 3, .p = at(p, 0.5), .jitter = 0.3, .up = 0.4, .drag = 2.5, .life = .{ 0.4, 0.7 }, .s0 = 0.4, .s1 = 1.0, .col = k3(style.mist, 0.8), .alpha = 0.4, .add = 0, .spin = 1, .tex = tx(T, .bounce, .{ .erode = 0.5 }) });
            } else {
                const f = if (g.w.get(k.src, .pos)) |ps| ps.face else 0;
                v.splinter(at(p, 1.0), dir3(f), 2.4, 0.16, k3(hue, 1.6), 0.20, .cut);
                v.flecks(at(p, 1.0), dir3(f), 10, moon, 7.0);
                v.emit(.{ .kind = .star, .n = 6, .p = at(p, 1.0), .jitter = 0.25, .up = 1.0, .drag = 2.5, .life = .{ 0.2, 0.4 }, .s0 = 0.14, .col = k3(hue, 1.6), .col2 = moon });
                v.flash(at(p, 1.0), 1.2, m3(moon, hue, 0.5), 0.18);
                v.bump(p, 0.22);
            }
        },
        .camille_cage => {
            const r = mm(data.camille.r_arena_r);
            v.mark(.{ .p = p, .r = r * 0.96, .ry = 0, .dur = 1.2, .col = style.ink, .a = 0.42, .kind = .swirl, .add = 0 });
            v.shock(p, r, 0.50, hue);
            v.dial(p, r, 0.95, hue, 1);
            v.stamp(p, r, r, 0, tx(T, .cell, .{}), 1.4, hue, 0.8, 0.05);
            v.stamp(p, r * 0.98, r * 0.98, v.rnd() * 6, tx(T, .cell_threads, .{ .erode = -0.4 }), 1.2, m3(hue, moon, 0.35), 0.6, 0);
            v.teeth(p, r, 12, m3(hue, moon, 0.4), 0.24, 0.9, 0.1);
            v.light(at(p, 1.6), k3(hue, 2.3), r + 2.8, 0.42);
            v.bump(p, 0.30);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = g;
    _ = e;
    const ck = &h.kit.camille;
    const tc = state.color(@intCast(team));
    const a1 = &data.hero(.camille).abilities[1];
    const emp_q = ck.q_stage == 2 and ck.q_elapsed >= data.camille.q_true_delay;

    // 3D Kick-Leg Ribbon on attacks, kicks & dives.
    if (st.clip) |c| {
        const kick = c == &clips.attack_a or c == &clips.attack_b or c == &clips.q or c == &clips.q2 or c == &clips.w or c == &clips.e_dive;
        const win = if (c.hit == 0) st.clip_t < 0.26 else (@abs(st.clip_t - c.hit) < 0.16);
        if (kick and win and st.nt_l >= 3) {
            const big = c == &clips.w or c == &clips.q2 or c == &clips.e_dive;
            const r_col = if (emp_q) m3(moon, gold, 0.40) else m3(hue, moon, 0.40);
            v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 22)], if (big) 0.38 else 0.26, 0.24, r_col, 1.3);
        }
    }
    if (dash != null and st.nt_l >= 3) {
        v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 18)], 0.30, 0.20, m3(hue, moon, 0.45), 1.2);
    }

    // Dynamic W inner cone + high-contrast outer sweetspot arc_band telegraph.
    if (h.cast.slot == 1) {
        const f = std.math.clamp(1 - h.cast.t / @max(a1.windup, 0.01), 0, 1);
        const wr = mm(a1.range);
        const ratio = data.camille.w_inner_r / a1.range;
        b.decalX(p, wr, wr, style.ink, 0.24, .cone, face, a1.radius, 0.048, 0, f, 0);
        b.decalX(p, wr, wr, style.ink, 0.50 + 0.16 * f, .arc_band, face, a1.radius, 0.052, 0, f, ratio);
        b.decalX(p, wr, wr, m3(hue, moon, 0.55), 0.65 + 0.30 * f, .arc_band, face, a1.radius, 0.066, 1, f, ratio);
    }

    // Q2 true-damage charge timing ring.
    if (ck.q_win > 0) {
        if (ck.q_stage == 2 and !emp_q) {
            const qf = std.math.clamp(ck.q_elapsed / data.camille.q_true_delay, 0, 1);
            b.ring(p, 1.5 - 0.65 * qf, 0.07, hue, 0.55 + 0.25 * qf);
        } else if (emp_q) {
            b.ring(p, 1.05, 0.10, m3(moon, gold, 0.45), 0.90);
            v.emit(.{ .kind = .spark, .n = v.rate(14, dt), .p = at(p, 0.5), .jitter = 0.28, .up = 1.0, .life = .{ 0.15, 0.28 }, .s0 = 0.04, .col = k3(gold, 1.6), .col2 = moon });
        } else {
            b.ring(p, 0.95, 0.07, hue, 0.65);
        }
    }

    // E wall-cling grapple line + lance-dive strip telegraph.
    if (ck.e_wall_t > 0) {
        const wp = wm(ck.e_aim);
        const d = wp.sub(p);
        v.line(b, at(p, 1.0), at(wp, 0.9), 0.032, moon, 0.85);
        if (d.len() > 0.1) b.decalX(p.lerp(wp, 0.5), d.len() * 0.5, 0.55, tc, 0.38, .strip, d.angle(), 0, 0.05, 0, 1 - ck.e_wall_t / data.camille.e_wall_hold, 0);
        b.ring(wp, 0.55, 0.08, hue, 0.85);
    }

    // R 3D Hexagonal Moon-Cage.
    if (ck.r_arena_t > 0) {
        const cp = wm(ck.r_center);
        const r = mm(data.camille.r_arena_r);
        b.ring(cp, r, 0.12, hue, 0.80);
        b.decalX(cp, r, r, m3(hue, moon, 0.35), 0.32, .dial, v.time * 0.7, 1, 0.07, 1, 0, 2);
        for (0..6) |i| {
            const a0 = @as(f32, @floatFromInt(i)) * (pi / 3.0);
            const a1_ang = @as(f32, @floatFromInt((i + 1) % 6)) * (pi / 3.0);
            const v0 = cp.add(Vec2.fromAngle(a0).mul(r));
            const v1 = cp.add(Vec2.fromAngle(a1_ang).mul(r));
            v.line(b, at(v0, 0.1), at(v0, 2.2), 0.036, moon, 0.85);
            v.line(b, at(v0, 1.9), at(v1, 1.9), 0.024, hue, 0.72);
            v.line(b, at(v0, 0.85), at(v1, 0.85), 0.018, moon, 0.48);
        }
        v.motes(at(cp, 0.3), v.rate(14, dt), r * 0.85, hue, 2.4);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32) void {
    const col = if (st == .camille_q or st == .camille_r) m3(hue, moon, 0.5) else hue;
    v.splinter(at_p, dir3(push + 0.9).add(.init(0, 0.5, 0)).norm(), 2.0 * size, 0.16 * size, k3(col, 1.6), 0.20, .cut);
    v.flash(at_p, 0.9 * size, col, 0.15);
    v.flecks(at_p, fwd, 6, col, 7.0);
    if (st == .camille_q) v.sprite(at_p, tx(T, .snip_true, .{ .erode = 0.5 }), 0.6 * size, 1.4 * size, 0.18, k3(col, 1.1), 1, 0);
}

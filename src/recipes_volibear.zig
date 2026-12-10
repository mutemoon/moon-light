//! 霆 (Storm): 双持 3D 雷爪丝带、奔雷电弧、重啮裂爪印记与狂噬回血、落霆垂直天雷柱、天倾震撼熄塔。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_volibear.zig");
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
const hue = style.hue[@intFromEnum(data.HeroKind.volibear)];
const T = vfx.vt.volibear;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});
const Ramp = vfx.Ramp;
/// Lightning: strikes, gutters, restrikes twice weaker, then the charge bleeds off into deep blue.
const flicker: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.45, .s = 0.97 }, .{ .t = 0.05, .k = 0.45, .a = 0.6 }, .{ .t = 0.1, .k = 1.35, .a = 1, .s = 1 }, .{ .t = 0.17, .k = 0.55, .a = 0.7 }, .{ .t = 0.26, .k = 1.15, .a = 1 }, .{ .t = 0.5, .k = 0.75, .h = 0.4, .a = 0.8 }, .{ .t = 1, .k = 0.35, .h = 1, .a = 0, .s = 1.02 } } };
/// A crater that keeps arcing: decays, then two late crackles run through it.
const aftershock: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.4, .a = 0, .s = 0.92 }, .{ .t = 0.05, .k = 1.4, .a = 1, .s = 1 }, .{ .t = 0.25, .k = 0.75, .h = 0.3 }, .{ .t = 0.34, .k = 1.15, .h = 0.15 }, .{ .t = 0.45, .k = 0.65, .h = 0.5 }, .{ .t = 0.6, .k = 0.95, .h = 0.4 }, .{ .t = 0.72, .k = 0.5, .h = 0.8, .a = 0.8 }, .{ .t = 1, .k = 0.3, .h = 1, .a = 0 } } };
const e_r = data.hero(.volibear).abilities[2].radius / game.map.unit_per_m;
/// E 落霆 landing: the bolt, the cage and the crater arrive in that order; a weaker second bolt restrikes the scar.
const strike_sys: vfx.sys.System = .{ .dur = 0.6, .beats = &.{
    .{ .col = .a, .what = .{ .shell = .{ .kind = .pillar, .c = .{}, .r = e_r * 0.42, .h = 7.5, .dur = 0.7, .col = hue, .a = 0.9, .tex = tx(T, .arc_cage, .{ .erode = 0.45, .flow = 1.4 }).masked(tx(T, .arc_web, .{}), .{ .scroll = .{ 0.2, -1.4 } }), .ramp = &flicker, .s0 = 0.85, .spin = 0.7, .wrap = 2, .rim = 1.1 } } },
    .{ .at = 0.02, .off = .{ .up = 1.4 }, .col = .c, .k = 1.1, .what = .{ .flash = .{ .r = 1.6, .dur = 0.22 } } },
    .{ .at = 0.04, .off = .{ .up = 1.8 }, .what = .{ .light = .{ .r = 6.2, .dur = 0.38 } } },
    .{ .at = 0.38, .col = .a, .k = 0.8, .what = .{ .shell = .{ .kind = .pillar, .c = .{}, .r = e_r * 0.25, .h = 6, .dur = 0.35, .col = hue, .a = 0.7, .tex = tx(T, .arc_cage, .{ .erode = 0.5, .flow = 2 }).masked(tx(T, .arc_web, .{}), .{ .scroll = .{ -0.3, -1.8 } }), .ramp = &flicker, .s0 = 0.9, .spin = -0.9, .wrap = 2, .rim = 0.9 } } },
    .{ .at = 0.38, .col = .a, .what = .{ .shock = .{ .r = 2.2, .dur = 0.3 } } },
    .{ .at = 0.4, .off = .{ .up = 1.0 }, .what = .{ .light = .{ .r = 4.5, .dur = 0.25, .k = 1.8 } } },
} };
const gold = style.gold;
const moon = style.moon;

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .volibear_q => v.flash(at(p, 1.0), 0.9, hue, 0.16),
        .volibear_w => v.flecks(at(p, 1.0), dir3(c.dir), 8, hue, 6.5),
        .volibear_e => v.flash(at(p, 1.6), 1.1, hue, 0.20),
        .volibear_r => v.flash(at(p, 1.5), 1.1, m3(hue, moon, 0.35), 0.18),
        else => {},
    }
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = v;
    _ = g;
    _ = c;
}

pub fn area(v: *Vfx, e: anytype) void {
    _ = v;
    _ = e;
}

pub fn kit(v: *Vfx, g: *game.Game, k: anytype) void {
    _ = g;
    const p = wm(k.p);
    const to = wm(k.to);
    const ang = if (p.sub(to).len() > 0.05) p.sub(to).angle() else 0;
    switch (k.tag) {
        .volibear_w => {
            const enraged = k.seg >= 1;
            if (enraged) v.anims.get(k.src).play(&clips.w_bite);
            const w_col = if (enraged) gold else hue;
            const len: f32 = if (enraged) 2.8 else 2.2;
            const thick: f32 = if (enraged) 0.22 else 0.16;
            v.splinter(at(p, 1.0), dir3(ang + 0.45), len, thick, k3(w_col, 1.6), 0.22, .cut);
            v.splinter(at(p, 1.0), dir3(ang - 0.45), len, thick, k3(moon, 1.5), 0.22, .cut);
            v.flecks(at(p, 1.0), dir3(ang), if (enraged) 14 else 8, w_col, 7.5);
            if (enraged) v.stamp(p, 0.75, 0.75, ang, tx(T, .bite_mark, .{}), 1.0, hue, 0.8, 0);
            if (enraged) {
                v.flash(at(p, 1.0), 1.3, gold, 0.20);
                v.motes(at(to, 0.7), 10, 0.45, style.ui.good, 2.2);
                v.bump(p, 0.22);
            }
        },
        .volibear_e => {
            if (k.seg == 0) {
                v.motes(at(p, 0.4), 10, 1.2, hue, 2.8);
                return;
            }
            const rr = mm(data.hero(.volibear).abilities[2].radius);
            v.mark(.{ .p = p, .r = rr * 0.96, .ry = 0, .dur = 1.0, .col = style.ink, .a = 0.50, .kind = .swirl, .add = 0 });
            v.splinter(at(p, 0.0), .init(0, 1, 0), 9.5, 0.34, k3(m3(moon, hue, 0.5), 1.6), 0.22, .cut);
            v.stampR(p, rr, rr, v.rnd() * 6, tx(T, .strike_zone, .{}).masked(tx(T, .arc_web, .{}), .{ .scroll = .{ 0.35, -0.25 }, .scale = 1.4 }), 1.2, hue, vfx.cool(hue), 0.85, 0.06, &flicker);
            v.stamp(p, rr * 1.02, rr * 1.02, 0, tx(T, .strike_ring, .{ .erode = -0.3 }), 0.5, k3(hue, 1.1), 0.9, -0.2);
            v.play(&strike_sys, .{ .p = p, .pal = .{ hue, gold, moon, style.ink } });
            for (0..3) |i| v.emit(.{ .kind = .spark, .n = 1, .p = at(p.add(Vec2.fromAngle(@as(f32, @floatFromInt(i)) * 2.1 + v.rnd()).mul(rr * 0.5)), 4.5), .dir = .init(0, -1, 0), .speed = .{ 30, 30 }, .spread = 0, .drag = 0, .life = .{ 0.16, 0.2 }, .s0 = 0.9, .s1 = 0.7, .col = k3(hue, 1.2), .col2 = vfx.cool(hue), .stretch = 0.15, .tex = tx(T, .bolt_fork, .{ .erode = 0.4 }), .ramp = &flicker });
            v.emit(.{ .kind = .smoke, .n = 6, .p = at(p, 5.0), .jitter = 1.5, .flat = true, .drag = 1, .life = .{ 0.8, 1.2 }, .s0 = 1.2, .s1 = 2.0, .col = k3(style.ink, 1.4), .alpha = 0.45, .add = 0, .spin = 0.5, .tex = tx(T, .cloud, .{ .flow = 0.1 }) });
            v.splinter(at(p, 0.0), Vec3.init(0.06, 1, -0.04).norm(), 9.0, 0.22, k3(hue, 1.8), 0.26, .cut);
            v.shock(p, rr, 0.40, hue);
            for (0..6) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * (pi / 3.0), rr * 0.90, 0.36, 1.2, if (i % 2 == 0) hue else moon);
            v.flecks(at(p, 0.8), .init(0, 1, 0), 18, hue, 9.0);
            v.bump(p, 0.26);
        },
        .volibear_r => {
            const dmg_r = mm(data.hero(.volibear).abilities[3].radius);
            const rr = mm(data.volibear.r_tower_r);
            v.mark(.{ .p = p, .r = dmg_r * 0.95, .ry = 0, .dur = 1.2, .col = style.ink, .a = 0.56, .kind = .swirl, .add = 0 });
            v.shock(p, dmg_r, 0.44, moon);
            v.shock(p, rr, 0.55, hue);
            for (0..6) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * (pi / 3.0) + 0.2, dmg_r * 0.95, 0.45, 1.3, if (i % 2 == 0) hue else moon);
            v.tiles(p, 2.2, 0, pi, 10, style.slate, 0.40, 0.9, 0.03);
            v.stampR(p, dmg_r * 1.05, dmg_r * 1.05, v.rnd() * 6, tx(T, .crash_crack, .{}).masked(tx(T, .arc_web, .{}), .{ .scroll = .{ -0.3, 0.3 }, .scale = 1.6 }), 1.7, hue, vfx.cool(hue), 0.9, 0, &aftershock);
            v.sprite(at(p, 1.3), tx(T, .crash, .{ .erode = 0.5 }), 1.4, 4.0, 0.32, k3(hue, 1.15), 1, 0.15);
            v.shell(.{ .kind = .dome, .c = at(p, 0), .r = dmg_r * 0.95, .h = dmg_r * 0.65, .dur = 0.75, .col = hue, .col2 = vfx.cool(hue), .a = 0.8, .tex = tx(T, .arc_cage, .{ .erode = 0.6, .flow = -1 }), .ramp = &aftershock, .s0 = 0.25, .spin = -0.3, .wrap = 3, .rim = 1.3, .seed = v.rnd() });
            v.emit(.{ .kind = .smoke, .n = 8, .p = at(p, 0.4), .jitter = 0.6, .dir = .init(1, 0, 0), .speed = .{ 3, 6 }, .spread = 1, .up = 0.3, .drag = 3, .life = .{ 0.6, 1.0 }, .s0 = 0.6, .s1 = 1.5, .col = k3(style.clay, 0.8), .alpha = 0.45, .add = 0, .spin = 1, .tex = tx(T, .rush_dust, .{ .flow = 0.1 }) });
            v.flash(at(p, 1.5), 1.2, hue, 0.20);
            v.light(at(p, 2.0), k3(hue, 1.7), rr + 2.5, 0.42);
            v.bump(p, 0.38);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = e;
    _ = face;
    _ = dash;
    const sk_t = &h.kit.volibear;
    const tc = state.color(@intCast(team));
    const o_opt = st.out;

    // Dual 3D Lightning-Claw Ribbons on attacks, abilities & Q feral sprint.
    if (st.clip) |c| {
        const right_on = c == &clips.attack_a or c == &clips.w or c == &clips.w_bite or c == &clips.r;
        const left_on = c == &clips.attack_b or c == &clips.w or c == &clips.w_bite or c == &clips.r;
        const win = if (c.hit == 0) st.clip_t < 0.28 else (@abs(st.clip_t - c.hit) < 0.16);
        const wide = c == &clips.w or c == &clips.w_bite or c == &clips.r;
        if (win) {
            if (right_on and st.nt >= 3) v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 22)], if (wide) 0.40 else 0.28, 0.24, hue, 1.35);
            if (left_on and st.nt_l >= 3) v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 22)], if (wide) 0.40 else 0.28, 0.24, m3(hue, moon, 0.40), 1.35);
        }
    }

    // Q feral sprint: crackling claws & trailing sparks.
    if (sk_t.q_t > 0) {
        if (o_opt) |o| {
            v.line(b, o.grip, o.head, 0.036, hue, 0.90);
            v.line(b, o.off_grip, o.off_head, 0.036, moon, 0.85);
        }
        if (st.nt >= 3) v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 16)], 0.24, 0.20, hue, 1.0);
        if (st.nt_l >= 3) v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 16)], 0.24, 0.20, m3(hue, moon, 0.4), 1.0);
        v.motes(at(p, 0.8), v.rate(14, dt), 0.7, hue, 2.2);
    }

    // W persistent claw mark on enemy.
    if (sk_t.w_mark_t > 0 and g.aliveUnit(sk_t.w_mark_dst) != null) {
        const tp = wm(g.w.get(sk_t.w_mark_dst, .pos).?.p);
        if (v.visible(tp)) {
            const pulse = 0.5 + 0.5 * @sin(v.time * 8.0);
            b.ring(tp, 1.15, 0.11, style.ink, 0.65);
            b.ring(tp, 1.15, 0.09, hue, 0.78 + 0.14 * pulse);
            const fl = state.turnSign();
            const cy = (if (g.w.get(sk_t.w_mark_dst, .hero)) |dh| anim.heroTop(dh.kind) else 1.5) + 0.55;
            const span: f32 = 0.42;
            const s1a = at(tp.add(.{ .x = -span * fl, .y = -span * 0.45 * fl }), cy - span);
            const s1b = at(tp.add(.{ .x = span * fl, .y = span * 0.45 * fl }), cy + span);
            const s2a = at(tp.add(.{ .x = span * fl, .y = -span * 0.45 * fl }), cy - span);
            const s2b = at(tp.add(.{ .x = -span * fl, .y = span * 0.45 * fl }), cy + span);
            v.line(b, s1a, s1b, 0.08, hue, 0.96);
            v.line(b, s1a, s1b, 0.032, moon, 1.0);
            v.line(b, s2a, s2b, 0.08, hue, 0.96);
            v.line(b, s2a, s2b, 0.032, moon, 1.0);
            v.part1(at(tp, cy), 0.38, k3(hue, 1.8));
        }
    }

    // E pending lightning strike.
    if (sk_t.e_t > 0) {
        const ep = wm(sk_t.e_p);
        const rr = mm(data.hero(.volibear).abilities[2].radius);
        const frac = 1.0 - std.math.clamp(sk_t.e_t / data.volibear.e_delay, 0, 1);
        b.ring(ep, rr, 0.10, tc, 0.80);
        b.decalX(ep, rr, rr, moon, 0.45 + 0.45 * frac, .dial, 0, frac, 0.07, 1, frac, 1);
        v.line(b, at(ep, 6.5), at(ep, 0.2), 0.02 + 0.04 * frac, moon, 0.35 + 0.50 * frac);
    }

    // R Storm God aura.
    if (sk_t.r_t > 0) {
        b.ring(p, 1.5, 0.11, hue, 0.75);
        if (o_opt) |o| {
            v.line(b, o.grip, o.head, 0.04, moon, 0.88);
            v.line(b, o.off_grip, o.off_head, 0.04, moon, 0.88);
        }
        v.motes(at(p, 1.2), v.rate(14, dt), 1.1, hue, 2.0);
    }

    // Disabled towers crackle with storm lightning arcs!
    var tq = g.w.query(&.{ .tower, .unit, .pos });
    while (tq.next()) |row| {
        if (row.get(.tower).disabled > 0) {
            const tp = wm(row.get(.pos).p);
            if (v.visible(tp)) {
                b.ring(tp, 1.6, 0.10, hue, 0.75);
                v.line(b, at(tp.add(.{ .x = 0.4, .y = 0 }), 0.2), at(tp.add(.{ .x = -0.3, .y = 0.3 }), 2.2), 0.032, hue, 0.85);
                v.line(b, at(tp.add(.{ .x = -0.3, .y = 0.3 }), 2.2), at(tp.add(.{ .x = 0.2, .y = -0.3 }), 4.1), 0.032, moon, 0.88);
                v.motes(at(tp, 3.2), v.rate(10, dt), 0.9, hue, 2.5);
            }
        }
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32) void {
    const col = if (st == .volibear_r) m3(moon, hue, 0.5) else hue;
    v.splinter(at_p, dir3(push + 0.3).add(.init(0, 0.5, 0)).norm(), 1.9 * size, 0.18 * size, k3(col, 1.7), 0.18, .cut);
    v.sprite(at_p, if (st == .volibear_q) tx(T, .strike, .{ .erode = 0.5 }) else tx(T, .hit, .{ .erode = 0.5 }), 0.5 * size, 1.3 * size, 0.2, k3(hue, 1.15), 1, 0);
    v.flecks(at_p, fwd, 7, hue, 7.5);
}

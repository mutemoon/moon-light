//! 砺 (Grit): 3D 重斧血弧丝带、敌人 1..5 层流血浮标、旋斧双环、拽斧铁钩耙、断坯真伤处刑柱。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_darius.zig");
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
const hue = style.hue[@backingInt(data.HeroKind.darius)];
const T = vfx.vt.darius;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});
const gold = style.gold;
const moon = style.moon;

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .darius_w => v.flash(at(p, 1.0), 0.9, hue, 0.16),
        .darius_r => {
            v.flash(at(p, 1.8), 1.4, hue, 0.24);
            v.motes(at(p, 0.6), 14, 1.0, hue, 3.8);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    const p = wm(c.p);
    switch (c.a.style) {
        .darius_q => {
            const outer = mm(c.a.radius);
            const inner = mm(data.darius.q_inner_r);
            v.mark(.{ .p = p, .r = outer, .ry = outer, .dur = 0.55, .col = style.ink, .a = 0.52, .kind = .arc_band, .rot = c.dir, .param = pi, .seed = inner / outer, .add = 0, .height = 0.05 });
            v.mark(.{ .p = p, .r = outer, .ry = outer, .dur = 0.34, .col = m3(style.vfx_pal.crimson, style.vfx_pal.blood, 0.4), .a = 0.92, .kind = .arc_band, .rot = c.dir, .param = pi, .seed = inner / outer, .add = 1, .height = 0.07 });
            v.shell(.{ .kind = .blade, .c = at(p, 0.85), .r = outer, .h = 0.42, .dir = c.dir, .half = pi * 0.85, .dur = 0.28, .col = k3(style.vfx_pal.crimson, 1.35), .col2 = style.vfx_pal.blood, .a = 0.90, .tex = tx(T, .spin, .{ .erode = 0.45, .flow = -2 }), .ink = true, .rim = 1.2 });
            v.shock(p, outer, 0.36, hue);
            v.arc(p, outer, c.dir, pi * 0.95, 0.28, k3(hue, 1.5), 0.85, 0.85);
            v.arc(p, inner, c.dir, pi * 0.85, 0.14, style.slate, 0.16, 0.20);
            v.stamp(p, outer, outer, c.dir, tx(T, .spin, .{}), 0.45, k3(hue, 1.05), 0.95, 0.4);
            v.stamp(p, inner, inner, c.dir, tx(T, .spin_inner, .{}), 0.35, style.slate, 0.18, 0.20);
            v.emit(.{ .kind = .sliver, .n = 14, .p = at(p, 0.9), .jitter = outer * 0.65, .dir = dir3(c.dir + pi * 0.5), .speed = .{ 4, 8 }, .drag = 6, .life = .{ 0.16, 0.28 }, .s0 = 0.045, .col = k3(hue, 1.6), .stretch = 0.06 });
            v.light(at(p, 1.0), k3(hue, 2.1), outer + 2.0, 0.35);
            v.bump(p, 0.20);
        },
        .darius_r => {
            v.fissure(p, c.dir, 3.6, 0.48, 1.2, hue);
            v.stamp(p.add(Vec2.fromAngle(c.dir).mul(1.6)), 1.9, 0.55, c.dir, tx(T, .execute_slit, .{}), 0.6, hue, 0.9, 0);
        },
        else => {},
    }
}

pub fn area(v: *Vfx, e: anytype) void {
    _ = v;
    _ = e;
}

pub fn kit(v: *Vfx, g: *game.Game, k: anytype) void {
    _ = g;
    const p = wm(k.p);
    const to = wm(k.to);
    switch (k.tag) {
        .darius_q => {
            v.flecks(at(p, 0.9), .init(0, 1, 0), 10, hue, 6.5);
            v.halo(at(p, 1.0), 1.3, k3(hue, 1.2), 0.24);
            v.emit(.{ .kind = .glow, .n = 3, .p = at(p, 0.4), .jitter = 0.4, .flat = true, .up = 1.0, .drag = 2, .life = .{ 0.4, 0.6 }, .s0 = 0.7, .s1 = 1.0, .col = k3(hue, 1.0), .tex = tx(T, .boil, .{ .flow = 0.5, .erode = 0.4 }) });
        },
        .darius_e => {
            const ang = k.to.angle();
            const a2 = &data.hero(.darius).abilities[2];
            const rr = mm(a2.range);
            const half = a2.radius;
            const fwd = k.to.norm();
            v.mark(.{ .p = p, .r = rr, .ry = rr, .dur = 0.48, .col = style.ink, .a = 0.42, .kind = .cone, .rot = ang, .param = half, .add = 0, .height = 0.05 });
            v.mark(.{ .p = p, .r = rr, .ry = rr, .dur = 0.32, .col = hue, .a = 0.78, .kind = .arc_band, .rot = ang, .param = half, .seed = 0.18, .add = 1, .height = 0.07 });
            for ([_]f32{ -0.34, 0, 0.34 }) |da| {
                const rim_p = p.add(Vec2.fromAngle(ang + da).mul(rr * 0.94));
                const pull_in = p.add(fwd.mul(1.0)).sub(rim_p);
                v.splinter(at(rim_p, 0.9), dir3(pull_in.angle()), rr * 0.78, 0.16, k3(hue, 1.5), 0.22, .cut);
            }
            v.arc(p, rr * 0.92, ang, @max(half - 0.06, 0.1), 0.24, style.slate, 0.75, 0.65);
            v.stamp(p.add(fwd.mul(rr * 0.56)), rr * 0.44, 0.60, ang, tx(T, .drag, .{}), 0.9, style.clay, 0.7, 0);
            v.tiles(p, rr * 0.55, ang, half * 0.80, 7, style.clay, 0.36, 0.85, 0.02);
            v.bump(p, 0.18);
        },
        .darius_r => {
            if (k.seg == 1) {
                v.flash(at(p, 1.3), 1.4, gold, 0.20);
                v.motes(at(p, 0.8), 16, 0.8, gold, 3.0);
                return;
            }
            const dir_v = to.sub(p);
            const ang = if (dir_v.len() > 0.05) dir_v.angle() else 0;
            v.splinter(at(to, 0.1), .init(0, 1, 0), 4.2, 0.34, k3(gold, 1.6), 0.28, .cut);
            v.sprite(at(to, 1.6), tx(T, .execute, .{ .erode = 0.5 }), 1.2, 2.8, 0.28, k3(m3(hue, gold, 0.4), 1.15), 1, 0);
            v.stamp(to, 1.55, 1.55, v.rnd() * 6, tx(T, .bleed_full, .{}), 1.4, hue, 0.85, 0);
            v.emit(.{ .kind = .glow, .n = 10, .p = at(to, 1.0), .jitter = 0.4, .up = 3, .speed = .{ 2, 6 }, .grav = 9, .drag = 1, .life = .{ 0.5, 0.9 }, .s0 = 0.2, .col = k3(style.slate, 1.3), .col2 = hue, .alpha = 1, .add = 0, .spin = 6, .tex = tx(T, .chip, .{ .erode = 0.3 }) });
            v.fissure(to.sub(Vec2.fromAngle(ang).mul(1.2)), ang, 2.8, 0.44, 1.3, gold);
            v.stamp(to.add(Vec2.fromAngle(ang).mul(0.5)), 1.6, 0.50, ang, tx(T, .execute_slit, .{}), 0.75, gold, 0.9, 0);
            v.flash(at(to, 1.3), 1.6, m3(hue, moon, 0.35), 0.22);
            v.light(at(to, 1.4), k3(gold, 2.3), 6.5, 0.38);
            v.flecks(at(to, 1.0), .init(0, 1, 0), 18, gold, 9.0);
            v.bump(to, 0.36);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = e;
    _ = dash;
    const gk = &h.kit.darius;
    const tc = state.color(@intCast(team));
    const def = data.hero(h.kind);
    const o_opt = st.out;

    // 3D Greataxe Ribbon on swings & abilities.
    if (st.clip) |c| {
        const swing = c == &clips.attack_a or c == &clips.attack_b or c == &clips.q or c == &clips.w or c == &clips.e or c == &clips.r;
        const win = if (c.hit == 0) st.clip_t < 0.28 else (@abs(st.clip_t - c.hit) < 0.18);
        if (swing and win and st.nt >= 3) {
            const big = c == &clips.q or c == &clips.r;
            const col = if (gk.wrath_t > 0) m3(hue, gold, 0.35) else hue;
            v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 24)], if (big) 0.54 else 0.36, 0.26, col, 1.4);
        }
    }

    // Dynamic Q & E telegraphs.
    if (h.cast.slot == 0) {
        const f = std.math.clamp(1 - h.cast.t / @max(def.abilities[0].windup, 0.01), 0, 1);
        const outer = mm(def.abilities[0].radius);
        const inner = mm(data.darius.q_inner_r);
        const ratio = inner / outer;
        b.decalX(p, outer, outer, style.ink, 0.56 + 0.16 * f, .arc_band, 0, pi, 0.052, 0, f, ratio);
        b.decalX(p, outer, outer, m3(style.vfx_pal.blood, style.vfx_pal.crimson, 0.5), 0.72 + 0.26 * f, .arc_band, 0, pi, 0.066, 1, f, ratio);
        b.ring(p, outer, 0.12, m3(hue, style.vfx_pal.orange_fire, 0.35 * f), 0.85 + 0.15 * f);
        b.ring(p, inner, 0.09, style.ink, 0.80);
        b.ring(p, inner, 0.05, style.slate, 0.65);
        b.ring(p, inner + (outer - inner) * f, 0.09, style.vfx_pal.crimson, 0.70 + 0.25 * f);
    } else if (h.cast.slot == 2) {
        const a2 = &def.abilities[2];
        const f = std.math.clamp(1 - h.cast.t / @max(a2.windup, 0.01), 0, 1);
        b.decalX(p, mm(a2.range), mm(a2.range), tc, 0.22 + 0.24 * f, .cone, face, a2.radius, 0.05, 0, f, 0);
    }

    // W armed axe edge.
    if (gk.w_ready) if (o_opt) |o| {
        v.line(b, o.grip, o.head, 0.04, hue, 0.90);
    };

    // Enemy 1..5 bleed stack markers & 5-stack execution crest.
    for (gk.bleeds) |bl| {
        if (bl.t <= 0 or bl.stacks == 0 or g.aliveUnit(bl.dst) == null) continue;
        const tp = wm(g.w.get(bl.dst, .pos).?.p);
        if (!v.visible(tp)) continue;
        b.ring(tp, 0.95, 0.05, style.vfx_pal.crimson, 0.25 + 0.12 * @as(f32, @floatFromInt(@min(bl.stacks, 4))));
        for (0..@min(bl.stacks, 5)) |i| {
            const a = v.time * 3.0 + @as(f32, @floatFromInt(i)) * (pi * 2.0 / 5.0);
            const mp = tp.add(Vec2.fromAngle(a).mul(0.85));
            v.part1(at(mp, 1.45), 0.22, k3(style.vfx_pal.crimson, 1.4));
        }
        if (bl.stacks >= 5) {
            const crest_col = m3(style.vfx_pal.dark_red, style.vfx_pal.crimson, 0.45);
            const base_y = (if (g.w.get(bl.dst, .hero)) |dh| anim.heroTop(dh.kind) else 1.5) + 0.14;
            for ([2]Vec2{ .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } }) |ax| {
                const bot = at(tp, base_y);
                const sh_l = at(tp.sub(ax.mul(0.38)), base_y + 0.54);
                const sh_r = at(tp.add(ax.mul(0.38)), base_y + 0.54);
                const top_l = at(tp.sub(ax.mul(0.30)), base_y + 0.94);
                const top_r = at(tp.add(ax.mul(0.30)), base_y + 0.94);
                const notch = at(tp, base_y + 0.76);
                v.line(b, bot, sh_l, 0.045, crest_col, 0.92);
                v.line(b, sh_l, top_l, 0.045, crest_col, 0.92);
                v.line(b, top_l, notch, 0.038, style.vfx_pal.crimson, 0.90);
                v.line(b, bot, sh_r, 0.045, crest_col, 0.92);
                v.line(b, sh_r, top_r, 0.045, crest_col, 0.92);
                v.line(b, top_r, notch, 0.038, style.vfx_pal.crimson, 0.90);
                v.line(b, at(tp, base_y + 0.14), at(tp.sub(ax.mul(0.22)), base_y + 0.58), 0.026, gold, 0.90);
                v.line(b, at(tp, base_y + 0.14), at(tp.add(ax.mul(0.22)), base_y + 0.58), 0.026, gold, 0.90);
            }
            v.part1(at(tp, base_y + 0.45), 0.42, k3(style.vfx_pal.crimson, 1.7));
            v.part1(at(tp, base_y + 0.45), 0.24, k3(gold, 1.3));
            const pulse = 0.5 + 0.5 * @sin(v.time * 7.0);
            b.ring(tp, 1.25, 0.12, style.vfx_pal.crimson, 0.80 + 0.12 * pulse);
        }
    }

    // Wrath 5-stack vortex.
    if (gk.wrath_t > 0) {
        const pulse = 0.5 + 0.5 * @sin(v.time * 6.0);
        b.ring(p, 1.25, 0.10, hue, 0.65 + 0.20 * pulse);
        if (o_opt) |o| v.line(b, o.grip, o.head, 0.042, m3(hue, gold, 0.4), 0.90);
        v.motes(at(p, 0.9), v.rate(18, dt), 0.9, hue, 2.2);
        v.emit(.{ .kind = .glow, .n = v.rate(5, dt), .p = at(p, 0.5), .jitter = 0.6, .flat = true, .up = 0.9, .drag = 2, .life = .{ 0.45, 0.7 }, .s0 = 0.5, .s1 = 0.8, .col = k3(hue, 0.95), .col2 = gold, .tex = tx(T, .boil, .{ .flow = 0.5, .erode = 0.4 }) });
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32) void {
    const is_r = st == .darius_r;
    v.splinter(at_p, dir3(push + 0.5).add(.init(0, if (is_r) @as(f32, 0.8) else 0.3, 0)).norm(), (if (is_r) @as(f32, 2.6) else 1.8) * size, 0.26 * size, k3(if (is_r) moon else hue, 1.7), 0.24, .sliver);
    v.flash(at_p, if (is_r) 1.5 * size else 0.9 * size, hue, 0.18);
    v.flecks(at_p, fwd, if (is_r) 12 else 6, hue, 7.5);
    v.stamp(p, 0.6 + 0.5 * size, 0.6 + 0.5 * size, v.rnd() * 6, tx(T, .bleed, .{}), 1.4, hue, 0.75, 0);
    v.emit(.{ .kind = .glow, .n = if (is_r) 5 else 2, .p = at_p, .jitter = 0.15, .dir = fwd, .speed = .{ 2, 5 }, .spread = 0.5, .grav = 7, .drag = 1.5, .life = .{ 0.35, 0.6 }, .s0 = 0.12 * size, .col = k3(style.slate, 1.3), .col2 = hue, .alpha = 1, .add = 0, .spin = 6, .tex = tx(T, .chip, .{ .erode = 0.3 }) });
    v.shards(p, 0.3, if (is_r) 5 else 2, style.clay, 4.0, 0.13);
}

//! 翎 (Plume): 双刃 3D 瓷带、瓷鸣叠层瓷光、掠瓷突进、敛屏瓷盾蓄放、双引钉针与丝线眩晕、裂印标、千片瓷阵。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_plume.zig");
const style = @import("style.zig");
const data = game.data;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const hue = style.hue[@intFromEnum(data.HeroKind.plume)];
const T = vfx.vt.plume;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});
const gold = style.gold;
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}
fn mm(x: f32) f32 {
    return x * toM;
}

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .plume_q => v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.6, .ry = 0.45, .dur = 0.22, .col = hue, .a = 0.72, .kind = .trail, .rot = c.dir, .add = 1 }),
        .plume_w => v.halo(at(p, 1.0), 1.35, k3(m3(hue, moon, 0.4), 1.4), 0.35),
        .plume_e => v.flecks(at(p, 1.0), dir3(c.dir), 6, hue, 6.0),
        .plume_r => {
            v.shock(p, 3.2, 0.38, hue);
            v.dial(p, 2.8, 0.7, moon, 1);
            v.light(at(p, 1.4), k3(hue, 2.2), 6.5, 0.35);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    const p = wm(c.p);
    if (c.a.style == .plume_r) {
        for ([_]f32{ -0.22, 0, 0.22 }) |da| {
            v.splinter(at(p, 1.0), dir3(c.dir + da), 6.5, 0.18, k3(hue, 1.5), 0.24, .cut);
            v.bolt(at(p, 1.0), dir3(c.dir + da), 22, 2.0, 0.55, tx(T, .dart, .{ .flow = 2, .erode = 0.4 }), 0.3, k3(hue, 1.2));
        }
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
    const d = to.sub(p);
    switch (k.tag) {
        .plume_w => {
            v.anims.get(k.src).play(&clips.w_rel);
            const charge = @as(f32, @floatFromInt(k.seg)) / 100.0;
            const len = @max(d.len(), 2.4);
            const ang = if (d.len() > 0.05) d.angle() else 0;
            v.mark(.{ .p = p.add(Vec2.fromAngle(ang).mul(len * 0.5)), .r = len * 0.5, .ry = 1.25, .dur = 0.65, .col = style.ink, .a = 0.45, .kind = .strip, .rot = ang, .add = 0 });
            v.splinter(at(p, 1.0), dir3(ang), len, 0.20 + 0.16 * charge, k3(hue, 1.5), 0.24, .cut);
            v.splinter(at(p, 1.05), dir3(ang), len * 0.92, 0.10 + 0.08 * charge, k3(moon, 1.4), 0.20, .cut);
            v.arc(p, 2.4 + 1.2 * charge, ang, 1.1, 0.26, hue, 1.1 + 0.4 * charge, 0.85);
            v.sweep(p.add(Vec2.fromAngle(ang).mul(0.6)), 2.4 + 1.2 * charge, ang, tx(T, .screen_sweep, .{}), 0.4, k3(hue, 1.05), 1.0);
            v.stamp(p, 1.6, 1.6, ang, tx(T, .screen, .{}), 0.6, m3(hue, moon, 0.3), 0.75, -0.2);
            v.emit(.{ .kind = .glow, .n = 6 + @as(usize, @intFromFloat(charge * 6)), .p = at(p.add(Vec2.fromAngle(ang).mul(1.4)), 1.0), .jitter = 0.4, .dir = dir3(ang), .speed = .{ 3, 7 }, .spread = 0.35, .up = 0.6, .grav = 1.5, .drag = 2.5, .life = .{ 0.5, 0.9 }, .s0 = 0.2, .col = k3(hue, 1.1), .col2 = moon, .spin = 4, .tex = tx(T, .feather, .{ .erode = 0.4 }) });
            v.shards(p.add(Vec2.fromAngle(ang).mul(1.2)), 0.4, 6 + @as(usize, @intFromFloat(charge * 6)), style.porcelain, 5.5, 0.16);
            v.flash(at(p.add(Vec2.fromAngle(ang).mul(1.0)), 1.0), 1.1 + 0.4 * charge, m3(moon, hue, 0.55), 0.18);
            v.bump(p, 0.14 + 0.12 * charge);
        },
        .plume_e => {
            if (k.seg == 0) {
                v.shock(p, 1.1, 0.24, hue);
                v.stamp(p, 1.1, 1.1, v.rnd() * 6, tx(T, .mark, .{}), 1.0, hue, 0.85, 0.05);
                v.stamp(p, 1.3, 1.3, v.rnd() * 6, tx(T, .mark_crack, .{}), 1.2, m3(hue, moon, 0.3), 0.7, 0);
                v.flash(at(p, 0.9), 0.9, m3(moon, hue, 0.55), 0.18);
                v.emit(.{ .kind = .star, .n = 6, .p = at(p, 1.0), .jitter = 0.25, .up = 1.1, .drag = 2.5, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = k3(hue, 1.5), .col2 = moon });
            } else if (d.len() > 0.05) {
                v.anims.get(k.src).play(&clips.e2);
                const ang = d.angle();
                v.splinter(at(p, 1.0), dir3(ang), d.len(), 0.20, k3(hue, 1.6), 0.28, .cut);
                v.splinter(at(p, 1.0), dir3(ang), d.len(), 0.09, k3(moon, 1.6), 0.24, .cut);
                v.mark(.{ .p = p.lerp(to, 0.5), .r = d.len() * 0.5, .ry = 0.45, .dur = 0.35, .col = hue, .a = 0.72, .kind = .trail, .rot = ang, .add = 1 });
                v.flash(at(p.lerp(to, 0.5), 1.0), 1.3, m3(moon, hue, 0.55), 0.20);
                v.stamp(p.lerp(to, 0.5), d.len() * 0.5, 0.4, ang, tx(T, .link, .{}), 0.45, k3(hue, 1.05), 1.0, 0);
                v.sprite(at(p.lerp(to, 0.5), 1.0), tx(T, .link_glow, .{ .erode = 0.5 }), 0.6, 1.8, 0.24, k3(hue, 1.15), 1, 0.3);
                v.emit(.{ .kind = .star, .n = 6, .p = at(p, 1.0), .jitter = 0.25, .up = 1.2, .drag = 2, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = k3(hue, 1.6), .col2 = moon });
                v.emit(.{ .kind = .star, .n = 6, .p = at(to, 1.0), .jitter = 0.25, .up = 1.2, .drag = 2, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = k3(hue, 1.6), .col2 = moon });
                v.bump(p.lerp(to, 0.5), 0.22);
            }
        },
        .plume_cage => {
            const cr = data.plume.cage_r * toM;
            v.mark(.{ .p = p, .r = cr * 0.95, .ry = 0, .dur = 1.0, .col = style.ink, .a = 0.42, .kind = .swirl, .add = 0 });
            v.shock(p, cr, 0.50, hue);
            v.dial(p, cr, 0.9, hue, 1);
            v.stamp(p, cr, cr, v.rnd() * 6, tx(T, .field, .{}), 1.2, hue, 0.8, 0.08);
            v.stamp(p, cr * 0.85, cr * 0.85, 0, tx(T, .field_ring, .{ .erode = -0.3 }), 0.6, k3(m3(hue, moon, 0.3), 1.05), 0.85, -0.3);
            v.teeth(p, cr, 10, style.porcelain, 0.22, 0.95, 0.15);
            v.light(at(p, 1.4), k3(hue, 2.2), cr + 2.0, 0.40);
            v.bump(p, 0.25);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = e;
    _ = face;
    const pk = &h.kit.plume;
    const tc = state.color(@intCast(team));
    const def = data.hero(h.kind);
    const o_opt = st.out;

    // Dual 3D weapon ribbons (right + left feather daggers).
    if (st.clip) |c| {
        const right_on = c == &clips.attack_a or c == &clips.q or c == &clips.w_rel or c == &clips.e or c == &clips.e2 or c == &clips.r;
        const left_on = c == &clips.attack_b or c == &clips.q or c == &clips.w_rel or c == &clips.e or c == &clips.e2 or c == &clips.r;
        const win = if (c.hit == 0) st.clip_t < 0.28 else (@abs(st.clip_t - c.hit) < 0.16);
        const wide = c == &clips.r or c == &clips.w_rel;
        if (win) {
            if (right_on and st.nt >= 3) v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 22)], if (wide) 0.38 else 0.26, 0.24, hue, 1.25);
            if (left_on and st.nt_l >= 3) v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 22)], if (wide) 0.38 else 0.26, 0.24, m3(hue, moon, 0.45), 1.25);
        }
    }
    if (dash != null) {
        if (st.nt >= 3) v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 18)], 0.26, 0.20, hue, 1.1);
        if (st.nt_l >= 3) v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 18)], 0.26, 0.20, m3(hue, moon, 0.45), 1.1);
    }

    // Passive 瓷鸣 (1..4 stacks): glowing twin dagger edges + full-stack gold petal shimmer.
    if (pk.stacks > 0) {
        const sc = if (pk.stacks >= 4) m3(hue, gold, 0.35) else hue;
        const sf = @as(f32, @floatFromInt(pk.stacks)) / 4.0;
        if (o_opt) |o| {
            v.line(b, o.grip, o.head, 0.028 + 0.012 * sf, sc, 0.55 + 0.35 * sf);
            v.line(b, o.off_grip, o.off_head, 0.028 + 0.012 * sf, sc, 0.55 + 0.35 * sf);
        }
        if (pk.stacks >= 4) {
            v.emit(.{ .kind = .star, .n = v.rate(10, dt), .p = at(p, 1.2), .jitter = 0.55, .up = 0.9, .drag = 1.5, .life = .{ 0.3, 0.6 }, .s0 = 0.09, .col = k3(hue, 1.4), .col2 = gold });
        }
    }

    // W 敛屏 charge: team-colored forward sweep strip + rotating porcelain shield.
    if (pk.w_t > 0) {
        const f = std.math.clamp(1 - pk.w_t / data.plume.w_max_hold, 0, 1);
        const wr = mm(def.abilities[1].range);
        const wd = Vec2.fromAngle(pk.w_dir);
        b.decalX(p.add(wd.mul(wr * 0.5)), wr * 0.5, 1.2, tc, 0.20 + 0.26 * f, .strip, pk.w_dir, 0, 0.05, 0, f, 0);
        b.ring(p, 1.45, 0.10, moon, 0.80);
        b.decalX(p, 1.45, 1.45, hue, 0.45, .dial, v.time * 2.5, 1, 0.07, 1, 0, 1);
    }

    // E1 ground porcelain pin.
    if (pk.e1_t > 0) {
        const ep = wm(pk.e1_p);
        b.ring(ep, 0.65, 0.08, hue, 0.85);
        v.line(b, at(ep, 0.1), at(ep, 1.5), 0.04, moon, 0.88);
        v.part1(at(ep, 1.5), 0.24, k3(hue, 1.4));
    }

    // Enemy 裂印 marks.
    for (pk.mark_dst, pk.mark_t) |md, mt| {
        if (mt <= 0 or g.aliveUnit(md) == null) continue;
        const tp = wm(g.w.get(md, .pos).?.p);
        if (!v.visible(tp)) continue;
        b.ring(tp, 0.95, 0.08, hue, 0.85);
        v.part1(at(tp, 1.85), 0.24, k3(hue, 1.5));
    }

    // R 千片阵 porcelain cage.
    if (pk.cage_t > 0) {
        const cp = wm(pk.cage_p);
        const cr = data.plume.cage_r * toM;
        b.ring(cp, cr, 0.12, hue, 0.72);
        b.decalX(cp, cr, cr, moon, 0.32, .dial, -v.time * 0.6, 1, 0.07, 1, 0, 2);
        for (0..8) |i| {
            const a = v.time * 0.8 + @as(f32, @floatFromInt(i)) * (pi * 0.25);
            const vp = cp.add(Vec2.fromAngle(a).mul(cr));
            v.line(b, at(vp, 0.2), at(vp, 1.65), 0.025, moon, 0.70);
        }
        v.motes(at(cp, 0.2), v.rate(10, dt), cr * 0.8, hue, 2.2);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32) void {
    v.splinter(at_p, dir3(push + 0.4).add(.init(0, 0.4, 0)).norm(), 1.8 * size, 0.16 * size, k3(hue, 1.5), 0.18, .cut);
    v.sprite(at_p, tx(T, .chime, .{ .erode = 0.5 }), (if (st == .plume_r) @as(f32, 1.3) else 0.95) * size, 0.4 * size, 0.2, k3(hue, 1.2), 1, 0.5);
    v.emit(.{ .kind = .glow, .n = 2, .p = at_p, .jitter = 0.15, .up = 0.8, .grav = 1.5, .drag = 2.5, .life = .{ 0.4, 0.7 }, .s0 = 0.16 * size, .col = k3(hue, 1.1), .spin = 4, .tex = tx(T, .quill, .{ .erode = 0.35 }) });
    v.emit(.{ .kind = .star, .n = 4, .p = at_p, .jitter = 0.25, .up = 1.0, .drag = 2.5, .life = .{ 0.20, 0.42 }, .s0 = 0.14 * size, .col = k3(hue, 1.5), .col2 = moon });
    _ = fwd;
}

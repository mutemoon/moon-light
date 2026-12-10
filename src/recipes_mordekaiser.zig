//! 玄 (Soot): 3D 重杵黑靛丝带、孤立金靛碎裂砸击、凝壳护盾/回血、烟爪三道抓拽、封窑 3D 八柱绝界。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_mordekaiser.zig");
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
const hue = style.hue[@intFromEnum(data.HeroKind.mordekaiser)];
const T = vfx.vt.mordekaiser;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});
const gold = style.gold;
const moon = style.moon;

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .mordekaiser_w => v.halo(at(p, 1.0), 1.3, k3(hue, 1.5), 0.25),
        .mordekaiser_r => v.dial(p, 3.2, 0.6, hue, 1),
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
    switch (k.tag) {
        .mordekaiser_q => {
            const len = mm(data.hero(.mordekaiser).abilities[0].range);
            const ang = k.to.angle();
            const dir = k.to.norm();
            const iso = k.seg >= 1;
            const tip = p.add(dir.mul(len));
            v.mark(.{ .p = p.add(dir.mul(len * 0.5)), .r = len * 0.5, .ry = mm(data.hero(.mordekaiser).abilities[0].radius) * 0.5, .dur = 0.85, .col = style.ink, .a = 0.50, .kind = .strip, .rot = ang, .add = 0 });
            v.fissure(p, ang, len, 0.50, 1.2, hue);
            if (iso) {
                v.fissure(p, ang, len * 1.05, 0.28, 1.2, gold);
                v.splinter(at(p, 0.8), dir3(ang), len, 0.16, k3(gold, 1.7), 0.26, .cut);
            }
            v.splinter(at(p, 0.8), dir3(ang), len, 0.30, k3(hue, 1.6), 0.25, .cut);
            v.tiles(p.add(dir.mul(len * 0.45)), 1.6, ang, 0.35, 7, style.slate, 0.36, 0.85, 0.02);
            v.stamp(tip, if (iso) 2.4 else 1.8, if (iso) 2.4 else 1.8, ang, tx(T, .pestle, .{ .erode = 0.4 }), 0.4, k3(if (iso) gold else hue, 1.05), 1.0, 0);
            v.stamp(p.add(dir.mul(len * 0.55)), len * 0.55, len * 0.55, ang, tx(T, .pestle_crack, .{}), 1.2, hue, 0.8, 0);
            v.emit(.{ .kind = .smoke, .n = 5, .p = at(tip, 0.4), .jitter = 0.5, .up = 0.6, .speed = .{ 1, 2.5 }, .drag = 2.5, .life = .{ 0.6, 1.0 }, .s0 = 0.5, .s1 = 1.3, .col = k3(style.ink, 1.2), .alpha = 0.5, .add = 0, .spin = 1, .tex = tx(T, .smoke, .{ .flow = 0.15 }) });
            v.shock(tip, if (iso) 2.2 else 1.5, 0.32, if (iso) gold else hue);
            v.shards(tip, 0.4, if (iso) 8 else 4, hue, 5.2, 0.18);
            v.flash(at(p.add(dir.mul(len * 0.5)), 0.9), 1.5, if (iso) gold else hue, 0.22);
            v.light(at(p.add(dir.mul(len * 0.5)), 1.2), k3(hue, 2.2), 6.5, 0.35);
            v.bump(p, if (iso) 0.32 else 0.22);
        },
        .mordekaiser_w => {
            if (k.seg == 0) {
                v.shock(p, 1.8, 0.30, hue);
                v.halo(at(p, 1.0), 1.35, k3(hue, 1.5), 0.28);
                v.stamp(p, 1.6, 1.6, v.rnd() * 6, tx(T, .shell, .{ .erode = -0.4 }), 0.8, m3(hue, moon, 0.25), 0.8, 0);
            } else {
                v.ripple(p, 2.2, 0.36, style.ui.good, -1);
                v.motes(at(p, 0.3), 16, 1.1, style.ui.good, 3.0);
                v.emit(.{ .kind = .glow, .n = 8, .p = at(p, 1.0), .jitter = 0.5, .up = 2, .speed = .{ 2, 5 }, .grav = 8, .drag = 1.2, .life = .{ 0.5, 0.8 }, .s0 = 0.2, .col = k3(m3(hue, moon, 0.3), 1.1), .alpha = 1, .add = 0, .spin = 6, .tex = tx(T, .shell_crack, .{ .erode = 0.3 }) });
                v.flash(at(p, 1.0), 1.1, style.ui.good, 0.18);
            }
        },
        .mordekaiser_e => {
            const rr = mm(data.hero(.mordekaiser).abilities[2].range);
            const ang = k.to.angle();
            const dir = k.to.norm();
            const tip = p.add(dir.mul(rr));
            v.mark(.{ .p = p.add(dir.mul(rr * 0.5)), .r = rr * 0.5, .ry = 0.85, .dur = 0.65, .col = style.ink, .a = 0.45, .kind = .strip, .rot = ang, .add = 0 });
            for ([_]f32{ -0.22, 0, 0.22 }) |off| {
                const lat = Vec2.init(-dir.y, dir.x).mul(off * 2.4);
                v.splinter(at(tip.add(lat), 0.95), dir3(ang + pi), rr * 0.95, 0.14, k3(hue, 1.6), 0.24, .cut);
            }
            v.tiles(p.add(dir.mul(rr * 0.5)), 1.2, ang, 0.4, 6, style.clay, 0.34, 0.8, 0.02);
            v.stamp(p.add(dir.mul(rr * 0.5)), rr * 0.5, 1.1, ang, tx(T, .claw_tendril, .{}), 0.6, hue, 0.8, 0);
            v.sprite(at(tip, 1.0), tx(T, .claw, .{ .erode = 0.5 }), 0.7, 1.7, 0.22, k3(hue, 1.15), 1, 0);
            v.mist(tip, 0.5, 8, 3.0);
            v.flash(at(tip, 1.0), 1.2, m3(hue, moon, 0.35), 0.20);
        },
        .mordekaiser_aura => {
            v.mark(.{ .p = p, .r = mm(data.mordekaiser.aura_r) * 0.95, .ry = 0, .dur = 0.7, .col = style.ink, .a = 0.42, .kind = .swirl, .add = 0 });
            v.shock(p, mm(data.mordekaiser.aura_r), 0.42, hue);
            v.stamp(p, mm(data.mordekaiser.aura_r), mm(data.mordekaiser.aura_r), 0, tx(T, .smoke_aura, .{}), 0.8, hue, 0.7, 0.3);
            v.halo(at(p, 0.9), 1.4, k3(hue, 1.5), 0.25);
        },
        .mordekaiser_realm => {
            const rr = mm(data.mordekaiser.r_r);
            v.mark(.{ .p = p, .r = rr * 0.96, .ry = 0, .dur = 1.2, .col = style.ink, .a = 0.50, .kind = .swirl, .add = 0 });
            v.shock(p, rr, 0.55, hue);
            v.dial(p, rr, 1.0, hue, 1);
            v.stamp(p, rr, rr, 0, tx(T, .kiln, .{}), 1.5, k3(hue, 0.8), 0.5, 0.05);
            for (0..12) |i| {
                const a = @as(f32, @floatFromInt(i)) * (pi / 6.0);
                v.emit(.{ .kind = .smoke, .n = 1, .p = at(p.add(Vec2.fromAngle(a).mul(rr * 0.92)), 0.6), .jitter = 0.3, .up = 1.0, .drag = 1.5, .life = .{ 0.8, 1.3 }, .s0 = 0.6, .s1 = 1.4, .col = k3(style.ink, 1.2), .alpha = 0.5, .add = 0, .spin = 1, .tex = tx(T, .smoke, .{ .flow = 0.15 }) });
            }
            v.flash(at(p, 1.5), 1.8, hue, 0.26);
            v.light(at(p, 1.8), k3(hue, 2.4), rr + 3.0, 0.50);
            v.bump(p, 0.32);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = g;
    _ = e;
    _ = dash;
    const sk_h = &h.kit.mordekaiser;
    const tc = state.color(@intCast(team));
    const def = data.hero(h.kind);
    const o_opt = st.out;

    // 3D Iron Mace Ribbon on swings & Q slam.
    if (st.clip) |c| {
        const swing = c == &clips.attack_a or c == &clips.attack_b or c == &clips.q;
        const t = st.clip_t - c.hit;
        if (swing and t > -0.12 and t < 0.18 and st.nt >= 3) {
            const big = c == &clips.q;
            const env = std.math.clamp((0.18 - t) * 9, 0, 1) * std.math.clamp((t + 0.12) * 14, 0, 1);
            v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 24)], if (big) 0.54 else 0.36, 0.26, m3(hue, moon, 0.25), env * (if (big) @as(f32, 1.5) else 1.15));
        }
    }

    // Dynamic team-colored Q & E telegraphs.
    if (h.cast.slot == 0 or h.cast.slot == 2) {
        const a = &def.abilities[h.cast.slot];
        const f = std.math.clamp(1 - h.cast.t / @max(a.windup, 0.01), 0, 1);
        const len = mm(a.range);
        const dir = Vec2.fromAngle(face);
        b.decalX(p.add(dir.mul(len * 0.5)), len * 0.5, mm(a.radius) * 0.5, tc, 0.22 + 0.24 * f, .strip, face, 0, 0.05, 0, f, 0);
        if (h.cast.slot == 0) if (o_opt) |o| v.part1(o.head, 0.4 + 0.5 * f, k3(hue, 1.0 * f));
    }

    // Passive stacks (1..2) orbiting smoke motes.
    if (sk_h.stacks > 0) {
        for (0..@min(sk_h.stacks, 2)) |i| {
            const a = v.time * 2.8 + @as(f32, @floatFromInt(i)) * pi;
            const sp = p.add(Vec2.fromAngle(a).mul(0.85));
            v.part1(at(sp, 1.25), 0.18, k3(hue, 1.25));
        }
    }

    // Darkness Rise aura.
    if (sk_h.aura_t > 0) {
        const ar = mm(data.mordekaiser.aura_r);
        b.ring(p, ar, 0.11, hue, 0.58);
        b.decalX(p, ar, ar, style.ink, 0.40, .swirl, v.time * 1.4, 0, 0.07, 1, 0, 1);
        if (o_opt) |o| v.line(b, o.grip, o.head, 0.04, hue, 0.85);
        v.motes(at(p, 0.5), v.rate(14, dt), ar * 0.8, hue, 1.8);
    }

    // W kiln shell active.
    if (sk_h.w_shield_t > 0) {
        b.ring(p, 1.35, 0.10, hue, 0.72);
    }

    // R 3D Obsidian Kiln Realm (8 vertical obsidian energy pillars + connecting indigo wires).
    if (sk_h.realm_t > 0) {
        const cp = wm(sk_h.realm_center);
        const rr = mm(data.mordekaiser.r_r);
        b.ring(cp, rr, 0.16, hue, 0.78);
        b.decalX(cp, rr, rr, style.ink, 0.38, .dial, -v.time * 0.35, 1, 0.07, 1, 0, 2);
        for (0..8) |i| {
            const a0 = @as(f32, @floatFromInt(i)) * (pi * 0.25);
            const a1_ang = @as(f32, @floatFromInt((i + 1) % 8)) * (pi * 0.25);
            const v0 = cp.add(Vec2.fromAngle(a0).mul(rr));
            const v1 = cp.add(Vec2.fromAngle(a1_ang).mul(rr));
            v.line(b, at(v0, 0.1), at(v0, 2.6), 0.042, hue, 0.82);
            v.line(b, at(v0, 2.2), at(v1, 2.2), 0.024, style.slate, 0.65);
        }
        v.motes(at(cp, 0.4), v.rate(20, dt), rr * 0.9, hue, 2.8);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, size: f32) void {
    const big: f32 = if (st == .mordekaiser_q) 1.35 else 1.0;
    v.sprite(at_p, tx(T, .ghost, .{ .erode = 0.5 }), 0.5 * size * big, 1.2 * size * big, 0.22, k3(hue, 1.1), 1, 0.2);
    v.flash(at_p, 0.95 * size * big, hue, 0.18);
    v.emit(.{ .kind = .smoke, .n = 3, .p = at_p, .dir = fwd, .speed = .{ 1, 2.5 }, .spread = 0.5, .up = 0.5, .drag = 3, .life = .{ 0.3, 0.55 }, .s0 = 0.25 * size, .s1 = 0.7 * size, .col = k3(hue, 0.8), .alpha = 0.35, .add = 0, .spin = 1, .tex = tx(T, .smoke, .{ .flow = 0.15 }) });
}

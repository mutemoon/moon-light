//! 炽 (Pyre): 裂斩三段重波与甜区裂隙、缚链 3D 炎锁与拉回、掠步红影、焚躯炎域。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const clips = @import("clips_pyre.zig");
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
const hue = style.hue[@intFromEnum(data.HeroKind.pyre)];
const T = vfx.vt.pyre;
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
    const p = wm(c.p);
    switch (c.a.style) {
        .pyre_q => {
            const h = g.w.get(c.src, .hero) orelse return;
            const q_clip: *const rig.Clip = switch (h.kit.pyre.q_stage) {
                0 => &clips.q,
                1 => &clips.q2,
                else => &clips.q3,
            };
            v.anims.get(c.src).play(q_clip);
            const dir = Vec2.fromAngle(c.dir);
            v.emit(.{ .kind = .spark, .n = 10, .p = at(p.add(dir.mul(0.8)), 1.4), .jitter = 0.3, .up = 1.4, .speed = .{ 1, 3 }, .life = .{ 0.25, 0.4 }, .s0 = 0.04, .col = k3(hue, 1.8), .col2 = gold });
        },
        .pyre_w => {
            v.anims.get(c.src).play(&clips.w);
            v.halo(at(p, 1.0), 0.75, k3(hue, 1.3), 0.22);
            v.emit(.{ .kind = .spark, .n = 6, .p = at(p, 1.0), .jitter = 0.25, .dir = dir3(c.dir), .speed = .{ 1, 3 }, .life = .{ 0.18, 0.3 }, .s0 = 0.04, .col = k3(gold, 1.6) });
        },
        else => v.anims.get(c.src).play(clips.casts[c.slot]),
    }
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    const p = wm(c.p);
    switch (c.a.style) {
        .pyre_e => {
            if (g.w.get(c.src, .hero)) |h| if (h.cast.slot >= 4) v.anims.get(c.src).play(&clips.e);
            v.splinter(at(p, 0.9), dir3(c.dir), 2.8, 0.22, k3(hue, 1.7), 0.22, .cut);
            v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.4, .ry = 0.55, .dur = 0.26, .col = hue, .a = 0.70, .kind = .trail, .rot = c.dir, .add = 1 });
            v.mist(p, 0.3, 6, 2.4);
            v.stamp(p.add(Vec2.fromAngle(c.dir).mul(1.4)), 1.6, 0.6, c.dir, tx(T, .dash, .{}), 0.4, hue, 0.9, 0);
            v.emit(.{ .kind = .spark, .n = 14, .p = at(p, 0.7), .jitter = 0.35, .dir = dir3(c.dir + pi), .speed = .{ 2, 6 }, .spread = 0.4, .grav = 5, .life = .{ 0.2, 0.45 }, .s0 = 0.045, .col = k3(hue, 2.0), .col2 = gold });
        },
        .pyre_r => {
            v.anims.get(c.src).play(&clips.r);
            v.mark(.{ .p = p, .r = 3.2, .ry = 0, .dur = 1.6, .col = style.ink, .a = 0.55, .kind = .swirl, .add = 0 });
            v.shock(p, 5.8, 0.42, hue);
            v.stamp(p, 4.0, 4.0, v.rnd() * 6, tx(T, .pyre_sigil, .{}), 1.5, hue, 0.85, 0.1);
            v.stamp(p, 3.0, 3.0, 0, tx(T, .pyre_ring, .{ .erode = -0.3 }), 0.6, k3(m3(hue, gold, 0.3), 1.1), 0.9, -0.25);
            for (0..10) |i| {
                const a = @as(f32, @floatFromInt(i)) * 0.628 + v.rnd() * 0.3;
                v.emit(.{ .kind = .glow, .n = 1, .p = at(p.add(Vec2.fromAngle(a).mul(2.2 + v.rnd() * 1.2)), 0.6), .up = 1.2, .drag = 2, .life = .{ 0.55, 0.85 }, .s0 = 0.9, .s1 = 1.4, .col = k3(hue, 1.1), .col2 = gold, .tex = tx(T, .flame_lean, .{ .flow = 0.6, .erode = 0.4 }) });
            }
            v.emit(.{ .kind = .glow, .n = 16, .p = at(p, 0.6), .jitter = 1.6, .up = 3, .speed = .{ 1, 3 }, .grav = 1.5, .drag = 1.4, .life = .{ 0.5, 1.0 }, .s0 = 0.2, .col = k3(hue, 1.4), .col2 = gold, .spin = 3, .tex = tx(T, .ember, .{ .erode = 0.4 }) });
            v.mark(.{ .p = p, .r = 4.2, .ry = 0, .dur = 0.38, .delay = 0.06, .col = gold, .a = 0.45, .kind = .shock });
            for (0..8) |i| {
                const a = @as(f32, @floatFromInt(i)) * pi * 0.25 + 0.15;
                v.fissure(p, a, 2.5 + 0.4 * @as(f32, @floatFromInt(i % 3)), 0.45, 2.2, if (i % 2 == 0) hue else gold);
            }
            v.mist(p, 0.8, 12, 4.5);
            v.motes(at(p, 0.3), 20, 2.2, hue, 4.2);
            v.flecks(at(p, 0.9), .init(0, 1, 0), 18, gold, 8.5);
            v.flash(at(p, 1.3), 1.6, m3(hue, gold, 0.3), 0.24);
            v.light(at(p, 1.8), k3(hue, 2.2), 7.0, 0.45);
            v.bump(p, 0.45);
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
        .pyre_q => {
            const ang = k.to.angle();
            const dir = k.to.norm();
            const seg: f32 = @floatFromInt(@min(k.seg, 2));
            const sweet_p = switch (k.seg) {
                0 => p.add(dir.mul(5.25)),
                1 => p.add(dir.mul(4.20)),
                else => p.add(dir.mul(2.0)),
            };
            if (k.seg == 0) {
                v.mark(.{ .p = p.add(dir.mul(3.12)), .r = 3.12, .ry = 0.85, .dur = 0.85, .col = style.ink, .a = 0.48, .kind = .strip, .rot = ang, .add = 0 });
                v.splinter(at(p, 0.9), dir3(ang), 6.2, 0.28, k3(hue, 1.5), 0.24, .cut);
                for (0..3) |i| {
                    const df = (@as(f32, @floatFromInt(i)) - 1) * 0.10;
                    v.fissure(p.add(dir.mul(0.8)), ang + df, 5.4, 0.40, 1.2, if (i == 1) gold else hue);
                }
                v.tiles(p.add(dir.mul(2.8)), 1.4, ang, 0.35, 6, style.clay, 0.34, 0.8, 0.03);
                v.shock(sweet_p, 1.35, 0.28, gold);
                v.shards(sweet_p, 0.4, 8, style.clay, 5.5, 0.20);
                v.shards(sweet_p, 0.4, 5, hue, 6.0, 0.18);
            } else if (k.seg == 1) {
                v.mark(.{ .p = p, .r = 5.0, .ry = 5.0, .dur = 0.85, .col = style.ink, .a = 0.45, .kind = .cone, .rot = ang, .param = 0.52, .add = 0 });
                v.arc(p, 4.8, ang, 0.56, 0.28, hue, 1.35, 0.85);
                v.arc(p, 4.2, ang, 0.52, 0.22, gold, 1.15, 0.70);
                for (0..4) |i| {
                    const df = (@as(f32, @floatFromInt(i)) - 1.5) * 0.30;
                    v.fissure(p.add(dir.mul(0.9)), ang + df, 4.0, 0.42, 1.3, if (i % 2 == 0) hue else gold);
                }
                v.tiles(p, 3.6, ang, 0.52, 8, style.clay, 0.38, 0.85, 0.03);
                v.shards(sweet_p, 0.5, 9, style.clay, 5.8, 0.22);
                v.shards(sweet_p, 0.5, 6, hue, 6.2, 0.20);
            } else {
                v.mark(.{ .p = sweet_p, .r = 2.9, .ry = 0, .dur = 1.2, .col = style.ink, .a = 0.55, .kind = .swirl, .add = 0 });
                v.shock(sweet_p, 3.0, 0.36, hue);
                v.shock(sweet_p, 1.45, 0.30, gold);
                for (0..7) |i| {
                    const a = @as(f32, @floatFromInt(i)) * (pi * 2.0 / 7.0) + ang;
                    v.fissure(sweet_p, a, 2.7, 0.45, 1.6, if (i % 2 == 0) hue else gold);
                }
                v.tiles(sweet_p, 1.6, 0, pi, 8, style.slate, 0.42, 0.9, 0.02);
                v.tiles(sweet_p, 2.5, 0, pi, 10, style.clay, 0.40, 0.95, 0.05);
                v.shards(sweet_p, 0.6, 14, style.clay, 6.8, 0.26);
                v.shards(sweet_p, 0.6, 8, hue, 7.2, 0.22);
                v.mist(sweet_p, 0.6, 10, 4.0);
            }
            switch (k.seg) {
                0 => v.stamp(p.add(dir.mul(3.2)), 3.1, 0.75, ang, tx(T, .dash, .{}), 0.45, k3(hue, 1.05), 0.95, 0),
                1 => v.sweep(p.add(dir.mul(1.2)), 4.0, ang, tx(T, .cleave, .{}), 0.45, k3(hue, 1.05), 1.0),
                else => v.stamp(sweet_p, 2.9, 2.9, ang, tx(T, .cleave_sweet, .{ .erode = -0.3 }), 0.5, k3(m3(hue, gold, 0.4), 1.1), 0.9, 0.2),
            }
            v.stamp(sweet_p, 1.6 + 0.5 * seg, 1.6 + 0.5 * seg, v.rnd() * 6, tx(T, .scorch, .{}), 1.3, hue, 0.8, 0);
            v.sprite(at(sweet_p, 0.9), tx(T, .strike, .{ .erode = 0.5 }), 0.8, 1.8 + 0.3 * seg, 0.18, k3(hue, 1.2), 1, 0);
            v.emit(.{ .kind = .glow, .n = 6 + 3 * @as(usize, k.seg), .p = at(sweet_p, 0.6), .jitter = 0.5, .up = 2.5, .speed = .{ 1, 3 }, .grav = 1.5, .drag = 1.4, .life = .{ 0.5, 1.0 }, .s0 = 0.16, .col = k3(hue, 1.4), .col2 = gold, .spin = 3, .tex = tx(T, .ember, .{ .erode = 0.4 }) });
            v.flash(at(sweet_p, 0.7), 1.15 + 0.2 * seg, m3(hue, gold, 0.4), 0.20);
            v.light(at(sweet_p, 1.2), k3(hue, 2.0), 5.0 + seg, 0.30);
            v.flecks(at(sweet_p, 0.5), .init(0, 1, 0), 14 + 4 * @as(usize, k.seg), gold, 8);
            v.bump(sweet_p, 0.18 + 0.08 * seg);
        },
        .pyre_tether => {
            const tr = mm(data.pyre.w_tether_r);
            v.shock(p, tr, 0.28, hue);
            v.dial(p, tr * 0.92, data.pyre.w_tether_t, hue, 1);
            v.stamp(p, tr, tr, 0, tx(T, .bind, .{}), data.pyre.w_tether_t, hue, 0.7, 0.15);
            for (0..3) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * (pi * 2.0 / 3.0), 1.5, 0.30, 1.0, hue);
            v.flash(at(p, 1.0), 1.0, hue, 0.18);
        },
        .pyre_pull => {
            const d = p.sub(to);
            const len = d.len();
            if (len > 0.05) {
                const dn = d.mul(1 / len);
                v.splinter(at(to, 1.0), dir3(dn.angle()), len, 0.14, k3(gold, 1.6), 0.22, .cut);
                v.mark(.{ .p = to.add(dn.mul(len * 0.5)), .r = len * 0.5, .ry = 0.45, .dur = 0.30, .col = hue, .a = 0.80, .kind = .trail, .rot = dn.angle(), .add = 1 });
                v.tiles(to, 0.6, dn.angle(), 0.4, 5, style.clay, 0.32, 0.75, 0);
                v.stamp(to.add(dn.mul(len * 0.5)), len * 0.5, 0.35, dn.angle(), tx(T, .chain, .{}), 0.35, m3(hue, gold, 0.4), 1.0, 0);
                v.stamp(to.add(dn.mul(len * 0.5)), len * 0.5, 0.6, dn.angle(), tx(T, .chain_glow, .{}), 0.3, hue, 0.8, 0);
            }
            v.flash(at(p, 1.0), 1.2, gold, 0.20);
            v.flecks(at(p, 0.9), .init(0, 1, 0), 12, hue, 7);
            v.bump(p, 0.18);
        },
        .pyre_ult => {
            v.halo(at(p, 1.5), 1.6, k3(gold, 1.1), 0.28);
            v.motes(at(p, 0.4), 10, 1.4, gold, 3.5);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: anytype, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = e;
    _ = face;
    const pk = &h.kit.pyre;
    const tc = state.color(@intCast(team));
    const def = data.hero(h.kind);
    const o_opt = st.out;

    // 3D greatsword ribbon on attacks and all three Q stages.
    if (st.clip) |c| {
        const is_q = c == &clips.q or c == &clips.q2 or c == &clips.q3;
        const swing = is_q or c == &clips.attack_a or c == &clips.attack_b;
        const t = st.clip_t - c.hit;
        if (swing and t > -0.13 and t < 0.18 and st.nt >= 3) {
            const env = std.math.clamp((0.18 - t) * 9, 0, 1) * std.math.clamp((t + 0.13) * 14, 0, 1);
            const col = if (is_q) (if (pk.ult_t > 0) m3(hue, gold, 0.35) else hue) else m3(hue, moon, 0.25);
            v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 26)], if (is_q) 0.54 else 0.36, 0.26, col, env * (if (is_q) @as(f32, 1.65) else 1.15));
            if (is_q) if (o_opt) |o| v.flecks(o.head, .init(0, 0.5, 0), v.rate(75, dt), gold, 4.5);
        }
    }

    // Dynamic team-colored Q telegraph with sweetspot marker (follows E dash smoothly!).
    if (h.cast.slot == 0) {
        const f = std.math.clamp(1 - h.cast.t / @max(def.abilities[0].windup, 0.01), 0, 1);
        const qdir = Vec2.fromAngle(pk.q_dir);
        if (pk.q_stage == 0) {
            b.decalX(p.add(qdir.mul(3.125)), 3.125, 0.90, tc, 0.20 + 0.24 * f, .strip, pk.q_dir, 0, 0.05, 0, f, 0);
            b.decalX(p.add(qdir.mul(5.25)), 1.0, 0.90, m3(hue, gold, 0.45), 0.24 + 0.32 * f, .strip, pk.q_dir, 0, 0.06, 1, f, 0);
        } else if (pk.q_stage == 1) {
            b.decalX(p, 5.0, 5.0, tc, 0.20 + 0.24 * f, .cone, pk.q_dir, 0.52, 0.05, 0, f, 0);
            b.decalX(p, 4.2, 4.2, m3(hue, gold, 0.45), 0.30 + 0.35 * f, .arc, pk.q_dir, 0.52, 0.06, 1, 0.30, 0);
        } else {
            const ctr = p.add(qdir.mul(2.0));
            b.ring(ctr, 3.0, 0.09, tc, 0.55 + 0.35 * f);
            b.decalX(ctr, 3.0 * f, 3.0 * f, tc, 0.26, .ring, 0, 0.06, 0.05, 1, 0, 0);
            b.ring(ctr, 1.4, 0.08, gold, 0.45 + 0.45 * f);
        }
        if (o_opt) |o| {
            v.part1(o.head, 0.45 + 0.55 * f, k3(hue, 0.95 * f));
            b.light(o.head, k3(hue, 1.4 * f), 4.0);
        }
    }

    // Passive 焦刃 ready: glowing molten sword edge & ember sparks.
    if (pk.passive_cd <= 0) {
        if (o_opt) |o| {
            v.line(b, o.grip, o.head, 0.036, m3(hue, gold, 0.5), 0.72);
            v.emit(.{ .kind = .glow, .n = v.rate(14, dt), .p = o.head, .jitter = 0.14, .up = 0.5, .drag = 1.5, .life = .{ 0.18, 0.34 }, .s0 = 0.06, .col = k3(gold, 1.6), .col2 = hue });
            v.emit(.{ .kind = .glow, .n = v.rate(4, dt), .p = o.head, .jitter = 0.2, .up = 0.6, .drag = 1.5, .life = .{ 0.4, 0.7 }, .s0 = 0.12, .col = k3(hue, 1.3), .col2 = gold, .spin = 3, .tex = tx(T, .ember, .{ .erode = 0.4 }) });
        } else {
            v.emit(.{ .kind = .glow, .n = v.rate(14, dt), .p = at(p, 1.4), .jitter = 0.16, .up = 0.5, .drag = 1.5, .life = .{ 0.18, 0.34 }, .s0 = 0.06, .col = k3(gold, 1.6), .col2 = hue });
        }
    }

    // W 缚链: 3D crimson-gold chain in mid-air + team boundary ring + shrinking countdown.
    if (pk.tether_t > 0 and g.aliveUnit(pk.tether_dst) != null) {
        const tp = wm(pk.tether_p);
        const dp = wm(g.w.get(pk.tether_dst, .pos).?.p);
        const tr = mm(data.pyre.w_tether_r);
        v.line(b, at(tp, 0.35), at(dp, 1.05), 0.046, hue, 0.92);
        v.line(b, at(tp, 0.35), at(dp, 1.05), 0.018, gold, 0.85);
        b.ring(tp, tr, 0.08, tc, 0.65);
        b.ring(tp, tr * (pk.tether_t / data.pyre.w_tether_t), 0.07, hue, 0.55);
        v.emit(.{ .kind = .spark, .n = v.rate(18, dt), .p = at(dp, 1.0), .jitter = 0.25, .up = 0.8, .life = .{ 0.15, 0.3 }, .s0 = 0.04, .col = k3(hue, 1.8) });
    }

    // E 掠步 dash wake.
    if (dash) |d| {
        b.decalX(p.sub(Vec2.fromAngle(d).mul(1.2)), 1.6, 0.55, hue, 0.75, .trail, d, 0, 0.5, 1, 0, 1);
        if (v.rate(9, dt) > 0) v.stamp(p.sub(Vec2.fromAngle(d).mul(1.0)), 1.2, 0.55, d, tx(T, .dash, .{}), 0.4, hue, 0.8, 0);
        v.emit(.{ .kind = .glow, .n = v.rate(45, dt), .p = at(p, 0.9), .jitter = 0.25, .dir = dir3(d + pi), .speed = .{ 1, 3 }, .life = .{ 0.15, 0.28 }, .s0 = 0.09, .col = k3(hue, 1.7) });
        v.emit(.{ .kind = .smoke, .n = v.rate(22, dt), .p = at(p, 0.2), .jitter = 0.2, .dir = dir3(d + pi), .speed = .{ 1, 2.5 }, .drag = 3, .life = .{ 0.3, 0.6 }, .s0 = 0.25, .s1 = 0.65, .col = k3(style.mist, 0.7), .alpha = 0.22, .add = 0 });
    }

    // R 焚躯 aura: pulsing ground halo, molten edge, ember motes & smoke.
    if (pk.ult_t > 0) {
        const pulse = 0.5 + 0.5 * @sin(v.time * 6.0);
        b.ring(p, 1.55, 0.07, hue, 0.40 + 0.22 * pulse);
        if (o_opt) |o| v.line(b, o.grip, o.head, 0.042, hue, 0.85);
        v.emit(.{ .kind = .glow, .n = v.rate(26, dt), .p = at(p, 0.5), .jitter = 0.65, .flat = true, .up = 2.6, .drag = 1.0, .life = .{ 0.35, 0.75 }, .s0 = 0.08, .s1 = 0.01, .col = k3(hue, 1.8), .col2 = gold });
        v.emit(.{ .kind = .smoke, .n = v.rate(10, dt), .p = at(p, 0.4), .jitter = 0.45, .flat = true, .up = 1.2, .drag = 1.6, .life = .{ 0.5, 0.9 }, .s0 = 0.22, .s1 = 0.60, .col = k3(style.ink, 0.9), .alpha = 0.24, .add = 0 });
        v.emit(.{ .kind = .glow, .n = v.rate(7, dt), .p = at(p, 0.5), .jitter = 0.7, .flat = true, .up = 0.8, .drag = 2, .life = .{ 0.5, 0.8 }, .s0 = 0.55, .s1 = 0.9, .col = k3(hue, 1.0), .col2 = gold, .tex = tx(T, .flame, .{ .flow = 0.5, .erode = 0.4 }) });
        v.emit(.{ .kind = .smoke, .n = v.rate(3, dt), .p = at(p, 1.2), .jitter = 0.4, .up = 1.0, .drag = 1.6, .life = .{ 0.7, 1.1 }, .s0 = 0.4, .s1 = 1.1, .col = k3(style.ink, 0.9), .alpha = 0.3, .add = 0, .spin = 1, .tex = tx(T, .heat, .{ .flow = 0.1 }) });
        b.light(at(p, 1.5), k3(hue, 1.25), 4.5);
    }
}

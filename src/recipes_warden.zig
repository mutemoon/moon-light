//! 磐: effects keyed to his clips. Every beat is windup -> hit -> settle; spec in docs/heroes.md.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const style = @import("style.zig");
const sk = @import("skeleton.zig");
const clips = @import("clips_warden.zig");
const data = game.data;
const kits = game.kits;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const moon = style.moon;
const gold = style.gold;
const hue = style.hue[@intFromEnum(data.HeroKind.warden)];
const W = vfx.vt.warden;
const tx = vfx.tex;
const swing_tex = tx(W, .swing, .{});
const Ramp = vfx.Ramp;
/// Kiln gold: flares, holds its heat, cools through the hero's ember hue to a dark seam.
const kiln: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.45, .a = 0, .s = 0.9 }, .{ .t = 0.06, .k = 1.45, .s = 1 }, .{ .t = 0.25, .k = 1.1, .h = 0.1 }, .{ .t = 0.55, .k = 0.8, .h = 0.5 }, .{ .t = 0.85, .k = 0.5, .h = 0.9, .a = 0.8 }, .{ .t = 1, .k = 0.35, .h = 1, .a = 0 } } };
/// A blade that snaps in white-hot hue, then drags its glow behind it.
const snap: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.4, .a = 0, .s = 0.82 }, .{ .t = 0.04, .k = 1.4, .s = 0.95 }, .{ .t = 0.18, .k = 1.0, .h = 0.3 }, .{ .t = 0.5, .k = 0.65, .h = 0.8, .a = 0.55, .s = 1.03 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0, .s = 1.06 } } };
/// Sherds gather (dim, wide), tighten and flare as they lock in place.
const gather: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 0.6, .a = 0, .s = 1.15 }, .{ .t = 0.45, .k = 0.9, .a = 0.8, .s = 1.0 }, .{ .t = 0.82, .k = 1.4, .s = 0.9 }, .{ .t = 1, .k = 1.1, .h = 0.4, .a = 0, .s = 0.84 } } };
/// The body bursting: a pop, a dip, a second heavier pulse, then a long cooling bloom.
const burst2: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.3, .a = 0, .s = 0 }, .{ .t = 0.05, .k = 1.35, .s = 0.6 }, .{ .t = 0.13, .k = 0.85, .s = 0.72 }, .{ .t = 0.22, .k = 1.3, .s = 0.95 }, .{ .t = 0.5, .k = 0.75, .h = 0.5, .a = 0.6, .s = 1.02 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0, .s = 1.1 } } };
/// The glazed shell: seals in hot, holds a breathing glow, flares once more before it bursts.
const held: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.4, .a = 0, .s = 0.75 }, .{ .t = 0.06, .k = 1.35, .s = 1 }, .{ .t = 0.3, .k = 0.95, .h = 0.25, .a = 0.8 }, .{ .t = 0.82, .k = 0.85, .h = 0.45, .a = 0.7 }, .{ .t = 0.95, .k = 1.35, .h = 0.1, .a = 1, .s = 0.96 }, .{ .t = 1, .k = 1.1, .a = 0, .s = 1.05 } } };
const S = vfx.vt.shared;
const Sys = vfx.sys.System;
const pal = [4][3]f32{ hue, gold, moon, style.ink };
/// W 合窑: gold runs inward, the ground glyph and dome close over him, embers climb off his chest after the seal.
const mend_sys: Sys = .{ .dur = 0.9, .beats = &.{
    .{ .what = .{ .ripple = .{ .r = 2.6, .dur = 0.45, .sign = -1 } }, .col = .b },
    .{ .at = 0.03, .col = .b, .col2 = .a, .what = .{ .stamp = .{ .tex = tx(W, .mend, .{}).masked(tx(W, .kiln_web, .{}), .{ .scroll = .{ 0.12, 0.2 }, .scale = 1.3 }), .r = 2.4, .dur = 1.0, .a = 0.9, .spin = -0.12, .ramp = &kiln } } },
    .{ .at = 0.06, .col = .b, .col2 = .a, .what = .{ .shell = .{ .kind = .dome, .c = .{}, .r = 2.1, .h = 2.3, .dur = 0.95, .col = gold, .a = 0.6, .tex = tx(S, .veil, .{ .erode = 0.45, .flow = 0.4 }), .ramp = &kiln, .s0 = 1.15, .spin = -0.08, .wrap = 3 } } },
    .{ .at = 0.1, .col = .b, .k = 1.2, .what = .{ .stamp = .{ .tex = tx(W, .mend_ring, .{}), .r = 2.0, .dur = 0.55, .a = 0.8, .spin = 0.35 } } },
    .{ .at = 0.12, .pt = .chest, .col = .b, .what = .{ .flash = .{ .r = 1.8, .dur = 0.22 } } },
    .{ .at = 0.12, .pt = .chest, .col = .b, .what = .{ .light = .{ .r = 6, .dur = 0.45, .k = 2.6 } } },
    .{ .at = 0.3, .every = 0.05, .until = 0.85, .pt = .chest, .col = .b, .k = 1.6, .col2 = .a, .what = .{ .emit = .{ .kind = .spark, .n = 2, .p = .{}, .jitter = 0.25, .up = 2.2, .drag = 1.6, .life = .{ 0.3, 0.6 }, .s0 = 0.05, .col = gold } } },
} };
/// R 碎身 held: sparks leak from the open chest, gold filaments flicker at the shoulder line.
const shell_sys: Sys = .{ .dur = 0.6, .loop = true, .beats = &.{
    .{ .every = 0.07, .pt = .chest, .k = 1.9, .col2 = .b, .what = .{ .emit = .{ .kind = .spark, .n = 1, .p = .{}, .jitter = 0.22, .up = 1.6, .drag = 1.4, .life = .{ 0.25, 0.55 }, .s0 = 0.04, .col = hue } } },
    .{ .at = 0.2, .pt = .chest, .off = .{ .up = 0.35 }, .col = .b, .k = 1.1, .what = .{ .sprite = .{ .tex = tx(S, .wisp, .{}), .s0 = 0.3, .s1 = 0.9, .dur = 0.3, .a = 0.5, .spin = 1 } } },
} };
/// Sim positions and sizes are in units; everything here is drawn in metres.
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
}

/// Windup finished: what leaves the body. Ground damage is drawn by `area`.
pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    const cp = wm(c.p);
    switch (c.a.style) {
        .mend => { // gold runs inward along the ground, then the seams shut
            v.play(&mend_sys, vfx.sys.of(g, c.src, cp, c.dir, pal));
            v.dial(cp, 1.9, 0.9, gold, 1);
            v.motes(at(cp, 0.2), 18, 0.9, gold, 3.0);
            v.recall(cp, 1.8, 12, gold, 0.14);
        },
        .charge => {
            const back = c.dir + pi;
            v.mist(cp, 0.3, 8, 3.2);
            for (0..4) |_| v.emit(.{ .kind = .smoke, .n = 1, .p = at(cp, 0.3), .jitter = 0.3, .dir = dir3(back + (v.rnd() - 0.5) * 1.2), .speed = .{ 1.5, 3.5 }, .spread = 0.2, .up = 0.4, .drag = 3, .life = .{ 0.45, 0.8 }, .s0 = 0.35, .s1 = 1.0, .col = k3(style.clay, 0.8), .alpha = 0.45, .add = 0, .spin = 1, .tex = tx(W, .charge_dust, .{ .erode = 0.5 }) });
            v.tiles(cp, 0.7, back, 0.9, 5, style.slate, 0.34, 0.7, 0);
            v.flecks(at(cp, 0.3), dir3(back), 14, hue, 8);
            v.bump(cp, 0.15);
        },
        else => {},
    }
}

pub fn area(v: *Vfx, g: *game.Game, e: anytype) void {
    const p = wm(e.p);
    const r = mm(e.radius);
    switch (e.a.style) {
        .cleave => {
            const half = e.a.radius;
            const cracked: f32 = if (g.w.get(e.src, .hero)) |h| kits.crackFraction(h, g.w.get(e.src, .health).?.max) else 0;
            const dirv = Vec2.fromAngle(e.dir);
            const o = p.add(dirv.mul(0.9));
            v.stampR(p.add(dirv.mul(r * 0.25)), r * 0.62, r * 0.62, e.dir - pi * 0.5, tx(W, .cleave, .{}), 0.5, hue, vfx.cool(hue), 1.1, 0, &snap);
            v.sweep(p.add(dirv.mul(r * 0.3)), r * 0.78, e.dir, tx(W, .cleave_wake, .{ .erode = 0.7 }).masked(tx(S, .pan_licks, .{}), .{ .scroll = .{ 0, 1.6 }, .scale = 1.5 }), 0.6, m3(hue, moon, 0.35), 0.7);
            v.shell(.{ .kind = .blade, .c = at(p, 0.85), .r = r * 0.82, .h = 0.5, .dir = e.dir, .half = half * 0.9, .tilt = -0.28, .dur = 0.32, .col = k3(hue, 1.15), .tex = tx(S, .blade, .{ .erode = 0.5, .flow = -2 }).masked(tx(S, .pan_cloud, .{}), .{ .scroll = .{ -2.5, 0 }, .scale = 1.2 }), .ramp = &snap, .s0 = 0.8, .rim = 0.6 });
            v.stampR(p.add(dirv.mul(r * 0.5)), r * 0.45, r * 0.45, e.dir, tx(W, .seam, .{}), 1.4, gold, hue, 0.8, 0, &kiln);
            for (0..3) |i| {
                const f = @as(f32, @floatFromInt(i)) - 1;
                v.bolt(at(o, 0.3), dir3(e.dir + f * half * 0.6).add(.init(0, 0.15, 0)).norm(), 9, 1.6, 0.5, tx(W, .vent, .{ .erode = 0.5, .flow = 1.5 }), 0.28, k3(hue, 1.3));
            }
            // Five splits fan out; the middle one is longest. Tiles tip up behind each front.
            for (0..5) |i| {
                const f = @as(f32, @floatFromInt(i)) / 2 - 1;
                v.fissure(o, e.dir + f * half * 0.92, (r - 0.9) * (1 - 0.12 * @abs(f)), 0.50, 1.7, if (i % 2 == 0) hue else gold);
            }
            for (0..4) |i| {
                const f: f32 = @floatFromInt(i);
                v.tiles(p, 1.7 + f * 0.95, e.dir, half * 0.95, 4 + i * 2, if (i % 2 == 0) style.slate else style.clay, 0.34 + 0.05 * f, 0.75, 0.02 + f * 0.035);
            }
            for (0..9) |i| {
                const f = @as(f32, @floatFromInt(i)) / 4 - 1;
                const q = p.add(Vec2.fromAngle(e.dir + f * half).mul(r * (0.45 + 0.5 * v.rnd())));
                v.flecks(at(q, 0.2), dir3(e.dir + f * half).mul(0.7).add(.init(0, 0.8, 0)), 3, hue, 8);
                v.emit(.{ .kind = .smoke, .n = 1, .p = at(q, 0.2), .dir = dir3(e.dir + f * half), .speed = .{ 1, 2.5 }, .spread = 0.2, .up = 0.6, .drag = 3, .life = .{ 0.5, 0.9 }, .s0 = 0.4, .s1 = 1.1, .col = k3(style.mist, 0.7), .alpha = 0.30, .add = 0 });
            }
            const hit = p.add(dirv.mul(1.5));
            v.sprite(at(hit, 0.6), tx(W, .strike, .{ .erode = 0.5 }), 0.9, 1.6, 0.18, k3(hue, 1.2), 0.9, 0);
            v.flash(at(hit, 0.4), 1.1 + cracked, hue, 0.16);
            v.shards(hit, 0.5, 5 + @as(usize, @intFromFloat(cracked * 14)), if (cracked > 0.3) hue else style.clay, 4.5 + 2 * cracked, 0.18);
            if (cracked > 0.25) for (0..3) |i| v.arc(p, r * (0.5 + 0.24 * @as(f32, @floatFromInt(i))), e.dir, half * 1.15, 0.30 + 0.06 * @as(f32, @floatFromInt(i)), hue, 0.5 + 0.4 * cracked, 0.35); // stored cracks vent forward
            v.light(at(hit, 0.8), k3(hue, 2.2 + 2.5 * cracked), 6, 0.35);
            v.bump(p, 0.22 + 0.2 * cracked);
        },
        .charge => {
            v.anims.get(e.src).play(&clips.bash);
            const f = if (g.w.get(e.src, .pos)) |ps| ps.face else 0;
            v.shock(p, r * 1.35, 0.38, hue);
            v.sprite(at(p, 1.0), tx(W, .stun, .{ .erode = 0.5 }), 0.8, 2.0, 0.3, k3(hue, 1.2), 1.0, 0.4);
            v.stampR(p, r * 1.1, r * 1.1, f, tx(W, .seam, .{}), 1.2, gold, hue, 0.75, 0, &kiln);
            for (0..6) |_| v.emit(.{ .kind = .smoke, .n = 1, .p = at(p, 0.3), .jitter = 0.4, .dir = dir3(v.rnd() * 6.3), .speed = .{ 2, 4.5 }, .spread = 0.2, .up = 0.5, .drag = 3, .life = .{ 0.5, 0.9 }, .s0 = 0.4, .s1 = 1.2, .col = k3(style.clay, 0.8), .alpha = 0.45, .add = 0, .spin = 1, .tex = tx(W, .charge_dust, .{ .erode = 0.5 }) });
            v.arc(p, r * 1.15, f, 1.3, 0.35, moon, 0.8, 0.7);
            v.tiles(p, 1.2, f, 1.5, 8, style.slate, 0.46, 0.9, 0);
            v.tiles(p, r, f, 1.2, 10, style.clay, 0.40, 0.9, 0.05);
            for (0..5) |i| v.fissure(p, f + (@as(f32, @floatFromInt(i)) - 2) * 0.55, r * 1.1, 0.35, 1.4, gold);
            v.mist(p, 0.5, 14, 4.5);
            v.shards(p.add(Vec2.fromAngle(f).mul(0.7)), 0.4, 4, style.porcelain, 4, 0.16);
            v.flecks(at(p, 0.6), dir3(f).add(.init(0, 0.8, 0)), 18, hue, 9);
            v.light(at(p, 0.8), k3(hue, 3), 6, 0.35);
            v.bump(p, 0.42);
        },
        .sunder => {
            v.mark(.{ .p = p, .r = r * 1.15, .ry = 0, .dur = 0.55, .col = hue, .a = 0.75, .kind = .shock });
            v.stampR(p, r * 1.05, r * 1.05, v.rnd() * 6, tx(W, .sunder_web, .{}), 1.8, k3(m3(hue, gold, 0.4), 1.05), hue, 1.0, 0, &kiln);
            v.emit(.{ .kind = .glow, .n = 1, .p = at(p, 1.2), .life = .{ 0.42, 0.42 }, .s0 = 1.4, .s1 = 4.4, .col = k3(hue, 1.15), .col2 = m3(hue, vfx.cool(hue), 0.5), .spin = 0.15, .tex = tx(W, .sunder, .{ .erode = 0.5 }), .ramp = &burst2 });
            v.emit(.{ .kind = .glow, .n = 10, .p = at(p, 1.0), .jitter = 0.5, .up = 2.5, .speed = .{ 3, 7 }, .spread = 1, .grav = 9, .drag = 1.2, .life = .{ 0.6, 1.0 }, .s0 = 0.28, .col = k3(style.clay, 1.1), .alpha = 1, .add = 0, .spin = 6, .tex = tx(W, .chip, .{ .erode = 0.3 }) });
            v.mark(.{ .p = p, .r = r * 0.8, .ry = 0, .dur = 0.5, .delay = 0.07, .col = m3(moon, hue, 0.55), .a = 0.5, .kind = .shock });
            for (0..9) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * 0.698 + 0.2, r * (0.85 + 0.2 * v.rnd()), 0.55, 3.0, if (i % 3 == 0) gold else hue);
            for (0..4) |i| {
                const f: f32 = @floatFromInt(i);
                v.tiles(p, 1.3 + f * 1.15, 0, pi, 9 + i * 5, if (i % 2 == 0) style.slate else style.clay, 0.48 - 0.03 * f, 1.0 + 0.15 * f, f * 0.045);
            }
            v.shards(p, 0.6, 32, style.clay, 8.5, 0.34);
            v.shards(p, 0.6, 5, style.porcelain, 7.5, 0.22);
            v.shards(p, 0.6, 12, hue, 7, 0.22);
            v.mist(p, r * 0.35, 22, 6);
            v.flecks(at(p, 0.8), .init(0, 1, 0), 26, hue, 13);
            v.flash(at(p, 1.2), 1.7, hue, 0.22);
            v.light(at(p, 1.2), k3(hue, 6), 12, 0.7);
            v.bump(p, 0.9);
        },
        else => {},
    }
}

pub fn reassemble(v: *Vfx, g: *game.Game, k: anytype) void {
    _ = g;
    const p = wm(k.p);
    v.anims.get(k.src).play(&clips.reform);
    v.mark(.{ .p = p, .r = 5.2, .ry = 0, .dur = 0.45, .col = gold, .a = 0.6, .kind = .ripple, .param = -1 });
    v.stampR(p, 4.4, 4.4, 0, tx(W, .reform, .{}), 0.6, gold, hue, 0.9, -0.6, &gather);
    v.recall(p, 4.6, 36, style.clay, 0.26);
    v.recall(p, 4.2, 5, style.porcelain, 0.20);
    v.recall(p, 4.0, 12, hue, 0.20);
    v.mist(p, 4.4, 20, -5);
    for (0..40) |_| {
        const a = v.rnd() * std.math.tau;
        v.emit(.{ .kind = .spark, .n = 1, .p = at(p.add(Vec2.fromAngle(a).mul(4.6)), 0.3 + v.rnd() * 1.4), .dir = dir3(a + pi), .speed = .{ 12, 17 }, .spread = 0.02, .drag = 0.3, .life = .{ 0.24, 0.33 }, .s0 = 0.06, .col = k3(gold, 2.2), .stretch = 0.05 });
    }
    v.dial(p, 2.0, 0.9, gold, 1);
    v.halo(at(p, 1.2), 1.6, k3(gold, 1.3), 0.24);
    v.flash(at(p, 1.2), 1.8, gold, 0.26);
    v.light(at(p, 1.2), k3(gold, 3.2), 8, 0.5);
    v.bump(p, 0.45);
}

/// Chimney mouths in bind space.
const flues = [_]Vec3{ .{ .x = -0.30, .y = 2.42, .z = 0.34 }, .{ .x = -0.46, .y = 1.86, .z = -0.40 } };

fn apply(m: math.Mat4, p: Vec3) Vec3 {
    const r = m.apply(p);
    return .init(r[0], r[1], r[2]);
}
fn sherdPos(o: anytype, i: usize) Vec3 {
    const piv = sk.pivots(0)[@intFromEnum(sk.Bone.shell0) + i];
    return apply(o.skin[@intFromEnum(sk.Bone.shell0) + i], .init(piv[0], piv[1], piv[2]));
}

/// Per frame: breathing kiln, weapon trails, telegraphs, dash wake, the open shell.
pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: anytype, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    const o = st.out orelse return;
    const tc = state.color(@intCast(team));
    const def = data.hero(h.kind);
    const chest = @intFromEnum(sk.Bone.chest);
    const heat = st.heat + st.crack * 0.5 + (if (dash != null) @as(f32, 1.5) else 0);

    // The kiln breathes: thin vapour at rest, jets when the fire is up.
    for (flues, 0..) |f, fi| {
        const w = apply(o.skin[chest], f);
        const heat_ = if (fi == 0) heat else heat * 0.25; // the stump only leaks
        v.emit(.{ .kind = .smoke, .n = v.rate(if (fi == 0) 2.5 + 10 * heat_ else 0.6 + 2 * heat_, dt), .p = w, .jitter = 0.05, .up = 0.7 + heat * 0.9, .dir = dir3(if (dash) |d| d + pi else face + pi), .speed = .{ 0.1, 0.3 + heat }, .spread = 0.3, .drag = 1.2, .life = .{ 0.5, 1.0 }, .s0 = 0.10, .s1 = 0.34 + 0.12 * heat, .col = k3(style.mist, 0.8), .alpha = 0.16 + 0.08 * @min(heat, 2), .add = 0, .spin = 1 });
        v.emit(.{ .kind = .glow, .n = v.rate(1.0 + 22 * heat_, dt), .p = w, .jitter = 0.06, .up = 1.4 + heat, .drag = 0.8, .life = .{ 0.3, 0.8 }, .s0 = 0.06, .col = k3(hue, 2) });
    }
    if (heat > 0.2) b.light(o.chest, k3(hue, 0.7 * heat), 3.5);

    // Weapon trail around every hit.
    if (st.clip) |c| {
        const swing = c == &clips.attack_a or c == &clips.attack_b or c == &clips.q or c == &clips.r;
        const t = st.clip_t - c.hit;
        if (swing and t > -0.13 and t < 0.16) {
            const big = c == &clips.q or c == &clips.r;
            const n = @min(st.nt, @as(usize, 26));
            const a: f32 = std.math.clamp((0.16 - t) * 10, 0, 1) * std.math.clamp((t + 0.13) * 14, 0, 1);
            v.ribbonT(b, swing_tex, st.trail[0..n], if (big) 0.55 else 0.40, 0.28, if (big) hue else m3(hue, moon, 0.25), a * (if (big) @as(f32, 1.9) else 1.2));
            if (big) v.flecks(o.head, .init(0, 0.5, 0), v.rate(90, dt), hue, 4);
        }
    }

    if (h.cast.slot < 4) {
        const a = &def.abilities[h.cast.slot];
        const f = std.math.clamp(1 - h.cast.t / @max(a.windup, 0.01), 0, 1);
        switch (a.style) {
            .cleave => {
                b.decalX(p, mm(a.range), mm(a.range), tc, 0.22 + 0.25 * f, .cone, face, a.radius, 0.05, 0, f, 0);
                v.part1(o.head, 0.5 + 0.8 * f, k3(hue, 1.0 * f));
                b.light(o.head, k3(hue, 1.6 * f), 4);
                if (o.head.y < 0.6) v.flecks(.init(o.head.x, 0.05, o.head.z), dir3(face), v.rate(60, dt), hue, 4);
            },
            .mend => for (0..v.rate(80, dt)) |_| {
                const an = v.rnd() * std.math.tau;
                v.emit(.{ .kind = .spark, .n = 1, .p = at(p.add(Vec2.fromAngle(an).mul(1.8)), 0.2 + v.rnd() * 1.6), .dir = dir3(an + pi), .speed = .{ 5, 7 }, .spread = 0.04, .drag = 0.3, .life = .{ 0.2, 0.3 }, .s0 = 0.04, .col = k3(gold, 2), .stretch = 0.06 });
            },
            .charge => {
                const d = wm(h.cast.at).sub(p);
                const l = @min(d.len(), mm(a.range));
                b.decalX(p.add(d.norm().mul(l * 0.5)), l * 0.5, 0.75, tc, 0.18 + 0.2 * f, .strip, face, 0, 0.05, 0, f, 0);
                b.ring(p.add(d.norm().mul(l)), mm(a.radius), 0.08, tc, 0.4 + 0.5 * f);
                v.emit(.{ .kind = .smoke, .n = v.rate(50, dt), .p = at(p.sub(Vec2.fromAngle(face).mul(0.6)), 0.1), .jitter = 0.2, .dir = dir3(face + pi), .speed = .{ 1, 4 }, .spread = 0.25, .drag = 3, .life = .{ 0.3, 0.7 }, .s0 = 0.3, .s1 = 0.8, .col = k3(style.mist, 0.75), .alpha = 0.25, .add = 0 });
            },
            .sunder => {
                const sr = mm(a.radius);
                b.ring(p, sr, 0.10, tc, 0.9);
                b.decalX(p, sr * f, sr * f, tc, 0.30, .ring, 0, 0.06, 0.05, 1, 0, 0);
                b.decalX(p, sr * 0.6, sr * 0.6, hue, 0.5 * f, .glow, 0, 0, 0.05, 1, f, 0);
                v.part1(o.head, 0.6 + f, k3(hue, 1.2 * f));
                b.light(o.chest, k3(hue, 2.5 * f), 5);
                for (0..v.rate(70, dt)) |_| {
                    const an = v.rnd() * std.math.tau;
                    v.emit(.{ .kind = .spark, .n = 1, .p = at(p.add(Vec2.fromAngle(an).mul(2.6)), 0.1 + v.rnd() * 0.6), .dir = dir3(an + pi), .speed = .{ 6, 9 }, .spread = 0.05, .up = 1.0, .drag = 0.4, .life = .{ 0.22, 0.34 }, .s0 = 0.05, .col = k3(hue, 2), .stretch = 0.05 });
                }
            },
            else => {},
        }
    }

    if (dash) |d| { // a vat rolling downhill
        const fwd = Vec2.fromAngle(d);
        const nose = p.add(fwd.mul(0.9));
        b.decalX(nose.sub(fwd.mul(0.9)), 1.7, 1.7, moon, 0.8, .arc, d, 1.15, 0.9, 1, 0.34, 0);
        b.decalX(p.sub(fwd.mul(1.5)), 2.2, 0.9, hue, 0.9, .trail, d, 0, 0.5, 1, 0, 1);
        if (v.rate(10, dt) > 0) v.stamp(p.sub(fwd.mul(1.2)), 1.3, 0.7, d, tx(W, .charge_trail, .{}), 0.45, hue, 0.8, 0);
        for (0..v.rate(14, dt)) |_| v.fissure(p.sub(fwd.mul(0.6)), d + pi + (v.rnd() - 0.5) * 0.3, 1.5, 0.4, 1.3, hue);
        for ([_]f32{ 1, -1 }) |sg| v.emit(.{ .kind = .smoke, .n = v.rate(50, dt), .p = at(p, 0.2), .jitter = 0.3, .dir = dir3(d + sg * 2.2), .speed = .{ 2, 4 }, .spread = 0.2, .up = 0.5, .drag = 3, .life = .{ 0.4, 0.8 }, .s0 = 0.4, .s1 = 1.1, .col = k3(style.mist, 0.75), .alpha = 0.28, .add = 0 });
        v.flecks(o.shield, dir3(d + pi), v.rate(60, dt), hue, 6);
    }

    if (h.kit.shell > 0) {
        const left = h.kit.shell / kits.shell_time;
        const r = mm(def.abilities[3].radius);
        const pulse = 0.75 + 0.25 * @sin(v.time * 5.2);
        const urg = std.math.clamp(1 - h.kit.shell / 0.55, 0, 1);
        b.ring(p, r, 0.06, tc, 0.55);
        b.decalX(p, 1.4 + (r - 1.4) * left, 1.4 + (r - 1.4) * left, hue, 0.7, .ring, 0, 0.07, 0.06, 1, 0, 0);
        v.shellNow(b, .{ .kind = .dome, .c = at(p, 0), .r = 1.75, .h = 2.6, .dur = 1, .col = hue, .col2 = gold, .a = 0.75, .tex = tx(W, .glaze_shell, .{ .erode = 0.12, .flow = 0.15 }).masked(tx(S, .pan_licks, .{}), .{ .scroll = .{ 0.04, 0.45 } }), .ramp = &held, .spin = 0.05, .wrap = 2, .rim = 1.2 }, 1 - left);
        // Kintsugi filaments keep every sherd on its leash.
        for (0..8) |i| {
            const q = sherdPos(o, i);
            v.line(b, o.chest, q, 0.018 + 0.008 * urg, gold, 0.55 + 0.30 * urg);
            v.part1(q, 0.10, k3(gold, 0.6));
        }
        v.motes(at(p, 0.6), v.rate(26, dt), 0.5, hue, 2.4);
        v.hold(&shell_sys, vfx.sys.of(g, e, p, face, pal));
        v.part1(o.chest, 0.95 + 0.18 * pulse, k3(hue, 0.32 * pulse));
        b.light(o.chest, k3(hue, 1.35 * pulse), 5.2);
        if (h.kit.shell < 0.45) {
            b.decalX(p, r, r, moon, 0.5, .ripple, 0, -1, 0.06, 1, 1 - h.kit.shell / 0.45, 0);
        }
    }
}

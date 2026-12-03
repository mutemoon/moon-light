//! 魁 (Brawl): 双持 3D 拳套火焰丝带、蓄劲斗气蒸腾、轰劲白金真伤中轴、夹撞双侧金震、抱砸裂坑。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_brawl.zig");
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
const hue = style.hue[@intFromEnum(data.HeroKind.brawl)];
const T = vfx.vt.brawl;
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
    if (c.a.style == .brawl_r) v.flash(at(p, 1.1), 1.3, hue, 0.20);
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
        .brawl_w => {
            const gf = @as(f32, @floatFromInt(k.seg)) / 100.0;
            const len = mm(data.hero(.brawl).abilities[1].range);
            const ang = k.to.angle();
            const dir = k.to.norm();
            v.mark(.{ .p = p.add(dir.mul(len * 0.5)), .r = len * 0.5, .ry = mm(data.hero(.brawl).abilities[1].radius), .dur = 0.80, .col = style.ink, .a = 0.50, .kind = .strip, .rot = ang, .add = 0 });
            v.splinter(at(p, 1.0), dir3(ang), len, 0.24 + 0.16 * gf, k3(moon, 1.7), 0.25, .cut);
            v.splinter(at(p, 1.0), dir3(ang), len * 0.94, 0.14 + 0.12 * gf, k3(gold, 1.7), 0.22, .cut);
            v.mark(.{ .p = p.add(dir.mul(len * 0.5)), .r = len * 0.5, .ry = mm(data.brawl.w_center_w), .dur = 0.34, .col = gold, .a = 0.85, .kind = .trail, .rot = ang, .add = 1 });
            for ([_]f32{ -0.22, 0.22 }) |da| v.fissure(p.add(dir.mul(0.8)), ang + da, len * 0.85, 0.38, 1.2, hue);
            v.tiles(p.add(dir.mul(len * 0.45)), 1.5, ang, 0.5, 8, style.clay, 0.38, 0.85, 0.02);
            v.stamp(p.add(dir.mul(len * 0.5)), len * 0.5, mm(data.hero(.brawl).abilities[1].radius) * 1.2, ang, tx(T, .blast, .{}), 0.45, k3(hue, 1.05), 1.0, 0);
            v.stamp(p.add(dir.mul(len * 0.5)), len * 0.5, mm(data.brawl.w_center_w) * 1.4, ang, tx(T, .blast_axis, .{}), 0.4, k3(gold, 1.1), 1.0, 0);
            v.shock(p, 2.6 + 1.4 * gf, 0.36, m3(hue, gold, 0.4));
            v.flash(at(p.add(dir.mul(1.2)), 1.0), 1.5, hue, 0.20);
            v.sprite(at(p.add(dir.mul(1.2)), 1.0), tx(T, .combo, .{ .erode = 0.5 }), 0.7, 2.0, 0.2, k3(hue, 1.15), 1, 0.2);
            v.light(at(p.add(dir.mul(len * 0.5)), 1.2), k3(hue, 2.2), 7.0, 0.35);
            v.flecks(at(p, 1.0), dir3(ang), 16, gold, 9.0);
            v.bump(p, 0.24 + 0.16 * gf);
        },
        .brawl_e => {
            const reach = mm(data.hero(.brawl).abilities[2].range);
            const ang = k.to.angle();
            const dir = k.to.norm();
            const both = k.seg >= 1;
            v.stamp(p, reach * 0.8, reach * 0.8, ang, tx(T, .clamp, .{}), 0.4, k3(hue, 1.05), 0.95, 0);
            v.splinter(at(p.add(dir.mul(reach)), 1.0), dir3(ang + pi), reach, 0.20, k3(if (both) gold else hue, 1.6), 0.22, .cut);
            v.splinter(at(p.sub(dir.mul(reach)), 1.0), dir3(ang), reach, 0.20, k3(if (both) gold else hue, 1.6), 0.22, .cut);
            if (both) {
                v.shock(p, 2.8, 0.34, gold);
                v.emit(.{ .kind = .star, .n = 8, .p = at(p, 1.05), .jitter = 0.35, .up = 1.4, .drag = 2.2, .life = .{ 0.25, 0.45 }, .s0 = 0.16, .col = k3(gold, 1.7), .col2 = moon });
                v.fissure(p, ang + pi * 0.5, 2.4, 0.36, 1.0, gold);
                v.sprite(at(p, 1.1), tx(T, .clamp_stun, .{ .erode = 0.5 }), 0.8, 2.2, 0.3, k3(gold, 1.15), 1, 0.3);
                v.flash(at(p, 1.0), 1.5, gold, 0.20);
                v.bump(p, 0.26);
            } else {
                v.shock(p, 1.8, 0.24, hue);
                v.flash(at(p, 1.0), 1.2, hue, 0.18);
                v.flecks(at(p, 1.0), .init(0, 1, 0), 12, hue, 7.5);
            }
        },
        .brawl_r => {
            const rr = mm(data.hero(.brawl).abilities[3].radius);
            v.mark(.{ .p = p, .r = rr * 0.96, .ry = 0, .dur = 1.2, .col = style.ink, .a = 0.52, .kind = .swirl, .add = 0 });
            v.shock(p, rr, 0.50, hue);
            v.shock(p, rr * 0.55, 0.36, gold);
            v.stamp(p, rr * 1.05, rr * 1.05, v.rnd() * 6, tx(T, .slam, .{}), 1.5, hue, 0.9, 0);
            v.stamp(p, rr * 0.9, rr * 0.9, 0, tx(T, .slam_ring, .{ .erode = -0.3 }), 0.5, k3(m3(hue, gold, 0.35), 1.1), 0.9, 0.1);
            v.emit(.{ .kind = .glow, .n = 12, .p = at(p, 0.8), .jitter = 0.6, .up = 3, .speed = .{ 3, 7 }, .grav = 9, .drag = 1, .life = .{ 0.6, 1.0 }, .s0 = 0.3, .col = k3(style.clay, 1.1), .alpha = 1, .add = 0, .spin = 6, .tex = tx(T, .clay, .{ .erode = 0.3 }) });
            for (0..7) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * (pi * 2.0 / 7.0), rr * 1.15, 0.45, 1.4, if (i % 2 == 0) hue else gold);
            v.tiles(p, rr * 0.55, 0, pi, 10, style.slate, 0.40, 0.95, 0.02);
            v.tiles(p, rr * 0.85, 0, pi, 10, style.clay, 0.38, 0.95, 0.05);
            v.shards(p, rr * 0.5, 12, style.clay, 5.5, 0.20);
            v.flash(at(p, 1.2), 1.7, m3(hue, gold, 0.35), 0.24);
            v.light(at(p, 1.4), k3(hue, 2.5), rr + 3.0, 0.45);
            v.bump(p, 0.42);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = dash;
    const bk = &h.kit.brawl;
    const tc = state.color(@intCast(team));
    const def = data.hero(h.kind);
    const o_opt = st.out;
    const max_hp = if (g.w.get(e, .health)) |hp| hp.max else 1000.0;
    const cap = @max(max_hp * data.brawl.grit_cap_pct, 1.0);
    const frac = std.math.clamp(bk.grit / cap, 0, 1);

    // Dual 3D Gauntlet Ribbons.
    if (st.clip) |c| {
        const right_on = c == &clips.attack_b or c == &clips.q or c == &clips.w or c == &clips.e or c == &clips.r;
        const left_on = c == &clips.attack_a or c == &clips.q or c == &clips.e or c == &clips.r;
        const win = if (c.hit == 0) st.clip_t < 0.26 else (@abs(st.clip_t - c.hit) < 0.16);
        if (win) {
            if (right_on and st.nt >= 3) {
                const hay = c == &clips.w;
                v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 22)], if (hay) 0.50 else 0.32, 0.24, if (hay) m3(gold, moon, 0.35) else hue, if (hay) 1.5 else 1.25);
            }
            if (left_on and st.nt_l >= 3) {
                v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 22)], 0.32, 0.24, m3(hue, gold, 0.3), 1.25);
            }
        }
    }

    // Dynamic team-colored W & E telegraphs.
    if (h.cast.slot == 1) {
        const a1 = &def.abilities[1];
        const f = std.math.clamp(1 - h.cast.t / @max(a1.windup, 0.01), 0, 1);
        const len = mm(a1.range);
        const dir = Vec2.fromAngle(face);
        b.decalX(p.add(dir.mul(len * 0.5)), len * 0.5, mm(a1.radius), tc, 0.20 + 0.24 * f, .strip, face, 0, 0.05, 0, f, 0);
        b.decalX(p.add(dir.mul(len * 0.5)), len * 0.5, mm(data.brawl.w_center_w), m3(moon, gold, 0.40), 0.38 + 0.42 * f, .strip, face, 0, 0.06, 1, f, 0);
        if (o_opt) |o| v.part1(o.head, 0.35 + 0.65 * f, k3(gold, 1.3 * f));
    } else if (h.cast.slot == 2) {
        const a2 = &def.abilities[2];
        const f = std.math.clamp(1 - h.cast.t / @max(a2.windup, 0.01), 0, 1);
        const reach = mm(a2.range);
        const dir = Vec2.fromAngle(face);
        b.decalX(p.add(dir.mul(reach * 0.5)), reach * 0.5, mm(a2.radius), tc, 0.22 + 0.24 * f, .strip, face, 0, 0.05, 0, f, 0);
        b.decalX(p.sub(dir.mul(reach * 0.5)), reach * 0.5, mm(a2.radius), tc, 0.22 + 0.24 * f, .strip, face + pi, 0, 0.05, 0, f, 0);
    }

    // Passive 蓄劲 grit charge & Q armed gauntlets.
    if (frac > 0.20) {
        b.ring(p, 0.95 + frac * 0.35, 0.08, hue, 0.35 + frac * 0.45);
        v.motes(at(p, 0.9), v.rate(6 + frac * 14, dt), 0.7, m3(hue, gold, frac * 0.5), 1.8);
    }
    if (frac > 0.60 or bk.q_hits > 0) if (o_opt) |o| {
        const gc = if (bk.q_hits > 0) gold else hue;
        v.part1(o.head, 0.24 + 0.14 * frac, k3(gc, 1.3));
        v.part1(o.off_head, 0.24 + 0.14 * frac, k3(gc, 1.3));
    };

    // R airborne landing ring indicator.
    if (bk.r_t > 0) {
        b.ring(wm(bk.r_land), mm(def.abilities[3].radius), 0.10, tc, 0.70);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32) void {
    const col = if (st == .brawl_w) m3(hue, moon, 0.45) else hue;
    v.splinter(at_p, dir3(push).add(.init(0, 0.25, 0)).norm(), 1.9 * size, 0.26 * size, k3(col, 1.6), 0.20, .sliver);
    v.flash(at_p, 1.0 * size, col, 0.16);
    v.flecks(at_p, fwd, 7, gold, 7.5);
    v.sprite(at_p, tx(T, .knuckle, .{ .erode = 0.5 }), 0.4 * size, 1.0 * size, 0.18, k3(hue, 1.1), 0.9, 0.3);
    v.shards(p, 0.3, 2, style.clay, 4.0, 0.12);
}

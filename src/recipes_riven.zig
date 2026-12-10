//! 缺 (Shard): 聚芒三颗浮芒与刀光、折舞三段突斩与壁穿、震鸣碎石冲击、釉步冲刺、续刃幽灵长剑与斩月剑气。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const clips = @import("clips_riven.zig");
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
const hue = style.hue[@intFromEnum(data.HeroKind.riven)];
const T = vfx.vt.riven;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});
const gold = style.gold;
const moon = style.moon;

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    const p = wm(c.p);
    switch (c.a.style) {
        .riven_q => {
            const h = g.w.get(c.src, .hero) orelse return;
            const qc: *const rig.Clip = switch (h.kit.riven.q_stage) {
                0 => &clips.q,
                1 => &clips.q2,
                else => &clips.q3,
            };
            v.anims.get(c.src).play(qc);
            v.flash(at(p, 1.0), 0.65, hue, 0.14);
            v.emit(.{ .kind = .spark, .n = 6, .p = at(p, 1.0), .jitter = 0.25, .dir = dir3(c.dir), .speed = .{ 2, 4 }, .life = .{ 0.16, 0.28 }, .s0 = 0.04, .col = k3(hue, 1.7), .col2 = moon });
        },
        .riven_w => {
            v.anims.get(c.src).play(&clips.w);
            v.motes(at(p, 0.5), 10, 0.8, hue, 2.5);
        },
        .riven_r => {
            const ult_on = if (g.w.get(c.src, .hero)) |h| h.kit.riven.ult_t > 0 else false;
            v.anims.get(c.src).play(if (ult_on) &clips.r2 else &clips.r);
            v.halo(at(p, 1.3), 1.35, k3(hue, 1.6), 0.24);
        },
        else => v.anims.get(c.src).play(clips.casts[c.slot]),
    }
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    const p = wm(c.p);
    switch (c.a.style) {
        .riven_w => {
            const ult_on = if (g.w.get(c.src, .hero)) |h| h.kit.riven.ult_t > 0 else false;
            const r: f32 = if (ult_on) 3.6 else 3.0;
            v.mark(.{ .p = p, .r = r * 0.96, .ry = 0, .dur = 0.9, .col = style.ink, .a = 0.48, .kind = .swirl, .add = 0 });
            v.shock(p, r, 0.35, hue);
            v.shock(p, r * 0.65, 0.26, moon);
            v.stamp(p, r, r, 0, tx(T, .quake, .{ .erode = -0.3 }), 0.5, k3(hue, 1.1), 0.95, -0.15);
            v.stamp(p, r * 0.95, r * 0.95, v.rnd() * 6, tx(T, .quake_wave, .{}), 1.0, hue, 0.7, 0.05);
            for (0..6) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * (pi / 3.0), r * 0.85, 0.34, 1.2, hue);
            v.tiles(p, r * 0.55, 0, pi, 8, style.slate, 0.36, 0.85, 0.02);
            v.flash(at(p, 0.9), 1.3, m3(hue, moon, 0.4), 0.20);
            v.light(at(p, 1.2), k3(hue, 2.1), r + 2.2, 0.32);
            v.bump(p, 0.22);
        },
        .riven_e => {
            if (g.w.get(c.src, .hero)) |h| if (h.cast.slot >= 4) v.anims.get(c.src).play(&clips.e);
            v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.6, .ry = 0.55, .dur = 0.24, .col = hue, .a = 0.70, .kind = .trail, .rot = c.dir, .add = 1 });
            v.halo(at(p, 1.0), 0.95, k3(hue, 1.3), 0.22);
            v.stamp(p, 1.2, 1.2, v.rnd() * 6, tx(T, .glaze, .{}), 0.9, m3(hue, moon, 0.3), 0.8, 0);
            v.sprite(at(p, 1.0), tx(T, .glaze_sheen, .{ .erode = 0.5, .flow = 0.4 }), 0.9, 1.4, 0.4, k3(hue, 0.9), 0.8, 0.2);
            v.flecks(at(p, 0.9), dir3(c.dir + pi), 8, hue, 6.0);
        },
        else => {},
    }
}

pub fn area(v: *Vfx, e: anytype) void {
    _ = v;
    _ = e;
}

pub fn kit(v: *Vfx, g: *game.Game, k: anytype) void {
    const p = wm(k.p);
    const to = wm(k.to);
    const dir = to.sub(p);
    const fallback_ang = if (g.w.get(k.src, .pos)) |sp| sp.face else 0;
    const ang = if (dir.len() > 0.05) dir.angle() else fallback_ang;
    switch (k.tag) {
        .riven_q => {
            const ult_on = if (g.w.get(k.src, .hero)) |h| h.kit.riven.ult_t > 0 else false;
            const q_rad = data.hero(.riven).abilities[0].radius;
            const hit_r = mm(if (k.seg >= 2) q_rad + 60.0 else q_rad) * (if (ult_on) @as(f32, 1.25) else 1.0);
            const dash_len = dir.len();
            const mid = p.lerp(to, 0.5);
            v.mark(.{ .p = mid, .r = @max(dash_len * 0.5, hit_r * 0.7), .ry = hit_r, .dur = 0.26, .col = hue, .a = 0.55, .kind = .trail, .rot = ang, .add = 1 });
            v.splinter(at(p, 1.0), dir3(ang), @max(dash_len, hit_r), 0.18, k3(moon, 1.3), 0.20, .cut);
            v.stamp(mid, @max(dash_len * 0.5 + hit_r * 0.4, hit_r), hit_r * 0.65, ang, tx(T, .dash, .{}), 0.3, k3(hue, 1.05), 0.9, 0);
            v.emit(.{ .kind = .glow, .n = 3 + 2 * @as(usize, k.seg), .p = at(p.lerp(to, 0.7), 1.0), .jitter = 0.3, .dir = dir3(ang), .speed = .{ 2, 5 }, .spread = 0.5, .grav = 4, .drag = 2, .life = .{ 0.4, 0.7 }, .s0 = 0.14, .col = k3(hue, 1.2), .col2 = moon, .spin = 6, .tex = tx(T, .broken, .{ .erode = 0.35 }) });
            v.emit(.{ .kind = .sliver, .n = 10, .p = at(p.lerp(to, 0.6), 0.9), .jitter = 0.35, .dir = dir3(ang), .speed = .{ 5, 8 }, .drag = 6, .life = .{ 0.14, 0.22 }, .s0 = 0.04, .col = k3(hue, 1.6), .stretch = 0.05 });
            if (k.seg >= 2) {
                v.mark(.{ .p = to, .r = hit_r, .ry = 0, .dur = 0.95, .col = style.ink, .a = 0.50, .kind = .swirl, .add = 0 });
                v.shock(to, hit_r, 0.34, hue);
                for (0..5) |i| v.fissure(to, ang + (@as(f32, @floatFromInt(i)) - 2) * 0.62, hit_r * 0.90, 0.34, 1.1, hue);
                v.tiles(to, 1.2, ang, pi * 0.8, 7, style.clay, 0.34, 0.8, 0.02);
                v.shards(to, 0.4, 8, hue, 5.5, 0.18);
                v.bump(to, 0.26);
            }
        },
        .riven_r => {
            if (k.seg == 0) {
                v.dial(p, 1.5, 0.75, m3(hue, gold, 0.3), 1);
                v.stamp(p, 1.5, 1.5, 0, tx(T, .moon_field, .{}), 0.9, m3(hue, gold, 0.3), 0.75, 0.12);
                v.sprite(at(p, 1.3), tx(T, .reforge, .{ .erode = 0.5 }), 0.8, 2.2, 0.3, k3(hue, 1.2), 1, 0);
                v.flash(at(p, 1.3), 1.5, hue, 0.22);
                v.light(at(p, 1.5), k3(hue, 2.2), 6.5, 0.38);
                v.motes(at(p, 0.4), 18, 1.8, hue, 4.0);
                v.bump(p, 0.24);
            } else {
                const wave_ang = k.to.angle();
                const d = Vec2.fromAngle(wave_ang);
                const range_m = mm(data.hero(.riven).abilities[3].range);
                const half_ang = data.riven.r_angle;
                v.mark(.{ .p = p, .r = range_m, .ry = range_m, .dur = 0.75, .col = style.ink, .a = 0.46, .kind = .cone, .rot = wave_ang, .param = half_ang, .add = 0 });
                for ([_]f32{ 4.4, 7.6, range_m }, 0..) |rr, idx| {
                    v.arc(p, rr, wave_ang, half_ang, 0.26, if (idx % 2 == 0) hue else moon, 1.35, 0.90);
                }
                for ([_]f32{ -0.16, 0, 0.16 }) |da| {
                    v.splinter(at(p, 1.0), dir3(wave_ang + da), range_m, 0.22, k3(hue, 1.6), 0.26, .cut);
                    v.fissure(p.add(d.mul(1.0)), wave_ang + da * 1.4, range_m - 1.5, 0.36, 1.1, hue);
                }
                v.flecks(at(p.add(d.mul(4.5)), 0.8), dir3(wave_ang), 18, moon, 9.0);
                for ([_]f32{ 4.4, 7.6, range_m }, 0..) |rr, idx| {
                    const s = rr / 0.9;
                    v.mark(.{ .p = p.add(d.mul(s * 0.36)), .r = s, .ry = s, .dur = 0.42, .delay = 0.05 * @as(f32, @floatFromInt(idx)), .col = k3(m3(hue, moon, 0.2 * @as(f32, @floatFromInt(idx))), 1.1), .a = 1.0, .kind = .scorch, .rot = wave_ang - pi * 0.5, .height = 0.09, .tex = tx(T, .moon_cut, .{}).layer + 1 });
                }
                v.emit(.{ .kind = .glow, .n = 14, .p = at(p.add(d.mul(5)), 1.5), .jitter = 3, .up = 0.2, .grav = 0.4, .drag = 1.5, .life = .{ 0.8, 1.4 }, .s0 = 0.14, .col = k3(moon, 0.9), .col2 = hue, .spin = 2, .tex = tx(T, .snow, .{ .erode = 0.4 }) });
                v.flash(at(p.add(d.mul(2.0)), 1.0), 1.6, hue, 0.22);
                v.bump(p, 0.34);
            }
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = g;
    _ = e;
    _ = face;
    const sk = &h.kit.riven;
    const tc = state.color(@intCast(team));
    const o_opt = st.out;

    // 3D jade weapon ribbon on swings & slashes.
    if (st.clip) |c| {
        const swing = c == &clips.attack_a or c == &clips.attack_b or c == &clips.q or c == &clips.q2 or c == &clips.q3 or c == &clips.r2;
        const t = st.clip_t - c.hit;
        if (swing and t > -0.11 and t < 0.18 and st.nt >= 3) {
            const big = sk.ult_t > 0 or c == &clips.q3 or c == &clips.r2;
            const env = std.math.clamp((0.18 - t) * 10, 0, 1) * std.math.clamp((t + 0.11) * 14, 0, 1);
            const r_col = if (sk.ult_t > 0) m3(hue, gold, 0.25) else m3(hue, moon, 0.30);
            v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 24)], if (big) 0.52 else 0.34, 0.24, r_col, env * (if (big) @as(f32, 1.5) else 1.1));
        }
    }

    // Dynamic team-colored W telegraph.
    if (h.cast.slot == 1) {
        const f = std.math.clamp(1 - h.cast.t / @max(data.hero(.riven).abilities[1].windup, 0.01), 0, 1);
        const wr: f32 = if (sk.ult_t > 0) 3.6 else 3.0;
        b.ring(p, wr, 0.08, tc, 0.55 + 0.35 * f);
        b.decalX(p, wr * f, wr * f, tc, 0.28, .ring, 0, 0.06, 0.05, 1, 0, 0);
    }

    // Passive 聚芒: orbiting jade blade motes (1..3) + glowing blade edge.
    if (sk.passive_stacks > 0) {
        for (0..@min(sk.passive_stacks, 3)) |i| {
            const a = v.time * 3.5 + @as(f32, @floatFromInt(i)) * (pi * 2.0 / 3.0);
            const mp = p.add(Vec2.fromAngle(a).mul(0.85));
            v.part1(at(mp, 1.15), 0.18, k3(hue, 1.35));
            v.emit(.{ .kind = .glow, .n = v.rate(2, dt), .p = at(mp, 1.15), .life = .{ 0.3, 0.3 }, .s0 = 0.3, .col = k3(hue, 1.1), .spin = 2, .tex = tx(T, .focus, .{ .erode = 0.5 }) });
        }
        if (o_opt) |o| v.line(b, o.grip, o.head, 0.032, hue, 0.78);
    }

    // R1 续刃: spectral extended jade blade + pulsing jade ring.
    if (sk.ult_t > 0) {
        const pulse = 0.5 + 0.5 * @sin(v.time * 5.0);
        b.ring(p, 1.35, 0.07, hue, 0.50 + 0.20 * pulse);
        if (o_opt) |o| {
            const axis = o.head.sub(o.grip).norm();
            const ext = o.head.add(axis.mul(0.85));
            v.line(b, o.grip, ext, 0.056, hue, 0.88);
            v.line(b, o.head, ext, 0.028, moon, 0.92);
        }
        v.motes(at(p, 1.0), v.rate(10, dt), 0.9, hue, 1.6);
    }

    if (dash) |d| {
        b.decalX(p.sub(Vec2.fromAngle(d).mul(1.2)), 1.6, 0.45, hue, 0.70, .trail, d, 0, 0.5, 1, 0, 1);
        if (v.rate(9, dt) > 0) v.stamp(p.sub(Vec2.fromAngle(d).mul(1.0)), 1.2, 0.5, d, tx(T, .dash, .{}), 0.35, hue, 0.8, 0);
        v.emit(.{ .kind = .spark, .n = v.rate(26, dt), .p = at(p, 0.9), .jitter = 0.2, .dir = dir3(d + pi), .speed = .{ 2, 5 }, .life = .{ 0.14, 0.26 }, .s0 = 0.04, .col = k3(hue, 1.7), .col2 = moon });
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, crit: bool) void {
    const col = if (st == .riven_r) m3(hue, moon, 0.35) else hue;
    v.splinter(at_p, dir3(push + 0.5).add(.init(0, 0.3, 0)).norm(), (if (st == .riven_r) @as(f32, 2.5) else 1.8) * size, 0.22 * size, k3(col, 1.5), 0.20, .cut);
    v.halo(at_p, 1.0 * size, k3(col, 1.4), 0.20);
    v.flecks(at_p, fwd, if (crit) 9 else 6, col, 7.0);
    v.emit(.{ .kind = .glow, .n = if (crit) 4 else 2, .p = at_p, .jitter = 0.15, .dir = fwd, .speed = .{ 2, 4 }, .spread = 0.5, .grav = 5, .drag = 2, .life = .{ 0.35, 0.6 }, .s0 = 0.13 * size, .col = k3(col, 1.2), .col2 = moon, .spin = 6, .tex = tx(T, .broken, .{ .erode = 0.35 }) });
    if (st == .riven_w) v.shards(p, 0.3, 3, style.slate, 3.8, 0.12);
}

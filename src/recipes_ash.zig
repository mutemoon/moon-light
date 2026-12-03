//! 隙: ghost trunks, blade sweeps, the wall vault. Every beat is telegraph -> hit -> settle; spec in docs/heroes.md#ash.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_ash.zig");
const style = @import("style.zig");
const data = game.data;
const tune = data.ash;
const ash = game.kits.ash;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const moon = style.moon;
const hue = style.hue[@intFromEnum(data.HeroKind.ash)];
const T = vfx.vt.ash;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});
const toM: f32 = 1.0 / game.map.unit_per_m;
fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}
fn mm(x: f32) f32 {
    return x * toM;
}

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(anim.clips(.ash).casts[c.slot]);
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    const cp = wm(c.p);
    switch (c.a.style) {
        .whet => { // the edge wakes: one long glint along the blade side, ash shaken off
            const side = Vec2.fromAngle(c.dir - pi / 2.0).mul(0.35);
            v.halo(at(cp, 1.0), 0.75, k3(hue, 1.2), 0.18);
            v.sprite(at(cp.add(side), 1.1), tx(T, .whet_glint, .{ .erode = 0.5 }), 0.4, 1.1, 0.2, k3(hue, 1.3), 1, 0.6);
            v.bolt(at(cp.add(side), 1.05), dir3(c.dir + 0.25), 4, 1.3, 0.22, tx(T, .whet_edge, .{ .erode = 0.5, .flow = 2 }), 0.22, k3(m3(hue, moon, 0.4), 1.3));
            v.splinter(at(cp.add(side), 1.05), dir3(c.dir + 0.25), 1.1, 0.07, k3(hue, 1.4), 0.22, .cut);
            v.flash(at(cp.add(side), 1.1), 0.7, hue, 0.14);
            v.emit(.{ .kind = .spark, .n = 9, .p = at(cp.add(side), 1.0), .jitter = 0.2, .dir = .init(0, -1, 0), .speed = .{ 0.3, 1.2 }, .spread = 0.5, .grav = 3, .drag = 1.5, .life = .{ 0.4, 0.8 }, .s0 = 0.035, .col = k3(style.ash, 1.2) });
        },
        else => {},
    }
}

pub fn area(v: *Vfx, e: anytype) void {
    const p = wm(e.p);
    const r = mm(e.radius);
    switch (e.a.style) {
        .whirl => { // one turn of the blade that never closes: the gap stays behind him
            v.mark(.{ .p = p, .r = r * 1.02, .ry = 0, .dur = 0.45, .col = style.ink, .a = 0.42, .kind = .swirl, .rot = e.dir, .add = 0 });
            v.arc(p, r * 0.98, e.dir, pi * 0.86, 0.26, moon, 1.0, 0.7);
            v.stamp(p, r * 1.0, r * 1.0, e.dir, tx(T, .whirl, .{}), 0.45, m3(hue, moon, 0.3), 0.95, 0.35);
            v.sweep(p, r * 1.05, e.dir + pi * 0.4, tx(T, .whirl_cut, .{}), 0.38, k3(hue, 1.1), 0.9);
            v.arc(p, r * 0.80, e.dir + 0.35, pi * 0.62, 0.20, hue, 1.3, 0.9);
            v.mark(.{ .p = p, .r = r * 1.05, .ry = 0, .dur = 0.5, .col = style.blade, .a = 0.5, .kind = .swirl, .rot = e.dir, .add = 0 });
            for (0..14) |i| {
                const f: f32 = @floatFromInt(i);
                const an = e.dir - pi * 0.8 + f * 0.12 + v.rnd() * 0.05;
                v.emit(.{ .kind = .sliver, .n = 1, .p = at(p.add(Vec2.fromAngle(an).mul(r * (0.7 + 0.25 * v.rnd()))), 0.4 + 0.5 * v.rnd()), .dir = dir3(an + pi / 2.0), .speed = .{ 5, 8 }, .spread = 0.05, .drag = 6, .life = .{ 0.14, 0.24 }, .s0 = 0.05, .col = k3(m3(hue, moon, 0.5), 1.6), .stretch = 0.05 });
            }
            v.bump(p, 0.12);
        },
        else => {},
    }
}

/// A snag that is only moonlight: dissolving, faintly lit from within. `life` 0..1 fades it in.
fn trunk(v: *Vfx, b: Builder, p: Vec2, life: f32, dt: f32, seed: f32) void {
    // The great fallen trunk, stood back up on its torn roots; each one a little different in height and lean.
    const s = 0.40 + 0.05 * @sin(seed * 7.1);
    const yaw = seed * 2.3;
    b.draw(.trunk, &.{Mat4.trs(at(p, 2.5 * s - 0.1), yaw, pi / 2.0 + 0.06 * @sin(seed * 3.7), .init(s, s * 1.15, s * 1.15))}, .{ .team = moon, .hue = hue, .glow = 1.0 * life, .fade = 1 - 0.78 * life });
    b.ring(p, 0.78, 0.05, m3(moon, hue, 0.35), 0.45 * life);
    b.decalX(p, 1.1, 1.1, moon, 0.35 * life, .glow, 0, 0, 0.05, 1, life, seed);
    v.emit(.{ .kind = .glow, .n = v.rate(10 * life, dt), .p = at(p, 0.2), .jitter = 0.35, .flat = true, .up = 0.9, .drag = 0.8, .life = .{ 0.6, 1.2 }, .s0 = 0.06, .col = k3(moon, 1.4) });
    v.emit(.{ .kind = .smoke, .n = v.rate(3 * life, dt), .p = at(p, 0.1), .jitter = 0.5, .flat = true, .up = 0.2, .drag = 2, .life = .{ 0.8, 1.4 }, .s0 = 0.4, .s1 = 1.0, .col = k3(style.mist, 0.8), .alpha = 0.18, .add = 0 });
    b.light(at(p, 1.6), k3(m3(moon, hue, 0.35), 0.9 * life), 3.2);
}

/// Ash leaving a trunk from the roots up.
fn crumble(v: *Vfx, p: Vec2) void {
    for (0..5) |i| {
        const h = 0.2 + @as(f32, @floatFromInt(i)) * 0.45;
        v.emit(.{ .kind = .smoke, .n = 2, .p = at(p, h), .jitter = 0.18, .up = 0.6 + 0.2 * h, .drag = 1.6, .life = .{ 0.35 + 0.08 * h, 0.60 + 0.08 * h }, .s0 = 0.22, .s1 = 0.62, .col = k3(style.ash, 0.9), .alpha = 0.32, .add = 0 });
        v.emit(.{ .kind = .glow, .n = 4, .p = at(p, h), .jitter = 0.2, .up = 1.2, .drag = 1, .life = .{ 0.22, 0.48 }, .s0 = 0.05, .col = k3(moon, 1.6) });
        v.emit(.{ .kind = .glow, .n = 2, .p = at(p, h), .jitter = 0.25, .up = 0.5, .grav = 0.6, .drag = 1.2, .life = .{ 0.6, 1.1 }, .s0 = 0.16, .col = k3(style.ash, 1.1), .alpha = 1, .add = 0, .spin = 4, .tex = if (i % 2 == 0) tx(T, .flake, .{ .erode = 0.4 }) else tx(T, .leaf, .{ .erode = 0.4 }) });
    }
}

pub fn kit(v: *Vfx, g: *game.Game, k: anytype) void {
    _ = g;
    const p = wm(k.p);
    const to = wm(k.to);
    switch (k.tag) {
        .plant => { // a trunk steps out of the mist where the cursor was
            v.mist(to, 0.6, 6, 1.5);
            v.stamp(to, 1.6, 1.6, v.rnd() * 6, tx(T, .grove, .{}), 1.4, m3(moon, hue, 0.7), 0.6, 0.08);
            v.motes(at(to, 0.1), 14, 0.5, moon, 3.0);
            v.flash(at(to, 1.4), 1.1, moon, 0.18);
            v.ripple(to, 1.3, 0.35, moon, 1);
        },
        .perch => { // crouch: light gathers into the soles
            const d = to.sub(p).norm();
            v.halo(at(p, 0.9), 0.9, k3(hue, 1.2), tune.grove_perch[@min(k.seg, 2)]);
            v.emit(.{ .kind = .spark, .n = 10 + 8 * @as(usize, k.seg), .p = at(p.sub(d.mul(0.5)), 0.9), .jitter = 0.5, .dir = dir3(d.angle() + pi), .speed = .{ -3, -5 }, .spread = 0.3, .drag = 0.5, .life = .{ 0.18, 0.26 }, .s0 = 0.04, .col = k3(hue, 2), .stretch = 0.05 });
        },
        .slash => { // the blade-light lags behind him along the whole leg; each leg heavier than the last
            const d = to.sub(p);
            const l = d.len();
            if (l < 0.05) return;
            const dir = d.mul(1 / l);
            const seg: f32 = @floatFromInt(@min(k.seg, 2));
            const w = 0.09 + 0.05 * seg;
            v.splinter(at(p, 1.0), dir3(dir.angle()), l, w, k3(moon, 1.3 + 0.3 * seg), 0.15 + 0.03 * seg, .cut);
            v.splinter(at(p.add(dir.mul(0.2)), 1.15), dir3(dir.angle() + 0.015), l * 0.9, w * 0.55, k3(hue, 1.6 + 0.4 * seg), 0.18 + 0.04 * seg, .cut);
            v.mark(.{ .p = p.add(dir.mul(l * 0.5)), .r = l * 0.5, .ry = mm(110) * (0.6 + 0.2 * seg), .dur = 0.24 + 0.06 * seg, .col = hue, .a = 0.8, .kind = .trail, .rot = dir.angle(), .add = 1 });
            const n: usize = @intFromFloat(@min(40, l * (3 + seg)));
            for (0..n) |_| {
                const t = v.rnd();
                const side = Vec2.init(-dir.y, dir.x).mul((v.rnd() - 0.5) * 1.6);
                v.emit(.{ .kind = .sliver, .n = 1, .p = at(p.add(dir.mul(l * t)).add(side), 0.4 + 1.1 * v.rnd()), .dir = dir3(dir.angle() + (v.rnd() - 0.5) * 0.4), .speed = .{ 4, 9 }, .spread = 0.08, .drag = 7, .life = .{ 0.12, 0.22 }, .s0 = 0.035, .col = k3(m3(moon, hue, v.rnd()), 1.8), .stretch = 0.06 });
            }
            v.stamp(p.add(dir.mul(l * 0.5)), l * 0.55, 0.5 + 0.15 * seg, dir.angle(), tx(T, .grove_cut, .{}), 0.3 + 0.06 * seg, k3(hue, 1.1), 0.9, 0);
            v.sprite(at(to, 1.0), tx(T, .hit, .{ .erode = 0.5 }), 0.6, 1.4 + 0.4 * seg, 0.16, k3(hue, 1.2), 1, 0.5);
            v.flash(at(to, 1.0), 0.9 + 0.6 * seg, hue, 0.12 + 0.04 * seg);
            v.light(at(to, 1.2), k3(hue, 1.6 + seg), 5 + 2 * seg, 0.25);
            crumble(v, p);
            if (k.seg >= 2) {
                v.arc(to, 2.0, dir.angle(), 1.1, 0.32, moon, 1.2, 0.8);
                v.shock(to, 2.4, 0.3, hue);
                v.bump(to, 0.35);
            } else v.bump(to, 0.10);
        },
        .vault => { // gone from here, already crouched on the wall
            v.flash(at(p, 1.0), 0.8, moon, 0.12);
            v.mist(p, 0.4, 5, 1.2);
            const d = to.sub(p);
            v.splinter(at(p, 0.9), dir3(d.angle()), d.len(), 0.05, k3(moon, 1.1), 0.18, .cut);
            v.stamp(p.add(d.mul(0.5)), d.len() * 0.5, 0.45, d.angle(), tx(T, .wind, .{}), 0.4, m3(moon, hue, 0.4), 0.7, 0);
            v.emit(.{ .kind = .smoke, .n = 3, .p = at(to, 0.6), .jitter = 0.3, .up = 0.3, .drag = 2.5, .life = .{ 0.5, 0.8 }, .s0 = 0.35, .s1 = 0.9, .col = k3(style.ash, 0.9), .alpha = 0.4, .add = 0, .spin = 1, .tex = tx(T, .vault_dust, .{ .flow = 0.1 }) });
            v.emit(.{ .kind = .spark, .n = 12, .p = at(to, 0.5), .jitter = 0.3, .dir = .init(0, -1, 0), .speed = .{ 0.5, 2 }, .spread = 0.6, .grav = 6, .drag = 1, .life = .{ 0.3, 0.6 }, .s0 = 0.04, .col = k3(style.ash, 1.3) });
        },
        .launch => { // the wall cracks where his feet were
            const d = to.sub(p);
            v.fissure(p, d.angle() + pi, 1.2, 0.35, 1.4, hue);
            v.sprite(at(p, 0.9), tx(T, .vault_burst, .{ .erode = 0.5 }), 0.5, 1.5, 0.2, k3(hue, 1.2), 1, 0.3);
            v.flash(at(p, 0.9), 1.0, hue, 0.12);
            v.mist(p, 0.5, 6, 2.5);
            v.bump(p, 0.15);
        },
        .ash_end => crumble(v, p),
        else => {},
    }
}

/// Per frame: drawn trunks and their legs, blade ribbon, passive ash motes, the vault telegraph, flight wakes, the whet glint.
pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: anytype, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    const k = &h.kit.ash;
    const tc = state.color(@intCast(team));
    const a3 = &data.hero(h.kind).abilities[3];
    const o_opt = st.out;
    const whet_on = if (g.w.get(e, .buffs)) |bf| bf.has(.whet) else false;

    // 3D blade ribbon on every cut and flight.
    if (st.clip) |c| {
        const is_q = c == &clips.q;
        const is_w = c == &clips.w;
        const swing = c == &clips.attack_a or c == &clips.attack_b or is_w or is_q;
        if (swing and st.nt >= 3) {
            const t = st.clip_t - c.hit;
            const env: f32 = if (is_q)
                if (st.clip_t > 0.04 and st.clip_t < 0.26)
                    std.math.clamp((st.clip_t - 0.04) * 14, 0, 1) * std.math.clamp((0.26 - st.clip_t) * 10, 0, 1)
                else
                    0
            else if (t > -0.10 and t < 0.18)
                std.math.clamp((t + 0.10) * 14, 0, 1) * std.math.clamp((0.18 - t) * 10, 0, 1)
            else
                0;
            if (env > 0.01) {
                const big = is_w or whet_on;
                const w_rib: f32 = if (big) 0.38 else 0.26;
                const r_col = if (big) m3(hue, moon, 0.30) else m3(moon, hue, 0.45);
                v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 22)], w_rib, 0.22, r_col, env * (if (big) @as(f32, 1.35) else 1.0));
                if (big) if (o_opt) |o| v.emit(.{ .kind = .sliver, .n = v.rate(55, dt), .p = o.head, .dir = dir3(face + pi * 0.5), .speed = .{ 3, 6 }, .spread = 0.45, .drag = 5, .life = .{ 0.12, 0.22 }, .s0 = 0.035, .col = k3(r_col, 1.6), .stretch = 0.05 });
            }
        }
    }
    if (dash != null and st.nt >= 3) {
        v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 18)], 0.24, 0.20, m3(moon, hue, 0.5), 1.1);
    }

    // Passive 落灰: blade ash-motes and faint edge glint scaling with stacks.
    const stack_f = @min(1.0, @as(f32, @floatFromInt(k.stacks)) / 100.0);
    if (stack_f > 0.05) if (o_opt) |o| {
        const edge_p = o.grip.mul(1 - v.rnd()).add(o.head.mul(v.rnd()));
        v.emit(.{ .kind = .glow, .n = v.rate(4 + 14 * stack_f, dt), .p = edge_p, .jitter = 0.05, .up = 0.4 + 0.3 * stack_f, .drag = 1.6, .life = .{ 0.25, 0.55 }, .s0 = 0.035 + 0.02 * stack_f, .col = k3(m3(style.ash, moon, 0.5), 0.9 + 0.4 * stack_f) });
        if (stack_f >= 0.45) v.part1(o.head, 0.14 + 0.10 * stack_f, k3(hue, 0.42 * stack_f));
    };

    switch (k.phase) {
        .none => {},
        .draw, .run => {
            const first: usize = if (k.phase == .run) k.seg else 0;
            for (first..k.n) |i| {
                const q = wm(k.pts[i]);
                if (i > 0 or k.phase == .run) trunk(v, b, q, if (k.phase == .draw) std.math.clamp((tune.grove_draw - k.t) * 6, 0, 1) else 1, dt, @floatFromInt(i + 1));
                if (i + 1 < k.n) { // the leg itself: exact ground strip in team colour + 3D moonlight tension thread
                    const q1 = wm(k.pts[i + 1]);
                    const d = q1.sub(q);
                    const live_leg = k.phase == .run and i == k.seg;
                    b.decalX(q.add(d.mul(0.5)), d.len() * 0.5, mm(a3.radius), tc, if (live_leg) 0.42 else 0.24, .strip, d.angle(), 0, 0.05, 0, if (live_leg) 1 - k.t / tune.grove_perch[@min(k.seg, 2)] else 0, 0);
                    v.line(b, at(q, 1.35), at(q1, 1.35), if (live_leg) 0.028 else 0.018, if (live_leg) hue else moon, if (live_leg) 0.72 else 0.32);
                }
            }
        },
        .vault => if (k.t > 0) {
            const d = ash.vaultDir(k, p.mul(game.map.unit_per_m));
            const f = 1 - k.t / tune.vault_perch;
            const l = mm(tune.vault_dist);
            b.decalX(p.add(d.mul(l * 0.5)), l * 0.5, 0.45, tc, 0.18 + 0.3 * f, .strip, d.angle(), 0, 0.05, 0, f, 0);
            b.decalX(p, 1.2, 1.2, tc, 0.35, .cone, k.normal.angle(), tune.vault_cone, 0.05, 0, f, 0);
            b.light(at(p, 1), k3(hue, 1.2 * f), 4);
        },
    }
    if (dash) |d| { // a streak, not a body: moonlit wake, a few hue slivers
        const back = Vec2.fromAngle(d + pi);
        b.decalX(p.add(back.mul(1.4)), 2.0, 0.55, hue, 0.85, .trail, d, 0, 0.6, 1, 0, 1);
        v.emit(.{ .kind = .glow, .n = v.rate(70, dt), .p = at(p, 1.0), .jitter = 0.25, .dir = dir3(d + pi), .speed = .{ 1, 3 }, .spread = 0.2, .drag = 3, .life = .{ 0.18, 0.35 }, .s0 = 0.09, .s1 = 0.02, .col = k3(moon, 1.3) });
        v.emit(.{ .kind = .sliver, .n = v.rate(40, dt), .p = at(p, 1.0), .jitter = 0.35, .dir = dir3(d), .speed = .{ 2, 4 }, .spread = 0.1, .drag = 5, .life = .{ 0.10, 0.18 }, .s0 = 0.03, .col = k3(hue, 1.8), .stretch = 0.08 });
    }
    if (whet_on) {
        if (o_opt) |o| {
            v.line(b, o.grip, o.head, 0.032, hue, 0.85);
            v.emit(.{ .kind = .spark, .n = v.rate(18, dt), .p = o.head, .jitter = 0.08, .up = 0.4, .drag = 2, .life = .{ 0.14, 0.28 }, .s0 = 0.035, .col = k3(hue, 1.7), .col2 = moon });
        } else {
            const f = Vec2.fromAngle(face);
            v.emit(.{ .kind = .glow, .n = v.rate(16, dt), .p = at(p.add(f.mul(0.5)).add(Vec2.init(-f.y, f.x).mul(0.3)), 0.8), .jitter = 0.15, .up = 0.3, .drag = 2, .life = .{ 0.15, 0.3 }, .s0 = 0.05, .col = k3(hue, 1.6) });
        }
    }
}

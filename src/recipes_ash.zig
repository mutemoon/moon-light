const H = @import("recipes_hit.zig");
const hue = H.hueOf(.ash);
const T = H.vfx.vt.ash;
const swing_tex = H.tx(T, .swing, .{});
const clips = @import("clips_ash.zig");

pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
}
pub fn release(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    if (c.a.style != .whet) return;
    const sp = H.wm(c.p).add(H.Vec2.fromAngle(c.dir - H.pi / 2.0).mul(0.35));
    v.halo(H.at(H.wm(c.p), 1.0), 0.75, H.k3(hue, 1.2), 0.18);
    v.bolt(H.at(sp, 1.05), H.dir3(c.dir + 0.25), 4, 1.3, 0.22, H.tx(T, .whet_edge, .{ .erode = 0.5, .flow = 2 }), 0.22, H.k3(H.m3(hue, H.moon, 0.4), 1.3));
    v.splinter(H.at(sp, 1.05), H.dir3(c.dir + 0.25), 1.1, 0.07, H.k3(hue, 1.4), 0.22, .cut);
    H.slam(v, sp, .{ .sprite = .{ 1.1, H.tx(T, .whet_glint, .{ .erode = 0.5 }), 0.4, 1.1, 0.2, H.k3(hue, 1.3), 1, 0.6 }, .flash = .{ 1.1, 0.7, hue, 0.14 }, .emits = &.{.{ .kind = .spark, .n = 9, .p = .{ .y = 1.0 }, .jitter = 0.2, .dir = .init(0, -1, 0), .speed = .{ 0.3, 1.2 }, .spread = 0.5, .grav = 3, .drag = 1.5, .life = .{ 0.4, 0.8 }, .s0 = 0.035, .col = H.k3(H.style.ash, 1.2) }} });
}
pub fn area(v: *H.Vfx, e: anytype) void {
    if (e.a.style != .whirl) return;
    const p = H.wm(e.p);
    const r = H.mm(e.radius);
    v.mark(.{ .p = p, .r = r * 1.02, .ry = 0, .dur = 0.45, .col = H.style.ink, .a = 0.42, .kind = .swirl, .rot = e.dir, .add = 0 });
    v.arc(p, r * 0.98, e.dir, H.pi * 0.86, 0.26, H.moon, 1.0, 0.7);
    v.stamp(p, r, r, e.dir, H.tx(T, .whirl, .{}), 0.45, H.m3(hue, H.moon, 0.3), 0.95, 0.35);
    v.sweep(p, r * 1.05, e.dir + H.pi * 0.4, H.tx(T, .whirl_cut, .{}), 0.38, H.k3(hue, 1.1), 0.9);
    v.arc(p, r * 0.80, e.dir + 0.35, H.pi * 0.62, 0.20, hue, 1.3, 0.9);
    v.mark(.{ .p = p, .r = r * 1.05, .ry = 0, .dur = 0.5, .col = H.style.blade, .a = 0.5, .kind = .swirl, .rot = e.dir, .add = 0 });
    for (0..14) |i| v.emit(.{ .kind = .sliver, .n = 1, .p = H.at(p.add(H.Vec2.fromAngle(e.dir - H.pi * 0.8 + @as(f32, @floatFromInt(i)) * 0.12 + v.rnd() * 0.05).mul(r * (0.7 + 0.25 * v.rnd()))), 0.4 + 0.5 * v.rnd()), .dir = H.dir3(e.dir - H.pi * 0.8 + @as(f32, @floatFromInt(i)) * 0.12 + v.rnd() * 0.05 + H.pi / 2.0), .speed = .{ 5, 8 }, .spread = 0.05, .drag = 6, .life = .{ 0.14, 0.24 }, .s0 = 0.05, .col = H.k3(H.m3(hue, H.moon, 0.5), 1.6), .stretch = 0.05 });
    v.bump(p, 0.12);
}
fn trunk(v: *H.Vfx, b: H.Builder, p: H.Vec2, life: f32, dt: f32, seed: f32) void {
    const s = 0.40 + 0.05 * @sin(seed * 7.1);
    b.draw(.trunk, &.{H.Mat4.trs(H.at(p, 2.5 * s - 0.1), seed * 2.3, H.pi / 2.0 + 0.06 * @sin(seed * 3.7), .init(s, s * 1.15, s * 1.15))}, .{ .team = H.moon, .hue = hue, .glow = 1.0 * life, .fade = 1 - 0.78 * life });
    b.ring(p, 0.78, 0.05, H.m3(H.moon, hue, 0.35), 0.45 * life);
    b.decalX(p, 1.1, 1.1, H.moon, 0.35 * life, .glow, 0, 0, 0.05, 1, life, seed);
    v.emit(.{ .kind = .glow, .n = v.rate(10 * life, dt), .p = H.at(p, 0.2), .jitter = 0.35, .flat = true, .up = 0.9, .drag = 0.8, .life = .{ 0.6, 1.2 }, .s0 = 0.06, .col = H.k3(H.moon, 1.4) });
    v.emit(.{ .kind = .smoke, .n = v.rate(3 * life, dt), .p = H.at(p, 0.1), .jitter = 0.5, .flat = true, .up = 0.2, .drag = 2, .life = .{ 0.8, 1.4 }, .s0 = 0.4, .s1 = 1.0, .col = H.k3(H.style.mist, 0.8), .alpha = 0.18, .add = 0 });
    b.light(H.at(p, 1.6), H.k3(H.m3(H.moon, hue, 0.35), 0.9 * life), 3.2);
}
fn crumble(v: *H.Vfx, p: H.Vec2) void {
    for (0..5) |i| {
        const h = 0.2 + @as(f32, @floatFromInt(i)) * 0.45;
        v.emit(.{ .kind = .smoke, .n = 2, .p = H.at(p, h), .jitter = 0.18, .up = 0.6 + 0.2 * h, .drag = 1.6, .life = .{ 0.35 + 0.08 * h, 0.60 + 0.08 * h }, .s0 = 0.22, .s1 = 0.62, .col = H.k3(H.style.ash, 0.9), .alpha = 0.32, .add = 0 });
        v.emit(.{ .kind = .glow, .n = 4, .p = H.at(p, h), .jitter = 0.2, .up = 1.2, .drag = 1, .life = .{ 0.22, 0.48 }, .s0 = 0.05, .col = H.k3(H.moon, 1.6) });
        v.emit(.{ .kind = .glow, .n = 2, .p = H.at(p, h), .jitter = 0.25, .up = 0.5, .grav = 0.6, .drag = 1.2, .life = .{ 0.6, 1.1 }, .s0 = 0.16, .col = H.k3(H.style.ash, 1.1), .alpha = 1, .add = 0, .spin = 4, .tex = if (i % 2 == 0) H.tx(T, .flake, .{ .erode = 0.4 }) else H.tx(T, .leaf, .{ .erode = 0.4 }) });
    }
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    _ = g;
    const p = H.wm(k.p);
    const to = H.wm(k.to);
    switch (k.tag) {
        .plant => H.slam(v, to, .{ .stamp0 = .{ 1.6, 1.6, v.rnd() * 6, H.tx(T, .grove, .{}), 1.4, H.m3(H.moon, hue, 0.7), 0.6, 0.08 }, .mist = .{ 0.6, 6, 1.5 }, .motes = .{ 0.1, 14, 0.5, H.moon, 3.0 }, .flash = .{ 1.4, 1.1, H.moon, 0.18 } }),
        .perch => {
            const d = to.sub(p).norm();
            v.halo(H.at(p, 0.9), 0.9, H.k3(hue, 1.2), H.data.ash.grove_perch[@min(k.seg, 2)]);
            v.emit(.{ .kind = .spark, .n = 10 + 8 * @as(usize, k.seg), .p = H.at(p.sub(d.mul(0.5)), 0.9), .jitter = 0.5, .dir = H.dir3(d.angle() + H.pi), .speed = .{ -3, -5 }, .spread = 0.3, .drag = 0.5, .life = .{ 0.18, 0.26 }, .s0 = 0.04, .col = H.k3(hue, 2), .stretch = 0.05 });
        },
        .slash => {
            const l = to.dist(p);
            if (l < 0.05) return;
            const dir = to.sub(p).mul(1 / l);
            const seg: f32 = @floatFromInt(@min(k.seg, 2));
            H.lane(v, p, dir.angle(), l, .{ .lit_m = .{ H.mm(110) * (0.6 + 0.2 * seg), 0.24 + 0.06 * seg, hue, 0.8, .trail }, .cut0 = .{ 1.0, l, 0.09 + 0.05 * seg, H.k3(H.moon, 1.3 + 0.3 * seg), 0.15 + 0.03 * seg }, .stamp0 = .{ 0.5 + 0.15 * seg, H.tx(T, .grove_cut, .{}), 0.3 + 0.06 * seg, H.k3(hue, 1.1), 0.9 }, .sprite = .{ l, 1.0, H.tx(T, .hit, .{ .erode = 0.5 }), 0.6, 1.4 + 0.4 * seg, 0.16, H.k3(hue, 1.2), 1, 0.5 }, .flash = .{ l, 1.0, 0.9 + 0.6 * seg, hue, 0.12 + 0.04 * seg }, .light = .{ l, 1.2, H.k3(hue, 1.6 + seg), 5 + 2 * seg, 0.25 } });
            v.splinter(H.at(p.add(dir.mul(0.2)), 1.15), H.dir3(dir.angle() + 0.015), l * 0.9, (0.09 + 0.05 * seg) * 0.55, H.k3(hue, 1.6 + 0.4 * seg), 0.18 + 0.04 * seg, .cut);
            for (0..@intFromFloat(@min(40, l * (3 + seg)))) |_| v.emit(.{ .kind = .sliver, .n = 1, .p = H.at(p.add(dir.mul(l * v.rnd())).add(H.Vec2.init(-dir.y, dir.x).mul((v.rnd() - 0.5) * 1.6)), 0.4 + 1.1 * v.rnd()), .dir = H.dir3(dir.angle() + (v.rnd() - 0.5) * 0.4), .speed = .{ 4, 9 }, .spread = 0.08, .drag = 7, .life = .{ 0.12, 0.22 }, .s0 = 0.035, .col = H.k3(H.m3(H.moon, hue, v.rnd()), 1.8), .stretch = 0.06 });
            crumble(v, p);
            v.bump(to, if (k.seg >= 2) 0.35 else 0.10);
        },
        .vault => {
            H.lane(v, p, to.sub(p).angle(), to.dist(p), .{ .cut0 = .{ 0.9, to.dist(p), 0.05, H.k3(H.moon, 1.1), 0.18 }, .stamp0 = .{ 0.45, H.tx(T, .wind, .{}), 0.4, H.m3(H.moon, hue, 0.4), 0.7 } });
            H.slam(v, p, .{ .mist = .{ 0.4, 5, 1.2 }, .flash = .{ 1.0, 0.8, H.moon, 0.12 } });
            H.slam(v, to, .{ .emits = &.{ .{ .kind = .smoke, .n = 3, .p = .{ .y = 0.6 }, .jitter = 0.3, .up = 0.3, .drag = 2.5, .life = .{ 0.5, 0.8 }, .s0 = 0.35, .s1 = 0.9, .col = H.k3(H.style.ash, 0.9), .alpha = 0.4, .add = 0, .spin = 1, .tex = H.tx(T, .vault_dust, .{ .flow = 0.1 }) }, .{ .kind = .spark, .n = 12, .p = .{ .y = 0.5 }, .jitter = 0.3, .dir = .init(0, -1, 0), .speed = .{ 0.5, 2 }, .spread = 0.6, .grav = 6, .drag = 1, .life = .{ 0.3, 0.6 }, .s0 = 0.04, .col = H.k3(H.style.ash, 1.3) } } });
        },
        .launch => {
            v.fissure(p, to.sub(p).angle() + H.pi, 1.2, 0.35, 1.4, hue);
            H.slam(v, p, .{ .sprite = .{ 0.9, H.tx(T, .vault_burst, .{ .erode = 0.5 }), 0.5, 1.5, 0.2, H.k3(hue, 1.2), 1, 0.3 }, .mist = .{ 0.5, 6, 2.5 }, .flash = .{ 0.9, 1.0, hue, 0.12 }, .bump = 0.15 });
        },
        .ash_end => crumble(v, p),
        else => {},
    }
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: anytype, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    const k = &h.kit.ash;
    const tc = H.state.color(@intCast(team));
    const whet_on = if (g.w.get(e, .buffs)) |bf| bf.has(.whet) else false;

    if (st.clip) |c| if (st.nt >= 3 and H.inClips(c, &.{ &clips.attack_a, &clips.attack_b, &clips.w, &clips.q })) {
        const big = c == &clips.w or whet_on;
        const r_col = if (big) H.m3(hue, H.moon, 0.30) else H.m3(H.moon, hue, 0.45);
        if (H.envRibbon(v, b, swing_tex, &st.trail, st.nt, 22, if (c == &clips.q) st.clip_t else st.clip_t - c.hit, if (c == &clips.q) 0.04 else -0.10, if (c == &clips.q) 0.26 else 0.18, 14, 10, if (big) 0.38 else 0.26, 0.22, r_col, if (big) 1.35 else 1.0) > 0.01 and big) if (st.out) |o| v.emit(.{ .kind = .sliver, .n = v.rate(55, dt), .p = o.head, .dir = H.dir3(face + H.pi * 0.5), .speed = .{ 3, 6 }, .spread = 0.45, .drag = 5, .life = .{ 0.12, 0.22 }, .s0 = 0.035, .col = H.k3(r_col, 1.6), .stretch = 0.05 });
    };
    if (dash != null) H.ribbon(v, b, swing_tex, &st.trail, st.nt, 18, 0.24, 0.20, H.m3(H.moon, hue, 0.5), 1.1);
    const stack_f = @min(1.0, @as(f32, @floatFromInt(k.stacks)) / 100.0);
    if (stack_f > 0.05) if (st.out) |o| {
        v.emit(.{ .kind = .glow, .n = v.rate(4 + 14 * stack_f, dt), .p = o.grip.mul(1 - v.rnd()).add(o.head.mul(v.rnd())), .jitter = 0.05, .up = 0.4 + 0.3 * stack_f, .drag = 1.6, .life = .{ 0.25, 0.55 }, .s0 = 0.035 + 0.02 * stack_f, .col = H.k3(H.m3(H.style.ash, H.moon, 0.5), 0.9 + 0.4 * stack_f) });
        if (stack_f >= 0.45) v.part1(o.head, 0.14 + 0.10 * stack_f, H.k3(hue, 0.42 * stack_f));
    };
    switch (k.phase) {
        .none => {},
        .draw, .run => for ((if (k.phase == .run) k.seg else 0)..k.n) |i| {
            const q = H.wm(k.pts[i]);
            if (i > 0 or k.phase == .run) trunk(v, b, q, if (k.phase == .draw) H.std.math.clamp((H.data.ash.grove_draw - k.t) * 6, 0, 1) else 1, dt, @floatFromInt(i + 1));
            if (i + 1 < k.n) {
                const q1 = H.wm(k.pts[i + 1]);
                const live_leg = k.phase == .run and i == k.seg;
                H.stripCast(b, q, q1.sub(q).angle(), q1.dist(q), H.mm(H.data.hero(h.kind).abilities[3].radius), tc, if (live_leg) 0.42 else 0.24, if (live_leg) H.frac(k.t, H.data.ash.grove_perch[@min(k.seg, 2)]) else 0);
                v.line(b, H.at(q, 1.35), H.at(q1, 1.35), if (live_leg) 0.028 else 0.018, if (live_leg) hue else H.moon, if (live_leg) 0.72 else 0.32);
            }
        },
        .vault => if (k.t > 0) {
            const f = H.frac(k.t, H.data.ash.vault_perch);
            H.stripCast(b, p, H.kits.ash.vaultDir(k, p.mul(H.map.unit_per_m)).angle(), H.mm(H.data.ash.vault_dist), 0.45, tc, 0.18 + 0.3 * f, f);
            b.decalX(p, 1.2, 1.2, tc, 0.35, .cone, k.normal.angle(), H.data.ash.vault_cone, 0.05, 0, f, 0);
            b.light(H.at(p, 1), H.k3(hue, 1.2 * f), 4);
        },
    }
    if (dash) |d| {
        b.decalX(p.add(H.Vec2.fromAngle(d + H.pi).mul(1.4)), 2.0, 0.55, hue, 0.85, .trail, d, 0, 0.6, 1, 0, 1);
        v.emit(.{ .kind = .glow, .n = v.rate(70, dt), .p = H.at(p, 1.0), .jitter = 0.25, .dir = H.dir3(d + H.pi), .speed = .{ 1, 3 }, .spread = 0.2, .drag = 3, .life = .{ 0.18, 0.35 }, .s0 = 0.09, .s1 = 0.02, .col = H.k3(H.moon, 1.3) });
        v.emit(.{ .kind = .sliver, .n = v.rate(40, dt), .p = H.at(p, 1.0), .jitter = 0.35, .dir = H.dir3(d), .speed = .{ 2, 4 }, .spread = 0.1, .drag = 5, .life = .{ 0.10, 0.18 }, .s0 = 0.03, .col = H.k3(hue, 1.8), .stretch = 0.08 });
    }
    if (whet_on) if (st.out) |o| {
        v.line(b, o.grip, o.head, 0.032, hue, 0.85);
        v.emit(.{ .kind = .spark, .n = v.rate(18, dt), .p = o.head, .jitter = 0.08, .up = 0.4, .drag = 2, .life = .{ 0.14, 0.28 }, .s0 = 0.035, .col = H.k3(hue, 1.7), .col2 = H.moon });
    } else v.emit(.{ .kind = .glow, .n = v.rate(16, dt), .p = H.at(p.add(H.Vec2.fromAngle(face).mul(0.5)).add(H.Vec2.init(-H.Vec2.fromAngle(face).y, H.Vec2.fromAngle(face).x).mul(0.3)), 0.8), .jitter = 0.15, .up = 0.3, .drag = 2, .life = .{ 0.15, 0.3 }, .s0 = 0.05, .col = H.k3(hue, 1.6) });
}

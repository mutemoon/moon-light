const H = @import("recipes_hit.zig");
const clips = @import("clips_volibear.zig");
const hue = H.hueOf(.volibear);
const T = H.vfx.vt.volibear;
const swing_tex = H.tx(T, .swing, .{});
const e_r = H.mm(H.data.hero(.volibear).abilities[2].radius);

const flicker: H.vfx.Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.45, .s = 0.97 }, .{ .t = 0.05, .k = 0.45, .a = 0.6 }, .{ .t = 0.1, .k = 1.35, .a = 1, .s = 1 }, .{ .t = 0.17, .k = 0.55, .a = 0.7 }, .{ .t = 0.26, .k = 1.15, .a = 1 }, .{ .t = 0.5, .k = 0.75, .h = 0.4, .a = 0.8 }, .{ .t = 1, .k = 0.35, .h = 1, .a = 0, .s = 1.02 } } };
const aftershock: H.vfx.Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.4, .a = 0, .s = 0.92 }, .{ .t = 0.05, .k = 1.4, .a = 1, .s = 1 }, .{ .t = 0.25, .k = 0.75, .h = 0.3 }, .{ .t = 0.34, .k = 1.15, .h = 0.15 }, .{ .t = 0.45, .k = 0.65, .h = 0.5 }, .{ .t = 0.6, .k = 0.95, .h = 0.4 }, .{ .t = 0.72, .k = 0.5, .h = 0.8, .a = 0.8 }, .{ .t = 1, .k = 0.3, .h = 1, .a = 0 } } };
const strike_sys: H.vfx.sys.System = .{ .dur = 0.6, .beats = &.{
    .{ .col = .a, .what = .{ .shell = .{ .kind = .pillar, .c = .{}, .r = e_r * 0.42, .h = 7.5, .dur = 0.7, .col = hue, .a = 0.9, .tex = H.tx(T, .arc_cage, .{ .erode = 0.45, .flow = 1.4 }).masked(H.tx(T, .arc_web, .{}), .{ .scroll = .{ 0.2, -1.4 } }), .ramp = &flicker, .s0 = 0.85, .spin = 0.7, .wrap = 2, .rim = 1.1 } } },
    .{ .at = 0.02, .off = .{ .up = 1.4 }, .col = .c, .k = 1.1, .what = .{ .flash = .{ .r = 1.6, .dur = 0.22 } } },
    .{ .at = 0.04, .off = .{ .up = 1.8 }, .what = .{ .light = .{ .r = 6.2, .dur = 0.38 } } },
    .{ .at = 0.38, .col = .a, .k = 0.8, .what = .{ .shell = .{ .kind = .pillar, .c = .{}, .r = e_r * 0.25, .h = 6, .dur = 0.35, .col = hue, .a = 0.7, .tex = H.tx(T, .arc_cage, .{ .erode = 0.5, .flow = 2 }).masked(H.tx(T, .arc_web, .{}), .{ .scroll = .{ -0.3, -1.8 } }), .ramp = &flicker, .s0 = 0.9, .spin = -0.9, .wrap = 2, .rim = 0.9 } } },
    .{ .at = 0.38, .col = .a, .what = .{ .shock = .{ .r = 2.2, .dur = 0.3 } } },
    .{ .at = 0.4, .off = .{ .up = 1.0 }, .what = .{ .light = .{ .r = 4.5, .dur = 0.25, .k = 1.8 } } },
} };
pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = H.wm(c.p);
    switch (c.a.style) {
        .volibear_q => v.flash(H.at(p, 1.0), 0.9, hue, 0.16),
        .volibear_w => v.flecks(H.at(p, 1.0), H.dir3(c.dir), 8, hue, 6.5),
        .volibear_e => v.flash(H.at(p, 1.6), 1.1, hue, 0.20),
        .volibear_r => v.flash(H.at(p, 1.5), 1.1, H.m3(hue, H.moon, 0.35), 0.18),
        else => {},
    }
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    _ = g;
    const p = H.wm(k.p);
    const to = H.wm(k.to);
    const ang = H.dirAng(p.sub(to), 0);
    switch (k.tag) {
        .volibear_w => {
            const enraged = k.seg >= 1;
            if (enraged) v.anims.get(k.src).play(&clips.w_bite);
            v.splinter(H.at(p, 1.0), H.dir3(ang + 0.45), if (enraged) 2.8 else 2.2, if (enraged) 0.22 else 0.16, H.k3(if (enraged) H.gold else hue, 1.6), 0.22, .cut);
            v.splinter(H.at(p, 1.0), H.dir3(ang - 0.45), if (enraged) 2.8 else 2.2, if (enraged) 0.22 else 0.16, H.k3(H.moon, 1.5), 0.22, .cut);
            v.flecks(H.at(p, 1.0), H.dir3(ang), if (enraged) 14 else 8, if (enraged) H.gold else hue, 7.5);
            if (enraged) {
                v.motes(H.at(to, 0.7), 10, 0.45, H.style.ui.good, 2.2);
                H.slam(v, p, .{ .stamp0 = .{ 0.75, 0.75, ang, H.tx(T, .bite_mark, .{}), 1.0, hue, 0.8, 0 }, .flash = .{ 1.0, 1.3, H.gold, 0.20 }, .bump = 0.22 });
            }
        },
        .volibear_e => if (k.seg == 0) v.motes(H.at(p, 0.4), 10, 1.2, hue, 2.8) else {
            v.splinter(H.at(p, 0.0), .init(0, 1, 0), 9.5, 0.34, H.k3(H.m3(H.moon, hue, 0.5), 1.6), 0.22, .cut);
            v.splinter(H.at(p, 0.0), H.Vec3.init(0.06, 1, -0.04).norm(), 9.0, 0.22, H.k3(hue, 1.8), 0.26, .cut);
            v.play(&strike_sys, .{ .p = p, .pal = .{ hue, H.gold, H.moon, H.style.ink } });
            for (0..3) |i| v.emit(.{ .kind = .spark, .n = 1, .p = H.at(p.add(H.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * 2.1 + v.rnd()).mul(e_r * 0.5)), 4.5), .dir = .init(0, -1, 0), .speed = .{ 30, 30 }, .spread = 0, .drag = 0, .life = .{ 0.16, 0.2 }, .s0 = 0.9, .s1 = 0.7, .col = H.k3(hue, 1.2), .col2 = H.vfx.cool(hue), .stretch = 0.15, .tex = H.tx(T, .bolt_fork, .{ .erode = 0.4 }), .ramp = &flicker });
            H.slam(v, p, .{ .swirl = .{ e_r * 0.96, 1.0, 0.50, 0.07 }, .s0 = .{ e_r, 0.40, hue }, .stamp0 = .{ e_r * 1.02, e_r * 1.02, 0, H.tx(T, .strike_ring, .{ .erode = -0.3 }), 0.5, H.k3(hue, 1.1), 0.9, -0.2 }, .stampR = .{ e_r, e_r, v.rnd() * 6, H.tx(T, .strike_zone, .{}).masked(H.tx(T, .arc_web, .{}), .{ .scroll = .{ 0.35, -0.25 }, .scale = 1.4 }), 1.2, hue, H.vfx.cool(hue), 0.85, 0.06, &flicker }, .fiss = .{ 6, 0, e_r * 0.90, 0.36, 1.2, hue, H.moon }, .flecks = .{ 0.8, 18, hue, 9.0 }, .emits = &.{.{ .kind = .smoke, .n = 6, .p = .{ .y = 5.0 }, .jitter = 1.5, .flat = true, .drag = 1, .life = .{ 0.8, 1.2 }, .s0 = 1.2, .s1 = 2.0, .col = H.k3(H.style.ink, 1.4), .alpha = 0.45, .add = 0, .spin = 0.5, .tex = H.tx(T, .cloud, .{ .flow = 0.1 }) }}, .bump = 0.26 });
        },
        .volibear_r => {
            const dmg_r = H.mm(H.data.hero(.volibear).abilities[3].radius);
            const rr = H.mm(H.data.volibear.r_tower_r);
            H.slam(v, p, .{ .swirl = .{ dmg_r * 0.95, 1.2, 0.56, 0.07 }, .s0 = .{ dmg_r, 0.44, H.moon }, .s1 = .{ rr, 0.55, hue }, .stampR = .{ dmg_r * 1.05, dmg_r * 1.05, v.rnd() * 6, H.tx(T, .crash_crack, .{}).masked(H.tx(T, .arc_web, .{}), .{ .scroll = .{ -0.3, 0.3 }, .scale = 1.6 }), 1.7, hue, H.vfx.cool(hue), 0.9, 0, &aftershock }, .shell = .{ .kind = .dome, .c = H.at(p, 0), .r = dmg_r * 0.95, .h = dmg_r * 0.65, .dur = 0.75, .col = hue, .col2 = H.vfx.cool(hue), .a = 0.8, .tex = H.tx(T, .arc_cage, .{ .erode = 0.6, .flow = -1 }), .ramp = &aftershock, .s0 = 0.25, .spin = -0.3, .wrap = 3, .rim = 1.3, .seed = v.rnd() }, .sprite = .{ 1.3, H.tx(T, .crash, .{ .erode = 0.5 }), 1.4, 4.0, 0.32, H.k3(hue, 1.15), 1, 0.15 }, .fiss = .{ 6, 0.2, dmg_r * 0.95, 0.45, 1.3, hue, H.moon }, .tiles0 = .{ 2.2, 0, H.pi, 10, H.style.slate, 0.40, 0.9, 0.03 }, .flash = .{ 1.5, 1.2, hue, 0.20 }, .light = .{ 2.0, H.k3(hue, 1.7), rr + 2.5, 0.42 }, .emits = &.{.{ .kind = .smoke, .n = 8, .p = .{ .y = 0.4 }, .jitter = 0.6, .dir = .init(1, 0, 0), .speed = .{ 3, 6 }, .spread = 1, .up = 0.3, .drag = 3, .life = .{ 0.6, 1.0 }, .s0 = 0.6, .s1 = 1.5, .col = H.k3(H.style.clay, 0.8), .alpha = 0.45, .add = 0, .spin = 1, .tex = H.tx(T, .rush_dust, .{ .flow = 0.1 }) }}, .bump = 0.38 });
        },
        else => {},
    }
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: *const H.game.comp.Hero, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = .{ e, face, dash };
    const sk_t = &h.kit.volibear;
    if (st.clip) |c| if (H.swingWin(c, st.clip_t, 0.28, 0.16)) {
        const wide = H.inClips(c, &.{ &clips.w, &clips.w_bite, &clips.r });
        H.ribbons(v, b, st, swing_tex, wide or c == &clips.attack_a, wide or c == &clips.attack_b, 22, if (wide) 0.40 else 0.28, 0.24, hue, H.m3(hue, H.moon, 0.40), 1.35);
    };
    if (sk_t.q_t > 0) {
        H.hands(v, b, st.out, 0.036, hue, 0.90, H.moon, 0.85);
        H.ribbons(v, b, st, swing_tex, true, true, 16, 0.24, 0.20, hue, H.m3(hue, H.moon, 0.4), 1.0);
        v.motes(H.at(p, 0.8), v.rate(14, dt), 0.7, hue, 2.2);
    }
    if (sk_t.w_mark_t > 0) if (H.visPos(v, g, sk_t.w_mark_dst, true)) |tp| {
        b.ring(tp, 1.15, 0.11, H.style.ink, 0.65);
        b.ring(tp, 1.15, 0.09, hue, 0.78 + 0.14 * (0.5 + 0.5 * @sin(v.time * 8.0)));
        const cy = H.topY(g, sk_t.w_mark_dst, 0.55);
        const dx = 0.42 * H.state.turnSign();
        const dy = dx * 0.45;
        H.dualLine(v, b, H.at(tp.add(.{ .x = -dx, .y = -dy }), cy - 0.42), H.at(tp.add(.{ .x = dx, .y = dy }), cy + 0.42), 0.08, hue, 0.96, 0.032, H.moon, 1.0);
        H.dualLine(v, b, H.at(tp.add(.{ .x = dx, .y = -dy }), cy - 0.42), H.at(tp.add(.{ .x = -dx, .y = dy }), cy + 0.42), 0.08, hue, 0.96, 0.032, H.moon, 1.0);
        v.part1(H.at(tp, cy), 0.38, H.k3(hue, 1.8));
    };
    if (sk_t.e_t > 0) {
        const ep = H.wm(sk_t.e_p);
        const f = H.frac(sk_t.e_t, H.data.volibear.e_delay);
        b.ring(ep, e_r, 0.10, H.state.color(@intCast(team)), 0.80);
        b.decalX(ep, e_r, e_r, H.moon, 0.45 + 0.45 * f, .dial, 0, f, 0.07, 1, f, 1);
        v.line(b, H.at(ep, 6.5), H.at(ep, 0.2), 0.02 + 0.04 * f, H.moon, 0.35 + 0.50 * f);
    }
    if (sk_t.r_t > 0) {
        b.ring(p, 1.5, 0.11, hue, 0.75);
        H.hands(v, b, st.out, 0.04, H.moon, 0.88, H.moon, 0.88);
        v.motes(H.at(p, 1.2), v.rate(14, dt), 1.1, hue, 2.0);
    }
    var tq = g.w.query(&.{ .tower, .unit, .pos });
    while (tq.next()) |row| if (row.get(.tower).disabled > 0) {
        const tp = H.wm(row.get(.pos).p);
        if (v.visible(tp)) {
            b.ring(tp, 1.6, 0.10, hue, 0.75);
            v.line(b, H.at(tp.add(.{ .x = 0.4, .y = 0 }), 0.2), H.at(tp.add(.{ .x = -0.3, .y = 0.3 }), 2.2), 0.032, hue, 0.85);
            v.line(b, H.at(tp.add(.{ .x = -0.3, .y = 0.3 }), 2.2), H.at(tp.add(.{ .x = 0.2, .y = -0.3 }), 4.1), 0.032, H.moon, 0.88);
            v.motes(H.at(tp, 3.2), v.rate(10, dt), 0.9, hue, 2.5);
        }
    };
}
pub fn hit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    _ = crit;
    H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, 1, .{ .cut = .{ 0.3, 0.5, 1.9, 0.18, H.k3(if (st == .volibear_r) H.m3(H.moon, hue, 0.5) else hue, 1.7), 0.18, 0 }, .flecks = .{ 7, 0, hue, 7.5, 0 }, .sprite = .{ if (st == .volibear_q) H.tx(T, .strike, .{ .erode = 0.5 }) else H.tx(T, .hit, .{ .erode = 0.5 }), 0.5, 1.3, 0.2, H.k3(hue, 1.15), 1, 0 } });
}

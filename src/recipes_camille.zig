const H = @import("recipes_hit.zig");
const clips = @import("clips_camille.zig");
const hue = H.hueOf(.camille);
const T = H.vfx.vt.camille;
const swing_tex = H.tx(T, .swing, .{});

pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    if (c.a.style == .camille_e) v.splinter(H.at(H.wm(c.p), 1.0), H.dir3(c.dir), 4.2, 0.08, H.k3(H.moon, 1.5), 0.16, .cut) else if (c.a.style == .camille_r) {
        v.splinter(H.at(H.wm(c.p), 0.9), .init(0, 1, 0), 2.8, 0.14, H.k3(hue, 1.6), 0.22, .cut);
        v.flash(H.at(H.wm(c.p), 1.3), 1.3, hue, 0.22);
    }
}
pub fn release(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    if (c.a.style != .camille_w) return;
    const p = H.wm(c.p);
    const rr = H.mm(c.a.range);
    const arc_half = @max(c.a.radius - 0.05, 0.1);
    H.cone(v, p, c.dir, rr, .{ .half = c.a.radius, .d0 = 0.65, .a0 = 0.44, .c1 = H.m3(hue, H.moon, 0.50), .d1 = 0.34, .a1 = 0.92, .s1 = H.data.camille.w_inner_r / c.a.range, .arc0 = .{ rr, arc_half, 0.26, H.k3(hue, 1.5), 0.85, 0.90 }, .arc1 = .{ rr * 0.88, arc_half, 0.16, H.moon, 1.15, 0.70 }, .arc2 = .{ H.mm(H.data.camille.w_inner_r), arc_half, 0.20, H.style.slate, 0.40, 0.40 }, .light = .{ rr * 0.6, 0.9, H.k3(hue, 1.9), 5.0, 0.28 }, .bump = 0.16 });
    for (0..7) |i| v.emit(.{ .kind = .sliver, .n = 2, .p = H.at(p.add(H.Vec2.fromAngle(c.dir + (@as(f32, @floatFromInt(i)) / 3.0 - 1.0) * arc_half * 0.85).mul(rr * (0.65 + 0.28 * v.rnd()))), 0.75), .jitter = 0.15, .dir = H.dir3(c.dir + H.pi * 0.5), .speed = .{ 4, 8 }, .drag = 6, .life = .{ 0.16, 0.26 }, .s0 = 0.045, .col = H.k3(hue, 1.7), .col2 = H.moon, .stretch = 0.06 });
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    const p = H.wm(k.p);
    const to = H.wm(k.to);
    const d = to.sub(p);
    const ang = H.dirAng(d, 0);
    switch (k.tag) {
        .camille_q => if (k.seg == 1) {
            v.splinter(H.at(p, 1.0), H.dir3(ang), 2.2, 0.14, H.k3(hue, 1.5), 0.18, .cut);
            v.sprite(H.at(p.add(H.Vec2.fromAngle(ang).mul(1.2)), 1.0), H.tx(T, .snip, .{ .erode = 0.5 }), 0.6, 1.5, 0.18, H.k3(hue, 1.15), 1, 0);
            H.slam(v, p, .{ .flecks = .{ 1.0, 6, H.moon, 6.0 }, .flash = .{ 1.0, 0.9, hue, 0.14 } });
        } else {
            v.anims.get(k.src).play(&clips.q2);
            if (k.seg >= 3) {
                for ([_]f32{ 0.55, -0.55 }, 0..) |da, si| {
                    v.splinter(H.at(p, 1.0), H.dir3(ang + da), 2.8, 0.18, H.k3(if (si == 0) H.moon else H.gold, if (si == 0) 1.7 else 1.6), 0.24, .cut);
                    v.stamp(p.add(H.Vec2.fromAngle(ang + da).mul(1.4)), 1.5, 0.5, ang + da, H.tx(T, .snip_true, .{}), 0.35, H.k3(H.m3(H.gold, H.moon, 0.3), 1.05), 1.0, 0);
                }
                H.slam(v, p, .{ .flash = .{ 1.0, 1.35, H.m3(H.moon, H.gold, 0.5), 0.20 }, .light = .{ 1.1, H.k3(H.gold, 2.2), 5.0, 0.30 }, .emits = &.{.{ .kind = .star, .n = 8, .p = .{ .y = 1.05 }, .jitter = 0.35, .up = 1.4, .drag = 2.2, .life = .{ 0.25, 0.45 }, .s0 = 0.16, .col = H.k3(H.gold, 1.7), .col2 = H.moon }}, .bump = 0.24 });
            } else {
                v.splinter(H.at(p, 1.0), H.dir3(ang), 2.4, 0.16, H.k3(hue, 1.5), 0.20, .cut);
                v.sprite(H.at(p.add(H.Vec2.fromAngle(ang).mul(1.1)), 1.0), H.tx(T, .snip, .{ .erode = 0.5 }), 0.6, 1.4, 0.18, H.k3(hue, 1.15), 1, 0);
                H.slam(v, p, .{ .flecks = .{ 1.0, 6, hue, 6.0 }, .flash = .{ 1.0, 1.0, hue, 0.16 } });
            }
        },
        .camille_hook => if (k.seg == 0) {
            if (d.len() > 0.05) {
                v.splinter(H.at(p, 1.0), H.dir3(ang), d.len(), 0.10, H.k3(H.moon, 1.5), 0.20, .cut);
                v.stamp(p.lerp(to, 0.5), d.len() * 0.5, 0.3, ang, H.tx(T, .rope, .{}), 0.35, H.m3(hue, H.moon, 0.35), 0.9, 0);
            }
            H.slam(v, to, .{ .sprite = .{ 1.1, H.tx(T, .rope_hook, .{ .erode = 0.5 }), 0.5, 1.2, 0.2, H.k3(hue, 1.15), 1, 0.3 }, .flash = .{ 1.1, 1.1, H.m3(H.moon, hue, 0.5), 0.18 } });
        } else if (k.seg == 1) {
            v.anims.get(k.src).play(&clips.e_dive);
            if (d.len() > 0.05) H.lane(v, p, ang, d.len(), .{ .lit_m = .{ 0.35, 0.28, hue, 0.72, .trail }, .cut0 = .{ 1.0, d.len(), 0.14, H.k3(hue, 1.7), 0.26 } });
            H.slam(v, p, .{ .mist = .{ 0.4, 6, 2.5 }, .emits = &.{.{ .kind = .smoke, .n = 3, .p = .{ .y = 0.5 }, .jitter = 0.3, .up = 0.4, .drag = 2.5, .life = .{ 0.4, 0.7 }, .s0 = 0.4, .s1 = 1.0, .col = H.k3(H.style.mist, 0.8), .alpha = 0.4, .add = 0, .spin = 1, .tex = H.tx(T, .bounce, .{ .erode = 0.5 }) }} });
        } else {
            v.splinter(H.at(p, 1.0), H.dir3(if (g.w.get(k.src, .pos)) |ps| ps.face else 0), 2.4, 0.16, H.k3(hue, 1.6), 0.20, .cut);
            H.slam(v, p, .{ .flecks = .{ 1.0, 10, H.moon, 7.0 }, .flash = .{ 1.0, 1.2, H.m3(H.moon, hue, 0.5), 0.18 }, .emits = &.{.{ .kind = .star, .n = 6, .p = .{ .y = 1.0 }, .jitter = 0.25, .up = 1.0, .drag = 2.5, .life = .{ 0.2, 0.4 }, .s0 = 0.14, .col = H.k3(hue, 1.6), .col2 = H.moon }}, .bump = 0.22 });
        },
        .camille_cage => H.slam(v, p, .{ .swirl = .{ H.mm(H.data.camille.r_arena_r) * 0.96, 1.2, 0.42, 0.07 }, .s0 = .{ H.mm(H.data.camille.r_arena_r), 0.50, hue }, .dial = .{ H.mm(H.data.camille.r_arena_r), 0.95, hue, 1 }, .stamp0 = .{ H.mm(H.data.camille.r_arena_r), H.mm(H.data.camille.r_arena_r), 0, H.tx(T, .cell, .{}), 1.4, hue, 0.8, 0.05 }, .stamp1 = .{ H.mm(H.data.camille.r_arena_r) * 0.98, H.mm(H.data.camille.r_arena_r) * 0.98, v.rnd() * 6, H.tx(T, .cell_threads, .{ .erode = -0.4 }), 1.2, H.m3(hue, H.moon, 0.35), 0.6, 0 }, .teeth = .{ H.mm(H.data.camille.r_arena_r), 12, H.m3(hue, H.moon, 0.4), 0.24, 0.9, 0.1 }, .light = .{ 1.6, H.k3(hue, 2.3), H.mm(H.data.camille.r_arena_r) + 2.8, 0.42 }, .bump = 0.30 }),
        else => {},
    }
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: *const H.game.comp.Hero, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = .{ g, e };
    const ck = &h.kit.camille;
    const tc = H.state.color(@intCast(team));
    const a1 = &H.data.hero(.camille).abilities[1];
    const emp_q = ck.q_stage == 2 and ck.q_elapsed >= H.data.camille.q_true_delay;
    if (st.clip) |c| if (H.swingWin(c, st.clip_t, 0.26, 0.16) and H.inClips(c, &.{ &clips.attack_a, &clips.attack_b, &clips.q, &clips.q2, &clips.w, &clips.e_dive })) H.ribbon(v, b, swing_tex, &st.trail_l, st.nt_l, 22, if (c == &clips.w or c == &clips.q2 or c == &clips.e_dive) 0.38 else 0.26, 0.24, if (emp_q) H.m3(H.moon, H.gold, 0.40) else H.m3(hue, H.moon, 0.40), 1.3);
    if (dash != null) H.ribbon(v, b, swing_tex, &st.trail_l, st.nt_l, 18, 0.30, 0.20, H.m3(hue, H.moon, 0.45), 1.2);
    if (h.cast.slot == 1) {
        const f = H.castFrac(h, 1);
        const wr = H.mm(a1.range);
        b.decalX(p, wr, wr, H.style.ink, 0.24, .cone, face, a1.radius, 0.048, 0, f, 0);
        H.decal2(b, p, wr, wr, face, a1.radius, .arc_band, H.style.ink, 0.50 + 0.16 * f, 0.052, 0, H.m3(hue, H.moon, 0.55), 0.65 + 0.30 * f, 0.066, f, H.data.camille.w_inner_r / a1.range);
    }
    if (ck.q_win > 0) {
        if (ck.q_stage == 2 and !emp_q) {
            const qf = H.std.math.clamp(ck.q_elapsed / H.data.camille.q_true_delay, 0, 1);
            b.ring(p, 1.5 - 0.65 * qf, 0.07, hue, 0.55 + 0.25 * qf);
        } else if (emp_q) {
            b.ring(p, 1.05, 0.10, H.m3(H.moon, H.gold, 0.45), 0.90);
            v.emit(.{ .kind = .spark, .n = v.rate(14, dt), .p = H.at(p, 0.5), .jitter = 0.28, .up = 1.0, .life = .{ 0.15, 0.28 }, .s0 = 0.04, .col = H.k3(H.gold, 1.6), .col2 = H.moon });
        } else b.ring(p, 0.95, 0.07, hue, 0.65);
    }
    if (ck.e_wall_t > 0) {
        const wp = H.wm(ck.e_aim);
        v.line(b, H.at(p, 1.0), H.at(wp, 0.9), 0.032, H.moon, 0.85);
        if (wp.dist(p) > 0.1) H.stripCast(b, p, wp.sub(p).angle(), wp.dist(p), 0.55, tc, 0.38, H.frac(ck.e_wall_t, H.data.camille.e_wall_hold));
        b.ring(wp, 0.55, 0.08, hue, 0.85);
    }
    if (ck.r_arena_t > 0) H.arenaLive(v, b, H.wm(ck.r_center), H.mm(H.data.camille.r_arena_r), dt, .{ .ring = .{ 0.12, hue, 0.80 }, .dial = .{ H.m3(hue, H.moon, 0.35), 0.32, v.time * 0.7 }, .col = .{ 6, 0, 0.1, 2.2, 0.036, H.moon, 0.85 }, .rim0 = .{ 1.9, 0.024, hue, 0.72 }, .rim1 = .{ 0.85, 0.018, H.moon, 0.48 }, .motes = .{ 0.3, 14, 0.85, hue, 2.4 } });
}
pub fn hit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    _ = crit;
    const col = if (st == .camille_q or st == .camille_r) H.m3(hue, H.moon, 0.5) else hue;
    H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, 1, .{ .cut = .{ 0.9, 0.5, 2.0, 0.16, H.k3(col, 1.6), 0.20, 0 }, .flash = .{ 0.9, col, 0.15 }, .flecks = .{ 6, 0, col, 7.0, 0 }, .sprite = if (st == .camille_q) .{ H.tx(T, .snip_true, .{ .erode = 0.5 }), 0.6, 1.4, 0.18, H.k3(col, 1.1), 1, 0 } else null });
}

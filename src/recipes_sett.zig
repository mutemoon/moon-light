const H = @import("recipes_hit.zig");
const clips = @import("clips_sett.zig");
const hue = H.hueOf(.sett);
const T = H.vfx.vt.sett;
pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    if (c.a.style == .sett_r) v.flash(H.at(H.wm(c.p), 1.1), 1.3, hue, 0.20);
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    _ = g;
    const p = H.wm(k.p);
    switch (k.tag) {
        .sett_w => {
            const gf = @as(f32, @floatFromInt(k.seg)) / 100.0;
            const len = H.mm(H.data.hero(.sett).abilities[1].range);
            const hw = H.mm(H.data.hero(.sett).abilities[1].radius);
            const cw = H.mm(H.data.sett.w_center_w);
            const ang = k.to.angle();
            H.lane(v, p, ang, len, .{ .ink_m = .{ hw, 0.80, 0.50, .strip }, .lit_m = .{ cw, 0.34, H.gold, 0.85, .trail }, .cut0 = .{ 1.0, len, 0.24 + 0.16 * gf, H.k3(H.moon, 1.7), 0.25 }, .cut1 = .{ 1.0, len * 0.94, 0.14 + 0.12 * gf, H.k3(H.gold, 1.7), 0.22 }, .tiles = .{ len * 0.45, 1.5, 0.5, 8, H.style.clay, 0.38, 0.85, 0.02 }, .stamp0 = .{ hw * 1.2, H.tx(T, .blast, .{}), 0.45, H.k3(hue, 1.05), 1.0 }, .stamp1 = .{ cw * 1.4, H.tx(T, .blast_axis, .{}), 0.4, H.k3(H.gold, 1.1), 1.0 }, .sprite = .{ 1.2, 1.0, H.tx(T, .hit, .{ .erode = 0.5 }), 0.5, 1.4, 0.2, H.k3(hue, 1.15), 1, 0.2 }, .flecks = .{ 0, 1.0, 0, 16, H.gold, 9.0 }, .flash = .{ 1.2, 1.0, 1.5, hue, 0.20 }, .light = .{ len * 0.5, 1.2, H.k3(hue, 2.2), 7.0, 0.35 }, .bump = 0.24 + 0.16 * gf });
            for ([_]f32{ -0.22, 0.22 }) |da| v.fissure(p.add(k.to.norm().mul(0.8)), ang + da, len * 0.85, 0.38, 1.2, hue);
        },
        .sett_e => {
            const reach = H.mm(H.data.hero(.sett).abilities[2].range);
            const ang = k.to.angle();
            const dir = k.to.norm();
            const ccol = H.k3(if (k.seg >= 1) H.gold else hue, 1.6);
            v.stamp(p, reach, H.mm(H.data.hero(.sett).abilities[2].radius), ang, H.tx(T, .clamp, .{}), 0.4, H.k3(hue, 1.05), 0.95, 0);
            v.splinter(H.at(p.add(dir.mul(reach)), 1.0), H.dir3(ang + H.pi), reach, 0.20, ccol, 0.22, .cut);
            v.splinter(H.at(p.sub(dir.mul(reach)), 1.0), H.dir3(ang), reach, 0.20, ccol, 0.22, .cut);
            if (k.seg >= 1) {
                v.fissure(p, ang + H.pi * 0.5, 2.4, 0.36, 1.0, H.gold);
                H.slam(v, p, .{ .sprite = .{ 1.1, H.tx(T, .clamp_stun, .{ .erode = 0.5 }), 0.8, 2.2, 0.3, H.k3(H.gold, 1.15), 1, 0.3 }, .flash = .{ 1.0, 1.5, H.gold, 0.20 }, .emits = &.{.{ .kind = .star, .n = 8, .p = .{ .y = 1.05 }, .jitter = 0.35, .up = 1.4, .drag = 2.2, .life = .{ 0.25, 0.45 }, .s0 = 0.16, .col = H.k3(H.gold, 1.7), .col2 = H.moon }}, .bump = 0.26 });
            } else H.slam(v, p, .{ .flecks = .{ 1.0, 12, hue, 7.5 }, .flash = .{ 1.0, 1.2, hue, 0.18 } });
        },
        .sett_r => H.slam(v, p, .{ .swirl = .{ H.mm(H.data.hero(.sett).abilities[3].radius) * 0.96, 1.2, 0.52, 0.07 }, .s0 = .{ H.mm(H.data.hero(.sett).abilities[3].radius), 0.50, hue }, .s1 = .{ H.mm(H.data.hero(.sett).abilities[3].radius) * 0.55, 0.36, H.gold }, .stamp0 = .{ H.mm(H.data.hero(.sett).abilities[3].radius) * 1.05, H.mm(H.data.hero(.sett).abilities[3].radius) * 1.05, v.rnd() * 6, H.tx(T, .slam, .{}), 1.5, hue, 0.9, 0 }, .stamp1 = .{ H.mm(H.data.hero(.sett).abilities[3].radius) * 0.9, H.mm(H.data.hero(.sett).abilities[3].radius) * 0.9, 0, H.tx(T, .slam_ring, .{ .erode = -0.3 }), 0.5, H.k3(H.m3(hue, H.gold, 0.35), 1.1), 0.9, 0.1 }, .fiss = .{ 7, 0, H.mm(H.data.hero(.sett).abilities[3].radius) * 1.15, 0.45, 1.4, hue, H.gold }, .tiles0 = .{ H.mm(H.data.hero(.sett).abilities[3].radius) * 0.55, 0, H.pi, 10, H.style.slate, 0.40, 0.95, 0.02 }, .tiles1 = .{ H.mm(H.data.hero(.sett).abilities[3].radius) * 0.85, 0, H.pi, 10, H.style.clay, 0.38, 0.95, 0.05 }, .shards0 = .{ H.mm(H.data.hero(.sett).abilities[3].radius) * 0.5, 12, H.style.clay, 5.5, 0.20 }, .flash = .{ 1.2, 1.7, H.m3(hue, H.gold, 0.35), 0.24 }, .light = .{ 1.4, H.k3(hue, 2.5), H.mm(H.data.hero(.sett).abilities[3].radius) + 3.0, 0.45 }, .emits = &.{.{ .kind = .glow, .n = 12, .p = .{ .y = 0.8 }, .jitter = 0.6, .up = 3, .speed = .{ 3, 7 }, .grav = 9, .drag = 1, .life = .{ 0.6, 1.0 }, .s0 = 0.3, .col = H.k3(H.style.clay, 1.1), .alpha = 1, .add = 0, .spin = 6, .tex = H.tx(T, .clay, .{ .erode = 0.3 }) }}, .bump = 0.42 }),
        else => {},
    }
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: *const H.game.comp.Hero, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = dash;
    const bk = &h.kit.sett;
    const tc = H.state.color(@intCast(team));
    const def = H.data.hero(h.kind);
    const frac = H.std.math.clamp(bk.grit / @max((if (g.w.get(e, .health)) |hp| hp.max else 1000.0) * H.data.sett.grit_cap_pct, 1.0), 0, 1);
    if (st.clip) |c| if (H.swingWin(c, st.clip_t, 0.26, 0.16)) H.ribbons(v, b, st, H.tx(T, .swing, .{}), c == &clips.w or H.inClips(c, &.{ &clips.attack_b, &clips.q, &clips.e, &clips.r }), H.inClips(c, &.{ &clips.attack_a, &clips.q, &clips.e, &clips.r }), 22, if (c == &clips.w) 0.50 else 0.32, 0.24, if (c == &clips.w) H.m3(H.gold, H.moon, 0.35) else hue, H.m3(hue, H.gold, 0.3), if (c == &clips.w) 1.5 else 1.25);
    if (h.cast.slot == 1) {
        const f = H.castFrac(h, 1);
        const len = H.mm(def.abilities[1].range);
        H.decal2(b, p.add(H.Vec2.fromAngle(face).mul(len * 0.5)), len * 0.5, H.mm(def.abilities[1].radius), face, 0, .strip, tc, 0.20 + 0.24 * f, 0.05, 0, H.m3(H.moon, H.gold, 0.40), 0.38 + 0.42 * f, 0.06, f, 0);
        if (st.out) |o| v.part1(o.head, 0.35 + 0.65 * f, H.k3(H.gold, 1.3 * f));
    } else if (h.cast.slot == 2) {
        const f = H.castFrac(h, 2);
        H.stripCast(b, p, face, H.mm(def.abilities[2].range), H.mm(def.abilities[2].radius), tc, 0.22 + 0.24 * f, f);
        H.stripCast(b, p, face + H.pi, H.mm(def.abilities[2].range), H.mm(def.abilities[2].radius), tc, 0.22 + 0.24 * f, f);
    }
    if (frac > 0.20) {
        b.ring(p, 0.95 + frac * 0.35, 0.08, hue, 0.35 + frac * 0.45);
        v.motes(H.at(p, 0.9), v.rate(6 + frac * 14, dt), 0.7, H.m3(hue, H.gold, frac * 0.5), 1.8);
    }
    if (frac > 0.60 or bk.q_hits > 0) if (st.out) |o| {
        v.part1(o.head, 0.24 + 0.14 * frac, H.k3(if (bk.q_hits > 0) H.gold else hue, 1.3));
        v.part1(o.off_head, 0.24 + 0.14 * frac, H.k3(if (bk.q_hits > 0) H.gold else hue, 1.3));
    };
    if (bk.r_t > 0) b.ring(H.wm(bk.r_land), H.mm(def.abilities[3].radius), 0.10, tc, 0.70);
}
pub fn hit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    _ = crit;
    const col = if (st == .sett_w) H.m3(hue, H.moon, 0.45) else hue;
    H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, 1, .{ .cut = .{ 0, 0.25, 1.9, 0.26, H.k3(col, 1.6), 0.20, 1 }, .flash = .{ 1.0, col, 0.16 }, .flecks = .{ 7, 0, H.gold, 7.5, 0 }, .sprite = .{ H.tx(T, .knuckle, .{ .erode = 0.5 }), 0.4, 1.0, 0.18, H.k3(hue, 1.1), 0.9, 0.3 }, .shards = .{ 0.3, 2, H.style.clay, 4.0, 0.12 } });
}

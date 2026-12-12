const H = @import("recipes_hit.zig");
const clips = @import("clips_mordekaiser.zig");
const hue = H.hueOf(.mordekaiser);
const T = H.vfx.vt.mordekaiser;
pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    if (c.a.style == .mordekaiser_w) v.halo(H.at(H.wm(c.p), 1.0), 1.3, H.k3(hue, 1.5), 0.25) else if (c.a.style == .mordekaiser_r) v.dial(H.wm(c.p), 3.2, 0.6, hue, 1);
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    _ = g;
    const p = H.wm(k.p);
    switch (k.tag) {
        .mordekaiser_q => {
            const len = H.mm(H.data.hero(.mordekaiser).abilities[0].range);
            const hw = H.mm(H.data.hero(.mordekaiser).abilities[0].radius) * 0.5;
            const ang = k.to.angle();
            const iso = k.seg >= 1;
            const tip = p.add(k.to.norm().mul(len));
            H.lane(v, p, ang, len, .{ .ink_m = .{ hw, 0.85, 0.50, .strip }, .cut0 = .{ 0.8, len, 0.30, H.k3(hue, 1.6), 0.25 }, .cut1 = if (iso) .{ 0.8, len, 0.16, H.k3(H.gold, 1.7), 0.26 } else null, .tiles = .{ len * 0.45, 1.6, 0.35, 7, H.style.slate, 0.36, 0.85, 0.02 }, .stamp0 = .{ hw * 1.15, H.tx(T, .pestle_crack, .{}), 1.2, hue, 0.8 }, .flash = .{ len * 0.5, 0.9, 1.5, if (iso) H.gold else hue, 0.22 }, .light = .{ len * 0.5, 1.2, H.k3(hue, 2.2), 6.5, 0.35 }, .bump = if (iso) 0.32 else 0.22 });
            v.fissure(p, ang, len, 0.50, 1.2, hue);
            if (iso) v.fissure(p, ang, len * 1.05, 0.28, 1.2, H.gold);
            H.slam(v, tip, .{ .stamp0 = .{ hw * 1.1, hw * 1.1, ang, H.tx(T, .pestle, .{ .erode = 0.4 }), 0.4, H.k3(if (iso) H.gold else hue, 1.05), 1.0, 0 }, .shards0 = .{ 0.4, if (iso) 8 else 4, hue, 5.2, 0.18 }, .emits = &.{.{ .kind = .smoke, .n = 5, .p = .{ .y = 0.4 }, .jitter = 0.5, .up = 0.6, .speed = .{ 1, 2.5 }, .drag = 2.5, .life = .{ 0.6, 1.0 }, .s0 = 0.5, .s1 = 1.3, .col = H.k3(H.style.ink, 1.2), .alpha = 0.5, .add = 0, .spin = 1, .tex = H.tx(T, .smoke, .{ .flow = 0.15 }) }} });
        },
        .mordekaiser_w => if (k.seg == 0) H.slam(v, p, .{ .halo = .{ 1.0, 1.35, H.k3(hue, 1.5), 0.28 }, .stamp0 = .{ 1.6, 1.6, v.rnd() * 6, H.tx(T, .shell, .{ .erode = -0.4 }), 0.8, H.m3(hue, H.moon, 0.25), 0.8, 0 } }) else H.slam(v, p, .{ .motes = .{ 0.3, 16, 1.1, H.style.ui.good, 3.0 }, .flash = .{ 1.0, 1.1, H.style.ui.good, 0.18 }, .emits = &.{.{ .kind = .glow, .n = 8, .p = .{ .y = 1.0 }, .jitter = 0.5, .up = 2, .speed = .{ 2, 5 }, .grav = 8, .drag = 1.2, .life = .{ 0.5, 0.8 }, .s0 = 0.2, .col = H.k3(H.m3(hue, H.moon, 0.3), 1.1), .alpha = 1, .add = 0, .spin = 6, .tex = H.tx(T, .shell_crack, .{ .erode = 0.3 }) }} }),
        .mordekaiser_e => {
            const rr = H.mm(H.data.hero(.mordekaiser).abilities[2].range);
            const ang = k.to.angle();
            const dir = k.to.norm();
            const tip = p.add(dir.mul(rr));
            H.lane(v, p, ang, rr, .{ .ink_m = .{ 0.85, 0.65, 0.45, .strip }, .tiles = .{ rr * 0.5, 1.2, 0.4, 6, H.style.clay, 0.34, 0.8, 0.02 }, .stamp0 = .{ 1.1, H.tx(T, .claw_tendril, .{}), 0.6, hue, 0.8 } });
            for ([_]f32{ -0.22, 0, 0.22 }) |off| v.splinter(H.at(tip.add(H.Vec2.init(-dir.y, dir.x).mul(off * 2.4)), 0.95), H.dir3(ang + H.pi), rr * 0.95, 0.14, H.k3(hue, 1.6), 0.24, .cut);
            H.slam(v, tip, .{ .sprite = .{ 1.0, H.tx(T, .claw, .{ .erode = 0.5 }), 0.7, 1.7, 0.22, H.k3(hue, 1.15), 1, 0 }, .mist = .{ 0.5, 8, 3.0 }, .flash = .{ 1.0, 1.2, H.m3(hue, H.moon, 0.35), 0.20 } });
        },
        .mordekaiser_aura => H.slam(v, p, .{ .swirl = .{ H.mm(H.data.mordekaiser.aura_r) * 0.95, 0.7, 0.42, 0.07 }, .s0 = .{ H.mm(H.data.mordekaiser.aura_r), 0.42, hue }, .stamp0 = .{ H.mm(H.data.mordekaiser.aura_r), H.mm(H.data.mordekaiser.aura_r), 0, H.tx(T, .smoke_aura, .{}), 0.8, hue, 0.7, 0.3 }, .halo = .{ 0.9, 1.4, H.k3(hue, 1.5), 0.25 } }),
        .mordekaiser_realm => {
            const rr = H.mm(H.data.mordekaiser.r_r);
            for (0..12) |i| v.emit(.{ .kind = .smoke, .n = 1, .p = H.at(p.add(H.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * (H.pi / 6.0)).mul(rr * 0.92)), 0.6), .jitter = 0.3, .up = 1.0, .drag = 1.5, .life = .{ 0.8, 1.3 }, .s0 = 0.6, .s1 = 1.4, .col = H.k3(H.style.ink, 1.2), .alpha = 0.5, .add = 0, .spin = 1, .tex = H.tx(T, .smoke, .{ .flow = 0.15 }) });
            H.slam(v, p, .{ .swirl = .{ rr * 0.96, 1.2, 0.50, 0.07 }, .s0 = .{ rr, 0.55, hue }, .dial = .{ rr, 1.0, hue, 1 }, .stamp0 = .{ rr, rr, 0, H.tx(T, .kiln, .{}), 1.5, H.k3(hue, 0.8), 0.5, 0.05 }, .flash = .{ 1.5, 1.8, hue, 0.26 }, .light = .{ 1.8, H.k3(hue, 2.4), rr + 3.0, 0.50 }, .bump = 0.32 });
        },
        else => {},
    }
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: *const H.game.comp.Hero, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = .{ g, e, dash };
    const sk_h = &h.kit.mordekaiser;
    const def = H.data.hero(h.kind);
    if (st.clip) |c| if (H.inClips(c, &.{ &clips.attack_a, &clips.attack_b, &clips.q })) {
        _ = H.envRibbon(v, b, H.tx(T, .swing, .{}), &st.trail, st.nt, 24, st.clip_t - c.hit, -0.12, 0.18, 14, 9, if (c == &clips.q) 0.54 else 0.36, 0.26, H.m3(hue, H.moon, 0.25), if (c == &clips.q) 1.5 else 1.15);
    };
    if (h.cast.slot == 0 or h.cast.slot == 2) {
        const f = H.castFrac(h, h.cast.slot);
        H.stripCast(b, p, face, H.mm(def.abilities[h.cast.slot].range), H.mm(def.abilities[h.cast.slot].radius) * 0.5, H.state.color(@intCast(team)), 0.22 + 0.24 * f, f);
        if (h.cast.slot == 0) if (st.out) |o| v.part1(o.head, 0.4 + 0.5 * f, H.k3(hue, 1.0 * f));
    }
    if (sk_h.stacks > 0) H.orbitOrbs(v, p, sk_h.stacks, 2, 2.8, 0.85, 1.25, 0.18, H.k3(hue, 1.25));
    if (sk_h.aura_t > 0) {
        const ar = H.mm(H.data.mordekaiser.aura_r);
        b.ring(p, ar, 0.11, hue, 0.58);
        b.decalX(p, ar, ar, H.style.ink, 0.40, .swirl, v.time * 1.4, 0, 0.07, 1, 0, 1);
        if (st.out) |o| v.line(b, o.grip, o.head, 0.04, hue, 0.85);
        v.motes(H.at(p, 0.5), v.rate(14, dt), ar * 0.8, hue, 1.8);
    }
    if (sk_h.w_shield_t > 0) b.ring(p, 1.35, 0.10, hue, 0.72);
    if (sk_h.realm_t > 0) H.arenaLive(v, b, H.wm(sk_h.realm_center), H.mm(H.data.mordekaiser.r_r), dt, .{ .ring = .{ 0.16, hue, 0.78 }, .dial = .{ H.style.ink, 0.38, -v.time * 0.35 }, .col = .{ 8, 0, 0.1, 2.6, 0.042, hue, 0.82 }, .rim0 = .{ 2.2, 0.024, H.style.slate, 0.65 }, .motes = .{ 0.4, 20, 0.9, hue, 2.8 } });
}
pub fn hit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    _ = crit;
    const big: f32 = if (st == .mordekaiser_q) 1.35 else 1.0;
    H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, big, .{ .k_scale = false, .flash = .{ 0.95 * big, hue, 0.18 }, .sprite = .{ H.tx(T, .ghost, .{ .erode = 0.5 }), 0.5 * big, 1.2 * big, 0.22, H.k3(hue, 1.1), 1, 0.2 }, .smoke = .{ 3, 1, 2.5, 0.5, 0.5, 3, 0.3, 0.55, 0.25, 0.7, hue, 0.8, 0.35, 1, null, H.tx(T, .smoke, .{ .flow = 0.15 }) } });
}

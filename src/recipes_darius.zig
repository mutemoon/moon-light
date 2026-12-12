const H = @import("recipes_hit.zig");
const clips = @import("clips_darius.zig");
const hue = H.hueOf(.darius);
const crimson = H.style.vfx_pal.crimson;
const T = H.vfx.vt.darius;
pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    if (c.a.style == .darius_w) v.flash(H.at(H.wm(c.p), 1.0), 0.9, hue, 0.16) else if (c.a.style == .darius_r) H.slam(v, H.wm(c.p), .{ .motes = .{ 0.6, 14, 1.0, hue, 3.8 }, .flash = .{ 1.8, 1.4, hue, 0.24 } });
}
pub fn release(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    const p = H.wm(c.p);
    if (c.a.style == .darius_q) {
        const outer = H.mm(c.a.radius);
        const inner = H.mm(H.data.darius.q_inner_r);
        H.mark2(v, p, outer, outer, c.dir, H.pi, .arc_band, 0.55, 0.52, 0.05, inner / outer, H.m3(crimson, H.style.vfx_pal.blood, 0.4), 0.34, 0.92, 0.07, inner / outer);
        v.arc(p, outer, c.dir, H.pi * 0.95, 0.28, H.k3(hue, 1.5), 0.85, 0.85);
        v.arc(p, inner, c.dir, H.pi * 0.85, 0.14, H.style.slate, 0.16, 0.20);
        H.slam(v, p, .{ .s0 = .{ outer, 0.36, hue }, .stamp0 = .{ outer, outer, c.dir, H.tx(T, .spin, .{}), 0.45, H.k3(hue, 1.05), 0.95, 0.4 }, .stamp1 = .{ inner, inner, c.dir, H.tx(T, .spin_inner, .{}), 0.35, H.style.slate, 0.18, 0.20 }, .shell = .{ .kind = .blade, .c = H.at(p, 0.85), .r = outer, .h = 0.42, .dir = c.dir, .half = H.pi * 0.85, .dur = 0.28, .col = H.k3(crimson, 1.35), .col2 = H.style.vfx_pal.blood, .a = 0.90, .tex = H.tx(T, .spin, .{ .erode = 0.45, .flow = -2 }), .ink = true, .rim = 1.2 }, .light = .{ 1.0, H.k3(hue, 2.1), outer + 2.0, 0.35 }, .emits = &.{.{ .kind = .sliver, .n = 14, .p = .{ .y = 0.9 }, .jitter = outer * 0.65, .dir = H.dir3(c.dir + H.pi * 0.5), .speed = .{ 4, 8 }, .drag = 6, .life = .{ 0.16, 0.28 }, .s0 = 0.045, .col = H.k3(hue, 1.6), .stretch = 0.06 }}, .bump = 0.20 });
    } else if (c.a.style == .darius_r) {
        v.fissure(p, c.dir, 3.6, 0.48, 1.2, hue);
        v.stamp(p.add(H.Vec2.fromAngle(c.dir).mul(1.6)), 1.9, 0.55, c.dir, H.tx(T, .execute_slit, .{}), 0.6, hue, 0.9, 0);
    }
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    _ = g;
    const p = H.wm(k.p);
    const to = H.wm(k.to);
    switch (k.tag) {
        .darius_q => H.slam(v, p, .{ .halo = .{ 1.0, 1.3, H.k3(hue, 1.2), 0.24 }, .flecks = .{ 0.9, 10, hue, 6.5 }, .emits = &.{.{ .kind = .glow, .n = 3, .p = .{ .y = 0.4 }, .jitter = 0.4, .flat = true, .up = 1.0, .drag = 2, .life = .{ 0.4, 0.6 }, .s0 = 0.7, .s1 = 1.0, .col = H.k3(hue, 1.0), .tex = H.tx(T, .boil, .{ .flow = 0.5, .erode = 0.4 }) }} }),
        .darius_e => {
            const ang = k.to.angle();
            const rr = H.mm(H.data.hero(.darius).abilities[2].range);
            const half = H.data.hero(.darius).abilities[2].radius;
            H.cone(v, p, ang, rr, .{ .half = half, .d0 = 0.48, .a0 = 0.42, .c1 = hue, .d1 = 0.32, .a1 = 0.78, .s1 = 0.18, .arc0 = .{ rr * 0.92, @max(half - 0.06, 0.1), 0.24, H.style.slate, 0.75, 0.65 }, .stamp0 = .{ rr * 0.56, rr * 0.44, 0.60, H.tx(T, .drag, .{}), 0.9, H.style.clay, 0.7, 0 }, .tiles = .{ rr * 0.55, half * 0.80, 7, H.style.clay, 0.36, 0.85, 0.02 }, .bump = 0.18 });
            for ([_]f32{ -0.34, 0, 0.34 }) |da| v.splinter(H.at(p.add(H.Vec2.fromAngle(ang + da).mul(rr * 0.94)), 0.9), H.dir3(p.add(k.to.norm().mul(1.0)).sub(p.add(H.Vec2.fromAngle(ang + da).mul(rr * 0.94))).angle()), rr * 0.78, 0.16, H.k3(hue, 1.5), 0.22, .cut);
        },
        .darius_r => {
            if (k.seg == 1) {
                H.slam(v, p, .{ .motes = .{ 0.8, 16, 0.8, H.gold, 3.0 }, .flash = .{ 1.3, 1.4, H.gold, 0.20 } });
                return;
            }
            const ang = H.dirAng(to.sub(p), 0);
            v.splinter(H.at(to, 0.1), .init(0, 1, 0), 4.2, 0.34, H.k3(H.gold, 1.6), 0.28, .cut);
            v.fissure(to.sub(H.Vec2.fromAngle(ang).mul(1.2)), ang, 2.8, 0.44, 1.3, H.gold);
            v.stamp(to.add(H.Vec2.fromAngle(ang).mul(0.5)), 1.6, 0.50, ang, H.tx(T, .execute_slit, .{}), 0.75, H.gold, 0.9, 0);
            H.slam(v, to, .{ .stamp0 = .{ 1.55, 1.55, v.rnd() * 6, H.tx(T, .bleed_full, .{}), 1.4, hue, 0.85, 0 }, .sprite = .{ 1.6, H.tx(T, .execute, .{ .erode = 0.5 }), 1.2, 2.8, 0.28, H.k3(H.m3(hue, H.gold, 0.4), 1.15), 1, 0 }, .flecks = .{ 1.0, 18, H.gold, 9.0 }, .flash = .{ 1.3, 1.6, H.m3(hue, H.moon, 0.35), 0.22 }, .light = .{ 1.4, H.k3(H.gold, 2.3), 6.5, 0.38 }, .emits = &.{.{ .kind = .glow, .n = 10, .p = .{ .y = 1.0 }, .jitter = 0.4, .up = 3, .speed = .{ 2, 6 }, .grav = 9, .drag = 1, .life = .{ 0.5, 0.9 }, .s0 = 0.2, .col = H.k3(H.style.slate, 1.3), .col2 = hue, .alpha = 1, .add = 0, .spin = 6, .tex = H.tx(T, .chip, .{ .erode = 0.3 }) }}, .bump = 0.36 });
        },
        else => {},
    }
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: *const H.game.comp.Hero, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = .{ e, dash };
    const gk = &h.kit.darius;
    const def = H.data.hero(h.kind);
    if (st.clip) |c| if (H.swingWin(c, st.clip_t, 0.28, 0.18) and H.inClips(c, &.{ &clips.attack_a, &clips.attack_b, &clips.q, &clips.w, &clips.e, &clips.r })) H.ribbon(v, b, H.tx(T, .swing, .{}), &st.trail, st.nt, 24, if (c == &clips.q or c == &clips.r) 0.54 else 0.36, 0.26, if (gk.wrath_t > 0) H.m3(hue, H.gold, 0.35) else hue, 1.4);
    if (h.cast.slot == 0) {
        const f = H.castFrac(h, 0);
        const outer = H.mm(def.abilities[0].radius);
        const inner = H.mm(H.data.darius.q_inner_r);
        H.decal2(b, p, outer, outer, 0, H.pi, .arc_band, H.style.ink, 0.56 + 0.16 * f, 0.052, 0, H.m3(H.style.vfx_pal.blood, crimson, 0.5), 0.72 + 0.26 * f, 0.066, f, inner / outer);
        b.ring(p, outer, 0.12, H.m3(hue, H.style.vfx_pal.orange_fire, 0.35 * f), 0.85 + 0.15 * f);
        b.ring(p, inner, 0.09, H.style.ink, 0.80);
        b.ring(p, inner, 0.05, H.style.slate, 0.65);
        b.ring(p, inner + (outer - inner) * f, 0.09, crimson, 0.70 + 0.25 * f);
    } else if (h.cast.slot == 2) b.decalX(p, H.mm(def.abilities[2].range), H.mm(def.abilities[2].range), H.state.color(@intCast(team)), 0.22 + 0.24 * H.castFrac(h, 2), .cone, face, def.abilities[2].radius, 0.05, 0, H.castFrac(h, 2), 0);
    if (gk.w_ready) if (st.out) |o| v.line(b, o.grip, o.head, 0.04, hue, 0.90);
    for (gk.bleeds) |bl| if (bl.t > 0 and bl.stacks > 0) if (H.visPos(v, g, bl.dst, true)) |tp| {
        b.ring(tp, 0.95, 0.05, crimson, 0.25 + 0.12 * @as(f32, @floatFromInt(@min(bl.stacks, 4))));
        H.orbitOrbs(v, tp, bl.stacks, 5, 3.0, 0.85, 1.45, 0.22, H.k3(crimson, 1.4));
        if (bl.stacks >= 5) {
            const cc = H.m3(H.style.vfx_pal.dark_red, crimson, 0.45);
            const by = H.topY(g, bl.dst, 0.14);
            for ([2]H.Vec2{ .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } }) |ax| for ([2]f32{ -1, 1 }) |sg| {
                const sh = H.at(tp.add(ax.mul(0.38 * sg)), by + 0.54);
                const top = H.at(tp.add(ax.mul(0.30 * sg)), by + 0.94);
                v.line(b, H.at(tp, by), sh, 0.045, cc, 0.92);
                v.line(b, sh, top, 0.045, cc, 0.92);
                v.line(b, top, H.at(tp, by + 0.76), 0.038, crimson, 0.90);
                v.line(b, H.at(tp, by + 0.14), H.at(tp.add(ax.mul(0.22 * sg)), by + 0.58), 0.026, H.gold, 0.90);
            };
            v.part1(H.at(tp, by + 0.45), 0.42, H.k3(crimson, 1.7));
            v.part1(H.at(tp, by + 0.45), 0.24, H.k3(H.gold, 1.3));
            b.ring(tp, 1.25, 0.12, crimson, 0.80 + 0.12 * (0.5 + 0.5 * @sin(v.time * 7.0)));
        }
    };
    if (gk.wrath_t > 0) {
        b.ring(p, 1.25, 0.10, hue, 0.65 + 0.20 * (0.5 + 0.5 * @sin(v.time * 6.0)));
        if (st.out) |o| v.line(b, o.grip, o.head, 0.042, H.m3(hue, H.gold, 0.4), 0.90);
        v.motes(H.at(p, 0.9), v.rate(18, dt), 0.9, hue, 2.2);
        v.emit(.{ .kind = .glow, .n = v.rate(5, dt), .p = H.at(p, 0.5), .jitter = 0.6, .flat = true, .up = 0.9, .drag = 2, .life = .{ 0.45, 0.7 }, .s0 = 0.5, .s1 = 0.8, .col = H.k3(hue, 0.95), .col2 = H.gold, .tex = H.tx(T, .boil, .{ .flow = 0.5, .erode = 0.4 }) });
    }
}
pub fn hit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    _ = crit;
    const is_r = st == .darius_r;
    H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, 1, .{ .cut = .{ 0.5, if (is_r) 0.8 else 0.3, if (is_r) 2.6 else 1.8, 0.26, H.k3(if (is_r) H.moon else hue, 1.7), 0.24, 1 }, .flash = .{ if (is_r) 1.5 else 0.9, hue, 0.18 }, .flecks = .{ if (is_r) 12 else 6, 0, hue, 7.5, 0 }, .stamp = .{ 0.6, 0.5, H.tx(T, .bleed, .{}), 1.4, hue, 0.75 }, .glow = .{ if (is_r) 5 else 2, 0.15, 2, 5, 0, 7, 1.5, 0.35, 0.6, 0.12, H.style.slate, 1.3, hue, 6, H.tx(T, .chip, .{ .erode = 0.3 }) }, .shards = .{ 0.3, if (is_r) 5 else 2, H.style.clay, 4.0, 0.13 } });
}

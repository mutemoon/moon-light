const H = @import("recipes_hit.zig");
const clips = @import("clips_warden.zig");
const hue = H.hueOf(.warden);
const W = H.vfx.vt.warden;
const swing_tex = H.tx(W, .swing, .{});
const pal = [4][3]f32{ hue, H.gold, H.moon, H.style.ink };
const kiln: H.vfx.Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.45, .a = 0, .s = 0.9 }, .{ .t = 0.06, .k = 1.45, .s = 1 }, .{ .t = 0.25, .k = 1.1, .h = 0.1 }, .{ .t = 0.55, .k = 0.8, .h = 0.5 }, .{ .t = 0.85, .k = 0.5, .h = 0.9, .a = 0.8 }, .{ .t = 1, .k = 0.35, .h = 1, .a = 0 } } };
const snap: H.vfx.Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.4, .a = 0, .s = 0.82 }, .{ .t = 0.04, .k = 1.4, .s = 0.95 }, .{ .t = 0.18, .k = 1.0, .h = 0.3 }, .{ .t = 0.5, .k = 0.65, .h = 0.8, .a = 0.55, .s = 1.03 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0, .s = 1.06 } } };
const gather: H.vfx.Ramp = .{ .keys = &.{ .{ .t = 0, .k = 0.6, .a = 0, .s = 1.15 }, .{ .t = 0.45, .k = 0.9, .a = 0.8, .s = 1.0 }, .{ .t = 0.82, .k = 1.4, .s = 0.9 }, .{ .t = 1, .k = 1.1, .h = 0.4, .a = 0, .s = 0.84 } } };
const burst2: H.vfx.Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.3, .a = 0, .s = 0 }, .{ .t = 0.05, .k = 1.35, .s = 0.6 }, .{ .t = 0.13, .k = 0.85, .s = 0.72 }, .{ .t = 0.22, .k = 1.3, .s = 0.95 }, .{ .t = 0.5, .k = 0.75, .h = 0.5, .a = 0.6, .s = 1.02 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0, .s = 1.1 } } };
const held: H.vfx.Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.4, .a = 0, .s = 0.75 }, .{ .t = 0.06, .k = 1.35, .s = 1 }, .{ .t = 0.3, .k = 0.95, .h = 0.25, .a = 0.8 }, .{ .t = 0.82, .k = 0.85, .h = 0.45, .a = 0.7 }, .{ .t = 0.95, .k = 1.35, .h = 0.1, .a = 1, .s = 0.96 }, .{ .t = 1, .k = 1.1, .a = 0, .s = 1.05 } } };
const mend_sys: H.vfx.sys.System = .{ .dur = 0.9, .beats = &.{
    .{ .what = .{ .ripple = .{ .r = 2.6, .dur = 0.45, .sign = -1 } }, .col = .b },
    .{ .at = 0.03, .col = .b, .col2 = .a, .what = .{ .stamp = .{ .tex = H.tx(W, .mend, .{}).masked(H.tx(W, .kiln_web, .{}), .{ .scroll = .{ 0.12, 0.2 }, .scale = 1.3 }), .r = 2.4, .dur = 1.0, .a = 0.9, .spin = -0.12, .ramp = &kiln } } },
    .{ .at = 0.06, .col = .b, .col2 = .a, .what = .{ .shell = .{ .kind = .dome, .c = .{}, .r = 2.1, .h = 2.3, .dur = 0.95, .col = H.gold, .a = 0.6, .tex = H.tx(H.vfx.vt.shared, .veil, .{ .erode = 0.45, .flow = 0.4 }), .ramp = &kiln, .s0 = 1.15, .spin = -0.08, .wrap = 3 } } },
    .{ .at = 0.1, .col = .b, .k = 1.2, .what = .{ .stamp = .{ .tex = H.tx(W, .mend_ring, .{}), .r = 2.0, .dur = 0.55, .a = 0.8, .spin = 0.35 } } },
    .{ .at = 0.12, .pt = .chest, .col = .b, .what = .{ .flash = .{ .r = 1.8, .dur = 0.22 } } },
    .{ .at = 0.12, .pt = .chest, .col = .b, .what = .{ .light = .{ .r = 6, .dur = 0.45, .k = 2.6 } } },
    .{ .at = 0.3, .every = 0.05, .until = 0.85, .pt = .chest, .col = .b, .k = 1.6, .col2 = .a, .what = .{ .emit = .{ .kind = .spark, .n = 2, .p = .{}, .jitter = 0.25, .up = 2.2, .drag = 1.6, .life = .{ 0.3, 0.6 }, .s0 = 0.05, .col = H.gold } } },
} };
const shell_sys: H.vfx.sys.System = .{ .dur = 0.6, .loop = true, .beats = &.{
    .{ .every = 0.07, .pt = .chest, .k = 1.9, .col2 = .b, .what = .{ .emit = .{ .kind = .spark, .n = 1, .p = .{}, .jitter = 0.22, .up = 1.6, .drag = 1.4, .life = .{ 0.25, 0.55 }, .s0 = 0.04, .col = hue } } },
    .{ .at = 0.2, .pt = .chest, .off = .{ .up = 0.35 }, .col = .b, .k = 1.1, .what = .{ .sprite = .{ .tex = H.tx(H.vfx.vt.shared, .wisp, .{}), .s0 = 0.3, .s1 = 0.9, .dur = 0.3, .a = 0.5, .spin = 1 } } },
} };
pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
}
pub fn release(v: *H.Vfx, g: *H.Game, c: anytype) void {
    const cp = H.wm(c.p);
    if (c.a.style == .mend) {
        v.play(&mend_sys, H.vfx.sys.of(g, c.src, cp, c.dir, pal));
        v.recall(cp, 1.8, 12, H.gold, 0.14);
        H.slam(v, cp, .{ .dial = .{ 1.9, 0.9, H.gold, 1 }, .motes = .{ 0.2, 18, 0.9, H.gold, 3.0 } });
    } else if (c.a.style == .charge) {
        const back = c.dir + H.pi;
        for (0..4) |_| v.emit(.{ .kind = .smoke, .n = 1, .p = H.at(cp, 0.3), .jitter = 0.3, .dir = H.dir3(back + (v.rnd() - 0.5) * 1.2), .speed = .{ 1.5, 3.5 }, .spread = 0.2, .up = 0.4, .drag = 3, .life = .{ 0.45, 0.8 }, .s0 = 0.35, .s1 = 1.0, .col = H.k3(H.style.slate, 0.85), .alpha = 0.40, .add = 0, .spin = 1, .tex = H.tx(W, .charge_dust, .{ .erode = 0.5 }) });
        v.flecks(H.at(cp, 0.3), H.dir3(back), 14, hue, 8);
        H.slam(v, cp, .{ .tiles0 = .{ 0.7, back, 0.9, 5, H.style.slate, 0.34, 0.7, 0 }, .mist = .{ 0.3, 8, 3.2 }, .bump = 0.15 });
    }
}
pub fn area(v: *H.Vfx, g: *H.Game, e: anytype) void {
    const p = H.wm(e.p);
    const r = H.mm(e.radius);
    switch (e.a.style) {
        .cleave => {
            const cracked: f32 = if (g.w.get(e.src, .hero)) |h| H.kits.crackFraction(h, g.w.get(e.src, .health).?.max) else 0;
            const o = p.add(H.Vec2.fromAngle(e.dir).mul(0.9));
            v.mark(.{ .p = p, .r = r, .ry = r, .dur = 0.50, .col = H.style.ink, .a = 0.44, .kind = .cone, .rot = e.dir, .param = e.a.radius, .add = 0, .height = 0.05 });
            v.mark(.{ .p = p, .r = r, .ry = r, .dur = 0.34, .col = H.k3(hue, 1.15), .col2 = H.vfx.cool(hue), .a = 0.72, .kind = .cone, .rot = e.dir, .param = e.a.radius, .add = 1, .height = 0.07, .ramp = &snap });
            v.mark(.{ .p = p, .r = r, .ry = r, .dur = 0.38, .col = H.m3(hue, H.gold, 0.45), .col2 = hue, .a = 0.85 + 0.15 * cracked, .kind = .arc_band, .rot = e.dir, .param = e.a.radius, .seed = 0.18, .add = 1, .height = 0.08, .ramp = &kiln });
            for (0..3) |i| v.bolt(H.at(o, 0.3), H.aim3(e.dir + (@as(f32, @floatFromInt(i)) - 1) * e.a.radius * 0.6, 0.15), 9, 1.6, 0.5, H.tx(W, .vent, .{ .erode = 0.5, .flow = 1.5 }), 0.28, H.k3(hue, 1.3));
            for (0..5) |i| v.fissure(o, e.dir + (@as(f32, @floatFromInt(i)) / 2 - 1) * e.a.radius * 0.90, (r - 0.9) * (1 - 0.12 * @abs(@as(f32, @floatFromInt(i)) / 2 - 1)), 0.50, 1.7, if (i % 2 == 0) hue else H.gold);
            for (0..4) |i| v.tiles(p, 1.7 + @as(f32, @floatFromInt(i)) * 0.95, e.dir, e.a.radius * 0.84, 4 + i * 2, if (i % 2 == 0) H.style.slate else H.style.soot, 0.34 + 0.05 * @as(f32, @floatFromInt(i)), 0.75, 0.02 + @as(f32, @floatFromInt(i)) * 0.035);
            for (0..9) |i| {
                const f = @as(f32, @floatFromInt(i)) / 4 - 1;
                const q = p.add(H.Vec2.fromAngle(e.dir + f * e.a.radius * 0.88).mul(r * (0.45 + 0.45 * v.rnd())));
                v.flecks(H.at(q, 0.2), H.dir3(e.dir + f * e.a.radius * 0.8).mul(0.7).add(.init(0, 0.8, 0)), 3, hue, 8);
                v.emit(.{ .kind = .smoke, .n = 1, .p = H.at(q, 0.2), .dir = H.dir3(e.dir + f * e.a.radius * 0.8), .speed = .{ 1, 2.5 }, .spread = 0.2, .up = 0.6, .drag = 3, .life = .{ 0.5, 0.9 }, .s0 = 0.4, .s1 = 1.1, .col = H.k3(H.style.mist, 0.7), .alpha = 0.30, .add = 0 });
            }
            if (cracked > 0.25) for (0..2) |i| v.bolt(H.at(o, 0.4), H.aim3(e.dir + (@as(f32, @floatFromInt(i)) - 0.5) * e.a.radius * 0.7, 0.1), 11, 2.0, 0.65, H.tx(W, .vent, .{ .erode = 0.4, .flow = 1.8 }), 0.26, H.k3(H.gold, 1.4));
            H.slam(v, p.add(H.Vec2.fromAngle(e.dir).mul(1.5)), .{ .sprite = .{ 0.6, H.tx(W, .strike, .{ .erode = 0.5 }), 0.9, 1.6, 0.18, H.k3(hue, 1.2), 0.9, 0 }, .shards0 = .{ 0.5, 5 + @as(usize, @intFromFloat(cracked * 14)), if (cracked > 0.3) hue else H.style.slate, 4.5 + 2 * cracked, 0.18 }, .flash = .{ 0.4, 1.1 + cracked, hue, 0.16 }, .light = .{ 0.8, H.k3(hue, 2.2 + 2.5 * cracked), 6, 0.35 } });
            v.bump(p, 0.22 + 0.2 * cracked);
        },
        .charge => {
            v.anims.get(e.src).play(&clips.bash);
            const f = if (g.w.get(e.src, .pos)) |ps| ps.face else 0;
            for (0..6) |_| v.emit(.{ .kind = .smoke, .n = 1, .p = H.at(p, 0.3), .jitter = 0.4, .dir = H.dir3(v.rnd() * 6.3), .speed = .{ 2, 4.5 }, .spread = 0.2, .up = 0.5, .drag = 3, .life = .{ 0.5, 0.9 }, .s0 = 0.4, .s1 = 1.2, .col = H.k3(H.style.slate, 0.85), .alpha = 0.40, .add = 0, .spin = 1, .tex = H.tx(W, .charge_dust, .{ .erode = 0.5 }) });
            for (0..5) |i| v.fissure(p, f + (@as(f32, @floatFromInt(i)) - 2) * 0.55, r * 0.95, 0.35, 1.4, H.gold);
            v.shards(p.add(H.Vec2.fromAngle(f).mul(0.7)), 0.4, 5, H.gold, 4.5, 0.16);
            v.flecks(H.at(p, 0.6), H.dir3(f).add(.init(0, 0.8, 0)), 18, hue, 9);
            H.slam(v, p, .{ .s0 = .{ r, 0.38, hue }, .stampR = .{ r, r, f, H.tx(W, .seam, .{}), 1.2, H.gold, hue, 0.75, 0, &kiln }, .sprite = .{ 1.0, H.tx(W, .stun, .{ .erode = 0.5 }), 0.8, 2.0, 0.3, H.k3(hue, 1.2), 1.0, 0.4 }, .tiles0 = .{ r * 0.55, f, 1.5, 8, H.style.slate, 0.46, 0.9, 0 }, .tiles1 = .{ r * 0.92, f, 1.2, 10, H.style.soot, 0.40, 0.9, 0.05 }, .mist = .{ 0.5, 14, 4.5 }, .light = .{ 0.8, H.k3(hue, 3), 6, 0.35 }, .bump = 0.42 });
        },
        .sunder => {
            v.mark(.{ .p = p, .r = r * 0.8, .ry = 0, .dur = 0.5, .delay = 0.07, .col = H.m3(H.moon, hue, 0.55), .a = 0.5, .kind = .shock });
            for (0..4) |i| v.tiles(p, 1.3 + @as(f32, @floatFromInt(i)) * 1.15, 0, H.pi, 8 + i * 4, if (i % 2 == 0) H.style.slate else H.style.soot, 0.46 - 0.03 * @as(f32, @floatFromInt(i)), 1.0 + 0.15 * @as(f32, @floatFromInt(i)), @as(f32, @floatFromInt(i)) * 0.045);
            v.shards(p, 0.6, 22, H.style.soot, 8.0, 0.30);
            H.slam(v, p, .{ .s0 = .{ r, 0.55, hue }, .stampR = .{ r, r, 0, H.tx(W, .sunder_web, .{}), 1.8, H.k3(H.m3(hue, H.gold, 0.45), 0.86), hue, 0.78, 0.06, &kiln }, .fiss = .{ 6, 0.15, r * 0.95, 0.52, 2.8, H.gold, hue }, .shards0 = .{ 0.6, 8, H.gold, 7.5, 0.20 }, .shards1 = .{ 0.6, 14, hue, 7.0, 0.22 }, .mist = .{ r * 0.35, 22, 6 }, .flecks = .{ 0.8, 26, hue, 13 }, .flash = .{ 1.2, 1.7, hue, 0.22 }, .light = .{ 1.2, H.k3(hue, 6), 12, 0.7 }, .emits = &.{ .{ .kind = .glow, .n = 1, .p = .{ .y = 1.2 }, .life = .{ 0.42, 0.42 }, .s0 = 1.4, .s1 = 4.4, .col = H.k3(hue, 1.15), .col2 = H.m3(hue, H.vfx.cool(hue), 0.5), .spin = 0.15, .tex = H.tx(W, .sunder, .{ .erode = 0.5 }), .ramp = &burst2 }, .{ .kind = .glow, .n = 12, .p = .{ .y = 1.0 }, .jitter = 0.5, .up = 2.6, .speed = .{ 3, 7 }, .spread = 1, .grav = 8, .drag = 1.2, .life = .{ 0.55, 0.95 }, .s0 = 0.24, .col = H.k3(H.gold, 1.25), .alpha = 0.95, .add = 1, .spin = 5, .tex = H.tx(W, .chip, .{ .erode = 0.3 }) } }, .bump = 0.9 });
        },
        else => {},
    }
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    _ = g;
    if (k.tag != .reassemble) return;
    const p = H.wm(k.p);
    v.anims.get(k.src).play(&clips.reform);
    v.recall(p, 4.6, 28, H.style.soot, 0.24);
    v.recall(p, 4.2, 10, H.gold, 0.20);
    v.recall(p, 4.0, 14, hue, 0.20);
    H.inwardSparks(v, p, 40, 4.6, 0.3, 1.4, 12, 17, 0.02, 0, 0.3, 0.24, 0.33, 0.06, H.k3(H.gold, 2.2));
    H.slam(v, p, .{ .ripple = .{ 5.2, 0.45, H.gold, 0.6 }, .dial = .{ 2.0, 0.9, H.gold, 1 }, .halo = .{ 1.2, 1.6, H.k3(H.gold, 1.3), 0.24 }, .stampR = .{ 4.4, 4.4, 0, H.tx(W, .reform, .{}), 0.6, H.gold, hue, 0.9, -0.6, &gather }, .mist = .{ 4.4, 20, -5 }, .flash = .{ 1.2, 1.8, H.gold, 0.26 }, .light = .{ 1.2, H.k3(H.gold, 3.2), 8, 0.5 }, .bump = 0.45 });
}
fn shieldPos(o: anytype, i: usize) H.Vec3 {
    const idx = @backingInt(H.sk.Bone.shell0) + i;
    const piv = H.sk.pivots(0)[idx];
    const r = o.skin[idx].apply(H.Vec3.init(piv[0], piv[1], piv[2]));
    return .init(r[0], r[1], r[2]);
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: anytype, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    const o = st.out orelse return;
    const tc = H.state.color(@intCast(team));
    const def = H.data.hero(h.kind);
    const heat = st.heat + st.crack * 0.65 + (if (dash != null) @as(f32, 1.2) else 0);
    if (heat > 0.12) {
        for (0..6) |si| if (v.rate(1.2 + 5.5 * heat, dt) > 0) v.emit(.{ .kind = .glow, .n = v.rate(1.2 + 5.5 * heat, dt), .p = shieldPos(o, si), .jitter = 0.08, .up = 0.9 + 0.7 * heat, .drag = 1.2, .life = .{ 0.28, 0.62 }, .s0 = 0.045, .col = H.k3(hue, 1.9) });
        b.light(o.chest, H.k3(hue, 0.65 * heat), 3.4);
    }
    if (st.clip) |c| if (H.inClips(c, &.{ &clips.attack_a, &clips.attack_b, &clips.q, &clips.r })) {
        const big = c == &clips.q or c == &clips.r;
        if (H.envRibbon(v, b, swing_tex, &st.trail, st.nt, 26, st.clip_t - c.hit, -0.13, 0.16, 14, 10, if (big) 0.55 else 0.40, 0.28, if (big) hue else H.m3(hue, H.moon, 0.25), if (big) 1.9 else 1.2) > 0 and big) v.flecks(o.head, .init(0, 0.5, 0), v.rate(90, dt), hue, 4);
    };
    if (h.cast.slot < 4) {
        const a = &def.abilities[h.cast.slot];
        const f = H.frac(h.cast.t, a.windup);
        switch (a.style) {
            .cleave => {
                b.decalX(p, H.mm(a.range), H.mm(a.range), tc, 0.22 + 0.25 * f, .cone, face, a.radius, 0.05, 0, f, 0);
                v.part1(o.head, 0.5 + 0.8 * f, H.k3(hue, 1.0 * f));
                b.light(o.head, H.k3(hue, 1.6 * f), 4);
                if (o.head.y < 0.6) v.flecks(.init(o.head.x, 0.05, o.head.z), H.dir3(face), v.rate(60, dt), hue, 4);
            },
            .mend => H.inwardSparks(v, p, v.rate(80, dt), 1.8, 0.2, 1.6, 5, 7, 0.04, 0, 0.3, 0.2, 0.3, 0.04, H.k3(H.gold, 2)),
            .charge => {
                const d = H.wm(h.cast.at).sub(p);
                const l = @min(d.len(), H.mm(a.range));
                H.stripCast(b, p, d.norm().angle(), l, 0.75, tc, 0.18 + 0.2 * f, f);
                b.ring(p.add(d.norm().mul(l)), H.mm(a.radius), 0.08, tc, 0.4 + 0.5 * f);
                v.emit(.{ .kind = .smoke, .n = v.rate(50, dt), .p = H.at(p.sub(H.Vec2.fromAngle(face).mul(0.6)), 0.1), .jitter = 0.2, .dir = H.dir3(face + H.pi), .speed = .{ 1, 4 }, .spread = 0.25, .drag = 3, .life = .{ 0.3, 0.7 }, .s0 = 0.3, .s1 = 0.8, .col = H.k3(H.style.mist, 0.75), .alpha = 0.25, .add = 0 });
            },
            .sunder => {
                const sr = H.mm(a.radius);
                b.ring(p, sr, 0.10, tc, 0.9);
                b.decalX(p, sr * f, sr * f, tc, 0.30, .ring, 0, 0.06, 0.05, 1, 0, 0);
                b.decalX(p, sr * 0.6, sr * 0.6, hue, 0.5 * f, .glow, 0, 0, 0.05, 1, f, 0);
                v.part1(o.head, 0.6 + f, H.k3(hue, 1.2 * f));
                b.light(o.chest, H.k3(hue, 2.5 * f), 5);
                H.inwardSparks(v, p, v.rate(70, dt), 2.6, 0.1, 0.6, 6, 9, 0.05, 1.0, 0.4, 0.22, 0.34, 0.05, H.k3(hue, 2));
            },
            else => {},
        }
    }
    if (dash) |d| {
        const fwd = H.Vec2.fromAngle(d);
        b.decalX(p.add(fwd.mul(0.5)), 1.3, 0.65, hue, 0.42, .strip, d, 0, 0.05, 1, 0, 0);
        b.decalX(p.sub(fwd.mul(1.5)), 2.2, 0.85, hue, 0.9, .trail, d, 0, 0.5, 1, 0, 1);
        if (v.rate(10, dt) > 0) v.stamp(p.sub(fwd.mul(1.2)), 1.3, 0.7, d, H.tx(W, .charge_trail, .{}), 0.45, hue, 0.8, 0);
        for (0..v.rate(14, dt)) |_| v.fissure(p.sub(fwd.mul(0.6)), d + H.pi + (v.rnd() - 0.5) * 0.3, 1.5, 0.4, 1.3, hue);
        for ([_]f32{ 1, -1 }) |sg| v.emit(.{ .kind = .smoke, .n = v.rate(50, dt), .p = H.at(p, 0.2), .jitter = 0.3, .dir = H.dir3(d + sg * 2.2), .speed = .{ 2, 4 }, .spread = 0.2, .up = 0.5, .drag = 3, .life = .{ 0.4, 0.8 }, .s0 = 0.4, .s1 = 1.1, .col = H.k3(H.style.mist, 0.75), .alpha = 0.28, .add = 0 });
        v.flecks(o.shield, H.dir3(d + H.pi), v.rate(60, dt), hue, 6);
    }
    if (h.kit.shell > 0) {
        const left = h.kit.shell / H.kits.shell_time;
        const r = H.mm(def.abilities[3].radius);
        const pulse = 0.75 + 0.25 * @sin(v.time * 5.2);
        const urg = H.frac(h.kit.shell, 0.55);
        b.ring(p, r, 0.06, tc, 0.55);
        b.decalX(p, 1.4 + (r - 1.4) * left, 1.4 + (r - 1.4) * left, hue, 0.7, .ring, 0, 0.07, 0.06, 1, 0, 0);
        v.shellNow(b, .{ .kind = .dome, .c = H.at(p, 0), .r = 1.75, .h = 2.6, .dur = 1, .col = hue, .col2 = H.gold, .a = 0.65, .tex = H.tx(W, .glaze_shell, .{ .erode = 0.12, .flow = 0.15 }).masked(H.tx(H.vfx.vt.shared, .pan_licks, .{}), .{ .scroll = .{ 0.04, 0.45 } }), .ramp = &held, .spin = 0.05, .wrap = 2, .rim = 1.2 }, 1 - left);
        for (0..6) |i| {
            const s0 = shieldPos(o, i);
            v.line(b, s0, shieldPos(o, (i + 1) % 6), 0.022 + 0.008 * urg, hue, 0.62 + 0.30 * urg);
            v.line(b, o.chest, s0, 0.014 + 0.008 * urg, H.gold, 0.40 + 0.35 * urg);
            v.part1(s0, 0.12, H.k3(H.gold, 0.75));
        }
        v.motes(H.at(p, 0.6), v.rate(26, dt), 0.5, hue, 2.4);
        v.hold(&shell_sys, H.vfx.sys.of(g, e, p, face, pal));
        v.part1(o.chest, 0.95 + 0.18 * pulse, H.k3(hue, 0.32 * pulse));
        b.light(o.chest, H.k3(hue, 1.35 * pulse), 5.2);
        if (h.kit.shell < 0.45) b.decalX(p, r, r, H.moon, 0.5, .ripple, 0, -1, 0.06, 1, H.frac(h.kit.shell, 0.45), 0);
    }
}

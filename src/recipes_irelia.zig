const H = @import("recipes_hit.zig");
const clips = @import("clips_irelia.zig");
const hue = H.hueOf(.irelia);
const T = H.vfx.vt.irelia;
const swing_tex = H.tx(T, .swing, .{});

pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = H.wm(c.p);
    switch (c.a.style) {
        .irelia_q => v.mark(.{ .p = p.add(H.Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.6, .ry = 0.45, .dur = 0.22, .col = hue, .a = 0.72, .kind = .trail, .rot = c.dir, .add = 1 }),
        .irelia_w => v.halo(H.at(p, 1.0), 1.35, H.k3(H.m3(hue, H.moon, 0.4), 1.4), 0.35),
        .irelia_e => v.flecks(H.at(p, 1.0), H.dir3(c.dir), 6, hue, 6.0),
        .irelia_r => {
            v.flecks(H.at(p, 1.0), H.dir3(c.dir), 10, hue, 7.0);
            H.slam(v, p, .{ .flash = .{ 1.1, 1.1, hue, 0.18 }, .light = .{ 1.4, H.k3(hue, 2.2), 6.5, 0.35 } });
        },
        else => {},
    }
}
pub fn release(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    if (c.a.style == .irelia_r) for ([_]f32{ -0.14, 0, 0.14 }) |da| {
        v.splinter(H.at(H.wm(c.p), 1.0), H.dir3(c.dir + da), 6.5, 0.18, H.k3(hue, 1.5), 0.24, .cut);
        v.bolt(H.at(H.wm(c.p), 1.0), H.dir3(c.dir + da), 22, 2.0, 0.55, H.tx(T, .dart, .{ .flow = 2, .erode = 0.4 }), 0.3, H.k3(hue, 1.2));
    };
}
fn drawPin(v: *H.Vfx, b: H.Builder, ep: H.Vec2, rad: f32, pulse: f32) void {
    b.ring(ep, @max(0.68, rad * 0.78), 0.085, hue, 0.86);
    b.ring(ep, @max(0.68, rad * 0.78) * 1.08, 0.04, H.m3(hue, H.moon, 0.4), 0.42 + 0.28 * pulse);
    H.dualLine(v, b, H.at(ep, 0.10), H.at(ep, 1.55), 0.046, H.moon, 0.92, 0.086, hue, 0.42 + 0.28 * pulse);
    v.part1(H.at(ep, 1.55), 0.24 + 0.06 * pulse, H.k3(hue, 1.4));
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    _ = g;
    const p = H.wm(k.p);
    const to = H.wm(k.to);
    const d = to.sub(p);
    switch (k.tag) {
        .irelia_w => {
            v.anims.get(k.src).play(&clips.w_rel);
            const charge = @as(f32, @floatFromInt(k.seg)) / 100.0;
            const len = @max(d.len(), 2.4);
            const ang = H.dirAng(d, 0);
            H.lane(v, p, ang, len, .{ .ink_m = .{ 1.20, 0.60, 0.45, .strip }, .lit_m = .{ 1.20, 0.32, H.k3(hue, 1.15), 0.65 + 0.25 * charge, .strip }, .lit_m2 = .{ 0.65, 0.28, H.m3(hue, H.moon, 0.4), 0.85, .trail }, .cut0 = .{ 1.0, len, 0.22 + 0.16 * charge, H.k3(hue, 1.5), 0.24 }, .cut1 = .{ 1.05, len * 0.92, 0.11 + 0.08 * charge, H.k3(H.moon, 1.4), 0.20 }, .flash = .{ 1.0, 1.0, 1.1 + 0.4 * charge, H.m3(H.moon, hue, 0.55), 0.18 }, .bump = 0.14 + 0.12 * charge });
            v.bolt(H.at(p, 1.0), H.dir3(ang), 24, 2.2, 0.65, H.tx(T, .dart, .{ .flow = 2, .erode = 0.4 }), 0.28, H.k3(hue, 1.2));
            for ([_]f32{ 0.25, 0.55, 0.82 }) |f| {
                const sp = p.add(H.Vec2.fromAngle(ang).mul(len * f));
                v.emit(.{ .kind = .glow, .n = 2 + @as(usize, @intFromFloat(charge * 2)), .p = H.at(sp, 1.0), .jitter = 0.35, .dir = H.dir3(ang), .speed = .{ 3, 7 }, .spread = 0.25, .up = 0.6, .grav = 1.5, .drag = 2.5, .life = .{ 0.45, 0.85 }, .s0 = 0.2, .col = H.k3(hue, 1.1), .col2 = H.moon, .spin = 4, .tex = H.tx(T, .feather, .{ .erode = 0.4 }) });
                v.shards(sp, 0.35, 2 + @as(usize, @intFromFloat(charge * 2)), H.style.porcelain, 5.0, 0.16);
            }
        },
        .irelia_e => if (k.seg <= 1) {
            v.splinter(H.at(p, 1.8), .init(0, -1, 0), 1.6, 0.10, H.k3(H.moon, 1.5), 0.16, .cut);
            v.mark(.{ .p = p, .r = 0.85, .ry = 0.85, .dur = 0.55, .col = hue, .a = 0.85, .kind = .vital, .seed = -4.0, .add = 1 });
            H.slam(v, p, .{ .stamp0 = .{ 0.9, 0.9, v.rnd() * 6, H.tx(T, .mark, .{}), 1.0, hue, 0.85, 0.05 }, .stamp1 = .{ 1.0, 1.0, v.rnd() * 6, H.tx(T, .mark_crack, .{}), 1.2, H.m3(hue, H.moon, 0.3), 0.7, 0 }, .flash = .{ 0.9, 0.9, H.m3(H.moon, hue, 0.55), 0.18 }, .emits = &.{.{ .kind = .star, .n = 6, .p = .{ .y = 1.0 }, .jitter = 0.25, .up = 1.1, .drag = 2.5, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = H.k3(hue, 1.5), .col2 = H.moon }} });
            if (k.seg == 1 and d.len() > 0.05) v.flash(H.at(p.lerp(to, 0.5), 0.9), 0.75, H.k3(hue, 1.15), 0.14);
        } else {
            v.anims.get(k.src).play(&clips.e2);
            if (d.len() > 0.05) {
                v.splinter(H.at(to, 1.0), H.dir3(d.angle() + H.pi), d.len(), 0.12, H.k3(H.moon, 1.65), 0.24, .cut);
                H.lane(v, p, d.angle(), d.len(), .{ .lit_m = .{ 0.45, 0.35, hue, 0.78, .trail }, .cut0 = .{ 1.0, d.len(), 0.22, H.k3(hue, 1.65), 0.28 }, .stamp0 = .{ 0.42, H.tx(T, .link, .{}), 0.48, H.k3(hue, 1.15), 1.0 }, .sprite = .{ d.len() * 0.5, 1.0, H.tx(T, .link_glow, .{ .erode = 0.5 }), 0.7, 2.0, 0.26, H.k3(hue, 1.25), 1, 0.35 }, .flash = .{ d.len() * 0.5, 1.0, 1.4, H.m3(H.moon, hue, 0.55), 0.22 }, .light = .{ d.len() * 0.5, 1.2, H.k3(hue, 2.0), d.len() * 0.5 + 2.5, 0.26 }, .bump = 0.24 });
                for ([2]H.Vec2{ p, to }) |ep| v.emit(.{ .kind = .star, .n = 6, .p = H.at(ep, 1.0), .jitter = 0.25, .up = 1.2, .drag = 2, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = H.k3(hue, 1.6), .col2 = H.moon });
            } else H.slam(v, p, .{ .sprite = .{ 1.0, H.tx(T, .link_glow, .{ .erode = 0.5 }), 0.6, 1.7, 0.24, H.k3(hue, 1.2), 1, 0.3 }, .flash = .{ 1.0, 1.2, H.m3(H.moon, hue, 0.55), 0.22 }, .emits = &.{.{ .kind = .star, .n = 8, .p = .{ .y = 1.0 }, .jitter = 0.3, .up = 1.2, .drag = 2, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = H.k3(hue, 1.6), .col2 = H.moon }}, .bump = 0.20 });
        },
        .irelia_cage => H.slam(v, p, .{ .swirl = .{ H.mm(H.data.irelia.cage_r) * 0.95, 1.0, 0.42, 0.07 }, .s0 = .{ H.mm(H.data.irelia.cage_r), 0.50, hue }, .dial = .{ H.mm(H.data.irelia.cage_r), 0.9, hue, 1 }, .stamp0 = .{ H.mm(H.data.irelia.cage_r), H.mm(H.data.irelia.cage_r), v.rnd() * 6, H.tx(T, .field, .{}), 1.2, hue, 0.8, 0.08 }, .stamp1 = .{ H.mm(H.data.irelia.cage_r) * 0.85, H.mm(H.data.irelia.cage_r) * 0.85, 0, H.tx(T, .field_ring, .{ .erode = -0.3 }), 0.6, H.k3(H.m3(hue, H.moon, 0.3), 1.05), 0.85, -0.3 }, .teeth = .{ H.mm(H.data.irelia.cage_r), 10, H.style.porcelain, 0.22, 0.95, 0.15 }, .light = .{ 1.4, H.k3(hue, 2.2), H.mm(H.data.irelia.cage_r) + 2.0, 0.40 }, .bump = 0.25 }),
        else => {},
    }
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: *const H.game.comp.Hero, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = .{ e, face };
    const pk = &h.kit.irelia;
    const tc = H.state.color(@intCast(team));
    const def = H.data.hero(h.kind);
    if (st.clip) |c| if (H.swingWin(c, st.clip_t, 0.28, 0.16)) {
        const big = c == &clips.r or c == &clips.w_rel;
        H.ribbons(v, b, st, swing_tex, big or H.inClips(c, &.{ &clips.attack_a, &clips.q, &clips.e, &clips.e2 }), big or H.inClips(c, &.{ &clips.attack_b, &clips.q, &clips.e, &clips.e2 }), 22, if (big) 0.38 else 0.26, 0.24, hue, H.m3(hue, H.moon, 0.45), 1.25);
    };
    if (dash != null) H.ribbons(v, b, st, swing_tex, true, true, 18, 0.26, 0.20, hue, H.m3(hue, H.moon, 0.45), 1.1);
    if (pk.stacks > 0) {
        const sc = if (pk.stacks >= 4) H.m3(hue, H.gold, 0.35) else hue;
        const sa = 0.55 + 0.35 * (@as(f32, @floatFromInt(pk.stacks)) / 4.0);
        H.hands(v, b, st.out, 0.028 + 0.012 * (@as(f32, @floatFromInt(pk.stacks)) / 4.0), sc, sa, sc, sa);
        if (pk.stacks >= 4) v.emit(.{ .kind = .star, .n = v.rate(10, dt), .p = H.at(p, 1.2), .jitter = 0.55, .up = 0.9, .drag = 1.5, .life = .{ 0.3, 0.6 }, .s0 = 0.09, .col = H.k3(hue, 1.4), .col2 = H.gold });
    }
    if (pk.w_t > 0) {
        const f = H.frac(pk.w_t, H.data.irelia.w_max_hold);
        H.stripCast(b, p, pk.w_dir, H.mm(def.abilities[1].range), 1.2, tc, 0.20 + 0.26 * f, f);
        b.ring(p, 1.45, 0.10, H.moon, 0.80);
        b.decalX(p, 1.45, 1.45, hue, 0.45, .dial, v.time * 2.5, 1, 0.07, 1, 0, 1);
    }
    const e_rad = H.mm(def.abilities[2].radius);
    if (pk.e1_t > 0) drawPin(v, b, H.wm(pk.e1_p), e_rad, 0.35 + 0.25 * @sin(v.time * 7.0));
    if (pk.e_snap_t > 0) {
        const prog = H.frac(pk.e_snap_t, H.data.irelia.e_snap_delay);
        const p1 = H.wm(pk.e1_p);
        const p2 = H.wm(pk.e2_p);
        const seg = p2.sub(p1);
        const len = seg.len();
        drawPin(v, b, p1, e_rad, 0.5 + 0.5 * prog);
        drawPin(v, b, p2, e_rad, 0.5 + 0.5 * prog);
        if (len > 0.05) {
            H.decal2(b, p1.lerp(p2, 0.5), len * 0.5, e_rad, seg.angle(), 0, .strip, H.style.ink, 0.45 + 0.20 * prog, 0.06, 0, tc, 0.22 + 0.26 * prog, 0.06, 0, 0);
            b.decalX(p1.lerp(p2, 0.5), len * 0.56, e_rad * 1.15, H.m3(hue, H.moon, 0.35 + 0.45 * prog), 0.72 + 0.24 * prog, .trapezoid, seg.angle(), 1.0, 0.06, 1, prog, 0);
            H.dualLine(v, b, H.at(p1, 0.88), H.at(p2, 0.88), 0.05 + 0.04 * prog, hue, 0.62 + 0.34 * prog, 0.02 + 0.024 * prog, H.moon, 0.78 + 0.20 * prog);
            v.part1(H.at(p1.lerp(p2, 0.5 * prog * prog), 0.90), 0.22 + 0.14 * prog, H.k3(H.m3(hue, H.moon, prog), 1.5));
            v.part1(H.at(p2.lerp(p1, 0.5 * prog * prog), 0.90), 0.22 + 0.14 * prog, H.k3(H.m3(hue, H.moon, prog), 1.5));
        } else {
            b.ring(p1, e_rad * (1.0 - 0.45 * prog), 0.08, H.m3(hue, H.moon, prog), 0.75 + 0.20 * prog);
            v.part1(H.at(p1, 0.90), 0.28 + 0.18 * prog, H.k3(hue, 1.5));
        }
    }
    for (pk.mark_dst, pk.mark_t) |md, mt| if (mt > 0) if (H.visPos(v, g, md, true)) |tp| {
        b.decalX(tp, 1.42, 1.42, H.style.ink, 0.78, .vital, v.time * 0.4, 0, 0.055, 0, 0, -4.0);
        b.decalX(tp, 1.36, 1.36, H.m3(H.gold, H.moon, 0.55), 1.0, .vital, v.time * 0.4, 0, 0.072, 1, 0, -4.0);
        const cy = H.topY(g, md, 0.46);
        for ([_]H.Vec2{ .{ .x = 0.36, .y = 0 }, .{ .x = 0, .y = 0.36 } }) |ax| for ([_]H.Vec2{ tp.add(ax), tp.sub(ax) }) |sp| for ([_]f32{ cy + 0.36, cy - 0.36 }) |yy| v.line(b, H.at(tp, yy), H.at(sp, cy), 0.036, H.m3(H.gold, H.moon, 0.55), 0.95);
        v.line(b, H.at(tp, cy - 0.37), H.at(tp, cy + 0.37), 0.05, H.m3(H.moon, H.gold, 0.4), 0.98);
        v.part1(H.at(tp, cy), 0.34, H.k3(H.gold, 1.7));
        v.part1(H.at(tp, cy), 0.44, H.k3(hue, 0.9));
    };
    if (pk.cage_t > 0) H.arenaLive(v, b, H.wm(pk.cage_p), H.mm(H.data.irelia.cage_r), dt, .{ .ring = .{ 0.12, hue, 0.72 }, .dial = .{ H.moon, 0.32, -v.time * 0.6 }, .col = .{ 8, v.time * 0.8, 0.15, 1.85, 0.048, H.m3(H.style.vfx_pal.sky, H.moon, 0.45), 0.92 }, .tip = .{ 0.22, H.k3(H.style.vfx_pal.sky, 1.6) }, .motes = .{ 0.2, 10, 0.8, hue, 2.2 } });
}
pub fn hit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    _ = crit;
    H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, 1, .{ .cut = .{ 0.4, 0.4, 1.8, 0.16, H.k3(hue, 1.5), 0.18, 0 }, .sprite = .{ H.tx(T, .chime, .{ .erode = 0.5 }), if (st == .irelia_r) 1.3 else 0.95, 0.4, 0.2, H.k3(hue, 1.2), 1, 0.5 }, .glow = .{ 2, 0.15, 0, 0, 0.8, 1.5, 2.5, 0.4, 0.7, 0.16, hue, 1.1, hue, 4, H.tx(T, .quill, .{ .erode = 0.35 }) }, .star = .{ 4, 0.25, 1.0, 2.5, 0.20, 0.42, 0.14, hue, 1.5, H.moon } });
}

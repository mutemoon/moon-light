const H = @import("recipes_hit.zig");
const clips = @import("clips_riven.zig");
const hue = H.hueOf(.riven);
const T = H.vfx.vt.riven;
const S = H.vfx.vt.shared;
const swing_tex = H.tx(T, .swing, .{});

fn ultOn(g: *H.Game, e: H.game.Entity) bool {
    return if (g.w.get(e, .hero)) |h| h.kit.riven.ult_t > 0 else false;
}
pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    const p = H.wm(c.p);
    switch (c.a.style) {
        .riven_q => {
            const h = g.w.get(c.src, .hero) orelse return;
            const stage = if (c.variant > 0) c.variant else h.kit.riven.q_stage;
            const st = v.anims.get(c.src);
            st.play((&[_]*const H.rig.Clip{ &clips.q, &clips.q2, &clips.q3 })[@min(stage, 2)]);
            if (stage >= 2) {
                st.nt = 0;
                v.mark(.{ .p = p, .r = 1.25, .ry = 0, .dur = 0.24, .col = H.style.ink, .a = 0.48, .kind = .ring, .param = 0.20, .add = 0 });
                v.splinter(H.at(p, 0.15), .init(0, 1, 0), 1.65, 0.16, H.k3(hue, 1.35), 0.16, .cut);
                H.slam(v, p, .{ .s0 = .{ 1.45, 0.22, H.m3(hue, H.moon, 0.25) }, .emits = &.{ .{ .kind = .sliver, .n = 8, .p = .{ .y = 0.12 }, .jitter = 0.22, .flat = true, .dir = H.aim3(c.dir + H.pi, 0.45), .speed = .{ 3.2, 5.8 }, .spread = 0.65, .grav = 6, .drag = 3.5, .life = .{ 0.16, 0.26 }, .s0 = 0.04, .col = H.k3(hue, 1.55), .stretch = 0.045 }, .{ .kind = .smoke, .n = 4, .p = .{ .y = 0.15 }, .jitter = 0.28, .flat = true, .dir = H.dir3(c.dir + H.pi), .speed = .{ 1.8, 3.2 }, .spread = 0.75, .up = 0.35, .drag = 4.2, .life = .{ 0.16, 0.26 }, .s0 = 0.22, .s1 = 0.46, .col = H.k3(H.style.slate, 0.85), .alpha = 0.32, .add = 0, .tex = H.tx(S, .dust, .{ .erode = 0.5 }) } } });
            } else H.slam(v, p, .{ .flash = .{ 1.0, 0.65, hue, 0.14 }, .emits = &.{.{ .kind = .spark, .n = 6, .p = .{ .y = 1.0 }, .jitter = 0.25, .dir = H.dir3(c.dir), .speed = .{ 2, 4 }, .life = .{ 0.16, 0.28 }, .s0 = 0.04, .col = H.k3(hue, 1.7), .col2 = H.moon }} });
        },
        .riven_w => {
            v.anims.get(c.src).play(&clips.w);
            v.motes(H.at(p, 0.5), 10, 0.8, hue, 2.5);
        },
        .riven_r => {
            v.anims.get(c.src).play(if (ultOn(g, c.src)) &clips.r2 else &clips.r);
            v.halo(H.at(p, 1.3), 1.35, H.k3(hue, 1.6), 0.24);
        },
        else => v.anims.get(c.src).play(clips.casts[c.slot]),
    }
}
pub fn release(v: *H.Vfx, g: *H.Game, c: anytype) void {
    const p = H.wm(c.p);
    if (c.a.style == .riven_w) {
        const r: f32 = if (ultOn(g, c.src)) 3.6 else 3.0;
        H.slam(v, p, .{ .swirl = .{ r * 0.96, 0.9, 0.48, 0.07 }, .s0 = .{ r, 0.35, hue }, .s1 = .{ r * 0.65, 0.26, H.moon }, .stamp0 = .{ r, r, 0, H.tx(T, .quake, .{ .erode = -0.3 }), 0.5, H.k3(hue, 1.1), 0.95, -0.15 }, .stamp1 = .{ r * 0.95, r * 0.95, v.rnd() * 6, H.tx(T, .quake_wave, .{}), 1.0, hue, 0.7, 0.05 }, .fiss = .{ 6, 0, r * 0.85, 0.34, 1.2, hue, hue }, .tiles0 = .{ r * 0.55, 0, H.pi, 8, H.style.slate, 0.36, 0.85, 0.02 }, .flash = .{ 0.9, 1.3, H.m3(hue, H.moon, 0.4), 0.20 }, .light = .{ 1.2, H.k3(hue, 2.1), r + 2.2, 0.32 }, .bump = 0.22 });
    } else if (c.a.style == .riven_e) {
        if (g.w.get(c.src, .hero)) |h| if (h.cast.slot >= 4) v.anims.get(c.src).play(&clips.e);
        v.mark(.{ .p = p.add(H.Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.6, .ry = 0.55, .dur = 0.24, .col = hue, .a = 0.70, .kind = .trail, .rot = c.dir, .add = 1 });
        v.flecks(H.at(p, 0.9), H.dir3(c.dir + H.pi), 8, hue, 6.0);
        H.slam(v, p, .{ .halo = .{ 1.0, 0.95, H.k3(hue, 1.3), 0.22 }, .stamp0 = .{ 1.2, 1.2, v.rnd() * 6, H.tx(T, .glaze, .{}), 0.9, H.m3(hue, H.moon, 0.3), 0.8, 0 }, .sprite = .{ 1.0, H.tx(T, .glaze_sheen, .{ .erode = 0.5, .flow = 0.4 }), 0.9, 1.4, 0.4, H.k3(hue, 0.9), 0.8, 0.2 } });
    }
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    const p = H.wm(k.p);
    const to = H.wm(k.to);
    const dir = to.sub(p);
    const ang = H.dirAng(dir, if (g.w.get(k.src, .pos)) |sp| sp.face else 0);
    switch (k.tag) {
        .riven_q => {
            const ult_on = ultOn(g, k.src);
            const hit_r = H.mm(if (k.seg >= 2) H.data.hero(.riven).abilities[0].radius + 60.0 else H.data.hero(.riven).abilities[0].radius) * (if (ult_on) @as(f32, 1.25) else 1.0);
            if (k.seg < 2) {
                H.lane(v, p, ang, @max(dir.len(), hit_r * 1.4), .{ .lit_m = .{ hit_r, 0.26, hue, 0.55, .trail }, .cut0 = .{ 1.0, @max(dir.len(), hit_r), 0.18, H.k3(H.moon, 1.3), 0.20 } });
                v.stamp(p.lerp(to, 0.5), @max(dir.len() * 0.5 + hit_r * 0.4, hit_r), hit_r * 0.65, ang, H.tx(T, .dash, .{}), 0.3, H.k3(hue, 1.05), 0.9, 0);
                v.emit(.{ .kind = .glow, .n = 3 + 2 * @as(usize, k.seg), .p = H.at(p.lerp(to, 0.7), 1.0), .jitter = 0.3, .dir = H.dir3(ang), .speed = .{ 2, 5 }, .spread = 0.5, .grav = 4, .drag = 2, .life = .{ 0.4, 0.7 }, .s0 = 0.14, .col = H.k3(hue, 1.2), .col2 = H.moon, .spin = 6, .tex = H.tx(T, .broken, .{ .erode = 0.35 }) });
                v.emit(.{ .kind = .sliver, .n = 10, .p = H.at(p.lerp(to, 0.6), 0.9), .jitter = 0.35, .dir = H.dir3(ang), .speed = .{ 5, 8 }, .drag = 6, .life = .{ 0.14, 0.22 }, .s0 = 0.04, .col = H.k3(hue, 1.6), .stretch = 0.05 });
            } else {
                const st = v.anims.get(k.src);
                if (st.clip == &clips.q3 and st.clip_t < clips.q3.hit) st.clip_t = clips.q3.hit;
                const core_col = if (ult_on) H.m3(hue, H.gold, 0.22) else hue;
                const fwd = H.Vec2.fromAngle(ang);
                const impact_p = to.add(fwd.mul(0.55));
                v.mark(.{ .p = impact_p, .r = hit_r * 0.95, .ry = hit_r * 0.95, .dur = 0.90, .col = H.style.ink, .a = 0.68, .kind = .scorch, .rot = ang, .add = 0, .height = 0.045, .tex = H.tx(T, .slam_cracks, .{}).layer + 1 });
                v.splinter(H.at(impact_p, 2.35).sub(H.dir3(ang).mul(1.15)), H.aim3(ang, -1.85), 2.75, 0.24, H.k3(H.m3(core_col, H.moon, 0.35), 1.55), 0.18, .cut);
                for ([_]f32{ -2.48, -1.36, -0.44, 0.38, 1.26, 2.34 }, 0..) |da, i| v.fissure(impact_p, ang + da, hit_r * (if (i % 2 == 0) @as(f32, 0.96) else 0.72), 0.36, 1.05, if (i == 2 or i == 3) H.m3(core_col, H.moon, 0.20) else core_col);
                H.slam(v, impact_p, .{ .swirl = .{ hit_r * 0.70, 0.72, 0.44, 0.04 }, .s0 = .{ hit_r * 1.04, 0.24, core_col }, .s1 = .{ hit_r * 0.54, 0.18, H.m3(core_col, H.moon, 0.40) }, .stamp0 = .{ hit_r * 0.92, hit_r * 0.92, ang, H.tx(T, .slam_cracks, .{ .erode = -0.22 }), 0.58, H.k3(core_col, 1.25), 0.90, 0.0 }, .shell = .{ .kind = .blade, .c = H.at(to.sub(fwd.mul(0.85)), 1.35), .r = 1.55, .h = 0.48, .dir = ang, .half = 0.72, .roll = H.pi * 0.48, .tilt = -0.06, .dur = 0.22, .col = H.k3(core_col, 1.35), .col2 = H.style.ink, .a = 0.96, .tex = H.tx(T, .dash_third, .{ .erode = 0.45, .flow = -1.6 }), .ramp = &H.vfx.ramp.strike, .s0 = 0.78, .ink = true, .rim = 1.45 }, .sprite = .{ 0.28, H.tx(T, .hit, .{ .erode = 0.5 }), 0.55, hit_r * 0.85, 0.18, H.k3(core_col, 1.35), 0.95, 0.15 }, .tiles0 = .{ hit_r * 0.52, ang, H.pi * 0.95, 8, H.style.slate, 0.36, 0.80, 0.01 }, .shards0 = .{ 0.45, 9, H.style.soot, 6.4, 0.20 }, .shards1 = .{ 0.40, 7, core_col, 6.8, 0.16 }, .flecks = .{ 0.25, 16, H.m3(core_col, H.moon, 0.30), 8.2 }, .flash = .{ 0.38, 1.05, core_col, 0.15 }, .light = .{ 0.85, H.k3(core_col, 1.9), hit_r + 1.8, 0.26 }, .emits = &.{ .{ .kind = .glow, .n = 8, .p = .{ .y = 0.30 }, .jitter = 0.50, .up = 2.8, .speed = .{ 2.0, 5.4 }, .spread = 0.45, .grav = 5.5, .drag = 2.0, .life = .{ 0.32, 0.58 }, .s0 = 0.14, .col = H.k3(core_col, 1.30), .col2 = H.moon, .spin = 5, .tex = H.tx(T, .broken, .{ .erode = 0.35 }) }, .{ .kind = .smoke, .n = 6, .p = .{ .y = 0.16 }, .jitter = 0.50, .flat = true, .up = 0.45, .speed = .{ 2.4, 4.4 }, .spread = 0.85, .drag = 3.6, .life = .{ 0.24, 0.42 }, .s0 = 0.30, .s1 = 0.68, .col = H.k3(H.style.slate, 0.85), .alpha = 0.32, .add = 0, .tex = H.tx(S, .dust, .{ .erode = 0.5 }) } } });
            }
        },
        .riven_r => if (k.seg == 0) H.slam(v, p, .{ .dial = .{ 1.5, 0.75, H.m3(hue, H.gold, 0.3), 1 }, .stamp0 = .{ 1.5, 1.5, 0, H.tx(T, .moon_field, .{}), 0.9, H.m3(hue, H.gold, 0.3), 0.75, 0.12 }, .sprite = .{ 1.3, H.tx(T, .reforge, .{ .erode = 0.5 }), 0.8, 2.2, 0.3, H.k3(hue, 1.2), 1, 0 }, .motes = .{ 0.4, 18, 1.8, hue, 4.0 }, .flash = .{ 1.3, 1.5, hue, 0.22 }, .light = .{ 1.5, H.k3(hue, 2.2), 6.5, 0.38 }, .bump = 0.24 }) else {
            const wave_ang = k.to.angle();
            const d = H.Vec2.fromAngle(wave_ang);
            const range_m = H.mm(H.data.hero(.riven).abilities[3].range);
            const half_ang = H.data.riven.r_angle;
            v.mark(.{ .p = p, .r = range_m, .ry = range_m, .dur = 0.75, .col = H.style.ink, .a = 0.46, .kind = .cone, .rot = wave_ang, .param = half_ang, .add = 0 });
            for ([_]f32{ 4.4, 7.6, range_m }, 0..) |rr, idx| {
                const fi: f32 = @floatFromInt(idx);
                v.arc(p, rr, wave_ang, half_ang, 0.26, if (idx % 2 == 0) hue else H.moon, 1.35, 0.90);
                v.mark(.{ .p = p.add(d.mul((rr / 0.9) * 0.36)), .r = rr / 0.9, .ry = rr / 0.9, .dur = 0.42, .delay = 0.05 * fi, .col = H.k3(H.m3(hue, H.moon, 0.2 * fi), 1.1), .a = 1.0, .kind = .scorch, .rot = wave_ang - H.pi * 0.5, .height = 0.09, .tex = H.tx(T, .moon_cut, .{}).layer + 1 });
            }
            for ([_]f32{ -0.16, 0, 0.16 }) |da| {
                v.splinter(H.at(p, 1.0), H.dir3(wave_ang + da), range_m, 0.22, H.k3(hue, 1.6), 0.26, .cut);
                v.fissure(p.add(d.mul(1.0)), wave_ang + da * 1.4, range_m - 1.5, 0.36, 1.1, hue);
            }
            v.flecks(H.at(p.add(d.mul(4.5)), 0.8), H.dir3(wave_ang), 18, H.moon, 9.0);
            v.emit(.{ .kind = .glow, .n = 14, .p = H.at(p.add(d.mul(5)), 1.5), .jitter = 3, .up = 0.2, .grav = 0.4, .drag = 1.5, .life = .{ 0.8, 1.4 }, .s0 = 0.14, .col = H.k3(H.moon, 0.9), .col2 = hue, .spin = 2, .tex = H.tx(T, .snow, .{ .erode = 0.4 }) });
            v.flash(H.at(p.add(d.mul(2.0)), 1.0), 1.6, hue, 0.22);
            v.bump(p, 0.34);
        },
        else => {},
    }
}

pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: *const H.game.comp.Hero, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = .{ g, e, face };
    const sk = &h.kit.riven;
    if (st.clip) |c| if (H.inClips(c, &.{ &clips.attack_a, &clips.attack_b, &clips.q, &clips.q2, &clips.q3, &clips.r2 })) {
        const is_q3 = c == &clips.q3;
        const big = sk.ult_t > 0 or is_q3 or c == &clips.r2;
        if (H.envRibbon(v, b, swing_tex, &st.trail, st.nt, if (is_q3) 34 else 24, st.clip_t - c.hit, -0.11, if (is_q3) 0.14 else 0.18, 14, 10, if (big) 0.54 else 0.34, if (is_q3) 0.26 else 0.24, if (sk.ult_t > 0) H.m3(hue, H.gold, 0.25) else H.m3(hue, H.moon, 0.30), if (big) 1.5 else 1.1) > 0 and st.nt >= 3 and is_q3) {
            _ = H.envRibbon(v, b, swing_tex, &st.trail, st.nt, 24, st.clip_t - c.hit, -0.10, 0.08, 16, 14, 0.18, 0.28, H.m3(hue, H.moon, 0.55), 1.45);
            if (st.clip_t < c.hit) if (st.out) |o| {
                v.part1(o.head, 0.24, H.k3(hue, 1.4));
                v.emit(.{ .kind = .spark, .n = v.rate(36, dt), .p = o.head, .jitter = 0.08, .up = 0.4, .speed = .{ 1.5, 3.0 }, .life = .{ 0.10, 0.18 }, .s0 = 0.035, .col = H.k3(hue, 1.65), .col2 = H.moon });
            };
        }
    };
    if (h.cast.slot == 1) {
        const f = H.castFrac(h, 1);
        const wr: f32 = if (sk.ult_t > 0) 3.6 else 3.0;
        const tc = H.state.color(@intCast(team));
        b.ring(p, wr, 0.08, tc, 0.55 + 0.35 * f);
        b.decalX(p, wr * f, wr * f, tc, 0.28, .ring, 0, 0.06, 0.05, 1, 0, 0);
    }
    if (sk.passive_stacks > 0) {
        H.orbitOrbs(v, p, sk.passive_stacks, 3, 3.5, 0.85, 1.15, 0.18, H.k3(hue, 1.35));
        for (0..@min(sk.passive_stacks, 3)) |i| v.emit(.{ .kind = .glow, .n = v.rate(2, dt), .p = H.at(p.add(H.Vec2.fromAngle(v.time * 3.5 + @as(f32, @floatFromInt(i)) * (H.pi * 2.0 / 3.0)).mul(0.85)), 1.15), .life = .{ 0.3, 0.3 }, .s0 = 0.3, .col = H.k3(hue, 1.1), .spin = 2, .tex = H.tx(T, .focus, .{ .erode = 0.5 }) });
        if (st.out) |o| v.line(b, o.grip, o.head, 0.032, hue, 0.78);
    }
    if (sk.ult_t > 0) {
        b.ring(p, 1.35, 0.07, hue, 0.50 + 0.20 * (0.5 + 0.5 * @sin(v.time * 5.0)));
        if (st.out) |o| {
            const ext = o.head.add(o.head.sub(o.grip).norm().mul(0.85));
            v.line(b, o.grip, ext, 0.056, hue, 0.88);
            v.line(b, o.head, ext, 0.028, H.moon, 0.92);
        }
        v.motes(H.at(p, 1.0), v.rate(10, dt), 0.9, hue, 1.6);
    }
    if (dash) |d| {
        b.decalX(p.sub(H.Vec2.fromAngle(d).mul(1.2)), 1.6, 0.45, hue, 0.70, .trail, d, 0, 0.5, 1, 0, 1);
        if (v.rate(9, dt) > 0) v.stamp(p.sub(H.Vec2.fromAngle(d).mul(1.0)), 1.2, 0.5, d, H.tx(T, .dash, .{}), 0.35, hue, 0.8, 0);
        v.emit(.{ .kind = .spark, .n = v.rate(26, dt), .p = H.at(p, 0.9), .jitter = 0.2, .dir = H.dir3(d + H.pi), .speed = .{ 2, 5 }, .life = .{ 0.14, 0.26 }, .s0 = 0.04, .col = H.k3(hue, 1.7), .col2 = H.moon });
    }
}
pub fn hit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    const col = if (st == .riven_r) H.m3(hue, H.moon, 0.35) else hue;
    H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, 1, .{ .cut = .{ 0.5, 0.3, if (st == .riven_r) 2.5 else 1.8, 0.22, H.k3(col, 1.5), 0.20, 0 }, .halo = .{ 1.0, col, 1.4, 0.20 }, .flecks = .{ if (crit) 9 else 6, 0, col, 7.0, 0 }, .glow = .{ if (crit) 4 else 2, 0.15, 2, 4, 0, 5, 2, 0.35, 0.6, 0.13, col, 1.2, H.moon, 6, H.tx(T, .broken, .{ .erode = 0.35 }) }, .shards = if (st == .riven_w) .{ 0.3, 3, H.style.slate, 3.8, 0.12 } else null });
}

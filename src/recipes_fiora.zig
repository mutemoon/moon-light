const H = @import("recipes_hit.zig");
const clips = @import("clips_fiora.zig");
const hue = H.hueOf(.fiora);
const T = H.vfx.vt.fiora;
const parry_hold: H.vfx.Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.35, .a = 0, .s = 0.6 }, .{ .t = 0.08, .k = 1.3, .s = 1 }, .{ .t = 0.3, .k = 0.9, .h = 0.2, .a = 0.75 }, .{ .t = 0.85, .k = 1.05, .h = 0.1, .a = 0.85 }, .{ .t = 1, .k = 1.3, .a = 0.4, .s = 1.04 } } };
const parry_sys: H.vfx.sys.System = .{ .dur = 0.36, .loop = true, .beats = &.{
    .{ .every = 0.045, .pt = .grip, .col = .b, .k = 1.5, .col2 = .a, .what = .{ .emit = .{ .kind = .spark, .n = 1, .p = .{}, .jitter = 0.18, .up = 0.9, .drag = 2.2, .life = .{ 0.18, 0.35 }, .s0 = 0.035, .col = H.gold } } },
    .{ .pt = .head, .col = .b, .k = 1.2, .what = .{ .sprite = .{ .tex = H.tx(H.vfx.vt.shared, .star, .{}), .s0 = 0.15, .s1 = 0.5, .dur = 0.16, .a = 0.9, .spin = 2 } } },
    .{ .at = 0.18, .pt = .grip, .col = .c, .k = 1.1, .what = .{ .sprite = .{ .tex = H.tx(H.vfx.vt.shared, .wisp, .{}), .s0 = 0.2, .s1 = 0.45, .dur = 0.18, .a = 0.6 } } },
} };
pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    const st = v.anims.get(c.src);
    if (c.a.style == .fiora_q) st.snapFace(c.dir);
    st.play(clips.casts[c.slot]);
    const p = H.wm(c.p);
    switch (c.a.style) {
        .fiora_w => H.slam(v, p, .{ .halo = .{ 1.0, 1.1, H.k3(H.gold, 1.4), 0.35 }, .flash = .{ 1.0, 0.9, H.gold, 0.16 } }),
        .fiora_e => v.flecks(H.at(p, 1.0), H.dir3(c.dir), 6, H.gold, 5.5),
        .fiora_r => H.slam(v, p, .{ .dial = .{ 2.8, 0.7, H.gold, 1 }, .flash = .{ 1.2, 1.3, H.gold, 0.22 } }),
        else => {},
    }
}
pub fn release(v: *H.Vfx, g: *H.Game, c: anytype) void {
    _ = g;
    if (c.a.style == .fiora_q) v.anims.get(c.src).snapFace(c.dir);
}
fn qTargetHeight(g: *H.Game, to_sim: H.Vec2) f32 {
    var best_d: f32 = 80.0;
    var best_h: f32 = 1.4;
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |row| {
        const u = row.get(.unit);
        if (!u.alive and u.kind != .hero and !u.kind.structure()) continue;
        const d = row.get(.pos).p.dist(to_sim);
        if (d < best_d) {
            best_d = d;
            best_h = if (u.kind == .hero) 2.0 else if (u.kind == .core) 3.4 else if (u.kind.structure()) 2.6 else @max(0.95, u.radius / H.map.unit_per_m * 1.65);
        }
    }
    return best_h;
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    const p = H.wm(k.p);
    const to = H.wm(k.to);
    const ang = H.dirAng(to.sub(p), 0);
    switch (k.tag) {
        .fiora_q => {
            if (k.seg < 1) return;
            const s_ang = H.dirAng(to.sub(p), if (g.w.get(k.src, .pos)) |sp| sp.face else 0);
            const st = v.anims.get(k.src);
            st.snapFace(s_ang);
            st.play(&clips.q);
            st.clip_t = 0.08;
            v.beam(.{ .owner = k.src, .p0 = H.at(p, 2.05), .p1 = H.at(to, qTargetHeight(g, k.to)), .bind_weapon = true, .shift0 = 0.22, .shift1 = 0.62, .r = 0.16, .core_r = 0.058, .dur = 0.45, .col = H.gold, .col2 = hue, .core_col = H.moon, .tex = H.tx(T, .q_beam, .{ .erode = 0.28 }), .seed = v.rnd() * 10.0, .fallback_dir = s_ang });
        },
        .fiora_vital => {
            const vang = @as(f32, @floatFromInt(k.seg & 3)) * (H.pi * 0.5);
            v.splinter(H.at(p, 1.05), H.dir3(vang), 2.4, 0.14, H.k3(H.gold, 1.6), 0.20, .cut);
            v.flecks(H.at(p, 1.0), H.dir3(vang), 8, hue, 6.5);
            H.slam(v, p, .{ .sprite = .{ 1.1, H.tx(T, .flaw_break, .{ .erode = 0.5 }), 0.6, 1.8, 0.24, H.k3(H.gold, 1.15), 1, 0.3 }, .flash = .{ 1.0, 1.15, H.gold, 0.18 }, .emits = &.{.{ .kind = .star, .n = 6, .p = .{ .y = 1.1 }, .jitter = 0.35, .up = 1.4, .drag = 2.5, .life = .{ 0.25, 0.5 }, .s0 = 0.16, .col = H.k3(H.gold, 1.5), .col2 = H.moon }} });
        },
        .fiora_parry => if (k.seg == 0) H.slam(v, p, .{ .halo = .{ 1.0, 1.25, H.k3(H.gold, 1.4), 0.30 }, .stamp0 = .{ 1.5, 1.5, 0, H.tx(T, .parry, .{ .erode = -0.3 }), 0.4, H.k3(H.gold, 1.05), 0.9, 0.3 }, .flash = .{ 1.0, 0.9, H.moon, 0.16 } }) else {
            v.anims.get(k.src).play(&clips.w_rip);
            const cc = k.seg >= 2;
            const len = @max(to.sub(p).len(), 6.5);
            H.lane(v, p, ang, len, .{ .lit_m = .{ 0.85, 0.32, H.gold, 0.55, .strip }, .lit_m2 = .{ 0.24, 0.24, H.gold, 0.80, .trail }, .cut0 = .{ 1.0, len, if (cc) 0.22 else 0.14, H.k3(H.gold, if (cc) 1.8 else 1.5), 0.24 }, .cut1 = .{ 1.0, len, if (cc) 0.10 else 0.06, H.k3(H.moon, 1.6), 0.20 }, .stamp0 = .{ if (cc) 0.7 else 0.5, H.tx(T, .thrust, .{}), 0.3, H.k3(H.gold, 1.05), 1.0 }, .sprite = .{ 0, 1.0, H.tx(T, .parry_flash, .{ .erode = 0.5 }), 0.6, if (cc) 2.2 else 1.5, 0.2, H.k3(H.gold, 1.15), 1, 0.5 }, .light = .{ 0, 1.1, H.k3(H.gold, 2.2), 5.5, 0.28 }, .bump = if (cc) 0.28 else 0 });
            if (cc) {
                v.fissure(p, ang, len * 0.85, 0.34, 1.0, H.gold);
                v.emit(.{ .kind = .star, .n = 10, .p = H.at(p.add(H.Vec2.fromAngle(ang).mul(2.5)), 1.0), .jitter = 0.6, .up = 1.5, .drag = 2, .life = .{ 0.25, 0.5 }, .s0 = 0.18, .col = H.k3(H.gold, 1.8), .col2 = H.moon });
            }
        },
        .fiora_r => {
            for (0..4) |i| v.splinter(H.at(p, 1.05), H.dir3(@as(f32, @floatFromInt(i)) * (H.pi * 0.5)), 1.8, 0.10, H.k3(H.gold, 1.6), 0.28, .cut);
            if (p.dist(to) > 0.1) v.splinter(H.at(to, 1.05), H.dir3(p.sub(to).angle()), p.dist(to), 0.10, H.k3(H.gold, 1.5), 0.22, .cut);
            H.slam(v, p, .{ .dial = .{ 2.4, 0.8, H.gold, 1 }, .stamp0 = .{ 2.6, 2.6, 0, H.tx(T, .verdict, .{}), 0.9, H.gold, 0.85, 0.125 }, .stamp1 = .{ 2.0, 2.0, H.pi * 0.25, H.tx(T, .verdict_ring, .{ .erode = -0.3 }), 0.5, H.k3(H.gold, 1.1), 0.9, -0.25 }, .flash = .{ 1.1, 1.3, H.gold, 0.22 } });
        },
        .fiora_zone => H.slam(v, p, .{ .s0 = .{ 5.0, 0.55, H.style.ui.good }, .dial = .{ 5.0, 0.9, H.gold, 1 }, .stamp0 = .{ 5.0, 5.0, v.rnd() * 6, H.tx(T, .mend_zone, .{}), 1.4, H.style.ui.good, 0.7, 0.06 }, .motes = .{ 0.3, 24, 3.2, H.style.ui.good, 3.0 }, .emits = &.{.{ .kind = .smoke, .n = 10, .p = .{ .y = 0.4 }, .jitter = 3, .flat = true, .up = 1.0, .drag = 1.5, .life = .{ 0.7, 1.2 }, .s0 = 0.4, .s1 = 0.9, .col = H.k3(H.style.ui.good, 1.0), .alpha = 0.6, .spin = 1, .tex = H.tx(T, .mend_wisp, .{ .flow = 0.2 }) }} }),
        else => {},
    }
}
fn drawVital(v: *H.Vfx, b: H.Builder, tp: H.Vec2, va: f32, r0: f32, r1: f32, param: f32, h0: f32, h1: f32, a1: f32, col: [3]f32, seed: f32, orb_r: f32, orb_h: f32, orb_s: f32, orb_col: [3]f32) void {
    b.decalX(tp, r0, r0, H.style.ink, 0.78, .vital, va, param, h0, 0, 0, seed);
    b.decalX(tp, r1, r1, col, a1, .vital, va, param, h1, 1, 0, seed);
    v.part1(H.at(tp.add(H.Vec2.fromAngle(va).mul(orb_r)), orb_h), orb_s, orb_col);
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: *const H.game.comp.Hero, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = dash;
    const gk = &h.kit.fiora;
    if (st.clip) |c| if (H.inClips(c, &.{ &clips.attack_a, &clips.attack_b, &clips.w_rip, &clips.r }) and (if (c == &clips.w_rip) st.clip_t < 0.26 else @abs(st.clip_t - c.hit) < 0.15)) H.ribbon(v, b, H.tx(T, .swing, .{}), &st.trail, st.nt, 20, if (c == &clips.w_rip or c == &clips.r) 0.30 else 0.22, 0.22, if (gk.e_hits == 1 or c == &clips.w_rip) H.gold else H.m3(H.gold, H.moon, 0.40), 1.25);
    if (gk.e_hits > 0) if (st.out) |o| v.line(b, o.grip, o.head, 0.032, if (gk.e_hits == 1) H.gold else H.moon, 0.88);
    if (gk.parry_t > 0) {
        const f = H.frac(gk.parry_t, H.data.fiora.parry_dur);
        H.stripCast(b, p, gk.parry_dir, 7.5, 0.85, H.state.color(@intCast(team)), 0.22 + 0.24 * f, f);
        b.ring(p, 1.2, 0.10, H.gold, 0.92);
        b.decalX(p, 1.2, 1.2, H.gold, 0.50, .dial, v.time * 3, 1, 0.07, 1, 0, 1);
        v.shellNow(b, .{ .kind = .dome, .c = H.at(p, 0), .r = 1.3, .h = 2.2, .dur = 1, .col = H.gold, .col2 = hue, .a = 0.65, .tex = H.tx(T, .parry_dome, .{ .flow = 0.3 }).masked(H.tx(H.vfx.vt.shared, .pan_cloud, .{}), .{ .scroll = .{ 0.1, 0.35 }, .scale = 1.5 }), .ramp = &parry_hold, .spin = 0.12, .wrap = 3, .rim = 0.9 }, f);
        if (st.out) |o| v.line(b, o.grip, o.head, 0.04, H.gold, 0.95);
        v.hold(&parry_sys, H.vfx.sys.of(g, e, p, face, .{ hue, H.gold, H.moon, H.style.ink }));
    }
    if (gk.zone_t > 0) {
        const zp = H.wm(gk.zone_p);
        b.ring(zp, 5.04, 0.14, H.style.ink, 0.45);
        b.ring(zp, 5.0, 0.16, H.style.ui.good, 0.85);
        b.ring(zp, 5.15, 0.07, H.style.vfx_pal.sky, 0.65);
        b.decalX(zp, 5.0, 5.0, hue, 0.36, .dial, v.time * 0.4, 1, 0.07, 1, 0, 2);
        v.motes(H.at(zp, 0.2), v.rate(14, dt), 3.6, H.style.ui.good, 2.0);
    }
    if (!gk.r_dst.isNone() and gk.r_t > 0) if (H.visPos(v, g, gk.r_dst, false)) |tp| {
        b.ring(tp, 5.0, 0.08, H.style.vfx_pal.sky, 0.32);
        b.ring(tp, 1.44, 0.06, H.m3(H.gold, H.style.vfx_pal.sky, 0.35), 0.55);
        for (0..4) |dir_i| if ((gk.r_mask & (@as(u8, 1) << @intCast(dir_i))) != 0) drawVital(v, b, tp, @as(f32, @floatFromInt(dir_i)) * (H.pi * 0.5), 1.62, 1.56, 0.68, 0.058, 0.076, 1.0, H.m3(H.style.vfx_pal.sky, H.moon, 0.30), 0.0, 1.50, 0.65, 0.34, H.k3(H.style.vfx_pal.sky, 1.8));
    };
    if (!gk.vital_dst.isNone() and gk.vital_t > 0 and !(gk.r_t > 0 and gk.r_dst.eql(gk.vital_dst))) if (H.visPos(v, g, gk.vital_dst, false)) |tp| drawVital(v, b, tp, @as(f32, @floatFromInt(gk.vital_dir)) * (H.pi * 0.5), 1.46, 1.42, 0.72, 0.055, 0.072, 0.98, H.m3(H.gold, H.style.vfx_pal.orange_fire, 0.45), 1.0, 1.36, 0.55, 0.30 + 0.06 * (0.5 + 0.5 * @sin(v.time * 7.0)), H.k3(H.gold, 1.7));
}
pub fn hit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    const col = if (crit or st == .fiora_e or st == .fiora_r) H.gold else hue;
    if (st == .fiora_q) H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, 1, .{ .flash = .{ 0.48, col, 0.14 }, .flecks = .{ 4, 0, col, 6.5, 0 } }) else H.runStrike(v, at_p, p, fwd, push, size, 1, 0, false, false, 1, .{ .cut = .{ 0, 0, 2.1, 0.12, H.k3(col, 1.6), 0.18, 0 }, .flash = .{ 0.9, col, 0.16 }, .flecks = .{ 6, 0, col, 7.5, 0 }, .sprite = if (st == .fiora_e) .{ H.tx(T, .flurry, .{ .erode = 0.5 }), 0.5, 1.3, 0.18, H.k3(col, 1.15), 1, 0 } else .{ H.tx(T, .flurry_star, .{ .erode = 0.5 }), 0.4, 1.1, 0.16, H.k3(col, 1.15), 1, 0.4 } });
}

const H = @import("recipes_hit.zig");
const hero_anim = @import("hero_anim.zig");
const zon_play = H.zon_play;
const fx_mods = .{ @import("recipes_warden.zig"), @import("recipes_ash.zig"), @import("recipes_aatrox.zig"), @import("recipes_riven.zig"), @import("recipes_fiora.zig"), @import("recipes_irelia.zig"), @import("recipes_camille.zig"), @import("recipes_darius.zig"), @import("recipes_mordekaiser.zig"), @import("recipes_volibear.zig"), @import("recipes_sett.zig") };

fn kindOf(g: *H.Game, e: H.game.Entity) H.data.HeroKind {
    return if (g.w.get(e, .hero)) |h| h.kind else .warden;
}
fn kitHeroIdx(tag: anytype) usize {
    return switch (tag) {
        .reassemble => 0,
        .plant, .perch, .slash, .vault, .launch, .ash_end => 1,
        .aatrox_q, .aatrox_tether, .aatrox_pull, .aatrox_ult => 2,
        .riven_q, .riven_r => 3,
        .fiora_q, .fiora_vital, .fiora_parry, .fiora_zone, .fiora_r => 4,
        .irelia_w, .irelia_e, .irelia_cage => 5,
        .camille_q, .camille_hook, .camille_cage => 6,
        .darius_q, .darius_e, .darius_r => 7,
        .mordekaiser_aura, .mordekaiser_q, .mordekaiser_w, .mordekaiser_e, .mordekaiser_realm => 8,
        .volibear_w, .volibear_e, .volibear_r => 9,
        .sett_w, .sett_e, .sett_r => 10,
    };
}

fn heroHit(v: *H.Vfx, st: H.data.Style, at_p: H.Vec3, p: H.Vec2, fwd: H.Vec3, push: f32, size: f32, crit: bool) void {
    const idx: usize = switch (st) {
        .riven_q, .riven_w, .riven_e, .riven_r => 3,
        .fiora_q, .fiora_w, .fiora_e, .fiora_r => 4,
        .irelia_q, .irelia_w, .irelia_e, .irelia_r => 5,
        .camille_q, .camille_w, .camille_e, .camille_r => 6,
        .darius_q, .darius_w, .darius_e, .darius_r => 7,
        .mordekaiser_q, .mordekaiser_w, .mordekaiser_e, .mordekaiser_r => 8,
        .volibear_q, .volibear_w, .volibear_e, .volibear_r => 9,
        .sett_q, .sett_w, .sett_e, .sett_r => 10,
        else => return,
    };
    inline for (fx_mods, 0..) |m, mi| if (mi >= 3 and mi == idx) m.hit(v, st, at_p, p, fwd, push, size, crit);
    if (crit and idx >= 5) H.critBurst(v, at_p, p, push, null, size);
}
pub fn event(v: *H.Vfx, g: *H.Game, ev: H.game.Event) void {
    switch (ev) {
        .damage => |d| H.damage(v, g, d, heroHit),
        .cast => |c| {
            const hk = kindOf(g, c.src);
            if (@backingInt(hk) < fx_mods.len) {
                inline for (fx_mods, 0..) |m, idx| if (@backingInt(hk) == idx) m.cast(v, g, c);
            } else if (!zon_play.cast(v, g, hk, c)) v.anims.get(c.src).playTimed(hero_anim.castClip(hk, c.slot), hero_anim.clipRateFor(hero_anim.castClip(hk, c.slot), if (c.slot < 4) H.data.hero(hk).abilities[c.slot].windup else 0));
        },
        .release => |c| {
            const hk = kindOf(g, c.src);
            if (@backingInt(hk) < 8) {
                inline for (fx_mods, 0..) |m, idx| if (idx < 8 and @backingInt(hk) == idx) m.release(v, g, c);
            } else if (@backingInt(hk) >= fx_mods.len and !zon_play.release(v, g, hk, c)) {
                v.flash(H.at(H.wm(c.p), 0.9), 0.7, c.a.color, 0.16);
                if (c.a.kind == .nova or c.a.kind == .zone) v.halo(H.at(H.wm(c.p), 0.7), @max(H.mm(c.a.radius), 0.9), c.a.color, 0.25);
            }
        },
        .cancel => |c| v.anims.get(c.src).clip = null,
        .area => |a| switch (@backingInt(kindOf(g, a.src))) {
            0 => fx_mods[0].area(v, g, a),
            1 => fx_mods[1].area(v, a),
            2 => {},
            3 => {},
            4 => {},
            5 => {},
            6 => {},
            7 => {},
            8 => {},
            9 => {},
            10 => {},
            else => if (!zon_play.area(v, g, kindOf(g, a.src), a)) {
                if (a.a.kind == .nova or a.a.kind == .zone) {
                    H.slam(v, H.wm(a.p), .{ .s0 = .{ H.mm(a.radius), 0.35, a.a.color }, .light = .{ 1.0, H.k3(a.a.color, 2.0), H.mm(a.radius) + 2.0, 0.3 } });
                } else v.flash(H.at(H.wm(a.p), 0.9), 0.65, a.a.color, 0.15);
            },
        },
        .shot => |s| if (g.w.get(s.src, .unit)) |u| switch (u.kind) {
            .tower => H.slam(v, H.wm(s.p), .{ .flash = .{ 4.4, 1.8, H.state.color(@intCast(u.team)), 0.22 }, .light = .{ 4.4, H.k3(H.state.color(@intCast(u.team)), 3), 8, 0.25 } }),
            .siege => {
                v.flash(H.at(H.wm(s.p), 1.1).add(H.dir3(s.dir).mul(0.7)), 0.8, H.state.color(@intCast(u.team)), 0.15);
                v.mist(H.wm(s.p).add(H.Vec2.fromAngle(s.dir).mul(0.8)), 0.1, 4, 1.2);
            },
            .melee => v.arc(H.wm(s.p), 1.2, s.dir, 0.8, 0.2, H.moon, 0.35, 0.6),
            else => {},
        },
        .kill => |k| onKill(v, k),
        .kit => |k| inline for (fx_mods, 0..) |m, idx| if (kitHeroIdx(k.tag) == idx) m.kit(v, g, k),
        .flash, .heal => {},
        .ward => |w| v.halo(H.at(H.wm(w.p), 0.7), 0.85, H.style.ui.sprout, 0.45),
        .objective => |o| v.shock(H.wm(o.p), if (o.kind == .baron) 5.2 else 4.0, 0.55, if (o.kind == .baron) H.style.ui.magic else H.gold),
        .level_up => |l| if (g.w.get(l.hero, .pos)) |p| H.slam(v, H.wm(p.p), .{ .dial = .{ 2.2, 1.3, H.gold, 1 }, .motes = .{ 0.2, 22, 1.2, H.gold, 2.6 }, .light = .{ 1.5, H.k3(H.gold, 2.4), 6, 0.9 } }),
        .gold => |x| if (x.hero.eql(g.player)) v.motes(H.at(H.wm(x.p), 0.8), 5, 0.4, H.gold, 1.8),
        .proj_interact => |pi| switch (pi.kind) {
            .block => H.slam(v, H.wm(pi.p), .{ .halo = .{ 1.0, 0.9, H.moon, 0.35 }, .shards0 = .{ 0.25, 6, H.moon, 3.0, 0.15 } }),
            .intercept => H.slam(v, H.wm(pi.p), .{ .halo = .{ 1.0, 0.95, H.style.ui.sprout, 0.35 }, .flash = .{ 1.0, 1.1, H.moon, 0.2 } }),
            .reflect => H.slam(v, H.wm(pi.p), .{ .s0 = .{ 2.2, 0.35, H.gold }, .motes = .{ 1.0, 12, 0.7, H.gold, 2.2 }, .light = .{ 1.0, H.k3(H.gold, 2.5), 5, 0.4 } }),
        },
        .form_swap => |fs| if (!zon_play.suppressFormSwapDial(kindOf(g, fs.src))) if (g.w.get(fs.src, .pos)) |p| H.slam(v, H.wm(p.p), .{ .dial = .{ 1.8, 0.7, H.data.hero(kindOf(g, fs.src)).color, 0.9 }, .motes = .{ 0.6, 14, 0.8, H.data.hero(kindOf(g, fs.src)).color, 2.0 } }),
        .morph => |mp| if (g.w.get(mp.src, .pos)) |p| H.slam(v, H.wm(p.p), .{ .dial = .{ 2.1, 0.8, if (mp.start) H.style.lumen else H.gold, 1 }, .mist = .{ 0.6, 8, 2.2 }, .motes = .{ 0.5, 16, 0.9, if (mp.start) H.style.lumen else H.gold, 2.4 } }),
    }
}
fn onKill(v: *H.Vfx, k: anytype) void {
    const kp = H.wm(k.p);
    const tc = H.state.color(@intCast(k.team));
    if (k.victim_kind.structure()) {
        const big: f32 = if (k.victim_kind == .core) 2 else 1;
        for (0..14) |_| v.prop(.{ .kind = .rubble, .p = H.at(kp, 0.4), .v = H.dir3(v.rnd() * 6.28).mul(3 * big).add(.init(0, 5, 0)), .s = .init(0.5, 0.5, 0.5), .col = H.style.slate, .yaw = v.rnd() * 6, .roll = 0, .spin = 5, .dur = 1.6, .spike = false });
        v.seam(kp, 4 * big, 9, H.gold);
        H.slam(v, kp, .{ .s0 = .{ 7 * big, 1.0, tc }, .shards0 = .{ 1.4 * big, 40, H.style.clay, 6 * big, 0.6 * big }, .shards1 = .{ 1.4 * big, 14, tc, 6 * big, 0.5 * big }, .mist = .{ 1.2 * big, 26, 5 * big }, .motes = .{ 2.5, 40, 1.5, tc, 3 }, .flash = .{ 3, 6 * big, tc, 0.5 }, .light = .{ 3, H.k3(tc, 6), 16, 0.9 }, .bump = 0.9 });
        return;
    }
    v.corpse(.{ .p = kp, .face = k.face, .kind = k.victim_kind, .hero = k.hero, .team = k.team });
    if (k.victim_kind == .hero) {
        v.seam(kp, 2.0, 3, H.gold);
        H.slam(v, kp, .{ .s0 = .{ 2.6, 0.7, tc }, .shards0 = .{ 0.5, 18, H.style.clay, 4.5, 0.22 }, .motes = .{ 0.8, 22, 0.6, H.data.hero(k.hero).color, 1.8 }, .light = .{ 1, H.k3(tc, 2.2), 6, 0.6 }, .bump = 0.3 });
    } else H.slam(v, kp, .{ .shards0 = .{ 0.2, 7, H.style.clay, 3, 0.15 }, .motes = .{ 0.5, 3, 0.2, tc, 1.4 } });
}
pub fn frame(v: *H.Vfx, g: *H.Game, b: H.Builder, alpha: f32, dt: f32) void {
    projectiles(v, g, b, alpha, dt);
    var zq = g.w.query(&.{ .zone, .pos });
    while (zq.next()) |row| {
        const z = row.get(.zone);
        const p = H.wm(row.get(.pos).p);
        if (!v.visible(p)) continue;
        const r = H.mm(z.ability.radius);
        const f = H.frac(z.delay, z.total_delay);
        b.ring(p, r, 0.10, H.state.color(@intCast(z.team)), 0.9);
        b.decalX(p, r, r, z.ability.color, 0.5 + f * 0.5, .dial, 0, f, 0.07, 1, f, 1);
        b.light(H.at(p, 1), H.k3(z.ability.color, f * 2), 7);
    }
    fields(v, g, b);
    units(v, g, b, alpha, dt);
    zon_play.stepAfterimages(v, g, b, dt);
    zon_play.stepPending(v, g, dt);
    structures(v, g, b, dt);
    v.emit(.{ .kind = .glow, .n = v.rate(7, dt), .p = H.at(v.focus.add(.{ .x = (v.rnd() - 0.5) * v.range * 1.5, .y = (v.rnd() - 0.4) * v.range }), 0.5 + v.rnd() * 2.5), .speed = .{ 0.1, 0.4 }, .up = 0.1, .drag = 0, .life = .{ 2, 4 }, .s0 = 0.05, .s1 = 0.05, .col = H.moon, .alpha = 0.6 });
    const q = v.focus.add(.{ .x = (v.rnd() - 0.5) * v.range * 1.4, .y = (v.rnd() - 0.5) * v.range * 1.2 });
    if (H.map.terrain.water(q) < -0.6 and H.map.terrain.wall(q) > 0) v.emit(.{ .kind = .star, .n = v.rate(40, dt), .p = H.at(q, 0.04), .life = .{ 0.4, 0.9 }, .s0 = 0.12, .col = H.moon });
}
fn segStrip(b: H.Builder, a: H.Vec2, c: H.Vec2, hw: f32, col: [3]f32, al: f32, h: f32, add: f32) void {
    const seg = c.sub(a);
    b.decalX(a.lerp(c, 0.5), @max(seg.len() * 0.5, 0.5), hw, col, al, .strip, seg.angle(), 0, h, add, 0, 1);
}
fn ringGlow(b: H.Builder, p: H.Vec2, r: f32, rw: f32, rc: [3]f32, ra: f32, gx: f32, gc: [3]f32, ga: f32, gh: f32) void {
    b.ring(p, r, rw, rc, ra);
    b.decalX(p, gx, gx, gc, ga, .glow, 0, 0, gh, 1, 0, 0);
}
fn ringDisc(b: H.Builder, p: H.Vec2, r: f32, col: [3]f32, da: f32, rw: f32, ra: f32) void {
    b.decalX(p, r, r, col, da, .disc, 0, 0, 0.05, 0, 0, 0);
    b.ring(p, r, rw, col, ra);
}
fn fields(v: *H.Vfx, g: *H.Game, b: H.Builder) void {
    for (g.fields.list) |f| {
        if (f.kind == .none or f.no_vfx or zon_play.field(v, b, g, &f)) continue;
        const p = H.wm(f.p);
        const col = H.state.color(@intCast(f.team & 1));
        switch (f.kind) {
            .block_proj => {
                segStrip(b, p, H.wm(f.p2), @max(H.mm(f.half_width), 0.50), H.moon, 0.80, 0.9, 1);
                segStrip(b, p, H.wm(f.p2), @max(H.mm(f.half_width) * 0.45, 0.25), H.style.ui.sprout, 0.65, 1.3, 1);
                v.light(H.at(p.lerp(H.wm(f.p2), 0.5), 1.1), H.k3(H.moon, 1.6), 4.5, 0.05);
            },
            .intercept_first_proj => segStrip(b, p, H.wm(f.p2), @max(H.mm(f.half_width), 0.48), col, 0.80, 0.85, 1),
            .reflect_proj => {
                const r = @max(H.mm(f.radius), 1.2);
                b.decalX(p, r, r, H.gold, 0.35, .dial, 0, 1, 0.12, 1, g.time, 0);
                b.ring(p, r, 0.14, H.gold, 0.85);
            },
            .ground_zone => ringDisc(b, p, @max(H.mm(f.radius), 1.0), col, 0.24, 0.09, 0.60),
            .arena_cage, .realm_isolate => {
                const r = @max(H.mm(f.radius), 1.8);
                const rc = if (f.kind == .realm_isolate) H.gold else col;
                b.ring(p, r, 0.16, rc, 0.85);
                for (0..6) |i| b.decalX(p.add(H.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * (H.std.math.tau / 6.0)).mul(r)), 0.45, 0.45, rc, 0.65, .glow, 0, 0, 0.2, 1, 0, 0);
            },
            .tether => {
                const op = if (g.w.get(f.owner, .pos)) |po| H.wm(po.p) else p;
                const tp = if (g.w.get(f.target, .pos)) |pt| H.wm(pt.p) else H.wm(f.p2);
                if (tp.sub(op).len() > 0.1) b.decalX(op.lerp(tp, 0.5), tp.sub(op).len() * 0.5, 0.18, col, 0.85, .strip, tp.sub(op).angle(), 0, 0.85, 1, 0, 1);
            },
            .trap => if (f.team == H.state.side or H.state.reveal or g.inSight(H.state.side, f.p)) ringGlow(b, p, @max(H.mm(f.radius), 0.6), 0.09, col, 0.70, @max(H.mm(f.radius), 0.6) * 0.45, col, 0.55, 0.1),
            .barrel => ringGlow(b, p, @max(H.mm(f.radius), 0.8), 0.10, H.style.ember, 0.72, 0.55, H.style.ember, 0.65, 0.2),
            .pickup => ringGlow(b, p, @max(H.mm(f.radius), 0.65), 0.10, H.gold, 0.80, @max(H.mm(f.radius), 0.65) * 0.6, H.style.lumen, 0.60, 0.2),
            .terrain_wall => if (f.shape == .segment) segStrip(b, p, H.wm(f.p2), @max(H.mm(f.half_width), 0.55), col, 0.82, 0.9, 0) else {
                const r = @max(H.mm(f.radius), 0.7);
                const s = H.std.math.clamp(r * 0.85, 0.55, 1.5);
                ringDisc(b, p, r, col, 0.45, 0.12, 0.82);
                b.prop(.boulder, H.Mat4.trs(H.at(p, 0), f.p.x, 0, .init(s, s * 1.35, s)), col);
            },
            .corpse => {
                ringGlow(b, p, 0.95, 0.11, H.style.lumen, 0.85, 0.65, H.style.lumen, 0.65, 0.25);
                v.light(H.at(p, 0.9), H.k3(H.style.lumen, 1.5), 4.0, 0.05);
            },
            .none => {},
        }
    }
}
fn projectiles(v: *H.Vfx, g: *H.Game, b: H.Builder, alpha: f32, dt: f32) void {
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |row| {
        const pr = row.get(.proj);
        const ps = row.get(.pos);
        const p_sim = ps.prev.lerp(ps.p, alpha);
        const p = p_sim.mul(H.toM);
        if (!v.visible(p)) continue;
        const u = g.w.get(pr.src, .unit);
        const is_tower = if (u) |x| x.kind == .tower else false;
        const tp_vis = if (!pr.target.isNone()) if (g.w.get(pr.target, .pos)) |tp| tp.prev.lerp(tp.p, alpha) else null else null;
        var h: f32 = if (tp_vis) |tv| (if (g.w.get(pr.target, .unit)) |x| (if (x.kind.structure()) @as(f32, 1.8) else 0.9) else 0.9) + (if (is_tower) H.std.math.clamp(p.dist(H.wm(tv)) / 10, 0, 1) * 3.4 else @min(p.dist(H.wm(tv)) * 0.05, 0.3)) else 1.05;
        const prog: f32 = if (pr.max_range > 1.0) H.std.math.clamp(1.0 - (if (tp_vis) |tv| p_sim.dist(tv) else if (!pr.target.isNone()) pr.left else @max(0.0, pr.left + ps.p.dist(ps.prev) * (1.0 - alpha))) / pr.max_range, 0, 1) else 0;
        if (pr.arc_h > 0 and pr.max_range > 1.0) h += pr.arc_h * 4.0 * prog * (1.0 - prog);
        var p_vis = p;
        var face_vis = if (ps.p.dist(ps.prev) > 0.01) ps.p.sub(ps.prev).angle() else ps.face;
        if (pr.curve != 0 and pr.max_range > 1.0) {
            const ep = if (tp_vis) |tv| H.wm(tv) else if (!pr.target.isNone()) p else H.wm(pr.start_p.add(pr.dir.mul(pr.max_range)));
            const chord = ep.sub(H.wm(pr.start_p));
            const clen = chord.len();
            if (clen > 0.1) {
                const perp = H.Vec2.init(-chord.y / clen, chord.x / clen);
                p_vis = p.add(perp.mul(H.mm(pr.curve) * 4.0 * prog * (1.0 - prog)));
                const tang = chord.add(perp.mul(H.mm(pr.curve) * 4.0 * (1.0 - 2.0 * prog)));
                if (tang.len() > 0.01) face_vis = tang.angle();
            }
        }
        const w = H.at(p_vis, h);
        const tc = H.state.color(@intCast(pr.team));
        if (pr.ability != null or pr.vfx_slot < 4) {
            if (pr.ability != null and pr.ability.?.style == .aatrox_w) fx_mods[2].projectile(v, b, pr, w, p_vis, face_vis, dt) else if (!zon_play.projectile(v, b, g, row.e, pr, w, p_vis, face_vis, h, prog)) {
                v.part1(w, 1.3, H.k3(pr.color, 1.2));
                b.decalX(p_vis.sub(H.Vec2.fromAngle(face_vis).mul(1.3)), 1.7, 0.6, pr.color, 0.9, .trail, face_vis, 0, h, 1, 0, 2);
                b.light(w, H.k3(pr.color, 2), 5);
            }
        } else if (is_tower) {
            v.part1(w, 0.6, H.k3(H.moon, 1.6));
            v.part1(w, 1.3, H.k3(tc, 1.8));
            v.emit(.{ .kind = .glow, .n = v.rate(100, dt), .p = w, .jitter = 0.12, .life = .{ 0.2, 0.4 }, .s0 = 0.38, .col = H.k3(tc, 1.2) });
            b.light(w, H.k3(tc, 2), 5);
        } else if (u != null and u.?.kind == .siege) {
            b.prop(.rubble, H.Mat4.trs(w, v.time * 5, 0, .init(0.4, 0.4, 0.4)), tc);
            v.part1(w, 0.5, H.k3(tc, 1.4));
        } else if (g.w.get(pr.src, .hero) != null) {
            v.part1(w, 0.35, H.k3(H.moon, 1.8));
            v.part1(w, 0.7, H.k3(pr.color, 1.6));
            if (pr.flags.crit) v.part1(w, 0.9, H.k3(H.gold, 1.6));
        } else v.part1(w, 0.36, H.k3(tc, 1.6));
    }
}
fn units(v: *H.Vfx, g: *H.Game, b: H.Builder, alpha: f32, dt: f32) void {
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |row| {
        if (!row.get(.unit).alive or !g.seen(row.e, H.state.side)) continue;
        const ps = row.get(.pos);
        const p = ps.prev.lerp(ps.p, alpha).mul(H.toM);
        if (!v.visible(p)) continue;
        const hero = g.w.get(row.e, .hero);
        const bf = row.get(.buffs);
        const tall: f32 = if (hero != null) 2.3 else 1.4;
        const m = g.w.get(row.e, .mover).?;
        if (hero) |h| {
            const dash: ?f32 = if (m.dash_t > 0 and (h.kind != .warden or m.dash_slot < 4)) m.dash_vel.angle() else null;
            if (@backingInt(h.kind) < fx_mods.len) {
                inline for (fx_mods, 0..) |mod, idx| if (@backingInt(h.kind) == idx) mod.live(v, b, g, h, row.e, row.get(.unit).team, v.anims.get(row.e), p, ps.face, dash, dt);
            } else _ = zon_play.live(v, b, g, h, row.e, row.get(.unit).team, p, ps.face, dash, dt);
            if (h.recall > 0) {
                const f = h.recall / H.game.recall_time;
                b.decalX(p, 2.2, 2.2, H.moon, 0.4 + f * 0.6, .dial, 0, f, 0.07, 1, f, 1);
                v.motes(H.at(p, 0.1), v.rate(18 + 40 * f, dt), 1.6, H.moon, 2 + f * 3);
                b.light(H.at(p, 1), H.k3(H.moon, 0.5 + f * 1.8), 5);
            }
        } else if (g.w.get(row.e, .summon)) |sm| zon_play.liveSummon(v, b, g, row.e, sm, p, ps.face, dt);
        if (m.dash_t > 0 and m.dash_slot == 254) v.emit(.{ .kind = .spark, .n = v.rate(64, dt), .p = H.at(p, 0.95), .dir = H.dir3(m.dash_vel.angle() + H.pi), .speed = .{ 1.5, 3.8 }, .stretch = 0.10, .life = .{ 0.14, 0.24 }, .s0 = 0.16, .s1 = 0.04, .col = H.k3(H.moon, 1.35) });
        if (bf.has(.shield) and !zon_play.hasCustomShield(g, row.e)) {
            for ([_][3]f32{ .{ 0, 0.66, 1.05 }, .{ 2.2, 0.30, 1.30 }, .{ 3.4, 0.22, 0.85 } }) |pl| {
                const an = v.time * 1.4 + pl[0];
                b.prop(.sherd, H.Mat4.trs(H.at(p.add(H.Vec2.fromAngle(an).mul(1.15)), pl[2] + @sin(an * 2) * 0.10), an, -1.45, .init(pl[1], pl[1], pl[1])), H.gold);
            }
            b.decalX(p, 1.35, 1.35, H.gold, 0.30, .ring, 0, 0.08, 0.07, 1, 0, 0);
        }
        if (bf.has(.stun)) for (0..3) |i| v.part1(H.at(p.add(H.Vec2.fromAngle(v.time * 4 + @as(f32, @floatFromInt(i)) * 2.1).mul(0.45)), tall + @sin(v.time * 4 + @as(f32, @floatFromInt(i)) * 2.1) * 0.05), 0.22, H.k3(H.gold, 2));
        if (bf.has(.fear) and !zon_play.hasCustomFear(g, row.e)) {
            const ft = tall + 0.25 + @sin(v.time * 5.0) * 0.06;
            b.ring(p, 0.72, 0.08, H.ink, 0.75);
            for ([_]f32{ -1, 1 }) |sx| {
                v.part1(H.at(p.add(.{ .x = 0.14 * sx, .y = 0 }), ft), 0.26, H.k3(H.ink, 0.8));
                v.part1(H.at(p.add(.{ .x = 0.12 * sx, .y = 0.02 }), ft + 0.04), 0.11, H.k3(H.style.vfx_pal.ember, 2.2));
            }
        }
        if (bf.has(.silence)) {
            b.decalX(p, 0.68, 0.68, H.style.ui.magic, 0.45, .ring, 0, 0.09, tall + 0.30, 1, 0, 0);
            v.part1(H.at(p, tall + 0.30), 0.35 + 0.06 * @sin(v.time * 6.0), H.k3(H.moon, 1.6));
        }
        if (bf.has(.charm)) v.part1(H.at(p, tall + 0.22), 0.30 + 0.06 * @sin(v.time * 6.0), H.k3(H.style.vfx_pal.rose, 2.0));
        if (bf.has(.taunt)) for (0..2) |i| v.part1(H.at(p.add(H.Vec2.fromAngle(v.time * 4.5 + @as(f32, @floatFromInt(i)) * H.pi).mul(0.42)), tall + 0.20), 0.22, H.k3(H.style.vfx_pal.blood, 2.0));
        if (bf.has(.root)) for (0..5) |i| b.prop(.sherd, H.Mat4.trs(H.at(p.add(H.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * 1.257).mul(0.62)), 0.22), @as(f32, @floatFromInt(i)) * 1.257, 1.2, .init(0.42, 0.42, 0.42)), H.moon);
        if (bf.has(.slow)) b.decalX(p, 0.95, 0.95, H.style.mist, 0.5, .swirl, 0, 0, 0.07, 1, 0, 1);
        inline for (.{ .{ .burn, 0.5, 22, 0.4, H.style.ember, 1.8 }, .{ .empower, 1.2, 8, 0.5, H.moon, 0.5 }, .{ .regen, 0.3, 8, 0.6, H.style.ui.good, 1.4 } }) |bm| if (bf.has(bm[0])) v.motes(H.at(p, bm[1]), v.rate(bm[2], dt), bm[3], bm[4], bm[5]);
        if (bf.has(.stasis)) {
            v.motes(H.at(p, tall * 0.5), v.rate(14, dt), 0.65, H.gold, 1.4);
            b.light(H.at(p, tall * 0.5), H.k3(H.gold, 1.6), 4.0);
            for (bf.list) |bx| if (bx.kind == .stasis and bx.time > 0 and bx.time < 0.08) {
                v.shock(p, 1.8, 0.28, H.gold);
                v.emit(.{ .kind = .spark, .n = 10, .p = H.at(p, tall * 0.5), .jitter = 0.35, .up = 1.6, .life = .{ 0.18, 0.35 }, .s0 = 0.20, .s1 = 0.05, .col = H.k3(H.gold, 1.5), .col2 = H.moon });
                break;
            };
        }
    }
}
fn structures(v: *H.Vfx, g: *H.Game, b: H.Builder, dt: f32) void {
    var tq = g.w.query(&.{ .tower, .unit, .pos, .health });
    while (tq.next()) |row| {
        const u = row.get(.unit);
        const p = H.wm(row.get(.pos).p);
        if (!u.alive or !v.visible(p)) continue;
        const tc = H.state.color(@intCast(u.team));
        const top: f32 = if (u.kind == .core) 3.2 else if (u.kind == .barracks) 1.0 else 4.4;
        if (row.get(.tower).vulnerable) v.motes(H.at(p, top), v.rate(5, dt), 0.6, tc, 0.5);
        b.light(H.at(p, if (u.kind == .core) 3 else top), H.k3(tc, if (u.kind == .core) 1.3 else 0.7), if (u.kind == .core) 8 else 6);
        const f = row.get(.health).hp / row.get(.health).max;
        if (f < 0.5) v.motes(H.at(p, 2.0), v.rate((0.6 - f) * 24, dt), 0.9, H.gold, 1.4);
    }
    for (0..2) |t| {
        const p = H.wm(H.map.forTeam(H.map.fountain, @intCast(t)));
        if (!v.visible(p)) continue;
        const r = H.mm(H.map.fountain_radius);
        b.decalX(p, r, r, H.state.color(@intCast(t)), 0.035, .dial, 0, 1, 0.04, 1, 0, 1);
        v.motes(H.at(p, 0.1), v.rate(5, dt), r, H.state.color(@intCast(t)), 0.65);
    }
}

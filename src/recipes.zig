//! What every event looks like, written only with the vfx.zig vocabulary. One hue per hero + moon + gold. Rules: docs/art.md.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const anim = @import("anim.zig");
const hero_anim = @import("hero_anim.zig");
const vfx = @import("vfx.zig");
const zon_play = @import("vfx_zon_play.zig");
const style = @import("style.zig");
const data = game.data;
const map = game.map;
const warden = @import("recipes_warden.zig");
const ash = @import("recipes_ash.zig");
const aatrox = @import("recipes_aatrox.zig");
const fx_riven = @import("recipes_riven.zig");
const fx_fiora = @import("recipes_fiora.zig");
const fx_irelia = @import("recipes_irelia.zig");
const fx_camille = @import("recipes_camille.zig");
const fx_darius = @import("recipes_darius.zig");
const fx_mordekaiser = @import("recipes_mordekaiser.zig");
const fx_volibear = @import("recipes_volibear.zig");
const fx_sett = @import("recipes_sett.zig");
const hits = @import("recipes_hit.zig");
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Game = game.Game;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const moon = style.moon;
const gold = style.gold;
/// Sim positions and sizes are in units; everything here is drawn in metres.
const toM: f32 = 1.0 / map.unit_per_m;
fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

fn kindOf(g: *Game, e: game.Entity) data.HeroKind {
    return if (g.w.get(e, .hero)) |h| h.kind else .warden;
}

pub fn event(v: *Vfx, g: *Game, ev: game.Event) void {
    switch (ev) {
        .damage => |d| hits.damage(v, g, d),
        .cast => |c| switch (@intFromEnum(kindOf(g, c.src))) {
            0 => warden.cast(v, g, c),
            1 => ash.cast(v, g, c),
            2 => aatrox.cast(v, g, c),
            3 => fx_riven.cast(v, g, c),
            4 => fx_fiora.cast(v, g, c),
            5 => fx_irelia.cast(v, g, c),
            6 => fx_camille.cast(v, g, c),
            7 => fx_darius.cast(v, g, c),
            8 => fx_mordekaiser.cast(v, g, c),
            9 => fx_volibear.cast(v, g, c),
            10 => fx_sett.cast(v, g, c),
            else => if (!zon_play.cast(v, g, kindOf(g, c.src), c)) {
                const hk = kindOf(g, c.src);
                const clip = hero_anim.castClip(hk, c.slot);
                const wu = if (c.slot < 4) data.hero(hk).abilities[c.slot].windup else 0;
                v.anims.get(c.src).playTimed(clip, hero_anim.clipRateFor(clip, wu));
            },
        },
        .release => |c| switch (@intFromEnum(kindOf(g, c.src))) {
            0 => warden.release(v, g, c),
            1 => ash.release(v, g, c),
            2 => aatrox.release(v, g, c),
            3 => fx_riven.release(v, g, c),
            4 => fx_fiora.release(v, g, c),
            5 => fx_irelia.release(v, g, c),
            6 => fx_camille.release(v, g, c),
            7 => fx_darius.release(v, g, c),
            8 => fx_mordekaiser.release(v, g, c),
            9 => fx_volibear.release(v, g, c),
            10 => fx_sett.release(v, g, c),
            else => if (!zon_play.release(v, g, kindOf(g, c.src), c)) {
                const cp = wm(c.p);
                v.flash(at(cp, 0.9), 0.7, c.a.color, 0.16);
                if (c.a.kind == .nova or c.a.kind == .zone) {
                    v.halo(at(cp, 0.7), @max(c.a.radius * toM, 0.9), c.a.color, 0.25);
                }
            },
        },
        .cancel => |c| v.anims.get(c.src).clip = null,
        .area => |a| switch (@intFromEnum(kindOf(g, a.src))) {
            0 => warden.area(v, g, a),
            1 => ash.area(v, a),
            2 => aatrox.area(v, a),
            3 => fx_riven.area(v, a),
            4 => fx_fiora.area(v, a),
            5 => fx_irelia.area(v, a),
            6 => fx_camille.area(v, a),
            7 => fx_darius.area(v, a),
            8 => fx_mordekaiser.area(v, a),
            9 => fx_volibear.area(v, a),
            10 => fx_sett.area(v, a),
            else => if (!zon_play.area(v, g, kindOf(g, a.src), a)) {
                const p = wm(a.p);
                if (a.a.kind == .nova or a.a.kind == .zone) {
                    v.shock(p, a.radius * toM, 0.35, a.a.color);
                    v.light(at(p, 1.0), k3(a.a.color, 2.0), a.radius * toM + 2.0, 0.3);
                } else {
                    v.flash(at(p, 0.9), 0.65, a.a.color, 0.15);
                }
            },
        },
        .shot => |s| onShot(v, g, s),
        .kill => |k| onKill(v, k),
        .kit => |k| switch (k.tag) {
            .reassemble => warden.reassemble(v, g, k),
            .plant, .perch, .slash, .vault, .launch, .ash_end => ash.kit(v, g, k),
            .aatrox_q, .aatrox_tether, .aatrox_pull, .aatrox_ult => aatrox.kit(v, g, k),
            .riven_q, .riven_r => fx_riven.kit(v, g, k),
            .fiora_q, .fiora_vital, .fiora_parry, .fiora_zone, .fiora_r => fx_fiora.kit(v, g, k),
            .irelia_w, .irelia_e, .irelia_cage => fx_irelia.kit(v, g, k),
            .camille_q, .camille_hook, .camille_cage => fx_camille.kit(v, g, k),
            .darius_q, .darius_e, .darius_r => fx_darius.kit(v, g, k),
            .mordekaiser_aura, .mordekaiser_q, .mordekaiser_w, .mordekaiser_e, .mordekaiser_realm => fx_mordekaiser.kit(v, g, k),
            .volibear_w, .volibear_e, .volibear_r => fx_volibear.kit(v, g, k),
            .sett_w, .sett_e, .sett_r => fx_sett.kit(v, g, k),
        },
        .flash => {},
        .ward => |w| v.halo(at(wm(w.p), 0.7), 0.85, style.ui.sprout, 0.45),
        .objective => |o| v.shock(wm(o.p), if (o.kind == .baron) 5.2 else 4.0, 0.55, if (o.kind == .baron) style.ui.magic else style.gold),
        .level_up => |l| if (g.w.get(l.hero, .pos)) |p| {
            v.dial(wm(p.p), 2.2, 1.3, gold, 1);
            v.motes(at(wm(p.p), 0.2), 22, 1.2, gold, 2.6);
            v.light(at(wm(p.p), 1.5), k3(gold, 2.4), 6, 0.9);
        },
        .gold => |x| if (x.hero.eql(g.player)) v.motes(at(wm(x.p), 0.8), 5, 0.4, gold, 1.8),
        .heal => {},
        .proj_interact => |ev_pi| {
            const ip = at(wm(ev_pi.p), 1.0);
            switch (ev_pi.kind) {
                .block => {
                    v.halo(ip, 0.9, moon, 0.35);
                    v.shards(wm(ev_pi.p), 0.25, 6, moon, 3.0, 0.15);
                },
                .intercept => {
                    v.flash(ip, 1.1, moon, 0.2);
                    v.halo(ip, 0.95, style.ui.sprout, 0.35);
                },
                .reflect => {
                    v.shock(wm(ev_pi.p), 2.2, 0.35, gold);
                    v.motes(ip, 12, 0.7, gold, 2.2);
                    v.light(ip, k3(gold, 2.5), 5, 0.4);
                },
            }
        },
        .form_swap => |fs| if (!zon_play.suppressFormSwapDial(kindOf(g, fs.src))) if (g.w.get(fs.src, .pos)) |p| {
            const col = data.hero(kindOf(g, fs.src)).color;
            const wp = wm(p.p);
            v.dial(wp, 1.8, 0.7, col, 0.9);
            v.motes(at(wp, 0.6), 14, 0.8, col, 2.0);
        },
        .morph => |mp| if (g.w.get(mp.src, .pos)) |p| {
            const wp = wm(p.p);
            const col = if (mp.start) style.lumen else gold;
            v.dial(wp, 2.1, 0.8, col, 1);
            v.mist(wp, 0.6, 8, 2.2);
            v.motes(at(wp, 0.5), 16, 0.9, col, 2.4);
        },
    }
}

fn onShot(v: *Vfx, g: *Game, s: anytype) void {
    const sp = wm(s.p);
    const u = g.w.get(s.src, .unit) orelse return;
    const d = dir3(s.dir);
    switch (u.kind) {
        .tower => {
            const col = state.color(@intCast(u.team));
            v.flash(at(sp, 4.4), 1.8, col, 0.22);
            v.light(at(sp, 4.4), k3(col, 3), 8, 0.25);
        },
        .siege => {
            const p = at(sp, 1.1).add(d.mul(0.7));
            v.flash(p, 0.8, state.color(@intCast(u.team)), 0.15);
            v.mist(sp.add(Vec2.fromAngle(s.dir).mul(0.8)), 0.1, 4, 1.2);
        },
        .hero => {},
        .melee => v.arc(sp, 1.2, s.dir, 0.8, 0.2, moon, 0.35, 0.6),
        .ranged, .summon, .core, .barracks, .blue_buff, .wolf_big, .wolf, .turtle, .red_buff, .hen_big, .hen, .bug_big, .bug, .dragon, .baron => {},
    }
}

fn onKill(v: *Vfx, k: anytype) void {
    const kp = wm(k.p);
    const tc = state.color(@intCast(k.team));
    switch (k.victim_kind) {
        .tower, .core, .barracks => {
            const big: f32 = if (k.victim_kind == .core) 2 else 1;
            v.bump(kp, 0.9);
            v.shards(kp, 1.4 * big, 40, style.clay, 6 * big, 0.6 * big);
            v.shards(kp, 1.4 * big, 14, tc, 6 * big, 0.5 * big);
            for (0..14) |_| v.prop(.{ .kind = .rubble, .p = at(kp, 0.4), .v = dir3(v.rnd() * 6.28).mul(3 * big).add(.init(0, 5, 0)), .s = .init(0.5, 0.5, 0.5), .col = style.slate, .yaw = v.rnd() * 6, .roll = 0, .spin = 5, .dur = 1.6, .spike = false });
            v.shock(kp, 7 * big, 1.0, tc);
            v.seam(kp, 4 * big, 9, gold);
            v.mist(kp, 1.2 * big, 26, 5 * big);
            v.motes(at(kp, 2.5), 40, 1.5, tc, 3);
            v.flash(at(kp, 3), 6 * big, tc, 0.5);
            v.light(at(kp, 3), k3(tc, 6), 16, 0.9);
        },
        .hero => {
            v.corpse(.{ .p = kp, .face = k.face, .kind = k.victim_kind, .hero = k.hero, .team = k.team });
            v.shards(kp, 0.5, 18, style.clay, 4.5, 0.22);
            v.seam(kp, 2.0, 3, gold);
            v.shock(kp, 2.6, 0.7, tc);
            v.motes(at(kp, 0.8), 22, 0.6, data.hero(k.hero).color, 1.8);
            v.light(at(kp, 1), k3(tc, 2.2), 6, 0.6);
            v.bump(kp, 0.3);
        },
        else => {
            v.corpse(.{ .p = kp, .face = k.face, .kind = k.victim_kind, .hero = k.hero, .team = k.team });
            v.shards(kp, 0.2, 7, style.clay, 3, 0.15);
            v.motes(at(kp, 0.5), 3, 0.2, tc, 1.4);
        },
    }
}

// --------------------------------------------------------------- per frame

pub fn frame(v: *Vfx, g: *Game, b: Builder, alpha: f32, dt: f32) void {
    projectiles(v, g, b, alpha, dt);
    zones(v, g, b);
    fields(v, g, b);
    units(v, g, b, alpha, dt);
    zon_play.stepAfterimages(v, g, b, dt);
    zon_play.stepPending(v, g, dt);
    structures(v, g, b, dt);
    ambient(v, dt);
}

fn fields(v: *Vfx, g: *Game, b: Builder) void {
    for (g.fields.list) |f| {
        if (f.kind == .none or f.no_vfx) continue;
        if (zon_play.field(v, b, g, &f)) continue;
        const p = wm(f.p);
        const col = state.color(@intCast(f.team & 1));
        switch (f.kind) {
            .block_proj => {
                const seg = wm(f.p2).sub(p);
                const mid = p.lerp(wm(f.p2), 0.5);
                const half = @max(seg.len() * 0.5, 0.5);
                b.decalX(mid, half, @max(f.half_width * toM, 0.50), moon, 0.80, .strip, seg.angle(), 0, 0.9, 1, 0, 1);
                b.decalX(mid, half, @max(f.half_width * toM * 0.45, 0.25), style.ui.sprout, 0.65, .strip, seg.angle(), 0, 1.3, 1, 0, 1);
                v.light(at(mid, 1.1), k3(moon, 1.6), 4.5, 0.05);
            },
            .intercept_first_proj => {
                const seg = wm(f.p2).sub(p);
                const mid = p.lerp(wm(f.p2), 0.5);
                const half = @max(seg.len() * 0.5, 0.5);
                b.decalX(mid, half, @max(f.half_width * toM, 0.48), col, 0.80, .strip, seg.angle(), 0, 0.85, 1, 0, 1);
            },
            .reflect_proj => {
                const r = @max(f.radius * toM, 1.2);
                b.decalX(p, r, r, gold, 0.35, .dial, 0, 1, 0.12, 1, g.time, 0);
                b.ring(p, r, 0.14, gold, 0.85);
            },
            .ground_zone => {
                const r = @max(f.radius * toM, 1.0);
                b.decalX(p, r, r, col, 0.24, .disc, 0, 0, 0.05, 0, 0, 0);
                b.ring(p, r, 0.09, col, 0.60);
            },
            .arena_cage, .realm_isolate => {
                const r = @max(f.radius * toM, 1.8);
                const rim_col = if (f.kind == .realm_isolate) gold else col;
                b.ring(p, r, 0.16, rim_col, 0.85);
                for (0..6) |i| {
                    const ang = @as(f32, @floatFromInt(i)) * (std.math.tau / 6.0);
                    const pp = p.add(Vec2.fromAngle(ang).mul(r));
                    b.decalX(pp, 0.45, 0.45, rim_col, 0.65, .glow, 0, 0, 0.2, 1, 0, 0);
                }
            },
            .tether => {
                const op = if (g.w.get(f.owner, .pos)) |po| wm(po.p) else p;
                const tp = if (g.w.get(f.target, .pos)) |pt| wm(pt.p) else wm(f.p2);
                const seg = tp.sub(op);
                if (seg.len() > 0.1) {
                    b.decalX(op.lerp(tp, 0.5), seg.len() * 0.5, 0.18, col, 0.85, .strip, seg.angle(), 0, 0.85, 1, 0, 1);
                }
            },
            .trap => {
                if (f.team != state.side and !state.reveal and !g.inSight(state.side, f.p)) continue;
                const r = @max(f.radius * toM, 0.6);
                b.ring(p, r, 0.09, col, 0.70);
                b.decalX(p, r * 0.45, r * 0.45, col, 0.55, .glow, 0, 0, 0.1, 1, 0, 0);
            },
            .barrel => {
                const r = @max(f.radius * toM, 0.8);
                b.ring(p, r, 0.10, style.ember, 0.72);
                b.decalX(p, 0.55, 0.55, style.ember, 0.65, .glow, 0, 0, 0.2, 1, 0, 0);
            },
            .pickup => {
                const r = @max(f.radius * toM, 0.65);
                b.ring(p, r, 0.10, gold, 0.80);
                b.decalX(p, r * 0.6, r * 0.6, style.lumen, 0.60, .glow, 0, 0, 0.2, 1, 0, 0);
            },
            .terrain_wall => {
                if (f.shape == .segment) {
                    const seg = wm(f.p2).sub(p);
                    const half = @max(seg.len() * 0.5, 0.5);
                    b.decalX(p.lerp(wm(f.p2), 0.5), half, @max(f.half_width * toM, 0.55), col, 0.82, .strip, seg.angle(), 0, 0.9, 0, 0, 1);
                } else {
                    const r = @max(f.radius * toM, 0.7);
                    const s = std.math.clamp(r * 0.85, 0.55, 1.5);
                    b.decalX(p, r, r, col, 0.45, .disc, 0, 0, 0.05, 0, 0, 0);
                    b.ring(p, r, 0.12, col, 0.82);
                    b.prop(.boulder, Mat4.trs(at(p, 0), f.p.x, 0, .init(s, s * 1.35, s)), col);
                }
            },
            .corpse => {
                b.ring(p, 0.95, 0.11, style.lumen, 0.85);
                b.decalX(p, 0.65, 0.65, style.lumen, 0.65, .glow, 0, 0, 0.25, 1, 0, 0);
                v.light(at(p, 0.9), k3(style.lumen, 1.5), 4.0, 0.05);
            },
            .none => {},
        }
    }
}

fn projectiles(v: *Vfx, g: *Game, b: Builder, alpha: f32, dt: f32) void {
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |row| {
        const pr = row.get(.proj);
        const ps = row.get(.pos);
        const p_sim = ps.prev.lerp(ps.p, alpha);
        const p = p_sim.mul(toM);
        if (!v.visible(p)) continue;
        const face = if (ps.p.dist(ps.prev) > 0.01) ps.p.sub(ps.prev).angle() else ps.face;
        const u = g.w.get(pr.src, .unit);
        const is_tower = if (u) |x| x.kind == .tower else false;
        // Homing shots leave a tall muzzle and drop onto the target.
        var h: f32 = 1.05;
        if (!pr.target.isNone()) if (g.w.get(pr.target, .pos)) |tp| {
            const left = p.dist(wm(tp.prev.lerp(tp.p, alpha)));
            const th: f32 = if (g.w.get(pr.target, .unit)) |x| (if (x.kind.structure()) 1.8 else 0.9) else 0.9;
            h = th + (if (is_tower) std.math.clamp(left / 10, 0, 1) * 3.4 else @min(left * 0.05, 0.3));
        };
        var prog: f32 = 0;
        if (pr.max_range > 1.0) {
            const left_vis: f32 = if (!pr.target.isNone()) blk: {
                if (g.w.get(pr.target, .pos)) |tp| {
                    break :blk p_sim.dist(tp.prev.lerp(tp.p, alpha));
                }
                break :blk pr.left;
            } else @max(0.0, pr.left + ps.p.dist(ps.prev) * (1.0 - alpha));
            prog = std.math.clamp(1.0 - left_vis / pr.max_range, 0, 1);
        }
        if (pr.arc_h > 0 and pr.max_range > 1.0) {
            h += pr.arc_h * 4.0 * prog * (1.0 - prog);
        }
        var p_vis = p;
        var face_vis = face;
        if (pr.curve != 0 and pr.max_range > 1.0) {
            const sp = wm(pr.start_p);
            const ep = if (!pr.target.isNone()) (if (g.w.get(pr.target, .pos)) |tp| wm(tp.prev.lerp(tp.p, alpha)) else p) else wm(pr.start_p.add(pr.dir.mul(pr.max_range)));
            const chord = ep.sub(sp);
            const clen = chord.len();
            if (clen > 0.1) {
                const perp = Vec2.init(-chord.y / clen, chord.x / clen);
                p_vis = p.add(perp.mul(pr.curve * toM * 4.0 * prog * (1.0 - prog)));
                const tang = chord.add(perp.mul(pr.curve * toM * 4.0 * (1.0 - 2.0 * prog)));
                if (tang.len() > 0.01) face_vis = tang.angle();
            }
        }
        const w = at(p_vis, h);
        const col = pr.color;
        if (pr.ability != null or pr.vfx_slot < 4) {
            if (pr.ability != null and pr.ability.?.style == .aatrox_w) {
                aatrox.projectile(v, b, pr, w, p_vis, face_vis, dt);
            } else if (!zon_play.projectile(v, b, g, row.e, pr, w, p_vis, face_vis, h, prog)) {
                v.part1(w, 1.3, k3(col, 1.2));
                b.decalX(p_vis.sub(Vec2.fromAngle(face_vis).mul(1.3)), 1.7, 0.6, col, 0.9, .trail, face_vis, 0, h, 1, 0, 2);
                b.light(w, k3(col, 2), 5);
            }
        } else if (is_tower) {
            const tc = state.color(@intCast(pr.team));
            v.part1(w, 0.6, k3(moon, 1.6));
            v.part1(w, 1.3, k3(tc, 1.8));
            v.emit(.{ .kind = .glow, .n = v.rate(100, dt), .p = w, .jitter = 0.12, .life = .{ 0.2, 0.4 }, .s0 = 0.38, .col = k3(tc, 1.2) });
            b.light(w, k3(tc, 2), 5);
        } else if (u != null and u.?.kind == .siege) {
            b.prop(.rubble, Mat4.trs(w, v.time * 5, 0, .init(0.4, 0.4, 0.4)), state.color(@intCast(pr.team)));
            v.part1(w, 0.5, k3(state.color(@intCast(pr.team)), 1.4));
        } else if (g.w.get(pr.src, .hero) != null) {
            v.part1(w, 0.35, k3(moon, 1.8));
            v.part1(w, 0.7, k3(col, 1.6));
            if (pr.flags.crit) v.part1(w, 0.9, k3(gold, 1.6));
        } else {
            v.part1(w, 0.36, k3(state.color(@intCast(pr.team)), 1.6));
        }
    }
}

fn zones(v: *Vfx, g: *Game, b: Builder) void {
    var q = g.w.query(&.{ .zone, .pos });
    while (q.next()) |row| {
        const z = row.get(.zone);
        const a = z.ability;
        const p = wm(row.get(.pos).p);
        const r = a.radius * toM;
        if (!v.visible(p)) continue;
        const f = std.math.clamp(1 - z.delay / @max(z.total_delay, 0.01), 0, 1);
        const tc = state.color(@intCast(z.team));
        b.ring(p, r, 0.10, tc, 0.9);
        b.decalX(p, r, r, a.color, 0.5 + f * 0.5, .dial, 0, f, 0.07, 1, f, 1);
        b.light(at(p, 1), k3(a.color, f * 2), 7);
    }
}

fn units(v: *Vfx, g: *Game, b: Builder, alpha: f32, dt: f32) void {
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |row| {
        if (!row.get(.unit).alive or !g.seen(row.e, state.side)) continue;
        const ps = row.get(.pos);
        const p = ps.prev.lerp(ps.p, alpha).mul(toM);
        const hero = g.w.get(row.e, .hero);
        if (!v.visible(p)) continue;
        const bf = row.get(.buffs);
        const tall: f32 = if (hero != null) 2.3 else 1.4;
        const m = g.w.get(row.e, .mover).?;
        if (hero) |h| {
            const team = row.get(.unit).team;
            const st = v.anims.get(row.e);
            const dash: ?f32 = if (m.dash_t > 0 and (h.kind != .warden or m.dash_slot < 4)) m.dash_vel.angle() else null;
            switch (@intFromEnum(h.kind)) {
                0 => warden.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                1 => ash.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                2 => aatrox.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                3 => fx_riven.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                4 => fx_fiora.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                5 => fx_irelia.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                6 => fx_camille.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                7 => fx_darius.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                8 => fx_mordekaiser.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                9 => fx_volibear.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                10 => fx_sett.live(v, b, g, h, row.e, team, st, p, ps.face, dash, dt),
                else => _ = zon_play.live(v, b, g, h, row.e, team, p, ps.face, dash, dt),
            }
            if (h.recall > 0) {
                const f = h.recall / game.recall_time;
                b.decalX(p, 2.2, 2.2, moon, 0.4 + f * 0.6, .dial, 0, f, 0.07, 1, f, 1);
                v.motes(at(p, 0.1), v.rate(18 + 40 * f, dt), 1.6, moon, 2 + f * 3);
                b.light(at(p, 1), k3(moon, 0.5 + f * 1.8), 5);
            }
        } else if (g.w.get(row.e, .summon)) |sm| {
            zon_play.liveSummon(v, b, g, row.e, sm, p, ps.face, dt);
        }
        if (m.dash_t > 0 and m.dash_slot == 254) {
            v.emit(.{ .kind = .spark, .n = v.rate(64, dt), .p = at(p, 0.95), .dir = vfx.dir3(m.dash_vel.angle() + pi), .speed = .{ 1.5, 3.8 }, .stretch = 0.10, .life = .{ 0.14, 0.24 }, .s0 = 0.16, .s1 = 0.04, .col = k3(moon, 1.35) });
        }
        if (bf.has(.shield) and !zon_play.hasCustomShield(g, row.e)) { // plates of gilded ware orbit the bearer
            // One big sherd, two scraps: never an even ring.
            const plates = [_][3]f32{ .{ 0, 0.66, 1.05 }, .{ 2.2, 0.30, 1.30 }, .{ 3.4, 0.22, 0.85 } };
            for (plates) |pl| {
                const an = v.time * 1.4 + pl[0];
                b.prop(.sherd, Mat4.trs(at(p.add(Vec2.fromAngle(an).mul(1.15)), pl[2] + @sin(an * 2) * 0.10), an, -1.45, .init(pl[1], pl[1], pl[1])), gold);
            }
            b.decalX(p, 1.35, 1.35, gold, 0.30, .ring, 0, 0.08, 0.07, 1, 0, 0);
        }
        if (bf.has(.stun)) for (0..3) |i| {
            const an = v.time * 4 + @as(f32, @floatFromInt(i)) * 2.1;
            v.part1(at(p.add(Vec2.fromAngle(an).mul(0.45)), tall + @sin(an) * 0.05), 0.22, k3(gold, 2));
        };
        if (bf.has(.fear) and !zon_play.hasCustomFear(g, row.e)) {
            const ft = tall + 0.25 + @sin(v.time * 5.0) * 0.06;
            b.ring(p, 0.72, 0.08, style.ink, 0.75);
            v.part1(at(p.add(.{ .x = -0.14, .y = 0 }), ft), 0.26, k3(style.ink, 0.8));
            v.part1(at(p.add(.{ .x = 0.14, .y = 0 }), ft), 0.26, k3(style.ink, 0.8));
            v.part1(at(p.add(.{ .x = -0.12, .y = 0.02 }), ft + 0.04), 0.11, k3(style.vfx_pal.ember, 2.2));
            v.part1(at(p.add(.{ .x = 0.12, .y = 0.02 }), ft + 0.04), 0.11, k3(style.vfx_pal.ember, 2.2));
        }
        if (bf.has(.silence)) {
            const pulse = 0.35 + 0.06 * @sin(v.time * 6.0);
            b.decalX(p, 0.68, 0.68, style.ui.magic, 0.45, .ring, 0, 0.09, tall + 0.30, 1, 0, 0);
            v.part1(at(p, tall + 0.30), pulse, k3(moon, 1.6));
        }
        if (bf.has(.charm)) v.part1(at(p, tall + 0.22), 0.30 + 0.06 * @sin(v.time * 6.0), k3(style.vfx_pal.rose, 2.0));
        if (bf.has(.taunt)) for (0..2) |i| {
            const an = v.time * 4.5 + @as(f32, @floatFromInt(i)) * pi;
            v.part1(at(p.add(Vec2.fromAngle(an).mul(0.42)), tall + 0.20), 0.22, k3(style.vfx_pal.blood, 2.0));
        };
        if (bf.has(.root)) for (0..5) |i| {
            const an = @as(f32, @floatFromInt(i)) * 1.257;
            b.prop(.sherd, Mat4.trs(at(p.add(Vec2.fromAngle(an).mul(0.62)), 0.22), an, 1.2, .init(0.42, 0.42, 0.42)), moon);
        };
        if (bf.has(.slow)) b.decalX(p, 0.95, 0.95, style.mist, 0.5, .swirl, 0, 0, 0.07, 1, 0, 1);
        if (bf.has(.burn)) v.motes(at(p, 0.5), v.rate(22, dt), 0.4, style.ember, 1.8);
        if (bf.has(.empower)) v.motes(at(p, 1.2), v.rate(8, dt), 0.5, moon, 0.5);
        if (bf.has(.regen)) v.motes(at(p, 0.3), v.rate(8, dt), 0.6, style.ui.good, 1.4);
        if (bf.has(.stasis)) {
            v.motes(at(p, tall * 0.5), v.rate(14, dt), 0.65, gold, 1.4);
            b.light(at(p, tall * 0.5), k3(gold, 1.6), 4.0);
            for (bf.list) |bx| if (bx.kind == .stasis and bx.time > 0 and bx.time < 0.08) {
                v.shock(p, 1.8, 0.28, gold);
                v.emit(.{ .kind = .spark, .n = 10, .p = at(p, tall * 0.5), .jitter = 0.35, .up = 1.6, .life = .{ 0.18, 0.35 }, .s0 = 0.20, .s1 = 0.05, .col = k3(gold, 1.5), .col2 = moon });
                break;
            };
        }
    }
}

fn structures(v: *Vfx, g: *Game, b: Builder, dt: f32) void {
    var tq = g.w.query(&.{ .tower, .unit, .pos, .health });
    while (tq.next()) |row| {
        const u = row.get(.unit);
        const p = wm(row.get(.pos).p);
        if (!u.alive or !v.visible(p)) continue;
        const tc = state.color(@intCast(u.team));
        const top: f32 = if (u.kind == .core) 3.2 else if (u.kind == .barracks) 1.0 else 4.4;
        if (row.get(.tower).vulnerable) v.motes(at(p, top), v.rate(5, dt), 0.6, tc, 0.5);
        if (u.kind == .core) b.light(at(p, 3), k3(tc, 1.3), 8) else b.light(at(p, top), k3(tc, 0.7), 6);
        const f = row.get(.health).hp / row.get(.health).max;
        if (f < 0.5) v.motes(at(p, 2.0), v.rate((0.6 - f) * 24, dt), 0.9, gold, 1.4);
    }
    for (0..2) |t| {
        const p = wm(map.forTeam(map.fountain, @intCast(t)));
        if (!v.visible(p)) continue;
        b.decalX(p, map.fountain_radius * toM, map.fountain_radius * toM, state.color(@intCast(t)), 0.45, .dial, 0, 1, 0.06, 1, 0, 1);
        v.motes(at(p, 0.1), v.rate(10, dt), map.fountain_radius * toM, state.color(@intCast(t)), 0.9);
    }
}

/// Drifting motes and river glints keep the night alive.
fn ambient(v: *Vfx, dt: f32) void {
    const o = v.focus.add(.{ .x = (v.rnd() - 0.5) * v.range * 1.5, .y = (v.rnd() - 0.4) * v.range });
    v.emit(.{ .kind = .glow, .n = v.rate(7, dt), .p = at(o, 0.5 + v.rnd() * 2.5), .speed = .{ 0.1, 0.4 }, .up = 0.1, .drag = 0, .life = .{ 2, 4 }, .s0 = 0.05, .s1 = 0.05, .col = moon, .alpha = 0.6 });
    // Glints wherever the map says there is water.
    const q = v.focus.add(.{ .x = (v.rnd() - 0.5) * v.range * 1.4, .y = (v.rnd() - 0.5) * v.range * 1.2 });
    if (map.terrain.water(q) < -0.6 and map.terrain.wall(q) > 0) v.emit(.{ .kind = .star, .n = v.rate(40, dt), .p = at(q, 0.04), .life = .{ 0.4, 0.9 }, .s0 = 0.12, .col = moon });
}

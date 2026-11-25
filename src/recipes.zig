//! What every event looks like, written only with the vfx.zig vocabulary. One hue per hero + moon + gold. Rules: docs/art.md.
const std = @import("std");
const math = @import("math.zig");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const vfx = @import("vfx.zig");
const style = @import("style.zig");
const data = game.data;
const map = game.map;
const warden = @import("recipes_warden.zig");
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Game = game.Game;
const Vfx = vfx.Vfx;
const Builder = view.Builder;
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

pub fn event(v: *Vfx, g: *Game, ev: game.Event) void {
    switch (ev) {
        .damage => |d| onDamage(v, g, d),
        .cast => |c| warden.cast(v, g, c),
        .release => |c| warden.release(v, g, c),
        .cancel => |c| v.anims.get(c.src).clip = null,
        .area => |a| warden.area(v, g, a),
        .shot => |s| onShot(v, g, s),
        .kill => |k| onKill(v, k),
        .kit => |k| warden.reassemble(v, k),
        .flash => {},
        .level_up => |l| if (g.w.get(l.hero, .pos)) |p| {
            v.dial(wm(p.p), 2.2, 1.3, gold, 1);
            v.motes(at(wm(p.p), 0.2), 22, 1.2, gold, 2.6);
            v.light(at(wm(p.p), 1.5), k3(gold, 2.4), 6, 0.9);
        },
        .gold => |x| if (x.hero.eql(g.player)) v.motes(at(wm(x.p), 0.8), 5, 0.4, gold, 1.8),
        .heal => {},
    }
}

fn hueOf(g: *Game, e: game.Entity) [3]f32 {
    return if (g.w.get(e, .hero)) |h| data.hero(h.kind).color else moon;
}

fn onDamage(v: *Vfx, g: *Game, d: anytype) void {
    const dp = wm(d.p);
    const s = v.anims.get(d.dst);
    s.flash = @max(s.flash, if (d.amount > 8) @as(f32, 0.8) else 0.25);
    if (d.dst.eql(g.player)) {
        const mx = g.w.get(g.player, .health).?.max;
        v.hurt = @min(1, v.hurt + d.amount / mx * 3);
        if (d.amount > mx * 0.08) v.shake = @min(1, v.shake + 0.18);
    }
    // Struck ware sheds chips; the harder the blow, the more.
    if (g.w.get(d.dst, .hero) != null and d.amount > 40) v.shards(dp, 0.3, @min(6, @as(usize, @intFromFloat(d.amount / 60)) + 1), style.clay, 3.2, 0.11);
    if (!d.basic) return;
    var back = Vec3.init(0, 0, 0);
    if (g.w.get(d.src, .pos)) |sp| back = dir3(dp.sub(wm(sp.p)).angle());
    const col = m3(hueOf(g, d.src), moon, 0.35);
    const tall: f32 = if (g.w.get(d.dst, .unit)) |u| switch (u.kind) {
        .hero => 1.1,
        .tower, .core, .barracks => 1.6,
        else => 0.6,
    } else 0.8;
    const hit = at(dp, tall).add(back.mul(-0.35));
    const n: usize = if (d.crit) 2 else 1;
    v.flecks(hit, back, 5 * n, col, 6);
    v.flash(hit, 0.5 * @as(f32, @floatFromInt(n)), col, 0.13);
    if (d.crit) {
        v.shards(dp, 0.2, 3, style.porcelain, 3, 0.12);
        v.flash(hit, 1.3, gold, 0.2);
    }
}

fn onShot(v: *Vfx, g: *Game, s: anytype) void {
    const sp = wm(s.p);
    const u = g.w.get(s.src, .unit) orelse return;
    const d = dir3(s.dir);
    switch (u.kind) {
        .tower => {
            const col = view.teamColor(@intCast(u.team));
            v.flash(at(sp, 4.4), 1.8, col, 0.22);
            v.light(at(sp, 4.4), k3(col, 3), 8, 0.25);
        },
        .siege => {
            const p = at(sp, 1.1).add(d.mul(0.7));
            v.flash(p, 0.8, view.teamColor(@intCast(u.team)), 0.15);
            v.mist(sp.add(Vec2.fromAngle(s.dir).mul(0.8)), 0.1, 4, 1.2);
        },
        .hero => {},
        .melee => v.arc(sp, 1.2, s.dir, 0.8, 0.2, moon, 0.35, 0.6),
        .ranged, .core, .barracks => {},
    }
}

fn onKill(v: *Vfx, k: anytype) void {
    const kp = wm(k.p);
    const tc = view.teamColor(@intCast(k.team));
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
    units(v, g, b, alpha, dt);
    structures(v, g, b, dt);
    ambient(v, dt);
}

fn projectiles(v: *Vfx, g: *Game, b: Builder, alpha: f32, dt: f32) void {
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |row| {
        const pr = row.get(.proj);
        const ps = row.get(.pos);
        const p = ps.prev.lerp(ps.p, alpha).mul(toM);
        if (!v.visible(p)) continue;
        const face = if (ps.p.dist(ps.prev) > 0.01) ps.p.sub(ps.prev).angle() else ps.face;
        const u = g.w.get(pr.src, .unit);
        const is_tower = if (u) |x| x.kind == .tower else false;
        // Homing shots leave a tall muzzle and drop onto the target.
        var h: f32 = 1.05;
        if (!pr.target.isNone()) if (g.w.get(pr.target, .pos)) |tp| {
            const left = p.dist(wm(tp.p));
            const th: f32 = if (g.w.get(pr.target, .unit)) |x| (if (x.kind.structure()) 1.8 else 0.9) else 0.9;
            h = th + (if (is_tower) std.math.clamp(left / 10, 0, 1) * 3.4 else @min(left * 0.05, 0.3));
        };
        const w = at(p, h);
        const col = pr.color;
        if (pr.ability != null) {
            v.part1(w, 1.3, k3(col, 1.2));
            b.decalX(p.sub(Vec2.fromAngle(face).mul(1.3)), 1.7, 0.6, col, 0.9, .trail, face, 0, h, 1, 0, 2);
            b.light(w, k3(col, 2), 5);
        } else if (is_tower) {
            const tc = view.teamColor(@intCast(pr.team));
            v.part1(w, 0.6, k3(moon, 1.6));
            v.part1(w, 1.3, k3(tc, 1.8));
            v.emit(.{ .kind = .glow, .n = v.rate(100, dt), .p = w, .jitter = 0.12, .life = .{ 0.2, 0.4 }, .s0 = 0.38, .col = k3(tc, 1.2) });
            b.light(w, k3(tc, 2), 5);
        } else if (u != null and u.?.kind == .siege) {
            b.prop(.rubble, Mat4.trs(w, v.time * 5, 0, .init(0.4, 0.4, 0.4)), view.teamColor(@intCast(pr.team)));
            v.part1(w, 0.5, k3(view.teamColor(@intCast(pr.team)), 1.4));
        } else if (g.w.get(pr.src, .hero) != null) {
            v.part1(w, 0.35, k3(moon, 1.8));
            v.part1(w, 0.7, k3(col, 1.6));
            if (pr.flags.crit) v.part1(w, 0.9, k3(gold, 1.6));
        } else {
            v.part1(w, 0.36, k3(view.teamColor(@intCast(pr.team)), 1.6));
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
        const tc = view.teamColor(@intCast(z.team));
        b.ring(p, r, 0.10, tc, 0.9);
        b.decalX(p, r, r, a.color, 0.5 + f * 0.5, .dial, 0, f, 0.07, 1, f, 1);
        b.light(at(p, 1), k3(a.color, f * 2), 7);
    }
}

fn units(v: *Vfx, g: *Game, b: Builder, alpha: f32, dt: f32) void {
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |row| {
        if (!row.get(.unit).alive or !g.seen(row.e, view.side)) continue;
        const ps = row.get(.pos);
        const p = ps.prev.lerp(ps.p, alpha).mul(toM);
        const hero = g.w.get(row.e, .hero);
        if (!v.visible(p)) continue;
        const bf = row.get(.buffs);
        const tall: f32 = if (hero != null) 2.3 else 1.4;
        const m = g.w.get(row.e, .mover).?;
        if (hero) |h| {
            warden.live(v, b, h, row.get(.unit).team, v.anims.get(row.e), p, ps.face, if (m.dash_t > 0 and m.dash_slot < 4) m.dash_vel.angle() else null, dt);
            if (h.recall > 0) {
                const f = h.recall / game.recall_time;
                b.decalX(p, 2.2, 2.2, moon, 0.4 + f * 0.6, .dial, 0, f, 0.07, 1, f, 1);
                v.motes(at(p, 0.1), v.rate(18 + 40 * f, dt), 1.6, moon, 2 + f * 3);
                b.light(at(p, 1), k3(moon, 0.5 + f * 1.8), 5);
            }
        }
        if (bf.has(.shield)) { // plates of gilded ware orbit the bearer
            // One big sherd, two scraps: never an even ring.
            const plates = [_][3]f32{ .{ 0, 0.66, 1.05 }, .{ 2.2, 0.30, 1.30 }, .{ 3.4, 0.22, 0.85 } };
            for (plates) |pl| {
                const an = v.time * 1.4 + pl[0];
                b.prop(.shard, Mat4.trs(at(p.add(Vec2.fromAngle(an).mul(1.15)), pl[2] + @sin(an * 2) * 0.10), an, -1.45, .init(pl[1], pl[1], pl[1])), gold);
            }
            b.decalX(p, 1.35, 1.35, gold, 0.30, .ring, 0, 0.08, 0.07, 1, 0, 0);
        }
        if (bf.has(.stun)) for (0..3) |i| {
            const an = v.time * 4 + @as(f32, @floatFromInt(i)) * 2.1;
            v.part1(at(p.add(Vec2.fromAngle(an).mul(0.45)), tall + @sin(an) * 0.05), 0.22, k3(gold, 2));
        };
        if (bf.has(.root)) for (0..5) |i| {
            const an = @as(f32, @floatFromInt(i)) * 1.257;
            b.prop(.shard, Mat4.trs(at(p.add(Vec2.fromAngle(an).mul(0.62)), 0.22), an, 1.2, .init(0.42, 0.42, 0.42)), moon);
        };
        if (bf.has(.slow)) b.decalX(p, 0.95, 0.95, style.mist, 0.5, .swirl, 0, 0, 0.07, 1, 0, 1);
        if (bf.has(.burn)) v.motes(at(p, 0.5), v.rate(22, dt), 0.4, style.ember, 1.8);
        if (bf.has(.empower)) v.motes(at(p, 1.2), v.rate(8, dt), 0.5, moon, 0.5);
        if (bf.has(.regen)) v.motes(at(p, 0.3), v.rate(8, dt), 0.6, style.ui.good, 1.4);
    }
}

fn structures(v: *Vfx, g: *Game, b: Builder, dt: f32) void {
    var tq = g.w.query(&.{ .tower, .unit, .pos, .health });
    while (tq.next()) |row| {
        const u = row.get(.unit);
        const p = wm(row.get(.pos).p);
        if (!u.alive or !v.visible(p)) continue;
        const tc = view.teamColor(@intCast(u.team));
        const top: f32 = if (u.kind == .core) 3.2 else if (u.kind == .barracks) 1.0 else 4.4;
        if (row.get(.tower).vulnerable) v.motes(at(p, top), v.rate(5, dt), 0.6, tc, 0.5);
        if (u.kind == .core) b.light(at(p, 3), k3(tc, 1.3), 8) else b.light(at(p, top), k3(tc, 0.7), 6);
        const f = row.get(.health).hp / row.get(.health).max;
        if (f < 0.5) v.motes(at(p, 2.0), v.rate((0.6 - f) * 24, dt), 0.9, gold, 1.4);
    }
    for (0..2) |t| {
        const p = wm(map.forTeam(map.fountain, @intCast(t)));
        if (!v.visible(p)) continue;
        b.decalX(p, map.fountain_radius * toM, map.fountain_radius * toM, view.teamColor(@intCast(t)), 0.45, .dial, 0, 1, 0.06, 1, 0, 1);
        v.motes(at(p, 0.1), v.rate(10, dt), map.fountain_radius * toM, view.teamColor(@intCast(t)), 0.9);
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

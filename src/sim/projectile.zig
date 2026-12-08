//! Projectile simulation across homing, linear, boomerang, and orbiting modes plus field interactions.
const std = @import("std");
const math = @import("math");
const style = @import("../style.zig");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const field = @import("field.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

const orbit_acquire_range: f32 = 550;
const orbit_expiry_range: f32 = 725;
const boomerang_catch_radius: f32 = 40;
const default_reflect_range: f32 = 900;
const intercept_splash_ratio: f32 = 0.65;

pub const LinearOpt = struct {
    src: Entity, team: u8, start: Vec2, dir: Vec2, speed: f32, range: f32, width: f32, dmg: f32,
    dtype: data.DamageType = .magic, flags: comp.DamageFlags = .{ .ability = true },
    pierce: bool = false, explode: f32 = 0, push: f32 = 0, ability: ?*const data.Ability = null,
    color: [3]f32 = style.moon, size: f32 = 40,
    blockable: bool = true, reflectable: bool = true, stop_on_wall: bool = false,
    arc_h: f32 = 0, no_collide: bool = false, vfx_variant: u8 = 0, curve: f32 = 0,
    vfx_slot: u8 = 255, hit_style: ?data.Style = null,
    victim_unit: Entity = .none, victim_team: u8 = 0, victim_hero: u8 = 255, has_victim_mesh: bool = false,
};

pub const HomingOpt = struct {
    src: Entity, team: u8, start: Vec2, target: Entity, speed: f32, dmg: f32,
    dtype: data.DamageType = .physical, flags: comp.DamageFlags = .{ .basic = true },
    ability: ?*const data.Ability = null, color: [3]f32 = style.moon, size: f32 = 20,
    blockable: bool = true, reflectable: bool = true, vfx_variant: u8 = 0,
    no_collide: bool = false, arc_h: f32 = 0, curve: f32 = 0,
    vfx_slot: u8 = 255, hit_style: ?data.Style = null,
};

pub const BoomerangOpt = struct {
    src: Entity, team: u8, start: Vec2, dir: Vec2, speed: f32, range: f32, width: f32, dmg: f32,
    return_dmg: f32 = 0, dtype: data.DamageType = .physical, return_dtype: data.DamageType = .true_damage,
    flags: comp.DamageFlags = .{ .ability = true }, pierce: bool = true,
    ability: ?*const data.Ability = null, color: [3]f32 = style.moon, size: f32 = 40,
    blockable: bool = true, reflectable: bool = true, vfx_variant: u8 = 0, vfx_slot: u8 = 255,
};

pub const OrbitOpt = struct {
    src: Entity, team: u8, angle: f32, radius: f32, orbit_speed: f32, ttl: f32, fly_speed: f32, dmg: f32,
    dtype: data.DamageType = .magic, flags: comp.DamageFlags = .{ .ability = true },
    ability: ?*const data.Ability = null, color: [3]f32 = style.moon, size: f32 = 24,
    blockable: bool = true, reflectable: bool = true, vfx_variant: u8 = 0, vfx_slot: u8 = 255,
};

fn spawn(g: *Game, p: Vec2, face: f32, proj: comp.Projectile) Entity {
    return g.w.spawnWith(.{ .pos = comp.Position{ .p = p, .prev = p, .face = face }, .proj = proj });
}

pub fn spawnLinear(g: *Game, o: LinearOpt) Entity {
    const dir = o.dir.norm();
    return spawn(g, o.start, dir.angle(), .{
        .src = o.src, .team = o.team, .speed = o.speed, .dmg = o.dmg, .dtype = o.dtype, .flags = o.flags,
        .mode = .linear, .dir = dir, .left = o.range, .max_range = o.range, .width = o.width,
        .pierce = o.pierce, .explode = o.explode, .ability = o.ability, .color = o.color, .size = o.size,
        .push = o.push, .blockable = o.blockable, .reflectable = o.reflectable,
        .stop_on_wall = o.stop_on_wall, .origin_src = o.src,
        .arc_h = o.arc_h, .no_collide = o.no_collide, .vfx_variant = o.vfx_variant,
        .start_p = o.start, .curve = o.curve, .vfx_slot = o.vfx_slot, .hit_style = o.hit_style,
        .victim_unit = o.victim_unit, .victim_team = o.victim_team, .victim_hero = o.victim_hero, .has_victim_mesh = o.has_victim_mesh,
    });
}

pub fn spawnHoming(g: *Game, o: HomingOpt) Entity {
    const tp_opt = g.w.get(o.target, .pos);
    const face = if (tp_opt) |tp| tp.p.sub(o.start).angle() else 0;
    const dist = if (tp_opt) |tp| tp.p.dist(o.start) else 1.0;
    return spawn(g, o.start, face, .{
        .src = o.src, .team = o.team, .speed = o.speed, .dmg = o.dmg, .dtype = o.dtype, .flags = o.flags,
        .target = o.target, .mode = .homing, .ability = o.ability, .color = o.color, .size = o.size,
        .blockable = o.blockable, .reflectable = o.reflectable, .origin_src = o.src, .vfx_variant = o.vfx_variant,
        .start_p = o.start, .no_collide = o.no_collide, .arc_h = o.arc_h, .curve = o.curve,
        .max_range = @max(1.0, dist), .left = @max(1.0, dist), .vfx_slot = o.vfx_slot, .hit_style = o.hit_style,
    });
}

/// Spawns `count` staggered visual-only homing shots trailing behind `start` toward `target`.
pub fn spawnBasicFlurry(g: *Game, src: Entity, team: u8, start: Vec2, target: Entity, speed: f32, color: [3]f32, vfx_slot: u8, vfx_variant: u8, count: u8) void {
    const tp = if (g.w.get(target, .pos)) |p| p.p else return;
    const dir = tp.sub(start).norm();
    const perp = Vec2.init(-dir.y, dir.x);
    for (0..@min(count, 6)) |si| {
        const lat: f32 = (@as(f32, @floatFromInt(si % 3)) - 1.0) * 26.0;
        const sp = start.sub(dir.mul(44.0 * @as(f32, @floatFromInt(si + 1)))).add(perp.mul(lat));
        const d = @max(1.0, tp.dist(sp));
        _ = spawn(g, sp, dir.angle(), .{
            .src = src, .team = team, .speed = speed, .dmg = 0, .dtype = .physical, .flags = .{},
            .target = target, .mode = .homing, .color = color, .size = 20, .blockable = false,
            .reflectable = false, .no_collide = true, .vfx_slot = vfx_slot, .vfx_variant = vfx_variant,
            .start_p = sp, .max_range = d, .left = d,
        });
    }
}

/// Spawns a custom-routed summon basic attack homing shot honoring `sm.attack_vfx_*` and splash `explode`.
pub fn spawnSummonShot(g: *Game, e: Entity, u: *const comp.Unit, sm: *const @import("summon.zig").Comp, target: Entity, speed: f32, dmg: f32, flags: comp.DamageFlags) void {
    const owner = if (!sm.owner.isNone()) sm.owner else e;
    const sp = if (g.w.get(e, .pos)) |ps| ps.p else return;
    const tp_opt = g.w.get(target, .pos);
    const face = if (tp_opt) |tp| tp.p.sub(sp).angle() else 0;
    const dist = if (tp_opt) |tp| tp.p.dist(sp) else 1.0;
    const col = if (!sm.owner.isNone()) (if (g.w.get(sm.owner, .hero)) |h| data.hero(h.kind).color else style.team[u.team & 1]) else style.team[u.team & 1];
    _ = spawn(g, sp, face, .{
        .src = owner, .team = u.team, .speed = speed, .dmg = dmg, .dtype = sm.attack_dtype, .flags = flags,
        .target = target, .mode = .homing, .color = col, .size = 24, .explode = sm.attack_explode,
        .origin_src = owner, .vfx_slot = sm.attack_vfx_slot, .vfx_variant = sm.attack_vfx_variant,
        .hit_style = sm.attack_hit_style, .start_p = sp, .max_range = @max(1.0, dist), .left = @max(1.0, dist),
    });
}

pub fn spawnBoomerang(g: *Game, o: BoomerangOpt) Entity {
    const dir = o.dir.norm();
    return spawn(g, o.start, dir.angle(), .{
        .src = o.src, .team = o.team, .speed = o.speed, .dmg = o.dmg, .dtype = o.dtype, .flags = o.flags,
        .mode = .boomerang_out, .dir = dir, .left = o.range, .max_range = o.range, .width = o.width,
        .pierce = o.pierce, .ability = o.ability, .color = o.color, .size = o.size,
        .blockable = o.blockable, .reflectable = o.reflectable,
        .return_dmg = o.return_dmg, .return_dtype = o.return_dtype, .origin_src = o.src, .vfx_variant = o.vfx_variant, .vfx_slot = o.vfx_slot,
    });
}

pub fn spawnOrbit(g: *Game, o: OrbitOpt) Entity {
    const center = if (g.w.get(o.src, .pos)) |cp| cp.p else Vec2{};
    const start = center.add(Vec2.fromAngle(o.angle).mul(o.radius));
    return spawn(g, start, o.angle + std.math.pi * 0.5, .{
        .src = o.src, .team = o.team, .speed = o.fly_speed, .dmg = o.dmg, .dtype = o.dtype, .flags = o.flags,
        .mode = .orbit, .ability = o.ability, .color = o.color, .size = o.size,
        .blockable = o.blockable, .reflectable = o.reflectable,
        .orbit_angle = o.angle, .orbit_radius = o.radius, .orbit_speed = o.orbit_speed,
        .orbit_ttl = o.ttl, .origin_src = o.src, .vfx_variant = o.vfx_variant, .vfx_slot = o.vfx_slot,
    });
}

pub fn system(g: *Game) void {
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |r| {
        const p = r.get(.proj);
        const pos = r.get(.pos);
        const mode: comp.Projectile.ProjMode = if (p.mode == .linear and !p.target.isNone()) .homing else p.mode;
        switch (mode) {
            .orbit => stepOrbit(g, r.e, p, pos),
            .homing => stepHoming(g, r.e, p, pos),
            .linear, .boomerang_out, .boomerang_back => stepSwept(g, r.e, p, pos, mode),
        }
    }
}

fn stepOrbit(g: *Game, e: Entity, p: *comp.Projectile, pos: *comp.Position) void {
    if (g.aliveUnit(p.src) == null) {
        g.w.kill(e);
        return;
    }
    const cpos = g.w.get(p.src, .pos).?.p;
    p.orbit_angle += p.orbit_speed * dt;
    p.orbit_ttl -= dt;
    pos.p = cpos.add(Vec2.fromAngle(p.orbit_angle).mul(p.orbit_radius));
    pos.face = p.orbit_angle + std.math.pi * 0.5;

    const acq_range = if (p.orbit_ttl <= 0) orbit_expiry_range else orbit_acquire_range;
    const found = findOrbitTarget(g, cpos, p.team, acq_range);
    if (!found.isNone()) {
        p.target = found;
        p.mode = .homing;
    } else if (p.orbit_ttl <= 0) {
        g.w.kill(e);
    }
}

fn findOrbitTarget(g: *Game, center: Vec2, team: u8, range: f32) Entity {
    var best_hero: Entity = .none;
    var hero_d: f32 = range;
    var best_unit: Entity = .none;
    var unit_d: f32 = range;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team)) continue;
        const d = r.get(.pos).p.dist(center);
        if (d > range) continue;
        if (u.kind == .hero) {
            if (d < hero_d) {
                hero_d = d;
                best_hero = r.e;
            }
        } else if (d < unit_d) {
            unit_d = d;
            best_unit = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_unit;
}

fn stepHoming(g: *Game, e: Entity, p: *comp.Projectile, pos: *comp.Position) void {
    if (g.aliveUnit(p.target) == null) {
        g.w.kill(e);
        return;
    }
    const tp = g.w.get(p.target, .pos).?.p;
    const d = tp.sub(pos.p);
    p.left = d.len();
    const step = p.speed * dt;
    pos.face = d.angle();
    const from = pos.p;
    const arriving = d.len() <= step;
    const next_p = if (arriving) tp else from.add(d.norm().mul(step));

    if (!p.no_collide) {
        if (g.fields.checkProjectile(p.team, from, next_p, p.size * 0.5)) |hit| {
            if (interactField(g, e, p, pos, from, hit, true)) return;
        }
    }
    if (arriving) {
        if (!p.no_collide) {
            if (p.explode > 0) {
                circleRaw(g, p, tp);
                if (p.vfx_slot < 4) if (g.w.get(p.src, .hero)) |sh| {
                    g.emit(.{ .area = .{ .p = tp, .dir = pos.face, .radius = p.explode, .a = &data.hero(sh.kind).abilities[p.vfx_slot], .src = p.src, .variant = p.vfx_variant } });
                };
            } else deliverHit(g, p, p.target);
        }
        g.w.kill(e);
    } else {
        pos.p = next_p;
    }
}

fn stepSwept(g: *Game, e: Entity, p: *comp.Projectile, pos: *comp.Position, mode: comp.Projectile.ProjMode) void {
    var caster_pos = Vec2{};
    if (mode == .boomerang_back) {
        if (g.aliveUnit(p.src) == null) {
            g.w.kill(e);
            return;
        }
        caster_pos = g.w.get(p.src, .pos).?.p;
        p.dir = caster_pos.sub(pos.p).norm();
        pos.face = p.dir.angle();
    }

    const from = pos.p;
    const step = p.speed * dt;
    const travel = if (mode == .boomerang_back) @min(step, pos.p.dist(caster_pos)) else @min(step, p.left);
    const next_p = from.add(p.dir.mul(travel));

    if (g.fields.checkProjectile(p.team, from, next_p, p.width)) |hit| {
        if (interactField(g, e, p, pos, from, hit, false)) return;
    }
    if (p.stop_on_wall and !g.nav.walkable(next_p)) {
        g.w.kill(e);
        return;
    }

    pos.p = next_p;
    if (mode != .boomerang_back) p.left -= step;

    var done = mode == .linear and p.left <= 0;
    var first: Entity = .none;
    if (!p.no_collide) {
        var uq = g.w.query(&.{ .unit, .pos, .health });
        var fd: f32 = std.math.floatMax(f32);
        while (uq.next()) |ur| {
            const u = ur.get(.unit);
            if (u.kind.structure() or !g.targetable(ur.e, p.team)) continue;
            const up = ur.get(.pos).p;
            if (Vec2.segDist(up, from, pos.p) > p.width + u.radius) continue;
            if (p.pierce) {
                const seen = for (p.hits[0..p.nhits]) |h| {
                    if (h.eql(ur.e)) break true;
                } else false;
                if (seen or p.nhits == p.hits.len) continue;
                p.hits[p.nhits] = ur.e;
                p.nhits += 1;
                deliverHit(g, p, ur.e);
            } else {
                const proj_d = up.sub(from).dot(p.dir);
                if (proj_d < fd) {
                    fd = proj_d;
                    first = ur.e;
                }
            }
        }
    }
    if (!first.isNone()) {
        done = true;
        if (p.explode > 0) {
            const c = g.w.get(first, .pos).?.p;
            if (p.ability) |a| {
                g.emit(.{ .area = .{ .p = c, .dir = pos.face, .radius = p.explode, .a = a, .src = p.src, .push = p.push, .variant = p.vfx_variant } });
                abilities.circleVar(g, p.src, p.team, c, p.explode, a, p.dmg, p.push, p.vfx_variant);
            } else {
                circleRaw(g, p, c);
            }
        } else {
            deliverHit(g, p, first);
        }
    }
    if (mode == .boomerang_out and p.left <= 0) {
        p.mode = .boomerang_back;
        p.pierce = true;
        p.nhits = 0;
        p.hits = @splat(.none);
        p.dmg = if (p.return_dmg > 0) p.return_dmg else p.dmg;
        p.dtype = p.return_dtype;
        done = false;
    } else if (mode == .boomerang_back and pos.p.dist(caster_pos) <= boomerang_catch_radius) {
        done = true;
    }
    if (done) g.w.kill(e);
}

fn interactField(g: *Game, e: Entity, p: *comp.Projectile, pos: *comp.Position, from: Vec2, hit: field.ProjHit, is_homing: bool) bool {
    switch (hit.kind) {
        .block_proj => {
            if (!p.blockable) return false;
            g.emit(.{ .proj_interact = .{ .p = from, .src = p.src, .dst = hit.field_owner, .kind = .block } });
            g.w.kill(e);
            return true;
        },
        .intercept_first_proj => {
            if (!p.blockable) return false;
            g.emit(.{ .proj_interact = .{ .p = from, .src = p.src, .dst = hit.field_owner, .kind = .intercept } });
            if (!hit.is_first_intercept) {
                g.hit(.{ .src = p.src, .dst = hit.field_owner, .amount = p.dmg * intercept_splash_ratio, .dtype = p.dtype, .flags = p.flags });
            }
            g.w.kill(e);
            return true;
        },
        .reflect_proj => {
            if (!p.reflectable or p.reflected) return false;
            const owner_unit = g.w.get(hit.field_owner, .unit) orelse {
                g.w.kill(e);
                return true;
            };
            const old_src = p.src;
            p.src = hit.field_owner;
            p.team = owner_unit.team;
            p.reflected = true;
            p.dmg = computeReflectedDmg(g, p, hit.field_owner, hit.reflect_mult);
            if (is_homing) {
                p.target = old_src;
                if (g.aliveUnit(old_src) != null) pos.face = g.w.get(old_src, .pos).?.p.sub(from).angle();
            } else {
                p.nhits = 0;
                p.hits = @splat(.none);
                p.dir = if (g.aliveUnit(old_src) != null) g.w.get(old_src, .pos).?.p.sub(from).norm() else p.dir.mul(-1);
                pos.face = p.dir.angle();
                p.left = if (p.max_range > 0) p.max_range else default_reflect_range;
                if (p.mode == .boomerang_out or p.mode == .boomerang_back) p.mode = .linear;
            }
            g.emit(.{ .proj_interact = .{ .p = from, .src = old_src, .dst = hit.field_owner, .kind = .reflect } });
            return true;
        },
        else => return false,
    }
}

fn computeReflectedDmg(g: *Game, p: *const comp.Projectile, reflect_owner: Entity, reflect_mult: f32) f32 {
    _ = g;
    _ = reflect_owner;
    return p.dmg * (if (reflect_mult > 0) reflect_mult else 1.0);
}

fn deliverHit(g: *Game, p: *const comp.Projectile, dst: Entity) void {
    if (p.ability) |a| {
        abilities.strikeVar(g, p.src, dst, a, p.dmg, p.vfx_variant);
    } else {
        g.hit(.{ .src = p.src, .dst = dst, .amount = p.dmg, .dtype = p.dtype, .flags = p.flags, .style = p.hit_style, .variant = p.vfx_variant });
    }
}

fn circleRaw(g: *Game, p: *const comp.Projectile, center: Vec2) void {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, p.team)) continue;
        if (r.get(.pos).p.dist(center) > p.explode + u.radius) continue;
        g.hit(.{ .src = p.src, .dst = r.e, .amount = p.dmg, .dtype = p.dtype, .flags = p.flags, .style = p.hit_style, .variant = p.vfx_variant });
    }
}

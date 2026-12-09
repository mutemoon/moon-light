//! Spatial fields: projectile walls/reflectors, cages, realm isolation, corpses, tethers, ground zones.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const movement = @import("movement.zig");
const kits = @import("kits.zig");
const effect = @import("effect.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

pub const max_fields = 96;
pub const default_corpse_radius: f32 = 65;
pub const shield_wall_offset: f32 = 60;

pub const Kind = enum(u8) {
    none,
    block_proj,
    intercept_first_proj,
    reflect_proj,
    arena_cage,
    realm_isolate,
    corpse,
    tether,
    ground_zone,
    trap,
    barrel,
    pickup,
    terrain_wall,
};

pub const Shape = enum(u8) { circle, segment, wall_contour };

pub const CorpseData = struct {
    kind: data.HeroKind = .warden,
    level: u8 = 1,
    items: [6]data.ItemId = @splat(.none),
    max_hp: f32 = 0,
    consumed: bool = false,
};

pub const Field = struct {
    kind: Kind = .none,
    shape: Shape = .circle,
    owner: Entity = .none,
    target: Entity = .none,
    team: u8 = 0,
    p: Vec2 = .{},
    p2: Vec2 = .{},
    radius: f32 = 0,
    left: f32 = 0,
    dur: f32 = 0,
    follow_owner: bool = false,
    follow_target: bool = false,
    anchor_ent: Entity = .none,
    offset: Vec2 = .{},
    half_width: f32 = 0,
    reflect_mult: f32 = 1.0,
    intercepted: u16 = 0,
    dmg: f32 = 0,
    dtype: data.DamageType = .magic,
    tick_interval: f32 = 0,
    tick_acc: f32 = 0,
    corpse: CorpseData = .{},
    arm_t: f32 = 0,
    fuse_dur: f32 = 0,
    fuse_t: f32 = 0,
    cc: data.Cc = .none,
    cc_dur: f32 = 0,
    cc_amt: f32 = 0,
    hp_ticks: u8 = 0,
    tag: u8 = 0,
    slot: u8 = 255,
    no_vfx: bool = false,
    resolve_pull: bool = true,
    static_target: bool = false,
    nav_added: bool = false,
    heal: f32 = 0,
    cd_refund_slot: u8 = 255,
    cd_refund_frac: f32 = 0,
    dir: f32 = 0,
    charge_dur: f32 = 0,
    grid_rows: u8 = 0,
    grid_cols: u8 = 0,
    grid_mask: u32 = 0,
    grid_wave_dur: f32 = 0,
    chain_delay: f32 = 0,
    chain_t: f32 = 0,
    chain_from: Vec2 = .{},
    chain_attacker: Entity = .none,
    chain_dmg: f32 = 0,
    chain_ability: ?*const data.Ability = null,
    wall_id: u16 = 0,
    spread_speed: f32 = 0,

    /// Returns true if world position `p` lies inside this field's spatial footprint.
    pub fn containsPoint(f: *const Field, p: Vec2) bool {
        return switch (f.shape) {
            .circle => p.dist(f.p) <= f.radius,
            .segment => Vec2.segDist(p, f.p, f.p2) <= f.half_width,
            .wall_contour => blk: {
                const pm = p.mul(1.0 / game.map.unit_per_m);
                const band_m = f.radius / game.map.unit_per_m;
                const dw = game.map.terrain.wall(pm);
                if (dw > band_m or dw < -1.5) break :blk false;
                if (game.map.terrain.nearestWallId(pm, band_m + 0.6) != f.wall_id) break :blk false;
                if (f.spread_speed > 0) {
                    const reach = @max(0.0, f.dur - f.left) * f.spread_speed * 1.2 + f.radius;
                    if (p.dist(f.p) > reach) break :blk false;
                }
                break :blk true;
            },
        };
    }
};

pub const ProjHit = struct {
    index: usize,
    kind: Kind,
    field_owner: Entity,
    reflect_mult: f32,
    is_first_intercept: bool,
};

pub const Pool = struct {
    list: [max_fields]Field = @splat(.{}),

    /// Returns a free `.none` slot, or replaces the oldest (soonest-expiring) active field, preferring non-terrain walls.
    pub fn allocSlot(pool: *Pool) ?usize {
        var oldest_idx: ?usize = null;
        var oldest_left: f32 = std.math.floatMax(f32);
        var wall_idx: ?usize = null;
        var wall_left: f32 = std.math.floatMax(f32);
        for (pool.list, 0..) |f, i| {
            if (f.kind == .none) return i;
            if (f.kind == .terrain_wall) {
                if (f.left < wall_left) {
                    wall_left = f.left;
                    wall_idx = i;
                }
            } else if (f.left < oldest_left) {
                oldest_left = f.left;
                oldest_idx = i;
            }
        }
        return oldest_idx orelse wall_idx;
    }

    fn put(pool: *Pool, f: Field) ?usize {
        const idx = pool.allocSlot() orelse return null;
        pool.list[idx] = f;
        return idx;
    }

    pub fn spawnWindWall(pool: *Pool, owner: Entity, team: u8, center: Vec2, dir_angle: f32, half_width: f32, dur: f32) ?usize {
        const seg = segmentEndpoints(center, Vec2.fromAngle(dir_angle), half_width);
        return pool.put(.{
            .kind = .block_proj, .shape = .segment, .owner = owner, .team = team,
            .p = seg[0], .p2 = seg[1], .left = dur, .dur = dur, .half_width = half_width,
        });
    }

    pub fn spawnShieldWall(pool: *Pool, owner: Entity, team: u8, pos: Vec2, dir_angle: f32, half_width: f32, dur: f32) ?usize {
        const dir = Vec2.fromAngle(dir_angle);
        const offset = dir.mul(shield_wall_offset);
        const seg = segmentEndpoints(pos.add(offset), dir, half_width);
        return pool.put(.{
            .kind = .intercept_first_proj, .shape = .segment, .owner = owner, .team = team,
            .p = seg[0], .p2 = seg[1], .left = dur, .dur = dur,
            .follow_owner = true, .offset = offset, .half_width = half_width,
        });
    }

    pub fn spawnReflectField(pool: *Pool, owner: Entity, team: u8, pos: Vec2, radius: f32, dur: f32, reflect_mult: f32) ?usize {
        return pool.put(.{
            .kind = .reflect_proj, .shape = .circle, .owner = owner, .team = team,
            .p = pos, .radius = radius, .left = dur, .dur = dur,
            .follow_owner = true, .reflect_mult = reflect_mult,
        });
    }

    pub fn spawnCorpse(pool: *Pool, victim: Entity, team: u8, p: Vec2, corpse: CorpseData, dur: f32) ?usize {
        return pool.put(.{
            .kind = .corpse, .shape = .circle, .owner = victim, .team = team,
            .p = p, .radius = default_corpse_radius, .left = dur, .dur = dur, .corpse = corpse,
        });
    }

    pub fn spawnArenaCage(pool: *Pool, owner: Entity, target: Entity, team: u8, center: Vec2, radius: f32, dur: f32) ?usize {
        return pool.put(.{
            .kind = .arena_cage, .shape = .circle, .owner = owner, .target = target, .team = team,
            .p = center, .radius = radius, .left = dur, .dur = dur,
        });
    }

    pub fn spawnRealmIsolate(pool: *Pool, owner: Entity, target: Entity, team: u8, center: Vec2, radius: f32, dur: f32) ?usize {
        return pool.put(.{
            .kind = .realm_isolate, .shape = .circle, .owner = owner, .target = target, .team = team,
            .p = center, .radius = radius, .left = dur, .dur = dur,
        });
    }

    pub fn spawnTether(pool: *Pool, owner: Entity, target: Entity, team: u8, anchor: Vec2, max_dist: f32, dur: f32, dmg: f32, dtype: data.DamageType) ?usize {
        return pool.put(.{
            .kind = .tether, .shape = .circle, .owner = owner, .target = target, .team = team,
            .p = anchor, .radius = max_dist, .left = dur, .dur = dur, .dmg = dmg, .dtype = dtype,
        });
    }

    pub fn spawnGroundZone(pool: *Pool, owner: Entity, team: u8, p: Vec2, radius: f32, dur: f32, tick_interval: f32, dmg: f32, dtype: data.DamageType) ?usize {
        return pool.put(.{
            .kind = .ground_zone, .shape = .circle, .owner = owner, .team = team,
            .p = p, .radius = radius, .left = dur, .dur = dur,
            .dmg = dmg, .dtype = dtype, .tick_interval = tick_interval,
        });
    }

    /// Spawns a ground zone that wraps progressively around the connected terrain wall island hit at `impact_p`.
    pub fn spawnWallContour(pool: *Pool, owner: Entity, team: u8, impact_p: Vec2, band_width: f32, dur: f32, spread_speed: f32, slot: u8) ?usize {
        const wid = game.map.terrain.nearestWallId(impact_p.mul(1.0 / game.map.unit_per_m), 4.0);
        if (wid == 0) {
            return pool.put(.{
                .kind = .ground_zone, .shape = .circle, .owner = owner, .team = team,
                .p = impact_p, .radius = band_width, .left = dur, .dur = dur, .slot = slot,
            });
        }
        return pool.put(.{
            .kind = .ground_zone, .shape = .wall_contour, .owner = owner, .team = team,
            .p = impact_p, .radius = band_width, .left = dur, .dur = dur,
            .wall_id = wid, .spread_speed = spread_speed, .slot = slot,
        });
    }

    pub fn spawnTrap(pool: *Pool, owner: Entity, team: u8, p: Vec2, radius: f32, arm_t: f32, dur: f32, dmg: f32, dtype: data.DamageType, cc: data.Cc, cc_dur: f32, cc_amt: f32, tag: u8) ?usize {
        return pool.put(.{
            .kind = .trap, .shape = .circle, .owner = owner, .team = team,
            .p = p, .radius = radius, .left = dur, .dur = dur,
            .arm_t = arm_t, .dmg = dmg, .dtype = dtype,
            .cc = cc, .cc_dur = cc_dur, .cc_amt = cc_amt, .tag = tag,
        });
    }

    pub fn spawnBarrel(pool: *Pool, owner: Entity, team: u8, p: Vec2, radius: f32, dur: f32, dmg: f32, hp_ticks: u8) ?usize {
        return pool.put(.{
            .kind = .barrel, .shape = .circle, .owner = owner, .team = team,
            .p = p, .radius = radius, .left = dur, .dur = dur,
            .dmg = dmg, .hp_ticks = hp_ticks,
        });
    }

    /// Detonates the barrel at `idx`, damaging and slowing enemies and chain-detonating nearby friendly barrels.
    pub fn detonateBarrel(pool: *Pool, g: *Game, idx: usize, attacker: Entity, dmg_override: f32) void {
        pool.detonateBarrelEx(g, idx, attacker, dmg_override, 0, null);
    }

    pub fn detonateBarrelEx(pool: *Pool, g: *Game, idx: usize, attacker: Entity, dmg_override: f32, chain_delay: f32, area_ability: ?*const data.Ability) void {
        if (idx >= pool.list.len or pool.list[idx].kind != .barrel) return;
        const b = pool.list[idx];
        pool.list[idx] = .{};

        const dmg = if (dmg_override > 0) dmg_override else b.dmg;
        const targets = effect.queryCircle(g, attacker, b.team, b.p, b.radius, .{});
        for (targets.slice()) |dst| {
            g.hit(.{ .src = attacker, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true } });
            _ = effect.applyCc(g, attacker, dst, .slow, 2.0, 0.40);
        }
        if (area_ability) |ab| g.emit(.{ .area = .{ .p = b.p, .dir = 0, .radius = b.radius, .a = ab, .src = attacker } });

        const chain_r = b.radius * 1.9;
        for (&pool.list, 0..) |*other, j| {
            if (other.kind != .barrel or other.left <= 0 or !other.owner.eql(b.owner)) continue;
            if (other.p.dist(b.p) <= chain_r) {
                if (chain_delay > 0) {
                    if (other.chain_t <= 0) {
                        other.chain_delay = chain_delay;
                        other.chain_t = chain_delay;
                        other.chain_from = b.p;
                        other.chain_attacker = attacker;
                        other.chain_dmg = dmg;
                        other.chain_ability = area_ability;
                    }
                } else {
                    pool.detonateBarrelEx(g, j, attacker, dmg_override, 0, area_ability);
                }
            }
        }
    }

    pub fn spawnPickup(pool: *Pool, owner: Entity, team: u8, p: Vec2, radius: f32, dur: f32, heal: f32, cd_slot: u8, cd_frac: f32, tag: u8) ?usize {
        return pool.put(.{
            .kind = .pickup, .shape = .circle, .owner = owner, .team = team,
            .p = p, .radius = radius, .left = dur, .dur = dur,
            .heal = heal, .cd_refund_slot = cd_slot, .cd_refund_frac = cd_frac, .tag = tag,
        });
    }

    pub fn spawnTerrainWall(pool: *Pool, g: *Game, owner: Entity, team: u8, p: Vec2, radius: f32, dur: f32) ?usize {
        const idx = pool.allocSlot() orelse return null;
        clearField(&pool.list[idx], g);
        g.nav.circle(p, radius, true);
        pool.list[idx] = .{
            .kind = .terrain_wall, .shape = .circle, .owner = owner, .team = team,
            .p = p, .radius = radius, .left = dur, .dur = dur, .nav_added = true,
        };
        return idx;
    }

    pub fn spawnTerrainWallSegment(pool: *Pool, g: *Game, owner: Entity, team: u8, p: Vec2, p2: Vec2, half_width: f32, dur: f32) ?usize {
        const idx = pool.allocSlot() orelse return null;
        clearField(&pool.list[idx], g);
        setSegmentWallNav(g, p, p2, half_width, true);
        pool.list[idx] = .{
            .kind = .terrain_wall, .shape = .segment, .owner = owner, .team = team,
            .p = p, .p2 = p2, .half_width = half_width, .left = dur, .dur = dur,
            .dir = p2.sub(p).angle(), .nav_added = true,
        };
        return idx;
    }

    /// Finds the nearest active `.barrel` owned by `owner` within `range` of `pos`.
    pub fn findNearestBarrel(pool: *const Pool, owner: Entity, pos: Vec2, range: f32) ?usize {
        var best: ?usize = null;
        var bd: f32 = range;
        for (pool.list, 0..) |f, i| {
            if (f.kind != .barrel or f.left <= 0 or !f.owner.eql(owner)) continue;
            const d = f.p.dist(pos);
            if (d <= bd) {
                bd = d;
                best = i;
            }
        }
        return best;
    }

    /// Finds the nearest unconsumed enemy corpse within `range` of `pos`.
    pub fn findNearestCorpse(pool: *const Pool, pos: Vec2, enemy_team: u8, range: f32) ?usize {
        var best: ?usize = null;
        var bd: f32 = range;
        for (pool.list, 0..) |f, i| {
            if (f.kind != .corpse or f.left <= 0 or f.corpse.consumed or f.team != enemy_team) continue;
            const d = f.p.dist(pos);
            if (d <= bd) {
                bd = d;
                best = i;
            }
        }
        return best;
    }

    /// Checks whether a projectile sweeping `from -> to` hits an enemy wall, shield, or reflector.
    pub fn checkProjectile(pool: *Pool, proj_team: u8, from: Vec2, to: Vec2, proj_width: f32) ?ProjHit {
        const dir = to.sub(from).norm();
        var best_idx: ?usize = null;
        var best_dist: f32 = std.math.floatMax(f32);
        for (pool.list, 0..) |f, i| {
            if (f.left <= 0 or f.team == proj_team) continue;
            const hit_d: ?f32 = switch (f.kind) {
                .block_proj, .intercept_first_proj, .reflect_proj => switch (f.shape) {
                    .segment => if (segSegDist(from, to, f.p, f.p2) <= proj_width)
                        @max(0.0, f.p.add(f.p2).mul(0.5).sub(from).dot(dir))
                    else
                        null,
                    .circle => if (Vec2.segDist(f.p, from, to) <= f.radius + proj_width)
                        @max(0.0, f.p.sub(from).dot(dir))
                    else
                        null,
                    .wall_contour => null,
                },
                else => null,
            };
            if (hit_d) |d| if (d < best_dist) {
                best_dist = d;
                best_idx = i;
            };
        }
        const idx = best_idx orelse return null;
        const f = &pool.list[idx];
        const prev = f.intercepted;
        f.intercepted +|= 1;
        return .{
            .index = idx,
            .kind = f.kind,
            .field_owner = f.owner,
            .reflect_mult = f.reflect_mult,
            .is_first_intercept = prev == 0,
        };
    }

    /// Clamps `p` inside any active `.arena_cage` or `.realm_isolate` binding `e`.
    pub fn clampPos(pool: *const Pool, g: *Game, e: Entity, p: Vec2) Vec2 {
        var out = p;
        for (pool.list) |f| {
            if (f.left <= 0 or f.radius <= 0) continue;
            const bound = switch (f.kind) {
                .arena_cage => f.target.eql(e),
                .realm_isolate => f.owner.eql(e) or f.target.eql(e),
                else => false,
            };
            if (!bound) continue;
            const d = out.sub(f.p);
            if (d.len() > f.radius) {
                const margin = @min(15.0, f.radius * 0.1);
                out = g.nav.snap(f.p.add(d.norm().mul(f.radius - margin)));
            }
        }
        return out;
    }

    /// True when one of `a`, `b` is inside an active `.realm_isolate` and the other is outside.
    pub fn isolated(pool: *const Pool, a: Entity, b: Entity) bool {
        if (a.isNone() or b.isNone()) return false;
        for (pool.list) |f| {
            if (f.kind != .realm_isolate or f.left <= 0) continue;
            const a_in = a.eql(f.owner) or a.eql(f.target);
            const b_in = b.eql(f.owner) or b.eql(f.target);
            if (a_in != b_in) return true;
        }
        return false;
    }

    pub fn tick(pool: *Pool, g: *Game) void {
        for (&pool.list, 0..) |*f, idx| {
            if (f.kind == .none) continue;
            if (f.follow_owner and !syncOwnerPos(f, g)) {
                clearField(f, g);
                continue;
            }
            if (f.follow_target) {
                if (g.aliveUnit(f.target) != null) {
                    f.p = g.w.get(f.target, .pos).?.p.add(f.offset);
                } else {
                    clearField(f, g);
                    continue;
                }
            }
            const keep = switch (f.kind) {
                .arena_cage => blk: {
                    if (g.aliveUnit(f.target) == null) break :blk false;
                    clampEntityInside(pool, g, f.target, f.p, f.radius);
                    break :blk true;
                },
                .realm_isolate => blk: {
                    if (g.aliveUnit(f.owner) == null or g.aliveUnit(f.target) == null) break :blk false;
                    clampEntityInside(pool, g, f.owner, f.p, f.radius);
                    clampEntityInside(pool, g, f.target, f.p, f.radius);
                    break :blk true;
                },
                .tether => blk: {
                    if (g.aliveUnit(f.owner) == null) break :blk false;
                    if (!f.anchor_ent.isNone()) {
                        if (g.aliveUnit(f.anchor_ent) == null) break :blk false;
                        f.p = g.w.get(f.anchor_ent, .pos).?.p;
                    }
                    if (f.target.isNone()) {
                        if (!f.static_target) break :blk false;
                        const op = g.w.get(f.owner, .pos).?.p;
                        break :blk f.radius <= 0 or op.dist(f.p2) <= f.radius;
                    }
                    if (g.aliveUnit(f.target) == null) break :blk false;
                    break :blk f.radius <= 0 or g.w.get(f.target, .pos).?.p.dist(f.p) <= f.radius;
                },
                .ground_zone => blk: {
                    tickGroundZone(f, g);
                    break :blk true;
                },
                .trap => tickTrap(f, g),
                .barrel => tickBarrel(pool, f, g, idx),
                .pickup => tickPickup(f, g),
                .terrain_wall => true,
                else => true,
            };
            if (!keep) {
                clearField(f, g);
                continue;
            }
            f.left -= dt;
            if (f.left <= 0) {
                if (f.kind == .tether and f.resolve_pull and !f.target.isNone()) resolveTether(f, g);
                clearField(f, g);
            }
        }
    }

    /// Removes all active fields owned by `owner` belonging to ability `slot`.
    pub fn clearSlot(pool: *Pool, g: *Game, owner: Entity, slot: u8) void {
        for (&pool.list) |*f| {
            if (f.kind != .none and f.owner.eql(owner) and f.slot == slot) {
                clearField(f, g);
            }
        }
    }
};

fn segmentEndpoints(center: Vec2, dir: Vec2, half_width: f32) [2]Vec2 {
    const perp = Vec2.init(-dir.y, dir.x);
    return .{ center.sub(perp.mul(half_width)), center.add(perp.mul(half_width)) };
}

fn syncOwnerPos(f: *Field, g: *Game) bool {
    if (g.aliveUnit(f.owner) == null) return false;
    const opos = g.w.get(f.owner, .pos).?.p;
    if (f.shape == .segment) {
        const seg = segmentEndpoints(opos.add(f.offset), f.offset.norm(), f.half_width);
        f.p = seg[0];
        f.p2 = seg[1];
    } else {
        f.p = opos.add(f.offset);
    }
    return true;
}

fn clampEntityInside(pool: *const Pool, g: *Game, e: Entity, center: Vec2, radius: f32) void {
    const pos = g.w.get(e, .pos) orelse return;
    if (pos.p.dist(center) <= radius) return;
    pos.p = pool.clampPos(g, e, pos.p);
    if (g.w.get(e, .mover)) |m| movement.stop(m);
}

fn setSegmentWallNav(g: *Game, p: Vec2, p2: Vec2, hw: f32, solid: bool) void {
    const seg = p2.sub(p);
    const len = seg.len();
    const step_d = @max(hw * 0.9, 25.0);
    const steps: usize = @max(1, @as(usize, @intFromFloat(@ceil(len / step_d))));
    for (0..steps + 1) |i| {
        const frac = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        g.nav.circle(p.lerp(p2, frac), hw, solid);
    }
}

fn clearField(f: *Field, g: *Game) void {
    if (f.kind == .terrain_wall and f.nav_added) {
        if (f.shape == .segment) setSegmentWallNav(g, f.p, f.p2, f.half_width, false) else g.nav.circle(f.p, f.radius, false);
    }
    f.* = .{};
}

fn tickGroundZone(f: *Field, g: *Game) void {
    if (f.tick_interval <= 0 or f.dmg <= 0) return;
    f.tick_acc += dt;
    if (f.tick_acc < f.tick_interval) return;
    f.tick_acc -= f.tick_interval;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, f.team)) continue;
        if (!f.owner.isNone() and kits.realmIsolated(g, f.owner, r.e)) continue;
        if (r.get(.pos).p.dist(f.p) > f.radius + u.radius) continue;
        g.hit(.{ .src = f.owner, .dst = r.e, .amount = f.dmg, .dtype = f.dtype, .flags = .{ .ability = true } });
    }
}

fn tickTrap(f: *Field, g: *Game) bool {
    if (f.fuse_t > 0) {
        f.fuse_t = @max(0.0, f.fuse_t - dt);
        if (f.fuse_t > 0) return true;
        const hits = effect.queryCircle(g, f.owner, f.team, f.p, f.radius, .{});
        for (hits.slice()) |tgt| {
            if (f.dmg > 0) g.hit(.{ .src = f.owner, .dst = tgt, .amount = f.dmg, .dtype = f.dtype, .flags = .{ .ability = true } });
            _ = effect.applyCc(g, f.owner, tgt, f.cc, f.cc_dur, f.cc_amt);
        }
        return false;
    }
    if (f.arm_t > 0) f.arm_t = @max(0.0, f.arm_t - dt);
    if (f.arm_t > 0) return true;
    const hits = effect.queryCircle(g, f.owner, f.team, f.p, f.radius, .{});
    if (hits.len == 0) return true;
    if (f.fuse_dur > 0.01) {
        f.fuse_t = f.fuse_dur;
        return true;
    }
    for (hits.slice()) |tgt| {
        if (f.dmg > 0) g.hit(.{ .src = f.owner, .dst = tgt, .amount = f.dmg, .dtype = f.dtype, .flags = .{ .ability = true } });
        _ = effect.applyCc(g, f.owner, tgt, f.cc, f.cc_dur, f.cc_amt);
    }
    return false;
}

fn tickBarrel(pool: *Pool, f: *Field, g: *Game, idx: usize) bool {
    if (f.chain_t > 0) {
        f.chain_t -= dt;
        if (f.chain_t <= 0) {
            pool.detonateBarrelEx(g, idx, f.chain_attacker, f.chain_dmg, f.chain_delay, f.chain_ability);
            return false;
        }
    }
    if (f.tick_interval > 0) {
        f.tick_acc += dt;
        if (f.tick_acc >= f.tick_interval) {
            f.tick_acc -= f.tick_interval;
            if (f.hp_ticks > 1) f.hp_ticks -= 1;
        }
    }
    return true;
}

fn tickPickup(f: *Field, g: *Game) bool {
    if (g.aliveUnit(f.owner) == null) return true;
    const pos = g.w.get(f.owner, .pos) orelse return true;
    if (pos.p.dist(f.p) > f.radius + 50) return true;
    if (f.heal > 0) _ = effect.healUnit(g, f.owner, f.owner, f.heal);
    if (f.cd_refund_slot < 4) {
        if (g.w.get(f.owner, .hero)) |h| {
            h.cd[f.cd_refund_slot] *= @max(0.0, 1.0 - f.cd_refund_frac);
        }
    }
    return false;
}

fn resolveTether(f: *const Field, g: *Game) void {
    const tpos = g.w.get(f.target, .pos) orelse return;
    kits.displace(g, f.target, f.p, -tpos.p.dist(f.p));
    if (f.dmg > 0) g.hit(.{ .src = f.owner, .dst = f.target, .amount = f.dmg, .dtype = f.dtype, .flags = .{ .ability = true } });
}

fn cross2(a: Vec2, b: Vec2) f32 {
    return a.x * b.y - a.y * b.x;
}

fn segsIntersect(a1: Vec2, a2: Vec2, b1: Vec2, b2: Vec2) bool {
    const da = a2.sub(a1);
    const db = b2.sub(b1);
    const d1 = cross2(db, a1.sub(b1));
    const d2 = cross2(db, a2.sub(b1));
    const d3 = cross2(da, b1.sub(a1));
    const d4 = cross2(da, b2.sub(a1));
    return ((d1 > 0 and d2 < 0) or (d1 < 0 and d2 > 0)) and ((d3 > 0 and d4 < 0) or (d3 < 0 and d4 > 0));
}

/// Exact minimum Euclidean distance between two 2D line segments `a1-a2` and `b1-b2`.
pub fn segSegDist(a1: Vec2, a2: Vec2, b1: Vec2, b2: Vec2) f32 {
    if (segsIntersect(a1, a2, b1, b2)) return 0;
    const d1 = @min(Vec2.segDist(a1, b1, b2), Vec2.segDist(a2, b1, b2));
    const d2 = @min(Vec2.segDist(b1, a1, a2), Vec2.segDist(b2, a1, a2));
    return @min(d1, d2);
}

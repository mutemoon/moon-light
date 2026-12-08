//! Summoned entities (pets, turrets, clones, soldiers): lifecycle, leash/target AI, and death explosions.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const movement = @import("movement.zig");
const effect = @import("effect.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

const pet_acquire_range: f32 = 700;
const pet_follow_dist: f32 = 160;
const pet_snap_mult: f32 = 1.5;

pub const Kind = enum(u8) { pet, turret, clone, soldier };

/// Per-summon ownership, lifetime, leash, and death-detonation state.
pub const Comp = struct {
    pub const max_count = 128;
    owner: Entity = .none,
    kind: Kind = .pet,
    ttl: f32 = 0,
    leash: f32 = 1200,
    explode_dmg: f32 = 0,
    explode_radius: f32 = 0,
    explode_dtype: data.DamageType = .magic,
    untargetable: bool = false,
    tag: u8 = 0,
    attack_vfx_slot: u8 = 255,
    attack_vfx_variant: u8 = 0,
    attack_explode: f32 = 0,
    attack_hit_style: ?data.Style = null,
    attack_dtype: data.DamageType = .physical,
    mimic_target: Entity = .none,
};

/// Parameters passed to `spawn` for creating any summon variant.
pub const SpawnOpts = struct {
    owner: Entity,
    team: u8,
    kind: Kind = .pet,
    p: Vec2,
    hp: f32 = 400,
    ad: f32 = 30,
    armor: f32 = 20,
    mr: f32 = 20,
    ms: f32 = 360,
    range: f32 = 150,
    attack_speed: f32 = 1.0,
    proj_speed: f32 = 0,
    radius: f32 = 40,
    ttl: f32 = 10,
    leash: f32 = 1200,
    explode_dmg: f32 = 0,
    explode_radius: f32 = 0,
    explode_dtype: data.DamageType = .magic,
    untargetable: bool = false,
    tag: u8 = 0,
    attack_vfx_slot: u8 = 255,
    attack_vfx_variant: u8 = 0,
    attack_explode: f32 = 0,
    attack_hit_style: ?data.Style = null,
    attack_dtype: data.DamageType = .physical,
    mimic_target: Entity = .none,
};

/// Spawns a summon unit configured by `o`, snapping placement unless `.soldier`.
pub fn spawn(g: *Game, o: SpawnOpts) Entity {
    const p = if (o.kind == .soldier) o.p else g.nav.snap(o.p);
    const face = if (g.w.get(o.owner, .pos)) |op|
        (if (p.dist(op.p) > 1.0) p.sub(op.p).angle() else op.face)
    else if (o.team == 0) @as(f32, 0) else std.math.pi;

    return g.w.spawnWith(.{
        .pos = comp.Position{ .p = p, .prev = p, .face = face, .prev_face = face },
        .unit = comp.Unit{ .kind = .summon, .team = o.team, .radius = o.radius },
        .health = comp.Health{ .hp = o.hp, .max = o.hp },
        .stats = data.Stats{
            .hp = o.hp, .ad = o.ad, .armor = o.armor, .mr = o.mr,
            .ms = o.ms, .range = o.range, .attack_speed = o.attack_speed,
        },
        .mover = comp.Mover{},
        .order = comp.Order{},
        .attack = comp.Attack{ .proj_speed = o.proj_speed },
        .buffs = comp.Buffs{},
        .summon = Comp{
            .owner = o.owner, .kind = o.kind, .ttl = o.ttl, .leash = o.leash,
            .explode_dmg = o.explode_dmg, .explode_radius = o.explode_radius,
            .explode_dtype = o.explode_dtype, .untargetable = o.untargetable, .tag = o.tag,
            .attack_vfx_slot = o.attack_vfx_slot, .attack_vfx_variant = o.attack_vfx_variant,
            .attack_explode = o.attack_explode, .attack_hit_style = o.attack_hit_style, .attack_dtype = o.attack_dtype, .mimic_target = o.mimic_target,
        },
    });
}

/// Triggers the summon's AoE death detonation once, attributing damage to its owner when present.
pub fn explode(g: *Game, e: Entity) void {
    const s = g.w.get(e, .summon) orelse return;
    if (s.explode_dmg <= 0 or s.explode_radius <= 0) return;
    const u = g.w.get(e, .unit) orelse return;
    const pos = g.w.get(e, .pos) orelse return;

    const dmg = s.explode_dmg;
    s.explode_dmg = 0; // guard against double-detonation on death + cleanup
    const src = if (!s.owner.isNone()) s.owner else e;
    const targets = effect.queryCircle(g, e, u.team, pos.p, s.explode_radius, .{});
    for (targets.slice()) |dst| {
        g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = s.explode_dtype, .flags = .{ .ability = true } });
    }
}

/// Advances summon lifetimes, handles death/owner-loss cleanup, and updates pet/clone/turret orders.
pub fn system(g: *Game) void {
    var q = g.w.query(&.{ .summon, .unit, .pos, .order, .health });
    while (q.next()) |r| {
        const s = r.get(.summon);
        const u = r.get(.unit);
        if (!u.alive) {
            explode(g, r.e);
            g.w.kill(r.e);
            continue;
        }
        s.ttl -= dt;
        const owner_alive = g.aliveUnit(s.owner) != null;
        if (s.ttl <= 0 or (s.kind != .turret and !owner_alive)) {
            explode(g, r.e);
            u.alive = false;
            g.w.kill(r.e);
            continue;
        }
        const pos = r.get(.pos);
        const order = r.get(.order);
        switch (s.kind) {
            .pet, .clone => updateFollower(g, r.e, s, u, pos, order, owner_alive),
            .turret => updateTurret(g, r.e, u, pos, order),
            .soldier => {},
        }
    }
}

fn updateFollower(g: *Game, e: Entity, s: *const Comp, u: *const comp.Unit, pos: *comp.Position, order: *comp.Order, owner_alive: bool) void {
    if (!owner_alive) return;
    const owner_pos = g.w.get(s.owner, .pos) orelse return;
    const op = owner_pos.p;
    const dist = pos.p.dist(op);
    if (s.leash > 0 and dist > s.leash) {
        if (dist > s.leash * pet_snap_mult) {
            const snap_p = g.nav.snap(op);
            pos.p = snap_p;
            pos.prev = snap_p;
            order.* = .{};
            if (g.w.get(e, .mover)) |m| movement.stop(m);
        } else {
            order.* = .{ .kind = .move, .point = op };
        }
        return;
    }
    const tgt = effect.nearestTarget(g, e, u.team, pos.p, pet_acquire_range, .{});
    if (!tgt.isNone()) {
        order.* = .{ .kind = .attack, .target = tgt };
    } else if (dist > pet_follow_dist) {
        order.* = .{ .kind = .move, .point = op };
    } else {
        order.* = .{};
    }
}

fn updateTurret(g: *Game, e: Entity, u: *const comp.Unit, pos: *const comp.Position, order: *comp.Order) void {
    const range = if (g.w.get(e, .stats)) |st| st.range + u.radius else u.radius;
    const tgt = effect.nearestTarget(g, e, u.team, pos.p, range, .{});
    order.* = if (!tgt.isNone()) .{ .kind = .attack, .target = tgt } else .{};
}

fn matches(s: *const Comp, u: *const comp.Unit, owner: Entity, tag: u8) bool {
    return u.alive and s.owner.eql(owner) and s.tag == tag;
}

/// Counts living summons owned by `owner` with matching `tag`.
pub fn countOwned(g: *Game, owner: Entity, tag: u8) u8 {
    var n: u8 = 0;
    var q = g.w.query(&.{ .summon, .unit });
    while (q.next()) |r| if (matches(r.get(.summon), r.get(.unit), owner, tag)) {
        n +|= 1;
    };
    return n;
}

/// Returns the first living summon owned by `owner` with matching `tag`, or `null`.
pub fn findOwned(g: *Game, owner: Entity, tag: u8) ?Entity {
    var q = g.w.query(&.{ .summon, .unit });
    while (q.next()) |r| if (matches(r.get(.summon), r.get(.unit), owner, tag)) return r.e;
    return null;
}

/// Trims living `(owner, tag)` summons down to at most `max_keep` by killing the lowest-TTL entries.
pub fn killOldest(g: *Game, owner: Entity, tag: u8, max_keep: u8) void {
    while (countOwned(g, owner, tag) > max_keep) {
        var best: Entity = .none;
        var min_ttl: f32 = 0;
        var q = g.w.query(&.{ .summon, .unit });
        while (q.next()) |r| {
            const s = r.get(.summon);
            if (!matches(s, r.get(.unit), owner, tag)) continue;
            if (best.isNone() or s.ttl < min_ttl) {
                min_ttl = s.ttl;
                best = r.e;
            }
        }
        if (best.isNone()) break;
        if (g.w.get(best, .summon)) |s| s.explode_dmg = 0;
        if (g.w.get(best, .unit)) |u| u.alive = false;
        g.w.kill(best);
    }
}

/// Returns true if `e` is a summon marked untargetable.
pub fn isUntargetable(g: *const Game, e: Entity) bool {
    const s = g.w.get(e, .summon) orelse return false;
    return s.untargetable;
}

test "summon expiry detonates once and attributes damage to owner" {
    const g = try Game.create(std.testing.allocator, .{ .sandbox = true });
    defer g.destroy();
    const owner = g.player;
    const foe = g.heroes[1][0];
    g.teleport(owner, .{ .x = 5000, .y = 5000 });
    g.teleport(foe, .{ .x = 5150, .y = 5000 });
    const s = spawn(g, .{ .owner = owner, .team = 0, .kind = .pet, .p = .{ .x = 5100, .y = 5000 }, .ttl = dt * 1.5, .explode_dmg = 120, .explode_radius = 200 });
    try std.testing.expectEqual(@as(u8, 1), countOwned(g, owner, 0));
    try std.testing.expect(findOwned(g, owner, 0).?.eql(s));
    system(g);
    try std.testing.expect(g.aliveUnit(s) != null);
    system(g);
    g.w.flush();
    try std.testing.expect(g.aliveUnit(s) == null);
    try std.testing.expectEqual(@as(usize, 1), g.damage.items.len);
    try std.testing.expect(g.damage.items[0].src.eql(owner));
    try std.testing.expect(g.damage.items[0].dst.eql(foe));
    explode(g, s);
    try std.testing.expectEqual(@as(usize, 1), g.damage.items.len);
}

test "summon pet leashes and killOldest caps active count" {
    const g = try Game.create(std.testing.allocator, .{ .sandbox = true });
    defer g.destroy();
    const owner = g.player;
    g.teleport(owner, .{ .x = 5000, .y = 5000 });
    const s1 = spawn(g, .{ .owner = owner, .team = 0, .kind = .pet, .p = .{ .x = 5060, .y = 5000 }, .ttl = 5, .leash = 400, .untargetable = true, .tag = 2 });
    const s2 = spawn(g, .{ .owner = owner, .team = 0, .kind = .pet, .p = .{ .x = 5080, .y = 5000 }, .ttl = 10, .leash = 400, .tag = 2 });
    try std.testing.expect(isUntargetable(g, s1));
    try std.testing.expect(!isUntargetable(g, owner));
    killOldest(g, owner, 2, 1);
    g.w.flush();
    try std.testing.expectEqual(@as(u8, 1), countOwned(g, owner, 2));
    try std.testing.expect(g.aliveUnit(s1) == null);
    try std.testing.expect(g.aliveUnit(s2) != null);
    g.teleport(owner, .{ .x = 7000, .y = 7000 });
    system(g);
    try std.testing.expect(g.w.get(s2, .pos).?.p.dist(g.w.get(owner, .pos).?.p) < 100);
}

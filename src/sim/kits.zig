//! Signature hero mechanics registry and dispatch (`kit_api.VTable`). Spec: docs/heroes.md.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const movement = @import("movement.zig");
const effect = @import("effect.zig");
const spellbook = @import("spellbook.zig");
const summon = @import("summon.zig");
const kit_api = @import("kit_api.zig");
const hero_reg = @import("heroes/registry.zig");
pub const warden = @import("kit_warden.zig");
pub const ash = @import("kit_ash.zig");
pub const aatrox = @import("kit_aatrox.zig");
pub const riven = @import("kit_riven.zig");
pub const fiora = @import("kit_fiora.zig");
pub const irelia = @import("kit_irelia.zig");
pub const camille = @import("kit_camille.zig");
pub const darius = @import("kit_darius.zig");
pub const mordekaiser = @import("kit_mordekaiser.zig");
pub const volibear = @import("kit_volibear.zig");
pub const sett = @import("kit_sett.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const Ability = data.Ability;
const dt = types.dt;

pub const BasicAttackMod = kit_api.BasicAttackMod;
pub const shell_time = warden.shell_time;
pub const crackCap = warden.crackCap;
pub const crackFraction = warden.crackFraction;
pub const mend = warden.mend;
pub const sunder = warden.sunder;

pub const ChannelState = struct {
    active: bool = false,
    slot: u8 = 255,
    t: f32 = 0,
    dur: f32 = 0,
    cursor: Vec2 = .{},
    target: Entity = .none,
    can_move: bool = false,
};

pub const DynState = struct {
    f: [12]f32 = @splat(0),
    u: [8]u8 = @splat(0),
    ent: [4]Entity = @splat(.none),
    pt: [4]Vec2 = @splat(.{}),
    recast: effect.RecastWindow = .{},
    stacks: effect.StackCounter = .{},
    channel: ChannelState = .{},
    perm_f: f32 = 0,
    perm_u: u16 = 0,
};

/// Per-hero signature state, embedded in comp.Hero.
pub const State = struct {
    cracks: f32 = 0,
    shell: f32 = 0,
    ash: ash.State = .{},
    aatrox: aatrox.State = .{},
    riven: riven.State = .{},
    fiora: fiora.State = .{},
    irelia: irelia.State = .{},
    camille: camille.State = .{},
    darius: darius.State = .{},
    mordekaiser: mordekaiser.State = .{},
    volibear: volibear.State = .{},
    sett: sett.State = .{},
    dyn: DynState = .{},
};

const registry: [data.hero_count]kit_api.VTable = blk: {
    @setEvalBranchQuota(250000);
    var r: [data.hero_count]kit_api.VTable = @splat(.{});
    r[@intFromEnum(data.HeroKind.warden)] = kit_api.build(warden);
    r[@intFromEnum(data.HeroKind.ash)] = kit_api.build(ash);
    r[@intFromEnum(data.HeroKind.aatrox)] = kit_api.build(aatrox);
    r[@intFromEnum(data.HeroKind.riven)] = kit_api.build(riven);
    r[@intFromEnum(data.HeroKind.fiora)] = kit_api.build(fiora);
    r[@intFromEnum(data.HeroKind.irelia)] = kit_api.build(irelia);
    r[@intFromEnum(data.HeroKind.camille)] = kit_api.build(camille);
    r[@intFromEnum(data.HeroKind.darius)] = kit_api.build(darius);
    r[@intFromEnum(data.HeroKind.mordekaiser)] = kit_api.build(mordekaiser);
    r[@intFromEnum(data.HeroKind.volibear)] = kit_api.build(volibear);
    r[@intFromEnum(data.HeroKind.sett)] = kit_api.build(sett);
    for (hero_reg.entries, 0..) |M, ri| r[data.core_hero_count + ri] = kit_api.build(M);
    break :blk r;
};

fn table(k: data.HeroKind) *const kit_api.VTable {
    return &registry[@intFromEnum(k)];
}

pub fn extraRange(h: ?*const comp.Hero) f32 {
    const hero = h orelse return 0;
    if (hero.kind == .aatrox) return if (hero.kit.aatrox.passive_cd <= 0) data.aatrox.passive_range else 0;
    return if (table(hero.kind).extraRange) |f| f(hero) else 0;
}

pub fn healAmp(h: *const comp.Hero) f32 {
    return if (table(h.kind).healAmp) |f| f(h) else 1.0;
}

pub fn ghost(h: *const comp.Hero) bool {
    if (h.kind == .aatrox and h.kit.aatrox.ult_t > 0) return true;
    return if (table(h.kind).ghost) |f| f(h) else false;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const sp = spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    if (sp.is_override) return sp.def.mana;
    return if (table(h.kind).manaCost) |f| f(h, slot) else sp.def.mana;
}

pub fn castWindup(h: *const comp.Hero, slot: u8) ?f32 {
    return if (table(h.kind).castWindup) |f| f(h, slot) else null;
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    return if (table(h.kind).castVariant) |f| f(h, slot) else 0;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return if (table(h.kind).canCastDuringDash) |f| f(h, slot) else false;
}

pub fn canMoveDuringCast(h: *const comp.Hero) bool {
    return h.cast.slot < 4 and ((h.cast.owner_kind == .darius and h.cast.origin_slot == 0) or (h.cast.owner_kind == .camille and h.cast.origin_slot == 1));
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (table(h.kind).onAbilityCast) |f| f(g, e, h, slot);
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (table(h.kind).stats) |f| f(h, s);
}

pub fn empoweredAttack(g: *const Game, e: Entity) bool {
    const h = g.w.get(e, .hero) orelse return false;
    return if (table(h.kind).empoweredAttack) |f| f(g, e, h) else false;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, target: Entity) BasicAttackMod {
    const h = g.w.get(e, .hero) orelse return .{};
    return if (table(h.kind).modifyBasicAttack) |f| f(g, e, h, target) else .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (table(h.kind).onBasicAttack) |f| f(g, e, target);
}

pub fn untargetable(g: *const Game, e: Entity) bool {
    if (g.w.get(e, .buffs)) |b| if (b.has(.stasis)) return true;
    if (summon.isUntargetable(g, e)) return true;
    const h = g.w.get(e, .hero) orelse return false;
    return if (table(h.kind).untargetable) |f| f(g, e, h) else false;
}

pub fn blocksDamage(g: *const Game, dst: Entity, src: Entity) bool {
    const h = g.w.get(dst, .hero) orelse return false;
    return if (table(h.kind).blocksDamage) |f| f(g, dst, h, src) else false;
}

pub fn damageMult(g: *const Game, dst: Entity, dtype: data.DamageType) f32 {
    const h = g.w.get(dst, .hero) orelse return 1.0;
    return if (table(h.kind).damageMult) |f| f(g, dst, h, dtype) else 1.0;
}

pub fn onIncomingCc(g: *const Game, dst: Entity, cc: data.Cc) bool {
    const h = g.w.get(dst, .hero) orelse return false;
    return if (table(h.kind).onIncomingCc) |f| f(g, dst, h, cc) else false;
}

pub fn realmIsolated(g: *Game, src: Entity, dst: Entity) bool {
    if (src.isNone() or dst.isNone()) return false;
    return g.fields.isolated(src, dst) or mordekaiser.realmIsolated(g, src, dst);
}

pub fn clampPos(g: *Game, e: Entity, p: Vec2) Vec2 {
    const q = g.fields.clampPos(g, e, mordekaiser.clampPos(g, e, camille.clampPos(g, e, p)));
    return if (g.arena_radius > 0 and g.w.has(e, .hero)) movement.clampArena(g, q) else q;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    ash.aim(g, e, p);
    camille.aim(g, e, p);
    if (g.w.get(e, .hero)) |h| {
        if (h.kind != .ash and h.kind != .camille) if (table(h.kind).aim) |f| f(g, e, p);
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    return if (table(h.kind).onMoveOrder) |f| f(g, e, p) else false;
}

pub fn tick(g: *Game) void {
    var q = g.w.query(&.{ .hero, .unit, .health });
    while (q.next()) |r| {
        const h = r.get(.hero);
        const k = &h.kit;
        if (!r.get(.unit).alive) {
            const st = k.ash.stacks;
            const steal_dst = k.mordekaiser.steal_dst;
            const steal_st = k.mordekaiser.steal_stats;
            const pf = k.dyn.perm_f;
            const pu = k.dyn.perm_u;
            k.* = .{ .ash = .{ .stacks = st }, .mordekaiser = .{ .steal_dst = steal_dst, .steal_stats = steal_st }, .dyn = .{ .perm_f = pf, .perm_u = pu } };
            continue;
        }
        tickResources(g, r.e, h);
        tickChannel(g, r.e, h);
        if (table(h.kind).tick) |f| f(g, r.e, h);
        if (h.kind != .warden and h.kit.shell > 0) warden.tickShell(g, r.e, h);
    }
}

fn tickResources(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = data.hero(h.kind);
    const st = g.w.get(e, .stats).?.*;
    switch (d.resource) {
        .energy => h.mp = @min(st.mp, h.mp + 10.0 * dt),
        .ammo => if (k_reload(&h.kit.dyn)) {
            h.kit.dyn.u[7] = d.ammo_max;
        },
        else => {},
    }
}

fn k_reload(dyn: *DynState) bool {
    if (dyn.f[11] <= 0) return false;
    dyn.f[11] -= dt;
    if (dyn.f[11] <= 0) {
        dyn.f[11] = 0;
        return true;
    }
    return false;
}

fn tickChannel(g: *Game, e: Entity, h: *comp.Hero) void {
    const ch = &h.kit.dyn.channel;
    if (!ch.active) return;
    if (g.w.get(e, .buffs)) |b| if (effect.blocksCast(b)) {
        ch.* = .{};
        return;
    };
    ch.t -= dt;
    if (ch.t <= 0) {
        const slot = ch.slot;
        const cur = ch.cursor;
        const tgt = ch.target;
        ch.* = .{};
        if (table(h.kind).onChannelEnd) |f| f(g, e, h, slot, cur, tgt);
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    if (table(h.kind).onHurt) |f| f(g, e, h, max_hp, dealt, dtype);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (table(h.kind).onDamageDealt) |f| f(g, src, dst, h, tu, dealt, flags);
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    if (table(kh.kind).onKill) |f| f(g, killer, kh, victim, victim_kind);
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    if (table(h.kind).onDeath) |f| f(g, e, h);
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const h = g.w.get(killer, .hero) orelse return;
    if (table(h.kind).onHeroTakedown) |f| f(g, killer, victim);
}

pub fn bonusDamage(h: *const comp.Hero, a: *const Ability) f32 {
    return if (table(h.kind).bonusDamage) |f| f(h, a) else 0;
}

fn hasEnemyHeroInRange(g: *Game, e: Entity, range: f32) bool {
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.aimable(fe, u.team) or realmIsolated(g, e, fe)) continue;
        if (g.w.get(fe, .pos).?.p.dist(pos) <= range) return true;
    }
    return false;
}

fn hasEnemyUnitInRange(g: *Game, e: Entity, range: f32) bool {
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, u.team) or realmIsolated(g, e, r.e)) continue;
        if (r.get(.pos).p.dist(pos) <= range + tu.radius) return true;
    }
    return false;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot >= 4) return false;
    const sp = spellbook.resolveSlot(h, slot);
    if (table(sp.owner_kind).canCast) |f| return f(g, e, h, sp.origin_slot, cursor);
    const a = sp.def;
    return switch (sp.owner_kind) {
        .darius, .sett, .camille, .fiora, .mordekaiser => if (sp.origin_slot == 3)
            hasEnemyHeroInRange(g, e, a.range)
        else if (sp.owner_kind == .camille and sp.origin_slot == 2 and h.kit.camille.e_wall_t <= 0)
            if (cursor) |c| ash.wallAhead(g, g.w.get(e, .pos).?.p, c, a.range) != null else true
        else
            true,
        .irelia => if (sp.origin_slot == 0) hasEnemyUnitInRange(g, e, a.range) else true,
        .volibear => if (sp.origin_slot == 1) hasEnemyUnitInRange(g, e, a.range) else true,
        else => true,
    };
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot < 4 and h.spell.overrides[slot].active) return false;
    return if (table(h.kind).intercept) |f| f(g, e, h, slot, cursor) else false;
}

pub fn specialCtx(ctx: kit_api.CastCtx) void {
    if (table(ctx.spell.owner_kind).special) |f| f(ctx) else unreachable;
}

pub fn special(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const st = g.w.get(e, .stats).?.*;
    for (std.enums.values(data.HeroKind)) |k| {
        for (&data.hero(k).abilities, 0..) |*ab, i| {
            if (ab == a) {
                specialCtx(.{
                    .g = g, .e = e, .h = h, .slot = @intCast(i),
                    .spell = .{ .def = a, .owner_kind = k, .origin_slot = @intCast(i), .rank = h.rank[i] },
                    .dmg = dmg, .cursor = cursor, .stats = st,
                });
                return;
            }
        }
    }
    unreachable;
}

pub fn aiCombo(ctx: kit_api.AiCtx) ?bool {
    const f = table(ctx.h.kind).aiCombo orelse return null;
    return f(ctx);
}

pub fn displace(g: *Game, dst: Entity, c: Vec2, amount: f32) void {
    effect.displaceUnit(g, dst, c, amount);
}

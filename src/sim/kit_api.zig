//! Comptime VTable interface for hero kits so `kits.zig` dispatches via a uniform table.
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const spellbook = @import("spellbook.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;

/// Per-attack overrides returned by `modifyBasicAttack`.
pub const BasicAttackMod = struct {
    bonus: f32 = 0,
    extra_phys: f32 = 0,
    magic_bonus: f32 = 0,
    force_crit: bool = false,
    crit_mult: f32 = 0,
    true_frac: f32 = 0,
    hit_style: ?data.Style = null,
    instant: bool = false,
    vfx_slot: u8 = 255,
    vfx_variant: u8 = 0,
    extra_visual_shots: u8 = 0,
};

/// Context passed into kit `special` handlers when an ability finishes windup.
pub const CastCtx = struct {
    g: *Game,
    e: Entity,
    h: *comp.Hero,
    slot: u8,
    spell: spellbook.ResolvedSpell,
    dmg: f32,
    cursor: Vec2,
    stats: data.Stats,
};

/// Context passed into kit `aiCombo` handlers: one ready ability slot against the bot's current target.
pub const AiCtx = struct {
    g: *Game,
    e: Entity,
    h: *comp.Hero,
    st: *data.Stats,
    /// Bot position.
    p: Vec2,
    slot: u8,
    a: *const data.Ability,
    /// Target position and velocity (units per second).
    tp: Vec2,
    vel: Vec2,
    dist: f32,
    ehp: *const comp.Health,

    /// Orders the bot to cast `slot` at `at`; returns true so combos can `return ctx.cast(at)`.
    pub fn cast(ctx: AiCtx, at: Vec2) bool {
        ctx.g.command(ctx.e, .{ .cast = .{ .slot = ctx.slot, .at = at } });
        return true;
    }
};

/// Uniform dispatch table built at comptime from a kit module's exported declarations.
pub const VTable = struct {
    tick: ?*const fn (g: *Game, e: Entity, h: *comp.Hero) void = null,
    stats: ?*const fn (h: *const comp.Hero, s: *data.Stats) void = null,
    extraRange: ?*const fn (h: *const comp.Hero) f32 = null,
    healAmp: ?*const fn (h: *const comp.Hero) f32 = null,
    ghost: ?*const fn (h: *const comp.Hero) bool = null,
    manaCost: ?*const fn (h: *const comp.Hero, slot: u8) f32 = null,
    castWindup: ?*const fn (h: *const comp.Hero, slot: u8) ?f32 = null,
    castVariant: ?*const fn (h: *const comp.Hero, slot: u8) u8 = null,
    canCastDuringDash: ?*const fn (h: *const comp.Hero, slot: u8) bool = null,
    onAbilityCast: ?*const fn (g: *Game, e: Entity, h: *comp.Hero, slot: u8) void = null,
    empoweredAttack: ?*const fn (g: *const Game, e: Entity, h: *const comp.Hero) bool = null,
    modifyBasicAttack: ?*const fn (g: *Game, e: Entity, h: *comp.Hero, target: Entity) BasicAttackMod = null,
    onBasicAttack: ?*const fn (g: *Game, e: Entity, target: Entity) void = null,
    untargetable: ?*const fn (g: *const Game, e: Entity, h: *const comp.Hero) bool = null,
    blocksDamage: ?*const fn (g: *const Game, dst: Entity, h: *const comp.Hero, src: Entity) bool = null,
    damageMult: ?*const fn (g: *const Game, dst: Entity, h: *const comp.Hero, dtype: data.DamageType) f32 = null,
    onIncomingCc: ?*const fn (g: *const Game, dst: Entity, h: *comp.Hero, cc: data.Cc) bool = null,
    onHurt: ?*const fn (g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void = null,
    onDamageDealt: ?*const fn (g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void = null,
    onKill: ?*const fn (g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void = null,
    onDeath: ?*const fn (g: *Game, e: Entity, h: *comp.Hero) void = null,
    onHeroTakedown: ?*const fn (g: *Game, killer: Entity, victim: Entity) void = null,
    bonusDamage: ?*const fn (h: *const comp.Hero, a: *const data.Ability) f32 = null,
    canCast: ?*const fn (g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool = null,
    intercept: ?*const fn (g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool = null,
    special: ?*const fn (ctx: CastCtx) void = null,
    aim: ?*const fn (g: *Game, e: Entity, p: Vec2) void = null,
    onMoveOrder: ?*const fn (g: *Game, e: Entity, p: Vec2) bool = null,
    aiCombo: ?*const fn (ctx: AiCtx) bool = null,
    onChannelEnd: ?*const fn (g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void = null,
};

fn optFn(comptime Mod: type, comptime name: []const u8, comptime Fn: type) ?*const Fn {
    if (!@hasDecl(Mod, name)) return null;
    if (@TypeOf(@field(Mod, name)) != Fn) @compileError(@typeName(Mod) ++ "." ++ name ++ " signature mismatch");
    return &@field(Mod, name);
}

fn bindHeroQuery(comptime Mod: type, comptime name: []const u8) ?*const fn (*const Game, Entity, *const comp.Hero) bool {
    if (!@hasDecl(Mod, name)) return null;
    const F = @TypeOf(@field(Mod, name));
    if (F == fn (*const Game, Entity, *const comp.Hero) bool) return &@field(Mod, name);
    return switch (@typeInfo(F).@"fn".param_types.len) {
        1 => struct { fn c(_: *const Game, _: Entity, h: *const comp.Hero) bool { return @field(Mod, name)(h); } }.c,
        2 => struct { fn c(g: *const Game, e: Entity, _: *const comp.Hero) bool { return @field(Mod, name)(g, e); } }.c,
        else => @compileError(@typeName(Mod) ++ "." ++ name ++ " unsupported arity"),
    };
}

fn bindOnIncomingCc(comptime Mod: type) ?*const fn (*const Game, Entity, *comp.Hero, data.Cc) bool {
    if (!@hasDecl(Mod, "onIncomingCc")) return null;
    const F = @TypeOf(Mod.onIncomingCc);
    if (F == fn (*const Game, Entity, *comp.Hero, data.Cc) bool) return &Mod.onIncomingCc;
    return switch (@typeInfo(F).@"fn".param_types.len) {
        2 => struct { fn c(_: *const Game, _: Entity, h: *comp.Hero, cc: data.Cc) bool { return Mod.onIncomingCc(h, cc); } }.c,
        3 => struct { fn c(g: *const Game, dst: Entity, _: *comp.Hero, cc: data.Cc) bool { return Mod.onIncomingCc(g, dst, cc); } }.c,
        else => @compileError(@typeName(Mod) ++ ".onIncomingCc unsupported arity"),
    };
}

fn bindTargetQuery(comptime Mod: type, comptime name: []const u8, comptime Arg: type, comptime Ret: type) ?*const fn (*const Game, Entity, *const comp.Hero, Arg) Ret {
    if (!@hasDecl(Mod, name)) return null;
    const F = @TypeOf(@field(Mod, name));
    if (F == fn (*const Game, Entity, *const comp.Hero, Arg) Ret) return &@field(Mod, name);
    return switch (@typeInfo(F).@"fn".param_types.len) {
        2 => struct { fn c(_: *const Game, _: Entity, h: *const comp.Hero, a: Arg) Ret { return @field(Mod, name)(h, a); } }.c,
        3 => struct { fn c(g: *const Game, dst: Entity, _: *const comp.Hero, a: Arg) Ret { return @field(Mod, name)(g, dst, a); } }.c,
        else => @compileError(@typeName(Mod) ++ "." ++ name ++ " unsupported arity"),
    };
}

fn bindModifyBasicAttack(comptime Mod: type) ?*const fn (*Game, Entity, *comp.Hero, Entity) BasicAttackMod {
    if (!@hasDecl(Mod, "modifyBasicAttack")) return null;
    const F = @TypeOf(Mod.modifyBasicAttack);
    if (F == fn (*Game, Entity, *comp.Hero, Entity) BasicAttackMod) return &Mod.modifyBasicAttack;
    return switch (@typeInfo(F).@"fn".param_types.len) {
        4 => struct { fn c(g: *Game, e: Entity, h: *comp.Hero, t: Entity) BasicAttackMod { return Mod.modifyBasicAttack(g, e, h, t); } }.c,
        3 => struct { fn c(g: *Game, e: Entity, h: *comp.Hero, _: Entity) BasicAttackMod { return Mod.modifyBasicAttack(g, e, h); } }.c,
        1 => struct { fn c(_: *Game, _: Entity, h: *comp.Hero, _: Entity) BasicAttackMod { return Mod.modifyBasicAttack(h); } }.c,
        else => @compileError(@typeName(Mod) ++ ".modifyBasicAttack unsupported arity"),
    };
}

fn bindOnHurt(comptime Mod: type) ?*const fn (*Game, Entity, *comp.Hero, f32, f32, data.DamageType) void {
    if (!@hasDecl(Mod, "onHurt")) return null;
    const F = @TypeOf(Mod.onHurt);
    if (F == fn (*Game, Entity, *comp.Hero, f32, f32, data.DamageType) void) return &Mod.onHurt;
    const info = @typeInfo(F).@"fn";
    return switch (info.param_types.len) {
        6 => struct { fn c(g: *Game, e: Entity, h: *comp.Hero, m: f32, d: f32, t: data.DamageType) void { Mod.onHurt(g, e, h, m, d, t); } }.c,
        4 => if (info.param_types[3] == data.DamageType)
            struct { fn c(_: *Game, _: Entity, h: *comp.Hero, m: f32, d: f32, t: data.DamageType) void { Mod.onHurt(h, m, d, t); } }.c
        else
            struct { fn c(g: *Game, e: Entity, h: *comp.Hero, m: f32, d: f32, _: data.DamageType) void {
                Mod.onHurt(h, m, d, if (g.w.get(e, .health)) |hp| g.w.get(hp.last_src, .unit) else null);
            } }.c,
        3 => struct { fn c(g: *Game, e: Entity, h: *comp.Hero, _: f32, _: f32, _: data.DamageType) void { Mod.onHurt(g, e, h); } }.c,
        else => @compileError(@typeName(Mod) ++ ".onHurt unsupported arity"),
    };
}

fn bindOnDamageDealt(comptime Mod: type) ?*const fn (*Game, Entity, Entity, *comp.Hero, *const comp.Unit, f32, comp.DamageFlags) void {
    if (!@hasDecl(Mod, "onDamageDealt")) return null;
    const F = @TypeOf(Mod.onDamageDealt);
    if (F == fn (*Game, Entity, Entity, *comp.Hero, *const comp.Unit, f32, comp.DamageFlags) void) return &Mod.onDamageDealt;
    if (@typeInfo(F).@"fn".param_types.len == 6)
        return struct { fn c(g: *Game, s: Entity, _: Entity, h: *comp.Hero, tu: *const comp.Unit, d: f32, fl: comp.DamageFlags) void { Mod.onDamageDealt(g, s, h, tu, d, fl); } }.c;
    @compileError(@typeName(Mod) ++ ".onDamageDealt unsupported arity");
}

fn bindOnKill(comptime Mod: type) ?*const fn (*Game, Entity, *comp.Hero, Entity, data.UnitKind) void {
    if (!@hasDecl(Mod, "onKill")) return null;
    const F = @TypeOf(Mod.onKill);
    if (F == fn (*Game, Entity, *comp.Hero, Entity, data.UnitKind) void) return &Mod.onKill;
    return switch (@typeInfo(F).@"fn".param_types.len) {
        4 => struct { fn c(g: *Game, k: Entity, kh: *comp.Hero, v: Entity, _: data.UnitKind) void { Mod.onKill(g, k, kh, v); } }.c,
        2 => struct { fn c(_: *Game, _: Entity, kh: *comp.Hero, _: Entity, vk: data.UnitKind) void { Mod.onKill(kh, vk); } }.c,
        else => @compileError(@typeName(Mod) ++ ".onKill unsupported arity"),
    };
}

fn bindOnDeath(comptime Mod: type) ?*const fn (*Game, Entity, *comp.Hero) void {
    if (!@hasDecl(Mod, "onDeath")) return null;
    const F = @TypeOf(Mod.onDeath);
    if (F == fn (*Game, Entity, *comp.Hero) void) return &Mod.onDeath;
    if (@typeInfo(F).@"fn".param_types.len == 1)
        return struct { fn c(_: *Game, _: Entity, h: *comp.Hero) void { Mod.onDeath(h); } }.c;
    @compileError(@typeName(Mod) ++ ".onDeath unsupported arity");
}

fn bindOnHeroTakedown(comptime Mod: type) ?*const fn (*Game, Entity, Entity) void {
    if (!@hasDecl(Mod, "onHeroTakedown")) return null;
    const F = @TypeOf(Mod.onHeroTakedown);
    if (F == fn (*Game, Entity, Entity) void) return &Mod.onHeroTakedown;
    if (@typeInfo(F).@"fn".param_types.len == 2)
        return struct { fn c(g: *Game, k: Entity, _: Entity) void { Mod.onHeroTakedown(g, k); } }.c;
    @compileError(@typeName(Mod) ++ ".onHeroTakedown unsupported arity");
}

fn bindSpecial(comptime Mod: type) ?*const fn (CastCtx) void {
    if (!@hasDecl(Mod, "special")) return null;
    const F = @TypeOf(Mod.special);
    if (F == fn (CastCtx) void) return &Mod.special;
    if (@typeInfo(F).@"fn".param_types.len == 5)
        return struct { fn c(ctx: CastCtx) void { Mod.special(ctx.g, ctx.e, ctx.spell.def, ctx.dmg, ctx.cursor); } }.c;
    @compileError(@typeName(Mod) ++ ".special unsupported arity");
}

/// Builds a `VTable` for `Mod` at comptime, binding any implemented hooks and leaving others `null`.
pub fn build(comptime Mod: type) VTable {
    return .{
        .tick = optFn(Mod, "tick", fn (*Game, Entity, *comp.Hero) void),
        .stats = optFn(Mod, "stats", fn (*const comp.Hero, *data.Stats) void),
        .extraRange = optFn(Mod, "extraRange", fn (*const comp.Hero) f32),
        .healAmp = optFn(Mod, "healAmp", fn (*const comp.Hero) f32),
        .ghost = optFn(Mod, "ghost", fn (*const comp.Hero) bool),
        .manaCost = optFn(Mod, "manaCost", fn (*const comp.Hero, u8) f32),
        .castWindup = optFn(Mod, "castWindup", fn (*const comp.Hero, u8) ?f32),
        .castVariant = optFn(Mod, "castVariant", fn (*const comp.Hero, u8) u8),
        .canCastDuringDash = optFn(Mod, "canCastDuringDash", fn (*const comp.Hero, u8) bool),
        .onAbilityCast = optFn(Mod, "onAbilityCast", fn (*Game, Entity, *comp.Hero, u8) void),
        .empoweredAttack = bindHeroQuery(Mod, "empoweredAttack"),
        .modifyBasicAttack = bindModifyBasicAttack(Mod),
        .onBasicAttack = optFn(Mod, "onBasicAttack", fn (*Game, Entity, Entity) void),
        .untargetable = bindHeroQuery(Mod, "untargetable"),
        .blocksDamage = bindTargetQuery(Mod, "blocksDamage", Entity, bool),
        .damageMult = bindTargetQuery(Mod, "damageMult", data.DamageType, f32),
        .onIncomingCc = bindOnIncomingCc(Mod),
        .onHurt = bindOnHurt(Mod),
        .onDamageDealt = bindOnDamageDealt(Mod),
        .onKill = bindOnKill(Mod),
        .onDeath = bindOnDeath(Mod),
        .onHeroTakedown = bindOnHeroTakedown(Mod),
        .bonusDamage = optFn(Mod, "bonusDamage", fn (*const comp.Hero, *const data.Ability) f32),
        .canCast = optFn(Mod, "canCast", fn (*Game, Entity, *const comp.Hero, u8, ?Vec2) bool),
        .intercept = optFn(Mod, "intercept", fn (*Game, Entity, *comp.Hero, u8, Vec2) bool),
        .special = bindSpecial(Mod),
        .aim = optFn(Mod, "aim", fn (*Game, Entity, Vec2) void),
        .onMoveOrder = optFn(Mod, "onMoveOrder", fn (*Game, Entity, Vec2) bool),
        .aiCombo = optFn(Mod, "aiCombo", fn (AiCtx) bool),
        .onChannelEnd = optFn(Mod, "onChannelEnd", fn (*Game, Entity, *comp.Hero, u8, Vec2, Entity) void),
    };
}

//! Per-hero spellbook state: form swaps, stolen/overridden slots, charge banks, and corpse morphing.
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const effect = @import("effect.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

pub const morph_duration: f32 = 10.0;
pub const morph_heal_pct: f32 = 0.08;
pub const sylas_ad_to_ap_ratio: f32 = 0.6;

/// Temporary replacement for one of a hero's 4 ability slots (e.g. stolen ult or morph R).
pub const SlotOverride = struct {
    active: bool = false,
    origin_hero: data.HeroKind = .warden,
    origin_slot: u8 = 0,
    rank: u8 = 1,
    uses_left: u8 = 1,
    expire_t: f32 = 0,
    convert_ad_to_ap: bool = false,
    free_mana: bool = false,
};

/// Snapshot of the caster's original kit and items while transformed into a slain hero's corpse.
pub const MorphState = struct {
    active: bool = false,
    original_kind: data.HeroKind = .warden,
    original_proj_speed: f32 = 0,
    original_items: [6]data.ItemId = @splat(.none),
    original_cd: [4]f32 = @splat(0),
    original_cd_max: [4]f32 = @splat(1),
    original_form: u8 = 0,
    timer: f32 = 0,
    free_r_ready: bool = false,
};

pub const ChargeSlot = effect.ChargeBank;

/// Pure POD spellbook state embedded in `comp.Hero`.
pub const State = struct {
    form: u8 = 0,
    alt_cd: [4]f32 = @splat(0),
    alt_cd_max: [4]f32 = @splat(1),
    overrides: [4]SlotOverride = @splat(.{}),
    charges: [4]effect.ChargeBank = @splat(.{}),
    morph: MorphState = .{},
};

/// Result of resolving which ability definition currently backs slot `0..3`.
pub const ResolvedSpell = struct {
    def: *const data.Ability,
    owner_kind: data.HeroKind,
    origin_slot: u8,
    rank: u8,
    is_override: bool = false,
    convert_ad_to_ap: bool = false,
    free_mana: bool = false,
};

/// Resolves the active ability in `slot`: slot override -> alt form -> base kit.
pub fn resolveSlot(h: *const comp.Hero, slot: u8) ResolvedSpell {
    const s: u8 = if (slot < 4) slot else 0;
    const ov = h.spell.overrides[s];
    if (ov.active) {
        const os: u8 = if (ov.origin_slot < 4) ov.origin_slot else 0;
        return .{
            .def = &data.hero(ov.origin_hero).abilities[os],
            .owner_kind = ov.origin_hero,
            .origin_slot = os,
            .rank = ov.rank,
            .is_override = true,
            .convert_ad_to_ap = ov.convert_ad_to_ap,
            .free_mana = ov.free_mana,
        };
    }
    const def = data.hero(h.kind);
    if (h.spell.form == 1 and def.alt_abilities != null) {
        return .{
            .def = &def.alt_abilities.?[s],
            .owner_kind = h.kind,
            .origin_slot = s,
            .rank = h.rank[s],
        };
    }
    return .{
        .def = &def.abilities[s],
        .owner_kind = h.kind,
        .origin_slot = s,
        .rank = h.rank[s],
    };
}

/// Computes resolved spell damage, converting AP into AD on pure-AD stolen spells when enabled.
pub fn computeDamage(sp: ResolvedSpell, st: data.Stats) f32 {
    if (sp.convert_ad_to_ap and sp.def.ad > 0 and sp.def.ap == 0) {
        var eff_stats = st;
        eff_stats.ad += st.ap * sylas_ad_to_ap_ratio;
        return sp.def.damage(sp.rank, eff_stats);
    }
    return sp.def.damage(sp.rank, st);
}

/// Returns effective mana cost for a resolved spell (0 when cast via a free override).
pub fn effectiveManaCost(sp: ResolvedSpell) f32 {
    return if (sp.free_mana) 0 else sp.def.mana;
}

/// Installs an overridden ability into `dst_slot` from `target_hero`'s `src_slot`.
pub fn stealAbility(
    h: *comp.Hero,
    dst_slot: u8,
    target_hero: data.HeroKind,
    src_slot: u8,
    rank: u8,
    dur: f32,
    convert_ad_to_ap: bool,
) void {
    if (dst_slot >= 4 or src_slot >= 4) return;
    h.spell.overrides[dst_slot] = .{
        .active = true,
        .origin_hero = target_hero,
        .origin_slot = src_slot,
        .rank = @max(1, rank),
        .uses_left = 1,
        .expire_t = dur,
        .convert_ad_to_ap = convert_ad_to_ap,
    };
}

/// Consumes one use of an overridden slot and ends morph early when casting the morphed free R.
pub fn consumeOverrideUse(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (slot >= 4) return;
    const ov = &h.spell.overrides[slot];
    if (ov.active) {
        ov.uses_left -|= 1;
        if (ov.uses_left == 0) ov.* = .{};
    }
    if (h.spell.morph.active and slot == 3 and h.spell.morph.free_r_ready) {
        endMorph(g, e);
    }
}

/// Toggles between base form (0) and alternate form (1), swapping cooldown arrays and projectile speed.
pub fn toggleForm(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    h.spell.form = if (h.spell.form == 0) 1 else 0;
    const tmp_cd = h.cd;
    h.cd = h.spell.alt_cd;
    h.spell.alt_cd = tmp_cd;
    const tmp_max = h.cd_max;
    h.cd_max = h.spell.alt_cd_max;
    h.spell.alt_cd_max = tmp_max;
    if (g.w.get(e, .attack)) |at| {
        const def = data.hero(h.kind);
        at.proj_speed = if (h.spell.form == 1)
            (if (def.alt_form) |af| af.proj_speed else def.projectile_speed)
        else
            def.projectile_speed;
    }
    g.emit(.{ .form_swap = .{ .src = e, .form = h.spell.form } });
}

/// Returns bonus stats from the hero's alternate form when `form == 1`.
pub fn activeFormStats(h: *const comp.Hero) data.Stats {
    if (h.spell.form != 1) return .{};
    if (data.hero(h.kind).alt_form) |af| return af.stats;
    return .{};
}

/// Returns attack-range delta from the hero's alternate form when `form == 1`.
pub fn activeRangeDelta(h: *const comp.Hero) f32 {
    if (h.spell.form != 1) return 0;
    if (data.hero(h.kind).alt_form) |af| return af.range_delta;
    return 0;
}

/// Configures a charge bank for `slot` (e.g. multi-charge abilities).
pub fn initCharges(h: *comp.Hero, slot: u8, max: u8, recharge: f32, start_charges: u8) void {
    if (slot >= 4) return;
    const cap = @max(1, max);
    const cur = @min(start_charges, cap);
    h.spell.charges[slot] = .{
        .charges = cur,
        .max = cap,
        .timer = if (cur < cap) recharge else 0,
        .recharge = @max(0.1, recharge),
    };
}

/// Spends one charge from `slot` and starts recharging if needed; returns false if empty.
pub fn consumeCharge(h: *comp.Hero, slot: u8) bool {
    if (slot >= 4) return false;
    const c = &h.spell.charges[slot];
    if (c.max <= 1) return true;
    if (c.charges == 0) return false;
    c.charges -= 1;
    if (c.timer <= 0) c.timer = c.recharge;
    return true;
}

/// Consumes a corpse field at `corpse_idx`, morphing the caster into that hero for 10s with a free R override.
pub fn beginMorph(g: *Game, e: Entity, corpse_idx: usize) bool {
    if (corpse_idx >= g.fields.list.len) return false;
    const f = &g.fields.list[corpse_idx];
    if (f.kind != .corpse or f.corpse.consumed) return false;
    const h = g.w.get(e, .hero) orelse return false;
    const at = g.w.get(e, .attack) orelse return false;

    const c_kind = f.corpse.kind;
    const c_items = f.corpse.items;
    const c_max_hp = f.corpse.max_hp;
    f.corpse.consumed = true;
    f.left = 0;
    f.kind = .none;

    // Restore original hero before chaining a second corpse so original_kind stays accurate.
    if (h.spell.morph.active) endMorph(g, e);
    h.spell.morph = .{
        .active = true,
        .original_kind = h.kind,
        .original_proj_speed = at.proj_speed,
        .original_items = h.items,
        .original_cd = h.cd,
        .original_cd_max = h.cd_max,
        .original_form = h.spell.form,
        .timer = morph_duration,
        .free_r_ready = true,
    };
    h.kind = c_kind;
    h.items = c_items;
    at.proj_speed = data.hero(c_kind).projectile_speed;
    h.spell.form = 0;
    h.cd = .{ 0, 0, 0, 0 };
    h.cd_max = .{ 1, 1, 1, 1 };
    h.spell.overrides[3] = .{
        .active = true,
        .origin_hero = h.spell.morph.original_kind,
        .origin_slot = 3,
        .rank = @max(1, h.rank[3]),
        .uses_left = 1,
        .expire_t = morph_duration,
        .free_mana = true,
    };
    if (g.w.get(e, .health)) |hp| {
        const heal_amt = c_max_hp * morph_heal_pct;
        hp.hp = @min(hp.max, hp.hp + heal_amt);
        const pos = if (g.w.get(e, .pos)) |p| p.p else Vec2{};
        g.emit(.{ .heal = .{ .p = pos, .amount = heal_amt } });
    }
    g.emit(.{ .morph = .{ .src = e, .kind = c_kind, .start = true } });
    return true;
}

/// Restores the caster's snapshotted hero identity, items, cooldowns, and form after morph ends.
pub fn endMorph(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (!h.spell.morph.active) return;
    const m = h.spell.morph;
    h.kind = m.original_kind;
    h.items = m.original_items;
    if (g.w.get(e, .attack)) |at| at.proj_speed = m.original_proj_speed;
    h.spell.form = m.original_form;
    h.cd = m.original_cd;
    h.cd_max = m.original_cd_max;
    h.spell.overrides[3] = .{};
    h.spell.morph = .{};
    g.emit(.{ .morph = .{ .src = e, .kind = h.kind, .start = false } });
}

/// Advances alt cooldowns, override expirations, multi-charge banks, and morph timer for `h`.
pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    for (&h.spell.alt_cd) |*c| c.* = @max(0, c.* - dt);
    for (&h.spell.overrides) |*ov| {
        if (!ov.active) continue;
        ov.expire_t -= dt;
        if (ov.expire_t <= 0) ov.* = .{};
    }
    for (&h.spell.charges) |*c| {
        if (c.max <= 1) continue;
        if (c.charges >= c.max) {
            c.timer = 0;
            continue;
        }
        if (c.timer <= 0) c.timer = @max(dt, c.recharge);
        c.timer -= dt;
        if (c.timer <= 0) {
            c.charges += 1;
            c.timer = if (c.charges < c.max) c.recharge else 0;
        }
    }
    if (h.spell.morph.active) {
        h.spell.morph.timer -= dt;
        if (h.spell.morph.timer <= 0) endMorph(g, e);
    }
}

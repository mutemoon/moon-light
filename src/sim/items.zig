//! League of Legends 2026 item passives, actives, combat scaling, and cooldowns.
const std = @import("std");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const movement = @import("movement.zig");
const kits = @import("kits.zig");
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

pub const State = struct {
    tiamat_cd: f32 = 0, // shared active CD for Tiamat / Ravenous / Stridebreaker
    tiamat_max: f32 = 10,
    stasis_cd: f32 = 0, // Zhonya's Hourglass 120s
    spellblade_cd: f32 = 0, // Sheen / Trinity Force 1.5s
    spellblade_t: f32 = 0, // armed window (10s)
    sunder_cd: f32 = 0, // Sundered Sky 6s
    eclipse_cd: f32 = 0, // Eclipse 6s
    eclipse_hits: u8 = 0,
    eclipse_win: f32 = 0,
    botrk_cd: f32 = 0, // BotRK 3-hit MS steal 15s
    botrk_hits: u8 = 0,
    botrk_win: f32 = 0,
    bastion_cd: f32 = 0, // Bastionbreaker 8s ability true dmg
    bastion_tower_t: f32 = 0, // Bastionbreaker takedown tower burn window
    heartsteel_hp: f32 = 0, // Permanent bonus HP stacked by Heartsteel
    heartsteel_charge: f32 = 0, // 0..3s proximity charge
    heartsteel_cd: f32 = 0, // 30s
    combat_t: f32 = 0, // seconds remaining in champion combat
    combat_ramp: f32 = 0, // 0..5s champion combat ramp (Jak'Sho / Riftmaker / Liandry)
    sunfire_t: f32 = 0, // 0.5s Immolate tick accumulator
    despair_t: f32 = 0, // 4.0s Unending Despair pulse accumulator
    dd_pool: f32 = 0, // Death's Dance staggered damage pool (bled over 3s)
    shojin_stacks: u8 = 0, // 0..4 Spear of Shojin stacks
    shojin_t: f32 = 0,
    armor_shred: u8 = 0, // Black Cleaver incoming shred (0..6, 5% each)
    armor_shred_t: f32 = 0,
    mr_shred: u8 = 0, // Bloodletter's incoming shred (0..4, 7.5% each)
    mr_shred_t: f32 = 0,
    doran_ring_t: f32 = 0, // Doran's Ring 5s champion-hit bonus regen
    missing_hp: f32 = 0, // Cached missing-HP fraction (0..1) for Overlord's Bloodmail
};

pub const Cooldown = struct { cd: f32 = 0, max: f32 = 1 };

fn baseStats(h: *const comp.Hero) data.Stats {
    const d = data.hero(h.kind);
    var s = d.base;
    s.addScaled(d.per, @floatFromInt(h.level - 1));
    return s;
}

/// Item-driven stat modifiers layered onto heroStats.
pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const base = baseStats(h);
    s.hp += h.item.heartsteel_hp;
    const bonus_hp = @max(0, s.hp - base.hp);
    const bonus_armor = @max(0, s.armor - base.armor);
    const bonus_mr = @max(0, s.mr - base.mr);

    if (h.hasPassive(.steraks_gage)) s.ad += base.ad * 0.45;
    if (h.hasPassive(.overlords_bloodmail)) {
        s.ad += bonus_hp * 0.025;
        const miss = std.math.clamp(h.item.missing_hp / 0.70, 0, 1);
        s.ad *= 1.0 + 0.12 * miss;
    }
    if (h.hasPassive(.riftmaker)) {
        s.ap += bonus_hp * 0.02;
        if (h.item.combat_ramp >= 4.0) s.omnivamp += 0.10;
    }
    if (h.hasPassive(.jaksho) and h.item.combat_ramp >= 5.0) {
        s.armor += bonus_armor * 0.30;
        s.mr += bonus_mr * 0.30;
    }
    if (h.hasPassive(.rabadons)) s.ap *= 1.30;
    if (h.item.armor_shred > 0) s.armor *= 1.0 - 0.05 * @as(f32, @floatFromInt(h.item.armor_shred));
    if (h.item.mr_shred > 0) s.mr *= 1.0 - 0.075 * @as(f32, @floatFromInt(h.item.mr_shred));
}

pub fn tenacity(h: *const comp.Hero) f32 {
    var rem: f32 = 1.0;
    if (h.hasPassive(.merc_treads)) rem *= 0.70;
    if (h.hasPassive(.steraks_gage)) rem *= 0.80;
    return 1.0 - rem;
}

pub fn healAmp(h: *const comp.Hero, b: ?*const comp.Buffs) f32 {
    var m: f32 = if (h.hasPassive(.spirit_visage)) 1.25 else 1.0;
    if (b) |bs| if (bs.has(.grievous)) {
        m *= 0.60;
    };
    return m;
}

pub fn shieldAmp(h: *const comp.Hero) f32 {
    return if (h.hasPassive(.spirit_visage)) 1.25 else 1.0;
}

pub fn extraAbilityHaste(h: *const comp.Hero, slot: u8) f32 {
    return if (slot < 3 and h.hasPassive(.spear_shojin)) 25.0 else 0.0;
}

pub fn blinkHaste(h: *const comp.Hero) f32 {
    return if (h.hasPassive(.ionian_boots)) 10.0 else 0.0;
}

pub fn flatMagicPen(h: ?*const comp.Hero) f32 {
    const hero = h orelse return 0;
    return if (hero.hasPassive(.sorc_shoes)) 12.0 else 0.0;
}

pub fn damageAmp(h: *const comp.Hero, is_ability: bool) f32 {
    var mult: f32 = 1.0;
    if (h.hasPassive(.riftmaker)) mult += 0.02 * @floor(@min(4.0, h.item.combat_ramp));
    if (h.hasPassive(.liandrys) or h.hasPassive(.haunting_guise)) mult += 0.02 * @floor(@min(3.0, h.item.combat_ramp));
    if (is_ability and h.hasPassive(.spear_shojin)) mult += 0.03 * @as(f32, @floatFromInt(h.item.shojin_stacks));
    return mult;
}

pub fn onCast(h: *comp.Hero, slot: u8) void {
    _ = slot;
    if ((h.hasPassive(.trinity_force) or h.hasPassive(.sheen)) and h.item.spellblade_cd <= 0) {
        h.item.spellblade_t = 10.0;
    }
}

fn healHero(g: *Game, e: Entity, h: *const comp.Hero, raw: f32) void {
    const hp = g.w.get(e, .health) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive or raw <= 0) return;
    const gained = raw * kits.healAmp(h) * healAmp(h, g.w.get(e, .buffs));
    hp.hp = @min(hp.max, hp.hp + gained);
    g.emit(.{ .heal = .{ .p = g.w.get(e, .pos).?.p, .amount = gained } });
}

/// Adjust basic attack damage before mitigation (Sundered Sky crit, Doran's Ring minion bonus).
pub fn onBasicBeforeMitigate(g: *Game, src: Entity, dst: Entity, sh: *comp.Hero, raw: *f32, flags: *comp.DamageFlags) void {
    const u = g.w.get(dst, .unit) orelse return;
    if (sh.hasPassive(.dorans_ring) and (u.kind == .melee or u.kind == .ranged or u.kind == .siege)) {
        raw.* += 5.0;
    }
    if (u.kind == .hero and sh.hasPassive(.sundered_sky) and sh.item.sunder_cd <= 0) {
        if (!flags.crit) {
            raw.* *= 1.75;
            flags.crit = true;
        }
        sh.item.sunder_cd = 6.0;
        const base = baseStats(sh);
        const shp = g.w.get(src, .health).?;
        const miss = @max(0, shp.max - shp.hp);
        healHero(g, src, sh, base.ad + miss * 0.06);
    }
}

/// Procs fired when a hero hits a target (non-proc damage).
pub fn onHit(g: *Game, src: Entity, dst: Entity, sh: *comp.Hero, u: *const comp.Unit, ss: data.Stats, dtype: data.DamageType, flags: comp.DamageFlags) void {
    if (flags.proc) return;
    const sb = g.w.get(src, .buffs);
    const db = g.w.get(dst, .buffs);
    const base = baseStats(sh);

    if (u.kind == .hero) {
        sh.item.combat_t = 5.0;
        if (sh.hasPassive(.dorans_ring)) sh.item.doran_ring_t = 5.0;
        if (sh.hasPassive(.eclipse) and sh.item.eclipse_cd <= 0) {
            sh.item.eclipse_hits = if (sh.item.eclipse_win > 0) sh.item.eclipse_hits + 1 else 1;
            sh.item.eclipse_win = 2.0;
            if (sh.item.eclipse_hits >= 2) {
                sh.item.eclipse_hits = 0;
                sh.item.eclipse_win = 0;
                sh.item.eclipse_cd = 6.0;
                const dhp = g.w.get(dst, .health).?;
                g.hit(.{ .src = src, .dst = dst, .amount = dhp.max * 0.06, .dtype = .physical, .flags = .{ .proc = true } });
                const bonus_ad = @max(0, ss.ad - base.ad);
                if (sb) |b| b.add(.{ .kind = .shield, .value = (160.0 + bonus_ad * 0.40) * shieldAmp(sh), .time = 2.0 });
            }
        }
        if (sh.hasPassive(.botrk) and sh.item.botrk_cd <= 0) {
            sh.item.botrk_hits = if (sh.item.botrk_win > 0) sh.item.botrk_hits + 1 else 1;
            sh.item.botrk_win = 3.0;
            if (sh.item.botrk_hits >= 3) {
                sh.item.botrk_hits = 0;
                sh.item.botrk_win = 0;
                sh.item.botrk_cd = 15.0;
                if (db) |b| b.add(.{ .kind = .slow, .value = 0.25, .time = 2.0 * (1.0 - tenacity(g.w.get(dst, .hero).?)) });
                if (sb) |b| b.add(.{ .kind = .ms, .value = 0.25, .time = 2.0 });
            }
        }
    }

    if (flags.basic) {
        // Spellblade (Trinity Force 200% base AD / Sheen 100% base AD)
        if (sh.item.spellblade_t > 0 and (sh.hasPassive(.trinity_force) or sh.hasPassive(.sheen))) {
            const mult: f32 = if (sh.hasPassive(.trinity_force)) 2.0 else 1.0;
            sh.item.spellblade_t = 0;
            sh.item.spellblade_cd = 1.5;
            g.hit(.{ .src = src, .dst = dst, .amount = base.ad * mult, .dtype = .physical, .flags = .{ .proc = true } });
        }
        // Phage / Trinity / Stridebreaker MS burst on hit
        if (sh.hasPassive(.phage) or sh.hasPassive(.trinity_force) or sh.hasPassive(.stridebreaker)) {
            if (sb) |b| b.add(.{ .kind = .ms, .value = 0.06, .time = 2.0 });
        }
        // Cleave AOE splash (Tiamat / Ravenous Hydra / Stridebreaker)
        if (sh.hasPassive(.cleave) or sh.hasPassive(.ravenous_hydra) or sh.hasPassive(.stridebreaker)) {
            const dp = g.w.get(dst, .pos).?.p;
            const team = g.w.get(src, .unit).?.team;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                if (r.e.eql(dst)) continue;
                const ru = r.get(.unit);
                if (ru.kind.structure() or !g.targetable(r.e, team)) continue;
                if (r.get(.pos).p.dist(dp) <= 350.0 + ru.radius) {
                    g.hit(.{ .src = src, .dst = r.e, .amount = ss.ad * 0.40, .dtype = .physical, .flags = .{ .proc = true } });
                }
            }
        }
        // BotRK 8% current HP on-hit
        if (sh.hasPassive(.botrk) and !u.kind.structure()) {
            const dhp = g.w.get(dst, .health).?;
            var bonus = dhp.hp * 0.08;
            if (u.kind.wild()) bonus = @min(bonus, 100.0);
            if (bonus >= 1.0) g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .physical, .flags = .{ .proc = true } });
        }
        // Heartsteel Colossal Consumption proc
        if (u.kind == .hero and sh.hasPassive(.heartsteel) and sh.item.heartsteel_charge >= 3.0 and sh.item.heartsteel_cd <= 0) {
            const bonus_hp = @max(0, ss.hp - base.hp);
            const bonus = 80.0 + bonus_hp * 0.06;
            sh.item.heartsteel_charge = 0;
            sh.item.heartsteel_cd = 30.0;
            sh.item.heartsteel_hp += bonus * 0.08;
            g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .physical, .flags = .{ .proc = true } });
            g.flash(g.w.get(dst, .pos).?.p, src, .level);
        }
        // Bastionbreaker Sabotage tower burn
        if (u.kind.structure() and sh.item.bastion_tower_t > 0) {
            sh.item.bastion_tower_t = 0;
            g.hit(.{ .src = src, .dst = dst, .amount = 150.0 + ss.lethality * 1.5, .dtype = .true_damage, .flags = .{ .proc = true } });
        }
    }

    if (flags.ability) {
        if (sh.hasPassive(.liandrys) and !u.kind.structure()) {
            if (db) |b| {
                const dhp = g.w.get(dst, .health).?;
                var dps = dhp.max * 0.02;
                if (u.kind.wild()) dps = @min(dps, 50.0);
                b.add(.{ .kind = .burn, .value = dps, .time = 3.0, .src = src });
            }
        }
        if (sh.hasPassive(.rylais) and !u.kind.structure()) {
            if (db) |b| {
                const ten = if (g.w.get(dst, .hero)) |dh| tenacity(dh) else 0;
                b.add(.{ .kind = .slow, .value = 0.30, .time = 1.0 * (1.0 - ten) });
            }
        }
        if (sh.hasPassive(.spear_shojin)) {
            sh.item.shojin_stacks = @min(4, sh.item.shojin_stacks + 1);
            sh.item.shojin_t = 6.0;
        }
        if (u.kind == .hero and dtype == .magic and sh.hasPassive(.bloodletters_curse)) {
            if (g.w.get(dst, .hero)) |dh| {
                dh.item.mr_shred = @min(4, dh.item.mr_shred + 1);
                dh.item.mr_shred_t = 6.0;
            }
        }
        if (u.kind == .hero and sh.hasPassive(.bastionbreaker) and sh.item.bastion_cd <= 0) {
            sh.item.bastion_cd = 8.0;
            g.hit(.{ .src = src, .dst = dst, .amount = 35.0 + ss.lethality * 1.5, .dtype = .true_damage, .flags = .{ .proc = true } });
        }
    }

    // Black Cleaver armor shred & rage on any physical damage to enemy hero
    if (u.kind == .hero and dtype == .physical and sh.hasPassive(.black_cleaver)) {
        if (g.w.get(dst, .hero)) |dh| {
            dh.item.armor_shred = @min(6, dh.item.armor_shred + 1);
            dh.item.armor_shred_t = 6.0;
        }
        if (sb) |b| b.add(.{ .kind = .ms, .value = 0.06, .time = 2.0 });
    }
}

/// Defensive reactions when a hero takes post-mitigation, post-shield damage.
pub fn onIncomingDamage(g: *Game, dst: Entity, src: Entity, h: *comp.Hero, hp: *comp.Health, amt: *f32, dtype: data.DamageType, flags: comp.DamageFlags) void {
    const su = g.w.get(src, .unit);
    const dst_st = g.w.get(dst, .stats).?;
    const base = baseStats(h);

    if (su) |s| if (s.kind == .hero) {
        h.item.combat_t = 5.0;
        if (h.hasPassive(.dorans_shield)) {
            const miss_frac = std.math.clamp((hp.max - hp.hp) / @max(hp.max * 0.75, 1), 0, 1);
            const total = 15.0 + 30.0 * miss_frac;
            if (g.w.get(dst, .buffs)) |b| b.add(.{ .kind = .regen, .value = total / 8.0, .time = 8.0 });
        }
    };

    // Plated Steelcaps: 10% basic attack damage reduction
    if (flags.basic and h.hasPassive(.steelcaps)) amt.* *= 0.90;

    // Death's Dance Ignore Pain: stagger 30% of incoming non-proc non-true damage over 3s
    if (!flags.proc and dtype != .true_damage and h.hasPassive(.deaths_dance) and amt.* > 0) {
        const stored = amt.* * 0.30;
        amt.* -= stored;
        h.item.dd_pool += stored;
    }

    // Sterak's Gage Lifeline: <30% HP -> 60% bonus HP shield (90s CD)
    if (h.hasPassive(.steraks_gage) and h.lifeline_cd <= 0 and hp.hp - amt.* < hp.max * 0.30) {
        h.lifeline_cd = 90.0;
        const bonus_hp = @max(0, hp.max - base.hp);
        const sv = (120.0 + bonus_hp * 0.60) * shieldAmp(h);
        const absorbed = @min(sv, amt.*);
        amt.* -= absorbed;
        if (sv > absorbed) {
            if (g.w.get(dst, .buffs)) |b| b.add(.{ .kind = .shield, .value = sv - absorbed, .time = 4.5 });
        }
        g.flash(g.w.get(dst, .pos).?.p, dst, .lifeline);
    }

    // Thornmail / Bramble Vest reflect + Grievous Wounds
    if (flags.basic and su != null and su.?.kind != .tower) {
        if (h.hasPassive(.thornmail)) {
            const bonus_armor = @max(0, dst_st.armor - base.armor);
            g.hit(.{ .src = dst, .dst = src, .amount = 20.0 + 0.15 * bonus_armor, .dtype = .magic, .flags = .{ .proc = true } });
            if (g.w.get(src, .buffs)) |b| b.add(.{ .kind = .grievous, .value = 0.40, .time = 3.0 });
        } else if (h.hasPassive(.bramble)) {
            g.hit(.{ .src = dst, .dst = src, .amount = 10.0, .dtype = .magic, .flags = .{ .proc = true } });
            if (g.w.get(src, .buffs)) |b| b.add(.{ .kind = .grievous, .value = 0.40, .time = 3.0 });
        }
    }
}

/// Bloodthirster overheal shield from basic-attack lifesteal overflow.
pub fn onLifestealOverflow(g: *Game, e: Entity, h: *const comp.Hero, overflow: f32) void {
    if (overflow <= 0 or !h.hasPassive(.bloodthirster)) return;
    const cap = (165.0 + 15.0 * @as(f32, @floatFromInt(h.level))) * shieldAmp(h);
    const b = g.w.get(e, .buffs) orelse return;
    var cur: f32 = 0;
    for (b.list) |x| if (x.kind == .shield) {
        cur += x.value;
    };
    const add = @min(overflow, @max(0, cap - cur));
    if (add > 1.0) b.add(.{ .kind = .shield, .value = add, .time = 6.0 });
}

/// Called when a hero scores a kill or assist on an enemy hero.
pub fn onHeroTakedown(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.hasPassive(.deaths_dance)) {
        h.item.dd_pool = 0;
        const st = g.w.get(e, .stats).?;
        const bonus_ad = @max(0, st.ad - baseStats(h).ad);
        if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .regen, .value = (bonus_ad * 0.75) / 2.0, .time = 2.0 });
    }
    if (h.hasPassive(.bastionbreaker)) {
        h.item.bastion_tower_t = 20.0;
    }
}

pub fn onDeath(h: *comp.Hero) void {
    h.item.dd_pool = 0;
    h.item.combat_t = 0;
    h.item.combat_ramp = 0;
    h.item.heartsteel_charge = 0;
    h.item.armor_shred = 0;
    h.item.mr_shred = 0;
    h.item.shojin_stacks = 0;
}

/// Active item trigger (slots 0..5).
pub fn useActive(g: *Game, e: Entity, slot: u8) void {
    const h = g.w.get(e, .hero) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive or slot >= 6) return;
    const b = g.w.get(e, .buffs).?;
    if (b.has(.stasis)) return;
    const id = h.items[slot];
    const it = data.item(id);
    const pos = g.w.get(e, .pos).?.p;
    const st = g.w.get(e, .stats).?.*;

    switch (it.active) {
        .none => return,
        .potion => {
            if (b.has(.regen)) return;
            b.add(.{ .kind = .regen, .value = 130.0 / 8.0, .time = 8.0 });
            h.items[slot] = .none;
        },
        .tiamat, .ravenous => {
            if (h.item.tiamat_cd > 0) return;
            h.item.tiamat_cd = it.active_cd;
            h.item.tiamat_max = it.active_cd;
            const rad: f32 = if (it.active == .ravenous) 420.0 else 400.0;
            const mult: f32 = if (it.active == .ravenous) 0.80 else 0.75;
            var total_dmg: f32 = 0;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const ru = r.get(.unit);
                if (ru.kind.structure() or !g.targetable(r.e, u.team)) continue;
                if (r.get(.pos).p.dist(pos) <= rad + ru.radius) {
                    const dmg = st.ad * mult;
                    g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true } });
                    total_dmg += dmg;
                }
            }
            if (it.active == .ravenous and total_dmg > 0 and st.lifesteal > 0) {
                healHero(g, e, h, total_dmg * st.lifesteal * 1.5);
            }
            g.flash(pos, e, .blink);
        },
        .stridebreaker => {
            if (h.item.tiamat_cd > 0) return;
            h.item.tiamat_cd = it.active_cd;
            h.item.tiamat_max = it.active_cd;
            var hit_heroes: f32 = 0;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const ru = r.get(.unit);
                if (ru.kind.structure() or !g.targetable(r.e, u.team)) continue;
                if (r.get(.pos).p.dist(pos) <= 450.0 + ru.radius) {
                    g.hit(.{ .src = e, .dst = r.e, .amount = st.ad * 0.80, .dtype = .physical, .flags = .{ .ability = true } });
                    if (g.w.get(r.e, .buffs)) |db| {
                        const ten = if (g.w.get(r.e, .hero)) |dh| tenacity(dh) else 0;
                        db.add(.{ .kind = .slow, .value = 0.35, .time = 3.0 * (1.0 - ten) });
                    }
                    if (ru.kind == .hero) hit_heroes += 1;
                }
            }
            if (hit_heroes > 0) {
                b.add(.{ .kind = .ms, .value = @min(0.85, 0.35 * hit_heroes), .time = 3.0, .dur = 3.0 });
            }
            g.flash(pos, e, .blink);
        },
        .stasis => {
            if (h.item.stasis_cd > 0) return;
            h.item.stasis_cd = it.active_cd;
            if (h.cast.slot < 4) {
                h.cast = .{};
                h.cast_lock = 0;
                g.emit(.{ .cancel = .{ .src = e } });
            }
            if (g.w.get(e, .mover)) |m| {
                movement.stop(m);
                m.dash_t = 0;
            }
            h.recall = 0;
            b.add(.{ .kind = .stasis, .time = 2.5 });
            g.flash(pos, e, .lifeline);
        },
    }
}

/// Cooldown info for HUD display on inventory slot `slot`.
pub fn slotCooldown(h: *const comp.Hero, slot: usize) Cooldown {
    if (slot >= 6) return .{};
    const id = h.items[slot];
    const it = data.item(id);
    return switch (it.active) {
        .tiamat, .ravenous, .stridebreaker => .{ .cd = h.item.tiamat_cd, .max = @max(h.item.tiamat_max, 1) },
        .stasis => .{ .cd = h.item.stasis_cd, .max = 120.0 },
        else => switch (it.passive) {
            .steraks_gage => .{ .cd = h.lifeline_cd, .max = 90.0 },
            .sundered_sky => .{ .cd = h.item.sunder_cd, .max = 6.0 },
            .eclipse => .{ .cd = h.item.eclipse_cd, .max = 6.0 },
            .heartsteel => .{ .cd = h.item.heartsteel_cd, .max = 30.0 },
            .trinity_force, .sheen => .{ .cd = h.item.spellblade_cd, .max = 1.5 },
            .bastionbreaker => .{ .cd = h.item.bastion_cd, .max = 8.0 },
            .botrk => .{ .cd = h.item.botrk_cd, .max = 15.0 },
            else => .{},
        },
    };
}

/// Per-tick item passive simulation (bleeds, auras, proximity charges, timers).
pub fn tick(g: *Game) void {
    var q = g.w.query(&.{ .hero, .unit, .health, .stats, .pos, .buffs });
    while (q.next()) |r| {
        const h = r.get(.hero);
        const u = r.get(.unit);
        const hp = r.get(.health);
        const st = r.get(.stats);
        const pos = r.get(.pos).p;
        const k = &h.item;

        k.tiamat_cd = @max(0, k.tiamat_cd - dt);
        k.stasis_cd = @max(0, k.stasis_cd - dt);
        k.spellblade_cd = @max(0, k.spellblade_cd - dt);
        k.spellblade_t = @max(0, k.spellblade_t - dt);
        k.sunder_cd = @max(0, k.sunder_cd - dt);
        k.eclipse_cd = @max(0, k.eclipse_cd - dt);
        k.eclipse_win = @max(0, k.eclipse_win - dt);
        if (k.eclipse_win <= 0) k.eclipse_hits = 0;
        k.botrk_cd = @max(0, k.botrk_cd - dt);
        k.botrk_win = @max(0, k.botrk_win - dt);
        if (k.botrk_win <= 0) k.botrk_hits = 0;
        k.bastion_cd = @max(0, k.bastion_cd - dt);
        k.bastion_tower_t = @max(0, k.bastion_tower_t - dt);
        k.heartsteel_cd = @max(0, k.heartsteel_cd - dt);
        k.shojin_t = @max(0, k.shojin_t - dt);
        if (k.shojin_t <= 0) k.shojin_stacks = 0;
        k.armor_shred_t = @max(0, k.armor_shred_t - dt);
        if (k.armor_shred_t <= 0) k.armor_shred = 0;
        k.mr_shred_t = @max(0, k.mr_shred_t - dt);
        if (k.mr_shred_t <= 0) k.mr_shred = 0;
        k.doran_ring_t = @max(0, k.doran_ring_t - dt);

        if (!u.alive) continue;
        k.missing_hp = if (hp.max > 0) std.math.clamp((hp.max - hp.hp) / hp.max, 0, 1) else 0;

        // Champion combat ramp (Jak'Sho / Riftmaker / Liandry / Haunting Guise)
        if (k.combat_t > 0) {
            k.combat_t = @max(0, k.combat_t - dt);
            k.combat_ramp = @min(5.0, k.combat_ramp + dt);
        } else {
            k.combat_ramp = @max(0, k.combat_ramp - dt * 2.0);
        }

        // Doran's Ring bonus regen after champion hit (mana or 45% HP for manaless heroes)
        if (k.doran_ring_t > 0 and h.hasPassive(.dorans_ring)) {
            if (st.mp > 0) {
                h.mp = @min(st.mp, h.mp + 1.0 * dt);
            } else {
                hp.hp = @min(hp.max, hp.hp + 0.9 * dt);
            }
        }

        // Death's Dance Ignore Pain bleed (3s staggered true damage)
        if (k.dd_pool > 0.5) {
            const bleed = @min(k.dd_pool, @max(k.dd_pool / 3.0, 12.0) * dt);
            k.dd_pool -= bleed;
            g.hit(.{ .src = r.e, .dst = r.e, .amount = bleed, .dtype = .true_damage, .flags = .{ .proc = true } });
        } else k.dd_pool = 0;

        // Heartsteel proximity charge (3s within 700 units of an enemy hero)
        if (h.hasPassive(.heartsteel) and k.heartsteel_cd <= 0) {
            var near = false;
            for (g.heroes[1 - u.team]) |foe| {
                if (g.aliveUnit(foe) == null) continue;
                if (g.w.get(foe, .pos).?.p.dist(pos) <= 700.0) {
                    near = true;
                    break;
                }
            }
            k.heartsteel_charge = if (near) @min(3.0, k.heartsteel_charge + dt) else @max(0, k.heartsteel_charge - dt * 1.5);
        } else k.heartsteel_charge = 0;

        const base = baseStats(h);
        const bonus_hp = @max(0, hp.max - base.hp);

        // Sunfire Aegis / Bami's Cinder Immolate aura (0.5s ticks in combat)
        const has_sun = h.hasPassive(.sunfire_aegis);
        const has_bami = has_sun or h.hasPassive(.bami);
        if (has_bami and (k.combat_t > 0 or g.time - hp.last_hit < 3.0)) {
            k.sunfire_t += dt;
            if (k.sunfire_t >= 0.5) {
                k.sunfire_t -= 0.5;
                const dps = if (has_sun) 20.0 + bonus_hp * 0.015 else 15.0;
                var eq = g.w.query(&.{ .unit, .pos, .health });
                while (eq.next()) |er| {
                    const eu = er.get(.unit);
                    if (eu.kind.structure() or !g.targetable(er.e, u.team)) continue;
                    if (er.get(.pos).p.dist(pos) <= 325.0 + eu.radius) {
                        const mult: f32 = if (eu.kind == .hero) 1.0 else 1.5;
                        g.hit(.{ .src = r.e, .dst = er.e, .amount = dps * 0.5 * mult, .dtype = .magic, .flags = .{ .proc = true } });
                    }
                }
            }
        } else k.sunfire_t = 0;

        // Unending Despair Anguish pulse (every 4s in champion combat)
        if (h.hasPassive(.unending_despair) and k.combat_t > 0) {
            k.despair_t += dt;
            if (k.despair_t >= 4.0) {
                k.despair_t -= 4.0;
                const dmg = @max(25.0, bonus_hp * 0.03);
                var drained: f32 = 0;
                for (g.heroes[1 - u.team]) |foe| {
                    if (!g.targetable(foe, u.team)) continue;
                    if (g.w.get(foe, .pos).?.p.dist(pos) <= 600.0) {
                        g.hit(.{ .src = r.e, .dst = foe, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true } });
                        drained += dmg * 0.7; // post-mitigation approximation for drain heal
                    }
                }
                if (drained > 0) healHero(g, r.e, h, drained * 2.5);
            }
        } else k.despair_t = 0;
    }
}

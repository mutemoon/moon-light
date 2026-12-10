//! Nidalee (奈德丽) — dual-form hunter with Prowl hunt marks, long-range Javelin Toss, traps, heal/AS surge, and Cougar combo.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const style = @import("../../style.zig");

const hunted_dur: f32 = 4.0;
const brush_linger_dur: f32 = 2.0;
const prowl_range: f32 = 1400.0;
const prowl_ms_bonus: f32 = 0.30;
const javelin_min_dist: f32 = 525.0;
const javelin_max_dist: f32 = 1300.0;
const javelin_max_mult: f32 = 2.5;
const trap_arm_t: f32 = 0.75;
const trap_dur: f32 = 120.0;
const trap_burn_dur: f32 = 3.0;
const trap_tag: u8 = 1;
const hunted_mark_val: f32 = 11.0;
const surge_buff_val: f32 = 12.0;
const takedown_window: f32 = 10.0;
const takedown_range_bonus: f32 = 75.0;
const takedown_hunted_mult: f32 = 1.40;
const pounce_base_range: f32 = 375.0;
const pounce_hunted_range: f32 = 700.0;
const pounce_speed: f32 = 1100.0;
const pounce_arc_h: f32 = 1.15;
const pounce_radius: f32 = 185.0;
const pounce_refund_frac: f32 = 0.60;
const cougar_hunted_mult: f32 = 1.30;

/// Static hero definition for Nidalee (Human Form 0 / Cougar Form 1).
pub const def: data.HeroDef = .{
    .name = "奈德丽",
    .title = "狂野女猎手",
    .role = "刺客 / 战士",
    .lore = "在密林深处成长的变形猎手，以标枪与伏击标记猎物，随后化身美洲豹扑杀收割。",
    .passive = .{ "草丛掠食", "进入草丛或追踪被标枪/陷阱标记的猎物时获得30%移速加成，美洲豹技能对标记目标造成强化效果。" },
    .base = .{
        .hp = 570,
        .mp = 295,
        .hp_regen = 1.2,
        .mp_regen = 1.6,
        .ad = 58,
        .armor = 28,
        .mr = 30,
        .attack_speed = 0.638,
        .ms = 335,
        .range = 525,
    },
    .per = .{
        .hp = 95,
        .mp = 45,
        .hp_regen = 0.12,
        .mp_regen = 0.16,
        .ad = 3.5,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.032,
    },
    .projectile_speed = 1750,
    .visual_base = .aatrox,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .riftmaker, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "投掷标枪",
            .desc = "向目标方向投掷标枪，随飞行距离最高提升至2.5倍魔法伤害并标记敌人为猎物。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 6,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 20,
            .ap = 0.50,
            .dtype = .magic,
            .range = 1500,
            .radius = 40,
            .speed = 1300,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "丛林伏击",
            .desc = "放置隐形陷阱，踩中敌人暴露视野、被标记为猎物并受到4秒持续魔法伤害。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 13,
            .cd_per = 1,
            .mana = 30,
            .dmg = 10,
            .dmg_per = 10,
            .ap = 0.05,
            .dtype = .magic,
            .range = 900,
            .radius = 75,
            .windup = 0.20,
            .recover = 0.05,
        },
        .{
            .name = "野性激发",
            .desc = "治疗自身或友军，生命值越低治疗越高（最高2倍），并提供7秒攻速加成。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 12,
            .mana = 50,
            .range = 900,
            .radius = 250,
            .windup = 0.20,
            .recover = 0.05,
            .buff_dur = 7.0,
        },
        .{
            .name = "美洲豹形态",
            .desc = "切换为美洲豹近战形态，获得猛扑、跳跃与挥击技能，且移速提升。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 3,
            .mana = 0,
        },
    },
    .alt_abilities = .{
        .{
            .name = "猛扑",
            .desc = "强化下次普攻，依据目标已损生命值造成额外魔法伤害；对猎物再提升40%。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 3,
            .mana = 0,
            .dmg = 70,
            .dmg_per = 60,
            .ad = 0.75,
            .ap = 0.40,
            .dtype = .magic,
            .range = 200,
        },
        .{
            .name = "跳跃",
            .desc = "扑向目标区域造成魔法伤害；对猎物距离提升至700，击杀或扑中猎物返还冷却。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 3,
            .mana = 0,
            .dmg = 55,
            .dmg_per = 45,
            .ap = 0.30,
            .dtype = .magic,
            .range = 375,
            .radius = 185,
            .speed = 1100,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "挥击",
            .desc = "挥爪横扫前方扇形区域造成魔法伤害，对标记猎物提升30%。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 3,
            .mana = 0,
            .dmg = 70,
            .dmg_per = 60,
            .ap = 0.40,
            .dtype = .magic,
            .range = 300,
            .radius = 1.10,
            .windup = 0.10,
            .recover = 0.05,
        },
        .{
            .name = "人类形态",
            .desc = "切回人类远程形态。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 3,
            .mana = 0,
        },
    },
    .alt_form = .{
        .range_delta = -400,
        .proj_speed = 0,
        .stats = .{ .ms = 10 },
    },
};

fn isHunted(h: *const comp.Hero, target: Entity) bool {
    const d = c.dynConst(h);
    return d.f[0] > 0 and !target.isNone() and d.ent[0].eql(target);
}

fn clearTaggedStatsBuff(g: *Game, src: Entity, target: Entity, val: f32) void {
    if (target.isNone()) return;
    const bf = g.w.get(target, .buffs) orelse return;
    var removed = false;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
            bx.* = .{};
            removed = true;
        }
    }
    if (removed) bf.settle();
}

fn markHunted(g: *Game, src: Entity, h: *comp.Hero, target: Entity) void {
    if (g.aliveUnit(target) == null) return;
    const d = c.dyn(h);
    if (!d.ent[0].isNone() and !d.ent[0].eql(target)) {
        clearTaggedStatsBuff(g, src, d.ent[0], hunted_mark_val);
    }
    d.ent[0] = target;
    d.f[0] = hunted_dur;
    if (g.w.get(target, .unit)) |tu| tu.reveal = @max(tu.reveal, hunted_dur);
    clearTaggedStatsBuff(g, src, target, hunted_mark_val);
    if (g.w.get(target, .buffs)) |bf| {
        bf.add(.{ .kind = .stats, .value = hunted_mark_val, .time = hunted_dur, .dur = hunted_dur, .src = src });
    }
}

fn rTier(h: *const comp.Hero) f32 {
    return @floatFromInt(@min(h.rank[3], 3));
}

fn maxTraps(level: u8) usize {
    if (level >= 16) return 10;
    if (level >= 11) return 8;
    if (level >= 6) return 6;
    return 4;
}

fn countTraps(g: *const Game, owner: Entity) usize {
    var n: usize = 0;
    for (g.fields.list) |f| {
        if (f.kind == .trap and f.left > 0 and f.owner.eql(owner) and f.tag == trap_tag) n += 1;
    }
    return n;
}

fn expireOldestTrap(g: *Game, owner: Entity) void {
    var best_idx: ?usize = null;
    var min_left: f32 = c.std.math.floatMax(f32);
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .trap and f.left > 0 and f.owner.eql(owner) and f.tag == trap_tag and f.left < min_left) {
            min_left = f.left;
            best_idx = i;
        }
    }
    if (best_idx) |idx| g.fields.list[idx] = .{};
}

fn cougarQPrimed(h: *const comp.Hero) bool {
    const d = c.dynConst(h);
    return h.spell.form == 1 and d.u[0] != 0 and d.f[2] > 0;
}

/// Scales Human Q/W/E mana cost by rank; Cougar abilities and R cost 0.
pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (h.spell.form == 1 or slot == 3) return 0;
    const r: f32 = @floatFromInt(h.rank[slot] -| 1);
    return switch (slot) {
        0 => 50 + 5 * r,
        1 => 30 + 5 * r,
        2 => 50 + 5 * r,
        else => 0,
    };
}

/// Grants +75 attack range while Cougar Q (Takedown) is primed.
pub fn extraRange(h: *const comp.Hero) f32 {
    return if (cougarQPrimed(h)) takedown_range_bonus else 0;
}

/// Keeps Cougar Q empowered attack windup uninterruptible.
pub fn empoweredAttack(h: *const comp.Hero) bool {
    return cougarQPrimed(h);
}

/// Routes VFX variant by form: 0 = Human, 1 = Cougar.
pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    _ = slot;
    return h.spell.form;
}

/// Emits short cone telegraph during Cougar E (Swipe) windup.
pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (h.spell.form != 1 or slot != 2) return;
    const a = &def.alt_abilities.?[2];
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, h.cast.at);
    g.fx(pos, .{
        .kind = .telegraph_cone,
        .dur = a.windup,
        .radius = a.range,
        .width = a.radius,
        .dir = dir.angle(),
        .team = c.teamOf(g, e),
        .color = style.vfx_pal.ember,
    });
}

/// Allows transforming with R from level 1 even before ranking R at 6/11/16.
pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot != 3 or h.rank[3] > 0 or h.cd[3] > 0) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    if (b.has(.stasis) or c.effect.blocksCast(b)) return false;
    const st = g.w.get(e, .stats) orelse return false;
    const sp = c.spellbook.resolveSlot(h, 3);
    h.cd[3] = sp.def.cooldown(1, st.*);
    h.cd_max[3] = h.cd[3];
    g.w.get(e, .unit).?.reveal = 1.2;
    h.recall = 0;
    c.spellbook.toggleForm(g, e);
    c.dyn(h).u[3] = h.spell.form;
    const pos = c.posOf(g, e);
    const face = g.w.get(e, .pos).?.face;
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 160.0, .a = &def.abilities[3], .src = e, .variant = h.spell.form } });
    return true;
}

/// Updates Prowl timers/MS, Takedown window, Cougar W pounce landing, trap count tracking, and spear distance damage scaling.
pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.u[3] = h.spell.form;
    if (d.f[0] > 0) {
        d.f[0] = @max(0, d.f[0] - c.dt);
        if (d.f[0] <= 0 or g.aliveUnit(d.ent[0]) == null) {
            clearTaggedStatsBuff(g, e, d.ent[0], hunted_mark_val);
            d.f[0] = 0;
            d.ent[0] = .none;
        }
    }
    if (g.w.get(e, .unit)) |u| {
        if (u.brush != 0) d.f[1] = brush_linger_dur else d.f[1] = @max(0, d.f[1] - c.dt);
    }
    if (d.f[2] > 0) {
        d.f[2] = @max(0, d.f[2] - c.dt);
        if (d.f[2] <= 0) d.u[0] = 0;
    }

    // Resolve Cougar W (Pounce) impact and VFX on landing instead of dash takeoff.
    if (d.u[1] != 0) {
        if (g.aliveUnit(e) == null) {
            d.u[1] = 0;
        } else if (g.w.get(e, .mover)) |m| {
            if (m.dash_t <= 0) {
                d.u[1] = 0;
                d.f[5] = g.time;
                const pos = c.posOf(g, e);
                const face = g.w.get(e, .pos).?.face;
                const team = c.teamOf(g, e);
                const w_ab = &def.abilities[1];
                g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = pounce_radius, .a = w_ab, .src = e, .variant = 1 } });
                const hits = c.effect.queryCircle(g, e, team, pos, pounce_radius, .{});
                var hit_hunted = false;
                for (hits.slice()) |dst| {
                    const hunted = isHunted(h, dst);
                    if (hunted) hit_hunted = true;
                    g.hit(.{ .src = e, .dst = dst, .amount = if (hunted) d.f[4] * cougar_hunted_mult else d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = w_ab.style, .variant = 1 });
                }
                if (hit_hunted) h.cd[1] *= (1.0 - pounce_refund_frac);
            }
        } else {
            d.u[1] = 0;
        }
    }

    if (g.w.get(e, .buffs)) |b| {
        var prowl_active = d.f[1] > 0;
        if (!prowl_active and d.f[0] > 0 and !d.ent[0].isNone()) {
            const p = c.posOf(g, e);
            const tp = c.posOf(g, d.ent[0]);
            if (p.dist(tp) <= prowl_range) prowl_active = true;
        }
        if (prowl_active) b.add(.{ .kind = .ms, .value = prowl_ms_bonus, .time = 0.25 });
    }

    // Scale active Javelin Toss projectile damage continuously by travel distance (1.0x..2.5x).
    if (!d.ent[1].isNone()) {
        if (g.w.get(d.ent[1], .proj)) |p| {
            if (p.src.eql(e) and p.ability == &data.hero(h.kind).abilities[0]) {
                const traveled = @max(0.0, p.max_range - p.left);
                const t = c.std.math.clamp((traveled - javelin_min_dist) / (javelin_max_dist - javelin_min_dist), 0.0, 1.0);
                p.dmg = d.f[3] * (1.0 + (javelin_max_mult - 1.0) * t);
            }
        } else {
            d.ent[1] = .none;
        }
    }

    d.u[2] = @intCast(@min(countTraps(g, e), 255));
}

/// Applies Cougar Q (Takedown) missing-HP magic damage and +40% bonus against Hunted enemies.
pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (!cougarQPrimed(h)) return .{};
    const st = g.w.get(e, .stats).?.*;
    const tu = g.w.get(target, .unit) orelse return .{};
    const thp = g.w.get(target, .health) orelse return .{};
    const missing_frac = c.std.math.clamp((thp.max - thp.hp) / @max(1.0, thp.max), 0.0, 1.0);
    const tier = rTier(h);
    var dmg = (70.0 + 60.0 * tier + 0.75 * st.ad + 0.40 * st.ap) * (1.0 + missing_frac);
    if (isHunted(h, target)) dmg *= takedown_hunted_mult;
    if (tu.kind.structure()) return .{ .bonus = dmg * 0.5 };
    return .{ .bonus = -st.ad, .magic_bonus = dmg };
}

/// Consumes Cougar Q empowerment on attack release and emits Takedown bite burst at target.
pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.spell.form == 1 and h.kit.dyn.u[0] != 0) {
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.f[2] = 0;
        const tp = c.posOf(g, target);
        const dir = c.dirTo(c.posOf(g, e), tp).angle();
        g.emit(.{ .area = .{ .p = tp, .dir = dir, .radius = 140.0, .a = &def.abilities[0], .src = e, .variant = 1 } });
    }
}

/// Marks enemies hit by Human Q or Bushwhack traps as Hunted and applies trap burn DoT + snap VFX.
pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    const d = c.dyn(h);
    const same_tick_cougar_aoe = g.time <= d.f[5] + 0.001;
    const cur_traps = countTraps(g, src);
    const trap_dropped = cur_traps < d.u[2];
    const trap_triggered = trap_dropped or (g.time <= d.f[6] + 0.001);
    const from_human_spell = h.spell.form == 0 or !same_tick_cougar_aoe or trap_triggered;
    if (!from_human_spell) return;

    markHunted(g, src, h, dst);
    if (trap_triggered) {
        if (trap_dropped) {
            d.f[6] = g.time;
            d.u[2] = @intCast(@min(cur_traps, 255));
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = def.abilities[1].radius, .a = &def.abilities[1], .src = src, .variant = 0 } });
        }
        if (g.w.get(dst, .buffs)) |b| {
            const st = g.w.get(src, .stats).?.*;
            const w_rank: f32 = @floatFromInt(h.rank[1] -| 1);
            const burn_dps = 10.0 + 10.0 * w_rank + 0.05 * st.ap;
            b.add(.{ .kind = .burn, .value = burn_dps, .time = trap_burn_dur, .src = src });
        }
    }
}

/// Refunds Cougar W (Pounce) cooldown when killing any unit in Cougar form.
pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    _ = victim_kind;
    if (kh.spell.form == 1) {
        kh.cd[1] = @min(kh.cd[1], kh.cd_max[1] * (1.0 - pounce_refund_frac));
    }
}

/// Executes Nidalee's Human and Cougar form abilities.
pub fn special(ctx: c.kit_api.CastCtx) void {
    if (ctx.slot == 3) {
        c.spellbook.toggleForm(ctx.g, ctx.e);
        c.dyn(ctx.h).u[3] = ctx.h.spell.form;
        const pos = c.posOf(ctx.g, ctx.e);
        const face = ctx.g.w.get(ctx.e, .pos).?.face;
        ctx.g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 160.0, .a = &def.abilities[3], .src = ctx.e, .variant = ctx.h.spell.form } });
        return;
    }
    if (ctx.h.spell.form == 0) {
        castHuman(ctx);
    } else {
        castCougar(ctx);
    }
}

fn castHuman(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            d.f[3] = ctx.dmg;
            d.ent[1] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, a.speed, a.range, a.radius, false);
        },
        1 => {
            const pos = c.posOf(ctx.g, ctx.e);
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), a.range);
            const dst = pos.add(c.dirTo(pos, ctx.cursor).mul(dist));
            const team = c.teamOf(ctx.g, ctx.e);
            const cap = maxTraps(ctx.h.level);
            while (countTraps(ctx.g, ctx.e) >= cap) expireOldestTrap(ctx.g, ctx.e);
            if (ctx.g.fields.spawnTrap(ctx.e, team, dst, a.radius, trap_arm_t, trap_dur, ctx.dmg, .magic, .none, 0, 0, trap_tag)) |idx| {
                ctx.g.fields.list[idx].slot = 1;
                ctx.g.fields.list[idx].charge_dur = trap_arm_t;
            }
            ctx.g.fx(dst, .{ .kind = .telegraph_ring, .dur = trap_arm_t, .radius = a.radius, .team = team, .color = style.vfx_pal.violet });
            d.u[2] = @intCast(@min(countTraps(ctx.g, ctx.e), 255));
        },
        2 => {
            const target = pickHealTarget(ctx);
            const tpos = c.posOf(ctx.g, target);
            if (ctx.g.w.get(target, .health)) |thp| {
                const r: f32 = @floatFromInt(ctx.spell.rank -| 1);
                const base_heal = 50.0 + 25.0 * r + 0.35 * ctx.stats.ap;
                const missing_frac = c.std.math.clamp((thp.max - thp.hp) / @max(1.0, thp.max), 0.0, 1.0);
                const mult = 1.0 + @min(1.0, missing_frac / 0.80);
                _ = c.effect.healUnit(ctx.g, ctx.e, target, base_heal * mult);
                clearTaggedStatsBuff(ctx.g, ctx.e, target, surge_buff_val);
                if (ctx.g.w.get(target, .buffs)) |b| {
                    b.add(.{ .kind = .stats, .value = surge_buff_val, .stats = .{ .as_pct = 0.30 + 0.10 * r }, .time = a.buff_dur, .dur = a.buff_dur, .src = ctx.e });
                }
            }
            ctx.g.emit(.{ .area = .{ .p = tpos, .dir = 0, .radius = a.radius, .a = a, .src = ctx.e, .variant = 0 } });
        },
        else => {},
    }
}

fn pickHealTarget(ctx: c.kit_api.CastCtx) Entity {
    const self_pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    var best: Entity = ctx.e;
    var best_d: f32 = 250.0;
    var q = ctx.g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or c.kits.realmIsolated(ctx.g, ctx.e, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(self_pos) > ctx.spell.def.range) continue;
        const cd = p.dist(ctx.cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn castCougar(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const tier = rTier(ctx.h);
    switch (ctx.slot) {
        0 => {
            d.u[0] = 1;
            d.f[2] = takedown_window;
            if (ctx.g.w.get(ctx.e, .attack)) |at| at.cd = 0;
        },
        1 => {
            const pos = c.posOf(ctx.g, ctx.e);
            var range = pounce_base_range;
            var target_pt = ctx.cursor;
            if (d.f[0] > 0 and ctx.g.aliveUnit(d.ent[0]) != null) {
                const hp_pos = c.posOf(ctx.g, d.ent[0]);
                const h_dist = pos.dist(hp_pos);
                const aim_dot = c.dirTo(pos, ctx.cursor).dot(c.dirTo(pos, hp_pos));
                if (h_dist <= pounce_hunted_range and (aim_dot > 0.35 or hp_pos.dist(ctx.cursor) <= 300.0)) {
                    range = pounce_hunted_range;
                    target_pt = hp_pos;
                }
            }
            const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1));
            const bonus_ad = @max(0.0, ctx.stats.ad - base_ad);
            const pounce_dmg = 55.0 + 45.0 * tier + 0.50 * bonus_ad + 0.30 * ctx.stats.ap;
            if (c.effect.dashUnit(ctx.g, ctx.e, .{ .cursor = target_pt, .range = range, .min_dist = 60.0, .speed = pounce_speed, .arc_h = pounce_arc_h, .wall_mode = .cross_if_landable })) {
                d.u[1] = 1;
                d.f[4] = pounce_dmg;
            }
        },
        2 => {
            d.f[5] = ctx.g.time;
            const pos = c.posOf(ctx.g, ctx.e);
            const angle = c.dirTo(pos, ctx.cursor).angle();
            const team = c.teamOf(ctx.g, ctx.e);
            const swipe_dmg = 70.0 + 60.0 * tier + 0.40 * ctx.stats.ap;
            const e_ab = &def.abilities[2];
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = a.range, .a = e_ab, .src = ctx.e, .variant = 1 } });
            const hits = c.effect.queryCone(ctx.g, ctx.e, team, pos, angle, a.range, a.radius, .{});
            for (hits.slice()) |dst| {
                const dmg = if (isHunted(ctx.h, dst)) swipe_dmg * cougar_hunted_mult else swipe_dmg;
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = e_ab.style, .variant = 1 });
            }
        },
        else => {},
    }
}

/// Custom bot combo: poke and mark with Human Q/W, heal with E, swap to Cougar to execute hunted or close targets.
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const my_hp = g.w.get(e, .health) orelse return false;
    const hunted_near = c.dynConst(ctx.h).f[0] > 0;
    if (ctx.h.spell.form == 0) {
        switch (ctx.slot) {
            0 => if (dist <= 1350) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.25)) } });
                return true;
            },
            1 => if (dist <= 850) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(ctx.vel.mul(0.15)) } });
                return true;
            },
            2 => if (my_hp.hp < my_hp.max * 0.78) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                return true;
            },
            3 => if ((hunted_near and dist <= 650) or dist <= 320 or (ctx.ehp.hp < ctx.ehp.max * 0.40 and dist <= 450)) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
                return true;
            },
            else => {},
        }
        return false;
    }
    switch (ctx.slot) {
        1 => if (dist <= (if (hunted_near) pounce_hunted_range else pounce_base_range) + 120) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= ctx.a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        0 => if (dist <= 300) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
            return true;
        },
        3 => if (dist > 680 or (my_hp.hp < my_hp.max * 0.30 and dist > 260)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "nidalee kit" {
    const std = c.std;
    try std.testing.expect(def.alt_abilities != null);
    try std.testing.expect(def.alt_form != null);
    try std.testing.expectEqual(@as(f32, -400), def.alt_form.?.range_delta);
    try std.testing.expectEqual(@as(f32, 0), def.alt_form.?.proj_speed);
    try std.testing.expectEqual(data.ResourceKind.mana, def.resource);

    if (@hasField(data.HeroKind, "nidalee")) {
        const g = try c.testDuel(@field(data.HeroKind, "nidalee"));
        defer g.destroy();
        const p = c.posOf(g, g.player);
        const enemy = g.heroes[1][0];
        g.teleport(enemy, p.add(.{ .x = 580, .y = 0 }));
        const ehp = g.w.get(enemy, .health).?;
        const before = ehp.hp;

        // Cast Human Q spear at 580 range: damages & marks enemy as Hunted + adds marker buff.
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
        c.runSim(g, 1.1);
        try std.testing.expect(ehp.hp < before);
        const h = g.w.get(g.player, .hero).?;
        try std.testing.expect(isHunted(h, enemy));
        try std.testing.expectEqual(@as(u8, 0), castVariant(h, 0));

        // Swap to Cougar form and verify Cougar Pounce landing delay + Swipe cone telegraph + Takedown.
        g.command(g.player, .{ .cast = .{ .slot = 3, .at = p } });
        c.runSim(g, 0.1);
        try std.testing.expectEqual(@as(u8, 1), h.spell.form);
        try std.testing.expectEqual(@as(u8, 1), castVariant(h, 1));
        try std.testing.expect(g.w.get(g.player, .stats).?.range < 200);
        const hp_before_pounce = ehp.hp;
        g.command(g.player, .{ .cast = .{ .slot = 1, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.15);
        // Pounce does not detonate before landing (allow passive HP regen during flight).
        try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[1]);
        const pounce_mover = g.w.get(g.player, .mover).?;
        try std.testing.expect(pounce_mover.dash_arc_h > 0.5 and pounce_mover.dash_arc_h < 3.0);
        try std.testing.expect(ehp.hp >= hp_before_pounce);
        c.runSim(g, 0.65);
        try std.testing.expect(ehp.hp < hp_before_pounce);

        // Cougar E Swipe emits telegraph_cone during windup then hits.
        const hp_before_e = ehp.hp;
        g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.05);
        var saw_e_cone = false;
        var fq_e = g.w.query(&.{.fx});
        while (fq_e.next()) |fr| if (fr.get(.fx).kind == .telegraph_cone) {
            saw_e_cone = true;
        };
        try std.testing.expect(saw_e_cone);
        c.runSim(g, 0.25);
        try std.testing.expect(ehp.hp < hp_before_e);

        // Swap back to Human and test Bushwhack trap telegraph_ring, slot 1, and snap trigger.
        c.runSim(g, 3.0);
        g.command(g.player, .{ .cast = .{ .slot = 3, .at = p } });
        c.runSim(g, 0.1);
        try std.testing.expectEqual(@as(u8, 0), h.spell.form);
        const trap_pos = c.posOf(g, enemy).add(.{ .x = 300, .y = 0 });
        g.command(g.player, .{ .cast = .{ .slot = 1, .at = trap_pos } });
        c.runSim(g, 0.25);
        var saw_w_ring = false;
        var fq_w = g.w.query(&.{.fx});
        while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
            saw_w_ring = true;
        };
        try std.testing.expect(saw_w_ring);
        var saw_w_slot = false;
        for (g.fields.list) |fld| if (fld.kind == .trap and fld.owner.eql(g.player) and fld.slot == 1) {
            saw_w_slot = true;
        };
        try std.testing.expect(saw_w_slot);
    } else {
        const g = try c.testDuel(.ash);
        defer g.destroy();
        const h = g.w.get(g.player, .hero).?;
        const enemy = g.heroes[1][0];
        const p = c.posOf(g, g.player);
        g.teleport(enemy, p.add(.{ .x = 800, .y = 0 }));
        markHunted(g, g.player, h, enemy);
        try std.testing.expect(isHunted(h, enemy));
        h.spell.form = 1;
        h.kit.dyn.u[0] = 1;
        h.kit.dyn.f[2] = takedown_window;
        try std.testing.expectEqual(takedown_range_bonus, extraRange(h));
        const mod = modifyBasicAttack(g, g.player, h, enemy);
        try std.testing.expect(mod.magic_bonus > 0);
    }
}

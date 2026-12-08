//! Garen — The Might of Demacia. Spec: docs/wiki/garen.md.
const c = @import("common.zig");
const style = @import("../../style.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

// DynState slot indices:
// f[0]: passive Perseverance lockout timer (8s after hero/epic/tower hit)
// f[1]: Q empowered attack window (4s)
// f[2]: W damage reduction timer (4s)
// f[3]: W parry window for 60% tenacity (0.75s)
// f[4]: E active spin remaining duration
// f[5]: E elapsed duration (for 1s manual cancel gate)
// f[6]: E spin tick accumulator
// f[7]: E spin interval
// u[0]: low nibble = Q rank, high nibble = W rank
// u[1]: E rank
// u[2]: E spins remaining
// u[3]: W pending tenacity reducible CC mask low byte
// u[4]: W pending tenacity reducible CC mask high byte
// u[5..7]: E per-enemy-hero hit counters (4 bits per enemy slot 0..4)
// ent[0]: R target entity
const F_P_LOCK = 0;
const F_Q_T = 1;
const F_W_DR_T = 2;
const F_W_PARRY_T = 3;
const F_E_T = 4;
const F_E_ELAPSED = 5;
const F_E_ACC = 6;
const F_E_INTERVAL = 7;

const U_QW_RANK = 0;
const U_E_RANK = 1;
const U_E_SPINS = 2;
const U_W_CC_LO = 3;
const U_W_CC_HI = 4;

const ENT_R_TGT = 0;

const p_lock_dur: f32 = 8.0;
const q_dur: f32 = 4.0;
const q_silence_dur: f32 = 1.5;
const q_bonus = [5]f32{ 30, 60, 90, 120, 150 };

const w_cd = [5]f32{ 22, 19, 17, 14, 12 };
const w_dr = [5]f32{ 0.25, 0.29, 0.33, 0.37, 0.41 };
const w_shield = [5]f32{ 65, 85, 105, 125, 145 };
const w_dr_dur: f32 = 4.0;
const w_parry_dur: f32 = 0.75;

const e_cd = [5]f32{ 9.0, 8.25, 7.0, 6.75, 6.0 };
const e_base = [5]f32{ 4, 7, 10, 13, 16 };
const e_ad = [5]f32{ 0.40, 0.43, 0.46, 0.49, 0.52 };
const e_dur: f32 = 3.0;
const e_radius: f32 = 325.0;
const e_cancel_gate: f32 = 1.0;

const r_range: f32 = 400.0;
const r_base = [3]f32{ 150, 250, 350 };
const r_miss_pct = [3]f32{ 0.25, 0.30, 0.35 };

pub const def: c.data.HeroDef = .{
    .name = "盖伦",
    .title = "德玛西亚之力",
    .role = "重装战士",
    .lore = "德玛西亚无畏先锋的骄傲，身披禁魔重甲与巨剑，以坚定信念守护王国与正义。",
    .passive = .{ "坚韧", "脱离与英雄、史诗野怪和防御塔的交战8秒后，每秒回复最大生命值（1%-10%每5秒随等级成长）。" },
    .base = .{
        .hp = 690,
        .hp_regen = 1.6,
        .ad = 69,
        .armor = 38,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 340,
        .range = 175,
    },
    .per = .{
        .hp = 101.73,
        .hp_regen = 0.104,
        .ad = 4.65,
        .armor = 4.36,
        .mr = 1.61,
        .as_pct = 0.0365,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .none,
    .abilities = .{
        .{
            .name = "致命打击",
            .desc = "清除自身所有减速并获得35%移速加成，重置普攻计时并在4秒内强化下次普攻，造成额外物理伤害与1.5秒沉默。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 8.0,
            .mana = 0,
            .dtype = .physical,
            .cc = .silence,
            .cc_dur = 1.5,
        },
        .{
            .name = "勇气",
            .desc = "被动击杀敌人叠加至多30点双抗；主动在4秒内获得25-41%伤害减免，前0.75秒额外获得护盾与60%韧性。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 22.0,
            .cd_per = 2.5,
            .mana = 0,
        },
        .{
            .name = "审判",
            .desc = "在3秒内旋转巨剑7次（随攻速提升），获得幽灵状态并对周围造成物理伤害；对最近敌人增伤25%，命中英雄6次后削减25%护甲。1秒后可提前取消。",
            .kind = .special,
            .style = .whirl,
            .cd = 9.0,
            .cd_per = 0.75,
            .mana = 0,
            .dtype = .physical,
            .radius = 325,
        },
        .{
            .name = "德玛西亚正义",
            .desc = "揭露目标敌方英雄并召唤巨剑处决，造成150/250/350（+25/30/35%目标已损失生命值）真实伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120.0,
            .cd_per = 20.0,
            .mana = 0,
            .dtype = .true_damage,
            .range = 400,
            .windup = 0.435,
            .recover = 0.10,
        },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .stridebreaker, .berserkers, .black_cleaver, .steraks_gage, .deaths_dance, .spirit_visage },
};

fn bonusHp(h: *const c.comp.Hero, total_hp: f32) f32 {
    const base_hp = def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, total_hp - base_hp);
}

fn qRank(h: *const c.comp.Hero) u8 {
    return @max(1, c.dynConst(h).u[U_QW_RANK] & 0x0F);
}

fn wRank(h: *const c.comp.Hero) u8 {
    return @max(1, (c.dynConst(h).u[U_QW_RANK] >> 4) & 0x0F);
}

fn setQRank(d: *c.kits.DynState, r: u8) void {
    d.u[U_QW_RANK] = (d.u[U_QW_RANK] & 0xF0) | (r & 0x0F);
}

fn setWRank(d: *c.kits.DynState, r: u8) void {
    d.u[U_QW_RANK] = (d.u[U_QW_RANK] & 0x0F) | ((r & 0x0F) << 4);
}

fn ccBit(cc: c.data.Cc) ?u16 {
    return switch (cc) {
        .none, .knockup, .suppress, .stasis => null,
        else => @as(u16, 1) << @intCast(@intFromEnum(cc)),
    };
}

fn buffCcBit(kind: c.comp.BuffKind) ?u16 {
    return switch (kind) {
        .slow => ccBit(.slow),
        .root => ccBit(.root),
        .grounded => ccBit(.grounded),
        .silence => ccBit(.silence),
        .disarm => ccBit(.disarm),
        .blind => ccBit(.blind),
        .stun => ccBit(.stun),
        .fear => ccBit(.fear),
        .charm => ccBit(.charm),
        .taunt => ccBit(.taunt),
        .polymorph => ccBit(.polymorph),
        else => null,
    };
}

fn bumpHeroHit(d: *c.kits.DynState, slot: u8) u8 {
    const s = @min(slot, 4);
    const byte_idx: usize = 5 + @as(usize, s / 2);
    const shift: u3 = if (s % 2 == 1) 4 else 0;
    const cur = (d.u[byte_idx] >> shift) & 0x0F;
    var next: u8 = cur + 1;
    const out = next;
    if (next >= 7) next = 1;
    const mask: u8 = @as(u8, 0x0F) << shift;
    d.u[byte_idx] = (d.u[byte_idx] & ~mask) | ((next & 0x0F) << shift);
    return out;
}

fn applyArmorShred(g: *Game, src: Entity, dst: Entity) void {
    const db = g.w.get(dst, .buffs) orelse return;
    for (&db.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.stats.armor < 0) {
            x.time = 6.0;
            return;
        }
    }
    const dst_st = g.w.get(dst, .stats) orelse return;
    const shred = dst_st.armor * 0.25;
    if (shred > 0) {
        db.add(.{ .kind = .stats, .stats = .{ .armor = -shred }, .time = 6.0, .src = src });
    }
}

fn stopE(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.f[F_E_T] = 0;
    d.f[F_E_ELAPSED] = 0;
    d.f[F_E_ACC] = 0;
    d.u[U_E_SPINS] = 0;
    if (g.w.get(e, .buffs)) |b| {
        for (&b.list) |*x| {
            if (x.kind == .disarm and x.src.eql(e)) x.* = .{};
        }
        b.settle();
    }
}

fn spinTick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = e_radius, .a = &def.abilities[2], .src = e } });
    const st = g.w.get(e, .stats).?.*;
    const idx = c.rankIdx(d.u[U_E_RANK], 5);

    const targets = c.effect.queryCircle(g, e, u.team, pos, e_radius, .{});
    if (targets.len == 0) return;

    var nearest: Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    for (targets.slice()) |dst| {
        const tu = g.w.get(dst, .unit) orelse continue;
        const dist = c.posOf(g, dst).dist(pos) - tu.radius;
        if (dist < best_d) {
            best_d = dist;
            nearest = dst;
        }
    }

    const base_dmg = e_base[idx] + e_ad[idx] * st.ad;
    for (targets.slice()) |dst| {
        var dmg = base_dmg;
        if (dst.eql(nearest)) dmg *= 1.25;
        var is_crit = false;
        if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
            dmg *= 1.39 + st.crit_dmg;
            is_crit = true;
        }
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true, .crit = is_crit }, .style = .whirl });
        if (g.w.get(dst, .hero)) |dh| {
            const hits = bumpHeroHit(d, dh.slot);
            if (hits >= 6) applyArmorShred(g, e, dst);
        }
    }
}

fn findUltTarget(g: *Game, e: Entity, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return .none;
    var best: Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.aimable(fe, u.team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        const fu = g.w.get(fe, .unit) orelse continue;
        if (fp.dist(pos) - fu.radius > r_range) continue;
        const score = if (cursor) |cur| fp.dist(cur) else fp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = fe;
        }
    }
    return best;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[1] > 0) {
        const bonus = @min(30.0, @as(f32, @floatFromInt(h.kit.dyn.perm_u)) * 0.25);
        s.armor += bonus;
        s.mr += bonus;
    }
}

pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F_E_T] > 0;
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[F_Q_T] > 0) 50.0 else 0.0;
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F_Q_T] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (c.dynConst(h).f[F_Q_T] <= 0) return .{};
    const st = g.w.get(e, .stats).?.*;
    const idx = c.rankIdx(qRank(h), 5);
    return .{ .bonus = q_bonus[idx] + 0.50 * st.ad, .hit_style = .arc_slash };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[F_Q_T] > 0) {
        d.f[F_Q_T] = 0;
        _ = c.effect.applyCc(g, e, target, .silence, q_silence_dur, 0);
        const tp = c.posOf(g, target);
        const dir_ang = c.dirTo(c.posOf(g, e), tp).angle();
        g.emit(.{ .area = .{ .p = tp, .dir = dir_ang, .radius = 150.0, .a = &def.abilities[0], .src = e } });
    }
}

pub fn damageMult(g: *const Game, dst: Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    _ = g;
    _ = dst;
    const d = c.dynConst(h);
    if (d.f[F_W_DR_T] > 0 and dtype != .true_damage) {
        return 1.0 - w_dr[c.rankIdx(wRank(h), 5)];
    }
    return 1.0;
}

pub fn onIncomingCc(g: *const Game, dst: Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    _ = g;
    _ = dst;
    const d = c.dyn(h);
    if (d.f[F_W_PARRY_T] <= 0) return false;
    if (ccBit(cc)) |bit| {
        const cur: u16 = @as(u16, d.u[U_W_CC_LO]) | (@as(u16, d.u[U_W_CC_HI]) << 8);
        const next = cur | bit;
        d.u[U_W_CC_LO] = @truncate(next);
        d.u[U_W_CC_HI] = @truncate(next >> 8);
    }
    return false;
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = max_hp;
    _ = dtype;
    if (dealt <= 0) return;
    const hp = g.w.get(e, .health) orelse return;
    const su = g.w.get(hp.last_src, .unit) orelse return;
    if (su.kind == .hero or su.kind.structure() or su.kind == .dragon or su.kind == .baron) {
        c.dyn(h).f[F_P_LOCK] = p_lock_dur;
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    _ = victim_kind;
    if (kh.rank[1] > 0) {
        kh.kit.dyn.perm_u = @min(150, kh.kit.dyn.perm_u + 1);
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    _ = g;
    _ = e;
    const d = c.dyn(h);
    d.f[F_Q_T] = 0;
    d.f[F_W_DR_T] = 0;
    d.f[F_W_PARRY_T] = 0;
    d.f[F_E_T] = 0;
    d.f[F_E_ELAPSED] = 0;
    d.f[F_E_ACC] = 0;
    d.u[U_E_SPINS] = 0;
    d.ent[ENT_R_TGT] = .none;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 3) return;
    const target = findUltTarget(g, e, null);
    if (!target.isNone()) {
        c.dyn(h).ent[ENT_R_TGT] = target;
        if (g.w.get(target, .unit)) |tu| tu.reveal = @max(tu.reveal, 2.0);
        g.fx(c.posOf(g, target), .{
            .kind = .telegraph_ring,
            .dur = def.abilities[3].windup,
            .radius = 220.0,
            .inner = 90.0,
            .team = c.teamOf(g, e),
            .color = style.gold,
        });
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 3) return !findUltTarget(g, e, cursor).isNone();
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    const d = c.dyn(h);
    if (slot == 2 and d.f[F_E_T] > 0) {
        if (d.f[F_E_ELAPSED] >= e_cancel_gate) stopE(g, e, h);
        return true;
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const idx5 = c.rankIdx(ctx.spell.rank, 5);

    switch (ctx.spell.origin_slot) {
        0 => {
            setQRank(d, ctx.spell.rank);
            d.f[F_Q_T] = q_dur;
            if (g.w.get(e, .buffs)) |b| {
                b.remove(.slow);
                b.add(.{ .kind = .ms, .value = 0.35, .time = c.effect.levelLerp(h.level, 1.0, 3.05) });
            }
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        1 => {
            setWRank(d, ctx.spell.rank);
            h.cd[1] = w_cd[idx5] * 100.0 / (100.0 + ctx.stats.haste);
            h.cd_max[1] = h.cd[1];
            d.f[F_W_DR_T] = w_dr_dur;
            d.f[F_W_PARRY_T] = w_parry_dur;
            const sh = w_shield[idx5] + 0.18 * bonusHp(h, ctx.stats.hp);
            c.effect.shieldUnit(g, e, sh, w_parry_dur);
        },
        2 => {
            d.u[U_E_RANK] = ctx.spell.rank;
            h.cd[2] = e_cd[idx5] * 100.0 / (100.0 + ctx.stats.haste);
            h.cd_max[2] = h.cd[2];
            const extra_spins: u8 = @intFromFloat(@min(20.0, @floor(@max(0.0, ctx.stats.as_pct) / 0.25)));
            const total_spins: u8 = 7 + extra_spins;
            const interval = e_dur / @as(f32, @floatFromInt(total_spins));
            d.f[F_E_T] = e_dur;
            d.f[F_E_ELAPSED] = 0;
            d.f[F_E_INTERVAL] = interval;
            d.f[F_E_ACC] = interval;
            d.u[U_E_SPINS] = total_spins;
            d.u[5] = 0;
            d.u[6] = 0;
            d.u[7] = 0;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .disarm, .time = e_dur, .src = e });
            }
        },
        3 => {
            var target = findUltTarget(g, e, ctx.cursor);
            if (target.isNone()) {
                const saved = d.ent[ENT_R_TGT];
                if (!saved.isNone() and g.aliveUnit(saved) != null) {
                    const pos = c.posOf(g, e);
                    if (c.posOf(g, saved).dist(pos) <= r_range + 180.0) target = saved;
                }
            }
            d.ent[ENT_R_TGT] = .none;
            if (target.isNone()) return;
            const thp = g.w.get(target, .health) orelse return;
            if (g.w.get(target, .unit)) |tu| tu.reveal = @max(tu.reveal, 1.5);
            const idx3 = c.rankIdx(ctx.spell.rank, 3);
            const missing = @max(0.0, thp.max - thp.hp);
            const dmg = r_base[idx3] + missing * r_miss_pct[idx3];
            const tp = c.posOf(g, target);
            const dir_ang = c.dirTo(c.posOf(g, e), tp).angle();
            g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .true_damage, .flags = .{ .ability = true }, .style = .ult_burst });
            g.emit(.{ .area = .{ .p = tp, .dir = dir_ang, .radius = 250.0, .a = &def.abilities[3], .src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const hp = g.w.get(e, .health) orelse return;

    if (d.f[F_P_LOCK] > 0) {
        d.f[F_P_LOCK] = @max(0.0, d.f[F_P_LOCK] - c.dt);
    } else if (hp.hp < hp.max) {
        const rate_5s = c.effect.levelLerp(h.level, 0.01, 0.10);
        _ = c.effect.healUnit(g, e, e, hp.max * (rate_5s / 5.0) * c.dt);
    }

    if (d.f[F_Q_T] > 0) d.f[F_Q_T] = @max(0.0, d.f[F_Q_T] - c.dt);
    if (d.f[F_W_DR_T] > 0) d.f[F_W_DR_T] = @max(0.0, d.f[F_W_DR_T] - c.dt);
    if (d.f[F_W_PARRY_T] > 0) d.f[F_W_PARRY_T] = @max(0.0, d.f[F_W_PARRY_T] - c.dt);

    const pending_cc: u16 = @as(u16, d.u[U_W_CC_LO]) | (@as(u16, d.u[U_W_CC_HI]) << 8);
    if (pending_cc != 0) {
        d.u[U_W_CC_LO] = 0;
        d.u[U_W_CC_HI] = 0;
        if (g.w.get(e, .buffs)) |b| {
            for (&b.list) |*x| {
                if (buffCcBit(x.kind)) |bit| {
                    if ((pending_cc & bit) != 0) x.time *= 0.40;
                }
            }
        }
    }

    if (d.f[F_E_T] > 0) {
        d.f[F_E_T] = @max(0.0, d.f[F_E_T] - c.dt);
        d.f[F_E_ELAPSED] += c.dt;
        d.f[F_E_ACC] += c.dt;
        while (d.u[U_E_SPINS] > 0 and d.f[F_E_ACC] >= d.f[F_E_INTERVAL]) {
            d.f[F_E_ACC] -= d.f[F_E_INTERVAL];
            d.u[U_E_SPINS] -= 1;
            spinTick(g, e, h);
        }
        if (d.f[F_E_T] <= 0) stopE(g, e, h);
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = a;
    _ = vel;
    const my_hp = g.w.get(e, .health) orelse return false;
    const d = c.dyn(h);
    switch (slot) {
        0 => if (dist <= st.range + 260) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= 400 and my_hp.hp < my_hp.max * 0.85) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (d.f[F_E_T] <= 0 and dist <= e_radius) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        3 => if (dist <= r_range and h.rank[3] > 0) {
            const idx3 = c.rankIdx(h.rank[3], 3);
            const est = r_base[idx3] + @max(0.0, ehp.max - ehp.hp) * r_miss_pct[idx3];
            if (ehp.hp <= est * 1.05 or ehp.hp < ehp.max * 0.45) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "garen P heals out of combat and locks for 8s on hero damage" {
    const g = try c.testDuel(.garen);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const hp = g.w.get(p, .health).?;
    hp.hp = hp.max * 0.50;
    const hp_before = hp.hp;
    c.runSim(g, 2.0);
    try c.std.testing.expect(hp.hp > hp_before + 30.0);

    g.hit(.{ .src = foe, .dst = p, .amount = 50.0, .dtype = .physical, .flags = .{ .ability = true } });
    g.tick();
    try c.std.testing.expect(c.dyn(g.w.get(p, .hero).?).f[F_P_LOCK] > 7.5);
}

test "garen Q cleanses slow, grants MS, and silences on empowered basic attack" {
    const g = try c.testDuel(.garen);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6540, .y = 7000 });
    g.tick();

    _ = c.effect.applyCc(g, foe, p, .slow, 3.0, 0.50);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.slow));

    const fhp = g.w.get(foe, .health).?;
    const foe_hp_before = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6540, .y = 7000 } } });
    g.tick();

    try c.std.testing.expect(!g.w.get(p, .buffs).?.has(.slow));
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.ms));

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(p, .stop);
    try c.std.testing.expect(fhp.hp < foe_hp_before - 100.0);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.silence));
    var saw_q_area = false;
    for (g.events.items) |ev| switch (ev) {
        .area => |a| if (a.src.eql(p) and c.std.mem.eql(u8, a.a.name, def.abilities[0].name)) {
            saw_q_area = true;
        },
        else => {},
    };
    try c.std.testing.expect(saw_q_area);
}

test "garen W stacks passive armor/MR on kill, shields, reduces damage, and grants tenacity" {
    const g = try c.testDuel(.garen);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const armor_before = g.w.get(p, .stats).?.armor;
    const h = g.w.get(p, .hero).?;
    onKill(g, p, h, foe, .melee);
    onKill(g, p, h, foe, .melee);
    onKill(g, p, h, foe, .melee);
    onKill(g, p, h, foe, .melee);
    c.runSim(g, 0.05);
    try c.std.testing.expect(g.w.get(p, .stats).?.armor >= armor_before + 0.9);

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.05);
    try c.std.testing.expect(g.w.get(p, .health).?.shield > 50.0);
    try c.std.testing.expect(damageMult(g, p, h, .physical) < 0.65);

    _ = c.effect.applyCc(g, foe, p, .stun, 2.0, 0);
    g.tick();
    var stun_time: f32 = 0;
    for (g.w.get(p, .buffs).?.list) |b| if (b.kind == .stun) {
        stun_time = b.time;
    };
    try c.std.testing.expect(stun_time > 0 and stun_time < 1.0);
}

test "garen E spins, ghosts, shreds armor at 6 hits, and cancels after 1s" {
    const g = try c.testDuel(.garen);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const foe_hp_before = fhp.hp;
    const foe_armor_before = g.w.get(foe, .stats).?.armor;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    g.tick();
    try c.std.testing.expect(ghost(g.w.get(p, .hero).?));
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.disarm));

    c.runSim(g, 2.5);
    try c.std.testing.expect(fhp.hp < foe_hp_before - 200.0);
    try c.std.testing.expect(g.w.get(foe, .stats).?.armor < foe_armor_before * 0.85);
    var saw_e_area = false;
    for (g.events.items) |ev| switch (ev) {
        .area => |a| if (a.src.eql(p) and c.std.mem.eql(u8, a.a.name, def.abilities[2].name)) {
            saw_e_area = true;
        },
        else => {},
    };
    try c.std.testing.expect(saw_e_area);

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    g.tick();
    try c.std.testing.expectEqual(@as(f32, 0), c.dyn(g.w.get(p, .hero).?).f[F_E_T]);
    try c.std.testing.expect(!g.w.get(p, .buffs).?.has(.disarm));
}

test "garen R deals missing-HP true damage after windup" {
    const g = try c.testDuel(.garen);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max * 0.50;
    const hp_before = fhp.hp;
    const expected_min = 350.0 + (fhp.max * 0.50) * 0.35 - 50.0;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6600, .y = 7000 } } });
    g.tick();
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 220.0) {
        saw_r_telegraph = true;
    };
    try c.std.testing.expect(saw_r_telegraph);
    c.runSim(g, 0.65);
    try c.std.testing.expect(hp_before - fhp.hp >= expected_min);
    var saw_r_area = false;
    for (g.events.items) |ev| switch (ev) {
        .area => |a| if (a.src.eql(p) and c.std.mem.eql(u8, a.a.name, def.abilities[3].name)) {
            saw_r_area = true;
        },
        else => {},
    };
    try c.std.testing.expect(saw_r_area);
}

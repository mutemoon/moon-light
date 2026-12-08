//! Dr. Mundo — The Madman of Zaun. Spec: docs/wiki/drmundo.md.
const c = @import("common.zig");
const style = @import("../../style.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

// DynState slot indices:
// f[0]: passive CC-immunity cooldown
// f[1]: canister lifetime tracking (to detect early pickup vs expiry)
// f[2]: W active timer (0 = inactive)
// f[3]: W tick accumulator (0.25s intervals)
// f[4]: W stored grey health
// f[5]: E active empower timer (0 = inactive)
// f[6]: R active timer (0 = inactive)
// f[7]: R bonus max HP granted
// f[8]: E swat-on-kill window for same-tick damage resolution
// u[0]: passive pending canister spawn flag
// u[1]: canister active flag
// u[2]: Q bolt armed flag (awaiting onDamageDealt %HP proc)
// u[3]: W cast rank
// u[4]: E cast rank
// u[5]: R cast rank
// pt[0]: canister world position
// pt[1]: E attacker origin position for swat knockback direction
// ent[0]: E empowered attack target
const F_P_CD = 0;
const F_CAN_T = 1;
const F_W_T = 2;
const F_W_ACC = 3;
const F_W_GREY = 4;
const F_E_T = 5;
const F_R_T = 6;
const F_R_BONUS_HP = 7;
const F_E_SWAT_T = 8;

const U_P_PENDING = 0;
const U_CAN_ACTIVE = 1;
const U_Q_ARMED = 2;
const U_W_RANK = 3;
const U_E_RANK = 4;
const U_R_RANK = 5;

const PT_CANISTER = 0;
const PT_E_ORIGIN = 1;
const ENT_E_TARGET = 0;
const canister_tag: u8 = 77;
const canister_dur: f32 = 7.0;
const canister_radius: f32 = 65.0;

const q_cost = [5]f32{ 50, 60, 70, 80, 90 };
const q_pct = [5]f32{ 0.20, 0.225, 0.25, 0.275, 0.30 };
const q_min = [5]f32{ 80, 130, 180, 230, 280 };

const w_tick_dmg = [5]f32{ 5, 8.75, 12.5, 16.25, 20 };
const w_burst_dmg = [5]f32{ 20, 35, 50, 65, 80 };
const w_dur: f32 = 3.0;
const w_interval: f32 = 0.25;
const w_radius: f32 = 325.0;

const e_cost = [5]f32{ 10, 25, 40, 55, 70 };
const e_passive_ad = [5]f32{ 0.02, 0.023, 0.026, 0.029, 0.032 };
const e_bonus_dmg = [5]f32{ 5, 15, 25, 35, 45 };

const r_bonus_hp_pct = [3]f32{ 0.15, 0.20, 0.25 };
const r_ms_pct = [3]f32{ 0.15, 0.25, 0.35 };
const r_heal_pct = [3]f32{ 0.20, 0.40, 0.60 };
const r_dur: f32 = 10.0;

pub const def: c.data.HeroDef = .{
    .name = "蒙多医生",
    .title = "祖安狂人",
    .role = "战士 / 坦克",
    .lore = "祖安街头毫无痛觉的巨汉，用重度化学药剂与钝器向一切挡路者证明自己想去哪就去哪。",
    .passive = .{ "想去哪就去哪", "每5秒回复0.4-2.7%最大生命值；定期免疫一次硬控并掉落化学罐子，拾取后回血并缩减被动冷却。" },
    .base = .{
        .hp = 613,
        .hp_regen = 1.4,
        .ad = 61,
        .armor = 32,
        .mr = 29,
        .attack_speed = 0.67,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 103,
        .hp_regen = 0.15,
        .ad = 2.5,
        .armor = 3.7,
        .mr = 2.05,
        .as_pct = 0.033,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .none,
    .abilities = .{
        .{
            .name = "病毒毒素",
            .desc = "消耗生命投掷骨锯，造成目标当前生命值20/22.5/25/27.5/30%魔法伤害（保底80/130/180/230/280）并减速40%持续2秒。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 4.0,
            .mana = 0,
            .dtype = .magic,
            .range = 1050,
            .radius = 60,
            .speed = 2000,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 2.0,
            .color = style.vfx_pal.magenta,
        },
        .{
            .name = "心脏电击器",
            .desc = "消耗8%当前生命充能最多3秒，持续电击周围敌人并存储所受伤害；再次激活造成范围魔法伤害并回复存储生命值。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 17.0,
            .cd_per = 0.5,
            .mana = 0,
            .dtype = .magic,
            .radius = 325,
            .color = style.vfx_pal.violet,
        },
        .{
            .name = "钝器创伤",
            .desc = "被动提供2-3.2%最大生命值额外攻击力；主动消耗生命强化下次普攻并重置攻击计时，造成额外物理伤害。",
            .kind = .special,
            .style = .cleave,
            .cd = 9.0,
            .cd_per = 0.75,
            .mana = 0,
            .dtype = .physical,
            .range = 650,
            .radius = 65,
            .color = style.vfx_pal.ember,
        },
        .{
            .name = "最大剂量",
            .desc = "注射化学药剂持续10秒，获得15/20/25%已损失生命值的最大生命、15/25/35%移速与20/40/60%最大生命值回复。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120.0,
            .mana = 0,
            .color = style.vfx_pal.venom,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .heartsteel, .steelcaps, .sunfire_aegis, .spirit_visage, .unending_despair, .thornmail },
};

fn bonusHp(h: *const c.comp.Hero, total_hp: f32) f32 {
    const base_hp = def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, total_hp - base_hp);
}

fn spendHealth(g: *Game, e: Entity, raw_cost: f32) void {
    const hp = g.w.get(e, .health) orelse return;
    if (hp.hp <= 1.0 or raw_cost <= 0) return;
    hp.hp = @max(1.0, hp.hp - raw_cost);
}

fn passiveCd(level: u8) f32 {
    return c.effect.levelLerp(level, 60.0, 15.0);
}

fn canisterExists(g: *const Game, owner: Entity) bool {
    for (g.fields.list) |f| {
        if (f.kind == .pickup and f.left > 0 and f.owner.eql(owner) and f.tag == canister_tag) return true;
    }
    return false;
}

fn detonateW(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[F_W_T] <= 0) return;
    g.fields.clearSlot(g, e, 1);
    const u = g.w.get(e, .unit) orelse {
        d.f[F_W_T] = 0;
        d.f[F_W_GREY] = 0;
        return;
    };
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    const st = g.w.get(e, .stats).?.*;
    const idx = c.rankIdx(d.u[U_W_RANK], 5);
    const burst = w_burst_dmg[idx] + 0.07 * bonusHp(h, st.hp);
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = w_radius, .a = &def.abilities[1], .src = e } });
    const targets = c.effect.queryCircle(g, e, u.team, pos, w_radius, .{});
    var hit_hero = false;
    for (targets.slice()) |dst| {
        if (g.w.get(dst, .unit)) |tu| if (tu.kind == .hero) {
            hit_hero = true;
        };
        g.hit(.{ .src = e, .dst = dst, .amount = burst, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
        g.fx(pos, .{
            .kind = .arc_bolt,
            .radius = 12.0,
            .to = c.posOf(g, dst),
            .dur = 0.14,
            .up = 1.15,
            .inner = 0.90,
            .color = style.vfx_pal.magenta,
        });
    }
    const grey = d.f[F_W_GREY];
    if (grey > 0) {
        const heal_amt = if (hit_hero) grey else grey * 0.5;
        _ = c.effect.healUnit(g, e, e, heal_amt);
    }
    d.f[F_W_T] = 0;
    d.f[F_W_ACC] = 0;
    d.f[F_W_GREY] = 0;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[F_R_T] > 0) s.hp += d.f[F_R_BONUS_HP];
    const p_regen_5s = c.effect.levelLerp(h.level, 0.004, 0.027);
    s.hp_regen += s.hp * (p_regen_5s / 5.0);
    if (h.rank[2] > 0) {
        s.ad += s.hp * e_passive_ad[c.rankIdx(h.rank[2], 5)];
    }
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[F_E_T] > 0) 50.0 else 0.0;
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F_E_T] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dynConst(h);
    if (d.f[F_E_T] <= 0) return .{};
    const st = g.w.get(e, .stats).?.*;
    const idx = c.rankIdx(d.u[U_E_RANK], 5);
    const extra = e_bonus_dmg[idx] + 0.05 * bonusHp(h, st.hp);
    return .{ .bonus = extra, .hit_style = .cleave, .vfx_slot = 2 };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[F_E_T] > 0) {
        d.f[F_E_T] = 0;
        d.f[F_E_SWAT_T] = 0.05;
        const mp = c.posOf(g, e);
        const tp = c.posOf(g, target);
        d.pt[PT_E_ORIGIN] = mp;
        d.ent[ENT_E_TARGET] = target;
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(mp, tp).angle(), .radius = 160.0, .a = &def.abilities[2], .src = e } });
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind.structure()) return;
    const d = c.dyn(kh);
    if (d.f[F_E_SWAT_T] <= 0 or !victim.eql(d.ent[ENT_E_TARGET])) return;
    d.f[F_E_SWAT_T] = 0;
    d.ent[ENT_E_TARGET] = .none;
    const vp = c.posOf(g, victim);
    const dir = c.dirTo(d.pt[PT_E_ORIGIN], vp);
    const st = if (g.w.get(killer, .stats)) |s| s.* else return;
    const idx = c.rankIdx(d.u[U_E_RANK], 5);
    const swat_dmg = st.ad + e_bonus_dmg[idx] + 0.05 * bonusHp(kh, st.hp);
    const victim_team: u8 = if (g.w.get(victim, .unit)) |vu| vu.team else (1 - c.teamOf(g, killer));
    const victim_hero: u8 = if (victim_kind == .hero) (if (g.w.get(victim, .hero)) |vh| @intFromEnum(vh.kind) else 255) else 255;
    _ = c.projectile.spawnLinear(g, .{
        .src = killer,
        .team = c.teamOf(g, killer),
        .start = vp,
        .dir = dir,
        .speed = 1600,
        .range = def.abilities[2].range,
        .width = def.abilities[2].radius,
        .dmg = swat_dmg,
        .dtype = .physical,
        .pierce = true,
        .ability = &def.abilities[2],
        .color = style.vfx_pal.ember,
        .vfx_slot = 2,
        .hit_style = .cleave,
        .victim_unit = victim,
        .victim_team = victim_team,
        .victim_hero = victim_hero,
        .has_victim_mesh = true,
    });
    g.fx(vp, .{ .kind = .burst, .dur = 0.24, .radius = 120.0, .color = style.vfx_pal.ember });
}

pub fn onIncomingCc(g: *const Game, dst: Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    const du = g.w.get(dst, .unit) orelse return false;
    if (!du.alive) return false;
    const d = c.dyn(h);
    if (d.f[F_P_CD] > 0 or !c.effect.isHardCc(cc)) return false;
    d.f[F_P_CD] = passiveCd(h.level);
    d.u[U_P_PENDING] = 1;
    return true;
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = g;
    _ = e;
    _ = dtype;
    const d = c.dyn(h);
    if (d.f[F_W_T] <= 0 or dealt <= 0) return;
    const frac: f32 = if (d.f[F_W_T] >= w_dur - 0.75) 0.80 else 0.25;
    d.f[F_W_GREY] = @min(max_hp * 0.5, d.f[F_W_GREY] + dealt * frac);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = tu;
    const d = c.dyn(h);
    if (!flags.proc and flags.ability and dealt == 0 and d.u[U_Q_ARMED] != 0) {
        d.u[U_Q_ARMED] = 0;
        const dhp = g.w.get(dst, .health) orelse return;
        const idx = c.rankIdx(h.rank[0], 5);
        const dmg = @max(q_min[idx], dhp.hp * q_pct[idx]);
        g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_magic });
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot == 1 and c.dyn(h).f[F_W_T] > 0) {
        detonateW(g, e, h);
        return true;
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const hp = g.w.get(e, .health) orelse return;
    const idx5 = c.rankIdx(ctx.spell.rank, 5);

    switch (ctx.spell.origin_slot) {
        0 => {
            spendHealth(g, e, q_cost[idx5]);
            d.u[U_Q_ARMED] = 1;
            const proj_e = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, 0, ctx.spell.def.speed, ctx.spell.def.range, ctx.spell.def.radius, false);
            if (g.w.get(proj_e, .proj)) |pr| pr.vfx_slot = 0;
        },
        1 => {
            spendHealth(g, e, hp.hp * 0.08);
            d.f[F_W_T] = w_dur;
            d.f[F_W_ACC] = w_interval;
            d.f[F_W_GREY] = 0;
            d.u[U_W_RANK] = ctx.spell.rank;
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), c.posOf(g, e), w_radius, w_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].follow_owner = true;
                g.fields.list[idx].slot = 1;
            }
        },
        2 => {
            spendHealth(g, e, e_cost[idx5]);
            d.f[F_E_T] = 4.0;
            d.u[U_E_RANK] = ctx.spell.rank;
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        3 => {
            const idx3 = c.rankIdx(ctx.spell.rank, 3);
            const missing = @max(0.0, hp.max - hp.hp);
            d.f[F_R_T] = r_dur;
            d.f[F_R_BONUS_HP] = missing * r_bonus_hp_pct[idx3];
            d.u[U_R_RANK] = ctx.spell.rank;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = r_ms_pct[idx3], .time = r_dur });
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const hp = g.w.get(e, .health) orelse return;
    const pos = c.posOf(g, e);

    if (d.f[F_E_SWAT_T] > 0) {
        d.f[F_E_SWAT_T] = 0;
        d.ent[ENT_E_TARGET] = .none;
    }

    if (d.f[F_P_CD] > 0) d.f[F_P_CD] = @max(0.0, d.f[F_P_CD] - c.dt);

    if (d.u[U_P_PENDING] != 0) {
        d.u[U_P_PENDING] = 0;
        spendHealth(g, e, hp.hp * 0.04);
        const face = if (g.w.get(e, .pos)) |p| p.face else 0;
        const drop_dir = Vec2.fromAngle(face + 1.0);
        const drop_p = g.nav.snap(pos.add(drop_dir.mul(260)));
        if (g.fields.spawnPickup(e, u.team, drop_p, canister_radius, canister_dur, hp.max * 0.04, 255, 0, canister_tag)) |idx| {
            g.fields.list[idx].slot = 0;
        }
        d.pt[PT_CANISTER] = drop_p;
        d.f[F_CAN_T] = canister_dur;
        d.u[U_CAN_ACTIVE] = 1;
    }

    if (d.u[U_CAN_ACTIVE] != 0) {
        d.f[F_CAN_T] = @max(0.0, d.f[F_CAN_T] - c.dt);
        if (!canisterExists(g, e)) {
            if (d.f[F_CAN_T] > 0.1 and pos.dist(d.pt[PT_CANISTER]) <= canister_radius + 80.0) {
                d.f[F_P_CD] = @max(0.0, d.f[F_P_CD] - 15.0);
            }
            d.u[U_CAN_ACTIVE] = 0;
            d.f[F_CAN_T] = 0;
        }
    }

    if (d.f[F_W_T] > 0) {
        d.f[F_W_ACC] += c.dt;
        if (d.f[F_W_ACC] >= w_interval) {
            d.f[F_W_ACC] -= w_interval;
            const idx = c.rankIdx(d.u[U_W_RANK], 5);
            const targets = c.effect.queryCircle(g, e, u.team, pos, w_radius, .{});
            for (targets.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = w_tick_dmg[idx], .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
                g.fx(pos, .{
                    .kind = .arc_bolt,
                    .radius = 12.0,
                    .to = c.posOf(g, dst),
                    .dur = 0.11,
                    .up = 1.15,
                    .inner = 0.90,
                    .color = style.vfx_pal.violet,
                });
            }
        }
        d.f[F_W_T] = @max(0.0, d.f[F_W_T] - c.dt);
        if (d.f[F_W_T] <= 0) detonateW(g, e, h);
    }

    if (d.f[F_E_T] > 0) d.f[F_E_T] = @max(0.0, d.f[F_E_T] - c.dt);

    if (d.f[F_R_T] > 0) {
        const idx = c.rankIdx(d.u[U_R_RANK], 3);
        const heal_rate = hp.max * r_heal_pct[idx] / r_dur;
        _ = c.effect.healUnit(g, e, e, heal_rate * c.dt);
        d.f[F_R_T] = @max(0.0, d.f[F_R_T] - c.dt);
        if (d.f[F_R_T] <= 0) d.f[F_R_BONUS_HP] = 0;
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = a;
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    const d = c.dyn(h);
    switch (slot) {
        3 => if (dist < 600 and my_hp.hp < my_hp.max * 0.65) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        0 => if (dist <= 950) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => {
            if (d.f[F_W_T] <= 0 and dist <= w_radius) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
            if (d.f[F_W_T] > 0 and dist <= w_radius and (d.f[F_W_T] <= 0.4 or d.f[F_W_GREY] > my_hp.max * 0.15)) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
        },
        2 => if (dist <= st.range + 120) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "drmundo P blocks hard CC and spawns canister for heal + CD refund" {
    const g = try c.testDuel(.drmundo);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const hp = g.w.get(p, .health).?;
    const pre_hp = hp.hp;
    const blocked = c.effect.applyCc(g, foe, p, .stun, 2.0, 0);
    try c.std.testing.expect(!blocked);
    try c.std.testing.expect(!g.w.get(p, .buffs).?.has(.stun));

    g.tick();
    try c.std.testing.expect(hp.hp < pre_hp);
    const cd_after_cc = c.dyn(g.w.get(p, .hero).?).f[F_P_CD];
    try c.std.testing.expect(cd_after_cc > 5.0);

    const can_p = c.dyn(g.w.get(p, .hero).?).pt[PT_CANISTER];
    g.teleport(p, can_p);
    c.runSim(g, 0.1);
    try c.std.testing.expect(c.dyn(g.w.get(p, .hero).?).f[F_P_CD] < cd_after_cc - 10.0);
}

test "drmundo Q deals % current HP magic damage and slows" {
    const g = try c.testDuel(.drmundo);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const hp_before = fhp.hp;
    const p_hp_before = g.w.get(p, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.55);

    try c.std.testing.expect(g.w.get(p, .health).?.hp < p_hp_before);
    try c.std.testing.expect(fhp.hp < hp_before - 100.0);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "drmundo W stores grey health, ticks damage, and recasts for burst + heal" {
    const g = try c.testDuel(.drmundo);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const fhp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.35);

    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(p) and f.left > 0) saw_w_field = true;
    }
    try c.std.testing.expect(saw_w_field);

    g.hit(.{ .src = foe, .dst = p, .amount = 400.0, .dtype = .physical, .flags = .{ .ability = true } });
    c.runSim(g, 0.1);
    const grey = c.dyn(g.w.get(p, .hero).?).f[F_W_GREY];
    try c.std.testing.expect(grey > 50.0);

    const hp_before_recast = g.w.get(p, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);

    try c.std.testing.expect(g.w.get(foe, .health).?.hp < fhp_before);
    try c.std.testing.expect(g.w.get(p, .health).?.hp > hp_before_recast);
    try c.std.testing.expectEqual(@as(f32, 0), c.dyn(g.w.get(p, .hero).?).f[F_W_T]);
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(p)) {
            try c.std.testing.expect(f.left <= 0);
        }
    }
}

test "drmundo E grants passive AD from max HP, empowers basic attack, and swats killed unit" {
    const g = try c.testDuel(.drmundo);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const st = g.w.get(p, .stats).?;
    const expected_min_ad = def.base.ad + def.per.ad * 17.0 + st.hp * 0.03;
    try c.std.testing.expect(st.ad >= expected_min_ad);

    const fhp = g.w.get(foe, .health).?;
    const hp_before = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6520, .y = 7000 } } });
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(p, .stop);
    try c.std.testing.expect(fhp.hp < hp_before);

    // Lethal E kill on a unit swats a line projectile into a second enemy behind it.
    const creep = g.spawnMinion(.melee, 1, 1, .{ .x = 6520, .y = 7000 }, false);
    g.w.get(creep, .health).?.hp = 10.0;
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe2, .{ .x = 6850, .y = 7000 });
    g.tick();
    const foe2_before = g.w.get(foe2, .health).?.hp;

    g.w.get(p, .hero).?.cd[2] = 0;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6520, .y = 7000 } } });
    g.command(p, .{ .attack = creep });
    var saw_victim_mesh = false;
    for (0..36) |_| {
        g.tick();
        var pq = g.w.query(&.{.proj});
        while (pq.next()) |pr_row| {
            const pr = pr_row.get(.proj);
            if (pr.src.eql(p) and pr.vfx_slot == 2 and pr.has_victim_mesh) saw_victim_mesh = true;
        }
    }
    g.command(p, .stop);

    try c.std.testing.expect(saw_victim_mesh);
    try c.std.testing.expect(g.w.get(foe2, .health).?.hp < foe2_before);
}

test "drmundo R grants missing-HP bonus health, move speed, and sustained healing" {
    const g = try c.testDuel(.drmundo);
    defer g.destroy();

    const p = g.player;
    const hp = g.w.get(p, .health).?;
    hp.hp = hp.max * 0.40;
    const max_before = hp.max;
    const hp_before = hp.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    try c.std.testing.expect(hp.max > max_before + 100.0);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.ms));

    c.runSim(g, 2.0);
    try c.std.testing.expect(hp.hp > hp_before + 300.0);
}

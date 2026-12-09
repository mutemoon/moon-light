//! Fizz (潮汐海灵·菲兹): Nimble Fighter, Urchin Strike, Seastone Trident, Playful/Trickster, Chum the Waters.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const q_range: f32 = 550;
const q_dash_speed: f32 = 1450;
const w_emp_dur: f32 = 4.0;
const w_onhit_dur: f32 = 5.0;
const w_bleed_dur: f32 = 3.0;
const w_extra_range: f32 = 50;
const w_monster_bonus: f32 = 90;
const e_pole_dur: f32 = 0.75;
const e_recast_delay: f32 = 0.15;
const e_range: f32 = 400;
const e_min_range: f32 = 25;
const e2_range: f32 = 300;
const e2_min_range: f32 = 75;
const e_radius: f32 = 375;
const e2_radius: f32 = 225;
const e_slow_dur: f32 = 2.0;
const r_range: f32 = 1300;
const r_speed: f32 = 1300;
const r_width: f32 = 60;
const r_fuse_dur: f32 = 2.0;
const r_slow_dur: f32 = 2.0;

pub const def: data.HeroDef = .{
    .name = "菲兹",
    .title = "潮汐海灵",
    .role = "刺客",
    .lore = "来自水下的灵巧约德尔海灵，手持海皇三叉戟在潮汐与锋芒之间穿梭。",
    .passive = .{ "灵活战士", "永久幽灵状态；减少所有受到的伤害 4(+1% AP)（至多 50%，对野怪为 14(+1% AP)）。" },
    .base = .{
        .hp = 640,
        .mp = 317,
        .hp_regen = 1.6,
        .mp_regen = 1.2,
        .armor = 26,
        .ad = 58,
        .mr = 32,
        .ms = 335,
        .range = 175,
        .attack_speed = 0.658,
    },
    .per = .{
        .hp = 110.19,
        .mp = 54,
        .hp_regen = 0.146,
        .mp_regen = 0.168,
        .armor = 4.78,
        .ad = 3.11,
        .mr = 2.13,
        .as_pct = 0.031,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "海石冲刺",
            .desc = "穿过目标敌人冲刺固定距离，造成 10/25/40/55/70(+55% AP) 魔法伤害与 100% AD 物理伤害，并触发攻击特效。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 10,
            .dmg_per = 15,
            .ap = 0.55,
            .dtype = .magic,
            .range = q_range,
            .speed = q_dash_speed,
            .windup = 0,
            .recover = 0.12,
        },
        .{
            .name = "海皇三叉戟",
            .desc = "被动：普攻在 3 秒内造成 30/45/60/75/90(+25% AP) 魔法伤害。主动：强化下次普攻并重置攻击，造成额外 50/75/100/125/150(+45% AP) 魔法伤害；击杀目标则返还法力并将冷却设为 1 秒。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 7,
            .cd_per = 1,
            .mana = 30,
            .dmg = 50,
            .dmg_per = 25,
            .ap = 0.45,
            .dtype = .magic,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "顽皮 / 古灵精怪",
            .desc = "跃上三叉戟不可选取 0.75 秒并可控制落点，落地造成 80/130/180/230/280(+95% AP) 魔法伤害与 40–60% 减速；可提前再次施放缩小范围且无减速。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 16,
            .cd_per = 2,
            .mana = 75,
            .dmg = 80,
            .dmg_per = 50,
            .ap = 0.95,
            .dtype = .magic,
            .range = e_range,
            .radius = e_radius,
            .windup = 0,
            .recover = 0.1,
        },
        .{
            .name = "深海之噬",
            .desc = "投出诱饵附着敌方英雄或落地，2 秒后鲨鱼破水造成 80/120/160(+60% AP)（随距离放大）魔法伤害、击飞击退并减速 2 秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.60,
            .dtype = .magic,
            .range = r_range,
            .radius = 350,
            .speed = r_speed,
            .windup = 0.25,
            .recover = 0.12,
        },
    },
};

fn abilityDef(h: *const comp.Hero, slot: u8) *const data.Ability {
    return &data.hero(h.kind).abilities[slot];
}

pub fn ghost(h: *const comp.Hero) bool {
    _ = h;
    return true;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r = @as(f32, @floatFromInt(std.math.clamp(h.rank[slot], 1, 5) - 1));
    return switch (slot) {
        0 => 50,
        1 => 30 + 10 * r,
        2 => 75 + 5 * r,
        3 => 100,
        else => 0,
    };
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (c.dynConst(h).f[0] > 0) w_extra_range else 0;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    _ = h;
    return slot == 1 or slot == 3;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).f[0] > 0;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive) return false;
    const d = c.dynConst(h);
    return d.u[0] != 0 and d.f[3] > 0;
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = max_hp;
    _ = dtype;
    if (dealt <= 0) return;
    const hp = g.w.get(e, .health) orelse return;
    const ap: f32 = if (g.w.get(e, .stats)) |st| st.ap else 0;
    const is_wild = if (g.w.get(hp.last_src, .unit)) |su| su.kind.wild() else false;
    const base_red: f32 = (if (is_wild) @as(f32, 14.0) else @as(f32, 4.0)) + 0.01 * ap;
    const red = @min(base_red, dealt * 0.5);
    hp.hp = @min(hp.max, hp.hp + red);
    h.damage_taken = @max(0, h.damage_taken - red);
}

fn findQTarget(g: *Game, e: Entity, pos: Vec2, cursor: ?Vec2) Entity {
    const my_team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > q_range) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(pos);
        if (score < best_d) {
            best_d = score;
            best = r.e;
        }
    }
    return best;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 0) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) return false;
        const pos = c.posOf(g, e);
        return !findQTarget(g, e, pos, cursor).isNone();
    }
    if (slot == 2) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) return false;
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 2) return false;
    const d = c.dyn(h);
    if (d.u[0] != 1 or d.f[3] <= 0 or d.f[4] < e_recast_delay) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) return false;

    const pos = c.posOf(g, e);
    d.u[0] = 2;
    d.u[2] = 0; // no slow on Trickster E2
    d.u[5] = 0; // dismount trident perch immediately
    _ = c.effect.dashUnit(g, e, .{
        .cursor = cursor,
        .range = e2_range,
        .speed = 1600,
        .min_dist = e2_min_range,
        .wall_mode = .cross_if_landable,
        .arc_h = 0.95,
    });
    const m = g.w.get(e, .mover).?;
    d.f[3] = if (m.dash_t > 0) m.dash_t else c.dt;
    g.emit(.{ .release = .{ .src = e, .slot = 2, .p = pos, .dir = c.dirTo(pos, cursor).angle(), .a = abilityDef(h, 2) } });
    return true;
}

fn wPassiveDmg(h: *const comp.Hero, st: data.Stats) f32 {
    const r = @as(f32, @floatFromInt(std.math.clamp(h.rank[1], 1, 5) - 1));
    return 30.0 + 15.0 * r + 0.25 * st.ap;
}

fn wActiveDmg(h: *const comp.Hero, st: data.Stats) f32 {
    const r = @as(f32, @floatFromInt(std.math.clamp(h.rank[1], 1, 5) - 1));
    return 50.0 + 25.0 * r + 0.45 * st.ap;
}

fn wOnHitDmg(h: *const comp.Hero, st: data.Stats) f32 {
    const r = @as(f32, @floatFromInt(std.math.clamp(h.rank[1], 1, 5) - 1));
    return 20.0 + 5.0 * r + 0.30 * st.ap;
}

fn applyWPassive(g: *Game, e: Entity, h: *const comp.Hero, target: Entity) void {
    if (h.rank[1] == 0) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind.structure()) return;
    const tb = g.w.get(target, .buffs) orelse return;
    const st = g.w.get(e, .stats).?.*;
    tb.add(.{ .kind = .burn, .value = wPassiveDmg(h, st) / w_bleed_dur, .time = w_bleed_dur, .src = e });
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    const tu = g.w.get(target, .unit) orelse return .{};
    const st = g.w.get(e, .stats).?.*;
    var magic: f32 = 0;
    if (d.f[0] > 0 and !tu.kind.structure()) {
        magic += wActiveDmg(h, st) + (if (tu.kind.wild()) w_monster_bonus else 0);
    } else if (d.f[2] > 0 and !tu.kind.structure()) {
        magic += wOnHitDmg(h, st) + (if (tu.kind.wild()) w_monster_bonus else 0);
    }
    if (magic > 0) return .{ .magic_bonus = magic, .hit_style = .buff_haste };
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const tu = g.w.get(target, .unit) orelse return;
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    applyWPassive(g, e, h, target);

    if (d.f[0] > 0) {
        d.f[0] = 0;
        if (tu.kind.structure()) {
            g.hit(.{ .src = e, .dst = target, .amount = wActiveDmg(h, st) * 0.5, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_haste });
        } else {
            d.ent[0] = target;
            d.f[1] = c.dt * 1.5;
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim_kind;
    const d = c.dyn(kh);
    if (d.f[1] > 0 and !d.ent[0].isNone() and victim.eql(d.ent[0])) {
        kh.cd[1] = @min(kh.cd[1], 1.0);
        const st = g.w.get(killer, .stats).?;
        kh.mp = @min(st.mp, kh.mp + manaCost(kh, 1));
        d.f[1] = 0;
        d.f[2] = 0;
        d.ent[0] = .none;
    }
}

fn strikeQTarget(g: *Game, e: Entity, h: *comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    d.u[4] = 0;
    d.ent[2] = .none;
    if (target.isNone() or g.aliveUnit(target) == null) return;
    const tu = g.w.get(target, .unit) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const a = abilityDef(h, 0);
    const dmg = a.damage(@max(1, h.rank[0]), st);
    g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .dash_strike });
    g.hit(.{ .src = e, .dst = target, .amount = st.ad, .dtype = .physical, .flags = .{ .basic = true }, .style = .dash_strike });
    if (!tu.kind.structure()) {
        if (d.f[0] > 0) {
            g.hit(.{ .src = e, .dst = target, .amount = wActiveDmg(h, st) + (if (tu.kind.wild()) w_monster_bonus else 0), .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_haste });
        } else if (d.f[2] > 0) {
            g.hit(.{ .src = e, .dst = target, .amount = wOnHitDmg(h, st) + (if (tu.kind.wild()) w_monster_bonus else 0), .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_haste });
        }
    }
    onBasicAttack(g, e, target);
}

fn killRProj(g: *Game, d: *c.kits.DynState) void {
    if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) != null) g.w.kill(d.ent[3]);
    d.ent[3] = .none;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            const target = findQTarget(g, e, pos, ctx.cursor);
            if (target.isNone()) return;
            const tp = c.posOf(g, target);
            const dir = c.dirTo(pos, tp);
            _ = c.effect.dashUnit(g, e, .{
                .cursor = pos.add(dir.mul(q_range)),
                .range = q_range,
                .speed = q_dash_speed,
                .min_dist = q_range,
                .wall_mode = .cross_if_landable,
                .arc_h = 0.15,
            });
            d.u[3] = 1;
            d.u[4] = 1;
            d.ent[2] = target;
        },
        1 => {
            d.f[0] = w_emp_dur;
            if (g.w.get(e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        2 => {
            d.u[0] = 1;
            d.u[2] = 1;
            d.f[3] = e_pole_dur;
            d.f[4] = 0;
            _ = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = e_range,
                .speed = 1600,
                .min_dist = e_min_range,
                .wall_mode = .cross_if_landable,
                .arc_h = 1.65,
            });
            const dash_t = if (g.w.get(e, .mover)) |m| m.dash_t else 0;
            d.u[5] = if (dash_t > 0) 1 else 2; // 1 = leaping to pole, 2 = perched on vertical trident
            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .ms, .value = 0.50, .time = e_pole_dur });
        },
        3 => {
            killRProj(g, d);
            g.fields.clearSlot(g, e, 3);
            const delta = ctx.cursor.sub(pos);
            const len = @min(delta.len(), r_range);
            const dir = if (len < 1.0) Vec2.fromAngle(g.w.get(e, .pos).?.face) else delta.mul(1.0 / delta.len());
            const throw_len = @max(100.0, len);
            d.u[1] = 1;
            d.pt[0] = pos;
            d.pt[1] = pos;
            d.pt[2] = dir;
            d.f[5] = throw_len;
            d.f[6] = throw_len;
            d.f[7] = r_fuse_dur;
            d.ent[1] = .none;
            const a = abilityDef(h, 3);
            d.ent[3] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = c.teamOf(g, e),
                .start = pos,
                .dir = dir,
                .speed = r_speed,
                .range = throw_len,
                .width = r_width,
                .dmg = 0,
                .ability = a,
                .color = a.color,
                .size = 36,
                .blockable = true,
                .reflectable = false,
                .arc_h = 0.85,
                .no_collide = true,
                .vfx_slot = 3,
            });
        },
        else => {},
    }
}

fn slamE(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const is_wide = d.u[2] != 0;
    const rad: f32 = if (is_wide) e_radius else e2_radius;
    const a = abilityDef(h, 2);
    const st = g.w.get(e, .stats).?.*;
    const dmg = a.damage(h.rank[2], st);
    const slow_amt: f32 = if (is_wide) 0.40 + 0.05 * @as(f32, @floatFromInt(std.math.clamp(h.rank[2], 1, 5) - 1)) else 0;

    d.u[0] = 0;
    d.u[5] = 0;
    d.f[3] = 0;
    d.f[4] = 0;
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = rad, .a = a, .src = e, .variant = if (is_wide) 0 else 1 } });
    _ = c.circleHit(g, e, pos, rad, a, dmg, .{ .kind = if (slow_amt > 0) .slow else .none, .dur = if (slow_amt > 0) e_slow_dur else 0, .amt = slow_amt }, .{});
}

fn eruptShark(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const center = d.pt[1];
    const throw_dist = d.f[6];
    const t = std.math.clamp(throw_dist / 910.0, 0.0, 1.0);
    const radius = 200.0 + 150.0 * t;
    const dmg_mult = 1.0 + 1.0 * t;
    const slow_amt = 0.40 + 0.40 * t;
    const knock_dist = 150.0 + 300.0 * t;
    const knockup_dur = 0.75 + 0.50 * t;
    const shark_variant: u8 = if (t < 0.35) 0 else if (t < 0.75) 1 else 2;

    const a = abilityDef(h, 3);
    const st = g.w.get(e, .stats).?.*;
    const dmg = a.damage(@max(1, h.rank[3]), st) * dmg_mult;
    const my_team = c.teamOf(g, e);

    g.fields.clearSlot(g, e, 3);
    d.u[1] = 0;
    d.ent[1] = .none;
    g.emit(.{ .area = .{ .p = center, .dir = d.pt[2].angle(), .radius = radius, .a = a, .src = e, .push = knock_dist, .variant = shark_variant } });
    const hits = c.effect.queryCircle(g, e, my_team, center, radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
        _ = c.effect.applyCc(g, e, dst, .knockup, knockup_dur, 0);
        _ = c.effect.applyCc(g, e, dst, .slow, r_slow_dur, slow_amt);
        c.effect.displaceUnit(g, dst, center, knock_dist);
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) d.f[0] = @max(0, d.f[0] - c.dt);
    if (d.f[2] > 0) d.f[2] = @max(0, d.f[2] - c.dt);

    if (d.f[1] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            d.f[1] = 0;
            if (!d.ent[0].isNone()) {
                d.f[2] = w_onhit_dur;
                d.ent[0] = .none;
            }
        }
    }

    if (d.u[3] != 0) {
        const dash_t = if (g.w.get(e, .mover)) |m| m.dash_t else 0;
        if (d.u[4] != 0) {
            const tgt = d.ent[2];
            const hit_now = if (tgt.isNone() or g.aliveUnit(tgt) == null) true else blk: {
                const pos = c.posOf(g, e);
                const tp = c.posOf(g, tgt);
                const my_r = if (g.w.get(e, .unit)) |u| u.radius else 65;
                const tr = if (g.w.get(tgt, .unit)) |tu| tu.radius else 65;
                break :blk pos.dist(tp) <= my_r + tr + 55.0 or dash_t <= 0;
            };
            if (hit_now) strikeQTarget(g, e, h, tgt);
        }
        if (dash_t <= 0) {
            if (d.u[4] != 0) strikeQTarget(g, e, h, d.ent[2]);
            d.u[3] = 0;
        }
    }

    if (d.u[0] != 0) {
        d.f[4] += c.dt;
        d.f[3] -= c.dt;
        if (d.u[0] == 1 and d.u[5] == 1) {
            const dash_t = if (g.w.get(e, .mover)) |m| m.dash_t else 0;
            if (dash_t <= 0) d.u[5] = 2;
        }
        if (g.w.get(e, .attack)) |at| {
            at.windup = 0;
            at.cd = @max(at.cd, c.dt * 2);
        }
        if (d.f[3] <= 0) slamE(g, e, h);
    }

    if (d.u[1] == 1) {
        const my_team = c.teamOf(g, e);
        const step = @min(r_speed * c.dt, d.f[5]);
        const from = d.pt[1];
        const next_p = from.add(d.pt[2].mul(step));
        d.pt[1] = next_p;
        d.f[5] -= step;

        if (g.fields.checkProjectile(my_team, from, next_p, r_width)) |hit| {
            if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                killRProj(g, d);
                d.u[1] = 0;
                return;
            }
        }

        var attached: Entity = .none;
        for (g.heroes[1 - my_team]) |fe| {
            if (!g.aimable(fe, my_team) or c.kits.realmIsolated(g, e, fe)) continue;
            const fu = g.w.get(fe, .unit).?;
            if (Vec2.segDist(c.posOf(g, fe), from, next_p) <= r_width + fu.radius) {
                attached = fe;
                break;
            }
        }
        if (!attached.isNone() or d.f[5] <= 0) {
            killRProj(g, d);
            if (!attached.isNone()) {
                d.ent[1] = attached;
                d.pt[1] = c.posOf(g, attached);
            }
            d.f[6] = d.pt[0].dist(d.pt[1]);
            d.u[1] = 2;
            const t = std.math.clamp(d.f[6] / 910.0, 0.0, 1.0);
            const radius = 200.0 + 150.0 * t;
            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, my_team, d.pt[1], radius, d.f[7], 0, 0, .magic)) |fi| {
                var fld = &g.fields.list[fi];
                fld.slot = 3;
                fld.charge_dur = r_fuse_dur;
            }
            if (d.ent[1].isNone()) {
                g.fx(d.pt[1], .{ .kind = .telegraph_ring, .dur = d.f[7], .radius = radius, .team = my_team, .color = abilityDef(h, 3).color });
            }
        }
    } else if (d.u[1] == 2) {
        if (!d.ent[1].isNone()) {
            if (g.aliveUnit(d.ent[1]) != null) {
                d.pt[1] = c.posOf(g, d.ent[1]);
            } else {
                d.ent[1] = .none;
            }
        }
        for (&g.fields.list) |*fld| {
            if (fld.kind == .ground_zone and fld.owner.eql(e) and fld.slot == 3) {
                fld.p = d.pt[1];
            }
        }
        d.f[7] -= c.dt;
        if (d.f[7] <= 0) eruptShark(g, e, h);
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    const d = c.dynConst(ctx.h);
    switch (ctx.slot) {
        3 => if (dist <= 1150 and ehp.hp < ehp.max * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(ctx.vel.mul(0.25)) } });
            return true;
        },
        0 => if (dist <= q_range) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= 280) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
            return true;
        },
        2 => {
            if (d.u[0] == 1 and d.f[4] >= e_recast_delay and dist <= e2_range + e2_radius) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            }
            if (d.u[0] == 0 and dist <= e_range + 150 and (ehp.hp < ehp.max * 0.8 or my_hp.hp < my_hp.max * 0.55)) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "Fizz P ghost and flat damage reduction + W kill reset" {
    const g = try c.testDuel(.fizz);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const h = g.w.get(p, .hero).?;
    try std.testing.expect(c.kits.ghost(h));

    const my_hp0 = g.w.get(p, .health).?.hp;
    g.hit(.{ .src = foe, .dst = p, .amount = 100, .dtype = .true_damage, .flags = .{ .ability = true } });
    g.tick();
    const taken = my_hp0 - g.w.get(p, .health).?.hp;
    try std.testing.expectApproxEqAbs(@as(f32, 96.0), taken, 1.0);

    // W kill reset & mana refund on low-HP minion
    const m = g.spawnMinion(.melee, 1, 1, c.posOf(g, p).add(.{ .x = 100, .y = 0 }), false);
    g.w.get(m, .health).?.hp = 10;
    const mp_before = h.mp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    g.command(p, .{ .attack = m });
    c.runSim(g, 0.5);
    try std.testing.expect(h.cd[1] <= 1.05);
    try std.testing.expect(h.mp >= mp_before - 1.0);
}

test "Fizz Q dash, E untargetable + slow, and R distance-scaled shark" {
    const g = try c.testDuel(.fizz);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const start = c.posOf(g, p);
    g.teleport(foe, start.add(.{ .x = 300, .y = 0 }));
    g.tick();
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    const h = g.w.get(p, .hero).?;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expect(c.posOf(g, p).x > start.x + 350);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[3]);

    // W empower sets hit_style = .buff_haste
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    g.tick();
    const bmod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expectEqual(data.Style.buff_haste, bmod.hit_style.?);
    h.kit.dyn.f[0] = 0;

    // E1 untargetable -> wait 0.75s -> AoE damage + slow
    g.teleport(foe, c.posOf(g, p).add(.{ .x = 200, .y = 0 }));
    const foe_hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);
    try std.testing.expect(c.kits.untargetable(g, p));
    try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[5]);
    c.runSim(g, 0.55);
    try std.testing.expect(!c.kits.untargetable(g, p));
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[5]);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp1);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // R long-range proj flight -> slot 3 pool field -> distance-scaled shark eruption
    g.teleport(foe, c.posOf(g, p).add(.{ .x = 950, .y = 0 }));
    const foe_hp2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.40);
    var saw_r_proj = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).vfx_slot == 3) {
        saw_r_proj = true;
    };
    try std.testing.expect(saw_r_proj);

    c.runSim(g, 0.85);
    var saw_r_field = false;
    for (g.fields.list) |fld| if (fld.kind == .ground_zone and fld.slot == 3) {
        saw_r_field = true;
    };
    try std.testing.expect(saw_r_field);

    c.runSim(g, 2.1);
    const far_dmg = foe_hp2 - g.w.get(foe, .health).?.hp;
    try std.testing.expect(far_dmg > 200);
    var has_r_field_after = false;
    for (g.fields.list) |fld| if (fld.kind == .ground_zone and fld.slot == 3) {
        has_r_field_after = true;
    };
    try std.testing.expect(!has_r_field_after);
}

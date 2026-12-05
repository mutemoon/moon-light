//! Varus — poke and blight marksman with Living Vengeance AS passive, chargeable Q, Blighted Quiver pops, E grievous zone, and spreading R root.
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_dur: f32 = 5.0;
const blight_dur: f32 = 6.0;
const blight_cap: u8 = 3;
const q_min_range: f32 = 895.0;
const q_max_range: f32 = 1595.0;
const q_charge_time: f32 = 1.25;
const q_max_hold: f32 = 1.60;
const q_proj_speed: f32 = 1900.0;
const q_proj_width: f32 = 70.0;
const w_active_dur: f32 = 6.0;
const e_zone_radius: f32 = 280.0;
const e_zone_dur: f32 = 4.0;
const r_bolt_speed: f32 = 1500.0;
const r_bolt_width: f32 = 90.0;
const r_spread_radius: f32 = 550.0;
const r_root_dur: f32 = 2.0;

pub const def: data.HeroDef = .{
    .name = "Varus",
    .title = "The Arrow of Retribution",
    .role = "射手 / 炮手",
    .lore = "背负暗裔弓矢的复仇射手，以枯萎印记层层侵蚀敌人，再用蓄力穿刺箭与腐败锁链将其贯穿禁锢。",
    .passive = .{ "复仇渴望", "击杀单位获得持续5秒的攻速加成（参与击杀英雄翻三倍），并随攻速获得额外攻击力与法强。" },
    .base = .{
        .hp = 600,
        .mp = 360,
        .hp_regen = 3.7,
        .mp_regen = 8.0,
        .ad = 59,
        .armor = 27,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 330,
        .range = 575,
    },
    .per = .{
        .hp = 105,
        .mp = 40,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 3.4,
        .armor = 4.6,
        .mr = 1.3,
        .as_pct = 0.035,
    },
    .projectile_speed = 2200,
    .visual_base = .ash,
    .abilities = .{
        .{
            .name = "穿刺之箭",
            .desc = "蓄力提升射程与伤害至1.6倍，再次施放射出穿透箭；引爆枯萎印记时返还基础技能冷却。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 16,
            .cd_per = 1,
            .mana = 50,
            .dmg = 55,
            .dmg_per = 42.5,
            .dtype = .physical,
            .range = q_max_range,
            .radius = q_proj_width,
            .speed = q_proj_speed,
            .pierce = true,
        },
        .{
            .name = "枯萎箭袋",
            .desc = "被动：普攻造成额外魔法伤害并叠加最多3层枯萎，被技能引爆造成最大生命值魔法伤害。主动：强化下一发穿刺之箭附带已损失生命值魔法处决。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 36,
            .cd_per = 3,
            .mana = 0,
            .buff_dur = w_active_dur,
        },
        .{
            .name = "箭雨",
            .desc = "向目标区域降下箭雨造成物理伤害，留下持续4秒的减速与40%重伤区域。",
            .kind = .special,
            .style = .zone_phys,
            .cd = 18,
            .cd_per = 2,
            .mana = 90,
            .dmg = 60,
            .dmg_per = 30,
            .dtype = .physical,
            .range = 925,
            .radius = e_zone_radius,
            .windup = 0.24,
            .recover = 0.1,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = 1.0,
        },
        .{
            .name = "腐败锁链",
            .desc = "射出腐败锁链禁锢首个命中的敌方英雄2秒并叠加枯萎，随后向周围敌方英雄蔓延禁锢与伤害。",
            .kind = .special,
            .style = .ult_control,
            .cd = 100,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 1.0,
            .dtype = .magic,
            .range = 1370,
            .radius = r_bolt_width,
            .speed = r_bolt_speed,
            .windup = 0.24,
            .recover = 0.1,
            .cc = .root,
            .cc_dur = r_root_dur,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .eclipse, .bastionbreaker },
};

fn bonusAdOf(h: *const comp.Hero, st: data.Stats) f32 {
    const hd = data.hero(h.kind);
    const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn addBlight(g: *Game, h: *comp.Hero, target: Entity) void {
    if (g.aliveUnit(target) == null) return;
    const d = c.dyn(h);
    var empty_slot: ?usize = null;
    var oldest_slot: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[i].eql(target) and d.u[i] > 0) {
            d.u[i] = @min(blight_cap, d.u[i] + 1);
            d.f[i] = blight_dur;
            return;
        }
        if (d.u[i] == 0 or d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            if (empty_slot == null) empty_slot = i;
        } else if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            oldest_slot = i;
        }
    }
    const idx = empty_slot orelse oldest_slot;
    d.ent[idx] = target;
    d.u[idx] = 1;
    d.f[idx] = blight_dur;
}

fn popBlight(g: *Game, src: Entity, h: *comp.Hero, dst: Entity, tu: *const comp.Unit) void {
    const d = c.dyn(h);
    var stacks: u8 = 0;
    for (0..3) |i| {
        if (d.ent[i].eql(dst) and d.f[i] > 0 and d.u[i] > 0) {
            stacks = d.u[i];
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            break;
        }
    }
    if (stacks == 0 or h.rank[1] == 0) return;

    const st = g.w.get(src, .stats).?;
    const dhp = g.w.get(dst, .health) orelse return;
    const w_idx = c.rankIdx(h.rank[1], 5);
    const pct_per_stack = 0.03 + 0.01125 * @as(f32, @floatFromInt(w_idx)) + 0.00015 * st.ap;
    var pop_dmg = dhp.max * pct_per_stack * @as(f32, @floatFromInt(stacks));
    if (tu.kind != .hero) pop_dmg = @min(pop_dmg, 120.0 * @as(f32, @floatFromInt(stacks)));

    if (pop_dmg > 0) {
        g.hit(.{ .src = src, .dst = dst, .amount = pop_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_magic });
    }
    const refund_frac = 0.12 * @as(f32, @floatFromInt(stacks));
    for (0..3) |s| {
        h.cd[s] = @max(0.0, h.cd[s] - h.cd_max[s] * refund_frac);
    }
}

fn fireQ(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2, charge_in: f32) void {
    const charge = std.math.clamp(charge_in, 0.0, 1.0);
    const st = g.w.get(e, .stats).?;
    const r_idx = c.rankIdx(h.rank[0], 5);
    const mult = 1.0 + 0.6 * charge;
    const base_dmg = 55.0 + 42.5 * @as(f32, @floatFromInt(r_idx)) + 0.95 * bonusAdOf(h, st.*);
    const dmg = base_dmg * mult;
    const range = q_min_range + (q_max_range - q_min_range) * charge;
    const qa = &data.hero(h.kind).abilities[0];
    const p = c.posOf(g, e);
    if (g.w.get(e, .pos)) |pos| pos.face = c.dirTo(p, cursor).angle();
    _ = c.fireBolt(g, e, cursor, qa, dmg, q_proj_speed, range, q_proj_width, true);

    const d = c.dyn(h);
    if (d.u[4] != 0 and d.f[7] > 0) {
        d.u[4] = 0;
        d.f[7] = 0;
        const w_idx = c.rankIdx(@max(1, h.rank[1]), 5);
        const exec_base = 0.06 + 0.02 * @as(f32, @floatFromInt(w_idx));
        d.f[8] = exec_base * (1.0 + 0.5 * charge);
        d.f[9] = 0.95;
    }
    g.emit(.{ .release = .{ .src = e, .slot = 0, .p = p, .dir = c.dirTo(p, cursor).angle(), .a = qa } });
}

fn tickBlight(g: *Game, h: *comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.u[i] == 0 or d.f[i] <= 0) continue;
        if (g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            continue;
        }
        d.f[i] -= c.dt;
        if (d.f[i] <= 0) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
        }
    }
}

fn tickEZone(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[10] <= 0) return;
    d.f[10] = @max(0.0, d.f[10] - c.dt);
    d.f[11] -= c.dt;
    if (d.f[11] <= 0) {
        d.f[11] += 0.25;
        const r_idx = c.rankIdx(@max(1, d.u[6]), 5);
        const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
        const team = c.teamOf(g, e);
        const targets = c.effect.queryCircle(g, e, team, d.pt[0], e_zone_radius, .{});
        for (targets.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.35, slow_amt);
            if (g.w.get(dst, .buffs)) |b| b.add(.{ .kind = .grievous, .value = 0.40, .time = 0.5, .src = e });
        }
    }
    if (d.f[10] <= 0) d.f[11] = 0;
}

fn tickUlt(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const ra = &data.hero(h.kind).abilities[3];
    const team = c.teamOf(g, e);
    if (d.u[3] == 1) {
        const from = d.pt[1];
        const step = @min(r_bolt_speed * c.dt, d.f[3]);
        const to = from.add(d.pt[2].mul(step));
        if (g.fields.checkProjectile(team, from, to, r_bolt_width)) |hit| {
            if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                d.u[3] = 0;
                d.f[3] = 0;
                return;
            }
        }
        d.pt[1] = to;
        d.f[3] -= step;

        const hits = c.effect.queryCircle(g, e, team, to, r_bolt_width, .{ .heroes_only = true });
        if (hits.len > 0) {
            const primary = hits.slice()[0];
            const ppos = c.posOf(g, primary);
            g.hit(.{ .src = e, .dst = primary, .amount = d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
            _ = c.effect.applyCc(g, e, primary, .root, r_root_dur, 0);
            d.u[3] = 2;
            d.ent[3] = primary;
            d.f[3] = r_root_dur;
            d.u[5] = 3;
            g.emit(.{ .area = .{ .p = ppos, .dir = 0, .radius = r_spread_radius, .a = ra, .src = e } });
            return;
        }
        if (d.f[3] <= 0) {
            d.u[3] = 0;
            d.f[3] = 0;
        }
    } else if (d.u[3] == 2) {
        const primary = d.ent[3];
        if (g.aliveUnit(primary) == null) {
            d.u[3] = 0;
            d.ent[3] = .none;
            d.f[3] = 0;
            d.u[5] = 0;
            return;
        }
        d.f[3] -= c.dt;
        while (d.u[5] > 0 and d.f[3] <= @as(f32, @floatFromInt(d.u[5])) * 0.5 + 0.001) {
            addBlight(g, h, primary);
            d.u[5] -= 1;
        }
        if (d.f[3] <= 0) {
            const anchor = c.posOf(g, primary);
            const spread = c.effect.queryCircle(g, e, team, anchor, r_spread_radius, .{ .heroes_only = true, .exclude = primary });
            for (spread.slice()) |other| {
                g.hit(.{ .src = e, .dst = other, .amount = d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
                _ = c.effect.applyCc(g, e, other, .root, r_root_dur, 0);
                for (0..3) |_| addBlight(g, h, other);
                g.fx(c.posOf(g, other), .{ .kind = .ring, .dur = 0.4, .radius = 110, .color = ra.color });
            }
            d.u[3] = 0;
            d.ent[3] = .none;
            d.f[3] = 0;
            d.u[5] = 0;
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    tickBlight(g, h);
    tickEZone(g, e, h);
    tickUlt(g, e, h);
    const d = c.dyn(h);
    if (d.f[5] > 0) {
        d.f[5] = @max(0.0, d.f[5] - c.dt);
        if (d.f[5] <= 0) d.f[6] = 0;
    }
    if (d.f[7] > 0) {
        d.f[7] = @max(0.0, d.f[7] - c.dt);
        if (d.f[7] <= 0) d.u[4] = 0;
    }
    if (d.f[9] > 0) {
        d.f[9] = @max(0.0, d.f[9] - c.dt);
        if (d.f[9] <= 0) d.f[8] = 0;
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[5] > 0 and d.f[6] > 0) {
        s.as_pct += d.f[6];
        const bonus_as = @max(0.0, s.as_pct);
        s.ad += bonus_as * 20.0;
        s.ap += bonus_as * 30.0;
    }
    if (d.channel.active and d.channel.slot == 0) {
        s.ms *= 0.80;
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 0) {
        const r = c.rankIdx(h.rank[0], 5);
        return 50.0 + 5.0 * @as(f32, @floatFromInt(r));
    }
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 0) {
        h.kit.dyn.channel.cursor = p;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (!d.channel.active or d.channel.slot != 0) return false;
    if (slot == 0) {
        const elapsed = d.channel.dur - d.channel.t;
        const charge = std.math.clamp(elapsed / q_charge_time, 0.0, 1.0);
        d.channel = .{};
        fireQ(g, e, h, cursor, charge);
        return true;
    }
    if (slot == 1 and c.abilities.ready(h, 1)) {
        const st = g.w.get(e, .stats).?.*;
        const wa = &data.hero(h.kind).abilities[1];
        h.cd[1] = wa.cooldown(h.rank[1], st);
        h.cd_max[1] = h.cd[1];
        d.u[4] = 1;
        d.f[7] = w_active_dur;
        return true;
    }
    return false;
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot == 0) fireQ(g, e, h, cursor, 1.0);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or tu.kind.structure()) return;
    const d = c.dyn(h);
    if (flags.basic) {
        if (h.rank[1] > 0) {
            const st = g.w.get(src, .stats).?;
            const w_idx = c.rankIdx(h.rank[1], 5);
            const on_hit = 7.0 + 7.0 * @as(f32, @floatFromInt(w_idx)) + 0.35 * st.ap;
            g.hit(.{ .src = src, .dst = dst, .amount = on_hit, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
            addBlight(g, h, dst);
        }
        return;
    }
    if (flags.ability) {
        popBlight(g, src, h, dst, tu);
        if (d.f[9] > 0 and d.f[8] > 0) {
            if (g.w.get(dst, .health)) |dhp| {
                const missing = @max(0.0, dhp.max - dhp.hp);
                var exec_dmg = missing * d.f[8];
                if (tu.kind != .hero) exec_dmg = @min(exec_dmg, 300.0);
                if (exec_dmg > 0) {
                    g.hit(.{ .src = src, .dst = dst, .amount = exec_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_magic });
                }
            }
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    if (victim_kind == .hero) return;
    const d = c.dyn(kh);
    const base_as = c.effect.levelLerp(kh.level, 0.10, 0.20);
    if (d.f[5] <= 0 or base_as >= d.f[6]) {
        d.f[6] = base_as;
    }
    d.f[5] = passive_dur;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    d.f[6] = 3.0 * c.effect.levelLerp(h.level, 0.10, 0.20);
    d.f[5] = passive_dur;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    switch (ctx.spell.origin_slot) {
        0 => c.startChannel(h, 0, q_max_hold, ctx.cursor, .none, true),
        1 => {
            d.u[4] = 1;
            d.f[7] = w_active_dur;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 140, .a = a, .src = e } });
        },
        2 => {
            const rank = std.math.clamp(ctx.spell.rank, 1, 5);
            const r_idx = c.rankIdx(rank, 5);
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), a.range);
            const center = g.nav.snap(pos.add(c.dirTo(pos, ctx.cursor).mul(dist)));
            const dmg = 60.0 + 30.0 * @as(f32, @floatFromInt(r_idx)) + 0.90 * bonusAdOf(h, ctx.stats);
            const slow_amt: f32 = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
            const targets = c.effect.queryCircle(g, e, team, center, a.radius, .{});
            for (targets.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                _ = c.effect.applyCc(g, e, dst, .slow, 1.0, slow_amt);
                if (g.w.get(dst, .buffs)) |b| b.add(.{ .kind = .grievous, .value = 0.40, .time = 1.5, .src = e });
            }
            d.pt[0] = center;
            d.f[10] = e_zone_dur;
            d.f[11] = 0.25;
            d.u[6] = rank;
            _ = g.fields.spawnGroundZone(e, team, center, a.radius, e_zone_dur, 0.5, 0, .physical);
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = a.radius, .a = a, .src = e } });
        },
        3 => {
            const r_idx = c.rankIdx(ctx.spell.rank, 3);
            const dir = c.dirTo(pos, ctx.cursor);
            d.u[3] = 1;
            d.u[7] = std.math.clamp(ctx.spell.rank, 1, 3);
            d.pt[1] = pos.add(dir.mul(40.0));
            d.pt[2] = dir;
            d.f[3] = a.range;
            d.f[4] = 150.0 + 100.0 * @as(f32, @floatFromInt(r_idx)) + ctx.stats.ap;
            g.fx(pos, .{ .kind = .arrow, .dur = 0.6, .radius = r_bolt_width, .color = a.color, .dir = dir.angle(), .to = pos.add(dir.mul(a.range)) });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    const d = c.dynConst(h);
    if (d.channel.active and d.channel.slot == 0) {
        if (slot == 0 and d.channel.dur - d.channel.t >= 0.9) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            return true;
        }
        return false;
    }
    switch (slot) {
        0 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= q_max_range * 0.85 and ehp.hp < ehp.max * 0.75) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        2 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        3 => if (dist <= a.range * 0.85) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "varus kit" {
    if (@hasField(data.HeroKind, "varus")) {
        const g = try c.testDuel(@field(data.HeroKind, "varus"));
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        const ally_foe2 = g.heroes[1][1];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        while (g.w.get(ally_foe2, .hero).?.level < 18) g.giveXp(ally_foe2, 1000);
        g.teleport(foe, .{ .x = 6750, .y = 7000 });
        g.teleport(ally_foe2, .{ .x = 7000, .y = 7000 });
        g.tick();

        const hp0 = g.w.get(foe, .health).?.hp;
        const as0 = g.w.get(p, .stats).?.as_pct;

        // P Living Vengeance: killing a minion grants AS buff
        const creep = g.w.spawnWith(.{
            .pos = comp.Position{ .p = .{ .x = 6600, .y = 7000 }, .prev = .{ .x = 6600, .y = 7000 } },
            .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
            .health = comp.Health{ .hp = 10, .max = 500 },
            .stats = data.Stats{ .hp = 500 },
        });
        g.command(p, .{ .attack = creep });
        c.runSim(g, 0.5);
        try std.testing.expect(g.w.get(p, .stats).?.as_pct > as0);

        // W Blight stacks from basic attacks -> Q channel + recast pops Blight and pierces both targets
        g.command(p, .{ .attack = foe });
        c.runSim(g, 1.2);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);

        const hp_before_wq = g.w.get(foe, .health).?.hp;
        const hp2_before_wq = g.w.get(ally_foe2, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
        g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
        c.runSim(g, 1.3);
        g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
        c.runSim(g, 0.6);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_wq);
        try std.testing.expect(g.w.get(ally_foe2, .health).?.hp < hp2_before_wq);

        // E Hail of Arrows: physical damage + slow + grievous wounds
        const hp_before_e = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
        c.runSim(g, 0.5);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e);
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.grievous));

        // R Chain of Corruption: roots primary enemy hero 2.0s and spreads to nearby enemy hero
        const hp2_before_r = g.w.get(ally_foe2, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6750, .y = 7000 } } });
        c.runSim(g, 0.8);
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
        c.runSim(g, 2.0);
        try std.testing.expect(g.w.get(ally_foe2, .health).?.hp < hp2_before_r);
    }
}

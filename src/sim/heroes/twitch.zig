//! Twitch — stealth marksman with stacking true-damage poison, venom cask, contaminate burst, and piercing ultimate bolts.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const poison_dur: f32 = 6.0;
const poison_cap: u8 = 6;
const poison_tick_interval: f32 = 0.5;
const ambush_fade_dur: f32 = 1.0;
const ambush_as_dur: f32 = 4.0;
const cask_dur: f32 = 3.0;
const cask_radius: f32 = 250.0;
const cask_flight_speed: f32 = 1400.0;
const spray_dur: f32 = 6.0;
const spray_extra_range: f32 = 300.0;
const spray_bolt_range: f32 = 1100.0;
const spray_bolt_width: f32 = 60.0;
const spray_bolt_speed: f32 = 2200.0;

pub const def: data.HeroDef = .{
    .name = "Twitch",
    .title = "The Plague Rat",
    .role = "射手 / 刺客",
    .lore = "潜伏在月境暗巷的疫鼠射手，以淬毒弩矢不断叠加真实伤害并在暗影中展开穿透齐射。",
    .passive = .{ "致命毒液", "普攻与毒瓶为目标叠加最多6层毒液，持续6秒每秒造成1-5(+3%AP)真实伤害。" },
    .base = .{
        .hp = 590,
        .mp = 300,
        .hp_regen = 3.75,
        .mp_regen = 7.25,
        .ad = 59,
        .armor = 27,
        .mr = 30,
        .attack_speed = 0.679,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 98,
        .mp = 40,
        .hp_regen = 0.6,
        .mp_regen = 0.45,
        .ad = 3.1,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.0338,
    },
    .projectile_speed = 2200,
    .visual_base = .ash,
    .abilities = .{
        .{
            .name = "埋伏",
            .desc = "1秒延迟后进入伪装并获得移速加成，破隐后获得持续4秒的攻速加成；参与击杀英雄重置冷却。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 16,
            .mana = 40,
            .range = 500,
            .buff_dur = 10,
        },
        .{
            .name = "毒瓶",
            .desc = "向目标区域投掷毒瓶，留下持续3秒的减速毒雾并每秒叠加1层致命毒液。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 13,
            .cd_per = 1,
            .mana = 70,
            .dtype = .magic,
            .range = 950,
            .radius = cask_radius,
            .windup = 0.24,
            .recover = 0.1,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = 1.0,
        },
        .{
            .name = "污染",
            .desc = "引爆周围中毒敌人身上的毒液层数，造成基础物理伤害与每层额外物理和法术伤害。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 12,
            .cd_per = 1,
            .mana = 50,
            .dmg = 20,
            .dmg_per = 10,
            .dtype = .physical,
            .range = 1200,
            .radius = 1200,
            .windup = 0.24,
            .recover = 0.1,
        },
        .{
            .name = "火力全开",
            .desc = "获得额外射程与攻击力，持续6秒内普攻变为可穿透多名敌人的长程弩箭。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 90,
            .mana = 100,
            .range = 1100,
            .buff_dur = spray_dur,
        },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .bloodthirster, .bastionbreaker },
};

fn clearPoisonMark(g: *Game, src: Entity, target: Entity) void {
    const bf = g.w.get(target, .buffs) orelse return;
    var changed = false;
    for (&bf.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value >= 0.5 and x.value <= 6.5) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) bf.settle();
}

fn setPoisonMark(g: *Game, src: Entity, target: Entity, stacks: u8) void {
    clearPoisonMark(g, src, target);
    if (stacks == 0) return;
    if (g.w.get(target, .buffs)) |bf| {
        bf.add(.{ .kind = .stats, .value = @floatFromInt(stacks), .time = poison_dur, .dur = poison_dur, .src = src });
    }
}

fn addPoisonStack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) void {
    if (g.aliveUnit(target) == null) return;
    const d = c.dyn(h);
    var empty_slot: ?usize = null;
    var oldest_slot: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);
    for (0..4) |i| {
        if (d.ent[i].eql(target) and d.u[i] > 0) {
            d.u[i] = @min(poison_cap, d.u[i] + 1);
            d.f[i] = poison_dur;
            setPoisonMark(g, e, target, d.u[i]);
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
    if (!d.ent[idx].isNone() and !d.ent[idx].eql(target) and g.aliveUnit(d.ent[idx]) != null) {
        clearPoisonMark(g, e, d.ent[idx]);
    }
    d.ent[idx] = target;
    d.u[idx] = 1;
    d.f[idx] = poison_dur;
    setPoisonMark(g, e, target, 1);
}

fn poisonStacksOf(h: *const comp.Hero, target: Entity) u8 {
    const d = c.dynConst(h);
    for (0..4) |i| {
        if (d.ent[i].eql(target) and d.f[i] > 0) return d.u[i];
    }
    return 0;
}

fn bonusAdOf(h: *const comp.Hero, st: data.Stats) f32 {
    const hd = data.hero(h.kind);
    const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn enterAsBuff(g: *Game, e: Entity, h: *comp.Hero, d: *c.kits.DynState) void {
    d.u[4] = 0;
    d.f[5] = 0;
    d.f[10] = 0;
    if (d.u[5] > 0) {
        d.f[6] = ambush_as_dur;
        d.u[6] = d.u[5];
        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 160, .a = &data.hero(h.kind).abilities[0], .src = e, .variant = 2 } });
    }
}

fn breakAmbush(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[4] != 2) return;
    if (g.w.get(e, .unit)) |u| u.stealth = .none;
    enterAsBuff(g, e, h, d);
}

fn tickPoison(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?;
    const tier: f32 = @floatFromInt(1 + @min(@as(u8, 4), (h.level -| 1) / 4));
    const per_stack_per_sec = tier + 0.03 * st.ap;

    var has_any = false;
    for (0..4) |i| {
        if (d.u[i] == 0 or d.f[i] <= 0) continue;
        if (g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            continue;
        }
        d.f[i] -= c.dt;
        if (d.f[i] <= 0) {
            clearPoisonMark(g, e, d.ent[i]);
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            continue;
        }
        has_any = true;
    }
    if (!has_any) {
        d.f[4] = 0;
        return;
    }

    d.f[4] += c.dt;
    if (d.f[4] < poison_tick_interval) return;
    d.f[4] -= poison_tick_interval;

    for (0..4) |i| {
        if (d.u[i] == 0 or d.f[i] <= 0) continue;
        const target = d.ent[i];
        if (g.aliveUnit(target) == null or c.kits.realmIsolated(g, e, target)) continue;
        const dmg = per_stack_per_sec * @as(f32, @floatFromInt(d.u[i])) * poison_tick_interval;
        if (dmg > 0) {
            g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .zone_magic });
        }
    }
}

fn tickAmbush(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    if (d.u[4] == 1) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            const r = std.math.clamp(d.u[5], 1, 5);
            d.u[4] = 2;
            d.f[5] = 9.0 + @as(f32, @floatFromInt(r));
            u.stealth = .camouflage;
            u.reveal = 0;
            g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 140, .a = &data.hero(h.kind).abilities[0], .src = e, .variant = 1 } });
        }
    } else if (d.u[4] == 2) {
        if (u.stealth != .camouflage) {
            enterAsBuff(g, e, h, d);
        } else {
            d.f[5] -= c.dt;
            if (d.f[5] <= 0) {
                u.stealth = .none;
                enterAsBuff(g, e, h, d);
            } else {
                const near_foe = !c.nearestHero(g, e, c.posOf(g, e), 600.0).isNone();
                d.f[10] = if (near_foe) 0.30 else 0.10;
            }
        }
    }
    if (d.f[6] > 0) {
        d.f[6] = @max(0.0, d.f[6] - c.dt);
        if (d.f[6] <= 0) d.u[6] = 0;
    }
}

fn tickCask(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    if (d.f[11] > 0) {
        d.f[11] -= c.dt;
        if (d.f[11] <= 0) {
            d.f[11] = 0;
            d.f[7] = cask_dur;
            d.f[8] = 1.0;
            const rank = std.math.clamp(d.u[7], 1, 5);
            const slow_amt: f32 = 0.25 + 0.05 * @as(f32, @floatFromInt(rank));
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, team, d.pt[0], cask_radius, cask_dur, 1.0, 0, .magic)) |fidx| {
                g.fields.list[fidx].slot = 1;
            }
            const targets = c.effect.queryCircle(g, e, team, d.pt[0], cask_radius, .{});
            for (targets.slice()) |dst| {
                addPoisonStack(g, e, h, dst);
                _ = c.effect.applyCc(g, e, dst, .slow, 0.5, slow_amt);
            }
            const wa = &data.hero(h.kind).abilities[1];
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = cask_radius, .a = wa, .src = e } });
        }
    }
    if (d.f[7] <= 0) return;
    d.f[7] -= c.dt;
    const rank = std.math.clamp(d.u[7], 1, 5);
    const slow_amt: f32 = 0.25 + 0.05 * @as(f32, @floatFromInt(rank));
    const targets = c.effect.queryCircle(g, e, team, d.pt[0], cask_radius, .{});
    for (targets.slice()) |dst| {
        _ = c.effect.applyCc(g, e, dst, .slow, 0.35, slow_amt);
    }
    d.f[8] -= c.dt;
    if (d.f[8] <= 0) {
        d.f[8] += 1.0;
        for (targets.slice()) |dst| addPoisonStack(g, e, h, dst);
    }
    if (d.f[7] <= 0) {
        d.f[7] = 0;
        d.f[8] = 0;
        d.u[7] = 0;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    tickPoison(g, e, h);
    tickAmbush(g, e, h);
    tickCask(g, e, h);
    const d = c.dyn(h);
    if (d.f[9] > 0) d.f[9] = @max(0.0, d.f[9] - c.dt);
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[4] == 2 and d.f[10] > 0) s.ms *= (1.0 + d.f[10]);
    if (d.f[6] > 0 and d.u[6] > 0) {
        const r = std.math.clamp(d.u[6], 1, 5);
        s.as_pct += 0.35 + 0.05 * @as(f32, @floatFromInt(r));
    }
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (c.dynConst(h).f[9] > 0) spray_extra_range else 0.0;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 2) {
        const r = c.rankIdx(h.rank[2], 5);
        return 50.0 + 10.0 * @as(f32, @floatFromInt(r));
    }
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    // Casting W or E breaks Ambush stealth and starts the attack-speed buff; R preserves stealth.
    if (slot == 1 or slot == 2) breakAmbush(g, e, h);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.f[9] > 0) {
        const my_pos = c.posOf(g, e);
        const tgt_pos = c.posOf(g, target);
        const dir = c.dirTo(my_pos, tgt_pos);
        const st = g.w.get(e, .stats).?;
        const crit_roll = st.crit > 0 and g.prng.random().float(f32) < st.crit;
        const bolt_dmg = if (crit_roll) st.ad * (1.75 + st.crit_dmg) else st.ad;
        const ra = &data.hero(h.kind).abilities[3];
        var hits: [12]Entity = @splat(.none);
        hits[0] = target;
        _ = g.w.spawnWith(.{
            .pos = comp.Position{ .p = my_pos, .prev = my_pos, .face = dir.angle() },
            .proj = comp.Projectile{
                .src = e,
                .team = c.teamOf(g, e),
                .speed = spray_bolt_speed,
                .dmg = bolt_dmg,
                .dtype = .physical,
                .flags = .{ .basic = true, .crit = crit_roll },
                .mode = .linear,
                .dir = dir,
                .left = spray_bolt_range,
                .max_range = spray_bolt_range,
                .width = spray_bolt_width,
                .pierce = true,
                .hits = hits,
                .nhits = 1,
                .ability = ra,
                .vfx_slot = 3,
                .hit_style = .ult_burst,
                .color = style.vfx_pal.venom,
                .size = 26,
                .origin_src = e,
                .start_p = my_pos,
            },
        });
        g.emit(.{ .area = .{ .p = my_pos, .dir = dir.angle(), .radius = 120, .a = ra, .src = e, .variant = 1 } });
        return .{ .hit_style = .ult_burst, .vfx_slot = 3 };
    }
    return .{};
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or tu.kind.structure()) return;
    if (flags.basic) addPoisonStack(g, src, h, dst);
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    if (g.w.get(killer, .hero)) |h| h.cd[0] = 0;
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
        0 => {
            const rank = std.math.clamp(ctx.spell.rank, 1, 5);
            d.u[4] = 1;
            d.f[5] = ambush_fade_dur;
            d.u[5] = rank;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 160, .a = a, .src = e, .variant = 0 } });
        },
        1 => {
            const rank = std.math.clamp(ctx.spell.rank, 1, 5);
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), a.range);
            const center = g.nav.snap(pos.add(c.dirTo(pos, ctx.cursor).mul(dist)));
            const actual_dist = pos.dist(center);
            const flight_t = std.math.clamp(actual_dist / cask_flight_speed, 0.24, 0.56);
            d.pt[0] = center;
            d.f[11] = flight_t;
            d.f[7] = 0;
            d.f[8] = 0;
            d.u[7] = rank;
            g.fx(center, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = a.radius, .team = team, .color = style.vfx_pal.venom });
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = pos,
                .dir = c.dirTo(pos, center),
                .speed = @max(1.0, actual_dist / flight_t),
                .range = @max(1.0, actual_dist),
                .width = 50,
                .dmg = 0,
                .dtype = .magic,
                .ability = a,
                .color = style.vfx_pal.venom,
                .size = 42,
                .blockable = true,
                .reflectable = false,
                .arc_h = 3.1,
                .no_collide = true,
                .vfx_slot = 1,
            });
        },
        2 => {
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const base_dmg: f32 = 20.0 + 10.0 * @as(f32, @floatFromInt(r_idx));
            const per_stack_phys: f32 = 15.0 + 5.0 * @as(f32, @floatFromInt(r_idx)) + 0.35 * bonusAdOf(h, ctx.stats);
            const per_stack_magic: f32 = 0.30 * ctx.stats.ap;
            g.fields.clearSlot(g, e, 2);
            g.emit(.{ .area = .{ .p = pos, .dir = ctx.cursor.sub(pos).angle(), .radius = 120, .a = a, .src = e, .variant = 0 } });
            for (0..4) |i| {
                const stacks = d.u[i];
                if (stacks == 0 or d.f[i] <= 0) continue;
                const dst = d.ent[i];
                if (!g.targetable(dst, team) or c.kits.realmIsolated(g, e, dst)) continue;
                const tu = g.w.get(dst, .unit) orelse continue;
                if (tu.kind.structure()) continue;
                const tp = c.posOf(g, dst);
                if (tp.dist(pos) > a.range + tu.radius) continue;
                const sf: f32 = @floatFromInt(stacks);
                const phys = base_dmg + sf * per_stack_phys;
                g.hit(.{ .src = e, .dst = dst, .amount = phys, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                if (per_stack_magic > 0) {
                    g.hit(.{ .src = e, .dst = dst, .amount = sf * per_stack_magic, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = a.style });
                }
                if (g.fields.spawnTether(e, dst, team, pos, 0, 0.20, 0, .physical)) |tidx| {
                    g.fields.list[tidx].slot = 2;
                    g.fields.list[tidx].resolve_pull = false;
                    g.fields.list[tidx].follow_owner = true;
                }
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 140, .a = a, .src = e, .variant = 1 } });
            }
        },
        3 => {
            const r_idx = c.rankIdx(ctx.spell.rank, 3);
            const bonus_ad: f32 = switch (r_idx) {
                0 => 30.0,
                1 => 45.0,
                else => 60.0,
            };
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .stats, .stats = .{ .ad = bonus_ad }, .time = spray_dur });
            }
            d.f[9] = spray_dur;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 160, .a = a, .src = e, .variant = 0 } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = ehp;
    switch (slot) {
        0 => if (dist < 1100 and dist > st.range and c.dynConst(h).u[4] == 0) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        1 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        2 => {
            const foe = c.nearestEnemy(g, e, p, a.range);
            if (!foe.isNone() and poisonStacksOf(h, foe) >= 4) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
        },
        3 => if (dist <= st.range + spray_extra_range * 0.85) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "twitch kit" {
    if (@hasField(data.HeroKind, "twitch")) {
        const g = try c.testDuel(@field(data.HeroKind, "twitch"));
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.teleport(foe, .{ .x = 6700, .y = 7000 });
        g.tick();

        const hp0 = g.w.get(foe, .health).?.hp;
        const ms0 = g.w.get(p, .stats).?.ms;
        const as0 = g.w.get(p, .stats).?.as_pct;

        // Q Ambush: 1s fade -> camouflage + MS -> break on attack -> 4s AS buff
        g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7000 } } });
        c.runSim(g, 1.1);
        try std.testing.expectEqual(comp.Stealth.camouflage, g.w.get(p, .unit).?.stealth);
        try std.testing.expect(g.w.get(p, .stats).?.ms > ms0);

        g.command(p, .{ .attack = foe });
        c.runSim(g, 0.7);
        try std.testing.expectEqual(comp.Stealth.none, g.w.get(p, .unit).?.stealth);
        try std.testing.expect(g.w.get(p, .stats).?.as_pct > as0);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
        try std.testing.expect(poisonStacksOf(g.w.get(p, .hero).?, foe) >= 1);
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.stats));
        g.command(p, .stop);

        // W Venom Cask: telegraph_ring + arcing flask -> slot 1 ground_zone slow + poison stacks
        g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
        c.runSim(g, 0.30);
        var saw_w_tele = false;
        var fq_w = g.w.query(&.{.fx});
        while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == cask_radius) {
            saw_w_tele = true;
        };
        try std.testing.expect(saw_w_tele);
        var saw_w_arc = false;
        var pq_w = g.w.query(&.{.proj});
        while (pq_w.next()) |pr| if (pr.get(.proj).src.eql(p) and pr.get(.proj).vfx_slot == 1 and pr.get(.proj).arc_h > 0) {
            saw_w_arc = true;
        };
        try std.testing.expect(saw_w_arc);

        c.runSim(g, 1.0);
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
        var saw_w_zone = false;
        for (g.fields.list) |f| {
            if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 1 and f.left > 0) saw_w_zone = true;
        }
        try std.testing.expect(saw_w_zone);

        // E Contaminate: slot 2 non-pull tether + poison stack detonation burst
        const hp_before_e = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
        c.runSim(g, 0.30);
        var saw_e_tether = false;
        for (g.fields.list) |f| {
            if (f.kind == .tether and f.owner.eql(p) and f.slot == 2 and !f.resolve_pull and f.left > 0) saw_e_tether = true;
        }
        try std.testing.expect(saw_e_tether);
        c.runSim(g, 0.25);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e);

        // R Spray and Pray: +300 extraRange + vfx_slot 3 piercing bolt hitting a behind-target minion
        const ad_before_r = g.w.get(p, .stats).?.ad;
        g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6700, .y = 7000 } } });
        g.tick();
        try std.testing.expectEqual(@as(f32, 300.0), extraRange(g.w.get(p, .hero).?));
        try std.testing.expect(g.w.get(p, .stats).?.ad > ad_before_r);

        const behind = g.w.spawnWith(.{
            .pos = comp.Position{ .p = .{ .x = 7100, .y = 7000 }, .prev = .{ .x = 7100, .y = 7000 } },
            .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
            .health = comp.Health{ .hp = 800, .max = 800 },
            .stats = data.Stats{ .hp = 800 },
        });
        g.command(p, .{ .attack = foe });
        c.runSim(g, 0.32);
        var saw_r_bolt = false;
        var pq_r = g.w.query(&.{.proj});
        while (pq_r.next()) |pr| if (pr.get(.proj).src.eql(p) and pr.get(.proj).vfx_slot == 3 and pr.get(.proj).pierce) {
            saw_r_bolt = true;
        };
        try std.testing.expect(saw_r_bolt);
        c.runSim(g, 0.45);
        if (g.w.get(behind, .health)) |bhp| {
            try std.testing.expect(bhp.hp < 800.0);
        }
    }
}

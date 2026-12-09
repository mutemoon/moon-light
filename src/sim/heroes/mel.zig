const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

pub const def: data.HeroDef = .{
    .name = "梅尔",
    .title = "流光映照",
    .role = "法师",
    .lore = "以曜金星辉编织光幕与法印的秘术法师，能反制来袭攻势并以叠加的辉印处决残敌。",
    .passive = .{
        "炽辉叠印",
        "施放技能后最多积攒3层强化光矢，下次普攻附带追踪光矢。技能与光矢为敌人叠加「压迫」印记，累计印记伤害大于目标当前生命与护盾时立即处决。",
    },
    .base = .{
        .hp = 570,
        .mp = 440,
        .hp_regen = 5.5,
        .mp_regen = 8.0,
        .ad = 52,
        .armor = 22,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 98,
        .mp = 40,
        .hp_regen = 0.6,
        .mp_regen = 0.8,
        .ad = 2.8,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1500,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .void_staff, .zhonyas },
    .abilities = .{
        .{
            .name = "璀璨齐射",
            .desc = "向目标区域连续倾泻6至8发耀光箭矢，造成魔法伤害并叠加多层压迫印记。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 10,
            .cd_per = 1,
            .mana = 65,
            .dmg = 16,
            .dmg_per = 6,
            .ap = 0.10,
            .dtype = .magic,
            .range = 950,
            .radius = 220,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "曜金反制",
            .desc = "开启持续1秒的折射光环，将命中的敌方飞行道具以1.4倍威力反弹，并获得30%移速加成。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 28,
            .cd_per = 2.5,
            .mana = 80,
            .range = 140,
            .radius = 140,
            .ms_pct = 0.30,
            .buff_dur = 1.0,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "烈阳缚印",
            .desc = "发射穿刺日炎光球，禁锢核心范围内的敌人，并对外部光环的敌人造成减速与魔法伤害。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 0.65,
            .dtype = .magic,
            .range = 1050,
            .radius = 80,
            .speed = 1100,
            .pierce = true,
            .cc = .root,
            .cc_dur = 1.5,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "金晖蚀灭",
            .desc = "引爆全图所有带有压迫印记的敌人，消耗全部印记并依据层数造成高额魔法伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 110,
            .cd_per = 15,
            .mana = 100,
            .dmg = 120,
            .dmg_per = 75,
            .ap = 0.45,
            .dtype = .magic,
            .range = 20000,
            .radius = 20000,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
};

const mark_dur: f32 = 5.0;
const charge_dur: f32 = 6.0;
const q_volley_interval: f32 = 0.06;
const q_zone_radius: f32 = 220.0;
const e_core_radius: f32 = 80.0;
const e_outer_radius: f32 = 210.0;
const e_slow_dur: f32 = 1.5;
const e_slow_amt: f32 = 0.35;
const w_reflect_radius: f32 = 140.0;
const w_reflect_dur: f32 = 1.0;
const w_reflect_mult: f32 = 1.4;

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);

    for (0..4) |i| {
        if (d.f[i] > 0) {
            d.f[i] = @max(0, d.f[i] - c.dt);
            if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
                d.f[i] = 0;
                d.u[i] = 0;
                d.ent[i] = .none;
            }
        }
    }

    if (d.f[4] > 0) {
        d.f[4] = @max(0, d.f[4] - c.dt);
        if (d.f[4] <= 0) d.u[4] = 0;
    }

    if (d.u[6] > 0) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0) {
            const q_a = &data.hero(h.kind).abilities[0];
            _ = c.circleHit(g, e, d.pt[0], q_zone_radius, q_a, d.f[7], .none, 0, 0, .{});
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = q_zone_radius, .a = q_a, .src = e } });
            d.u[6] -= 1;
            d.f[6] = if (d.u[6] > 0) q_volley_interval else 0;
        }
    }

    if (d.f[8] > 0) {
        d.f[8] = @max(0, d.f[8] - c.dt);
        stepSolarSnareOuterRing(g, e, h, d.f[9]);
    }
}

pub fn onAbilityCast(_: *Game, _: Entity, h: *comp.Hero, _: u8) void {
    const d = c.dyn(h);
    d.u[4] = @min(3, d.u[4] + 1);
    d.f[4] = charge_dur;
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const comp.Hero) bool {
    return c.dynConst(h).u[4] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[4] == 0) return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};

    const charges = d.u[4];
    d.u[4] = 0;
    d.f[4] = 0;

    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const bolt_dmg = c.effect.levelLerp(h.level, 10.0, 25.0) + st.ap * 0.08;
    const hcolor = data.hero(h.kind).color;

    for (0..charges) |i| {
        const fi: f32 = @floatFromInt(i);
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = team,
            .start = pos.add(.{ .x = (fi - 1.0) * 18.0, .y = 0 }),
            .target = target,
            .speed = 1650.0 + fi * 150.0,
            .dmg = bolt_dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .color = hcolor,
            .size = 18,
        });
    }
    return .{ .hit_style = .bolt_magic };
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (dealt <= 0 or !tu.alive or tu.kind.structure() or flags.proc) return;
    if (!flags.ability and !flags.basic) return;

    if (flags.ability) {
        addMark(g, h, dst, tu.kind);
    }

    const stacks = markStacks(h, dst);
    if (stacks == 0) return;

    const hp = g.w.get(dst, .health) orelse return;
    if (hp.hp <= 0) return;

    const ss = if (g.w.get(src, .stats)) |s| s.* else def.base;
    const dst_st = if (g.w.get(dst, .stats)) |s| s.* else data.Stats{};
    const base_exec = c.effect.levelLerp(h.level, 50.0, 120.0) + ss.ap * 0.25;
    const per_stack = c.effect.levelLerp(h.level, 10.0, 28.0) + ss.ap * 0.05;
    const raw_exec = base_exec + @as(f32, @floatFromInt(stacks -| 1)) * per_stack;
    const mr_eff = @max(0.0, dst_st.mr * (1.0 - ss.magic_pen));
    const eff_exec = raw_exec * 100.0 / (100.0 + mr_eff);

    if (hp.hp + hp.shield <= eff_exec) {
        clearMark(h, dst);
        g.hit(.{ .src = src, .dst = dst, .amount = hp.hp + hp.shield + 5.0, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .ult_burst });
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, _: ?Vec2) bool {
    if (slot == 3) return hasAnyMarkedTarget(g, e, h);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), a.range);
            const center = pos.add(delta.norm().mul(dist));
            const bolts: u8 = 6 + (ctx.spell.rank -| 1) / 2;
            d.pt[0] = center;
            d.f[7] = ctx.dmg;
            _ = c.circleHit(g, e, center, q_zone_radius, a, ctx.dmg, .none, 0, 0, .{});
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = q_zone_radius, .a = a, .src = e } });
            d.u[6] = bolts -| 1;
            d.f[6] = if (d.u[6] > 0) q_volley_interval else 0;
        },
        1 => {
            _ = g.fields.spawnReflectField(e, team, pos, w_reflect_radius, w_reflect_dur, w_reflect_mult);
            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .ms, .value = 0.30, .time = w_reflect_dur });
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_reflect_radius, .a = a, .src = e } });
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const rad = if (g.w.get(e, .unit)) |u| u.radius else 0;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = pos.add(dir.mul(rad)),
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = e_core_radius,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .pierce = true,
                .ability = a,
                .color = a.color,
                .size = 50,
            });
            d.f[8] = a.range / a.speed + 0.1;
            d.f[9] = ctx.dmg * 0.45;
        },
        3 => {
            const per_stack = 8.0 + 4.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + ctx.stats.ap * 0.04;
            const list = c.effect.queryCircle(g, e, team, pos, 20000.0, .{});
            for (list.slice()) |dst| {
                detonateTarget(g, e, h, a, dst, ctx.dmg, per_stack);
            }
            for (0..4) |i| {
                const dst = d.ent[i];
                if (!dst.isNone()) detonateTarget(g, e, h, a, dst, ctx.dmg, per_stack);
            }
        },
        else => {},
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const dist = ctx.dist;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        3 => {
            if (hasAnyMarkedTarget(g, e, ctx.h)) {
                var best_stacks: u8 = 0;
                for (0..4) |i| best_stacks = @max(best_stacks, c.dynConst(ctx.h).u[i]);
                if (best_stacks >= 4 or (best_stacks >= 2 and ctx.ehp.hp < ctx.ehp.max * 0.5)) {
                    g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
                    return true;
                }
            }
        },
        1 => {
            if (dist <= 700 and (my_hp.hp < my_hp.max * 0.85 or hasIncomingProjectile(g, e, p))) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
        },
        2 => {
            if (dist <= ctx.a.range * 0.90) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = ctx.tp.add(ctx.vel.mul(0.2)) } });
                return true;
            }
        },
        0 => {
            if (dist <= ctx.a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = ctx.tp.add(ctx.vel.mul(0.15)) } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

fn stepSolarSnareOuterRing(g: *Game, e: Entity, h: *const comp.Hero, outer_dmg: f32) void {
    const team = c.teamOf(g, e);
    const e_a = &data.hero(h.kind).abilities[2];
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e)) continue;
        const pa = proj.ability orelse continue;
        if (pa.style != .bolt_magic or pa.cc != .root) continue;
        const orb_pos = pr.get(.pos).p;
        const ring = c.effect.queryRing(g, e, team, orb_pos, e_core_radius, e_outer_radius, .{});
        for (ring.slice()) |dst| {
            const b = g.w.get(dst, .buffs) orelse continue;
            if (b.has(.root) or b.has(.slow)) continue;
            _ = c.effect.applyCc(g, e, dst, .slow, e_slow_dur, e_slow_amt);
            if (outer_dmg > 0) {
                g.hit(.{ .src = e, .dst = dst, .amount = outer_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = e_a.style });
            }
        }
    }
}

fn detonateTarget(g: *Game, e: Entity, h: *comp.Hero, a: *const data.Ability, dst: Entity, base_dmg: f32, per_stack: f32) void {
    const stacks = markStacks(h, dst);
    if (stacks == 0) return;
    if (g.aliveUnit(dst) == null or c.kits.realmIsolated(g, e, dst)) {
        clearMark(h, dst);
        return;
    }
    clearMark(h, dst);
    const total = base_dmg + per_stack * @as(f32, @floatFromInt(stacks));
    g.hit(.{ .src = e, .dst = dst, .amount = total, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = a.style });
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 160.0, .a = a, .src = e } });
}

fn markStacks(h: *const comp.Hero, dst: Entity) u8 {
    const d = c.dynConst(h);
    for (0..4) |i| {
        if (d.f[i] > 0 and d.ent[i].eql(dst)) return d.u[i];
    }
    return 0;
}

fn clearMark(h: *comp.Hero, dst: Entity) void {
    const d = c.dyn(h);
    for (0..4) |i| {
        if (d.ent[i].eql(dst)) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
        }
    }
}

fn addMark(g: *Game, h: *comp.Hero, dst: Entity, kind: data.UnitKind) void {
    const d = c.dyn(h);
    var free_slot: ?usize = null;
    for (0..4) |i| {
        if (d.f[i] > 0 and d.ent[i].eql(dst)) {
            d.u[i] +|= 1;
            d.f[i] = mark_dur;
            return;
        }
        if ((d.f[i] <= 0 or d.ent[i].isNone() or g.aliveUnit(d.ent[i]) == null) and free_slot == null) {
            free_slot = i;
        }
    }
    if (free_slot) |idx| {
        d.ent[idx] = dst;
        d.u[idx] = 1;
        d.f[idx] = mark_dur;
        return;
    }

    var evict: ?usize = null;
    var best_score: f32 = std.math.floatMax(f32);
    for (0..4) |i| {
        const eu = g.w.get(d.ent[i], .unit);
        const is_hero = if (eu) |u| u.kind == .hero else false;
        if (is_hero and kind != .hero) continue;
        const score = (if (is_hero) @as(f32, 1000.0) else 0.0) + @as(f32, @floatFromInt(d.u[i])) * 10.0 + d.f[i];
        if (score < best_score) {
            best_score = score;
            evict = i;
        }
    }
    if (evict) |idx| {
        d.ent[idx] = dst;
        d.u[idx] = 1;
        d.f[idx] = mark_dur;
    }
}

fn hasAnyMarkedTarget(g: *Game, e: Entity, h: *const comp.Hero) bool {
    const d = c.dynConst(h);
    for (0..4) |i| {
        if (d.f[i] > 0 and d.u[i] > 0 and g.aliveUnit(d.ent[i]) != null and !c.kits.realmIsolated(g, e, d.ent[i])) {
            return true;
        }
    }
    return false;
}

fn hasIncomingProjectile(g: *Game, e: Entity, pos: Vec2) bool {
    const team = c.teamOf(g, e);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |r| {
        const pr = r.get(.proj);
        if (pr.team == team or !pr.reflectable) continue;
        if (r.get(.pos).p.dist(pos) <= 450) return true;
    }
    return false;
}

test "mel kit" {
    const g = try c.testDuel(.mel);
    defer g.destroy();
    const p = g.player;
    const pos = c.posOf(g, p);
    const enemy = g.heroes[1][0];
    g.teleport(enemy, pos.add(.{ .x = 420, .y = 0 }));

    g.command(p, .{ .cast = .{ .slot = 2, .at = pos.add(.{ .x = 420, .y = 0 }) } });
    c.runSim(g, 0.4);
    g.command(p, .{ .cast = .{ .slot = 0, .at = pos.add(.{ .x = 420, .y = 0 }) } });
    c.runSim(g, 0.6);
    g.command(p, .{ .cast = .{ .slot = 1, .at = pos } });
    c.runSim(g, 0.2);

    const h = g.w.get(p, .hero).?;
    try std.testing.expect(c.dynConst(h).u[4] > 0);
    g.command(p, .{ .cast = .{ .slot = 3, .at = pos } });
    c.runSim(g, 0.4);
}

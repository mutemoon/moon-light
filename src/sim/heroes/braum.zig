//! Braum — The Heart of the Freljord: frontline warden with Concussive Blows, ice bolt, ally leap, directional shield, and glacial fissure.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const max_mark_slots = 3;
const stack_duration: f32 = 4.0;
const q_base = [_]f32{ 75, 120, 165, 210, 255 };
const w_flat = [_]f32{ 20, 25, 30, 35, 40 };
const e_dur = [_]f32{ 3.0, 3.25, 3.5, 3.75, 4.0 };
const e_red = [_]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 };
const r_base = [_]f32{ 150, 250, 350 };
const r_slow = [_]f32{ 0.40, 0.50, 0.60 };

pub const def: data.HeroDef = .{
    .name = "布隆",
    .title = "弗雷尔卓德之心",
    .role = "守护辅助",
    .lore = "弗雷尔卓德的巨盾守卫者，以寒冰坚盾迎击飞弹、庇护盟友并震碎大地。",
    .passive = .{ "震荡猛击", "普攻与Q对目标叠加标记，友军普攻可继续叠层，满4层造成魔法伤害并眩晕目标。" },
    .base = .{ .hp = 610, .mp = 311, .hp_regen = 1.7, .mp_regen = 1.4, .armor = 35, .mr = 32, .ad = 55, .attack_speed = 0.644, .ms = 335, .range = 125 },
    .per = .{ .hp = 129.6, .mp = 52.0, .hp_regen = 0.23, .mp_regen = 0.19, .armor = 5.78, .mr = 2.37, .ad = 3.70, .as_pct = 0.035 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .steelcaps, .heartsteel, .thornmail, .jaksho, .spirit_visage },
    .abilities = .{
        .{
            .name = "寒冬之咬",
            .desc = "发射冰块造成附带最大生命值的魔法伤害、高额减速并叠加1层震荡猛击。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 45,
            .dmg = 75,
            .dmg_per = 45,
            .range = 1050,
            .radius = 60,
            .speed = 1700,
            .dtype = .magic,
            .windup = 0.20,
            .cc = .slow,
            .cc_amt = 0.70,
            .cc_dur = 2.0,
        },
        .{
            .name = "挺身而出",
            .desc = "跃向目标友军旁，为双方提供基于布隆双抗的护甲与魔抗加成。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12,
            .cd_per = 1.0,
            .mana = 40,
            .range = 650,
            .radius = 220,
            .speed = 1600,
            .windup = 0.10,
        },
        .{
            .name = "坚不可摧",
            .desc = "举起寒冰巨盾面向目标方向，格挡首枚敌方飞行物并减少后续所受伤害。",
            .kind = .special,
            .style = .wall_field,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 30,
            .range = 400,
            .radius = 160,
            .windup = 0.10,
        },
        .{
            .name = "冰川裂隙",
            .desc = "重击地面击飞直线敌人，并留下持续减速的冰霜裂隙。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.60,
            .range = 1200,
            .radius = 115,
            .dtype = .magic,
            .windup = 0.30,
            .cc = .knockup,
            .cc_dur = 1.2,
        },
    },
};

fn procDmg(level: u8) f32 {
    return c.effect.levelLerp(level, 26.0, 216.0);
}

fn immuneDur(level: u8) f32 {
    return if (level >= 13) 4.0 else if (level >= 7) 6.0 else 8.0;
}

fn findMarkSlot(d: *const c.kits.DynState, target: Entity) ?usize {
    for (0..max_mark_slots) |i| {
        if (d.u[i] != 0 and d.ent[i].eql(target)) return i;
    }
    return null;
}

fn allocMarkSlot(d: *c.kits.DynState, target: Entity) usize {
    if (findMarkSlot(d, target)) |i| return i;
    var best: usize = 0;
    var best_t: f32 = c.std.math.floatMax(f32);
    for (0..max_mark_slots) |i| {
        if (d.u[i] == 0 or d.ent[i].isNone()) {
            d.ent[i] = target;
            d.u[i] = 0;
            d.f[i] = 0;
            d.f[8 + i] = -100;
            return i;
        }
        const score = if (d.u[i] == 255) d.f[i] + 100.0 else d.f[i];
        if (score < best_t) {
            best_t = score;
            best = i;
        }
    }
    d.ent[best] = target;
    d.u[best] = 0;
    d.f[best] = 0;
    d.f[8 + best] = -100;
    return best;
}

fn applyConcussiveStack(g: *Game, src: Entity, h: *comp.Hero, target: Entity) void {
    const tu = g.aliveUnit(target) orelse return;
    if (tu.kind.structure()) return;
    const d = c.dyn(h);
    const slot = allocMarkSlot(d, target);
    if (d.u[slot] == 255) return;

    d.u[slot] += 1;
    if (d.u[slot] >= 4) {
        d.u[slot] = 255;
        d.f[slot] = immuneDur(h.level);
        const stun_dur = c.effect.levelLerp(h.level, 1.25, 1.75);
        g.hit(.{ .src = src, .dst = target, .amount = procDmg(h.level), .dtype = .magic, .flags = .{ .proc = true } });
        _ = c.effect.applyCc(g, src, target, .stun, stun_dur, 0);
    } else {
        d.f[slot] = stack_duration;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);

    // Tick Concussive Blows mark/immunity timers and allow allied hero basic attacks to add stacks.
    for (0..max_mark_slots) |i| {
        if (d.u[i] == 0) continue;
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            d.u[i] = 0;
            d.f[i] = 0;
            d.ent[i] = .none;
            d.f[8 + i] = -100;
            continue;
        }
        if (d.u[i] >= 1 and d.u[i] < 4) {
            if (g.w.get(d.ent[i], .health)) |thp| {
                const src = thp.last_src;
                if (!src.isNone() and !src.eql(e) and thp.last_hit > d.f[8 + i] and g.time - thp.last_hit <= c.dt * 1.5) {
                    if (g.w.get(src, .unit)) |su| if (su.team == my_team and su.kind == .hero) {
                        if (g.w.get(src, .attack)) |sat| if (sat.anim > 0.5) {
                            d.f[8 + i] = thp.last_hit;
                            applyConcussiveStack(g, e, h, d.ent[i]);
                        };
                    };
                }
            }
        }
    }

    // Track Q bolt position for collision disambiguation.
    if (!d.ent[3].isNone()) {
        if (g.w.get(d.ent[3], .pos)) |ppos| {
            d.pt[0] = ppos.p;
        } else {
            d.ent[3] = .none;
        }
    }

    // Tick Unbreakable shield duration.
    if (d.f[4] > 0) {
        d.f[4] = @max(0.0, d.f[4] - c.dt);
    }

    // Apply slowing aura from Braum's Glacial Fissure ground zones.
    d.f[3] += c.dt;
    if (d.f[3] >= 0.25) {
        d.f[3] -= 0.25;
        const slow_amt = if (h.rank[3] > 0) r_slow[c.rankIdx(h.rank[3], 3)] else 0.40;
        for (g.fields.list) |f| {
            if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (u.kind.structure() or !g.targetable(r.e, f.team)) continue;
                if (c.kits.realmIsolated(g, e, r.e)) continue;
                if (r.get(.pos).p.dist(f.p) <= f.radius + u.radius) {
                    _ = c.effect.applyCc(g, e, r.e, .slow, 0.35, slow_amt);
                }
            }
        }
    }
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[4] > 0;
}

pub fn canCastDuringDash(_: *const comp.Hero, slot: u8) bool {
    return slot == 2;
}

pub fn modifyBasicAttack(_: *Game, _: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (findMarkSlot(d, target)) |i| {
        if (d.u[i] == 255 and d.f[i] > 0) {
            return .{ .magic_bonus = procDmg(h.level) * 0.40 };
        }
    }
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    applyConcussiveStack(g, e, h, target);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    const d = c.dyn(h);
    if (!d.ent[3].isNone() and (d.f[7] != g.time or c.posOf(g, dst).dist(d.pt[0]) <= 220)) {
        _ = c.effect.applyCc(g, src, dst, .slow, 2.0, 0.70);
        applyConcussiveStack(g, src, h, dst);
        d.ent[3] = .none;
    }
}

pub fn damageMult(_: *const Game, _: Entity, h: *const comp.Hero, dtype: data.DamageType) f32 {
    const d = c.dynConst(h);
    if (d.f[4] > 0 and dtype != .true_damage) {
        return 1.0 - d.f[6];
    }
    return 1.0;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => { // Q: Winter's Bite
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const base = if (ctx.dmg > 0) ctx.dmg else q_base[idx];
            const total_dmg = base + ctx.stats.hp * 0.025;
            const range = if (a.range > 0) a.range else 1050;
            const speed = if (a.speed > 0) a.speed else 1700;
            const width = if (a.radius > 0) a.radius else 60;
            d.ent[3] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, total_dmg, speed, range, width, false);
            d.pt[0] = my_pos;
        },
        1 => { // W: Stand Behind Me
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const range = if (a.range > 0) a.range else 650;
            var ally = c.nearestAlly(ctx.g, ctx.e, my_team, ctx.cursor, range, true);
            if (ally.isNone() or c.posOf(ctx.g, ally).dist(my_pos) > range + 65) {
                ally = c.nearestAlly(ctx.g, ctx.e, my_team, my_pos, range, true);
            }
            const ally_pos = c.posOf(ctx.g, ally);
            if (!ally.isNone() and !ally.eql(ctx.e)) {
                const enemy = c.nearestEnemy(ctx.g, ctx.e, ally_pos, 1500);
                const dest = if (!enemy.isNone()) blk: {
                    const to_enemy = c.dirTo(ally_pos, c.posOf(ctx.g, enemy));
                    break :blk ally_pos.add(to_enemy.mul(65));
                } else ally_pos;
                _ = c.effect.dashUnit(ctx.g, ctx.e, .{
                    .cursor = dest,
                    .range = range + 100,
                    .speed = if (a.speed > 0) a.speed else 1600,
                    .wall_mode = .cross_if_landable,
                });
            }
            const hd = data.hero(ctx.h.kind);
            const lv_f: f32 = @floatFromInt(ctx.h.level -| 1);
            const bonus_ar = @max(0.0, ctx.stats.armor - (hd.base.armor + hd.per.armor * lv_f));
            const bonus_mr = @max(0.0, ctx.stats.mr - (hd.base.mr + hd.per.mr * lv_f));
            const flat = w_flat[idx];
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{
                    .kind = .stats,
                    .stats = .{ .armor = flat + bonus_ar * 0.36, .mr = flat + bonus_mr * 0.36 },
                    .time = 3.0,
                    .src = ctx.e,
                });
            }
            if (!ally.isNone() and !ally.eql(ctx.e)) {
                if (ctx.g.w.get(ally, .buffs)) |ab| {
                    ab.add(.{
                        .kind = .stats,
                        .stats = .{ .armor = flat + bonus_ar * 0.12, .mr = flat + bonus_mr * 0.12 },
                        .time = 3.0,
                        .src = ctx.e,
                    });
                }
            }
        },
        2 => { // E: Unbreakable
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const dur = e_dur[idx];
            const dir = c.dirTo(my_pos, ctx.cursor);
            d.f[4] = dur;
            d.f[5] = dir.angle();
            d.f[6] = e_red[idx];
            _ = ctx.g.fields.spawnShieldWall(ctx.e, my_team, my_pos, dir.angle(), 160, dur);
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = 0.10, .time = dur, .src = ctx.e });
            }
        },
        3 => { // R: Glacial Fissure
            const idx = c.rankIdx(ctx.spell.rank, 3);
            const dmg = if (ctx.dmg > 0) ctx.dmg else r_base[idx] + ctx.stats.ap * 0.60;
            const range = if (a.range > 0) a.range else 1200;
            const half_w = if (a.radius > 0) a.radius else 115;
            const dir = c.dirTo(my_pos, ctx.cursor);
            const angle = dir.angle();
            const knock_dur = if (a.cc == .knockup and a.cc_dur > 0) a.cc_dur else 1.2;
            d.f[7] = ctx.g.time;
            _ = c.rectHit(ctx.g, ctx.e, my_pos, angle, range, half_w, a, dmg, .knockup, knock_dur, 0);

            // Spawn slowing ice zones along the fissure path.
            const zones = [_]f32{ 240, 540, 840, 1100 };
            for (zones) |dist| {
                if (dist > range) break;
                const zp = my_pos.add(dir.mul(dist));
                _ = ctx.g.fields.spawnGroundZone(ctx.e, my_team, zp, 175, 4.0, 0.25, 0, .magic);
            }
        },
        else => {},
    }
}

test "braum kit" {
    if (@hasField(data.HeroKind, "braum")) {
        const g = try c.testDuel(@field(data.HeroKind, "braum"));
        defer g.destroy();

        const braum = g.player;
        const enemy = g.heroes[1][0];
        while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
        g.tick();
        const bpos = c.posOf(g, braum);
        g.teleport(enemy, bpos.add(.{ .x = 120, .y = 0 }));
        const e_hp = g.w.get(enemy, .health).?;
        const init_hp = e_hp.hp;

        // Q slows and applies 1 Concussive Blows stack.
        g.command(braum, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.4);
        try c.std.testing.expect(e_hp.hp < init_hp);
        try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));

        // 3 more basic attacks reach 4 stacks -> stun + bonus burst, then bonus magic on immunity.
        for (0..3) |_| {
            g.command(braum, .{ .attack = enemy });
            c.runSim(g, 1.15);
        }
        try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.stun));
        const mod = modifyBasicAttack(g, braum, g.w.get(braum, .hero).?, enemy);
        try c.std.testing.expect(mod.magic_bonus > 0);

        // W grants armor/MR buff to Braum (and ally when targeted).
        const ally = g.heroes[0][1];
        g.teleport(ally, bpos.add(.{ .x = 0, .y = 300 }));
        g.command(braum, .{ .cast = .{ .slot = 1, .at = c.posOf(g, ally) } });
        c.runSim(g, 0.1);
        try c.std.testing.expect(g.w.get(braum, .buffs).?.has(.stats));
        try c.std.testing.expect(g.w.get(ally, .buffs).?.has(.stats));

        // E raises shield wall, grants MS + ghost, and reduces incoming damage.
        g.command(braum, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.1);
        const bh = g.w.get(braum, .hero).?;
        try c.std.testing.expect(ghost(bh));
        try c.std.testing.expect(g.w.get(braum, .buffs).?.has(.ms));
        try c.std.testing.expect(damageMult(g, braum, bh, .physical) < 1.0);

        // R knocks up enemy and spawns slowing ground zones.
        g.teleport(enemy, c.posOf(g, braum).add(.{ .x = 300, .y = 0 }));
        g.command(braum, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.45);
        try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.knockup));
        var has_zone = false;
        for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(braum)) {
            has_zone = true;
            break;
        };
        try c.std.testing.expect(has_zone);
    }
}

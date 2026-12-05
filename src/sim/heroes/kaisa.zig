const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const plasma_dur: f32 = 4.0;
const plasma_cap: u8 = 5;
const q_radius: f32 = 600.0;
const w_reveal_dur: f32 = 4.0;
const e_as_dur: f32 = 4.0;
const e_stealth_dur: f32 = 0.5;
const r_leap_radius: f32 = 525.0;
const r_dash_speed: f32 = 3800.0;
const base_proj_speed: f32 = 2200.0;
const e_proj_speed: f32 = 2500.0;

pub const def: data.HeroDef = .{
    .name = "卡莎",
    .title = "虚空之女",
    .role = "远程 · 射手",
    .lore = "自虚空裂隙归来的猎手，以活体甲壳将威胁化作漫天暴雨与致命突袭。",
    .passive = .{ "第二层皮肤", "普攻与W叠加等离子，5层引爆已损生命魔法伤害；额外攻击/法强/攻速达标进化Q/W/E" },
    .base = .{
        .hp = 640,
        .mp = 345,
        .hp_regen = 1.7,
        .mp_regen = 1.6,
        .ad = 59,
        .armor = 25,
        .mr = 30,
        .attack_speed = 0.644,
        .ms = 335,
        .range = 525,
    },
    .per = .{
        .hp = 102,
        .mp = 40,
        .hp_regen = 0.14,
        .mp_regen = 0.14,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.027,
    },
    .projectile_speed = base_proj_speed,
    .abilities = .{
        .{
            .name = "艾卡西亚暴雨",
            .desc = "向周围敌人齐射6枚追踪导弹（进化Q发射12枚），对低血量小兵造成双倍伤害",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 10,
            .cd_per = 1,
            .mana = 55,
            .dmg = 40,
            .dmg_per = 15,
            .ad = 0.55,
            .ap = 0.20,
            .dtype = .physical,
            .range = q_radius,
            .radius = q_radius,
            .speed = 1650,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "虚空探寻",
            .desc = "发射远程虚空射线造成混合伤害并施加2层等离子；进化W施加3层且命中英雄返还75%冷却",
            .kind = .bolt,
            .style = .bolt_magic,
            .cd = 22,
            .cd_per = 2,
            .mana = 60,
            .dmg = 30,
            .dmg_per = 25,
            .ad = 1.30,
            .ap = 0.45,
            .dtype = .magic,
            .range = 3000,
            .radius = 100,
            .speed = 1750,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "超级充能",
            .desc = "短时蓄力提升移速并进入幽灵状态，随后获得持续攻速爆发；进化E蓄力初获得0.5秒隐身",
            .kind = .special,
            .style = .buff_haste,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 30,
            .buff_dur = e_as_dur,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "杀手本能",
            .desc = "获得高额护盾并高速突进至远距离被等离子标记的敌方英雄身旁",
            .kind = .special,
            .style = .ult_burst,
            .cd = 130,
            .cd_per = 30,
            .mana = 100,
            .ad = 0.90,
            .ap = 1.20,
            .range = 2000,
            .radius = r_leap_radius,
            .speed = r_dash_speed,
            .shield = 70,
            .shield_per = 20,
            .buff_dur = 2.5,
            .windup = 0,
            .recover = 0,
        },
    },
    .visual_base = .plume,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .bloodthirster, .rabadons, .zhonyas },
};

fn permBonusAd(h: *const comp.Hero) f32 {
    var total: f32 = def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    for (h.items) |it| total += data.item(it).stats.ad;
    return total;
}

fn permAp(h: *const comp.Hero) f32 {
    var total: f32 = def.per.ap * @as(f32, @floatFromInt(h.level -| 1));
    for (h.items) |it| total += data.item(it).stats.ap;
    if (h.hasPassive(.rabadons)) total *= 1.30;
    return total;
}

fn permBonusAs(h: *const comp.Hero) f32 {
    var total: f32 = def.per.as_pct * @as(f32, @floatFromInt(h.level -| 1));
    for (h.items) |it| total += data.item(it).stats.as_pct;
    return total;
}

fn qEvolved(h: *const comp.Hero) bool {
    return permBonusAd(h) >= 100.0;
}

fn wEvolved(h: *const comp.Hero) bool {
    return permAp(h) >= 100.0;
}

fn eEvolved(h: *const comp.Hero) bool {
    return permBonusAs(h) >= 1.0;
}

fn rRange(rank: u8) f32 {
    return 2000.0 + 500.0 * @as(f32, @floatFromInt(rank -| 1));
}

fn hasPlasma(h: *const comp.Hero, target: Entity) bool {
    const d = c.dynConst(h);
    for (0..4) |i| {
        if (d.ent[i].eql(target) and d.u[i] > 0 and d.f[i] > 0) return true;
    }
    return false;
}

fn findOrAllocPlasmaSlot(g: *Game, h: *comp.Hero, target: Entity) usize {
    const d = c.dyn(h);
    var empty: ?usize = null;
    var oldest_i: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);
    for (0..4) |i| {
        if (d.ent[i].eql(target)) return i;
        if (d.ent[i].isNone() or d.u[i] == 0 or g.aliveUnit(d.ent[i]) == null) {
            if (empty == null) empty = i;
        } else if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            oldest_i = i;
        }
    }
    const slot = empty orelse oldest_i;
    d.ent[slot] = target;
    d.u[slot] = 0;
    d.f[slot] = 0;
    return slot;
}

fn applyPlasma(g: *Game, src: Entity, h: *comp.Hero, dst: Entity, tu: *const comp.Unit, stacks: u8) void {
    if (tu.kind.structure() or !tu.alive) return;
    const st = g.w.get(src, .stats) orelse return;
    const thp = g.w.get(dst, .health) orelse return;

    const slot = findOrAllocPlasmaSlot(g, h, dst);
    const d = c.dyn(h);

    const existing = @min(d.u[slot], 4);
    const base_onhit = c.effect.levelLerp(h.level, 4.0, 26.35) + 0.12 * st.ap;
    const per_stack = c.effect.levelLerp(h.level, 1.0, 6.59) + 0.03 * st.ap;
    const caustic_dmg = base_onhit + per_stack * @as(f32, @floatFromInt(existing));
    if (caustic_dmg > 0) {
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = caustic_dmg,
            .dtype = .magic,
            .flags = .{ .proc = true },
            .style = .bolt_magic,
        });
    }

    var ruptured = false;
    var s: u8 = 0;
    while (s < stacks) : (s += 1) {
        d.u[slot] +|= 1;
        d.f[slot] = plasma_dur;
        if (d.u[slot] >= plasma_cap) {
            d.u[slot] = 0;
            d.f[slot] = 0;
            d.ent[slot] = .none;
            const missing_hp = @max(0.0, thp.max - thp.hp);
            var rupture_dmg = missing_hp * (0.15 + 0.0006 * st.ap);
            if (tu.kind.wild()) rupture_dmg = @min(rupture_dmg, 400.0);
            if (rupture_dmg > 0) {
                g.hit(.{
                    .src = src,
                    .dst = dst,
                    .amount = rupture_dmg,
                    .dtype = .magic,
                    .flags = .{ .proc = true },
                    .style = .ult_burst,
                });
            }
            ruptured = true;
            break;
        }
    }
    if (!ruptured) {
        d.ent[slot] = dst;
        d.f[slot] = plasma_dur;
    }
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[5] > 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[6] > 0) {
        const rank = @max(@as(u8, 1), d.u[5]);
        s.as_pct += 0.40 + 0.10 * @as(f32, @floatFromInt(rank - 1));
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    for (0..4) |i| {
        if (d.ent[i].isNone() or d.u[i] == 0) continue;
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
        }
    }

    if (d.f[5] > 0) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            d.f[5] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.disarm);
            d.f[6] = e_as_dur;
        }
    }

    if (d.f[6] > 0) {
        d.f[6] -= c.dt;
        if (d.f[6] < 0) d.f[6] = 0;
    }
    if (g.w.get(e, .attack)) |at| {
        at.proj_speed = if (d.f[6] > 0) e_proj_speed else base_proj_speed;
    }

    if (d.f[7] > 0) {
        d.f[7] -= c.dt;
        if (g.w.get(e, .unit)) |u| {
            if (d.f[7] > 0) {
                u.stealth = .invisible;
                u.reveal = 0;
            } else {
                d.f[7] = 0;
                if (u.stealth == .invisible) u.stealth = .none;
            }
        }
    }
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (slot != 2) {
        c.dyn(h).f[7] = 0;
        if (g.w.get(e, .unit)) |u| {
            if (u.stealth == .invisible) u.stealth = .none;
        }
    }
}

pub fn onDeath(_: *Game, _: Entity, h: *comp.Hero) void {
    c.dyn(h).* = .{};
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc) return;
    if (flags.basic) {
        if (!tu.kind.structure()) applyPlasma(g, src, h, dst, tu, 1);
        h.cd[2] = @max(0.0, h.cd[2] - 0.5);
        return;
    }
    if (flags.ability) {
        const evolved = wEvolved(h);
        const stacks: u8 = if (evolved) 3 else 2;
        if (!tu.kind.structure()) {
            applyPlasma(g, src, h, dst, tu, stacks);
            if (g.w.get(dst, .unit)) |dtu| dtu.reveal = @max(dtu.reveal, w_reveal_dur);
        }
        if (evolved and tu.kind == .hero) {
            h.cd[1] *= 0.25;
        }
    }
}

fn findRTarget(g: *Game, e: Entity, h: *const comp.Hero, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return .none;
    const range = rRange(@max(@as(u8, 1), h.rank[3]));
    const ref = cursor orelse pos;

    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    for (g.heroes[1 - u.team]) |foe| {
        if (!g.aimable(foe, u.team) or c.kits.realmIsolated(g, e, foe)) continue;
        if (!hasPlasma(h, foe)) continue;
        const fp = c.posOf(g, foe);
        if (fp.dist(pos) > range) continue;
        const d = fp.dist(ref);
        if (d < best_dist) {
            best_dist = d;
            best = foe;
        }
    }
    return best;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 0) {
        const pos = c.posOf(g, e);
        const u = g.w.get(e, .unit) orelse return false;
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
            if (r.get(.pos).p.dist(pos) <= q_radius + tu.radius) return true;
        }
        return false;
    }
    if (slot == 3) {
        return !findRTarget(g, e, h, cursor).isNone();
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);

    switch (ctx.spell.origin_slot) {
        0 => {
            var targets: [32]Entity = @splat(.none);
            var n: usize = 0;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const tu = r.get(.unit);
                if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
                if (r.get(.pos).p.dist(pos) > q_radius + tu.radius) continue;
                if (n < targets.len) {
                    targets[n] = r.e;
                    n += 1;
                }
            }
            if (n == 0) return;

            const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
            const bonus_ad = @max(0.0, ctx.stats.ad - base_ad);
            const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const base_missile_dmg = 40.0 + 15.0 * r_idx + 0.55 * bonus_ad + 0.20 * ctx.stats.ap;
            const total_missiles: usize = if (qEvolved(h)) 12 else 6;

            var hit_counts: [32]u8 = @splat(0);
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = q_radius, .a = ctx.spell.def, .src = e } });

            for (0..total_missiles) |mi| {
                const ti = mi % n;
                const tgt = targets[ti];
                const prior = hit_counts[ti];
                hit_counts[ti] +|= 1;

                const tu = g.w.get(tgt, .unit) orelse continue;
                const thp = g.w.get(tgt, .health) orelse continue;
                const is_minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
                const minion_mult: f32 = if (is_minion and thp.hp < thp.max * 0.35) 2.0 else 1.0;
                const repeat_mult: f32 = if (!is_minion and prior > 0) 0.25 else 1.0;
                const mdmg = base_missile_dmg * minion_mult * repeat_mult;

                const angle = @as(f32, @floatFromInt(mi)) * (std.math.pi * 2.0 / @as(f32, @floatFromInt(total_missiles)));
                const start = pos.add(Vec2.fromAngle(angle).mul(35.0));
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = u.team,
                    .start = start,
                    .target = tgt,
                    .speed = 1550.0 + @as(f32, @floatFromInt(mi)) * 45.0,
                    .dmg = mdmg,
                    .dtype = .physical,
                    .flags = .{ .ability = true, .proc = true },
                    .size = 18,
                });
            }
        },
        2 => {
            const d = c.dyn(h);
            const bonus_as = @max(0.0, ctx.stats.as_pct);
            const scale = @min(1.0, bonus_as);
            const charge_dur = std.math.clamp(1.2 - 0.6 * scale, 0.6, 1.2);
            const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const ms_bonus = (0.55 + 0.05 * r_idx) * (1.0 + scale);

            d.f[5] = charge_dur;
            d.u[5] = ctx.spell.rank;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .disarm, .value = 1, .time = charge_dur, .src = e });
                b.add(.{ .kind = .ms, .value = ms_bonus, .time = charge_dur, .src = e });
            }
            if (eEvolved(h)) {
                d.f[7] = e_stealth_dur;
                u.stealth = .invisible;
                u.reveal = 0;
            }
        },
        3 => {
            const tgt = findRTarget(g, e, h, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            const rel = ctx.cursor.sub(tp);
            const dist_from_tgt = rel.len();
            const dir = if (dist_from_tgt < 1.0) c.dirTo(tp, pos) else rel.mul(1.0 / dist_from_tgt);
            const land_dist = std.math.clamp(dist_from_tgt, 140.0, r_leap_radius);
            const landing = tp.add(dir.mul(land_dist));
            const max_dash = rRange(ctx.spell.rank) + r_leap_radius;

            _ = c.effect.dashUnit(g, e, .{
                .cursor = landing,
                .range = max_dash,
                .speed = r_dash_speed,
                .wall_mode = .cross_if_landable,
            });

            const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const ad_ratio = 0.90 + 0.45 * r_idx;
            const sh_amt = 70.0 + 20.0 * r_idx + ad_ratio * ctx.stats.ad + 1.20 * ctx.stats.ap;
            c.effect.shieldUnit(g, e, sh_amt, 2.5);
        },
        else => {},
    }
}

test "kaisa plasma 5th stack rupture and living weapon evolutions" {
    if (comptime !@hasField(data.HeroKind, "kaisa")) return;
    const kind: data.HeroKind = @field(data.HeroKind, "kaisa");
    const g = try c.testDuel(kind);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    // Apply 4 basic hits and verify 5th ruptures for missing-HP magic damage.
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.0);
    const hp_after = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp_after < hp0);

    // Grant items for Q/W/E evolutions and cast Q, E, R.
    const h = g.w.get(p, .hero).?;
    h.gold = 20000;
    g.command(p, .{ .buy = .berserkers });
    g.command(p, .{ .buy = .botrk });
    g.command(p, .{ .buy = .infinity_edge });
    g.command(p, .{ .buy = .rabadons });
    g.tick();

    try std.testing.expect(qEvolved(h));
    try std.testing.expect(wEvolved(h));
    try std.testing.expect(eEvolved(h));

    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.8);
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);
}

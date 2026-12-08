//! Leona — The Radiant Dawn: tanky engage support with Sunlight marks, Q stun, W mitigation/explosion, E blade dash, and R Solar Flare.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const slot_q: u8 = 0;
const slot_w: u8 = 1;
const slot_e: u8 = 2;
const slot_r: u8 = 3;

const idx_q_active: usize = 0;
const idx_q_rank: usize = 1;
const idx_w_active: usize = 2;
const idx_w_rank: usize = 3;
const idx_w_dr_pct: usize = 4;
const idx_e_telegraph: usize = 5;

const idx_e_timer: usize = 0;
const idx_e_dash_fx: usize = 1;
const idx_e_start: usize = 0;
const idx_e_end: usize = 1;

const sunlight_dur: f32 = 2.5;
const q_buff_dur: f32 = 6.0;
const q_stun_dur: f32 = 1.0;
const q_extra_range: f32 = 50.0;

const w_dur: f32 = 3.0;
const w_radius: f32 = 450.0;
const w_base_dr_pct: u8 = 20;
const w_max_dr_pct: u8 = 50;

const e_range: f32 = 900.0;
const e_width: f32 = 70.0;
const e_speed: f32 = 2000.0;
const e_root_dur: f32 = 0.5;
const e_dash_speed: f32 = 2000.0;

const r_delay: f32 = 0.625;
const r_outer_radius: f32 = 325.0;
const r_center_radius: f32 = 135.0;
const r_cc_dur: f32 = 1.75;
const r_slow_amt: f32 = 0.80;

const tag_r_flare: u8 = 12;
const tag_w_shield: u8 = 13;

pub const def: c.data.HeroDef = .{
    .name = "蕾欧娜",
    .title = "黎明之刃",
    .role = "坦克 / 辅助",
    .lore = "烈阳教派的圣殿武士，以日冕之盾与天顶之刃守护黎明并强开战局。",
    .passive = .{ "阳光", "技能命中敌人施加持续 2.5 秒的阳光标记，友军对该目标造成伤害会引爆标记并附加 32–165 魔法伤害。" },
    .base = .{
        .hp = 646,
        .mp = 302,
        .hp_regen = 1.7,
        .mp_regen = 1.2,
        .ad = 60,
        .armor = 47,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 125,
    },
    .per = .{
        .hp = 101,
        .mp = 40,
        .hp_regen = 0.17,
        .mp_regen = 0.16,
        .ad = 3.0,
        .armor = 4.8,
        .mr = 2.05,
        .as_pct = 0.029,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_shield, .merc_treads, .sunfire_aegis, .thornmail, .jaksho, .unending_despair, .spirit_visage },
    .abilities = .{
        .{
            .name = "日蚀",
            .desc = "强化下次普攻，获得 +50 攻击距离、10/35/60/85/110(+30%法强)额外魔法伤害并眩晕目标 1 秒。",
            .kind = .special,
            .style = .brawl_q,
            .cd = 5,
            .mana = 30,
            .dmg = 10,
            .dmg_per = 25,
            .ap = 0.30,
            .dtype = .magic,
            .range = 175,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "日炎",
            .desc = "举盾 3 秒获得随承伤提升至高 50% 的伤害减免与 20/27.5/35/42.5/50(+20%额外双抗)护甲魔抗；结束时对 450 范围内敌人造成 55/85/115/145/175(+40%法强)魔法伤害。",
            .kind = .special,
            .style = .brawl_w,
            .cd = 14,
            .cd_per = 1,
            .mana = 60,
            .dmg = 55,
            .dmg_per = 30,
            .ap = 0.40,
            .dtype = .magic,
            .range = w_radius,
            .radius = w_radius,
            .windup = 0.1,
            .recover = 0.1,
        },
        .{
            .name = "天顶之刃",
            .desc = "向目标方向投射 900 码剑刃造成 50/90/130/170/210(+40%法强)魔法伤害；命中敌方英雄时冲向该英雄并将其定身 0.5 秒。",
            .kind = .special,
            .style = .brawl_e,
            .cd = 12,
            .cd_per = 1.5,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 40,
            .ap = 0.40,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "太阳风暴",
            .desc = "在目标位置召唤太阳风暴，0.625 秒后落下造成 150/225/300(+80%法强)魔法伤害；中心命中眩晕 1.75 秒，外圈减速 80% 持续 1.75 秒。",
            .kind = .special,
            .style = .brawl_r,
            .cd = 90,
            .cd_per = 15,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 75,
            .ap = 0.80,
            .dtype = .magic,
            .range = 1200,
            .radius = r_outer_radius,
            .windup = 0.25,
            .recover = 0.1,
        },
    },
};

fn hasSelfMarker(g: *const Game, e: Entity) bool {
    const b = g.w.get(e, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.src.eql(e) and x.time > 0) return true;
    }
    return false;
}

fn findSunlightBuff(b: *c.comp.Buffs, src: Entity) ?*c.comp.Buff {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.time > 0) return x;
    }
    return null;
}

fn applySunlight(g: *Game, src: Entity, dst: Entity) void {
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure() or u.team == c.teamOf(g, src)) return;
    const b = g.w.get(dst, .buffs) orelse return;
    if (findSunlightBuff(b, src)) |existing| {
        existing.time = sunlight_dur;
    } else {
        b.add(.{ .kind = .stats, .time = sunlight_dur, .src = src });
    }
}

fn qBonusDamage(g: *const Game, e: Entity, h: *const c.comp.Hero) f32 {
    const rank = @max(@as(u8, 1), h.kit.dyn.u[idx_q_rank]);
    const ap: f32 = if (g.w.get(e, .stats)) |st| st.ap else 0;
    return 10.0 + 25.0 * @as(f32, @floatFromInt(rank - 1)) + 0.30 * ap;
}

fn wExplosionDamage(g: *const Game, e: Entity, h: *const c.comp.Hero) f32 {
    const rank = @max(@as(u8, 1), h.kit.dyn.u[idx_w_rank]);
    const ap: f32 = if (g.w.get(e, .stats)) |st| st.ap else 0;
    return 55.0 + 30.0 * @as(f32, @floatFromInt(rank - 1)) + 0.40 * ap;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    const r: f32 = @floatFromInt(sp.rank -| 1);
    return switch (slot) {
        slot_q => 30.0 + 5.0 * r,
        slot_e => 40.0 + 5.0 * r,
        else => sp.def.mana,
    };
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.kit.dyn.u[idx_q_active] != 0) q_extra_range else 0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    if (h.kit.dyn.u[idx_q_active] == 0) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    return b.has(.empower);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (!empoweredAttack(g, e, h)) return .{};
    return .{
        .magic_bonus = qBonusDamage(g, e, h),
        .hit_style = .brawl_q,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.u[idx_q_active] == 0) return;
    h.kit.dyn.u[idx_q_active] = 0;
    if (g.w.get(e, .buffs)) |b| b.remove(.empower);
    if (g.aliveUnit(target)) |tu| {
        if (!tu.kind.structure()) {
            _ = c.effect.applyCc(g, e, target, .stun, q_stun_dur, 0);
            applySunlight(g, e, target);
            const tp = c.posOf(g, target);
            const dir_ang = c.dirTo(c.posOf(g, e), tp).angle();
            g.emit(.{ .area = .{ .p = tp, .dir = dir_ang, .radius = 150, .a = &def.abilities[slot_q], .src = e } });
        }
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.kit.dyn.u[idx_w_active] == 0) return;
    const rank = @max(@as(u8, 1), h.kit.dyn.u[idx_w_rank]);
    const lv_f: f32 = @floatFromInt(h.level -| 1);
    const base_armor = def.base.armor + def.per.armor * lv_f;
    const base_mr = def.base.mr + def.per.mr * lv_f;
    const bonus_armor = @max(0.0, s.armor - base_armor);
    const bonus_mr = @max(0.0, s.mr - base_mr);
    const flat = 20.0 + 7.5 * @as(f32, @floatFromInt(rank - 1));
    s.armor += flat + 0.20 * bonus_armor;
    s.mr += flat + 0.20 * bonus_mr;
}

pub fn damageMult(g: *const Game, dst: Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    _ = g;
    _ = dst;
    if (h.kit.dyn.u[idx_w_active] == 0 or dtype == .true_damage) return 1.0;
    const pct = @min(w_max_dr_pct, h.kit.dyn.u[idx_w_dr_pct]);
    return 1.0 - @as(f32, @floatFromInt(pct)) * 0.01;
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = g;
    _ = e;
    _ = dtype;
    if (h.kit.dyn.u[idx_w_active] == 0 or dealt <= 0 or max_hp <= 0) return;
    const gain_f = dealt / max_hp * 150.0;
    const gain: u8 = @intFromFloat(std.math.clamp(@ceil(gain_f), 1.0, 30.0));
    h.kit.dyn.u[idx_w_dr_pct] = @min(w_max_dr_pct, h.kit.dyn.u[idx_w_dr_pct] +| gain);
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    h.kit.dyn.u[idx_q_active] = 0;
    h.kit.dyn.u[idx_w_active] = 0;
    h.kit.dyn.u[idx_w_dr_pct] = 0;
    h.kit.dyn.u[idx_e_telegraph] = 0;
    h.kit.dyn.f[idx_e_timer] = 0;
    h.kit.dyn.f[idx_e_dash_fx] = 0;
    g.fields.clearSlot(g, e, slot_w);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    applySunlight(g, src, dst);
    if (tu.kind != .hero or h.kit.dyn.f[idx_e_timer] <= 0) return;

    const dst_pos = c.posOf(g, dst);
    if (Vec2.segDist(dst_pos, h.kit.dyn.pt[idx_e_start], h.kit.dyn.pt[idx_e_end]) <= e_width + tu.radius + 30.0) {
        _ = c.effect.applyCc(g, src, dst, .root, e_root_dur, 0);
        _ = c.effect.dashUnit(g, src, .{
            .cursor = dst_pos,
            .range = e_range + 150.0,
            .speed = e_dash_speed,
            .wall_mode = .free,
        });
        const dir_ang = c.dirTo(c.posOf(g, src), dst_pos).angle();
        g.emit(.{ .area = .{ .p = dst_pos, .dir = dir_ang, .radius = 135, .a = &def.abilities[slot_e], .src = src } });
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const team = c.teamOf(g, e);
    const p = c.posOf(g, e);

    switch (ctx.slot) {
        slot_q => {
            h.kit.dyn.u[idx_q_active] = 1;
            h.kit.dyn.u[idx_q_rank] = @max(@as(u8, 1), ctx.spell.rank);
            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .empower, .value = 1, .time = q_buff_dur, .src = e });
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        slot_w => {
            h.kit.dyn.u[idx_w_active] = 1;
            h.kit.dyn.u[idx_w_rank] = @max(@as(u8, 1), ctx.spell.rank);
            h.kit.dyn.u[idx_w_dr_pct] = w_base_dr_pct;
            if (g.w.get(e, .buffs)) |b| {
                if (findSunlightBuff(b, e)) |existing| {
                    existing.time = w_dur;
                } else {
                    b.add(.{ .kind = .stats, .time = w_dur, .src = e });
                }
            }
            g.fields.clearSlot(g, e, slot_w);
            if (g.fields.spawnGroundZone(e, team, p, 145.0, w_dur + c.dt * 2.0, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_w_shield;
                g.fields.list[idx].slot = slot_w;
            }
        },
        slot_e => {
            const dir = c.dirTo(p, ctx.cursor);
            const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const start = p.add(dir.mul(rad));
            const end = start.add(dir.mul(e_range));
            _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, e_speed, e_range, e_width, true);
            h.kit.dyn.pt[idx_e_start] = start;
            h.kit.dyn.pt[idx_e_end] = end;
            h.kit.dyn.f[idx_e_timer] = e_range / e_speed + c.dt * 2.0;
        },
        slot_r => {
            const delta = ctx.cursor.sub(p);
            const target = if (delta.len() > 1200.0) p.add(delta.norm().mul(1200.0)) else ctx.cursor;
            if (g.fields.spawnGroundZone(e, team, target, r_center_radius, r_delay + c.dt * 2.0, 0, ctx.dmg, .magic)) |idx| {
                g.fields.list[idx].tag = tag_r_flare;
                g.fields.list[idx].slot = slot_r;
            }
            g.fx(target, .{
                .kind = .telegraph_ring,
                .dur = r_delay,
                .radius = r_outer_radius,
                .inner = r_center_radius,
                .team = team,
                .color = style.gold,
            });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const p = c.posOf(g, e);

    // Emit E linear telegraph during windup.
    if (h.cast.slot == slot_e and h.cast.t > 0) {
        if (h.kit.dyn.u[idx_e_telegraph] == 0) {
            h.kit.dyn.u[idx_e_telegraph] = 1;
            const dir = c.dirTo(p, h.cast.at);
            const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const start = p.add(dir.mul(rad));
            g.fx(start, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = e_range,
                .width = e_width,
                .dir = dir.angle(),
                .to = start.add(dir.mul(e_range)),
                .team = team,
                .color = style.gold,
            });
        }
    } else {
        h.kit.dyn.u[idx_e_telegraph] = 0;
    }

    if (h.kit.dyn.f[idx_e_timer] > 0) {
        h.kit.dyn.f[idx_e_timer] = @max(0.0, h.kit.dyn.f[idx_e_timer] - c.dt);
    }
    h.kit.dyn.f[idx_e_dash_fx] = if (g.w.get(e, .mover)) |m| m.dash_t else 0;

    // Expire Q empower when buff runs out.
    if (h.kit.dyn.u[idx_q_active] != 0) {
        const b = g.w.get(e, .buffs);
        if (b == null or !b.?.has(.empower)) h.kit.dyn.u[idx_q_active] = 0;
    }

    // Keep W Eclipse dome centered on Leona; trigger Solar explosion at end of 3s duration.
    if (h.kit.dyn.u[idx_w_active] != 0) {
        if (hasSelfMarker(g, e)) {
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == tag_w_shield) {
                    f.p = p;
                }
            }
        } else {
            h.kit.dyn.u[idx_w_active] = 0;
            h.kit.dyn.u[idx_w_dr_pct] = 0;
            g.fields.clearSlot(g, e, slot_w);
            const dmg = wExplosionDamage(g, e, h);
            const targets = c.effect.queryCircle(g, e, team, p, w_radius, .{});
            for (targets.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .brawl_w });
                applySunlight(g, e, dst);
            }
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = w_radius, .a = &def.abilities[slot_w], .src = e } });
        }
    }

    // Detonate Solar Flare after 0.625s delay.
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.tag != tag_r_flare) continue;
        if (f.dur - f.left < r_delay - c.dt * 0.25) continue;
        const center = f.p;
        const dmg = f.dmg;
        f.* = .{};

        const targets = c.effect.queryCircle(g, e, team, center, r_outer_radius, .{});
        for (targets.slice()) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .brawl_r });
            applySunlight(g, e, dst);
            const ur: f32 = if (g.w.get(dst, .unit)) |u| u.radius else 0;
            const d = c.posOf(g, dst).dist(center);
            if (d <= r_center_radius + ur * 0.5) {
                _ = c.effect.applyCc(g, e, dst, .stun, r_cc_dur, 0);
            } else {
                _ = c.effect.applyCc(g, e, dst, .slow, r_cc_dur, r_slow_amt);
            }
        }
        g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_outer_radius, .a = &def.abilities[slot_r], .src = e } });
    }

    // Trigger Sunlight marks when an ally damages a marked enemy.
    const proc_dmg = c.effect.levelLerp(h.level, 32, 165);
    var q = g.w.query(&.{ .unit, .health, .buffs, .pos });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team == team or tu.kind.structure()) continue;
        const tb = r.get(.buffs);
        const mark = findSunlightBuff(tb, e) orelse continue;
        const thp = r.get(.health);
        if (thp.last_hit < g.time - c.dt * 0.5) continue;
        if (thp.last_src.isNone() or thp.last_src.eql(e)) continue;
        if (c.teamOf(g, thp.last_src) != team) continue;

        mark.* = .{};
        tb.settle();
        g.hit(.{ .src = e, .dst = r.e, .amount = proc_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .brawl_r });
        g.fx(r.get(.pos).p, .{ .kind = .burst, .dur = 0.25, .radius = 90, .color = style.gold });
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = h;
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        slot_r => if (dist <= 1150 and (ehp.hp < ehp.max * 0.9 or dist > 450)) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.3)) } });
            return true;
        },
        slot_e => if (dist <= 860 and dist > 140) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        slot_q => if (dist <= 260) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        slot_w => if (dist <= 430 or my_hp.hp < my_hp.max * 0.92) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

const comp = c.comp;

fn prepDuelEnemy(g: *Game, foe: Entity, p: Vec2) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, p);
    g.tick();
}

test "leona passive sunlight marked by ability and consumed by ally damage" {
    const g = try c.testDuel(.leona);
    defer g.destroy();
    const foe = g.heroes[1][0];
    const ally = g.heroes[0][1];
    prepDuelEnemy(g, foe, .{ .x = 6700, .y = 7000 });
    g.teleport(ally, .{ .x = 6550, .y = 7000 });
    g.w.get(g.player, .hero).?.mp = 1000;
    g.tick();

    // Cast E to damage and apply Sunlight to foe.
    g.command(g.player, .{ .cast = .{ .slot = slot_e, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.5);
    g.command(g.player, .stop);

    const fb = g.w.get(foe, .buffs).?;
    try std.testing.expect(findSunlightBuff(fb, g.player) != null);

    // Record HP, then let ally deal 10 damage; Sunlight should deal ~165 magic (mitigated by lvl-18 MR).
    const hp_before = g.w.get(foe, .health).?.hp;
    g.hit(.{ .src = ally, .dst = foe, .amount = 10, .dtype = .physical, .flags = .{ .basic = true } });
    c.runSim(g, 0.25);

    const hp_after = g.w.get(foe, .health).?.hp;
    const lost = hp_before - hp_after;
    try std.testing.expect(lost > 50.0);
    try std.testing.expect(findSunlightBuff(fb, g.player) == null);
}

test "leona Q grants +50 range, bonus magic damage, and 1s stun" {
    const g = try c.testDuel(.leona);
    defer g.destroy();
    const foe = g.heroes[1][0];
    prepDuelEnemy(g, foe, .{ .x = 6560, .y = 7000 });
    g.w.get(g.player, .hero).?.mp = 1000;
    g.tick();

    g.command(g.player, .{ .cast = .{ .slot = slot_q, .at = .{ .x = 6560, .y = 7000 } } });
    g.tick();
    const h = g.w.get(g.player, .hero).?;
    try std.testing.expectEqual(@as(f32, 50.0), extraRange(h));

    const hp_before = g.w.get(foe, .health).?.hp;
    g.events.clearRetainingCapacity();
    g.command(g.player, .{ .attack = foe });
    c.runSim(g, 0.55);
    g.command(g.player, .stop);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expectEqual(@as(f32, 0.0), extraRange(h));
    var saw_q_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.a.style == .brawl_q) saw_q_area = true;
    }
    try std.testing.expect(saw_q_area);
}

test "leona W grants bonus armor/mr, damage reduction up to 50%, and explodes after 3s" {
    const g = try c.testDuel(.leona);
    defer g.destroy();
    const foe = g.heroes[1][0];
    prepDuelEnemy(g, foe, .{ .x = 6600, .y = 7000 });
    g.w.get(g.player, .hero).?.mp = 1000;
    c.runSim(g, 0.05);
    g.tick();

    const base_armor = g.w.get(g.player, .stats).?.armor;
    const base_mr = g.w.get(g.player, .stats).?.mr;

    g.command(g.player, .{ .cast = .{ .slot = slot_w, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.3);
    g.tick();

    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(g.player) and f.slot == slot_w) saw_w_field = true;
    }
    try std.testing.expect(saw_w_field);

    const w_armor = g.w.get(g.player, .stats).?.armor;
    const w_mr = g.w.get(g.player, .stats).?.mr;
    try std.testing.expect(w_armor >= base_armor + 50.0 - 0.1);
    try std.testing.expect(w_mr >= base_mr + 50.0 - 0.1);

    const h = g.w.get(g.player, .hero).?;
    try std.testing.expect(damageMult(g, g.player, h, .magic) <= 0.80);
    // Incoming damage ramps reduction toward 50% cap.
    g.hit(.{ .src = foe, .dst = g.player, .amount = 800, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.1);
    try std.testing.expect(damageMult(g, g.player, h, .magic) >= 0.50);
    try std.testing.expect(damageMult(g, g.player, h, .magic) < 0.70);

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.events.clearRetainingCapacity();
    c.runSim(g, 3.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stats));
    try std.testing.expect(g.w.get(g.player, .stats).?.armor < w_armor);
    var saw_w_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.a.style == .brawl_w) saw_w_area = true;
    }
    try std.testing.expect(saw_w_area);
}

test "leona E damages creeps and dashes + roots enemy hero" {
    const g = try c.testDuel(.leona);
    defer g.destroy();
    const foe = g.heroes[1][0];
    prepDuelEnemy(g, foe, .{ .x = 7000, .y = 7000 });
    const creep = g.w.spawnWith(.{
        .pos = comp.Position{ .p = .{ .x = 6700, .y = 7000 }, .prev = .{ .x = 6700, .y = 7000 } },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000 },
        .buffs = comp.Buffs{},
    });
    g.w.get(g.player, .hero).?.mp = 1000;
    g.tick();

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    const creep_hp_before = g.w.get(creep, .health).?.hp;

    g.events.clearRetainingCapacity();
    g.command(g.player, .{ .cast = .{ .slot = slot_e, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.12);
    var saw_e_telegraph = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |row| {
        if (row.get(.fx).kind == .telegraph_rect) saw_e_telegraph = true;
    }
    try std.testing.expect(saw_e_telegraph);

    c.runSim(g, 0.72);
    g.command(g.player, .stop);

    try std.testing.expect(g.w.get(creep, .health).?.hp < creep_hp_before);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expect(c.posOf(g, g.player).dist(c.posOf(g, foe)) < 200.0);
    var saw_e_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.a.style == .brawl_e) saw_e_area = true;
    }
    try std.testing.expect(saw_e_area);
}

test "leona R delays 0.625s, stuns center, and slows 80% outer" {
    const g = try c.testDuel(.leona);
    defer g.destroy();
    const foe_center = g.heroes[1][0];
    const foe_outer = g.heroes[1][1];
    prepDuelEnemy(g, foe_center, .{ .x = 6900, .y = 7000 });
    prepDuelEnemy(g, foe_outer, .{ .x = 7120, .y = 7000 });
    g.w.get(g.player, .hero).?.mp = 1000;
    g.tick();

    const c_before = g.w.get(foe_center, .health).?.hp;
    const o_before = g.w.get(foe_outer, .health).?.hp;

    g.events.clearRetainingCapacity();
    g.command(g.player, .{ .cast = .{ .slot = slot_r, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.45);
    // Still delayed at 0.45s (0.25s windup + 0.625s delay = 0.875s total).
    try std.testing.expect(g.w.get(foe_center, .health).?.hp >= c_before - 1.0);
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |row| {
        const fx_r = row.get(.fx);
        if (fx_r.kind == .telegraph_ring and fx_r.inner == r_center_radius) saw_r_telegraph = true;
    }
    try std.testing.expect(saw_r_telegraph);
    var saw_r_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(g.player) and f.slot == slot_r) saw_r_field = true;
    }
    try std.testing.expect(saw_r_field);

    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(foe_center, .health).?.hp < c_before);
    try std.testing.expect(g.w.get(foe_outer, .health).?.hp < o_before);
    try std.testing.expect(g.w.get(foe_center, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe_outer, .buffs).?.has(.slow));
    var saw_r_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.a.style == .brawl_r) saw_r_area = true;
    }
    try std.testing.expect(saw_r_area);
}

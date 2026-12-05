//! Nunu & Willump (努努和威朗普) — kit definition, mechanics, AI combo, and tests.
const std = @import("std");
const c = @import("common.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const passive_dur: f32 = 4.0;
const passive_as: f32 = 0.20;
const passive_ms: f32 = 0.10;

const w_full_charge: f32 = 3.0;
const w_max_dur: f32 = 6.0;
const w_release_range: f32 = 550.0;
const w_release_speed: f32 = 1100.0;

const e_wave_interval: f32 = 0.15;
const e_speed: f32 = 1600.0;
const e_range: f32 = 700.0;
const e_width: f32 = 40.0;

const r_channel_dur: f32 = 3.0;
const r_radius: f32 = 650.0;

pub const def: c.data.HeroDef = .{
    .name = "努努和威朗普",
    .title = "雪原双子",
    .role = "坦克 / 辅助",
    .lore = "男孩与雪怪并肩穿行冻原，将笑声化作滚滚雪球与凛冽寒风。",
    .passive = .{ "弗雷尔卓德的呼唤", "对敌人造成伤害后获得 20% 攻击速度与 10% 移动速度，持续 4 秒。" },
    .base = .{
        .hp = 610,
        .mp = 280,
        .hp_regen = 5.0,
        .mp_regen = 7.0,
        .ad = 61,
        .armor = 29,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 90,
        .mp = 42,
        .hp_regen = 0.8,
        .mp_regen = 0.5,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 2.05,
        .as_pct = 0.0225,
    },
    .projectile_speed = 0,
    .abilities = .{
        .{
            .name = "吞噬",
            .desc = "威朗普噬咬目标造成伤害并回复生命（对小兵野怪造成真实伤害；自身低血量时治疗提升 50%）。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 13,
            .cd_per = 1,
            .mana = 60,
            .dmg = 400,
            .dmg_per = 200,
            .dtype = .true_damage,
            .range = 125,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "雪球大战！",
            .desc = "推滚一颗不断变大的雪球并可随时转向或再施放推出，撞击敌人造成伤害、击飞与眩晕。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 14,
            .mana = 50,
            .dmg = 36,
            .dmg_per = 9,
            .ap = 0.30,
            .dtype = .magic,
            .range = 1250,
            .radius = 160,
            .windup = 0.10,
            .recover = 0.15,
        },
        .{
            .name = "雪球弹幕",
            .desc = "连续投掷三发雪球造成魔法伤害与减速，同一目标命中 3 发触发额外伤害与禁锢。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 14,
            .cd_per = 1,
            .mana = 50,
            .dmg = 15,
            .dmg_per = 7.5,
            .ap = 0.12,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .windup = 0.10,
            .recover = 0.15,
        },
        .{
            .name = "绝对零度",
            .desc = "引导暴风雪获得护盾并持续减速周围敌人，引导结束或提前释放造成高额魔法伤害。",
            .kind = .special,
            .style = .ult_control,
            .cd = 110,
            .cd_per = 10,
            .mana = 100,
            .dmg = 625,
            .dmg_per = 325,
            .ap = 3.0,
            .dtype = .magic,
            .range = r_radius,
            .radius = r_radius,
            .windup = 0.10,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .sunfire_aegis, .merc_treads, .heartsteel, .jaksho, .spirit_visage, .thornmail },
};

fn bonusHp(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const lv_f: f32 = @floatFromInt(h.level -| 1);
    const base_hp = def.base.hp + def.per.hp * lv_f;
    return @max(0.0, st.hp - base_hp);
}

fn wChargeFrac(elapsed: f32) f32 {
    return std.math.clamp(elapsed / w_full_charge, 0.0, 1.0);
}

fn detonateW(g: *Game, e: Entity, h: *c.comp.Hero, center: Vec2) void {
    const d = c.dyn(h);
    const rank = @max(@as(u8, 1), d.u[1]);
    const frac = wChargeFrac(d.f[1]);
    d.u[0] = 0;
    d.f[1] = 0;
    d.f[2] = 0;

    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const base_dmg = def.abilities[1].damage(rank, st);
    const dmg = base_dmg * (1.0 + 3.0 * frac);
    const radius = 150.0 + 90.0 * frac;
    const knockup_dur = 0.50 + 0.25 * frac;
    const stun_dur = 0.50 + 0.75 * frac;

    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), center, radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .dash_strike });
        _ = c.effect.applyCc(g, e, dst, .knockup, knockup_dur, 0);
        _ = c.effect.applyCc(g, e, dst, .stun, stun_dur, 0);
    }
    g.fx(center, .{ .kind = .burst, .dur = 0.35, .radius = radius, .color = def.color });
}

fn releaseW(g: *Game, e: Entity, h: *c.comp.Hero, cursor: Vec2) void {
    const d = c.dyn(h);
    if (d.u[0] != 1) return;
    const pos = c.posOf(g, e);
    const dir = if (cursor.dist(pos) > 10.0) c.dirTo(pos, cursor) else d.pt[0];
    d.pt[0] = dir;
    d.pt[1] = pos.add(dir.mul(75.0));
    d.u[0] = 2;
    d.f[2] = w_release_range / w_release_speed;
}

fn stepW(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) return;

    const b = g.w.get(e, .buffs);
    if (d.u[0] == 1) {
        if (b) |buffs| if (c.effect.blocksCast(buffs) or c.effect.blocksMove(buffs)) {
            detonateW(g, e, h, c.posOf(g, e));
            return;
        };
        d.f[1] = @min(w_full_charge, d.f[1] + c.dt);
        d.f[2] -= c.dt;

        const pos_comp = g.w.get(e, .pos) orelse return;
        const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
        const frac = wChargeFrac(d.f[1]);

        if (d.pt[1].dist(pos_comp.p) > 20.0) {
            const desired = c.dirTo(pos_comp.p, d.pt[1]);
            const cur_ang = d.pt[0].angle();
            const tgt_ang = desired.angle();
            const delta = c.math.lerpAngle(0, tgt_ang - cur_ang, 1.0);
            const max_turn = 2.4 * c.dt;
            const step_ang = std.math.clamp(delta, -max_turn, max_turn);
            d.pt[0] = Vec2.fromAngle(cur_ang + step_ang);
        }

        const speed = st.ms * (1.0 + 0.45 * frac);
        const next_p = c.kits.clampPos(g, e, pos_comp.p.add(d.pt[0].mul(speed * c.dt)));
        pos_comp.face = d.pt[0].angle();
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (g.w.get(e, .attack)) |at| at.windup = 0;

        if (!g.nav.walkable(next_p)) {
            detonateW(g, e, h, pos_comp.p);
            return;
        }
        pos_comp.p = next_p;

        const ball_center = pos_comp.p.add(d.pt[0].mul(70.0 + 35.0 * frac));
        const hit_r = 65.0 + 45.0 * frac;
        const near_enemy = c.nearestEnemy(g, e, ball_center, hit_r);
        if (!near_enemy.isNone() or d.f[2] <= 0) {
            detonateW(g, e, h, ball_center);
        }
    } else if (d.u[0] == 2) {
        d.f[2] -= c.dt;
        const old_p = d.pt[1];
        const next_p = old_p.add(d.pt[0].mul(w_release_speed * c.dt));
        d.pt[1] = next_p;

        const team = c.teamOf(g, e);
        if (g.fields.checkProjectile(team, old_p, next_p, 60.0)) |hit| {
            if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                d.u[0] = 0;
                return;
            }
        }
        if (!g.nav.walkable(next_p)) {
            detonateW(g, e, h, old_p);
            return;
        }
        const near_enemy = c.nearestEnemy(g, e, next_p, 80.0);
        if (!near_enemy.isNone() or d.f[2] <= 0) {
            detonateW(g, e, h, next_p);
        }
    }
}

fn recordEHit(d: *c.kits.DynState, target: Entity) u8 {
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            d.u[5 + i] +|= 1;
            return d.u[5 + i];
        }
        if (d.ent[i].isNone()) {
            d.ent[i] = target;
            d.u[5 + i] = 1;
            return 1;
        }
    }
    return 1;
}

fn stepE(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const active_mask: u8 = d.u[3] & 0x07;
    if (d.u[2] == 0 and active_mask == 0) return;

    const rank = @max(@as(u8, 1), d.u[3] >> 4);
    const team = c.teamOf(g, e);
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const pos = c.posOf(g, e);

    if (d.u[2] > 0) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) {
            d.u[2] = 0;
        };
    }
    if (d.u[2] > 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            const idx: usize = 3 - d.u[2];
            d.u[2] -= 1;
            d.f[3] = e_wave_interval;
            d.u[3] |= (@as(u8, 1) << @intCast(idx));
            const dir = c.dirTo(pos, d.pt[2]);
            d.f[10] = dir.angle();
            const start = pos.add(dir.mul(40.0));
            d.f[4 + idx * 2] = start.x;
            d.f[5 + idx * 2] = start.y;
            g.emit(.{ .shot = .{ .src = e, .p = start, .dir = d.f[10] } });
        }
    }

    const ball_dmg = def.abilities[2].damage(rank, st);
    const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(rank - 1));
    const root_dur = 0.75 + 0.125 * @as(f32, @floatFromInt(rank - 1));
    const bonus_root_dmg = (40.0 + 30.0 * @as(f32, @floatFromInt(rank - 1))) + 0.40 * st.ap;

    for (0..3) |idx| {
        const bit: u8 = @as(u8, 1) << @intCast(idx);
        if ((d.u[3] & bit) == 0) continue;

        const cur = Vec2.init(d.f[4 + idx * 2], d.f[5 + idx * 2]);
        const dir = Vec2.fromAngle(d.f[10]);
        const next_p = cur.add(dir.mul(e_speed * c.dt));

        if (g.fields.checkProjectile(team, cur, next_p, e_width)) |hit| {
            if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                d.u[3] &= ~bit;
                continue;
            }
        }

        var first: Entity = .none;
        var best_proj: f32 = std.math.floatMax(f32);
        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |ur| {
            const u = ur.get(.unit);
            if (u.kind.structure() or !g.targetable(ur.e, team)) continue;
            if (c.kits.realmIsolated(g, e, ur.e)) continue;
            const up = ur.get(.pos).p;
            if (Vec2.segDist(up, cur, next_p) > e_width + u.radius) continue;
            const along = up.sub(cur).dot(dir);
            if (along < best_proj) {
                best_proj = along;
                first = ur.e;
            }
        }

        if (!first.isNone()) {
            d.u[3] &= ~bit;
            g.hit(.{ .src = e, .dst = first, .amount = ball_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
            _ = c.effect.applyCc(g, e, first, .slow, 1.0, slow_amt);
            if (recordEHit(d, first) == 3) {
                g.hit(.{ .src = e, .dst = first, .amount = bonus_root_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
                _ = c.effect.applyCc(g, e, first, .root, root_dur, 0);
            }
            continue;
        }

        if (next_p.dist(d.pt[3]) >= e_range) {
            d.u[3] &= ~bit;
            continue;
        }
        d.f[4 + idx * 2] = next_p.x;
        d.f[5 + idx * 2] = next_p.y;
    }
}

fn detonateR(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if ((d.u[4] & 0x0F) == 0) return;
    const rank = @max(@as(u8, 1), d.u[4] >> 4);
    const elapsed = d.f[11];
    d.u[4] = 0;
    d.f[11] = 0;
    d.channel = .{};

    const pos = c.posOf(g, e);
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const charge = std.math.clamp(elapsed / r_channel_dur, 0.0, 1.0);
    const dmg_mult = 0.20 + 0.80 * charge;
    const total_dmg = def.abilities[3].damage(rank, st) * dmg_mult;
    const slow_amt = 0.50 + 0.45 * charge;

    _ = c.circleHit(g, e, pos, r_radius, &def.abilities[3], total_dmg, .slow, 2.0, slow_amt, .{});
    g.fx(pos, .{ .kind = .burst, .dur = 0.45, .radius = r_radius, .color = def.color });
}

fn stepR(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if ((d.u[4] & 0x0F) == 0) return;

    if (!d.channel.active) {
        detonateR(g, e, h);
        return;
    }

    d.f[11] = @min(r_channel_dur, d.f[11] + c.dt);
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
    if (g.w.get(e, .attack)) |at| at.windup = 0;

    const frac = std.math.clamp(d.f[11] / r_channel_dur, 0.0, 1.0);
    const slow_amt = 0.50 + 0.45 * frac;
    const pos = c.posOf(g, e);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), pos, r_radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        _ = c.effect.applyCc(g, e, dst, .slow, 0.25, slow_amt);
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    stepW(g, e, h);
    stepE(g, e, h);
    stepR(g, e, h);
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).f[0] > 0) {
        s.as_pct += passive_as;
        s.ms *= (1.0 + passive_ms);
    }
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        1, 2 => 50.0 + 5.0 * @as(f32, @floatFromInt(h.rank[slot] -| 1)),
        else => def.abilities[if (slot < 4) slot else 0].mana,
    };
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = cursor;
    const d = c.dynConst(h);
    if (d.u[0] == 1 and slot != 1) return false;
    if ((d.u[4] & 0x0F) == 1 and slot != 3) return false;
    if (slot == 0) {
        return !c.nearestEnemy(g, e, c.posOf(g, e), 240.0).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (slot == 1 and d.u[0] == 1) {
        releaseW(g, e, h, cursor);
        return true;
    }
    if (slot == 3 and (d.u[4] & 0x0F) == 1) {
        detonateR(g, e, h);
        return true;
    }
    return false;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[0] == 1) d.pt[1] = p;
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    const d = c.dyn(h);
    if (d.u[0] == 1) {
        d.pt[1] = p;
        return true;
    }
    if ((d.u[4] & 0x0F) == 1) {
        detonateR(g, e, h);
        return false;
    }
    return false;
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot == 3) detonateR(g, e, h);
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    if (g.w.get(e, .hero)) |h| c.dyn(h).f[0] = passive_dur;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = g;
    _ = src;
    _ = dst;
    _ = tu;
    _ = flags;
    if (dealt > 0) c.dyn(h).f[0] = passive_dur;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const st = ctx.stats;
    const rank = ctx.spell.rank;
    const pos = c.posOf(g, e);
    const d = c.dyn(h);

    switch (ctx.spell.origin_slot) {
        0 => {
            var target = c.nearestEnemy(g, e, ctx.cursor, 140.0);
            if (target.isNone() or c.posOf(g, target).dist(pos) > 300.0) {
                target = c.nearestEnemy(g, e, pos, 240.0);
            }
            if (target.isNone()) return;

            const tu = g.w.get(target, .unit) orelse return;
            const bhp = bonusHp(h, st);
            const is_hero = tu.kind == .hero;
            const dmg: f32 = if (is_hero)
                (60.0 + 40.0 * @as(f32, @floatFromInt(rank -| 1))) + 0.65 * st.ap + 0.05 * bhp
            else
                ctx.dmg;
            const dtype: c.data.DamageType = if (is_hero) .magic else .true_damage;
            g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = dtype, .flags = .{ .ability = true }, .style = .arc_slash });

            var heal = (65.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1))) + 0.90 * st.ap + 0.10 * bhp;
            if (g.w.get(e, .health)) |hp| {
                if (hp.hp < hp.max * 0.5) heal *= 1.5;
            }
            _ = c.effect.healUnit(g, e, e, heal);
            g.fx(c.posOf(g, target), .{ .kind = .burst, .dur = 0.25, .radius = 90, .color = def.color });
        },
        1 => {
            d.u[0] = 1;
            d.u[1] = rank;
            d.f[1] = 0;
            d.f[2] = w_max_dur;
            d.pt[0] = c.dirTo(pos, ctx.cursor);
            d.pt[1] = ctx.cursor;
        },
        2 => {
            d.u[2] = 3;
            d.u[3] = rank << 4;
            d.f[3] = 0;
            d.pt[2] = ctx.cursor;
            d.pt[3] = pos;
            d.f[10] = c.dirTo(pos, ctx.cursor).angle();
            d.ent[0] = .none;
            d.ent[1] = .none;
            d.ent[2] = .none;
            d.u[5] = 0;
            d.u[6] = 0;
            d.u[7] = 0;
            stepE(g, e, h);
        },
        3 => {
            const bhp = bonusHp(h, st);
            const shield_amt = (65.0 + 10.0 * @as(f32, @floatFromInt(rank -| 1))) + 1.50 * st.ap + (0.30 + 0.10 * @as(f32, @floatFromInt(rank -| 1))) * bhp;
            c.effect.shieldUnit(g, e, shield_amt, 6.0);
            d.u[4] = 1 | (rank << 4);
            d.f[11] = 0;
            c.startChannel(h, 3, r_channel_dur, ctx.cursor, .none, false);
            _ = c.circleHit(g, e, pos, r_radius, &def.abilities[3], 0, .slow, 0.25, 0.50, .{});
            g.fx(pos, .{ .kind = .ring, .dur = r_channel_dur, .radius = r_radius, .color = def.color });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = a;
    const d = c.dynConst(h);
    const my_hp = g.w.get(e, .health) orelse return false;

    if ((d.u[4] & 0x0F) == 1) {
        if (slot == 3 and dist > r_radius * 0.85) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        }
        return false;
    }
    if (d.u[0] == 1) {
        if (slot == 1 and dist <= 180.0 and d.f[1] >= 0.4) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        }
        return false;
    }

    switch (slot) {
        1 => if (dist > 220.0 and dist <= 1150.0) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        2 => if (dist <= e_range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        0 => if (dist <= 220.0 and (my_hp.hp < my_hp.max * 0.9 or ehp.hp < ehp.max * 0.6)) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        3 => if (dist <= 450.0 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "nunu passive grants attack speed and move speed on damage" {
    const g = try c.testDuel(.nunu);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;
    c.runSim(g, 0.05);
    h.mp = g.w.get(p, .stats).?.mp;

    const base_ms = g.w.get(p, .stats).?.ms;
    const base_as = g.w.get(p, .stats).?.as_pct;

    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6560, .y = 7000 }, .prev = .{ .x = 6560, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 30 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();

    g.command(p, .{ .attack = dummy });
    c.runSim(g, 1.0);
    g.command(p, .{ .stop = {} });
    c.runSim(g, 0.05);

    const st_after = g.w.get(p, .stats).?;
    try std.testing.expect(st_after.as_pct >= base_as + 0.19);
    try std.testing.expect(st_after.ms > base_ms * 1.09);
}

test "nunu Q deals true damage to creeps and heals more when low hp" {
    const g = try c.testDuel(.nunu);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;
    c.runSim(g, 0.05);
    h.mp = g.w.get(p, .stats).?.mp;

    const creep = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6540, .y = 7000 }, .prev = .{ .x = 6540, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 30 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000, .armor = 200, .mr = 200 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();

    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.3;
    const hp_before = php.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6540, .y = 7000 } } });
    c.runSim(g, 0.5);

    const creep_hp = g.w.get(creep, .health).?.hp;
    // Rank 5 Q deals 1200 true damage ignoring 200 armor/MR.
    try std.testing.expect(creep_hp < 850.0);
    // Rank 5 Q base heal 185 * 1.5 (low HP bonus) = 277.5.
    try std.testing.expect(php.hp > hp_before + 250.0);
}

test "nunu W snowballs into enemy with knockup and stun" {
    const g = try c.testDuel(.nunu);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 1.15);

    try std.testing.expect(fhp.hp < hp0);
    const fb = g.w.get(foe, .buffs).?;
    try std.testing.expect(fb.has(.stun) or fb.has(.knockup));
}

test "nunu E 3-hit roots and R shields and deals channeled AoE damage" {
    const g = try c.testDuel(.nunu);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.65);

    try std.testing.expect(fhp.hp < hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));

    // Wait for root to expire and test R shield + channel damage.
    c.runSim(g, 1.2);
    const hp_before_r = fhp.hp;
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.3);
    try std.testing.expect(g.w.get(p, .health).?.shield > 50.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    c.runSim(g, 3.0);
    try std.testing.expect(fhp.hp < hp_before_r - 400.0);
}

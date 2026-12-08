//! Ziggs (吉格斯) — artillery demolitionist with Short Fuse bonus magic/structure autos, 2-bounce Q, knockback/self-blast W, 11-mine E, and long-range R.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const data = c.data;
const comp = c.comp;

const passive_cd: f32 = 12.0;

const q_throw_min: f32 = 120.0;
const q_throw_max: f32 = 850.0;
const q_total_max: f32 = 1400.0;
const q_speed: f32 = 1700.0;
const q_detect_radius: f32 = 75.0;
const q_explode_radius: f32 = 150.0;
const q_bounce1_arc: f32 = 2.2;
const q_bounce2_arc: f32 = 1.1;
const q_bounce3_arc: f32 = 0.55;

const w_range: f32 = 1000.0;
const w_radius: f32 = 275.0;
const w_fuse_dur: f32 = 4.0;
const w_throw_dur: f32 = 0.14;
const w_knockback: f32 = 320.0;
const w_self_dash: f32 = 480.0;

const e_range: f32 = 900.0;
const e_mine_radius: f32 = 70.0;
const e_arm_time: f32 = 0.25;
const e_throw_dur: f32 = 0.20;
const e_duration: f32 = 10.0;
const e_slow_dur: f32 = 1.5;
const e_mine_tag: u8 = 2;

const r_range: f32 = 5000.0;
const r_outer_radius: f32 = 525.0;
const r_inner_radius: f32 = 260.0;
const r_arc_h: f32 = 9.0;

pub const def: data.HeroDef = .{
    .name = "吉格斯",
    .title = "爆破鬼才",
    .role = "法师 · 炮台",
    .lore = "痴迷于海克斯爆炸的约德尔爆破专家，用弹跳炸弹、地雷与超级飞弹拆毁防线。",
    .passive = .{ "短引线", "每 12 秒强化下次普攻，附带 20–184 (+50% AP) 魔法伤害（对建筑 +75%）；每次施法缩短 4–6 秒冷却。" },
    .base = .{
        .hp = 606,
        .mp = 480,
        .hp_regen = 1.3,
        .mp_regen = 1.6,
        .ad = 55,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.656,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 106,
        .mp = 23.5,
        .hp_regen = 0.12,
        .mp_regen = 0.16,
        .ad = 3.1,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1500,
    .visual_base = .pyre,
    .abilities = .{
        .{
            .name = "弹跳炸弹",
            .desc = "投掷可弹跳最多 2 次的炸弹（850/1400 范围），爆炸造成 80/130/180/230/280 (+60–80% AP) 魔法伤害。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 6,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 80,
            .dmg_per = 50,
            .ap = 0.60,
            .dtype = .magic,
            .range = q_total_max,
            .radius = q_explode_radius,
            .windup = 0.20,
            .recover = 0.10,
        },
        .{
            .name = "炸药包",
            .desc = "放置炸药包（4 秒或再按引爆），造成 70/105/140/175/210 (+50% AP) 魔法伤害并击退敌人与自己。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 20,
            .cd_per = 2,
            .mana = 80,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.50,
            .dtype = .magic,
            .range = w_range,
            .radius = w_radius,
            .windup = 0.15,
            .recover = 0.10,
        },
        .{
            .name = "海克斯爆破雷区",
            .desc = "布下 11 颗持续 10 秒的地雷，每颗造成 30/70/110/150/190 (+25–45% AP) 魔法伤害并减速 10–50%。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 16,
            .cd_per = 0,
            .mana = 70,
            .dmg = 30,
            .dmg_per = 40,
            .ap = 0.25,
            .dtype = .magic,
            .range = e_range,
            .radius = 250,
            .cc = .slow,
            .cc_amt = 0.10,
            .cc_dur = e_slow_dur,
            .windup = 0.20,
            .recover = 0.15,
        },
        .{
            .name = "超级炸弹",
            .desc = "发射超远距离巨型炸弹（5000 范围），中心造成 300/500/700 (+100% AP) 魔法伤害，外圈造成 65% 伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 25,
            .mana = 100,
            .dmg = 300,
            .dmg_per = 200,
            .ap = 1.00,
            .dtype = .magic,
            .range = r_range,
            .radius = r_outer_radius,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .void_staff, .zhonyas },
};

fn clampToRange(origin: Vec2, cursor: Vec2, max_range: f32) Vec2 {
    const d = cursor.sub(origin);
    const len = d.len();
    if (len <= max_range) return cursor;
    return origin.add(d.mul(max_range / len));
}

fn spawnQSegment(g: *Game, e: Entity, team: u8, from: Vec2, dir: Vec2, seg_dist: f32, arc_h: f32) Entity {
    const q_def = &def.abilities[0];
    return c.projectile.spawnLinear(g, .{
        .src = e,
        .team = team,
        .start = from,
        .dir = dir,
        .speed = q_speed,
        .range = seg_dist,
        .width = q_detect_radius,
        .dmg = 0,
        .dtype = .magic,
        .ability = q_def,
        .color = q_def.color,
        .size = 38,
        .blockable = true,
        .reflectable = false,
        .arc_h = arc_h,
        .no_collide = true,
    });
}

fn explodeQ(g: *Game, e: Entity, h: *comp.Hero, at: Vec2, dmg: f32) void {
    const q_def = &def.abilities[0];
    _ = c.circleHit(g, e, at, q_explode_radius, q_def, dmg, .none, 0, 0, .{});
    g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = q_explode_radius, .a = q_def, .src = e, .variant = 0 } });
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.ent[0] = .none;
    h.spell.alt_cd[1] = 0;
}

fn armSatchelW(g: *Game, e: Entity, h: *comp.Hero, team: u8, w_pos: Vec2) void {
    const w_def = &def.abilities[1];
    g.fields.clearSlot(g, e, 1);
    if (g.fields.spawnGroundZone(e, team, w_pos, w_radius, h.spell.alt_cd[2], 0, 0, .magic)) |idx| {
        g.fields.list[idx].slot = 1;
    }
    g.fx(w_pos, .{
        .kind = .telegraph_ring,
        .dur = h.spell.alt_cd[2],
        .radius = w_radius,
        .team = team,
        .color = style.vfx_pal.flame,
    });
    g.emit(.{ .area = .{ .p = w_pos, .dir = 0, .radius = w_radius, .a = w_def, .src = e, .variant = 1 } });
}

fn detonateW(g: *Game, e: Entity, h: *comp.Hero) void {
    const team = c.teamOf(g, e);
    const w_def = &def.abilities[1];
    const w_pos = Vec2.init(h.spell.charges[2].timer, h.spell.charges[2].recharge);
    const dmg = h.spell.charges[3].timer;
    const full_cd = h.spell.charges[3].recharge;

    g.fields.clearSlot(g, e, 1);
    if (!h.kit.dyn.ent[2].isNone() and g.w.get(h.kit.dyn.ent[2], .proj) != null) g.w.kill(h.kit.dyn.ent[2]);
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| {
        const fc = fr.get(.fx);
        if (fc.kind == .telegraph_ring and fc.radius == w_radius and fr.get(.pos).p.dist(w_pos) < 5.0) {
            g.w.kill(fr.e);
        }
    }

    const targets = c.effect.queryCircle(g, e, team, w_pos, w_radius, .{});
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        c.effect.displaceUnit(g, dst, w_pos, w_knockback);
        _ = c.effect.applyCc(g, e, dst, .knockup, 0.35, 0);
    }

    const my_pos = c.posOf(g, e);
    if (my_pos.dist(w_pos) <= w_radius) {
        const face = if (g.w.get(e, .pos)) |p| p.face else 0;
        const dir = if (my_pos.dist(w_pos) < 5.0) Vec2.fromAngle(face) else my_pos.sub(w_pos).norm();
        _ = c.effect.dashUnit(g, e, .{
            .cursor = my_pos.add(dir.mul(w_self_dash)),
            .range = w_self_dash,
            .speed = 1400,
            .wall_mode = .cross_if_landable,
        });
    }

    g.emit(.{ .area = .{ .p = w_pos, .dir = 0, .radius = w_radius, .a = w_def, .src = e, .variant = 0 } });
    h.kit.dyn.u[1] = 0;
    h.kit.dyn.u[4] = 0;
    h.kit.dyn.f[0] = 0;
    h.kit.dyn.ent[2] = .none;
    h.spell.alt_cd[2] = 0;
    h.cd[1] = full_cd;
    h.cd_max[1] = full_cd;
}

fn minePos(center: Vec2, idx: usize) Vec2 {
    if (idx == 0) return center;
    const tau = std.math.pi * 2.0;
    if (idx <= 5) {
        const fi: f32 = @floatFromInt(idx - 1);
        return center.add(Vec2.fromAngle(fi * tau / 5.0).mul(105.0));
    }
    const fi: f32 = @floatFromInt(idx - 6);
    return center.add(Vec2.fromAngle((fi + 0.5) * tau / 5.0).mul(200.0));
}

fn spawnMinefield(g: *Game, e: Entity, h: *comp.Hero, team: u8, center: Vec2, dmg: f32, slow_amt: f32) void {
    g.fields.clearSlot(g, e, 2);
    for (0..11) |idx| {
        const mp = minePos(center, idx);
        // Pass dmg=0 so field.tickTrap applies slow/removal while ziggs.tick deals AoE damage with .zone_magic style.
        if (g.fields.spawnTrap(e, team, mp, e_mine_radius, e_arm_time, e_duration, 0, .magic, .slow, e_slow_dur, slow_amt, e_mine_tag)) |fidx| {
            g.fields.list[fidx].slot = 2;
        }
    }
    h.kit.dyn.pt[0] = center;
    h.kit.dyn.f[4] = dmg;
    h.kit.dyn.f[5] = e_duration;
    h.kit.dyn.perm_u = 0x07FF;
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = 250.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
}

fn resolveR(g: *Game, e: Entity, h: *comp.Hero) void {
    const team = c.teamOf(g, e);
    const r_def = &def.abilities[3];
    const center = h.kit.dyn.channel.cursor;
    const full_dmg = h.kit.dyn.channel.t;

    if (!h.kit.dyn.ent[1].isNone() and g.w.get(h.kit.dyn.ent[1], .proj) != null) g.w.kill(h.kit.dyn.ent[1]);
    h.kit.dyn.ent[1] = .none;

    const targets = c.effect.queryCircle(g, e, team, center, r_outer_radius, .{});
    for (targets.slice()) |dst| {
        const dst_pos = c.posOf(g, dst);
        const dst_rad = if (g.w.get(dst, .unit)) |u| u.radius else 0;
        const in_center = dst_pos.dist(center) <= r_inner_radius + dst_rad;
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = if (in_center) full_dmg else full_dmg * 0.65,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = .ult_burst,
        });
    }

    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_outer_radius, .a = r_def, .src = e, .variant = 0 } });
    h.kit.dyn.u[2] = 0;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (h.spell.overrides[slot].active) return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
    const r = c.rankIdx(h.rank[slot], 5);
    return switch (slot) {
        0 => 50.0 + 5.0 * @as(f32, @floatFromInt(r)),
        1 => if (h.kit.dyn.u[1] == 1) 0 else 80.0,
        2 => 70.0 + 10.0 * @as(f32, @floatFromInt(r)),
        3 => 100.0,
        else => 0,
    };
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return h.spell.alt_cd[0] <= 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (h.spell.alt_cd[0] > 0) return .{};
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    var bonus = c.effect.levelLerp(h.level, 20.0, 184.0) + 0.50 * st.ap;
    if (g.w.get(target, .unit)) |tu| {
        if (tu.kind.structure()) bonus *= 1.75;
    }
    return .{ .magic_bonus = bonus, .hit_style = .pyre_q };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    const h = g.w.get(e, .hero) orelse return;
    if (h.spell.alt_cd[0] <= 0) {
        h.spell.alt_cd[0] = passive_cd;
        h.spell.alt_cd_max[0] = passive_cd;
    }
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    if (slot == 1 and h.kit.dyn.u[1] == 1) return;
    const refund = c.effect.levelLerp(h.level, 4.0, 6.0);
    h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - refund);
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot == 1 and h.kit.dyn.u[1] == 1) {
        if (h.kit.dyn.u[4] == 1) {
            h.kit.dyn.u[4] = 2;
        } else {
            detonateW(g, e, h);
        }
        return true;
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const rank = @max(@as(u8, 1), ctx.spell.rank);

    switch (ctx.slot) {
        0 => {
            const d0 = std.math.clamp(ctx.cursor.dist(p), q_throw_min, q_throw_max);
            const dir = c.dirTo(p, ctx.cursor);
            const q_dmg = ctx.dmg + 0.05 * @as(f32, @floatFromInt(c.rankIdx(rank, 5))) * ctx.stats.ap;
            h.kit.dyn.u[0] = 3;
            h.spell.alt_cd[1] = d0 / q_speed;
            h.spell.alt_cd_max[0] = dir.x;
            h.spell.alt_cd_max[1] = dir.y;
            h.spell.alt_cd_max[2] = d0;
            h.spell.alt_cd_max[3] = q_dmg;
            h.spell.charges[0].timer = p.x;
            h.spell.charges[0].recharge = p.y;
            h.spell.charges[1].timer = d0;
            h.spell.charges[1].recharge = 0;
            const arc1 = std.math.clamp(d0 / 360.0, 1.1, q_bounce1_arc);
            h.kit.dyn.ent[0] = spawnQSegment(g, e, team, p, dir, d0, arc1);
        },
        1 => {
            const w_pos = clampToRange(p, ctx.cursor, w_range);
            const full_cd = ctx.spell.def.cooldown(rank, ctx.stats);
            const dist = w_pos.dist(p);
            h.kit.dyn.u[1] = 1;
            h.spell.alt_cd[2] = w_fuse_dur;
            h.spell.charges[2].timer = w_pos.x;
            h.spell.charges[2].recharge = w_pos.y;
            h.spell.charges[3].timer = ctx.dmg;
            h.spell.charges[3].recharge = full_cd;
            h.cd[1] = 0;
            if (dist >= 20.0) {
                const dir = c.dirTo(p, w_pos);
                h.kit.dyn.u[4] = 1;
                h.kit.dyn.f[0] = w_throw_dur;
                h.kit.dyn.ent[2] = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = p,
                    .dir = dir,
                    .speed = dist / w_throw_dur,
                    .range = dist,
                    .width = 40.0,
                    .dmg = 0,
                    .dtype = .magic,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 36,
                    .blockable = true,
                    .reflectable = false,
                    .arc_h = 1.6,
                    .no_collide = true,
                });
            } else {
                h.kit.dyn.u[4] = 0;
                h.kit.dyn.f[0] = 0;
                h.kit.dyn.ent[2] = .none;
                armSatchelW(g, e, h, team, w_pos);
            }
        },
        2 => {
            const center = clampToRange(p, ctx.cursor, e_range);
            const e_dmg = ctx.dmg + 0.05 * @as(f32, @floatFromInt(c.rankIdx(rank, 5))) * ctx.stats.ap;
            const slow_amt = 0.10 * @as(f32, @floatFromInt(rank));
            const dist = center.dist(p);
            if (dist >= 20.0) {
                const dir = c.dirTo(p, center);
                h.kit.dyn.u[3] = 1;
                h.kit.dyn.f[1] = e_throw_dur;
                h.kit.dyn.f[2] = e_dmg;
                h.kit.dyn.f[3] = slow_amt;
                h.kit.dyn.pt[1] = center;
                h.kit.dyn.ent[3] = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = p,
                    .dir = dir,
                    .speed = dist / e_throw_dur,
                    .range = dist,
                    .width = 45.0,
                    .dmg = 0,
                    .dtype = .magic,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 40,
                    .blockable = true,
                    .reflectable = false,
                    .arc_h = 2.0,
                    .no_collide = true,
                });
            } else {
                spawnMinefield(g, e, h, team, center, e_dmg, slow_amt);
            }
        },
        3 => {
            const r_pos = clampToRange(p, ctx.cursor, r_range);
            const dist = r_pos.dist(p);
            const flight_t = std.math.clamp(dist / 1600.0, 0.85, 1.80);
            h.kit.dyn.u[2] = 1;
            h.spell.alt_cd[3] = flight_t;
            h.kit.dyn.channel.cursor = r_pos;
            h.kit.dyn.channel.t = ctx.dmg;
            g.fx(r_pos, .{
                .kind = .telegraph_ring,
                .dur = flight_t,
                .radius = r_outer_radius,
                .inner = r_inner_radius,
                .team = team,
                .color = style.vfx_pal.blood,
            });
            if (dist >= 15.0) {
                const dir = c.dirTo(p, r_pos);
                h.kit.dyn.ent[1] = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = p,
                    .dir = dir,
                    .speed = dist / flight_t,
                    .range = dist,
                    .width = 80.0,
                    .dmg = 0,
                    .dtype = .magic,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 68,
                    .blockable = false,
                    .reflectable = false,
                    .arc_h = r_arc_h,
                    .no_collide = true,
                });
            } else {
                h.kit.dyn.ent[1] = .none;
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const team = c.teamOf(g, e);

    if (h.kit.dyn.u[0] > 0) {
        const proj_alive = !h.kit.dyn.ent[0].isNone() and g.w.get(h.kit.dyn.ent[0], .proj) != null;
        if (!proj_alive and h.spell.alt_cd[1] > c.dt * 1.5) {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.ent[0] = .none;
            h.spell.alt_cd[1] = 0;
        } else if (h.spell.alt_cd[1] <= 0 or !proj_alive) {
            if (proj_alive) g.w.kill(h.kit.dyn.ent[0]);
            h.kit.dyn.ent[0] = .none;

            const dir = Vec2.init(h.spell.alt_cd_max[0], h.spell.alt_cd_max[1]);
            const seg_dist = h.spell.charges[1].timer;
            const cur_p = Vec2.init(h.spell.charges[0].timer, h.spell.charges[0].recharge).add(dir.mul(seg_dist));
            const traveled = h.spell.charges[1].recharge + seg_dist;
            const dmg = h.spell.alt_cd_max[3];

            h.spell.charges[0].timer = cur_p.x;
            h.spell.charges[0].recharge = cur_p.y;
            h.spell.charges[1].recharge = traveled;

            const hits = c.effect.queryCircle(g, e, team, cur_p, q_detect_radius, .{});
            if (hits.len > 0 or h.kit.dyn.u[0] == 1 or traveled >= q_total_max - 1.0) {
                explodeQ(g, e, h, cur_p, dmg);
            } else {
                g.emit(.{ .area = .{ .p = cur_p, .dir = dir.angle(), .radius = q_detect_radius, .a = &def.abilities[0], .src = e, .variant = 1 } });
                h.kit.dyn.u[0] -= 1;
                const d0 = h.spell.alt_cd_max[2];
                const raw_next = if (h.kit.dyn.u[0] == 2) d0 * 0.45 else d0 * 0.25;
                const next_seg = @max(60.0, @min(raw_next, q_total_max - traveled));
                h.spell.charges[1].timer = next_seg;
                h.spell.alt_cd[1] = next_seg / q_speed;
                const next_arc = if (h.kit.dyn.u[0] == 2) q_bounce2_arc else q_bounce3_arc;
                h.kit.dyn.ent[0] = spawnQSegment(g, e, team, cur_p, dir, next_seg, next_arc);
            }
        }
    }

    if (h.kit.dyn.u[1] == 1) {
        if (h.kit.dyn.u[4] > 0) {
            h.kit.dyn.f[0] -= c.dt;
            const w_proj_alive = !h.kit.dyn.ent[2].isNone() and g.w.get(h.kit.dyn.ent[2], .proj) != null;
            if (!w_proj_alive and h.kit.dyn.f[0] > c.dt * 1.5) {
                h.kit.dyn.u[1] = 0;
                h.kit.dyn.u[4] = 0;
                h.kit.dyn.f[0] = 0;
                h.kit.dyn.ent[2] = .none;
                h.spell.alt_cd[2] = 0;
                const full_cd = h.spell.charges[3].recharge;
                h.cd[1] = full_cd;
                h.cd_max[1] = full_cd;
            } else if (h.kit.dyn.f[0] <= 0 or !w_proj_alive) {
                if (w_proj_alive) g.w.kill(h.kit.dyn.ent[2]);
                h.kit.dyn.ent[2] = .none;
                const queued_det = (h.kit.dyn.u[4] == 2);
                h.kit.dyn.u[4] = 0;
                h.kit.dyn.f[0] = 0;
                const w_pos = Vec2.init(h.spell.charges[2].timer, h.spell.charges[2].recharge);
                armSatchelW(g, e, h, team, w_pos);
                if (queued_det) detonateW(g, e, h);
            }
        }
        if (h.kit.dyn.u[1] == 1) {
            if (h.spell.alt_cd[2] <= 0) {
                detonateW(g, e, h);
            } else {
                h.cd[1] = 0;
            }
        }
    }

    if (h.kit.dyn.u[3] == 1) {
        h.kit.dyn.f[1] -= c.dt;
        const e_proj_alive = !h.kit.dyn.ent[3].isNone() and g.w.get(h.kit.dyn.ent[3], .proj) != null;
        if (!e_proj_alive and h.kit.dyn.f[1] > c.dt * 1.5) {
            h.kit.dyn.u[3] = 0;
            h.kit.dyn.f[1] = 0;
            h.kit.dyn.ent[3] = .none;
        } else if (h.kit.dyn.f[1] <= 0 or !e_proj_alive) {
            if (e_proj_alive) g.w.kill(h.kit.dyn.ent[3]);
            h.kit.dyn.ent[3] = .none;
            h.kit.dyn.u[3] = 0;
            h.kit.dyn.f[1] = 0;
            spawnMinefield(g, e, h, team, h.kit.dyn.pt[1], h.kit.dyn.f[2], h.kit.dyn.f[3]);
        }
    }

    if (h.kit.dyn.perm_u != 0) {
        h.kit.dyn.f[5] = @max(0.0, h.kit.dyn.f[5] - c.dt);
        const center = h.kit.dyn.pt[0];
        for (0..11) |idx| {
            const bit: u16 = @as(u16, 1) << @intCast(idx);
            if ((h.kit.dyn.perm_u & bit) == 0) continue;
            const mp = minePos(center, idx);
            var alive = false;
            for (g.fields.list) |f| {
                if (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.tag == e_mine_tag and f.p.dist(mp) < 2.0) {
                    alive = true;
                    break;
                }
            }
            if (!alive) {
                h.kit.dyn.perm_u &= ~bit;
                if (h.kit.dyn.f[5] > 0.05) {
                    _ = c.circleHit(g, e, mp, e_mine_radius, &def.abilities[2], h.kit.dyn.f[4], .none, 0, 0, .{});
                }
                g.emit(.{ .area = .{ .p = mp, .dir = 0, .radius = e_mine_radius, .a = &def.abilities[2], .src = e, .variant = 0 } });
            }
        }
    }

    if (h.kit.dyn.u[2] == 1 and h.spell.alt_cd[3] <= 0) {
        resolveR(g, e, h);
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = p;
    _ = a;
    if (slot == 1 and h.kit.dyn.u[1] == 1) {
        const w_pos = Vec2.init(h.spell.charges[2].timer, h.spell.charges[2].recharge);
        if (tp.dist(w_pos) <= w_radius * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        }
        return false;
    }
    return switch (slot) {
        0 => if (dist <= q_total_max * 0.92) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            break :blk true;
        } else false,
        1 => if (dist <= w_range * 0.90) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.15)) } });
            break :blk true;
        } else false,
        2 => if (dist <= e_range * 0.92) blk: {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.20)) } });
            break :blk true;
        } else false,
        3 => if (dist <= r_range * 0.90 and (ehp.hp < ehp.max * 0.65 or dist > q_total_max)) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.35)) } });
            break :blk true;
        } else false,
        else => false,
    };
}

test "ziggs passive empowers basic attack and refunds cooldown on cast" {
    const g = try c.testDuel(.ziggs);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(me, .hero).?;

    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;
    try std.testing.expect(empoweredAttack(g, me, h));

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .attack = foe });
    c.runSim(g, 0.8);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before - 100);
    try std.testing.expect(!empoweredAttack(g, me, h));
    const cd_after_aa = h.spell.alt_cd[0];

    g.command(me, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expect(h.spell.alt_cd[0] < cd_after_aa - 4.0);
}

test "ziggs Q bounces to hit distant target" {
    const g = try c.testDuel(.ziggs);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(me, .hero).?;

    // Target at ~1150 units; throw aims at 750 so bounce reaches target.
    g.teleport(foe, .{ .x = 7550, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 0, .at = .{ .x = 7150, .y = 7000 } } });
    c.runSim(g, 0.35);

    var saw_q_proj = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(me) and pr.get(.proj).arc_h > 0) saw_q_proj = true;
    }
    try std.testing.expect(saw_q_proj);

    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before - 120);

    var saw_q_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and std.mem.eql(u8, ev.area.a.name, def.abilities[0].name)) saw_q_area = true;
    }
    try std.testing.expect(saw_q_area);
}

test "ziggs W knocks enemy back and displaces ziggs on recast" {
    const g = try c.testDuel(.ziggs);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(me, .hero).?;

    g.teleport(foe, .{ .x = 6560, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;

    const my_x_before = c.posOf(g, me).x;
    const foe_x_before = c.posOf(g, foe).x;

    g.command(me, .{ .cast = .{ .slot = 1, .at = .{ .x = 6480, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[1]);

    var saw_w_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == w_radius) saw_w_ring = true;
    }
    try std.testing.expect(saw_w_ring);

    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(me) and f.slot == 1) saw_w_field = true;
    }
    try std.testing.expect(saw_w_field);

    g.command(me, .{ .cast = .{ .slot = 1, .at = .{ .x = 6480, .y = 7000 } } });
    c.runSim(g, 0.45);

    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[1]);
    try std.testing.expect(c.posOf(g, me).x < my_x_before - 100);
    try std.testing.expect(c.posOf(g, foe).x > foe_x_before + 100);
}

test "ziggs E spawns 11 slowing mines and R deals center vs outer damage" {
    const g = try c.testDuel(.ziggs);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    const h = g.w.get(me, .hero).?;

    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;

    const hp_before_e = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.5);

    var e_mine_count: usize = 0;
    for (g.fields.list) |f| {
        if (f.kind == .trap and f.owner.eql(me) and f.slot == 2) e_mine_count += 1;
    }
    try std.testing.expectEqual(@as(usize, 11), e_mine_count);

    c.runSim(g, 0.3);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e - 80);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    c.runSim(g, 0.5);
    g.teleport(foe, .{ .x = 8000, .y = 7000 }); // epicenter
    g.teleport(foe2, .{ .x = 8400, .y = 7000 }); // outer ring (400 units from 8000)
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;

    const hp1_before = g.w.get(foe, .health).?.hp;
    const hp2_before = g.w.get(foe2, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 3, .at = .{ .x = 8000, .y = 7000 } } });
    c.runSim(g, 0.45);

    var saw_r_ring = false;
    var r_fq = g.w.query(&.{.fx});
    while (r_fq.next()) |fr| {
        const fc = fr.get(.fx);
        if (fc.kind == .telegraph_ring and fc.radius == r_outer_radius and fc.inner == r_inner_radius) saw_r_ring = true;
    }
    try std.testing.expect(saw_r_ring);

    c.runSim(g, 1.15);

    const dmg1 = hp1_before - g.w.get(foe, .health).?.hp;
    const dmg2 = hp2_before - g.w.get(foe2, .health).?.hp;
    try std.testing.expect(dmg1 > 300);
    try std.testing.expect(dmg2 > 150);
    try std.testing.expect(dmg1 > dmg2);

    var saw_r_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and std.mem.eql(u8, ev.area.a.name, def.abilities[3].name)) saw_r_area = true;
    }
    try std.testing.expect(saw_r_area);
}

//! Singed (辛吉德) — AP bruiser/tank with Noxious Slipstream passive, Q poison trail, W grounded slow zone, E Fling (+W root), and R Insanity Potion.
const c = @import("common.zig");
const std = c.std;
const style = @import("../../style.zig");
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;

pub const def: data.HeroDef = .{
    .name = "辛吉德",
    .title = "疯狂炼金师",
    .role = "近战 · 魔法坦克",
    .lore = "剧毒在背囊中沸腾，追逐他的背影即是踏入死地。",
    .passive = .{ "毒气滑行", "经过敌方英雄时获得可叠加的25%移速加成（上限25层，持续2秒）" },
    .base = .{
        .hp = 650,
        .mp = 330,
        .hp_regen = 1.9,
        .mp_regen = 1.5,
        .ad = 63,
        .armor = 34,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 99,
        .mp = 45,
        .hp_regen = 0.13,
        .mp_regen = 0.11,
        .ad = 3.375,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.019,
    },
    .projectile_speed = 0,
    .visual_base = .soot,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "毒药痕迹",
            .desc = "开关技能：每秒消耗13法力并在身后留下持续3.25秒的毒云，对经过敌人持续造成魔法伤害",
            .kind = .special,
            .style = .zone_magic,
            .cd = 0.5,
            .cd_per = 0,
            .mana = 0,
            .dmg = 5,
            .dmg_per = 2.5,
            .ap = 0.10,
            .dtype = .magic,
            .range = 180,
            .radius = 180,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "超级粘液",
            .desc = "向目标区域抛洒粘液持续3秒，减速并缚地敌人；将敌人投掷进粘液可触发禁锢",
            .kind = .special,
            .style = .zone_magic,
            .cd = 17,
            .cd_per = 1,
            .mana = 60,
            .dtype = .magic,
            .range = 1000,
            .radius = 265,
            .windup = 0.15,
            .recover = 0.12,
        },
        .{
            .name = "强力投掷",
            .desc = "将目标过肩摔向身后，造成魔法伤害与最大生命值伤害；若落入超级粘液则禁锢1–2秒",
            .kind = .special,
            .style = .ult_control,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 50,
            .dmg_per = 10,
            .ap = 0.55,
            .dtype = .magic,
            .range = 175,
            .radius = 175,
            .windup = 0.15,
            .recover = 0.12,
        },
        .{
            .name = "疯狂药剂",
            .desc = "喝下药剂持续25秒，大幅提升法强、双抗、移速与回复，并使毒药施加重伤",
            .kind = .special,
            .style = .buff_haste,
            .cd = 100,
            .cd_per = 0,
            .mana = 100,
            .dtype = .magic,
            .range = 300,
            .radius = 300,
            .windup = 0.10,
            .recover = 0.10,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .boots, .liandrys, .merc_treads, .rylais, .riftmaker, .jaksho, .spirit_visage },
};

const passive_range: f32 = 250.0;
const passive_cd: f32 = 10.0;
const passive_dur: f32 = 2.0;
const passive_max_stacks: u8 = 25;
const passive_ms_per_stack: f32 = 0.25;

const q_mana_per_sec: f32 = 13.0;
const q_radius: f32 = 180.0;
const q_cloud_dur: f32 = 3.25;
const q_tick_interval: f32 = 0.25;
const q_cloud_step: f32 = 50.0;
const q_tag: u8 = 1;

const w_range: f32 = 1000.0;
const w_radius: f32 = 265.0;
const w_dur: f32 = 3.0;
const w_proj_speed: f32 = 1500.0;
const w_arc_h: f32 = 2.8;
const w_tag: u8 = 2;

const e_search_range: f32 = 200.0;
const e_throw_dist: f32 = 400.0;
const e_throw_speed: f32 = 1200.0;

const r_dur: f32 = 25.0;
const r_puddle_interval: f32 = 0.12;
const r_puddle_step: f32 = 28.0;
const grievous_amt: f32 = 0.40;
const grievous_dur: f32 = 1.0;

const q_tick_dmg = [5]f32{ 5.0, 7.5, 10.0, 12.5, 15.0 };
const w_slow = [5]f32{ 0.50, 0.55, 0.60, 0.65, 0.70 };
const e_base_dmg = [5]f32{ 50.0, 60.0, 70.0, 80.0, 90.0 };
const e_hp_pct = [5]f32{ 0.06, 0.065, 0.07, 0.075, 0.08 };
const e_root_dur = [5]f32{ 1.0, 1.25, 1.5, 1.75, 2.0 };
const r_stat_bonus = [3]f32{ 25.0, 55.0, 85.0 };
const r_regen_bonus = [3]f32{ 5.0, 11.0, 17.0 };

// dyn.u[0]: Q toggle state (0 = off, 1 = on)
// dyn.u[1]: active R rank (1..3)
// dyn.u[2]: W projectile in flight (0/1)
// dyn.u[3]: W rank index for pending landing slow
// dyn.u[4]: E flung target in flight (0/1)
// dyn.u[5]: E rank index for pending landing root
// dyn.f[0]: Q cloud spawn timer
// dyn.f[1]: Q damage tick accumulator
// dyn.f[2]: R remaining duration
// dyn.f[3]: W projectile flight timer
// dyn.f[4..9]: per-enemy-hero slot cooldown for Noxious Slipstream
// dyn.f[9]: E fling flight timer
// dyn.f[10]: R puddle trail spawn timer
// dyn.f[11]: E throw direction angle
// dyn.pt[0]: last Q cloud spawn position
// dyn.pt[1]: W target landing position
// dyn.pt[2]: E fling target landing position
// dyn.pt[3]: last R puddle spawn position
// dyn.ent[0]: W flying projectile entity
// dyn.ent[1]: E flung target entity
// dyn.stacks: Noxious Slipstream stacks

fn spawnPoisonCloud(g: *Game, e: Entity, team: u8, p: Vec2) void {
    if (g.fields.spawnGroundZone(e, team, p, q_radius, q_cloud_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = q_tag;
        g.fields.list[idx].slot = 0;
    }
}

fn landAdhesive(g: *Game, e: Entity, team: u8, target_p: Vec2, slow_amt: f32) void {
    if (g.fields.spawnGroundZone(e, team, target_p, w_radius, w_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = w_tag;
        g.fields.list[idx].slot = 1;
        g.fields.list[idx].cc_amt = slow_amt;
    }
    g.emit(.{ .area = .{ .p = target_p, .dir = 0, .radius = w_radius, .a = &data.hero(.singed).abilities[1], .src = e } });
}

fn findFlingTarget(g: *Game, e: Entity, cursor: Vec2) Entity {
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > e_search_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_dist) {
            best_dist = cd;
            best = r.e;
        }
    }
    return best;
}

fn inAdhesiveZone(g: *const Game, owner: Entity, p: Vec2, target_rad: f32) bool {
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or f.tag != w_tag or !f.owner.eql(owner)) continue;
        if (p.dist(f.p) <= f.radius + target_rad) return true;
    }
    return false;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 0.0,
        1, 2 => 60.0 + 10.0 * @as(f32, @floatFromInt(h.rank[slot] -| 1)),
        3 => 100.0,
        else => 0.0,
    };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    return switch (slot) {
        0 => if (c.dynConst(h).u[0] == 0) h.mp >= q_mana_per_sec * c.dt else true,
        2 => blk: {
            if (cursor) |cur| {
                if (!findFlingTarget(g, e, cur).isNone()) break :blk true;
            }
            break :blk !c.nearestEnemy(g, e, c.posOf(g, e), e_search_range).isNone();
        },
        else => true,
    };
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, _: Vec2) bool {
    const d = c.dyn(h);
    if (slot == 0 and d.u[0] == 1) {
        d.u[0] = 0;
        h.cd[0] = 0.25;
        h.cd_max[0] = 0.5;
        const pos = c.posOf(g, e);
        g.emit(.{ .release = .{ .src = e, .slot = 0, .p = pos, .dir = 0, .a = &data.hero(h.kind).abilities[0] } });
        return true;
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos) orelse return;
    const my_team = c.teamOf(g, e);

    // Passive: Noxious Slipstream
    d.stacks.tick(c.dt);
    for (0..c.types.team_size) |i| {
        if (d.f[4 + i] > 0) d.f[4 + i] = @max(0, d.f[4 + i] - c.dt);
        const fe = g.heroes[1 - my_team][i];
        if (g.aliveUnit(fe) != null and d.f[4 + i] <= 0) {
            if (pos.p.dist(c.posOf(g, fe)) <= passive_range) {
                d.f[4 + i] = passive_cd;
                _ = d.stacks.add(passive_max_stacks, passive_dur);
            }
        }
    }

    // R timer & running acid puddle trail
    if (d.f[2] > 0) {
        d.f[2] = @max(0, d.f[2] - c.dt);
        if (d.f[2] <= 0) {
            d.u[1] = 0;
            d.f[10] = 0;
        } else {
            d.f[10] += c.dt;
            if (d.f[10] >= r_puddle_interval and pos.p.dist(d.pt[3]) >= r_puddle_step) {
                d.f[10] = 0;
                d.pt[3] = pos.p;
                g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 90, .a = &data.hero(h.kind).abilities[3], .src = e, .variant = 1 } });
            }
        }
    }

    // W Mega Adhesive projectile flight -> landing impact
    if (d.u[2] == 1) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.u[2] = 0;
            d.f[3] = 0;
            if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) != null) g.w.kill(d.ent[0]);
            d.ent[0] = .none;
            const w_ri = @min(@as(usize, d.u[3]), w_slow.len - 1);
            landAdhesive(g, e, my_team, d.pt[1], w_slow[w_ri]);
        }
    }

    // E Fling airborne landing -> slam VFX & W adhesive root check
    if (d.u[4] == 1) {
        d.f[9] -= c.dt;
        if (d.f[9] <= 0) {
            d.u[4] = 0;
            d.f[9] = 0;
            const tgt = d.ent[1];
            d.ent[1] = .none;
            const e_ab = &data.hero(h.kind).abilities[2];
            var slam_p = d.pt[2];
            if (g.aliveUnit(tgt)) |tu| {
                slam_p = c.posOf(g, tgt);
                if (inAdhesiveZone(g, e, slam_p, tu.radius)) {
                    const e_ri = @min(@as(usize, d.u[5]), e_root_dur.len - 1);
                    _ = c.effect.applyCc(g, e, tgt, .root, e_root_dur[e_ri], 1);
                }
            }
            g.emit(.{ .area = .{ .p = slam_p, .dir = d.f[11], .radius = 140, .a = e_ab, .src = e } });
        }
    }

    // Q toggle drain & poison cloud spawning
    if (d.u[0] == 1) {
        const drain = q_mana_per_sec * c.dt;
        if (h.mp < drain) {
            d.u[0] = 0;
        } else {
            h.mp -= drain;
            d.f[0] += c.dt;
            if (d.f[0] >= 0.18 and (pos.p.dist(d.pt[0]) >= q_cloud_step or d.f[0] >= 0.75)) {
                d.f[0] = 0;
                d.pt[0] = pos.p;
                spawnPoisonCloud(g, e, my_team, pos.p);
            }
        }
    }

    // Q poison cloud damage ticks (runs even after toggle-off while clouds persist)
    var has_cloud = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.tag == q_tag and f.owner.eql(e)) {
            has_cloud = true;
            break;
        }
    }
    if (has_cloud) {
        d.f[1] += c.dt;
        if (d.f[1] >= q_tick_interval) {
            d.f[1] -= q_tick_interval;
            const st = g.w.get(e, .stats).?.*;
            const ri = c.rankIdx(@max(1, h.rank[0]), 5);
            const tick_dmg = q_tick_dmg[ri] + 0.10 * st.ap;
            const q_def = &data.hero(h.kind).abilities[0];
            const r_active = d.f[2] > 0;

            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const tu = r.get(.unit);
                if (tu.kind.structure() or !g.targetable(r.e, my_team)) continue;
                if (c.kits.realmIsolated(g, e, r.e)) continue;
                const tp = r.get(.pos).p;
                var inside = false;
                for (g.fields.list) |f| {
                    if (f.kind != .ground_zone or f.left <= 0 or f.tag != q_tag or !f.owner.eql(e)) continue;
                    if (tp.dist(f.p) <= f.radius + tu.radius) {
                        inside = true;
                        break;
                    }
                }
                if (!inside) continue;
                g.hit(.{ .src = e, .dst = r.e, .amount = tick_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = q_def.style });
                if (r_active) {
                    if (g.w.get(r.e, .buffs)) |eb| {
                        eb.add(.{ .kind = .grievous, .value = grievous_amt, .time = grievous_dur, .src = e });
                    }
                }
            }
        }
    } else {
        d.f[1] = 0;
    }

    // W Mega Adhesive slow + grounded aura
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or f.tag != w_tag or !f.owner.eql(e)) continue;
        const hits = c.effect.queryCircle(g, e, my_team, f.p, f.radius, .{});
        for (hits.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.25, f.cc_amt);
            _ = c.effect.applyCc(g, e, dst, .grounded, 0.25, 1.0);
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[2] > 0 and d.u[1] > 0) {
        const ri = c.rankIdx(d.u[1], 3);
        const bonus = r_stat_bonus[ri];
        const reg = r_regen_bonus[ri];
        s.ap += bonus;
        s.armor += bonus;
        s.mr += bonus;
        s.ms += bonus;
        s.hp_regen += reg;
        s.mp_regen += reg;
    }
    if (d.stacks.count > 0) {
        s.ms *= 1.0 + passive_ms_per_stack * @as(f32, @floatFromInt(d.stacks.count));
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos) orelse return;
    const my_team = c.teamOf(g, e);
    const rank = @max(1, ctx.spell.rank);

    switch (ctx.spell.origin_slot) {
        0 => {
            // Q: Toggle Poison Trail ON
            d.u[0] = 1;
            d.f[0] = 0;
            d.f[1] = q_tick_interval * 0.5;
            d.pt[0] = pos.p;
            spawnPoisonCloud(g, e, my_team, pos.p);
        },
        1 => {
            // W: Mega Adhesive (arc lob projectile -> ground zone on impact)
            const ri = c.rankIdx(rank, 5);
            const delta = ctx.cursor.sub(pos.p);
            const dist = @min(delta.len(), w_range);
            const target_p = g.nav.snap(pos.p.add(delta.norm().mul(dist)));
            const actual_dist = target_p.dist(pos.p);

            if (d.u[2] == 1 and !d.ent[0].isNone() and g.w.get(d.ent[0], .proj) != null) {
                g.w.kill(d.ent[0]);
            }
            d.u[2] = 0;
            d.ent[0] = .none;

            if (actual_dist < 40.0) {
                landAdhesive(g, e, my_team, target_p, w_slow[ri]);
            } else {
                const fly_t = actual_dist / w_proj_speed;
                d.u[2] = 1;
                d.u[3] = @intCast(ri);
                d.f[3] = fly_t;
                d.pt[1] = target_p;
                d.ent[0] = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = my_team,
                    .start = pos.p,
                    .dir = c.dirTo(pos.p, target_p),
                    .speed = w_proj_speed,
                    .range = actual_dist,
                    .width = 40,
                    .dmg = 0,
                    .ability = ctx.spell.def,
                    .color = style.vfx_pal.sand,
                    .size = 32,
                    .blockable = false,
                    .reflectable = false,
                    .arc_h = w_arc_h,
                    .no_collide = true,
                    .vfx_slot = 1,
                });
                g.fx(target_p, .{
                    .kind = .telegraph_ring,
                    .dur = fly_t,
                    .radius = w_radius,
                    .team = my_team,
                    .color = style.vfx_pal.sand,
                });
            }
        },
        2 => {
            // E: Fling
            const ri = c.rankIdx(rank, 5);
            const target = findFlingTarget(g, e, ctx.cursor);
            if (target.isNone()) return;
            const tu = g.w.get(target, .unit) orelse return;
            const thp = g.w.get(target, .health) orelse return;
            const tp = c.posOf(g, target);

            const hp_bonus_raw = thp.max * e_hp_pct[ri];
            const hp_bonus = if (tu.kind == .hero) hp_bonus_raw else @min(300.0, hp_bonus_raw);
            const fling_dmg = e_base_dmg[ri] + hp_bonus + 0.55 * ctx.stats.ap;
            g.hit(.{ .src = e, .dst = target, .amount = fling_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });

            // Throw behind Singed
            const back_dir = if (pos.p.dist(tp) > 5.0) pos.p.sub(tp).norm() else Vec2.fromAngle(pos.face).mul(-1.0);
            var throw_d = e_throw_dist;
            while (throw_d > 100.0 and !g.nav.walkable(pos.p.add(back_dir.mul(throw_d)))) throw_d -= 25.0;
            const land_p = c.kits.clampPos(g, target, g.nav.snap(pos.p.add(back_dir.mul(throw_d))));

            const tb = g.w.get(target, .buffs);
            const immune = tb != null and (tb.?.has(.unstoppable) or tb.?.has(.stasis));
            if (!immune) {
                const throw_dur = std.math.clamp(tp.dist(land_p) / e_throw_speed, 0.30, 0.55);
                if (g.w.get(target, .mover)) |tm| {
                    c.movement.dashTo(tm, tp, land_p, e_throw_speed, 254);
                }
                _ = c.effect.applyCc(g, e, target, .knockup, throw_dur, 1);
                d.u[4] = 1;
                d.u[5] = @intCast(ri);
                d.f[9] = throw_dur;
                d.f[11] = back_dir.angle();
                d.pt[2] = land_p;
                d.ent[1] = target;
            }
        },
        3 => {
            // R: Insanity Potion
            d.u[1] = @min(3, rank);
            d.f[2] = r_dur;
            d.f[10] = 0;
            d.pt[3] = pos.p;
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 180, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    _ = p;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist < 700 and c.dynConst(h).f[2] <= 0 and (my_hp.hp < my_hp.max * 0.85 or ehp.hp > my_hp.max * 0.25)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        0 => if (c.dynConst(h).u[0] == 0 and dist < 550 and h.mp > 80) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= w_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        2 => if (dist <= e_search_range + 65) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

// ----------------------------------------------------------------------- tests

test "singed passive grants move speed stacks near enemy heroes" {
    const g = try c.testDuel(.singed);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    // Start away from foe so passive is initially inactive.
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 800, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);
    const ms_base = g.w.get(p, .stats).?.ms;

    // Move foe within passive range (250)
    g.teleport(foe, spot.add(.{ .x = 150, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).stacks.count);
    const ms_boosted = g.w.get(p, .stats).?.ms;
    try std.testing.expect(ms_boosted > ms_base * 1.20);
}

test "singed Q toggles poison trail, drains mana, and damages enemies" {
    const g = try c.testDuel(.singed);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;
    c.runSim(g, 0.05);
    h.mp = g.w.get(p, .stats).?.mp;

    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 120, .y = 0 }));
    g.tick();

    const mp_before = h.mp;
    const foe_before = g.w.get(foe, .health).?.hp;

    // Toggle Q ON
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot } });
    c.runSim(g, 1.0);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[0]);
    try std.testing.expect(h.mp < mp_before);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_before);

    // Toggle Q OFF
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot } });
    c.runSim(g, 0.05);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[0]);
}

test "singed W grounds and slows enemies" {
    const g = try c.testDuel(.singed);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;
    c.runSim(g, 0.05);
    h.mp = g.w.get(p, .stats).?.mp;

    const spot = c.posOf(g, p);
    const foe_spot = spot.add(.{ .x = 450, .y = 0 });
    g.teleport(foe, foe_spot);
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 1, .at = foe_spot } });
    // Mid-flight: telegraph_ring is active, puddle has not landed yet
    c.runSim(g, 0.25);
    var saw_telegraph = false;
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == w_radius) saw_telegraph = true;
    }
    try std.testing.expect(saw_telegraph);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.grounded));

    // After flight completes -> lands adhesive zone (slot 1) and applies slow + grounded
    c.runSim(g, 0.35);
    const fb = g.w.get(foe, .buffs).?;
    try std.testing.expect(fb.has(.slow));
    try std.testing.expect(fb.has(.grounded));
    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.tag == w_tag and f.slot == 1) saw_w_field = true;
    }
    try std.testing.expect(saw_w_field);
}

test "singed E flings enemy behind and roots when thrown into W adhesive" {
    const g = try c.testDuel(.singed);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;
    c.runSim(g, 0.05);
    h.mp = g.w.get(p, .stats).?.mp;

    const spot = c.posOf(g, p);
    // Foe stands up-right along mid lane; fling throws foe down-left into W adhesive.
    const foe_spot = spot.add(.{ .x = 100, .y = 100 });
    const behind_spot = spot.add(.{ .x = -280, .y = -280 });
    g.teleport(foe, foe_spot);
    g.tick();

    // Place W adhesive behind Singed (wait for windup + arc flight), then Fling foe into it.
    g.command(p, .{ .cast = .{ .slot = 1, .at = behind_spot } });
    c.runSim(g, 0.50);

    const foe_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.70);

    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_before);
    try std.testing.expect(c.posOf(g, foe).x < spot.x - 100 and c.posOf(g, foe).y < spot.y - 100);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
}

test "singed R boosts stats and poison applies grievous wounds" {
    const g = try c.testDuel(.singed);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;
    c.runSim(g, 0.05);
    h.mp = g.w.get(p, .stats).?.mp;

    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 120, .y = 0 }));
    g.tick();

    const st_before = g.w.get(p, .stats).?.*;
    g.command(p, .{ .cast = .{ .slot = 3, .at = spot } });
    c.runSim(g, 0.30);

    const st_after = g.w.get(p, .stats).?.*;
    try std.testing.expect(st_after.ap >= st_before.ap + 80);
    try std.testing.expect(st_after.armor >= st_before.armor + 80);
    try std.testing.expect(st_after.mr >= st_before.mr + 80);

    // Turn on Q while R is active -> enemy gets Grievous Wounds
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.grievous));
}

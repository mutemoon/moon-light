//! Jhin (烬) — The Virtuoso: 4-shot ammo marksman converting AS/crit into AD, bouncing Q, W root, E traps, and R sniper curtain call.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_bounce_range: f32 = 450;
const w_length: f32 = 2520;
const w_half_width: f32 = 45;
const w_mark_dur: f32 = 4.0;
const e_trigger_radius: f32 = 160;
const e_bloom_radius: f32 = 260;
const e_arm_time: f32 = 1.0;
const e_trap_dur: f32 = 180.0;
const e_bloom_delay: f32 = 2.0;
const e_trap_tag: u8 = 1;
const r_length: f32 = 3500;
const r_half_width: f32 = 75;
const r_cone_half: f32 = 0.52;
const r_shot_speed: f32 = 4600;
const r_window_dur: f32 = 10.0;
const r_shot_delay: f32 = 0.4;
const ooc_reload_delay: f32 = 10.0;

pub const def: data.HeroDef = .{
    .name = "烬",
    .title = "艺术家",
    .role = "射手",
    .lore = "将杀戮编排为四幕悲剧的执念枪手，每一枚弹药都落于精确的韵脚。",
    .passive = .{ "低语", "攻速固定且随等级成长，将额外攻速与暴击率转化为攻击力；第四发子弹必定暴击并造成目标已损失生命值斩杀物理伤害，暴击获得爆发移速。" },
    .base = .{
        .hp = 655,
        .mp = 300,
        .hp_regen = 3.75,
        .mp_regen = 6.0,
        .ad = 59,
        .armor = 24,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 550,
        .crit_dmg = -0.25,
    },
    .per = .{
        .hp = 107,
        .mp = 50,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 4.7,
        .armor = 4.7,
        .mr = 1.3,
    },
    .projectile_speed = 2200,
    .visual_base = .cord,
    .resource = .ammo,
    .ammo_max = 4,
    .reload_time = 2.5,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .eclipse, .bastionbreaker },
    .abilities = .{
        .{
            .name = "曼舞手雷",
            .desc = "向目标投掷手雷，造成物理伤害并最多弹跳至4个附近敌人；每当手雷击杀一个目标，后续伤害提升35%。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 7,
            .cd_per = 0.5,
            .mana = 40,
            .dmg = 44,
            .dmg_per = 25,
            .ad = 0.44,
            .ap = 0.60,
            .dtype = .physical,
            .range = 550,
            .radius = 450,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "致命枪火",
            .desc = "射出超远距离穿透弹道，对路径敌人造成物理伤害（对小兵降低25%），命中近期受创标记的敌方英雄将其禁锢并获得爆发移速。",
            .kind = .special,
            .style = .ult_control,
            .cd = 12,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 35,
            .ad = 0.50,
            .dtype = .physical,
            .range = 2520,
            .radius = 45,
            .windup = 0.75,
            .recover = 0.15,
        },
        .{
            .name = "万众倾倒",
            .desc = "布设最多2层充能的隐形莲华陷阱，触发后先减速再延迟引发范围魔法爆炸；击杀敌方英雄时会在原地绽放陷阱。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 2,
            .mana = 30,
            .dmg = 20,
            .dmg_per = 60,
            .ad = 1.20,
            .ap = 1.00,
            .dtype = .magic,
            .range = 750,
            .radius = 260,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "完美谢幕",
            .desc = "进入10秒狙击架势并可再次施放4次超远距离子弹，减速目标并附带最高300%已损失生命值斩杀，第四发必定暴击且基础伤害翻倍。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 15,
            .mana = 100,
            .dmg = 64,
            .dmg_per = 64,
            .ad = 0.25,
            .dtype = .physical,
            .range = 3500,
            .radius = 75,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
};

fn bonusAsFrom(g: *const Game, e: Entity, h: *const comp.Hero) f32 {
    var bonus: f32 = 0;
    for (h.items) |it| bonus += data.item(it).stats.as_pct;
    if (g.w.get(e, .buffs)) |b| {
        for (b.list) |x| {
            if (x.kind == .stats or x.kind == .lunar or x.kind == .ember) {
                bonus += x.stats.as_pct;
            }
        }
    }
    return @max(0.0, bonus);
}

fn markEnemyHero(h: *comp.Hero, slot: u8, until: f32) void {
    if (slot >= c.game.team_size) return;
    h.kit.dyn.f[1 + slot] = @max(h.kit.dyn.f[1 + slot], until);
}

fn markTarget(g: *Game, h: *comp.Hero, dst: Entity) void {
    const dh = g.w.get(dst, .hero) orelse return;
    if (c.teamOf(g, dst) == 255) return;
    markEnemyHero(h, dh.slot, g.time + w_mark_dur);
}

fn isMarked(g: *Game, h: *const comp.Hero, my_team: u8, dst: Entity) bool {
    const dh = g.w.get(dst, .hero) orelse return false;
    if (c.teamOf(g, dst) == my_team or dh.slot >= c.game.team_size) return false;
    return h.kit.dyn.f[1 + dh.slot] > g.time;
}

fn consumeMark(g: *Game, h: *comp.Hero, dst: Entity) void {
    const dh = g.w.get(dst, .hero) orelse return;
    if (dh.slot < c.game.team_size) h.kit.dyn.f[1 + dh.slot] = 0;
}

fn grantCritMs(g: *Game, e: Entity, h: *const comp.Hero) void {
    const b = g.w.get(e, .buffs) orelse return;
    const bonus_as = bonusAsFrom(g, e, h);
    const ms_pct = 0.14 + 0.44 * bonus_as;
    b.add(.{ .kind = .ms, .value = ms_pct, .time = 2.0 });
}

fn eChargeTime(rank: u8) f32 {
    return 24.0 - 2.5 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

fn trapDamage(h: *const comp.Hero, st: data.Stats) f32 {
    const r: f32 = @floatFromInt(@max(1, h.rank[2]) - 1);
    return 20.0 + 60.0 * r + 1.20 * st.ad + 1.00 * st.ap;
}

fn registerTrap(h: *comp.Hero, p: Vec2) void {
    const d = c.dyn(h);
    for (0..3) |k| {
        if (d.u[3 + k] == 0) {
            d.u[3 + k] = 1;
            d.pt[1 + k] = p;
            return;
        }
    }
    d.u[3] = 1;
    d.pt[1] = p;
}

fn bloomTrap(g: *Game, e: Entity, h: *comp.Hero, pos: Vec2) void {
    const st = g.w.get(e, .stats).?.*;
    const dmg = trapDamage(h, st);
    const my_team = c.teamOf(g, e);
    const hits = c.effect.queryCircle(g, e, my_team, pos, e_bloom_radius, .{});
    for (hits.slice()) |dst| {
        _ = c.effect.applyCc(g, e, dst, .slow, 2.0, 0.35);
        markTarget(g, h, dst);
    }
    const ab = &data.hero(h.kind).abilities[2];
    _ = g.w.spawnWith(.{
        .pos = comp.Position{ .p = pos, .prev = pos },
        .zone = comp.Zone{
            .src = e,
            .team = my_team,
            .ability = ab,
            .dmg = dmg,
            .delay = e_bloom_delay,
            .total_delay = e_bloom_delay,
            .ticks = 1,
        },
    });
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = e_bloom_radius, .a = ab, .src = e, .variant = 1 } });
    g.fx(pos, .{ .kind = .telegraph_ring, .dur = e_bloom_delay, .radius = e_bloom_radius, .inner = 65, .team = my_team, .color = style.vfx_pal.rose });
}

fn nextBounceTarget(g: *Game, src: Entity, center: Vec2, seen: [3]Entity) Entity {
    var best: Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    const my_team = c.teamOf(g, src);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const used = for (seen) |s| {
            if (!s.isNone() and s.eql(r.e)) break true;
        } else false;
        if (used) continue;
        const dist = r.get(.pos).p.dist(center) - tu.radius;
        if (dist <= q_bounce_range and dist < best_d) {
            best_d = dist;
            best = r.e;
        }
    }
    return best;
}

fn findQTarget(g: *Game, src: Entity, cursor: Vec2) Entity {
    const p = c.posOf(g, src);
    const my_team = c.teamOf(g, src);
    var best: Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(p) - tu.radius > def.abilities[0].range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn spawnQArcProj(g: *Game, e: Entity, h: *const comp.Hero, my_team: u8, from: Vec2, to: Vec2, travel: f32, bounce_idx: u8) void {
    const delta = to.sub(from);
    const dist = @max(delta.len(), 12.0);
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = my_team,
        .start = from,
        .dir = delta.mul(1.0 / dist),
        .speed = dist / @max(travel, c.dt),
        .range = dist,
        .width = 24,
        .dmg = 0,
        .ability = &data.hero(h.kind).abilities[0],
        .blockable = false,
        .reflectable = false,
        .no_collide = true,
        .arc_h = if (bounce_idx == 1) 1.55 else 2.0,
        .vfx_variant = bounce_idx,
    });
}

fn stepQBounce(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) return;
    const my_team = c.teamOf(g, e);

    if (d.u[2] == 1) {
        d.u[2] = 0;
        if (g.aliveUnit(d.ent[0]) == null) d.u[1] +|= 1;
        d.u[0] -= 1;
        if (d.u[0] == 0) {
            d.ent[0] = .none;
            return;
        }
        const seen = [3]Entity{ d.ent[1], d.ent[2], d.ent[3] };
        const next_t = nextBounceTarget(g, e, d.pt[0], seen);
        if (next_t.isNone()) {
            d.u[0] = 0;
            d.ent[0] = .none;
            return;
        }
        d.ent[0] = next_t;
        const np = c.posOf(g, next_t);
        const travel = c.std.math.clamp(d.pt[0].dist(np) / 850.0, 0.24, 0.42);
        d.f[6] = travel;
        const bounce_idx: u8 = 5 - d.u[0];
        spawnQArcProj(g, e, h, my_team, d.pt[0], np, travel, bounce_idx);
        return;
    }

    d.f[6] -= c.dt;
    if (d.f[6] > 0) return;

    const target = d.ent[0];
    for (1..4) |idx| {
        if (d.ent[idx].isNone()) {
            d.ent[idx] = target;
            break;
        }
    }
    if (g.aliveUnit(target) != null) {
        const prev_p = d.pt[0];
        d.pt[0] = c.posOf(g, target);
        const mult = 1.0 + 0.35 * @as(f32, @floatFromInt(d.u[1]));
        const bounce_idx: u8 = 5 - d.u[0];
        g.hit(.{
            .src = e,
            .dst = target,
            .amount = d.f[7] * mult,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .style = .bolt_phys,
        });
        g.emit(.{ .area = .{
            .p = d.pt[0],
            .dir = c.dirTo(prev_p, d.pt[0]).angle(),
            .radius = 95,
            .a = &data.hero(h.kind).abilities[0],
            .src = e,
            .variant = bounce_idx,
        } });
        d.u[2] = 1;
    } else {
        d.u[1] +|= 1;
        d.u[0] -= 1;
        if (d.u[0] == 0) {
            d.ent[0] = .none;
            return;
        }
        const seen = [3]Entity{ d.ent[1], d.ent[2], d.ent[3] };
        const next_t = nextBounceTarget(g, e, d.pt[0], seen);
        if (next_t.isNone()) {
            d.u[0] = 0;
            d.ent[0] = .none;
            return;
        }
        d.ent[0] = next_t;
        const np = c.posOf(g, next_t);
        const travel = c.std.math.clamp(d.pt[0].dist(np) / 850.0, 0.24, 0.42);
        d.f[6] = travel;
        const bounce_idx: u8 = 5 - d.u[0];
        spawnQArcProj(g, e, h, my_team, d.pt[0], np, travel, bounce_idx);
    }
}

fn fireCurtainShot(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2, shot_num: u8) void {
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, cursor);
    const angle = dir.angle();
    if (g.w.get(e, .pos)) |p| p.face = angle;
    const st = g.w.get(e, .stats).?.*;
    const rank = @max(1, h.rank[3]);
    const my_team = c.teamOf(g, e);

    const is_fourth = shot_num == 4;
    const base_shot: f32 = 64.0 * @as(f32, @floatFromInt(rank)) + 0.25 * st.ad;
    const shot_base = if (is_fourth) base_shot * 2.0 else base_shot;
    const ab = &data.hero(h.kind).abilities[3];

    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = my_team,
        .start = pos,
        .dir = dir,
        .speed = r_shot_speed,
        .range = r_length,
        .width = r_half_width,
        .dmg = shot_base,
        .dtype = .physical,
        .flags = .{ .ability = true, .crit = is_fourth },
        .ability = ab,
        .blockable = true,
        .reflectable = true,
        .no_collide = true,
        .vfx_variant = if (is_fourth) 2 else 1,
    });
    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = 90, .a = ab, .src = e, .variant = if (is_fourth) 3 else 1 } });
    g.emit(.{ .shot = .{ .src = e, .p = pos, .dir = angle } });
}

fn stepCurtainShots(g: *Game, e: Entity, h: *comp.Hero) void {
    const my_team = c.teamOf(g, e);
    const r_ab = &data.hero(h.kind).abilities[3];
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr_row| {
        const pr = pr_row.get(.proj);
        if (!pr.src.eql(e) or pr.ability == null) continue;
        if (!c.std.mem.eql(u8, pr.ability.?.name, r_ab.name)) continue;

        const p_pos = pr_row.get(.pos);
        const from = p_pos.prev;
        const to = p_pos.p;
        if (to.dist(from) < 1.0) continue;
        var cands: [32]Entity = undefined;
        var n_cand: usize = 0;

        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |ur| {
            const tu = ur.get(.unit);
            if (tu.kind.structure() or !g.targetable(ur.e, my_team)) continue;
            if (c.kits.realmIsolated(g, e, ur.e)) continue;
            const seen = for (pr.hits[0..pr.nhits]) |hit_e| {
                if (hit_e.eql(ur.e)) break true;
            } else false;
            if (seen) continue;
            const up = ur.get(.pos).p;
            if (Vec2.segDist(up, from, to) > pr.width + tu.radius) continue;
            if (n_cand < cands.len) {
                cands[n_cand] = ur.e;
                n_cand += 1;
            }
        }

        // Sort along shot direction so the bullet stops on the first enemy hero.
        const list = cands[0..n_cand];
        var i: usize = 1;
        while (i < list.len) : (i += 1) {
            var j = i;
            while (j > 0) : (j -= 1) {
                const dj = c.posOf(g, list[j]).sub(from).dot(pr.dir);
                const dj_prev = c.posOf(g, list[j - 1]).sub(from).dot(pr.dir);
                if (dj >= dj_prev) break;
                const tmp = list[j];
                list[j] = list[j - 1];
                list[j - 1] = tmp;
            }
        }

        const is_fourth = pr.vfx_variant == 2;
        for (list) |dst| {
            if (pr.nhits < pr.hits.len) {
                pr.hits[pr.nhits] = dst;
                pr.nhits += 1;
            }
            const hp = g.w.get(dst, .health) orelse continue;
            const tu = g.w.get(dst, .unit) orelse continue;
            const tp = c.posOf(g, dst);
            const missing_frac = c.std.math.clamp((hp.max - hp.hp) / @max(1.0, hp.max), 0.0, 1.0);
            const dmg = pr.dmg * (1.0 + 3.0 * missing_frac);
            g.hit(.{
                .src = e,
                .dst = dst,
                .amount = dmg,
                .dtype = .physical,
                .flags = .{ .ability = true, .crit = is_fourth },
                .style = .ult_burst,
            });
            _ = c.effect.applyCc(g, e, dst, .slow, 0.5, 0.80);
            markTarget(g, h, dst);
            if (tu.kind == .hero) {
                g.emit(.{ .area = .{ .p = tp, .dir = p_pos.face, .radius = 160, .a = r_ab, .src = e, .variant = if (is_fourth) 4 else 2 } });
                g.w.kill(pr_row.e);
                break;
            }
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);
    if (my_team > 1) return;

    if (h.rank[2] > 0) {
        if (h.spell.charges[2].max <= 1) {
            c.spellbook.initCharges(h, 2, 2, eChargeTime(h.rank[2]), 2);
        } else {
            h.spell.charges[2].recharge = eChargeTime(h.rank[2]);
        }
    }

    // Track ally/self damage credits on enemy heroes for W marking.
    for (g.heroes[1 - my_team], 0..) |fe, slot| {
        if (g.aliveUnit(fe) == null) continue;
        const hp = g.w.get(fe, .health) orelse continue;
        for (hp.credits) |cr| {
            if (!cr.hero.isNone() and cr.time > g.time - 0.15 and c.teamOf(g, cr.hero) == my_team) {
                markEnemyHero(h, @intCast(slot), g.time + w_mark_dur);
                break;
            }
        }
    }

    // Out-of-combat automatic reload and reload cancel on attack order.
    if (d.u[7] > 0) {
        if (d.f[11] > 0) {
            if (g.w.get(e, .order)) |ord| {
                if (ord.kind == .attack) d.f[11] = 0;
            }
        } else if (d.u[7] < def.ammo_max and g.time - d.f[0] >= ooc_reload_delay) {
            d.f[11] = def.reload_time;
        }
    }

    if (d.u[6] == 1) {
        d.u[6] = 0;
        if (h.cast.slot == 1 and h.cast.t > 0) {
            const w_pos = c.posOf(g, e);
            const w_dir = c.dirTo(w_pos, h.cast.at);
            g.fx(w_pos, .{
                .kind = .telegraph_rect,
                .dur = @max(h.cast.t, 0.05),
                .radius = w_length,
                .width = w_half_width,
                .dir = w_dir.angle(),
                .to = w_pos.add(w_dir.mul(w_length)),
                .team = my_team,
                .color = style.vfx_pal.violet,
            });
        }
    }

    stepQBounce(g, e, h);
    stepCurtainShots(g, e, h);

    // Detect triggered E traps so they bloom into slow + 2.0s delayed magic blast.
    for (0..3) |k| {
        if (d.u[3 + k] == 0) continue;
        const tp = d.pt[1 + k];
        var still_there = false;
        for (g.fields.list) |f| {
            if (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.tag == e_trap_tag and f.p.dist(tp) < 2.0) {
                still_there = true;
                break;
            }
        }
        if (!still_there) {
            d.u[3 + k] = 0;
            bloomTrap(g, e, h, tp);
        }
    }

    // Tick R sniper recast window and inter-shot cooldown.
    if (d.f[9] > 0) d.f[9] = @max(0.0, d.f[9] - c.dt);
    if (d.recast.active()) {
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (d.recast.tick(c.dt)) |full_cd| {
            h.cd[3] = full_cd;
            h.cd_max[3] = full_cd;
            g.fields.clearSlot(g, e, 3);
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const bonus_as = @max(0.0, s.as_pct);
    const crit = c.std.math.clamp(s.crit, 0.0, 1.0);
    s.attack_speed = 0.625 + 0.019 * @as(f32, @floatFromInt(h.level - 1));
    s.as_pct = 0;
    const level_ad_pct = c.effect.levelLerp(h.level, 0.04, 0.44);
    const ad_mult = level_ad_pct + 0.35 * crit + 0.25 * bonus_as;
    s.ad += s.ad * ad_mult;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 40.0 + 5.0 * @as(f32, @floatFromInt(@max(1, h.rank[0]) - 1)),
        1 => 50.0 + 5.0 * @as(f32, @floatFromInt(@max(1, h.rank[1]) - 1)),
        2 => 30.0,
        3 => if (c.dynConst(h).recast.active()) 0.0 else 100.0,
        else => 0.0,
    };
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = e;
    const d = c.dyn(h);
    d.f[0] = g.time;
    if (d.u[7] > 0 and d.f[11] > 0) d.f[11] = 0;
    if (slot == 1) d.u[6] = 1;
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    _ = h;
    g.fields.clearSlot(g, e, 3);
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).u[7] == 1;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    d.f[0] = g.time;
    if (d.u[7] > 0 and d.f[11] > 0) d.f[11] = 0;

    // `combat.launch` decrements `u[7]` from 1 -> 0 before invoking `modifyBasicAttack`.
    if (d.u[7] != 0) return .{};

    const tu = g.w.get(target, .unit) orelse return .{ .force_crit = true };
    if (tu.kind.structure()) return .{ .force_crit = true };

    const hp = g.w.get(target, .health) orelse return .{ .force_crit = true };
    const st = g.w.get(e, .stats).?;
    const missing = @max(0.0, hp.max - hp.hp);
    const pct: f32 = if (h.level >= 11) 0.25 else if (h.level >= 6) 0.20 else 0.15;
    var exec_dmg = missing * pct;
    if (tu.kind.wild()) exec_dmg = @min(exec_dmg, 800.0);
    const crit_mult = @max(1.0, 1.75 + st.crit_dmg);
    return .{
        .bonus = exec_dmg / crit_mult,
        .force_crit = true,
    };
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    c.dyn(h).f[0] = g.time;
    if (tu.kind == .hero) markTarget(g, h, dst);
    if (flags.basic and flags.crit) grantCritMs(g, src, h);
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    if (victim_kind != .hero) return;
    bloomTrap(g, killer, kh, c.posOf(g, victim));
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (c.dynConst(h).recast.active() and slot != 3) return false;
    if (slot == 0) {
        const cur = cursor orelse c.posOf(g, e);
        return !findQTarget(g, e, cur).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 3) return false;
    const d = c.dyn(h);
    if (!d.recast.active()) return false;
    if (d.f[9] > 0) return true;

    d.f[0] = g.time;
    const full_cd = d.recast.full_cd;
    const shot_num = d.recast.advance(r_window_dur);
    if (shot_num == 0) return true;

    d.f[9] = r_shot_delay;
    fireCurtainShot(g, e, h, cursor, shot_num);
    if (!d.recast.active()) {
        h.cd[3] = full_cd;
        h.cd_max[3] = full_cd;
        g.fields.clearSlot(g, e, 3);
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const rank = @max(1, ctx.spell.rank);

    switch (ctx.slot) {
        0 => {
            const target = findQTarget(g, e, ctx.cursor);
            if (target.isNone()) return;
            const rf: f32 = @floatFromInt(rank - 1);
            const ad_ratio = 0.44 + 0.075 * rf;
            const base_q = 44.0 + 25.0 * rf + ad_ratio * ctx.stats.ad + 0.60 * ctx.stats.ap;
            const tp = c.posOf(g, target);
            const travel = c.std.math.clamp(pos.dist(tp) / 2100.0, 0.12, 0.22);
            d.u[0] = 4;
            d.u[1] = 0;
            d.u[2] = 0;
            d.ent[0] = target;
            d.ent[1] = .none;
            d.ent[2] = .none;
            d.ent[3] = .none;
            d.pt[0] = pos;
            d.f[6] = travel;
            d.f[7] = base_q;
            spawnQArcProj(g, e, h, my_team, pos, tp, travel, 1);
        },
        1 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const angle = dir.angle();
            const hits = c.effect.queryRect(g, e, my_team, pos, angle, w_length, w_half_width, .{});
            const root_dur = 1.25 + 0.25 * @as(f32, @floatFromInt(rank - 1));
            var rooted_any = false;
            for (hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                const tu = g.w.get(dst, .unit) orelse continue;
                const is_minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
                const amt = if (is_minion) ctx.dmg * 0.75 else ctx.dmg;
                if (tu.kind == .hero and isMarked(g, h, my_team, dst)) {
                    _ = c.effect.applyCc(g, e, dst, .root, root_dur, 1.0);
                    consumeMark(g, h, dst);
                    rooted_any = true;
                }
                g.hit(.{
                    .src = e,
                    .dst = dst,
                    .amount = amt,
                    .dtype = .physical,
                    .flags = .{ .ability = true },
                    .style = .ult_control,
                });
            }
            if (rooted_any) grantCritMs(g, e, h);
            g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = w_length, .a = &data.hero(h.kind).abilities[1], .src = e } });
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const dist = @min(pos.dist(ctx.cursor), ctx.spell.def.range);
            const spot = g.nav.snap(pos.add(dir.mul(dist)));
            const throw_dist = pos.dist(spot);
            if (throw_dist > 30.0) {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = my_team,
                    .start = pos,
                    .dir = c.dirTo(pos, spot),
                    .speed = throw_dist / 0.22,
                    .range = throw_dist,
                    .width = 24,
                    .dmg = 0,
                    .ability = &data.hero(h.kind).abilities[2],
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                    .arc_h = 0.90,
                });
            }
            if (g.fields.spawnTrap(e, my_team, spot, e_trigger_radius, e_arm_time, e_trap_dur, 0, .magic, .slow, 2.0, 0.35, e_trap_tag)) |idx| {
                g.fields.list[idx].slot = 2;
            }
            registerTrap(h, spot);
        },
        3 => {
            const full_cd = ctx.spell.def.cooldown(rank, ctx.stats);
            const aim_ang = c.dirTo(pos, ctx.cursor).angle();
            d.recast.arm(full_cd, r_window_dur, 5);
            d.f[8] = aim_ang;
            d.f[9] = 0;
            h.cd[3] = 0;
            h.cd_max[3] = full_cd;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            g.fields.clearSlot(g, e, 3);
            for ([_]f32{ aim_ang - r_cone_half, aim_ang + r_cone_half }) |edge_ang| {
                const edge_end = pos.add(Vec2.fromAngle(edge_ang).mul(r_length));
                if (g.fields.spawnGroundZone(e, my_team, pos, 20, r_window_dur, 0, 0, .physical)) |idx| {
                    var fld = &g.fields.list[idx];
                    fld.shape = .segment;
                    fld.p = pos;
                    fld.p2 = edge_end;
                    fld.half_width = 16;
                    fld.slot = 3;
                }
            }
        },
        else => {},
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    _ = p;
    const h = g.w.get(e, .hero) orelse return false;
    return c.dynConst(h).recast.active();
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    const d = c.dynConst(h);
    if (d.recast.active()) {
        if (slot == 3 and d.f[9] <= 0 and dist <= r_length) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.1)) } });
            return true;
        }
        return false;
    }
    return switch (slot) {
        3 => if (dist > st.range + 150 and dist <= 3200 and ehp.hp < ehp.max * 0.7) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            break :blk true;
        } else false,
        1 => if (dist <= 2400 and (isMarked(g, h, c.teamOf(g, e), c.nearestHero(g, e, tp, 120)) or dist > st.range + 100)) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.25)) } });
            break :blk true;
        } else false,
        else => c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp),
    };
}

test "jhin whisper stats and 4th shot crit execute" {
    if (@hasField(data.HeroKind, "jhin")) {
        const kind = @field(data.HeroKind, "jhin");
        const g = try c.testDuel(kind);
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.tick();

        const spot: Vec2 = .{ .x = 6400, .y = 7000 };
        g.teleport(p, spot);
        g.teleport(foe, spot.add(.{ .x = 300, .y = 0 }));

        // Bonus AS from Berserkers is converted to AD and AS stays fixed.
        const ad_before = g.w.get(p, .stats).?.ad;
        g.giveGold(p, 5000, null);
        g.command(p, .{ .buy = .berserkers });
        g.tick();
        const st_after = g.w.get(p, .stats).?;
        try c.std.testing.expectEqual(@as(f32, 0), st_after.as_pct);
        try c.std.testing.expect(st_after.ad > ad_before);

        // 4th shot guarantees crit + missing HP execute + crit MS.
        const foe_hp = g.w.get(foe, .health).?;
        foe_hp.hp = foe_hp.max * 0.5;
        const hp_before = foe_hp.hp;
        const h = g.w.get(p, .hero).?;
        h.kit.dyn.u[7] = 1;
        try c.std.testing.expect(empoweredAttack(g, p, h));
        c.combat.launch(g, p, foe);
        c.runSim(g, 0.5);
        try c.std.testing.expect(foe_hp.hp < hp_before);
        try c.std.testing.expect(g.w.get(p, .buffs).?.has(.ms));
    }
}

test "jhin Q W E R abilities" {
    if (@hasField(data.HeroKind, "jhin")) {
        const kind = @field(data.HeroKind, "jhin");
        const g = try c.testDuel(kind);
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.tick();

        const spot: Vec2 = .{ .x = 6400, .y = 7000 };
        const foe_pos = spot.add(.{ .x = 400, .y = 0 });
        g.teleport(p, spot);
        g.teleport(foe, foe_pos);

        const foe_hp = g.w.get(foe, .health).?;
        const hp0 = foe_hp.hp;
        g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
        c.runSim(g, 0.5);
        try c.std.testing.expect(foe_hp.hp < hp0);

        // W emits telegraph_rect during windup and roots marked enemy hero.
        g.command(p, .{ .cast = .{ .slot = 1, .at = foe_pos } });
        c.runSim(g, 0.1);
        var has_w_tel = false;
        var fq = g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
            has_w_tel = true;
            break;
        };
        try c.std.testing.expect(has_w_tel);
        c.runSim(g, 0.9);
        try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.root));

        // E spawns trap and blooms into delayed magic blast.
        g.command(p, .{ .cast = .{ .slot = 2, .at = foe_pos } });
        c.runSim(g, 1.2);
        const hp_before_bloom = foe_hp.hp;
        c.runSim(g, 2.3);
        try c.std.testing.expect(foe_hp.hp < hp_before_bloom);

        // R spawns cone boundary rails and fires 4 curtain call shots over recast window.
        g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
        c.runSim(g, 0.4);
        var r_rails_open: usize = 0;
        for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 3) {
            r_rails_open += 1;
        };
        try c.std.testing.expectEqual(@as(usize, 2), r_rails_open);
        for (0..4) |_| {
            const prev_hp = foe_hp.hp;
            g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
            c.runSim(g, 0.5);
            try c.std.testing.expect(foe_hp.hp < prev_hp);
        }
        try c.std.testing.expect(!g.w.get(p, .hero).?.kit.dyn.recast.active());
        var r_rails_after: usize = 0;
        for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 3) {
            r_rails_after += 1;
        };
        try c.std.testing.expectEqual(@as(usize, 0), r_rails_after);
    }
}

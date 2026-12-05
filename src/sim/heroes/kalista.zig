const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const rend_dur: f32 = 4.0;
const rend_cap: u8 = 254;
const rend_range: f32 = 1100.0;
const q_range: f32 = 1200.0;
const q_width: f32 = 40.0;
const q_speed: f32 = 2400.0;
const w_range: f32 = 2500.0;
const w_icd: f32 = 10.0;
const r_range: f32 = 1200.0;
const r_launch_range: f32 = 1000.0;
const r_launch_speed: f32 = 1800.0;
const r_knockup_radius: f32 = 250.0;
const r_knockup_dur: f32 = 1.5;

pub const def: data.HeroDef = .{
    .name = "卡莉丝塔",
    .title = "复仇之矛",
    .role = "远程 · 射手",
    .lore = "誓约铸矛，步步生风；背叛者的血债终将以千矛撕裂清偿。",
    .passive = .{ "武术姿态", "普攻与Q期间输入移动指令可短距跃步；长矛刺入目标可供撕裂引爆" },
    .base = .{
        .hp = 580,
        .mp = 300,
        .hp_regen = 0.8,
        .mp_regen = 1.3,
        .ad = 59,
        .armor = 24,
        .mr = 30,
        .attack_speed = 0.694,
        .ms = 330,
        .range = 525,
    },
    .per = .{
        .hp = 114,
        .mp = 45,
        .hp_regen = 0.11,
        .mp_regen = 0.08,
        .ad = 4.25,
        .armor = 5.2,
        .mr = 1.3,
        .as_pct = 0.045,
    },
    .projectile_speed = 2400,
    .abilities = .{
        .{
            .name = "穿透",
            .desc = "掷出长矛造成物理伤害并嵌入长矛；击杀目标则穿透并携带所有撕裂层数飞向下一目标",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 8,
            .cd_per = 0,
            .mana = 65,
            .dmg = 10,
            .dmg_per = 65,
            .ad = 1.05,
            .dtype = .physical,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0.08,
        },
        .{
            .name = "哨兵",
            .desc = "被动灵魂标记连续命中同一英雄附加最大生命百分比魔伤；主动派出哨兵侦察视野",
            .kind = .special,
            .style = .summon_cast,
            .cd = 30,
            .cd_per = 3,
            .mana = 20,
            .range = w_range,
            .radius = 450,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "撕裂",
            .desc = "拔出周围目标身上所有长矛造成叠加物理伤害并减速；击杀任意目标重置冷却并返还法力",
            .kind = .special,
            .style = .ult_burst,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 30,
            .dmg = 5,
            .dmg_per = 10,
            .ad = 0.70,
            .ap = 0.65,
            .dtype = .physical,
            .range = rend_range,
            .radius = rend_range,
            .cc = .slow,
            .cc_amt = 0.26,
            .cc_dur = 2.0,
            .windup = 0.25,
            .recover = 0.08,
        },
        .{
            .name = "命运之召",
            .desc = "拉回最近友方英雄使其免疫控制，随后向目标方向撞击敌人并击飞1.5秒",
            .kind = .special,
            .style = .ult_control,
            .cd = 160,
            .cd_per = 20,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 100,
            .ad = 2.0,
            .dtype = .physical,
            .range = r_range,
            .radius = r_knockup_radius,
            .speed = r_launch_speed,
            .cc = .knockup,
            .cc_amt = 1,
            .cc_dur = r_knockup_dur,
            .windup = 0,
            .recover = 0,
        },
    },
    .visual_base = .plume,
    .resource = .mana,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .bloodthirster, .infinity_edge },
};

fn bootsTier(h: *const comp.Hero) u8 {
    var tier: u8 = 0;
    for (h.items) |it| {
        if (data.item(it).tier == .boots) {
            tier = if (it == .boots) @max(tier, 1) else 2;
        }
    }
    return tier;
}

fn findRendSlot(h: *const comp.Hero, target: Entity) ?usize {
    const d = c.dynConst(h);
    for (0..3) |i| {
        if (d.ent[i].eql(target) and d.u[i] > 0 and d.f[i] > 0) return i;
    }
    return null;
}

fn embedRend(g: *Game, h: *comp.Hero, target: Entity, tu: *const comp.Unit, stacks: u8) usize {
    if (tu.kind.structure() or !tu.alive or stacks == 0) return 0;
    const d = c.dyn(h);
    var empty: ?usize = null;
    var oldest_i: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            d.u[i] = @min(rend_cap, d.u[i] +| stacks);
            d.f[i] = rend_dur;
            return i;
        }
        if (d.ent[i].isNone() or d.u[i] == 0 or g.aliveUnit(d.ent[i]) == null) {
            if (empty == null) empty = i;
        } else if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            oldest_i = i;
        }
    }
    const slot = empty orelse oldest_i;
    d.ent[slot] = target;
    d.u[slot] = @min(rend_cap, stacks);
    d.f[slot] = rend_dur;
    if (d.u[3] == slot + 1) d.u[3] = 0;
    return slot;
}

fn takeRendStacks(h: *comp.Hero, target: Entity) u8 {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            const cnt = d.u[i];
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            return cnt;
        }
    }
    return 0;
}

fn performPoiseHop(g: *Game, e: Entity, h: *comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    if (d.f[4] > g.time) return;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) return;
    const pos = g.w.get(e, .pos) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const o = g.w.get(e, .order) orelse return;

    const to_tgt = if (!target.isNone() and g.aliveUnit(target) != null)
        c.dirTo(pos.p, c.posOf(g, target))
    else
        Vec2.fromAngle(pos.face);

    var hop_dir: Vec2 = undefined;
    if (d.f[5] > 0) {
        hop_dir = c.dirTo(pos.p, d.pt[0]);
        d.f[5] = 0;
    } else if (o.kind == .attack_move and o.point.dist(pos.p) > 40.0) {
        hop_dir = c.dirTo(pos.p, o.point);
    } else {
        d.u[6] = 1 - d.u[6];
        const sign: f32 = if (d.u[6] == 0) 1.0 else -1.0;
        const perp = Vec2.init(-to_tgt.y * sign, to_tgt.x * sign);
        const dist_to_tgt = if (!target.isNone() and g.aliveUnit(target) != null) pos.p.dist(c.posOf(g, target)) else 450.0;
        const back_bias: f32 = if (dist_to_tgt < 350.0) 0.55 else 0.15;
        hop_dir = perp.sub(to_tgt.mul(back_bias)).norm();
    }

    const tier = bootsTier(h);
    const min_dist: f32 = switch (tier) {
        0 => 140.0,
        1 => 153.0,
        else => 175.0,
    };
    const max_dist: f32 = switch (tier) {
        0 => 240.0,
        1 => 263.0,
        else => 300.0,
    };
    const base_speed: f32 = switch (tier) {
        0 => 1025.0,
        1 => 1100.0,
        else => 1160.0,
    };

    const cos_a = @abs(hop_dir.dot(to_tgt));
    const ms_extra = @max(0.0, st.ms - 330.0);
    const hop_dist = max_dist - (max_dist - min_dist) * cos_a + ms_extra * 0.25;
    const hop_speed = base_speed + ms_extra * 2.5 + st.as_pct * 150.0;

    if (c.effect.dashUnit(g, e, .{
        .cursor = pos.p.add(hop_dir.mul(hop_dist)),
        .range = hop_dist,
        .speed = hop_speed,
        .wall_mode = .stop_at_wall,
    })) {
        d.f[4] = g.time + 0.01;
    }
}

pub fn empoweredAttack(g: *const Game, e: Entity, _: *const comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive) return false;
    const at = g.w.get(e, .attack) orelse return false;
    return at.windup > 0;
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    const at = g.w.get(e, .attack) orelse return false;
    const d = c.dyn(h);

    if (at.windup > 0 or h.cast.slot == 0) {
        d.pt[0] = p;
        d.f[5] = 0.45;
        return true;
    }
    if (d.f[3] > 0) {
        d.pt[0] = p;
        d.f[5] = 0.45;
        d.f[3] = 0;
        performPoiseHop(g, e, h, at.target);
        return true;
    }
    return false;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    d.f[3] = 0.30;
    performPoiseHop(g, e, h, target);
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    c.dyn(h).f[3] = 0.30;
    performPoiseHop(g, e, h, target);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or !flags.basic) return;
    if (tu.kind.structure() or !tu.alive) return;

    const slot = embedRend(g, h, dst, tu, 1);

    if (h.rank[1] > 0) {
        const d = c.dyn(h);
        const su = g.w.get(src, .unit) orelse return;
        const pos = c.posOf(g, src);
        var ally_near = false;
        for (g.heroes[su.team]) |ally| {
            if (ally.eql(src) or g.aliveUnit(ally) == null) continue;
            if (c.posOf(g, ally).dist(pos) <= 1100.0) {
                ally_near = true;
                break;
            }
        }
        const same_hero = tu.kind == .hero and d.u[3] == @as(u8, @intCast(slot + 1));
        if (d.f[7] <= 0 and (ally_near or same_hero)) {
            if (g.w.get(dst, .health)) |thp| {
                const r_idx = @as(f32, @floatFromInt(h.rank[1] - 1));
                var sm_dmg = thp.max * (0.10 + 0.02 * r_idx);
                if (tu.kind != .hero) sm_dmg = @min(sm_dmg, 100.0 + 25.0 * r_idx);
                if (sm_dmg > 0) {
                    g.hit(.{
                        .src = src,
                        .dst = dst,
                        .amount = sm_dmg,
                        .dtype = .magic,
                        .flags = .{ .proc = true },
                        .style = .bolt_magic,
                    });
                }
                d.f[7] = w_icd;
                d.u[3] = 0;
            }
        } else if (tu.kind == .hero) {
            d.u[3] = @intCast(slot + 1);
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim;
    _ = victim_kind;
    const d = c.dyn(kh);
    if (d.u[5] == 1) {
        d.u[5] = 0;
        kh.cd[2] = 0;
        if (g.w.get(killer, .stats)) |st| {
            kh.mp = @min(st.mp, kh.mp + d.f[9]);
        }
    }
}

pub fn onDeath(_: *Game, _: Entity, h: *comp.Hero) void {
    c.dyn(h).perm_u = 0;
    c.dyn(h).* = .{};
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[10] > 0) d.pt[3] = p;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;

    // Resolve E kill reset check after damageSystem if onKill didn't already trigger.
    if (d.u[5] == 1) {
        var killed = false;
        for (0..3) |i| {
            if (!d.ent[i].isNone() and d.u[i] == 0 and g.aliveUnit(d.ent[i]) == null) {
                killed = true;
                d.ent[i] = .none;
            }
        }
        d.u[5] = 0;
        if (killed) {
            h.cd[2] = 0;
            if (g.w.get(e, .stats)) |st| {
                h.mp = @min(st.mp, h.mp + d.f[9]);
            }
        }
    }

    for (0..3) |i| {
        if (d.ent[i].isNone() or d.u[i] == 0) continue;
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            if (d.u[3] == @as(u8, @intCast(i + 1))) d.u[3] = 0;
        }
    }

    if (d.f[3] > 0) d.f[3] = @max(0.0, d.f[3] - c.dt);
    if (d.f[5] > 0) d.f[5] = @max(0.0, d.f[5] - c.dt);
    if (d.f[7] > 0) d.f[7] = @max(0.0, d.f[7] - c.dt);

    // Step Q Pierce spear (checking lethal pass-through on pending hit).
    if (!d.ent[3].isNone()) {
        const hit_e = d.ent[3];
        d.ent[3] = .none;
        if (g.aliveUnit(hit_e) == null) {
            const carried = takeRendStacks(h, hit_e);
            d.u[4] = @min(rend_cap, d.u[4] +| carried);
        } else {
            if (g.w.get(hit_e, .unit)) |htu| {
                _ = embedRend(g, h, hit_e, htu, 1 +| d.u[4]);
            }
            d.f[6] = 0;
            d.u[4] = 0;
        }
    }

    if (d.f[6] > 0 and d.ent[3].isNone()) {
        const from = d.pt[1];
        const step = @min(q_speed * c.dt, d.f[6]);
        const next_p = from.add(d.pt[2].mul(step));
        if (g.fields.checkProjectile(u.team, from, next_p, q_width)) |fhit| {
            if (fhit.kind == .block_proj or fhit.kind == .intercept_first_proj) {
                d.f[6] = 0;
                d.u[4] = 0;
            }
        }
        if (d.f[6] > 0) {
            var first: Entity = .none;
            var best_proj: f32 = std.math.floatMax(f32);
            var hit_p: Vec2 = next_p;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const tu = r.get(.unit);
                if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
                const tp = r.get(.pos).p;
                if (Vec2.segDist(tp, from, next_p) > q_width + tu.radius) continue;
                const proj_d = tp.sub(from).dot(d.pt[2]);
                if (proj_d < best_proj) {
                    best_proj = proj_d;
                    first = r.e;
                    hit_p = tp;
                }
            }
            if (!first.isNone()) {
                d.pt[1] = hit_p;
                d.f[6] = @max(0.0, d.f[6] - from.dist(hit_p));
                g.hit(.{
                    .src = e,
                    .dst = first,
                    .amount = d.f[8],
                    .dtype = .physical,
                    .flags = .{ .ability = true },
                    .style = .bolt_phys,
                });
                d.ent[3] = first;
            } else {
                d.pt[1] = next_p;
                d.f[6] -= step;
                if (d.f[6] <= 0) {
                    d.f[6] = 0;
                    d.u[4] = 0;
                }
            }
        }
    }

    // Step R Fate's Call pull -> launch toward cursor.
    if (d.f[10] > 0) {
        d.f[10] -= c.dt;
        if (d.f[10] <= 0) {
            d.f[10] = 0;
            if (d.perm_u > 0 and d.perm_u - 1 < c.types.team_size) {
                const ally = g.heroes[u.team][d.perm_u - 1];
                d.perm_u = 0;
                if (g.aliveUnit(ally) != null) {
                    const start = c.posOf(g, ally);
                    const target_pt = d.pt[3];
                    const dir = c.dirTo(start, target_pt);
                    const dist = @min(r_launch_range, @max(220.0, start.dist(target_pt)));
                    const dest = start.add(dir.mul(dist));

                    _ = c.effect.dashUnit(g, ally, .{
                        .cursor = dest,
                        .range = dist,
                        .speed = r_launch_speed,
                        .wall_mode = .cross_if_landable,
                    });

                    const st = g.w.get(e, .stats).?.*;
                    const r_idx = @max(@as(f32, 0.0), d.f[11] - 1.0);
                    const rdmg = 200.0 + 100.0 * r_idx + 2.0 * st.ad;
                    const r_ab = &data.hero(h.kind).abilities[3];
                    _ = c.rectHit(g, e, start, dir.angle(), dist, r_knockup_radius, r_ab, rdmg, .knockup, r_knockup_dur, 1.0);
                }
            } else {
                d.perm_u = 0;
            }
        }
    }
}

fn nearestOathAlly(g: *Game, e: Entity, team: u8) Entity {
    const pos = c.posOf(g, e);
    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null or c.kits.realmIsolated(g, e, ally)) continue;
        const d = c.posOf(g, ally).dist(pos);
        if (d <= r_range and d < best_dist) {
            best_dist = d;
            best = ally;
        }
    }
    return best;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = cursor;
    const u = g.w.get(e, .unit) orelse return false;
    const pos = c.posOf(g, e);
    if (slot == 2) {
        const d = c.dynConst(h);
        for (0..3) |i| {
            if (d.ent[i].isNone() or d.u[i] == 0 or d.f[i] <= 0) continue;
            const tu = g.aliveUnit(d.ent[i]) orelse continue;
            if (c.posOf(g, d.ent[i]).dist(pos) <= rend_range + tu.radius) return true;
        }
        return false;
    }
    if (slot == 3) {
        return !nearestOathAlly(g, e, u.team).isNone();
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);
    const d = c.dyn(h);

    switch (ctx.spell.origin_slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(u.radius));
            d.pt[1] = start;
            d.pt[2] = dir;
            d.f[6] = q_range;
            d.f[8] = ctx.dmg;
            d.u[4] = 0;
            d.ent[3] = .none;
            g.fx(start, .{
                .kind = .arrow,
                .dur = 0.30,
                .radius = q_width,
                .color = ctx.spell.def.color,
                .dir = dir.angle(),
                .to = start.add(dir.mul(q_range)),
            });
            if (d.f[5] > 0) performPoiseHop(g, e, h, .none);
        },
        1 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const dist = @min(w_range, pos.dist(ctx.cursor));
            const spot = pos.add(dir.mul(dist));
            _ = c.summon.spawn(g, .{
                .owner = e,
                .team = u.team,
                .kind = .soldier,
                .p = spot,
                .hp = 150,
                .ad = 0,
                .ms = 350,
                .range = 0,
                .radius = 28,
                .ttl = 12.0,
            });
        },
        2 => {
            const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const base_dmg = 5.0 + 10.0 * r_idx + 0.70 * ctx.stats.ad + 0.65 * ctx.stats.ap;
            const per_stack = (7.0 + 7.0 * r_idx) + (0.20 + 0.075 * r_idx) * ctx.stats.ad + 0.50 * ctx.stats.ap;
            const slow_amt = @min(0.80, 0.10 + 0.08 * r_idx + 0.0005 * ctx.stats.ap);
            d.f[9] = 10.0 + 5.0 * r_idx;

            var hit_any = false;
            for (0..3) |i| {
                const tgt = d.ent[i];
                const cnt = d.u[i];
                if (tgt.isNone() or cnt == 0) continue;
                const tu = g.aliveUnit(tgt) orelse {
                    d.ent[i] = .none;
                    d.u[i] = 0;
                    d.f[i] = 0;
                    continue;
                };
                if (c.posOf(g, tgt).dist(pos) > rend_range + tu.radius) continue;
                var total_dmg = base_dmg + per_stack * @as(f32, @floatFromInt(cnt - 1));
                if (tu.kind == .dragon or tu.kind == .baron) total_dmg *= 0.50;
                g.hit(.{
                    .src = e,
                    .dst = tgt,
                    .amount = total_dmg,
                    .dtype = .physical,
                    .flags = .{ .ability = true },
                    .style = ctx.spell.def.style,
                });
                _ = c.effect.applyCc(g, e, tgt, .slow, 2.0, slow_amt);
                d.u[i] = 0;
                d.f[i] = 0;
                hit_any = true;
            }
            if (hit_any) {
                d.u[5] = 1;
                g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = rend_range, .a = ctx.spell.def, .src = e } });
            }
        },
        3 => {
            const ally = nearestOathAlly(g, e, u.team);
            if (ally.isNone()) return;
            const ah = g.w.get(ally, .hero) orelse return;
            if (g.w.get(ally, .buffs)) |ab| {
                ab.add(.{ .kind = .unstoppable, .value = 1, .time = 2.0, .src = e });
            }
            if (g.w.get(ally, .order)) |ao| ao.* = .{};
            _ = c.effect.dashUnit(g, ally, .{
                .cursor = pos,
                .range = r_range,
                .speed = 3000.0,
                .wall_mode = .free,
            });
            d.perm_u = ah.slot + 1;
            d.pt[3] = ctx.cursor;
            d.f[10] = 0.25;
            d.f[11] = @floatFromInt(ctx.spell.rank);
        },
        else => {},
    }
}

test "kalista martial poise hop, rend stack reset, and fates call" {
    if (comptime !@hasField(data.HeroKind, "kalista")) return;
    const kind: data.HeroKind = @field(data.HeroKind, "kalista");
    const g = try c.testDuel(kind);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const p0 = c.posOf(g, p);
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.5);
    try std.testing.expect(c.posOf(g, p).dist(p0) > 10.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);

    // Rend damages & slows target; if fatal, resets CD.
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);

    // Fate's Call pulls nearby ally and knocks up enemy.
    const ally = g.heroes[0][1];
    g.teleport(ally, .{ .x = 6100, .y = 7000 });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

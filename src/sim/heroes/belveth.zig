const c = @import("common.zig");

const r_radius: f32 = 450.0;
const r_passive_dmg = [_]f32{ 6, 8, 10 };

pub const def: c.data.HeroDef = .{
    .name = "卑尔维斯",
    .title = "虚空女皇",
    .role = "斗士",
    .lore = "虚空女皇吞噬万物的记忆与血肉，以随战斗无限叠升的攻速和虚空突涌碾碎战场。",
    .passive = .{ "死亡之紫", "攻速比常人快36%且无每级成长，普攻与命中特效造成75%伤害；施法叠2层紫罗兰（至多6层）获额外攻速与幽灵体；参与击杀大型小兵、野怪或英雄永久叠加攻速。" },
    .base = .{ .hp = 610, .mp = 0, .hp_regen = 1.2, .mp_regen = 0, .ad = 60, .armor = 32, .mr = 32, .attack_speed = 0.85, .ms = 340, .range = 150 },
    .per = .{ .hp = 121.46, .hp_regen = 0.1388, .ad = 1.735, .armor = 5.437, .mr = 2.371 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .botrk, .trinity_force, .berserkers, .deaths_dance, .stridebreaker, .jaksho },
    .abilities = .{
        .{ .name = "虚空突涌", .desc = "向指定象限突进并斩击沿途敌人，每个方向拥有独立冷却（受额外攻速缩短）；首个目标可暴击并触发攻击特效。", .kind = .special, .style = .dash_strike, .cd = 0.15, .mana = 0, .dmg = 0, .dmg_per = 5, .ad = 1.0, .dtype = .physical, .range = 400, .radius = 100, .speed = 800, .windup = 0, .recover = 0.12 },
        .{ .name = "天翻地覆", .desc = "甩尾重击直线敌人造成魔法伤害、击飞0.75秒与减速50%；命中英雄刷新对应方向虚空突涌冷却。", .kind = .special, .style = .zone_magic, .cd = 12, .cd_per = 1, .mana = 0, .dmg = 70, .dmg_per = 40, .ap = 1.25, .dtype = .magic, .range = 660, .radius = 100, .windup = 0.50, .recover = 0.20 },
        .{ .name = "皇室漩涡", .desc = "原地引导1秒获得减伤与生命偷取，快速斩击范围内生命百分比最低的敌人；0.75秒后可提前重施。", .kind = .special, .style = .arc_slash, .cd = 20, .cd_per = 1, .mana = 0, .dmg = 6, .dmg_per = 1, .ad = 0.08, .dtype = .physical, .range = 500, .radius = 500, .windup = 0, .recover = 0.15 },
        .{ .name = "无尽盛宴", .desc = "被动：连击同一目标叠真实伤害。主动：吞噬虚空珊瑚回复生命、引爆真实伤害并进入真实形态。", .kind = .special, .style = .ult_burst, .cd = 1, .mana = 0, .dmg = 150, .dmg_per = 50, .ap = 1.0, .dtype = .true_damage, .range = 500, .radius = r_radius, .windup = 0, .recover = 0.20 },
    },
};

fn qDirIdx(from: c.Vec2, to: c.Vec2) usize {
    const d = to.sub(from);
    return if (d.x >= 0 and d.y >= 0) 0 else if (d.x < 0 and d.y >= 0) 1 else if (d.x < 0 and d.y < 0) 2 else 3;
}
fn baseAdAtLevel(level: u8) f32 {
    return def.base.ad + def.per.ad * @as(f32, @floatFromInt(level -| 1));
}
fn clearE(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.f[4] = 0;
    d.f[5] = 0;
    d.ent[0] = .none;
    g.fields.clearSlot(g, e, 2);
}
fn halt(g: *c.Game, e: c.Entity) void {
    if (c.mov(g, e)) |m| c.movement.stop(m);
    if (c.ord(g, e)) |o| o.* = .{};
}

pub fn ghost(h: *const c.comp.Hero) bool {
    return h.kit.dyn.stacks.count > 0 or h.kit.dyn.f[8] > 0;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.kit.dyn.f[8] > 0) 50.0 else 0.0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    s.attack_speed *= 1.36;
    if (d.stacks.count > 0) s.as_pct += c.effect.levelLerp(h.level, 0.20, 0.4314);
    if (d.perm_u > 0) s.as_pct += @as(f32, @floatFromInt(d.perm_u)) * c.effect.levelLerp(h.level, 0.0028, 0.01);
    if (d.f[4] > 0) s.lifesteal = s.lifesteal * 2.0 + 0.20;
    if (d.f[8] > 0) {
        s.hp += d.f[9];
        s.ms += d.f[10];
    }
}
pub fn damageMult(h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    return if (c.dynConst(h).f[4] > 0) 1.0 - ([_]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 })[c.rankIdx(h.rank[2], 5)] else 1.0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, _: *c.comp.Hero) c.kit_api.BasicAttackMod {
    const st = c.st(g, e) orelse return .{};
    return .{ .bonus = -st.ad * 0.25 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    _ = d.stacks.consume(1);
    if (h.rank[3] > 0) {
        const tu = c.unit(g, target) orelse return;
        if (!tu.kind.structure()) {
            if (d.ent[1].eql(target)) d.u[2] +|= 1 else {
                d.ent[1] = target;
                d.u[2] = 1;
            }
            const st = c.st(g, e) orelse return;
            const per_stack = r_passive_dmg[c.rankIdx(h.rank[3], 3)] + 0.12 * @max(0.0, st.ad - baseAdAtLevel(h.level));
            g.hit(.{ .src = e, .dst = target, .amount = @as(f32, @floatFromInt(d.u[2])) * per_stack, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .ult_burst });
        }
    }
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    _ = h.kit.dyn.stacks.add(6, 5.0);
    _ = h.kit.dyn.stacks.add(6, 5.0);
}

fn spawnVoidCoral(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, vp: c.Vec2, is_epic: bool) void {
    const d = c.dyn(kh);
    d.pt[0] = vp;
    d.f[7] = 15.0;
    d.u[3] = if (is_epic) 1 else 0;
    g.fields.clearSlot(g, killer, 3);
    _ = c.spawnZone(g, killer, vp, 110, 15.0, .{ .dtype = .true_damage, .slot = 3 });
}

pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    switch (victim_kind) {
        .siege, .blue_buff, .wolf_big, .wolf, .turtle, .red_buff, .hen_big, .hen, .bug_big, .bug => kh.kit.dyn.perm_u +|= 1,
        .dragon, .baron => {
            kh.kit.dyn.perm_u +|= 2;
            spawnVoidCoral(g, killer, kh, c.posOf(g, victim), true);
        },
        else => {},
    }
    if (kh.kit.dyn.f[8] > 0 and (victim_kind == .melee or victim_kind == .ranged or victim_kind == .siege)) {
        c.summon.killOldest(g, killer, 1, 5);
        _ = c.summon.spawn(g, .{ .owner = killer, .team = c.teamOf(g, killer), .kind = .pet, .p = c.posOf(g, victim), .hp = 260, .ad = 18, .ms = 390, .range = 125, .ttl = 20.0, .tag = 1 });
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const kh = c.hero(g, killer) orelse return;
    kh.kit.dyn.perm_u +|= 2;
    spawnVoidCoral(g, killer, kh, c.posOf(g, victim), false);
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    const d = c.dynConst(c.hero(g, e) orelse return false);
    return d.f[4] > 0 or d.f[11] > 0;
}

fn findQTarget(d: *const c.kits.DynState, pos: c.Vec2, cursor: ?c.Vec2) bool {
    return if (cursor) |cur| d.f[qDirIdx(pos, cur)] <= 0 else (d.f[0] <= 0 or d.f[1] <= 0 or d.f[2] <= 0 or d.f[3] <= 0);
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    const d = c.dynConst(h);
    if (d.f[11] > 0) return false;
    if (slot == 0) return findQTarget(d, c.posOf(g, e), cursor);
    if (slot == 3) return d.f[7] > 0 and c.posOf(g, e).dist(d.pt[0]) <= 500.0;
    return true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    const d = c.dyn(h);
    if (d.f[11] > 0) return true;
    if (d.f[4] > 0) {
        if (slot == 2) {
            if (d.f[5] >= 0.75) clearE(g, e, d);
            return true;
        }
        if (c.abilities.ready(h, slot) and canCast(g, e, h, slot, cursor)) {
            clearE(g, e, d);
            return false;
        }
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const st = ctx.stats;
    switch (ctx.slot) {
        0 => {
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const q_haste = st.haste + 0.25 * @max(0.0, st.as_pct) * 100.0;
            d.f[qDirIdx(pos, ctx.cursor)] = ([_]f32{ 16, 15, 14, 13, 12 })[r_idx] * 100.0 / (100.0 + q_haste);
            const dashed = c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 400.0, .speed = ([_]f32{ 800, 850, 900, 950, 1000 })[r_idx] + st.ms, .wall_mode = if (d.f[8] > 0) .cross_if_landable else .stop_at_wall });
            if (dashed) d.u[5] = 1;
            const m = c.mov(g, e);
            const end = if (dashed) pos.add(m.?.dash_vel.mul(m.?.dash_t)) else pos.add(c.dirTo(pos, ctx.cursor).mul(400.0));
            const delta = end.sub(pos);
            const dir = delta.norm();
            const targets = c.effect.queryRect(g, e, team, pos, dir.angle(), @max(100.0, delta.len()), 100.0, .{});
            var first: c.Entity = .none;
            var first_proj: f32 = c.std.math.floatMax(f32);
            for (targets.slice()) |dst| {
                const dp = c.posOf(g, dst).sub(pos).dot(dir);
                if (dp < first_proj) {
                    first_proj = dp;
                    first = dst;
                }
            }
            const monster_bonus = ([_]f32{ 55, 65, 75, 85, 95 })[r_idx];
            const minion_mult = ([_]f32{ 0.60, 0.70, 0.80, 0.90, 1.00 })[r_idx];
            for (targets.slice()) |dst| {
                const tu = c.unit(g, dst) orelse continue;
                var q_dmg = ctx.dmg;
                if (tu.kind.wild()) q_dmg += monster_bonus else if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) q_dmg *= minion_mult;
                var flags: c.comp.DamageFlags = .{ .ability = true };
                if (dst.eql(first)) {
                    flags.basic = true;
                    if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
                        q_dmg *= (2.30 + st.crit_dmg);
                        flags.crit = true;
                    }
                }
                g.hit(.{ .src = e, .dst = dst, .amount = q_dmg, .dtype = .physical, .flags = flags, .style = .dash_strike });
            }
            if (c.atk(g, e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        1 => {
            const w_dmg = ctx.dmg + @max(0.0, st.ad - baseAdAtLevel(h.level));
            const slow_dur = ([_]f32{ 1.25, 1.50, 1.75, 2.00, 2.25 })[c.rankIdx(ctx.spell.rank, 5)];
            const dir = c.dirTo(pos, ctx.cursor);
            const dir_ang = dir.angle();
            var hit_hero = false;
            for (c.effect.queryRect(g, e, team, pos, dir_ang, 660.0, 100.0, .{}).slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = w_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                _ = c.applyCc(g, e, dst, .knockup, 0.75, 0);
                _ = c.applyCc(g, e, dst, .slow, slow_dur, 0.50);
                if (c.unit(g, dst)) |tu| hit_hero = hit_hero or tu.kind == .hero;
            }
            if (hit_hero) d.f[qDirIdx(pos, ctx.cursor)] = 0;
            const seg_start = pos.add(dir.mul(55.0));
            g.fields.clearSlot(g, e, 1);
            if (c.spawnZone(g, e, seg_start, 100.0, 0.65, .{ .slot = 1 })) |f| {
                f.shape = .segment;
                f.p2 = pos.add(dir.mul(660.0));
                f.half_width = 100.0;
                f.dir = dir_ang;
            }
            g.emit(.{ .area = .{ .p = pos, .dir = dir_ang, .radius = 660.0, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            d.f[4] = 1.0;
            d.f[5] = 0.0;
            d.f[6] = 0.12;
            d.ent[0] = findLowestPctEnemy(g, e, team, pos, 500.0);
            halt(g, e);
            g.fields.clearSlot(g, e, 2);
            _ = c.spawnZone(g, e, pos, 500.0, 1.0, .{ .dtype = .physical, .slot = 2, .follow_owner = true });
        },
        3 => {
            if (d.f[7] <= 0 or d.f[11] > 0) return;
            const coral_pos = d.pt[0];
            const is_epic = d.u[3] == 1;
            d.f[7] = 0;
            g.fields.clearSlot(g, e, 3);
            _ = c.dashUnit(g, e, .{ .cursor = coral_pos, .range = 500.0, .speed = 1800.0, .wall_mode = .cross_if_landable });
            d.f[11] = 1.0;
            d.pt[0] = coral_pos;
            d.u[1] = ctx.spell.rank;
            d.u[3] = if (is_epic) 1 else 0;
            d.u[4] = 0;
            h.cast_lock = 1.0;
            g.fx(coral_pos, .{ .kind = .telegraph_ring, .dur = 1.0, .radius = r_radius, .team = team, .color = c.style.vfx_pal.violet });
        },
        else => {},
    }
}

fn findLowestPctEnemy(g: *c.Game, e: c.Entity, team: u8, pos: c.Vec2, radius: f32) c.Entity {
    var best: c.Entity = .none;
    var best_pct: f32 = 2.0;
    var best_dist: f32 = c.std.math.floatMax(f32);
    for (c.effect.queryCircle(g, e, team, pos, radius, .{}).slice()) |dst| {
        const dhp = c.hp(g, dst) orelse continue;
        const pct = if (dhp.max > 0) dhp.hp / dhp.max else 1.0;
        const dist = c.posOf(g, dst).dist(pos);
        if (pct < best_pct - 1e-4 or (@abs(pct - best_pct) <= 1e-4 and dist < best_dist)) {
            best_pct = pct;
            best_dist = dist;
            best = dst;
        }
    }
    return best;
}

fn detonateR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const st = c.st(g, e) orelse return;
    const d = c.dyn(h);
    const coral_pos = d.pt[0];
    const is_epic = d.u[3] == 1;
    const rank = @max(@as(u8, 1), d.u[1]);
    const r_idx = c.rankIdx(rank, 3);
    d.u[1] = 0;
    d.u[3] = 0;
    d.u[4] = 0;
    const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
    _ = c.healUnit(g, e, e, ([_]f32{ 100, 150, 200 })[r_idx] + 1.20 * bonus_ad + 1.20 * st.ap);
    d.f[8] = if (is_epic) 180.0 else 60.0;
    d.f[9] = ([_]f32{ 100, 150, 200 })[r_idx] + 1.20 * bonus_ad + 1.00 * st.ap;
    d.f[10] = ([_]f32{ 25, 50, 75 })[r_idx];
    const r_def = &def.abilities[3];
    const base_dmg = r_def.damage(rank, st.*);
    const missing_pct = ([_]f32{ 0.25, 0.30, 0.35 })[r_idx];
    for (c.effect.queryCircle(g, e, u.team, coral_pos, r_radius, .{}).slice()) |dst| {
        const dhp = c.hp(g, dst) orelse continue;
        g.hit(.{ .src = e, .dst = dst, .amount = base_dmg + @max(0.0, dhp.max - dhp.hp) * missing_pct, .dtype = .true_damage, .flags = .{ .ability = true }, .style = .ult_burst });
        _ = c.applyCc(g, e, dst, .slow, 0.75, 0.99);
    }
    g.emit(.{ .area = .{ .p = coral_pos, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = r_radius, .a = r_def, .src = e } });
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (h.cast.slot == 1) {
        if (d.u[0] == 0) {
            d.u[0] = 1;
            const p = c.posOf(g, e);
            const w_dir = c.dirTo(p, h.cast.at);
            g.fx(p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = 660.0, .width = 100.0, .dir = w_dir.angle(), .to = p.add(w_dir.mul(660.0)), .team = c.teamOf(g, e), .color = c.style.vfx_pal.violet });
        }
    } else d.u[0] = 0;
    for (0..4) |i| c.tickDown(&d.f[i], c.dt);
    d.stacks.tick(c.dt);
    if (c.tickWindow(&d.f[7])) g.fields.clearSlot(g, e, 3);
    if (c.tickWindow(&d.f[8])) {
        d.f[9] = 0;
        d.f[10] = 0;
    }
    if (d.u[5] != 0 and !(if (c.mov(g, e)) |m| m.dash_t > 0 else false)) d.u[5] = 0;
    if (d.f[11] > 0) {
        if (g.aliveUnit(e) == null) {
            d.f[11] = 0;
            d.u[1] = 0;
            d.u[3] = 0;
            d.u[4] = 0;
        } else {
            if (!(if (c.mov(g, e)) |m| m.dash_t > 0 else false)) {
                if (c.mov(g, e)) |m| c.movement.stop(m);
                if (d.u[4] == 0) {
                    d.u[4] = 1;
                    g.emit(.{ .area = .{ .p = d.pt[0], .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = r_radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
                }
            }
            if (c.ord(g, e)) |o| o.* = .{};
            if (c.tickWindow(&d.f[11])) detonateR(g, e, h);
        }
    }
    if (d.f[4] > 0) {
        if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) {
            clearE(g, e, d);
            return;
        };
        halt(g, e);
        const st = c.st(g, e).?.*;
        const team = c.teamOf(g, e);
        const pos = c.posOf(g, e);
        const slash_interval = 1.0 / (6.0 + @floor(@max(0.0, st.as_pct) * 3.0));
        c.tickDown(&d.f[4], c.dt);
        d.f[5] += c.dt;
        d.f[6] += c.dt;
        while (d.f[6] >= slash_interval) {
            d.f[6] -= slash_interval;
            const best = findLowestPctEnemy(g, e, team, pos, 500.0);
            d.ent[0] = best;
            if (!best.isNone()) {
                const dhp = c.hp(g, best).?;
                const miss_frac = c.std.math.clamp(1.0 - (if (dhp.max > 0) dhp.hp / dhp.max else 1.0), 0.0, 1.0);
                var slash_dmg = (([_]f32{ 6, 7, 8, 9, 10 })[c.rankIdx(h.rank[2], 5)] + 0.08 * st.ad) * (1.0 + 3.0 * miss_frac);
                if (c.unit(g, best).?.kind.wild()) slash_dmg *= 1.5;
                var flags: c.comp.DamageFlags = .{ .basic = true };
                if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
                    slash_dmg *= (1.75 + st.crit_dmg);
                    flags.crit = true;
                }
                g.hit(.{ .src = e, .dst = best, .amount = slash_dmg, .dtype = .physical, .flags = flags, .style = .arc_slash });
                const best_p = c.posOf(g, best);
                const slash_ang = c.dirTo(pos, best_p).angle();
                d.u[6] +%= 1;
                const wobble: f32 = if ((d.u[6] & 1) == 0) 0.24 else -0.24;
                g.emit(.{ .area = .{ .p = pos, .dir = slash_ang + wobble * 0.5, .radius = pos.dist(best_p), .a = &def.abilities[2], .src = e, .variant = 1 } });
                g.emit(.{ .area = .{ .p = best_p, .dir = slash_ang + wobble, .radius = 90.0, .a = &def.abilities[2], .src = e, .variant = 0 } });
            }
        }
        if (d.f[4] <= 0) {
            d.ent[0] = .none;
            g.fields.clearSlot(g, e, 2);
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (ctx.dist < ctx.a.range + 120 and canCast(ctx.g, ctx.e, ctx.h, 0, ctx.tp)) ctx.cast(ctx.tp) else false,
        1 => c.aiLead(ctx, ctx.a.range * 0.9, 0.15),
        2 => if (d.f[4] <= 0 and ctx.dist <= ctx.a.radius * 0.85 and (ctx.ehp.hp < ctx.ehp.max * 0.7 or my_hp.hp < my_hp.max * 0.75)) ctx.cast(ctx.tp) else false,
        3 => if (d.f[7] > 0 and ctx.p.dist(d.pt[0]) <= ctx.a.range) ctx.cast(d.pt[0]) else false,
        else => false,
    };
}

fn belRig(fx: f32, fy: f32) !c.Rig {
    var r = try c.Rig.init(.belveth);
    r.maxFoe();
    r.foeAt(fx, fy);
    r.run(0.05);
    return r;
}

fn hasSlotField(r: *const c.Rig, slot: u8) bool {
    for (r.g.fields.list) |f| if (f.kind != .none and f.owner.eql(r.me) and f.slot == slot) return true;
    return false;
}

test "belveth passive reduces basic attack to 75% and stacks AS on cast and kill" {
    var r = try belRig(6490, 7000);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const base_as = c.st(r.g, r.me).?.as_pct;
    r.cast(0, .{ .x = 6500, .y = 7100 });
    r.run(0.2);
    r.stop();
    const h = c.hero(r.g, r.me).?;
    try expect(h.kit.dyn.stacks.count == 2 and ghost(h) and c.st(r.g, r.me).?.as_pct > base_as + 0.35);
    r.meAt(6400, 7000);
    r.foeAt(6490, 7000);
    const foe_hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.35);
    r.stop();
    const dmg = foe_hp0 - r.foeHp(r.foe);
    const exp75 = c.combat.mitigate(c.st(r.g, r.me).?.ad * 0.75, .physical, c.st(r.g, r.me).?.*, c.st(r.g, r.foe).?.*);
    const r_true = if (h.rank[3] > 0) r_passive_dmg[c.rankIdx(h.rank[3], 3)] else 0;
    try expect(h.kit.dyn.stacks.count == 1 and dmg > 0 and dmg <= exp75 + r_true + 2.0);
    const siege = r.g.spawnMinion(.siege, 1, 1, .{ .x = 6480, .y = 7000 }, false);
    r.tick();
    onKill(r.g, r.me, h, siege, .siege);
    try expect(h.kit.dyn.perm_u == 1);
}

test "belveth Q directional cooldowns and attack reset, W knockup resets Q dir" {
    var r = try belRig(6520, 7120);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.attack(r.foe);
    r.run(0.3);
    r.stop();
    r.cast(0, .{ .x = 6600, .y = 7200 });
    r.run(0.2);
    try expect(c.atk(r.g, r.me).?.cd <= 0);
    r.run(0.3);
    const h = c.hero(r.g, r.me).?;
    try expect(h.kit.dyn.u[5] == 0 and h.kit.dyn.f[0] > 1.0 and !canCast(r.g, r.me, h, 0, .{ .x = 6700, .y = 7300 }) and canCast(r.g, r.me, h, 0, .{ .x = 6200, .y = 6800 }));
    r.foeAt(6650, 7250);
    const foe_hp0 = r.foeHp(r.foe);
    r.cast(1, .{ .x = 6700, .y = 7300 });
    r.run(0.15);
    try expect(r.hasFx(.telegraph_rect) and r.foeHp(r.foe) >= foe_hp0 and !r.hasBuff(r.foe, .knockup));
    r.run(0.45);
    try expect(r.foeHp(r.foe) < foe_hp0 and r.hasBuff(r.foe, .knockup) and h.kit.dyn.f[0] == 0 and hasSlotField(&r, 1));
}

test "belveth E channels slashes with DR, lifesteal, and recast after 0.75s" {
    var r = try belRig(6520, 7000);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    c.hp(r.g, r.me).?.hp -= 400;
    const hp0 = r.myHp();
    const heal0 = h.healing_done;
    const foe_hp0 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.2);
    try expect(h.kit.dyn.f[4] > 0 and damageMult(h, .physical) < 0.6 and hasSlotField(&r, 2));
    r.cast(2, r.foePos());
    r.run(0.6);
    r.cast(2, r.foePos());
    r.run(0.05);
    try expect(h.kit.dyn.f[4] == 0 and !hasSlotField(&r, 2) and r.foeHp(r.foe) < foe_hp0 and r.myHp() > hp0 and h.healing_done > heal0);
}

test "belveth R consumes Void Coral for True Form, explosion, and passive true dmg" {
    var r = try belRig(6520, 7000);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    try expect(!canCast(r.g, r.me, h, 3, null));
    c.hp(r.g, r.foe).?.hp = 10;
    r.g.hit(.{ .src = r.me, .dst = r.foe, .amount = 200, .dtype = .true_damage });
    r.run(0.1);
    try expect(h.kit.dyn.f[7] > 0 and h.kit.dyn.perm_u == 2 and hasSlotField(&r, 3));
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 6580, .y = 7000 });
    r.run(0.05);
    const foe2_hp0 = r.foeHp(foe2);
    const max_hp0 = c.hp(r.g, r.me).?.max;
    r.cast(3, h.kit.dyn.pt[0]);
    r.run(0.25);
    try expect(r.hasFx(.telegraph_ring) and h.kit.dyn.f[11] > 0 and h.kit.dyn.u[4] == 1 and r.foeHp(foe2) == foe2_hp0);
    r.run(0.90);
    try expect(h.kit.dyn.f[8] > 30.0 and h.kit.dyn.u[4] == 0 and extraRange(h) == 50.0 and c.hp(r.g, r.me).?.max > max_hp0 and r.foeHp(foe2) < foe2_hp0);
    r.meAt(6500, 7000);
    r.attack(foe2);
    r.run(0.75);
    r.stop();
    try expect(h.kit.dyn.u[2] >= 2);
}

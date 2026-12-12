const c = @import("common.zig");

pub const def: c.data.HeroDef = .{
    .name = "贝蕾亚",
    .title = "受约束的饥饿",
    .role = "冲阵战士",
    .lore = "挣脱血石枷锁的饥饿血魔，在血之狂怒中失控噬咬猎物，并以赤红诅咒维系不灭生机。",
    .passive = .{ "赤红诅咒", "无基础生命回复，随已损失生命值与额外生命提升所有治疗效果；普攻与技能施加5秒流血（至多5层）并回复生命，目标流血期间阵亡则吸取剩余伤害125%的生命。" },
    .base = .{ .hp = 625, .mp = 0, .hp_regen = 0, .mp_regen = 0, .ad = 60, .armor = 30, .mr = 32, .attack_speed = 0.644, .ms = 340, .range = 125 },
    .per = .{ .hp = 109.893, .hp_regen = 0, .ad = 2.892, .armor = 5.205, .mr = 2.371, .as_pct = 0.02 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .none,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .sundered_sky, .black_cleaver, .merc_treads, .deaths_dance, .steraks_gage, .spirit_visage },
    .abilities = .{
        .{ .name = "头部冲撞", .desc = "消耗5%当前生命，跃向目标单位造成物理伤害、触发攻击特效、眩晕0.85秒并削减双抗5秒，同时重置普攻计时。", .kind = .special, .style = .dash_strike, .cd = 13, .cd_per = 1, .mana = 0, .dmg = 60, .dmg_per = 25, .ap = 0.60, .dtype = .physical, .range = 475, .windup = 0, .recover = 0.15 },
        .{ .name = "血之狂怒", .desc = "消耗5%当前生命向前突进并进入5秒血之狂怒，攻速移速提升且普攻无法取消前摇并溅射；可重施零食攻击强化下次噬咬回血。", .kind = .special, .style = .buff_haste, .cd = 14, .cd_per = 1, .mana = 0, .range = 300, .radius = 1000, .windup = 0, .recover = 0.15 },
        .{ .name = "寒冰尖啸", .desc = "消耗5%当前生命并解除狂怒，蓄力最多1秒获得35%减伤与持续回血；释放造成魔法伤害与80%减速，满蓄击退撞墙造成额外伤害与眩晕。", .kind = .special, .style = .zone_magic, .cd = 16, .cd_per = 0, .mana = 0, .dmg = 80, .dmg_per = 35, .ap = 1.0, .dtype = .magic, .range = 600, .radius = 190, .windup = 0, .recover = 0.15 },
        .{ .name = "必死决议", .desc = "消耗5%当前生命踢出远距血石标记首个命中英雄，清除自身控制并免疫控制飞向猎物，落地引爆恐惧周围敌人并进入狂血状态。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 20, .mana = 0, .dmg = 150, .dmg_per = 100, .ap = 1.30, .dtype = .magic, .range = 12000, .radius = 575, .speed = 2000, .windup = 1.25, .recover = 0.25 },
    },
};

fn endWFrenzy(d: *c.kits.DynState) void {
    d.f[0] = 0;
    d.u[0] = 0;
    d.u[1] = 0;
}
fn findBleed(b: *c.comp.Buffs, src: c.Entity) ?*c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.dur >= 1.0 and x.dur <= 5.0 and x.value > 0) return x;
    return null;
}
fn baseAdAtLevel(level: u8) f32 {
    return def.base.ad + def.per.ad * @as(f32, @floatFromInt(level -| 1));
}
fn frenzyActive(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[0] > 0 or h.kit.dyn.f[4] > 0;
}
fn resetAtk(g: *c.Game, e: c.Entity) void {
    if (c.atk(g, e)) |at| {
        at.cd = 0;
        at.windup = 0;
    }
}
fn halt(g: *c.Game, e: c.Entity) void {
    if (c.mov(g, e)) |m| c.movement.stop(m);
    if (c.ord(g, e)) |o| o.* = .{};
}

pub fn healAmp(h: *const c.comp.Hero) f32 {
    return 1.0 + c.std.math.clamp(h.kit.dyn.f[6], 0.0, 1.0) * (0.40 + 0.02 * (@max(0.0, h.kit.dyn.f[7]) / 100.0));
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return frenzyActive(h);
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.kit.dyn.u[2] == 1) 50.0 else 0.0;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 or slot == 3;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return frenzyActive(h) or h.kit.dyn.u[2] == 1;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (frenzyActive(h) and h.rank[1] > 0) {
        const w_idx = c.rankIdx(h.rank[1], 5);
        s.as_pct += ([_]f32{ 0.55, 0.65, 0.75, 0.85, 0.95 })[w_idx];
        s.ms *= (1.0 + ([_]f32{ 0.24, 0.33, 0.42, 0.51, 0.60 })[w_idx]);
    }
    if (h.kit.dyn.f[4] > 0 and h.rank[3] > 0) {
        const r_idx = c.rankIdx(h.rank[3], 3);
        const res = ([_]f32{ 10, 20, 30 })[r_idx];
        s.armor += res;
        s.mr += res;
        s.lifesteal += ([_]f32{ 0.10, 0.15, 0.20 })[r_idx];
    }
}
pub fn damageMult(h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    return if (h.kit.dyn.u[4] == 1) 0.65 else 1.0;
}
pub fn onIncomingCc(h: *c.comp.Hero, _: c.data.Cc) bool {
    return h.kit.dyn.u[5] == 1;
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    return frenzyActive(h) or h.kit.dyn.u[4] == 1 or h.kit.dyn.u[5] == 1;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot >= 4) return;
    if (c.hp(g, e)) |hp| hp.hp = @max(1.0, hp.hp * 0.95);
    if (slot == 2) {
        endWFrenzy(&h.kit.dyn);
        h.kit.dyn.f[4] = 0;
        h.kit.dyn.u[2] = 0;
        h.kit.dyn.u[7] = 0;
    }
}

fn findQTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const pos = c.posOf(g, e);
    const list = c.effect.queryCircle(g, e, c.teamOf(g, e), pos, 475.0, .{});
    if (list.len == 0) return .none;
    if (cursor) |cur| {
        var best: c.Entity = .none;
        var bd: f32 = c.std.math.floatMax(f32);
        for (list.slice()) |dst| {
            const d = c.posOf(g, dst).dist(cur);
            if (d < bd) {
                bd = d;
                best = dst;
            }
        }
        return best;
    }
    return c.nearestEnemy(g, e, pos, 475.0);
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (h.kit.dyn.u[4] == 1 or h.kit.dyn.u[5] == 1) return false;
    return slot != 0 or !findQTarget(g, e, cursor).isNone();
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot == 2 and h.kit.dyn.u[4] == 1) {
        releaseScream(g, e, h);
        return true;
    }
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    if (slot == 1 and frenzyActive(h) and h.kit.dyn.u[0] == 1 and h.rank[1] > 0) {
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.u[2] = 1;
        resetAtk(g, e);
        return true;
    }
    return false;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[2] != 1) return .{};
    const st = c.st(g, e) orelse return .{};
    const tu = c.unit(g, target) orelse return .{};
    if (tu.kind.structure()) return .{};
    const dhp = c.hp(g, target) orelse return .{};
    const r_idx = c.rankIdx(h.rank[1], 5);
    const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
    const miss_hp = @max(0.0, dhp.max - dhp.hp);
    const extra = if (tu.kind == .hero)
        ([_]f32{ 5, 20, 35, 50, 65 })[r_idx] + 0.05 * st.ad + miss_hp * (0.09 + 0.02 * (bonus_ad / 100.0))
    else
        ([_]f32{ 5.5, 22, 38.5, 55, 71.5 })[r_idx] + 0.055 * st.ad + @min(400.0, miss_hp * (0.09 + 0.0275 * (bonus_ad / 100.0)));
    return .{ .extra_phys = extra, .hit_style = .buff_haste };
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const tp_hit = c.posOf(g, target);
    const atk_dir = c.dirTo(c.posOf(g, e), tp_hit).angle();
    const frenzy = frenzyActive(h) and h.rank[1] > 0;
    if (h.kit.dyn.u[2] == 1) {
        h.kit.dyn.u[2] = 0;
        h.kit.dyn.u[3] = 1;
        if (c.hp(g, e)) |hp| _ = c.healUnit(g, e, e, hp.max * 0.05);
        g.emit(.{ .area = .{ .p = tp_hit, .dir = atk_dir, .radius = 220.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
    } else if (frenzy) g.emit(.{ .area = .{ .p = tp_hit, .dir = atk_dir, .radius = 275.0, .a = &def.abilities[1], .src = e, .variant = 2 } });
    if (frenzy) {
        const st = c.st(g, e) orelse return;
        var cleave_dmg = st.ad * ([_]f32{ 0.60, 0.70, 0.80, 0.90, 1.00 })[c.rankIdx(h.rank[1], 5)];
        var flags: c.comp.DamageFlags = .{ .proc = true };
        if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
            cleave_dmg *= (1.75 + st.crit_dmg);
            flags.crit = true;
        }
        for (c.effect.queryCircle(g, e, c.teamOf(g, e), tp_hit, 275.0, .{ .exclude = target }).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = cleave_dmg, .dtype = .physical, .flags = flags, .style = .buff_haste });
    }
}

fn applyCrimsonCurse(g: *c.Game, src: c.Entity, dst: c.Entity, h: *const c.comp.Hero) void {
    const db = c.buf(g, dst) orelse return;
    const st = c.st(g, src) orelse return;
    const base_dmg = c.effect.levelLerp(h.level, 10.0, 54.71) + 0.50 * @max(0.0, st.ad - baseAdAtLevel(h.level));
    if (findBleed(db, src)) |x| {
        const stacks = @min(@as(f32, 5.0), x.dur + 1.0);
        x.dur = stacks;
        x.value = base_dmg * (1.0 + 0.25 * (stacks - 1.0));
        x.time = 5.0;
        return;
    }
    db.add(.{ .kind = .stats, .value = base_dmg, .time = 5.0, .dur = 1.0, .stats = .{}, .src = src });
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (h.kit.dyn.u[3] == 1 and dealt > 0 and h.rank[1] > 0) _ = c.healUnit(g, src, src, dealt * ([_]f32{ 0.24, 0.28, 0.32, 0.36, 0.40 })[c.rankIdx(h.rank[1], 5)]);
    if (!flags.proc and (flags.basic or flags.ability) and !tu.kind.structure()) applyCrimsonCurse(g, src, dst, h);
}

pub fn onKill(g: *c.Game, killer: c.Entity, _: *c.comp.Hero, victim: c.Entity) void {
    const db = c.buf(g, victim) orelse return;
    if (findBleed(db, killer)) |x| if (x.time > 0) {
        const rem_dmg = x.value * c.std.math.clamp(x.time / 5.0, 0.0, 1.0);
        x.* = .{};
        db.settle();
        _ = c.healUnit(g, killer, killer, rem_dmg * 1.25);
    };
}

fn releaseScream(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[4] != 1) return;
    d.u[4] = 0;
    g.fields.clearSlot(g, e, 2);
    const team = c.teamOf(g, e);
    const st = c.st(g, e) orelse return;
    const pos = c.posOf(g, e);
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).team == team and fr.get(.pos).p.dist(pos) < 50.0) g.w.kill(fr.e);
    const r_idx = c.rankIdx(h.rank[2], 5);
    const charge_frac = c.std.math.clamp((1.0 - d.f[2]) / 1.0, 0.0, 1.0);
    @memset(d.f[2..4], 0);
    const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
    const scream_dmg = (([_]f32{ 80, 115, 150, 185, 220 })[r_idx] + bonus_ad + st.ap) * (0.35 + 0.65 * charge_frac);
    const range = 400.0 + 200.0 * charge_frac;
    const dir = c.dirTo(pos, d.pt[0]);
    const full_charge = charge_frac >= 0.99;
    g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = range, .a = &def.abilities[2], .src = e, .variant = if (full_charge) @as(u8, 1) else 0 } });
    const wall_bonus = ([_]f32{ 140, 215, 290, 365, 440 })[r_idx] + 2.40 * bonus_ad + 2.40 * st.ap;
    for (c.effect.queryRect(g, e, team, pos, dir.angle(), range, 190.0, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = scream_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.applyCc(g, e, dst, .slow, 1.5, 0.80);
        if (full_charge) {
            const tp = c.posOf(g, dst);
            const push_dir = c.dirTo(pos, tp);
            var dist_step: f32 = 25.0;
            const wall_p: ?c.Vec2 = while (dist_step <= 575.0) : (dist_step += 25.0) {
                const probe = tp.add(push_dir.mul(dist_step));
                if (!g.nav.walkable(probe)) break probe;
            } else null;
            c.kits.displace(g, dst, pos, 575.0);
            if (wall_p) |wp| {
                g.hit(.{ .src = e, .dst = dst, .amount = wall_bonus, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                _ = c.applyCc(g, e, dst, .knockup, 0.75, 0);
                _ = c.applyCc(g, e, dst, .stun, 1.0, 0);
                g.emit(.{ .area = .{ .p = wp, .dir = push_dir.angle(), .radius = 180.0, .a = &def.abilities[2], .src = e, .variant = 2 } });
            }
        }
    }
}

fn resolveHeadRush(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const pos = c.posOf(g, e);
    if (target.isNone() or g.aliveUnit(target) == null) {
        g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 175.0, .a = &def.abilities[0], .src = e } });
        return;
    }
    const st = c.st(g, e) orelse return;
    const r_idx = c.rankIdx(@intFromFloat(@max(1.0, h.kit.dyn.f[1])), 5);
    const q_ab = &def.abilities[0];
    const q_dmg = (q_ab.dmg + q_ab.dmg_per * @as(f32, @floatFromInt(r_idx)) + q_ab.ap * st.ap) + 0.80 * @max(0.0, st.ad - baseAdAtLevel(h.level));
    const tp = c.posOf(g, target);
    g.hit(.{ .src = e, .dst = target, .amount = q_dmg, .dtype = .physical, .flags = .{ .basic = true, .ability = true }, .style = .dash_strike });
    _ = c.applyCc(g, e, target, .stun, 0.85, 0);
    const shred = ([_]f32{ 0.10, 0.125, 0.15, 0.175, 0.20 })[r_idx];
    if (c.st(g, target)) |tst| c.addBuff(g, target, .{ .kind = .stats, .stats = .{ .armor = -tst.armor * shred, .mr = -tst.mr * shred }, .time = 5.0 });
    if (c.unit(g, target)) |tu| if (tu.kind != .hero and frenzyActive(h)) {
        h.kit.dyn.u[1] = 1;
    };
    resetAtk(g, e);
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 175.0, .a = q_ab, .src = e } });
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            const target = findQTarget(g, e, ctx.cursor);
            if (target.isNone()) return;
            const tp = c.posOf(g, target);
            d.f[1] = @floatFromInt(ctx.spell.rank);
            if (c.dashUnit(g, e, .{ .cursor = tp, .range = 475.0, .speed = 850.0 + 350.0 * c.std.math.clamp(pos.dist(tp) / 475.0, 0.0, 1.0), .wall_mode = .cross_if_landable, .arc_h = 1.65 })) {
                d.ent[1] = target;
                d.u[6] = 1;
            } else resolveHeadRush(g, e, h, target);
        },
        1 => {
            const dashed = c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 300.0, .speed = 1100.0, .wall_mode = .cross_if_landable, .arc_h = 0.45 });
            const after_pos = c.posOf(g, e);
            if (!c.nearestEnemy(g, e, after_pos, 1000.0).isNone()) {
                d.f[0] = 5.0;
                d.u[0] = 1;
                d.u[1] = 0;
                resetAtk(g, e);
            }
            if (dashed) d.u[7] = 1 else g.emit(.{ .area = .{ .p = after_pos, .dir = c.dirTo(pos, ctx.cursor).angle(), .radius = 300.0, .a = &def.abilities[1], .src = e, .variant = 0 } });
        },
        2 => {
            d.u[4] = 1;
            d.f[2] = 1.0;
            d.f[3] = 0.0;
            d.pt[0] = ctx.cursor;
            halt(g, e);
            const dir = c.dirTo(pos, ctx.cursor);
            const end_p = pos.add(dir.mul(600.0));
            const team = c.teamOf(g, e);
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = 1.0, .radius = 600.0, .width = 190.0, .dir = dir.angle(), .to = end_p, .team = team, .color = c.style.vfx_pal.rose });
            g.fields.clearSlot(g, e, 2);
            if (c.spawnZone(g, e, pos, 190.0, 1.0, .{ .slot = 2, .charge_dur = 1.0 })) |f| {
                f.shape = .segment;
                f.p2 = end_p;
                f.half_width = 190.0;
                f.dir = dir.angle();
            }
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(c.radiusOf(g, e)));
            d.pt[1] = start;
            d.pt[2] = dir;
            d.f[5] = 12000.0;
            d.f[8] = @floatFromInt(ctx.spell.rank);
            d.ent[2] = c.spawnLinear(g, e, ctx.cursor, &def.abilities[3], 0, .{ .start = start, .dir = dir, .speed = 2000.0, .range = 12000.0, .width = 160.0, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 3, .color = c.style.vfx_pal.rose });
        },
        else => {},
    }
}

fn findFrenzyTarget(g: *c.Game, e: c.Entity, pos: c.Vec2, team: u8, non_hero_first: bool) c.Entity {
    var best: [2]c.Entity = .{ .none, .none };
    var best_d: [2]f32 = .{ c.std.math.floatMax(f32), c.std.math.floatMax(f32) };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const d = r.get(.pos).p.dist(pos) - u.radius;
        const k: usize = @intFromBool(u.kind != .hero);
        if (d <= 1000.0 and d < best_d[k]) {
            best_d[k] = d;
            best[k] = r.e;
        }
    }
    const p: usize = @intFromBool(non_hero_first);
    return if (!best[p].isNone()) best[p] else best[1 - p];
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[3] = 0;
    const my_st = c.st(g, e).?.*;
    if (c.hp(g, e)) |hp| {
        d.f[6] = if (hp.max > 0) c.std.math.clamp(1.0 - hp.hp / hp.max, 0.0, 1.0) else 0.0;
        d.f[7] = @max(0.0, my_st.hp - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1))));
    }
    const bonus_ad = @max(0.0, my_st.ad - baseAdAtLevel(h.level));
    const base_heal = c.effect.levelLerp(h.level, 2.0, 13.68) + 0.12 * bonus_ad;
    const extra_heal = c.effect.levelLerp(h.level, 0.63, 3.42) + 0.03125 * bonus_ad;
    var bq = g.w.query(&.{ .unit, .health, .buffs });
    while (bq.next()) |r| {
        if (!r.get(.unit).alive) continue;
        for (r.get(.buffs).list) |x| if (x.kind == .stats and x.src.eql(e) and x.dur >= 1.0 and x.dur <= 5.0 and x.value > 0 and x.time > 0) {
            g.hit(.{ .src = e, .dst = r.e, .amount = (x.value / 5.0) * c.dt, .dtype = .physical, .flags = .{ .proc = true } });
            _ = c.healUnit(g, e, e, ((base_heal + extra_heal * (x.dur - 1.0)) / 5.0) * c.dt);
            break;
        };
    }
    const u = c.unit(g, e) orelse return;
    const pos_comp = c.pos(g, e) orelse return;
    if (h.cast.slot == 3) {
        if (d.f[9] <= 0) {
            d.f[9] = 1.0;
            const r_dir = c.dirTo(pos_comp.p, h.cast.at);
            const r_end = pos_comp.p.add(r_dir.mul(2400.0));
            g.fx(pos_comp.p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = 2400.0, .width = 160.0, .dir = r_dir.angle(), .to = r_end, .team = u.team, .color = c.style.vfx_pal.rose });
            g.fx(pos_comp.p, .{ .kind = .telegraph_laser, .dur = h.cast.t + c.dt, .radius = 2400.0, .width = 6.0, .dir = r_dir.angle(), .to = r_end, .team = u.team, .color = c.style.vfx_pal.rose, .up = 0.95 });
        }
    } else d.f[9] = 0;
    if (d.u[6] == 1 and (if (c.mov(g, e)) |m| m.dash_t <= 0 else true)) {
        d.u[6] = 0;
        const qtgt = d.ent[1];
        d.ent[1] = .none;
        resolveHeadRush(g, e, h, qtgt);
    }
    if (d.u[7] == 1 and (if (c.mov(g, e)) |m| m.dash_t <= 0 else true)) {
        d.u[7] = 0;
        g.emit(.{ .area = .{ .p = pos_comp.p, .dir = pos_comp.face, .radius = 300.0, .a = &def.abilities[1], .src = e, .variant = 0 } });
    }
    if (d.f[5] > 0) {
        const from = d.pt[1];
        const step = @min(d.f[5], 2000.0 * c.dt);
        const to = from.add(d.pt[2].mul(step));
        d.pt[1] = to;
        d.f[5] -= step;
        var hit_prey: c.Entity = .none;
        var best_d: f32 = c.std.math.floatMax(f32);
        for (g.heroes[1 - u.team]) |fe| {
            if (!g.targetable(fe, u.team) or c.kits.realmIsolated(g, e, fe)) continue;
            const fu = c.unit(g, fe) orelse continue;
            const fp = c.posOf(g, fe);
            if (c.Vec2.segDist(fp, from, to) <= 160.0 + fu.radius) {
                const dist = fp.dist(from);
                if (dist < best_d) {
                    best_d = dist;
                    hit_prey = fe;
                }
            }
        }
        if (!hit_prey.isNone() or d.f[5] <= 0) if (!d.ent[2].isNone()) {
            g.w.kill(d.ent[2]);
            d.ent[2] = .none;
        };
        if (!hit_prey.isNone()) {
            d.f[5] = 0;
            d.ent[0] = hit_prey;
            d.u[5] = 1;
            if (c.hero(g, hit_prey)) |vh| vh.recall = 0;
            if (c.unit(g, hit_prey)) |vu| vu.reveal = 6.0;
            if (c.buf(g, e)) |b| for ([_]c.comp.BuffKind{ .slow, .root, .grounded, .silence, .disarm, .blind, .stun, .knockup, .fear, .charm, .taunt, .suppress, .polymorph }) |k| b.remove(k);
            halt(g, e);
            g.emit(.{ .area = .{ .p = c.posOf(g, hit_prey), .dir = d.pt[2].angle(), .radius = 320.0, .a = &def.abilities[3], .src = e, .variant = 1 } });
        }
    }
    if (d.u[5] == 1) {
        const prey = d.ent[0];
        if (g.aliveUnit(prey) == null) {
            d.u[5] = 0;
            d.ent[0] = .none;
        } else {
            const tp = c.posOf(g, prey);
            const delta = tp.sub(pos_comp.p);
            const fly_step = 2800.0 * c.dt;
            if (delta.len() <= @max(80.0, fly_step)) {
                pos_comp.p = g.nav.snap(tp);
                pos_comp.face = delta.angle();
                d.u[5] = 0;
                const exp_dmg = ([_]f32{ 150, 250, 350 })[c.rankIdx(@intFromFloat(@max(1.0, d.f[8])), 3)] + 1.30 * my_st.ap;
                g.emit(.{ .area = .{ .p = pos_comp.p, .dir = pos_comp.face, .radius = 575.0, .a = &def.abilities[3], .src = e, .variant = 0 } });
                for (c.effect.queryCircle(g, e, u.team, pos_comp.p, 575.0, .{}).slice()) |dst| {
                    g.hit(.{ .src = e, .dst = dst, .amount = exp_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
                    if (!dst.eql(prey)) {
                        _ = c.applyCc(g, e, dst, .fear, 1.0, 0);
                        _ = c.applyCc(g, e, dst, .slow, 1.0, 0.35);
                    }
                }
                d.f[4] = 12.0;
                d.f[0] = 0;
                if (h.rank[1] > 0) d.u[0] = 1;
                resetAtk(g, e);
            } else {
                pos_comp.p = pos_comp.p.add(delta.norm().mul(fly_step));
                pos_comp.face = delta.angle();
                halt(g, e);
            }
        }
    }
    if (d.u[4] == 1) {
        halt(g, e);
        if (c.atk(g, e)) |at| at.windup = 0;
        d.f[3] += c.dt;
        if (d.f[3] >= 0.25) {
            d.f[3] -= 0.25;
            if (c.hp(g, e)) |hp| _ = c.healUnit(g, e, e, hp.max * ([_]f32{ 0.02, 0.02875, 0.0325, 0.03625, 0.04 })[c.rankIdx(h.rank[2], 5)]);
        }
        if (c.tickWindow(&d.f[2])) releaseScream(g, e, h);
    }
    if (c.tickWindow(&d.f[0])) endWFrenzy(d);
    if (d.f[4] > 0) {
        c.tickDown(&d.f[4], c.dt);
        if (g.aliveUnit(d.ent[0]) == null) {
            d.f[4] = 0;
            d.ent[0] = .none;
        }
    }
    if (frenzyActive(h) and d.u[5] == 0) {
        const m_active = if (c.mov(g, e)) |m| m.dash_t > 0 else false;
        const tgt = if (d.f[4] > 0 and g.aimable(d.ent[0], u.team)) d.ent[0] else findFrenzyTarget(g, e, pos_comp.p, u.team, d.u[1] == 1);
        if (tgt.isNone()) {
            if (!m_active and d.f[0] > 0) endWFrenzy(d);
        } else if (c.ord(g, e)) |o| o.* = .{ .kind = .attack, .target = tgt };
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (ctx.dist <= ctx.a.range and canCast(ctx.g, ctx.e, ctx.h, 0, ctx.tp)) ctx.cast(ctx.tp) else false,
        1 => if (frenzyActive(ctx.h)) (if (d.u[0] == 1 and ctx.dist <= ctx.st.range + 140 and ctx.ehp.hp < ctx.ehp.max * 0.85) ctx.cast(ctx.tp) else false) else c.aiTarget(ctx, 550),
        2 => if (d.u[4] == 1) (if (d.f[2] <= 0.1 or ctx.dist > 550) ctx.cast(ctx.tp) else false) else if (my_hp.hp < my_hp.max * 0.55 and ctx.dist <= 500) ctx.cast(ctx.tp) else false,
        3 => if (ctx.dist > 400 and ctx.dist <= 2500 and ctx.ehp.hp < ctx.ehp.max * 0.85) ctx.cast(ctx.tp.add(ctx.vel.mul(0.25))) else false,
        else => false,
    };
}

fn briarRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.briar);
    r.maxFoe();
    r.foeAt(fx, 7000);
    r.run(0.05);
    return r;
}

fn hasArea(r: *const c.Rig, style: c.data.Style, variant: ?u8) bool {
    for (r.g.events.items) |ev| if (ev == .area and ev.area.src.eql(r.me) and ev.area.a.style == style and (variant == null or ev.area.variant == variant.?)) return true;
    return false;
}
fn hasProj3(r: *const c.Rig) bool {
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 3) return true;
    return false;
}

test "briar passive bleed stacks, heals on bleed death, and amplifies healing by missing HP" {
    var r = try briarRig(6480);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const base_amp = healAmp(h);
    c.hp(r.g, r.me).?.hp = c.hp(r.g, r.me).?.max * 0.3;
    r.run(0.05);
    try c.std.testing.expect(healAmp(h) > base_amp + 0.2);
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    const hp_after_hit = r.foeHp(r.foe);
    r.run(0.5);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_after_hit);
    const php0 = r.myHp();
    c.hp(r.g, r.foe).?.hp = 5;
    r.g.hit(.{ .src = r.me, .dst = r.foe, .amount = 100, .dtype = .true_damage });
    r.run(0.05);
    try c.std.testing.expect(r.myHp() > php0);
}

test "briar Q stuns, shreds armor/mr, and resets attack timer" {
    var r = try briarRig(6550);
    defer r.deinit();
    const armor0 = c.st(r.g, r.foe).?.armor;
    const mr0 = c.st(r.g, r.foe).?.mr;
    const hp0 = r.myHp();
    r.foeAt(6480, 7000);
    r.attack(r.foe);
    r.run(0.4);
    r.stop();
    r.cast(0, .{ .x = 6480, .y = 7000 });
    try c.std.testing.expect(c.mov(r.g, r.me).?.dash_arc_h > 1.0);
    r.run(0.2);
    try c.std.testing.expect(r.myHp() < hp0 and r.hasBuff(r.foe, .stun) and c.st(r.g, r.foe).?.armor < armor0 and c.st(r.g, r.foe).?.mr < mr0 and c.atk(r.g, r.me).?.cd <= 0 and hasArea(&r, .dash_strike, null));
}

test "briar W enters Blood Frenzy, blocks manual moves, and recasts W2 Snack Attack" {
    var r = try briarRig(6550);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const base_ms = c.st(r.g, r.me).?.ms;
    r.cast(1, .{ .x = 6550, .y = 7000 });
    r.run(0.25);
    try c.std.testing.expect(h.kit.dyn.f[0] > 0 and ghost(h) and c.st(r.g, r.me).?.ms > base_ms * 1.3 and onMoveOrder(r.g, r.me, .{ .x = 6000, .y = 7000 }));
    c.hp(r.g, r.me).?.hp -= 600;
    const hp0 = r.myHp();
    const heal0 = h.healing_done;
    r.cast(1, .{ .x = 6550, .y = 7000 });
    r.run(0.5);
    try c.std.testing.expect(h.kit.dyn.u[0] == 0 and r.myHp() > hp0 and h.healing_done > heal0 and hasArea(&r, .buff_haste, 0) and hasArea(&r, .buff_haste, 1));
}

test "briar E terminates Frenzy, heals during charge, and slams enemies into walls" {
    var r = try briarRig(6550);
    defer r.deinit();
    _ = r.g.fields.spawnTerrainWall(r.g, r.me, 0, .{ .x = 6750, .y = 7000 }, 80.0, 5.0);
    r.tick();
    const h = c.hero(r.g, r.me).?;
    r.cast(1, .{ .x = 6480, .y = 7000 });
    r.run(0.2);
    try c.std.testing.expect(h.kit.dyn.f[0] > 0);
    r.foeAt(6600, 7000);
    c.hp(r.g, r.me).?.hp -= 500;
    const foe_hp0 = r.foeHp(r.foe);
    const heal0 = h.healing_done;
    r.cast(2, .{ .x = 6700, .y = 7000 });
    r.run(0.1);
    try c.std.testing.expect(h.kit.dyn.f[0] == 0 and h.kit.dyn.u[4] == 1 and damageMult(h, .physical) == 0.65 and r.hasFx(.telegraph_rect));
    r.run(1.0);
    try c.std.testing.expect(h.kit.dyn.u[4] == 0 and h.healing_done > heal0 and r.foeHp(r.foe) < foe_hp0 - 150.0 and r.hasBuff(r.foe, .stun) and hasArea(&r, .zone_magic, null));
}

test "briar R launches hemolith, cleanses CC, flies unstoppable, fears nearby, enters Hematomania" {
    var r = try briarRig(7400);
    defer r.deinit();
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 7550, .y = 7000 });
    r.run(0.05);
    const h = c.hero(r.g, r.me).?;
    const foe2_hp0 = r.foeHp(foe2);
    const armor0 = c.st(r.g, r.me).?.armor;
    r.cast(3, .{ .x = 7400, .y = 7000 });
    r.run(0.15);
    try c.std.testing.expect(r.hasFx(.telegraph_rect) and r.hasFx(.telegraph_laser));
    r.run(1.20);
    try c.std.testing.expect(hasProj3(&r));
    _ = c.applyCc(r.g, r.foe, r.me, .slow, 3.0, 0.50);
    r.run(0.9);
    try c.std.testing.expect(!r.hasBuff(r.me, .slow) and h.kit.dyn.f[4] > 0 and c.st(r.g, r.me).?.armor > armor0 and r.foeHp(foe2) < foe2_hp0 and r.hasBuff(foe2, .fear) and hasArea(&r, .ult_burst, 0));
}

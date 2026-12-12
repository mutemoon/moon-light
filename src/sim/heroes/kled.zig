const c = @import("common.zig");

const K = .{ .q_tether_r = @as(f32, 950), .q_w = @as(f32, 45), .e_spd = @as(f32, 1400), .e_recast_r = @as(f32, 1200), .r_dur = @as(f32, 4.0) };

pub const def: c.data.HeroDef = .{
    .name = "克烈",
    .title = "暴脾气骑士",
    .role = "战士",
    .lore = "骑着胆小却忠诚的蜥蜴斯卡尔冲锋陷阵，下马后积攒勇气召回坐骑。",
    .passive = .{ "回到身边", "骑乘斯卡尔获额外生命与双抗；斯卡尔耗尽后下马，攻击与技能积攒勇气满百自动重骑" },
    .base = .{ .hp = 340, .mp = 0, .hp_regen = 1.4, .mp_regen = 0, .ad = 65, .armor = 26, .mr = 26, .attack_speed = 0.625, .ms = 285, .range = 150 },
    .per = .{ .hp = 50, .hp_regen = 0.14, .ad = 3.5, .armor = 3.7, .mr = 1.45, .as_pct = 0.035 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .none,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .ravenous_hydra, .black_cleaver, .sundered_sky, .steraks_gage, .deaths_dance, .steelcaps },
    .abilities = .{
        .{ .name = "机关陷阱", .desc = "扔出捕熊陷阱钩住首个敌人并减速，1.5秒内未挣脱则造成额外物理伤害并将其拽向克烈（可被小兵阻挡）", .kind = .special, .style = .bolt_phys, .cd = 14, .cd_per = 2, .mana = 0, .dmg = 40, .dmg_per = 30, .ad = 0.6, .dtype = .physical, .range = 800, .radius = K.q_w, .speed = 1600, .windup = 0.2, .recover = 0.15 },
        .{ .name = "暴力倾向", .desc = "克烈接下来4次普攻获得40-80%攻速，第4击造成目标当前生命3-5%额外物理伤害", .kind = .special, .style = .whet, .cd = 14, .cd_per = 2, .mana = 0, .dmg = 0, .dtype = .physical, .range = 0 },
        .{ .name = "跃击", .desc = "向目标方向突进穿过地形，造成70-230(+0.8AD)物理伤害并获50%移速；命中后可再次跃向初始目标", .kind = .special, .style = .dash_strike, .cd = 16, .cd_per = 2, .mana = 0, .dmg = 70, .dmg_per = 40, .ad = 0.8, .dtype = .physical, .range = 550, .radius = 85, .speed = K.e_spd },
        .{ .name = "冲啊啊啊啊啊！！！", .desc = "向目标地点冲锋，获20-40%最大生命护盾并留下50%移速路径，撞击首个敌方英雄造成200-600(+1.5AD)物理伤害", .kind = .special, .style = .charge, .cd = 160, .cd_per = 20, .mana = 0, .dmg = 200, .dmg_per = 200, .ad = 1.5, .dtype = .physical, .range = 3500, .radius = 160, .speed = 950 },
    },
    .alt_abilities = .{
        .{ .name = "随身手枪", .desc = "向目标方向发射散弹造成物理伤害，击退自身并命中回复勇气值", .kind = .special, .style = .bolt_phys, .cd = 12, .cd_per = 1.5, .mana = 0, .dmg = 35, .dmg_per = 15, .ad = 0.8, .dtype = .physical, .range = 700, .radius = 30, .speed = 2000, .windup = 0.15, .recover = 0.1 },
        .{ .name = "暴力倾向", .desc = "克烈接下来4次普攻获得40-80%攻速，第4击造成目标当前生命3-5%额外物理伤害", .kind = .special, .style = .whet, .cd = 14, .cd_per = 2, .mana = 0, .dmg = 0, .dtype = .physical, .range = 0 },
        .{ .name = "跃击（不可用）", .desc = "非骑乘状态无法使用", .kind = .special, .style = .dash_strike, .cd = 16, .cd_per = 2, .mana = 0, .range = 0 },
        .{ .name = "冲锋（不可用）", .desc = "非骑乘状态无法使用", .kind = .special, .style = .charge, .cd = 160, .cd_per = 20, .mana = 0, .range = 0 },
    },
};

fn skaarlMaxHp(level: u8) f32 {
    return 400 + 60 * @as(f32, @floatFromInt(level -| 1));
}
fn mounted(h: *const c.comp.Hero) bool {
    return h.spell.form == 0;
}
fn wRank(h: *const c.comp.Hero) u8 {
    return @max(1, h.kit.dyn.u[3]);
}
fn addCourage(g: *c.Game, e: c.Entity, h: *c.comp.Hero, amount: f32) void {
    if (mounted(h) or amount <= 0) return;
    const d = c.dyn(h);
    d.f[0] = @min(100, d.f[0] + amount);
    if (d.f[0] >= 100) remount(g, e, h);
}
fn clearStatsMark(g: *c.Game, src: c.Entity, target: c.Entity, mark_val: f32) void {
    if (target.isNone()) return;
    if (c.buf(g, target)) |bf| {
        for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - mark_val) < 0.02) {
            bx.* = .{};
        };
        bf.settle();
    }
}
fn clearERecast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cd: f32) void {
    const d = c.dyn(h);
    clearStatsMark(g, e, d.ent[2], 1.0);
    d.recast.reset();
    d.ent[2] = .none;
    h.cd[2] = cd;
    h.cd_max[2] = cd;
}
fn endR(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    clearStatsMark(g, e, d.ent[3], 2.0);
    d.ent[3] = .none;
    d.u[5] = 0;
    if (c.buf(g, e)) |b| b.remove(.unstoppable);
}
fn syncMountStats(g: *c.Game, e: c.Entity, h: *c.comp.Hero, is_remount: bool) void {
    if (c.buf(g, e)) |b| {
        const s = c.combat.heroStats(h, b);
        if (c.st(g, e)) |st| st.* = s;
        if (c.hp(g, e)) |hp| {
            const gain = @max(0.0, s.hp - hp.max);
            hp.max = s.hp;
            hp.hp = if (is_remount) @min(s.hp, hp.hp + gain * 0.80) else @min(hp.hp, hp.max);
        }
    }
    g.emit(.{ .form_swap = .{ .src = e, .form = if (is_remount) 0 else 1 } });
}
fn dismount(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (!mounted(h)) return;
    const d = c.dyn(h);
    h.spell.form = 1;
    d.f[0] = 0;
    h.spell.alt_cd[0] = h.cd[0];
    h.spell.alt_cd_max[0] = h.cd_max[0];
    h.cd[0] = 0;
    h.cd_max[0] = 1;
    c.spellbook.initCharges(h, 0, 2, 12.0, 2);
    if (d.recast.active()) clearERecast(g, e, h, d.recast.full_cd);
    endR(g, e, d);
    d.f[8..10].* = .{ 0, 0 };
    syncMountStats(g, e, h, false);
}
fn remount(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (mounted(h)) return;
    h.spell.form = 0;
    c.dyn(h).f[0] = 0;
    h.spell.charges[0] = .{};
    h.cd[0] = h.spell.alt_cd[0];
    h.cd_max[0] = h.spell.alt_cd_max[0];
    h.spell.alt_cd[0] = 0;
    syncMountStats(g, e, h, true);
}
fn activateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const rank = @max(1, h.rank[1]);
    d.u[2..4].* = .{ 4, rank };
    d.f[3..5].* = .{ 4.0, 0 };
    const cd = def.abilities[1].cooldown(rank, c.statsOf(g, e));
    h.cd[1] = cd;
    h.cd_max[1] = cd;
}
fn joustDash(g: *c.Game, e: c.Entity, d: *c.kits.DynState, cursor: c.Vec2, range: f32, a: *const c.data.Ability, dmg: f32, fallback_t: f32) c.effect.TargetList {
    const start = c.posOf(g, e);
    if (!c.dashUnit(g, e, .{ .cursor = cursor, .range = range, .speed = K.e_spd, .wall_mode = .cross_if_landable })) return .{};
    const m = c.mov(g, e) orelse return .{};
    const delta = start.add(m.dash_vel.mul(m.dash_t)).sub(start);
    const hits = c.effect.queryRect(g, e, c.teamOf(g, e), start, delta.angle(), delta.len(), a.radius, .{});
    _ = c.strikeList(g, e, hits, a, dmg, .{});
    c.addBuff(g, e, .{ .kind = .ms, .value = 0.50, .time = 0.5 });
    d.f[9] = if (c.mov(g, e)) |mv| mv.dash_t else fallback_t;
    return hits;
}
fn clearQ(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    g.fields.clearSlot(g, e, 0);
    d.u[0] = 0;
    d.ent[1] = .none;
    d.f[2] = 0;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (mounted(h)) {
        const lv_off = @as(f32, @floatFromInt(h.level -| 1));
        s.hp += 400 + 60 * lv_off;
        s.armor += 8 + 1.0 * lv_off;
        s.mr += 6 + 0.6 * lv_off;
        s.ms += 60;
    }
    if (d.u[2] > 0 or d.f[4] > 0) s.as_pct += 0.40 + 0.10 * @as(f32, @floatFromInt(wRank(h) - 1));
    if (d.u[5] == 1) s.ms += 500;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[5] == 1;
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return if (!mounted(h) and slot == 0) 1 else 0;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return mounted(h) and slot == 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const d = c.dynConst(h);
    if (!mounted(h) and (slot == 2 or slot == 3)) return false;
    if (slot == 1) return d.u[2] == 0;
    if (slot == 2 and d.recast.active()) {
        if (g.aliveUnit(d.ent[2]) == null) return false;
        return c.posOf(g, e).dist(c.posOf(g, d.ent[2])) <= K.e_recast_r;
    }
    return true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    const b = c.buf(g, e) orelse return false;
    if (slot == 2 and mounted(h) and h.cast.slot == 255 and h.cast_lock > 0 and !d.recast.active() and h.cd[2] <= 0 and h.rank[2] > 0) {
        h.cast_lock = 0;
        return false;
    }
    if (slot == 2 and mounted(h) and d.recast.active()) {
        if (h.cast_lock > 0 or h.cd[2] > 0 or c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
        const mark = d.ent[2];
        const full_cd = d.recast.full_cd;
        clearStatsMark(g, e, mark, 1.0);
        if (g.aliveUnit(mark) == null or c.posOf(g, e).dist(c.posOf(g, mark)) > K.e_recast_r) {
            clearERecast(g, e, h, full_cd);
            return true;
        }
        const pos = c.posOf(g, e);
        const mp = c.posOf(g, mark);
        const dir = c.dirTo(pos, mp);
        const a = &def.abilities[2];
        const hits = joustDash(g, e, d, mp.add(dir.mul(120)), @min(K.e_recast_r, pos.dist(mp) + 140), a, a.damage(@max(1, d.u[4]), c.st(g, e).?.*), 0.30);
        clearERecast(g, e, h, full_cd);
        g.emit(.{ .area = .{ .p = if (hits.len > 0) c.posOf(g, hits.slice()[0]) else mp, .dir = dir.angle(), .radius = a.radius, .a = a, .src = e, .variant = 1 } });
        return true;
    }
    return false;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    const u_rad: f32 = if (c.unit(ctx.g, ctx.e)) |u| u.radius else 65;
    switch (ctx.spell.origin_slot) {
        0 => if (mounted(ctx.h)) {
            d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .start = pos.add(dir.mul(u_rad)), .dir = dir, .speed = 1600, .width = K.q_w, .pierce = false, .vfx_slot = 0 });
            d.u[0..2].* = .{ 1, ctx.spell.rank };
            d.pt[0] = pos.add(dir.mul(u_rad));
            d.f[1] = 30.0 + 20.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.45 * ctx.stats.ad;
        } else {
            const base_ang = dir.angle();
            for ([_]f32{ -0.16, -0.08, 0.0, 0.08, 0.16 }) |off| {
                const pdir = c.Vec2.fromAngle(base_ang + off);
                _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg / 3.0, .{ .start = pos.add(pdir.mul(u_rad)), .dir = pdir, .pierce = false, .vfx_slot = 0, .vfx_variant = 1 });
            }
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = pos.sub(dir.mul(250)), .range = 250, .speed = 1100, .wall_mode = .stop_at_wall });
            if (c.pos(ctx.g, ctx.e)) |p_comp| p_comp.face = base_ang;
        },
        1 => activateW(ctx.g, ctx.e, ctx.h),
        2 => {
            if (!mounted(ctx.h)) return;
            const hits = joustDash(ctx.g, ctx.e, d, ctx.cursor, ctx.spell.def.range, ctx.spell.def, ctx.dmg, 0.35);
            var mark: c.Entity = .none;
            for (hits.slice()) |dst| if (ctx.g.aliveUnit(dst)) |tu| {
                if (tu.kind == .hero) {
                    mark = dst;
                    break;
                }
                if (mark.isNone()) mark = dst;
            };
            const area_p = if (!mark.isNone()) c.posOf(ctx.g, mark) else pos.add(dir.mul(220));
            ctx.g.emit(.{ .area = .{ .p = area_p, .dir = dir.angle(), .radius = ctx.spell.def.radius, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            if (!mark.isNone()) {
                d.ent[2] = mark;
                d.u[4] = ctx.spell.rank;
                d.recast.arm(ctx.h.cd[2], 3.0, 2);
                ctx.h.cd[2] = 0.25;
                c.addBuff(ctx.g, mark, .{ .kind = .stats, .value = 1.0, .time = 3.0, .dur = 3.0, .src = ctx.e });
            }
        },
        3 => {
            if (!mounted(ctx.h)) return;
            const rank = ctx.spell.rank;
            const dest = ctx.g.nav.snap(pos.add(dir.mul(@max(100.0, @min(pos.dist(ctx.cursor), 3500.0 + 500.0 * @as(f32, @floatFromInt(rank -| 1)))))));
            const hp_max = if (c.hp(ctx.g, ctx.e)) |hp| hp.max else ctx.stats.hp;
            c.shieldUnit(ctx.g, ctx.e, hp_max * (0.20 + 0.10 * @as(f32, @floatFromInt(rank -| 1))), K.r_dur);
            const dur = @max(0.4, pos.dist(dest) / 950 + 0.25);
            if (c.buf(ctx.g, ctx.e)) |b| {
                b.add(.{ .kind = .unstoppable, .time = dur });
                b.add(.{ .kind = .ms, .value = 0.50, .time = K.r_dur });
            }
            d.u[5..7].* = .{ 1, rank };
            d.f[5..9].* = .{ dur, K.r_dur, 0.24, 1.0 };
            clearStatsMark(ctx.g, ctx.e, d.ent[3], 2.0);
            d.ent[3] = .none;
            d.pt[1..4].* = .{ pos, dest, pos };
            if (c.spawnZone(ctx.g, ctx.e, pos, 105, K.r_dur, .{ .slot = 3, .dtype = .physical })) |f| f.dir = dir.angle();
            if (c.ord(ctx.g, ctx.e)) |o| o.* = .{ .kind = .move, .point = dest };
        },
        else => {},
    }
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[2] == 1;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (h.rank[1] > 0 and d.u[2] == 0 and h.cd[1] <= 0) activateW(g, e, h);
    if (d.u[2] > 0) {
        if (d.u[2] == 1) {
            if (c.unit(g, target)) |tu| if (!tu.kind.structure()) if (c.hp(g, target)) |thp| {
                return .{ .extra_phys = thp.hp * (0.03 + 0.005 * @as(f32, @floatFromInt(wRank(h) - 1))), .hit_style = .whet, .instant = true, .vfx_slot = 1, .vfx_variant = 1 };
            };
            return .{ .instant = true, .vfx_slot = 1, .vfx_variant = 1 };
        }
        return .{ .instant = true, .vfx_slot = 1, .vfx_variant = 0 };
    }
    return .{};
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.u[2] > 0) {
        d.u[2] -= 1;
        if (d.u[2] == 0) d.f[3..5].* = .{ 0, 0.25 };
    }
    if (!mounted(h)) if (c.unit(g, target)) |tu| if (!tu.kind.structure()) addCourage(g, e, h, if (tu.kind == .hero) 15.0 else 5.0);
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, _: f32, _: c.data.DamageType) void {
    if (!mounted(h)) return;
    const hp = c.hp(g, e) orelse return;
    const kled_max = @max(1.0, max_hp - skaarlMaxHp(h.level));
    if (hp.hp <= kled_max) {
        hp.hp = kled_max;
        dismount(g, e, h);
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc) return;
    const d = c.dyn(h);
    if (mounted(h) and d.u[0] == 1 and !d.ent[0].isNone() and tu.kind == .hero and g.aliveUnit(dst) != null) {
        const dp = c.posOf(g, dst);
        const pp = if (c.pos(g, d.ent[0])) |pcomp| pcomp.p else d.pt[0];
        if (dp.dist(pp) <= K.q_w + tu.radius + 1600 * c.dt + 60) {
            d.u[0] = 2;
            d.ent[1] = dst;
            d.f[2] = 1.5;
            d.ent[0] = .none;
            _ = c.applyCc(g, src, dst, .slow, 1.5, 0.40);
            g.fields.clearSlot(g, src, 0);
            if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), K.q_tether_r, 1.6, 0, .physical)) |fi| {
                g.fields.list[fi].slot = 0;
                g.fields.list[fi].follow_owner = true;
                g.fields.list[fi].resolve_pull = false;
            }
            g.emit(.{ .area = .{ .p = dp, .dir = c.dirTo(dp, c.posOf(g, src)).angle(), .radius = 85, .a = &def.abilities[0], .src = src, .variant = 2 } });
            return;
        }
    }
    if (!mounted(h)) addCourage(g, src, h, if (tu.kind == .hero) 5.0 else 2.0);
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    if (!mounted(kh) and victim_kind != .hero and !victim_kind.structure()) addCourage(g, killer, kh, 4.0);
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    if (!mounted(h)) addCourage(g, killer, h, 30.0);
    if (c.dynConst(h).f[6] > 0) c.addBuff(g, killer, .{ .kind = .ms, .value = 0.50, .time = K.r_dur });
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    g.fields.clearSlot(g, e, 0);
    clearStatsMark(g, e, d.ent[2], 1.0);
    clearStatsMark(g, e, d.ent[3], 2.0);
    d.u[0] = 0;
    d.u[5] = 0;
    d.f[8..10].* = .{ 0, 0 };
    d.ent[0..4].* = @splat(.none);
    h.spell.form = 0;
    h.spell.charges[0] = .{};
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    if (h.cast.slot == 0) {
        if (d.u[7] == 0) {
            d.u[7] = 1;
            const aim_dir = c.dirTo(pos, h.cast.at).angle();
            if (mounted(h)) g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = def.abilities[0].range, .width = K.q_w, .dir = aim_dir, .team = team, .color = def.abilities[0].color }) else g.fx(pos, .{ .kind = .telegraph_cone, .dur = h.cast.t + c.dt, .radius = def.alt_abilities.?[0].range, .width = 0.22, .dir = aim_dir, .team = team, .color = def.alt_abilities.?[0].color });
        }
    } else d.u[7] = 0;
    if (!mounted(h)) addCourage(g, e, h, 2.0 * c.dt);
    if (d.u[0] == 1) {
        if (c.pos(g, d.ent[0])) |pp| d.pt[0] = pp.p else {
            d.u[0] = 0;
            d.ent[0] = .none;
        }
    } else if (d.u[0] == 2) {
        const tgt = d.ent[1];
        if (g.aliveUnit(tgt) == null or c.posOf(g, tgt).dist(pos) > K.q_tether_r) clearQ(g, e, d) else if (c.tickWindow(&d.f[2])) {
            const dmg2 = d.f[1];
            const tp = c.posOf(g, tgt);
            clearQ(g, e, d);
            g.hit(.{ .src = e, .dst = tgt, .amount = dmg2, .dtype = .physical, .flags = .{ .ability = true }, .style = .arc_slash });
            c.displaceUnit(g, tgt, pos, -250);
            _ = c.applyCc(g, e, tgt, .stun, 0.25, 0);
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(tp, pos).angle(), .radius = 120, .a = &def.abilities[0], .src = e, .variant = 0 } });
        }
    }
    if (d.u[2] > 0 and c.tickWindow(&d.f[3])) d.u[2] = 0;
    c.tickDown(&d.f[4], c.dt);
    if (d.recast.tick(c.dt)) |cd_rem| clearERecast(g, e, h, cd_rem);
    if (d.f[9] > 0) {
        if (!mounted(h) or !(if (c.mov(g, e)) |mv| mv.dash_t > 0 else false)) d.f[9] = 0 else c.tickDown(&d.f[9], c.dt);
    }
    if (d.u[5] == 1) {
        if (!mounted(h)) {
            endR(g, e, d);
            d.f[8] = 0;
        } else {
            d.f[5] -= c.dt;
            const lock_foe = c.nearestHero(g, e, pos, 550);
            if (!lock_foe.eql(d.ent[3])) {
                clearStatsMark(g, e, d.ent[3], 2.0);
                d.ent[3] = lock_foe;
                if (!lock_foe.isNone()) c.addBuff(g, lock_foe, .{ .kind = .stats, .value = 2.0, .time = 3.0, .dur = 3.0, .src = e });
            }
            if (!lock_foe.isNone()) {
                d.pt[2] = c.posOf(g, lock_foe);
                if (c.ord(g, e)) |o| o.* = .{ .kind = .move, .point = d.pt[2] };
            } else if (c.ord(g, e)) |o| if (o.kind != .move) {
                o.* = .{ .kind = .move, .point = d.pt[2] };
            };
            d.f[7] -= c.dt;
            if (pos.dist(d.pt[3]) >= 225.0 or d.f[7] <= 0) {
                const move_dir = if (pos.dist(d.pt[3]) > 5.0) pos.sub(d.pt[3]).angle() else c.dirTo(pos, d.pt[2]).angle();
                d.f[7] = 0.24;
                d.pt[3] = pos;
                if (c.spawnZone(g, e, pos, 105, K.r_dur, .{ .slot = 3, .dtype = .physical })) |f| f.dir = move_dir;
            }
            const foe = c.nearestHero(g, e, pos, 160);
            if (!foe.isNone()) {
                endR(g, e, d);
                const foe_pos = c.posOf(g, foe);
                g.hit(.{ .src = e, .dst = foe, .amount = def.abilities[3].damage(@max(1, d.u[6]), c.st(g, e).?.*), .dtype = .physical, .flags = .{ .ability = true }, .style = .charge });
                _ = c.applyCc(g, e, foe, .knockup, 0.75, 0);
                c.displaceUnit(g, foe, pos, 120);
                g.emit(.{ .area = .{ .p = foe_pos, .dir = c.dirTo(pos, foe_pos).angle(), .radius = 160, .a = &def.abilities[3], .src = e } });
                c.addBuff(g, e, .{ .kind = .ms, .value = 0.50, .time = K.r_dur });
                if (c.ord(g, e)) |o| o.* = .{ .kind = .attack, .target = foe };
            } else if (d.f[5] <= 0 or pos.dist(d.pt[2]) < 50) endR(g, e, d);
        }
    }
    if (d.f[6] > 0) {
        c.tickDown(&d.f[6], c.dt);
        if (team < 2) for (g.heroes[team]) |ally| if (g.aliveUnit(ally) != null and c.Vec2.segDist(c.posOf(g, ally), d.pt[1], d.pt[2]) <= 220) c.addBuff(g, ally, .{ .kind = .ms, .value = 0.50, .time = 0.5 });
    }
    if (d.f[8] > 0 and (!mounted(h) or (d.f[6] <= 0 and d.u[5] == 0) or !(if (c.hp(g, e)) |hp| hp.shield > 0.5 else false))) d.f[8] = 0;
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (!mounted(ctx.h)) {
        if (ctx.slot == 0 and ctx.dist < 660) return ctx.cast(ctx.tp.add(ctx.vel.mul(0.15)));
        return ctx.slot == 1 and ctx.dist < 260 and ctx.cast(ctx.p);
    }
    return switch (ctx.slot) {
        3 => if (ctx.dist > 500 and ctx.dist < 2600 and ctx.ehp.hp > ctx.ehp.max * 0.25) ctx.cast(ctx.tp) else false,
        2 => if (c.dynConst(ctx.h).recast.active()) ctx.cast(ctx.tp) else if (ctx.dist < ctx.a.range) ctx.cast(ctx.tp.add(c.dirTo(ctx.p, ctx.tp).mul(100))) else false,
        0 => if (ctx.dist < 760) ctx.cast(ctx.tp.add(ctx.vel.mul(0.2))) else false,
        1 => ctx.dist < 260 and ctx.cast(ctx.p),
        else => false,
    };
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn kledRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.kled);
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}
fn hasArea(r: *const c.Rig, variant: ?u8) bool {
    for (r.g.events.items) |ev| if (ev == .area and ev.area.src.eql(r.me) and (variant == null or ev.area.variant == variant.?)) return true;
    return false;
}
fn hasFieldKind(r: *const c.Rig, kind: c.field.Kind, slot: ?u8) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.owner.eql(r.me) and (slot == null or f.slot == slot.?)) return true;
    return false;
}
fn hasE1Mark(r: *const c.Rig) bool {
    for (c.buf(r.g, r.foe).?.list) |bx| if (bx.kind == .stats and bx.src.eql(r.me) and @abs(bx.value - 1.0) < 0.02) return true;
    return false;
}

test "kled P: skaarl absorbs dismount damage and courage remounts" {
    var r = try kledRig(6650);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const hp = c.hp(r.g, r.me).?;
    const mounted_max = hp.max;
    const kled_only_max = mounted_max - skaarlMaxHp(h.level);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = hp.hp - kled_only_max + 300, .dtype = .true_damage });
    r.tick();
    r.run(0.05);
    try expect(h.spell.form == 1 and c.unit(r.g, r.me).?.alive and hp.max < mounted_max and hp.hp >= kled_only_max - 5);
    r.attack(r.foe);
    r.run(6.0);
    r.stop();
    r.run(0.05);
    try expect(h.spell.form == 0 and hp.max > kled_only_max);
}
test "kled Q: mounted bear trap tethers and yanks, blocked by minions" {
    var r = try kledRig(6900);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 6900, .y = 7000 }, 0.05);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.65);
    const hp_hit = r.foeHp(r.foe);
    try expect(hp_hit < hp0 and c.dynConst(c.hero(r.g, r.me).?).u[0] == 2 and hasFieldKind(&r, .tether, 0));
    r.g.events.clearRetainingCapacity();
    r.run(1.4);
    try expect(r.foeHp(r.foe) < hp_hit and r.foePos().dist(r.myPos()) < 480 and hasArea(&r, 0) and !hasFieldKind(&r, .tether, 0));
    c.hero(r.g, r.me).?.cd[0] = 0;
    r.foeAt(7000, 7000);
    _ = r.g.spawnMinion(.melee, 1, 1, .{ .x = 6650, .y = 7000 }, false);
    r.tick();
    const hp2 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 7000, .y = 7000 }, 0.6);
    try expect(r.foeHp(r.foe) >= hp2 - 1);
}
test "kled Q dismounted: pocket pistol knocks back and builds courage" {
    var r = try kledRig(6700);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    dismount(r.g, r.me, h);
    r.tick();
    const start_x = r.myPos().x;
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 6700, .y = 7000 }, 0.05);
    try expect(r.hasFx(.telegraph_cone));
    r.run(0.10);
    var pq = r.g.w.query(&.{.proj});
    try expect(while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 0 and pr.get(.proj).vfx_variant == 1) break true;
    } else false);
    r.run(0.49);
    try expect(r.myPos().x < start_x - 100 and r.foeHp(r.foe) < hp0 and c.dynConst(h).f[0] > 0);
}
test "kled W: 4 attacks with AS boost and 4th-hit percent current HP bonus" {
    var r = try kledRig(6550);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const base_as = c.st(r.g, r.me).?.as_pct;
    go(&r, 1, r.myPos(), 0.05);
    const mod1 = modifyBasicAttack(r.g, r.me, h, r.foe);
    try expect(c.st(r.g, r.me).?.as_pct > base_as + 0.5 and c.dynConst(h).u[2] == 4 and mod1.instant and mod1.vfx_slot == 1 and mod1.vfx_variant == 0);
    r.g.events.clearRetainingCapacity();
    r.attack(r.foe);
    r.run(3.0);
    r.stop();
    try expect(c.dynConst(h).u[2] == 0 and h.cd[1] > 0 and hasArea(&r, 1));
}
test "kled E: jousting dashes, damages, grants MS and recasts to marked target" {
    var r = try kledRig(6750);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const hp0 = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    go(&r, 2, .{ .x = 6900, .y = 7000 }, 0.45);
    const hp1 = r.foeHp(r.foe);
    try expect(hp1 < hp0 and c.dynConst(h).recast.active() and hasE1Mark(&r));
    r.foeAt(7100, 7000);
    r.g.events.clearRetainingCapacity();
    go(&r, 2, .{ .x = 6400, .y = 7000 }, 0.5);
    try expect(r.foeHp(r.foe) < hp1 and !c.dynConst(h).recast.active() and r.myPos().x > 6900 and hasArea(&r, 1) and !hasE1Mark(&r));
}
test "kled R: charge grants shield, impacts first hero, and speeds allies on trail" {
    var r = try kledRig(7400);
    defer r.deinit();
    r.g.teleport(r.ally, .{ .x = 6500, .y = 7050 });
    const hp0 = r.foeHp(r.foe);
    const ally_ms0 = c.st(r.g, r.ally).?.ms;
    r.g.events.clearRetainingCapacity();
    go(&r, 3, .{ .x = 8500, .y = 7000 }, 0.1);
    try expect(c.hp(r.g, r.me).?.shield > 300 and c.st(r.g, r.ally).?.ms > ally_ms0 * 1.2 and hasFieldKind(&r, .ground_zone, 3) and !hasFieldKind(&r, .block_proj, null));
    r.run(1.5);
    try expect(r.foeHp(r.foe) < hp0 and r.myPos().x > 7100 and hasArea(&r, null));
}

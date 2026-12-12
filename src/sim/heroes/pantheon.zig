const c = @import("common.zig");

const K = .{ .w_dash = @as(u8, 1), .w_emp = @as(u8, 2), .e_emp = @as(u8, 4), .r_act = @as(u8, 8), .r_mask = @as(u8, 0x30), .r_spear = @as(u8, 0x40), .r_meteor = @as(u8, 0x80), .cone_ang = @as(f32, c.std.math.pi / 6.0), .r_desc = @as(f32, 0.90), .r_skid = @as(f32, 300.0) };

pub const def: c.data.HeroDef = .{
    .name = "潘森",
    .title = "不灭之矛",
    .role = "近战 · 战士 / 刺客",
    .lore = "阿崔斯承受星灵坠落之痛却未曾屈膝，以凡人之躯挥起不灭之矛。",
    .passive = .{ "不死之志", "普攻或施放技能获得 1 层斗志（上限 5 层）；满层时强化下一个基础技能；开局、回城与重生时回满" },
    .base = .{ .hp = 650, .mp = 317, .hp_regen = 1.5, .mp_regen = 1.5, .ad = 64, .armor = 40, .mr = 28, .attack_speed = 0.658, .ms = 345, .range = 175 },
    .per = .{ .hp = 109, .mp = 31, .hp_regen = 0.13, .mp_regen = 0.09, .ad = 3.3, .armor = 4.95, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .eclipse, .merc_treads, .sundered_sky, .black_cleaver, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{ .style = .arc_slash, .windup = 0.25, .recover = 0.10, .name = "彗星矛", .desc = "瞬按突刺返还 60% 冷却；蓄力投掷长矛对低血目标增伤（穿透后续减半）；满斗志附加额外物理伤害", .kind = .special, .cd = 11, .cd_per = 0.75, .mana = 25, .dmg = 70, .dmg_per = 30, .ap = 0.50, .dtype = .physical, .range = 1200, .radius = 60, .speed = 2200 },
        .{ .style = .vault, .windup = 0, .recover = 0.12, .name = "盾牌跃击", .desc = "跃向目标造成最大生命百分比物理伤害并眩晕 1 秒，重置普攻；满斗志使下次普攻连击 3 次", .kind = .special, .cd = 13, .cd_per = 1, .mana = 55, .dtype = .physical, .range = 600, .cc = .stun, .cc_amt = 1, .cc_dur = 1.0 },
        .{ .style = .wall_field, .windup = 0, .recover = 0.10, .name = "圣盾庇护", .desc = "举盾引导 1.5 秒免疫正面非塔伤害并持续扇形打击（总伤上限 100% 攻击）；可提前再按结束并猛击", .kind = .special, .cd = 22, .cd_per = 1, .mana = 80, .dtype = .physical, .range = 525, .radius = K.cone_ang },
        .{ .style = .ult_burst, .windup = 0.50, .recover = 0.20, .name = "天崩地裂", .desc = "标记目标区域后飞跃降落，对范围内敌人造成魔法伤害并减速 40%–60%（2 秒）", .kind = .special, .cd = 160, .cd_per = 20, .mana = 100, .dmg = 250, .dmg_per = 150, .ap = 0.80, .dtype = .magic, .range = 5500, .radius = 350 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn hasFlag(h: *const c.comp.Hero, flag: u8) bool {
    return (c.dynConst(h).u[7] & flag) != 0;
}
fn setFlag(h: *c.comp.Hero, flag: u8, on: bool) void {
    const d = c.dyn(h);
    if (on) d.u[7] |= flag else d.u[7] &= ~flag;
}
fn consumeOrGainStack(h: *c.comp.Hero) bool {
    const d = c.dyn(h);
    if (d.u[2] >= 5) {
        d.u[2] = 0;
        return true;
    }
    d.u[2] = @min(5, d.u[2] +| 1);
    return false;
}
fn findWEnemy(g: *c.Game, e: c.Entity, pos: c.Vec2, cursor: c.Vec2) c.Entity {
    const my_team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        const score = tp.dist(cursor);
        if (tp.dist(pos) - u.radius <= 600.0 and score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn findWWard(g: *const c.Game, pos: c.Vec2, cursor: c.Vec2) ?c.Vec2 {
    var best: ?c.Vec2 = null;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (g.wards.list) |w| if (w.active and w.p.dist(pos) <= 600.0 and w.p.dist(cursor) < best_score) {
        best_score = w.p.dist(cursor);
        best = w.p;
    };
    return best;
}
fn emitQTelegraph(g: *c.Game, e: c.Entity, pos: c.Vec2, at: c.Vec2, is_thrown: bool, color: [3]f32) void {
    const q_dir = c.dirTo(pos, at);
    const q_range: f32 = if (is_thrown) 1200.0 else 575.0;
    g.fx(pos, .{ .kind = .telegraph_rect, .dur = c.dt * 1.15, .radius = q_range, .width = if (is_thrown) @as(f32, 55.0) else 60.0, .dir = q_dir.angle(), .to = pos.add(q_dir.mul(q_range)), .team = c.teamOf(g, e), .color = color });
}
fn dealEConeDamage(g: *c.Game, e: c.Entity, pos: c.Vec2, angle: f32, full_dmg: f32) void {
    if (full_dmg <= 0) return;
    for (c.effect.queryCone(g, e, c.teamOf(g, e), pos, angle, 525.0, K.cone_ang, .{}).slice()) |dst| {
        const tu = c.unit(g, dst) orelse continue;
        const is_minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
        g.hit(.{ .src = e, .dst = dst, .amount = if (is_minion) full_dmg * 0.50 else full_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .cleave });
    }
}
fn endEChannel(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const cursor = d.channel.cursor;
    d.channel = .{};
    const pos = c.posOf(g, e);
    const angle = c.dirTo(pos, cursor).angle();
    const rem_frac = @max(0.0, @min(0.20, 1.00 - d.f[4]));
    if (rem_frac > 0.001) {
        dealEConeDamage(g, e, pos, angle, c.statsOf(g, e).ad * rem_frac);
        d.f[4] = @min(1.00, d.f[4] + rem_frac);
    }
    if (hasFlag(h, K.e_emp)) {
        setFlag(h, K.e_emp, false);
        d.f[8] = 1.5;
        c.addMs(g, e, 0.60, 1.5, true);
    }
    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = 525, .a = &def.abilities[2], .src = e, .variant = 0 } });
}
fn resolveWImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    setFlag(h, K.w_dash, false);
    d.f[9] = 0.0;
    const emp = hasFlag(h, K.w_emp);
    setFlag(h, K.w_emp, false);
    const pos = c.posOf(g, e);
    const target = d.ent[0];
    d.ent[0] = .none;
    var impact_p = pos;
    if (!target.isNone() and g.aliveUnit(target) != null) {
        impact_p = c.posOf(g, target);
        if (pos.dist(impact_p) <= 800.0) {
            const st = c.statsOf(g, e);
            const pct = 0.06 + 0.005 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))) + 0.01 * (st.ap / 100.0);
            if (c.hp(g, target)) |thp| if (c.unit(g, target)) |tu| {
                const dmg = if (tu.kind != .hero) c.std.math.clamp(thp.max * pct, 60.0, 150.0) else thp.max * pct;
                g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = def.abilities[1].style });
                _ = c.applyCc(g, e, target, .stun, 1.0, 1.0);
            };
        }
    }
    g.emit(.{ .area = .{ .p = impact_p, .dir = if (c.pos(g, e)) |ps| ps.face else 0.0, .radius = 180.0, .a = &def.abilities[1], .src = e, .variant = 0 } });
    if (c.atk(g, e)) |at| {
        at.cd = 0;
        at.windup = 0;
    }
    if (emp) d.f[2] = 4.0;
}

pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot != 1) return true;
    const pos = c.posOf(g, e);
    const cur = cursor orelse pos;
    return !findWEnemy(g, e, pos, cur).isNone() or findWWard(g, pos, cur) != null;
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.u[3] == 1 or d.u[3] == 3) {
        d.pt[0] = p;
        if (c.pos(g, e)) |pos| pos.face = c.dirTo(pos.p, p).angle();
    }
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return if (slot == 0 and c.dynConst(h).u[4] == 2) 1 else 0;
}
pub fn untargetable(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return hasFlag(h, K.r_act) and d.f[5] > 0 and d.f[5] <= 0.60;
}
pub fn blocksDamage(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, src: c.Entity) bool {
    const d = c.dynConst(h);
    if (!d.channel.active or d.channel.slot != 2 or src.isNone()) return false;
    if (c.unit(g, src)) |su| if (su.kind == .tower) return false;
    const dp = c.posOf(g, dst);
    const sp = c.posOf(g, src);
    return sp.dist(dp) >= 1e-3 and c.dirTo(dp, d.channel.cursor).dot(c.dirTo(dp, sp)) > 0.0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[2] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (c.dynConst(h).f[2] <= 0) .{} else .{ .bonus = -c.statsOf(g, e).ad * (1.0 - c.effect.levelLerp(h.level, 0.40, 0.55)), .hit_style = .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    d.u[2] = @min(5, d.u[2] +| 1);
    if (d.f[2] > 0) {
        d.f[2] = 0.0;
        const pos = c.posOf(g, e);
        if (g.aliveUnit(target) != null) g.emit(.{ .area = .{ .p = pos, .dir = c.dirTo(pos, c.posOf(g, target)).angle(), .radius = 220.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
        const hit_dmg = c.statsOf(g, e).ad * c.effect.levelLerp(h.level, 0.40, 0.55);
        for (0..2) |_| {
            if (g.aliveUnit(target) == null) break;
            g.hit(.{ .src = e, .dst = target, .amount = hit_dmg, .dtype = .physical, .flags = .{ .basic = true }, .style = .arc_slash });
            d.u[2] = @min(5, d.u[2] +| 1);
        }
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot == 2) endEChannel(g, e, h);
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 0) {
        if (d.u[3] == 0) {
            if (!c.abilities.ready(h, 0) or h.cast_lock > 0 or h.cast.slot < 4) return false;
            d.u[3] = 1;
            d.f[0] = 0.0;
            d.pt[0] = cursor;
            if (c.pos(g, e)) |pos| pos.face = c.dirTo(pos.p, cursor).angle();
            return true;
        } else if (d.u[3] >= 1 and d.u[3] <= 3) {
            d.u[4] = if (d.u[3] != 2 and d.f[0] <= 0.35) 1 else 2;
            if (d.u[3] != 2) d.pt[0] = cursor;
            d.u[3] = 0;
            return false;
        }
    }
    if (slot == 2 and d.channel.active and d.channel.slot == 2) {
        endEChannel(g, e, h);
        return true;
    }
    return false;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const emp = consumeOrGainStack(ctx.h);
            const bad = bonusAd(ctx.h, ctx.stats);
            const total_base_dmg = ctx.dmg + 1.15 * bad + (if (emp) c.effect.levelLerp(ctx.h.level, 20.0, 265.88) + 1.15 * bad else 0.0);
            const dir = c.dirTo(pos, ctx.cursor);
            const mode = if (d.u[4] != 0) d.u[4] else 1;
            d.u[4] = 0;
            if (mode == 1) {
                ctx.h.cd[0] *= 0.40;
                for (c.effect.queryRect(ctx.g, ctx.e, team, pos, dir.angle(), 575.0, 60.0, .{}).slice()) |dst| {
                    var dmg = total_base_dmg;
                    if (c.hp(ctx.g, dst)) |dhp| if (dhp.hp <= dhp.max * 0.25) {
                        dmg *= 1.5;
                    };
                    ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                }
                ctx.g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = 575, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            } else {
                d.f[1] = total_base_dmg;
                d.u[5..7].* = .{ @intFromBool(emp), 0 };
                const u_rad: f32 = if (c.unit(ctx.g, ctx.e)) |u| u.radius else 65.0;
                _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, null, 1.0, .{ .start = pos.add(dir.mul(u_rad * 0.5)), .dir = dir, .speed = 2200.0, .range = 1200.0, .width = 55.0, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .pierce = true, .vfx_slot = 0, .vfx_variant = @intFromBool(emp), .color = ctx.spell.def.color });
            }
        },
        1 => {
            const emp = consumeOrGainStack(ctx.h);
            const tgt = findWEnemy(ctx.g, ctx.e, pos, ctx.cursor);
            const dest = if (!tgt.isNone()) c.posOf(ctx.g, tgt) else findWWard(ctx.g, pos, ctx.cursor) orelse return;
            d.ent[0] = tgt;
            setFlag(ctx.h, K.w_emp, emp);
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = dest, .range = 600.0, .speed = 1800.0, .slot = 1, .arc_h = 1.75, .wall_mode = .cross_if_landable })) {
                setFlag(ctx.h, K.w_dash, true);
                d.f[9] = 1.0;
            } else if (!tgt.isNone()) resolveWImpact(ctx.g, ctx.e, ctx.h) else if (emp) {
                d.f[2] = 4.0;
                setFlag(ctx.h, K.w_emp, false);
            }
        },
        2 => {
            setFlag(ctx.h, K.e_emp, consumeOrGainStack(ctx.h));
            d.f[3..5].* = .{ 0.0, 0.0 };
            const e_ang = c.dirTo(pos, ctx.cursor).angle();
            if (c.pos(ctx.g, ctx.e)) |p| p.face = e_ang;
            c.startChannel(ctx.h, 2, 1.5, ctx.cursor, .none, true);
            ctx.g.fx(pos, .{ .kind = .telegraph_cone, .dur = 0.36, .radius = 525.0, .width = K.cone_ang, .dir = e_ang, .team = team, .color = c.style.vfx_pal.ember });
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = e_ang, .radius = 525.0, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        3 => {
            d.u[2] = @min(5, d.u[2] +| 1);
            const r_dir = c.dirTo(pos, ctx.cursor);
            const land_p = ctx.g.nav.snap(pos.add(r_dir.mul(@min(5500.0, ctx.cursor.sub(pos).len()))));
            const crash_p = if (pos.dist(land_p) > K.r_skid + 100.0) ctx.g.nav.snap(land_p.sub(r_dir.mul(K.r_skid))) else land_p;
            d.pt[1..3].* = .{ land_p, crash_p };
            d.f[5..7].* = .{ K.r_desc, ctx.dmg };
            d.f[10] = 0.0;
            d.u[7] = (d.u[7] & (K.w_dash | K.w_emp | K.e_emp)) | K.r_act | (@as(u8, @intCast(c.std.math.clamp(ctx.spell.rank, 1, 3))) << 4);
            if (c.pos(ctx.g, ctx.e)) |p| p.face = r_dir.angle();
            ctx.g.fx(land_p, .{ .kind = .telegraph_ring, .dur = K.r_desc + 0.10, .radius = 350.0, .inner = 160.0, .team = team, .color = c.style.vfx_pal.ember });
            if (crash_p.dist(land_p) > 40.0) ctx.g.fx(crash_p, .{ .kind = .telegraph_rect, .dur = K.r_desc + 0.10, .radius = crash_p.dist(land_p), .width = 115.0, .dir = c.dirTo(crash_p, land_p).angle(), .to = land_p, .team = team, .color = c.style.vfx_pal.ember });
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or !flags.proc) return;
    const d = c.dyn(h);
    var dmg = d.f[1];
    if (c.hp(g, dst)) |dhp| if (dhp.hp <= dhp.max * 0.25) {
        dmg *= 1.5;
    };
    if (d.u[6] > 0) dmg *= 0.50;
    d.u[6] +|= 1;
    g.hit(.{ .src = src, .dst = dst, .amount = @max(0.0, dmg - 1.0), .dtype = .physical, .flags = .{ .ability = true }, .style = .arc_slash });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.u[2] = 5;
    }
    if (h.recall > 0) d.u[1] = 1 else if (d.u[1] == 1) {
        d.u[1] = 0;
        if (g.inFountain(e)) d.u[2] = 5;
    }
    if (d.u[3] == 1 or d.u[3] == 3) {
        d.f[0] += c.dt;
        const is_thrown = d.f[0] > 0.35;
        d.u[3] = if (is_thrown) 3 else 1;
        emitQTelegraph(g, e, c.posOf(g, e), d.pt[0], is_thrown, if (is_thrown) c.style.gold else c.style.vfx_pal.ice);
        if (d.f[0] >= 4.0) {
            d.u[3] = 2;
            c.abilities.cast(g, e, 0, d.pt[0]);
        }
    }
    if (h.cast.slot == 0 and h.cast.t > 0) emitQTelegraph(g, e, c.posOf(g, e), h.cast.at, d.u[4] == 2, c.style.gold);
    for ([3]*f32{ &d.f[2], &d.f[8], &d.f[7] }) |t| c.tickDown(t, c.dt);
    if (hasFlag(h, K.w_dash)) {
        if (c.mov(g, e)) |m| if (m.dash_t <= 0) resolveWImpact(g, e, h);
    } else if (d.f[9] > 0) d.f[9] = 0.0;
    if (d.channel.active and d.channel.slot == 2) {
        const pos = c.posOf(g, e);
        const angle = c.dirTo(pos, d.channel.cursor).angle();
        if (c.pos(g, e)) |p| p.face = angle;
        d.f[3] += c.dt;
        while (d.f[3] >= 0.125) {
            d.f[3] -= 0.125;
            const step_frac = @max(0.0, @min(0.08, 1.00 - d.f[4]));
            if (step_frac > 0.001) {
                dealEConeDamage(g, e, pos, angle, c.statsOf(g, e).ad * step_frac);
                d.f[4] += step_frac;
                if ((@as(u32, @intFromFloat(@round(d.f[4] / 0.08))) & 1) == 0) g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = 525.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
            }
        }
    }
    if (!hasFlag(h, K.r_act)) return;
    if (d.f[5] > 0.60) if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) {
        setFlag(h, K.r_act, false);
        d.f[5] = 0.0;
        d.f[10] = 0.0;
        g.emit(.{ .cancel = .{ .src = e } });
        return;
    };
    d.f[5] -= c.dt;
    if (d.f[5] <= 0.60 and d.f[5] > 0) {
        d.f[10] = d.f[5];
        const crash_p = d.pt[2];
        const r_dir = c.dirTo(crash_p, d.pt[1]);
        if (!hasFlag(h, K.r_spear)) {
            setFlag(h, K.r_spear, true);
            g.fx(crash_p, .{ .kind = .sky_drop, .dur = 0.28, .to = crash_p.sub(r_dir.mul(160.0)), .up = 11.5, .radius = 28.0, .color = c.style.gold });
            g.emit(.{ .area = .{ .p = crash_p, .dir = r_dir.angle(), .radius = 120.0, .a = &def.abilities[3], .src = e, .variant = 1 } });
        }
        if (d.f[5] <= 0.40 and !hasFlag(h, K.r_meteor)) {
            setFlag(h, K.r_meteor, true);
            g.fx(crash_p, .{ .kind = .sky_drop, .dur = 0.48, .to = crash_p.sub(r_dir.mul(480.0)), .up = 14.0, .radius = 160.0, .color = c.style.vfx_pal.ember });
        }
    }
    if (d.f[5] <= 0) {
        setFlag(h, K.r_act, false);
        d.f[10] = 0.0;
        const crash_p = d.pt[2];
        const land_p = d.pt[1];
        const r_ang = c.dirTo(crash_p, land_p).angle();
        if (c.pos(g, e)) |p| {
            p.p = crash_p;
            p.prev = crash_p;
            p.face = r_ang;
        }
        if (c.mov(g, e)) |m| c.movement.stop(m);
        if (crash_p.dist(land_p) > 20.0) {
            if (c.dashUnit(g, e, .{ .cursor = land_p, .range = K.r_skid + 80.0, .speed = 1500.0, .slot = 3, .wall_mode = .cross_if_landable })) d.f[7] = 0.28 else if (c.pos(g, e)) |p| {
                p.p = land_p;
                p.prev = land_p;
            }
        }
        const r_idx = c.rankIdx(@max(1, (d.u[7] & K.r_mask) >> 4), 3);
        _ = c.circleHit(g, e, land_p, 350.0, &def.abilities[3], d.f[6], .{ .kind = .slow, .dur = 2.0, .amt = 0.40 + 0.10 * @as(f32, @floatFromInt(r_idx)) }, .{});
        g.emit(.{ .area = .{ .p = crash_p.lerp(land_p, 0.45), .dir = r_ang, .radius = 350.0, .a = &def.abilities[3], .src = e, .variant = 0 } });
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (d.u[3] == 1 or d.u[3] == 3) blk: {
            if (ctx.dist <= 575.0 and d.f[0] < 0.35) _ = ctx.cast(ctx.tp) else if (ctx.dist <= 1150.0 and d.f[0] >= 0.40) _ = ctx.cast(ctx.tp.add(ctx.vel.mul(0.20)));
            break :blk true;
        } else c.aiLead(ctx, 1100.0, 0.15),
        1 => c.aiTarget(ctx, 600.0),
        2 => if (!d.channel.active and (my_hp.hp < my_hp.max * 0.75 or ctx.ehp.hp < ctx.ehp.max * 0.60)) c.aiTarget(ctx, 500.0) else false,
        3 => if (ctx.dist > 800.0 and ctx.dist <= 5000.0 and ctx.ehp.hp < ctx.ehp.max * 0.60 and ctx.p.dist(ctx.tp) > 800.0) ctx.cast(ctx.tp) else false,
        else => false,
    };
}
fn prepDummy(r: *c.Rig, e: c.Entity, x: f32, y: f32) *c.comp.Health {
    r.meAt(6400, 7000);
    r.maxLevel(e);
    r.g.teleport(e, .{ .x = x, .y = y });
    r.tick();
    r.run(0.05);
    const fhp = c.hp(r.g, e).?;
    fhp.hp = fhp.max;
    c.hero(r.g, e).?.mp = c.st(r.g, e).?.mp;
    c.hero(r.g, r.me).?.cd = .{ 0, 0, 0, 0 };
    r.fullMp();
    return fhp;
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "pantheon P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.pantheon);
    defer r.deinit();
    const fhp = prepDummy(&r, r.foe, 6560, 7000);
    const h = c.hero(r.g, r.me).?;
    try expect(c.dynConst(h).u[2] == 5);
    r.cast(0, .{ .x = 6560, .y = 7000 });
    castRun(&r, 0, .{ .x = 6560, .y = 7000 }, 0.40);
    try expect(c.dynConst(h).u[2] == 0 and h.cd[0] < 4.0);
    r.attack(r.foe);
    r.run(3.0);
    r.stop();
    try expect(c.dynConst(h).u[2] >= 2);
    r.run(4.0);
    const fhp2 = prepDummy(&r, r.g.heroes[1][1], 7100, 7000);
    const f1_before = fhp.hp;
    const f2_before = fhp2.hp;
    castRun(&r, 0, .{ .x = 7100, .y = 7000 }, 0.45);
    try expect(r.hasFx(.telegraph_rect));
    castRun(&r, 0, .{ .x = 7100, .y = 7000 }, 0.85);
    const f1_dmg = f1_before - fhp.hp;
    const f2_dmg = f2_before - fhp2.hp;
    try expect(f1_dmg > 50.0 and f2_dmg > 15.0 and f2_dmg < f1_dmg * 0.70);
    _ = prepDummy(&r, r.foe, 6750, 7000);
    c.dyn(h).u[2] = 5;
    const hp0 = fhp.hp;
    castRun(&r, 1, .{ .x = 6750, .y = 7000 }, 0.05);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.0);
    r.run(0.30);
    try expect(r.hasBuff(r.foe, .stun) and fhp.hp < hp0 and c.dynConst(h).u[2] == 0 and c.dynConst(h).f[2] > 0.0);
    const hp_after_w = fhp.hp;
    r.attack(r.foe);
    r.run(0.60);
    r.stop();
    try expect(fhp.hp < hp_after_w and c.dynConst(h).u[2] == 3);
    const rear_foe = r.g.heroes[1][1];
    _ = prepDummy(&r, r.foe, 6650, 7000);
    _ = prepDummy(&r, rear_foe, 6150, 7000);
    const my_hp = c.hp(r.g, r.me).?;
    const front_hp0 = fhp.hp;
    castRun(&r, 2, .{ .x = 6800, .y = 7000 }, 0.25);
    try expect(r.hasFx(.telegraph_cone));
    const hp_before_front = my_hp.hp;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 300.0, .dtype = .physical, .flags = .{ .ability = true } });
    r.run(0.05);
    try expect(my_hp.hp >= hp_before_front - 1.0);
    const hp_before_rear = my_hp.hp;
    r.g.hit(.{ .src = rear_foe, .dst = r.me, .amount = 300.0, .dtype = .physical, .flags = .{ .ability = true } });
    r.run(0.05);
    try expect(my_hp.hp < hp_before_rear - 50.0);
    castRun(&r, 2, .{ .x = 6800, .y = 7000 }, 0.10);
    try expect(fhp.hp < front_hp0);
    const landing = c.Vec2.init(8000, 7000);
    _ = prepDummy(&r, r.foe, landing.x, landing.y);
    const foe_hp0 = fhp.hp;
    castRun(&r, 3, landing, 0.60);
    try expect(r.hasFx(.telegraph_ring) and r.hasFx(.telegraph_rect));
    r.run(0.45);
    try expect(c.kits.untargetable(r.g, r.me) and r.hasFx(.sky_drop));
    r.run(0.70);
    try expect(r.myPos().dist(landing) < 80.0 and fhp.hp < foe_hp0 - 150.0 and r.hasBuff(r.foe, .slow));
}

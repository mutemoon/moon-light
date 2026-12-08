//! Yone (永恩) — 封魔剑魂：双倍暴击与双刃混伤、Q 积风穿刺旋风击飞、W 锥形百分比混伤护盾、E 灵体标记真伤回归、R 封命拉回击飞。
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const q_range: f32 = 450.0;
const q_half_width: f32 = 75.0;
const q_stack_dur: f32 = 6.0;
const q3_range: f32 = 1050.0;
const q3_speed: f32 = 1500.0;
const q3_width: f32 = 110.0;
const q3_dash_range: f32 = 450.0;
const q3_dash_speed: f32 = 1500.0;
const q3_knockup_dur: f32 = 0.75;

const w_range: f32 = 600.0;
const w_half_angle: f32 = 0.70;
const w_shield_dur: f32 = 1.5;

const e_dash_range: f32 = 300.0;
const e_dash_speed: f32 = 1200.0;
const e_dur: f32 = 5.0;
const e_mark_tag: f32 = 701.0;
const e_mark_lethal_tag: f32 = 702.0;

const r_range: f32 = 1000.0;
const r_half_width: f32 = 112.5;
const r_knockup_dur: f32 = 1.0;

pub const def: data.HeroDef = .{
    .name = "永恩",
    .title = "封魔剑魂",
    .role = "战士、刺客",
    .lore = "双刃在手，一刃斩魂、一刃诛魔的复苏剑客，循灵体追猎命定之敌。",
    .passive = .{
        "狩人之道",
        "暴击率翻倍（超出100%转化为攻击力）；每第二次普攻造成50%物理与50%魔法混合伤害。",
    },
    .visual_base = .glint,
    .resource = .none,
    .projectile_speed = 0,
    .base = .{
        .hp = 620,
        .mp = 0,
        .hp_regen = 1.5,
        .ad = 60,
        .armor = 33,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 345,
        .range = 175,
    },
    .per = .{
        .hp = 105,
        .hp_regen = 0.15,
        .ad = 2.0,
        .armor = 4.6,
        .mr = 2.05,
        .as_pct = 0.035,
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_blade,
        .berserkers,
        .botrk,
        .infinity_edge,
        .deaths_dance,
        .bloodthirster,
    },
    .abilities = .{
        .{
            .name = "致命钢刺",
            .desc = "向前突刺并叠加旋风烈斩；2层时冲刺并击出穿透旋风击飞敌人。冷却与前摇随攻速缩短。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 4,
            .mana = 0,
            .dmg = 25,
            .dmg_per = 25,
            .ad = 1.10,
            .dtype = .physical,
            .range = q_range,
            .radius = q_half_width,
            .windup = 0.35,
            .recover = 0.08,
        },
        .{
            .name = "灵魂斩裂",
            .desc = "大范围锥形横斩，造成最大生命值混合伤害并获得护盾；命中英雄时护盾翻倍。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 14,
            .mana = 0,
            .dmg = 10,
            .dmg_per = 10,
            .dtype = .magic,
            .range = w_range,
            .radius = w_half_angle,
            .windup = 0.30,
            .recover = 0.08,
        },
        .{
            .name = "灵魂游离",
            .desc = "向前突进进入灵魂形态，获得递增移速并记录伤害；5秒后或再次施放回归灵体并引爆真实伤害。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 3,
            .mana = 0,
            .dtype = .true_damage,
            .range = e_dash_range,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "命运之锁",
            .desc = "短暂蓄力后沿直线闪现斩击，将沿途所有敌人拉向终点并击飞1秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 0,
            .dmg = 200,
            .dmg_per = 200,
            .dtype = .physical,
            .range = r_range,
            .radius = r_half_width,
            .windup = 0.75,
            .recover = 0.12,
        },
    },
};

fn baseAd(h: *const comp.Hero) f32 {
    const d = data.hero(h.kind);
    return d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level - 1));
}

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    return @max(0.0, st.ad - baseAd(h));
}

fn qCooldown(as_pct: f32) f32 {
    const scale = std.math.clamp(as_pct / 1.20, 0.0, 1.0);
    return @max(1.33, 4.0 * (1.0 - scale * 0.6675));
}

fn wCooldown(as_pct: f32) f32 {
    const scale = std.math.clamp(as_pct / 1.20, 0.0, 1.0);
    return @max(6.0, 14.0 * (1.0 - scale * 0.5715));
}

fn eMarkRatio(rank: u8) f32 {
    return 0.25 + 0.025 * @as(f32, @floatFromInt(rank -| 1));
}

fn isEMarkVal(val: f32) bool {
    return @abs(val - e_mark_tag) < 0.02 or @abs(val - e_mark_lethal_tag) < 0.02;
}

fn setEMarkBuff(g: *Game, src: Entity, dst: Entity, stored: f32, rem: f32) void {
    if (rem <= 0 or g.aliveUnit(dst) == null) return;
    const bf = g.w.get(dst, .buffs) orelse return;
    const dhp = g.w.get(dst, .health) orelse return;
    const tag_val = if (stored >= dhp.hp) e_mark_lethal_tag else e_mark_tag;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and isEMarkVal(bx.value)) {
            bx.value = tag_val;
            bx.time = rem;
            bx.dur = e_dur;
            return;
        }
    }
    bf.add(.{ .kind = .stats, .value = tag_val, .time = rem, .dur = e_dur, .src = src });
}

fn clearEMarkBuff(g: *Game, src: Entity, dst: Entity) void {
    const bf = g.w.get(dst, .buffs) orelse return;
    var removed = false;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and isEMarkVal(bx.value)) {
            bx.* = .{};
            removed = true;
        }
    }
    if (removed) bf.settle();
}

fn storeEMark(g: *Game, src: Entity, h: *comp.Hero, target: Entity, raw_dealt: f32) void {
    const dyn = c.dyn(h);
    const rank = if (dyn.u[2] > 0) dyn.u[2] else @max(1, h.rank[2]);
    const add = raw_dealt * eMarkRatio(rank);
    if (add <= 0) return;

    var free_idx: ?usize = null;
    var min_idx: usize = 0;
    var min_val: f32 = std.math.floatMax(f32);
    for (0..4) |i| {
        if (dyn.ent[i].eql(target)) {
            dyn.f[i] += add;
            setEMarkBuff(g, src, target, dyn.f[i], dyn.recast.timer);
            return;
        }
        if (dyn.ent[i].isNone() and free_idx == null) free_idx = i;
        if (dyn.f[i] < min_val) {
            min_val = dyn.f[i];
            min_idx = i;
        }
    }
    const idx = free_idx orelse min_idx;
    if (!dyn.ent[idx].isNone() and !dyn.ent[idx].eql(target)) {
        clearEMarkBuff(g, src, dyn.ent[idx]);
    }
    dyn.ent[idx] = target;
    dyn.f[idx] = add;
    setEMarkBuff(g, src, target, add, dyn.recast.timer);
}

fn snapBackE(g: *Game, e: Entity, h: *comp.Hero, full_cd: f32) void {
    const dyn = c.dyn(h);
    if (!dyn.recast.active()) return;
    const anchor = dyn.pt[0];
    var targets: [4]Entity = @splat(.none);
    var marks: [4]f32 = @splat(0);
    for (0..4) |i| {
        targets[i] = dyn.ent[i];
        marks[i] = dyn.f[i];
        dyn.ent[i] = .none;
        dyn.f[i] = 0;
    }
    dyn.recast.reset();
    dyn.pt[0] = .{};
    dyn.f[7] = 0;
    g.fields.clearSlot(g, e, 2);
    h.cd[2] = full_cd;
    h.cd_max[2] = full_cd;

    const e_ab = &def.abilities[2];
    if (g.w.get(e, .pos)) |pos| {
        const old_p = pos.p;
        const dest = c.kits.clampPos(g, e, g.nav.snap(anchor));
        const back_dir = c.dirTo(old_p, dest).angle();
        g.emit(.{ .area = .{ .p = old_p, .dir = back_dir, .radius = @max(old_p.dist(dest), 60.0), .a = e_ab, .src = e, .variant = 1 } });
        pos.p = dest;
        pos.prev = dest;
        g.emit(.{ .area = .{ .p = dest, .dir = back_dir, .radius = 120.0, .a = e_ab, .src = e, .variant = 3 } });
    }
    if (g.w.get(e, .mover)) |m| m.* = .{};

    for (targets, marks) |dst, amt| {
        if (!dst.isNone()) clearEMarkBuff(g, e, dst);
        if (g.aliveUnit(dst) != null and !c.kits.realmIsolated(g, e, dst)) {
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 140.0, .a = e_ab, .src = e, .variant = 2 } });
            if (amt >= 1.0) {
                g.hit(.{ .src = e, .dst = dst, .amount = amt, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .dash_strike, .variant = 2 });
            }
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    // Way of the Hunter: double crit chance; excess > 100% converts to AD
    s.crit *= 2.0;
    if (s.crit > 1.0) {
        s.ad += (s.crit - 1.0) * 50.0;
        s.crit = 1.0;
    }
    // Soul Unbound: ramping 10% -> 30% bonus MS over 5s
    const dyn = c.dynConst(h);
    if (dyn.recast.active()) {
        const ramp = 0.10 + 0.20 * std.math.clamp(dyn.recast.elapsed / e_dur, 0.0, 1.0);
        s.ms *= (1.0 + ramp);
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const dyn = c.dyn(h);
    if (dyn.u[1] == 0) return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};
    const st = g.w.get(e, .stats).?.*;
    const crit_scale: f32 = if (st.crit >= 1.0) (1.75 + st.crit_dmg) else 1.0;
    return .{
        .bonus = -st.ad * 0.5,
        .magic_bonus = st.ad * 0.5 * crit_scale,
        .hit_style = .arc_slash,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    const h = g.w.get(e, .hero) orelse return;
    const dyn = c.dyn(h);
    dyn.u[1] = if (dyn.u[1] == 0) 1 else 0;
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    if (slot == 0 and c.dynConst(h).stacks.count >= 2) return 1;
    return 0;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const st = g.w.get(e, .stats).?.*;
    if (slot == 0) {
        const cd = qCooldown(st.as_pct);
        h.cd[0] = cd;
        h.cd_max[0] = cd;
        c.dyn(h).u[0] = 1;
    } else if (slot == 1) {
        const cd = wCooldown(st.as_pct);
        h.cd[1] = cd;
        h.cd_max[1] = cd;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot != 2) return false;
    const dyn = c.dyn(h);
    if (!dyn.recast.active()) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    snapBackE(g, e, h, dyn.recast.full_cd);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const dyn = c.dyn(h);
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    const dir = c.dirTo(pos, ctx.cursor);

    switch (ctx.slot) {
        0 => {
            if (dyn.stacks.count >= 2) {
                _ = dyn.stacks.consume(2);
                dyn.u[3] = dyn.stacks.count;
                dyn.f[4] = 0.78;
                _ = c.effect.dashUnit(g, e, .{
                    .cursor = ctx.cursor,
                    .range = q3_dash_range,
                    .speed = q3_dash_speed,
                    .wall_mode = .cross_if_landable,
                });
                const start = pos.sub(dir.mul(20.0));
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = start,
                    .dir = dir,
                    .speed = q3_speed,
                    .range = q3_range + 20.0,
                    .width = q3_width,
                    .dmg = ctx.dmg,
                    .dtype = .physical,
                    .pierce = true,
                    .ability = ctx.spell.def,
                    .vfx_slot = 0,
                    .color = style.vfx_pal.ice,
                });
                g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = q3_dash_range, .a = ctx.spell.def, .src = e, .variant = 1 } });
            } else {
                const hits = c.rectHit(g, e, pos, dir.angle(), q_range, q_half_width, ctx.spell.def, ctx.dmg, .none, 0, 0);
                if (hits > 0) _ = dyn.stacks.add(2, q_stack_dur);
                dyn.u[3] = dyn.stacks.count;
                g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = q_range, .a = ctx.spell.def, .src = e, .variant = 0 } });
            }
        },
        1 => {
            dyn.f[5] = g.time;
            const targets = c.effect.queryCone(g, e, u.team, pos, dir.angle(), w_range, w_half_angle, .{});
            const rank_f: f32 = @floatFromInt(ctx.spell.rank -| 1);
            const pct = 0.08 + 0.01 * rank_f;
            const flat = 10.0 * @as(f32, @floatFromInt(ctx.spell.rank));
            var hero_hits: u8 = 0;

            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                const tu = g.w.get(dst, .unit).?;
                const dhp = g.w.get(dst, .health).?;
                const total = flat + dhp.max * pct;
                g.hit(.{ .src = e, .dst = dst, .amount = total * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = .arc_slash, .variant = 1 });
                g.hit(.{ .src = e, .dst = dst, .amount = total * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash, .variant = 99 });
                if (tu.kind == .hero) hero_hits += 1;
            }
            if (targets.len > 0) {
                var shield = c.effect.levelLerp(h.level, 40.0, 95.0) + 0.65 * bonusAd(h, ctx.stats);
                if (hero_hits > 0) {
                    shield *= 2.0 + 0.25 * @as(f32, @floatFromInt(hero_hits - 1));
                }
                c.effect.shieldUnit(g, e, shield, w_shield_dur);
                dyn.f[6] = w_shield_dur;
            }
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = w_range, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            dyn.pt[0] = pos;
            dyn.u[2] = ctx.spell.rank;
            dyn.f[7] = e_dur;
            for (0..4) |i| {
                dyn.ent[i] = .none;
                dyn.f[i] = 0;
            }
            dyn.recast.arm(h.cd[2], e_dur, 2);
            h.cd[2] = 0;
            g.fields.clearSlot(g, e, 2);
            if (g.fields.spawnGroundZone(e, u.team, pos, 65.0, e_dur, 0, 0, .true_damage)) |fidx| {
                g.fields.list[fidx].slot = 2;
                g.fields.list[fidx].dir = dir.angle();
            }
            if (g.fields.spawnTether(e, e, u.team, pos, 0, e_dur, 0, .true_damage)) |tidx| {
                g.fields.list[tidx].slot = 2;
                g.fields.list[tidx].resolve_pull = false;
            }
            _ = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = e_dash_range,
                .speed = e_dash_speed,
                .wall_mode = .cross_if_landable,
            });
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = e_dash_range, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        3 => {
            dyn.f[5] = g.time;
            const targets = c.effect.queryRect(g, e, u.team, pos, dir.angle(), r_range, r_half_width, .{});
            var max_hero_d: f32 = -1.0;
            for (targets.slice()) |dst| {
                if (g.w.get(dst, .unit).?.kind == .hero) {
                    const along = c.posOf(g, dst).sub(pos).dot(dir);
                    max_hero_d = @max(max_hero_d, along);
                }
            }
            const blink_d = if (max_hero_d >= 0) @min(r_range, max_hero_d + 150.0) else r_range;
            const blink_to = c.kits.clampPos(g, e, g.nav.snap(pos.add(dir.mul(blink_d))));
            const pull_pt = pos.add(dir.mul(@max(0.0, blink_d - 120.0)));
            const total = 200.0 * @as(f32, @floatFromInt(ctx.spell.rank)) + 0.80 * bonusAd(h, ctx.stats);

            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = total * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_control, .variant = 0 });
                g.hit(.{ .src = e, .dst = dst, .amount = total * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control, .variant = 99 });
                _ = c.effect.applyCc(g, e, dst, .knockup, r_knockup_dur, 0);
                const pull_dist = c.posOf(g, dst).dist(pull_pt);
                if (pull_dist > 60.0) c.effect.displaceUnit(g, dst, pull_pt, -@min(650.0, pull_dist));
            }

            const m_pos = g.w.get(e, .pos).?;
            m_pos.p = blink_to;
            m_pos.prev = blink_to;
            m_pos.face = dir.angle();
            g.w.get(e, .mover).?.* = .{};
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = blink_d, .a = ctx.spell.def, .src = e, .variant = 1 } });
            g.emit(.{ .area = .{ .p = pull_pt, .dir = dir.angle(), .radius = 260.0, .a = ctx.spell.def, .src = e, .variant = 2 } });
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    const dyn = c.dyn(h);
    if (flags.ability and !flags.proc and !tu.kind.structure() and dyn.f[4] > 0 and g.time != dyn.f[5]) {
        _ = c.effect.applyCc(g, src, dst, .knockup, q3_knockup_dur, 0);
    }
    if (dyn.recast.active() and !tu.kind.structure() and dealt > 0) {
        storeEMark(g, src, h, dst, dealt);
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const dyn = c.dyn(h);

    // Scale Q windup down with bonus attack speed
    if (dyn.u[0] == 1) {
        dyn.u[0] = 0;
        if (h.cast.slot == 0) {
            const st = g.w.get(e, .stats).?.*;
            const target_w = @max(0.133, 0.35 - st.as_pct * 0.18);
            const saved = @max(0.0, 0.35 - target_w);
            h.cast.t = @max(0.0, h.cast.t - saved);
            h.cast_lock = @max(0.0, h.cast_lock - saved);
        }
    }

    // Emit ground telegraphs during Q, W, and R windup once per cast
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (dyn.u[4] == 0) {
            dyn.u[4] = 1;
            const my_p = c.posOf(g, e);
            const c_dir = c.dirTo(my_p, h.cast.at);
            const dur = h.cast.t + c.dt;
            const my_team = c.teamOf(g, e);
            switch (h.cast.slot) {
                0 => {
                    const len = if (h.cast.cast_variant == 1) q3_range else q_range;
                    const hw = if (h.cast.cast_variant == 1) q3_width else q_half_width;
                    g.fx(my_p, .{
                        .kind = .telegraph_rect,
                        .dur = dur,
                        .radius = len,
                        .width = hw,
                        .dir = c_dir.angle(),
                        .to = my_p.add(c_dir.mul(len)),
                        .team = my_team,
                        .color = style.vfx_pal.ice,
                    });
                },
                1 => g.fx(my_p, .{
                    .kind = .telegraph_cone,
                    .dur = dur,
                    .radius = w_range,
                    .width = w_half_angle,
                    .dir = c_dir.angle(),
                    .team = my_team,
                    .color = style.vfx_pal.blood,
                }),
                3 => g.fx(my_p, .{
                    .kind = .telegraph_rect,
                    .dur = dur,
                    .radius = r_range,
                    .width = r_half_width,
                    .dir = c_dir.angle(),
                    .to = my_p.add(c_dir.mul(r_range)),
                    .team = my_team,
                    .color = style.vfx_pal.rose,
                }),
                else => {},
            }
        }
        dyn.u[5] = if (h.cast.slot == 3) 1 else 0;
    } else {
        dyn.u[4] = 0;
        dyn.u[5] = 0;
    }

    dyn.stacks.tick(c.dt);
    dyn.u[3] = dyn.stacks.count;
    dyn.f[4] = @max(0.0, dyn.f[4] - c.dt);
    if (dyn.f[6] > 0) {
        dyn.f[6] = @max(0.0, dyn.f[6] - c.dt);
        if (g.w.get(e, .buffs)) |bf| {
            if (!bf.has(.shield)) dyn.f[6] = 0;
        }
    }

    if (dyn.recast.tick(c.dt)) |full_cd| {
        // Restore active state briefly so snapBackE runs cleanly on expiry
        dyn.recast.stage = 1;
        dyn.recast.timer = c.dt;
        snapBackE(g, e, h, full_cd);
    } else if (dyn.recast.active()) {
        dyn.f[7] = dyn.recast.timer;
        for (0..4) |i| {
            if (!dyn.ent[i].isNone() and dyn.f[i] > 0) {
                setEMarkBuff(g, e, dyn.ent[i], dyn.f[i], dyn.recast.timer);
            }
        }
    } else {
        dyn.f[7] = 0;
    }
}

test "yone kit" {
    const g = try c.testDuel(.yone);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);

    const spot: Vec2 = .{ .x = 7000, .y = 7000 };
    g.teleport(p, spot);
    g.teleport(foe, spot.add(.{ .x = 150, .y = 0 }));
    g.tick();

    const h = g.w.get(p, .hero).?;

    // 1. Passive Way of the Hunter: double crit & excess -> AD + 2nd attack alternating
    g.giveGold(p, 5000, null);
    g.command(p, .{ .buy = .infinity_edge }); // 25% crit -> doubled to 50%
    g.tick();
    try std.testing.expect(g.w.get(p, .stats).?.crit >= 0.49);

    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.5);
    g.w.get(foe, .health).?.hp = g.w.get(foe, .health).?.max;

    // 2. Q Mortal Steel: 2 hits build Gathering Storm -> Q3 dashes & tornado knocks up!
    g.teleport(p, spot);
    g.teleport(foe, spot.add(.{ .x = 220, .y = 0 }));
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    g.tick();
    var saw_q_telegraph = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).stacks.count);

    h.cd[0] = 0;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(h).stacks.count);
    try std.testing.expectEqual(@as(u8, 1), castVariant(h, 0));

    h.cd[0] = 0;
    g.teleport(foe, spot.add(.{ .x = 550, .y = 0 }));
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.7);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).stacks.count);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));

    // 3. W Spirit Cleave: telegraph_cone during windup, damages foe, and grants doubled hero shield
    g.teleport(p, spot);
    g.teleport(foe, spot.add(.{ .x = 250, .y = 0 }));
    g.tick();
    const hp_before_w = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    g.tick();
    var saw_w_telegraph = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_cone) {
        saw_w_telegraph = true;
    };
    try std.testing.expect(saw_w_telegraph);
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_w);
    try std.testing.expect(g.w.get(p, .health).?.shield > 100.0);
    try std.testing.expect(c.dynConst(h).f[6] > 0.0);

    // 4. E Soul Unbound: spawns anchor + tether, marks foe, recast snaps back & pops true dmg
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);
    try std.testing.expect(c.dynConst(h).recast.active());
    var saw_e_zone = false;
    var saw_e_tether = false;
    for (g.fields.list) |fld| {
        if (fld.owner.eql(p) and fld.slot == 2 and fld.left > 0) {
            if (fld.kind == .ground_zone) saw_e_zone = true;
            if (fld.kind == .tether) saw_e_tether = true;
        }
    }
    try std.testing.expect(saw_e_zone and saw_e_tether);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stats));
    const hp_before_e2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = spot } });
    c.runSim(g, 0.15);
    try std.testing.expect(!c.dynConst(h).recast.active());
    try std.testing.expect(c.posOf(g, p).dist(spot) < 80.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e2);
    for (g.fields.list) |fld| {
        try std.testing.expect(!(fld.owner.eql(p) and fld.slot == 2 and fld.left > 0));
    }
    for (g.w.get(foe, .buffs).?.list) |bx| {
        try std.testing.expect(!(bx.kind == .stats and bx.src.eql(p)));
    }

    // 5. R Fate Sealed: telegraph_rect during windup -> blinks along line pulling & knocking up enemy
    g.w.get(foe, .health).?.hp = g.w.get(foe, .health).?.max;
    g.teleport(p, spot);
    g.teleport(foe, spot.add(.{ .x = 400, .y = 0 }));
    g.tick();
    const hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = spot.add(.{ .x = 800, .y = 0 }) } });
    g.tick();
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == r_range) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);
    c.runSim(g, 0.95);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(c.posOf(g, p).x > spot.x + 450.0);
}

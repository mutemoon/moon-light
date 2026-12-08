//! 奥莉安娜 — 发条魔灵（阵地法师）：发条上弦连击增伤、Q指令移动魔球、W脉冲加减速、E护盾加抗性、R延迟聚拢眩晕。
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const ball_leash_range: f32 = 1250.0;
const q_speed: f32 = 1400.0;
const q_path_half_width: f32 = 115.0;
const q_arrival_radius: f32 = 175.0;
const w_radius: f32 = 225.0;
const w_field_dur: f32 = 3.0;
const w_buff_dur: f32 = 2.0;
const e_speed: f32 = 1850.0;
const e_path_half_width: f32 = 85.0;
const e_shield_dur: f32 = 2.5;
const r_delay: f32 = 0.50;
const r_radius: f32 = 415.0;
const r_pull_dist: f32 = 325.0;
const r_stun_dur: f32 = 0.75;
const p_stack_dur: f32 = 4.0;

const BallMode = enum(u8) {
    uninit = 0,
    self = 1,
    ground = 2,
    travel = 3,
    ally = 4,
};

const FlightPurpose = enum(u8) {
    none = 0,
    attack_q = 1,
    protect_e = 2,
};

pub const def: data.HeroDef = .{
    .name = "奥莉安娜",
    .title = "发条魔灵",
    .role = "法师",
    .lore = "以精密齿轮与月铜发条铸成的机械舞者，令悬浮魔球随指令起落，在战场间编织护佑与毁灭的脉冲。",
    .passive = .{
        "发条上弦",
        "普攻附加额外魔法伤害；连续攻击同一目标时伤害提升（至多叠加2层）。",
    },
    .base = .{
        .hp = 585,
        .mp = 418,
        .hp_regen = 2.5,
        .mp_regen = 8.0,
        .ad = 40,
        .armor = 20,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 325,
        .range = 525,
    },
    .per = .{
        .hp = 96,
        .mp = 25,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 2.6,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.025,
    },
    .projectile_speed = 1450,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{
            .name = "命令：攻击",
            .desc = "指令魔球飞向目标位置，对路径及落点范围内敌人造成魔法伤害（连续命中逐次递减至70%）。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 7,
            .cd_per = 1,
            .mana = 35,
            .dmg = 60,
            .dmg_per = 30,
            .ap = 0.55,
            .dtype = .magic,
            .range = 825,
            .radius = 175,
            .speed = 1400,
            .windup = 0.0,
            .recover = 0.05,
        },
        .{
            .name = "命令：失谐",
            .desc = "魔球释放电能脉冲，造成范围魔法伤害并留下3秒力场，加速友军20–40%并减速敌人30–50%。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 7,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 0.80,
            .dtype = .magic,
            .range = 1250,
            .radius = 225,
            .windup = 0.0,
            .recover = 0.05,
        },
        .{
            .name = "命令：保护",
            .desc = "指令魔球飞向自身或友军，对沿途敌人造成魔法伤害并为目标提供护盾与6–30双抗加成。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 9,
            .mana = 60,
            .dmg = 60,
            .dmg_per = 30,
            .ap = 0.30,
            .dtype = .magic,
            .range = 1120,
            .radius = 85,
            .speed = 1850,
            .shield = 55,
            .shield_per = 35,
            .windup = 0.0,
            .recover = 0.05,
        },
        .{
            .name = "命令：冲击波",
            .desc = "短暂蓄势后在魔球周围引爆冲击波，造成高额魔法伤害并将敌人拉向魔球中心且眩晕0.75秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 110,
            .cd_per = 15,
            .mana = 100,
            .dmg = 250,
            .dmg_per = 150,
            .ap = 0.95,
            .dtype = .magic,
            .range = 1250,
            .radius = 415,
            .cc = .stun,
            .cc_dur = 0.75,
            .push = -325,
            .windup = 0.0,
            .recover = 0.05,
        },
    },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    if (sp.origin_slot == 1) return 60.0 + 5.0 * @as(f32, @floatFromInt(sp.rank -| 1));
    return sp.def.mana;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    const e_rank = h.rank[2];
    if (e_rank > 0 and d.u[0] == @intFromEnum(BallMode.self)) {
        const bonus = 6.0 * @as(f32, @floatFromInt(e_rank));
        s.armor += bonus;
        s.mr += bonus;
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const st = g.w.get(e, .stats) orelse return .{};
    const d = c.dynConst(h);
    const stacks: u8 = if (d.f[7] > 0 and d.ent[1].eql(target)) @min(2, d.u[3] + 1) else 0;
    return .{ .magic_bonus = clockworkBonusDmg(h.level, st.ap, stacks) };
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    if (!flags.basic or flags.proc or tu.kind.structure()) return;
    const st = g.w.get(src, .stats) orelse return;
    const d = c.dyn(h);
    if (d.f[7] > 0 and d.ent[1].eql(dst)) {
        d.u[3] = @min(2, d.u[3] + 1);
    } else {
        d.ent[1] = dst;
        d.u[3] = 0;
    }
    d.f[7] = p_stack_dur;

    const bonus = clockworkBonusDmg(h.level, st.ap, d.u[3]);
    g.hit(.{
        .src = src,
        .dst = dst,
        .amount = bonus,
        .dtype = .magic,
        .flags = .{ .proc = true },
    });
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;

    if (d.f[7] > 0) {
        d.f[7] -= c.dt;
        if (d.f[7] <= 0) {
            d.f[7] = 0;
            d.u[3] = 0;
            d.ent[1] = .none;
        }
    }

    if (d.u[0] == @intFromEnum(BallMode.uninit)) {
        d.u[0] = @intFromEnum(BallMode.self);
        d.pt[0] = my_pos;
    }

    // Step Ball mode & flights.
    switch (@as(BallMode, @enumFromInt(d.u[0]))) {
        .uninit, .self => d.pt[0] = my_pos,
        .ground => {
            if (d.pt[0].dist(my_pos) > ball_leash_range) {
                killFlightProj(g, d);
                clearBallFields(g, e);
                d.u[0] = @intFromEnum(BallMode.self);
                d.pt[0] = my_pos;
            }
        },
        .ally => {
            const ally = d.ent[0];
            if (g.aliveUnit(ally) == null or c.posOf(g, ally).dist(my_pos) > ball_leash_range) {
                killFlightProj(g, d);
                clearBallFields(g, e);
                d.u[0] = @intFromEnum(BallMode.self);
                d.ent[0] = .none;
                d.pt[0] = my_pos;
            } else {
                d.pt[0] = c.posOf(g, ally);
                const e_rank = h.rank[2];
                if (e_rank > 0) applyAllyResistAura(g, e, ally, 6.0 * @as(f32, @floatFromInt(e_rank)));
            }
        },
        .travel => stepBallFlight(g, e, h, u.team, my_pos),
    }

    // Lingering W Dissonance field.
    if (d.f[8] > 0) {
        d.f[8] -= c.dt;
        applyDissonanceField(g, e, u.team, d.pt[3], d.u[4]);
        if (d.f[8] <= 0) d.f[8] = 0;
    }

    // Delayed R Shockwave detonation around Ball.
    if (d.f[5] > 0) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            d.f[5] = 0;
            detonateShockwave(g, e, u.team, ballPos(g, e, h), d.f[6]);
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const u = g.w.get(e, .unit) orelse return;
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);

    if (d.u[0] == @intFromEnum(BallMode.uninit)) {
        d.u[0] = @intFromEnum(BallMode.self);
        d.pt[0] = my_pos;
    }

    switch (ctx.spell.origin_slot) {
        0 => {
            killFlightProj(g, d);
            clearBallFields(g, e);
            const start = ballPos(g, e, h);
            const delta = ctx.cursor.sub(my_pos);
            const cl_len = @min(delta.len(), a.range);
            const dest = c.kits.clampPos(g, e, my_pos.add(delta.norm().mul(cl_len)));
            d.pt[2] = start;
            d.pt[1] = dest;
            d.pt[0] = start;
            d.ent[0] = .none;
            d.f[0] = q_speed;
            d.f[1] = ctx.dmg;
            d.f[9] = -1000.0;
            d.u[1] = @intFromEnum(FlightPurpose.attack_q);
            d.u[2] = 0;

            const dist = start.dist(dest);
            if (dist < 5.0) {
                d.u[0] = @intFromEnum(BallMode.ground);
                d.pt[0] = dest;
                syncBallField(g, e, .ground, dest, .none, u.team);
                hitQCircle(g, e, h, u.team, dest, ctx.dmg);
                g.emit(.{ .area = .{ .p = dest, .dir = 0, .radius = q_arrival_radius, .a = a, .src = e } });
            } else {
                d.u[0] = @intFromEnum(BallMode.travel);
                d.ent[2] = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = start,
                    .dir = dest.sub(start).norm(),
                    .speed = q_speed,
                    .range = dist,
                    .width = q_path_half_width,
                    .dmg = 0,
                    .ability = a,
                    .color = a.color,
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                });
            }
        },
        1 => {
            const bp = ballPos(g, e, h);
            const rank = ctx.spell.rank;
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, u.team, bp, w_radius, w_field_dur, 0, 0, .magic)) |fi| {
                g.fields.list[fi].slot = 1;
            }
            g.emit(.{ .area = .{ .p = bp, .dir = 0, .radius = w_radius, .a = a, .src = e } });
            _ = c.circleHit(g, e, bp, w_radius, a, ctx.dmg, .none, 0, 0, .{});
            d.pt[3] = bp;
            d.f[8] = w_field_dur;
            d.u[4] = rank;
            applyDissonanceField(g, e, u.team, bp, rank);
        },
        2 => {
            killFlightProj(g, d);
            clearBallFields(g, e);
            const target = findProtectTarget(g, e, u.team, ctx.cursor, a.range);
            const shield_amt = a.shield + a.shield_per * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.45 * ctx.stats.ap;
            const start = ballPos(g, e, h);

            if (target.eql(e) and (d.u[0] == @intFromEnum(BallMode.self) or start.dist(my_pos) < 5.0)) {
                d.u[0] = @intFromEnum(BallMode.self);
                d.ent[0] = .none;
                d.pt[0] = my_pos;
                grantProtectShield(g, e, e, shield_amt, e_shield_dur);
                g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = 90, .a = a, .src = e } });
            } else {
                const tpos = c.posOf(g, target);
                d.u[0] = @intFromEnum(BallMode.travel);
                d.u[1] = @intFromEnum(FlightPurpose.protect_e);
                d.ent[0] = target;
                d.pt[2] = start;
                d.pt[1] = tpos;
                d.pt[0] = start;
                d.f[0] = e_speed;
                d.f[1] = ctx.dmg;
                d.f[2] = shield_amt;
                d.f[9] = -1000.0;
                d.u[2] = 0;
                d.ent[2] = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = u.team,
                    .start = start,
                    .target = target,
                    .speed = e_speed,
                    .dmg = 0,
                    .ability = a,
                    .color = a.color,
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                });
            }
        },
        3 => {
            const bp = ballPos(g, e, h);
            d.f[5] = r_delay;
            d.f[6] = ctx.dmg;
            g.fx(bp, .{ .kind = .telegraph_ring, .dur = r_delay, .radius = r_radius, .team = u.team, .color = style.moon });
            g.emit(.{ .area = .{ .p = bp, .dir = 0, .radius = r_radius, .a = a, .src = e, .variant = 1 } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, _: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, _: *const comp.Health) bool {
    const bp = ballPos(g, e, h);
    const pred = tp.add(vel.mul(0.2));
    switch (slot) {
        0 => if (dist <= a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = pred } });
            return true;
        },
        1 => if (bp.dist(tp) <= w_radius * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = bp } });
            return true;
        },
        2 => {
            const my_hp = g.w.get(e, .health) orelse return false;
            if (my_hp.hp < my_hp.max * 0.78 and dist < 600) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                return true;
            }
        },
        3 => if (bp.dist(tp) <= r_radius * 0.85) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = bp } });
            return true;
        },
        else => {},
    }
    return false;
}

fn clockworkBonusDmg(level: u8, ap: f32, stacks: u8) f32 {
    const base = c.effect.levelLerp(level, 10.0, 54.0);
    const per_stack = c.effect.levelLerp(level, 9.0, 11.5);
    const s_f: f32 = @floatFromInt(@min(stacks, 2));
    return base + s_f * per_stack + (0.15 + 0.03 * s_f) * ap;
}

fn killFlightProj(g: *Game, d: *c.kits.DynState) void {
    if (!d.ent[2].isNone() and g.w.get(d.ent[2], .proj) != null) {
        g.w.kill(d.ent[2]);
    }
    d.ent[2] = .none;
}

fn clearBallFields(g: *Game, e: Entity) void {
    g.fields.clearSlot(g, e, 0);
    g.fields.clearSlot(g, e, 2);
}

fn syncBallField(g: *Game, e: Entity, mode: BallMode, pos: Vec2, ally: Entity, team: u8) void {
    clearBallFields(g, e);
    switch (mode) {
        .ground => {
            if (g.fields.spawnGroundZone(e, team, pos, q_arrival_radius, 9999.0, 0, 0, .magic)) |fi| {
                g.fields.list[fi].slot = 0;
            }
        },
        .ally => {
            if (!ally.isNone() and g.aliveUnit(ally) != null) {
                if (g.fields.spawnGroundZone(e, team, c.posOf(g, ally), 90.0, 9999.0, 0, 0, .magic)) |fi| {
                    g.fields.list[fi].slot = 2;
                    g.fields.list[fi].target = ally;
                    g.fields.list[fi].follow_target = true;
                }
            }
        },
        else => {},
    }
}

fn grantProtectShield(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .src = src });
    if (g.w.get(dst, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn ballPos(g: *const Game, e: Entity, h: *const comp.Hero) Vec2 {
    const d = c.dynConst(h);
    return switch (@as(BallMode, @enumFromInt(d.u[0]))) {
        .uninit, .self => c.posOf(g, e),
        .ally => if (g.w.get(d.ent[0], .unit)) |u| (if (u.alive) c.posOf(g, d.ent[0]) else c.posOf(g, e)) else c.posOf(g, e),
        .ground, .travel => d.pt[0],
    };
}

fn stepBallFlight(g: *Game, e: Entity, h: *comp.Hero, team: u8, my_pos: Vec2) void {
    const d = c.dyn(h);
    const purpose: FlightPurpose = @enumFromInt(d.u[1]);
    if (purpose == .protect_e) {
        if (g.aliveUnit(d.ent[0]) == null) {
            d.u[0] = @intFromEnum(BallMode.self);
            d.u[1] = @intFromEnum(FlightPurpose.none);
            d.ent[0] = .none;
            d.pt[0] = my_pos;
            return;
        }
        d.pt[1] = c.posOf(g, d.ent[0]);
    }

    const start = d.pt[2];
    const dest = d.pt[1];
    const total_len = start.dist(dest);
    const dir = c.dirTo(start, dest);
    const perp_dir = Vec2.init(-dir.y, dir.x);
    const hit_hw: f32 = if (purpose == .attack_q) q_path_half_width else e_path_half_width;

    const d_prev = d.f[9];
    const cur_along = @max(0.0, d.pt[0].sub(start).dot(dir));
    const d_next = @min(total_len, cur_along + d.f[0] * c.dt);
    d.pt[0] = start.add(dir.mul(d_next));
    d.f[9] = d_next;

    // Sweep enemies crossed along [d_prev, d_next] once per flight.
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const rel = r.get(.pos).p.sub(start);
        const along = rel.dot(dir);
        const perp = @abs(rel.dot(perp_dir));
        if (perp <= hit_hw + tu.radius and along >= -tu.radius and along > d_prev and along <= d_next) {
            dealBallFlightHit(g, e, h, r.e, purpose, d.f[1]);
        }
    }

    const arrived = d_next >= total_len or d.pt[0].dist(dest) <= 10.0;
    if (!arrived) return;

    killFlightProj(g, d);
    d.pt[0] = dest;
    d.u[1] = @intFromEnum(FlightPurpose.none);

    switch (purpose) {
        .attack_q => {
            // Arrival splash hits enemies inside arrival circle that missed the swept path.
            var aq = g.w.query(&.{ .unit, .pos, .health });
            while (aq.next()) |r| {
                const tu = r.get(.unit);
                if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
                const up = r.get(.pos).p;
                if (up.dist(dest) > q_arrival_radius + tu.radius) continue;
                const rel = up.sub(start);
                const along = rel.dot(dir);
                const perp = @abs(rel.dot(perp_dir));
                const hit_on_line = perp <= hit_hw + tu.radius and along >= -tu.radius and along <= d_next;
                if (!hit_on_line) {
                    dealBallFlightHit(g, e, h, r.e, .attack_q, d.f[1]);
                }
            }
            d.u[0] = @intFromEnum(BallMode.ground);
            syncBallField(g, e, .ground, dest, .none, team);
            g.emit(.{ .area = .{ .p = dest, .dir = 0, .radius = q_arrival_radius, .a = &def.abilities[0], .src = e } });
        },
        .protect_e => {
            const ally = d.ent[0];
            grantProtectShield(g, e, ally, d.f[2], e_shield_dur);
            if (ally.eql(e)) {
                d.u[0] = @intFromEnum(BallMode.self);
                d.ent[0] = .none;
            } else {
                d.u[0] = @intFromEnum(BallMode.ally);
                syncBallField(g, e, .ally, dest, ally, team);
            }
            g.emit(.{ .area = .{ .p = dest, .dir = 0, .radius = 90, .a = &def.abilities[2], .src = e } });
        },
        .none => {
            d.u[0] = @intFromEnum(BallMode.ground);
            syncBallField(g, e, .ground, dest, .none, team);
        },
    }
}

fn dealBallFlightHit(g: *Game, src: Entity, h: *comp.Hero, dst: Entity, purpose: FlightPurpose, base_dmg: f32) void {
    const d = c.dyn(h);
    const amt = if (purpose == .attack_q) blk: {
        const mult = @max(0.70, 1.0 - 0.10 * @as(f32, @floatFromInt(d.u[2])));
        d.u[2] +|= 1;
        break :blk base_dmg * mult;
    } else base_dmg;
    const sty: data.Style = if (purpose == .attack_q) .bolt_magic else .buff_shield;
    g.hit(.{ .src = src, .dst = dst, .amount = amt, .dtype = .magic, .flags = .{ .ability = true }, .style = sty });
}

fn hitQCircle(g: *Game, src: Entity, h: *comp.Hero, team: u8, center: Vec2, base_dmg: f32) void {
    const targets = c.effect.queryCircle(g, src, team, center, q_arrival_radius, .{});
    for (targets.slice()) |dst| {
        dealBallFlightHit(g, src, h, dst, .attack_q, base_dmg);
    }
}

fn applyDissonanceField(g: *Game, src: Entity, team: u8, center: Vec2, rank: u8) void {
    const r_f: f32 = @floatFromInt(rank -| 1);
    const ally_ms = 0.20 + 0.05 * r_f;
    const enemy_slow = 0.30 + 0.05 * r_f;

    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure() or c.kits.realmIsolated(g, src, r.e)) continue;
        if (r.get(.pos).p.dist(center) > w_radius + u.radius) continue;
        if (u.team == team) {
            r.get(.buffs).add(.{ .kind = .ms, .value = ally_ms, .time = w_buff_dur, .dur = w_buff_dur, .src = src });
        } else if (g.targetable(r.e, team)) {
            _ = c.effect.applyCc(g, src, r.e, .slow, w_buff_dur, enemy_slow);
        }
    }
}

fn applyAllyResistAura(g: *Game, src: Entity, ally: Entity, bonus: f32) void {
    const b = g.w.get(ally, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src)) {
            x.stats = .{ .armor = bonus, .mr = bonus };
            x.time = 0.2;
            return;
        }
    }
    b.add(.{ .kind = .stats, .stats = .{ .armor = bonus, .mr = bonus }, .time = 0.2, .src = src });
}

fn findProtectTarget(g: *Game, src: Entity, team: u8, cursor: Vec2, range: f32) Entity {
    const my_pos = c.posOf(g, src);
    var best: Entity = src;
    var best_d: f32 = my_pos.dist(cursor);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind != .hero) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const ap = r.get(.pos).p;
        if (ap.dist(my_pos) > range) continue;
        const d = ap.dist(cursor);
        if (d < best_d) {
            best_d = d;
            best = r.e;
        }
    }
    return best;
}

fn detonateShockwave(g: *Game, src: Entity, team: u8, center: Vec2, dmg: f32) void {
    const ult_a = &def.abilities[3];
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_radius, .a = ult_a, .src = src, .push = -r_pull_dist } });
    const targets = c.effect.queryCircle(g, src, team, center, r_radius, .{});
    for (targets.slice()) |dst| {
        g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ult_a.style });
        c.effect.displaceUnit(g, dst, center, -r_pull_dist);
        _ = c.effect.applyCc(g, src, dst, .stun, r_stun_dur, 0);
    }
}

test "orianna P Q W E R exercise" {
    const g = try c.testDuel(.orianna);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;
    const foe_pos: Vec2 = .{ .x = 6650, .y = 7000 };
    g.teleport(foe, foe_pos);
    g.tick();

    // P: Clockwork Windup basic attack + stacking bonus magic damage
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.5);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    g.command(p, .stop);
    c.runSim(g, 0.2);

    // Q: Command Attack moves Ball to foe, deals damage, and leaves slot-0 ground Ball field
    const hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    c.runSim(g, 0.5);
    try c.std.testing.expect(c.dynConst(h).pt[0].dist(foe_pos) < 50.0);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp1);
    var saw_q_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 0) saw_q_field = true;
    }
    try c.std.testing.expect(saw_q_field);

    // W: Command Dissonance damages & slows foe around Ball + hastes Orianna (sourced) + spawns slot-1 field
    const hp2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = foe_pos } });
    c.runSim(g, 0.35);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp2);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 1) saw_w_field = true;
    }
    try c.std.testing.expect(saw_w_field);
    var saw_w_haste_src = false;
    for (g.w.get(p, .buffs).?.list) |bx| {
        if (bx.kind == .ms and bx.src.eql(p)) saw_w_haste_src = true;
    }
    try c.std.testing.expect(saw_w_haste_src);

    // R: Command Shockwave emits telegraph_ring during 0.50s delay, then pulls & stuns foe
    const hp3 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
    c.runSim(g, 0.25);
    var saw_r_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
        saw_r_telegraph = true;
    };
    try c.std.testing.expect(saw_r_telegraph);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp >= hp3);
    try c.std.testing.expect(!g.w.get(foe, .buffs).?.has(.stun));
    c.runSim(g, 0.40);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp3);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // E: Command Protect returns Ball via homing proj to Orianna and grants sourced shield + clears slot-0 field
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.5);
    try c.std.testing.expect(g.w.get(p, .health).?.shield > 0);
    var saw_e_shield_src = false;
    for (g.w.get(p, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(p)) saw_e_shield_src = true;
    }
    try c.std.testing.expect(saw_e_shield_src);
    var has_q_field_after_e = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 0) has_q_field_after_e = true;
    }
    try c.std.testing.expect(!has_q_field_after_e);
}

//! 芮尔 (Rell) — 镕铁少女：破甲偷抗、破盾眩晕、骑乘坠击双形态、全速冲锋与磁场风暴。
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const u_w_airborne: usize = 0;
const u_w_rank: usize = 1;
const u_r_pulses: usize = 2;
const u_r_pulse_cd: usize = 3;
const u_r_rank: usize = 4;
const u_emp_flags: usize = 5; // bit 0: w2_emp, bit 1: e_emp
const u_cast_tele: usize = 6; // slot + 1 while windup telegraph emitted

const f_w2_emp: usize = 0;
const f_e_emp: usize = 1;
const f_e_ms: usize = 2;
const f_r_active: usize = 3;

const tag_w2_emp: f32 = 401.0;
const tag_e_emp: f32 = 402.0;
const tag_e_ms: f32 = 403.0;
const tag_mold_steal: f32 = 200.0;

const q_ability: data.Ability = .{
    .name = "碎裂之击",
    .desc = "向前突刺长枪，摧毁目标所有护盾，造成魔法伤害并眩晕0.65秒。",
    .kind = .special,
    .style = .sunder,
    .cd = 11,
    .cd_per = 0.5,
    .mana = 50,
    .dmg = 60,
    .dmg_per = 40,
    .ap = 0.60,
    .dtype = .magic,
    .range = 520,
    .radius = 75,
    .cc = .stun,
    .cc_dur = 0.65,
    .windup = 0.40,
    .recover = 0.15,
};

const w_crash_ability: data.Ability = .{
    .name = "铁腕：坠击",
    .desc = "获得护盾并跃向目标点，落地击飞0.4秒、眩晕0.8秒并进入步行重甲形态。",
    .kind = .special,
    .style = .dash_strike,
    .cd = 10,
    .mana = 40,
    .dmg = 60,
    .dmg_per = 30,
    .ap = 0.60,
    .dtype = .magic,
    .range = 400,
    .radius = 220,
    .shield = 20,
    .shield_per = 20,
    .cc = .knockup,
    .cc_dur = 0.4,
    .windup = 0.10,
    .recover = 0.10,
};

const w_mount_ability: data.Ability = .{
    .name = "铁腕：上马",
    .desc = "重回骑乘形态并获得衰减30%移速，下次普攻将敌人甩向自己并眩晕。",
    .kind = .special,
    .style = .buff_haste,
    .cd = 10,
    .mana = 0,
    .range = 100,
    .ms_pct = 0.30,
    .buff_dur = 3.5,
    .windup = 0.10,
    .recover = 0.10,
};

const e_ability: data.Ability = .{
    .name = "全速冲锋",
    .desc = "为自身与友军提供加速（面向敌人翻倍至30%），下次攻击触发最大生命值百分比爆炸。",
    .kind = .special,
    .style = .charge,
    .cd = 14,
    .cd_per = 1,
    .mana = 40,
    .ap = 0.03,
    .dtype = .magic,
    .range = 1200,
    .radius = 180,
    .ms_pct = 0.15,
    .buff_dur = 3.0,
    .windup = 0,
    .recover = 0,
};

const r_ability: data.Ability = .{
    .name = "磁场风暴",
    .desc = "将周围敌人拉向自己并在2秒内持续吸引与造成魔法伤害。",
    .kind = .special,
    .style = .ult_control,
    .cd = 120,
    .cd_per = 20,
    .mana = 100,
    .dmg = 18.75,
    .dmg_per = 12.5,
    .ap = 0.1375,
    .dtype = .magic,
    .radius = 450,
    .windup = 0.15,
    .recover = 0.10,
};

pub const def: data.HeroDef = .{
    .name = "芮尔",
    .title = "镕铁少女",
    .role = "坦克",
    .lore = "驾驭磁性铁甲的叛逆骑士，以破盾重击与磁暴将敌阵撕碎并牢牢锁住。",
    .passive = .{ "破旧模具", "普攻与技能每层偷取目标3%双抗（至多5层15%），持续5秒。" },
    .base = .{
        .hp = 610, .mp = 350, .hp_regen = 7.5, .mp_regen = 6.0,
        .ad = 55, .armor = 36, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 175,
    },
    .per = .{
        .hp = 104, .mp = 45, .hp_regen = 0.85, .mp_regen = 0.35,
        .ad = 3.0, .armor = 4.2, .mr = 2.05, .as_pct = 0.015,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_shield, .steelcaps, .sunfire_aegis, .thornmail, .jaksho, .unending_despair },
    .abilities = .{ q_ability, w_crash_ability, e_ability, r_ability },
    .alt_abilities = .{ q_ability, w_mount_ability, e_ability, r_ability },
    .alt_form = .{
        .range_delta = 75,
        .stats = .{ .as_pct = 0.20 },
    },
};

fn secToTicks(sec: f32) u16 {
    if (sec <= 0) return 0;
    return @intFromFloat(@ceil(sec / c.dt));
}

fn findMarkerBuff(b: *comp.Buffs, src: Entity, tag: f32) ?*comp.Buff {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    }
    return null;
}

fn setMarkerBuff(b: *comp.Buffs, src: Entity, tag: f32, dur: f32) void {
    if (findMarkerBuff(b, src, tag)) |x| {
        x.time = dur;
        return;
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = src });
}

fn removeMarkerBuff(b: *comp.Buffs, src: Entity, tag: f32) void {
    var removed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
            x.* = .{};
            removed = true;
        }
    }
    if (removed) b.settle();
}

fn countStealBuffs(b: *const comp.Buffs) u8 {
    var n: u8 = 0;
    for (b.list) |x| {
        if (x.kind == .stats and x.value == tag_mold_steal and x.time > 0) n += 1;
    }
    return n;
}

fn applyMoldStack(g: *Game, e: Entity, h: *const comp.Hero, dst: Entity) void {
    const du = g.aliveUnit(dst) orelse return;
    if (du.kind.structure()) return;
    const db = g.w.get(dst, .buffs) orelse return;
    const dst_st = g.w.get(dst, .stats) orelse return;
    const rb = g.w.get(e, .buffs) orelse return;

    var existing: ?*comp.Buff = null;
    for (&db.list) |*x| {
        if (x.kind == .stats and x.src.eql(e) and x.value >= 100.0 and x.value <= 105.0 and x.time > 0) {
            existing = x;
            break;
        }
    }
    const prev_stacks: u8 = if (existing) |x| @intFromFloat(x.value - 100.0) else 0;
    const new_stacks: u8 = @min(@as(u8, 5), prev_stacks + 1);
    const prev_arm_shred: f32 = if (existing) |x| -x.stats.armor else 0;
    const prev_mr_shred: f32 = if (existing) |x| -x.stats.mr else 0;

    const base_arm = @max(0.0, dst_st.armor + prev_arm_shred);
    const base_mr = @max(0.0, dst_st.mr + prev_mr_shred);
    const min_shred = c.effect.levelLerp(h.level, 1.5, 3.18);
    const per_arm = @max(min_shred, base_arm * 0.03);
    const per_mr = @max(min_shred, base_mr * 0.03);
    const sf: f32 = @floatFromInt(new_stacks);
    const shred_arm = @min(base_arm, per_arm * sf);
    const shred_mr = @min(base_mr, per_mr * sf);

    const debuff = comp.Buff{
        .kind = .stats,
        .value = 100.0 + sf,
        .time = 5.0,
        .src = e,
        .stats = .{ .armor = -shred_arm, .mr = -shred_mr },
    };
    if (existing) |x| {
        x.* = debuff;
    } else {
        db.add(debuff);
    }

    // Grant Rell the corresponding stolen Armor & MR
    for (&rb.list) |*x| {
        if (x.kind == .stats and x.src.eql(dst) and x.value == tag_mold_steal and x.time > 0) {
            x.time = 5.0;
            x.stats = .{ .armor = shred_arm, .mr = shred_mr };
            return;
        }
    }
    if (du.kind == .hero or countStealBuffs(rb) < 4) {
        rb.add(.{
            .kind = .stats,
            .value = tag_mold_steal,
            .time = 5.0,
            .src = dst,
            .stats = .{ .armor = shred_arm, .mr = shred_mr },
        });
    }
}

fn toggleFormSync(g: *Game, e: Entity, h: *comp.Hero) void {
    const q_cd = h.cd[0];
    const q_max = h.cd_max[0];
    const w_cd = h.cd[1];
    const w_max = h.cd_max[1];
    const e_cd = h.cd[2];
    const e_max = h.cd_max[2];
    const r_cd = h.cd[3];
    const r_max = h.cd_max[3];
    c.spellbook.toggleForm(g, e);
    h.cd[0] = q_cd;
    h.cd_max[0] = q_max;
    h.cd[1] = w_cd;
    h.cd_max[1] = w_max;
    h.cd[2] = e_cd;
    h.cd_max[2] = e_max;
    h.cd[3] = r_cd;
    h.cd_max[3] = r_max;
}

fn crashDownLand(g: *Game, e: Entity, h: *comp.Hero, w_rank: u8) void {
    const pos = g.w.get(e, .pos) orelse return;
    const p = pos.p;
    const st = g.w.get(e, .stats) orelse return;
    const dmg = w_crash_ability.damage(w_rank, st.*);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), p, w_crash_ability.radius, .{});
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = w_crash_ability.style });
        _ = c.effect.applyCc(g, e, dst, .knockup, 0.4, 0);
        _ = c.effect.applyCc(g, e, dst, .stun, 0.8, 0);
        applyMoldStack(g, e, h, dst);
    }
    g.emit(.{ .area = .{ .p = p, .dir = pos.face, .radius = w_crash_ability.radius, .a = &w_crash_ability, .src = e, .variant = 0 } });
    if (h.spell.form == 0) toggleFormSync(g, e, h);
}

fn triggerFullTiltExplosion(g: *Game, e: Entity, h: *const comp.Hero, center: Vec2) void {
    const st = g.w.get(e, .stats) orelse return;
    const e_rank = @max(1, h.rank[2]);
    const pct = 0.05 + 0.005 * @as(f32, @floatFromInt(e_rank - 1)) + (st.ap / 100.0) * 0.03;
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), center, e_ability.radius, .{});
    for (targets.slice()) |dst| {
        const dhp = g.w.get(dst, .health) orelse continue;
        const dmg = dhp.max * pct;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = e_ability.style });
        applyMoldStack(g, e, h, dst);
    }
    const dir = c.dirTo(c.posOf(g, e), center).angle();
    g.emit(.{ .area = .{ .p = center, .dir = dir, .radius = e_ability.radius, .a = &e_ability, .src = e, .variant = 0 } });
}

fn facingEnemyHero(g: *Game, e: Entity, p: Vec2, face: f32) bool {
    const my_team = c.teamOf(g, e);
    const fwd = Vec2.fromAngle(face);
    var q = g.w.query(&.{ .hero, .unit, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team == my_team) continue;
        const d = r.get(.pos).p.sub(p);
        const len = d.len();
        if (len <= 1200.0 and (len < 150.0 or d.norm().dot(fwd) > 0.2)) return true;
    }
    return false;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.spell.form == 1) {
        s.armor *= 1.15;
        s.mr *= 1.15;
    }
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    return if (slot == 1) h.spell.form else 0;
}

pub fn canCastDuringDash(_: *const comp.Hero, slot: u8) bool {
    return slot == 3;
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return (h.kit.dyn.u[u_emp_flags] & 0x03) != 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const b = g.w.get(e, .buffs) orelse return .{};
    if (findMarkerBuff(b, e, tag_w2_emp) != null) {
        const st = g.w.get(e, .stats) orelse return .{};
        const w_rank: u8 = @intCast(@max(1, h.kit.dyn.u[u_w_rank]));
        return .{
            .magic_bonus = 10.0 + 15.0 * @as(f32, @floatFromInt(w_rank - 1)) + st.ap * 0.40,
            .hit_style = w_mount_ability.style,
            .vfx_slot = 1,
            .vfx_variant = 1,
        };
    }
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const b = g.w.get(e, .buffs) orelse return;
    applyMoldStack(g, e, h, target);

    if (findMarkerBuff(b, e, tag_w2_emp) != null) {
        removeMarkerBuff(b, e, tag_w2_emp);
        h.kit.dyn.u[u_emp_flags] &= ~@as(u8, 1);
        h.kit.dyn.f[f_w2_emp] = 0;
        const tp = c.posOf(g, target);
        c.effect.displaceUnit(g, target, c.posOf(g, e), -150);
        _ = c.effect.applyCc(g, e, target, .stun, 0.6, 0);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 160, .a = &w_mount_ability, .src = e, .variant = 2 } });
    }
    if (findMarkerBuff(b, e, tag_e_emp) != null) {
        removeMarkerBuff(b, e, tag_e_emp);
        h.kit.dyn.u[u_emp_flags] &= ~@as(u8, 2);
        h.kit.dyn.f[f_e_emp] = 0;
        triggerFullTiltExplosion(g, e, h, c.posOf(g, target));
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const b = g.w.get(e, .buffs) orelse return;
    const m = g.w.get(e, .mover) orelse return;
    const pos = g.w.get(e, .pos) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const team = c.teamOf(g, e);

    // Emit windup telegraphs for Q (rect) and R (ring)
    if (h.cast.slot == 0) {
        if (h.kit.dyn.u[u_cast_tele] != 1) {
            h.kit.dyn.u[u_cast_tele] = 1;
            const dir = c.dirTo(pos.p, h.cast.at);
            const ang = dir.angle();
            g.fx(pos.p, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_ability.range,
                .width = q_ability.radius,
                .dir = ang,
                .to = pos.p.add(dir.mul(q_ability.range)),
                .team = team,
                .color = q_ability.color,
            });
        }
    } else if (h.cast.slot == 3) {
        if (h.kit.dyn.u[u_cast_tele] != 4) {
            h.kit.dyn.u[u_cast_tele] = 4;
            g.fx(pos.p, .{
                .kind = .telegraph_ring,
                .dur = h.cast.t + c.dt,
                .radius = r_ability.radius,
                .team = team,
                .color = r_ability.color,
            });
        }
    } else {
        h.kit.dyn.u[u_cast_tele] = 0;
    }

    // Sync empowered attack bitflags and live_vfx gates with buff timers
    var flags: u8 = 0;
    const has_w2 = findMarkerBuff(b, e, tag_w2_emp) != null;
    const has_e_emp = findMarkerBuff(b, e, tag_e_emp) != null;
    const e_ms_buff = findMarkerBuff(b, e, tag_e_ms);
    if (has_w2) flags |= 1;
    if (has_e_emp) flags |= 2;
    h.kit.dyn.u[u_emp_flags] = flags;
    h.kit.dyn.f[f_w2_emp] = if (has_w2) 1.0 else 0.0;
    h.kit.dyn.f[f_e_emp] = if (has_e_emp) 1.0 else 0.0;
    h.kit.dyn.f[f_e_ms] = if (e_ms_buff != null) 1.0 else 0.0;
    h.kit.dyn.f[f_r_active] = if (h.kit.dyn.u[u_r_pulses] > 0) 1.0 else 0.0;

    // W1: Crash Down leap tracking + CC interrupt
    if (h.kit.dyn.u[u_w_airborne] == 1) {
        if (c.effect.blocksDash(b)) {
            h.kit.dyn.u[u_w_airborne] = 0;
            m.dash_t = 0;
            if (h.spell.form == 0) toggleFormSync(g, e, h);
        } else if (m.dash_t <= 0) {
            h.kit.dyn.u[u_w_airborne] = 0;
            crashDownLand(g, e, h, @intCast(@max(1, h.kit.dyn.u[u_w_rank])));
        }
    }

    // E: Full Tilt MS refresh (15% vs 30% facing enemies)
    if (e_ms_buff) |eb| {
        const ms_val: f32 = if (facingEnemyHero(g, e, pos.p, pos.face)) 0.30 else 0.15;
        b.add(.{ .kind = .ms, .value = ms_val, .time = eb.time, .dur = 3.0, .src = e });
    }

    // R: Magnet Storm pulses + continuous inward pull
    if (h.kit.dyn.u[u_r_pulses] > 0) {
        if (h.kit.dyn.u[u_r_pulse_cd] > 0) h.kit.dyn.u[u_r_pulse_cd] -= 1;
        if (h.kit.dyn.u[u_r_pulse_cd] % 5 == 0) {
            const pull_targets = c.effect.queryCircle(g, e, team, pos.p, r_ability.radius, .{});
            for (pull_targets.slice()) |dst| {
                if (c.posOf(g, dst).dist(pos.p) > 90.0) c.effect.displaceUnit(g, dst, pos.p, -50);
            }
        }
        if (h.kit.dyn.u[u_r_pulse_cd] == 0) {
            h.kit.dyn.u[u_r_pulses] -= 1;
            if (h.kit.dyn.u[u_r_pulses] > 0) {
                h.kit.dyn.u[u_r_pulse_cd] = @intCast(@min(255, secToTicks(0.5)));
            }
            const r_rank: u8 = @intCast(@max(1, h.kit.dyn.u[u_r_rank]));
            const tick_dmg = r_ability.damage(r_rank, st.*);
            const targets = c.effect.queryCircle(g, e, team, pos.p, r_ability.radius, .{});
            for (targets.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = r_ability.style });
                applyMoldStack(g, e, h, dst);
            }
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = r_ability.radius, .a = &r_ability, .src = e, .variant = 1 } });
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const b = g.w.get(e, .buffs) orelse return;
    const pos = g.w.get(e, .pos) orelse return;
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            const angle = c.dirTo(pos.p, ctx.cursor).angle();
            const targets = c.effect.queryRect(g, e, team, pos.p, angle, 520, 75, .{});
            if (targets.len > 0 and findMarkerBuff(b, e, tag_e_emp) != null) {
                removeMarkerBuff(b, e, tag_e_emp);
                h.kit.dyn.u[u_emp_flags] &= ~@as(u8, 2);
                h.kit.dyn.f[f_e_emp] = 0;
                triggerFullTiltExplosion(g, e, h, c.posOf(g, targets.slice()[0]));
            }
            for (targets.slice()) |dst| {
                if (g.w.get(dst, .health)) |dhp| dhp.shield = 0;
                if (g.w.get(dst, .buffs)) |db| db.remove(.shield);
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = q_ability.style });
                _ = c.effect.applyCc(g, e, dst, .stun, 0.65, 0);
                applyMoldStack(g, e, h, dst);
            }
            g.emit(.{ .area = .{ .p = pos.p, .dir = angle, .radius = q_ability.range, .a = &q_ability, .src = e, .variant = 0 } });
        },
        1 => {
            if (h.spell.form == 0) {
                // W1: Ferromancy: Crash Down
                const hp = g.w.get(e, .health) orelse return;
                const shield_amt = 20.0 + 20.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + hp.max * 0.11;
                c.effect.shieldUnit(g, e, shield_amt, 12.0);
                h.kit.dyn.u[u_w_rank] = ctx.spell.rank;
                const dashed = c.effect.dashUnit(g, e, .{
                    .cursor = ctx.cursor,
                    .range = 400,
                    .speed = 720,
                    .wall_mode = .cross_if_landable,
                    .arc_h = 2.4,
                });
                if (dashed) {
                    h.kit.dyn.u[u_w_airborne] = 1;
                    if (g.w.get(e, .mover)) |mv| {
                        const land_p = pos.p.add(mv.dash_vel.mul(mv.dash_t));
                        g.fx(land_p, .{
                            .kind = .telegraph_ring,
                            .dur = mv.dash_t,
                            .radius = w_crash_ability.radius,
                            .team = team,
                            .color = w_crash_ability.color,
                        });
                    }
                } else {
                    crashDownLand(g, e, h, ctx.spell.rank);
                }
            } else {
                // W2: Ferromancy: Mount Up
                b.add(.{ .kind = .ms, .value = 0.30, .time = 3.5, .dur = 3.5, .src = e });
                setMarkerBuff(b, e, tag_w2_emp, 3.5);
                h.kit.dyn.u[u_w_rank] = ctx.spell.rank;
                h.kit.dyn.u[u_emp_flags] |= 1;
                h.kit.dyn.f[f_w2_emp] = 1.0;
                toggleFormSync(g, e, h);
                g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 160, .a = &w_mount_ability, .src = e, .variant = 1 } });
            }
        },
        2 => {
            // E: Full Tilt
            const ms_val: f32 = if (facingEnemyHero(g, e, pos.p, pos.face)) 0.30 else 0.15;
            setMarkerBuff(b, e, tag_e_ms, 3.0);
            b.add(.{ .kind = .ms, .value = ms_val, .time = 3.0, .dur = 3.0, .src = e });
            setMarkerBuff(b, e, tag_e_emp, 4.0);
            h.kit.dyn.u[u_emp_flags] |= 2;
            h.kit.dyn.f[f_e_emp] = 1.0;
            h.kit.dyn.f[f_e_ms] = 1.0;

            const ally = c.nearestAlly(g, e, team, pos.p, 1200, false);
            if (!ally.isNone()) {
                if (g.w.get(ally, .buffs)) |ab| {
                    ab.add(.{ .kind = .ms, .value = ms_val, .time = 3.0, .dur = 3.0, .src = e });
                    setMarkerBuff(ab, e, tag_e_ms, 3.0);
                }
                g.emit(.{ .area = .{ .p = c.posOf(g, ally), .dir = 0, .radius = 150, .a = &e_ability, .src = e, .variant = 1 } });
            }
        },
        3 => {
            // R: Magnet Storm
            const targets = c.effect.queryCircle(g, e, team, pos.p, r_ability.radius, .{});
            for (targets.slice()) |dst| {
                c.effect.displaceUnit(g, dst, pos.p, -180);
                applyMoldStack(g, e, h, dst);
            }
            h.kit.dyn.u[u_r_rank] = ctx.spell.rank;
            h.kit.dyn.u[u_r_pulses] = 4;
            h.kit.dyn.u[u_r_pulse_cd] = @intCast(@min(255, secToTicks(0.5)));
            h.kit.dyn.f[f_r_active] = 1.0;

            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, team, pos.p, r_ability.radius, 2.0, 0, 0, .magic)) |zi| {
                g.fields.list[zi].slot = 3;
                g.fields.list[zi].follow_owner = true;
            }
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = r_ability.radius, .a = &r_ability, .src = e, .variant = 0 } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    _ = ehp;
    switch (slot) {
        2 => if (h.rank[2] > 0 and h.cd[2] <= 0 and dist <= 750) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        1 => if (h.rank[1] > 0 and h.cd[1] <= 0) {
            if (h.spell.form == 0 and dist <= 400) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.1)) } });
                return true;
            } else if (h.spell.form == 1 and dist <= 450) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
        },
        3 => if (h.rank[3] > 0 and h.cd[3] <= 0 and dist <= 400) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        0 => if (h.rank[0] > 0 and h.cd[0] <= 0 and dist <= 500) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "rell passive armor/mr steal, Q shield break + stun, W crash/mount forms, E explosion, R storm" {
    const g = try c.testDuel(.rell);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];

    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);

    const ph = g.w.get(p, .hero).?;
    const php = g.w.get(p, .health).?;
    const pst = g.w.get(p, .stats).?;
    php.hp = php.max;
    ph.mp = pst.mp;

    const fhp = g.w.get(foe, .health).?;
    const fst = g.w.get(foe, .stats).?;
    fhp.hp = fhp.max;
    g.w.get(foe, .hero).?.mp = fst.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();

    // Q: Shattering Strike emits windup telegraph_rect, destroys foe shield, stuns, damages, and steals Armor/MR (Passive)
    const base_p_arm = pst.armor;
    const base_f_arm = fst.armor;
    c.effect.shieldUnit(g, foe, 500, 5.0);
    try std.testing.expect(fhp.shield >= 490.0);
    const foe_hp_before_q = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.12);
    var saw_q_tele = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_tele = true;
    };
    try std.testing.expect(saw_q_tele);
    c.runSim(g, 0.48);
    try std.testing.expect(fhp.shield == 0);
    try std.testing.expect(fhp.hp < foe_hp_before_q);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(pst.armor > base_p_arm);
    try std.testing.expect(fst.armor < base_f_arm);

    // W1: Crash Down leaps in arc with telegraph_ring, grants shield, knocks up/stuns, and swaps to dismounted form (form == 1)
    g.command(p, .{ .stop = {} });
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    const mounted_arm = pst.armor;
    const mounted_range = pst.range;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.18);
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.5);
    var saw_w_tele = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == w_crash_ability.radius) {
        saw_w_tele = true;
    };
    try std.testing.expect(saw_w_tele);
    c.runSim(g, 0.6);
    try std.testing.expectEqual(@as(u8, 1), ph.spell.form);
    try std.testing.expect(php.shield >= 200.0);
    try std.testing.expect(pst.armor > mounted_arm);
    try std.testing.expect(pst.range > mounted_range);

    // Wait out 10s W cooldown and test W2: Mount Up back to form == 0 + empowered stun attack
    g.command(p, .{ .stop = {} });
    c.runSim(g, 10.5);
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 0), ph.spell.form);
    try std.testing.expect(empoweredAttack(ph));

    // E: Full Tilt MS boost + empowered basic attack explosion
    g.command(p, .{ .stop = {} });
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    const base_ms = pst.ms;
    const foe_hp_before_e = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.25);
    try std.testing.expect(pst.ms > base_ms);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.0);
    g.command(p, .{ .stop = {} });
    try std.testing.expect(fhp.hp < foe_hp_before_e);

    // R: Magnet Storm emits telegraph_ring, spawns slot 3 follow_owner Field, pulls and pulses damage over 2s
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    const foe_hp_before_r = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.06);
    var saw_r_tele = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == r_ability.radius) {
        saw_r_tele = true;
    };
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 0.20);
    var saw_r_field = false;
    for (g.fields.list) |fld| if (fld.kind == .ground_zone and fld.owner.eql(p) and fld.slot == 3 and fld.follow_owner) {
        saw_r_field = true;
    };
    try std.testing.expect(saw_r_field);
    c.runSim(g, 2.1);
    try std.testing.expect(fhp.hp < foe_hp_before_r);
    try std.testing.expect(c.posOf(g, foe).dist(c.posOf(g, p)) < 250.0);
}

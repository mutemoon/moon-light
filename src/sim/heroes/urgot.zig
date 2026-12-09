//! Urgot (乌加斯 / the Dreadnought) — clean-room hero kit from docs/wiki/urgot.md.
const c = @import("common.zig");
const style = @import("../../style.zig");

const std = c.std;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const dt = c.dt;

const passive_mark_dur: f32 = 5.0;
const passive_w_icd: f32 = 0.5;

const q_range: f32 = 800.0;
const q_radius: f32 = 250.0;
const q_delay: f32 = 0.45;
const q_flight_dur: f32 = 0.42;
const q_slow_dur: f32 = 0.25;
const q_slow = [5]f32{ 0.40, 0.45, 0.50, 0.55, 0.60 };

const w_mana = [5]f32{ 40.0, 30.0, 20.0, 10.0, 0.0 };
const w_drain = [5]f32{ 8.0, 6.0, 4.0, 2.0, 0.0 };
const w_dmg = [5]f32{ 20.0, 45.0, 70.0, 95.0, 120.0 };
const w_rate = [5]f32{ 3.0, 3.25, 3.5, 3.75, 4.0 };
const w_range: f32 = 490.0;
const w_lock_mark: f32 = 82.0;
const passive_cone_cd: f32 = 1.5;

const e_mana = [5]f32{ 60.0, 70.0, 80.0, 90.0, 100.0 };
const e_shield = [5]f32{ 80.0, 130.0, 180.0, 230.0, 280.0 };
const e_dmg = [5]f32{ 60.0, 100.0, 140.0, 180.0, 220.0 };
const e_dash_dist: f32 = 350.0;
const e_dash_speed: f32 = 1150.0;
const e_fling_dist: f32 = 300.0;
const e_fling_arc_h: f32 = 1.85;
const e_stun_dur: f32 = 0.75;
const e_shield_dur: f32 = 1.25;

const r_range: f32 = 2500.0;
const r_speed: f32 = 2200.0;
const r_width: f32 = 80.0;
const r_thresh = [3]f32{ 0.25, 0.30, 0.35 };
const r_impale_win: f32 = 4.0;
const r_brace_dur: f32 = 0.38;
const r_reel_speed: f32 = 820.0;
const r_grind_dur: f32 = 0.45;
const r_fear_radius: f32 = 375.0;
const r_fear_dur: f32 = 1.5;
const r_impale_mark: f32 = 83.0;
const r_drag_mark: f32 = 84.0;

// DynState layout:
// u[0]: W active toggle (0/1)
// u[1]: E dash active (0/1)
// u[2]: R rank (1..3)
// u[3]: Q rank (1..5)
// u[4]: E rank (1..5)
// u[5]: R phase (0=idle, 1=drill flying, 2=impaled/waiting, 3=R2 brace+harpoon, 4=reeling in, 5=chest grinding)
// u[6]: R2 harpoon fired flag (0/1)
// f[0..2]: Passive mark timers for ent[0..2]
// f[3]: Passive W-proc internal cooldown
// f[4]: W fire interval accumulator
// f[5]: R2 computed reel-in speed (capped for dramatic close-range drag)
// f[6]: Q delayed explosion timer
// f[7]: R drill remaining range
// f[8]: R drill damage snapshot
// f[9]: R impale/brace/reel/grind phase timer
// f[10]: Q damage snapshot
// f[11]: Echoing Flames shotgun cone visual cooldown
// ent[0..2]: Passive marked enemy entities
// ent[3]: R visual drill projectile (phase 1) / R impaled enemy hero (phases 2..4)
// pt[0]: Q explosion center
// pt[1]: R drill world pos
// pt[2]: R drill unit direction
// pt[3]: E dash start pos

pub const def: c.data.HeroDef = .{
    .name = "乌加斯",
    .title = "重装战士",
    .role = "战士 · 射手",
    .lore = "钢铁与炼金毒火铸就的庞然躯壳，越陷重围越显碾压之威。",
    .passive = .{ "碾核重锤", "技能命中会标记敌人 5 秒；后续普攻与 W 扫射对已标记目标附加基于已损失生命值的额外魔法伤害" },
    .base = .{ .hp = 655, .mp = 340, .hp_regen = 1.5, .mp_regen = 1.5, .ad = 63, .armor = 36, .mr = 32, .attack_speed = 0.625, .ms = 330, .range = 350 },
    .per = .{ .hp = 102, .mp = 45, .hp_regen = 0.14, .mp_regen = 0.16, .ad = 4.0, .armor = 4.6, .mr = 2.05, .as_pct = 0.037 },
    .projectile_speed = 2200,
    .abilities = .{
        .{ .style = .zone_phys, .windup = 0.20, .recover = 0.12, .name = "腐蚀性Charge", .desc = "向目标区域发射腐蚀弹，造成范围物理伤害与短暂强减速，命中后可用 W 取消后摇", .kind = .special, .cd = 10, .cd_per = 0.5, .mana = 70, .dmg = 40, .dmg_per = 30, .ad = 0.60, .range = 800, .radius = 250, .dtype = .physical },
        .{ .style = .buff_haste, .windup = 0, .recover = 0, .name = "净化", .desc = "切换机枪扫射周围敌人并优先攻击被技能命中的英雄（自降 25% 移速），满级无消耗且可永久开启", .kind = .special, .cd = 12, .cd_per = 3, .mana = 40, .range = 490, .dtype = .physical },
        .{ .style = .dash_strike, .windup = 0.42, .recover = 0.14, .name = "蔑视", .desc = "获得护盾并向前冲刺（可穿薄墙），踩踏非英雄；撞到敌方英雄即停下并将其向后甩出", .kind = .special, .cd = 16, .cd_per = 0.5, .mana = 60, .dmg = 60, .dmg_per = 40, .ad = 1.0, .range = 475, .radius = 120, .dtype = .physical },
        .{ .style = .ult_burst, .windup = 0.45, .recover = 0.15, .name = "超越死亡的恐惧", .desc = "射出化学钻头穿刺首位敌方英雄；生命值低于阈值时直接拖入处决，恐惧周围敌人并大幅加速 3 秒", .kind = .special, .cd = 100, .cd_per = 15, .mana = 100, .dmg = 150, .dmg_per = 150, .ad = 1.0, .range = 2500, .radius = 80, .dtype = .physical },
    },
    .visual_base = .warden,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_blade, .boots, .black_cleaver, .steelcaps, .steraks_gage, .deaths_dance, .jaksho, .heartsteel },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        1 => w_mana[c.rankIdx(h.rank[1], 5)],
        2 => e_mana[c.rankIdx(h.rank[2], 5)],
        else => c.data.hero(h.kind).abilities[slot].mana,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).u[0] == 1) {
        s.ms *= 0.75;
    }
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    const d = c.dynConst(h);
    if (d.u[0] == 1) return true;
    for (0..3) |i| {
        if (d.f[i] > 0 and !d.ent[i].isNone()) return true;
    }
    return false;
}

fn isMarked(d: *const c.kits.DynState, target: Entity) bool {
    for (0..3) |i| {
        if (d.f[i] > 0 and d.ent[i].eql(target)) return true;
    }
    return false;
}

fn addMark(g: *const Game, d: *c.kits.DynState, target: Entity) void {
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            d.f[i] = passive_mark_dur;
            return;
        }
    }
    var best_idx: usize = 0;
    var best_score: f32 = 1e9;
    for (0..3) |i| {
        if (d.f[i] <= 0 or d.ent[i].isNone()) {
            d.ent[i] = target;
            d.f[i] = passive_mark_dur;
            return;
        }
        const is_hero = if (g.w.get(d.ent[i], .unit)) |u| u.kind == .hero else false;
        const score = d.f[i] + (if (is_hero) @as(f32, 100.0) else 0.0);
        if (score < best_score) {
            best_score = score;
            best_idx = i;
        }
    }
    d.ent[best_idx] = target;
    d.f[best_idx] = passive_mark_dur;
}

fn passiveMagicDmg(g: *const Game, h: *const c.comp.Hero, st: c.data.Stats, target: Entity) f32 {
    const base = c.effect.levelLerp(h.level, 10.0, 50.0) + 0.25 * st.ad;
    const thp = g.w.get(target, .health) orelse return base;
    const miss_frac = std.math.clamp((thp.max - thp.hp) / @max(1.0, thp.max), 0.0, 1.0);
    return base * (1.0 + miss_frac);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (!isMarked(d, target)) return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    return .{
        .magic_bonus = passiveMagicDmg(g, h, st.*, target),
        .hit_style = .zone_magic,
    };
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = src;
    if (dealt <= 0 or tu.kind.structure()) return;
    if (flags.ability and !flags.proc) {
        addMark(g, c.dyn(h), dst);
    }
}

fn refreshMarkBuff(g: *Game, src: Entity, dst: Entity, val: f32, dur: f32) void {
    const tb = g.w.get(dst, .buffs) orelse return;
    for (&tb.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
            bx.time = dur;
            bx.dur = dur;
            return;
        }
    }
    tb.add(.{ .kind = .stats, .value = val, .time = dur, .dur = dur, .src = src });
}

fn clearMarkBuffAll(g: *Game, src: Entity, val: f32) void {
    var q = g.w.query(&.{.buffs});
    while (q.next()) |r| {
        const bs = r.get(.buffs);
        var changed = false;
        for (&bs.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
                bx.* = .{};
                changed = true;
            }
        }
        if (changed) bs.settle();
    }
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 2) {
        const st = g.w.get(e, .stats) orelse return;
        const rank = @max(@as(u8, 1), h.rank[2]);
        const ei = c.rankIdx(rank, 5);
        const sh = e_shield[ei] + 0.80 * st.ad;
        c.effect.shieldUnit(g, e, sh, e_shield_dur + 0.42);
    }
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[11] > 0) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind.structure()) return;
    d.f[11] = passive_cone_cd;
    const pos = c.posOf(g, e);
    const tp = c.posOf(g, target);
    const ang = c.dirTo(pos, tp).angle();
    const wa = &c.data.hero(h.kind).abilities[1];
    g.emit(.{ .area = .{ .p = pos, .dir = ang, .radius = 360.0, .a = wa, .src = e, .variant = 1 } });
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[5] >= 2 and d.ent[3].eql(victim)) {
        d.u[5] = 0;
        d.u[6] = 0;
        d.f[9] = 0;
        d.ent[3] = .none;
        g.fields.clearSlot(g, killer, 3);
        clearMarkBuffAll(g, killer, r_impale_mark);
        clearMarkBuffAll(g, killer, r_drag_mark);
        if (g.w.get(killer, .buffs)) |b| {
            b.add(.{ .kind = .ms, .value = 0.50, .time = 3.0 });
        }
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    const d = c.dyn(h);
    const b = g.w.get(e, .buffs) orelse return false;
    if (b.has(.stasis)) return false;

    if (slot == 3) {
        if (d.u[5] == 2 and !d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
            const fhp = g.w.get(d.ent[3], .health) orelse return false;
            const ri = c.rankIdx(d.u[2], 3);
            if (fhp.hp / @max(1.0, fhp.max) <= r_thresh[ri]) {
                startRReelIn(g, e, d, c.posOf(g, e));
                return true;
            }
        }
        return false;
    }

    if (slot != 1) return false;

    // Toggle W off
    if (d.u[0] == 1) {
        d.u[0] = 0;
        d.f[4] = 0;
        d.f[5] = 0;
        clearMarkBuffAll(g, e, w_lock_mark);
        const st = g.w.get(e, .stats).?.*;
        const a = &c.data.hero(h.kind).abilities[1];
        const r = @max(@as(u8, 1), h.rank[1]);
        h.cd[1] = a.cooldown(r, st);
        h.cd_max[1] = @max(1.0, h.cd[1]);
        return true;
    }

    // W cancels Q/E post-cast lock (when not currently mid-windup or dashing)
    if (h.cast_lock > 0 and h.cast.slot >= 4 and c.abilities.ready(h, 1)) {
        const m = g.w.get(e, .mover) orelse return false;
        if (m.dash_t > 0 or c.effect.blocksCast(b)) return false;
        h.cast_lock = 0;
        h.mp -= manaCost(h, 1);
        d.u[0] = 1;
        d.f[4] = wInterval(h);
        d.f[5] = 0;
        h.cd[1] = 0;
        h.recall = 0;
        g.w.get(e, .unit).?.reveal = 1.2;
        g.emit(.{ .release = .{ .src = e, .slot = 1, .p = c.posOf(g, e), .dir = g.w.get(e, .pos).?.face, .a = &c.data.hero(h.kind).abilities[1] } });
        return true;
    }
    return false;
}

fn wInterval(h: *const c.comp.Hero) f32 {
    return 1.0 / w_rate[c.rankIdx(h.rank[1], 5)];
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), q_range);
            d.pt[0] = g.nav.snap(pos.add(delta.norm().mul(dist)));
            d.u[3] = rank;
            d.f[6] = q_delay;
            d.f[10] = ctx.dmg;
            g.fx(d.pt[0], .{ .kind = .telegraph_ring, .dur = q_delay, .radius = q_radius, .team = team, .color = style.ui.sprout });
            const q_delta = d.pt[0].sub(pos);
            const q_dist = q_delta.len();
            if (q_dist > 15.0) {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = pos,
                    .dir = q_delta.norm(),
                    .speed = q_dist / q_flight_dur,
                    .range = q_dist,
                    .width = 28.0,
                    .dmg = 0,
                    .dtype = .physical,
                    .flags = .{},
                    .no_collide = true,
                    .blockable = false,
                    .reflectable = false,
                    .arc_h = 2.4,
                    .ability = &def.abilities[0],
                    .vfx_slot = 0,
                    .color = ctx.spell.def.color,
                    .size = 42.0,
                });
            }
        },
        1 => {
            d.u[0] = 1;
            d.f[4] = wInterval(h);
            d.f[5] = 0;
            h.cd[1] = 0;
        },
        2 => {
            d.pt[3] = pos;
            d.u[4] = rank;
            if (c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = e_dash_dist, .speed = e_dash_speed, .wall_mode = .cross_if_landable })) {
                d.u[1] = 1;
            } else {
                d.u[1] = 0;
            }
        },
        3 => {
            if (d.u[5] == 1 and !d.ent[3].isNone()) {
                g.w.kill(d.ent[3]);
            }
            g.fields.clearSlot(g, e, 3);
            const dir = c.dirTo(pos, ctx.cursor);
            const rad = if (g.w.get(e, .unit)) |u| u.radius else 65.0;
            const start_p = pos.add(dir.mul(rad));
            d.pt[1] = start_p;
            d.pt[2] = dir;
            d.f[7] = r_range;
            d.f[8] = ctx.dmg;
            d.u[2] = @intCast(c.rankIdx(rank, 3) + 1);
            d.u[5] = 1;
            d.u[6] = 0;
            d.ent[3] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start_p,
                .dir = dir,
                .speed = r_speed,
                .range = r_range,
                .width = r_width,
                .dmg = 0,
                .dtype = .physical,
                .flags = .{},
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .ability = &def.abilities[3],
                .vfx_slot = 3,
                .color = ctx.spell.def.color,
                .size = 56.0,
            });
            g.emit(.{ .shot = .{ .src = e, .p = pos, .dir = dir.angle() } });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const u = g.w.get(e, .unit).?;
    const pos = c.posOf(g, e);
    const b = g.w.get(e, .buffs).?;

    // Decay passive marks
    for (0..3) |i| {
        if (d.f[i] > 0) {
            d.f[i] = @max(0.0, d.f[i] - dt);
            if (d.f[i] <= 0) d.ent[i] = .none;
        }
    }
    if (d.f[3] > 0) d.f[3] = @max(0.0, d.f[3] - dt);
    if (d.f[11] > 0) d.f[11] = @max(0.0, d.f[11] - dt);

    // Q delayed detonation
    if (d.f[6] > 0) {
        d.f[6] -= dt;
        if (d.f[6] <= 0) {
            d.f[6] = 0;
            const qi = c.rankIdx(d.u[3], 5);
            const qa = &c.data.hero(h.kind).abilities[0];
            _ = c.circleHit(g, e, d.pt[0], q_radius, qa, d.f[10], .{ .kind = .slow, .dur = q_slow_dur, .amt = q_slow[qi] }, .{});
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = q_radius, .a = qa, .src = e } });
        }
    }

    // E dash collision (stop & fling first enemy hero, trample non-heroes)
    if (d.u[1] == 1) {
        tickEDash(g, e, h, d, st, u, pos);
    }

    // W Purge rapid cannon
    if (d.u[0] == 1) {
        tickWPurge(g, e, h, d, st, u, pos, b);
    }

    // R drill flight & impale/reel/grind state machine
    if (d.u[5] == 1) {
        tickRDrill(g, e, h, d, u);
    } else if (d.u[5] >= 2) {
        tickRImpale(g, e, h, d, pos, b);
    }
}

fn tickEDash(g: *Game, e: Entity, h: *c.comp.Hero, d: *c.kits.DynState, st: c.data.Stats, u: *const c.comp.Unit, pos: Vec2) void {
    const m = g.w.get(e, .mover) orelse return;
    const ei = c.rankIdx(d.u[4], 5);
    const dmg = e_dmg[ei] + 1.0 * st.ad;
    const ea = &c.data.hero(h.kind).abilities[2];

    var hit_hero: Entity = .none;
    var best_d: f32 = 1e9;
    for (g.heroes[1 - u.team]) |foe| {
        if (!g.targetable(foe, u.team) or c.kits.realmIsolated(g, e, foe)) continue;
        const fu = g.w.get(foe, .unit) orelse continue;
        const fp = c.posOf(g, foe);
        const dist = fp.dist(pos);
        if (dist <= u.radius + fu.radius + 25.0 and dist < best_d) {
            best_d = dist;
            hit_hero = foe;
        }
    }

    if (!hit_hero.isNone()) {
        const dash_dir = if (m.dash_vel.len() > 1e-3) m.dash_vel.norm() else Vec2.fromAngle(g.w.get(e, .pos).?.face);
        m.dash_t = 0;
        m.dash_slot = 255;
        c.movement.stop(m);
        d.u[1] = 0;

        // Trample non-heroes along traveled segment
        const seg_delta = pos.sub(d.pt[3]);
        if (seg_delta.len() > 1.0) {
            const trample_hits = c.effect.queryRect(g, e, u.team, d.pt[3], seg_delta.angle(), seg_delta.len(), 90.0, .{ .exclude = hit_hero });
            for (trample_hits.slice()) |dst| {
                const du = g.w.get(dst, .unit) orelse continue;
                if (du.kind == .hero) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ea.style });
            }
        }

        // Strike, stun, and fling hero behind Urgot
        g.hit(.{ .src = e, .dst = hit_hero, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ea.style });
        _ = c.effect.applyCc(g, e, hit_hero, .stun, e_stun_dur, 1);
        flingBehind(g, hit_hero, pos, dash_dir);
        g.emit(.{ .area = .{ .p = c.posOf(g, hit_hero), .dir = dash_dir.angle(), .radius = ea.radius, .a = ea, .src = e } });
        return;
    }

    if (m.dash_t <= 0) {
        d.u[1] = 0;
        const seg_delta = pos.sub(d.pt[3]);
        if (seg_delta.len() > 1.0) {
            const trample_hits = c.effect.queryRect(g, e, u.team, d.pt[3], seg_delta.angle(), seg_delta.len(), 90.0, .{});
            for (trample_hits.slice()) |dst| {
                const du = g.w.get(dst, .unit) orelse continue;
                if (du.kind == .hero) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ea.style });
            }
        }
    }
}

fn flingBehind(g: *Game, dst: Entity, urgot_pos: Vec2, dash_dir: Vec2) void {
    const du = g.aliveUnit(dst) orelse return;
    if (du.kind.structure()) return;
    if (g.w.get(dst, .buffs)) |db| if (db.has(.unstoppable) or db.has(.stasis)) return;
    const dm = g.w.get(dst, .mover) orelse return;
    const dpos = g.w.get(dst, .pos) orelse return;

    const back_dir = dash_dir.mul(-1.0);
    var dist = e_fling_dist;
    while (dist > 30.0 and !g.nav.walkable(urgot_pos.add(back_dir.mul(dist)))) dist -= 25.0;
    const target_p = c.kits.clampPos(g, dst, g.nav.snap(urgot_pos.add(back_dir.mul(dist))));
    if (target_p.dist(dpos.p) > 10.0) {
        c.movement.dashTo(dm, dpos.p, target_p, 1500.0, 254);
        dm.dash_arc_h = e_fling_arc_h;
    }
}

fn tickWPurge(g: *Game, e: Entity, h: *c.comp.Hero, d: *c.kits.DynState, st: c.data.Stats, u: *c.comp.Unit, pos: Vec2, b: *const c.comp.Buffs) void {
    if (c.effect.blocksAttack(b) or b.has(.stasis)) {
        return;
    }
    const wi = c.rankIdx(h.rank[1], 5);
    const drain = w_drain[wi] * dt;
    if (drain > 0) {
        if (h.mp < drain) {
            h.mp = 0;
            d.u[0] = 0;
            clearMarkBuffAll(g, e, w_lock_mark);
            const a = &c.data.hero(h.kind).abilities[1];
            const r = @max(@as(u8, 1), h.rank[1]);
            h.cd[1] = a.cooldown(r, st);
            h.cd_max[1] = @max(1.0, h.cd[1]);
            return;
        }
        h.mp -= drain;
    }

    // Suppress normal basic attacks while W fires
    if (g.w.get(e, .attack)) |at| {
        at.cd = @max(at.cd, 0.1);
        at.windup = 0;
    }

    d.f[4] += dt;
    const interval = wInterval(h);
    if (d.f[4] < interval) return;
    d.f[4] -= interval;

    const shot_dmg = w_dmg[wi] + 0.40 * st.ad;
    const primary = pickWTarget(g, e, d, u.team, pos, u.radius);
    if (primary.isNone()) return;

    u.reveal = 1.2;
    const tp = c.posOf(g, primary);
    const dir_v = tp.sub(pos).norm();
    const ang = dir_v.angle();
    const muzzle = pos.add(dir_v.mul(52.0));
    if (g.w.get(e, .pos)) |ep| ep.face = ang;
    refreshMarkBuff(g, e, primary, w_lock_mark, interval + 0.18);

    const wa = &c.data.hero(h.kind).abilities[1];
    _ = c.projectile.spawnHoming(g, .{
        .src = e,
        .team = u.team,
        .start = muzzle,
        .target = primary,
        .speed = 2600.0,
        .dmg = 0,
        .dtype = .physical,
        .flags = .{},
        .no_collide = true,
        .blockable = false,
        .reflectable = false,
        .vfx_slot = 1,
        .color = wa.color,
        .size = 18.0,
    });
    g.emit(.{ .shot = .{ .src = e, .p = pos, .dir = ang } });
    g.emit(.{ .area = .{ .p = muzzle, .dir = ang, .radius = 90.0, .a = wa, .src = e, .variant = 0 } });
    if (d.f[11] <= 0) {
        d.f[11] = passive_cone_cd;
        g.emit(.{ .area = .{ .p = pos, .dir = ang, .radius = 360.0, .a = wa, .src = e, .variant = 1 } });
    }

    g.hit(.{ .src = e, .dst = primary, .amount = shot_dmg, .dtype = .physical, .flags = .{ .basic = true }, .style = wa.style });
    if (isMarked(d, primary) and d.f[3] <= 0) {
        d.f[3] = passive_w_icd;
        g.hit(.{ .src = e, .dst = primary, .amount = passiveMagicDmg(g, h, st, primary), .dtype = .magic, .flags = .{ .proc = true }, .style = .zone_magic });
    }

    // Secondary enemies within W AoE range
    const others = c.effect.queryCircle(g, e, u.team, pos, w_range + u.radius, .{ .exclude = primary });
    for (others.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = shot_dmg * 0.5, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .style = wa.style });
    }
}

fn pickWTarget(g: *Game, e: Entity, d: *const c.kits.DynState, team: u8, pos: Vec2, self_r: f32) Entity {
    var marked_hero: Entity = .none;
    var marked_hero_d: f32 = 1e9;
    var any_hero: Entity = .none;
    var any_hero_d: f32 = 1e9;
    var marked_unit: Entity = .none;
    var marked_unit_d: f32 = 1e9;
    var any_unit: Entity = .none;
    var any_unit_d: f32 = 1e9;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const dist = r.get(.pos).p.dist(pos) - tu.radius - self_r;
        if (dist > w_range) continue;
        const marked = isMarked(d, r.e);
        if (tu.kind == .hero) {
            if (marked and dist < marked_hero_d) {
                marked_hero_d = dist;
                marked_hero = r.e;
            }
            if (dist < any_hero_d) {
                any_hero_d = dist;
                any_hero = r.e;
            }
        } else if (!tu.kind.structure()) {
            if (marked and dist < marked_unit_d) {
                marked_unit_d = dist;
                marked_unit = r.e;
            }
            if (dist < any_unit_d) {
                any_unit_d = dist;
                any_unit = r.e;
            }
        } else if (any_unit.isNone() and dist < any_unit_d) {
            any_unit_d = dist;
            any_unit = r.e;
        }
    }
    if (!marked_hero.isNone()) return marked_hero;
    if (!any_hero.isNone()) return any_hero;
    if (!marked_unit.isNone()) return marked_unit;
    return any_unit;
}

fn tickRDrill(g: *Game, e: Entity, h: *c.comp.Hero, d: *c.kits.DynState, u: *const c.comp.Unit) void {
    const from = d.pt[1];
    const step = @min(r_speed * dt, d.f[7]);
    const next_p = from.add(d.pt[2].mul(step));
    d.pt[1] = next_p;
    d.f[7] -= step;

    if (g.fields.checkProjectile(u.team, from, next_p, r_width)) |fhit| {
        if (fhit.kind == .block_proj or fhit.kind == .intercept_first_proj) {
            g.emit(.{ .proj_interact = .{ .p = from, .src = e, .dst = fhit.field_owner, .kind = if (fhit.kind == .block_proj) .block else .intercept } });
            if (!d.ent[3].isNone()) g.w.kill(d.ent[3]);
            d.ent[3] = .none;
            d.f[7] = 0;
            d.u[5] = 0;
            return;
        }
    }

    var first_hero: Entity = .none;
    var best_proj_d: f32 = 1e9;
    for (g.heroes[1 - u.team]) |foe| {
        if (!g.targetable(foe, u.team) or c.kits.realmIsolated(g, e, foe)) continue;
        const fu = g.w.get(foe, .unit) orelse continue;
        const fp = c.posOf(g, foe);
        if (Vec2.segDist(fp, from, next_p) > r_width + fu.radius) continue;
        const proj_d = fp.sub(from).dot(d.pt[2]);
        if (proj_d < best_proj_d) {
            best_proj_d = proj_d;
            first_hero = foe;
        }
    }

    if (!first_hero.isNone()) {
        if (!d.ent[3].isNone()) g.w.kill(d.ent[3]);
        d.f[7] = 0;
        const ra = &c.data.hero(h.kind).abilities[3];
        const fp = c.posOf(g, first_hero);
        g.hit(.{ .src = e, .dst = first_hero, .amount = d.f[8], .dtype = .physical, .flags = .{ .ability = true }, .style = ra.style });
        _ = c.effect.applyCc(g, e, first_hero, .slow, r_impale_win, 0.50);
        if (g.w.get(first_hero, .unit)) |fu| fu.reveal = r_impale_win;
        refreshMarkBuff(g, e, first_hero, r_impale_mark, r_impale_win);
        g.emit(.{ .area = .{ .p = fp, .dir = d.pt[2].angle(), .radius = 120.0, .a = ra, .src = e, .variant = 0 } });
        g.fields.clearSlot(g, e, 3);
        d.ent[3] = first_hero;
        d.u[5] = 2;
        d.u[6] = 0;
        d.f[9] = r_impale_win;
        return;
    }

    if (d.f[7] <= 0) {
        if (!d.ent[3].isNone()) g.w.kill(d.ent[3]);
        d.ent[3] = .none;
        d.u[5] = 0;
    }
}

fn startRReelIn(g: *Game, e: Entity, d: *c.kits.DynState, pos: Vec2) void {
    const foe = d.ent[3];
    if (foe.isNone() or g.aliveUnit(foe) == null) return;
    d.u[5] = 3;
    d.u[6] = 0;
    d.f[9] = r_brace_dur;
    const fp = c.posOf(g, foe);
    var face: f32 = if (g.w.get(e, .pos)) |ep| ep.face else 0;
    if (fp.dist(pos) > 5.0) {
        face = fp.sub(pos).angle();
        if (g.w.get(e, .pos)) |ep| ep.face = face;
    }
    const h = g.w.get(e, .hero) orelse return;
    const ra = &c.data.hero(h.kind).abilities[3];
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 140.0, .a = ra, .src = e, .variant = 3 } });
}

fn tickRImpale(g: *Game, e: Entity, h: *c.comp.Hero, d: *c.kits.DynState, pos: Vec2, b: *c.comp.Buffs) void {
    d.f[9] -= dt;
    const foe = d.ent[3];
    if (foe.isNone() or g.aliveUnit(foe) == null) {
        d.f[9] = 0;
        d.u[5] = 0;
        d.u[6] = 0;
        d.ent[3] = .none;
        g.fields.clearSlot(g, e, 3);
        clearMarkBuffAll(g, e, r_impale_mark);
        clearMarkBuffAll(g, e, r_drag_mark);
        return;
    }
    if (g.w.get(foe, .unit)) |fu| fu.reveal = @max(fu.reveal, 1.5);
    const ra = &c.data.hero(h.kind).abilities[3];

    if (d.u[5] == 2) {
        const fhp = g.w.get(foe, .health) orelse return;
        const ri = c.rankIdx(d.u[2], 3);
        if (fhp.hp / @max(1.0, fhp.max) <= r_thresh[ri] and (r_impale_win - d.f[9] >= 0.12)) {
            startRReelIn(g, e, d, pos);
            return;
        }
        if (d.f[9] <= 0) {
            d.f[9] = 0;
            d.u[5] = 0;
            d.u[6] = 0;
            d.ent[3] = .none;
            g.fields.clearSlot(g, e, 3);
            clearMarkBuffAll(g, e, r_impale_mark);
        }
        return;
    }

    if (d.u[5] == 3) {
        const fp = c.posOf(g, foe);
        const to_f = fp.sub(pos);
        const dist = to_f.len();
        const face = if (dist > 5.0) to_f.angle() else if (g.w.get(e, .pos)) |ep| ep.face else 0;
        if (g.w.get(e, .pos)) |ep| ep.face = face;
        refreshMarkBuff(g, e, foe, r_impale_mark, 0.40);
        if (d.u[6] == 0 and (r_brace_dur - d.f[9] >= 0.20)) {
            d.u[6] = 1;
            const team = c.teamOf(g, e);
            const dir_v = if (dist > 5.0) to_f.norm() else Vec2.fromAngle(face);
            const launch_p = pos.add(dir_v.mul(45.0));
            const fly_d = @max(60.0, fp.dist(launch_p));
            g.emit(.{ .area = .{ .p = launch_p, .dir = face, .radius = 130.0, .a = ra, .src = e, .variant = 5 } });
            _ = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = team,
                .start = launch_p,
                .target = foe,
                .speed = fly_d / 0.18,
                .dmg = 0,
                .dtype = .physical,
                .flags = .{},
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .ability = ra,
                .vfx_slot = 3,
                .vfx_variant = 1,
                .color = ra.color,
                .size = 36.0,
            });
        }
        if (d.f[9] <= 0) {
            d.u[5] = 4;
            d.f[9] = 1.8;
            const drag_dist = @max(0.0, dist - 95.0);
            const reel_dur = @max(0.75, drag_dist / r_reel_speed);
            d.f[5] = @max(320.0, drag_dist / reel_dur);
            clearMarkBuffAll(g, e, r_impale_mark);
            refreshMarkBuff(g, e, foe, r_drag_mark, 1.8);
            _ = c.effect.applyCc(g, e, foe, .suppress, 0.25, 1);
            if (g.w.get(foe, .mover)) |fm| c.movement.stop(fm);
            g.emit(.{ .area = .{ .p = fp, .dir = face, .radius = 110.0, .a = ra, .src = e, .variant = 4 } });
            const team = c.teamOf(g, e);
            if (g.fields.spawnTether(e, foe, team, pos, 0, 3.0, 0, .physical)) |fidx| {
                g.fields.list[fidx].slot = 3;
                g.fields.list[fidx].resolve_pull = false;
                g.fields.list[fidx].follow_owner = true;
            }
        }
        return;
    }

    if (d.u[5] == 4) {
        const fpos = c.posOf(g, foe);
        const to_u = pos.sub(fpos);
        const dist = to_u.len();
        if (g.w.get(e, .pos)) |ep| if (dist > 5.0) {
            ep.face = fpos.sub(pos).angle();
        };
        if (dist <= 95.0 or d.f[9] <= 0) {
            d.u[5] = 5;
            d.f[9] = r_grind_dur;
            const face = if (g.w.get(e, .pos)) |ep| ep.face else 0;
            const grind_p = pos.add(Vec2.fromAngle(face).mul(55.0));
            if (g.w.get(foe, .pos)) |fpos_c| fpos_c.p = grind_p;
            if (g.w.get(foe, .mover)) |fm| c.movement.stop(fm);
            _ = c.effect.applyCc(g, e, foe, .suppress, r_grind_dur + 0.1, 1);
            refreshMarkBuff(g, e, foe, r_drag_mark, r_grind_dur + 0.1);
            g.emit(.{ .area = .{ .p = grind_p, .dir = face, .radius = 160.0, .a = ra, .src = e, .variant = 1 } });
            return;
        }
        const spd = if (d.f[5] > 1.0) d.f[5] else r_reel_speed;
        const step = @min(spd * dt, @max(0.0, dist - 80.0));
        if (g.w.get(foe, .pos)) |fpos_c| {
            fpos_c.p = c.kits.clampPos(g, foe, fpos.add(to_u.norm().mul(step)));
        }
        if (g.w.get(foe, .mover)) |fm| c.movement.stop(fm);
        _ = c.effect.applyCc(g, e, foe, .suppress, 0.20, 1);
        refreshMarkBuff(g, e, foe, r_drag_mark, 0.30);
        return;
    }

    if (d.u[5] == 5) {
        const face = if (g.w.get(e, .pos)) |ep| ep.face else 0;
        const grind_p = pos.add(Vec2.fromAngle(face).mul(55.0));
        if (g.w.get(foe, .pos)) |fpos_c| fpos_c.p = grind_p;
        if (g.w.get(foe, .mover)) |fm| c.movement.stop(fm);
        _ = c.effect.applyCc(g, e, foe, .suppress, 0.15, 1);
        if (d.f[9] <= 0) {
            d.u[5] = 0;
            d.u[6] = 0;
            d.f[9] = 0;
            d.ent[3] = .none;
            g.fields.clearSlot(g, e, 3);
            clearMarkBuffAll(g, e, r_drag_mark);
            g.hit(.{ .src = e, .dst = foe, .amount = 9999.0, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
            b.add(.{ .kind = .ms, .value = 0.50, .time = 3.0 });
            const fear_hits = c.effect.queryCircle(g, e, c.teamOf(g, e), pos, r_fear_radius, .{ .exclude = foe });
            for (fear_hits.slice()) |other| {
                _ = c.effect.applyCc(g, e, other, .fear, r_fear_dur, 1);
            }
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = r_fear_radius, .a = ra, .src = e, .variant = 2 } });
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    const d = c.dynConst(ctx.h);
    switch (ctx.slot) {
        0 => if (dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.25)) } });
            return true;
        },
        1 => {
            if (d.u[0] == 0 and dist <= w_range * 0.95) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
                return true;
            } else if (d.u[0] == 1 and dist > w_range + 150) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
                return true;
            }
        },
        2 => if (dist <= 450.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (d.u[5] == 0 and dist <= r_range * 0.85 and ehp.hp < ehp.max * 0.45) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(ctx.vel.mul(0.2)) } });
            return true;
        } else if (d.u[5] == 2 and ehp.hp <= ehp.max * r_thresh[c.rankIdx(d.u[2], 3)]) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

const testing = c.std.testing;

test "urgot P: ability hit marks target for missing-HP bonus magic damage on basic attack" {
    const g = try c.testDuel(.urgot);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();

    // Cast Q to mark foe (windup 0.20s + delay 0.45s = 0.65s)
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.72);
    try testing.expect(isMarked(&h.kit.dyn, foe));

    // Damaged target takes amplified passive magic bonus on basic attack
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max * 0.4;
    const hp_before = fhp.hp;
    const mod = modifyBasicAttack(g, p, h, foe);
    try testing.expect(mod.magic_bonus > 70);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    try testing.expect(fhp.hp < hp_before);
}

test "urgot Q: delayed AoE physical damage and brief slow with telegraph_ring" {
    const g = try c.testDuel(.urgot);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.30);
    var saw_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == q_radius) {
        saw_ring = true;
    };
    try testing.expect(saw_ring);

    // Windup (0.20s) + delay (0.45s) = 0.65s; slow lasts 0.25s (expires around 0.90s)
    c.runSim(g, 0.42);
    try testing.expect(g.w.get(foe, .health).?.hp < hp0 - 50);
    try testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "urgot W: toggle rapid fire, self-slow 25%, priority on marked hero, and cancels Q lock" {
    const g = try c.testDuel(.urgot);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    const ms_base = g.w.get(p, .stats).?.ms;

    // Q into immediate W cancels Q's post-cast recover lock
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.24);
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.10);
    try testing.expectEqual(@as(u8, 1), h.kit.dyn.u[0]);
    try testing.expectApproxEqAbs(ms_base * 0.75, g.w.get(p, .stats).?.ms, 1.0);

    const hp_before = g.w.get(foe, .health).?.hp;
    c.runSim(g, 0.8);
    try testing.expect(g.w.get(foe, .health).?.hp < hp_before - 200);

    // Toggle W off (rank 5 W has 0s CD)
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.05);
    try testing.expectEqual(@as(u8, 0), h.kit.dyn.u[0]);
    try testing.expectApproxEqAbs(ms_base, g.w.get(p, .stats).?.ms, 1.0);
}

test "urgot E: windup shield, dash, stop on enemy hero, stun and fling behind" {
    const g = try c.testDuel(.urgot);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.20);
    try testing.expect(g.w.get(p, .health).?.shield > 150);
    c.runSim(g, 0.75);
    try testing.expect(g.w.get(foe, .health).?.hp < hp0 - 50);
    try testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    // Enemy flung behind Urgot (x < Urgot's x)
    try testing.expect(g.w.get(foe, .pos).?.p.x < g.w.get(p, .pos).?.p.x);
}

test "urgot R: drill impales hero, reels in with tether, executes below threshold, fears nearby, and grants 50% MS" {
    const g = try c.testDuel(.urgot);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 7200, .y = 7000 });
    g.teleport(foe2, .{ .x = 6250, .y = 7000 });
    g.tick();
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max * 0.30;
    const ms_base = g.w.get(p, .stats).?.ms;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7200, .y = 7000 } } });
    c.runSim(g, 1.35);
    var saw_tether = false;
    for (g.fields.list) |f| if (f.kind == .tether and f.owner.eql(p) and f.slot == 3 and !f.resolve_pull) {
        saw_tether = true;
    };
    try testing.expect(saw_tether);

    c.runSim(g, 1.35);
    try testing.expect(!g.w.get(foe, .unit).?.alive);
    try testing.expect(g.w.get(foe2, .buffs).?.has(.fear));
    try testing.expect(g.w.get(p, .buffs).?.has(.ms));
    try testing.expect(g.w.get(p, .stats).?.ms > ms_base * 1.4);
}

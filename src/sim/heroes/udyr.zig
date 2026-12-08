//! Udyr (乌迪尔 / The Spirit Walker) — clean-room hero kit from docs/wiki/udyr.md.
const c = @import("common.zig");
const style = @import("../../style.zig");

const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const dt = c.dt;

const gcd_time: f32 = 1.5;
const awaken_window: f32 = 5.0;
const empower_dur: f32 = 4.0;
const passive_as: f32 = 0.30;

const q_as = [5]f32{ 0.20, 0.35, 0.50, 0.65, 0.80 };
const q_flat = [5]f32{ 5.0, 15.0, 25.0, 35.0, 45.0 };
const q_pct = [5]f32{ 0.03, 0.0425, 0.055, 0.0675, 0.08 };
const q_chain_range: f32 = 450.0;

const w_mana = [5]f32{ 40.0, 35.0, 31.0, 26.0, 21.0 };
const w_shield = [5]f32{ 45.0, 70.0, 95.0, 120.0, 145.0 };
const w_lifesteal = [5]f32{ 0.15, 0.1625, 0.175, 0.1875, 0.20 };

const e_ms = [5]f32{ 0.25, 0.325, 0.40, 0.475, 0.55 };
const e_stun_dur: f32 = 0.75;
const e_stun_icd: f32 = 5.0;

const r_mana = [3]f32{ 40.0, 30.0, 21.0 };
const r_dmg = [3]f32{ 10.0, 30.0, 50.0 };
const r_slow = [3]f32{ 0.15, 0.225, 0.30 };
const r_aura_radius: f32 = 370.0;
const r_chase_range: f32 = 1300.0;
const r_storm_speed: f32 = 280.0;

// DynState layout:
// u[0]: active stance (0=none, 1=Q, 2=W, 3=E, 4=R)
// u[1]: empowered basic attacks left (0..2)
// u[2]: awakened used in current 5s stance window (0/1)
// u[3]: R rank snapshot (1..3)
// u[4]: current stance is awakened (0/1)
// f[0]: awaken recast window timer (5s)
// f[1]: empowered stance duration (4s)
// f[2]: R normal storm timer (4s)
// f[3]: R normal storm tick accumulator (0.5s)
// f[4]: R awakened glacial storm timer (4s)
// f[5]: R awakened glacial storm tick accumulator (0.5s)
// f[6..9]: E stun per-target immunity timers for ent[0..3]
// pt[0]: R awakened glacial storm world position

pub const def: c.data.HeroDef = .{
    .name = "乌迪尔",
    .title = "灵兽行者",
    .role = "近战 · 战士 / 坦克",
    .lore = "四灵共鸣于一身，随战局自在切换兽爪、铁龟、烈蹄与风雪。",
    .passive = .{ "灵龟连接", "无大招，四姿态共享 1.5 秒全局冷却；5 秒内可再次激活当前姿态触发觉醒效果；施法后强化下 2 次普攻" },
    .base = .{ .hp = 660, .mp = 270, .hp_regen = 1.7, .mp_regen = 1.5, .ad = 64, .armor = 34, .mr = 32, .attack_speed = 0.66, .ms = 350, .range = 150 },
    .per = .{ .hp = 106, .mp = 50, .hp_regen = 0.16, .mp_regen = 0.14, .ad = 4.0, .armor = 4.5, .mr = 2.0, .as_pct = 0.03 },
    .projectile_speed = 0,
    .abilities = .{
        .{ .style = .arc_slash, .windup = 0.12, .recover = 0.08, .name = "野兽之爪", .desc = "进入爪姿态获得高额攻速，下 2 次普攻附带百分比最大生命物理伤；觉醒触发闪电链", .kind = .special, .cd = 6, .mana = 20, .range = 450, .dtype = .physical },
        .{ .style = .buff_shield, .windup = 0.10, .recover = 0.08, .name = "铁龟", .desc = "进入龟姿态获护盾，下 2 次普攻获生命偷取与治疗；觉醒叠加护盾并额外回复", .kind = .special, .cd = 6, .mana = 40, .dtype = .magic },
        .{ .style = .dash_strike, .windup = 0.08, .recover = 0.06, .name = "烈焰之蹄", .desc = "进入火姿态获移速与无视碰撞，普攻眩晕目标 0.75 秒；觉醒期间免疫控制", .kind = .special, .cd = 6, .mana = 40, .dtype = .physical },
        .{ .style = .zone_magic, .windup = 0.12, .recover = 0.08, .name = "风之优雅", .desc = "进入风暴姿态环绕减速与魔伤；觉醒召唤追踪敌人的冰川风暴", .kind = .special, .cd = 6, .mana = 40, .range = 1300, .radius = 370, .ap = 0.175, .dtype = .magic },
    },
    .visual_base = .brawl,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .boots, .trinity_force, .steelcaps, .jaksho, .steraks_gage, .spirit_visage, .thornmail },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 20.0,
        1, 2 => w_mana[c.rankIdx(h.rank[slot], 5)],
        3 => r_mana[c.rankIdx(h.rank[3], 3)],
        else => 0,
    };
}

pub fn ghost(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[0] == 3 and d.f[1] > 0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    const d = c.dynConst(h);
    return d.u[1] > 0 and d.f[1] > 0;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[1] > 0 and d.f[1] > 0) s.as_pct += passive_as;
    if (d.u[0] == 1 and d.f[1] > 0) {
        s.as_pct += q_as[c.rankIdx(h.rank[0], 5)];
        if (d.u[4] == 1) s.as_pct += 0.30;
    }
    if (d.u[0] == 2 and d.u[1] > 0 and d.f[1] > 0) {
        s.lifesteal += w_lifesteal[c.rankIdx(h.rank[1], 5)];
    }
}

pub fn onIncomingCc(h: *const c.comp.Hero, cc: c.data.Cc) bool {
    _ = cc;
    const d = c.dynConst(h);
    return d.u[0] == 3 and d.u[4] == 1 and d.f[1] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[1] == 0 or d.f[1] <= 0) {
        if (d.u[0] == 3 and d.f[1] > 0) {
            return .{ .hit_style = .dash_strike, .vfx_slot = 2, .vfx_variant = d.u[4] };
        }
        return .{};
    }
    if (d.u[0] == 1) {
        const st = g.w.get(e, .stats) orelse return .{};
        const base = c.data.hero(h.kind).base;
        var base_with_lvl = base;
        base_with_lvl.addScaled(c.data.hero(h.kind).per, @floatFromInt(h.level - 1));
        const bonus_ad = @max(0.0, st.ad - base_with_lvl.ad);
        const qi = c.rankIdx(h.rank[0], 5);
        const target_max_hp: f32 = if (g.w.get(target, .health)) |hp| hp.max else 0;
        const tu = g.w.get(target, .unit);
        const pct_dmg = if (tu != null and !tu.?.kind.structure()) target_max_hp * q_pct[qi] else 0;
        return .{
            .extra_phys = q_flat[qi] + 0.25 * bonus_ad + pct_dmg,
            .hit_style = .arc_slash,
            .instant = true,
            .vfx_slot = 0,
            .vfx_variant = d.u[4],
        };
    }
    if (d.u[0] == 2) {
        return .{ .hit_style = .buff_shield, .vfx_slot = 1, .vfx_variant = d.u[4] };
    }
    if (d.u[0] == 3) {
        return .{ .hit_style = .dash_strike, .vfx_slot = 2, .vfx_variant = d.u[4] };
    }
    if (d.u[0] == 4) {
        return .{ .hit_style = .zone_magic, .vfx_slot = 3, .vfx_variant = d.u[4] };
    }
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const tu = g.w.get(target, .unit);

    // E stance stun (independent of empowered attack count, per-target 5s ICD)
    if (d.u[0] == 3 and d.f[1] > 0 and tu != null and !tu.?.kind.structure()) {
        if (canStunTarget(d, target)) {
            if (c.effect.applyCc(g, e, target, .stun, e_stun_dur, 1)) {
                recordStunTarget(d, target);
                const epos = c.posOf(g, e);
                const tpos = c.posOf(g, target);
                g.emit(.{ .area = .{
                    .p = tpos,
                    .dir = tpos.sub(epos).angle(),
                    .radius = 160.0,
                    .a = &c.data.hero(h.kind).abilities[2],
                    .src = e,
                    .variant = d.u[4],
                } });
            }
        }
    }

    if (d.u[1] == 0 or d.f[1] <= 0) return;

    // Q awakened lightning chain
    if (d.u[0] == 1 and d.u[4] == 1) {
        fireLightningChain(g, e, h, st, target);
    }

    // W empowered heal
    if (d.u[0] == 2) {
        const wr: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[1]));
        const mult: f32 = if (d.u[4] == 1) 2.0 else 1.0;
        const heal_amt = (10.0 + 5.0 * wr + 0.15 * st.ap + st.hp * 0.015) * mult;
        _ = c.effect.healUnit(g, e, e, heal_amt);
        const pos = c.posOf(g, e);
        const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
        g.emit(.{ .area = .{
            .p = pos,
            .dir = face,
            .radius = 130.0,
            .a = &c.data.hero(h.kind).abilities[1],
            .src = e,
            .variant = if (d.u[4] == 1) @as(u8, 2) else 1,
        } });
    }

    d.u[1] -= 1;
    if (d.u[1] == 0) {
        if (d.u[0] == 1 and d.u[4] == 1) d.u[4] = 0;
    }
}

fn fireLightningChain(g: *Game, e: Entity, h: *const c.comp.Hero, st: c.data.Stats, primary: Entity) void {
    const epos = c.posOf(g, e);
    const tpos = c.posOf(g, primary);
    const rank: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[0]));
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), tpos, q_chain_range, .{});
    const isolated = hits.len <= 1;
    const base_chain = 30.0 + 15.0 * rank + 0.45 * st.ap;

    g.fx(tpos, .{ .kind = .sky_bolt, .dur = 0.26, .radius = 75.0, .color = style.vfx_pal.ice });
    if (tpos.dist(epos) > 220.0) {
        g.fx(epos, .{ .kind = .arc_bolt, .radius = 12.0, .to = tpos, .dur = 0.22, .up = 1.2, .inner = 1.0, .color = style.vfx_pal.ice });
    }

    var prev_p = tpos;
    var count: u8 = 0;
    for (hits.slice()) |dst| {
        if (count >= 4) break;
        const dhp = g.w.get(dst, .health) orelse continue;
        const dp = c.posOf(g, dst);
        if (!dst.eql(primary) and dp.dist(prev_p) > 20.0) {
            g.fx(prev_p, .{ .kind = .arc_bolt, .radius = 12.0, .to = dp, .dur = 0.25, .up = 1.05, .inner = 1.0, .color = style.vfx_pal.ice });
            prev_p = dp;
        }
        const pct = dhp.max * (0.03 + 0.008 * rank);
        const amt = (base_chain + pct) * (if (isolated) @as(f32, 1.45) else 1.0);
        g.hit(.{ .src = e, .dst = dst, .amount = amt, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .arc_slash, .variant = 1 });
        count += 1;
    }
}

fn canStunTarget(d: *const c.kits.DynState, target: Entity) bool {
    for (0..4) |i| {
        if (d.ent[i].eql(target) and d.f[6 + i] > 0) return false;
    }
    return true;
}

fn recordStunTarget(d: *c.kits.DynState, target: Entity) void {
    var slot: usize = 0;
    var min_t: f32 = 1e9;
    for (0..4) |i| {
        if (d.ent[i].eql(target)) {
            d.f[6 + i] = e_stun_icd;
            return;
        }
        if (d.f[6 + i] <= 0) {
            d.ent[i] = target;
            d.f[6 + i] = e_stun_icd;
            return;
        }
        if (d.f[6 + i] < min_t) {
            min_t = d.f[6 + i];
            slot = i;
        }
    }
    d.ent[slot] = target;
    d.f[6 + slot] = e_stun_icd;
}

fn shieldUnitWithSrc(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .dur = dur, .src = src });
    if (g.w.get(dst, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn applyGcd(h: *c.comp.Hero, used_slot: u8) void {
    for (0..4) |i| {
        if (i != @as(usize, used_slot) and h.rank[i] > 0) {
            h.cd[i] = @max(h.cd[i], gcd_time);
            h.cd_max[i] = @max(h.cd_max[i], gcd_time);
        }
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot >= 4) return false;
    const d = c.dyn(h);
    // Awaken recast: pressing the currently active stance within 5s window
    if (d.u[0] != slot + 1 or d.f[0] <= 0 or d.u[2] != 0) return false;
    if (h.cast_lock > 0) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    if (c.effect.blocksCast(b)) return false;
    const m = g.w.get(e, .mover) orelse return false;
    if (m.dash_t > 0) return false;

    const st = g.w.get(e, .stats).?.*;
    const a = &c.data.hero(h.kind).abilities[slot];
    const pos = c.posOf(g, e);
    const rank = @max(@as(u8, 1), h.rank[slot]);

    d.u[2] = 1;
    d.u[4] = 1;
    d.f[0] = 0;
    d.u[1] = 2;
    d.f[1] = empower_dur;
    h.cast_lock = a.windup + a.recover;
    h.recall = 0;
    applyGcd(h, slot);

    switch (slot) {
        0 => {},
        1 => {
            const rf: f32 = @floatFromInt(rank);
            const extra_shield = 75.0 + 25.0 * rf + 0.60 * st.ap + st.hp * 0.06;
            const heal_now = 35.0 + 15.0 * rf + 0.35 * st.ap + st.hp * 0.04;
            shieldUnitWithSrc(g, e, e, extra_shield, 4.0);
            _ = c.effect.healUnit(g, e, e, heal_now);
            b.add(.{ .kind = .regen, .value = (40.0 + 15.0 * rf + 0.30 * st.ap) / 4.0, .time = 4.0 });
        },
        2 => {
            const ei = c.rankIdx(rank, 5);
            b.add(.{ .kind = .unstoppable, .value = 1, .time = 1.5 });
            b.add(.{ .kind = .ms, .value = e_ms[ei] + 0.30, .time = 2.0, .dur = 2.0 });
        },
        3 => {
            d.u[3] = @intCast(c.rankIdx(rank, 3) + 1);
            d.f[2] = 0;
            d.f[3] = 0;
            d.pt[0] = pos;
            d.f[4] = 4.0;
            d.f[5] = 0.0;
            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), d.pt[0], r_aura_radius, 4.0, 0, 0, .magic)) |fi| {
                g.fields.list[fi].slot = 3;
            }
            pulseAwakenedStorm(g, e, h, st);
        },
        else => {},
    }
    g.emit(.{ .release = .{ .src = e, .slot = slot, .p = pos, .dir = g.w.get(e, .pos).?.face, .a = a, .variant = 1 } });
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const slot = ctx.slot;
    const d = c.dyn(h);
    const b = g.w.get(e, .buffs) orelse return;
    const rank = @max(@as(u8, 1), ctx.spell.rank);

    d.u[0] = slot + 1;
    d.u[1] = 2;
    d.u[2] = 0;
    d.u[4] = 0;
    d.f[0] = awaken_window;
    d.f[1] = empower_dur;
    applyGcd(h, slot);

    switch (slot) {
        0 => {},
        1 => {
            const wi = c.rankIdx(rank, 5);
            const sh = w_shield[wi] + 0.40 * ctx.stats.ap;
            shieldUnitWithSrc(g, e, e, sh, 4.0);
        },
        2 => {
            const ei = c.rankIdx(rank, 5);
            b.add(.{ .kind = .ms, .value = e_ms[ei], .time = 4.0, .dur = 4.0 });
        },
        3 => {
            d.u[3] = @intCast(c.rankIdx(rank, 3) + 1);
            d.f[2] = 4.0;
            d.f[3] = 0.0;
            pulseNormalStorm(g, e, h, ctx.stats);
        },
        else => {},
    }
}

fn pulseNormalStorm(g: *Game, e: Entity, h: *const c.comp.Hero, st: c.data.Stats) void {
    const d = c.dynConst(h);
    const ri = c.rankIdx(d.u[3], 3);
    const dmg = r_dmg[ri] + 0.175 * st.ap;
    const slow = r_slow[ri];
    const pos = c.posOf(g, e);
    const a = &c.data.hero(h.kind).abilities[3];
    _ = c.circleHit(g, e, pos, r_aura_radius, a, dmg, .slow, 0.6, slow, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_aura_radius, .a = a, .src = e, .variant = 0 } });
}

fn pulseAwakenedStorm(g: *Game, e: Entity, h: *const c.comp.Hero, st: c.data.Stats) void {
    const d = c.dynConst(h);
    const ri = c.rankIdx(d.u[3], 3);
    const rf: f32 = @floatFromInt(ri + 1);
    const base_dmg = 22.0 + 14.0 * rf + 0.25 * st.ap;
    const a = &c.data.hero(h.kind).abilities[3];
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), d.pt[0], r_aura_radius, .{});
    for (hits.slice()) |dst| {
        const dhp = g.w.get(dst, .health) orelse continue;
        const total = base_dmg + dhp.max * 0.02;
        g.hit(.{ .src = e, .dst = dst, .amount = total, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style, .variant = 1 });
        _ = c.effect.applyCc(g, e, dst, .slow, 0.6, 0.30);
    }
    g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = r_aura_radius, .a = a, .src = e, .variant = 1 } });
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - dt);
    if (d.f[1] > 0) {
        d.f[1] = @max(0.0, d.f[1] - dt);
        if (d.f[1] <= 0) {
            d.u[1] = 0;
            d.u[4] = 0;
        }
    }
    for (0..4) |i| {
        if (d.f[6 + i] > 0) {
            d.f[6 + i] = @max(0.0, d.f[6 + i] - dt);
            if (d.f[6 + i] <= 0) d.ent[i] = .none;
        }
    }
    const st = g.w.get(e, .stats).?.*;
    // Normal R aura
    if (d.f[2] > 0) {
        d.f[2] -= dt;
        d.f[3] += dt;
        if (d.f[3] >= 0.5) {
            d.f[3] -= 0.5;
            pulseNormalStorm(g, e, h, st);
        }
        if (d.f[2] <= 0) {
            d.f[2] = 0;
            d.f[3] = 0;
        }
    }
    // Awakened R chasing glacial storm
    if (d.f[4] > 0) {
        d.f[4] -= dt;
        var tgt = c.nearestHero(g, e, d.pt[0], r_chase_range);
        if (tgt.isNone()) tgt = c.nearestEnemy(g, e, d.pt[0], r_chase_range);
        if (!tgt.isNone()) {
            const tp = c.posOf(g, tgt);
            const delta = tp.sub(d.pt[0]);
            if (delta.len() > 10.0) {
                d.pt[0] = d.pt[0].add(delta.norm().mul(r_storm_speed * dt));
            }
        }
        for (&g.fields.list) |*fl| {
            if (fl.kind == .ground_zone and fl.owner.eql(e) and fl.slot == 3 and fl.left > 0) {
                fl.p = d.pt[0];
            }
        }
        d.f[5] += dt;
        if (d.f[5] >= 0.5) {
            d.f[5] -= 0.5;
            pulseAwakenedStorm(g, e, h, st);
        }
        if (d.f[4] <= 0) {
            d.f[4] = 0;
            d.f[5] = 0;
            g.fields.clearSlot(g, e, 3);
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = a;
    _ = tp;
    _ = vel;
    _ = ehp;
    const d = c.dynConst(h);
    const my_hp = g.w.get(e, .health) orelse return false;
    if (d.f[0] > 0 and d.u[2] == 0 and d.u[0] == slot + 1 and dist < 480) {
        g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
        return true;
    }
    switch (slot) {
        2 => if (dist > st.range + 30 and dist < 620) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        0 => if (dist < 340) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        3 => if (dist < r_aura_radius) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        1 => if (dist < 400 and my_hp.hp < my_hp.max * 0.85) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

const testing = c.std.testing;

test "udyr P: global cooldown 1.5s and 5s awaken recast" {
    const g = try c.testDuel(.udyr);
    defer g.destroy();
    const p = g.player;
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.25);
    // Other stances put on >= 1.5s GCD (minus ~0.13s elapsed after windup)
    try testing.expect(h.cd[1] > 1.0);
    try testing.expect(h.cd[2] > 1.0);
    try testing.expect(h.cd[3] > 1.0);
    // Q is active stance with 2 empowered hits and active awaken window
    try testing.expectEqual(@as(u8, 1), h.kit.dyn.u[0]);
    try testing.expectEqual(@as(u8, 2), h.kit.dyn.u[1]);
    try testing.expect(h.kit.dyn.f[0] > 4.0);
    // Pressing Q again within 5s triggers Awaken via intercept
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.05);
    try testing.expectEqual(@as(u8, 1), h.kit.dyn.u[2]);
    try testing.expectEqual(@as(u8, 1), h.kit.dyn.u[4]);
}

test "udyr Q: attack speed, empowered bonus physical dmg, and awakened lightning chain" {
    const g = try c.testDuel(.udyr);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6500, .y = 7000 });
    g.tick();
    const as_before = g.w.get(p, .stats).?.as_pct;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.25);
    try testing.expect(g.w.get(p, .stats).?.as_pct > as_before + 0.8);

    // Awaken Q and basic attack foe
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.25);
    const q_mod = modifyBasicAttack(g, p, h, foe);
    try testing.expect(q_mod.instant);
    try testing.expectEqual(@as(u8, 0), q_mod.vfx_slot);
    try testing.expectEqual(@as(u8, 1), q_mod.vfx_variant);

    g.events.clearRetainingCapacity();
    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.35);
    var saw_sky_bolt = false;
    var fq_q = g.w.query(&.{ .fx });
    while (fq_q.next()) |fr| {
        if (fr.get(.fx).kind == .sky_bolt) saw_sky_bolt = true;
    }
    try testing.expect(saw_sky_bolt);
    c.runSim(g, 0.25);
    g.command(p, .stop);
    try testing.expect(g.w.get(foe, .health).?.hp < hp_before - 100);
    var saw_q_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.src.eql(p) and ev.area.a.style == .arc_slash and ev.area.variant == 1) saw_q_area = true;
    }
    try testing.expect(saw_q_area);
}

test "udyr W: shield, lifesteal, and awakened stacked shield + heal" {
    const g = try c.testDuel(.udyr);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.5;
    const hp_low = php.hp;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.25);
    const sh1 = php.shield;
    try testing.expect(sh1 > 100);
    try testing.expect(g.w.get(p, .stats).?.lifesteal >= 0.19);

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.25);
    // Shield stacks and heals immediately
    try testing.expect(php.shield > sh1 + 100);
    try testing.expect(php.hp > hp_low + 50);
}

test "udyr E: movement speed, basic stun, and awakened CC immunity" {
    const g = try c.testDuel(.udyr);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6500, .y = 7000 });
    g.tick();
    const ms_base = g.w.get(p, .stats).?.ms;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.20);
    try testing.expect(g.w.get(p, .stats).?.ms > ms_base + 50);

    // Basic attack stuns foe and emits E area burst
    g.events.clearRetainingCapacity();
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    try testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    var saw_e_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.src.eql(p) and ev.area.a.style == .dash_strike) saw_e_area = true;
    }
    try testing.expect(saw_e_area);

    // Awaken E grants CC immunity
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.20);
    try testing.expect(g.w.get(p, .buffs).?.has(.unstoppable));
    try testing.expect(!c.effect.applyCc(g, foe, p, .stun, 1.0, 1));
    try testing.expect(!g.w.get(p, .buffs).?.has(.stun));
}

test "udyr R: storm aura damage/slow and awakened chasing glacial storm" {
    const g = try c.testDuel(.udyr);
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

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.6);
    try testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // Awaken R and move foe farther away; glacial storm chases within 1300 range with slot-3 field
    const hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.25);
    g.teleport(foe, .{ .x = 6950, .y = 7000 });
    g.tick();
    c.runSim(g, 1.8);
    try testing.expect(g.w.get(foe, .health).?.hp < hp1);
    try testing.expect(h.kit.dyn.pt[0].x > 6450);
    var saw_r_field = false;
    for (g.fields.list) |fl| {
        if (fl.kind == .ground_zone and fl.owner.eql(p) and fl.slot == 3 and fl.left > 0 and fl.p.dist(h.kit.dyn.pt[0]) < 1.0) {
            saw_r_field = true;
        }
    }
    try testing.expect(saw_r_field);
}

//! Fiddlesticks — The Ancient Fear (clean-room implementation from docs/wiki/fiddlesticks.md).
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const math = c.math;
const data = c.data;
const comp = c.comp;
const game = c.game;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const dt = c.dt;

const effigy_stand_sec: f32 = 2.0;
const effigy_sweeper_radius: f32 = 900.0;
const effigy_sweeper_dur: f32 = 6.0;

const q_range: f32 = 575.0;
const q_proj_speed: f32 = 2200.0;
const q_slow_amt: f32 = 0.90;

const w_acq_range: f32 = 650.0;
const w_tether_range: f32 = 725.0;
const w_channel_dur: f32 = 2.0;
const w_tick_interval: f32 = 0.25;
const w_total_ticks: u8 = 8;
const w_cd_refund_frac: f32 = 0.60;

const e_range: f32 = 850.0;
const e_radius: f32 = 260.0;
const e_center_radius: f32 = 120.0;
const e_windup: f32 = 0.40;
const e_cc_dur: f32 = 1.25;

const r_range: f32 = 800.0;
const r_radius: f32 = 600.0;
const r_channel_dur: f32 = 1.5;
const r_tick_interval: f32 = 0.25;
const r_total_ticks: u8 = 20;

// Buff value tags for internal `.stats` marker buffs (stats remain all-zero).
const tag_w_tether: f32 = 701.0;
const tag_w_tick: f32 = 702.0;
const tag_r_tick: f32 = 703.0;
const tag_ambush_grace: f32 = 704.0;
const tag_combat_recent: f32 = 705.0;
const tag_sweeper: u8 = 71;

// dyn.u slots (0..7):
// u[0]: stand-still tick counter
// u[1]: effigy disguise active (0/1)
// u[2]: last observed ward_charges
// u[3]: ooc unseen tick counter
// u[4]: ambush fear armed (0/1)
// u[5]: W ticks remaining (0..8)
// u[6]: R storm ticks remaining (0..20)
// u[7]: R channel active (0/1)
// dyn.ent[0]: Q homing crow projectile
// dyn.ent[1]: Q projectile target
// dyn.f[0]: Q fear duration
// dyn.f[1]: Q target already feared flag (0/1)
// dyn.f[2]: E windup telegraph pending flag (0/1)

pub const def: data.HeroDef = .{
    .name = "费德提克",
    .title = "远古恐惧",
    .role = "法师 / 打野",
    .lore = "来自符文之地深处的远古恐惧化身，披着稻草人的外壳潜伏在阴影之中，收割猎物的灵魂与惊惧。",
    .passive = .{
        "无害稻草人",
        "站立不动 2 秒伪装成稻草人雕像并进入伪装；放置饰品（6 级起）召唤扫描无人机显形周围 900 码敌人 6 秒。非战斗且不可见或伪装期间，下一伤害技能附加恐惧。",
    },
    .base = .{
        .hp = 650,
        .mp = 500,
        .hp_regen = 1.1,
        .mp_regen = 1.6,
        .ad = 55,
        .armor = 34,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 480,
    },
    .per = .{
        .hp = 110.19,
        .mp = 29,
        .hp_regen = 0.124,
        .mp_regen = 0.168,
        .ad = 2.75,
        .armor = 4.89,
        .mr = 1.35,
    },
    .projectile_speed = 1700,
    .visual_base = .soot,
    .abilities = .{
        .{
            .name = "恐惧",
            .desc = "向目标放出乌鸦，造成当前生命值百分比魔法伤害，恐惧并减速 90%；对已恐惧目标伤害翻倍。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 15,
            .cd_per = 0.5,
            .mana = 65,
            .range = q_range,
            .dtype = .magic,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "丰收祝福",
            .desc = "连接 650 码内敌人并引导至多 2 秒造成持续魔伤与治疗，末击附带已损生命伤害；完整引导返还 60% 冷却。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 60,
            .range = w_acq_range,
            .radius = w_tether_range,
            .dtype = .magic,
            .windup = 0.25,
            .recover = 0.0,
        },
        .{
            .name = "收割",
            .desc = "挥镰劈砍目标区域造成魔法伤害并减速 1.25 秒，命中区域中心的敌人将被沉默 1.25 秒。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 10,
            .cd_per = 1,
            .mana = 40,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.50,
            .range = e_range,
            .radius = e_radius,
            .dtype = .magic,
            .windup = e_windup,
            .recover = 0.1,
        },
        .{
            .name = "乌鸦风暴",
            .desc = "引导 1.5 秒后闪烁至目标位置，召唤持续 5 秒的乌鸦风暴每 0.25 秒对周围 600 码造成魔法伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 30,
            .mana = 100,
            .range = r_range,
            .radius = r_radius,
            .dtype = .magic,
            .windup = 0,
            .recover = 0,
        },
    },
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
};

const w_cds = [5]f32{ 10, 9, 8.5, 8, 8 };
const q_fear_durs = [5]f32{ 1.0, 1.25, 1.5, 1.75, 2.0 };
const q_pct_tbl = [5]f32{ 0.04, 0.045, 0.05, 0.055, 0.06 };
const q_min_tbl = [5]f32{ 40, 60, 80, 100, 120 };
const w_dps_tbl = [5]f32{ 60, 90, 120, 150, 180 };
const w_fin_base_tbl = [5]f32{ 15, 22.5, 30, 37.5, 45 };
const w_fin_missing_tbl = [5]f32{ 0.12, 0.14, 0.17, 0.19, 0.22 };
const w_hero_heal_tbl = [5]f32{ 0.25, 0.325, 0.40, 0.475, 0.55 };
const e_slow_tbl = [5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 };
const r_tick_tbl = [3]f32{ 37.5, 62.5, 87.5 };

fn findMarker(b: *const comp.Buffs, src: Entity, tag: f32) ?*const comp.Buff {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    }
    return null;
}

fn addMarker(b: *comp.Buffs, src: Entity, tag: f32, dur: f32) void {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
            x.time = dur;
            x.dur = 0;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = src });
}

fn removeMarker(b: *comp.Buffs, src: Entity, tag: f32) void {
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn clearWTetherFor(g: *Game, e: Entity, target: Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .tether and f.owner.eql(e) and f.slot == 1 and f.target.eql(target)) f.* = .{};
    }
}

fn clearWState(g: *Game, e: Entity, h: *comp.Hero) void {
    h.kit.dyn.u[5] = 0;
    if (g.w.get(e, .buffs)) |b| removeMarker(b, e, tag_w_tick);
    g.fields.clearSlot(g, e, 1);
    var q = g.w.query(&.{.buffs});
    while (q.next()) |r| removeMarker(r.get(.buffs), e, tag_w_tether);
}

fn clearRField(g: *Game, e: Entity) void {
    g.fields.clearSlot(g, e, 3);
}

fn breakDisguise(u: *comp.Unit, h: *comp.Hero, b: *comp.Buffs, e: Entity) void {
    if (h.kit.dyn.u[1] != 0) {
        h.kit.dyn.u[1] = 0;
        if (u.stealth == .camouflage) u.stealth = .none;
        if (findMarker(b, e, tag_ambush_grace)) |m| {
            if (m.time < 0.15) addMarker(b, e, tag_ambush_grace, 0.15);
        } else {
            addMarker(b, e, tag_ambush_grace, 0.15);
        }
    }
    h.kit.dyn.u[0] = 0;
}

fn fearDuration(h: *const comp.Hero) f32 {
    const r = h.rank[0];
    if (r == 0) return q_fear_durs[0];
    return q_fear_durs[c.rankIdx(r, 5)];
}

fn triggerAmbushFear(g: *Game, src: Entity, h: *comp.Hero, dst: Entity) void {
    if (h.kit.dyn.u[4] == 0) return;
    const b = g.w.get(src, .buffs) orelse return;
    addMarker(b, src, tag_ambush_grace, 0.05);
    _ = c.effect.applyCc(g, src, dst, .fear, fearDuration(h), 0.30);
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r = h.rank[slot];
    return switch (slot) {
        0 => 65,
        1 => 60 + 5 * @as(f32, @floatFromInt(r -| 1)),
        2 => 40 + 5 * @as(f32, @floatFromInt(r -| 1)),
        3 => 100,
        else => 0,
    };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    _ = cursor;
    if (slot == 1) {
        const p = c.posOf(g, e);
        return !c.nearestEnemy(g, e, p, w_acq_range).isNone();
    }
    if (slot == 0) {
        const p = c.posOf(g, e);
        return !c.nearestEnemy(g, e, p, q_range + 100).isNone();
    }
    return true;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const u = g.w.get(e, .unit) orelse return;
    const b = g.w.get(e, .buffs) orelse return;
    breakDisguise(u, h, b, e);
    if (h.kit.dyn.u[4] != 0) addMarker(b, e, tag_ambush_grace, 1.25);
    if (slot == 2) h.kit.dyn.f[2] = 1.0;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    const u = g.w.get(e, .unit) orelse return;
    const h = g.w.get(e, .hero) orelse return;
    const b = g.w.get(e, .buffs) orelse return;
    h.kit.dyn.u[1] = 0;
    if (u.stealth == .camouflage) u.stealth = .none;
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.u[3] = 0;
    h.kit.dyn.u[4] = 0;
    addMarker(b, e, tag_combat_recent, 2.0);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    _ = dealt;
    const b = g.w.get(src, .buffs) orelse return;
    addMarker(b, src, tag_combat_recent, 2.0);
    if (flags.ability and h.kit.dyn.u[4] != 0) {
        triggerAmbushFear(g, src, h, dst);
    }
    const q_proj = h.kit.dyn.ent[0];
    if (flags.ability and !q_proj.isNone() and dst.eql(h.kit.dyn.ent[1])) {
        if (g.w.get(q_proj, .proj) == null or c.posOf(g, q_proj).dist(c.posOf(g, dst)) <= q_proj_speed * dt + 2.0) {
            const fdur = h.kit.dyn.f[0];
            if (h.kit.dyn.f[1] == 0.0) _ = c.effect.applyCc(g, src, dst, .fear, fdur, 0.30);
            _ = c.effect.applyCc(g, src, dst, .slow, fdur, q_slow_amt);
            h.kit.dyn.ent[0] = .none;
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.f[0] = 0;
            h.kit.dyn.f[1] = 0;
        }
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    _ = p;
    const h = g.w.get(e, .hero) orelse return false;
    const u = g.w.get(e, .unit) orelse return false;
    const b = g.w.get(e, .buffs) orelse return false;
    breakDisguise(u, h, b, e);
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 1) {
        h.kit.dyn.channel = .{};
        clearWState(g, e, h);
    }
    return false;
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot == 1) {
        if (h.kit.dyn.u[5] > 0) {
            if (g.w.get(e, .buffs)) |b| {
                if (!c.effect.blocksCast(b)) {
                    h.kit.dyn.u[5] = 1;
                    tickWDrain(g, e, h);
                    return;
                }
            }
            clearWState(g, e, h);
        }
    } else if (slot == 3) {
        h.kit.dyn.u[7] = 0;
        const b = g.w.get(e, .buffs) orelse return;
        if (!c.effect.blocksCast(b) and g.aliveUnit(e) != null) {
            launchCrowstorm(g, e, h, cursor);
        }
    }
}

fn wTargetMult(kind: data.UnitKind) struct { dmg: f32, cap: f32, heal_idx: u8 } {
    if (kind == .hero) return .{ .dmg = 1.0, .cap = 1e9, .heal_idx = 0 };
    if (kind.wild()) return .{ .dmg = 1.35, .cap = 400.0, .heal_idx = 1 };
    return .{ .dmg = 0.50, .cap = 1e9, .heal_idx = 2 };
}

fn applyWHeal(g: *Game, e: Entity, h: *const comp.Hero, pre_mit_dmg: f32, heal_idx: u8) void {
    const ri = c.rankIdx(h.rank[1], 5);
    const ratio: f32 = switch (heal_idx) {
        0 => w_hero_heal_tbl[ri],
        1 => 0.45,
        else => 0.15,
    };
    _ = c.effect.healUnit(g, e, e, pre_mit_dmg * ratio);
}

fn tickWDrain(g: *Game, e: Entity, h: *comp.Hero) void {
    const st = g.w.get(e, .stats) orelse return;
    const pos = c.posOf(g, e);
    const ri = c.rankIdx(h.rank[1], 5);
    const tick_base = (w_dps_tbl[ri] + 0.45 * st.ap) * w_tick_interval;
    const is_final = h.kit.dyn.u[5] == 1;

    var alive_tethers: u8 = 0;
    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const tb = r.get(.buffs);
        if (findMarker(tb, e, tag_w_tether) == null) continue;
        const tu = r.get(.unit);
        const tp = r.get(.pos).p;
        if (!tu.alive or tp.dist(pos) > w_tether_range + tu.radius) {
            removeMarker(tb, e, tag_w_tether);
            clearWTetherFor(g, e, r.e);
            continue;
        }
        alive_tethers += 1;
        tu.reveal = @max(tu.reveal, 0.35);
        const mult = wTargetMult(tu.kind);
        var dmg = @min(mult.cap, tick_base * mult.dmg);
        if (is_final) {
            const hp = r.get(.health);
            const missing = @max(0.0, hp.max - hp.hp);
            const fin_raw = w_fin_base_tbl[ri] + 0.1125 * st.ap + w_fin_missing_tbl[ri] * missing;
            dmg += @min(mult.cap, fin_raw * mult.dmg);
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 160, .a = &def.abilities[1], .src = e } });
        }
        g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        applyWHeal(g, e, h, dmg, mult.heal_idx);
        if (is_final) {
            removeMarker(tb, e, tag_w_tether);
            clearWTetherFor(g, e, r.e);
        }
    }

    if (h.kit.dyn.u[5] > 0) h.kit.dyn.u[5] -= 1;
    if (is_final or alive_tethers == 0) {
        const finished = is_final or alive_tethers == 0;
        clearWState(g, e, h);
        h.kit.dyn.channel = .{};
        if (finished) h.cd[1] *= (1.0 - w_cd_refund_frac);
    } else if (g.w.get(e, .buffs)) |b| {
        addMarker(b, e, tag_w_tick, w_tick_interval);
    }
}

fn launchCrowstorm(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2) void {
    const pos = g.w.get(e, .pos) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const from = pos.p;
    const delta = cursor.sub(from);
    const len = @min(delta.len(), r_range);
    const dst = g.nav.snap(from.add(delta.norm().mul(len)));
    pos.p = dst;
    pos.prev = dst;
    if (g.w.get(e, .mover)) |m| m.moving = false;
    clearRField(g, e);
    const storm_dur = @as(f32, @floatFromInt(r_total_ticks)) * r_tick_interval;
    if (g.fields.spawnGroundZone(e, u.team, dst, r_radius, storm_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].follow_owner = true;
        g.fields.list[idx].slot = 3;
    }
    g.emit(.{ .area = .{ .p = dst, .dir = delta.angle(), .radius = r_radius, .a = &def.abilities[3], .src = e } });
    h.kit.dyn.u[6] = r_total_ticks;
    tickCrowstorm(g, e, h);
}

fn tickCrowstorm(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.u[6] == 0) return;
    const st = g.w.get(e, .stats) orelse return;
    const ri = c.rankIdx(h.rank[3], 3);
    const dmg = r_tick_tbl[ri] + 0.12 * st.ap;
    const pos = c.posOf(g, e);
    const r_def = &def.abilities[3];
    _ = c.circleHit(g, e, pos, r_radius, r_def, dmg, .none, 0, 0, .{});
    h.kit.dyn.u[6] -= 1;
    if (h.kit.dyn.u[6] > 0) {
        if (g.w.get(e, .buffs)) |b| addMarker(b, e, tag_r_tick, r_tick_interval);
    } else {
        clearRField(g, e);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const b = g.w.get(e, .buffs) orelse return;

    if (h.kit.dyn.u[4] != 0) addMarker(b, e, tag_ambush_grace, 0.25);
    breakDisguise(u, h, b, e);

    switch (ctx.slot) {
        0 => {
            // Q: Terrify — homing crow projectile -> damage, fear, 90% slow
            const ri = c.rankIdx(ctx.spell.rank, 5);
            var target = c.nearestEnemy(g, e, ctx.cursor, 240);
            if (target.isNone() or c.posOf(g, target).dist(pos) > q_range + 80) {
                target = c.nearestEnemy(g, e, pos, q_range);
            }
            if (target.isNone()) return;
            const thp = g.w.get(target, .health) orelse return;
            const tb = g.w.get(target, .buffs) orelse return;
            const already_feared = tb.has(.fear);
            const pct = q_pct_tbl[ri] + 0.0003 * ctx.stats.ap;
            const raw = @max(q_min_tbl[ri], thp.hp * pct);
            const dmg = if (already_feared) raw * 2.0 else raw;
            const fdur = q_fear_durs[ri];
            const start = pos.add(c.dirTo(pos, c.posOf(g, target)).mul(u.radius));
            const proj = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .target = target,
                .speed = q_proj_speed,
                .dmg = dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 32,
            });
            h.kit.dyn.ent[0] = proj;
            h.kit.dyn.ent[1] = target;
            h.kit.dyn.f[0] = fdur;
            h.kit.dyn.f[1] = if (already_feared) 1.0 else 0.0;
        },
        1 => {
            // W: Bountiful Harvest
            const ri = c.rankIdx(ctx.spell.rank, 5);
            h.cd[1] = w_cds[ri] * 100.0 / (100.0 + ctx.stats.haste);
            h.cd_max[1] = h.cd[1];
            clearWState(g, e, h);
            const targets = c.effect.queryCircle(g, e, u.team, pos, w_acq_range, .{});
            if (targets.len == 0) return;
            for (targets.slice()) |dst| {
                if (g.w.get(dst, .buffs)) |tb| addMarker(tb, e, tag_w_tether, w_channel_dur + 0.15);
                const tu = g.w.get(dst, .unit);
                if (tu) |tunit| tunit.reveal = @max(tunit.reveal, 0.5);
                const extra_r = if (tu) |tunit| tunit.radius else 65.0;
                if (g.fields.spawnTether(e, dst, u.team, pos, w_tether_range + extra_r, w_channel_dur + 1.0, 0, .magic)) |idx| {
                    g.fields.list[idx].follow_owner = true;
                    g.fields.list[idx].slot = 1;
                    g.fields.list[idx].resolve_pull = false;
                }
            }
            h.kit.dyn.u[5] = w_total_ticks;
            c.startChannel(h, 1, w_channel_dur, ctx.cursor, .none, false);
            addMarker(b, e, tag_w_tick, w_tick_interval);
        },
        2 => {
            // E: Reap
            const ri = c.rankIdx(ctx.spell.rank, 5);
            const delta = ctx.cursor.sub(pos);
            const clen = @min(delta.len(), e_range);
            const dir_v = delta.norm();
            const center = pos.add(dir_v.mul(clen));
            const slow_amt = e_slow_tbl[ri];
            const targets = c.effect.queryCircle(g, e, u.team, center, e_radius, .{});
            for (targets.slice()) |dst| {
                if (c.posOf(g, dst).dist(center) <= e_center_radius + (g.w.get(dst, .unit).?.radius)) {
                    _ = c.effect.applyCc(g, e, dst, .silence, e_cc_dur, 0);
                }
            }
            _ = c.strikeList(g, e, targets, ctx.spell.def, ctx.dmg, .slow, e_cc_dur, slow_amt);
            g.emit(.{ .area = .{ .p = center, .dir = dir_v.angle(), .radius = e_radius, .a = ctx.spell.def, .src = e } });
        },
        3 => {
            // R: Crowstorm — 1.5s channel then blink + storm
            h.kit.dyn.u[7] = 1;
            c.startChannel(h, 3, r_channel_dur, ctx.cursor, .none, false);
            if (h.kit.dyn.u[4] != 0) addMarker(b, e, tag_ambush_grace, r_channel_dur + 0.10);
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) {
        clearWState(g, e, h);
        clearRField(g, e);
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.u[1] = 0;
        h.kit.dyn.u[3] = 0;
        h.kit.dyn.u[4] = 0;
        h.kit.dyn.u[6] = 0;
        h.kit.dyn.u[7] = 0;
        h.kit.dyn.ent[0] = .none;
        h.kit.dyn.ent[1] = .none;
        h.kit.dyn.f[2] = 0;
        return;
    }

    const b = g.w.get(e, .buffs) orelse return;
    const hp = g.w.get(e, .health) orelse return;
    const m = g.w.get(e, .mover) orelse return;
    const at = g.w.get(e, .attack) orelse return;

    // Clear stale Q projectile tracking if blocked or target vanished
    if (!h.kit.dyn.ent[0].isNone() and g.w.get(h.kit.dyn.ent[0], .proj) == null) {
        h.kit.dyn.ent[0] = .none;
        h.kit.dyn.ent[1] = .none;
    }

    // Spawn E windup ground crescent telegraph at cursor center
    if (h.kit.dyn.f[2] != 0) {
        h.kit.dyn.f[2] = 0;
        if (h.cast.slot == 2 and h.cast.t > 0) {
            const p = c.posOf(g, e);
            const delta = h.cast.at.sub(p);
            const clen = @min(delta.len(), e_range);
            const center = p.add(delta.norm().mul(clen));
            g.fx(center, .{
                .kind = .telegraph_crescent,
                .dur = h.cast.t + dt,
                .radius = e_radius,
                .width = 160.0,
                .inner = e_center_radius,
                .dir = delta.angle(),
                .team = u.team,
                .color = style.vfx_pal.blood,
            });
        }
    }

    // Ward / Effigy placement detection -> level 6+ summons Sweeper Drone (900 radius, 6s).
    if (h.ward_charges < h.kit.dyn.u[2] and h.level >= 6) {
        _ = g.fields.spawnGroundZone(e, u.team, c.posOf(g, e), effigy_sweeper_radius, effigy_sweeper_dur, 0, 0, .magic);
        if (findSweeperSlot(g, e)) |idx| g.fields.list[idx].tag = tag_sweeper;
    }
    h.kit.dyn.u[2] = h.ward_charges;

    // Sweeper Drone reveal tick
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == tag_sweeper and f.owner.eql(e) and f.left > 0) {
            var q = g.w.query(&.{ .unit, .pos });
            while (q.next()) |r| {
                const ru = r.get(.unit);
                if (ru.alive and ru.team != u.team and r.get(.pos).p.dist(f.p) <= f.radius) {
                    ru.reveal = @max(ru.reveal, 0.25);
                }
            }
        }
    }

    // Scarecrow Effigy disguise (stand still 2.0s while out of combat / not storming)
    const acting = m.moving or m.dash_t > 0 or h.cast.slot < 4 or at.windup > 0 or h.kit.dyn.channel.active or h.kit.dyn.u[6] > 0 or findMarker(b, e, tag_combat_recent) != null or c.effect.blocksCast(b);
    const stand_target: u8 = @intCast(@min(250, @as(u32, @intFromFloat(@round(effigy_stand_sec / dt)))));
    if (acting) {
        h.kit.dyn.u[0] = 0;
        if (h.kit.dyn.u[1] != 0) {
            h.kit.dyn.u[1] = 0;
            if (u.stealth == .camouflage) u.stealth = .none;
        }
    } else {
        if (h.kit.dyn.u[0] < stand_target) h.kit.dyn.u[0] += 1;
        if (h.kit.dyn.u[0] >= stand_target) {
            h.kit.dyn.u[1] = 1;
            u.stealth = .camouflage;
        }
    }

    // Ambush Fear readiness: OOC >= 2s & unseen by enemy team, OR disguised as Effigy.
    const enemy_team: u8 = 1 - u.team;
    const ooc = (g.time - hp.last_hit >= 2.0) and (findMarker(b, e, tag_combat_recent) == null);
    const unseen = !g.seen(e, enemy_team);
    if (ooc and unseen) {
        if (h.kit.dyn.u[3] < stand_target) h.kit.dyn.u[3] += 1;
    } else {
        h.kit.dyn.u[3] = 0;
    }
    if (h.kit.dyn.u[1] != 0 or h.kit.dyn.u[3] >= stand_target) {
        h.kit.dyn.u[4] = 1;
    } else if (findMarker(b, e, tag_ambush_grace) == null) {
        h.kit.dyn.u[4] = 0;
    }

    // W channel interruption & ticks
    if (h.kit.dyn.u[5] > 0) {
        if (!h.kit.dyn.channel.active or h.kit.dyn.channel.slot != 1 or c.effect.blocksCast(b)) {
            h.kit.dyn.channel = .{};
            clearWState(g, e, h);
        } else if (findMarker(b, e, tag_w_tick) == null) {
            tickWDrain(g, e, h);
        }
    }

    // R channel interruption
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3 and c.effect.blocksCast(b)) {
        h.kit.dyn.channel = .{};
        h.kit.dyn.u[7] = 0;
    }

    // R Crowstorm ticks
    if (h.kit.dyn.u[6] > 0 and findMarker(b, e, tag_r_tick) == null) {
        tickCrowstorm(g, e, h);
    }
}

fn findSweeperSlot(g: *const Game, owner: Entity) ?usize {
    var best: ?usize = null;
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .ground_zone and f.tag == 0 and f.owner.eql(owner) and f.radius == effigy_sweeper_radius) {
            best = i;
        }
    }
    return best;
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (h.kit.dyn.channel.active) return false;
    return switch (slot) {
        3 => if (dist <= r_range + 300 and (ehp.hp < ehp.max * 0.9 or dist <= 750)) blk: {
            const aim = tp.add(vel.mul(0.3));
            g.command(e, .{ .cast = .{ .slot = 3, .at = aim } });
            break :blk true;
        } else false,
        0 => if (dist <= q_range) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            break :blk true;
        } else false,
        2 => if (dist <= e_range) blk: {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.15)) } });
            break :blk true;
        } else false,
        1 => if (dist <= w_acq_range * 0.9) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            break :blk true;
        } else false,
        else => c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp),
    };
}

test "fiddlesticks: effigy disguise, Q double damage on feared, E silence center, W drain & refund, R storm" {
    const g = try c.testDuel(.fiddlesticks);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;

    // Teleport foe close and settle tick
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    // Stand still for >2.0s to disguise as Effigy
    c.runSim(g, 2.2);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[1]);
    try std.testing.expectEqual(comp.Stealth.camouflage, g.w.get(p, .unit).?.stealth);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[4]);

    // Cast E at foe center -> spawns telegraph_crescent during 0.4s windup, then deals damage, slows, silences, and passive fears!
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.1);
    var saw_e_telegraph = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |r| if (r.get(.fx).kind == .telegraph_crescent and r.get(.fx).inner == e_center_radius) {
        saw_e_telegraph = true;
    };
    try std.testing.expect(saw_e_telegraph);
    c.runSim(g, 0.4);
    const foe_hp_after_e = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp_after_e < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.silence));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.fear));

    // Cast Q on already-feared foe -> spawns homing crow projectile and deals doubled % current HP magic damage on hit!
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.6);
    const foe_hp_after_q = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp_after_q < foe_hp_after_e);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // Hurt Fiddlesticks slightly, then channel full W (2.0s) and verify tether field + heal + 60% CD refund
    g.w.get(p, .health).?.hp -= 400;
    const p_hp_before_w = g.w.get(p, .health).?.hp;
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.4);
    var saw_w_tether = false;
    for (g.fields.list) |f| if (f.kind == .tether and f.owner.eql(p) and f.slot == 1 and !f.resolve_pull) {
        saw_w_tether = true;
    };
    try std.testing.expect(saw_w_tether);
    c.runSim(g, 2.2);
    try std.testing.expect(g.w.get(p, .health).?.hp > p_hp_before_w);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_after_q);
    try std.testing.expect(h.cd[1] < 4.0);

    // Cast R (1.5s channel -> blink + 5.0s storm ground_zone field)
    h.mp = g.w.get(p, .stats).?.mp;
    const foe_hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[7]);
    c.runSim(g, 2.0);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[7]);
    try std.testing.expect(c.posOf(g, p).dist(.{ .x = 6750, .y = 7000 }) < 100);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before_r);
    var saw_r_field = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 3) {
        saw_r_field = true;
    };
    try std.testing.expect(saw_r_field);
}

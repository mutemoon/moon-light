//! Zac (扎克) — magic/melee vanguard tank kit. Spec: docs/wiki/zac.md.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

// DynState float slots
const f_q_timer: usize = 0;
const f_e_charge_t: usize = 1;
const f_e_knockup: usize = 2;
const f_e_dmg: usize = 3;
const f_r_timer: usize = 4;
const f_r_bounce_acc: usize = 5;
const f_revive_t: usize = 6;
const f_chunk_seq: usize = 7;

// DynState u8 slots
const u_q_stage: usize = 0; // 0 = idle, 1 = Q1 bolt in flight, 2 = Q2 slam armed
const u_q_rank: usize = 1;
const u_e_state: usize = 2; // 0 = idle, 1 = charging, 2 = leaping
const u_r_bounces: usize = 3;
const u_r_rank: usize = 4;
const u_revive_active: usize = 5;
const u_prev_chunks: usize = 6;

const chunk_tag: u8 = 88;
const blob_tag: u8 = 77;
const e_charge_dur: f32 = 1.00;
const r_bounce_interval: f32 = 0.82;
const r_total_dur: f32 = 2.50;
const passive_cd: f32 = 300.0;

pub const def: c.data.HeroDef = .{
    .name = "Zac",
    .title = "扎克",
    .role = "坦克 / 战士",
    .lore = "祖安生化炼金实验诞生的魔像，可分裂重组、以弹弓般的躯体突袭战场。",
    .passive = .{ "细胞分裂", "技能命中敌人会掉落黏液碎片，拾取回复生命并减少 W 1 秒冷却；受到致命伤害时分裂为 4 个细胞体，4-8 秒后若有细胞体存活则复活。" },
    .base = .{
        .hp = 615,
        .mp = 0,
        .hp_regen = 8.0,
        .mp_regen = 0,
        .ad = 60,
        .armor = 33,
        .mr = 32,
        .attack_speed = 0.736,
        .ms = 340,
        .range = 175,
    },
    .per = .{
        .hp = 109,
        .mp = 0,
        .hp_regen = 0.8,
        .mp_regen = 0,
        .ad = 3.4,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.016,
    },
    .projectile_speed = 0,
    .resource = .none,
    .abilities = .{
        .{
            .name = "拉伸打击",
            .desc = "消耗 8% 当前生命，伸出双臂命中目标造成 60/90/120/150/180 (+30% AP) 魔法伤害与 40% 减速，并将敌人拉近。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 14.0,
            .cd_per = 1.5,
            .mana = 0,
            .dmg = 60,
            .dmg_per = 30,
            .ap = 0.30,
            .dtype = .magic,
            .range = 800,
            .radius = 55,
            .speed = 1800,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 1.0,
            .windup = 0.25,
            .recover = 0.08,
        },
        .{
            .name = "不稳定物质",
            .desc = "消耗 4% 当前生命，在周围 350 范围爆炸造成 40/50/60/70/80 (+4-8% 目标最大生命值) 魔法伤害；拾取碎片可减少 1 秒冷却。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 5.0,
            .cd_per = 0,
            .mana = 0,
            .dmg = 40,
            .dmg_per = 10,
            .dtype = .magic,
            .range = 350,
            .radius = 350,
            .windup = 0.0,
            .recover = 0.0,
        },
        .{
            .name = "弹性弹弓",
            .desc = "消耗 4% 当前生命蓄力后越墙弹射（射程 1200-1800），落地造成 60/105/150/195/240 (+80% AP) 魔法伤害并击飞 0.5-1 秒。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22.0,
            .cd_per = 3.0,
            .mana = 0,
            .dmg = 60,
            .dmg_per = 45,
            .ap = 0.80,
            .dtype = .magic,
            .range = 1800,
            .radius = 260,
            .speed = 1800,
            .cc = .knockup,
            .cc_dur = 0.8,
            .windup = 0.0,
            .recover = 0.05,
        },
        .{
            .name = "弹跳!",
            .desc = "在 2.5 秒内连续弹跳 4 次，首跳造成 120/190/260 (+40% AP) 魔法伤害并击飞，后续弹跳各造成半额伤害并减速 20%（总计 300/475/650 + 100% AP）。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120.0,
            .cd_per = 15.0,
            .mana = 0,
            .dmg = 120,
            .dmg_per = 70,
            .ap = 0.40,
            .dtype = .magic,
            .range = 300,
            .radius = 300,
            .cc = .slow,
            .cc_amt = 0.20,
            .cc_dur = 1.0,
            .windup = 0.12,
            .recover = 0.08,
        },
    },
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .ionian_boots, .sunfire_aegis, .spirit_visage, .unending_despair, .jaksho, .thornmail },
};

fn payHealthCost(g: *Game, e: Entity, frac: f32) void {
    const hp = g.w.get(e, .health) orelse return;
    if (hp.hp <= 1.0) return;
    const cost = hp.hp * frac;
    hp.hp = @max(1.0, hp.hp - cost);
}

fn spawnChunk(g: *Game, e: Entity, h: *c.comp.Hero, near_pos: Vec2) void {
    const d = c.dyn(h);
    const hp = g.w.get(e, .health) orelse return;
    d.f[f_chunk_seq] += 2.1;
    const raw_p = near_pos.add(Vec2.fromAngle(d.f[f_chunk_seq]).mul(165.0));
    const drop_p = c.kits.clampPos(g, e, g.nav.snap(raw_p));
    const heal_frac = 0.04 + 0.01 * @as(f32, @floatFromInt(h.rank[3]));
    const heal_amt = hp.max * heal_frac;
    if (g.fields.spawnPickup(e, c.teamOf(g, e), drop_p, 55.0, 8.0, heal_amt, 255, 0.0, chunk_tag)) |pidx| {
        g.fields.list[pidx].slot = 1;
        d.u[u_prev_chunks] +|= 1;
    }
}

fn triggerCellDivision(g: *Game, e: Entity, h: *c.comp.Hero) bool {
    const d = c.dyn(h);
    if (d.perm_f > 0 or d.u[u_revive_active] == 1) return false;
    const u = g.w.get(e, .unit) orelse return false;
    const hp = g.w.get(e, .health) orelse return false;
    const pos = g.w.get(e, .pos) orelse return false;
    const st = if (g.w.get(e, .stats)) |sp| sp.* else def.base;

    const revive_dur = c.effect.levelLerp(h.level, 8.0, 4.0);
    d.u[u_revive_active] = 1;
    d.f[f_revive_t] = revive_dur;
    d.perm_f = passive_cd;

    // Reset active cast/movement states
    d.u[u_q_stage] = 0;
    d.u[u_e_state] = 0;
    d.u[u_r_bounces] = 0;
    d.f[f_r_timer] = 0;
    d.channel = .{};
    g.fields.clearSlot(g, e, 0);
    g.fields.clearSlot(g, e, 2);
    if (g.w.get(e, .order)) |o| o.* = .{};
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);

    u.alive = true;
    h.respawn = 0;
    hp.hp = 1.0;
    hp.shield = 0;
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .stasis, .time = revive_dur, .src = e });
    }

    const blob_hp = @max(80.0, hp.max * 0.12);
    const angles = [4]f32{ 0.7854, 2.3562, 3.9270, 5.4978 };
    for (angles) |ang| {
        const bp = c.kits.clampPos(g, e, g.nav.snap(pos.p.add(Vec2.fromAngle(ang).mul(220.0))));
        _ = c.summon.spawn(g, .{
            .owner = e,
            .team = u.team,
            .kind = .soldier,
            .p = bp,
            .hp = blob_hp,
            .ad = 0,
            .armor = st.armor * 0.5,
            .mr = st.mr * 0.5,
            .ms = 90.0,
            .range = 0,
            .radius = 35.0,
            .ttl = revive_dur + 0.5,
            .tag = blob_tag,
        });
    }
    g.fx(pos.p, .{ .kind = .burst, .dur = 0.6, .radius = 250, .color = def.color });
    return true;
}

fn launchE(g: *Game, e: Entity, h: *c.comp.Hero, cursor: Vec2) void {
    const d = c.dyn(h);
    g.fields.clearSlot(g, e, 2);
    const frac = std.math.clamp(d.f[f_e_charge_t] / e_charge_dur, 0.25, 1.0);
    const rk = c.rankIdx(h.rank[2], 5);
    const max_range = 1200.0 + 150.0 * @as(f32, @floatFromInt(rk));
    const eff_range = max_range * (0.4 + 0.6 * frac);
    d.f[f_e_knockup] = 0.5 + 0.5 * frac;
    const st = if (g.w.get(e, .stats)) |sp| sp.* else def.base;
    d.f[f_e_dmg] = 60.0 + 45.0 * @as(f32, @floatFromInt(rk)) + 0.80 * st.ap;

    if (c.effect.dashUnit(g, e, .{
        .cursor = cursor,
        .range = eff_range,
        .speed = 1800.0,
        .slot = 255,
        .wall_mode = .cross_if_landable,
        .arc_h = 4.2,
    })) {
        d.u[u_e_state] = 2;
        if (g.w.get(e, .mover)) |m| {
            const start = c.posOf(g, e);
            const end = start.add(m.dash_vel.mul(m.dash_t));
            g.fx(end, .{ .kind = .telegraph_ring, .dur = @max(m.dash_t, 0.15), .radius = 260.0, .team = c.teamOf(g, e), .color = def.abilities[2].color });
        }
    } else {
        d.u[u_e_state] = 0;
    }
}

fn doBounce(g: *Game, e: Entity, h: *c.comp.Hero, is_first: bool) void {
    const d = c.dyn(h);
    const a = &def.abilities[3];
    const rk = c.rankIdx(d.u[u_r_rank], 3);
    const st = if (g.w.get(e, .stats)) |sp| sp.* else def.base;
    const full_dmg = 120.0 + 70.0 * @as(f32, @floatFromInt(rk)) + 0.40 * st.ap;
    const dmg = if (is_first) full_dmg else full_dmg * 0.5;
    const my_pos = c.posOf(g, e);

    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), my_pos, a.radius, .{});
    var hit_any = false;
    for (targets.slice()) |tgt| {
        hit_any = true;
        g.hit(.{
            .src = e,
            .dst = tgt,
            .amount = dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = a.style,
        });
        if (is_first) {
            _ = c.effect.applyCc(g, e, tgt, .knockup, 0.6, 0);
            c.effect.displaceUnit(g, tgt, my_pos, 150.0);
        } else {
            _ = c.effect.applyCc(g, e, tgt, .slow, 1.0, 0.20);
        }
    }
    if (hit_any) spawnChunk(g, e, h, my_pos);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0.0;
    g.emit(.{ .area = .{ .p = my_pos, .dir = face, .radius = a.radius, .a = a, .src = e, .variant = if (is_first) 1 else 2 } });
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    _ = h;
    _ = slot;
    return 0;
}

pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    _ = h;
    return slot == 1;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    const d = c.dynConst(h);
    if (d.u[u_revive_active] == 1) return false;
    if (d.u[u_e_state] > 0 and slot != 1) return false;
    if (d.f[f_r_timer] > 0 and slot != 1) return false;
    return true;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[f_r_timer] > 0) {
        s.ms += 110.0;
    }
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    const d = c.dynConst(h);
    return if (d.u[u_q_stage] == 2 and d.f[f_q_timer] > 0) 125.0 else 0.0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    const d = c.dynConst(h);
    return d.u[u_q_stage] == 2 and d.f[f_q_timer] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[u_q_stage] != 2 or d.f[f_q_timer] <= 0) return .{};

    const rk = c.rankIdx(d.u[u_q_rank], 5);
    const st = if (g.w.get(e, .stats)) |sp| sp.* else def.base;
    const slam_dmg = 60.0 + 30.0 * @as(f32, @floatFromInt(rk)) + 0.30 * st.ap;

    const my_pos = c.posOf(g, e);
    const t1 = d.ent[0];
    g.fields.clearSlot(g, e, 0);
    if (!t1.isNone() and !t1.eql(target) and g.aliveUnit(t1) != null) {
        const p1 = c.posOf(g, t1);
        const p2 = c.posOf(g, target);
        if (p1.dist(p2) <= 1000.0) {
            const mid = p1.add(p2).mul(0.5);
            for ([_]Entity{ t1, target }) |yt| {
                if (g.fields.spawnTether(e, yt, c.teamOf(g, e), my_pos, 1000.0, 0.28, 0, .magic)) |ti| {
                    g.fields.list[ti].slot = 0;
                    g.fields.list[ti].follow_owner = true;
                    g.fields.list[ti].resolve_pull = false;
                }
            }
            c.effect.displaceUnit(g, t1, mid, -180.0);
            c.effect.displaceUnit(g, target, mid, -180.0);
            _ = c.effect.applyCc(g, e, t1, .knockup, 0.5, 0);
            _ = c.effect.applyCc(g, e, target, .knockup, 0.5, 0);
            g.hit(.{ .src = e, .dst = t1, .amount = slam_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
            g.emit(.{ .area = .{ .p = mid, .dir = p2.sub(p1).angle(), .radius = 180.0, .a = &def.abilities[0], .src = e, .variant = 2 } });
        }
    } else if (!target.isNone()) {
        if (g.fields.spawnTether(e, target, c.teamOf(g, e), my_pos, 1000.0, 0.22, 0, .magic)) |ti| {
            g.fields.list[ti].slot = 0;
            g.fields.list[ti].follow_owner = true;
            g.fields.list[ti].resolve_pull = false;
        }
        c.effect.displaceUnit(g, target, my_pos, -180.0);
        _ = c.effect.applyCc(g, e, target, .slow, 1.0, 0.40);
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(my_pos, tp).angle(), .radius = 140.0, .a = &def.abilities[0], .src = e, .variant = 2 } });
    }

    spawnChunk(g, e, h, c.posOf(g, target));
    d.u[u_q_stage] = 0;
    d.f[f_q_timer] = 0;
    d.ent[0] = .none;

    return .{
        .magic_bonus = slam_dmg,
        .hit_style = .zone_magic,
    };
}

pub fn blocksDamage(g: *const Game, dst: Entity, h: *const c.comp.Hero, src: Entity) bool {
    _ = g;
    _ = dst;
    _ = src;
    return c.dynConst(h).u[u_revive_active] == 1;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).u[u_revive_active] == 1;
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = max_hp;
    _ = dealt;
    _ = dtype;
    const hp = g.w.get(e, .health) orelse return;
    if (hp.hp <= 0) {
        _ = triggerCellDivision(g, e, h);
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    if (triggerCellDivision(g, e, h)) {
        h.deaths -|= 1;
    }
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[u_e_state] == 1) {
        d.channel.cursor = p;
        d.pt[1] = p;
        if (g.w.get(e, .pos)) |ps| {
            const ang = c.dirTo(ps.p, p).angle();
            ps.face = ang;
            const anchor = ps.p.add(Vec2.fromAngle(ang).mul(130.0));
            for (&g.fields.list) |*f| {
                if (f.kind == .tether and f.owner.eql(e) and f.slot == 2) {
                    f.p2 = anchor;
                }
            }
        }
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot == 2 and c.dyn(h).u[u_e_state] == 1) {
        launchE(g, e, h, cursor);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const rk = c.rankIdx(ctx.spell.rank, 5);
    const my_pos = c.posOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => {
            // Q: Stretching Strikes — pay 8% current HP, launch elastic arm
            payHealthCost(ctx.g, ctx.e, 0.08);
            const q_dmg = 60.0 + 30.0 * @as(f32, @floatFromInt(rk)) + 0.30 * ctx.stats.ap;
            const proj = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, q_dmg, 1800.0, 800.0, 55.0, false);
            d.u[u_q_stage] = 1;
            d.u[u_q_rank] = @max(1, ctx.spell.rank);
            d.f[f_q_timer] = 0.6;
            d.ent[1] = proj;
            d.pt[0] = my_pos;
        },
        1 => {
            // W: Unstable Matter — pay 4% current HP, AoE base + 4-8% target max HP magic damage
            payHealthCost(ctx.g, ctx.e, 0.04);
            const base_w = 40.0 + 10.0 * @as(f32, @floatFromInt(rk));
            const pct_w = 0.04 + 0.01 * @as(f32, @floatFromInt(rk));
            const hits = c.effect.queryCircle(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), my_pos, 350.0, .{});
            var hit_any = false;
            for (hits.slice()) |tgt| {
                hit_any = true;
                const tmax = if (ctx.g.w.get(tgt, .health)) |thp| thp.max else 0.0;
                ctx.g.hit(.{
                    .src = ctx.e,
                    .dst = tgt,
                    .amount = base_w + pct_w * tmax,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .style = ctx.spell.def.style,
                });
            }
            if (hit_any) spawnChunk(ctx.g, ctx.e, ctx.h, my_pos);
            const face = if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face else 0.0;
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = face, .radius = 350.0, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            // E: Elastic Slingshot — pay 4% current HP, plant twin fists & pull back, then leap across walls
            payHealthCost(ctx.g, ctx.e, 0.04);
            d.u[u_e_state] = 1;
            d.f[f_e_charge_t] = 0;
            d.pt[1] = ctx.cursor;
            if (ctx.g.w.get(ctx.e, .order)) |o| o.* = .{};
            if (ctx.g.w.get(ctx.e, .mover)) |m| c.movement.stop(m);
            const face = c.dirTo(my_pos, ctx.cursor).angle();
            if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face = face;
            const anchor = my_pos.add(Vec2.fromAngle(face).mul(130.0));
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            if (ctx.g.fields.spawnTether(ctx.e, .none, c.teamOf(ctx.g, ctx.e), my_pos, 1200.0, e_charge_dur + 0.1, 0, .magic)) |ti| {
                ctx.g.fields.list[ti].slot = 2;
                ctx.g.fields.list[ti].p2 = anchor;
                ctx.g.fields.list[ti].static_target = true;
                ctx.g.fields.list[ti].follow_owner = true;
                ctx.g.fields.list[ti].resolve_pull = false;
            }
            c.startChannel(ctx.h, 2, e_charge_dur, ctx.cursor, .none, false);
        },
        3 => {
            // R: Let's Bounce! — unstoppable 4 bounces over 2.5s
            d.u[u_r_rank] = @max(1, ctx.spell.rank);
            d.f[f_r_timer] = r_total_dur;
            d.f[f_r_bounce_acc] = 0;
            d.u[u_r_bounces] = 3;
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .unstoppable, .time = r_total_dur, .src = ctx.e });
            }
            doBounce(ctx.g, ctx.e, ctx.h, true);
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);

    // Track collected vs naturally expired goo chunks for exact 1s W cooldown refund
    var cur_total: u8 = 0;
    var cur_unexpired: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .pickup and f.owner.eql(e) and f.tag == chunk_tag) {
            cur_total +|= 1;
            if (f.left > 0.25) cur_unexpired +|= 1;
        }
    }
    if (d.u[u_prev_chunks] > cur_total) {
        const picked = d.u[u_prev_chunks] - cur_total;
        h.cd[1] = @max(0.0, h.cd[1] - @as(f32, @floatFromInt(picked)) * 1.0);
    }
    d.u[u_prev_chunks] = cur_unexpired;

    // Passive: Cell Division active revive handling
    if (d.u[u_revive_active] == 1) {
        d.f[f_revive_t] -= c.dt;
        const pos = g.w.get(e, .pos) orelse return;
        var sq = g.w.query(&.{ .summon, .unit, .order });
        while (sq.next()) |sr| {
            const s = sr.get(.summon);
            if (!sr.get(.unit).alive or !s.owner.eql(e) or s.tag != blob_tag) continue;
            sr.get(.order).* = .{ .kind = .move, .point = pos.p };
        }
        const alive_blobs = c.summon.countOwned(g, e, blob_tag);
        if (alive_blobs == 0) {
            d.u[u_revive_active] = 0;
            d.f[f_revive_t] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.stasis);
            const killer: Entity = if (g.w.get(e, .health)) |hp| hp.last_src else .none;
            const hp_max = if (g.w.get(e, .health)) |hp| hp.max else 1000.0;
            g.hit(.{ .src = killer, .dst = e, .amount = hp_max * 10.0, .dtype = .true_damage, .flags = .{ .proc = true } });
        } else if (d.f[f_revive_t] <= 0) {
            d.u[u_revive_active] = 0;
            d.f[f_revive_t] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.stasis);
            if (g.w.get(e, .health)) |hp| {
                hp.hp = @min(hp.max, hp.max * (0.125 * @as(f32, @floatFromInt(alive_blobs))));
            }
            c.summon.killOldest(g, e, blob_tag, 0);
            g.fx(pos.p, .{ .kind = .burst, .dur = 0.5, .radius = 220, .color = def.color });
        }
        return;
    } else if (d.perm_f > 0) {
        d.perm_f = @max(0.0, d.perm_f - c.dt);
    }

    // Q1 bolt tracking & Q2 empowered slam window
    if (d.u[u_q_stage] == 1) {
        d.f[f_q_timer] -= c.dt;
        if (!d.ent[1].isNone()) {
            if (g.w.get(d.ent[1], .pos)) |ppos| {
                d.pt[0] = ppos.p;
            } else {
                const hit_tgt = c.nearestEnemy(g, e, d.pt[0], 130.0);
                if (!hit_tgt.isNone()) {
                    const hit_ok = if (g.w.get(hit_tgt, .health)) |thp|
                        thp.last_src.eql(e) and thp.last_hit >= g.time - 0.12
                    else
                        false;
                    if (hit_ok) {
                        d.u[u_q_stage] = 2;
                        d.f[f_q_timer] = 3.5;
                        d.ent[0] = hit_tgt;
                        const my_pos = c.posOf(g, e);
                        const tp = c.posOf(g, hit_tgt);
                        g.fields.clearSlot(g, e, 0);
                        if (g.fields.spawnTether(e, hit_tgt, c.teamOf(g, e), my_pos, 1000.0, 3.5, 0, .magic)) |ti| {
                            g.fields.list[ti].slot = 0;
                            g.fields.list[ti].follow_owner = true;
                            g.fields.list[ti].resolve_pull = false;
                        }
                        c.effect.displaceUnit(g, hit_tgt, my_pos, -100.0);
                        spawnChunk(g, e, h, tp);
                        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(my_pos, tp).angle(), .radius = 110.0, .a = &def.abilities[0], .src = e, .variant = 1 } });
                    } else {
                        d.u[u_q_stage] = 0;
                    }
                } else {
                    d.u[u_q_stage] = 0;
                }
                d.ent[1] = .none;
            }
        } else if (d.f[f_q_timer] <= 0) {
            d.u[u_q_stage] = 0;
        }
    } else if (d.u[u_q_stage] == 2) {
        d.f[f_q_timer] -= c.dt;
        if (d.f[f_q_timer] <= 0 or d.ent[0].isNone() or g.aliveUnit(d.ent[0]) == null) {
            d.u[u_q_stage] = 0;
            d.f[f_q_timer] = 0;
            d.ent[0] = .none;
            g.fields.clearSlot(g, e, 0);
        }
    }

    // E charge & leap landing
    if (d.u[u_e_state] == 1) {
        if (!d.channel.active) {
            // Interrupted by CC
            d.u[u_e_state] = 0;
            d.f[f_e_charge_t] = 0;
            g.fields.clearSlot(g, e, 2);
        } else {
            d.f[f_e_charge_t] += c.dt;
        }
    } else if (d.u[u_e_state] == 2) {
        const dash_left = if (g.w.get(e, .mover)) |m| m.dash_t else 0.0;
        if (dash_left <= 0) {
            d.u[u_e_state] = 0;
            const my_pos = c.posOf(g, e);
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0.0;
            const a = &def.abilities[2];
            const hit_n = c.circleHit(g, e, my_pos, 260.0, a, d.f[f_e_dmg], .knockup, d.f[f_e_knockup], 0, .{});
            if (hit_n > 0) spawnChunk(g, e, h, my_pos);
            g.emit(.{ .area = .{ .p = my_pos, .dir = face, .radius = 260.0, .a = a, .src = e } });
        }
    }

    // R multi-bounce loop
    if (d.f[f_r_timer] > 0) {
        d.f[f_r_timer] -= c.dt;
        d.f[f_r_bounce_acc] += c.dt;
        while (d.u[u_r_bounces] > 0 and d.f[f_r_bounce_acc] >= r_bounce_interval) {
            d.f[f_r_bounce_acc] -= r_bounce_interval;
            d.u[u_r_bounces] -= 1;
            doBounce(g, e, h, false);
        }
        if (d.f[f_r_timer] <= 0) {
            d.f[f_r_timer] = 0;
            d.u[u_r_bounces] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.unstoppable);
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = h;
    _ = st;
    _ = ehp;
    switch (slot) {
        2 => if (dist > 320 and dist <= 1350) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        3 => if (dist <= a.radius * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        0 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        1 => if (dist <= a.radius * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "zac P/Q/W/E/R mechanics" {
    const g = try c.testDuel(.zac);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    const php = g.w.get(p, .health).?;
    php.hp = php.max;
    g.w.get(foe, .health).?.hp = g.w.get(foe, .health).?.max;

    // Static creep dummy without .mover
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6560, .y = 7000 }, .prev = .{ .x = 6560, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 40 },
        .health = c.comp.Health{ .hp = 3000, .max = 3000 },
        .stats = c.data.Stats{ .hp = 3000, .armor = 0, .mr = 0, .ms = 0 },
    });
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();

    // Test W: 4% current HP cost + base & % max HP magic damage + chunk drop + 1s CD refund on pickup
    const dhp = g.w.get(dummy, .health).?;
    const d_before_w = dhp.hp;
    const hp_before_w = php.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(php.hp < hp_before_w);
    try std.testing.expect(dhp.hp < d_before_w - 250.0);

    // Move Zac onto dropped chunk and verify slot 1 & W cooldown decreases by >= 1s
    var chunk_p: ?Vec2 = null;
    for (g.fields.list) |f| {
        if (f.kind == .pickup and f.owner.eql(p) and f.tag == chunk_tag and f.slot == 1) {
            chunk_p = f.p;
            break;
        }
    }
    try std.testing.expect(chunk_p != null);
    const cd_before_pick = h.cd[1];
    g.teleport(p, chunk_p.?);
    c.runSim(g, 0.15);
    try std.testing.expect(h.cd[1] < cd_before_pick - 0.9);

    // Test Q: 8% current HP cost, bolt hit + tether + pull + empowered Q2 slam
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6400, .y = 7380 });
    g.tick();
    const foe_hp = g.w.get(foe, .health).?;
    const foe_before_q = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7380 } } });
    c.runSim(g, 0.6);
    try std.testing.expect(foe_hp.hp < foe_before_q);
    try std.testing.expect(c.kits.empoweredAttack(g, p));
    var saw_q_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(p) and f.slot == 0 and !f.resolve_pull and f.left > 0) saw_q_tether = true;
    }
    try std.testing.expect(saw_q_tether);
    g.command(p, .{ .attack = dummy });
    c.runSim(g, 1.5);
    g.command(p, .stop);
    try std.testing.expect(!c.kits.empoweredAttack(g, p));

    // Test E: charge (static twin-fist tether) then parabolic arc leap with telegraph_ring & knockup foe
    g.teleport(p, .{ .x = 6000, .y = 7000 });
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    const foe_before_e = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.25);
    var saw_e_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(p) and f.slot == 2 and f.static_target and !f.resolve_pull and f.left > 0) saw_e_tether = true;
    }
    try std.testing.expect(saw_e_tether);
    c.runSim(g, 0.90);
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.0);
    var saw_e_ring = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 260.0) saw_e_ring = true;
    }
    try std.testing.expect(saw_e_ring);
    c.runSim(g, 0.6);
    try std.testing.expect(foe_hp.hp < foe_before_e);
    try std.testing.expect(c.posOf(g, p).dist(c.posOf(g, foe)) < 350.0);

    // Test R: multi-bounce damage + knockup/slow + unstoppable
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.teleport(p, .{ .x = 6800, .y = 7000 });
    g.tick();
    const foe_before_r = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.unstoppable));
    c.runSim(g, 2.4);
    try std.testing.expect(foe_hp.hp < foe_before_r - 200.0);

    // Test Passive: fatal damage triggers Cell Division (4 bloblets) and revives Zac after 4s
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.tick();
    g.hit(.{ .src = foe, .dst = p, .amount = php.max * 5.0, .dtype = .true_damage });
    c.runSim(g, 0.1);
    try std.testing.expect(g.aliveUnit(p) != null);
    try std.testing.expectEqual(@as(u8, 4), c.summon.countOwned(g, p, blob_tag));
    try std.testing.expect(c.kits.untargetable(g, p));
    c.runSim(g, 4.2);
    try std.testing.expect(g.aliveUnit(p) != null);
    try std.testing.expect(!c.kits.untargetable(g, p));
    try std.testing.expect(php.hp > php.max * 0.4);
    try std.testing.expectEqual(@as(u8, 0), c.summon.countOwned(g, p, blob_tag));
}

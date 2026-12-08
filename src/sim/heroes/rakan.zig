//! 洛 (Rakan) — 幻翎：周期护盾、飞羽治疗、突进击飞、双跳护盾与魅惑加速。
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const u_pas_hi: usize = 0;
const u_pas_lo: usize = 1;
const u_q_fly: usize = 2;
const u_w_state: usize = 3;
const u_w_delay: usize = 4;
const u_wr_hits: usize = 5;
const u_r_ticks: usize = 6;
const u_meta: usize = 7; // bit 0: r_first_hit, bits 1..4: w_rank, bit 5: e_recast_active

const tag_q_heal: f32 = 301.0;
const tag_e_recast: f32 = 302.0;
const tag_r_hit: f32 = 304.0;
const e_recast_bit: u8 = 0x20;

pub const def: data.HeroDef = .{
    .name = "洛",
    .title = "幻翎",
    .role = "辅助",
    .lore = "自由不羁的瓦斯塔亚舞者，在战场上穿梭起舞，以魅惑与羽盾庇护同伴。",
    .passive = .{ "羽毛之舞", "周期性获得护盾，命中敌方英雄缩短冷却，脱战后恢复。" },
    .base = .{
        .hp = 610, .mp = 315, .hp_regen = 5.0, .mp_regen = 8.75,
        .ad = 62, .armor = 30, .mr = 32, .attack_speed = 0.635, .ms = 335, .range = 300,
    },
    .per = .{
        .hp = 99, .mp = 50, .hp_regen = 0.5, .mp_regen = 0.5,
        .ad = 3.5, .armor = 4.9, .mr = 2.05, .as_pct = 0.03,
    },
    .projectile_speed = 1500,
    .visual_base = .glint,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .zhonyas, .jaksho, .spirit_visage },
    .abilities = .{
        .{
            .name = "闪亮之羽",
            .desc = "投掷羽毛造成魔法伤害，命中英雄后标记治疗光环，3秒后或贴近友军时治疗自身与友军。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 11,
            .cd_per = 1,
            .mana = 45,
            .dmg = 70,
            .dmg_per = 45,
            .ap = 0.70,
            .dtype = .magic,
            .range = 900,
            .radius = 200,
            .speed = 1850,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "华丽登场",
            .desc = "冲向目标地点，短暂延迟后击飞周围敌人1秒并造成魔法伤害。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 14,
            .cd_per = 1,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 50,
            .ap = 0.80,
            .dtype = .magic,
            .range = 650,
            .radius = 250,
            .cc = .knockup,
            .cc_dur = 1.0,
            .windup = 0.10,
            .recover = 0.10,
        },
        .{
            .name = "战斗舞步",
            .desc = "为友方英雄提供护盾并冲向其位置，5秒内可免费再次施放。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 20,
            .cd_per = 2,
            .mana = 40,
            .ap = 0.70,
            .shield = 50,
            .shield_per = 25,
            .range = 700,
            .windup = 0.08,
            .recover = 0.10,
        },
        .{
            .name = "速度之舞",
            .desc = "获得75%移速与无视碰撞，触碰敌人造成魔法伤害、魅惑与75%减速。",
            .kind = .special,
            .style = .ult_control,
            .cd = 130,
            .cd_per = 20,
            .mana = 100,
            .dmg = 100,
            .dmg_per = 100,
            .ap = 0.50,
            .dtype = .magic,
            .radius = 150,
            .cc = .charm,
            .cc_dur = 1.0,
            .cc_amt = 0.75,
            .ms_pct = 0.75,
            .buff_dur = 4.0,
            .windup = 0.15,
            .recover = 0.10,
        },
    },
};

fn secToTicks(sec: f32) u16 {
    if (sec <= 0) return 0;
    return @intFromFloat(@ceil(sec / c.dt));
}

fn getU16(u: anytype, idx: usize) u16 {
    return (@as(u16, @intCast(u[idx])) << 8) | @as(u16, @intCast(u[idx + 1]));
}

fn setU16(u: anytype, idx: usize, val: u16) void {
    u[idx] = @intCast(val >> 8);
    u[idx + 1] = @intCast(val & 0xff);
}

fn findMarkerBuff(b: *comp.Buffs, src: Entity, tag: f32) ?*comp.Buff {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    }
    return null;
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

fn setMarkerBuff(b: *comp.Buffs, src: Entity, tag: f32, dur: f32) void {
    if (findMarkerBuff(b, src, tag)) |x| {
        x.time = dur;
        x.dur = dur;
        return;
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .dur = dur, .src = src });
}

fn applyEShield(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    c.effect.shieldUnit(g, dst, amount, dur);
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .shield and x.src.isNone() and x.time > 0 and x.value > 0) {
            x.src = src;
            x.dur = dur;
        }
    }
}

fn spawnQReturnVisual(g: *Game, src: Entity, from: Vec2, to_ent: Entity, speed: f32) void {
    if (c.posOf(g, to_ent).dist(from) <= 10.0) return;
    _ = c.projectile.spawnHoming(g, .{
        .src = src,
        .team = c.teamOf(g, src),
        .start = from,
        .target = to_ent,
        .speed = speed,
        .dmg = 0,
        .dtype = .magic,
        .flags = .{},
        .ability = &def.abilities[0],
        .color = def.abilities[0].color,
        .size = 24,
        .blockable = false,
        .reflectable = false,
        .no_collide = true,
        .curve = 110.0,
        .vfx_slot = 0,
        .vfx_variant = 1,
    });
}

fn findEAlly(g: *Game, e: Entity, cursor: Vec2) Entity {
    const my_team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or r.e.eql(e)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const max_range: f32 = if (r.get(.hero).kind == .xayah) 1000.0 else 700.0;
        const ap = r.get(.pos).p;
        if (ap.dist(my_pos) > max_range) continue;
        const cd = ap.dist(cursor);
        if (cd < best_dist) {
            best_dist = cd;
            best = r.e;
        }
    }
    return best;
}

fn reducePassiveCd(h: *comp.Hero, sec: f32) void {
    const cur = getU16(&h.kit.dyn.u, u_pas_hi);
    const sub = secToTicks(sec);
    setU16(&h.kit.dyn.u, u_pas_hi, if (cur > sub) cur - sub else 0);
}

fn detonateW(g: *Game, e: Entity, h: *comp.Hero, st: data.Stats, p: Vec2) void {
    const w_rank: u8 = @intCast(@max(1, (h.kit.dyn.u[u_meta] >> 1) & 0x0f));
    const ab = &def.abilities[1];
    const dmg = ab.damage(w_rank, st);
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), p, ab.radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = ab.dtype, .flags = .{ .ability = true }, .style = ab.style });
        _ = c.effect.applyCc(g, e, dst, .knockup, ab.cc_dur, 0);
        h.kit.dyn.u[u_wr_hits] +|= 1;
    }
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = p, .dir = face, .radius = ab.radius, .a = ab, .src = e } });
}

fn detonateQHeal(g: *Game, e: Entity, h: *comp.Hero, st: data.Stats, p: Vec2) void {
    g.fields.clearSlot(g, e, 0);
    const my_team = c.teamOf(g, e);
    const heal_amt = c.effect.levelLerp(h.level, 40.0, 230.0) + st.ap * 0.55;
    _ = c.effect.healUnit(g, e, e, heal_amt);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = p, .dir = face, .radius = 200.0, .a = &def.abilities[0], .src = e, .variant = 0 } });
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or r.e.eql(e)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const ap = r.get(.pos).p;
        if (ap.dist(p) <= 200.0 + u.radius) {
            _ = c.effect.healUnit(g, e, r.e, heal_amt);
            spawnQReturnVisual(g, e, p, r.e, 2600);
            g.emit(.{ .area = .{ .p = ap, .dir = ap.sub(p).angle(), .radius = 110.0, .a = &def.abilities[0], .src = e, .variant = 1 } });
        }
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 45,
        1 => 50 + 10 * @as(f32, @floatFromInt(h.rank[1] -| 1)),
        2 => if ((h.kit.dyn.u[u_meta] & e_recast_bit) != 0) 0 else 40 + 5 * @as(f32, @floatFromInt(h.rank[2] -| 1)),
        3 => 100,
        else => 0,
    };
}

pub fn ghost(h: *const comp.Hero) bool {
    return h.kit.dyn.u[u_r_ticks] > 0;
}

pub fn canCastDuringDash(_: *const comp.Hero, slot: u8) bool {
    return slot != 1;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 2) return !findEAlly(g, e, cursor orelse c.posOf(g, e)).isNone();
    return true;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (g.w.get(target, .unit)) |tu| {
        if (tu.kind == .hero) reducePassiveCd(h, 1.0);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability) return;
    const is_champ_or_epic = tu.kind == .hero or tu.kind == .dragon or tu.kind == .baron;
    if (tu.kind == .hero) reducePassiveCd(h, 1.0);
    if (h.kit.dyn.u[u_wr_hits] > 0) {
        h.kit.dyn.u[u_wr_hits] -= 1;
        return;
    }
    if (is_champ_or_epic and h.kit.dyn.u[u_q_fly] > 0) {
        h.kit.dyn.u[u_q_fly] = 0;
        if (g.w.get(src, .buffs)) |b| setMarkerBuff(b, src, tag_q_heal, 3.0);
        g.fields.clearSlot(g, src, 0);
        if (g.fields.spawnGroundZone(src, c.teamOf(g, src), c.posOf(g, src), 200.0, 3.0, 0, 0, .magic)) |idx| {
            const f = &g.fields.list[idx];
            f.slot = 0;
            f.follow_owner = true;
            f.charge_dur = 3.0;
        }
        spawnQReturnVisual(g, src, c.posOf(g, dst), src, 2400);
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const hp = g.w.get(e, .health) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const b = g.w.get(e, .buffs) orelse return;
    const pos = g.w.get(e, .pos) orelse return;
    const m = g.w.get(e, .mover) orelse return;

    h.kit.dyn.u[u_wr_hits] = 0;
    if (h.kit.dyn.u[u_q_fly] > 0) h.kit.dyn.u[u_q_fly] -= 1;

    // Passive: Fey Feathers
    const pas_cd = getU16(&h.kit.dyn.u, u_pas_hi);
    if (pas_cd > 0) {
        setU16(&h.kit.dyn.u, u_pas_hi, pas_cd - 1);
    } else {
        const shield_val = c.effect.levelLerp(h.level, 30.0, 247.0) + st.ap * 0.95;
        if (hp.shield < shield_val) {
            c.effect.shieldUnit(g, e, shield_val - hp.shield, 15.0);
            const cd = c.effect.levelLerp(h.level, 40.0, 12.75);
            setU16(&h.kit.dyn.u, u_pas_hi, secToTicks(cd));
        }
    }

    // Q heal ring: detonate on nearby allied hero or after 3.0s
    if (findMarkerBuff(b, e, tag_q_heal)) |qb| {
        var ally_near = false;
        var aq = g.w.query(&.{ .hero, .unit, .pos, .health });
        while (aq.next()) |r| {
            const au = r.get(.unit);
            if (!au.alive or au.team != u.team or r.e.eql(e)) continue;
            if (c.kits.realmIsolated(g, e, r.e)) continue;
            if (r.get(.pos).p.dist(pos.p) <= 200.0 + au.radius) {
                ally_near = true;
                break;
            }
        }
        if (ally_near or qb.time <= c.dt * 1.5) {
            removeMarkerBuff(b, e, tag_q_heal);
            detonateQHeal(g, e, h, st.*, pos.p);
        }
    }

    // W: Grand Entrance dash + delay
    switch (h.kit.dyn.u[u_w_state]) {
        1 => {
            if (m.dash_t <= 0) {
                if (c.effect.blocksDash(b)) {
                    h.kit.dyn.u[u_w_state] = 0;
                } else {
                    h.kit.dyn.u[u_w_state] = 2;
                }
            }
        },
        2 => {
            if (h.kit.dyn.u[u_w_delay] > 0) h.kit.dyn.u[u_w_delay] -= 1;
            if (h.kit.dyn.u[u_w_delay] == 0) {
                h.kit.dyn.u[u_w_state] = 0;
                detonateW(g, e, h, st.*, pos.p);
            }
        },
        else => {},
    }

    // E: Battle Dance 5s recast window
    if (findMarkerBuff(b, e, tag_e_recast)) |eb| {
        if (eb.time <= c.dt * 1.5) {
            removeMarkerBuff(b, e, tag_e_recast);
            h.kit.dyn.u[u_meta] &= ~e_recast_bit;
            const full_cd = def.abilities[2].cooldown(h.rank[2], st.*);
            h.cd[2] = full_cd;
            h.cd_max[2] = full_cd;
        } else {
            h.cd[2] = 0;
        }
    } else {
        h.kit.dyn.u[u_meta] &= ~e_recast_bit;
    }

    // R: The Quickness collision charm + slow
    if (h.kit.dyn.u[u_r_ticks] > 0) {
        h.kit.dyn.u[u_r_ticks] -= 1;
        const r_rank = @max(1, h.rank[3]);
        const r_ab = &def.abilities[3];
        const r_dmg = r_ab.damage(r_rank, st.*);
        const charm_dur: f32 = 1.0 + 0.25 * @as(f32, @floatFromInt(r_rank - 1));
        const targets = c.effect.queryCircle(g, e, u.team, pos.p, r_ab.radius, .{});
        for (targets.slice()) |dst| {
            const tb = g.w.get(dst, .buffs) orelse continue;
            if (findMarkerBuff(tb, e, tag_r_hit) != null) continue;
            setMarkerBuff(tb, e, tag_r_hit, 4.5);
            g.hit(.{ .src = e, .dst = dst, .amount = r_dmg, .dtype = r_ab.dtype, .flags = .{ .ability = true }, .style = r_ab.style });
            _ = c.effect.applyCc(g, e, dst, .charm, charm_dur, 0);
            _ = c.effect.applyCc(g, e, dst, .slow, charm_dur, 0.75);
            h.kit.dyn.u[u_wr_hits] +|= 1;
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = pos.face, .radius = 120.0, .a = r_ab, .src = e } });
            if ((h.kit.dyn.u[u_meta] & 1) == 0) {
                if (g.w.get(dst, .unit)) |tu| if (tu.kind == .hero) {
                    h.kit.dyn.u[u_meta] |= 1;
                    b.add(.{ .kind = .ms, .value = 1.0, .time = @as(f32, @floatFromInt(h.kit.dyn.u[u_r_ticks])) * c.dt });
                };
            }
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const b = g.w.get(e, .buffs) orelse return;
    switch (ctx.slot) {
        0 => {
            _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, 1850, 900, 60, false);
            h.kit.dyn.u[u_q_fly] = @intCast(@min(255, secToTicks(0.60)));
        },
        1 => {
            const dashed = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = 650,
                .speed = 1450,
                .wall_mode = .cross_if_landable,
                .arc_h = 1.15,
            });
            const m = g.w.get(e, .mover).?;
            const p = c.posOf(g, e);
            const land_p = if (dashed) p.add(m.dash_vel.mul(m.dash_t)) else p;
            const w_delay_sec: f32 = 0.35;
            const total_tele_dur = (if (dashed) m.dash_t else 0) + w_delay_sec;
            g.fx(land_p, .{
                .kind = .telegraph_ring,
                .dur = total_tele_dur,
                .radius = ctx.spell.def.radius,
                .team = c.teamOf(g, e),
                .color = ctx.spell.def.color,
            });
            h.kit.dyn.u[u_meta] = (h.kit.dyn.u[u_meta] & (1 | e_recast_bit)) | ((ctx.spell.rank & 0x0f) << 1);
            h.kit.dyn.u[u_w_state] = if (dashed) 1 else 2;
            h.kit.dyn.u[u_w_delay] = @intCast(@min(255, secToTicks(w_delay_sec)));
        },
        2 => {
            const ally = findEAlly(g, e, ctx.cursor);
            if (ally.isNone()) return;
            const shield_amt = 50.0 + 25.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + ctx.stats.ap * 0.70;
            applyEShield(g, e, ally, shield_amt, 3.0);
            _ = c.effect.dashUnit(g, e, .{
                .cursor = c.posOf(g, ally),
                .range = 1050,
                .speed = 1800,
                .wall_mode = .free,
                .arc_h = 0.65,
            });
            if (findMarkerBuff(b, e, tag_e_recast) != null) {
                removeMarkerBuff(b, e, tag_e_recast);
                h.kit.dyn.u[u_meta] &= ~e_recast_bit;
                const full_cd = def.abilities[2].cooldown(ctx.spell.rank, ctx.stats);
                h.cd[2] = full_cd;
                h.cd_max[2] = full_cd;
            } else {
                setMarkerBuff(b, e, tag_e_recast, 5.0);
                h.kit.dyn.u[u_meta] |= e_recast_bit;
            }
        },
        3 => {
            h.kit.dyn.u[u_r_ticks] = @intCast(@min(255, secToTicks(4.0)));
            h.kit.dyn.u[u_meta] &= ~@as(u8, 1);
            b.add(.{ .kind = .ms, .value = 0.75, .time = 4.0 });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    _ = ehp;
    switch (slot) {
        3 => if (h.rank[3] > 0 and h.cd[3] <= 0 and dist <= 450) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        1 => if (h.rank[1] > 0 and h.cd[1] <= 0 and dist <= 630) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        0 => if (h.rank[0] > 0 and h.cd[0] <= 0 and dist <= 850) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        2 => if (h.rank[2] > 0 and h.cd[2] <= 0) {
            const ally = findEAlly(g, e, tp);
            if (!ally.isNone()) {
                const my_hp = g.w.get(e, .health).?;
                const ally_hp = g.w.get(ally, .health).?;
                if (ally_hp.hp < ally_hp.max * 0.8 or my_hp.hp < my_hp.max * 0.5 or dist <= 700) {
                    g.command(e, .{ .cast = .{ .slot = 2, .at = c.posOf(g, ally) } });
                    return true;
                }
            }
        },
        else => {},
    }
    return false;
}

test "rakan passive shield, Q heal, W knockup, E double-jump shield, and R charm" {
    const g = try c.testDuel(.rakan);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const ally = g.heroes[0][1];

    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    while (g.w.get(ally, .hero).?.level < 18) g.giveXp(ally, 1000);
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

    const ahp = g.w.get(ally, .health).?;
    ahp.hp = ahp.max;

    // Passive: Fey Feathers grants shield on tick 1
    try std.testing.expect(php.shield >= 200.0);

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.teleport(ally, .{ .x = 6100, .y = 7000 });
    g.tick();

    // Q: Gleaming Quill hits foe, spawns slot 0 heal ring field, and triggers heal after 3s
    php.hp = php.max * 0.6;
    const hp_before_q = php.hp;
    const foe_hp_before_q = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.7);
    try std.testing.expect(fhp.hp < foe_hp_before_q);
    var has_q_field = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 0 and f.left > 0) {
        has_q_field = true;
    };
    try std.testing.expect(has_q_field);
    c.runSim(g, 2.8);
    try std.testing.expect(php.hp > hp_before_q);
    var cleared_q_field = true;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 0 and f.left > 0) {
        cleared_q_field = false;
    };
    try std.testing.expect(cleared_q_field);

    // W: Grand Entrance emits telegraph_ring, dashes in arc, and knocks up foe after delay
    g.command(p, .{ .stop = {} });
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    const foe_hp_before_w = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.20);
    var saw_w_tele = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == def.abilities[1].radius) {
        saw_w_tele = true;
    };
    try std.testing.expect(saw_w_tele);
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 0.5);
    c.runSim(g, 0.70);
    try std.testing.expect(fhp.hp < foe_hp_before_w);

    // E: Battle Dance shields ally (with src tag), dashes, and allows 2nd cast within 5s
    g.command(p, .{ .stop = {} });
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(ally, .{ .x = 6750, .y = 7000 });
    g.tick();
    ahp.shield = 0;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, ally) } });
    c.runSim(g, 0.35);
    try std.testing.expect(ahp.shield >= 120.0);
    const has_e_shield_src = for (g.w.get(ally, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(p)) break true;
    } else false;
    try std.testing.expect(has_e_shield_src);
    try std.testing.expect(ph.cd[2] == 0);

    // E2 recast
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, ally) } });
    c.runSim(g, 0.35);
    try std.testing.expect(ph.cd[2] > 5.0);

    // R: The Quickness grants MS and charms foe on collision
    g.command(p, .{ .stop = {} });
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6500, .y = 7000 });
    g.tick();
    const foe_hp_before_r = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    try std.testing.expect(fhp.hp < foe_hp_before_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.charm));
    const has_r_charm_src = for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .charm and bx.src.eql(p)) break true;
    } else false;
    try std.testing.expect(has_r_charm_src);
}

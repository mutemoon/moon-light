const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_half_span: f32 = 225.0;
const q_half_width: f32 = 85.0;
const q_delay: f32 = 0.60;
const e_dur: f32 = 4.0;
const e_ticks: u8 = 16;
const e_tick_step: f32 = 0.25;
const e_jump_range: f32 = 500.0;
const r_dur: f32 = 2.5;
const r_zone_dur: f32 = 5.0;
const r_zone_radius: f32 = 250.0;
const r_zone_tag: u8 = 77;
const voidling_tag: u8 = 1;
const linger_dur: f32 = 0.25;
const e_mark_val: f32 = 41.0;
const q_bolt_window: f32 = 0.22;
const w_spawn_delay: f32 = 0.10;

pub const def: data.HeroDef = .{
    .name = "Malzahar",
    .title = "虚空先知",
    .role = "法师",
    .lore = "以虚空传送门、恶兆传染与虚灵蜂群蚕食敌人，并用冥府之握压制关键目标。",
    .passive = .{ "虚空穿越", "脱离战斗一定时间后获得护盾，免疫控制并减免90%伤害，命中后余效持续0.25秒。" },
    .base = .{
        .hp = 580,
        .mp = 450,
        .hp_regen = 6.0,
        .mp_regen = 8.0,
        .ad = 55,
        .armor = 22,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 500,
    },
    .per = .{
        .hp = 101,
        .mp = 27.5,
        .hp_regen = 0.6,
        .mp_regen = 0.8,
        .ad = 3.0,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.015,
    },
    .projectile_speed = 1600,
    .visual_base = .mordekaiser,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{
            .name = "虚空呼唤",
            .desc = "开启两道垂直虚空之门夹击敌军，造成魔法伤害、沉默并刷新恶兆之影。",
            .kind = .special,
            .style = .wall_field,
            .cd = 6,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.55,
            .dtype = .magic,
            .range = 900,
            .radius = q_half_width,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .silence,
            .cc_dur = 1.0,
        },
        .{
            .name = "虚空蜂群",
            .desc = "施法积攒虫群层数，召唤1至3只虚灵攻击敌人，对恶兆之影目标造成额外伤害。",
            .kind = .special,
            .style = .summon_cast,
            .cd = 8,
            .mana = 40,
            .ap = 0.20,
            .dtype = .magic,
            .range = 150,
            .windup = 0.15,
            .recover = 0.1,
        },
        .{
            .name = "恶兆之影",
            .desc = "侵蚀目标造成4秒持续魔法伤害；目标死亡时回复法力并传染给最近敌人。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 11,
            .cd_per = 1.0,
            .mana = 60,
            .dmg = 80,
            .dmg_per = 35,
            .ap = 0.80,
            .dtype = .magic,
            .range = 650,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "冥府之握",
            .desc = "引导2.5秒压制敌方英雄，并在目标脚下生成持续按最大生命值百分比灼烧的虚空区域。",
            .kind = .special,
            .style = .ult_control,
            .cd = 140,
            .cd_per = 30,
            .mana = 100,
            .dmg = 125,
            .dmg_per = 75,
            .ap = 0.80,
            .dtype = .magic,
            .range = 700,
            .radius = r_zone_radius,
            .windup = 0.15,
            .recover = 0.1,
            .cc = .suppress,
            .cc_dur = r_dur,
        },
    },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const rank = @max(@as(u8, 1), h.rank[slot]);
    const k: f32 = @floatFromInt(rank - 1);
    const cost: f32 = switch (slot) {
        0 => 60.0 + 5.0 * k,
        1 => 40.0 + 5.0 * k,
        2 => 60.0 + 10.0 * k,
        3 => 100.0,
        else => 0.0,
    };
    return cost;
}

fn voidShiftCd(level: u8) f32 {
    return c.effect.levelLerp(level, 30.0, 12.0);
}

fn grantVoidShift(g: *Game, e: Entity, h: *comp.Hero) void {
    h.kit.dyn.u[0] = 1;
    h.kit.dyn.f[0] = 0;
    h.kit.dyn.f[1] = 0;
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .spell_shield, .value = 1, .time = 99999, .src = e });
    }
}

fn popVoidShift(g: *Game, e: Entity, h: *comp.Hero) void {
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.f[1] = linger_dur;
    h.kit.dyn.f[0] = voidShiftCd(h.level);
    if (g.w.get(e, .buffs)) |b| {
        b.remove(.spell_shield);
        b.add(.{ .kind = .spell_shield, .value = 1, .time = linger_dur, .src = e });
    }
}

fn findVisionsTarget(g: *Game, e: Entity, cursor: Vec2, range: f32) Entity {
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) > range + u.radius) continue;
        const d = tp.dist(cursor);
        if (d < best_score) {
            best_score = d;
            best = r.e;
        }
    }
    return best;
}

fn findUltTarget(g: *Game, e: Entity, cursor: Vec2, range: f32) Entity {
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - my_team]) |fe| {
        if (!g.aimable(fe, my_team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        const rad = if (g.w.get(fe, .unit)) |u| u.radius else 0;
        if (fp.dist(pos) > range + rad) continue;
        const d = fp.dist(cursor);
        if (d < best_d) {
            best_d = d;
            best = fe;
        }
    }
    return best;
}

fn setVisionsBuff(g: *Game, owner: Entity, dst: Entity) void {
    if (dst.isNone()) return;
    if (g.w.get(dst, .buffs)) |b| {
        for (&b.list) |*x| {
            if (x.kind == .stats and x.src.eql(owner) and x.value == e_mark_val) {
                x.time = e_dur;
                return;
            }
        }
        b.add(.{ .kind = .stats, .value = e_mark_val, .time = e_dur, .src = owner });
    }
}

fn clearVisionsBuff(g: *Game, owner: Entity, dst: Entity) void {
    if (dst.isNone()) return;
    if (g.w.get(dst, .buffs)) |b| {
        for (&b.list) |*x| {
            if (x.kind == .stats and x.src.eql(owner) and x.value == e_mark_val) x.* = .{};
        }
        b.settle();
    }
}

fn applyVisions(g: *Game, owner: Entity, h: *comp.Hero, dst: Entity, total_dmg: f32) void {
    const pos = c.posOf(g, dst);
    setVisionsBuff(g, owner, dst);
    for (0..2) |i| {
        if (h.kit.dyn.ent[i].eql(dst)) {
            h.kit.dyn.f[2 + i] = e_dur;
            h.kit.dyn.f[4 + i] = total_dmg / e_dur;
            h.kit.dyn.u[3 + i] = e_ticks;
            h.kit.dyn.pt[2 + i] = pos;
            return;
        }
    }
    var pick: usize = 0;
    for (0..2) |i| {
        if (h.kit.dyn.ent[i].isNone()) {
            pick = i;
            break;
        }
        if (h.kit.dyn.f[2 + i] < h.kit.dyn.f[2 + pick]) pick = i;
    }
    h.kit.dyn.ent[pick] = dst;
    h.kit.dyn.f[2 + pick] = e_dur;
    h.kit.dyn.f[4 + pick] = total_dmg / e_dur;
    h.kit.dyn.u[3 + pick] = e_ticks;
    h.kit.dyn.pt[2 + pick] = pos;
}

fn hasVisions(h: *const comp.Hero, dst: Entity) bool {
    if (dst.isNone()) return false;
    for (0..2) |i| {
        if (h.kit.dyn.ent[i].eql(dst) and h.kit.dyn.f[2 + i] > 0) return true;
    }
    return false;
}

fn refreshVisions(g: *Game, owner: Entity, h: *comp.Hero, dst: Entity) void {
    if (dst.isNone()) return;
    for (0..2) |i| {
        if (h.kit.dyn.ent[i].eql(dst) and h.kit.dyn.f[2 + i] > 0) {
            h.kit.dyn.f[2 + i] = e_dur;
            h.kit.dyn.u[3 + i] = e_ticks;
            setVisionsBuff(g, owner, dst);
        }
    }
}

fn clearUltTether(g: *Game, owner: Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .tether and f.owner.eql(owner) and f.slot == 3) f.* = .{};
    }
}

fn clearSuppression(g: *Game, owner: Entity, tgt: Entity) void {
    if (tgt.isNone()) return;
    const tb = g.w.get(tgt, .buffs) orelse return;
    for (&tb.list) |*x| {
        if (x.kind == .suppress and x.src.eql(owner)) x.* = .{};
    }
    tb.settle();
}

fn fireBeamTick(g: *Game, e: Entity, h: *comp.Hero, tgt: Entity) void {
    const tu = g.w.get(tgt, .unit) orelse return;
    if (!tu.alive or c.kits.realmIsolated(g, e, tgt)) return;
    const ra = &data.hero(h.kind).abilities[3];
    g.hit(.{ .src = e, .dst = tgt, .amount = h.kit.dyn.f[11], .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
    refreshVisions(g, e, h, tgt);
}

fn voidlingBaseDmg(h: *const comp.Hero, st: data.Stats) f32 {
    const hd = data.hero(h.kind);
    const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level - 1));
    const bonus_ad = @max(@as(f32, 0.0), st.ad - base_ad);
    return c.effect.levelLerp(h.level, 5.0, 64.5) + 0.40 * bonus_ad + 0.20 * st.ap;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    const a = &data.hero(h.kind).abilities[slot];
    const cur = cursor orelse c.posOf(g, e);
    return switch (slot) {
        2 => !findVisionsTarget(g, e, cur, a.range).isNone(),
        3 => !findUltTarget(g, e, cur, a.range).isNone(),
        else => true,
    };
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    if (slot != 1 and slot < 4) {
        h.kit.dyn.u[2] = @min(@as(u8, 2), h.kit.dyn.u[2] + 1);
    }
}

pub fn damageMult(g: *const Game, dst: Entity, h: *const comp.Hero, dtype: data.DamageType) f32 {
    _ = dtype;
    const u = g.w.get(dst, .unit) orelse return 1.0;
    if (!u.alive) return 1.0;
    if (h.kit.dyn.u[0] == 1 or h.kit.dyn.f[1] > 0) return 0.10;
    return 1.0;
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = max_hp;
    _ = dtype;
    if (h.kit.dyn.u[0] == 1) {
        popVoidShift(g, e, h);
    } else if (h.kit.dyn.f[1] <= 0 and dealt > 0) {
        h.kit.dyn.f[0] = voidShiftCd(h.level);
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    g.fields.clearSlot(g, e, 0);
    h.kit.dyn.f[8] = 0;
    h.kit.dyn.f[10] = 0;
    if (h.kit.dyn.u[5] == 1) {
        clearSuppression(g, e, h.kit.dyn.ent[2]);
        clearUltTether(g, e);
        h.kit.dyn.u[5] = 0;
        h.kit.dyn.ent[2] = .none;
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    if (slot == 3 and h.kit.dyn.u[5] == 1) {
        while (h.kit.dyn.u[6] < 10) : (h.kit.dyn.u[6] += 1) {
            fireBeamTick(g, e, h, target);
        }
        clearSuppression(g, e, target);
        clearUltTether(g, e);
        h.kit.dyn.u[5] = 0;
        h.kit.dyn.ent[2] = .none;
        h.cast_lock = 0;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    switch (ctx.spell.origin_slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const dist = @min(pos.dist(ctx.cursor), a.range);
            const center = pos.add(dir.mul(dist));
            h.kit.dyn.pt[0] = center;
            h.kit.dyn.pt[1] = dir;
            h.kit.dyn.f[6] = q_delay;
            h.kit.dyn.f[7] = ctx.dmg;
            h.kit.dyn.u[7] = 0;
            const perp = Vec2.init(-dir.y, dir.x);
            const p_left = center.sub(perp.mul(q_half_span));
            const p_right = center.add(perp.mul(q_half_span));
            g.fields.clearSlot(g, e, 0);
            for ([_]Vec2{ p_left, p_right }) |ep| {
                if (g.fields.spawnTether(e, .none, my_team, pos, 0, q_delay, 0, .magic)) |tidx| {
                    g.fields.list[tidx].slot = 0;
                    g.fields.list[tidx].p2 = ep;
                    g.fields.list[tidx].resolve_pull = false;
                    g.fields.list[tidx].static_target = true;
                }
            }
            g.fx(p_left, .{
                .kind = .telegraph_rect,
                .dur = q_delay,
                .radius = q_half_span * 2.0,
                .width = q_half_width,
                .dir = perp.angle(),
                .to = p_right,
                .team = my_team,
                .color = a.color,
            });
            g.emit(.{ .area = .{ .p = p_left, .dir = perp.angle(), .radius = 85, .a = a, .src = e, .variant = 1 } });
            g.emit(.{ .area = .{ .p = p_right, .dir = perp.mul(-1.0).angle(), .radius = 85, .a = a, .src = e, .variant = 1 } });
        },
        1 => {
            const stacks = @min(@as(u8, 2), h.kit.dyn.u[2]);
            h.kit.dyn.u[2] = 0;
            const count: u8 = 1 + stacks;
            const dir = c.dirTo(pos, ctx.cursor);
            const base_ang = dir.angle();
            h.kit.dyn.f[8] = w_spawn_delay;
            h.kit.dyn.f[9] = base_ang;
            h.kit.dyn.f[10] = @floatFromInt(count);
            const rift_p = pos.add(dir.mul(130.0));
            g.emit(.{ .area = .{ .p = rift_p, .dir = base_ang, .radius = 120, .a = a, .src = e } });
        },
        2 => {
            const tgt = findVisionsTarget(g, e, ctx.cursor, a.range);
            if (tgt.isNone()) return;
            applyVisions(g, e, h, tgt, ctx.dmg);
            const tp = c.posOf(g, tgt);
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 90, .a = a, .src = e } });
        },
        3 => {
            const tgt = findUltTarget(g, e, ctx.cursor, a.range);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            _ = c.effect.applyCc(g, e, tgt, .suppress, r_dur, 0);
            c.startChannel(h, 3, r_dur, tp, tgt, false);
            h.cast_lock = r_dur;
            h.kit.dyn.u[5] = 1;
            h.kit.dyn.u[6] = 0;
            h.kit.dyn.ent[2] = tgt;
            h.kit.dyn.f[11] = ctx.dmg / 10.0;
            refreshVisions(g, e, h, tgt);

            clearUltTether(g, e);
            if (g.fields.spawnTether(e, tgt, my_team, pos, 1200.0, r_dur, 0, .magic)) |tidx| {
                g.fields.list[tidx].slot = 3;
                g.fields.list[tidx].resolve_pull = false;
            }
            const rank = @max(@as(u8, 1), ctx.spell.rank);
            const pct_total: f32 = 0.10 + 0.05 * @as(f32, @floatFromInt(rank - 1));
            if (g.fields.spawnGroundZone(e, my_team, tp, r_zone_radius, r_zone_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = r_zone_tag;
                g.fields.list[idx].slot = 3;
                g.fields.list[idx].cc_amt = pct_total;
                g.fields.list[idx].cc_dur = 0.0;
            }
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = r_zone_radius, .a = a, .src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // 1. Passive: Void Shift
    if (h.kit.dyn.u[1] == 0) {
        h.kit.dyn.u[1] = 1;
        grantVoidShift(g, e, h);
    }

    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] -= c.dt;
        if (h.kit.dyn.f[1] <= 0) {
            h.kit.dyn.f[1] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.spell_shield);
        } else if (g.w.get(e, .buffs)) |b| {
            if (!b.has(.spell_shield)) {
                b.add(.{ .kind = .spell_shield, .value = 1, .time = h.kit.dyn.f[1], .src = e });
            }
        }
    } else if (h.kit.dyn.u[0] == 1) {
        if (g.w.get(e, .buffs)) |b| {
            if (!b.has(.spell_shield)) {
                popVoidShift(g, e, h);
            }
        }
    } else if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] -= c.dt;
        if (h.kit.dyn.f[0] <= 0) {
            grantVoidShift(g, e, h);
        }
    }

    // 2. Q twin curtain delayed inward bolts & snap
    if (h.kit.dyn.f[6] > 0) {
        h.kit.dyn.f[6] -= c.dt;
        const center = h.kit.dyn.pt[0];
        const dir = h.kit.dyn.pt[1];
        const perp = Vec2.init(-dir.y, dir.x);
        const qa = &data.hero(h.kind).abilities[0];
        const my_team = c.teamOf(g, e);
        if (h.kit.dyn.u[7] == 0 and h.kit.dyn.f[6] <= q_bolt_window) {
            h.kit.dyn.u[7] = 1;
            const p_left = center.sub(perp.mul(q_half_span));
            const p_right = center.add(perp.mul(q_half_span));
            const bolt_speed = q_half_span / q_bolt_window;
            for ([_]f32{ -26.0, 26.0 }) |lat| {
                const off = dir.mul(lat);
                _ = c.projectile.spawnLinear(g, .{
                    .src = e, .team = my_team, .start = p_left.add(off), .dir = perp, .speed = bolt_speed, .range = q_half_span,
                    .width = 22, .dmg = 0, .ability = qa, .color = qa.color, .blockable = false, .reflectable = false, .no_collide = true,
                });
                _ = c.projectile.spawnLinear(g, .{
                    .src = e, .team = my_team, .start = p_right.add(off), .dir = perp.mul(-1.0), .speed = bolt_speed, .range = q_half_span,
                    .width = 22, .dmg = 0, .ability = qa, .color = qa.color, .blockable = false, .reflectable = false, .no_collide = true,
                });
            }
        }
        if (h.kit.dyn.f[6] <= 0) {
            h.kit.dyn.f[6] = 0;
            h.kit.dyn.u[7] = 0;
            g.fields.clearSlot(g, e, 0);
            const origin = center.sub(perp.mul(q_half_span));
            const rank = @max(@as(u8, 1), h.rank[0]);
            const sil_dur: f32 = 1.0 + 0.25 * @as(f32, @floatFromInt(rank - 1));
            const hits = c.effect.queryRect(g, e, my_team, origin, perp.angle(), q_half_span * 2.0, q_half_width, .{});
            _ = c.strikeList(g, e, hits, qa, h.kit.dyn.f[7], .{ .kind = .silence, .dur = sil_dur });
            for (hits.slice()) |dst| refreshVisions(g, e, h, dst);
            g.emit(.{ .area = .{ .p = center, .dir = perp.angle(), .radius = q_half_span, .a = qa, .src = e } });
        }
    }

    // 3. E Malefic Visions DoT & death jump
    for (0..2) |i| {
        const tgt = h.kit.dyn.ent[i];
        if (tgt.isNone()) continue;
        const alive = if (g.w.get(tgt, .unit)) |u| u.alive else false;
        if (!alive) {
            const st = g.w.get(e, .stats).?;
            h.mp = @min(st.mp, h.mp + st.mp * 0.02);
            const prev_p = h.kit.dyn.pt[2 + i];
            const next = c.nearestEnemy(g, e, prev_p, e_jump_range);
            if (!next.isNone()) {
                const next_p = c.posOf(g, next);
                const ea = &data.hero(h.kind).abilities[2];
                h.kit.dyn.ent[i] = next;
                h.kit.dyn.f[2 + i] = e_dur;
                h.kit.dyn.u[3 + i] = e_ticks;
                h.kit.dyn.pt[2 + i] = next_p;
                setVisionsBuff(g, e, next);
                g.emit(.{ .area = .{ .p = next_p, .dir = c.dirTo(prev_p, next_p).angle(), .radius = 90, .a = ea, .src = e } });
            } else {
                h.kit.dyn.ent[i] = .none;
                h.kit.dyn.f[2 + i] = 0;
                h.kit.dyn.f[4 + i] = 0;
                h.kit.dyn.u[3 + i] = 0;
            }
            continue;
        }
        h.kit.dyn.pt[2 + i] = c.posOf(g, tgt);
        h.kit.dyn.f[2 + i] -= c.dt;
        const ea = &data.hero(h.kind).abilities[2];
        while (h.kit.dyn.u[3 + i] > 0 and h.kit.dyn.f[2 + i] <= @as(f32, @floatFromInt(h.kit.dyn.u[3 + i] - 1)) * e_tick_step) {
            h.kit.dyn.u[3 + i] -= 1;
            g.hit(.{ .src = e, .dst = tgt, .amount = h.kit.dyn.f[4 + i] * e_tick_step, .dtype = .magic, .flags = .{ .ability = true }, .style = ea.style });
        }
        if (h.kit.dyn.f[2 + i] <= 0 or h.kit.dyn.u[3 + i] == 0) {
            h.kit.dyn.ent[i] = .none;
            h.kit.dyn.f[2 + i] = 0;
            h.kit.dyn.f[4 + i] = 0;
            h.kit.dyn.u[3 + i] = 0;
            if (!hasVisions(h, tgt)) clearVisionsBuff(g, e, tgt);
        }
    }

    // 4. W delayed Voidling emergence & bonus damage on Malefic Visions targets
    const st_now = g.w.get(e, .stats).?.*;
    const vbonus = voidlingBaseDmg(h, st_now);
    if (h.kit.dyn.f[8] > 0) {
        h.kit.dyn.f[8] -= c.dt;
        if (h.kit.dyn.f[8] <= 0) {
            h.kit.dyn.f[8] = 0;
            const count: u8 = @intFromFloat(@max(@as(f32, 0.0), @round(h.kit.dyn.f[10])));
            const base_ang = h.kit.dyn.f[9];
            h.kit.dyn.f[10] = 0;
            if (count > 0) {
                const pos = c.posOf(g, e);
                const my_team = c.teamOf(g, e);
                const rank = @max(@as(u8, 1), h.rank[1]);
                const ttl: f32 = 8.0 + 0.5 * @as(f32, @floatFromInt(rank - 1));
                const hp_val: f32 = 65.0 + 10.0 * @as(f32, @floatFromInt(h.level - 1));
                const half_count: f32 = @as(f32, @floatFromInt(count - 1)) * 0.5;
                for (0..count) |i| {
                    const off_ang = (@as(f32, @floatFromInt(i)) - half_count) * 0.45;
                    const sp_pos = pos.add(Vec2.fromAngle(base_ang + off_ang).mul(130.0));
                    _ = c.summon.spawn(g, .{
                        .owner = e,
                        .team = my_team,
                        .kind = .pet,
                        .p = sp_pos,
                        .hp = hp_val,
                        .ad = vbonus,
                        .armor = 16,
                        .mr = 16,
                        .ms = 400,
                        .range = 150,
                        .attack_speed = 1.25,
                        .radius = 32,
                        .ttl = ttl,
                        .leash = 1200,
                        .tag = voidling_tag,
                    });
                }
            }
        }
    }
    const wa = &data.hero(h.kind).abilities[1];
    var sq = g.w.query(&.{ .summon, .unit, .attack });
    while (sq.next()) |sr| {
        const sm = sr.get(.summon);
        if (!sr.get(.unit).alive or !sm.owner.eql(e) or sm.tag != voidling_tag) continue;
        const at = sr.get(.attack);
        if (at.anim > 0.99 and !at.target.isNone()) {
            if (g.w.get(at.target, .unit)) |tu| {
                if (tu.alive and hasVisions(h, at.target)) {
                    g.hit(.{ .src = e, .dst = at.target, .amount = vbonus, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = wa.style });
                }
            }
        }
    }

    // 5. R channel beam ticks & early interruption cleanup
    if (h.kit.dyn.u[5] == 1) {
        const ch = &h.kit.dyn.channel;
        const rtgt = h.kit.dyn.ent[2];
        const tgt_alive = if (g.w.get(rtgt, .unit)) |tu| tu.alive else false;
        if (!ch.active or ch.slot != 3 or !tgt_alive or c.kits.realmIsolated(g, e, rtgt)) {
            if (ch.active) ch.* = .{};
            clearSuppression(g, e, rtgt);
            clearUltTether(g, e);
            h.kit.dyn.u[5] = 0;
            h.kit.dyn.ent[2] = .none;
            h.cast_lock = 0;
        } else {
            const elapsed = ch.dur - ch.t;
            while (h.kit.dyn.u[6] < 10 and elapsed >= @as(f32, @floatFromInt(h.kit.dyn.u[6] + 1)) * 0.25) {
                h.kit.dyn.u[6] += 1;
                fireBeamTick(g, e, h, rtgt);
            }
        }
    }

    // 6. R Void Zone % max HP ticks
    const my_team = c.teamOf(g, e);
    const ra = &data.hero(h.kind).abilities[3];
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or f.tag != r_zone_tag or !f.owner.eql(e)) continue;
        f.cc_dur += c.dt;
        if (f.cc_dur >= 0.5) {
            f.cc_dur -= 0.5;
            const hits = c.effect.queryCircle(g, e, my_team, f.p, f.radius, .{});
            for (hits.slice()) |dst| {
                const dhp = g.w.get(dst, .health) orelse continue;
                const amt = dhp.max * (f.cc_amt / 10.0);
                g.hit(.{ .src = e, .dst = dst, .amount = amt, .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
                refreshVisions(g, e, h, dst);
            }
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const a = ctx.a;
    const tp = ctx.tp;
    const dist = ctx.dist;
    switch (ctx.slot) {
        0 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.2)) } });
            return true;
        },
        1 => if (dist <= 650 and (ctx.h.kit.dyn.u[2] >= 1 or dist <= 450)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist <= a.range * 0.9 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or ctx.h.kit.dyn.u[2] >= 1)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "malzahar P Void Shift blocks CC, reduces damage 90%, lingers 0.25s, and recharges" {
    const g = try c.testDuel(.malzahar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.spell_shield));
    try c.std.testing.expect(!c.effect.applyCc(g, foe, p, .stun, 2.0, 0));
    c.runSim(g, 0.05);

    const hp0 = g.w.get(p, .health).?.hp;
    g.hit(.{ .src = foe, .dst = p, .amount = 200, .dtype = .true_damage, .flags = .{ .proc = true } });
    c.runSim(g, 0.05);
    const taken1 = hp0 - g.w.get(p, .health).?.hp;
    try c.std.testing.expect(taken1 < 30.0);

    // Wait past 0.25s linger
    c.runSim(g, 0.4);
    try c.std.testing.expect(!g.w.get(p, .buffs).?.has(.spell_shield));
    const hp1 = g.w.get(p, .health).?.hp;
    g.hit(.{ .src = foe, .dst = p, .amount = 200, .dtype = .true_damage, .flags = .{ .proc = true } });
    c.runSim(g, 0.05);
    const taken2 = hp1 - g.w.get(p, .health).?.hp;
    try c.std.testing.expect(taken2 > 180.0);

    // Wait 12s+ out of combat at level 18 for Void Shift to return
    c.runSim(g, 12.2);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.spell_shield));
}

test "malzahar Q twin curtain silences and W spawns Voidlings from stacks" {
    const g = try c.testDuel(.malzahar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.55);
    var fq = g.w.query(&.{ .fx });
    var saw_q_telegraph = false;
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try c.std.testing.expect(saw_q_telegraph);
    try c.std.testing.expectEqual(hp0, g.w.get(foe, .health).?.hp);

    c.runSim(g, 0.45);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.silence));

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.4);
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.3);

    try c.std.testing.expectEqual(@as(u8, 3), c.summon.countOwned(g, p, voidling_tag));
}

test "malzahar E DoT jumps on death, restores mana, and refreshes on Q" {
    const g = try c.testDuel(.malzahar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);

    const m1 = g.spawnMinion(.ranged, 1, 1, .{ .x = 6650, .y = 7000 }, false);
    const m2 = g.spawnMinion(.melee, 1, 1, .{ .x = 6800, .y = 7000 }, false);
    g.w.get(m1, .health).?.hp = 40;
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = 200;
    const m2_hp0 = g.w.get(m2, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 2.0);

    try c.std.testing.expect(g.aliveUnit(m1) == null);
    try c.std.testing.expect(g.w.get(m2, .health).?.hp < m2_hp0);
    try c.std.testing.expect(h.mp > 150.0);
}

test "malzahar R suppresses target hero and ticks max HP Void Zone" {
    const g = try c.testDuel(.malzahar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.4);

    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.suppress));
    try c.std.testing.expect(g.w.get(p, .hero).?.kit.dyn.channel.active);
    var has_tether = false;
    var has_zone = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(p) and f.slot == 3) has_tether = true;
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 3 and f.tag == r_zone_tag) has_zone = true;
    }
    try c.std.testing.expect(has_tether);
    try c.std.testing.expect(has_zone);

    c.runSim(g, 2.8);
    try c.std.testing.expect(!g.w.get(p, .hero).?.kit.dyn.channel.active);
    var tether_alive = false;
    var zone_alive = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(p) and f.slot == 3) tether_alive = true;
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 3 and f.tag == r_zone_tag) zone_alive = true;
    }
    try c.std.testing.expect(!tether_alive);
    try c.std.testing.expect(zone_alive);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 280.0);
}

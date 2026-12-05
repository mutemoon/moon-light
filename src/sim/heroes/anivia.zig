const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const std = c.std;

const egg_dur: f32 = 6.0;
const egg_cd: f32 = 240.0;

const q_width: f32 = 110.0;
const q_explode_r: f32 = 225.0;
const q_chill_dur: f32 = 3.0;

const w_dur: f32 = 5.0;
const w_pillar_r: f32 = 95.0;

const r_grow_time: f32 = 1.5;
const r_min_r: f32 = 200.0;
const r_max_r: f32 = 400.0;
const r_tether_r: f32 = 1000.0;
const r_tick_interval: f32 = 0.5;
const r_slow_dur: f32 = 1.0;

const chilled_tag: f32 = 777.0;

pub const def: data.HeroDef = .{
    .name = "艾尼维亚",
    .title = "冰晶凤凰",
    .role = "远程 · 阵地法师",
    .lore = "极北冰原的守望者，风雪聚散间执掌生死轮回。",
    .passive = .{ "寒霜涅槃", "受到致命伤害时化作冰蛋重生 6 秒，冷却 240 秒" },
    .base = .{
        .hp = 550,
        .mp = 495,
        .hp_regen = 1.1,
        .mp_regen = 1.6,
        .ad = 51,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 325,
        .range = 600,
    },
    .per = .{
        .hp = 96.04,
        .mp = 46.6,
        .hp_regen = 0.114,
        .mp_regen = 0.168,
        .ad = 3.3,
        .armor = 4.67,
        .mr = 1.35,
        .as_pct = 0.0168,
    },
    .projectile_speed = 1500,
    .abilities = .{
        .{
            .name = "寒冰闪耀",
            .desc = "发射穿刺冰球减速并施加「冰冷」，再按 Q 引爆造成范围魔法伤害与眩晕",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 11,
            .cd_per = 1,
            .mana = 80,
            .dmg = 50,
            .dmg_per = 20,
            .ap = 0.25,
            .dtype = .magic,
            .range = 1100,
            .radius = 225,
            .speed = 950,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "寒霜之墙",
            .desc = "在目标位置垂直召唤持续 5 秒的不可逾越冰墙并震退单位",
            .kind = .special,
            .style = .wall_field,
            .cd = 17,
            .mana = 70,
            .range = 1000,
            .radius = 600,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "霜冻",
            .desc = "向目标发射冰风造成魔法伤害；目标处于「冰冷」状态时造成双倍伤害",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 4,
            .mana = 50,
            .dmg = 55,
            .dmg_per = 25,
            .ap = 0.55,
            .dtype = .magic,
            .range = 600,
            .speed = 1600,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "冰川风暴",
            .desc = "开关引导扩大的暴风雪，1.5 秒成型后伤害大幅提升、强力减速并施加「冰冷」",
            .kind = .special,
            .style = .ult_control,
            .cd = 4,
            .cd_per = 1,
            .mana = 60,
            .dmg = 15,
            .dmg_per = 7.5,
            .ap = 0.0625,
            .dtype = .magic,
            .range = 750,
            .radius = 400,
            .windup = 0.10,
            .recover = 0.05,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff, .rylais },
};

fn isEgg(h: *const comp.Hero) bool {
    return h.kit.dyn.f[0] > 0;
}

fn qSlowAmt(h: *const comp.Hero) f32 {
    const r_rank = h.rank[3];
    return 0.20 + 0.10 * @as(f32, @floatFromInt(r_rank -| 1));
}

fn applyChilled(g: *Game, src: Entity, dst: Entity, dur: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.value == chilled_tag and x.src.eql(src)) {
            x.time = @max(x.time, dur);
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = chilled_tag, .time = dur, .src = src });
}

fn isChilled(g: *const Game, src: Entity, dst: Entity) bool {
    const b = g.w.get(dst, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.value == chilled_tag and x.time > 0 and x.src.eql(src)) return true;
    }
    return false;
}

fn detonateQ(g: *Game, e: Entity, h: *comp.Hero, at: Vec2) void {
    const orb = h.kit.dyn.ent[0];
    const q_rank = @max(@as(u8, 1), h.kit.dyn.u[2]);
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.ent[0] = .none;
    h.kit.dyn.u[1] = 0;
    h.kit.dyn.f[1] = 0;
    if (!orb.isNone()) g.w.kill(orb);

    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const qa = &data.hero(h.kind).abilities[0];
    const q2_dmg = 60.0 + 35.0 * @as(f32, @floatFromInt(q_rank - 1)) + 0.45 * st.ap;
    const stun_dur = 1.1 + 0.1 * @as(f32, @floatFromInt(q_rank - 1));
    const slow_amt = qSlowAmt(h);

    g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = q_explode_r, .a = qa, .src = e } });
    const hits = c.effect.queryCircle(g, e, u.team, at, q_explode_r, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = q2_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = qa.style });
        _ = c.effect.applyCc(g, e, dst, .stun, stun_dur, 1.0);
        _ = c.effect.applyCc(g, e, dst, .slow, q_chill_dur, slow_amt);
        applyChilled(g, e, dst, q_chill_dur);
    }
}

fn stopStorm(g: *Game, e: Entity, h: *comp.Hero, bonus_tick: bool) void {
    if (h.kit.dyn.u[3] == 0) return;
    const fidx: usize = h.kit.dyn.u[4];
    const storm_pos = h.kit.dyn.pt[0];
    const elapsed = h.kit.dyn.f[2];
    h.kit.dyn.u[3] = 0;
    h.kit.dyn.f[2] = 0;
    h.kit.dyn.f[3] = 0;

    if (fidx < g.fields.list.len) {
        const f = &g.fields.list[fidx];
        if (f.kind == .ground_zone and f.owner.eql(e)) f.* = .{};
    }

    const r_rank = @max(@as(u8, 1), h.rank[3]);
    const st = g.w.get(e, .stats) orelse return;
    const ra = &data.hero(h.kind).abilities[3];
    if (bonus_tick and elapsed >= r_grow_time) {
        dealStormTick(g, e, h, st.*, ra, storm_pos, r_max_r, true);
    }
    h.cd[3] = ra.cooldown(r_rank, st.*);
    h.cd_max[3] = h.cd[3];
}

fn dealStormTick(g: *Game, e: Entity, h: *const comp.Hero, st: data.Stats, ra: *const data.Ability, storm_pos: Vec2, radius: f32, full: bool) void {
    const u = g.w.get(e, .unit) orelse return;
    const r_rank = @max(@as(u8, 1), h.rank[3]);
    const base_dmg = ra.damage(r_rank, st);
    const tick_dmg = if (full) base_dmg * 3.0 else base_dmg;
    const base_slow = 0.20 + 0.10 * @as(f32, @floatFromInt(r_rank - 1));
    const slow_amt = if (full) base_slow * 1.5 else base_slow;

    g.emit(.{ .area = .{ .p = storm_pos, .dir = 0, .radius = radius, .a = ra, .src = e } });
    const hits = c.effect.queryCircle(g, e, u.team, storm_pos, radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
        _ = c.effect.applyCc(g, e, dst, .slow, r_slow_dur, slow_amt);
        if (full) applyChilled(g, e, dst, q_chill_dur);
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const base = data.hero(h.kind).abilities[slot].mana;
    const r: f32 = @floatFromInt(h.rank[slot] -| 1);
    return switch (slot) {
        0 => base + 5.0 * r,
        else => base,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (!isEgg(h)) return;
    const bonus = c.effect.levelLerp(h.level, -40.0, 20.0);
    s.armor += bonus;
    s.mr += bonus;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (isEgg(h)) return false;
    if (slot == 2) {
        const my_pos = c.posOf(g, e);
        const a = &data.hero(h.kind).abilities[2];
        if (cursor) |cur| {
            const target = pickTargetNearCursor(g, e, my_pos, cur, a.range + 60.0);
            return !target.isNone();
        }
        return !c.nearestEnemy(g, e, my_pos, a.range).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, _: Vec2) bool {
    if (isEgg(h)) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    if (slot == 0 and h.kit.dyn.u[0] == 1) {
        const orb = h.kit.dyn.ent[0];
        if (!orb.isNone()) {
            if (g.w.get(orb, .pos)) |opos| {
                detonateQ(g, e, h, opos.p);
                return true;
            }
        }
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.ent[0] = .none;
        return false;
    }
    if (slot == 3 and h.kit.dyn.u[3] == 1) {
        if (h.kit.dyn.f[2] >= 0.25) {
            stopStorm(g, e, h, true);
        }
        return true;
    }
    return false;
}

fn pickTargetNearCursor(g: *Game, src: Entity, origin: Vec2, cursor: Vec2, range: f32) Entity {
    const team = c.teamOf(g, src);
    var best: Entity = .none;
    var best_cur_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(origin) - u.radius > range) continue;
        const cd = p.dist(cursor);
        if (cd < best_cur_d) {
            best_cur_d = cd;
            best = r.e;
        }
    }
    return best;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    if (isEgg(h)) return;
    const u = g.w.get(e, .unit) orelse return;
    const my_pos = c.posOf(g, e);
    const a = ctx.spell.def;

    switch (ctx.spell.origin_slot) {
        0 => {
            const orb = c.fireBolt(g, e, ctx.cursor, a, ctx.dmg, a.speed, a.range, q_width, true);
            h.kit.dyn.ent[0] = orb;
            h.kit.dyn.u[0] = 1;
            h.kit.dyn.u[1] = 0;
            h.kit.dyn.u[2] = ctx.spell.rank;
            h.kit.dyn.f[1] = a.range + 1.0;
        },
        1 => {
            const to = ctx.cursor.sub(my_pos);
            const dir = c.dirTo(my_pos, ctx.cursor);
            const center = g.nav.snap(my_pos.add(dir.mul(@min(to.len(), a.range))));
            const perp = Vec2.init(-dir.y, dir.x);
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const wall_width = 600.0 + 50.0 * @as(f32, @floatFromInt(r_idx));
            const count: usize = 4 + r_idx;
            const span = @max(0.0, wall_width - 2.0 * w_pillar_r);

            var pillars: [8]Vec2 = undefined;
            for (0..count) |i| {
                const frac: f32 = if (count <= 1) 0.5 else @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(count - 1));
                const offset = (frac - 0.5) * span;
                const p_pos = center.add(perp.mul(offset));
                pillars[i] = p_pos;
                _ = g.fields.spawnTerrainWall(g, e, u.team, p_pos, w_pillar_r, w_dur);
            }

            var uq = g.w.query(&.{ .unit, .pos, .health, .mover });
            while (uq.next()) |ur| {
                const tu = ur.get(.unit);
                if (!tu.alive or tu.kind.structure() or c.kits.realmIsolated(g, e, ur.e)) continue;
                const up = ur.get(.pos).p;
                var hit_wall = false;
                for (pillars[0..count]) |pp| {
                    if (up.dist(pp) <= w_pillar_r + tu.radius) {
                        hit_wall = true;
                        break;
                    }
                }
                if (!hit_wall) continue;
                const side: f32 = if (up.sub(center).dot(dir) >= 0) -1.0 else 1.0;
                const push_origin = up.add(dir.mul(side * 60.0));
                c.effect.displaceUnit(g, ur.e, push_origin, w_pillar_r + 25.0);
            }
            g.emit(.{ .area = .{ .p = center, .dir = dir.angle(), .radius = wall_width * 0.5, .a = a, .src = e } });
        },
        2 => {
            var target = pickTargetNearCursor(g, e, my_pos, ctx.cursor, a.range + 60.0);
            if (target.isNone()) target = c.nearestEnemy(g, e, my_pos, a.range);
            if (target.isNone()) return;
            const final_dmg = if (isChilled(g, e, target)) ctx.dmg * 2.0 else ctx.dmg;
            _ = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = my_pos,
                .target = target,
                .speed = a.speed,
                .dmg = final_dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = a,
                .color = a.color,
                .size = 24,
            });
        },
        3 => {
            if (h.kit.dyn.u[3] == 1) stopStorm(g, e, h, false);
            const to = ctx.cursor.sub(my_pos);
            const dir = c.dirTo(my_pos, ctx.cursor);
            const storm_pos = my_pos.add(dir.mul(@min(to.len(), a.range)));
            const fidx = g.fields.spawnGroundZone(e, u.team, storm_pos, r_min_r, 60.0, r_tick_interval, 0.0, .magic) orelse return;
            h.kit.dyn.u[3] = 1;
            h.kit.dyn.u[4] = @intCast(fidx);
            h.kit.dyn.f[2] = 0;
            h.kit.dyn.f[3] = 0;
            h.kit.dyn.pt[0] = storm_pos;
            dealStormTick(g, e, h, ctx.stats, a, storm_pos, r_min_r, false);
        },
        else => {},
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, _: f32, _: f32, _: data.DamageType) void {
    const hp = g.w.get(e, .health) orelse return;
    if (hp.hp > 0) return;
    if (isEgg(h) or h.kit.dyn.perm_f > 0) return;

    stopStorm(g, e, h, false);
    hp.hp = hp.max;
    h.kit.dyn.f[0] = egg_dur;
    h.kit.dyn.perm_f = egg_cd;
    h.cast = .{};
    h.cast_lock = 0;
    h.queued = null;
    h.recall = 0;

    if (g.w.get(e, .order)) |o| o.* = .{};
    if (g.w.get(e, .attack)) |at| at.windup = 0;
    if (g.w.get(e, .mover)) |m| {
        m.dash_t = 0;
        m.dash_slot = 255;
        c.movement.stop(m);
    }
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .suppress, .value = 1.0, .time = egg_dur, .src = e });
    }
    g.flash(c.posOf(g, e), e, .lifeline);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.perm_f > 0) h.kit.dyn.perm_f = @max(0.0, h.kit.dyn.perm_f - c.dt);

    // Rebirth (Egg) countdown
    if (isEgg(h)) {
        h.kit.dyn.f[0] -= c.dt;
        if (h.kit.dyn.f[0] <= 0) {
            h.kit.dyn.f[0] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.suppress);
            g.flash(c.posOf(g, e), e, .level);
        } else {
            if (g.w.get(e, .buffs)) |b| {
                if (!b.has(.suppress)) b.add(.{ .kind = .suppress, .value = 1.0, .time = h.kit.dyn.f[0], .src = e });
            }
        }
    }

    // Q pass-through chill/slow & auto-detonate at max range
    if (h.kit.dyn.u[0] == 1) {
        const orb = h.kit.dyn.ent[0];
        if (!orb.isNone()) {
            if (g.w.get(orb, .proj)) |p| {
                const seen = h.kit.dyn.u[1];
                const nh = p.nhits;
                if (nh > seen) {
                    const slow_amt = qSlowAmt(h);
                    for (p.hits[seen..nh]) |dst| {
                        _ = c.effect.applyCc(g, e, dst, .slow, q_chill_dur, slow_amt);
                        applyChilled(g, e, dst, q_chill_dur);
                    }
                    h.kit.dyn.u[1] = nh;
                }
                if (p.left <= 0) {
                    detonateQ(g, e, h, c.posOf(g, orb));
                } else if (p.left >= h.kit.dyn.f[1] - 0.001) {
                    h.kit.dyn.u[0] = 0;
                    h.kit.dyn.ent[0] = .none;
                    h.kit.dyn.u[1] = 0;
                    h.kit.dyn.f[1] = 0;
                } else {
                    h.kit.dyn.f[1] = p.left;
                }
            } else {
                h.kit.dyn.u[0] = 0;
                h.kit.dyn.ent[0] = .none;
                h.kit.dyn.u[1] = 0;
                h.kit.dyn.f[1] = 0;
            }
        } else {
            h.kit.dyn.u[0] = 0;
        }
    }

    // R Glacial Storm active tick, growth, and mana drain
    if (h.kit.dyn.u[3] == 1) {
        const b = g.w.get(e, .buffs);
        const cc_blocked = if (b) |bf| c.effect.blocksCast(bf) else false;
        const storm_pos = h.kit.dyn.pt[0];
        const r_rank = @max(@as(u8, 1), h.rank[3]);
        const mana_rate = (35.0 + 10.0 * @as(f32, @floatFromInt(r_rank - 1))) * c.dt;

        if (isEgg(h) or cc_blocked or c.posOf(g, e).dist(storm_pos) > r_tether_r or h.mp < mana_rate) {
            stopStorm(g, e, h, false);
            return;
        }

        h.mp -= mana_rate;
        h.kit.dyn.f[2] += c.dt;
        const elapsed = h.kit.dyn.f[2];
        const grow = @min(1.0, elapsed / r_grow_time);
        const cur_r = r_min_r + (r_max_r - r_min_r) * grow;
        const full = elapsed >= r_grow_time;

        const fidx: usize = h.kit.dyn.u[4];
        if (fidx < g.fields.list.len and g.fields.list[fidx].kind == .ground_zone and g.fields.list[fidx].owner.eql(e)) {
            g.fields.list[fidx].radius = cur_r;
            g.fields.list[fidx].left = 1.0;
        }

        h.kit.dyn.f[3] += c.dt;
        if (h.kit.dyn.f[3] >= r_tick_interval) {
            h.kit.dyn.f[3] -= r_tick_interval;
            const st = g.w.get(e, .stats).?.*;
            const ra = &data.hero(h.kind).abilities[3];
            dealStormTick(g, e, h, st, ra, storm_pos, cur_r, full);
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (isEgg(h)) return false;
    if (slot == 0 and h.kit.dyn.u[0] == 1) {
        const orb = h.kit.dyn.ent[0];
        if (!orb.isNone() and c.posOf(g, orb).dist(tp) <= q_explode_r - 20.0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        }
        return false;
    }
    if (slot == 3 and h.kit.dyn.u[3] == 1) {
        if (tp.dist(h.kit.dyn.pt[0]) > r_max_r + 60.0 and h.kit.dyn.f[2] >= 0.3) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        }
        return false;
    }
    if (slot == 1) {
        if (dist <= a.range * 0.85) {
            const behind = tp.add(c.dirTo(p, tp).mul(110.0));
            g.command(e, .{ .cast = .{ .slot = 1, .at = behind } });
            return true;
        }
        return false;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "anivia Q2 stuns and chills, E deals double damage to chilled target" {
    const g = try c.testDuel(.anivia);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp_start = g.w.get(foe, .health).?.hp;
    // Unchilled E baseline
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.7);
    const unchilled_dmg = hp_start - g.w.get(foe, .health).?.hp;
    try std.testing.expect(unchilled_dmg > 50);

    // Wait for E CD, then Q1 -> Q2 detonate (stun + chilled) -> E (2x damage)
    c.runSim(g, 4.0);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    const hp_before_q = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.55);
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    const hp_before_e2 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp_before_q - hp_before_e2 > 100);
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.7);
    const chilled_dmg = hp_before_e2 - g.w.get(foe, .health).?.hp;
    try std.testing.expect(chilled_dmg > unchilled_dmg * 1.8);
}

test "anivia W spawns terrain wall and R grows to chill and slow" {
    const g = try c.testDuel(.anivia);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const wall_pos: Vec2 = .{ .x = 6800, .y = 7000 };
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 1, .at = wall_pos } });
    c.runSim(g, 0.4);
    try std.testing.expect(!g.nav.walkable(wall_pos));

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 2.1);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 80);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // Toggle R off
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expectEqual(@as(u8, 0), g.w.get(p, .hero).?.kit.dyn.u[3]);
    try std.testing.expect(g.w.get(p, .hero).?.cd[3] > 0.5);
}

test "anivia passive rebirth enters egg on lethal damage and revives after 6s" {
    const g = try c.testDuel(.anivia);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp = g.w.get(p, .health).?;
    hp.hp = 10;
    g.hit(.{ .src = foe, .dst = p, .amount = 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    g.tick();

    const h = g.w.get(p, .hero).?;
    try std.testing.expect(g.w.get(p, .unit).?.alive);
    try std.testing.expect(h.kit.dyn.f[0] > 5.0);
    try std.testing.expect(h.kit.dyn.perm_f > 230.0);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.suppress));

    c.runSim(g, 6.2);
    try std.testing.expect(g.w.get(p, .unit).?.alive);
    try std.testing.expectEqual(@as(f32, 0), h.kit.dyn.f[0]);
    try std.testing.expect(!g.w.get(p, .buffs).?.has(.suppress));
}

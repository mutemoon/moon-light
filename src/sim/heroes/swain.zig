//! Swain (斯维因) — The Noxian Grand General. Clean-room implementation from `docs/wiki/swain.md`.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;

const q_range: f32 = 725;
const q_bolt_count: usize = 5;
const q_bolt_step: f32 = 0.16;
const q_bolt_half_width: f32 = 34;

const w_base_range: f32 = 5500;
const w_range_per_rank: f32 = 500;
const w_radius: f32 = 325;
const w_delay: f32 = 1.5;
const w_vision_dur: f32 = 2.0;
const w_slow_amt: f32 = 0.50;
const w_slow_dur: f32 = 1.5;

const e_range: f32 = 850;
const e_speed: f32 = 1150;
const e_width: f32 = 85;
const e_detonate_radius: f32 = 175;
const e_root_dur: f32 = 1.5;
const e_pull_dist: f32 = 260;

const r_radius: f32 = 650;
const r_tick_interval: f32 = 0.25;
const r_drain_with_hero: f32 = 10.0;
const r_drain_empty: f32 = 15.0;
const r_takedown_energy: f32 = 50.0;

const frag_dur: f32 = 16.0;
const frag_hp_bonus: f32 = 15.0;
const frag_heal_pct: f32 = 0.06;
const frag_collect_radius: f32 = 260.0;
const frag_vision_radius: f32 = 280.0;

// DynState layout:
// f[0] = R demon energy (0..100)
// f[1] = R pulse accumulator
// f[2] = W pending delay timer
// f[3] = W pending damage
// f[4..7] = Soul fragment timers (3 slots)
// f[8] = W vision timer
// f[10] = E snapshot damage
// f[11] = E full cooldown (for recast window)
// u[0] = R active flag (0/1)
// u[1] = R snapshot rank
// ent[0] = E active boomerang projectile
// ent[1] = E primary rooted target
// pt[0..3] = Soul fragment positions (0..2)
// pt[3] = W eye target position
// perm_f = permanent bonus max HP from Soul Fragments
// perm_u = total Soul Fragments collected

pub const def: data.HeroDef = .{
    .name = "斯维因",
    .title = "诺克萨斯统领",
    .role = "法师",
    .lore = "执掌暗影恶魔之力的诺克萨斯统领，收集灵魂碎片强化躯体，并以恶魔升华主宰战场。",
    .passive = .{ "饥饿之鸦", "敌人死亡时掉落持续16秒的灵魂碎片，收集后回复6%最大生命值并永久+15最大生命值；W与E命中敌方英雄亦可夺取碎片。" },
    .base = .{
        .hp = 595,
        .mp = 468,
        .hp_regen = 1.4,
        .mp_regen = 2.0,
        .ad = 58,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 525,
    },
    .per = .{
        .hp = 99,
        .mp = 29,
        .hp_regen = 0.14,
        .mp_regen = 0.16,
        .ad = 2.7,
        .armor = 5.2,
        .mr = 1.3,
        .as_pct = 0.021,
    },
    .projectile_speed = 1800,
    .visual_base = .soot,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .riftmaker, .rylais, .zhonyas, .spirit_visage },
    .abilities = .{
        .{
            .name = "死亡之手",
            .desc = "释放五道邪能冲击波造成魔法伤害；命中同一目标的后续冲击波额外造成25%伤害",
            .kind = .special,
            .style = .soot_q,
            .cd = 7,
            .cd_per = 1,
            .mana = 40,
            .dmg = 60,
            .dmg_per = 30,
            .ap = 0.45,
            .dtype = .magic,
            .range = q_range,
            .radius = 0.4,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "帝国视界",
            .desc = "在目标位置召唤恶魔之眼提供2秒视野，1.5秒后造成魔法伤害并减速50%",
            .kind = .special,
            .style = .soot_w,
            .cd = 22,
            .cd_per = 1,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.60,
            .dtype = .magic,
            .range = w_base_range,
            .radius = w_radius,
            .delay = w_delay,
            .cc = .slow,
            .cc_amt = w_slow_amt,
            .cc_dur = w_slow_dur,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "永动",
            .desc = "发射折返恶魔波浪，折返命中时造成魔法伤害并束缚1.5秒；重施可将受控敌人拉回",
            .kind = .special,
            .style = .soot_e,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 90,
            .dmg_per = 40,
            .ap = 0.70,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .cc = .root,
            .cc_dur = e_root_dur,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "恶魔升华",
            .desc = "释放恶魔之力持续伤害周围敌人并治疗自身，直到恶魔能量耗尽；参与击杀可延长持续时间",
            .kind = .special,
            .style = .soot_r,
            .cd = 120,
            .mana = 100,
            .dmg = 7.5,
            .dmg_per = 5.0,
            .ap = 0.02,
            .dtype = .magic,
            .range = r_radius,
            .radius = r_radius,
            .windup = 0.2,
            .recover = 0.1,
        },
    },
};

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    s.hp += c.dynConst(h).perm_f;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r = h.rank[if (slot < 4) slot else 0];
    const step: f32 = @floatFromInt(r -| 1);
    return switch (slot) {
        0 => 40 + 5 * step,
        1 => 60 + 5 * step,
        2 => if (c.dynConst(h).recast.active()) 0 else 50 + 5 * step,
        3 => 100,
        else => 0,
    };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    if (slot == 3 and c.dynConst(h).u[0] == 1) return false;
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    const d = c.dyn(h);
    if (slot != 2 or !d.recast.active()) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;

    const my_pos = c.posOf(g, e);
    const primary = d.ent[1];
    var pulled_hero = false;

    if (!primary.isNone() and g.aliveUnit(primary) != null) {
        c.effect.displaceUnit(g, primary, my_pos, -e_pull_dist);
        if (g.w.get(primary, .unit)) |u| if (u.kind == .hero) {
            pulled_hero = true;
        };
    }

    const nearby = c.effect.queryCircle(g, e, c.teamOf(g, e), my_pos, 1100, .{});
    for (nearby.slice()) |dst| {
        if (dst.eql(primary)) continue;
        const tb = g.w.get(dst, .buffs) orelse continue;
        const rooted_by_me = for (tb.list) |x| {
            if (x.kind == .root and x.time > 0 and x.src.eql(e)) break true;
        } else false;
        if (!rooted_by_me) continue;
        c.effect.displaceUnit(g, dst, my_pos, -e_pull_dist);
        if (g.w.get(dst, .unit)) |u| if (u.kind == .hero) {
            pulled_hero = true;
        };
    }

    if (pulled_hero and !primary.isNone()) {
        dropFragment(g, h, c.posOf(g, primary));
    }

    const rem_cd = @max(0.0, d.recast.full_cd - d.recast.elapsed);
    d.recast.reset();
    d.ent[1] = .none;
    h.cd[2] = rem_cd;
    h.cd_max[2] = @max(1.0, d.f[11]);
    g.fx(my_pos, .{ .kind = .ring, .dur = 0.25, .radius = 220, .color = data.hero(h.kind).color });
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    switch (ctx.slot) {
        0 => castQ(ctx),
        1 => castW(ctx),
        2 => castE(ctx),
        3 => castR(ctx),
        else => {},
    }
}

fn castQ(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const my_pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const base_angle = c.dirTo(my_pos, ctx.cursor).angle();

    var hit_ents: [32]Entity = @splat(.none);
    var hit_counts: [32]u8 = @splat(0);
    var hit_len: usize = 0;

    for (0..q_bolt_count) |i| {
        const offset = (@as(f32, @floatFromInt(i)) - 2.0) * q_bolt_step;
        const angle = base_angle + offset;
        const list = c.effect.queryRect(g, e, team, my_pos, angle, q_range, q_bolt_half_width, .{});
        for (list.slice()) |dst| {
            var found_idx: ?usize = null;
            for (hit_ents[0..hit_len], 0..) |seen, idx| {
                if (seen.eql(dst)) {
                    found_idx = idx;
                    break;
                }
            }
            if (found_idx) |idx| {
                hit_counts[idx] +|= 1;
            } else if (hit_len < hit_ents.len) {
                hit_ents[hit_len] = dst;
                hit_counts[hit_len] = 1;
                hit_len += 1;
            }
        }
    }

    for (0..hit_len) |idx| {
        const mult = 1.0 + 0.25 * @as(f32, @floatFromInt(hit_counts[idx] - 1));
        g.hit(.{
            .src = e,
            .dst = hit_ents[idx],
            .amount = ctx.dmg * mult,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = ctx.spell.def.style,
        });
    }

    g.fx(my_pos, .{ .kind = .cone, .dur = 0.28, .radius = q_range, .dir = base_angle, .width = 0.72, .color = ctx.spell.def.color });
}

fn castW(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const my_pos = c.posOf(g, e);
    const max_r = w_base_range + w_range_per_rank * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
    const delta = ctx.cursor.sub(my_pos);
    const dist = delta.len();
    const target_p = if (dist > max_r and dist > 1e-4) my_pos.add(delta.mul(max_r / dist)) else ctx.cursor;

    d.pt[3] = target_p;
    d.f[2] = w_delay;
    d.f[3] = ctx.dmg;
    d.f[8] = w_vision_dur;

    g.fx(target_p, .{ .kind = .ring, .dur = w_delay, .radius = w_radius, .color = ctx.spell.def.color });
}

fn castE(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const my_pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const dir = c.dirTo(my_pos, ctx.cursor);
    const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;

    d.f[10] = ctx.dmg;
    d.f[11] = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
    d.ent[1] = .none;
    d.ent[0] = c.projectile.spawnBoomerang(g, .{
        .src = e,
        .team = team,
        .start = my_pos.add(dir.mul(rad)),
        .dir = dir,
        .speed = e_speed,
        .range = e_range,
        .width = e_width,
        .dmg = 0,
        .return_dmg = ctx.dmg,
        .dtype = .magic,
        .return_dtype = .magic,
        .pierce = true,
        .ability = null,
        .color = ctx.spell.def.color,
    });
}

fn castR(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    d.u[0] = 1;
    d.u[1] = ctx.spell.rank;
    d.f[0] = 100.0;
    d.f[1] = 0.0;
    ctx.g.fx(c.posOf(ctx.g, ctx.e), .{ .kind = .ring, .dur = 0.4, .radius = r_radius, .color = ctx.spell.def.color });
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    tickFragments(g, e, d, my_pos, team);
    tickW(g, e, h, d, team);
    tickE(g, e, h, d, team);
    tickR(g, e, h, d, my_pos, team);
}

fn tickFragments(g: *Game, e: Entity, d: *c.kits.DynState, my_pos: Vec2, team: u8) void {
    for (0..3) |i| {
        if (d.f[4 + i] <= 0) continue;
        d.f[4 + i] -= c.dt;
        const fp = d.pt[i];
        revealArea(g, e, team, fp, frag_vision_radius, 0.2);

        if (fp.dist(my_pos) <= frag_collect_radius) {
            d.f[4 + i] = 0;
            collectFragment(g, e, d);
        }
    }
}

fn tickW(g: *Game, e: Entity, h: *comp.Hero, d: *c.kits.DynState, team: u8) void {
    if (d.f[8] > 0) {
        d.f[8] = @max(0.0, d.f[8] - c.dt);
        revealArea(g, e, team, d.pt[3], w_radius + 50, 0.25);
    }
    if (d.f[2] <= 0) return;
    d.f[2] -= c.dt;
    if (d.f[2] > 0) return;

    d.f[2] = 0;
    const center = d.pt[3];
    const targets = c.effect.queryCircle(g, e, team, center, w_radius, .{});
    var hit_hero = false;
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[3], .dtype = .magic, .flags = .{ .ability = true }, .style = .soot_w });
        _ = c.effect.applyCc(g, e, dst, .slow, w_slow_dur, w_slow_amt);
        if (g.w.get(dst, .unit)) |u| {
            u.reveal = @max(u.reveal, w_vision_dur);
            if (u.kind == .hero) hit_hero = true;
        }
    }
    if (hit_hero) dropFragment(g, h, center);
    g.fx(center, .{ .kind = .burst, .dur = 0.35, .radius = w_radius, .color = data.hero(h.kind).color });
}

fn tickE(g: *Game, e: Entity, h: *comp.Hero, d: *c.kits.DynState, team: u8) void {
    if (!d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .proj)) |p| {
            if (p.mode == .boomerang_back and p.nhits > 0) {
                const first = p.hits[0];
                const center = c.posOf(g, first);
                const burst = c.effect.queryCircle(g, e, team, center, e_detonate_radius, .{});
                for (burst.slice()) |dst| {
                    const already_hit = for (p.hits[0..p.nhits]) |seen| {
                        if (seen.eql(dst)) break true;
                    } else false;
                    if (!already_hit) {
                        g.hit(.{ .src = e, .dst = dst, .amount = d.f[10], .dtype = .magic, .flags = .{ .ability = true }, .style = .soot_e });
                    }
                    _ = c.effect.applyCc(g, e, dst, .root, e_root_dur, 0);
                }
                d.ent[1] = first;
                g.w.kill(d.ent[0]);
                d.ent[0] = .none;
                d.recast.arm(d.f[11], e_root_dur, 2);
                h.cd[2] = 0;
                g.fx(center, .{ .kind = .burst, .dur = 0.3, .radius = e_detonate_radius, .color = data.hero(h.kind).color });
            }
        } else {
            d.ent[0] = .none;
        }
    }

    if (d.recast.tick(c.dt)) |cd| {
        h.cd[2] = @max(0.0, cd - e_root_dur);
        d.ent[1] = .none;
    }
}

fn tickR(g: *Game, e: Entity, h: *comp.Hero, d: *c.kits.DynState, my_pos: Vec2, team: u8) void {
    if (d.u[0] == 0) return;

    const targets = c.effect.queryCircle(g, e, team, my_pos, r_radius, .{});
    var has_hero = false;
    for (targets.slice()) |dst| {
        if (g.w.get(dst, .unit)) |u| if (u.kind == .hero) {
            has_hero = true;
            break;
        };
    }

    const drain = if (has_hero) r_drain_with_hero else r_drain_empty;
    d.f[0] -= drain * c.dt;

    d.f[1] -= c.dt;
    if (d.f[1] <= 0) {
        d.f[1] += r_tick_interval;
        const st = g.w.get(e, .stats).?.*;
        const rank = @max(@as(u8, 1), d.u[1]);
        const r_step: f32 = @floatFromInt(rank - 1);
        const dmg_tick = 7.5 + 5.0 * r_step + 0.02 * st.ap;

        const hd = data.hero(h.kind);
        const base_hp = hd.base.hp + hd.per.hp * @as(f32, @floatFromInt(h.level -| 1));
        const bonus_hp = @max(0.0, st.hp - base_hp);
        const heal_tick = 7.5 + 7.5 * r_step + 0.025 * st.ap + 0.0075 * bonus_hp;

        for (targets.slice()) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg_tick, .dtype = .magic, .flags = .{ .ability = true }, .style = .soot_r });
            const is_hero = if (g.w.get(dst, .unit)) |u| u.kind == .hero else false;
            const heal_amt = if (is_hero) heal_tick else heal_tick * 0.20;
            _ = c.effect.healUnit(g, e, e, heal_amt);
        }
        g.fx(my_pos, .{ .kind = .ring, .dur = 0.25, .radius = r_radius, .color = hd.color });
    }

    if (d.f[0] <= 0) {
        d.u[0] = 0;
        d.f[0] = 0;
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = killer;
    if (victim_kind == .hero) return;
    dropFragment(g, kh, c.posOf(g, victim));
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const kh = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(kh);
    dropFragment(g, kh, c.posOf(g, victim));
    if (d.u[0] == 1) {
        d.f[0] = @min(100.0, d.f[0] + r_takedown_energy);
    }
}

fn dropFragment(g: *Game, h: *comp.Hero, pos: Vec2) void {
    const d = c.dyn(h);
    var slot: usize = 0;
    var oldest: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.f[4 + i] <= 0) {
            slot = i;
            break;
        }
        if (d.f[4 + i] < oldest) {
            oldest = d.f[4 + i];
            slot = i;
        }
    }
    d.pt[slot] = pos;
    d.f[4 + slot] = frag_dur;
    g.fx(pos, .{ .kind = .burst, .dur = 0.4, .radius = 70, .color = data.hero(h.kind).color });
}

fn collectFragment(g: *Game, e: Entity, d: *c.kits.DynState) void {
    d.perm_f += frag_hp_bonus;
    d.perm_u +|= 1;
    if (g.w.get(e, .health)) |hp| {
        hp.max += frag_hp_bonus;
        _ = c.effect.healUnit(g, e, e, hp.max * frag_heal_pct);
    }
    if (d.u[0] == 1) {
        d.f[0] = @min(100.0, d.f[0] + 15.0);
    }
}

fn revealArea(g: *Game, src: Entity, team: u8, center: Vec2, radius: f32, dur: f32) void {
    const enemies = c.effect.queryCircle(g, src, team, center, radius, .{});
    for (enemies.slice()) |dst| {
        if (g.w.get(dst, .unit)) |u| {
            u.reveal = @max(u.reveal, dur);
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    const d = c.dynConst(h);
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (d.u[0] == 0 and dist <= r_radius * 0.92 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85 or dist <= 450)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        2 => if (d.recast.active()) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        } else if (dist <= e_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        0 => if (dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.1)) } });
            return true;
        },
        1 => {
            const w_r = w_base_range + w_range_per_rank * @as(f32, @floatFromInt(h.rank[1] -| 1));
            if (dist <= @min(w_r, 2000) and (dist > 350 or ehp.hp < ehp.max * 0.7)) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.6)) } });
                return true;
            }
        },
        else => return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp),
    }
    return false;
}

test "Swain passive Soul Fragments heal and grant permanent max HP" {
    const g = try c.testDuel(.swain);
    defer g.destroy();

    const h = g.w.get(g.player, .hero).?;
    const st = g.w.get(g.player, .stats).?;
    h.mp = st.mp;
    const base_max = g.w.get(g.player, .health).?.max;

    const my_pos = c.posOf(g, g.player);
    const creep = g.spawnMinion(.melee, 1, 1, my_pos.add(.{ .x = 120, .y = 0 }), false);
    g.tick();
    g.w.get(g.player, .health).?.hp = base_max * 0.5;

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, creep) } });
    c.runSim(g, 0.5);
    // Finish off creep if still alive, then tick so fragment is collected within 260u.
    if (g.aliveUnit(creep) != null) {
        g.hit(.{ .src = g.player, .dst = creep, .amount = 5000, .dtype = .true_damage, .flags = .{ .ability = true } });
    }
    c.runSim(g, 0.25);

    try std.testing.expect(c.dynConst(h).perm_u >= 1);
    try std.testing.expect(c.dynConst(h).perm_f >= frag_hp_bonus);
    try std.testing.expect(g.w.get(g.player, .health).?.max > base_max);
    try std.testing.expect(g.w.get(g.player, .health).?.hp > base_max * 0.5);
}

test "Swain Q deals multi-bolt bonus damage and W delays, damages, and slows" {
    const g = try c.testDuel(.swain);
    defer g.destroy();

    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    const my_pos = c.posOf(g, g.player);
    g.teleport(foe, my_pos.add(.{ .x = 160, .y = 0 }));
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    const dmg_close = hp_before - g.w.get(foe, .health).?.hp;
    // Level-18 rank-5 Q is 180 base; multiple bolts close up must deal > 200 raw before/after lvl-18 MR (~52 MR -> ~1.52x mit).
    try std.testing.expect(dmg_close > 150);

    // Wait past cast_lock, then test W at long range (>1200u) along mid lane.
    c.runSim(g, 0.2);
    const far_pos = my_pos.add(.{ .x = 900, .y = 900 });
    g.teleport(foe, far_pos);
    g.tick();
    const hp_pre_w = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = far_pos } });
    c.runSim(g, 1.0);
    // Before 1.5s delay expires, W has not damaged yet.
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.slow));
    c.runSim(g, 0.9);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_pre_w);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "Swain E boomerang roots on return and E2 recasts pull" {
    const g = try c.testDuel(.swain);
    defer g.destroy();

    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    const my_pos = c.posOf(g, g.player);
    g.teleport(foe, my_pos.add(.{ .x = 500, .y = 0 }));
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = my_pos.add(.{ .x = 800, .y = 0 }) } });
    c.runSim(g, 1.45);
    g.w.flush();

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expect(c.dynConst(h).recast.active());

    const dist_before_pull = c.posOf(g, foe).dist(my_pos);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.3);

    try std.testing.expect(c.posOf(g, foe).dist(my_pos) < dist_before_pull - 150);
    try std.testing.expect(!c.dynConst(h).recast.active());
}

test "Swain R Demonic Ascension drains nearby enemies and heals Swain" {
    const g = try c.testDuel(.swain);
    defer g.destroy();

    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    const my_pos = c.posOf(g, g.player);
    g.teleport(foe, my_pos.add(.{ .x = 300, .y = 0 }));
    g.tick();

    const hp = g.w.get(g.player, .health).?;
    hp.hp = hp.max * 0.4;
    const swain_hp_before = hp.hp;
    const foe_hp_before = g.w.get(foe, .health).?.hp;

    g.command(g.player, .{ .cast = .{ .slot = 3, .at = my_pos } });
    c.runSim(g, 1.5);

    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[0]);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(hp.hp > swain_hp_before);
}

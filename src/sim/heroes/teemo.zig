//! Teemo (The Swift Scout) — clean-room kit implementation from `docs/wiki/teemo.md`.
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const passive_stealth_delay: f32 = 1.5;
const passive_as_dur: f32 = 3.0;

const q_range: f32 = 680;
const q_speed: f32 = 1500;

const w_active_dur: f32 = 3.0;

const e_dur: f32 = 4.0;
const e_monster_mult: f32 = 1.6;
const e_max_stacks: f32 = 5.0;

const r_trap_radius: f32 = 160;
const r_arm_time: f32 = 1.0;
const r_fuse_dur: f32 = 0.22;
const r_trap_dur: f32 = 300.0;
const r_slow_dur: f32 = 4.0;
const r_bounce_trigger: f32 = 130.0;
const r_trap_tag: u8 = 84;

const q_hero_abilities = blk: {
    var arr: [5]c.data.Ability = undefined;
    for (&arr, 0..) |*a, i| {
        a.* = .{
            .name = "致盲",
            .desc = "致盲目标",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 7,
            .mana = 70,
            .dtype = .magic,
            .cc = .blind,
            .cc_dur = 2.0 + 0.25 * @as(f32, @floatFromInt(i)),
        };
    }
    break :blk arr;
};

const q_minion_abilities = blk: {
    var arr: [5]c.data.Ability = undefined;
    for (&arr, 0..) |*a, i| {
        a.* = .{
            .name = "致盲",
            .desc = "致盲非英雄目标",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 7,
            .mana = 70,
            .dtype = .magic,
            .cc = .blind,
            .cc_dur = 2.0 * (2.0 + 0.25 * @as(f32, @floatFromInt(i))),
        };
    }
    break :blk arr;
};

pub const def: c.data.HeroDef = .{
    .name = "提莫",
    .title = "迅捷斥候",
    .role = "射手",
    .lore = "身手敏捷、善于在草丛潜伏并布设剧毒蘑菇的侦察兵。",
    .passive = .{ "游击战术", "静止 1.5 秒进入隐身，草丛内移动不破隐；解除隐身获得 20–80% 攻速加成。" },
    .base = .{
        .hp = 600,
        .mp = 334,
        .hp_regen = 1.1,
        .mp_regen = 1.9,
        .ad = 54,
        .armor = 24,
        .mr = 30,
        .attack_speed = 0.69,
        .ms = 330,
        .range = 500,
    },
    .per = .{
        .hp = 104,
        .mp = 25,
        .hp_regen = 0.13,
        .mp_regen = 0.09,
        .ad = 3.0,
        .armor = 4.95,
        .mr = 1.3,
        .as_pct = 0.0338,
    },
    .projectile_speed = 1300,
    .visual_base = .plume,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .riftmaker, .rabadons, .void_staff, .zhonyas },
    .abilities = .{
        .{
            .name = "致盲",
            .desc = "发射毒镖造成 80–260 (+70% AP) 魔法伤害并致盲敌人 2–3 秒（对小兵致盲时间翻倍）。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 7,
            .mana = 70,
            .dmg = 80,
            .dmg_per = 45,
            .ap = 0.70,
            .dtype = .magic,
            .range = q_range,
            .speed = q_speed,
            .cc = .blind,
            .cc_dur = 2.0,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "移动速度",
            .desc = "被动提升 12–28% 移速；主动开启在 3 秒内提升至 24–56% 移速并免疫减速。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 14,
            .mana = 40,
            .ms_pct = 0.24,
            .buff_dur = w_active_dur,
            .windup = 0.0,
            .recover = 0.0,
        },
        .{
            .name = "毒性射击",
            .desc = "被动：普攻附加可叠加毒素，每秒造成 6–30 (+10% AP) 魔法伤害，持续 4 秒（对野怪 160%）。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 0,
            .mana = 0,
            .dmg = 6,
            .dmg_per = 6,
            .ap = 0.10,
            .dtype = .magic,
        },
        .{
            .name = "毒陷阱",
            .desc = "消耗 1 充能投掷持续 5 分钟的毒蘑菇（落于已有蘑菇上可弹跳 350/450/550），触发后造成每跳 50–112.5 (+12.5% AP) 共 4 秒魔法伤害并减速 30–50%。",
            .kind = .special,
            .style = .ult_control,
            .cd = 0.25,
            .mana = 75,
            .dmg = 50,
            .dmg_per = 31.25,
            .ap = 0.125,
            .dtype = .magic,
            .range = 600,
            .radius = r_trap_radius,
            .cc = .slow,
            .cc_dur = r_slow_dur,
            .cc_amt = 0.30,
            .windup = 0.25,
            .recover = 0.1,
        },
    },
};

fn syncRCharges(h: *c.comp.Hero) void {
    if (h.rank[3] == 0) return;
    const recharge: f32 = switch (h.rank[3]) {
        1 => 30.0,
        2 => 25.0,
        else => 20.0,
    };
    if (h.kit.dyn.u[1] == 0) {
        c.spellbook.initCharges(h, 3, 3, recharge, 3);
        h.kit.dyn.u[1] = h.rank[3];
    } else if (h.kit.dyn.u[1] != h.rank[3]) {
        h.spell.charges[3].recharge = recharge;
        h.kit.dyn.u[1] = h.rank[3];
    }
}

fn breakStealth(g: *Game, e: Entity, h: *c.comp.Hero, grant_as: bool) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const was_stealthed = d.u[0] != 0 or u.stealth != .none;
    u.stealth = .none;
    d.u[0] = 0;
    d.f[0] = 0;
    if (grant_as and was_stealthed) {
        d.f[1] = passive_as_dur;
        d.f[2] = c.effect.levelLerp(h.level, 0.20, 0.80);
    }
}

fn findQTarget(g: *Game, src: Entity, cursor: Vec2, range: f32) Entity {
    const team = c.teamOf(g, src);
    const pos = c.posOf(g, src);
    const self_rad: f32 = if (g.w.get(src, .unit)) |u| u.radius else 0;
    var best: Entity = .none;
    var best_cursor_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) > range + self_rad + u.radius) continue;
        const cd = tp.dist(cursor);
        if (cd < best_cursor_d) {
            best_cursor_d = cd;
            best = r.e;
        }
    }
    return best;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    const r: f32 = @floatFromInt(@max(@as(u8, 1), sp.rank) - 1);
    return switch (sp.origin_slot) {
        0 => 70.0 + 5.0 * r,
        1 => 40.0,
        2 => 0.0,
        3 => @max(35.0, 75.0 - 20.0 * r),
        else => sp.def.mana,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0 and d.f[2] > 0) {
        s.as_pct += d.f[2];
    }
    if (h.rank[1] > 0) {
        const w_passive = 0.12 + 0.04 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
        const mult = if (d.f[3] > 0) w_passive * 2.0 else w_passive;
        s.ms *= (1.0 + mult);
    }
}

pub fn onIncomingCc(_: *const Game, _: Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    return cc == .slow and h.kit.dyn.f[3] > 0;
}

pub fn canCast(g: *Game, e: Entity, _: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    return switch (slot) {
        0 => !findQTarget(g, e, cursor orelse c.posOf(g, e), q_range).isNone(),
        2 => false,
        else => true,
    };
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, _: u8) void {
    breakStealth(g, e, h, true);
}

pub fn onHurt(_: *Game, _: Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    // Damage interrupts stealth buildup if not yet stealthed.
    if (h.kit.dyn.u[0] == 0) h.kit.dyn.f[0] = 0;
}

fn countTraps(g: *const Game, owner: Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .trap and f.left > 0 and f.owner.eql(owner) and f.tag == r_trap_tag) n +|= 1;
    }
    return n;
}

fn hasTrapAt(g: *const Game, owner: Entity, p: Vec2) bool {
    for (g.fields.list) |f| {
        if (f.kind == .trap and f.left > 0 and f.owner.eql(owner) and f.tag == r_trap_tag and f.p.dist(p) < 1.0) return true;
    }
    return false;
}

fn landTrap(g: *Game, e: Entity, team: u8, d: *c.kits.DynState, slot_i: usize) void {
    const land = g.nav.snap(d.pt[slot_i]);
    if (g.fields.spawnTrap(e, team, land, r_trap_radius, r_arm_time, r_trap_dur, d.f[6 + slot_i], .magic, .slow, r_slow_dur, d.f[8 + slot_i], r_trap_tag)) |f_idx| {
        g.fields.list[f_idx].slot = 3;
        g.fields.list[f_idx].charge_dur = r_arm_time;
        g.fields.list[f_idx].fuse_dur = r_fuse_dur;
    }
    g.fx(land, .{ .kind = .telegraph_ring, .dur = r_arm_time, .radius = r_trap_radius, .team = team, .color = c.data.hero(.teemo).abilities[3].color });
    g.emit(.{ .area = .{ .p = land, .dir = d.f[10 + slot_i], .radius = r_trap_radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
    d.u[6] = countTraps(g, e);
    d.u[2 + slot_i] = 0;
}

pub fn modifyBasicAttack(_: *Game, _: Entity, h: *c.comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    if (h.rank[2] > 0) {
        return .{ .hit_style = .bolt_phys, .vfx_slot = 2 };
    }
    return .{};
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (flags.ability and !flags.proc and !tu.kind.structure()) {
        const dst_pos = c.posOf(g, dst);
        for (0..2) |k| {
            if (d.u[4 + k] == 0) continue;
            if (!hasTrapAt(g, src, d.pt[2 + k]) and d.pt[2 + k].dist(dst_pos) <= r_trap_radius + tu.radius + 1.0) {
                d.u[4 + k] = 0;
                d.perm_f = g.time;
                g.emit(.{ .area = .{ .p = d.pt[2 + k], .dir = 0, .radius = r_trap_radius, .a = &def.abilities[3], .src = src, .variant = 0 } });
                break;
            }
        }
    }
    if (!flags.basic or flags.proc or tu.kind.structure() or h.rank[2] == 0) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const st = g.w.get(src, .stats).?.*;
    const mult: f32 = if (tu.kind.wild()) e_monster_mult else 1.0;
    const per_sec = (6.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5) + 1)) + 0.10 * st.ap) * mult;
    var existing: f32 = 0;
    for (b.list) |x| {
        if (x.kind == .burn and x.src.eql(src)) {
            existing = x.value;
            break;
        }
    }
    const stacked = @min(per_sec * e_max_stacks, existing + per_sec);
    b.add(.{ .kind = .burn, .value = stacked, .time = e_dur, .src = src });
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    const pos = c.posOf(g, e);
    const rank = @max(@as(u8, 1), ctx.spell.rank);

    switch (ctx.spell.origin_slot) {
        0 => {
            const tgt = findQTarget(g, e, ctx.cursor, q_range);
            if (tgt.isNone()) return;
            const r_idx = c.rankIdx(rank, 5);
            const tu = g.w.get(tgt, .unit).?;
            const ab = if (tu.kind == .hero) &q_hero_abilities[r_idx] else &q_minion_abilities[r_idx];
            _ = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = team,
                .start = pos,
                .target = tgt,
                .speed = q_speed,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = ab,
                .color = ctx.spell.def.color,
                .size = 24,
                .vfx_slot = 0,
                .vfx_variant = 1,
                .hit_style = .bolt_magic,
            });
        },
        1 => {
            d.f[3] = w_active_dur;
            if (g.w.get(e, .buffs)) |b| b.remove(.slow);
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 120, .a = ctx.spell.def, .src = e } });
        },
        3 => {
            syncRCharges(h);
            const r_idx = c.rankIdx(rank, 3);
            const max_r = 600.0 + 150.0 * @as(f32, @floatFromInt(r_idx));
            const delta = ctx.cursor.sub(pos);
            const dir = c.dirTo(pos, ctx.cursor);
            const land0 = if (delta.len() > max_r) pos.add(dir.mul(max_r)) else ctx.cursor;
            const dist0 = @max(1.0, pos.dist(land0));
            const flight_t = std.math.clamp(dist0 / 1200.0, 0.18, 0.50);
            const slot_i: usize = if (d.u[2] == 0) 0 else if (d.u[3] == 0) 1 else blk: {
                landTrap(g, e, team, d, 0);
                break :blk 0;
            };
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = pos,
                .dir = dir,
                .speed = dist0 / flight_t,
                .range = dist0,
                .width = 24,
                .dmg = 0,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 24,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .arc_h = 2.0,
                .vfx_slot = 3,
            });
            d.u[2 + slot_i] = 1;
            d.pt[slot_i] = land0;
            d.f[4 + slot_i] = flight_t;
            d.f[6 + slot_i] = ctx.dmg * 4.0;
            d.f[8 + slot_i] = 0.30 + 0.10 * @as(f32, @floatFromInt(r_idx));
            d.f[10 + slot_i] = dir.angle();
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    syncRCharges(h);
    const d = c.dyn(h);

    // Pending R mushroom throw flight & multi-hop bounces.
    const team = c.teamOf(g, e);
    for (0..2) |ti| {
        if (d.u[2 + ti] == 0) continue;
        d.f[4 + ti] -= c.dt;
        if (d.f[4 + ti] > 0) continue;
        const hit_trap = for (g.fields.list) |f| {
            if (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.p.dist(d.pt[ti]) <= r_bounce_trigger) {
                break true;
            }
        } else false;
        if (hit_trap and d.u[2 + ti] <= 3) {
            const bdir = Vec2.fromAngle(d.f[10 + ti]);
            const r_idx = c.rankIdx(@max(@as(u8, 1), h.rank[3]), 3);
            const bounce_dist = 350.0 + 100.0 * @as(f32, @floatFromInt(r_idx));
            const next_p = d.pt[ti].add(bdir.mul(bounce_dist));
            const bflight: f32 = 0.34;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = d.pt[ti],
                .dir = bdir,
                .speed = bounce_dist / bflight,
                .range = bounce_dist,
                .width = 24,
                .dmg = 0,
                .ability = &def.abilities[3],
                .color = def.abilities[3].color,
                .size = 24,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .arc_h = 1.6,
                .vfx_slot = 3,
            });
            d.pt[ti] = next_p;
            d.f[4 + ti] = bflight;
            d.u[2 + ti] += 1;
        } else {
            landTrap(g, e, team, d, ti);
        }
    }

    // Emit detonation VFX when a tracked fusing trap clears in `fields.tick`, and track newly fusing traps.
    for (0..2) |k| {
        if (d.u[4 + k] != 0 and !hasTrapAt(g, e, d.pt[2 + k])) {
            d.u[4 + k] = 0;
            d.perm_f = g.time;
            g.emit(.{ .area = .{ .p = d.pt[2 + k], .dir = 0, .radius = r_trap_radius, .a = &def.abilities[3], .src = e, .variant = 0 } });
        }
    }
    for (g.fields.list) |f| {
        if (f.kind != .trap or f.left <= 0 or !f.owner.eql(e) or f.tag != r_trap_tag or f.fuse_t <= 0) continue;
        const tracked = (d.u[4] != 0 and d.pt[2].dist(f.p) < 1.0) or (d.u[5] != 0 and d.pt[3].dist(f.p) < 1.0);
        if (tracked) continue;
        for (0..2) |k| {
            if (d.u[4 + k] == 0) {
                d.u[4 + k] = 1;
                d.pt[2 + k] = f.p;
                break;
            }
        }
    }

    const cur_traps = countTraps(g, e);
    if (cur_traps < d.u[6]) d.u[6] = cur_traps;

    // Element of Surprise AS buff decay.
    if (d.f[1] > 0) {
        d.f[1] = @max(0.0, d.f[1] - c.dt);
        if (d.f[1] <= 0) d.f[2] = 0;
    }

    // Move Quick active duration.
    if (d.f[3] > 0) d.f[3] = @max(0.0, d.f[3] - c.dt);

    const u = g.w.get(e, .unit) orelse return;
    const pos = g.w.get(e, .pos) orelse return;
    const m = g.w.get(e, .mover) orelse return;
    const moved = pos.p.dist(pos.prev) > 0.5 or m.dash_t > 0;
    const in_brush = u.brush != 0;
    const casting = h.cast.slot < 4;

    if (d.u[0] != 0) {
        // Active stealth: breaks if external action cleared u.stealth, revealed, or moved out of brush.
        if (u.stealth == .none or u.reveal > 0 or casting or (moved and !in_brush)) {
            breakStealth(g, e, h, true);
        }
        return;
    }

    if (u.reveal > 0 or casting or (moved and !in_brush)) {
        d.f[0] = 0;
        if (u.stealth != .none) breakStealth(g, e, h, false);
        return;
    }

    d.f[0] += c.dt;
    if (d.f[0] >= passive_stealth_delay) {
        u.stealth = .invisible;
        d.u[0] = 1;
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    return switch (slot) {
        0 => if (dist <= q_range) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            break :blk true;
        } else false,
        1 => if (dist <= st.range + 250 and ehp.hp < ehp.max * 0.9) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            break :blk true;
        } else false,
        2 => false,
        3 => if (dist <= 600) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.2)) } });
            break :blk true;
        } else false,
        else => c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp),
    };
}

test "teemo passive stealth enters after 1.5s still and grants attack speed on break" {
    const g = try c.testDuel(.teemo);
    defer g.destroy();

    const p = g.player;
    const base_as = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .move = c.posOf(g, p) });
    c.runSim(g, 1.8);
    try std.testing.expectEqual(c.comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
    try std.testing.expect(!g.seen(p, 1));

    // Moving outside brush breaks stealth and grants 80% bonus AS at level 18.
    const cur = c.posOf(g, p);
    g.command(p, .{ .move = .{ .x = cur.x + 200, .y = cur.y + 200 } });
    c.runSim(g, 0.15);
    try std.testing.expectEqual(c.comp.Stealth.none, g.w.get(p, .unit).?.stealth);
    try std.testing.expect(g.w.get(p, .stats).?.as_pct >= base_as + 0.79);
}

test "teemo q blinds target and prevents basic attack damage" {
    const g = try c.testDuel(.teemo);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const ppos = c.posOf(g, p);
    g.teleport(foe, .{ .x = ppos.x + 400, .y = ppos.y });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = 500;
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.7);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 150.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.blind));

    // Blinded foe's basic attacks deal no damage.
    const my_hp_before = g.w.get(p, .health).?.hp;
    g.command(foe, .{ .attack = p });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(p, .health).?.hp >= my_hp_before - 1.0);
}

test "teemo w grants move speed and slow immunity while e stacks poison" {
    const g = try c.testDuel(.teemo);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const ppos = c.posOf(g, p);
    g.teleport(foe, .{ .x = ppos.x + 350, .y = ppos.y });
    g.tick();

    const ms_passive = g.w.get(p, .stats).?.ms;
    g.command(p, .{ .cast = .{ .slot = 1, .at = ppos } });
    c.runSim(g, 0.1);
    const ms_active = g.w.get(p, .stats).?.ms;
    try std.testing.expect(ms_active > ms_passive * 1.15);
    try std.testing.expect(!c.effect.applyCc(g, foe, p, .slow, 2.0, 0.50));

    // Two basic attacks stack E poison burn on foe and route through E VFX slot.
    try std.testing.expectEqual(@as(u8, 2), modifyBasicAttack(g, p, g.w.get(p, .hero).?, foe).vfx_slot);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.8);
    var burn_dps: f32 = 0;
    for (g.w.get(foe, .buffs).?.list) |b| if (b.kind == .burn and b.src.eql(p)) {
        burn_dps = b.value;
    };
    try std.testing.expect(burn_dps >= 59.0);
}

test "teemo r launches arcing projectile, bounces off existing trap, telegraphs arming, and detonates with slow and damage" {
    const g = try c.testDuel(.teemo);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const ppos = c.posOf(g, p);
    const diag = Vec2.init(1, 1).norm();
    const first_spot = ppos.add(diag.mul(300));
    const expected_bounce = ppos.add(diag.mul(850));
    g.teleport(foe, expected_bounce);
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    const h = g.w.get(p, .hero).?;
    h.mp = 500;
    g.command(p, .{ .cast = .{ .slot = 3, .at = first_spot } });
    c.runSim(g, 0.35);
    var saw_arc = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(p) and pr.get(.proj).vfx_slot == 3 and pr.get(.proj).arc_h > 1.0) {
        saw_arc = true;
    };
    try std.testing.expect(saw_arc);
    c.runSim(g, 0.25);

    var saw_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == r_trap_radius) {
        saw_telegraph = true;
    };
    try std.testing.expect(saw_telegraph);

    // Throw second trap onto first_spot -> bounces +550 to expected_bounce, arms, enters 0.22s fuse, and detonates.
    g.command(p, .{ .cast = .{ .slot = 3, .at = first_spot } });
    c.runSim(g, 1.9);
    var saw_fuse = false;
    for (g.fields.list) |f| if (f.kind == .trap and f.left > 0 and f.owner.eql(p) and f.fuse_t > 0) {
        saw_fuse = true;
    };
    try std.testing.expect(saw_fuse);
    c.runSim(g, 0.35);

    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 200.0);
    try std.testing.expect(h.kit.dyn.perm_f > 0);
}

const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_proj_speed: f32 = 2100.0;
const q_proj_range: f32 = 725.0;
const q_proj_width: f32 = 60.0;
const q_shatter_range: f32 = 300.0;
const q_shatter_half_angle: f32 = 0.60;
const q_slow_dur: f32 = 1.5;

const w_radius: f32 = 275.0;

const e_speed: f32 = 850.0;
const e_range: f32 = 1025.0;
const e_width: f32 = 110.0;
const e_recast_win: f32 = 1.30;

const r_range: f32 = 550.0;
const r_stasis_dur: f32 = 2.5;
const r_stun_dur: f32 = 1.5;
const r_zone_dur: f32 = 2.0;
const r_zone_expand_dur: f32 = 0.6;
const r_zone_min_rad: f32 = 220.0;
const r_zone_max_rad: f32 = 475.0;

// dyn layout:
//   ent[0]: Q projectile
//   ent[1]: E claw projectile
//   pt[0]:  E claw tracked position
//   pt[1]:  R freeze zone center
//   u[0]:   Q shatter active flag (1 while Q projectile in flight)
//   u[1]:   R cast sequence counter (1..199)
//   u[2]:   self-cast R stasis tomb active flag (1 -> hides gold stasis body in live_vfx)
//   u[3]:   windup telegraph emitted flag (1 for active cast)
//   f[0..3]: Q dmg, slow, dir.x, dir.y
//   f[4]:   R freeze zone remaining duration
//   f[5..6]: R dmg, slow
//   f[7]:   self-cast R stasis tomb remaining duration

const thrall_tag: u8 = 1;
const thrall_ttl: f32 = 4.0;
const thrall_slow_radius: f32 = 400.0;
const thrall_explode_radius: f32 = 425.0;

pub const def: data.HeroDef = .{
    .name = "Lissandra",
    .title = "The Ice Witch",
    .role = "Mage",
    .lore = "A calculating Freljordian sorceress who encases foes in dark ice and raises frozen thralls from fallen enemies.",
    .passive = .{ "Iceborn Subjugation", "Enemy hero takedowns raise a Frozen Thrall that chases nearby foes, slowing by 25% for 4s before exploding in magic damage." },
    .base = .{
        .hp = 620,
        .mp = 475,
        .hp_regen = 7.0,
        .mp_regen = 8.0,
        .ad = 55,
        .armor = 22,
        .mr = 30,
        .attack_speed = 0.656,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 110,
        .mp = 30,
        .hp_regen = 0.55,
        .mp_regen = 0.4,
        .ad = 2.7,
        .armor = 4.9,
        .mr = 1.3,
        .as_pct = 0.015,
    },
    .projectile_speed = 1800,
    .visual_base = .shard,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "Ice Shard",
            .desc = "Fires an ice spear that shatters on the first enemy hit, dealing magic damage and slowing in a wider back cone.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 7,
            .cd_per = 1,
            .mana = 55,
            .dmg = 80,
            .dmg_per = 35,
            .ap = 0.75,
            .dtype = .magic,
            .range = 825,
            .radius = q_proj_width,
            .speed = q_proj_speed,
            .cc = .slow,
            .cc_dur = q_slow_dur,
            .cc_amt = 0.20,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Ring of Frost",
            .desc = "Instantly freezes nearby enemies, dealing magic damage and rooting them.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 40,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.70,
            .dtype = .magic,
            .range = w_radius,
            .radius = w_radius,
            .recover = 0.05,
        },
        .{
            .name = "Glacial Path",
            .desc = "Sends out an ice claw damaging enemies in its path; recast to blink directly to the claw.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 24,
            .cd_per = 3,
            .mana = 80,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.60,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Frozen Tomb",
            .desc = "Self-cast grants 2.5s stasis and heals missing HP; enemy-cast stuns an enemy hero for 1.5s. Both blast a spreading freeze field.",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.75,
            .dtype = .magic,
            .range = r_range,
            .radius = r_zone_max_rad,
            .windup = 0.25,
            .recover = 0.05,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .zhonyas, .rabadons, .liandrys, .void_staff },
};

fn qSlowForRank(rank: u8) f32 {
    return 0.20 + 0.04 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn rSlowForRank(rank: u8) f32 {
    return 0.45 + 0.15 * @as(f32, @floatFromInt(c.rankIdx(rank, 3)));
}

fn findRTag(b: *comp.Buffs, src: Entity) ?*comp.Buff {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.dur <= -1.0) return x;
    }
    return null;
}

fn markRHit(g: *Game, src: Entity, dst: Entity, r_id: u8) bool {
    const b = g.w.get(dst, .buffs) orelse return false;
    const tag_dur = -1.0 - @as(f32, @floatFromInt(r_id));
    if (findRTag(b, src)) |x| {
        if (x.dur == tag_dur) return false;
        x.dur = tag_dur;
        x.time = r_zone_dur + 0.5;
        return true;
    }
    b.add(.{ .kind = .stats, .value = 0, .time = r_zone_dur + 0.5, .dur = tag_dur, .src = src });
    return true;
}

fn pulseFreezeZone(g: *Game, e: Entity, h: *comp.Hero, radius: f32) void {
    const u = g.aliveUnit(e) orelse return;
    const center = h.kit.dyn.pt[1];
    const r_id = h.kit.dyn.u[1];
    const dmg = h.kit.dyn.f[5];
    const slow_amt = h.kit.dyn.f[6];
    const targets = c.effect.queryCircle(g, e, u.team, center, radius, .{});
    for (targets.slice()) |dst| {
        if (markRHit(g, e, dst, r_id)) {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
        }
        _ = c.effect.applyCc(g, e, dst, .slow, 0.5, slow_amt);
    }
}

fn spawnVisualZone(g: *Game, owner: Entity, team: u8, p: Vec2, radius: f32, dur: f32, dir: f32, slot: u8) void {
    g.fields.clearSlot(g, owner, slot);
    if (g.fields.spawnGroundZone(owner, team, p, radius, dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].dir = dir;
        g.fields.list[idx].slot = slot;
    }
}

fn findEnemyUltTarget(g: *Game, e: Entity, team: u8, self_pos: Vec2, cursor: Vec2) Entity {
    var best: Entity = .none;
    var best_cursor_d: f32 = 220.0;
    for (g.heroes[1 - team]) |fe| {
        const fu = g.aliveUnit(fe) orelse continue;
        if (!g.targetable(fe, team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(self_pos) > r_range + fu.radius) continue;
        const cd = fp.dist(cursor);
        if (cd <= best_cursor_d) {
            best_cursor_d = cd;
            best = fe;
        }
    }
    if (best.isNone()) return .none;
    const self_d = self_pos.dist(cursor);
    if (self_d <= 100.0 and self_d <= best_cursor_d) return .none;
    return best;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 55.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))),
        1 => 40.0,
        2 => 80.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5))),
        3 => 100.0,
        else => 0.0,
    };
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, _: Vec2) bool {
    if (slot != 2 or !h.kit.dyn.recast.active()) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;

    const claw = h.kit.dyn.ent[1];
    const claw_p = if (g.w.get(claw, .pos)) |cp| cp.p else h.kit.dyn.pt[0];
    const dest = c.kits.clampPos(g, e, g.nav.snap(claw_p));
    if (!claw.isNone()) g.w.kill(claw);
    g.fields.clearSlot(g, e, 2);
    h.kit.dyn.recast.reset();
    h.kit.dyn.ent[1] = .none;

    const ab = &data.hero(h.kind).abilities[2];
    if (g.w.get(e, .pos)) |pos| {
        const old_p = pos.p;
        const face = pos.face;
        g.flash(old_p, e, .blink);
        pos.p = dest;
        pos.prev = dest;
        g.flash(dest, e, .blink);
        g.emit(.{ .area = .{ .p = old_p, .dir = face, .radius = 135.0, .a = ab, .src = e, .variant = 1 } });
        g.emit(.{ .area = .{ .p = dest, .dir = face, .radius = 175.0, .a = ab, .src = e, .variant = 2 } });
    }
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
    if (g.w.get(e, .order)) |o| o.* = .{};
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const proj = c.fireBolt(g, e, ctx.cursor, a, ctx.dmg, q_proj_speed, q_proj_range, q_proj_width, true);
            h.kit.dyn.ent[0] = proj;
            h.kit.dyn.u[0] = 1;
            h.kit.dyn.f[0] = ctx.dmg;
            h.kit.dyn.f[1] = qSlowForRank(ctx.spell.rank);
            h.kit.dyn.f[2] = dir.x;
            h.kit.dyn.f[3] = dir.y;
        },
        1 => {
            const root_dur: f32 = 1.25 + 0.10 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)));
            _ = c.circleHit(g, e, pos, w_radius, a, ctx.dmg, .root, root_dur, 0, .{});
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_radius, .a = a, .src = e } });
        },
        2 => {
            const u = g.aliveUnit(e);
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(if (u) |uu| uu.radius else 0));
            const end_p = start.add(dir.mul(e_range));
            const claw = c.fireBolt(g, e, ctx.cursor, a, ctx.dmg, e_speed, e_range, e_width, true);
            h.kit.dyn.ent[1] = claw;
            h.kit.dyn.pt[0] = c.posOf(g, claw);
            h.kit.dyn.recast.arm(0, e_recast_win, 2);
            spawnVisualZone(g, e, if (u) |uu| uu.team else 255, end_p, e_width, e_range / e_speed + 0.15, dir.angle(), 2);
        },
        3 => {
            const u = g.aliveUnit(e) orelse return;
            const target = findEnemyUltTarget(g, e, u.team, pos, ctx.cursor);
            const r_id: u8 = if (h.kit.dyn.u[1] == 0 or h.kit.dyn.u[1] >= 200) 1 else h.kit.dyn.u[1] + 1;
            h.kit.dyn.u[1] = r_id;
            h.kit.dyn.f[4] = r_zone_dur;
            h.kit.dyn.f[5] = ctx.dmg;
            h.kit.dyn.f[6] = rSlowForRank(ctx.spell.rank);

            if (!target.isNone()) {
                const tp = c.posOf(g, target);
                h.kit.dyn.pt[1] = tp;
                _ = c.effect.applyCc(g, e, target, .stun, r_stun_dur, 0);
                if (markRHit(g, e, target, r_id)) {
                    g.hit(.{ .src = e, .dst = target, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                }
                pulseFreezeZone(g, e, h, r_zone_min_rad);
                spawnVisualZone(g, e, u.team, tp, r_zone_min_rad, r_zone_dur, 0, 3);
                g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = r_zone_max_rad, .a = a, .src = e, .variant = 2 } });
            } else {
                h.kit.dyn.pt[1] = pos;
                h.kit.dyn.u[2] = 1;
                h.kit.dyn.f[7] = r_stasis_dur;
                if (g.w.get(e, .buffs)) |b| {
                    b.add(.{ .kind = .stasis, .time = r_stasis_dur });
                }
                if (g.w.get(e, .health)) |hp| {
                    const r_idx = c.rankIdx(ctx.spell.rank, 3);
                    const base_heal: f32 = 90.0 + 50.0 * @as(f32, @floatFromInt(r_idx)) + 0.25 * ctx.stats.ap;
                    const miss_frac = std.math.clamp((hp.max - hp.hp) / @max(1.0, hp.max), 0.0, 1.0);
                    _ = c.effect.healUnit(g, e, e, base_heal * (1.0 + miss_frac));
                }
                pulseFreezeZone(g, e, h, r_zone_min_rad);
                spawnVisualZone(g, e, u.team, pos, r_zone_min_rad, r_zone_dur, 0, 3);
                g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_zone_max_rad, .a = a, .src = e, .variant = 1 } });
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // Windup telegraphs & E destination marker on first active cast tick
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (h.kit.dyn.u[3] == 0) {
            h.kit.dyn.u[3] = 1;
            const pos = c.posOf(g, e);
            const u = g.aliveUnit(e);
            const team = if (u) |uu| uu.team else c.teamOf(g, e);
            const rad = if (u) |uu| uu.radius else 0;
            const d = c.dirTo(pos, h.cast.at);
            const ab = &data.hero(h.kind).abilities[h.cast.slot];
            switch (h.cast.slot) {
                0 => {
                    const start = pos.add(d.mul(rad));
                    g.fx(start, .{
                        .kind = .telegraph_rect,
                        .dur = ab.windup,
                        .radius = q_proj_range,
                        .width = q_proj_width,
                        .dir = d.angle(),
                        .to = start.add(d.mul(q_proj_range)),
                        .team = team,
                        .color = ab.color,
                    });
                },
                2 => {
                    const start = pos.add(d.mul(rad));
                    const end_p = start.add(d.mul(e_range));
                    g.fx(start, .{
                        .kind = .telegraph_rect,
                        .dur = ab.windup,
                        .radius = e_range,
                        .width = e_width,
                        .dir = d.angle(),
                        .to = end_p,
                        .team = team,
                        .color = ab.color,
                    });
                },
                3 => {
                    const tgt = findEnemyUltTarget(g, e, team, pos, h.cast.at);
                    const tp = if (!tgt.isNone()) c.posOf(g, tgt) else pos;
                    g.fx(tp, .{
                        .kind = .telegraph_ring,
                        .dur = ab.windup,
                        .radius = r_zone_max_rad,
                        .inner = r_zone_min_rad,
                        .team = team,
                        .color = ab.color,
                    });
                },
                else => {},
            }
        }
    } else {
        h.kit.dyn.u[3] = 0;
    }

    // Q shatter detection on first target hit
    if (h.kit.dyn.u[0] == 1) {
        const q_ent = h.kit.dyn.ent[0];
        if (g.w.get(q_ent, .proj)) |p| {
            if (p.nhits > 0 and !p.reflected) {
                const hit_pos = c.posOf(g, p.hits[0]);
                const slow_amt = h.kit.dyn.f[1];
                const dir_angle = Vec2.init(h.kit.dyn.f[2], h.kit.dyn.f[3]).angle();
                for (p.hits[0..p.nhits]) |ht| {
                    _ = c.effect.applyCc(g, e, ht, .slow, q_slow_dur, slow_amt);
                }
                const cone_targets = c.effect.queryCone(g, e, c.teamOf(g, e), hit_pos, dir_angle, q_shatter_range, q_shatter_half_angle, .{});
                const a = &data.hero(h.kind).abilities[0];
                for (cone_targets.slice()) |dst| {
                    const seen = for (p.hits[0..p.nhits]) |ht| {
                        if (ht.eql(dst)) break true;
                    } else false;
                    if (seen) continue;
                    g.hit(.{ .src = e, .dst = dst, .amount = h.kit.dyn.f[0], .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
                    _ = c.effect.applyCc(g, e, dst, .slow, q_slow_dur, slow_amt);
                }
                g.emit(.{ .area = .{ .p = hit_pos, .dir = dir_angle, .radius = q_shatter_range, .a = a, .src = e } });
                g.w.kill(q_ent);
                h.kit.dyn.u[0] = 0;
                h.kit.dyn.ent[0] = .none;
            }
        } else {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.ent[0] = .none;
        }
    }

    // E claw tracking & E2 recast window
    if (h.kit.dyn.recast.active()) {
        const claw = h.kit.dyn.ent[1];
        if (g.w.get(claw, .pos)) |cp| {
            h.kit.dyn.pt[0] = cp.p;
        }
        const claw_proj = g.w.get(claw, .proj);
        if (claw_proj == null or claw_proj.?.reflected) {
            h.kit.dyn.recast.reset();
            h.kit.dyn.ent[1] = .none;
            g.fields.clearSlot(g, e, 2);
        } else if (h.kit.dyn.recast.tick(c.dt) != null) {
            h.kit.dyn.ent[1] = .none;
            g.fields.clearSlot(g, e, 2);
        }
    } else if (h.cast.slot != 2) {
        g.fields.clearSlot(g, e, 2);
    }

    // R spreading freeze zone
    if (h.kit.dyn.f[4] > 0) {
        const elapsed = r_zone_dur - h.kit.dyn.f[4];
        const frac = std.math.clamp(elapsed / r_zone_expand_dur, 0.0, 1.0);
        const rad = r_zone_min_rad + (r_zone_max_rad - r_zone_min_rad) * frac;
        pulseFreezeZone(g, e, h, rad);
        for (&g.fields.list) |*f| {
            if (f.kind == .ground_zone and f.owner.eql(e) and f.slot == 3) {
                f.radius = rad;
            }
        }
        h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
    }

    // Self-cast R tomb body-hide timer
    if (h.kit.dyn.f[7] > 0) {
        h.kit.dyn.f[7] = @max(0.0, h.kit.dyn.f[7] - c.dt);
        const has_stasis = if (g.w.get(e, .buffs)) |b| b.has(.stasis) else false;
        if (h.kit.dyn.f[7] <= 0 or !has_stasis) {
            h.kit.dyn.f[7] = 0;
            h.kit.dyn.u[2] = 0;
        }
    }

    // Passive Frozen Thrall slow aura
    var sq = g.w.query(&.{ .summon, .unit, .pos });
    while (sq.next()) |sr| {
        const su = sr.get(.summon);
        const su_unit = sr.get(.unit);
        if (!su_unit.alive or !su.owner.eql(e) or su.tag != thrall_tag) continue;
        const targets = c.effect.queryCircle(g, sr.e, su_unit.team, sr.get(.pos).p, thrall_slow_radius, .{});
        for (targets.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.35, 0.25);
        }
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    if (g.aliveUnit(killer) == null) return;
    const kh = g.w.get(killer, .hero) orelse return;
    const ku = g.w.get(killer, .unit) orelse return;
    const kst = g.w.get(killer, .stats) orelse return;
    const vp = c.posOf(g, victim);
    const explode_dmg = c.effect.levelLerp(kh.level, 120.0, 580.0) + 0.50 * kst.ap;
    _ = c.summon.spawn(g, .{
        .owner = killer,
        .team = ku.team,
        .kind = .pet,
        .p = vp,
        .hp = 500,
        .ad = 0,
        .ms = 350,
        .range = 100,
        .ttl = thrall_ttl,
        .leash = 2500,
        .explode_dmg = explode_dmg,
        .explode_radius = thrall_explode_radius,
        .explode_dtype = .magic,
        .untargetable = true,
        .tag = thrall_tag,
    });
    g.fx(vp, .{ .kind = .burst, .dur = 0.4, .radius = 180, .color = data.hero(kh.kind).color });
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (slot == 2 and h.kit.dyn.recast.active()) {
        const claw_p = h.kit.dyn.pt[0];
        if (claw_p.dist(tp) < dist and claw_p.dist(tp) <= 350.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        }
        return false;
    }
    if (slot == 3) {
        const my_hp = g.w.get(e, .health) orelse return false;
        if (my_hp.hp < my_hp.max * 0.35 and dist <= 400.0) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        }
        if (dist <= r_range * 0.90 and ehp.hp < ehp.max * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        }
        return false;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "lissandra Q shatter cone, W root, and E2 blink intercept" {
    const g = try c.testDuel(.lissandra);
    defer g.destroy();

    const p = g.player;
    const foe1 = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe1, .hero).?.level < 18) g.giveXp(foe1, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe1, .{ .x = 6700, .y = 7000 });
    g.teleport(foe2, .{ .x = 6900, .y = 7040 });
    g.tick();

    const hp1_0 = g.w.get(foe1, .health).?.hp;
    const hp2_0 = g.w.get(foe2, .health).?.hp;

    // Q hits foe1 and shatters into foe2 behind it; emits telegraph_rect during windup
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe1) } });
    g.tick();
    var saw_q_telegraph = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);
    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(foe1, .health).?.hp < hp1_0);
    try std.testing.expect(g.w.get(foe2, .health).?.hp < hp2_0);
    try std.testing.expect(g.w.get(foe2, .buffs).?.has(.slow));

    // E1 claw emits telegraph_rect + slot 2 marker field, then E2 blink clears it
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 7200, .y = 7000 } } });
    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(p, .hero).?.kit.dyn.recast.active());
    var has_e_marker = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 2) {
        has_e_marker = true;
    };
    try std.testing.expect(has_e_marker);
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 7200, .y = 7000 } } });
    g.tick();
    try std.testing.expect(c.posOf(g, p).x > 6700.0);
    var e_marker_cleared = true;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 2) {
        e_marker_cleared = false;
    };
    try std.testing.expect(e_marker_cleared);

    // W roots nearby enemy
    g.teleport(foe1, c.posOf(g, p).add(.{ .x = 150, .y = 0 }));
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    g.tick();
    try std.testing.expect(g.w.get(foe1, .buffs).?.has(.root));
}

test "lissandra R self-stasis heal, enemy stun, and P frozen thrall takedown" {
    const g = try c.testDuel(.lissandra);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    // Self-cast R: windup telegraph_ring, stasis + untargetable + tomb flag + missing-HP heal + expanding slot 3 field
    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.4;
    const hp_before = php.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    g.tick();
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).inner == r_zone_min_rad) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.stasis));
    try std.testing.expect(c.kits.untargetable(g, p));
    try std.testing.expectEqual(@as(u8, 1), g.w.get(p, .hero).?.kit.dyn.u[2]);
    try std.testing.expect(php.hp > hp_before);
    c.runSim(g, 0.45);
    var r_field_rad: f32 = 0;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 3) {
        r_field_rad = f.radius;
    };
    try std.testing.expect(r_field_rad > r_zone_min_rad + 50.0);
    c.runSim(g, 2.05);
    try std.testing.expect(!c.kits.untargetable(g, p));
    try std.testing.expectEqual(@as(u8, 0), g.w.get(p, .hero).?.kit.dyn.u[2]);

    // Enemy-cast R: stuns target 1.5s + spawns spreading freeze zone
    const h = g.w.get(p, .hero).?;
    h.cd[3] = 0;
    h.mp = 400;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.4);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);

    // Passive Frozen Thrall on takedown chases, slows 25%, and explodes after 4s
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe2, .{ .x = 6750, .y = 7000 });
    g.tick();
    const foe2_hp0 = g.w.get(foe2, .health).?.hp;
    g.hit(.{ .src = p, .dst = foe, .amount = 99999, .dtype = .true_damage });
    g.tick();
    try std.testing.expectEqual(@as(u8, 1), c.summon.countOwned(g, p, thrall_tag));
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(foe2, .buffs).?.has(.slow));
    c.runSim(g, 3.8);
    try std.testing.expectEqual(@as(u8, 0), c.summon.countOwned(g, p, thrall_tag));
    try std.testing.expect(g.w.get(foe2, .health).?.hp < foe2_hp0);
}

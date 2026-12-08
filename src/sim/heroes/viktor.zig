//! Clean-room implementation of Viktor (维克托) from `docs/wiki/viktor.md`.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const dt = c.dt;
const effect = c.effect;
const projectile = c.projectile;
const style = @import("../../style.zig");

const tag_w: u8 = 1;
const tag_e_after: u8 = 2;
const tag_r: u8 = 3;

const w_radius: f32 = 325;
const w_arm_delay: f32 = 0.50;
const w_dur: f32 = 4.50;
const w_tick: f32 = 0.35;
const e_length: f32 = 650;
const e_half_w: f32 = 75;
const e_speed: f32 = 1400;
const e_after_speed: f32 = 2200;
const e_after_delay: f32 = 1.10;
const r_radius: f32 = 275;
const r_dur: f32 = 6.5;
const r_speed: f32 = 240;
const r_tick_interval: f32 = 1.0;

pub const def: data.HeroDef = .{
    .name = "维克托",
    .title = "机械先驱",
    .role = "法师",
    .lore = "以海克斯科技追求光荣进化的奥术先驱，借虹吸、重力场、射线与风暴掌控战场。",
    .passive = .{ "光荣进化", "击杀敌方单位或参与击杀获得海克斯碎片，每满100点进化一个技能。" },
    .base = .{
        .hp = 600,
        .mp = 480,
        .hp_regen = 1.6,
        .mp_regen = 1.6,
        .ad = 53,
        .armor = 23,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 335,
        .range = 525,
    },
    .per = .{
        .hp = 104,
        .mp = 45,
        .hp_regen = 0.13,
        .mp_regen = 0.08,
        .ad = 3.0,
        .armor = 5.2,
        .mr = 1.3,
        .as_pct = 0.021,
    },
    .projectile_speed = 2300,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .void_staff, .zhonyas },
    .abilities = .{
        .{
            .name = "虹吸能量",
            .desc = "向目标发射虹吸装置造成魔法伤害并获得护盾，强化下次普攻；进化后提供移速与强化护盾。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 9,
            .cd_per = 1,
            .mana = 45,
            .dmg = 60,
            .dmg_per = 15,
            .ap = 0.40,
            .dtype = .magic,
            .range = 600,
            .speed = 2000,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "重力场",
            .desc = "召唤重力场减速敌人，叠满5层眩晕1.5秒；进化后其他技能也附带减速。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 17,
            .cd_per = 1,
            .mana = 65,
            .dtype = .magic,
            .range = 800,
            .radius = w_radius,
            .windup = 0.25,
            .recover = 0.1,
            .cc = .slow,
            .cc_amt = 0.33,
            .cc_dur = 0.55,
        },
        .{
            .name = "海克斯射线",
            .desc = "沿路径发射能量射线造成魔法伤害；进化后路径发生二次爆炸。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12,
            .cd_per = 1,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 0.50,
            .dtype = .magic,
            .range = 550,
            .radius = e_half_w,
            .windup = 0.0,
            .recover = 0.1,
        },
        .{
            .name = "奥术风暴",
            .desc = "召唤追踪敌人的移动奥术风暴，造成爆发与持续伤害；进化后参与击杀扩大并延长风暴。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 100,
            .dmg_per = 75,
            .ap = 0.50,
            .dtype = .magic,
            .range = 700,
            .radius = r_radius,
            .windup = 0.25,
            .recover = 0.1,
        },
    },
};

pub fn fragments(h: *const comp.Hero) u8 {
    return h.kit.dyn.u[0];
}

pub fn isEvolved(h: *const comp.Hero, slot: u8) bool {
    if (slot >= 4) return false;
    return (h.kit.dyn.u[1] & (@as(u8, 1) << @intCast(slot))) != 0;
}

fn addFragments(h: *comp.Hero, amount: u8) void {
    if ((h.kit.dyn.u[1] & 0b111) == 0b111) {
        h.kit.dyn.u[1] |= 0b1000;
        return;
    }
    var total: u16 = @as(u16, h.kit.dyn.u[0]) + amount;
    while (total >= 100 and (h.kit.dyn.u[1] & 0b111) != 0b111) {
        total -= 100;
        evolveNext(h);
    }
    h.kit.dyn.u[0] = if ((h.kit.dyn.u[1] & 0b111) == 0b111) 0 else @intCast(@min(total, 100));
    if ((h.kit.dyn.u[1] & 0b111) == 0b111) h.kit.dyn.u[1] |= 0b1000;
}

fn evolveNext(h: *comp.Hero) void {
    var best_slot: u8 = 255;
    var best_rank: u8 = 0;
    for (def.skill_order) |slot| {
        if (isEvolved(h, slot)) continue;
        if (best_slot == 255 or h.rank[slot] > best_rank) {
            best_slot = slot;
            best_rank = h.rank[slot];
        }
    }
    if (best_slot < 3) h.kit.dyn.u[1] |= (@as(u8, 1) << @intCast(best_slot));
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (h.spell.overrides[slot].active and h.spell.overrides[slot].free_mana) return 0;
    const rank = @max(1, h.rank[slot]);
    return switch (slot) {
        0 => 45.0 + 5.0 * @as(f32, @floatFromInt(rank - 1)),
        1 => 65.0,
        2 => 60.0 + 10.0 * @as(f32, @floatFromInt(rank - 1)),
        3 => 100.0,
        else => 0,
    };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    _ = cursor;
    if (slot == 0) {
        return !c.nearestEnemy(g, e, c.posOf(g, e), 600).isNone();
    }
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return h.kit.dyn.u[2] != 0 and h.spell.alt_cd[0] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (!empoweredAttack(g, e, h)) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const rank = @max(1, h.rank[0]);
    const bonus = 20.0 + 25.0 * @as(f32, @floatFromInt(rank - 1)) + 0.50 * st.ap;
    return .{
        .magic_bonus = bonus,
        .hit_style = .bolt_magic,
        .instant = true,
        .vfx_slot = 0,
        .vfx_variant = 1,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.u[2] != 0) {
        h.kit.dyn.u[2] = 0;
        h.spell.alt_cd[0] = 0;
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    switch (victim_kind) {
        .melee, .ranged, .wolf, .hen, .bug => addFragments(kh, 1),
        .siege, .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => addFragments(kh, 5),
        else => {},
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const kh = g.w.get(killer, .hero) orelse return;
    addFragments(kh, 25);
    if (!isEvolved(kh, 3)) return;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(killer) and f.tag == tag_r and f.left > 0) {
            f.radius = @min(475.0, f.radius + 80.0);
            f.left = @min(r_dur, f.left + 3.0);
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    _ = dealt;
    if (flags.ability and !flags.proc and isEvolved(h, 1)) {
        _ = effect.applyCc(g, src, dst, .slow, 1.0, 0.20);
    }
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == tag_r and f.left > 0) {
            f.p2 = p;
            f.arm_t = 1.5;
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.u[2] != 0 and h.spell.alt_cd[0] <= 0) {
        h.kit.dyn.u[2] = 0;
    }

    if (h.cast.slot == 3 and h.cast.t > def.abilities[3].windup - 1.5 * dt) {
        const center = g.nav.snap(clampCastPos(c.posOf(g, e), h.cast.at, 700));
        g.fx(center, .{ .kind = .telegraph_ring, .dur = def.abilities[3].windup, .radius = r_radius, .team = c.teamOf(g, e), .color = style.vfx_pal.ice });
    }

    var w_active = false;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;
        switch (f.tag) {
            tag_w => {
                w_active = true;
                if (f.arm_t > 0) {
                    f.arm_t = @max(0.0, f.arm_t - dt);
                    if (f.arm_t <= 0) {
                        f.no_vfx = false;
                        g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[1], .src = e, .variant = 1 } });
                    }
                    continue;
                }
                f.tick_acc += dt;
                if (f.tick_acc >= w_tick) {
                    f.tick_acc -= w_tick;
                    f.hp_ticks +|= 1;
                    const hits = effect.queryCircle(g, e, f.team, f.p, f.radius, .{});
                    for (hits.slice()) |dst| {
                        _ = effect.applyCc(g, e, dst, .slow, 0.55, f.cc_amt);
                        if (g.w.get(dst, .hero)) |dh| {
                            if (dh.slot < 5 and h.kit.dyn.u[3 + dh.slot] < 5) {
                                h.kit.dyn.u[3 + dh.slot] += 1;
                                if (h.kit.dyn.u[3 + dh.slot] >= 5) {
                                    h.kit.dyn.u[3 + dh.slot] = 255;
                                    _ = effect.applyCc(g, e, dst, .stun, 1.5, 0);
                                    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 2 } });
                                }
                            }
                        } else if (f.hp_ticks % 5 == 0) {
                            _ = effect.applyCc(g, e, dst, .stun, 1.5, 0);
                            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 2 } });
                        }
                    }
                }
            },
            tag_e_after => {
                if (f.left <= dt + 1e-4) {
                    const delta = f.p2.sub(f.p);
                    const ang = delta.angle();
                    const len = delta.len();
                    _ = c.rectHit(g, e, f.p, ang, len, f.half_width, &def.abilities[2], f.dmg, .none, 0, 0);
                    g.emit(.{ .area = .{ .p = f.p, .dir = ang, .radius = len, .a = &def.abilities[2], .src = e, .variant = 1 } });
                    _ = projectile.spawnLinear(g, .{
                        .src = e,
                        .team = f.team,
                        .start = f.p,
                        .dir = delta.norm(),
                        .speed = e_after_speed,
                        .range = len,
                        .width = f.half_width,
                        .dmg = 0,
                        .pierce = true,
                        .blockable = false,
                        .reflectable = false,
                        .no_collide = true,
                        .ability = &def.abilities[2],
                        .color = def.abilities[2].color,
                        .vfx_variant = 1,
                    });
                    f.* = .{};
                }
            },
            tag_r => {
                if (f.arm_t > 0) f.arm_t = @max(0.0, f.arm_t - dt);
                var goal: ?Vec2 = if (f.arm_t > 0) f.p2 else null;
                if (goal == null) {
                    const hero_t = c.nearestHero(g, e, f.p, 1000);
                    const tgt = if (!hero_t.isNone()) hero_t else c.nearestEnemy(g, e, f.p, 1000);
                    if (!tgt.isNone()) goal = c.posOf(g, tgt);
                }
                if (goal) |gp| {
                    const d = gp.sub(f.p);
                    const dist = d.len();
                    if (dist > 4.0) {
                        const step = @min(dist, r_speed * dt);
                        f.p = f.p.add(d.mul(step / dist));
                    }
                }
                f.tick_acc += dt;
                if (f.tick_acc >= r_tick_interval) {
                    f.tick_acc -= r_tick_interval;
                    var q = g.w.query(&.{ .unit, .pos, .health });
                    while (q.next()) |r| {
                        const ru = r.get(.unit);
                        if (ru.kind.structure() or !g.targetable(r.e, f.team)) continue;
                        if (c.kits.realmIsolated(g, e, r.e)) continue;
                        const tp = r.get(.pos).p;
                        if (tp.dist(f.p) > f.radius + ru.radius) continue;
                        g.hit(.{ .src = e, .dst = r.e, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
                        g.fx(f.p, .{
                            .kind = .arc_bolt,
                            .dur = 0.24,
                            .radius = f.radius,
                            .up = 2.35,
                            .inner = 1.0,
                            .to = tp,
                            .color = style.vfx_pal.ice,
                        });
                    }
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
                }
            },
            else => {},
        }
    }
    if (!w_active) {
        for (3..8) |i| h.kit.dyn.u[i] = 0;
    }
}

fn findTargetNearCursor(g: *Game, src: Entity, cursor: Vec2, cast_range: f32) Entity {
    const pos = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best: Entity = .none;
    var best_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > cast_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn clampCastPos(pos: Vec2, cursor: Vec2, range: f32) Vec2 {
    const d = cursor.sub(pos);
    const l = d.len();
    return if (l <= range) cursor else pos.add(d.mul(range / l));
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            const tgt = findTargetNearCursor(g, e, ctx.cursor, 600);
            if (tgt.isNone()) return;
            _ = projectile.spawnHoming(g, .{
                .src = e,
                .team = team,
                .start = pos,
                .target = tgt,
                .speed = 2000,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
            });
            var shield = effect.levelLerp(h.level, 40, 140) + 0.25 * ctx.stats.ap;
            if (isEvolved(h, 0)) {
                shield *= 1.60;
                if (g.w.get(e, .buffs)) |b| {
                    b.add(.{ .kind = .ms, .value = 0.30, .time = 2.5 });
                }
            }
            effect.shieldUnit(g, e, shield, 2.5);
            h.kit.dyn.u[2] = 1;
            h.spell.alt_cd[0] = 3.5;
        },
        1 => {
            const center = g.nav.snap(clampCastPos(pos, ctx.cursor, 800));
            for (3..8) |i| h.kit.dyn.u[i] = 0;
            if (g.fields.spawnGroundZone(e, team, center, w_radius, w_dur + dt, 0, 0, .magic)) |idx| {
                const f = &g.fields.list[idx];
                f.slot = 1;
                f.tag = tag_w;
                f.no_vfx = true;
                f.arm_t = w_arm_delay;
                f.cc_amt = 0.30 + 0.03 * @as(f32, @floatFromInt(ctx.spell.rank));
                f.tick_acc = w_tick - 0.05;
            }
            g.fx(center, .{ .kind = .telegraph_ring, .dur = w_arm_delay, .radius = w_radius, .team = team, .color = style.vfx_pal.violet });
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = w_radius, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const ang = dir.angle();
            const start = pos.add(dir.mul(40));
            const end = start.add(dir.mul(e_length));
            _ = projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start,
                .dir = dir,
                .speed = e_speed,
                .range = e_length,
                .width = e_half_w,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .pierce = true,
                .blockable = false,
                .reflectable = false,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .vfx_variant = 0,
            });
            g.emit(.{ .area = .{ .p = start, .dir = ang, .radius = e_length, .a = ctx.spell.def, .src = e, .variant = 0 } });
            if (isEvolved(h, 2)) {
                const rank_i: f32 = @floatFromInt(ctx.spell.rank -| 1);
                const after_dmg = 20.0 + 40.0 * rank_i + 0.80 * ctx.stats.ap;
                if (g.fields.spawnGroundZone(e, team, start, e_half_w, e_after_delay + dt, 0, after_dmg, .magic)) |idx| {
                    const f = &g.fields.list[idx];
                    f.slot = 2;
                    f.shape = .segment;
                    f.tag = tag_e_after;
                    f.no_vfx = true;
                    f.p2 = end;
                    f.half_width = e_half_w;
                }
                g.fx(start, .{
                    .kind = .telegraph_rect,
                    .dur = e_after_delay,
                    .radius = e_length,
                    .width = e_half_w,
                    .dir = ang,
                    .to = end,
                    .team = team,
                    .color = style.vfx_pal.ice,
                });
            }
        },
        3 => {
            const center = g.nav.snap(clampCastPos(pos, ctx.cursor, 700));
            _ = c.circleHit(g, e, center, r_radius, ctx.spell.def, ctx.dmg, .none, 0, 0, .{});
            const rank_i: f32 = @floatFromInt(ctx.spell.rank -| 1);
            const tick_dmg = 65.0 + 40.0 * rank_i + 0.35 * ctx.stats.ap;
            if (g.fields.spawnGroundZone(e, team, center, r_radius, r_dur, 0, tick_dmg, .magic)) |idx| {
                const f = &g.fields.list[idx];
                f.slot = 3;
                f.tag = tag_r;
                f.p2 = center;
            }
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_radius, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (slot == 1) {
        if (dist <= a.range * 0.85) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.25)) } });
            return true;
        }
        return false;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "viktor Q shields, empowers attack, and evolves at 100 fragments" {
    const g = try c.testDuel(.viktor);
    defer g.destroy();
    const p = g.player;
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const foe_hp = g.w.get(foe, .health).?;
    const hp_before = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.5);

    try std.testing.expect(g.w.get(p, .health).?.shield > 30);
    try std.testing.expect(empoweredAttack(g, p, h));
    try std.testing.expect(foe_hp.hp < hp_before);

    const hp_after_q = foe_hp.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    try std.testing.expect(foe_hp.hp < hp_after_q);
    try std.testing.expect(!empoweredAttack(g, p, h));

    for (0..4) |_| onHeroTakedown(g, p, foe);
    try std.testing.expect(isEvolved(h, 2));
}

test "viktor W stuns at 5 stacks and E/R deal damage" {
    const g = try c.testDuel(.viktor);
    defer g.destroy();
    const p = g.player;
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.35);
    var saw_w_ring = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == w_radius) {
        saw_w_ring = true;
    };
    try std.testing.expect(saw_w_ring);
    c.runSim(g, 0.50);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    c.runSim(g, 1.55);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    const foe_hp = g.w.get(foe, .health).?;
    const hp_before_e = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(foe_hp.hp < hp_before_e);

    const hp_before_r = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_r_ring = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == r_radius) {
        saw_r_ring = true;
    };
    try std.testing.expect(saw_r_ring);
    c.runSim(g, 1.25);
    try std.testing.expect(foe_hp.hp < hp_before_r);
    var saw_r_arc = false;
    var fq_arc = g.w.query(&.{.fx});
    while (fq_arc.next()) |r| if (r.get(.fx).kind == .arc_bolt) {
        saw_r_arc = true;
    };
    try std.testing.expect(saw_r_arc);
}

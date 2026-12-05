const c = @import("common.zig");
const std = c.std;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const comp = c.comp;
const data = c.data;

const tag_q_origin: u8 = 1;
const tag_e_origin: u8 = 2;
const tag_e_fragile: u8 = 3;
const tag_r_origin: u8 = 4;
const tag_e_trap: u8 = 78;
const tag_w_shard: u8 = 77;

const passive_base = [4]f32{ 20, 30, 40, 50 };
const q_range: f32 = 800;
const w_range: f32 = 575;
const e_range: f32 = 800;
const r_range: f32 = 575;
const r_dur: f32 = 1.0;

pub const def: data.HeroDef = .{
    .name = "佐杨",
    .title = "暮光星灵",
    .role = "法师 / 刺客",
    .lore = "暮光之灵的化身，以星辰泡泡与空间跃迁捉弄对手，将偷来的法术化为致命杀机。",
    .passive = .{ "爆炸星尘", "施放技能后强化下次普攻，造成额外魔法伤害，对低生命值目标造成更高伤害。" },
    .base = .{
        .hp = 630,
        .mp = 425,
        .hp_regen = 1.5,
        .mp_regen = 1.6,
        .ad = 58,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 340,
        .range = 550,
    },
    .per = .{
        .hp = 106,
        .mp = 25,
        .hp_regen = 0.12,
        .mp_regen = 0.13,
        .ad = 3.3,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.025,
    },
    .projectile_speed = 1800,
    .visual_base = .glint,
    .abilities = .{
        .{
            .name = "非凡之箭",
            .desc = "投掷可再次施放转向的飞星，造成随飞行总距离提升的魔法伤害。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8,
            .cd_per = 1,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 30,
            .ap = 0.45,
            .dtype = .magic,
            .range = q_range,
            .radius = 55,
            .speed = 1100,
            .explode = 110,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "窃法魔毯",
            .desc = "跃迁至目标位置并召唤星灵飞弹攻击附近敌人，同时可拾取战场上的法术碎片。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 20,
            .cd_per = 2,
            .mana = 40,
            .dmg = 60,
            .dmg_per = 40,
            .ap = 0.50,
            .dtype = .magic,
            .range = w_range,
            .radius = 200,
            .windup = 0.1,
            .recover = 0.1,
        },
        .{
            .name = "气泡陷阱",
            .desc = "投掷气泡晕眩命中目标 1.3-2.1 秒（随飞行距离增加）并施加易碎，受击时削减护盾；未命中则留下陷阱。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 16,
            .cd_per = 2,
            .mana = 50,
            .dmg = 60,
            .dmg_per = 40,
            .ap = 0.50,
            .dtype = .magic,
            .range = e_range,
            .radius = 50,
            .speed = 1150,
            .cc = .stun,
            .cc_dur = 1.3,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "折返跃迁",
            .desc = "跃迁至目标位置造成伤害，随后在短时间内返回原位（可再次施放提前返回）。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 22,
            .cd_per = 4,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 0.35,
            .dtype = .magic,
            .range = r_range,
            .radius = 200,
            .windup = 0.12,
            .recover = 0.1,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .void_staff, .zhonyas, .liandrys, .riftmaker },
};

fn passiveTier(level: u8) usize {
    if (level >= 16) return 3;
    if (level >= 11) return 2;
    if (level >= 6) return 1;
    return 0;
}

fn grantEmpower(g: *Game, e: Entity, h: *comp.Hero) void {
    c.dyn(h).u[0] = 1;
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .empower, .value = 1, .time = 5.0 });
    }
}

fn findMarker(g: *Game, owner: Entity, tag: u8) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag) return f;
    }
    return null;
}

fn clearMarkers(g: *Game, owner: Entity, tag: u8) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(owner) and f.tag == tag) f.* = .{};
    }
}

fn findFragileMarker(g: *Game, owner: Entity, target: Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag_e_fragile and f.target.eql(target)) return f;
    }
    return null;
}

fn countShards(g: *const Game, owner: Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .pickup and f.left > 0 and f.owner.eql(owner) and f.tag == tag_w_shard) n +|= 1;
    }
    return n;
}

fn findActiveQProj(g: *Game, e: Entity, h: *const comp.Hero) ?struct { e: Entity, p: *comp.Projectile, pos: *comp.Position } {
    const q_def = &data.hero(h.kind).abilities[0];
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.mode == .linear and p.left > 0 and p.ability != null and p.ability.? == q_def) {
            return .{ .e = r.e, .p = p, .pos = r.get(.pos) };
        }
    }
    return null;
}

fn findActiveEProj(g: *Game, e: Entity, h: *const comp.Hero) ?struct { e: Entity, p: *comp.Projectile, pos: *comp.Position } {
    const e_def = &data.hero(h.kind).abilities[2];
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.mode == .linear and p.left > 0 and p.ability != null and p.ability.? == e_def) {
            return .{ .e = r.e, .p = p, .pos = r.get(.pos) };
        }
    }
    return null;
}

fn reduceShield(g: *Game, dst: Entity, frac: f32) void {
    const hp = g.w.get(dst, .health) orelse return;
    if (hp.shield <= 0) return;
    const keep = std.math.clamp(1.0 - frac, 0.0, 1.0);
    if (g.w.get(dst, .buffs)) |b| {
        var total: f32 = 0;
        var had_buff = false;
        for (&b.list) |*x| {
            if (x.kind == .shield and x.value > 0 and x.time > 0) {
                had_buff = true;
                x.value *= keep;
                total += x.value;
            }
        }
        if (had_buff) {
            hp.shield = total;
            return;
        }
    }
    hp.shield *= keep;
}

fn putOnFullCd(g: *const Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const a = &data.hero(h.kind).abilities[slot];
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const cd = a.cooldown(h.rank[slot], st);
    h.cd[slot] = cd;
    h.cd_max[slot] = @max(0.1, cd);
}

fn recastQ(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2) void {
    if (findActiveQProj(g, e, h)) |qp| {
        const start_p = if (findMarker(g, e, tag_q_origin)) |m| m.p else c.posOf(g, e);
        const cur_p = qp.pos.p;
        const dist_so_far = start_p.dist(cur_p);
        const rem_dist = @min(q_range, cur_p.dist(cursor));
        const total_dist = dist_so_far + rem_dist;
        const mult = 1.0 + @min(1.0, total_dist / 1000.0);
        const dir = c.dirTo(cur_p, cursor);
        qp.p.dir = dir;
        qp.pos.face = dir.angle();
        qp.p.left = q_range;
        qp.p.max_range = q_range;
        qp.p.speed = 1350;
        qp.p.dmg *= mult;
        g.fx(cur_p, .{ .kind = .burst, .dur = 0.25, .radius = 70, .color = data.hero(h.kind).abilities[0].color });
    }
    c.dyn(h).u[1] = 0;
    clearMarkers(g, e, tag_q_origin);
    putOnFullCd(g, e, h, 0);
    grantEmpower(g, e, h);
}

fn returnFromR(g: *Game, e: Entity, h: *comp.Hero) void {
    if (findMarker(g, e, tag_r_origin)) |m| {
        const cur = c.posOf(g, e);
        const back = c.kits.clampPos(g, e, g.nav.snap(m.p));
        if (g.w.get(e, .pos)) |pos| {
            g.flash(cur, e, .blink);
            pos.p = back;
            pos.prev = back;
            g.flash(back, e, .blink);
        }
        if (g.w.get(e, .mover)) |mv| c.movement.stop(mv);
        m.* = .{};
    }
    c.dyn(h).u[2] = 0;
    putOnFullCd(g, e, h, 3);
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    if (slot == 0 and c.dynConst(h).u[1] == 1) return 0;
    if (slot == 3 and c.dynConst(h).u[2] == 1) return 0;
    return switch (slot) {
        0 => 40 + 5 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        2 => 50 + 5 * @as(f32, @floatFromInt(h.rank[2] -| 1)),
        else => c.spellbook.effectiveManaCost(sp),
    };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = h;
    _ = slot;
    _ = cursor;
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot == 0 and c.dynConst(h).u[1] == 1) {
        recastQ(g, e, h, cursor);
        return true;
    }
    if (slot == 3 and c.dynConst(h).u[2] == 1) {
        returnFromR(g, e, h);
        return true;
    }
    return false;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = slot;
    grantEmpower(g, e, h);
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    if (c.dynConst(h).u[0] > 0) return true;
    if (g.w.get(e, .buffs)) |b| return b.has(.empower);
    return false;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (!empoweredAttack(g, e, h)) return .{};
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    var bonus = passive_base[passiveTier(h.level)] + 0.25 * st.ap;
    if (g.w.get(target, .health)) |thp| {
        if (thp.max > 0) {
            const missing_frac = std.math.clamp(1.0 - thp.hp / thp.max, 0.0, 1.0);
            bonus *= 1.0 + 0.5 * missing_frac;
        }
    }
    return .{ .magic_bonus = bonus, .hit_style = .bolt_magic };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    if (g.w.get(e, .hero)) |h| c.dyn(h).u[0] = 0;
    if (g.w.get(e, .buffs)) |b| b.remove(.empower);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const team = c.teamOf(g, e);
    const p = c.posOf(g, e);

    switch (ctx.spell.origin_slot) {
        0 => {
            if (c.dyn(h).u[1] == 1) {
                recastQ(g, e, h, ctx.cursor);
                return;
            }
            const dir = c.dirTo(p, ctx.cursor);
            clearMarkers(g, e, tag_q_origin);
            if (g.fields.spawnGroundZone(e, team, p, 0, 2.0, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_q_origin;
            }
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = p.add(dir.mul(40)),
                .dir = dir,
                .speed = 1100,
                .range = q_range,
                .width = 55,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = false,
                .explode = 110,
                .ability = ctx.spell.def,
            });
            c.dyn(h).u[1] = 1;
            h.cd[0] = 0;
        },
        1 => {
            const dir = c.dirTo(p, ctx.cursor);
            const dist = @min(w_range, p.dist(ctx.cursor));
            const blocked = if (g.w.get(e, .buffs)) |b| c.effect.blocksDash(b) else false;
            if (!blocked and dist > 5) {
                const dst = c.kits.clampPos(g, e, g.nav.snap(p.add(dir.mul(dist))));
                if (g.w.get(e, .pos)) |pos| {
                    g.flash(p, e, .blink);
                    pos.p = dst;
                    pos.prev = dst;
                    pos.face = dir.angle();
                    g.flash(dst, e, .blink);
                }
                if (g.w.get(e, .mover)) |mv| c.movement.stop(mv);
            }
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = 0.30, .time = 2.5 });
            }
            for (0..3) |i| {
                const ang = @as(f32, @floatFromInt(i)) * (2.0 * std.math.pi / 3.0);
                _ = c.projectile.spawnOrbit(g, .{
                    .src = e,
                    .team = team,
                    .angle = ang,
                    .radius = 90,
                    .orbit_speed = 4.5,
                    .ttl = 3.0,
                    .fly_speed = 1100,
                    .dmg = ctx.dmg / 3.0,
                    .dtype = .magic,
                    .ability = ctx.spell.def,
                });
            }
        },
        2 => {
            const dir = c.dirTo(p, ctx.cursor);
            clearMarkers(g, e, tag_e_origin);
            if (g.fields.spawnGroundZone(e, team, p, 0, 1.5, 0, ctx.dmg, .magic)) |idx| {
                g.fields.list[idx].tag = tag_e_origin;
                g.fields.list[idx].p2 = p.add(dir.mul(e_range));
            }
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = p.add(dir.mul(40)),
                .dir = dir,
                .speed = 1150,
                .range = e_range,
                .width = 50,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = false,
                .ability = ctx.spell.def,
            });
        },
        3 => {
            if (c.dyn(h).u[2] == 1) {
                returnFromR(g, e, h);
                return;
            }
            const dir = c.dirTo(p, ctx.cursor);
            const dist = @min(r_range, p.dist(ctx.cursor));
            const dst = c.kits.clampPos(g, e, g.nav.snap(p.add(dir.mul(dist))));
            clearMarkers(g, e, tag_r_origin);
            if (g.fields.spawnGroundZone(e, team, p, 0, r_dur + 0.15, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_r_origin;
            }
            if (g.w.get(e, .pos)) |pos| {
                g.flash(p, e, .blink);
                pos.p = dst;
                pos.prev = dst;
                pos.face = dir.angle();
                g.flash(dst, e, .blink);
            }
            if (g.w.get(e, .mover)) |mv| c.movement.stop(mv);
            _ = c.circleHit(g, e, dst, 200, ctx.spell.def, ctx.dmg, .none, 0, 0, .{});
            g.fx(dst, .{ .kind = .ring, .dur = 0.4, .radius = 200, .color = ctx.spell.def.color });
            c.dyn(h).u[2] = 1;
            h.cd[3] = 0;
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    if (dealt <= 0 or !flags.ability) return;

    if (findFragileMarker(g, src, dst)) |fm| {
        if (g.time > fm.p.x + 0.001) {
            reduceShield(g, dst, 0.50);
            fm.* = .{};
        }
    }

    const dst_has_stun = if (g.w.get(dst, .buffs)) |b| blk: {
        for (b.list) |x| if (x.kind == .stun and x.time > 0 and x.src.eql(src)) break :blk true;
        break :blk false;
    } else false;

    if (dst_has_stun) {
        if (findMarker(g, src, tag_e_origin)) |em| {
            em.arm_t = 1;
            const flight = @min(e_range, em.p.dist(c.posOf(g, dst)));
            const stun_dur = 1.3 + 0.8 * (flight / e_range);
            _ = c.effect.applyCc(g, src, dst, .stun, stun_dur, 0);
        }
        if (findFragileMarker(g, src, dst) == null) {
            const team = c.teamOf(g, src);
            if (g.fields.spawnGroundZone(src, team, .{ .x = g.time, .y = 0 }, 0, 4.0, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_e_fragile;
                g.fields.list[idx].target = dst;
            }
        }
    }
    _ = h;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const team = c.teamOf(g, killer);
    const vp = c.posOf(g, victim);
    const lv = if (g.w.get(killer, .hero)) |h| h.level else 1;
    _ = g.fields.spawnPickup(killer, team, vp, 90, 20.0, 40 + 6 * @as(f32, @floatFromInt(lv)), 1, 0.4, tag_w_shard);
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    c.dyn(h).u[0] = 0;
    c.dyn(h).u[1] = 0;
    c.dyn(h).u[2] = 0;
    clearMarkers(g, e, tag_q_origin);
    clearMarkers(g, e, tag_e_origin);
    clearMarkers(g, e, tag_r_origin);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    if (g.aliveUnit(e) == null) return;

    // Sync passive empower state with buff expiration.
    if (g.w.get(e, .buffs)) |b| {
        if (!b.has(.empower)) c.dyn(h).u[0] = 0;
    }

    // Q1 recast state maintenance.
    if (c.dyn(h).u[1] == 1) {
        if (findActiveQProj(g, e, h) != null) {
            h.cd[0] = 0;
        } else {
            c.dyn(h).u[1] = 0;
            clearMarkers(g, e, tag_q_origin);
            putOnFullCd(g, e, h, 0);
        }
    }

    // E projectile tracking: drop bubble trap on miss.
    if (findMarker(g, e, tag_e_origin)) |em| {
        if (findActiveEProj(g, e, h)) |ep| {
            em.p2 = ep.pos.p;
        } else {
            if (em.arm_t == 0) {
                const team = c.teamOf(g, e);
                _ = g.fields.spawnTrap(e, team, g.nav.snap(em.p2), 160, 0.20, 4.0, em.dmg, .magic, .stun, 1.3, 0, tag_e_trap);
            }
            em.* = .{};
        }
    }

    // Fragile shield reduction when hit by any damage source (including allies).
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.tag == tag_e_fragile) {
            if (g.w.get(f.target, .health)) |thp| {
                if (thp.last_hit > f.p.x + 0.001) {
                    reduceShield(g, f.target, 0.50);
                    f.* = .{};
                }
            } else {
                f.* = .{};
            }
        }
    }

    // R return timer check.
    if (c.dyn(h).u[2] == 1) {
        if (findMarker(g, e, tag_r_origin)) |rm| {
            if (rm.left <= 0.15) {
                returnFromR(g, e, h);
            } else {
                h.cd[3] = 0;
            }
        } else {
            c.dyn(h).u[2] = 0;
            putOnFullCd(g, e, h, 3);
        }
    }

    // Spell Thief: drop spell shards when nearby enemy heroes blink or cast.
    const team = c.teamOf(g, e);
    const p = c.posOf(g, e);
    if (c.dyn(h).u[3] > 0) c.dyn(h).u[3] -= 1;
    if (c.dyn(h).u[3] == 0 and countShards(g, e) < 2) {
        for (g.heroes[1 - team]) |fe| {
            if (g.aliveUnit(fe) == null) continue;
            const fp = c.posOf(g, fe);
            if (fp.dist(p) > 1200) continue;
            if (g.w.get(fe, .hero)) |fh| {
                if (fh.blink_cd > 175 or fh.cast.slot < 4) {
                    _ = g.fields.spawnPickup(e, team, fp, 90, 20.0, 40 + 6 * @as(f32, @floatFromInt(h.level)), 1, 0.4, tag_w_shard);
                    c.dyn(h).u[3] = 180;
                    break;
                }
            }
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (slot == 0 and c.dyn(h).u[1] == 1) {
        g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
        return true;
    }
    if (slot == 3 and c.dyn(h).u[2] == 1) return false;
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "zoe passive empowers basic attack and deals extra damage to low hp target" {
    const g = try c.testDuel(.zoe);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expect(empoweredAttack(g, g.player, h));

    const hp_before_aa = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .attack = foe });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_aa);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(!empoweredAttack(g, g.player, h));
}

test "zoe q redirects on second cast and hits enemy" {
    const g = try c.testDuel(.zoe);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    // Cast Q1 backward first, then redirect toward foe.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6000, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[1]);

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
}

test "zoe e stuns based on distance and fragile reduces shield on hit" {
    const g = try c.testDuel(.zoe);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6950, .y = 7000 });
    g.tick();

    c.effect.shieldUnit(g, foe, 400, 6.0);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6950, .y = 7000 } } });
    c.runSim(g, 0.8);

    const foe_buffs = g.w.get(foe, .buffs).?;
    try std.testing.expect(foe_buffs.has(.stun));
    const shield_before = g.w.get(foe, .health).?.shield;
    try std.testing.expect(shield_before > 0);

    // Hit the fragile enemy with Q1 to trigger shield reduction.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6950, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .health).?.shield < shield_before * 0.6);
}

test "zoe r warps forward, deals damage, and returns to origin" {
    const g = try c.testDuel(.zoe);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();

    const origin = c.posOf(g, g.player);
    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.3);
    try std.testing.expect(c.posOf(g, g.player).dist(origin) > 300);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);

    c.runSim(g, 1.2);
    try std.testing.expect(c.posOf(g, g.player).dist(origin) < 50);
}

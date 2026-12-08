//! Akshan — The Rogue Sentinel (clean-room implementation).
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const dirty_mark_tag: f32 = 9101.0;
const scoundrel_mark_tag: f32 = 9102.0;

pub const def: data.HeroDef = .{
    .name = "Akshan",
    .title = "The Rogue Sentinel",
    .role = "Marksman / Assassin",
    .lore = "Raising an eyebrow at danger, Akshan fights evil with dashing charisma, righteous vengeance, and a conspicuous lack of shirts.",
    .passive = .{
        "Dirty Fighting",
        "Basic attacks fire a second shot for 50% AD (100% to minions); canceling it grants MS. Every 3rd hit deals bonus magic damage and grants a shield.",
    },
    .base = .{
        .hp = 630,
        .mp = 350,
        .hp_regen = 3.75,
        .mp_regen = 8.2,
        .ad = 52,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.638,
        .ms = 330,
        .range = 500,
    },
    .per = .{
        .hp = 107,
        .mp = 40,
        .hp_regen = 0.65,
        .mp_regen = 0.7,
        .ad = 3.0,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.04,
    },
    .projectile_speed = 2400,
    .visual_base = .ash,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "Avengerang",
            .desc = "Hurl a boomerang that deals physical damage, reveals enemies, and extends its range on every enemy hit.",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 9,
            .cd_per = 1,
            .mana = 60,
            .dmg = 45,
            .dmg_per = 30,
            .dtype = .physical,
            .range = 850,
            .radius = 75,
            .speed = 1500,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "Going Rogue",
            .desc = "Passive: Enemies who slay allies become Scoundrels; killing one revives slain allies. Active: Camouflage near terrain or brush with MS toward Scoundrels.",
            .kind = .special,
            .style = .buff_haste,
            .cd = 18,
            .cd_per = 4,
            .mana = 40,
            .range = 2500,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "Heroic Swing",
            .desc = "Grapple terrain to swing in an arc while firing rapid physical shots at the nearest marked enemy. Resets cooldown on champion takedowns.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 18,
            .cd_per = 1.5,
            .mana = 70,
            .dmg = 8,
            .dmg_per = 8,
            .ad = 0.25,
            .dtype = .physical,
            .range = 800,
            .radius = 650,
            .windup = 0.1,
            .recover = 0.1,
        },
        .{
            .name = "Comeuppance",
            .desc = "Channel for 2.5s to lock onto an enemy champion and fire 5-7 executing bullets dealing missing-health physical damage, blocked by the first unit or structure.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .cd_per = 15,
            .mana = 100,
            .dmg = 25,
            .dmg_per = 10,
            .ad = 0.15,
            .dtype = .physical,
            .range = 2500,
            .radius = 35,
            .windup = 0.15,
            .recover = 0.1,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .infinity_edge, .botrk, .bastionbreaker },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level - 1));
    return @max(0.0, st.ad - base_ad);
}

fn findMark(b: *const comp.Buffs, src: Entity, tag: f32) ?usize {
    for (b.list, 0..) |x, i| {
        if (x.kind == .stats and x.dur == tag and x.src.eql(src) and x.time > 0) return i;
    }
    return null;
}

fn hasAnyMark(b: *const comp.Buffs, tag: f32) bool {
    for (b.list) |x| {
        if (x.kind == .stats and x.dur == tag and x.time > 0) return true;
    }
    return false;
}

fn setMark(b: *comp.Buffs, src: Entity, tag: f32, val: f32, dur: f32) void {
    if (findMark(b, src, tag)) |idx| {
        b.list[idx].value = val;
        b.list[idx].time = dur;
        return;
    }
    b.add(.{ .kind = .stats, .value = val, .time = dur, .dur = tag, .src = src });
}

fn clearMark(b: *comp.Buffs, src: Entity, tag: f32) void {
    if (findMark(b, src, tag)) |idx| {
        b.list[idx] = .{};
        b.settle();
    }
}

fn nearWallOrBrush(g: *const Game, e: Entity, p: Vec2) bool {
    if (g.w.get(e, .unit)) |u| {
        if (u.brush > 0) return true;
    }
    const check_r: f32 = 175.0;
    for (0..8) |i| {
        const ang = @as(f32, @floatFromInt(i)) * (std.math.pi * 0.25);
        const pt = p.add(Vec2.fromAngle(ang).mul(check_r));
        if (c.game.map.wall(pt)) return true;
    }
    return false;
}

fn getAllyKillerSlot(perm_u: u16, ally_idx: usize) u8 {
    return @intCast((perm_u >> @intCast(ally_idx * 3)) & 0x7);
}

fn setAllyKillerSlot(perm_u: *u16, ally_idx: usize, val: u8) void {
    const shift: u4 = @intCast(ally_idx * 3);
    perm_u.* = (perm_u.* & ~(@as(u16, 0x7) << shift)) | (@as(u16, val & 0x7) << shift);
}

fn findKillerOfSlainAlly(g: *const Game, ally: Entity, team: u8) ?u8 {
    var i: usize = g.events.items.len;
    while (i > 0) {
        i -= 1;
        switch (g.events.items[i]) {
            .kill => |k| if (k.victim.eql(ally)) {
                if (g.w.get(k.killer, .unit)) |ku| {
                    if (ku.team == 1 - team and ku.kind == .hero) {
                        if (g.w.get(k.killer, .hero)) |kh| return kh.slot;
                    }
                }
                break;
            },
            else => {},
        }
    }
    if (g.w.get(ally, .health)) |hp| {
        if (g.w.get(hp.last_src, .unit)) |ku| {
            if (ku.team == 1 - team and ku.kind == .hero) {
                if (g.w.get(hp.last_src, .hero)) |kh| return kh.slot;
            }
        }
    }
    return null;
}

fn scanSlainAllies(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    const team = u.team;
    for (g.heroes[team], 0..) |ally, i| {
        if (ally.eql(e) or g.hollow(ally)) continue;
        const au = g.w.get(ally, .unit) orelse continue;
        const prev = getAllyKillerSlot(h.kit.dyn.perm_u, i);
        if (au.alive) {
            if (prev != 0) setAllyKillerSlot(&h.kit.dyn.perm_u, i, 0);
            continue;
        }
        if (prev == 0) {
            if (findKillerOfSlainAlly(g, ally, team)) |kslot| {
                setAllyKillerSlot(&h.kit.dyn.perm_u, i, kslot + 1);
                const killer_e = g.heroes[1 - team][kslot];
                if (g.w.get(killer_e, .unit)) |ku| {
                    if (ku.alive) {
                        if (g.w.get(killer_e, .buffs)) |kb| setMark(kb, e, scoundrel_mark_tag, 10.0, 60.0);
                    }
                }
            } else {
                setAllyKillerSlot(&h.kit.dyn.perm_u, i, 6);
            }
        }
    }
}

fn hasScoundrelInRange(g: *const Game, e: Entity, my_team: u8, pos: Vec2, max_dist: f32) bool {
    for (g.heroes[1 - my_team]) |fe| {
        const fu = g.w.get(fe, .unit) orelse continue;
        if (!fu.alive) continue;
        const fb = g.w.get(fe, .buffs) orelse continue;
        if (findMark(fb, e, scoundrel_mark_tag) != null) {
            if (g.w.get(fe, .pos)) |fp| {
                if (fp.p.dist(pos) <= max_dist) return true;
            }
        }
    }
    return false;
}

fn findSwingAnchor(start: Vec2, cursor: Vec2, max_range: f32) Vec2 {
    const dir = c.dirTo(start, cursor);
    var dist: f32 = 120.0;
    while (dist <= max_range) : (dist += 25.0) {
        const pt = start.add(dir.mul(dist));
        if (c.game.map.wall(pt)) return pt;
    }
    const desired = @min(max_range, @max(220.0, start.dist(cursor)));
    const tip = start.add(dir.mul(desired));
    var r: f32 = 50.0;
    while (r <= 300.0) : (r += 50.0) {
        for (0..8) |i| {
            const ang = @as(f32, @floatFromInt(i)) * (std.math.pi * 0.25);
            const probe = tip.add(Vec2.fromAngle(ang).mul(r));
            if (c.game.map.wall(probe) and probe.dist(start) <= max_range) return probe;
        }
    }
    const perp = Vec2.init(-dir.y, dir.x);
    return start.add(dir.mul(desired * 0.55)).add(perp.mul(240.0));
}

fn nearestSwingTarget(g: *Game, e: Entity, center: Vec2, range: f32) Entity {
    const team = c.teamOf(g, e);
    var best_marked: Entity = .none;
    var marked_d: f32 = std.math.floatMax(f32);
    var best_hero: Entity = .none;
    var hero_d: f32 = std.math.floatMax(f32);
    var best_any: Entity = .none;
    var any_d: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const d = r.get(.pos).p.dist(center) - tu.radius;
        if (d > range) continue;
        if (tu.kind == .hero) {
            if (findMark(r.get(.buffs), e, dirty_mark_tag) != null or findMark(r.get(.buffs), e, scoundrel_mark_tag) != null) {
                if (d < marked_d) {
                    marked_d = d;
                    best_marked = r.e;
                }
            }
            if (d < hero_d) {
                hero_d = d;
                best_hero = r.e;
            }
        } else if (d < any_d) {
            any_d = d;
            best_any = r.e;
        }
    }
    if (!best_marked.isNone()) return best_marked;
    if (!best_hero.isNone()) return best_hero;
    return best_any;
}

fn nearestHeroToCursor(g: *Game, e: Entity, pos: Vec2, cursor: Vec2, range: f32) Entity {
    const team = c.teamOf(g, e);
    var best: Entity = .none;
    var bd: f32 = std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        if (!g.aimable(fe, team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(pos) > range) continue;
        const dc = fp.dist(cursor);
        if (dc < bd) {
            bd = dc;
            best = fe;
        }
    }
    return best;
}

fn fireComeuppanceBullet(g: *Game, e: Entity, h: *comp.Hero, target: Entity, rank: u8, variant: u8) void {
    const u = g.aliveUnit(e) orelse return;
    if (g.aliveUnit(target) == null) return;
    const from = c.posOf(g, e);
    const to_raw = c.posOf(g, target);
    const dir = c.dirTo(from, to_raw);
    const to = from.add(dir.mul(@min(2500.0, from.dist(to_raw) + 120.0)));
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(h.kind).abilities[3];

    var hit_e: Entity = .none;
    var best_proj: f32 = std.math.floatMax(f32);
    var hit_pos = to;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team == u.team) continue;
        if (!tu.kind.structure() and !g.targetable(r.e, u.team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (Vec2.segDist(tp, from, to) > 35.0 + tu.radius) continue;
        const proj_d = tp.sub(from).dot(dir);
        if (proj_d >= -tu.radius and proj_d < best_proj) {
            best_proj = proj_d;
            hit_e = r.e;
            hit_pos = tp;
        }
    }

    const muzzle = from.add(dir.mul(u.radius));
    g.emit(.{ .area = .{ .p = muzzle, .dir = dir.angle(), .radius = 120, .a = a, .src = e, .variant = variant } });
    if (!hit_e.isNone() and g.targetable(hit_e, u.team)) {
        const ehp = g.w.get(hit_e, .health) orelse return;
        const missing_frac = std.math.clamp((ehp.max - ehp.hp) / @max(1.0, ehp.max), 0.0, 1.0);
        const base_dmg = 25.0 + 10.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.15 * st.ad;
        const dmg = base_dmg * (1.0 + 3.0 * missing_frac);
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = u.team,
            .start = muzzle,
            .target = hit_e,
            .speed = 4000,
            .dmg = dmg,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .ability = a,
            .color = a.color,
            .size = 24,
        });
    } else {
        const travel = @max(60.0, from.dist(hit_pos) - u.radius);
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = u.team,
            .start = muzzle,
            .dir = dir,
            .speed = 4000,
            .range = travel,
            .width = 35,
            .no_collide = true,
            .dmg = 0,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .ability = a,
            .color = a.color,
            .size = 24,
        });
    }
}

fn endSwing(g: *Game, e: Entity, h: *comp.Hero) void {
    h.kit.dyn.u[2] = 0;
    h.kit.dyn.f[7] = 0;
    if (h.kit.dyn.u[0] == 0) h.kit.dyn.ent[0] = .none;
    if (!h.kit.dyn.ent[3].isNone()) {
        if (g.w.get(h.kit.dyn.ent[3], .proj) != null) g.w.kill(h.kit.dyn.ent[3]);
        h.kit.dyn.ent[3] = .none;
    }
    g.fields.clearSlot(g, e, 2);
    if (g.w.get(e, .pos)) |pos| {
        if (!g.nav.walkable(pos.p)) pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const base = data.hero(h.kind).abilities[slot].mana;
    if (slot == 0) return base + 5.0 * @as(f32, @floatFromInt(h.rank[0] -| 1));
    if (slot == 1) {
        if (h.kit.dyn.f[3] > 0) return 0;
        return @max(0.0, 40.0 - 10.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)));
    }
    return base;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    _ = h;
    return slot == 0 or slot == 3;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kit.dyn.f[2] > 0) {
        s.ms += c.effect.levelLerp(h.level, 20.0, 81.47);
    }
    if (h.kit.dyn.f[3] > 0 and h.kit.dyn.u[6] > 0) {
        s.ms += 80.0 + 10.0 * @as(f32, @floatFromInt(h.kit.dyn.u[6] -| 1));
    }
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (slot != 1 and h.kit.dyn.f[3] > 0) {
        h.kit.dyn.f[3] = 0;
        if (g.w.get(e, .unit)) |u| u.stealth = .none;
    }
    if (h.kit.dyn.u[0] == 1 and (slot == 0 or slot == 2 or slot == 3)) {
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.f[0] = 0;
        h.kit.dyn.ent[0] = .none;
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = g;
    _ = e;
    h.kit.dyn.u[0] = 1;
    h.kit.dyn.f[0] = 0.14;
    h.kit.dyn.ent[0] = target;
    return .{};
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!tu.alive or tu.kind.structure() or flags.proc or (!flags.basic and !flags.ability)) return;

    if (flags.ability) {
        if (g.w.get(h.kit.dyn.ent[1], .proj)) |pr| {
            if (pr.src.eql(src) and pr.ability != null and pr.ability.?.style == .bolt_phys) {
                if (tu.kind == .hero) {
                    if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, 2.0);
                    if (g.w.get(src, .buffs)) |sb| sb.add(.{ .kind = .ms, .value = 0.40, .time = 1.0, .dur = 1.0 });
                }
            }
        }
    }

    const db = g.w.get(dst, .buffs) orelse return;
    const prev: f32 = if (findMark(db, src, dirty_mark_tag)) |idx| db.list[idx].value else 0.0;
    const next = prev + 1.0;
    if (next < 3.0) {
        setMark(db, src, dirty_mark_tag, next, 4.0);
        return;
    }

    clearMark(db, src, dirty_mark_tag);
    const st = g.w.get(src, .stats).?.*;
    const proc_base: f32 = if (h.level >= 16) 150.0 else if (h.level >= 11) 80.0 else if (h.level >= 6) 40.0 else 15.0;
    const magic_dmg = proc_base + 0.60 * st.ap;
    g.hit(.{ .src = src, .dst = dst, .amount = magic_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });

    if (tu.kind == .hero and h.kit.dyn.f[1] <= 0) {
        const shield_amt = c.effect.levelLerp(h.level, 40.0, 317.62) + 0.35 * bonusAd(h, st);
        c.effect.shieldUnit(g, src, shield_amt, 2.0);
        const scd: f32 = if (h.level >= 16) 4.0 else if (h.level >= 11) 8.0 else if (h.level >= 6) 12.0 else 16.0;
        h.kit.dyn.f[1] = scd;
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const kh = g.w.get(killer, .hero) orelse return;
    const ku = g.w.get(killer, .unit) orelse return;
    kh.cd[2] = 0;

    if (!ku.alive) return;
    scanSlainAllies(g, killer, kh);

    const vb = g.w.get(victim, .buffs) orelse return;
    if (findMark(vb, killer, scoundrel_mark_tag) == null) return;
    clearMark(vb, killer, scoundrel_mark_tag);

    const vh = g.w.get(victim, .hero) orelse return;
    g.giveGold(killer, 100, c.posOf(g, victim));

    const team = ku.team;
    const w_ab = &data.hero(kh.kind).abilities[1];
    var revived_any = false;
    for (g.heroes[team], 0..) |ally, i| {
        if (ally.eql(killer) or g.hollow(ally)) continue;
        const kslot = getAllyKillerSlot(kh.kit.dyn.perm_u, i);
        if (kslot == vh.slot + 1) {
            const au = g.w.get(ally, .unit) orelse continue;
            if (!au.alive) {
                const ah = g.w.get(ally, .hero) orelse continue;
                const ahp = g.w.get(ally, .health) orelse continue;
                const ast = g.w.get(ally, .stats) orelse continue;
                au.alive = true;
                ah.respawn = 0;
                ahp.hp = ahp.max;
                ah.mp = ast.mp;
                ahp.last_hit = -100;
                const spawn_pt = Game.spawnPoint(team, ah.slot);
                g.teleport(ally, spawn_pt);
                g.emit(.{ .area = .{ .p = spawn_pt, .dir = 0, .radius = 140, .a = w_ab, .src = killer } });
                revived_any = true;
            }
            setAllyKillerSlot(&kh.kit.dyn.perm_u, i, 0);
        }
    }
    if (revived_any) {
        g.emit(.{ .area = .{ .p = c.posOf(g, victim), .dir = 0, .radius = 160, .a = w_ab, .src = killer, .variant = 1 } });
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 3) {
        const pos = c.posOf(g, e);
        const cur = cursor orelse pos;
        return !nearestHeroToCursor(g, e, pos, cur, 2500.0).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot == 2 and (h.kit.dyn.u[2] == 1 or h.kit.dyn.u[2] == 2)) {
        endSwing(g, e, h);
        _ = c.effect.dashUnit(g, e, .{ .cursor = cursor, .range = 380, .speed = 1250, .wall_mode = .cross_if_landable });
        return true;
    }
    if (slot == 3 and h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) {
        const ch = h.kit.dyn.channel;
        const elapsed = ch.dur - ch.t;
        if (elapsed < 0.4) return true;
        h.kit.dyn.channel = .{};
        fireComeuppanceVolley(g, e, h, ch.target, std.math.clamp(elapsed / ch.dur, 0.2, 1.0));
        return true;
    }
    return false;
}

fn fireComeuppanceVolley(g: *Game, e: Entity, h: *comp.Hero, target: Entity, charge_frac: f32) void {
    if (g.aliveUnit(target) == null) return;
    const rank = @max(@as(u8, 1), h.rank[3]);
    const max_bullets: f32 = @floatFromInt(4 + rank);
    const count: u8 = @max(@as(u8, 1), @as(u8, @intFromFloat(@round(max_bullets * charge_frac))));
    h.kit.dyn.u[4] = count;
    h.kit.dyn.u[5] = rank;
    h.kit.dyn.ent[2] = target;
    fireComeuppanceBullet(g, e, h, target, rank, 1);
    h.kit.dyn.u[4] -|= 1;
    h.kit.dyn.f[10] = 0.08;
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    if (slot != 3) return;
    fireComeuppanceVolley(g, e, h, target, 1.0);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const u = g.w.get(e, .unit).?;
    const pos = c.posOf(g, e);
    const rank = ctx.spell.rank;
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            const q_dmg = 45.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.70 * bonusAd(h, ctx.stats);
            const dir = c.dirTo(pos, ctx.cursor);
            const proj = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = u.team,
                .start = pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = 1500,
                .range = 850,
                .width = 75,
                .dmg = q_dmg,
                .return_dmg = q_dmg,
                .dtype = .physical,
                .return_dtype = .physical,
                .pierce = true,
                .ability = a,
                .color = a.color,
                .size = 42,
            });
            h.kit.dyn.ent[1] = proj;
            h.kit.dyn.u[1] = 0;
            h.kit.dyn.f[11] = 0;
        },
        1 => {
            if (h.kit.dyn.f[3] > 0) {
                h.kit.dyn.f[3] = 0;
                u.stealth = .none;
                return;
            }
            u.reveal = 0;
            u.stealth = .camouflage;
            h.kit.dyn.f[3] = 2.0;
            h.kit.dyn.u[6] = rank;
        },
        2 => {
            const anchor = findSwingAnchor(pos, ctx.cursor, 800.0);
            const hook_dir = c.dirTo(pos, anchor);
            const hook_range = @max(60.0, pos.dist(anchor) - u.radius);
            h.kit.dyn.pt[0] = anchor;
            h.kit.dyn.pt[1] = ctx.cursor;
            h.kit.dyn.f[7] = 0.45;
            h.kit.dyn.u[2] = 2;
            h.kit.dyn.u[3] = rank;
            if (h.kit.dyn.u[0] == 0) h.kit.dyn.ent[0] = .none;
            c.movement.stop(g.w.get(e, .mover).?);
            g.fields.clearSlot(g, e, 2);
            h.kit.dyn.ent[3] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = pos.add(hook_dir.mul(u.radius)),
                .dir = hook_dir,
                .speed = 2800,
                .range = hook_range,
                .width = 30,
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .dmg = 0,
                .dtype = .physical,
                .flags = .{ .ability = true },
                .ability = a,
                .color = a.color,
                .size = 24,
                .vfx_variant = 1,
            });
        },
        3 => {
            const tgt = nearestHeroToCursor(g, e, pos, ctx.cursor, 2500.0);
            if (tgt.isNone()) return;
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.f[0] = 0;
            h.kit.dyn.ent[0] = .none;
            h.kit.dyn.u[7] = 1;
            if (g.w.get(e, .pos)) |ep| ep.face = c.dirTo(pos, c.posOf(g, tgt)).angle();
            c.startChannel(h, 3, 2.5, ctx.cursor, tgt, true);
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;
    const pos = g.w.get(e, .pos) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const m = g.w.get(e, .mover).?;
    const o = g.w.get(e, .order).?;

    h.kit.dyn.f[1] = @max(0, h.kit.dyn.f[1] - c.dt);
    h.kit.dyn.f[2] = @max(0, h.kit.dyn.f[2] - c.dt);

    scanSlainAllies(g, e, h);

    // Passive 2nd rapid shot (unless canceled by move order -> grants MS).
    if (h.kit.dyn.u[0] == 1) {
        if (o.kind == .move) {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.f[0] = 0;
            h.kit.dyn.ent[0] = .none;
            h.kit.dyn.f[2] = 1.0;
        } else {
            h.kit.dyn.f[0] -= c.dt;
            if (h.kit.dyn.f[0] <= 0) {
                const tgt = h.kit.dyn.ent[0];
                h.kit.dyn.u[0] = 0;
                h.kit.dyn.ent[0] = .none;
                const b = g.w.get(e, .buffs).?;
                if (!c.effect.blocksAttack(b) and !b.has(.blind) and g.aimable(tgt, u.team)) {
                    const tu = g.w.get(tgt, .unit).?;
                    const tp = c.posOf(g, tgt);
                    if (tp.dist(pos.p) <= st.range + u.radius + tu.radius + 160.0) {
                        const mult: f32 = if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) 1.0 else 0.5;
                        _ = c.projectile.spawnHoming(g, .{
                            .src = e,
                            .team = u.team,
                            .start = pos.p,
                            .target = tgt,
                            .speed = 2400,
                            .dmg = st.ad * mult,
                            .dtype = .physical,
                            .flags = .{ .basic = true },
                            .color = data.hero(h.kind).color,
                            .size = 18,
                        });
                    }
                }
            }
        }
    }

    // Q Avengerang range extension per enemy hit & turnaround apex pulse.
    if (!h.kit.dyn.ent[1].isNone()) {
        if (g.w.get(h.kit.dyn.ent[1], .proj)) |pr| {
            if (pr.mode == .boomerang_out and pr.src.eql(e) and pr.nhits > h.kit.dyn.u[1]) {
                const added = pr.nhits - h.kit.dyn.u[1];
                pr.left += 500.0 * @as(f32, @floatFromInt(added));
                pr.max_range += 500.0 * @as(f32, @floatFromInt(added));
                h.kit.dyn.u[1] = pr.nhits;
            } else if (pr.mode == .boomerang_back and pr.src.eql(e) and h.kit.dyn.f[11] == 0) {
                h.kit.dyn.f[11] = 1;
                if (g.w.get(h.kit.dyn.ent[1], .pos)) |qp| {
                    g.emit(.{ .area = .{ .p = qp.p, .dir = qp.face, .radius = 90, .a = &data.hero(h.kind).abilities[0], .src = e, .variant = 1 } });
                }
            }
        } else {
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.u[1] = 0;
            h.kit.dyn.f[11] = 0;
        }
    }

    // W Going Rogue active camouflage & Scoundrel mana regen.
    if (h.kit.dyn.f[3] > 0) {
        if (u.reveal > 0 or u.stealth != .camouflage) {
            h.kit.dyn.f[3] = 0;
            u.stealth = .none;
        } else {
            if (nearWallOrBrush(g, e, pos.p)) {
                h.kit.dyn.f[3] = 2.0;
            } else {
                h.kit.dyn.f[3] -= c.dt;
                if (h.kit.dyn.f[3] <= 0) {
                    h.kit.dyn.f[3] = 0;
                    u.stealth = .none;
                }
            }
            if (hasScoundrelInRange(g, e, u.team, pos.p, 3500.0)) {
                h.mp = @min(st.mp, h.mp + @max(0.0, st.mp - h.mp) * 0.12 * c.dt);
            }
        }
    }

    // E Heroic Swing grapple hook flight -> latch -> circular swing & rapid fire.
    if (h.kit.dyn.u[2] == 2) {
        const b = g.w.get(e, .buffs).?;
        if (c.effect.blocksDash(b)) {
            endSwing(g, e, h);
        } else {
            c.movement.stop(m);
            h.kit.dyn.f[7] -= c.dt;
            const hook_alive = !h.kit.dyn.ent[3].isNone() and g.w.get(h.kit.dyn.ent[3], .proj) != null;
            if (!hook_alive or h.kit.dyn.f[7] <= 0) {
                if (hook_alive) g.w.kill(h.kit.dyn.ent[3]);
                h.kit.dyn.ent[3] = .none;
                const anchor = h.kit.dyn.pt[0];
                const dist = std.math.clamp(pos.p.dist(anchor), 150.0, 780.0);
                const from_anchor = pos.p.sub(anchor);
                const base_angle = from_anchor.angle();
                const to_cur = h.kit.dyn.pt[1].sub(pos.p);
                const radial = from_anchor.norm();
                const tang = Vec2.init(-radial.y, radial.x);
                const sign: f32 = if (to_cur.dot(tang) >= 0) 1.0 else -1.0;

                h.kit.dyn.f[4] = base_angle;
                h.kit.dyn.f[5] = dist;
                h.kit.dyn.f[6] = sign;
                h.kit.dyn.f[7] = 1.4;
                h.kit.dyn.f[8] = 0;
                h.kit.dyn.f[9] = 0.05;
                h.kit.dyn.u[2] = 1;
                const e_ab = &data.hero(h.kind).abilities[2];
                if (g.fields.spawnTether(e, .none, u.team, anchor, 1200.0, 1.45, 0, .physical)) |idx| {
                    g.fields.list[idx].p2 = anchor;
                    g.fields.list[idx].slot = 2;
                    g.fields.list[idx].static_target = true;
                    g.fields.list[idx].resolve_pull = false;
                }
                g.emit(.{ .area = .{ .p = anchor, .dir = base_angle, .radius = 90, .a = e_ab, .src = e } });
            }
        }
    } else if (h.kit.dyn.u[2] == 1) {
        const b = g.w.get(e, .buffs).?;
        if (c.effect.blocksDash(b) or h.kit.dyn.f[7] <= 0) {
            endSwing(g, e, h);
        } else {
            c.movement.stop(m);
            h.kit.dyn.f[7] -= c.dt;
            h.kit.dyn.f[8] += c.dt;
            const anchor = h.kit.dyn.pt[0];
            const rad = @max(120.0, h.kit.dyn.f[5]);
            const lin_spd = 900.0 + st.ms * 0.5;
            const ang_vel = (lin_spd / rad) * h.kit.dyn.f[6];
            const next_ang = h.kit.dyn.f[4] + ang_vel * c.dt;
            const next_p = anchor.add(Vec2.fromAngle(next_ang).mul(rad));

            if (g.nav.walkable(next_p)) {
                pos.face = next_p.sub(pos.p).angle();
                pos.p = c.kits.clampPos(g, e, next_p);
                h.kit.dyn.f[4] = next_ang;
            } else if (h.kit.dyn.f[8] >= 0.45) {
                pos.face = next_p.sub(pos.p).angle();
                pos.p = c.kits.clampPos(g, e, next_p);
                h.kit.dyn.f[4] = next_ang;
            } else {
                endSwing(g, e, h);
            }

            if (h.kit.dyn.u[2] == 1) {
                const tgt = nearestSwingTarget(g, e, pos.p, 650.0);
                if (!h.kit.dyn.channel.active and h.kit.dyn.u[0] == 0) h.kit.dyn.ent[0] = tgt;
                h.kit.dyn.f[9] -= c.dt;
                if (h.kit.dyn.f[9] <= 0) {
                    h.kit.dyn.f[9] += 0.14;
                    if (!tgt.isNone()) {
                        const rank = @max(@as(u8, 1), h.kit.dyn.u[3]);
                        const shot_dmg = 8.0 + 8.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.25 * st.ad;
                        const e_ab = &data.hero(h.kind).abilities[2];
                        _ = c.projectile.spawnHoming(g, .{
                            .src = e,
                            .team = u.team,
                            .start = pos.p,
                            .target = tgt,
                            .speed = 2400,
                            .dmg = shot_dmg,
                            .dtype = .physical,
                            .flags = .{ .ability = true },
                            .ability = e_ab,
                            .color = e_ab.color,
                            .size = 18,
                        });
                    }
                }
            }
        }
    }

    // R Comeuppance channel charge count & bullet volley.
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) {
        const ch = h.kit.dyn.channel;
        if (!m.moving and g.aliveUnit(ch.target) != null) {
            pos.face = c.dirTo(pos.p, c.posOf(g, ch.target)).angle();
        }
        const elapsed = @max(0.0, ch.dur - ch.t);
        const frac = std.math.clamp(elapsed / @max(ch.dur, 0.01), 0.15, 1.0);
        const max_b: f32 = @floatFromInt(4 + @max(@as(u8, 1), h.rank[3]));
        h.kit.dyn.u[7] = @max(@as(u8, 1), @as(u8, @intFromFloat(@ceil(max_b * frac))));
    } else if (h.kit.dyn.u[4] > 0) {
        h.kit.dyn.u[7] = h.kit.dyn.u[4];
    } else {
        h.kit.dyn.u[7] = 0;
    }

    if (h.kit.dyn.u[4] > 0) {
        h.kit.dyn.f[10] -= c.dt;
        if (h.kit.dyn.f[10] <= 0) {
            h.kit.dyn.f[10] += 0.08;
            fireComeuppanceBullet(g, e, h, h.kit.dyn.ent[2], h.kit.dyn.u[5], 0);
            h.kit.dyn.u[4] -|= 1;
        }
    }
}

test "akshan Q extends range on hit and passive 3-stack procs magic damage + shield" {
    const g = try c.testDuel(.akshan);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);

    // Trigger 3rd stack with basic attacks -> grants shield on champion proc.
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(p, .health).?.shield > 0 or g.w.get(p, .hero).?.kit.dyn.f[1] > 0);
}

test "akshan E swing deals damage and resets on takedown; W marks scoundrel and revives ally" {
    const g = try c.testDuel(.akshan);
    defer g.destroy();

    const p = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(ally, .{ .x = 6550, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    // Foe slays ally -> becomes Scoundrel.
    g.w.get(ally, .health).?.hp = 1;
    g.hit(.{ .src = foe, .dst = ally, .amount = 500, .dtype = .true_damage });
    g.tick();
    try std.testing.expect(!g.w.get(ally, .unit).?.alive);

    // Cast E near foe -> creates tether in slot 2 while swinging.
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(p, .hero).?.cd[2] > 0);
    var has_swing_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(p) and f.slot == 2 and f.static_target and !f.resolve_pull) {
            has_swing_tether = true;
            break;
        }
    }
    try std.testing.expect(has_swing_tether);

    // Akshan slays the Scoundrel -> E resets and ally revives.
    g.events.clearRetainingCapacity();
    g.w.get(foe, .health).?.hp = 1;
    g.hit(.{ .src = p, .dst = foe, .amount = 500, .dtype = .true_damage });
    g.tick();
    try std.testing.expectEqual(@as(f32, 0), g.w.get(p, .hero).?.cd[2]);
    try std.testing.expect(g.w.get(ally, .unit).?.alive);
    var revive_area_count: usize = 0;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (std.mem.eql(u8, ar.a.name, def.abilities[1].name)) {
            revive_area_count += 1;
        },
        else => {},
    };
    try std.testing.expect(revive_area_count >= 2);
}

test "akshan R channels and fires executing bullets" {
    const g = try c.testDuel(.akshan);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7600, .y = 7000 });
    g.tick();

    const ehp = g.w.get(foe, .health).?;
    ehp.hp = ehp.max * 0.4;
    const hp0 = ehp.hp;
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7600, .y = 7000 } } });
    c.runSim(g, 1.5);
    try std.testing.expect(g.w.get(p, .hero).?.kit.dyn.u[7] >= 3);
    c.runSim(g, 2.2);
    try std.testing.expect(ehp.hp < hp0);
    try std.testing.expectEqual(@as(u8, 0), g.w.get(p, .hero).?.kit.dyn.u[7]);
    var r_area_count: usize = 0;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (std.mem.eql(u8, ar.a.name, def.abilities[3].name)) {
            r_area_count += 1;
        },
        else => {},
    };
    try std.testing.expect(r_area_count >= 5);
}

//! Clean-room kit implementation for Viego (the Ruined King).
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const corpse_duration: f32 = 8.0;
const corpse_click_snap_radius: f32 = 150.0;
const corpse_click_range: f32 = 350.0;
const corpse_auto_range: f32 = 200.0;

const q_mark_dur: f32 = 5.0;
const q_non_hero_onhit_cap: f32 = 250.0;

const w_dash_range: f32 = 300.0;
const w_dash_speed: f32 = 1100.0;
const w_bolt_range: f32 = 850.0;
const w_bolt_speed: f32 = 1300.0;
const w_bolt_width: f32 = 60.0;
const w_stun_dur: f32 = 1.0;

const e_mist_radius: f32 = 375.0;
const e_mist_dur: f32 = 4.0;

const r_blink_speed: f32 = 4500.0;
const r_knockback_dist: f32 = 250.0;

const w_bolt_def: data.Ability = .{
    .name = "千载幽咽",
    .desc = "黑雾冲击命中首位敌人造成魔法伤害与眩晕",
    .kind = .bolt,
    .style = .bolt_magic,
    .cd = 0,
    .mana = 0,
    .dtype = .magic,
    .range = w_bolt_range,
    .radius = w_bolt_width,
    .speed = w_bolt_speed,
    .cc = .stun,
    .cc_dur = w_stun_dur,
};

pub const def: data.HeroDef = .{
    .name = "佛耶戈",
    .title = "破败之王",
    .role = "战士 / 刺客",
    .lore = "执念不灭的亡国君王，操纵黑雾侵蚀疆场，并占据败者躯壳继续杀戮。",
    .passive = .{ "君命已逝", "参与击杀敌方英雄后可占据其亡魂，回复生命并暂获其基础技能与一次免费痛贯天灵。" },
    .base = .{
        .hp = 630,
        .mp = 0,
        .hp_regen = 1.6,
        .mp_regen = 0,
        .ad = 57,
        .armor = 34,
        .mr = 32,
        .attack_speed = 0.658,
        .ms = 345,
        .range = 200,
    },
    .per = .{
        .hp = 109,
        .mp = 0,
        .hp_regen = 0.16,
        .mp_regen = 0,
        .ad = 3.5,
        .armor = 5.0,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .trinity_force, .sundered_sky, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{
            .name = "破败王剑",
            .desc = "被动使普攻附带当前生命百分比额外伤害并在技能命中后触发双击回血；主动向前刺出一道破败剑气。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 5,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 10,
            .ad = 0.40,
            .dtype = .physical,
            .range = 600,
            .radius = 65,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "千载幽咽",
            .desc = "向前短距突进并掷出凝聚黑雾，眩晕首位命中的敌人。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 14,
            .cd_per = 2,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 40,
            .ad = 0.60,
            .dtype = .magic,
            .range = w_bolt_range,
            .radius = w_bolt_width,
            .speed = w_bolt_speed,
            .windup = 0.12,
            .recover = 0.10,
            .cc = .stun,
            .cc_dur = w_stun_dur,
        },
        .{
            .name = "茫茫焦土",
            .desc = "施放一片黑雾区域，佛耶戈身处黑雾内获得伪装、移速与攻速加成。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 22,
            .cd_per = 3,
            .mana = 0,
            .range = 750,
            .radius = e_mist_radius,
            .buff_dur = e_mist_dur,
            .windup = 0.10,
            .recover = 0.08,
        },
        .{
            .name = "痛贯天灵",
            .desc = "闪现至目标地点重斩范围内生命最低的敌人造成已损失生命处决伤害，并击退其余敌人。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 30,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 75,
            .ad = 0.60,
            .dtype = .physical,
            .range = 500,
            .radius = 300,
            .windup = 0.20,
            .recover = 0.12,
        },
    },
};

fn qPct(h: *const comp.Hero) f32 {
    if (h.rank[0] == 0) return 0;
    return 0.05 + 0.01 * @as(f32, @floatFromInt(h.rank[0]));
}

fn qOnHitMagic(g: *const Game, h: *const comp.Hero, target: Entity) f32 {
    const pct = qPct(h);
    if (pct <= 0) return 0;
    const tu = g.w.get(target, .unit) orelse return 0;
    if (tu.kind.structure()) return 0;
    const thp = g.w.get(target, .health) orelse return 0;
    const raw = thp.hp * pct;
    return if (tu.kind == .hero) raw else @min(raw, q_non_hero_onhit_cap);
}

fn markTarget(h: *comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            d.f[i] = q_mark_dur;
            return;
        }
    }
    for (0..3) |i| {
        if (d.ent[i].isNone() or d.f[i] <= 0) {
            d.ent[i] = target;
            d.f[i] = q_mark_dur;
            return;
        }
    }
    d.ent[0] = target;
    d.f[0] = q_mark_dur;
}

fn hasMark(h: *const comp.Hero, target: Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| {
        if (d.f[i] > 0 and d.ent[i].eql(target)) return true;
    }
    return false;
}

fn consumeMark(h: *comp.Hero, target: Entity) bool {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.f[i] > 0 and d.ent[i].eql(target)) {
            d.ent[i] = .none;
            d.f[i] = 0;
            return true;
        }
    }
    return false;
}

fn insideOwnMist(g: *const Game, e: Entity, pos: Vec2) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and pos.dist(f.p) <= f.radius) {
            return true;
        }
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.f[i] > 0) {
            d.f[i] -= c.dt;
            if (d.f[i] <= 0) {
                d.f[i] = 0;
                d.ent[i] = .none;
            }
        }
    }

    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const in_mist = insideOwnMist(g, e, pos);
    d.u[1] = if (in_mist) 1 else 0;
    if (in_mist) {
        if (u.reveal <= 0) u.stealth = .camouflage;
    } else if (u.stealth == .camouflage) {
        u.stealth = .none;
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (c.dynConst(h).u[1] == 0) return;
    const r_idx: f32 = @floatFromInt(@max(1, h.rank[2]) - 1);
    s.ms *= 1.0 + 0.30 + 0.05 * r_idx;
    s.as_pct += 0.20 + 0.10 * r_idx;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const ku = g.w.get(killer, .unit) orelse return;
    const vu = g.w.get(victim, .unit) orelse return;
    if (ku.team == vu.team or vu.kind != .hero) return;
    const vh = g.w.get(victim, .hero) orelse return;
    const vhp = g.w.get(victim, .health) orelse return;
    const vp = c.posOf(g, victim);

    for (g.fields.list) |f| {
        if (f.kind == .corpse and f.left > 0 and f.owner.eql(victim)) return;
    }
    _ = g.fields.spawnCorpse(victim, vu.team, vp, .{
        .kind = vh.kind,
        .level = vh.level,
        .items = vh.items,
        .max_hp = vhp.max,
    }, corpse_duration);
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    if (h.spell.morph.active) return false;
    const u = g.w.get(e, .unit) orelse return false;
    const idx = c.field.Pool.findNearestCorpse(&g.fields, p, 1 - u.team, corpse_click_snap_radius) orelse return false;
    const corpse_pos = g.fields.list[idx].p;
    if (corpse_pos.dist(c.posOf(g, e)) > corpse_click_range) return false;
    return c.spellbook.beginMorph(g, e, idx);
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return c.dynConst(h).f[0] > 0 or c.dynConst(h).f[1] > 0 or c.dynConst(h).f[2] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = e;
    const bonus_magic = qOnHitMagic(g, h, target);
    const marked = hasMark(h, target);
    return .{
        .magic_bonus = bonus_magic,
        .hit_style = if (marked) .cleave else null,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (!consumeMark(h, target)) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind.structure()) return;
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const q_rank = @max(1, h.rank[0]);
    const second_phys = st.ad * (0.20 + 0.05 * @as(f32, @floatFromInt(q_rank - 1)));
    const second_magic = qOnHitMagic(g, h, target);

    g.hit(.{
        .src = e,
        .dst = target,
        .amount = second_phys,
        .dtype = .physical,
        .flags = .{ .basic = true, .proc = true },
        .style = .cleave,
    });
    if (second_magic > 0) {
        g.hit(.{
            .src = e,
            .dst = target,
            .amount = second_magic,
            .dtype = .magic,
            .flags = .{ .proc = true },
        });
    }
    const heal_mult: f32 = if (tu.kind == .hero) 1.35 else 0.50;
    _ = c.effect.healUnit(g, e, e, (second_phys + second_magic) * heal_mult);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = g;
    _ = src;
    _ = dealt;
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    markTarget(h, dst);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const rank = @max(1, ctx.spell.rank);
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;

    switch (ctx.slot) {
        0 => castQ(g, e, h, u.team, pos, ctx.cursor, a, ctx.dmg),
        1 => castW(g, e, u, pos, ctx.cursor, a, ctx.dmg),
        2 => castE(g, e, u.team, pos, ctx.cursor, a),
        3 => castR(g, e, h, u.team, pos, ctx.cursor, a, rank, ctx.dmg, ctx.stats),
        else => {},
    }
}

fn castQ(g: *Game, e: Entity, h: *comp.Hero, team: u8, pos: Vec2, cursor: Vec2, a: *const data.Ability, dmg: f32) void {
    const dir = c.dirTo(pos, cursor);
    const targets = c.effect.queryRect(g, e, team, pos, dir.angle(), a.range, a.radius, .{});
    _ = c.strikeList(g, e, targets, a, dmg, .none, 0, 0);
    for (targets.slice()) |dst| markTarget(h, dst);
    g.emit(.{ .area = .{ .p = pos.add(dir.mul(a.range * 0.5)), .dir = dir.angle(), .radius = a.radius, .a = a, .src = e } });
}

fn castW(g: *Game, e: Entity, u: *const comp.Unit, pos: Vec2, cursor: Vec2, a: *const data.Ability, dmg: f32) void {
    const dir = c.dirTo(pos, cursor);
    _ = c.effect.dashUnit(g, e, .{
        .cursor = cursor,
        .range = w_dash_range,
        .speed = w_dash_speed,
        .wall_mode = .cross_if_landable,
    });
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = pos.add(dir.mul(u.radius)),
        .dir = dir,
        .speed = w_bolt_speed,
        .range = w_bolt_range,
        .width = w_bolt_width,
        .dmg = dmg,
        .dtype = .magic,
        .pierce = false,
        .ability = &w_bolt_def,
        .color = a.color,
    });
}

fn castE(g: *Game, e: Entity, team: u8, pos: Vec2, cursor: Vec2, a: *const data.Ability) void {
    const delta = cursor.sub(pos);
    const dist = @min(delta.len(), a.range);
    const center = pos.add(delta.norm().mul(dist));
    _ = g.fields.spawnGroundZone(e, team, center, a.radius, a.buff_dur, 0, 0, .magic);
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = a.radius, .a = a, .src = e } });
}

fn castR(g: *Game, e: Entity, h: *comp.Hero, team: u8, pos: Vec2, cursor: Vec2, a: *const data.Ability, rank: u8, dmg: f32, st: data.Stats) void {
    const dir = c.dirTo(pos, cursor);
    const dist = @min(pos.dist(cursor), a.range);
    const land_p = c.kits.clampPos(g, e, pos.add(dir.mul(dist)));
    _ = c.effect.dashUnit(g, e, .{
        .cursor = land_p,
        .range = a.range,
        .speed = r_blink_speed,
        .wall_mode = .free,
    });

    const targets = c.effect.queryCircle(g, e, team, land_p, a.radius, .{});
    var primary: Entity = .none;
    var best_hp: f32 = std.math.floatMax(f32);
    var best_is_hero = false;

    for (targets.slice()) |dst| {
        const tu = g.w.get(dst, .unit) orelse continue;
        const thp = g.w.get(dst, .health) orelse continue;
        const is_hero = tu.kind == .hero;
        if (is_hero and !best_is_hero) {
            best_is_hero = true;
            best_hp = thp.hp;
            primary = dst;
        } else if (is_hero == best_is_hero and thp.hp < best_hp) {
            best_hp = thp.hp;
            primary = dst;
        }
    }

    const crit_mult: f32 = 1.0 + st.crit * 0.75;
    const exec_pct: f32 = 0.15 + 0.05 * @as(f32, @floatFromInt(rank -| 1));

    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        markTarget(h, dst);
        if (dst.eql(primary)) {
            const thp = g.w.get(dst, .health).?;
            const missing = @max(0.0, thp.max - thp.hp);
            const exec_dmg = (dmg + missing * exec_pct) * crit_mult;
            g.hit(.{
                .src = e,
                .dst = dst,
                .amount = exec_dmg,
                .dtype = .physical,
                .flags = .{ .ability = true, .crit = st.crit > 0 },
                .style = a.style,
            });
            _ = c.effect.applyCc(g, e, dst, .slow, 0.25, 0.99);
        } else {
            g.hit(.{
                .src = e,
                .dst = dst,
                .amount = dmg * crit_mult,
                .dtype = .physical,
                .flags = .{ .ability = true, .crit = st.crit > 0 },
                .style = a.style,
            });
            c.effect.displaceUnit(g, dst, land_p, r_knockback_dist);
        }
    }
    g.emit(.{ .area = .{ .p = land_p, .dir = dir.angle(), .radius = a.radius, .a = a, .src = e } });

    if (h.spell.morph.active) c.spellbook.endMorph(g, e);
}

test "viego kit" {
    _ = c.kit_api.build(@This());
    try std.testing.expectEqual(@as(usize, 4), def.abilities.len);
    try std.testing.expectEqual(data.ResourceKind.none, def.resource);
    try std.testing.expect(def.base.hp > 0 and def.build.len > 0);

    const kind: data.HeroKind = if (@hasField(data.HeroKind, "viego")) @field(data.HeroKind, "viego") else .warden;
    const g = try c.testDuel(kind);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;
    const u = g.w.get(p, .unit).?;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    const p0 = c.posOf(g, p);
    g.teleport(foe, p0.add(.{ .x = 200, .y = 0 }));
    g.teleport(foe2, p0.add(.{ .x = 260, .y = 40 }));

    // Q: Active stab + double-strike mark + passive current-HP on-hit + heal.
    const st = g.w.get(p, .stats).?.*;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    special(.{
        .g = g,
        .e = p,
        .h = h,
        .slot = 0,
        .spell = .{ .def = &def.abilities[0], .owner_kind = kind, .origin_slot = 0, .rank = 5 },
        .dmg = def.abilities[0].damage(5, st),
        .cursor = c.posOf(g, foe),
        .stats = st,
    });
    try std.testing.expect(hasMark(h, foe));
    const mod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(mod.magic_bonus > 0);
    g.w.get(p, .health).?.hp = g.w.get(p, .health).?.max * 0.5;
    const hp_before_ds = g.w.get(p, .health).?.hp;
    onBasicAttack(g, p, foe);
    try std.testing.expect(!hasMark(h, foe));
    c.runSim(g, 0.1);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(p, .health).?.hp > hp_before_ds);

    // W: Short dash + mist bolt stunning target.
    special(.{
        .g = g,
        .e = p,
        .h = h,
        .slot = 1,
        .spell = .{ .def = &def.abilities[1], .owner_kind = kind, .origin_slot = 1, .rank = 5 },
        .dmg = def.abilities[1].damage(5, st),
        .cursor = c.posOf(g, foe),
        .stats = st,
    });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // E: Mist zone grants camouflage + MS + AS inside mist.
    special(.{
        .g = g,
        .e = p,
        .h = h,
        .slot = 2,
        .spell = .{ .def = &def.abilities[2], .owner_kind = kind, .origin_slot = 2, .rank = 5 },
        .dmg = 0,
        .cursor = c.posOf(g, p),
        .stats = st,
    });
    u.reveal = 0;
    tick(g, p, h);
    try std.testing.expectEqual(comp.Stealth.camouflage, u.stealth);
    var mist_st = st;
    stats(h, &mist_st);
    try std.testing.expect(mist_st.ms > st.ms and mist_st.as_pct > st.as_pct);

    // P: Takedown spawns corpse, click/proximity triggers morph, R resets morph + executes lowest HP & knocks others.
    onHeroTakedown(g, p, foe2);
    const corpse_idx = c.field.Pool.findNearestCorpse(&g.fields, c.posOf(g, foe2), 1 - u.team, 100);
    try std.testing.expect(corpse_idx != null);
    g.teleport(p, c.posOf(g, foe2));
    try std.testing.expect(onMoveOrder(g, p, c.posOf(g, foe2)));
    try std.testing.expect(h.spell.morph.active);

    // R Heartbreaker executes lowest-HP enemy and cleanly exits morph.
    g.w.get(foe, .health).?.hp = g.w.get(foe, .health).?.max * 0.25;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expect(!h.spell.morph.active);
    try std.testing.expectEqual(kind, h.kind);
}

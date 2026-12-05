const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const max_ferocity: f32 = 4.0;
const decay_time: f32 = 8.0;
const leap_extra_range: f32 = 620.0;
const leap_speed: f32 = 1800.0;
const leap_linger: f32 = 0.25;
const r_fade_time: f32 = 1.0;
const emp_e_root_dur: f32 = 1.75;
const w_radius: f32 = 475.0;
const e_range: f32 = 1000.0;
const e_speed: f32 = 1800.0;
const e_width: f32 = 70.0;

const emp_e_ability: data.Ability = .{
    .name = "Empowered Bola Strike",
    .desc = "Throws a weighted bola that roots the first enemy hit for 1.75s.",
    .kind = .special,
    .style = .bolt_phys,
    .cd = 0,
    .mana = 0,
    .dtype = .physical,
    .range = e_range,
    .radius = e_width,
    .speed = e_speed,
    .cc = .root,
    .cc_amt = 1.0,
    .cc_dur = emp_e_root_dur,
};

pub const def: data.HeroDef = .{
    .name = "Rengar",
    .title = "the Pridestalker",
    .role = "Assassin / Fighter",
    .lore = "A ferocious vastayan trophy hunter who stalks prey from brush and shadow.",
    .passive = .{
        "Unseen Predator",
        "In brush or camouflage, basic attacks leap to targets and build Ferocity. Unique takedowns grant % AD.",
    },
    .base = .{
        .hp = 590,
        .mp = 4,
        .hp_regen = 7,
        .mp_regen = 0,
        .ad = 68,
        .armor = 34,
        .mr = 32,
        .attack_speed = 0.667,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 99,
        .mp = 0,
        .hp_regen = 0.5,
        .mp_regen = 0,
        .ad = 3,
        .armor = 4.2,
        .mr = 2.05,
        .as_pct = 0.03,
    },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .ferocity,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .infinity_edge, .deaths_dance },
    .abilities = .{
        .{
            .name = "Savagery",
            .desc = "Resets basic attack, deals bonus physical damage and grants attack speed. At 4 Ferocity, deals massive damage and ignores cooldown.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 6.0,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 30,
            .dmg_per = 30,
            .ad = 0,
            .dtype = .physical,
            .range = 200,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "Battle Roar",
            .desc = "Roars for magic damage and heals 50% of recent damage taken. At 4 Ferocity, also cleanses all crowd control.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 18.0,
            .cd_per = 1.5,
            .mana = 0,
            .dmg = 50,
            .dmg_per = 30,
            .ap = 0.80,
            .dtype = .magic,
            .radius = w_radius,
            .windup = 0.1,
            .recover = 0.1,
        },
        .{
            .name = "Bola Strike",
            .desc = "Hurls a bola that deals physical damage and slows. At 4 Ferocity, roots the target for 1.75s.",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 12.0,
            .cd_per = 1.0,
            .mana = 0,
            .dmg = 70,
            .dmg_per = 50,
            .ad = 0.80,
            .dtype = .physical,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .windup = 0.25,
            .recover = 0.1,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 1.75,
        },
        .{
            .name = "Thrill of the Hunt",
            .desc = "Fades into camouflage with bonus movement speed, reveals the nearest enemy hero, and empowers the next leap to crit and shred armor.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120.0,
            .cd_per = 30.0,
            .mana = 0,
            .range = 2500,
            .windup = 0.1,
            .recover = 0.05,
        },
    },
};

fn addFerocity(h: *comp.Hero, amount: f32) void {
    h.mp = @min(max_ferocity, h.mp + amount);
    h.kit.dyn.f[6] = decay_time;
}

fn spendAllFerocity(h: *comp.Hero) void {
    h.mp = 0;
    h.kit.dyn.u[1] = 0;
    h.kit.dyn.f[6] = 0;
}

fn recentDamage(h: *const comp.Hero) f32 {
    var sum: f32 = 0;
    for (h.kit.dyn.f[0..4]) |v| sum += v;
    return sum;
}

fn cleanseCc(b: *comp.Buffs) void {
    const cc_kinds = [_]comp.BuffKind{
        .slow,    .root, .grounded, .silence, .disarm,    .blind, .stun,
        .knockup, .fear, .charm,    .taunt,   .suppress,  .polymorph,
    };
    for (cc_kinds) |k| b.remove(k);
}

fn revealNearestHero(g: *Game, e: Entity, h: *comp.Hero, pos: Vec2, team: u8) void {
    const r_idx = c.rankIdx(h.kit.dyn.u[4], 3);
    const ranges = [3]f32{ 2500, 3000, 3500 };
    const max_r = ranges[r_idx];
    var best: Entity = .none;
    var best_d: f32 = max_r;
    for (g.heroes[1 - team]) |fe| {
        if (g.aliveUnit(fe) == null or c.kits.realmIsolated(g, e, fe)) continue;
        const d = c.posOf(g, fe).dist(pos);
        if (d <= best_d) {
            best_d = d;
            best = fe;
        }
    }
    h.kit.dyn.ent[0] = best;
    if (!best.isNone()) {
        if (g.w.get(best, .unit)) |tu| tu.reveal = @max(tu.reveal, 0.25);
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        h.mp = 0;
    }

    // Recent damage taken buckets (4 x 0.5s = 2.0s window)
    d.f[4] += c.dt;
    while (d.f[4] >= 0.5) {
        d.f[4] -= 0.5;
        d.u[6] = (d.u[6] + 1) % 4;
        d.f[d.u[6]] = 0;
    }

    // Ferocity decay out of combat
    if (h.mp > 0) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0) spendAllFerocity(h);
    }

    // Q empowered-attack and AS buff timers
    if (d.f[7] > 0) {
        d.f[7] -= c.dt;
        if (d.f[7] <= 0) {
            d.f[7] = 0;
            d.u[2] = 0;
        }
    }
    if (d.f[8] > 0) {
        d.f[8] -= c.dt;
        if (d.f[8] <= 0) {
            d.f[8] = 0;
            d.f[9] = 0;
        }
    }

    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?;

    // R fade -> camouflage -> reveal nearest enemy
    if (d.u[3] == 1) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            const r_idx = c.rankIdx(d.u[4], 3);
            const r_durs = [3]f32{ 7.0, 10.0, 14.0 };
            d.u[3] = 2;
            d.f[5] = r_durs[r_idx];
            u.stealth = .camouflage;
            u.reveal = 0;
        }
    } else if (d.u[3] == 2) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            d.u[3] = 0;
            d.f[5] = 0;
            u.stealth = .none;
        } else {
            u.stealth = .camouflage;
            revealNearestHero(g, e, h, pos.p, u.team);
        }
    }

    // Leap readiness from brush or R camouflage
    if (u.brush != 0 or d.u[3] == 2) {
        d.f[10] = leap_linger;
    } else if (d.f[10] > 0) {
        d.f[10] = @max(0.0, d.f[10] - c.dt);
    }

    // Trigger leap dash onto basic-attack target when outside melee range
    const at = g.w.get(e, .attack).?;
    const m = g.w.get(e, .mover).?;
    if (d.u[5] != 0 and m.dash_t <= 0 and at.windup <= 0) {
        d.u[5] = 0;
    }
    if (d.f[10] > 0 and d.u[5] == 0 and m.dash_t <= 0 and at.windup > 0 and !at.target.isNone()) {
        if (g.aimable(at.target, u.team)) {
            const st = g.w.get(e, .stats).?;
            const tu = g.w.get(at.target, .unit).?;
            const tp = g.w.get(at.target, .pos).?.p;
            const melee_reach = st.range + u.radius + tu.radius;
            if (pos.p.dist(tp) > melee_reach + 20.0) {
                const back = pos.p.sub(tp).norm();
                const land = tp.add(back.mul(u.radius + tu.radius + 40.0));
                if (c.effect.dashUnit(g, e, .{
                    .cursor = land,
                    .range = st.range + leap_extra_range,
                    .speed = leap_speed,
                    .wall_mode = .cross_if_landable,
                })) {
                    d.u[5] = if (d.u[3] == 2) 2 else 1;
                    at.windup = m.dash_t;
                }
            }
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    const stacks: u16 = @min(@as(u16, 5), d.perm_u);
    if (stacks > 0) {
        const pct = 0.01 * @as(f32, @floatFromInt(stacks * stacks));
        s.ad *= 1.0 + pct;
    }
    if (d.f[8] > 0) s.as_pct += d.f[9];
    if (d.u[3] == 2) {
        const r_idx = c.rankIdx(d.u[4], 3);
        const ms_bonuses = [3]f32{ 0.30, 0.40, 0.50 };
        s.ms *= 1.0 + ms_bonuses[r_idx];
    }
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (c.dynConst(h).f[10] > 0) leap_extra_range else 0;
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).u[3] == 2;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return c.dynConst(h).u[5] != 0 and slot < 3;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (d.u[3] == 2) {
        if (slot == 0) {
            if (g.w.get(e, .unit)) |u| u.reveal = 0;
        } else {
            d.u[3] = 0;
            d.f[5] = 0;
            if (g.w.get(e, .unit)) |u| u.stealth = .none;
        }
    }
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[2] != 0 or d.u[5] != 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?;
    var mod: c.kit_api.BasicAttackMod = .{};

    if (d.u[2] == 1) {
        const q_idx = c.rankIdx(h.rank[0], 5);
        const base_q = 30.0 + 30.0 * @as(f32, @floatFromInt(q_idx));
        const extra_ratio = 0.05 * @as(f32, @floatFromInt(q_idx));
        mod.extra_phys += base_q + extra_ratio * st.ad;
        mod.hit_style = .arc_slash;
    } else if (d.u[2] == 2) {
        const q_idx = c.rankIdx(h.rank[0], 5);
        const base_q = 40.0 + 40.0 * @as(f32, @floatFromInt(q_idx));
        const extra_ratio = 0.40 + 0.10 * @as(f32, @floatFromInt(q_idx));
        mod.extra_phys += base_q + extra_ratio * st.ad;
        mod.hit_style = .arc_slash;
    }

    if (d.u[5] == 2 or d.u[3] == 2) {
        mod.force_crit = true;
    }
    return mod;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    d.f[6] = decay_time;

    if (d.u[2] != 0) {
        d.u[2] = 0;
        d.f[7] = 0;
    }

    if ((d.f[10] > 0 or d.u[5] != 0) and d.u[1] == 0) {
        d.u[1] = 1;
        addFerocity(h, 1.0);
    }

    if (d.u[5] == 2 or d.u[3] == 2) {
        const r_idx = c.rankIdx(d.u[4], 3);
        const shreds = [3]f32{ 12.0, 18.0, 24.0 };
        if (g.w.get(target, .buffs)) |tb| {
            tb.add(.{ .kind = .stats, .stats = .{ .armor = -shreds[r_idx] }, .time = 4.0, .src = e });
        }
        d.u[3] = 0;
        d.f[5] = 0;
    }
    d.u[5] = 0;
}

pub fn onHurt(_: *Game, _: Entity, h: *comp.Hero, _: f32, dealt: f32, _: data.DamageType) void {
    const d = c.dyn(h);
    d.f[d.u[6] % 4] += dealt;
    d.f[6] = decay_time;
}

pub fn onDamageDealt(_: *Game, _: Entity, _: Entity, h: *comp.Hero, _: *const comp.Unit, dealt: f32, _: comp.DamageFlags) void {
    if (dealt > 0) c.dyn(h).f[6] = decay_time;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const kh = g.w.get(killer, .hero) orelse return;
    const vh = g.w.get(victim, .hero) orelse return;
    const bit: u8 = @as(u8, 1) << @intCast(@min(vh.slot, 4));
    var mask: u8 = @intFromFloat(@round(kh.kit.dyn.perm_f));
    if ((mask & bit) != 0) return;
    mask |= bit;
    kh.kit.dyn.perm_f = @floatFromInt(mask);
    kh.kit.dyn.perm_u = @min(@as(u16, 5), @as(u16, @popCount(mask)));
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot >= 3 or h.rank[slot] == 0 or h.mp < max_ferocity) return false;
    if (h.cast.slot < 4 or h.cast_lock > 0) return false;
    const m = g.w.get(e, .mover).?;
    if (m.dash_t > 0 and !canCastDuringDash(h, slot)) return false;

    const b = g.w.get(e, .buffs).?;
    if (slot == 1) {
        if (b.has(.stasis)) return false;
    } else if (c.effect.blocksCast(b)) {
        return false;
    }

    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?;
    const st = g.w.get(e, .stats).?.*;
    const hd = c.data.hero(h.kind);
    const a = &hd.abilities[slot];

    spendAllFerocity(h);
    h.recall = 0;
    h.cast_lock = a.windup + a.recover;
    if (slot != 0 or d.u[3] != 2) {
        u.reveal = 1.2;
        if (d.u[3] == 2) {
            d.u[3] = 0;
            d.f[5] = 0;
            u.stealth = .none;
        }
    } else {
        u.reveal = 0;
    }
    if (slot == 2) pos.face = cursor.sub(pos.p).norm().angle();

    g.emit(.{ .cast = .{ .src = e, .slot = slot, .p = pos.p, .dir = pos.face, .a = a } });
    g.emit(.{ .release = .{ .src = e, .slot = slot, .p = pos.p, .dir = pos.face, .a = a } });

    switch (slot) {
        0 => {
            const at = g.w.get(e, .attack).?;
            at.cd = 0;
            at.windup = 0;
            d.u[2] = 2;
            d.f[7] = 3.0;
            d.f[8] = 5.0;
            d.f[9] = 0.50 + 0.03 * @as(f32, @floatFromInt(h.level));
        },
        1 => {
            cleanseCc(b);
            const emp_w_dmg = 50.0 + 10.0 * @as(f32, @floatFromInt(h.level)) + 0.80 * st.ap;
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = w_radius, .a = a, .src = e } });
            _ = c.circleHit(g, e, pos.p, w_radius, a, emp_w_dmg, .none, 0, 0, .{});
            const heal_amt = recentDamage(h) * 0.50;
            if (heal_amt > 0) _ = c.effect.healUnit(g, e, e, heal_amt);
            b.add(.{ .kind = .ms, .value = 0.30, .time = 1.5, .src = e });
        },
        2 => {
            const emp_e_dmg = 50.0 + 15.0 * @as(f32, @floatFromInt(h.level)) + 0.80 * st.ad;
            const dir = c.dirTo(pos.p, cursor);
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = pos.p.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = e_speed,
                .range = e_range,
                .width = e_width,
                .dmg = emp_e_dmg,
                .dtype = .physical,
                .ability = &emp_e_ability,
                .color = hd.color,
            });
        },
        else => unreachable,
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;

    switch (ctx.slot) {
        0 => {
            const at = g.w.get(e, .attack).?;
            at.cd = 0;
            at.windup = 0;
            d.u[2] = 1;
            d.f[7] = 3.0;
            d.f[8] = 3.0;
            d.f[9] = 0.40;
            if (d.u[3] == 2) u.reveal = 0;
            addFerocity(h, 1.0);
        },
        1 => {
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = w_radius, .a = ctx.spell.def, .src = e } });
            _ = c.circleHit(g, e, pos.p, w_radius, ctx.spell.def, ctx.dmg, .none, 0, 0, .{});
            const heal_amt = recentDamage(h) * 0.50;
            if (heal_amt > 0) _ = c.effect.healUnit(g, e, e, heal_amt);
            addFerocity(h, 1.0);
        },
        2 => {
            _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, e_speed, e_range, e_width, false);
            addFerocity(h, 1.0);
        },
        3 => {
            d.u[3] = 1;
            d.u[4] = ctx.spell.rank;
            d.f[5] = r_fade_time;
            d.f[6] = decay_time;
        },
        else => {},
    }
}

pub fn aiCombo(
    g: *Game,
    e: Entity,
    h: *comp.Hero,
    st: *data.Stats,
    p: Vec2,
    slot: u8,
    a: *const data.Ability,
    tp: Vec2,
    vel: Vec2,
    dist: f32,
    ehp: *const comp.Health,
) bool {
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= st.range + 200.0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= w_radius * 0.9 or (h.mp >= max_ferocity and g.w.get(e, .buffs).?.has(.stun))) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= e_range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        3 => if (dist <= 2200.0 and dist > 400.0 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "rengar kit" {
    if (@hasField(data.HeroKind, "rengar")) {
        const g = try c.testDuel(@field(data.HeroKind, "rengar"));
        defer g.destroy();
        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.teleport(foe, .{ .x = 6560, .y = 7000 });
        g.tick();

        const ph = g.w.get(p, .hero).?;
        try c.std.testing.expectEqual(@as(f32, 0), ph.mp);

        // Q builds Ferocity and deals bonus damage on basic attack
        const hp0 = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
        g.command(p, .{ .attack = foe });
        c.runSim(g, 0.8);
        try c.std.testing.expect(ph.mp >= 1.0);
        try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);

        // W heals 50% of recent damage taken and builds Ferocity
        g.hit(.{ .src = foe, .dst = p, .amount = 400, .dtype = .true_damage });
        c.runSim(g, 0.1);
        const php_before_w = g.w.get(p, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
        c.runSim(g, 0.4);
        try c.std.testing.expect(g.w.get(p, .health).?.hp > php_before_w);

        // E slows and builds Ferocity
        const hp_before_e = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
        c.runSim(g, 0.6);
        try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e);
        try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

        // 4 Ferocity Empowered W cleanses stun
        ph.mp = 4.0;
        _ = c.effect.applyCc(g, foe, p, .stun, 2.0, 1.0);
        try c.std.testing.expect(g.w.get(p, .buffs).?.has(.stun));
        g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
        c.runSim(g, 0.2);
        try c.std.testing.expect(!g.w.get(p, .buffs).?.has(.stun));
        try c.std.testing.expectEqual(@as(f32, 0), ph.mp);

        // 4 Ferocity Empowered E roots 1.75s
        ph.mp = 4.0;
        g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
        c.runSim(g, 0.6);
        try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.root));

        // R grants camouflage, MS, and leap shreds armor
        g.command(p, .{ .move = c.posOf(g, p) });
        g.teleport(foe, .{ .x = 6950, .y = 7000 });
        g.tick();
        const armor0 = g.w.get(foe, .stats).?.armor;
        const ms0 = g.w.get(p, .stats).?.ms;
        g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
        c.runSim(g, 1.3);
        try c.std.testing.expectEqual(comp.Stealth.camouflage, g.w.get(p, .unit).?.stealth);
        try c.std.testing.expect(g.w.get(p, .stats).?.ms > ms0);
        g.command(p, .{ .attack = foe });
        c.runSim(g, 1.0);
        try c.std.testing.expect(g.w.get(foe, .stats).?.armor < armor0);

        // Bonetooth Necklace unique hero takedowns grant % AD
        const ad0 = g.w.get(p, .stats).?.ad;
        onHeroTakedown(g, p, foe);
        g.tick();
        try c.std.testing.expectEqual(@as(u16, 1), ph.kit.dyn.perm_u);
        try c.std.testing.expect(g.w.get(p, .stats).?.ad > ad0);
    }
}

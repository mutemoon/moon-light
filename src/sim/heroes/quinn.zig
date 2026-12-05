//! Quinn, Demacia's Wings — scout marksman/assassin with Harrier marks, blind Q, sight-pulse W, Vault E, and Behind Enemy Lines R.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const std = c.std;
const effect = c.effect;

const f_harrier_cd: usize = 0; // cooldown until next automatic Harrier mark
const f_mark_t: usize = 1; // remaining duration on active Vulnerable mark (4.0s)
const f_w_buff: usize = 2; // remaining Heightened Senses AS/MS burst duration (2.0s)
const f_w_reveal: usize = 3; // remaining W wide sight reveal duration (2.0s)
const f_e_dmg: usize = 4; // buffered E Vault physical damage

const u_r_state: usize = 0; // 0 = foot, 1 = channeling Behind Enemy Lines, 2 = mounted on Valor
const u_e_phase: usize = 1; // 0 = idle, 1 = dashing in to target

const ent_mark: usize = 0; // currently marked Vulnerable enemy
const ent_e_target: usize = 1; // target of E Vault dash

const pt_w_center: usize = 0; // W sight reveal origin
const pt_e_start: usize = 1; // Quinn position when E Vault began (for vault-back direction)

const harrier_dur: f32 = 4.0;
const harrier_acquire_range: f32 = 650.0;
const w_buff_dur: f32 = 2.0;
const w_reveal_radius: f32 = 2100.0;
const e_vault_back_range: f32 = 475.0;
const r_channel_dur: f32 = 1.5;
const r_recast_cd: f32 = 3.0;
const r_skystrike_radius: f32 = 700.0;

pub const def: data.HeroDef = .{
    .name = "Quinn",
    .title = "Demacia's Wings",
    .role = "Marksman / Assassin",
    .lore = "An elite ranger-knight of Demacia who operates behind enemy lines with her legendary eagle, Valor.",
    .passive = .{
        "Harrier",
        "Valor periodically marks nearby enemies as Vulnerable. Quinn's basic attacks against Vulnerable targets deal bonus physical damage and trigger Heightened Senses.",
    },
    .base = .{
        .hp = 535,
        .mp = 270,
        .hp_regen = 5.5,
        .mp_regen = 7.0,
        .ad = 59,
        .armor = 28,
        .mr = 30,
        .attack_speed = 0.668,
        .ms = 330,
        .range = 525,
    },
    .per = .{
        .hp = 107,
        .mp = 35,
        .hp_regen = 0.55,
        .mp_regen = 0.4,
        .ad = 2.7,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.031,
    },
    .projectile_speed = 2000,
    .visual_base = .plume,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .botrk, .deaths_dance },
    .abilities = .{
        .{
            .name = "Blinding Assault",
            .desc = "Valor flies out in a line, exploding on the first enemy hit to deal physical damage, blind enemies for 1.75s, and mark the primary target Vulnerable.",
            .kind = .bolt,
            .style = .bolt_phys,
            .cd = 11,
            .cd_per = 0.5,
            .mana = 55,
            .dmg = 65,
            .dmg_per = 35,
            .ad = 0.85,
            .ap = 0.50,
            .dtype = .physical,
            .range = 1050,
            .radius = 60,
            .speed = 1550,
            .explode = 210,
            .cc = .blind,
            .cc_amt = 1.0,
            .cc_dur = 1.75,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "Heightened Senses",
            .desc = "Passive: Attacking a Vulnerable target grants bonus attack speed and move speed for 2s. Active: Valor reveals a wide 2100-unit area for 2s.",
            .kind = .special,
            .style = .buff_haste,
            .cd = 50,
            .cd_per = 5,
            .mana = 0,
            .range = w_reveal_radius,
            .radius = w_reveal_radius,
            .windup = 0,
            .recover = 0,
            .buff_dur = w_buff_dur,
        },
        .{
            .name = "Vault",
            .desc = "Quinn dashes to an enemy, dealing physical damage, knocking them back, slowing by 50%, marking them Vulnerable, and vaulting back to her attack range.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 12,
            .cd_per = 1,
            .mana = 50,
            .dmg = 40,
            .dmg_per = 25,
            .ad = 0.20,
            .dtype = .physical,
            .range = 600,
            .radius = 120,
            .speed = 1800,
            .cc = .slow,
            .cc_amt = 0.50,
            .cc_dur = 1.5,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "Behind Enemy Lines",
            .desc = "Channels for 1.5s to mount Valor, gaining 70/100/130% move speed. Attacking or recasting ends the flight with Skystrike AoE physical damage.",
            .kind = .special,
            .style = .ult_burst,
            .cd = r_recast_cd,
            .mana = 100,
            .dmg = 60,
            .dmg_per = 30,
            .ad = 0.40,
            .dtype = .physical,
            .range = r_skystrike_radius,
            .radius = r_skystrike_radius,
            .windup = 0,
            .recover = 0,
        },
    },
};

fn harrierCd(crit: f32) f32 {
    return @max(2.5, 8.0 * (1.0 - 0.5 * std.math.clamp(crit, 0.0, 1.0)));
}

fn markTarget(h: *comp.Hero, target: Entity, crit: f32) void {
    const d = c.dyn(h);
    d.ent[ent_mark] = target;
    d.f[f_mark_t] = harrier_dur;
    d.f[f_harrier_cd] = harrierCd(crit);
}

fn findHarrierTarget(g: *Game, src: Entity, team: u8, center: Vec2) Entity {
    const hero = effect.nearestTarget(g, src, team, center, harrier_acquire_range, .{ .heroes_only = true });
    if (!hero.isNone() and g.aimable(hero, team)) return hero;
    const any = effect.nearestTarget(g, src, team, center, harrier_acquire_range, .{});
    if (!any.isNone() and g.aimable(any, team)) return any;
    return .none;
}

fn findVaultTarget(g: *Game, src: Entity, team: u8, origin: Vec2, cursor: ?Vec2, max_range: f32) Entity {
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(origin) > max_range + u.radius) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(origin);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn injectRevealEye(g: *Game, team: u8, center: Vec2) void {
    if (team >= 2) return;
    const eyes = &g.eyes[team];
    if (eyes.n + 9 >= eyes.x.len) return;
    const i = eyes.n;
    eyes.x[i] = center.x;
    eyes.y[i] = center.y;
    eyes.range[i] = w_reveal_radius;
    eyes.lim[i] = w_reveal_radius * w_reveal_radius - 1.0;
    eyes.n += 1;
    for (eyes.n..eyes.n + 8) |j| {
        eyes.x[j] = std.math.inf(f32);
        eyes.y[j] = 0;
        eyes.lim[j] = 0;
    }
    g.sight_painted = false;
}

fn pulseRevealUnits(g: *Game, team: u8, center: Vec2) void {
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team == team) continue;
        if (r.get(.pos).p.dist(center) <= w_reveal_radius) {
            u.reveal = @max(u.reveal, 0.25);
        }
    }
}

fn fireSkystrike(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.u[u_r_state] = 0;
    const pos = c.posOf(g, e);
    const st = g.w.get(e, .stats) orelse return;
    const r_def = &data.hero(h.kind).abilities[3];
    const rank = @max(1, h.rank[3]);
    const dmg = r_def.damage(rank, st.*);
    const targets = effect.queryCircle(g, e, c.teamOf(g, e), pos, r_skystrike_radius, .{});
    var best_hero: Entity = .none;
    var best_any: Entity = .none;
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = .physical,
            .flags = .{ .ability = true, .proc = true },
            .style = .ult_burst,
        });
        if (g.w.get(dst, .unit)) |tu| {
            if (tu.kind == .hero and best_hero.isNone()) best_hero = dst;
            if (best_any.isNone()) best_any = dst;
        }
    }
    const mark_pick = if (!best_hero.isNone()) best_hero else best_any;
    if (!mark_pick.isNone()) markTarget(h, mark_pick, st.crit);
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_skystrike_radius, .a = r_def, .src = e } });
}

/// R Behind Enemy Lines costs 100/50/0 mana to mount and 0 mana to recast Skystrike.
pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (slot == 3) {
        if (h.kit.dyn.u[u_r_state] == 2) return 0;
        const cost: f32 = switch (h.rank[3]) {
            1 => 100,
            2 => 50,
            else => 0,
        };
        return cost;
    }
    return data.hero(h.kind).abilities[slot].mana;
}

/// Applies W passive Heightened Senses AS/MS and R Behind Enemy Lines 70/100/130% MS.
pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[f_w_buff] > 0 and h.rank[1] > 0) {
        const wr: f32 = @floatFromInt(h.rank[1] - 1);
        s.as_pct += 0.28 + 0.13 * wr;
        s.ms *= (1.0 + 0.20 + 0.05 * wr);
    }
    if (d.u[u_r_state] == 2) {
        const r_rank = @max(1, h.rank[3]);
        const ms_bonus: f32 = switch (r_rank) {
            1 => 0.70,
            2 => 1.00,
            else => 1.30,
        };
        s.ms *= (1.0 + ms_bonus);
    }
}

/// Keeps basic attack windup un-cancellable when firing at a Harrier-marked target.
pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    const d = c.dynConst(h);
    if (d.f[f_mark_t] <= 0 or d.ent[ent_mark].isNone()) return false;
    if (!g.w.get(e, .unit).?.alive) return false;
    const at = g.w.get(e, .attack) orelse return false;
    return at.target.eql(d.ent[ent_mark]);
}

/// Consumes Harrier marks on basic attacks for bonus % AD damage + Heightened Senses, and triggers Skystrike if mounted.
pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[u_r_state] == 2) {
        fireSkystrike(g, e, h);
        h.cd[3] = r_recast_cd;
        h.cd_max[3] = r_recast_cd;
    }

    if (d.f[f_mark_t] > 0 and !d.ent[ent_mark].isNone() and d.ent[ent_mark].eql(target)) {
        const st = g.w.get(e, .stats) orelse return .{};
        const bonus = effect.levelLerp(h.level, 15.0, 132.0) + st.ad * 0.25;
        d.ent[ent_mark] = .none;
        d.f[f_mark_t] = 0;
        if (h.rank[1] > 0) d.f[f_w_buff] = w_buff_dur;
        return .{ .bonus = bonus, .hit_style = .bolt_phys };
    }
    return .{};
}

/// Marks the primary target hit by Q Blinding Assault as Vulnerable.
pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability or flags.proc) return;
    const d = c.dyn(h);
    const crit = if (g.w.get(src, .stats)) |st| st.crit else 0;
    // Upgrade mark to an enemy hero if Q's explosion hits multiple units.
    if (tu.kind == .hero or d.ent[ent_mark].isNone() or d.f[f_mark_t] < harrier_dur - c.dt) {
        markTarget(h, dst, crit);
    }
}

/// Requires a valid enemy in range to cast E Vault.
pub fn canCast(g: *Game, e: Entity, _: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot != 2) return true;
    const pos = c.posOf(g, e);
    return !findVaultTarget(g, e, c.teamOf(g, e), pos, cursor, 600.0).isNone();
}

/// Recasts R while mounted to exit flight with Skystrike AoE damage.
pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, _: Vec2) bool {
    if (slot != 3) return false;
    const d = c.dyn(h);
    if (d.u[u_r_state] == 1) return true;
    if (d.u[u_r_state] == 2) {
        if (h.cd[3] <= 0) {
            fireSkystrike(g, e, h);
            h.cd[3] = r_recast_cd;
            h.cd_max[3] = r_recast_cd;
        }
        return true;
    }
    return false;
}

/// Finishes Behind Enemy Lines 1.5s channel to mount Valor.
pub fn onChannelEnd(_: *Game, _: Entity, h: *comp.Hero, slot: u8, _: Vec2, _: Entity) void {
    if (slot != 3) return;
    const d = c.dyn(h);
    d.u[u_r_state] = 2;
    h.cd[3] = r_recast_cd;
    h.cd_max[3] = r_recast_cd;
}

/// Updates Harrier timers, W buffs/sight pulse, and E Vault impact + vault-back.
pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    const pos = c.posOf(g, e);
    const st = g.w.get(e, .stats) orelse return;

    if (d.u[u_r_state] == 1 and !d.channel.active) {
        d.u[u_r_state] = 0;
    }

    if (d.f[f_w_buff] > 0) d.f[f_w_buff] = @max(0.0, d.f[f_w_buff] - c.dt);

    if (d.f[f_w_reveal] > 0) {
        d.f[f_w_reveal] = @max(0.0, d.f[f_w_reveal] - c.dt);
        injectRevealEye(g, team, d.pt[pt_w_center]);
        pulseRevealUnits(g, team, d.pt[pt_w_center]);
    }

    if (d.u[u_e_phase] == 1) {
        stepVault(g, e, h);
    }

    if (!d.ent[ent_mark].isNone()) {
        d.f[f_mark_t] -= c.dt;
        if (d.f[f_mark_t] <= 0 or !g.targetable(d.ent[ent_mark], team)) {
            d.ent[ent_mark] = .none;
            d.f[f_mark_t] = 0;
        }
    }

    if (d.f[f_harrier_cd] > 0) d.f[f_harrier_cd] = @max(0.0, d.f[f_harrier_cd] - c.dt);
    if (d.f[f_harrier_cd] <= 0 and d.ent[ent_mark].isNone() and d.u[u_r_state] == 0) {
        const pick = findHarrierTarget(g, e, team, pos);
        if (!pick.isNone()) markTarget(h, pick, st.crit);
    }
}

fn stepVault(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const m = g.w.get(e, .mover) orelse {
        d.u[u_e_phase] = 0;
        return;
    };
    const u = g.w.get(e, .unit) orelse {
        d.u[u_e_phase] = 0;
        return;
    };
    const target = d.ent[ent_e_target];
    const pos = c.posOf(g, e);
    const tp = c.posOf(g, target);
    const tu = g.w.get(target, .unit);
    const contact = if (tu) |tunit| pos.dist(tp) <= u.radius + tunit.radius + 45.0 else true;
    if (m.dash_t > 0 and !contact) return;

    d.u[u_e_phase] = 0;
    if (tu != null and g.targetable(target, u.team) and !c.kits.realmIsolated(g, e, target)) {
        g.hit(.{
            .src = e,
            .dst = target,
            .amount = d.f[f_e_dmg],
            .dtype = .physical,
            .flags = .{ .ability = true, .proc = true },
            .style = .dash_strike,
        });
        _ = effect.applyCc(g, e, target, .slow, 1.5, 0.50);
        effect.displaceUnit(g, target, pos, 90.0);
        const crit = if (g.w.get(e, .stats)) |st| st.crit else 0;
        markTarget(h, target, crit);
        const back_dir = c.dirTo(tp, d.pt[pt_e_start]);
        const vault_dst = tp.add(back_dir.mul(e_vault_back_range));
        _ = effect.dashUnit(g, e, .{
            .cursor = vault_dst,
            .range = e_vault_back_range + 50.0,
            .speed = 1500.0,
            .wall_mode = .cross_if_landable,
        });
        if (g.w.get(e, .pos)) |ep| ep.face = tp.sub(ep.p).angle();
    }
}

/// Resolves W sight pulse, E Vault dash-in, and R Behind Enemy Lines channel start.
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.spell.origin_slot) {
        1 => {
            d.f[f_w_reveal] = w_buff_dur;
            d.pt[pt_w_center] = pos;
            injectRevealEye(g, team, pos);
            pulseRevealUnits(g, team, pos);
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_reveal_radius, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            const target = findVaultTarget(g, e, team, pos, ctx.cursor, ctx.spell.def.range);
            if (target.isNone()) return;
            d.ent[ent_e_target] = target;
            d.u[u_e_phase] = 1;
            d.f[f_e_dmg] = ctx.dmg;
            d.pt[pt_e_start] = pos;
            _ = effect.dashUnit(g, e, .{
                .cursor = c.posOf(g, target),
                .range = ctx.spell.def.range,
                .speed = ctx.spell.def.speed,
                .wall_mode = .stop_at_wall,
            });
        },
        3 => {
            d.u[u_r_state] = 1;
            c.startChannel(h, 3, r_channel_dur, ctx.cursor, .none, true);
        },
        else => {},
    }
}

test "quinn Harrier mark+burst, Q blind+mark, W reveal, E vault+knockback, and R mount+Skystrike" {
    if (comptime !@hasField(data.HeroKind, "quinn")) return;
    const kind: data.HeroKind = @field(data.HeroKind, "quinn");
    const g = try c.testDuel(kind);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const spot: Vec2 = .{ .x = 6400, .y = 7000 };
    const foe_spot: Vec2 = .{ .x = 6800, .y = 7000 };
    g.teleport(p, spot);
    g.teleport(foe, foe_spot);

    // Harrier auto-marks nearby enemy and basic attack pops it + triggers W buff.
    c.runSim(g, 0.2);
    try std.testing.expect(g.w.get(p, .hero).?.kit.dyn.ent[ent_mark].eql(foe));
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(p, .hero).?.kit.dyn.f[f_w_buff] > 0);
    g.command(p, .stop);

    // Q applies blind and marks Vulnerable.
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_spot } });
    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.blind));
    try std.testing.expect(g.w.get(p, .hero).?.kit.dyn.ent[ent_mark].eql(foe));

    // W reveals a wide area.
    g.command(p, .{ .cast = .{ .slot = 1, .at = spot } });
    c.runSim(g, 0.1);
    try std.testing.expect(g.inSight(0, spot.add(.{ .x = 1800, .y = 0 })));

    // E vaults off enemy, slows, knocks back, and vaults back.
    g.teleport(p, .{ .x = 6500, .y = 7000 });
    g.teleport(foe, foe_spot);
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_spot } });
    c.runSim(g, 0.7);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(c.posOf(g, p).dist(c.posOf(g, foe)) > 350.0);

    // R channels 1.5s to mount Valor (+MS), then recast triggers Skystrike AoE damage.
    const base_ms = g.w.get(p, .stats).?.ms;
    g.command(p, .{ .cast = .{ .slot = 3, .at = spot } });
    c.runSim(g, 1.65);
    try std.testing.expectEqual(@as(u8, 2), g.w.get(p, .hero).?.kit.dyn.u[u_r_state]);
    try std.testing.expect(g.w.get(p, .stats).?.ms > base_ms * 1.5);

    c.runSim(g, 3.1);
    g.teleport(foe, c.posOf(g, p).add(.{ .x = 300, .y = 0 }));
    const foe_hp_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = spot } });
    g.tick();
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_r);
}

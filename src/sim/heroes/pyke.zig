const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const q_tap_range: f32 = 400;
const q_hook_range: f32 = 1100;
const q_tap_windup: f32 = 0.22;
const q_channel_dur: f32 = 1.0;
const w_dur: f32 = 5.0;
const w_aura_radius: f32 = 650;
const e_range: f32 = 550;
const e_delay: f32 = 1.0;
const r_range: f32 = 750;
const r_delay: f32 = 0.40;
const r_recast_win: f32 = 20.0;
const your_cut_gold: f32 = 300;

pub const def: data.HeroDef = .{
    .name = "Pyke",
    .title = "The Bloodharbor Ripper",
    .role = "Assassin",
    .lore = "A drowned harpooner who crosses off names from a shifting ledger beneath the tide.",
    .passive = .{ "Gift of the Drowned Ones", "Converts bonus HP into AD and rapidly heals recent grey health while unseen by enemies." },
    .base = .{ .hp = 670, .mp = 415, .hp_regen = 1.4, .mp_regen = 1.6, .ad = 62, .armor = 47, .mr = 32, .attack_speed = 0.667, .ms = 330, .range = 150 },
    .per = .{ .hp = 110, .mp = 50, .hp_regen = 0.1, .mp_regen = 0.2, .ad = 2.0, .armor = 4.7, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .deaths_dance, .spear_shojin },
    .abilities = .{
        .{
            .name = "Bone Skewer",
            .desc = "Tap for a short thrust slowing 90%, or channel to cast a long harpoon pulling the target toward Pyke.",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 70,
            .dmg = 100,
            .dmg_per = 50,
            .ad = 0.75,
            .dtype = .physical,
            .range = q_hook_range,
            .radius = 55,
            .speed = 1900,
            .windup = 0,
            .recover = 0.1,
        },
        .{
            .name = "Ghostwater Dive",
            .desc = "Enters camouflage for 5s, gaining decaying movement speed that scales with Lethality.",
            .kind = .special,
            .style = .buff_haste,
            .cd = 14,
            .cd_per = 1,
            .mana = 65,
            .windup = 0.05,
            .recover = 0.05,
            .buff_dur = w_dur,
        },
        .{
            .name = "Phantom Undertow",
            .desc = "Dashes forward, leaving a drowned phantom that flies back after 1s to damage and stun enemies.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 15,
            .cd_per = 1,
            .mana = 40,
            .dmg = 100,
            .dmg_per = 50,
            .ad = 1.0,
            .dtype = .physical,
            .range = e_range,
            .radius = 85,
            .speed = 1500,
            .windup = 0.05,
            .recover = 0.1,
        },
        .{
            .name = "Death from Below",
            .desc = "Strikes an X-shaped area, executing heroes below threshold with true damage, blinking to the X, sharing Your Cut gold, and opening a 20s recast on kill.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .cd_per = 15,
            .mana = 100,
            .range = r_range,
            .radius = 240,
            .dtype = .true_damage,
            .windup = 0,
            .recover = 0.1,
        },
    },
};

fn clearWField(g: *Game, e: Entity) void {
    g.fields.clearSlot(g, e, 1);
}

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const d = data.hero(h.kind);
    return @max(0.0, st.ad - (d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}

fn rThreshold(h: *const comp.Hero, st: data.Stats) f32 {
    return c.effect.levelLerp(h.level, 250, 550) + 0.80 * bonusAd(h, st) + 1.5 * st.lethality;
}

fn fireHook(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2, charge_frac: f32) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const rk = @as(f32, @floatFromInt(h.rank[0] -| 1));
    const dmg = 100.0 + 50.0 * rk + 0.75 * bonusAd(h, st);
    const range = q_tap_range + (q_hook_range - q_tap_range) * std.math.clamp(charge_frac, 0.25, 1.0);
    const a = &data.hero(h.kind).abilities[0];
    const pos = g.w.get(e, .pos).?;
    const dir = c.dirTo(pos.p, cursor);
    pos.face = dir.angle();
    d.u[0] = 1;
    d.f[5] = 1.0;
    _ = c.fireBolt(g, e, cursor, a, dmg, 1900, range, 55, false);
}

fn startR(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2, is_recast: bool) void {
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos).?;
    const delta = cursor.sub(pos.p);
    const dist = @min(delta.len(), r_range);
    const center = pos.p.add(c.dirTo(pos.p, cursor).mul(dist));
    const team = c.teamOf(g, e);
    if (dist > 1.0) pos.face = c.dirTo(pos.p, center).angle();
    d.pt[1] = center;
    d.f[6] = r_delay;
    d.u[3] = 1;
    d.u[5] = if (is_recast) 1 else 0;
    h.cast_lock = r_delay + 0.10;
    g.fields.clearSlot(g, e, 3);
    if (g.fields.spawnGroundZone(e, team, center, 270, r_delay, 0, 0, .true_damage)) |fidx| {
        g.fields.list[fidx].slot = 3;
    }
}

fn grantYourCut(g: *Game, killer: Entity, victim: Entity, at: Vec2) void {
    g.giveGold(killer, your_cut_gold, at);
    const u = g.w.get(killer, .unit) orelse return;
    var best_ally: Entity = .none;
    if (g.w.get(victim, .health)) |vhp| {
        var best_t: f32 = g.time - 10.0;
        for (vhp.credits) |cr| {
            if (cr.hero.isNone() or cr.hero.eql(killer) or cr.time <= best_t) continue;
            if (c.teamOf(g, cr.hero) == u.team) {
                best_t = cr.time;
                best_ally = cr.hero;
            }
        }
    }
    if (best_ally.isNone()) best_ally = c.nearestAlly(g, killer, u.team, at, 1400, false);
    if (!best_ally.isNone()) g.giveGold(best_ally, your_cut_gold, at);
}

fn executeR(g: *Game, e: Entity, h: *comp.Hero, center: Vec2, st: data.Stats, is_recast: bool) void {
    g.fields.clearSlot(g, e, 3);
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?;
    const a = &data.hero(h.kind).abilities[3];
    const thresh = rThreshold(h, st);

    const angles = [2]f32{ std.math.pi * 0.25, -std.math.pi * 0.25 };
    var hit_list: [32]Entity = @splat(.none);
    var hit_n: usize = 0;
    for (angles) |ang| {
        const dir = Vec2.fromAngle(ang);
        const start = center.sub(dir.mul(220));
        const list = c.effect.queryRect(g, e, u.team, start, ang, 440, 68, .{});
        for (list.slice()) |tgt| {
            const seen = for (hit_list[0..hit_n]) |prev| {
                if (prev.eql(tgt)) break true;
            } else false;
            if (!seen and hit_n < hit_list.len) {
                hit_list[hit_n] = tgt;
                hit_n += 1;
            }
        }
    }

    var hit_hero = false;
    var killed_hero = false;
    for (hit_list[0..hit_n]) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt)) continue;
        const tu = g.w.get(tgt, .unit) orelse continue;
        const thp = g.w.get(tgt, .health) orelse continue;
        if (tu.kind == .hero) {
            hit_hero = true;
            if (thp.hp <= thresh and !c.kits.untargetable(g, tgt) and !c.kits.blocksDamage(g, tgt, e)) {
                const exec_dmg = thp.hp + thp.shield + 9999.0;
                g.hit(.{ .src = e, .dst = tgt, .amount = exec_dmg, .dtype = .true_damage, .flags = .{ .ability = true }, .style = a.style });
                killed_hero = true;
                grantYourCut(g, e, tgt, c.posOf(g, tgt));
            } else {
                g.hit(.{ .src = e, .dst = tgt, .amount = thresh * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
            }
        } else {
            g.hit(.{ .src = e, .dst = tgt, .amount = thresh * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
        }
    }

    if (hit_hero) {
        const blink_p = c.kits.clampPos(g, e, g.nav.snap(center));
        pos.p = blink_p;
        pos.prev = blink_p;
        c.movement.stop(g.w.get(e, .mover).?);
        g.flash(blink_p, e, .blink);
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = 240, .a = a, .src = e, .variant = if (killed_hero) 1 else 0 } });

    const full_cd = a.cooldown(@max(1, h.rank[3]), st);
    if (killed_hero) {
        d.recast.arm(full_cd, r_recast_win, 2);
        d.u[2] = 1;
        d.stacks.count = 1;
        h.cd[3] = 0.35;
        h.cd_max[3] = @max(1.0, full_cd);
    } else {
        d.f[4] = if (hit_hero) 0.35 else 0.0;
        if (is_recast) {
            d.recast.reset();
            d.u[2] = 0;
            d.stacks.count = 0;
            h.cd[3] = full_cd;
            h.cd_max[3] = @max(1.0, full_cd);
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const hd = data.hero(h.kind);
    const natural_hp = hd.base.hp + hd.per.hp * @as(f32, @floatFromInt(h.level - 1));
    const bonus_hp = @max(0.0, s.hp - natural_hp);
    if (bonus_hp > 0) {
        s.hp = natural_hp;
        s.ad += bonus_hp / 14.0;
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 3 and c.dynConst(h).u[2] == 1) return 0;
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (slot != 1 and d.f[2] > 0) {
        d.f[2] = 0;
        if (g.w.get(e, .unit)) |u| u.stealth = .none;
        if (g.w.get(e, .buffs)) |b| b.remove(.ms);
        clearWField(g, e);
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (slot == 0 and d.channel.active and d.channel.slot == 0) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
        const frac = (d.channel.dur - d.channel.t) / @max(0.1, d.channel.dur);
        d.channel = .{};
        fireHook(g, e, h, cursor, frac);
        return true;
    }
    if (slot == 3 and d.u[2] == 1 and d.recast.active() and h.cd[3] <= 0 and h.cast_lock <= 0 and h.rank[3] > 0) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
        const pos = g.w.get(e, .pos).?;
        const a = &data.hero(h.kind).abilities[3];
        pos.face = c.dirTo(pos.p, cursor).angle();
        g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = pos.p, .dir = pos.face, .a = a } });
        startR(g, e, h, cursor, true);
        return true;
    }
    return false;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.channel.active and d.channel.slot == 0) {
        d.channel.cursor = p;
        if (g.w.get(e, .pos)) |pos| pos.face = c.dirTo(pos.p, p).angle();
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot == 0) fireHook(g, e, h, cursor, 1.0);
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = dtype;
    if (dealt <= 0) return;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);
    var visible_foes: u8 = 0;
    for (g.heroes[1 - u.team]) |fe| {
        if (g.aliveUnit(fe) != null and g.seen(fe, u.team) and c.posOf(g, fe).dist(pos) <= 1400) {
            visible_foes += 1;
        }
    }
    const share: f32 = if (visible_foes >= 2) 0.40 else 0.09;
    const cap = max_hp * 0.60;
    d.f[0] = @min(cap, d.f[0] + dealt * share);
    d.f[1] = 1.0;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;

    if (d.f[1] > 0) d.f[1] = @max(0.0, d.f[1] - c.dt);
    if (d.f[0] > 0 and d.f[1] <= 0 and !g.seen(e, 1 - u.team)) {
        const hp = g.w.get(e, .health).?;
        const rate = @max(35.0, hp.max * 0.25);
        const amt = @min(d.f[0], rate * c.dt);
        _ = c.effect.healUnit(g, e, e, amt);
        d.f[0] -= amt;
    }

    if (d.f[2] > 0) {
        d.f[2] = @max(0.0, d.f[2] - c.dt);
        if (d.f[2] <= 0 or u.stealth != .camouflage) {
            d.f[2] = 0;
            if (u.stealth == .camouflage) u.stealth = .none;
            if (g.w.get(e, .buffs)) |b| b.remove(.ms);
            clearWField(g, e);
        }
    }

    if (d.f[5] > 0) {
        d.f[5] = @max(0.0, d.f[5] - c.dt);
        if (d.f[5] <= 0) d.u[0] = 0;
    }

    if (d.f[4] > 0) d.f[4] = @max(0.0, d.f[4] - c.dt);

    if (d.u[4] == 1) {
        d.f[7] -= c.dt;
        if (d.f[7] <= 0) {
            d.u[4] = 0;
            d.u[0] = 0;
            const pos = g.w.get(e, .pos).?;
            const a = &data.hero(h.kind).abilities[0];
            const rk = @as(f32, @floatFromInt(h.rank[0] -| 1));
            const dmg = 100.0 + 50.0 * rk + 0.75 * bonusAd(h, st);
            const dir = c.dirTo(pos.p, d.pt[2]);
            pos.face = dir.angle();
            _ = c.rectHit(g, e, pos.p, dir.angle(), q_tap_range, 70, a, dmg, .{ .kind = .slow, .dur = 1.0, .amt = 0.90 });
            g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = q_tap_range, .a = a, .src = e } });
        }
    }

    if (d.u[1] == 1) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.u[1] = 0;
            const from = d.pt[0];
            const to = c.posOf(g, e);
            const delta = to.sub(from);
            const len = @max(60.0, delta.len());
            const a = &data.hero(h.kind).abilities[2];
            const rk = @as(f32, @floatFromInt(h.rank[2] -| 1));
            const dmg = 100.0 + 50.0 * rk + 1.0 * bonusAd(h, st);
            const stun_dur = 1.25 + 0.01 * st.lethality;
            _ = c.rectHit(g, e, from, delta.angle(), len, 85, a, dmg, .{ .kind = .stun, .dur = stun_dur, .amt = 1 });
            g.emit(.{ .area = .{ .p = from, .dir = delta.angle(), .radius = len, .a = a, .src = e } });
        }
    }

    if (d.u[3] == 1) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0) {
            d.u[3] = 0;
            executeR(g, e, h, d.pt[1], st, d.u[5] == 1);
        }
    }

    if (d.recast.tick(c.dt)) |cd| {
        d.u[2] = 0;
        d.stacks.count = 0;
        h.cd[3] = cd;
        h.cd_max[3] = @max(1.0, cd);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos).?;
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            if (ctx.cursor.dist(pos.p) <= 380) {
                const dir = c.dirTo(pos.p, ctx.cursor);
                pos.face = dir.angle();
                d.u[4] = 1;
                d.f[7] = q_tap_windup;
                d.pt[2] = ctx.cursor;
                h.cast_lock = q_tap_windup + 0.10;
                g.fx(pos.p, .{
                    .kind = .telegraph_rect,
                    .dur = q_tap_windup,
                    .radius = q_tap_range,
                    .width = 70,
                    .dir = dir.angle(),
                    .to = pos.p.add(dir.mul(q_tap_range)),
                    .team = c.teamOf(g, e),
                    .color = a.color,
                });
            } else {
                c.startChannel(h, 0, q_channel_dur, ctx.cursor, .none, true);
            }
        },
        1 => {
            if (g.w.get(e, .unit)) |u| {
                u.stealth = .camouflage;
                u.reveal = 0;
            }
            d.f[2] = w_dur;
            const ms_val = 0.45 + 0.02 * ctx.stats.lethality;
            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .ms, .value = ms_val, .time = w_dur, .dur = w_dur });
            clearWField(g, e);
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), pos.p, w_aura_radius, w_dur, 0, 0, .magic)) |fidx| {
                g.fields.list[fidx].follow_owner = true;
                g.fields.list[fidx].slot = 1;
            }
        },
        2 => {
            d.pt[0] = pos.p;
            d.f[3] = e_delay;
            d.u[1] = 1;
            _ = c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = e_range, .speed = 1500, .wall_mode = .cross_if_landable });
        },
        3 => startR(g, e, h, ctx.cursor, false),
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    const d = c.dyn(h);
    if (d.u[0] == 1) {
        d.u[0] = 0;
        d.f[5] = 0;
        const pull = @min(550.0, c.posOf(g, dst).dist(c.posOf(g, src)) * 0.85);
        c.effect.displaceUnit(g, dst, c.posOf(g, src), -pull);
        _ = c.effect.applyCc(g, src, dst, .slow, 1.0, 0.90);
        g.fields.clearSlot(g, src, 0);
        const tether_dur = @max(0.35, pull / 1500.0 + 0.06);
        if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), 1200, tether_dur, 0, .physical)) |fidx| {
            g.fields.list[fidx].slot = 0;
            g.fields.list[fidx].resolve_pull = false;
            g.fields.list[fidx].follow_owner = true;
        }
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[4] > 0) {
        d.f[4] = 0;
        const st = g.w.get(killer, .stats).?.*;
        const a = &data.hero(h.kind).abilities[3];
        const full_cd = a.cooldown(@max(1, h.rank[3]), st);
        d.recast.arm(full_cd, r_recast_win, 2);
        d.u[2] = 1;
        d.stacks.count = 1;
        h.cd[3] = 0.35;
        h.cd_max[3] = @max(1.0, full_cd);
        grantYourCut(g, killer, victim, c.posOf(g, victim));
    }
}

test "pyke converts bonus HP to AD, heals grey HP in W, E stuns, R executes" {
    const g = try c.testDuel(.pyke);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const base_ad = g.w.get(p, .stats).?.ad;
    const base_hp = g.w.get(p, .health).?.max;
    g.giveGold(p, 5000, null);
    g.command(p, .{ .buy = .black_cleaver });
    g.tick();
    try std.testing.expectEqual(base_hp, g.w.get(p, .health).?.max);
    try std.testing.expect(g.w.get(p, .stats).?.ad > base_ad + 35);

    g.hit(.{ .src = foe, .dst = p, .amount = 400, .dtype = .physical });
    g.tick();
    try std.testing.expect(c.dyn(g.w.get(p, .hero).?).f[0] > 0);
    g.teleport(foe, .{ .x = 8000, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    const hurt_hp = g.w.get(p, .health).?.hp;
    c.runSim(g, 2.2);
    try std.testing.expect(g.w.get(p, .health).?.hp > hurt_hp);

    // R executes low-HP foe, spawns slot-3 telegraph field during 0.40s windup & cleans it up on hit.
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.w.get(foe, .health).?.hp = 200;
    const gold0 = g.w.get(p, .hero).?.gold;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.15);
    var r_fields: usize = 0;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 3) {
        r_fields += 1;
    };
    try std.testing.expectEqual(@as(usize, 1), r_fields);
    try std.testing.expect(g.w.get(foe, .unit).?.alive);
    c.runSim(g, 0.35);
    r_fields = 0;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 3) {
        r_fields += 1;
    };
    try std.testing.expectEqual(@as(usize, 0), r_fields);
    try std.testing.expect(!g.w.get(foe, .unit).?.alive);
    try std.testing.expect(g.w.get(p, .hero).?.gold > gold0 + 250);
    try std.testing.expect(c.dyn(g.w.get(p, .hero).?).recast.active());
    try std.testing.expectEqual(@as(u16, 1), c.dyn(g.w.get(p, .hero).?).stacks.count);
}

test "pyke Q tap delays thrust, Q hold channels & pulls, W spawns field, E stuns after delay" {
    const g = try c.testDuel(.pyke);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(p, .hero).?.level < 6) g.giveXp(p, 1000);
    for (0..3) |s| g.command(p, .{ .level = @intCast(s) });
    g.teleport(p, .{ .x = 6000, .y = 7000 });
    g.teleport(foe, .{ .x = 6300, .y = 7000 });
    g.tick();

    // Tap Q (cursor <= 380) delays hit by q_tap_windup (0.22s) and slows 90%.
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.10);
    try std.testing.expectEqual(foe_hp0, g.w.get(foe, .health).?.hp);
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // W spawns slot-1 field and cleans it up when broken by ability cast.
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.12);
    var w_fields: usize = 0;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 1) {
        w_fields += 1;
    };
    try std.testing.expectEqual(@as(usize, 1), w_fields);

    // E breaks W field, dashes, and stuns enemy along return path after 1.0s.
    g.teleport(foe, .{ .x = 6250, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.50);
    w_fields = 0;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 1) {
        w_fields += 1;
    };
    try std.testing.expectEqual(@as(usize, 0), w_fields);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.stun));
    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Hold Q (cursor > 380) channels, fires hook on intercept, spawns non-pull slot-0 tether, and pulls enemy toward Pyke.
    g.w.get(p, .hero).?.cd[0] = 0;
    g.w.get(p, .hero).?.mp = 400;
    g.teleport(p, .{ .x = 6000, .y = 7000 });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.50);
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.32);
    var q_tethers: usize = 0;
    for (g.fields.list) |f| if (f.kind == .tether and f.owner.eql(p) and f.slot == 0 and !f.resolve_pull) {
        q_tethers += 1;
    };
    try std.testing.expectEqual(@as(usize, 1), q_tethers);
    c.runSim(g, 0.35);
    try std.testing.expect(c.posOf(g, foe).x < 6600);
}

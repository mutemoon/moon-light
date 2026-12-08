//! 内瑟斯 (Nasus) — 沙漠死神，被动吸血、无限叠加汲魂、渐强枯萎、灵魂烈火削甲与死神降临。
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const data = c.data;
const comp = c.comp;
const style = @import("../../style.zig");

const q_buff_dur: f32 = 10.0;
const q_bonus_range: f32 = 25.0;

const w_range: f32 = 700.0;
const w_dur: f32 = 5.0;
const w_start_slow: f32 = 0.35;
const w_cripple_ratio: f32 = 0.75;

const e_range: f32 = 650.0;
const e_radius: f32 = 400.0;
const e_dur: f32 = 5.0;

const r_dur: f32 = 15.0;
const r_base_radius: f32 = 65.0;
const r_aura_base_radius: f32 = 350.0;
const r_aura_interval: f32 = 0.5;
const r_aura_cap_per_sec: f32 = 240.0;

pub const def: data.HeroDef = .{
    .name = "内瑟斯",
    .title = "沙漠死神",
    .role = "战士",
    .lore = "恕瑞玛的飞升者学者，汲取灵魂之力随时间不断壮大，化作死神终结战局。",
    .passive = .{ "噬魂者", "普攻附带基于等级的12/18/24%生命偷取" },
    .base = .{
        .hp = 630,
        .mp = 326,
        .hp_regen = 1.8,
        .mp_regen = 1.5,
        .ad = 67,
        .armor = 34,
        .mr = 32,
        .attack_speed = 0.638,
        .ms = 350,
        .range = 150,
    },
    .per = .{
        .hp = 104,
        .mp = 62,
        .hp_regen = 0.18,
        .mp_regen = 0.1,
        .ad = 3.5,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.0348,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{
        .dorans_shield,
        .trinity_force,
        .steelcaps,
        .heartsteel,
        .spirit_visage,
        .thornmail,
        .jaksho,
    },
    .abilities = .{
        .{
            .name = "汲魂",
            .desc = "强化下次普攻造成40-120(+Q层数)额外物理伤害，击杀目标永久叠加3层(英雄/大型单位12层)",
            .kind = .special,
            .style = .arc_slash,
            .cd = 7.5,
            .cd_per = 1.0,
            .mana = 20,
            .dmg = 40,
            .dmg_per = 20,
            .dtype = .physical,
            .range = 0,
        },
        .{
            .name = "枯萎",
            .desc = "使目标敌人在5秒内移速衰减35%并渐增至47-95%，同时攻速降低衰减幅度的75%",
            .kind = .special,
            .style = .ult_control,
            .cd = 15,
            .cd_per = 1,
            .mana = 80,
            .dtype = .magic,
            .range = 700,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "灵魂烈火",
            .desc = "在目标区域点燃烈火造成50-170(+0.6AP)初始魔伤及5秒持续伤害，并削减区域内敌人30-50%护甲",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12,
            .mana = 60,
            .dmg = 50,
            .dmg_per = 30,
            .ap = 0.6,
            .dtype = .magic,
            .range = 650,
            .radius = 400,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "死神降临",
            .desc = "化身死神持续15秒，获得300-600生命、40-70双抗、30-40%体型，每秒灼烧周围敌人并使汲魂冷却减半",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dtype = .magic,
            .range = 0,
            .radius = 350,
            .windup = 0.2,
            .recover = 0.1,
        },
    },
};

fn isLargeUnit(k: data.UnitKind) bool {
    return switch (k) {
        .hero,
        .siege,
        .blue_buff,
        .red_buff,
        .wolf_big,
        .turtle,
        .hen_big,
        .bug_big,
        .dragon,
        .baron,
        => true,
        else => false,
    };
}

fn rActive(h: *const comp.Hero) bool {
    return c.dynConst(h).f[4] > 0;
}

fn qCooldown(h: *const comp.Hero, st: data.Stats) f32 {
    const rank = @max(1, h.rank[0]);
    const base = def.abilities[0].cooldown(rank, st);
    return if (rActive(h)) base * 0.5 else base;
}

fn pickWitherTarget(g: *Game, e: Entity, cursor: Vec2) Entity {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    var best_hero: Entity = .none;
    var best_hero_d: f32 = std.math.floatMax(f32);
    var best_unit: Entity = .none;
    var best_unit_d: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > w_range) continue;
        const cd = tp.dist(cursor);
        if (u.kind == .hero) {
            if (cd < best_hero_d) {
                best_hero_d = cd;
                best_hero = r.e;
            }
        } else if (cd < best_unit_d) {
            best_unit_d = cd;
            best_unit = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_unit;
}

fn upsertStatsDebuff(b: *comp.Buffs, src: Entity, tag: f32, st_mod: data.Stats, dur: f32) void {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
            x.stats = st_mod;
            x.time = dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .stats = st_mod, .src = src });
}

fn upsertSlowDebuff(b: *comp.Buffs, src: Entity, slow_val: f32, dur: f32) void {
    for (&b.list) |*x| {
        if (x.kind == .slow and x.src.eql(src)) {
            x.value = slow_val;
            x.time = dur;
            return;
        }
    }
    b.add(.{ .kind = .slow, .value = slow_val, .time = dur, .src = src });
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    // Passive: Soul Eater lifesteal 12% / 18% / 24% by level.
    s.lifesteal += if (h.level >= 13) 0.24 else if (h.level >= 7) 0.18 else 0.12;

    if (rActive(h)) {
        const rank = @max(1, c.dynConst(h).u[5]);
        const r_off = @as(f32, @floatFromInt(rank - 1));
        s.hp += 300.0 + 150.0 * r_off;
        const res = 40.0 + 15.0 * r_off;
        s.armor += res;
        s.mr += res;
    }
}

pub fn extraRange(h: *const comp.Hero) f32 {
    var extra: f32 = 0;
    if (c.dynConst(h).u[0] == 1) extra += q_bonus_range;
    if (rActive(h)) extra += 50.0;
    return extra;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 2) {
        const rank = @max(1, h.rank[2]);
        return 60.0 + 10.0 * @as(f32, @floatFromInt(rank - 1));
    }
    return def.abilities[slot].mana;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    const d = c.dynConst(h);
    if (slot == 0) return d.u[0] == 0;
    if (slot == 1) {
        const at = cursor orelse c.posOf(g, e);
        return !pickWitherTarget(g, e, at).isNone();
    }
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).u[0] == 1;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = g;
    _ = e;
    _ = target;
    const d = c.dynConst(h);
    if (d.u[0] != 1) return .{};
    const rank = @max(1, d.u[1]);
    const base_dmg = 40.0 + 20.0 * @as(f32, @floatFromInt(rank - 1));
    const stacks = @as(f32, @floatFromInt(d.perm_u));
    return .{ .bonus = base_dmg + stacks, .hit_style = .arc_slash, .instant = true, .vfx_slot = 0 };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[0] != 1) return;

    d.u[0] = 0;
    d.f[0] = 0;
    d.ent[0] = target;
    d.f[1] = g.time;
    d.u[2] = 0;

    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const cd = qCooldown(h, st);
    h.cd[0] = cd;
    h.cd_max[0] = cd;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = g;
    _ = src;
    _ = tu;
    _ = dealt;
    const d = c.dyn(h);
    d.u[2] = if (flags.basic and !flags.proc and dst.eql(d.ent[0])) 1 else 0;
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = killer;
    const d = c.dyn(kh);
    if (d.u[2] == 1 and victim.eql(d.ent[0]) and @abs(g.time - d.f[1]) <= c.dt * 0.5) {
        const gain: u16 = if (isLargeUnit(victim_kind)) 12 else 3;
        d.perm_u +|= gain;
        d.ent[0] = .none;
        d.u[2] = 0;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.spell.origin_slot) {
        0 => {
            d.u[0] = 1;
            d.u[1] = ctx.spell.rank;
            d.f[0] = q_buff_dur;
            h.cd[0] = 0;
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        1 => {
            const tgt = pickWitherTarget(g, e, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 85.0, .a = ctx.spell.def, .src = e } });
            if (c.effect.applyCc(g, e, tgt, .slow, w_dur, w_start_slow)) {
                d.ent[1] = tgt;
                d.f[2] = w_dur;
                d.u[3] = ctx.spell.rank;
                if (g.w.get(tgt, .buffs)) |tb| {
                    upsertStatsDebuff(tb, e, 1.0, .{ .as_pct = -(w_start_slow * w_cripple_ratio) }, 0.2);
                }
            }
        },
        2 => {
            const to = ctx.cursor.sub(pos);
            const dist = @min(to.len(), e_range);
            const center = pos.add(to.norm().mul(dist));
            const rank = ctx.spell.rank;
            const r_off = @as(f32, @floatFromInt(rank - 1));
            const init_dmg = 50.0 + 30.0 * r_off + 0.60 * ctx.stats.ap;
            const tick_dmg = 10.0 + 6.0 * r_off + 0.12 * ctx.stats.ap;

            _ = c.circleHit(g, e, center, e_radius, ctx.spell.def, init_dmg, .none, 0, 0, .{});
            g.emit(.{ .area = .{ .p = center, .dir = to.angle(), .radius = e_radius, .a = ctx.spell.def, .src = e } });
            g.fields.clearSlot(g, e, 2);
            if (g.fields.spawnGroundZone(e, team, center, e_radius, e_dur, 0, 0, .magic)) |fidx| {
                g.fields.list[fidx].slot = 2;
            }
            d.pt[0] = center;
            d.f[3] = e_dur;
            d.f[6] = 0;
            d.f[7] = tick_dmg;
            d.u[4] = rank;
        },
        3 => {
            const rank = ctx.spell.rank;
            d.f[4] = r_dur;
            d.f[5] = 0;
            d.u[5] = rank;
            if (h.cd[0] > 0) h.cd[0] *= 0.5;
            const r_scale = 1.30 + 0.05 * @as(f32, @floatFromInt(rank - 1));
            const aura_r = r_aura_base_radius * (1.0 + 0.05 * @as(f32, @floatFromInt(rank - 1)));
            if (g.w.get(e, .unit)) |u| u.radius = r_base_radius * r_scale;

            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, team, pos, aura_r, r_dur, 0, 0, .magic)) |fidx| {
                g.fields.list[fidx].follow_owner = true;
                g.fields.list[fidx].slot = 3;
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = aura_r, .a = ctx.spell.def, .src = e } });

            if (g.w.get(e, .buffs)) |b| {
                const s = c.combat.heroStats(h, b);
                if (g.w.get(e, .stats)) |st| st.* = s;
                if (g.w.get(e, .health)) |hp| {
                    if (s.hp > hp.max) hp.hp += s.hp - hp.max;
                    hp.max = s.hp;
                }
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);

    // E Spirit Fire windup ground telegraph.
    if (h.cast.slot == 2 and h.cast.t > def.abilities[2].windup - 1.5 * c.dt) {
        const pos = c.posOf(g, e);
        const to = h.cast.at.sub(pos);
        const dist = @min(to.len(), e_range);
        const center = pos.add(to.norm().mul(dist));
        g.fx(center, .{
            .kind = .telegraph_ring,
            .dur = def.abilities[2].windup,
            .radius = e_radius,
            .team = c.teamOf(g, e),
            .color = style.vfx_pal.violet,
        });
    }

    // Primed Q expiration.
    if (d.u[0] == 1) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.u[0] = 0;
            d.f[0] = 0;
            const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
            const cd = qCooldown(h, st);
            h.cd[0] = cd;
            h.cd_max[0] = cd;
        }
    }

    // Wither ramping slow & attack speed cripple.
    if (d.f[2] > 0) {
        const tgt = d.ent[1];
        if (g.aliveUnit(tgt) == null) {
            d.f[2] = 0;
            d.ent[1] = .none;
        } else {
            d.f[2] -= c.dt;
            if (d.f[2] <= 0) {
                d.f[2] = 0;
                d.ent[1] = .none;
            } else if (g.w.get(tgt, .buffs)) |tb| {
                const elapsed = w_dur - d.f[2];
                const prog = std.math.clamp(elapsed / w_dur, 0.0, 1.0);
                const rank = @max(1, d.u[3]);
                const max_slow = 0.47 + 0.12 * @as(f32, @floatFromInt(rank - 1));
                const cur_slow = w_start_slow + (max_slow - w_start_slow) * prog;
                const cur_cripple = cur_slow * w_cripple_ratio;
                upsertSlowDebuff(tb, e, cur_slow, @max(0.15, d.f[2]));
                upsertStatsDebuff(tb, e, 1.0, .{ .as_pct = -cur_cripple }, 0.15);
            }
        }
    }

    // E Spirit Fire armor shred and DoT magic damage inside zone.
    if (d.f[3] > 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.f[3] = 0;
            d.f[6] = 0;
            d.f[7] = 0;
        } else {
            d.f[6] += c.dt;
            const do_tick = d.f[6] >= 1.0;
            if (do_tick) d.f[6] -= 1.0;
            const rank = @max(1, d.u[4]);
            const shred_frac = 0.30 + 0.05 * @as(f32, @floatFromInt(rank - 1));
            const team = c.teamOf(g, e);
            const list = c.effect.queryCircle(g, e, team, d.pt[0], e_radius, .{});
            for (list.slice()) |dst| {
                if (do_tick and d.f[7] > 0) {
                    g.hit(.{ .src = e, .dst = dst, .amount = d.f[7], .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                }
                const tb = g.w.get(dst, .buffs) orelse continue;
                const tst = g.w.get(dst, .stats) orelse continue;
                var cur_shred: f32 = 0;
                for (tb.list) |x| {
                    if (x.kind == .stats and x.src.eql(e) and x.value == 2.0) {
                        cur_shred = x.stats.armor;
                        break;
                    }
                }
                const base_armor = @max(0.0, tst.armor - cur_shred);
                upsertStatsDebuff(tb, e, 2.0, .{ .armor = -base_armor * shred_frac }, 0.15);
            }
        }
    }

    // R Fury of the Sands aura and duration.
    if (d.f[4] > 0) {
        d.f[4] -= c.dt;
        d.f[5] += c.dt;
        const rank = @max(1, d.u[5]);
        if (d.f[5] >= r_aura_interval) {
            d.f[5] -= r_aura_interval;
            const pos = c.posOf(g, e);
            const team = c.teamOf(g, e);
            const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
            const r_scale = 1.0 + 0.05 * @as(f32, @floatFromInt(rank - 1));
            const aura_r = r_aura_base_radius * r_scale;
            const pct_per_sec = 0.03 + 0.01 * @as(f32, @floatFromInt(rank - 1)) + st.ap * 0.0001;
            const list = c.effect.queryCircle(g, e, team, pos, aura_r, .{});
            for (list.slice()) |dst| {
                const thp = g.w.get(dst, .health) orelse continue;
                const dps = @min(r_aura_cap_per_sec, thp.max * pct_per_sec);
                g.hit(.{ .src = e, .dst = dst, .amount = dps * r_aura_interval, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
            }
        }
        if (d.f[4] <= 0) {
            d.f[4] = 0;
            d.f[5] = 0;
            g.fields.clearSlot(g, e, 3);
            if (g.w.get(e, .unit)) |u| u.radius = r_base_radius;
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    _ = vel;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist < 420 and (my_hp.hp < my_hp.max * 0.85 or ehp.hp > ehp.max * 0.35)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        1 => if (dist < w_range) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist < e_range + 200) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        0 => if (dist < 320 and c.dynConst(h).u[0] == 0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

// ---------------------------------------------------------------------- tests

fn setupFoe(g: *Game, at: Vec2) Entity {
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, at);
    g.tick();
    return foe;
}

fn refillMana(g: *Game, e: Entity) void {
    g.w.get(e, .hero).?.mp = g.w.get(e, .stats).?.mp;
}

test "nasus P: soul eater grants level-scaling lifesteal on basic attacks" {
    const g = try c.testDuel(.nasus);
    defer g.destroy();

    const p = g.player;
    const foe = setupFoe(g, .{ .x = 6550, .y = 7000 });
    const st = g.w.get(p, .stats).?;
    try std.testing.expect(st.lifesteal >= 0.239);

    const hp = g.w.get(p, .health).?;
    hp.hp = hp.max * 0.5;
    const hp_before = hp.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.2);
    g.command(p, .stop);
    try std.testing.expect(hp.hp > hp_before);
}

test "nasus Q: siphoning strike empowers attack and stacks +3 on minion, +12 on hero" {
    const g = try c.testDuel(.nasus);
    defer g.destroy();

    const p = g.player;
    refillMana(g, p);
    const h = g.w.get(p, .hero).?;

    // Low-HP lane minion killed by Q grants +3 stacks.
    const minion = g.spawnMinion(.melee, 1, 1, .{ .x = 6550, .y = 7000 }, false);
    g.w.get(minion, .health).?.hp = 40;
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, p) } });
    g.command(p, .{ .attack = minion });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    try std.testing.expectEqual(@as(u16, 3), c.dynConst(h).perm_u);

    // Low-HP enemy hero killed by Q grants +12 stacks.
    const foe = setupFoe(g, .{ .x = 6550, .y = 7000 });
    g.w.get(foe, .health).?.hp = 60;
    h.cd[0] = 0;
    refillMana(g, p);
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, p) } });
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    try std.testing.expectEqual(@as(u16, 15), c.dynConst(h).perm_u);
}

test "nasus W: wither slows MS and cripples attack speed ramping over time" {
    const g = try c.testDuel(.nasus);
    defer g.destroy();

    const p = g.player;
    refillMana(g, p);
    const foe = setupFoe(g, .{ .x = 6800, .y = 7000 });
    const foe_ms0 = g.w.get(foe, .stats).?.ms;
    const foe_as0 = g.w.get(foe, .stats).?.as_pct;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.35);
    const ms_early = g.w.get(foe, .stats).?.ms;
    const as_early = g.w.get(foe, .stats).?.as_pct;
    try std.testing.expect(ms_early < foe_ms0 * 0.70);
    try std.testing.expect(as_early < foe_as0 - 0.20);

    c.runSim(g, 3.5);
    try std.testing.expect(g.w.get(foe, .stats).?.ms < ms_early);
    try std.testing.expect(g.w.get(foe, .stats).?.as_pct < as_early);
}

test "nasus E: spirit fire deals initial + DoT magic damage and shreds armor" {
    const g = try c.testDuel(.nasus);
    defer g.destroy();

    const p = g.player;
    refillMana(g, p);
    const foe = setupFoe(g, .{ .x = 6750, .y = 7000 });
    const foe_hp = g.w.get(foe, .health).?;
    const armor0 = g.w.get(foe, .stats).?.armor;
    const hp0 = foe_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_e_telegraph = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_ring and fx.radius == e_radius) saw_e_telegraph = true;
    }
    try std.testing.expect(saw_e_telegraph);

    c.runSim(g, 0.40);
    const hp1 = foe_hp.hp;
    try std.testing.expect(hp1 < hp0);
    try std.testing.expect(g.w.get(foe, .stats).?.armor < armor0 * 0.60);

    var saw_e_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 2 and f.left > 0) saw_e_field = true;
    }
    try std.testing.expect(saw_e_field);

    c.runSim(g, 2.2);
    try std.testing.expect(foe_hp.hp < hp1);
}

test "nasus R: fury grants HP, resistances, size, aura damage, and halves Q CD" {
    const g = try c.testDuel(.nasus);
    defer g.destroy();

    const p = g.player;
    refillMana(g, p);
    const foe = setupFoe(g, .{ .x = 6650, .y = 7000 });
    const hp = g.w.get(p, .health).?;
    const st = g.w.get(p, .stats).?;
    const hp_max0 = hp.max;
    const armor0 = st.armor;
    const mr0 = st.mr;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 1.0);

    try std.testing.expect(hp.max > hp_max0 + 500);
    try std.testing.expect(st.armor > armor0 + 60);
    try std.testing.expect(st.mr > mr0 + 60);
    try std.testing.expect(g.w.get(p, .unit).?.radius > r_base_radius * 1.25);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);

    var saw_r_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 3 and f.follow_owner and f.left > 0) saw_r_field = true;
    }
    try std.testing.expect(saw_r_field);

    // Q cooldown is halved during R.
    refillMana(g, p);
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, p) } });
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    const h = g.w.get(p, .hero).?;
    try std.testing.expect(h.cd[0] > 0 and h.cd[0] <= 2.0);
}

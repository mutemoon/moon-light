const c = @import("common.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const effect = c.effect;

const DYN_W_T: usize = 0;
const DYN_W_ACC: usize = 1;
const DYN_E_T: usize = 2;
const DYN_E_DIST: usize = 3;
const DYN_EXT_MS: usize = 4;

const U_W_RANK: usize = 0;
const U_E_RANK: usize = 1;
const U_R_DASH: usize = 2;
const U_R_RANK: usize = 3;
const U_E_INIT: usize = 4;

pub const def: data.HeroDef = .{
    .name = "赫卡里姆",
    .title = "战争影子",
    .role = "近战 · 战士刺杀",
    .lore = "铁蹄踏碎夜雾，幽冥骑阵随风而至，速度即是他最锋利的战戟。",
    .passive = .{ "暗影冲击", "获得相当于额外移动速度 15% 的额外攻击力" },
    .base = .{ .hp = 625, .mp = 280, .hp_regen = 2.0, .mp_regen = 1.6, .ad = 66, .armor = 32, .mr = 32, .attack_speed = 0.67, .ms = 345, .range = 175 },
    .per = .{ .hp = 106, .mp = 45, .hp_regen = 0.16, .mp_regen = 0.14, .ad = 3.7, .armor = 4.6, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .volibear,
    .abilities = .{
        .{ .style = .arc_slash, .windup = 0, .recover = 0, .name = "暴走", .desc = "挥戟横扫附近敌人造成物理伤害；命中敌方单位可叠加至多 4 层，每层增伤 15% 并缩减 0.5 秒冷却", .kind = .special, .cd = 4, .cd_per = 0, .mana = 28, .dmg = 60, .dmg_per = 25, .ad = 0.60, .radius = 350 },
        .{ .style = .zone_magic, .windup = 0, .recover = 0, .name = "恐惧之灵", .desc = "5 秒内提升双抗并持续对周围敌人造成魔法伤害，将范围内敌人所受伤害的 10–18% 转化为自身生命", .kind = .special, .cd = 16, .cd_per = 0.5, .mana = 50, .dmg = 20, .dmg_per = 10, .ad = 0.20, .dtype = .magic, .radius = 525 },
        .{ .style = .buff_haste, .windup = 0, .recover = 0, .name = "毁灭冲锋", .desc = "获得幽灵状态与 25–65% 移速加成持续 4 秒，下次普攻获得额外距离、按冲锋路程增伤并击退目标 100 单位", .kind = .special, .cd = 18, .cd_per = 0, .mana = 60, .dmg = 30, .dmg_per = 30, .ad = 0.50, .range = 300, .push = 100 },
        .{ .style = .ult_control, .windup = 0.05, .recover = 0.10, .name = "暗影冲击", .desc = "率幽灵骑士直线冲锋造成魔法伤害，抵达终点爆发恐惧附近敌人 0.75–1.25 秒", .kind = .special, .cd = 140, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 100, .ad = 0.80, .dtype = .magic, .range = 1000, .radius = 300, .cc = .fear, .cc_dur = 0.75 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .ionian_boots, .spear_shojin, .black_cleaver, .deaths_dance, .steraks_gage },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    return switch (sp.origin_slot) {
        0 => 28.0 - 2.0 * @as(f32, @floatFromInt(sp.rank -| 1)),
        1 => 50.0 + 5.0 * @as(f32, @floatFromInt(sp.rank -| 1)),
        else => sp.def.mana,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[DYN_W_T] > 0) {
        const wr = @max(@as(u8, 1), d.u[U_W_RANK]);
        const res = 20.0 + 15.0 * @as(f32, @floatFromInt(wr - 1));
        s.armor += res;
        s.mr += res;
    }
    if (d.f[DYN_E_T] > 0) {
        const er = @max(@as(u8, 1), d.u[U_E_RANK]);
        const e_ms = 0.25 + 0.10 * @as(f32, @floatFromInt(er - 1));
        s.ms *= (1.0 + e_ms);
    }
    const base_ms = data.hero(h.kind).base.ms;
    const eff_ms = s.ms * (1.0 + d.f[DYN_EXT_MS]);
    const bonus_ms = @max(0.0, eff_ms - base_ms);
    s.ad += bonus_ms * 0.15;
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[DYN_E_T] > 0;
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (c.dynConst(h).f[DYN_E_T] > 0) 125.0 else 0.0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).f[DYN_E_T] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *const comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dynConst(h);
    if (d.f[DYN_E_T] <= 0) return .{};
    const st = (g.w.get(e, .stats) orelse return .{}).*;
    const er = @max(@as(u8, 1), d.u[U_E_RANK]);
    const charge = std.math.clamp(d.f[DYN_E_DIST] / 600.0, 0.25, 1.0);
    const bonus = 30.0 + 30.0 * @as(f32, @floatFromInt(er - 1)) + 0.50 * st.ad;
    return .{ .extra_phys = bonus * charge, .hit_style = .buff_haste, .vfx_slot = 2 };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[DYN_E_T] <= 0) return;
    const ep = c.posOf(g, e);
    const tp = c.posOf(g, target);
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(ep, tp).angle(), .radius = 180.0, .a = &def.abilities[2], .src = e } });
    effect.displaceUnit(g, target, ep, 100.0);
    d.f[DYN_E_T] = 0;
    d.f[DYN_E_DIST] = 0;
    d.u[U_E_INIT] = 0;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return c.dynConst(h).u[U_R_DASH] != 0 and (slot == 0 or slot == 2);
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    _ = cursor;
    if (slot == 3) {
        if (g.w.get(e, .buffs)) |b| if (effect.blocksDash(b)) return false;
    }
    return true;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = flags;
    const d = c.dynConst(h);
    if (d.f[DYN_W_T] <= 0 or dealt <= 0 or tu.kind.structure()) return;
    if (c.posOf(g, src).dist(c.posOf(g, dst)) > 525.0 + tu.radius) return;
    const wr = @max(@as(u8, 1), d.u[U_W_RANK]);
    const pct = 0.10 + 0.02 * @as(f32, @floatFromInt(wr - 1));
    _ = effect.healUnit(g, src, src, dealt * pct);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);

    var ext_ms: f32 = 0;
    if (g.w.get(e, .buffs)) |b| {
        for (b.list) |x| {
            if (x.kind == .ms) {
                const v = if (x.dur > 0) x.value * (x.time / x.dur) else x.value;
                ext_ms = @max(ext_ms, v);
            }
        }
    }
    d.f[DYN_EXT_MS] = ext_ms;

    if (d.f[DYN_W_T] > 0) {
        d.f[DYN_W_T] -= c.dt;
        d.f[DYN_W_ACC] += c.dt;
        if (d.f[DYN_W_ACC] >= 0.5) {
            d.f[DYN_W_ACC] -= 0.5;
            const st = (g.w.get(e, .stats) orelse return).*;
            const wr = @max(@as(u8, 1), d.u[U_W_RANK]);
            const dps = 20.0 + 10.0 * @as(f32, @floatFromInt(wr - 1)) + 0.20 * st.ad;
            const a = &def.abilities[1];
            const p = c.posOf(g, e);
            const team = c.teamOf(g, e);
            const hits = effect.queryCircle(g, e, team, p, 525.0, .{});
            var wisps: usize = 0;
            for (hits.slice()) |dst| {
                if (wisps >= 4) break;
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = team,
                    .start = c.posOf(g, dst),
                    .target = e,
                    .speed = 680.0,
                    .dmg = 0,
                    .ability = a,
                    .no_collide = true,
                    .vfx_slot = 1,
                });
                wisps += 1;
            }
            _ = c.circleHit(g, e, p, 525.0, a, dps * 0.5, .{}, .{});
        }
        if (d.f[DYN_W_T] <= 0) {
            d.f[DYN_W_T] = 0;
            d.f[DYN_W_ACC] = 0;
            g.fields.clearSlot(g, e, 1);
        }
    }

    if (d.f[DYN_E_T] > 0) {
        const p = c.posOf(g, e);
        if (d.u[U_E_INIT] != 0) d.f[DYN_E_DIST] += p.dist(d.pt[0]);
        d.pt[0] = p;
        d.u[U_E_INIT] = 1;
        d.f[DYN_E_T] -= c.dt;
        if (d.f[DYN_E_T] <= 0) {
            d.f[DYN_E_T] = 0;
            d.f[DYN_E_DIST] = 0;
            d.u[U_E_INIT] = 0;
        }
    }

    if (d.u[U_R_DASH] != 0) {
        const m = g.w.get(e, .mover) orelse return;
        if (m.dash_t <= 0) {
            d.u[U_R_DASH] = 0;
            const p = c.posOf(g, e);
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            const a = &def.abilities[3];
            const rr = @max(@as(u8, 1), d.u[U_R_RANK]);
            const fear_dur = 0.75 + 0.25 * @as(f32, @floatFromInt(rr - 1));
            g.emit(.{ .area = .{ .p = p, .dir = face, .radius = 300, .a = a, .src = e } });
            _ = c.circleHit(g, e, p, 300.0, a, 0, .{ .kind = .fear, .dur = fear_dur }, .{});
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            const mult = 1.0 + 0.15 * @as(f32, @floatFromInt(d.stacks.count));
            const face = if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face else 0;
            ctx.g.emit(.{ .area = .{ .p = p, .dir = face, .radius = ctx.spell.def.radius, .a = ctx.spell.def, .src = ctx.e } });
            const hits = c.circleHit(ctx.g, ctx.e, p, ctx.spell.def.radius, ctx.spell.def, ctx.dmg * mult, .{}, .{});
            if (hits > 0) {
                const new_stacks = d.stacks.add(4, 8.0);
                const haste_scale = 100.0 / (100.0 + ctx.stats.haste);
                const cd_red = 0.5 * @as(f32, @floatFromInt(new_stacks)) * haste_scale;
                ctx.h.cd[ctx.slot] = @max(0.4, ctx.h.cd[ctx.slot] - cd_red);
                ctx.h.cd_max[ctx.slot] = ctx.h.cd[ctx.slot];
            }
        },
        1 => {
            d.f[DYN_W_T] = 5.0;
            d.f[DYN_W_ACC] = 0.49;
            d.u[U_W_RANK] = ctx.spell.rank;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            if (ctx.g.fields.spawnGroundZone(ctx.e, c.teamOf(ctx.g, ctx.e), p, 525.0, 5.0, 0, 0, .magic)) |fi| {
                ctx.g.fields.list[fi].follow_owner = true;
                ctx.g.fields.list[fi].slot = 1;
            }
            ctx.g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = 525, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            d.f[DYN_E_T] = 4.0;
            d.f[DYN_E_DIST] = 0;
            d.u[U_E_RANK] = ctx.spell.rank;
            d.pt[0] = p;
            d.u[U_E_INIT] = 1;
            if (ctx.g.w.get(ctx.e, .attack)) |at| at.cd = @min(at.cd, 0);
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            const raw_d = p.dist(ctx.cursor);
            const target_pt = p.add(dir.mul(std.math.clamp(raw_d, 250.0, ctx.spell.def.range)));
            if (effect.dashUnit(ctx.g, ctx.e, .{ .cursor = target_pt, .range = ctx.spell.def.range, .speed = 1200.0, .slot = 255, .wall_mode = .cross_if_landable })) {
                const m = ctx.g.w.get(ctx.e, .mover).?;
                const end = p.add(m.dash_vel.mul(m.dash_t));
                const delta = end.sub(p);
                const team = c.teamOf(ctx.g, ctx.e);
                ctx.g.fx(p, .{ .kind = .telegraph_rect, .dur = m.dash_t, .radius = @max(delta.len(), 300.0), .width = 160.0, .dir = delta.angle(), .to = end, .team = team, .color = ctx.spell.def.color });
                ctx.g.fx(end, .{ .kind = .telegraph_ring, .dur = m.dash_t, .radius = 300.0, .team = team, .color = ctx.spell.def.color });
                if (ctx.g.w.get(ctx.e, .buffs)) |b| b.add(.{ .kind = .unstoppable, .time = m.dash_t + c.dt });
                _ = c.rectHit(ctx.g, ctx.e, p, delta.angle(), @max(delta.len(), 300.0), 160.0, ctx.spell.def, ctx.dmg, .{});
                d.u[U_R_DASH] = 1;
                d.u[U_R_RANK] = ctx.spell.rank;
            } else {
                const fear_dur = 0.75 + 0.25 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
                ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = 300, .a = ctx.spell.def, .src = ctx.e } });
                _ = c.rectHit(ctx.g, ctx.e, p, dir.angle(), 400.0, 160.0, ctx.spell.def, ctx.dmg, .{});
                _ = c.circleHit(ctx.g, ctx.e, p, 300.0, ctx.spell.def, 0, .{ .kind = .fear, .dur = fear_dur }, .{});
            }
        },
        else => {},
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const dist = ctx.dist;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        2 => if (dist > ctx.st.range and dist < 1100.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = ctx.tp } });
            return true;
        },
        3 => if (dist > 250.0 and dist < 950.0 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = ctx.tp.add(ctx.vel.mul(0.2)) } });
            return true;
        },
        1 => if (dist < 500.0) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
            return true;
        },
        0 => if (dist <= 340.0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = ctx.p } });
            return true;
        },
        else => {},
    }
    return false;
}

fn prepDuel(g: *Game) struct { p: Entity, foe: Entity } {
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const php = g.w.get(p, .health).?;
    php.hp = php.max;
    return .{ .p = p, .foe = foe };
}

test "hecarim P: bonus movement speed grants bonus AD" {
    const g = try c.testDuel(.hecarim);
    defer g.destroy();
    const d = prepDuel(g);

    const base_ad = g.w.get(d.p, .stats).?.ad;
    const base_ms = g.w.get(d.p, .stats).?.ms;

    // Cast E for +65% MS
    g.command(d.p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, d.foe) } });
    c.runSim(g, 0.05);

    const e_st = g.w.get(d.p, .stats).?;
    try std.testing.expect(e_st.ms > base_ms * 1.5);
    try std.testing.expect(e_st.ad > base_ad + 25.0);
}

test "hecarim Q: deals physical damage, stacks up to 4, and reduces cooldown" {
    const g = try c.testDuel(.hecarim);
    defer g.destroy();
    const d = prepDuel(g);
    const ph = g.w.get(d.p, .hero).?;
    const fhp = g.w.get(d.foe, .health).?;

    const hp0 = fhp.hp;
    g.command(d.p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, d.p) } });
    c.runSim(g, 0.05);
    const dmg1 = hp0 - fhp.hp;
    try std.testing.expect(dmg1 > 50.0);
    try std.testing.expectEqual(@as(u8, 1), ph.kit.dyn.stacks.count);
    try std.testing.expect(ph.cd[0] < 3.6);

    // Wait for reduced CD and cast again to verify stack bonus & max 4 stacks
    for (0..4) |_| {
        c.runSim(g, 3.7);
        const before = fhp.hp;
        g.command(d.p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, d.p) } });
        c.runSim(g, 0.05);
        try std.testing.expect(before - fhp.hp > dmg1);
    }
    try std.testing.expectEqual(@as(u8, 4), ph.kit.dyn.stacks.count);
}

test "hecarim W: grants armor/mr, deals aura magic damage, and heals from damage" {
    const g = try c.testDuel(.hecarim);
    defer g.destroy();
    const d = prepDuel(g);

    const st0 = g.w.get(d.p, .stats).?.*;
    const php = g.w.get(d.p, .health).?;
    php.hp = php.max * 0.5;
    const hp_p0 = php.hp;
    const fhp = g.w.get(d.foe, .health).?;
    const hp_f0 = fhp.hp;

    g.command(d.p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, d.p) } });
    c.runSim(g, 0.05);
    const st1 = g.w.get(d.p, .stats).?.*;
    try std.testing.expect(st1.armor >= st0.armor + 79.0);
    try std.testing.expect(st1.mr >= st0.mr + 79.0);
    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(d.p) and f.follow_owner) saw_w_field = true;
    }
    try std.testing.expect(saw_w_field);

    // Let W tick and also hit with Q for W healing
    g.command(d.p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, d.p) } });
    c.runSim(g, 1.2);
    try std.testing.expect(fhp.hp < hp_f0);
    try std.testing.expect(php.hp > hp_p0);

    // Wait for W to expire and verify slot-1 field is cleared
    c.runSim(g, 4.0);
    var active_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(d.p) and f.left > 0) active_w_field = true;
    }
    try std.testing.expect(!active_w_field);
}

test "hecarim E: grants ghost, extra range, charge bonus damage, and 100 knockback" {
    const g = try c.testDuel(.hecarim);
    defer g.destroy();
    const d = prepDuel(g);
    const ph = g.w.get(d.p, .hero).?;

    g.teleport(d.foe, .{ .x = 7000, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    g.w.get(d.foe, .health).?.hp = g.w.get(d.foe, .health).?.max;

    g.command(d.p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, d.foe) } });
    c.runSim(g, 0.05);
    try std.testing.expect(c.kits.ghost(ph));
    try std.testing.expect(c.kits.extraRange(ph) > 100.0);

    // Run toward foe to charge distance, then basic attack
    g.command(d.p, .{ .move = .{ .x = 6820, .y = 7000 } });
    c.runSim(g, 0.6);
    const fpos_before = c.posOf(g, d.foe);
    const fhp_before = g.w.get(d.foe, .health).?.hp;

    g.command(d.p, .{ .attack = d.foe });
    c.runSim(g, 0.5);
    g.command(d.p, .stop);
    c.runSim(g, 0.25);

    try std.testing.expect(g.w.get(d.foe, .health).?.hp < fhp_before - 100.0);
    try std.testing.expect(c.posOf(g, d.foe).dist(fpos_before) > 40.0);
    try std.testing.expect(!c.kits.ghost(ph));
}

test "hecarim R: dashes to target, deals magic damage, and fears nearby enemies on landing" {
    const g = try c.testDuel(.hecarim);
    defer g.destroy();
    const d = prepDuel(g);

    g.teleport(d.foe, .{ .x = 7000, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const fhp = g.w.get(d.foe, .health).?;
    fhp.hp = fhp.max;
    const hp0 = fhp.hp;

    g.command(d.p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7050, .y = 7000 } } });
    // After 0.05s windup, dash starts with telegraph_rect + telegraph_ring
    c.runSim(g, 0.15);
    var saw_rect = false;
    var saw_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const k = fr.get(.fx).kind;
        if (k == .telegraph_rect) saw_rect = true;
        if (k == .telegraph_ring) saw_ring = true;
    }
    try std.testing.expect(saw_rect);
    try std.testing.expect(saw_ring);

    // Wait for remaining dash to finish (650 / 1200 ~= 0.55s)
    c.runSim(g, 0.60);

    try std.testing.expect(c.posOf(g, d.p).dist(.{ .x = 7050, .y = 7000 }) < 100.0);
    try std.testing.expect(fhp.hp < hp0 - 150.0);
    try std.testing.expect(g.w.get(d.foe, .buffs).?.has(.fear));
}

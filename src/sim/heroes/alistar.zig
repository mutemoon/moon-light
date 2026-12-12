const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 375), .w_range = @as(f32, 650), .w_hit_r = @as(f32, 400), .e_r = @as(f32, 350), .tpi = @as(u8, @intFromFloat(@max(1.0, @round(0.5 / c.dt)))) };

pub const def: c.data.HeroDef = .{
    .name = "阿利斯塔",
    .title = "牛头酋长",
    .role = "坦克 / 辅助",
    .lore = "来自古老部族的强大战士，以坚不可摧的身躯冲阵护友。",
    .passive = .{ "胜利怒吼", "用技能眩晕或位移敌人、或附近小兵与野怪死亡时叠层；7 层时治疗自身 5% 最大生命值并治疗附近友军 7% 自身最大生命值。" },
    .base = .{ .hp = 685, .mp = 350, .hp_regen = 1.7, .mp_regen = 1.7, .ad = 62, .armor = 47, .mr = 32, .attack_speed = 0.625, .ms = 330, .range = 125 },
    .per = .{ .hp = 120, .mp = 40, .hp_regen = 0.17, .mp_regen = 0.16, .ad = 3.75, .armor = 4.7, .mr = 2.05, .as_pct = 0.02125 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .abilities = .{
        .{ .name = "大地粉碎", .desc = "锤击地面，对 375 范围内敌人造成魔法伤害并击飞与眩晕 1 秒。", .kind = .special, .style = .zone_magic, .cd = 14, .cd_per = 1, .mana = 50, .dmg = 60, .dmg_per = 40, .ap = 0.80, .dtype = .magic, .radius = K.q_r, .windup = 0.25, .recover = 0.15, .cc = .knockup, .cc_dur = 1.0 },
        .{ .name = "野蛮冲撞", .desc = "向目标方向冲刺，到达时若目标在 400 范围内则造成魔法伤害、击退 700 并眩晕 0.75 秒。", .kind = .special, .style = .dash_strike, .cd = 14, .cd_per = 1, .mana = 50, .dmg = 55, .dmg_per = 55, .ap = 1.00, .dtype = .magic, .range = K.w_range, .radius = K.w_hit_r, .speed = 1500, .windup = 0, .recover = 0.10, .cc = .stun, .cc_dur = 0.75 },
        .{ .name = "践踏", .desc = "每 0.5 秒对 350 范围内敌人造成魔法伤害并获幽灵状态（5 秒）；命中英雄叠层，5 层时下次对英雄普攻附额外魔伤并眩晕 1 秒。", .kind = .special, .style = .whirl, .cd = 12, .cd_per = 0.5, .mana = 50, .dmg = 8, .dmg_per = 3, .ap = 0.07, .dtype = .magic, .radius = K.e_r, .windup = 0, .recover = 0 },
        .{ .name = "坚定意志", .desc = "清除所有控制效果并在 7 秒内获得 55/65/75% 伤害减免。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .windup = 0, .recover = 0 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_shield, .merc_treads, .sunfire_aegis, .heartsteel, .thornmail, .jaksho, .spirit_visage },
};

fn readU16(h: *const c.comp.Hero, idx: usize) u16 {
    return (@as(u16, h.kit.dyn.u[idx] & 0xff) << 8) | @as(u16, h.kit.dyn.u[idx + 1] & 0xff);
}
fn writeU16(h: *c.comp.Hero, idx: usize, v: u16) void {
    h.kit.dyn.u[idx..][0..2].* = .{ @intCast((v >> 8) & 0xff), @intCast(v & 0xff) };
}
fn addPassiveStack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, n: u8) void {
    if (n == 0 or g.aliveUnit(e) == null) return;
    const total = h.kit.dyn.u[0] +| n;
    if (total < 7) {
        h.kit.dyn.u[0] = total;
        return;
    }
    h.kit.dyn.u[0] = total - 7;
    const my_hp = c.hp(g, e) orelse return;
    const my_team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    _ = c.healUnit(g, e, e, my_hp.max * 0.05);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero or r.e.eql(e) or c.kits.realmIsolated(g, e, r.e)) continue;
        if (r.get(.pos).p.dist(my_pos) <= 950) _ = c.healUnit(g, e, r.e, my_hp.max * 0.07);
    }
    g.fx(my_pos, .{ .kind = .ring, .dur = 0.5, .radius = 950, .color = def.abilities[0].color });
}
fn findTrampleTether(g: *c.Game, e: c.Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 2) return f;
    return null;
}
fn clearTrampleTether(g: *c.Game, e: c.Entity) void {
    if (findTrampleTether(g, e)) |f| f.* = .{};
}
fn upsertTrampleTether(g: *c.Game, e: c.Entity, team: u8, p: c.Vec2, target: c.Entity, dur: f32) void {
    if (findTrampleTether(g, e)) |f| {
        f.target = target;
        f.p = p;
        f.left = dur;
        f.dur = dur;
        return;
    }
    if (g.fields.spawnTether(e, target, team, p, K.e_r * 1.6, dur, 0, .magic)) |ti| {
        const f = &g.fields.list[ti];
        f.slot = 2;
        f.anchor_ent = e;
        f.resolve_pull = false;
    }
}
fn fireQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero, dmg: f32) void {
    const p = c.posOf(g, e);
    const face = if (c.pos(g, e)) |ps| ps.face else 0;
    var cc_any = false;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), p, K.q_r, .{}).slice()) |dst| {
        if (dmg > 0) g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
        if (c.applyCc(g, e, dst, .knockup, 1.0, 0)) {
            _ = c.applyCc(g, e, dst, .stun, 1.0, 0);
            cc_any = true;
        }
    }
    if (cc_any) addPassiveStack(g, e, h, 1);
    g.emit(.{ .area = .{ .p = p, .dir = face, .radius = K.q_r, .a = &def.abilities[0], .src = e } });
}
fn tramplePulse(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    _ = c.circleHit(g, e, p, K.e_r, &def.abilities[2], def.abilities[2].damage(@max(@as(u8, 1), @min(@as(u8, 5), h.kit.dyn.u[7])), c.combat.heroStats(h, c.buf(g, e).?)), .{}, .{});
    g.emit(.{ .area = .{ .p = p, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = K.e_r, .a = &def.abilities[2], .src = e, .variant = 0 } });
    if (h.kit.dyn.f[1] != 0) return;
    const heroes = c.effect.queryCircle(g, e, team, p, K.e_r, .{ .heroes_only = true });
    if (heroes.len == 0) return;
    const stacks = h.kit.dyn.u[1] + 1;
    const done = stacks >= 5;
    h.kit.dyn.u[1] = if (done) 5 else stacks;
    if (done) {
        h.kit.dyn.f[1] = 1;
        c.addBuff(g, e, .{ .kind = .empower, .value = 1, .time = 6.0, .src = e });
    }
    upsertTrampleTether(g, e, team, p, heroes.slice()[0], if (done) 6.0 else 1.25);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    return if (slot == 3) 100 else c.manaLinear(h.rank[slot], 50.0, 5.0);
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const b = c.buf(g, e) orelse return true;
    if (slot == 1 and c.effect.blocksDash(b)) return false;
    return if (slot == 3) !b.has(.stasis) else true;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 and (h.kit.dyn.u[4] & 0x10) != 0;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[2] > 0;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, _: *const c.comp.Hero) bool {
    return if (c.buf(g, e)) |b| b.has(.empower) else false;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const b = c.buf(g, e) orelse return .{};
    if (!b.has(.empower)) return .{};
    const tu = c.unit(g, target) orelse return .{};
    if (tu.kind != .hero) return .{};
    return .{ .magic_bonus = c.effect.levelLerp(h.level, 20, 305), .hit_style = def.abilities[2].style };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    if (!b.has(.empower)) return;
    const tu = c.unit(g, target) orelse return;
    if (tu.kind != .hero) return;
    b.remove(.empower);
    h.kit.dyn.u[1] = 0;
    clearTrampleTether(g, e);
    g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = if (c.pos(g, e)) |p| p.face else 0, .radius = 180, .a = &def.abilities[2], .src = e, .variant = 1 } });
    if (c.applyCc(g, e, target, .stun, 1.0, 0)) addPassiveStack(g, e, h, 1);
}
pub fn damageMult(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    if (readU16(h, 5) == 0 or dtype == .true_damage) return 1.0;
    return 1.0 - (0.55 + 0.10 * @as(f32, @floatFromInt(@max(@as(u8, 1), @min(@as(u8, 3), h.rank[3])) - 1)));
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            if ((d.u[4] & 0x10) != 0 and if (c.mov(ctx.g, ctx.e)) |m| m.dash_t > 0 else false) {
                d.u[4] |= 0x20;
                return;
            }
            fireQ(ctx.g, ctx.e, ctx.h, ctx.dmg);
        },
        1 => {
            const my_pos = c.posOf(ctx.g, ctx.e);
            const near = c.effect.nearestTarget(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), ctx.cursor, 200, .{});
            const near_p = c.posOf(ctx.g, near);
            const dest = if (!near.isNone() and near_p.dist(my_pos) <= K.w_range + 50) near_p else ctx.cursor;
            if (c.pos(ctx.g, ctx.e)) |p| p.face = c.dirTo(my_pos, dest).angle();
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = dest, .range = K.w_range, .speed = 1500, .slot = 1, .wall_mode = .cross_if_landable })) d.u[4] = (ctx.spell.rank & 0x0f) | 0x10;
        },
        2 => {
            d.u[1..4].* = .{ 0, 10, K.tpi };
            d.f[1] = 0;
            d.u[7] = ctx.spell.rank;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            _ = c.spawnZone(ctx.g, ctx.e, c.posOf(ctx.g, ctx.e), K.e_r, 5.0, .{ .follow_owner = true, .slot = 2 });
            tramplePulse(ctx.g, ctx.e, ctx.h);
        },
        3 => {
            if (c.buf(ctx.g, ctx.e)) |b| for ([_]c.comp.BuffKind{ .slow, .root, .grounded, .silence, .disarm, .blind, .stun, .knockup, .fear, .charm, .taunt, .suppress, .polymorph }) |k| b.remove(k);
            if (c.mov(ctx.g, ctx.e)) |m| if (m.dash_t > 0 and m.dash_slot == 254) c.movement.stop(m);
            writeU16(ctx.h, 5, @intFromFloat(@ceil(7.0 / c.dt)));
            d.f[0] = 7.0;
            ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, ctx.e), .dir = if (c.pos(ctx.g, ctx.e)) |p| p.face else 0, .radius = 320, .a = &def.abilities[3], .src = ctx.e } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const r_ticks = readU16(h, 5);
    writeU16(h, 5, r_ticks -| 1);
    d.f[0] = if (r_ticks > 1) @max(0.0, d.f[0] - c.dt) else 0;
    if (g.aliveUnit(e) == null) {
        d.u[1..3].* = .{ 0, 0 };
        d.u[4] = 0;
        d.f[0..2].* = .{ 0, 0 };
        g.fields.clearSlot(g, e, 2);
        return;
    }
    const my_pos = c.posOf(g, e);
    var dq = g.w.query(&.{ .unit, .pos, .health });
    while (dq.next()) |r| {
        const u = r.get(.unit);
        if (u.alive or u.kind == .hero or u.kind.structure() or u.kind == .summon) continue;
        if (r.get(.health).last_hit >= g.time - c.dt * 0.5 and r.get(.pos).p.dist(my_pos) <= 1000) addPassiveStack(g, e, h, 1);
    }
    if ((d.u[4] & 0x10) != 0 and !(if (c.mov(g, e)) |m| m.dash_t > 0 else false)) {
        const wq_combo = (d.u[4] & 0x20) != 0;
        const face = if (c.pos(g, e)) |p| p.face else 0;
        var tgt = c.effect.nearestTarget(g, e, c.teamOf(g, e), my_pos, K.w_hit_r, .{ .heroes_only = true });
        if (tgt.isNone()) tgt = c.nearestEnemy(g, e, my_pos, K.w_hit_r);
        if (!tgt.isNone()) {
            const st = c.combat.heroStats(h, c.buf(g, e).?);
            g.hit(.{ .src = e, .dst = tgt, .amount = def.abilities[1].damage(@max(@as(u8, 1), @min(@as(u8, 5), d.u[4] & 0x0f)), st), .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
            if (!wq_combo) c.displaceUnit(g, tgt, my_pos.sub(c.Vec2.fromAngle(face).mul(80)), 700);
            if (c.applyCc(g, e, tgt, .stun, 0.75, 0)) addPassiveStack(g, e, h, 1);
        }
        d.u[4] = 0;
        g.emit(.{ .area = .{ .p = if (!tgt.isNone()) c.posOf(g, tgt) else my_pos, .dir = face, .radius = K.w_hit_r, .a = &def.abilities[1], .src = e, .variant = @intFromBool(!tgt.isNone()) } });
        if (wq_combo) fireQ(g, e, h, def.abilities[0].damage(@max(@as(u8, 1), h.rank[0]), c.combat.heroStats(h, c.buf(g, e).?)));
    }
    if (d.u[2] > 0) {
        d.u[3] -|= 1;
        if (d.u[3] == 0) {
            d.u[2] -= 1;
            if (d.u[2] > 0) {
                d.u[3] = K.tpi;
                tramplePulse(g, e, h);
            } else {
                d.u[1] = 0;
                d.f[1] = 0;
            }
        }
    }
    if (d.u[2] == 0 and !empoweredAttack(g, e, h)) clearTrampleTether(g, e);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 550 and my_hp.hp < my_hp.max * 0.45) ctx.cast(ctx.p) else false,
        2 => c.aiSelf(ctx, K.e_r),
        1 => c.aiBand(ctx, ctx.st.range + 60, K.w_range, ctx.tp),
        0 => if (ctx.dist <= K.q_r * 0.9 or ((ctx.h.kit.dyn.u[4] & 0x10) != 0 and ctx.dist <= K.q_r * 1.4)) ctx.cast(ctx.p) else false,
        else => false,
    };
}

fn setup(r: *c.Rig, mx: f32, fx: f32) void {
    c.hero(r.g, r.me).?.cd = @splat(0);
    r.fullMp();
    r.meAt(mx, 7000);
    r.foeAt(fx, 7000);
}
fn rigAt(mx: f32, fx: f32) !c.Rig {
    var r = try c.Rig.init(.alistar);
    r.maxFoe();
    setup(&r, mx, fx);
    return r;
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn hasEField(r: *const c.Rig, kind: c.field.Kind) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.owner.eql(r.me) and f.slot == 2) return true;
    return false;
}

test "alistar Q pulverize damages, knocks up, stuns, and grants passive stack" {
    var r = try rigAt(6400, 6600);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, r.myPos(), 0.45);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 and (r.hasBuff(r.foe, .knockup) or r.hasBuff(r.foe, .stun)) and c.hero(r.g, r.me).?.kit.dyn.u[0] == 1);
}
test "alistar passive heals self and nearby ally at 7 stacks" {
    var r = try rigAt(6400, 7200);
    defer r.deinit();
    const ph = c.hero(r.g, r.me).?;
    ph.kit.dyn.u[0] = 6;
    r.g.teleport(r.ally, .{ .x = 6700, .y = 7000 });
    r.tick();
    const my_hp = c.hp(r.g, r.me).?;
    const ally_hp = c.hp(r.g, r.ally).?;
    my_hp.hp = my_hp.max * 0.5;
    ally_hp.hp = ally_hp.max * 0.5;
    const creep = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6550, .y = 7000 }, .prev = .{ .x = 6550, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 50, .max = 50 }, .stats = c.data.Stats{ .hp = 50 }, .buffs = c.comp.Buffs{} });
    r.tick();
    r.g.hit(.{ .src = r.me, .dst = creep, .amount = 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.05);
    try c.std.testing.expect(ph.kit.dyn.u[0] == 0 and my_hp.hp > my_hp.max * 0.54 and ally_hp.hp > ally_hp.max * 0.5 + my_hp.max * 0.06);
}
test "alistar W dashes, knocks back, and stuns; W+Q cancels knockback" {
    var r = try rigAt(6000, 6450);
    defer r.deinit();
    const foe_hp0 = r.foeHp(r.foe);
    go(&r, 1, r.foePos(), 0.5);
    try c.std.testing.expect(r.foeHp(r.foe) < foe_hp0 and r.foePos().x > 6650 and r.hasBuff(r.foe, .stun));
    setup(&r, 6000, 6500);
    go(&r, 1, r.foePos(), 0.1);
    go(&r, 0, r.myPos(), 0.7);
    try c.std.testing.expect(r.foePos().x < 6700 and (r.hasBuff(r.foe, .knockup) or r.hasBuff(r.foe, .stun)));
}
test "alistar E trample ghosts, stacks 5 hits, and empowers next hero basic attack" {
    var r = try rigAt(6400, 6490);
    defer r.deinit();
    const ph = c.hero(r.g, r.me).?;
    go(&r, 2, r.myPos(), 0.05);
    try c.std.testing.expect(ghost(ph) and hasEField(&r, .ground_zone));
    r.run(2.15);
    try c.std.testing.expect(empoweredAttack(r.g, r.me, ph) and hasEField(&r, .tether));
    const foe_hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(1.2);
    r.g.command(r.me, .{ .move = r.myPos() });
    try c.std.testing.expect(!empoweredAttack(r.g, r.me, ph) and !hasEField(&r, .tether) and r.foeHp(r.foe) < foe_hp0 - 120 and r.hasBuff(r.foe, .stun));
}
test "alistar R cleanses CC and reduces incoming damage by 75%" {
    var r = try rigAt(6400, 6800);
    defer r.deinit();
    const ph = c.hero(r.g, r.me).?;
    _ = c.applyCc(r.g, r.foe, r.me, .root, 3.0, 0);
    _ = c.applyCc(r.g, r.foe, r.me, .slow, 3.0, 0.5);
    try c.std.testing.expect(r.hasBuff(r.me, .root));
    go(&r, 3, r.myPos(), 0.05);
    try c.std.testing.expect(!r.hasBuff(r.me, .root) and !r.hasBuff(r.me, .slow) and ph.kit.dyn.f[0] > 6.5 and @abs(damageMult(r.g, r.me, ph, .magic) - 0.25) < 0.001 and @abs(damageMult(r.g, r.me, ph, .true_damage) - 1.0) < 0.001);
}

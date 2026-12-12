const c = @import("common.zig");

const K = .{ .w_rad = @as(f32, 450.0), .e_r = @as(f32, 900.0), .e_w = @as(f32, 70.0), .r_out = @as(f32, 325.0), .r_in = @as(f32, 135.0) };

pub const def: c.data.HeroDef = .{
    .name = "蕾欧娜",
    .title = "黎明之刃",
    .role = "坦克 / 辅助",
    .lore = "烈阳教派的圣殿武士，以日冕之盾与天顶之刃守护黎明并强开战局。",
    .passive = .{ "阳光", "技能命中敌人施加持续 2.5 秒的阳光标记，友军对该目标造成伤害会引爆标记并附加 32–165 魔法伤害。" },
    .base = .{ .hp = 646, .mp = 302, .hp_regen = 1.7, .mp_regen = 1.2, .ad = 60, .armor = 47, .mr = 32, .attack_speed = 0.625, .ms = 335, .range = 125 },
    .per = .{ .hp = 101, .mp = 40, .hp_regen = 0.17, .mp_regen = 0.16, .ad = 3.0, .armor = 4.8, .mr = 2.05, .as_pct = 0.029 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_shield, .merc_treads, .sunfire_aegis, .thornmail, .jaksho, .unending_despair, .spirit_visage },
    .abilities = .{
        .{ .name = "日蚀", .desc = "强化下次普攻，获得 +50 攻击距离、10/35/60/85/110(+30%法强)额外魔法伤害并眩晕目标 1 秒。", .kind = .special, .style = .sett_q, .cd = 5, .mana = 30, .dmg = 10, .dmg_per = 25, .ap = 0.30, .dtype = .magic, .range = 175, .windup = 0, .recover = 0 },
        .{ .name = "日炎", .desc = "举盾 3 秒获得随承伤提升至高 50% 的伤害减免与 20/27.5/35/42.5/50(+20%额外双抗)护甲魔抗；结束时对 450 范围内敌人造成 55/85/115/145/175(+40%法强)魔法伤害。", .kind = .special, .style = .sett_w, .cd = 14, .cd_per = 1, .mana = 60, .dmg = 55, .dmg_per = 30, .ap = 0.40, .dtype = .magic, .range = K.w_rad, .radius = K.w_rad, .windup = 0.1, .recover = 0.1 },
        .{ .name = "天顶之刃", .desc = "向目标方向投射 900 码剑刃造成 50/90/130/170/210(+40%法强)魔法伤害；命中敌方英雄时冲向该英雄并将其定身 0.5 秒。", .kind = .special, .style = .sett_e, .cd = 12, .cd_per = 1.5, .mana = 40, .dmg = 50, .dmg_per = 40, .ap = 0.40, .dtype = .magic, .range = K.e_r, .radius = K.e_w, .speed = 2000.0, .windup = 0.25, .recover = 0.1 },
        .{ .name = "太阳风暴", .desc = "在目标位置召唤太阳风暴，0.625 秒后落下造成 150/225/300(+80%法强)魔法伤害；中心命中眩晕 1.75 秒，外圈减速 80% 持续 1.75 秒。", .kind = .special, .style = .sett_r, .cd = 90, .cd_per = 15, .mana = 100, .dmg = 150, .dmg_per = 75, .ap = 0.80, .dtype = .magic, .range = 1200, .radius = K.r_out, .windup = 0.25, .recover = 0.1 },
    },
};

fn findSunlightBuff(b: *c.comp.Buffs, src: c.Entity) ?*c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.time > 0) return x;
    return null;
}
fn applySunlight(g: *c.Game, src: c.Entity, dst: c.Entity) void {
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure() or u.team == c.teamOf(g, src)) return;
    const b = c.buf(g, dst) orelse return;
    if (findSunlightBuff(b, src)) |existing| existing.time = 2.5 else b.add(.{ .kind = .stats, .time = 2.5, .src = src });
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    return if (slot == 0) c.manaLinear(sp.rank, 30.0, 5.0) else if (slot == 2) c.manaLinear(sp.rank, 40.0, 5.0) else sp.def.mana;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.kit.dyn.u[0] != 0) 50.0 else 0;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[0] != 0 and if (c.buf(g, e)) |b| b.has(.empower) else false;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (!empoweredAttack(g, e, h)) return .{};
    const ap: f32 = if (c.st(g, e)) |st| st.ap else 0;
    return .{ .magic_bonus = 10.0 + 25.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.kit.dyn.u[1]) - 1)) + 0.30 * ap, .hit_style = .sett_q };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.kit.dyn.u[0] == 0) return;
    h.kit.dyn.u[0] = 0;
    if (c.buf(g, e)) |b| b.remove(.empower);
    if (g.aliveUnit(target)) |tu| if (!tu.kind.structure()) {
        _ = c.applyCc(g, e, target, .stun, 1.0, 0);
        applySunlight(g, e, target);
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 150, .a = &def.abilities[0], .src = e } });
    };
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.kit.dyn.u[2] == 0) return;
    const lv_f: f32 = @floatFromInt(h.level -| 1);
    const flat = 20.0 + 7.5 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.kit.dyn.u[3]) - 1));
    s.armor += flat + 0.20 * @max(0.0, s.armor - (def.base.armor + def.per.armor * lv_f));
    s.mr += flat + 0.20 * @max(0.0, s.mr - (def.base.mr + def.per.mr * lv_f));
}
pub fn damageMult(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    if (h.kit.dyn.u[2] == 0 or dtype == .true_damage) return 1.0;
    return 1.0 - @as(f32, @floatFromInt(@min(@as(u8, 50), h.kit.dyn.u[4]))) * 0.01;
}
pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, _: c.data.DamageType) void {
    if (h.kit.dyn.u[2] == 0 or dealt <= 0 or max_hp <= 0) return;
    const gain: u8 = @intFromFloat(c.std.math.clamp(@ceil(dealt / max_hp * 150.0), 1.0, 30.0));
    h.kit.dyn.u[4] = @min(50, h.kit.dyn.u[4] +| gain);
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[0] = 0;
    d.u[2..6].* = .{ 0, d.u[3], 0, 0 };
    d.f[0..2].* = .{ 0, 0 };
    g.fields.clearSlot(g, e, 1);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    applySunlight(g, src, dst);
    if (tu.kind != .hero or h.kit.dyn.f[0] <= 0) return;
    const dst_pos = c.posOf(g, dst);
    if (c.Vec2.segDist(dst_pos, h.kit.dyn.pt[0], h.kit.dyn.pt[1]) <= K.e_w + tu.radius + 30.0) {
        _ = c.applyCc(g, src, dst, .root, 0.5, 0);
        _ = c.dashUnit(g, src, .{ .cursor = dst_pos, .range = K.e_r + 150.0, .speed = 2000.0, .wall_mode = .free });
        g.emit(.{ .area = .{ .p = dst_pos, .dir = c.dirTo(c.posOf(g, src), dst_pos).angle(), .radius = 135, .a = &def.abilities[2], .src = src } });
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const team = c.teamOf(ctx.g, ctx.e);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            d.u[0..2].* = .{ 1, @max(@as(u8, 1), ctx.spell.rank) };
            c.addBuff(ctx.g, ctx.e, .{ .kind = .empower, .value = 1, .time = 6.0, .src = ctx.e });
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
        },
        1 => {
            d.u[2..5].* = .{ 1, @max(@as(u8, 1), ctx.spell.rank), 20 };
            if (c.buf(ctx.g, ctx.e)) |b| {
                if (findSunlightBuff(b, ctx.e)) |existing| existing.time = 3.0 else b.add(.{ .kind = .stats, .time = 3.0, .src = ctx.e });
            }
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, p, 145.0, 3.0 + c.dt * 2.0, .{ .tag = 13, .slot = 1 });
        },
        2 => {
            const dir = c.dirTo(p, ctx.cursor);
            const start = p.add(dir.mul(c.radiusOf(ctx.g, ctx.e)));
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, 2000.0, K.e_r, K.e_w, true);
            d.pt[0..2].* = .{ start, start.add(dir.mul(K.e_r)) };
            d.f[0] = K.e_r / 2000.0 + c.dt * 2.0;
        },
        3 => {
            const delta = ctx.cursor.sub(p);
            const target = if (delta.len() > 1200.0) p.add(delta.norm().mul(1200.0)) else ctx.cursor;
            _ = c.spawnZone(ctx.g, ctx.e, target, K.r_in, 0.625 + c.dt * 2.0, .{ .dmg = ctx.dmg, .tag = 12, .slot = 3 });
            ctx.g.fx(target, .{ .kind = .telegraph_ring, .dur = 0.625, .radius = K.r_out, .inner = K.r_in, .team = team, .color = c.style.gold });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const p = c.posOf(g, e);
    const d = c.dyn(h);
    c.castTelegraph(g, e, h, 2, &d.u[5], .{ .kind = .telegraph_rect, .range = K.e_r, .width = K.e_w, .origin_offset = c.radiusOf(g, e), .color = c.style.gold });
    c.tickDown(&d.f[0], c.dt);
    d.f[1] = if (c.mov(g, e)) |m| m.dash_t else 0;
    if (d.u[0] != 0 and !(if (c.buf(g, e)) |b| b.has(.empower) else false)) d.u[0] = 0;
    if (d.u[2] != 0) {
        if (if (c.buf(g, e)) |b| findSunlightBuff(b, e) != null else false) {
            for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == 13) {
                f.p = p;
            };
        } else {
            const dmg = 55.0 + 30.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[3]) - 1)) + 0.40 * (if (c.st(g, e)) |st| st.ap else 0);
            d.u[2] = 0;
            d.u[4] = 0;
            g.fields.clearSlot(g, e, 1);
            for (c.effect.queryCircle(g, e, team, p, K.w_rad, .{}).slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .sett_w });
                applySunlight(g, e, dst);
            }
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = K.w_rad, .a = &def.abilities[1], .src = e } });
        }
    }
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.tag != 12 or f.dur - f.left < 0.625 - c.dt * 0.25) continue;
        const center = f.p;
        const dmg = f.dmg;
        f.* = .{};
        for (c.effect.queryCircle(g, e, team, center, K.r_out, .{}).slice()) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .sett_r });
            applySunlight(g, e, dst);
            const ur: f32 = if (c.unit(g, dst)) |u| u.radius else 0;
            const in_c = c.posOf(g, dst).dist(center) <= K.r_in + ur * 0.5;
            _ = c.applyCc(g, e, dst, if (in_c) .stun else .slow, 1.75, if (in_c) @as(f32, 0) else 0.80);
        }
        g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.r_out, .a = &def.abilities[3], .src = e } });
    }
    const proc_dmg = c.effect.levelLerp(h.level, 32, 165);
    var q = g.w.query(&.{ .unit, .health, .buffs, .pos });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team == team or tu.kind.structure()) continue;
        const tb = r.get(.buffs);
        const mark = findSunlightBuff(tb, e) orelse continue;
        const thp = r.get(.health);
        if (thp.last_hit < g.time - c.dt * 0.5 or thp.last_src.isNone() or thp.last_src.eql(e) or c.teamOf(g, thp.last_src) != team) continue;
        mark.* = .{};
        tb.settle();
        g.hit(.{ .src = e, .dst = r.e, .amount = proc_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .sett_r });
        g.fx(r.get(.pos).p, .{ .kind = .burst, .dur = 0.25, .radius = 90, .color = c.style.gold });
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 1150 and (ctx.ehp.hp < ctx.ehp.max * 0.9 or ctx.dist > 450)) ctx.cast(ctx.tp.add(ctx.vel.mul(0.3))) else false,
        2 => c.aiBand(ctx, 140, 860, ctx.tp.add(ctx.vel.mul(0.2))),
        0 => c.aiTarget(ctx, 260),
        1 => if (ctx.dist <= 430 or my_hp.hp < my_hp.max * 0.92) ctx.cast(ctx.p) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
fn prepLeona(r: *c.Rig, fx: f32) void {
    r.maxFoe();
    r.foeAt(fx, 7000);
    c.hero(r.g, r.me).?.mp = 1000;
    r.tick();
}
fn hasStyleArea(r: *const c.Rig, style: c.data.Style) bool {
    for (r.g.events.items) |ev| if (ev == .area and ev.area.a.style == style) return true;
    return false;
}
fn hasField(r: *const c.Rig, slot: u8) bool {
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == slot) return true;
    return false;
}

test "leona passive sunlight marked by ability and consumed by ally damage" {
    var r = try c.Rig.init(.leona);
    defer r.deinit();
    prepLeona(&r, 6700);
    r.g.teleport(r.ally, .{ .x = 6550, .y = 7000 });
    r.tick();
    go(&r, 2, r.foePos(), 0.5);
    r.stop();
    const fb = c.buf(r.g, r.foe).?;
    try expect(findSunlightBuff(fb, r.me) != null);
    const hp0 = r.foeHp(r.foe);
    r.g.hit(.{ .src = r.ally, .dst = r.foe, .amount = 10, .dtype = .physical, .flags = .{ .basic = true } });
    r.run(0.25);
    try expect(hp0 - r.foeHp(r.foe) > 50.0 and findSunlightBuff(fb, r.me) == null);
}
test "leona Q grants +50 range, bonus magic damage, and 1s stun" {
    var r = try c.Rig.init(.leona);
    defer r.deinit();
    prepLeona(&r, 6560);
    r.cast(0, r.foePos());
    r.tick();
    const h = c.hero(r.g, r.me).?;
    try expect(extraRange(h) == 50.0);
    const hp0 = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    r.attack(r.foe);
    r.run(0.55);
    r.stop();
    try expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .stun) and extraRange(h) == 0.0 and hasStyleArea(&r, .sett_q));
}
test "leona W grants bonus armor/mr, damage reduction up to 50%, and explodes after 3s" {
    var r = try c.Rig.init(.leona);
    defer r.deinit();
    prepLeona(&r, 6600);
    r.run(0.05);
    r.tick();
    const base_ar = c.st(r.g, r.me).?.armor;
    const base_mr = c.st(r.g, r.me).?.mr;
    go(&r, 1, r.myPos(), 0.3);
    r.tick();
    const w_ar = c.st(r.g, r.me).?.armor;
    const h = c.hero(r.g, r.me).?;
    try expect(hasField(&r, 1) and w_ar >= base_ar + 49.9 and c.st(r.g, r.me).?.mr >= base_mr + 49.9 and damageMult(r.g, r.me, h, .magic) <= 0.80);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 800, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.1);
    try expect(damageMult(r.g, r.me, h, .magic) >= 0.50 and damageMult(r.g, r.me, h, .magic) < 0.70);
    const f0 = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    r.run(3.0);
    try expect(r.foeHp(r.foe) < f0 and r.hasBuff(r.foe, .stats) and c.st(r.g, r.me).?.armor < w_ar and hasStyleArea(&r, .sett_w));
}
test "leona E damages creeps and dashes + roots enemy hero" {
    var r = try c.Rig.init(.leona);
    defer r.deinit();
    prepLeona(&r, 7000);
    const creep = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6700, .y = 7000 }, .prev = .{ .x = 6700, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000 }, .buffs = c.comp.Buffs{} });
    r.tick();
    const f0 = r.foeHp(r.foe);
    const c0 = r.foeHp(creep);
    r.g.events.clearRetainingCapacity();
    go(&r, 2, r.foePos(), 0.12);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.72);
    r.stop();
    try expect(r.foeHp(creep) < c0 and r.foeHp(r.foe) < f0 and r.hasBuff(r.foe, .root) and r.myPos().dist(r.foePos()) < 200.0 and hasStyleArea(&r, .sett_e));
}
test "leona R delays 0.625s, stuns center, and slows 80% outer" {
    var r = try c.Rig.init(.leona);
    defer r.deinit();
    const outer = r.g.heroes[1][1];
    r.maxLevel(outer);
    r.g.teleport(outer, .{ .x = 7120, .y = 7000 });
    prepLeona(&r, 6900);
    const c0 = r.foeHp(r.foe);
    const o0 = r.foeHp(outer);
    r.g.events.clearRetainingCapacity();
    go(&r, 3, r.foePos(), 0.45);
    var fq = r.g.w.query(&.{.fx});
    try expect(r.foeHp(r.foe) >= c0 - 1.0 and hasField(&r, 3) and while (fq.next()) |row| {
        if (row.get(.fx).kind == .telegraph_ring and row.get(.fx).inner == K.r_in) break true;
    } else false);
    r.run(0.65);
    try expect(r.foeHp(r.foe) < c0 and r.foeHp(outer) < o0 and r.hasBuff(r.foe, .stun) and r.hasBuff(outer, .slow) and hasStyleArea(&r, .sett_r));
}

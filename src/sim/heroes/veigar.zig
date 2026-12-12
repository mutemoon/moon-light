const c = @import("common.zig");

const K = .{ .w_delay = @as(f32, 1.221), .w_rad = @as(f32, 240.0), .e_arm = @as(f32, 0.5), .e_rad = @as(f32, 411.0) };

pub const def: c.data.HeroDef = .{
    .name = "维迦",
    .title = "邪恶小法师",
    .role = "法师 · 爆发",
    .lore = "执着于暗影奥术的矮小大法师，将每一次命中化作无穷积累的邪恶法力。",
    .passive = .{ "现象级邪恶力量", "技能命中敌方英雄获得 1 层法强，参与击杀获得 5 层。" },
    .base = .{ .hp = 580, .mp = 490, .hp_regen = 1.3, .mp_regen = 1.6, .ad = 52, .armor = 18, .mr = 32, .attack_speed = 0.625, .ms = 340, .range = 550 },
    .per = .{ .hp = 108, .mp = 26, .hp_regen = 0.12, .mp_regen = 0.16, .ad = 2.7, .armor = 5.2, .mr = 1.3, .as_pct = 0.0224 },
    .projectile_speed = 1100,
    .visual_base = .mordekaiser,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .void_staff, .zhonyas, .liandrys },
    .abilities = .{
        .{ .name = "邪恶冲击", .desc = "发射邪恶能量，造成 80/120/160/200/240 (+50–70% AP) 魔法伤害；击杀单位额外获得层数。", .kind = .special, .style = .bolt_magic, .cd = 6.0, .cd_per = 0.5, .mana = 30, .dmg = 80, .dmg_per = 40, .ap = 0.50, .dtype = .magic, .range = 1050, .radius = 70.0, .speed = 2200.0, .pierce = true, .windup = 0.25, .recover = 0.15 },
        .{ .name = "黑暗物质", .desc = "1.221 秒后召唤黑暗物质坠落，造成 85/140/195/250/305 (+70–110% AP) 魔法伤害，冷却随层数减少。", .kind = .special, .style = .zone_magic, .cd = 8.0, .mana = 60, .dmg = 85, .dmg_per = 55, .ap = 0.70, .dtype = .magic, .range = 950, .radius = K.w_rad, .delay = K.w_delay, .windup = 0.25, .recover = 0.15 },
        .{ .name = "事件视界", .desc = "0.5 秒后形成持续 3 秒的 411 范围禁锢结界，触碰边缘的敌人被阻挡并眩晕 1.5–2.5 秒。", .kind = .special, .style = .wall_field, .cd = 20.0, .cd_per = 1.5, .mana = 70, .range = 725, .radius = K.e_rad, .cc = .stun, .cc_dur = 1.5, .windup = 0.25, .recover = 0.15 },
        .{ .name = "原始爆发", .desc = "向敌方英雄发射原始能量，造成 175/250/325 (+65–75% AP) 魔法伤害，对低生命敌人最高翻倍。", .kind = .special, .style = .ult_burst, .cd = 120.0, .cd_per = 30.0, .mana = 100, .dmg = 175, .dmg_per = 75, .ap = 0.65, .dtype = .magic, .range = 650, .speed = 1400.0, .windup = 0.25, .recover = 0.15 },
    },
};

fn getStacks(h: *const c.comp.Hero) u16 {
    const d = c.dynConst(h);
    return @as(u16, @intCast(d.u[0])) + @as(u16, @intCast(d.u[1])) * 100;
}
fn addStacks(h: *c.comp.Hero, amount: u16) void {
    const total = @min(10099, getStacks(h) + amount);
    c.dyn(h).u[0..2].* = .{ @intCast(total % 100), @intCast(total / 100) };
}
fn rankScale(rank: u8, base: f32, step: f32) f32 {
    return base + step * @as(f32, @floatFromInt(@max(1, rank) - 1));
}
fn wCooldown(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return 8.0 * c.std.math.pow(f32, 0.90, @floatFromInt(getStacks(h) / 50)) * 100.0 / (100.0 + st.haste);
}
fn clampCursor(origin: c.Vec2, cursor: c.Vec2, max_range: f32) c.Vec2 {
    const d = cursor.sub(origin);
    const len = d.len();
    return if (len <= max_range or len < 1e-5) cursor else origin.add(d.mul(max_range / len));
}
fn findUltTarget(g: *c.Game, src: c.Entity, cursor: c.Vec2, max_range: f32) c.Entity {
    const origin = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind != .hero or !g.aimable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(origin) - u.radius > max_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 3) ([3]f32{ 30, 60, 70 })[slot] + 5.0 * @as(f32, @floatFromInt(@max(1, h.rank[slot]) - 1)) else if (slot == 3) 100.0 else 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.ap += @floatFromInt(getStacks(h));
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot != 3 or !findUltTarget(g, e, cursor orelse c.posOf(g, e), def.abilities[3].range).isNone();
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or dealt <= 0) {
        c.dyn(h).u[2] = 0;
        return;
    }
    if (tu.kind == .hero) addStacks(h, 1);
    const dp = c.posOf(g, dst);
    const dr = c.radiusOf(g, dst);
    c.dyn(h).u[2] = @intFromBool(!for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(src) and f.dmg > 0 and f.tick_acc < c.dt * 1.5 and dp.dist(f.p) <= f.radius + dr + 5.0) break true;
    } else false);
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind == .hero or c.dynConst(kh).u[2] != 1) return;
    addStacks(kh, switch (victim_kind) {
        .siege, .blue_buff, .red_buff, .dragon, .baron => 2,
        else => 1,
    });
    c.dyn(kh).u[2] = 0;
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    if (c.hero(g, killer)) |kh| addStacks(kh, 5);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    const r = @as(f32, @floatFromInt(@max(1, ctx.spell.rank) - 1));
    switch (ctx.slot) {
        0 => _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 80.0 + 40.0 * r + rankScale(ctx.spell.rank, 0.50, 0.05) * ctx.stats.ap, 2200.0, ctx.spell.def.range, 70.0, true),
        1 => {
            const target_p = clampCursor(pos, ctx.cursor, ctx.spell.def.range);
            const dmg = 85.0 + 55.0 * r + rankScale(ctx.spell.rank, 0.70, 0.10) * ctx.stats.ap;
            _ = c.spawnZone(ctx.g, ctx.e, target_p, K.w_rad, K.w_delay + c.dt * 3.0, .{ .dmg = dmg, .dtype = .magic, .slot = 1, .no_vfx = true, .tag = 0 });
            ctx.g.fx(target_p, .{ .kind = .telegraph_ring, .dur = K.w_delay, .radius = K.w_rad, .team = team, .color = c.style.vfx_pal.violet });
            ctx.g.emit(.{ .area = .{ .p = target_p, .dir = 0, .radius = K.w_rad, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            const cd_val = wCooldown(ctx.h, ctx.stats);
            ctx.h.cd[1] = cd_val;
            ctx.h.cd_max[1] = @max(0.1, cd_val);
        },
        2 => {
            const center = clampCursor(pos, ctx.cursor, ctx.spell.def.range);
            _ = c.spawnZone(ctx.g, ctx.e, center, K.e_rad, K.e_arm + 3.0, .{ .dtype = .magic, .slot = 2, .no_vfx = true, .cc_dur = rankScale(ctx.spell.rank, 1.5, 0.25), .tag = 0 });
            ctx.g.fx(center, .{ .kind = .telegraph_ring, .dur = K.e_arm, .radius = K.e_rad, .inner = K.e_rad - 70.0, .team = team, .color = c.style.vfx_pal.violet });
            ctx.g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.e_rad, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        3 => {
            const tgt = findUltTarget(ctx.g, ctx.e, ctx.cursor, ctx.spell.def.range);
            if (tgt.isNone()) return;
            const base_dmg = 175.0 + 75.0 * r + rankScale(ctx.spell.rank, 0.65, 0.05) * ctx.stats.ap;
            const mult: f32 = if (c.hp(ctx.g, tgt)) |thp| 1.0 + @min(1.0, c.std.math.clamp((thp.max - thp.hp) / @max(1.0, thp.max), 0.0, 1.0) / (2.0 / 3.0)) else 1.0;
            _ = c.spawnHoming(ctx.g, ctx.e, tgt, ctx.spell.def, base_dmg * mult, .{ .start = pos, .speed = 1400.0, .dtype = .magic, .size = 45 });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d_dyn = c.dyn(h);
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d_dyn.u[3] == 0) {
            d_dyn.u[3] = 1;
            const q_def = &def.abilities[0];
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = q_def.range, .width = q_def.radius, .dir = dir.angle(), .to = pos.add(dir.mul(q_def.range)), .team = c.teamOf(g, e), .color = c.style.vfx_pal.violet });
        }
    } else d_dyn.u[3] = 0;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        if (f.slot == 1 and f.dmg > 0 and f.tag == 0) {
            if (f.dur - f.left >= K.w_delay) {
                f.tag = 2;
                f.tick_acc = 0;
                f.left = c.dt * 2.0;
                _ = c.circleHit(g, e, f.p, f.radius, &def.abilities[1], f.dmg, .{}, .{});
                g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[1], .src = e, .variant = 2 } });
            }
            continue;
        }
        if (f.dmg != 0 or f.cc_dur <= 0 or f.dur - f.left < K.e_arm) continue;
        if (f.tag == 0) {
            f.tag = 1;
            f.no_vfx = false;
            g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[2], .src = e, .variant = 2 } });
        }
        var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
        while (q.next()) |r| {
            const u = r.get(.unit);
            if (u.kind.structure() or !g.targetable(r.e, f.team) or c.kits.realmIsolated(g, e, r.e)) continue;
            const dist = r.get(.pos).p.dist(f.p);
            if (dist < f.radius - u.radius - 35.0 or dist > f.radius + u.radius + 35.0 or r.get(.buffs).has(.stun)) continue;
            var hero_bit: u16 = 0;
            if (u.kind == .hero) if (c.hero(g, r.e)) |eh| {
                hero_bit = @as(u16, 1) << @intCast(@min(eh.slot, 15));
                if ((f.intercepted & hero_bit) != 0) continue;
            };
            if (!c.applyCc(g, e, r.e, .stun, f.cc_dur, 0)) continue;
            if (c.mov(g, r.e)) |m| {
                c.movement.stop(m);
                m.dash_t = 0;
            }
            if (hero_bit != 0) {
                f.intercepted |= hero_bit;
                addStacks(h, 1);
            }
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => ctx.dist <= ctx.a.range * 0.90 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.15))),
        1 => ctx.dist <= ctx.a.range * 0.88 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.55))),
        2 => ctx.dist <= ctx.a.range + 150 and ctx.cast(ctx.tp),
        3 => ctx.dist <= ctx.a.range and ctx.ehp.hp < ctx.ehp.max * 0.65 and ctx.cast(ctx.tp),
        else => false,
    };
}

const t = c.std.testing;
fn rigVeigar(fx: f32) !c.Rig {
    var r = try c.Rig.init(.veigar);
    r.foeAt(fx, 7000);
    r.fullMp();
    return r;
}
fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
fn hasRing(r: *const c.Rig, rad: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    return while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == rad) break true;
    } else false;
}
test "veigar passive stacks Q baleful strike and W dark matter" {
    var r = try rigVeigar(6700);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const foe_hp = c.hp(r.g, r.foe).?;
    const before_hp = foe_hp.hp;
    go(&r, 0, 6700, 0.12);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.6);
    try t.expect(foe_hp.hp < before_hp and getStacks(h) >= 1);
    const stacks_w = getStacks(h);
    const hp_w = foe_hp.hp;
    go(&r, 1, 6700, 0.8);
    try t.expect(hasRing(&r, K.w_rad) and getStacks(h) == stacks_w);
    r.run(0.9);
    try t.expect(foe_hp.hp < hp_w and getStacks(h) > stacks_w);
    addStacks(h, 250);
    r.tick();
    const st = c.st(r.g, r.me).?.*;
    try t.expect(st.ap >= 250 and wCooldown(h, st) < 5.5);
}
test "veigar E event horizon stuns and R primordial burst executes" {
    var r = try rigVeigar(7111);
    defer r.deinit();
    go(&r, 2, 6700, 0.4);
    try t.expect(hasRing(&r, K.e_rad));
    r.run(0.55);
    try t.expect(r.hasBuff(r.foe, .stun));
    r.foeAt(6750, 7000);
    const foe_hp = c.hp(r.g, r.foe).?;
    foe_hp.hp = foe_hp.max * 0.25;
    const hp_r = foe_hp.hp;
    go(&r, 3, 6750, 0.9);
    try t.expect(foe_hp.hp < hp_r);
}

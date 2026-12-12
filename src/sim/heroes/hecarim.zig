const c = @import("common.zig");
pub const def: c.data.HeroDef = .{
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

fn rf(r: u8) f32 {
    return @floatFromInt(@max(@as(u8, 1), r) - 1);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    const ri: f32 = @floatFromInt(sp.rank -| 1);
    return if (sp.origin_slot == 0) 28.0 - 2.0 * ri else if (sp.origin_slot == 1) 50.0 + 5.0 * ri else sp.def.mana;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[0] > 0) {
        const res = 20.0 + 15.0 * rf(d.u[0]);
        s.armor += res;
        s.mr += res;
    }
    if (d.f[2] > 0) s.ms *= 1.0 + (0.25 + 0.10 * rf(d.u[1]));
    s.ad += @max(0.0, s.ms * (1.0 + d.f[4]) - c.data.hero(h.kind).base.ms) * 0.15;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[2] > 0;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[2] > 0) 125.0 else 0.0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[2] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (d.f[2] <= 0) return .{};
    const st = (c.st(g, e) orelse return .{}).*;
    return .{ .extra_phys = (30.0 + 30.0 * rf(d.u[1]) + 0.50 * st.ad) * c.std.math.clamp(d.f[3] / 600.0, 0.25, 1.0), .hit_style = .buff_haste, .vfx_slot = 2 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const d = c.dyn(c.hero(g, e) orelse return);
    if (d.f[2] <= 0) return;
    const ep = c.posOf(g, e);
    const tp = c.posOf(g, target);
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(ep, tp).angle(), .radius = 180.0, .a = &def.abilities[2], .src = e } });
    c.displaceUnit(g, target, ep, 100.0);
    d.f[2..4].* = .{ 0, 0 };
    d.u[4] = 0;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return c.dynConst(h).u[2] != 0 and (slot == 0 or slot == 2);
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 3 or !(if (c.buf(g, e)) |b| c.effect.blocksDash(b) else false);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, _: c.comp.DamageFlags) void {
    const d = c.dynConst(h);
    if (d.f[0] <= 0 or dealt <= 0 or tu.kind.structure() or c.posOf(g, src).dist(c.posOf(g, dst)) > 525.0 + tu.radius) return;
    _ = c.healUnit(g, src, src, dealt * (0.10 + 0.02 * rf(d.u[0])));
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    d.f[4] = 0;
    if (c.buf(g, e)) |b| for (b.list) |x| if (x.kind == .ms) {
        d.f[4] = @max(d.f[4], if (x.dur > 0) x.value * (x.time / x.dur) else x.value);
    };
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        d.f[1] += c.dt;
        if (d.f[1] >= 0.5) {
            d.f[1] -= 0.5;
            const st = (c.st(g, e) orelse return).*;
            const a = &def.abilities[1];
            const p = c.posOf(g, e);
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), p, 525.0, .{}).slice(), 0..) |dst, wi| {
                if (wi >= 4) break;
                _ = c.spawnHoming(g, e, e, a, 0, .{ .start = c.posOf(g, dst), .speed = 680.0, .dtype = .physical, .flags = .{ .basic = true }, .color = c.style.moon, .size = 20, .no_collide = true, .vfx_slot = 1 });
            }
            _ = c.circleHit(g, e, p, 525.0, a, (20.0 + 10.0 * rf(d.u[0]) + 0.20 * st.ad) * 0.5, .{}, .{});
        }
        if (d.f[0] <= 0) {
            d.f[0..2].* = .{ 0, 0 };
            g.fields.clearSlot(g, e, 1);
        }
    }
    if (d.f[2] > 0) {
        const p = c.posOf(g, e);
        if (d.u[4] != 0) d.f[3] += p.dist(d.pt[0]);
        d.pt[0] = p;
        d.u[4] = 1;
        if (c.tickWindow(&d.f[2])) {
            d.f[3] = 0;
            d.u[4] = 0;
        }
    }
    if (d.u[2] != 0) if (c.mov(g, e)) |m| if (m.dash_t <= 0) {
        d.u[2] = 0;
        _ = c.burstHit(g, e, c.posOf(g, e), 300.0, &def.abilities[3], 0, .{ .dir = if (c.pos(g, e)) |ps| ps.face else 0, .cc = .{ .kind = .fear, .dur = 0.75 + 0.25 * rf(d.u[3]) } });
    };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => if (c.burstHit(ctx.g, ctx.e, p, ctx.spell.def.radius, ctx.spell.def, ctx.dmg * (1.0 + 0.15 * @as(f32, @floatFromInt(d.stacks.count))), .{ .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0 }) > 0) {
            ctx.h.cd[ctx.slot] = @max(0.4, ctx.h.cd[ctx.slot] - 0.5 * @as(f32, @floatFromInt(d.stacks.add(4, 8.0))) * (100.0 / (100.0 + ctx.stats.haste)));
            ctx.h.cd_max[ctx.slot] = ctx.h.cd[ctx.slot];
        },
        1 => {
            d.f[0..2].* = .{ 5.0, 0.49 };
            d.u[0] = ctx.spell.rank;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, p, 525.0, 5.0, .{ .slot = 1, .follow_owner = true });
            ctx.g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = 525, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            d.f[2..4].* = .{ 4.0, 0 };
            d.u[1] = ctx.spell.rank;
            d.pt[0] = p;
            d.u[4] = 1;
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = @min(at.cd, 0);
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            const target_pt = p.add(dir.mul(c.std.math.clamp(p.dist(ctx.cursor), 250.0, ctx.spell.def.range)));
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = target_pt, .range = ctx.spell.def.range, .speed = 1200.0, .slot = 255, .wall_mode = .cross_if_landable })) {
                const m = c.mov(ctx.g, ctx.e).?;
                const end = p.add(m.dash_vel.mul(m.dash_t));
                const delta = end.sub(p);
                const team = c.teamOf(ctx.g, ctx.e);
                ctx.g.fx(p, .{ .kind = .telegraph_rect, .dur = m.dash_t, .radius = @max(delta.len(), 300.0), .width = 160.0, .dir = delta.angle(), .to = end, .team = team, .color = ctx.spell.def.color });
                ctx.g.fx(end, .{ .kind = .telegraph_ring, .dur = m.dash_t, .radius = 300.0, .team = team, .color = ctx.spell.def.color });
                c.addBuff(ctx.g, ctx.e, .{ .kind = .unstoppable, .time = m.dash_t + c.dt });
                _ = c.rectHit(ctx.g, ctx.e, p, delta.angle(), @max(delta.len(), 300.0), 160.0, ctx.spell.def, ctx.dmg, .{});
                d.u[2..4].* = .{ 1, ctx.spell.rank };
            } else {
                ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = 300, .a = ctx.spell.def, .src = ctx.e } });
                _ = c.rectHit(ctx.g, ctx.e, p, dir.angle(), 400.0, 160.0, ctx.spell.def, ctx.dmg, .{});
                _ = c.circleHit(ctx.g, ctx.e, p, 300.0, ctx.spell.def, 0, .{ .kind = .fear, .dur = 0.75 + 0.25 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) }, .{});
            }
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        2 => if (ctx.dist > ctx.st.range and ctx.dist < 1100.0) ctx.cast(ctx.tp) else false,
        3 => if (ctx.dist > 250.0 and ctx.dist < 950.0 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) ctx.cast(ctx.tp.add(ctx.vel.mul(0.2))) else false,
        1 => if (ctx.dist < 500.0) ctx.cast(ctx.p) else false,
        0 => c.aiSelf(ctx, 340.0),
        else => false,
    };
}
fn hasWZone(r: *const c.Rig, active: bool) bool {
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(r.me) and (if (active) f.left > 0 else f.follow_owner)) return true;
    return false;
}
fn go(r: *c.Rig, slot: u8, p: c.Vec2, dt: f32) void {
    r.cast(slot, p);
    r.run(dt);
}
fn prep(r: *c.Rig, fx: f32, fhp: *c.comp.Health) void {
    r.meAt(6400, 7000);
    r.foeAt(fx, 7000);
    r.fullMp();
    fhp.hp = fhp.max;
}

test "hecarim P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.hecarim);
    defer r.deinit();
    r.maxFoe();
    const ph = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    prep(&r, 7000, fhp);
    r.run(0.05);
    const base_ad = c.st(r.g, r.me).?.ad;
    const base_ms = c.st(r.g, r.me).?.ms;
    go(&r, 2, r.foePos(), 0.05);
    try expect(c.st(r.g, r.me).?.ms > base_ms * 1.5 and c.st(r.g, r.me).?.ad > base_ad + 25.0 and c.kits.ghost(ph) and c.kits.extraRange(ph) > 100.0);
    r.g.command(r.me, .{ .move = .{ .x = 6820, .y = 7000 } });
    r.run(0.6);
    const fpos0 = r.foePos();
    const fhp0 = fhp.hp;
    r.attack(r.foe);
    r.run(0.5);
    r.stop();
    r.run(0.25);
    try expect(fhp.hp < fhp0 - 100.0 and r.foePos().dist(fpos0) > 40.0 and !c.kits.ghost(ph));
    prep(&r, 6600, fhp);
    const hp_q0 = fhp.hp;
    go(&r, 0, r.myPos(), 0.05);
    const dmg1 = hp_q0 - fhp.hp;
    try expect(dmg1 > 50.0 and ph.kit.dyn.stacks.count == 1 and ph.cd[0] < 3.6);
    for (0..4) |_| {
        r.run(3.7);
        const before = fhp.hp;
        go(&r, 0, r.myPos(), 0.05);
        try expect(before - fhp.hp > dmg1);
    }
    try expect(ph.kit.dyn.stacks.count == 4);
    const st0 = c.st(r.g, r.me).?.*;
    php.hp = php.max * 0.5;
    const hp_p0 = php.hp;
    const hp_f0 = fhp.hp;
    go(&r, 1, r.myPos(), 0.05);
    const st1 = c.st(r.g, r.me).?.*;
    try expect(st1.armor >= st0.armor + 79.0 and st1.mr >= st0.mr + 79.0 and hasWZone(&r, false));
    go(&r, 0, r.myPos(), 1.2);
    try expect(fhp.hp < hp_f0 and php.hp > hp_p0);
    r.run(4.0);
    try expect(!hasWZone(&r, true));
    prep(&r, 7000, fhp);
    const hp_r = fhp.hp;
    go(&r, 3, .{ .x = 7050, .y = 7000 }, 0.15);
    try expect(r.hasFx(.telegraph_rect) and r.hasFx(.telegraph_ring));
    r.run(0.60);
    try expect(r.myPos().dist(.{ .x = 7050, .y = 7000 }) < 100.0 and fhp.hp < hp_r - 150.0 and r.hasBuff(r.foe, .fear));
}

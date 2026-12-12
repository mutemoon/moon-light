const c = @import("common.zig");
const K = .{ .mark_dur = @as(f32, 5.0), .q_dt = @as(f32, 0.06), .q_r = @as(f32, 220.0), .e_core = @as(f32, 80.0) };
pub const def: c.data.HeroDef = .{
    .name = "梅尔",
    .title = "流光映照",
    .role = "法师",
    .lore = "以曜金星辉编织光幕与法印的秘术法师，能反制来袭攻势并以叠加的辉印处决残敌。",
    .passive = .{ "炽辉叠印", "施放技能后最多积攒3层强化光矢，下次普攻附带追踪光矢。技能与光矢为敌人叠加「压迫」印记，累计印记伤害大于目标当前生命与护盾时立即处决。" },
    .base = .{ .hp = 570, .mp = 440, .hp_regen = 5.5, .mp_regen = 8.0, .ad = 52, .armor = 22, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 550 },
    .per = .{ .hp = 98, .mp = 40, .hp_regen = 0.6, .mp_regen = 0.8, .ad = 2.8, .armor = 4.2, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1500,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .void_staff, .zhonyas },
    .abilities = .{
        .{ .name = "璀璨齐射", .desc = "向目标区域连续倾泻6至8发耀光箭矢，造成魔法伤害并叠加多层压迫印记。", .kind = .special, .style = .zone_magic, .cd = 10, .cd_per = 1, .mana = 65, .dmg = 16, .dmg_per = 6, .ap = 0.10, .dtype = .magic, .range = 950, .radius = 220, .windup = 0.2, .recover = 0.1 },
        .{ .name = "曜金反制", .desc = "开启持续1秒的折射光环，将命中的敌方飞行道具以1.4倍威力反弹，并获得30%移速加成。", .kind = .special, .style = .buff_shield, .cd = 28, .cd_per = 2.5, .mana = 80, .range = 140, .radius = 140, .ms_pct = 0.30, .buff_dur = 1.0, .windup = 0, .recover = 0 },
        .{ .name = "烈阳缚印", .desc = "发射穿刺日炎光球，禁锢核心范围内的敌人，并对外部光环的敌人造成减速与魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 12, .cd_per = 0.5, .mana = 60, .dmg = 70, .dmg_per = 40, .ap = 0.65, .dtype = .magic, .range = 1050, .radius = 80, .speed = 1100, .pierce = true, .cc = .root, .cc_dur = 1.5, .windup = 0.25, .recover = 0.1 },
        .{ .name = "金晖蚀灭", .desc = "引爆全图所有带有压迫印记的敌人，消耗全部印记并依据层数造成高额魔法伤害。", .kind = .special, .style = .ult_burst, .cd = 110, .cd_per = 15, .mana = 100, .dmg = 120, .dmg_per = 75, .ap = 0.45, .dtype = .magic, .range = 20000, .radius = 20000, .windup = 0.25, .recover = 0.15 },
    },
};
fn fireQSalvo(g: *c.Game, e: c.Entity, center: c.Vec2, a: *const c.data.Ability, dmg: f32) void {
    _ = c.circleHit(g, e, center, K.q_r, a, dmg, .{}, .{});
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.q_r, .a = a, .src = e } });
}
fn clearMarkSlot(d: *c.kits.DynState, i: usize) void {
    d.ent[i] = .none;
    d.u[i] = 0;
    d.f[i] = 0;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    for (0..4) |i| if (d.f[i] > 0) {
        c.tickDown(&d.f[i], c.dt);
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) clearMarkSlot(d, i);
    };
    if (c.tickWindow(&d.f[4])) d.u[4] = 0;
    if (d.u[6] > 0 and c.tickWindow(&d.f[6])) {
        fireQSalvo(g, e, d.pt[0], &c.data.hero(h.kind).abilities[0], d.f[7]);
        d.u[6] -= 1;
        d.f[6] = if (d.u[6] > 0) K.q_dt else 0;
    }
    if (d.f[8] > 0) {
        c.tickDown(&d.f[8], c.dt);
        stepSolarSnareOuterRing(g, e, d.f[9]);
    }
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    const d = c.dyn(h);
    d.u[4] = @min(3, d.u[4] + 1);
    d.f[4] = 6.0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[4] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[4] == 0 or (c.unit(g, target) orelse return .{}).kind.structure()) return .{};
    const charges = d.u[4];
    d.u[4] = 0;
    d.f[4] = 0;
    const bolt_dmg = c.effect.levelLerp(h.level, 10.0, 25.0) + (if (c.st(g, e)) |s| s.* else def.base).ap * 0.08;
    for (0..charges) |i| {
        const fi: f32 = @floatFromInt(i);
        _ = c.spawnHoming(g, e, target, null, bolt_dmg, .{ .start = c.posOf(g, e).add(.{ .x = (fi - 1.0) * 18.0, .y = 0 }), .speed = 1650.0 + fi * 150.0, .dtype = .magic, .flags = .{ .ability = true }, .color = c.data.hero(h.kind).color, .size = 18 });
    }
    return .{ .hit_style = .bolt_magic };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0 or !tu.alive or tu.kind.structure() or flags.proc or (!flags.ability and !flags.basic)) return;
    if (flags.ability) addMark(g, h, dst, tu.kind);
    const stacks = markStacks(h, dst);
    if (stacks == 0) return;
    const dhp = c.hp(g, dst) orelse return;
    if (dhp.hp <= 0) return;
    const ss = if (c.st(g, src)) |s| s.* else def.base;
    if (dhp.hp + dhp.shield <= ((c.effect.levelLerp(h.level, 50.0, 120.0) + ss.ap * 0.25) + @as(f32, @floatFromInt(stacks -| 1)) * (c.effect.levelLerp(h.level, 10.0, 28.0) + ss.ap * 0.05)) * 100.0 / (100.0 + @max(0.0, c.statsOf(g, dst).mr * (1.0 - ss.magic_pen)))) {
        clearMark(h, dst);
        g.hit(.{ .src = src, .dst = dst, .amount = dhp.hp + dhp.shield + 5.0, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .ult_burst });
    }
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 3 or hasAnyMarkedTarget(g, e, h);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const center = pos.add(ctx.cursor.sub(pos).norm().mul(@min(ctx.cursor.sub(pos).len(), ctx.spell.def.range)));
            d.pt[0] = center;
            d.f[7] = ctx.dmg;
            fireQSalvo(ctx.g, ctx.e, center, ctx.spell.def, ctx.dmg);
            d.u[6] = (6 + (ctx.spell.rank -| 1) / 2) -| 1;
            d.f[6] = if (d.u[6] > 0) K.q_dt else 0;
        },
        1 => {
            _ = ctx.g.fields.spawnReflectField(ctx.e, c.teamOf(ctx.g, ctx.e), pos, 140.0, 1.0, 1.4);
            c.addMs(ctx.g, ctx.e, 0.30, 1.0, false);
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 140.0, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .dir = c.dirTo(pos, ctx.cursor), .width = K.e_core, .pierce = true, .size = 50 });
            d.f[8] = ctx.spell.def.range / ctx.spell.def.speed + 0.1;
            d.f[9] = ctx.dmg * 0.45;
        },
        3 => {
            const per_stack = 8.0 + 4.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + ctx.stats.ap * 0.04;
            for (c.effect.queryCircle(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), pos, 20000.0, .{}).slice()) |dst| detonateTarget(ctx.g, ctx.e, ctx.h, ctx.spell.def, dst, ctx.dmg, per_stack);
            for (0..4) |i| if (!d.ent[i].isNone()) detonateTarget(ctx.g, ctx.e, ctx.h, ctx.spell.def, d.ent[i], ctx.dmg, per_stack);
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        3 => if (hasAnyMarkedTarget(ctx.g, ctx.e, ctx.h)) blk: {
            var best: u8 = 0;
            for (0..4) |i| best = @max(best, c.dynConst(ctx.h).u[i]);
            break :blk if (best >= 4 or (best >= 2 and ctx.ehp.hp < ctx.ehp.max * 0.5)) ctx.cast(ctx.p) else false;
        } else false,
        1 => if (c.hp(ctx.g, ctx.e)) |my_hp| (ctx.dist <= 700 and (my_hp.hp < my_hp.max * 0.85 or hasIncomingProjectile(ctx.g, ctx.e, ctx.p)) and ctx.cast(ctx.p)) else false,
        2 => c.aiLead(ctx, ctx.a.range * 0.90, 0.2),
        0 => c.aiLead(ctx, ctx.a.range * 0.92, 0.15),
        else => false,
    };
}
fn stepSolarSnareOuterRing(g: *c.Game, e: c.Entity, outer_dmg: f32) void {
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e)) continue;
        const pa = proj.ability orelse continue;
        if (pa.style != .bolt_magic or pa.cc != .root) continue;
        for (c.effect.queryRing(g, e, c.teamOf(g, e), pr.get(.pos).p, K.e_core, 210.0, .{}).slice()) |dst| {
            const b = c.buf(g, dst) orelse continue;
            if (b.has(.root) or b.has(.slow)) continue;
            _ = c.applyCc(g, e, dst, .slow, 1.5, 0.35);
            if (outer_dmg > 0) g.hit(.{ .src = e, .dst = dst, .amount = outer_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = pa.style });
        }
    }
}
fn detonateTarget(g: *c.Game, e: c.Entity, h: *c.comp.Hero, a: *const c.data.Ability, dst: c.Entity, base_dmg: f32, per_stack: f32) void {
    const stacks = markStacks(h, dst);
    if (stacks == 0) return;
    clearMark(h, dst);
    if (g.aliveUnit(dst) == null or c.kits.realmIsolated(g, e, dst)) return;
    g.hit(.{ .src = e, .dst = dst, .amount = base_dmg + per_stack * @as(f32, @floatFromInt(stacks)), .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = a.style });
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 160.0, .a = a, .src = e } });
}
fn markStacks(h: *const c.comp.Hero, dst: c.Entity) u8 {
    const d = c.dynConst(h);
    for (0..4) |i| if (d.f[i] > 0 and d.ent[i].eql(dst)) return d.u[i];
    return 0;
}
fn clearMark(h: *c.comp.Hero, dst: c.Entity) void {
    const d = c.dyn(h);
    for (0..4) |i| if (d.ent[i].eql(dst)) clearMarkSlot(d, i);
}
fn addMark(g: *c.Game, h: *c.comp.Hero, dst: c.Entity, kind: c.data.UnitKind) void {
    const d = c.dyn(h);
    var free_slot: ?usize = null;
    for (0..4) |i| {
        if (d.f[i] > 0 and d.ent[i].eql(dst)) {
            d.u[i] +|= 1;
            d.f[i] = K.mark_dur;
            return;
        }
        if ((d.f[i] <= 0 or d.ent[i].isNone() or g.aliveUnit(d.ent[i]) == null) and free_slot == null) free_slot = i;
    }
    const evict: ?usize = free_slot orelse blk: {
        var best: ?usize = null;
        var best_score: f32 = c.std.math.floatMax(f32);
        for (0..4) |i| {
            const is_hero = if (c.unit(g, d.ent[i])) |u| u.kind == .hero else false;
            if (is_hero and kind != .hero) continue;
            const score = (if (is_hero) @as(f32, 1000.0) else 0.0) + @as(f32, @floatFromInt(d.u[i])) * 10.0 + d.f[i];
            if (score < best_score) {
                best_score = score;
                best = i;
            }
        }
        break :blk best;
    };
    if (evict) |idx| {
        d.ent[idx] = dst;
        d.u[idx] = 1;
        d.f[idx] = K.mark_dur;
    }
}
fn hasAnyMarkedTarget(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    for (0..4) |i| if (d.f[i] > 0 and d.u[i] > 0 and g.aliveUnit(d.ent[i]) != null and !c.kits.realmIsolated(g, e, d.ent[i])) return true;
    return false;
}
fn hasIncomingProjectile(g: *c.Game, e: c.Entity, pos: c.Vec2) bool {
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |r| if (r.get(.proj).team != c.teamOf(g, e) and r.get(.proj).reflectable and r.get(.pos).p.dist(pos) <= 450) return true;
    return false;
}
test "mel kit" {
    var r = try c.Rig.init(.mel);
    defer r.deinit();
    const p0 = r.myPos();
    const at = p0.add(.{ .x = 420, .y = 0 });
    r.foeAt(at.x, at.y);
    for ([_]struct { s: u8, p: c.Vec2, dt: f32 }{ .{ .s = 2, .p = at, .dt = 0.4 }, .{ .s = 0, .p = at, .dt = 0.6 }, .{ .s = 1, .p = p0, .dt = 0.2 } }) |x| {
        r.cast(x.s, x.p);
        r.run(x.dt);
    }
    try c.std.testing.expect(c.dynConst(c.hero(r.g, r.me).?).u[4] > 0);
    r.cast(3, p0);
    r.run(0.4);
}

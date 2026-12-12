const c = @import("common.zig");

const K = .{ .curse = @as(u8, 51), .w_tag = @as(u8, 53), .w_r = @as(f32, 350), .e_r = @as(f32, 350) };

pub const def: c.data.HeroDef = .{
    .name = "阿木木",
    .title = "殇之木乃伊",
    .role = "坦克 / 先手",
    .lore = "孤独徘徊的古老木乃伊，以绷带先手开团，并用悲伤与诅咒撕裂敌阵。",
    .passive = .{ "诅咒之触", "普攻与绷带射击会诅咒敌人 3 秒（绝望可刷新）；诅咒目标受到即将到来的魔法伤害的 10% 额外真实伤害（减免前）。" },
    .base = .{ .hp = 685, .mp = 285, .hp_regen = 1.8, .mp_regen = 1.48, .ad = 57, .armor = 33, .mr = 32, .attack_speed = 0.736, .ms = 335, .range = 125 },
    .per = .{ .hp = 97.38, .mp = 41.4, .hp_regen = 0.176, .mp_regen = 0.114, .ad = 3.93, .armor = 4.14, .mr = 2.13, .as_pct = 0.0218 },
    .projectile_speed = 0,
    .visual_base = .darius,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .steelcaps, .sunfire_aegis, .liandrys, .unending_despair, .jaksho, .thornmail },
    .abilities = .{
        .{ .name = "绷带射击", .desc = "最多储存 2 层充能。投掷绷带对首个命中的敌人造成 70/95/120/145/170 (+85% 法强) 魔法伤害、眩晕 1 秒、显形并拉向目标。", .kind = .special, .style = .bolt_magic, .cd = 16.0, .cd_per = 1.0, .mana = 50, .dmg = 70, .dmg_per = 25, .ap = 0.85, .dtype = .magic, .range = 1100, .radius = 80, .speed = 1800, .cc = .stun, .cc_dur = 1.0, .windup = 0.25, .recover = 0.10 },
        .{ .name = "绝望之念", .desc = "切换：每秒消耗 8 法力，每 0.5 秒对 350 范围内敌人造成目标最大生命值百分比 (+0.25%/100 AP) 魔法伤害并刷新诅咒。", .kind = .special, .style = .zone_magic, .cd = 1.0, .mana = 8, .dtype = .magic, .range = K.w_r, .radius = K.w_r, .windup = 0, .recover = 0 },
        .{ .name = "悲伤木乃伊", .desc = "被动：减少物理伤害 5/7/9/11/13 (+3% 额外护甲)(+3% 额外魔抗)（上限 50%），被普攻命中减 0.75 秒冷却。主动：造成 65/95/125/155/185 (+50% AP) 魔法伤害。", .kind = .special, .style = .arc_slash, .cd = 9.0, .cd_per = 1.0, .mana = 35, .dmg = 65, .dmg_per = 30, .ap = 0.50, .dtype = .magic, .range = K.e_r, .radius = K.e_r, .windup = 0.25, .recover = 0.15 },
        .{ .name = "木乃伊之咒", .desc = "诅咒并束缚周围敌人，造成 200/300/400 (+80% 法强) 魔法伤害并眩晕 1.5 秒。", .kind = .special, .style = .ult_control, .cd = 150.0, .cd_per = 25.0, .mana = 100, .dmg = 200, .dmg_per = 100, .ap = 0.80, .dtype = .magic, .range = 550, .radius = 550, .cc = .stun, .cc_dur = 1.5, .windup = 0.25, .recover = 0.15 },
    },
};

fn isCursed(g: *const c.Game, src: c.Entity, dst: c.Entity) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.tag == K.curse and f.owner.eql(src) and f.target.eql(dst) and f.left > 0) return true;
    return false;
}
fn setCurse(g: *c.Game, src: c.Entity, dst: c.Entity, dur: f32, spawn_new: bool) void {
    if (spawn_new and (g.aliveUnit(dst) orelse return).kind.structure()) return;
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.tag == K.curse and f.owner.eql(src) and f.target.eql(dst)) {
        f.left = @max(f.left, dur);
        if (spawn_new) f.dur = @max(f.dur, dur);
        return;
    };
    if (!spawn_new) return;
    if (c.spawnZone(g, src, c.posOf(g, dst), 40, dur, .{ .tag = K.curse, .no_vfx = true })) |f| f.target = dst;
}
fn dealMagicWithCurse(g: *c.Game, src: c.Entity, dst: c.Entity, dmg: f32, style: c.data.Style, flags: c.comp.DamageFlags) void {
    if (dmg <= 0) return;
    g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .magic, .flags = flags, .style = style });
    if (isCursed(g, src, dst)) g.hit(.{ .src = src, .dst = dst, .amount = dmg * 0.10, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = style });
}
fn toggleWOff(g: *c.Game, owner: c.Entity, d: *c.kits.DynState) void {
    d.u[0] = 0;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(owner) and f.tag == K.w_tag) f.* = .{};
    }
}
fn tickDespair(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) void {
    const rank = @max(1, h.rank[1]);
    const st = c.st(g, e) orelse return;
    const self_pos = c.posOf(g, e);
    const pct = 0.006 + 0.0015 * @as(f32, @floatFromInt(rank - 1)) + 0.000025 * st.ap;
    const flat = 5.0 + 2.0 * @as(f32, @floatFromInt(rank - 1));
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), self_pos, K.w_r, .{}).slice()) |dst| {
        const dhp = c.hp(g, dst) orelse continue;
        setCurse(g, e, dst, 3.0, false);
        dealMagicWithCurse(g, e, dst, flat + dhp.max * pct, def.abilities[1].style, .{ .ability = true, .proc = true });
    }
    g.emit(.{ .area = .{ .p = self_pos, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = K.w_r, .a = &def.abilities[1], .src = e } });
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot < 4 and h.spell.overrides[slot].active) return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
    return switch (slot) {
        0 => 50.0,
        1 => if (c.dynConst(h).u[0] != 0) 0.0 else 8.0,
        2 => 35.0,
        3 => 100.0 + 50.0 * @as(f32, @floatFromInt(@max(1, h.rank[3]) - 1)),
        else => 0,
    };
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 1;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    setCurse(g, e, target, 3.0, true);
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, dtype: c.data.DamageType) void {
    if (h.rank[2] == 0 or dtype != .physical or dealt <= 0) return;
    const hp = c.hp(g, e) orelse return;
    if (c.st(g, e)) |st| {
        const lv_add = @as(f32, @floatFromInt(@max(1, h.level) - 1));
        const refund = @min(5.0 + 2.0 * @as(f32, @floatFromInt(h.rank[2] - 1)) + 0.03 * @max(0.0, st.armor - (def.base.armor + def.per.armor * lv_add)) + 0.03 * @max(0.0, st.mr - (def.base.mr + def.per.mr * lv_add)), dealt * 0.50);
        if (g.aliveUnit(e) != null and refund > 0) hp.hp = @min(hp.max, hp.hp + refund);
    }
    if (h.cd[2] > 0) if (c.atk(g, hp.last_src)) |sat| if (sat.target.eql(e)) {
        h.cd[2] = @max(0.0, h.cd[2] - 0.75);
    };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc) return;
    const d = c.dyn(h);
    if (d.u[3] != 0 or d.u[1] == 0) return;
    setCurse(g, src, dst, 3.0, true);
    if (d.f[0] > 0) g.hit(.{ .src = src, .dst = dst, .amount = d.f[0] * 0.10, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = def.abilities[0].style });
    if (c.unit(g, dst)) |du| du.reveal = @max(du.reveal, 2.0);
    if (c.dashUnit(g, src, .{ .cursor = c.posOf(g, dst), .range = 1250.0, .speed = 2200.0, .wall_mode = .cross_if_landable })) if (c.mov(g, src)) |m| if (m.dash_t > 0) {
        g.fields.clearSlot(g, src, 0);
        if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), 1500.0, m.dash_t + 0.05, 0, .magic)) |idx| {
            g.fields.list[idx].slot = 0;
            g.fields.list[idx].resolve_pull = false;
        }
        d.u[4] = 1;
    };
    d.u[1] = 0;
    d.f[0] = 0;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const team = c.teamOf(ctx.g, ctx.e);
    const self_pos = c.posOf(ctx.g, ctx.e);
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &def.abilities[0], ctx.dmg, .{ .speed = 1800, .range = 1100, .width = 80, .pierce = false, .color = c.data.hero(.amumu).color });
            d.u[1] = 1;
            d.f[0] = ctx.dmg;
        },
        1 => {
            if (d.u[0] == 0) {
                toggleWOff(ctx.g, ctx.e, d);
                d.u[0] = 1;
                _ = c.spawnZone(ctx.g, ctx.e, self_pos, K.w_r, 0.5, .{ .tag = K.w_tag, .slot = 1 });
                tickDespair(ctx.g, ctx.e, ctx.h);
            } else toggleWOff(ctx.g, ctx.e, d);
        },
        2 => {
            d.u[3] = 2;
            for (c.effect.queryCircle(ctx.g, ctx.e, team, self_pos, K.e_r, .{}).slice()) |dst| dealMagicWithCurse(ctx.g, ctx.e, dst, ctx.dmg, def.abilities[2].style, .{ .ability = true });
            ctx.g.emit(.{ .area = .{ .p = self_pos, .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0, .radius = K.e_r, .a = &def.abilities[2], .src = ctx.e } });
        },
        3 => {
            d.u[3] = 2;
            for (c.effect.queryCircle(ctx.g, ctx.e, team, self_pos, 550, .{}).slice()) |dst| {
                setCurse(ctx.g, ctx.e, dst, 3.0, true);
                dealMagicWithCurse(ctx.g, ctx.e, dst, ctx.dmg, def.abilities[3].style, .{ .ability = true });
                _ = c.applyCc(ctx.g, ctx.e, dst, .stun, 1.5, 0);
            }
            ctx.g.emit(.{ .area = .{ .p = self_pos, .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0, .radius = 550, .a = &def.abilities[3], .src = ctx.e } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[3] > 0) d.u[3] -= 1;
    c.castTelegraph(g, e, h, 0, &d.u[2], .{ .range = 1100, .width = 80, .origin_offset = c.radiusOf(g, e), .color = def.color });
    c.castTelegraph(g, e, h, 3, &d.u[2], .{ .kind = .telegraph_ring, .radius = 550, .inner = 550 * 0.62, .color = def.color });
    if (h.rank[0] > 0) {
        const recharge = @max(0.1, (16.0 - @as(f32, @floatFromInt(h.rank[0] - 1))) * 100.0 / (100.0 + (if (c.st(g, e)) |st| st.haste else 0)));
        if (h.spell.charges[0].max != 2) c.spellbook.initCharges(h, 0, 2, recharge, 2) else h.spell.charges[0].recharge = recharge;
    }
    if (d.u[1] != 0 and !blk: {
        var qp = g.w.query(&.{.proj});
        while (qp.next()) |r| if (r.get(.proj).src.eql(e) and r.get(.proj).ability == &def.abilities[0]) break :blk true;
        break :blk false;
    }) {
        d.u[1] = 0;
        d.f[0] = 0;
    }
    if (d.u[4] != 0) {
        if (!(if (c.mov(g, e)) |m| m.dash_t > 0 else false)) {
            d.u[4] = 0;
            g.fields.clearSlot(g, e, 0);
        } else for (&g.fields.list) |*f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 0) {
            f.p = c.posOf(g, e);
            break;
        };
    }
    if (d.u[0] != 0) {
        if (g.aliveUnit(e) == null or h.rank[1] == 0 or h.mp < 8.0 * c.dt) {
            if (h.mp < 8.0 * c.dt) h.mp = 0;
            toggleWOff(g, e, d);
        } else {
            h.mp -= 8.0 * c.dt;
            var found = false;
            for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == K.w_tag) {
                found = true;
                f.p = c.posOf(g, e);
                f.slot = 1;
                if (f.left <= c.dt * 1.5) {
                    f.left = 0.5;
                    f.dur = 0.5;
                    tickDespair(g, e, h);
                }
                break;
            };
            if (!found) _ = c.spawnZone(g, e, c.posOf(g, e), K.w_r, 0.5, .{ .tag = K.w_tag, .slot = 1 });
        }
    }
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == K.curse) {
        if (g.aliveUnit(f.target) == null) f.* = .{} else f.p = c.posOf(g, f.target);
    };
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const w_on = c.dynConst(ctx.h).u[0] != 0;
    return switch (ctx.slot) {
        0 => ctx.dist > 150.0 and ctx.h.spell.charges[0].charges > 0 and c.aiLead(ctx, 1050.0, 0.2),
        3 => (ctx.ehp.hp < ctx.ehp.max * 0.85 or ctx.dist <= 400.0) and c.aiSelf(ctx, 520.0),
        1 => ((!w_on and ctx.dist <= K.w_r and ctx.h.mp >= 40.0) or (w_on and ctx.dist > K.w_r + 100.0)) and ctx.cast(ctx.p),
        2 => c.aiSelf(ctx, K.e_r - 10.0),
        else => false,
    };
}

fn setupAmumuTest(foe_x: f32) !c.Rig {
    var r = try c.Rig.init(.amumu);
    r.maxFoe();
    r.foeAt(foe_x, 7000);
    r.run(0.05);
    r.fullMp();
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = c.st(r.g, r.foe).?.hp;
    fhp.max = fhp.hp;
    return r;
}
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn hasField(r: *const c.Rig, kind: c.field.Kind, slot: u8, tag: u8) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.owner.eql(r.me) and f.slot == slot and (tag == 0 or f.tag == tag) and (kind != .tether or !f.resolve_pull) and (tag != K.curse or f.no_vfx)) return true;
    return false;
}

test "amumu Q two charges, pull + stun + reveal + curse, and W toggle mana shutoff" {
    var r = try setupAmumuTest(6900);
    defer r.deinit();
    const t = c.std.testing;
    const h = c.hero(r.g, r.me).?;
    const foe_hp = c.hp(r.g, r.foe).?;
    try t.expectEqual(@as(u8, 2), h.spell.charges[0].charges);
    const start_dist = r.myPos().dist(r.foePos());
    r.cast(0, .{ .x = 6900, .y = 7000 });
    r.tick();
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.55);
    try t.expect(hasField(&r, .tether, 0, 0));
    r.run(0.45);
    try t.expect(hasField(&r, .ground_zone, 255, K.curse) and h.spell.charges[0].charges == 1 and r.myPos().dist(r.foePos()) < start_dist * 0.5 and isCursed(r.g, r.me, r.foe) and !hasField(&r, .tether, 0, 0) and foe_hp.hp < foe_hp.max);
    h.mp = 12.0;
    castRun(&r, 1, .{ .x = 6400, .y = 7000 }, 0.1);
    try t.expect(c.dynConst(h).u[0] != 0 and hasField(&r, .ground_zone, 1, K.w_tag));
    r.run(1.5);
    try t.expectEqual(@as(u8, 0), c.dynConst(h).u[0]);
}
test "amumu E flat physical reduction, basic-attack CDR, and R AoE CC" {
    var r = try setupAmumuTest(6550);
    defer r.deinit();
    const t = c.std.testing;
    const h = c.hero(r.g, r.me).?;
    const foe_hp = c.hp(r.g, r.foe).?;
    castRun(&r, 2, .{ .x = 6550, .y = 7000 }, 0.45);
    try t.expect(foe_hp.hp < foe_hp.max);
    const e_cd_before = h.cd[2];
    r.g.command(r.foe, .{ .attack = r.me });
    r.run(1.3);
    r.g.command(r.foe, .stop);
    try t.expect(h.cd[2] < e_cd_before - 1.6);
    const hp_before_r = foe_hp.hp;
    r.cast(3, .{ .x = 6400, .y = 7000 });
    r.tick();
    try t.expect(r.hasFx(.telegraph_ring));
    r.run(0.45);
    try t.expect(r.hasBuff(r.foe, .stun) and !r.hasBuff(r.foe, .knockup) and foe_hp.hp < hp_before_r);
}
test "amumu passive +10% true damage and E vs static creep dummy" {
    var r = try c.Rig.init(.amumu);
    defer r.deinit();
    const t = c.std.testing;
    const h = c.hero(r.g, r.me).?;
    const dummy = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6520, .y = 7000 }, .prev = .{ .x = 6520, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000, .mr = 0 }, .buffs = c.comp.Buffs{} });
    r.tick();
    r.run(0.05);
    r.fullMp();
    castRun(&r, 2, .{ .x = 6520, .y = 7000 }, 0.45);
    const dhp = c.hp(r.g, dummy).?;
    const dmg_uncursed = 2000.0 - dhp.hp;
    try t.expect(dmg_uncursed > 180.0 and dmg_uncursed < 190.0);
    dhp.hp = 2000.0;
    h.cd[2] = 0;
    r.attack(dummy);
    r.run(0.8);
    r.stop();
    try t.expect(isCursed(r.g, r.me, dummy));
    castRun(&r, 2, .{ .x = 6520, .y = 7000 }, 0.45);
    try t.expect(2000.0 - dhp.hp > dmg_uncursed + 15.0);
}

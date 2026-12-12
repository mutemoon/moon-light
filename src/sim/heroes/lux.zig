const c = @import("common.zig");

const K = .{ .tag = @as(f32, 7101.0), .q_w = @as(f32, 70.0), .w_w = @as(f32, 110.0), .e_r = @as(f32, 310.0), .e_dur = @as(f32, 5.0), .r_hw = @as(f32, 100.0), .r_delay = @as(f32, 0.95) };

pub const def: c.data.HeroDef = .{
    .name = "拉克丝",
    .title = "光芒四射",
    .role = "法师 / 辅助",
    .lore = "以光束缚、棱光屏障与透光奇点掌控战局，并在远距离以终极闪光收割。",
    .passive = .{ "照明", "技能命中的敌人被光芒标记6秒；普攻与终极闪光可引爆标记造成额外魔法伤害。" },
    .base = .{ .hp = 580, .mp = 480, .hp_regen = 5.5, .mp_regen = 8.0, .ad = 54, .armor = 21, .mr = 30, .attack_speed = 0.669, .ms = 330, .range = 550 },
    .per = .{ .hp = 99, .mp = 23.5, .hp_regen = 0.55, .mp_regen = 0.8, .ad = 3.3, .armor = 4.7, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1600,
    .visual_base = .aatrox,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{ .name = "光之束缚", .desc = "发射光球，禁锢前两名命中的敌人2秒并造成魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 10, .mana = 50, .dmg = 80, .dmg_per = 40, .ap = 0.75, .dtype = .magic, .range = 1300, .radius = 70, .speed = 1200, .pierce = true, .windup = 0.25, .recover = 0.15, .cc = .root, .cc_dur = 2.0 },
        .{ .name = "曲光屏障", .desc = "掷出魔杖往返飞行，为拉克丝与沿途友军提供最多叠加两次的护盾。", .kind = .special, .style = .buff_shield, .cd = 12, .cd_per = 0.5, .mana = 60, .ap = 0.40, .dtype = .magic, .range = 1175, .radius = 110, .speed = 2400, .windup = 0.25, .recover = 0.15, .shield = 40, .shield_per = 15, .buff_dur = 2.5 },
        .{ .name = "透光奇点", .desc = "创造持续最多5秒的减速光域，再次施放或到期时引爆造成范围魔法伤害。", .kind = .special, .style = .zone_magic, .cd = 10, .cd_per = 0.5, .mana = 70, .dmg = 65, .dmg_per = 50, .ap = 0.80, .dtype = .magic, .range = 1100, .radius = 310, .windup = 0.25, .recover = 0.15, .cc = .slow, .cc_amt = 0.25, .cc_dur = 1.0 },
        .{ .name = "最终闪光", .desc = "短暂蓄力后向远方发射巨大光束，造成高额魔法伤害、暴露目标1.5秒并引爆且重新施加照明。", .kind = .special, .style = .ult_burst, .cd = 60, .cd_per = 10, .mana = 100, .dmg = 300, .dmg_per = 100, .ap = 1.20, .dtype = .magic, .range = 3400, .radius = 100, .windup = 0, .recover = 0 },
    },
};
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    return ([4]f32{ 50, 60, 70, 100 })[slot] + ([4]f32{ 0, 5, 10, 0 })[slot] * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[slot]) - 1));
}
fn illumDmg(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return c.effect.levelLerp(h.level, 20.0, 190.0) + 0.30 * st.ap;
}
fn markIllumination(g: *c.Game, src: c.Entity, dst: c.Entity) void {
    const tu = c.unit(g, dst) orelse return;
    if (!tu.alive or tu.kind.structure()) return;
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == K.tag) {
        x.time = 6.0;
        return;
    };
    b.add(.{ .kind = .stats, .value = K.tag, .time = 6.0, .src = src });
}
fn consumeIllumination(g: *c.Game, src: c.Entity, dst: c.Entity) bool {
    const b = c.buf(g, dst) orelse return false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == K.tag and x.time > 0) {
        x.* = .{};
        b.settle();
        return true;
    };
    return false;
}
fn detonateE(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[2] > 0) {
        const fidx: usize = d.u[2] - 1;
        if (fidx < g.fields.list.len and g.fields.list[fidx].kind == .ground_zone and g.fields.list[fidx].owner.eql(e)) g.fields.list[fidx] = .{};
        d.u[2] = 0;
    }
    _ = c.burstHit(g, e, d.pt[0], K.e_r, &c.data.hero(h.kind).abilities[2], d.f[1], .{ .cc = .{ .kind = .slow, .dur = 1.0, .amt = d.f[2] } });
    d.recast.reset();
    d.f[1..4].* = .{ 0, 0, 0 };
}
fn detonateR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const a = &c.data.hero(h.kind).abilities[3];
    d.u[3] = 0;
    d.f[5] = 0;
    g.emit(.{ .area = .{ .p = d.pt[1], .dir = d.f[4], .radius = a.range, .a = a, .src = e } });
    for (c.effect.queryRect(g, e, c.teamOf(g, e), d.pt[1], d.f[4], a.range, K.r_hw, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        if (c.unit(g, dst)) |du| du.reveal = @max(du.reveal, 1.5);
        const had_mark = consumeIllumination(g, e, dst);
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[6], .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        if (had_mark) g.hit(.{ .src = e, .dst = dst, .amount = d.f[7], .dtype = .magic, .flags = .{ .proc = true }, .style = a.style });
    }
}
fn shieldAlliesOnSegment(g: *c.Game, e: c.Entity, h: *c.comp.Hero, from: c.Vec2, to: c.Vec2, amt: f32) void {
    const wa = &c.data.hero(h.kind).abilities[1];
    const d = c.dyn(h);
    for (g.heroes[c.teamOf(g, e)], 0..) |ally, idx| {
        const bit: u8 = @as(u8, 1) << @intCast(idx);
        const au = if ((d.u[1] & bit) == 0) g.aliveUnit(ally) else null;
        if (au == null or c.kits.realmIsolated(g, e, ally)) continue;
        const ap = c.posOf(g, ally);
        if (c.Vec2.segDist(ap, from, to) <= K.w_w + au.?.radius) {
            d.u[1] |= bit;
            c.shieldUnit(g, ally, amt, 2.5);
            g.emit(.{ .area = .{ .p = ap, .dir = 0, .radius = K.w_w, .a = wa, .src = e } });
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.spell.origin_slot) {
        0 => {
            const proj = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .dir = dir, .width = K.q_w, .pierce = true, .size = 44 });
            if (ctx.g.w.get(proj, .proj)) |p| p.nhits = @intCast(p.hits.len - 2);
            d.ent[0] = proj;
        },
        1 => {
            const sh = 40.0 + 15.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), ctx.h.rank[1]) - 1)) + 0.40 * ctx.stats.ap;
            d.u[0..2].* = .{ 0, @as(u8, 1) << @as(u3, @intCast(@min(ctx.h.slot, 7))) };
            d.f[0] = sh;
            c.shieldUnit(ctx.g, ctx.e, sh, 2.5);
            const proj = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = pos, .dir = dir, .width = K.w_w, .dtype = .magic, .return_dtype = .true_damage, .flags = .{ .proc = true }, .pierce = true, .size = 40 });
            if (ctx.g.w.get(proj, .proj)) |p| p.nhits = @intCast(p.hits.len);
            d.ent[1] = proj;
        },
        2 => {
            const center = pos.add(dir.mul(@min(pos.dist(ctx.cursor), ctx.spell.def.range)));
            const slow_amt: f32 = 0.25 + 0.05 * @as(f32, @floatFromInt(@max(@as(u8, 1), ctx.spell.rank) - 1));
            const team = c.teamOf(ctx.g, ctx.e);
            d.pt[0] = center;
            d.f[1..4].* = .{ ctx.dmg, slow_amt, 0.0 };
            d.recast.arm(ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats), K.e_dur, 2);
            d.u[2] = if (ctx.g.fields.spawnGroundZone(ctx.e, team, center, K.e_r, K.e_dur, 0, 0, .magic)) |fidx| @intCast(fidx + 1) else 0;
            _ = c.circleHit(ctx.g, ctx.e, center, K.e_r, ctx.spell.def, 0, .{ .kind = .slow, .dur = 0.35, .amt = slow_amt }, .{});
            ctx.g.fx(center, .{ .kind = .telegraph_ring, .dur = 0.35, .radius = K.e_r, .team = team, .color = ctx.spell.def.color });
        },
        3 => {
            const angle = dir.angle();
            if (c.pos(ctx.g, ctx.e)) |pcomp| pcomp.face = angle;
            if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
            ctx.h.cast_lock = K.r_delay + 0.20;
            d.u[3] = 1;
            d.pt[1] = pos;
            d.f[4..8].* = .{ angle, K.r_delay, ctx.dmg, illumDmg(ctx.h, ctx.stats) };
            ctx.g.fx(pos, .{ .kind = .telegraph_rect, .dur = K.r_delay, .radius = ctx.spell.def.range, .width = K.r_hw, .dir = angle, .to = pos.add(dir.mul(ctx.spell.def.range)), .team = c.teamOf(ctx.g, ctx.e), .color = ctx.spell.def.color });
        },
        else => {},
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 2 or !c.dynConst(h).recast.active()) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    detonateE(g, e, h);
    return true;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (!d.ent[0].isNone()) {
        const qp = g.w.get(d.ent[0], .proj);
        if (qp == null or qp.?.nhits >= qp.?.hits.len) {
            if (qp != null) g.w.kill(d.ent[0]);
            d.ent[0] = .none;
        }
    }
    const w_proj = d.ent[1];
    if (!w_proj.isNone()) {
        if (g.w.get(w_proj, .proj)) |p| {
            if (!p.src.eql(e) or p.team != c.teamOf(g, e)) {
                d.ent[1] = .none;
            } else {
                const wpos = c.pos(g, w_proj).?;
                if (p.mode == .boomerang_back) {
                    p.nhits = @intCast(p.hits.len);
                    if (d.u[0] == 0) d.u[0..2].* = .{ 1, 0 };
                }
                if (wpos.p.dist(wpos.prev) >= 0.5) shieldAlliesOnSegment(g, e, h, wpos.prev, wpos.p, d.f[0]) else if (p.mode == .boomerang_out) d.ent[1] = .none;
                if (p.mode == .boomerang_back and wpos.p.dist(c.posOf(g, e)) <= 45.0) {
                    const self_bit: u8 = @as(u8, 1) << @as(u3, @intCast(@min(h.slot, 7)));
                    if ((d.u[1] & self_bit) == 0) {
                        d.u[1] |= self_bit;
                        c.shieldUnit(g, e, d.f[0], 2.5);
                        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = K.w_w, .a = &c.data.hero(h.kind).abilities[1], .src = e } });
                    }
                    d.ent[1] = .none;
                }
            }
        } else d.ent[1] = .none;
    }
    if (d.recast.active()) {
        d.f[3] += c.dt;
        if (d.f[3] >= 0.2) {
            d.f[3] -= 0.2;
            _ = c.circleHit(g, e, d.pt[0], K.e_r, &def.abilities[2], 0, .{ .kind = .slow, .dur = 0.35, .amt = d.f[2] }, .{});
        }
        if (d.recast.tick(c.dt) != null) detonateE(g, e, h);
    }
    if (d.u[3] == 1) {
        if (g.aliveUnit(e) == null) {
            d.u[3] = 0;
            d.f[5] = 0;
        } else if (c.tickWindow(&d.f[5])) detonateR(g, e, h);
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure()) return;
    if (flags.basic) {
        if (consumeIllumination(g, src, dst)) g.hit(.{ .src = src, .dst = dst, .amount = illumDmg(h, c.st(g, src).?.*), .dtype = .magic, .flags = .{ .proc = true }, .style = c.data.hero(h.kind).abilities[3].style });
    } else if (flags.ability) markIllumination(g, src, dst);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot == 2 and c.dynConst(ctx.h).recast.active()) return c.aiCast(ctx, 1e9, if (ctx.tp.dist(c.dynConst(ctx.h).pt[0]) <= K.e_r * 0.95) c.dynConst(ctx.h).pt[0] else return false);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, ctx.a.range * 0.9, 0.25),
        1 => if (ctx.dist <= 950 and (my_hp.hp < my_hp.max * 0.85 or ctx.ehp.hp > 0)) ctx.cast(ctx.tp) else false,
        2 => c.aiLead(ctx, ctx.a.range * 0.95, 0.2),
        3 => if (ctx.dist <= ctx.a.range * 0.9 and (ctx.ehp.hp < ctx.ehp.max * 0.7 or ctx.dist > 600)) ctx.cast(ctx.tp.add(ctx.vel.mul(0.15))) else false,
        else => false,
    };
}
fn luxRig(fx: ?f32) !c.Rig {
    var r = try c.Rig.init(.lux);
    r.maxFoe();
    if (fx) |x| r.foeAt(x, 7000);
    return r;
}
test "lux Q roots up to 2 targets and applies Illumination" {
    var r = try luxRig(6800);
    defer r.deinit();
    const m1 = r.g.spawnMinion(.melee, 1, 1, .{ .x = 6600, .y = 7000 }, false);
    const m2 = r.g.spawnMinion(.ranged, 1, 1, .{ .x = 7100, .y = 7000 }, false);
    r.tick();
    const hp_foe_0 = r.foeHp(r.foe);
    const hp_m2_0 = r.foeHp(m2);
    r.cast(0, .{ .x = 7200, .y = 7000 });
    r.run(1.1);
    try c.std.testing.expect(r.hasBuff(m1, .root) and r.hasBuff(r.foe, .root) and r.foeHp(r.foe) < hp_foe_0 and !r.hasBuff(m2, .root) and r.foeHp(m2) == hp_m2_0);
}
test "lux P Illumination detonates on basic attack and R reapplies mark" {
    var r = try luxRig(6750);
    defer r.deinit();
    r.cast(0, .{ .x = 6750, .y = 7000 });
    r.run(0.7);
    const hp_after_q = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.6);
    try c.std.testing.expect(hp_after_q - r.foeHp(r.foe) > 150.0);
    c.hero(r.g, r.me).?.cd[0] = 0;
    r.foeAt(8400, 7000);
    markIllumination(r.g, r.me, r.foe);
    const hp_before_r = r.foeHp(r.foe);
    r.cast(3, .{ .x = 8400, .y = 7000 });
    r.run(0.5);
    try c.std.testing.expect(c.dynConst(c.hero(r.g, r.me).?).u[3] == 1 and r.foeHp(r.foe) >= hp_before_r);
    r.run(0.65);
    try c.std.testing.expect(hp_before_r - r.foeHp(r.foe) > 400.0 and consumeIllumination(r.g, r.me, r.foe));
}
test "lux W shields Lux and ally twice out and back" {
    var r = try luxRig(null);
    defer r.deinit();
    r.g.teleport(r.ally, .{ .x = 6900, .y = 7000 });
    r.tick();
    r.cast(1, .{ .x = 7400, .y = 7000 });
    r.run(0.55);
    const sh_out = c.hp(r.g, r.ally).?.shield;
    try c.std.testing.expect(sh_out >= 95.0);
    r.run(0.85);
    try c.std.testing.expect(c.hp(r.g, r.ally).?.shield > sh_out * 1.8 and c.hp(r.g, r.me).?.shield > sh_out * 1.8);
}
test "lux E slows in zone and E2 intercept detonates" {
    var r = try luxRig(6900);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    r.cast(2, .{ .x = 6900, .y = 7000 });
    r.run(0.5);
    try c.std.testing.expect(r.hasBuff(r.foe, .slow) and r.foeHp(r.foe) == hp0);
    r.cast(2, .{ .x = 6900, .y = 7000 });
    r.run(0.1);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 - 150.0);
}

const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 825), .q_spd = @as(f32, 1500), .w_r = @as(f32, 1000), .aura_r = @as(f32, 400), .r_r = @as(f32, 1000), .r_spd = @as(f32, 2400), .r_w = @as(f32, 140), .max_accel = @as(u8, 60) };

pub const def: c.data.HeroDef = .{
    .name = "娑娜",
    .title = "琴弦乐师",
    .role = "辅助 · 法师",
    .lore = "以三段旋律与能量和弦协奏，持续提供群体增益、治疗护盾与强力团控。",
    .passive = .{ "能量和弦", "技能命中敌人或保护队友可叠加节奏（每层 +0.5 急速，满 60 层改为缩减 R 冷却 1.5 秒）；施法 3 次后强化下次普攻，依据最近技能附加高额伤害、减伤或减速。" },
    .base = .{ .hp = 550, .mp = 340, .hp_regen = 5.5, .mp_regen = 11.5, .ad = 49, .armor = 26, .mr = 30, .attack_speed = 0.644, .ms = 325, .range = 550 },
    .per = .{ .hp = 91, .mp = 45, .hp_regen = 0.55, .mp_regen = 0.4, .ad = 3.0, .armor = 4.2, .mr = 1.3, .as_pct = 0.023 },
    .projectile_speed = 1500,
    .abilities = .{
        .{ .name = "勇气", .desc = "向最近 2 名可见敌人发射音符造成 50/85/120/155/190 (+40% 法强) 魔法伤害，旋律强化光环内友军下次普攻。", .kind = .special, .style = .bolt_magic, .cd = 8, .mana = 50, .dmg = 50, .dmg_per = 35, .ap = 0.40, .dtype = .magic, .range = K.q_r, .radius = K.aura_r, .speed = K.q_spd, .windup = 0, .recover = 0 },
        .{ .name = "坚毅", .desc = "治疗自身与伤势最重友军 30/45/60/75/90 (+30% 法强) 生命，旋律为光环内友军提供 25/45/65/85/105 (+25% 法强) 护盾。", .kind = .special, .style = .buff_shield, .cd = 10, .mana = 80, .range = K.w_r, .radius = K.aura_r, .shield = 25, .shield_per = 20, .buff_dur = 1.5, .windup = 0, .recover = 0 },
        .{ .name = "加速", .desc = "获得 20% (+2%/100 法强) 移速持续 7 秒（受伤提前结束），旋律为周围友军提供 10/12/14/16/18% (+2%/100 法强) 移速。", .kind = .special, .style = .buff_haste, .cd = 14, .mana = 65, .range = K.aura_r, .radius = K.aura_r, .buff_dur = 7, .windup = 0, .recover = 0 },
        .{ .name = "狂舞之乐", .desc = "朝目标方向奏出强音造成 150/250/350 (+50% 法强) 魔法伤害并眩晕命中敌人 1.5 秒。", .kind = .special, .style = .ult_control, .cd = 140, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 0.50, .dtype = .magic, .range = K.r_r, .radius = K.r_w, .speed = K.r_spd, .pierce = true, .cc = .stun, .cc_amt = 1.0, .cc_dur = 1.5, .windup = 0.25, .recover = 0.15 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .rabadons, .zhonyas, .spirit_visage },
};

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.haste += @as(f32, @floatFromInt(@min(K.max_accel, c.dynConst(h).u[0]))) * 0.5;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 2) ([2]f32{ 50, 80 })[slot] + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[slot], 5))) else if (slot == 2) 65 else if (slot == 3) 100 else 0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[1] >= 3;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d, const st = .{ c.dynConst(h), c.statsOf(g, e) };
    var bonus: f32 = 0;
    if (c.buf(g, e)) |b| for (b.list) |x| if (x.kind == .whet and x.time > 0) {
        bonus += x.value;
        break;
    };
    if (d.u[1] >= 3) bonus += if (d.u[2] == 0) c.effect.levelLerp(h.level, 30.0, 405.0) + 0.30 * st.ap else c.effect.levelLerp(h.level, 20.0, 240.0) + 0.20 * st.ap;
    return .{ .magic_bonus = bonus };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (c.buf(g, e)) |b| b.remove(.whet);
    const d = c.dyn(h);
    if (d.u[1] < 3) return;
    const chord = d.u[2];
    d.u[1] = 0;
    if (g.aliveUnit(target) == null) return;
    if (chord == 1) {
        if (c.buf(g, target)) |tb| {
            for (&tb.list) |*x| {
                if (x.kind == .stats and x.src.eql(e)) x.* = .{};
            }
            tb.settle();
            const tst = c.statsOf(g, target);
            tb.add(.{ .kind = .stats, .time = 3.0, .src = e, .stats = .{ .ad = -tst.ad * 0.25, .ap = -tst.ap * 0.25 } });
        }
    } else if (chord == 2) _ = c.applyCc(g, e, target, .slow, 2.0, 0.50);
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt > 0 and c.dyn(h).u[3] != 0) {
        c.dyn(h).u[3] = 0;
        if (c.buf(g, e)) |b| b.remove(.ms);
    }
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt > 0 and flags.ability and !flags.proc and tu.kind == .hero) grantAccelerando(h);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[3] != 0 and !(if (c.buf(g, e)) |b| b.has(.ms) else true)) d.u[3] = 0;
    if (!d.ent[1].isNone()) {
        const cur_p: ?c.Vec2 = if (g.w.get(d.ent[1], .proj) != null and c.pos(g, d.ent[1]) != null) c.posOf(g, d.ent[1]) else null;
        for (&g.fields.list) |*fld| if (fld.kind == .ground_zone and fld.owner.eql(e) and fld.slot == 3) {
            fld.p2 = cur_p orelse if (fld.p2.dist(d.pt[0]) >= K.r_r - 60.0) d.pt[0].add(d.pt[1].mul(K.r_r)) else fld.p2;
            break;
        };
        if (cur_p == null) d.ent[1] = .none;
    }
    if (c.tickWindow(&d.f[0])) {
        const healed_ally = d.ent[0];
        d.ent[0] = .none;
        if (g.aliveUnit(healed_ally) != null) g.emit(.{ .area = .{ .p = c.posOf(g, healed_ally), .dir = 0, .radius = 90, .a = &def.abilities[1], .src = e } });
    }
    for (g.heroes[c.teamOf(g, e)]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const ab = c.buf(g, ally) orelse continue;
        if (!ab.has(.empower)) continue;
        const at = c.atk(g, ally) orelse continue;
        if (at.anim < 0.90 or g.aliveUnit(at.target) == null) continue;
        var bonus: f32 = 0;
        for (&ab.list) |*x| if (x.kind == .empower and x.src.eql(e) and x.time > 0) {
            bonus = x.value;
            x.* = .{};
            break;
        };
        ab.settle();
        if (bonus > 0) g.hit(.{ .src = ally, .dst = at.target, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true } });
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    const d, const p, const team = .{ c.dyn(ctx.h), c.posOf(ctx.g, ctx.e), c.teamOf(ctx.g, ctx.e) };
    if (d.u[1] < 3) d.u[1] += 1;
    if (ctx.slot < 3) d.u[2] = ctx.slot;
    switch (ctx.slot) {
        0 => {
            const dmg = 50.0 + 35.0 * @as(f32, @floatFromInt(rank - 1)) + 0.40 * ctx.stats.ap;
            var chosen: [2]c.Entity = .{ .none, .none };
            var chosen_d: [2]f32 = .{ c.std.math.floatMax(f32), c.std.math.floatMax(f32) };
            scanQTargets(ctx.g, team, p, &chosen, &chosen_d, true);
            if (chosen[1].isNone()) scanQTargets(ctx.g, team, p, &chosen, &chosen_d, false);
            for (chosen, 0..) |tgt, bi| {
                if (tgt.isNone()) continue;
                _ = c.spawnHoming(ctx.g, ctx.e, tgt, null, dmg, .{ .speed = K.q_spd, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .size = 20, .vfx_slot = 0, .hit_style = def.abilities[0].style, .curve = if (bi == 0) -140.0 else 140.0, .color = def.abilities[0].color });
                if (c.unit(ctx.g, tgt)) |tu| if (tu.kind == .hero) grantAccelerando(ctx.h);
            }
            const melody_bonus = 10.0 + 5.0 * @as(f32, @floatFromInt(rank - 1)) + 0.20 * ctx.stats.ap;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .whet, .value = melody_bonus, .time = 5.0, .src = ctx.e });
            for (ctx.g.heroes[team]) |ally| {
                if (ally.eql(ctx.e) or ctx.g.aliveUnit(ally) == null or c.posOf(ctx.g, ally).dist(p) > K.aura_r) continue;
                c.addBuff(ctx.g, ally, .{ .kind = .empower, .value = melody_bonus, .time = 5.0, .src = ctx.e });
            }
        },
        1 => {
            const heal_amt = 30.0 + 15.0 * @as(f32, @floatFromInt(rank - 1)) + 0.30 * ctx.stats.ap;
            const shield_amt = 25.0 + 20.0 * @as(f32, @floatFromInt(rank - 1)) + 0.25 * ctx.stats.ap;
            _ = c.healUnit(ctx.g, ctx.e, ctx.e, heal_amt);
            const best_ally = injuredAlly(ctx.g, ctx.e, team, p, 2.0);
            var got_accel = false;
            if (!best_ally.isNone()) {
                if (c.healUnit(ctx.g, ctx.e, best_ally, heal_amt) > 0) got_accel = true;
                const heal_speed: f32 = 1350;
                _ = c.spawnHoming(ctx.g, ctx.e, best_ally, null, 0, .{ .speed = heal_speed, .dtype = .magic, .flags = .{}, .size = 20, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 1, .curve = 140.0, .color = def.abilities[1].color });
                d.ent[0], d.f[0] = .{ best_ally, @max(c.dt, c.posOf(ctx.g, best_ally).dist(p) / heal_speed) };
            }
            applySonaShield(ctx.g, ctx.e, ctx.e, shield_amt, 1.5);
            for (ctx.g.heroes[team]) |ally| {
                if (ally.eql(ctx.e) or ctx.g.aliveUnit(ally) == null or c.posOf(ctx.g, ally).dist(p) > K.aura_r) continue;
                applySonaShield(ctx.g, ctx.e, ally, shield_amt, 1.5);
                got_accel = true;
            }
            if (got_accel) grantAccelerando(ctx.h);
        },
        2 => {
            const ally_ms = 0.10 + 0.02 * @as(f32, @floatFromInt(rank - 1)) + 0.02 * (ctx.stats.ap / 100.0);
            if (c.buf(ctx.g, ctx.e)) |b| {
                b.add(.{ .kind = .ms, .value = 0.20 + 0.02 * (ctx.stats.ap / 100.0), .time = 7.0, .src = ctx.e });
                d.u[3] = 1;
            }
            for (ctx.g.heroes[team]) |ally| {
                if (ally.eql(ctx.e) or ctx.g.aliveUnit(ally) == null or c.posOf(ctx.g, ally).dist(p) > K.aura_r) continue;
                c.addBuff(ctx.g, ally, .{ .kind = .ms, .value = ally_ms, .time = 3.0, .src = ctx.e });
                ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, ally), .dir = 0, .radius = 90, .a = &def.abilities[2], .src = ctx.e } });
            }
        },
        3 => {
            const u = c.unit(ctx.g, ctx.e) orelse return;
            const dir = c.dirTo(p, ctx.cursor);
            const start = p.add(dir.mul(u.radius));
            const r_proj = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &def.abilities[3], ctx.dmg, .{ .start = start, .dir = dir, .speed = K.r_spd, .range = K.r_r, .width = K.r_w, .dtype = .magic, .pierce = true, .vfx_slot = 3, .hit_style = def.abilities[3].style, .color = def.abilities[3].color });
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            if (c.spawnZone(ctx.g, ctx.e, start, K.r_w, 0.95, .{ .slot = 3 })) |f| {
                f.shape, f.p2, f.half_width, f.dir = .{ .segment, start.add(dir.mul(40.0)), K.r_w, dir.angle() };
                d.ent[1] = r_proj;
                d.pt[0..2].* = .{ start, dir };
            }
        },
        else => {},
    }
    if (ctx.slot < 3) {
        for (0..3) |s| ctx.g.fields.clearSlot(ctx.g, ctx.e, @intCast(s));
        _ = c.spawnZone(ctx.g, ctx.e, p, K.aura_r, 3.0, .{ .slot = ctx.slot, .follow_owner = true });
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => c.aiLead(ctx, K.r_r * 0.85, 0.15),
        0 => c.aiTarget(ctx, K.q_r * 0.95),
        1 => if (my_hp.hp < my_hp.max * 0.85 or !injuredAlly(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), ctx.p, 0.85).isNone()) c.aiSelf(ctx, K.q_r + 250) else false,
        2 => c.aiBand(ctx, 450, K.q_r + 250, ctx.p),
        else => false,
    };
}
fn grantAccelerando(h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] < K.max_accel) d.u[0] += 1 else c.tickDown(&h.cd[3], 1.5);
}
fn injuredAlly(g: *c.Game, e: c.Entity, team: u8, p: c.Vec2, cap: f32) c.Entity {
    var best: c.Entity, var best_ratio: f32 = .{ .none, cap };
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null or c.posOf(g, ally).dist(p) > K.w_r) continue;
        const hp = c.hp(g, ally) orelse continue;
        const ratio = hp.hp / @max(1.0, hp.max);
        if (ratio < best_ratio) {
            best_ratio, best = .{ ratio, ally };
        }
    }
    return best;
}
fn applySonaShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    c.shieldUnit(g, dst, amount, dur);
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) bx.src = src;
    }
}
fn scanQTargets(g: *c.Game, team: u8, p: c.Vec2, chosen: *[2]c.Entity, chosen_d: *[2]f32, heroes: bool) void {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const match = if (heroes) u.kind == .hero else (u.kind != .hero and !u.kind.structure() and !r.e.eql(chosen[0]));
        if (!match or !g.aimable(r.e, team)) continue;
        const d = r.get(.pos).p.dist(p) - u.radius;
        if (d > K.q_r) continue;
        if (d < chosen_d[0]) {
            chosen[1], chosen_d[1], chosen[0], chosen_d[0] = .{ chosen[0], chosen_d[0], r.e, d };
        } else if (d < chosen_d[1]) chosen[1], chosen_d[1] = .{ r.e, d };
    }
}
fn sonaRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.sona);
    c.hero(r.g, r.me).?.mp = 9999;
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}
fn hasAura(r: *const c.Rig, slot: u8) bool {
    for (r.g.fields.list) |fld| if (fld.kind == .ground_zone and fld.owner.eql(r.me) and fld.slot == slot and fld.follow_owner) return true;
    return false;
}
fn hasBuffFrom(r: *const c.Rig, dst: c.Entity, kind: c.comp.BuffKind) bool {
    for (c.buf(r.g, dst).?.list) |bx| if (bx.kind == kind and bx.src.eql(r.me)) return true;
    return false;
}

test "sona Q dual bolts, Accelerando haste, and Power Chord Staccato" {
    var r = try sonaRig(6850);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    const dummy = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6800, .y = 7100 }, .prev = .{ .x = 6800, .y = 7100 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 40 }, .health = c.comp.Health{ .hp = 1000, .max = 1000 }, .stats = c.data.Stats{ .hp = 1000 }, .buffs = c.comp.Buffs{} });
    r.tick();
    const foe_before, const dummy_before, const haste_before = .{ r.foeHp(r.foe), r.foeHp(dummy), c.st(r.g, r.me).?.haste };
    r.cast(0, .{ .x = 6850, .y = 7000 });
    r.run(0.2);
    const saw_q_aura = hasAura(&r, 0);
    r.run(0.5);
    try expect(saw_q_aura and r.foeHp(r.foe) < foe_before and r.foeHp(dummy) < dummy_before and c.dynConst(h).u[0] == 1 and c.dynConst(h).u[1] == 1 and c.st(r.g, r.me).?.haste > haste_before);
    r.cast(2, r.myPos());
    r.run(0.4);
    h.cd[0] = 0;
    r.cast(0, .{ .x = 6850, .y = 7000 });
    r.run(0.5);
    try expect(c.dynConst(h).u[1] == 3 and empoweredAttack(h));
    const before_pc = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.8);
    r.stop();
    try expect(r.foeHp(r.foe) < before_pc and c.dynConst(h).u[1] == 0);
}
test "sona W heals most injured ally, E breaks on damage, R stuns and refunds when Accelerando full" {
    var r = try sonaRig(6900);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    r.g.teleport(r.ally, .{ .x = 6550, .y = 7000 });
    r.tick();
    const ahp = c.hp(r.g, r.ally).?;
    ahp.hp = ahp.max * 0.4;
    const ally_before = ahp.hp;
    r.cast(1, r.myPos());
    r.run(0.4);
    try expect(ahp.hp > ally_before and ahp.shield > 0 and hasBuffFrom(&r, r.ally, .shield));
    r.cast(2, r.myPos());
    r.run(0.4);
    try expect(r.hasBuff(r.me, .ms) and hasAura(&r, 2) and !hasAura(&r, 1));
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 200, .dtype = .magic, .flags = .{ .ability = true } });
    r.run(0.1);
    try expect(!r.hasBuff(r.me, .ms));
    c.dyn(h).u[0] = 60;
    r.cast(3, r.foePos());
    r.run(0.8);
    try expect(r.hasBuff(r.foe, .stun) and h.cd[3] < 99.0 and hasBuffFrom(&r, r.foe, .stun));
}

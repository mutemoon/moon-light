const c = @import("common.zig");
const K = .{ .q_spd = @as(f32, 1350), .q_r = @as(f32, 1000), .q_w = @as(f32, 75), .q_kb = @as(f32, 300), .q_up = @as(f32, 0.35), .q_bdist = @as(f32, 240), .q_bdur = @as(f32, 0.78), .q_barc = @as(f32, 2.8), .q_exp = @as(f32, 270), .q_slow = @as(f32, 0.40), .q_sdur = @as(f32, 1.5), .w_r = @as(f32, 650), .w_zr = @as(f32, 350), .w_dur = @as(f32, 6.0), .w_dt = @as(f32, 1.0), .w_spd = @as(f32, 420), .w_rng = @as(f32, 100), .e_r = @as(f32, 650), .e_dur = @as(f32, 2.5), .e_lock = @as(f32, 0.50), .r_r = @as(f32, 700), .r_dur = @as(f32, 3.0), .r_wu = @as(f32, 0.45), .p_ap = @as(f32, 0.15), .p_dur = @as(f32, 5.0), .p_max = @as(u8, 3) };
const cc_kinds = [_]c.comp.BuffKind{ .slow, .root, .grounded, .silence, .disarm, .blind, .stun, .knockup, .fear, .charm, .taunt, .suppress, .polymorph };
pub const def: c.data.HeroDef = .{
    .name = "米利奥",
    .title = "温煦之焰",
    .role = "辅助",
    .lore = "以温和之焰守护同伴、击退强敌的远程软辅。",
    .passive = .{ "火焰同行", "普攻与技能命中敌人或增益友军会赋予火焰之力，使普攻与技能附带额外 15% AP 魔法伤害。" },
    .base = .{ .hp = 560, .mp = 380, .hp_regen = 5.0, .mp_regen = 11.5, .ad = 48, .armor = 26, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 550 },
    .per = .{ .hp = 88, .mp = 45, .hp_regen = 0.55, .mp_regen = 0.45, .ad = 3.0, .armor = 4.2, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1500,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons },
    .abilities = .{
        .{ .name = "超级巨焰", .desc = "踢出大火球击退首个命中的敌人 300 码并打断其施法，随后火球弹跳向前方落地爆炸，造成范围魔法伤害与 40% 减速。", .kind = .special, .style = .bolt_magic, .cd = 12, .cd_per = 1, .mana = 80, .dmg = 70, .dmg_per = 45, .ap = 0.50, .dtype = .magic, .range = K.q_r, .radius = K.q_w, .speed = K.q_spd, .pierce = false, .explode = K.q_exp, .push = K.q_kb, .cc = .knockup, .cc_dur = K.q_up, .windup = 0.25, .recover = 0.15 },
        .{ .name = "温暖篝火", .desc = "召唤随行篝火领域，持续治疗范围内友军并提升 100 攻击距离与火焰强化；再次施放可引导篝火跟随指定友军。", .kind = .special, .style = .zone_magic, .cd = 28, .cd_per = 2, .mana = 90, .range = K.w_r, .radius = K.w_zr, .buff_dur = K.w_dur, .windup = 0.25, .recover = 0.10 },
        .{ .name = "加油！", .desc = "最多储存 2 层充能。为一名友军（或自己）提供护盾、移速加成与火焰强化，持续 2.5 秒。", .kind = .special, .style = .buff_shield, .cd = 17, .cd_per = 1, .mana = 50, .range = K.e_r, .shield = 60, .shield_per = 30, .ap = 0.30, .buff_dur = K.e_dur, .windup = 0.12, .recover = 0.08 },
        .{ .name = "生生不息", .desc = "蓄力后释放温暖烈焰净化 700 范围内所有友军的控制效果，并为其提供治疗、护盾与火焰强化。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 20, .mana = 100, .range = K.r_r, .radius = K.r_r, .shield = 200, .shield_per = 100, .ap = 0.80, .buff_dur = K.r_dur, .windup = K.r_wu, .recover = 0.15 },
    },
};
fn pickAlly(g: *c.Game, src: c.Entity, range: f32, cursor: ?c.Vec2) c.Entity {
    const team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var best: c.Entity = src;
    var best_score: f32 = if (cursor) |cur| my_pos.dist(cur) else 2.0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const p = r.get(.pos).p;
        if (!u.alive or u.team != team or u.kind != .hero or c.kits.realmIsolated(g, src, r.e) or p.dist(my_pos) > range + u.radius) continue;
        const score = if (cursor) |cur| p.dist(cur) else r.get(.health).hp / @max(1.0, r.get(.health).max);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn grantTrackedShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    c.shieldUnit(g, dst, amount, dur);
    if (c.buf(g, dst)) |b| for (&b.list) |*x| if (x.kind == .shield and x.src.isNone()) {
        x.src = src;
    };
}
fn grantEmpower(g: *c.Game, src: c.Entity, dst: c.Entity, stacks: u8, dur: f32) void {
    c.addBuff(g, dst, .{ .kind = .empower, .value = @floatFromInt(stacks), .time = dur, .src = src });
}
fn findSlotField(g: *c.Game, owner: c.Entity, kind: c.field.Kind, slot: u8) ?*c.field.Field {
    for (&g.fields.list) |*f| if (f.kind == kind and f.left > 0 and f.owner.eql(owner) and f.slot == slot) return f;
    return null;
}
fn pulseCampfire(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2, variant: u8) void {
    const my_team = c.teamOf(g, e);
    const ap: f32 = if (c.st(g, e)) |st| st.ap else 0;
    const heal_amt = 14.0 + 4.0 * @as(f32, @floatFromInt(c.rankIdx(@max(h.rank[1], 1), 5))) + 0.08 * ap;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero or c.kits.realmIsolated(g, e, r.e) or r.get(.pos).p.dist(center) > K.w_zr + u.radius) continue;
        _ = c.healUnit(g, e, r.e, heal_amt);
        grantEmpower(g, e, r.e, 1, 1.5);
        if (c.buf(g, r.e)) |b| {
            for (&b.list) |*x| if (x.kind == .stats and x.src.eql(e) and x.stats.range > 0) {
                x.* = .{};
            };
            b.settle();
            b.add(.{ .kind = .stats, .time = 1.2, .stats = .{ .range = K.w_rng }, .src = e });
        }
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.w_zr, .a = &def.abilities[1], .src = e, .variant = variant } });
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 2 and h.spell.charges[2].max >= 2) {
        h.cd[2] = if (h.spell.charges[2].charges > 0) @min(h.cd[2], K.e_lock) else h.spell.charges[2].timer;
    } else if (slot == 3) g.fx(c.posOf(g, e), .{ .kind = .telegraph_ring, .dur = K.r_wu, .radius = K.r_r, .team = c.teamOf(g, e), .color = c.style.gold });
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 1) return false;
    const zone_f = findSlotField(g, e, .ground_zone, 1) orelse return false;
    const new_ally = pickAlly(g, e, K.w_r * 1.5, cursor);
    zone_f.target = new_ally;
    c.dyn(h).ent[0] = new_ally;
    if (findSlotField(g, e, .tether, 1)) |tf| tf.target = new_ally;
    g.emit(.{ .area = .{ .p = if (!new_ally.isNone()) c.posOf(g, new_ally) else zone_f.p, .dir = 0, .radius = K.w_zr, .a = &def.abilities[1], .src = e, .variant = 1 } });
    return true;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (h.rank[2] > 0) {
        const recharge = @max(0.1, (17.0 - @as(f32, @floatFromInt(h.rank[2] - 1))) * 100.0 / (100.0 + if (c.st(g, e)) |st| st.haste else 0));
        if (h.spell.charges[2].max != 2) c.spellbook.initCharges(h, 2, 2, recharge, 2) else h.spell.charges[2].recharge = recharge;
    }
    if (d.u[2] != 0 and (d.ent[1].isNone() or g.w.get(d.ent[1], .proj) == null)) {
        d.u[2] = 0;
        d.ent[1] = .none;
    }
    if (c.tickWindow(&d.f[0])) {
        _ = c.circleHit(g, e, d.pt[0], K.q_exp, &def.abilities[0], d.f[1], .{ .kind = .slow, .dur = K.q_sdur, .amt = K.q_slow }, .{});
        g.emit(.{ .area = .{ .p = d.pt[0], .dir = d.f[2], .radius = K.q_exp, .a = &def.abilities[0], .src = e, .variant = 0 } });
    }
    if (findSlotField(g, e, .ground_zone, 1)) |zf| {
        if (!zf.target.isNone() and g.aliveUnit(zf.target) != null) {
            const tp = c.posOf(g, zf.target);
            const delta = tp.sub(zf.p);
            const dist = delta.len();
            const step = K.w_spd * c.dt;
            if (dist > 1.0) zf.p = if (dist <= step) tp else zf.p.add(delta.mul(step / dist));
            if (findSlotField(g, e, .tether, 1)) |tf| {
                tf.p = zf.p;
                tf.target = zf.target;
            }
        } else if (findSlotField(g, e, .tether, 1)) |tf| {
            tf.* = .{};
        }
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.f[3] += K.w_dt;
            pulseCampfire(g, e, h, zf.p, 0);
        }
    } else {
        if (findSlotField(g, e, .tether, 1)) |tf| tf.* = .{};
        d.ent[0] = .none;
        d.f[3] = 0;
    }
    if (d.u[0] > 0) if (c.buf(g, e)) |b| if (!b.has(.empower)) {
        d.u[0] = 0;
    };
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[0] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (c.dynConst(h).u[0] == 0) return .{};
    const st = c.st(g, e) orelse return .{};
    return .{ .magic_bonus = st.ap * K.p_ap, .hit_style = .bolt_magic };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or dealt <= 0 or (!flags.basic and !flags.ability)) return;
    const d = c.dyn(h);
    if (flags.ability and d.u[2] == 1 and !tu.kind.structure()) {
        d.u[2] = 0;
        d.ent[1] = .none;
        const dst_pos = c.posOf(g, dst);
        c.displaceUnit(g, dst, c.posOf(g, src), K.q_kb);
        _ = c.applyCc(g, src, dst, .knockup, K.q_up, 0);
        if (c.hero(g, dst)) |dh| {
            dh.cast = .{};
            dh.kit.dyn.channel.active = false;
        }
        const kick_dir = c.Vec2.fromAngle(d.f[2]);
        const land_pos = dst_pos.add(kick_dir.mul(K.q_bdist));
        g.emit(.{ .area = .{ .p = dst_pos, .dir = d.f[2], .radius = 95, .a = &def.abilities[0], .src = src, .variant = 2 } });
        g.fx(land_pos, .{ .kind = .telegraph_ring, .dur = K.q_bdur, .radius = K.q_exp, .team = c.teamOf(g, src), .color = c.style.vfx_pal.ember });
        _ = c.spawnLinear(g, src, land_pos, &def.abilities[0], 0, .{ .start = dst_pos, .dir = kick_dir, .speed = K.q_bdist / K.q_bdur, .range = K.q_bdist, .width = 40, .explode = 0, .push = 0, .no_collide = true, .blockable = false, .reflectable = false, .arc_h = K.q_barc, .vfx_slot = 0, .vfx_variant = 1 });
        d.f[0] = K.q_bdur;
        d.pt[0] = land_pos;
    }
    if (flags.ability and d.u[0] > 0) if (c.st(g, src)) |st| if (st.ap * K.p_ap > 0) g.hit(.{ .src = src, .dst = dst, .amount = st.ap * K.p_ap, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
    d.u[0] = @min(K.p_max, d.u[0] + 1);
    grantEmpower(g, src, src, d.u[0], K.p_dur);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const r_idx: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            const dir = c.dirTo(p, ctx.cursor);
            d.ent[1] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .dir = dir, .speed = K.q_spd, .range = K.q_r, .width = K.q_w, .pierce = false, .explode = 0, .push = 0, .vfx_slot = 0 });
            d.u[2] = 1;
            d.f[1..3].* = .{ ctx.dmg, dir.angle() };
        },
        1 => {
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            const to = ctx.cursor.sub(p);
            const dist = to.len();
            const dir = if (dist > 1.0) to.mul(1.0 / dist) else c.Vec2.init(1, 0);
            const zone_p = p.add(dir.mul(@min(dist, K.w_r)));
            const ally = pickAlly(ctx.g, ctx.e, K.w_r + K.w_zr, zone_p);
            d.ent[0] = ally;
            d.f[3] = K.w_dt;
            if (c.spawnZone(ctx.g, ctx.e, zone_p, K.w_zr, K.w_dur, .{ .slot = 1 })) |f| f.target = ally;
            if (!ally.isNone()) if (ctx.g.fields.spawnTether(ctx.e, ally, c.teamOf(ctx.g, ctx.e), zone_p, 0, K.w_dur, 0, .magic)) |ti| {
                ctx.g.fields.list[ti].slot = 1;
                ctx.g.fields.list[ti].resolve_pull = false;
            };
            pulseCampfire(ctx.g, ctx.e, ctx.h, zone_p, 2);
        },
        2 => {
            const ally = pickAlly(ctx.g, ctx.e, K.e_r, ctx.cursor);
            grantTrackedShield(ctx.g, ctx.e, ally, 60.0 + 30.0 * r_idx + 0.30 * ctx.stats.ap, K.e_dur);
            c.addBuff(ctx.g, ally, .{ .kind = .ms, .value = 0.12 + 0.02 * r_idx, .time = K.e_dur, .src = ctx.e });
            grantEmpower(ctx.g, ctx.e, ally, 1, K.p_dur);
            const ap = c.posOf(ctx.g, ally);
            ctx.g.emit(.{ .area = .{ .p = ap, .dir = c.dirTo(p, ap).angle(), .radius = 120, .a = ctx.spell.def, .src = ctx.e } });
        },
        3 => {
            const r_ult: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 3));
            const heal_amt = 150.0 + 100.0 * r_ult + 0.50 * ctx.stats.ap;
            const shield_amt = 200.0 + 100.0 * r_ult + 0.80 * ctx.stats.ap;
            const my_team = c.teamOf(ctx.g, ctx.e);
            ctx.g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = K.r_r, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            var q = ctx.g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                const ally_p = r.get(.pos).p;
                if (!u.alive or u.team != my_team or u.kind.structure() or c.kits.realmIsolated(ctx.g, ctx.e, r.e) or ally_p.dist(p) > K.r_r + u.radius) continue;
                _ = c.healUnit(ctx.g, ctx.e, r.e, heal_amt);
                grantTrackedShield(ctx.g, ctx.e, r.e, shield_amt, K.r_dur);
                if (c.buf(ctx.g, r.e)) |b| for (cc_kinds) |k| b.remove(k);
                grantEmpower(ctx.g, ctx.e, r.e, 1, K.p_dur);
                ctx.g.emit(.{ .area = .{ .p = ally_p, .dir = 0, .radius = 150, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            }
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, K.q_r * 0.92, 0.22),
        1, 2 => blk: {
            if (ctx.slot == 1 and findSlotField(ctx.g, ctx.e, .ground_zone, 1) != null) break :blk false;
            const ally = pickAlly(ctx.g, ctx.e, if (ctx.slot == 1) K.w_r else K.e_r, null);
            const ahp = c.hp(ctx.g, ally) orelse break :blk false;
            break :blk (ctx.dist <= (if (ctx.slot == 1) @as(f32, 750) else 800) or ahp.hp < ahp.max * 0.85) and ctx.cast(c.posOf(ctx.g, ally));
        },
        3 => blk: {
            const ally = pickAlly(ctx.g, ctx.e, K.r_r, null);
            const ahp = c.hp(ctx.g, ally) orelse break :blk false;
            const my_hp = c.hp(ctx.g, ctx.e) orelse break :blk false;
            break :blk ctx.dist <= K.r_r and (ahp.hp < ahp.max * 0.65 or my_hp.hp < my_hp.max * 0.65) and ctx.cast(ctx.p);
        },
        else => false,
    };
}
fn milioRig(fx: ?f32, ax: ?f32, buy: bool) !c.Rig {
    var r = try c.Rig.init(.milio);
    r.maxFoe();
    if (fx) |x| r.foeAt(x, 7000);
    r.run(0.05);
    r.fullMp();
    if (buy) {
        r.g.giveGold(r.me, 5000, null);
        r.g.command(r.me, .{ .buy = .rabadons });
        r.run(0.05);
    }
    if (ax) |x| {
        r.g.teleport(r.ally, .{ .x = x, .y = 7000 });
        r.tick();
    }
    r.fullMp();
    return r;
}
fn hasRingFx(r: c.Rig, rad: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == rad) return true;
    return false;
}
test "milio Q damages, knocks back, interrupts, telegraphs bounce, and slows in AoE" {
    var r = try milioRig(6700, null, false);
    defer r.deinit();
    c.hero(r.g, r.foe).?.mp = c.st(r.g, r.foe).?.mp;
    const hp0 = r.foeHp(r.foe);
    const x0 = r.foePos().x;
    c.hero(r.g, r.foe).?.cast = .{ .slot = 0, .t = 1.0, .at = .{ .x = 6400, .y = 7000 } };
    r.cast(0, .{ .x = 6700, .y = 7000 });
    r.run(0.70);
    const hp_mid = r.foeHp(r.foe);
    try c.std.testing.expect(hp_mid < hp0 and r.foePos().x > x0 + 150 and c.hero(r.g, r.foe).?.cast.slot == 255 and hasRingFx(r, K.q_exp));
    r.run(0.90);
    r.stop();
    try c.std.testing.expect(r.foeHp(r.foe) < hp_mid and r.hasBuff(r.foe, .slow));
}
test "milio W spawns campfire zone with heal/range/recast and E grants 2-charge shield + MS" {
    var r = try milioRig(null, 6650, true);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const base_range = c.st(r.g, r.me).?.range;
    const base_ms = c.st(r.g, r.me).?.ms;
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.5;
    const hp0 = php.hp;
    r.cast(1, r.myPos());
    r.run(0.40);
    try c.std.testing.expect(findSlotField(r.g, r.me, .ground_zone, 1) != null and r.myHp() > hp0 and c.st(r.g, r.me).?.range >= base_range + K.w_rng - 1.0);
    r.cast(1, c.posOf(r.g, r.ally));
    r.run(0.10);
    try c.std.testing.expect(findSlotField(r.g, r.me, .ground_zone, 1).?.target.eql(r.ally) and h.spell.charges[2].max == 2 and h.spell.charges[2].charges == 2);
    r.cast(2, r.myPos());
    r.run(0.30);
    try c.std.testing.expect(h.spell.charges[2].charges == 1 and c.hp(r.g, r.me).?.shield > 120 and c.st(r.g, r.me).?.ms > base_ms * 1.10);
}
test "milio R telegraphs during windup, heals/shields/cleanses CC, and passive empowers attacks" {
    var r = try milioRig(6750, 6600, true);
    defer r.deinit();
    _ = c.applyCc(r.g, r.foe, r.me, .root, 3.0, 0);
    _ = c.applyCc(r.g, r.foe, r.me, .slow, 3.0, 0.5);
    _ = c.applyCc(r.g, r.foe, r.ally, .stun, 3.0, 0);
    try c.std.testing.expect(r.hasBuff(r.me, .root) and r.hasBuff(r.ally, .stun));
    r.cast(3, r.myPos());
    r.run(0.15);
    try c.std.testing.expect(hasRingFx(r, K.r_r));
    r.run(0.45);
    try c.std.testing.expect(!r.hasBuff(r.me, .root) and !r.hasBuff(r.me, .slow) and !r.hasBuff(r.ally, .stun) and c.hp(r.g, r.me).?.shield > 400 and c.hp(r.g, r.ally).?.shield > 400);
    r.cast(0, r.foePos());
    r.run(0.7);
    r.stop();
    const h = c.hero(r.g, r.me).?;
    try c.std.testing.expect(empoweredAttack(r.g, r.me, h) and modifyBasicAttack(r.g, r.me, h, r.foe).magic_bonus > 10);
}

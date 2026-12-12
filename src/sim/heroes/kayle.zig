const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 900), .q_w = @as(f32, 75), .r_rad = @as(f32, 525), .base_rad = @as(f32, 65.0) };

pub const def: c.data.HeroDef = .{
    .name = "凯尔",
    .title = "正义天使",
    .role = "战士 · 成长核心",
    .lore = "圣焰随境界而盛，初试锋芒近身搏杀，终至超然御空裁决。",
    .passive = .{ "神圣崛起", "1/6/11/16 级依次进化：叠攻速加速、转远程 525 射程、炽焰波、625 射程且常驻满热忱" },
    .base = .{ .hp = 670, .mp = 330, .hp_regen = 1.0, .mp_regen = 1.6, .ad = 50, .armor = 26, .mr = 22, .attack_speed = 0.625, .ms = 335, .range = 175 },
    .per = .{ .hp = 92, .mp = 50, .hp_regen = 0.10, .mp_regen = 0.16, .ad = 2.5, .armor = 4.2, .mr = 1.3, .as_pct = 0.015 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .mana,
    .abilities = .{
        .{ .name = "辐射爆炸", .desc = "0.25 秒后射出天体之剑，命中扩展造成魔伤、减速 25–45% (2 秒)并削减 15% 双抗 (4 秒)", .kind = .special, .style = .bolt_magic, .cd = 12, .cd_per = 1, .mana = 60, .dmg = 60, .dmg_per = 30, .ap = 0.50, .dtype = .magic, .range = K.q_r, .radius = K.q_w, .speed = 1600, .explode = 160, .windup = 0.25, .recover = 0.05, .cc = .slow, .cc_amt = 0.25, .cc_dur = 2.0 },
        .{ .name = "天赐祝福", .desc = "治疗自身与目标（或范围内最低血量）友军 55–155 (+25% 法强) 并提供 2 秒移速（施法可移动）", .kind = .special, .style = .buff_haste, .cd = 15, .cd_per = 0, .mana = 70, .range = 900, .windup = 0, .recover = 0 },
        .{ .name = "星火之刃", .desc = "被动普攻附魔伤；主动强化下次普攻（6 级前变 525 远程），附 8–10% 已损生命魔伤，11 级后爆裂周围", .kind = .special, .style = .arc_slash, .cd = 8, .cd_per = 0.5, .mana = 0, .dtype = .magic, .radius = 350, .windup = 0, .recover = 0 },
        .{ .name = "神圣审判", .desc = "使一名友方英雄无敌 2.5 秒，结束后圣火降临对周围敌人造成 200–400 (+100% 额外攻击 +70% 法强) 魔伤", .kind = .special, .style = .ult_burst, .cd = 160, .cd_per = 40, .mana = 100, .dmg = 200, .dmg_per = 100, .ap = 0.70, .dtype = .magic, .range = 900, .radius = K.r_rad, .windup = 0, .recover = 0 },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .boots, .berserkers, .riftmaker, .rabadons, .void_staff, .zhonyas, .liandrys },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn zealStacks(h: *const c.comp.Hero) u8 {
    return if (h.level >= 16) 5 else c.dynConst(h).stacks.count;
}
fn ePassiveDmg(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return if (h.rank[2] == 0) 0 else 15.0 + 5.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)) + 0.10 * bonusAd(h, st) + 0.20 * st.ap;
}
fn eExecDmg(g: *const c.Game, rank: u8, st: c.data.Stats, target: c.Entity) f32 {
    const thp = c.hp(g, target) orelse return 0;
    const dmg = @max(0.0, thp.max - thp.hp) * (0.08 + 0.005 * @as(f32, @floatFromInt(rank -| 1)) + 0.01 * (st.ap / 100.0));
    return if (c.unit(g, target)) |tu| if (tu.kind.wild()) @min(dmg, 400.0) else dmg else dmg;
}
fn findAlly(g: *c.Game, e: c.Entity, cursor: c.Vec2, self_fallback: bool) c.Entity {
    const my_pos = c.posOf(g, e);
    var pick: c.Entity = if (self_fallback) e else .none;
    var pick_d: f32 = 250.0;
    var low: c.Entity = .none;
    var low_hp: f32 = c.std.math.floatMax(f32);
    for (g.heroes[c.teamOf(g, e)]) |ally| {
        if ((!self_fallback and ally.eql(e)) or g.aliveUnit(ally) == null or (!ally.eql(e) and c.kits.realmIsolated(g, e, ally))) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(my_pos) > 900) continue;
        const cd = ap.dist(cursor);
        if (cd < pick_d) {
            pick_d = cd;
            pick = ally;
        }
        if (!self_fallback) if (c.hp(g, ally)) |ahp| if (ahp.hp < low_hp) {
            low_hp = ahp.hp;
            low = ally;
        };
    }
    return if (!pick.isNone()) pick else low;
}
fn clearAllyRShield(g: *c.Game, caster: c.Entity, ally: c.Entity) void {
    if (ally.isNone() or ally.eql(caster)) return;
    const b = c.buf(g, ally) orelse return;
    var removed = false;
    for (&b.list) |*x| if (x.kind == .shield and x.src.eql(caster) and x.value > 50000.0) {
        x.* = .{};
        removed = true;
    };
    if (!removed) return;
    b.settle();
    if (c.hp(g, ally)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| total += if (x.kind == .shield and x.value > 0 and x.time > 0) x.value else 0;
        hp.shield = total;
    }
}
fn finishR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const target_ally = d.ent[0];
    const rank = d.u[3];
    d.f[2] = 0;
    d.u[6] = 0;
    d.ent[0] = .none;
    g.fields.clearSlot(g, e, 3);
    clearAllyRShield(g, e, target_ally);
    const center = if (!target_ally.isNone() and g.aliveUnit(target_ally) != null) c.posOf(g, target_ally) else c.posOf(g, e);
    const st = c.statsOf(g, e);
    const r_dmg = 200.0 + 100.0 * @as(f32, @floatFromInt(rank -| 1)) + bonusAd(h, st) + 0.70 * st.ap;
    d.u[4] = 1;
    _ = c.circleHit(g, e, center, K.r_rad, &def.abilities[3], r_dmg, .{}, .{});
    d.u[4] = 0;
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.r_rad, .a = &def.abilities[3], .src = e } });
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (h.cast.slot == 0) {
        if (d.u[7] == 0) {
            d.u[7] = 1;
            const my_pos = c.posOf(g, e);
            const q_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = K.q_r, .width = K.q_w, .dir = q_dir.angle(), .to = my_pos.add(q_dir.mul(K.q_r)), .team = c.teamOf(g, e), .color = def.abilities[0].color });
        }
    } else d.u[7] = 0;
    if (h.level >= 16) {
        d.stacks.count = 5;
        d.stacks.timer = 5.0;
    } else d.stacks.tick(c.dt);
    if (c.tickWindow(&d.f[0])) d.u[0] = 0;
    c.tickDown(&d.f[1], c.dt);
    if (c.atk(g, e)) |at| at.proj_speed = if (h.level >= 6 or d.u[0] == 1) 2200 else 0.0;
    if (c.unit(g, e)) |u| u.radius = if (h.level >= 11) K.base_rad * 1.10 else K.base_rad;
    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        d.u[6] = if (d.f[2] > 0 and d.f[2] <= 0.62 and d.ent[0].eql(e)) 1 else 0;
        if (d.f[2] <= 0) finishR(g, e, h);
    } else d.u[6] = 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const stacks = zealStacks(h);
    if (stacks > 0) s.as_pct += 0.06 * @as(f32, @floatFromInt(stacks));
    if (stacks >= 5) s.ms *= 1.10;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.level >= 16) 450.0 else if (h.level >= 6 or c.dynConst(h).u[0] == 1) 350.0 else 0.0;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0) c.manaLinear(h.rank[0], 60.0, 10.0) else if (slot == 1) c.manaLinear(h.rank[1], 70.0, 5.0) else if (slot == 3) 100.0 else 0.0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[0] == 1;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = c.statsOf(g, e);
    var magic = ePassiveDmg(h, st);
    if (d.u[0] == 1) {
        magic += eExecDmg(g, d.u[1], st, target);
        return .{ .magic_bonus = magic, .hit_style = .arc_slash, .vfx_slot = 2, .vfx_variant = if (h.level >= 11) @as(u8, 2) else 1 };
    }
    return .{ .magic_bonus = magic, .vfx_slot = if (h.level >= 6) @as(u8, 2) else 255, .vfx_variant = 0 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    const st = c.statsOf(g, e);
    _ = d.stacks.add(5, 5.0);
    if (h.level >= 16) {
        d.stacks.count = 5;
        d.stacks.timer = 5.0;
    }
    if (h.level >= 11 and zealStacks(h) >= 5) {
        const lv = c.std.math.clamp(h.level, 11, 18);
        var wave_dmg = (20.0 + 27.0 * @as(f32, @floatFromInt(lv - 11)) / 7.0) + 0.10 * bonusAd(h, st) + 0.25 * st.ap;
        if (st.crit > 0 and g.prng.random().float(f32) < st.crit) wave_dmg *= 1.75 + st.crit_dmg;
        const my_p = c.posOf(g, e);
        _ = c.spawnLinear(g, e, c.posOf(g, target), &def.abilities[2], wave_dmg, .{ .start = my_p, .dir = c.dirTo(my_p, c.posOf(g, target)), .speed = 1800, .range = st.range + extraRange(h) + 120.0, .width = 100, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .pierce = true, .vfx_slot = 2, .vfx_variant = 3, .color = def.color, .size = 32.0 });
    }
    if (d.u[0] == 1) {
        var splash = ePassiveDmg(h, st) + eExecDmg(g, d.u[1], st, target);
        if (h.level >= 11 and splash > 0 and st.crit > 0 and g.prng.random().float(f32) < st.crit) splash *= 1.75 + st.crit_dmg;
        d.f[3] = if (h.level >= 11) splash else 0;
        d.u[5] = if (h.level >= 11) 2 else 1;
        d.u[0] = 0;
        d.f[0] = 0;
    }
}
pub fn blocksDamage(_: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, _: c.Entity) bool {
    const d = c.dynConst(h);
    return d.f[2] > 0 and d.ent[0].eql(dst);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (flags.basic and !flags.proc and d.u[5] > 0) {
        const ev = d.u[5];
        const splash = d.f[3];
        d.u[5] = 0;
        d.f[3] = 0;
        const dst_pos = c.posOf(g, dst);
        if (ev >= 2 and splash > 0 and !tu.kind.structure()) _ = c.circleHit(g, src, dst_pos, 350, &def.abilities[2], splash, .{}, .{ .exclude = dst });
        g.emit(.{ .area = .{ .p = dst_pos, .dir = c.dirTo(c.posOf(g, src), dst_pos).angle(), .radius = if (ev >= 2) 350 else 120.0, .a = &def.abilities[2], .src = src, .variant = ev } });
    }
    if (tu.kind.structure() or !flags.ability or flags.proc or d.u[4] != 0 or d.f[1] <= 0) return;
    _ = c.applyCc(g, src, dst, .slow, 2.0, 0.25 + 0.05 * @as(f32, @floatFromInt(d.u[2] -| 1)));
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and (x.stats.armor < 0 or x.stats.mr < 0)) {
        x.time = 4.0;
        return;
    };
    if (c.st(g, dst)) |ds| b.add(.{ .kind = .stats, .stats = .{ .armor = -ds.armor * 0.15, .mr = -ds.mr * 0.15 }, .time = 4.0, .src = src });
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[2] > 0) {
        clearAllyRShield(g, e, d.ent[0]);
        g.fields.clearSlot(g, e, 3);
    }
    d.u[5..8].* = .{ 0, 0, 0 };
    d.f[3] = 0;
    if (c.unit(g, e)) |u| u.radius = K.base_rad;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const rank = ctx.spell.rank;
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            d.u[2] = rank;
            d.f[1] = 1.0;
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 60.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.60 * bonusAd(ctx.h, ctx.stats) + 0.50 * ctx.stats.ap, 1600, K.q_r, K.q_w, false);
        },
        1 => {
            const heal_amt = 55.0 + 25.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.25 * ctx.stats.ap;
            const ms_pct = 0.24 + 0.04 * @as(f32, @floatFromInt(rank -| 1)) + 0.08 * (ctx.stats.ap / 100.0);
            for ([2]c.Entity{ ctx.e, findAlly(ctx.g, ctx.e, ctx.cursor, false) }) |tgt| {
                if (tgt.isNone()) continue;
                _ = c.healUnit(ctx.g, ctx.e, tgt, heal_amt);
                c.addBuff(ctx.g, tgt, .{ .kind = .ms, .value = ms_pct, .time = 2.0, .src = ctx.e });
                if (!tgt.eql(ctx.e)) {
                    ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
                    if (ctx.g.fields.spawnTether(ctx.e, tgt, my_team, my_pos, 1150, 0.28, 0, .magic)) |tidx| {
                        ctx.g.fields.list[tidx].slot = 1;
                        ctx.g.fields.list[tidx].resolve_pull = false;
                        ctx.g.fields.list[tidx].follow_owner = true;
                    }
                }
                const tp = c.posOf(ctx.g, tgt);
                ctx.g.emit(.{ .area = .{ .p = tp, .dir = if (tgt.eql(ctx.e)) 0 else c.dirTo(my_pos, tp).angle(), .radius = 120.0, .a = &def.abilities[1], .src = ctx.e } });
            }
        },
        2 => {
            d.u[0..2].* = .{ 1, rank };
            d.f[0] = 6.0;
            if (c.atk(ctx.g, ctx.e)) |at| {
                at.proj_speed = 2200;
                at.cd = 0;
                at.windup = 0;
            }
        },
        3 => {
            const ally = findAlly(ctx.g, ctx.e, ctx.cursor, true);
            if (!d.ent[0].isNone()) clearAllyRShield(ctx.g, ctx.e, d.ent[0]);
            d.ent[0] = ally;
            d.f[2] = 2.5;
            d.u[3] = rank;
            d.u[6] = 0;
            if (!ally.eql(ctx.e)) {
                c.shieldUnit(ctx.g, ally, 999999.0, 2.5);
                if (c.buf(ctx.g, ally)) |ab| for (&ab.list) |*x| if (x.kind == .shield and x.value > 50000.0 and x.src.isNone()) {
                    x.src = ctx.e;
                    break;
                };
            }
            const ally_pos = c.posOf(ctx.g, ally);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            ctx.g.fx(ally_pos, .{ .kind = .telegraph_ring, .dur = 2.5, .radius = K.r_rad, .team = my_team, .color = ctx.spell.def.color });
            if (c.spawnZone(ctx.g, ctx.e, ally_pos, K.r_rad, 2.5, .{ .slot = 3 })) |f| {
                f.follow_target = true;
                f.target = ally;
            }
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, K.q_r * 0.90, 0.2),
        1 => if (my_hp.hp < my_hp.max * 0.75 or (ctx.dist > ctx.st.range + extraRange(ctx.h) and ctx.dist < 750.0 and my_hp.hp < my_hp.max * 0.90)) ctx.cast(ctx.p) else false,
        2 => c.aiSelf(ctx, @max(ctx.st.range + extraRange(ctx.h), 525.0) + 50.0),
        3 => if (ctx.dist <= K.r_rad and my_hp.hp < my_hp.max * 0.40) ctx.cast(ctx.p) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn prepKayle(r: *c.Rig, foe_x: f32) void {
    r.maxFoe();
    r.fullMp();
    r.foeAt(foe_x, 7000);
    r.run(0.05);
}
fn hasFxSpec(r: *const c.Rig, kind: c.comp.FxKind, rad: f32, width: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == kind and fr.get(.fx).radius == rad and (width == 0 or fr.get(.fx).width == width)) return true;
    return false;
}
fn hasField(r: *const c.Rig, kind: c.field.Kind, slot: u8, tgt: c.Entity) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.slot == slot and f.owner.eql(r.me) and (if (tgt.isNone()) f.follow_target else f.target.eql(tgt) and !f.resolve_pull)) return true;
    return false;
}

test "kayle P ascends range at 6/16, permanent Zeal at 16, and fires waves at 11+" {
    var r = try c.Rig.init(.kayle);
    defer r.deinit();
    prepKayle(&r, 6980);
    const h = c.hero(r.g, r.me).?;
    try expect(extraRange(h) == 450.0 and zealStacks(h) == 5 and c.atk(r.g, r.me).?.proj_speed > 0 and c.unit(r.g, r.me).?.radius > K.base_rad);
    const behind = r.g.heroes[1][1];
    r.maxLevel(behind);
    r.g.teleport(behind, .{ .x = 7060, .y = 7000 });
    r.tick();
    const behind_hp0 = r.foeHp(behind);
    r.attack(r.foe);
    r.run(0.8);
    r.stop();
    try expect(r.foeHp(behind) < behind_hp0);
}
test "kayle Q deals magic damage, slows, and shreds 15% armor and MR" {
    var r = try c.Rig.init(.kayle);
    defer r.deinit();
    prepKayle(&r, 6900);
    const hp0 = r.foeHp(r.foe);
    const ar0 = c.st(r.g, r.foe).?.armor;
    const mr0 = c.st(r.g, r.foe).?.mr;
    r.cast(0, .{ .x = 6900, .y = 7000 });
    r.run(0.08);
    try expect(hasFxSpec(&r, .telegraph_rect, K.q_r, K.q_w));
    r.run(0.57);
    try expect(r.foeHp(r.foe) < hp0 - 80 and r.hasBuff(r.foe, .slow) and c.st(r.g, r.foe).?.armor < ar0 * 0.90 and c.st(r.g, r.foe).?.mr < mr0 * 0.90);
}
test "kayle W heals and hastes self plus lowest-HP ally in range" {
    var r = try c.Rig.init(.kayle);
    defer r.deinit();
    r.fullMp();
    r.g.teleport(r.ally, .{ .x = 6700, .y = 7000 });
    r.tick();
    r.run(0.05);
    const php = c.hp(r.g, r.me).?;
    const ahp = c.hp(r.g, r.ally).?;
    const p0 = php.max * 0.5;
    const a0 = ahp.max * 0.4;
    php.hp = p0;
    ahp.hp = a0;
    const ms0 = c.st(r.g, r.ally).?.ms;
    r.cast(1, r.myPos());
    r.run(0.1);
    try expect(php.hp > p0 + 100 and ahp.hp > a0 + 100 and c.st(r.g, r.ally).?.ms > ms0 + 50 and hasField(&r, .tether, 1, r.ally));
}
test "kayle E adds missing-HP execute magic damage and Aflame AoE splash" {
    var r = try c.Rig.init(.kayle);
    defer r.deinit();
    const extra = r.g.heroes[1][1];
    r.maxLevel(extra);
    r.g.teleport(extra, .{ .x = 6850, .y = 7200 });
    prepKayle(&r, 6850);
    const fhp = c.hp(r.g, r.foe).?;
    const f0 = fhp.max * 0.30;
    fhp.hp = f0;
    const e0 = r.foeHp(extra);
    r.cast(2, r.myPos());
    r.run(0.05);
    const mod_e = modifyBasicAttack(r.g, r.me, c.hero(r.g, r.me).?, r.foe);
    try expect(mod_e.vfx_slot == 2 and mod_e.vfx_variant == 2);
    r.attack(r.foe);
    r.run(0.7);
    r.stop();
    r.run(0.05);
    try expect(fhp.hp < f0 - 120 and r.foeHp(extra) < e0 and c.dynConst(c.hero(r.g, r.me).?).u[0] == 0);
}
test "kayle R grants 2.5s invulnerability then deals AoE magic damage" {
    var r = try c.Rig.init(.kayle);
    defer r.deinit();
    prepKayle(&r, 6550);
    const p0 = r.myHp();
    const f0 = r.foeHp(r.foe);
    r.cast(3, r.myPos());
    r.g.command(r.foe, .{ .attack = r.me });
    r.run(0.1);
    try expect(hasFxSpec(&r, .telegraph_ring, K.r_rad, 0) and hasField(&r, .ground_zone, 3, .none));
    r.run(1.9);
    r.g.command(r.foe, .stop);
    try expect(r.myHp() >= p0 - 1);
    r.run(0.65);
    try expect(r.foeHp(r.foe) < f0 - 150);
}

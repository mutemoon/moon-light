const c = @import("common.zig");
const K = .{ .q_mana = [5]f32{ 70, 80, 90, 100, 110 }, .q_rad = @as(f32, 400), .q_max = @as(usize, 4), .q_dur = @as(f32, 0.72), .q_step = @as(f32, 0.18), .q_vis = @as(u8, 4), .w_heal = [5]f32{ 120, 180, 240, 300, 360 }, .w_ap = @as(f32, 0.60), .w_dur = @as(f32, 4.0), .w_dt = @as(f32, 0.25), .w_mult = @as(f32, 0.50), .e_frac = [5]f32{ 0.10, 0.15, 0.20, 0.25, 0.30 }, .e_ad = @as(f32, 0.10), .e_dur = @as(f32, 5.0), .r_as = [3]f32{ 0.40, 0.60, 0.80 }, .r_ms = [3]f32{ 0.25, 0.35, 0.45 }, .r_dur = @as(f32, 7.0), .r_ext = @as(f32, 7.0), .p_ratio = @as(f32, 0.50), .p_decay = @as(f32, 4.0) };
pub const def: c.data.HeroDef = .{
    .name = "易大师",
    .title = "无极剑圣",
    .role = "刺客 / 战士",
    .lore = "无极之道的最后传人，以疾风骤雨般的剑术收割战场。",
    .passive = .{ "双重打击", "每第4次普攻进行双重打击，造成额外50%攻击力物理伤害。" },
    .base = .{ .hp = 669, .mp = 251, .hp_regen = 7.5, .mp_regen = 7.25, .ad = 65, .armor = 33, .mr = 32, .attack_speed = 0.679, .ms = 355, .range = 125 },
    .per = .{ .hp = 100, .mp = 42, .hp_regen = 0.65, .mp_regen = 0.45, .ad = 2.8, .armor = 4.7, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .berserkers, .botrk, .trinity_force, .deaths_dance, .infinity_edge, .bloodthirster },
    .abilities = .{
        .{ .name = "阿尔法突袭", .desc = "化为剑影不可选中并突袭至多4名敌人，造成60/100/140/180/220(+100%攻击)物理伤害；击杀刷新冷却。", .kind = .special, .style = .dash_strike, .cd = 7, .mana = 70, .dmg = 60, .dmg_per = 40, .ad = 1.0, .dtype = .physical, .range = 400, .radius = 400, .windup = 0.08, .recover = 0.05 },
        .{ .name = "冥想", .desc = "原地引导4秒回复120/180/240/300/360(+60%法强)生命并获得50%伤害减免。", .kind = .special, .style = .mend, .cd = 28, .cd_per = 4, .mana = 50, .range = 0, .windup = 0.05, .recover = 0.05 },
        .{ .name = "无双重伤", .desc = "5秒内普攻额外造成10/15/20/25/30%(+10%每100攻击力)攻击力的真实伤害。", .kind = .special, .style = .whet, .cd = 18, .mana = 40, .range = 0, .windup = 0, .recover = 0 },
        .{ .name = "高原血统", .desc = "7秒内提升40/60/80%攻速与25/35/45%移速并免疫减速；击杀或助攻延长7秒。", .kind = .special, .style = .buff_haste, .cd = 85, .mana = 100, .range = 0, .windup = 0, .recover = 0 },
    },
};
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0) K.q_mana[c.rankIdx(h.rank[0], 5)] else def.abilities[if (slot < 4) slot else 0].mana;
}
pub fn untargetable(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn damageMult(h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    return if (c.dynConst(h).channel.active and c.dynConst(h).channel.slot == 1 and dtype != .true_damage) K.w_mult else 1.0;
}
pub fn onIncomingCc(h: *c.comp.Hero, cc: c.data.Cc) bool {
    return c.dynConst(h).f[4] > 0 and cc == .slow;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[0] >= 3 or c.dynConst(h).f[3] > 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).f[4] > 0 and h.rank[3] > 0) {
        const idx = c.rankIdx(h.rank[3], 3);
        s.as_pct += K.r_as[idx];
        s.ms *= 1.0 + K.r_ms[idx];
    }
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot != 0) return true;
    const pos = c.posOf(g, e);
    const search = cursor orelse pos;
    return !c.nearestEnemy(g, e, pos, def.abilities[0].range + 65).isNone() or (!c.nearestEnemy(g, e, search, 200).isNone() and pos.dist(search) <= def.abilities[0].range);
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    if (c.hero(g, e)) |h| stopMeditate(g, e, h, .cancel);
    return false;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 1) stopMeditate(g, e, h, .cancel);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const is_double = c.dynConst(h).u[0] >= 3;
    const is_wuju = c.dynConst(h).f[3] > 0;
    if (!is_double and !is_wuju) return .{};
    return .{ .extra_phys = if (is_double) c.statsOf(g, e).ad * K.p_ratio else 0, .hit_style = .whet, .instant = true, .vfx_slot = 2, .vfx_variant = if (is_double and is_wuju) 2 else if (is_double) 1 else 0 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const tu = c.unit(g, target) orelse return;
    const d = c.dyn(h);
    const is_double = d.u[0] >= 3;
    d.u[0] = if (is_double) 0 else d.u[0] + 1;
    d.f[5] = K.p_decay;
    if (d.f[3] > 0 and !tu.kind.structure()) {
        const st = (c.st(g, e) orelse return).*;
        const true_dmg = st.ad * (K.e_frac[c.rankIdx(if (d.u[2] > 0) d.u[2] else @max(@as(u8, 1), h.rank[2]), 5)] + K.e_ad * (st.ad / 100.0));
        for (0..if (is_double) @as(usize, 2) else 1) |_| g.hit(.{ .src = e, .dst = target, .amount = true_dmg, .dtype = .true_damage, .flags = .{ .basic = true, .proc = true }, .style = .whet });
    }
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, _: c.data.UnitKind) void {
    kh.cd[0] = 0;
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    if (c.hero(g, killer)) |h| {
        if (c.dynConst(h).f[4] > 0) c.dyn(h).f[4] += K.r_ext;
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot == 1) stopMeditate(g, e, h, .end);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            const u = c.unit(ctx.g, ctx.e) orelse return;
            const pos = c.posOf(ctx.g, ctx.e);
            stopMeditate(ctx.g, ctx.e, ctx.h, .cancel);
            const primary = alphaPick(ctx.g, ctx.e, u.team, pos, ctx.cursor, ctx.spell.def.range, &.{}, false);
            if (primary.isNone()) return;
            const p_pos = c.posOf(ctx.g, primary);
            d.ent = .{ primary, .none, .none, .none };
            d.u[3..5].* = .{ 1, 1 };
            while (d.u[3] < K.q_max) {
                const next = alphaPick(ctx.g, ctx.e, u.team, pos, p_pos, K.q_rad, d.ent[0..d.u[3]], true);
                if (next.isNone()) break;
                d.ent[d.u[3]] = next;
                d.u[3] += 1;
            }
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);
            d.f[0] = K.q_dur;
            d.f[6..8].* = .{ K.q_step, ctx.dmg };
            d.pt[0..3].* = .{ p_pos, pos, p_pos };
            if (pos.dist(p_pos) > 10) spawnAlphaStreak(ctx.g, ctx.e, pos, p_pos);
            ctx.g.emit(.{ .area = .{ .p = p_pos, .dir = c.dirTo(pos, p_pos).angle(), .radius = 120, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
        },
        1 => {
            d.f[1..3].* = .{ K.w_dur, 0 };
            d.u[1] = ctx.spell.rank;
            c.startChannel(ctx.h, ctx.slot, K.w_dur, ctx.cursor, .none, false);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, c.posOf(ctx.g, ctx.e), 150, K.w_dur, .{ .dtype = .physical, .slot = 1, .follow_owner = true });
            if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
            if (c.atk(ctx.g, ctx.e)) |at| at.windup = 0;
        },
        2 => {
            d.f[3] = K.e_dur;
            d.u[2] = ctx.spell.rank;
        },
        3 => {
            d.f[4] = K.r_dur;
            if (c.buf(ctx.g, ctx.e)) |b| b.remove(.slow);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            _ = c.spawnZone(ctx.g, ctx.e, c.posOf(ctx.g, ctx.e), 270, 1.4, .{ .dtype = .physical, .slot = 3 });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) {
        c.tickDown(&d.f[0], c.dt);
        if (d.f[0] > 0 and d.u[3] > 0 and d.u[4] < K.q_vis) {
            d.f[6] -= c.dt;
            if (d.f[6] <= 0) {
                d.f[6] += K.q_step;
                const step = d.u[4];
                d.u[4] += 1;
                const tgt = d.ent[step % d.u[3]];
                const from_p = d.pt[2];
                const to_p = if (g.aliveUnit(tgt) != null) c.posOf(g, tgt) else d.pt[0];
                d.pt[2] = to_p;
                if (tgt.eql(d.ent[0]) and g.aliveUnit(tgt) != null) d.pt[0] = to_p;
                if (from_p.dist(to_p) > 10) spawnAlphaStreak(g, e, from_p, to_p);
                g.emit(.{ .area = .{ .p = to_p, .dir = c.dirTo(from_p, to_p).angle() + @as(f32, @floatFromInt(step)) * 1.15, .radius = 120, .a = &def.abilities[0], .src = e, .variant = 1 } });
            }
        }
        if (d.f[0] <= 0) {
            g.fields.clearSlot(g, e, 0);
            const tp = if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null) c.posOf(g, d.ent[0]) else d.pt[0];
            const land = c.kits.clampPos(g, e, g.nav.snap(tp.add(c.dirTo(tp, d.pt[1]).mul(65))));
            if (c.pos(g, e)) |pos| {
                pos.p = land;
                pos.prev = land;
                pos.face = c.dirTo(land, tp).angle();
            }
            if (c.mov(g, e)) |m| c.movement.stop(m);
            for (d.ent[0..@min(d.u[3], K.q_max)]) |tgt| if (!tgt.isNone() and g.aliveUnit(tgt) != null) g.hit(.{ .src = e, .dst = tgt, .amount = d.f[7], .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
            g.emit(.{ .area = .{ .p = land, .dir = c.dirTo(d.pt[1], land).angle(), .radius = 180, .a = &def.abilities[0], .src = e, .variant = 2 } });
            d.ent = @splat(.none);
            d.u[3..5].* = .{ 0, 0 };
            d.f[6..8].* = .{ 0, 0 };
        }
    }
    if (d.channel.active and d.channel.slot == 1) {
        d.f[1] = d.channel.t;
        if (c.mov(g, e)) |m| c.movement.stop(m);
        if (c.atk(g, e)) |at| at.windup = 0;
        d.f[2] += c.dt;
        while (d.f[2] >= K.w_dt) {
            d.f[2] -= K.w_dt;
            _ = c.healUnit(g, e, e, (K.w_heal[c.rankIdx(d.u[1], 5)] + K.w_ap * c.statsOf(g, e).ap) * (K.w_dt / K.w_dur));
        }
    } else if (d.f[1] > 0) stopMeditate(g, e, h, .off);
    c.tickDown(&d.f[3], c.dt);
    c.tickDown(&d.f[4], c.dt);
    if (c.tickWindow(&d.f[5])) d.u[0] = 0;
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 750 and (ctx.ehp.hp < ctx.ehp.max * 0.9 or ctx.dist <= 450)) ctx.cast(ctx.p) else false,
        2 => c.aiSelf(ctx, ctx.st.range + 180),
        0 => if (ctx.dist <= ctx.a.range and (ctx.dist > ctx.st.range + 60 or ctx.ehp.hp < ctx.ehp.max * 0.6)) ctx.cast(ctx.tp) else false,
        1 => if (c.hp(ctx.g, ctx.e)) |mh| (mh.hp < mh.max * 0.35 and ctx.dist > ctx.st.range + 100 and ctx.cast(ctx.p)) else false,
        else => false,
    };
}
fn stopMeditate(g: *c.Game, e: c.Entity, h: *c.comp.Hero, mode: enum { end, cancel, off }) void {
    const d = c.dyn(h);
    if (mode == .cancel) {
        if (!d.channel.active or d.channel.slot != 1) return;
        d.channel = .{};
    }
    d.f[1..3].* = .{ 0, 0 };
    g.fields.clearSlot(g, e, 1);
    if (mode != .off and c.atk(g, e) != null) c.atk(g, e).?.cd = 0;
}
fn spawnAlphaStreak(g: *c.Game, e: c.Entity, from_p: c.Vec2, to_p: c.Vec2) void {
    if (c.spawnZone(g, e, from_p, 24, 0.22, .{ .dtype = .physical, .slot = 0 })) |f| {
        f.shape = .segment;
        f.p2 = to_p;
        f.half_width = 16;
    }
}
fn alphaPick(g: *c.Game, e: c.Entity, team: u8, pos: c.Vec2, ref: c.Vec2, range: f32, skip: []const c.Entity, bounce: bool) c.Entity {
    var best: c.Entity = .none;
    var best_d: f32 = 1e9;
    var q = g.w.query(&.{ .unit, .pos, .health });
    outer: while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        for (skip) |prev| if (prev.eql(r.e)) continue :outer;
        const tp = r.get(.pos).p;
        if (!bounce and tp.dist(pos) > range + tu.radius + 65) continue;
        const dist = if (bounce) tp.dist(ref) - tu.radius else tp.dist(ref);
        if (dist <= (if (bounce) range else 1e9) and dist < best_d) {
            best_d = dist;
            best = r.e;
        }
    }
    return best;
}
fn yiRig() !c.Rig {
    var r = try c.Rig.init(.masteryi);
    r.maxFoe();
    r.foeAt(6600, 7000);
    r.run(0.05);
    r.fullMp();
    return r;
}
fn hasYiField(r: *const c.Rig, slot: u8, seg: bool) bool {
    for (r.g.fields.list) |f| if (f.kind != .none and f.owner.eql(r.me) and f.slot == slot and (!seg or f.shape == .segment)) return true;
    return false;
}
fn hitSeq(r: *c.Rig, tgt: c.Entity, want: u8, max_t: f32) f32 {
    const fhp = c.hp(r.g, tgt).?;
    fhp.hp = fhp.max;
    r.attack(tgt);
    const ph = c.hero(r.g, r.me).?;
    while ((if (want == 3) ph.kit.dyn.u[0] < 3 else ph.kit.dyn.u[0] != want) and (max_t == 0 or r.g.time <= max_t)) r.tick();
    r.stop();
    return fhp.max - fhp.hp;
}
test "masteryi: passive double strike triggers on 4th basic attack" {
    var r = try yiRig();
    defer r.deinit();
    const ph = c.hero(r.g, r.me).?;
    _ = hitSeq(&r, r.foe, 3, 10.0);
    try c.std.testing.expect(ph.kit.dyn.u[0] == 3 and c.kits.empoweredAttack(r.g, r.me));
    const dmg_double = hitSeq(&r, r.foe, 0, 20.0);
    try c.std.testing.expectEqual(@as(u8, 0), ph.kit.dyn.u[0]);
    try c.std.testing.expect(dmg_double > hitSeq(&r, r.foe, 1, 30.0) * 1.35);
}
test "masteryi: Q alpha strike hits multiple targets, grants untargetable, and resets on kill" {
    var r = try yiRig();
    defer r.deinit();
    const low_minion = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7080 }, .prev = .{ .x = 6650, .y = 7080 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 40, .max = 40 }, .stats = c.data.Stats{ .hp = 40 } });
    r.tick();
    const foe_hp0 = r.foeHp(r.foe);
    r.cast(0, .{ .x = 6600, .y = 7000 });
    r.run(0.14);
    try c.std.testing.expect(c.kits.untargetable(r.g, r.me) and hasYiField(&r, 0, true));
    r.run(0.72);
    try c.std.testing.expect(!c.kits.untargetable(r.g, r.me) and r.foeHp(r.foe) < foe_hp0 and r.g.aliveUnit(low_minion) == null and c.hero(r.g, r.me).?.cd[0] == 0);
}
test "masteryi: W meditate heals and halves incoming damage" {
    var r = try yiRig();
    defer r.deinit();
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp = my_hp.max * 0.4;
    r.cast(1, .{ .x = 6400, .y = 7000 });
    r.run(0.1);
    const ph = c.hero(r.g, r.me).?;
    try c.std.testing.expect(ph.kit.dyn.channel.active and hasYiField(&r, 1, false) and c.kits.damageMult(r.g, r.me, .physical) == 0.5);
    const hp_before_hit = my_hp.hp;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 200, .dtype = .magic, .flags = .{ .ability = true } });
    r.run(0.5);
    const expected = c.combat.mitigate(200, .magic, c.st(r.g, r.foe).?.*, c.st(r.g, r.me).?.*);
    try c.std.testing.expect(my_hp.hp > hp_before_hit - expected * 0.6 and my_hp.hp > my_hp.max * 0.4 - expected * 0.55);
    r.g.command(r.me, .{ .move = .{ .x = 6500, .y = 7000 } });
    try c.std.testing.expect(!ph.kit.dyn.channel.active and !hasYiField(&r, 1, false));
}
test "masteryi: E wuju style adds bonus true damage on attacks for 5s" {
    var r = try yiRig();
    defer r.deinit();
    const armored = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6500, .y = 7000 }, .prev = .{ .x = 6500, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 40 }, .health = c.comp.Health{ .hp = 5000, .max = 5000 }, .stats = c.data.Stats{ .hp = 5000, .armor = 900 } });
    r.tick();
    const ph = c.hero(r.g, r.me).?;
    const base_dmg = hitSeq(&r, armored, 1, 0);
    r.run(1.5);
    r.cast(2, .{ .x = 6500, .y = 7000 });
    r.tick();
    const mod = modifyBasicAttack(r.g, r.me, ph, armored);
    try c.std.testing.expect(ph.kit.dyn.f[3] > 4.5 and mod.instant and mod.vfx_slot == 2 and hitSeq(&r, armored, 2, 0) > base_dmg + 35.0);
    r.run(5.1);
    try c.std.testing.expectEqual(@as(f32, 0), ph.kit.dyn.f[3]);
}
test "masteryi: R highlander boosts AS and MS, ignores slows, and extends on takedown" {
    var r = try yiRig();
    defer r.deinit();
    const st_before = c.st(r.g, r.me).?.*;
    r.cast(3, .{ .x = 6400, .y = 7000 });
    r.run(0.05);
    const st_after = c.st(r.g, r.me).?.*;
    try c.std.testing.expect(st_after.ms > st_before.ms * 1.40 and st_after.as_pct >= st_before.as_pct + 0.79 and hasYiField(&r, 3, false) and !c.applyCc(r.g, r.foe, r.me, .slow, 2.0, 0.5) and !r.hasBuff(r.me, .slow));
    const r_left = c.hero(r.g, r.me).?.kit.dyn.f[4];
    c.hp(r.g, r.foe).?.hp = 10;
    r.g.hit(.{ .src = r.me, .dst = r.foe, .amount = 100, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.tick();
    try c.std.testing.expect(c.hero(r.g, r.me).?.kit.dyn.f[4] > r_left + 6.0);
}

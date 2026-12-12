const c = @import("common.zig");

pub const def: c.data.HeroDef = .{
    .name = "贾克斯",
    .title = "武器大师",
    .role = "近战 · 战士",
    .lore = "夜灯照长锋，百般兵器皆在手中；愈战愈疾，攻守随心。",
    .passive = .{ "无尽攻击", "普攻叠加攻速（最多 8 层）；河道闲置垂钓获金币与短暂法强" },
    .base = .{ .hp = 665, .mp = 339, .hp_regen = 1.7, .mp_regen = 1.5, .ad = 68, .armor = 36, .mr = 32, .attack_speed = 0.638, .ms = 350, .range = 125 },
    .per = .{ .hp = 103, .mp = 52, .hp_regen = 0.11, .mp_regen = 0.14, .ad = 4.25, .armor = 4.2, .mr = 2.05, .as_pct = 0.034 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .abilities = .{
        .{ .name = "跳斩", .desc = "突进至目标单位或眼位，对敌方目标造成 65–225 (+100% 额外攻击) 物理伤害；突进期间可施法", .kind = .special, .style = .dash_strike, .cd = 8, .cd_per = 0.5, .mana = 65, .dmg = 65, .dmg_per = 40, .dtype = .physical, .range = 700, .windup = 0, .recover = 0 },
        .{ .name = "强化", .desc = "重置普攻并强化 10 秒内下次普攻(+50 射程)或跳斩，附 50–190 (+60% 法强) 额外魔法伤害（对建筑减半）", .kind = .special, .style = .buff_haste, .cd = 7, .cd_per = 1, .mana = 30, .dmg = 50, .dmg_per = 35, .ap = 0.60, .dtype = .magic, .windup = 0, .recover = 0 },
        .{ .name = "反击风暴", .desc = "2 秒闪避非防御塔普攻且受英雄范围技伤降 25%；1 秒后可再施放或期满震击眩晕 1 秒并按闪避数增伤", .kind = .special, .style = .zone_magic, .cd = 17, .cd_per = 2, .mana = 50, .dmg = 40, .dmg_per = 30, .ap = 0.70, .dtype = .magic, .radius = 375, .windup = 0, .recover = 0, .cc = .stun, .cc_amt = 1, .cc_dur = 1.0 },
        .{ .name = "宗师之威", .desc = "被动：每第 3 次普攻附魔伤（开启后每第 2 次）；主动：挥击造成魔伤，命中英雄获双抗与体型", .kind = .special, .style = .ult_burst, .cd = 110, .cd_per = 10, .mana = 100, .dmg = 100, .dmg_per = 75, .ap = 1.00, .dtype = .magic, .radius = 375, .windup = 0.25, .recover = 0.10 },
    },
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .sundered_sky, .steraks_gage, .deaths_dance, .botrk },
};

const base_hero_radius: f32 = 65.0;
fn rankF(rank: u8) f32 {
    return @floatFromInt(rank -| 1);
}
fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * rankF(h.level)));
}
fn rankDmg(base: f32, per: f32, rank: u8, st: c.data.Stats) f32 {
    return base + per * rankF(rank) + 0.60 * st.ap;
}
fn rStackThreshold(d: *const c.kits.DynState) u8 {
    return if (d.f[4] > 0) 1 else 2;
}
fn readyWR(h: *const c.comp.Hero) struct { bool, bool } {
    const d = c.dynConst(h);
    return .{ d.u[0] == 1, h.rank[3] > 0 and d.u[5] >= rStackThreshold(d) };
}
const LeapTarget = struct { ent: c.Entity, pos: c.Vec2, is_enemy: bool };
fn findLeapTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) ?LeapTarget {
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const ref = cursor orelse my_pos;
    var best: ?LeapTarget = null;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const is_enemy = u.team != my_team;
        if (r.e.eql(e) or !u.alive or u.kind.structure() or c.kits.realmIsolated(g, e, r.e) or (is_enemy and !g.aimable(r.e, my_team))) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) > 700 + u.radius) continue;
        const score = p.dist(ref);
        if (score < best_score) {
            best_score = score;
            best = .{ .ent = r.e, .pos = p, .is_enemy = is_enemy };
        }
    }
    for (g.wards.list) |w| {
        if (!w.active or w.p.dist(my_pos) > 700) continue;
        const score = w.p.dist(ref);
        if (score < best_score) {
            best_score = score;
            best = .{ .ent = .none, .pos = w.p, .is_enemy = false };
        }
    }
    return best;
}
fn deliverQImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero, tgt: c.Entity, q_dmg: f32) void {
    const d = c.dyn(h);
    const was_w = d.u[0] == 1;
    g.hit(.{ .src = e, .dst = tgt, .amount = q_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
    if (was_w) {
        g.hit(.{ .src = e, .dst = tgt, .amount = rankDmg(50.0, 35.0, d.u[1], c.statsOf(g, e)), .dtype = .magic, .flags = .{ .ability = true }, .style = .buff_haste });
        d.u[0] = 0;
        d.f[0] = 0;
    }
    const t_pos = c.posOf(g, tgt);
    g.emit(.{ .area = .{ .p = t_pos, .dir = t_pos.sub(c.posOf(g, e)).angle(), .radius = 160.0, .a = &def.abilities[0], .src = e, .variant = if (was_w) 1 else 0 } });
    if (c.ord(g, e)) |o| if (g.aimable(tgt, c.teamOf(g, e))) {
        o.* = .{ .kind = .attack, .target = tgt };
    };
}
fn fireCounterStrike(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const mult = 1.0 + 0.20 * @as(f32, @floatFromInt(@min(d.u[4], 5)));
    d.u[2] = 0;
    d.u[4] = 0;
    d.f[1..3].* = .{ 0, 0 };
    g.fields.clearSlot(g, e, 2);
    const pos = c.posOf(g, e);
    const st = c.statsOf(g, e);
    const base_dmg = 40.0 + 30.0 * rankF(d.u[3]) + 0.70 * st.ap;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, 375, .{}).slice()) |dst| {
        const thp = c.hp(g, dst) orelse continue;
        g.hit(.{ .src = e, .dst = dst, .amount = (base_dmg + 0.03 * thp.max) * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.applyCc(g, e, dst, .stun, 1.0, 1.0);
    }
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 375, .a = &def.abilities[2], .src = e } });
    if (c.ord(g, e)) |o| if (o.kind == .idle) {
        const ne = c.nearestEnemy(g, e, pos, st.range + extraRange(h) + base_hero_radius);
        if (!ne.isNone()) o.* = .{ .kind = .attack, .target = ne };
    };
}
fn clearRBonus(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.f[4..7].* = .{ 0, 0, 0 };
    if (c.unit(g, e)) |u| u.radius = base_hero_radius;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    if (d.u[0] == 1 and c.tickWindow(&d.f[0])) d.u[0] = 0;
    if (d.u[5] > 0 and c.tickWindow(&d.f[3])) d.u[5] = 0;
    if (c.tickWindow(&d.f[4])) clearRBonus(g, e, d);
    if (d.u[6] == 1 and (c.mov(g, e) == null or c.mov(g, e).?.dash_t <= 0)) {
        d.u[6] = 0;
        const tgt = d.ent[0];
        d.ent[0] = .none;
        if (!tgt.isNone() and g.targetable(tgt, c.teamOf(g, e)) and c.posOf(g, e).dist(c.posOf(g, tgt)) <= 220.0 + c.radiusOf(g, tgt)) deliverQImpact(g, e, h, tgt, d.f[9]);
    }
    if (d.u[2] == 1) {
        var dodged_now: u8 = 0;
        const my_team = c.teamOf(g, e);
        var aq = g.w.query(&.{ .attack, .unit, .buffs });
        while (aq.next()) |r| dodged_now +|= @intFromBool(r.get(.unit).alive and r.get(.unit).team != my_team and r.get(.unit).kind != .tower and r.get(.attack).proj_speed <= 0 and r.get(.attack).target.eql(e) and r.get(.attack).anim > 0.999 and !r.get(.buffs).has(.blind));
        for (g.w.dead.items) |pe| {
            const pr = g.w.get(pe, .proj) orelse continue;
            if (pr.flags.basic and pr.target.eql(e) and (c.unit(g, pr.src) == null or c.unit(g, pr.src).?.kind != .tower)) dodged_now +|= 1;
        }
        if (dodged_now > 0) {
            d.u[4] = @min(5, d.u[4] +| dodged_now);
            g.fx(c.posOf(g, e), .{ .kind = .ring, .dur = 0.22, .radius = 125.0, .team = my_team, .color = c.style.ui.mp });
        }
        d.f[2] += c.dt;
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) fireCounterStrike(g, e, h);
    }
    const fpos = c.posOf(g, e);
    const fm = c.mov(g, e) orelse return;
    if (c.game.map.terrain.water(fpos.mul(1.0 / c.game.map.unit_per_m)) >= 0.0 or g.time - (c.hp(g, e) orelse return).last_hit < 10.0 or h.aggro_until > g.time or fm.moving or fm.dash_t > 0 or (c.ord(g, e) orelse return).kind != .idle or h.cast.slot < 4 or (c.atk(g, e) orelse return).windup > 0) {
        d.f[7..9].* = .{ 0, 0 };
        return;
    }
    d.f[7] += c.dt;
    if (d.f[7] < 10.0) return;
    d.f[8] += c.dt;
    if (d.f[8] >= 15.0) {
        d.f[8] -= 15.0;
        const amt: f32 = if (g.prng.random().float(f32) < 0.05) 10.0 else 1.0;
        g.giveGold(e, amt, fpos);
        c.addBuff(g, e, .{ .kind = .stats, .stats = .{ .ap = amt }, .time = 5.0 });
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.stacks.count > 0) s.as_pct += @as(f32, @floatFromInt(d.stacks.count)) * c.effect.levelLerp(h.level, 0.05, 0.14);
    if (d.f[4] > 0) {
        s.armor += d.f[5];
        s.mr += d.f[6];
    }
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).u[0] == 1) 50.0 else 0.0;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 2) (if (c.dynConst(h).u[2] == 1) 0 else c.manaLinear(h.rank[2], 50.0, 10.0)) else c.slotMana(h, slot);
}
pub fn canCastDuringDash(_: *const c.comp.Hero, _: u8) bool {
    return true;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, _: *c.comp.Hero, slot: u8) void {
    if (slot == 3) g.fx(c.posOf(g, e), .{ .kind = .telegraph_ring, .dur = def.abilities[3].windup, .radius = 375, .team = c.teamOf(g, e), .color = c.style.gold });
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    const w_ready, const r_ready = readyWR(h);
    return w_ready or r_ready;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = c.statsOf(g, e);
    const w_ready, const r_ready = readyWR(h);
    const magic = (if (w_ready) rankDmg(50.0, 35.0, d.u[1], st) else 0) + (if (r_ready) rankDmg(75.0, 55.0, h.rank[3], st) else 0);
    return if (r_ready) .{ .magic_bonus = magic, .hit_style = .ult_burst, .instant = true, .vfx_slot = 3, .vfx_variant = 1 } else if (w_ready) .{ .magic_bonus = magic, .hit_style = .buff_haste, .instant = true, .vfx_slot = 1, .vfx_variant = 0 } else .{ .magic_bonus = magic };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    const st = c.statsOf(g, e);
    const is_struct = if (c.unit(g, target)) |tu| tu.kind.structure() else false;
    _ = d.stacks.add(8, 2.0);
    const w_ready, const r_ready = readyWR(h);
    if (w_ready and r_ready) {
        const mp = c.posOf(g, e);
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = mp, .dir = tp.sub(mp).angle(), .radius = tp.dist(mp), .a = &def.abilities[1], .src = e, .variant = 0 } });
    }
    if (w_ready) {
        if (is_struct) g.hit(.{ .src = e, .dst = target, .amount = rankDmg(50.0, 35.0, d.u[1], st) * 0.5, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_haste });
        d.u[0] = 0;
        d.f[0] = 0;
    }
    if (r_ready) {
        if (is_struct) g.hit(.{ .src = e, .dst = target, .amount = rankDmg(75.0, 55.0, h.rank[3], st) * 0.5, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
        d.u[5] = 0;
        d.f[3] = 0;
    } else if (h.rank[3] > 0) {
        d.u[5] = @min(2, d.u[5] + 1);
        d.f[3] = 2.0;
    }
}
pub fn blocksDamage(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, src: c.Entity) bool {
    if (c.dynConst(h).u[2] == 0) return false;
    if (c.unit(g, src)) |su| if (su.kind == .tower) return false;
    var has_basic = false;
    for (g.damage.items) |ev| if (ev.src.eql(src) and ev.dst.eql(dst)) {
        if (ev.flags.ability) return false;
        has_basic = has_basic or ev.flags.basic;
    };
    return has_basic;
}
fn isAoeStyle(g: *const c.Game, src: c.Entity, st: c.data.Style) bool {
    const sh = c.hero(g, src) orelse return false;
    const hd = c.data.hero(sh.kind);
    for (hd.abilities) |a| if (a.style == st) return a.kind == .cone or a.kind == .nova or a.kind == .zone or a.explode > 0 or a.pierce or ((a.kind == .dash or a.kind == .special) and a.radius > 0);
    if (hd.alt_abilities) |alts| for (alts) |a| if (a.style == st) return a.kind == .cone or a.kind == .nova or a.kind == .zone or a.explode > 0 or a.pierce or ((a.kind == .dash or a.kind == .special) and a.radius > 0);
    return false;
}
pub fn damageMult(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    if (c.dynConst(h).u[2] == 0) return 1.0;
    for (g.damage.items) |ev| {
        if (!ev.dst.eql(dst) or !ev.flags.ability or !g.w.has(ev.src, .hero)) continue;
        if (ev.style == null or isAoeStyle(g, ev.src, ev.style.?)) return 0.75;
        for (g.events.items) |ge| if (ge == .area and ge.area.src.eql(ev.src)) return 0.75;
    }
    return 1.0;
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[2] = 0;
    d.u[6] = 0;
    clearRBonus(g, e, d);
    g.fields.clearSlot(g, e, 2);
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 0) findLeapTarget(g, e, cursor) != null else true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 2 or d.u[2] == 0) return false;
    if (d.f[2] >= 1.0) fireCounterStrike(g, e, h);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const rf = rankF(ctx.spell.rank);
    switch (ctx.spell.origin_slot) {
        0 => {
            const lt = findLeapTarget(ctx.g, ctx.e, ctx.cursor) orelse return;
            const q_dmg = 65.0 + 40.0 * rf + bonusAd(ctx.h, ctx.stats);
            if (lt.pos.dist(c.posOf(ctx.g, ctx.e)) <= 80.0) {
                if (lt.is_enemy and !lt.ent.isNone() and ctx.g.targetable(lt.ent, c.teamOf(ctx.g, ctx.e))) deliverQImpact(ctx.g, ctx.e, ctx.h, lt.ent, q_dmg);
                return;
            }
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = lt.pos, .range = 700, .speed = 1600.0, .slot = 0, .wall_mode = .cross_if_landable, .arc_h = 2.2 })) {
                d.u[6] = 1;
                d.ent[0] = if (lt.is_enemy) lt.ent else .none;
                d.pt[0] = lt.pos;
                d.f[9] = q_dmg;
            }
        },
        1 => {
            d.u[0..2].* = .{ 1, ctx.spell.rank };
            d.f[0] = 10.0;
            if (c.atk(ctx.g, ctx.e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        2 => {
            d.u[2..5].* = .{ 1, ctx.spell.rank, 0 };
            d.f[1..3].* = .{ 2.0, 0.0 };
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            _ = c.spawnZone(ctx.g, ctx.e, c.posOf(ctx.g, ctx.e), 375, 2.0, .{ .slot = 2, .follow_owner = true });
        },
        3 => {
            const pos = c.posOf(ctx.g, ctx.e);
            const r_dmg = 100.0 + 75.0 * rf + 1.00 * ctx.stats.ap;
            var hero_hits: u8 = 0;
            for (c.effect.queryCircle(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), pos, 375, .{}).slice()) |dst| {
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = r_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
                if (c.unit(ctx.g, dst)) |tu| hero_hits += @intFromBool(tu.kind == .hero);
            }
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 375, .a = ctx.spell.def, .src = ctx.e } });
            const f5 = if (hero_hits >= 1) (45.0 + 15.0 * rf + 0.40 * bonusAd(ctx.h, ctx.stats)) + (15.0 + 5.0 * rf + 0.10 * bonusAd(ctx.h, ctx.stats)) * @as(f32, @floatFromInt(hero_hits - 1)) else 0;
            d.f[4..7].* = .{ 8.0, f5, f5 * 0.60 };
            if (c.unit(ctx.g, ctx.e)) |u| u.radius = base_hero_radius * 1.10;
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (ctx.dist > ctx.st.range + 50.0) c.aiTarget(ctx, 700) else false,
        1 => c.aiSelf(ctx, ctx.st.range + 120.0),
        2 => if (d.u[2] == 0) c.aiSelf(ctx, 415) else if (d.u[2] == 1 and d.f[2] >= 1.0 and (ctx.dist > 300.0 or ctx.ehp.hp < ctx.ehp.max * 0.35)) c.aiSelf(ctx, 375) else false,
        3 => if (my_hp.hp < my_hp.max * 0.85 or ctx.ehp.hp < ctx.ehp.max * 0.65) c.aiSelf(ctx, 375) else false,
        else => false,
    };
}
fn hasEField(g: *c.Game, owner: c.Entity, follow: bool) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.slot == 2 and f.owner.eql(owner) and (!follow or f.follow_owner)) return true;
    return false;
}
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) f32 {
    const before = r.foeHp(r.foe);
    r.cast(s, at);
    if (sec <= 0) r.tick() else r.run(sec);
    return before - r.foeHp(r.foe);
}
fn swing(r: *c.Rig, sec: f32) f32 {
    const before = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(sec);
    r.stop();
    return before - r.foeHp(r.foe);
}
fn resetState(r: *c.Rig, wait_s: f32, foe_x: ?f32) void {
    if (wait_s > 0) r.run(wait_s);
    c.hp(r.g, r.me).?.hp = c.st(r.g, r.me).?.hp;
    c.hp(r.g, r.foe).?.hp = c.st(r.g, r.foe).?.hp;
    r.fullMp();
    if (foe_x) |fx| r.foeAt(fx, 7000);
}
const expect = c.std.testing.expect;
test "jax P Q W E R" {
    var r = try c.Rig.init(.jax);
    defer r.deinit();
    r.maxFoe();
    c.hero(r.g, r.foe).?.mp = c.st(r.g, r.foe).?.mp;
    resetState(&r, 0, 6520);
    const h = c.hero(r.g, r.me).?;
    const base_as = c.st(r.g, r.me).?.as_pct;
    _ = swing(&r, 7.05);
    try expect(h.kit.dyn.stacks.count == 8 and c.st(r.g, r.me).?.as_pct >= base_as + 1.10);
    r.run(2.2);
    try expect(h.kit.dyn.stacks.count == 0);
    resetState(&r, 0, null);
    c.atk(r.g, r.me).?.cd = 1.0;
    _ = go(&r, 1, r.myPos(), 0);
    const w_mod = modifyBasicAttack(r.g, r.me, h, r.foe);
    try expect(c.atk(r.g, r.me).?.cd <= 0 and extraRange(h) == 50 and w_mod.instant and w_mod.vfx_slot == 1 and w_mod.hit_style.? == .buff_haste);
    try expect(swing(&r, 0.55) > 150 and h.kit.dyn.u[0] == 0);
    resetState(&r, 2.2, null);
    const st0 = c.st(r.g, r.me).?.*;
    const r_hp0 = r.foeHp(r.foe);
    _ = go(&r, 3, r.myPos(), 0);
    var saw_r_fx = false;
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| saw_r_fx = saw_r_fx or (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 375);
    try expect(saw_r_fx);
    r.run(0.45);
    try expect(r.foeHp(r.foe) < r_hp0 - 100 and c.st(r.g, r.me).?.armor >= st0.armor + 70 and c.st(r.g, r.me).?.mr >= st0.mr + 40 and rStackThreshold(&h.kit.dyn) == 1);
    _ = swing(&r, 0.5);
    const r_mod = modifyBasicAttack(r.g, r.me, h, r.foe);
    try expect(h.kit.dyn.u[5] == 1 and r_mod.instant and r_mod.vfx_slot == 3 and r_mod.vfx_variant == 1);
    try expect(swing(&r, 1.3) > 100 and h.kit.dyn.u[5] == 0);
    resetState(&r, 6.0, null);
    for (0..5) |_| r.g.command(r.foe, .{ .level = 0 });
    const hp_before_no_e = r.myHp();
    r.castAt(r.foe, 0, r.myPos());
    r.run(0.70);
    const dmg_no_e = hp_before_no_e - r.myHp();
    try expect(dmg_no_e > 50);
    const fh = c.hero(r.g, r.foe).?;
    fh.cd[0] = 0;
    fh.mp = c.st(r.g, r.foe).?.mp;
    const hp_before_e = r.myHp();
    r.cast(2, r.myPos());
    r.castAt(r.foe, 0, r.myPos());
    r.tick();
    try expect(hasEField(r.g, r.me, true));
    r.run(0.45);
    try expect(hp_before_e - r.myHp() < dmg_no_e * 0.85);
    r.run(0.25);
    const hp_before_dodge = r.myHp();
    r.g.command(r.foe, .{ .attack = r.me });
    r.run(0.55);
    r.g.command(r.foe, .stop);
    try expect(r.myHp() >= hp_before_dodge - 1 and h.kit.dyn.u[4] >= 1);
    try expect(go(&r, 2, r.myPos(), 0.1) > 100 and !hasEField(r.g, r.me, false) and r.hasBuff(r.foe, .stun));
    resetState(&r, 1.1, 6900);
    const q_hp0 = r.foeHp(r.foe);
    _ = go(&r, 0, r.foePos(), 0);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.5);
    var saw_q_area = false;
    for (0..30) |_| {
        r.tick();
        for (r.g.events.items) |ev| saw_q_area = saw_q_area or (ev == .area and ev.area.src.eql(r.me) and ev.area.a == &def.abilities[0]);
    }
    r.stop();
    try expect(saw_q_area and r.myPos().dist(r.foePos()) < 160 and r.foeHp(r.foe) < q_hp0);
    h.cd[0] = 0;
    r.g.command(r.me, .{ .place_ward = .{ .x = 7350, .y = 7000 } });
    r.tick();
    const before_ward = r.myPos().x;
    _ = go(&r, 0, .{ .x = 7350, .y = 7000 }, 0.45);
    try expect(r.myPos().x > before_ward + 200);
}

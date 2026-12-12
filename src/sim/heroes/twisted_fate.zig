const c = @import("common.zig");

const K = .{ .w_win = @as(f32, 6.0), .red_r = @as(f32, 250.0), .q_spread = @as(f32, 0.35), .q_spd = @as(f32, 1000.0), .q_w = @as(f32, 45.0), .r_chan = @as(f32, 1.5), .r_gate_r = @as(f32, 120.0), .destiny_mark = @as(f32, 742.0) };
const Card = enum(u8) { none = 0, blue = 1, red = 2, gold = 3 };

pub const def: c.data.HeroDef = .{
    .name = "崔斯特",
    .title = "卡牌大师",
    .role = "法师 · 射手",
    .lore = "游走于月光牌局间的秘术赌徒，以命运骰与三色魔牌掌控战局。",
    .passive = .{ "命运骰", "击杀敌人时额外获得 1–6 金币加成。" },
    .base = .{ .hp = 604, .mp = 333, .hp_regen = 1.1, .mp_regen = 1.6, .ad = 52, .armor = 21, .mr = 30, .attack_speed = 0.651, .ms = 330, .range = 525 },
    .per = .{ .hp = 108, .mp = 39, .hp_regen = 0.12, .mp_regen = 0.16, .ad = 3.3, .armor = 4.35, .mr = 1.3, .as_pct = 0.03 },
    .projectile_speed = 1500,
    .visual_base = .fiora,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .ionian_boots, .zhonyas, .rabadons, .void_staff, .liandrys },
    .abilities = .{
        .{ .name = "万能牌", .desc = "向目标方向投掷三张扇形穿透卡牌，造成 60/105/150/195/240 (+50% 额外AD)(+85% AP) 魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 6.0, .cd_per = 0.25, .mana = 60, .dmg = 60, .dmg_per = 45, .ap = 0.85, .dtype = .magic, .range = 1450, .radius = K.q_w, .speed = K.q_spd, .pierce = true, .windup = 0.25, .recover = 0.15 },
        .{ .name = "选牌", .desc = "在蓝/红/金牌间轮换并再次施放锁定，强化下次普攻：蓝牌回蓝、红牌范围减速、金牌眩晕。", .kind = .special, .style = .buff_shield, .cd = 6.0, .mana = 50, .dmg = 40, .dmg_per = 20, .ad = 1.0, .ap = 1.0, .dtype = .magic, .range = 325, .radius = K.red_r, .windup = 0, .recover = 0 },
        .{ .name = "叠加", .desc = "被动：获得 15–55% 攻速；每叠满 3 层，下次普攻附加 65–165 (+20% 额外AD)(+40% AP) 魔法伤害。", .kind = .self_buff, .style = .buff_haste, .cd = 0, .mana = 0, .dmg = 65, .dmg_per = 25, .ap = 0.40, .dtype = .magic },
        .{ .name = "命运", .desc = "显形所有敌方英雄 6/8/10 秒，并可再次施放经 1.5 秒引导传送至全图目标位置。", .kind = .special, .style = .ult_control, .cd = 170, .cd_per = 30, .mana = 100, .range = 20000, .radius = 5500, .windup = 0, .recover = 0 },
    },
};

fn ticksFromSec(sec: f32) u16 {
    return @max(1, @as(u16, @intFromFloat(@round(sec / c.dt))));
}
fn wState(h: *const c.comp.Hero) u8 {
    return @intCast(c.dynConst(h).u[0] & 3);
}
fn wCard(h: *const c.comp.Hero) Card {
    return @fromBackingInt(@intCast(@as(u8, @intCast((c.dynConst(h).u[0] >> 2) & 3))));
}
fn setW(h: *c.comp.Hero, state: u8, card: Card) void {
    c.dyn(h).u[0] = (state & 3) | ((@backingInt(card) & 3) << 2);
}
fn clearW(h: *c.comp.Hero, d: *c.kits.DynState) void {
    setW(h, 0, .none);
    setTimer(d, 1, 2, 0);
    d.u[3] = 0;
}
fn getTimer(d: *const c.kits.DynState, lo: usize, hi: usize) u16 {
    return @as(u16, @intCast(d.u[lo])) + @as(u16, @intCast(d.u[hi])) * 100;
}
fn setTimer(d: *c.kits.DynState, lo: usize, hi: usize, ticks: u16) void {
    const capped = @min(ticks, 9999);
    d.u[lo] = @intCast(capped % 100);
    d.u[hi] = @intCast(capped / 100);
}
fn startSlotCd(h: *c.comp.Hero, slot: u8, st: c.data.Stats) void {
    const cd_val = def.abilities[slot].cooldown(@max(1, h.rank[slot]), st);
    h.cd[slot] = cd_val;
    h.cd_max[slot] = @max(0.1, cd_val);
}
fn isDestinyMark(caster: c.Entity, bx: c.comp.Buff) bool {
    return bx.kind == .stats and bx.src.eql(caster) and @abs(bx.value - K.destiny_mark) < 0.02;
}
fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn wCardMagicDmg(card: Card, rank: u8, st: c.data.Stats) f32 {
    const r = @as(f32, @floatFromInt(@max(1, rank) - 1));
    return switch (card) {
        .blue => (40.0 + 20.0 * r) + st.ap * 1.0,
        .red => (30.0 + 15.0 * r) + st.ap * 0.7,
        .gold => (15.0 + 7.5 * r) + st.ap * 0.5,
        .none => 0,
    };
}
fn revealEnemyHeroes(g: *c.Game, caster: c.Entity, team: u8, dur: f32, emit_eye: bool) void {
    for (g.heroes[1 - team]) |fe| if (g.aliveUnit(fe)) |u| {
        u.reveal = @max(u.reveal, dur);
        if (c.buf(g, fe)) |bf| {
            var found = false;
            for (&bf.list) |*bx| if (isDestinyMark(caster, bx.*)) {
                bx.time = @max(bx.time, dur);
                bx.dur = @max(bx.dur, dur);
                found = true;
                break;
            };
            if (!found) bf.add(.{ .kind = .stats, .value = K.destiny_mark, .time = dur, .dur = dur, .src = caster });
        }
        if (emit_eye) g.emit(.{ .area = .{ .p = c.posOf(g, fe), .dir = 0, .radius = 110, .a = &def.abilities[3], .src = caster, .variant = 1 } });
    };
}
fn clearDestinyMarks(g: *c.Game, caster: c.Entity, team: u8) void {
    for (g.heroes[1 - team]) |fe| if (c.buf(g, fe)) |bf| {
        var changed = false;
        for (&bf.list) |*bx| if (isDestinyMark(caster, bx.*)) {
            bx.* = .{};
            changed = true;
        };
        if (changed) bf.settle();
    };
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const r = @as(f32, @floatFromInt(@max(1, h.rank[@min(slot, 3)]) - 1));
    return switch (slot) {
        0 => 60.0 + 10.0 * r,
        1 => if (wState(h) == 1) 0 else 50.0 + 5.0 * r,
        3 => if (c.dynConst(h).u[5] != 0) 0 else 100.0,
        else => 0,
    };
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[2] > 0) s.as_pct += ([5]f32{ 0.15, 0.25, 0.35, 0.45, 0.55 })[c.rankIdx(h.rank[2], 5)];
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return switch (slot) {
        1 => wState(h) != 2,
        2 => false,
        3 => c.dynConst(h).u[5] <= 1,
        else => true,
    };
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return wState(h) == 2 or (h.rank[2] > 0 and c.dynConst(h).u[4] >= 3);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const st = c.statsOf(g, e);
    var mod: c.kit_api.BasicAttackMod = .{};
    if (wState(h) == 2) {
        const card = wCard(h);
        mod.magic_bonus += wCardMagicDmg(card, @max(1, h.rank[1]), st);
        mod.hit_style = .buff_shield;
        mod.vfx_slot = 1;
        mod.vfx_variant = @backingInt(card);
    }
    const e_ready = h.rank[2] > 0 and c.dynConst(h).u[4] >= 3;
    if (e_ready) mod.magic_bonus += (65.0 + 25.0 * @as(f32, @floatFromInt(h.rank[2] - 1))) + 0.20 * bonusAd(h, st) + 0.40 * st.ap;
    if (mod.vfx_slot == 255) {
        mod.vfx_slot = 2;
        if (e_ready) mod.hit_style = .buff_haste else mod.vfx_variant = 1;
    }
    return mod;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (wState(h) == 2) {
        const card = wCard(h);
        const wr = @max(1, h.rank[1]);
        const wrf = @as(f32, @floatFromInt(wr - 1));
        const st = c.statsOf(g, e);
        clearW(h, d);
        switch (card) {
            .blue => {
                h.mp = @min(st.mp, h.mp + 70.0 + 20.0 * wrf);
                g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 90, .a = &def.abilities[1], .src = e, .variant = 1 } });
            },
            .red => {
                const tp = c.posOf(g, target);
                const splash = st.ad + wCardMagicDmg(.red, wr, st);
                for (c.effect.queryCircle(g, e, c.teamOf(g, e), tp, K.red_r, .{}).slice()) |dst| {
                    _ = c.applyCc(g, e, dst, .slow, 2.5, 0.30 + 0.05 * wrf);
                    if (!dst.eql(target)) g.hit(.{ .src = e, .dst = dst, .amount = splash, .dtype = .magic, .flags = .{ .ability = true }, .style = .buff_shield, .variant = 2 });
                }
                g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = K.red_r, .a = &def.abilities[1], .src = e, .variant = 2 } });
            },
            .gold => {
                _ = c.applyCc(g, e, target, .stun, 1.0 + 0.25 * wrf, 0);
                g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = 0, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 3 } });
            },
            .none => {},
        }
    }
    if (h.rank[2] > 0) d.u[4] = if (d.u[4] >= 3) 0 else d.u[4] + 1;
}
pub fn onKill(g: *c.Game, killer: c.Entity, _: *c.comp.Hero, victim: c.Entity, _: c.data.UnitKind) void {
    const r = g.prng.random().intRangeAtMost(u8, 0, 9);
    g.giveGold(killer, @floatFromInt(if (r >= 5) 6 else r + 1), c.posOf(g, victim));
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const dmg = 60.0 + 45.0 * @as(f32, @floatFromInt(@max(1, ctx.spell.rank) - 1)) + 0.50 * bonusAd(ctx.h, ctx.stats) + 0.85 * ctx.stats.ap;
            const base_ang = c.dirTo(pos, ctx.cursor).angle();
            const rad = c.radiusOf(ctx.g, ctx.e);
            for ([3]f32{ base_ang - K.q_spread, base_ang, base_ang + K.q_spread }, [3]u8{ 1, 2, 2 }) |ang, v| {
                const dir = c.Vec2.fromAngle(ang);
                _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, dmg, .{ .start = pos.add(dir.mul(rad)), .dir = dir, .speed = K.q_spd, .width = K.q_w, .pierce = true, .vfx_variant = v });
            }
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = base_ang, .radius = 110, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        1 => if (wState(ctx.h) == 0) {
            setW(ctx.h, 1, .blue);
            setTimer(d, 1, 2, ticksFromSec(K.w_win));
            d.u[3] = 0;
            ctx.h.cd[1] = 0;
        } else if (wState(ctx.h) == 1) {
            const locked = if (wCard(ctx.h) == .none) Card.blue else wCard(ctx.h);
            setW(ctx.h, 2, locked);
            setTimer(d, 1, 2, ticksFromSec(K.w_win));
            d.u[3] = 0;
            startSlotCd(ctx.h, 1, ctx.stats);
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 80, .a = ctx.spell.def, .src = ctx.e, .variant = @as(u8, 10) + @backingInt(locked) } });
        },
        3 => if (d.u[5] == 0) {
            const dur = 6.0 + 2.0 * @as(f32, @floatFromInt(@max(1, ctx.spell.rank) - 1));
            d.u[5] = 1;
            setTimer(d, 6, 7, ticksFromSec(dur));
            revealEnemyHeroes(ctx.g, ctx.e, team, dur, true);
            ctx.h.cd[3] = 0;
        } else if (d.u[5] == 1) {
            d.u[5] = 2;
            startSlotCd(ctx.h, 3, ctx.stats);
            const dst = ctx.g.nav.snap(ctx.cursor);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            if (c.spawnZone(ctx.g, ctx.e, dst, K.r_gate_r, K.r_chan, .{ .slot = 3 })) |zf| zf.dir = c.dirTo(pos, dst).angle();
            ctx.g.fx(dst, .{ .kind = .telegraph_ring, .dur = K.r_chan, .radius = K.r_gate_r, .team = team, .color = ctx.spell.def.color });
            c.startChannel(ctx.h, 3, K.r_chan, dst, .none, false);
        },
        else => {},
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot != 3) return;
    const d = c.dyn(h);
    if (d.u[5] != 2) return;
    g.fields.clearSlot(g, e, 3);
    d.u[5] = if (getTimer(d, 6, 7) > 0) 3 else 0;
    const face = if (c.pos(g, e)) |p| p.face else 0;
    const dst = g.nav.snap(cursor);
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = face, .radius = K.r_gate_r, .a = &def.abilities[3], .src = e, .variant = 2 } });
    g.teleport(e, dst);
    g.emit(.{ .area = .{ .p = dst, .dir = face, .radius = K.r_gate_r + 20, .a = &def.abilities[3], .src = e, .variant = 3 } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d.f[0] == 0) {
            d.f[0] = 1;
            const pos = c.posOf(g, e);
            const base_ang = c.dirTo(pos, h.cast.at).angle();
            const q_range = def.abilities[0].range;
            for ([3]f32{ base_ang - K.q_spread, base_ang, base_ang + K.q_spread }) |ang| g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t, .radius = q_range, .width = K.q_w, .dir = ang, .to = pos.add(c.Vec2.fromAngle(ang).mul(q_range)), .team = team, .color = def.abilities[0].color });
        }
    } else d.f[0] = 0;
    const ws = wState(h);
    if (ws != 0) {
        var wt = getTimer(d, 1, 2);
        if (wt > 0) wt -= 1;
        setTimer(d, 1, 2, wt);
        if (ws == 1) {
            const cycle_ticks: u8 = @intCast(@min(250, ticksFromSec(0.5)));
            d.u[3] += 1;
            if (d.u[3] >= cycle_ticks) {
                d.u[3] = 0;
                setW(h, 1, switch (wCard(h)) {
                    .blue => .red,
                    .red => .gold,
                    .gold, .none => .blue,
                });
            }
            if (wt == 0) {
                clearW(h, d);
                startSlotCd(h, 1, c.statsOf(g, e));
            }
        } else if (ws == 2 and wt == 0) clearW(h, d);
    }
    if (d.u[5] != 0) {
        if (d.u[5] == 2 and !d.channel.active) {
            g.fields.clearSlot(g, e, 3);
            d.u[5] = if (getTimer(d, 6, 7) > 0) 3 else 0;
        }
        var rt = getTimer(d, 6, 7);
        if (rt > 0) {
            rt -= 1;
            setTimer(d, 6, 7, rt);
            revealEnemyHeroes(g, e, team, c.dt * 2.0, false);
        }
        if (rt == 0 and d.u[5] != 2) {
            if (d.u[5] == 1) startSlotCd(h, 3, c.statsOf(g, e));
            clearDestinyMarks(g, e, team);
            d.u[5] = 0;
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const ws = wState(ctx.h);
    const card = wCard(ctx.h);
    const rs = c.dynConst(ctx.h).u[5];
    return switch (ctx.slot) {
        0 => ctx.dist <= ctx.a.range * 0.90 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.25))),
        1 => ((ws == 0 and ctx.dist <= ctx.st.range + 150) or (ws == 1 and ctx.dist <= ctx.st.range + 180 and (card == .gold or (ctx.h.mp < ctx.st.mp * 0.35 and card == .blue)))) and ctx.cast(ctx.tp),
        3 => ((rs == 0 and ctx.dist > 1400 and ctx.dist <= 4500 and ctx.ehp.hp < ctx.ehp.max * 0.65) or (rs == 1 and ctx.dist > 1100 and ctx.dist <= 4500)) and ctx.cast(ctx.tp),
        else => false,
    };
}

const t = c.std.testing;
fn rigTf(fx: f32, max_foe: bool) !c.Rig {
    var r = try c.Rig.init(.twisted_fate);
    if (max_foe) r.maxFoe();
    r.foeAt(fx, 7000);
    r.fullMp();
    return r;
}
fn lockCard(r: *c.Rig, h: *c.comp.Hero, card: Card) !void {
    r.cast(1, r.foePos());
    var steps: usize = 0;
    while (wCard(h) != card and steps < 200) : (steps += 1) r.tick();
    try t.expectEqual(card, wCard(h));
    r.cast(1, r.foePos());
    r.tick();
}
fn hasField3(r: *const c.Rig) bool {
    for (&r.g.fields.list) |*fl| if (fl.kind != .none and fl.owner.eql(r.me) and fl.slot == 3 and fl.left > 0) return true;
    return false;
}
test "twisted fate Q wild cards and E stacked deck" {
    var r = try rigTf(6700, false);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const foe_hp = c.hp(r.g, r.foe).?;
    const before_hp = foe_hp.hp;
    r.cast(0, r.foePos());
    r.run(0.05);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.9);
    try t.expect(foe_hp.hp < before_hp);
    foe_hp.hp = foe_hp.max;
    r.attack(r.foe);
    var safety: usize = 0;
    while (c.dynConst(h).u[4] < 3 and safety < 300) : (safety += 1) r.tick();
    try t.expect(c.dynConst(h).u[4] == 3 and empoweredAttack(h));
    const hp_e = foe_hp.hp;
    safety = 0;
    while (c.dynConst(h).u[4] == 3 and safety < 200) : (safety += 1) r.tick();
    r.run(0.35);
    try t.expect(c.dynConst(h).u[4] == 0 and foe_hp.hp < hp_e);
}
test "twisted fate W pick a card gold stun and blue mana restore" {
    var r = try rigTf(6650, true);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const foe_hp = c.hp(r.g, r.foe).?;
    try lockCard(&r, h, .gold);
    try t.expectEqual(@as(u8, 2), wState(h));
    r.attack(r.foe);
    r.run(0.8);
    try t.expect(r.hasBuff(r.foe, .stun) and wState(h) == 0);
    r.g.command(r.me, .{ .move = r.myPos() });
    r.run(6.5);
    foe_hp.hp = foe_hp.max;
    h.mp = 120;
    try lockCard(&r, h, .blue);
    const mp_lock = h.mp;
    r.attack(r.foe);
    r.run(0.8);
    try t.expect(h.mp > mp_lock + 80);
    r.g.command(r.me, .{ .move = r.myPos() });
    r.run(6.5);
    foe_hp.hp = foe_hp.max;
    r.g.events.clearRetainingCapacity();
    try lockCard(&r, h, .red);
    r.attack(r.foe);
    r.run(0.8);
    try t.expect(r.hasBuff(r.foe, .slow) and for (r.g.events.items) |ev| {
        if (ev == .area and ev.area.src.eql(r.me) and ev.area.variant == 2 and ev.area.radius == K.red_r) break true;
    } else false);
}
test "twisted fate P loaded dice and R destiny gate teleport" {
    var r = try rigTf(7200, false);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const gold0 = h.gold;
    onKill(r.g, r.me, h, r.foe, .melee);
    try t.expect(h.gold >= gold0 + 1.0 and h.gold <= gold0 + 6.0);
    const gate_at: c.Vec2 = .{ .x = 7600, .y = 7200 };
    r.cast(3, gate_at);
    r.tick();
    try t.expect(c.dynConst(h).u[5] == 1 and c.unit(r.g, r.foe).?.reveal > 0 and for (c.buf(r.g, r.foe).?.list) |bx| {
        if (isDestinyMark(r.me, bx)) break true;
    } else false);
    r.cast(3, gate_at);
    r.tick();
    var fq = r.g.w.query(&.{.fx});
    try t.expect(hasField3(&r) and while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.r_gate_r) break true;
    } else false);
    r.run(1.7);
    try t.expect(r.myPos().dist(gate_at) < 150 and !hasField3(&r));
}

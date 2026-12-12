const c = @import("common.zig");

const K = .{ .q_tap = @as(f32, 400), .q_hook = @as(f32, 1100), .q_windup = @as(f32, 0.22), .q_chan = @as(f32, 1.0), .w_dur = @as(f32, 5.0), .w_rad = @as(f32, 650), .e_range = @as(f32, 550), .e_delay = @as(f32, 1.0), .r_range = @as(f32, 750), .r_delay = @as(f32, 0.40), .r_win = @as(f32, 20.0), .cut = @as(f32, 300) };

pub const def: c.data.HeroDef = .{
    .name = "派克",
    .title = "血港鬼影",
    .role = "刺客",
    .lore = "溺水的鱼叉手，在潮汐之下的动态账本上勾掉一个个名字。",
    .passive = .{ "水鬼的恩赐", "将额外生命值转化为攻击力，且在未被敌人看见时快速回复最近受到的灰色生命值。" },
    .base = .{ .hp = 670, .mp = 415, .hp_regen = 1.4, .mp_regen = 1.6, .ad = 62, .armor = 47, .mr = 32, .attack_speed = 0.667, .ms = 330, .range = 150 },
    .per = .{ .hp = 110, .mp = 50, .hp_regen = 0.1, .mp_regen = 0.2, .ad = 2.0, .armor = 4.7, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .deaths_dance, .spear_shojin },
    .abilities = .{
        .{ .name = "骨刺标枪", .desc = "点击进行短刺减速90%，或蓄力投掷长标枪将目标拉向派克。", .kind = .special, .style = .bolt_phys, .cd = 10, .cd_per = 0.5, .mana = 70, .dmg = 100, .dmg_per = 50, .ad = 0.75, .dtype = .physical, .range = K.q_hook, .radius = 55, .speed = 1900, .windup = 0, .recover = 0.1 },
        .{ .name = "幽潭潜行", .desc = "进入伪装状态5秒，获得随穿甲成长的衰减移速。", .kind = .special, .style = .buff_haste, .cd = 14, .cd_per = 1, .mana = 65, .windup = 0.05, .recover = 0.05, .buff_dur = K.w_dur },
        .{ .name = "魅影浪洄", .desc = "向前突进，留下一个溺水幻影在1秒后飞回以造成伤害和眩晕。", .kind = .special, .style = .dash_strike, .cd = 15, .cd_per = 1, .mana = 40, .dmg = 100, .dmg_per = 50, .ad = 1.0, .dtype = .physical, .range = K.e_range, .radius = 85, .speed = 1500, .windup = 0.05, .recover = 0.1 },
        .{ .name = "涌泉之恨", .desc = "打击十字形区域，以真实伤害斩杀低于阈值的英雄，闪烁至十字中心，共享分红金币，并在击杀时开启20秒重施放。", .kind = .special, .style = .ult_burst, .cd = 100, .cd_per = 15, .mana = 100, .range = K.r_range, .radius = 240, .dtype = .true_damage, .windup = 0, .recover = 0.1 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn armRRecast(h: *c.comp.Hero, full_cd: f32) void {
    const d = c.dyn(h);
    d.recast.arm(full_cd, K.r_win, 2);
    d.u[2] = 1;
    d.stacks.count = 1;
    h.cd[3] = 0.35;
    h.cd_max[3] = @max(1.0, full_cd);
}
fn fireHook(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2, charge_frac: f32) void {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const dmg = 100.0 + 50.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)) + 0.75 * bonusAd(h, st);
    const range = K.q_tap + (K.q_hook - K.q_tap) * c.std.math.clamp(charge_frac, 0.25, 1.0);
    const pos = c.pos(g, e).?;
    pos.face = c.dirTo(pos.p, cursor).angle();
    d.u[0] = 1;
    d.f[5] = 1.0;
    _ = c.fireBolt(g, e, cursor, &c.data.hero(h.kind).abilities[0], dmg, 1900, range, 55, false);
}
fn startR(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2, is_recast: bool) void {
    const d = c.dyn(h);
    const pos = c.pos(g, e).?;
    const dist = @min(cursor.sub(pos.p).len(), K.r_range);
    const center = pos.p.add(c.dirTo(pos.p, cursor).mul(dist));
    if (dist > 1.0) pos.face = c.dirTo(pos.p, center).angle();
    d.pt[1] = center;
    d.f[6] = K.r_delay;
    d.u[3] = 1;
    d.u[5] = @intFromBool(is_recast);
    h.cast_lock = K.r_delay + 0.10;
    g.fields.clearSlot(g, e, 3);
    _ = c.spawnZone(g, e, center, 270, K.r_delay, .{ .dtype = .true_damage, .slot = 3 });
}
fn grantYourCut(g: *c.Game, killer: c.Entity, victim: c.Entity, at: c.Vec2) void {
    g.giveGold(killer, K.cut, at);
    const u = c.unit(g, killer) orelse return;
    var best_ally: c.Entity = .none;
    if (c.hp(g, victim)) |vhp| {
        var best_t: f32 = g.time - 10.0;
        for (vhp.credits) |cr| {
            if (!cr.hero.isNone() and !cr.hero.eql(killer) and cr.time > best_t and c.teamOf(g, cr.hero) == u.team) {
                best_t = cr.time;
                best_ally = cr.hero;
            }
        }
    }
    if (best_ally.isNone()) best_ally = c.nearestAlly(g, killer, u.team, at, 1400, false);
    if (!best_ally.isNone()) g.giveGold(best_ally, K.cut, at);
}
fn executeR(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2, st: c.data.Stats, is_recast: bool) void {
    g.fields.clearSlot(g, e, 3);
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const pos = c.pos(g, e).?;
    const a = &def.abilities[3];
    const thresh = c.effect.levelLerp(h.level, 250, 550) + 0.80 * bonusAd(h, st) + 1.5 * st.lethality;
    var hit_list: [32]c.Entity = @splat(.none);
    var hit_n: usize = 0;
    for ([2]f32{ c.std.math.pi * 0.25, -c.std.math.pi * 0.25 }) |ang| {
        const start = center.sub(c.Vec2.fromAngle(ang).mul(220));
        outer: for (c.effect.queryRect(g, e, u.team, start, ang, 440, 68, .{}).slice()) |tgt| {
            for (hit_list[0..hit_n]) |prev| if (prev.eql(tgt)) continue :outer;
            if (hit_n < hit_list.len) {
                hit_list[hit_n] = tgt;
                hit_n += 1;
            }
        }
    }
    var hit_hero = false;
    var killed_hero = false;
    for (hit_list[0..hit_n]) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt)) continue;
        const tu = c.unit(g, tgt) orelse continue;
        const thp = c.hp(g, tgt) orelse continue;
        if (tu.kind == .hero) hit_hero = true;
        if (tu.kind == .hero and thp.hp <= thresh and !c.kits.untargetable(g, tgt) and !c.kits.blocksDamage(g, tgt, e)) {
            g.hit(.{ .src = e, .dst = tgt, .amount = thp.hp + thp.shield + 9999.0, .dtype = .true_damage, .flags = .{ .ability = true }, .style = a.style });
            killed_hero = true;
            grantYourCut(g, e, tgt, c.posOf(g, tgt));
        } else g.hit(.{ .src = e, .dst = tgt, .amount = thresh * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
    }
    if (hit_hero) {
        const blink_p = c.kits.clampPos(g, e, g.nav.snap(center));
        pos.p = blink_p;
        pos.prev = blink_p;
        c.movement.stop(c.mov(g, e).?);
        g.flash(blink_p, e, .blink);
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = 240, .a = a, .src = e, .variant = @intFromBool(killed_hero) } });
    const full_cd = a.cooldown(@max(1, h.rank[3]), st);
    if (killed_hero) armRRecast(h, full_cd) else {
        d.f[4] = if (hit_hero) 0.35 else 0.0;
        if (is_recast) {
            d.recast.reset();
            d.u[2] = 0;
            d.stacks.count = 0;
            h.cd[3] = full_cd;
            h.cd_max[3] = @max(1.0, full_cd);
        }
    }
}

fn clearWCamo(g: *c.Game, e: c.Entity, d: *c.kits.DynState, clear_any: bool) void {
    d.f[2] = 0;
    const u = c.unit(g, e);
    if (u != null and (clear_any or u.?.stealth == .camouflage)) u.?.stealth = .none;
    if (c.buf(g, e)) |b| b.remove(.ms);
    g.fields.clearSlot(g, e, 1);
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const natural_hp = def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level - 1));
    const bonus_hp = @max(0.0, s.hp - natural_hp);
    if (bonus_hp > 0) {
        s.hp = natural_hp;
        s.ad += bonus_hp / 14.0;
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 3 and c.dynConst(h).u[2] == 1) 0 else def.abilities[slot].mana;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (slot != 1 and d.f[2] > 0) clearWCamo(g, e, d, true);
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 0 and d.channel.active and d.channel.slot == 0) {
        if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
        const frac = (d.channel.dur - d.channel.t) / @max(0.1, d.channel.dur);
        d.channel = .{};
        fireHook(g, e, h, cursor, frac);
        return true;
    }
    if (slot == 3 and d.u[2] == 1 and d.recast.active() and h.cd[3] <= 0 and h.cast_lock <= 0 and h.rank[3] > 0) {
        if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
        const pos = c.pos(g, e).?;
        pos.face = c.dirTo(pos.p, cursor).angle();
        g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = pos.p, .dir = pos.face, .a = &def.abilities[3] } });
        startR(g, e, h, cursor, true);
        return true;
    }
    return false;
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.channel.active and d.channel.slot == 0) {
        d.channel.cursor = p;
        if (c.pos(g, e)) |pos| pos.face = c.dirTo(pos.p, p).angle();
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot == 0) fireHook(g, e, h, cursor, 1.0);
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt <= 0) return;
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    const pos = c.posOf(g, e);
    var visible_foes: u8 = 0;
    for (g.heroes[1 - u.team]) |fe| visible_foes += @intFromBool(g.aliveUnit(fe) != null and g.seen(fe, u.team) and c.posOf(g, fe).dist(pos) <= 1400);
    const share: f32 = if (visible_foes >= 2) 0.40 else 0.09;
    d.f[0] = @min(max_hp * 0.60, d.f[0] + dealt * share);
    d.f[1] = 1.0;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const st = c.st(g, e).?.*;
    c.tickDown(&d.f[1], c.dt);
    if (d.f[0] > 0 and d.f[1] <= 0 and !g.seen(e, 1 - u.team)) {
        const amt = @min(d.f[0], @max(35.0, c.hp(g, e).?.max * 0.25) * c.dt);
        _ = c.healUnit(g, e, e, amt);
        d.f[0] -= amt;
    }
    if (d.f[2] > 0) {
        c.tickDown(&d.f[2], c.dt);
        if (d.f[2] <= 0 or u.stealth != .camouflage) clearWCamo(g, e, d, false);
    }
    if (c.tickWindow(&d.f[5])) d.u[0] = 0;
    c.tickDown(&d.f[4], c.dt);
    if (d.u[4] == 1) {
        d.f[7] -= c.dt;
        if (d.f[7] <= 0) {
            d.u[4] = 0;
            d.u[0] = 0;
            const pos = c.pos(g, e).?;
            const a = &def.abilities[0];
            const dmg = 100.0 + 50.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)) + 0.75 * bonusAd(h, st);
            const dir = c.dirTo(pos.p, d.pt[2]);
            pos.face = dir.angle();
            _ = c.rectHit(g, e, pos.p, dir.angle(), K.q_tap, 70, a, dmg, .{ .kind = .slow, .dur = 1.0, .amt = 0.90 });
            g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = K.q_tap, .a = a, .src = e } });
        }
    }
    if (d.u[1] == 1) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.u[1] = 0;
            const delta = c.posOf(g, e).sub(d.pt[0]);
            const len = @max(60.0, delta.len());
            const a = &def.abilities[2];
            const dmg = 100.0 + 50.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)) + 1.0 * bonusAd(h, st);
            _ = c.rectHit(g, e, d.pt[0], delta.angle(), len, 85, a, dmg, .{ .kind = .stun, .dur = 1.25 + 0.01 * st.lethality, .amt = 1 });
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = delta.angle(), .radius = len, .a = a, .src = e } });
        }
    }
    if (d.u[3] == 1) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0) {
            d.u[3] = 0;
            executeR(g, e, h, d.pt[1], st, d.u[5] == 1);
        }
    }
    if (c.recastStep(h, 3)) {
        d.u[2] = 0;
        d.stacks.count = 0;
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.pos(ctx.g, ctx.e).?;
    switch (ctx.slot) {
        0 => if (ctx.cursor.dist(pos.p) <= 380) {
            const dir = c.dirTo(pos.p, ctx.cursor);
            pos.face = dir.angle();
            d.u[4] = 1;
            d.f[7] = K.q_windup;
            d.pt[2] = ctx.cursor;
            ctx.h.cast_lock = K.q_windup + 0.10;
            ctx.g.fx(pos.p, .{ .kind = .telegraph_rect, .dur = K.q_windup, .radius = K.q_tap, .width = 70, .dir = dir.angle(), .to = pos.p.add(dir.mul(K.q_tap)), .team = c.teamOf(ctx.g, ctx.e), .color = ctx.spell.def.color });
        } else c.startChannel(ctx.h, 0, K.q_chan, ctx.cursor, .none, true),
        1 => {
            if (c.unit(ctx.g, ctx.e)) |u| {
                u.stealth = .camouflage;
                u.reveal = 0;
            }
            d.f[2] = K.w_dur;
            c.addMs(ctx.g, ctx.e, 0.45 + 0.02 * ctx.stats.lethality, K.w_dur, true);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, pos.p, K.w_rad, K.w_dur, .{ .slot = 1, .follow_owner = true });
        },
        2 => {
            d.pt[0] = pos.p;
            d.f[3] = K.e_delay;
            d.u[1] = 1;
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = K.e_range, .speed = 1500, .wall_mode = .cross_if_landable });
        },
        3 => startR(ctx.g, ctx.e, ctx.h, ctx.cursor, false),
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    const d = c.dyn(h);
    if (d.u[0] == 1) {
        d.u[0] = 0;
        d.f[5] = 0;
        const pull = @min(550.0, c.posOf(g, dst).dist(c.posOf(g, src)) * 0.85);
        c.displaceUnit(g, dst, c.posOf(g, src), -pull);
        _ = c.applyCc(g, src, dst, .slow, 1.0, 0.90);
        g.fields.clearSlot(g, src, 0);
        if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), 1200, @max(0.35, pull / 1500.0 + 0.06), 0, .physical)) |fidx| {
            g.fields.list[fidx].slot = 0;
            g.fields.list[fidx].resolve_pull = false;
            g.fields.list[fidx].follow_owner = true;
        }
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    const d = c.dyn(h);
    if (d.f[4] > 0) {
        d.f[4] = 0;
        armRRecast(h, def.abilities[3].cooldown(@max(1, h.rank[3]), c.st(g, killer).?.*));
        grantYourCut(g, killer, victim, c.posOf(g, victim));
    }
}
fn countSlotFields(g: *c.Game, owner: c.Entity, slot: u8, tether: bool) usize {
    var n: usize = 0;
    for (g.fields.list) |f| if (f.kind != .none and (!tether or (f.kind == .tether and !f.resolve_pull)) and f.owner.eql(owner) and f.slot == slot) {
        n += 1;
    };
    return n;
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn resetPos(r: *c.Rig, mx: f32, fx: f32) void {
    r.meAt(mx, 7000);
    r.foeAt(fx, 7000);
    c.hero(r.g, r.me).?.cd = .{ 0, 0, 0, 0 };
    r.fullMp();
}
test "pyke P Q W E R" {
    const expect = c.std.testing.expect;
    const eq = c.std.testing.expectEqual;
    var r = try c.Rig.init(.pyke);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    resetPos(&r, 6000, 6300);
    const foe_hp0 = r.foeHp(r.foe);
    castRun(&r, 0, r.foePos(), 0.10);
    try eq(foe_hp0, r.foeHp(r.foe));
    r.run(0.25);
    try expect(r.foeHp(r.foe) < foe_hp0 and r.hasBuff(r.foe, .slow));
    castRun(&r, 1, r.myPos(), 0.12);
    try eq(@as(usize, 1), countSlotFields(r.g, r.me, 1, false));
    r.foeAt(6250, 7000);
    castRun(&r, 2, .{ .x = 6550, .y = 7000 }, 0.50);
    try eq(@as(usize, 0), countSlotFields(r.g, r.me, 1, false));
    try expect(!r.hasBuff(r.foe, .stun));
    r.run(0.65);
    try expect(r.hasBuff(r.foe, .stun));
    resetPos(&r, 6000, 6650);
    castRun(&r, 0, .{ .x = 6900, .y = 7000 }, 0.50);
    castRun(&r, 0, r.foePos(), 0.32);
    try eq(@as(usize, 1), countSlotFields(r.g, r.me, 0, true));
    r.run(0.35);
    try expect(r.foePos().x < 6600);
    r.run(1.0);
    resetPos(&r, 6400, 6700);
    const base_ad = c.st(r.g, r.me).?.ad;
    const base_hp = c.hp(r.g, r.me).?.max;
    r.g.giveGold(r.me, 5000, null);
    r.g.command(r.me, .{ .buy = .black_cleaver });
    r.tick();
    try expect(base_hp == c.hp(r.g, r.me).?.max and c.st(r.g, r.me).?.ad > base_ad + 35);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 400, .dtype = .physical });
    r.tick();
    try expect(c.dyn(h).f[0] > 0);
    r.foeAt(8000, 7000);
    r.cast(1, r.myPos());
    const hurt_hp = r.myHp();
    r.run(2.2);
    try expect(r.myHp() > hurt_hp);
    r.foeAt(6750, 7000);
    c.hp(r.g, r.foe).?.hp = 200;
    const gold0 = h.gold;
    castRun(&r, 3, r.foePos(), 0.15);
    try expect(countSlotFields(r.g, r.me, 3, false) == 1 and c.unit(r.g, r.foe).?.alive);
    r.run(0.35);
    try expect(countSlotFields(r.g, r.me, 3, false) == 0 and !c.unit(r.g, r.foe).?.alive and h.gold > gold0 + 250 and c.dyn(h).recast.active() and c.dyn(h).stacks.count == 1);
}

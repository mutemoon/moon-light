const c = @import("common.zig");

const K = .{ .q_min = @as(f32, 700.0), .q_max = @as(f32, 1450.0), .q_full = @as(f32, 1.5), .q_delay = @as(f32, 0.52), .q_hw = @as(f32, 70.0), .w_r = @as(f32, 1000.0), .w_out = @as(f32, 275.0), .e_r = @as(f32, 1125.0), .e_w = @as(f32, 60.0), .e_tag = @as(f32, 61.0), .r_r = @as(f32, 5000.0), .r_rad = @as(f32, 200.0), .r_delay = @as(f32, 0.55) };

pub const def: c.data.HeroDef = .{
    .name = "泽拉斯",
    .title = "远古巫灵",
    .role = "法师 · 炮台",
    .lore = "挣脱石棺枷锁的飞升巫师，以超远距离的奥术轰炸压制整片战场。",
    .passive = .{ "法力涌动", "每 16 秒强化下次普攻，命中回复 30–225 法力（命中英雄翻倍至 60–450）。" },
    .base = .{ .hp = 596, .mp = 459, .hp_regen = 1.1, .mp_regen = 1.6, .ad = 55, .armor = 22, .mr = 30, .attack_speed = 0.658, .ms = 340, .range = 525 },
    .per = .{ .hp = 104, .mp = 22, .hp_regen = 0.11, .mp_regen = 0.16, .ad = 3.0, .armor = 4.7, .mr = 1.3, .as_pct = 0.0136 },
    .projectile_speed = 2000,
    .visual_base = .fiora,
    .abilities = .{
        .{ .name = "奥术脉冲", .desc = "蓄力拉长射程（700–1450），释放奥术光束造成 75/115/155/195/235 (+90% AP) 魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 9, .cd_per = 1, .mana = 80, .dmg = 75, .dmg_per = 40, .ap = 0.90, .dtype = .magic, .range = K.q_max, .radius = K.q_hw, .windup = 0, .recover = 0 },
        .{ .name = "毁灭之眼", .desc = "召唤奥术轰击（1000 范围），造成 50/85/120/155/190 (+65% AP) 魔法伤害并减速；中心伤害 +66.7% 且减速提升至 60–80%。", .kind = .special, .style = .zone_magic, .cd = 14, .cd_per = 1, .mana = 80, .dmg = 50, .dmg_per = 35, .ap = 0.65, .dtype = .magic, .range = K.w_r, .radius = K.w_out, .delay = 0.55, .cc = .slow, .cc_amt = 0.25, .cc_dur = 2.5, .windup = 0.25, .recover = 0.10 },
        .{ .name = "冲击之球", .desc = "发射冲击法球，造成 70/100/130/160/190 (+45% AP) 魔法伤害并眩晕 0.75–2.25 秒（随飞行距离提升）。", .kind = .special, .style = .ult_control, .cd = 13, .cd_per = 0.5, .mana = 60, .dmg = 70, .dmg_per = 30, .ap = 0.45, .dtype = .magic, .range = K.e_r, .radius = K.e_w, .speed = 1400.0, .cc = .none, .cc_dur = 0, .windup = 0.20, .recover = 0.15 },
        .{ .name = "奥术风暴", .desc = "原地引导并获得 4/5/6 发超远奥术导弹（5000 范围），每发造成 170/220/270 (+45% AP) 魔法伤害；命中英雄会提升后续导弹伤害。", .kind = .special, .style = .ult_burst, .cd = 130, .cd_per = 15, .mana = 100, .dmg = 170, .dmg_per = 50, .ap = 0.45, .dtype = .magic, .range = K.r_r, .radius = K.r_rad, .windup = 0.20, .recover = 0 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .void_staff, .zhonyas },
};

fn clampToRange(origin: c.Vec2, cursor: c.Vec2, max_range: f32) c.Vec2 {
    const d = cursor.sub(origin);
    const len = d.len();
    return if (len <= max_range) cursor else origin.add(d.mul(max_range / len));
}
fn hasPendingRShots(h: *const c.comp.Hero) bool {
    for (0..3) |si| if (h.kit.dyn.u[4 + si] != 0) return true;
    return false;
}
fn setCd(h: *c.comp.Hero, slot: u8, cd: f32) void {
    h.cd[slot] = cd;
    h.cd_max[slot] = cd;
}
fn endUltimate(h: *c.comp.Hero) void {
    h.kit.dyn.u[1] = 0;
    if (!hasPendingRShots(h)) h.kit.dyn.u[3] = 0;
    h.spell.alt_cd[2..4].* = .{ 0, 0 };
    if (h.spell.charges[3].timer > 0) {
        setCd(h, 3, h.spell.charges[3].timer);
        h.spell.charges[3].timer = 0;
    }
}
fn clearQCharge(h: *c.comp.Hero, full_cd: f32) void {
    h.spell.charges[0].timer = 0;
    h.spell.charges[0].recharge = 0;
    setCd(h, 0, full_cd);
}
fn startFireQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2) void {
    const p = c.posOf(g, e);
    const range = K.q_min + (K.q_max - K.q_min) * c.std.math.clamp(h.spell.charges[0].timer / K.q_full, 0.0, 1.0);
    const dir = c.dirTo(p, cursor);
    const dir_ang = dir.angle();
    const q_def = &def.abilities[0];
    const full_cd = if (h.spell.charges[0].recharge > 0) h.spell.charges[0].recharge else q_def.cooldown(@max(@as(u8, 1), h.rank[0]), c.statsOf(g, e));
    const d = c.dyn(h);
    d.u[0] = 2;
    d.pt[0..2].* = .{ p, p.add(dir.mul(range)) };
    d.f[0..3].* = .{ range, dir_ang, K.q_delay };
    if (c.pos(g, e)) |pos| pos.face = dir_ang;
    if (c.mov(g, e)) |m| c.movement.stop(m);
    clearQCharge(h, full_cd);
    h.cast_lock = K.q_delay;
    g.fx(p, .{ .kind = .telegraph_rect, .dur = K.q_delay, .radius = range, .width = K.q_hw, .dir = dir_ang, .to = p.add(dir.mul(range)), .team = c.teamOf(g, e), .color = q_def.color });
}
fn fireRShot(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2) void {
    const d = c.dyn(h);
    if (h.spell.alt_cd[3] > 0 or d.u[1] == 0) return;
    const p = c.posOf(g, e);
    const r_def = &def.abilities[3];
    const hit_p = clampToRange(p, cursor, K.r_r);
    const dir_ang = c.dirTo(p, hit_p).angle();
    if (c.pos(g, e)) |pos| pos.face = dir_ang;
    for (0..3) |si| if (d.u[4 + si] == 0) {
        d.u[4 + si] = 1;
        d.f[3 + si] = K.r_delay;
        d.f[6 + si] = hit_p.x;
        d.f[9 + si] = hit_p.y;
        break;
    };
    g.emit(.{ .release = .{ .src = e, .slot = 3, .p = p, .dir = dir_ang, .a = r_def } });
    g.fx(hit_p, .{ .kind = .telegraph_ring, .dur = K.r_delay, .radius = K.r_rad, .team = c.teamOf(g, e), .color = r_def.color });
    d.u[1] -= 1;
    h.spell.alt_cd[3] = 0.4;
    if (d.u[1] == 0) endUltimate(h);
}
fn resolveRShot(g: *c.Game, e: c.Entity, h: *c.comp.Hero, hit_p: c.Vec2) void {
    const st = c.statsOf(g, e);
    const rank = @max(@as(u8, 1), h.rank[3]);
    const r_def = &def.abilities[3];
    const d = c.dyn(h);
    const total_dmg = r_def.damage(rank, st) + @as(f32, @floatFromInt(d.u[3])) * (20.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 3))) + 0.05 * st.ap);
    var hit_hero = false;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), hit_p, K.r_rad, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = total_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
        if (c.unit(g, dst)) |tu| hit_hero = hit_hero or tu.kind == .hero;
    }
    if (hit_hero) d.u[3] +|= 1;
    g.emit(.{ .area = .{ .p = hit_p, .dir = 0, .radius = K.r_rad, .a = r_def, .src = e } });
    if (d.u[1] == 0 and !hasPendingRShots(h)) d.u[3] = 0;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (h.spell.overrides[slot].active) return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
    return switch (slot) {
        0 => if (h.kit.dyn.u[0] == 1) 0 else c.manaLinear(h.rank[0], 80.0, 10.0),
        1 => c.manaLinear(h.rank[1], 80.0, 10.0),
        2 => c.manaLinear(h.rank[2], 60.0, 5.0),
        3 => if (h.kit.dyn.u[1] > 0) 0 else 100.0,
        else => 0,
    };
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.kit.dyn.u[0] == 1) s.ms *= 0.65;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return h.kit.dyn.u[0] != 2 and !(h.kit.dyn.u[0] == 1 and slot != 0) and !(h.kit.dyn.u[1] > 0 and slot != 3);
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[0] <= 0;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.spell.alt_cd[0] > 0) return;
    const tu = g.aliveUnit(target) orelse return;
    const base = c.effect.levelLerp(h.level, 30.0, 225.0);
    h.mp = @min(@max(h.mp, c.statsOf(g, e).mp), h.mp + if (tu.kind == .hero) base * 2.0 else base);
    h.spell.alt_cd[0] = 16.0;
    h.spell.alt_cd_max[0] = 16.0;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot == 0 and h.kit.dyn.u[0] == 1) {
        startFireQ(g, e, h, cursor);
        return true;
    }
    if (slot == 3 and h.kit.dyn.u[1] > 0) {
        fireRShot(g, e, h, cursor);
        return true;
    }
    return false;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            h.kit.dyn.u[0] = 1;
            h.spell.charges[0].timer = 0;
            h.spell.charges[0].recharge = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
            h.kit.dyn.channel.cursor = ctx.cursor;
            h.cd[0] = 0;
            h.cast_lock = 0;
        },
        1 => {
            const target_p = clampToRange(p, ctx.cursor, K.w_r);
            h.kit.dyn.u[2] = 1;
            h.spell.alt_cd[1] = 0.55;
            h.spell.charges[1].timer = target_p.x;
            h.spell.charges[1].recharge = target_p.y;
            h.spell.charges[2].timer = ctx.dmg;
            h.spell.charges[2].recharge = @floatFromInt(ctx.spell.rank);
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = 0.55, .radius = K.w_out, .inner = 125.0, .team = c.teamOf(g, e), .color = ctx.spell.def.color });
        },
        2 => {
            const dir = c.dirTo(p, ctx.cursor);
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .start = p.add(dir.mul(c.radiusOf(g, e))), .dir = dir, .speed = 1400.0, .range = K.e_r, .width = K.e_w, .dtype = .magic, .pierce = true, .size = K.e_tag });
        },
        3 => {
            const rank = @max(@as(u8, 1), ctx.spell.rank);
            h.kit.dyn.u[1] = 4 + @as(u8, @intCast(c.rankIdx(rank, 3)));
            h.kit.dyn.u[3] = 0;
            h.spell.alt_cd[2..4].* = .{ 10.0, 0 };
            h.spell.charges[3].timer = ctx.spell.def.cooldown(rank, ctx.stats);
            h.cd[3] = 0;
            h.cast_lock = 0;
            if (c.mov(g, e)) |m| c.movement.stop(m);
        },
        else => {},
    }
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    if (h.kit.dyn.u[0] == 2) return true;
    if (h.kit.dyn.u[1] > 0) endUltimate(h);
    return false;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const interrupted = if (c.buf(g, e)) |buffs| c.effect.blocksCast(buffs) else false;
    if (d.u[0] == 1) {
        if (interrupted) {
            d.u[0] = 0;
            clearQCharge(h, h.spell.charges[0].recharge);
        } else {
            h.cd[0] = 0;
            h.spell.charges[0].timer += c.dt;
            if (h.spell.charges[0].timer >= 3.0) startFireQ(g, e, h, d.channel.cursor);
        }
    } else if (d.u[0] == 2) {
        if (g.aliveUnit(e) == null) {
            d.u[0] = 0;
            d.f[2] = 0;
        } else {
            if (c.mov(g, e)) |m| c.movement.stop(m);
            if (c.pos(g, e)) |pos| pos.face = d.f[1];
            if (c.tickWindow(&d.f[2])) {
                const q_def = &def.abilities[0];
                _ = c.rectHit(g, e, d.pt[0], d.f[1], d.f[0], K.q_hw, q_def, q_def.damage(@max(@as(u8, 1), h.rank[0]), c.statsOf(g, e)), .{});
                g.emit(.{ .area = .{ .p = d.pt[0], .dir = d.f[1], .radius = d.f[0], .a = q_def, .src = e } });
                d.u[0] = 0;
                d.f[2] = 0;
            }
        }
    }
    if (d.u[2] == 1 and h.spell.alt_cd[1] <= 0) {
        const center = c.Vec2.init(h.spell.charges[1].timer, h.spell.charges[1].recharge);
        const dmg = h.spell.charges[2].timer;
        const c_slow = 0.60 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(@intFromFloat(@max(1.0, h.spell.charges[2].recharge)), 5)));
        const c_dmg = dmg * (1.0 + 2.0 / 3.0);
        for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, K.w_out, .{}).slice()) |dst| {
            const in_c = c.posOf(g, dst).dist(center) <= 125.0 + c.radiusOf(g, dst);
            g.hit(.{ .src = e, .dst = dst, .amount = if (in_c) c_dmg else dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
            _ = c.applyCc(g, e, dst, .slow, 2.5, if (in_c) c_slow else 0.25);
        }
        g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.w_out, .a = &def.abilities[1], .src = e } });
        h.kit.dyn.u[2] = 0;
    }
    if (d.u[1] > 0) {
        if (interrupted or h.spell.alt_cd[2] <= 0) endUltimate(h) else {
            h.cd[3] = 0;
            if (c.mov(g, e)) |m| c.movement.stop(m);
        }
    }
    for (0..3) |si| if (d.u[4 + si] != 0) {
        d.f[3 + si] -= c.dt;
        if (d.f[3 + si] <= 0) {
            d.u[4 + si] = 0;
            resolveRShot(g, e, h, c.Vec2.init(d.f[6 + si], d.f[9 + si]));
        }
    };
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.origin_src.eql(e) or proj.size != K.e_tag or proj.nhits == 0) continue;
        const hit_tgt = proj.hits[0];
        const frac = c.std.math.clamp(@max(0.0, proj.max_range - @max(0.0, proj.left)) / proj.max_range, 0.0, 1.0);
        _ = c.applyCc(g, proj.src, hit_tgt, .stun, 0.75 + 1.50 * frac, 0);
        g.emit(.{ .area = .{ .p = c.posOf(g, hit_tgt), .dir = proj.dir.angle(), .radius = K.e_w, .a = &def.abilities[2], .src = e } });
        g.w.kill(pr.e);
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const h = ctx.h;
    if (h.kit.dyn.u[0] == 2) return false;
    if (h.kit.dyn.u[0] == 1) {
        if (ctx.slot != 0) return false;
        const cur_range = K.q_min + (K.q_max - K.q_min) * c.std.math.clamp(h.spell.charges[0].timer / K.q_full, 0.0, 1.0);
        return if (ctx.dist <= cur_range * 0.90 or h.spell.charges[0].timer >= K.q_full) c.aiLead(ctx, 1e9, 0.15) else false;
    }
    if (h.kit.dyn.u[1] > 0) return if (ctx.slot == 3 and h.spell.alt_cd[3] <= 0) c.aiLead(ctx, K.r_r * 0.95, 0.20) else false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, K.q_max * 0.92, 0.20),
        1 => c.aiLead(ctx, K.w_r * 0.92, 0.30),
        2 => c.aiLead(ctx, K.e_r * 0.90, 0.20),
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.65 or ctx.dist > K.q_max) c.aiLead(ctx, K.r_r * 0.90, 0.25) else false,
        else => false,
    };
}

fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "xerath P restores mana, Q charges range, W center slows, E stuns and R stacks" {
    const exp = c.std.testing.expect;
    var r = try c.Rig.init(.xerath);
    defer r.deinit();
    r.maxFoe();
    r.fullMp();
    r.foeAt(6750, 7000);
    const h = c.hero(r.g, r.me).?;
    h.mp = 100;
    try exp(empoweredAttack(r.g, r.me, h));
    r.attack(r.foe);
    r.run(0.8);
    r.stop();
    try exp(h.mp > 450 and h.spell.alt_cd[0] > 0 and !empoweredAttack(r.g, r.me, h));
    r.foeAt(7550, 7000);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    const hp_q = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 1.3);
    try c.std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[0]);
    go(&r, 0, r.foePos(), 0.2);
    try exp(h.kit.dyn.u[0] == 2 and r.foeHp(r.foe) == hp_q);
    r.run(0.5);
    try exp(h.kit.dyn.u[0] == 0 and r.foeHp(r.foe) < hp_q - 100 and h.cd[0] > 0);
    r.foeAt(6900, 7000);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    const hp_w = r.foeHp(r.foe);
    go(&r, 1, r.foePos(), 0.5);
    try exp(h.kit.dyn.u[2] == 1 and r.foeHp(r.foe) == hp_w and !r.hasBuff(r.foe, .slow));
    r.run(0.4);
    try exp(h.kit.dyn.u[2] == 0 and r.foeHp(r.foe) < hp_w - 140 and r.hasBuff(r.foe, .slow));
    r.foeAt(7300, 7000);
    go(&r, 2, r.foePos(), 1.1);
    try exp(r.hasBuff(r.foe, .stun));
    r.run(0.5);
    r.foeAt(8400, 7000);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.fullMp();
    go(&r, 3, r.foePos(), 0.4);
    try c.std.testing.expectEqual(@as(u8, 6), h.kit.dyn.u[1]);
    const hp_r = r.foeHp(r.foe);
    go(&r, 3, r.foePos(), 0.3);
    try exp(h.kit.dyn.u[1] == 5 and h.kit.dyn.u[3] == 0 and r.foeHp(r.foe) == hp_r);
    r.run(0.4);
    try exp(h.kit.dyn.u[1] == 5 and h.kit.dyn.u[3] == 1 and r.foeHp(r.foe) < hp_r - 120);
}

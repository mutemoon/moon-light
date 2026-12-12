const c = @import("common.zig");

const K = .{ .r_aura_r = @as(f32, 370.0), .q_as = [5]f32{ 0.20, 0.35, 0.50, 0.65, 0.80 }, .q_flat = [5]f32{ 5.0, 15.0, 25.0, 35.0, 45.0 }, .q_pct = [5]f32{ 0.03, 0.0425, 0.055, 0.0675, 0.08 }, .w_mana = [5]f32{ 40.0, 35.0, 31.0, 26.0, 21.0 }, .w_shield = [5]f32{ 45.0, 70.0, 95.0, 120.0, 145.0 }, .w_lifesteal = [5]f32{ 0.15, 0.1625, 0.175, 0.1875, 0.20 }, .e_ms = [5]f32{ 0.25, 0.325, 0.40, 0.475, 0.55 }, .r_mana = [3]f32{ 40.0, 30.0, 21.0 }, .r_dmg = [3]f32{ 10.0, 30.0, 50.0 }, .r_slow = [3]f32{ 0.15, 0.225, 0.30 } };

pub const def: c.data.HeroDef = .{
    .name = "乌迪尔",
    .title = "灵兽行者",
    .role = "近战 · 战士 / 坦克",
    .lore = "四灵共鸣于一身，随战局自在切换兽爪、铁龟、烈蹄与风雪。",
    .passive = .{ "灵龟连接", "无大招，四姿态共享 1.5 秒全局冷却；5 秒内可再次激活当前姿态触发觉醒效果；施法后强化下 2 次普攻" },
    .base = .{ .hp = 660, .mp = 270, .hp_regen = 1.7, .mp_regen = 1.5, .ad = 64, .armor = 34, .mr = 32, .attack_speed = 0.66, .ms = 350, .range = 150 },
    .per = .{ .hp = 106, .mp = 50, .hp_regen = 0.16, .mp_regen = 0.14, .ad = 4.0, .armor = 4.5, .mr = 2.0, .as_pct = 0.03 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .boots, .trinity_force, .steelcaps, .jaksho, .steraks_gage, .spirit_visage, .thornmail },
    .abilities = .{
        .{ .style = .arc_slash, .windup = 0.12, .recover = 0.08, .name = "野兽之爪", .desc = "进入爪姿态获得高额攻速，下 2 次普攻附带百分比最大生命物理伤；觉醒触发闪电链", .kind = .special, .cd = 6, .mana = 20, .range = 450, .dtype = .physical },
        .{ .style = .buff_shield, .windup = 0.10, .recover = 0.08, .name = "铁龟", .desc = "进入龟姿态获护盾，下 2 次普攻获生命偷取与治疗；觉醒叠加护盾并额外回复", .kind = .special, .cd = 6, .mana = 40, .dtype = .magic },
        .{ .style = .dash_strike, .windup = 0.08, .recover = 0.06, .name = "烈焰之蹄", .desc = "进入火姿态获移速与无视碰撞，普攻眩晕目标 0.75 秒；觉醒期间免疫控制", .kind = .special, .cd = 6, .mana = 40, .dtype = .physical },
        .{ .style = .zone_magic, .windup = 0.12, .recover = 0.08, .name = "风之优雅", .desc = "进入风暴姿态环绕减速与魔伤；觉醒召唤追踪敌人的冰川风暴", .kind = .special, .cd = 6, .mana = 40, .range = 1300, .radius = 370, .ap = 0.175, .dtype = .magic },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0) 20.0 else if (slot < 3) K.w_mana[c.rankIdx(h.rank[slot], 5)] else if (slot == 3) K.r_mana[c.rankIdx(h.rank[3], 3)] else 0;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[0] == 3 and d.f[1] > 0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[1] > 0 and d.f[1] > 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[1] > 0 and d.f[1] > 0) s.as_pct += 0.30;
    if (d.u[0] == 1 and d.f[1] > 0) {
        s.as_pct += K.q_as[c.rankIdx(h.rank[0], 5)];
        if (d.u[4] == 1) s.as_pct += 0.30;
    }
    if (d.u[0] == 2 and d.u[1] > 0 and d.f[1] > 0) s.lifesteal += K.w_lifesteal[c.rankIdx(h.rank[1], 5)];
}
pub fn onIncomingCc(h: *const c.comp.Hero, _: c.data.Cc) bool {
    const d = c.dynConst(h);
    return d.u[0] == 3 and d.u[4] == 1 and d.f[1] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[1] == 0 or d.f[1] <= 0) return if (d.u[0] == 3 and d.f[1] > 0) .{ .hit_style = .dash_strike, .vfx_slot = 2, .vfx_variant = d.u[4] } else .{};
    if (d.u[0] == 1) {
        const st = c.st(g, e) orelse return .{};
        const bonus_ad = @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level - 1))));
        const qi = c.rankIdx(h.rank[0], 5);
        const tu = c.unit(g, target);
        const pct_dmg = if (tu != null and !tu.?.kind.structure()) (if (c.hp(g, target)) |hp| hp.max else 0) * K.q_pct[qi] else 0;
        return .{ .extra_phys = K.q_flat[qi] + 0.25 * bonus_ad + pct_dmg, .hit_style = .arc_slash, .instant = true, .vfx_slot = 0, .vfx_variant = d.u[4] };
    }
    const styles = [3]c.data.Style{ .buff_shield, .dash_strike, .zone_magic };
    return if (d.u[0] >= 2 and d.u[0] <= 4) .{ .hit_style = styles[d.u[0] - 2], .vfx_slot = d.u[0] - 1, .vfx_variant = d.u[4] } else .{};
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const tu = c.unit(g, target);
    if (d.u[0] == 3 and d.f[1] > 0 and tu != null and !tu.?.kind.structure() and canStunTarget(d, target)) {
        if (c.applyCc(g, e, target, .stun, 0.75, 1)) {
            recordStunTarget(d, target);
            const tpos = c.posOf(g, target);
            g.emit(.{ .area = .{ .p = tpos, .dir = tpos.sub(c.posOf(g, e)).angle(), .radius = 160.0, .a = &def.abilities[2], .src = e, .variant = d.u[4] } });
        }
    }
    if (d.u[1] == 0 or d.f[1] <= 0) return;
    if (d.u[0] == 1 and d.u[4] == 1) fireLightningChain(g, e, h, st, target);
    if (d.u[0] == 2) {
        const wr: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[1]));
        _ = c.healUnit(g, e, e, (10.0 + 5.0 * wr + 0.15 * st.ap + st.hp * 0.015) * (if (d.u[4] == 1) @as(f32, 2.0) else 1.0));
        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 130.0, .a = &def.abilities[1], .src = e, .variant = if (d.u[4] == 1) @as(u8, 2) else 1 } });
    }
    d.u[1] -= 1;
    if (d.u[1] == 0 and d.u[0] == 1 and d.u[4] == 1) d.u[4] = 0;
}
fn fireLightningChain(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, st: c.data.Stats, primary: c.Entity) void {
    const epos = c.posOf(g, e);
    const tpos = c.posOf(g, primary);
    const rank: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[0]));
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), tpos, 450.0, .{});
    const isolated = hits.len <= 1;
    const base_chain = 30.0 + 15.0 * rank + 0.45 * st.ap;
    g.fx(tpos, .{ .kind = .sky_bolt, .dur = 0.26, .radius = 75.0, .color = c.style.vfx_pal.ice });
    if (tpos.dist(epos) > 220.0) g.fx(epos, .{ .kind = .arc_bolt, .radius = 12.0, .to = tpos, .dur = 0.22, .up = 1.2, .inner = 1.0, .color = c.style.vfx_pal.ice });
    var prev_p = tpos;
    var count: u8 = 0;
    for (hits.slice()) |dst| {
        if (count >= 4) break;
        const dhp = c.hp(g, dst) orelse continue;
        const dp = c.posOf(g, dst);
        if (!dst.eql(primary) and dp.dist(prev_p) > 20.0) {
            g.fx(prev_p, .{ .kind = .arc_bolt, .radius = 12.0, .to = dp, .dur = 0.25, .up = 1.05, .inner = 1.0, .color = c.style.vfx_pal.ice });
            prev_p = dp;
        }
        g.hit(.{ .src = e, .dst = dst, .amount = (base_chain + dhp.max * (0.03 + 0.008 * rank)) * (if (isolated) @as(f32, 1.45) else 1.0), .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .arc_slash, .variant = 1 });
        count += 1;
    }
}
fn canStunTarget(d: *const c.kits.DynState, target: c.Entity) bool {
    for (0..4) |i| if (d.ent[i].eql(target) and d.f[6 + i] > 0) return false;
    return true;
}
fn recordStunTarget(d: *c.kits.DynState, target: c.Entity) void {
    var slot: usize = 0;
    var min_t: f32 = 1e9;
    for (0..4) |i| {
        if (d.ent[i].eql(target) or d.f[6 + i] <= 0) {
            slot = i;
            break;
        }
        if (d.f[6 + i] < min_t) {
            min_t = d.f[6 + i];
            slot = i;
        }
    }
    d.ent[slot] = target;
    d.f[6 + slot] = 5.0;
}
fn shieldUnitWithSrc(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = c.buf(g, dst) orelse return;
    const amp: f32 = if (c.hero(g, dst)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .dur = dur, .src = src });
    if (c.hp(g, dst)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}
fn primeEmpower(h: *c.comp.Hero, slot: u8, awakened: u8, win: f32) void {
    const d = c.dyn(h);
    d.u[0..3].* = .{ slot + 1, 2, awakened };
    d.u[4] = awakened;
    d.f[0..2].* = .{ win, 4.0 };
    for (0..4) |i| if (i != @as(usize, slot) and h.rank[i] > 0) {
        h.cd[i] = @max(h.cd[i], 1.5);
        h.cd_max[i] = @max(h.cd_max[i], 1.5);
    };
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot >= 4) return false;
    const d = c.dyn(h);
    if (d.u[0] != slot + 1 or d.f[0] <= 0 or d.u[2] != 0 or h.cast_lock > 0) return false;
    const b = c.buf(g, e) orelse return false;
    if (c.effect.blocksCast(b) or (c.mov(g, e) orelse return false).dash_t > 0) return false;
    const st = c.st(g, e).?.*;
    const a = &def.abilities[slot];
    const pos = c.posOf(g, e);
    const rank = @max(@as(u8, 1), h.rank[slot]);
    primeEmpower(h, slot, 1, 0);
    h.cast_lock = a.windup + a.recover;
    h.recall = 0;
    switch (slot) {
        0 => {},
        1 => {
            const rf: f32 = @floatFromInt(rank);
            shieldUnitWithSrc(g, e, e, 75.0 + 25.0 * rf + 0.60 * st.ap + st.hp * 0.06, 4.0);
            _ = c.healUnit(g, e, e, 35.0 + 15.0 * rf + 0.35 * st.ap + st.hp * 0.04);
            b.add(.{ .kind = .regen, .value = (40.0 + 15.0 * rf + 0.30 * st.ap) / 4.0, .time = 4.0 });
        },
        2 => {
            b.add(.{ .kind = .unstoppable, .value = 1, .time = 1.5 });
            b.add(.{ .kind = .ms, .value = K.e_ms[c.rankIdx(rank, 5)] + 0.30, .time = 2.0, .dur = 2.0 });
        },
        3 => {
            d.u[3] = @intCast(c.rankIdx(rank, 3) + 1);
            d.f[2..6].* = .{ 0, 0, 4.0, 0.0 };
            d.pt[0] = pos;
            g.fields.clearSlot(g, e, 3);
            _ = c.spawnZone(g, e, d.pt[0], K.r_aura_r, 4.0, .{ .slot = 3, .dtype = .magic });
            pulseAwakenedStorm(g, e, h, st);
        },
        else => {},
    }
    g.emit(.{ .release = .{ .src = e, .slot = slot, .p = pos, .dir = c.pos(g, e).?.face, .a = a, .variant = 1 } });
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const b = c.buf(ctx.g, ctx.e) orelse return;
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    primeEmpower(ctx.h, ctx.slot, 0, 5.0);
    switch (ctx.slot) {
        0 => {},
        1 => shieldUnitWithSrc(ctx.g, ctx.e, ctx.e, K.w_shield[c.rankIdx(rank, 5)] + 0.40 * ctx.stats.ap, 4.0),
        2 => b.add(.{ .kind = .ms, .value = K.e_ms[c.rankIdx(rank, 5)], .time = 4.0, .dur = 4.0 }),
        3 => {
            d.u[3] = @intCast(c.rankIdx(rank, 3) + 1);
            d.f[2..4].* = .{ 4.0, 0.0 };
            pulseNormalStorm(ctx.g, ctx.e, ctx.h, ctx.stats);
        },
        else => {},
    }
}
fn pulseNormalStorm(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, st: c.data.Stats) void {
    const ri = c.rankIdx(c.dynConst(h).u[3], 3);
    const pos = c.posOf(g, e);
    _ = c.circleHit(g, e, pos, K.r_aura_r, &def.abilities[3], K.r_dmg[ri] + 0.175 * st.ap, .{ .kind = .slow, .dur = 0.6, .amt = K.r_slow[ri] }, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_aura_r, .a = &def.abilities[3], .src = e, .variant = 0 } });
}
fn pulseAwakenedStorm(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, st: c.data.Stats) void {
    const d = c.dynConst(h);
    const base_dmg = 22.0 + 14.0 * @as(f32, @floatFromInt(c.rankIdx(d.u[3], 3) + 1)) + 0.25 * st.ap;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), d.pt[0], K.r_aura_r, .{}).slice()) |dst| {
        const dhp = c.hp(g, dst) orelse continue;
        g.hit(.{ .src = e, .dst = dst, .amount = base_dmg + dhp.max * 0.02, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style, .variant = 1 });
        _ = c.applyCc(g, e, dst, .slow, 0.6, 0.30);
    }
    g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = K.r_aura_r, .a = &def.abilities[3], .src = e, .variant = 1 } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.f[0], c.dt);
    if (c.tickWindow(&d.f[1])) {
        d.u[1] = 0;
        d.u[4] = 0;
    }
    for (0..4) |i| if (c.tickWindow(&d.f[6 + i])) {
        d.ent[i] = .none;
    };
    const st = c.st(g, e).?.*;
    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        d.f[3] += c.dt;
        if (d.f[3] >= 0.5) {
            d.f[3] -= 0.5;
            pulseNormalStorm(g, e, h, st);
        }
        if (d.f[2] <= 0) d.f[2..4].* = .{ 0, 0 };
    }
    if (d.f[4] > 0) {
        d.f[4] -= c.dt;
        var tgt = c.nearestHero(g, e, d.pt[0], 1300.0);
        if (tgt.isNone()) tgt = c.nearestEnemy(g, e, d.pt[0], 1300.0);
        if (!tgt.isNone()) {
            const delta = c.posOf(g, tgt).sub(d.pt[0]);
            if (delta.len() > 10.0) d.pt[0] = d.pt[0].add(delta.norm().mul(280.0 * c.dt));
        }
        for (&g.fields.list) |*fl| if (fl.kind == .ground_zone and fl.owner.eql(e) and fl.slot == 3 and fl.left > 0) {
            fl.p = d.pt[0];
        };
        d.f[5] += c.dt;
        if (d.f[5] >= 0.5) {
            d.f[5] -= 0.5;
            pulseAwakenedStorm(g, e, h, st);
        }
        if (d.f[4] <= 0) {
            d.f[4..6].* = .{ 0, 0 };
            g.fields.clearSlot(g, e, 3);
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    if (d.f[0] > 0 and d.u[2] == 0 and d.u[0] == ctx.slot + 1 and ctx.dist < 480) return ctx.cast(ctx.p);
    return switch (ctx.slot) {
        2 => ctx.dist > ctx.st.range + 30 and ctx.dist < 620 and ctx.cast(ctx.p),
        0 => ctx.dist < 340 and ctx.cast(ctx.p),
        3 => ctx.dist < K.r_aura_r and ctx.cast(ctx.p),
        1 => ctx.dist < 400 and my_hp.hp < my_hp.max * 0.85 and ctx.cast(ctx.p),
        else => false,
    };
}

const t = c.std.testing;
fn rigUdyr(fx: ?f32) !c.Rig {
    var r = try c.Rig.init(.udyr);
    r.maxFoe();
    r.run(0.05);
    r.fullMp();
    if (fx) |x| r.foeAt(x, 7000);
    return r;
}
fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
fn hasArea(r: *const c.Rig, style: c.data.Style, variant: ?u8) bool {
    for (r.g.events.items) |ev| if (ev == .area and ev.area.src.eql(r.me) and ev.area.a.style == style and (variant == null or ev.area.variant == variant.?)) return true;
    return false;
}
test "udyr P: global cooldown 1.5s and 5s awaken recast" {
    var r = try rigUdyr(null);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    go(&r, 0, 6500, 0.25);
    try t.expect(h.cd[1] > 1.0 and h.cd[2] > 1.0 and h.cd[3] > 1.0 and h.kit.dyn.u[0] == 1 and h.kit.dyn.u[1] == 2 and h.kit.dyn.f[0] > 4.0);
    go(&r, 0, 6500, 0.05);
    try t.expect(h.kit.dyn.u[2] == 1 and h.kit.dyn.u[4] == 1);
}
test "udyr Q: attack speed, empowered bonus physical dmg, and awakened lightning chain" {
    var r = try rigUdyr(6500);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const as0 = c.st(r.g, r.me).?.as_pct;
    go(&r, 0, 6500, 0.25);
    try t.expect(c.st(r.g, r.me).?.as_pct > as0 + 0.8);
    go(&r, 0, 6500, 0.25);
    const qm = modifyBasicAttack(r.g, r.me, h, r.foe);
    r.g.events.clearRetainingCapacity();
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.35);
    try t.expect(qm.instant and qm.vfx_slot == 0 and qm.vfx_variant == 1 and r.hasFx(.sky_bolt));
    r.run(0.25);
    r.stop();
    try t.expect(r.foeHp(r.foe) < hp0 - 100 and hasArea(&r, .arc_slash, 1));
}
test "udyr W: shield, lifesteal, and awakened stacked shield + heal" {
    var r = try rigUdyr(null);
    defer r.deinit();
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.5;
    const hp_low = php.hp;
    go(&r, 1, 6500, 0.25);
    const sh1 = php.shield;
    try t.expect(sh1 > 100 and c.st(r.g, r.me).?.lifesteal >= 0.19);
    go(&r, 1, 6500, 0.25);
    try t.expect(php.shield > sh1 + 100 and php.hp > hp_low + 50);
}
test "udyr E: movement speed, basic stun, and awakened CC immunity" {
    var r = try rigUdyr(6500);
    defer r.deinit();
    const ms0 = c.st(r.g, r.me).?.ms;
    go(&r, 2, 6500, 0.20);
    try t.expect(c.st(r.g, r.me).?.ms > ms0 + 50);
    r.g.events.clearRetainingCapacity();
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    try t.expect(r.hasBuff(r.foe, .stun) and hasArea(&r, .dash_strike, null));
    go(&r, 2, 6500, 0.20);
    try t.expect(r.hasBuff(r.me, .unstoppable) and !c.applyCc(r.g, r.foe, r.me, .stun, 1.0, 1) and !r.hasBuff(r.me, .stun));
}
test "udyr R: storm aura damage/slow and awakened chasing glacial storm" {
    var r = try rigUdyr(6600);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const hp0 = r.foeHp(r.foe);
    go(&r, 3, 6600, 0.6);
    try t.expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .slow));
    const hp1 = r.foeHp(r.foe);
    go(&r, 3, 6600, 0.25);
    r.foeAt(6950, 7000);
    r.run(1.8);
    try t.expect(r.foeHp(r.foe) < hp1 and h.kit.dyn.pt[0].x > 6450 and for (r.g.fields.list) |fl| {
        if (fl.kind == .ground_zone and fl.owner.eql(r.me) and fl.slot == 3 and fl.left > 0 and fl.p.dist(h.kit.dyn.pt[0]) < 1.0) break true;
    } else false);
}

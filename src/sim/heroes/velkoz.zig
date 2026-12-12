const c = @import("common.zig");

const K = .{ .q_p_size = @as(f32, 42.0), .q_s_size = @as(f32, 36.0), .w_hw = @as(f32, 90.0), .r_hw = @as(f32, 75.0) };

pub const def: c.data.HeroDef = .{
    .name = "维克兹",
    .title = "虚空之眼",
    .role = "法师 / 辅助",
    .lore = "以虚空之眼凝视万物，将所见之物尽数分解并化为纯正的知识。",
    .passive = .{ "有机分解", "技能命中叠加分解层数，满 3 层触发真实伤害并标记【研究】7 秒；普攻刷新层数持续时间。" },
    .base = .{ .hp = 590, .mp = 469, .hp_regen = 5.5, .mp_regen = 8.0, .ad = 55, .armor = 22, .mr = 30, .attack_speed = 0.643, .ms = 340, .range = 525 },
    .per = .{ .hp = 102, .mp = 28, .hp_regen = 0.55, .mp_regen = 0.8, .ad = 3.1, .armor = 4.7, .mr = 1.3, .as_pct = 0.015 },
    .projectile_speed = 1650,
    .visual_base = .mordekaiser,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "等离子分裂", .desc = "发射等离子束，命中敌人、达最大距离或再次施放时垂直分裂为两道光束，造成魔法伤害并减速 70%。", .kind = .special, .style = .bolt_magic, .cd = 7, .mana = 40, .dmg = 80, .dmg_per = 40, .ap = 0.90, .dtype = .magic, .range = 1100, .radius = 52, .speed = 1300, .windup = 0.25, .recover = 0.05, .cc = .slow, .cc_amt = 0.70, .cc_dur = 1.4 },
        .{ .name = "虚空裂缝", .desc = "开启一道虚空裂缝造成魔法伤害，短暂延迟后爆炸造成额外魔法伤害。最多储存 2 层充能。", .kind = .special, .style = .zone_magic, .cd = 1.5, .mana = 50, .dmg = 30, .dmg_per = 20, .ap = 0.20, .dtype = .magic, .range = 1105, .radius = K.w_hw, .windup = 0.05, .recover = 0.05 },
        .{ .name = "地质破坏", .desc = "轰击目标区域，造成魔法伤害并击飞敌人 0.75 秒；近距离目标还会被击退。", .kind = .special, .style = .ult_control, .cd = 12, .cd_per = 0.5, .mana = 50, .dmg = 70, .dmg_per = 30, .ap = 0.30, .dtype = .magic, .range = 800, .radius = 225, .windup = 0.20, .recover = 0.10, .cc = .knockup, .cc_dur = 0.75 },
        .{ .name = "生命形态瓦解射线", .desc = "引导 2.5 秒瓦解射线，随准星转向持续造成伤害并减速 20%；已被【研究】的敌人改为承受真实伤害。", .kind = .special, .style = .ult_burst, .cd = 100, .cd_per = 10, .mana = 100, .dmg = 34.6, .dmg_per = 18.25, .ap = 0.0962, .dtype = .magic, .range = 1555, .radius = K.r_hw, .windup = 0.25, .recover = 0.10, .cc = .slow, .cc_amt = 0.20, .cc_dur = 1.0 },
    },
};

pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 3) c.dyn(h).u[7] = 255;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    const r: f32 = @floatFromInt(sp.rank -| 1);
    return switch (slot) {
        0 => 40.0 + 5.0 * r,
        1, 2 => 50.0 + 5.0 * r,
        else => sp.def.mana,
    };
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const ch = &c.dynConst(h).channel;
    return !(ch.active and ch.slot == 3 and slot < 4);
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const ch = &c.dyn(c.hero(g, e) orelse return).channel;
    if (!ch.active or ch.slot != 3) return;
    ch.cursor = p;
    if (c.pos(g, e)) |pos| pos.face = c.dirTo(pos.p, p).angle();
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    const ch = &c.dynConst(c.hero(g, e) orelse return false).channel;
    return ch.active and ch.slot == 3 and !ch.can_move;
}
fn resetQ(d: *c.kits.DynState) void {
    d.u[4] = 0;
    d.recast.reset();
}
fn findPrimaryQ(g: *c.Game, e: c.Entity) ?struct { e: c.Entity, p: c.Vec2, dir: c.Vec2, left: f32, speed: f32 } {
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.size == K.q_p_size and p.ability == &def.abilities[0]) return .{ .e = r.e, .p = r.get(.pos).p, .dir = p.dir, .left = p.left, .speed = p.speed };
    }
    return null;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 0 or d.u[4] != 1 or !d.recast.active()) return false;
    const split_pos = if (findPrimaryQ(g, e)) |q| blk: {
        g.w.kill(q.e);
        break :blk q.p;
    } else d.pt[0];
    const dir = if (d.pt[1].len() > 1e-3) d.pt[1].norm() else c.Vec2.init(1, 0);
    spawnQSplitBolts(g, e, h, split_pos, dir, false);
    resetQ(d);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            const u = c.unit(ctx.g, ctx.e) orelse return;
            const start = pos.add(dir.mul(u.radius));
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &def.abilities[0], ctx.dmg, .{ .start = start, .dir = dir, .speed = ctx.spell.def.speed, .range = ctx.spell.def.range, .width = ctx.spell.def.radius, .dtype = ctx.spell.def.dtype, .pierce = false, .color = c.style.moon, .size = K.q_p_size });
            d.u[4] = 1;
            d.pt[0..2].* = .{ start, dir };
            d.recast.arm(0, 1.15, 2);
        },
        1 => {
            const ang = dir.angle();
            ctx.g.fx(pos, .{ .kind = .telegraph_rect, .dur = 0.75, .radius = ctx.spell.def.range, .width = K.w_hw, .dir = ang, .to = pos.add(dir.mul(ctx.spell.def.range)), .team = c.teamOf(ctx.g, ctx.e), .color = c.data.hero(ctx.h.kind).color });
            _ = c.rectHit(ctx.g, ctx.e, pos, ang, ctx.spell.def.range, K.w_hw, &def.abilities[1], ctx.dmg, .{});
            const wi: usize = @intFromBool(d.f[8] > 0);
            d.f[8 + wi * 2] = 0.75;
            d.f[9 + wi * 2] = ang;
            d.pt[2 + wi] = pos;
            d.u[5 + wi] = ctx.spell.rank;
        },
        2 => {
            const target_p = pos.add(dir.mul(@min(pos.dist(ctx.cursor), ctx.spell.def.range)));
            ctx.g.fx(target_p, .{ .kind = .telegraph_ring, .dur = 0.55, .radius = ctx.spell.def.radius, .team = c.teamOf(ctx.g, ctx.e), .color = c.data.hero(ctx.h.kind).color });
            ctx.h.spell.charges[0].timer = pos.x;
            ctx.h.spell.charges[0].recharge = pos.y;
            ctx.h.spell.charges[2].timer = 0.55;
            ctx.h.spell.charges[2].recharge = ctx.dmg;
            ctx.h.spell.charges[3].timer = target_p.x;
            ctx.h.spell.charges[3].recharge = target_p.y;
        },
        3 => {
            d.u[7] = 0;
            c.startChannel(ctx.h, 3, 2.5, ctx.cursor, .none, false);
            if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
            if (c.ord(ctx.g, ctx.e)) |o| o.* = .{};
            fireBeamTick(ctx.g, ctx.e, ctx.h, ctx.cursor);
            d.u[7] = 1;
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const base_w_cd: f32 = if (h.rank[1] > 0) 19.0 - @as(f32, @floatFromInt(h.rank[1] - 1)) else 19.0;
    const w_recharge = @max(1.0, base_w_cd * 100.0 / (100.0 + st.haste));
    if (h.spell.charges[1].max != 2) c.spellbook.initCharges(h, 1, 2, w_recharge, 2) else h.spell.charges[1].recharge = w_recharge;
    for (0..4) |i| {
        if (c.tickWindow(&d.f[i])) d.u[i] = 0;
        c.tickDown(&d.f[4 + i], c.dt);
        if (d.u[i] == 0 and d.f[4 + i] <= 0) d.ent[i] = .none;
    }
    _ = d.recast.tick(c.dt);
    if (d.u[4] == 1) {
        if (findPrimaryQ(g, e)) |q| {
            d.pt[0..2].* = .{ q.p, q.dir };
            if (q.left <= q.speed * c.dt * 1.05) {
                g.w.kill(q.e);
                spawnQSplitBolts(g, e, h, q.p, q.dir, false);
                resetQ(d);
            }
        } else {
            spawnQSplitBolts(g, e, h, d.pt[0], if (d.pt[1].len() > 1e-3) d.pt[1].norm() else c.Vec2.init(1, 0), true);
            resetQ(d);
        }
    }
    tickWRift(g, e, st, &d.f[8], d.f[9], d.pt[2], d.u[5]);
    tickWRift(g, e, st, &d.f[10], d.f[11], d.pt[3], d.u[6]);
    if (c.tickWindow(&h.spell.charges[2].timer)) detonateE(g, e, h);
    if (h.cast.slot == 3 and h.cast.t > 0 and d.u[7] == 255) {
        const pos = c.posOf(g, e);
        const dir = c.dirTo(pos, h.cast.at);
        g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = def.abilities[3].range, .width = K.r_hw, .dir = dir.angle(), .to = pos.add(dir.mul(def.abilities[3].range)), .team = c.teamOf(g, e), .color = c.data.hero(h.kind).color });
        d.u[7] = 0;
    }
    if (d.channel.active and d.channel.slot == 3) {
        if (c.mov(g, e)) |m| c.movement.stop(m);
        if (c.ord(g, e)) |o| o.* = .{};
        if (c.pos(g, e)) |pos| pos.face = c.dirTo(pos.p, d.channel.cursor).angle();
        const elapsed = d.channel.dur - d.channel.t;
        while (d.u[7] < 13 and @as(f32, @floatFromInt(d.u[7])) * 0.20 <= elapsed + 1e-4) {
            fireBeamTick(g, e, h, d.channel.cursor);
            d.u[7] += 1;
        }
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (tu.kind.structure() or flags.proc) return;
    if (flags.basic) refreshPassive(c.dyn(h), dst) else if (flags.ability) addPassiveStack(g, src, dst, h);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (c.dynConst(ctx.h).channel.active) return false;
    return switch (ctx.slot) {
        0 => ctx.dist <= ctx.a.range * 0.92 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.20))),
        1 => ctx.dist <= ctx.a.range * 0.85 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.15))),
        2 => ctx.dist <= ctx.a.range * 0.90 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.22))),
        3 => blk: {
            const my_hp = c.hp(ctx.g, ctx.e) orelse break :blk false;
            break :blk ctx.dist <= ctx.a.range * 0.85 and (ctx.ehp.hp < ctx.ehp.max * 0.80 or my_hp.hp < my_hp.max * 0.60 or ctx.p.dist(ctx.tp) < 900) and ctx.cast(ctx.tp);
        },
        else => false,
    };
}
fn spawnQSplitBolts(g: *c.Game, e: c.Entity, h: *c.comp.Hero, origin: c.Vec2, dir: c.Vec2, skip_hit_core: bool) void {
    const dmg = c.spellbook.computeDamage(c.spellbook.resolveSlot(h, 0), c.st(g, e).?.*);
    g.emit(.{ .area = .{ .p = origin, .dir = dir.angle(), .radius = 130.0, .a = &def.abilities[0], .src = e } });
    const perp = c.Vec2.init(-dir.y, dir.x);
    const offset: f32 = if (skip_hit_core) 115.0 else 0.0;
    inline for (.{ 1.0, -1.0 }) |sign| {
        const sd = perp.mul(sign);
        _ = c.spawnLinear(g, e, origin, &def.abilities[0], dmg, .{ .start = origin.add(sd.mul(offset)), .dir = sd, .speed = 1900.0, .range = 1000.0, .width = def.abilities[0].radius, .dtype = .magic, .pierce = false, .color = c.style.moon, .size = K.q_s_size });
    }
}
fn detonateE(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    h.spell.charges[2].timer = 0;
    const caster_p = c.Vec2.init(h.spell.charges[0].timer, h.spell.charges[0].recharge);
    const dmg = h.spell.charges[2].recharge;
    const target_p = c.Vec2.init(h.spell.charges[3].timer, h.spell.charges[3].recharge);
    g.emit(.{ .area = .{ .p = target_p, .dir = c.dirTo(caster_p, target_p).angle(), .radius = def.abilities[2].radius, .a = &def.abilities[2], .src = e } });
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), target_p, def.abilities[2].radius, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
        _ = c.applyCc(g, e, dst, .knockup, 0.75, 0);
        if (c.posOf(g, dst).dist(caster_p) <= 420.0) c.displaceUnit(g, dst, caster_p, 220.0);
    }
}
fn tickWRift(g: *c.Game, e: c.Entity, st: c.data.Stats, timer: *f32, ang: f32, origin: c.Vec2, rank_in: u8) void {
    if (!c.tickWindow(timer)) return;
    const dmg = 45.0 + 30.0 * @as(f32, @floatFromInt(@max(1, rank_in) - 1)) + 0.25 * st.ap;
    g.emit(.{ .area = .{ .p = origin, .dir = ang, .radius = K.w_hw, .a = &def.abilities[1], .src = e } });
    _ = c.rectHit(g, e, origin, ang, def.abilities[1].range, K.w_hw, &def.abilities[1], dmg, .{});
}
fn fireBeamTick(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2) void {
    const st = c.st(g, e).?.*;
    const pos = c.posOf(g, e);
    const ang = c.dirTo(pos, cursor).angle();
    const dmg = def.abilities[3].damage(@max(1, h.rank[3]), st);
    const d = c.dyn(h);
    const add_stack = (d.u[7] % 3) == 0;
    for (c.effect.queryRect(g, e, c.teamOf(g, e), pos, ang, def.abilities[3].range, K.r_hw, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = if (isResearched(d, dst)) .true_damage else .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
        _ = c.applyCc(g, e, dst, .slow, 1.0, 0.20);
        if (add_stack) addPassiveStack(g, e, dst, h);
    }
    g.emit(.{ .area = .{ .p = pos, .dir = ang, .radius = def.abilities[3].range, .a = &def.abilities[3], .src = e } });
}
fn isResearched(d: *const c.kits.DynState, dst: c.Entity) bool {
    for (d.ent, 0..) |ent, i| if (ent.eql(dst) and d.f[4 + i] > 0) return true;
    return false;
}
fn refreshPassive(d: *c.kits.DynState, dst: c.Entity) void {
    for (d.ent, 0..) |ent, i| if (ent.eql(dst)) {
        if (d.u[i] > 0) d.f[i] = 7.0;
        if (d.f[4 + i] > 0) d.f[4 + i] = 7.0;
        return;
    };
}
fn findOrAllocSlot(g: *c.Game, d: *c.kits.DynState, dst: c.Entity) usize {
    var best: usize = 0;
    var best_score: f32 = 1e9;
    for (d.ent, 0..) |ent, i| {
        if (ent.eql(dst)) return i;
        const score: f32 = if (ent.isNone() or g.aliveUnit(ent) == null or (d.u[i] == 0 and d.f[4 + i] <= 0)) -100.0 + @as(f32, @floatFromInt(i)) else (if (g.w.has(ent, .hero)) @as(f32, 100.0) else 0.0) + d.f[i] + d.f[4 + i];
        if (score < best_score) {
            best_score = score;
            best = i;
        }
    }
    d.ent[best] = dst;
    d.u[best] = 0;
    d.f[best] = 0;
    d.f[4 + best] = 0;
    return best;
}
fn addPassiveStack(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const idx = findOrAllocSlot(g, d, dst);
    d.u[idx] +|= 1;
    d.f[idx] = 7.0;
    if (d.u[idx] < 3) return;
    d.u[idx] = 0;
    d.f[idx] = 0;
    d.f[4 + idx] = 7.0;
    g.hit(.{ .src = src, .dst = dst, .amount = c.effect.levelLerp(h.level, 35.0, 205.0) + 0.50 * c.st(g, src).?.ap, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
}

const t = c.std.testing;
fn rigVelkoz(fx: ?f32) !c.Rig {
    var r = try c.Rig.init(.velkoz);
    r.maxFoe();
    r.fullMp();
    if (fx) |x| r.foeAt(x, 7000);
    return r;
}
fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
test "velkoz passive 3 stacks trigger true damage and research R" {
    var r = try rigVelkoz(6700);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const hp0 = r.foeHp(r.foe);
    go(&r, 1, 6700, 0.90);
    try t.expect(r.foeHp(r.foe) < hp0);
    go(&r, 2, 6700, 0.85);
    try t.expect(isResearched(c.dynConst(h), r.foe));
    const hp_r = r.foeHp(r.foe);
    go(&r, 3, 6700, 1.0);
    try t.expect(r.foeHp(r.foe) < hp_r and r.hasBuff(r.foe, .slow));
}
test "velkoz Q splits on recast and W uses 2 charges" {
    var r = try rigVelkoz(null);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    try t.expect(h.spell.charges[1].max == 2 and h.spell.charges[1].charges == 2);
    go(&r, 1, 6800, 1.65);
    try t.expectEqual(@as(u8, 1), h.spell.charges[1].charges);
    go(&r, 1, 6800, 0.25);
    try t.expectEqual(@as(u8, 0), h.spell.charges[1].charges);
    go(&r, 0, 7200, 0.35);
    try t.expectEqual(@as(u8, 1), c.dynConst(h).u[4]);
    r.cast(0, .{ .x = 7200, .y = 7000 });
    r.tick();
    var splits: usize = 0;
    var q = r.g.w.query(&.{.proj});
    while (q.next()) |pr| splits += @intFromBool(pr.get(.proj).src.eql(r.me) and pr.get(.proj).size == K.q_s_size);
    try t.expect(c.dynConst(h).u[4] == 0 and splits == 2);
}
test "velkoz E knocks back close targets" {
    var r = try rigVelkoz(6550);
    defer r.deinit();
    const start_x = r.foePos().x;
    go(&r, 2, 6550, 0.35);
    try t.expectApproxEqAbs(start_x, r.foePos().x, 1.0);
    r.run(0.55);
    try t.expect(r.foePos().x > start_x + 50.0);
}

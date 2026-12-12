const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 680), .q_spd = @as(f32, 1500), .w_dur = @as(f32, 3.0), .e_dur = @as(f32, 4.0), .r_r = @as(f32, 160), .r_arm = @as(f32, 1.0), .r_fuse = @as(f32, 0.22), .r_dur = @as(f32, 300.0), .r_slow = @as(f32, 4.0), .r_tag = @as(u8, 84) };
const q_abs = blk: {
    var arr: [2][5]c.data.Ability = undefined;
    for ([_]f32{ 1.0, 2.0 }, [_][]const u8{ "致盲目标", "致盲非英雄目标" }, 0..) |m, desc, k| for (&arr[k], 0..) |*a, i| {
        a.* = .{ .name = "致盲", .desc = desc, .kind = .special, .style = .bolt_magic, .cd = 7, .mana = 70, .dtype = .magic, .cc = .blind, .cc_dur = m * (2.0 + 0.25 * @as(f32, @floatFromInt(i))) };
    };
    break :blk arr;
};

pub const def: c.data.HeroDef = .{
    .name = "提莫",
    .title = "迅捷斥候",
    .role = "射手",
    .lore = "身手敏捷、善于在草丛潜伏并布设剧毒蘑菇的侦察兵。",
    .passive = .{ "游击战术", "静止 1.5 秒进入隐身，草丛内移动不破隐；解除隐身获得 20–80% 攻速加成。" },
    .base = .{ .hp = 600, .mp = 334, .hp_regen = 1.1, .mp_regen = 1.9, .ad = 54, .armor = 24, .mr = 30, .attack_speed = 0.69, .ms = 330, .range = 500 },
    .per = .{ .hp = 104, .mp = 25, .hp_regen = 0.13, .mp_regen = 0.09, .ad = 3.0, .armor = 4.95, .mr = 1.3, .as_pct = 0.0338 },
    .projectile_speed = 1300,
    .visual_base = .irelia,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .riftmaker, .rabadons, .void_staff, .zhonyas },
    .abilities = .{
        .{ .name = "致盲", .desc = "发射毒镖造成 80–260 (+70% AP) 魔法伤害并致盲敌人 2–3 秒（对小兵致盲时间翻倍）。", .kind = .special, .style = .bolt_magic, .cd = 7, .mana = 70, .dmg = 80, .dmg_per = 45, .ap = 0.70, .dtype = .magic, .range = K.q_r, .speed = K.q_spd, .cc = .blind, .cc_dur = 2.0, .windup = 0.25, .recover = 0.1 },
        .{ .name = "移动速度", .desc = "被动提升 12–28% 移速；主动开启在 3 秒内提升至 24–56% 移速并免疫减速。", .kind = .special, .style = .buff_haste, .cd = 14, .mana = 40, .ms_pct = 0.24, .buff_dur = K.w_dur, .windup = 0.0, .recover = 0.0 },
        .{ .name = "毒性射击", .desc = "被动：普攻附加可叠加毒素，每秒造成 6–30 (+10% AP) 魔法伤害，持续 4 秒（对野怪 160%）。", .kind = .special, .style = .bolt_phys, .cd = 0, .mana = 0, .dmg = 6, .dmg_per = 6, .ap = 0.10, .dtype = .magic },
        .{ .name = "毒陷阱", .desc = "消耗 1 充能投掷持续 5 分钟的毒蘑菇（落于已有蘑菇上可弹跳 350/450/550），触发后造成每跳 50–112.5 (+12.5% AP) 共 4 秒魔法伤害并减速 30–50%。", .kind = .special, .style = .ult_control, .cd = 0.25, .mana = 75, .dmg = 50, .dmg_per = 31.25, .ap = 0.125, .dtype = .magic, .range = 600, .radius = K.r_r, .cc = .slow, .cc_dur = K.r_slow, .cc_amt = 0.30, .windup = 0.25, .recover = 0.1 },
    },
};

fn syncRCharges(h: *c.comp.Hero) void {
    if (h.rank[3] == 0) return;
    const recharge: f32 = if (h.rank[3] == 1) 30.0 else if (h.rank[3] == 2) 25.0 else 20.0;
    if (c.dyn(h).u[1] == 0) c.spellbook.initCharges(h, 3, 3, recharge, 3) else if (c.dyn(h).u[1] != h.rank[3]) h.spell.charges[3].recharge = recharge;
    c.dyn(h).u[1] = h.rank[3];
}
fn breakStealth(g: *c.Game, e: c.Entity, h: *c.comp.Hero, grant_as: bool) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    const was = d.u[0] != 0 or u.stealth != .none;
    u.stealth = .none;
    d.u[0] = 0;
    d.f[0] = 0;
    if (grant_as and was) {
        d.f[1] = 3.0;
        d.f[2] = c.effect.levelLerp(h.level, 0.20, 0.80);
    }
}
fn findQTarget(g: *c.Game, src: c.Entity, cursor: c.Vec2, range: f32) c.Entity {
    const team = c.teamOf(g, src);
    const pos = c.posOf(g, src);
    const limit = range + c.radiusOf(g, src);
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const tp = r.get(.pos).p;
        if (!u.kind.structure() and g.aimable(r.e, team) and !c.kits.realmIsolated(g, src, r.e) and tp.dist(pos) <= limit + u.radius and tp.dist(cursor) < best_d) {
            best_d = tp.dist(cursor);
            best = r.e;
        }
    }
    return best;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    if (sp.origin_slot >= 4) return sp.def.mana;
    return @max(([4]f32{ 0, 0, 0, 35 })[sp.origin_slot], c.manaLinear(sp.rank, ([4]f32{ 70, 40, 0, 75 })[sp.origin_slot], ([4]f32{ 5, 0, 0, -20 })[sp.origin_slot]));
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0 and d.f[2] > 0) s.as_pct += d.f[2];
    if (h.rank[1] > 0) {
        const w_p = 0.12 + 0.04 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
        s.ms *= (1.0 + if (d.f[3] > 0) w_p * 2.0 else w_p);
    }
}
pub fn onIncomingCc(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    return cc == .slow and c.dynConst(h).f[3] > 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 0) !findQTarget(g, e, cursor orelse c.posOf(g, e), K.q_r).isNone() else slot != 2;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: u8) void {
    breakStealth(g, e, h, true);
}
pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    if (c.dyn(h).u[0] == 0) c.dyn(h).f[0] = 0;
}
fn trapCount(g: *const c.Game, owner: c.Entity, at: ?c.Vec2) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| if (f.kind == .trap and f.left > 0 and f.owner.eql(owner) and f.tag == K.r_tag and (at == null or f.p.dist(at.?) < 1.0)) {
        n +|= 1;
    };
    return n;
}
fn fireTrapCue(g: *c.Game, src: c.Entity, d: *c.kits.DynState, k: usize) void {
    d.u[4 + k] = 0;
    d.perm_f = g.time;
    g.emit(.{ .area = .{ .p = d.pt[2 + k], .dir = 0, .radius = K.r_r, .a = &def.abilities[3], .src = src, .variant = 0 } });
}
fn landTrap(g: *c.Game, e: c.Entity, team: u8, d: *c.kits.DynState, slot_i: usize) void {
    const land = g.nav.snap(d.pt[slot_i]);
    _ = c.spawnTrap(g, e, land, K.r_r, .{ .arm_t = K.r_arm, .dur = K.r_dur, .dmg = d.f[6 + slot_i], .cc = .slow, .cc_dur = K.r_slow, .cc_amt = d.f[8 + slot_i], .tag = K.r_tag, .slot = 3, .charge_dur = K.r_arm, .fuse_dur = K.r_fuse });
    g.fx(land, .{ .kind = .telegraph_ring, .dur = K.r_arm, .radius = K.r_r, .team = team, .color = c.data.hero(.teemo).abilities[3].color });
    g.emit(.{ .area = .{ .p = land, .dir = d.f[10 + slot_i], .radius = K.r_r, .a = &def.abilities[3], .src = e, .variant = 1 } });
    d.u[6] = trapCount(g, e, null);
    d.u[2 + slot_i] = 0;
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (h.rank[2] > 0) .{ .hit_style = .bolt_phys, .vfx_slot = 2 } else .{};
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (flags.ability and !flags.proc and !tu.kind.structure()) {
        const dst_pos = c.posOf(g, dst);
        for (0..2) |k| if (d.u[4 + k] != 0 and trapCount(g, src, d.pt[2 + k]) == 0 and d.pt[2 + k].dist(dst_pos) <= K.r_r + tu.radius + 1.0) {
            fireTrapCue(g, src, d, k);
            break;
        };
    }
    if (!flags.basic or flags.proc or tu.kind.structure() or h.rank[2] == 0) return;
    const b = c.buf(g, dst) orelse return;
    const per_sec = (6.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5) + 1)) + 0.10 * c.st(g, src).?.ap) * (if (tu.kind.wild()) @as(f32, 1.6) else 1.0);
    const existing: f32 = for (b.list) |x| {
        if (x.kind == .burn and x.src.eql(src)) break x.value;
    } else 0;
    b.add(.{ .kind = .burn, .value = @min(per_sec * 5.0, existing + per_sec), .time = K.e_dur, .src = src });
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    switch (ctx.spell.origin_slot) {
        0 => {
            const tgt = findQTarget(ctx.g, ctx.e, ctx.cursor, K.q_r);
            if (tgt.isNone()) return;
            _ = c.spawnHoming(ctx.g, ctx.e, tgt, &q_abs[@intFromBool(c.unit(ctx.g, tgt).?.kind != .hero)][c.rankIdx(rank, 5)], ctx.dmg, .{ .start = pos, .speed = K.q_spd, .dtype = .magic, .color = ctx.spell.def.color, .size = 24, .vfx_slot = 0, .vfx_variant = 1, .hit_style = .bolt_magic });
        },
        1 => {
            d.f[3] = K.w_dur;
            if (c.buf(ctx.g, ctx.e)) |b| b.remove(.slow);
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0, .radius = 120, .a = ctx.spell.def, .src = ctx.e } });
        },
        3 => {
            syncRCharges(ctx.h);
            const r_idx = c.rankIdx(rank, 3);
            const max_r = 600.0 + 150.0 * @as(f32, @floatFromInt(r_idx));
            const dir = c.dirTo(pos, ctx.cursor);
            const land0 = if (ctx.cursor.sub(pos).len() > max_r) pos.add(dir.mul(max_r)) else ctx.cursor;
            const dist0 = @max(1.0, pos.dist(land0));
            const flight_t = c.std.math.clamp(dist0 / 1200.0, 0.18, 0.50);
            const slot_i: usize = if (d.u[2] == 0) 0 else if (d.u[3] == 0) 1 else blk: {
                landTrap(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), d, 0);
                break :blk 0;
            };
            _ = c.spawnLinear(ctx.g, ctx.e, land0, ctx.spell.def, 0, .{ .start = pos, .dir = dir, .speed = dist0 / flight_t, .range = dist0, .width = 24, .size = 24, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = 2.0, .vfx_slot = 3 });
            d.u[2 + slot_i] = 1;
            d.pt[slot_i] = land0;
            d.f[4 + slot_i] = flight_t;
            d.f[6 + slot_i] = ctx.dmg * 4.0;
            d.f[8 + slot_i] = 0.30 + 0.10 * @as(f32, @floatFromInt(r_idx));
            d.f[10 + slot_i] = dir.angle();
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    syncRCharges(h);
    const d = c.dyn(h);
    for (0..2) |ti| {
        if (d.u[2 + ti] == 0) continue;
        d.f[4 + ti] -= c.dt;
        if (d.f[4 + ti] > 0) continue;
        if (d.u[2 + ti] <= 3 and for (g.fields.list) |f| {
            if (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.p.dist(d.pt[ti]) <= 130.0) break true;
        } else false) {
            const bdir = c.Vec2.fromAngle(d.f[10 + ti]);
            const bounce_dist = 350.0 + 100.0 * @as(f32, @floatFromInt(c.rankIdx(@max(@as(u8, 1), h.rank[3]), 3)));
            const bflight: f32 = 0.34;
            _ = c.spawnLinear(g, e, d.pt[ti], &def.abilities[3], 0, .{ .start = d.pt[ti], .dir = bdir, .speed = bounce_dist / bflight, .range = bounce_dist, .width = 24, .size = 24, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = 1.6, .vfx_slot = 3 });
            d.pt[ti] = d.pt[ti].add(bdir.mul(bounce_dist));
            d.f[4 + ti] = bflight;
            d.u[2 + ti] += 1;
        } else landTrap(g, e, c.teamOf(g, e), d, ti);
    }
    for (0..2) |k| if (d.u[4 + k] != 0 and trapCount(g, e, d.pt[2 + k]) == 0) fireTrapCue(g, e, d, k);
    for (g.fields.list) |f| {
        if (f.kind != .trap or f.left <= 0 or !f.owner.eql(e) or f.tag != K.r_tag or f.fuse_t <= 0) continue;
        if ((d.u[4] != 0 and d.pt[2].dist(f.p) < 1.0) or (d.u[5] != 0 and d.pt[3].dist(f.p) < 1.0)) continue;
        for (0..2) |k| if (d.u[4 + k] == 0) {
            d.u[4 + k] = 1;
            d.pt[2 + k] = f.p;
            break;
        };
    }
    d.u[6] = @min(d.u[6], trapCount(g, e, null));
    if (c.tickWindow(&d.f[1])) d.f[2] = 0;
    c.tickDown(&d.f[3], c.dt);
    const u = c.unit(g, e) orelse return;
    const pos = c.pos(g, e) orelse return;
    const m = c.mov(g, e) orelse return;
    const disrupted = u.reveal > 0 or h.cast.slot < 4 or ((pos.p.dist(pos.prev) > 0.5 or m.dash_t > 0) and u.brush == 0);
    if (d.u[0] != 0) {
        if (u.stealth == .none or disrupted) breakStealth(g, e, h, true);
    } else if (disrupted) {
        d.f[0] = 0;
        if (u.stealth != .none) breakStealth(g, e, h, false);
    } else {
        d.f[0] += c.dt;
        if (d.f[0] >= 1.5) {
            u.stealth = .invisible;
            d.u[0] = 1;
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => c.aiTarget(ctx, K.q_r),
        1 => ctx.ehp.hp < ctx.ehp.max * 0.9 and c.aiSelf(ctx, ctx.st.range + 250),
        2 => false,
        3 => c.aiLead(ctx, 600, 0.2),
        else => c.standardAiCombo(ctx),
    };
}

const t = c.std.testing;
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) f32 {
    const hp0 = r.foeHp(r.foe);
    r.cast(slot, at);
    r.run(sec);
    return hp0;
}
test "teemo passive stealth enters after 1.5s still and grants attack speed on break" {
    var r = try c.Rig.init(.teemo);
    defer r.deinit();
    const base_as = c.st(r.g, r.me).?.as_pct;
    r.g.command(r.me, .{ .move = r.myPos() });
    r.run(1.8);
    try t.expect(c.unit(r.g, r.me).?.stealth == .invisible and !r.g.seen(r.me, 1));
    r.g.command(r.me, .{ .move = r.myPos().add(.{ .x = 200, .y = 200 }) });
    r.run(0.15);
    try t.expect(c.unit(r.g, r.me).?.stealth == .none and c.st(r.g, r.me).?.as_pct >= base_as + 0.79);
}
test "teemo q blinds target and prevents basic attack damage" {
    var r = try c.Rig.init(.teemo);
    defer r.deinit();
    r.fullMp();
    r.foeAt(r.myPos().x + 400, r.myPos().y);
    const hp0 = castRun(&r, 0, r.foePos(), 0.7);
    try t.expect(r.foeHp(r.foe) < hp0 - 150.0 and r.hasBuff(r.foe, .blind));
    const my_hp_before = r.myHp();
    r.g.command(r.foe, .{ .attack = r.me });
    r.run(1.0);
    try t.expect(r.myHp() >= my_hp_before - 1.0);
}
test "teemo w grants move speed and slow immunity while e stacks poison" {
    var r = try c.Rig.init(.teemo);
    defer r.deinit();
    r.fullMp();
    r.foeAt(r.myPos().x + 350, r.myPos().y);
    const ms_passive = c.st(r.g, r.me).?.ms;
    _ = castRun(&r, 1, r.myPos(), 0.1);
    try t.expect(c.st(r.g, r.me).?.ms > ms_passive * 1.15 and !c.applyCc(r.g, r.foe, r.me, .slow, 2.0, 0.50));
    try t.expectEqual(@as(u8, 2), modifyBasicAttack(r.g, r.me, c.hero(r.g, r.me).?, r.foe).vfx_slot);
    r.attack(r.foe);
    r.run(1.8);
    try t.expect(for (c.buf(r.g, r.foe).?.list) |b| {
        if (b.kind == .burn and b.src.eql(r.me)) break b.value >= 59.0;
    } else false);
}
test "teemo r launches arcing projectile, bounces off existing trap, telegraphs arming, and detonates with slow and damage" {
    var r = try c.Rig.init(.teemo);
    defer r.deinit();
    r.fullMp();
    const diag = c.Vec2.init(1, 1).norm();
    const first_spot = r.myPos().add(diag.mul(300));
    r.foeAt(r.myPos().x + diag.x * 850, r.myPos().y + diag.y * 850);
    const hp0 = castRun(&r, 3, first_spot, 0.35);
    var pq = r.g.w.query(&.{.proj});
    try t.expect(while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 3 and pr.get(.proj).arc_h > 1.0) break true;
    } else false);
    r.run(0.25);
    var fq = r.g.w.query(&.{.fx});
    try t.expect(while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.r_r) break true;
    } else false);
    _ = castRun(&r, 3, first_spot, 1.9);
    try t.expect(for (r.g.fields.list) |f| {
        if (f.kind == .trap and f.left > 0 and f.owner.eql(r.me) and f.fuse_t > 0) break true;
    } else false);
    r.run(0.35);
    try t.expect(r.hasBuff(r.foe, .slow) and r.foeHp(r.foe) < hp0 - 200.0 and c.dynConst(c.hero(r.g, r.me).?).perm_f > 0);
}

const c = @import("common.zig");

const K = .{ .q_tag = @as(u8, 71), .q_w = @as(f32, 120) };
pub const def: c.data.HeroDef = .{
    .name = "迦娜",
    .title = "风暴之怒",
    .role = "辅助 / 法师",
    .lore = "呼啸的狂风守护着同行者，也能在一瞬之间将逼近的敌人吹散。",
    .passive = .{ "顺风而行", "附近面向她的友方英雄获得6%额外移速；普攻和鹰风附加自身额外移速30%的魔法伤害。" },
    .base = .{ .hp = 570, .mp = 350, .hp_regen = 1.1, .mp_regen = 2.3, .ad = 47, .armor = 28, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 550 },
    .per = .{ .hp = 84, .mp = 64, .hp_regen = 0.11, .mp_regen = 0.15, .ad = 2.5, .armor = 4.2, .mr = 1.3, .as_pct = 0.025 },
    .projectile_speed = 1200,
    .visual_base = .irelia,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "呼啸风暴", .desc = "召唤充能至多3秒的旋风；再次施放向目标方向发射，造成魔法伤害并击飞0-1.25秒。", .kind = .special, .style = .zone_magic, .cd = 14, .mana = 90, .dmg = 55, .dmg_per = 35, .ap = 0.50, .dtype = .magic, .range = 1100, .radius = K.q_w, .speed = 880, .pierce = true, .cc = .knockup, .cc_dur = 0.50 },
        .{ .name = "鹰风", .desc = "被动：幽灵单位且提升移速。主动：向目标发射空气元素，造成魔法伤害并减速2秒。", .kind = .special, .style = .bolt_magic, .cd = 8, .cd_per = 0.5, .mana = 50, .dmg = 55, .dmg_per = 30, .ap = 0.50, .dtype = .magic, .range = 550, .radius = 55, .speed = 1600, .windup = 0.245, .recover = 0.05, .cc = .slow, .cc_amt = 0.20, .cc_dur = 2.0 },
        .{ .name = "风暴之眼", .desc = "为友方英雄、防御塔或自己提供4秒护盾与额外攻击力；技能命中英雄减速或击飞时返还20%冷却。", .kind = .special, .style = .buff_shield, .cd = 16, .cd_per = 1.0, .mana = 70, .range = 800, .shield = 80, .shield_per = 40, .buff_dur = 4.0 },
        .{ .name = "孟番", .desc = "击退周围敌人并引导最多3秒，每0.25秒治疗自身与附近友军。", .kind = .special, .style = .ult_control, .cd = 130, .cd_per = 15, .mana = 100, .radius = 700, .buff_dur = 3.0 },
    },
};

fn statsOrBase(g: *const c.Game, e: c.Entity) c.data.Stats {
    return if (c.st(g, e)) |s| s.* else def.base;
}
fn findQChargeField(g: *c.Game, e: c.Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.tag == K.q_tag and f.owner.eql(e) and f.left > 0) return f;
    return null;
}
fn qTelegraph(g: *c.Game, team: u8, upd: ?struct { o: c.Vec2, d: c.Vec2, r: f32 }) void {
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind != .telegraph_rect or fx.team != team or fx.width != K.q_w) continue;
        if (upd) |u| {
            fx.radius = u.r;
            fx.to = u.o.add(u.d.mul(u.r));
        } else g.w.kill(fr.e);
    }
}
fn clearChannel(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    h.kit.dyn.channel = .{};
    g.fields.clearSlot(g, e, 3);
}
fn releaseQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero) bool {
    const qf = findQChargeField(g, e) orelse return false;
    const clamped_s = c.std.math.clamp(4.0 - qf.left, 0.0, 3.0);
    const frac = clamped_s / 3.0;
    const origin = qf.p;
    const dir = qf.p2;
    qf.* = .{};
    const st = statsOrBase(g, e);
    const rf: f32 = @floatFromInt(c.rankIdx(h.rank[0], 5));
    const dmg = (55.0 + 35.0 * rf) + 0.50 * st.ap + ((10.0 + 5.0 * rf) + 0.10 * st.ap) * clamped_s;
    qTelegraph(g, c.teamOf(g, e), null);
    const d = c.dyn(h);
    d.u[0..3].* = .{ 0, @intFromFloat(@round((0.50 + 0.25 * clamped_s) * 100.0)), 1 };
    _ = c.spawnLinear(g, e, origin, &def.abilities[0], dmg, .{ .start = origin, .dir = dir, .speed = 880.0 + (1408.0 - 880.0) * frac, .range = 1100.0 + (1760.0 - 1100.0) * frac, .width = K.q_w, .dtype = .magic, .pierce = true, .color = c.style.moon, .vfx_slot = 0, .hit_style = .zone_magic, .size = 64 });
    g.emit(.{ .area = .{ .p = origin, .dir = dir.angle(), .radius = K.q_w, .a = &def.abilities[0], .src = e } });
    const cd = def.abilities[0].cooldown(h.rank[0], st);
    h.cd[0] = cd;
    h.cd_max[0] = cd;
    return true;
}
fn findWTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const aim_p = cursor orelse my_pos;
    const Best = struct { e: c.Entity = .none, d: f32 = c.std.math.floatMax(f32) };
    var b: [2]Best = @splat(.{});
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) - u.radius > 550) continue;
        const cur_d = p.dist(aim_p);
        const idx: usize = @intFromBool(u.kind != .hero);
        if (cur_d < b[idx].d) b[idx] = .{ .e = r.e, .d = cur_d };
    }
    return if (!b[0].e.isNone() and (cursor == null or b[0].d <= 220 or b[1].e.isNone() or b[0].d <= b[1].d + 80)) b[0].e else b[1].e;
}
fn monsoonHealPulse(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, ap: f32) void {
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const heal_amt = 25.0 + 12.5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[3], 3))) + 0.125 * ap;
    for (g.heroes[team]) |ally| {
        const u = g.aliveUnit(ally) orelse continue;
        if (!ally.eql(e) and c.kits.realmIsolated(g, e, ally)) continue;
        if (c.posOf(g, ally).dist(my_pos) - u.radius <= 700) _ = c.healUnit(g, e, ally, heal_amt);
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    if (!u.alive) {
        d.u[0] = 0;
        d.u[5] = 0;
        if (findQChargeField(g, e)) |qf| qf.* = .{};
        qTelegraph(g, u.team, null);
        return clearChannel(g, e, h);
    }
    d.u[5] = if (h.rank[1] > 0 and h.cd[1] <= 0) 1 else 0;
    const my_pos = c.posOf(g, e);
    for (g.heroes[u.team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const apos = c.pos(g, ally) orelse continue;
        const to_janna = my_pos.sub(apos.p);
        const dist = to_janna.len();
        if (dist <= 1265.0 and (dist <= 1.0 or c.Vec2.fromAngle(apos.face).dot(to_janna.norm()) > 0.0)) c.addBuff(g, ally, .{ .kind = .ms, .value = 0.06, .time = 0.25, .src = e });
    }
    if (d.u[0] == 1) {
        if (findQChargeField(g, e)) |qf| {
            h.cd[0] = 0;
            const elapsed = 4.0 - qf.left;
            const frac = c.std.math.clamp(elapsed / 3.0, 0.0, 1.0);
            qf.radius = 55.0 + 45.0 * frac;
            qTelegraph(g, u.team, .{ .o = qf.p, .d = qf.p2, .r = 1100.0 + (1760.0 - 1100.0) * frac });
            if (elapsed >= 3.0) _ = releaseQ(g, e, h);
        } else {
            d.u[0] = 0;
            qTelegraph(g, u.team, null);
        }
    }
    for (g.heroes[u.team]) |ally| {
        if (g.aliveUnit(ally) == null or (if (c.hp(g, ally)) |ahp| ahp.shield > 0 else true)) continue;
        const ab = c.buf(g, ally) orelse continue;
        var changed = false;
        for (&ab.list) |*b| if (b.kind == .stats and b.src.eql(e) and b.stats.ad > 0) {
            b.* = .{};
            changed = true;
        };
        if (changed) ab.settle();
    }
    const ch = &h.kit.dyn.channel;
    if (ch.active and ch.slot == 3) {
        if (c.buf(g, e)) |mb| if (c.effect.blocksCast(mb)) return clearChannel(g, e, h);
        const elapsed = ch.dur - ch.t;
        const st = statsOrBase(g, e);
        while (d.u[4] < 12 and elapsed >= 0.25 * @as(f32, @floatFromInt(d.u[4]))) {
            d.u[4] += 1;
            monsoonHealPulse(g, e, h, st.ap);
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[1] > 0) s.ms += s.ms * (([5]f32{ 0.06, 0.07, 0.08, 0.09, 0.10 })[c.rankIdx(h.rank[1], 5)] + 0.02 * (s.ap / 100.0));
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return h.rank[1] > 0;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0 and c.dynConst(h).u[0] == 1) return 0;
    return if (slot < 3) ([3]f32{ 90, 50, 70 })[slot] + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[slot], 5))) else if (slot == 3) 100 else 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, _: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return .{ .magic_bonus = @max(0.0, statsOrBase(g, e).ms - def.base.ms) * 0.30 };
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 1) !findWTarget(g, e, cursor).isNone() else true;
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    if (c.hero(g, e)) |h| if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) clearChannel(g, e, h);
    return false;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 3 and h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) clearChannel(g, e, h);
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot != 3) return;
    const d = c.dyn(h);
    const st = statsOrBase(g, e);
    while (d.u[4] < 12) {
        d.u[4] += 1;
        monsoonHealPulse(g, e, h, st.ap);
    }
    g.fields.clearSlot(g, e, 3);
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    return slot == 0 and h.rank[0] > 0 and c.dynConst(h).u[0] == 1 and releaseQ(g, e, h);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or dealt <= 0) return;
    const db = c.buf(g, dst) orelse return;
    const d = c.dyn(h);
    var refund_slot: ?usize = null;
    if (db.has(.knockup)) {
        const k_dur = @as(f32, @floatFromInt(d.u[1])) / 100.0;
        for (&db.list) |*b| b.time = if (k_dur > 0.50 and b.kind == .knockup and b.src.eql(src)) @max(b.time, k_dur) else b.time;
        refund_slot = 2;
    } else if (db.has(.slow) and d.u[3] == 1) {
        const slow_amt = @min(0.99, ([5]f32{ 0.20, 0.24, 0.28, 0.32, 0.36 })[c.rankIdx(h.rank[1], 5)] + 0.06 * (statsOrBase(g, src).ap / 100.0));
        for (&db.list) |*b| if (b.kind == .slow and b.src.eql(src)) {
            b.value = @max(b.value, slow_amt);
            b.time = @max(b.time, 2.0);
        };
        refund_slot = 3;
    }
    if (refund_slot) |si| if (tu.kind == .hero and d.u[si] == 1) {
        d.u[si] = 0;
        h.cd[2] *= 0.80;
    };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const team = c.teamOf(ctx.g, ctx.e);
    const my_pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            if (d.u[0] == 1 and releaseQ(ctx.g, ctx.e, ctx.h)) return;
            const dir = c.dirTo(my_pos, ctx.cursor);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);
            if (c.spawnZone(ctx.g, ctx.e, my_pos, 55.0, 4.0, .{ .slot = 0, .tag = K.q_tag, .charge_dur = 3.0 })) |f| {
                f.dir = dir.angle();
                f.p2 = dir;
                d.u[0] = 1;
                ctx.h.cd[0] = 0;
                ctx.g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = 3.0, .radius = 1100.0, .width = K.q_w, .dir = dir.angle(), .to = my_pos.add(dir.mul(1100.0)), .team = team, .color = c.style.vfx_pal.ice });
            }
        },
        1 => {
            const tgt = findWTarget(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            d.u[3] = 1;
            d.u[5] = 0;
            _ = c.spawnHoming(ctx.g, ctx.e, tgt, &def.abilities[1], 55.0 + 30.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + 0.50 * ctx.stats.ap + 0.30 * @max(0.0, statsOrBase(ctx.g, ctx.e).ms - def.base.ms), .{ .start = my_pos, .speed = 1600.0, .dtype = .magic, .color = c.style.moon, .vfx_slot = 1, .hit_style = .bolt_magic, .size = 24 });
        },
        2 => {
            var tgt = ctx.e;
            var best_cur: f32 = my_pos.dist(ctx.cursor);
            var q = ctx.g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const tu = r.get(.unit);
                if (!tu.alive or tu.team != team or (tu.kind != .hero and tu.kind != .tower) or c.kits.realmIsolated(ctx.g, ctx.e, r.e)) continue;
                const p = r.get(.pos).p;
                if (p.dist(my_pos) - tu.radius > 800) continue;
                const cur_d = p.dist(ctx.cursor);
                if (cur_d < best_cur) {
                    best_cur = cur_d;
                    tgt = r.e;
                }
            }
            const rf: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
            const shield_amt = 80.0 + 40.0 * rf + 0.55 * ctx.stats.ap;
            const tgt_pos = c.posOf(ctx.g, tgt);
            if (c.buf(ctx.g, tgt)) |tb| {
                c.shieldUnit(ctx.g, tgt, shield_amt, 4.0);
                for (&tb.list) |*bx| bx.src = if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) ctx.e else bx.src;
                tb.add(.{ .kind = .stats, .time = 4.0, .stats = .{ .ad = 10.0 + 5.0 * rf + 0.10 * ctx.stats.ap }, .src = ctx.e });
            } else if (c.hp(ctx.g, tgt)) |thp| {
                thp.shield += shield_amt;
                ctx.g.fx(tgt_pos, .{ .kind = .ring, .dur = 4.0, .radius = 110, .color = c.style.vfx_pal.ice });
            }
            ctx.g.emit(.{ .area = .{ .p = tgt_pos, .dir = 0, .radius = 125, .a = &def.abilities[2], .src = ctx.e } });
        },
        3 => {
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            var hit_hero = false;
            for (c.effect.queryCircle(ctx.g, ctx.e, team, my_pos, 700, .{}).slice()) |dst| {
                c.displaceUnit(ctx.g, dst, my_pos, @max(100.0, 875.0 - c.posOf(ctx.g, dst).dist(my_pos)));
                hit_hero = hit_hero or (c.applyCc(ctx.g, ctx.e, dst, .knockup, 0.25, 0) and (if (c.unit(ctx.g, dst)) |du| du.kind == .hero else false));
            }
            if (hit_hero) ctx.h.cd[2] *= 0.80;
            if (c.ord(ctx.g, ctx.e)) |o| o.* = .{};
            if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
            _ = c.spawnZone(ctx.g, ctx.e, my_pos, 700, 3.0, .{ .slot = 3, .follow_owner = true });
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = 700, .a = &def.abilities[3], .src = ctx.e } });
            c.startChannel(ctx.h, 3, 3.0, ctx.cursor, ctx.e, false);
            d.u[4] = 1;
            monsoonHealPulse(ctx.g, ctx.e, ctx.h, ctx.stats.ap);
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (c.dynConst(ctx.h).u[0] == 1) c.aiLead(ctx, 1760, 0.2) else c.aiLead(ctx, 1100, 0.25),
        1 => c.aiTarget(ctx, 550),
        2 => if (my_hp.hp < my_hp.max * 0.9 or ctx.ehp.hp < ctx.ehp.max) c.aiSelf(ctx, 750) else false,
        3 => if (my_hp.hp < my_hp.max * 0.55 or ctx.dist <= 280) c.aiSelf(ctx, 450) else false,
        else => false,
    };
}
fn hasRField(g: *c.Game, owner: c.Entity) bool {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.slot == 3 and f.owner.eql(owner) and f.left > 0) return true;
    return false;
}
fn jstep(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) f32 {
    const pre = r.foeHp(r.foe);
    r.cast(s, at);
    if (sec <= 0) r.tick() else r.run(sec);
    return pre - r.foeHp(r.foe);
}
test "janna P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.janna);
    defer r.deinit();
    r.maxFoe();
    r.fullMp();
    r.foeAt(6850, 7000);
    r.run(0.05);
    r.stop();
    const h = c.hero(r.g, r.me).?;
    _ = jstep(&r, 2, r.myPos(), 0);
    try expect(h.cd[2] > 5.0);
    _ = jstep(&r, 0, r.foePos(), 1.5);
    try expect(c.dynConst(h).u[0] == 1 and r.hasFx(.telegraph_rect));
    const e_cd_pre = h.cd[2];
    try expect(jstep(&r, 0, r.foePos(), 0.6) > 0 and !r.hasFx(.telegraph_rect) and r.hasBuff(r.foe, .knockup) and h.cd[2] < e_cd_pre * 0.85);
    r.run(1.5);
    h.cd = @splat(0);
    r.fullMp();
    r.foeAt(6650, 7000);
    r.g.teleport(r.ally, .{ .x = 6000, .y = 7000 });
    r.run(0.05);
    c.pos(r.g, r.ally).?.face = 0;
    r.run(0.1);
    try expect(r.hasBuff(r.ally, .ms) and modifyBasicAttack(r.g, r.me, h, r.foe).magic_bonus > 0 and ghost(h));
    const base_ad = c.st(r.g, r.me).?.ad;
    _ = jstep(&r, 2, r.myPos(), 0.1);
    var src_sh = false;
    for (c.buf(r.g, r.me).?.list) |bx| src_sh = src_sh or (bx.kind == .shield and bx.src.eql(r.me));
    try expect(c.hp(r.g, r.me).?.shield > 100 and c.st(r.g, r.me).?.ad > base_ad + 20 and src_sh and c.dynConst(h).u[5] == 1);
    try expect(jstep(&r, 1, r.foePos(), 0.5) > 0 and c.dynConst(h).u[5] == 0 and r.hasBuff(r.foe, .slow));
    const jhp = c.hp(r.g, r.me).?;
    jhp.hp = jhp.max * 0.5;
    const dist_pre_r = r.foePos().dist(r.myPos());
    _ = jstep(&r, 3, r.myPos(), 1.0);
    try expect(hasRField(r.g, r.me) and r.foePos().dist(r.myPos()) > dist_pre_r + 150 and r.myHp() > jhp.max * 0.5 + 150 and h.cd[3] > 50);
    _ = onMoveOrder(r.g, r.me, .{ .x = 6500, .y = 7000 });
    try expect(!hasRField(r.g, r.me));
}

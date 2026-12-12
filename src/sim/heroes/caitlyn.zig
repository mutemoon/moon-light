const c = @import("common.zig");

const trap_radius: f32 = 65;
const trap_mark_val: f32 = 77.0;
const net_mark_val: f32 = 78.0;
const r_lock_mark_val: f32 = 79.0;
const r_range: f32 = 3500;

pub const def: c.data.HeroDef = .{
    .name = "凯特琳",
    .title = "皮城女警",
    .role = "射手",
    .lore = "皮尔特沃夫的传奇女警，擅长超远距离狙击、精准爆头与精密陷阱封锁。",
    .passive = .{ "爆头", "第6次普攻（草丛中双倍充能）或攻击被捕兽夹/口径网标记的敌人时触发爆头，造成随等级和暴击率提升的额外物理伤害，并对标记目标拥有1300射程。" },
    .base = .{ .hp = 580, .mp = 315, .hp_regen = 0.7, .mp_regen = 1.48, .ad = 62, .armor = 27, .mr = 30, .attack_speed = 0.681, .ms = 325, .range = 650 },
    .per = .{ .hp = 123.77, .mp = 46.27, .hp_regen = 0.127, .mp_regen = 0.162, .ad = 4.40, .armor = 5.44, .mr = 1.50, .as_pct = 0.04 },
    .projectile_speed = 2500,
    .visual_base = .fiora,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .trinity_force, .bastionbreaker },
    .abilities = .{
        .{ .name = "皮城和平使者", .desc = "发射穿透弹，命中首个敌人后弹体变宽但伤害降为60%；被捕兽夹揭示的目标始终承受全额伤害。", .kind = .special, .style = .bolt_phys, .cd = 10, .cd_per = 1, .mana = 55, .dmg = 50, .dmg_per = 40, .ad = 1.25, .dtype = .physical, .range = 1300, .radius = 60, .speed = 2200, .pierce = true, .windup = 0.625, .recover = 0.05 },
        .{ .name = "约德尔捕兽夹", .desc = "布置陷阱，1秒后激活并束缚首个踩中敌人1.5秒，揭示目标并赋予爆头标记（最多储存3–5层充能）。", .kind = .special, .style = .wall_field, .cd = 0.5, .mana = 20, .range = 800, .radius = trap_radius, .cc = .root, .cc_dur = 1.5 },
        .{ .name = "90口径网", .desc = "向前发射减速网并向反方向后跳390单位，命中目标造成魔法伤害、50%减速并赋予爆头标记。", .kind = .special, .style = .bolt_magic, .cd = 16, .cd_per = 2, .mana = 75, .dmg = 80, .dmg_per = 50, .ap = 0.8, .dtype = .magic, .range = 800, .radius = 70, .speed = 1600, .windup = 0.15, .recover = 0.05, .cc = .slow, .cc_amt = 0.50, .cc_dur = 1.0 },
        .{ .name = "绝杀", .desc = "锁定3500范围内一名敌方英雄引导1秒后发射追踪狙击弹，造成随暴击率加成的巨额物理伤害；被取消时返还至5秒冷却。", .kind = .special, .style = .ult_burst, .cd = 90, .mana = 100, .dmg = 300, .dmg_per = 175, .dtype = .physical, .range = r_range, .radius = 40, .speed = 3200, .windup = 0.375, .recover = 0.05 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn syncTrapCharges(h: *c.comp.Hero, st: c.data.Stats) void {
    if (h.rank[1] == 0) return;
    const max_c = ([_]u8{ 3, 3, 4, 4, 5 })[c.rankIdx(h.rank[1], 5)];
    const recharge = (26.0 - 4.0 * @as(f32, @floatFromInt(h.rank[1] -| 1))) * 100.0 / (100.0 + st.haste);
    if (h.kit.dyn.u[1] == 0) {
        c.spellbook.initCharges(h, 1, max_c, recharge, max_c);
        h.kit.dyn.u[1] = h.rank[1];
    } else if (h.kit.dyn.u[1] != h.rank[1]) {
        const ch = &h.spell.charges[1];
        ch.max = max_c;
        ch.recharge = @max(0.1, recharge);
        if (ch.timer > ch.recharge) ch.timer = ch.recharge;
        if (ch.charges < ch.max and ch.timer <= 0) ch.timer = ch.recharge;
        h.kit.dyn.u[1] = h.rank[1];
    }
}

fn findMark(bf: *c.comp.Buffs, src: c.Entity, val: f32) ?*c.comp.Buff {
    for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) return bx;
    return null;
}
fn markBuff(g: *c.Game, src: c.Entity, dst: c.Entity, val: f32, dur: f32) void {
    if (dst.isNone()) return;
    const bf = c.buf(g, dst) orelse return;
    if (dur > 0) {
        if (findMark(bf, src, val)) |bx| bx.time = @max(bx.time, dur) else bf.add(.{ .kind = .stats, .value = val, .time = dur, .src = src });
        return;
    }
    var changed = false;
    while (findMark(bf, src, val)) |bx| {
        bx.* = .{};
        changed = true;
    }
    if (changed) bf.settle();
}
fn hasMarkBuff(g: *const c.Game, src: c.Entity, dst: c.Entity, val: f32) bool {
    const bf = c.buf(g, dst) orelse return false;
    for (bf.list) |bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02 and bx.time > 0) return true;
    return false;
}
fn hasActiveMark(g: *const c.Game, h: *const c.comp.Hero) bool {
    if (h.kit.dyn.f[1] > 0 and !h.kit.dyn.ent[1].isNone()) if (c.unit(g, h.kit.dyn.ent[1])) |u| if (u.alive) return true;
    return h.kit.dyn.f[2] > 0;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0 and h.rank[0] > 0) c.manaLinear(h.rank[0], 55.0, 5.0) else c.data.hero(h.kind).abilities[slot].mana;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if ((h.kit.dyn.f[1] > 0 and !h.kit.dyn.ent[1].isNone()) or h.kit.dyn.f[2] > 0) 650.0 else 0;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 or slot == 1 or slot == 3;
}
pub fn empoweredAttack(g: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[0] >= 5 or hasActiveMark(g, h);
}

fn findUltTarget(g: *c.Game, e: c.Entity, team: u8, pos: c.Vec2, cursor: ?c.Vec2) c.Entity {
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        if (!g.aimable(fe, team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(pos) > r_range) continue;
        const score = if (cursor) |cur| fp.dist(cur) else fp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = fe;
        }
    }
    return best;
}

pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot != 3 or !findUltTarget(g, e, c.teamOf(g, e), c.posOf(g, e), cursor).isNone();
}

fn windupRect(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, flag: *u8) void {
    if (h.cast.slot == slot) {
        if (flag.* == 0) {
            flag.* = 1;
            const my_pos = c.posOf(g, e);
            const dir = c.dirTo(my_pos, h.cast.at);
            const ab = &def.abilities[slot];
            g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = ab.range, .width = ab.radius, .dir = dir.angle(), .to = my_pos.add(dir.mul(ab.range)), .team = c.teamOf(g, e), .color = ab.color });
        }
    } else flag.* = 0;
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    syncTrapCharges(h, c.st(g, e).?.*);
    windupRect(g, e, h, 0, &d.u[2]);
    windupRect(g, e, h, 2, &d.u[3]);
    if (h.cast.slot == 3) {
        if (d.u[4] == 0) {
            d.u[4] = 1;
            const tgt = findUltTarget(g, e, c.teamOf(g, e), c.posOf(g, e), h.cast.at);
            d.ent[0] = tgt;
            if (!tgt.isNone()) {
                if (c.unit(g, tgt)) |tu| tu.reveal = @max(tu.reveal, def.abilities[3].windup + 0.25);
                markBuff(g, e, tgt, r_lock_mark_val, def.abilities[3].windup + 1.1);
                g.fx(c.posOf(g, tgt), .{ .kind = .telegraph_ring, .dur = def.abilities[3].windup + 1.0, .radius = 115, .team = c.teamOf(g, e), .color = def.abilities[3].color });
            }
        }
    } else if (d.u[4] == 1) {
        d.u[4] = 0;
        if (d.u[6] == 0 and !d.ent[0].isNone()) {
            markBuff(g, e, d.ent[0], r_lock_mark_val, 0);
            d.ent[0] = .none;
        }
    }
    if (d.f[1] > 0) {
        c.tickDown(&d.f[1], c.dt);
        if (d.f[1] <= 0 or g.aliveUnit(d.ent[1]) == null) {
            markBuff(g, e, d.ent[1], trap_mark_val, 0);
            d.f[1] = 0;
            d.ent[1] = .none;
        }
    }
    c.tickDown(&d.f[2], c.dt);
    var has_net_mark = false;
    var bq = g.w.query(&.{ .buffs, .unit, .pos });
    while (bq.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive) continue;
        var trap_snapped = false;
        for (&r.get(.buffs).list) |*x| {
            if (x.kind == .root and x.src.eql(e) and x.dur == 0) {
                x.dur = 1.0;
                trap_snapped = true;
            } else if (x.kind == .stats and x.src.eql(e) and @abs(x.value - net_mark_val) < 0.02 and x.time > 0) has_net_mark = true;
        }
        if (trap_snapped) {
            d.ent[1] = r.e;
            d.f[1] = 3.0;
            tu.reveal = @max(tu.reveal, 3.0);
            markBuff(g, e, r.e, trap_mark_val, 3.0);
            g.emit(.{ .area = .{ .p = r.get(.pos).p, .dir = 0, .radius = trap_radius, .a = &def.abilities[1], .src = e } });
        }
    }
    if (!has_net_mark) d.f[2] = 0;
    if (!d.ent[2].isNone()) {
        if (g.w.get(d.ent[2], .proj)) |qp| {
            if (qp.nhits > 0) {
                if (qp.vfx_variant == 0) {
                    qp.vfx_variant = 1;
                    g.emit(.{ .area = .{ .p = c.posOf(g, d.ent[2]), .dir = qp.dir.angle(), .radius = 90, .a = &def.abilities[0], .src = e } });
                }
                qp.width = 90;
                qp.dmg = d.f[4] * 0.60;
            }
            if (qp.left <= 0) d.ent[2] = .none;
        } else d.ent[2] = .none;
    }
    if (!d.ent[3].isNone()) {
        if (g.w.get(d.ent[3], .proj)) |ep| {
            if (ep.left <= 0) d.ent[3] = .none;
        } else d.ent[3] = .none;
    }
    if (d.u[6] == 1) {
        const ch = &d.channel;
        if (ch.active and ch.slot == 3) {
            if (g.aliveUnit(ch.target)) |tu| {
                tu.reveal = @max(tu.reveal, 0.25);
                if (c.unit(g, e)) |su| su.reveal = @max(su.reveal, 0.25);
                if (c.pos(g, e)) |ps| ps.face = c.posOf(g, ch.target).sub(ps.p).angle();
                return;
            }
            ch.* = .{};
        }
        if (!ch.active or ch.slot == 3) {
            d.u[6] = 0;
            markBuff(g, e, if (!d.ent[0].isNone()) d.ent[0] else ch.target, r_lock_mark_val, 0);
            d.ent[0] = .none;
            h.cd[3] = @min(h.cd[3], 5.0);
            h.cast_lock = 0;
        }
    }
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const st = c.st(g, e).?.*;
    const u = c.unit(g, e).?;
    const tu = c.unit(g, target) orelse return .{};
    if (tu.kind.structure()) return .{};
    const d = c.dyn(h);
    const is_trapped = target.eql(d.ent[1]) and d.f[1] > 0;
    const is_netted = d.f[2] > 0 and hasMarkBuff(g, e, target, net_mark_val);
    if (!is_trapped and !is_netted and d.u[0] < 5) {
        d.u[0] = @min(5, d.u[0] + (if (u.brush != 0) @as(u8, 2) else 1));
        return .{};
    }
    var trap_bonus: f32 = 0;
    if (is_trapped) {
        markBuff(g, e, target, trap_mark_val, 0);
        d.f[1] = 0;
        d.ent[1] = .none;
        if (h.rank[1] > 0) trap_bonus = 35.0 + 45.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)) + 0.30 * bonusAd(h, st);
    } else if (is_netted) {
        markBuff(g, e, target, net_mark_val, 0);
        d.f[2] = 0;
    } else d.u[0] = 0;
    const base_scale: f32 = if (tu.kind != .hero) 1.10 else if (h.level >= 13) 1.00 else if (h.level >= 7) 0.80 else 0.60;
    return .{ .bonus = st.ad * (base_scale + st.crit * (1.0 + st.crit_dmg)) + trap_bonus, .hit_style = c.data.hero(h.kind).abilities[0].style, .vfx_slot = 3, .vfx_variant = 1 };
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (tu.kind.structure() or !flags.ability or flags.proc) return;
    const d = c.dyn(h);
    if (!d.ent[3].isNone()) if (g.w.get(d.ent[3], .proj)) |ep| if (c.posOf(g, d.ent[3]).dist(c.posOf(g, dst)) <= ep.width + tu.radius + 90.0) {
        d.f[2] = 2.0;
        markBuff(g, src, dst, net_mark_val, 2.0);
        d.ent[3] = .none;
        return;
    };
    if (dst.eql(d.ent[1]) and d.f[1] > 0 and !d.ent[2].isNone()) if (g.w.get(d.ent[2], .proj)) |qp| {
        const hit_by_q = for (qp.hits[0..qp.nhits]) |he| {
            if (he.eql(dst)) break true;
        } else false;
        if (hit_by_q and qp.dmg < d.f[4] * 0.9) g.hit(.{ .src = src, .dst = dst, .amount = d.f[4] * 0.40, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = c.data.hero(h.kind).abilities[0].style });
    };
}

pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, target: c.Entity) void {
    if (slot != 3) return;
    const d = c.dyn(h);
    d.u[6] = 0;
    h.cast_lock = 0;
    markBuff(g, e, d.ent[0], r_lock_mark_val, 0);
    markBuff(g, e, target, r_lock_mark_val, 0);
    d.ent[0] = .none;
    if (g.aliveUnit(target) == null) {
        h.cd[3] = @min(h.cd[3], 5.0);
        return;
    }
    const r_ab = &c.data.hero(h.kind).abilities[3];
    const my_pos = c.posOf(g, e);
    const dir = c.dirTo(my_pos, c.posOf(g, target));
    const start = my_pos.add(dir.mul(c.radiusOf(g, e)));
    _ = c.spawnHoming(g, e, target, r_ab, d.f[6], .{ .start = start, .dtype = .physical, .flags = .{ .ability = true }, .size = 40 });
    g.emit(.{ .area = .{ .p = start, .dir = dir.angle(), .radius = 40, .a = r_ab, .src = e, .variant = 1 } });
}

fn trimOldestTrap(g: *c.Game, owner: c.Entity, max_traps: u8) void {
    while (true) {
        var count: u8 = 0;
        var oldest_idx: ?usize = null;
        var oldest_left: f32 = c.std.math.floatMax(f32);
        for (g.fields.list, 0..) |f, i| {
            if (f.kind != .trap or f.left <= 0 or !f.owner.eql(owner) or f.tag != 77) continue;
            count += 1;
            if (f.left < oldest_left) {
                oldest_left = f.left;
                oldest_idx = i;
            }
        }
        if (count < max_traps) break;
        if (oldest_idx) |idx| g.fields.list[idx] = .{} else break;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);
    const u = c.unit(g, e).?;
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            const r_f: f32 = @floatFromInt(ctx.spell.rank -| 1);
            const full_dmg = 50.0 + 40.0 * r_f + (1.25 + 0.20 * r_f) * ctx.stats.ad;
            d.f[4] = full_dmg;
            d.ent[2] = c.spawnLinear(g, e, ctx.cursor, &def.abilities[0], full_dmg, .{ .dir = dir, .color = a.color, .size = 45 });
        },
        1 => {
            const trap_pos = g.nav.snap(pos.add(dir.mul(@min(ctx.cursor.sub(pos).len(), a.range))));
            trimOldestTrap(g, e, ([_]u8{ 3, 3, 4, 4, 5 })[c.rankIdx(ctx.spell.rank, 5)]);
            _ = c.spawnTrap(g, e, trap_pos, trap_radius, .{ .arm_t = 1.0, .dur = 25.0 + 5.0 * @as(f32, @floatFromInt(ctx.spell.rank)), .dtype = .physical, .cc = .root, .cc_dur = 1.5, .cc_amt = 1.0, .tag = 77, .slot = 1 });
            g.fx(trap_pos, .{ .kind = .telegraph_ring, .dur = 1.0, .radius = trap_radius, .team = u.team, .color = a.color });
        },
        2 => {
            d.ent[3] = c.spawnLinear(g, e, ctx.cursor, &def.abilities[2], ctx.dmg, .{ .dir = dir, .color = a.color, .size = 38 });
            _ = c.dashUnit(g, e, .{ .cursor = pos.sub(dir.mul(390.0)), .range = 390.0, .speed = 1100.0, .wall_mode = .cross_if_landable });
            if (c.pos(g, e)) |p_comp| p_comp.face = dir.angle();
        },
        3 => {
            const target = findUltTarget(g, e, u.team, pos, ctx.cursor);
            if (target.isNone()) {
                d.u[4] = 0;
                d.ent[0] = .none;
                h.cd[3] = @min(h.cd[3], 5.0);
                return;
            }
            const r_f: f32 = @floatFromInt(ctx.spell.rank -| 1);
            d.f[6] = (300.0 + 175.0 * r_f + bonusAd(h, ctx.stats)) * (1.0 + ctx.stats.crit * (0.30 + 0.30 * ctx.stats.crit_dmg));
            const had_fx = d.u[4] == 1;
            d.u[4] = 0;
            d.u[6] = 1;
            d.ent[0] = target;
            h.cast_lock = @max(h.cast_lock, 1.0);
            u.reveal = @max(u.reveal, 1.25);
            if (c.unit(g, target)) |tu| tu.reveal = @max(tu.reveal, 1.25);
            markBuff(g, e, target, r_lock_mark_val, 1.1);
            if (!had_fx) g.fx(c.posOf(g, target), .{ .kind = .telegraph_ring, .dur = 1.0, .radius = 115, .team = u.team, .color = a.color });
            c.startChannel(h, 3, 1.0, ctx.cursor, target, false);
        },
        else => {},
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, 1150, 0.25),
        1 => c.aiLead(ctx, 750, 0.3),
        2 => c.aiTarget(ctx, 450),
        3 => if (canCast(ctx.g, ctx.e, ctx.h, 3, ctx.tp) and ctx.dist > ctx.st.range + 150 and ctx.dist <= r_range and ctx.ehp.hp < ctx.ehp.max * 0.55) ctx.cast(ctx.tp) else false,
        else => false,
    };
}

test "caitlyn kit" {
    var r = try c.Rig.init(.caitlyn);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.meAt(6700, 6700);
    r.foeAt(7100, 7100);
    const ch = c.hero(r.g, r.me).?;
    r.cast(1, r.foePos());
    r.tick();
    try expect(r.hasFx(.telegraph_ring) and for (r.g.fields.list) |fld| {
        if (fld.kind == .trap and fld.owner.eql(r.me) and fld.slot == 1) break true;
    } else false);
    r.run(1.15);
    try expect(r.hasBuff(r.foe, .root) and hasMarkBuff(r.g, r.me, r.foe, trap_mark_val) and extraRange(ch) >= 650.0);
    r.meAt(6350, 6350);
    const hp_hs = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.9);
    try expect(r.foeHp(r.foe) < hp_hs and !hasMarkBuff(r.g, r.me, r.foe, trap_mark_val));
    r.meAt(6750, 6750);
    const x_e = r.myPos().x;
    r.cast(2, r.foePos());
    r.run(0.08);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.65);
    try expect(r.myPos().x < x_e - 100.0 and r.hasBuff(r.foe, .slow) and hasMarkBuff(r.g, r.me, r.foe, net_mark_val));
    const hp_q = r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.run(0.25);
    try expect(blk: {
        var fq = r.g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == 60) break :blk true;
        break :blk false;
    });
    r.run(1.0);
    try expect(r.foeHp(r.foe) < hp_q);
    r.foeAt(8900, 8900);
    const hp_r = r.foeHp(r.foe);
    r.cast(3, r.foePos());
    r.run(0.20);
    try expect(ch.kit.dyn.ent[0].eql(r.foe) and hasMarkBuff(r.g, r.me, r.foe, r_lock_mark_val));
    r.run(0.50);
    try expect(ch.kit.dyn.channel.active and ch.kit.dyn.ent[0].eql(r.foe));
    r.run(1.8);
    try expect(r.foeHp(r.foe) < hp_r and ch.kit.dyn.ent[0].isNone() and !hasMarkBuff(r.g, r.me, r.foe, r_lock_mark_val));
}

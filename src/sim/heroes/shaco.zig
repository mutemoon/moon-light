const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 400.0), .w_r = @as(f32, 500.0), .w_trap_r = @as(f32, 260.0), .w_arm = @as(f32, 2.0), .w_trap_dur = @as(f32, 40.0), .w_turret_dur = @as(f32, 5.0), .w_turret_r = @as(f32, 350.0), .e_r = @as(f32, 625.0), .e_spd = @as(f32, 1600.0), .r_clone_dur = @as(f32, 18.0), .r_untarg = @as(f32, 0.5), .r_exp_r = @as(f32, 250.0) };
const T = .{ .w_trap = @as(u8, 77), .w_turret = @as(u8, 78), .r_trap = @as(u8, 79), .r_clone = @as(u8, 80), .r_turret = @as(u8, 81), .r_tether = @as(u8, 82) };
const e_hit_abilities = blk: {
    var out: [5]c.data.Ability = undefined;
    for ([5]f32{ 0.20, 0.225, 0.25, 0.275, 0.30 }, 0..) |s, i| out[i] = .{ .name = "双毒匕首", .desc = "造成魔法伤害与减速。", .kind = .special, .style = .bolt_magic, .cd = 0, .mana = 0, .dtype = .magic, .cc = .slow, .cc_amt = s, .cc_dur = 3.0 };
    break :blk out;
};

pub const def: c.data.HeroDef = .{
    .name = "萨科",
    .title = "恶魔小丑",
    .role = "刺客",
    .lore = "一个淘气的暗影小丑，擅长用陷阱、分身和毒刃从背后给予致命一击。",
    .passive = .{ "背刺", "普攻和双毒匕首在从背后攻击敌人时会造成额外伤害。" },
    .base = .{ .hp = 630, .mp = 297, .hp_regen = 8.5, .mp_regen = 7.15, .ad = 63, .armor = 30, .mr = 32, .attack_speed = 0.694, .ms = 345, .range = 125 },
    .per = .{ .hp = 99, .mp = 40, .hp_regen = 0.55, .mp_regen = 0.45, .ad = 3, .armor = 4, .mr = 2.05, .as_pct = 0.03 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .bastionbreaker, .infinity_edge, .deaths_dance },
    .abilities = .{
        .{ .name = "欺诈魔术", .desc = "闪烁至目标地点并进入隐形状态，确保下次普攻必定暴击。", .kind = .special, .style = .buff_haste, .cd = 13.0, .cd_per = 0.5, .mana = 40, .range = K.q_r, .windup = 0, .recover = 0.05 },
        .{ .name = "惊魂魔盒", .desc = "放置一个隐形魔盒，激活后恐惧附近敌人并快速射出魔法飞弹。", .kind = .special, .style = .summon_cast, .cd = 15.0, .mana = 70, .dmg = 10, .dmg_per = 5, .ap = 0.12, .dtype = .magic, .range = K.w_r, .radius = K.w_trap_r, .windup = 0.25, .recover = 0.1 },
        .{ .name = "双毒匕首", .desc = "技能未冷却时普攻附带减速。主动投掷追踪匕首，造成魔法斩杀伤害。", .kind = .special, .style = .bolt_magic, .cd = 8.0, .mana = 75, .dmg = 70, .dmg_per = 25, .ad = 0.80, .ap = 0.60, .dtype = .magic, .range = K.e_r, .windup = 0.25, .recover = 0.1 },
        .{ .name = "幻像", .desc = "短暂消失并召唤一个分身，死亡时会引爆并分裂出三个微型恐惧魔盒。", .kind = .special, .style = .summon_cast, .cd = 100.0, .cd_per = 10.0, .mana = 100, .dmg = 150, .dmg_per = 75, .ap = 0.70, .dtype = .magic, .range = 250, .radius = K.r_exp_r, .windup = 0, .recover = 0.05 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (63.0 + 3.0 * @as(f32, @floatFromInt(h.level -| 1))));
}
fn isBehind(g: *const c.Game, attacker: c.Entity, target: c.Entity) bool {
    const ap = c.pos(g, attacker) orelse return false;
    const tp = c.pos(g, target) orelse return false;
    const d = ap.p.sub(tp.p);
    return d.len() >= 1.0 and d.norm().dot(c.Vec2.fromAngle(tp.face)) < 0.0;
}
fn findETarget(g: *c.Game, src: c.Entity, cursor: ?c.Vec2, range: f32) c.Entity {
    const pos = c.posOf(g, src);
    const u = c.unit(g, src).?;
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) > range + u.radius + tu.radius) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn countFields(g: *const c.Game, kind: c.field.Kind, tag: u8, owner: ?c.Entity, near: ?c.Vec2) usize {
    var n: usize = 0;
    for (g.fields.list) |f| n += @intFromBool(f.kind == kind and f.left > 0 and f.tag == tag and (owner == null or f.owner.eql(owner.?)) and (near == null or f.p.dist(near.?) < 20.0));
    return n;
}
fn spawnBoxTurret(g: *c.Game, owner: c.Entity, team: u8, p: c.Vec2, hp: f32, dmg: f32, tag: u8) void {
    _ = c.summon.spawn(g, .{ .owner = owner, .team = team, .kind = .turret, .p = p, .hp = hp, .ad = dmg, .armor = 20, .mr = 20, .ms = 0, .range = 0, .attack_speed = 2.0, .radius = 30, .ttl = K.w_turret_dur, .leash = 0.01, .tag = tag });
}
fn boxBoltDmg(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return 10.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(@max(1, h.rank[1]), 5))) + 0.12 * st.ap;
}
fn rTriPt(g: *c.Game, center: c.Vec2, ti: usize) c.Vec2 {
    return g.nav.snap(center.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(ti)) * (2.0 * c.std.math.pi / 3.0)).mul(175.0)));
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const st = c.st(g, e).?.*;
    const hd = c.data.hero(h.kind);
    if (d.u[0] == 1) {
        if (c.tickWindow(&d.f[0])) {
            d.u[0] = 0;
            u.stealth = .none;
        } else {
            u.stealth = .invisible;
            u.reveal = 0;
        }
    }
    if (d.u[2] == 1 and c.tickWindow(&d.f[1])) d.u[2] = 0;
    if (c.tickWindow(&d.f[2]) and d.u[6] == 1) {
        d.u[6] = 0;
        const pos = c.pos(g, e).?;
        const blink_p, const clone_p = .{ c.Vec2.init(d.f[3], d.f[4]), c.Vec2.init(d.f[5], d.f[6]) };
        pos.p, pos.prev = .{ blink_p, blink_p };
        d.u[7], d.f[8] = .{ 0, 0 };
        g.fields.clearSlot(g, e, 3);
        c.summon.killOldest(g, e, T.r_clone, 0);
        d.ent[0] = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .clone, .p = clone_p, .hp = c.hp(g, e).?.max, .ad = st.ad * 0.60, .armor = st.armor, .mr = st.mr, .ms = st.ms, .range = st.range, .attack_speed = st.attack_speed * (1.0 + st.as_pct), .radius = u.radius, .ttl = K.r_clone_dur, .leash = 1500.0, .explode_dmg = d.f[7], .explode_radius = K.r_exp_r, .explode_dtype = .magic, .tag = T.r_clone });
        d.pt[3] = clone_p;
        g.emit(.{ .area = .{ .p = blink_p, .dir = pos.face, .radius = 120, .a = &hd.abilities[3], .src = e, .variant = 2 } });
        g.emit(.{ .area = .{ .p = clone_p, .dir = pos.face, .radius = 120, .a = &hd.abilities[3], .src = e, .variant = 2 } });
    }
    for (0..3) |i| {
        const bit: u8 = @as(u8, 1) << @intCast(i);
        if ((d.u[3] & bit) == 0 or countFields(g, .trap, T.w_trap, e, d.pt[i]) > 0) continue;
        d.u[3] &= ~bit;
        if (!c.nearestEnemy(g, e, d.pt[i], K.w_trap_r + 40.0).isNone()) {
            g.emit(.{ .area = .{ .p = d.pt[i], .dir = 0, .radius = K.w_trap_r, .a = &hd.abilities[1], .src = e, .variant = 2 } });
            spawnBoxTurret(g, e, u.team, d.pt[i], 150.0 + 30.0 * @as(f32, @floatFromInt(h.level)), boxBoltDmg(h, st), T.w_turret);
        }
    }
    if (d.u[7] > 0) c.tickDown(&d.f[8], c.dt);
    if (d.u[7] == 1 and countFields(g, .trap, T.r_trap, e, null) < 3) {
        const bolt_dmg, const box_hp = .{ boxBoltDmg(h, st), 120.0 + 25.0 * @as(f32, @floatFromInt(h.level)) };
        for (&g.fields.list) |*f| {
            if (f.owner.eql(e) and f.kind == .trap and f.tag == T.r_trap) f.* = .{} else if (f.owner.eql(e) and f.kind == .tether and f.tag == T.r_tether) f.left = K.w_turret_dur;
        }
        g.emit(.{ .area = .{ .p = d.pt[3], .dir = 0, .radius = 200.0, .a = &hd.abilities[1], .src = e, .variant = 2 } });
        for (0..3) |ti| spawnBoxTurret(g, e, u.team, rTriPt(g, d.pt[3], ti), box_hp, bolt_dmg, T.r_turret);
        d.u[7], d.f[8] = .{ 2, K.w_turret_dur };
    } else if (d.u[7] > 0 and d.f[8] <= 0) {
        g.fields.clearSlot(g, e, 3);
        d.u[7], d.f[8] = .{ 0, 0 };
    }
    var shots: [8]struct { p: c.Vec2, tgt: c.Entity, dmg: f32 } = undefined;
    var n_shots: usize = 0;
    var tq = g.w.query(&.{ .summon, .unit, .pos, .stats });
    while (tq.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or s.kind != .turret or !s.owner.eql(e) or (s.tag != T.w_turret and s.tag != T.r_turret)) continue;
        if (c.atk(g, r.e)) |at| at.cd = 999.0;
        s.leash -= c.dt;
        if (s.leash <= 0) {
            const spos = r.get(.pos);
            const tgt = c.nearestEnemy(g, e, spos.p, K.w_turret_r);
            if (!tgt.isNone()) {
                s.leash = 0.5;
                spos.face = c.dirTo(spos.p, c.posOf(g, tgt)).angle();
                if (n_shots < shots.len) {
                    shots[n_shots] = .{ .p = spos.p, .tgt = tgt, .dmg = r.get(.stats).ad };
                    n_shots += 1;
                }
            }
        }
    }
    for (shots[0..n_shots]) |sh| _ = c.spawnHoming(g, e, sh.tgt, &hd.abilities[1], sh.dmg, .{ .start = sh.p, .speed = 1200.0, .dtype = .magic, .flags = .{ .ability = true }, .vfx_slot = 1, .color = hd.color, .size = 18 });
    if (!d.ent[0].isNone()) {
        if (g.aliveUnit(d.ent[0]) != null) d.pt[3] = c.posOf(g, d.ent[0]) else {
            g.emit(.{ .area = .{ .p = d.pt[3], .dir = 0, .radius = K.r_exp_r, .a = &hd.abilities[3], .src = e, .variant = 3 } });
            g.fields.clearSlot(g, e, 3);
            const trap_dmg = boxBoltDmg(h, st);
            var tps: [3]c.Vec2 = undefined;
            for (0..3) |ti| {
                tps[ti] = rTriPt(g, d.pt[3], ti);
                _ = c.spawnTrap(g, e, tps[ti], 200.0, .{ .arm_t = 0.25, .dur = 5.0, .dmg = trap_dmg, .cc = .fear, .cc_dur = 1.0, .tag = T.r_trap, .slot = 3 });
            }
            for (0..3) |ti| if (g.fields.spawnTether(e, .none, u.team, tps[ti], 0, 5.0, 0, .magic)) |t_idx| {
                const f = &g.fields.list[t_idx];
                f.p2, f.slot, f.static_target, f.resolve_pull, f.tag = .{ tps[(ti + 1) % 3], 3, true, false, T.r_tether };
            };
            d.u[7], d.f[8], d.ent[0] = .{ 1, 5.0, .none };
        }
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 1) 70.0 - 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))) else c.data.hero(h.kind).abilities[slot].mana;
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return c.unit(g, e).?.alive and c.dynConst(h).f[2] > 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot != 2 or !findETarget(g, e, cursor, K.e_r).isNone();
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    if (slot == 0) u.reveal = 0 else if (d.u[0] == 1) {
        d.u[0], d.f[0], u.stealth = .{ 0, 0, .none };
    }
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[2] == 1;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const bad = bonusAd(h, st);
    const behind = isBehind(g, e, target);
    const bs_dmg = 20.0 + 0.65 * @as(f32, @floatFromInt(h.level -| 1)) + 0.25 * bad;
    var mod: c.kit_api.BasicAttackMod = .{};
    if (d.u[2] == 1 and d.f[1] > 0) {
        const q_idx = c.rankIdx(d.u[1], 5);
        mod.bonus += 25.0 + 10.0 * @as(f32, @floatFromInt(q_idx)) + 0.60 * bad;
        mod.force_crit = true;
        mod.hit_style = .buff_haste;
        if (behind) {
            mod.bonus += bs_dmg;
            mod.crit_mult = 1.60 + 0.10 * @as(f32, @floatFromInt(q_idx)) + st.crit_dmg;
        } else mod.crit_mult = 1.60 + st.crit_dmg;
        d.u[2], d.f[1], d.u[0], d.f[0] = .{ 0, 0, 0, 0 };
    } else if (behind) mod.bonus += bs_dmg;
    return mod;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    d.u[0], d.f[0], d.u[2], d.f[1] = .{ 0, 0, 0, 0 };
    if (c.unit(g, e)) |u| u.stealth = .none;
    if (h.rank[2] > 0 and h.cd[2] <= 0) _ = c.applyCc(g, e, target, .slow, 2.0, 0.20 + 0.025 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5))));
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.pos(ctx.g, ctx.e).?;
    const u = c.unit(ctx.g, ctx.e).?;
    const hd = c.data.hero(ctx.h.kind);
    switch (ctx.slot) {
        0 => {
            const origin_p, const origin_face = .{ pos.p, pos.face };
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = K.q_r, .speed = 24000.0, .wall_mode = .free });
            ctx.g.emit(.{ .area = .{ .p = origin_p, .dir = origin_face, .radius = 120.0, .a = ctx.spell.def, .src = ctx.e } });
            const dur = 2.5 + 0.25 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)));
            u.reveal, u.stealth = .{ 0, .invisible };
            d.u[0..3].* = .{ 1, ctx.spell.rank, 1 };
            d.f[0..2].* = .{ dur, dur + 0.5 };
        },
        1 => {
            const place_p = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(pos.p.add(c.dirTo(pos.p, ctx.cursor).mul(@min(K.w_r, ctx.cursor.sub(pos.p).len())))));
            if (c.spawnTrap(ctx.g, ctx.e, place_p, K.w_trap_r, .{ .arm_t = K.w_arm, .dur = K.w_trap_dur, .cc = .fear, .cc_dur = 0.50 + 0.25 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))), .tag = T.w_trap, .slot = 1 }) != null) {
                ctx.g.fx(place_p, .{ .kind = .telegraph_ring, .dur = K.w_arm, .radius = K.w_trap_r, .team = u.team, .color = hd.color });
                ctx.g.emit(.{ .area = .{ .p = place_p, .dir = pos.face, .radius = 80.0, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
                const slot_i = d.u[5] % 3;
                d.u[5] = (slot_i + 1) % 3;
                d.pt[slot_i] = place_p;
                d.u[3] |= @as(u8, 1) << @intCast(slot_i);
            }
        },
        2 => {
            const tgt = findETarget(ctx.g, ctx.e, ctx.cursor, K.e_r);
            if (tgt.isNone()) return;
            const e_idx = c.rankIdx(ctx.spell.rank, 5);
            var dmg = 70.0 + 25.0 * @as(f32, @floatFromInt(e_idx)) + 0.80 * bonusAd(ctx.h, ctx.stats) + 0.60 * ctx.stats.ap;
            if (isBehind(ctx.g, ctx.e, tgt)) dmg += 15.0 + @as(f32, @floatFromInt(ctx.h.level)) + 0.10 * ctx.stats.ap;
            if (if (c.hp(ctx.g, tgt)) |thp| thp.hp < thp.max * 0.30 else false) dmg *= 1.50;
            _ = c.spawnHoming(ctx.g, ctx.e, tgt, &e_hit_abilities[e_idx], dmg, .{ .speed = K.e_spd, .dtype = .magic, .flags = .{ .ability = true }, .vfx_slot = 2, .hit_style = .bolt_magic, .color = hd.color, .size = 24 });
        },
        3 => {
            d.f[2] = K.r_untarg;
            const origin_p, const dir = .{ pos.p, c.dirTo(pos.p, ctx.cursor) };
            const blink_p = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(pos.p.add(dir.mul(150.0))));
            const clone_p = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(pos.p.sub(dir.mul(150.0))));
            d.f[3..8].* = .{ blink_p.x, blink_p.y, clone_p.x, clone_p.y, 150.0 + 75.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 3))) + 0.70 * ctx.stats.ap };
            d.u[6], d.u[4] = .{ 1, ctx.spell.rank };
            ctx.g.emit(.{ .area = .{ .p = origin_p, .dir = pos.face, .radius = 140.0, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (ctx.dist <= 650.0 and ctx.dist > 160.0) ctx.cast(ctx.tp.add(ctx.tp.sub(ctx.p).norm().mul(80.0))) else false,
        1 => c.aiTarget(ctx, K.w_r * 0.9),
        2 => c.aiTarget(ctx, K.e_r * 0.92),
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85) c.aiTarget(ctx, 450.0) else false,
        else => false,
    };
}
test "shaco kit" {
    var r = try c.Rig.init(.shaco);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.foeAt(6560, 7000);
    const hp0 = r.foeHp(r.foe);
    r.cast(0, .{ .x = 6700, .y = 7000 });
    r.run(0.2);
    try expect(c.unit(r.g, r.me).?.stealth == .invisible and r.myPos().x > r.foePos().x);
    r.attack(r.foe);
    r.run(0.8);
    try expect(r.foeHp(r.foe) < hp0 and c.unit(r.g, r.me).?.stealth == .none and r.hasBuff(r.foe, .slow));
    const hp_before_e = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.8);
    try expect(r.foeHp(r.foe) < hp_before_e);
    const hp_before_w = r.foeHp(r.foe);
    r.cast(1, r.foePos());
    r.run(0.35);
    var saw_w_ring = false;
    var wfq = r.g.w.query(&.{.fx});
    while (wfq.next()) |fr| saw_w_ring = saw_w_ring or (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.w_trap_r);
    try expect(saw_w_ring);
    r.run(3.0);
    try expect(r.foeHp(r.foe) < hp_before_w);
    r.cast(3, r.foePos());
    r.tick();
    try expect(c.kits.untargetable(r.g, r.me));
    r.run(K.r_untarg + 0.05);
    try expect(!c.kits.untargetable(r.g, r.me));
    const clone = c.hero(r.g, r.me).?.kit.dyn.ent[0];
    try expect(r.g.aliveUnit(clone) != null);
    r.g.teleport(r.foe, r.g.nav.snap(c.posOf(r.g, clone).add(.{ .x = 40, .y = 0 })));
    const hp_before_r = r.foeHp(r.foe);
    r.g.hit(.{ .src = r.foe, .dst = clone, .amount = 99999, .dtype = .true_damage });
    r.run(0.1);
    try c.std.testing.expectEqual(@as(usize, 3), countFields(r.g, .tether, T.r_tether, null, null));
    r.run(0.6);
    try expect(r.g.aliveUnit(clone) == null and c.summon.countOwned(r.g, r.me, T.r_turret) == 3 and countFields(r.g, .tether, T.r_tether, null, null) == 3 and r.foeHp(r.foe) < hp_before_r);
}

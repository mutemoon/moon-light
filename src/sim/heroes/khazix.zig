const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 325), .w_r = @as(f32, 1000), .w_exp = @as(f32, 275), .e_r = @as(f32, 700) };

pub const def: c.data.HeroDef = .{
    .name = "卡兹克",
    .title = "虚空掠夺者",
    .role = "刺客",
    .lore = "不断进化的虚空掠食者，在阴影中狩猎孤立无援的猎物。",
    .passive = .{ "无形威胁", "当未被敌方英雄看见或进入虚空来袭的潜行状态时，卡兹克对敌方英雄的下一次基础攻击会造成额外魔法伤害并在2秒内减速25%。" },
    .base = .{ .hp = 643, .mp = 330, .hp_regen = 7.5, .mp_regen = 7.5, .ad = 63, .armor = 36, .mr = 32, .attack_speed = 0.668, .ms = 350, .range = 125 },
    .per = .{ .hp = 99, .mp = 40, .hp_regen = 0.75, .mp_regen = 0.5, .ad = 3.1, .armor = 4.2, .mr = 2.05, .as_pct = 0.027 },
    .projectile_speed = 0,
    .visual_base = .riven,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .deaths_dance },
    .abilities = .{
        .{ .name = "品尝恐惧", .desc = "对目标敌人挥砍造成物理伤害，对孤立无援的目标造成110%额外伤害。进化：增加50攻击与Q射程，对孤立目标返还45%冷却。", .kind = .special, .style = .arc_slash, .cd = 4.0, .mana = 20, .dmg = 70, .dmg_per = 20, .ad = 1.0, .dtype = .physical, .range = K.q_r, .radius = 120, .windup = 0.25, .recover = 0.05 },
        .{ .name = "虚空刺突", .desc = "发射一枚爆炸刺体，对敌人造成伤害与减速，若在爆炸范围内则治疗卡兹克。进化：呈锥形发射3枚刺体并附带强力减速。", .kind = .special, .style = .bolt_phys, .cd = 8.0, .cd_per = 1.0, .mana = 55, .dmg = 80, .dmg_per = 30, .ad = 0.75, .dtype = .physical, .range = K.w_r, .radius = 70, .speed = 1700, .explode = K.w_exp, .cc = .slow, .cc_amt = 0.25, .cc_dur = 2.0, .windup = 0.25, .recover = 0.10 },
        .{ .name = "跃击", .desc = "跃向目标位置，落地时造成物理伤害。进化：增加200射程并在参与英雄击杀时重置冷却。", .kind = .special, .style = .dash_strike, .cd = 12.0, .cd_per = 2.0, .mana = 50, .dmg = 65, .dmg_per = 25, .ad = 0.4, .dtype = .physical, .range = K.e_r, .radius = 225, .speed = 1200, .windup = 0.05, .recover = 0.05 },
        .{ .name = "虚空来袭", .desc = "进入隐形状态并获得40%移速持续1.25秒，10秒内可施放1次，触发无形威胁。随等级自动进化Q、W、E、R。", .kind = .special, .style = .buff_haste, .cd = 80.0, .cd_per = 10.0, .mana = 80, .range = 400, .ms_pct = 0.40, .buff_dur = 1.25, .windup = 0, .recover = 0 },
    },
};

fn evolved(h: *const c.comp.Hero, lvl: u8) bool {
    return h.rank[3] >= lvl;
}
fn qRange(h: *const c.comp.Hero) f32 {
    return K.q_r + (if (evolved(h, 1)) @as(f32, 50) else 0);
}
fn eRange(h: *const c.comp.Hero) f32 {
    return K.e_r + (if (evolved(h, 2)) @as(f32, 200) else 0);
}
pub fn isIsolated(g: *c.Game, target: c.Entity) bool {
    const tu = c.unit(g, target) orelse return false;
    if (!tu.alive) return false;
    const tp = c.posOf(g, target);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(target)) continue;
        const u = r.get(.unit);
        if (!u.alive or u.team != tu.team or u.kind.structure()) continue;
        if (r.get(.pos).p.dist(tp) <= 425) return false;
    }
    return true;
}
fn findQTarget(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, cursor: ?c.Vec2) c.Entity {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const max_r = qRange(h);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        const d_self = tp.dist(pos) - u.radius;
        if (d_self > max_r) continue;
        const score = if (cursor) |cur| tp.dist(cur) else d_self;
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn emitStealthVfx(g: *c.Game, e: c.Entity, variant: u8) void {
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 110, .a = &def.abilities[3], .src = e, .variant = variant } });
}
fn activateVoidAssault(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = c.unit(g, e) orelse return;
    u.reveal = 0;
    u.stealth = .invisible;
    h.kit.dyn.f[0] = 1.25;
    h.kit.dyn.u[0] = 1;
    h.kit.dyn.u[3] = @intFromBool(evolved(h, 3));
    c.addBuff(g, e, .{ .kind = .ms, .value = 0.40, .time = 1.25 });
    emitStealthVfx(g, e, @intFromBool(evolved(h, 3)));
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (evolved(h, 1)) 50 else 0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[0] != 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[0] == 0 or (c.unit(g, target) orelse return .{}).kind != .hero) return .{};
    const st = c.st(g, e).?.*;
    const bonus_ad = @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
    const evolve_mult: f32 = if (evolved(h, 3)) 1.25 else 1.0;
    return .{ .magic_bonus = (c.effect.levelLerp(h.level, 14.0, 150.0) + bonus_ad * 0.40) * evolve_mult, .hit_style = .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.kit.dyn.u[0] == 0 or (c.unit(g, target) orelse return).kind != .hero) return;
    h.kit.dyn.u[0] = 0;
    _ = c.applyCc(g, e, target, .slow, 2.0, 0.25);
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 3 and h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] = 0;
        if (c.unit(g, e)) |u| u.stealth = .none;
        emitStealthVfx(g, e, 2);
    }
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot != 0 or !findQTarget(g, e, h, cursor).isNone();
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 3 or !h.kit.dyn.recast.active()) return false;
    if (c.effect.blocksCast(c.buf(g, e) orelse return false)) return false;
    const full_cd = h.kit.dyn.recast.full_cd;
    h.kit.dyn.recast.reset();
    h.cd[3] = full_cd;
    h.cd_max[3] = full_cd;
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = c.posOf(g, e), .dir = c.pos(g, e).?.face, .a = &c.data.hero(h.kind).abilities[3] } });
    activateVoidAssault(g, e, h);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const target = findQTarget(ctx.g, ctx.e, ctx.h, ctx.cursor);
            if (target.isNone()) return;
            const isolated = isIsolated(ctx.g, target);
            const final_dmg = ctx.dmg * (if (isolated) @as(f32, 2.10) else 1.0);
            d.ent[3] = target;
            d.f[3] = ctx.g.time;
            const tp = c.posOf(ctx.g, target);
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = ctx.spell.def.radius, .a = ctx.spell.def, .src = ctx.e, .variant = @intFromBool(isolated) } });
            ctx.g.hit(.{ .src = ctx.e, .dst = target, .amount = final_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            if (isolated and evolved(ctx.h, 1)) ctx.h.cd[0] *= 0.55;
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = @min(at.cd, 0.1);
        },
        1 => {
            d.f[1] = ([5]f32{ 40, 50, 60, 70, 80 })[c.rankIdx(ctx.spell.rank, 5)] + 0.35 * ctx.stats.ad;
            d.u[1] = 1;
            d.f[2] = 0.85;
            const base_dir = c.dirTo(pos, ctx.cursor);
            const base_ang = base_dir.angle();
            _ = c.fireBolt(ctx.g, ctx.e, pos.add(base_dir.mul(K.w_r)), ctx.spell.def, ctx.dmg, 1700, K.w_r, 70, false);
            if (evolved(ctx.h, 2)) for ([_]f32{ -0.26, 0.26 }) |off| {
                _ = c.fireBolt(ctx.g, ctx.e, pos.add(c.Vec2.fromAngle(base_ang + off).mul(K.w_r)), ctx.spell.def, ctx.dmg, 1700, K.w_r, 70, false);
            };
        },
        2 => if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = eRange(ctx.h), .speed = 1200, .slot = 2, .wall_mode = .cross_if_landable, .arc_h = 2.4 })) {
            d.u[2] = 1;
        },
        3 => {
            d.recast.arm(ctx.h.cd[3], 10.0, 2);
            ctx.h.cd[3] = 0;
            activateVoidAssault(ctx.g, ctx.e, ctx.h);
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (!flags.ability or flags.proc or d.f[2] <= 0) return;
    if (g.time == d.f[3] and dst.eql(d.ent[3])) return;
    if (d.u[2] != 0) if (c.mov(g, src)) |m| if (m.dash_t <= 0) return;
    if (evolved(h, 2)) _ = c.applyCc(g, src, dst, .slow, 2.0, 0.60);
    if (d.u[1] != 0 and c.posOf(g, src).dist(c.posOf(g, dst)) <= K.w_exp + tu.radius + 40.0) {
        d.u[1] = 0;
        _ = c.healUnit(g, src, src, d.f[1]);
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    if (evolved(h, 2)) h.cd[2] = 0;
}
fn updateIsolationMarks(g: *c.Game, e: c.Entity, team: u8, pos: c.Vec2) void {
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind != .hero or tu.team == team) continue;
        const bf = r.get(.buffs);
        const want = tu.alive and r.get(.pos).p.dist(pos) <= 1200 and (!g.fog or g.seen(r.e, team)) and isIsolated(g, r.e);
        for (&bf.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(e) and @abs(bx.value - 3.0) < 0.02) {
                if (want) bx.time = 0.12 else {
                    bx.* = .{};
                    bf.settle();
                }
                break;
            }
        } else if (want) bf.add(.{ .kind = .stats, .value = 3.0, .time = 0.12, .src = e });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = c.unit(g, e) orelse return;
    if (!u.alive) return;
    const d = c.dyn(h);
    d.u[3] = @intFromBool(evolved(h, 3));
    if (d.u[2] != 0) if (c.mov(g, e)) |m| if (m.dash_t <= 0) {
        d.u[2] = 0;
    };
    if (d.f[0] > 0) {
        if (u.stealth != .invisible) {
            d.f[0] = 0;
            emitStealthVfx(g, e, 2);
        } else {
            u.reveal = 0;
            if (c.tickWindow(&d.f[0])) {
                u.stealth = .none;
                emitStealthVfx(g, e, 2);
            }
        }
    }
    if (!g.seen(e, 1 - u.team)) d.u[0] = 1;
    if (c.tickWindow(&d.f[2])) d.u[1] = 0;
    _ = c.recastStep(h, 3);
    updateIsolationMarks(g, e, u.team, c.posOf(g, e));
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiTarget(ctx, qRange(ctx.h) + 20),
        1 => c.aiLead(ctx, K.w_r * 0.9, 0.2),
        2 => c.aiBand(ctx, ctx.st.range + 60, eRange(ctx.h), ctx.tp),
        3 => if (ctx.dist <= 450 and (ctx.ehp.hp < ctx.ehp.max * 0.8 or my_hp.hp < my_hp.max * 0.7)) ctx.cast(ctx.p) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
fn khaRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.khazix);
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}

test "khazix isolated Q deals +110% bonus and refunds 45% CD when evolved" {
    var r = try khaRig(6650);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    try expect(extraRange(h) == 50 and isIsolated(r.g, r.foe));
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 0.5);
    const dmg_iso = hp0 - r.foeHp(r.foe);
    try expect(dmg_iso > 0 and h.cd[0] < 2.2);
    r.run(3.0);
    _ = r.g.spawnMinion(.melee, 1, 1, .{ .x = 6800, .y = 7000 }, false);
    r.tick();
    try expect(!isIsolated(r.g, r.foe));
    const hp1 = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 0.5);
    try expect(dmg_iso > (hp1 - r.foeHp(r.foe)) * 1.9);
}
test "khazix R grants stealth, unseen threat empowered attack, and 1 recast" {
    var r = try khaRig(6520);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    r.cast(3, r.myPos());
    r.tick();
    try expect(c.unit(r.g, r.me).?.stealth == .invisible and c.kits.empoweredAttack(r.g, r.me) and h.kit.dyn.recast.active());
    r.attack(r.foe);
    r.run(0.6);
    try expect(!c.kits.empoweredAttack(r.g, r.me) and r.hasBuff(r.foe, .slow));
    r.cast(3, r.myPos());
    r.tick();
    try expect(c.unit(r.g, r.me).?.stealth == .invisible and !h.kit.dyn.recast.active() and h.cd[3] > 20.0);
}
test "khazix W heals when close and evolved E resets on takedown" {
    var r = try khaRig(6550);
    defer r.deinit();
    const php = c.hp(r.g, r.me).?;
    const hp0 = php.max * 0.5;
    php.hp = hp0;
    go(&r, 1, r.foePos(), 0.5);
    try expect(php.hp > hp0 and r.hasBuff(r.foe, .slow));
    go(&r, 2, r.foePos(), 0.3);
    try expect(c.hero(r.g, r.me).?.cd[2] > 0);
    onHeroTakedown(r.g, r.me, r.foe);
    try expect(c.hero(r.g, r.me).?.cd[2] == 0);
}
test "khazix E leaps in arc and deals damage on landing" {
    var r = try khaRig(6850);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    go(&r, 2, r.foePos(), 0.15);
    try expect(c.mov(r.g, r.me).?.dash_t > 0 and c.mov(r.g, r.me).?.dash_arc_h > 0 and r.foeHp(r.foe) == hp0);
    r.run(0.45);
    try expect(c.mov(r.g, r.me).?.dash_t <= 0 and r.foeHp(r.foe) < hp0);
}

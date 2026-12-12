const c = @import("common.zig");

const K = .{ .q_rng = @as(f32, 300), .w_dur = @as(f32, 3.5), .e_rng = @as(f32, 550), .e_kb = @as(f32, 475) };

pub const def: c.data.HeroDef = .{
    .name = "薇恩",
    .title = "暗夜猎手",
    .role = "射手 / 刺客",
    .lore = "猎魔孤影，翻滚穿行于月夜，银弩破甲，恶魔审判将猎物钉死在石壁之上。",
    .passive = .{ "暗夜猎手", "朝附近可见敌方英雄移动时获得30/45移速；终极时刻期间变为三倍。" },
    .base = .{ .hp = 550, .mp = 232, .hp_regen = 3.5, .mp_regen = 7.0, .ad = 60, .armor = 23, .mr = 30, .attack_speed = 0.658, .ms = 330, .range = 550 },
    .per = .{ .hp = 103, .mp = 35, .hp_regen = 0.55, .mp_regen = 0.4, .ad = 3.2, .armor = 4.2, .mr = 1.3, .as_pct = 0.035 },
    .projectile_speed = 2000,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .trinity_force, .infinity_edge, .bloodthirster },
    .abilities = .{
        .{ .name = "翻滚", .desc = "向目标方向翻滚300码并重置普攻，强化下次普攻造成75/85/95/105/115%攻击力物理伤害。终极时刻期间额外获得1秒隐身并缩短冷却。", .kind = .special, .style = .dash_strike, .cd = 6, .cd_per = 1, .mana = 30, .range = K.q_rng, .speed = 1100 },
        .{ .name = "银弹", .desc = "被动：连续3次普攻或恶魔审判命中同一目标时，造成目标最大生命值6/7/8/9/10%真实伤害（最低50/65/80/95/110）。", .kind = .self_buff, .style = .buff_haste, .cd = 0, .mana = 0, .dtype = .true_damage },
        .{ .name = "恶魔审判", .desc = "发射巨箭击退目标475码并造成50/85/120/155/190(+50%额外AD)物理伤害；撞击地形额外造成75/127.5/180/232.5/285(+75%额外AD)物理伤害并眩晕1.5秒。", .kind = .special, .style = .bolt_phys, .cd = 20, .cd_per = 2, .mana = 90, .dmg = 50, .dmg_per = 35, .range = K.e_rng, .radius = 50, .speed = 2200, .windup = 0.25, .recover = 0.05 },
        .{ .name = "终极时刻", .desc = "持续8/10/12秒获得35/50/65攻击力，暗夜猎手移速三倍，翻滚冷却缩短30/40/50%并附带1秒隐身；参与击杀延长4秒。", .kind = .special, .style = .ult_burst, .cd = 100, .cd_per = 15, .mana = 80, .buff_dur = 8 },
    },
};

fn bonusAd(st: c.data.Stats, level: u8) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(level -| 1))));
}
fn facingVisibleEnemyHero(g: *c.Game, e: c.Entity, pos: c.Vec2, dir: c.Vec2) bool {
    const u = c.unit(g, e) orelse return false;
    if (!u.alive or u.team >= 2) return false;
    for (g.heroes[1 - u.team]) |fe| {
        if (g.aliveUnit(fe) == null or !g.seen(fe, u.team) or c.kits.realmIsolated(g, e, fe)) continue;
        const delta = c.posOf(g, fe).sub(pos);
        const dist = delta.len();
        if (dist > 1.0 and dist <= 2000 and dir.dot(delta.mul(1.0 / dist)) >= 0.5) return true;
    }
    return false;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const pos = c.pos(g, e).?;
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[1], c.dt);
    if (c.tickWindow(&d.f[3])) {
        setSilverBoltsBuff(g, e, d.ent[0], 0);
        d.u[1] = 0;
        d.ent[0] = .none;
    }
    if (d.f[2] > 0) {
        if (u.stealth == .invisible and c.tickWindow(&d.f[2])) u.stealth = .none;
        if (u.stealth != .invisible) {
            d.f[2] = 0;
            if (c.buf(g, e)) |b| b.remove(.stealth);
        }
    }
    d.u[0] = @intFromBool(facingVisibleEnemyHero(g, e, pos.p, c.Vec2.fromAngle(pos.face)));
    d.u[5] = @intFromBool(d.f[0] > 0 and d.f[2] <= 0);
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    if (c.hero(g, e)) |h| {
        const pos = c.posOf(g, e);
        c.dyn(h).u[0] = @intFromBool(facingVisibleEnemyHero(g, e, pos, c.dirTo(pos, p)));
    }
    return false;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[0] > 0) s.ad += 35.0 + 15.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[2]) -| 1));
    if (d.u[0] != 0) {
        const base_ms: f32 = if (h.level >= 11) 45.0 else 30.0;
        s.ms += if (d.f[0] > 0) base_ms * 3.0 else base_ms;
    }
}
pub fn canCast(_: *c.Game, _: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 1;
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return @intFromBool(slot == 0 and c.dynConst(h).f[0] > 0);
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (slot == 0 and d.f[0] > 0) {
        h.cd[0] *= (1.0 - (0.20 + 0.10 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[2])))));
        h.cd_max[0] = h.cd[0];
    }
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[1] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.f[1] <= 0) return .{ .vfx_slot = 1, .vfx_variant = 0 };
    const ad_ratio: f32 = 0.75 + 0.10 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[3]) -| 1));
    const st = c.st(g, e).?.*;
    const r_active = d.f[0] > 0;
    d.f[1] = 0;
    return .{ .bonus = ad_ratio * st.ad + 0.50 * st.ap, .hit_style = .dash_strike, .vfx_slot = 0, .vfx_variant = @intFromBool(r_active) };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e).?;
    const pos = c.pos(ctx.g, ctx.e).?;
    switch (ctx.slot) {
        0 => {
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = K.q_rng, .speed = 1100, .wall_mode = .stop_at_wall });
            if (c.atk(ctx.g, ctx.e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
            d.f[1] = 7.0;
            d.u[3] = ctx.spell.rank;
            if (d.f[0] > 0) {
                u.stealth = .invisible;
                u.reveal = 0;
                d.f[2] = 1.0;
                d.u[5] = 0;
                c.addBuff(ctx.g, ctx.e, .{ .kind = .stealth, .time = 1.0 });
            }
        },
        2 => {
            d.pt[0] = pos.p;
            d.u[4] = ctx.spell.rank;
            const dmg = ctx.dmg + 0.50 * bonusAd(ctx.stats, ctx.h.level);
            const near = c.effect.nearestTarget(ctx.g, ctx.e, u.team, ctx.cursor, 150.0, .{});
            const tgt = if (!near.isNone() and c.posOf(ctx.g, near).dist(pos.p) <= K.e_rng + u.radius + c.unit(ctx.g, near).?.radius) near else c.Entity.none;
            const dir = c.dirTo(pos.p, if (tgt.isNone()) ctx.cursor else c.posOf(ctx.g, tgt));
            const start = pos.p.add(dir.mul(u.radius));
            if (!tgt.isNone()) {
                _ = c.spawnHoming(ctx.g, ctx.e, tgt, ctx.spell.def, dmg, .{ .start = start, .speed = 2200, .dtype = .physical, .flags = .{ .ability = true }, .size = 32, .vfx_slot = 2, .hit_style = .bolt_phys });
            } else _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, dmg, .{ .start = start, .dir = dir, .speed = 2200, .range = K.e_rng + 80.0, .width = 50.0, .dtype = .physical, .size = 40, .vfx_slot = 2, .hit_style = .bolt_phys });
        },
        3 => {
            const r_rank: u8 = @max(@as(u8, 1), ctx.spell.rank);
            d.u[2] = r_rank;
            d.f[0] = 8.0 + 2.0 * @as(f32, @floatFromInt(r_rank -| 1));
            d.u[5] = 1;
        },
        else => {},
    }
}
fn setSilverBoltsBuff(g: *c.Game, src: c.Entity, dst: c.Entity, stacks: u8) void {
    if (dst.isNone()) return;
    const b = c.buf(g, dst) orelse return;
    var removed = false;
    for (&b.list) |*bx| if (bx.kind == .stats and bx.src.eql(src)) {
        if (stacks == 0) {
            bx.* = .{};
            removed = true;
        } else {
            bx.value = @floatFromInt(@min(stacks, 2));
            bx.time = K.w_dur;
            bx.dur = K.w_dur;
            return;
        }
    };
    if (stacks == 0) {
        if (removed) b.settle();
    } else b.add(.{ .kind = .stats, .value = @floatFromInt(@min(stacks, 2)), .time = K.w_dur, .dur = K.w_dur, .src = src });
}
fn applySilverBolts(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit) void {
    if (h.rank[1] == 0 or tu.kind.structure()) return;
    const d = c.dyn(h);
    if (!d.ent[0].eql(dst)) {
        setSilverBoltsBuff(g, src, d.ent[0], 0);
        d.ent[0] = dst;
        d.u[1] = 0;
    }
    d.u[1] += 1;
    d.f[3] = K.w_dur;
    if (d.u[1] < 3) return setSilverBoltsBuff(g, src, dst, d.u[1]);
    setSilverBoltsBuff(g, src, dst, 0);
    d.u[1] = 0;
    d.f[3] = 0;
    d.ent[0] = .none;
    const dst_hp = c.hp(g, dst) orelse return;
    const idx = c.rankIdx(h.rank[1], 5);
    const dmg = @max(([5]f32{ 50, 65, 80, 95, 110 })[idx], dst_hp.max * ([5]f32{ 0.06, 0.07, 0.08, 0.09, 0.10 })[idx]);
    g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .buff_haste });
    const tp = c.posOf(g, dst);
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, src), tp).angle(), .radius = 120, .a = &def.abilities[1], .src = src } });
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc) return;
    if (flags.ability) {
        const d = c.dyn(h);
        const origin = if (d.pt[0].len() > 1.0) d.pt[0] else c.posOf(g, src);
        const tp = c.posOf(g, dst);
        const dir = c.dirTo(origin, tp);
        var dist: f32 = 25.0;
        const wall_dist: ?f32 = while (dist <= K.e_kb) : (dist += 25.0) {
            if (!g.nav.walkable(tp.add(dir.mul(dist)))) break dist;
        } else null;
        if (c.hp(g, dst).?.hp > 0) {
            const push_dist: f32 = if (wall_dist) |wd| @max(35.0, wd - 25.0) else K.e_kb;
            c.displaceUnit(g, dst, origin, push_dist);
            if (wall_dist != null) {
                const extra = 75.0 + 52.5 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[4]) -| 1)) + 0.75 * bonusAd(c.st(g, src).?.*, h.level);
                g.hit(.{ .src = src, .dst = dst, .amount = extra, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = .bolt_phys });
                _ = c.applyCc(g, src, dst, .stun, 1.5, 0);
                g.emit(.{ .area = .{ .p = tp.add(dir.mul(push_dist)), .dir = dir.angle(), .radius = 120, .a = &def.abilities[2], .src = src } });
            }
        }
        applySilverBolts(g, src, dst, h, tu);
    } else if (flags.basic) applySilverBolts(g, src, dst, h, tu);
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    const d = c.dyn(h);
    if (d.f[0] > 0) d.f[0] = @min(8.0 + 2.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[2]) -| 1)), d.f[0] + 4.0);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => ctx.dist <= ctx.st.range + 220.0 and ctx.cast(if (ctx.dist < 260.0) ctx.p.add(c.dirTo(ctx.tp, ctx.p).mul(K.q_rng)) else ctx.tp),
        2 => ctx.dist <= K.e_rng and ((for (1..10) |i| {
            if (!ctx.g.nav.walkable(ctx.tp.add(c.dirTo(ctx.p, ctx.tp).mul(@as(f32, @floatFromInt(i)) * 50.0)))) break true;
        } else false) or ctx.dist < 240.0 or ctx.ehp.hp < ctx.ehp.max * 0.25) and ctx.cast(ctx.tp),
        3 => c.dynConst(ctx.h).f[0] <= 0 and ctx.dist <= ctx.st.range + 200.0 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85) and ctx.cast(ctx.p),
        else => false,
    };
}

const t = c.std.testing;
fn rigVayne(fx: f32) !c.Rig {
    var r = try c.Rig.init(.vayne);
    r.maxFoe();
    r.g.teleport(r.me, .{ .x = 6400, .y = 7000 });
    r.foeAt(fx, 7000);
    return r;
}
fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
fn silverVal(r: *const c.Rig) ?f32 {
    for (c.buf(r.g, r.foe).?.list) |bx| if (bx.kind == .stats and bx.src.eql(r.me)) return bx.value;
    return null;
}
test "vayne passive night hunter grants ms toward enemy hero and triples in R" {
    var r = try rigVayne(7000);
    defer r.deinit();
    r.g.command(r.me, .{ .move = .{ .x = 5800, .y = 7000 } });
    r.run(0.2);
    const ms_away = c.st(r.g, r.me).?.ms;
    r.g.command(r.me, .{ .move = .{ .x = 7000, .y = 7000 } });
    r.run(0.2);
    const ms_toward = c.st(r.g, r.me).?.ms;
    try t.expect(ms_toward > ms_away + 35.0);
    go(&r, 3, 7000, 0.15);
    try t.expect(c.st(r.g, r.me).?.ms > ms_toward + 70.0);
}
test "vayne Q tumbles, empowers attack, and grants stealth during R" {
    var r = try rigVayne(7100);
    defer r.deinit();
    const p0 = r.myPos();
    go(&r, 0, 6800, 0.35);
    try t.expect(r.myPos().dist(p0) > 250.0 and c.kits.empoweredAttack(r.g, r.me));
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.6);
    try t.expect(r.foeHp(r.foe) < hp0 and !c.kits.empoweredAttack(r.g, r.me));
    r.stop();
    go(&r, 3, r.myPos().x, 1.2);
    go(&r, 0, 6400, 0.15);
    try t.expectEqual(c.comp.Stealth.invisible, c.unit(r.g, r.me).?.stealth);
}
test "vayne W silver bolts triggers true damage on 3rd hit" {
    var r = try rigVayne(6800);
    defer r.deinit();
    c.addBuff(r.g, r.foe, .{ .kind = .stats, .stats = .{ .armor = 500 }, .time = 10.0 });
    r.attack(r.foe);
    r.run(3.6);
    const foe_hp = c.hp(r.g, r.foe).?;
    try t.expect(foe_hp.hp < foe_hp.max * 0.90);
}
test "vayne E condemns target back and stuns on terrain collision" {
    var r = try rigVayne(6700);
    defer r.deinit();
    const foe_start = r.foePos();
    go(&r, 2, foe_start.x, 0.9);
    try t.expect(r.foePos().dist(foe_start) > 350.0);
    const h = c.hero(r.g, r.me).?;
    h.cd[2] = 0;
    h.mp = 500;
    r.g.teleport(r.me, .{ .x = 6400, .y = 7000 });
    r.g.teleport(r.foe, .{ .x = 6700, .y = 7000 });
    _ = r.g.fields.spawnTerrainWall(r.g, r.me, 0, .{ .x = 6900, .y = 7000 }, 80, 10.0);
    const hp0 = r.foeHp(r.foe);
    go(&r, 2, 6700, 0.5);
    try t.expect(r.hasBuff(r.foe, .stun) and r.foeHp(r.foe) < hp0 - 200.0);
}
test "vayne R extends duration on champion takedown" {
    var r = try rigVayne(6700);
    defer r.deinit();
    go(&r, 3, r.myPos().x, 3.0);
    const rem0 = c.dynConst(c.hero(r.g, r.me).?).f[0];
    c.hp(r.g, r.foe).?.hp = 5;
    r.attack(r.foe);
    r.run(0.6);
    try t.expect(c.dynConst(c.hero(r.g, r.me).?).f[0] > rem0 + 2.0);
}
test "vayne VFX state syncs W silver bolts mark buff and Q/R attack variants" {
    var r = try rigVayne(7000);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const tu = c.unit(r.g, r.foe).?;
    try t.expect(castVariant(h, 0) == 0 and modifyBasicAttack(r.g, r.me, h, r.foe).vfx_slot == 1);
    for ([3]?f32{ 1.0, 2.0, null }) |exp| {
        applySilverBolts(r.g, r.me, r.foe, h, tu);
        try t.expect(if (exp) |ev| @abs((silverVal(&r) orelse 0) - ev) < 0.01 else silverVal(&r) == null);
    }
    go(&r, 3, r.myPos().x, 0.1);
    try t.expect(c.dynConst(h).u[5] == 1 and castVariant(h, 0) == 1);
    go(&r, 0, 6700, 0.1);
    const mod_rq = modifyBasicAttack(r.g, r.me, h, r.foe);
    try t.expect(c.dynConst(h).u[5] == 0 and mod_rq.vfx_slot == 0 and mod_rq.vfx_variant == 1);
}

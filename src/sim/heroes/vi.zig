const c = @import("common.zig");

const K = .{ .q_max = @as(f32, 675.0), .q_w = @as(f32, 110.0), .q_spd = @as(f32, 1600.0), .w_dur = @as(f32, 3.0), .r_rng = @as(f32, 600.0), .r_spd = @as(f32, 1350.0) };
const w_shred = [5]f32{ 0.20, 0.25, 0.30, 0.35, 0.40 };
const w_pct = [5]f32{ 0.04, 0.055, 0.07, 0.085, 0.10 };
const w_as = [5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 };
const e_ad = [5]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 };

pub const def: c.data.HeroDef = .{
    .name = "蔚",
    .title = "皮城执法官",
    .role = "近战 · 战士/刺客",
    .lore = "双拳撼碎铁壁的皮城执法官，越战越勇，一往无前。",
    .passive = .{ "能量壁垒", "每隔 18/12/6 秒获得最大生命 15% 的护盾（受英雄或野怪伤害或施放技能触发）" },
    .base = .{ .hp = 655, .mp = 0, .hp_regen = 1.8, .mp_regen = 0, .ad = 65, .armor = 34, .mr = 32, .attack_speed = 0.68, .ms = 340, .range = 150 },
    .per = .{ .hp = 105, .mp = 0, .hp_regen = 0.16, .mp_regen = 0, .ad = 4.0, .armor = 4.4, .mr = 2.05, .as_pct = 0.03 },
    .projectile_speed = 0,
    .abilities = .{
        .{ .style = .dash_strike, .windup = 0, .recover = 0.15, .name = "爆裂护拳", .desc = "蓄力 0–1.3 秒后向前冲刺 100–675 码并穿越地形，击飞沿途敌人并叠加一层爆裂重拳", .kind = .special, .cd = 12, .cd_per = 2, .mana = 0, .dmg = 55, .dmg_per = 25, .ad = 0.75, .dtype = .physical, .range = K.q_max, .radius = K.q_w, .speed = K.q_spd, .cc = .knockup, .cc_amt = 1, .cc_dur = 0.35 },
        .{ .style = .buff_haste, .windup = 0, .recover = 0, .name = "爆裂重拳", .desc = "被动：每第 3 次攻击或技能命中削减目标 20–40% 护甲 3 秒，造成目标当前生命 4–10% 额外物伤并获 30–50% 攻速", .kind = .self_buff, .cd = 0, .mana = 0 },
        .{ .style = .arc_slash, .windup = 0, .recover = 0, .name = "动次打次", .desc = "重置普攻并强化下次攻击：造成额外穿透物伤并波及目标身后 300 码扇形，均可触发爆裂重拳", .kind = .special, .cd = 12, .cd_per = 2, .mana = 0, .dmg = 10, .dmg_per = 20, .ad = 0.35, .ap = 0.40, .dtype = .physical, .range = 300.0, .radius = 0.60 },
        .{ .style = .ult_control, .windup = 0.10, .recover = 0.15, .name = "锁敌先机", .desc = "不可阻挡且无敌地冲向 600 码内敌方目标，击飞沿途敌人；抵达后击飞目标 0.75–1.75 秒并重砸造成高额物伤", .kind = .special, .cd = 120, .cd_per = 20, .mana = 0, .dmg = 200, .dmg_per = 125, .ad = 1.40, .dtype = .physical, .range = K.r_rng, .radius = 180, .speed = K.r_spd, .cc = .knockup, .cc_amt = 1, .cc_dur = 0.75 },
    },
    .visual_base = .sett,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .sundered_sky, .steraks_gage, .deaths_dance, .black_cleaver },
};

pub fn passiveCd(level: u8) f32 {
    return if (level >= 13) 6.0 else if (level >= 7) 12.0 else 18.0;
}
fn triggerPassiveShield(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) return;
    const st = c.st(g, e) orelse return;
    d.f[0] = passiveCd(h.level);
    c.shieldUnit(g, e, st.hp * 0.15, 3.0);
}
fn isWMark(b: c.comp.Buff, src: c.Entity) bool {
    return b.kind == .stats and b.src.eql(src) and b.stats.armor == 0 and b.value >= 0.5 and b.value <= 2.5;
}
fn wMarkBuff(g: *c.Game, src: c.Entity, dst: c.Entity, stacks: ?u8) void {
    const bs = c.buf(g, dst) orelse return;
    var removed = false;
    for (&bs.list) |*b| if (isWMark(b.*, src)) {
        if (stacks) |s| {
            b.* = .{ .kind = .stats, .value = @floatFromInt(s), .time = 4.0, .dur = 4.0, .src = src };
            return;
        }
        b.* = .{};
        removed = true;
    };
    if (stacks) |s| bs.add(.{ .kind = .stats, .value = @floatFromInt(s), .time = 4.0, .dur = 4.0, .src = src }) else if (removed) bs.settle();
}
fn applyWShredBuff(g: *c.Game, src: c.Entity, dst: c.Entity, shred_pct: f32) void {
    const bs = c.buf(g, dst) orelse return;
    const st = c.st(g, dst) orelse return;
    var existing: ?*c.comp.Buff = null;
    for (&bs.list) |*b| if (b.kind == .stats and b.src.eql(src) and b.stats.armor < 0) {
        existing = b;
        break;
    };
    const nb: c.comp.Buff = .{ .kind = .stats, .value = 5.0, .stats = .{ .armor = -@max(0.0, st.armor + if (existing) |ex| -ex.stats.armor else 0) * shred_pct }, .time = K.w_dur, .dur = K.w_dur, .src = src };
    if (existing) |ex| ex.* = nb else bs.add(nb);
}
fn applyWStack(g: *c.Game, src: c.Entity, h: *c.comp.Hero, dst: c.Entity) void {
    if (h.rank[1] == 0 or (g.aliveUnit(dst) orelse return).kind.structure()) return;
    const d = c.dyn(h);
    var idx: usize = 0;
    var found = false;
    var empty: ?usize = null;
    for (0..3) |i| {
        if (d.u[1 + i] > 0 and d.ent[i].eql(dst)) {
            idx = i;
            found = true;
            break;
        }
        if (empty == null and (d.u[1 + i] == 0 or d.ent[i].isNone())) empty = i;
        if (d.f[3 + i] < d.f[3 + idx]) idx = i;
    }
    if (!found) idx = empty orelse idx;
    d.ent[idx] = dst;
    d.u[1 + idx] +|= 1;
    d.f[3 + idx] = 4.0;
    if (d.u[1 + idx] < 3) return wMarkBuff(g, src, dst, d.u[1 + idx]);
    d.u[1 + idx] = 0;
    d.f[3 + idx] = 0;
    d.ent[idx] = .none;
    wMarkBuff(g, src, dst, null);
    const r_idx = c.rankIdx(h.rank[1], 5);
    if (c.hp(g, dst)) |thp| if (thp.hp * w_pct[r_idx] > 0) g.hit(.{ .src = src, .dst = dst, .amount = thp.hp * w_pct[r_idx], .dtype = .physical, .flags = .{ .proc = true }, .style = .buff_haste });
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = c.dirTo(c.posOf(g, src), c.posOf(g, dst)).angle(), .radius = 120.0, .a = &def.abilities[1], .src = src } });
    applyWShredBuff(g, src, dst, w_shred[r_idx]);
    d.f[6] = K.w_dur;
    d.u[4] = h.rank[1];
    d.f[0] = @max(0.0, d.f[0] - 3.0);
}
fn resetQCharge(d: *c.kits.DynState, h: *c.comp.Hero, cd: f32) void {
    d.u[0] = 0;
    d.f[1..3].* = .{ 0, 0 };
    h.cd[0] = cd;
    h.cd_max[0] = cd;
}
fn releaseQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) return;
    const elapsed = d.f[1];
    const cursor = d.pt[0];
    resetQCharge(d, h, d.f[2]);
    const dash_range = 100.0 + (K.q_max - 100.0) * c.std.math.clamp(elapsed / 1.3, 0.0, 1.0);
    const start = c.posOf(g, e);
    if (!c.dashUnit(g, e, .{ .cursor = cursor, .range = dash_range, .min_dist = dash_range, .speed = K.q_spd, .slot = 0, .wall_mode = .cross_if_landable })) return;
    const m = c.mov(g, e) orelse return;
    const a = &def.abilities[0];
    d.u[7] = 1;
    d.pt[1..3].* = .{ start, start };
    d.f[10] = a.damage(@max(1, h.rank[0]), c.st(g, e).?.*);
    g.emit(.{ .area = .{ .p = start, .dir = start.add(m.dash_vel.mul(m.dash_t)).sub(start).angle(), .radius = K.q_w, .a = a, .src = e } });
}
fn findRTarget(g: *c.Game, e: c.Entity, pos: c.Vec2, cursor: c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    var best_hero: c.Entity = .none;
    var best_cd: f32 = c.std.math.floatMax(f32);
    var fallback: c.Entity = .none;
    var fallback_d: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        const fu = g.aliveUnit(fe) orelse continue;
        const fp = c.posOf(g, fe);
        const edge = fp.dist(pos) - fu.radius;
        if (!g.targetable(fe, team) or c.kits.realmIsolated(g, e, fe) or edge > K.r_rng) continue;
        const cd = fp.dist(cursor);
        if (cd <= 280.0 and cd < best_cd) {
            best_cd = cd;
            best_hero = fe;
        }
        if (edge < fallback_d) {
            fallback_d = edge;
            fallback = fe;
        }
    }
    return if (!best_hero.isNone()) best_hero else if (!fallback.isNone()) fallback else c.nearestEnemy(g, e, pos, K.r_rng);
}
fn eBonusDamage(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const r_idx = c.rankIdx(h.rank[2], 5);
    return (10.0 + 20.0 * @as(f32, @floatFromInt(r_idx))) + e_ad[r_idx] * st.ad + 0.40 * st.ap;
}
fn clearRTether(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    g.fields.clearSlot(g, e, 3);
    d.u[6] = 0;
    d.f[8] = 0;
    d.ent[3] = .none;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.f[0], c.dt);
    if (c.tickWindow(&d.f[6])) d.u[4] = 0;
    if (c.tickWindow(&d.f[7])) d.u[5] = 0;
    for (0..3) |i| if (c.tickWindow(&d.f[3 + i])) {
        if (!d.ent[i].isNone()) wMarkBuff(g, e, d.ent[i], null);
        d.u[1 + i] = 0;
        d.ent[i] = .none;
    };
    if (d.u[0] == 1) {
        if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return resetQCharge(d, h, d.f[2] * 0.5);
        d.f[1] += c.dt;
        if (d.f[1] >= 1.3) releaseQ(g, e, h);
    }
    if (d.u[7] == 1) {
        if (c.pos(g, e)) |p_now| {
            const seg = p_now.p.sub(d.pt[1]);
            if (seg.len() >= 1.0) {
                for (c.effect.queryRect(g, e, c.teamOf(g, e), d.pt[1], seg.angle(), seg.len(), K.q_w, .{}).slice()) |dst| {
                    if (c.kits.realmIsolated(g, e, dst)) continue;
                    if (c.buf(g, dst)) |ob| if (ob.has(.knockup)) continue;
                    triggerPassiveShield(g, e, h);
                    g.hit(.{ .src = e, .dst = dst, .amount = d.f[10], .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
                    _ = c.applyCc(g, e, dst, .knockup, 0.35, 1.0);
                    c.displaceUnit(g, dst, d.pt[2], 85.0);
                    applyWStack(g, e, h, dst);
                }
                d.pt[1] = p_now.p;
            }
        }
        if (if (c.mov(g, e)) |m| m.dash_t <= 0 or m.dash_slot != 0 else true) {
            d.u[7] = 0;
            d.f[10] = 0;
        }
    }
    if (d.u[6] > 0) {
        const tgt = d.ent[3];
        if (g.aliveUnit(tgt) == null) return clearRTether(g, e, d);
        const pos = c.pos(g, e) orelse return;
        const tpos = c.posOf(g, tgt);
        const delta = tpos.sub(pos.p);
        const step = K.r_spd * c.dt;
        pos.face = delta.angle();
        pos.p = c.kits.clampPos(g, e, if (delta.len() > step) pos.p.add(delta.norm().mul(step)) else tpos);
        for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos.p, 120.0, .{ .exclude = tgt }).slice()) |other| if (c.buf(g, other)) |ob| if (!ob.has(.knockup)) {
            _ = c.applyCc(g, e, other, .knockup, 0.50, 1.0);
            c.displaceUnit(g, other, pos.p, 110.0);
            g.fx(c.posOf(g, other), .{ .kind = .burst, .dur = 0.22, .radius = 110.0, .color = def.abilities[3].color });
            triggerPassiveShield(g, e, h);
        };
        d.f[8] -= c.dt;
        if (pos.p.dist(tpos) <= 95.0 or d.f[8] <= 0) {
            const rank = d.u[6];
            clearRTether(g, e, d);
            pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
            g.emit(.{ .area = .{ .p = tpos, .dir = pos.face, .radius = 180.0, .a = &def.abilities[3], .src = e } });
            g.hit(.{ .src = e, .dst = tgt, .amount = d.f[9], .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_control });
            d.f[9] = 0;
            _ = c.applyCc(g, e, tgt, .knockup, ([3]f32{ 0.75, 1.25, 1.75 })[c.rankIdx(rank, 3)], 1.0);
            triggerPassiveShield(g, e, h);
            if (c.atk(g, e)) |at| at.cd = 0;
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[0] == 1) s.ms *= 0.85;
    if (d.f[6] > 0 and d.u[4] > 0) s.as_pct += w_as[c.rankIdx(d.u[4], 5)];
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (empoweredAttack(h)) 50.0 else 0;
}
pub fn untargetable(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[6] > 0;
}
pub fn onIncomingCc(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, _: c.data.Cc) bool {
    return c.dynConst(h).u[6] > 0;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    const hp = c.hp(g, e) orelse return;
    if (hp.last_src.isNone()) return;
    const su = c.unit(g, hp.last_src) orelse return;
    if (su.kind == .hero or su.kind.wild()) triggerPassiveShield(g, e, h);
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, _: *c.comp.Hero, _: u8) void {}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[5] == 1 and c.dynConst(h).f[7] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (!empoweredAttack(h)) return .{};
    return .{ .bonus = eBonusDamage(h, (c.st(g, e) orelse return .{}).*), .hit_style = .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const st = (c.st(g, e) orelse return).*;
    applyWStack(g, e, h, target);
    const d = c.dyn(h);
    if (d.u[5] == 1 and d.f[7] > 0) {
        d.u[5] = 0;
        d.f[7] = 0;
        const tpos = c.posOf(g, target);
        const angle = c.dirTo(c.posOf(g, e), tpos).angle();
        g.emit(.{ .area = .{ .p = tpos, .dir = angle, .radius = 300.0, .a = &def.abilities[2], .src = e } });
        triggerPassiveShield(g, e, h);
        for (c.effect.queryCone(g, e, c.teamOf(g, e), tpos, angle, 300.0, 0.60, .{ .exclude = target }).slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = st.ad + eBonusDamage(h, st), .dtype = .physical, .flags = .{ .ability = true }, .style = .arc_slash });
            applyWStack(g, e, h, dst);
        }
    }
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot != 1 and (slot != 3 or !findRTarget(g, e, c.posOf(g, e), cursor orelse c.posOf(g, e)).isNone());
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 0 or d.u[0] != 1) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
    d.pt[0] = cursor;
    releaseQ(g, e, h);
    return true;
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const h = c.hero(g, e) orelse return;
    if (c.dyn(h).u[0] == 1) c.dyn(h).pt[0] = p;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            d.u[0] = 1;
            d.f[1..3].* = .{ 0, ctx.h.cd[0] };
            d.pt[0] = ctx.cursor;
            ctx.h.cd[0] = 0;
        },
        2 => {
            d.u[5] = 1;
            d.f[7] = 6.0;
            if (c.atk(ctx.g, ctx.e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        3 => {
            const pos = c.posOf(ctx.g, ctx.e);
            const tgt = findRTarget(ctx.g, ctx.e, pos, ctx.cursor);
            if (tgt.isNone()) {
                ctx.h.cd[3] = 0;
                return;
            }
            const tpos = c.posOf(ctx.g, tgt);
            d.u[6] = @max(1, ctx.spell.rank);
            d.ent[3] = tgt;
            d.f[8..10].* = .{ @max(0.20, pos.dist(tpos) / K.r_spd + 0.10), ctx.dmg };
            c.addBuff(ctx.g, ctx.e, .{ .kind = .unstoppable, .value = 1, .time = d.f[8] + 0.15 });
            if (ctx.g.fields.spawnTether(ctx.e, tgt, c.teamOf(ctx.g, ctx.e), pos, 0, d.f[8] + 0.25, 0, .physical)) |ti| {
                const fl = &ctx.g.fields.list[ti];
                fl.slot = 3;
                fl.resolve_pull = false;
                fl.follow_owner = true;
            }
            ctx.g.fx(tpos, .{ .kind = .telegraph_ring, .dur = d.f[8], .radius = 180.0, .team = c.teamOf(ctx.g, ctx.e), .color = ctx.spell.def.color });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        0 => if (d.u[0] == 1) (if (d.f[1] >= 0.55 or ctx.dist <= 220.0) c.aiLead(ctx, 1e9, 0.15) else false) else c.aiLead(ctx, K.q_max, 0.15),
        2 => c.aiTarget(ctx, ctx.st.range + 110.0),
        3 => if (ctx.dist <= K.r_rng and (ctx.ehp.hp < ctx.ehp.max * 0.80 or ctx.dist > ctx.st.range + 150.0) and ctx.p.dist(ctx.tp) <= K.r_rng + 65.0) ctx.cast(ctx.tp) else false,
        else => false,
    };
}

const exp = c.std.testing.expect;
const eq = c.std.testing.expectApproxEqAbs;
fn hasRTether(r: *const c.Rig) bool {
    for (r.g.fields.list) |fld| if (fld.kind == .tether and fld.owner.eql(r.me) and fld.slot == 3) return true;
    return false;
}

test "vi kit" {
    try exp(passiveCd(1) == 18.0 and passiveCd(7) == 12.0 and passiveCd(13) == 6.0);
    var r = try c.Rig.init(.vi);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6550, 7000);
    r.run(0.05);
    const h = c.hero(r.g, r.me).?;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 50, .dtype = .physical, .flags = .{ .basic = true } });
    r.run(0.05);
    try eq(c.st(r.g, r.me).?.hp * 0.15, c.hp(r.g, r.me).?.shield, 1.0);
    try exp(c.dynConst(h).f[0] > 5.0 and c.dynConst(h).f[0] <= 6.0);
    r.run(6.1);
    try exp(c.dynConst(h).f[0] == 0.0);
    try exp(aiCombo(.{ .g = r.g, .e = r.me, .h = h, .st = c.st(r.g, r.me).?, .p = r.myPos(), .slot = 2, .a = &def.abilities[2], .tp = r.foePos(), .vel = .{}, .dist = 150.0, .ehp = c.hp(r.g, r.foe).? }));
    r.run(0.10);
    try exp(h.cd[2] > 0);
    const behind = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6720, .y = 7000 }, .prev = .{ .x = 6720, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 1000, .max = 1000 }, .stats = c.data.Stats{ .hp = 1000 }, .buffs = c.comp.Buffs{} });
    r.foeAt(6520, 7000);
    h.cd[2] = 0;
    c.atk(r.g, r.me).?.cd = 0.8;
    r.cast(2, r.foePos());
    r.tick();
    try exp(c.atk(r.g, r.me).?.cd <= 0 and extraRange(h) == 50.0);
    const bhp0 = r.foeHp(behind);
    const fhp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.35);
    r.stop();
    try exp(r.foeHp(r.foe) < fhp0 and r.foeHp(behind) < bhp0 and c.dynConst(h).u[1] == 1);
    r.g.w.kill(behind);
    r.run(4.1);
    r.foeAt(6510, 7000);
    const armor0 = c.st(r.g, r.foe).?.armor;
    const as0 = c.st(r.g, r.me).?.as_pct;
    r.attack(r.foe);
    r.run(0.5);
    try exp(for (c.buf(r.g, r.foe).?.list) |bx| {
        if (isWMark(bx, r.me) and @abs(bx.value - 1.0) < 0.02) break true;
    } else false);
    r.run(2.5);
    r.stop();
    try eq(armor0 * 0.60, c.st(r.g, r.foe).?.armor, 2.0);
    try eq(as0 + 0.50, c.st(r.g, r.me).?.as_pct, 0.02);
    r.run(3.2);
    try eq(armor0, c.st(r.g, r.foe).?.armor, 1.5);
    try eq(as0, c.st(r.g, r.me).?.as_pct, 0.02);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    h.cd = @splat(0);
    r.meAt(6400, 7000);
    r.foeAt(6520, 7000);
    r.run(0.05);
    const s0 = r.myPos();
    const hp0 = r.foeHp(r.foe);
    r.cast(0, s0.add(.{ .x = 800, .y = 0 }));
    r.tick();
    r.cast(0, s0.add(.{ .x = 800, .y = 0 }));
    r.run(0.20);
    const d_tap = r.myPos().dist(s0);
    try exp(d_tap >= 75.0 and d_tap <= 200.0 and r.foeHp(r.foe) < hp0 and c.dynConst(h).u[1] == 1 and c.hp(r.g, r.me).?.shield > 0);
    r.run(4.2);
    const flank = r.myPos().add(.{ .x = 120, .y = 120 });
    r.foeAt(flank.x + 450, flank.y);
    const hp1 = r.foeHp(r.foe);
    r.cast(0, r.myPos().add(.{ .x = 600, .y = 0 }));
    r.run(0.20);
    r.g.command(r.me, .{ .blink = flank });
    r.g.command(r.me, .{ .aim = flank.add(.{ .x = 700, .y = 0 }) });
    r.run(1.60);
    try exp(r.myPos().x > flank.x + 350.0 and r.foeHp(r.foe) < hp1);
    const mid_minion = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = flank.x + 750, .y = flank.y }, .prev = .{ .x = flank.x + 750, .y = flank.y } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 1000, .max = 1000 }, .stats = c.data.Stats{ .hp = 1000 }, .buffs = c.comp.Buffs{} });
    r.foeAt(flank.x + 950, flank.y);
    r.run(0.05);
    const foe_hp0 = r.foeHp(r.foe);
    const expected_dmg = c.combat.mitigate(450.0 + 1.40 * c.st(r.g, r.me).?.ad, .physical, c.st(r.g, r.me).?.*, c.st(r.g, r.foe).?.*);
    r.cast(3, r.foePos());
    r.run(0.15);
    try exp(c.kits.untargetable(r.g, r.me) and r.hasFx(.telegraph_ring) and hasRTether(&r));
    r.run(0.25);
    try exp(r.hasBuff(mid_minion, .knockup));
    r.run(0.30);
    try exp(!c.kits.untargetable(r.g, r.me) and r.hasBuff(r.foe, .knockup) and !hasRTether(&r));
    try eq(expected_dmg, foe_hp0 - r.foeHp(r.foe), 15.0);
}

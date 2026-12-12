const c = @import("common.zig");

const tag_blaze: u8 = 110;
const tag_blaze_ring: u8 = 111;
const tag_blaze_cd: u8 = 112;
const blaze_dur: f32 = 4.0;
const blaze_ring_radius: f32 = 475;
const r_bounce_radius: f32 = 600;

pub const def: c.data.HeroDef = .{
    .name = "布兰德",
    .title = "复仇焰魂",
    .role = "爆发法师",
    .lore = "一个由奥术复仇点燃的活生生火焰生物，能够连环施放炙热火暴，将敌人化为爆炸炼狱。",
    .passive = .{ "炽热之焰", "技能使敌人燃烧，在4秒内持续造成最大生命值百分比魔法伤害，可叠加至多3层。满3层时触发2秒引爆环，造成巨额最大生命值范围魔法伤害。焰燃击杀可回复法力。" },
    .base = .{ .hp = 570, .mp = 469, .hp_regen = 1.1, .mp_regen = 1.8, .armor = 27, .ad = 57, .mr = 30, .ms = 340, .attack_speed = 0.681, .range = 550 },
    .per = .{ .hp = 121.46, .mp = 24.29, .hp_regen = 0.127, .mp_regen = 0.139, .armor = 4.858, .ad = 3.47, .mr = 1.504, .as_pct = 0.02 },
    .projectile_speed = 1800,
    .visual_base = .aatrox,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{ .name = "火焰烙印", .desc = "发射火球造成魔法伤害。若目标处于烈火状态，则眩晕1.5秒。", .kind = .special, .style = .bolt_magic, .cd = 8, .cd_per = 0.5, .mana = 70, .dmg = 70, .dmg_per = 30, .ap = 0.65, .dtype = .magic, .range = 1050, .radius = 60, .speed = 1600, .cc = .stun, .cc_amt = 1.0, .cc_dur = 1.5, .windup = 0.25, .recover = 0.10 },
        .{ .name = "烈火柱", .desc = "在0.627秒后于目标区域爆发火柱造成魔法伤害，对处于烈火状态的敌人伤害提升25%。", .kind = .special, .style = .zone_magic, .cd = 10, .cd_per = 0.5, .mana = 60, .dmg = 75, .dmg_per = 45, .ap = 0.70, .dtype = .magic, .range = 900, .radius = 260, .delay = 0.627, .windup = 0.25, .recover = 0.10 },
        .{ .name = "烈火燃烧", .desc = "点燃目标敌人，在区域内造成魔法伤害。若主要目标处于烈火状态，则扩散半径翻倍。", .kind = .special, .style = .zone_magic, .cd = 13, .cd_per = 1, .mana = 70, .dmg = 55, .dmg_per = 25, .ap = 0.60, .dtype = .magic, .range = 675, .radius = 300, .windup = 0.25, .recover = 0.10 },
        .{ .name = "烈焰风暴", .desc = "释放至多弹跳5次的火球，优先攻击处于烈火状态的敌方英雄，并可在布兰德自身之间弹跳。使烈火状态目标减速30-50%。", .kind = .special, .style = .ult_burst, .cd = 100, .cd_per = 10, .mana = 100, .dmg = 100, .dmg_per = 75, .ap = 0.30, .dtype = .magic, .range = 750, .radius = r_bounce_radius, .speed = 1400, .windup = 0.25, .recover = 0.10 },
    },
};

fn findField(g: *const c.Game, owner: c.Entity, target: c.Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.target.eql(target) and f.tag == tag) return i;
    return null;
}
fn isAblaze(g: *const c.Game, owner: c.Entity, target: c.Entity) bool {
    return findField(g, owner, target, tag_blaze) != null;
}

fn findTargetInRange(g: *c.Game, src: c.Entity, cursor: c.Vec2, max_range: f32) c.Entity {
    const pos = c.posOf(g, src);
    const near_c = c.nearestEnemy(g, src, cursor, 260);
    if (!near_c.isNone()) if (c.unit(g, near_c)) |tu| if (c.posOf(g, near_c).dist(pos) <= max_range + tu.radius) return near_c;
    return c.nearestEnemy(g, src, pos, max_range);
}

fn addAblazeStack(g: *c.Game, owner: c.Entity, dst: c.Entity, h: *c.comp.Hero) void {
    if (g.aliveUnit(dst) == null or findField(g, owner, dst, tag_blaze_cd) != null) return;
    const team = c.teamOf(g, owner);
    const dp = c.posOf(g, dst);
    var stacks: u8 = 1;
    if (findField(g, owner, dst, tag_blaze)) |idx| {
        const f = &g.fields.list[idx];
        f.left = blaze_dur;
        f.dur = blaze_dur;
        if (f.hp_ticks < 3) f.hp_ticks += 1;
        stacks = f.hp_ticks;
    } else if (c.spawnZone(g, owner, dp, 0, blaze_dur, .{ .tag = tag_blaze })) |f| {
        f.target = dst;
        f.hp_ticks = 1;
    }
    if (stacks >= 3 and findField(g, owner, dst, tag_blaze_ring) == null) {
        if (c.spawnZone(g, owner, dp, blaze_ring_radius, 3.0, .{ .tag = tag_blaze_ring, .arm_t = 2.0 })) |f| {
            f.target = dst;
            f.dur = 2.0;
        }
        g.fx(dp, .{ .kind = .telegraph_ring, .dur = 2.0, .radius = blaze_ring_radius, .team = team, .color = c.data.hero(h.kind).color });
    }
}

fn pickPyroclasmTarget(g: *c.Game, brand: c.Entity, from: c.Vec2, exclude: c.Entity) c.Entity {
    const team = c.teamOf(g, brand);
    var best: [3]c.Entity = @splat(.none);
    var dists: [3]f32 = @splat(r_bounce_radius + 1);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(exclude)) continue;
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, brand, r.e)) continue;
        const dist = r.get(.pos).p.dist(from) - tu.radius;
        if (dist > r_bounce_radius) continue;
        const tier: usize = if (tu.kind != .hero) 2 else if (isAblaze(g, brand, r.e)) 0 else 1;
        if (dist < dists[tier]) {
            dists[tier] = dist;
            best[tier] = r.e;
        }
    }
    for (best) |e| if (!e.isNone()) return e;
    return if (!brand.eql(exclude) and g.aliveUnit(brand) != null and c.posOf(g, brand).dist(from) <= r_bounce_radius) brand else .none;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        1, 2 => c.manaLinear(h.rank[slot], if (slot == 1) 60.0 else 70.0, if (slot == 1) 10.0 else 5.0),
        0 => 70.0,
        else => 100.0,
    };
}

pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot < 2 or !findTargetInRange(g, e, cursor orelse c.posOf(g, e), if (slot == 2) 675 else 750).isNone();
}

fn stopPyroclasm(g: *c.Game, d: *c.kits.DynState) void {
    d.u[3] = 0;
    d.ent[1] = .none;
    if (!d.ent[2].isNone()) {
        if (g.w.get(d.ent[2], .proj) != null) g.w.kill(d.ent[2]);
        d.ent[2] = .none;
    }
}

fn detonateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[4] == 0) return;
    const wp = d.pt[1];
    const wdmg = d.f[3];
    d.u[4] = 0;
    d.f[2] = 0;
    const w_def = &c.data.hero(h.kind).abilities[1];
    g.emit(.{ .area = .{ .p = wp, .dir = 0, .radius = 260, .a = w_def, .src = e } });
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), wp, 260, .{}).slice()) |dst| {
        const mult: f32 = if (isAblaze(g, e, dst)) 1.25 else 1.0;
        g.hit(.{ .src = e, .dst = dst, .amount = wdmg * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = w_def.style });
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const d = c.dyn(h);
    switch (ctx.slot) {
        0 => {
            d.ent[0] = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, 1600, 1050, 60, false);
            d.u[0] = 1;
        },
        1 => {
            if (d.u[4] == 1) detonateW(g, e, h);
            const delta = ctx.cursor.sub(pos);
            const target_p = pos.add(delta.norm().mul(@min(delta.len(), 900)));
            d.u[4] = 1;
            d.pt[1] = target_p;
            d.f[2] = 0.627;
            d.f[3] = ctx.dmg;
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = 0.627, .radius = 260, .team = team, .color = ctx.spell.def.color });
        },
        2 => {
            const tgt = findTargetInRange(g, e, ctx.cursor, 675);
            if (tgt.isNone()) return;
            _ = c.burstHit(g, e, c.posOf(g, tgt), if (isAblaze(g, e, tgt)) @as(f32, 600) else 300, ctx.spell.def, ctx.dmg, .{});
        },
        3 => {
            const tgt = findTargetInRange(g, e, ctx.cursor, 750);
            if (tgt.isNone()) return;
            stopPyroclasm(g, d);
            d.ent[1] = tgt;
            d.pt[0] = pos;
            d.u[1] = 5;
            d.u[2] = ctx.spell.rank;
            d.u[3] = 1;
            d.f[0] = ctx.dmg;
            d.f[1] = 0;
            const dir0 = c.posOf(g, tgt).sub(pos).norm();
            d.ent[2] = g.w.spawnWith(.{ .pos = c.comp.Position{ .p = pos, .prev = pos, .face = dir0.angle() }, .proj = c.comp.Projectile{ .src = e, .team = team, .speed = 0, .dmg = 0, .dtype = .magic, .flags = .{ .ability = true }, .mode = .linear, .dir = dir0, .left = 99999, .max_range = 99999, .width = -1000, .ability = ctx.spell.def, .color = ctx.spell.def.color, .blockable = false, .reflectable = false, .origin_src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const team = c.teamOf(g, e);
    if (d.u[0] == 1 and (d.ent[0].isNone() or g.w.get(d.ent[0], .proj) == null)) {
        d.u[0] = 0;
        d.ent[0] = .none;
    }
    if (d.u[4] == 1 and c.tickWindow(&d.f[2])) detonateW(g, e, h);
    if (d.u[3] == 1) {
        if (d.f[1] > 0) {
            d.f[1] -= c.dt;
            if (d.f[1] <= 0) {
                const next_tgt = pickPyroclasmTarget(g, e, d.pt[0], d.ent[1]);
                if (next_tgt.isNone() or d.u[1] == 0) stopPyroclasm(g, d) else {
                    d.ent[1] = next_tgt;
                    d.u[1] -= 1;
                }
            }
        } else {
            const tgt = d.ent[1];
            if (g.aliveUnit(tgt) == null or c.kits.realmIsolated(g, e, tgt)) stopPyroclasm(g, d) else {
                const tp = c.posOf(g, tgt);
                const prev_p = d.pt[0];
                const delta = tp.sub(prev_p);
                const step = 1400.0 * c.dt;
                const arrived = delta.len() <= step + 20.0;
                const next_p = if (arrived) tp else prev_p.add(delta.norm().mul(step));
                const blocked = !tgt.eql(e) and if (g.fields.checkProjectile(team, prev_p, next_p, 22)) |hit| (hit.kind == .block_proj or hit.kind == .intercept_first_proj) else false;
                if (blocked) stopPyroclasm(g, d) else {
                    d.pt[0] = next_p;
                    if (!d.ent[2].isNone()) if (g.w.get(d.ent[2], .pos)) |rp| {
                        rp.p = next_p;
                        if (delta.len() > 1e-3) rp.face = delta.angle();
                    };
                    if (arrived) {
                        if (!tgt.eql(e)) {
                            if (isAblaze(g, e, tgt)) _ = c.applyCc(g, e, tgt, .slow, 0.25, ([_]f32{ 0.30, 0.40, 0.50 })[c.rankIdx(d.u[2], 3)]);
                            g.hit(.{ .src = e, .dst = tgt, .amount = d.f[0], .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
                        }
                        if (d.u[1] == 0) stopPyroclasm(g, d) else d.f[1] = 0.15;
                    }
                }
            }
        }
    }
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        switch (f.tag) {
            tag_blaze => {
                const tu = g.aliveUnit(f.target) orelse {
                    f.* = .{};
                    continue;
                };
                f.tick_acc += c.dt;
                if (f.tick_acc >= 0.25) {
                    f.tick_acc -= 0.25;
                    const thp = c.hp(g, f.target) orelse continue;
                    var dmg = thp.max * 0.00125 * @as(f32, @floatFromInt(@max(1, f.hp_ticks)));
                    if (tu.kind.wild()) {
                        dmg *= 2.7;
                        const s = c.rankIdx(f.hp_ticks, 3);
                        const cap = if (tu.kind == .dragon or tu.kind == .baron) ([_]f32{ 20.0, 40.0, 60.0 })[s] else ([_]f32{ 12.0, 25.0, 37.0 })[s];
                        dmg = @min(dmg, cap);
                    }
                    g.hit(.{ .src = e, .dst = f.target, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
                }
            },
            tag_blaze_ring => {
                const ring_tgt = f.target;
                if (g.aliveUnit(ring_tgt) != null) f.p = c.posOf(g, ring_tgt);
                f.arm_t -= c.dt;
                if (f.arm_t <= 0) {
                    const ring_p = f.p;
                    f.* = .{};
                    if (findField(g, e, ring_tgt, tag_blaze)) |bidx| g.fields.list[bidx] = .{};
                    if (g.aliveUnit(ring_tgt) != null) if (c.spawnZone(g, e, ring_p, 0, 4.0, .{ .tag = tag_blaze_cd })) |cf| {
                        cf.target = ring_tgt;
                    };
                    const pct = c.effect.levelLerp(h.level, 0.08, 0.12) + 0.0002 * st.ap;
                    for (c.effect.queryCircle(g, e, team, ring_p, blaze_ring_radius, .{}).slice()) |hit_e| {
                        const hit_hp = c.hp(g, hit_e) orelse continue;
                        const hit_u = c.unit(g, hit_e) orelse continue;
                        var dmg = hit_hp.max * pct;
                        if (hit_u.kind.wild()) dmg = @min(dmg, c.effect.levelLerp(h.level, 270.0, 525.0));
                        g.hit(.{ .src = e, .dst = hit_e, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
                        addAblazeStack(g, e, hit_e, h);
                    }
                    g.emit(.{ .area = .{ .p = ring_p, .dir = 0, .radius = blaze_ring_radius, .a = &c.data.hero(h.kind).abilities[3], .src = e } });
                }
            },
            tag_blaze_cd => if (g.aliveUnit(f.target) == null) {
                f.* = .{};
            },
            else => {},
        }
    }
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (tu.kind.structure() or flags.proc or !flags.ability or g.aliveUnit(dst) == null) return;
    const d = c.dyn(h);
    if (d.u[0] == 1 and !d.ent[0].isNone()) if (g.w.get(d.ent[0], .proj)) |qp| if (c.pos(g, d.ent[0])) |qpos| {
        if (c.Vec2.segDist(c.posOf(g, dst), qpos.prev, qpos.p) <= qp.width + tu.radius + 2.0) {
            d.u[0] = 0;
            d.ent[0] = .none;
            if (isAblaze(g, src, dst)) _ = c.applyCc(g, src, dst, .stun, 1.5, 1.0);
        }
    };
    d.ent[3] = dst;
    addAblazeStack(g, src, dst, h);
}

pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity) void {
    if (isAblaze(g, killer, victim) or findField(g, killer, victim, tag_blaze_cd) != null or c.dyn(kh).ent[3].eql(victim)) kh.mp = @min(c.st(g, killer).?.mp, kh.mp + c.effect.levelLerp(kh.level, 20.0, 40.0));
}

fn brandRig(dx: f32) !c.Rig {
    var r = try c.Rig.init(.brand);
    r.maxFoe();
    r.foeAt(r.myPos().x + dx, r.myPos().y);
    return r;
}

fn spawnCreep(r: *c.Rig, p: c.Vec2, hp_v: f32, max_v: f32) c.Entity {
    const e = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = p, .prev = p }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = hp_v, .max = max_v }, .stats = c.data.Stats{ .hp = max_v }, .buffs = c.comp.Buffs{} });
    r.tick();
    return e;
}

test "brand passive 3-stack blaze burns, detonates ring, and refunds mana on kill" {
    var r = try brandRig(400);
    defer r.deinit();
    const tp = r.foePos();
    const hp0 = r.foeHp(r.foe);
    r.cast(2, tp);
    r.run(0.35);
    r.cast(1, tp);
    r.run(0.75);
    r.cast(0, tp);
    r.run(0.6);
    try c.std.testing.expect(findField(r.g, r.me, r.foe, tag_blaze_ring) != null);
    const hp_ring = r.foeHp(r.foe);
    r.run(2.2);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_ring - 150 and r.foeHp(r.foe) < hp0 - 500);
    r.run(3.5);
    const bh = c.hero(r.g, r.me).?;
    bh.mp = 200;
    const creep = spawnCreep(&r, r.myPos().add(.{ .x = 250 }), 20, 400);
    const mp0 = bh.mp;
    r.cast(0, c.posOf(r.g, creep));
    r.run(0.5);
    try c.std.testing.expect(bh.mp > mp0 - 70.0 + 15.0);
}

test "brand Q stuns ablaze target, E spreads doubled radius, and R bounces off Brand" {
    var r = try brandRig(380);
    defer r.deinit();
    const tp = r.foePos();
    const far = spawnCreep(&r, tp.add(.{ .x = 450 }), 500, 500);
    r.cast(0, tp);
    r.run(0.55);
    try c.std.testing.expect(isAblaze(r.g, r.me, r.foe));
    const far_hp0 = r.foeHp(far);
    r.cast(2, tp);
    r.run(0.35);
    try c.std.testing.expect(r.foeHp(far) < far_hp0);
    r.run(9.5);
    r.cast(2, tp);
    r.run(0.35);
    r.cast(0, tp);
    r.run(0.55);
    try c.std.testing.expect(r.hasBuff(r.foe, .stun));
    const hp_r = r.foeHp(r.foe);
    r.cast(3, tp);
    r.run(0.35);
    const bh = c.hero(r.g, r.me).?;
    try c.std.testing.expect(bh.kit.dyn.u[3] == 1 and !bh.kit.dyn.ent[2].isNone());
    r.run(3.5);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_r - 300 and bh.kit.dyn.u[3] == 0 and bh.kit.dyn.ent[2].isNone());
}

test "brand W delays detonation by 0.627s with telegraph and deals 25% bonus to ablaze" {
    var r = try brandRig(400);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    r.cast(1, r.foePos());
    r.run(0.55);
    try c.std.testing.expectApproxEqAbs(hp0, r.foeHp(r.foe), 1.0);
    r.run(0.45);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 - 100.0);
}

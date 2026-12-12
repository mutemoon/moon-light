const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 250), .q_fly = @as(f32, 0.35), .q_bloom = @as(f32, 0.65), .w_inv = @as(f32, 0.5), .w_clone = @as(f32, 3.0), .e_spd0 = @as(f32, 1300), .e_spd1 = @as(f32, 1550), .e_w0 = @as(f32, 65), .e_w1 = @as(f32, 95), .r_chan = @as(f32, 1.25), .r_lead = @as(f32, 0.25), .r_hang = @as(f32, 0.40), .r_rad = @as(f32, 600), .p_rng = @as(f32, 400), .p_cd = @as(f32, 6.0) };
pub const def: c.data.HeroDef = .{
    .name = "妮蔻",
    .title = "万花通灵",
    .role = "法师 / 爆发",
    .lore = "来自远古瓦斯塔亚部落的妮蔻，能借灵光幻化为友军身姿，在花影与缠刺间倾泻繁花之力。",
    .passive = .{ "先天魅力", "脱离战斗靠近友军时伪装成友军英雄并借用其移速幻象；施放伤害技能或受英雄伤害会显露真身" },
    .base = .{ .hp = 610, .mp = 450, .hp_regen = 1.5, .mp_regen = 1.6, .ad = 48, .armor = 21, .mr = 30, .attack_speed = 0.625, .ms = 340, .range = 550 },
    .per = .{ .hp = 104, .mp = 30, .hp_regen = 0.15, .mp_regen = 0.14, .ad = 2.5, .armor = 5.2, .mr = 1.3, .as_pct = 0.035 },
    .projectile_speed = 1500,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "盛开爆炸", .desc = "投掷种子造成 60/110/160/210/260 (+60% AP) 魔法伤害；命中英雄或击杀单位可额外绽放至多 2 次造成 35/60/85/110/135 (+25% AP) 伤害。", .kind = .special, .style = .zone_magic, .cd = 9.0, .cd_per = 0.5, .mana = 50, .dmg = 60, .dmg_per = 50, .ap = 0.60, .dtype = .magic, .range = 800, .radius = K.q_r, .windup = 0.25, .recover = 0.10 },
        .{ .name = "两生花影", .desc = "被动：每第 3 次普攻附带 30/65/100/135/170 (+60% AP) 额外魔法伤害并提速；主动：隐身 0.5 秒、加速并派分身向前奔行 3 秒。", .kind = .special, .style = .summon_cast, .cd = 16.0, .cd_per = 1.0, .mana = 0, .dmg = 30, .dmg_per = 35, .ap = 0.60, .dtype = .magic, .range = 900, .windup = 0.0, .recover = 0.0 },
        .{ .name = "纠缠之刺", .desc = "发射螺旋魔刺穿透敌人造成 70/105/140/175/210 (+65% AP) 魔法伤害并禁锢 0.7–1.5 秒；命中至少一名敌人后体积与弹速强化，禁锢延长至 1.8–3.0 秒。", .kind = .special, .style = .bolt_magic, .cd = 12.0, .cd_per = 0.5, .mana = 60, .dmg = 70, .dmg_per = 35, .ap = 0.65, .dtype = .magic, .range = 1000, .radius = K.e_w0, .speed = K.e_spd0, .pierce = true, .windup = 0.25, .recover = 0.10 },
        .{ .name = "怒放", .desc = "引导 1.25 秒期间可移动并获得高额护盾，随后跃起击飞 0.6 秒并眩晕 0.75 秒周围敌人，造成 150/350/550 (+120% AP) 魔法伤害。", .kind = .special, .style = .ult_control, .cd = 120.0, .cd_per = 15.0, .mana = 100, .dmg = 150, .dmg_per = 200, .ap = 1.20, .dtype = .magic, .range = 590, .radius = K.r_rad, .windup = 0.0, .recover = 0.15 },
    },
};

fn breakDisguise(h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) return;
    d.u[1..3].* = .{ 0, 0 };
    d.ent[0] = .none;
    d.f[5..7].* = .{ 0, K.p_cd };
}
fn wMsBonus(rank: u8) f32 {
    return if (rank == 0) 0 else ([5]f32{ 0.10, 0.175, 0.25, 0.325, 0.40 })[c.rankIdx(rank, 5)];
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0) return c.manaLinear(h.rank[0], 50.0, 10.0);
    if (slot == 2) return c.manaLinear(h.rank[2], 60.0, 5.0);
    return if (slot == 3) 100.0 else 0.0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[1] == 1 and d.f[5] > s.ms) s.ms = d.f[5];
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.rank[1] > 0 and c.dynConst(h).u[0] >= 2;
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (h.rank[1] > 0 and c.dynConst(h).u[0] >= 2) .{ .hit_style = .zone_magic } else .{};
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 1) breakDisguise(h);
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt > 0) if (c.hp(g, e)) |hp| if (g.w.has(hp.last_src, .hero)) breakDisguise(h);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.basic or flags.proc or h.rank[1] == 0) return;
    const d = c.dyn(h);
    d.u[0] +|= 1;
    if (d.u[0] >= 3) {
        d.u[0] = 0;
        if (!tu.kind.structure()) g.hit(.{ .src = src, .dst = dst, .amount = ([5]f32{ 30, 65, 100, 135, 170 })[c.rankIdx(h.rank[1], 5)] + c.st(g, src).?.ap * 0.60, .dtype = .magic, .flags = .{ .basic = true, .proc = true }, .style = .zone_magic });
        c.addBuff(g, src, .{ .kind = .ms, .value = wMsBonus(h.rank[1]), .time = 1.0 });
    }
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, _: c.data.UnitKind) void {
    const d = c.dyn(kh);
    if (d.u[6] == 1 and d.u[3] < 2) d.u[5] = 1;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const pos = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), ctx.spell.def.range);
            const dir = if (delta.len() > 1.0) delta.norm() else c.Vec2.fromAngle(c.pos(g, e).?.face);
            const target_p = g.nav.snap(pos.add(dir.mul(dist)));
            const start_p = pos.add(dir.mul(@min(u.radius, dist * 0.25)));
            const fly_dist = @max(1.0, target_p.dist(start_p));
            d.pt[0] = target_p;
            d.u[3..7].* = .{ 0, @max(@as(u8, 1), ctx.spell.rank), 0, 0 };
            d.f[0] = K.q_fly;
            d.f[10] = ctx.dmg;
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, 0, .{ .start = start_p, .dir = c.dirTo(start_p, target_p), .speed = fly_dist / K.q_fly, .range = fly_dist, .width = 40, .dtype = .magic, .flags = .{}, .color = ctx.spell.def.color, .size = 36, .blockable = false, .reflectable = false, .arc_h = 2.2, .no_collide = true, .vfx_slot = 0, .vfx_variant = 0 });
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = K.q_fly, .radius = K.q_r, .team = u.team, .color = ctx.spell.def.color });
        },
        1 => {
            const ms_val = wMsBonus(@max(@as(u8, 1), ctx.spell.rank));
            u.reveal = 0;
            u.stealth = .invisible;
            d.f[1] = K.w_inv;
            c.addBuff(g, e, .{ .kind = .stealth, .time = K.w_inv });
            c.addBuff(g, e, .{ .kind = .ms, .value = ms_val, .time = K.w_clone });
            const dir = c.dirTo(pos, ctx.cursor);
            const spawn_p = pos.add(dir.mul(45));
            const clone_goal = g.nav.snap(pos.add(dir.mul(900)));
            const clone = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .soldier, .p = spawn_p, .hp = c.hp(g, e).?.max, .ad = 0, .armor = ctx.stats.armor, .mr = ctx.stats.mr, .ms = ctx.stats.ms, .range = 0, .attack_speed = ctx.stats.attack_speed, .proj_speed = c.data.hero(h.kind).projectile_speed, .ttl = K.w_clone, .leash = 1500, .tag = 1 });
            if (c.unit(g, clone)) |cu| {
                cu.stealth = .invisible;
                cu.reveal = 0;
            }
            c.addBuff(g, clone, .{ .kind = .stealth, .time = K.w_inv });
            c.addBuff(g, clone, .{ .kind = .ms, .value = ms_val, .time = K.w_clone });
            if (c.ord(g, clone)) |co| co.* = .{ .kind = .move, .point = clone_goal };
            if (c.mov(g, clone)) |cm| c.movement.moveTo(g, cm, spawn_p, clone_goal);
            d.ent[1] = clone;
            d.pt[1..3].* = .{ clone_goal, spawn_p };
        },
        2 => {
            d.u[7] = 0;
            d.f[2] = @floatFromInt(@max(@as(u8, 1), ctx.spell.rank));
            d.ent[2] = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, K.e_spd0, ctx.spell.def.range, K.e_w0, true);
            if (g.w.get(d.ent[2], .proj)) |ep| {
                ep.vfx_slot = 2;
                ep.vfx_variant = 0;
            }
        },
        3 => {
            const ri = c.rankIdx(ctx.spell.rank, 3);
            c.shieldUnit(g, e, ([3]f32{ 120, 180, 240 })[ri] + ctx.stats.ap * 0.80 + (([3]f32{ 60, 85, 110 })[ri] + ctx.stats.ap * 0.35) * @as(f32, @floatFromInt(c.effect.queryCircle(g, e, u.team, pos, K.r_rad + 50, .{ .heroes_only = true }).len)), 2.5);
            c.startChannel(h, 3, K.r_chan, ctx.cursor, .none, true);
            d.f[4] = 0;
            d.f[7] = 0;
            g.fields.clearSlot(g, e, 3);
            _ = c.spawnZone(g, e, pos, K.r_rad, K.r_chan, .{ .slot = 3, .follow_owner = true, .charge_dur = K.r_chan });
        },
        else => {},
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot != 3 or g.aliveUnit(e) == null) return;
    const d = c.dyn(h);
    g.fields.clearSlot(g, e, 3);
    d.f[7] = 0;
    d.f[4] = K.r_hang;
    const pos = c.posOf(g, e);
    const a = &c.data.hero(h.kind).abilities[3];
    const dmg = a.damage(@max(@as(u8, 1), h.rank[3]), c.st(g, e).?.*) + c.kits.bonusDamage(h, a);
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_rad, .a = a, .src = e, .variant = 0 } });
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, K.r_rad, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        _ = c.applyCc(g, e, dst, .knockup, 0.6, 0);
        _ = c.applyCc(g, e, dst, .stun, 0.75, 0);
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const pos = c.posOf(g, e);
    c.tickDown(&d.f[6], c.dt);
    if (d.u[1] == 0 and d.f[6] <= 0 and g.time - c.hp(g, e).?.last_hit > 3.0) {
        const ally = c.nearestAlly(g, e, u.team, pos, K.p_rng, false);
        if (!ally.isNone()) if (c.hero(g, ally)) |ah| {
            d.u[1..3].* = .{ 1, @backingInt(ah.kind) +| 1 };
            d.ent[0] = ally;
            d.f[5] = if (c.st(g, ally)) |ast| ast.ms else 0;
        };
    } else if (d.u[1] == 1 and !d.ent[0].isNone() and g.aliveUnit(d.ent[0]) == null) breakDisguise(h);
    if (h.cast.slot == 2) {
        if (d.f[8] <= 0) {
            d.f[8] = 1;
            const e_dir = c.dirTo(pos, h.cast.at);
            const e_ab = &c.data.hero(h.kind).abilities[2];
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = e_ab.range, .width = K.e_w0, .dir = e_dir.angle(), .to = pos.add(e_dir.mul(e_ab.range)), .team = u.team, .color = e_ab.color });
        }
    } else d.f[8] = 0;
    if (c.tickWindow(&d.f[0])) {
        const dmg = if (d.u[3] == 0) d.f[10] else ([5]f32{ 35, 60, 85, 110, 135 })[c.rankIdx(d.u[4], 5)] + c.st(g, e).?.ap * 0.25;
        g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = K.q_r, .a = &c.data.hero(h.kind).abilities[0], .src = e, .variant = d.u[3] } });
        var hit_hero = false;
        for (c.effect.queryCircle(g, e, u.team, d.pt[0], K.q_r, .{}).slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            if (c.unit(g, dst)) |tu| hit_hero = hit_hero or tu.kind == .hero;
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic, .variant = d.u[3] });
        }
        d.u[5..7].* = .{ @intFromBool(hit_hero), 1 };
    }
    if (d.u[6] == 1) {
        d.u[6] = 0;
        if (d.u[5] == 1 and d.u[3] < 2) {
            d.u[3] += 1;
            d.f[0] = K.q_bloom;
            g.fx(d.pt[0], .{ .kind = .telegraph_ring, .dur = K.q_bloom, .radius = K.q_r, .team = u.team, .color = c.data.hero(h.kind).abilities[0].color });
        } else d.u[3] = 0;
        d.u[5] = 0;
    }
    if (c.tickWindow(&d.f[1])) {
        if (u.stealth == .invisible) u.stealth = .none;
        if (!d.ent[1].isNone()) if (c.unit(g, d.ent[1])) |cu| if (cu.stealth == .invisible) {
            cu.stealth = .none;
        };
    }
    if (!d.ent[1].isNone()) {
        if (g.aliveUnit(d.ent[1]) != null) {
            const cp = c.posOf(g, d.ent[1]);
            d.pt[2] = cp;
            if (!c.effect.blocksMove(c.buf(g, d.ent[1]).?) and cp.dist(d.pt[1]) > 25) c.ord(g, d.ent[1]).?.* = .{ .kind = .move, .point = d.pt[1] };
        } else {
            g.emit(.{ .area = .{ .p = d.pt[2], .dir = 0, .radius = 90, .a = &c.data.hero(h.kind).abilities[1], .src = e, .variant = 1 } });
            d.ent[1] = .none;
        }
    }
    if (!d.ent[2].isNone()) {
        if (g.w.get(d.ent[2], .proj)) |p| {
            const seen = d.u[7];
            if (p.src.eql(e) and p.nhits > seen) {
                const rank = c.rankIdx(@max(@as(u8, 1), @as(u8, @intFromFloat(d.f[2]))), 5);
                for (p.hits[seen..p.nhits]) |dst| {
                    if (dst.isNone()) continue;
                    const was_emp = d.u[7] >= 1;
                    _ = c.applyCc(g, e, dst, .root, if (was_emp) ([5]f32{ 1.8, 2.1, 2.4, 2.7, 3.0 })[rank] else ([5]f32{ 0.7, 0.9, 1.1, 1.3, 1.5 })[rank], 0);
                    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = if (was_emp) 115 else 80, .a = &c.data.hero(h.kind).abilities[2], .src = e, .variant = @intFromBool(was_emp) } });
                    d.u[7] += 1;
                }
                if (d.u[7] >= 1) {
                    p.speed = K.e_spd1;
                    p.width = K.e_w1;
                    p.size = 64;
                    p.vfx_variant = 1;
                }
            }
        } else {
            d.ent[2] = .none;
            d.u[7] = 0;
        }
    }
    if (d.channel.active and d.channel.slot == 3) {
        d.f[7] = if (d.channel.t <= 0.65 and d.channel.t > K.r_lead) 1.0 else 0;
        if (d.channel.t <= K.r_lead) d.f[4] = @max(d.f[4], K.r_hang + d.channel.t);
    } else if (d.f[4] > 0) {
        d.f[7] = 0;
        if (c.tickWindow(&d.f[4])) g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_rad, .a = &c.data.hero(h.kind).abilities[3], .src = e, .variant = 1 } });
    } else d.f[7] = 0;
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
test "neeko Q W E R" {
    var r = try c.Rig.init(.neeko);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6700, 7000);
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 6700, .y = 7000 }, 0.4);
    const saw_ring = r.hasFx(.telegraph_ring);
    var saw_arc = false;
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| saw_arc = saw_arc or (pr.get(.proj).src.eql(r.me) and pr.get(.proj).arc_h > 0);
    r.run(0.35);
    const hp1 = r.foeHp(r.foe);
    r.run(0.70);
    const hp2 = r.foeHp(r.foe);
    r.run(0.70);
    try expect(saw_ring and saw_arc and hp1 < hp0 and hp2 < hp1 and r.foeHp(r.foe) < hp2);
    r.foeAt(6750, 7000);
    go(&r, 1, .{ .x = 6900, .y = 7000 }, 0.1);
    try expect(c.unit(r.g, r.me).?.stealth == .invisible and c.summon.countOwned(r.g, r.me, 1) == 1);
    r.run(0.6);
    const h = c.hero(r.g, r.me).?;
    c.dyn(h).u[0] = 2;
    try expect(c.unit(r.g, r.me).?.stealth == .none and empoweredAttack(r.g, r.me, h));
    r.attack(r.foe);
    r.run(0.8);
    r.stop();
    try expect(c.dyn(h).u[0] < 2);
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.meAt(6400, 7000);
    r.foeAt(6650, 7000);
    r.g.teleport(foe2, .{ .x = 6950, .y = 7000 });
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.g.command(r.foe, .stop);
    r.g.command(foe2, .stop);
    r.tick();
    r.fullMp();
    go(&r, 2, .{ .x = 7000, .y = 7000 }, 0.15);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.70);
    try expect(r.hasBuff(r.foe, .root) and r.hasBuff(foe2, .root));
    r.foeAt(6550, 7000);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    const r_hp0 = r.foeHp(r.foe);
    go(&r, 3, .{ .x = 6550, .y = 7000 }, 0.2);
    var saw_r = false;
    for (r.g.fields.list) |fld| saw_r = saw_r or (fld.kind == .ground_zone and fld.owner.eql(r.me) and fld.slot == 3 and fld.left > 0);
    r.run(1.2);
    try expect(c.hp(r.g, r.me).?.shield > 100 and saw_r and r.foeHp(r.foe) < r_hp0 and r.hasBuff(r.foe, .knockup) and r.hasBuff(r.foe, .stun));
}

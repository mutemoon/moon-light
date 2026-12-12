const c = @import("common.zig");

const K = .{ .splash = @as(f32, 250.0), .w_r = @as(f32, 1500.0), .w_w = @as(f32, 60.0), .e_r = @as(f32, 115.0), .e_tag = @as(u8, 2), .r_r = @as(f32, 22000.0), .r_w = @as(f32, 70.0), .r_splash = @as(f32, 400.0) };
pub const def: c.data.HeroDef = .{
    .name = "金克丝",
    .title = "暴走萝莉",
    .role = "射手",
    .lore = "手持轻机枪与火箭筒的狂躁爆破手，越混乱越狂热。",
    .passive = .{ "罪恶快感", "参与击杀敌方英雄、防御塔或史诗野怪时，在6秒内获得大幅衰减移速与可叠加的攻速加成。" },
    .base = .{ .hp = 630, .mp = 260, .hp_regen = 3.75, .mp_regen = 6.7, .ad = 59, .armor = 26, .mr = 30, .attack_speed = 0.625, .ms = 325, .range = 525 },
    .per = .{ .hp = 105, .mp = 45, .hp_regen = 0.5, .mp_regen = 1.0, .ad = 3.15, .armor = 4.7, .mr = 1.3, .attack_speed = 0.02 },
    .projectile_speed = 2000,
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .eclipse, .bastionbreaker },
    .abilities = .{
        .{ .name = "枪炮交响曲", .desc = "切换轻机枪（叠满3层攻速加成）与火箭筒（每次普攻消耗20法力，增加80至180射程并造成110%AD范围溅射伤害）。", .kind = .special, .style = .buff_haste, .cd = 0.9, .mana = 0, .range = 525 },
        .{ .name = "震荡电磁波", .desc = "发射电磁冲击波，对首个命中的敌人造成物理伤害、显形并强力减速2秒。", .kind = .special, .style = .bolt_phys, .cd = 8, .cd_per = 1, .mana = 40, .dmg = 10, .dmg_per = 50, .ad = 1.40, .dtype = .physical, .range = 1500, .radius = 60, .speed = 3300, .windup = 0.50, .recover = 0.15, .cc = .slow, .cc_amt = 0.40, .cc_dur = 2.0 },
        .{ .name = "嚼火者手雷", .desc = "投掷3枚成排排列的嚼火者陷阱，0.7秒武装后接触敌人造成魔法伤害并禁锢1.5秒。", .kind = .special, .style = .wall_field, .cd = 24, .cd_per = 3.5, .mana = 90, .dmg = 90, .dmg_per = 50, .ap = 1.0, .dtype = .magic, .range = 925, .radius = 115, .recover = 0.15, .cc = .root, .cc_amt = 1.0, .cc_dur = 1.5 },
        .{ .name = "超究极死神飞弹", .desc = "发射全图飞弹，伤害随飞行距离最高提升至2倍，命中首名敌方英雄时引爆并附带目标已损失生命值斩杀伤害。", .kind = .special, .style = .ult_burst, .cd = 85, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 75, .ad = 0.75, .dtype = .physical, .range = 20000, .radius = 400, .speed = 1700, .windup = 0.45, .recover = 0.15 },
    },
};

fn triggerExcited(g: *c.Game, e: c.Entity, h: *c.comp.Hero, hero_takedown: bool) void {
    const d = c.dyn(h);
    d.f[0] = 6.0;
    if (hero_takedown) d.u[1] = @min(5, d.u[1] +| 1) else if (d.u[1] == 0) d.u[1] = 1;
    c.addMs(g, e, 1.75, 6.0, true);
}
fn fishbonesRangeBonus(rank: u8) f32 {
    return if (rank == 0) 0 else 80.0 + 25.0 * @as(f32, @floatFromInt(rank - 1));
}
fn killRocket(g: *c.Game, d: *c.kits.DynState) void {
    g.w.kill(d.ent[1]);
    d.ent[1] = .none;
}
fn stepDeathRocket(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.ent[1].isNone()) return;
    const pr = g.w.get(d.ent[1], .proj) orelse {
        d.ent[1] = .none;
        return;
    };
    const ppos = c.pos(g, d.ent[1]) orelse return killRocket(g, d);
    const my_team = c.teamOf(g, e);
    const from = ppos.prev;
    const to = ppos.p;
    const travel = K.r_r - pr.left;
    if (travel >= 1350.0) pr.speed = 2500.0;
    var first_hero: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind != .hero or !g.targetable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (c.Vec2.segDist(tp, from, to) > K.r_w + tu.radius) continue;
        const proj_d = tp.sub(from).dot(pr.dir);
        if (proj_d < best_d) {
            best_d = proj_d;
            first_hero = r.e;
        }
    }
    if (!first_hero.isNone()) {
        const center = c.posOf(g, first_hero);
        const rf: f32 = @floatFromInt(@max(1, @as(u8, @intFromFloat(@max(1.0, d.f[5])))) - 1);
        const base_dmg = (150.0 + 75.0 * rf + 0.75 * d.f[6]) * (1.0 + c.std.math.clamp(travel / 1500.0, 0.0, 1.0));
        const exec_pct = 0.25 + 0.10 * rf;
        if (c.hp(g, first_hero)) |php| g.hit(.{ .src = e, .dst = first_hero, .amount = base_dmg + @max(0.0, php.max - php.hp) * exec_pct, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
        for (c.effect.queryCircle(g, e, my_team, center, K.r_splash, .{ .exclude = first_hero }).slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            const hp = c.hp(g, dst) orelse continue;
            g.hit(.{ .src = e, .dst = dst, .amount = (base_dmg + @max(0.0, hp.max - hp.hp) * exec_pct) * 0.80, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
        }
        g.emit(.{ .area = .{ .p = center, .dir = pr.dir.angle(), .radius = K.r_splash, .a = &def.abilities[3], .src = e } });
        return killRocket(g, d);
    }
    if (travel >= K.r_r or to.x < -300.0 or to.x > 15100.0 or to.y < -300.0 or to.y > 15100.0) killRocket(g, d);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    if (c.tickWindow(&d.f[0])) d.u[1] = 0;
    if (h.cast.slot == 1) {
        if (d.u[3] == 0) {
            d.u[3] = 1;
            const my_pos = c.posOf(g, e);
            const w_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = K.w_r, .width = K.w_w, .dir = w_dir.angle(), .to = my_pos.add(w_dir.mul(K.w_r)), .team = c.teamOf(g, e), .color = c.data.hero(h.kind).abilities[1].color });
        }
    } else d.u[3] = 0;
    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) d.ent[0] = .none;
    for (0..3) |k| {
        if (d.u[4 + k] == 0) continue;
        const tp = d.pt[1 + k];
        var still = false;
        for (g.fields.list) |f| still = still or (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.tag == K.e_tag and f.p.dist(tp) < 2.0);
        if (!still) {
            d.u[4 + k] = 0;
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = K.e_r, .a = &def.abilities[2], .src = e } });
        }
    }
    stepDeathRocket(g, e, h);
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[0] > 0 and d.u[1] > 0) s.as_pct += 0.25 * @as(f32, @floatFromInt(d.u[1]));
    if (h.rank[0] > 0) {
        s.as_pct += if (d.stacks.count == 0) 0 else (0.15 + 0.125 * @as(f32, @floatFromInt(h.rank[0] - 1))) * (1.0 + 0.5 * @as(f32, @floatFromInt(d.stacks.count - 1)));
        if (d.u[0] == 1) s.as_pct -= 0.10;
    }
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).u[0] != 1) 0 else fishbonesRangeBonus(h.rank[0]);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 1) c.manaLinear(h.rank[1], 40.0, 5.0) else c.slotMana(h, slot);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[0] == 1 and h.rank[0] > 0) {
        if (h.mp >= 20.0) {
            h.mp -= 20.0;
            d.stacks = .{};
            d.u[2] = 1;
            return .{ .bonus = c.st(g, e).?.ad * 0.10 };
        }
        d.u[0] = 0;
    }
    d.u[2] = 0;
    if (h.rank[0] > 0) _ = d.stacks.add(3, 2.5);
    return .{};
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (!flags.basic and flags.ability and !flags.proc and !d.ent[0].isNone()) {
        if (c.pos(g, d.ent[0])) |wp| if (c.Vec2.segDist(c.posOf(g, dst), wp.prev, wp.p) <= K.w_w + tu.radius + 10.0) {
            if (d.f[1] > 0.401 and (if (c.buf(g, dst)) |db| db.has(.slow) else false)) _ = c.applyCc(g, src, dst, .slow, 2.0, d.f[1]);
            if (c.unit(g, dst)) |dst_u| {
                dst_u.reveal = @max(dst_u.reveal, 2.0);
                dst_u.stealth = .none;
            }
            d.ent[0] = .none;
        };
    }
    if (!flags.basic or flags.proc or (d.u[0] != 1 and d.u[2] != 1)) return;
    d.u[2] = 0;
    const st = c.st(g, src).?;
    const raw_splash = st.ad * 1.10 * if (flags.crit) @max(1.0, 1.75 + st.crit_dmg) else 1.0;
    const center = c.posOf(g, dst);
    for (c.effect.queryCircle(g, src, c.teamOf(g, src), center, K.splash, .{ .exclude = dst }).slice()) |other| {
        if (!c.kits.realmIsolated(g, src, other)) g.hit(.{ .src = src, .dst = other, .amount = raw_splash, .dtype = .physical, .flags = .{ .basic = true, .crit = flags.crit, .proc = true }, .style = .zone_phys });
    }
    g.emit(.{ .area = .{ .p = center, .dir = c.dirTo(c.posOf(g, src), center).angle(), .radius = K.splash, .a = &def.abilities[0], .src = src } });
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind.structure() or victim_kind == .dragon or victim_kind == .baron) triggerExcited(g, killer, kh, false);
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    if (c.hero(g, killer)) |h| triggerExcited(g, killer, h, true);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const rank = @max(1, ctx.spell.rank);
    switch (ctx.slot) {
        0 => {
            d.u[0] = 1 - @min(1, d.u[0]);
            ctx.g.emit(.{ .form_swap = .{ .src = ctx.e, .form = d.u[0] } });
        },
        1 => {
            d.f[1] = 0.40 + 0.10 * @as(f32, @floatFromInt(rank - 1));
            d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .dir = c.dirTo(pos, ctx.cursor), .speed = 3300.0, .range = K.w_r, .width = K.w_w, .dtype = .physical, .pierce = false, .color = ctx.spell.def.color, .size = 44 });
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const center = ctx.g.nav.snap(pos.add(dir.mul(@min(pos.dist(ctx.cursor), ctx.spell.def.range))));
            const perp = c.Vec2.init(-dir.y, dir.x);
            for ([3]f32{ -130.0, 0, 130.0 }, 0..) |off, k| {
                const spot = ctx.g.nav.snap(center.add(perp.mul(off)));
                _ = c.spawnTrap(ctx.g, ctx.e, spot, K.e_r, .{ .arm_t = 0.7, .dur = 5.0, .dmg = ctx.dmg, .cc = .root, .cc_dur = 1.5, .cc_amt = 1.0, .tag = K.e_tag });
                d.pt[1 + k] = spot;
                d.u[4 + k] = 1;
                ctx.g.fx(spot, .{ .kind = .telegraph_ring, .dur = 0.7, .radius = K.e_r, .team = c.teamOf(ctx.g, ctx.e), .color = ctx.spell.def.color });
            }
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start_p = pos.add(dir.mul(c.unit(ctx.g, ctx.e).?.radius));
            d.pt[0] = start_p;
            d.f[5] = @floatFromInt(rank);
            d.f[6] = @max(0.0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level - 1))));
            const proj = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = start_p, .dir = dir, .speed = 1700.0, .range = K.r_r, .width = K.r_w, .dtype = .physical, .pierce = true, .color = ctx.spell.def.color, .size = 64 });
            if (ctx.g.w.get(proj, .proj)) |pr| pr.nhits = @intCast(pr.hits.len);
            d.ent[1] = proj;
            ctx.g.emit(.{ .shot = .{ .src = ctx.e, .p = pos, .dir = dir.angle() } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        0 => blk: {
            const want_rocket = ctx.dist > def.base.range + 40 and ctx.dist <= def.base.range + fishbonesRangeBonus(ctx.h.rank[0]) + 40 and ctx.h.mp >= 80;
            const want_minigun = (ctx.dist <= def.base.range or ctx.h.mp < 40) and d.u[0] == 1;
            break :blk if ((want_rocket and d.u[0] == 0) or want_minigun) ctx.cast(ctx.p) else false;
        },
        1 => c.aiBand(ctx, 250, 1400, ctx.tp.add(ctx.vel.mul(0.2))),
        3 => if (ctx.dist > ctx.st.range + 200 and ctx.dist <= 4500 and ctx.ehp.hp < ctx.ehp.max * 0.4) ctx.cast(ctx.tp.add(ctx.vel.mul(0.35))) else false,
        else => c.standardAiCombo(ctx),
    };
}
fn hasAreaName(g: *c.Game, name: []const u8) bool {
    for (g.events.items) |ev| if (ev == .area and c.std.mem.eql(u8, ev.area.a.name, name)) return true;
    return false;
}
fn jstep(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) f32 {
    const pre = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    r.cast(s, at);
    if (sec <= 0) r.tick() else r.run(sec);
    return pre - r.foeHp(r.foe);
}
test "jinx P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.jinx);
    defer r.deinit();
    r.maxFoe();
    r.meAt(6400, 7000);
    r.foeAt(6700, 7000);
    const h = c.hero(r.g, r.me).?;
    const as0 = c.st(r.g, r.me).?.as_pct;
    c.combat.launch(r.g, r.me, r.foe);
    r.tick();
    try expect(h.kit.dyn.stacks.count == 1 and c.st(r.g, r.me).?.as_pct > as0);
    _ = jstep(&r, 0, r.myPos(), 0);
    try expect(h.kit.dyn.u[0] == 1 and extraRange(h) == 180);
    const mp_before = h.mp;
    c.combat.launch(r.g, r.me, r.foe);
    try expect(h.mp < mp_before);
    r.run(0.3);
    try expect(hasAreaName(r.g, def.abilities[0].name));
    r.foeAt(6850, 7000);
    const foe_hp = c.hp(r.g, r.foe).?;
    const hp0 = foe_hp.hp;
    _ = jstep(&r, 1, r.foePos(), 0);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.7);
    try expect(foe_hp.hp < hp0 and r.hasBuff(r.foe, .slow) and c.unit(r.g, r.foe).?.reveal >= 1.5);
    _ = jstep(&r, 2, r.foePos(), 1.0);
    try expect(r.hasBuff(r.foe, .root) and hasAreaName(r.g, def.abilities[2].name));
    foe_hp.hp = foe_hp.max * 0.4;
    try expect(jstep(&r, 3, r.foePos(), 0.8) > 0 and hasAreaName(r.g, def.abilities[3].name));
    onHeroTakedown(r.g, r.me, r.foe);
    r.tick();
    try expect(r.hasBuff(r.me, .ms) and h.kit.dyn.u[1] >= 1);
}

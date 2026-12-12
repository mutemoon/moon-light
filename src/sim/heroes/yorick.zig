const c = @import("common.zig");

const K = .{ .max_graves = @as(u8, 4), .max_ghouls = @as(u8, 4), .ghoul_tag = @as(u8, 1), .maiden_tag = @as(u8, 2), .grave_dur = @as(f32, 180.0), .q_dur = @as(f32, 5.0), .w_delay = @as(f32, 0.65), .w_dur = @as(f32, 4.0), .w_ring_r = @as(f32, 175), .w_wall_r = @as(f32, 48), .e_aoe_r = @as(f32, 175), .e_spd = @as(f32, 1600.0), .e_fmin = @as(f32, 0.28), .e_fmax = @as(f32, 0.42), .e_slow_dur = @as(f32, 2.0), .e_slow_amt = @as(f32, 0.30), .e_mark_dur = @as(f32, 4.0), .e_haste = @as(f32, 0.20), .shred_tag = @as(f32, 20.0), .r_delay = @as(f32, 0.45), .r_aoe_r = @as(f32, 240) };

pub const def: c.data.HeroDef = .{
    .name = "约里克",
    .title = "牧魂人",
    .role = "近战 · 战士",
    .lore = "黑雾缠身，铁锹引渡；亡魂随他同行，直至暗影岛重归宁静。",
    .passive = .{ "灵魂牧人", "击杀敌人创造坟墓（上限 4 个）；最多同时驱使 4 个迷雾行者" },
    .base = .{ .hp = 650, .mp = 300, .hp_regen = 1.6, .mp_regen = 1.5, .ad = 65, .armor = 39, .mr = 32, .attack_speed = 0.65, .ms = 340, .range = 175 },
    .per = .{ .hp = 114, .mp = 60, .hp_regen = 0.16, .mp_regen = 0.15, .ad = 5.0, .armor = 5.2, .mr = 2.05, .as_pct = 0.02 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .black_cleaver, .steraks_gage, .deaths_dance, .spirit_visage },
    .abilities = .{
        .{ .style = .arc_slash, .windup = 0, .recover = 0, .name = "终死", .desc = "重置普攻，下次攻击附 30-110 (+50% AD) 伤并回复 10-78 (+6-10% 已损生命)；再次施放从坟墓唤醒迷雾行者", .kind = .special, .cd = 6, .cd_per = 0.5, .mana = 20, .dmg = 30, .dmg_per = 20, .ad = 0.50, .range = 175, .radius = 175 },
        .{ .style = .wall_field, .windup = 0.22, .recover = 0.10, .name = "黑暗阵列", .desc = "经短暂预警后在目标位置升起持续 4 秒的环形围墙地形，击退边缘敌人并将圈内敌人困于其中", .kind = .special, .cd = 20, .cd_per = 2, .mana = 70, .range = 600, .radius = 175 },
        .{ .style = .zone_magic, .windup = 0.22, .recover = 0.08, .speed = 1600, .name = "哀伤之雾", .desc = "抛掷黑雾造成 6-8% 最大生命 (+3% AP) 魔伤、减速 30% 并标记目标削减 13-25% 护甲，自身获得移速加成", .kind = .special, .cd = 12, .cd_per = 1, .mana = 50, .ap = 0.03, .dtype = .magic, .range = 700, .radius = 175, .cc = .slow, .cc_amt = 0.30, .cc_dur = 2.0 },
        .{ .style = .summon_cast, .windup = 0.25, .recover = 0.10, .name = "群岛悲歌", .desc = "汇聚黑雾漩涡召唤迷雾小姐（持续直到死亡）并唤出 2/3/4 个迷雾行者协同作战", .kind = .special, .cd = 160, .cd_per = 30, .mana = 100, .range = 600, .radius = 240 },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 2) return c.manaLinear(h.rank[2], 50.0, 5.0);
    return if (slot < 4) c.data.hero(h.kind).abilities[slot].mana else 0;
}
fn clampCast(g: *const c.Game, p: c.Vec2, cursor: c.Vec2, range: f32) c.Vec2 {
    const delta = cursor.sub(p);
    return g.nav.snap(p.add(delta.norm().mul(@min(delta.len(), range))));
}
fn stepGate(flag: *u8, timer: *f32) ?u8 {
    if (flag.* == 0) return null;
    timer.* -= c.dt;
    if (timer.* > 0) return null;
    const v = flag.*;
    flag.* = 0;
    return v;
}
fn syncGraveFields(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) void {
    g.fields.clearSlot(g, e, 0);
    const d = c.dynConst(h);
    for (0..@min(d.u[0], K.max_graves)) |i| _ = c.spawnZone(g, e, d.pt[i], 30.0, K.grave_dur, .{ .slot = 0 });
}
fn pushGrave(g: *c.Game, e: c.Entity, h: *c.comp.Hero, p: c.Vec2) void {
    const d = c.dyn(h);
    if (d.u[0] < K.max_graves) {
        d.pt[d.u[0]] = p;
        d.u[0] += 1;
    } else {
        for (0..K.max_graves - 1) |i| d.pt[i] = d.pt[i + 1];
        d.pt[K.max_graves - 1] = p;
    }
    syncGraveFields(g, e, h);
}
fn spawnMistWalker(g: *c.Game, owner: c.Entity, h: *const c.comp.Hero, team: u8, st: c.data.Stats, p: c.Vec2) void {
    const lv: f32 = @floatFromInt(h.level);
    _ = c.summon.spawn(g, .{ .owner = owner, .team = team, .kind = .pet, .p = p, .hp = 110.0 + 15.0 * lv + 0.20 * st.hp, .ad = 18.0 + 6.0 * lv + 0.25 * st.ad, .armor = 20.0 + lv, .mr = 20.0 + lv, .ms = 380, .range = 130, .attack_speed = 1.0, .radius = 30, .ttl = 60.0, .leash = 1100, .tag = K.ghoul_tag, .attack_hit_style = .arc_slash });
    c.summon.killOldest(g, owner, K.ghoul_tag, K.max_ghouls);
}
fn awakenGraves(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, st: c.data.Stats) bool {
    const d = c.dyn(h);
    if (d.u[0] == 0) return false;
    var raised = false;
    while (c.summon.countOwned(g, e, K.ghoul_tag) < K.max_ghouls and d.u[0] > 0) {
        d.u[0] -= 1;
        const gp = d.pt[d.u[0]];
        spawnMistWalker(g, e, h, team, st, gp);
        g.emit(.{ .area = .{ .p = gp, .dir = 0, .radius = 85, .a = &def.abilities[0], .src = e, .variant = 1 } });
        raised = true;
    }
    if (raised) {
        d.u[6] = 0;
        syncGraveFields(g, e, h);
    }
    return raised;
}
fn applyEShred(g: *c.Game, src: c.Entity, dst: c.Entity, rank: u8) void {
    const b = c.buf(g, dst) orelse return;
    const dst_st = c.st(g, dst) orelse return;
    const pct = 0.13 + 0.03 * @as(f32, @floatFromInt(@max(1, rank) - 1));
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == K.shred_tag) {
        const base_armor = @max(0.0, dst_st.armor - x.stats.armor);
        const delta = -(base_armor * pct);
        x.time = K.e_mark_dur;
        x.stats.armor = delta;
        dst_st.armor = @max(0.0, base_armor + delta);
        return;
    };
    const delta = -(dst_st.armor * pct);
    b.add(.{ .kind = .stats, .value = K.shred_tag, .time = K.e_mark_dur, .stats = .{ .armor = delta }, .src = src });
    dst_st.armor = @max(0.0, dst_st.armor + delta);
}
fn directSummons(g: *c.Game, owner: c.Entity, target: c.Entity) void {
    if (target.isNone()) return;
    var q = g.w.query(&.{ .summon, .unit, .order });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (r.get(.unit).alive and s.owner.eql(owner) and (s.tag == K.ghoul_tag or s.tag == K.maiden_tag)) r.get(.order).* = .{ .kind = .attack, .target = target };
    }
}
fn markW(g: *c.Game, m_idx: ?usize) void {
    const idx = m_idx orelse return;
    g.fields.list[idx].slot = 1;
    g.fields.list[idx].no_vfx = true;
}
fn deployWWall(g: *c.Game, e: c.Entity, center: c.Vec2) void {
    const team = c.teamOf(g, e);
    g.fields.clearSlot(g, e, 1);
    for (c.effect.queryCircle(g, e, team, center, 240, .{}).slice()) |dst| {
        const dist_c = c.posOf(g, dst).dist(center);
        if (dist_c >= 110) c.displaceUnit(g, dst, center, if (dist_c < K.w_ring_r) -45.0 else 90.0);
        if (dist_c < K.w_ring_r) markW(g, g.fields.spawnArenaCage(e, dst, team, center, K.w_ring_r, K.w_dur));
    }
    for (0..6) |i| markW(g, g.fields.spawnTerrainWall(g, e, team, center.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * (2.0 * c.std.math.pi / 6.0)).mul(200)), K.w_wall_r, K.w_dur));
    _ = c.spawnZone(g, e, center, K.w_ring_r, K.w_dur, .{ .slot = 1 });
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.w_ring_r, .a = &def.abilities[1], .src = e, .variant = 0 } });
}
fn detonateE(g: *c.Game, e: c.Entity, h: *c.comp.Hero, hit_p: c.Vec2, rank: u8) void {
    const pct = 0.06 + 0.005 * @as(f32, @floatFromInt(@max(1, rank) - 1));
    const ap_bonus = 0.03 * c.statsOf(g, e).ap;
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), hit_p, K.e_aoe_r, .{});
    var focus: c.Entity = .none;
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = (if (c.hp(g, dst)) |thp| thp.max else 0) * pct + ap_bonus, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.applyCc(g, e, dst, .slow, K.e_slow_dur, K.e_slow_amt);
        applyEShred(g, e, dst, rank);
        if (focus.isNone() or (c.unit(g, dst) != null and c.unit(g, dst).?.kind == .hero)) focus = dst;
    }
    if (targets.len > 0) {
        c.addBuff(g, e, .{ .kind = .ms, .value = K.e_haste, .time = K.e_mark_dur, .src = e });
        c.dyn(h).f[4] = K.e_mark_dur;
    }
    directSummons(g, e, focus);
    g.emit(.{ .area = .{ .p = hit_p, .dir = hit_p.sub(c.posOf(g, e)).angle(), .radius = K.e_aoe_r, .a = &def.abilities[2], .src = e } });
}
fn summonMaiden(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, spawn_p: c.Vec2, rank: u8) void {
    const team = c.teamOf(g, e);
    const st = c.statsOf(g, e);
    c.summon.killOldest(g, e, K.maiden_tag, 0);
    g.fields.clearSlot(g, e, 3);
    const r_f: f32 = @floatFromInt(@max(1, rank));
    _ = c.summon.spawn(g, .{ .owner = e, .team = team, .kind = .pet, .p = spawn_p, .hp = 400.0 + 600.0 * r_f + 0.60 * st.hp, .ad = 20.0 + 25.0 * r_f + 0.40 * st.ad, .armor = 30.0 + 10.0 * r_f, .mr = 30.0 + 10.0 * r_f, .ms = 360, .range = 500, .attack_speed = 0.9, .proj_speed = 0, .radius = 55, .ttl = 1e6, .leash = 1400, .tag = K.maiden_tag, .attack_hit_style = .summon_cast, .attack_dtype = .magic });
    const ghoul_n: u8 = 1 + @max(1, rank);
    for (0..ghoul_n) |i| spawnMistWalker(g, e, h, team, st, spawn_p.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * (2.0 * c.std.math.pi / @as(f32, @floatFromInt(ghoul_n)))).mul(95)));
    g.emit(.{ .area = .{ .p = spawn_p, .dir = 0, .radius = K.r_aoe_r, .a = &def.abilities[3], .src = e, .variant = 0 } });
}
fn syncMaidenTether(g: *c.Game, e: c.Entity) void {
    const maiden = c.summon.findOwned(g, e, K.maiden_tag) orelse return g.fields.clearSlot(g, e, 3);
    const ord = c.ord(g, maiden) orelse return g.fields.clearSlot(g, e, 3);
    if (ord.kind != .attack or ord.target.isNone() or g.aliveUnit(ord.target) == null) return g.fields.clearSlot(g, e, 3);
    const mp = c.posOf(g, maiden);
    if (mp.dist(c.posOf(g, ord.target)) > 650.0) return g.fields.clearSlot(g, e, 3);
    for (&g.fields.list) |*f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 3 and f.anchor_ent.eql(maiden) and f.target.eql(ord.target) and f.left > 0) {
        f.left = 0.5;
        f.dur = 1.0;
        return;
    };
    g.fields.clearSlot(g, e, 3);
    if (g.fields.spawnTether(e, ord.target, c.teamOf(g, e), mp, 700.0, 1.0, 0, .magic)) |idx| {
        g.fields.list[idx].slot = 3;
        g.fields.list[idx].anchor_ent = maiden;
        g.fields.list[idx].resolve_pull = false;
        g.fields.list[idx].left = 0.5;
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (!victim_kind.structure()) pushGrave(g, killer, kh, c.posOf(g, victim));
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.f[0] <= 0) return .{};
    const r: f32 = @floatFromInt(@max(1, d.u[1]) - 1);
    return .{ .bonus = 30.0 + 20.0 * r + 0.50 * c.statsOf(g, e).ad, .hit_style = .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[0] <= 0) return;
    d.f[0] = 0;
    const my_p = c.posOf(g, e);
    const tgt_p = if (!target.isNone()) c.posOf(g, target) else my_p;
    const face = if (tgt_p.dist(my_p) > 1.0) tgt_p.sub(my_p).angle() else if (c.pos(g, e)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = tgt_p, .dir = face, .radius = 125, .a = &def.abilities[0], .src = e, .variant = 0 } });
    if (c.hp(g, e)) |hp| {
        const heal_amt = c.effect.levelLerp(h.level, 10.0, 78.0) + @max(0.0, hp.max - hp.hp) * c.effect.levelLerp(h.level, 0.06, 0.10);
        if (c.healUnit(g, e, e, heal_amt) > 0) g.emit(.{ .area = .{ .p = my_p, .dir = face, .radius = 85, .a = &def.abilities[0], .src = e, .variant = 2 } });
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 0) return false;
    const d = c.dyn(h);
    if (d.u[6] == 0 or d.u[0] == 0 or (d.f[0] <= 0 and h.cd[0] <= 0)) return false;
    const raised = awakenGraves(g, e, h, c.teamOf(g, e), c.statsOf(g, e));
    if (raised) g.emit(.{ .cast = .{ .src = e, .slot = 0, .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |ps| ps.face else 0, .a = &def.abilities[0] } });
    return raised;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const p = c.posOf(ctx.g, ctx.e);
    const a = ctx.spell.def;
    switch (ctx.slot) {
        0 => {
            d.f[0] = K.q_dur;
            d.u[1] = @max(1, ctx.spell.rank);
            d.u[6] = 1;
            if (c.atk(ctx.g, ctx.e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        1 => {
            const center = clampCast(ctx.g, p, ctx.cursor, a.range);
            d.f[6..8].* = .{ center.x, center.y };
            d.f[1] = K.w_delay;
            d.u[2] = 1;
            ctx.g.fx(center, .{ .kind = .telegraph_ring, .dur = K.w_delay, .radius = K.w_ring_r, .inner = 135, .team = u.team, .color = a.color });
            ctx.g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.w_ring_r, .a = a, .src = ctx.e, .variant = 1 } });
        },
        2 => {
            const delta = ctx.cursor.sub(p);
            const dist = @min(delta.len(), a.range);
            const dir = delta.norm();
            const hit_p = p.add(dir.mul(dist));
            const flight_t = c.std.math.clamp(dist / K.e_spd, K.e_fmin, K.e_fmax);
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, a, 0, .{ .start = p, .dir = dir, .speed = if (dist > 1.0) dist / flight_t else 1.0, .range = @max(dist, 1.0), .width = 60.0, .dtype = .magic, .size = 45, .reflectable = false, .arc_h = 1.4, .no_collide = true });
            ctx.g.fx(hit_p, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = K.e_aoe_r, .team = u.team, .color = a.color });
            d.f[8..10].* = .{ hit_p.x, hit_p.y };
            d.f[3] = flight_t;
            d.u[4] = @max(1, ctx.spell.rank);
        },
        3 => {
            const spawn_p = clampCast(ctx.g, p, ctx.cursor, a.range);
            d.f[10..12].* = .{ spawn_p.x, spawn_p.y };
            d.f[5] = K.r_delay;
            d.u[5] = @max(1, ctx.spell.rank);
            ctx.g.fx(spawn_p, .{ .kind = .telegraph_ring, .dur = K.r_delay, .radius = K.r_aoe_r, .inner = 110, .team = u.team, .color = a.color });
            ctx.g.emit(.{ .area = .{ .p = spawn_p, .dir = 0, .radius = K.r_aoe_r, .a = a, .src = ctx.e, .variant = 1 } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[4], c.dt);
    if (stepGate(&d.u[2], &d.f[1]) != null) {
        d.f[2] = K.w_dur;
        d.u[3] = 1;
        deployWWall(g, e, .{ .x = d.f[6], .y = d.f[7] });
    }
    if (stepGate(&d.u[3], &d.f[2]) != null) g.emit(.{ .area = .{ .p = .{ .x = d.f[6], .y = d.f[7] }, .dir = 0, .radius = K.w_ring_r, .a = &def.abilities[1], .src = e, .variant = 2 } });
    if (stepGate(&d.u[4], &d.f[3])) |rank| detonateE(g, e, h, .{ .x = d.f[8], .y = d.f[9] }, rank);
    if (stepGate(&d.u[5], &d.f[5])) |rank| summonMaiden(g, e, h, .{ .x = d.f[10], .y = d.f[11] }, rank);
    syncMaidenTether(g, e);
    if (d.u[6] != 0 and d.u[0] >= 3 and h.cd[0] > 0 and g.w.get(e, .bot) != null) _ = awakenGraves(g, e, h, c.teamOf(g, e), c.statsOf(g, e));
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        3 => c.aiTarget(ctx, 650),
        2 => c.aiLead(ctx, ctx.a.range * 0.92, 0.25),
        1 => c.aiLead(ctx, ctx.a.range * 0.90, 0.35),
        0 => c.aiTarget(ctx, ctx.st.range + 100),
        else => false,
    };
}

const t = c.std.testing;
fn rigYorick(foe_dx: ?f32) !c.Rig {
    var r = try c.Rig.init(.yorick);
    r.maxFoe();
    if (foe_dx) |dx| r.foeAt(r.myPos().x + dx, r.myPos().y);
    r.run(0.05);
    r.fullMp();
    return r;
}
fn goYorick(r: *c.Rig, slot: u8, at: c.Vec2, sec: ?f32) void {
    r.cast(slot, at);
    if (sec) |s| r.run(s);
}
fn killDummies(r: *c.Rig, n: usize, origin: c.Vec2, step: c.Vec2) void {
    for (0..n) |i| {
        const p = origin.add(step.mul(@floatFromInt(i)));
        const m_e = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = p, .prev = p }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 10, .max = 10 }, .stats = c.data.Stats{ .hp = 10 } });
        r.tick();
        r.g.hit(.{ .src = r.me, .dst = m_e, .amount = 100, .dtype = .true_damage });
        r.run(0.05);
    }
}
fn countYorickField(r: *const c.Rig, kind: c.field.Kind, slot: ?u8) u8 {
    var n: u8 = 0;
    for (r.g.fields.list) |f| if (f.kind == kind and f.left > 0 and (slot == null or (f.owner.eql(r.me) and f.slot == slot.?))) {
        n += 1;
    };
    return n;
}
test "yorick passive creates graves on kills up to max 4" {
    var r = try c.Rig.init(.yorick);
    defer r.deinit();
    killDummies(&r, 5, r.myPos().add(.{ .x = 120, .y = 0 }), .{ .x = 20, .y = 0 });
    try t.expectEqual(@as(u8, 4), c.dynConst(c.hero(r.g, r.me).?).u[0]);
}
test "yorick Q1 resets attack, empowers damage, heals missing HP, and Q2 awakens mist walkers" {
    var r = try rigYorick(160);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    killDummies(&r, 3, r.myPos().add(.{ .x = -120, .y = 0 }), .{ .x = 0, .y = 40 });
    try t.expectEqual(@as(u8, 3), c.dynConst(h).u[0]);
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp = my_hp.max * 0.4;
    const hp0 = my_hp.hp;
    const at = c.atk(r.g, r.me).?;
    at.cd = 0.9;
    goYorick(&r, 0, r.foePos(), null);
    try t.expect(at.cd <= 0 and empoweredAttack(h) and c.dynConst(h).u[0] == 3);
    const fhp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.5);
    r.stop();
    r.run(0.05);
    try t.expect(!empoweredAttack(h) and r.foeHp(r.foe) < fhp0 and my_hp.hp > hp0 + 100);
    goYorick(&r, 0, r.foePos(), 0.05);
    try t.expect(c.dynConst(h).u[0] == 0 and c.summon.countOwned(r.g, r.me, K.ghoul_tag) == 3);
}
test "yorick W telegraphs ring, then creates 4s ring wall, displaces rim, and traps enemies inside" {
    var r = try rigYorick(null);
    defer r.deinit();
    const foe_rim = r.g.heroes[1][1];
    r.maxLevel(foe_rim);
    const center = r.myPos().add(.{ .x = 350, .y = 0 });
    r.foeAt(center.x + 20, center.y);
    r.g.teleport(foe_rim, center.add(.{ .x = 185, .y = 0 }));
    r.tick();
    r.run(0.05);
    const rim0 = c.posOf(r.g, foe_rim).dist(center);
    goYorick(&r, 1, center, 0.30);
    try t.expect(r.hasFx(.telegraph_ring));
    r.run(0.70);
    try t.expect(countYorickField(&r, .terrain_wall, null) == 6 and countYorickField(&r, .arena_cage, null) == 1 and c.posOf(r.g, foe_rim).dist(center) > rim0 + 20);
    r.g.command(r.foe, .{ .move = center.add(.{ .x = 800, .y = 0 }) });
    r.run(1.0);
    try t.expect(r.foePos().dist(center) <= K.w_ring_r + 5);
    r.run(3.2);
    try t.expect(countYorickField(&r, .terrain_wall, null) == 0 and countYorickField(&r, .arena_cage, null) == 0);
}
test "yorick E lobs arc mist glob, deals max-hp magic damage, slows, shreds armor, hastes yorick, and directs summons" {
    var r = try rigYorick(500);
    defer r.deinit();
    spawnMistWalker(r.g, r.me, c.hero(r.g, r.me).?, 0, c.statsOf(r.g, r.me), r.myPos().add(.{ .x = 40, .y = 0 }));
    r.tick();
    const armor0 = c.st(r.g, r.foe).?.armor;
    const hp0 = r.foeHp(r.foe);
    const ghoul_e = c.summon.findOwned(r.g, r.me, K.ghoul_tag).?;
    goYorick(&r, 2, r.foePos(), 0.30);
    var pq = r.g.w.query(&.{.proj});
    try t.expect(while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).arc_h > 0) break true;
    } else false);
    r.run(0.45);
    try t.expect(r.foeHp(r.foe) < hp0 - 50 and r.hasBuff(r.foe, .slow) and c.st(r.g, r.foe).?.armor < armor0 * 0.80 and r.hasBuff(r.me, .ms) and c.ord(r.g, ghoul_e).?.target.eql(r.foe));
}
test "yorick R channels mist vortex, summons persistent Maiden with drain tether and up to 4 mist walkers" {
    var r = try rigYorick(400);
    defer r.deinit();
    goYorick(&r, 3, r.myPos().add(.{ .x = 200, .y = 0 }), 0.35);
    try t.expectEqual(@as(u8, 0), c.summon.countOwned(r.g, r.me, K.maiden_tag));
    r.run(0.50);
    try t.expect(c.summon.countOwned(r.g, r.me, K.maiden_tag) == 1 and c.summon.countOwned(r.g, r.me, K.ghoul_tag) == 4);
    const foe_hp0 = r.foeHp(r.foe);
    r.run(2.0);
    try t.expect(countYorickField(&r, .tether, 3) > 0);
    r.run(10.0);
    try t.expect(c.summon.countOwned(r.g, r.me, K.maiden_tag) == 1 and r.foeHp(r.foe) < foe_hp0);
}

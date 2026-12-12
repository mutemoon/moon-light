const c = @import("common.zig");

const K = .{ .q_rng = @as(f32, 900), .q_rad = @as(f32, 260), .q_spd = @as(f32, 1300), .w_rad = @as(f32, 800), .w_dur = @as(f32, 2.5), .e_rng = @as(f32, 1300), .e_spd = @as(f32, 1200), .e_w = @as(f32, 70), .r_rng = @as(f32, 1300), .r_spd = @as(f32, 1600), .r_w = @as(f32, 110), .tag_eq = @as(u8, 10), .tag_ew = @as(u8, 11), .tag_ee = @as(u8, 12), .tag_wh = @as(u8, 13), .tag_rw = @as(u8, 14), .tag_qd = @as(u8, 15) };

pub const def: c.data.HeroDef = .{
    .name = "萨勒芬妮",
    .title = "星籁歌姬",
    .role = "辅助 · 法师",
    .lore = "以共鸣歌声串联舞台与人群，用双重回响掌控消耗、保护与团战开团。",
    .passive = .{ "舞台存在感", "基础技能叠满 2 层回响后会再次释放；施法为自身与周围友军积攒音符，强化下次普攻射程并附带额外魔法伤害。" },
    .base = .{ .hp = 570, .mp = 450, .hp_regen = 5.5, .mp_regen = 8.0, .ad = 50, .armor = 26, .mr = 30, .attack_speed = 0.669, .ms = 330, .range = 525 },
    .per = .{ .hp = 104, .mp = 25, .hp_regen = 0.6, .mp_regen = 0.95, .ad = 3.0, .armor = 4.2, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1600,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{ .name = "高音", .desc = "向目标区域发射音符造成 60/85/110/135/160 (+50% 法强) 魔法伤害，按目标已损生命至多提升 75% 伤害。", .kind = .special, .style = .zone_magic, .cd = 8, .cd_per = 0.5, .mana = 60, .dmg = 60, .dmg_per = 25, .ap = 0.50, .dtype = .magic, .range = K.q_rng, .radius = K.q_rad, .speed = K.q_spd, .windup = 0.25, .recover = 0.15 },
        .{ .name = "环绕音效", .desc = "为自身提供 20% (+2%/100 法强) 移速与护盾，为周围友军提供 8% (+0.8%/100 法强) 移速与护盾；护盾结束时治疗周围友军。", .kind = .special, .style = .buff_shield, .cd = 22, .mana = 70, .range = K.w_rad, .radius = K.w_rad, .shield = 60, .shield_per = 20, .buff_dur = K.w_dur, .windup = 0.20, .recover = 0.10 },
        .{ .name = "节拍下降", .desc = "发射穿透音波造成 70/100/130/160/190 (+50% 法强) 魔法伤害并减速 99%；对已减速敌人变为禁锢。", .kind = .special, .style = .bolt_magic, .cd = 11, .cd_per = 0.5, .mana = 60, .dmg = 70, .dmg_per = 30, .ap = 0.50, .dtype = .magic, .range = K.e_rng, .radius = K.e_w, .speed = K.e_spd, .pierce = true, .windup = 0.25, .recover = 0.15 },
        .{ .name = "再来", .desc = "发射魅惑冲击波造成 150/200/250 (+40% 法强) 魔法伤害、魅惑 1.25/1.5/1.75 秒并施加递增减速，命中友军获得 4 层音符。", .kind = .special, .style = .ult_control, .cd = 160, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 50, .ap = 0.40, .dtype = .magic, .range = K.r_rng, .radius = K.r_w, .speed = K.r_spd, .pierce = true, .windup = 0.50, .recover = 0.20 },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const r: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[slot]) - 1);
    return ([4]f32{ 60.0 + 10.0 * r, 70.0 + 5.0 * r, 60.0, 100.0 })[slot];
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return @min(300.0, @as(f32, @floatFromInt(c.dynConst(h).u[1])) * 25.0);
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[1] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const notes = c.dynConst(h).u[1];
    if (notes == 0) return .{};
    return .{ .magic_bonus = @as(f32, @floatFromInt(notes)) * (c.effect.levelLerp(h.level, 5.0, 20.0) + 0.04 * c.statsOf(g, e).ap) };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const d = c.dyn(c.hero(g, e) orelse return);
    if (d.u[1] == 0) return;
    d.u[1] = 0;
    if (c.buf(g, e)) |b| b.remove(.empower);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    if (ctx.slot < 3) {
        const d = c.dyn(ctx.h);
        if (d.u[0] >= 2) {
            d.u[0] = 0;
            _ = c.spawnZone(ctx.g, ctx.e, ctx.cursor, 10, 0.35, .{ .slot = ctx.slot, .tag = K.tag_eq + ctx.slot, .no_vfx = true, .arm_t = @floatFromInt(rank) });
        } else d.u[0] += 1;
        grantNearbyNotes(ctx.g, ctx.e, ctx.h);
    }
    castSlot(ctx.g, ctx.e, rank, ctx.slot, ctx.cursor, ctx.stats, false);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, _: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability or flags.proc) return;
    const b = c.buf(g, dst) orelse return;
    _ = c.applyCc(g, src, dst, if (b.has(.slow)) .root else .slow, 1.25, if (b.has(.slow)) 1.0 else 0.99);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] > 0 and (if (c.buf(g, e)) |b| !b.has(.empower) else false)) d.u[1] = 0;
    if (h.cast.slot == 2 or h.cast.slot == 3) {
        const want: u8 = h.cast.slot + 1;
        if (d.u[2] != want) {
            d.u[2] = want;
            const my_pos = c.posOf(g, e);
            const cast_dir = c.dirTo(my_pos, h.cast.at);
            const ab = &def.abilities[h.cast.slot];
            const tel_col = if (h.cast.slot == 2) c.style.vfx_pal.ice else c.style.vfx_pal.aqua;
            g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = ab.range, .width = ab.radius, .dir = cast_dir.angle(), .to = my_pos.add(cast_dir.mul(ab.range)), .team = c.teamOf(g, e), .color = tel_col });
        }
    } else d.u[2] = 0;
    const st = c.statsOf(g, e);
    var eq = g.w.query(&.{ .unit, .buffs });
    while (eq.next()) |r| {
        if (!r.get(.unit).alive) continue;
        const b = r.get(.buffs);
        if (!b.has(.charm) or !b.has(.slow)) continue;
        const cdur = for (b.list) |x| {
            if (x.kind == .charm and x.src.eql(e) and x.time > 0) break @max(0.5, x.time);
        } else continue;
        for (&b.list) |*x| if (x.kind == .slow and x.src.eql(e) and x.time > 0) {
            x.value = @min(0.99, x.value + (0.59 / cdur) * c.dt);
        };
    }
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        if (f.tag == K.tag_rw) {
            stepRWave(g, e, h, f);
            continue;
        }
        if (f.left > 0.10) continue;
        const rank: u8 = @max(@as(u8, 1), @as(u8, @intFromFloat(f.arm_t)));
        const target = f.p;
        const tag = f.tag;
        const p2_ang = f.p2.angle();
        f.* = .{};
        if (g.aliveUnit(e) == null) continue;
        const my_p = c.posOf(g, e);
        const my_team = c.teamOf(g, e);
        if (tag >= K.tag_eq and tag <= K.tag_ee) {
            const slot = tag - K.tag_eq;
            grantNearbyNotes(g, e, h);
            g.emit(.{ .cast = .{ .src = e, .slot = slot, .p = my_p, .dir = c.dirTo(my_p, target).angle(), .a = &def.abilities[slot] } });
            castSlot(g, e, rank, slot, target, st, true);
        } else if (tag == K.tag_qd) {
            const base_dmg = 60.0 + 25.0 * @as(f32, @floatFromInt(rank - 1)) + 0.50 * st.ap;
            for (c.effect.queryCircle(g, e, my_team, target, K.q_rad, .{}).slice()) |dst| {
                var mult: f32 = 1.0;
                if (c.hp(g, dst)) |hp| mult = 1.0 + 0.75 * c.std.math.clamp((@max(0.0, hp.max - hp.hp) / @max(1.0, hp.max)) / 0.75, 0.0, 1.0);
                g.hit(.{ .src = e, .dst = dst, .amount = base_dmg * mult, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
            }
            g.emit(.{ .area = .{ .p = target, .dir = p2_ang, .radius = K.q_rad, .a = &def.abilities[0], .src = e } });
        } else if (tag == K.tag_wh) {
            const base_heal = 35.0 + 10.0 * @as(f32, @floatFromInt(rank - 1)) + 0.15 * st.ap;
            for (g.heroes[my_team]) |ally| {
                const ap = c.posOf(g, ally);
                if (g.aliveUnit(ally) == null or ap.dist(my_p) > K.w_rad) continue;
                const hp = c.hp(g, ally) orelse continue;
                _ = c.healUnit(g, e, ally, base_heal + @max(0.0, hp.max - hp.hp) * 0.06);
                g.emit(.{ .area = .{ .p = ap, .dir = 0, .radius = 120, .a = &def.abilities[1], .src = e, .variant = 2 } });
                if (!ally.eql(e)) if (g.fields.spawnTether(e, ally, my_team, my_p, 0, 0.42, 0, .magic)) |tidx| {
                    g.fields.list[tidx].slot = 1;
                    g.fields.list[tidx].resolve_pull = false;
                };
            }
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => c.aiLead(ctx, K.r_rng * 0.85, 0.2),
        2 => c.aiLead(ctx, K.e_rng * 0.90, 0.22),
        0 => c.aiLead(ctx, K.q_rng * 0.92, 0.18),
        1 => if (ctx.dist <= K.q_rng + 200 and (my_hp.hp < my_hp.max * 0.85 or for (ctx.g.heroes[c.teamOf(ctx.g, ctx.e)]) |ally| {
            if (!ally.eql(ctx.e) and ctx.g.aliveUnit(ally) != null and c.posOf(ctx.g, ally).dist(ctx.p) <= K.w_rad) if (c.hp(ctx.g, ally)) |ahp| if (ahp.hp < ahp.max * 0.85) break true;
        } else false)) ctx.cast(ctx.p) else false,
        else => false,
    };
}

fn addNotes(g: *c.Game, e: c.Entity, h: *c.comp.Hero, gain: u8) void {
    const d = c.dyn(h);
    d.u[1] = @min(@as(u8, 20), d.u[1] +| gain);
    c.addBuff(g, e, .{ .kind = .empower, .value = 1, .time = 6.0, .src = e });
}
fn grantNearbyNotes(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    var gained: u8 = 1;
    for (g.heroes[c.teamOf(g, e)]) |ally| if (!ally.eql(e) and g.aliveUnit(ally) != null and c.posOf(g, ally).dist(c.posOf(g, e)) <= K.w_rad) {
        gained +|= 1;
    };
    addNotes(g, e, h, gained);
}
fn castSlot(g: *c.Game, e: c.Entity, rank: u8, slot: u8, cursor: c.Vec2, st: c.data.Stats, echo: bool) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const rf: f32 = @floatFromInt(rank - 1);
    switch (slot) {
        0 => {
            const delta = cursor.sub(p);
            const l = delta.len();
            const center = if (l <= K.q_rng or l < 1e-4) cursor else p.add(delta.mul(K.q_rng / l));
            const dir = c.dirTo(p, center);
            const dist = @max(10.0, p.dist(center));
            const flight_t = @max(0.18, dist / K.q_spd);
            _ = c.spawnLinear(g, e, cursor, &def.abilities[0], 0, .{ .start = p, .dir = dir, .speed = dist / flight_t, .range = dist, .width = 24, .flags = .{ .ability = true }, .no_collide = true, .blockable = false, .reflectable = false, .arc_h = 1.35, .vfx_slot = 0, .color = c.style.vfx_pal.ice });
            g.fx(center, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = K.q_rad, .inner = 0, .team = team, .color = c.style.vfx_pal.ice });
            if (c.spawnZone(g, e, center, K.q_rad, flight_t + 0.10, .{ .slot = 0, .tag = K.tag_qd, .no_vfx = true, .arm_t = @floatFromInt(rank) })) |f| f.p2 = dir;
        },
        1 => {
            const shield_val = 60.0 + 20.0 * rf + 0.20 * st.ap;
            shieldUnitWithSrc(g, e, e, shield_val, K.w_dur);
            c.addBuff(g, e, .{ .kind = .ms, .value = 0.20 + 0.02 * (st.ap / 100.0), .time = K.w_dur, .src = e });
            for (g.heroes[team]) |ally| {
                if (ally.eql(e) or g.aliveUnit(ally) == null or c.posOf(g, ally).dist(p) > K.w_rad) continue;
                shieldUnitWithSrc(g, e, ally, shield_val, K.w_dur);
                c.addBuff(g, ally, .{ .kind = .ms, .value = 0.08 + 0.008 * (st.ap / 100.0), .time = K.w_dur, .src = e });
            }
            _ = c.spawnZone(g, e, p, K.w_rad, K.w_dur + 0.10, .{ .slot = 1, .tag = K.tag_wh, .no_vfx = true, .arm_t = @floatFromInt(rank) });
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = K.w_rad, .a = &def.abilities[1], .src = e, .variant = @intFromBool(echo) } });
        },
        2 => _ = c.spawnLinear(g, e, cursor, &def.abilities[2], 70.0 + 30.0 * rf + 0.50 * st.ap, .{ .speed = K.e_spd, .range = K.e_rng, .width = K.e_w, .pierce = true, .vfx_slot = 2, .color = c.style.vfx_pal.ice }),
        3 => {
            const dir = c.dirTo(p, cursor);
            const proj_ent = c.spawnLinear(g, e, cursor, &def.abilities[3], 0, .{ .start = p, .dir = dir, .speed = K.r_spd, .range = K.r_rng, .width = K.r_w, .pierce = true, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 3, .color = c.style.vfx_pal.rose });
            if (c.spawnZone(g, e, p, K.r_w, K.r_rng / K.r_spd + 0.25, .{ .dmg = 150.0 + 50.0 * rf + 0.40 * st.ap, .slot = 3, .tag = K.tag_rw, .no_vfx = true, .arm_t = -80.0, .cc_dur = 1.25 + 0.25 * rf })) |f| {
                f.anchor_ent = proj_ent;
                f.p2 = dir;
                f.offset = .{ .x = K.r_rng, .y = K.r_rng * 3.0 };
            }
        },
        else => {},
    }
}
fn shieldUnitWithSrc(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = c.buf(g, dst) orelse return;
    const amp: f32 = if (c.hero(g, dst)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .dur = dur, .src = src });
    if (c.hp(g, dst)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}
fn stepRWave(g: *c.Game, e: c.Entity, h: *c.comp.Hero, f: *c.field.Field) void {
    if (g.aliveUnit(e) == null) {
        f.* = .{};
        return;
    }
    const prev_d = f.arm_t;
    const next_d = @min(f.offset.x, @max(0.0, prev_d) + K.r_spd * c.dt);
    var extended = false;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure() or c.kits.realmIsolated(g, e, r.e)) continue;
        const rel = r.get(.pos).p.sub(f.p);
        const along = rel.dot(f.p2);
        if (along < prev_d or along >= next_d or @abs(rel.dot(c.Vec2.init(-f.p2.y, f.p2.x))) > f.radius + u.radius) continue;
        if (u.team == f.team) {
            if (u.kind == .hero and !r.e.eql(e)) {
                addNotes(g, e, h, 4);
                g.emit(.{ .area = .{ .p = r.get(.pos).p, .dir = f.p2.angle(), .radius = 120, .a = &def.abilities[3], .src = e, .variant = 2 } });
                extended = true;
            }
            continue;
        }
        if (!g.targetable(r.e, f.team)) continue;
        if (c.buf(g, r.e)) |b| if (for (b.list) |x| {
            if (x.kind == .charm and x.src.eql(e) and x.time > 0) break true;
        } else false) continue;
        g.hit(.{ .src = e, .dst = r.e, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_control });
        _ = c.applyCc(g, e, r.e, .charm, f.cc_dur, 1.0);
        _ = c.applyCc(g, e, r.e, .slow, f.cc_dur, 0.40);
        g.emit(.{ .area = .{ .p = r.get(.pos).p, .dir = f.p2.angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 1 } });
        if (u.kind == .hero) extended = true;
    }
    if (extended and next_d + K.r_rng > f.offset.x and f.offset.x < f.offset.y) {
        f.offset.x = @min(f.offset.y, next_d + K.r_rng);
        const rem = f.offset.x - next_d;
        f.left = @max(f.left, rem / K.r_spd + 0.25);
        if (!f.anchor_ent.isNone()) if (g.w.get(f.anchor_ent, .proj)) |pr| {
            pr.left = @max(pr.left, rem);
        };
    }
    f.arm_t = next_d;
    if (next_d >= f.offset.x) f.* = .{};
}

fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
fn hasFxDim(r: *const c.Rig, kind: c.comp.FxKind, radius: f32) bool {
    var q = r.g.w.query(&.{.fx});
    while (q.next()) |fr| if (fr.get(.fx).kind == kind and fr.get(.fx).radius == radius) return true;
    return false;
}

test "seraphine Q missing-hp amp and Echo double cast" {
    var r = try c.Rig.init(.seraphine);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    h.mp = 9999;
    r.maxFoe();
    r.foeAt(6900, 7000);
    const fhp = c.hp(r.g, r.foe).?;
    const full0 = fhp.hp;
    go(&r, 0, 6900, 0.35);
    try expect(hasFxDim(&r, .telegraph_ring, K.q_rad));
    r.run(0.50);
    const dmg_full = full0 - fhp.hp;
    try expect(dmg_full > 50);
    fhp.hp = fhp.max * 0.20;
    h.cd[0] = 0;
    const low0 = fhp.hp;
    go(&r, 0, 6900, 0.85);
    try expect(low0 - fhp.hp > dmg_full * 1.4 and c.dynConst(h).u[0] == 2);
    fhp.hp = fhp.max;
    h.cd[0] = 0;
    const echo0 = fhp.hp;
    go(&r, 0, 6900, 1.15);
    try expect(c.dynConst(h).u[0] == 0 and echo0 - fhp.hp > dmg_full * 1.8);
}
test "seraphine E slows then Echo E roots, W shields and heals, R charms and grants notes" {
    var r = try c.Rig.init(.seraphine);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    h.mp = 9999;
    r.maxFoe();
    r.foeAt(6900, 7000);
    r.g.teleport(r.ally, .{ .x = 6550, .y = 7000 });
    r.tick();
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp = my_hp.max * 0.6;
    go(&r, 0, 6900, 0.8);
    go(&r, 1, 6400, 0.4);
    try expect(my_hp.shield > 0 and c.dynConst(h).u[0] == 2);
    go(&r, 2, 6900, 0.12);
    try expect(hasFxDim(&r, .telegraph_rect, K.e_rng));
    r.run(1.1);
    try expect(r.hasBuff(r.foe, .root));
    const hp_pre_heal = my_hp.hp;
    r.run(2.0);
    try expect(my_hp.hp > hp_pre_heal and h.healing_done > 40);
    c.dyn(h).u[1] = 0;
    go(&r, 3, 6900, 0.15);
    try expect(hasFxDim(&r, .telegraph_rect, K.r_rng));
    r.run(1.15);
    try expect(c.dynConst(h).u[1] >= 4 and r.hasBuff(r.foe, .charm));
}

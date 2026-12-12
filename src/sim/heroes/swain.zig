const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 725), .q_hw = @as(f32, 34), .w_r = @as(f32, 325), .w_del = @as(f32, 1.5), .w_vis = @as(f32, 2.0), .e_r = @as(f32, 850), .e_spd = @as(f32, 1150), .e_w = @as(f32, 85), .e_det = @as(f32, 175), .e_root = @as(f32, 1.5), .e_pull = @as(f32, 260), .r_r = @as(f32, 650), .frag_dur = @as(f32, 16.0), .frag_hp = @as(f32, 15.0) };

pub const def: c.data.HeroDef = .{
    .name = "斯维因",
    .title = "诺克萨斯统领",
    .role = "法师",
    .lore = "执掌暗影恶魔之力的诺克萨斯统领，收集灵魂碎片强化躯体，并以恶魔升华主宰战场。",
    .passive = .{ "饥饿之鸦", "敌人死亡时掉落持续16秒的灵魂碎片，收集后回复6%最大生命值并永久+15最大生命值；W与E命中敌方英雄亦可夺取碎片。" },
    .base = .{ .hp = 595, .mp = 468, .hp_regen = 1.4, .mp_regen = 2.0, .ad = 58, .armor = 26, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 525 },
    .per = .{ .hp = 99, .mp = 29, .hp_regen = 0.14, .mp_regen = 0.16, .ad = 2.7, .armor = 5.2, .mr = 1.3, .as_pct = 0.021 },
    .projectile_speed = 1800,
    .visual_base = .mordekaiser,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .riftmaker, .rylais, .zhonyas, .spirit_visage },
    .abilities = .{
        .{ .name = "死亡之手", .desc = "释放五道邪能冲击波造成魔法伤害；命中同一目标的后续冲击波额外造成25%伤害", .kind = .special, .style = .bolt_magic, .cd = 7, .cd_per = 1, .mana = 40, .dmg = 60, .dmg_per = 30, .ap = 0.45, .dtype = .magic, .range = K.q_r, .radius = 0.4, .windup = 0.25, .recover = 0.15 },
        .{ .name = "帝国视界", .desc = "在目标位置召唤恶魔之眼提供2秒视野，1.5秒后造成魔法伤害并减速50%", .kind = .special, .style = .zone_magic, .cd = 22, .cd_per = 1, .mana = 60, .dmg = 70, .dmg_per = 35, .ap = 0.60, .dtype = .magic, .range = 5500, .radius = K.w_r, .delay = K.w_del, .cc = .slow, .cc_amt = 0.50, .cc_dur = 1.5, .windup = 0.25, .recover = 0.15 },
        .{ .name = "永动", .desc = "发射折返恶魔波浪，折返命中时造成魔法伤害并束缚1.5秒；重施可将受控敌人拉回", .kind = .special, .style = .ult_control, .cd = 12, .cd_per = 0.5, .mana = 50, .dmg = 90, .dmg_per = 40, .ap = 0.70, .dtype = .magic, .range = K.e_r, .radius = K.e_w, .speed = K.e_spd, .cc = .root, .cc_dur = K.e_root, .windup = 0.25, .recover = 0.15 },
        .{ .name = "恶魔升华", .desc = "释放恶魔之力持续伤害周围敌人并治疗自身，直到恶魔能量耗尽；参与击杀可延长持续时间", .kind = .special, .style = .ult_burst, .cd = 120, .mana = 100, .dmg = 7.5, .dmg_per = 5.0, .ap = 0.02, .dtype = .magic, .range = K.r_r, .radius = K.r_r, .windup = 0.2, .recover = 0.1 },
    },
};

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.hp += c.dynConst(h).perm_f;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const d = c.dynConst(h);
    if ((slot == 2 and d.recast.active()) or (slot == 3 and d.u[0] == 1)) return 0;
    return c.manaLinear(h.rank[slot], ([4]f32{ 40, 60, 50, 100 })[slot], ([4]f32{ 5, 5, 5, 0 })[slot]);
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return !(slot == 3 and c.dynConst(h).u[0] == 1);
}
fn spawnSlotTether(g: *c.Game, e: c.Entity, dst: c.Entity, team: u8, p: c.Vec2, rng: f32, dur: f32, slot: u8) void {
    if (g.fields.allocSlot()) |fi| g.fields.list[fi] = .{ .kind = .tether, .owner = e, .target = dst, .team = team, .p = p, .radius = rng, .left = dur, .dur = dur, .slot = slot, .resolve_pull = false, .follow_owner = true };
}
fn pullTarget(g: *c.Game, e: c.Entity, team: u8, my_pos: c.Vec2, dst: c.Entity) bool {
    c.displaceUnit(g, dst, my_pos, -K.e_pull);
    spawnSlotTether(g, e, dst, team, my_pos, 1500, 0.30, 2);
    return if (c.unit(g, dst)) |u| u.kind == .hero else false;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    if (slot == 3 and d.u[0] == 1) {
        if (d.f[9] < 1.0) return false;
        detonateR(g, e, d, c.posOf(g, e));
        return true;
    }
    if (slot != 2 or !d.recast.active()) return false;
    const my_pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const primary = d.ent[1];
    var pulled_hero = false;
    g.fields.clearSlot(g, e, 2);
    if (!primary.isNone() and g.aliveUnit(primary) != null) pulled_hero = pullTarget(g, e, team, my_pos, primary);
    for (c.effect.queryCircle(g, e, team, my_pos, 1100, .{}).slice()) |dst| {
        if (dst.eql(primary)) continue;
        const rooted = for ((c.buf(g, dst) orelse continue).list) |x| {
            if (x.kind == .root and x.time > 0 and x.src.eql(e)) break true;
        } else false;
        if (rooted and pullTarget(g, e, team, my_pos, dst)) pulled_hero = true;
    }
    if (pulled_hero and !primary.isNone()) dropFragment(g, h, c.posOf(g, primary));
    h.cd[2] = @max(0.0, d.recast.full_cd - d.recast.elapsed);
    h.cd_max[2] = @max(1.0, d.f[11]);
    d.recast.reset();
    d.ent[1] = .none;
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const ang = c.dirTo(p, ctx.cursor).angle();
            var ents: [32]c.Entity = @splat(.none);
            var cnts: [32]u8 = @splat(0);
            var n: usize = 0;
            for (0..5) |i| for (c.effect.queryRect(ctx.g, ctx.e, team, p, ang + (@as(f32, @floatFromInt(i)) - 2.0) * 0.16, K.q_r, K.q_hw, .{}).slice()) |dst| for (ents[0..n], cnts[0..n]) |seen, *cnt| {
                if (seen.eql(dst)) {
                    cnt.* +|= 1;
                    break;
                }
            } else if (n < ents.len) {
                ents[n] = dst;
                cnts[n] = 1;
                n += 1;
            };
            for (0..n) |i| ctx.g.hit(.{ .src = ctx.e, .dst = ents[i], .amount = ctx.dmg * (1.0 + 0.25 * @as(f32, @floatFromInt(cnts[i] - 1))), .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            ctx.g.emit(.{ .area = .{ .p = p, .dir = ang, .radius = K.q_r, .a = ctx.spell.def, .src = ctx.e } });
        },
        1 => {
            const max_r = c.manaLinear(ctx.spell.rank, 5500, 500);
            const delta = ctx.cursor.sub(p);
            const dist = delta.len();
            const target_p = if (dist > max_r and dist > 1e-4) p.add(delta.mul(max_r / dist)) else ctx.cursor;
            d.pt[3] = target_p;
            d.f[2..4].* = .{ K.w_del, ctx.dmg };
            d.f[8] = K.w_vis;
            _ = c.spawnZone(ctx.g, ctx.e, target_p, K.w_r, K.w_del, .{ .slot = 1, .tag = 1 });
            ctx.g.fx(target_p, .{ .kind = .telegraph_ring, .dur = K.w_del, .radius = K.w_r, .team = team, .color = ctx.spell.def.color });
        },
        2 => {
            d.f[10..12].* = .{ ctx.dmg, ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats) };
            d.ent[1] = .none;
            const proj = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .speed = K.e_spd, .range = K.e_r, .width = K.e_w, .return_dmg = ctx.dmg, .dtype = .magic, .return_dtype = .magic });
            if (ctx.g.w.get(proj, .proj)) |pr| pr.nhits = @intCast(pr.hits.len);
            d.ent[0] = proj;
        },
        3 => {
            d.u[0..3].* = .{ 1, ctx.spell.rank, 0 };
            d.f[0..2].* = .{ 100.0, 0.0 };
            d.f[9] = 0.0;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            _ = c.spawnZone(ctx.g, ctx.e, p, K.r_r, 12.0, .{ .slot = 3, .tag = 3, .follow_owner = true });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    for (0..3) |i| {
        if (d.f[4 + i] <= 0) continue;
        d.f[4 + i] -= c.dt;
        revealArea(g, e, team, d.pt[i], 280.0, 0.2);
        if (d.pt[i].dist(my_pos) <= 260.0) {
            d.f[4 + i] = 0;
            d.perm_f += K.frag_hp;
            d.perm_u +|= 1;
            if (c.hp(g, e)) |hp| {
                hp.max += K.frag_hp;
                _ = c.healUnit(g, e, e, hp.max * 0.06);
            }
            if (d.u[0] == 1) d.f[0] = @min(100.0, d.f[0] + 15.0);
        }
    }
    if (d.f[8] > 0) {
        c.tickDown(&d.f[8], c.dt);
        revealArea(g, e, team, d.pt[3], K.w_r + 50, 0.25);
    }
    if (c.tickWindow(&d.f[2])) {
        d.f[8] = K.w_vis;
        var hit_hero = false;
        for (c.effect.queryCircle(g, e, team, d.pt[3], K.w_r, .{}).slice()) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = d.f[3], .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
            _ = c.applyCc(g, e, dst, .slow, 1.5, 0.50);
            if (c.unit(g, dst)) |u| {
                u.reveal = @max(u.reveal, K.w_vis);
                hit_hero = hit_hero or u.kind == .hero;
            }
        }
        if (hit_hero) dropFragment(g, h, d.pt[3]);
        g.emit(.{ .area = .{ .p = d.pt[3], .dir = 0, .radius = K.w_r, .a = &def.abilities[1], .src = e } });
    }
    if (!d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .proj)) |p| {
            if (p.mode == .boomerang_back and p.vfx_variant == 0) p.vfx_variant = 1;
            if (p.mode == .boomerang_back and p.nhits > 0) {
                const first = p.hits[0];
                const center = c.posOf(g, first);
                for (c.effect.queryCircle(g, e, team, center, K.e_det, .{}).slice()) |dst| {
                    if (!for (p.hits[0..p.nhits]) |s| {
                        if (s.eql(dst)) break true;
                    } else false) g.hit(.{ .src = e, .dst = dst, .amount = d.f[10], .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                    _ = c.applyCc(g, e, dst, .root, K.e_root, 0);
                }
                d.ent[1] = first;
                g.w.kill(d.ent[0]);
                d.ent[0] = .none;
                d.recast.arm(d.f[11], K.e_root, 2);
                h.cd[2] = 0;
                g.emit(.{ .area = .{ .p = center, .dir = c.dirTo(c.posOf(g, e), center).angle(), .radius = K.e_det, .a = &def.abilities[2], .src = e } });
            }
        } else d.ent[0] = .none;
    }
    if (d.recast.tick(c.dt)) |cd| {
        h.cd[2] = @max(0.0, cd - K.e_root);
        d.ent[1] = .none;
    }
    if (d.u[0] == 0) return;
    if (g.aliveUnit(e) == null) return clearR(g, e, d);
    d.f[9] += c.dt;
    if (d.u[2] == 0 and d.f[9] >= 1.0) d.u[2] = 1;
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.slot == 3) {
        f.left = 2.0;
    };
    const targets = c.effect.queryCircle(g, e, team, my_pos, K.r_r, .{});
    var has_hero = false;
    for (targets.slice()) |dst| {
        for (&g.fields.list) |*f| {
            if (f.kind == .tether and f.owner.eql(e) and f.slot == 3 and f.target.eql(dst) and f.left > 0) {
                f.left = 0.35;
                break;
            }
        } else spawnSlotTether(g, e, dst, team, my_pos, K.r_r, 0.35, 3);
        if (c.unit(g, dst)) |u| has_hero = has_hero or u.kind == .hero;
    }
    d.f[0] -= (if (has_hero) @as(f32, 10.0) else 15.0) * c.dt;
    d.f[1] -= c.dt;
    if (d.f[1] <= 0) {
        d.f[1] += 0.25;
        const st = c.st(g, e).?.*;
        const r_step: f32 = @floatFromInt(@max(@as(u8, 1), d.u[1]) - 1);
        const heal_t = 7.5 + 7.5 * r_step + 0.025 * st.ap + 0.0075 * @max(0.0, st.hp - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1))));
        for (targets.slice()) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = 7.5 + 5.0 * r_step + 0.02 * st.ap, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
            _ = c.healUnit(g, e, e, if ((c.unit(g, dst) orelse continue).kind == .hero) heal_t else heal_t * 0.20);
        }
    }
    if (d.f[0] <= 0) detonateR(g, e, d, my_pos);
}
fn clearR(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    g.fields.clearSlot(g, e, 3);
    d.u[0] = 0;
    d.u[2] = 0;
    d.f[0] = 0;
    d.f[9] = 0;
}
fn detonateR(g: *c.Game, e: c.Entity, d: *c.kits.DynState, my_pos: c.Vec2) void {
    _ = c.circleHit(g, e, my_pos, K.r_r, &def.abilities[3], 150.0 + 75.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[1]) - 1)) + 0.60 * c.statsOf(g, e).ap, .{ .kind = .slow, .dur = 1.5, .amt = 0.60 }, .{});
    g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = K.r_r, .a = &def.abilities[3], .src = e } });
    clearR(g, e, d);
}
pub fn onKill(g: *c.Game, _: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind != .hero) dropFragment(g, kh, c.posOf(g, victim));
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const kh = c.hero(g, killer) orelse return;
    dropFragment(g, kh, c.posOf(g, victim));
    if (c.dyn(kh).u[0] == 1) c.dyn(kh).f[0] = @min(100.0, c.dyn(kh).f[0] + 50.0);
}
fn dropFragment(g: *c.Game, h: *c.comp.Hero, p: c.Vec2) void {
    const d = c.dyn(h);
    var slot: usize = 0;
    for (0..3) |i| {
        if (d.f[4 + i] <= 0) {
            slot = i;
            break;
        }
        if (d.f[4 + i] < d.f[4 + slot]) slot = i;
    }
    d.pt[slot] = p;
    d.f[4 + slot] = K.frag_dur;
    g.fx(p, .{ .kind = .burst, .dur = 0.4, .radius = 70, .color = c.data.hero(h.kind).color });
}
fn revealArea(g: *c.Game, src: c.Entity, team: u8, center: c.Vec2, radius: f32, dur: f32) void {
    for (c.effect.queryCircle(g, src, team, center, radius, .{}).slice()) |dst| if (c.unit(g, dst)) |u| {
        u.reveal = @max(u.reveal, dur);
    };
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => d.u[0] == 0 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85 or ctx.dist <= 450) and c.aiSelf(ctx, K.r_r * 0.92),
        2 => if (d.recast.active()) ctx.cast(ctx.tp) else c.aiLead(ctx, K.e_r * 0.92, 0.2),
        0 => c.aiLead(ctx, K.q_r * 0.92, 0.1),
        1 => (ctx.dist > 350 or ctx.ehp.hp < ctx.ehp.max * 0.7) and c.aiLead(ctx, @min(c.manaLinear(ctx.h.rank[1], 5500, 500), 2000), 0.6),
        else => c.standardAiCombo(ctx),
    };
}

const t = c.std.testing;
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) f32 {
    const hp0 = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    r.cast(slot, at);
    r.run(sec);
    return hp0;
}
fn hasArea(g: *c.Game, st_kind: c.data.Style) bool {
    for (g.events.items) |ev| if (ev == .area and ev.area.a.style == st_kind) return true;
    return false;
}
fn hasField(g: *c.Game, kind: c.field.Kind, slot: u8, pull: ?bool) bool {
    for (g.fields.list) |f| if (f.kind == kind and f.slot == slot and f.left > 0 and (pull == null or f.resolve_pull == pull.?)) return true;
    return false;
}
test "Swain passive Soul Fragments heal and grant permanent max HP" {
    var r = try c.Rig.init(.swain);
    defer r.deinit();
    r.fullMp();
    const h = c.hero(r.g, r.me).?;
    const mhp = c.hp(r.g, r.me).?;
    const base_max = mhp.max;
    const creep = r.g.spawnMinion(.melee, 1, 1, r.myPos().add(.{ .x = 120, .y = 0 }), false);
    r.tick();
    mhp.hp = base_max * 0.5;
    _ = castRun(&r, 0, c.posOf(r.g, creep), 0.5);
    if (r.g.aliveUnit(creep) != null) r.g.hit(.{ .src = r.me, .dst = creep, .amount = 5000, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.25);
    try t.expect(c.dynConst(h).perm_u >= 1 and c.dynConst(h).perm_f >= K.frag_hp and mhp.max > base_max and mhp.hp > base_max * 0.5);
}
test "Swain Q deals multi-bolt bonus damage and W delays, damages, and slows" {
    var r = try c.Rig.init(.swain);
    defer r.deinit();
    r.fullMp();
    const my_pos = r.myPos();
    r.foeAt(my_pos.x + 160, my_pos.y);
    const hp0 = castRun(&r, 0, r.foePos(), 0.5);
    try t.expect(hp0 - r.foeHp(r.foe) > 150 and hasArea(r.g, .bolt_magic));
    r.run(0.2);
    const far_pos = my_pos.add(.{ .x = 900, .y = 900 });
    r.foeAt(far_pos.x, far_pos.y);
    const hp_pre_w = castRun(&r, 1, far_pos, 0.4);
    try t.expect(r.hasFx(.telegraph_ring) and hasField(r.g, .ground_zone, 1, null));
    r.run(0.6);
    try t.expect(!r.hasBuff(r.foe, .slow));
    r.run(0.9);
    try t.expect(r.foeHp(r.foe) < hp_pre_w and r.hasBuff(r.foe, .slow) and c.dynConst(c.hero(r.g, r.me).?).f[8] > 1.5 and hasArea(r.g, .zone_magic));
}
test "Swain E boomerang roots on return and E2 recasts pull" {
    var r = try c.Rig.init(.swain);
    defer r.deinit();
    r.fullMp();
    const h = c.hero(r.g, r.me).?;
    const my_pos = r.myPos();
    r.foeAt(my_pos.x + 500, my_pos.y);
    const hp0 = castRun(&r, 2, my_pos.add(.{ .x = 800, .y = 0 }), 1.45);
    r.g.w.flush();
    try t.expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .root) and c.dynConst(h).recast.active() and hasArea(r.g, .ult_control));
    const dist0 = r.foePos().dist(my_pos);
    _ = castRun(&r, 2, r.foePos(), 0.1);
    try t.expect(hasField(r.g, .tether, 2, false));
    r.run(0.25);
    try t.expect(r.foePos().dist(my_pos) < dist0 - 150 and !c.dynConst(h).recast.active());
}
test "Swain R Demonic Ascension drains nearby enemies, heals Swain, and recasts Demonflare" {
    var r = try c.Rig.init(.swain);
    defer r.deinit();
    r.fullMp();
    const h = c.hero(r.g, r.me).?;
    const my_pos = r.myPos();
    r.foeAt(my_pos.x + 300, my_pos.y);
    const mhp = c.hp(r.g, r.me).?;
    mhp.hp = mhp.max * 0.4;
    const swain_hp0 = mhp.hp;
    const foe_hp0 = castRun(&r, 3, my_pos, 1.5);
    try t.expect(c.dynConst(h).u[0] == 1 and c.dynConst(h).u[2] == 1 and r.foeHp(r.foe) < foe_hp0 and mhp.hp > swain_hp0 and hasField(r.g, .ground_zone, 3, null) and hasField(r.g, .tether, 3, false));
    const foe_hp_pre = castRun(&r, 3, my_pos, 0.2);
    try t.expect(c.dynConst(h).u[0] == 0 and c.dynConst(h).u[2] == 0 and !hasField(r.g, .ground_zone, 3, null) and !hasField(r.g, .tether, 3, null));
    try t.expect(r.foeHp(r.foe) < foe_hp_pre and r.hasBuff(r.foe, .slow) and hasArea(r.g, .ult_burst));
}

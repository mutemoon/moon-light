const c = @import("common.zig");
pub const def: c.data.HeroDef = .{
    .name = "纳尔",
    .title = "迷失之牙",
    .role = "战士 / 坦克",
    .lore = "从远古冰封中苏醒的约德尔人，平时灵活敏捷，怒气满值时化身为暴怒的巨兽撕裂阵型。",
    .passive = .{ "狂怒基因", "攻击与受击积累怒气；满怒时施法或4秒后变身巨型纳尔（持续15秒并获得额外生命与双抗），结束后进入12秒疲惫期。" },
    .base = .{ .hp = 540, .mp = 100, .hp_regen = 0.9, .mp_regen = 0, .ad = 60, .armor = 32, .mr = 30, .attack_speed = 0.625, .ms = 335, .range = 400 },
    .per = .{ .hp = 86, .mp = 0, .hp_regen = 0.13, .ad = 3.3, .armor = 3.84, .mr = 1.35, .as_pct = 0.045 },
    .projectile_speed = 1600,
    .visual_base = .sett,
    .resource = .fury,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .steelcaps, .trinity_force, .black_cleaver, .steraks_gage, .deaths_dance, .jaksho },
    .abilities = .{
        .{ .name = "投掷回旋镖", .desc = "投出回旋镖对沿途敌人造成物理伤害与减速后飞回；接住回旋镖返还45%冷却。", .kind = .special, .style = .bolt_phys, .cd = 16, .cd_per = 1.5, .mana = 0, .dmg = 5, .dmg_per = 40, .ad = 1.15, .dtype = .physical, .range = 1125, .radius = 55, .speed = 1400, .windup = 0.25, .recover = 0.05, .cc = .slow, .cc_amt = 0.25, .cc_dur = 2.0 },
        .{ .name = "亢奋", .desc = "被动：每3次普攻或技能命中同一目标造成目标最大生命值魔法伤害并获得移速爆发。", .kind = .special, .style = .buff_haste, .cd = 0, .mana = 0, .dmg = 0, .dmg_per = 10, .ap = 1.0, .dtype = .magic },
        .{ .name = "跳跃", .desc = "跳向目标地点获得6秒攻速；若落点命中单位则向前二次弹跳并对落点范围造成伤害。", .kind = .special, .style = .dash_strike, .cd = 22, .cd_per = 2.5, .mana = 0, .dmg = 50, .dmg_per = 25, .dtype = .physical, .range = 475, .radius = 150, .speed = 950, .recover = 0.05, .buff_dur = 6.0 },
        .{ .name = "呐啊！", .desc = "被动提升亢奋移速加成；满怒变身巨型纳尔后可主动将周围敌人砸向指针方向。", .kind = .special, .style = .ult_control, .cd = 90, .cd_per = 30, .mana = 0, .range = 475, .radius = 475 },
    },
    .alt_abilities = .{
        .{ .name = "投掷巨石", .desc = "砸出巨石并在命中后爆裂，对范围敌人造成高额物理伤害与减速。", .kind = .special, .style = .bolt_phys, .cd = 16, .cd_per = 1.5, .mana = 0, .dmg = 25, .dmg_per = 45, .ad = 1.40, .dtype = .physical, .range = 1150, .radius = 70, .explode = 210, .speed = 1400, .windup = 0.35, .recover = 0.10, .cc = .slow, .cc_amt = 0.35, .cc_dur = 2.0 },
        .{ .name = "痛殴", .desc = "重锤前方直线区域造成物理伤害并眩晕1.25秒。", .kind = .special, .style = .ult_control, .cd = 7, .mana = 0, .dmg = 25, .dmg_per = 30, .ad = 1.0, .dtype = .physical, .range = 550, .radius = 110, .windup = 0.45, .recover = 0.10, .cc = .stun, .cc_amt = 1.0, .cc_dur = 1.25 },
        .{ .name = "碾压", .desc = "跃起猛砸目标地点，对275范围内敌人造成物理伤害与减速。", .kind = .special, .style = .dash_strike, .cd = 22, .cd_per = 2.5, .mana = 0, .dmg = 80, .dmg_per = 35, .dtype = .physical, .range = 600, .radius = 275, .speed = 1000, .windup = 0.15, .recover = 0.10, .cc = .slow, .cc_amt = 0.35, .cc_dur = 2.0 },
        .{ .name = "呐啊！", .desc = "将周围所有敌人向指针方向甩飞并减速；撞击地形墙壁的敌人将被眩晕并承受额外伤害。", .kind = .special, .style = .ult_control, .cd = 90, .cd_per = 30, .mana = 0, .dmg = 200, .dmg_per = 100, .ad = 0.80, .ap = 0.50, .dtype = .physical, .range = 475, .radius = 475, .windup = 0.25, .recover = 0.15, .cc = .slow, .cc_amt = 0.45, .cc_dur = 2.5 },
    },
    .alt_form = .{ .range_delta = -325, .proj_speed = 0, .stats = .{ .hp = 350, .ad = 35, .armor = 30, .mr = 30, .ms = -15 } },
};

fn levelTier(level: u8) f32 {
    return if (level >= 11) 2.0 else if (level >= 6) 1.0 else 0.0;
}
fn grantHyperMs(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) void {
    c.addMs(g, e, 0.20 + 0.20 * @as(f32, @floatFromInt(@min(h.rank[3], 3))), 3.0, true);
}
fn clearHyper(d: *c.kits.DynState, i: usize) void {
    d.ent[1 + i] = .none;
    d.u[3 + i] = 0;
    d.f[4 + i] = 0;
}
fn addRage(h: *c.comp.Hero, amount: f32) void {
    const d = c.dyn(h);
    if (h.spell.form != 0 or d.f[2] > 0) return;
    d.f[3] = 13.0;
    d.f[7] = 2.0;
    h.mp = @min(100.0, h.mp + amount);
    if (h.mp >= 100.0 and d.f[0] <= 0) d.f[0] = 4.0;
}
fn setMegaForm(g: *c.Game, e: c.Entity, h: *c.comp.Hero, mega: bool) void {
    if ((h.spell.form == 1) == mega) return;
    const d = c.dyn(h);
    d.f[1] = if (mega) 15.0 else 0;
    d.f[7] = 0;
    d.u[6..8].* = .{ 0, @intFromBool(mega) };
    h.mp = if (mega) 100.0 else 0;
    if (mega) d.f[0] = 0 else d.f[2..4].* = .{ 12.0, 0 };
    c.spellbook.toggleForm(g, e);
    if (c.hp(g, e)) |hp| {
        const bonus = def.alt_form.?.stats.hp;
        const pct = c.std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
        hp.max = if (mega) hp.max + bonus else @max(1.0, hp.max - bonus);
        const heal = if (mega) bonus * pct else 0;
        hp.hp = if (mega) @min(hp.max, hp.hp + heal) else @max(1.0, hp.max * pct);
        if (heal > 0) g.emit(.{ .heal = .{ .p = c.posOf(g, e), .amount = heal } });
    }
    if (!mega and h.rank[1] > 0) grantHyperMs(g, e, h);
}
fn setHyperMarkBuff(g: *c.Game, src: c.Entity, dst: c.Entity, stacks: u8) void {
    if (g.aliveUnit(dst) == null) return;
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.dur - 3.0) < 0.01) bx.* = .{};
    }
    b.settle();
    if (stacks > 0) b.add(.{ .kind = .stats, .value = @floatFromInt(stacks), .time = 3.0, .dur = 3.0, .src = src });
}
fn applyHyperStack(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit) void {
    const d = c.dyn(h);
    var hit: ?usize = null;
    var empty: ?usize = null;
    var oldest: usize = 0;
    for (0..3) |i| {
        if (!d.ent[1 + i].isNone() and d.ent[1 + i].eql(dst) and d.f[4 + i] > 0) {
            hit = i;
            break;
        }
        if (d.ent[1 + i].isNone() or d.f[4 + i] <= 0) {
            if (empty == null) empty = i;
        } else if (d.f[4 + i] < d.f[4 + oldest]) oldest = i;
    }
    const idx = hit orelse empty orelse oldest;
    if (hit == null) d.ent[1 + idx] = dst;
    d.u[3 + idx] = if (hit == null) 1 else d.u[3 + idx] + 1;
    d.f[4 + idx] = 3.0;
    if (d.u[3 + idx] < 3) return setHyperMarkBuff(g, src, dst, d.u[3 + idx]);
    setHyperMarkBuff(g, src, dst, 0);
    clearHyper(d, idx);
    const r: f32 = @floatFromInt(h.rank[1] -| 1);
    const dst_max = if (c.hp(g, dst)) |dhp| dhp.max else 0;
    var hyper_dmg = 10.0 * r + (0.06 + 0.02 * r) * dst_max + c.st(g, src).?.*.ap;
    if (tu.kind.wild()) hyper_dmg = @min(hyper_dmg, 300.0);
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 110, .a = &def.abilities[1], .src = src, .variant = 0 } });
    g.hit(.{ .src = src, .dst = dst, .amount = hyper_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    grantHyperMs(g, src, h);
}
fn findBounceUnit(g: *c.Game, self: c.Entity, center: c.Vec2, radius: f32) bool {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!r.e.eql(self) and u.alive and !u.kind.structure() and !c.kits.realmIsolated(g, self, r.e) and r.get(.pos).p.dist(center) <= radius + u.radius) return true;
    }
    return false;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.spell.form == 0) {
        s.range += c.effect.levelLerp(h.level, 0.0, 100.0);
        s.ms += 10.0;
        s.as_pct += 0.015 * @as(f32, @floatFromInt(h.level -| 1));
    } else s.range += 100.0;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return !(h.spell.form == 0 and (slot == 1 or slot == 3));
}
pub fn castVariant(h: *const c.comp.Hero, _: u8) u8 {
    return h.spell.form;
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    c.dyn(h).u[7] = h.spell.form;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (h.spell.form != 0 or h.mp < 100.0 or slot >= 4 or h.rank[slot] == 0 or h.spell.alt_cd[slot] > 0) return false;
    const b = c.buf(g, e) orelse return false;
    const m = c.mov(g, e) orelse return false;
    if (b.has(.stasis) or c.effect.blocksCast(b) or h.cast_lock > 0 or m.dash_t > 0) return false;
    setMegaForm(g, e, h, true);
    c.abilities.cast(g, e, slot, cursor);
    return true;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        if (h.spell.form == 0 and d.f[1] == 0) h.mp = 0;
    }
    if (h.spell.form == 1 and h.cast.slot < 4 and h.cast.t > 0) {
        if (d.f[10] <= 0) {
            d.f[10] = 1;
            const p = c.posOf(g, e);
            const team = c.teamOf(g, e);
            const dir = c.dirTo(p, h.cast.at);
            const a = &def.alt_abilities.?[h.cast.slot];
            if (h.cast.slot == 3) g.fx(p, .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt, .radius = a.radius, .team = team, .color = a.color }) else if (h.cast.slot != 2) {
                const len = if (h.cast.slot == 0) c.std.math.clamp(p.dist(h.cast.at), 180.0, a.range) else a.range;
                g.fx(p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = len, .width = a.radius, .dir = dir.angle(), .to = p.add(dir.mul(len)), .team = team, .color = a.color });
            }
        }
    } else d.f[10] = 0;
    c.tickDown(&d.f[2], c.dt);
    c.tickDown(&d.f[8], c.dt);
    if (h.spell.form == 0) {
        if (d.f[7] > 0 and d.f[2] <= 0) {
            c.tickDown(&d.f[7], c.dt);
            h.mp = @min(100.0, h.mp + ((4.0 + 3.5 * levelTier(h.level)) / 2.0) * c.dt);
        }
        if (h.mp >= 100.0) {
            if (d.f[0] <= 0) d.f[0] = 4.0;
            if (c.tickWindow(&d.f[0])) setMegaForm(g, e, h, true);
        } else {
            d.f[0] = 0;
            if (d.f[3] > 0) c.tickDown(&d.f[3], c.dt) else if (h.mp > 0) h.mp = @max(0, h.mp - 8.0 * c.dt);
        }
    } else {
        d.f[1] -= c.dt;
        h.mp = @max(0.0, 100.0 * (d.f[1] / 15.0));
        if (d.f[1] <= 0) setMegaForm(g, e, h, false);
    }
    d.u[7] = h.spell.form;
    for (0..3) |i| if (c.tickWindow(&d.f[4 + i]) or (d.f[4 + i] > 0 and g.aliveUnit(d.ent[1 + i]) == null)) {
        if (!d.ent[1 + i].isNone()) setHyperMarkBuff(g, e, d.ent[1 + i], 0);
        clearHyper(d, i);
    };
    if (d.u[1] == 1) {
        if (g.w.get(d.ent[0], .proj)) |p| {
            if (p.mode == .boomerang_out and p.nhits > 0 and p.left > 250.0) p.left = 250.0;
            if (p.mode == .boomerang_back) d.u[2] = 1;
            d.pt[0] = c.posOf(g, d.ent[0]);
        } else {
            if (d.u[2] != 0 and d.pt[0].dist(c.posOf(g, e)) <= 140.0) {
                if (h.spell.form == 0) h.cd[0] = @max(0.0, h.cd[0] - h.cd_max[0] * 0.45) else h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - h.spell.alt_cd_max[0] * 0.45);
                g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 80, .a = &def.abilities[0], .src = e, .variant = 2 } });
            }
            d.ent[0] = .none;
            d.u[1..3].* = .{ 0, 0 };
        }
    } else if (d.u[1] == 2) {
        if (c.pos(g, d.ent[0])) |pp| d.pt[0] = pp.p else {
            const a = &def.alt_abilities.?[0];
            for (g.events.items) |ev| {
                if (ev == .area and ev.area.src.eql(e) and c.std.mem.eql(u8, ev.area.a.name, a.name)) {
                    d.pt[0] = ev.area.p;
                    break;
                }
            } else {
                const q_dmg = a.damage(@max(@as(u8, 1), h.rank[0]), c.st(g, e).?.*);
                _ = c.burstHit(g, e, d.pt[0], a.explode, a, q_dmg, .{ .dir = c.posOf(g, e).sub(d.pt[0]).angle(), .cc = .of(a), .variant = 1 });
            }
            g.fields.clearSlot(g, e, 0);
            const boulder_p = c.kits.clampPos(g, e, d.pt[0]);
            _ = c.spawnZone(g, e, boulder_p, 120.0, 6.0, .{ .dtype = .physical, .slot = 0 });
            d.pt[0] = boulder_p;
            d.f[8] = 0.35;
            d.ent[0] = .none;
            d.u[1] = 0;
        }
    }
    if (d.f[8] <= 0) for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.slot == 0) {
        if (c.posOf(g, e).dist(f.p) <= f.radius + 30.0) {
            h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - h.spell.alt_cd_max[0] * 0.60);
            g.fields.clearSlot(g, e, 0);
        }
        break;
    };
    if (c.tickWindow(&d.f[9])) g.emit(.{ .area = .{ .p = d.pt[2], .dir = d.pt[3].angle(), .radius = 220.0, .a = &def.alt_abilities.?[3], .src = e, .variant = 2 } });
    if (d.u[6] != 0) if (c.mov(g, e)) |m| if (m.dash_t <= 0) {
        const p = c.posOf(g, e);
        const hp = c.hp(g, e) orelse return;
        const r: f32 = @floatFromInt(h.rank[2] -| 1);
        const step = d.u[6];
        d.u[6] = 0;
        if (step == 3) {
            const a = &def.alt_abilities.?[2];
            _ = c.burstHit(g, e, p, 275.0, a, 80.0 + 35.0 * r + 0.06 * hp.max, .{ .variant = 1, .cc = .of(a) });
        } else {
            const a = &def.abilities[2];
            const bounced = step == 1 and findBounceUnit(g, e, p, 150.0);
            _ = c.burstHit(g, e, p, 150.0, a, 50.0 + 25.0 * r + 0.06 * hp.max, .{ .dir = d.pt[1].angle(), .variant = if (bounced) 0 else 2 });
            if (bounced and c.dashUnit(g, e, .{ .cursor = p.add(d.pt[1].mul(350.0)), .range = 350.0, .speed = 950.0, .wall_mode = .cross_if_landable, .arc_h = 1.50 })) d.u[6] = 2;
        }
    };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or h.spell.form != 0) return;
    const tier = levelTier(h.level);
    addRage(h, if (tu.kind == .hero) (4.0 + 2.0 * tier) else (2.0 + tier));
    if (!tu.kind.structure() and h.rank[1] > 0) applyHyperStack(g, src, dst, h, tu);
}
pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (h.spell.form == 0 and dealt > 0) addRage(h, 2.5);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(p, ctx.cursor);
    if (a == &c.data.hero(ctx.spell.owner_kind).abilities[ctx.spell.origin_slot]) {
        switch (ctx.slot) {
            0 => {
                d.ent[0] = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, .{ .dir = dir, .return_dmg = ctx.dmg * 0.5, .dtype = .physical, .return_dtype = .physical });
                d.pt[0] = p;
                d.u[1..3].* = .{ 1, 0 };
            },
            2 => {
                c.addBuff(ctx.g, ctx.e, .{ .kind = .stats, .stats = .{ .as_pct = 0.20 + 0.10 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) }, .time = 6.0 });
                d.pt[1] = dir;
                if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = a.range, .speed = a.speed, .wall_mode = .cross_if_landable, .arc_h = 1.65 })) d.u[6] = 1;
            },
            else => {},
        }
        return;
    }
    switch (ctx.slot) {
        0 => {
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);
            d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, .{ .dir = dir, .range = c.std.math.clamp(p.dist(ctx.cursor), 180.0, a.range), .pierce = false, .vfx_slot = 0, .vfx_variant = 1 });
            d.pt[0] = p;
            d.u[1..3].* = .{ 2, 0 };
        },
        1 => {
            ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = a.range, .a = a, .src = ctx.e, .variant = 1 } });
            _ = c.rectHit(ctx.g, ctx.e, p, dir.angle(), a.range, a.radius, a, ctx.dmg, .{ .kind = .stun, .dur = a.cc_dur, .amt = 1.0 });
        },
        2 => {
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = a.range, .speed = 1000.0, .wall_mode = .cross_if_landable, .arc_h = 2.60 })) d.u[6] = 3;
        },
        3 => {
            const r: f32 = @floatFromInt(ctx.spell.rank -| 1);
            ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = a.radius, .a = a, .src = ctx.e, .variant = 0 } });
            var wall_slam_hero = false;
            for (c.effect.queryCircle(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), p, a.radius, .{}).slice()) |dst| {
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style, .variant = 1 });
                _ = c.applyCc(ctx.g, ctx.e, dst, .slow, a.cc_dur, 0.45 + 0.10 * r);
                if (c.buf(ctx.g, dst)) |b| if (b.has(.unstoppable) or b.has(.stasis)) continue;
                const tp = c.posOf(ctx.g, dst);
                var moved: f32 = 0;
                const hit_wall = while (moved < 420.0) : (moved += 25.0) {
                    if (!ctx.g.nav.walkable(tp.add(dir.mul(moved + 25.0)))) break true;
                } else false;
                const land = c.kits.clampPos(ctx.g, dst, tp.add(dir.mul(moved)));
                if (c.mov(ctx.g, dst)) |dm| if (moved > 0) {
                    c.movement.dashTo(dm, tp, land, 1600.0, 255);
                    dm.dash_arc_h = 0.50;
                };
                if (moved > 15.0) ctx.g.emit(.{ .area = .{ .p = tp.lerp(land, 0.5), .dir = dir.angle(), .radius = moved, .a = a, .src = ctx.e, .variant = 1 } });
                if (hit_wall) {
                    _ = c.applyCc(ctx.g, ctx.e, dst, .stun, 1.25 + 0.25 * r, 1.0);
                    ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = 100.0 + 50.0 * r + 0.40 * ctx.stats.ad, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = a.style, .variant = 2 });
                    const is_hero = if (c.unit(ctx.g, dst)) |tu| tu.kind == .hero else false;
                    if (!wall_slam_hero or is_hero) {
                        if (is_hero) wall_slam_hero = true;
                        d.pt[2..4].* = .{ land, dir };
                        d.f[9] = @max(0.02, moved / 1600.0);
                    }
                }
            }
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.h.spell.form == 0) {
        if (ctx.h.mp >= 100.0 and ctx.slot == 3 and ctx.dist <= 450) return ctx.cast(ctx.tp);
        return switch (ctx.slot) {
            0 => c.aiLead(ctx, ctx.a.range * 0.92, 0.25),
            2 => if ((ctx.ehp.hp < ctx.ehp.max * 0.45 and ctx.dist <= 475) or ctx.dist < 220) ctx.cast(if (ctx.dist < 220) ctx.p.add(c.dirTo(ctx.tp, ctx.p).mul(350)) else ctx.tp) else false,
            else => false,
        };
    }
    return switch (ctx.slot) {
        2 => c.aiBand(ctx, 180, ctx.a.range, ctx.tp),
        3 => c.aiTarget(ctx, 440),
        1 => c.aiLead(ctx, ctx.a.range * 0.92, 0.15),
        0 => c.aiLead(ctx, ctx.a.range * 0.92, 0.25),
        else => false,
    };
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "gnar kit" {
    const expect = c.std.testing.expect;
    const alt = def.alt_form.?;
    try expect(def.resource == .fury and def.alt_abilities != null and alt.range_delta == -325 and alt.proj_speed == 0 and alt.stats.hp == 350);
    if (comptime !@hasField(c.data.HeroKind, "gnar")) return;
    var r = try c.Rig.init(@field(c.data.HeroKind, "gnar"));
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    r.maxFoe();
    const p = r.myPos();
    r.foeAt(p.x + 300, p.y);
    const before = r.foeHp(r.foe);
    try expect(h.mp == 0 and c.st(r.g, r.me).?.range == 500 and castVariant(h, 0) == 0);
    go(&r, 0, r.foePos(), 0.42);
    try expect(h.kit.dyn.u[3] == 1);
    r.attack(r.foe);
    r.run(1.5);
    try expect(r.foeHp(r.foe) < before and h.mp > 0);
    r.stop();
    go(&r, 2, p.add(.{ .x = 350, .y = 0 }), 0.05);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.0);
    r.run(1.0);
    h.mp = 100.0;
    const mp_p = r.myPos();
    r.foeAt(mp_p.x + 200, mp_p.y);
    go(&r, 1, mp_p.add(.{ .x = 400, .y = 0 }), 0.1);
    try expect(h.spell.form == 1 and castVariant(h, 1) == 1 and c.st(r.g, r.me).?.range == 175 and blk: {
        var fq = r.g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) break :blk @abs(fr.get(.fx).dir) < 0.05;
        break :blk false;
    });
    r.run(0.5);
    try expect(r.hasBuff(r.foe, .stun));
    go(&r, 0, mp_p.add(.{ .x = 0, .y = 500 }), 0.45);
    try expect(blk: {
        var pq = r.g.w.query(&.{.proj});
        while (pq.next()) |pr| if (pr.get(.proj).vfx_variant == 1 and pr.get(.proj).vfx_slot == 0) break :blk true;
        break :blk false;
    });
    r.run(0.6);
    try expect(for (r.g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 0) break true;
    } else false);
    go(&r, 2, mp_p.add(.{ .x = 300, .y = 0 }), 0.25);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 2.0);
    r.run(0.6);
    r.foeAt(r.myPos().x + 180, r.myPos().y);
    go(&r, 3, r.myPos().add(.{ .x = 500, .y = 0 }), 0.4);
    try expect(r.hasBuff(r.foe, .slow));
}

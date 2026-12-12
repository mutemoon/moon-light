const c = @import("common.zig");

const K = .{ .hunted_dur = @as(f32, 4.0), .linger = @as(f32, 2.0), .prowl_rng = @as(f32, 1400.0), .prowl_ms = @as(f32, 0.30), .jav_min = @as(f32, 525.0), .jav_max = @as(f32, 1300.0), .jav_mult = @as(f32, 2.5), .trap_arm = @as(f32, 0.75), .trap_dur = @as(f32, 120.0), .trap_burn = @as(f32, 3.0), .trap_tag = @as(u8, 1), .hunted_val = @as(f32, 11.0), .surge_val = @as(f32, 12.0), .td_win = @as(f32, 10.0), .td_rng = @as(f32, 75.0), .td_mult = @as(f32, 1.40), .pounce0 = @as(f32, 375.0), .pounce1 = @as(f32, 700.0), .pounce_spd = @as(f32, 1100.0), .pounce_rad = @as(f32, 185.0), .refund = @as(f32, 0.60), .cougar_mult = @as(f32, 1.30) };
pub const def: c.data.HeroDef = .{
    .name = "奈德丽",
    .title = "狂野女猎手",
    .role = "刺客 / 战士",
    .lore = "在密林深处成长的变形猎手，以标枪与伏击标记猎物，随后化身美洲豹扑杀收割。",
    .passive = .{ "草丛掠食", "进入草丛或追踪被标枪/陷阱标记的猎物时获得30%移速加成，美洲豹技能对标记目标造成强化效果。" },
    .base = .{ .hp = 570, .mp = 295, .hp_regen = 1.2, .mp_regen = 1.6, .ad = 58, .armor = 28, .mr = 30, .attack_speed = 0.638, .ms = 335, .range = 525 },
    .per = .{ .hp = 95, .mp = 45, .hp_regen = 0.12, .mp_regen = 0.16, .ad = 3.5, .armor = 4.2, .mr = 1.3, .as_pct = 0.032 },
    .projectile_speed = 1750,
    .visual_base = .aatrox,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .riftmaker, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "投掷标枪", .desc = "向目标方向投掷标枪，随飞行距离最高提升至2.5倍魔法伤害并标记敌人为猎物。", .kind = .special, .style = .bolt_magic, .cd = 6, .mana = 50, .dmg = 70, .dmg_per = 20, .ap = 0.50, .dtype = .magic, .range = 1500, .radius = 40, .speed = 1300, .windup = 0.25, .recover = 0.05 },
        .{ .name = "丛林伏击", .desc = "放置隐形陷阱，踩中敌人暴露视野、被标记为猎物并受到4秒持续魔法伤害。", .kind = .special, .style = .zone_magic, .cd = 13, .cd_per = 1, .mana = 30, .dmg = 10, .dmg_per = 10, .ap = 0.05, .dtype = .magic, .range = 900, .radius = 75, .windup = 0.20, .recover = 0.05 },
        .{ .name = "野性激发", .desc = "治疗自身或友军，生命值越低治疗越高（最高2倍），并提供7秒攻速加成。", .kind = .special, .style = .buff_haste, .cd = 12, .mana = 50, .range = 900, .radius = 250, .windup = 0.20, .recover = 0.05, .buff_dur = 7.0 },
        .{ .name = "美洲豹形态", .desc = "切换为美洲豹近战形态，获得猛扑、跳跃与挥击技能，且移速提升。", .kind = .special, .style = .ult_burst, .cd = 3, .mana = 0 },
    },
    .alt_abilities = .{
        .{ .name = "猛扑", .desc = "强化下次普攻，依据目标已损生命值造成额外魔法伤害；对猎物再提升40%。", .kind = .special, .style = .arc_slash, .cd = 3, .mana = 0, .dmg = 70, .dmg_per = 60, .ad = 0.75, .ap = 0.40, .dtype = .magic, .range = 200 },
        .{ .name = "跳跃", .desc = "扑向目标区域造成魔法伤害；对猎物距离提升至700，击杀或扑中猎物返还冷却。", .kind = .special, .style = .dash_strike, .cd = 3, .mana = 0, .dmg = 55, .dmg_per = 45, .ap = 0.30, .dtype = .magic, .range = 375, .radius = 185, .speed = 1100, .windup = 0.05, .recover = 0.05 },
        .{ .name = "挥击", .desc = "挥爪横扫前方扇形区域造成魔法伤害，对标记猎物提升30%。", .kind = .special, .style = .arc_slash, .cd = 3, .mana = 0, .dmg = 70, .dmg_per = 60, .ap = 0.40, .dtype = .magic, .range = 300, .radius = 1.10, .windup = 0.10, .recover = 0.05 },
        .{ .name = "人类形态", .desc = "切回人类远程形态。", .kind = .special, .style = .ult_burst, .cd = 3, .mana = 0 },
    },
    .alt_form = .{ .range_delta = -400, .proj_speed = 0, .stats = .{ .ms = 10 } },
};

fn isHunted(h: *const c.comp.Hero, target: c.Entity) bool {
    const d = c.dynConst(h);
    return d.f[0] > 0 and !target.isNone() and d.ent[0].eql(target);
}
fn clearTaggedStatsBuff(g: *c.Game, src: c.Entity, target: c.Entity, val: f32) void {
    if (target.isNone()) return;
    const bf = c.buf(g, target) orelse return;
    var removed = false;
    for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
        bx.* = .{};
        removed = true;
    };
    if (removed) bf.settle();
}
fn markHunted(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    if (g.aliveUnit(target) == null) return;
    const d = c.dyn(h);
    if (!d.ent[0].isNone() and !d.ent[0].eql(target)) clearTaggedStatsBuff(g, src, d.ent[0], K.hunted_val);
    d.ent[0] = target;
    d.f[0] = K.hunted_dur;
    if (c.unit(g, target)) |tu| tu.reveal = @max(tu.reveal, K.hunted_dur);
    clearTaggedStatsBuff(g, src, target, K.hunted_val);
    c.addBuff(g, target, .{ .kind = .stats, .value = K.hunted_val, .time = K.hunted_dur, .dur = K.hunted_dur, .src = src });
}
fn rTier(h: *const c.comp.Hero) f32 {
    return @floatFromInt(@min(h.rank[3], 3));
}
fn countTraps(g: *const c.Game, owner: c.Entity) usize {
    var n: usize = 0;
    for (g.fields.list) |f| n += @intFromBool(f.kind == .trap and f.left > 0 and f.owner.eql(owner) and f.tag == K.trap_tag);
    return n;
}
fn cougarQPrimed(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return h.spell.form == 1 and d.u[0] != 0 and d.f[2] > 0;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (h.spell.form == 1 or slot >= 3) return 0;
    return c.manaLinear(h.rank[slot], if (slot == 1) @as(f32, 30) else 50, 5);
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (cougarQPrimed(h)) K.td_rng else 0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return cougarQPrimed(h);
}
pub fn castVariant(h: *const c.comp.Hero, _: u8) u8 {
    return h.spell.form;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (h.spell.form != 1 or slot != 2) return;
    const a = &def.alt_abilities.?[2];
    const p = c.posOf(g, e);
    g.fx(p, .{ .kind = .telegraph_cone, .dur = a.windup, .radius = a.range, .width = a.radius, .dir = c.dirTo(p, h.cast.at).angle(), .team = c.teamOf(g, e), .color = c.style.vfx_pal.ember });
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 3 or h.rank[3] > 0 or h.cd[3] > 0) return false;
    const b = c.buf(g, e) orelse return false;
    if (b.has(.stasis) or c.effect.blocksCast(b)) return false;
    const st = c.st(g, e) orelse return false;
    h.cd[3] = c.spellbook.resolveSlot(h, 3).def.cooldown(1, st.*);
    h.cd_max[3] = h.cd[3];
    c.unit(g, e).?.reveal = 1.2;
    h.recall = 0;
    c.spellbook.toggleForm(g, e);
    c.dyn(h).u[3] = h.spell.form;
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = c.pos(g, e).?.face, .radius = 160.0, .a = &def.abilities[3], .src = e, .variant = h.spell.form } });
    return true;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[3] = h.spell.form;
    if (d.f[0] > 0) {
        c.tickDown(&d.f[0], c.dt);
        if (d.f[0] <= 0 or g.aliveUnit(d.ent[0]) == null) {
            clearTaggedStatsBuff(g, e, d.ent[0], K.hunted_val);
            d.f[0] = 0;
            d.ent[0] = .none;
        }
    }
    if (c.unit(g, e)) |u| {
        if (u.brush != 0) d.f[1] = K.linger else c.tickDown(&d.f[1], c.dt);
    }
    if (c.tickWindow(&d.f[2])) d.u[0] = 0;
    if (d.u[1] != 0) {
        const m = c.mov(g, e);
        if (g.aliveUnit(e) == null or m == null) {
            d.u[1] = 0;
        } else if (m.?.dash_t <= 0) {
            d.u[1] = 0;
            d.f[5] = g.time;
            const pos = c.posOf(g, e);
            const w_ab = &def.abilities[1];
            g.emit(.{ .area = .{ .p = pos, .dir = c.pos(g, e).?.face, .radius = K.pounce_rad, .a = w_ab, .src = e, .variant = 1 } });
            var hit_hunted = false;
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, K.pounce_rad, .{}).slice()) |dst| {
                const hunted = isHunted(h, dst);
                hit_hunted = hit_hunted or hunted;
                g.hit(.{ .src = e, .dst = dst, .amount = if (hunted) d.f[4] * K.cougar_mult else d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = w_ab.style, .variant = 1 });
            }
            if (hit_hunted) h.cd[1] *= (1.0 - K.refund);
        }
    }
    if (c.buf(g, e)) |b| {
        var prowl_active = d.f[1] > 0;
        if (!prowl_active and d.f[0] > 0 and !d.ent[0].isNone()) prowl_active = c.posOf(g, e).dist(c.posOf(g, d.ent[0])) <= K.prowl_rng;
        if (prowl_active) b.add(.{ .kind = .ms, .value = K.prowl_ms, .time = 0.25 });
    }
    if (!d.ent[1].isNone()) {
        if (g.w.get(d.ent[1], .proj)) |p| {
            if (p.src.eql(e) and p.ability == &c.data.hero(h.kind).abilities[0]) {
                const t = c.std.math.clamp((@max(0.0, p.max_range - p.left) - K.jav_min) / (K.jav_max - K.jav_min), 0.0, 1.0);
                p.dmg = d.f[3] * (1.0 + (K.jav_mult - 1.0) * t);
            }
        } else d.ent[1] = .none;
    }
    d.u[2] = @intCast(@min(countTraps(g, e), 255));
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (!cougarQPrimed(h)) return .{};
    const st = c.st(g, e).?.*;
    const tu = c.unit(g, target) orelse return .{};
    const thp = c.hp(g, target) orelse return .{};
    var dmg = (70.0 + 60.0 * rTier(h) + 0.75 * st.ad + 0.40 * st.ap) * (1.0 + c.std.math.clamp((thp.max - thp.hp) / @max(1.0, thp.max), 0.0, 1.0));
    if (isHunted(h, target)) dmg *= K.td_mult;
    return if (tu.kind.structure()) .{ .bonus = dmg * 0.5 } else .{ .bonus = -st.ad, .magic_bonus = dmg };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.spell.form == 1 and h.kit.dyn.u[0] != 0) {
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.f[2] = 0;
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 140.0, .a = &def.abilities[0], .src = e, .variant = 1 } });
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    const d = c.dyn(h);
    const cur_traps = countTraps(g, src);
    const trap_dropped = cur_traps < d.u[2];
    const trap_triggered = trap_dropped or (g.time <= d.f[6] + 0.001);
    if (h.spell.form != 0 and g.time <= d.f[5] + 0.001 and !trap_triggered) return;
    markHunted(g, src, h, dst);
    if (trap_triggered) {
        if (trap_dropped) {
            d.f[6] = g.time;
            d.u[2] = @intCast(@min(cur_traps, 255));
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = def.abilities[1].radius, .a = &def.abilities[1], .src = src, .variant = 0 } });
        }
        c.addBuff(g, dst, .{ .kind = .burn, .value = 10.0 + 10.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)) + 0.05 * c.st(g, src).?.ap, .time = K.trap_burn, .src = src });
    }
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, _: c.data.UnitKind) void {
    if (kh.spell.form == 1) kh.cd[1] = @min(kh.cd[1], kh.cd_max[1] * (1.0 - K.refund));
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const a = ctx.spell.def;
    const p = c.posOf(g, e);
    const tier = rTier(h);
    switch (if (h.spell.form == 0) ctx.slot else ctx.slot + 4) {
        0 => {
            d.f[3] = ctx.dmg;
            d.ent[1] = c.fireBolt(g, e, ctx.cursor, a, ctx.dmg, a.speed, a.range, a.radius, false);
        },
        1 => {
            const dst = p.add(c.dirTo(p, ctx.cursor).mul(@min(ctx.cursor.sub(p).len(), a.range)));
            const cap: usize = if (h.level >= 16) 10 else if (h.level >= 11) 8 else if (h.level >= 6) 6 else 4;
            while (countTraps(g, e) >= cap) {
                var best_idx: ?usize = null;
                var min_left: f32 = c.std.math.floatMax(f32);
                for (g.fields.list, 0..) |f, i| if (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.tag == K.trap_tag and f.left < min_left) {
                    min_left = f.left;
                    best_idx = i;
                };
                if (best_idx) |idx| g.fields.list[idx] = .{};
            }
            _ = c.spawnTrap(g, e, dst, a.radius, .{ .arm_t = K.trap_arm, .dur = K.trap_dur, .dmg = ctx.dmg, .dtype = .magic, .tag = K.trap_tag, .slot = 1, .charge_dur = K.trap_arm });
            g.fx(dst, .{ .kind = .telegraph_ring, .dur = K.trap_arm, .radius = a.radius, .team = c.teamOf(g, e), .color = c.style.vfx_pal.violet });
            d.u[2] = @intCast(@min(countTraps(g, e), 255));
        },
        2 => {
            const team = c.teamOf(g, e);
            var target = e;
            var best_d: f32 = 250.0;
            var q = g.w.query(&.{ .hero, .unit, .pos, .health });
            while (q.next()) |r| {
                const ap = r.get(.pos).p;
                if (!r.get(.unit).alive or r.get(.unit).team != team or c.kits.realmIsolated(g, e, r.e) or ap.dist(p) > a.range or ap.dist(ctx.cursor) >= best_d) continue;
                best_d = ap.dist(ctx.cursor);
                target = r.e;
            }
            if (c.hp(g, target)) |thp| {
                const r: f32 = @floatFromInt(ctx.spell.rank -| 1);
                _ = c.healUnit(g, e, target, (50.0 + 25.0 * r + 0.35 * ctx.stats.ap) * (1.0 + @min(1.0, c.std.math.clamp((thp.max - thp.hp) / @max(1.0, thp.max), 0.0, 1.0) / 0.80)));
                clearTaggedStatsBuff(g, e, target, K.surge_val);
                c.addBuff(g, target, .{ .kind = .stats, .value = K.surge_val, .stats = .{ .as_pct = 0.30 + 0.10 * r }, .time = a.buff_dur, .dur = a.buff_dur, .src = e });
            }
            g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = 0, .radius = a.radius, .a = a, .src = e, .variant = 0 } });
        },
        3, 7 => {
            c.spellbook.toggleForm(g, e);
            d.u[3] = h.spell.form;
            g.emit(.{ .area = .{ .p = p, .dir = c.pos(g, e).?.face, .radius = 160.0, .a = &def.abilities[3], .src = e, .variant = h.spell.form } });
        },
        4 => {
            d.u[0] = 1;
            d.f[2] = K.td_win;
            if (c.atk(g, e)) |at| at.cd = 0;
        },
        5 => {
            var range = K.pounce0;
            var target_pt = ctx.cursor;
            if (d.f[0] > 0 and g.aliveUnit(d.ent[0]) != null) {
                const hp_pos = c.posOf(g, d.ent[0]);
                if (p.dist(hp_pos) <= K.pounce1 and (c.dirTo(p, ctx.cursor).dot(c.dirTo(p, hp_pos)) > 0.35 or hp_pos.dist(ctx.cursor) <= 300.0)) {
                    range = K.pounce1;
                    target_pt = hp_pos;
                }
            }
            if (c.dashUnit(g, e, .{ .cursor = target_pt, .range = range, .min_dist = 60.0, .speed = K.pounce_spd, .arc_h = 1.15, .wall_mode = .cross_if_landable })) {
                d.u[1] = 1;
                d.f[4] = 55.0 + 45.0 * tier + 0.50 * @max(0.0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1)))) + 0.30 * ctx.stats.ap;
            }
        },
        6 => {
            d.f[5] = g.time;
            const angle = c.dirTo(p, ctx.cursor).angle();
            const swipe_dmg = 70.0 + 60.0 * tier + 0.40 * ctx.stats.ap;
            const e_ab = &def.abilities[2];
            g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = a.range, .a = e_ab, .src = e, .variant = 1 } });
            for (c.effect.queryCone(g, e, c.teamOf(g, e), p, angle, a.range, a.radius, .{}).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = if (isHunted(h, dst)) swipe_dmg * K.cougar_mult else swipe_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = e_ab.style, .variant = 1 });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    const hunted_near = c.dynConst(ctx.h).f[0] > 0;
    return switch (if (ctx.h.spell.form == 0) ctx.slot else ctx.slot + 4) {
        0 => c.aiLead(ctx, 1350, 0.25),
        1 => c.aiLead(ctx, 850, 0.15),
        2 => if (my_hp.hp < my_hp.max * 0.78) ctx.cast(ctx.p) else false,
        3 => if ((hunted_near and ctx.dist <= 650) or ctx.dist <= 320 or (ctx.ehp.hp < ctx.ehp.max * 0.40 and ctx.dist <= 450)) ctx.cast(ctx.p) else false,
        4 => c.aiSelf(ctx, 300),
        5 => c.aiTarget(ctx, (if (hunted_near) K.pounce1 else K.pounce0) + 120),
        6 => c.aiTarget(ctx, ctx.a.range * 0.95),
        7 => if (ctx.dist > 680 or (my_hp.hp < my_hp.max * 0.30 and ctx.dist > 260)) ctx.cast(ctx.p) else false,
        else => false,
    };
}

fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
test "nidalee kit" {
    const expect = c.std.testing.expect;
    const eq = c.std.testing.expectEqual;
    try expect(def.alt_abilities != null and def.alt_form != null and def.alt_form.?.range_delta == -400 and def.alt_form.?.proj_speed == 0 and def.resource == .mana);
    var r = try c.Rig.init(.nidalee);
    defer r.deinit();
    const p = r.myPos();
    r.g.teleport(r.foe, p.add(.{ .x = 580, .y = 0 }));
    const ehp = c.hp(r.g, r.foe).?;
    const before = ehp.hp;
    go(&r, 0, r.foePos(), 1.1);
    const h = c.hero(r.g, r.me).?;
    try expect(ehp.hp < before and isHunted(h, r.foe) and castVariant(h, 0) == 0);
    go(&r, 3, p, 0.1);
    try expect(h.spell.form == 1 and castVariant(h, 1) == 1 and c.st(r.g, r.me).?.range < 200);
    const hp_p = ehp.hp;
    go(&r, 1, r.foePos(), 0.15);
    const pm = c.mov(r.g, r.me).?;
    try expect(h.kit.dyn.u[1] == 1 and pm.dash_arc_h > 0.5 and pm.dash_arc_h < 3.0 and ehp.hp >= hp_p);
    r.run(0.65);
    try expect(ehp.hp < hp_p);
    const hp_e = ehp.hp;
    go(&r, 2, r.foePos(), 0.05);
    try expect(r.hasFx(.telegraph_cone));
    r.run(0.25);
    try expect(ehp.hp < hp_e);
    r.cast(0, p);
    try expect(extraRange(h) == K.td_rng and modifyBasicAttack(r.g, r.me, h, r.foe).magic_bonus > 0);
    r.run(3.0);
    go(&r, 3, p, 0.1);
    try eq(@as(u8, 0), h.spell.form);
    go(&r, 1, r.foePos().add(.{ .x = 300, .y = 0 }), 0.25);
    var saw_w = false;
    for (r.g.fields.list) |fld| saw_w = saw_w or (fld.kind == .trap and fld.owner.eql(r.me) and fld.slot == 1);
    try expect(r.hasFx(.telegraph_ring) and saw_w);
}

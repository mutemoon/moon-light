const c = @import("common.zig");

const concussive_tag: f32 = 4.17;
const bastion_val: f32 = 88.0;

pub const def: c.data.HeroDef = .{
    .name = "布隆",
    .title = "弗雷尔卓德之心",
    .role = "守护辅助",
    .lore = "弗雷尔卓德的巨盾守卫者，以寒冰坚盾迎击飞弹、庇护盟友并震碎大地。",
    .passive = .{ "震荡猛击", "普攻与Q对目标叠加标记，友军普攻可继续叠层，满4层造成魔法伤害并眩晕目标。" },
    .base = .{ .hp = 610, .mp = 311, .hp_regen = 1.7, .mp_regen = 1.4, .armor = 35, .mr = 32, .ad = 55, .attack_speed = 0.644, .ms = 335, .range = 125 },
    .per = .{ .hp = 129.6, .mp = 52.0, .hp_regen = 0.23, .mp_regen = 0.19, .armor = 5.78, .mr = 2.37, .ad = 3.70, .as_pct = 0.035 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .steelcaps, .heartsteel, .thornmail, .jaksho, .spirit_visage },
    .abilities = .{
        .{ .name = "寒冬之咬", .desc = "发射冰块造成附带最大生命值的魔法伤害、高额减速并叠加1层震荡猛击。", .kind = .special, .style = .bolt_magic, .cd = 8, .cd_per = 0.5, .mana = 45, .dmg = 75, .dmg_per = 45, .range = 1050, .radius = 60, .speed = 1700, .dtype = .magic, .windup = 0.25, .recover = 0.10, .cc = .slow, .cc_amt = 0.70, .cc_dur = 2.0 },
        .{ .name = "挺身而出", .desc = "跃向目标友军旁，为双方提供基于布隆双抗的护甲与魔抗加成。", .kind = .special, .style = .buff_shield, .cd = 12, .cd_per = 1.0, .mana = 40, .range = 650, .radius = 220, .speed = 1600, .windup = 0.05, .recover = 0.05 },
        .{ .name = "坚不可摧", .desc = "举起寒冰巨盾面向目标方向，格挡首枚敌方飞行物并减少后续所受伤害。", .kind = .special, .style = .wall_field, .cd = 16, .cd_per = 1.5, .mana = 30, .range = 400, .radius = 160, .windup = 0.05 },
        .{ .name = "冰川裂隙", .desc = "重击地面击飞直线敌人，并留下持续减速的冰霜裂隙。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 0.60, .range = 1200, .radius = 115, .speed = 2200, .dtype = .magic, .windup = 0.50, .recover = 0.15, .cc = .knockup, .cc_dur = 1.2 },
    },
};

fn findMarkSlot(d: *const c.kits.DynState, target: c.Entity) ?usize {
    for (0..3) |i| if (d.u[i] != 0 and d.ent[i].eql(target)) return i;
    return null;
}

fn resetSlot(d: *c.kits.DynState, i: usize, target: c.Entity) usize {
    d.ent[i] = target;
    d.u[i] = 0;
    d.f[i] = 0;
    d.f[8 + i] = -100;
    return i;
}

fn setStat(g: *c.Game, src: c.Entity, dst: c.Entity, tag: f32, by_dur: bool, entry: ?c.comp.Buff) void {
    const b = c.buf(g, dst) orelse return;
    var changed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and @abs((if (by_dur) x.dur else x.value) - tag) < 0.01) {
        if (entry) |en| {
            x.value = en.value;
            x.stats = en.stats;
            x.time = en.time;
            return;
        }
        x.* = .{};
        changed = true;
    };
    if (entry) |en| b.add(en) else if (changed) b.settle();
}

fn applyConcussiveStack(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const tu = g.aliveUnit(target) orelse return;
    if (tu.kind.structure()) return;
    const d = c.dyn(h);
    const slot = findMarkSlot(d, target) orelse blk: {
        var best: usize = 0;
        var best_t: f32 = c.std.math.floatMax(f32);
        for (0..3) |i| {
            if (d.u[i] == 0 or d.ent[i].isNone()) break :blk resetSlot(d, i, target);
            const score = if (d.u[i] == 255) d.f[i] + 100.0 else d.f[i];
            if (score < best_t) {
                best_t = score;
                best = i;
            }
        }
        break :blk resetSlot(d, best, target);
    };
    if (d.u[slot] == 255) return;
    d.u[slot] += 1;
    if (d.u[slot] >= 4) {
        d.u[slot] = 255;
        d.f[slot] = if (h.level >= 13) 4.0 else if (h.level >= 7) 6.0 else 8.0;
        setStat(g, src, target, concussive_tag, true, null);
        g.hit(.{ .src = src, .dst = target, .amount = c.effect.levelLerp(h.level, 26.0, 216.0), .dtype = .magic, .flags = .{ .proc = true } });
        _ = c.applyCc(g, src, target, .stun, c.effect.levelLerp(h.level, 1.25, 1.75), 0);
    } else {
        d.f[slot] = 4.0;
        setStat(g, src, target, concussive_tag, true, .{ .kind = .stats, .value = @floatFromInt(d.u[slot]), .time = 4.0, .dur = concussive_tag, .src = src });
    }
}

pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 0 or slot == 3) c.dyn(h).u[3] = slot + 1;
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);
    if (d.u[3] != 0) {
        const cs = d.u[3] - 1;
        d.u[3] = 0;
        if (h.cast.slot == cs and h.cast.t > 0) {
            const p = c.posOf(g, e);
            const dir = c.dirTo(p, h.cast.at);
            const ab = def.abilities[cs];
            g.fx(p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = ab.range, .width = ab.radius, .dir = dir.angle(), .to = p.add(dir.mul(ab.range)), .team = my_team, .color = c.style.vfx_pal.ice });
        }
    }
    if (d.u[4] == 1 and (if (c.mov(g, e)) |m| (m.dash_t <= 0 or m.dash_slot != 1) else true)) {
        d.u[4] = 0;
        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = def.abilities[1].radius, .a = &def.abilities[1], .src = e } });
    }
    for (0..3) |i| {
        if (d.u[i] == 0) continue;
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            if (!d.ent[i].isNone()) setStat(g, e, d.ent[i], concussive_tag, true, null);
            _ = resetSlot(d, i, .none);
            continue;
        }
        if (d.u[i] >= 4) continue;
        const thp = c.hp(g, d.ent[i]) orelse continue;
        const src = thp.last_src;
        if (src.isNone() or src.eql(e) or thp.last_hit <= d.f[8 + i] or g.time - thp.last_hit > c.dt * 1.5) continue;
        if (c.unit(g, src)) |su| if (c.atk(g, src)) |sat| if (su.team == my_team and su.kind == .hero and sat.anim > 0.5) {
            d.f[8 + i] = thp.last_hit;
            applyConcussiveStack(g, e, h, d.ent[i]);
        };
    }
    if (!d.ent[3].isNone()) {
        if (c.pos(g, d.ent[3])) |pp| d.pt[0] = pp.p else d.ent[3] = .none;
    }
    if (d.f[4] > 0) {
        c.tickDown(&d.f[4], c.dt);
        for (g.fields.list) |f| if (f.kind == .intercept_first_proj and f.left > 0 and f.owner.eql(e) and f.slot == 2) {
            if (f.intercepted > d.u[5]) {
                d.u[5] = @intCast(@min(f.intercepted, 255));
                g.emit(.{ .area = .{ .p = f.p.lerp(f.p2, 0.5), .dir = d.f[5], .radius = f.half_width, .a = &def.abilities[2], .src = e } });
            }
            break;
        };
    } else d.u[5] = 0;
    d.f[3] += c.dt;
    if (d.f[3] >= 0.25) {
        d.f[3] -= 0.25;
        const slow_amt = if (h.rank[3] > 0) ([_]f32{ 0.40, 0.50, 0.60 })[c.rankIdx(h.rank[3], 3)] else 0.40;
        for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e)) {
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (u.kind.structure() or !g.targetable(r.e, f.team) or c.kits.realmIsolated(g, e, r.e)) continue;
                const rp = r.get(.pos).p;
                if (if (f.shape == .segment) c.Vec2.segDist(rp, f.p, f.p2) <= f.half_width + u.radius else rp.dist(f.p) <= f.radius + u.radius) _ = c.applyCc(g, e, r.e, .slow, 0.35, slow_amt);
            }
        };
    }
}

pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[4] > 0;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 2;
}
pub fn damageMult(h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    return if (c.dynConst(h).f[4] > 0 and dtype != .true_damage) 1.0 - c.dynConst(h).f[6] else 1.0;
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (findMarkSlot(d, target)) |i| if (d.u[i] == 255 and d.f[i] > 0) return .{ .magic_bonus = c.effect.levelLerp(h.level, 26.0, 216.0) * 0.40 };
    return .{};
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    if (c.hero(g, e)) |h| applyConcussiveStack(g, e, h, target);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (!flags.ability or flags.proc or tu.kind.structure() or d.ent[3].isNone()) return;
    const qp = if (c.pos(g, d.ent[3])) |p| p.p else d.pt[0];
    if (d.f[7] != g.time and c.posOf(g, dst).dist(qp) <= 150) {
        _ = c.applyCc(g, src, dst, .slow, 2.0, 0.70);
        applyConcussiveStack(g, src, h, dst);
        d.ent[3] = .none;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            d.ent[3] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, (if (ctx.dmg > 0) ctx.dmg else ([_]f32{ 75, 120, 165, 210, 255 })[c.rankIdx(ctx.spell.rank, 5)]) + ctx.stats.hp * 0.025, a.speed, a.range, a.radius, false);
            d.pt[0] = my_pos;
        },
        1 => {
            var ally = c.nearestAlly(ctx.g, ctx.e, my_team, ctx.cursor, a.range, true);
            if (ally.isNone() or c.posOf(ctx.g, ally).dist(my_pos) > a.range + 65) ally = c.nearestAlly(ctx.g, ctx.e, my_team, my_pos, a.range, true);
            const ally_pos = c.posOf(ctx.g, ally);
            var jumped = false;
            if (!ally.isNone() and !ally.eql(ctx.e)) {
                const enemy = c.nearestEnemy(ctx.g, ctx.e, ally_pos, 1500);
                const dest = if (!enemy.isNone()) ally_pos.add(c.dirTo(ally_pos, c.posOf(ctx.g, enemy)).mul(65)) else ally_pos;
                jumped = c.dashUnit(ctx.g, ctx.e, .{ .cursor = dest, .range = a.range + 100, .speed = a.speed, .slot = 1, .wall_mode = .cross_if_landable, .arc_h = 2.1 });
                if (jumped) d.u[4] = 1;
            }
            if (!jumped) ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0, .radius = a.radius, .a = a, .src = ctx.e } });
            const lv_f: f32 = @floatFromInt(ctx.h.level -| 1);
            const bar = @max(0.0, ctx.stats.armor - (def.base.armor + def.per.armor * lv_f));
            const bmr = @max(0.0, ctx.stats.mr - (def.base.mr + def.per.mr * lv_f));
            const flat = ([_]f32{ 20, 25, 30, 35, 40 })[c.rankIdx(ctx.spell.rank, 5)];
            setStat(ctx.g, ctx.e, ctx.e, bastion_val, false, .{ .kind = .stats, .value = bastion_val, .stats = .{ .armor = flat + bar * 0.36, .mr = flat + bmr * 0.36 }, .time = 3.0, .src = ctx.e });
            if (!ally.isNone() and !ally.eql(ctx.e)) setStat(ctx.g, ctx.e, ally, bastion_val, false, .{ .kind = .stats, .value = bastion_val, .stats = .{ .armor = flat + bar * 0.12, .mr = flat + bmr * 0.12 }, .time = 3.0, .src = ctx.e });
        },
        2 => {
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const dur = ([_]f32{ 3.0, 3.25, 3.5, 3.75, 4.0 })[idx];
            const dir = c.dirTo(my_pos, ctx.cursor);
            d.f[4] = dur;
            d.f[5] = dir.angle();
            d.f[6] = ([_]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 })[idx];
            d.u[5] = 0;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            if (ctx.g.fields.spawnShieldWall(ctx.e, my_team, my_pos, dir.angle(), 160, dur)) |fidx| ctx.g.fields.list[fidx].slot = 2;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .ms, .value = 0.10, .time = dur, .src = ctx.e });
        },
        3 => {
            const dmg = if (ctx.dmg > 0) ctx.dmg else ([_]f32{ 150, 250, 350 })[c.rankIdx(ctx.spell.rank, 3)] + ctx.stats.ap * 0.60;
            const dir = c.dirTo(my_pos, ctx.cursor);
            const slam_p = my_pos.add(dir.mul(70.0));
            d.f[7] = ctx.g.time;
            ctx.g.emit(.{ .area = .{ .p = slam_p, .dir = dir.angle(), .radius = 200, .a = a, .src = ctx.e } });
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, a, dmg, .{ .start = my_pos.add(dir.mul(40.0)), .dir = dir, .speed = a.speed, .range = a.range - 40.0, .width = a.radius, .dtype = .magic, .pierce = true, .blockable = false, .reflectable = false, .color = c.style.vfx_pal.ice, .size = 75, .vfx_slot = 3 });
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            if (c.spawnZone(ctx.g, ctx.e, slam_p, a.radius, 4.0, .{ .tick_interval = 0.25, .slot = 3 })) |f| {
                f.shape = .segment;
                f.p2 = my_pos.add(dir.mul(a.range));
                f.half_width = a.radius;
                f.dir = dir.angle();
            }
        },
        else => {},
    }
}

fn hasField(g: *c.Game, owner: c.Entity, kind: c.field.Kind, slot: u8, seg: bool) bool {
    for (g.fields.list) |f| if (f.kind == kind and f.owner.eql(owner) and f.slot == slot and (!seg or f.shape == .segment)) return true;
    return false;
}

test "braum kit" {
    var r = try c.Rig.init(.braum);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const bh = c.hero(r.g, r.me).?;
    r.maxFoe();
    const bp = r.myPos();
    r.foeAt(bp.x + 120, bp.y);
    const hp0 = r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.run(0.12);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.32);
    try expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .slow) and r.hasBuff(r.foe, .stats));
    for (0..3) |_| {
        r.attack(r.foe);
        r.run(1.15);
    }
    try expect(r.hasBuff(r.foe, .stun) and modifyBasicAttack(r.g, r.me, bh, r.foe).magic_bonus > 0);
    r.g.teleport(r.ally, bp.add(.{ .x = 0, .y = 300 }));
    r.cast(1, c.posOf(r.g, r.ally));
    r.run(0.10);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.5 and r.hasBuff(r.me, .stats) and r.hasBuff(r.ally, .stats));
    r.run(0.35);
    r.cast(2, r.foePos());
    r.run(0.10);
    try expect(ghost(bh) and r.hasBuff(r.me, .ms) and damageMult(bh, .physical) < 1.0 and hasField(r.g, r.me, .intercept_first_proj, 2, false));
    r.foeAt(r.myPos().x + 300, r.myPos().y);
    r.cast(3, r.foePos());
    r.run(0.20);
    try expect(blk: {
        var fq = r.g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == def.abilities[3].range) break :blk true;
        break :blk false;
    });
    r.run(0.55);
    try expect(r.hasBuff(r.foe, .knockup) and hasField(r.g, r.me, .ground_zone, 3, true));
}

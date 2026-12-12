const c = @import("common.zig");

const q_poison_dur: f32 = 3.0;
const w_tag: u8 = 41;
const e_range: f32 = 700;
const e_speed: f32 = 2500;
const e_mana: f32 = 40;

pub const def: c.data.HeroDef = .{
    .name = "卡西奥佩娅",
    .title = "魔蛇之拥",
    .role = "法师",
    .lore = "一位致命的蛇发女巫，用挥之不去的剧毒和双生毒牙融化敌人。",
    .passive = .{ "魔蛇之拥", "每级获得4点移动速度。" },
    .base = .{ .hp = 590, .mp = 400, .hp_regen = 5.5, .mp_regen = 8.0, .ad = 53, .armor = 18, .mr = 32, .attack_speed = 0.647, .ms = 328, .range = 550 },
    .per = .{ .hp = 104, .mp = 60, .hp_regen = 0.5, .mp_regen = 0.8, .ad = 3.0, .armor = 4.7, .mr = 1.3, .as_pct = 0.015 },
    .projectile_speed = 1200,
    .visual_base = .aatrox,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .liandrys, .rylais, .rabadons, .zhonyas, .void_staff, .riftmaker },
    .abilities = .{
        .{ .name = "剧毒爆炸", .desc = "短暂延迟后引爆目标区域，使敌人中毒3秒，并在命中英雄时获得移速加成。", .kind = .special, .style = .zone_magic, .cd = 3.5, .mana = 50, .dmg = 75, .dmg_per = 35, .ap = 0.65, .dtype = .magic, .range = 850, .radius = 170, .windup = 0.25, .recover = 0.10 },
        .{ .name = "剧毒之雾", .desc = "释放一团毒云，对其中的敌人造成伤害、减速并施加禁锢效果。", .kind = .special, .style = .wall_field, .cd = 24, .cd_per = 2, .mana = 70, .dmg = 20, .dmg_per = 5, .ap = 0.10, .dtype = .magic, .range = 700, .radius = 210, .windup = 0.25, .recover = 0.10 },
        .{ .name = "双生毒牙", .desc = "发射追踪毒牙，对中毒目标造成额外魔法伤害并治疗自身；击杀时返还法力值。", .kind = .special, .style = .bolt_magic, .cd = 0.75, .mana = e_mana, .dmg = 20, .dmg_per = 25, .ap = 0.55, .dtype = .magic, .range = e_range, .speed = e_speed, .windup = 0.10, .recover = 0.05 },
        .{ .name = "石化凝视", .desc = "释放扇形冲击波，使面向卡西奥佩娅的敌人眩晕2秒，并使其他敌人减速40%。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 0.50, .dtype = .magic, .range = 850, .radius = 0.70, .windup = 0.50, .recover = 0.15 },
    },
};

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.ms += 4.0 * @as(f32, @floatFromInt(h.level));
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0, 1 => c.manaLinear(h.rank[slot], if (slot == 0) 50.0 else 70.0, 5.0),
        2 => e_mana,
        3 => 100.0,
        else => 0,
    };
}

pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot != 2 or !findETarget(g, e, cursor orelse c.posOf(g, e)).isNone();
}

fn findETarget(g: *c.Game, src: c.Entity, cursor: c.Vec2) c.Entity {
    const pos = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > e_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn markPoisoned(d: *c.kits.DynState, dst: c.Entity, is_hero: bool) void {
    const slot = for (0..2) |i| {
        if (d.ent[i].eql(dst)) break i;
    } else for (0..2) |i| {
        if (d.ent[i].isNone() or d.f[i] <= 0) break i;
    } else if (is_hero) @as(usize, 0) else return;
    d.ent[slot] = dst;
    d.f[slot] = q_poison_dur;
}

fn inMiasma(g: *c.Game, caster: c.Entity, dst: c.Entity) bool {
    const dp = c.pos(g, dst) orelse return false;
    const du = c.unit(g, dst) orelse return false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.tag == w_tag and f.owner.eql(caster)) {
        if (dp.p.dist(f.p) <= f.radius + du.radius) return true;
    };
    return false;
}

fn isPoisoned(g: *c.Game, caster: c.Entity, h: *const c.comp.Hero, dst: c.Entity) bool {
    const d = c.dynConst(h);
    for (0..2) |i| if (d.f[i] > 0 and d.ent[i].eql(dst)) return true;
    if (inMiasma(g, caster, dst)) return true;
    if (c.buf(g, dst)) |b| for (b.list) |x| if (x.kind == .burn and x.time > 0 and x.src.eql(caster)) return true;
    return false;
}

fn wPoolPos(center: c.Vec2, dir: c.Vec2, idx: usize) c.Vec2 {
    const lat = [5]f32{ -195.0, -98.0, 0.0, 98.0, 195.0 };
    const fwd = [5]f32{ -52.0, -16.0, 0.0, -16.0, -52.0 };
    return center.add(c.Vec2.init(-dir.y, dir.x).mul(lat[idx])).add(dir.mul(fwd[idx]));
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    const d = c.dyn(h);
    switch (ctx.slot) {
        0 => {
            const to = ctx.cursor.sub(pos);
            const at = pos.add(to.norm().mul(@min(to.len(), 850.0)));
            d.u[0] = 1;
            d.u[1] = ctx.spell.rank;
            d.pt[0] = at;
            d.f[4] = 0.40;
            d.f[5] = ctx.dmg;
            g.fx(at, .{ .kind = .telegraph_ring, .dur = 0.40, .radius = 170, .team = u.team, .color = c.style.vfx_pal.venom });
            g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = 170, .a = ctx.spell.def, .src = e, .variant = 1 } });
        },
        1 => {
            const to = ctx.cursor.sub(pos);
            const at = pos.add(to.norm().mul(@min(to.len(), 700.0)));
            const dir_v = c.dirTo(pos, at);
            const start_p = pos.add(dir_v.mul(u.radius));
            for (0..5) |i| {
                const seg = wPoolPos(at, dir_v, i).sub(start_p);
                const dist = @max(seg.len(), 40.0);
                _ = c.spawnLinear(g, e, at, ctx.spell.def, 0, .{ .start = start_p, .dir = seg.norm(), .speed = dist / 0.24, .range = dist, .width = 40, .color = c.style.vfx_pal.violet, .size = 24, .blockable = false, .reflectable = false, .arc_h = 0.85, .no_collide = true });
            }
            d.u[3] = 1;
            d.f[8] = 0.24;
            d.pt[1] = at;
            d.pt[2] = dir_v;
            d.f[9] = 0.40 + 0.10 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)));
            d.f[10] = ctx.dmg * 0.5;
            d.f[11] = 0.0;
        },
        2 => {
            const tgt = findETarget(g, e, ctx.cursor);
            if (tgt.isNone()) return;
            const poisoned = isPoisoned(g, e, h, tgt);
            const base_dmg = c.effect.levelLerp(h.level, 52.0, 128.0) + 0.10 * ctx.stats.ap;
            const heal_ratio = 0.10 + 0.015 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)));
            const heal_amt = if (poisoned) c.effect.levelLerp(h.level, 10.0, 22.0) + heal_ratio * ctx.stats.ap else 0.0;
            d.ent[2] = c.spawnHoming(g, e, tgt, ctx.spell.def, base_dmg + (if (poisoned) ctx.dmg else 0.0), .{ .start = pos.add(c.dirTo(pos, c.posOf(g, tgt)).mul(u.radius)), .color = c.style.vfx_pal.venom, .vfx_variant = if (poisoned) @as(u8, 1) else 0 });
            d.ent[3] = tgt;
            d.u[2] = if (heal_amt > 0) 1 else 0;
            d.f[6] = heal_amt;
            d.f[7] = 0.5;
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor).angle();
            const targets = c.effect.queryCone(g, e, u.team, pos, dir, 850, 0.70, .{});
            g.emit(.{ .area = .{ .p = pos, .dir = dir, .radius = 850, .a = ctx.spell.def, .src = e } });
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                const dp = c.pos(g, dst) orelse continue;
                const to_cass = pos.sub(dp.p);
                const facing = to_cass.len() < 1e-3 or c.Vec2.fromAngle(dp.face).dot(to_cass.norm()) > 0.0;
                _ = if (facing) c.applyCc(g, e, dst, .stun, 2.0, 1.0) else c.applyCc(g, e, dst, .slow, 2.0, 0.40);
            }
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    if (h.cast.slot == 3 and h.cast.t > def.abilities[3].windup - 1.5 * c.dt) {
        const p = c.posOf(g, e);
        g.fx(p, .{ .kind = .telegraph_cone, .dur = def.abilities[3].windup, .radius = 850, .width = 0.70, .dir = c.dirTo(p, h.cast.at).angle(), .team = u.team, .color = c.style.vfx_pal.venom });
    }
    for (0..2) |i| if (c.tickWindow(&d.f[i])) {
        d.ent[i] = .none;
    };
    if (c.tickWindow(&d.f[7]) and d.u[2] == 0) d.ent[3] = .none;
    if (d.u[0] == 1 and c.tickWindow(&d.f[4])) {
        d.u[0] = 0;
        const dps = d.f[5] / q_poison_dur;
        const q_def = &c.data.hero(h.kind).abilities[0];
        g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = 170, .a = q_def, .src = e } });
        var hit_hero = false;
        for (c.effect.queryCircle(g, e, u.team, d.pt[0], 170, .{}).slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            const du = c.unit(g, dst) orelse continue;
            if (du.kind == .hero) hit_hero = true;
            markPoisoned(d, dst, du.kind == .hero);
            g.hit(.{ .src = e, .dst = dst, .amount = dps * c.dt, .dtype = .magic, .flags = .{ .ability = true }, .style = q_def.style });
            c.addBuff(g, dst, .{ .kind = .burn, .value = dps, .time = q_poison_dur + c.dt * 0.5, .src = e });
        }
        if (hit_hero) c.addBuff(g, e, .{ .kind = .ms, .value = 0.30 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(d.u[1], 5))), .time = q_poison_dur, .dur = q_poison_dur });
    }
    if (d.u[3] == 1 and c.tickWindow(&d.f[8])) {
        d.u[3] = 0;
        g.fields.clearSlot(g, e, 1);
        const w_def = &c.data.hero(h.kind).abilities[1];
        for (0..5) |i| {
            const pp = wPoolPos(d.pt[1], d.pt[2], i);
            _ = c.spawnZone(g, e, pp, 150, 5.0, .{ .slot = 1, .tag = w_tag, .cc_amt = d.f[9] });
            g.emit(.{ .area = .{ .p = pp, .dir = d.pt[2].angle(), .radius = 150, .a = w_def, .src = e, .variant = 1 } });
        }
        g.emit(.{ .area = .{ .p = d.pt[1], .dir = d.pt[2].angle(), .radius = 210, .a = w_def, .src = e } });
    }
    const r_def = &c.data.hero(h.kind).abilities[3];
    var pq = g.w.query(&.{ .unit, .pos, .buffs });
    while (pq.next()) |pr| {
        const pu = pr.get(.unit);
        if (!pu.alive or pu.kind.structure() or pu.team == u.team) continue;
        for (pr.get(.buffs).list) |bx| if (bx.kind == .stun and bx.src.eql(e) and bx.time > 0.0001 and bx.time <= c.dt + 0.0001) {
            g.emit(.{ .area = .{ .p = pr.get(.pos).p, .dir = 0, .radius = 120, .a = r_def, .src = e, .variant = 1 } });
            break;
        };
    }
    var w_active = false;
    var w_slow_amt: f32 = 0.40;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.tag == w_tag and f.owner.eql(e)) {
        w_active = true;
        if (f.cc_amt > 0) w_slow_amt = f.cc_amt;
        break;
    };
    if (w_active) {
        d.f[11] += c.dt;
        const do_dmg = d.f[11] >= 0.5;
        if (do_dmg) d.f[11] -= 0.5;
        const w_style = c.data.hero(h.kind).abilities[1].style;
        var eq = g.w.query(&.{ .unit, .pos, .health });
        while (eq.next()) |er| {
            const eu = er.get(.unit);
            if (eu.kind.structure() or !g.targetable(er.e, u.team) or c.kits.realmIsolated(g, e, er.e) or !inMiasma(g, e, er.e)) continue;
            _ = c.applyCc(g, e, er.e, .slow, 0.20, w_slow_amt);
            _ = c.applyCc(g, e, er.e, .grounded, 0.20, 1.0);
            if (do_dmg and d.f[10] > 0) g.hit(.{ .src = e, .dst = er.e, .amount = d.f[10], .dtype = .magic, .flags = .{ .ability = true }, .style = w_style });
        }
    }
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc) return;
    const d = c.dyn(h);
    if (d.u[2] == 1 and dst.eql(d.ent[3])) {
        if (!d.ent[2].isNone()) if (c.pos(g, d.ent[2])) |pp| if (pp.p.dist(c.posOf(g, dst)) > e_speed * c.dt + 40.0) return;
        _ = c.healUnit(g, src, src, d.f[6]);
        g.emit(.{ .area = .{ .p = c.posOf(g, src), .dir = 0, .radius = 80, .a = &c.data.hero(h.kind).abilities[2], .src = src, .variant = 1 } });
        d.u[2] = 0;
        d.f[6] = 0;
        d.ent[2] = .none;
    }
}

pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity) void {
    const d = c.dyn(kh);
    if (d.f[7] > 0 and victim.eql(d.ent[3])) {
        if (c.st(g, killer)) |st| kh.mp = @min(st.mp, kh.mp + e_mana);
        d.f[7] = 0;
        d.u[2] = 0;
        d.ent[2] = .none;
        d.ent[3] = .none;
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 800 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) ctx.cast(ctx.tp) else false,
        0 => c.aiLead(ctx, 820, 0.35),
        1 => c.aiLead(ctx, 680, 0.20),
        2 => if (ctx.dist <= e_range and !findETarget(ctx.g, ctx.e, ctx.tp).isNone()) ctx.cast(ctx.tp) else false,
        else => false,
    };
}

fn cassRig() !c.Rig {
    var r = try c.Rig.init(.cassiopeia);
    r.maxFoe();
    r.foeAt(6700, 7000);
    return r;
}

test "cassiopeia passive grants 4 ms per level" {
    var r = try c.Rig.init(.cassiopeia);
    defer r.deinit();
    try c.std.testing.expectApproxEqAbs(def.base.ms + 4.0 * @as(f32, @floatFromInt(c.hero(r.g, r.me).?.level)), c.st(r.g, r.me).?.ms, 0.5);
}

test "cassiopeia Q emits telegraph_ring, boosts E damage, and grants MS on hero hit" {
    var r = try cassRig();
    defer r.deinit();
    const base_ms = c.st(r.g, r.me).?.ms;
    const hp0 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.4);
    const dmg_unpoisoned = hp0 - r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.run(0.40);
    try c.std.testing.expect(r.hasFx(.telegraph_ring));
    r.run(0.45);
    try c.std.testing.expect(c.st(r.g, r.me).?.ms > base_ms + 30.0);
    const hp1 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.4);
    try c.std.testing.expect(hp1 - r.foeHp(r.foe) > dmg_unpoisoned + 40.0);
}

test "cassiopeia W launches arcing bolts into grounded pools and R telegraphs cone" {
    var r = try cassRig();
    defer r.deinit();
    const expect = c.std.testing.expect;
    const hp0 = r.foeHp(r.foe);
    r.cast(1, r.foePos());
    r.run(0.35);
    var arcs: usize = 0;
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).arc_h > 0) {
        arcs += 1;
    };
    try c.std.testing.expectEqual(@as(usize, 5), arcs);
    r.run(0.30);
    var pools: usize = 0;
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == 1 and f.left > 0) {
        pools += 1;
    };
    try c.std.testing.expectEqual(@as(usize, 5), pools);
    const fb = c.buf(r.g, r.foe).?;
    try expect(fb.has(.grounded) and fb.has(.slow) and c.effect.blocksDash(fb));
    fb.* = .{};
    c.pos(r.g, r.foe).?.face = c.std.math.pi;
    r.cast(3, r.foePos());
    r.run(0.15);
    try expect(r.hasFx(.telegraph_cone));
    r.run(0.55);
    try expect(r.foeHp(r.foe) < hp0 and fb.has(.stun));
    fb.* = .{};
    c.hero(r.g, r.me).?.cd[3] = 0;
    c.pos(r.g, r.foe).?.face = 0;
    r.cast(3, r.foePos());
    r.run(0.7);
    try expect(!fb.has(.stun) and fb.has(.slow));
}

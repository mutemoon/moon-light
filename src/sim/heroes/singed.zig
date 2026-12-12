const c = @import("common.zig");

const K = .{ .p_r = @as(f32, 250.0), .p_cd = @as(f32, 10.0), .p_dur = @as(f32, 2.0), .p_cap = @as(u8, 25), .p_ms = @as(f32, 0.25), .q_drain = @as(f32, 13.0), .q_rad = @as(f32, 180.0), .q_dur = @as(f32, 3.25), .q_dt = @as(f32, 0.25), .q_step = @as(f32, 50.0), .q_tag = @as(u8, 1), .w_r = @as(f32, 1000.0), .w_rad = @as(f32, 265.0), .w_dur = @as(f32, 3.0), .w_spd = @as(f32, 1500.0), .w_arc = @as(f32, 2.8), .w_tag = @as(u8, 2), .e_r = @as(f32, 200.0), .e_dist = @as(f32, 400.0), .e_spd = @as(f32, 1200.0), .r_dur = @as(f32, 25.0), .r_dt = @as(f32, 0.12), .r_step = @as(f32, 28.0), .gw_amt = @as(f32, 0.40), .gw_dur = @as(f32, 1.0) };
const Tbl = .{ .q = [5]f32{ 5.0, 7.5, 10.0, 12.5, 15.0 }, .w = [5]f32{ 0.50, 0.55, 0.60, 0.65, 0.70 }, .e_dmg = [5]f32{ 50.0, 60.0, 70.0, 80.0, 90.0 }, .e_hp = [5]f32{ 0.06, 0.065, 0.07, 0.075, 0.08 }, .e_root = [5]f32{ 1.0, 1.25, 1.5, 1.75, 2.0 }, .r_stat = [3]f32{ 25.0, 55.0, 85.0 }, .r_reg = [3]f32{ 5.0, 11.0, 17.0 } };

pub const def: c.data.HeroDef = .{
    .name = "辛吉德",
    .title = "疯狂炼金师",
    .role = "近战 · 魔法坦克",
    .lore = "剧毒在背囊中沸腾，追逐他的背影即是踏入死地。",
    .passive = .{ "毒气滑行", "经过敌方英雄时获得可叠加的25%移速加成（上限25层，持续2秒）" },
    .base = .{ .hp = 650, .mp = 330, .hp_regen = 1.9, .mp_regen = 1.5, .ad = 63, .armor = 34, .mr = 32, .attack_speed = 0.625, .ms = 345, .range = 125 },
    .per = .{ .hp = 99, .mp = 45, .hp_regen = 0.13, .mp_regen = 0.11, .ad = 3.375, .armor = 4.7, .mr = 2.05, .as_pct = 0.019 },
    .projectile_speed = 0,
    .visual_base = .mordekaiser,
    .resource = .mana,
    .abilities = .{
        .{ .name = "毒药痕迹", .desc = "开关技能：每秒消耗13法力并在身后留下持续3.25秒的毒云，对经过敌人持续造成魔法伤害", .kind = .special, .style = .zone_magic, .cd = 0.5, .cd_per = 0, .mana = 0, .dmg = 5, .dmg_per = 2.5, .ap = 0.10, .dtype = .magic, .range = 180, .radius = 180, .windup = 0, .recover = 0 },
        .{ .name = "超级粘液", .desc = "向目标区域抛洒粘液持续3秒，减速并缚地敌人；将敌人投掷进粘液可触发禁锢", .kind = .special, .style = .zone_magic, .cd = 17, .cd_per = 1, .mana = 60, .dtype = .magic, .range = 1000, .radius = 265, .windup = 0.15, .recover = 0.12 },
        .{ .name = "强力投掷", .desc = "将目标过肩摔向身后，造成魔法伤害与最大生命值伤害；若落入超级粘液则禁锢1–2秒", .kind = .special, .style = .ult_control, .cd = 10, .cd_per = 0.5, .mana = 60, .dmg = 50, .dmg_per = 10, .ap = 0.55, .dtype = .magic, .range = 175, .radius = 175, .windup = 0.15, .recover = 0.12 },
        .{ .name = "疯狂药剂", .desc = "喝下药剂持续25秒，大幅提升法强、双抗、移速与回复，并使毒药施加重伤", .kind = .special, .style = .buff_haste, .cd = 100, .cd_per = 0, .mana = 100, .dtype = .magic, .range = 300, .radius = 300, .windup = 0.10, .recover = 0.10 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .boots, .liandrys, .merc_treads, .rylais, .riftmaker, .jaksho, .spirit_visage },
};

fn spawnPoisonCloud(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    _ = c.spawnZone(g, e, p, K.q_rad, K.q_dur, .{ .tag = K.q_tag, .slot = 0 });
}
fn landAdhesive(g: *c.Game, e: c.Entity, target_p: c.Vec2, slow_amt: f32) void {
    _ = c.spawnZone(g, e, target_p, K.w_rad, K.w_dur, .{ .tag = K.w_tag, .slot = 1, .cc_amt = slow_amt });
    g.emit(.{ .area = .{ .p = target_p, .dir = 0, .radius = K.w_rad, .a = &c.data.hero(.singed).abilities[1], .src = e } });
}
fn findFlingTarget(g: *c.Game, e: c.Entity, cursor: c.Vec2) c.Entity {
    const pos, const my_team = .{ c.posOf(g, e), c.teamOf(g, e) };
    var best: c.Entity = .none;
    var best_dist: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > K.e_r) continue;
        const cd = tp.dist(cursor);
        if (cd < best_dist) {
            best_dist = cd;
            best = r.e;
        }
    }
    return best;
}
fn inZone(g: *const c.Game, owner: c.Entity, tag: u8, p: ?c.Vec2, rad: f32) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.tag == tag and f.owner.eql(owner) and (p == null or p.?.dist(f.p) <= f.radius + rad)) return true;
    return false;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 1 or slot == 2) 60.0 + 10.0 * @as(f32, @floatFromInt(h.rank[slot] -| 1)) else if (slot == 3) 100.0 else 0.0;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return switch (slot) {
        0 => if (c.dynConst(h).u[0] == 0) h.mp >= K.q_drain * c.dt else true,
        2 => (if (cursor) |cur| !findFlingTarget(g, e, cur).isNone() else false) or !c.nearestEnemy(g, e, c.posOf(g, e), K.e_r).isNone(),
        else => true,
    };
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 0 and d.u[0] == 1) {
        d.u[0] = 0;
        h.cd[0], h.cd_max[0] = .{ 0.25, 0.5 };
        g.emit(.{ .release = .{ .src = e, .slot = 0, .p = c.posOf(g, e), .dir = 0, .a = &c.data.hero(h.kind).abilities[0] } });
        return true;
    }
    return false;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.pos(g, e) orelse return;
    const my_team = c.teamOf(g, e);
    d.stacks.tick(c.dt);
    for (0..c.types.team_size) |i| {
        c.tickDown(&d.f[4 + i], c.dt);
        const fe = g.heroes[1 - my_team][i];
        if (g.aliveUnit(fe) != null and d.f[4 + i] <= 0 and pos.p.dist(c.posOf(g, fe)) <= K.p_r) {
            d.f[4 + i] = K.p_cd;
            _ = d.stacks.add(K.p_cap, K.p_dur);
        }
    }
    if (d.f[2] > 0) {
        if (c.tickWindow(&d.f[2])) d.u[1], d.f[10] = .{ 0, 0 } else {
            d.f[10] += c.dt;
            if (d.f[10] >= K.r_dt and pos.p.dist(d.pt[3]) >= K.r_step) {
                d.f[10], d.pt[3] = .{ 0, pos.p };
                g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 90, .a = &c.data.hero(h.kind).abilities[3], .src = e, .variant = 1 } });
            }
        }
    }
    if (d.u[2] == 1 and c.tickWindow(&d.f[3])) {
        d.u[2] = 0;
        if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) != null) g.w.kill(d.ent[0]);
        d.ent[0] = .none;
        landAdhesive(g, e, d.pt[1], Tbl.w[@min(@as(usize, d.u[3]), Tbl.w.len - 1)]);
    }
    if (d.u[4] == 1 and c.tickWindow(&d.f[9])) {
        d.u[4] = 0;
        const tgt = d.ent[1];
        d.ent[1] = .none;
        var slam_p = d.pt[2];
        if (g.aliveUnit(tgt)) |tu| {
            slam_p = c.posOf(g, tgt);
            if (inZone(g, e, K.w_tag, slam_p, tu.radius)) _ = c.applyCc(g, e, tgt, .root, Tbl.e_root[@min(@as(usize, d.u[5]), Tbl.e_root.len - 1)], 1);
        }
        g.emit(.{ .area = .{ .p = slam_p, .dir = d.f[11], .radius = 140, .a = &c.data.hero(h.kind).abilities[2], .src = e } });
    }
    if (d.u[0] == 1) {
        const drain = K.q_drain * c.dt;
        if (h.mp < drain) d.u[0] = 0 else {
            h.mp -= drain;
            d.f[0] += c.dt;
            if (d.f[0] >= 0.18 and (pos.p.dist(d.pt[0]) >= K.q_step or d.f[0] >= 0.75)) {
                d.f[0], d.pt[0] = .{ 0, pos.p };
                spawnPoisonCloud(g, e, pos.p);
            }
        }
    }
    if (inZone(g, e, K.q_tag, null, 0)) {
        d.f[1] += c.dt;
        if (d.f[1] >= K.q_dt) {
            d.f[1] -= K.q_dt;
            const tick_dmg = Tbl.q[c.rankIdx(@max(1, h.rank[0]), 5)] + 0.10 * c.st(g, e).?.ap;
            const q_def = &c.data.hero(h.kind).abilities[0];
            const r_active = d.f[2] > 0;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const tu = r.get(.unit);
                if (tu.kind.structure() or !g.targetable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
                if (!inZone(g, e, K.q_tag, r.get(.pos).p, tu.radius)) continue;
                g.hit(.{ .src = e, .dst = r.e, .amount = tick_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = q_def.style });
                if (r_active) c.addBuff(g, r.e, .{ .kind = .grievous, .value = K.gw_amt, .time = K.gw_dur, .src = e });
            }
        }
    } else d.f[1] = 0;
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or f.tag != K.w_tag or !f.owner.eql(e)) continue;
        for (c.effect.queryCircle(g, e, my_team, f.p, f.radius, .{}).slice()) |dst| {
            _ = c.applyCc(g, e, dst, .slow, 0.25, f.cc_amt);
            _ = c.applyCc(g, e, dst, .grounded, 0.25, 1.0);
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[2] > 0 and d.u[1] > 0) {
        const ri = c.rankIdx(d.u[1], 3);
        const bonus, const reg = .{ Tbl.r_stat[ri], Tbl.r_reg[ri] };
        s.ap += bonus;
        s.armor += bonus;
        s.mr += bonus;
        s.ms += bonus;
        s.hp_regen += reg;
        s.mp_regen += reg;
    }
    if (d.stacks.count > 0) s.ms *= 1.0 + K.p_ms * @as(f32, @floatFromInt(d.stacks.count));
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g, const e, const h = .{ ctx.g, ctx.e, ctx.h };
    const d = c.dyn(h);
    const pos = c.pos(g, e) orelse return;
    const rank = @max(1, ctx.spell.rank);
    switch (ctx.spell.origin_slot) {
        0 => {
            d.u[0] = 1;
            d.f[0], d.f[1], d.pt[0] = .{ 0, K.q_dt * 0.5, pos.p };
            spawnPoisonCloud(g, e, pos.p);
        },
        1 => {
            const ri = c.rankIdx(rank, 5);
            const delta = ctx.cursor.sub(pos.p);
            const target_p = g.nav.snap(pos.p.add(delta.norm().mul(@min(delta.len(), K.w_r))));
            const actual_dist = target_p.dist(pos.p);
            if (d.u[2] == 1 and !d.ent[0].isNone() and g.w.get(d.ent[0], .proj) != null) g.w.kill(d.ent[0]);
            d.u[2], d.ent[0] = .{ 0, .none };
            if (actual_dist < 40.0) landAdhesive(g, e, target_p, Tbl.w[ri]) else {
                const fly_t = actual_dist / K.w_spd;
                d.u[2], d.u[3], d.f[3], d.pt[1] = .{ 1, @intCast(ri), fly_t, target_p };
                d.ent[0] = c.spawnLinear(g, e, target_p, ctx.spell.def, 0, .{ .start = pos.p, .speed = K.w_spd, .range = actual_dist, .width = 40, .color = c.style.vfx_pal.sand, .size = 32, .blockable = false, .reflectable = false, .arc_h = K.w_arc, .no_collide = true, .vfx_slot = 1 });
                g.fx(target_p, .{ .kind = .telegraph_ring, .dur = fly_t, .radius = K.w_rad, .team = c.teamOf(g, e), .color = c.style.vfx_pal.sand });
            }
        },
        2 => {
            const ri = c.rankIdx(rank, 5);
            const target = findFlingTarget(g, e, ctx.cursor);
            if (target.isNone()) return;
            const tu = c.unit(g, target) orelse return;
            const thp = c.hp(g, target) orelse return;
            const tp = c.posOf(g, target);
            const hp_bonus_raw = thp.max * Tbl.e_hp[ri];
            g.hit(.{ .src = e, .dst = target, .amount = Tbl.e_dmg[ri] + (if (tu.kind == .hero) hp_bonus_raw else @min(300.0, hp_bonus_raw)) + 0.55 * ctx.stats.ap, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            const back_dir = if (pos.p.dist(tp) > 5.0) pos.p.sub(tp).norm() else c.Vec2.fromAngle(pos.face).mul(-1.0);
            var throw_d = K.e_dist;
            while (throw_d > 100.0 and !g.nav.walkable(pos.p.add(back_dir.mul(throw_d)))) throw_d -= 25.0;
            const land_p = c.kits.clampPos(g, target, g.nav.snap(pos.p.add(back_dir.mul(throw_d))));
            const tb = c.buf(g, target);
            if (tb == null or (!tb.?.has(.unstoppable) and !tb.?.has(.stasis))) {
                const throw_dur = c.std.math.clamp(tp.dist(land_p) / K.e_spd, 0.30, 0.55);
                if (c.mov(g, target)) |tm| c.movement.dashTo(tm, tp, land_p, K.e_spd, 254);
                _ = c.applyCc(g, e, target, .knockup, throw_dur, 1);
                d.u[4], d.u[5], d.f[9], d.f[11], d.pt[2], d.ent[1] = .{ 1, @intCast(ri), throw_dur, back_dir.angle(), land_p, target };
            }
        },
        3 => {
            d.u[1], d.f[2], d.f[10], d.pt[3] = .{ @min(3, rank), K.r_dur, 0, pos.p };
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 180, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist < 700 and c.dynConst(ctx.h).f[2] <= 0 and (my_hp.hp < my_hp.max * 0.85 or ctx.ehp.hp > my_hp.max * 0.25)) ctx.cast(ctx.tp) else false,
        0 => if (c.dynConst(ctx.h).u[0] == 0 and ctx.dist < 550 and ctx.h.mp > 80) ctx.cast(ctx.tp) else false,
        1 => c.aiLead(ctx, K.w_r * 0.92, 0.20),
        2 => c.aiTarget(ctx, K.e_r + 65),
        else => false,
    };
}
fn singedRig(dx: f32, dy: f32) !c.Rig {
    var r = try c.Rig.init(.singed);
    r.maxFoe();
    r.run(0.05);
    r.fullMp();
    if (dx != 0 or dy != 0) r.foeAt(r.myPos().x + dx, r.myPos().y + dy);
    return r;
}

test "singed passive grants move speed stacks near enemy heroes" {
    var r = try singedRig(800, 0);
    defer r.deinit();
    r.run(0.05);
    const spot = r.myPos();
    const ms_base = c.st(r.g, r.me).?.ms;
    r.foeAt(spot.x + 150, spot.y);
    r.run(0.05);
    try c.std.testing.expect(c.dynConst(c.hero(r.g, r.me).?).stacks.count == 1 and c.st(r.g, r.me).?.ms > ms_base * 1.20);
}
test "singed Q toggles poison trail, drains mana, and damages enemies" {
    var r = try singedRig(120, 0);
    defer r.deinit();
    const h, const spot = .{ c.hero(r.g, r.me).?, r.myPos() };
    const mp_before, const foe_before = .{ h.mp, r.foeHp(r.foe) };
    r.cast(0, spot);
    r.run(1.0);
    try c.std.testing.expect(c.dynConst(h).u[0] == 1 and h.mp < mp_before and r.foeHp(r.foe) < foe_before);
    r.cast(0, spot);
    r.run(0.05);
    try c.std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[0]);
}
test "singed W grounds and slows enemies" {
    var r = try singedRig(450, 0);
    defer r.deinit();
    r.cast(1, r.foePos());
    r.run(0.25);
    var saw_tel = false;
    var fq = r.g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| saw_tel = saw_tel or (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.w_rad);
    try c.std.testing.expect(saw_tel and !r.hasBuff(r.foe, .grounded));
    r.run(0.35);
    try c.std.testing.expect(r.hasBuff(r.foe, .slow) and r.hasBuff(r.foe, .grounded) and inZone(r.g, r.me, K.w_tag, null, 0));
}
test "singed E flings enemy behind and roots when thrown into W adhesive" {
    var r = try singedRig(100, 100);
    defer r.deinit();
    const spot = r.myPos();
    r.cast(1, spot.add(.{ .x = -280, .y = -280 }));
    r.run(0.50);
    const foe_before = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.70);
    try c.std.testing.expect(r.foeHp(r.foe) < foe_before and r.foePos().x < spot.x - 100 and r.foePos().y < spot.y - 100 and r.hasBuff(r.foe, .root));
}
test "singed R boosts stats and poison applies grievous wounds" {
    var r = try singedRig(120, 0);
    defer r.deinit();
    const spot = r.myPos();
    const st_before = c.st(r.g, r.me).?.*;
    r.cast(3, spot);
    r.run(0.30);
    const st_after = c.st(r.g, r.me).?.*;
    try c.std.testing.expect(st_after.ap >= st_before.ap + 80 and st_after.armor >= st_before.armor + 80 and st_after.mr >= st_before.mr + 80);
    r.cast(0, spot);
    r.run(0.45);
    try c.std.testing.expect(r.hasBuff(r.foe, .grievous));
}

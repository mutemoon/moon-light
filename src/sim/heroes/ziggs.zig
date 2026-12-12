const c = @import("common.zig");

const K = .{ .p_cd = @as(f32, 12.0), .q_tmin = @as(f32, 120.0), .q_tmax = @as(f32, 850.0), .q_tot = @as(f32, 1400.0), .q_spd = @as(f32, 1700.0), .q_det = @as(f32, 75.0), .q_exp = @as(f32, 150.0), .q_a1 = @as(f32, 2.2), .q_a2 = @as(f32, 1.1), .q_a3 = @as(f32, 0.55), .w_rng = @as(f32, 1000.0), .w_rad = @as(f32, 275.0), .w_fuse = @as(f32, 4.0), .w_throw = @as(f32, 0.14), .w_kb = @as(f32, 320.0), .w_dash = @as(f32, 480.0), .e_rng = @as(f32, 900.0), .e_mrad = @as(f32, 70.0), .e_arm = @as(f32, 0.25), .e_throw = @as(f32, 0.20), .e_dur = @as(f32, 10.0), .e_slow = @as(f32, 1.5), .e_tag = @as(u8, 2), .r_rng = @as(f32, 5000.0), .r_out = @as(f32, 525.0), .r_in = @as(f32, 260.0), .r_arc = @as(f32, 9.0) };

pub const def: c.data.HeroDef = .{
    .name = "吉格斯",
    .title = "爆破鬼才",
    .role = "法师 · 炮台",
    .lore = "痴迷于海克斯爆炸的约德尔爆破专家，用弹跳炸弹、地雷与超级飞弹拆毁防线。",
    .passive = .{ "短引线", "每 12 秒强化下次普攻，附带 20–184 (+50% AP) 魔法伤害（对建筑 +75%）；每次施法缩短 4–6 秒冷却。" },
    .base = .{ .hp = 606, .mp = 480, .hp_regen = 1.3, .mp_regen = 1.6, .ad = 55, .armor = 21, .mr = 30, .attack_speed = 0.656, .ms = 325, .range = 550 },
    .per = .{ .hp = 106, .mp = 23.5, .hp_regen = 0.12, .mp_regen = 0.16, .ad = 3.1, .armor = 4.7, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1500,
    .visual_base = .aatrox,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .void_staff, .zhonyas },
    .abilities = .{
        .{ .name = "弹跳炸弹", .desc = "投掷可弹跳最多 2 次的炸弹（850/1400 范围），爆炸造成 80/130/180/230/280 (+60–80% AP) 魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 6, .cd_per = 0.5, .mana = 50, .dmg = 80, .dmg_per = 50, .ap = 0.60, .dtype = .magic, .range = K.q_tot, .radius = K.q_exp, .windup = 0.20, .recover = 0.10 },
        .{ .name = "炸药包", .desc = "放置炸药包（4 秒或再按引爆），造成 70/105/140/175/210 (+50% AP) 魔法伤害并击退敌人与自己。", .kind = .special, .style = .zone_magic, .cd = 20, .cd_per = 2, .mana = 80, .dmg = 70, .dmg_per = 35, .ap = 0.50, .dtype = .magic, .range = K.w_rng, .radius = K.w_rad, .windup = 0.15, .recover = 0.10 },
        .{ .name = "海克斯爆破雷区", .desc = "布下 11 颗持续 10 秒的地雷，每颗造成 30/70/110/150/190 (+25–45% AP) 魔法伤害并减速 10–50%。", .kind = .special, .style = .zone_magic, .cd = 16, .cd_per = 0, .mana = 70, .dmg = 30, .dmg_per = 40, .ap = 0.25, .dtype = .magic, .range = K.e_rng, .radius = 250, .cc = .slow, .cc_amt = 0.10, .cc_dur = K.e_slow, .windup = 0.20, .recover = 0.15 },
        .{ .name = "超级炸弹", .desc = "发射超远距离巨型炸弹（5000 范围），中心造成 300/500/700 (+100% AP) 魔法伤害，外圈造成 65% 伤害。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 25, .mana = 100, .dmg = 300, .dmg_per = 200, .ap = 1.00, .dtype = .magic, .range = K.r_rng, .radius = K.r_out, .windup = 0.25, .recover = 0.15 },
    },
};

fn clampToRange(origin: c.Vec2, cursor: c.Vec2, max_range: f32) c.Vec2 {
    const d = cursor.sub(origin);
    const len = d.len();
    return if (len <= max_range) cursor else origin.add(d.mul(max_range / len));
}
fn projAlive(g: *const c.Game, pe: c.Entity) bool {
    return !pe.isNone() and g.w.get(pe, .proj) != null;
}
fn killProj(g: *c.Game, pe: *c.Entity) void {
    if (projAlive(g, pe.*)) g.w.kill(pe.*);
    pe.* = .none;
}
fn spawnArcBomb(g: *c.Game, e: c.Entity, a: *const c.data.Ability, start: c.Vec2, dir: c.Vec2, spd: f32, range: f32, width: f32, size: f32, arc_h: f32, blockable: bool) c.Entity {
    return c.spawnLinear(g, e, start.add(dir), a, 0, .{ .start = start, .dir = dir, .speed = spd, .range = range, .width = width, .dtype = .magic, .size = size, .blockable = blockable, .reflectable = false, .arc_h = arc_h, .no_collide = true });
}
fn clearQ(h: *c.comp.Hero) void {
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.ent[0] = .none;
    h.spell.alt_cd[1] = 0;
}
fn resetW(h: *c.comp.Hero, full_cd: f32) void {
    h.kit.dyn.u[1] = 0;
    h.kit.dyn.u[4] = 0;
    h.kit.dyn.f[0] = 0;
    h.kit.dyn.ent[2] = .none;
    h.spell.alt_cd[2] = 0;
    h.cd[1] = full_cd;
    h.cd_max[1] = full_cd;
}
fn armSatchelW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, w_pos: c.Vec2) void {
    g.fields.clearSlot(g, e, 1);
    _ = c.spawnZone(g, e, w_pos, K.w_rad, h.spell.alt_cd[2], .{ .slot = 1 });
    g.fx(w_pos, .{ .kind = .telegraph_ring, .dur = h.spell.alt_cd[2], .radius = K.w_rad, .team = team, .color = c.style.vfx_pal.flame });
    g.emit(.{ .area = .{ .p = w_pos, .dir = 0, .radius = K.w_rad, .a = &def.abilities[1], .src = e, .variant = 1 } });
}
fn detonateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const sc = &h.spell.charges;
    const w_pos = c.Vec2.init(sc[2].timer, sc[2].recharge);
    g.fields.clearSlot(g, e, 1);
    killProj(g, &h.kit.dyn.ent[2]);
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.w_rad and fr.get(.pos).p.dist(w_pos) < 5.0) g.w.kill(fr.e);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), w_pos, K.w_rad, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = sc[3].timer, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        c.displaceUnit(g, dst, w_pos, K.w_kb);
        _ = c.applyCc(g, e, dst, .knockup, 0.35, 0);
    }
    const my_pos = c.posOf(g, e);
    if (my_pos.dist(w_pos) <= K.w_rad) {
        const dir = if (my_pos.dist(w_pos) < 5.0) c.Vec2.fromAngle(if (c.pos(g, e)) |p| p.face else 0) else my_pos.sub(w_pos).norm();
        _ = c.dashUnit(g, e, .{ .cursor = my_pos.add(dir.mul(K.w_dash)), .range = K.w_dash, .speed = 1400, .wall_mode = .cross_if_landable });
    }
    g.emit(.{ .area = .{ .p = w_pos, .dir = 0, .radius = K.w_rad, .a = &def.abilities[1], .src = e, .variant = 0 } });
    resetW(h, sc[3].recharge);
}
fn minePos(center: c.Vec2, idx: usize) c.Vec2 {
    if (idx == 0) return center;
    const tau = c.std.math.pi * 2.0;
    if (idx <= 5) return center.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(idx - 1)) * tau / 5.0).mul(105.0));
    return center.add(c.Vec2.fromAngle((@as(f32, @floatFromInt(idx - 6)) + 0.5) * tau / 5.0).mul(200.0));
}
fn spawnMinefield(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2, dmg: f32, slow_amt: f32) void {
    g.fields.clearSlot(g, e, 2);
    for (0..11) |idx| _ = c.spawnTrap(g, e, minePos(center, idx), K.e_mrad, .{ .arm_t = K.e_arm, .dur = K.e_dur, .cc = .slow, .cc_dur = K.e_slow, .cc_amt = slow_amt, .tag = K.e_tag, .slot = 2 });
    h.kit.dyn.pt[0] = center;
    h.kit.dyn.f[4..6].* = .{ dmg, K.e_dur };
    h.kit.dyn.perm_u = 0x07FF;
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = 250.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (h.spell.overrides[slot].active) return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
    return switch (slot) {
        0 => c.manaLinear(h.rank[0], 50, 5),
        1 => if (h.kit.dyn.u[1] == 1) 0 else 80.0,
        2 => c.manaLinear(h.rank[2], 70, 10),
        else => 100.0,
    };
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[0] <= 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (h.spell.alt_cd[0] > 0) return .{};
    var bonus = c.effect.levelLerp(h.level, 20.0, 184.0) + 0.50 * c.statsOf(g, e).ap;
    if (c.unit(g, target)) |tu| if (tu.kind.structure()) {
        bonus *= 1.75;
    };
    return .{ .magic_bonus = bonus, .hit_style = .aatrox_q };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.spell.alt_cd[0] <= 0) {
        h.spell.alt_cd[0] = K.p_cd;
        h.spell.alt_cd_max[0] = K.p_cd;
    }
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 1 and h.kit.dyn.u[1] == 1) return;
    c.tickDown(&h.spell.alt_cd[0], c.effect.levelLerp(h.level, 4.0, 6.0));
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 1 or h.kit.dyn.u[1] != 1) return false;
    if (h.kit.dyn.u[4] == 1) h.kit.dyn.u[4] = 2 else detonateW(g, e, h);
    return true;
}
fn landFlight(g: *c.Game, pe: *c.Entity, rem: *f32) ?bool {
    rem.* -= c.dt;
    const alive = projAlive(g, pe.*);
    if (alive and rem.* > 0) return null;
    const blocked = !alive and rem.* > c.dt * 1.5;
    killProj(g, pe);
    return !blocked;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    switch (ctx.slot) {
        0 => {
            const d0 = c.std.math.clamp(ctx.cursor.dist(p), K.q_tmin, K.q_tmax);
            const dir = c.dirTo(p, ctx.cursor);
            d.u[0] = 3;
            ctx.h.spell.alt_cd[1] = d0 / K.q_spd;
            ctx.h.spell.alt_cd_max = .{ dir.x, dir.y, d0, ctx.dmg + 0.05 * @as(f32, @floatFromInt(c.rankIdx(rank, 5))) * ctx.stats.ap };
            ctx.h.spell.charges[0] = .{ .timer = p.x, .recharge = p.y };
            ctx.h.spell.charges[1] = .{ .timer = d0, .recharge = 0 };
            d.ent[0] = spawnArcBomb(ctx.g, ctx.e, &def.abilities[0], p, dir, K.q_spd, d0, K.q_det, 38, c.std.math.clamp(d0 / 360.0, 1.1, K.q_a1), true);
        },
        1 => {
            const w_pos = clampToRange(p, ctx.cursor, K.w_rng);
            const dist = w_pos.dist(p);
            d.u[1] = 1;
            ctx.h.spell.alt_cd[2] = K.w_fuse;
            ctx.h.spell.charges[2] = .{ .timer = w_pos.x, .recharge = w_pos.y };
            ctx.h.spell.charges[3] = .{ .timer = ctx.dmg, .recharge = ctx.spell.def.cooldown(rank, ctx.stats) };
            ctx.h.cd[1] = 0;
            if (dist >= 20.0) {
                d.u[4] = 1;
                d.f[0] = K.w_throw;
                d.ent[2] = spawnArcBomb(ctx.g, ctx.e, ctx.spell.def, p, c.dirTo(p, w_pos), dist / K.w_throw, dist, 40.0, 36, 1.6, true);
            } else {
                d.u[4] = 0;
                d.f[0] = 0;
                d.ent[2] = .none;
                armSatchelW(ctx.g, ctx.e, ctx.h, c.teamOf(ctx.g, ctx.e), w_pos);
            }
        },
        2 => {
            const center = clampToRange(p, ctx.cursor, K.e_rng);
            const e_dmg = ctx.dmg + 0.05 * @as(f32, @floatFromInt(c.rankIdx(rank, 5))) * ctx.stats.ap;
            const slow_amt = 0.10 * @as(f32, @floatFromInt(rank));
            const dist = center.dist(p);
            if (dist >= 20.0) {
                d.u[3] = 1;
                d.f[1..4].* = .{ K.e_throw, e_dmg, slow_amt };
                d.pt[1] = center;
                d.ent[3] = spawnArcBomb(ctx.g, ctx.e, ctx.spell.def, p, c.dirTo(p, center), dist / K.e_throw, dist, 45.0, 40, 2.0, true);
            } else spawnMinefield(ctx.g, ctx.e, ctx.h, center, e_dmg, slow_amt);
        },
        3 => {
            const r_pos = clampToRange(p, ctx.cursor, K.r_rng);
            const dist = r_pos.dist(p);
            const flight_t = c.std.math.clamp(dist / 1600.0, 0.85, 1.80);
            d.u[2] = 1;
            ctx.h.spell.alt_cd[3] = flight_t;
            d.channel.cursor = r_pos;
            d.channel.t = ctx.dmg;
            ctx.g.fx(r_pos, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = K.r_out, .inner = K.r_in, .team = c.teamOf(ctx.g, ctx.e), .color = c.style.vfx_pal.blood });
            d.ent[1] = if (dist >= 15.0) spawnArcBomb(ctx.g, ctx.e, ctx.spell.def, p, c.dirTo(p, r_pos), dist / flight_t, dist, 80.0, 68, K.r_arc, false) else .none;
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const d = c.dyn(h);
    if (d.u[0] > 0) {
        const q_alive = projAlive(g, d.ent[0]);
        if (!q_alive and h.spell.alt_cd[1] > c.dt * 1.5) clearQ(h) else if (h.spell.alt_cd[1] <= 0 or !q_alive) {
            killProj(g, &d.ent[0]);
            const dir = c.Vec2.init(h.spell.alt_cd_max[0], h.spell.alt_cd_max[1]);
            const seg_dist = h.spell.charges[1].timer;
            const cur_p = c.Vec2.init(h.spell.charges[0].timer, h.spell.charges[0].recharge).add(dir.mul(seg_dist));
            const traveled = h.spell.charges[1].recharge + seg_dist;
            h.spell.charges[0] = .{ .timer = cur_p.x, .recharge = cur_p.y };
            h.spell.charges[1].recharge = traveled;
            if (c.effect.queryCircle(g, e, team, cur_p, K.q_det, .{}).len > 0 or d.u[0] == 1 or traveled >= K.q_tot - 1.0) {
                _ = c.circleHit(g, e, cur_p, K.q_exp, &def.abilities[0], h.spell.alt_cd_max[3], .{}, .{});
                g.emit(.{ .area = .{ .p = cur_p, .dir = 0, .radius = K.q_exp, .a = &def.abilities[0], .src = e, .variant = 0 } });
                clearQ(h);
            } else {
                g.emit(.{ .area = .{ .p = cur_p, .dir = dir.angle(), .radius = K.q_det, .a = &def.abilities[0], .src = e, .variant = 1 } });
                d.u[0] -= 1;
                const next_seg = @max(60.0, @min(h.spell.alt_cd_max[2] * (if (d.u[0] == 2) @as(f32, 0.45) else @as(f32, 0.25)), K.q_tot - traveled));
                h.spell.charges[1].timer = next_seg;
                h.spell.alt_cd[1] = next_seg / K.q_spd;
                d.ent[0] = spawnArcBomb(g, e, &def.abilities[0], cur_p, dir, K.q_spd, next_seg, K.q_det, 38, if (d.u[0] == 2) K.q_a2 else K.q_a3, true);
            }
        }
    }
    if (d.u[1] == 1) {
        if (d.u[4] > 0) if (landFlight(g, &d.ent[2], &d.f[0])) |landed| {
            if (!landed) resetW(h, h.spell.charges[3].recharge) else {
                const queued = d.u[4] == 2;
                d.u[4] = 0;
                d.f[0] = 0;
                armSatchelW(g, e, h, team, c.Vec2.init(h.spell.charges[2].timer, h.spell.charges[2].recharge));
                if (queued) detonateW(g, e, h);
            }
        };
        if (d.u[1] == 1) if (h.spell.alt_cd[2] <= 0) detonateW(g, e, h) else {
            h.cd[1] = 0;
        };
    }
    if (d.u[3] == 1) if (landFlight(g, &d.ent[3], &d.f[1])) |landed| {
        d.u[3] = 0;
        d.f[1] = 0;
        if (landed) spawnMinefield(g, e, h, d.pt[1], d.f[2], d.f[3]);
    };
    if (d.perm_u != 0) {
        c.tickDown(&d.f[5], c.dt);
        for (0..11) |idx| {
            const bit: u16 = @as(u16, 1) << @intCast(idx);
            if ((d.perm_u & bit) == 0) continue;
            const mp = minePos(d.pt[0], idx);
            if (!(for (g.fields.list) |f| {
                if (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.tag == K.e_tag and f.p.dist(mp) < 2.0) break true;
            } else false)) {
                d.perm_u &= ~bit;
                if (d.f[5] > 0.05) _ = c.circleHit(g, e, mp, K.e_mrad, &def.abilities[2], d.f[4], .{}, .{});
                g.emit(.{ .area = .{ .p = mp, .dir = 0, .radius = K.e_mrad, .a = &def.abilities[2], .src = e, .variant = 0 } });
            }
        }
    }
    if (d.u[2] == 1 and h.spell.alt_cd[3] <= 0) {
        const center = d.channel.cursor;
        killProj(g, &d.ent[1]);
        for (c.effect.queryCircle(g, e, team, center, K.r_out, .{}).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = if (c.posOf(g, dst).dist(center) <= K.r_in + c.radiusOf(g, dst)) d.channel.t else d.channel.t * 0.65, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
        g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.r_out, .a = &def.abilities[3], .src = e, .variant = 0 } });
        d.u[2] = 0;
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot == 1 and ctx.h.kit.dyn.u[1] == 1) {
        const w_pos = c.Vec2.init(ctx.h.spell.charges[2].timer, ctx.h.spell.charges[2].recharge);
        return if (ctx.tp.dist(w_pos) <= K.w_rad * 0.95) ctx.cast(ctx.tp) else false;
    }
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, K.q_tot * 0.92, 0.25),
        1 => c.aiLead(ctx, K.w_rng * 0.90, 0.15),
        2 => c.aiLead(ctx, K.e_rng * 0.92, 0.20),
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.65 or ctx.dist > K.q_tot) c.aiLead(ctx, K.r_rng * 0.90, 0.35) else false,
        else => false,
    };
}

const t = c.std.testing;
fn sawArea(g: *const c.Game, slot: usize) bool {
    for (g.events.items) |ev| if (ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[slot].name)) return true;
    return false;
}
fn rigZiggs(foe_x: f32) !c.Rig {
    var r = try c.Rig.init(.ziggs);
    r.foeAt(foe_x, 7000);
    r.fullMp();
    return r;
}
fn goZiggs(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn hasRingFx(r: *const c.Rig, rad: f32, inner: ?f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == rad and (inner == null or fr.get(.fx).inner == inner.?)) return true;
    return false;
}
fn countZiggsFields(r: *const c.Rig, kind: c.field.Kind, slot: u8) usize {
    var n: usize = 0;
    for (r.g.fields.list) |f| if (f.kind == kind and f.owner.eql(r.me) and f.slot == slot) {
        n += 1;
    };
    return n;
}
test "ziggs passive empowers basic attack and refunds cooldown on cast" {
    var r = try rigZiggs(6750);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    try t.expect(empoweredAttack(r.g, r.me, h));
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.8);
    try t.expect(r.foeHp(r.foe) < hp0 - 100 and !empoweredAttack(r.g, r.me, h));
    const cd0 = h.spell.alt_cd[0];
    goZiggs(&r, 2, .{ .x = 6750, .y = 7000 }, 0.4);
    try t.expect(h.spell.alt_cd[0] < cd0 - 4.0);
}
test "ziggs Q bounces to hit distant target" {
    var r = try rigZiggs(7550);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    goZiggs(&r, 0, .{ .x = 7150, .y = 7000 }, 0.35);
    var pq = r.g.w.query(&.{.proj});
    try t.expect(while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).arc_h > 0) break true;
    } else false);
    r.run(0.8);
    try t.expect(r.foeHp(r.foe) < hp0 - 120 and sawArea(r.g, 0));
}
test "ziggs W knocks enemy back and displaces ziggs on recast" {
    var r = try rigZiggs(6560);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const my_x0 = r.myPos().x;
    const foe_x0 = r.foePos().x;
    goZiggs(&r, 1, .{ .x = 6480, .y = 7000 }, 0.35);
    try t.expect(h.kit.dyn.u[1] == 1 and hasRingFx(&r, K.w_rad, null) and countZiggsFields(&r, .ground_zone, 1) > 0);
    goZiggs(&r, 1, .{ .x = 6480, .y = 7000 }, 0.45);
    try t.expect(h.kit.dyn.u[1] == 0 and r.myPos().x < my_x0 - 100 and r.foePos().x > foe_x0 + 100);
}
test "ziggs E spawns 11 slowing mines and R deals center vs outer damage" {
    var r = try rigZiggs(6900);
    defer r.deinit();
    const foe2 = r.g.heroes[1][1];
    r.maxFoe();
    r.maxLevel(foe2);
    const hp_before_e = r.foeHp(r.foe);
    goZiggs(&r, 2, .{ .x = 6900, .y = 7000 }, 0.5);
    try t.expectEqual(@as(usize, 11), countZiggsFields(&r, .trap, 2));
    r.run(0.3);
    try t.expect(r.foeHp(r.foe) < hp_before_e - 80 and r.hasBuff(r.foe, .slow));
    r.run(0.5);
    r.g.teleport(r.foe, .{ .x = 8000, .y = 7000 });
    r.g.teleport(foe2, .{ .x = 8400, .y = 7000 });
    r.tick();
    r.fullMp();
    const hp1_0 = r.foeHp(r.foe);
    const hp2_0 = r.foeHp(foe2);
    goZiggs(&r, 3, .{ .x = 8000, .y = 7000 }, 0.45);
    try t.expect(hasRingFx(&r, K.r_out, K.r_in));
    r.run(1.15);
    try t.expect(hp1_0 - r.foeHp(r.foe) > 300 and hp2_0 - r.foeHp(foe2) > 150 and hp1_0 - r.foeHp(r.foe) > hp2_0 - r.foeHp(foe2) and sawArea(r.g, 3));
}

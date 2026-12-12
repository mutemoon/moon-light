const c = @import("common.zig");

const K = .{ .hold = @as(f32, 5.8), .rad = @as(f32, 75.0), .air = @as(f32, 1.05), .ground = @as(f32, 0.75), .tag = @as(u8, 71), .catch_d = @as(f32, 130.0), .e_hw = @as(f32, 130.0) };

pub const def: c.data.HeroDef = .{
    .name = "德莱文",
    .title = "荣耀行刑官",
    .role = "射手",
    .lore = "在聚光灯下挥舞双斧的处刑射手，接住回旋飞斧不断叠加崇拜并在击杀时兑现赏金。",
    .passive = .{ "德莱文联盟", "接住旋转飞斧或击杀单位获得崇拜层数；击杀敌方英雄时消耗所有层数获得额外金币。" },
    .base = .{ .hp = 675, .mp = 360, .hp_regen = 0.75, .mp_regen = 1.6, .ad = 62, .armor = 29, .mr = 30, .attack_speed = 0.679, .ms = 330, .range = 550 },
    .per = .{ .hp = 104, .mp = 39, .hp_regen = 0.14, .mp_regen = 0.13, .ad = 3.6, .armor = 4.5, .mr = 1.3, .as_pct = 0.027 },
    .projectile_speed = 1700,
    .visual_base = .sett,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .bloodthirster, .berserkers, .infinity_edge, .trinity_force, .eclipse, .bastionbreaker },
    .abilities = .{
        .{ .name = "旋转飞斧", .desc = "强化下次普攻造成额外物理伤害并使斧头弹落地面，接住后刷新 W 冷却并最多维持两把飞斧。", .kind = .special, .style = .buff_haste, .cd = 12, .cd_per = 1, .mana = 45, .dmg = 40, .dmg_per = 5, .dtype = .physical, .range = 550, .windup = 0, .recover = 0 },
        .{ .name = "血性冲刺", .desc = "获得衰减移动速度、攻击速度与幽灵状态；接住飞斧会立即重置本技能冷却。", .kind = .special, .style = .buff_haste, .cd = 12, .cd_per = 0, .mana = 40, .dtype = .physical, .range = 550, .windup = 0, .recover = 0 },
        .{ .name = "开道利斧", .desc = "沿直线投出双斧，造成物理伤害并将命中敌人向两侧击退并减速 2 秒。", .kind = .special, .style = .bolt_phys, .cd = 18, .cd_per = 1, .mana = 70, .dmg = 75, .dmg_per = 35, .dtype = .physical, .range = 1100, .radius = K.e_hw, .speed = 1400, .cc = .slow, .cc_amt = 0.2, .cc_dur = 2.0, .windup = 0.25, .recover = 0.1 },
        .{ .name = "冷血追猎", .desc = "向全图发射回旋双斧造成物理伤害，生命值低于崇拜层数的敌方英雄将被直接处决。", .kind = .special, .style = .ult_burst, .cd = 100, .cd_per = 10, .mana = 100, .dmg = 200, .dmg_per = 100, .dtype = .physical, .range = 14000, .radius = 120, .speed = 2200, .pierce = true, .windup = 0.4, .recover = 0.1 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 1) return @max(20.0, 40.0 - 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))));
    return c.slotMana(h, slot);
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[1] > 0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[0] > 0 and h.kit.dyn.f[0] > 0;
}
fn holdAxe(h: *c.comp.Hero) void {
    h.kit.dyn.u[0] = @min(2, h.kit.dyn.u[0] + 1);
    h.kit.dyn.f[0] = K.hold;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[0] == 0 or h.kit.dyn.f[0] <= 0) return .{};
    h.kit.dyn.f[0] = K.hold;
    const tu = c.unit(g, target) orelse return .{};
    if (tu.kind.structure()) return .{};
    const rk: f32 = @floatFromInt(@max(1, h.rank[0]) - 1);
    const bonus_dmg = (40.0 + 5.0 * rk) + (0.75 + 0.10 * rk) * bonusAd(h, c.st(g, e).?.*);
    h.kit.dyn.u[0] -= 1;
    h.kit.dyn.u[1] +|= 1;
    return .{ .bonus = bonus_dmg, .hit_style = .arc_slash, .vfx_slot = 0, .vfx_variant = 0 };
}
fn spawnAxePickup(g: *c.Game, e: c.Entity, dst: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const pos = c.posOf(g, e);
    const dst_pos = c.posOf(g, dst);
    const m = c.mov(g, e);
    const raw_drop = if (m != null and m.?.moving) pos.add(c.dirTo(pos, m.?.goal).mul(140.0)) else pos.add(c.Vec2.fromAngle(g.prng.random().float(f32) * c.std.math.pi * 2.0).mul(55.0));
    const drop_pos = g.nav.snap(raw_drop);
    g.emit(.{ .area = .{ .p = dst_pos, .dir = c.dirTo(pos, dst_pos).angle(), .radius = 85, .a = &def.abilities[0], .src = e, .variant = 2 } });
    const bounce_dist = @max(10.0, dst_pos.dist(drop_pos));
    _ = c.spawnLinear(g, e, drop_pos, &def.abilities[0], 0, .{ .start = dst_pos, .dir = c.dirTo(dst_pos, drop_pos), .speed = @max(80.0, bounce_dist / K.air), .range = bounce_dist, .width = 40, .dtype = .physical, .pierce = true, .color = def.abilities[0].color, .size = 48, .blockable = false, .reflectable = false, .arc_h = 3.8, .no_collide = true, .vfx_variant = 1 });
    const slot_idx = g.fields.spawnGroundZone(e, u.team, drop_pos, K.rad, K.air + 0.05, 0, 0, .physical) orelse return;
    g.fields.list[slot_idx].slot = 0;
    g.fields.list[slot_idx].tag = K.tag;
    const track_i: usize = if (h.kit.dyn.u[4] == 0) 0 else if (h.kit.dyn.u[5] == 0) 1 else blk: {
        const next = h.kit.dyn.u[6] & 1;
        h.kit.dyn.u[6] ^= 1;
        break :blk next;
    };
    h.kit.dyn.u[4 + track_i] = @intCast(slot_idx + 1);
    h.kit.dyn.pt[track_i] = drop_pos;
    h.kit.dyn.f[2 + track_i] = K.air;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc) return;
    if (flags.basic and h.kit.dyn.u[1] > 0) {
        h.kit.dyn.u[1] -= 1;
        spawnAxePickup(g, src, dst, h);
        return;
    }
    if (!flags.ability) return;
    if (!h.kit.dyn.ent[1].isNone()) if (g.w.get(h.kit.dyn.ent[1], .proj)) |ep| if (ep.nhits > h.kit.dyn.u[7] and ep.hits[ep.nhits - 1].eql(dst)) {
        h.kit.dyn.u[7] = ep.nhits;
        const dp = c.posOf(g, dst);
        const src_p = c.posOf(g, src);
        const on_line = src_p.add(ep.dir.mul(dp.sub(src_p).dot(ep.dir)));
        c.displaceUnit(g, dst, if (dp.dist(on_line) < 5.0) on_line.sub(c.Vec2.init(-ep.dir.y, ep.dir.x).mul(10.0)) else on_line, 180);
        _ = c.applyCc(g, src, dst, .slow, 2.0, 0.20 + 0.05 * @as(f32, @floatFromInt(@max(1, h.rank[2]) - 1)));
        return;
    };
    if (tu.kind == .hero and h.kit.dyn.f[4] > 0) {
        if (h.kit.dyn.f[6] <= 0 and !h.kit.dyn.ent[0].isNone()) if (g.w.get(h.kit.dyn.ent[0], .proj)) |rp| if (rp.mode == .boomerang_out) {
            h.kit.dyn.f[6] = 0.35;
        };
        if (h.kit.dyn.perm_u > 0) if (c.hp(g, dst)) |dhp| if (dhp.hp > 0 and dhp.hp <= @as(f32, @floatFromInt(h.kit.dyn.perm_u))) g.hit(.{ .src = src, .dst = dst, .amount = dhp.hp + dhp.shield + 100.0, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind == .hero) {
        g.giveGold(killer, 25.0 + 2.0 * @as(f32, @floatFromInt(kh.kit.dyn.perm_u)), if (c.pos(g, victim)) |vp| vp.p else if (c.pos(g, killer)) |kp| kp.p else null);
        kh.kit.dyn.perm_u = 0;
    } else if (victim_kind.wild() or victim_kind == .melee or victim_kind == .ranged or victim_kind == .siege or victim_kind == .tower or victim_kind == .barracks) kh.kit.dyn.perm_u +|= 1;
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    h.kit.dyn.perm_u /= 2;
    for (0..4) |i| {
        h.kit.dyn.u[i] = 0;
        h.kit.dyn.ent[i] = .none;
    }
    for ([_]usize{ 0, 1, 4, 6 }) |i| h.kit.dyn.f[i] = 0;
    g.fields.clearSlot(g, e, 0);
}
fn catchAxe(g: *c.Game, e: c.Entity, h: *c.comp.Hero, pos: c.Vec2) void {
    holdAxe(h);
    h.kit.dyn.perm_u +|= 1;
    h.cd[1] = 0;
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.rad, .a = &def.abilities[0], .src = e, .variant = 1 } });
}
fn reverseWhirlingDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.kit.dyn.ent[0].isNone()) return;
    const main_p = g.w.get(h.kit.dyn.ent[0], .proj) orelse return;
    if (main_p.mode != .boomerang_out) return;
    const turn_p = c.posOf(g, h.kit.dyn.ent[0]);
    const dir_ang = main_p.dir.angle();
    for ([_]usize{ 0, 2, 3 }) |idx| if (!h.kit.dyn.ent[idx].isNone()) if (g.w.get(h.kit.dyn.ent[idx], .proj)) |p| if (p.mode == .boomerang_out) {
        p.mode = .boomerang_back;
        p.pierce = true;
        p.nhits = 0;
        p.hits = @splat(.none);
        p.dmg = if (p.return_dmg > 0) p.return_dmg else p.dmg;
        p.dtype = p.return_dtype;
    };
    h.kit.dyn.u[2] = 1;
    h.kit.dyn.f[6] = 0;
    g.emit(.{ .area = .{ .p = turn_p, .dir = dir_ang, .radius = 160, .a = &def.abilities[3], .src = e, .variant = 1 } });
}
fn clearAxeTrack(d: *c.kits.DynState, i: usize) void {
    d.u[4 + i] = 0;
    d.f[2 + i] = 0;
    d.pt[i] = .{};
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const pos = c.posOf(g, e);
    const alive = g.aliveUnit(e) != null;
    if (h.cast.slot == 2 or h.cast.slot == 3) {
        const tag: u8 = h.cast.slot - 1;
        if (h.kit.dyn.u[3] != tag) {
            h.kit.dyn.u[3] = tag;
            const dir = c.dirTo(pos, h.cast.at);
            const rng = if (h.cast.slot == 2) 1100.0 else @min(c.std.math.clamp(h.cast.at.dist(pos) + 800.0, 2200.0, 14000.0), 3600.0);
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = rng, .width = if (h.cast.slot == 2) K.e_hw else 120.0, .dir = dir.angle(), .to = pos.add(dir.mul(rng)), .team = c.teamOf(g, e), .color = def.abilities[h.cast.slot].color });
        }
    } else h.kit.dyn.u[3] = 0;
    c.tickDown(&h.kit.dyn.f[1], c.dt);
    if (h.kit.dyn.u[0] > 0 and c.tickWindow(&h.kit.dyn.f[0])) h.kit.dyn.u[0] = 0;
    if (!h.kit.dyn.ent[1].isNone() and g.w.get(h.kit.dyn.ent[1], .proj) == null) {
        h.kit.dyn.ent[1] = .none;
        h.kit.dyn.u[7] = 0;
    }
    if (h.kit.dyn.f[4] > 0) {
        h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
        if (h.kit.dyn.ent[0].isNone() or g.w.get(h.kit.dyn.ent[0], .proj) == null) {
            for ([_]usize{ 2, 3 }) |idx| {
                if (!h.kit.dyn.ent[idx].isNone() and g.w.get(h.kit.dyn.ent[idx], .proj) != null) g.w.kill(h.kit.dyn.ent[idx]);
                h.kit.dyn.ent[idx] = .none;
            }
            h.kit.dyn.ent[0] = .none;
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.f[6] = 0;
            h.kit.dyn.u[2] = 0;
        } else if (g.w.get(h.kit.dyn.ent[0], .proj)) |rp| {
            if (rp.mode == .boomerang_back and h.kit.dyn.u[2] == 0) {
                for ([_]usize{ 2, 3 }) |idx| if (!h.kit.dyn.ent[idx].isNone()) if (g.w.get(h.kit.dyn.ent[idx], .proj)) |sp| {
                    sp.mode = .boomerang_back;
                    sp.pierce = true;
                };
                h.kit.dyn.u[2] = 1;
                h.kit.dyn.f[6] = 0;
                g.emit(.{ .area = .{ .p = c.posOf(g, h.kit.dyn.ent[0]), .dir = rp.dir.angle(), .radius = 160, .a = &def.abilities[3], .src = e, .variant = 1 } });
            } else if (rp.mode == .boomerang_out and c.tickWindow(&h.kit.dyn.f[6])) reverseWhirlingDeath(g, e, h);
        }
    }
    for (0..2) |i| {
        const slot_plus1 = h.kit.dyn.u[4 + i];
        if (slot_plus1 == 0) continue;
        const fld = &g.fields.list[slot_plus1 - 1];
        if (fld.kind == .pickup and fld.owner.eql(e) and fld.tag == K.tag) {
            h.kit.dyn.f[2 + i] = fld.left;
        } else if (fld.kind == .ground_zone and fld.owner.eql(e) and fld.tag == K.tag) {
            if (!c.tickWindow(&h.kit.dyn.f[2 + i])) continue;
            const drop_pos = h.kit.dyn.pt[i];
            const team = fld.team;
            fld.* = .{};
            if (alive and pos.dist(drop_pos) <= K.catch_d) catchAxe(g, e, h, pos) else if (g.fields.spawnPickup(e, team, drop_pos, K.rad, K.ground, 0, 1, 1.0, K.tag)) |pidx| {
                g.fields.list[pidx].slot = 0;
                h.kit.dyn.u[4 + i] = @intCast(pidx + 1);
                h.kit.dyn.f[2 + i] = K.ground;
                continue;
            }
            clearAxeTrack(&h.kit.dyn, i);
        } else {
            if (alive and h.kit.dyn.f[2 + i] > c.dt * 1.5 and pos.dist(h.kit.dyn.pt[i]) <= K.catch_d) catchAxe(g, e, h, pos);
            clearAxeTrack(&h.kit.dyn, i);
        }
    }
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 3 or h.kit.dyn.ent[0].isNone()) return false;
    const p = g.w.get(h.kit.dyn.ent[0], .proj) orelse return false;
    if (p.mode != .boomerang_out) return false;
    reverseWhirlingDeath(g, e, h);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const rk: f32 = @floatFromInt(@max(1, ctx.spell.rank) - 1);
    const b_ad = bonusAd(ctx.h, ctx.stats);
    if (ctx.slot == 0) {
        holdAxe(ctx.h);
    } else if (ctx.slot == 1) {
        const b = c.buf(ctx.g, ctx.e) orelse return;
        c.addMs(ctx.g, ctx.e, 0.50 + 0.05 * rk, 1.5, true);
        const as_bonus = 0.20 + 0.05 * rk;
        ctx.h.kit.dyn.f[1] = 1.5;
        for (&b.list) |*x| if (x.kind == .stats and x.src.eql(ctx.e) and x.stats.as_pct > 0) {
            x.stats.as_pct = as_bonus;
            x.time = 3.0;
            return;
        };
        b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = 3.0, .src = ctx.e });
    } else if (ctx.slot == 2) {
        ctx.h.kit.dyn.ent[1] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 75.0 + 35.0 * rk + 0.50 * b_ad, .{ .speed = 1400, .range = 1100, .width = K.e_hw, .dtype = .physical, .pierce = true, .size = 64 });
        ctx.h.kit.dyn.u[7] = 0;
    } else if (ctx.slot == 3) {
        const dir = c.dirTo(pos, ctx.cursor);
        const off = c.Vec2.init(-dir.y, dir.x).mul(65);
        const travel_range = c.std.math.clamp(ctx.cursor.dist(pos) + 800.0, 2200.0, 14000.0);
        const start = pos.add(dir.mul(c.radiusOf(ctx.g, ctx.e)));
        ctx.h.kit.dyn.ent[0] = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 200.0 + 100.0 * rk + (1.10 + 0.20 * rk) * b_ad, .{ .start = start, .dir = dir, .speed = 2200, .range = travel_range, .width = 120, .dtype = .physical, .size = 64 });
        for ([_]c.Vec2{ start.add(off), start.sub(off) }, 0..) |ws, wi| {
            const wp = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = ws, .dir = dir, .speed = 2200, .range = travel_range, .width = 60, .dtype = .physical, .size = 64, .blockable = false, .reflectable = false, .vfx_variant = 1 });
            if (ctx.g.w.get(wp, .proj)) |pr| pr.no_collide = true;
            ctx.h.kit.dyn.ent[2 + wi] = wp;
        }
        ctx.h.kit.dyn.f[4] = 15.0;
        ctx.h.kit.dyn.f[6] = 0;
        ctx.h.kit.dyn.u[2] = 0;
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot == 0) return if (ctx.h.kit.dyn.u[0] < 2) c.aiSelf(ctx, 850) else false;
    if (ctx.slot == 1) return c.aiSelf(ctx, 750);
    if (ctx.slot == 2) return c.aiLead(ctx, ctx.a.range * 0.9, 0.2);
    return if (ctx.slot == 3 and ctx.ehp.hp < ctx.ehp.max * 0.65) c.aiLead(ctx, 3200, 0.3) else false;
}
fn chkDraven(g: *c.Game, src: c.Entity, kind: u8) bool {
    if (kind < 2) {
        var q = g.w.query(&.{.proj});
        while (q.next()) |pr| {
            const p = pr.get(.proj);
            if (p.src.eql(src) and (if (kind == 1) p.arc_h > 2.0 and p.vfx_variant == 1 else p.vfx_slot == 0 and p.vfx_variant == 0)) return true;
        }
    } else {
        var q = g.w.query(&.{.fx});
        const w: f32 = if (kind == 2) K.e_hw else 120.0;
        while (q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == w) return true;
    }
    return false;
}
test "draven kit: Q spinning axe + catch resets W + Adoration cash-in, E knock-aside, R boomerang execute" {
    if (comptime !@hasField(c.data.HeroKind, "draven")) return;
    var r = try c.Rig.init(@field(c.data.HeroKind, "draven"));
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6700, 7000);
    const ph = c.hero(r.g, r.me).?;
    r.cast(0, r.myPos());
    r.cast(1, r.myPos());
    try c.std.testing.expect(empoweredAttack(ph) and ph.cd[1] > 0);
    r.attack(r.foe);
    r.run(0.30);
    try c.std.testing.expect(chkDraven(r.g, r.me, 0));
    r.run(0.40);
    try c.std.testing.expect(chkDraven(r.g, r.me, 1));
    r.run(1.1);
    try c.std.testing.expect(ph.kit.dyn.perm_u >= 1 and ph.cd[1] == 0);
    r.cast(2, r.foePos());
    r.run(0.10);
    try c.std.testing.expect(chkDraven(r.g, r.me, 2));
    r.run(0.55);
    try c.std.testing.expect(r.hasBuff(r.foe, .slow));
    ph.kit.dyn.perm_u = 100;
    const gold0 = ph.gold;
    c.hp(r.g, r.foe).?.hp = 80;
    r.cast(3, r.foePos());
    r.run(0.10);
    try c.std.testing.expect(chkDraven(r.g, r.me, 3));
    r.run(0.90);
    try c.std.testing.expect(!c.unit(r.g, r.foe).?.alive and ph.kit.dyn.perm_u == 0 and ph.gold > gold0 + 200);
}

const c = @import("common.zig");

const K = .{ .p_mark = @as(u8, 101), .q_curse = @as(u8, 102), .q2_hit = @as(u8, 103), .q_r = @as(f32, 900), .q_w = @as(f32, 105), .q_spd = @as(f32, 2000), .e_r = @as(f32, 825), .e_hw = @as(f32, 100), .r_r = @as(f32, 450), .r_rad = @as(f32, 700), .r_dur = @as(f32, 3.0) };

pub const def: c.data.HeroDef = .{
    .name = "阿萝拉",
    .title = "双界灵兔",
    .role = "爆发法师",
    .lore = "一名能够在物质与灵界之间穿梭的瓦斯塔亚女巫，她驱散徘徊的灵魂并扭曲维度边界。",
    .passive = .{ "灵界驱咒", "造成伤害的攻击与法术叠加3层以驱散灵魂，造成最大生命值百分比魔法伤害，治疗阿萝拉并赋予灵界行者移速。" },
    .base = .{ .hp = 607, .mp = 475, .hp_regen = 1.2, .mp_regen = 1.6, .armor = 23, .ad = 53, .mr = 32, .ms = 335, .attack_speed = 0.668, .range = 550 },
    .per = .{ .hp = 127.24, .mp = 34.70, .hp_regen = 0.127, .mp_regen = 0.185, .armor = 5.205, .ad = 3.47, .mr = 1.504, .as_pct = 0.02 },
    .projectile_speed = 1800,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .zhonyas, .void_staff, .liandrys, .riftmaker },
    .abilities = .{
        .{ .name = "双生咒", .desc = "发射穿透性能量弹造成魔法伤害并诅咒敌人3秒。再次施放可将诅咒飞弹收回，造成已损失生命值的斩杀伤害。", .kind = .special, .style = .bolt_magic, .cd = 9, .cd_per = 0.5, .mana = 60, .dmg = 45, .dmg_per = 25, .ap = 0.40, .dtype = .magic, .range = K.q_r, .radius = K.q_w, .speed = 1600, .pierce = true, .windup = 0.25, .recover = 0.10 },
        .{ .name = "奇幻跃迁", .desc = "跃入灵界，隐形1-1.4秒并获得灵界行者移速。参与击杀英雄可重置冷却时间。", .kind = .special, .style = .buff_haste, .cd = 22, .cd_per = 1, .mana = 80, .range = 450, .radius = 300, .buff_dur = 4.0, .ms_pct = 0.20, .windup = 0, .recover = 0 },
        .{ .name = "怪异领域", .desc = "向直线释放灵能冲击造成魔法伤害并减速80%持续1秒，同时向后小跳。", .kind = .special, .style = .arc_slash, .cd = 15, .cd_per = 1, .mana = 80, .dmg = 70, .dmg_per = 40, .ap = 0.70, .dtype = .magic, .range = K.e_r, .radius = K.e_hw, .cc = .slow, .cc_amt = 0.80, .cc_dur = 1.0, .windup = 0.35, .recover = 0.10 },
        .{ .name = "横跨灵界", .desc = "跃起并释放巨型冲击波，生成持续3秒的维度圆环减速边缘敌人，并将阿萝拉传送穿过相对边界。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 20, .mana = 100, .dmg = 175, .dmg_per = 100, .ap = 0.70, .dtype = .magic, .range = K.r_r, .radius = K.r_rad, .cc = .slow, .cc_amt = 0.30, .cc_dur = 2.0, .windup = 0.45, .recover = 0.10 },
    },
};

fn findField(g: *const c.Game, owner: c.Entity, target: ?c.Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag and (target == null or f.target.eql(target.?))) return i;
    return null;
}
fn spawnTargetZone(g: *c.Game, owner: c.Entity, dst: c.Entity, radius: f32, dur: f32, opt: c.ZoneArgs, follow_tgt: bool, hp_ticks: u8) void {
    if (c.spawnZone(g, owner, c.posOf(g, dst), radius, dur, opt)) |f| {
        f.target = dst;
        f.follow_target = follow_tgt;
        if (hp_ticks > 0) f.hp_ticks = hp_ticks;
    }
}
fn grantRealmHopper(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).f[0] = 4.0;
    c.addBuff(g, e, .{ .kind = .ms, .value = if (h.rank[1] > 0) c.manaLinear(h.rank[1], 0.20, 0.05) else 0.15, .time = 4.0, .src = e });
}
fn addSpirit(d: *c.kits.DynState) void {
    var min_idx: usize = 1;
    for (d.f[1..5], 1..) |t, i| {
        if (t <= 0) {
            d.f[i] = 4.0;
            return;
        }
        if (t < d.f[min_idx]) min_idx = i;
    }
    d.f[min_idx] = 4.0;
}
fn breakStealth(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).f[6] = 0;
    if (c.buf(g, e)) |b| b.remove(.stealth);
    const u = c.unit(g, e) orelse return;
    if (u.stealth == .invisible) u.stealth = .none;
}
fn fireQ2(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const base_dmg = c.manaLinear(h.rank[0], 45.0, 25.0) + 0.40 * c.st(g, e).?.ap;
    const q_def = c.abilityOf(h, 0);
    var spawned: u8 = 0;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e) or f.tag != K.q_curse) continue;
        const tgt = f.target;
        f.* = .{};
        if (g.aliveUnit(tgt) == null or c.kits.realmIsolated(g, e, tgt)) continue;
        const tp = c.posOf(g, tgt);
        const dir = c.dirTo(tp, c.posOf(g, e));
        g.emit(.{ .area = .{ .p = tp, .dir = dir.angle(), .radius = 90, .a = q_def, .src = e, .variant = 2 } });
        _ = g.w.spawnWith(.{ .pos = c.comp.Position{ .p = tp, .prev = tp, .face = dir.angle() }, .proj = c.comp.Projectile{ .src = e, .team = u.team, .speed = K.q_spd, .dmg = 0, .dtype = .magic, .flags = .{}, .mode = .boomerang_back, .dir = dir, .left = 0, .max_range = 1, .width = 45, .pierce = true, .ability = q_def, .vfx_slot = 0, .vfx_variant = 1, .color = q_def.color, .size = 24, .return_dmg = base_dmg, .return_dtype = .magic, .origin_src = e } });
        spawned += 1;
    }
    d.f[5] = 0;
    d.ent[0] = .none;
    d.u[0] = 0;
    d.u[3] = @intFromBool(spawned > 0);
}
fn endRRing(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.f[7..9].* = .{ 0, 0 };
    for (&g.fields.list) |*f| {
        if ((f.kind == .arena_cage or (f.kind == .ground_zone and f.slot == 3)) and f.owner.eql(e)) f.* = .{};
    }
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const u = c.unit(g, e) orelse return false;
    return u.alive and c.dynConst(h).f[10] > 0;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const d = c.dynConst(h);
    return !((slot == 0 and d.f[5] > 0) or (slot == 3 and d.f[7] > 0));
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 0 and findField(g, e, null, K.q_curse) != null) {
        fireQ2(g, e, h);
        return true;
    }
    if (slot == 3 and d.f[7] > 0 and d.f[7] <= K.r_dur - 0.5) {
        endRRing(g, e, h);
        return true;
    }
    return false;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 1) breakStealth(g, e, h);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const u = c.unit(ctx.g, ctx.e).?;
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            d.ent[0] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, 1600, K.q_r, K.q_w, true);
            d.u[0] = 0;
            d.u[3] = 0;
        },
        1 => {
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = 450, .speed = 1100, .slot = 1, .wall_mode = .cross_if_landable, .arc_h = 1.45 });
            const invis_dur = c.manaLinear(ctx.spell.rank, 1.0, 0.10);
            d.f[6] = invis_dur;
            u.stealth = .invisible;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .stealth, .value = 1, .time = invis_dur, .src = ctx.e });
            grantRealmHopper(ctx.g, ctx.e, ctx.h);
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const dir_angle = dir.angle();
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = dir_angle, .radius = K.e_hw, .a = ctx.spell.def, .src = ctx.e } });
            _ = c.rectHit(ctx.g, ctx.e, pos, dir_angle, K.e_r, K.e_hw, ctx.spell.def, ctx.dmg, .{ .kind = .slow, .dur = 1.0, .amt = 0.80 });
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = pos.sub(dir.mul(250)), .range = 250, .speed = 900, .slot = 2, .wall_mode = .cross_if_landable, .arc_h = 1.35 });
            if (c.pos(ctx.g, ctx.e)) |p| p.face = dir_angle;
        },
        3 => {
            const center = if (d.u[2] == 1) d.pt[0] else blk: {
                const delta = ctx.cursor.sub(pos);
                break :blk ctx.g.nav.snap(pos.add(delta.norm().mul(@min(delta.len(), K.r_r))));
            };
            d.u[2] = 0;
            d.f[10] = 0.20;
            grantRealmHopper(ctx.g, ctx.e, ctx.h);
            ctx.g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.r_rad, .a = ctx.spell.def, .src = ctx.e } });
            _ = c.circleHit(ctx.g, ctx.e, center, K.r_rad, ctx.spell.def, ctx.dmg, .{ .kind = .slow, .dur = 2.0, .amt = 0.30 }, .{});
            var cage_count: u8 = 0;
            for (c.effect.queryCircle(ctx.g, ctx.e, u.team, center, K.r_rad, .{ .heroes_only = true }).slice()) |foe| {
                if (ctx.g.fields.spawnArenaCage(ctx.e, foe, u.team, center, K.r_rad, K.r_dur)) |idx| {
                    ctx.g.fields.list[idx].slot = 3;
                    ctx.g.fields.list[idx].no_vfx = cage_count > 0;
                }
                cage_count += 1;
            }
            if (cage_count == 0) {
                const nf = c.nearestHero(ctx.g, ctx.e, center, K.r_rad + 300);
                if (nf.isNone()) _ = c.spawnZone(ctx.g, ctx.e, center, K.r_rad, K.r_dur, .{ .slot = 3 }) else if (ctx.g.fields.spawnArenaCage(ctx.e, nf, u.team, center, K.r_rad, K.r_dur)) |idx| ctx.g.fields.list[idx].slot = 3;
            }
            d.pt[0] = center;
            d.f[7..10].* = .{ K.r_dur, K.r_rad, 0.35 };
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const u = c.unit(g, e).?;
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[10], c.dt);
    if (h.cast.slot < 4) {
        if (d.u[1] != h.cast.slot + 1) {
            d.u[1] = h.cast.slot + 1;
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            const dur = @max(h.cast.t, 0.05);
            switch (h.cast.slot) {
                0 => g.fx(pos, .{ .kind = .telegraph_rect, .dur = dur, .radius = K.q_r, .width = K.q_w, .dir = dir.angle(), .to = pos.add(dir.mul(K.q_r)), .team = u.team, .color = c.style.vfx_pal.ice }),
                2 => g.fx(pos, .{ .kind = .telegraph_rect, .dur = dur, .radius = K.e_r, .width = K.e_hw, .dir = dir.angle(), .to = pos.add(dir.mul(K.e_r)), .team = u.team, .color = c.style.vfx_pal.ice }),
                3 => {
                    const delta = h.cast.at.sub(pos);
                    const center = g.nav.snap(pos.add(delta.norm().mul(@min(delta.len(), K.r_r))));
                    d.pt[0] = center;
                    d.u[2] = 1;
                    g.fx(center, .{ .kind = .telegraph_ring, .dur = dur, .radius = K.r_rad, .inner = 160, .team = u.team, .color = c.style.vfx_pal.ice });
                    const leap_dist = pos.dist(center);
                    if (leap_dist >= 2.0) _ = c.dashUnit(g, e, .{ .cursor = center, .range = K.r_r, .speed = @max(leap_dist / @max(dur, 0.15), 550.0), .slot = 3, .wall_mode = .cross_if_landable, .arc_h = 2.40 });
                    d.f[10] = dur + 0.15;
                },
                else => {},
            }
        }
    } else d.u[1] = 0;
    if (d.f[6] > 0) {
        if (u.stealth != .invisible or h.cast.slot < 4) breakStealth(g, e, h) else {
            d.f[6] -= c.dt;
            if (d.f[6] <= 0) breakStealth(g, e, h);
        }
    }
    var active_spirits: f32 = 0;
    for (d.f[1..5]) |*t| if (t.* > 0) {
        active_spirits += 1;
        t.* = @max(0.0, t.* - c.dt);
    };
    if (active_spirits > 0) _ = c.healUnit(g, e, e, active_spirits * (c.effect.levelLerp(h.level, 3.0, 22.0) + 0.02 * st.ap) * c.dt);
    if (!d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .proj)) |qp| {
            const start: usize = @min(@as(usize, d.u[0]), qp.nhits);
            for (qp.hits[start..qp.nhits]) |hit_e| {
                if (g.aliveUnit(hit_e) == null) continue;
                if (findField(g, e, hit_e, K.q_curse)) |idx| {
                    g.fields.list[idx].left = 3.0;
                    g.fields.list[idx].dur = 3.0;
                } else spawnTargetZone(g, e, hit_e, 65, 3.0, .{ .slot = 0, .tag = K.q_curse }, true, 0);
                if (d.f[5] <= 0) d.f[5] = 3.0;
            }
            d.u[0] = qp.nhits;
        } else {
            d.ent[0] = .none;
            d.u[0] = 0;
        }
    }
    if (c.tickWindow(&d.f[5]) and findField(g, e, null, K.q_curse) != null) fireQ2(g, e, h);
    const q_def = c.abilityOf(h, 0);
    const my_q2_pos = c.posOf(g, e);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (!p.src.eql(e) or p.mode != .boomerang_back or p.return_dmg <= 0) continue;
        const prev_n: usize = @min(@as(usize, @intFromFloat(p.left)), p.nhits);
        for (p.hits[prev_n..p.nhits]) |dst| {
            const tu = g.aliveUnit(dst) orelse continue;
            const hp = c.hp(g, dst) orelse continue;
            var dmg = p.return_dmg * (1.0 + 0.5 * (1.0 - @min(1.0, hp.hp / @max(1.0, hp.max))));
            if (findField(g, e, dst, K.q2_hit) != null) dmg *= 0.20 else spawnTargetZone(g, e, dst, 0, 0.8, .{ .tag = K.q2_hit, .no_vfx = true }, false, 0);
            if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) dmg *= 0.40 else if (tu.kind.wild()) dmg *= 0.50;
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = q_def.style });
        }
        p.left = @floatFromInt(p.nhits);
        if (d.u[3] != 0 and pr.get(.pos).p.dist(my_q2_pos) <= 40.0 + K.q_spd * c.dt) {
            d.u[3] = 0;
            g.emit(.{ .area = .{ .p = my_q2_pos, .dir = c.pos(g, e).?.face, .radius = 110, .a = q_def, .src = e, .variant = 1 } });
        }
    }
    if (d.f[7] > 0) {
        d.f[7] -= c.dt;
        c.tickDown(&d.f[9], c.dt);
        const center = d.pt[0];
        const ring_r = d.f[8];
        const my_pos = c.posOf(g, e);
        const rel = my_pos.sub(center);
        const dist = rel.len();
        if (d.f[9] <= 0 and dist >= ring_r - 55.0 and dist <= ring_r + 120.0) {
            const opp = g.nav.snap(center.sub(rel.norm().mul(ring_r - 75.0)));
            g.fx(my_pos, .{ .kind = .ring, .dur = 0.35, .radius = 160, .color = c.style.vfx_pal.rose });
            g.fx(my_pos, .{ .kind = .burst, .dur = 0.30, .radius = 180, .color = c.style.vfx_pal.rose });
            if (c.pos(g, e)) |p| {
                p.p = opp;
                p.prev = opp;
            }
            g.flash(opp, e, .teleport);
            g.fx(opp, .{ .kind = .ring, .dur = 0.40, .radius = 180, .color = c.style.vfx_pal.ice });
            g.fx(opp, .{ .kind = .burst, .dur = 0.35, .radius = 200, .color = c.style.vfx_pal.ice });
            d.f[9..11].* = .{ 0.50, 0.25 };
        }
        for (c.effect.queryRing(g, e, u.team, center, @max(0.0, ring_r - 70.0), ring_r + 70.0, .{}).slice()) |foe| _ = c.applyCc(g, e, foe, .slow, 1.0, 0.50);
        if (d.f[7] <= 0) endRRing(g, e, h);
    }
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag >= K.p_mark and f.tag <= K.q2_hit and g.aliveUnit(f.target) == null) f.* = .{};
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (tu.kind.structure() or flags.proc or (!flags.basic and !flags.ability) or g.aliveUnit(dst) == null or c.unit(g, src) == null) return;
    const st = c.st(g, src).?.*;
    var stacks: u8 = 1;
    if (findField(g, src, dst, K.p_mark)) |idx| {
        g.fields.list[idx].hp_ticks += 1;
        g.fields.list[idx].left = 4.0;
        g.fields.list[idx].dur = 4.0;
        stacks = g.fields.list[idx].hp_ticks;
        if (stacks >= 3) g.fields.list[idx] = .{};
    } else spawnTargetZone(g, src, dst, 0, 4.0, .{ .tag = K.p_mark, .no_vfx = true }, false, 1);
    if (stacks >= 3) {
        var dmg = (c.hp(g, dst) orelse return).max * (0.01 + 0.0002 * st.ap);
        if (tu.kind.wild()) dmg = @min(dmg, c.effect.levelLerp(h.level, 100.0, 290.0));
        g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
        if (tu.kind == .hero) {
            addSpirit(c.dyn(h));
            grantRealmHopper(g, src, h);
        }
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    const hp = c.hp(g, victim) orelse return;
    var recent = hp.last_src.eql(killer) and g.time - hp.last_hit <= 3.0;
    for (hp.credits) |cr| recent = recent or (cr.hero.eql(killer) and g.time - cr.time <= 3.0);
    if (recent) h.cd[1] = 0;
}

fn hasFxR(r: *const c.Rig, kind: c.comp.FxKind, rad: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == kind and fr.get(.fx).radius == rad) return true;
    return false;
}
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "aurora passive 3-hit exorcises spirit, deals % max hp magic damage, and heals" {
    var r = try c.Rig.init(.aurora);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(r.myPos().x + 300, r.myPos().y);
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp -= 250;
    const my_hp0 = my_hp.hp;
    const foe_hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(3.2);
    try c.std.testing.expect(r.foeHp(r.foe) < foe_hp0 - 150 and r.myHp() > my_hp0 and ghost(c.hero(r.g, r.me).?));
}
test "aurora Q1 marks with telegraph_rect + slot 0 curse, and Q2 recast draws variant missiles back with execute damage" {
    var r = try c.Rig.init(.aurora);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(r.myPos().x + 420, r.myPos().y);
    const tp = r.foePos();
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp *= 0.5;
    const hp0 = fhp.hp;
    castRun(&r, 0, tp, 0.12);
    try c.std.testing.expect(hasFxR(&r, .telegraph_rect, K.q_r));
    r.run(0.6);
    const hp1 = fhp.hp;
    var has_q = false;
    for (r.g.fields.list) |f| has_q = has_q or (f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == 0 and f.left > 0 and f.tag == K.q_curse and f.follow_target);
    try c.std.testing.expect(hp1 < hp0 and has_q);
    castRun(&r, 0, tp, 0.7);
    try c.std.testing.expect(fhp.hp < hp1);
}
test "aurora W hops in arc with stealth, E telegraphs rect and hops back, and R leaps with telegraph_ring before spawning dimensional ring" {
    var r = try c.Rig.init(.aurora);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(r.myPos().x + 350, r.myPos().y);
    const t = c.std.testing;
    castRun(&r, 1, r.myPos().add(.{ .x = 0, .y = 200 }), 0.10);
    try t.expect(c.mov(r.g, r.me).?.dash_arc_h > 1.0 and c.unit(r.g, r.me).?.stealth == .invisible);
    r.run(1.6);
    try t.expectEqual(c.comp.Stealth.none, c.unit(r.g, r.me).?.stealth);
    const pos_before_e = r.myPos();
    const hp_before_e = r.foeHp(r.foe);
    castRun(&r, 2, r.foePos(), 0.15);
    try t.expect(hasFxR(&r, .telegraph_rect, K.e_r));
    r.run(0.30);
    try t.expect(c.mov(r.g, r.me).?.dash_arc_h > 1.0);
    r.run(0.35);
    try t.expect(r.foeHp(r.foe) < hp_before_e and r.myPos().dist(pos_before_e) > 100);
    const hp_before_r = r.foeHp(r.foe);
    castRun(&r, 3, r.foePos(), 0.15);
    try t.expect(hasFxR(&r, .telegraph_ring, K.r_rad) and c.mov(r.g, r.me).?.dash_arc_h > 2.0);
    r.run(0.45);
    var has_cage = false;
    for (r.g.fields.list) |f| has_cage = has_cage or (f.kind == .arena_cage and f.owner.eql(r.me) and f.slot == 3);
    try t.expect(r.foeHp(r.foe) < hp_before_r and has_cage);
}

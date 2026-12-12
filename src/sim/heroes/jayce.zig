const c = @import("common.zig");

const K = .{ .hq_r = @as(f32, 600), .cq_r = @as(f32, 1050), .cq_boost = @as(f32, 1600) };
pub const def: c.data.HeroDef = .{
    .name = "杰斯",
    .title = "未来守护者",
    .role = "战士",
    .lore = "海克斯科技锤炮双形态战士，以远程炮击消耗并在近战重锤间切换压制。",
    .passive = .{ "海克斯科技电容", "切换墨丘利之锤或墨丘利之炮时，获得0.75秒幽灵状态与40额外移动速度。" },
    .base = .{ .hp = 620, .mp = 375, .hp_regen = 6.0, .mp_regen = 6.0, .ad = 59, .armor = 22, .mr = 30, .attack_speed = 0.658, .ms = 335, .range = 125 },
    .per = .{ .hp = 109, .mp = 45, .hp_regen = 0.6, .mp_regen = 0.8, .ad = 4.25, .armor = 5.0, .mr = 1.3, .as_pct = 0.03 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .eclipse, .ionian_boots, .spear_shojin, .black_cleaver, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{ .name = "天空之极限", .desc = "跃向目标并重砸地面，造成物理伤害并减速敌人2秒。", .kind = .special, .style = .dash_strike, .cd = 16, .cd_per = 2.5, .mana = 40, .dmg = 60, .dmg_per = 50, .ad = 1.35, .dtype = .physical, .range = K.hq_r, .radius = 300, .speed = 1150, .windup = 0.05, .recover = 0.15, .cc = .slow, .cc_amt = 0.35, .cc_dur = 2.0 },
        .{ .name = "闪电领域", .desc = "被动：锤形态普攻命中回复法力；主动：4秒内以电弧灼烧周围敌人。", .kind = .special, .style = .zone_magic, .cd = 10, .mana = 40, .dmg = 35, .dmg_per = 15, .ap = 0.25, .dtype = .magic, .radius = 350, .windup = 0, .recover = 0 },
        .{ .name = "雷霆一击", .desc = "猛击敌人造成最大生命值魔法伤害并击退600单位。", .kind = .special, .style = .sunder, .cd = 20, .cd_per = 2.0, .mana = 55, .dmg = 0, .ad = 1.0, .dtype = .magic, .range = 240, .windup = 0.25, .recover = 0.1, .push = 600 },
        .{ .name = "变形：墨丘利之炮", .desc = "切换至炮形态获得500射程，强化下次普攻削减目标20%-35%双抗。", .kind = .special, .style = .ult_burst, .cd = 6, .mana = 0, .windup = 0, .recover = 0 },
    },
    .alt_abilities = .{
        .{ .name = "电能震荡", .desc = "发射引爆电球；穿过加速之门时提升速度、射程、范围与40%伤害。", .kind = .special, .style = .bolt_phys, .cd = 8, .mana = 60, .dmg = 55, .dmg_per = 55, .ad = 1.2, .dtype = .physical, .range = K.cq_r, .radius = 60, .explode = 175, .speed = 1450, .windup = 0.2, .recover = 0.1 },
        .{ .name = "超能电荷", .desc = "下3次普攻攻速达到上限并造成70%-102%攻击力伤害。", .kind = .special, .style = .buff_haste, .cd = 13, .cd_per = 1.6, .mana = 40, .windup = 0, .recover = 0, .buff_dur = 4.0 },
        .{ .name = "加速之门", .desc = "部署持续4秒的能量门，加速通过的友军并强化电能震荡。", .kind = .special, .style = .wall_field, .cd = 16, .mana = 50, .range = 650, .radius = 200, .windup = 0, .recover = 0, .buff_dur = 4.0 },
        .{ .name = "变形：墨丘利之锤", .desc = "切换至锤形态，强化下次普攻额外造成魔法伤害。", .kind = .special, .style = .ult_burst, .cd = 6, .mana = 0, .windup = 0, .recover = 0 },
    },
    .alt_form = .{ .range_delta = 375, .proj_speed = 1800, .stats = .{} },
};

fn levelTier(level: u8) f32 {
    return if (level >= 16) 3 else if (level >= 11) 2 else if (level >= 6) 1 else 0;
}
fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn resolveHammerSlam(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const rank = h.kit.dyn.u[1];
    h.kit.dyn.u[1] = 0;
    if (rank == 0) return;
    const pos = c.posOf(g, e);
    const a = &def.abilities[0];
    const dmg = 60.0 + 50.0 * @as(f32, @floatFromInt(rank - 1)) + 1.35 * bonusAd(h, c.st(g, e).?.*);
    const slow_amt = 0.35 + 0.05 * @as(f32, @floatFromInt(rank - 1));
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 300, .a = a, .src = e, .variant = 0 } });
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, 300, .{}).slice()) |dst| {
        const tu = c.unit(g, dst) orelse continue;
        g.hit(.{ .src = e, .dst = dst, .amount = if (tu.kind.wild()) dmg + 10.0 else dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
        _ = c.applyCc(g, e, dst, .slow, 2.0, slow_amt);
    }
}
pub fn castVariant(h: *const c.comp.Hero, _: u8) u8 {
    return h.spell.form;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (!((h.spell.form == 0 and slot == 2) or (h.spell.form == 1 and slot == 0))) return;
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, h.cast.at);
    const d = c.dynConst(h);
    const a = if (h.spell.form == 0) &def.abilities[2] else &def.alt_abilities.?[0];
    const rng: f32 = if (h.spell.form == 0) 240 else if (d.f[4] > 0 and c.field.segSegDist(pos, pos.add(dir.mul(K.cq_r)), d.pt[0], d.pt[1]) <= 80.0) K.cq_boost else K.cq_r;
    g.fx(pos, .{ .kind = .telegraph_rect, .dur = a.windup, .radius = rng, .width = if (h.spell.form == 0) 95.0 else 60.0, .dir = dir.angle(), .to = pos.add(dir.mul(rng)), .team = c.teamOf(g, e), .color = a.color });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[3] == 0) h.rank[3] = 1;
    const d = c.dyn(h);
    const q_def: ?*const c.data.Ability = if (c.data.hero(h.kind).alt_abilities != null) &c.data.hero(h.kind).alt_abilities.?[0] else null;
    d.u[7] = h.spell.form;
    c.tickDown(&d.f[0], c.dt);
    if (c.tickWindow(&d.f[3])) d.u[2] = 0;
    if (c.tickWindow(&d.f[5])) d.u[4] = 0;
    if (!d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .proj)) |pr| {
            d.pt[3] = c.posOf(g, d.ent[0]);
            d.f[6..11].* = .{ pr.dmg, pr.explode, pr.dir.angle(), @floatFromInt(pr.vfx_variant), pr.left };
        } else if (q_def) |qd| {
            var exploded = false;
            for (g.events.items) |ev| exploded = exploded or (ev == .area and ev.area.src.eql(e) and ev.area.a == qd);
            if (!exploded and d.f[10] <= 2350 * c.dt * 1.5 and d.f[7] > 0) _ = c.burstHit(g, e, d.pt[3], d.f[7], qd, d.f[6], .{ .dir = d.f[8], .variant = if (d.f[9] >= 1.5) 2 else 1 });
            d.ent[0] = .none;
        } else d.ent[0] = .none;
    }
    if (d.u[1] > 0 and (if (c.mov(g, e)) |m| m.dash_t <= 0 else true)) resolveHammerSlam(g, e, h);
    if (d.f[1] > 0) {
        c.tickDown(&d.f[1], c.dt);
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.f[2] += 1.0;
            _ = c.burstHit(g, e, c.posOf(g, e), 350, &def.abilities[1], 35.0 + 15.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[0]) - 1)) + 0.25 * c.st(g, e).?.ap, .{});
        }
    }
    if (d.f[4] > 0) {
        c.tickDown(&d.f[4], c.dt);
        const ms_bonus = 0.30 + 0.05 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[6]) - 1));
        for (g.heroes[c.teamOf(g, e)]) |ally| if (g.aliveUnit(ally) != null and c.Vec2.segDist(c.posOf(g, ally), d.pt[0], d.pt[1]) <= 95.0) c.addMs(g, ally, ms_bonus, 3.0, true);
        var pq = g.w.query(&.{ .proj, .pos });
        while (pq.next()) |pr| {
            const p = pr.get(.proj);
            if (!p.src.eql(e) or q_def == null or p.ability != q_def.?) continue;
            const pp = pr.get(.pos).p;
            if (c.Vec2.segDist(pp, d.pt[0], d.pt[1]) <= p.width + 65.0 and p.vfx_variant != 2) {
                if (p.explode < 250) {
                    const ratio = p.left / @max(1.0, p.max_range);
                    p.speed = 2350;
                    p.dmg *= 1.4;
                    p.explode = 250;
                    p.max_range = K.cq_boost;
                    p.left = K.cq_boost * ratio + (K.cq_boost - K.cq_r);
                    p.size = 64;
                    p.vfx_variant = 2;
                }
                g.fx(pp, .{ .kind = .ring, .dur = 0.22, .radius = 105, .color = c.style.vfx_pal.violet });
            }
        }
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[4] > 0 and d.f[5] > 0) s.as_pct += 3.0;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return h.spell.form == 0 and slot == 1;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return (d.u[2] > 0 and d.f[3] > 0) or (d.u[4] > 0 and d.f[5] > 0);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    var mod: c.kit_api.BasicAttackMod = .{};
    if (d.u[4] > 0 and d.f[5] > 0) {
        d.u[4] -= 1;
        if (d.u[4] == 0) d.f[5] = 0;
        mod.bonus += st.ad * (0.70 + 0.08 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[5]) - 1)) - 1.0);
        mod.hit_style = .bolt_phys;
        mod.vfx_slot = 1;
        mod.vfx_variant = 1;
    }
    if (d.u[2] > 0 and d.f[3] > 0) {
        d.u[2] = 0;
        d.f[3] = 0;
        if (h.spell.form == 0) {
            if (c.unit(g, target)) |tu| if (!tu.kind.structure()) {
                mod.magic_bonus += 25.0 + 40.0 * levelTier(h.level) + 0.25 * st.ap;
                mod.hit_style = .sunder;
            };
        } else {
            d.u[3] = 1;
            mod.hit_style = .bolt_magic;
            if (mod.vfx_slot >= 4) {
                mod.vfx_slot = 3;
                mod.vfx_variant = 0;
            }
        }
    }
    return mod;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.spell.form == 0 and h.rank[1] > 0) h.mp = @min(c.st(g, e).?.mp, h.mp + 15.0 + 2.0 * @as(f32, @floatFromInt(h.rank[1] - 1)));
}
pub fn onDamageDealt(g: *c.Game, _: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (flags.basic and d.u[3] > 0) {
        d.u[3] = 0;
        if (!tu.kind.structure()) if (c.st(g, dst)) |dst_st| {
            const shred_frac = 0.20 + 0.05 * levelTier(h.level);
            c.addBuff(g, dst, .{ .kind = .stats, .stats = .{ .armor = -(dst_st.armor * shred_frac), .mr = -(dst_st.mr * shred_frac) }, .time = 5.0 });
        };
    }
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (h.spell.form == 0 and slot == 0) if (c.buf(g, e)) |b| if (c.effect.blocksDash(b)) return false;
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    switch (if (ctx.slot == 3) @as(u8, 3) else ctx.slot + ctx.h.spell.form * 4) {
        0 => {
            const enemy = c.nearestEnemy(ctx.g, ctx.e, ctx.cursor, 180);
            const dest = if (!enemy.isNone() and c.posOf(ctx.g, enemy).dist(pos) <= K.hq_r) c.posOf(ctx.g, enemy) else pos.add(c.dirTo(pos, ctx.cursor).mul(@min(pos.dist(ctx.cursor), K.hq_r)));
            d.u[1] = ctx.spell.rank;
            if (!c.dashUnit(ctx.g, ctx.e, .{ .cursor = dest, .range = K.hq_r, .speed = 1150, .wall_mode = .cross_if_landable, .arc_h = 2.5 })) resolveHammerSlam(ctx.g, ctx.e, ctx.h);
        },
        1 => {
            d.u[0] = ctx.spell.rank;
            d.f[1..3].* = .{ 4.0, 0 };
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, pos, 350, 4.0, .{ .slot = 1, .follow_owner = true });
        },
        2 => {
            var tgt = c.nearestEnemy(ctx.g, ctx.e, ctx.cursor, 180);
            if (tgt.isNone() or c.posOf(ctx.g, tgt).dist(pos) > 300.0) tgt = c.nearestEnemy(ctx.g, ctx.e, pos, 280.0);
            if (tgt.isNone()) return;
            const tu = c.unit(ctx.g, tgt) orelse return;
            const thp = c.hp(ctx.g, tgt) orelse return;
            var dmg = thp.max * ([5]f32{ 0.08, 0.10, 0.13, 0.16, 0.19 })[c.rankIdx(ctx.spell.rank, 5)] + bonusAd(ctx.h, ctx.stats);
            if (tu.kind.wild()) dmg = @min(dmg, 100.0 + 100.0 * @as(f32, @floatFromInt(ctx.spell.rank)));
            ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            _ = c.applyCc(ctx.g, ctx.e, tgt, .knockup, 0.4, 0);
            c.displaceUnit(ctx.g, tgt, pos, 600);
            ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, tgt), .dir = c.dirTo(pos, c.posOf(ctx.g, tgt)).angle(), .radius = 160, .a = ctx.spell.def, .src = ctx.e, .push = 600, .variant = 0 } });
        },
        3 => {
            c.spellbook.toggleForm(ctx.g, ctx.e);
            const r_cd = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
            ctx.h.cd[3] = r_cd;
            ctx.h.cd_max[3] = r_cd;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .stats, .stats = .{ .ms = 40 }, .time = 0.75 });
            d.f[0] = 0.75;
            d.u[2] = if (ctx.h.spell.form == 0) 1 else 2;
            d.u[7] = ctx.h.spell.form;
            d.f[3] = 5.0;
        },
        4 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const base_dmg = 55.0 + 55.0 * @as(f32, @floatFromInt(ctx.spell.rank - 1)) + 1.20 * bonusAd(ctx.h, ctx.stats);
            const start_p = pos.add(dir.mul(c.radiusOf(ctx.g, ctx.e)));
            d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, base_dmg, .{ .start = start_p, .dir = dir, .speed = 1450, .range = K.cq_r, .width = 60, .dtype = .physical, .pierce = false, .explode = 175, .color = ctx.spell.def.color, .size = 42, .vfx_slot = 0, .vfx_variant = 1 });
            d.pt[3] = start_p;
            d.f[6..11].* = .{ base_dmg, 175, dir.angle(), 1.0, K.cq_r };
        },
        5 => {
            d.u[4..6].* = .{ 3, ctx.spell.rank };
            d.f[5] = 4.0;
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
        },
        6 => {
            const to = ctx.cursor.sub(pos);
            const dir = to.norm();
            const center = pos.add(dir.mul(@min(to.len(), 650)));
            const perp = c.Vec2.init(-dir.y, dir.x);
            d.pt[0..3].* = .{ center.sub(perp.mul(200)), center.add(perp.mul(200)), center };
            d.f[4] = 4.0;
            d.u[6] = ctx.spell.rank;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            if (c.spawnZone(ctx.g, ctx.e, d.pt[0], 200, 4.0, .{ .slot = 2 })) |f| {
                f.shape = .segment;
                f.p2 = d.pt[1];
                f.half_width = 75.0;
            }
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const aim_p = ctx.tp.add(ctx.vel.mul(0.2));
    return switch (if (ctx.h.spell.form == 0) ctx.slot else ctx.slot + 4) {
        0 => c.aiCast(ctx, K.hq_r * 0.92, aim_p),
        1 => c.aiSelf(ctx, 350 * 0.95),
        2 => c.aiTarget(ctx, 280),
        3 => c.aiBand(ctx, K.hq_r, K.cq_r, ctx.p),
        4 => c.aiCast(ctx, K.cq_boost * 0.9, aim_p),
        5 => c.aiSelf(ctx, ctx.st.range + 60),
        6 => if (ctx.h.cd[0] <= 0.5) c.aiCast(ctx, K.cq_boost * 0.85, ctx.p.add(c.dirTo(ctx.p, aim_p).mul(160))) else false,
        7 => c.aiSelf(ctx, 420),
        else => false,
    };
}
const expect = c.std.testing.expect;
fn hasProjVar(g: *c.Game, src: c.Entity, v: u8) bool {
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(src) and pr.get(.proj).vfx_slot == 0 and pr.get(.proj).vfx_variant == v) return true;
    return false;
}
fn hasField(g: *c.Game, owner: c.Entity, slot: u8, seg: bool, follow: bool) bool {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(owner) and f.slot == slot and (!seg or f.shape == .segment) and (!follow or f.follow_owner)) return true;
    return false;
}
fn step(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    if (sec <= 0) r.tick() else r.run(sec);
}
test "jayce kit" {
    try expect(def.alt_abilities != null and def.alt_form != null and def.projectile_speed == 0 and def.alt_form.?.range_delta == 375 and def.alt_form.?.proj_speed == 1800);
    var r = try c.Rig.init(.jayce);
    defer r.deinit();
    r.maxFoe();
    const start_hp = r.foeHp(r.foe);
    const h = c.hero(r.g, r.me).?;
    try expect(h.spell.form == 0 and castVariant(h, 0) == 0 and c.st(r.g, r.me).?.range == 125);
    step(&r, 3, r.myPos(), 0.2);
    try expect(h.spell.form == 1 and castVariant(h, 0) == 1 and h.kit.dyn.u[2] == 2 and ghost(h) and c.st(r.g, r.me).?.range == 500 and c.atk(r.g, r.me).?.proj_speed == 1800);
    r.meAt(6400, 7000);
    r.foeAt(7300, 7000);
    step(&r, 0, .{ .x = 7300, .y = 7000 }, 0.25);
    try expect(hasProjVar(r.g, r.me, 1));
    r.run(0.7);
    h.cd[0] = 0;
    r.meAt(6400, 7000);
    r.foeAt(7700, 7000);
    step(&r, 2, .{ .x = 6650, .y = 7000 }, 0.1);
    try expect(hasField(r.g, r.me, 2, true, false));
    step(&r, 0, .{ .x = 7700, .y = 7000 }, 0.25);
    try expect(hasProjVar(r.g, r.me, 2));
    r.run(0.8);
    try expect(r.foeHp(r.foe) < start_hp);
    step(&r, 1, r.myPos(), 0);
    try expect(empoweredAttack(r.g, r.me, h) and h.kit.dyn.u[4] == 3);
    const w_mod = modifyBasicAttack(r.g, r.me, h, r.foe);
    try expect(w_mod.vfx_slot == 1 and w_mod.vfx_variant == 1);
    r.run(6.0);
    step(&r, 3, r.myPos(), 0.2);
    try expect(h.spell.form == 0 and h.kit.dyn.u[2] == 1);
    r.meAt(6950, 6950);
    r.foeAt(7100, 7100);
    step(&r, 0, .{ .x = 7100, .y = 7100 }, 0.1);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.0);
    step(&r, 1, r.myPos(), 0.25);
    try expect(hasField(r.g, r.me, 1, false, true));
    r.run(0.55);
    const pre_e_dist = r.myPos().dist(r.foePos());
    step(&r, 2, r.foePos(), 0.65);
    try expect(r.myPos().dist(r.foePos()) > pre_e_dist + 200.0);
}

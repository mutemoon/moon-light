const c = @import("common.zig");

const K = .{ .ftag = @as(u8, 77), .fdur = @as(f32, 6.0), .q_rng = @as(f32, 1100), .r_rng = @as(f32, 1060), .dspd = @as(f32, 2800), .e_spd = @as(f32, 3200), .e_w = @as(f32, 65), .r_untarget = @as(f32, 1.5) };

pub const def: c.data.HeroDef = .{
    .name = "霞",
    .title = "逆羽",
    .role = "射手",
    .lore = "反叛的瓦斯塔亚羽客，每次施法蓄积锐羽穿透敌阵并落羽于地，最终呼羽归巢禁锢群敌。",
    .passive = .{ "清洁之刃", "施放技能后获得3层羽毛（上限5层）；普攻穿透直线敌人并在终点留下持续6秒的羽毛。" },
    .base = .{ .hp = 590, .mp = 340, .hp_regen = 3.25, .mp_regen = 8.25, .ad = 60, .armor = 25, .mr = 30, .attack_speed = 0.658, .ms = 325, .range = 525 },
    .per = .{ .hp = 100, .mp = 40, .hp_regen = 0.55, .mp_regen = 0.75, .ad = 3.5, .armor = 4.2, .mr = 1.3, .as_pct = 0.039 },
    .projectile_speed = 2100,
    .abilities = .{
        .{ .name = "双刃", .desc = "向前方发射两把穿透飞羽，每把造成45/60/75/90/105(+50%额外AD)物理伤害并在终点留下2根羽毛。", .kind = .special, .style = .bolt_phys, .cd = 10, .cd_per = 0.5, .mana = 35, .dmg = 45, .dmg_per = 15, .range = K.q_rng, .radius = 45, .speed = K.dspd, .pierce = true, .windup = 0.25, .recover = 0.05 },
        .{ .name = "致命羽衣", .desc = "4秒内获得35/40/45/50/55%攻速，普攻额外造成20%物理伤害，命中敌方英雄获得30%移速。", .kind = .special, .style = .buff_haste, .cd = 18, .cd_per = 1, .mana = 60, .buff_dur = 4.0 },
        .{ .name = "呼羽", .desc = "召回所有场上羽毛，对沿途敌人造成50/65/80/95/110(+40%额外AD)物理伤害（随暴击率提升，多羽递减）；命中3根及以上禁锢1.25秒。", .kind = .special, .style = .ult_control, .cd = 12, .cd_per = 1, .mana = 20, .dmg = 50, .dmg_per = 15, .range = 2400, .radius = K.e_w, .speed = K.e_spd, .cc = .root, .cc_dur = 1.25, .windup = 0.10, .recover = 0.05 },
        .{ .name = "暴羽漫天", .desc = "跃向空中获得1.5秒不可选中与移速加成，随后扇形齐射5把穿透飞羽造成200/300/400(+100%额外AD)物理伤害并留下5根羽毛。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 20, .mana = 100, .dmg = 200, .dmg_per = 100, .range = K.r_rng, .radius = 32, .speed = K.dspd, .pierce = true },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .botrk, .deaths_dance },
};

fn bonusAd(st: c.data.Stats, level: u8) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(level -| 1))));
}
fn isFeather(f: *const c.field.Field, owner: c.Entity) bool {
    return f.kind == .ground_zone and f.tag == K.ftag and f.owner.eql(owner) and f.left > 0;
}
fn featherPos(f: *const c.field.Field) c.Vec2 {
    return if (f.arm_t > 0 and f.tick_acc > 0) f.p2.lerp(f.p, 1.0 - f.arm_t / f.tick_acc) else f.p;
}
fn countFeathers(g: *const c.Game, owner: c.Entity) u8 {
    var n: u8 = 0;
    for (&g.fields.list) |*f| n +|= @intFromBool(isFeather(f, owner));
    return n;
}
fn dropFeather(g: *c.Game, owner: c.Entity, team: u8, start: c.Vec2, end: c.Vec2, speed: f32) void {
    const clamped = c.Vec2.init(c.std.math.clamp(end.x, 50.0, c.game.map.wf - 50.0), c.std.math.clamp(end.y, 50.0, c.game.map.hf - 50.0));
    const travel = if (speed > 0) start.dist(clamped) / speed else 0;
    const f = &g.fields.list[g.fields.spawnGroundZone(owner, team, clamped, 48.0, travel + K.fdur, 0, 0, .physical) orelse return];
    f.tag = K.ftag;
    f.slot = 2;
    f.dir = c.dirTo(start, clamped).angle();
    f.no_vfx = travel > 0;
    f.arm_t = travel;
    f.tick_acc = travel;
    f.p2 = start;
}
fn isRecallMarkBuff(bx: c.comp.Buff, owner: c.Entity) bool {
    return bx.kind == .stats and bx.src.eql(owner) and bx.stats.ad == 0 and bx.stats.ap == 0 and bx.stats.armor == 0 and bx.stats.ms == 0;
}
fn clearRecallMarks(g: *c.Game, owner: c.Entity) void {
    var q = g.w.query(&.{.buffs});
    while (q.next()) |r| {
        const bf = r.get(.buffs);
        var changed = false;
        for (&bf.list) |*bx| if (isRecallMarkBuff(bx.*, owner)) {
            bx.* = .{};
            changed = true;
        };
        if (changed) bf.settle();
    }
}
fn recordRecallHit(g: *c.Game, owner: c.Entity, dst: c.Entity) u8 {
    const bf = c.buf(g, dst) orelse return 1;
    for (&bf.list) |*bx| if (isRecallMarkBuff(bx.*, owner)) {
        bx.value += 1.0;
        bx.time = 0.9;
        return @intFromFloat(@round(bx.value));
    };
    bf.add(.{ .kind = .stats, .value = 1.0, .time = 0.9, .src = owner });
    return 1;
}
fn fireUltVolley(g: *c.Game, e: c.Entity, h: *c.comp.Hero, angle: f32) void {
    const u = c.unit(g, e) orelse return;
    const pos = c.pos(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    const sp = c.spellbook.resolveSlot(h, 3);
    const dmg = c.spellbook.computeDamage(sp, st.*) + 1.00 * bonusAd(st.*, h.level);
    pos.face = angle;
    g.emit(.{ .area = .{ .p = pos.p, .dir = angle, .radius = K.r_rng, .a = sp.def, .src = e } });
    for ([5]f32{ -0.40, -0.20, 0.0, 0.20, 0.40 }) |off| {
        const dir_i = c.Vec2.fromAngle(angle + off);
        const start = pos.p.add(dir_i.mul(u.radius + 15.0));
        _ = c.spawnLinear(g, e, start, sp.def, dmg, .{ .start = start, .dir = dir_i, .speed = K.dspd, .range = K.r_rng, .width = 32, .dtype = .physical, .pierce = true, .color = sp.def.color, .size = 36, .vfx_slot = 3 });
        dropFeather(g, e, u.team, start, start.add(dir_i.mul(K.r_rng)), K.dspd);
    }
}
fn stepRecallFeathers(g: *c.Game, e: c.Entity) void {
    const my_pos = c.posOf(g, e);
    const e_ab = &def.abilities[2];
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr_row| {
        const pr = pr_row.get(.proj);
        if (!pr.src.eql(e) or pr.vfx_slot != 2 or pr.mode != .boomerang_back) continue;
        const p_pos = pr_row.get(.pos);
        if (p_pos.p.dist(p_pos.prev) <= 0.01) continue;
        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |ur| {
            const tu = ur.get(.unit);
            if (tu.kind.structure() or !g.targetable(ur.e, pr.team) or c.kits.realmIsolated(g, e, ur.e)) continue;
            var seen = false;
            for (pr.hits[0..pr.nhits]) |he| seen = seen or he.eql(ur.e);
            if (seen or pr.nhits == pr.hits.len) continue;
            const up = ur.get(.pos).p;
            if (c.Vec2.segDist(up, p_pos.prev, p_pos.p) > pr.width + tu.radius) continue;
            pr.hits[pr.nhits] = ur.e;
            pr.nhits += 1;
            const total_hits = recordRecallHit(g, e, ur.e);
            const falloff: f32 = @max(0.10, 1.0 - 0.05 * @as(f32, @floatFromInt(total_hits -| 1)));
            g.hit(.{ .src = e, .dst = ur.e, .amount = pr.dmg * falloff, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = e_ab.style });
            if (total_hits == 3) {
                _ = c.applyCc(g, e, ur.e, .root, 1.25, 0);
                g.emit(.{ .area = .{ .p = up, .dir = c.dirTo(up, my_pos).angle(), .radius = 160.0, .a = e_ab, .src = e, .variant = 1 } });
            }
        }
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    if (!u.alive) {
        d.f[2] = 0;
        d.f[4] = 0;
        d.u[3] = 0;
        return;
    }
    if (c.tickWindow(&d.f[0])) d.u[0] = 0;
    c.tickDown(&d.f[1], c.dt);
    if (d.f[2] > 0) {
        d.f[2] = @max(0.0, d.f[2] - c.dt);
        if (d.f[2] <= 0) d.u[3] = 0 else {
            const elapsed = K.r_untarget - d.f[2];
            d.u[3] = if (elapsed < 0.15) 1 else if (elapsed < 1.25) 2 else 3;
        }
    } else d.u[3] = 0;
    if (c.tickWindow(&d.f[4])) fireUltVolley(g, e, h, d.f[5]);
    c.castTelegraph(g, e, h, 0, &d.u[2], .{ .kind = .telegraph_rect, .range = K.q_rng, .width = 73, .origin_offset = u.radius, .color = c.style.vfx_pal.rose });
    for (&g.fields.list) |*f| if (isFeather(f, e) and f.arm_t > 0 and c.tickWindow(&f.arm_t)) {
        f.no_vfx = false;
    };
    stepRecallFeathers(g, e);
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0) s.as_pct += c.manaLinear(@max(@as(u8, 1), d.u[1]), 0.35, 0.05);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 1) 60.0 - 5.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[1]) -| 1)) else c.slotMana(h, slot);
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[2] > 0;
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return (if (c.unit(g, e)) |u| u.alive else false) and c.dynConst(h).f[2] > 0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[0] > 0 or d.f[1] > 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 2 or countFeathers(g, e) > 0;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (slot < 4) {
        d.u[0] = @min(@as(u8, 5), d.u[0] + 3);
        d.f[0] = K.fdur;
    }
    if (slot == 3) {
        d.f[2] = K.r_untarget;
        d.u[3] = 1;
        d.f[4] = 0.75;
        c.addMs(g, e, 0.30, K.r_untarget, false);
    }
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    const w_active = d.f[1] > 0;
    if (d.u[0] > 0) {
        d.u[0] -= 1;
        if (d.u[0] == 0) d.f[0] = 0;
        if (c.unit(g, e)) |u| {
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, c.posOf(g, target));
            const start = pos.add(dir.mul(u.radius));
            const pe = c.spawnLinear(g, e, c.posOf(g, target), null, c.st(g, e).?.ad * c.effect.levelLerp(h.level, 0.35, 0.55), .{ .start = start, .dir = dir, .speed = 3200, .range = 950, .width = 50, .dtype = .physical, .flags = .{ .proc = true }, .pierce = true, .color = c.data.hero(h.kind).color, .size = 28, .vfx_slot = 0 });
            if (g.w.get(pe, .proj)) |pr| {
                pr.hits[0] = target;
                pr.nhits = 1;
            }
            dropFeather(g, e, u.team, start, start.add(dir.mul(950)), 3200);
        }
    }
    return if (w_active) .{ .vfx_slot = 1, .extra_visual_shots = 1, .hit_style = .buff_haste } else .{};
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.proc and flags.basic and c.dyn(h).f[1] > 0) {
        const st = c.st(g, src).?.*;
        const bonus = st.ad * (if (flags.crit) (1.75 + st.crit_dmg) else 1.0) * 0.20;
        if (bonus > 0) g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .style = .buff_haste });
        if (tu.kind == .hero) c.addMs(g, src, 0.30, 1.5, false);
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const u = c.unit(g, e).?;
    const pos = c.pos(g, e).?;
    switch (ctx.slot) {
        0 => {
            const dmg = ctx.dmg + 0.50 * bonusAd(ctx.stats, ctx.h.level);
            const dir = c.dirTo(pos.p, ctx.cursor);
            const perp = c.Vec2.init(-dir.y, dir.x);
            for ([2]f32{ -28.0, 28.0 }) |lat| {
                const start = pos.p.add(dir.mul(u.radius)).add(perp.mul(lat));
                _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, dmg, .{ .start = start, .dir = dir, .speed = K.dspd, .range = K.q_rng, .width = 45, .dtype = .physical, .pierce = true, .color = ctx.spell.def.color, .size = 36, .vfx_slot = 0 });
                dropFeather(g, e, u.team, start, start.add(dir.mul(K.q_rng)), K.dspd);
            }
        },
        1 => {
            d.f[1] = 4.0;
            d.u[1] = ctx.spell.rank;
        },
        2 => {
            clearRecallMarks(g, e);
            const base_dmg = (ctx.dmg + 0.40 * bonusAd(ctx.stats, ctx.h.level)) * (1.0 + 0.75 * ctx.stats.crit);
            for (&g.fields.list) |*f| {
                if (!isFeather(f, e)) continue;
                const fp = featherPos(f);
                f.* = .{};
                const pe = c.spawnBoomerang(g, e, pos.p, null, base_dmg, .{ .start = fp, .dir = c.dirTo(fp, pos.p), .speed = K.e_spd, .range = 0, .width = K.e_w, .return_dmg = base_dmg, .dtype = .physical, .return_dtype = .physical, .pierce = true, .color = ctx.spell.def.color, .size = 38, .vfx_slot = 2 });
                if (g.w.get(pe, .proj)) |pr| {
                    pr.mode = .boomerang_back;
                    pr.no_collide = true;
                    pr.pierce = true;
                    pr.hit_style = ctx.spell.def.style;
                }
            }
        },
        3 => {
            const aim_ang = c.dirTo(pos.p, ctx.cursor).angle();
            d.f[5] = aim_ang;
            g.fx(pos.p, .{ .kind = .telegraph_cone, .dur = 0.75, .radius = K.r_rng, .width = 0.45, .dir = aim_ang, .team = u.team, .color = c.style.vfx_pal.rose });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, K.q_rng * 0.92, 0.15),
        1 => c.aiSelf(ctx, ctx.st.range + 150.0),
        2 => blk: {
            var line_hits: u8 = 0;
            for (&ctx.g.fields.list) |*f| line_hits +|= @intFromBool(isFeather(f, ctx.e) and c.Vec2.segDist(ctx.tp, featherPos(f), ctx.p) <= K.e_w + 65.0);
            break :blk if (line_hits >= 3 or (line_hits >= 2 and ctx.ehp.hp < ctx.ehp.max * 0.5)) ctx.cast(ctx.p) else false;
        },
        3 => if (my_hp.hp < my_hp.max * 0.45 or (ctx.dist <= K.r_rng * 0.85 and ctx.ehp.hp < ctx.ehp.max * 0.40)) ctx.cast(ctx.tp) else false,
        else => false,
    };
}

const exp = c.std.testing.expect;
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "xayah kit" {
    var r = try c.Rig.init(.xayah);
    defer r.deinit();
    r.maxFoe();
    r.meAt(6200, 7000);
    r.foeAt(6700, 7000);
    var hp0 = r.foeHp(r.foe);
    go(&r, 3, .{ .x = 7000, .y = 7000 }, 0.1);
    try exp(c.kits.untargetable(r.g, r.me) and r.hasFx(.telegraph_cone) and countFeathers(r.g, r.me) == 0);
    r.run(1.15);
    try exp(c.kits.untargetable(r.g, r.me) and r.foeHp(r.foe) < hp0 and countFeathers(r.g, r.me) == 5);
    r.run(0.35);
    try exp(!c.kits.untargetable(r.g, r.me) and countFeathers(r.g, r.me) >= 3);
    r.foeAt(6600, 7000);
    const hp_e = r.foeHp(r.foe);
    go(&r, 2, r.myPos(), 0.15);
    var pq = r.g.w.query(&.{.proj});
    try exp((while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 2 and pr.get(.proj).mode == .boomerang_back) break true;
    } else false) and countFeathers(r.g, r.me) == 0);
    r.run(0.45);
    try exp(r.foeHp(r.foe) < hp_e and r.hasBuff(r.foe, .root));
    r.run(0.85);
    const h = c.hero(r.g, r.me).?;
    c.dyn(h).u[0] = 0;
    c.dyn(h).f[0] = 0;
    h.cd = @splat(0);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.meAt(6200, 7000);
    r.foeAt(6600, 7000);
    const as0 = c.st(r.g, r.me).?.as_pct;
    const ms0 = c.st(r.g, r.me).?.ms;
    go(&r, 1, r.myPos(), 0.1);
    try exp(c.dynConst(h).u[0] == 3 and c.st(r.g, r.me).?.as_pct > as0 + 0.50);
    const mod = modifyBasicAttack(r.g, r.me, h, r.foe);
    try exp(mod.vfx_slot == 1 and mod.extra_visual_shots == 1);
    const behind = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6950, .y = 7000 }, .prev = .{ .x = 6950, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 500, .max = 500 }, .stats = c.data.Stats{ .hp = 500 } });
    const behind_hp0 = r.foeHp(behind);
    r.attack(r.foe);
    r.run(0.8);
    try exp(r.foeHp(behind) < behind_hp0 and countFeathers(r.g, r.me) >= 1 and c.st(r.g, r.me).?.ms > ms0 + 50.0);
    r.stop();
    r.run(6.2);
    r.foeAt(6650, 7000);
    hp0 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 6800, .y = 7000 }, 0.05);
    try exp(r.hasFx(.telegraph_rect));
    r.run(0.70);
    try exp(r.foeHp(r.foe) < hp0 and countFeathers(r.g, r.me) == 2);
}

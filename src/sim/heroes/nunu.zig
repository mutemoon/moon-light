const c = @import("common.zig");

const K = .{ .p_dur = @as(f32, 4.0), .w_full = @as(f32, 3.0), .w_max = @as(f32, 6.0), .w_rng = @as(f32, 550.0), .w_spd = @as(f32, 1100.0), .e_iv = @as(f32, 0.65), .e_zdur = @as(f32, 2.20), .e_zrad = @as(f32, 420.0), .e_spd = @as(f32, 1600.0), .e_rng = @as(f32, 700.0), .e_w = @as(f32, 40.0), .r_dur = @as(f32, 3.0), .r_rad = @as(f32, 650.0) };
pub const def: c.data.HeroDef = .{
    .name = "努努和威朗普",
    .title = "雪原双子",
    .role = "坦克 / 辅助",
    .lore = "男孩与雪怪并肩穿行冻原，将笑声化作滚滚雪球与凛冽寒风。",
    .passive = .{ "弗雷尔卓德的呼唤", "对敌人造成伤害后获得 20% 攻击速度与 10% 移动速度，持续 4 秒。" },
    .base = .{ .hp = 610, .mp = 280, .hp_regen = 5.0, .mp_regen = 7.0, .ad = 61, .armor = 29, .mr = 32, .attack_speed = 0.625, .ms = 345, .range = 125 },
    .per = .{ .hp = 90, .mp = 42, .hp_regen = 0.8, .mp_regen = 0.5, .ad = 3.0, .armor = 4.2, .mr = 2.05, .as_pct = 0.0225 },
    .projectile_speed = 0,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .sunfire_aegis, .merc_treads, .heartsteel, .jaksho, .spirit_visage, .thornmail },
    .abilities = .{
        .{ .name = "吞噬", .desc = "威朗普噬咬目标造成伤害并回复生命（对小兵野怪造成真实伤害；自身低血量时治疗提升 50%）。", .kind = .special, .style = .arc_slash, .cd = 13, .cd_per = 1, .mana = 60, .dmg = 400, .dmg_per = 200, .dtype = .true_damage, .range = 125, .windup = 0.25, .recover = 0.15 },
        .{ .name = "雪球大战！", .desc = "推滚一颗不断变大的雪球并可随时转向或再施放推出，撞击敌人造成伤害、击飞与眩晕。", .kind = .special, .style = .dash_strike, .cd = 14, .mana = 50, .dmg = 36, .dmg_per = 9, .ap = 0.30, .dtype = .magic, .range = 1250, .radius = 160, .windup = 0.10, .recover = 0.15 },
        .{ .name = "雪球弹幕", .desc = "连续投掷三轮雪球造成魔法伤害与减速，范围霜环结束时对雪缚敌人造成额外伤害与禁锢。", .kind = .special, .style = .bolt_magic, .cd = 14, .cd_per = 1, .mana = 50, .dmg = 15, .dmg_per = 7.5, .ap = 0.12, .dtype = .magic, .cc = .slow, .cc_dur = 2.5, .cc_amt = 0.30, .range = K.e_rng, .radius = K.e_w, .speed = K.e_spd, .windup = 0.10, .recover = 0.15 },
        .{ .name = "绝对零度", .desc = "引导暴风雪获得护盾并持续减速周围敌人，引导结束或提前释放造成高额魔法伤害。", .kind = .special, .style = .ult_control, .cd = 110, .cd_per = 10, .mana = 100, .dmg = 625, .dmg_per = 325, .ap = 3.0, .dtype = .magic, .range = K.r_rad, .radius = K.r_rad, .windup = 0.0, .recover = 0.15 },
    },
};

fn bonusHp(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.hp - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1))));
}
fn wBallHitRadius(frac: f32) f32 {
    return 48.0 + 102.0 * frac;
}
fn wBallOffset(frac: f32) f32 {
    return 45.0 + (42.0 + 106.0 * frac) * 0.95;
}
fn killProj(g: *c.Game, ent: *c.Entity) void {
    if (ent.isNone()) return;
    if (g.w.get(ent.*, .proj) != null) g.w.kill(ent.*);
    ent.* = .none;
}
fn detonateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2) void {
    const d = c.dyn(h);
    const frac = c.std.math.clamp(d.f[1] / K.w_full, 0.0, 1.0);
    killProj(g, &d.ent[0]);
    d.u[0] = 0;
    d.f[1..3].* = .{ 0, 0 };
    const st = if (c.st(g, e)) |s| s.* else def.base;
    const dmg = def.abilities[1].damage(@max(@as(u8, 1), d.u[1]), st) * (1.0 + 3.0 * frac);
    const radius = 150.0 + 90.0 * frac;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, radius, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .dash_strike });
        _ = c.applyCc(g, e, dst, .knockup, 0.50 + 0.25 * frac, 0);
        _ = c.applyCc(g, e, dst, .stun, 0.50 + 0.75 * frac, 0);
    }
    g.emit(.{ .area = .{ .p = center, .dir = d.pt[0].angle(), .radius = radius, .a = &def.abilities[1], .src = e } });
}
fn freezeAct(g: *c.Game, e: c.Entity) void {
    if (c.mov(g, e)) |m| c.movement.stop(m);
    if (c.atk(g, e)) |at| at.windup = 0;
}
fn stepW(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) return;
    if (d.u[0] == 1) {
        if (c.buf(g, e)) |b| if (c.effect.blocksCast(b) or c.effect.blocksMove(b)) return detonateW(g, e, h, c.posOf(g, e));
        d.f[1] = @min(K.w_full, d.f[1] + c.dt);
        d.f[2] -= c.dt;
        const pc = c.pos(g, e) orelse return;
        const st = if (c.st(g, e)) |s| s.* else def.base;
        const frac = c.std.math.clamp(d.f[1] / K.w_full, 0.0, 1.0);
        if (d.pt[1].dist(pc.p) > 20.0) {
            const cur_ang = d.pt[0].angle();
            const delta = c.math.lerpAngle(0, c.dirTo(pc.p, d.pt[1]).angle() - cur_ang, 1.0);
            d.pt[0] = c.Vec2.fromAngle(cur_ang + c.std.math.clamp(delta, -2.4 * c.dt, 2.4 * c.dt));
        }
        const next_p = c.kits.clampPos(g, e, pc.p.add(d.pt[0].mul(st.ms * (1.0 + 0.45 * frac) * c.dt)));
        pc.face = d.pt[0].angle();
        freezeAct(g, e);
        if (!g.nav.walkable(next_p)) return detonateW(g, e, h, pc.p);
        pc.p = next_p;
        const ball_center = pc.p.add(d.pt[0].mul(wBallOffset(frac)));
        if (!c.nearestEnemy(g, e, ball_center, wBallHitRadius(frac)).isNone() or d.f[2] <= 0) detonateW(g, e, h, ball_center);
    } else if (d.u[0] == 2) {
        d.f[2] -= c.dt;
        const old_p = d.pt[1];
        const next_p = old_p.add(d.pt[0].mul(K.w_spd * c.dt));
        d.pt[1] = next_p;
        const hit_r = wBallHitRadius(c.std.math.clamp(d.f[1] / K.w_full, 0.0, 1.0));
        if (g.fields.checkProjectile(c.teamOf(g, e), old_p, next_p, hit_r * 0.75)) |hit| if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
            killProj(g, &d.ent[0]);
            d.u[0] = 0;
            return;
        };
        if (!g.nav.walkable(next_p)) return detonateW(g, e, h, old_p);
        if (!c.nearestEnemy(g, e, next_p, hit_r).isNone() or d.f[2] <= 0) detonateW(g, e, h, next_p);
    }
}
fn stepE(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const active = (d.u[3] & 0x0F) != 0;
    if (d.u[2] == 0 and !active) return;
    const rank = @max(@as(u8, 1), d.u[3] >> 4);
    const team = c.teamOf(g, e);
    const st = if (c.st(g, e)) |s| s.* else def.base;
    const pos = c.posOf(g, e);
    if (d.u[2] > 0 and (if (c.buf(g, e)) |b| c.effect.blocksCast(b) else false)) d.u[2] = 0;
    if (d.u[2] > 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.u[2] -= 1;
            d.f[3] = K.e_iv;
            const base_dir = c.dirTo(pos, d.pt[2]);
            const base_ang = base_dir.angle();
            const ball_dmg = def.abilities[2].damage(rank, st);
            for ([_]struct { ang: f32, fwd: f32 }{ .{ .ang = -0.07, .fwd = 65.0 }, .{ .ang = 0.0, .fwd = 42.0 }, .{ .ang = 0.07, .fwd = 18.0 } }) |sh| {
                const shot_dir = c.Vec2.fromAngle(base_ang + sh.ang);
                _ = c.spawnLinear(g, e, d.pt[2], &def.abilities[2], ball_dmg, .{ .start = pos.add(shot_dir.mul(sh.fwd)), .dir = shot_dir, .speed = K.e_spd, .range = K.e_rng, .width = K.e_w, .dtype = .magic, .color = c.style.vfx_pal.ice, .size = 20, .vfx_slot = 2 });
            }
            g.emit(.{ .shot = .{ .src = e, .p = pos.add(base_dir.mul(45.0)), .dir = base_ang } });
        }
    }
    if (active and c.tickWindow(&d.f[5])) {
        d.u[2..4].* = .{ 0, 0 };
        g.fields.clearSlot(g, e, 2);
        const r_off: f32 = @floatFromInt(rank - 1);
        const bonus_root_dmg = (20.0 + 15.0 * r_off) + 0.80 * st.ap;
        for (c.effect.queryCircle(g, e, team, pos, K.e_zrad, .{}).slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            const bf = c.buf(g, dst) orelse continue;
            var slowed = false;
            for (bf.list) |bx| slowed = slowed or (bx.kind == .slow and bx.src.eql(e));
            if (!slowed) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = bonus_root_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
            _ = c.applyCc(g, e, dst, .root, 0.75 + 0.125 * r_off, 0);
        }
        g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.e_zrad, .a = &def.abilities[2], .src = e } });
    }
}
fn detonateR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if ((d.u[4] & 0x0F) == 0) return;
    const rank = @max(@as(u8, 1), d.u[4] >> 4);
    const elapsed = d.f[11];
    d.u[4] = 0;
    d.f[11] = 0;
    d.channel = .{};
    g.fields.clearSlot(g, e, 3);
    const pos = c.posOf(g, e);
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.r_rad and fr.get(.pos).p.dist(pos) < 5.0) g.w.kill(fr.e);
    const st = if (c.st(g, e)) |s| s.* else def.base;
    const charge = c.std.math.clamp(elapsed / K.r_dur, 0.0, 1.0);
    _ = c.circleHit(g, e, pos, K.r_rad, &def.abilities[3], def.abilities[3].damage(rank, st) * (0.20 + 0.80 * charge), .{ .kind = .slow, .dur = 2.0, .amt = 0.50 + 0.45 * charge }, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_rad, .a = &def.abilities[3], .src = e } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[4], c.dt);
    stepW(g, e, h);
    stepE(g, e, h);
    if ((d.u[4] & 0x0F) != 0) {
        if (!d.channel.active) detonateR(g, e, h) else {
            d.f[11] = @min(K.r_dur, d.f[11] + c.dt);
            freezeAct(g, e);
            const slow_amt = 0.50 + 0.45 * c.std.math.clamp(d.f[11] / K.r_dur, 0.0, 1.0);
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), c.posOf(g, e), K.r_rad, .{}).slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) {
                _ = c.applyCc(g, e, dst, .slow, 0.25, slow_amt);
            };
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).f[0] > 0) {
        s.as_pct += 0.20;
        s.ms *= 1.10;
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 1 or slot == 2) return c.manaLinear(h.rank[slot], 50.0, 5.0);
    return def.abilities[if (slot < 4) slot else 0].mana;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const d = c.dynConst(h);
    if ((d.u[0] == 1 and slot != 1) or ((d.u[4] & 0x0F) == 1 and slot != 3)) return false;
    return slot != 0 or !c.nearestEnemy(g, e, c.posOf(g, e), 240.0).isNone();
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 1 and d.u[0] == 1) {
        const pos = c.posOf(g, e);
        const dir = if (cursor.dist(pos) > 10.0) c.dirTo(pos, cursor) else d.pt[0];
        const frac = c.std.math.clamp(d.f[1] / K.w_full, 0.0, 1.0);
        const start = pos.add(dir.mul(wBallOffset(frac)));
        d.pt[0..2].* = .{ dir, start };
        d.u[0] = 2;
        d.f[2] = K.w_rng / K.w_spd;
        killProj(g, &d.ent[0]);
        d.ent[0] = c.spawnLinear(g, e, cursor, &def.abilities[1], 0, .{ .start = start, .dir = dir, .speed = K.w_spd, .range = K.w_rng, .width = wBallHitRadius(frac), .dtype = .magic, .color = c.style.vfx_pal.ice, .size = 42.0 + 106.0 * frac, .no_collide = true, .blockable = false, .reflectable = false, .stop_on_wall = true, .vfx_slot = 1 });
        return true;
    }
    if (slot == 3 and (d.u[4] & 0x0F) == 1) {
        detonateR(g, e, h);
        return true;
    }
    return false;
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const d = c.dyn(c.hero(g, e) orelse return);
    if (d.u[0] == 1) d.pt[1] = p;
    if ((d.u[3] & 0x0F) != 0) d.pt[2] = p;
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    const d = c.dyn(h);
    if (d.u[0] == 1) {
        d.pt[1] = p;
        return true;
    }
    if ((d.u[4] & 0x0F) == 1) detonateR(g, e, h);
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot == 3) detonateR(g, e, h);
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    if (c.hero(g, e)) |h| c.dyn(h).f[0] = K.p_dur;
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, _: c.comp.DamageFlags) void {
    if (dealt > 0) c.dyn(h).f[0] = K.p_dur;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const pos = c.posOf(g, e);
    const d = c.dyn(ctx.h);
    switch (ctx.spell.origin_slot) {
        0 => {
            var target = c.nearestEnemy(g, e, ctx.cursor, 140.0);
            if (target.isNone() or c.posOf(g, target).dist(pos) > 300.0) target = c.nearestEnemy(g, e, pos, 240.0);
            if (target.isNone()) return;
            const tu = c.unit(g, target) orelse return;
            const bhp = bonusHp(ctx.h, ctx.stats);
            const is_hero = tu.kind == .hero;
            const r_off: f32 = @floatFromInt(ctx.spell.rank -| 1);
            g.hit(.{ .src = e, .dst = target, .amount = if (is_hero) (60.0 + 40.0 * r_off) + 0.65 * ctx.stats.ap + 0.05 * bhp else ctx.dmg, .dtype = if (is_hero) .magic else .true_damage, .flags = .{ .ability = true }, .style = .arc_slash });
            _ = c.healUnit(g, e, e, ((65.0 + 30.0 * r_off) + 0.90 * ctx.stats.ap + 0.10 * bhp) * (if (if (c.hp(g, e)) |hp| hp.hp < hp.max * 0.5 else false) @as(f32, 1.5) else 1.0));
            d.f[4] = 0.85;
            const tp = c.posOf(g, target);
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 95.0, .a = ctx.spell.def, .src = e } });
        },
        1 => {
            d.u[0..2].* = .{ 1, ctx.spell.rank };
            d.f[1..3].* = .{ 0, K.w_max };
            d.pt[0..2].* = .{ c.dirTo(pos, ctx.cursor), ctx.cursor };
        },
        2 => {
            d.u[2..4].* = .{ 3, (ctx.spell.rank << 4) | 1 };
            d.f[3] = 0;
            d.f[5] = K.e_zdur;
            d.pt[2] = ctx.cursor;
            g.fields.clearSlot(g, e, 2);
            _ = c.spawnZone(g, e, pos, K.e_zrad, K.e_zdur, .{ .slot = 2, .follow_owner = true, .charge_dur = K.e_zdur });
            stepE(g, e, ctx.h);
        },
        3 => {
            const r_off: f32 = @floatFromInt(ctx.spell.rank -| 1);
            c.shieldUnit(g, e, (65.0 + 10.0 * r_off) + 1.50 * ctx.stats.ap + (0.30 + 0.10 * r_off) * bonusHp(ctx.h, ctx.stats), 6.0);
            d.u[4] = 1 | (ctx.spell.rank << 4);
            d.f[11] = 0;
            c.startChannel(ctx.h, 3, K.r_dur, ctx.cursor, .none, false);
            g.fields.clearSlot(g, e, 3);
            _ = c.spawnZone(g, e, pos, K.r_rad, K.r_dur, .{ .slot = 3, .follow_owner = true, .charge_dur = K.r_dur });
            _ = c.circleHit(g, e, pos, K.r_rad, &def.abilities[3], 0, .{ .kind = .slow, .dur = 0.25, .amt = 0.50 }, .{});
            g.fx(pos, .{ .kind = .telegraph_ring, .dur = K.r_dur, .radius = K.r_rad, .team = c.teamOf(g, e), .color = c.style.vfx_pal.ice });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    if ((d.u[4] & 0x0F) == 1) return if (ctx.slot == 3 and ctx.dist > K.r_rad * 0.85) ctx.cast(ctx.p) else false;
    if (d.u[0] == 1) return if (ctx.slot == 1 and ctx.dist <= 180.0 and d.f[1] >= 0.4) ctx.cast(ctx.tp) else false;
    return switch (ctx.slot) {
        1 => if (ctx.dist > 220.0) c.aiLead(ctx, 1150.0, 0.2) else false,
        2 => c.aiLead(ctx, K.e_rng * 0.9, 0.15),
        0 => if (my_hp.hp < my_hp.max * 0.9 or ctx.ehp.hp < ctx.ehp.max * 0.6) c.aiTarget(ctx, 220.0) else false,
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75) c.aiSelf(ctx, 450.0) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
fn spawnDummy(r: *c.Rig, x: f32, resist: f32) c.Entity {
    const e = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = x, .y = 7000 }, .prev = .{ .x = x, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 30 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000, .armor = resist, .mr = resist }, .buffs = c.comp.Buffs{} });
    r.tick();
    return e;
}
fn hasField(r: *const c.Rig, slot: u8, charge: f32) bool {
    for (r.g.fields.list) |fld| if (fld.kind == .ground_zone and fld.slot == slot and fld.owner.eql(r.me) and fld.left > 0 and (charge == 0 or fld.charge_dur == charge)) return true;
    return false;
}
fn reset(r: *c.Rig, fx: f32) void {
    r.meAt(6400, 7000);
    r.foeAt(fx, 7000);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.fullMp();
}

test "nunu P Q W E R" {
    var r = try c.Rig.init(.nunu);
    defer r.deinit();
    r.run(0.05);
    r.fullMp();
    const h = c.hero(r.g, r.me).?;
    const base_ms = c.st(r.g, r.me).?.ms;
    const base_as = c.st(r.g, r.me).?.as_pct;
    const dummy = spawnDummy(&r, 6560, 0);
    r.attack(dummy);
    r.run(1.0);
    r.stop();
    r.run(0.05);
    try expect(c.st(r.g, r.me).?.as_pct >= base_as + 0.19 and c.st(r.g, r.me).?.ms > base_ms * 1.09);
    const creep = spawnDummy(&r, 6540, 200);
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.3;
    const hp_before = php.hp;
    go(&r, 0, .{ .x = 6540, .y = 7000 }, 0.5);
    try expect(r.foeHp(creep) < 850.0 and php.hp > hp_before + 250.0);
    r.g.w.kill(dummy);
    r.g.w.kill(creep);
    r.maxFoe();
    reset(&r, 6900);
    r.run(0.05);
    const w_hp0 = r.foeHp(r.foe);
    go(&r, 1, .{ .x = 6900, .y = 7000 }, 1.15);
    try expect(r.foeHp(r.foe) < w_hp0 and (r.hasBuff(r.foe, .stun) or r.hasBuff(r.foe, .knockup)));
    r.run(1.8);
    reset(&r, 7100);
    h.cd[1] = 0;
    const w2_hp0 = r.foeHp(r.foe);
    go(&r, 1, .{ .x = 7100, .y = 7000 }, 0.45);
    go(&r, 1, .{ .x = 7100, .y = 7000 }, 0.05);
    try expect(c.dynConst(h).u[0] == 2 and !c.dynConst(h).ent[0].isNone());
    r.run(0.65);
    try expect(r.foeHp(r.foe) < w2_hp0 and c.dynConst(h).ent[0].isNone());
    r.run(1.8);
    reset(&r, 6650);
    const e_hp0 = r.foeHp(r.foe);
    go(&r, 2, .{ .x = 6650, .y = 7000 }, 0.35);
    const saw_e = hasField(&r, 2, 0);
    r.run(2.25);
    try expect(r.foeHp(r.foe) < e_hp0 and r.hasBuff(r.foe, .slow) and saw_e and r.hasBuff(r.foe, .root));
    r.run(1.2);
    const r_hp0 = r.foeHp(r.foe);
    r.fullMp();
    go(&r, 3, .{ .x = 6650, .y = 7000 }, 0.3);
    try expect(php.shield > 50.0 and r.hasBuff(r.foe, .slow) and r.hasFx(.telegraph_ring) and hasField(&r, 3, K.r_dur));
    r.run(3.0);
    try expect(r.foeHp(r.foe) < r_hp0 - 400.0);
}

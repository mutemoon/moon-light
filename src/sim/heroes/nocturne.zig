const c = @import("common.zig");

const K = .{ .p_cd = @as(f32, 12.0), .p_aoe = @as(f32, 250), .q_spd = @as(f32, 1600), .q_w = @as(f32, 80), .q_tw = @as(f32, 165), .q_dur = @as(f32, 5.0), .q_mark = @as(f32, 777.0), .w_sh = @as(f32, 1.5), .w_buf = @as(f32, 5.0), .e_dur = @as(f32, 2.0), .e_brk = @as(f32, 465), .r_dur = @as(f32, 6.0), .r_spd = @as(f32, 2000), .r_ranges = [3]f32{ 2500, 3250, 4000 } };
pub const def: c.data.HeroDef = .{
    .name = "梦魇",
    .title = "永恒梦魇",
    .role = "刺客 / 战士",
    .lore = "从所有生灵噩梦中凝结而成的暗影猎手，在黑暗降临之际瞬间突袭猎物。",
    .passive = .{ "夜魔翅膀", "每隔12秒下次普攻顺劈周围造成120%攻击力伤害，并按命中目标数回复生命。" },
    .base = .{ .hp = 655, .mp = 275, .hp_regen = 7.0, .mp_regen = 7.0, .ad = 62, .armor = 38, .mr = 32, .attack_speed = 0.721, .ms = 345, .range = 125 },
    .per = .{ .hp = 109, .mp = 35, .hp_regen = 0.75, .mp_regen = 0.45, .ad = 2.6, .armor = 4.7, .mr = 2.05, .as_pct = 0.027 },
    .projectile_speed = 0,
    .visual_base = .mordekaiser,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .berserkers, .stridebreaker, .eclipse, .deaths_dance, .black_cleaver, .steraks_gage },
    .abilities = .{
        .{ .name = "暗影之刃", .desc = "投出暗影之刃造成65/110/155/200/245(+85%额外攻击)物理伤害，留下暗影之径提供20-40%移速和15-55攻击力。", .kind = .special, .style = .bolt_phys, .cd = 8, .mana = 60, .dmg = 65, .dmg_per = 45, .dtype = .physical, .range = 1200, .radius = K.q_w, .speed = K.q_spd, .pierce = true, .windup = 0.25, .recover = 0.05 },
        .{ .name = "黑暗庇护", .desc = "被动提升30/35/40/45/50%攻速；主动开启1.5秒法术护盾，成功抵挡技能后攻速翻倍5秒。", .kind = .special, .style = .buff_shield, .cd = 20, .cd_per = 2, .mana = 50, .range = 0, .windup = 0, .recover = 0 },
        .{ .name = "无法言喻的恐惧", .desc = "用梦魇锁链连接目标2秒，累计造成80/125/170/215/260(+100%法强)魔法伤害，未挣脱则恐惧1.25-2.25秒。", .kind = .special, .style = .ult_control, .cd = 15, .cd_per = 1, .mana = 60, .dmg = 80, .dmg_per = 45, .ap = 1.0, .dtype = .magic, .range = 425, .windup = 0.05, .recover = 0.05 },
        .{ .name = "偏执", .desc = "致盲所有敌方英雄6秒；可再次施放飞向2500/3250/4000码内一名敌方英雄，造成150/275/400(+120%额外攻击)物理伤害。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 25, .mana = 100, .dmg = 150, .dmg_per = 125, .dtype = .physical, .range = 2500, .windup = 0.05, .recover = 0.05 },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0 or slot == 2) return ([5]f32{ 60, 65, 70, 75, 80 })[c.rankIdx(h.rank[slot], 5)];
    if (slot == 3 and h.kit.dyn.recast.active()) return 0;
    return def.abilities[if (slot < 4) slot else 0].mana;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.f[1] > 0 and d.u[1] == 1;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[0] <= 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0 and d.u[1] == 1) {
        const qi = c.rankIdx(if (d.u[0] > 0) d.u[0] else @max(@as(u8, 1), h.rank[0]), 5);
        s.ad += ([5]f32{ 15, 25, 35, 45, 55 })[qi];
        s.ms *= 1.0 + ([5]f32{ 0.20, 0.25, 0.30, 0.35, 0.40 })[qi];
    }
    if (h.rank[1] > 0) {
        const as = ([5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 })[c.rankIdx(h.rank[1], 5)];
        s.as_pct += if (d.f[3] > 0) as * 2.0 else as;
    }
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot != 2) return true;
    const pos = c.posOf(g, e);
    if (!c.nearestEnemy(g, e, pos, def.abilities[2].range + 65).isNone()) return true;
    return if (cursor) |cur| !c.nearestEnemy(g, e, cur, 150).isNone() and pos.dist(cur) <= def.abilities[2].range + 65 else false;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 3 or !h.kit.dyn.recast.active()) return false;
    if (h.cd[3] > 0) return true;
    const u = c.unit(g, e) orelse return true;
    const pos = c.posOf(g, e);
    const r_rank = @max(@as(u8, 1), h.rank[3]);
    const r_range = K.r_ranges[c.rankIdx(r_rank, 3)];
    var target: c.Entity = .none;
    var best_d: f32 = 1e9;
    for (g.heroes[1 - u.team]) |fe| {
        const fp = c.posOf(g, fe);
        if (!g.targetable(fe, u.team) or c.kits.realmIsolated(g, e, fe) or fp.dist(pos) > r_range) continue;
        const dc = fp.dist(cursor);
        if (dc < best_d) {
            best_d = dc;
            target = fe;
        }
    }
    if (target.isNone()) return true;
    const d = c.dyn(h);
    _ = d.recast.advance(0);
    var st = c.statsOf(g, e);
    st.haste += c.items.extraAbilityHaste(h, 3);
    h.cd[3] = def.abilities[3].cooldown(r_rank, st);
    h.cd_max[3] = h.cd[3];
    d.ent[2] = target;
    d.u[4] = r_rank;
    d.f[8] = 3.0;
    c.addBuff(g, e, .{ .kind = .unstoppable, .value = 1, .time = 3.0 });
    _ = c.dashUnit(g, e, .{ .cursor = c.posOf(g, target), .range = r_range, .speed = K.r_spd, .wall_mode = .free });
    return true;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (h.kit.dyn.f[0] <= 0) .{ .bonus = c.statsOf(g, e).ad * 0.20, .hit_style = .cleave } else .{};
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const u = c.unit(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[0] <= 0) {
        d.f[0] = K.p_cd;
        const st = (c.st(g, e) orelse return).*;
        const pos = c.posOf(g, e);
        const others = c.effect.queryCircle(g, e, u.team, pos, K.p_aoe, .{ .exclude = target });
        for (others.slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) g.hit(.{ .src = e, .dst = dst, .amount = st.ad * 1.20, .dtype = .physical, .flags = .{ .proc = true }, .style = .cleave });
        _ = c.healUnit(g, e, e, (c.effect.levelLerp(h.level, 13.0, 32.0) + 0.30 * st.ap) * @as(f32, @floatFromInt(1 + others.len)));
        g.fx(pos, .{ .kind = .ring, .dur = 0.25, .radius = K.p_aoe, .color = def.color });
    } else c.tickDown(&d.f[0], 1.0);
}
fn spawnFollowZone(g: *c.Game, e: c.Entity, target: c.Entity, rad: f32, dur: f32, slot: u8, dtype: c.data.DamageType) void {
    if (c.spawnZone(g, e, c.posOf(g, target), rad, dur, .{ .dtype = dtype, .slot = slot })) |zf| {
        zf.follow_target = true;
        zf.target = target;
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (d.f[1] > 0 and flags.ability and tu.kind == .hero and d.ent[0].isNone()) {
        const dp = c.posOf(g, dst);
        if (c.Vec2.segDist(dp, d.pt[0], d.pt[1]) <= K.q_tw) {
            d.ent[0] = dst;
            d.pt[2] = dp;
            d.u[7] = 0;
            c.addBuff(g, dst, .{ .kind = .stats, .value = K.q_mark, .time = d.f[1], .dur = d.f[1], .src = src });
            spawnFollowZone(g, src, dst, K.q_tw * 0.75, d.f[1], 0, .physical);
        }
    }
}
fn popWShield(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.f[2..4].* = .{ 0, K.w_buf };
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 150, .a = &def.abilities[1], .src = e } });
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, dtype: c.data.DamageType) void {
    const d = c.dyn(h);
    if (d.f[2] <= 0) return;
    const b = c.buf(g, e);
    const hp = c.hp(g, e) orelse return;
    const src = hp.last_src;
    var block = (if (b) |buffs| !buffs.has(.spell_shield) else false) or dtype == .magic or (c.atk(g, src) != null and c.atk(g, src).?.proj_speed <= 0 and c.atk(g, src).?.anim < 0.99);
    if (!block and !src.isNone()) for (g.events.items) |ev| if ((ev == .release and ev.release.src.eql(src)) or (ev == .area and ev.area.src.eql(src))) {
        block = true;
        break;
    };
    if (!block) return;
    hp.hp = @min(hp.max, hp.hp + dealt);
    if (b) |buffs| buffs.remove(.spell_shield);
    popWShield(g, e, d);
}
fn spawnTrailSeg(g: *c.Game, e: c.Entity, p: c.Vec2, p2: c.Vec2, hw: f32, dur: f32) void {
    if (c.spawnZone(g, e, p, hw, dur, .{ .dtype = .physical, .slot = 0 })) |fl| {
        fl.shape = .segment;
        fl.p = p;
        fl.p2 = p2;
        fl.half_width = hw;
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    const pos = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(u.radius));
            d.ent[3] = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, 65.0 + 45.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.85 * bonusAd(h, ctx.stats), .{ .start = start, .dir = dir, .speed = K.q_spd, .range = ctx.spell.def.range, .width = K.q_w, .dtype = .physical, .pierce = true, .color = def.color });
            d.pt[0..2].* = .{ pos, pos.add(dir.mul(ctx.spell.def.range)) };
            d.f[1] = K.q_dur;
            d.u[0..2].* = .{ ctx.spell.rank, 1 };
            d.ent[0] = .none;
            g.fields.clearSlot(g, e, 0);
            spawnTrailSeg(g, e, pos, start.add(dir.mul(40)), K.q_tw, K.q_dur);
        },
        1 => {
            d.f[2] = K.w_sh;
            d.u[2] = ctx.spell.rank;
            c.addBuff(g, e, .{ .kind = .spell_shield, .value = 1, .time = K.w_sh + 0.1 });
        },
        2 => {
            var tgt: c.Entity = .none;
            var best_d: f32 = 1e9;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const tu = r.get(.unit);
                const tp = r.get(.pos).p;
                if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e) or tp.dist(pos) > ctx.spell.def.range + tu.radius + 40) continue;
                const cd = tp.dist(ctx.cursor);
                if (cd < best_d) {
                    best_d = cd;
                    tgt = r.e;
                }
            }
            if (tgt.isNone()) return;
            d.ent[1] = tgt;
            d.f[4..7].* = .{ K.e_dur, 0, ctx.dmg };
            d.u[3] = ctx.spell.rank;
            d.u[5] = 0;
            g.fields.clearSlot(g, e, 2);
            if (g.fields.spawnTether(e, tgt, u.team, pos, K.e_brk + c.radiusOf(g, tgt), K.e_dur + 0.1, 0, .magic)) |ti| {
                const tf = &g.fields.list[ti];
                tf.slot = 2;
                tf.resolve_pull = false;
                tf.follow_owner = true;
            }
            spawnFollowZone(g, e, tgt, 170.0, K.e_dur + 0.1, 2, .magic);
        },
        3 => {
            d.recast.arm(h.cd[3], K.r_dur, 2);
            h.cd[3] = 0;
            d.f[7] = K.r_dur;
            d.u[4] = ctx.spell.rank;
            for (g.heroes[1 - u.team]) |fe| if (g.aliveUnit(fe) != null and !c.kits.realmIsolated(g, e, fe)) if (c.buf(g, fe)) |bf| {
                if (bf.has(.spell_shield)) bf.remove(.spell_shield) else bf.add(.{ .kind = .nearsight, .value = 1.0, .time = K.r_dur, .dur = K.r_dur, .src = e });
            };
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    c.castTelegraph(g, e, h, 0, &d.u[6], .{ .color = c.style.ui.mp, .origin_offset = c.radiusOf(g, e) });
    c.tickDown(&d.f[0], c.dt);
    if (d.f[1] > 0) {
        c.tickDown(&d.f[1], c.dt);
        if (!d.ent[3].isNone()) {
            if (g.w.get(d.ent[3], .proj) == null) d.ent[3] = .none;
            const p2_now = if (d.ent[3].isNone()) d.pt[1] else c.posOf(g, d.ent[3]);
            for (&g.fields.list) |*fl| if (fl.kind == .ground_zone and fl.shape == .segment and fl.slot == 0 and fl.owner.eql(e) and !fl.follow_target and fl.p.x == d.pt[0].x and fl.p.y == d.pt[0].y) {
                fl.p2 = p2_now;
            };
        }
        if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null and d.u[7] < 5) {
            const mp = c.posOf(g, d.ent[0]);
            if (mp.dist(d.pt[2]) >= 120.0) {
                spawnTrailSeg(g, e, d.pt[2], mp, K.q_tw * 0.85, d.f[1]);
                d.pt[2] = mp;
                d.u[7] += 1;
            }
        }
        const on_line = c.Vec2.segDist(pos, d.pt[0], d.pt[1]) <= K.q_tw;
        const on_marked = !d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null and pos.dist(c.posOf(g, d.ent[0])) <= K.q_tw;
        const on_crumb = !on_line and !on_marked and d.u[7] > 0 and blk: {
            for (&g.fields.list) |*fl| if (fl.kind == .ground_zone and fl.shape == .segment and fl.slot == 0 and fl.owner.eql(e) and !(fl.p.x == d.pt[0].x and fl.p.y == d.pt[0].y) and c.Vec2.segDist(pos, fl.p, fl.p2) <= fl.half_width) break :blk true;
            break :blk false;
        };
        d.u[1] = @intFromBool(d.f[1] > 0 and (on_line or on_marked or on_crumb));
        if (d.f[1] <= 0) {
            d.ent[0] = .none;
            d.ent[3] = .none;
            d.u[7] = 0;
            g.fields.clearSlot(g, e, 0);
        }
    } else d.u[1] = 0;
    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        if (if (c.buf(g, e)) |b| !b.has(.spell_shield) else true) popWShield(g, e, d) else if (d.f[2] <= 0) {
            d.f[2] = 0;
            if (c.buf(g, e)) |b| b.remove(.spell_shield);
        }
    }
    c.tickDown(&d.f[3], c.dt);
    if (!d.ent[1].isNone() and d.f[4] > 0) {
        const tu = g.aliveUnit(d.ent[1]);
        if (tu != null and c.posOf(g, d.ent[1]).dist(pos) <= K.e_brk + tu.?.radius) {
            d.f[4] -= c.dt;
            d.f[5] += c.dt;
            while ((d.f[5] >= 0.5 or d.f[4] <= 0) and d.u[5] < 4) {
                if (d.f[5] >= 0.5) d.f[5] -= 0.5;
                d.u[5] += 1;
                g.hit(.{ .src = e, .dst = d.ent[1], .amount = d.f[6] * 0.25, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
            }
            if (d.f[4] <= 0) {
                const tp = c.posOf(g, d.ent[1]);
                _ = c.applyCc(g, e, d.ent[1], .fear, ([5]f32{ 1.25, 1.50, 1.75, 2.00, 2.25 })[c.rankIdx(d.u[3], 5)], 0);
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 120, .a = &def.abilities[2], .src = e } });
            }
        } else d.f[4] = 0;
        if (d.f[4] <= 0) {
            g.fields.clearSlot(g, e, 2);
            d.ent[1] = .none;
            d.f[4] = 0;
        }
    }
    c.tickDown(&d.f[7], c.dt);
    _ = c.recastStep(h, 3);
    if (!d.ent[2].isNone()) {
        if (g.aliveUnit(d.ent[2]) == null or d.f[8] <= 0) finishUltFlight(g, e, d) else {
            d.f[8] -= c.dt;
            const tp = c.posOf(g, d.ent[2]);
            const dist = pos.dist(tp);
            if (dist <= 110) {
                g.hit(.{ .src = e, .dst = d.ent[2], .amount = ([3]f32{ 150, 275, 400 })[c.rankIdx(d.u[4], 3)] + 1.20 * bonusAd(h, c.statsOf(g, e)), .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 220, .a = &def.abilities[3], .src = e } });
                const land = c.kits.clampPos(g, e, g.nav.snap(tp.add(c.dirTo(tp, pos).mul(65))));
                if (c.pos(g, e)) |pc| {
                    pc.p = land;
                    pc.prev = land;
                }
                if (c.atk(g, e)) |at| at.cd = 0;
                finishUltFlight(g, e, d);
            } else if (c.mov(g, e)) |m| {
                m.dash_vel = c.dirTo(pos, tp).mul(K.r_spd);
                m.dash_t = @max(c.dt * 2, dist / K.r_spd);
                m.dash_slot = 3;
            }
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        3 => if (ctx.h.kit.dyn.recast.active() or ctx.dist > ctx.st.range + 200 or ctx.ehp.hp < ctx.ehp.max * 0.85) c.aiTarget(ctx, K.r_ranges[c.rankIdx(@max(@as(u8, 1), ctx.h.rank[3]), 3)]) else false,
        0 => c.aiLead(ctx, ctx.a.range * 0.92, 0.2),
        2 => c.aiTarget(ctx, ctx.a.range),
        1 => c.aiSelf(ctx, ctx.st.range + 220),
        else => false,
    };
}
fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn finishUltFlight(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.ent[2] = .none;
    d.f[8] = 0;
    if (c.mov(g, e)) |m| {
        m.dash_t = 0;
        m.dash_slot = 255;
    }
    if (c.buf(g, e)) |b| b.remove(.unstoppable);
}
fn prep(r: *c.Rig, fx: f32, heal_foe: bool) void {
    r.foeAt(fx, 7000);
    if (heal_foe) c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.fullMp();
}

fn hasField(r: *const c.Rig, kind: c.field.Kind, slot: u8) bool {
    for (r.g.fields.list) |fl| if (fl.kind == kind and fl.slot == slot and fl.owner.eql(r.me)) return true;
    return false;
}
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
const expect = c.std.testing.expect;

test "nocturne P Q W E R" {
    var r = try c.Rig.init(.nocturne);
    defer r.deinit();
    r.maxFoe();
    prep(&r, 6550, false);
    r.run(0.05);
    const extra = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6460, .y = 7100 }, .prev = .{ .x = 6460, .y = 7100 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 600, .max = 600 }, .stats = c.data.Stats{ .hp = 600 } });
    r.tick();
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp = my_hp.max * 0.5;
    const hp_before = my_hp.hp;
    const m_hp0 = r.foeHp(extra);
    const ph = c.hero(r.g, r.me).?;
    try expect(c.kits.empoweredAttack(r.g, r.me));
    r.attack(r.foe);
    while (ph.kit.dyn.f[0] <= 0 and r.g.time <= 10.0) r.tick();
    r.stop();
    try expect(ph.kit.dyn.f[0] > 10.0 and r.foeHp(extra) < m_hp0 and my_hp.hp > hp_before);
    r.g.w.kill(extra);
    r.tick();
    const st_base = c.st(r.g, r.me).?.*;
    const q_hp0 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 6650, .y = 7000 }, 0.10);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.35);
    const st_trail = c.st(r.g, r.me).?.*;
    try expect(r.foeHp(r.foe) < q_hp0 and hasField(&r, .ground_zone, 0) and st_trail.ad >= st_base.ad + 54.0 and st_trail.ms > st_base.ms * 1.35);
    r.foeAt(6720, 7160);
    r.run(0.05);
    try expect(ph.kit.dyn.u[7] >= 1);
    r.meAt(6400, 8000);
    r.run(0.05);
    try expect(c.st(r.g, r.me).?.ad < st_base.ad + 1.0);
    r.meAt(6400, 7000);
    prep(&r, 6550, false);
    r.run(0.05);
    const base_as = c.data.hero(.nocturne).base.as_pct + c.data.hero(.nocturne).per.as_pct * 17.0;
    try expect(c.st(r.g, r.me).?.as_pct >= base_as + 0.49);
    r.cast(1, r.myPos());
    r.tick();
    try expect(r.hasBuff(r.me, .spell_shield) and !c.applyCc(r.g, r.foe, r.me, .stun, 2.0, 0));
    r.run(0.05);
    try expect(!r.hasBuff(r.me, .stun) and c.st(r.g, r.me).?.as_pct >= base_as + 0.99);
    r.fullMp();
    const e_hp0 = r.foeHp(r.foe);
    go(&r, 2, .{ .x = 6550, .y = 7000 }, 0.2);
    const has_e = hasField(&r, .tether, 2);
    r.run(2.0);
    try expect(has_e and r.foeHp(r.foe) < e_hp0 and r.hasBuff(r.foe, .fear) and !hasField(&r, .tether, 2));
    r.run(11.5);
    prep(&r, 6550, false);
    go(&r, 2, .{ .x = 6550, .y = 7000 }, 0.2);
    r.g.teleport(r.foe, .{ .x = 7600, .y = 7000 });
    r.run(2.2);
    try expect(!r.hasBuff(r.foe, .fear));
    prep(&r, 7800, true);
    const r_hp0 = r.foeHp(r.foe);
    go(&r, 3, .{ .x = 7800, .y = 7000 }, 0.1);
    try expect(ph.kit.dyn.recast.active() and r.hasBuff(r.foe, .nearsight));
    go(&r, 3, .{ .x = 7800, .y = 7000 }, 1.0);
    try expect(r.myPos().dist(r.foePos()) <= 150.0 and r.foeHp(r.foe) < r_hp0);
}

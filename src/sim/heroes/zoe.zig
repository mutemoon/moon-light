const c = @import("common.zig");

const K = .{ .tq = @as(u8, 1), .teo = @as(u8, 2), .tef = @as(u8, 3), .tr = @as(u8, 4), .ted = @as(u8, 5), .tet = @as(u8, 78), .tws = @as(u8, 77), .q_rng = @as(f32, 800), .q_hov = @as(f32, 0.85), .w_rng = @as(f32, 575), .w_stag = @as(f32, 0.30), .e_rng = @as(f32, 800), .e_ddur = @as(f32, 1.40), .e_dslow = @as(f32, 0.37), .r_rng = @as(f32, 575), .r_dur = @as(f32, 1.0) };
const passive_base = [4]f32{ 20, 30, 40, 50 };

pub const def: c.data.HeroDef = .{
    .name = "佐杨",
    .title = "暮光星灵",
    .role = "法师 / 刺客",
    .lore = "暮光之灵的化身，以星辰泡泡与空间跃迁捉弄对手，将偷来的法术化为致命杀机。",
    .passive = .{ "爆炸星尘", "施放技能后强化下次普攻，造成额外魔法伤害，对低生命值目标造成更高伤害。" },
    .base = .{ .hp = 630, .mp = 425, .hp_regen = 1.5, .mp_regen = 1.6, .ad = 58, .armor = 21, .mr = 30, .attack_speed = 0.658, .ms = 340, .range = 550 },
    .per = .{ .hp = 106, .mp = 25, .hp_regen = 0.12, .mp_regen = 0.13, .ad = 3.3, .armor = 4.7, .mr = 1.3, .as_pct = 0.025 },
    .projectile_speed = 1800,
    .visual_base = .fiora,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .void_staff, .zhonyas, .liandrys, .riftmaker },
    .abilities = .{
        .{ .name = "非凡之箭", .desc = "投掷可再次施放转向的飞星，造成随飞行总距离提升的魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 8, .cd_per = 1, .mana = 40, .dmg = 50, .dmg_per = 30, .ap = 0.45, .dtype = .magic, .range = K.q_rng, .radius = 55, .speed = 1100, .explode = 110, .windup = 0.2, .recover = 0.1 },
        .{ .name = "窃法魔毯", .desc = "跃迁至目标位置并召唤星灵飞弹攻击附近敌人，同时可拾取战场上的法术碎片。", .kind = .special, .style = .dash_strike, .cd = 20, .cd_per = 2, .mana = 40, .dmg = 60, .dmg_per = 40, .ap = 0.50, .dtype = .magic, .range = K.w_rng, .radius = 200, .windup = 0.1, .recover = 0.1 },
        .{ .name = "气泡陷阱", .desc = "投掷气泡使命中目标陷入困倦并在短时间后昏睡 1.3-2.1 秒（随飞行距离增加），期间施加易碎，受击时削减护盾；未命中则留下陷阱。", .kind = .special, .style = .zone_magic, .cd = 16, .cd_per = 2, .mana = 50, .dmg = 60, .dmg_per = 40, .ap = 0.50, .dtype = .magic, .range = K.e_rng, .radius = 50, .speed = 1150, .cc = .slow, .cc_amt = K.e_dslow, .cc_dur = K.e_ddur, .windup = 0.2, .recover = 0.1 },
        .{ .name = "折返跃迁", .desc = "跃迁至目标位置造成伤害，随后在短时间内返回原位（可再次施放提前返回）。", .kind = .special, .style = .ult_burst, .cd = 22, .cd_per = 4, .mana = 60, .dmg = 70, .dmg_per = 40, .ap = 0.35, .dtype = .magic, .range = K.r_rng, .radius = 200, .windup = 0.12, .recover = 0.1 },
    },
};

fn zoeAb(slot: usize) *const c.data.Ability {
    return &c.data.hero(.zoe).abilities[slot];
}
fn grantEmpower(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).u[0] = 1;
    c.addBuff(g, e, .{ .kind = .empower, .value = 1, .time = 5.0 });
}
fn snapWarp(g: *c.Game, e: c.Entity, dst: c.Vec2, face: ?f32) void {
    if (c.pos(g, e)) |pos| {
        pos.p = dst;
        pos.prev = dst;
        if (face) |ang| pos.face = ang;
    }
    if (c.mov(g, e)) |mv| c.movement.stop(mv);
}
fn findMarker(g: *c.Game, owner: c.Entity, tag: u8, target: ?c.Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag and (target == null or f.target.eql(target.?))) return f;
    return null;
}
fn clearMarkers(g: *c.Game, owner: c.Entity, tag: u8) void {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(owner) and f.tag == tag) {
        f.* = .{};
    };
}
fn countShards(g: *const c.Game, owner: c.Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| if (f.kind == .pickup and f.left > 0 and f.owner.eql(owner) and f.tag == K.tws) {
        n +|= 1;
    };
    return n;
}
fn findActiveProj(g: *c.Game, e: c.Entity, slot: usize) ?struct { e: c.Entity, p: *c.comp.Projectile, pos: *c.comp.Position } {
    const ab = zoeAb(slot);
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.mode == .linear and p.left > 0 and p.ability != null and p.ability.? == ab) return .{ .e = r.e, .p = p, .pos = r.get(.pos) };
    }
    return null;
}
fn reduceShield(g: *c.Game, dst: c.Entity) void {
    const hp = c.hp(g, dst) orelse return;
    if (hp.shield <= 0) return;
    var total: f32 = 0;
    var had = false;
    if (c.buf(g, dst)) |b| for (&b.list) |*x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
        had = true;
        x.value *= 0.50;
        total += x.value;
    };
    hp.shield = if (had) total else hp.shield * 0.50;
}
fn putOnFullCd(g: *const c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const cd = zoeAb(slot).cooldown(h.rank[slot], c.statsOf(g, e));
    h.cd[slot] = cd;
    h.cd_max[slot] = @max(0.1, cd);
}
fn endQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).u[1] = 0;
    c.dyn(h).f[0] = 0;
    clearMarkers(g, e, K.tq);
    putOnFullCd(g, e, h, 0);
}
fn recastQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2) void {
    if (findActiveProj(g, e, 0)) |qp| {
        const total_dist = (if (findMarker(g, e, K.tq, null)) |m| m.p else c.posOf(g, e)).dist(qp.pos.p) + @min(K.q_rng, qp.pos.p.dist(cursor));
        const dir = c.dirTo(qp.pos.p, cursor);
        qp.p.dir = dir;
        qp.pos.face = dir.angle();
        qp.p.left = K.q_rng;
        qp.p.max_range = K.q_rng;
        qp.p.speed = 1350;
        qp.p.dmg *= 1.0 + @min(1.0, total_dist / 1000.0);
        qp.p.vfx_variant = 1;
        g.emit(.{ .area = .{ .p = qp.pos.p, .dir = dir.angle(), .radius = 85, .a = zoeAb(0), .src = e, .variant = 1 } });
    }
    endQ(g, e, h);
    grantEmpower(g, e, h);
}
fn returnFromR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (findMarker(g, e, K.tr, null)) |m| {
        const back = c.kits.clampPos(g, e, g.nav.snap(m.p));
        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 95, .a = zoeAb(3), .src = e, .variant = 1 } });
        snapWarp(g, e, back, null);
        g.emit(.{ .area = .{ .p = back, .dir = 0, .radius = 95, .a = zoeAb(3), .src = e, .variant = 1 } });
        m.* = .{};
    }
    c.dyn(h).u[2] = 0;
    putOnFullCd(g, e, h, 3);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (!sp.is_override) {
        if ((slot == 0 and c.dynConst(h).u[1] == 1) or (slot == 3 and c.dynConst(h).u[2] == 1)) return 0;
        if (slot == 0 or slot == 2) return c.manaLinear(h.rank[slot], if (slot == 0) 40 else 50, 5);
    }
    return c.spellbook.effectiveManaCost(sp);
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot == 0 and c.dynConst(h).u[1] == 1) {
        recastQ(g, e, h, cursor);
        return true;
    }
    if (slot == 3 and c.dynConst(h).u[2] == 1) {
        returnFromR(g, e, h);
        return true;
    }
    return false;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: u8) void {
    grantEmpower(g, e, h);
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    if (c.dynConst(h).u[0] > 0) return true;
    return if (c.buf(g, e)) |b| b.has(.empower) else false;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (!empoweredAttack(g, e, h)) return .{};
    const tier: usize = if (h.level >= 16) 3 else if (h.level >= 11) 2 else if (h.level >= 6) 1 else 0;
    var bonus = passive_base[tier] + 0.25 * c.statsOf(g, e).ap;
    if (c.hp(g, target)) |thp| if (thp.max > 0) {
        bonus *= 1.0 + 0.5 * c.std.math.clamp(1.0 - thp.hp / thp.max, 0.0, 1.0);
    };
    return .{ .magic_bonus = bonus, .hit_style = .bolt_magic };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    if (c.hero(g, e)) |h| c.dyn(h).u[0] = 0;
    if (c.buf(g, e)) |b| b.remove(.empower);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            if (d.u[1] == 1) return recastQ(ctx.g, ctx.e, ctx.h, ctx.cursor);
            const dir = c.dirTo(p, ctx.cursor);
            clearMarkers(ctx.g, ctx.e, K.tq);
            _ = c.spawnZone(ctx.g, ctx.e, p, 0, 2.5, .{ .tag = K.tq, .no_vfx = true });
            d.f[0] = 0;
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .start = p.add(dir.mul(40)), .dir = dir, .speed = 1100, .range = c.std.math.clamp(p.dist(ctx.cursor), 140, K.q_rng), .width = 55, .dtype = .magic, .pierce = false, .explode = 110, .color = c.style.moon, .vfx_slot = 0, .vfx_variant = 0 });
            d.u[1] = 1;
            ctx.h.cd[0] = 0;
        },
        1 => {
            while (d.u[4] > 0) : (d.u[4] -= 1) _ = c.spawnOrbit(ctx.g, ctx.e, ctx.spell.def, d.f[2], .{ .angle = @as(f32, @floatFromInt(3 - d.u[4])) * (2.0 * c.std.math.pi / 3.0), .radius = 90, .orbit_speed = 4.5, .ttl = 3.0, .fly_speed = 1100, .dtype = .magic, .color = c.style.moon, .vfx_slot = 1 });
            const dir = c.dirTo(p, ctx.cursor);
            const dist = @min(K.w_rng, p.dist(ctx.cursor));
            var burst_p = p;
            if (!(if (c.buf(ctx.g, ctx.e)) |b| c.effect.blocksDash(b) else false) and dist > 5) {
                burst_p = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(p.add(dir.mul(dist))));
                snapWarp(ctx.g, ctx.e, burst_p, dir.angle());
                ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = 70, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            }
            ctx.g.emit(.{ .area = .{ .p = burst_p, .dir = dir.angle(), .radius = 95, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            c.addBuff(ctx.g, ctx.e, .{ .kind = .ms, .value = 0.30, .time = 2.5 });
            d.u[4] = 3;
            d.f[1] = 0.25;
            d.f[2] = ctx.dmg / 3.0;
        },
        2 => {
            const dir = c.dirTo(p, ctx.cursor);
            clearMarkers(ctx.g, ctx.e, K.teo);
            if (c.spawnZone(ctx.g, ctx.e, p, 0, 1.5, .{ .dmg = ctx.dmg, .tag = K.teo, .no_vfx = true })) |f| f.p2 = p.add(dir.mul(K.e_rng));
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .start = p.add(dir.mul(40)), .dir = dir, .speed = 1150, .range = K.e_rng, .width = 50, .dtype = .magic, .pierce = false, .color = c.style.moon, .vfx_slot = 2 });
        },
        3 => {
            if (d.u[2] == 1) return returnFromR(ctx.g, ctx.e, ctx.h);
            const dir = c.dirTo(p, ctx.cursor);
            const dst = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(p.add(dir.mul(@min(K.r_rng, p.dist(ctx.cursor))))));
            clearMarkers(ctx.g, ctx.e, K.tr);
            _ = c.spawnZone(ctx.g, ctx.e, p, 115, K.r_dur + 0.15, .{ .slot = 3, .tag = K.tr });
            snapWarp(ctx.g, ctx.e, dst, dir.angle());
            _ = c.circleHit(ctx.g, ctx.e, dst, 200, ctx.spell.def, ctx.dmg, .{}, .{});
            ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = 115, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
            ctx.g.emit(.{ .area = .{ .p = dst, .dir = dir.angle(), .radius = 115, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            d.u[2] = 1;
            ctx.h.cd[3] = 0;
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, _: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability) return;
    if (findMarker(g, src, K.tef, dst)) |fm| if (g.time > fm.p.x + 0.001) {
        reduceShield(g, dst);
        fm.* = .{};
    };
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const lv: f32 = @floatFromInt(if (c.hero(g, killer)) |h| h.level else 1);
    if (g.fields.spawnPickup(killer, c.teamOf(g, killer), c.posOf(g, victim), 90, 20.0, 40 + 6 * lv, 1, 0.4, K.tws)) |idx| g.fields.list[idx].slot = 1;
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[0..3].* = .{ 0, 0, 0 };
    d.u[4..6].* = .{ 0, 0 };
    d.f[0..2].* = .{ 0, 0 };
    for ([3]u8{ K.tq, K.teo, K.tr }) |tg| clearMarkers(g, e, tg);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (g.aliveUnit(e) == null) return;
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    const p = c.posOf(g, e);
    if (h.cast.slot < 4) {
        if (d.u[5] != h.cast.slot + 1) {
            d.u[5] = h.cast.slot + 1;
            const dir = c.dirTo(p, h.cast.at);
            const dur = @max(h.cast.t + c.dt, 0.08);
            if (h.cast.slot == 2) {
                g.fx(p, .{ .kind = .telegraph_rect, .dur = dur, .radius = K.e_rng, .width = 50, .dir = dir.angle(), .to = p.add(dir.mul(K.e_rng)), .team = team, .color = zoeAb(2).color });
            } else if (h.cast.slot == 3) {
                g.fx(c.kits.clampPos(g, e, g.nav.snap(p.add(dir.mul(@min(K.r_rng, p.dist(h.cast.at)))))), .{ .kind = .telegraph_ring, .dur = dur, .radius = 115, .team = team, .color = zoeAb(3).color });
            }
        }
    } else d.u[5] = 0;
    if (c.buf(g, e)) |b| if (!b.has(.empower)) {
        d.u[0] = 0;
    };
    if (d.u[1] == 1) {
        if (findActiveProj(g, e, 0)) |qp| {
            h.cd[0] = 0;
            if (qp.p.vfx_variant == 0) {
                if (qp.p.speed > 0 and qp.p.left <= 30) {
                    qp.p.speed = 0;
                    qp.p.left = 200;
                    d.f[0] = K.q_hov;
                    g.emit(.{ .area = .{ .p = qp.pos.p, .dir = 0, .radius = 85, .a = zoeAb(0), .src = e, .variant = 2 } });
                } else if (qp.p.speed == 0) {
                    d.f[0] -= c.dt;
                    if (d.f[0] <= 0) g.w.kill(qp.e);
                }
            }
        } else endQ(g, e, h);
    }
    if (d.u[4] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            _ = c.spawnOrbit(g, e, zoeAb(1), d.f[2], .{ .angle = @as(f32, @floatFromInt(3 - d.u[4])) * (2.0 * c.std.math.pi / 3.0) + g.time * 4.5, .radius = 90, .orbit_speed = 4.5, .ttl = 3.0, .fly_speed = 1100, .dtype = .magic, .color = c.style.moon, .vfx_slot = 1 });
            d.u[4] -= 1;
            d.f[1] = if (d.u[4] > 0) K.w_stag else 0;
        }
    }
    var eq = g.w.query(&.{ .unit, .pos, .buffs });
    while (eq.next()) |er| {
        const eu = er.get(.unit);
        if (!eu.alive or eu.kind.structure() or eu.team == team) continue;
        for (&er.get(.buffs).list) |*bx| if (bx.kind == .slow and bx.time > 0 and bx.src.eql(e) and @abs(bx.value - K.e_dslow) < 0.005) {
            if (findMarker(g, e, K.ted, er.e) == null) {
                bx.dur = bx.time;
                var sleep_dur: f32 = 1.3;
                if (findMarker(g, e, K.teo, null)) |em| {
                    em.arm_t = 1;
                    sleep_dur = 1.3 + 0.8 * (@min(K.e_rng, em.p.dist(er.get(.pos).p)) / K.e_rng);
                }
                if (c.spawnZone(g, e, .{ .x = g.time, .y = 0 }, 0, 5.0, .{ .tag = K.ted, .arm_t = sleep_dur, .no_vfx = true })) |f| {
                    f.target = er.e;
                    f.tick_acc = bx.time;
                }
                g.emit(.{ .area = .{ .p = er.get(.pos).p, .dir = 0, .radius = 135, .a = zoeAb(2), .src = e, .variant = 1 } });
            }
            break;
        };
    }
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.tag == K.ted) {
        if (g.aliveUnit(f.target) == null) {
            f.* = .{};
        } else {
            f.tick_acc -= c.dt;
            if (f.tick_acc <= 0) {
                const dst = f.target;
                const sleep_dur = f.arm_t;
                f.* = .{};
                _ = c.applyCc(g, e, dst, .stun, sleep_dur, 0);
                if (findMarker(g, e, K.tef, dst) == null) if (c.spawnZone(g, e, .{ .x = g.time, .y = 0 }, 0, 4.0, .{ .tag = K.tef, .no_vfx = true })) |ff| {
                    ff.target = dst;
                };
                g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 120, .a = zoeAb(2), .src = e, .variant = 2 } });
            }
        }
    };
    if (findMarker(g, e, K.teo, null)) |em| {
        if (findActiveProj(g, e, 2)) |ep| em.p2 = ep.pos.p else {
            if (em.arm_t == 0) {
                const snap_p = g.nav.snap(em.p2);
                _ = c.spawnTrap(g, e, snap_p, 200, .{ .arm_t = 0.20, .dur = 4.0, .dmg = em.dmg, .cc = .slow, .cc_dur = K.e_ddur, .cc_amt = K.e_dslow, .tag = K.tet, .slot = 2 });
                g.emit(.{ .area = .{ .p = snap_p, .dir = 0, .radius = 200, .a = zoeAb(2), .src = e, .variant = 0 } });
            }
            em.* = .{};
        }
    }
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.tag == K.tef) {
        if (c.hp(g, f.target)) |thp| {
            if (thp.last_hit > f.p.x + 0.001) {
                reduceShield(g, f.target);
                f.* = .{};
            }
        } else f.* = .{};
    };
    if (d.u[2] == 1) {
        if (findMarker(g, e, K.tr, null)) |rm| {
            if (rm.left <= 0.15) returnFromR(g, e, h) else h.cd[3] = 0;
        } else {
            d.u[2] = 0;
            putOnFullCd(g, e, h, 3);
        }
    }
    if (d.u[3] > 0) d.u[3] -= 1;
    if (d.u[3] == 0 and countShards(g, e) < 2) for (g.heroes[1 - team]) |fe| {
        if (g.aliveUnit(fe) == null) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(p) > 1200) continue;
        if (c.hero(g, fe)) |fh| if (fh.blink_cd > 175 or fh.cast.slot < 4) {
            const lv: f32 = @floatFromInt(h.level);
            if (g.fields.spawnPickup(e, team, fp, 90, 20.0, 40 + 6 * lv, 1, 0.4, K.tws)) |idx| g.fields.list[idx].slot = 1;
            d.u[3] = 180;
            break;
        };
    };
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot == 0 and c.dyn(ctx.h).u[1] == 1) return ctx.cast(ctx.tp.add(ctx.vel.mul(0.2)));
    if (ctx.slot == 3 and c.dyn(ctx.h).u[2] == 1) return false;
    return c.standardAiCombo(ctx);
}

const t = c.std.testing;
fn rigZoe(foe_x: f32) !c.Rig {
    var r = try c.Rig.init(.zoe);
    r.fullMp();
    r.foeAt(foe_x, 7000);
    return r;
}
fn goZoe(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "zoe passive empowers basic attack and deals extra damage to low hp target" {
    var r = try rigZoe(6750);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    goZoe(&r, 1, .{ .x = 6500, .y = 7000 }, 0.35);
    try t.expect(empoweredAttack(r.g, r.me, c.hero(r.g, r.me).?));
    const hp_before_aa = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.6);
    try t.expect(r.foeHp(r.foe) < hp_before_aa and r.foeHp(r.foe) < hp0 and !empoweredAttack(r.g, r.me, c.hero(r.g, r.me).?));
}
test "zoe q redirects on second cast and hits enemy" {
    var r = try rigZoe(6700);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    goZoe(&r, 0, .{ .x = 6000, .y = 7000 }, 0.35);
    try t.expectEqual(@as(u8, 1), c.dynConst(c.hero(r.g, r.me).?).u[1]);
    goZoe(&r, 0, .{ .x = 6700, .y = 7000 }, 1.0);
    try t.expect(r.foeHp(r.foe) < hp0);
}
test "zoe e applies drowsy slow then sleeps based on distance and fragile reduces shield on hit" {
    var r = try rigZoe(6950);
    defer r.deinit();
    c.shieldUnit(r.g, r.foe, 400, 6.0);
    goZoe(&r, 2, .{ .x = 6950, .y = 7000 }, 0.8);
    try t.expect(r.hasBuff(r.foe, .slow) and !r.hasBuff(r.foe, .stun));
    r.run(1.5);
    try t.expect(r.hasBuff(r.foe, .stun));
    const shield_before = c.hp(r.g, r.foe).?.shield;
    try t.expect(shield_before > 0);
    goZoe(&r, 0, .{ .x = 6950, .y = 7000 }, 0.8);
    try t.expect(c.hp(r.g, r.foe).?.shield < shield_before * 0.6);
}
test "zoe r warps forward, spawns twin portals, deals damage, and returns to origin" {
    var r = try rigZoe(6850);
    defer r.deinit();
    const origin = r.myPos();
    const hp0 = r.foeHp(r.foe);
    goZoe(&r, 3, .{ .x = 6850, .y = 7000 }, 0.3);
    try t.expect(r.myPos().dist(origin) > 300 and r.foeHp(r.foe) < hp0);
    r.run(1.2);
    try t.expect(r.myPos().dist(origin) < 50);
}

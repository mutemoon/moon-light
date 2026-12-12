const c = @import("common.zig");

const K = .{ .shroud_r = @as(f32, 350.0), .e_mark = @as(f32, 21.0) };

pub const def: c.data.HeroDef = .{
    .name = "阿卡丽",
    .title = "离群之刺",
    .role = "刺客",
    .lore = "叛出均衡教派与暗影之拳称号，阿卡丽孤身一人隐匿于世，立誓成为她的人民所需要的致命武器。",
    .passive = .{ "刺客印记", "技能对敌方英雄造成伤害时会在其周围生成500半径的圆环。离开圆环可获得移速加成，并强化下一次基础攻击，获得125额外攻击距离、额外魔法伤害与能量回复。" },
    .base = .{ .hp = 600, .mp = 200, .hp_regen = 9.0, .mp_regen = 0, .ad = 62, .armor = 23, .mr = 37, .attack_speed = 0.625, .ms = 345, .range = 125 },
    .per = .{ .hp = 119, .mp = 0, .hp_regen = 0.9, .mp_regen = 0, .ad = 3.3, .armor = 4.7, .mr = 2.05, .as_pct = 0.032 },
    .projectile_speed = 0,
    .resource = .energy,
    .abilities = .{
        .{ .name = "我流奥义！五连标", .desc = "向前方扇形投掷五枚苦无，造成魔法伤害，并使边缘命中的敌人减速50%。", .kind = .special, .style = .arc_slash, .cd = 1.0, .mana = 110, .dmg = 45, .dmg_per = 25, .ad = 0.65, .ap = 0.60, .dtype = .magic, .range = 500, .radius = 0.35, .windup = 0.22, .recover = 0.10 },
        .{ .name = "我流奥义！霞阵", .desc = "落下烟雾弹，回复80能量，扩展100点能量上限，获得衰减移速，并在不攻击或施法时进入潜行状态。", .kind = .special, .style = .wall_field, .cd = 20, .cd_per = 1, .mana = 0, .range = 250, .radius = 350, .windup = 0.0, .recover = 0.0 },
        .{ .name = "我流奥义！隼舞", .desc = "后空翻并投掷手裏剑，标记命中的第一个敌人。再次施放可突进至被标记的敌人身旁并造成大量魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 16, .cd_per = 1.5, .mana = 30, .dmg = 21, .dmg_per = 21, .ad = 0.30, .ap = 0.33, .dtype = .magic, .range = 825, .radius = 50, .speed = 1800, .windup = 0.22, .recover = 0.05 },
        .{ .name = "无暇之契", .desc = "跃过敌方英雄并造成魔法伤害，开启2.5秒内的再次施放，可穿过敌人并根据已损失生命值造成斩杀伤害。", .kind = .special, .style = .dash_strike, .cd = 120, .cd_per = 30, .mana = 0, .dmg = 110, .dmg_per = 110, .ap = 0.30, .dtype = .magic, .range = 675, .radius = 120, .speed = 1800, .windup = 0.05, .recover = 0.05 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .zhonyas, .rabadons, .void_staff },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn setCd(h: *c.comp.Hero, slot: u8, cd: f32) void {
    h.cd[slot] = cd;
    h.cd_max[slot] = cd;
}
fn markE(g: *c.Game, src: c.Entity, dst: c.Entity, dur: f32) void {
    if (c.buf(g, dst)) |bf| {
        var changed = false;
        for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - K.e_mark) < 0.02) {
            bx.* = .{};
            changed = true;
        };
        if (changed) bf.settle();
    }
    if (dur > 0) c.addBuff(g, dst, .{ .kind = .stats, .value = K.e_mark, .time = dur, .src = src });
}
fn clearEMark(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    if (!d.ent[0].isNone()) markE(g, e, d.ent[0], 0);
    d.ent[0] = .none;
    d.f[4] = 0;
    d.u[4] = 0;
}
fn findR1Target(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const p = c.posOf(g, e);
    const u = c.unit(g, e) orelse return .none;
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - u.team]) |he| {
        if (!g.aimable(he, u.team) or c.kits.realmIsolated(g, e, he)) continue;
        const hp_pos = c.posOf(g, he);
        const dist = hp_pos.dist(p);
        if (dist > 675.0) continue;
        const score = if (cursor) |cur| hp_pos.dist(cur) else dist;
        if (score < best_score) {
            best_score = score;
            best = he;
        }
    }
    return best;
}
fn prepRecast(g: *c.Game, e: c.Entity, u: *c.comp.Unit, slot: u8, p: c.Vec2, ang: f32, a: *const c.data.Ability) void {
    u.reveal = 1.2;
    u.stealth = .none;
    c.pos(g, e).?.face = ang;
    g.emit(.{ .cast = .{ .src = e, .slot = slot, .p = p, .dir = ang, .a = a } });
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    return switch (slot) {
        0 => c.manaLinear(h.rank[0], 110.0, -10.0),
        2 => 30.0,
        else => 0,
    };
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[3] > 0) s.mp += 100.0;
    if (d.f[2] > 0) s.ms *= 1.0 + @as(f32, if (h.level >= 16) 0.60 else if (h.level >= 11) 0.50 else if (h.level >= 6) 0.40 else 0.30);
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).u[1] == 1) 125.0 else 0;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const u = c.unit(g, e) orelse return false;
    return u.alive and c.dynConst(h).u[1] == 1;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[1] == 0) return .{};
    if (c.unit(g, target)) |tu| if (tu.kind.structure()) return .{};
    d.u[1] = 0;
    d.f[1] = 0;
    const st = c.st(g, e).?.*;
    h.mp = @min(st.mp, h.mp + 20.0);
    return .{ .magic_bonus = c.effect.levelLerp(h.level, 35.0, 212.0) + 0.60 * bonusAd(h, st) + 0.55 * st.ap, .hit_style = .arc_slash };
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot != 3 or c.dynConst(h).recast.active() or !findR1Target(g, e, cursor).isNone();
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const p = c.posOf(g, e);
    const u = c.unit(g, e).?;
    const b = c.buf(g, e).?;
    if (d.u[0] == 1) {
        d.f[0] -= c.dt;
        const left_ring = d.f[0] > 0 and p.dist(d.pt[0]) >= 500.0;
        if (d.f[0] <= 0 or left_ring) {
            d.u[0] = 0;
            d.f[0] = 0;
            g.fields.clearSlot(g, e, 0);
            if (left_ring) {
                d.u[1] = 1;
                d.f[1..3].* = .{ 4.0, 2.0 };
            }
        }
    }
    if (d.u[1] == 1 and c.tickWindow(&d.f[1])) d.u[1] = 0;
    c.tickDown(&d.f[2], c.dt);
    if (d.f[3] > 0) {
        d.f[3] = @max(0.0, d.f[3] - c.dt);
        for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.slot == 1) {
            const elapsed = @max(0.0, f.dur - f.left);
            f.radius = if (elapsed < 0.32) 65.0 + (K.shroud_r - 65.0) * (elapsed / 0.32) else if (f.left < 0.30) 120.0 + (K.shroud_r - 120.0) * @max(0.0, f.left / 0.30) else K.shroud_r;
        };
        u.stealth = if (d.f[3] > 0 and p.dist(d.pt[1]) <= K.shroud_r and u.reveal <= 0 and h.cast.slot >= 4 and c.atk(g, e).?.windup <= 0) .invisible else .none;
    } else if (u.stealth == .invisible) u.stealth = .none;
    if (d.u[2] == 1) {
        d.f[5] -= c.dt;
        var idx = g.events.items.len;
        while (idx > 0) {
            idx -= 1;
            const ev = g.events.items[idx];
            if (ev != .damage or !ev.damage.src.eql(e) or ev.damage.style != .bolt_magic) continue;
            if (g.aliveUnit(ev.damage.dst) != null) {
                d.ent[0] = ev.damage.dst;
                d.f[4] = 3.0;
                d.u[4] = 1;
                markE(g, e, ev.damage.dst, 3.0);
                h.cd[2] = 0;
            }
            d.u[2] = 0;
            d.f[5] = 0;
            break;
        }
        if (d.f[5] <= 0) d.u[2] = 0;
    }
    if (!d.ent[0].isNone()) {
        d.f[4] -= c.dt;
        if (d.f[4] <= 0 or g.aliveUnit(d.ent[0]) == null) {
            clearEMark(g, e, d);
            setCd(h, 2, d.f[6]);
        }
    }
    if (d.u[3] == 1) {
        const tgt = d.ent[2];
        const tp = if (g.aliveUnit(tgt) != null and !c.effect.blocksDash(b)) c.posOf(g, tgt) else null;
        const m = c.mov(g, e).?;
        if (tp == null or p.dist(tp.?) <= 115.0) {
            d.u[3] = 0;
            d.ent[2] = .none;
            if (tp) |hit_p| {
                c.movement.stop(m);
                m.dash_t = 0;
                const st = c.st(g, e).?.*;
                const a = c.abilityOf(h, 2);
                g.hit(.{ .src = e, .dst = tgt, .amount = c.manaLinear(h.rank[2], 49.0, 49.0) + 0.70 * st.ad + 0.77 * st.ap, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
                g.emit(.{ .area = .{ .p = hit_p, .dir = c.dirTo(p, hit_p).angle(), .radius = 150.0, .a = a, .src = e, .variant = 4 } });
            }
        } else {
            m.dash_t = @max(p.dist(tp.?) / 2200.0, c.dt);
            m.dash_vel = tp.?.sub(p).norm().mul(2200.0);
        }
    }
    if (c.tickWindow(&d.f[7])) g.emit(.{ .area = .{ .p = d.pt[2], .dir = c.dirTo(p, d.pt[2]).angle(), .radius = 160.0, .a = c.abilityOf(h, 3), .src = e, .variant = 1 } });
    if (d.recast.tick(c.dt)) |cd| setCd(h, 3, cd);
    d.u[5] = @intFromBool(d.recast.active());
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    const b = c.buf(g, e).?;
    const m = c.mov(g, e).?;
    const u = c.unit(g, e).?;
    if (c.effect.blocksCast(b) or c.effect.blocksDash(b) or h.cast_lock > 0 or m.dash_t > 0) return false;
    if (slot == 2 and !d.ent[0].isNone() and d.f[4] > 0) {
        const tgt = d.ent[0];
        clearEMark(g, e, d);
        if (g.aliveUnit(tgt) == null) return false;
        setCd(h, 2, d.f[6]);
        const p = c.posOf(g, e);
        const tp = c.posOf(g, tgt);
        const a = c.abilityOf(h, 2);
        const ang = c.dirTo(p, tp).angle();
        prepRecast(g, e, u, 2, p, ang, a);
        g.emit(.{ .area = .{ .p = tp, .dir = ang, .radius = 150.0, .a = a, .src = e, .variant = 2 } });
        g.emit(.{ .area = .{ .p = p, .dir = ang, .radius = 150.0, .a = a, .src = e, .variant = 3 } });
        d.u[3] = 1;
        d.ent[2] = tgt;
        c.movement.dashTo(m, p, tp, 2200.0, 255);
        return true;
    }
    if (slot == 3 and d.recast.active()) {
        setCd(h, 3, d.recast.full_cd);
        d.recast.reset();
        d.u[5] = 0;
        const start = c.posOf(g, e);
        const dir = c.dirTo(start, cursor);
        const a = c.abilityOf(h, 3);
        prepRecast(g, e, u, 3, start, dir.angle(), a);
        _ = c.dashHit(g, e, start.add(dir.mul(750.0)), 750.0, 2400.0, 0, a, 0, .{}, .cross_if_landable);
        if (m.dash_t > 0) {
            const end_pos = start.add(m.dash_vel.mul(m.dash_t));
            const delta = end_pos.sub(start);
            g.emit(.{ .area = .{ .p = start, .dir = delta.angle(), .radius = delta.len(), .a = a, .src = e, .variant = 2 } });
            g.emit(.{ .area = .{ .p = end_pos, .dir = delta.angle(), .radius = 200.0, .a = a, .src = e, .variant = 3 } });
            const st = c.st(g, e).?.*;
            const r2_base = c.manaLinear(h.rank[3], 70.0, 70.0);
            for (c.effect.queryRect(g, e, u.team, start, delta.angle(), delta.len(), 130.0, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                const dhp = c.hp(g, dst) orelse continue;
                g.hit(.{ .src = e, .dst = dst, .amount = r2_base * (1.0 + 2.0 * c.std.math.clamp((dhp.max - dhp.hp) / @max(1.0, dhp.max) / 0.70, 0.0, 1.0)) + 0.30 * st.ap, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style, .variant = 2 });
            }
        }
        return true;
    }
    return false;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const a = ctx.spell.def;
    const dir = c.dirTo(p, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            const base_ang = dir.angle();
            ctx.g.emit(.{ .area = .{ .p = p, .dir = base_ang, .radius = a.range, .a = a, .src = ctx.e } });
            for (0..5) |ki| {
                const k_dir = c.Vec2.fromAngle(base_ang + (@as(f32, @floatFromInt(ki)) - 2.0) * 0.175);
                _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, a, 0, .{ .start = p.add(k_dir.mul(u.radius + 10.0)), .dir = k_dir, .speed = 3400.0, .range = a.range - 20.0, .width = 24.0, .flags = .{}, .pierce = true, .color = c.style.moon, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 0 });
            }
            for (c.effect.queryCone(ctx.g, ctx.e, u.team, p, base_ang, a.range, a.radius, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(ctx.g, ctx.e, dst)) continue;
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
                if (c.posOf(ctx.g, dst).dist(p) >= a.range * 0.70) _ = c.applyCc(ctx.g, ctx.e, dst, .slow, 0.5, 0.50);
            }
        },
        1 => {
            const center = p.add(dir.mul(@min(ctx.cursor.sub(p).len(), a.range)));
            const dur = c.manaLinear(ctx.spell.rank, 5.0, 0.5);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, center, 65.0, dur, .{ .slot = 1 });
            ctx.g.emit(.{ .area = .{ .p = center, .dir = dir.angle(), .radius = K.shroud_r, .a = a, .src = ctx.e } });
            d.pt[1] = center;
            d.f[3] = dur;
            if (c.st(ctx.g, ctx.e)) |st| st.mp += 100.0;
            ctx.h.mp = @min(ctx.stats.mp + 100.0, ctx.h.mp + 80.0);
            c.addMs(ctx.g, ctx.e, c.manaLinear(ctx.spell.rank, 0.30, 0.05), 2.0, true);
            u.reveal = 0;
            u.stealth = .invisible;
        },
        2 => {
            d.f[6] = ctx.h.cd[2];
            ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = 150.0, .a = a, .src = ctx.e, .variant = 1 } });
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = p.sub(dir.mul(400.0)), .range = 350.0, .speed = 1100.0, .wall_mode = .cross_if_landable });
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, a.speed, a.range, a.radius, false);
            d.u[2] = 1;
            d.f[5] = 0.50;
        },
        3 => {
            const tgt = findR1Target(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(ctx.g, tgt);
            const r_dir = c.dirTo(p, tp);
            const dist_to_tgt = p.dist(tp);
            const dash_dist = dist_to_tgt + 220.0;
            _ = c.dashHit(ctx.g, ctx.e, p.add(r_dir.mul(dash_dist)), dash_dist, a.speed, 110.0, a, ctx.dmg + 0.50 * bonusAd(ctx.h, ctx.stats), .{}, .cross_if_landable);
            const hit_t = dist_to_tgt / @max(a.speed, 1.0);
            if (hit_t <= c.dt) ctx.g.emit(.{ .area = .{ .p = tp, .dir = r_dir.angle(), .radius = 160.0, .a = a, .src = ctx.e, .variant = 1 } }) else {
                d.pt[2] = tp;
                d.f[7] = hit_t;
            }
            d.recast.arm(ctx.h.cd[3], 2.5, 2);
            d.u[5] = 1;
            ctx.h.cd[3] = 0;
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or dealt <= 0 or tu.kind != .hero) return;
    const d = c.dyn(h);
    const ring_p = c.posOf(g, dst);
    d.u[0] = 1;
    d.pt[0] = ring_p;
    d.f[0] = 4.0;
    g.fields.clearSlot(g, src, 0);
    _ = c.spawnZone(g, src, ring_p, 500.0, 4.0, .{ .slot = 0 });
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    if (ctx.slot == 1) return ctx.dist <= 500.0 and (ctx.h.mp < 90.0 or c.hp(ctx.g, ctx.e).?.hp < c.hp(ctx.g, ctx.e).?.max * 0.7) and ctx.cast(ctx.tp);
    if (ctx.slot == 2 and !d.ent[0].isNone() and d.f[4] > 0) return ctx.cast(c.posOf(ctx.g, d.ent[0]));
    if (ctx.slot == 3 and d.recast.active()) return c.aiTarget(ctx, 750.0);
    return c.standardAiCombo(ctx);
}

fn castDmg(r: *c.Rig, hp: *const c.comp.Health, slot: u8, at: c.Vec2, sec: f32) !void {
    const prev = hp.hp;
    r.cast(slot, at);
    r.run(sec);
    try c.std.testing.expect(hp.hp < prev);
}

test "akali passive mark, Q tip slow, W shroud stealth+energy, E1/E2 flip, and R1/R2 execute" {
    var r = try c.Rig.init(.akali);
    defer r.deinit();
    const t = c.std.testing;
    r.maxFoe();
    r.foeAt(6820, 7000);
    const hp_comp = c.hp(r.g, r.foe).?;
    const h = c.hero(r.g, r.me).?;
    try castDmg(&r, hp_comp, 0, r.foePos(), 0.3);
    try t.expect(c.dynConst(h).u[0] == 1 and r.hasBuff(r.foe, .slow));
    r.meAt(6200, 7000);
    try t.expect(c.dynConst(h).u[1] == 1 and empoweredAttack(r.g, r.me, h) and extraRange(h) == 125.0);
    r.meAt(6650, 7000);
    const prev = hp_comp.hp;
    r.attack(r.foe);
    r.run(0.6);
    try t.expect(hp_comp.hp < prev and c.dynConst(h).u[1] == 0);
    h.mp = 50;
    r.cast(1, r.myPos());
    r.tick();
    try t.expect(h.mp >= 130.0 and c.st(r.g, r.me).?.mp >= 299.0 and c.unit(r.g, r.me).?.stealth == .invisible);
    r.run(0.35);
    var w_expanded = false;
    for (r.g.fields.list) |f| w_expanded = w_expanded or (f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == 1 and f.radius >= K.shroud_r - 1.0);
    try t.expect(w_expanded);
    r.foeAt(7100, 7000);
    r.cast(2, r.foePos());
    r.run(0.6);
    try t.expect(!c.dynConst(h).ent[0].isNone() and c.dynConst(h).u[4] == 1);
    for ([_]struct { fx: f32, slot: u8, sec: f32, mark_u: u8, recast: bool }{
        .{ .fx = 0, .slot = 2, .sec = 0.6, .mark_u = 0, .recast = false },
        .{ .fx = 300, .slot = 3, .sec = 0.4, .mark_u = 1, .recast = true },
        .{ .fx = 0, .slot = 3, .sec = 0.4, .mark_u = 0, .recast = false },
    }) |step| {
        if (step.fx != 0) r.foeAt(r.myPos().x + step.fx, r.myPos().y);
        try castDmg(&r, hp_comp, step.slot, r.foePos(), step.sec);
        try t.expect(c.dynConst(h).recast.active() == step.recast and c.dynConst(h).u[if (step.slot == 2) @as(usize, 4) else 5] == step.mark_u);
    }
}

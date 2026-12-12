const c = @import("common.zig");

const K = .{ .fc = @as(usize, 0), .fee = @as(usize, 1), .fro = @as(usize, 2), .fsm = @as(usize, 3), .fpx = @as(usize, 4), .fpy = @as(usize, 5), .fqw = @as(usize, 6), .fqd = @as(usize, 7), .fqb = @as(usize, 8), .fwt = @as(usize, 9), .fwa = @as(usize, 10), .fwd = @as(usize, 11), .upi = @as(usize, 0), .uqp = @as(usize, 1), .uqw = @as(usize, 2), .uqv = @as(usize, 3), .uws = @as(usize, 4), .uwr = @as(usize, 5), .as_cap = @as(f32, 1.50), .as_ad = @as(f32, 70.0), .ov_dur = @as(f32, 6.0), .ov_cap = @as(u8, 20), .wl_del = @as(f32, 0.70), .wl_len = @as(f32, 1500.0), .wl_hw = @as(f32, 110.0), .wb_step = @as(f32, 20.0), .ev_max = @as(f32, 1200.0) };

pub const def: c.data.HeroDef = .{
    .name = "泽丽",
    .title = "祖安花火",
    .role = "射手",
    .lore = "一个来自祖安底层、性格倔强的活力少女，通过定制步枪引导她那不稳定的雷电魔法。",
    .passive = .{ "电能共振", "移动和施放技能会积累充能。满充能时，泽丽的下次普攻造成额外魔法伤害和目标最大生命值伤害并减速。获得护盾时可获得额外移速。" },
    .base = .{ .hp = 600, .mp = 250, .hp_regen = 3.25, .mp_regen = 6.0, .ad = 56, .armor = 24, .mr = 30, .attack_speed = 0.658, .ms = 330, .range = 500 },
    .per = .{ .hp = 110, .mp = 45, .hp_regen = 0.7, .mp_regen = 0.8, .ad = 2.0, .armor = 4.2, .mr = 1.3, .as_pct = 0.025 },
    .projectile_speed = 1800,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .trinity_force, .infinity_edge, .bloodthirster },
    .abilities = .{
        .{ .name = "电能迸射", .desc = "向前发射7发物理子弹；冷却随攻速缩减，超过1.50的溢出攻速会转化为额外攻击力。", .kind = .special, .style = .bolt_phys, .cd = 1.2, .mana = 0, .dmg = 15, .dmg_per = 2, .ad = 1.04, .dtype = .physical, .range = 750, .radius = 28, .speed = 2600, .windup = 0.05, .recover = 0.05 },
        .{ .name = "超激电磁炮", .desc = "发射一束电流，对首个命中的敌人造成减速与伤害；若命中地形则会扩散为超远距离的广域激光。", .kind = .special, .style = .bolt_magic, .cd = 12, .cd_per = 1, .mana = 50, .dmg = 30, .dmg_per = 40, .ad = 1.20, .ap = 0.25, .dtype = .magic, .range = 1200, .radius = 45, .speed = 2200, .cc = .slow, .cc_amt = 0.40, .cc_dur = 2.0, .windup = 0.42, .recover = 0.15 },
        .{ .name = "火花冲刺", .desc = "向前突进并翻越薄墙，强化电能迸射5秒使其附带穿透闪电。攻击和电能迸射可缩短火花冲刺的冷却。", .kind = .special, .style = .dash_strike, .cd = 22, .cd_per = 1, .mana = 90, .range = 325, .speed = 1150, .windup = 0.0, .recover = 0.05 },
        .{ .name = "雷霆万钧", .desc = "释放电流新星，击中英雄时获得超载层数，提供叠加移速、攻速以及普攻附带连锁闪电。", .kind = .special, .style = .ult_burst, .cd = 80, .cd_per = 5, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 1.10, .dtype = .magic, .radius = 825, .windup = 0.25, .recover = 0.15 },
    },
};

fn emitArc(g: *c.Game, from: c.Vec2, to: c.Vec2, dur: f32, rad: f32, up: f32, inner: f32, col: [3]f32) void {
    g.fx(from, .{ .kind = .arc_bolt, .dur = dur, .radius = rad, .up = up, .inner = inner, .to = to, .color = col });
}
fn wallProbe(g: *const c.Game, origin: c.Vec2, dir: c.Vec2, start_d: f32, max_d: f32, step: f32, want_walk: bool) ?struct { d: f32, pt: c.Vec2 } {
    var d_p = start_d;
    while (d_p <= max_d) : (d_p += step) {
        const pt = origin.add(dir.mul(d_p));
        if (g.nav.walkable(pt) == want_walk) return .{ .d = d_p, .pt = pt };
    }
    return null;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        1 => c.manaLinear(h.rank[1], 50, 10),
        2 => 90.0 - 5.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)),
        3 => 100.0,
        else => 0,
    };
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[K.fro] > 0) {
        s.as_pct += 0.30 + 0.025 * @as(f32, @floatFromInt(d.stacks.count));
        s.ms *= 1.10 + 0.015 * @as(f32, @floatFromInt(d.stacks.count));
    }
    if (d.f[K.fsm] > 0) s.ms *= 1.10;
    if (s.attack_speed > 0) {
        const total_as = s.attack_speed * (1.0 + s.as_pct);
        if (total_as > K.as_cap) {
            s.ad += (total_as - K.as_cap) * K.as_ad;
            s.as_pct = (K.as_cap / s.attack_speed) - 1.0;
        }
    }
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const u = c.unit(g, e) orelse return false;
    return u.alive and c.dynConst(h).f[K.fc] >= 100.0;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    d.f[K.fc] = @min(100.0, d.f[K.fc] + 10.0);
    if (slot == 0) {
        h.cd[0] = c.st(g, e).?.attackPeriod();
        h.cd_max[0] = h.cd[0];
    }
}
fn startWallLaserTelegraph(g: *c.Game, e: c.Entity, h: *c.comp.Hero, d: *c.kits.DynState) void {
    const w_ang = d.f[K.fwa];
    const to = d.pt[0].add(c.Vec2.fromAngle(w_ang).mul(K.wl_len));
    const team = c.teamOf(g, e);
    d.u[K.uws] = 2;
    d.f[K.fwt] = K.wl_del;
    d.ent[0] = .none;
    g.fx(d.pt[0], .{ .kind = .telegraph_rect, .dur = K.wl_del, .radius = K.wl_len, .width = K.wl_hw, .dir = w_ang, .to = to, .team = team, .color = c.style.vfx_pal.aqua });
    g.fx(d.pt[0], .{ .kind = .telegraph_laser, .dur = K.wl_del, .radius = K.wl_len, .width = 0, .dir = w_ang, .to = to, .team = team, .color = c.style.gold, .up = 1.0 });
    g.emit(.{ .area = .{ .p = d.pt[0], .dir = w_ang, .radius = 150.0, .a = &c.data.hero(h.kind).abilities[1], .src = e, .variant = 1 } });
}
fn spawnQBolts(g: *c.Game, e: c.Entity, u: *const c.comp.Unit, d: *const c.kits.DynState, q_def: *const c.data.Ability, dir: c.Vec2, count: usize, start_idx: usize) void {
    const p = c.posOf(g, e);
    const perp = c.Vec2.init(-dir.y, dir.x);
    const lat_offs = [7]f32{ 0.0, -16.0, 16.0, -11.0, 11.0, -6.0, 6.0 };
    const pierce = d.f[K.fee] > 0;
    const base_speed: f32 = if (d.f[K.fro] > 0) 2900.0 else 2400.0;
    for (0..count) |k| {
        const idx = start_idx + k;
        const start = p.add(dir.mul(u.radius)).add(perp.mul(lat_offs[idx % lat_offs.len]));
        _ = c.spawnLinear(g, e, p.add(dir), q_def, d.f[K.fqb], .{ .start = start, .dir = dir, .speed = base_speed + @as(f32, @floatFromInt(idx)) * 110.0, .dtype = .physical, .pierce = pierce, .stop_on_wall = !pierce, .vfx_slot = 0, .vfx_variant = d.u[K.uqv] });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    if (d.u[K.upi] == 1) {
        const moved = pos.dist(c.Vec2.init(d.f[K.fpx], d.f[K.fpy]));
        if (moved > 0.5 and moved < 500.0) d.f[K.fc] = @min(100.0, d.f[K.fc] + moved * 0.06);
    } else d.u[K.upi] = 1;
    d.f[K.fpx .. K.fpy + 1].* = .{ pos.x, pos.y };
    c.tickDown(&d.f[K.fee], c.dt);
    if (c.tickWindow(&d.f[K.fqw])) {
        d.u[K.uqp] = 0;
    }
    if (d.f[K.fro] > 0) {
        c.tickDown(&d.f[K.fro], c.dt);
        d.stacks.tick(c.dt);
        if (d.f[K.fro] <= 0) d.stacks = .{};
    }
    if (d.u[K.uqw] > 0) {
        const u_opt = g.aliveUnit(e);
        const b_opt = c.buf(g, e);
        if (u_opt != null and (b_opt == null or !c.effect.blocksCast(b_opt.?))) {
            if (d.u[K.uqw] == 3 or d.u[K.uqw] == 1) spawnQBolts(g, e, u_opt.?, d, &c.data.hero(h.kind).abilities[0], c.Vec2.fromAngle(d.f[K.fqd]), 2, if (d.u[K.uqw] == 3) 3 else 5);
            d.u[K.uqw] -= 1;
        } else {
            d.u[K.uqw] = 0;
        }
    }
    if (d.u[K.uws] == 1) {
        if (c.pos(g, d.ent[0])) |ppos| d.pt[1] = ppos.p else if (!g.nav.walkable(d.pt[1].add(c.Vec2.fromAngle(d.f[K.fwa]).mul(c.data.hero(h.kind).abilities[1].speed * c.dt))) or d.pt[1].dist(d.pt[0]) <= 105.0) startWallLaserTelegraph(g, e, h, d) else {
            d.u[K.uws] = 0;
            d.ent[0] = .none;
        }
    } else if (d.u[K.uws] == 2) {
        d.f[K.fwt] -= c.dt;
        if (d.f[K.fwt] <= 0) {
            d.u[K.uws] = 0;
            const w_def = &c.data.hero(h.kind).abilities[1];
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = d.f[K.fwa], .radius = K.wl_len, .a = w_def, .src = e, .variant = 0 } });
            _ = c.rectHit(g, e, d.pt[0], d.f[K.fwa], K.wl_len, K.wl_hw, w_def, d.f[K.fwd], .{ .kind = .slow, .dur = 2.0, .amt = 0.30 + 0.05 * @as(f32, @floatFromInt(d.u[K.uwr] -| 1)) });
        }
    }
    if (if (c.hp(g, e)) |hp| hp.shield > 0 else false) d.f[K.fsm] = 2.0 else c.tickDown(&d.f[K.fsm], c.dt);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const dir = c.dirTo(p, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            var total_dmg = ctx.dmg + 0.04 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) * ctx.stats.ad;
            if (ctx.stats.crit > 0 and ctx.g.prng.random().float(f32) < ctx.stats.crit) total_dmg *= 1.75 + ctx.stats.crit_dmg;
            d.u[K.uqp] = 1;
            d.f[K.fqw] = 0.45;
            d.f[K.fqd] = dir.angle();
            d.f[K.fqb] = total_dmg / 7.0;
            d.u[K.uqv] = if (d.f[K.fro] > 0) 2 else if (d.f[K.fee] > 0) 1 else 0;
            d.u[K.uqw] = 4;
            spawnQBolts(ctx.g, ctx.e, u, d, ctx.spell.def, dir, 3, 0);
        },
        1 => {
            const start = p.add(dir.mul(u.radius));
            const max_r = ctx.spell.def.range;
            if (wallProbe(ctx.g, p, dir, 25.0, max_r, K.wb_step, false)) |hw| {
                const pre_len = @max(0.0, hw.pt.dist(start));
                d.pt[0] = hw.pt;
                d.f[K.fwa] = dir.angle();
                d.f[K.fwd] = ctx.dmg;
                d.u[K.uwr] = ctx.spell.rank;
                if (pre_len < 60.0) startWallLaserTelegraph(ctx.g, ctx.e, ctx.h, d) else {
                    d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .start = start, .dir = dir, .range = pre_len + 25.0, .stop_on_wall = true, .vfx_slot = 1, .vfx_variant = 0 });
                    d.u[K.uws] = 1;
                    d.pt[1] = start;
                }
            } else _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, ctx.spell.def.speed, max_r, ctx.spell.def.radius, false);
        },
        2 => {
            var dash_target = ctx.cursor;
            var dash_range = ctx.spell.def.range;
            var wall_entry: ?c.Vec2 = if (wallProbe(ctx.g, p, dir, 25.0, dash_range, 25.0, false)) |hw| hw.pt else null;
            if (!ctx.g.nav.walkable(p.add(dir.mul(dash_range)))) if (wallProbe(ctx.g, p, dir, dash_range + 25.0, K.ev_max, 25.0, true)) |ex| {
                dash_target = ex.pt;
                dash_range = ex.d;
                if (wall_entry == null) wall_entry = p;
            };
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = dash_target, .range = dash_range, .speed = ctx.spell.def.speed, .wall_mode = .cross_if_landable, .arc_h = if (wall_entry != null) 2.1 else 0.25 });
            if (wall_entry) |we| ctx.g.fx(we, .{ .kind = .wall_contour, .dur = 0.55, .radius = 450.0, .color = c.style.vfx_pal.venom });
            d.f[K.fee] = 5.0;
        },
        3 => {
            const hd = c.data.hero(ctx.h.kind);
            const r_dmg = ctx.dmg + @max(0.0, ctx.stats.ad - (hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1))));
            const targets = c.effect.queryCircle(ctx.g, ctx.e, u.team, p, ctx.spell.def.radius, .{});
            ctx.g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = ctx.spell.def.radius, .a = ctx.spell.def, .src = ctx.e } });
            _ = c.strikeList(ctx.g, ctx.e, targets, ctx.spell.def, r_dmg, .{});
            var hero_hits: u8 = 0;
            for (targets.slice()) |dst| if (c.unit(ctx.g, dst)) |du| if (du.kind == .hero) {
                hero_hits += 1;
                emitArc(ctx.g, p, c.posOf(ctx.g, dst), 0.22, 45.0, 1.25, 1.10, c.style.vfx_pal.venom);
            };
            if (hero_hits > 0) {
                d.f[K.fro] = K.ov_dur;
                for (0..@as(usize, hero_hits) * 3) |_| _ = d.stacks.add(K.ov_cap, K.ov_dur);
            }
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc) return;
    const d = c.dyn(h);
    const st = c.st(g, src).?.*;
    const is_q_proc = flags.ability and d.u[K.uqp] == 1 and d.f[K.fqw] > 0;
    if (flags.basic) {
        if (d.f[K.fc] >= 100.0) {
            d.f[K.fc] = 0;
            g.hit(.{ .src = src, .dst = dst, .amount = c.effect.levelLerp(h.level, 75.0, 170.0) + 1.10 * st.ap + c.effect.levelLerp(h.level, 0.01, 0.05) * (if (c.hp(g, dst)) |dhp| dhp.max else 0), .dtype = .magic, .flags = .{ .proc = true } });
            _ = c.applyCc(g, src, dst, .slow, 1.0, 0.25);
            emitArc(g, c.posOf(g, src), c.posOf(g, dst), 0.18, 40.0, 1.10, 1.00, c.style.vfx_pal.aqua);
        } else g.hit(.{ .src = src, .dst = dst, .amount = c.effect.levelLerp(h.level, 10.0, 27.0) + 0.03 * st.ap, .dtype = .magic, .flags = .{ .proc = true } });
    }
    if (flags.basic or is_q_proc) {
        if (is_q_proc) d.u[K.uqp] = 0;
        c.tickDown(&h.cd[2], if (tu.kind == .hero) 1.5 else 0.5);
        if (d.f[K.fro] > 0) {
            if (tu.kind == .hero) {
                d.f[K.fro] = K.ov_dur;
                _ = d.stacks.add(K.ov_cap, K.ov_dur);
            }
            const dst_p = c.posOf(g, dst);
            const slice = c.effect.queryCircle(g, src, c.teamOf(g, src), dst_p, 450.0, .{ .exclude = dst }).slice();
            for (slice[0..@min(slice.len, 3)]) |b_dst| {
                g.hit(.{ .src = src, .dst = b_dst, .amount = 0.25 * st.ad + 0.15 * st.ap, .dtype = .magic, .flags = .{ .proc = true } });
                emitArc(g, dst_p, c.posOf(g, b_dst), 0.20, 45.0, 1.05, 1.05, c.style.vfx_pal.venom);
            }
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot != 2) return c.standardAiCombo(ctx);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    if (my_hp.hp < my_hp.max * 0.35 and ctx.dist < 500.0) return ctx.cast(ctx.p.add(ctx.p.sub(ctx.tp).norm().mul(325.0)));
    return ctx.dist > 450.0 and ctx.dist <= 750.0 and ctx.ehp.hp < ctx.ehp.max * 0.6 and ctx.cast(ctx.tp);
}

fn goZeri(r: *c.Rig, slot: u8, at: ?c.Vec2, sec: f32) void {
    r.cast(slot, at orelse r.foePos());
    r.run(sec);
}
fn prepW(r: *c.Rig, wp: [2]c.Vec2, h: *c.comp.Hero, fhp: ?*c.comp.Health, slot: u8) void {
    h.cd[slot] = 0;
    h.mp = 500;
    h.cast_lock = 0;
    r.meAt(wp[0].x, wp[0].y);
    r.foeAt(wp[1].x, wp[1].y);
    if (fhp) |hp| hp.hp = hp.max;
    r.tick();
}
test "zeri living battery, Q excess AS->AD, W wall laser, E vault, and R overcharge" {
    var r = try c.Rig.init(.zeri);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.foeAt(6850, 7000);
    const hp_comp = c.hp(r.g, r.foe).?;
    var pre = hp_comp.hp;
    r.g.command(r.me, .{ .move = .{ .x = 6600, .y = 7000 } });
    r.run(1.0);
    const h = c.hero(r.g, r.me).?;
    try expect(c.dynConst(h).f[K.fc] > 0);
    const ms_base = c.st(r.g, r.me).?.ms;
    c.shieldUnit(r.g, r.me, 150, 3.0);
    r.tickN(2);
    try expect(c.st(r.g, r.me).?.ms > ms_base);
    c.dyn(h).f[K.fc] = 100.0;
    try expect(empoweredAttack(r.g, r.me, h));
    r.foeAt(6850, 7000);
    r.attack(r.foe);
    r.run(0.8);
    try expect(hp_comp.hp < pre and c.dynConst(h).f[K.fc] < 100.0);
    pre = hp_comp.hp;
    goZeri(&r, 0, null, 0.6);
    try expect(hp_comp.hp < pre);
    pre = hp_comp.hp;
    r.foeAt(r.myPos().x + 300, r.myPos().y);
    goZeri(&r, 3, null, 0.35);
    try expect(hp_comp.hp < pre and c.dynConst(h).f[K.fro] > 0 and c.dynConst(h).stacks.count >= 3 and r.hasFx(.arc_bolt));
    goZeri(&r, 2, null, 0.4);
    try expect(c.dynConst(h).f[K.fee] > 0);
    h.cd[0] = 0;
    h.cast_lock = 0;
    r.cast(0, r.foePos());
    r.tickN(2);
    var pq = r.g.w.query(&.{.proj});
    try expect(while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 0 and pr.get(.proj).vfx_variant >= 1) break true;
    } else false);
    var wy: f32 = 4000;
    const wp: ?[2]c.Vec2 = search_w: while (wy < 10000) : (wy += 100) {
        var wx: f32 = 4000;
        while (wx < 10000) : (wx += 100) {
            if (r.g.nav.walkable(.{ .x = wx, .y = wy }) and !r.g.nav.walkable(.{ .x = wx + 250, .y = wy }) and r.g.nav.walkable(.{ .x = wx + 750, .y = wy })) break :search_w .{ .{ .x = wx, .y = wy }, .{ .x = wx + 750, .y = wy } };
        }
    } else null;
    try expect(wp != null);
    prepW(&r, wp.?, h, hp_comp, 1);
    pre = hp_comp.hp;
    goZeri(&r, 1, wp.?[1], 0.75);
    try expect(pre == hp_comp.hp and r.hasFx(.telegraph_rect) and r.hasFx(.telegraph_laser));
    r.run(0.80);
    try expect(hp_comp.hp < pre);
    prepW(&r, wp.?, h, null, 2);
    r.cast(2, wp.?[1]);
    r.tick();
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.5);
    r.run(0.80);
    try expect(r.myPos().dist(wp.?[0]) > 400.0);
}

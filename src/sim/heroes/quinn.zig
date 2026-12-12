const c = @import("common.zig");

const K = .{ .harrier_dur = @as(f32, 4.0), .harrier_range = @as(f32, 650.0), .w_dur = @as(f32, 2.0), .w_rad = @as(f32, 2100.0), .e_back = @as(f32, 475.0), .e_arc = @as(f32, 1.65), .r_chan = @as(f32, 2.0), .r_cd = @as(f32, 3.0), .r_rad = @as(f32, 700.0), .mark_h = @as(f32, 1.0), .mark_w = @as(f32, 2.0) };

pub const def: c.data.HeroDef = .{
    .name = "奎因",
    .title = "德玛西亚之翼",
    .role = "射手 / 刺客",
    .lore = "德玛西亚的精锐游骑兵，与其传奇巨鹰华洛一同在敌后协同作战。",
    .passive = .{ "鹰眼", "华洛定期将附近敌人标记为易损状态。奎因对易损目标的普攻造成额外物理伤害并触发敏锐感知。" },
    .base = .{ .hp = 535, .mp = 270, .hp_regen = 5.5, .mp_regen = 7.0, .ad = 59, .armor = 28, .mr = 30, .attack_speed = 0.668, .ms = 330, .range = 525 },
    .per = .{ .hp = 107, .mp = 35, .hp_regen = 0.55, .mp_regen = 0.4, .ad = 2.7, .armor = 4.7, .mr = 1.3, .as_pct = 0.031 },
    .projectile_speed = 2000,
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .botrk, .deaths_dance },
    .abilities = .{
        .{ .name = "炫目攻势", .desc = "华洛直线飞出，在首个命中的敌人处爆炸造成物理伤害，致盲1.75秒并标记主目标为易损。", .kind = .bolt, .style = .bolt_phys, .cd = 11, .cd_per = 0.5, .mana = 55, .dmg = 65, .dmg_per = 35, .ad = 0.85, .ap = 0.50, .dtype = .physical, .range = 1050, .radius = 60, .speed = 1550, .explode = 210, .cc = .blind, .cc_amt = 1.0, .cc_dur = 1.75, .windup = 0.25, .recover = 0.10 },
        .{ .name = "敏锐感知", .desc = "被动：攻击易损目标获得2秒攻速与移速加成。主动：华洛照亮周围2100码超大范围2秒。", .kind = .special, .style = .buff_haste, .cd = 50, .cd_per = 5, .mana = 0, .range = K.w_rad, .radius = K.w_rad, .windup = 0, .recover = 0, .buff_dur = K.w_dur },
        .{ .name = "盘旋", .desc = "奎因突进至敌人身前，造成物理伤害并击退、减速50%、标记易损，随后后空翻至攻击距离。", .kind = .special, .style = .dash_strike, .cd = 12, .cd_per = 1, .mana = 50, .dmg = 40, .dmg_per = 25, .ad = 0.20, .dtype = .physical, .range = 600, .radius = 120, .speed = 1800, .cc = .slow, .cc_amt = 0.50, .cc_dur = 1.5, .windup = 0, .recover = 0.10 },
        .{ .name = "深入敌后", .desc = "引导2秒骑乘华洛，获得70/100/130%移速。攻击或再次施放会终结飞行并造成蓄空击范围物理伤害。", .kind = .special, .style = .ult_burst, .cd = K.r_cd, .mana = 100, .dmg = 60, .dmg_per = 30, .ad = 0.40, .dtype = .physical, .range = K.r_rad, .radius = K.r_rad, .windup = 0, .recover = 0 },
    },
};

fn setMarker(g: *c.Game, target: c.Entity, src: c.Entity, val: f32, dur: f32) void {
    const bf = c.buf(g, target) orelse return;
    for (&bf.list) |*x| if (x.kind == .stats and x.src.eql(src) and @abs(x.value - val) < 0.02) {
        if (dur > 0) {
            x.time = dur;
            x.dur = dur;
            return;
        }
        x.* = .{};
    };
    if (dur > 0) bf.add(.{ .kind = .stats, .value = val, .time = dur, .dur = dur, .stats = .{}, .src = src }) else bf.settle();
}
fn markTarget(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity, crit: f32) void {
    const d = c.dyn(h);
    if (!d.ent[0].isNone() and !d.ent[0].eql(target)) setMarker(g, d.ent[0], e, K.mark_h, 0);
    d.ent[0] = target;
    d.f[1] = K.harrier_dur;
    d.f[0] = @max(2.5, 8.0 * (1.0 - 0.5 * c.std.math.clamp(crit, 0.0, 1.0)));
    setMarker(g, target, e, K.mark_h, K.harrier_dur);
}
fn findVaultTarget(g: *c.Game, src: c.Entity, team: u8, origin: c.Vec2, cursor: ?c.Vec2, max_range: f32) c.Entity {
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(origin) > max_range + u.radius) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(origin);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn injectRevealEye(g: *c.Game, team: u8, center: c.Vec2) void {
    if (team >= 2) return;
    const eyes = &g.eyes[team];
    if (eyes.n + 9 >= eyes.x.len) return;
    const i = eyes.n;
    eyes.x[i] = center.x;
    eyes.y[i] = center.y;
    eyes.range[i] = K.w_rad;
    eyes.lim[i] = K.w_rad * K.w_rad - 1.0;
    eyes.n += 1;
    for (eyes.n..eyes.n + 8) |j| {
        eyes.x[j] = c.std.math.inf(f32);
        eyes.y[j] = 0;
        eyes.lim[j] = 0;
    }
    g.sight_painted = false;
}
fn pulseRevealUnits(g: *c.Game, src: c.Entity, team: u8, center: c.Vec2, mark_dur: f32) void {
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team == team or r.get(.pos).p.dist(center) > K.w_rad) continue;
        u.reveal = @max(u.reveal, 0.25);
        if (!u.kind.structure() and mark_dur > 0) setMarker(g, r.e, src, K.mark_w, mark_dur);
    }
}
fn fireSkystrike(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).u[0] = 0;
    h.cd[3] = K.r_cd;
    h.cd_max[3] = K.r_cd;
    const pos = c.posOf(g, e);
    const st = c.st(g, e) orelse return;
    const r_def = &c.data.hero(h.kind).abilities[3];
    const dmg = r_def.damage(@max(1, h.rank[3]), st.*);
    var best_hero: c.Entity = .none;
    var best_any: c.Entity = .none;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, K.r_rad, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
        if (c.unit(g, dst)) |tu| {
            if (tu.kind == .hero and best_hero.isNone()) best_hero = dst;
            if (best_any.isNone()) best_any = dst;
        }
    }
    const mark_pick = if (!best_hero.isNone()) best_hero else best_any;
    if (!mark_pick.isNone()) markTarget(g, e, h, mark_pick, st.crit);
    const sky_off = c.Vec2.init(250.0, 290.0);
    for (0..14) |ai| {
        const idx_in_ring: f32 = if (ai < 5) @floatFromInt(ai) else @floatFromInt(ai - 5);
        const ang = (idx_in_ring / (if (ai < 5) @as(f32, 5.0) else 9.0)) * c.std.math.tau + (if (ai < 5) @as(f32, 0.25) else 0.55);
        const drop_p = pos.add(c.Vec2.fromAngle(ang).mul(K.r_rad * (if (ai < 5) @as(f32, 0.42) else 0.84)));
        g.fx(drop_p, .{ .kind = .sky_drop, .dur = 0.24 + @as(f32, @floatFromInt(ai % 4)) * 0.035, .to = drop_p.add(sky_off), .up = 11.5, .radius = 28.0, .color = if (ai % 3 == 0) c.style.vfx_pal.ice else c.style.gold });
    }
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_rad, .a = r_def, .src = e } });
}
fn stepVault(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const m = c.mov(g, e);
    const u_opt = c.unit(g, e);
    if (m == null or u_opt == null) {
        d.u[1] = 0;
        return;
    }
    const u = u_opt.?;
    const target = d.ent[1];
    const pos = c.posOf(g, e);
    const tp = c.posOf(g, target);
    const tu = c.unit(g, target);
    const contact = if (tu) |tunit| pos.dist(tp) <= u.radius + tunit.radius + 45.0 else true;
    if (m.?.dash_t > 0 and !contact) return;
    d.u[1] = 0;
    if (tu != null and g.targetable(target, u.team) and !c.kits.realmIsolated(g, e, target)) {
        const e_def = &c.data.hero(h.kind).abilities[2];
        g.hit(.{ .src = e, .dst = target, .amount = d.f[4], .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = .dash_strike });
        _ = c.applyCc(g, e, target, .slow, 1.5, 0.50);
        c.displaceUnit(g, target, pos, 90.0);
        markTarget(g, e, h, target, if (c.st(g, e)) |st| st.crit else 0);
        g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 160, .a = e_def, .src = e } });
        const vault_dst = tp.add(c.dirTo(tp, d.pt[1]).mul(K.e_back));
        if (c.dashUnit(g, e, .{ .cursor = vault_dst, .range = K.e_back + 50.0, .speed = 1500.0, .wall_mode = .cross_if_landable, .arc_h = K.e_arc })) d.u[1] = 2;
        if (c.pos(g, e)) |ep| ep.face = tp.sub(ep.p).angle();
    }
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (slot == 3) return if (h.kit.dyn.u[0] == 2 or h.rank[3] == 0 or h.rank[3] >= 3) 0 else if (h.rank[3] == 1) 100 else 50;
    return c.data.hero(h.kind).abilities[slot].mana;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[2] > 0 and h.rank[1] > 0) {
        const wr: f32 = @floatFromInt(h.rank[1] - 1);
        s.as_pct += 0.28 + 0.13 * wr;
        s.ms *= (1.0 + 0.20 + 0.05 * wr);
    }
    if (d.u[0] == 2) s.ms *= 1.0 + ([3]f32{ 0.70, 1.00, 1.30 })[c.rankIdx(h.rank[3], 3)];
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    if (d.f[1] <= 0 or d.ent[0].isNone() or !c.unit(g, e).?.alive) return false;
    return (c.atk(g, e) orelse return false).target.eql(d.ent[0]);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[0] == 2) fireSkystrike(g, e, h);
    if (d.f[1] > 0 and !d.ent[0].isNone() and d.ent[0].eql(target)) {
        const st = c.st(g, e) orelse return .{};
        const bonus = c.effect.levelLerp(h.level, 15.0, 132.0) + st.ad * 0.25;
        setMarker(g, target, e, K.mark_h, 0);
        d.ent[0] = .none;
        d.f[1] = 0;
        if (h.rank[1] > 0) d.f[2] = K.w_dur;
        return .{ .bonus = bonus, .hit_style = .bolt_phys };
    }
    return .{};
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability or flags.proc) return;
    const d = c.dyn(h);
    const crit = if (c.st(g, src)) |st| st.crit else 0;
    if (tu.kind == .hero or d.ent[0].isNone() or d.f[1] < K.harrier_dur - c.dt) markTarget(g, src, h, dst, crit);
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot != 2) true else !findVaultTarget(g, e, c.teamOf(g, e), c.posOf(g, e), cursor, 600.0).isNone();
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 3) return false;
    const d = c.dyn(h);
    if (d.u[0] == 1) return true;
    if (d.u[0] == 2) {
        if (h.cd[3] <= 0) fireSkystrike(g, e, h);
        return true;
    }
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot != 3) return;
    c.dyn(h).u[0] = 2;
    h.cd[3] = K.r_cd;
    h.cd_max[3] = K.r_cd;
    g.fx(c.posOf(g, e), .{ .kind = .burst, .dur = 0.34, .radius = 185, .color = c.style.gold });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    const pos = c.posOf(g, e);
    const st = c.st(g, e) orelse return;
    const u = c.unit(g, e) orelse return;
    c.castTelegraph(g, e, h, 0, &d.u[2], .{ .origin_offset = u.radius, .color = c.style.ui.mp, .ability = &c.data.hero(h.kind).abilities[0] });
    if (d.u[0] == 1 and !d.channel.active) d.u[0] = 0;
    c.tickDown(&d.f[2], c.dt);
    if (d.f[3] > 0) {
        c.tickDown(&d.f[3], c.dt);
        injectRevealEye(g, team, d.pt[0]);
        pulseRevealUnits(g, e, team, d.pt[0], d.f[3]);
    }
    if (d.u[1] == 1) stepVault(g, e, h) else if (d.u[1] == 2 and (c.mov(g, e) == null or c.mov(g, e).?.dash_t <= 0)) d.u[1] = 0;
    if (!d.ent[0].isNone()) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0 or !g.targetable(d.ent[0], team)) {
            setMarker(g, d.ent[0], e, K.mark_h, 0);
            d.ent[0] = .none;
            d.f[1] = 0;
        }
    }
    c.tickDown(&d.f[0], c.dt);
    if (d.f[0] <= 0 and d.ent[0].isNone() and d.u[0] == 0) {
        const h_tgt = c.effect.nearestTarget(g, e, team, pos, K.harrier_range, .{ .heroes_only = true });
        const pick = if (!h_tgt.isNone() and g.aimable(h_tgt, team)) h_tgt else c.effect.nearestTarget(g, e, team, pos, K.harrier_range, .{});
        if (!pick.isNone() and g.aimable(pick, team)) markTarget(g, e, h, pick, st.crit);
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        1 => {
            d.f[3] = K.w_dur;
            d.pt[0] = pos;
            injectRevealEye(ctx.g, team, pos);
            pulseRevealUnits(ctx.g, ctx.e, team, pos, K.w_dur);
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.w_rad, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            const target = findVaultTarget(ctx.g, ctx.e, team, pos, ctx.cursor, ctx.spell.def.range);
            if (target.isNone()) return;
            d.ent[1] = target;
            d.u[1] = 1;
            d.f[4] = ctx.dmg;
            d.pt[1] = pos;
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = c.posOf(ctx.g, target), .range = ctx.spell.def.range, .speed = ctx.spell.def.speed, .wall_mode = .stop_at_wall });
        },
        3 => {
            d.u[0] = 1;
            c.startChannel(ctx.h, 3, K.r_chan, ctx.cursor, .none, true);
        },
        else => {},
    }
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "quinn Harrier mark+burst, Q blind+mark, W reveal, E vault+knockback, and R mount+Skystrike" {
    if (comptime !@hasField(c.data.HeroKind, "quinn")) return;
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(@field(c.data.HeroKind, "quinn"));
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    const spot: c.Vec2 = .{ .x = 6400, .y = 7000 };
    const foe_spot: c.Vec2 = .{ .x = 6800, .y = 7000 };
    r.meAt(spot.x, spot.y);
    r.foeAt(foe_spot.x, foe_spot.y);
    r.run(0.2);
    try expect(h.kit.dyn.ent[0].eql(r.foe));
    r.attack(r.foe);
    r.run(0.45);
    try expect(h.kit.dyn.f[2] > 0);
    r.stop();
    castRun(&r, 0, foe_spot, 0.12);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.60);
    try expect(r.hasBuff(r.foe, .blind) and h.kit.dyn.ent[0].eql(r.foe));
    castRun(&r, 1, spot, 0.1);
    try expect(r.g.inSight(0, spot.add(.{ .x = 1800, .y = 0 })));
    r.meAt(6500, 7000);
    r.foeAt(foe_spot.x, foe_spot.y);
    castRun(&r, 2, foe_spot, 0.25);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.0 or h.kit.dyn.u[1] >= 1);
    r.run(0.50);
    try expect(r.hasBuff(r.foe, .slow) and r.myPos().dist(r.foePos()) > 350.0);
    const base_ms = c.st(r.g, r.me).?.ms;
    castRun(&r, 3, spot, 1.0);
    try expect(h.kit.dyn.u[0] == 1);
    r.run(1.1);
    try expect(h.kit.dyn.u[0] == 2 and c.st(r.g, r.me).?.ms > base_ms * 1.5);
    r.run(3.1);
    r.foeAt(r.myPos().x + 300, r.myPos().y);
    const foe_hp_r = r.foeHp(r.foe);
    r.cast(3, spot);
    r.tick();
    try expect(r.foeHp(r.foe) < foe_hp_r and r.hasFx(.sky_drop));
}

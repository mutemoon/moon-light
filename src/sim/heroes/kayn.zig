const c = @import("common.zig");

const F = .{ .e_t = 0, .e_out = 1, .sa_t = 2, .sa_cd = 3, .sa_c = 4, .r_t = 5, .w_t = 6, .m0 = 7, .r_win = 10, .e_ct = 11 };
const U = .{ .q_spin = 0, .q_rank = 1, .e_rank = 2, .e_heal = 3, .e_mov = 4, .r_rank = 5, .w_rank = 6, .w_tele = 7 };

pub const def: c.data.HeroDef = .{
    .name = "凯隐",
    .title = "暗影收割者",
    .role = "近战 · 刺客战士",
    .lore = "凡躯握魔镰，暗影与暗裔在刃锋间角力，胜者将重塑他的形态。",
    .passive = .{ "暗裔之镰", "对英雄造成伤害积蓄灵珠解锁变身：暗影刺客（蓝凯）获开战额外魔伤与技能强化；暗裔杀手（红凯）获技能吸血与百分比生命重创" },
    .base = .{ .hp = 650, .mp = 410, .hp_regen = 1.6, .mp_regen = 2.3, .ad = 68, .armor = 38, .mr = 32, .attack_speed = 0.669, .ms = 340, .range = 175 },
    .per = .{ .hp = 109, .mp = 50, .hp_regen = 0.14, .mp_regen = 0.14, .ad = 3.3, .armor = 4.5, .mr = 2.05, .as_pct = 0.027 },
    .projectile_speed = 0,
    .visual_base = .ash,
    .abilities = .{
        .{ .style = .dash_strike, .windup = 0, .recover = 0.10, .name = "收割斩", .desc = "突刺并旋斩造成两段物理伤害，可翻越薄墙；红凯附带目标最大生命值物理伤害", .kind = .special, .cd = 7, .cd_per = 0.5, .mana = 40, .dmg = 75, .dmg_per = 30, .ad = 0.85, .range = 350, .radius = 350 },
        .{ .style = .arc_slash, .windup = 0.55, .recover = 0.10, .name = "刀锋之掠", .desc = "向前挥镰造成物理伤害并减速 90%；蓝凯可移动施法且增距，红凯额外击飞 0.75 秒", .kind = .special, .cd = 13, .cd_per = 1, .mana = 55, .dmg = 85, .dmg_per = 45, .ad = 1.10, .range = 700, .radius = 95, .cc = .slow, .cc_amt = 0.90, .cc_dur = 1.5 },
        .{ .style = .buff_haste, .windup = 0, .recover = 0, .name = "影步", .desc = "幽灵穿墙并加速，首次入墙回血；蓝凯冷却大减、移速暴涨且免疫减速", .kind = .special, .cd = 21, .cd_per = 2, .mana = 40, .range = 400 },
        .{ .style = .ult_burst, .windup = 0, .recover = 0.10, .name = "暗影寄生", .desc = "寄生被伤害标记的敌方英雄至多 2.5 秒期间不可选中，再按或期满爆出；蓝凯增距并刷新被动，红凯附最大生命伤并回复 50% 伤害量", .kind = .special, .cd = 120, .cd_per = 20, .mana = 40, .dmg = 300, .dmg_per = 50, .ad = 1.50, .range = 550, .radius = 550 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .boots, .eclipse, .ionian_boots, .bastionbreaker, .black_cleaver, .deaths_dance, .steraks_gage },
};

pub fn formOf(h: *const c.comp.Hero) u8 {
    return @truncate(c.dynConst(h).perm_u & 3);
}
fn armSA(d: *c.kits.DynState) void {
    d.f[F.sa_t..F.sa_c].* = .{ 3.0, 8.0 };
}
fn isMagicHero(kind: c.data.HeroKind) bool {
    var mag_n: u8 = 0;
    var phys_n: u8 = 0;
    var sum_ap: f32 = 0;
    var sum_ad: f32 = 0;
    for (c.data.hero(kind).abilities) |a| {
        if (a.dmg <= 0 and a.ad <= 0 and a.ap <= 0) continue;
        if (a.dtype == .magic) mag_n += 1 else if (a.dtype == .physical) phys_n += 1;
        sum_ap += a.ap;
        sum_ad += a.ad;
    }
    return mag_n > phys_n or (mag_n == phys_n and sum_ap > sum_ad);
}
fn wRange(h: *const c.comp.Hero) f32 {
    return if (formOf(h) == 1) 900.0 else 700.0;
}
fn findMarkedTarget(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, cursor: ?c.Vec2) c.Entity {
    const d = c.dynConst(h);
    const p = c.posOf(g, e);
    const max_r: f32 = if (formOf(h) == 1) 750.0 else 550.0;
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.f[F.m0 + i] <= 0) continue;
        const cand = d.ent[1 + i];
        const u = g.aliveUnit(cand) orelse continue;
        if (u.team == c.teamOf(g, e) or c.kits.realmIsolated(g, e, cand)) continue;
        const cp = c.posOf(g, cand);
        if (cp.dist(p) > max_r + u.radius) continue;
        const score = if (cursor) |cur| cp.dist(cur) else cp.dist(p);
        if (score < best_score) {
            best_score = score;
            best = cand;
        }
    }
    return best;
}
fn clampMap(p: c.Vec2) c.Vec2 {
    return .{ .x = c.std.math.clamp(p.x, 50.0, c.game.map.wf - 50.0), .y = c.std.math.clamp(p.y, 50.0, c.game.map.hf - 50.0) };
}
fn snapPos(pos: *c.comp.Position, pt: c.Vec2) void {
    pos.p = pt;
    pos.prev = pt;
}
fn clearR(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.f[F.r_t] = 0;
    d.ent[0] = .none;
    g.fields.clearSlot(g, e, 3);
}
fn qStrike(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, rank: u8, targets: c.effect.TargetList, a: *const c.data.Ability, base_dmg: f32) void {
    const form = formOf(h);
    const hp_pct = 0.04 + 0.005 * @as(f32, @floatFromInt(rank -| 1));
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        var dmg = base_dmg;
        if (form == 2) if (c.hp(g, dst)) |thp| {
            dmg += thp.max * hp_pct;
        };
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
    }
}
fn fireW(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, origin: c.Vec2, dir: c.Vec2, rank: u8) void {
    const a = &def.abilities[1];
    const dmg = a.damage(rank, (c.st(g, e) orelse return).*);
    const len = wRange(h);
    const form = formOf(h);
    g.emit(.{ .area = .{ .p = origin, .dir = dir.angle(), .radius = len, .a = a, .src = e, .variant = @intFromBool(form == 1) } });
    for (c.effect.queryRect(g, e, c.teamOf(g, e), origin, dir.angle(), len, a.radius, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
        _ = c.applyCc(g, e, dst, .slow, 1.5, 0.90);
        if (form == 2) _ = c.applyCc(g, e, dst, .knockup, 0.75, 1.0);
    }
}
fn eruptR(g: *c.Game, e: c.Entity, h: *c.comp.Hero, opt_cursor: ?c.Vec2) void {
    const d = c.dyn(h);
    const target = d.ent[0];
    const rank = @max(@as(u8, 1), d.u[U.r_rank]);
    clearR(g, e, d);
    const form = formOf(h);
    const pos = c.pos(g, e) orelse return;
    const tgt_alive = !target.isNone() and g.aliveUnit(target) != null;
    const tp = if (tgt_alive) c.posOf(g, target) else pos.p;
    const exit_dir = if (opt_cursor) |cur| (if (cur.dist(tp) > 10.0) c.dirTo(tp, cur) else d.pt[1]) else d.pt[1];
    const raw_exit = tp.add(exit_dir.mul(if (form == 1) @as(f32, 400.0) else 250.0));
    snapPos(pos, c.kits.clampPos(g, e, g.nav.snap(clampMap(raw_exit))));
    pos.face = exit_dir.angle();
    const a = &def.abilities[3];
    var dmg = a.damage(rank, (c.st(g, e) orelse return).*);
    if (tgt_alive) {
        if (form == 2) {
            if (c.hp(g, target)) |thp| dmg += thp.max * 0.20;
            d.f[F.r_win] = 0.1;
        }
        g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
    }
    if (form == 1) d.f[F.sa_t..F.sa_c].* = .{ 3.0, 0 };
    g.emit(.{ .area = .{ .p = tp, .dir = exit_dir.angle(), .radius = 220, .a = a, .src = e, .variant = if (form == 2) 3 else 2 } });
}
fn endE(g: *c.Game, pos: *c.comp.Position, m: *c.comp.Mover, d: *c.kits.DynState) void {
    d.f[F.e_t..F.sa_t].* = .{ 0, 0 };
    d.f[F.e_ct] = 0;
    d.u[U.e_mov] = 0;
    if (!g.nav.walkable(pos.p)) {
        m.dash_t = 0;
        pos.p = g.nav.snap(pos.p);
    }
}
fn holdE(m: *c.comp.Mover, vel: c.Vec2) void {
    m.dash_t = c.dt * 2.0;
    m.dash_vel = vel;
    m.dash_slot = 255;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    return if (sp.origin_slot == 1) c.manaLinear(sp.rank, 55.0, -5.0) else sp.def.mana;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).f[F.e_t] > 0) s.ms *= if (formOf(h) == 1) @as(f32, 2.10) else 1.40;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F.e_t] > 0;
}
pub fn untargetable(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F.r_t] > 0;
}
pub fn onIncomingCc(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    return c.dynConst(h).f[F.e_t] > 0 and formOf(h) == 1 and cc == .slow;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return c.dynConst(h).f[F.e_t] > 0 and (slot == 0 or slot == 1 or slot == 3);
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (c.dynConst(h).f[F.r_t] > 0) return slot == 3;
    if (slot == 0) if (c.buf(g, e)) |b| if (c.effect.blocksDash(b)) return false;
    return if (slot == 3) !findMarkedTarget(g, e, h, cursor).isNone() else true;
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    const d = c.dyn(h);
    if (d.f[F.r_t] > 0) return true;
    if (d.f[F.e_t] <= 0) return false;
    const pos = c.pos(g, e) orelse return false;
    const clamped = clampMap(p);
    const cross = !g.nav.los(pos.p, clamped) or c.game.map.wall(pos.p) or c.game.map.wall(clamped);
    d.u[U.e_mov] = @intFromBool(cross);
    if (cross) d.pt[0] = clamped;
    return cross;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 3 and d.f[F.r_t] > 0) {
        eruptR(g, e, h, cursor);
        return true;
    }
    if (slot != 1 or formOf(h) != 1 or d.f[F.r_t] > 0) return false;
    if (!c.abilities.ready(h, 1) or h.cast_lock > 0 or c.effect.blocksCast(c.buf(g, e) orelse return false)) return false;
    const pos = c.pos(g, e) orelse return false;
    var st = (c.st(g, e) orelse return false).*;
    st.haste += c.items.extraAbilityHaste(h, 1);
    const sp = c.spellbook.resolveSlot(h, 1);
    if (c.unit(g, e)) |u| u.reveal = 1.2;
    h.mp -= manaCost(h, 1);
    h.cd[1] = sp.def.cooldown(sp.rank, st);
    h.cd_max[1] = h.cd[1];
    h.recall = 0;
    const dir = c.dirTo(pos.p, cursor);
    const len = wRange(h);
    g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = pos.p, .dir = dir.angle(), .a = sp.def, .variant = 1 } });
    g.fx(pos.p, .{ .kind = .telegraph_rect, .dur = 0.55, .radius = len, .width = sp.def.radius, .dir = dir.angle(), .to = pos.p.add(dir.mul(len)), .team = c.teamOf(g, e), .color = c.style.vfx_pal.ice });
    d.f[F.w_t] = 0.55;
    d.u[U.w_rank] = sp.rank;
    d.pt[2..4].* = .{ pos.p, dir };
    return true;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt <= 0) return;
    const hp = c.hp(g, e) orelse return;
    if (!hp.last_src.isNone()) if (c.unit(g, hp.last_src)) |su| if (su.kind == .hero) {
        c.dyn(h).f[F.sa_c] = 1.0;
    };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0 or tu.kind != .hero) return;
    const d = c.dyn(h);
    d.f[F.sa_c] = 1.0;
    var mark_slot: usize = 0;
    var oldest_t: f32 = c.std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[1 + i].eql(dst)) {
            mark_slot = i;
            break;
        }
        if (d.f[F.m0 + i] < oldest_t) {
            oldest_t = d.f[F.m0 + i];
            mark_slot = i;
        }
    }
    d.ent[1 + mark_slot] = dst;
    d.f[F.m0 + mark_slot] = 3.15;
    if (c.buf(g, dst)) |tb| {
        for (&tb.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - 77.0) < 0.02) {
                bx.time = 3.15;
                bx.dur = 3.15;
                break;
            }
        } else tb.add(.{ .kind = .stats, .value = 77.0, .time = 3.15, .dur = 3.15, .src = src });
    }
    var form = formOf(h);
    if (form == 0) if (c.hero(g, dst)) |eh| {
        const pts_f = @max(1.0, dealt * (1.0 + g.time / 180.0));
        if (isMagicHero(eh.kind)) d.perm_f -= pts_f else d.perm_f += pts_f;
        const next_pts: u16 = @intCast(@min(@as(u32, 16000), (d.perm_u >> 2) + @as(u32, @intFromFloat(pts_f))));
        if (next_pts >= 1000) {
            const new_form: u16 = if (d.perm_f >= 0) 1 else 2;
            d.perm_u = (next_pts << 2) | new_form;
            form = @truncate(new_form);
            if (form == 1) armSA(d);
            g.emit(.{ .form_swap = .{ .src = src, .form = form } });
        } else d.perm_u = (next_pts << 2);
    };
    if (form == 1 and !flags.proc) {
        if (d.f[F.sa_t] <= 0 and d.f[F.sa_cd] <= 0) armSA(d);
        if (d.f[F.sa_t] > 0) g.hit(.{ .src = src, .dst = dst, .amount = dealt * (0.15 + 0.015 * @as(f32, @floatFromInt(h.level -| 1))), .dtype = .magic, .flags = .{ .proc = true } });
    } else if (form == 2 and flags.ability and !flags.proc) {
        _ = c.healUnit(g, src, src, dealt * (if (d.f[F.r_win] > 0) @as(f32, 0.50) else 0.25));
        if (d.f[F.r_win] > 0) d.f[F.r_win] = 0;
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const form = formOf(h);
    for (0..3) |i| if (c.tickWindow(&d.f[F.m0 + i])) {
        d.ent[1 + i] = .none;
    };
    c.tickDown(&d.f[F.r_win], c.dt);
    c.tickDown(&d.f[F.sa_t], c.dt);
    if (d.f[F.sa_c] > 0) c.tickDown(&d.f[F.sa_c], c.dt) else if (form == 1 and d.f[F.sa_t] <= 0) c.tickDown(&d.f[F.sa_cd], c.dt);
    if (c.tickWindow(&d.f[F.w_t])) fireW(g, e, h, d.pt[2], d.pt[3], @max(@as(u8, 1), d.u[U.w_rank]));
    const pos = c.pos(g, e) orelse return;
    const m = c.mov(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    c.castTelegraph(g, e, h, 1, &d.u[U.w_tele], .{ .kind = .telegraph_rect, .range = wRange(h), .width = def.abilities[1].radius, .color = if (form == 1) c.style.vfx_pal.ice else c.style.vfx_pal.blood });
    if (d.f[F.r_t] > 0) {
        const tgt = d.ent[0];
        if (tgt.isNone() or g.aliveUnit(tgt) == null) {
            clearR(g, e, d);
            snapPos(pos, g.nav.snap(pos.p));
        } else {
            snapPos(pos, c.posOf(g, tgt));
            c.movement.stop(m);
            m.dash_t = 0;
            d.f[F.r_t] -= c.dt;
            if (d.f[F.r_t] <= 0) eruptR(g, e, h, null);
        }
        return;
    }
    if (d.u[U.q_spin] != 0 and m.dash_t <= 0) {
        d.u[U.q_spin] = 0;
        const qr = @max(@as(u8, 1), d.u[U.q_rank]);
        const qa = &def.abilities[0];
        const dmg = qa.damage(qr, (c.st(g, e) orelse return).*);
        g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 350, .a = qa, .src = e, .variant = 2 } });
        qStrike(g, e, h, qr, c.effect.queryCircle(g, e, c.teamOf(g, e), pos.p, 350.0, .{}), qa, dmg);
    }
    if (d.f[F.e_t] <= 0) return;
    if (c.effect.blocksMove(b) or b.has(.silence)) return endE(g, pos, m, d);
    d.f[F.e_ct] -= c.dt;
    if (d.f[F.e_ct] <= 0) {
        d.f[F.e_ct] = 0.14;
        g.fx(pos.p, .{ .kind = .wall_contour, .dur = 0.22, .radius = 750, .color = c.style.vfx_pal.ice });
    }
    if (c.game.map.wall(pos.p)) {
        d.f[F.e_out] = 0;
        if (d.u[U.e_heal] == 0) {
            d.u[U.e_heal] = 1;
            const st = (c.st(g, e) orelse return).*;
            _ = c.healUnit(g, e, e, 80.0 + 10.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[U.e_rank]) - 1)) + 0.40 * st.ap);
            g.fx(pos.p, .{ .kind = .burst, .dur = 0.35, .radius = 130, .color = c.style.vfx_pal.ice });
        }
    } else d.f[F.e_out] += c.dt;
    d.f[F.e_t] -= c.dt;
    if (d.f[F.e_t] <= 0 or d.f[F.e_out] >= 1.5) return endE(g, pos, m, d);
    if (d.u[U.q_spin] != 0) return;
    if (d.u[U.e_mov] != 0) {
        const dest = d.pt[0];
        const delta = dest.sub(pos.p);
        const spd = c.st(g, e).?.ms;
        if (delta.len() <= @max(15.0, spd * c.dt) and g.nav.walkable(dest) and !c.game.map.wall(dest)) {
            d.u[U.e_mov] = 0;
            m.dash_t = 0;
        } else if (delta.len() <= spd * c.dt) {
            pos.p = dest;
            d.u[U.e_mov] = 0;
            holdE(m, c.Vec2.fromAngle(pos.face).mul(0.01));
        } else if (g.nav.walkable(pos.p) and g.nav.walkable(dest) and !c.game.map.wall(dest) and g.nav.los(pos.p, dest)) {
            d.u[U.e_mov] = 0;
            m.dash_t = 0;
            if (c.ord(g, e)) |o| if (o.kind == .idle) {
                o.* = .{ .kind = .move, .point = dest };
            };
        } else holdE(m, delta.norm().mul(spd));
    } else if (!g.nav.walkable(pos.p)) holdE(m, c.Vec2.fromAngle(pos.face).mul(0.01));
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            const m = c.mov(ctx.g, ctx.e).?;
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = 350.0, .speed = 1400.0, .slot = 255, .min_dist = 50.0, .wall_mode = .cross_if_landable })) {
                const delta = p.add(m.dash_vel.mul(m.dash_t)).sub(p);
                ctx.g.emit(.{ .area = .{ .p = p, .dir = delta.angle(), .radius = 120, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
                qStrike(ctx.g, ctx.e, ctx.h, ctx.spell.rank, c.effect.queryRect(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), p, delta.angle(), @max(delta.len(), 120.0), 120.0, .{}), ctx.spell.def, ctx.dmg);
                d.u[U.q_spin..U.e_rank].* = .{ 1, ctx.spell.rank };
                ctx.h.cast_lock = @max(ctx.h.cast_lock, m.dash_t + 0.08);
            } else {
                const face = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0;
                ctx.g.emit(.{ .area = .{ .p = p, .dir = face, .radius = 350, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
                const targets = c.effect.queryCircle(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), p, 350.0, .{});
                qStrike(ctx.g, ctx.e, ctx.h, ctx.spell.rank, targets, ctx.spell.def, ctx.dmg);
                qStrike(ctx.g, ctx.e, ctx.h, ctx.spell.rank, targets, ctx.spell.def, ctx.dmg);
            }
        },
        1 => fireW(ctx.g, ctx.e, ctx.h, p, c.dirTo(p, ctx.cursor), ctx.spell.rank),
        2 => {
            d.f[F.e_t..F.sa_t].* = .{ 7.0 + 0.5 * @as(f32, @floatFromInt(ctx.spell.rank - 1)), 0 };
            d.f[F.e_ct] = 0.14;
            d.u[U.e_rank..U.e_mov].* = .{ ctx.spell.rank, 0 };
            ctx.g.fx(p, .{ .kind = .wall_contour, .dur = 0.25, .radius = 750, .color = c.style.vfx_pal.ice });
            if (formOf(ctx.h) == 1) {
                ctx.h.cd[ctx.slot] *= 0.45;
                ctx.h.cd_max[ctx.slot] = ctx.h.cd[ctx.slot];
                if (c.buf(ctx.g, ctx.e)) |b| b.remove(.slow);
            }
        },
        3 => {
            const target = findMarkedTarget(ctx.g, ctx.e, ctx.h, ctx.cursor);
            if (target.isNone()) return;
            const tp = c.posOf(ctx.g, target);
            d.ent[0] = target;
            d.f[F.r_t] = 2.5;
            d.u[U.r_rank] = ctx.spell.rank;
            d.pt[1] = c.dirTo(p, tp);
            d.f[F.e_t] = 0;
            d.f[F.e_ct] = 0;
            d.u[U.e_mov] = 0;
            if (c.mov(ctx.g, ctx.e)) |m| {
                c.movement.stop(m);
                m.dash_t = 0;
            }
            if (c.pos(ctx.g, ctx.e)) |pos| snapPos(pos, tp);
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = d.pt[1].angle(), .radius = 160, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            if (c.spawnZone(ctx.g, ctx.e, tp, 115.0, 2.5, .{ .slot = 3, .dtype = .physical })) |f| {
                f.follow_target = true;
                f.target = target;
                f.dir = d.pt[1].angle() - 0.35;
            }
            if (formOf(ctx.h) == 1) {
                ctx.h.cd[ctx.slot] *= 0.75;
                ctx.h.cd_max[ctx.slot] = ctx.h.cd[ctx.slot];
            }
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    if (d.f[F.r_t] > 0) return if (ctx.slot == 3 and d.f[F.r_t] < 1.8) ctx.cast(ctx.p) else false;
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        2 => if (ctx.dist > ctx.st.range + 150.0 and ctx.dist < 900.0) ctx.cast(ctx.tp) else false,
        1 => c.aiLead(ctx, wRange(ctx.h) * 0.9, 0.2),
        0 => c.aiTarget(ctx, 400.0),
        3 => if ((ctx.ehp.hp < ctx.ehp.max * 0.65 or my_hp.hp < my_hp.max * 0.45) and !findMarkedTarget(ctx.g, ctx.e, ctx.h, ctx.tp).isNone()) ctx.cast(ctx.tp) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn kaynRig() !c.Rig {
    var r = try c.Rig.init(.kayn);
    r.maxFoe();
    r.foeAt(6650, 7000);
    r.run(0.05);
    r.fullMp();
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    c.hp(r.g, r.me).?.hp = c.hp(r.g, r.me).?.max;
    return r;
}
fn resetKayn(r: *c.Rig, frm: u8) void {
    const h = c.hero(r.g, r.me).?;
    const d = c.dyn(h);
    d.perm_u = (@max(@as(u32, 1000), d.perm_u >> 2) << 2) | (frm & 3);
    if (frm == 1) armSA(d);
    h.cd = @splat(0);
    r.fullMp();
}
fn spamW(r: *c.Rig, target: c.Entity) void {
    const h = c.hero(r.g, r.me).?;
    const thp = c.hp(r.g, target).?;
    for (0..6) |_| {
        thp.hp = thp.max;
        go(r, 1, c.posOf(r.g, target), 0.70);
        h.cd = @splat(0);
        r.fullMp();
    }
}
fn hasRField(r: *const c.Rig) bool {
    for (r.g.fields.list) |f| if (f.kind != .none and f.owner.eql(r.me) and f.slot == 3) return true;
    return false;
}

test "kayn P: physical damage unlocks Shadow Assassin (blue) with bonus burst" {
    var r = try kaynRig();
    defer r.deinit();
    spamW(&r, r.foe);
    try expect(formOf(c.hero(r.g, r.me).?) == 1);
}
test "kayn P: magic damage hero unlocks Darkin (red) and heals on ability damage" {
    var r = try kaynRig();
    defer r.deinit();
    const mf = r.g.heroes[1][4];
    r.maxLevel(mf);
    r.g.teleport(mf, .{ .x = 6650, .y = 7000 });
    r.foeAt(12000, 12000);
    r.run(0.05);
    spamW(&r, mf);
    try expect(formOf(c.hero(r.g, r.me).?) == 2);
    const php = c.hp(r.g, r.me).?;
    const hp0 = php.max * 0.5;
    php.hp = hp0;
    c.hp(r.g, mf).?.hp = c.hp(r.g, mf).?.max;
    go(&r, 1, c.posOf(r.g, mf), 0.70);
    try expect(php.hp > hp0);
}
test "kayn Q: dashes and spins for two hits, and red form deals bonus % max HP damage" {
    var r = try kaynRig();
    defer r.deinit();
    const fhp = c.hp(r.g, r.foe).?;
    const hp0 = fhp.hp;
    go(&r, 0, r.foePos(), 0.4);
    const base_dmg = hp0 - fhp.hp;
    try expect(base_dmg > 180.0);
    resetKayn(&r, 2);
    r.meAt(6400, 7000);
    fhp.hp = fhp.max;
    const hp1 = fhp.hp;
    go(&r, 0, r.foePos(), 0.4);
    try expect(hp1 - fhp.hp > base_dmg + 100.0);
}
test "kayn W: slows in base, knocks up in red, and allows moving while casting in blue" {
    var r = try kaynRig();
    defer r.deinit();
    const fhp = c.hp(r.g, r.foe).?;
    const hp0 = fhp.hp;
    go(&r, 1, r.foePos(), 0.10);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.60);
    try expect(fhp.hp < hp0 - 150.0 and r.hasBuff(r.foe, .slow));
    for ([_]u8{ 2, 1 }) |frm| {
        resetKayn(&r, frm);
        fhp.hp = fhp.max;
        const start_p = r.myPos();
        r.cast(1, r.foePos());
        if (frm == 1) r.g.command(r.me, .{ .move = .{ .x = start_p.x - 400.0, .y = start_p.y } });
        r.run(0.70);
        if (frm == 2) try expect(r.hasBuff(r.foe, .knockup)) else try expect(r.myPos().dist(start_p) > 50.0 and fhp.hp < fhp.max);
    }
}
test "kayn E: grants speed, traverses terrain walls with first-entry heal, and blue resists slow" {
    var r = try kaynRig();
    defer r.deinit();
    var step: f32 = 100.0;
    const wp = while (step <= 3500.0) : (step += 50.0) {
        const cand: c.Vec2 = .{ .x = 6400.0 + step, .y = 7000.0 - step };
        if (c.game.map.wall(cand)) break cand;
    } else return error.TestUnexpectedResult;
    const entry_pt = r.g.nav.snap(wp);
    r.meAt(entry_pt.x, entry_pt.y);
    r.run(0.05);
    const php = c.hp(r.g, r.me).?;
    const hp0 = php.max * 0.5;
    php.hp = hp0;
    go(&r, 2, wp, 0.05);
    try expect(c.kits.ghost(c.hero(r.g, r.me).?) and r.hasFx(.wall_contour));
    r.g.command(r.me, .{ .move = wp });
    r.run(1.1);
    try expect(php.hp > hp0 + 50.0);
    resetKayn(&r, 1);
    go(&r, 2, entry_pt, 0.05);
    try expect(!c.applyCc(r.g, r.foe, r.me, .slow, 1.5, 0.5));
}
test "kayn R: requires mark, becomes untargetable during infest, and erupts behind target" {
    var r = try kaynRig();
    defer r.deinit();
    try expect(!canCast(r.g, r.me, c.hero(r.g, r.me).?, 3, r.foePos()));
    go(&r, 0, r.foePos(), 0.4);
    try expect(canCast(r.g, r.me, c.hero(r.g, r.me).?, 3, r.foePos()));
    go(&r, 3, r.foePos(), 0.1);
    try expect(c.kits.untargetable(r.g, r.me) and hasRField(&r));
    const hp2 = r.foeHp(r.foe);
    go(&r, 3, r.foePos().add(.{ .x = 200, .y = 0 }), 0.1);
    try expect(!c.kits.untargetable(r.g, r.me) and !hasRField(&r) and r.foeHp(r.foe) < hp2 - 200.0);
}

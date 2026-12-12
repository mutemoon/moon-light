const c = @import("common.zig");

const T = .{ .w_tether = 701.0, .w_tick = 702.0, .r_tick = 703.0, .ambush = 704.0, .combat = 705.0 };
const K = .{ .q_r = 575.0, .q_spd = 2200.0, .w_acq = 650.0, .w_tether = 725.0, .w_dt = 0.25, .e_r = 850.0, .e_rad = 260.0, .e_ctr = 120.0, .r_r = 800.0, .r_rad = 600.0, .r_chan = 1.5, .r_dt = 0.25 };
pub const def: c.data.HeroDef = .{
    .name = "费德提克",
    .title = "远古恐惧",
    .role = "法师 / 打野",
    .lore = "来自符文之地深处的远古恐惧化身，披着稻草人的外壳潜伏在阴影之中，收割猎物的灵魂与惊惧。",
    .passive = .{ "无害稻草人", "站立不动 2 秒伪装成稻草人雕像并进入伪装；放置饰品（6 级起）召唤扫描无人机显形周围 900 码敌人 6 秒。非战斗且不可见或伪装期间，下一伤害技能附加恐惧。" },
    .base = .{ .hp = 650, .mp = 500, .hp_regen = 1.1, .mp_regen = 1.6, .ad = 55, .armor = 34, .mr = 30, .attack_speed = 0.625, .ms = 335, .range = 480 },
    .per = .{ .hp = 110.19, .mp = 29, .hp_regen = 0.124, .mp_regen = 0.168, .ad = 2.75, .armor = 4.89, .mr = 1.35 },
    .projectile_speed = 1700,
    .visual_base = .mordekaiser,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "恐惧", .desc = "向目标放出乌鸦，造成当前生命值百分比魔法伤害，恐惧并减速 90%；对已恐惧目标伤害翻倍。", .kind = .special, .style = .bolt_magic, .cd = 15, .cd_per = 0.5, .mana = 65, .range = K.q_r, .dtype = .magic, .windup = 0.25, .recover = 0.1 },
        .{ .name = "丰收祝福", .desc = "连接 650 码内敌人并引导至多 2 秒造成持续魔伤与治疗，末击附带已损生命伤害；完整引导返还 60% 冷却。", .kind = .special, .style = .zone_magic, .cd = 10, .cd_per = 0.5, .mana = 60, .range = K.w_acq, .radius = K.w_tether, .dtype = .magic, .windup = 0.25, .recover = 0.0 },
        .{ .name = "收割", .desc = "挥镰劈砍目标区域造成魔法伤害并减速 1.25 秒，命中区域中心的敌人将被沉默 1.25 秒。", .kind = .special, .style = .arc_slash, .cd = 10, .cd_per = 1, .mana = 40, .dmg = 70, .dmg_per = 35, .ap = 0.50, .range = K.e_r, .radius = K.e_rad, .dtype = .magic, .windup = 0.40, .recover = 0.1 },
        .{ .name = "乌鸦风暴", .desc = "引导 1.5 秒后闪烁至目标位置，召唤持续 5 秒的乌鸦风暴每 0.25 秒对周围 600 码造成魔法伤害。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 30, .mana = 100, .range = K.r_r, .radius = K.r_rad, .dtype = .magic, .windup = 0, .recover = 0 },
    },
};

const qt = .{ .fear = [5]f32{ 1.0, 1.25, 1.5, 1.75, 2.0 }, .pct = [5]f32{ 0.04, 0.045, 0.05, 0.055, 0.06 }, .min = [5]f32{ 40, 60, 80, 100, 120 } };
const wt = .{ .cd = [5]f32{ 10, 9, 8.5, 8, 8 }, .dps = [5]f32{ 60, 90, 120, 150, 180 }, .fin = [5]f32{ 15, 22.5, 30, 37.5, 45 }, .miss = [5]f32{ 0.12, 0.14, 0.17, 0.19, 0.22 }, .heal = [5]f32{ 0.25, 0.325, 0.40, 0.475, 0.55 } };
const e_slow_tbl = [5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 };
const r_tick_tbl = [3]f32{ 37.5, 62.5, 87.5 };
fn findMarker(b: *const c.comp.Buffs, src: c.Entity, tag: f32) ?*const c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    return null;
}
fn setMarker(b: *c.comp.Buffs, src: c.Entity, tag: f32, dur: f32) void {
    var changed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
        if (dur > 0) {
            x.time = dur;
            x.dur = 0;
            return;
        }
        x.* = .{};
        changed = true;
    };
    if (changed) b.settle();
    if (dur > 0) b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = src });
}
fn clearWTetherFor(g: *c.Game, e: c.Entity, target: c.Entity) void {
    for (&g.fields.list) |*f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 1 and f.target.eql(target)) {
        f.* = .{};
    };
}
fn clearWState(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    h.kit.dyn.u[5] = 0;
    if (c.buf(g, e)) |b| setMarker(b, e, T.w_tick, 0);
    g.fields.clearSlot(g, e, 1);
    var q = g.w.query(&.{.buffs});
    while (q.next()) |r| setMarker(r.get(.buffs), e, T.w_tether, 0);
}
fn breakDisguise(u: *c.comp.Unit, h: *c.comp.Hero, b: *c.comp.Buffs, e: c.Entity) void {
    if (h.kit.dyn.u[1] != 0) {
        h.kit.dyn.u[1] = 0;
        if (u.stealth == .camouflage) u.stealth = .none;
        const cur = if (findMarker(b, e, T.ambush)) |m| m.time else 0;
        if (cur < 0.15) setMarker(b, e, T.ambush, 0.15);
    }
    h.kit.dyn.u[0] = 0;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0) return 65;
    if (slot == 3) return 100;
    if (slot > 3) return 0;
    return c.manaLinear(h.rank[slot], if (slot == 1) 60 else 40, 5);
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (slot == 1) return !c.nearestEnemy(g, e, c.posOf(g, e), K.w_acq).isNone();
    if (slot == 0) return !c.nearestEnemy(g, e, c.posOf(g, e), K.q_r + 100).isNone();
    return true;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const u = c.unit(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    breakDisguise(u, h, b, e);
    if (h.kit.dyn.u[4] != 0) setMarker(b, e, T.ambush, 1.25);
    if (slot == 2) h.kit.dyn.f[2] = 1.0;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const u = c.unit(g, e) orelse return;
    const h = c.hero(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    h.kit.dyn.u[1] = 0;
    if (u.stealth == .camouflage) u.stealth = .none;
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.u[3] = 0;
    h.kit.dyn.u[4] = 0;
    setMarker(b, e, T.combat, 2.0);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const b = c.buf(g, src) orelse return;
    setMarker(b, src, T.combat, 2.0);
    if (flags.ability and h.kit.dyn.u[4] != 0) {
        setMarker(b, src, T.ambush, 0.05);
        _ = c.applyCc(g, src, dst, .fear, qt.fear[c.rankIdx(h.rank[0], 5)], 0.30);
    }
    const q_proj = h.kit.dyn.ent[0];
    if (flags.ability and !q_proj.isNone() and dst.eql(h.kit.dyn.ent[1])) if (g.w.get(q_proj, .proj) == null or c.posOf(g, q_proj).dist(c.posOf(g, dst)) <= K.q_spd * c.dt + 2.0) {
        const fdur = h.kit.dyn.f[0];
        if (h.kit.dyn.f[1] == 0.0) _ = c.applyCc(g, src, dst, .fear, fdur, 0.30);
        _ = c.applyCc(g, src, dst, .slow, fdur, 0.90);
        h.kit.dyn.ent[0] = .none;
        h.kit.dyn.ent[1] = .none;
        h.kit.dyn.f[0] = 0;
        h.kit.dyn.f[1] = 0;
    };
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    const u = c.unit(g, e) orelse return false;
    const b = c.buf(g, e) orelse return false;
    breakDisguise(u, h, b, e);
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 1) {
        h.kit.dyn.channel = .{};
        clearWState(g, e, h);
    }
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot == 1) {
        if (h.kit.dyn.u[5] > 0) {
            if (c.buf(g, e)) |b| if (!c.effect.blocksCast(b)) {
                h.kit.dyn.u[5] = 1;
                tickWDrain(g, e, h);
                return;
            };
            clearWState(g, e, h);
        }
    } else if (slot == 3) {
        h.kit.dyn.u[7] = 0;
        const b = c.buf(g, e) orelse return;
        if (c.effect.blocksCast(b) or g.aliveUnit(e) == null) return;
        const pos = c.pos(g, e) orelse return;
        const delta = cursor.sub(pos.p);
        const dst = g.nav.snap(pos.p.add(delta.norm().mul(@min(delta.len(), K.r_r))));
        pos.p = dst;
        pos.prev = dst;
        if (c.mov(g, e)) |m| m.moving = false;
        g.fields.clearSlot(g, e, 3);
        _ = c.spawnZone(g, e, dst, K.r_rad, 20.0 * K.r_dt, .{ .slot = 3, .follow_owner = true });
        g.emit(.{ .area = .{ .p = dst, .dir = delta.angle(), .radius = K.r_rad, .a = &def.abilities[3], .src = e } });
        h.kit.dyn.u[6] = 20;
        tickCrowstorm(g, e, h);
    }
}
fn tickWDrain(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const st = c.st(g, e) orelse return;
    const pos = c.posOf(g, e);
    const ri = c.rankIdx(h.rank[1], 5);
    const tick_base = (wt.dps[ri] + 0.45 * st.ap) * K.w_dt;
    const is_final = h.kit.dyn.u[5] == 1;
    var alive_tethers: u8 = 0;
    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const tb = r.get(.buffs);
        if (findMarker(tb, e, T.w_tether) == null) continue;
        const tu = r.get(.unit);
        const tp = r.get(.pos).p;
        if (!tu.alive or tp.dist(pos) > K.w_tether + tu.radius) {
            setMarker(tb, e, T.w_tether, 0);
            clearWTetherFor(g, e, r.e);
            continue;
        }
        alive_tethers += 1;
        tu.reveal = @max(tu.reveal, 0.35);
        const cap: f32 = if (tu.kind.wild()) 400.0 else 1e9;
        const dm: f32 = if (tu.kind == .hero) 1.0 else if (tu.kind.wild()) 1.35 else 0.50;
        const hr: f32 = if (tu.kind == .hero) wt.heal[ri] else if (tu.kind.wild()) 0.45 else 0.15;
        var dmg = @min(cap, tick_base * dm);
        if (is_final) {
            const hp = r.get(.health);
            dmg += @min(cap, (wt.fin[ri] + 0.1125 * st.ap + wt.miss[ri] * @max(0.0, hp.max - hp.hp)) * dm);
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 160, .a = &def.abilities[1], .src = e } });
        }
        g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.healUnit(g, e, e, dmg * hr);
        if (is_final) {
            setMarker(tb, e, T.w_tether, 0);
            clearWTetherFor(g, e, r.e);
        }
    }
    if (h.kit.dyn.u[5] > 0) h.kit.dyn.u[5] -= 1;
    if (is_final or alive_tethers == 0) {
        clearWState(g, e, h);
        h.kit.dyn.channel = .{};
        h.cd[1] *= 0.40;
    } else if (c.buf(g, e)) |b| setMarker(b, e, T.w_tick, K.w_dt);
}
fn tickCrowstorm(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.kit.dyn.u[6] == 0) return;
    const st = c.st(g, e) orelse return;
    _ = c.circleHit(g, e, c.posOf(g, e), K.r_rad, &def.abilities[3], r_tick_tbl[c.rankIdx(h.rank[3], 3)] + 0.12 * st.ap, .{}, .{});
    h.kit.dyn.u[6] -= 1;
    if (h.kit.dyn.u[6] > 0) {
        if (c.buf(g, e)) |b| setMarker(b, e, T.r_tick, K.r_dt);
    } else g.fields.clearSlot(g, e, 3);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const b = c.buf(ctx.g, ctx.e) orelse return;
    if (ctx.h.kit.dyn.u[4] != 0) setMarker(b, ctx.e, T.ambush, 0.25);
    breakDisguise(u, ctx.h, b, ctx.e);
    if (ctx.slot == 0) {
        const ri = c.rankIdx(ctx.spell.rank, 5);
        var target = c.nearestEnemy(ctx.g, ctx.e, ctx.cursor, 240);
        if (target.isNone() or c.posOf(ctx.g, target).dist(pos) > K.q_r + 80) target = c.nearestEnemy(ctx.g, ctx.e, pos, K.q_r);
        if (target.isNone()) return;
        const thp = c.hp(ctx.g, target) orelse return;
        const tb = c.buf(ctx.g, target) orelse return;
        const already_feared = tb.has(.fear);
        const raw = @max(qt.min[ri], thp.hp * (qt.pct[ri] + 0.0003 * ctx.stats.ap));
        ctx.h.kit.dyn.ent[0] = c.spawnHoming(ctx.g, ctx.e, target, ctx.spell.def, if (already_feared) raw * 2.0 else raw, .{ .start = pos.add(c.dirTo(pos, c.posOf(ctx.g, target)).mul(u.radius)), .speed = K.q_spd, .dtype = .magic, .size = 32 });
        ctx.h.kit.dyn.ent[1] = target;
        ctx.h.kit.dyn.f[0] = qt.fear[ri];
        ctx.h.kit.dyn.f[1] = if (already_feared) 1.0 else 0.0;
    } else if (ctx.slot == 1) {
        ctx.h.cd[1] = wt.cd[c.rankIdx(ctx.spell.rank, 5)] * 100.0 / (100.0 + ctx.stats.haste);
        ctx.h.cd_max[1] = ctx.h.cd[1];
        clearWState(ctx.g, ctx.e, ctx.h);
        const targets = c.effect.queryCircle(ctx.g, ctx.e, u.team, pos, K.w_acq, .{});
        if (targets.len == 0) return;
        for (targets.slice()) |dst| {
            if (c.buf(ctx.g, dst)) |tb| setMarker(tb, ctx.e, T.w_tether, 2.15);
            const tu = c.unit(ctx.g, dst);
            if (tu) |tunit| tunit.reveal = @max(tunit.reveal, 0.5);
            if (ctx.g.fields.spawnTether(ctx.e, dst, u.team, pos, K.w_tether + (if (tu) |tunit| tunit.radius else 65.0), 3.0, 0, .magic)) |idx| {
                ctx.g.fields.list[idx].follow_owner = true;
                ctx.g.fields.list[idx].slot = 1;
                ctx.g.fields.list[idx].resolve_pull = false;
            }
        }
        ctx.h.kit.dyn.u[5] = 8;
        c.startChannel(ctx.h, 1, 2.0, ctx.cursor, .none, false);
        setMarker(b, ctx.e, T.w_tick, K.w_dt);
    } else if (ctx.slot == 2) {
        const delta = ctx.cursor.sub(pos);
        const dir_v = delta.norm();
        const center = pos.add(dir_v.mul(@min(delta.len(), K.e_r)));
        const targets = c.effect.queryCircle(ctx.g, ctx.e, u.team, center, K.e_rad, .{});
        for (targets.slice()) |dst| if (c.posOf(ctx.g, dst).dist(center) <= K.e_ctr + c.radiusOf(ctx.g, dst)) {
            _ = c.applyCc(ctx.g, ctx.e, dst, .silence, 1.25, 0);
        };
        _ = c.strikeList(ctx.g, ctx.e, targets, ctx.spell.def, ctx.dmg, .{ .kind = .slow, .dur = 1.25, .amt = e_slow_tbl[c.rankIdx(ctx.spell.rank, 5)] });
        ctx.g.emit(.{ .area = .{ .p = center, .dir = dir_v.angle(), .radius = K.e_rad, .a = ctx.spell.def, .src = ctx.e } });
    } else if (ctx.slot == 3) {
        ctx.h.kit.dyn.u[7] = 1;
        c.startChannel(ctx.h, 3, K.r_chan, ctx.cursor, .none, false);
        if (ctx.h.kit.dyn.u[4] != 0) setMarker(b, ctx.e, T.ambush, K.r_chan + 0.10);
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = c.unit(g, e) orelse return;
    if (!u.alive) {
        clearWState(g, e, h);
        g.fields.clearSlot(g, e, 3);
        for ([_]usize{ 0, 1, 3, 4, 6, 7 }) |i| h.kit.dyn.u[i] = 0;
        h.kit.dyn.ent[0] = .none;
        h.kit.dyn.ent[1] = .none;
        h.kit.dyn.f[2] = 0;
        return;
    }
    const b = c.buf(g, e) orelse return;
    const hp = c.hp(g, e) orelse return;
    const m = c.mov(g, e) orelse return;
    const at = c.atk(g, e) orelse return;
    if (!h.kit.dyn.ent[0].isNone() and g.w.get(h.kit.dyn.ent[0], .proj) == null) {
        h.kit.dyn.ent[0] = .none;
        h.kit.dyn.ent[1] = .none;
    }
    if (h.kit.dyn.f[2] != 0) {
        h.kit.dyn.f[2] = 0;
        if (h.cast.slot == 2 and h.cast.t > 0) {
            const p = c.posOf(g, e);
            const delta = h.cast.at.sub(p);
            g.fx(p.add(delta.norm().mul(@min(delta.len(), K.e_r))), .{ .kind = .telegraph_crescent, .dur = h.cast.t + c.dt, .radius = K.e_rad, .width = 160.0, .inner = K.e_ctr, .dir = delta.angle(), .team = u.team, .color = c.style.vfx_pal.blood });
        }
    }
    if (h.ward_charges < h.kit.dyn.u[2] and h.level >= 6) _ = c.spawnZone(g, e, c.posOf(g, e), 900.0, 6.0, .{ .tag = 71 });
    h.kit.dyn.u[2] = h.ward_charges;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.tag == 71 and f.owner.eql(e) and f.left > 0) {
        var q = g.w.query(&.{ .unit, .pos });
        while (q.next()) |r| if (r.get(.unit).alive and r.get(.unit).team != u.team and r.get(.pos).p.dist(f.p) <= f.radius) {
            r.get(.unit).reveal = @max(r.get(.unit).reveal, 0.25);
        };
    };
    const acting = m.moving or m.dash_t > 0 or h.cast.slot < 4 or at.windup > 0 or h.kit.dyn.channel.active or h.kit.dyn.u[6] > 0 or findMarker(b, e, T.combat) != null or c.effect.blocksCast(b);
    const stand_target: u8 = @intCast(@min(250, @as(u32, @intFromFloat(@round(2.0 / c.dt)))));
    if (acting) {
        h.kit.dyn.u[0] = 0;
        if (h.kit.dyn.u[1] != 0) {
            h.kit.dyn.u[1] = 0;
            if (u.stealth == .camouflage) u.stealth = .none;
        }
    } else {
        if (h.kit.dyn.u[0] < stand_target) h.kit.dyn.u[0] += 1;
        if (h.kit.dyn.u[0] >= stand_target) {
            h.kit.dyn.u[1] = 1;
            u.stealth = .camouflage;
        }
    }
    const ooc = (g.time - hp.last_hit >= 2.0) and (findMarker(b, e, T.combat) == null);
    if (ooc and !g.seen(e, 1 - u.team)) {
        if (h.kit.dyn.u[3] < stand_target) h.kit.dyn.u[3] += 1;
    } else h.kit.dyn.u[3] = 0;
    if (h.kit.dyn.u[1] != 0 or h.kit.dyn.u[3] >= stand_target) h.kit.dyn.u[4] = 1 else if (findMarker(b, e, T.ambush) == null) h.kit.dyn.u[4] = 0;
    if (h.kit.dyn.u[5] > 0) {
        if (!h.kit.dyn.channel.active or h.kit.dyn.channel.slot != 1 or c.effect.blocksCast(b)) {
            h.kit.dyn.channel = .{};
            clearWState(g, e, h);
        } else if (findMarker(b, e, T.w_tick) == null) tickWDrain(g, e, h);
    }
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3 and c.effect.blocksCast(b)) {
        h.kit.dyn.channel = .{};
        h.kit.dyn.u[7] = 0;
    }
    if (h.kit.dyn.u[6] > 0 and findMarker(b, e, T.r_tick) == null) tickCrowstorm(g, e, h);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.h.kit.dyn.channel.active) return false;
    if (ctx.slot == 3) return if (ctx.ehp.hp < ctx.ehp.max * 0.9 or ctx.dist <= 750) c.aiLead(ctx, K.r_r + 300, 0.3) else false;
    if (ctx.slot == 0) return c.aiTarget(ctx, K.q_r);
    if (ctx.slot == 2) return c.aiLead(ctx, K.e_r, 0.15);
    if (ctx.slot == 1) return c.aiSelf(ctx, K.w_acq * 0.9);
    return c.standardAiCombo(ctx);
}

fn hasSlotField(g: *c.Game, owner: c.Entity, kind: c.field.Kind, slot: u8) bool {
    for (g.fields.list) |f| if (f.kind == kind and f.owner.eql(owner) and f.slot == slot and (kind != .tether or !f.resolve_pull)) return true;
    return false;
}
test "fiddlesticks: effigy disguise, Q double damage on feared, E silence center, W drain & refund, R storm" {
    var r = try c.Rig.init(.fiddlesticks);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    r.foeAt(6700, 7000);
    r.run(2.2);
    try c.std.testing.expect(h.kit.dyn.u[1] == 1 and c.unit(r.g, r.me).?.stealth == .camouflage and h.kit.dyn.u[4] == 1);
    var hp0 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.1);
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_crescent and fr.get(.fx).inner == K.e_ctr) break;
    } else return error.TestUnexpectedResult;
    r.run(0.4);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .silence) and r.hasBuff(r.foe, .fear));
    hp0 = r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.run(0.6);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .slow));
    c.hp(r.g, r.me).?.hp -= 400;
    const p_hp0 = r.myHp();
    hp0 = r.foeHp(r.foe);
    r.fullMp();
    r.cast(1, r.foePos());
    r.run(0.4);
    try c.std.testing.expect(hasSlotField(r.g, r.me, .tether, 1));
    r.run(2.2);
    try c.std.testing.expect(r.myHp() > p_hp0 and r.foeHp(r.foe) < hp0 and h.cd[1] < 4.0);
    r.fullMp();
    hp0 = r.foeHp(r.foe);
    r.cast(3, .{ .x = 6750, .y = 7000 });
    r.run(0.5);
    try c.std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[7]);
    r.run(2.0);
    try c.std.testing.expect(h.kit.dyn.u[7] == 0 and r.myPos().dist(.{ .x = 6750, .y = 7000 }) < 100 and r.foeHp(r.foe) < hp0 and hasSlotField(r.g, r.me, .ground_zone, 3));
}

const c = @import("common.zig");

const K = .{ .t_dur = @as(f32, 5.0), .d_ent = @as(usize, 3), .grey_hp = @as(usize, 4), .grey_del = @as(usize, 5), .q_flt = @as(usize, 7), .wr_ign = @as(usize, 8), .d_vis = @as(usize, 3), .d_en = @as(usize, 4), .d_rk = @as(usize, 5), .w_ph = @as(usize, 6), .e_sh = @as(usize, 7), .q_w = @as(f32, 70.0), .q_spd = @as(f32, 2600.0), .w_r = @as(f32, 275.0), .w_dive = @as(f32, 1.25), .e_dur = @as(f32, 2.5), .r_carry = @as(f32, 3.0), .r_stun = @as(f32, 1.5), .r_ms = @as(f32, 0.001) };

pub const def: c.data.HeroDef = .{
    .name = "塔姆",
    .title = "河流之王",
    .role = "坦克 · 辅助",
    .lore = "潜行于水脉深处的贪婪巨兽，以厚重鳞甲吞噬伤害，并用巨舌与深渊潜行主宰战局。",
    .passive = .{ "品味", "普攻与舌头打击为敌人叠加最多3层持续5秒的品味，每次攻击附加随等级、法强和额外生命值提升的魔法伤害；满3层时可吞噬敌方英雄。" },
    .base = .{ .hp = 640, .mp = 325, .hp_regen = 6.5, .mp_regen = 8.0, .ad = 56, .armor = 39, .mr = 32, .attack_speed = 0.658, .ms = 335, .range = 175 },
    .per = .{ .hp = 103, .mp = 50, .hp_regen = 0.55, .mp_regen = 1.0, .ad = 3.2, .armor = 4.7, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .heartsteel, .steelcaps, .sunfire_aegis, .spirit_visage, .unending_despair, .jaksho },
    .abilities = .{
        .{ .name = "舌头打击", .desc = "吐出长舌伤害并减速首个命中的敌人50%（2秒），叠加品味并命中英雄时回复自身已损失生命值。", .kind = .special, .style = .bolt_magic, .cd = 7, .cd_per = 0.5, .mana = 50, .dmg = 75, .dmg_per = 45, .ap = 1.0, .dtype = .magic, .range = 900, .radius = K.q_w, .windup = 0.25, .recover = 0.1, .cc = .slow, .cc_amt = 0.50, .cc_dur = 2.0 },
        .{ .name = "深渊潜行", .desc = "短暂蓄力潜入地下并突现于目标地点，击飞周围敌人1秒并造成魔法伤害；命中英雄返还40%-50%冷却。", .kind = .special, .style = .dash_strike, .cd = 21, .cd_per = 1, .mana = 60, .dmg = 100, .dmg_per = 35, .ap = 1.5, .dtype = .magic, .range = 1000, .radius = K.w_r, .windup = 0.1, .recover = 0.1, .cc = .knockup, .cc_dur = 1.0 },
        .{ .name = "厚皮", .desc = "被动：将所受伤害的15%-47%（附近有多名敌方英雄时为42%-50%）储存为灰色生命值并在脱战后回复。主动：将灰色生命值转化为护盾。", .kind = .special, .style = .buff_shield, .cd = 3, .mana = 0, .shield_per = 1.0, .buff_dur = K.e_dur },
        .{ .name = "吞噬", .desc = "吞噬一名友方英雄（提供护盾）或满3层品味的敌方英雄（最多3秒），再次施放将其吐出，对敌人造成魔法伤害并眩晕1.5秒。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 100, .dmg_per = 150, .dtype = .magic, .range = 250, .windup = 0.15, .recover = 0.1, .cc = .stun, .cc_dur = K.r_stun },
    },
};

fn passivePerStack(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return c.effect.levelLerp(h.level, 6.0, 48.0) + 0.015 * st.ap + 0.045 * @max(0.0, st.hp - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1))));
}
fn clearTasteSlot(d: *c.kits.DynState, i: usize) void {
    d.ent[i] = .none;
    d.u[i] = 0;
    d.f[i] = 0;
}
fn clearDevour(d: *c.kits.DynState) void {
    d.ent[K.d_ent] = .none;
    d.u[K.d_vis..6].* = .{ 0, 0, 0 };
}
fn snapUnit(g: *c.Game, target: c.Entity, p: c.Vec2, clear_order: bool) void {
    if (c.pos(g, target)) |tp| {
        tp.p = p;
        tp.prev = p;
    }
    if (c.mov(g, target)) |tm| c.movement.stop(tm);
    if (clear_order) if (c.ord(g, target)) |to| {
        to.* = .{};
    };
}
fn getStacks(h: *const c.comp.Hero, target: c.Entity) u8 {
    if (target.isNone()) return 0;
    const d = c.dynConst(h);
    for (0..3) |i| if (d.ent[i].eql(target) and d.f[i] > 0) return d.u[i];
    return 0;
}
fn syncTasteBuff(g: *c.Game, src: c.Entity, target: c.Entity, stacks: u8) void {
    const bf = c.buf(g, target) orelse return;
    var found = false;
    for (&bf.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value >= 0.5 and x.value <= 3.5) {
        if (stacks == 0 or found) x.* = .{} else {
            x.* = .{ .kind = .stats, .value = @floatFromInt(stacks), .time = K.t_dur, .dur = K.t_dur, .src = src };
            found = true;
        }
    };
    if (stacks > 0 and !found) bf.add(.{ .kind = .stats, .value = @floatFromInt(stacks), .time = K.t_dur, .dur = K.t_dur, .src = src }) else bf.settle();
}
fn addStack(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) u8 {
    if (target.isNone()) return 0;
    const d = c.dyn(h);
    var oldest_idx: usize = 0;
    var oldest_t: f32 = c.std.math.floatMax(f32);
    const idx = for (0..3) |i| {
        if (d.ent[i].eql(target) and d.f[i] > 0) {
            d.u[i] = @min(@as(u8, 3), d.u[i] +| 1);
            break i;
        }
        const t_score: f32 = if (d.ent[i].isNone() or d.f[i] <= 0) -1.0 else d.f[i];
        if (t_score < oldest_t) {
            oldest_t = t_score;
            oldest_idx = i;
        }
    } else blk: {
        if (!d.ent[oldest_idx].isNone() and !d.ent[oldest_idx].eql(target) and d.f[oldest_idx] > 0) syncTasteBuff(g, src, d.ent[oldest_idx], 0);
        d.ent[oldest_idx] = target;
        d.u[oldest_idx] = 1;
        break :blk oldest_idx;
    };
    d.f[idx] = K.t_dur;
    syncTasteBuff(g, src, target, d.u[idx]);
    return d.u[idx];
}
fn findDevourTarget(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, cursor: c.Vec2) c.Entity {
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (r.e.eql(e) or !u.alive or c.kits.realmIsolated(g, e, r.e) or r.get(.pos).p.dist(my_pos) - u.radius > def.abilities[3].range) continue;
        if ((u.team != my_team and (!g.targetable(r.e, my_team) or getStacks(h, r.e) < 3)) or r.get(.pos).p.dist(cursor) >= best_score) continue;
        best_score = r.get(.pos).p.dist(cursor);
        best = r.e;
    }
    return best;
}
fn finishDevour(g: *c.Game, e: c.Entity, h: *c.comp.Hero, spit_at: ?c.Vec2) void {
    const d = c.dyn(h);
    const full_cd = d.recast.full_cd;
    d.recast.reset();
    if (spit_at) |cursor| spitOut(g, e, h, cursor) else clearDevour(d);
    h.cd[3] = full_cd;
    h.cd_max[3] = @max(1.0, full_cd);
}
fn spitOut(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2) void {
    const d = c.dyn(h);
    const target = d.ent[K.d_ent];
    const is_enemy = d.u[K.d_en] != 0;
    const rank_f: f32 = @floatFromInt(@max(@as(u8, 1), d.u[K.d_rk]) - 1);
    clearDevour(d);
    if (target.isNone() or g.aliveUnit(target) == null) return;
    if (c.buf(g, target)) |tb| {
        tb.remove(.stasis);
        tb.remove(.suppress);
        if (!is_enemy) {
            for (&tb.list) |*x| if (x.kind == .ms and x.src.eql(e) and @abs(x.value - K.r_ms) < 0.0005) {
                x.* = .{};
            };
            tb.settle();
        }
    }
    const my_pos = c.posOf(g, e);
    const dir = if (cursor.dist(my_pos) > 5.0) c.dirTo(my_pos, cursor) else c.Vec2.fromAngle(if (c.pos(g, e)) |p| p.face else 0);
    var spit_p = my_pos.add(dir.mul(160.0));
    if (!g.nav.walkable(spit_p)) spit_p = g.nav.snap(my_pos.add(dir.mul(80.0)));
    spit_p = c.kits.clampPos(g, target, spit_p);
    snapUnit(g, target, spit_p, false);
    if (is_enemy) {
        d.f[K.wr_ign] = 0.06;
        g.hit(.{ .src = e, .dst = target, .amount = 100.0 + 150.0 * rank_f + 0.15 * (if (c.hp(g, target)) |hp| hp.max else 0), .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
        _ = c.applyCc(g, e, target, .stun, K.r_stun, 0);
    } else shieldUnitWithSrc(g, e, target, 650.0 + 150.0 * rank_f + (if (c.st(g, e)) |st| st.ap else 0), 5.5);
    g.emit(.{ .area = .{ .p = my_pos.add(dir.mul(45.0)), .dir = dir.angle(), .radius = 120, .a = &def.abilities[3], .src = e, .variant = if (is_enemy) 5 else 4 } });
    g.emit(.{ .area = .{ .p = spit_p, .dir = dir.angle(), .radius = 160, .a = &def.abilities[3], .src = e, .variant = if (is_enemy) 3 else 2 } });
}
fn shieldUnitWithSrc(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = c.buf(g, dst) orelse return;
    b.add(.{ .kind = .shield, .value = amount * (if (c.hero(g, dst)) |dh| c.items.shieldAmp(dh) else 1.0), .time = dur, .dur = dur, .src = src });
    if (c.hp(g, dst)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| total += if (x.kind == .shield and x.value > 0 and x.time > 0) x.value else 0;
        hp.shield = total;
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4 or (slot == 3 and c.dynConst(h).recast.active())) return 0;
    return c.manaLinear(h.rank[slot], ([4]f32{ 50, 60, 0, def.abilities[3].mana })[slot], ([4]f32{ -4, 15, 0, 0 })[slot]);
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).recast.active() and c.dynConst(h).u[K.d_en] != 0) s.ms *= 0.60;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const st = c.st(g, e) orelse return .{};
    return .{ .magic_bonus = passivePerStack(h, st.*) * @as(f32, @floatFromInt(@max(@as(u8, 1), getStacks(h, target)))), .hit_style = .sunder };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (g.aliveUnit(target) != null) if (c.unit(g, target)) |tu| if (!tu.kind.structure()) {
        _ = addStack(g, e, h, target);
    };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (tu.kind.structure() or !flags.ability or flags.proc or d.f[K.q_flt] <= 0 or d.f[K.wr_ign] > 0) return;
    d.f[K.q_flt] = 0;
    const bonus = passivePerStack(h, (c.st(g, src) orelse return).*) * @as(f32, @floatFromInt(addStack(g, src, h, dst)));
    if (bonus > 0) g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = def.abilities[0].style });
    _ = c.spawnHoming(g, src, src, null, 0, .{ .start = c.posOf(g, dst), .speed = K.q_spd * 1.15, .dtype = .magic, .flags = .{}, .color = def.abilities[0].color, .size = K.q_w * 0.7, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 0, .vfx_variant = 1 });
    if (tu.kind == .hero) {
        if (c.hp(g, src)) |my_hp| {
            const r_idx: f32 = @floatFromInt(h.rank[0] -| 1);
            _ = c.healUnit(g, src, src, 10.0 + 5.0 * r_idx + (0.05 + 0.005 * r_idx) * @max(0.0, my_hp.max - my_hp.hp));
        }
        g.emit(.{ .area = .{ .p = c.posOf(g, src), .dir = if (c.pos(g, src)) |sp| sp.face else 0, .radius = 90, .a = &def.abilities[0], .src = src, .variant = 1 } });
    }
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, _: c.data.DamageType) void {
    if (h.rank[2] == 0 or dealt <= 0) return;
    const pos = c.posOf(g, e);
    var nearby: u8 = 0;
    for (g.heroes[1 - c.teamOf(g, e)]) |fe| nearby += @intFromBool(g.aliveUnit(fe) != null and c.posOf(g, fe).dist(pos) <= 800.0);
    const r_idx: f32 = @floatFromInt(h.rank[2] -| 1);
    const d = c.dyn(h);
    d.f[K.grey_hp] = @min(max_hp, d.f[K.grey_hp] + dealt * (if (nearby >= 2) 0.42 + 0.02 * r_idx else 0.15 + 0.08 * r_idx));
    d.f[K.grey_del] = 4.0;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return switch (slot) {
        2 => h.rank[2] > 0 and c.dynConst(h).f[K.grey_hp] > 1.0,
        3 => c.dynConst(h).recast.active() or !findDevourTarget(g, e, h, cursor orelse c.posOf(g, e)).isNone(),
        else => true,
    };
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 3 or !c.dyn(h).recast.active()) return false;
    finishDevour(g, e, h, cursor);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            d.f[K.q_flt] = 0.50;
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .speed = K.q_spd, .range = ctx.spell.def.range, .width = K.q_w, .pierce = false, .size = K.q_w, .vfx_slot = 0, .hit_style = ctx.spell.def.style });
        },
        1 => {
            const delta = ctx.cursor.sub(my_pos);
            const raw_len = delta.len();
            const ldir = if (raw_len < 1e-5) c.Vec2.init(1, 0) else delta.mul(1.0 / raw_len);
            var dist = @min(raw_len, c.manaLinear(ctx.spell.rank, ctx.spell.def.range, 50.0));
            while (dist > 25.0 and !ctx.g.nav.walkable(my_pos.add(ldir.mul(dist)))) dist -= 25.0;
            const cand = my_pos.add(ldir.mul(dist));
            const landing = if (ctx.g.nav.walkable(cand)) cand else ctx.g.nav.snap(cand);
            ctx.g.fx(landing, .{ .kind = .telegraph_ring, .dur = K.w_dive, .radius = K.w_r, .team = my_team, .color = ctx.spell.def.color });
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, landing, K.w_r, K.w_dive, .{ .slot = 1, .charge_dur = K.w_dive * 0.48 });
            d.u[K.w_ph] = 1;
            c.startChannel(ctx.h, 1, K.w_dive, landing, .none, false);
        },
        2 => if (d.f[K.grey_hp] > 0) {
            const amt = d.f[K.grey_hp];
            d.f[K.grey_hp] = 0;
            d.u[K.e_sh] = 1;
            shieldUnitWithSrc(ctx.g, ctx.e, ctx.e, amt, K.e_dur);
        },
        3 => {
            const target = findDevourTarget(ctx.g, ctx.e, ctx.h, ctx.cursor);
            if (target.isNone()) {
                ctx.h.cd[3] = 0;
                ctx.h.mp = @min(ctx.stats.mp, ctx.h.mp + ctx.spell.def.mana);
                return;
            }
            const is_enemy = c.teamOf(ctx.g, target) != my_team;
            if (is_enemy) {
                for (0..3) |i| if (d.ent[i].eql(target)) clearTasteSlot(d, i);
                syncTasteBuff(ctx.g, ctx.e, target, 0);
            }
            d.ent[K.d_ent] = target;
            d.u[K.d_vis..6].* = .{ if (is_enemy) 2 else 1, @intFromBool(is_enemy), ctx.spell.rank };
            if (c.buf(ctx.g, target)) |tb| {
                tb.add(.{ .kind = .stasis, .time = K.r_carry + 0.5, .src = ctx.e });
                if (is_enemy) tb.add(.{ .kind = .suppress, .time = K.r_carry + 0.5, .src = ctx.e }) else tb.add(.{ .kind = .ms, .value = K.r_ms, .time = K.r_carry + 0.5, .dur = K.r_carry + 0.5, .src = ctx.e });
            }
            const full_cd = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
            d.recast.arm(full_cd, K.r_carry, 2);
            ctx.h.cd[3] = 0;
            ctx.h.cd_max[3] = @max(1.0, full_cd);
            ctx.g.emit(.{ .area = .{ .p = my_pos.lerp(c.posOf(ctx.g, target), 0.85), .dir = if (c.pos(ctx.g, ctx.e)) |p| p.face else 0, .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = @intFromBool(is_enemy) } });
            snapUnit(ctx.g, target, my_pos, true);
        },
        else => {},
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot != 1) return;
    const st = c.st(g, e) orelse return;
    const a = &def.abilities[1];
    const rank = @max(@as(u8, 1), h.rank[1]);
    const landing = c.kits.clampPos(g, e, g.nav.snap(cursor));
    const d = c.dyn(h);
    d.u[K.w_ph] = 0;
    g.fields.clearSlot(g, e, 1);
    snapUnit(g, e, landing, false);
    if (d.recast.active() and !d.ent[K.d_ent].isNone()) snapUnit(g, d.ent[K.d_ent], landing, false);
    const dmg = a.damage(rank, st.*);
    var hero_hits: u8 = 0;
    d.f[K.wr_ign] = 0.06;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), landing, K.w_r, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.applyCc(g, e, dst, .knockup, 1.0, 0);
        _ = addStack(g, e, h, dst);
        if (c.unit(g, dst)) |tu| hero_hits +|= @intFromBool(tu.kind == .hero);
    }
    if (hero_hits > 0) h.cd[1] *= @max(0.0, 1.0 - (0.40 + 0.025 * @as(f32, @floatFromInt(rank - 1))));
    g.emit(.{ .area = .{ .p = landing, .dir = if (c.pos(g, e)) |p| p.face else 0, .radius = K.w_r, .a = a, .src = e } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.f[K.q_flt], c.dt);
    c.tickDown(&d.f[K.wr_ign], c.dt);
    if (d.channel.active and d.channel.slot == 1) d.u[K.w_ph] = if (d.channel.dur - d.channel.t >= 0.55) 2 else 1 else if (d.u[K.w_ph] != 0) {
        d.u[K.w_ph] = 0;
        g.fields.clearSlot(g, e, 1);
    }
    if (d.u[K.e_sh] != 0 and !(if (c.buf(g, e)) |bf| bf.has(.shield) else false)) d.u[K.e_sh] = 0;
    for (0..3) |i| {
        if (d.ent[i].isNone()) continue;
        if (g.aliveUnit(d.ent[i]) == null) clearTasteSlot(d, i) else if (c.tickWindow(&d.f[i])) {
            syncTasteBuff(g, e, d.ent[i], 0);
            clearTasteSlot(d, i);
        }
    }
    if (d.f[K.grey_del] > 0) c.tickDown(&d.f[K.grey_del], c.dt) else if (d.f[K.grey_hp] > 0) if (c.hp(g, e)) |hp| {
        const decay = @min(d.f[K.grey_hp], hp.max * 0.15 * c.dt);
        d.f[K.grey_hp] -= decay;
        _ = c.healUnit(g, e, e, decay * (0.45 + 0.1375 * @as(f32, @floatFromInt(h.rank[2] -| 1))));
    };
    if (d.recast.active()) {
        const target = d.ent[K.d_ent];
        if (target.isNone() or g.aliveUnit(target) == null) finishDevour(g, e, h, null) else {
            const my_pos = c.posOf(g, e);
            snapUnit(g, target, my_pos, true);
            if (d.recast.tick(c.dt)) |full_cd| {
                spitOut(g, e, h, my_pos.add(c.Vec2.fromAngle(if (c.pos(g, e)) |p| p.face else 0).mul(160.0)));
                h.cd[3] = full_cd;
                h.cd_max[3] = @max(1.0, full_cd);
            }
        }
    }
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).u[K.w_ph] = 0;
    c.dyn(h).u[K.e_sh] = 0;
    g.fields.clearSlot(g, e, 1);
    if (c.dyn(h).recast.active()) finishDevour(g, e, h, c.posOf(g, e));
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, ctx.a.range * 0.9, 0.15),
        1 => c.aiBand(ctx, ctx.st.range + 100, ctx.a.range * 0.9, ctx.tp.add(ctx.vel.mul(0.35))),
        2 => d.f[K.grey_hp] > my_hp.max * 0.12 and my_hp.hp < my_hp.max * 0.75 and ctx.cast(ctx.p),
        3 => if (d.recast.active()) d.recast.elapsed >= 1.2 and ctx.cast(ctx.tp) else canCast(ctx.g, ctx.e, ctx.h, 3, ctx.tp) and (ctx.ehp.hp < ctx.ehp.max * 0.8 or my_hp.hp < my_hp.max * 0.6) and ctx.cast(ctx.tp),
        else => false,
    };
}

const t = c.std.testing;
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) f32 {
    const hp0 = r.foeHp(r.foe);
    r.cast(slot, at);
    r.run(sec);
    return hp0;
}
test "tahm_kench passive stacks, Q slow and heal, and R enemy devour stun" {
    var r = try c.Rig.init(.tahm_kench);
    defer r.deinit();
    r.maxFoe();
    r.fullMp();
    r.foeAt(6540, 7000);
    const ph = c.hero(r.g, r.me).?;
    c.hp(r.g, r.me).?.hp = 1200;
    _ = castRun(&r, 0, r.foePos(), 0.45);
    try t.expect(getStacks(ph, r.foe) == 1 and r.hasBuff(r.foe, .slow) and r.hasBuff(r.foe, .stats) and r.myHp() > 1200);
    r.attack(r.foe);
    r.run(2.6);
    r.stop();
    try t.expect(getStacks(ph, r.foe) == 3 and canCast(r.g, r.me, ph, 3, r.foePos()));
    r.fullMp();
    const foe_hp_r = castRun(&r, 3, r.foePos(), 0.35);
    try t.expect(c.dynConst(ph).recast.active() and c.dynConst(ph).u[K.d_vis] == 2 and r.hasBuff(r.foe, .suppress));
    _ = castRun(&r, 3, .{ .x = 6700, .y = 7000 }, 0.1);
    try t.expect(!c.dynConst(ph).recast.active() and c.dynConst(ph).u[K.d_vis] == 0 and r.hasBuff(r.foe, .stun) and r.foeHp(r.foe) < foe_hp_r - 100);
}
test "tahm_kench W dive knockup cd refund and E thick skin shield" {
    var r = try c.Rig.init(.tahm_kench);
    defer r.deinit();
    r.maxFoe();
    r.fullMp();
    r.foeAt(7000, 7000);
    const ph = c.hero(r.g, r.me).?;
    const foe_hp0 = castRun(&r, 1, .{ .x = 7000, .y = 7000 }, 0.35);
    try t.expect(c.dynConst(ph).u[K.w_ph] == 1 and !r.hasBuff(r.foe, .knockup));
    r.run(0.50);
    try t.expectEqual(@as(u8, 2), c.dynConst(ph).u[K.w_ph]);
    r.run(0.65);
    try t.expect(c.dynConst(ph).u[K.w_ph] == 0 and r.hasBuff(r.foe, .knockup) and r.foeHp(r.foe) < foe_hp0 and ph.cd[1] < 11.0);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 500, .dtype = .physical, .flags = .{ .basic = true } });
    r.run(0.05);
    try t.expect(c.dynConst(ph).f[K.grey_hp] > 50.0);
    _ = castRun(&r, 2, r.myPos(), 0.05);
    try t.expect(c.hp(r.g, r.me).?.shield > 50.0 and c.dynConst(ph).u[K.e_sh] == 1);
}

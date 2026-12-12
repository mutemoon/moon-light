const c = @import("common.zig");

const K = .{ .tag_q = @as(u8, 21), .tag_e = @as(u8, 22), .q_fly = @as(f32, 0.726), .q_r = @as(f32, 190), .w_rng = @as(f32, 725), .w_spd = @as(f32, 1550), .w_curve = @as(f32, 85.0), .e_dur = @as(f32, 6.0), .r_spd = @as(f32, 850), .r_rng = @as(f32, 2750), .r_hw = @as(f32, 250), .p_dur = @as(f32, 1.5) };
pub const def: c.data.HeroDef = .{
    .name = "娜美",
    .title = "潮灵",
    .role = "辅助 / 法师",
    .lore = "潮汐的呼唤者，以海浪治癒友军并控制战场。",
    .passive = .{ "潮涌", "技能命中友军时为其提供 100 (+25% AP) 移速（1.5 秒内衰减），R 翻倍。" },
    .base = .{ .hp = 560, .mp = 365, .hp_regen = 5.5, .mp_regen = 11.5, .ad = 52, .armor = 29, .mr = 30, .attack_speed = 0.644, .ms = 335, .range = 550 },
    .per = .{ .hp = 88, .mp = 43, .hp_regen = 0.55, .mp_regen = 0.4, .ad = 3.1, .armor = 4.9, .mr = 1.3, .as_pct = 0.0261 },
    .projectile_speed = 1500,
    .visual_base = .irelia,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons },
    .abilities = .{
        .{ .name = "泡泡", .desc = "投掷泡泡，0.726 秒后落地对敌人造成 90/145/200/255/310 (+50% AP) 魔法伤害、禁锢并暴露 1.5 秒。", .kind = .special, .style = .zone_magic, .cd = 12, .cd_per = 1, .mana = 60, .dmg = 90, .dmg_per = 55, .ap = 0.50, .dtype = .magic, .range = 850, .radius = K.q_r, .windup = 0.25, .recover = 0.15, .cc = .root, .cc_dur = 1.5 },
        .{ .name = "潮流", .desc = "水流在友军与敌人间交替弹跳最多 2 次（每次降低 20%），治疗友军 55–155 (+40% AP) 并伤害敌人 60–200 (+50% AP)。", .kind = .special, .style = .mend, .cd = 10, .mana = 70, .dmg = 60, .dmg_per = 35, .ap = 0.50, .dtype = .magic, .range = 725, .radius = K.w_rng, .windup = 0.25, .recover = 0.15 },
        .{ .name = "守护", .desc = "祝福自己或友军 6 秒，强化下 3 次攻击或技能，附带 20/30/40/50/60 (+20% AP) 魔法伤害并减速 15–35% (+5%/100 AP)。", .kind = .special, .style = .buff_haste, .cd = 11, .mana = 55, .dmg = 20, .dmg_per = 10, .ap = 0.20, .dtype = .magic, .range = 800, .radius = 800, .buff_dur = K.e_dur, .windup = 0.05, .recover = 0.05 },
        .{ .name = "海浪潮汐", .desc = "召唤巨浪向前推进，造成 150/250/350 (+60% AP) 魔法伤害、击飞 0.5 秒并减速 70%（2–4 秒）；友军获双倍潮涌。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 10, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 0.60, .dtype = .magic, .range = K.r_rng, .radius = K.r_hw, .speed = K.r_spd, .pierce = true, .windup = 0.5, .recover = 0.2, .cc = .knockup, .cc_dur = 0.5 },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    return if (slot == 1 or slot == 2) c.manaLinear(h.rank[slot], if (slot == 1) @as(f32, 70) else 55, 5) else def.abilities[slot].mana;
}
fn grantSurgingTides(g: *c.Game, src: c.Entity, dst: c.Entity, ap: f32, double: bool) void {
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure() or u.team != c.teamOf(g, src)) return;
    const b = c.buf(g, dst) orelse return;
    const ms_bonus = (100.0 + 0.25 * ap) * (if (double) @as(f32, 2.0) else 1.0);
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value > 0) {
            if (ms_bonus >= x.stats.ms) x.* = .{ .kind = .stats, .value = ms_bonus, .time = K.p_dur, .stats = .{ .ms = ms_bonus }, .src = src };
            break;
        }
    } else b.add(.{ .kind = .stats, .value = ms_bonus, .time = K.p_dur, .dur = 0, .stats = .{ .ms = ms_bonus }, .src = src });
    if (c.pos(g, dst)) |p| g.fx(p.p, .{ .kind = .ring, .dur = 0.35, .radius = 85, .color = c.style.vfx_pal.aqua });
}
fn surgeAlliesIn(g: *c.Game, e: c.Entity, team: u8, center: c.Vec2, radius: f32, ap: f32, double: bool) void {
    for (g.heroes[team]) |ally| {
        const au = g.aliveUnit(ally) orelse continue;
        if (c.posOf(g, ally).dist(center) <= radius + au.radius) grantSurgingTides(g, e, ally, ap, double);
    }
}
fn findEBlessing(g: *c.Game, nami: c.Entity, target: c.Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.tag == K.tag_e and f.owner.eql(nami) and f.target.eql(target) and f.hp_ticks > 0) return f;
    return null;
}
fn clearEBlessingBuff(g: *c.Game, nami: c.Entity, carrier: c.Entity) void {
    const b = c.buf(g, carrier) orelse return;
    for (&b.list) |*x| if (x.kind == .empower and x.src.eql(nami)) {
        x.* = .{};
    };
    b.settle();
}
fn syncECharges(g: *c.Game, nami: c.Entity, count: u8) void {
    if (c.hero(g, nami)) |nh| nh.kit.dyn.u[0] = count;
}
fn consumeEBlessing(g: *c.Game, nami: c.Entity, carrier: c.Entity, dst: c.Entity) void {
    const f = findEBlessing(g, nami, carrier) orelse return;
    f.hp_ticks -= 1;
    const rem = f.hp_ticks;
    const bonus = f.heal;
    const slow_amt = f.cc_amt;
    if (rem == 0) {
        f.* = .{};
        clearEBlessingBuff(g, nami, carrier);
    }
    syncECharges(g, nami, rem);
    if (bonus > 0) g.hit(.{ .src = nami, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_haste });
    _ = c.applyCc(g, nami, dst, .slow, 1.0, slow_amt);
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 85, .a = &def.abilities[2], .src = nami, .variant = 2 } });
}
fn isExcluded(e: c.Entity, exclude: []const c.Entity) bool {
    for (exclude) |ex| if (ex.eql(e)) return true;
    return false;
}
fn bestNearQuery(g: *c.Game, src: c.Entity, team: u8, cursor: c.Vec2, cast_pos: c.Vec2, range: f32, exclude: []const c.Entity, ally_only: bool, q_in: anytype) c.Entity {
    var best = [2]c.Entity{ .none, .none };
    var dist = [2]f32{ c.std.math.floatMax(f32), c.std.math.floatMax(f32) };
    var q = q_in;
    while (q.next()) |r| {
        const u = r.get(.unit);
        const p = r.get(.pos).p;
        const ok = if (ally_only) u.alive and u.team == team else !u.kind.structure() and g.targetable(r.e, team);
        if (!ok or (!src.isNone() and c.kits.realmIsolated(g, src, r.e)) or isExcluded(r.e, exclude) or p.dist(cast_pos) - u.radius > range) continue;
        const idx: usize = @intFromBool(!ally_only and u.kind != .hero);
        const d = p.dist(cursor);
        if (d < dist[idx]) {
            dist[idx] = d;
            best[idx] = r.e;
        }
    }
    return if (!best[0].isNone()) best[0] else best[1];
}
fn bestNear(g: *c.Game, src: c.Entity, team: u8, cursor: c.Vec2, cast_pos: c.Vec2, range: f32, exclude: []const c.Entity, ally_only: bool) c.Entity {
    return if (ally_only)
        bestNearQuery(g, src, team, cursor, cast_pos, range, exclude, true, g.w.query(&.{ .unit, .pos, .health, .hero }))
    else
        bestNearQuery(g, src, team, cursor, cast_pos, range, exclude, false, g.w.query(&.{ .unit, .pos, .health }));
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, _: *const c.comp.Hero) bool {
    return findEBlessing(@constCast(g), e, e) != null;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (empoweredAttack(g, e, h)) .{ .vfx_slot = 2, .vfx_variant = 1 } else .{};
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, _: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure() or (!flags.basic and !flags.ability)) return;
    if (flags.ability) if (c.buf(g, dst)) |b| for (b.list) |x| if (x.kind == .knockup and x.src.eql(src) and x.time > 0) {
        var frac = c.std.math.clamp(c.posOf(g, dst).dist(c.posOf(g, src)) / K.r_rng, 0.0, 1.0);
        var pq = g.w.query(&.{ .proj, .pos });
        while (pq.next()) |pr| {
            const proj = pr.get(.proj);
            if (proj.src.eql(src) and proj.max_range == K.r_rng and proj.pierce and isExcluded(dst, proj.hits[0..proj.nhits])) {
                frac = c.std.math.clamp((proj.max_range - proj.left) / proj.max_range, 0.0, 1.0);
                break;
            }
        }
        _ = c.applyCc(g, src, dst, .slow, 2.0 + 2.0 * frac, 0.70);
        break;
    };
    consumeEBlessing(g, src, src, dst);
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, _: *c.comp.Hero, slot: u8) void {
    if (slot != 3) return;
    const p = c.posOf(g, e);
    const face = if (c.pos(g, e)) |ps| ps.face else 0;
    g.fx(p, .{ .kind = .telegraph_rect, .dur = 0.5, .radius = 1200, .width = K.r_hw, .dir = face, .to = p.add(c.Vec2.fromAngle(face).mul(1200)), .team = c.teamOf(g, e), .color = c.style.vfx_pal.aqua });
}
fn startWBounce(g: *c.Game, e: c.Entity, h: *c.comp.Hero, from_ent: c.Entity, to_ent: c.Entity, is_enemy: bool, mult: f32, base_heal: f32, base_dmg: f32, ap: f32, rem_bounces: u8) void {
    const team = c.teamOf(g, e);
    const from_p = c.posOf(g, from_ent);
    const to_p = c.posOf(g, to_ent);
    const dist = @max(from_p.dist(to_p), 10.0);
    const travel = c.std.math.clamp(dist / K.w_spd, 0.14, 0.30);
    const d = c.dyn(h);
    d.u[1..4].* = .{ 1, @intFromBool(is_enemy), rem_bounces };
    d.f[0..5].* = .{ travel, mult, base_heal, base_dmg, ap };
    d.ent[0..2].* = .{ from_ent, to_ent };
    const curve_amt: f32 = if (is_enemy) K.w_curve else -K.w_curve;
    const chord = to_p.sub(from_p);
    const clen = chord.len();
    const perp = if (clen > 1e-4) c.Vec2.init(-chord.y / clen, chord.x / clen) else c.Vec2.init(0, 1);
    const mid_arc = from_p.lerp(to_p, 0.5).add(perp.mul(2.0 * curve_amt));
    const col = if (is_enemy) c.style.vfx_pal.ice else c.style.vfx_pal.venom;
    if (g.fields.spawnTether(e, to_ent, team, from_p, 0, travel, 0, .magic)) |ti| {
        const tf = &g.fields.list[ti];
        tf.slot = 1;
        tf.anchor_ent = from_ent;
        tf.resolve_pull = false;
        tf.no_vfx = true;
    }
    g.fx(from_p, .{ .kind = .bezier_arc, .dur = travel * 1.12, .radius = dist, .width = 82.0, .up = 0.95, .mid = mid_arc, .to = to_p, .color = col });
    _ = c.spawnHoming(g, e, to_ent, &def.abilities[1], 0, .{ .start = from_p, .speed = dist / travel, .dtype = .physical, .flags = .{ .basic = true }, .color = col, .size = 36, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = 0.0, .curve = curve_amt, .vfx_slot = 1, .vfx_variant = if (is_enemy) 2 else 1 });
}
fn stopBounce(d: *c.kits.DynState) void {
    d.u[1] = 0;
}
fn stepWBounce(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) return;
    d.f[0] -= c.dt;
    if (d.f[0] > 0) return;
    const cur = d.ent[1];
    const team = c.teamOf(g, e);
    if (g.aliveUnit(cur) == null) return stopBounce(d);
    const is_enemy = d.u[2] == 1;
    const mult = d.f[1];
    const cp = c.posOf(g, cur);
    const dir = c.dirTo(c.posOf(g, d.ent[0]), cp).angle();
    if (is_enemy) {
        g.hit(.{ .src = e, .dst = cur, .amount = d.f[3] * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
    } else {
        _ = c.healUnit(g, e, cur, d.f[2] * mult);
        grantSurgingTides(g, e, cur, d.f[4], false);
    }
    g.emit(.{ .area = .{ .p = cp, .dir = dir, .radius = 115, .a = &def.abilities[1], .src = e, .variant = if (is_enemy) 2 else 1 } });
    if (d.u[3] == 0) return stopBounce(d);
    if (d.ent[2].isNone()) d.ent[2] = cur else d.ent[3] = cur;
    const seen = [_]c.Entity{ d.ent[2], d.ent[3] };
    const next_cur = bestNear(g, e, team, cp, cp, K.w_rng, &seen, is_enemy);
    if (next_cur.isNone()) return stopBounce(d);
    startWBounce(g, e, h, cur, next_cur, !is_enemy, mult * 0.80, d.f[2], d.f[3], d.f[4], d.u[3] - 1);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const ap: f32 = if (c.st(g, e)) |st| st.ap else 0;
    stepWBounce(g, e, h);
    for (g.heroes[team]) |ally| if (g.aliveUnit(ally) != null) if (c.buf(g, ally)) |b| for (&b.list) |*x| if (x.kind == .stats and x.src.eql(e) and x.value > 0) {
        x.stats.ms = x.value * c.std.math.clamp(x.time / K.p_dur, 0.0, 1.0);
    };
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (proj.src.eql(e) and proj.max_range == K.r_rng and proj.pierce) surgeAlliesIn(g, e, team, pr.get(.pos).p, proj.width, ap, true);
    }
    var has_active_e = false;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;
        if (f.tag == K.tag_q and f.left <= c.dt + 1e-4) {
            const center = f.p;
            const dmg = f.heal;
            const q_ap = f.cc_amt;
            f.* = .{};
            for (c.effect.queryCircle(g, e, team, center, K.q_r, .{}).slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                _ = c.applyCc(g, e, dst, .root, 1.5, 0);
                if (c.unit(g, dst)) |du| du.reveal = @max(du.reveal, 1.5);
            }
            surgeAlliesIn(g, e, team, center, K.q_r, q_ap, false);
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.q_r, .a = &def.abilities[0], .src = e } });
        } else if (f.tag == K.tag_e and f.hp_ticks > 0) {
            if (f.left <= c.dt + 1e-4) {
                const carrier = f.target;
                f.* = .{};
                clearEBlessingBuff(g, e, carrier);
                syncECharges(g, e, 0);
                continue;
            }
            has_active_e = true;
            if (!f.target.eql(e)) {
                const carrier = f.target;
                var q = g.w.query(&.{ .unit, .health, .pos });
                while (q.next()) |r| {
                    if (r.get(.unit).kind.structure() or !g.targetable(r.e, team)) continue;
                    const hp = r.get(.health);
                    if (hp.last_src.eql(carrier) and hp.last_hit >= g.time - c.dt * 0.5) {
                        consumeEBlessing(g, e, carrier, r.e);
                        if (f.kind == .none or f.hp_ticks == 0) break;
                    }
                }
            }
        }
    }
    if (!has_active_e and h.kit.dyn.u[0] != 0) syncECharges(g, e, 0);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const team = c.teamOf(g, e);
    const origin = c.posOf(g, e);
    const r_idx = c.rankIdx(ctx.spell.rank, 5);
    const ap = ctx.stats.ap;
    switch (ctx.spell.origin_slot) {
        0 => {
            const delta = ctx.cursor.sub(origin);
            const dist = @min(ctx.spell.def.range, delta.len());
            const dir = if (delta.len() > 1e-4) delta.norm() else c.Vec2.init(1, 0);
            const target_p = origin.add(dir.mul(dist));
            const fly_dist = @max(dist, 12.0);
            if (c.spawnZone(g, e, target_p, K.q_r, K.q_fly + 2.0 * c.dt, .{ .tick_interval = 999.0, .slot = 0, .tag = K.tag_q, .no_vfx = true })) |zf| {
                zf.heal = ctx.dmg;
                zf.cc_amt = ap;
            }
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, 0, .{ .start = origin, .dir = dir, .speed = fly_dist / K.q_fly, .range = fly_dist, .width = 40, .dtype = .magic, .pierce = false, .color = c.style.vfx_pal.aqua, .size = 45, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = 3.2, .vfx_slot = 0 });
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = K.q_fly, .radius = K.q_r, .team = team, .color = c.style.vfx_pal.aqua });
        },
        1 => {
            const base_heal = 55.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.40 * ap;
            const ally_cand = bestNear(g, e, team, ctx.cursor, origin, ctx.spell.def.range, &.{}, true);
            const enemy_cand = bestNear(g, e, team, ctx.cursor, origin, ctx.spell.def.range, &.{}, false);
            const ed = if (!enemy_cand.isNone()) c.posOf(g, enemy_cand).dist(ctx.cursor) else c.std.math.floatMax(f32);
            const ad = if (!ally_cand.isNone()) c.posOf(g, ally_cand).dist(ctx.cursor) else c.std.math.floatMax(f32);
            const start_enemy = ed < ad and ed <= 180;
            const cur = if (start_enemy) enemy_cand else if (!ally_cand.isNone()) ally_cand else e;
            const d = c.dyn(ctx.h);
            d.ent[2..4].* = .{ .none, .none };
            if (cur.eql(e)) {
                d.ent[2] = e;
                _ = c.healUnit(g, e, e, base_heal);
                grantSurgingTides(g, e, e, ap, false);
                g.emit(.{ .area = .{ .p = origin, .dir = 0, .radius = 115, .a = ctx.spell.def, .src = e, .variant = 1 } });
                const next_cur = bestNear(g, e, team, origin, origin, K.w_rng, &.{e}, false);
                if (!next_cur.isNone()) startWBounce(g, e, ctx.h, e, next_cur, true, 0.80, base_heal, ctx.dmg, ap, 1) else d.u[1] = 0;
            } else startWBounce(g, e, ctx.h, e, cur, start_enemy, 1.0, base_heal, ctx.dmg, ap, 2);
        },
        2 => {
            const ally = bestNear(g, e, team, ctx.cursor, origin, ctx.spell.def.range, &.{}, true);
            const tgt = if (!ally.isNone() and c.posOf(g, ally).dist(ctx.cursor) <= 220) ally else e;
            for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.tag == K.tag_e and f.owner.eql(e)) {
                clearEBlessingBuff(g, e, f.target);
                f.* = .{};
            };
            if (c.spawnZone(g, e, c.posOf(g, tgt), 0, K.e_dur, .{ .tick_interval = 999.0, .slot = 2, .tag = K.tag_e, .no_vfx = true })) |zf| {
                zf.target = tgt;
                zf.heal = ctx.dmg;
                zf.cc_amt = c.std.math.clamp(0.15 + 0.05 * @as(f32, @floatFromInt(r_idx)) + 0.05 * (ap / 100.0), 0.0, 0.90);
                zf.hp_ticks = 3;
            }
            c.addBuff(g, tgt, .{ .kind = .empower, .value = 3.0, .time = K.e_dur, .dur = K.e_dur, .src = e });
            syncECharges(g, e, 3);
            grantSurgingTides(g, e, tgt, ap, false);
            g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 110, .a = ctx.spell.def, .src = e, .variant = 1 } });
        },
        3 => {
            const dir = c.dirTo(origin, ctx.cursor);
            const wave_start = origin.sub(dir.mul(60.0));
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .start = wave_start, .dir = dir, .speed = K.r_spd, .range = K.r_rng, .width = K.r_hw, .dtype = .magic, .pierce = true, .color = c.style.vfx_pal.aqua, .size = 120, .vfx_slot = 3, .vfx_variant = 0 });
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, 0, .{ .start = wave_start.sub(dir.mul(48.0)), .dir = dir, .speed = K.r_spd, .range = K.r_rng, .width = K.r_hw, .dtype = .magic, .pierce = false, .color = c.style.vfx_pal.ice, .size = 120, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 3, .vfx_variant = 1 });
            surgeAlliesIn(g, e, team, origin, K.r_hw, ap, true);
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 1100 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) ctx.cast(ctx.tp.add(ctx.vel.mul(0.25))) else false,
        0 => c.aiLead(ctx, ctx.a.range * 0.92, K.q_fly),
        2 => if (ctx.dist <= ctx.st.range + 220) blk: {
            const ally = c.nearestAlly(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), ctx.p, ctx.a.range, false);
            break :blk ctx.cast(if (!ally.isNone() and c.posOf(ctx.g, ally).dist(ctx.tp) <= ctx.st.range + 150) c.posOf(ctx.g, ally) else ctx.p);
        } else false,
        1 => if (my_hp.hp < my_hp.max * 0.75 and ctx.dist <= ctx.a.range) ctx.cast(ctx.p) else c.aiTarget(ctx, ctx.a.range * 0.95),
        else => false,
    };
}

fn hasFxMatch(r: *c.Rig, kind: c.comp.FxKind, val: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == kind and (if (kind == .telegraph_ring) fr.get(.fx).radius else fr.get(.fx).width) == val) return true;
    return false;
}
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
fn reset(r: *c.Rig, h: *c.comp.Hero, wait: f32, fx: f32) void {
    r.run(wait);
    h.cd = @splat(0);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.fullMp();
    r.foeAt(fx, 7000);
}
const expect = c.std.testing.expect;

test "nami P Q W E R" {
    var r = try c.Rig.init(.nami);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6750, 7000);
    r.run(0.05);
    r.fullMp();
    const h = c.hero(r.g, r.me).?;
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp = @max(100, my_hp.hp - 250);
    const hp_inj = my_hp.hp;
    const w_hp0 = r.foeHp(r.foe);
    go(&r, 2, r.myPos(), 0.2);
    try expect(empoweredAttack(r.g, r.me, h) and h.kit.dyn.u[0] == 3 and r.hasBuff(r.me, .empower));
    go(&r, 1, r.myPos(), 0.32);
    var saw_w = false;
    for (r.g.fields.list) |f| saw_w = saw_w or (f.kind == .tether and f.owner.eql(r.me) and f.slot == 1);
    r.run(0.30);
    try expect(saw_w and r.myHp() > hp_inj and r.foeHp(r.foe) < w_hp0 and r.hasBuff(r.foe, .slow) and h.kit.dyn.u[0] == 2);
    reset(&r, h, 6.1, 6700);
    const base_ms = c.st(r.g, r.me).?.ms;
    go(&r, 2, r.myPos(), 0.2);
    const peak_ms = c.st(r.g, r.me).?.ms;
    r.run(0.7);
    const mid_ms = c.st(r.g, r.me).?.ms;
    r.run(1.0);
    try expect(peak_ms > base_ms + 75 and mid_ms < peak_ms and mid_ms > base_ms);
    try c.std.testing.expectApproxEqAbs(base_ms, c.st(r.g, r.me).?.ms, 0.5);
    go(&r, 3, .{ .x = 6700, .y = 7000 }, 0.65);
    try expect(c.st(r.g, r.me).?.ms > base_ms + 140);
    reset(&r, h, 1.6, 6800);
    const q_hp0 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 6800, .y = 7000 }, 0.45);
    var saw_q_orb = false;
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| saw_q_orb = saw_q_orb or (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 0 and pr.get(.proj).arc_h > 2.0);
    try expect(!r.hasBuff(r.foe, .root) and hasFxMatch(&r, .telegraph_ring, K.q_r) and saw_q_orb);
    r.run(0.7);
    try expect(r.hasBuff(r.foe, .root) and c.unit(r.g, r.foe).?.reveal > 0 and r.foeHp(r.foe) < q_hp0);
    reset(&r, h, 2.5, 7000);
    const r_hp0 = r.foeHp(r.foe);
    go(&r, 3, .{ .x = 7000, .y = 7000 }, 0.20);
    const saw_r = hasFxMatch(&r, .telegraph_rect, K.r_hw);
    r.run(1.20);
    try expect(saw_r and r.foeHp(r.foe) < r_hp0 and r.hasBuff(r.foe, .slow));
}

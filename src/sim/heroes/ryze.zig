const c = @import("common.zig");

const K = .{ .flux = @as(u8, 77), .prison = @as(u8, 78), .warp_orig = @as(u8, 79), .warp_dest = @as(u8, 80), .warp_tether = @as(u8, 81), .flux_r = @as(f32, 350), .mark_r = @as(f32, 85), .q_spd = @as(f32, 1700), .q_w = @as(f32, 55), .e_spd = @as(f32, 3600), .warp_r = @as(f32, 475), .warp_dur = @as(f32, 2.0) };

pub const def: c.data.HeroDef = .{
    .name = "瑞兹",
    .title = "符文法师",
    .role = "法师 / 战士",
    .lore = "游走符文之地的远古奥术师瑞兹，以禁忌卷轴与瞬息连招驾驭澎湃法力，在战场间撕开曲境折跃。",
    .passive = .{ "奥术精通", "每 100 法术强度提升 10% 最大法力值；技能伤害随额外法力值提升" },
    .base = .{ .hp = 645, .mp = 300, .hp_regen = 1.6, .mp_regen = 1.6, .ad = 58, .armor = 22, .mr = 32, .attack_speed = 0.658, .ms = 340, .range = 550 },
    .per = .{ .hp = 124, .mp = 70, .hp_regen = 0.16, .mp_regen = 0.20, .ad = 3.0, .armor = 4.7, .mr = 1.3, .as_pct = 0.021 },
    .projectile_speed = 2400,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .liandrys, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "超负荷", .desc = "被动：W/E 命中重置冷却并积攒符文；主动：发射符文弹造成 75/95/115/135/155 (+55% AP)(+2% 额外法力) 伤害，消耗 2 层符文提速并在涌动目标间弹射附加 R 增伤。", .kind = .special, .style = .bolt_magic, .cd = 5.0, .cd_per = 0.0, .mana = 40, .dmg = 75, .dmg_per = 20, .ap = 0.55, .dtype = .magic, .range = 1000, .radius = K.q_w, .speed = K.q_spd, .windup = 0.25, .recover = 0.10 },
        .{ .name = "符文禁锢", .desc = "立即对目标造成 60/90/120/150/180 (+60% AP)(+3% 额外法力) 魔法伤害并减速 35%（1.5 秒）；若目标带有法术涌动，改为禁锢 1.5 秒。", .kind = .special, .style = .ult_control, .cd = 11.0, .cd_per = 0.5, .mana = 50, .dmg = 60, .dmg_per = 30, .ap = 0.60, .dtype = .magic, .range = 550, .radius = 550, .windup = 0.25, .recover = 0.10 },
        .{ .name = "法术涌动", .desc = "对目标造成 60/90/120/150/180 (+50% AP)(+2% 额外法力) 魔法伤害，施加 3 秒法术涌动并向周围敌人扩散；被标记目标死亡时也会扩散。", .kind = .special, .style = .zone_magic, .cd = 3.5, .cd_per = 0.25, .mana = 35, .dmg = 60, .dmg_per = 30, .ap = 0.50, .dtype = .magic, .range = 550, .radius = K.flux_r, .speed = K.e_spd, .windup = 0.25, .recover = 0.10 },
        .{ .name = "曲境折跃", .desc = "被动：超负荷对涌动目标额外提升 40%/70%/100% 伤害；主动：标记传送信标并在 2 秒后将自己与附近友军传送至目标圆环。", .kind = .special, .style = .wall_field, .cd = 180.0, .cd_per = 20.0, .mana = 100, .range = 3000, .radius = K.warp_r, .windup = 0.0, .recover = 0.15 },
    },
};

fn findPointTarget(g: *c.Game, src: c.Entity, origin: c.Vec2, cursor: c.Vec2) c.Entity {
    var best: struct { e: c.Entity, s: f32 } = .{ .e = .none, .s = c.std.math.floatMax(f32) };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        const tp = r.get(.pos).p;
        if (tu.kind.structure() or !g.targetable(r.e, c.teamOf(g, src)) or c.kits.realmIsolated(g, src, r.e) or tp.dist(origin) > 550.0 + tu.radius) continue;
        const score = tp.dist(cursor) - @as(f32, if (tu.kind == .hero) 60.0 else 0.0);
        if (score < best.s) best = .{ .e = r.e, .s = score };
    }
    return best.e;
}
fn findMark(g: *const c.Game, owner: c.Entity, tag: u8, dst: c.Entity) ?usize {
    if (dst.isNone()) return null;
    for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and f.tag == tag and f.left > 0 and f.owner.eql(owner) and f.target.eql(dst)) return i;
    return null;
}
fn applyMarkZone(g: *c.Game, owner: c.Entity, dst: c.Entity, tag: u8, slot: u8, dur: f32) void {
    if (dst.isNone() or g.aliveUnit(dst) == null or dur <= 0) return;
    const p = c.posOf(g, dst);
    if (findMark(g, owner, tag, dst)) |i| {
        const cand = &g.fields.list[i];
        cand.p = p;
        cand.radius = K.mark_r;
        cand.left = dur;
        cand.dur = dur;
        cand.slot = slot;
        return;
    }
    if (c.spawnZone(g, owner, p, K.mark_r, dur, .{ .slot = slot, .tag = tag })) |f| {
        f.target = dst;
        f.follow_target = true;
    }
}
fn clearWarpFields(g: *c.Game, owner: c.Entity, h: *c.comp.Hero) void {
    g.fields.clearSlot(g, owner, 3);
    g.fields.clearSlot(g, owner, 0);
    c.dyn(h).u[3] = 0;
}
fn warpAllies(g: *c.Game, team: u8, origin: c.Vec2, out: []c.Entity) []c.Entity {
    var n: usize = 0;
    var q = g.w.query(&.{ .unit, .pos, .order, .mover });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.alive and u.team == team and !u.kind.structure() and r.get(.pos).p.dist(origin) <= K.warp_r and n < out.len) {
            out[n] = r.e;
            n += 1;
        }
    }
    return out[0..n];
}
fn syncWarpTethers(g: *c.Game, owner: c.Entity, team: u8, origin: c.Vec2, rem_dur: f32) void {
    for (&g.fields.list) |*f| if (f.kind == .tether and f.tag == K.warp_tether and f.owner.eql(owner)) {
        if (f.target.isNone() or g.aliveUnit(f.target) == null or c.posOf(g, f.target).dist(origin) > K.warp_r) f.* = .{} else f.left = @max(rem_dur, c.dt);
    };
    var buf: [64]c.Entity = undefined;
    for (warpAllies(g, team, origin, &buf)) |ally| {
        if (!for (g.fields.list) |f| {
            if (f.kind == .tether and f.tag == K.warp_tether and f.owner.eql(owner) and f.target.eql(ally)) break true;
        } else false) if (g.fields.spawnTether(owner, ally, team, c.posOf(g, ally), 0, @max(rem_dur, c.dt), 0, .magic)) |idx| {
            const f = &g.fields.list[idx];
            f.anchor_ent = ally;
            f.tag = K.warp_tether;
            f.slot = 3;
            f.resolve_pull = false;
            f.dur = K.warp_dur;
        };
    }
}
fn spreadFlux(g: *c.Game, owner: c.Entity, center: c.Vec2, exclude: c.Entity) void {
    for (c.effect.queryCircle(g, owner, c.teamOf(g, owner), center, K.flux_r, .{ .exclude = exclude }).slice()) |dst| applyMarkZone(g, owner, dst, K.flux, 2, 3.0);
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.flux_r, .a = &def.abilities[2], .src = owner } });
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const r: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[slot]) - 1);
    return ([4]f32{ 40.0 - 2.0 * r, 50.0 + 10.0 * r, 35.0 + 10.0 * r, 100.0 })[slot];
}
pub fn stats(_: *const c.comp.Hero, s: *c.data.Stats) void {
    if (s.ap > 0) s.mp *= 1.0 + 0.10 * (s.ap / 100.0);
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot != 1 and slot != 2) return true;
    return !findPointTarget(g, e, c.posOf(g, e), cursor orelse c.posOf(g, e)).isNone();
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 1 or slot == 2) {
        h.cd[0] = 0;
        _ = c.dyn(h).stacks.add(2, 4.0);
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc) return;
    const d = c.dyn(h);
    if (d.u[1] > 0) {
        d.u[1] -= 1;
        return;
    }
    for (g.w.dead.items) |de| {
        const pr = g.w.get(de, .proj) orelse continue;
        if (pr.src.eql(src) and pr.vfx_slot == 2 and pr.target.eql(dst)) {
            pr.vfx_slot = 254;
            applyMarkZone(g, src, dst, K.flux, 2, 3.0);
            spreadFlux(g, src, c.posOf(g, dst), dst);
            return;
        }
    }
    const fi = findMark(g, src, K.flux, dst) orelse return;
    const mult = ([4]f32{ 0.0, 0.40, 0.70, 1.00 })[@min(h.rank[3], 3)];
    const q_dmg = d.f[0];
    g.fields.list[fi] = .{};
    if (mult > 0) g.hit(.{ .src = src, .dst = dst, .amount = q_dmg * mult, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
    var queue: [32]c.Vec2 = undefined;
    var head: usize = 0;
    var tail: usize = 1;
    queue[0] = c.posOf(g, dst);
    const bounce_dmg = q_dmg * (1.0 + mult);
    while (head < tail) : (head += 1) {
        const cur_p = queue[head];
        for (&g.fields.list) |*f| {
            if (f.kind != .ground_zone or f.tag != K.flux or f.left <= 0 or !f.owner.eql(src)) continue;
            if (f.target.isNone() or g.aliveUnit(f.target) == null) {
                f.* = .{};
                continue;
            }
            const tp = c.posOf(g, f.target);
            if (tp.dist(cur_p) > 400.0) continue;
            const target = f.target;
            f.* = .{};
            g.fx(cur_p, .{ .kind = .arc_bolt, .dur = 0.24, .radius = 45, .to = tp, .up = 1.05, .inner = 1.05, .color = c.style.vfx_pal.ice });
            g.hit(.{ .src = src, .dst = target, .amount = bounce_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_magic });
            if (tail < queue.len) {
                queue[tail] = tp;
                tail += 1;
            }
        }
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, _: *c.comp.Hero, victim: c.Entity, _: c.data.UnitKind) void {
    const fi = findMark(g, killer, K.flux, victim) orelse return;
    g.fields.list[fi] = .{};
    spreadFlux(g, killer, c.posOf(g, victim), victim);
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    clearWarpFields(g, e, h);
    c.dyn(h).channel = .{};
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const b_mana = @max(0.0, ctx.stats.mp - (def.base.mp + def.per.mp * @as(f32, @floatFromInt(h.level -| 1))));
    switch (ctx.slot) {
        0 => {
            const total_dmg = ctx.dmg + b_mana * 0.02;
            if (d.stacks.consume(2) >= 2) {
                c.addBuff(g, e, .{ .kind = .ms, .value = 0.28 + 0.04 * @as(f32, @floatFromInt(@max(@as(u8, 1), ctx.spell.rank) - 1)), .time = 2.0 });
                d.f[1] = 2.0;
            }
            d.f[0] = total_dmg;
            d.ent[0] = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, total_dmg, K.q_spd, ctx.spell.def.range, K.q_w, false);
        },
        1 => {
            const tgt = findPointTarget(g, e, pos, ctx.cursor);
            if (tgt.isNone()) return;
            d.u[1] +|= 1;
            g.hit(.{ .src = e, .dst = tgt, .amount = ctx.dmg + b_mana * 0.03, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
            const fi = findMark(g, e, K.flux, tgt);
            if (fi) |i| g.fields.list[i] = .{};
            _ = c.applyCc(g, e, tgt, if (fi != null) .root else .slow, 1.5, if (fi != null) 0 else 0.35);
            applyMarkZone(g, e, tgt, K.prison, 1, if (fi != null) 1.5 else 1.0);
            g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 120, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            const tgt = findPointTarget(g, e, pos, ctx.cursor);
            if (tgt.isNone()) return;
            d.ent[1] = c.spawnHoming(g, e, tgt, ctx.spell.def, ctx.dmg + b_mana * 0.02, .{ .start = pos.add(c.dirTo(pos, c.posOf(g, tgt)).mul(c.radiusOf(g, e))), .speed = K.e_spd, .size = 32, .vfx_slot = 2, .hit_style = .zone_magic });
        },
        3 => {
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), ctx.spell.def.range);
            const dest = if (dist < 1.0) pos else g.nav.snap(pos.add(delta.norm().mul(dist)));
            clearWarpFields(g, e, h);
            d.pt[0..2].* = .{ pos, dest };
            d.u[3] = 1;
            c.startChannel(h, 3, K.warp_dur, dest, .none, true);
            const team = c.teamOf(g, e);
            for ([2]c.Vec2{ pos, dest }) |rp| g.fx(rp, .{ .kind = .telegraph_ring, .dur = K.warp_dur, .radius = K.warp_r, .team = team, .color = c.style.vfx_pal.ice });
            if (c.spawnZone(g, e, pos, K.warp_r, K.warp_dur, .{ .slot = 3, .tag = K.warp_orig, .charge_dur = K.warp_dur })) |f| f.dir = dest.sub(pos).angle();
            _ = c.spawnZone(g, e, dest, K.warp_r * 0.72, K.warp_dur, .{ .slot = 0, .tag = K.warp_dest, .charge_dur = K.warp_dur });
            syncWarpTethers(g, e, team, pos, K.warp_dur);
        },
        else => {},
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot != 3 or g.aliveUnit(e) == null) return;
    clearWarpFields(g, e, h);
    const origin = c.dyn(h).pt[0];
    const dest_center = c.dyn(h).pt[1];
    var buf: [32]c.Entity = undefined;
    g.fx(origin, .{ .kind = .ring, .dur = 0.36, .radius = K.warp_r, .color = c.style.vfx_pal.ice });
    for (warpAllies(g, c.teamOf(g, e), origin, &buf)) |ally| {
        const orig_p = c.posOf(g, ally);
        const dest = c.kits.clampPos(g, ally, g.nav.snap(dest_center.add(orig_p.sub(origin))));
        g.fx(orig_p, .{ .kind = .ring, .dur = 0.24, .radius = 65, .color = c.style.vfx_pal.ice });
        g.teleport(ally, dest);
        g.fx(dest, .{ .kind = .sky_drop, .dur = 0.32, .radius = 46, .to = dest.add(.{ .x = 24, .y = -14 }), .up = 9.0, .color = c.style.gold });
        g.fx(dest, .{ .kind = .ring, .dur = 0.38, .radius = 90, .color = c.style.vfx_pal.ice });
    }
    g.emit(.{ .area = .{ .p = dest_center, .dir = 0, .radius = K.warp_r, .a = &def.abilities[3], .src = e } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    d.u[0] = d.stacks.count;
    c.tickDown(&d.f[1], c.dt);
    d.u[1] = 0;
    if (d.u[3] != 0) if (d.channel.active and d.channel.slot == 3) syncWarpTethers(g, e, c.teamOf(g, e), d.pt[0], d.channel.t) else clearWarpFields(g, e, h);
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or (f.tag != K.flux and f.tag != K.prison)) continue;
        if (f.target.isNone() or g.aliveUnit(f.target) == null) f.* = .{} else f.p = c.posOf(g, f.target);
    }
}

fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
fn hasRyzeField(r: *const c.Rig, kind: c.field.Kind, tag: u8, slot: u8) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.tag == tag and f.owner.eql(r.me) and f.slot == slot) return true;
    return false;
}

test "ryze W+E reset Q, grant 2-rune haste, and E+W roots" {
    var r = try c.Rig.init(.ryze);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6700, 7000);
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    const base_ms = c.st(r.g, r.me).?.ms;
    go(&r, 0, 6700, 0.3);
    try expect(h.cd[0] > 0);
    go(&r, 2, 6700, 0.45);
    try expect(h.cd[0] == 0 and c.dynConst(h).stacks.count == 1 and findMark(r.g, r.me, K.flux, r.foe) != null and hasRyzeField(&r, .ground_zone, K.flux, 2));
    go(&r, 1, 6700, 0.40);
    try expect(r.hasBuff(r.foe, .root) and c.dynConst(h).stacks.count == 2 and hasRyzeField(&r, .ground_zone, K.prison, 1));
    go(&r, 0, 6700, 0.45);
    try expect(c.st(r.g, r.me).?.ms > base_ms * 1.2);
}
test "ryze Q bounces across Fluxed enemies with R overload bonus and R warps allies" {
    var r = try c.Rig.init(.ryze);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6700, 7000);
    const expect = c.std.testing.expect;
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 6900, .y = 7000 });
    r.g.teleport(r.ally, .{ .x = 6480, .y = 7000 });
    r.tick();
    go(&r, 2, 6700, 0.35);
    try expect(findMark(r.g, r.me, K.flux, r.foe) != null and findMark(r.g, r.me, K.flux, foe2) != null);
    const hp2 = r.foeHp(foe2);
    go(&r, 0, 6700, 0.6);
    try expect(r.foeHp(foe2) < hp2);
    go(&r, 3, 7600, 0.5);
    var ring_count: u8 = 0;
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| ring_count += @intFromBool(fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.warp_r);
    try expect(ring_count == 2 and hasRyzeField(&r, .ground_zone, K.warp_orig, 3) and hasRyzeField(&r, .ground_zone, K.warp_dest, 0) and hasRyzeField(&r, .tether, K.warp_tether, 3));
    r.run(1.7);
    try expect(r.myPos().x > 7300 and c.posOf(r.g, r.ally).x > 7300 and r.hasFx(.sky_drop));
}

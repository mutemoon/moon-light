const c = @import("common.zig");

const K = .{ .u_att = @as(usize, 0), .u_bf = @as(usize, 1), .u_plo = @as(usize, 2), .u_phi = @as(usize, 3), .u_fbase = @as(usize, 4), .r_tag = @as(u8, 81), .q_sz = @as(f32, 41.5), .q_spd = @as(f32, 1100), .q_emp = @as(f32, 1380), .q_edist = @as(f32, 340), .q_w = @as(f32, 45), .q_slow = @as(f32, 1.5), .p_cd = @as(f32, 12.0), .w_rng = @as(f32, 700), .w_spd = @as(f32, 2000), .w_off = @as(f32, 82), .w_host = @as(f32, 771.0), .w_drng = @as(f32, 250), .w_dspd = @as(f32, 1200), .e_dur = @as(f32, 3.0), .r_rng = @as(f32, 1100), .r_hw = @as(f32, 190), .r_spd = @as(f32, 2400), .r_iv = @as(f32, 0.60), .r_dur = @as(f32, 2.65), .r_waves = @as(u8, 5), .r_slow = @as(f32, 1.25), .r_base = @as(f32, 880.0) };

pub const def: c.data.HeroDef = .{
    .name = "悠米",
    .title = "魔法猫咪",
    .role = "辅助",
    .lore = "来自班德尔城的魔法猫咪，带着魔典穿梭战场，附身友军并降下守护与魔法波浪。",
    .passive = .{ "猫咪友谊", "周期性强化普攻，命中敌人时治疗自身20-120(+25%法强)（附身时同步治疗友军）。持续配合队友可建立好友关系获得额外效果。" },
    .base = .{ .hp = 500, .mp = 440, .hp_regen = 1.0, .mp_regen = 2.0, .ad = 49, .ap = 0, .armor = 25, .mr = 25, .attack_speed = 0.625, .ms = 330, .range = 425 },
    .per = .{ .hp = 69, .mp = 45, .hp_regen = 0.11, .mp_regen = 0.10, .ad = 3.1, .armor = 4.2, .mr = 1.3, .as_pct = 0.01 },
    .projectile_speed = 1600,
    .visual_base = .fiora,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "游猎导弹", .desc = "发射魔法导弹，命中造成60/95/130/165/200(+20%法强)魔法伤害与20%减速；附身期间可引导导弹转向，附身好友时威力提升。", .kind = .special, .style = .bolt_magic, .cd = 6.5, .mana = 50, .dmg = 60, .dmg_per = 35, .ap = 0.20, .dtype = .magic, .range = 850, .radius = 45, .speed = 1100, .windup = 0.10, .recover = 0.05, .cc = .slow, .cc_amt = 0.20, .cc_dur = 1.5 },
        .{ .name = "你和我!", .desc = "冲刺并附身到700码内的友方英雄身上，获得不可选中(除防御塔)与4%-8%治疗加成；再次激活可换乘或脱离。受到硬控脱离时进入10/5/0秒冷却。", .kind = .special, .style = .buff_haste, .cd = 0, .mana = 0, .range = 700, .radius = 700, .windup = 0.0, .recover = 0.0 },
        .{ .name = "旺盛精力", .desc = "为目标提供65/90/115/140/165(+30%法强)护盾与25%-35%攻速；附身时作用于友军并额外提供治疗与法力回复。", .kind = .special, .style = .mend, .cd = 10, .mana = 80, .range = 0, .radius = 350, .windup = 0.10, .recover = 0.05, .shield = 65, .shield_per = 25, .buff_dur = 3.0 },
        .{ .name = "最终章节", .desc = "发射5波魔法波浪，每波治疗友军30/40/50(+10%法强)并对敌人造成75/125/175(+25%法强)魔法伤害与10%-50%叠加减速。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 10, .mana = 100, .dmg = 75, .dmg_per = 50, .ap = 0.25, .dtype = .magic, .range = 1100, .radius = 190, .windup = 0.15, .recover = 0.05, .cc = .slow, .cc_amt = 0.10, .cc_dur = 1.25 },
    },
};

fn getPassiveCdTicks(h: *const c.comp.Hero) u16 {
    return @as(u16, h.kit.dyn.u[K.u_plo]) | (@as(u16, h.kit.dyn.u[K.u_phi]) << 8);
}
fn wHealBonusFrac(h: *const c.comp.Hero) f32 {
    if (h.rank[1] == 0 or h.kit.dyn.u[K.u_att] == 0) return 0.0;
    return 0.04 + 0.01 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
}
fn getAttachedHost(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) c.Entity {
    const p1 = h.kit.dyn.u[K.u_att];
    const team = c.teamOf(g, e);
    if (p1 == 0 or team >= 2 or p1 - 1 >= c.game.team_size) return .none;
    const host = g.heroes[team][p1 - 1];
    return if (!host.eql(e) and (if (c.unit(g, host)) |u| u.alive else false)) host else .none;
}
fn friendSlotIdx(self_slot: u8, ally_slot: u8) ?usize {
    if (ally_slot == self_slot or ally_slot >= c.game.team_size) return null;
    const idx: usize = if (ally_slot < self_slot) ally_slot else ally_slot - 1;
    return if (idx < 4) K.u_fbase + idx else null;
}
fn addFriendship(h: *c.comp.Hero, ally_slot: u8, pts: u8) void {
    const d = c.dyn(h);
    d.u[friendSlotIdx(h.slot, ally_slot) orelse return] +|= pts;
    var best_p1 = d.u[K.u_bf];
    var best_score: u8 = if (if (best_p1 != 0) friendSlotIdx(h.slot, best_p1 - 1) else null) |i| d.u[i] else 0;
    for (0..c.game.team_size) |s| {
        const sc = d.u[friendSlotIdx(h.slot, @intCast(s)) orelse continue];
        if (sc >= 2 and sc > best_score) {
            best_score = sc;
            best_p1 = @intCast(s + 1);
        }
    }
    d.u[K.u_bf] = best_p1;
}
fn findAttachCandidate(g: *c.Game, e: c.Entity, team: u8, origin: c.Vec2, cursor: c.Vec2, exclude: c.Entity) c.Entity {
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        if (!r.get(.unit).alive or r.get(.unit).team != team or r.e.eql(e) or r.e.eql(exclude) or r.get(.pos).p.dist(origin) > K.w_rng) continue;
        if (r.get(.pos).p.dist(cursor) < best_score) {
            best_score = r.get(.pos).p.dist(cursor);
            best = r.e;
        }
    }
    return best;
}
fn findMarkedBuff(b: *c.comp.Buffs, owner: c.Entity, lo: f32, hi: f32, active_only: bool) ?*c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(owner) and (!active_only or x.time > 0) and x.value >= lo and x.value < hi) return x;
    return null;
}
fn upsertMark(b: *c.comp.Buffs, owner: c.Entity, lo: f32, hi: f32, active_only: bool, val: f32, time: f32) void {
    if (findMarkedBuff(b, owner, lo, hi, active_only)) |x| {
        x.value = val;
        x.time = time;
    } else b.add(.{ .kind = .stats, .value = val, .time = time, .src = owner, .stats = .{} });
}
fn clearHostBuff(g: *c.Game, host: c.Entity, owner: c.Entity) void {
    const b = c.buf(g, host) orelse return;
    var changed = false;
    while (findMarkedBuff(b, owner, K.w_host - 0.1, K.w_host + 0.1, false)) |x| {
        x.* = .{};
        changed = true;
    }
    if (changed) b.settle();
}
fn detachW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, host: c.Entity, put_cd: bool) void {
    if (!host.isNone()) clearHostBuff(g, host, e);
    h.kit.dyn.u[K.u_att] = 0;
    g.fields.clearSlot(g, e, 1);
    if (put_cd) {
        h.cd[1] = if (h.level < 6) 10.0 else if (h.level < 11) 5.0 else 0.0;
        h.cd_max[1] = @max(1.0, h.cd[1]);
    }
}
fn snapToHost(g: *c.Game, e: c.Entity, host: c.Entity, sync_face: bool) void {
    const hf = if (c.pos(g, host)) |hps| hps.face else 0;
    const ap = c.kits.clampPos(g, e, c.posOf(g, host).sub(c.Vec2.fromAngle(hf).mul(K.w_off)));
    if (c.pos(g, e)) |pos| {
        pos.p = ap;
        pos.prev = ap;
        if (sync_face) pos.face = hf;
    }
}
fn startAttachDash(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, ally: c.Entity) void {
    const old_host = getAttachedHost(g, e, h);
    if (!old_host.isNone()) clearHostBuff(g, old_host, e);
    h.kit.dyn.u[K.u_att] = 0;
    h.kit.dyn.ent[0] = ally;
    h.kit.dyn.f[0] = 0.8;
    if (c.ord(g, e)) |o| o.* = .{};
    _ = c.dashUnit(g, e, .{ .cursor = c.posOf(g, ally), .range = K.w_rng + 150.0, .speed = K.w_spd, .slot = 1, .wall_mode = .free, .arc_h = 1.15 });
    g.fields.clearSlot(g, e, 1);
    if (g.fields.spawnTether(e, ally, team, c.posOf(g, e), 0, 1.5, 0, .magic)) |ti| {
        g.fields.list[ti].slot = 1;
        g.fields.list[ti].resolve_pull = false;
        g.fields.list[ti].anchor_ent = e;
    }
}
fn checkRWaveAllies(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, pr: *c.comp.Projectile, wave_pos: c.Vec2) void {
    const traveled = @max(0.0, pr.max_range - pr.left);
    const perp = c.Vec2.init(-pr.dir.y, pr.dir.x);
    const host = getAttachedHost(g, e, h);
    var mask: u8 = @intFromFloat(pr.curve);
    var hq = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (hq.next()) |hr| {
        const hu = hr.get(.unit);
        const ah = hr.get(.hero);
        if (!hu.alive or hu.team != team or ah.slot >= c.game.team_size) continue;
        const bit: u8 = @as(u8, 1) << @intCast(ah.slot);
        if ((mask & bit) != 0) continue;
        const rel = hr.get(.pos).p.sub(pr.start_p);
        const along = rel.dot(pr.dir);
        if (!((along >= -hu.radius - 20.0 and along <= traveled + hu.radius + 20.0 and @abs(rel.dot(perp)) <= K.r_hw + hu.radius) or (hr.e.eql(e) and wave_pos.dist(pr.start_p) < 120.0))) continue;
        mask |= bit;
        _ = c.healUnit(g, e, hr.e, pr.orbit_radius * (if (h.kit.dyn.u[K.u_bf] != 0 and ah.slot + 1 == h.kit.dyn.u[K.u_bf]) @as(f32, 1.30) else 1.0) * (if (hr.e.eql(host)) 1.0 + wHealBonusFrac(h) else 1.0));
        g.emit(.{ .area = .{ .p = hr.get(.pos).p, .dir = 0, .radius = hu.radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
    }
    pr.curve = @floatFromInt(mask);
}
fn fireRWave(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, origin: c.Vec2, dir: c.Vec2, wave_dmg: f32, wave_heal: f32) void {
    const wp = c.spawnLinear(g, e, origin.add(dir), null, wave_dmg, .{ .start = origin, .dir = dir, .speed = K.r_spd, .range = K.r_rng, .width = K.r_hw, .dtype = .magic, .pierce = true, .blockable = false, .reflectable = false, .vfx_slot = 3, .hit_style = def.abilities[3].style, .color = def.abilities[3].color });
    if (g.w.get(wp, .proj)) |pr| {
        pr.orbit_ttl = 0;
        pr.curve = 0;
        pr.orbit_radius = wave_heal;
        checkRWaveAllies(g, e, h, team, pr, origin);
    }
    g.emit(.{ .area = .{ .p = origin, .dir = dir.angle(), .radius = K.r_hw, .a = &def.abilities[3], .src = e, .variant = 0 } });
}
pub fn healAmp(h: *const c.comp.Hero) f32 {
    return 1.0 + wHealBonusFrac(h);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => c.manaLinear(h.rank[0], 50, 5),
        2 => c.manaLinear(h.rank[2], 80, 10),
        3 => 100,
        else => 0,
    };
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return !getAttachedHost(g, e, h).isNone() or !h.kit.dyn.ent[0].isNone();
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return getPassiveCdTicks(h) == 0;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (getPassiveCdTicks(h) > 0 or g.aliveUnit(target) == null) return;
    const st = c.st(g, e) orelse return;
    const heal_amt = c.effect.levelLerp(h.level, 20.0, 120.0) + 0.25 * st.ap;
    _ = c.healUnit(g, e, e, heal_amt);
    const host = getAttachedHost(g, e, h);
    if (!host.isNone()) {
        _ = c.healUnit(g, e, host, heal_amt * (1.0 + wHealBonusFrac(h)));
        if (c.hero(g, host)) |hh| addFriendship(h, hh.slot, 3);
    }
    const ticks: u16 = @intFromFloat(@min(65535.0, @max(0.0, @ceil(K.p_cd / c.dt))));
    h.kit.dyn.u[K.u_plo .. K.u_phi + 1].* = .{ @truncate(ticks), @truncate(ticks >> 8) };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.ability and !flags.proc and h.kit.dyn.u[K.u_att] != 0 and h.kit.dyn.u[K.u_att] == h.kit.dyn.u[K.u_bf]) _ = c.applyCc(g, src, dst, .slow, K.q_slow, 0.30);
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    detachW(g, e, h, getAttachedHost(g, e, h), false);
    h.kit.dyn.ent[0] = .none;
    h.kit.dyn.channel.active = false;
    g.fields.clearSlot(g, e, 3);
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    return !getAttachedHost(g, e, h).isNone() or !h.kit.dyn.ent[0].isNone();
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const h = c.hero(g, e) orelse return;
    if (getAttachedHost(g, e, h).isNone()) return;
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e) or (proj.vfx_slot != 0 and @abs(proj.size - K.q_sz) > 0.1)) continue;
        const ppos = pr.get(.pos);
        proj.dir = proj.dir.mul(0.80).add(c.dirTo(ppos.p, p).mul(0.20)).norm();
        ppos.face = proj.dir.angle();
    }
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.tag == K.r_tag) {
        f.p2 = c.dirTo(c.posOf(g, e), p);
    };
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (slot != 1) return true;
    if (!h.kit.dyn.ent[0].isNone()) return false;
    if (!getAttachedHost(g, e, h).isNone()) return true;
    return if (c.unit(g, e)) |u| !findAttachCandidate(g, e, u.team, c.posOf(g, e), c.posOf(g, e), .none).isNone() else false;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 1) return false;
    const host = getAttachedHost(g, e, h);
    if (host.isNone()) return false;
    const u = c.unit(g, e) orelse return false;
    const my_pos = c.posOf(g, e);
    const other = findAttachCandidate(g, e, u.team, my_pos, cursor, host);
    if (!other.isNone() and c.posOf(g, other).dist(cursor) <= 350) {
        startAttachDash(g, e, h, u.team, other);
        return true;
    }
    detachW(g, e, h, host, true);
    h.kit.dyn.ent[0] = .none;
    _ = c.dashUnit(g, e, .{ .cursor = cursor, .range = K.w_drng, .speed = K.w_dspd, .slot = 1, .wall_mode = .stop_at_wall, .arc_h = 0.85 });
    g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = 100, .a = &def.abilities[1], .src = e, .variant = 1 } });
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const my_pos = c.posOf(ctx.g, ctx.e);
    const host = getAttachedHost(ctx.g, ctx.e, ctx.h);
    switch (ctx.slot) {
        0 => _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, if (d.u[K.u_att] != 0 and d.u[K.u_att] == d.u[K.u_bf]) ctx.dmg * 1.25 else ctx.dmg, .{ .speed = K.q_spd, .range = if (!host.isNone()) 1050.0 else ctx.spell.def.range, .width = K.q_w, .dtype = .magic, .vfx_slot = 0, .hit_style = ctx.spell.def.style, .size = K.q_sz }),
        1 => {
            const ally = findAttachCandidate(ctx.g, ctx.e, u.team, my_pos, ctx.cursor, .none);
            if (!ally.isNone()) startAttachDash(ctx.g, ctx.e, ctx.h, u.team, ally);
        },
        2 => {
            const target = if (!host.isNone()) host else ctx.e;
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const shield_amt = 65.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.30 * ctx.stats.ap;
            const as_bonus = 0.25 + 0.025 * @as(f32, @floatFromInt(r_idx));
            c.shieldUnit(ctx.g, target, shield_amt, K.e_dur);
            if (c.buf(ctx.g, target)) |tb| {
                for (&tb.list) |*bx| if (bx.kind == .shield and bx.src.isNone() and @abs(bx.time - K.e_dur) < 0.05) {
                    bx.src = ctx.e;
                    break;
                };
                tb.add(.{ .kind = .stats, .value = as_bonus, .time = K.e_dur, .src = ctx.e, .stats = .{ .as_pct = as_bonus, .ms = 65 } });
            }
            if (!host.isNone()) {
                _ = c.healUnit(ctx.g, ctx.e, host, shield_amt * 0.50 * (1.0 + wHealBonusFrac(ctx.h)));
                if (c.hero(ctx.g, host)) |hh| {
                    if (c.st(ctx.g, host)) |hst| hh.mp = @min(hst.mp, hh.mp + (20.0 + 3.0 * @as(f32, @floatFromInt(r_idx))));
                    addFriendship(ctx.h, hh.slot, 2);
                }
            }
            ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, target), .dir = 0, .radius = 135, .a = ctx.spell.def, .src = ctx.e } });
        },
        3 => {
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            const dir = c.dirTo(my_pos, ctx.cursor);
            const wave_heal = 30.0 + 10.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 3))) + 0.10 * ctx.stats.ap;
            fireRWave(ctx.g, ctx.e, ctx.h, u.team, my_pos, dir, ctx.dmg, wave_heal);
            if (!host.isNone()) if (c.hero(ctx.g, host)) |hh| addFriendship(ctx.h, hh.slot, 3);
            d.f[1..3].* = .{ ctx.dmg, 0 };
            if (c.spawnZone(ctx.g, ctx.e, my_pos, 0, K.r_dur, .{ .slot = 3, .tag = K.r_tag, .no_vfx = true })) |f| {
                f.p2 = dir;
                f.heal = wave_heal;
                f.hp_ticks = 1;
            }
            c.startChannel(ctx.h, 3, K.r_dur, ctx.cursor, .none, true);
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const d = c.dyn(h);
    const cur_pcd = getPassiveCdTicks(h);
    if (cur_pcd > 0) d.u[K.u_plo .. K.u_phi + 1].* = .{ @truncate(cur_pcd - 1), @truncate((cur_pcd - 1) >> 8) };
    if (!d.ent[0].isNone()) {
        const ta = d.ent[0];
        const tu = g.aliveUnit(ta);
        const tah = c.hero(g, ta);
        if (tu == null or tah == null or tu.?.team != u.team) {
            d.ent[0] = .none;
            g.fields.clearSlot(g, e, 1);
        } else {
            d.f[0] -= c.dt;
            const m = c.mov(g, e);
            if (m == null or m.?.dash_t <= 0 or d.f[0] <= 0) {
                if (m) |mv| c.movement.stop(mv);
                d.u[K.u_att] = tah.?.slot + 1;
                d.ent[0] = .none;
                snapToHost(g, e, ta, false);
                addFriendship(h, tah.?.slot, 1);
                if (c.buf(g, ta)) |hb| upsertMark(hb, e, K.w_host - 0.1, K.w_host + 0.1, false, K.w_host, 0.25);
                g.fields.clearSlot(g, e, 1);
                g.emit(.{ .area = .{ .p = c.posOf(g, ta), .dir = 0, .radius = 120, .a = &def.abilities[1], .src = e, .variant = 0 } });
            }
        }
    }
    if (d.u[K.u_att] != 0) {
        const host = getAttachedHost(g, e, h);
        const broken = if (c.buf(g, e)) |yb| for ([_]c.comp.BuffKind{ .stun, .knockup, .root, .fear, .charm, .taunt, .suppress, .polymorph }) |k| {
            if (yb.has(k)) break true;
        } else false else false;
        if (host.isNone() or broken) detachW(g, e, h, host, broken) else {
            snapToHost(g, e, host, h.cast.slot >= 4 and !d.channel.active);
            if (c.mov(g, e)) |m| c.movement.stop(m);
            if (c.ord(g, e)) |o| o.* = .{};
            if (c.atk(g, e)) |at| at.windup = 0;
            if (c.buf(g, host)) |hb| upsertMark(hb, e, K.w_host - 0.1, K.w_host + 0.1, false, K.w_host, 0.25);
        }
    }
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e)) continue;
        const ppos = pr.get(.pos);
        if (proj.vfx_slot == 0) {
            if (proj.vfx_variant == 0 and (proj.max_range - proj.left) >= K.q_edist) {
                proj.vfx_variant = 1;
                proj.speed = K.q_emp;
                g.emit(.{ .area = .{ .p = ppos.p, .dir = ppos.face, .radius = 90, .a = &def.abilities[0], .src = e, .variant = 1 } });
            }
        } else if (proj.vfx_slot == 3) {
            const prev_n: usize = @intFromFloat(proj.orbit_ttl);
            if (proj.nhits > prev_n) {
                for (proj.hits[prev_n..proj.nhits]) |dst| if (g.aliveUnit(dst) != null) if (c.buf(g, dst)) |db| {
                    const bx = findMarkedBuff(db, e, K.r_base, K.r_base + 10.0, true);
                    const hits = @min(@as(u8, 5), (if (bx) |x| @as(u8, @intFromFloat(x.value - K.r_base)) else 0) + 1);
                    upsertMark(db, e, K.r_base, K.r_base + 10.0, true, K.r_base + @as(f32, @floatFromInt(hits)), 4.0);
                    _ = c.applyCc(g, e, dst, .slow, K.r_slow, @min(0.50, 0.10 * @as(f32, @floatFromInt(hits))));
                };
                proj.orbit_ttl = @floatFromInt(proj.nhits);
            }
            checkRWaveAllies(g, e, h, u.team, proj, ppos.p);
        }
    }
    const my_pos = c.posOf(g, e);
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.tag == K.r_tag) {
        f.p = my_pos;
        if (f.hp_ticks < K.r_waves) {
            d.f[2] += c.dt;
            if (d.f[2] >= K.r_iv) {
                d.f[2] -= K.r_iv;
                f.hp_ticks += 1;
                fireRWave(g, e, h, u.team, my_pos, f.p2, d.f[1], f.heal);
            }
        }
        if (f.hp_ticks >= K.r_waves) {
            f.* = .{};
        }
    };
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    const host = getAttachedHost(ctx.g, ctx.e, ctx.h);
    switch (ctx.slot) {
        1 => if (host.isNone()) {
            const ally = findAttachCandidate(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), ctx.p, ctx.p, .none);
            if (!ally.isNone()) return ctx.cast(c.posOf(ctx.g, ally));
        },
        2 => if (if (!host.isNone()) (if (c.hp(ctx.g, host)) |hhp| hhp.hp < hhp.max * 0.85 or ctx.dist <= 550 else false) else my_hp.hp < my_hp.max * 0.85 or ctx.dist <= 500) return ctx.cast(ctx.p),
        3 => if (ctx.dist <= ctx.a.range * 0.88 and (ctx.ehp.hp < ctx.ehp.max * 0.90 or !host.isNone())) return ctx.cast(ctx.tp),
        0 => return c.aiLead(ctx, ctx.a.range * 0.92, 0.20),
        else => {},
    }
    return false;
}

const t = c.std.testing;
fn rigYuumi(ally_x: f32, foe_x: f32) !c.Rig {
    var r = try c.Rig.init(.yuumi);
    r.maxFoe();
    r.g.teleport(r.ally, .{ .x = ally_x, .y = 7000 });
    r.foeAt(foe_x, 7000);
    r.run(0.05);
    r.fullMp();
    return r;
}
fn goYuumi(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "yuumi passive empowers attack and heals self and attached host" {
    var r = try rigYuumi(6500, 6750);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    try t.expect(empoweredAttack(r.g, r.me, h));
    c.hp(r.g, r.me).?.hp = c.hp(r.g, r.me).?.max * 0.5;
    c.hp(r.g, r.ally).?.hp = c.hp(r.g, r.ally).?.max * 0.5;
    const me_hp0 = r.myHp();
    const ally_hp0 = r.foeHp(r.ally);
    goYuumi(&r, 1, .{ .x = 6500, .y = 7000 }, 0.10);
    try t.expect(untargetable(r.g, r.me, h));
    onBasicAttack(r.g, r.me, r.foe);
    try t.expect(!empoweredAttack(r.g, r.me, h) and r.myHp() > me_hp0 and r.foeHp(r.ally) > ally_hp0);
}
test "yuumi W attaches, grants heal amp and untargetability, E shields and heals host" {
    var r = try rigYuumi(6500, 7600);
    defer r.deinit();
    const ally = for (1..c.game.team_size) |idx| {
        if (c.st(r.g, r.g.heroes[0][idx])) |cs| if (cs.mp > 20) break r.g.heroes[0][idx];
    } else r.ally;
    r.meAt(6200, 7000);
    r.g.teleport(ally, .{ .x = 6500, .y = 7000 });
    r.tick();
    const h = c.hero(r.g, r.me).?;
    goYuumi(&r, 1, .{ .x = 6500, .y = 7000 }, 0.25);
    try t.expect(!r.g.targetable(r.me, 1) and healAmp(h) > 1.04 and r.myPos().dist(c.posOf(r.g, ally)) <= K.w_off + 5.0);
    c.hp(r.g, ally).?.hp = c.hp(r.g, ally).?.max * 0.4;
    const ah = c.hero(r.g, ally).?;
    const ally_max_mp = c.st(r.g, ally).?.mp;
    if (ally_max_mp > 20) ah.mp = 10.0;
    const ally_hp0 = r.foeHp(ally);
    const ally_as0 = c.st(r.g, ally).?.as_pct;
    goYuumi(&r, 2, .{ .x = 6500, .y = 7000 }, 0.25);
    try t.expect(c.hp(r.g, ally).?.shield > 0 and r.foeHp(ally) > ally_hp0 and c.st(r.g, ally).?.as_pct > ally_as0 and (ally_max_mp <= 20 or ah.mp > 10.0));
    goYuumi(&r, 1, .{ .x = 6200, .y = 7000 }, 0.25);
    try t.expect(r.g.targetable(r.me, 1));
}
test "yuumi Q guides and slows, R fires 5 waves healing allies and damaging enemies" {
    var r = try rigYuumi(6400, 6850);
    defer r.deinit();
    const hp_q = r.foeHp(r.foe);
    goYuumi(&r, 0, .{ .x = 6850, .y = 7000 }, 0.65);
    try t.expect(r.foeHp(r.foe) < hp_q and r.hasBuff(r.foe, .slow));
    r.stop();
    c.hp(r.g, r.ally).?.hp = c.hp(r.g, r.ally).?.max * 0.35;
    c.hero(r.g, r.me).?.mp = c.st(r.g, r.me).?.mp;
    const hp_r0 = r.foeHp(r.foe);
    const a_r0 = r.foeHp(r.ally);
    goYuumi(&r, 3, .{ .x = 6850, .y = 7000 }, 0.30);
    const hp_r1 = r.foeHp(r.foe);
    try t.expect(hp_r1 < hp_r0);
    r.run(2.75);
    try t.expect(r.foeHp(r.foe) < hp_r1 and r.foeHp(r.ally) > a_r0);
}

//! 魔法猫咪 悠米 (Yuumi) — clean-room kit from docs/wiki/yuumi.md.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const u_attached_p1: usize = 0; // 0 = 脱离, 1..5 = 附身队友 slot + 1
const u_best_friend_p1: usize = 1; // 0 = 无, 1..5 = 好友 slot + 1
const u_p_cd_lo: usize = 2;
const u_p_cd_hi: usize = 3;
const u_friend_base: usize = 4; // 4..7 存储其余 4 名队友的好友度

const tag_r_channel: u8 = 81;

const q_proj_size: f32 = 41.5;
const q_proj_speed: f32 = 1100;
const q_proj_empowered_speed: f32 = 1380;
const q_proj_empower_dist: f32 = 340;
const q_proj_width: f32 = 45;
const q_slow_dur: f32 = 1.5;

const p_cooldown_sec: f32 = 12.0;
const w_attach_range: f32 = 700;
const w_attach_dash_speed: f32 = 2000;
const w_attach_offset: f32 = 82;
const w_host_buff_val: f32 = 771.0;
const w_detach_dash_range: f32 = 250;
const w_detach_dash_speed: f32 = 1200;

const e_buff_dur: f32 = 3.0;

const r_range: f32 = 1100;
const r_half_width: f32 = 190;
const r_wave_speed: f32 = 2400;
const r_wave_interval: f32 = 0.60;
const r_dur: f32 = 2.65;
const r_max_waves: u8 = 5;
const r_slow_dur: f32 = 1.25;
const r_hit_marker_base: f32 = 880.0;

pub const def: c.data.HeroDef = .{
    .name = "悠米",
    .title = "魔法猫咪",
    .role = "辅助",
    .lore = "来自班德尔城的魔法猫咪，带着魔典穿梭战场，附身友军并降下守护与魔法波浪。",
    .passive = .{
        "猫咪友谊",
        "周期性强化普攻，命中敌人时治疗自身20-120(+25%法强)（附身时同步治疗友军）。持续配合队友可建立好友关系获得额外效果。",
    },
    .base = .{
        .hp = 500,
        .mp = 440,
        .hp_regen = 1.0,
        .mp_regen = 2.0,
        .ad = 49,
        .ap = 0,
        .armor = 25,
        .mr = 25,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 425,
    },
    .per = .{
        .hp = 69,
        .mp = 45,
        .hp_regen = 0.11,
        .mp_regen = 0.10,
        .ad = 3.1,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.01,
    },
    .projectile_speed = 1600,
    .visual_base = .glint,
    .abilities = .{
        .{
            .name = "游猎导弹",
            .desc = "发射魔法导弹，命中造成60/95/130/165/200(+20%法强)魔法伤害与20%减速；附身期间可引导导弹转向，附身好友时威力提升。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 6.5,
            .mana = 50,
            .dmg = 60,
            .dmg_per = 35,
            .ap = 0.20,
            .dtype = .magic,
            .range = 850,
            .radius = 45,
            .speed = 1100,
            .windup = 0.10,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.20,
            .cc_dur = 1.5,
        },
        .{
            .name = "你和我!",
            .desc = "冲刺并附身到700码内的友方英雄身上，获得不可选中(除防御塔)与4%-8%治疗加成；再次激活可换乘或脱离。受到硬控脱离时进入10/5/0秒冷却。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 0,
            .mana = 0,
            .range = 700,
            .radius = 700,
            .windup = 0.0,
            .recover = 0.0,
        },
        .{
            .name = "旺盛精力",
            .desc = "为目标提供65/90/115/140/165(+30%法强)护盾与25%-35%攻速；附身时作用于友军并额外提供治疗与法力回复。",
            .kind = .special,
            .style = .mend,
            .cd = 10,
            .mana = 80,
            .range = 0,
            .radius = 350,
            .windup = 0.10,
            .recover = 0.05,
            .shield = 65,
            .shield_per = 25,
            .buff_dur = 3.0,
        },
        .{
            .name = "最终章节",
            .desc = "发射5波魔法波浪，每波治疗友军30/40/50(+10%法强)并对敌人造成75/125/175(+25%法强)魔法伤害与10%-50%叠加减速。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 10,
            .mana = 100,
            .dmg = 75,
            .dmg_per = 50,
            .ap = 0.25,
            .dtype = .magic,
            .range = 1100,
            .radius = 190,
            .windup = 0.15,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.10,
            .cc_dur = 1.25,
        },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{
        .dorans_ring,
        .ionian_boots,
        .rylais,
        .liandrys,
        .zhonyas,
        .rabadons,
        .void_staff,
    },
};

fn getPassiveCdTicks(h: *const c.comp.Hero) u16 {
    return @as(u16, h.kit.dyn.u[u_p_cd_lo]) | (@as(u16, h.kit.dyn.u[u_p_cd_hi]) << 8);
}

fn setPassiveCdSec(h: *c.comp.Hero, sec: f32) void {
    const ticks_f = @max(0.0, @ceil(sec / c.dt));
    const ticks: u16 = @intFromFloat(@min(65535.0, ticks_f));
    h.kit.dyn.u[u_p_cd_lo] = @truncate(ticks);
    h.kit.dyn.u[u_p_cd_hi] = @truncate(ticks >> 8);
}

fn tickPassiveCd(h: *c.comp.Hero) void {
    const cur = getPassiveCdTicks(h);
    if (cur > 0) {
        const next = cur - 1;
        h.kit.dyn.u[u_p_cd_lo] = @truncate(next);
        h.kit.dyn.u[u_p_cd_hi] = @truncate(next >> 8);
    }
}

fn wHealBonusFrac(h: *const c.comp.Hero) f32 {
    if (h.rank[1] == 0 or h.kit.dyn.u[u_attached_p1] == 0) return 0.0;
    return 0.04 + 0.01 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
}

fn wDetachCd(level: u8) f32 {
    if (level < 6) return 10.0;
    if (level < 11) return 5.0;
    return 0.0;
}

fn getAttachedHost(g: *const Game, e: Entity, h: *const c.comp.Hero) Entity {
    const p1 = h.kit.dyn.u[u_attached_p1];
    if (p1 == 0) return .none;
    const slot = p1 - 1;
    const team = c.teamOf(g, e);
    if (team >= 2 or slot >= c.game.team_size) return .none;
    const host = g.heroes[team][slot];
    if (host.eql(e)) return .none;
    const u = g.w.get(host, .unit) orelse return .none;
    return if (u.alive) host else .none;
}

fn isAttachedToBestFriend(h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[u_attached_p1] != 0 and h.kit.dyn.u[u_attached_p1] == h.kit.dyn.u[u_best_friend_p1];
}

fn friendSlotIdx(self_slot: u8, ally_slot: u8) ?usize {
    if (ally_slot == self_slot or ally_slot >= c.game.team_size) return null;
    const idx: usize = if (ally_slot < self_slot) ally_slot else ally_slot - 1;
    return if (idx < 4) u_friend_base + idx else null;
}

fn addFriendship(h: *c.comp.Hero, ally_slot: u8, pts: u8) void {
    const ui = friendSlotIdx(h.slot, ally_slot) orelse return;
    h.kit.dyn.u[ui] +|= pts;

    var best_p1: u8 = h.kit.dyn.u[u_best_friend_p1];
    var best_score: u8 = if (best_p1 != 0) blk: {
        const bi = friendSlotIdx(h.slot, best_p1 - 1) orelse break :blk 0;
        break :blk h.kit.dyn.u[bi];
    } else 0;

    for (0..c.game.team_size) |s| {
        const slot: u8 = @intCast(s);
        const fi = friendSlotIdx(h.slot, slot) orelse continue;
        const sc = h.kit.dyn.u[fi];
        if (sc >= 2 and sc > best_score) {
            best_score = sc;
            best_p1 = slot + 1;
        }
    }
    h.kit.dyn.u[u_best_friend_p1] = best_p1;
}

fn findAttachCandidate(g: *Game, e: Entity, team: u8, origin: Vec2, cursor: Vec2, exclude: Entity) Entity {
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or r.e.eql(e) or r.e.eql(exclude)) continue;
        const ap = r.get(.pos).p;
        if (ap.dist(origin) > w_attach_range) continue;
        const score = ap.dist(cursor);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn hasHardCcOnYuumi(b: *const c.comp.Buffs) bool {
    const hard = [_]c.comp.BuffKind{ .stun, .knockup, .root, .fear, .charm, .taunt, .suppress, .polymorph };
    for (hard) |k| {
        if (b.has(k)) return true;
    }
    return false;
}

fn rHitCount(g: *const Game, dst: Entity, owner: Entity) u8 {
    const b = g.w.get(dst, .buffs) orelse return 0;
    for (b.list) |x| {
        if (x.kind == .stats and x.time > 0 and x.src.eql(owner) and x.value >= r_hit_marker_base and x.value < r_hit_marker_base + 10.0) {
            return @intFromFloat(x.value - r_hit_marker_base);
        }
    }
    return 0;
}

fn setRHitCount(g: *Game, dst: Entity, owner: Entity, count: u8) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.time > 0 and x.src.eql(owner) and x.value >= r_hit_marker_base and x.value < r_hit_marker_base + 10.0) {
            x.value = r_hit_marker_base + @as(f32, @floatFromInt(count));
            x.time = 4.0;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = r_hit_marker_base + @as(f32, @floatFromInt(count)), .time = 4.0, .src = owner, .stats = .{} });
}

fn clearHostBuff(g: *Game, host: Entity, owner: Entity) void {
    if (host.isNone()) return;
    const b = g.w.get(host, .buffs) orelse return;
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(owner) and @abs(x.value - w_host_buff_val) < 0.1) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn syncHostBuff(g: *Game, host: Entity, owner: Entity) void {
    const b = g.w.get(host, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(owner) and @abs(x.value - w_host_buff_val) < 0.1) {
            x.time = 0.25;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = w_host_buff_val, .time = 0.25, .src = owner, .stats = .{} });
}

fn attachOffsetPos(g: *Game, e: Entity, host: Entity) Vec2 {
    const hp_pos = c.posOf(g, host);
    const host_face = if (g.w.get(host, .pos)) |hps| hps.face else 0;
    const raw = hp_pos.sub(Vec2.fromAngle(host_face).mul(w_attach_offset));
    return c.kits.clampPos(g, e, raw);
}

fn spawnWTether(g: *Game, e: Entity, target: Entity, team: u8) void {
    g.fields.clearSlot(g, e, 1);
    if (g.fields.spawnTether(e, target, team, c.posOf(g, e), 0, 1.5, 0, .magic)) |ti| {
        g.fields.list[ti].slot = 1;
        g.fields.list[ti].resolve_pull = false;
        g.fields.list[ti].anchor_ent = e;
    }
}

fn startAttachDash(g: *Game, e: Entity, h: *c.comp.Hero, team: u8, ally: Entity) void {
    const old_host = getAttachedHost(g, e, h);
    if (!old_host.isNone()) clearHostBuff(g, old_host, e);
    h.kit.dyn.u[u_attached_p1] = 0;
    h.kit.dyn.ent[0] = ally;
    h.kit.dyn.f[0] = 0.8;
    const ap = c.posOf(g, ally);
    if (g.w.get(e, .order)) |o| o.* = .{};
    _ = c.effect.dashUnit(g, e, .{
        .cursor = ap,
        .range = w_attach_range + 150.0,
        .speed = w_attach_dash_speed,
        .slot = 1,
        .wall_mode = .free,
        .arc_h = 1.15,
    });
    spawnWTether(g, e, ally, team);
}

fn checkRWaveAllies(g: *Game, e: Entity, h: *c.comp.Hero, team: u8, pr: *c.comp.Projectile, wave_pos: Vec2) void {
    const traveled = @max(0.0, pr.max_range - pr.left);
    const bf = h.kit.dyn.u[u_best_friend_p1];
    const perp = Vec2.init(-pr.dir.y, pr.dir.x);
    const host = getAttachedHost(g, e, h);
    const wave_heal = pr.orbit_radius;
    var mask: u8 = @intFromFloat(pr.curve);

    var hq = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (hq.next()) |hr| {
        const hu = hr.get(.unit);
        if (!hu.alive or hu.team != team) continue;
        const ah = hr.get(.hero);
        if (ah.slot >= c.game.team_size) continue;
        const bit: u8 = @as(u8, 1) << @intCast(ah.slot);
        if ((mask & bit) != 0) continue;

        const ap = hr.get(.pos).p;
        const rel = ap.sub(pr.start_p);
        const along = rel.dot(pr.dir);
        const in_wave = (along >= -hu.radius - 20.0 and along <= traveled + hu.radius + 20.0 and @abs(rel.dot(perp)) <= r_half_width + hu.radius) or (hr.e.eql(e) and wave_pos.dist(pr.start_p) < 120.0);
        if (!in_wave) continue;

        mask |= bit;
        const bf_mult: f32 = if (bf != 0 and ah.slot + 1 == bf) 1.30 else 1.0;
        const w_mult: f32 = if (hr.e.eql(host)) 1.0 + wHealBonusFrac(h) else 1.0;
        _ = c.effect.healUnit(g, e, hr.e, wave_heal * bf_mult * w_mult);
        g.emit(.{ .area = .{ .p = ap, .dir = 0, .radius = hu.radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
    }
    pr.curve = @floatFromInt(mask);
}

fn fireRWave(g: *Game, e: Entity, h: *c.comp.Hero, team: u8, origin: Vec2, dir: Vec2, wave_dmg: f32, wave_heal: f32) void {
    const ang = dir.angle();
    const wp = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = team,
        .start = origin,
        .dir = dir,
        .speed = r_wave_speed,
        .range = r_range,
        .width = r_half_width,
        .dmg = wave_dmg,
        .dtype = .magic,
        .flags = .{ .ability = true },
        .pierce = true,
        .blockable = false,
        .reflectable = false,
        .ability = null,
        .vfx_slot = 3,
        .hit_style = def.abilities[3].style,
        .color = def.abilities[3].color,
    });
    if (g.w.get(wp, .proj)) |pr| {
        pr.orbit_ttl = 0;
        pr.curve = 0;
        pr.orbit_radius = wave_heal;
        checkRWaveAllies(g, e, h, team, pr, origin);
    }
    g.emit(.{ .area = .{ .p = origin, .dir = ang, .radius = r_half_width, .a = &def.abilities[3], .src = e, .variant = 0 } });
}

pub fn healAmp(h: *const c.comp.Hero) f32 {
    return 1.0 + wHealBonusFrac(h);
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 50 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))),
        1 => 0,
        2 => 80 + 10 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5))),
        3 => 100,
        else => 0,
    };
}

pub fn untargetable(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    return !getAttachedHost(g, e, h).isNone() or !h.kit.dyn.ent[0].isNone();
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const c.comp.Hero) bool {
    return getPassiveCdTicks(h) == 0;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (getPassiveCdTicks(h) > 0) return;
    if (g.aliveUnit(target) == null) return;
    const st = g.w.get(e, .stats) orelse return;
    const heal_amt = c.effect.levelLerp(h.level, 20.0, 120.0) + 0.25 * st.ap;
    _ = c.effect.healUnit(g, e, e, heal_amt);

    const host = getAttachedHost(g, e, h);
    if (!host.isNone()) {
        _ = c.effect.healUnit(g, e, host, heal_amt * (1.0 + wHealBonusFrac(h)));
        if (g.w.get(host, .hero)) |hh| addFriendship(h, hh.slot, 3);
    }
    setPassiveCdSec(h, p_cooldown_sec);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc) return;
    if (isAttachedToBestFriend(h)) {
        _ = c.effect.applyCc(g, src, dst, .slow, q_slow_dur, 0.30);
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const host = getAttachedHost(g, e, h);
    if (!host.isNone()) clearHostBuff(g, host, e);
    h.kit.dyn.u[u_attached_p1] = 0;
    h.kit.dyn.ent[0] = .none;
    h.kit.dyn.channel.active = false;
    g.fields.clearSlot(g, e, 1);
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == tag_r_channel) f.* = .{};
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, _: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    return !getAttachedHost(g, e, h).isNone() or !h.kit.dyn.ent[0].isNone();
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const host = getAttachedHost(g, e, h);
    if (host.isNone()) return;

    // 附身时可引导飞行中的 Q 游猎导弹转向鼠标位置
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e) or (proj.vfx_slot != 0 and @abs(proj.size - q_proj_size) > 0.1)) continue;
        const ppos = pr.get(.pos);
        const want = c.dirTo(ppos.p, p);
        proj.dir = proj.dir.mul(0.80).add(want.mul(0.20)).norm();
        ppos.face = proj.dir.angle();
    }

    // 附身引导 R 时同步波浪朝向
    const my_pos = c.posOf(g, e);
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.tag == tag_r_channel) {
            f.p2 = c.dirTo(my_pos, p);
        }
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, _: ?Vec2) bool {
    if (slot == 1) {
        if (!h.kit.dyn.ent[0].isNone()) return false;
        if (getAttachedHost(g, e, h).isNone()) {
            const u = g.w.get(e, .unit) orelse return false;
            return !findAttachCandidate(g, e, u.team, c.posOf(g, e), c.posOf(g, e), .none).isNone();
        }
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 1) return false;
    const host = getAttachedHost(g, e, h);
    if (host.isNone()) return false;
    const u = g.w.get(e, .unit) orelse return false;
    const my_pos = c.posOf(g, e);

    // 若光标附近有另一位可附身友军则飞扑换乘，否则脱离并朝光标跃出
    const other = findAttachCandidate(g, e, u.team, my_pos, cursor, host);
    if (!other.isNone() and c.posOf(g, other).dist(cursor) <= 350) {
        startAttachDash(g, e, h, u.team, other);
        return true;
    }

    clearHostBuff(g, host, e);
    h.kit.dyn.u[u_attached_p1] = 0;
    h.kit.dyn.ent[0] = .none;
    g.fields.clearSlot(g, e, 1);
    const cd_val = wDetachCd(h.level);
    h.cd[1] = cd_val;
    h.cd_max[1] = @max(1.0, cd_val);
    _ = c.effect.dashUnit(g, e, .{
        .cursor = cursor,
        .range = w_detach_dash_range,
        .speed = w_detach_dash_speed,
        .slot = 1,
        .wall_mode = .stop_at_wall,
        .arc_h = 0.85,
    });
    g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = 100, .a = &def.abilities[1], .src = e, .variant = 1 } });
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const u = g.w.get(e, .unit) orelse return;
    const my_pos = c.posOf(g, e);
    const host = getAttachedHost(g, e, h);

    switch (ctx.slot) {
        0 => {
            // Q: 游猎导弹，附身射程与好友伤害提升
            const dir = c.dirTo(my_pos, ctx.cursor);
            const q_range: f32 = if (!host.isNone()) 1050.0 else ctx.spell.def.range;
            const dmg = if (isAttachedToBestFriend(h)) ctx.dmg * 1.25 else ctx.dmg;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = my_pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = q_proj_speed,
                .range = q_range,
                .width = q_proj_width,
                .dmg = dmg,
                .dtype = .magic,
                .ability = ctx.spell.def,
                .vfx_slot = 0,
                .hit_style = ctx.spell.def.style,
                .color = ctx.spell.def.color,
                .size = q_proj_size,
            });
        },
        1 => {
            // W: 冲刺并附身 700 码内友方英雄
            const ally = findAttachCandidate(g, e, u.team, my_pos, ctx.cursor, .none);
            if (ally.isNone()) return;
            startAttachDash(g, e, h, u.team, ally);
        },
        2 => {
            // E: 护盾 + 攻速/移速；附身时作用于宿主并额外提供治疗与法力回复
            const target = if (!host.isNone()) host else e;
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const shield_amt = 65.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.30 * ctx.stats.ap;
            const as_bonus = 0.25 + 0.025 * @as(f32, @floatFromInt(r_idx));
            c.effect.shieldUnit(g, target, shield_amt, e_buff_dur);
            if (g.w.get(target, .buffs)) |tb| {
                for (&tb.list) |*bx| {
                    if (bx.kind == .shield and bx.src.isNone() and @abs(bx.time - e_buff_dur) < 0.05) {
                        bx.src = e;
                        break;
                    }
                }
                tb.add(.{
                    .kind = .stats,
                    .value = as_bonus,
                    .time = e_buff_dur,
                    .src = e,
                    .stats = .{ .as_pct = as_bonus, .ms = 65 },
                });
            }
            if (!host.isNone()) {
                const heal_amt = shield_amt * 0.50 * (1.0 + wHealBonusFrac(h));
                _ = c.effect.healUnit(g, e, host, heal_amt);
                if (g.w.get(host, .hero)) |hh| {
                    if (g.w.get(host, .stats)) |hst| {
                        const mp_gain = 20.0 + 3.0 * @as(f32, @floatFromInt(r_idx));
                        hh.mp = @min(hst.mp, hh.mp + mp_gain);
                    }
                    addFriendship(h, hh.slot, 2);
                }
            }
            g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = 0, .radius = 135, .a = ctx.spell.def, .src = e } });
        },
        3 => {
            // R: 5 波最终章节魔法波浪
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == tag_r_channel) f.* = .{};
            }
            const dir = c.dirTo(my_pos, ctx.cursor);
            const r_idx = c.rankIdx(ctx.spell.rank, 3);
            const wave_heal = 30.0 + 10.0 * @as(f32, @floatFromInt(r_idx)) + 0.10 * ctx.stats.ap;
            fireRWave(g, e, h, u.team, my_pos, dir, ctx.dmg, wave_heal);

            if (!host.isNone()) {
                if (g.w.get(host, .hero)) |hh| addFriendship(h, hh.slot, 3);
            }
            h.kit.dyn.f[1] = ctx.dmg;
            h.kit.dyn.f[2] = 0;
            if (g.fields.spawnGroundZone(e, u.team, my_pos, 0, r_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].p2 = dir;
                g.fields.list[idx].heal = wave_heal;
                g.fields.list[idx].hp_ticks = 1;
                g.fields.list[idx].tag = tag_r_channel;
                g.fields.list[idx].slot = 3;
                g.fields.list[idx].no_vfx = true;
            }
            c.startChannel(h, 3, r_dur, ctx.cursor, .none, true);
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    tickPassiveCd(h);

    // 0. W 附身冲刺跟踪与落地附着
    if (!h.kit.dyn.ent[0].isNone()) {
        const target_ally = h.kit.dyn.ent[0];
        const tu = g.aliveUnit(target_ally);
        const tah = g.w.get(target_ally, .hero);
        if (tu == null or tah == null or tu.?.team != u.team) {
            h.kit.dyn.ent[0] = .none;
            g.fields.clearSlot(g, e, 1);
        } else {
            h.kit.dyn.f[0] -= c.dt;
            const m = g.w.get(e, .mover);
            const finished = (m == null or m.?.dash_t <= 0 or h.kit.dyn.f[0] <= 0);
            if (finished) {
                if (m) |mv| c.movement.stop(mv);
                h.kit.dyn.u[u_attached_p1] = tah.?.slot + 1;
                h.kit.dyn.ent[0] = .none;
                const attach_p = attachOffsetPos(g, e, target_ally);
                if (g.w.get(e, .pos)) |pos| {
                    pos.p = attach_p;
                    pos.prev = attach_p;
                }
                addFriendship(h, tah.?.slot, 1);
                syncHostBuff(g, target_ally, e);
                g.fields.clearSlot(g, e, 1);
                g.emit(.{ .area = .{ .p = c.posOf(g, target_ally), .dir = 0, .radius = 120, .a = &def.abilities[1], .src = e, .variant = 0 } });
            }
        }
    }

    // 1. 维护 W 附身状态与受硬控脱落惩罚
    if (h.kit.dyn.u[u_attached_p1] != 0) {
        const host = getAttachedHost(g, e, h);
        const b = g.w.get(e, .buffs);
        const broken_by_cc = if (b) |yb| hasHardCcOnYuumi(yb) else false;
        if (host.isNone() or broken_by_cc) {
            if (!host.isNone()) clearHostBuff(g, host, e);
            h.kit.dyn.u[u_attached_p1] = 0;
            g.fields.clearSlot(g, e, 1);
            if (broken_by_cc) {
                const cd_val = wDetachCd(h.level);
                h.cd[1] = cd_val;
                h.cd_max[1] = @max(1.0, cd_val);
            }
        } else {
            const ap = attachOffsetPos(g, e, host);
            const host_face = if (g.w.get(host, .pos)) |hps| hps.face else 0;
            if (g.w.get(e, .pos)) |pos| {
                pos.p = ap;
                pos.prev = ap;
                if (h.cast.slot >= 4 and !h.kit.dyn.channel.active) pos.face = host_face;
            }
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (g.w.get(e, .order)) |o| o.* = .{};
            if (g.w.get(e, .attack)) |at| at.windup = 0;
            syncHostBuff(g, host, e);
        }
    }

    // 2. 推进 Q 飞弹中段强化 & R 波浪实时碰撞/减速/治疗
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e)) continue;
        const ppos = pr.get(.pos);
        if (proj.vfx_slot == 0) {
            if (proj.vfx_variant == 0 and (proj.max_range - proj.left) >= q_proj_empower_dist) {
                proj.vfx_variant = 1;
                proj.speed = q_proj_empowered_speed;
                g.emit(.{ .area = .{ .p = ppos.p, .dir = ppos.face, .radius = 90, .a = &def.abilities[0], .src = e, .variant = 1 } });
            }
        } else if (proj.vfx_slot == 3) {
            const prev_n: usize = @intFromFloat(proj.orbit_ttl);
            if (proj.nhits > prev_n) {
                for (proj.hits[prev_n..proj.nhits]) |dst| {
                    if (g.aliveUnit(dst) == null) continue;
                    const hits = @min(@as(u8, 5), rHitCount(g, dst, e) + 1);
                    setRHitCount(g, dst, e, hits);
                    const slow_amt: f32 = @min(0.50, 0.10 * @as(f32, @floatFromInt(hits)));
                    _ = c.effect.applyCc(g, e, dst, .slow, r_slow_dur, slow_amt);
                }
                proj.orbit_ttl = @floatFromInt(proj.nhits);
            }
            checkRWaveAllies(g, e, h, u.team, proj, ppos.p);
        }
    }

    // 3. 推进 R 最终章节后续 4 波魔法波浪
    const my_pos = c.posOf(g, e);
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e) or f.tag != tag_r_channel) continue;
        f.p = my_pos;
        if (f.hp_ticks >= r_max_waves) {
            f.* = .{};
            continue;
        }
        h.kit.dyn.f[2] += c.dt;
        if (h.kit.dyn.f[2] >= r_wave_interval) {
            h.kit.dyn.f[2] -= r_wave_interval;
            f.hp_ticks += 1;
            fireRWave(g, e, h, u.team, my_pos, f.p2, h.kit.dyn.f[1], f.heal);
            if (f.hp_ticks >= r_max_waves) f.* = .{};
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    const my_hp = g.w.get(e, .health) orelse return false;
    const host = getAttachedHost(g, e, h);
    switch (slot) {
        1 => {
            if (host.isNone()) {
                const ally = findAttachCandidate(g, e, c.teamOf(g, e), p, p, .none);
                if (!ally.isNone()) {
                    g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, ally) } });
                    return true;
                }
            }
        },
        2 => {
            const need_heal = if (!host.isNone()) blk: {
                const hhp = g.w.get(host, .health) orelse break :blk false;
                break :blk hhp.hp < hhp.max * 0.85 or dist <= 550;
            } else my_hp.hp < my_hp.max * 0.85 or dist <= 500;
            if (need_heal) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                return true;
            }
        },
        3 => if (dist <= a.range * 0.88 and (ehp.hp < ehp.max * 0.90 or !host.isNone())) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "yuumi passive empowers attack and heals self and attached host" {
    const g = try c.testDuel(.yuumi);
    defer g.destroy();
    const me = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(me, .{ .x = 6400, .y = 7000 });
    g.teleport(ally, .{ .x = 6500, .y = 7000 });
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    c.runSim(g, 0.05);
    const h = g.w.get(me, .hero).?;
    h.mp = g.w.get(me, .stats).?.mp;

    try std.testing.expect(empoweredAttack(g, me, h));
    g.w.get(me, .health).?.hp = g.w.get(me, .health).?.max * 0.5;
    g.w.get(ally, .health).?.hp = g.w.get(ally, .health).?.max * 0.5;
    const me_hp0 = g.w.get(me, .health).?.hp;
    const ally_hp0 = g.w.get(ally, .health).?.hp;

    g.command(me, .{ .cast = .{ .slot = 1, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.10);
    try std.testing.expect(untargetable(g, me, h));

    onBasicAttack(g, me, foe);
    try std.testing.expect(!empoweredAttack(g, me, h));
    try std.testing.expect(g.w.get(me, .health).?.hp > me_hp0);
    try std.testing.expect(g.w.get(ally, .health).?.hp > ally_hp0);
}

test "yuumi W attaches, grants heal amp and untargetability, E shields and heals host" {
    const g = try c.testDuel(.yuumi);
    defer g.destroy();
    const me = g.player;
    var ally = g.heroes[0][1];
    for (1..c.game.team_size) |idx| {
        const cand = g.heroes[0][idx];
        if (g.w.get(cand, .stats)) |cs| if (cs.mp > 20) {
            ally = cand;
            break;
        };
    }
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(me, .{ .x = 6200, .y = 7000 });
    g.teleport(ally, .{ .x = 6500, .y = 7000 });
    g.teleport(foe, .{ .x = 7600, .y = 7000 });
    c.runSim(g, 0.05);
    const h = g.w.get(me, .hero).?;
    h.mp = g.w.get(me, .stats).?.mp;

    g.command(me, .{ .cast = .{ .slot = 1, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(!g.targetable(me, 1));
    try std.testing.expect(healAmp(h) > 1.04);
    try std.testing.expect(c.posOf(g, me).dist(c.posOf(g, ally)) <= w_attach_offset + 5.0);

    // E 附身提供护盾、攻速、治疗与回蓝
    g.w.get(ally, .health).?.hp = g.w.get(ally, .health).?.max * 0.4;
    const ah = g.w.get(ally, .hero).?;
    const ally_max_mp = g.w.get(ally, .stats).?.mp;
    if (ally_max_mp > 20) ah.mp = 10.0;
    const ally_hp_before = g.w.get(ally, .health).?.hp;
    const ally_as_before = g.w.get(ally, .stats).?.as_pct;

    g.command(me, .{ .cast = .{ .slot = 2, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 0);
    try std.testing.expect(g.w.get(ally, .health).?.hp > ally_hp_before);
    if (ally_max_mp > 20) try std.testing.expect(ah.mp > 10.0);
    try std.testing.expect(g.w.get(ally, .stats).?.as_pct > ally_as_before);

    // 再次激活 W 脱离附身
    g.command(me, .{ .cast = .{ .slot = 1, .at = .{ .x = 6200, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.targetable(me, 1));
}

test "yuumi Q guides and slows, R fires 5 waves healing allies and damaging enemies" {
    const g = try c.testDuel(.yuumi);
    defer g.destroy();
    const me = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(me, .{ .x = 6400, .y = 7000 });
    g.teleport(ally, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    c.runSim(g, 0.05);
    const h = g.w.get(me, .hero).?;
    h.mp = g.w.get(me, .stats).?.mp;

    // 1. Q 游猎导弹命中与减速
    const foe_hp_q = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_q);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // 2. R 最终章节发射 5 波，持续造成伤害并治疗友军
    g.command(me, .stop);
    g.w.get(ally, .health).?.hp = g.w.get(ally, .health).?.max * 0.35;
    h.mp = g.w.get(me, .stats).?.mp;
    const foe_hp_r0 = g.w.get(foe, .health).?.hp;
    const ally_hp_r0 = g.w.get(ally, .health).?.hp;

    g.command(me, .{ .cast = .{ .slot = 3, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.30);
    const foe_hp_r1 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp_r1 < foe_hp_r0);

    c.runSim(g, 2.75);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_r1);
    try std.testing.expect(g.w.get(ally, .health).?.hp > ally_hp_r0);
}

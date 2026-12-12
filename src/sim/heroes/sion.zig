const c = @import("common.zig");

const T = .{ .w_shield = @as(f32, 7201.0), .e_win = @as(f32, 7202.0), .w_guard = @as(f32, 7203.0), .e_shred = @as(f32, 7204.0), .w_field = @as(u8, 72) };
const U = .{ .zombie = 0, .z_ticks = 1, .respawn = 2, .flags = 3, .w_on = 4, .w_ticks = 5, .w_lo = 6, .w_hi = 7 };
const FL = .{ .q = @as(u8, 1), .r = @as(u8, 2), .surge = @as(u8, 4), .q_charged = @as(u8, 8) };

pub const def: c.data.HeroDef = .{
    .name = "赛恩",
    .title = "亡灵战神",
    .role = "坦克 / 战士",
    .lore = "即便身躯破碎，不灭的战意仍将驱使他碾碎挡路的一切。",
    .passive = .{ "死亡荣耀", "死亡 1.5 秒后复生为僵尸，获得 100% 最大生命值但持续流逝，并获得攻速、吸血与移速加成。" },
    .base = .{ .hp = 655, .mp = 400, .hp_regen = 1.5, .mp_regen = 1.6, .ad = 68, .armor = 32, .mr = 32, .attack_speed = 0.679, .ms = 345, .range = 175 },
    .per = .{ .hp = 87, .mp = 45, .hp_regen = 0.16, .mp_regen = 0.15, .ad = 4.0, .armor = 4.2, .mr = 2.05, .as_pct = 0.013 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_shield, .steelcaps, .heartsteel, .sunfire_aegis, .unending_despair, .overlords_bloodmail, .jaksho },
    .abilities = .{
        .{ .name = "毁灭粉碎", .desc = "蓄力至多 2 秒后重击前方，射程随蓄力提升至 500-850 码；蓄满 1 秒以上击飞并眩晕", .kind = .special, .style = .zone_phys, .cd = 10.0, .cd_per = 1.0, .mana = 45, .dmg = 40, .dmg_per = 20, .ad = 0.80, .dtype = .physical, .range = 850, .radius = 160, .windup = 0.0, .recover = 0.15, .cc = .stun, .cc_dur = 1.25 },
        .{ .name = "灵魂熔炉", .desc = "被动击杀永久提升最大生命值；主动获护盾，1 秒后可引爆造成 14% 目标最大生命值魔法伤害", .kind = .special, .style = .buff_shield, .cd = 15.0, .cd_per = 1.0, .mana = 65, .dmg = 40, .dmg_per = 25, .ap = 0.40, .dtype = .magic, .range = 525, .radius = 525, .windup = 0.0, .recover = 0.0 },
        .{ .name = "杀手怒吼", .desc = "发射冲击波减速 40%-60% 并削减 25% 护甲，击退小兵时射程延伸至 1350 码", .kind = .special, .style = .bolt_magic, .cd = 12.0, .cd_per = 1.0, .mana = 35, .dmg = 65, .dmg_per = 35, .ap = 0.55, .dtype = .magic, .range = 1350, .radius = 75, .speed = 1800, .windup = 0.15, .recover = 0.10, .cc = .slow, .cc_amt = 0.40, .cc_dur = 2.5 },
        .{ .name = "无可阻挡的冲锋", .desc = "不可阻挡地冲锋至多 8 秒并可穿墙与转向，撞击英雄或再按停止时造成范围伤害与眩晕", .kind = .special, .style = .ult_control, .cd = 140.0, .cd_per = 40.0, .mana = 100, .dmg = 150, .dmg_per = 75, .dtype = .physical, .range = 10000, .radius = 260, .speed = 950, .windup = 0.15, .recover = 0.15, .cc = .stun, .cc_dur = 1.75 },
    },
};

const T_W_MIN: u8 = @intFromFloat(@round(1.0 / c.dt));
const T_W_MAX: u8 = @intFromFloat(@round(6.0 / c.dt));
const T_R_MIN: u8 = @intFromFloat(@round(0.3 / c.dt));

fn rkF(r: u8, comptime m: usize) f32 {
    return @floatFromInt(c.rankIdx(r, m));
}
fn bonusHpFromW(h: *const c.comp.Hero) u16 {
    return @as(u16, h.kit.dyn.u[U.w_lo]) | (@as(u16, h.kit.dyn.u[U.w_hi]) << 8);
}
fn hasFlag(h: *const c.comp.Hero, flag: u8) bool {
    return (h.kit.dyn.u[U.flags] & flag) != 0;
}
fn setFlag(h: *c.comp.Hero, flag: u8, on: bool) void {
    if (on) h.kit.dyn.u[U.flags] |= flag else h.kit.dyn.u[U.flags] &= ~flag;
}
fn clearZombie(h: *c.comp.Hero) void {
    h.kit.dyn.u[U.zombie], h.kit.dyn.u[U.z_ticks] = .{ 0, 0 };
    setFlag(h, FL.surge, false);
}
fn setBuffTag(g: *c.Game, src: c.Entity, dst: c.Entity, tag: f32, dur: f32, stats_val: c.data.Stats) void {
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*x| if (x.kind == .stats and x.value == tag and x.src.eql(src)) {
        x.time = dur;
        return;
    };
    b.add(.{ .kind = .stats, .value = tag, .stats = stats_val, .time = dur, .src = src });
}
fn hasMarker(g: *const c.Game, e: c.Entity, tag: f32) bool {
    const b = c.buf(g, e) orelse return false;
    for (b.list) |x| if (x.kind == .stats and x.value == tag and x.time > 0) return true;
    return false;
}
fn wrapAngle(a: f32) f32 {
    var x = a;
    while (x > c.std.math.pi) x -= 2.0 * c.std.math.pi;
    while (x < -c.std.math.pi) x += 2.0 * c.std.math.pi;
    return x;
}
fn currentStats(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) c.data.Stats {
    if (c.st(g, e)) |st| return st.*;
    var s = def.base;
    s.addScaled(def.per, @floatFromInt(h.level -| 1));
    return s;
}
fn clearQTelegraph(g: *c.Game, team: u8) void {
    var q = g.w.query(&.{.fx});
    while (q.next()) |r| if (r.get(.fx).kind == .telegraph_cone and r.get(.fx).team == team) g.w.kill(r.e);
}
fn clearWField(g: *c.Game, e: c.Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == T.w_field) f.* = .{};
    }
}
fn stopBody(g: *c.Game, e: c.Entity) void {
    if (c.ord(g, e)) |o| o.* = .{};
    if (c.mov(g, e)) |m| c.movement.stop(m);
}
fn cancelQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    h.kit.dyn.channel = .{};
    setFlag(h, FL.q | FL.q_charged, false);
    clearQTelegraph(g, c.teamOf(g, e));
}
fn releaseQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2, elapsed: f32) void {
    const st = currentStats(g, e, h);
    const charge = c.std.math.clamp(elapsed / 2.0, 0.0, 1.0);
    const dmg = (40.0 + 20.0 * rkF(h.rank[0], 5)) * (1.0 + 2.0 * charge) + (0.40 + 0.40 * charge) * st.ad;
    const range = 500.0 + 350.0 * charge;
    const my_p, const team = .{ c.posOf(g, e), c.teamOf(g, e) };
    const angle = c.dirTo(my_p, cursor).angle();
    clearQTelegraph(g, team);
    setFlag(h, FL.q | FL.q_charged, false);
    const knocked = elapsed >= 1.0;
    const stun_dur = if (knocked) 1.25 + 1.0 * c.std.math.clamp((elapsed - 1.0) / 1.0, 0.0, 1.0) else 0.0;
    for (c.effect.queryRect(g, e, team, my_p, angle, range, 160.0, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .zone_phys });
        if (knocked) {
            _ = c.applyCc(g, e, dst, .knockup, 0.45, 0);
            _ = c.applyCc(g, e, dst, .stun, stun_dur, 0);
        } else _ = c.applyCc(g, e, dst, .slow, 0.25, 0.50);
    }
    g.emit(.{ .area = .{ .p = my_p, .dir = angle, .radius = range, .a = &c.data.hero(.sion).abilities[0], .src = e } });
    h.cd[0] = def.abilities[0].cooldown(h.rank[0], st);
}
fn syncShieldHp(g: *c.Game, e: c.Entity, b: *c.comp.Buffs) void {
    const hp = c.hp(g, e) orelse return;
    var total: f32 = 0;
    for (b.list) |x| {
        if (x.kind == .shield and x.value > 0 and x.time > 0) total += x.value;
    }
    hp.shield = total;
}
fn finishW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: c.data.Stats, elapsed: f32) void {
    clearWField(g, e);
    h.kit.dyn.u[U.w_on], h.kit.dyn.u[U.w_ticks] = .{ 0, 0 };
    h.cd[1] = @max(0.5, def.abilities[1].cooldown(h.rank[1], st) - elapsed);
}
fn detonateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const st, const my_p = .{ currentStats(g, e, h), c.posOf(g, e) };
    const base = 40.0 + 25.0 * rkF(h.rank[1], 5) + 0.40 * st.ap;
    const elapsed = @as(f32, @floatFromInt(h.kit.dyn.u[U.w_ticks])) * c.dt;
    setBuffTag(g, e, e, T.w_guard, c.dt * 2.5, .{});
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), my_p, 525.0, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const raw_pct = if (c.hp(g, dst)) |hp| 0.14 * hp.max else 0.0;
        const pct_dmg = if (if (c.unit(g, dst)) |tu| tu.kind != .hero else false) @min(400.0, raw_pct) else raw_pct;
        g.hit(.{ .src = e, .dst = dst, .amount = base + pct_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .buff_shield });
    }
    g.emit(.{ .area = .{ .p = my_p, .dir = 0, .radius = 525.0, .a = &c.data.hero(.sion).abilities[1], .src = e } });
    if (c.buf(g, e)) |b| {
        for (&b.list) |*x| {
            if (x.kind == .shield and x.src.eql(e) and x.dur == T.w_shield) x.* = .{};
        }
        b.settle();
        syncShieldHp(g, e, b);
    }
    finishW(g, e, h, st, elapsed);
}
fn slamR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const st = currentStats(g, e, h);
    const rf = rkF(h.rank[3], 3);
    const ramp = c.std.math.clamp(@as(f32, @floatFromInt(h.kit.dyn.u[U.z_ticks])) * c.dt / 2.5, 0.0, 1.0);
    const bonus_ad = @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
    const dmg = (150.0 + 75.0 * rf) + (200.0 + 100.0 * rf) * ramp + (0.60 + 0.60 * ramp) * bonus_ad;
    if (c.pos(g, e)) |pos| {
        pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
        _ = c.circleHit(g, e, pos.p, 260.0, &def.abilities[3], dmg, .{ .kind = .stun, .dur = 0.25 + 1.50 * ramp }, .{});
        g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 260.0, .a = &c.data.hero(.sion).abilities[3], .src = e } });
    }
    if (c.buf(g, e)) |b| b.remove(.unstoppable);
    setFlag(h, FL.r, false);
    h.kit.dyn.u[U.z_ticks] = 0;
    h.cd[3] = def.abilities[3].cooldown(h.rank[3], st);
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.hp += @floatFromInt(bonusHpFromW(h));
    if (h.kit.dyn.u[U.zombie] == 2) {
        s.as_pct += 1.00;
        s.lifesteal += 1.00;
        s.ms += 100.0;
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => if (hasFlag(h, FL.q)) 0.0 else 45.0,
        1 => if (h.kit.dyn.u[U.w_on] == 1) 0.0 else c.manaLinear(h.rank[1], 65.0, 5.0),
        2 => c.manaLinear(h.rank[2], 35.0, 5.0),
        3 => if (hasFlag(h, FL.r)) 0.0 else 100.0,
        else => 0.0,
    };
}
pub fn untargetable(h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[U.zombie] == 1;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (h.kit.dyn.u[U.zombie] != 0 or (hasFlag(h, FL.q) and slot != 0) or (hasFlag(h, FL.r) and slot != 3)) return false;
    return slot != 1 or h.kit.dyn.u[U.w_on] != 1 or h.kit.dyn.u[U.w_ticks] >= T_W_MIN;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (h.kit.dyn.u[U.zombie] == 2 and !hasFlag(h, FL.surge)) {
        setFlag(h, FL.surge, true);
        c.addBuff(g, e, .{ .kind = .ms, .value = 0.50, .time = 1.5, .src = e });
        return true;
    }
    if (slot == 0 and hasFlag(h, FL.q)) {
        const elapsed = @max(0.0, h.kit.dyn.channel.dur - h.kit.dyn.channel.t);
        const ch_cursor = if (cursor.x != 0 or cursor.y != 0) h.kit.dyn.channel.cursor else cursor;
        h.kit.dyn.channel = .{};
        releaseQ(g, e, h, ch_cursor, elapsed);
        return true;
    }
    if (slot == 1 and h.kit.dyn.u[U.w_on] == 1) {
        if (h.kit.dyn.u[U.w_ticks] >= T_W_MIN) detonateW(g, e, h);
        return true;
    }
    if (slot == 3 and hasFlag(h, FL.r)) {
        if (h.kit.dyn.u[U.z_ticks] >= T_R_MIN) slamR(g, e, h);
        return true;
    }
    return false;
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const h = c.hero(g, e) orelse return;
    if (!hasFlag(h, FL.r)) return;
    const pos = c.pos(g, e) orelse return;
    const max_step = 2.0 * c.dt;
    pos.face = wrapAngle(pos.face + c.std.math.clamp(wrapAngle(c.dirTo(pos.p, p).angle() - pos.face), -max_step, max_step));
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    if (!hasFlag(h, FL.r)) return false;
    aim(g, e, p);
    return true;
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    if (kh.rank[1] == 0) return;
    const gain: u16 = switch (victim_kind) {
        .hero, .siege, .blue_buff, .red_buff, .dragon, .baron => 15,
        else => 4,
    };
    const total = bonusHpFromW(kh) +| gain;
    kh.kit.dyn.u[U.w_lo], kh.kit.dyn.u[U.w_hi] = .{ @intCast(total & 0xff), @intCast((total >> 8) & 0xff) };
    if (c.hp(g, killer)) |hp| {
        const f_gain: f32 = @floatFromInt(gain);
        hp.max += f_gain;
        hp.hp = @min(hp.max, hp.hp + f_gain);
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability or tu.kind.structure() or !hasMarker(g, src, T.e_win) or hasMarker(g, src, T.w_guard)) return;
    _ = c.applyCc(g, src, dst, .slow, 2.5, 0.40 + 0.05 * rkF(h.rank[2], 5));
    const target_armor = if (c.st(g, dst)) |ts| ts.armor else 0.0;
    if (target_armor > 0) setBuffTag(g, src, dst, T.e_shred, 4.0, .{ .armor = -target_armor * 0.25 });
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[U.zombie] == 2) return clearZombie(h);
    if (d.u[U.zombie] != 0) return;
    if (hasFlag(h, FL.q)) cancelQ(g, e, h);
    setFlag(h, FL.r | FL.surge, false);
    clearWField(g, e);
    d.u[U.w_on], d.u[U.w_ticks] = .{ 0, 0 };
    d.u[U.respawn] = @intFromFloat(c.std.math.clamp(@ceil(h.respawn), 4.0, 255.0));
    d.u[U.zombie], d.u[U.z_ticks] = .{ 1, @intFromFloat(@round(1.5 / c.dt)) };
    if (c.unit(g, e)) |u| u.alive = true;
    if (c.hp(g, e)) |hp| hp.hp, hp.shield = .{ hp.max, 0 };
    if (c.buf(g, e)) |b| {
        b.* = .{};
        b.add(.{ .kind = .stasis, .time = 1.6, .src = e });
    }
    stopBody(g, e);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[U.zombie] == 1) {
        d.u[U.z_ticks] -|= 1;
        if (d.u[U.z_ticks] == 0) {
            d.u[U.zombie] = 2;
            if (c.buf(g, e)) |b| {
                b.remove(.stasis);
                b.add(.{ .kind = .ms, .value = 0.50, .time = 1.5, .src = e });
            }
            if (c.hp(g, e)) |hp| hp.hp = hp.max;
        }
        return;
    }
    if (d.u[U.zombie] == 2) {
        d.u[U.z_ticks] +|= 1;
        const elapsed = @as(f32, @floatFromInt(d.u[U.z_ticks])) * c.dt;
        const hp = c.hp(g, e) orelse return;
        hp.hp -= hp.max * (0.04 + 0.035 * elapsed) * c.dt;
        if (hp.hp <= 0) {
            hp.hp = 0;
            if (c.unit(g, e)) |u| u.alive = false;
            stopBody(g, e);
            h.respawn = @max(1.0, @as(f32, @floatFromInt(d.u[U.respawn])) - elapsed);
            clearZombie(h);
        }
        return;
    }
    if (hasFlag(h, FL.q)) if (c.buf(g, e)) |b| {
        if (c.effect.blocksCast(b)) {
            cancelQ(g, e, h);
            h.cd[0] = 2.0 * 100.0 / (100.0 + currentStats(g, e, h).haste);
        } else {
            h.cd[0] = 0;
            if (@max(0.0, d.channel.dur - d.channel.t) >= 1.0 and !hasFlag(h, FL.q_charged)) {
                setFlag(h, FL.q_charged, true);
                g.fx(c.posOf(g, e), .{ .kind = .ring, .dur = 0.25, .radius = 175.0, .color = c.data.hero(.sion).color });
            }
        }
    };
    if (d.u[U.w_on] == 1) {
        d.u[U.w_ticks] +|= 1;
        const shield_on = if (c.hp(g, e)) |x| x.shield > 0 else false;
        if (!shield_on) finishW(g, e, h, currentStats(g, e, h), @as(f32, @floatFromInt(d.u[U.w_ticks])) * c.dt) else if (d.u[U.w_ticks] >= T_W_MAX) detonateW(g, e, h) else if (d.u[U.w_ticks] >= T_W_MIN) h.cd[1] = 0;
    }
    if (hasFlag(h, FL.r)) {
        d.u[U.z_ticks] +|= 1;
        const elapsed = @as(f32, @floatFromInt(d.u[U.z_ticks])) * c.dt;
        if (d.u[U.z_ticks] >= T_R_MIN) h.cd[3] = 0;
        stopBody(g, e);
        if (c.pos(g, e)) |pos| {
            const speed = @min(950.0, 600.0 + 150.0 * elapsed);
            pos.p = c.kits.clampPos(g, e, c.movement.clampArena(g, pos.p.add(c.Vec2.fromAngle(pos.face).mul(speed * c.dt))));
            if (c.effect.queryCircle(g, e, c.teamOf(g, e), pos.p, 110.0, .{ .heroes_only = true }).len > 0 or elapsed >= 8.0) slamR(g, e, h);
        }
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot == 0 and hasFlag(h, FL.q)) releaseQ(g, e, h, cursor, 2.0);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g, const e, const h = .{ ctx.g, ctx.e, ctx.h };
    const d, const my_p, const team = .{ c.dyn(h), c.posOf(g, e), c.teamOf(g, e) };
    switch (ctx.slot) {
        0 => {
            const dir_ang = c.dirTo(my_p, ctx.cursor).angle();
            if (c.pos(g, e)) |pos| pos.face = dir_ang;
            setFlag(h, FL.q, true);
            setFlag(h, FL.q_charged, false);
            h.cd[0] = 0;
            c.startChannel(h, 0, 2.0, ctx.cursor, .none, false);
            clearQTelegraph(g, team);
            g.fx(my_p, .{ .kind = .telegraph_cone, .dur = 2.0, .radius = 850.0, .width = 0.22, .dir = dir_ang, .team = team, .color = ctx.spell.def.color });
        },
        1 => {
            if (d.u[U.w_on] == 1) return detonateW(g, e, h);
            const rf = rkF(h.rank[1], 5);
            const max_hp = if (c.hp(g, e)) |hp| hp.max else ctx.stats.hp;
            const shield_amt = 60.0 + 15.0 * rf + (0.08 + 0.02 * rf) * max_hp + 0.40 * ctx.stats.ap;
            if (c.buf(g, e)) |b| {
                b.add(.{ .kind = .shield, .value = shield_amt * @as(f32, if (h.hasPassive(.spirit_visage)) 1.25 else 1.0), .time = 6.0, .dur = T.w_shield, .src = e });
                syncShieldHp(g, e, b);
            }
            clearWField(g, e);
            _ = c.spawnZone(g, e, my_p, 185.0, 6.0, .{ .follow_owner = true, .tag = T.w_field });
            d.u[U.w_on], d.u[U.w_ticks] = .{ 1, 0 };
        },
        2 => {
            const dmg = 65.0 + 35.0 * rkF(h.rank[2], 5) + 0.55 * ctx.stats.ap;
            const dir = c.dirTo(my_p, ctx.cursor);
            var nearest_creep: c.Entity, var best_d: f32 = .{ .none, c.std.math.floatMax(f32) };
            for (c.effect.queryRect(g, e, team, my_p, dir.angle(), 800.0, 75.0, .{}).slice()) |dst| {
                const tu = c.unit(g, dst) orelse continue;
                if (tu.kind == .hero) continue;
                const dst_d = c.posOf(g, dst).dist(my_p);
                if (dst_d < best_d) {
                    best_d, nearest_creep = .{ dst_d, dst };
                }
            }
            const punted = !nearest_creep.isNone();
            if (punted) {
                c.displaceUnit(g, nearest_creep, my_p.sub(dir.mul(40.0)), 650.0);
                g.fx(c.posOf(g, nearest_creep), .{ .kind = .burst, .dur = 0.24, .radius = 100.0, .color = ctx.spell.def.color });
            }
            setBuffTag(g, e, e, T.e_win, 1.0, .{});
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, dmg, .{ .start = my_p.add(dir.mul(65.0)), .dir = dir, .speed = 1800.0, .range = if (punted) 1350.0 else 800.0, .width = 75.0, .dtype = .magic, .pierce = punted, .color = ctx.spell.def.color });
        },
        3 => {
            if (hasFlag(h, FL.r)) return slamR(g, e, h);
            if (c.pos(g, e)) |pos| pos.face = c.dirTo(pos.p, ctx.cursor).angle();
            setFlag(h, FL.r, true);
            d.u[U.z_ticks], h.cd[3] = .{ 0, 0 };
            c.addBuff(g, e, .{ .kind = .unstoppable, .time = 8.0, .src = e });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.h.kit.dyn.u[U.zombie] != 0) return false;
    if (hasFlag(ctx.h, FL.r)) {
        if (ctx.slot == 3) aim(ctx.g, ctx.e, ctx.tp);
        return ctx.slot == 3;
    }
    if (hasFlag(ctx.h, FL.q)) {
        if (ctx.slot != 0) return false;
        if (ctx.h.kit.dyn.channel.dur - ctx.h.kit.dyn.channel.t >= 1.2 or ctx.dist > 550.0) _ = ctx.cast(ctx.tp);
        return true;
    }
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist > 450.0 and ctx.dist <= 1600.0 and ctx.ehp.hp < ctx.ehp.max * 0.85) ctx.cast(ctx.tp.add(ctx.vel.mul(0.25))) else false,
        2 => c.aiLead(ctx, 750.0, 0.20),
        1 => if (ctx.h.kit.dyn.u[U.w_on] == 1) (if (ctx.h.kit.dyn.u[U.w_ticks] >= T_W_MIN and ctx.dist <= 480.0) ctx.cast(ctx.p) else false) else (if (ctx.dist <= 500.0 and (my_hp.hp < my_hp.max * 0.90 or ctx.dist <= 320.0)) ctx.cast(ctx.p) else false),
        0 => c.aiLead(ctx, 650.0, 0.20),
        else => false,
    };
}
fn sionRig(fx: ?f32, dummy_out: ?*c.Entity) !c.Rig {
    var r = try c.Rig.init(.sion);
    r.maxFoe();
    if (fx) |x| r.foeAt(x, 7000);
    if (dummy_out) |dout| {
        dout.* = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6520, .y = 7000 }, .prev = .{ .x = 6520, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 }, .health = c.comp.Health{ .hp = 20, .max = 20 }, .stats = c.data.Stats{ .hp = 20 }, .buffs = c.comp.Buffs{} });
        r.tick();
    }
    r.run(0.05);
    r.fullMp();
    return r;
}
fn hasAreaEv(r: *const c.Rig) bool {
    for (r.g.events.items) |ev| if (ev == .area) return true;
    return false;
}
fn hasWField(r: *const c.Rig) bool {
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.tag == T.w_field) return true;
    return false;
}

test "sion Q charge knocks up after 1s and stuns" {
    var r = try sionRig(6700, null);
    defer r.deinit();
    const before_hp = r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.run(0.4);
    try c.std.testing.expect(r.hasFx(.telegraph_cone));
    r.run(0.9);
    r.g.events.clearRetainingCapacity();
    r.cast(0, r.foePos());
    r.run(0.3);
    r.stop();
    try c.std.testing.expect(hasAreaEv(&r) and !r.hasFx(.telegraph_cone) and r.foeHp(r.foe) < before_hp and r.hasBuff(r.foe, .stun));
}
test "sion W shields, detonates on recast, and stacks HP on kills" {
    var dummy: c.Entity = .none;
    var r = try sionRig(6650, &dummy);
    defer r.deinit();
    const base_max, const before_foe_hp = .{ c.hp(r.g, r.me).?.max, r.foeHp(r.foe) };
    r.cast(1, r.myPos());
    r.run(0.3);
    try c.std.testing.expect(c.hp(r.g, r.me).?.shield > 0 and hasWField(&r));
    r.run(1.0);
    r.g.events.clearRetainingCapacity();
    r.cast(1, r.myPos());
    r.run(0.25);
    r.stop();
    try c.std.testing.expect(hasAreaEv(&r) and !hasWField(&r) and r.foeHp(r.foe) < before_foe_hp and r.g.aliveUnit(dummy) == null and c.hp(r.g, r.me).?.max > base_max);
}
test "sion E slows and shreds armor, R charges and stuns" {
    var r = try sionRig(6850, null);
    defer r.deinit();
    const armor_before = c.st(r.g, r.foe).?.armor;
    r.cast(2, r.foePos());
    r.run(0.5);
    try c.std.testing.expect(r.hasBuff(r.foe, .slow) and c.st(r.g, r.foe).?.armor < armor_before);
    r.fullMp();
    const before_hp = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    r.cast(3, r.foePos());
    r.run(1.0);
    r.stop();
    try c.std.testing.expect(hasAreaEv(&r) and r.foeHp(r.foe) < before_hp and r.hasBuff(r.foe, .stun));
}
test "sion passive Glory in Death reanimates after 1.5s" {
    var r = try sionRig(null, null);
    defer r.deinit();
    const h, const hp = .{ c.hero(r.g, r.me).?, c.hp(r.g, r.me).? };
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = hp.hp + 5000.0, .dtype = .true_damage });
    r.run(0.3);
    try c.std.testing.expect(h.kit.dyn.u[U.zombie] == 1 and untargetable(h));
    r.run(1.6);
    try c.std.testing.expect(h.kit.dyn.u[U.zombie] == 2 and !untargetable(h) and r.g.aliveUnit(r.me) != null);
    const z_hp_before = hp.hp;
    r.run(0.5);
    try c.std.testing.expect(hp.hp < z_hp_before);
}

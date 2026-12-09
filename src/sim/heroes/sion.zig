//! Sion (赛恩) — The Undead Juggernaut: Glory in Death, Decimating Smash, Soul Furnace, Roar of the Slayer, Unstoppable Onslaught.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;

const tag_w_shield: f32 = 7201.0;

// DynState.u indices
const u_zombie: usize = 0; // 0 = alive, 1 = reanimating (1.5s), 2 = zombie active
const u_zombie_ticks: usize = 1; // reanim countdown or zombie elapsed ticks
const u_saved_respawn: usize = 2; // saved respawn seconds (clamped u8)
const u_q_charging: usize = 3;
const u_w_active: usize = 4; // 0 = off, 1 = shield active
const u_w_ticks: usize = 5;
const u_w_hp_lo: usize = 6; // u16 bonus HP from W passive (low byte)
const u_w_hp_hi: usize = 7; // u16 bonus HP from W passive (high byte)

// Wait: we only have 8 u8 slots in DynState.u! For E flight window / R state / W detonate guard,
// we can pack compactly or use tagged non-stat Buff markers in `b.list` or pack flags in `u_q_charging` / `u_w_active`!
// Let's pack cleanly:
// - u_q_charging: bit 0 = Q charging, bit 1 = R active, bit 2 = death surge used in zombie
// - u_r_ticks: shares u_zombie_ticks when u_zombie == 0 (since Sion cannot be zombie and casting R simultaneously!)
// - E flight window & W detonate guard: use a 0-stat tagged buff in `b.list` (exact f32 timing via combat.buffSystem!).
const flag_q: u8 = 1;
const flag_r: u8 = 2;
const flag_surge: u8 = 4;
const flag_q_charged: u8 = 8;

const tag_e_window: f32 = 7202.0;
const tag_w_guard: f32 = 7203.0;
const tag_e_shred: f32 = 7204.0;
const tag_w_field: u8 = 72;

pub const def: data.HeroDef = .{
    .name = "赛恩",
    .title = "亡灵战神",
    .role = "坦克 / 战士",
    .lore = "即便身躯破碎，不灭的战意仍将驱使他碾碎挡路的一切。",
    .passive = .{ "死亡荣耀", "死亡 1.5 秒后复生为僵尸，获得 100% 最大生命值但持续流逝，并获得攻速、吸血与移速加成。" },
    .base = .{
        .hp = 655,
        .mp = 400,
        .hp_regen = 1.5,
        .mp_regen = 1.6,
        .ad = 68,
        .armor = 32,
        .mr = 32,
        .attack_speed = 0.679,
        .ms = 345,
        .range = 175,
    },
    .per = .{
        .hp = 87,
        .mp = 45,
        .hp_regen = 0.16,
        .mp_regen = 0.15,
        .ad = 4.0,
        .armor = 4.2,
        .mr = 2.05,
        .as_pct = 0.013,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_shield, .steelcaps, .heartsteel, .sunfire_aegis, .unending_despair, .overlords_bloodmail, .jaksho },
    .abilities = .{
        .{
            .name = "毁灭粉碎",
            .desc = "蓄力至多 2 秒后重击前方，射程随蓄力提升至 500-850 码；蓄满 1 秒以上击飞并眩晕",
            .kind = .special,
            .style = .zone_phys,
            .cd = 10.0,
            .cd_per = 1.0,
            .mana = 45,
            .dmg = 40,
            .dmg_per = 20,
            .ad = 0.80,
            .dtype = .physical,
            .range = 850,
            .radius = 160,
            .windup = 0.0,
            .recover = 0.15,
            .cc = .stun,
            .cc_dur = 1.25,
        },
        .{
            .name = "灵魂熔炉",
            .desc = "被动击杀永久提升最大生命值；主动获护盾，1 秒后可引爆造成 14% 目标最大生命值魔法伤害",
            .kind = .special,
            .style = .buff_shield,
            .cd = 15.0,
            .cd_per = 1.0,
            .mana = 65,
            .dmg = 40,
            .dmg_per = 25,
            .ap = 0.40,
            .dtype = .magic,
            .range = 525,
            .radius = 525,
            .windup = 0.0,
            .recover = 0.0,
        },
        .{
            .name = "杀手怒吼",
            .desc = "发射冲击波减速 40%-60% 并削减 25% 护甲，击退小兵时射程延伸至 1350 码",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12.0,
            .cd_per = 1.0,
            .mana = 35,
            .dmg = 65,
            .dmg_per = 35,
            .ap = 0.55,
            .dtype = .magic,
            .range = 1350,
            .radius = 75,
            .speed = 1800,
            .windup = 0.15,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 2.5,
        },
        .{
            .name = "无可阻挡的冲锋",
            .desc = "不可阻挡地冲锋至多 8 秒并可穿墙与转向，撞击英雄或再按停止时造成范围伤害与眩晕",
            .kind = .special,
            .style = .ult_control,
            .cd = 140.0,
            .cd_per = 40.0,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 75,
            .dtype = .physical,
            .range = 10000,
            .radius = 260,
            .speed = 950,
            .windup = 0.15,
            .recover = 0.15,
            .cc = .stun,
            .cc_dur = 1.75,
        },
    },
};

fn bonusHpFromW(h: *const comp.Hero) u16 {
    return @as(u16, h.kit.dyn.u[u_w_hp_lo]) | (@as(u16, h.kit.dyn.u[u_w_hp_hi]) << 8);
}

fn addBonusHpFromW(h: *comp.Hero, gain: u16) void {
    const total = bonusHpFromW(h) +| gain;
    h.kit.dyn.u[u_w_hp_lo] = @intCast(total & 0xff);
    h.kit.dyn.u[u_w_hp_hi] = @intCast((total >> 8) & 0xff);
}

fn hasFlag(h: *const comp.Hero, flag: u8) bool {
    return (h.kit.dyn.u[u_q_charging] & flag) != 0;
}

fn setFlag(h: *comp.Hero, flag: u8, on: bool) void {
    if (on) {
        h.kit.dyn.u[u_q_charging] |= flag;
    } else {
        h.kit.dyn.u[u_q_charging] &= ~flag;
    }
}

fn setMarker(g: *Game, e: Entity, tag: f32, dur: f32) void {
    const b = g.w.get(e, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.value == tag) {
            x.time = dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = e });
}

fn hasMarker(g: *const Game, e: Entity, tag: f32) bool {
    const b = g.w.get(e, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.value == tag and x.time > 0) return true;
    }
    return false;
}

fn wrapAngle(a: f32) f32 {
    var x = a;
    while (x > std.math.pi) x -= 2.0 * std.math.pi;
    while (x < -std.math.pi) x += 2.0 * std.math.pi;
    return x;
}

fn currentStats(g: *const Game, e: Entity, h: *const comp.Hero) data.Stats {
    if (g.w.get(e, .stats)) |st| return st.*;
    var s = def.base;
    s.addScaled(def.per, @floatFromInt(h.level -| 1));
    return s;
}

fn clearQTelegraph(g: *Game, team: u8) void {
    var q = g.w.query(&.{.fx});
    while (q.next()) |r| {
        const f = r.get(.fx);
        if (f.kind == .telegraph_cone and f.team == team) g.w.kill(r.e);
    }
}

fn clearWField(g: *Game, e: Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == tag_w_field) {
            f.* = .{};
        }
    }
}

fn releaseQ(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2, elapsed: f32) void {
    const st = currentStats(g, e, h);
    const r_idx = c.rankIdx(h.rank[0], 5);
    const charge = std.math.clamp(elapsed / 2.0, 0.0, 1.0);
    const dmg = (40.0 + 20.0 * @as(f32, @floatFromInt(r_idx))) * (1.0 + 2.0 * charge) + (0.40 + 0.40 * charge) * st.ad;
    const range = 500.0 + 350.0 * charge;
    const my_p = c.posOf(g, e);
    const angle = c.dirTo(my_p, cursor).angle();
    const team = c.teamOf(g, e);
    clearQTelegraph(g, team);
    setFlag(h, flag_q_charged, false);
    const hits = c.effect.queryRect(g, e, team, my_p, angle, range, 160.0, .{});
    const knocked = elapsed >= 1.0;
    const stun_dur = if (knocked) 1.25 + 1.0 * std.math.clamp((elapsed - 1.0) / 1.0, 0.0, 1.0) else 0.0;

    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .zone_phys });
        if (knocked) {
            _ = c.effect.applyCc(g, e, dst, .knockup, 0.45, 0);
            _ = c.effect.applyCc(g, e, dst, .stun, stun_dur, 0);
        } else {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.25, 0.50);
        }
    }
    g.emit(.{ .area = .{ .p = my_p, .dir = angle, .radius = range, .a = &data.hero(.sion).abilities[0], .src = e } });
    h.cd[0] = def.abilities[0].cooldown(h.rank[0], st);
}

fn consumeWShield(g: *Game, e: Entity) void {
    const b = g.w.get(e, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .shield and x.src.eql(e) and x.dur == tag_w_shield) {
            x.* = .{};
        }
    }
    b.settle();
    if (g.w.get(e, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn detonateW(g: *Game, e: Entity, h: *comp.Hero) void {
    const st = currentStats(g, e, h);
    const r_idx = c.rankIdx(h.rank[1], 5);
    const my_p = c.posOf(g, e);
    const base = 40.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.40 * st.ap;
    const elapsed = @as(f32, @floatFromInt(h.kit.dyn.u[u_w_ticks])) * c.dt;

    setMarker(g, e, tag_w_guard, c.dt * 2.5);
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), my_p, 525.0, .{});
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const thp = g.w.get(dst, .health);
        const tu = g.w.get(dst, .unit);
        var pct_dmg = if (thp) |hp| 0.14 * hp.max else 0.0;
        if (tu) |unit| if (unit.kind != .hero) {
            pct_dmg = @min(400.0, pct_dmg);
        };
        g.hit(.{ .src = e, .dst = dst, .amount = base + pct_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .buff_shield });
    }
    g.emit(.{ .area = .{ .p = my_p, .dir = 0, .radius = 525.0, .a = &data.hero(.sion).abilities[1], .src = e } });
    clearWField(g, e);
    consumeWShield(g, e);
    h.kit.dyn.u[u_w_active] = 0;
    h.kit.dyn.u[u_w_ticks] = 0;
    const full_cd = def.abilities[1].cooldown(h.rank[1], st);
    h.cd[1] = @max(0.5, full_cd - elapsed);
}

fn slamR(g: *Game, e: Entity, h: *comp.Hero) void {
    const st = currentStats(g, e, h);
    const r_idx = c.rankIdx(h.rank[3], 3);
    const elapsed = @as(f32, @floatFromInt(h.kit.dyn.u[u_zombie_ticks])) * c.dt;
    const ramp = std.math.clamp(elapsed / 2.5, 0.0, 1.0);
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    const bonus_ad = @max(0.0, st.ad - base_ad);
    const dmg = (150.0 + 75.0 * @as(f32, @floatFromInt(r_idx))) + (200.0 + 100.0 * @as(f32, @floatFromInt(r_idx))) * ramp + (0.60 + 0.60 * ramp) * bonus_ad;
    const stun_dur = 0.25 + 1.50 * ramp;

    if (g.w.get(e, .pos)) |pos| {
        pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
        _ = c.circleHit(g, e, pos.p, 260.0, &def.abilities[3], dmg, .{ .kind = .stun, .dur = stun_dur }, .{});
        g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 260.0, .a = &data.hero(.sion).abilities[3], .src = e } });
    }
    if (g.w.get(e, .buffs)) |b| b.remove(.unstoppable);
    setFlag(h, flag_r, false);
    h.kit.dyn.u[u_zombie_ticks] = 0;
    h.cd[3] = def.abilities[3].cooldown(h.rank[3], st);
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    s.hp += @floatFromInt(bonusHpFromW(h));
    if (h.kit.dyn.u[u_zombie] == 2) {
        s.as_pct += 1.00;
        s.lifesteal += 1.00;
        s.ms += 100.0;
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => if (hasFlag(h, flag_q)) 0.0 else 45.0,
        1 => if (h.kit.dyn.u[u_w_active] == 1) 0.0 else 65.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)),
        2 => 35.0 + 5.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)),
        3 => if (hasFlag(h, flag_r)) 0.0 else 100.0,
        else => 0.0,
    };
}

pub fn untargetable(h: *const comp.Hero) bool {
    return h.kit.dyn.u[u_zombie] == 1;
}

pub fn canCast(_: *Game, _: Entity, h: *const comp.Hero, slot: u8, _: ?Vec2) bool {
    if (h.kit.dyn.u[u_zombie] != 0) return false;
    if (hasFlag(h, flag_q) and slot != 0) return false;
    if (hasFlag(h, flag_r) and slot != 3) return false;
    if (slot == 1 and h.kit.dyn.u[u_w_active] == 1) {
        const min_ticks: u8 = @intFromFloat(@round(1.0 / c.dt));
        return h.kit.dyn.u[u_w_ticks] >= min_ticks;
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    // Death Surge while in Zombie form
    if (h.kit.dyn.u[u_zombie] == 2 and !hasFlag(h, flag_surge)) {
        setFlag(h, flag_surge, true);
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .ms, .value = 0.50, .time = 1.5, .src = e });
        }
        return true;
    }
    if (slot == 0 and hasFlag(h, flag_q)) {
        const elapsed = @max(0.0, h.kit.dyn.channel.dur - h.kit.dyn.channel.t);
        const ch_cursor = if (cursor.x != 0 or cursor.y != 0) h.kit.dyn.channel.cursor else cursor;
        h.kit.dyn.channel = .{};
        setFlag(h, flag_q, false);
        releaseQ(g, e, h, ch_cursor, elapsed);
        return true;
    }
    if (slot == 1 and h.kit.dyn.u[u_w_active] == 1) {
        const min_ticks: u8 = @intFromFloat(@round(1.0 / c.dt));
        if (h.kit.dyn.u[u_w_ticks] < min_ticks) return true;
        detonateW(g, e, h);
        return true;
    }
    if (slot == 3 and hasFlag(h, flag_r)) {
        const min_ticks: u8 = @intFromFloat(@round(0.3 / c.dt));
        if (h.kit.dyn.u[u_zombie_ticks] < min_ticks) return true;
        slamR(g, e, h);
        return true;
    }
    return false;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    if (!hasFlag(h, flag_r)) return;
    const pos = g.w.get(e, .pos) orelse return;
    const desired = c.dirTo(pos.p, p).angle();
    const diff = wrapAngle(desired - pos.face);
    const max_step = 2.0 * c.dt;
    pos.face = wrapAngle(pos.face + std.math.clamp(diff, -max_step, max_step));
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    if (!hasFlag(h, flag_r)) return false;
    aim(g, e, p);
    return true;
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, _: Entity, victim_kind: data.UnitKind) void {
    if (kh.rank[1] == 0) return;
    const gain: u16 = switch (victim_kind) {
        .hero, .siege, .blue_buff, .red_buff, .dragon, .baron => 15,
        else => 4,
    };
    addBonusHpFromW(kh, gain);
    if (g.w.get(killer, .health)) |hp| {
        const f_gain: f32 = @floatFromInt(gain);
        hp.max += f_gain;
        hp.hp = @min(hp.max, hp.hp + f_gain);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability or tu.kind.structure()) return;
    if (!hasMarker(g, src, tag_e_window) or hasMarker(g, src, tag_w_guard)) return;

    const r_idx = c.rankIdx(h.rank[2], 5);
    const slow_amt = 0.40 + 0.05 * @as(f32, @floatFromInt(r_idx));
    _ = c.effect.applyCc(g, src, dst, .slow, 2.5, slow_amt);

    const db = g.w.get(dst, .buffs) orelse return;
    for (&db.list) |*x| {
        if (x.kind == .stats and x.value == tag_e_shred and x.src.eql(src)) {
            x.time = 4.0;
            return;
        }
    }
    const target_armor = if (g.w.get(dst, .stats)) |ts| ts.armor else 0.0;
    if (target_armor > 0) {
        db.add(.{ .kind = .stats, .value = tag_e_shred, .stats = .{ .armor = -target_armor * 0.25 }, .time = 4.0, .src = src });
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.u[u_zombie] == 2) {
        // Zombie was slain by enemy damage -> finalize death
        h.kit.dyn.u[u_zombie] = 0;
        h.kit.dyn.u[u_zombie_ticks] = 0;
        setFlag(h, flag_surge, false);
        return;
    }
    if (h.kit.dyn.u[u_zombie] != 0) return;

    // Cancel active abilities on death
    if (hasFlag(h, flag_q)) {
        h.kit.dyn.channel = .{};
        setFlag(h, flag_q, false);
        setFlag(h, flag_q_charged, false);
        clearQTelegraph(g, c.teamOf(g, e));
    }
    if (hasFlag(h, flag_r)) {
        setFlag(h, flag_r, false);
    }
    clearWField(g, e);
    h.kit.dyn.u[u_w_active] = 0;
    h.kit.dyn.u[u_w_ticks] = 0;

    // Save respawn timer and enter 1.5s reanimation
    const saved: u8 = @intFromFloat(std.math.clamp(@ceil(h.respawn), 4.0, 255.0));
    h.kit.dyn.u[u_saved_respawn] = saved;
    h.kit.dyn.u[u_zombie] = 1;
    h.kit.dyn.u[u_zombie_ticks] = @intFromFloat(@round(1.5 / c.dt));
    setFlag(h, flag_surge, false);

    if (g.w.get(e, .unit)) |u| u.alive = true;
    if (g.w.get(e, .health)) |hp| {
        hp.hp = hp.max;
        hp.shield = 0;
    }
    if (g.w.get(e, .buffs)) |b| {
        b.* = .{};
        b.add(.{ .kind = .stasis, .time = 1.6, .src = e });
    }
    if (g.w.get(e, .order)) |o| o.* = .{};
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // 1. Passive Zombie state machine
    if (h.kit.dyn.u[u_zombie] == 1) {
        if (h.kit.dyn.u[u_zombie_ticks] > 0) h.kit.dyn.u[u_zombie_ticks] -|= 1;
        if (h.kit.dyn.u[u_zombie_ticks] == 0) {
            h.kit.dyn.u[u_zombie] = 2;
            h.kit.dyn.u[u_zombie_ticks] = 0;
            if (g.w.get(e, .buffs)) |b| {
                b.remove(.stasis);
                b.add(.{ .kind = .ms, .value = 0.50, .time = 1.5, .src = e });
            }
            if (g.w.get(e, .health)) |hp| hp.hp = hp.max;
        }
        return;
    }
    if (h.kit.dyn.u[u_zombie] == 2) {
        h.kit.dyn.u[u_zombie_ticks] +|= 1;
        const elapsed = @as(f32, @floatFromInt(h.kit.dyn.u[u_zombie_ticks])) * c.dt;
        if (g.w.get(e, .health)) |hp| {
            const drain = hp.max * (0.04 + 0.035 * elapsed) * c.dt;
            hp.hp -= drain;
            if (hp.hp <= 0) {
                hp.hp = 0;
                if (g.w.get(e, .unit)) |u| u.alive = false;
                if (g.w.get(e, .order)) |o| o.* = .{};
                if (g.w.get(e, .mover)) |m| c.movement.stop(m);
                const saved: f32 = @floatFromInt(h.kit.dyn.u[u_saved_respawn]);
                h.respawn = @max(1.0, saved - elapsed);
                h.kit.dyn.u[u_zombie] = 0;
                h.kit.dyn.u[u_zombie_ticks] = 0;
                setFlag(h, flag_surge, false);
            }
        }
        return;
    }

    // 2. Q channel handling
    if (hasFlag(h, flag_q)) {
        if (g.w.get(e, .buffs)) |b| {
            if (c.effect.blocksCast(b)) {
                h.kit.dyn.channel = .{};
                setFlag(h, flag_q, false);
                setFlag(h, flag_q_charged, false);
                clearQTelegraph(g, c.teamOf(g, e));
                const st = currentStats(g, e, h);
                h.cd[0] = 2.0 * 100.0 / (100.0 + st.haste);
            } else {
                h.cd[0] = 0;
                const elapsed = @max(0.0, h.kit.dyn.channel.dur - h.kit.dyn.channel.t);
                if (elapsed >= 1.0 and !hasFlag(h, flag_q_charged)) {
                    setFlag(h, flag_q_charged, true);
                    g.fx(c.posOf(g, e), .{ .kind = .ring, .dur = 0.25, .radius = 175.0, .color = data.hero(.sion).color });
                }
            }
        }
    }

    // 3. W shield & auto-detonation
    if (h.kit.dyn.u[u_w_active] == 1) {
        h.kit.dyn.u[u_w_ticks] +|= 1;
        const hp = g.w.get(e, .health);
        const min_ticks: u8 = @intFromFloat(@round(1.0 / c.dt));
        const max_ticks: u8 = @intFromFloat(@round(6.0 / c.dt));
        const shield_alive = if (hp) |x| x.shield > 0 else false;

        if (!shield_alive) {
            const st = currentStats(g, e, h);
            const elapsed = @as(f32, @floatFromInt(h.kit.dyn.u[u_w_ticks])) * c.dt;
            clearWField(g, e);
            h.kit.dyn.u[u_w_active] = 0;
            h.kit.dyn.u[u_w_ticks] = 0;
            h.cd[1] = @max(0.5, def.abilities[1].cooldown(h.rank[1], st) - elapsed);
        } else if (h.kit.dyn.u[u_w_ticks] >= max_ticks) {
            detonateW(g, e, h);
        } else if (h.kit.dyn.u[u_w_ticks] >= min_ticks) {
            h.cd[1] = 0;
        }
    }

    // 4. R Unstoppable Onslaught movement & collision
    if (hasFlag(h, flag_r)) {
        h.kit.dyn.u[u_zombie_ticks] +|= 1;
        const elapsed = @as(f32, @floatFromInt(h.kit.dyn.u[u_zombie_ticks])) * c.dt;
        const min_recast_ticks: u8 = @intFromFloat(@round(0.3 / c.dt));
        if (h.kit.dyn.u[u_zombie_ticks] >= min_recast_ticks) h.cd[3] = 0;

        if (g.w.get(e, .order)) |o| o.* = .{};
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);

        if (g.w.get(e, .pos)) |pos| {
            const speed = @min(950.0, 600.0 + 150.0 * elapsed);
            const dir = Vec2.fromAngle(pos.face);
            const next_p = c.kits.clampPos(g, e, c.movement.clampArena(g, pos.p.add(dir.mul(speed * c.dt))));
            pos.p = next_p;
            const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), next_p, 110.0, .{ .heroes_only = true });
            if (hits.len > 0 or elapsed >= 8.0) {
                slamR(g, e, h);
            }
        }
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, _: Entity) void {
    if (slot == 0 and hasFlag(h, flag_q)) {
        setFlag(h, flag_q, false);
        releaseQ(g, e, h, cursor, 2.0);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const my_p = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q - Decimating Smash: start up to 2.0s channel with ground cone telegraph
            const dir_ang = c.dirTo(my_p, ctx.cursor).angle();
            if (g.w.get(e, .pos)) |pos| pos.face = dir_ang;
            setFlag(h, flag_q, true);
            setFlag(h, flag_q_charged, false);
            h.cd[0] = 0;
            c.startChannel(h, 0, 2.0, ctx.cursor, .none, false);
            clearQTelegraph(g, team);
            g.fx(my_p, .{
                .kind = .telegraph_cone,
                .dur = 2.0,
                .radius = 850.0,
                .width = 0.22,
                .dir = dir_ang,
                .team = team,
                .color = ctx.spell.def.color,
            });
        },
        1 => {
            // W - Soul Furnace: shield 60-120 (+8-16% max HP)
            if (h.kit.dyn.u[u_w_active] == 1) {
                detonateW(g, e, h);
                return;
            }
            const r_idx = c.rankIdx(h.rank[1], 5);
            const max_hp = if (g.w.get(e, .health)) |hp| hp.max else ctx.stats.hp;
            const hp_ratio = 0.08 + 0.02 * @as(f32, @floatFromInt(r_idx));
            const shield_amt = 60.0 + 15.0 * @as(f32, @floatFromInt(r_idx)) + hp_ratio * max_hp + 0.40 * ctx.stats.ap;
            if (g.w.get(e, .buffs)) |b| {
                const amp: f32 = if (h.hasPassive(.spirit_visage)) 1.25 else 1.0;
                b.add(.{ .kind = .shield, .value = shield_amt * amp, .time = 6.0, .dur = tag_w_shield, .src = e });
                if (g.w.get(e, .health)) |hp| {
                    var total: f32 = 0;
                    for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
                        total += x.value;
                    };
                    hp.shield = total;
                }
            }
            clearWField(g, e);
            if (g.fields.spawnGroundZone(e, team, my_p, 185.0, 6.0, 0.0, 0.0, .magic)) |idx| {
                g.fields.list[idx].follow_owner = true;
                g.fields.list[idx].tag = tag_w_field;
            }
            h.kit.dyn.u[u_w_active] = 1;
            h.kit.dyn.u[u_w_ticks] = 0;
        },
        2 => {
            // E - Roar of the Slayer: shockwave (800 base, extends to 1350 if punting a non-hero)
            const r_idx = c.rankIdx(h.rank[2], 5);
            const dmg = 65.0 + 35.0 * @as(f32, @floatFromInt(r_idx)) + 0.55 * ctx.stats.ap;
            const dir = c.dirTo(my_p, ctx.cursor);
            const angle = dir.angle();

            var punted = false;
            const check_hits = c.effect.queryRect(g, e, team, my_p, angle, 800.0, 75.0, .{});
            var nearest_creep: Entity = .none;
            var best_d: f32 = std.math.floatMax(f32);
            for (check_hits.slice()) |dst| {
                const tu = g.w.get(dst, .unit) orelse continue;
                if (tu.kind == .hero) continue;
                const d = c.posOf(g, dst).dist(my_p);
                if (d < best_d) {
                    best_d = d;
                    nearest_creep = dst;
                }
            }
            if (!nearest_creep.isNone()) {
                punted = true;
                c.effect.displaceUnit(g, nearest_creep, my_p.sub(dir.mul(40.0)), 650.0);
                g.fx(c.posOf(g, nearest_creep), .{ .kind = .burst, .dur = 0.24, .radius = 100.0, .color = ctx.spell.def.color });
            }

            setMarker(g, e, tag_e_window, 1.0);
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = my_p.add(dir.mul(65.0)),
                .dir = dir,
                .speed = 1800.0,
                .range = if (punted) 1350.0 else 800.0,
                .width = 75.0,
                .dmg = dmg,
                .dtype = .magic,
                .pierce = punted,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
            });
        },
        3 => {
            // R - Unstoppable Onslaught: start up to 8s unstoppable charge (wall-crossing)
            if (hasFlag(h, flag_r)) {
                slamR(g, e, h);
                return;
            }
            if (g.w.get(e, .pos)) |pos| pos.face = c.dirTo(pos.p, ctx.cursor).angle();
            setFlag(h, flag_r, true);
            h.kit.dyn.u[u_zombie_ticks] = 0;
            h.cd[3] = 0;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .unstoppable, .time = 8.0, .src = e });
            }
        },
        else => {},
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const slot = ctx.slot;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    if (h.kit.dyn.u[u_zombie] != 0) return false;
    if (hasFlag(h, flag_r)) {
        if (slot == 3) {
            aim(g, e, tp);
            return true;
        }
        return false;
    }
    if (hasFlag(h, flag_q)) {
        if (slot == 0) {
            const elapsed = h.kit.dyn.channel.dur - h.kit.dyn.channel.t;
            if (elapsed >= 1.2 or dist > 550.0) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            }
            return true;
        }
        return false;
    }
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist > 450.0 and dist <= 1600.0 and ctx.ehp.hp < ctx.ehp.max * 0.85) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        2 => if (dist <= 750.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        1 => {
            if (h.kit.dyn.u[u_w_active] == 1) {
                const min_ticks: u8 = @intFromFloat(@round(1.0 / c.dt));
                if (h.kit.dyn.u[u_w_ticks] >= min_ticks and dist <= 480.0) {
                    g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
                    return true;
                }
            } else if (dist <= 500.0 and (my_hp.hp < my_hp.max * 0.90 or dist <= 320.0)) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
                return true;
            }
        },
        0 => if (dist <= 650.0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        else => {},
    }
    return false;
}

// ========================================================================= Tests

test "sion Q charge knocks up after 1s and stuns" {
    const g = try c.testDuel(.sion);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const foe_hp = g.w.get(foe, .health).?;
    const before_hp = foe_hp.hp;
    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.4);
    var has_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_cone) {
        has_telegraph = true;
    };
    try std.testing.expect(has_telegraph);

    c.runSim(g, 0.9);
    g.events.clearRetainingCapacity();
    // Recast Q after >1s charge -> knockup + stun + damage + area event
    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.3);
    g.command(e, .stop);
    var has_area = false;
    for (g.events.items) |ev| if (ev == .area) {
        has_area = true;
    };
    var still_telegraph = false;
    var fq2 = g.w.query(&.{.fx});
    while (fq2.next()) |r| if (r.get(.fx).kind == .telegraph_cone) {
        still_telegraph = true;
    };
    try std.testing.expect(has_area);
    try std.testing.expect(!still_telegraph);
    try std.testing.expect(foe_hp.hp < before_hp);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "sion W shields, detonates on recast, and stacks HP on kills" {
    const g = try c.testDuel(.sion);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6520, .y = 7000 }, .prev = .{ .x = 6520, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = c.comp.Health{ .hp = 20, .max = 20 },
        .stats = c.data.Stats{ .hp = 20 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const base_max = g.w.get(e, .health).?.max;
    const foe_hp = g.w.get(foe, .health).?;
    const before_foe_hp = foe_hp.hp;

    g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, e) } });
    c.runSim(g, 0.3);
    try std.testing.expect(g.w.get(e, .health).?.shield > 0);
    var has_w_field = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.tag == tag_w_field) {
        has_w_field = true;
    };
    try std.testing.expect(has_w_field);
    c.runSim(g, 1.0);
    g.events.clearRetainingCapacity();
    g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, e) } });
    c.runSim(g, 0.25);
    g.command(e, .stop);

    var has_area = false;
    for (g.events.items) |ev| if (ev == .area) {
        has_area = true;
    };
    var still_w_field = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.tag == tag_w_field) {
        still_w_field = true;
    };
    try std.testing.expect(has_area);
    try std.testing.expect(!still_w_field);
    try std.testing.expect(foe_hp.hp < before_foe_hp);
    try std.testing.expect(g.aliveUnit(dummy) == null);
    try std.testing.expect(g.w.get(e, .health).?.max > base_max);
}

test "sion E slows and shreds armor, R charges and stuns" {
    const g = try c.testDuel(.sion);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const armor_before = g.w.get(foe, .stats).?.armor;
    g.command(e, .{ .cast = .{ .slot = 2, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(foe, .stats).?.armor < armor_before);

    // Cast R and collide with foe
    h.mp = g.w.get(e, .stats).?.mp;
    const foe_hp = g.w.get(foe, .health).?;
    const before_hp = foe_hp.hp;
    g.events.clearRetainingCapacity();
    g.command(e, .{ .cast = .{ .slot = 3, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 1.0);
    g.command(e, .stop);
    var has_area = false;
    for (g.events.items) |ev| if (ev == .area) {
        has_area = true;
    };
    try std.testing.expect(has_area);
    try std.testing.expect(foe_hp.hp < before_hp);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "sion passive Glory in Death reanimates after 1.5s" {
    const g = try c.testDuel(.sion);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;

    // Deal lethal damage to Sion
    const hp = g.w.get(e, .health).?;
    g.hit(.{ .src = foe, .dst = e, .amount = hp.hp + 5000.0, .dtype = .true_damage });
    c.runSim(g, 0.3);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[u_zombie]);
    try std.testing.expect(untargetable(h));

    // Wait past 1.5s reanimation -> enters zombie form with decaying HP
    c.runSim(g, 1.6);
    try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[u_zombie]);
    try std.testing.expect(!untargetable(h));
    try std.testing.expect(g.aliveUnit(e) != null);
    const z_hp_before = hp.hp;
    c.runSim(g, 0.5);
    try std.testing.expect(hp.hp < z_hp_before);
}

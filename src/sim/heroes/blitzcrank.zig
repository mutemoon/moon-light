//! Blitzcrank (The Great Steam Golem): Catcher / Support with Mana Barrier, Rocket Grab pull, Overdrive AS/decaying-MS->slow, Power Fist crit-able knockup reset, and Static Field passive lightning + active shield-break silence.
const c = @import("common.zig");
const std = c.std;
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_cd_sec: f32 = 90.0;
const passive_hp_thresh: f32 = 0.30;
const passive_mp_shield_ratio: f32 = 0.35;
const passive_shield_dur: f32 = 10.0;

const q_range: f32 = 1115;
const q_half_width: f32 = 70;
const q_speed: f32 = 1800;
const q_stun_dur: f32 = 0.65;
const q_post_lock_sec: f32 = 0.25;
const q_reveal_dur: f32 = 1.5;

const w_dur: f32 = 5.0;
const w_end_ms_pct: f32 = 0.10;
const w_slow_pct: f32 = 0.30;
const w_slow_dur: f32 = 1.0;

const e_dur: f32 = 5.0;
const e_knockup_dur: f32 = 1.0;

const r_radius: f32 = 600;
const r_silence_dur: f32 = 0.75;
const r_mark_interval: f32 = 1.0;

// dyn.u layout:
// u[0..1]: passive Mana Barrier cooldown ticks (u16 big-endian)
// u[2..3]: W Overdrive active ticks (u16 big-endian)
// u[4]: low nibble = W rank (1..5), 0x10 = Q projectile flying, 0x20 = Q hit enemy
// u[5..6]: Q post-hit self-lock ticks (u16 big-endian)
// u[7]: telegraph emitted flags (0x01 = Q windup telegraph, 0x02 = R windup telegraph)
// dyn.f layout:
// f[0]: W Overdrive remaining active seconds (live_vfx exhaust & speed lines)
// f[1]: W Overdrive end-slow remaining seconds (live_vfx sputter & ground arcs)
// f[2]: 1.0 when R Passive is off cooldown & ranked (live_vfx static hum)

pub const def: data.HeroDef = .{
    .name = "布里茨",
    .title = "蒸汽巨神",
    .role = "辅助 / 控制",
    .lore = "以高压蒸汽与静电驱动的古老铁甲巨像，擅长用飞爪开团控制。",
    .passive = .{ "法力护盾", "生命值被伤害降至 30% 及以下时，生成等于 35% 最大法力值、持续 10 秒的护盾（冷却 90 秒）。" },
    .base = .{
        .hp = 600,
        .mp = 267,
        .hp_regen = 1.5,
        .mp_regen = 1.7,
        .ad = 62,
        .armor = 37,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 325,
        .range = 125,
    },
    .per = .{
        .hp = 126.088,
        .mp = 46.27,
        .hp_regen = 0.1735,
        .mp_regen = 0.185,
        .ad = 4.049,
        .armor = 5.437,
        .mr = 2.371,
        .as_pct = 0.0113,
    },
    .projectile_speed = 0,
    .visual_base = .grit,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "机械飞爪",
            .desc = "发射右手抓取首个命中敌人，造成魔法伤害、眩晕 0.65 秒并拉向自身；飞行及命中后 0.25 秒内无法移动或攻击。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 20,
            .cd_per = 1,
            .mana = 100,
            .dmg = 110,
            .dmg_per = 50,
            .ap = 1.20,
            .dtype = .magic,
            .range = q_range,
            .radius = q_half_width,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0,
            .cc = .stun,
            .cc_dur = q_stun_dur,
            .push = -q_range,
        },
        .{
            .name = "过载运转",
            .desc = "5 秒内获得 30–70% 攻速和从 60–80% 衰减至 10% 的移速加成；结束时自身减速 30%，持续 1 秒。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 15,
            .cd_per = 0,
            .mana = 75,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "能量铁拳",
            .desc = "重置普攻计时器，强化 5 秒内下次普攻造成额外 100% AD (+ 25% AP) 物理伤害（受暴击修正）并击飞 1 秒。",
            .kind = .special,
            .style = .zone_phys,
            .cd = 7,
            .cd_per = 0.5,
            .mana = 25,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "静电场",
            .desc = "被动：未冷却时普攻叠印记，每秒引爆闪电造成魔伤。主动：摧毁周围敌方护盾（非野怪），造成魔伤并沉默 0.75 秒。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 60,
            .cd_per = 20,
            .mana = 100,
            .dmg = 275,
            .dmg_per = 125,
            .ap = 1.00,
            .dtype = .magic,
            .radius = r_radius,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .silence,
            .cc_dur = r_silence_dur,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .ionian_boots, .heartsteel, .jaksho, .thornmail, .unending_despair, .zhonyas },
};

fn secToTicks(sec: f32) u16 {
    return @intFromFloat(@ceil(sec / c.dt));
}

fn readU16(h: *const comp.Hero, idx: usize) u16 {
    const hi: u16 = @intCast(h.kit.dyn.u[idx] & 0xff);
    const lo: u16 = @intCast(h.kit.dyn.u[idx + 1] & 0xff);
    return (hi << 8) | lo;
}

fn writeU16(h: *comp.Hero, idx: usize, v: u16) void {
    h.kit.dyn.u[idx] = @intCast((v >> 8) & 0xff);
    h.kit.dyn.u[idx + 1] = @intCast(v & 0xff);
}

fn isStaticMark(b: *const comp.Buff, owner: Entity) bool {
    return b.kind == .stats and b.src.eql(owner) and b.value >= 1.0 and
        b.stats.ad == 0 and b.stats.hp == 0 and b.stats.ms == 0 and b.stats.armor == 0;
}

fn qSelfLocked(h: *const comp.Hero) bool {
    return (h.kit.dyn.u[4] & 0x10) != 0 or readU16(h, 5) > 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const w_ticks = readU16(h, 2);
    if (w_ticks == 0) return;
    const total = secToTicks(w_dur);
    const frac = @min(1.0, @as(f32, @floatFromInt(w_ticks)) / @as(f32, @floatFromInt(total)));
    const rank = @max(@as(u8, 1), @min(@as(u8, 5), h.kit.dyn.u[4] & 0x0f));
    const r_idx: f32 = @floatFromInt(rank - 1);
    const as_bonus = 0.30 + 0.10 * r_idx;
    const init_ms = 0.60 + 0.05 * r_idx;
    const cur_ms = w_end_ms_pct + (init_ms - w_end_ms_pct) * frac;
    s.as_pct += as_bonus;
    s.ms += s.ms * cur_ms;
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = dtype;
    if (dealt <= 0 or g.aliveUnit(e) == null) return;
    const hp = g.w.get(e, .health) orelse return;
    if (hp.hp <= 0 or hp.hp > max_hp * passive_hp_thresh) return;
    if (readU16(h, 0) > 0) return;

    const st = c.combat.heroStats(h, g.w.get(e, .buffs).?);
    c.effect.shieldUnit(g, e, st.mp * passive_mp_shield_ratio, passive_shield_dur);
    writeU16(h, 0, secToTicks(passive_cd_sec));
    g.fx(c.posOf(g, e), .{ .kind = .ring, .dur = 0.45, .radius = 120, .color = def.abilities[1].color });
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    _ = p;
    const h = g.w.get(e, .hero) orelse return false;
    return qSelfLocked(h);
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = h;
    return if (g.w.get(e, .buffs)) |b| b.has(.empower) else false;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const b = g.w.get(e, .buffs) orelse return .{};
    if (!b.has(.empower)) return .{};
    const st = c.combat.heroStats(h, b);
    return .{
        .bonus = st.ad + st.ap * 0.25,
        .hit_style = def.abilities[2].style,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const tu = g.w.get(target, .unit) orelse return;

    if (g.w.get(e, .buffs)) |b| {
        if (b.has(.empower)) {
            b.remove(.empower);
            _ = c.effect.applyCc(g, e, target, .knockup, e_knockup_dur, 0);
            g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = c.dirTo(c.posOf(g, e), c.posOf(g, target)).angle(), .radius = 90, .a = &def.abilities[2], .src = e } });
        }
    }

    // R Passive: when Static Field is off cooldown, apply a 1s lightning mark on-hit
    if (h.rank[3] > 0 and h.cd[3] <= 0 and !tu.kind.structure() and tu.alive) {
        if (g.w.get(target, .buffs)) |tb| {
            for (&tb.list) |*x| {
                if (isStaticMark(x, e)) {
                    x.value = @min(10.0, x.value + 1.0);
                    return;
                }
            }
            tb.add(.{ .kind = .stats, .value = 1.0, .time = r_mark_interval + c.dt, .src = e });
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    _ = dealt;
    if ((h.kit.dyn.u[4] & 0x10) == 0 or !flags.ability or flags.proc or dst.eql(src)) return;
    h.kit.dyn.u[4] |= 0x20;
    g.fields.clearSlot(g, src, 0);
    const src_p = c.posOf(g, src);
    const dst_p = c.posOf(g, dst);
    g.emit(.{ .area = .{ .p = dst_p, .dir = c.dirTo(src_p, dst_p).angle(), .radius = q_half_width, .a = &def.abilities[0], .src = src } });
    if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, q_reveal_dur);
    if (g.w.get(dst, .buffs)) |db| {
        if (db.has(.stun)) {
            if (g.w.get(dst, .mover)) |dm| {
                if (dm.dash_t <= 0) {
                    c.effect.displaceUnit(g, dst, src_p, -q_range);
                    if (dm.dash_t > 0) {
                        if (g.fields.spawnTether(src, dst, c.teamOf(g, src), src_p, q_range + 200, dm.dash_t + c.dt * 4, 0, .magic)) |f_idx| {
                            g.fields.list[f_idx].slot = 0;
                            g.fields.list[f_idx].follow_owner = true;
                            g.fields.list[f_idx].resolve_pull = false;
                            g.fields.list[f_idx].tag = 1;
                        }
                    }
                }
            }
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    switch (ctx.slot) {
        0 => {
            const u = g.w.get(e, .unit) orelse return;
            const dir = c.dirTo(pos, ctx.cursor);
            if (g.w.get(e, .pos)) |p| p.face = dir.angle();
            const start_p = pos.add(dir.mul(u.radius));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start_p,
                .dir = dir,
                .speed = q_speed,
                .range = q_range,
                .width = q_half_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = false,
                .push = -q_range,
                .ability = &def.abilities[0],
                .color = def.abilities[0].color,
            });
            g.fields.clearSlot(g, e, 0);
            h.kit.dyn.u[4] = (h.kit.dyn.u[4] & 0x0f) | 0x10;
            h.cast_lock = @max(h.cast_lock, c.dt * 2);
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (g.w.get(e, .order)) |o| o.* = .{};
        },
        1 => {
            writeU16(h, 2, secToTicks(w_dur));
            h.kit.dyn.u[4] = (h.kit.dyn.u[4] & 0xf0) | (ctx.spell.rank & 0x0f);
            h.kit.dyn.f[0] = w_dur;
            h.kit.dyn.f[1] = 0;
        },
        2 => {
            if (g.w.get(e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .empower, .value = 1, .time = e_dur, .src = e });
            }
        },
        3 => {
            const targets = c.effect.queryCircle(g, e, team, pos, r_radius, .{});
            for (targets.slice()) |dst| {
                const tu = g.w.get(dst, .unit) orelse continue;
                if (!tu.kind.wild()) {
                    if (g.w.get(dst, .buffs)) |tb| tb.remove(.shield);
                    if (g.w.get(dst, .health)) |thp| thp.shield = 0;
                }
                _ = c.effect.applyCc(g, e, dst, .silence, r_silence_dur, 0);
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // Passive static cooldown
    const p_cd = readU16(h, 0);
    if (p_cd > 0) writeU16(h, 0, p_cd - 1);

    // Emit Q rect / R ring telegraphs during windup
    if (h.cast.slot == 0) {
        if ((h.kit.dyn.u[7] & 0x01) == 0) {
            h.kit.dyn.u[7] |= 0x01;
            const my_pos = c.posOf(g, e);
            const q_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_range,
                .width = q_half_width,
                .dir = q_dir.angle(),
                .to = my_pos.add(q_dir.mul(q_range)),
                .team = c.teamOf(g, e),
                .color = style.gold,
            });
        }
    } else {
        h.kit.dyn.u[7] &= ~@as(u8, 0x01);
    }

    if (h.cast.slot == 3) {
        if ((h.kit.dyn.u[7] & 0x02) == 0) {
            h.kit.dyn.u[7] |= 0x02;
            g.fx(c.posOf(g, e), .{
                .kind = .telegraph_ring,
                .dur = h.cast.t + c.dt,
                .radius = r_radius,
                .team = c.teamOf(g, e),
                .color = style.vfx_pal.violet,
            });
        }
    } else {
        h.kit.dyn.u[7] &= ~@as(u8, 0x02);
    }

    // W Overdrive countdown and end slow
    const w_ticks = readU16(h, 2);
    if (w_ticks > 0) {
        writeU16(h, 2, w_ticks - 1);
        h.kit.dyn.f[0] = @as(f32, @floatFromInt(w_ticks - 1)) * c.dt;
        if (w_ticks == 1) {
            h.kit.dyn.f[0] = 0;
            h.kit.dyn.f[1] = w_slow_dur;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .slow, .value = w_slow_pct, .time = w_slow_dur, .src = e });
            }
            const face = if (g.w.get(e, .pos)) |p| p.face else 0;
            g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = face, .radius = 120, .a = &def.abilities[1], .src = e } });
        }
    } else {
        h.kit.dyn.f[0] = 0;
    }
    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] = @max(0.0, h.kit.dyn.f[1] - c.dt);
    }
    h.kit.dyn.f[2] = if (h.rank[3] > 0 and h.cd[3] <= 0) 1.0 else 0.0;

    // Clean up Q visual pull tether once displacement completes
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(e) and f.slot == 0 and f.tag == 1) {
            const pulling = if (g.w.get(f.target, .mover)) |dm| dm.dash_t > 0 and dm.dash_slot == 254 else false;
            if (!pulling or f.left <= c.dt * 2.0) {
                g.fields.clearSlot(g, e, 0);
                break;
            }
        }
    }

    // Q flight and post-hit self-lock
    if ((h.kit.dyn.u[4] & 0x10) != 0) {
        var flying = false;
        var pq = g.w.query(&.{.proj});
        while (pq.next()) |r| {
            const p = r.get(.proj);
            if (p.src.eql(e) and p.ability == &def.abilities[0]) {
                flying = true;
                break;
            }
        }
        if (flying) {
            h.cast_lock = @max(h.cast_lock, c.dt * 2);
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (g.w.get(e, .attack)) |at| at.windup = 0;
        } else {
            if ((h.kit.dyn.u[4] & 0x20) != 0) {
                writeU16(h, 5, secToTicks(q_post_lock_sec));
                h.cast_lock = @max(h.cast_lock, q_post_lock_sec);
            }
            h.kit.dyn.u[4] &= 0x0f;
        }
    }

    const q_post = readU16(h, 5);
    if (q_post > 0) {
        writeU16(h, 5, q_post - 1);
        h.cast_lock = @max(h.cast_lock, c.dt * 2);
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (g.w.get(e, .attack)) |at| at.windup = 0;
    }

    // R passive lightning marks
    if (h.rank[3] > 0) {
        const r_rank = @max(@as(u8, 1), @min(@as(u8, 3), h.rank[3]));
        const st = c.combat.heroStats(h, g.w.get(e, .buffs).?);
        const ap_ratio = 0.20 + 0.10 * @as(f32, @floatFromInt(r_rank));
        const bolt_dmg = 50.0 * @as(f32, @floatFromInt(r_rank)) + ap_ratio * st.ap + 0.02 * st.mp;

        var mq = g.w.query(&.{ .unit, .buffs, .pos });
        while (mq.next()) |r| {
            const u = r.get(.unit);
            if (!u.alive or r.e.eql(e)) continue;
            const tb = r.get(.buffs);
            for (&tb.list) |*x| {
                if (!isStaticMark(x, e)) continue;
                if (x.time <= c.dt * 1.5) {
                    g.hit(.{ .src = e, .dst = r.e, .amount = bolt_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = def.abilities[3].style });
                    g.fx(r.get(.pos).p, .{ .kind = .sky_bolt, .dur = 0.34, .radius = 140, .color = style.vfx_pal.violet });
                    x.value -= 1.0;
                    if (x.value >= 1.0) {
                        x.time = r_mark_interval + c.dt;
                    } else {
                        x.* = .{};
                        tb.settle();
                    }
                }
                break;
            }
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = h;
    _ = a;
    switch (slot) {
        0 => if (dist >= 180 and dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(dist / q_speed)) } });
            return true;
        },
        1 => if (dist > st.range + 40 and dist <= 650) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= st.range + 100) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        3 => if (dist <= r_radius * 0.9 and (ehp.shield > 0 or ehp.hp < ehp.max * 0.8)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

// ===================================================================== tests

test "blitzcrank passive mana barrier triggers once at <=30% HP with 90s cooldown" {
    const g = try c.testDuel(.blitzcrank);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const my_hp = g.w.get(p, .health).?;
    my_hp.hp = my_hp.max * 0.35;
    g.hit(.{ .src = foe, .dst = p, .amount = my_hp.max * 0.10, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);

    const max_mp = g.w.get(p, .stats).?.mp;
    try std.testing.expect(my_hp.shield > max_mp * 0.30);
    try std.testing.expect(readU16(ph, 0) > 0);
}

test "blitzcrank Q rocket grab pulls enemy, stuns, and locks movement during flight" {
    const g = try c.testDuel(.blitzcrank);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6000, .y = 7000 });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    const foe_x_before = c.posOf(g, foe).x;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.10); // during 0.25s windup -> telegraph_rect active
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);

    c.runSim(g, 0.20); // past 0.25s windup; projectile in flight
    try std.testing.expect(qSelfLocked(ph));

    c.runSim(g, 0.80); // projectile hits and pulls
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(c.posOf(g, foe).x < foe_x_before - 200);
    try std.testing.expect(g.w.get(foe, .unit).?.reveal > 0);
    var has_q_tether = false;
    for (g.fields.list) |f| if (f.kind == .tether and f.owner.eql(p)) {
        has_q_tether = true;
    };
    try std.testing.expect(!has_q_tether);
}

test "blitzcrank W overdrive grants AS and decaying MS then slows 30% for 1s" {
    const g = try c.testDuel(.blitzcrank);
    defer g.destroy();
    const p = g.player;
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.tick();

    const base_ms = g.w.get(p, .stats).?.ms;
    const base_as = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.1);

    const early_ms = g.w.get(p, .stats).?.ms;
    const early_as = g.w.get(p, .stats).?.as_pct;
    try std.testing.expect(early_as >= base_as + 0.69);
    try std.testing.expect(early_ms > base_ms * 1.65);
    try std.testing.expect(ph.kit.dyn.f[0] > 4.0);

    c.runSim(g, 4.0);
    const late_ms = g.w.get(p, .stats).?.ms;
    try std.testing.expect(late_ms < early_ms and late_ms > base_ms * 1.09);

    c.runSim(g, 1.1);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.slow));
    try std.testing.expectEqual(@as(f32, 0), ph.kit.dyn.f[0]);
    try std.testing.expect(ph.kit.dyn.f[1] > 0.5);
}

test "blitzcrank E power fist resets attack, deals bonus AD+AP physical dmg, and knocks up" {
    const g = try c.testDuel(.blitzcrank);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6490, .y = 7000 });
    g.tick();

    g.w.get(p, .attack).?.cd = 1.2;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);
    try std.testing.expect(empoweredAttack(g, p, ph));
    try std.testing.expect(g.w.get(p, .attack).?.cd < 0.1);

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.0);
    g.command(p, .{ .move = c.posOf(g, p) });

    try std.testing.expect(!empoweredAttack(g, p, ph));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before - 90);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

test "blitzcrank R passive marks target for delayed lightning; active breaks hero shields and silences" {
    const g = try c.testDuel(.blitzcrank);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6490, .y = 7000 });
    g.tick();

    // Basic attack while R is off CD applies passive lightning mark
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    g.command(p, .{ .move = c.posOf(g, p) });
    const hp_after_aa = g.w.get(foe, .health).?.hp;
    c.runSim(g, 0.65);
    var saw_sky_bolt = false;
    var fq_bolt = g.w.query(&.{.fx});
    while (fq_bolt.next()) |r| if (r.get(.fx).kind == .sky_bolt) {
        saw_sky_bolt = true;
    };
    c.runSim(g, 0.45);
    var fq_bolt2 = g.w.query(&.{.fx});
    while (fq_bolt2.next()) |r| if (r.get(.fx).kind == .sky_bolt) {
        saw_sky_bolt = true;
    };
    try std.testing.expect(saw_sky_bolt);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_after_aa - 50);

    // Shield foe hero and static wild monster; R active breaks hero shield only and silences
    c.effect.shieldUnit(g, foe, 400, 5.0);
    const wild_p = Vec2{ .x = 6550, .y = 7000 };
    const wild_e = g.w.spawnWith(.{
        .pos = comp.Position{ .p = wild_p, .prev = wild_p },
        .unit = comp.Unit{ .kind = .wolf_big, .team = 2, .radius = 70 },
        .health = comp.Health{ .hp = 800, .max = 800 },
        .stats = data.Stats{ .hp = 800 },
        .buffs = comp.Buffs{},
    });
    g.tick();
    c.effect.shieldUnit(g, wild_e, 600, 5.0);

    const foe_hp_pre_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.10); // during 0.25s windup -> telegraph_ring active
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);

    c.runSim(g, 0.40); // past 0.25s windup + 0.15s recover

    try std.testing.expectEqual(@as(f32, 0), g.w.get(foe, .health).?.shield);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_pre_r - 200);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.silence));
    try std.testing.expect(g.w.get(wild_e, .health).?.shield > 0);
    try std.testing.expectApproxEqAbs(@as(f32, 800), g.w.get(wild_e, .health).?.hp, 1.0);
}

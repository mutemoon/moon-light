//! Clean-room kit implementation for Viego (the Ruined King).
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;
const style = @import("../../style.zig");

const corpse_duration: f32 = 8.0;
const corpse_click_snap_radius: f32 = 150.0;
const corpse_click_range: f32 = 350.0;

const q_mark_dur: f32 = 5.0;
const q_non_hero_onhit_cap: f32 = 250.0;
const tag_q_mark: f32 = 8101.0;
const tag_r_mark: f32 = 8102.0;
const r_mark_dur: f32 = 1.4;

const w_dash_range: f32 = 300.0;
const w_dash_speed: f32 = 1100.0;
const w_charge_full: f32 = 1.0;
const w_charge_max_hold: f32 = 3.0;
const w_charge_ms_mult: f32 = 0.85;
const w_min_bolt_range: f32 = 450.0;
const w_max_bolt_range: f32 = 900.0;
const w_bolt_speed: f32 = 1300.0;
const w_bolt_width: f32 = 60.0;
const w_min_stun_dur: f32 = 0.25;
const w_max_stun_dur: f32 = 1.25;

const e_mist_radius: f32 = 375.0;
const e_mist_dur: f32 = 8.0;
const e_mist_spread_speed: f32 = 1800.0;
const e_wave_speed: f32 = 1600.0;

const r_leap_dur: f32 = 0.42;
const r_arc_h: f32 = 2.6;
const r_knockback_dist: f32 = 250.0;

// DynState indices:
// ent[0..2], f[0..2]: Q passive mark targets & timers
// ent[3]: E mist spectre projectile entity
// u[0]: W charge state (0=idle, 1=charging)
// u[1]: inside own E mist flag (0/1)
// u[2]: W orbiting mist orb count (3 while charging)
// u[3]: W cast rank
// u[4]: R leap slam pending (0/1)
// u[5]: R cast rank
// u[6]: E spectre wave in flight (0/1)
// u[7]: Q windup telegraph emitted flag (0/1)
// f[3]: W charge elapsed (0..w_charge_max_hold)
// f[4]: W base damage
// f[5]: R leap remaining time
// f[6]: R base damage
// f[7]: R crit chance
// f[8]: R aim angle
// f[9]: E mist duration
// pt[0]: R landing position
// pt[1]: E wave last position
// pt[2]: E wave direction
const u_w_charge: usize = 0;
const u_in_mist: usize = 1;
const u_w_orbs: usize = 2;
const u_w_rank: usize = 3;
const u_r_leap: usize = 4;
const u_r_rank: usize = 5;
const u_e_flying: usize = 6;
const u_q_tele: usize = 7;

const f_w_elapsed: usize = 3;
const f_w_dmg: usize = 4;
const f_r_timer: usize = 5;
const f_r_dmg: usize = 6;
const f_r_crit: usize = 7;
const f_r_dir: usize = 8;
const f_e_dur: usize = 9;

fn makeWBoltDef(range: f32, stun_dur: f32) data.Ability {
    return .{
        .name = "千载幽咽",
        .desc = "黑雾冲击命中首位敌人造成魔法伤害与眩晕",
        .kind = .bolt,
        .style = .bolt_magic,
        .cd = 0,
        .mana = 0,
        .dtype = .magic,
        .range = range,
        .radius = w_bolt_width,
        .speed = w_bolt_speed,
        .cc = .stun,
        .cc_dur = stun_dur,
    };
}

const w_bolt_tiers = [5]data.Ability{
    makeWBoltDef(450.0, 0.25),
    makeWBoltDef(562.5, 0.50),
    makeWBoltDef(675.0, 0.75),
    makeWBoltDef(787.5, 1.00),
    makeWBoltDef(900.0, 1.25),
};

const e_wave_def: data.Ability = .{
    .name = "茫茫焦土",
    .desc = "向前掷出黑雾灵体展开迷雾",
    .kind = .bolt,
    .style = .zone_magic,
    .cd = 0,
    .mana = 0,
    .dtype = .magic,
    .range = 750,
    .radius = 65,
    .speed = e_wave_speed,
};

pub const def: data.HeroDef = .{
    .name = "佛耶戈",
    .title = "破败之王",
    .role = "战士 / 刺客",
    .lore = "执念不灭的亡国君王，操纵黑雾侵蚀疆场，并占据败者躯壳继续杀戮。",
    .passive = .{ "君命已逝", "参与击杀敌方英雄后可占据其亡魂，回复生命并暂获其基础技能与一次免费痛贯天灵。" },
    .base = .{
        .hp = 630,
        .mp = 0,
        .hp_regen = 1.6,
        .mp_regen = 0,
        .ad = 57,
        .armor = 34,
        .mr = 32,
        .attack_speed = 0.658,
        .ms = 345,
        .range = 200,
    },
    .per = .{
        .hp = 109,
        .mp = 0,
        .hp_regen = 0.16,
        .mp_regen = 0,
        .ad = 3.5,
        .armor = 5.0,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .trinity_force, .sundered_sky, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{
            .name = "破败王剑",
            .desc = "被动使普攻附带当前生命百分比额外伤害并在技能命中后触发双击回血；主动向前刺出一道破败剑气。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 5,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 10,
            .ad = 0.40,
            .dtype = .physical,
            .range = 600,
            .radius = 65,
            .windup = 0.35,
            .recover = 0.10,
        },
        .{
            .name = "千载幽咽",
            .desc = "蓄力凝聚黑雾后向前短距突进并掷出冲击波，随蓄力延长射程与眩晕时长。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 14,
            .cd_per = 2,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 40,
            .ad = 0.60,
            .dtype = .magic,
            .range = w_max_bolt_range,
            .radius = w_bolt_width,
            .speed = w_bolt_speed,
            .windup = 0.0,
            .recover = 0.10,
            .cc = .stun,
            .cc_dur = w_max_stun_dur,
        },
        .{
            .name = "茫茫焦土",
            .desc = "向前释放黑雾灵体并展开持续黑雾区域，佛耶戈身处黑雾内获得伪装、移速与攻速加成。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 22,
            .cd_per = 3,
            .mana = 0,
            .range = 750,
            .radius = e_mist_radius,
            .buff_dur = e_mist_dur,
            .windup = 0.12,
            .recover = 0.08,
        },
        .{
            .name = "痛贯天灵",
            .desc = "跃向目标地点重斩范围内生命最低的敌人造成已损失生命处决伤害，并击退其余敌人。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 30,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 75,
            .ad = 0.60,
            .dtype = .physical,
            .range = 500,
            .radius = 300,
            .windup = 0.10,
            .recover = 0.12,
        },
    },
};

fn qPct(h: *const comp.Hero) f32 {
    if (h.rank[0] == 0) return 0;
    return 0.05 + 0.01 * @as(f32, @floatFromInt(h.rank[0]));
}

fn qOnHitMagic(g: *const Game, h: *const comp.Hero, target: Entity) f32 {
    const pct = qPct(h);
    if (pct <= 0) return 0;
    const tu = g.w.get(target, .unit) orelse return 0;
    if (tu.kind.structure()) return 0;
    const thp = g.w.get(target, .health) orelse return 0;
    const raw = thp.hp * pct;
    return if (tu.kind == .hero) raw else @min(raw, q_non_hero_onhit_cap);
}

fn refreshTagBuff(g: *Game, src: Entity, dst: Entity, tag: f32, dur: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - tag) < 0.1) {
            bx.time = dur;
            bx.dur = dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .dur = dur, .src = src });
}

fn clearTagBuff(g: *Game, src: Entity, dst: Entity, tag: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - tag) < 0.1) {
            bx.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn markTarget(g: *Game, src: Entity, h: *comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    refreshTagBuff(g, src, target, tag_q_mark, q_mark_dur);
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            d.f[i] = q_mark_dur;
            return;
        }
    }
    for (0..3) |i| {
        if (d.ent[i].isNone() or d.f[i] <= 0) {
            d.ent[i] = target;
            d.f[i] = q_mark_dur;
            return;
        }
    }
    d.ent[0] = target;
    d.f[0] = q_mark_dur;
}

fn hasMark(h: *const comp.Hero, target: Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| {
        if (d.f[i] > 0 and d.ent[i].eql(target)) return true;
    }
    return false;
}

fn consumeMark(g: *Game, src: Entity, h: *comp.Hero, target: Entity) bool {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.f[i] > 0 and d.ent[i].eql(target)) {
            d.ent[i] = .none;
            d.f[i] = 0;
            clearTagBuff(g, src, target, tag_q_mark);
            return true;
        }
    }
    return false;
}

fn insideOwnMist(g: *const Game, e: Entity, pos: Vec2) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.containsPoint(pos)) {
            return true;
        }
    }
    return false;
}

fn spawnMistZone(g: *Game, e: Entity, team: u8, center: Vec2, dur: f32, dir: Vec2) void {
    if (g.fields.spawnWallContour(e, team, center, e_mist_radius, dur, e_mist_spread_speed, 2)) |fi| {
        g.fields.list[fi].dir = dir.angle();
    }
    g.emit(.{ .area = .{ .p = center, .dir = dir.angle(), .radius = e_mist_radius, .a = &def.abilities[2], .src = e } });
}

fn releaseW(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2) void {
    const d = c.dyn(h);
    const charge = std.math.clamp(d.f[f_w_elapsed] / w_charge_full, 0.0, 1.0);
    const rank = @max(@as(u8, 1), d.u[u_w_rank]);
    const dmg = d.f[f_w_dmg];

    d.channel = .{};
    d.u[u_w_charge] = 0;
    d.u[u_w_orbs] = 0;
    d.f[f_w_elapsed] = 0;

    const u = g.w.get(e, .unit) orelse return;
    const pos_comp = g.w.get(e, .pos) orelse return;
    const pos = pos_comp.p;
    const dir = c.dirTo(pos, cursor);
    pos_comp.face = dir.angle();

    const tier: usize = @min(@as(usize, 4), @as(usize, @intFromFloat(@round(charge * 4.0))));
    const bolt_def = &w_bolt_tiers[tier];

    _ = c.effect.dashUnit(g, e, .{
        .cursor = cursor,
        .range = w_dash_range,
        .speed = w_dash_speed,
        .wall_mode = .cross_if_landable,
    });

    g.fx(pos, .{
        .kind = .telegraph_rect,
        .dur = 0.16,
        .radius = bolt_def.range,
        .width = w_bolt_width,
        .dir = dir.angle(),
        .team = u.team,
        .color = style.vfx_pal.spectral,
    });
    g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = w_bolt_width, .a = &def.abilities[1], .src = e } });

    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = pos.add(dir.mul(u.radius)),
        .dir = dir,
        .speed = w_bolt_speed,
        .range = bolt_def.range,
        .width = w_bolt_width,
        .dmg = dmg,
        .dtype = .magic,
        .pierce = false,
        .ability = bolt_def,
        .color = style.vfx_pal.spectral,
        .vfx_slot = 1,
    });

    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    h.cd[1] = def.abilities[1].cooldown(rank, st);
    h.cd_max[1] = h.cd[1];
    h.cast_lock = def.abilities[1].recover;
}

fn resolveRSlam(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const land_p = d.pt[0];
    const rank = @max(@as(u8, 1), d.u[u_r_rank]);
    const dmg = d.f[f_r_dmg];
    const crit = d.f[f_r_crit];
    const r_dir = d.f[f_r_dir];
    const a = &def.abilities[3];

    const targets = c.effect.queryCircle(g, e, u.team, land_p, a.radius, .{});
    var primary: Entity = .none;
    var best_hp: f32 = std.math.floatMax(f32);
    var best_is_hero = false;

    for (targets.slice()) |dst| {
        const tu = g.w.get(dst, .unit) orelse continue;
        const thp = g.w.get(dst, .health) orelse continue;
        const is_hero = tu.kind == .hero;
        if (is_hero and !best_is_hero) {
            best_is_hero = true;
            best_hp = thp.hp;
            primary = dst;
        } else if (is_hero == best_is_hero and thp.hp < best_hp) {
            best_hp = thp.hp;
            primary = dst;
        }
    }

    const crit_mult: f32 = 1.0 + crit * 0.75;
    const exec_pct: f32 = 0.15 + 0.05 * @as(f32, @floatFromInt(rank -| 1));

    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        markTarget(g, e, h, dst);
        if (dst.eql(primary)) {
            const thp = g.w.get(dst, .health).?;
            const missing = @max(0.0, thp.max - thp.hp);
            const exec_dmg = (dmg + missing * exec_pct) * crit_mult;
            g.hit(.{
                .src = e,
                .dst = dst,
                .amount = exec_dmg,
                .dtype = .physical,
                .flags = .{ .ability = true, .crit = crit > 0 },
                .style = a.style,
            });
            _ = c.effect.applyCc(g, e, dst, .slow, 0.25, 0.99);
            refreshTagBuff(g, e, dst, tag_r_mark, r_mark_dur);
        } else {
            g.hit(.{
                .src = e,
                .dst = dst,
                .amount = dmg * crit_mult,
                .dtype = .physical,
                .flags = .{ .ability = true, .crit = crit > 0 },
                .style = a.style,
            });
            c.effect.displaceUnit(g, dst, land_p, r_knockback_dist);
        }
    }
    g.emit(.{ .area = .{ .p = land_p, .dir = r_dir, .radius = a.radius, .a = a, .src = e, .variant = 0 } });
    if (!primary.isNone()) {
        g.emit(.{ .area = .{ .p = c.posOf(g, primary), .dir = 0.78, .radius = a.radius, .a = a, .src = e, .variant = 1 } });
    }

    if (h.spell.morph.active) c.spellbook.endMorph(g, e);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.f[i] > 0) {
            d.f[i] -= c.dt;
            if (d.f[i] <= 0) {
                d.f[i] = 0;
                d.ent[i] = .none;
            }
        }
    }

    const pos_comp = g.w.get(e, .pos) orelse return;
    const pos = pos_comp.p;
    const u = g.w.get(e, .unit) orelse return;

    // Q windup telegraph_rect emitted on first cast windup tick.
    if (h.cast.slot == 0) {
        if (d.u[u_q_tele] == 0) {
            d.u[u_q_tele] = 1;
            const q_dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = def.abilities[0].range,
                .width = def.abilities[0].radius,
                .dir = q_dir.angle(),
                .team = u.team,
                .color = style.vfx_pal.spectral,
            });
        }
    } else {
        d.u[u_q_tele] = 0;
    }

    // W mobile charge tracking.
    if (d.u[u_w_charge] == 1) {
        if (!d.channel.active or d.channel.slot != 1) {
            d.u[u_w_charge] = 0;
            d.u[u_w_orbs] = 0;
            d.f[f_w_elapsed] = 0;
        } else {
            d.f[f_w_elapsed] = @min(w_charge_max_hold, d.f[f_w_elapsed] + c.dt);
            pos_comp.face = c.dirTo(pos, d.channel.cursor).angle();
        }
    }

    // E spectre wave flight -> spawn mist field on wall hit or max range.
    if (d.u[u_e_flying] == 1) {
        if (!d.ent[3].isNone()) {
            if (g.w.get(d.ent[3], .pos)) |wp| {
                d.pt[1] = wp.p;
            } else {
                d.u[u_e_flying] = 0;
                d.ent[3] = .none;
                spawnMistZone(g, e, u.team, d.pt[1], d.f[f_e_dur], d.pt[2]);
            }
        } else {
            d.u[u_e_flying] = 0;
        }
    }

    // R leap timer -> slam impact.
    if (d.u[u_r_leap] == 1) {
        d.f[f_r_timer] -= c.dt;
        if (d.f[f_r_timer] <= 0) {
            d.u[u_r_leap] = 0;
            d.f[f_r_timer] = 0;
            resolveRSlam(g, e, h);
        }
    }

    const in_mist = insideOwnMist(g, e, pos);
    d.u[u_in_mist] = if (in_mist) 1 else 0;
    if (in_mist) {
        if (u.reveal <= 0) u.stealth = .camouflage;
    } else if (u.stealth == .camouflage) {
        u.stealth = .none;
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[u_w_charge] == 1) {
        s.ms *= w_charge_ms_mult;
    }
    if (d.u[u_in_mist] != 0) {
        const r_idx: f32 = @floatFromInt(@max(1, h.rank[2]) - 1);
        s.ms *= 1.0 + 0.30 + 0.05 * r_idx;
        s.as_pct += 0.20 + 0.10 * r_idx;
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    const d = c.dynConst(h);
    if (d.u[u_r_leap] == 1) return false;
    if (d.u[u_w_charge] == 1 and slot != 1) return false;
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot == 1 and h.kit.dyn.u[u_w_charge] == 1) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
        releaseW(g, e, h, cursor);
        return true;
    }
    return false;
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot == 1 and h.kit.dyn.u[u_w_charge] == 1) {
        releaseW(g, e, h, cursor);
    }
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[u_w_charge] == 1 and d.channel.active and d.channel.slot == 1) {
        d.channel.cursor = p;
        if (g.w.get(e, .pos)) |pos| pos.face = c.dirTo(pos.p, p).angle();
    }
}

pub fn onIncomingCc(g: *const Game, dst: Entity, h: *comp.Hero, cc: data.Cc) bool {
    _ = g;
    _ = dst;
    _ = cc;
    return h.kit.dyn.u[u_r_leap] == 1;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const ku = g.w.get(killer, .unit) orelse return;
    const vu = g.w.get(victim, .unit) orelse return;
    if (ku.team == vu.team or vu.kind != .hero) return;
    const vh = g.w.get(victim, .hero) orelse return;
    const vhp = g.w.get(victim, .health) orelse return;
    const vp = c.posOf(g, victim);

    for (g.fields.list) |f| {
        if (f.kind == .corpse and f.left > 0 and f.owner.eql(victim)) return;
    }
    _ = g.fields.spawnCorpse(victim, vu.team, vp, .{
        .kind = vh.kind,
        .level = vh.level,
        .items = vh.items,
        .max_hp = vhp.max,
    }, corpse_duration);
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    if (h.spell.morph.active) return false;
    const u = g.w.get(e, .unit) orelse return false;
    const idx = c.field.Pool.findNearestCorpse(&g.fields, p, 1 - u.team, corpse_click_snap_radius) orelse return false;
    const corpse_pos = g.fields.list[idx].p;
    if (corpse_pos.dist(c.posOf(g, e)) > corpse_click_range) return false;
    return c.spellbook.beginMorph(g, e, idx);
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return c.dynConst(h).f[0] > 0 or c.dynConst(h).f[1] > 0 or c.dynConst(h).f[2] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = e;
    const bonus_magic = qOnHitMagic(g, h, target);
    const marked = hasMark(h, target);
    return .{
        .magic_bonus = bonus_magic,
        .hit_style = if (marked) .cleave else null,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (!consumeMark(g, e, h, target)) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind.structure()) return;
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const q_rank = @max(1, h.rank[0]);
    const second_phys = st.ad * (0.20 + 0.05 * @as(f32, @floatFromInt(q_rank - 1)));
    const second_magic = qOnHitMagic(g, h, target);

    g.hit(.{
        .src = e,
        .dst = target,
        .amount = second_phys,
        .dtype = .physical,
        .flags = .{ .basic = true, .proc = true },
        .style = .cleave,
    });
    if (second_magic > 0) {
        g.hit(.{
            .src = e,
            .dst = target,
            .amount = second_magic,
            .dtype = .magic,
            .flags = .{ .proc = true },
        });
    }
    const heal_mult: f32 = if (tu.kind == .hero) 1.35 else 0.50;
    _ = c.effect.healUnit(g, e, e, (second_phys + second_magic) * heal_mult);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    markTarget(g, src, h, dst);
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    _ = vel;
    _ = ehp;
    const d = c.dynConst(h);
    if (slot == 1 and d.u[u_w_charge] == 1) {
        if (d.f[f_w_elapsed] >= 0.85 or dist <= 400.0) {
            _ = p;
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        }
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const rank = @max(1, ctx.spell.rank);
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;

    switch (ctx.slot) {
        0 => castQ(g, e, h, u.team, pos, ctx.cursor, a, ctx.dmg),
        1 => castW(g, e, h, u, pos, ctx.cursor, rank, ctx.dmg),
        2 => castE(g, e, h, u, pos, ctx.cursor, a),
        3 => castR(g, e, h, u.team, pos, ctx.cursor, a, rank, ctx.dmg, ctx.stats),
        else => {},
    }
}

fn castQ(g: *Game, e: Entity, h: *comp.Hero, team: u8, pos: Vec2, cursor: Vec2, a: *const data.Ability, dmg: f32) void {
    const dir = c.dirTo(pos, cursor);
    const targets = c.effect.queryRect(g, e, team, pos, dir.angle(), a.range, a.radius, .{});
    _ = c.strikeList(g, e, targets, a, dmg, .none, 0, 0);
    for (targets.slice()) |dst| markTarget(g, e, h, dst);
    g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = a.radius, .a = a, .src = e } });
}

fn castW(g: *Game, e: Entity, h: *comp.Hero, u: *const comp.Unit, pos: Vec2, cursor: Vec2, rank: u8, dmg: f32) void {
    _ = e;
    const d = c.dyn(h);
    d.u[u_w_charge] = 1;
    d.u[u_w_orbs] = 3;
    d.u[u_w_rank] = rank;
    d.f[f_w_elapsed] = 0;
    d.f[f_w_dmg] = dmg;
    d.channel = .{
        .active = true,
        .slot = 1,
        .t = w_charge_max_hold,
        .dur = w_charge_max_hold,
        .cursor = cursor,
        .target = .none,
        .can_move = true,
    };
    const dir = c.dirTo(pos, cursor);
    g.fx(pos, .{
        .kind = .telegraph_rect,
        .dur = 0.18,
        .radius = w_dash_range + w_min_bolt_range,
        .width = w_bolt_width,
        .dir = dir.angle(),
        .team = u.team,
        .color = style.vfx_pal.spectral,
    });
}

fn castE(g: *Game, e: Entity, h: *comp.Hero, u: *const comp.Unit, pos: Vec2, cursor: Vec2, a: *const data.Ability) void {
    g.fields.clearSlot(g, e, 2);
    const dir = c.dirTo(pos, cursor);
    const start = pos.add(dir.mul(u.radius));
    const proj_e = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = start,
        .dir = dir,
        .speed = e_wave_speed,
        .range = a.range,
        .width = e_wave_def.radius,
        .dmg = 0,
        .dtype = .magic,
        .no_collide = true,
        .stop_on_wall = true,
        .blockable = false,
        .reflectable = false,
        .ability = &e_wave_def,
        .color = style.vfx_pal.spectral,
        .vfx_slot = 2,
    });
    const d = c.dyn(h);
    d.u[u_e_flying] = 1;
    d.ent[3] = proj_e;
    d.pt[1] = start;
    d.pt[2] = dir;
    d.f[f_e_dur] = a.buff_dur;
}

fn castR(g: *Game, e: Entity, h: *comp.Hero, team: u8, pos: Vec2, cursor: Vec2, a: *const data.Ability, rank: u8, dmg: f32, st: data.Stats) void {
    const dir = c.dirTo(pos, cursor);
    const dist = @min(pos.dist(cursor), a.range);
    const land_p = c.kits.clampPos(g, e, pos.add(dir.mul(dist)));
    const leap_dist = pos.dist(land_p);
    if (leap_dist >= 5.0) {
        _ = c.effect.dashUnit(g, e, .{
            .cursor = land_p,
            .range = a.range,
            .speed = leap_dist / r_leap_dur,
            .wall_mode = .free,
            .arc_h = r_arc_h,
        });
    }
    const d = c.dyn(h);
    d.u[u_r_leap] = 1;
    d.u[u_r_rank] = rank;
    d.f[f_r_timer] = r_leap_dur;
    d.f[f_r_dmg] = dmg;
    d.f[f_r_crit] = st.crit;
    d.f[f_r_dir] = dir.angle();
    d.pt[0] = land_p;

    g.fx(land_p, .{
        .kind = .telegraph_ring,
        .dur = r_leap_dur,
        .radius = a.radius,
        .team = team,
        .color = style.vfx_pal.spectral,
    });
}

test "viego kit" {
    _ = c.kit_api.build(@This());
    try std.testing.expectEqual(@as(usize, 4), def.abilities.len);
    try std.testing.expectEqual(data.ResourceKind.none, def.resource);
    try std.testing.expect(def.base.hp > 0 and def.build.len > 0);

    const kind: data.HeroKind = if (@hasField(data.HeroKind, "viego")) @field(data.HeroKind, "viego") else .warden;
    const g = try c.testDuel(kind);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;
    const u = g.w.get(p, .unit).?;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    const p0 = c.posOf(g, p);
    g.teleport(foe, p0.add(.{ .x = 200, .y = 0 }));
    g.teleport(foe2, p0.add(.{ .x = 260, .y = 40 }));

    // Q: Windup telegraph_rect + active stab + double-strike mark + passive current-HP on-hit + heal.
    const st = g.w.get(p, .stats).?.*;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    h.rank = .{ 5, 5, 5, 3 };
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.05);
    var saw_q_tele = false;
    var qfq = g.w.query(&.{.fx});
    while (qfq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_tele = true;
    };
    try std.testing.expect(saw_q_tele);
    c.runSim(g, 0.35);
    try std.testing.expect(hasMark(h, foe));
    const mod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(mod.magic_bonus > 0);
    g.w.get(p, .health).?.hp = g.w.get(p, .health).?.max * 0.5;
    const hp_before_ds = g.w.get(p, .health).?.hp;
    onBasicAttack(g, p, foe);
    try std.testing.expect(!hasMark(h, foe));
    c.runSim(g, 0.1);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(p, .health).?.hp > hp_before_ds);

    // W: Mobile charge (3 orbiting orbs + self-slow) -> recast dash + mist bolt stunning target.
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.55);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[u_w_charge]);
    try std.testing.expectEqual(@as(u8, 3), h.kit.dyn.u[u_w_orbs]);
    var w_charge_st = st;
    stats(h, &w_charge_st);
    try std.testing.expect(w_charge_st.ms < st.ms);
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[u_w_charge]);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // E: Mist spectre travels to wall or max range and spawns mist zone granting camouflage + MS + AS.
    const e_origin = c.posOf(g, p);
    g.command(p, .{ .cast = .{ .slot = 2, .at = e_origin.add(.{ .x = 500, .y = 0 }) } });
    c.runSim(g, 0.65);
    var mist_center: ?Vec2 = null;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 2 and f.owner.eql(p) and f.left > 0) {
            mist_center = f.p;
            try std.testing.expect(f.containsPoint(f.p));
            break;
        }
    }
    try std.testing.expect(mist_center != null);
    g.teleport(p, mist_center.?);
    u.reveal = 0;
    tick(g, p, h);
    try std.testing.expectEqual(comp.Stealth.camouflage, u.stealth);
    var mist_st = st;
    stats(h, &mist_st);
    try std.testing.expect(mist_st.ms > st.ms and mist_st.as_pct > st.as_pct);

    // P: Takedown spawns corpse, click/proximity triggers morph, R leaps with telegraph_ring -> executes lowest HP & exits morph.
    onHeroTakedown(g, p, foe2);
    const corpse_idx = c.field.Pool.findNearestCorpse(&g.fields, c.posOf(g, foe2), 1 - u.team, 100);
    try std.testing.expect(corpse_idx != null);
    g.teleport(p, c.posOf(g, foe2));
    try std.testing.expect(onMoveOrder(g, p, c.posOf(g, foe2)));
    try std.testing.expect(h.spell.morph.active);

    g.w.get(foe, .health).?.hp = g.w.get(foe, .health).?.max * 0.25;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.18);
    var saw_r_tele = false;
    var rfq = g.w.query(&.{.fx});
    while (rfq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_r_tele = true;
    };
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 0.50);
    try std.testing.expect(!h.spell.morph.active);
    try std.testing.expectEqual(kind, h.kind);
}

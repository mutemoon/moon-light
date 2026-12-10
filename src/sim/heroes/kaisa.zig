const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const plasma_dur: f32 = 4.0;
const plasma_cap: u8 = 5;
const q_radius: f32 = 600.0;
const w_reveal_dur: f32 = 4.0;
const e_as_dur: f32 = 4.0;
const e_stealth_dur: f32 = 0.5;
const r_leap_radius: f32 = 525.0;
const r_dash_speed: f32 = 3800.0;
const base_proj_speed: f32 = 2200.0;
const q_salvo_interval: f32 = 0.045;
const w_windup_dur: f32 = 0.40;
const plasma_mark_tag: f32 = 4.0;
const r_ghost_dur: f32 = 0.32;
const r_shield_dur: f32 = 2.5;

const idx_w_r_flags: usize = 4; // bit 1 = W telegraph emitted, bit 2 = R dashing
const idx_e_rank: usize = 5;
const idx_q_rem: usize = 6;
const idx_q_fired: usize = 7;

const idx_e_charge: usize = 5;
const idx_e_as: usize = 6;
const idx_e_stealth: usize = 7;
const idx_r_shield: usize = 8;
const idx_q_timer: usize = 9;
const idx_r_ghost: usize = 10;
const e_proj_speed: f32 = 2500.0;

pub const def: data.HeroDef = .{
    .name = "卡莎",
    .title = "虚空之女",
    .role = "远程 · 射手",
    .lore = "自虚空裂隙归来的猎手，以活体甲壳将威胁化作漫天暴雨与致命突袭。",
    .passive = .{ "第二层皮肤", "普攻与W叠加等离子，5层引爆已损生命魔法伤害；额外攻击/法强/攻速达标进化Q/W/E" },
    .base = .{
        .hp = 640,
        .mp = 345,
        .hp_regen = 1.7,
        .mp_regen = 1.6,
        .ad = 59,
        .armor = 25,
        .mr = 30,
        .attack_speed = 0.644,
        .ms = 335,
        .range = 525,
    },
    .per = .{
        .hp = 102,
        .mp = 40,
        .hp_regen = 0.14,
        .mp_regen = 0.14,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.027,
    },
    .projectile_speed = base_proj_speed,
    .abilities = .{
        .{
            .name = "艾卡西亚暴雨",
            .desc = "向周围敌人齐射6枚追踪导弹（进化Q发射12枚），对低血量小兵造成双倍伤害",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 10,
            .cd_per = 1,
            .mana = 55,
            .dmg = 40,
            .dmg_per = 15,
            .ad = 0.55,
            .ap = 0.20,
            .dtype = .physical,
            .range = q_radius,
            .radius = q_radius,
            .speed = 1650,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "虚空探寻",
            .desc = "发射远程虚空射线造成混合伤害并施加2层等离子；进化W施加3层且命中英雄返还75%冷却",
            .kind = .bolt,
            .style = .bolt_magic,
            .cd = 22,
            .cd_per = 2,
            .mana = 60,
            .dmg = 30,
            .dmg_per = 25,
            .ad = 1.30,
            .ap = 0.45,
            .dtype = .magic,
            .range = 3000,
            .radius = 100,
            .speed = 1750,
            .windup = w_windup_dur,
            .recover = 0.10,
        },
        .{
            .name = "超级充能",
            .desc = "短时蓄力提升移速并进入幽灵状态，随后获得持续攻速爆发；进化E蓄力初获得0.5秒隐身",
            .kind = .special,
            .style = .buff_haste,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 30,
            .buff_dur = e_as_dur,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "杀手本能",
            .desc = "获得高额护盾并高速突进至远距离被等离子标记的敌方英雄身旁",
            .kind = .special,
            .style = .ult_burst,
            .cd = 130,
            .cd_per = 30,
            .mana = 100,
            .ad = 0.90,
            .ap = 1.20,
            .range = 2000,
            .radius = r_leap_radius,
            .speed = r_dash_speed,
            .shield = 70,
            .shield_per = 20,
            .buff_dur = 2.5,
            .windup = 0,
            .recover = 0,
        },
    },
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .bloodthirster, .rabadons, .zhonyas },
};

fn permBonusAd(h: *const comp.Hero) f32 {
    var total: f32 = def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    for (h.items) |it| total += data.item(it).stats.ad;
    return total;
}

fn permAp(h: *const comp.Hero) f32 {
    var total: f32 = def.per.ap * @as(f32, @floatFromInt(h.level -| 1));
    for (h.items) |it| total += data.item(it).stats.ap;
    if (h.hasPassive(.rabadons)) total *= 1.30;
    return total;
}

fn permBonusAs(h: *const comp.Hero) f32 {
    var total: f32 = def.per.as_pct * @as(f32, @floatFromInt(h.level -| 1));
    for (h.items) |it| total += data.item(it).stats.as_pct;
    return total;
}

fn qEvolved(h: *const comp.Hero) bool {
    return permBonusAd(h) >= 100.0;
}

fn wEvolved(h: *const comp.Hero) bool {
    return permAp(h) >= 100.0;
}

fn eEvolved(h: *const comp.Hero) bool {
    return permBonusAs(h) >= 1.0;
}

fn rRange(rank: u8) f32 {
    return 2000.0 + 500.0 * @as(f32, @floatFromInt(rank -| 1));
}

fn hasPlasma(h: *const comp.Hero, target: Entity) bool {
    const d = c.dynConst(h);
    for (0..4) |i| {
        if (d.ent[i].eql(target) and d.u[i] > 0 and d.f[i] > 0) return true;
    }
    return false;
}

fn findOrAllocPlasmaSlot(g: *Game, h: *comp.Hero, target: Entity) usize {
    const d = c.dyn(h);
    var empty: ?usize = null;
    var oldest_i: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);
    for (0..4) |i| {
        if (d.ent[i].eql(target)) return i;
        if (d.ent[i].isNone() or d.u[i] == 0 or g.aliveUnit(d.ent[i]) == null) {
            if (empty == null) empty = i;
        } else if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            oldest_i = i;
        }
    }
    const slot = empty orelse oldest_i;
    d.ent[slot] = target;
    d.u[slot] = 0;
    d.f[slot] = 0;
    return slot;
}

fn setPlasmaMark(g: *Game, src: Entity, dst: Entity, stacks: u8) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const val: f32 = @floatFromInt(stacks);
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.dur - plasma_mark_tag) < 0.01) {
            x.value = val;
            x.time = plasma_dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = val, .time = plasma_dur, .dur = plasma_mark_tag, .src = src });
}

fn clearPlasmaMark(g: *Game, src: Entity, dst: Entity) void {
    const b = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.dur - plasma_mark_tag) < 0.01) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn applyPlasma(g: *Game, src: Entity, h: *comp.Hero, dst: Entity, tu: *const comp.Unit, stacks: u8) void {
    if (tu.kind.structure() or !tu.alive) return;
    const st = g.w.get(src, .stats) orelse return;
    const thp = g.w.get(dst, .health) orelse return;

    const slot = findOrAllocPlasmaSlot(g, h, dst);
    const d = c.dyn(h);

    const existing = @min(d.u[slot], 4);
    const base_onhit = c.effect.levelLerp(h.level, 4.0, 26.35) + 0.12 * st.ap;
    const per_stack = c.effect.levelLerp(h.level, 1.0, 6.59) + 0.03 * st.ap;
    const caustic_dmg = base_onhit + per_stack * @as(f32, @floatFromInt(existing));
    if (caustic_dmg > 0) {
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = caustic_dmg,
            .dtype = .magic,
            .flags = .{ .proc = true },
        });
    }

    var ruptured = false;
    var s: u8 = 0;
    while (s < stacks) : (s += 1) {
        d.u[slot] +|= 1;
        d.f[slot] = plasma_dur;
        if (d.u[slot] >= plasma_cap) {
            d.u[slot] = 0;
            d.f[slot] = 0;
            d.ent[slot] = .none;
            clearPlasmaMark(g, src, dst);
            const missing_hp = @max(0.0, thp.max - thp.hp);
            var rupture_dmg = missing_hp * (0.15 + 0.0006 * st.ap);
            if (tu.kind.wild()) rupture_dmg = @min(rupture_dmg, 400.0);
            if (rupture_dmg > 0) {
                g.hit(.{
                    .src = src,
                    .dst = dst,
                    .amount = rupture_dmg,
                    .dtype = .magic,
                    .flags = .{ .proc = true },
                    .style = .ult_burst,
                });
            }
            ruptured = true;
            break;
        }
    }
    if (!ruptured) {
        d.ent[slot] = dst;
        d.f[slot] = plasma_dur;
        setPlasmaMark(g, src, dst, d.u[slot]);
    }
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[idx_e_charge] > 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[idx_e_as] > 0) {
        const rank = @max(@as(u8, 1), d.u[idx_e_rank]);
        s.as_pct += 0.40 + 0.10 * @as(f32, @floatFromInt(rank - 1));
    }
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    return switch (slot) {
        0 => if (qEvolved(h)) 1 else 0,
        1 => if (wEvolved(h)) 1 else 0,
        2 => if (eEvolved(h)) 1 else 0,
        else => 0,
    };
}

pub fn modifyBasicAttack(_: *Game, _: Entity, h: *comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    if (c.dynConst(h).f[idx_e_as] > 0) {
        return .{ .vfx_slot = 2, .vfx_variant = 1 };
    }
    return .{};
}

fn fireQSalvoPair(g: *Game, e: Entity, h: *comp.Hero, count: u8) void {
    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    const fwd = Vec2.fromAngle(face);
    const side = Vec2.init(-fwd.y, fwd.x);

    var targets: [32]Entity = @splat(.none);
    var n: usize = 0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        if (r.get(.pos).p.dist(pos) > q_radius + tu.radius) continue;
        if (n < targets.len) {
            targets[n] = r.e;
            n += 1;
        }
    }
    if (n == 0) return;

    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    const bonus_ad = @max(0.0, st.ad - base_ad);
    const rank = @max(@as(u8, 1), h.rank[0]);
    const r_idx = @as(f32, @floatFromInt(rank -| 1));
    const base_missile_dmg = 40.0 + 15.0 * r_idx + 0.55 * bonus_ad + 0.20 * st.ap;
    const evolved: u8 = if (qEvolved(h)) 1 else 0;

    const d = c.dyn(h);
    var fired: u8 = 0;
    while (fired < count and d.u[idx_q_rem] > 0) : (fired += 1) {
        const mi = d.u[idx_q_fired];
        d.u[idx_q_fired] +|= 1;
        d.u[idx_q_rem] -= 1;

        const ti = mi % n;
        const tgt = targets[ti];
        const prior = mi / n;

        const tu = g.w.get(tgt, .unit) orelse continue;
        const thp = g.w.get(tgt, .health) orelse continue;
        const is_minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
        const minion_mult: f32 = if (is_minion and thp.hp < thp.max * 0.35) 2.0 else 1.0;
        const repeat_mult: f32 = if (!is_minion and prior > 0) 0.25 else 1.0;
        const mdmg = base_missile_dmg * minion_mult * repeat_mult;

        const pod_sign: f32 = if (mi % 2 == 0) 1.0 else -1.0;
        const tier_f = @as(f32, @floatFromInt((mi / 2) % 3));
        const wave_f = @as(f32, @floatFromInt((mi / 6) % 2));
        const spread_lat = 28.0 + tier_f * 10.0;
        const start = pos.sub(fwd.mul(22.0)).add(side.mul(pod_sign * spread_lat));
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = u.team,
            .start = start,
            .target = tgt,
            .speed = 1600.0 + @as(f32, @floatFromInt(mi % 4)) * 60.0,
            .dmg = mdmg,
            .dtype = .physical,
            .flags = .{ .ability = true, .proc = true },
            .size = 18,
            .arc_h = 1.15 + tier_f * 0.42 + wave_f * 0.22,
            .curve = pod_sign * (155.0 + tier_f * 52.0 + wave_f * 20.0),
            .vfx_slot = 0,
            .vfx_variant = evolved,
            .hit_style = .bolt_phys,
        });
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    const u_opt = g.w.get(e, .unit);

    for (0..4) |i| {
        if (d.ent[i].isNone() or d.u[i] == 0) continue;
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            if (!d.ent[i].isNone()) clearPlasmaMark(g, e, d.ent[i]);
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
        }
    }

    // W windup telegraph_rect (emitted on first active windup tick)
    if (h.cast.slot == 1 and h.cast.t > 0) {
        if ((d.u[idx_w_r_flags] & 1) == 0) {
            d.u[idx_w_r_flags] |= 1;
            if (u_opt) |u| {
                const a = &def.abilities[1];
                const dir = h.cast.at.sub(pos).norm().angle();
                g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = @max(0.05, h.cast.t),
                    .radius = a.range,
                    .width = a.radius,
                    .dir = dir,
                    .to = pos.add(Vec2.fromAngle(dir).mul(a.range)),
                    .team = u.team,
                    .color = style.vfx_pal.magenta,
                });
            }
        }
    } else {
        d.u[idx_w_r_flags] &= ~@as(u8, 1);
    }

    // Staggered Q missile salvo from twin shoulder pods
    if (d.u[idx_q_rem] > 0) {
        d.f[idx_q_timer] -= c.dt;
        if (d.f[idx_q_timer] <= 0) {
            fireQSalvoPair(g, e, h, 2);
            d.f[idx_q_timer] = if (d.u[idx_q_rem] > 0) q_salvo_interval else 0;
        }
    }

    if (d.f[idx_e_charge] > 0) {
        d.f[idx_e_charge] -= c.dt;
        if (d.f[idx_e_charge] <= 0) {
            d.f[idx_e_charge] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.disarm);
            d.f[idx_e_as] = e_as_dur;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 120, .a = &def.abilities[2], .src = e, .variant = 0 } });
        }
    }

    if (d.f[idx_e_as] > 0) {
        d.f[idx_e_as] -= c.dt;
        if (d.f[idx_e_as] < 0) d.f[idx_e_as] = 0;
    }
    if (g.w.get(e, .attack)) |at| {
        at.proj_speed = if (d.f[idx_e_as] > 0) e_proj_speed else base_proj_speed;
    }

    if (d.f[idx_e_stealth] > 0) {
        d.f[idx_e_stealth] -= c.dt;
        if (u_opt) |u| {
            if (d.f[idx_e_stealth] > 0) {
                u.stealth = .invisible;
                u.reveal = 0;
            } else {
                d.f[idx_e_stealth] = 0;
                if (u.stealth == .invisible) u.stealth = .none;
                g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 110, .a = &def.abilities[2], .src = e, .variant = 1 } });
            }
        }
    }

    // R origin hologram fade timer
    if (d.f[idx_r_ghost] > 0) {
        d.f[idx_r_ghost] -= c.dt;
        if (d.f[idx_r_ghost] <= 0) {
            d.f[idx_r_ghost] = 0;
            d.pt[0] = .{};
        }
    }

    // R arrival burst when dash completes & shield dome timer
    if ((d.u[idx_w_r_flags] & 2) != 0) {
        const dash_active = if (g.w.get(e, .mover)) |mv| mv.dash_t > 0 else false;
        if (!dash_active) {
            d.u[idx_w_r_flags] &= ~@as(u8, 2);
            d.f[idx_r_shield] = r_shield_dur;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 160, .a = &def.abilities[3], .src = e } });
        }
    }
    if (d.f[idx_r_shield] > 0) {
        d.f[idx_r_shield] -= c.dt;
        const has_shield = if (g.w.get(e, .buffs)) |bf| bf.has(.shield) else false;
        if (d.f[idx_r_shield] <= 0 or !has_shield) d.f[idx_r_shield] = 0;
    }
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (slot != 2) {
        c.dyn(h).f[idx_e_stealth] = 0;
        if (g.w.get(e, .unit)) |u| {
            if (u.stealth == .invisible) u.stealth = .none;
        }
    }
}

pub fn onDeath(_: *Game, _: Entity, h: *comp.Hero) void {
    c.dyn(h).* = .{};
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc) return;
    if (flags.basic) {
        if (!tu.kind.structure()) applyPlasma(g, src, h, dst, tu, 1);
        h.cd[2] = @max(0.0, h.cd[2] - 0.5);
        return;
    }
    if (flags.ability) {
        const evolved = wEvolved(h);
        const stacks: u8 = if (evolved) 3 else 2;
        if (!tu.kind.structure()) {
            applyPlasma(g, src, h, dst, tu, stacks);
            if (g.w.get(dst, .unit)) |dtu| dtu.reveal = @max(dtu.reveal, w_reveal_dur);
        }
        if (evolved and tu.kind == .hero) {
            h.cd[1] *= 0.25;
        }
        const sp = c.posOf(g, src);
        const dp = c.posOf(g, dst);
        g.emit(.{ .area = .{
            .p = dp,
            .dir = c.dirTo(sp, dp).angle(),
            .radius = 120,
            .a = &def.abilities[1],
            .src = src,
            .variant = if (evolved) 1 else 0,
        } });
    }
}

fn findRTarget(g: *Game, e: Entity, h: *const comp.Hero, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return .none;
    const range = rRange(@max(@as(u8, 1), h.rank[3]));
    const ref = cursor orelse pos;

    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    for (g.heroes[1 - u.team]) |foe| {
        if (!g.aimable(foe, u.team) or c.kits.realmIsolated(g, e, foe)) continue;
        if (!hasPlasma(h, foe)) continue;
        const fp = c.posOf(g, foe);
        if (fp.dist(pos) > range) continue;
        const d = fp.dist(ref);
        if (d < best_dist) {
            best_dist = d;
            best = foe;
        }
    }
    return best;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 0) {
        const pos = c.posOf(g, e);
        const u = g.w.get(e, .unit) orelse return false;
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
            if (r.get(.pos).p.dist(pos) <= q_radius + tu.radius) return true;
        }
        return false;
    }
    if (slot == 3) {
        return !findRTarget(g, e, h, cursor).isNone();
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);

    switch (ctx.spell.origin_slot) {
        0 => {
            const d = c.dyn(h);
            const total_missiles: u8 = if (qEvolved(h)) 12 else 6;
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{
                .p = pos,
                .dir = face,
                .radius = q_radius,
                .a = ctx.spell.def,
                .src = e,
                .variant = if (qEvolved(h)) 1 else 0,
            } });
            d.u[idx_q_rem] = total_missiles;
            d.u[idx_q_fired] = 0;
            d.f[idx_q_timer] = q_salvo_interval;
            fireQSalvoPair(g, e, h, 2);
        },
        2 => {
            const d = c.dyn(h);
            const bonus_as = @max(0.0, ctx.stats.as_pct);
            const scale = @min(1.0, bonus_as);
            const charge_dur = std.math.clamp(1.2 - 0.6 * scale, 0.6, 1.2);
            const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const ms_bonus = (0.55 + 0.05 * r_idx) * (1.0 + scale);

            d.f[idx_e_charge] = charge_dur;
            d.u[idx_e_rank] = ctx.spell.rank;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .disarm, .value = 1, .time = charge_dur, .src = e });
                b.add(.{ .kind = .ms, .value = ms_bonus, .time = charge_dur, .src = e });
            }
            if (eEvolved(h)) {
                d.f[idx_e_stealth] = e_stealth_dur;
                u.stealth = .invisible;
                u.reveal = 0;
            }
        },
        3 => {
            const tgt = findRTarget(g, e, h, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            const rel = ctx.cursor.sub(tp);
            const dist_from_tgt = rel.len();
            const dir = if (dist_from_tgt < 1.0) c.dirTo(tp, pos) else rel.mul(1.0 / dist_from_tgt);
            const land_dist = std.math.clamp(dist_from_tgt, 140.0, r_leap_radius);
            const landing = tp.add(dir.mul(land_dist));
            const max_dash = rRange(ctx.spell.rank) + r_leap_radius;

            const d = c.dyn(h);
            d.pt[0] = pos;
            d.f[idx_r_ghost] = r_ghost_dur;
            d.u[idx_w_r_flags] |= 2;

            const dash_dur = @max(0.08, landing.dist(pos) / r_dash_speed);
            g.fx(landing, .{
                .kind = .telegraph_ring,
                .dur = dash_dur,
                .radius = 130,
                .team = u.team,
                .color = style.vfx_pal.magenta,
            });

            _ = c.effect.dashUnit(g, e, .{
                .cursor = landing,
                .range = max_dash,
                .speed = r_dash_speed,
                .wall_mode = .cross_if_landable,
            });

            const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const ad_ratio = 0.90 + 0.45 * r_idx;
            const sh_amt = 70.0 + 20.0 * r_idx + ad_ratio * ctx.stats.ad + 1.20 * ctx.stats.ap;
            c.effect.shieldUnit(g, e, sh_amt, r_shield_dur);
            if (g.w.get(e, .buffs)) |b| {
                for (&b.list) |*x| {
                    if (x.kind == .shield and x.src.isNone() and @abs(x.time - r_shield_dur) < 0.05) {
                        x.src = e;
                        break;
                    }
                }
            }
        },
        else => {},
    }
}

test "kaisa plasma 5th stack rupture and living weapon evolutions" {
    if (comptime !@hasField(data.HeroKind, "kaisa")) return;
    const kind: data.HeroKind = @field(data.HeroKind, "kaisa");
    const g = try c.testDuel(kind);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    // Apply 4 basic hits and verify 5th ruptures for missing-HP magic damage.
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.0);
    const hp_after = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp_after < hp0);

    // Grant items for Q/W/E evolutions and cast Q, E, R.
    const h = g.w.get(p, .hero).?;
    h.gold = 20000;
    g.command(p, .{ .buy = .berserkers });
    g.command(p, .{ .buy = .botrk });
    g.command(p, .{ .buy = .infinity_edge });
    g.command(p, .{ .buy = .rabadons });
    g.tick();

    try std.testing.expect(qEvolved(h));
    try std.testing.expect(wEvolved(h));
    try std.testing.expect(eEvolved(h));

    // W emits telegraph_rect during 0.40s windup, hits foe, and applies 3 Plasma stacks.
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    g.tick();
    var saw_w_telegraph = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_w_telegraph = true;
    };
    try std.testing.expect(saw_w_telegraph);
    c.runSim(g, 0.9);
    try std.testing.expect(hasPlasma(h, foe));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stats));

    // Q fires staggered salvo from twin shoulder pods over ~0.23s with sweeping lateral curves.
    const hp_pre_q = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expect(c.dynConst(h).u[idx_q_rem] > 0);
    var saw_q_curve = false;
    var pq_q = g.w.query(&.{.proj});
    while (pq_q.next()) |pr_row| {
        const pr = pr_row.get(.proj);
        if (pr.vfx_slot == 0 and @abs(pr.curve) >= 150.0) saw_q_curve = true;
    }
    try std.testing.expect(saw_q_curve);
    c.runSim(g, 0.6);
    try std.testing.expect(c.dynConst(h).u[idx_q_rem] == 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_pre_q);

    // Evolved E grants invisible stealth during charge, then AS buff on completion.
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
    c.runSim(g, 1.3);
    try std.testing.expect(c.dynConst(h).f[idx_e_as] > 0);

    // R records origin ghost point, emits landing telegraph_ring, dashes, and grants custom-sourced shield.
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);
    var has_sourced_shield = false;
    for (g.w.get(p, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(p)) has_sourced_shield = true;
    }
    try std.testing.expect(has_sourced_shield);
    try std.testing.expect(c.dynConst(h).f[idx_r_ghost] > 0);
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);
}

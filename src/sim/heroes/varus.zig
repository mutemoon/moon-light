//! Varus — poke and blight marksman with Living Vengeance AS passive, chargeable Q, Blighted Quiver pops, E grievous zone, and spreading R root.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_dur: f32 = 5.0;
const blight_dur: f32 = 6.0;
const blight_cap: u8 = 3;
const q_min_range: f32 = 895.0;
const q_max_range: f32 = 1595.0;
const q_charge_time: f32 = 1.25;
const q_max_hold: f32 = 1.60;
const q_proj_speed: f32 = 1900.0;
const q_proj_width: f32 = 70.0;
const w_active_dur: f32 = 6.0;
const e_delay: f32 = 0.45;
const e_zone_radius: f32 = 280.0;
const e_zone_dur: f32 = 4.0;
const r_bolt_speed: f32 = 1500.0;
const r_bolt_width: f32 = 90.0;
const r_spread_radius: f32 = 550.0;
const r_root_dur: f32 = 2.0;

pub const def: data.HeroDef = .{
    .name = "Varus",
    .title = "The Arrow of Retribution",
    .role = "射手 / 炮手",
    .lore = "背负暗裔弓矢的复仇射手，以枯萎印记层层侵蚀敌人，再用蓄力穿刺箭与腐败锁链将其贯穿禁锢。",
    .passive = .{ "复仇渴望", "击杀单位获得持续5秒的攻速加成（参与击杀英雄翻三倍），并随攻速获得额外攻击力与法强。" },
    .base = .{
        .hp = 600,
        .mp = 360,
        .hp_regen = 3.7,
        .mp_regen = 8.0,
        .ad = 59,
        .armor = 27,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 330,
        .range = 575,
    },
    .per = .{
        .hp = 105,
        .mp = 40,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 3.4,
        .armor = 4.6,
        .mr = 1.3,
        .as_pct = 0.035,
    },
    .projectile_speed = 2200,
    .visual_base = .ash,
    .abilities = .{
        .{
            .name = "穿刺之箭",
            .desc = "蓄力提升射程与伤害至1.6倍，再次施放射出穿透箭；引爆枯萎印记时返还基础技能冷却。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 16,
            .cd_per = 1,
            .mana = 50,
            .dmg = 55,
            .dmg_per = 42.5,
            .dtype = .physical,
            .range = q_max_range,
            .radius = q_proj_width,
            .speed = q_proj_speed,
            .pierce = true,
        },
        .{
            .name = "枯萎箭袋",
            .desc = "被动：普攻造成额外魔法伤害并叠加最多3层枯萎，被技能引爆造成最大生命值魔法伤害。主动：强化下一发穿刺之箭附带已损失生命值魔法处决。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 36,
            .cd_per = 3,
            .mana = 0,
            .buff_dur = w_active_dur,
        },
        .{
            .name = "箭雨",
            .desc = "向目标区域降下箭雨造成物理伤害，留下持续4秒的减速与40%重伤区域。",
            .kind = .special,
            .style = .zone_phys,
            .cd = 18,
            .cd_per = 2,
            .mana = 90,
            .dmg = 60,
            .dmg_per = 30,
            .dtype = .physical,
            .range = 925,
            .radius = e_zone_radius,
            .windup = 0.24,
            .recover = 0.1,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = 1.0,
        },
        .{
            .name = "腐败锁链",
            .desc = "射出腐败锁链禁锢首个命中的敌方英雄2秒并叠加枯萎，随后向周围敌方英雄蔓延禁锢与伤害。",
            .kind = .special,
            .style = .ult_control,
            .cd = 100,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 1.0,
            .dtype = .magic,
            .range = 1370,
            .radius = r_bolt_width,
            .speed = r_bolt_speed,
            .windup = 0.24,
            .recover = 0.1,
            .cc = .root,
            .cc_dur = r_root_dur,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .eclipse, .bastionbreaker },
};

fn bonusAdOf(h: *const comp.Hero, st: data.Stats) f32 {
    const hd = data.hero(h.kind);
    const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn syncBlightMark(g: *Game, src: Entity, dst: Entity, stacks: u8) void {
    if (dst.isNone()) return;
    const b = g.w.get(dst, .buffs) orelse return;
    if (stacks == 0) {
        for (&b.list) |*x| {
            if (x.kind == .stats and x.src.eql(src) and x.value >= 0.5 and x.value <= 3.5) x.* = .{};
        }
        b.settle();
        return;
    }
    const val: f32 = @floatFromInt(stacks);
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value >= 0.5 and x.value <= 3.5) {
            x.value = val;
            x.time = blight_dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = val, .time = blight_dur, .src = src });
}

fn addBlight(g: *Game, src: Entity, h: *comp.Hero, target: Entity) void {
    if (g.aliveUnit(target) == null) return;
    const d = c.dyn(h);
    var empty_slot: ?usize = null;
    var oldest_slot: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[i].eql(target) and d.u[i] > 0) {
            d.u[i] = @min(blight_cap, d.u[i] + 1);
            d.f[i] = blight_dur;
            syncBlightMark(g, src, target, d.u[i]);
            return;
        }
        if (d.u[i] == 0 or d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            if (empty_slot == null) empty_slot = i;
        } else if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            oldest_slot = i;
        }
    }
    const idx = empty_slot orelse oldest_slot;
    if (!d.ent[idx].isNone() and d.u[idx] > 0) syncBlightMark(g, src, d.ent[idx], 0);
    d.ent[idx] = target;
    d.u[idx] = 1;
    d.f[idx] = blight_dur;
    syncBlightMark(g, src, target, 1);
}

fn popBlight(g: *Game, src: Entity, h: *comp.Hero, dst: Entity, tu: *const comp.Unit) void {
    const d = c.dyn(h);
    var stacks: u8 = 0;
    for (0..3) |i| {
        if (d.ent[i].eql(dst) and d.f[i] > 0 and d.u[i] > 0) {
            stacks = d.u[i];
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            syncBlightMark(g, src, dst, 0);
            break;
        }
    }
    if (stacks == 0 or h.rank[1] == 0) return;

    const st = g.w.get(src, .stats).?;
    const dhp = g.w.get(dst, .health) orelse return;
    const w_idx = c.rankIdx(h.rank[1], 5);
    const pct_per_stack = 0.03 + 0.01125 * @as(f32, @floatFromInt(w_idx)) + 0.00015 * st.ap;
    var pop_dmg = dhp.max * pct_per_stack * @as(f32, @floatFromInt(stacks));
    if (tu.kind != .hero) pop_dmg = @min(pop_dmg, 120.0 * @as(f32, @floatFromInt(stacks)));

    if (pop_dmg > 0) {
        g.hit(.{ .src = src, .dst = dst, .amount = pop_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .buff_haste });
    }
    const refund_frac = 0.12 * @as(f32, @floatFromInt(stacks));
    for (0..3) |s| {
        h.cd[s] = @max(0.0, h.cd[s] - h.cd_max[s] * refund_frac);
    }
}

fn fireQ(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2, charge_in: f32) void {
    const charge = std.math.clamp(charge_in, 0.0, 1.0);
    const st = g.w.get(e, .stats).?;
    const r_idx = c.rankIdx(h.rank[0], 5);
    const mult = 1.0 + 0.6 * charge;
    const base_dmg = 55.0 + 42.5 * @as(f32, @floatFromInt(r_idx)) + 0.95 * bonusAdOf(h, st.*);
    const dmg = base_dmg * mult;
    const range = q_min_range + (q_max_range - q_min_range) * charge;
    const qa = &data.hero(h.kind).abilities[0];
    const p = c.posOf(g, e);
    const dir = c.dirTo(p, cursor);
    const dir_ang = dir.angle();
    if (g.w.get(e, .pos)) |pos| pos.face = dir_ang;

    const d = c.dyn(h);
    const empowered = d.u[4] != 0 and d.f[7] > 0;
    if (empowered) {
        d.u[4] = 0;
        d.f[7] = 0;
        const w_idx = c.rankIdx(@max(1, h.rank[1]), 5);
        const exec_base = 0.06 + 0.02 * @as(f32, @floatFromInt(w_idx));
        d.f[8] = exec_base * (1.0 + 0.5 * charge);
        d.f[9] = 0.95;
    }

    const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = c.teamOf(g, e),
        .start = p.add(dir.mul(rad)),
        .dir = dir,
        .speed = q_proj_speed,
        .range = range,
        .width = q_proj_width,
        .dmg = dmg,
        .dtype = qa.dtype,
        .pierce = true,
        .ability = qa,
        .color = if (empowered) style.vfx_pal.blood else qa.color,
        .vfx_variant = if (empowered) 1 else 0,
    });
    g.emit(.{ .area = .{ .p = p, .dir = dir_ang, .radius = q_proj_width, .a = qa, .src = e, .variant = if (empowered) 1 else 0 } });
}

fn tickBlight(g: *Game, src: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.u[i] == 0 or d.f[i] <= 0) continue;
        if (g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            continue;
        }
        d.f[i] -= c.dt;
        if (d.f[i] <= 0) {
            syncBlightMark(g, src, d.ent[i], 0);
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
        }
    }
}

fn detonateE(g: *Game, e: Entity, h: *comp.Hero, center: Vec2, rank: u8) void {
    const d = c.dyn(h);
    const ea = &data.hero(h.kind).abilities[2];
    const st = g.w.get(e, .stats).?;
    const team = c.teamOf(g, e);
    const r_idx = c.rankIdx(rank, 5);
    const dmg = 60.0 + 30.0 * @as(f32, @floatFromInt(r_idx)) + 0.90 * bonusAdOf(h, st.*);
    const slow_amt: f32 = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
    const targets = c.effect.queryCircle(g, e, team, center, e_zone_radius, .{});
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ea.style });
        _ = c.effect.applyCc(g, e, dst, .slow, 1.0, slow_amt);
        if (g.w.get(dst, .buffs)) |b| b.add(.{ .kind = .grievous, .value = 0.40, .time = 1.5, .src = e });
    }
    d.pt[0] = center;
    d.f[10] = e_zone_dur;
    d.f[11] = 0.25;
    d.u[6] = rank;
    g.fields.clearSlot(g, e, 2);
    if (g.fields.spawnGroundZone(e, team, center, e_zone_radius, e_zone_dur, 0.5, 0, .physical)) |fidx| {
        g.fields.list[fidx].slot = 2;
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = e_zone_radius, .a = ea, .src = e } });
}

fn tickEZone(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if ((d.u[6] & 0x80) != 0) {
        d.stacks.timer -= c.dt;
        if (d.stacks.timer <= 0) {
            d.stacks.timer = 0;
            const rank = d.u[6] & 0x7f;
            d.u[6] = rank;
            detonateE(g, e, h, d.pt[3], rank);
        }
    }
    if (d.f[10] <= 0) return;
    d.f[10] = @max(0.0, d.f[10] - c.dt);
    d.f[11] -= c.dt;
    if (d.f[11] <= 0) {
        d.f[11] += 0.25;
        const r_idx = c.rankIdx(@max(1, d.u[6] & 0x7f), 5);
        const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
        const team = c.teamOf(g, e);
        const targets = c.effect.queryCircle(g, e, team, d.pt[0], e_zone_radius, .{});
        for (targets.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.35, slow_amt);
            if (g.w.get(dst, .buffs)) |b| b.add(.{ .kind = .grievous, .value = 0.40, .time = 0.5, .src = e });
        }
    }
    if (d.f[10] <= 0) d.f[11] = 0;
}

fn spawnSpreadTether(g: *Game, e: Entity, team: u8, primary: Entity, anchor: Vec2, other: Entity, dur: f32, dtype: data.DamageType) void {
    if (g.fields.spawnTether(e, other, team, anchor, r_spread_radius, dur, 0, dtype)) |fidx| {
        g.fields.list[fidx].slot = 3;
        g.fields.list[fidx].anchor_ent = primary;
        g.fields.list[fidx].resolve_pull = false;
    }
}

fn hasSlotTether(g: *const Game, owner: Entity, target: Entity, slot: u8) bool {
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(owner) and f.slot == slot and f.target.eql(target)) return true;
    }
    return false;
}

fn tickUlt(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const ra = &data.hero(h.kind).abilities[3];
    const team = c.teamOf(g, e);
    if (d.u[3] == 1) {
        const proj_e = d.ent[3];
        if (proj_e.isNone() or g.w.get(proj_e, .proj) == null) {
            d.u[3] = 0;
            d.ent[3] = .none;
            d.f[3] = 0;
            return;
        }
        const ppos_c = g.w.get(proj_e, .pos) orelse {
            d.u[3] = 0;
            d.ent[3] = .none;
            d.f[3] = 0;
            return;
        };
        const from = ppos_c.prev;
        const to = ppos_c.p;
        const mid = from.lerp(to, 0.5);
        var primary: Entity = .none;
        const hits_mid = c.effect.queryCircle(g, e, team, mid, r_bolt_width, .{ .heroes_only = true });
        if (hits_mid.len > 0) {
            primary = hits_mid.slice()[0];
        } else {
            const hits_to = c.effect.queryCircle(g, e, team, to, r_bolt_width, .{ .heroes_only = true });
            if (hits_to.len > 0) primary = hits_to.slice()[0];
        }
        if (!primary.isNone()) {
            g.w.kill(proj_e);
            const ppos = c.posOf(g, primary);
            g.hit(.{ .src = e, .dst = primary, .amount = d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
            _ = c.effect.applyCc(g, e, primary, .root, r_root_dur, 0);
            d.u[3] = 2;
            d.ent[3] = primary;
            d.f[3] = r_root_dur;
            d.u[5] = 3;
            g.fields.clearSlot(g, e, 3);
            const initial_spread = c.effect.queryCircle(g, e, team, ppos, r_spread_radius, .{ .heroes_only = true, .exclude = primary });
            for (initial_spread.slice()) |other| {
                spawnSpreadTether(g, e, team, primary, ppos, other, r_root_dur, ra.dtype);
            }
            g.emit(.{ .area = .{ .p = ppos, .dir = 0, .radius = 120, .a = ra, .src = e, .variant = 0 } });
            g.fx(ppos, .{ .kind = .telegraph_ring, .dur = r_root_dur, .radius = r_spread_radius, .team = team, .color = ra.color });
            return;
        }
    } else if (d.u[3] == 2) {
        const primary = d.ent[3];
        if (g.aliveUnit(primary) == null) {
            g.fields.clearSlot(g, e, 3);
            d.u[3] = 0;
            d.ent[3] = .none;
            d.f[3] = 0;
            d.u[5] = 0;
            return;
        }
        d.f[3] -= c.dt;
        while (d.u[5] > 0 and d.f[3] <= @as(f32, @floatFromInt(d.u[5])) * 0.5 + 0.001) {
            addBlight(g, e, h, primary);
            d.u[5] -= 1;
        }
        const anchor = c.posOf(g, primary);
        if (d.f[3] > 0.15) {
            const nearby = c.effect.queryCircle(g, e, team, anchor, r_spread_radius, .{ .heroes_only = true, .exclude = primary });
            for (nearby.slice()) |other| {
                if (!hasSlotTether(g, e, other, 3)) {
                    spawnSpreadTether(g, e, team, primary, anchor, other, d.f[3], ra.dtype);
                }
            }
        }
        if (d.f[3] <= 0) {
            g.fields.clearSlot(g, e, 3);
            const spread = c.effect.queryCircle(g, e, team, anchor, r_spread_radius, .{ .heroes_only = true, .exclude = primary });
            for (spread.slice()) |other| {
                g.hit(.{ .src = e, .dst = other, .amount = d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
                _ = c.effect.applyCc(g, e, other, .root, r_root_dur, 0);
                for (0..3) |_| addBlight(g, e, h, other);
                g.emit(.{ .area = .{ .p = c.posOf(g, other), .dir = 0, .radius = 120, .a = ra, .src = e, .variant = 1 } });
            }
            d.u[3] = 0;
            d.ent[3] = .none;
            d.f[3] = 0;
            d.u[5] = 0;
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    tickBlight(g, e, h);
    tickEZone(g, e, h);
    tickUlt(g, e, h);
    const d = c.dyn(h);

    if (d.channel.active and d.channel.slot == 0) {
        const p = c.posOf(g, e);
        const dir = c.dirTo(p, d.channel.cursor);
        const dir_ang = dir.angle();
        if (g.w.get(e, .pos)) |pos| pos.face = dir_ang;
        const elapsed = d.channel.dur - d.channel.t;
        const charge = std.math.clamp(elapsed / q_charge_time, 0.0, 1.0);
        const range = q_min_range + (q_max_range - q_min_range) * charge;
        const qa = &data.hero(h.kind).abilities[0];
        const empowered = d.u[4] != 0 and d.f[7] > 0;
        g.fx(p, .{
            .kind = .telegraph_rect,
            .dur = c.dt * 0.95,
            .radius = range,
            .width = q_proj_width,
            .dir = dir_ang,
            .to = p.add(dir.mul(range)),
            .team = c.teamOf(g, e),
            .color = if (empowered) style.vfx_pal.blood else qa.color,
        });
    }

    if (h.cast.slot == 3 and h.cast.t > 0) {
        if ((d.u[7] & 0x80) == 0) {
            d.u[7] |= 0x80;
            const p = c.posOf(g, e);
            const dir = c.dirTo(p, h.cast.at);
            const ra = &data.hero(h.kind).abilities[3];
            g.fx(p, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = ra.range,
                .width = r_bolt_width,
                .dir = dir.angle(),
                .to = p.add(dir.mul(ra.range)),
                .team = c.teamOf(g, e),
                .color = ra.color,
            });
        }
    } else {
        d.u[7] &= 0x7f;
    }

    if (d.f[5] > 0) {
        d.f[5] = @max(0.0, d.f[5] - c.dt);
        if (d.f[5] <= 0) d.f[6] = 0;
    }
    if (d.f[7] > 0) {
        d.f[7] = @max(0.0, d.f[7] - c.dt);
        if (d.f[7] <= 0) d.u[4] = 0;
    }
    if (d.f[9] > 0) {
        d.f[9] = @max(0.0, d.f[9] - c.dt);
        if (d.f[9] <= 0) d.f[8] = 0;
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[5] > 0 and d.f[6] > 0) {
        s.as_pct += d.f[6];
        const bonus_as = @max(0.0, s.as_pct);
        s.ad += bonus_as * 20.0;
        s.ap += bonus_as * 30.0;
    }
    if (d.channel.active and d.channel.slot == 0) {
        s.ms *= 0.80;
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 0) {
        const r = c.rankIdx(h.rank[0], 5);
        return 50.0 + 5.0 * @as(f32, @floatFromInt(r));
    }
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 0) {
        h.kit.dyn.channel.cursor = p;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (!d.channel.active or d.channel.slot != 0) return false;
    if (slot == 0) {
        const elapsed = d.channel.dur - d.channel.t;
        const charge = std.math.clamp(elapsed / q_charge_time, 0.0, 1.0);
        d.channel = .{};
        fireQ(g, e, h, cursor, charge);
        return true;
    }
    if (slot == 1 and c.abilities.ready(h, 1)) {
        const st = g.w.get(e, .stats).?.*;
        const wa = &data.hero(h.kind).abilities[1];
        h.cd[1] = wa.cooldown(h.rank[1], st);
        h.cd_max[1] = h.cd[1];
        d.u[4] = 1;
        d.f[7] = w_active_dur;
        const p = c.posOf(g, e);
        const face = if (g.w.get(e, .pos)) |pos| pos.face else 0;
        g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = p, .dir = face, .a = wa } });
        return true;
    }
    return false;
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot == 0) fireQ(g, e, h, cursor, 1.0);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or tu.kind.structure()) return;
    const d = c.dyn(h);
    if (flags.basic) {
        if (h.rank[1] > 0) {
            const st = g.w.get(src, .stats).?;
            const w_idx = c.rankIdx(h.rank[1], 5);
            const on_hit = 7.0 + 7.0 * @as(f32, @floatFromInt(w_idx)) + 0.35 * st.ap;
            g.hit(.{ .src = src, .dst = dst, .amount = on_hit, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_phys });
            addBlight(g, src, h, dst);
        }
        return;
    }
    if (flags.ability) {
        popBlight(g, src, h, dst, tu);
        if (d.f[9] > 0 and d.f[8] > 0) {
            if (g.w.get(dst, .health)) |dhp| {
                const missing = @max(0.0, dhp.max - dhp.hp);
                var exec_dmg = missing * d.f[8];
                if (tu.kind != .hero) exec_dmg = @min(exec_dmg, 300.0);
                if (exec_dmg > 0) {
                    g.hit(.{ .src = src, .dst = dst, .amount = exec_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_phys });
                }
            }
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    if (victim_kind == .hero) return;
    const d = c.dyn(kh);
    const base_as = c.effect.levelLerp(kh.level, 0.10, 0.20);
    if (d.f[5] <= 0 or base_as >= d.f[6]) {
        d.f[6] = base_as;
    }
    d.f[5] = passive_dur;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    d.f[6] = 3.0 * c.effect.levelLerp(h.level, 0.10, 0.20);
    d.f[5] = passive_dur;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    switch (ctx.spell.origin_slot) {
        0 => c.startChannel(h, 0, q_max_hold, ctx.cursor, .none, true),
        1 => {
            d.u[4] = 1;
            d.f[7] = w_active_dur;
        },
        2 => {
            const rank = std.math.clamp(ctx.spell.rank, 1, 5);
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), a.range);
            const center = g.nav.snap(pos.add(c.dirTo(pos, ctx.cursor).mul(dist)));
            d.pt[3] = center;
            d.u[6] = rank | 0x80;
            d.stacks.timer = e_delay;
            g.fx(center, .{ .kind = .telegraph_ring, .dur = e_delay, .radius = a.radius, .team = team, .color = a.color });
        },
        3 => {
            const r_idx = c.rankIdx(ctx.spell.rank, 3);
            const dir = c.dirTo(pos, ctx.cursor);
            const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const start = pos.add(dir.mul(rad));
            const proj_e = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start,
                .dir = dir,
                .speed = r_bolt_speed,
                .range = a.range,
                .width = r_bolt_width,
                .dmg = 0,
                .dtype = a.dtype,
                .pierce = false,
                .no_collide = true,
                .ability = a,
                .color = a.color,
            });
            d.u[3] = 1;
            d.ent[3] = proj_e;
            d.u[7] = std.math.clamp(ctx.spell.rank, 1, 3);
            d.pt[1] = start;
            d.pt[2] = dir;
            d.f[3] = a.range;
            d.f[4] = 150.0 + 100.0 * @as(f32, @floatFromInt(r_idx)) + ctx.stats.ap;
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    const d = c.dynConst(h);
    if (d.channel.active and d.channel.slot == 0) {
        if (slot == 0 and d.channel.dur - d.channel.t >= 0.9) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            return true;
        }
        return false;
    }
    switch (slot) {
        0 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= q_max_range * 0.85 and ehp.hp < ehp.max * 0.75) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        2 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        3 => if (dist <= a.range * 0.85) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "varus kit" {
    if (@hasField(data.HeroKind, "varus")) {
        const g = try c.testDuel(@field(data.HeroKind, "varus"));
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        const ally_foe2 = g.heroes[1][1];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        while (g.w.get(ally_foe2, .hero).?.level < 18) g.giveXp(ally_foe2, 1000);
        g.teleport(foe, .{ .x = 6750, .y = 7000 });
        g.teleport(ally_foe2, .{ .x = 7000, .y = 7000 });
        g.tick();

        const hp0 = g.w.get(foe, .health).?.hp;
        const as0 = g.w.get(p, .stats).?.as_pct;

        // P Living Vengeance: killing a minion grants AS buff
        const creep = g.w.spawnWith(.{
            .pos = comp.Position{ .p = .{ .x = 6600, .y = 7000 }, .prev = .{ .x = 6600, .y = 7000 } },
            .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
            .health = comp.Health{ .hp = 10, .max = 500 },
            .stats = data.Stats{ .hp = 500 },
        });
        g.command(p, .{ .attack = creep });
        c.runSim(g, 0.5);
        try std.testing.expect(g.w.get(p, .stats).?.as_pct > as0);

        // W Blight stacks from basic attacks -> Q channel + recast pops Blight and pierces both targets
        g.command(p, .{ .attack = foe });
        c.runSim(g, 1.2);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
        var saw_blight_mark = false;
        for (g.w.get(foe, .buffs).?.list) |bx| {
            if (bx.kind == .stats and bx.src.eql(p) and bx.value >= 1.0) saw_blight_mark = true;
        }
        try std.testing.expect(saw_blight_mark);

        const hp_before_wq = g.w.get(foe, .health).?.hp;
        const hp2_before_wq = g.w.get(ally_foe2, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
        g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
        c.runSim(g, 1.3);
        var saw_q_telegraph = false;
        var fq_q = g.w.query(&.{ .fx });
        while (fq_q.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
            saw_q_telegraph = true;
        };
        try std.testing.expect(saw_q_telegraph);
        g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
        c.runSim(g, 0.6);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_wq);
        try std.testing.expect(g.w.get(ally_foe2, .health).?.hp < hp2_before_wq);

        // E Hail of Arrows: telegraph_ring during arrow rain delay, then physical damage + slow + grievous wounds + field slot 2
        const hp_before_e = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
        c.runSim(g, 0.35);
        var saw_e_telegraph = false;
        var fq_e = g.w.query(&.{ .fx });
        while (fq_e.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
            saw_e_telegraph = true;
        };
        try std.testing.expect(saw_e_telegraph);
        try std.testing.expect(g.w.get(foe, .health).?.hp >= hp_before_e);
        try std.testing.expect(!g.w.get(foe, .buffs).?.has(.grievous));
        c.runSim(g, 0.45);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e);
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.grievous));
        var saw_e_field = false;
        for (g.fields.list) |fld| {
            if (fld.kind == .ground_zone and fld.owner.eql(p) and fld.slot == 2) saw_e_field = true;
        }
        try std.testing.expect(saw_e_field);

        // R Chain of Corruption: telegraph_rect during windup, roots primary enemy hero 2.0s with telegraph_ring, spreads to nearby enemy hero
        const hp2_before_r = g.w.get(ally_foe2, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6750, .y = 7000 } } });
        c.runSim(g, 0.10);
        var saw_r_rect = false;
        var fq_r = g.w.query(&.{ .fx });
        while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
            saw_r_rect = true;
        };
        try std.testing.expect(saw_r_rect);
        c.runSim(g, 0.70);
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
        var saw_r_spread_ring = false;
        var fq_rs = g.w.query(&.{ .fx });
        while (fq_rs.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
            saw_r_spread_ring = true;
        };
        try std.testing.expect(saw_r_spread_ring);
        var saw_r_tether = false;
        for (g.fields.list) |fld| {
            if (fld.kind == .tether and fld.owner.eql(p) and fld.slot == 3 and fld.anchor_ent.eql(foe) and fld.target.eql(ally_foe2) and !fld.resolve_pull) {
                saw_r_tether = true;
            }
        }
        try std.testing.expect(saw_r_tether);
        c.runSim(g, 2.0);
        try std.testing.expect(g.w.get(ally_foe2, .health).?.hp < hp2_before_r);
        try std.testing.expect(!hasSlotTether(g, p, ally_foe2, 3));
    }
}

//! Ornn (奥恩) — kit definition, mechanics, AI combo, and tests.
const std = @import("std");
const c = @import("common.zig");
const style = @import("../../style.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const brittle_dur: f32 = 3.0;
const brittle_mark_val: f32 = 7.0;
const q_range: f32 = 750.0;
const q_pillar_delay: f32 = 1.125;
const q_pillar_dur: f32 = 4.0;
const q_pillar_radius: f32 = 90.0;

const w_range: f32 = 500.0;
const w_half_angle: f32 = 0.50;
const w_ticks: u8 = 5;
const w_tick_interval: f32 = 0.18;

const e_range: f32 = 800.0;
const e_speed: f32 = 1600.0;
const e_shockwave_radius: f32 = 350.0;

const r_spawn_dist: f32 = 1200.0;
const r1_speed: f32 = 950.0;
const r2_speed: f32 = 1400.0;
const r2_range: f32 = 1600.0;
const r_width: f32 = 180.0;

pub const def: c.data.HeroDef = .{
    .name = "奥恩",
    .title = "山隐之焰",
    .role = "坦克 / 战士",
    .lore = "弗雷尔卓德的熔铸半神独居火山深处，以炉火与重锤锻造足以撼动群山的器物。",
    .color = style.vfx_pal.ember,
    .passive = .{ "活体熔炉", "额外生命值、护甲与魔抗提升 10%（13 级后每打造一件大师之作再+4%）；可离线打造并在 13 级起升级传说装备；W 与 R 施加脆弱，普攻或定身引爆造成百分比最大生命魔法伤害并击飞。" },
    .base = .{
        .hp = 660,
        .mp = 340,
        .hp_regen = 9.0,
        .mp_regen = 8.0,
        .ad = 69,
        .armor = 33,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 175,
    },
    .per = .{
        .hp = 109,
        .mp = 65,
        .hp_regen = 0.9,
        .mp_regen = 0.6,
        .ad = 3.5,
        .armor = 5.2,
        .mr = 2.05,
        .as_pct = 0.02,
    },
    .projectile_speed = 0,
    .abilities = .{
        .{
            .name = "火山裂缝",
            .desc = "猛击地面制造向前延伸的裂缝造成物理伤害与 40% 减速，1.125 秒后在终点升起持续 4 秒的岩浆柱。",
            .kind = .special,
            .style = .zone_phys,
            .cd = 9,
            .cd_per = 0.5,
            .mana = 45,
            .dmg = 20,
            .dmg_per = 25,
            .ad = 1.10,
            .dtype = .physical,
            .range = q_range,
            .radius = 80,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "吹息",
            .desc = "不可阻挡地向前喷吐烈焰，造成最大生命百分比魔法伤害，最后一口附加 3 秒脆弱。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 45,
            .dmg = 80,
            .dmg_per = 50,
            .dtype = .magic,
            .range = w_range,
            .radius = w_half_angle,
            .windup = 0.10,
            .recover = 0.15,
        },
        .{
            .name = "灼热冲锋",
            .desc = "向前冲锋，撞击地形或岩浆柱时引发冲击波，造成物理伤害并击飞眩晕敌人 1.25 秒。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 14,
            .cd_per = 0.5,
            .mana = 35,
            .dmg = 80,
            .dmg_per = 45,
            .dtype = .physical,
            .range = e_range,
            .radius = e_shockwave_radius,
            .speed = e_speed,
            .windup = 0.35,
            .recover = 0.15,
        },
        .{
            .name = "熔铸之神呼唤",
            .desc = "召唤熔岩元素冲向自身造成魔法伤害、减速与脆弱；可再次施放头槌将其撞向新方向造成击飞眩晕与脆弱。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .dmg = 125,
            .dmg_per = 50,
            .ap = 0.20,
            .dtype = .magic,
            .range = 3000,
            .radius = r_width,
            .speed = r1_speed,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .sunfire_aegis, .steelcaps, .jaksho, .thornmail, .heartsteel, .unending_despair },
};

fn baseAtLevel(level: u8) struct { hp: f32, armor: f32, mr: f32 } {
    const lv_f: f32 = @floatFromInt(level -| 1);
    return .{
        .hp = def.base.hp + def.per.hp * lv_f,
        .armor = def.base.armor + def.per.armor * lv_f,
        .mr = def.base.mr + def.per.mr * lv_f,
    };
}

fn hasLegendaryItem(h: *const c.comp.Hero) bool {
    for (h.items) |it| {
        if (it != .none and c.data.item(it).tier == .legendary) return true;
    }
    return false;
}

fn brittlePct(level: u8) f32 {
    const lv_f: f32 = @floatFromInt(level -| 1);
    return 0.10 + 0.08 * (lv_f / 17.0);
}

fn applyBrittle(g: *Game, src: Entity, h: *c.comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    if (g.w.get(target, .buffs)) |tb| {
        var removed = false;
        for (&tb.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - brittle_mark_val) < 0.02) {
                bx.* = .{};
                removed = true;
            }
        }
        if (removed) tb.settle();
        tb.add(.{ .kind = .stats, .value = brittle_mark_val, .time = brittle_dur, .dur = brittle_dur, .stats = .{}, .src = src });
    }
    var slot: usize = 0;
    var min_t: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            d.f[i] = brittle_dur;
            return;
        }
        if (d.ent[i].isNone() or d.f[i] <= 0) {
            d.ent[i] = target;
            d.f[i] = brittle_dur;
            return;
        }
        if (d.f[i] < min_t) {
            min_t = d.f[i];
            slot = i;
        }
    }
    d.ent[slot] = target;
    d.f[slot] = brittle_dur;
}

fn hasBrittle(h: *const c.comp.Hero, target: Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| {
        if (d.ent[i].eql(target) and d.f[i] > 0) return true;
    }
    return false;
}

fn consumeBrittle(g: *Game, src: Entity, h: *c.comp.Hero, dst: Entity, knockup_dur: f32) bool {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.ent[i].eql(dst) and d.f[i] > 0) {
            d.ent[i] = .none;
            d.f[i] = 0;
            if (g.w.get(dst, .buffs)) |tb| {
                var removed = false;
                for (&tb.list) |*bx| {
                    if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - brittle_mark_val) < 0.02) {
                        bx.* = .{};
                        removed = true;
                    }
                }
                if (removed) tb.settle();
            }
            if (g.w.get(dst, .health)) |dhp| {
                const amt = brittlePct(h.level) * dhp.max;
                g.hit(.{ .src = src, .dst = dst, .amount = amt, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
            }
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 120.0, .a = &def.abilities[1], .src = src, .variant = 3 } });
            if (knockup_dur > 0) {
                _ = c.effect.applyCc(g, src, dst, .knockup, knockup_dur, 0);
            }
            return true;
        }
    }
    return false;
}

fn stepMasterwork(g: *Game, e: Entity, h: *c.comp.Hero) void {
    if (h.level < 13) return;
    const d = c.dyn(h);
    if ((d.perm_u & (1 << 5)) == 0 and hasLegendaryItem(h)) {
        d.perm_u |= (1 << 5);
        const cnt = ((d.perm_u >> 8) & 0xF) + 1;
        d.perm_u = (d.perm_u & 0x00FF) | (cnt << 8);
        g.fx(c.posOf(g, e), .{ .kind = .burst, .dur = 0.5, .radius = 140, .color = def.color });
    }
    if (h.level < 14) return;

    const max_allies: u16 = @min(@as(u16, 4), @as(u16, h.level - 13));
    const team = c.teamOf(g, e);
    const pos = c.posOf(g, e);
    var allied_done: u16 = 0;
    for (0..5) |slot| {
        if ((d.perm_u & (@as(u16, 1) << @intCast(slot))) != 0) allied_done += 1;
    }
    if (allied_done >= max_allies) return;

    for (g.heroes[team], 0..) |ally, slot| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const bit: u16 = @as(u16, 1) << @intCast(slot);
        if ((d.perm_u & bit) != 0) continue;
        if (c.posOf(g, ally).dist(pos) > 600.0) continue;
        const ah = g.w.get(ally, .hero) orelse continue;
        if (!hasLegendaryItem(ah)) continue;

        d.perm_u |= bit;
        const cnt = ((d.perm_u >> 8) & 0xF) + 1;
        d.perm_u = (d.perm_u & 0x00FF) | (cnt << 8);
        if (g.w.get(ally, .buffs)) |ab| {
            ab.add(.{
                .kind = .stats,
                .stats = .{ .hp = 200, .armor = 15, .mr = 15, .ad = 15, .ap = 25, .haste = 10 },
                .time = 600.0,
                .src = e,
            });
        }
        g.fx(c.posOf(g, ally), .{ .kind = .burst, .dur = 0.5, .radius = 140, .color = def.color });
        allied_done += 1;
        if (allied_done >= max_allies) break;
    }
}

fn stepQ(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) return;
    d.f[3] -= c.dt;
    if (d.f[3] <= 0) {
        d.u[0] = 0;
        if (g.fields.spawnTerrainWall(g, e, c.teamOf(g, e), d.pt[0], q_pillar_radius, q_pillar_dur)) |idx| {
            g.fields.list[idx].slot = 0;
        }
        g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = q_pillar_radius, .a = &def.abilities[0], .src = e, .variant = 0 } });
    }
}

fn stepW(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) return;

    const pos_comp = g.w.get(e, .pos) orelse {
        d.u[1] = 0;
        return;
    };
    const dir = Vec2.fromAngle(d.f[5]);
    pos_comp.face = d.f[5];
    const next_p = c.kits.clampPos(g, e, pos_comp.p.add(dir.mul(220.0 * c.dt)));
    if (g.nav.walkable(next_p)) pos_comp.p = next_p;
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
    if (g.w.get(e, .attack)) |at| at.windup = 0;

    d.f[4] -= c.dt;
    if (d.f[4] > 0) return;

    const rank = @max(@as(u8, 1), d.u[2] & 0x0F);
    const final_tick = d.u[1] == 1;
    d.u[1] -= 1;
    d.f[4] = w_tick_interval;

    const min_dmg = 80.0 + 50.0 * @as(f32, @floatFromInt(rank - 1));
    const pct = 0.12 + 0.01 * @as(f32, @floatFromInt(rank - 1));
    const targets = c.effect.queryCone(g, e, c.teamOf(g, e), pos_comp.p, d.f[5], w_range, w_half_angle, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const dhp = g.w.get(dst, .health) orelse continue;
        const tick_dmg = @max(min_dmg, dhp.max * pct) / @as(f32, @floatFromInt(w_ticks));
        g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        if (final_tick) applyBrittle(g, e, h, dst);
    }
    g.emit(.{ .area = .{ .p = pos_comp.p, .dir = d.f[5], .radius = w_range, .a = &def.abilities[1], .src = e, .variant = if (final_tick) 2 else 1 } });
}

fn eDamage(h: *const c.comp.Hero, st: c.data.Stats, rank: u8) f32 {
    const base = baseAtLevel(h.level);
    const b_armor = @max(0.0, st.armor - base.armor);
    const b_mr = @max(0.0, st.mr - base.mr);
    return (80.0 + 45.0 * @as(f32, @floatFromInt(rank -| 1))) + 0.40 * b_armor + 0.40 * b_mr;
}

fn triggerEShockwave(g: *Game, e: Entity, h: *c.comp.Hero, center: Vec2, rank: u8) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .terrain_wall and f.owner.eql(e) and f.p.dist(center) <= f.radius + 120.0) {
            if (f.nav_added) g.nav.circle(f.p, f.radius, false);
            f.* = .{};
        }
    }

    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const dmg = eDamage(h, st, rank);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), center, e_shockwave_radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
        const cc_dur: f32 = if (consumeBrittle(g, e, h, dst, 0)) 1.25 * 1.30 else 1.25;
        _ = c.effect.applyCc(g, e, dst, .knockup, cc_dur, 0);
        _ = c.effect.applyCc(g, e, dst, .stun, cc_dur, 0);
    }
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0.0;
    g.emit(.{ .area = .{ .p = center, .dir = face, .radius = e_shockwave_radius, .a = &def.abilities[2], .src = e } });
}

fn stepE(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[3] == 0) return;
    d.f[6] -= c.dt;
    const dash_done = if (g.w.get(e, .mover)) |m| m.dash_t <= 0 else true;
    if (d.f[6] <= 0 or dash_done) {
        const rank = @max(@as(u8, 1), d.u[4]);
        d.u[3] = 0;
        triggerEShockwave(g, e, h, d.pt[1], rank);
    }
}

fn findWallOnDash(g: *const Game, e: Entity, start: Vec2, dir: Vec2) ?Vec2 {
    var dist: f32 = 20.0;
    while (dist <= e_range) : (dist += 20.0) {
        const sample = start.add(dir.mul(dist));
        if (!g.nav.walkable(sample)) return sample;
        for (g.fields.list) |f| {
            if (f.kind == .terrain_wall and f.left > 0 and f.owner.eql(e) and sample.dist(f.p) <= f.radius + 35.0) {
                return sample;
            }
        }
    }
    return null;
}

fn heroSlotBit(g: *const Game, enemy_team: u8, ent: Entity) ?u8 {
    for (g.heroes[enemy_team], 0..) |he, i| {
        if (he.eql(ent)) return @as(u8, 1) << @intCast(i);
    }
    return null;
}

fn clearRamProj(g: *Game, d: *c.kits.DynState) void {
    if (!d.ent[3].isNone()) {
        g.w.kill(d.ent[3]);
        d.ent[3] = .none;
    }
}

fn launchR2(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, d.pt[3]);
    const launch_p = pos.add(dir.mul(45.0));
    d.u[5] = 2;
    d.u[6] = 0;
    d.u[7] &= 0xF0;
    d.f[7] = r2_range;
    d.f[8] = launch_p.x;
    d.f[9] = launch_p.y;
    d.f[10] = dir.angle();
    if (!d.ent[3].isNone()) {
        if (g.w.get(d.ent[3], .proj)) |pr| pr.vfx_variant = 1;
        if (g.w.get(d.ent[3], .pos)) |rp| {
            rp.p = launch_p;
            rp.prev = launch_p;
            rp.face = d.f[10];
        }
    }
    g.fx(pos, .{
        .kind = .telegraph_rect,
        .dur = r2_range / r2_speed,
        .radius = r2_range,
        .width = r_width,
        .dir = d.f[10],
        .to = pos.add(dir.mul(r2_range)),
        .team = c.teamOf(g, e),
        .color = style.vfx_pal.flame,
    });
    g.emit(.{ .area = .{ .p = launch_p, .dir = d.f[10], .radius = 180.0, .a = &def.abilities[3], .src = e, .variant = 2 } });
}

fn sweepRamHits(g: *Game, e: Entity, h: *c.comp.Hero, from: Vec2, to: Vec2, is_r2: bool) void {
    const d = c.dyn(h);
    const rank = @max(@as(u8, 1), d.u[7] >> 4);
    const team = c.teamOf(g, e);
    const enemy_team = 1 - team;
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |ur| {
        const u = ur.get(.unit);
        if (u.kind.structure() or !g.targetable(ur.e, team)) continue;
        if (c.kits.realmIsolated(g, e, ur.e)) continue;
        if (Vec2.segDist(ur.get(.pos).p, from, to) > r_width + u.radius) continue;

        if (u.kind == .hero) {
            if (heroSlotBit(g, enemy_team, ur.e)) |bit| {
                if ((d.u[6] & bit) != 0) continue;
                d.u[6] |= bit;
            }
        }

        if (!is_r2) {
            const dmg = (125.0 + 50.0 * @as(f32, @floatFromInt(rank - 1))) + 0.20 * st.ap;
            const slow = 0.40 + 0.10 * @as(f32, @floatFromInt(rank - 1));
            g.hit(.{ .src = e, .dst = ur.e, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
            _ = c.effect.applyCc(g, e, ur.e, .slow, 2.0, slow);
            applyBrittle(g, e, h, ur.e);
        } else {
            const dmg = (250.0 + 100.0 * @as(f32, @floatFromInt(rank - 1))) + 0.40 * st.ap;
            const cc_dur: f32 = if (consumeBrittle(g, e, h, ur.e, 0)) 1.30 else 1.00;
            g.hit(.{ .src = e, .dst = ur.e, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
            _ = c.effect.applyCc(g, e, ur.e, .knockup, cc_dur, 0);
            _ = c.effect.applyCc(g, e, ur.e, .stun, cc_dur, 0);
            applyBrittle(g, e, h, ur.e);
            if (u.kind == .hero) {
                g.emit(.{ .area = .{ .p = ur.get(.pos).p, .dir = d.f[10], .radius = r_width, .a = &def.abilities[3], .src = e, .variant = 0 } });
            }
        }
    }
}

fn stepR(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[5] == 0) {
        clearRamProj(g, d);
        return;
    }

    const pos = c.posOf(g, e);
    const old_p = Vec2.init(d.f[8], d.f[9]);

    if (d.u[5] == 1) {
        const to_ornn = pos.sub(old_p);
        const dir = if (to_ornn.len() > 1.0) to_ornn.norm() else Vec2.fromAngle(d.f[10]);
        const next_p = old_p.add(dir.mul(r1_speed * c.dt));
        d.f[8] = next_p.x;
        d.f[9] = next_p.y;
        d.f[10] = dir.angle();
        d.f[7] -= c.dt;
        if (!d.ent[3].isNone()) if (g.w.get(d.ent[3], .pos)) |rp| {
            rp.prev = old_p;
            rp.p = next_p;
            rp.face = d.f[10];
        };

        sweepRamHits(g, e, h, old_p, next_p, false);

        const armed = (d.u[7] & 0x0F) != 0;
        if (armed and next_p.dist(pos) <= 155.0) {
            launchR2(g, e, h);
        } else if (d.f[7] <= 0 or next_p.dist(pos) <= 80.0) {
            if (armed) launchR2(g, e, h) else {
                d.u[5] = 0;
                clearRamProj(g, d);
            }
        }
    } else if (d.u[5] == 2) {
        const dir = Vec2.fromAngle(d.f[10]);
        const step_dist = r2_speed * c.dt;
        const next_p = old_p.add(dir.mul(step_dist));
        d.f[8] = next_p.x;
        d.f[9] = next_p.y;
        d.f[7] -= step_dist;
        if (!d.ent[3].isNone()) if (g.w.get(d.ent[3], .pos)) |rp| {
            rp.prev = old_p;
            rp.p = next_p;
            rp.face = d.f[10];
        };

        sweepRamHits(g, e, h, old_p, next_p, true);
        if (d.f[7] <= 0) {
            d.u[5] = 0;
            clearRamProj(g, d);
        }
    }
}

fn stepWindupTelegraphs(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const active = h.cast.t > 0;
    const dir = c.dirTo(pos, h.cast.at);
    const ang = dir.angle();

    if (active and h.cast.slot == 0) {
        if ((d.u[2] & 0x80) == 0) {
            d.u[2] |= 0x80;
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_range,
                .width = 75.0,
                .dir = ang,
                .to = pos.add(dir.mul(q_range)),
                .team = team,
                .color = style.vfx_pal.ember,
            });
        }
    } else {
        d.u[2] &= ~@as(u8, 0x80);
    }

    if (active and h.cast.slot == 1) {
        if ((d.u[2] & 0x10) == 0) {
            d.u[2] |= 0x10;
            g.fx(pos, .{
                .kind = .telegraph_cone,
                .dur = h.cast.t + c.dt,
                .radius = w_range,
                .width = w_half_angle,
                .dir = ang,
                .team = team,
                .color = style.vfx_pal.ember,
            });
        }
    } else {
        d.u[2] &= ~@as(u8, 0x10);
    }

    if (active and h.cast.slot == 2) {
        if ((d.u[2] & 0x40) == 0) {
            d.u[2] |= 0x40;
            if (findWallOnDash(g, e, pos, dir)) |wall_p| {
                const dist = pos.dist(wall_p);
                const dash_dur = if (dist > 45.0) @max(0.05, (dist - 20.0) / e_speed) else 0.0;
                g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + dash_dur,
                    .radius = dist,
                    .width = 110.0,
                    .dir = ang,
                    .to = wall_p,
                    .team = team,
                    .color = style.vfx_pal.ember,
                });
                g.fx(wall_p, .{
                    .kind = .telegraph_ring,
                    .dur = h.cast.t + dash_dur,
                    .radius = e_shockwave_radius,
                    .team = team,
                    .color = style.vfx_pal.flame,
                });
            } else {
                g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + e_range / e_speed,
                    .radius = e_range,
                    .width = 110.0,
                    .dir = ang,
                    .to = pos.add(dir.mul(e_range)),
                    .team = team,
                    .color = style.vfx_pal.ember,
                });
            }
        }
    } else {
        d.u[2] &= ~@as(u8, 0x40);
    }

    if (active and h.cast.slot == 3) {
        if ((d.u[2] & 0x20) == 0) {
            d.u[2] |= 0x20;
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = 1.6,
                .radius = r_spawn_dist,
                .width = r_width,
                .dir = ang,
                .to = pos.add(dir.mul(r_spawn_dist)),
                .team = team,
                .color = style.vfx_pal.blood,
            });
        }
    } else {
        d.u[2] &= ~@as(u8, 0x20);
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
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
    stepWindupTelegraphs(g, e, h);
    stepMasterwork(g, e, h);
    stepQ(g, e, h);
    stepW(g, e, h);
    stepE(g, e, h);
    stepR(g, e, h);
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if ((d.perm_u & (1 << 5)) != 0) {
        s.hp += 250.0;
        s.armor += 15.0;
        s.mr += 15.0;
        s.haste += 15.0;
    }
    const base = baseAtLevel(h.level);
    const upgrades: f32 = @floatFromInt((d.perm_u >> 8) & 0xF);
    const mult = 0.10 + 0.04 * upgrades;
    s.hp += @max(0.0, s.hp - base.hp) * mult;
    s.armor += @max(0.0, s.armor - base.armor) * mult;
    s.mr += @max(0.0, s.mr - base.mr) * mult;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        1 => 45.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)),
        2 => 35.0 + 5.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)),
        else => def.abilities[if (slot < 4) slot else 0].mana,
    };
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    const at = g.w.get(e, .attack) orelse return false;
    if (at.target.isNone()) return false;
    return hasBrittle(h, at.target);
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (consumeBrittle(g, e, h, target, 0.50)) {
        c.effect.displaceUnit(g, target, c.posOf(g, e), 80.0);
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (slot == 3 and d.u[5] == 1 and (d.u[7] & 0x0F) == 0) {
        d.u[7] |= 1;
        d.pt[3] = cursor;
        const ram_p = Vec2.init(d.f[8], d.f[9]);
        _ = c.effect.dashUnit(g, e, .{ .cursor = ram_p, .range = 350.0, .speed = 1100.0, .wall_mode = .stop_at_wall });
        if (ram_p.dist(c.posOf(g, e)) <= 155.0) {
            launchR2(g, e, h);
        }
        return true;
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const rank = ctx.spell.rank;
    const pos = c.posOf(g, e);
    const d = c.dyn(h);
    const dir = c.dirTo(pos, ctx.cursor);

    switch (ctx.spell.origin_slot) {
        0 => {
            var line_len = q_range;
            const hits = c.effect.queryRect(g, e, c.teamOf(g, e), pos, dir.angle(), q_range, 75.0, .{});
            for (hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                const u = g.w.get(dst, .unit) orelse continue;
                if (u.kind == .hero) {
                    const along = c.posOf(g, dst).sub(pos).dot(dir);
                    if (along > 0) line_len = @min(line_len, @min(q_range, along + 110.0));
                }
            }
            _ = c.rectHit(g, e, pos, dir.angle(), line_len, 75.0, &def.abilities[0], ctx.dmg, .{ .kind = .slow, .dur = 2.0, .amt = 0.40 });
            d.u[0] = 1;
            d.f[3] = q_pillar_delay;
            d.pt[0] = g.nav.snap(pos.add(dir.mul(line_len)));
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = line_len, .a = &def.abilities[0], .src = e, .variant = 1 } });
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = dir.angle(), .radius = q_pillar_radius, .a = &def.abilities[0], .src = e, .variant = 2 } });
            g.fx(d.pt[0], .{ .kind = .telegraph_ring, .dur = q_pillar_delay, .radius = q_pillar_radius, .team = c.teamOf(g, e), .color = style.vfx_pal.flame });
        },
        1 => {
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .unstoppable, .time = 0.75 });
            }
            d.u[1] = w_ticks;
            d.u[2] = (d.u[2] & 0xF0) | (rank & 0x0F);
            d.f[4] = 0;
            d.f[5] = dir.angle();
            stepW(g, e, h);
        },
        2 => {
            const dmg = eDamage(h, ctx.stats, rank);
            if (findWallOnDash(g, e, pos, dir)) |wall_p| {
                const dist = pos.dist(wall_p);
                if (dist > 45.0) {
                    _ = c.dashHit(g, e, wall_p, dist - 20.0, e_speed, 110.0, &def.abilities[2], dmg, .{}, .stop_at_wall);
                    d.u[3] = 1;
                    d.u[4] = rank;
                    d.f[6] = @max(0.05, (dist - 20.0) / e_speed);
                    d.pt[1] = wall_p;
                } else {
                    triggerEShockwave(g, e, h, wall_p, rank);
                }
            } else {
                _ = c.dashHit(g, e, ctx.cursor, e_range, e_speed, 110.0, &def.abilities[2], dmg, .{}, .stop_at_wall);
            }
        },
        3 => {
            const ram_start = pos.add(dir.mul(r_spawn_dist));
            const r1_dir = pos.sub(ram_start).norm();
            d.u[5] = 1;
            d.u[6] = 0;
            d.u[7] = rank << 4;
            d.f[7] = 1.8;
            d.f[8] = ram_start.x;
            d.f[9] = ram_start.y;
            d.f[10] = r1_dir.angle();
            d.pt[2] = pos;
            d.pt[3] = ctx.cursor;
            clearRamProj(g, d);
            d.ent[3] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = c.teamOf(g, e),
                .start = ram_start,
                .dir = r1_dir,
                .speed = 0,
                .range = 9999,
                .width = r_width,
                .dmg = 0,
                .ability = &def.abilities[3],
                .color = style.vfx_pal.flame,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .vfx_slot = 3,
                .vfx_variant = 0,
            });
            g.emit(.{ .area = .{ .p = ram_start, .dir = d.f[10], .radius = r_width, .a = &def.abilities[3], .src = e, .variant = 1 } });
        },
        else => {},
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const d = c.dynConst(ctx.h);
    const my_hp = g.w.get(e, .health) orelse return false;

    if (ctx.slot == 3 and d.u[5] == 1 and (d.u[7] & 0x0F) == 0) {
        const ram_p = Vec2.init(d.f[8], d.f[9]);
        if (ram_p.dist(p) <= 500.0) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.2)) } });
            return true;
        }
        return false;
    }

    switch (ctx.slot) {
        3 => if (d.u[5] == 0 and dist >= 220.0 and dist <= 1300.0 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        0 => if (dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        1 => if (dist <= w_range * 0.88) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.1)) } });
            return true;
        },
        2 => if (dist <= e_range * 0.9) {
            var aim_at = tp;
            for (g.fields.list) |f| {
                if (f.kind == .terrain_wall and f.left > 0 and f.owner.eql(e) and f.p.dist(tp) <= e_shockwave_radius) {
                    aim_at = f.p;
                    break;
                }
            }
            if (findWallOnDash(g, e, p, c.dirTo(p, aim_at)) != null) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = aim_at } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "ornn passive living forge amplifies bonus tank stats and upgrades legendary" {
    const g = try c.testDuel(.ornn);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;
    c.runSim(g, 0.05);
    const base_st = g.w.get(p, .stats).?.*;

    g.giveGold(p, 5000, null);
    g.command(p, .{ .buy = .sunfire_aegis });
    c.runSim(g, 0.15);

    const st = g.w.get(p, .stats).?.*;
    // Sunfire (+450 HP, +50 Armor) + Masterwork (+250 HP, +15 Armor) + 14% Living Forge bonus.
    try std.testing.expect(st.hp > base_st.hp + 450.0 + 250.0 + 50.0);
    try std.testing.expect(st.armor > base_st.armor + 50.0 + 15.0 + 5.0);
    try std.testing.expect(st.mr > base_st.mr + 15.0);
    _ = h;
}

fn hasFxKind(g: *Game, kind: c.comp.FxKind) bool {
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == kind) return true;
    }
    return false;
}

fn hasBrittleBuff(foe_buffs: *const c.comp.Buffs, src: Entity) bool {
    for (foe_buffs.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - brittle_mark_val) < 0.02) return true;
    }
    return false;
}

test "ornn Q spawns slot 0 pillar with telegraphs and E collides to shockwave knockup" {
    const g = try c.testDuel(.ornn);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expect(hasFxKind(g, .telegraph_rect));
    c.runSim(g, 0.30);
    try std.testing.expect(hasFxKind(g, .telegraph_ring));
    c.runSim(g, 1.15);
    try std.testing.expect(fhp.hp < hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    var has_q_pillar = false;
    for (g.fields.list) |f| {
        if (f.kind == .terrain_wall and f.owner.eql(p) and f.slot == 0 and f.left > 0) has_q_pillar = true;
    }
    try std.testing.expect(has_q_pillar);

    const hp_before_e = fhp.hp;
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expect(hasFxKind(g, .telegraph_ring));
    c.runSim(g, 0.75);

    try std.testing.expect(fhp.hp < hp_before_e);
    const fb = g.w.get(foe, .buffs).?;
    try std.testing.expect(fb.has(.knockup) or fb.has(.stun));
}

test "ornn W applies brittle mark and basic attack shatters brittle" {
    const g = try c.testDuel(.ornn);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.04);
    try std.testing.expect(hasFxKind(g, .telegraph_cone));
    c.runSim(g, 0.86);
    try std.testing.expect(fhp.hp < hp0);
    try std.testing.expect(hasBrittle(h, foe));
    try std.testing.expect(hasBrittleBuff(g.w.get(foe, .buffs).?, p));

    const hp_before_aa = fhp.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.9);
    g.command(p, .{ .stop = {} });

    // Brittle shatter deals 18% max HP magic damage + knockup.
    try std.testing.expect(!hasBrittle(h, foe));
    try std.testing.expect(!hasBrittleBuff(g.w.get(foe, .buffs).?, p));
    try std.testing.expect(fhp.hp < hp_before_aa - 150.0);
}

test "ornn R1 slows with lane telegraph and R2 recast knocks up enemy" {
    const g = try c.testDuel(.ornn);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expect(hasFxKind(g, .telegraph_rect));
    c.runSim(g, 0.95);
    try std.testing.expect(fhp.hp < hp0);
    try std.testing.expect(!c.dynConst(h).ent[3].isNone());

    const hp_before_r2 = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 1.3);

    try std.testing.expect(fhp.hp < hp_before_r2 - 200.0);
    const fb = g.w.get(foe, .buffs).?;
    try std.testing.expect(fb.has(.knockup) or fb.has(.stun));
    try std.testing.expect(c.dynConst(h).ent[3].isNone());
}

//! Rammus — The Armordillo: tank/engage melee fighter with armor-to-AD scaling, rolling knockup, reflect curl, taunt, and leaping slam.
const c = @import("common.zig");
const style = @import("../../style.zig");

const u_q_active: usize = 0;
const u_q_ramp: usize = 1;
const u_w_active: usize = 2;
const u_r_leaping: usize = 3;
const u_r_rank: usize = 4;
const u_r_aftershocks: usize = 5;

const f_r_aftershock_t: usize = 0;
const pt_r_land: usize = 0;
const pt_q_chase: usize = 1;
const ent_q_chase: usize = 0;

const q_buff_tag: f32 = 702.0;
const w_buff_tag: f32 = 701.0;

const q_dur: f32 = 6.0;
const w_dur: f32 = 6.0;
const q_hit_radius: f32 = 100.0;
const q_ramp_ticks: u8 = 45;
const r_impact_radius: f32 = 325.0;
const r_center_radius: f32 = 130.0;
const r_leap_speed: f32 = 1200.0;
const r_leap_arc_h: f32 = 3.8;
const r_zone_dur: f32 = 3.5;
const r_aftershock_interval: f32 = 1.0;
const r_aftershock_count: u8 = 3;

const q_max_ms = [5]f32{ 230, 260, 290, 320, 350 };
const q_slow_pct = [5]f32{ 0.40, 0.50, 0.60, 0.70, 0.80 };
const w_armor_flat = [5]f32{ 27, 32, 37, 42, 47 };
const w_mr_flat = [5]f32{ 20, 25, 30, 35, 40 };
const w_res_pct = [5]f32{ 0.30, 0.375, 0.45, 0.525, 0.60 };
const e_taunt_dur = [5]f32{ 1.2, 1.4, 1.6, 1.8, 2.0 };
const r_slow_pct = [3]f32{ 0.30, 0.40, 0.50 };

pub const def: c.data.HeroDef = .{
    .name = "拉莫斯",
    .title = "披甲龙龟",
    .role = "坦克 · 辅助",
    .lore = "披坚执锐的沙漠甲兽，翻滚碾压战阵并以尖刺外壳反制来犯之敌。",
    .passive = .{ "尖刺外壳", "获得相当于 15% 护甲与 15% 魔抗的额外攻击力。" },
    .base = .{
        .hp = 640,
        .mp = 310,
        .hp_regen = 8.0,
        .mp_regen = 7.0,
        .ad = 55,
        .armor = 40,
        .mr = 32,
        .attack_speed = 0.656,
        .ms = 335,
        .range = 140,
    },
    .per = .{
        .hp = 105,
        .mp = 45,
        .hp_regen = 0.6,
        .mp_regen = 0.5,
        .ad = 3.5,
        .armor = 5.2,
        .mr = 2.05,
        .as_pct = 0.022,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .steelcaps, .thornmail, .sunfire_aegis, .jaksho, .unending_despair, .spirit_visage },
    .abilities = .{
        .{
            .name = "动力球",
            .desc = "缩成滚动甲球加速冲锋，撞击敌人造成 80/120/160/200/240(+100%法强)魔法伤害、0.4秒击飞与 40-80% 减速。",
            .kind = .special,
            .style = .buff_haste,
            .color = style.vfx_pal.sand,
            .cd = 12,
            .cd_per = 1.5,
            .mana = 60,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 1.0,
            .dtype = .magic,
            .range = 250,
            .radius = 250,
            .windup = 0.10,
            .recover = 0.05,
            .cc = .knockup,
            .cc_dur = 0.4,
            .cc_amt = 1.0,
        },
        .{
            .name = "防御姿态",
            .desc = "进入防御姿态 6 秒，获 27-47(+30-60%护甲)护甲与 20-40(+30-60%魔抗)魔抗，受击反弹 15(+10%护甲+10%魔抗)魔法伤害。",
            .kind = .special,
            .style = .buff_shield,
            .color = style.vfx_pal.ember,
            .cd = 7,
            .mana = 40,
            .windup = 0.08,
            .recover = 0.05,
            .buff_dur = w_dur,
        },
        .{
            .name = "狂乱嘲讽",
            .desc = "嘲讽目标 1.2/1.4/1.6/1.8/2 秒强迫其攻击自己；对野怪造成 80/100/120/140/160(+70%法强)魔法伤害。",
            .kind = .special,
            .style = .ult_control,
            .color = style.vfx_pal.blood,
            .cd = 12,
            .mana = 50,
            .dmg = 80,
            .dmg_per = 20,
            .ap = 0.70,
            .dtype = .magic,
            .range = 325,
            .radius = 325,
            .windup = 0.12,
            .recover = 0.08,
            .cc = .taunt,
            .cc_dur = 1.2,
            .cc_amt = 1.0,
        },
        .{
            .name = "冲天一击",
            .desc = "跃向目标区域落地重击，造成 150/250/350(+60%法强)魔法伤害并减速 30/40/50% 持续 1.5 秒。",
            .kind = .special,
            .style = .ult_burst,
            .color = style.vfx_pal.flame,
            .cd = 120,
            .cd_per = 15,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.60,
            .dtype = .magic,
            .range = 800,
            .radius = r_impact_radius,
            .speed = r_leap_speed,
            .windup = 0.15,
            .recover = 0.10,
            .cc = .slow,
            .cc_dur = 1.5,
            .cc_amt = 0.30,
        },
    },
};

fn hasMarker(b: *const c.comp.Buffs, tag: f32) bool {
    for (b.list) |x| {
        if (x.kind == .stats and x.value == tag and x.time > 0) return true;
    }
    return false;
}

fn addMarker(b: *c.comp.Buffs, tag: f32, dur: f32) void {
    removeMarker(b, tag);
    b.add(.{ .kind = .stats, .value = tag, .time = dur });
}

fn removeMarker(b: *c.comp.Buffs, tag: f32) void {
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.value == tag) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn cancelQ(h: *c.comp.Hero, b: ?*c.comp.Buffs) void {
    h.kit.dyn.u[u_q_active] = 0;
    h.kit.dyn.u[u_q_ramp] = 0;
    h.kit.dyn.ent[ent_q_chase] = .none;
    h.kit.dyn.pt[pt_q_chase] = .{};
    if (b) |buffs| removeMarker(buffs, q_buff_tag);
}

fn cancelW(h: *c.comp.Hero, b: ?*c.comp.Buffs) void {
    h.kit.dyn.u[u_w_active] = 0;
    if (b) |buffs| removeMarker(buffs, w_buff_tag);
}

fn findTauntTarget(g: *c.Game, src: c.Entity, cursor: c.Vec2) c.Entity {
    const my_pos = c.posOf(g, src);
    const my_team = c.teamOf(g, src);
    var best_hero: c.Entity = .none;
    var best_hero_dist: f32 = 1e9;
    var best_other: c.Entity = .none;
    var best_other_dist: f32 = 1e9;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) - u.radius > 325.0) continue;
        const d = p.dist(cursor);
        if (u.kind == .hero) {
            if (d < best_hero_dist) {
                best_hero_dist = d;
                best_hero = r.e;
            }
        } else if (d < best_other_dist) {
            best_other_dist = d;
            best_other = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_other;
}

fn detonatePowerball(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *const c.data.Stats, pos: c.Vec2) void {
    const chase_tgt = h.kit.dyn.ent[ent_q_chase];
    cancelQ(h, g.w.get(e, .buffs));
    if (!chase_tgt.isNone() and g.aliveUnit(chase_tgt) != null) {
        if (g.w.get(e, .order)) |ord| ord.* = .{ .kind = .attack, .target = chase_tgt };
    }
    const idx = c.rankIdx(h.rank[0], 5);
    const a = &def.abilities[0];
    const dmg = a.damage(h.rank[0], st.*);
    const my_team = c.teamOf(g, e);
    const targets = c.effect.queryCircle(g, e, my_team, pos, a.radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.effect.applyCc(g, e, dst, .knockup, 0.4, 1.0);
        _ = c.effect.applyCc(g, e, dst, .slow, 1.0, q_slow_pct[idx]);
    }
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = a.radius, .a = a, .src = e } });
}

fn resolveSlam(g: *c.Game, e: c.Entity, h: *c.comp.Hero, rank: u8, st: *const c.data.Stats, pos: c.Vec2, q_combo: bool) void {
    const idx = c.rankIdx(rank, 3);
    const a = &def.abilities[3];
    const dmg = a.damage(rank, st.*);
    _ = c.circleHit(g, e, pos, r_impact_radius, a, dmg, .{ .kind = .slow, .dur = 1.5, .amt = r_slow_pct[idx] }, .{});
    if (q_combo) {
        const qa = &def.abilities[0];
        const q_dmg = qa.damage(h.rank[0], st.*);
        const q_idx = c.rankIdx(h.rank[0], 5);
        _ = c.circleHit(g, e, pos, r_center_radius, qa, q_dmg, .{ .kind = .knockup, .dur = 0.4, .amt = 1.0 }, .{});
        _ = c.circleHit(g, e, pos, r_center_radius, qa, 0, .{ .kind = .slow, .dur = 1.0, .amt = q_slow_pct[q_idx] }, .{});
    }
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = r_impact_radius, .a = a, .src = e, .variant = 0 } });
    if (q_combo) {
        g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = r_center_radius, .a = &def.abilities[0], .src = e } });
    }
    g.fields.clearSlot(g, e, 3);
    if (g.fields.spawnGroundZone(e, c.teamOf(g, e), pos, r_impact_radius, r_zone_dur, 0, 0, .magic)) |fi| {
        g.fields.list[fi].slot = 3;
    }
    h.kit.dyn.u[u_r_aftershocks] = r_aftershock_count;
    h.kit.dyn.f[f_r_aftershock_t] = r_aftershock_interval;
    h.kit.dyn.pt[pt_r_land] = pos;
}

/// Applies Defensive Ball Curl bonus resistances and Spiked Shell armor/MR-to-AD passive.
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.kit.dyn.u[u_q_active] == 1) {
        const idx = c.rankIdx(h.rank[0], 5);
        const ramp = @as(f32, @floatFromInt(@min(h.kit.dyn.u[u_q_ramp], q_ramp_ticks))) / @as(f32, @floatFromInt(q_ramp_ticks));
        s.ms += 100.0 + (q_max_ms[idx] - 100.0) * ramp;
    }
    if (h.kit.dyn.u[u_w_active] == 1) {
        const idx = c.rankIdx(h.rank[1], 5);
        s.armor += w_armor_flat[idx] + s.armor * w_res_pct[idx];
        s.mr += w_mr_flat[idx] + s.mr * w_res_pct[idx];
    }
    s.ad += 0.15 * s.armor + 0.15 * s.mr;
}

/// Restricts Frenzying Taunt (E) to casts with a valid enemy target within 325 units.
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    _ = h;
    if (slot == 2) {
        return !findTauntTarget(g, e, cursor orelse c.posOf(g, e)).isNone();
    }
    return true;
}

/// Executes Q/W/E/R active effects after windup completes.
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const b = g.w.get(e, .buffs);
    switch (ctx.slot) {
        0 => {
            cancelW(h, b);
            h.kit.dyn.u[u_q_active] = 1;
            h.kit.dyn.u[u_q_ramp] = 0;
            if (b) |buffs| addMarker(buffs, q_buff_tag, q_dur);
        },
        1 => {
            cancelQ(h, b);
            h.kit.dyn.u[u_w_active] = 1;
            if (b) |buffs| addMarker(buffs, w_buff_tag, w_dur);
        },
        2 => {
            const tgt = findTauntTarget(g, e, ctx.cursor);
            if (tgt.isNone()) return;
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const dur = e_taunt_dur[idx];
            if (c.effect.applyCc(g, e, tgt, .taunt, dur, 1.0)) {
                if (g.w.get(tgt, .order)) |ord| ord.* = .{ .kind = .attack, .target = e };
            }
            if (g.w.get(tgt, .unit)) |tu| {
                if (tu.kind.wild() and ctx.dmg > 0) {
                    g.hit(.{ .src = e, .dst = tgt, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                }
            }
            const tpos = c.posOf(g, tgt);
            g.emit(.{ .area = .{ .p = tpos, .dir = tpos.sub(c.posOf(g, e)).angle(), .radius = 140.0, .a = ctx.spell.def, .src = e } });
        },
        3 => {
            const was_q = h.kit.dyn.u[u_q_active] == 1;
            cancelQ(h, b);
            h.kit.dyn.u[u_r_rank] = ctx.spell.rank;
            if (b) |buffs| buffs.add(.{ .kind = .unstoppable, .value = 1.0, .time = 0.8 });
            const start_pos = c.posOf(g, e);
            if (c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = 800,
                .speed = r_leap_speed,
                .slot = 3,
                .wall_mode = .cross_if_landable,
                .arc_h = r_leap_arc_h,
            })) {
                h.kit.dyn.u[u_r_leaping] = if (was_q) 2 else 1;
                if (g.w.get(e, .mover)) |mv| {
                    const land_pos = start_pos.add(mv.dash_vel.mul(mv.dash_dur));
                    g.fx(land_pos, .{
                        .kind = .telegraph_ring,
                        .dur = mv.dash_dur,
                        .radius = r_impact_radius,
                        .inner = r_center_radius,
                        .team = c.teamOf(g, e),
                        .color = ctx.spell.def.color,
                    });
                }
            } else {
                if (b) |buffs| buffs.remove(.unstoppable);
                resolveSlam(g, e, h, ctx.spell.rank, &ctx.stats, start_pos, was_q);
            }
        },
        else => {},
    }
}

/// Reflects magic damage back to physical attackers while Defensive Ball Curl (W) is active.
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = max_hp;
    if (dealt <= 0 or h.kit.dyn.u[u_w_active] == 0) return;
    if (dtype != .physical) return;
    const hp = g.w.get(e, .health) orelse return;
    const attacker = hp.last_src;
    if (attacker.isNone() or attacker.eql(e)) return;
    const au = g.aliveUnit(attacker) orelse return;
    if (au.kind.structure() or au.team == c.teamOf(g, e)) return;
    const st = g.w.get(e, .stats) orelse return;
    const reflect_dmg = 15.0 + 0.10 * st.armor + 0.10 * st.mr;
    g.hit(.{
        .src = e,
        .dst = attacker,
        .amount = reflect_dmg,
        .dtype = .magic,
        .flags = .{ .proc = true },
        .style = def.abilities[1].style,
    });
}

/// Advances Powerball collision/ramp, Defensive Ball Curl expiry, and Soaring Slam landing/aftershocks.
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (g.aliveUnit(e) == null) {
        h.kit.dyn.u[u_q_active] = 0;
        h.kit.dyn.u[u_q_ramp] = 0;
        h.kit.dyn.ent[ent_q_chase] = .none;
        h.kit.dyn.pt[pt_q_chase] = .{};
        h.kit.dyn.u[u_w_active] = 0;
        h.kit.dyn.u[u_r_leaping] = 0;
        h.kit.dyn.u[u_r_aftershocks] = 0;
        h.kit.dyn.f[f_r_aftershock_t] = 0;
        return;
    }
    const b = g.w.get(e, .buffs);
    const pos = c.posOf(g, e);
    const st = g.w.get(e, .stats) orelse return;

    if (h.kit.dyn.u[u_w_active] == 1) {
        if (b == null or !hasMarker(b.?, w_buff_tag)) {
            h.kit.dyn.u[u_w_active] = 0;
        }
    }

    if (h.kit.dyn.u[u_q_active] == 1) {
        const interrupted = if (b) |buffs|
            buffs.has(.stun) or buffs.has(.knockup) or buffs.has(.silence) or buffs.has(.suppress) or buffs.has(.polymorph)
        else
            false;
        if (interrupted or b == null or !hasMarker(b.?, q_buff_tag)) {
            cancelQ(h, b);
        } else {
            if (h.kit.dyn.u[u_q_ramp] < q_ramp_ticks) h.kit.dyn.u[u_q_ramp] += 1;
            if (g.w.get(e, .order)) |ord| {
                if (ord.kind == .attack and !ord.target.isNone() and g.aliveUnit(ord.target) != null) {
                    if (g.w.get(e, .attack)) |at| at.windup = 0;
                    const tp = c.posOf(g, ord.target);
                    h.kit.dyn.ent[ent_q_chase] = ord.target;
                    h.kit.dyn.pt[pt_q_chase] = tp;
                    ord.* = .{ .kind = .move, .point = tp };
                } else if (ord.kind == .move and !h.kit.dyn.ent[ent_q_chase].isNone()) {
                    const tgt = h.kit.dyn.ent[ent_q_chase];
                    if (ord.point.dist(h.kit.dyn.pt[pt_q_chase]) < 1.0 and g.aliveUnit(tgt) != null) {
                        const tp = c.posOf(g, tgt);
                        h.kit.dyn.pt[pt_q_chase] = tp;
                        ord.point = tp;
                    } else {
                        h.kit.dyn.ent[ent_q_chase] = .none;
                        h.kit.dyn.pt[pt_q_chase] = .{};
                    }
                } else {
                    h.kit.dyn.ent[ent_q_chase] = .none;
                    h.kit.dyn.pt[pt_q_chase] = .{};
                }
            }
            const hit = c.nearestEnemy(g, e, pos, q_hit_radius);
            if (!hit.isNone()) {
                detonatePowerball(g, e, h, st, pos);
            }
        }
    }

    if (h.kit.dyn.u[u_r_leaping] >= 1) {
        const m = g.w.get(e, .mover) orelse {
            h.kit.dyn.u[u_r_leaping] = 0;
            return;
        };
        if (m.dash_t <= 0) {
            const was_q = h.kit.dyn.u[u_r_leaping] == 2;
            h.kit.dyn.u[u_r_leaping] = 0;
            if (b) |buffs| buffs.remove(.unstoppable);
            resolveSlam(g, e, h, @max(1, h.kit.dyn.u[u_r_rank]), st, pos, was_q);
        }
    }

    if (h.kit.dyn.u[u_r_aftershocks] > 0) {
        h.kit.dyn.f[f_r_aftershock_t] -= c.dt;
        if (h.kit.dyn.f[f_r_aftershock_t] <= 0) {
            h.kit.dyn.u[u_r_aftershocks] -= 1;
            h.kit.dyn.f[f_r_aftershock_t] = if (h.kit.dyn.u[u_r_aftershocks] > 0) r_aftershock_interval else 0;
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{ .p = h.kit.dyn.pt[pt_r_land], .dir = face, .radius = r_impact_radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
        }
    }
}

/// Bot combo: Q engage -> R slam / E taunt -> W curl once in close range.
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const tp = ctx.tp;
    const dist = ctx.dist;
    switch (ctx.slot) {
        0 => {
            if (h.kit.dyn.u[u_q_active] == 0 and dist > 150 and dist <= 950) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.2)) } });
                return true;
            }
            return false;
        },
        3 => {
            if (dist > 220 and dist <= 800 and (ctx.ehp.hp < ctx.ehp.max * 0.9 or dist > 380)) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(ctx.vel.mul(0.2)) } });
                return true;
            }
            return false;
        },
        2 => {
            if (dist <= 325 and h.kit.dyn.u[u_q_active] == 0) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            }
            return false;
        },
        1 => {
            if (dist <= 260 and h.kit.dyn.u[u_q_active] == 0 and h.kit.dyn.u[u_w_active] == 0) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
                return true;
            }
            return false;
        },
        else => return false,
    }
}

test "rammus passive spiked shell and W defensive curl scale armor, mr, ad, and reflect" {
    const std = c.std;
    const g = try c.testDuel(.rammus);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    g.w.get(foe, .hero).?.mp = g.w.get(foe, .stats).?.mp;

    const base_st = g.w.get(p, .stats).?.*;
    // Passive: 15% armor + 15% mr added to AD
    try std.testing.expect(base_st.ad > def.base.ad + def.per.ad * 17.0 + 10.0);

    // Cast W (Defensive Ball Curl)
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.25);

    const w_st = g.w.get(p, .stats).?.*;
    try std.testing.expect(w_st.armor > base_st.armor + 60.0);
    try std.testing.expect(w_st.mr > base_st.mr + 45.0);
    try std.testing.expect(w_st.ad > base_st.ad + 15.0);

    // Position foe in melee range and make foe basic attack Rammus to verify W reflection
    g.teleport(foe, .{ .x = 6500, .y = 7000 });
    g.tick();
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(foe, .{ .attack = p });
    c.runSim(g, 0.9);
    g.command(foe, .{ .stop = {} });
    g.command(p, .{ .stop = {} });
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
}

test "rammus Q powerball knockup/slow, E taunt, and R soaring slam" {
    const std = c.std;
    const g = try c.testDuel(.rammus);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    g.w.get(foe, .hero).?.mp = g.w.get(foe, .stats).?.mp;

    // Place static creep dummy without .mover (outside Q 250-radius initial aura) and foe nearby
    const creep = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6780, .y = 7000 }, .prev = .{ .x = 6780, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .wolf_big, .team = 2, .radius = 70 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000, .armor = 0, .mr = 0 },
        .buffs = c.comp.Buffs{},
    });
    g.teleport(foe, .{ .x = 7500, .y = 7000 });
    g.tick();

    // Cast Q and roll into static creep
    const pre_ms = g.w.get(p, .stats).?.ms;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6780, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(p, .stats).?.ms > pre_ms + 50.0);

    const creep_hp_before = g.w.get(creep, .health).?.hp;
    g.command(p, .{ .move = .{ .x = 6780, .y = 7000 } });
    c.runSim(g, 0.8);
    g.command(p, .{ .stop = {} });
    try std.testing.expect(g.w.get(creep, .health).?.hp < creep_hp_before);
    try std.testing.expect(g.w.get(creep, .buffs).?.has(.slow));

    // Cast E on static creep (wild monster takes bonus E damage + taunt)
    const creep_hp_e = g.w.get(creep, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, creep) } });
    c.runSim(g, 0.30);
    try std.testing.expect(g.w.get(creep, .buffs).?.has(.taunt));
    try std.testing.expect(g.w.get(creep, .health).?.hp < creep_hp_e);

    // Cast R (Soaring Slam) onto distant lvl-18 foe and verify landing telegraph_ring
    const foe_hp_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 3.0);
    var fq_r = g.w.query(&.{.fx});
    var saw_r_telegraph = false;
    while (fq_r.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_ring and fx.radius == r_impact_radius and fx.inner == r_center_radius) saw_r_telegraph = true;
    }
    try std.testing.expect(saw_r_telegraph);
    c.runSim(g, 0.70);
    g.command(p, .{ .stop = {} });
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    const has_r_zone = for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 3 and f.left > 0) break true;
    } else false;
    try std.testing.expect(has_r_zone);
    try std.testing.expectEqual(@as(u8, r_aftershock_count), g.w.get(p, .hero).?.kit.dyn.u[u_r_aftershocks]);
    c.runSim(g, 3.1);
    try std.testing.expectEqual(@as(u8, 0), g.w.get(p, .hero).?.kit.dyn.u[u_r_aftershocks]);

    // Verify Q -> R center knockup combo
    g.w.kill(creep);
    g.teleport(p, .{ .x = 6900, .y = 7000 });
    g.tick();
    g.w.get(p, .hero).?.cd = .{ 0, 0, 0, 0 };
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.15);
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.80);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

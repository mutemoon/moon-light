//! Jarvan IV (嘉文四世) — Exemplar of Demacia: Martial Cadence, Q armor shred, EQ knockup, W shield/slow, E flag AS aura, R Cataclysm ring + recast.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const flag_tag: u8 = 1;
const q_range: f32 = 785.0;
const q_half_width: f32 = 90.0;
const q_windup: f32 = 0.34;
const eq_hit_radius: f32 = 180.0;
const w_radius: f32 = 600.0;
const w_shield_dur: f32 = 4.0;
const e_range: f32 = 860.0;
const e_dmg_radius: f32 = 200.0;
const e_aura_radius: f32 = 1000.0;
const e_flag_dur: f32 = 8.0;
const e_flight_dur: f32 = 0.27;
const e_arc_h: f32 = 3.6;
const r_range: f32 = 650.0;
const r_radius: f32 = 350.0;
const r_ring_radius: f32 = 330.0;
const r_wall_radius: f32 = 70.0;
const r_wall_dur: f32 = 3.5;
const r_leap_dur: f32 = 0.35;
const r_leap_arc_h: f32 = 2.6;
const r_recast_lock: f32 = 0.75;

const idx_w_shield: usize = 0;
const idx_q_telegraph: usize = 1;
const idx_e_pending: usize = 2;
const idx_r_active: usize = 3;

const idx_r_leap_t: usize = 3;
const idx_r_lock_t: usize = 5;
const idx_e_aura_t: usize = 6;
const idx_e_flight_t: usize = 7;
const idx_e_dmg: usize = 8;
const idx_w_shield_t: usize = 9;
const idx_r_wall_t: usize = 10;

pub const def: c.data.HeroDef = .{
    .name = "嘉文四世",
    .title = "德玛西亚皇子",
    .role = "战士 · 坦克",
    .lore = "德玛西亚王室的枪盾统帅，插旗突进挑飞敌阵，并以天崩地裂将猎物困死于环形岩壁之中。",
    .passive = .{ "战争律动", "普攻对目标造成当前生命值 8% 的额外物理伤害（最低 20，对非英雄上限 400），同一目标每 6/5/4/3 秒只能触发一次。" },
    .base = .{
        .hp = 640,
        .mp = 300,
        .hp_regen = 8.0,
        .mp_regen = 6.5,
        .ad = 64,
        .armor = 36,
        .mr = 32,
        .attack_speed = 0.658,
        .ms = 340,
        .range = 175,
    },
    .per = .{
        .hp = 104,
        .mp = 55,
        .hp_regen = 0.7,
        .mp_regen = 0.45,
        .ad = 3.0,
        .armor = 4.8,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .abilities = .{
        .{
            .name = "龙之打击",
            .desc = "向前伸出长矛造成物理伤害并削减命中敌人 10–26% 护甲 3 秒；若命中德玛西亚旗帜则突进至旗帜并击飞沿途敌人 0.75 秒。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 10,
            .cd_per = 1,
            .mana = 45,
            .dmg = 90,
            .dmg_per = 40,
            .dtype = .physical,
            .range = 785,
            .radius = 90,
            .windup = q_windup,
            .recover = 0.12,
        },
        .{
            .name = "黄金圣盾",
            .desc = "减速周围 600 范围敌人 15–35% 持续 2 秒，自身获得 4 秒护盾并按命中敌方英雄数额外增加最大生命值护盾。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 9,
            .mana = 30,
            .dtype = .physical,
            .range = 600,
            .radius = 600,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "德玛西亚旗帜",
            .desc = "被动提供 20–30% 攻速；主动投掷旗帜造成魔法伤害，存在 8 秒为周围友方英雄提供攻速光环并可配合 Q 突进。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 55,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.80,
            .dtype = .magic,
            .range = 860,
            .radius = 200,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "毁灭之刃",
            .desc = "以位移免疫状态在 0.35 秒内跃向目标造成 200/325/450 (+180% 额外 AD) 物理伤害并筑起 3.5 秒环形障碍；0.75 秒后可再次施放摧毁障碍。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 15,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 125,
            .dtype = .physical,
            .range = 650,
            .radius = 350,
            .windup = 0,
            .recover = 0.10,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .eclipse, .steelcaps, .black_cleaver, .sundered_sky, .steraks_gage, .deaths_dance },
};

fn baseAd(h: *const c.comp.Hero) f32 {
    return def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
}

fn martialCd(level: u8) f32 {
    if (level >= 16) return 3.0;
    if (level >= 11) return 4.0;
    if (level >= 6) return 5.0;
    return 6.0;
}

fn martialTargetReady(h: *const c.comp.Hero, target: Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| {
        if (!d.ent[1 + i].isNone() and d.ent[1 + i].eql(target) and d.f[i] > 0) return false;
    }
    return true;
}

fn markMartialTarget(h: *c.comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    const cd = martialCd(h.level);
    var slot: usize = 0;
    var min_t: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[1 + i].eql(target) or d.ent[1 + i].isNone() or d.f[i] <= 0) {
            slot = i;
            break;
        }
        if (d.f[i] < min_t) {
            min_t = d.f[i];
            slot = i;
        }
    }
    d.ent[1 + slot] = target;
    d.f[slot] = cd;
}

fn eAttackSpeed(rank: u8) f32 {
    if (rank == 0) return 0;
    return 0.20 + 0.025 * @as(f32, @floatFromInt(rank - 1));
}

fn applyArmorShred(g: *Game, src: Entity, dst: Entity, pct: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const st = g.w.get(dst, .stats) orelse return;
    var prev_shred: f32 = 0;
    var existing: ?*c.comp.Buff = null;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.stats.armor < 0) {
            prev_shred = -x.stats.armor;
            existing = x;
            break;
        }
    }
    const base_armor = @max(0.0, st.armor + prev_shred);
    const new_shred = base_armor * pct;
    if (existing) |x| {
        x.stats.armor = -new_shred;
        x.time = 3.0;
    } else {
        b.add(.{ .kind = .stats, .stats = .{ .armor = -new_shred }, .time = 3.0, .src = src });
    }
}

fn applyFlagAura(g: *Game, flag: Entity, flag_pos: Vec2, team: u8, as_bonus: f32) void {
    if (as_bonus <= 0) return;
    for (g.heroes[team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(flag_pos) > e_aura_radius) continue;
        const b = g.w.get(ally, .buffs) orelse continue;
        var found = false;
        for (&b.list) |*x| {
            if (x.kind == .stats and x.src.eql(flag)) {
                x.stats.as_pct = as_bonus;
                x.time = 0.25;
                found = true;
                break;
            }
        }
        if (!found) {
            b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = 0.25, .src = flag });
        }
    }
}

fn clearCataclysmWalls(g: *Game, owner: Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .terrain_wall and f.owner.eql(owner)) {
            if (f.nav_added) g.nav.circle(f.p, f.radius, false);
            f.* = .{};
        }
    }
    g.fields.clearSlot(g, owner, 3);
}

fn spawnDemacianFlag(g: *Game, e: Entity, h: *c.comp.Hero, drop_p: Vec2, dmg: f32) void {
    const u = g.w.get(e, .unit) orelse return;
    const d = c.dyn(h);
    _ = c.circleHit(g, e, drop_p, e_dmg_radius, &def.abilities[2], dmg, .none, 0, 0, .{});

    c.summon.killOldest(g, e, flag_tag, 0);
    g.fields.clearSlot(g, e, 2);
    const flag = c.summon.spawn(g, .{
        .owner = e,
        .team = u.team,
        .kind = .soldier,
        .p = drop_p,
        .hp = 9999,
        .ms = 0,
        .range = 0,
        .radius = 28,
        .ttl = e_flag_dur,
        .leash = 0,
        .untargetable = true,
        .tag = flag_tag,
    });
    if (g.fields.spawnGroundZone(e, u.team, drop_p, e_dmg_radius, e_flag_dur, 0, 0, .magic)) |fidx| {
        g.fields.list[fidx].slot = 2;
    }
    d.ent[0] = flag;
    d.f[idx_e_aura_t] = 0.15;
    applyFlagAura(g, flag, drop_p, u.team, eAttackSpeed(h.rank[2]));
    g.emit(.{ .area = .{ .p = drop_p, .dir = 0, .radius = e_dmg_radius, .a = &def.abilities[2], .src = e } });
}

fn cataclysmImpact(g: *Game, e: Entity, h: *c.comp.Hero, st: c.data.Stats) void {
    const u = g.w.get(e, .unit) orelse return;
    const center = c.posOf(g, e);
    const rank = @max(@as(u8, 1), h.rank[3]);
    const bonus_ad = @max(0.0, st.ad - baseAd(h));
    const dmg = 200.0 + 125.0 * @as(f32, @floatFromInt(rank - 1)) + 1.80 * bonus_ad;
    const hits = c.effect.queryCircle(g, e, u.team, center, r_radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
        const dp = c.posOf(g, dst);
        if (dp.dist(center) > 220.0) {
            c.kits.displace(g, dst, center, 140.0);
        } else {
            c.kits.displace(g, dst, center, -80.0);
        }
    }

    clearCataclysmWalls(g, e);
    const segments: usize = 12;
    for (0..segments) |i| {
        const ang = @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, @floatFromInt(segments)));
        const wp = center.add(Vec2.fromAngle(ang).mul(r_ring_radius));
        if (g.fields.spawnTerrainWall(g, e, u.team, wp, r_wall_radius, r_wall_dur)) |fidx| {
            g.fields.list[fidx].slot = 3;
            g.fields.list[fidx].dir = ang + 0.55 * @sin(@as(f32, @floatFromInt(i)) * 2.17);
        }
    }

    const d = c.dyn(h);
    d.recast.arm(h.cd_max[3], r_wall_dur, 2);
    d.f[idx_r_lock_t] = r_recast_lock;
    d.pt[2] = center;
    d.f[idx_r_wall_t] = r_wall_dur;
    d.u[idx_r_active] = 1;
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e, .variant = 0 } });
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    const extra: f32 = if (sp.origin_slot == 0)
        5.0 * @as(f32, @floatFromInt(sp.rank -| 1))
    else
        0;
    return sp.def.mana + extra;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.as_pct += eAttackSpeed(h.rank[2]);
}

pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    _ = h;
    _ = slot;
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    const at = g.w.get(e, .attack) orelse return false;
    if (at.target.isNone()) return false;
    return martialTargetReady(h, at.target);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = e;
    if (!martialTargetReady(h, target)) return .{};
    const thp = g.w.get(target, .health) orelse return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    var extra = @max(20.0, thp.hp * 0.08);
    if (tu.kind != .hero) extra = @min(400.0, extra);
    return .{ .extra_phys = extra, .hit_style = .sunder };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (martialTargetReady(h, target)) {
        markMartialTarget(h, target);
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    const d = c.dyn(h);
    if (slot == 3 and d.recast.active() and d.f[idx_r_lock_t] <= 0) {
        clearCataclysmWalls(g, e);
        d.recast.reset();
        if (d.u[idx_r_active] != 0) {
            d.u[idx_r_active] = 0;
            d.f[idx_r_wall_t] = 0;
            g.emit(.{ .area = .{ .p = d.pt[2], .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
        }
        return true;
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.aliveUnit(e) orelse return;
    const my_pos = c.posOf(g, e);

    for (0..3) |i| {
        d.f[i] = @max(0.0, d.f[i] - c.dt);
        if (d.f[i] <= 0) d.ent[1 + i] = .none;
    }
    d.f[4] = @max(0.0, d.f[4] - c.dt);
    d.f[idx_r_lock_t] = @max(0.0, d.f[idx_r_lock_t] - c.dt);

    // Emit Q rect telegraph during windup.
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d.u[idx_q_telegraph] == 0) {
            d.u[idx_q_telegraph] = 1;
            const q_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_range,
                .width = q_half_width,
                .dir = q_dir.angle(),
                .to = my_pos.add(q_dir.mul(q_range)),
                .team = u.team,
                .color = style.gold,
            });
        }
    } else {
        d.u[idx_q_telegraph] = 0;
    }

    // Track W Golden Aegis shield dome while shield remains active.
    if (d.u[idx_w_shield] != 0) {
        d.f[idx_w_shield_t] -= c.dt;
        const has_sh = if (g.w.get(e, .health)) |hp| hp.shield > 0.5 else false;
        const has_bf = if (g.w.get(e, .buffs)) |b| b.has(.shield) else false;
        if (d.f[idx_w_shield_t] <= 0 or !has_sh or !has_bf) {
            d.u[idx_w_shield] = 0;
            d.f[idx_w_shield_t] = 0;
        }
    }

    // E Demacian Standard arc flight arrival.
    if (d.u[idx_e_pending] != 0) {
        d.f[idx_e_flight_t] -= c.dt;
        if (d.f[idx_e_flight_t] <= 0) {
            d.u[idx_e_pending] = 0;
            d.f[idx_e_flight_t] = 0;
            spawnDemacianFlag(g, e, h, d.pt[1], d.f[idx_e_dmg]);
        }
    }

    if (d.recast.active()) {
        d.recast.timer -= c.dt;
        if (d.recast.timer <= 0) d.recast.reset();
    }

    // R wall collapse dust burst on natural expiry.
    if (d.u[idx_r_active] != 0) {
        d.f[idx_r_wall_t] -= c.dt;
        if (d.f[idx_r_wall_t] <= 0) {
            d.u[idx_r_active] = 0;
            d.f[idx_r_wall_t] = 0;
            clearCataclysmWalls(g, e);
            g.emit(.{ .area = .{ .p = d.pt[2], .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
        }
    }

    // R leap landing trigger.
    if (d.f[idx_r_leap_t] > 0) {
        d.f[idx_r_leap_t] -= c.dt;
        const m_done = if (g.w.get(e, .mover)) |m| m.dash_t <= 0 else true;
        if (d.f[idx_r_leap_t] <= 0 or m_done) {
            d.f[idx_r_leap_t] = 0;
            if (g.w.get(e, .stats)) |st| cataclysmImpact(g, e, h, st.*);
        }
    }

    // E Demacian Standard aura refresh.
    if (!d.ent[0].isNone()) {
        if (g.aliveUnit(d.ent[0]) != null) {
            d.f[idx_e_aura_t] -= c.dt;
            if (d.f[idx_e_aura_t] <= 0) {
                d.f[idx_e_aura_t] = 0.15;
                applyFlagAura(g, d.ent[0], c.posOf(g, d.ent[0]), u.team, eAttackSpeed(h.rank[2]));
            }
        } else {
            d.ent[0] = .none;
            g.fields.clearSlot(g, e, 2);
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q: Dragon Strike (+ EQ dash knockup)
            const dir = c.dirTo(pos, ctx.cursor);
            const angle = dir.angle();
            const end_p = pos.add(dir.mul(q_range));
            const bonus_ad = @max(0.0, ctx.stats.ad - baseAd(h));
            const dmg = 90.0 + 40.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 1.45 * bonus_ad;
            const shred_pct = 0.10 + 0.04 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));

            const q_hits = c.effect.queryRect(g, e, u.team, pos, angle, q_range, q_half_width, .{});
            for (q_hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
                applyArmorShred(g, e, dst, shred_pct);
            }

            g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = q_half_width, .a = ctx.spell.def, .src = e, .variant = 0 } });

            // Check EQ combo against active Demacian Standard.
            const flag = d.ent[0];
            if (!flag.isNone() and g.aliveUnit(flag) != null) {
                const fp = c.posOf(g, flag);
                if (Vec2.segDist(fp, pos, end_p) <= eq_hit_radius) {
                    const dash_dist = pos.dist(fp);
                    _ = c.effect.dashUnit(g, e, .{ .cursor = fp, .range = q_range + 200.0, .speed = 1800.0, .wall_mode = .cross_if_landable });
                    const path_hits = c.effect.queryRect(g, e, u.team, pos, c.dirTo(pos, fp).angle(), dash_dist + 120.0, eq_hit_radius, .{});
                    for (path_hits.slice()) |dst| {
                        _ = c.effect.applyCc(g, e, dst, .knockup, 0.75, 0);
                    }
                    const end_hits = c.effect.queryCircle(g, e, u.team, fp, eq_hit_radius, .{});
                    for (end_hits.slice()) |dst| {
                        _ = c.effect.applyCc(g, e, dst, .knockup, 0.75, 0);
                    }
                    g.emit(.{ .area = .{ .p = fp, .dir = c.dirTo(pos, fp).angle(), .radius = eq_hit_radius, .a = ctx.spell.def, .src = e, .variant = 1 } });
                }
            }
        },
        1 => {
            // W: Golden Aegis
            const slow_amt = 0.15 + 0.05 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            _ = c.circleHit(g, e, pos, w_radius, ctx.spell.def, 0, .slow, 2.0, slow_amt, .{});
            const hero_hits = c.effect.queryCircle(g, e, u.team, pos, w_radius, .{ .heroes_only = true });
            const bonus_ad = @max(0.0, ctx.stats.ad - baseAd(h));
            const base_sh = 60.0 + 20.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.70 * bonus_ad;
            const bonus_hp_sh = @as(f32, @floatFromInt(hero_hits.len)) * 0.01 * ctx.stats.hp;
            c.effect.shieldUnit(g, e, base_sh + bonus_hp_sh, w_shield_dur);
            d.u[idx_w_shield] = 1;
            d.f[idx_w_shield_t] = w_shield_dur;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_radius, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            // E: Demacian Standard — parabolic arc throw -> landing ring telegraph -> impact & planted standard
            const to = ctx.cursor.sub(pos);
            const drop_p = g.nav.snap(pos.add(to.norm().mul(@min(to.len(), e_range))));
            const dmg = 80.0 + 40.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.80 * ctx.stats.ap;
            const dist = @max(pos.dist(drop_p), 10.0);
            const dir = c.dirTo(pos, drop_p);

            g.fx(drop_p, .{
                .kind = .telegraph_ring,
                .dur = e_flight_dur,
                .radius = e_dmg_radius,
                .team = u.team,
                .color = style.gold,
            });
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = pos,
                .dir = dir,
                .speed = dist / e_flight_dur,
                .range = dist,
                .width = 40.0,
                .dmg = 0,
                .ability = ctx.spell.def,
                .vfx_slot = 2,
                .color = style.gold,
                .blockable = false,
                .reflectable = false,
                .arc_h = e_arc_h,
                .no_collide = true,
            });
            d.pt[1] = drop_p;
            d.f[idx_e_flight_t] = e_flight_dur;
            d.f[idx_e_dmg] = dmg;
            d.u[idx_e_pending] = 1;
        },
        3 => {
            // R: Cataclysm
            const to = ctx.cursor.sub(pos);
            const clamped_cursor = pos.add(to.norm().mul(@min(to.len(), r_range)));
            const lock_hero = c.nearestHero(g, e, clamped_cursor, 220.0);
            const landing = if (!lock_hero.isNone() and c.posOf(g, lock_hero).dist(pos) <= r_range + 80.0)
                c.posOf(g, lock_hero)
            else
                clamped_cursor;

            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .unstoppable, .time = r_leap_dur + 0.05 });
            const dist = pos.dist(landing);
            const speed = @max(600.0, dist / r_leap_dur);
            if (c.effect.dashUnit(g, e, .{ .cursor = landing, .range = r_range + 100.0, .speed = speed, .wall_mode = .cross_if_landable, .arc_h = r_leap_arc_h })) {
                d.pt[0] = landing;
                d.f[idx_r_leap_t] = if (g.w.get(e, .mover)) |m| m.dash_t else r_leap_dur;
                g.fx(landing, .{
                    .kind = .telegraph_ring,
                    .dur = d.f[idx_r_leap_t] + c.dt,
                    .radius = r_radius,
                    .inner = r_ring_radius,
                    .team = u.team,
                    .color = style.gold,
                });
            } else {
                cataclysmImpact(g, e, h, ctx.stats);
            }
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = a;
    switch (slot) {
        3 => if (!c.dynConst(h).recast.active() and dist <= r_range and ehp.hp < ehp.max * 0.75) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        2 => if (dist <= e_range - 40.0) {
            const flag_p = tp.add(c.dirTo(p, tp).mul(60.0));
            g.command(e, .{ .cast = .{ .slot = 2, .at = flag_p } });
            return true;
        },
        0 => if (dist <= q_range) {
            const flag = c.dynConst(h).ent[0];
            const aim_p = if (!flag.isNone() and g.aliveUnit(flag) != null and c.posOf(g, flag).dist(p) <= q_range)
                c.posOf(g, flag)
            else
                tp.add(vel.mul(0.1));
            g.command(e, .{ .cast = .{ .slot = 0, .at = aim_p } });
            return true;
        },
        1 => if (dist <= w_radius * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

fn levelDummy(g: *Game, foe: Entity) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(foe, .health).?.hp = g.w.get(foe, .stats).?.hp;
}

test "jarvan P Martial Cadence deals 8pct current HP bonus damage with per-target CD" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;

    try std.testing.expect(martialTargetReady(ph, foe));
    const mod1 = modifyBasicAttack(g, p, ph, foe);
    try std.testing.expect(mod1.extra_phys > 100.0);

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    try std.testing.expect(!martialTargetReady(ph, foe));

    // Cooldown expires after 3s at level 18.
    c.runSim(g, 3.1);
    try std.testing.expect(martialTargetReady(ph, foe));
}

test "jarvan Q emits telegraph_rect during windup, deals physical damage, shreds armor, and emits area" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    const armor0 = g.w.get(foe, .stats).?.armor;
    const hp0 = g.w.get(foe, .health).?.hp;
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.10);

    var saw_rect = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_rect = true;
    };
    try std.testing.expect(saw_rect);
    try std.testing.expect(g.w.get(foe, .health).?.hp == hp0);

    c.runSim(g, 0.35);
    var saw_area = false;
    for (g.events.items) |ev| if (ev == .area and ev.area.a.style == .dash_strike) {
        saw_area = true;
    };
    try std.testing.expect(saw_area);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 80.0);
    try std.testing.expect(g.w.get(foe, .stats).?.armor < armor0 * 0.80);
}

test "jarvan W slows enemies, grants scaling shield, and emits area" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.15);

    var saw_area = false;
    for (g.events.items) |ev| if (ev == .area and ev.area.a.style == .buff_shield) {
        saw_area = true;
    };
    try std.testing.expect(saw_area);
    try std.testing.expect(c.dynConst(ph).u[idx_w_shield] == 1);
    try std.testing.expect(g.w.get(p, .health).?.shield > 140.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "jarvan E telegraphs landing, plants flag after flight, and EQ combo dashes and knocks up enemies" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    const base_as = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.08);
    var saw_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
        saw_ring = true;
    };
    try std.testing.expect(saw_ring);

    var saw_arc_proj = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |r| {
        const pr = r.get(.proj);
        if (pr.src.eql(p) and pr.arc_h > 1.0 and pr.arc_h < 10.0) saw_arc_proj = true;
    }
    try std.testing.expect(saw_arc_proj);

    c.runSim(g, 0.25);
    try std.testing.expect(c.summon.countOwned(g, p, flag_tag) == 1);
    try std.testing.expect(g.w.get(p, .stats).?.as_pct > base_as + 0.15);

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.55);
    try std.testing.expect(c.posOf(g, p).x > 6700.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

test "jarvan R leaps unstoppable, creates impassable arena walls, and recasts to destroy them" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    const hp0 = g.w.get(foe, .health).?.hp;
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6800, .y = 7000 } } });
    try std.testing.expect(g.w.get(p, .buffs).?.has(.unstoppable));
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.0);
    c.runSim(g, 0.50);

    var saw_impact = false;
    for (g.events.items) |ev| if (ev == .area and ev.area.a.style == .ult_burst and ev.area.variant == 0) {
        saw_impact = true;
    };
    try std.testing.expect(saw_impact);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 200.0);
    try std.testing.expect(!g.nav.walkable(c.posOf(g, p).add(.{ .x = r_ring_radius, .y = 0 })));
    try std.testing.expect(c.dynConst(ph).recast.active());

    var wall_count: usize = 0;
    for (g.fields.list) |f| {
        if (f.kind == .terrain_wall and f.owner.eql(p) and f.slot == 3) wall_count += 1;
    }
    try std.testing.expect(wall_count == 12);

    // Wait past 0.75s recast lock, then recast R to destroy the terrain ring.
    c.runSim(g, 0.85);
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.05);
    var saw_collapse = false;
    for (g.events.items) |ev| if (ev == .area and ev.area.a.style == .ult_burst and ev.area.variant == 1) {
        saw_collapse = true;
    };
    try std.testing.expect(saw_collapse);
    try std.testing.expect(!c.dynConst(ph).recast.active());
    try std.testing.expect(g.nav.walkable(c.posOf(g, p).add(.{ .x = r_ring_radius, .y = 0 })));
}

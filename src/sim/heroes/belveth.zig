//! Bel'Veth — The Empress of the Void (clean-room kit implementation).
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

// dyn.f[0..3]: Q directional cooldowns (0=NE, 1=NW, 2=SW, 3=SE)
// dyn.f[4]:    E (Royal Maelstrom) remaining duration
// dyn.f[5]:    E elapsed time (0.75s minimum before manual recast)
// dyn.f[6]:    E slash accumulator
// dyn.f[7]:    Void Coral remaining lifetime
// dyn.f[8]:    R True Form remaining duration
// dyn.f[9]:    R True Form cached bonus max HP
// dyn.f[10]:   R True Form cached bonus MS
// dyn.f[11]:   R (Endless Banquet) consumption channel remaining duration (1.0s before detonation)
// dyn.pt[0]:   Void Coral / R detonation center position
// dyn.ent[0]:  E current lowest-HP% target (for slash tether VFX)
// dyn.ent[1]:  R passive current target
// dyn.u[0]:    W windup telegraph emitted flag
// dyn.u[1]:    R rank cached during 1.0s channel
// dyn.u[2]:    R passive consecutive hit stacks on dyn.ent[1]
// dyn.u[3]:    1 when Void Coral came from epic monster (180s True Form)
// dyn.u[4]:    1 when R channel dark-core orb VFX has been emitted at coral_pos
// dyn.u[5]:    1 while Q dash is active
// dyn.u[6]:    E slash parity counter for alternating whip angle
// dyn.stacks:  Death in Lavender temporary stacks (cap 6, 5s)
// dyn.perm_u:  Death in Lavender permanent stacks

pub const def: c.data.HeroDef = .{
    .name = "Bel'Veth",
    .title = "虚空女皇",
    .role = "Skirmisher",
    .lore = "虚空女皇吞噬万物的记忆与血肉，以随战斗无限叠升的攻速和虚空突涌碾碎战场。",
    .passive = .{
        "死亡之紫",
        "攻速比常人快36%且无每级成长，普攻与命中特效造成75%伤害；施法叠2层紫罗兰（至多6层）获额外攻速与幽灵体；参与击杀大型小兵、野怪或英雄永久叠加攻速。",
    },
    .base = .{
        .hp = 610,
        .mp = 0,
        .hp_regen = 1.2,
        .mp_regen = 0,
        .ad = 60,
        .armor = 32,
        .mr = 32,
        .attack_speed = 0.85,
        .ms = 340,
        .range = 150,
    },
    .per = .{
        .hp = 121.46,
        .hp_regen = 0.1388,
        .ad = 1.735,
        .armor = 5.437,
        .mr = 2.371,
    },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .botrk, .trinity_force, .berserkers, .deaths_dance, .stridebreaker, .jaksho },
    .abilities = .{
        .{
            .name = "虚空突涌",
            .desc = "向指定象限突进并斩击沿途敌人，每个方向拥有独立冷却（受额外攻速缩短）；首个目标可暴击并触发攻击特效。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 0.15,
            .mana = 0,
            .dmg = 0,
            .dmg_per = 5,
            .ad = 1.0,
            .dtype = .physical,
            .range = 400,
            .radius = 100,
            .speed = 800,
            .windup = 0,
            .recover = 0.12,
        },
        .{
            .name = "天翻地覆",
            .desc = "甩尾重击直线敌人造成魔法伤害、击飞0.75秒与减速50%；命中英雄刷新对应方向虚空突涌冷却。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12,
            .cd_per = 1,
            .mana = 0,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 1.25,
            .dtype = .magic,
            .range = 660,
            .radius = 100,
            .windup = 0.50,
            .recover = 0.20,
        },
        .{
            .name = "皇室漩涡",
            .desc = "原地引导1秒获得减伤与生命偷取，快速斩击范围内生命百分比最低的敌人；0.75秒后可提前重施。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 20,
            .cd_per = 1,
            .mana = 0,
            .dmg = 6,
            .dmg_per = 1,
            .ad = 0.08,
            .dtype = .physical,
            .range = 500,
            .radius = 500,
            .windup = 0,
            .recover = 0.15,
        },
        .{
            .name = "无尽盛宴",
            .desc = "被动：连击同一目标叠真实伤害。主动：吞噬虚空珊瑚回复生命、引爆真实伤害并进入真实形态。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 1,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 50,
            .ap = 1.0,
            .dtype = .true_damage,
            .range = 500,
            .radius = 450,
            .windup = 0,
            .recover = 0.20,
        },
    },
};

const q_cds = [_]f32{ 16, 15, 14, 13, 12 };
const q_speeds = [_]f32{ 800, 850, 900, 950, 1000 };
const q_monster_bonus = [_]f32{ 55, 65, 75, 85, 95 };
const q_minion_mult = [_]f32{ 0.60, 0.70, 0.80, 0.90, 1.00 };
const w_range: f32 = 660.0;
const w_half_w: f32 = 100.0;
const w_field_dur: f32 = 0.65;
const w_slow_durs = [_]f32{ 1.25, 1.50, 1.75, 2.00, 2.25 };
const e_radius: f32 = 500.0;
const e_dur: f32 = 1.0;
const e_dr_table = [_]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 };
const e_min_dmg = [_]f32{ 6, 7, 8, 9, 10 };
const r_channel_dur: f32 = 1.0;
const r_radius: f32 = 450.0;
const coral_dur: f32 = 15.0;
const coral_radius: f32 = 110.0;
const r_passive_dmg = [_]f32{ 6, 8, 10 };
const r_heal_table = [_]f32{ 100, 150, 200 };
const r_hp_table = [_]f32{ 100, 150, 200 };
const r_ms_table = [_]f32{ 25, 50, 75 };
const r_missing_pct = [_]f32{ 0.25, 0.30, 0.35 };

fn qDirIdx(from: Vec2, to: Vec2) usize {
    const d = to.sub(from);
    if (d.x >= 0 and d.y >= 0) return 0;
    if (d.x < 0 and d.y >= 0) return 1;
    if (d.x < 0 and d.y < 0) return 2;
    return 3;
}

fn baseAdAtLevel(level: u8) f32 {
    return def.base.ad + def.per.ad * @as(f32, @floatFromInt(level -| 1));
}

pub fn ghost(h: *const c.comp.Hero) bool {
    return h.kit.dyn.stacks.count > 0 or h.kit.dyn.f[8] > 0;
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.kit.dyn.f[8] > 0) 50.0 else 0.0;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    // 36% faster attack speed overall without inflating bonus AS% used for Q haste.
    s.attack_speed *= 1.36;

    // Temporary Lavender stacks AS
    if (h.kit.dyn.stacks.count > 0) {
        s.as_pct += c.effect.levelLerp(h.level, 0.20, 0.4314);
    }

    // Permanent Lavender stacks AS (0.28% - 1.0% per stack)
    if (h.kit.dyn.perm_u > 0) {
        const per_stack = c.effect.levelLerp(h.level, 0.0028, 0.01);
        s.as_pct += @as(f32, @floatFromInt(h.kit.dyn.perm_u)) * per_stack;
    }

    // Royal Maelstrom bonus lifesteal: 20% + 100% current lifesteal
    if (h.kit.dyn.f[4] > 0) {
        s.lifesteal = s.lifesteal * 2.0 + 0.20;
    }

    // True Form bonuses (max HP & MS)
    if (h.kit.dyn.f[8] > 0) {
        s.hp += h.kit.dyn.f[9];
        s.ms += h.kit.dyn.f[10];
    }
}

pub fn damageMult(_: *const Game, _: Entity, h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    if (h.kit.dyn.f[4] > 0) {
        const dr = e_dr_table[c.rankIdx(h.rank[2], 5)];
        return 1.0 - dr;
    }
    return 1.0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, _: *c.comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    const st = g.w.get(e, .stats) orelse return .{};
    // Bel'Veth basic attacks deal 75% damage.
    return .{ .bonus = -st.ad * 0.25 };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    _ = h.kit.dyn.stacks.consume(1);

    // R passive: stacking true damage on consecutive attacks vs the same non-structure target
    if (h.rank[3] > 0) {
        const tu = g.w.get(target, .unit) orelse return;
        if (!tu.kind.structure()) {
            if (h.kit.dyn.ent[1].eql(target)) {
                h.kit.dyn.u[2] +|= 1;
            } else {
                h.kit.dyn.ent[1] = target;
                h.kit.dyn.u[2] = 1;
            }
            const st = g.w.get(e, .stats) orelse return;
            const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
            const per_stack = r_passive_dmg[c.rankIdx(h.rank[3], 3)] + 0.12 * bonus_ad;
            const true_dmg = @as(f32, @floatFromInt(h.kit.dyn.u[2])) * per_stack;
            g.hit(.{ .src = e, .dst = target, .amount = true_dmg, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .ult_burst });
        }
    }
}

pub fn onAbilityCast(_: *Game, _: Entity, h: *c.comp.Hero, _: u8) void {
    // Each ability cast generates 2 temporary Lavender stacks (max 6, 5s duration).
    _ = h.kit.dyn.stacks.add(6, 5.0);
    _ = h.kit.dyn.stacks.add(6, 5.0);
}

fn spawnVoidCoral(g: *Game, killer: Entity, kh: *c.comp.Hero, vp: Vec2, is_epic: bool) void {
    kh.kit.dyn.pt[0] = vp;
    kh.kit.dyn.f[7] = coral_dur;
    kh.kit.dyn.u[3] = if (is_epic) 1 else 0;
    g.fields.clearSlot(g, killer, 3);
    if (g.fields.spawnGroundZone(killer, c.teamOf(g, killer), vp, coral_radius, coral_dur, 0, 0, .true_damage)) |idx| {
        g.fields.list[idx].slot = 3;
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    switch (victim_kind) {
        .siege, .blue_buff, .wolf_big, .wolf, .turtle, .red_buff, .hen_big, .hen, .bug_big, .bug => {
            kh.kit.dyn.perm_u +|= 1;
        },
        .dragon, .baron => {
            kh.kit.dyn.perm_u +|= 2;
            spawnVoidCoral(g, killer, kh, c.posOf(g, victim), true);
        },
        else => {},
    }

    // While in True Form, slain lane minions spawn a Void Remora.
    if (kh.kit.dyn.f[8] > 0 and (victim_kind == .melee or victim_kind == .ranged or victim_kind == .siege)) {
        const team = c.teamOf(g, killer);
        const vp = c.posOf(g, victim);
        c.summon.killOldest(g, killer, 1, 5);
        _ = c.summon.spawn(g, .{
            .owner = killer,
            .team = team,
            .kind = .pet,
            .p = vp,
            .hp = 260,
            .ad = 18,
            .ms = 390,
            .range = 125,
            .ttl = 20.0,
            .tag = 1,
        });
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const kh = g.w.get(killer, .hero) orelse return;
    kh.kit.dyn.perm_u +|= 2;
    spawnVoidCoral(g, killer, kh, c.posOf(g, victim), false);
}

pub fn onMoveOrder(g: *Game, e: Entity, _: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    return h.kit.dyn.f[4] > 0 or h.kit.dyn.f[11] > 0;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (h.kit.dyn.f[11] > 0) return false;
    if (slot == 0) {
        if (cursor) |cur| {
            const pos = c.posOf(g, e);
            return h.kit.dyn.f[qDirIdx(pos, cur)] <= 0;
        }
        return h.kit.dyn.f[0] <= 0 or h.kit.dyn.f[1] <= 0 or h.kit.dyn.f[2] <= 0 or h.kit.dyn.f[3] <= 0;
    }
    if (slot == 3) {
        if (h.kit.dyn.f[7] <= 0) return false;
        const pos = c.posOf(g, e);
        return pos.dist(h.kit.dyn.pt[0]) <= 500.0;
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    if (h.kit.dyn.f[11] > 0) return true;
    if (h.kit.dyn.f[4] > 0) {
        if (slot == 2) {
            if (h.kit.dyn.f[5] >= 0.75) {
                h.kit.dyn.f[4] = 0;
                h.kit.dyn.f[5] = 0;
                h.kit.dyn.ent[0] = .none;
                g.fields.clearSlot(g, e, 2);
            }
            return true;
        }
        if (c.abilities.ready(h, slot) and canCast(g, e, h, slot, cursor)) {
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.f[5] = 0;
            h.kit.dyn.ent[0] = .none;
            g.fields.clearSlot(g, e, 2);
            return false;
        }
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const st = ctx.stats;

    switch (ctx.slot) {
        0 => {
            // Q - Void Surge
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const dir_idx = qDirIdx(pos, ctx.cursor);
            const base_cd = q_cds[r_idx];
            const q_haste = st.haste + 0.25 * @max(0.0, st.as_pct) * 100.0;
            h.kit.dyn.f[dir_idx] = base_cd * 100.0 / (100.0 + q_haste);

            const dash_speed = q_speeds[r_idx] + st.ms;
            const wall_mode: c.effect.WallMode = if (h.kit.dyn.f[8] > 0) .cross_if_landable else .stop_at_wall;
            const start = pos;
            const dashed = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = 400.0,
                .speed = dash_speed,
                .slot = 255,
                .wall_mode = wall_mode,
            });
            if (dashed) h.kit.dyn.u[5] = 1;
            const end = if (dashed) blk: {
                const m = g.w.get(e, .mover).?;
                break :blk start.add(m.dash_vel.mul(m.dash_t));
            } else start.add(c.dirTo(start, ctx.cursor).mul(400.0));
            const delta = end.sub(start);
            const dir = delta.norm();
            const len = @max(100.0, delta.len());

            const targets = c.effect.queryRect(g, e, u.team, start, dir.angle(), len, 100.0, .{});
            var first: Entity = .none;
            var first_proj: f32 = std.math.floatMax(f32);
            for (targets.slice()) |dst| {
                const dp = c.posOf(g, dst).sub(start).dot(dir);
                if (dp < first_proj) {
                    first_proj = dp;
                    first = dst;
                }
            }

            const monster_bonus = q_monster_bonus[r_idx];
            const minion_mult = q_minion_mult[r_idx];
            for (targets.slice()) |dst| {
                const tu = g.w.get(dst, .unit) orelse continue;
                var q_dmg = ctx.dmg;
                if (tu.kind.wild()) {
                    q_dmg += monster_bonus;
                } else if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) {
                    q_dmg *= minion_mult;
                }
                var flags: c.comp.DamageFlags = .{ .ability = true };
                if (dst.eql(first)) {
                    flags.basic = true;
                    if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
                        q_dmg *= (2.30 + st.crit_dmg);
                        flags.crit = true;
                    }
                }
                g.hit(.{ .src = e, .dst = dst, .amount = q_dmg, .dtype = .physical, .flags = flags, .style = .dash_strike });
            }

            if (g.w.get(e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        1 => {
            // W - Above and Below (resolved after 0.50s tail-slam windup)
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
            const w_dmg = ctx.dmg + bonus_ad;
            const slow_dur = w_slow_durs[r_idx];
            const dir = c.dirTo(pos, ctx.cursor);
            const dir_ang = dir.angle();
            const targets = c.effect.queryRect(g, e, u.team, pos, dir_ang, w_range, w_half_w, .{});
            var hit_hero = false;
            for (targets.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = w_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                _ = c.effect.applyCc(g, e, dst, .knockup, 0.75, 0);
                _ = c.effect.applyCc(g, e, dst, .slow, slow_dur, 0.50);
                if (g.w.get(dst, .unit)) |tu| if (tu.kind == .hero) {
                    hit_hero = true;
                };
            }
            if (hit_hero) {
                h.kit.dyn.f[qDirIdx(pos, ctx.cursor)] = 0;
            }
            const seg_start = pos.add(dir.mul(55.0));
            const seg_end = pos.add(dir.mul(w_range));
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, u.team, seg_start, w_half_w, w_field_dur, 0, 0, .magic)) |idx| {
                const f = &g.fields.list[idx];
                f.shape = .segment;
                f.p = seg_start;
                f.p2 = seg_end;
                f.half_width = w_half_w;
                f.dir = dir_ang;
                f.slot = 1;
            }
            g.emit(.{ .area = .{ .p = pos, .dir = dir_ang, .radius = w_range, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            // E - Royal Maelstrom
            h.kit.dyn.f[4] = e_dur;
            h.kit.dyn.f[5] = 0.0;
            h.kit.dyn.f[6] = 0.12;
            h.kit.dyn.ent[0] = findLowestPctEnemy(g, e, u.team, pos, e_radius);
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (g.w.get(e, .order)) |o| o.* = .{};
            g.fields.clearSlot(g, e, 2);
            if (g.fields.spawnGroundZone(e, u.team, pos, e_radius, e_dur, 0, 0, .physical)) |idx| {
                g.fields.list[idx].slot = 2;
                g.fields.list[idx].follow_owner = true;
            }
        },
        3 => {
            // R - Endless Banquet (consume Void Coral -> 1.0s channel -> detonation)
            if (h.kit.dyn.f[7] <= 0 or h.kit.dyn.f[11] > 0) return;
            const coral_pos = h.kit.dyn.pt[0];
            const is_epic = h.kit.dyn.u[3] == 1;
            h.kit.dyn.f[7] = 0;
            g.fields.clearSlot(g, e, 3);

            // Dash onto coral position and begin 1.0s channel
            _ = c.effect.dashUnit(g, e, .{ .cursor = coral_pos, .range = 500.0, .speed = 1800.0, .slot = 255, .wall_mode = .cross_if_landable });
            h.kit.dyn.f[11] = r_channel_dur;
            h.kit.dyn.pt[0] = coral_pos;
            h.kit.dyn.u[1] = ctx.spell.rank;
            h.kit.dyn.u[3] = if (is_epic) 1 else 0;
            h.kit.dyn.u[4] = 0;
            h.cast_lock = r_channel_dur;

            g.fx(coral_pos, .{
                .kind = .telegraph_ring,
                .dur = r_channel_dur,
                .radius = r_radius,
                .team = u.team,
                .color = style.vfx_pal.violet,
            });
        },
        else => {},
    }
}

fn findLowestPctEnemy(g: *Game, e: Entity, team: u8, pos: Vec2, radius: f32) Entity {
    const nearby = c.effect.queryCircle(g, e, team, pos, radius, .{});
    var best: Entity = .none;
    var best_pct: f32 = 2.0;
    var best_dist: f32 = std.math.floatMax(f32);
    for (nearby.slice()) |dst| {
        const dhp = g.w.get(dst, .health) orelse continue;
        const pct = if (dhp.max > 0) dhp.hp / dhp.max else 1.0;
        const dist = c.posOf(g, dst).dist(pos);
        if (pct < best_pct - 1e-4 or (@abs(pct - best_pct) <= 1e-4 and dist < best_dist)) {
            best_pct = pct;
            best_dist = dist;
            best = dst;
        }
    }
    return best;
}

fn detonateR(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const coral_pos = h.kit.dyn.pt[0];
    const is_epic = h.kit.dyn.u[3] == 1;
    const rank = @max(@as(u8, 1), h.kit.dyn.u[1]);
    const r_idx = c.rankIdx(rank, 3);
    h.kit.dyn.u[1] = 0;
    h.kit.dyn.u[3] = 0;
    h.kit.dyn.u[4] = 0;

    const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
    const heal_amt = r_heal_table[r_idx] + 1.20 * bonus_ad + 1.20 * st.ap;
    _ = c.effect.healUnit(g, e, e, heal_amt);

    // Enter True Form
    h.kit.dyn.f[8] = if (is_epic) 180.0 else 60.0;
    h.kit.dyn.f[9] = r_hp_table[r_idx] + 1.20 * bonus_ad + 1.00 * st.ap;
    h.kit.dyn.f[10] = r_ms_table[r_idx];

    // Explosion true damage + 99% slow
    const r_def = &def.abilities[3];
    const base_dmg = r_def.damage(rank, st.*);
    const missing_pct = r_missing_pct[r_idx];
    const targets = c.effect.queryCircle(g, e, u.team, coral_pos, r_radius, .{});
    for (targets.slice()) |dst| {
        const dhp = g.w.get(dst, .health) orelse continue;
        const miss_hp = @max(0.0, dhp.max - dhp.hp);
        const exp_dmg = base_dmg + miss_hp * missing_pct;
        g.hit(.{ .src = e, .dst = dst, .amount = exp_dmg, .dtype = .true_damage, .flags = .{ .ability = true }, .style = .ult_burst });
        _ = c.effect.applyCc(g, e, dst, .slow, 0.75, 0.99);
    }
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = coral_pos, .dir = face, .radius = r_radius, .a = r_def, .src = e } });
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    // Emit W windup telegraph once when cast begins
    if (h.cast.slot == 1) {
        if (h.kit.dyn.u[0] == 0) {
            h.kit.dyn.u[0] = 1;
            const pos = c.posOf(g, e);
            const w_dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = w_range,
                .width = w_half_w,
                .dir = w_dir.angle(),
                .to = pos.add(w_dir.mul(w_range)),
                .team = c.teamOf(g, e),
                .color = style.vfx_pal.violet,
            });
        }
    } else {
        h.kit.dyn.u[0] = 0;
    }

    // Tick Q directional cooldowns
    for (0..4) |i| {
        if (h.kit.dyn.f[i] > 0) h.kit.dyn.f[i] = @max(0.0, h.kit.dyn.f[i] - c.dt);
    }

    // Tick temporary Lavender stacks
    h.kit.dyn.stacks.tick(c.dt);

    // Tick Void Coral lifetime and True Form duration
    if (h.kit.dyn.f[7] > 0) {
        h.kit.dyn.f[7] = @max(0.0, h.kit.dyn.f[7] - c.dt);
        if (h.kit.dyn.f[7] <= 0) g.fields.clearSlot(g, e, 3);
    }
    if (h.kit.dyn.f[8] > 0) {
        h.kit.dyn.f[8] = @max(0.0, h.kit.dyn.f[8] - c.dt);
        if (h.kit.dyn.f[8] <= 0) {
            h.kit.dyn.f[9] = 0;
            h.kit.dyn.f[10] = 0;
        }
    }

    // Clear Q-dash live VFX flag when dash finishes
    if (h.kit.dyn.u[5] != 0) {
        const still_dashing = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
        if (!still_dashing) h.kit.dyn.u[5] = 0;
    }

    // Tick R (Endless Banquet) 1.0s consumption channel
    if (h.kit.dyn.f[11] > 0) {
        if (g.aliveUnit(e) == null) {
            h.kit.dyn.f[11] = 0;
            h.kit.dyn.u[1] = 0;
            h.kit.dyn.u[3] = 0;
            h.kit.dyn.u[4] = 0;
        } else {
            const dashing = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
            if (!dashing) {
                if (g.w.get(e, .mover)) |m| c.movement.stop(m);
                if (h.kit.dyn.u[4] == 0) {
                    h.kit.dyn.u[4] = 1;
                    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
                    g.emit(.{ .area = .{ .p = h.kit.dyn.pt[0], .dir = face, .radius = r_radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
                }
            }
            if (g.w.get(e, .order)) |o| o.* = .{};
            h.kit.dyn.f[11] = @max(0.0, h.kit.dyn.f[11] - c.dt);
            if (h.kit.dyn.f[11] <= 0) {
                detonateR(g, e, h);
            }
        }
    }

    // Tick Royal Maelstrom (E)
    if (h.kit.dyn.f[4] > 0) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) {
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.f[5] = 0;
            h.kit.dyn.ent[0] = .none;
            g.fields.clearSlot(g, e, 2);
            return;
        };
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (g.w.get(e, .order)) |o| o.* = .{};

        const st = g.w.get(e, .stats).?.*;
        const u = g.w.get(e, .unit).?;
        const pos = c.posOf(g, e);
        const total_slashes: f32 = 6.0 + @floor(@max(0.0, st.as_pct) * 3.0);
        const slash_interval = 1.0 / total_slashes;

        h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
        h.kit.dyn.f[5] += c.dt;
        h.kit.dyn.f[6] += c.dt;

        while (h.kit.dyn.f[6] >= slash_interval) {
            h.kit.dyn.f[6] -= slash_interval;
            // Find lowest HP% enemy within 500
            const best = findLowestPctEnemy(g, e, u.team, pos, e_radius);
            h.kit.dyn.ent[0] = best;
            if (!best.isNone()) {
                const dhp = g.w.get(best, .health).?;
                const tu = g.w.get(best, .unit).?;
                const miss_frac = std.math.clamp(1.0 - (if (dhp.max > 0) dhp.hp / dhp.max else 1.0), 0.0, 1.0);
                const r_idx = c.rankIdx(h.rank[2], 5);
                const min_dmg = e_min_dmg[r_idx] + 0.08 * st.ad;
                var slash_dmg = min_dmg * (1.0 + 3.0 * miss_frac);
                if (tu.kind.wild()) slash_dmg *= 1.5;
                var flags: c.comp.DamageFlags = .{ .basic = true };
                if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
                    slash_dmg *= (1.75 + st.crit_dmg);
                    flags.crit = true;
                }
                g.hit(.{ .src = e, .dst = best, .amount = slash_dmg, .dtype = .physical, .flags = flags, .style = .arc_slash });
                const best_p = c.posOf(g, best);
                const slash_ang = c.dirTo(pos, best_p).angle();
                h.kit.dyn.u[6] +%= 1;
                const wobble: f32 = if ((h.kit.dyn.u[6] & 1) == 0) 0.24 else -0.24;
                g.emit(.{ .area = .{ .p = pos, .dir = slash_ang + wobble * 0.5, .radius = pos.dist(best_p), .a = &def.abilities[2], .src = e, .variant = 1 } });
                g.emit(.{ .area = .{ .p = best_p, .dir = slash_ang + wobble, .radius = 90.0, .a = &def.abilities[2], .src = e, .variant = 0 } });
            }
        }
        if (h.kit.dyn.f[4] <= 0) {
            h.kit.dyn.ent[0] = .none;
            g.fields.clearSlot(g, e, 2);
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.a;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        0 => if (dist < a.range + 120 and canCast(g, e, h, 0, tp)) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(ctx.vel.mul(0.15)) } });
            return true;
        },
        2 => if (h.kit.dyn.f[4] <= 0 and dist <= a.radius * 0.85 and (ctx.ehp.hp < ctx.ehp.max * 0.7 or my_hp.hp < my_hp.max * 0.75)) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (h.kit.dyn.f[7] > 0 and ctx.p.dist(h.kit.dyn.pt[0]) <= a.range) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = h.kit.dyn.pt[0] } });
            return true;
        },
        else => {},
    }
    return false;
}

test "belveth passive reduces basic attack to 75% and stacks AS on cast and kill" {
    const g = try c.testDuel(.belveth);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6490, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const base_as = g.w.get(p, .stats).?.as_pct;
    // Casting Q grants 2 Lavender stacks (ghosted + bonus AS)
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6500, .y = 7100 } } });
    c.runSim(g, 0.2);
    g.command(p, .stop);
    const h = g.w.get(p, .hero).?;
    try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.stacks.count);
    try std.testing.expect(ghost(h));
    try std.testing.expect(g.w.get(p, .stats).?.as_pct > base_as + 0.35);

    // Basic attack consumes 1 stack and deals reduced 75% AD before armor
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6490, .y = 7000 });
    g.tick();
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.35);
    g.command(p, .stop);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.stacks.count);
    const dmg_dealt = foe_hp0 - g.w.get(foe, .health).?.hp;
    const st_p = g.w.get(p, .stats).?.*;
    const st_f = g.w.get(foe, .stats).?.*;
    const expected_75 = c.combat.mitigate(st_p.ad * 0.75, .physical, st_p, st_f);
    const r_true = if (h.rank[3] > 0) r_passive_dmg[c.rankIdx(h.rank[3], 3)] else 0;
    try std.testing.expect(dmg_dealt > 0 and dmg_dealt <= expected_75 + r_true + 2.0);

    // Permanent Lavender stack on minion/siege kill
    const siege = g.spawnMinion(.siege, 1, 1, .{ .x = 6480, .y = 7000 }, false);
    g.tick();
    onKill(g, p, h, siege, .siege);
    try std.testing.expectEqual(@as(u16, 1), h.kit.dyn.perm_u);
}

test "belveth Q directional cooldowns and attack reset, W knockup resets Q dir" {
    const g = try c.testDuel(.belveth);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7120 });
    g.tick();
    c.runSim(g, 0.05);

    // Trigger an auto attack so at.cd > 0, then Q resets at.cd <= 0
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.3);
    g.command(p, .stop);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6600, .y = 7200 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(g.w.get(p, .attack).?.cd <= 0);
    c.runSim(g, 0.3);
    try std.testing.expectEqual(@as(u8, 0), g.w.get(p, .hero).?.kit.dyn.u[5]);

    const h = g.w.get(p, .hero).?;
    // NE direction (dx > 0, dy > 0) is on CD, but SW direction is still ready
    try std.testing.expect(h.kit.dyn.f[0] > 1.0);
    try std.testing.expect(!canCast(g, p, h, 0, .{ .x = 6700, .y = 7300 }));
    try std.testing.expect(canCast(g, p, h, 0, .{ .x = 6200, .y = 6800 }));

    // W emits telegraph_rect during 0.50s windup, then slams line (slot 1 field), knocks up, and resets NE Q cooldown
    g.teleport(foe, .{ .x = 6650, .y = 7250 });
    g.tick();
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7300 } } });
    c.runSim(g, 0.15);
    var saw_w_tele = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == w_half_w) {
        saw_w_tele = true;
    };
    try std.testing.expect(saw_w_tele);
    try std.testing.expect(g.w.get(foe, .health).?.hp >= foe_hp0);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.knockup));

    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expectEqual(@as(f32, 0), h.kit.dyn.f[0]);
    var saw_w_field = false;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 1) {
        saw_w_field = true;
    };
    try std.testing.expect(saw_w_field);
}

test "belveth E channels slashes with DR, lifesteal, and recast after 0.75s" {
    const g = try c.testDuel(.belveth);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    g.w.get(p, .health).?.hp -= 400;
    const hp_before = g.w.get(p, .health).?.hp;
    const heal_before = h.healing_done;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(h.kit.dyn.f[4] > 0);
    try std.testing.expect(damageMult(g, p, h, .physical) < 0.6);
    var saw_e_field = false;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 2) {
        saw_e_field = true;
    };
    try std.testing.expect(saw_e_field);

    // Recast before 0.75s does not cancel E
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.6);
    // Now elapsed >= 0.8s: recast ends E early
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expectEqual(@as(f32, 0), h.kit.dyn.f[4]);
    var e_field_after = false;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 2) {
        e_field_after = true;
    };
    try std.testing.expect(!e_field_after);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(p, .health).?.hp > hp_before);
    try std.testing.expect(h.healing_done > heal_before);
}

test "belveth R consumes Void Coral for True Form, explosion, and passive true dmg" {
    const g = try c.testDuel(.belveth);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    // Cannot cast R without Void Coral
    try std.testing.expect(!canCast(g, p, h, 3, null));

    // Kill foe to drop Void Coral (slot 3 field)
    g.w.get(foe, .health).?.hp = 10;
    g.hit(.{ .src = p, .dst = foe, .amount = 200, .dtype = .true_damage });
    c.runSim(g, 0.1);
    try std.testing.expect(h.kit.dyn.f[7] > 0);
    try std.testing.expectEqual(@as(u16, 2), h.kit.dyn.perm_u);
    var saw_coral_field = false;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(p) and f.slot == 3) {
        saw_coral_field = true;
    };
    try std.testing.expect(saw_coral_field);

    // Place a second enemy hero in explosion radius to verify true damage
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe2, .{ .x = 6580, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const foe2_hp0 = g.w.get(foe2, .health).?.hp;
    const max_hp0 = g.w.get(p, .health).?.max;

    g.command(p, .{ .cast = .{ .slot = 3, .at = h.kit.dyn.pt[0] } });
    c.runSim(g, 0.25);
    var saw_r_tele = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == r_radius) {
        saw_r_tele = true;
    };
    try std.testing.expect(saw_r_tele);
    try std.testing.expect(h.kit.dyn.f[11] > 0);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[4]);
    try std.testing.expectEqual(foe2_hp0, g.w.get(foe2, .health).?.hp);

    c.runSim(g, 0.90);
    try std.testing.expect(h.kit.dyn.f[8] > 30.0);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[4]);
    try std.testing.expectEqual(@as(f32, 50.0), extraRange(h));
    try std.testing.expect(g.w.get(p, .health).?.max > max_hp0);
    try std.testing.expect(g.w.get(foe2, .health).?.hp < foe2_hp0);

    // Consecutive basic attacks stack R passive true damage on foe2
    g.teleport(p, .{ .x = 6500, .y = 7000 });
    g.tick();
    g.command(p, .{ .attack = foe2 });
    c.runSim(g, 0.75);
    g.command(p, .stop);
    try std.testing.expect(h.kit.dyn.u[2] >= 2);
}

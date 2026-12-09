//! Vi (蔚) — 皮城执法官. Clean-room implementation from docs/wiki/vi.md.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

pub const def: c.data.HeroDef = .{
    .name = "蔚",
    .title = "皮城执法官",
    .role = "近战 · 战士/刺客",
    .lore = "双拳撼碎铁壁的皮城执法官，越战越勇，一往无前。",
    .passive = .{ "能量壁垒", "每隔 18/12/6 秒获得最大生命 15% 的护盾（受英雄或野怪伤害或施放技能触发）" },
    .base = .{ .hp = 655, .mp = 0, .hp_regen = 1.8, .mp_regen = 0, .ad = 65, .armor = 34, .mr = 32, .attack_speed = 0.68, .ms = 340, .range = 150 },
    .per = .{ .hp = 105, .mp = 0, .hp_regen = 0.16, .mp_regen = 0, .ad = 4.0, .armor = 4.4, .mr = 2.05, .as_pct = 0.03 },
    .projectile_speed = 0,
    .abilities = .{
        .{
            .style = .dash_strike,
            .windup = 0,
            .recover = 0.15,
            .name = "爆裂护拳",
            .desc = "蓄力 0–1.3 秒后向前冲刺 100–675 码并穿越地形，击飞沿途敌人并叠加一层爆裂重拳",
            .kind = .special,
            .cd = 12,
            .cd_per = 2,
            .mana = 0,
            .dmg = 55,
            .dmg_per = 25,
            .ad = 0.75,
            .dtype = .physical,
            .range = q_max_range,
            .radius = q_width,
            .speed = q_dash_speed,
            .cc = .knockup,
            .cc_amt = 1,
            .cc_dur = q_knockup_dur,
        },
        .{
            .style = .buff_haste,
            .windup = 0,
            .recover = 0,
            .name = "爆裂重拳",
            .desc = "被动：每第 3 次攻击或技能命中削减目标 20–40% 护甲 3 秒，造成目标当前生命 4–10% 额外物伤并获 30–50% 攻速",
            .kind = .self_buff,
            .cd = 0,
            .mana = 0,
        },
        .{
            .style = .arc_slash,
            .windup = 0,
            .recover = 0,
            .name = "动次打次",
            .desc = "重置普攻并强化下次攻击：造成额外穿透物伤并波及目标身后 300 码扇形，均可触发爆裂重拳",
            .kind = .special,
            .cd = 12,
            .cd_per = 2,
            .mana = 0,
            .dmg = 10,
            .dmg_per = 20,
            .ad = 0.35,
            .ap = 0.40,
            .dtype = .physical,
            .range = e_cone_range,
            .radius = e_cone_half_angle,
        },
        .{
            .style = .ult_control,
            .windup = 0.10,
            .recover = 0.15,
            .name = "锁敌先机",
            .desc = "不可阻挡且无敌地冲向 600 码内敌方目标，击飞沿途敌人；抵达后击飞目标 0.75–1.75 秒并重砸造成高额物伤",
            .kind = .special,
            .cd = 120,
            .cd_per = 20,
            .mana = 0,
            .dmg = 200,
            .dmg_per = 125,
            .ad = 1.40,
            .dtype = .physical,
            .range = r_range,
            .radius = 180,
            .speed = r_speed,
            .cc = .knockup,
            .cc_amt = 1,
            .cc_dur = 0.75,
        },
    },
    .visual_base = .brawl,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .sundered_sky, .steraks_gage, .deaths_dance, .black_cleaver },
};

// DynState layout (all below f[11]/u[7]):
// f[0] = passive Energy Barrier CD
// f[1] = Q charge elapsed time
// f[2] = Q saved full CD
// f[3..5] = W stack timers for ent[0..2]
// f[6] = W attack speed buff remaining time
// f[7] = E empowered attack remaining time
// f[8] = R flight remaining timer
// f[9] = R stored slam damage
// f[10] = Q stored dash damage
// u[0] = Q charging flag (0/1)
// u[1..3] = W stack counts for ent[0..2]
// u[4] = W AS buff rank
// u[5] = E empowered flag (0/1)
// u[6] = R active rank (0 = inactive, 1..3 = active)
// u[7] = Q active dash flag (0/1)
// ent[0..2] = W tracked targets
// ent[3] = R target
// pt[0] = Q aimed cursor
// pt[1] = Q dash previous sweep pos
// pt[2] = Q dash origin pos

const p_shield_pct: f32 = 0.15;
const p_shield_dur: f32 = 3.0;
const q_max_charge: f32 = 1.3;
const q_min_range: f32 = 100.0;
const q_max_range: f32 = 675.0;
const q_width: f32 = 110.0;
const q_dash_speed: f32 = 1600.0;
const q_knockup_dur: f32 = 0.35;
const q_knockback: f32 = 85.0;
const w_stack_dur: f32 = 4.0;
const w_buff_dur: f32 = 3.0;
const w_shred_table = [5]f32{ 0.20, 0.25, 0.30, 0.35, 0.40 };
const w_pct_table = [5]f32{ 0.04, 0.055, 0.07, 0.085, 0.10 };
const w_as_table = [5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 };
const e_buff_dur: f32 = 6.0;
const e_extra_range: f32 = 50.0;
const e_cone_range: f32 = 300.0;
const e_cone_half_angle: f32 = 0.60;
const e_ad_table = [5]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 };
const r_range: f32 = 600.0;
const r_speed: f32 = 1350.0;
const r_knockup_table = [3]f32{ 0.75, 1.25, 1.75 };

pub fn passiveCd(level: u8) f32 {
    if (level >= 13) return 6.0;
    if (level >= 7) return 12.0;
    return 18.0;
}

fn triggerPassiveShield(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) return;
    const st = g.w.get(e, .stats) orelse return;
    d.f[0] = passiveCd(h.level);
    c.effect.shieldUnit(g, e, st.hp * p_shield_pct, p_shield_dur);
}

fn findWSlot(d: *c.kits.DynState, target: Entity) ?usize {
    for (0..3) |i| {
        if (d.u[1 + i] > 0 and d.ent[i].eql(target)) return i;
    }
    return null;
}

fn allocWSlot(d: *c.kits.DynState) usize {
    for (0..3) |i| {
        if (d.u[1 + i] == 0 or d.ent[i].isNone()) return i;
    }
    var min_i: usize = 0;
    for (1..3) |i| {
        if (d.f[3 + i] < d.f[3 + min_i]) min_i = i;
    }
    return min_i;
}

fn setWMarkBuff(g: *Game, src: Entity, dst: Entity, stacks: u8) void {
    const bs = g.w.get(dst, .buffs) orelse return;
    const val: f32 = @floatFromInt(stacks);
    for (&bs.list) |*b| {
        if (b.kind == .stats and b.src.eql(src) and b.stats.armor == 0 and b.value >= 0.5 and b.value <= 2.5) {
            b.value = val;
            b.time = w_stack_dur;
            b.dur = w_stack_dur;
            return;
        }
    }
    bs.add(.{ .kind = .stats, .value = val, .time = w_stack_dur, .dur = w_stack_dur, .src = src });
}

fn clearWMarkBuff(g: *Game, src: Entity, dst: Entity) void {
    const bs = g.w.get(dst, .buffs) orelse return;
    var removed = false;
    for (&bs.list) |*b| {
        if (b.kind == .stats and b.src.eql(src) and b.stats.armor == 0 and b.value >= 0.5 and b.value <= 2.5) {
            b.* = .{};
            removed = true;
        }
    }
    if (removed) bs.settle();
}

fn applyWShredBuff(g: *Game, src: Entity, dst: Entity, shred_pct: f32) void {
    const bs = g.w.get(dst, .buffs) orelse return;
    const st = g.w.get(dst, .stats) orelse return;
    var old_shred: f32 = 0;
    var existing: ?*c.comp.Buff = null;
    for (&bs.list) |*b| {
        if (b.kind == .stats and b.src.eql(src) and b.stats.armor < 0) {
            old_shred = -b.stats.armor;
            existing = b;
            break;
        }
    }
    const base_armor = @max(0.0, st.armor + old_shred);
    const new_shred = -base_armor * shred_pct;
    if (existing) |ex| {
        ex.stats.armor = new_shred;
        ex.value = 5.0;
        ex.time = w_buff_dur;
        ex.dur = w_buff_dur;
    } else {
        bs.add(.{ .kind = .stats, .value = 5.0, .stats = .{ .armor = new_shred }, .time = w_buff_dur, .dur = w_buff_dur, .src = src });
    }
}

fn applyWStack(g: *Game, src: Entity, h: *c.comp.Hero, st: c.data.Stats, dst: Entity) void {
    if (h.rank[1] == 0) return;
    const tu = g.aliveUnit(dst) orelse return;
    if (tu.kind.structure()) return;
    const d = c.dyn(h);
    const idx = findWSlot(d, dst) orelse allocWSlot(d);
    d.ent[idx] = dst;
    d.u[1 + idx] +|= 1;
    d.f[3 + idx] = w_stack_dur;
    if (d.u[1 + idx] < 3) {
        setWMarkBuff(g, src, dst, d.u[1 + idx]);
        return;
    }

    // 3rd stack: pop Denting Blows.
    d.u[1 + idx] = 0;
    d.f[3 + idx] = 0;
    d.ent[idx] = .none;
    clearWMarkBuff(g, src, dst);

    const r_idx = c.rankIdx(h.rank[1], 5);
    if (g.w.get(dst, .health)) |thp| {
        const bonus_dmg = thp.hp * w_pct_table[r_idx];
        if (bonus_dmg > 0) {
            g.hit(.{ .src = src, .dst = dst, .amount = bonus_dmg, .dtype = .physical, .flags = .{ .proc = true }, .style = .buff_haste });
        }
    }
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = c.dirTo(c.posOf(g, src), c.posOf(g, dst)).angle(), .radius = 120.0, .a = &def.abilities[1], .src = src } });
    applyWShredBuff(g, src, dst, w_shred_table[r_idx]);
    d.f[6] = w_buff_dur;
    d.u[4] = h.rank[1];
    d.f[0] = @max(0.0, d.f[0] - 3.0);
    _ = st;
}

fn releaseQ(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) return;
    const elapsed = d.f[1];
    const saved_cd = d.f[2];
    const cursor = d.pt[0];
    d.u[0] = 0;
    d.f[1] = 0;
    d.f[2] = 0;
    h.cd[0] = saved_cd;
    h.cd_max[0] = saved_cd;

    const frac = std.math.clamp(elapsed / q_max_charge, 0.0, 1.0);
    const dash_range = q_min_range + (q_max_range - q_min_range) * frac;
    const start = c.posOf(g, e);
    if (!c.effect.dashUnit(g, e, .{
        .cursor = cursor,
        .range = dash_range,
        .min_dist = dash_range,
        .speed = q_dash_speed,
        .slot = 0,
        .wall_mode = .cross_if_landable,
    })) return;

    const m = g.w.get(e, .mover) orelse return;
    const end = start.add(m.dash_vel.mul(m.dash_t));
    const delta = end.sub(start);
    const a = &def.abilities[0];
    const st = g.w.get(e, .stats).?.*;
    d.u[7] = 1;
    d.pt[1] = start;
    d.pt[2] = start;
    d.f[10] = a.damage(@max(1, h.rank[0]), st);
    g.emit(.{ .area = .{ .p = start, .dir = delta.angle(), .radius = q_width, .a = a, .src = e } });
}

fn findRTarget(g: *Game, e: Entity, pos: Vec2, cursor: Vec2) Entity {
    const team = c.teamOf(g, e);
    var best_hero: Entity = .none;
    var best_cursor_d: f32 = std.math.floatMax(f32);
    var fallback_hero: Entity = .none;
    var fallback_d: f32 = std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        const fu = g.aliveUnit(fe) orelse continue;
        if (!g.targetable(fe, team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        const dist_edge = fp.dist(pos) - fu.radius;
        if (dist_edge > r_range) continue;
        const cd = fp.dist(cursor);
        if (cd <= 280.0 and cd < best_cursor_d) {
            best_cursor_d = cd;
            best_hero = fe;
        }
        if (dist_edge < fallback_d) {
            fallback_d = dist_edge;
            fallback_hero = fe;
        }
    }
    if (!best_hero.isNone()) return best_hero;
    if (!fallback_hero.isNone()) return fallback_hero;
    return c.nearestEnemy(g, e, pos, r_range);
}

fn eBonusDamage(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const r_idx = c.rankIdx(h.rank[2], 5);
    const base: f32 = 10.0 + 20.0 * @as(f32, @floatFromInt(r_idx));
    return base + e_ad_table[r_idx] * st.ad + 0.40 * st.ap;
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[6] > 0) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0) {
            d.f[6] = 0;
            d.u[4] = 0;
        }
    }
    if (d.f[7] > 0) {
        d.f[7] -= c.dt;
        if (d.f[7] <= 0) {
            d.f[7] = 0;
            d.u[5] = 0;
        }
    }
    for (0..3) |i| {
        if (d.f[3 + i] > 0) {
            d.f[3 + i] -= c.dt;
            if (d.f[3 + i] <= 0) {
                if (!d.ent[i].isNone()) clearWMarkBuff(g, e, d.ent[i]);
                d.f[3 + i] = 0;
                d.u[1 + i] = 0;
                d.ent[i] = .none;
            }
        }
    }

    // Q charge tick.
    if (d.u[0] == 1) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) {
            d.u[0] = 0;
            d.f[1] = 0;
            const half_cd = d.f[2] * 0.5;
            d.f[2] = 0;
            h.cd[0] = half_cd;
            h.cd_max[0] = half_cd;
            return;
        };
        d.f[1] += c.dt;
        if (d.f[1] >= q_max_charge) releaseQ(g, e, h);
    }

    // Q dash collision sweep along Vi's current flight segment.
    if (d.u[7] == 1) {
        const pos = g.w.get(e, .pos);
        const m = g.w.get(e, .mover);
        const still_dashing = m != null and m.?.dash_t > 0 and m.?.dash_slot == 0;
        if (pos) |p_now| {
            const seg_start = d.pt[1];
            const seg_delta = p_now.p.sub(seg_start);
            const seg_len = seg_delta.len();
            if (seg_len >= 1.0) {
                const team = c.teamOf(g, e);
                const st = g.w.get(e, .stats).?.*;
                const targets = c.effect.queryRect(g, e, team, seg_start, seg_delta.angle(), seg_len, q_width, .{});
                for (targets.slice()) |dst| {
                    if (c.kits.realmIsolated(g, e, dst)) continue;
                    if (g.w.get(dst, .buffs)) |ob| if (ob.has(.knockup)) continue;
                    triggerPassiveShield(g, e, h);
                    g.hit(.{ .src = e, .dst = dst, .amount = d.f[10], .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
                    _ = c.effect.applyCc(g, e, dst, .knockup, q_knockup_dur, 1.0);
                    c.kits.displace(g, dst, d.pt[2], q_knockback);
                    applyWStack(g, e, h, st, dst);
                }
                d.pt[1] = p_now.p;
            }
        }
        if (!still_dashing) {
            d.u[7] = 0;
            d.f[10] = 0;
        }
    }

    // R unstoppable dash flight toward locked target.
    if (d.u[6] > 0) {
        const tgt = d.ent[3];
        if (g.aliveUnit(tgt) == null) {
            g.fields.clearSlot(g, e, 3);
            d.u[6] = 0;
            d.f[8] = 0;
            d.ent[3] = .none;
            return;
        }
        const pos = g.w.get(e, .pos) orelse return;
        const tpos = c.posOf(g, tgt);
        const delta = tpos.sub(pos.p);
        const dist = delta.len();
        const step = r_speed * c.dt;
        pos.face = delta.angle();
        if (dist > step) {
            pos.p = c.kits.clampPos(g, e, pos.p.add(delta.norm().mul(step)));
        } else {
            pos.p = c.kits.clampPos(g, e, tpos);
        }

        // Knock up any enemies along the R path.
        const path_hits = c.effect.queryCircle(g, e, c.teamOf(g, e), pos.p, 120.0, .{ .exclude = tgt });
        for (path_hits.slice()) |other| {
            if (g.w.get(other, .buffs)) |ob| {
                if (!ob.has(.knockup)) {
                    _ = c.effect.applyCc(g, e, other, .knockup, 0.50, 1.0);
                    c.kits.displace(g, other, pos.p, 110.0);
                    g.fx(c.posOf(g, other), .{ .kind = .burst, .dur = 0.22, .radius = 110.0, .color = def.abilities[3].color });
                    triggerPassiveShield(g, e, h);
                }
            }
        }

        d.f[8] -= c.dt;
        if (pos.p.dist(tpos) <= 95.0 or d.f[8] <= 0) {
            g.fields.clearSlot(g, e, 3);
            const rank = d.u[6];
            const dmg = d.f[9];
            d.u[6] = 0;
            d.f[8] = 0;
            d.f[9] = 0;
            d.ent[3] = .none;
            pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
            const ku_dur = r_knockup_table[c.rankIdx(rank, 3)];
            g.emit(.{ .area = .{ .p = tpos, .dir = pos.face, .radius = 180.0, .a = &def.abilities[3], .src = e } });
            g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_control });
            _ = c.effect.applyCc(g, e, tgt, .knockup, ku_dur, 1.0);
            triggerPassiveShield(g, e, h);
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        }
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[0] == 1) s.ms *= 0.85;
    if (d.f[6] > 0 and d.u[4] > 0) {
        s.as_pct += w_as_table[c.rankIdx(d.u[4], 5)];
    }
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    const d = c.dynConst(h);
    return if (d.u[5] == 1 and d.f[7] > 0) e_extra_range else 0;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).u[6] > 0;
}

pub fn onIncomingCc(g: *const Game, dst: Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    _ = g;
    _ = dst;
    _ = cc;
    return c.dynConst(h).u[6] > 0;
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = max_hp;
    _ = dealt;
    _ = dtype;
    const hp = g.w.get(e, .health) orelse return;
    if (hp.last_src.isNone()) return;
    const su = g.w.get(hp.last_src, .unit) orelse return;
    if (su.kind == .hero or su.kind.wild()) triggerPassiveShield(g, e, h);
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    _ = h;
    _ = slot;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    const d = c.dynConst(h);
    return d.u[5] == 1 and d.f[7] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dynConst(h);
    if (d.u[5] != 1 or d.f[7] <= 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    return .{ .bonus = eBonusDamage(h, st.*), .hit_style = .arc_slash };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const st = (g.w.get(e, .stats) orelse return).*;
    applyWStack(g, e, h, st, target);

    const d = c.dyn(h);
    if (d.u[5] == 1 and d.f[7] > 0) {
        d.u[5] = 0;
        d.f[7] = 0;
        const pos = c.posOf(g, e);
        const tpos = c.posOf(g, target);
        const dir = c.dirTo(pos, tpos);
        const angle = dir.angle();
        const total_dmg = st.ad + eBonusDamage(h, st);
        const cone_targets = c.effect.queryCone(g, e, c.teamOf(g, e), tpos, angle, e_cone_range, e_cone_half_angle, .{ .exclude = target });
        g.emit(.{ .area = .{ .p = tpos, .dir = angle, .radius = e_cone_range, .a = &def.abilities[2], .src = e } });
        triggerPassiveShield(g, e, h);
        for (cone_targets.slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = total_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .arc_slash });
            applyWStack(g, e, h, st, dst);
        }
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 1) return false;
    if (slot == 3) {
        const pos = c.posOf(g, e);
        const cur = cursor orelse pos;
        return !findRTarget(g, e, pos, cur).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 0) return false;
    const d = c.dyn(h);
    if (d.u[0] != 1) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
    d.pt[0] = cursor;
    releaseQ(g, e, h);
    return true;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[0] == 1) d.pt[0] = p;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            d.u[0] = 1;
            d.f[1] = 0;
            d.f[2] = ctx.h.cd[0];
            d.pt[0] = ctx.cursor;
            ctx.h.cd[0] = 0;
        },
        2 => {
            d.u[5] = 1;
            d.f[7] = e_buff_dur;
            if (ctx.g.w.get(ctx.e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        3 => {
            const pos = c.posOf(ctx.g, ctx.e);
            const tgt = findRTarget(ctx.g, ctx.e, pos, ctx.cursor);
            if (tgt.isNone()) {
                ctx.h.cd[3] = 0;
                return;
            }
            const tpos = c.posOf(ctx.g, tgt);
            const dist = pos.dist(tpos);
            d.u[6] = @max(1, ctx.spell.rank);
            d.ent[3] = tgt;
            d.f[8] = @max(0.20, dist / r_speed + 0.10);
            d.f[9] = ctx.dmg;
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .unstoppable, .value = 1, .time = d.f[8] + 0.15 });
            }
            if (ctx.g.fields.spawnTether(ctx.e, tgt, c.teamOf(ctx.g, ctx.e), pos, 0, d.f[8] + 0.25, 0, .physical)) |ti| {
                ctx.g.fields.list[ti].slot = 3;
                ctx.g.fields.list[ti].resolve_pull = false;
                ctx.g.fields.list[ti].follow_owner = true;
            }
            ctx.g.fx(tpos, .{
                .kind = .telegraph_ring,
                .dur = d.f[8],
                .radius = 180.0,
                .team = c.teamOf(ctx.g, ctx.e),
                .color = ctx.spell.def.color,
            });
        },
        else => {},
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        0 => if (d.u[0] == 1) blk: {
            if (d.f[1] >= 0.55 or dist <= 220.0) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.15)) } });
                break :blk true;
            }
            break :blk false;
        } else if (dist <= q_max_range) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.15)) } });
            break :blk true;
        } else false,
        1 => false,
        2 => if (dist <= ctx.st.range + 110.0) blk: {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            break :blk true;
        } else false,
        3 => if (dist <= r_range and (ctx.ehp.hp < ctx.ehp.max * 0.80 or dist > ctx.st.range + 150.0) and ctx.p.dist(tp) <= r_range + 65.0) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            break :blk true;
        } else false,
        else => false,
    };
}

test "vi P energy barrier grants 15% max HP shield on hero hit and scales CD by level" {
    const g = try c.testDuel(.vi);
    defer g.destroy();

    try std.testing.expectEqual(@as(f32, 18.0), passiveCd(1));
    try std.testing.expectEqual(@as(f32, 12.0), passiveCd(7));
    try std.testing.expectEqual(@as(f32, 6.0), passiveCd(13));

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const max_hp = g.w.get(p, .stats).?.hp;
    g.hit(.{ .src = foe, .dst = p, .amount = 50, .dtype = .physical, .flags = .{ .basic = true } });
    c.runSim(g, 0.05);

    const hp = g.w.get(p, .health).?;
    try std.testing.expectApproxEqAbs(max_hp * 0.15, hp.shield, 1.0);
    const cd_now = c.dynConst(g.w.get(p, .hero).?).f[0];
    try std.testing.expect(cd_now > 5.0 and cd_now <= 6.0);

    // Passive CD ticks down out of combat.
    c.runSim(g, 6.1);
    try std.testing.expectEqual(@as(f32, 0.0), c.dynConst(g.w.get(p, .hero).?).f[0]);
}

test "vi Q vault breaker tap vs full charge, knockup, W stack, and flash redirect" {
    const g = try c.testDuel(.vi);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);

    // Tap Q (short dash ~100 units).
    const start0 = c.posOf(g, p);
    g.teleport(foe, start0.add(.{ .x = 120, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = start0.add(.{ .x = 800, .y = 0 }) } });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 0, .at = start0.add(.{ .x = 800, .y = 0 }) } });
    c.runSim(g, 0.20);

    const dist_tap = c.posOf(g, p).dist(start0);
    try std.testing.expect(dist_tap >= 75.0 and dist_tap <= 200.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(g.w.get(p, .hero).?).u[1]);
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);

    // Wait Q CD (4s at rank 5) and test full charge + flash redirect.
    c.runSim(g, 4.2);
    const mid = c.posOf(g, p);
    const flank = mid.add(.{ .x = 120, .y = 120 });
    g.teleport(foe, flank.add(.{ .x = 450, .y = 0 }));
    g.tick();

    const hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = mid.add(.{ .x = 600, .y = 0 }) } });
    c.runSim(g, 0.20);
    g.command(p, .{ .blink = flank });
    g.command(p, .{ .aim = flank.add(.{ .x = 700, .y = 0 }) });
    c.runSim(g, 1.60); // auto-releases at 1.3s and completes 675 dash

    try std.testing.expect(c.posOf(g, p).x > flank.x + 350.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp1);
}

test "vi W denting blows 3-hit procs %HP dmg, 40% armor shred, and 50% AS buff" {
    const g = try c.testDuel(.vi);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6510, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const armor_before = g.w.get(foe, .stats).?.armor;
    const as_before = g.w.get(p, .stats).?.as_pct;

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5); // 1st attack lands -> W stack 1 marker buff active
    var saw_w1_mark = false;
    for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(p) and bx.stats.armor == 0 and @abs(bx.value - 1.0) < 0.02) {
            saw_w1_mark = true;
        }
    }
    try std.testing.expect(saw_w1_mark);

    c.runSim(g, 2.5); // 3+ basic attacks land
    g.command(p, .stop);

    const armor_after = g.w.get(foe, .stats).?.armor;
    const as_after = g.w.get(p, .stats).?.as_pct;
    try std.testing.expectApproxEqAbs(armor_before * 0.60, armor_after, 2.0);
    try std.testing.expectApproxEqAbs(as_before + 0.50, as_after, 0.02);

    // Buff & shred expire after 3s.
    c.runSim(g, 3.2);
    try std.testing.expectApproxEqAbs(armor_before, g.w.get(foe, .stats).?.armor, 1.5);
    try std.testing.expectApproxEqAbs(as_before, g.w.get(p, .stats).?.as_pct, 0.02);
}

test "vi E relentless force resets AA, cleaves behind target, and applies W stack" {
    const g = try c.testDuel(.vi);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    const behind = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6720, .y = 7000 }, .prev = .{ .x = 6720, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = c.comp.Health{ .hp = 1000, .max = 1000 },
        .stats = c.data.Stats{ .hp = 1000 },
    });
    g.tick();
    c.runSim(g, 0.05);

    // Put basic attack on cooldown, then cast E to verify reset.
    g.w.get(p, .attack).?.cd = 0.8;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expect(g.w.get(p, .attack).?.cd <= 0);
    try std.testing.expectEqual(@as(f32, e_extra_range), extraRange(g.w.get(p, .hero).?));

    const bhp0 = g.w.get(behind, .health).?.hp;
    const fhp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.35);
    g.command(p, .stop);

    try std.testing.expect(g.w.get(foe, .health).?.hp < fhp0);
    try std.testing.expect(g.w.get(behind, .health).?.hp < bhp0);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(g.w.get(p, .hero).?).u[1]);
}

test "vi R cease and desist is untargetable in flight, knocks up path, and slams target" {
    const g = try c.testDuel(.vi);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    const mid_minion = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = c.comp.Health{ .hp = 1000, .max = 1000 },
        .stats = c.data.Stats{ .hp = 1000 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    c.runSim(g, 0.05);

    const foe_hp0 = g.w.get(foe, .health).?.hp;
    const foe_st = g.w.get(foe, .stats).?.*;
    const p_st = g.w.get(p, .stats).?.*;
    const expected_dmg = c.combat.mitigate(450.0 + 1.40 * p_st.ad, .physical, p_st, foe_st);

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.15);
    // Untargetable during R flight, with telegraph_ring & slot-3 tether active.
    try std.testing.expect(c.kits.untargetable(g, p));
    var saw_r_ring = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 180.0) {
        saw_r_ring = true;
    };
    try std.testing.expect(saw_r_ring);
    var saw_r_tether = false;
    for (g.fields.list) |fld| if (fld.kind == .tether and fld.owner.eql(p) and fld.slot == 3) {
        saw_r_tether = true;
    };
    try std.testing.expect(saw_r_tether);

    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(mid_minion, .buffs).?.has(.knockup));
    c.runSim(g, 0.30);
    try std.testing.expect(!c.kits.untargetable(g, p));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    var tether_cleared = true;
    for (g.fields.list) |fld| if (fld.kind == .tether and fld.owner.eql(p) and fld.slot == 3) {
        tether_cleared = false;
    };
    try std.testing.expect(tether_cleared);
    const dealt = foe_hp0 - g.w.get(foe, .health).?.hp;
    try std.testing.expectApproxEqAbs(expected_dmg, dealt, 15.0);
}

test "vi aiCombo engages enemy in range" {
    const g = try c.testDuel(.vi);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    var st = g.w.get(p, .stats).?.*;
    const ehp = g.w.get(foe, .health).?;
    const casted = aiCombo(.{ .g = g, .e = p, .h = h, .st = &st, .p = c.posOf(g, p), .slot = 2, .a = &def.abilities[2], .tp = c.posOf(g, foe), .vel = .{}, .dist = 150.0, .ehp = ehp });
    try std.testing.expect(casted);
    c.runSim(g, 0.10);
    try std.testing.expect(h.cd[2] > 0);
}

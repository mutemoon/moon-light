//! Olaf (奥拉夫) — The Berserker: missing-HP AS/lifesteal, Q axe throw + pickup CD refund + armor shred, W shield + AS + AA reset, E true damage + HP refund on kill, R CC cleanse/immunity + bonus AD/MS.
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const style = @import("../../style.zig");

const f_miss_frac: usize = 0;
const f_axe_fly: usize = 1;
const f_axe_ttl: usize = 2;
const f_axe_elapsed: usize = 3;
const f_e_cost: usize = 4;
const f_e_win: usize = 5;
const f_r_timer: usize = 6;
const f_r_ext_used: usize = 7;
const f_r_ms_t: usize = 8;
const f_w_timer: usize = 9;

const u_axe_state: usize = 0; // 0=none, 1=flying, 2=on_ground
const u_axe_rank: usize = 1;
const u_r_ms_active: usize = 2;

const pt_axe_land: usize = 0;
const pt_axe_origin: usize = 1;

const ent_e_target: usize = 0;

pub const def: c.data.HeroDef = .{
    .name = "奥拉夫",
    .title = "狂战士",
    .role = "近战 · 战士 / 坦克",
    .lore = "来自弗雷尔卓德的狂怒战士，越是濒临死境便越加势不可挡。",
    .passive = .{ "狂战之怒", "随已损失生命值提升至多 50%–107.84% 攻速与 8%–27.67% 生命偷取（损失 70% 生命值达上限）" },
    .base = .{
        .hp = 645,
        .mp = 316,
        .hp_regen = 1.3,
        .mp_regen = 1.5,
        .ad = 68,
        .armor = 35,
        .mr = 32,
        .attack_speed = 0.694,
        .ms = 350,
        .range = 150,
    },
    .per = .{
        .hp = 119,
        .mp = 50,
        .hp_regen = 0.16,
        .mp_regen = 0.12,
        .ad = 4.7,
        .armor = 4.2,
        .mr = 2.05,
        .as_pct = 0.027,
    },
    .projectile_speed = 0,
    .abilities = .{
        .{
            .style = .bolt_phys,
            .windup = 0.25,
            .recover = 0.10,
            .name = "逆流",
            .desc = "投掷战斧造成物理伤害并减速 30%–50%（1–3 秒），削减英雄 20% 护甲 4 秒；拾取战斧将冷却缩减至 2–0 秒",
            .kind = .special,
            .cd = 9,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 50,
            .dtype = .physical,
            .range = 1000,
            .radius = 90,
            .speed = 1600,
        },
        .{
            .style = .buff_shield,
            .windup = 0,
            .recover = 0,
            .name = "残暴打击",
            .desc = "重置普攻并获得 40%–80% 攻速持续 5 秒，同时获得持续 2 秒的护盾",
            .kind = .special,
            .cd = 16,
            .cd_per = 1,
            .mana = 50,
        },
        .{
            .style = .cleave,
            .windup = 0.20,
            .recover = 0.05,
            .name = "鲁莽挥击",
            .desc = "消耗生命值对目标造成真实伤害，击杀目标时返还生命消耗；普攻减少冷却 1 秒（野怪 2 秒）",
            .kind = .special,
            .cd = 11,
            .cd_per = 1,
            .mana = 0,
            .dmg = 70,
            .dmg_per = 45,
            .ad = 0.50,
            .dtype = .true_damage,
            .range = 325,
        },
        .{
            .style = .ult_burst,
            .windup = 0,
            .recover = 0,
            .name = "诸神黄昏",
            .desc = "被动获 10/15/20 双抗；主动净化并免疫控制 3 秒，获额外攻击力与面朝敌方英雄移速，普攻或 E 命中英雄可延长至多 2 秒",
            .kind = .special,
            .cd = 100,
            .cd_per = 10,
            .mana = 100,
            .range = 2000,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_blade,
        .boots,
        .stridebreaker,
        .steelcaps,
        .sundered_sky,
        .steraks_gage,
        .deaths_dance,
        .spirit_visage,
    },
};

fn baseAdAtLevel(level: u8) f32 {
    const lv: f32 = @floatFromInt(level -| 1);
    return def.base.ad + def.per.ad * lv;
}

fn updateMissingHp(g: *const Game, e: Entity, h: *c.comp.Hero) void {
    const hp = g.w.get(e, .health) orelse return;
    c.dyn(h).f[f_miss_frac] = if (hp.max > 0) @max(0.0, (hp.max - hp.hp) / hp.max) else 0.0;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 50.0 + 5.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        1 => 50.0,
        2 => 0.0,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    // Passive: Berserker Rage (max at 70% missing HP)
    const ratio = std.math.clamp(d.f[f_miss_frac] / 0.70, 0.0, 1.0);
    s.as_pct += c.effect.levelLerp(h.level, 0.50, 1.0784) * ratio;
    s.lifesteal += c.effect.levelLerp(h.level, 0.08, 0.2767) * ratio;

    // R passive: bonus Armor and MR
    if (h.rank[3] > 0) {
        const r_idx = c.rankIdx(h.rank[3], 3);
        const resist = ([3]f32{ 10, 15, 20 })[r_idx];
        s.armor += resist;
        s.mr += resist;

        // R active: bonus AD and chase MS
        if (d.f[f_r_timer] > 0) {
            const flat_ad = ([3]f32{ 10, 20, 30 })[r_idx];
            s.ad += flat_ad + s.ad * 0.25;
            if (d.u[u_r_ms_active] == 1) {
                const ms_bonus = ([3]f32{ 0.20, 0.45, 0.70 })[r_idx];
                s.ms *= (1.0 + ms_bonus);
            }
        }
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = max_hp;
    _ = dealt;
    _ = dtype;
    updateMissingHp(g, e, h);
}

pub fn onIncomingCc(g: *const Game, dst: Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    _ = g;
    _ = dst;
    _ = cc;
    return c.dynConst(h).f[f_r_timer] > 0;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    _ = cursor;
    if (slot == 2) {
        const pos = c.posOf(g, e);
        return !c.nearestEnemy(g, e, pos, 325.0).isNone();
    }
    return true;
}

fn cleanseCc(b: *c.comp.Buffs) void {
    const cc_kinds = [_]c.comp.BuffKind{
        .slow,  .root,  .grounded, .silence, .disarm, .blind,
        .stun,  .knockup, .fear,   .charm,   .taunt,  .suppress,
        .polymorph,
    };
    for (cc_kinds) |k| b.remove(k);
}

fn activateR(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.f[f_r_timer] = 3.0;
    d.f[f_r_ext_used] = 0.0;
    d.f[f_r_ms_t] = 1.0;
    d.u[u_r_ms_active] = 0;
    if (g.w.get(e, .buffs)) |b| {
        cleanseCc(b);
        b.add(.{ .kind = .unstoppable, .value = 1.0, .time = 3.0 });
    }
    if (g.w.get(e, .unit)) |u| u.radius = 71.5;
}

fn extendR(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[f_r_timer] <= 0 or d.f[f_r_ext_used] >= 2.0) return;
    const add = @min(1.0, 2.0 - d.f[f_r_ext_used]);
    d.f[f_r_timer] += add;
    d.f[f_r_ext_used] += add;
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .unstoppable, .value = 1.0, .time = d.f[f_r_timer] });
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot != 3 or !c.abilities.ready(h, 3)) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    if (b.has(.stasis) or !c.effect.blocksCast(b)) return false;

    const sp = c.spellbook.resolveSlot(h, 3);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    h.mp -= manaCost(h, 3);
    h.cd[3] = sp.def.cooldown(sp.rank, st);
    h.cd_max[3] = h.cd[3];
    h.recall = 0;
    activateR(g, e, h);
    const face = if (g.w.get(e, .pos)) |p_comp| p_comp.face else 0;
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = c.posOf(g, e), .dir = face, .a = sp.def } });
    return true;
}

fn findETarget(g: *Game, e: Entity, pos: Vec2, cursor: Vec2) Entity {
    const my_team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > 325.0) continue;
        const d_cur = tp.dist(cursor);
        if (d_cur < best_score) {
            best_score = d_cur;
            best = r.e;
        }
    }
    return best;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    const u_rad: f32 = if (ctx.g.w.get(ctx.e, .unit)) |u| u.radius else 65.0;

    switch (ctx.slot) {
        0 => {
            // Q - Undertow
            const dir = c.dirTo(pos, ctx.cursor);
            const raw_dist = ctx.cursor.sub(pos).len();
            const throw_dist = std.math.clamp(raw_dist, 200.0, 1000.0);
            const land_p = ctx.g.nav.snap(pos.add(dir.mul(throw_dist)));
            const actual_dist = @max(1.0, land_p.dist(pos));
            const bonus_ad = @max(0.0, ctx.stats.ad - baseAdAtLevel(ctx.h.level));
            const q_dmg = ctx.dmg + bonus_ad;

            d.pt[pt_axe_land] = land_p;
            d.pt[pt_axe_origin] = pos;
            d.f[f_axe_fly] = actual_dist / 1600.0;
            d.f[f_axe_ttl] = @max(1.0, ctx.h.cd_max[0]);
            d.f[f_axe_elapsed] = 0.0;
            d.u[u_axe_state] = 1;
            d.u[u_axe_rank] = ctx.spell.rank;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);

            _ = c.projectile.spawnLinear(ctx.g, .{
                .src = ctx.e,
                .team = team,
                .start = pos.add(dir.mul(u_rad * 0.5)),
                .dir = dir,
                .speed = 1600.0,
                .range = actual_dist,
                .width = 90.0,
                .dmg = q_dmg,
                .dtype = .physical,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .vfx_slot = 0,
            });
        },
        1 => {
            // W - Tough It Out
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const as_bonus = 0.40 + 0.10 * @as(f32, @floatFromInt(r_idx));
            const base_shield = 10.0 + 30.0 * @as(f32, @floatFromInt(r_idx));
            d.f[f_w_timer] = 5.0;
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = 5.0 });
            }
            if (ctx.g.w.get(ctx.e, .health)) |hp| {
                const missing = @max(0.0, hp.max - hp.hp);
                const capped_missing = @min(missing, hp.max * 0.70);
                c.effect.shieldUnit(ctx.g, ctx.e, base_shield + 0.17 * capped_missing, 2.0);
            }
            if (ctx.g.w.get(ctx.e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        2 => {
            // E - Reckless Swing
            const target = findETarget(ctx.g, ctx.e, pos, ctx.cursor);
            if (target.isNone()) return;
            const tp = c.posOf(ctx.g, target);
            const dir = c.dirTo(pos, tp).angle();
            if (ctx.g.w.get(ctx.e, .pos)) |p_comp| p_comp.face = dir;
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const hp_cost = 28.0 + 18.0 * @as(f32, @floatFromInt(r_idx)) + 0.20 * ctx.stats.ad;
            if (ctx.g.w.get(ctx.e, .health)) |hp| {
                hp.hp = @max(1.0, hp.hp - hp_cost);
                updateMissingHp(ctx.g, ctx.e, ctx.h);
            }
            d.ent[ent_e_target] = target;
            d.f[f_e_cost] = hp_cost;
            d.f[f_e_win] = c.dt * 1.5;

            ctx.g.hit(.{
                .src = ctx.e,
                .dst = target,
                .amount = ctx.dmg,
                .dtype = .true_damage,
                .flags = .{ .ability = true, .proc = true },
                .style = ctx.spell.def.style,
            });
            ctx.g.fx(tp, .{ .kind = .sky_bolt, .dur = 0.26, .radius = 105.0, .color = style.vfx_pal.magenta });
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = dir, .radius = 150.0, .a = ctx.spell.def, .src = ctx.e } });
            if (ctx.g.w.get(target, .unit)) |tu| {
                if (tu.kind == .hero) extendR(ctx.g, ctx.e, ctx.h);
            }
        },
        3 => {
            // R - Ragnarok
            activateR(ctx.g, ctx.e, ctx.h);
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = dealt;
    const d = c.dynConst(h);
    if (!flags.ability or flags.proc or d.u[u_axe_state] != 1) return;
    const q_rank = if (d.u[u_axe_rank] > 0) d.u[u_axe_rank] else @max(1, h.rank[0]);
    const r_idx = c.rankIdx(q_rank, 5);

    // Bonus damage to jungle monsters
    if (tu.kind.wild()) {
        const monster_bonus = 20.0 + 15.0 * @as(f32, @floatFromInt(r_idx));
        g.hit(.{ .src = src, .dst = dst, .amount = monster_bonus, .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
    }

    // Distance-scaled slow (1–3s)
    const fly_dist = c.posOf(g, dst).dist(d.pt[pt_axe_origin]);
    const slow_dur = 1.0 + 2.0 * std.math.clamp(fly_dist / 1000.0, 0.0, 1.0);
    const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
    _ = c.effect.applyCc(g, src, dst, .slow, slow_dur, slow_amt);

    // 20% Armor reduction for 4s on enemy heroes
    if (tu.kind == .hero) {
        if (g.w.get(dst, .buffs)) |db| {
            var found = false;
            for (&db.list) |*x| {
                if (x.kind == .stats and x.src.eql(src) and x.stats.armor < 0) {
                    x.time = 4.0;
                    found = true;
                    break;
                }
            }
            if (!found) {
                if (g.w.get(dst, .stats)) |dst_st| {
                    db.add(.{ .kind = .stats, .stats = .{ .armor = -dst_st.armor * 0.20 }, .time = 4.0, .src = src });
                }
            }
        }
    }
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const tu = g.w.get(target, .unit) orelse return;
    const cdr: f32 = if (tu.kind.wild()) 2.0 else 1.0;
    h.cd[2] = @max(0.0, h.cd[2] - cdr);
    if (tu.kind == .hero) extendR(g, e, h);
}

pub fn onKill(g: *Game, killer: Entity, kh: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    _ = victim_kind;
    const d = c.dyn(kh);
    if (d.f[f_e_win] > 0 and victim.eql(d.ent[ent_e_target])) {
        _ = c.effect.healUnit(g, killer, killer, d.f[f_e_cost]);
        d.ent[ent_e_target] = .none;
        d.f[f_e_win] = 0.0;
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    updateMissingHp(g, e, h);
    const d = c.dyn(h);

    // Decay E kill heal window at end of tick
    if (d.f[f_e_win] > 0) {
        d.f[f_e_win] = @max(0.0, d.f[f_e_win] - c.dt);
        if (d.f[f_e_win] <= 0) d.ent[ent_e_target] = .none;
    }

    // W attack speed timer
    if (d.f[f_w_timer] > 0) {
        d.f[f_w_timer] = @max(0.0, d.f[f_w_timer] - c.dt);
    }

    // Q axe flight & pickup
    if (d.u[u_axe_state] == 1) {
        d.f[f_axe_fly] -= c.dt;
        if (d.f[f_axe_fly] <= 0) {
            d.u[u_axe_state] = 2;
            d.f[f_axe_elapsed] = 0.0;
            const ttl = @max(0.5, d.f[f_axe_ttl]);
            const dir_ang = c.dirTo(d.pt[pt_axe_origin], d.pt[pt_axe_land]).angle();
            g.emit(.{ .area = .{ .p = d.pt[pt_axe_land], .dir = dir_ang, .radius = 90.0, .a = &def.abilities[0], .src = e } });
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), d.pt[pt_axe_land], 60.0, ttl, 0, 0, .physical)) |idx| {
                g.fields.list[idx].slot = 0;
                g.fields.list[idx].dir = dir_ang;
            }
        }
    } else if (d.u[u_axe_state] == 2) {
        d.f[f_axe_ttl] -= c.dt;
        d.f[f_axe_elapsed] += c.dt;
        if (d.f[f_axe_ttl] <= 0) {
            d.u[u_axe_state] = 0;
            g.fields.clearSlot(g, e, 0);
        } else if (c.posOf(g, e).dist(d.pt[pt_axe_land]) <= 150.0) {
            const new_cd = @max(0.0, 2.0 - d.f[f_axe_elapsed]);
            h.cd[0] = @min(h.cd[0], new_cd);
            d.u[u_axe_state] = 0;
            g.fields.clearSlot(g, e, 0);
        }
    }

    // R active duration & directional chase MS
    if (d.f[f_r_timer] > 0) {
        d.f[f_r_timer] = @max(0.0, d.f[f_r_timer] - c.dt);
        if (d.f[f_r_ms_t] > 0) {
            d.f[f_r_ms_t] = @max(0.0, d.f[f_r_ms_t] - c.dt);
            const my_pos = g.w.get(e, .pos) orelse return;
            const my_team = c.teamOf(g, e);
            const face_dir = Vec2.fromAngle(my_pos.face);
            var facing_foe = false;
            for (g.heroes[1 - my_team]) |fe| {
                if (!g.aimable(fe, my_team) or c.kits.realmIsolated(g, e, fe)) continue;
                const fp = c.posOf(g, fe);
                const dist = fp.dist(my_pos.p);
                if (dist <= 2000.0 and (dist < 50.0 or face_dir.dot(c.dirTo(my_pos.p, fp)) > 0.0)) {
                    facing_foe = true;
                    break;
                }
            }
            d.u[u_r_ms_active] = if (facing_foe) 1 else 0;
        } else {
            d.u[u_r_ms_active] = 0;
        }
        if (d.f[f_r_timer] <= 0) {
            d.u[u_r_ms_active] = 0;
            if (g.w.get(e, .unit)) |u| u.radius = 65.0;
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= 950.0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        1 => if (dist <= st.range + 180.0 and (my_hp.hp < my_hp.max * 0.92 or ehp.hp < ehp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= 325.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => {
            const cc_blocked = if (g.w.get(e, .buffs)) |b| c.effect.blocksMove(b) else false;
            if (dist <= 650.0 and (my_hp.hp < my_hp.max * 0.75 or ehp.hp < ehp.max * 0.70 or (c.dynConst(h).f[f_r_timer] <= 0 and cc_blocked))) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

// ----------------------------------------------------------------------- tests

fn setupDummy(g: *Game, foe: Entity, p: Vec2) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, p);
    g.tick();
    c.runSim(g, 0.05);
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const fh = g.w.get(foe, .hero).?;
    fh.mp = g.w.get(foe, .stats).?.mp;
}

test "olaf passive grants AS and lifesteal scaling up to 70% missing HP" {
    const g = try c.testDuel(.olaf);
    defer g.destroy();
    const p = g.player;
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const full_st = g.w.get(p, .stats).?.*;
    const hp = g.w.get(p, .health).?;

    // Drop to 30% HP (70% missing) -> hits passive cap
    hp.hp = hp.max * 0.30;
    c.runSim(g, 0.05);
    const low_st = g.w.get(p, .stats).?.*;

    try std.testing.expect(low_st.as_pct > full_st.as_pct + 0.90);
    try std.testing.expect(low_st.lifesteal > full_st.lifesteal + 0.24);
}

test "olaf Q throws axe, slows, shreds 20% armor, and pickup reduces CD to <= 2s" {
    const g = try c.testDuel(.olaf);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, .{ .x = 6850, .y = 7000 });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const foe_armor0 = g.w.get(foe, .stats).?.armor;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.75);

    // Enemy took damage, is slowed, and lost 20% armor; pickup field spawned on ground
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(foe, .stats).?.armor < foe_armor0 * 0.85);
    try std.testing.expect(h.cd[0] > 4.0);
    var saw_q_field = false;
    for (g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.slot == 0 and fld.left > 0) saw_q_field = true;
    }
    try std.testing.expect(saw_q_field);

    // Walk to axe landing spot and pick it up -> clears pickup field
    g.command(p, .{ .move = .{ .x = 6850, .y = 7000 } });
    c.runSim(g, 1.5);
    g.command(p, .stop);
    try std.testing.expect(h.cd[0] <= 2.0);
    var q_field_after = false;
    for (g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.slot == 0 and fld.left > 0) q_field_after = true;
    }
    try std.testing.expect(!q_field_after);
}

test "olaf W grants shield, attack speed, and resets basic attack timer" {
    const g = try c.testDuel(.olaf);
    defer g.destroy();
    const p = g.player;
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const hp = g.w.get(p, .health).?;
    hp.hp = hp.max * 0.50;
    c.runSim(g, 0.05);

    const as0 = g.w.get(p, .stats).?.as_pct;
    const at = g.w.get(p, .attack).?;
    at.cd = 0.8;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.05);

    try std.testing.expect(g.w.get(p, .health).?.shield > 100.0);
    try std.testing.expect(g.w.get(p, .stats).?.as_pct >= as0 + 0.75);
    try std.testing.expect(g.w.get(p, .attack).?.cd <= 0.05);
}

test "olaf E deals true damage, refunds HP on kill, and basic attacks reduce E CD" {
    const g = try c.testDuel(.olaf);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, .{ .x = 6550, .y = 7000 });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    // Spawn a low-HP melee minion to test E kill refund
    const creep = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6400, .y = 6820 }, .prev = .{ .x = 6400, .y = 6820 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = c.comp.Health{ .hp = 100, .max = 430 },
        .stats = c.data.Stats{ .hp = 430, .armor = 0, .mr = 0 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();

    const my_hp = g.w.get(p, .health).?;
    my_hp.hp = my_hp.max * 0.60;
    const hp_before = my_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 6820 } } });
    c.runSim(g, 0.35);

    // Sky lightning bolt fired on E detonation
    var saw_e_bolt = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .sky_bolt) {
        saw_e_bolt = true;
    };
    try std.testing.expect(saw_e_bolt);

    // Creep died and HP was refunded (net HP stays around hp_before)
    try std.testing.expect(g.aliveUnit(creep) == null);
    try std.testing.expect(my_hp.hp >= hp_before - 5.0);
    try std.testing.expect(h.cd[2] > 2.0);

    // Basic attack on foe reduces E cooldown by 1s
    const cd_before = h.cd[2];
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.0);
    g.command(p, .stop);
    try std.testing.expect(h.cd[2] < cd_before - 1.5);
}

test "olaf R cleanses stun, grants CC immunity + bonus AD/MS, and extends on hero hit" {
    const g = try c.testDuel(.olaf);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, .{ .x = 6560, .y = 7000 });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const ad_before = g.w.get(p, .stats).?.ad;
    const ms_before = g.w.get(p, .stats).?.ms;

    // Stun Olaf, then cast R to cleanse
    _ = c.effect.applyCc(g, foe, p, .stun, 2.0, 1.0);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.stun));

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6560, .y = 7000 } } });
    // Face foe for MS bonus
    g.w.get(p, .pos).?.face = 0.0;
    c.runSim(g, 0.05);

    try std.testing.expect(!g.w.get(p, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(p, .buffs).?.has(.unstoppable));
    try std.testing.expect(g.w.get(p, .stats).?.ad > ad_before + 30.0);
    try std.testing.expect(g.w.get(p, .stats).?.ms > ms_before * 1.40);

    // Incoming CC while R is active is rejected
    try std.testing.expect(!c.effect.applyCc(g, foe, p, .slow, 2.0, 0.50));

    // Attacking foe extends R beyond base 3.0s
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.3);
    g.command(p, .stop);
    try std.testing.expect(c.dynConst(h).f[f_r_timer] > 0.0);
}

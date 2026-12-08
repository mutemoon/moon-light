//! Zed (劫) — The Master of Shadows: energy assassin with shadow clones, swaps, and Death Mark.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_range: f32 = 925;
const q_speed: f32 = 1700;
const q_width: f32 = 50;
const w_range: f32 = 650;
const w_speed: f32 = 2500;
const w_ttl: f32 = 5.0;
const e_radius: f32 = 315;
const e_w_cd_refund: f32 = 2.0;
const r_range: f32 = 625;
const r_dash_dur: f32 = 0.6;
const r_mark_dur: f32 = 3.0;
const r_shadow_ttl: f32 = 6.0;
const passive_cd: f32 = 10.0;
const q_window_dur: f32 = 0.8;
const death_mark_tag: f32 = 814.0;

// dyn layout:
// f[0..4] : Passive Contempt for the Weak per-enemy-hero cooldown (slot 0..4)
// f[5]    : Q overlap-detection window timer
// f[6]    : R untargetable dash timer (0.6s)
// f[7]    : R Death Mark active timer (3.0s)
// f[8]    : R Death Mark accumulated damage
// f[9]    : Non-hero Passive cooldown timer
// f[10]   : W Living Shadow missile travel timer
// f[11]   : R Death Mark pre-pop lock flash emitted flag (0/1)
// u[0]    : W2 swap used flag (0 = available while W shadow alive, 1 = used)
// u[1]    : R2 swap used flag (0 = available while R shadow alive, 1 = used)
// u[2]    : E cast overlap-refunded flag
// u[3]    : Q hero-hit bitmask for current cast (bits 0..4)
// u[4]    : Q overlap-refunded flag for current cast
// u[5]    : Set to 1 on the tick E resolves so damageSystem skips E hits during Q overlap tracking
// u[6]    : Q windup telegraph emitted flag
// u[7]    : W Living Shadow missile in-flight flag
// ent[0]  : W Living Shadow clone entity
// ent[1]  : R Death Mark Shadow clone entity
// ent[2]  : R Death Mark target entity
// ent[3]  : Q non-hero first-hit entity
// pt[0]   : W Living Shadow landing destination

pub const def: data.HeroDef = .{
    .name = "Zed",
    .title = "影流之主",
    .role = "刺客",
    .lore = "执掌禁断影术的忍者宗师，借影分身同步斩击并在死亡标记爆发前收割猎物。",
    .passive = .{ "影忍法！灭魂劫", "普攻对生命值低于50%的敌人造成6–10%目标最大生命值的额外魔法伤害（同一目标10秒冷却）。" },
    .base = .{
        .hp = 654,
        .mp = 200,
        .hp_regen = 1.4,
        .mp_regen = 0,
        .ad = 63,
        .armor = 32,
        .mr = 32,
        .attack_speed = 0.651,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 99,
        .hp_regen = 0.13,
        .ad = 3.4,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.033,
    },
    .projectile_speed = 0,
    .visual_base = .ash,
    .resource = .energy,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .eclipse, .ionian_boots, .bastionbreaker, .black_cleaver, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{
            .name = "影奥义！诸刃",
            .desc = "劫与所有影分身同时向指针方向投掷手里剑，造成80–240(+100%额外AD)物理伤害；命中同一目标时回复W被动能量。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 6,
            .mana = 75,
            .dmg = 80,
            .dmg_per = 40,
            .ad = 1.0,
            .dtype = .physical,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "影奥义！分身",
            .desc = "向目标位置派出不可选中的影分身持续5秒，复制Q和E；再次激活与影分身交换位置。本体与分身命中同一目标回复30–50能量。",
            .kind = .special,
            .style = .summon_cast,
            .cd = 20,
            .cd_per = 1,
            .mana = 40,
            .range = w_range,
            .radius = w_range,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "影奥义！鬼斩",
            .desc = "劫与所有影分身对周围315码造成70–170(+80%额外AD)物理伤害；分身命中减速25–45%，本体每命中一名英雄减少W2秒冷却。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 5,
            .cd_per = 0.5,
            .mana = 40,
            .dmg = 70,
            .dmg_per = 25,
            .ad = 0.8,
            .dtype = .physical,
            .range = e_radius,
            .radius = e_radius,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "禁奥义！瞬狱影杀阵",
            .desc = "不可选中0.6秒并突袭目标英雄，在起点留下影分身并标记目标3秒；期间存储30–55%伤害后引爆100%AD+存储伤害，可再次激活换位。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 10,
            .mana = 0,
            .dtype = .physical,
            .range = r_range,
            .radius = r_range,
            .windup = 0.05,
            .recover = 0.05,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn wEnergyRefund(h: *const comp.Hero) f32 {
    if (h.rank[1] == 0) return 0;
    return 30.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
}

fn refundEnergy(g: *Game, e: Entity, h: *comp.Hero) void {
    const gain = wEnergyRefund(h);
    if (gain <= 0) return;
    const max_mp = if (g.w.get(e, .stats)) |st| st.mp else 200.0;
    h.mp = @min(max_mp, h.mp + gain);
}

fn shadowSlotReady(g: *const Game, shadow: Entity, swapped: u8) bool {
    return swapped == 0 and !shadow.isNone() and g.w.get(shadow, .unit) != null and g.w.get(shadow, .unit).?.alive;
}

fn spawnShadow(g: *Game, owner: Entity, team: u8, pos: Vec2, face: f32, ttl: f32, tag: u8) Entity {
    const sh = c.summon.spawn(g, .{
        .owner = owner,
        .team = team,
        .kind = .clone,
        .p = pos,
        .hp = 1000,
        .ad = 0,
        .armor = 0,
        .mr = 0,
        .ms = 0,
        .range = 0,
        .attack_speed = 0.01,
        .radius = 40,
        .ttl = ttl,
        .leash = 0,
        .untargetable = true,
        .tag = tag,
    });
    if (g.w.get(sh, .pos)) |sp| sp.face = face;
    return sh;
}

fn killShadow(g: *Game, slot_ent: *Entity) void {
    if (slot_ent.isNone()) return;
    if (g.w.get(slot_ent.*, .unit)) |u| u.alive = false;
    g.w.kill(slot_ent.*);
    slot_ent.* = .none;
}

fn swapWithShadow(g: *Game, e: Entity, shadow: Entity, slot: u8, variant: u8) bool {
    if (g.aliveUnit(shadow) == null) return false;
    const my_pos = g.w.get(e, .pos) orelse return false;
    const sh_pos = g.w.get(shadow, .pos) orelse return false;
    const old_p = my_pos.p;
    const target_p = c.kits.clampPos(g, e, g.nav.snap(sh_pos.p));
    my_pos.p = target_p;
    my_pos.prev = target_p;
    sh_pos.p = old_p;
    sh_pos.prev = old_p;
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
    const swap_dir = c.dirTo(old_p, target_p).angle();
    const ab = &def.abilities[slot];
    g.emit(.{ .area = .{ .p = old_p, .dir = swap_dir, .radius = 120, .a = ab, .src = e, .variant = variant } });
    g.emit(.{ .area = .{ .p = target_p, .dir = swap_dir, .radius = 120, .a = ab, .src = e, .variant = variant } });
    return true;
}

fn activeShadows(g: *Game, h: *const comp.Hero) [2]Entity {
    const d = c.dynConst(h);
    return .{
        if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null) d.ent[0] else .none,
        if (!d.ent[1].isNone() and g.aliveUnit(d.ent[1]) != null) d.ent[1] else .none,
    };
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r = h.rank[slot];
    if (slot == 0) return 75.0 - 5.0 * @as(f32, @floatFromInt(c.rankIdx(r, 5)));
    if (slot == 1) {
        if (h.kit.dyn.u[0] == 0 and !h.kit.dyn.ent[0].isNone()) return 0;
        return 40.0 - 5.0 * @as(f32, @floatFromInt(c.rankIdx(r, 5)));
    }
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn untargetable(h: *const comp.Hero) bool {
    return h.kit.dyn.f[6] > 0;
}

pub fn modifyBasicAttack(g: *Game, _: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};
    const thp = g.w.get(target, .health) orelse return .{};
    if (thp.hp > thp.max * 0.50) return .{};

    const d = c.dyn(h);
    if (g.w.get(target, .hero)) |th| {
        if (d.f[th.slot] > 0) return .{};
        d.f[th.slot] = passive_cd;
    } else {
        if (d.f[9] > 0) return .{};
        d.f[9] = passive_cd;
    }

    const pct: f32 = if (h.level >= 17) 0.10 else if (h.level >= 7) 0.08 else 0.06;
    return .{ .magic_bonus = thp.max * pct };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 1) {
        const d = c.dynConst(h);
        if (d.u[7] != 0) return false;
    }
    if (slot == 3) {
        const d = c.dynConst(h);
        if (d.f[6] <= 0 and shadowSlotReady(g, d.ent[1], d.u[1])) return true;
        const my_pos = c.posOf(g, e);
        const aim = cursor orelse my_pos;
        const tgt = c.nearestHero(g, e, aim, r_range);
        if (tgt.isNone()) return false;
        const tu = g.w.get(tgt, .unit) orelse return false;
        return c.posOf(g, tgt).dist(my_pos) <= r_range + tu.radius + 15.0;
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, _: Vec2) bool {
    const d = c.dyn(h);
    if (slot == 1 and shadowSlotReady(g, d.ent[0], d.u[0])) {
        if (swapWithShadow(g, e, d.ent[0], 1, 2)) {
            d.u[0] = 1;
            return true;
        }
    }
    if (slot == 3 and d.f[6] <= 0 and shadowSlotReady(g, d.ent[1], d.u[1])) {
        if (swapWithShadow(g, e, d.ent[1], 3, 4)) {
            d.u[1] = 1;
            return true;
        }
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.u[5] = 0;

    for (0..5) |i| {
        if (d.f[i] > 0) d.f[i] = @max(0.0, d.f[i] - c.dt);
    }
    if (d.f[9] > 0) d.f[9] = @max(0.0, d.f[9] - c.dt);
    if (d.f[5] > 0) d.f[5] = @max(0.0, d.f[5] - c.dt);

    // Emit linear telegraph during Q windup from Zed and active shadows.
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d.u[6] == 0) {
            d.u[6] = 1;
            const my_p = c.posOf(g, e);
            const q_dir = c.dirTo(my_p, h.cast.at);
            const dur = h.cast.t + c.dt;
            g.fx(my_p, .{
                .kind = .telegraph_rect,
                .dur = dur,
                .radius = q_range,
                .width = q_width,
                .dir = q_dir.angle(),
                .to = my_p.add(q_dir.mul(q_range)),
                .team = c.teamOf(g, e),
                .color = style.vfx_pal.blood,
            });
            for (activeShadows(g, h)) |sh| {
                if (sh.isNone()) continue;
                const sp = c.posOf(g, sh);
                const sd = c.dirTo(sp, h.cast.at);
                if (g.w.get(sh, .pos)) |ps| ps.face = sd.angle();
                g.fx(sp, .{
                    .kind = .telegraph_rect,
                    .dur = dur,
                    .radius = q_range,
                    .width = q_width,
                    .dir = sd.angle(),
                    .to = sp.add(sd.mul(q_range)),
                    .team = c.teamOf(g, e),
                    .color = style.vfx_pal.blood,
                });
            }
        }
    } else {
        d.u[6] = 0;
    }

    // W Living Shadow missile arrival -> spawn clone at destination.
    if (d.u[7] != 0) {
        d.f[10] -= c.dt;
        if (d.f[10] <= 0) {
            d.u[7] = 0;
            d.f[10] = 0;
            const team = c.teamOf(g, e);
            const cast_dir = c.dirTo(c.posOf(g, e), d.pt[0]).angle();
            killShadow(g, &d.ent[0]);
            d.ent[0] = spawnShadow(g, e, team, d.pt[0], cast_dir, w_ttl, 1);
            d.u[0] = 0;
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = cast_dir, .radius = 120, .a = &def.abilities[1], .src = e, .variant = 1 } });
        }
    }

    // Keep shadows stationary and clear any follower orders spawned by summon.system.
    for ([2]*Entity{ &d.ent[0], &d.ent[1] }) |sh_ptr| {
        const sh = sh_ptr.*;
        if (sh.isNone()) continue;
        if (g.aliveUnit(sh) == null) {
            sh_ptr.* = .none;
            continue;
        }
        if (g.w.get(sh, .order)) |ord| ord.* = .{};
        if (g.w.get(sh, .mover)) |mov| c.movement.stop(mov);
    }

    // R untargetable dash phase -> land behind target and start 3s Death Mark.
    if (d.f[6] > 0) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0) {
            d.f[6] = 0;
            const tgt = d.ent[2];
            if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
                const tp = c.posOf(g, tgt);
                const my_p = c.posOf(g, e);
                const dir = c.dirTo(my_p, tp);
                const land = c.kits.clampPos(g, e, g.nav.snap(tp.add(dir.mul(90.0))));
                if (g.w.get(e, .pos)) |pos| {
                    pos.p = land;
                    pos.prev = land;
                    pos.face = tp.sub(land).angle();
                }
                if (g.w.get(e, .mover)) |m| c.movement.stop(m);
                d.f[7] = r_mark_dur;
                d.f[8] = 0;
                d.f[11] = 0;
                if (g.w.get(tgt, .buffs)) |bf| {
                    bf.add(.{ .kind = .stats, .value = death_mark_tag, .time = r_mark_dur, .dur = r_mark_dur, .src = e });
                }
                g.emit(.{ .area = .{ .p = tp, .dir = dir.angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 2 } });
            } else {
                d.ent[2] = .none;
                d.f[7] = 0;
                d.f[8] = 0;
                d.f[11] = 0;
            }
        }
    }

    // R Death Mark countdown and detonation.
    if (d.f[7] > 0) {
        const tgt = d.ent[2];
        if (tgt.isNone() or g.aliveUnit(tgt) == null) {
            d.f[7] = 0;
            d.f[8] = 0;
            d.f[11] = 0;
            d.ent[2] = .none;
        } else {
            d.f[7] -= c.dt;
            if (d.f[7] > 0 and d.f[7] <= 0.15 and d.f[11] == 0) {
                d.f[11] = 1;
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 120, .a = &def.abilities[3], .src = e, .variant = 5 } });
            }
            if (d.f[7] <= 0) {
                d.f[7] = 0;
                const stored = d.f[8];
                d.f[8] = 0;
                d.f[11] = 0;
                d.ent[2] = .none;
                const st = g.w.get(e, .stats).?.*;
                const r_idx = c.rankIdx(h.rank[3], 3);
                const store_pct: f32 = 0.30 + 0.125 * @as(f32, @floatFromInt(r_idx));
                const pop_dmg = st.ad + stored * store_pct;
                const a = &def.abilities[3];
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 120, .a = a, .src = e, .variant = 3 } });
                g.hit(.{ .src = e, .dst = tgt, .amount = pop_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
            }
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    const d = c.dyn(h);

    // R Death Mark damage accumulation (only during the active 3s mark, before detonation clears ent[2]).
    if (d.f[7] > 0 and !d.ent[2].isNone() and dst.eql(d.ent[2]) and dealt > 0) {
        d.f[8] += dealt;
    }

    // Q overlap detection: Zed and a Shadow shuriken hitting the same target.
    if (d.f[5] > 0 and d.u[5] == 0 and d.u[4] == 0 and flags.ability and !flags.proc and !tu.kind.structure()) {
        if (g.w.get(dst, .hero)) |dh| {
            const bit: u8 = @as(u8, 1) << @intCast(dh.slot);
            if ((d.u[3] & bit) != 0) {
                d.u[4] = 1;
                refundEnergy(g, src, h);
            } else {
                d.u[3] |= bit;
            }
        } else {
            if (!d.ent[3].isNone() and d.ent[3].eql(dst)) {
                d.u[4] = 1;
                refundEnergy(g, src, h);
            } else {
                d.ent[3] = dst;
            }
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const my_pos = c.posOf(g, e);
    const a = ctx.spell.def;
    const r = ctx.spell.rank;

    switch (ctx.spell.origin_slot) {
        0 => {
            // Q: Razor Shuriken from Zed and every active shadow toward cursor.
            const dmg = 80.0 + 40.0 * @as(f32, @floatFromInt(c.rankIdx(r, 5))) + bonusAd(h, ctx.stats);
            d.f[5] = q_window_dur;
            d.u[3] = 0;
            d.u[4] = 0;
            d.ent[3] = .none;

            _ = c.fireBolt(g, e, ctx.cursor, a, dmg, q_speed, q_range, q_width, true);
            for (activeShadows(g, h)) |sh| {
                if (sh.isNone()) continue;
                const sp = c.posOf(g, sh);
                const dir = c.dirTo(sp, ctx.cursor);
                if (g.w.get(sh, .pos)) |ps| ps.face = dir.angle();
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = sp.add(dir.mul(40.0)),
                    .dir = dir,
                    .speed = q_speed,
                    .range = q_range,
                    .width = q_width,
                    .dmg = dmg,
                    .dtype = a.dtype,
                    .pierce = true,
                    .ability = a,
                    .color = a.color,
                    .vfx_slot = 0,
                });
            }
        },
        1 => {
            // W: Launch fast Living Shadow missile toward cursor (clamped to w_range).
            killShadow(g, &d.ent[0]);
            const delta = ctx.cursor.sub(my_pos);
            const dist = @min(delta.len(), w_range);
            const dir = c.dirTo(my_pos, ctx.cursor);
            const spawn_p = c.kits.clampPos(g, e, g.nav.snap(my_pos.add(dir.mul(dist))));
            const fly_dist = spawn_p.dist(my_pos);
            const fly_dur = fly_dist / w_speed;
            d.u[0] = 0;
            if (fly_dur > c.dt * 1.5) {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = my_pos,
                    .dir = c.dirTo(my_pos, spawn_p),
                    .speed = w_speed,
                    .range = fly_dist,
                    .width = 45,
                    .dmg = 0,
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                    .ability = a,
                    .color = a.color,
                    .vfx_slot = 1,
                });
                d.pt[0] = spawn_p;
                d.f[10] = fly_dur;
                d.u[7] = 1;
            } else {
                d.u[7] = 0;
                d.f[10] = 0;
                d.ent[0] = spawnShadow(g, e, u.team, spawn_p, dir.angle(), w_ttl, 1);
                g.emit(.{ .area = .{ .p = spawn_p, .dir = dir.angle(), .radius = 120, .a = a, .src = e, .variant = 1 } });
            }
        },
        2 => {
            // E: Shadow Slash around Zed and every active shadow.
            const dmg = 70.0 + 25.0 * @as(f32, @floatFromInt(c.rankIdx(r, 5))) + 0.8 * bonusAd(h, ctx.stats);
            const slow_amt = 0.25 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(r, 5)));
            d.u[2] = 0;
            d.u[5] = 1;

            var hit_buf: [32]Entity = @splat(.none);
            var hit_n: usize = 0;

            const my_face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{ .p = my_pos, .dir = my_face, .radius = e_radius, .a = a, .src = e } });
            const self_hits = c.effect.queryCircle(g, e, u.team, my_pos, e_radius, .{});
            for (self_hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                if (g.w.get(dst, .unit)) |tu| {
                    if (tu.kind == .hero) h.cd[1] = @max(0.0, h.cd[1] - e_w_cd_refund);
                }
                if (hit_n < hit_buf.len) {
                    hit_buf[hit_n] = dst;
                    hit_n += 1;
                }
            }

            for (activeShadows(g, h)) |sh| {
                if (sh.isNone()) continue;
                const sp = c.posOf(g, sh);
                const sh_face = if (g.w.get(sh, .pos)) |ps| ps.face else my_face;
                g.emit(.{ .area = .{ .p = sp, .dir = sh_face, .radius = e_radius, .a = a, .src = e } });
                const sh_hits = c.effect.queryCircle(g, e, u.team, sp, e_radius, .{});
                for (sh_hits.slice()) |dst| {
                    _ = c.effect.applyCc(g, e, dst, .slow, 1.5, slow_amt);
                    const already_hit = for (hit_buf[0..hit_n]) |prev| {
                        if (prev.eql(dst)) break true;
                    } else false;
                    if (already_hit) {
                        if (d.u[2] == 0) {
                            d.u[2] = 1;
                            const max_mp = ctx.stats.mp;
                            const gain = wEnergyRefund(h);
                            if (gain > 0) h.mp = @min(max_mp, h.mp + gain);
                        }
                    } else {
                        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                        if (hit_n < hit_buf.len) {
                            hit_buf[hit_n] = dst;
                            hit_n += 1;
                        }
                    }
                }
            }
        },
        3 => {
            // R: Death Mark on nearest enemy hero to cursor.
            const tgt = c.nearestHero(g, e, ctx.cursor, r_range);
            if (tgt.isNone()) {
                h.cd[3] = 0;
                return;
            }
            const tp = c.posOf(g, tgt);
            const r_dir = c.dirTo(my_pos, tp).angle();
            killShadow(g, &d.ent[1]);
            d.ent[1] = spawnShadow(g, e, u.team, my_pos, r_dir, r_shadow_ttl, 2);
            d.u[1] = 0;
            d.ent[2] = tgt;
            d.f[6] = r_dash_dur;
            d.f[7] = 0;
            d.f[8] = 0;
            d.f[11] = 0;
            g.emit(.{ .area = .{ .p = tp, .dir = r_dir, .radius = 140, .a = a, .src = e, .variant = 1 } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    const d = c.dynConst(h);
    switch (slot) {
        3 => {
            // Don't blindly R2 swap; only cast R1 to engage killable target.
            if (!d.ent[1].isNone()) return false;
            if (dist <= r_range * 0.92 and ehp.hp < ehp.max * 0.85) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
        },
        1 => {
            if (!d.ent[0].isNone() or d.u[7] != 0) return false;
            if (dist <= w_range * 1.15) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                return true;
            }
        },
        2 => {
            var in_e = dist <= e_radius * 0.9;
            if (!in_e) {
                for (activeShadows(g, h)) |sh| {
                    if (!sh.isNone() and c.posOf(g, sh).dist(tp) <= e_radius * 0.9) {
                        in_e = true;
                        break;
                    }
                }
            }
            if (in_e) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                return true;
            }
        },
        0 => {
            if (dist <= q_range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "zed kit" {
    if (!@hasField(data.HeroKind, "zed")) return error.SkipZigTest;
    const g = try c.testDuel(@field(data.HeroKind, "zed"));
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const start = c.posOf(g, p);
    const foe_pos = start.add(.{ .x = 400, .y = 0 });
    g.teleport(foe, foe_pos);
    g.tick();

    const h = g.w.get(p, .hero).?;
    try c.std.testing.expectEqual(@as(f32, 200), g.w.get(p, .stats).?.mp);

    // W1 launches shadow missile and spawns untargetable clone on arrival; W2 swaps positions.
    const w_pos = start.add(.{ .x = 300, .y = 0 });
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 1, .at = w_pos } });
    c.runSim(g, 0.25);
    const w_shadow = h.kit.dyn.ent[0];
    try c.std.testing.expect(!w_shadow.isNone());
    try c.std.testing.expect(c.kits.untargetable(g, w_shadow));
    var saw_w_arrive = false;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (c.std.mem.eql(u8, ar.a.name, def.abilities[1].name) and ar.variant == 1) {
            saw_w_arrive = true;
        },
        else => {},
    };
    try c.std.testing.expect(saw_w_arrive);

    // Q emits telegraph_rect during windup and fires from both Zed and Shadow.
    h.mp = 120;
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    c.runSim(g, 0.05);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{ .fx });
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == q_width) saw_q_telegraph = true;
    }
    try c.std.testing.expect(saw_q_telegraph);
    c.runSim(g, 0.45);

    // E emits area from both Zed and Shadow.
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_pos } });
    c.runSim(g, 0.2);
    var e_areas: usize = 0;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (c.std.mem.eql(u8, ar.a.name, def.abilities[2].name)) {
            e_areas += 1;
        },
        else => {},
    };
    try c.std.testing.expectEqual(@as(usize, 2), e_areas);

    // W2 recast swaps Zed with W Shadow and emits swap bursts.
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 1, .at = w_pos } });
    try c.std.testing.expect(c.posOf(g, p).dist(start) > 200);
    var w_swap_areas: usize = 0;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (c.std.mem.eql(u8, ar.a.name, def.abilities[1].name) and ar.variant == 2) {
            w_swap_areas += 1;
        },
        else => {},
    };
    try c.std.testing.expectEqual(@as(usize, 2), w_swap_areas);

    // R Death Mark grants 0.6s untargetability, spawns R Shadow, applies Death Mark tag, accumulates damage, and pops.
    g.teleport(foe, c.posOf(g, p).add(.{ .x = 350, .y = 0 }));
    const hp_before = g.w.get(foe, .health).?.hp;
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.2);
    try c.std.testing.expect(c.kits.untargetable(g, p));
    try c.std.testing.expect(!h.kit.dyn.ent[1].isNone());
    c.runSim(g, 0.6);
    var has_mark_buff = false;
    if (g.w.get(foe, .buffs)) |bf| {
        for (bf.list) |bx| if (bx.kind == .stats and bx.value == death_mark_tag and bx.time > 0) {
            has_mark_buff = true;
        };
    }
    try c.std.testing.expect(has_mark_buff);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.3);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    var saw_r_cast = false;
    var saw_r_land = false;
    var saw_r_lock = false;
    var saw_r_pop = false;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (c.std.mem.eql(u8, ar.a.name, def.abilities[3].name)) {
            if (ar.variant == 1) saw_r_cast = true;
            if (ar.variant == 2) saw_r_land = true;
            if (ar.variant == 5) saw_r_lock = true;
            if (ar.variant == 3) saw_r_pop = true;
        },
        else => {},
    };
    try c.std.testing.expect(saw_r_cast and saw_r_land and saw_r_lock and saw_r_pop);

    // R2 recast swaps Zed with R Shadow.
    g.events.clearRetainingCapacity();
    const p_before_r2 = c.posOf(g, p);
    g.command(p, .{ .cast = .{ .slot = 3, .at = p_before_r2 } });
    try c.std.testing.expect(c.posOf(g, p).dist(p_before_r2) > 100);
    var r_swap_areas: usize = 0;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (c.std.mem.eql(u8, ar.a.name, def.abilities[3].name) and ar.variant == 4) {
            r_swap_areas += 1;
        },
        else => {},
    };
    try c.std.testing.expectEqual(@as(usize, 2), r_swap_areas);
}

//! Neeko (妮蔻) — The Curious Chameleon: disguise illusion, multi-bloom seed, stealth clone, spiral root, and channelled AoE knockup/stun.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const q_radius: f32 = 250;
const q_flight_dur: f32 = 0.35;
const q_arc_h: f32 = 2.2;
const q_bloom_interval: f32 = 0.65;
const q_max_extra_blooms: u8 = 2;

const w_invis_dur: f32 = 0.5;
const w_clone_dur: f32 = 3.0;
const w_passive_ms_dur: f32 = 1.0;

const e_speed_base: f32 = 1300;
const e_speed_emp: f32 = 1550;
const e_width_base: f32 = 65;
const e_width_emp: f32 = 95;

const r_channel_dur: f32 = 1.25;
const r_leap_lead: f32 = 0.25;
const r_hang_dur: f32 = 0.40;
const r_radius: f32 = 600;
const r_knockup_dur: f32 = 0.6;
const r_stun_dur: f32 = 0.75;
const r_shield_dur: f32 = 2.5;

const p_disguise_range: f32 = 400;
const p_disguise_cd: f32 = 6.0;

pub const def: data.HeroDef = .{
    .name = "妮蔻",
    .title = "万花通灵",
    .role = "法师 / 爆发",
    .lore = "来自远古瓦斯塔亚部落的妮蔻，能借灵光幻化为友军身姿，在花影与缠刺间倾泻繁花之力。",
    .passive = .{ "先天魅力", "脱离战斗靠近友军时伪装成友军英雄并借用其移速幻象；施放伤害技能或受英雄伤害会显露真身" },
    .base = .{
        .hp = 610,
        .mp = 450,
        .hp_regen = 1.5,
        .mp_regen = 1.6,
        .ad = 48,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 340,
        .range = 550,
    },
    .per = .{
        .hp = 104,
        .mp = 30,
        .hp_regen = 0.15,
        .mp_regen = 0.14,
        .ad = 2.5,
        .armor = 5.2,
        .mr = 1.3,
        .as_pct = 0.035,
    },
    .projectile_speed = 1500,
    .abilities = .{
        .{
            .name = "盛开爆炸",
            .desc = "投掷种子造成 60/110/160/210/260 (+60% AP) 魔法伤害；命中英雄或击杀单位可额外绽放至多 2 次造成 35/60/85/110/135 (+25% AP) 伤害。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 9.0,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 60,
            .dmg_per = 50,
            .ap = 0.60,
            .dtype = .magic,
            .range = 800,
            .radius = q_radius,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "两生花影",
            .desc = "被动：每第 3 次普攻附带 30/65/100/135/170 (+60% AP) 额外魔法伤害并提速；主动：隐身 0.5 秒、加速并派分身向前奔行 3 秒。",
            .kind = .special,
            .style = .summon_cast,
            .cd = 16.0,
            .cd_per = 1.0,
            .mana = 0,
            .dmg = 30,
            .dmg_per = 35,
            .ap = 0.60,
            .dtype = .magic,
            .range = 900,
            .windup = 0.0,
            .recover = 0.0,
        },
        .{
            .name = "纠缠之刺",
            .desc = "发射螺旋魔刺穿透敌人造成 70/105/140/175/210 (+65% AP) 魔法伤害并禁锢 0.7–1.5 秒；命中至少一名敌人后体积与弹速强化，禁锢延长至 1.8–3.0 秒。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12.0,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.65,
            .dtype = .magic,
            .range = 1000,
            .radius = e_width_base,
            .speed = e_speed_base,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "怒放",
            .desc = "引导 1.25 秒期间可移动并获得高额护盾，随后跃起击飞 0.6 秒并眩晕 0.75 秒周围敌人，造成 150/350/550 (+120% AP) 魔法伤害。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120.0,
            .cd_per = 15.0,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 200,
            .ap = 1.20,
            .dtype = .magic,
            .range = 590,
            .radius = r_radius,
            .windup = 0.0,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
};

fn breakDisguise(h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) return;
    d.u[1] = 0;
    d.u[2] = 0;
    d.ent[0] = .none;
    d.f[5] = 0;
    d.f[6] = p_disguise_cd;
}

fn wPassiveDamage(rank: u8, st: data.Stats) f32 {
    if (rank == 0) return 0;
    const base: f32 = switch (rank) {
        1 => 30,
        2 => 65,
        3 => 100,
        4 => 135,
        else => 170,
    };
    return base + st.ap * 0.60;
}

fn wMsBonus(rank: u8) f32 {
    if (rank == 0) return 0;
    const ms: f32 = switch (rank) {
        1 => 0.10,
        2 => 0.175,
        3 => 0.25,
        4 => 0.325,
        else => 0.40,
    };
    return ms;
}

fn qBloomDamage(rank: u8, st: data.Stats) f32 {
    const r = c.rankIdx(rank, 5);
    const bases = [5]f32{ 35, 60, 85, 110, 135 };
    return bases[r] + st.ap * 0.25;
}

fn triggerQBurst(g: *Game, e: Entity, h: *comp.Hero, p: Vec2, a: *const data.Ability, dmg: f32, variant: u8) void {
    const d = c.dyn(h);
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), p, q_radius, .{});
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = q_radius, .a = a, .src = e, .variant = variant } });
    var hit_hero = false;
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        if (g.w.get(dst, .unit)) |tu| {
            if (tu.kind == .hero) hit_hero = true;
        }
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic, .variant = variant });
    }
    d.u[5] = if (hit_hero) 1 else 0;
    d.u[6] = 1;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const r: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[slot]) - 1);
    return switch (slot) {
        0 => 50.0 + 10.0 * r,
        1 => 0.0,
        2 => 60.0 + 5.0 * r,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[1] == 1 and d.f[5] > s.ms) {
        s.ms = d.f[5];
    }
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return h.rank[1] > 0 and c.dynConst(h).u[0] >= 2;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = g;
    _ = e;
    _ = target;
    if (h.rank[1] > 0 and c.dynConst(h).u[0] >= 2) {
        return .{ .hit_style = .zone_magic };
    }
    return .{};
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    if (slot != 1) breakDisguise(h);
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = max_hp;
    _ = dtype;
    if (dealt <= 0) return;
    if (g.w.get(e, .health)) |hp| {
        if (g.w.has(hp.last_src, .hero)) breakDisguise(h);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.basic or flags.proc) return;
    if (h.rank[1] == 0) return;
    const d = c.dyn(h);
    d.u[0] +|= 1;
    if (d.u[0] >= 3) {
        d.u[0] = 0;
        if (!tu.kind.structure()) {
            const st = g.w.get(src, .stats).?.*;
            const bonus = wPassiveDamage(h.rank[1], st);
            g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .basic = true, .proc = true }, .style = .zone_magic });
        }
        if (g.w.get(src, .buffs)) |b| {
            b.add(.{ .kind = .ms, .value = wMsBonus(h.rank[1]), .time = w_passive_ms_dur });
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    _ = victim_kind;
    const d = c.dyn(kh);
    if (d.u[6] == 1 and d.u[3] < q_max_extra_blooms) {
        d.u[5] = 1;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?.p;

    switch (ctx.slot) {
        0 => {
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), ctx.spell.def.range);
            const dir = if (delta.len() > 1.0) delta.norm() else Vec2.fromAngle(g.w.get(e, .pos).?.face);
            const target_p = g.nav.snap(pos.add(dir.mul(dist)));
            const start_p = pos.add(dir.mul(@min(u.radius, dist * 0.25)));
            const fly_dist = @max(1.0, target_p.dist(start_p));
            d.pt[0] = target_p;
            d.u[3] = 0;
            d.u[4] = @max(@as(u8, 1), ctx.spell.rank);
            d.u[5] = 0;
            d.u[6] = 0;
            d.f[0] = q_flight_dur;
            d.f[10] = ctx.dmg;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start_p,
                .dir = c.dirTo(start_p, target_p),
                .speed = fly_dist / q_flight_dur,
                .range = fly_dist,
                .width = 40,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{},
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 36,
                .blockable = false,
                .reflectable = false,
                .arc_h = q_arc_h,
                .no_collide = true,
                .vfx_slot = 0,
                .vfx_variant = 0,
            });
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = q_flight_dur, .radius = q_radius, .team = u.team, .color = ctx.spell.def.color });
        },
        1 => {
            const ms_val = wMsBonus(@max(@as(u8, 1), ctx.spell.rank));
            u.reveal = 0;
            u.stealth = .invisible;
            d.f[1] = w_invis_dur;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .stealth, .time = w_invis_dur });
                b.add(.{ .kind = .ms, .value = ms_val, .time = w_clone_dur });
            }

            const dir = c.dirTo(pos, ctx.cursor);
            const spawn_p = pos.add(dir.mul(45));
            const clone_goal = g.nav.snap(pos.add(dir.mul(900)));
            const my_hp = g.w.get(e, .health).?;
            const clone = c.summon.spawn(g, .{
                .owner = e,
                .team = u.team,
                .kind = .soldier,
                .p = spawn_p,
                .hp = my_hp.max,
                .ad = 0,
                .armor = ctx.stats.armor,
                .mr = ctx.stats.mr,
                .ms = ctx.stats.ms,
                .range = 0,
                .attack_speed = ctx.stats.attack_speed,
                .proj_speed = data.hero(h.kind).projectile_speed,
                .ttl = w_clone_dur,
                .leash = 1500,
                .tag = 1,
            });
            if (g.w.get(clone, .unit)) |cu| {
                cu.stealth = .invisible;
                cu.reveal = 0;
            }
            if (g.w.get(clone, .buffs)) |cb| {
                cb.add(.{ .kind = .stealth, .time = w_invis_dur });
                cb.add(.{ .kind = .ms, .value = ms_val, .time = w_clone_dur });
            }
            if (g.w.get(clone, .order)) |co| {
                co.* = .{ .kind = .move, .point = clone_goal };
            }
            if (g.w.get(clone, .mover)) |cm| {
                c.movement.moveTo(g, cm, spawn_p, clone_goal);
            }
            d.ent[1] = clone;
            d.pt[1] = clone_goal;
            d.pt[2] = spawn_p;
        },
        2 => {
            d.u[7] = 0;
            d.f[2] = @floatFromInt(@max(@as(u8, 1), ctx.spell.rank));
            d.ent[2] = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, e_speed_base, ctx.spell.def.range, e_width_base, true);
            if (g.w.get(d.ent[2], .proj)) |ep| {
                ep.vfx_slot = 2;
                ep.vfx_variant = 0;
            }
        },
        3 => {
            const r_rank = ctx.spell.rank;
            const base_sh: f32 = (switch (r_rank) {
                0, 1 => @as(f32, 120),
                2 => @as(f32, 180),
                else => @as(f32, 240),
            }) + ctx.stats.ap * 0.80;
            const per_foe: f32 = (switch (r_rank) {
                0, 1 => @as(f32, 60),
                2 => @as(f32, 85),
                else => @as(f32, 110),
            }) + ctx.stats.ap * 0.35;
            const near_foes = c.effect.queryCircle(g, e, u.team, pos, r_radius + 50, .{ .heroes_only = true });
            const total_sh = base_sh + per_foe * @as(f32, @floatFromInt(near_foes.len));
            c.effect.shieldUnit(g, e, total_sh, r_shield_dur);
            c.startChannel(h, 3, r_channel_dur, ctx.cursor, .none, true);
            d.f[4] = 0;
            d.f[7] = 0;
            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, u.team, pos, r_radius, r_channel_dur, 0, 0, .magic)) |fidx| {
                g.fields.list[fidx].follow_owner = true;
                g.fields.list[fidx].slot = 3;
                g.fields.list[fidx].charge_dur = r_channel_dur;
            }
        },
        else => {},
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot != 3) return;
    if (g.aliveUnit(e) == null) return;
    const d = c.dyn(h);
    g.fields.clearSlot(g, e, 3);
    d.f[7] = 0;
    d.f[4] = r_hang_dur;
    const pos = c.posOf(g, e);
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(h.kind).abilities[3];
    const rank = @max(@as(u8, 1), h.rank[3]);
    const dmg = a.damage(rank, st) + c.kits.bonusDamage(h, a);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), pos, r_radius, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_radius, .a = a, .src = e, .variant = 0 } });
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        _ = c.effect.applyCc(g, e, dst, .knockup, r_knockup_dur, 0);
        _ = c.effect.applyCc(g, e, dst, .stun, r_stun_dur, 0);
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?.p;

    if (d.f[6] > 0) d.f[6] = @max(0, d.f[6] - c.dt);

    // Passive Inherent Glamour: auto-disguise as nearby living ally hero when out of combat.
    if (d.u[1] == 0 and d.f[6] <= 0) {
        const hp = g.w.get(e, .health).?;
        if (g.time - hp.last_hit > 3.0) {
            const ally = c.nearestAlly(g, e, u.team, pos, p_disguise_range, false);
            if (!ally.isNone()) {
                if (g.w.get(ally, .hero)) |ah| {
                    d.u[1] = 1;
                    d.u[2] = @intFromEnum(ah.kind) +| 1;
                    d.ent[0] = ally;
                    d.f[5] = if (g.w.get(ally, .stats)) |ast| ast.ms else 0;
                }
            }
        }
    } else if (d.u[1] == 1) {
        if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) == null) {
            breakDisguise(h);
        }
    }

    // E windup telegraph_rect.
    if (h.cast.slot == 2) {
        if (d.f[8] <= 0) {
            d.f[8] = 1;
            const e_dir = c.dirTo(pos, h.cast.at);
            const e_ab = &data.hero(h.kind).abilities[2];
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = e_ab.range,
                .width = e_width_base,
                .dir = e_dir.angle(),
                .to = pos.add(e_dir.mul(e_ab.range)),
                .team = u.team,
                .color = e_ab.color,
            });
        }
    } else {
        d.f[8] = 0;
    }

    // Q Blooming Burst landing & follow-up blooms.
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.f[0] = 0;
            const st = g.w.get(e, .stats).?.*;
            const a = &data.hero(h.kind).abilities[0];
            const dmg = if (d.u[3] == 0) d.f[10] else qBloomDamage(d.u[4], st);
            triggerQBurst(g, e, h, d.pt[0], a, dmg, d.u[3]);
        }
    }
    if (d.u[6] == 1) {
        d.u[6] = 0;
        if (d.u[5] == 1 and d.u[3] < q_max_extra_blooms) {
            d.u[3] += 1;
            d.f[0] = q_bloom_interval;
            g.fx(d.pt[0], .{ .kind = .telegraph_ring, .dur = q_bloom_interval, .radius = q_radius, .team = u.team, .color = data.hero(h.kind).abilities[0].color });
        } else {
            d.u[3] = 0;
        }
        d.u[5] = 0;
    }

    // W stealth & clone forward run + expiration burst.
    if (d.f[1] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            d.f[1] = 0;
            if (u.stealth == .invisible) u.stealth = .none;
            if (!d.ent[1].isNone()) {
                if (g.w.get(d.ent[1], .unit)) |cu| {
                    if (cu.stealth == .invisible) cu.stealth = .none;
                }
            }
        }
    }
    if (!d.ent[1].isNone()) {
        if (g.aliveUnit(d.ent[1]) != null) {
            const cp = g.w.get(d.ent[1], .pos).?;
            d.pt[2] = cp.p;
            const co = g.w.get(d.ent[1], .order).?;
            const cb = g.w.get(d.ent[1], .buffs).?;
            if (!c.effect.blocksMove(cb) and cp.p.dist(d.pt[1]) > 25) {
                co.* = .{ .kind = .move, .point = d.pt[1] };
            }
        } else {
            g.emit(.{ .area = .{ .p = d.pt[2], .dir = 0, .radius = 90, .a = &data.hero(h.kind).abilities[1], .src = e, .variant = 1 } });
            d.ent[1] = .none;
        }
    }

    // E Tangle-Barbs piercing root & mid-flight empower.
    if (!d.ent[2].isNone()) {
        if (g.w.get(d.ent[2], .proj)) |p| {
            const seen = d.u[7];
            if (p.src.eql(e) and p.nhits > seen) {
                const rank = c.rankIdx(@max(@as(u8, 1), @as(u8, @intFromFloat(d.f[2]))), 5);
                const base_roots = [5]f32{ 0.7, 0.9, 1.1, 1.3, 1.5 };
                const emp_roots = [5]f32{ 1.8, 2.1, 2.4, 2.7, 3.0 };
                const base_root = base_roots[rank];
                const emp_root = emp_roots[rank];
                for (p.hits[seen..p.nhits]) |dst| {
                    if (dst.isNone()) continue;
                    const was_emp = d.u[7] >= 1;
                    const dur = if (was_emp) emp_root else base_root;
                    _ = c.effect.applyCc(g, e, dst, .root, dur, 0);
                    g.emit(.{ .area = .{
                        .p = c.posOf(g, dst),
                        .dir = 0,
                        .radius = if (was_emp) 115 else 80,
                        .a = &data.hero(h.kind).abilities[2],
                        .src = e,
                        .variant = if (was_emp) 1 else 0,
                    } });
                    d.u[7] += 1;
                }
                if (d.u[7] >= 1) {
                    p.speed = e_speed_emp;
                    p.width = e_width_emp;
                    p.size = 64;
                    p.vfx_variant = 1;
                }
            }
        } else {
            d.ent[2] = .none;
            d.u[7] = 0;
        }
    }

    // R Pop Blossom channel prep dome & airborne leap + slam flash.
    if (d.channel.active and d.channel.slot == 3) {
        if (d.channel.t <= 0.65 and d.channel.t > r_leap_lead) d.f[7] = 1.0 else d.f[7] = 0;
        if (d.channel.t <= r_leap_lead) {
            d.f[4] = @max(d.f[4], r_hang_dur + d.channel.t);
        }
    } else if (d.f[4] > 0) {
        d.f[7] = 0;
        d.f[4] -= c.dt;
        if (d.f[4] <= 0) {
            d.f[4] = 0;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_radius, .a = &data.hero(h.kind).abilities[3], .src = e, .variant = 1 } });
        }
    } else {
        d.f[7] = 0;
    }
}

test "neeko Q lobs seed with telegraph_ring and blooms up to 3 times on hero hit" {
    const g = try c.testDuel(.neeko);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.4);
    var saw_q_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_q_ring = true;
    };
    try std.testing.expect(saw_q_ring);
    var saw_q_arc = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(p) and pr.get(.proj).arc_h > 0) {
        saw_q_arc = true;
    };
    try std.testing.expect(saw_q_arc);

    c.runSim(g, 0.35);
    const hp1 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp1 < hp0);

    c.runSim(g, 0.70);
    const hp2 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp2 < hp1);

    c.runSim(g, 0.70);
    const hp3 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp3 < hp2);
}

test "neeko W grants invisibility, clone, and 3rd hit bonus magic damage" {
    const g = try c.testDuel(.neeko);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
    try std.testing.expect(c.summon.countOwned(g, p, 1) == 1);
    c.runSim(g, 0.6);
    try std.testing.expectEqual(comp.Stealth.none, g.w.get(p, .unit).?.stealth);

    const h = g.w.get(p, .hero).?;
    c.dyn(h).u[0] = 2;
    try std.testing.expect(empoweredAttack(g, p, h));
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    try std.testing.expect(c.dyn(h).u[0] < 2);
}

test "neeko E empowers after hitting first enemy and R channels shield into knockup+stun" {
    const g = try c.testDuel(.neeko);
    defer g.destroy();
    const p = g.player;
    const foe1 = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe1, .hero).?.level < 18) g.giveXp(foe1, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe1, .{ .x = 6650, .y = 7000 });
    g.teleport(foe2, .{ .x = 6950, .y = 7000 });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.15);
    var saw_e_rect = false;
    var efq = g.w.query(&.{.fx});
    while (efq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_e_rect = true;
    };
    try std.testing.expect(saw_e_rect);
    c.runSim(g, 0.70);
    try std.testing.expect(g.w.get(foe1, .buffs).?.has(.root));
    try std.testing.expect(g.w.get(foe2, .buffs).?.has(.root));

    g.teleport(foe1, .{ .x = 6550, .y = 7000 });
    g.tick();
    const hp0 = g.w.get(foe1, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(g.w.get(p, .health).?.shield > 100);
    var saw_r_field = false;
    for (g.fields.list) |fld| if (fld.kind == .ground_zone and fld.owner.eql(p) and fld.slot == 3 and fld.left > 0) {
        saw_r_field = true;
    };
    try std.testing.expect(saw_r_field);
    c.runSim(g, 1.2);
    try std.testing.expect(g.w.get(foe1, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(foe1, .buffs).?.has(.knockup));
    try std.testing.expect(g.w.get(foe1, .buffs).?.has(.stun));
}

//! Ivern — The Green Father (clean-room implementation from docs/wiki/ivern.md).
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const data = c.data;
const comp = c.comp;
const game = c.game;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const dt = c.dt;
const style = @import("../../style.zig");

const grove_channel_sec: f32 = 2.0;
const camp_interact_range: f32 = 300.0;

const q_range: f32 = 1150.0;
const q_half_width: f32 = 80.0;
const q_speed: f32 = 1300.0;

const w_range: f32 = 1000.0;
const w_radius: f32 = 175.0;
const w_dur: f32 = 45.0;
const w_vision_dur: f32 = 8.0;
const w_recharge: f32 = 20.0;
const w_max_charges: u8 = 3;
const w_empower_linger: f32 = 3.0;

const e_range: f32 = 750.0;
const e_radius: f32 = 500.0;
const e_dur: f32 = 2.0;

const r_spawn_dist: f32 = 350.0;
const r_dur: f32 = 45.0;
const r_leash: f32 = 2500.0;
const r_smash_range: f32 = 800.0;
const r_smash_half_width: f32 = 100.0;
const r_smash_cd: f32 = 3.0;

// Buff tags
const tag_q_root: f32 = 711.0;
const tag_q_recast: f32 = 712.0;
const tag_q_ally_dash: f32 = 713.0;
const tag_w_empower: f32 = 714.0;
const tag_smash_cd: f32 = 715.0;
const tag_q_wild_hit: f32 = 716.0;

// Field tags
const tag_grove_growing: u8 = 81;
const tag_grove_ready: u8 = 82;
const tag_brush: u8 = 83;
const tag_e_seed: u8 = 84;
const tag_r_cd_tracker: u8 = 85;
const tag_daisy_order: u8 = 86;
const tag_brush_seed: u8 = 87;
const tag_q_dash_tether: u8 = 88;
const tag_daisy_wave: u8 = 89;

// Summon tag
const tag_daisy: u8 = 11;

// dyn.u slots:
// u[0]: synced W charge count
// u[1]: pending passive camp + 1 (0 = none)
// u[2]: Daisy smash stack count (0..2)
// u[3]: Daisy swing edge latch (0/1)
// u[4]: Q recast hit wild monster flag (0/1/2)
// u[5]: Daisy alive flag (0/1)

pub const def: data.HeroDef = .{
    .name = "艾翁",
    .title = "翠神",
    .role = "辅助 / 法师",
    .lore = "半人半树的森林守护者，在各处密林游走并培育生命，无法伤害普通野怪而是通过种植树丛温和地解放它们。",
    .passive = .{
        "森林之友",
        "无法攻击非史诗野怪；引导 2 秒在营地种植树丛并在成熟后释放全部野怪获得全额金币与经验。",
    },
    .base = .{
        .hp = 630,
        .mp = 450,
        .hp_regen = 1.4,
        .mp_regen = 1.2,
        .ad = 50,
        .armor = 27,
        .mr = 30,
        .attack_speed = 0.644,
        .ms = 330,
        .range = 475,
    },
    .per = .{
        .hp = 99,
        .mp = 60,
        .hp_regen = 0.17,
        .mp_regen = 0.15,
        .ad = 3.0,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.034,
    },
    .projectile_speed = 1600,
    .visual_base = .irelia,
    .abilities = .{
        .{
            .name = "根除者",
            .desc = "投出藤蔓造成魔法伤害并禁锢首个命中的敌人；艾翁与友军可向被禁锢目标冲撞至攻击距离，命中非史诗野怪冷却减半。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 14,
            .cd_per = 1,
            .mana = 60,
            .dmg = 80,
            .dmg_per = 45,
            .ap = 0.70,
            .range = q_range,
            .radius = q_half_width,
            .speed = q_speed,
            .dtype = .magic,
            .cc = .root,
            .cc_dur = 1.6,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "灌丛制造者",
            .desc = "至多充能 3 层的草丛生成技能；在草丛中及离开后 3 秒内，普攻附带额外魔法伤害。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 0.5,
            .mana = 30,
            .range = w_range,
            .radius = w_radius,
            .dtype = .magic,
            .windup = 0.25,
            .recover = 0.0,
        },
        .{
            .name = "荆棘之种",
            .desc = "为友方英雄、黛西或自身提供护盾，2 秒后爆炸造成范围魔法伤害与减速；未命中敌方英雄时护盾重新施加。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 11,
            .cd_per = 1,
            .mana = 70,
            .dmg = 70,
            .dmg_per = 20,
            .ap = 0.80,
            .shield = 75,
            .shield_per = 40,
            .range = e_range,
            .radius = e_radius,
            .dtype = .magic,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "黛西！",
            .desc = "召唤哨兵黛西作战 45 秒并可再次施放指挥其移动或跟随；黛西第 3 次普攻打出击飞冲击波。",
            .kind = .special,
            .style = .summon_cast,
            .cd = 140,
            .cd_per = 10,
            .mana = 100,
            .range = r_spawn_dist,
            .dtype = .magic,
            .windup = 0,
            .recover = 0,
        },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons },
};

fn isNonEpicWild(k: data.UnitKind) bool {
    return k.wild() and k != .dragon and k != .baron;
}

fn isLargeCampMonster(k: data.UnitKind) bool {
    return switch (k) {
        .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big => true,
        else => false,
    };
}

fn findMarker(b: *const comp.Buffs, src: Entity, tag: f32) ?*const comp.Buff {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    }
    return null;
}

fn addMarker(b: *comp.Buffs, src: Entity, tag: f32, dur: f32) void {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
            x.time = dur;
            x.dur = 0;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = src });
}

fn removeMarker(b: *comp.Buffs, src: Entity, tag: f32) void {
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn ensureWCharges(h: *comp.Hero) void {
    if (h.rank[1] >= 1 and h.spell.charges[1].max <= 1) {
        c.spellbook.initCharges(h, 1, w_max_charges, w_recharge, w_max_charges);
        h.kit.dyn.u[0] = h.spell.charges[1].charges;
    }
}

fn findQRootedTarget(g: *Game, src: Entity) Entity {
    var q = g.w.query(&.{ .unit, .buffs, .pos });
    while (q.next()) |r| {
        if (!r.get(.unit).alive) continue;
        if (findMarker(r.get(.buffs), src, tag_q_root) != null) return r.e;
    }
    return .none;
}

fn findFieldByTag(g: *Game, owner: Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| {
        if (f.kind != .none and f.tag == tag and f.owner.eql(owner) and f.left > 0) return i;
    }
    return null;
}

fn findGroveForCamp(g: *Game, owner: Entity, home: Vec2) ?usize {
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .ground_zone and (f.tag == tag_grove_growing or f.tag == tag_grove_ready) and f.owner.eql(owner) and f.left > 0 and f.p.dist(home) < 120) {
            return i;
        }
    }
    return null;
}

fn campHasLargeMonster(g: *Game, camp: u8) bool {
    var q = g.w.query(&.{ .wild, .unit });
    while (q.next()) |r| {
        const w = r.get(.wild);
        const u = r.get(.unit);
        if (u.alive and w.camp == camp and isLargeCampMonster(u.kind)) return true;
    }
    return false;
}

fn freeCamp(g: *Game, ivern: Entity, camp: u8, home: Vec2) void {
    var q = g.w.query(&.{ .wild, .unit, .health, .pos });
    while (q.next()) |r| {
        const w = r.get(.wild);
        const u = r.get(.unit);
        if (!u.alive or w.camp != camp) continue;
        u.alive = false;
        r.get(.health).hp = 0;
        g.giveGold(ivern, u.gold, r.get(.pos).p);
        g.giveXp(ivern, u.xp);
        g.w.kill(r.e);
    }
    if (findGroveForCamp(g, ivern, home)) |idx| {
        g.fields.list[idx] = .{};
    }
    g.fx(home, .{ .kind = .burst, .dur = 0.5, .radius = 220, .color = def.abilities[1].color });
}

fn interactCamp(g: *Game, e: Entity, h: *comp.Hero, camp: u8, home: Vec2) void {
    const b = g.w.get(e, .buffs) orelse return;
    if (c.effect.blocksCast(b)) return;
    if (findGroveForCamp(g, e, home)) |idx| {
        const f = &g.fields.list[idx];
        if (f.tag == tag_grove_ready or !campHasLargeMonster(g, camp)) {
            freeCamp(g, e, camp, home);
        }
        return;
    }
    if (h.kit.dyn.channel.active) return;
    const hp = g.w.get(e, .health) orelse return;
    const hp_cost = c.effect.levelLerp(h.level, 94.5, 45.0);
    const mp_cost = c.effect.levelLerp(h.level, 90.0, 37.9);
    if (hp.hp <= hp_cost or h.mp < mp_cost) return;
    hp.hp -= hp_cost;
    h.mp -= mp_cost;
    h.kit.dyn.u[1] = camp + 1;
    c.startChannel(h, 250, grove_channel_sec, home, .none, false);
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 0 and h.kit.dyn.u[4] != 0) return 0;
    if (slot == 3 and h.kit.dyn.u[5] != 0) return 0;
    return def.abilities[slot].mana;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = cursor;
    if (slot == 1) {
        if (h.rank[1] >= 1 and h.spell.charges[1].max > 1) {
            return h.spell.charges[1].charges > 0;
        }
    }
    if (slot == 3) {
        if (c.summon.findOwned(g, e, tag_daisy) != null) return true;
    }
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    if (h.rank[1] == 0) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    return findMarker(b, e, tag_w_empower) != null;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (h.rank[1] == 0) return .{};
    if (g.w.get(target, .unit)) |tu| {
        if (isNonEpicWild(tu.kind)) return .{};
    }
    const b = g.w.get(e, .buffs) orelse return .{};
    if (findMarker(b, e, tag_w_empower) == null) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const ri = c.rankIdx(h.rank[1], 5);
    const bonus = 20.0 + 7.5 * @as(f32, @floatFromInt(ri)) + 0.20 * st.ap;
    return .{ .magic_bonus = bonus, .hit_style = .zone_magic, .vfx_slot = 1, .vfx_variant = 1 };
}

fn applyTriggerseedShield(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    c.effect.shieldUnit(g, dst, amount, dur);
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
            bx.src = src;
        }
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 250) {
        // First 0.15s cannot be cancelled by move order
        if (h.kit.dyn.channel.dur - h.kit.dyn.channel.t < 0.15) return true;
        h.kit.dyn.channel = .{};
        h.kit.dyn.u[1] = 0;
    }
    // Check if player clicked on a non-epic wild monster within interact range
    var q = g.w.query(&.{ .wild, .unit, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or !isNonEpicWild(u.kind)) continue;
        if (r.get(.pos).p.dist(p) <= u.radius + 40 and c.posOf(g, e).dist(r.get(.pos).p) <= camp_interact_range) {
            interactCamp(g, e, h, r.get(.wild).camp, r.get(.wild).home);
            return true;
        }
    }
    return false;
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot != 250 or h.kit.dyn.u[1] == 0) return;
    const camp = h.kit.dyn.u[1] - 1;
    h.kit.dyn.u[1] = 0;
    const b = g.w.get(e, .buffs) orelse return;
    if (c.effect.blocksCast(b)) return;
    const u = g.w.get(e, .unit) orelse return;
    if (!campHasLargeMonster(g, camp)) {
        freeCamp(g, e, camp, cursor);
        return;
    }
    const mature_t = c.effect.levelLerp(h.level, 40.0, 1.0);
    if (g.fields.spawnGroundZone(e, u.team, cursor, 160.0, mature_t + 0.15, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = tag_grove_growing;
        g.fields.list[idx].arm_t = @floatFromInt(camp);
        g.fields.list[idx].no_vfx = true;
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability) return;
    const db = g.w.get(dst, .buffs) orelse return;
    if (!db.has(.root) or findMarker(db, src, tag_q_root) != null) return;

    const ri = c.rankIdx(h.rank[0], 5);
    const root_dur: f32 = 1.6 + 0.1 * @as(f32, @floatFromInt(ri));
    if (ri > 0) _ = c.effect.applyCc(g, src, dst, .root, root_dur, 0);
    if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, root_dur);
    addMarker(db, src, tag_q_root, root_dur);

    const is_wild = isNonEpicWild(tu.kind);
    if (is_wild) h.cd[0] *= 0.5;
    if (g.w.get(src, .buffs)) |sb| {
        addMarker(sb, src, tag_q_recast, root_dur);
        h.kit.dyn.u[4] = if (is_wild) 2 else 1;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, _: Vec2) bool {
    if (slot != 0 or h.rank[0] == 0 or h.kit.dyn.u[4] == 0) return false;
    if (g.w.get(e, .mover)) |mv| if (mv.dash_t > 0) return false;
    const rooted = findQRootedTarget(g, e);
    if (rooted.isNone()) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    if (c.effect.blocksDash(b)) return false;
    const st = g.w.get(e, .stats) orelse return false;
    const pos = c.posOf(g, e);
    const tp = c.posOf(g, rooted);
    const dist = pos.dist(tp);
    const stop_r = @max(60.0, st.range - 25.0);
    if (g.w.get(e, .pos)) |ep| ep.face = tp.sub(pos).angle();
    if (dist > stop_r) {
        const dash_to = tp.add(pos.sub(tp).norm().mul(stop_r));
        if (c.effect.dashUnit(g, e, .{
            .cursor = dash_to,
            .range = dist - stop_r,
            .speed = 1600.0,
            .wall_mode = .cross_if_landable,
        })) {
            const dash_dur = @max(0.12, (dist - stop_r) / 1600.0);
            if (g.w.get(e, .unit)) |u| {
                if (g.fields.spawnTether(e, rooted, u.team, pos, 1400.0, dash_dur, 0, .magic)) |t_idx| {
                    g.fields.list[t_idx].follow_owner = true;
                    g.fields.list[t_idx].resolve_pull = false;
                    g.fields.list[t_idx].slot = 0;
                    g.fields.list[t_idx].tag = tag_q_dash_tether;
                    g.fields.list[t_idx].no_vfx = true;
                }
            }
            g.emit(.{ .area = .{ .p = pos, .dir = tp.sub(pos).angle(), .radius = 90.0, .a = &def.abilities[0], .src = e, .variant = 1 } });
        }
    }
    removeMarker(b, e, tag_q_recast);
    const base_cd = def.abilities[0].cooldown(h.rank[0], st.*);
    h.cd[0] = if (h.kit.dyn.u[4] == 2) base_cd * 0.5 else base_cd;
    h.cd_max[0] = base_cd;
    h.kit.dyn.u[4] = 0;
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;

    switch (ctx.slot) {
        0 => {
            // Q: Rootcaller
            _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, q_speed, q_range, q_half_width, false);
        },
        1 => {
            // W: Brushmaker
            ensureWCharges(h);
            h.kit.dyn.u[0] = h.spell.charges[1].charges;

            const delta = ctx.cursor.sub(pos);
            const len = @min(delta.len(), w_range);
            const dst = g.nav.snap(pos.add(delta.norm().mul(len)));
            const dist = pos.dist(dst);
            const flight_dur: f32 = if (dist > 40.0) 0.24 else 0.15;
            const sprout_dur: f32 = if (dist > 40.0) 0.44 else 0.15;
            if (dist > 40.0) {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos,
                    .dir = dst.sub(pos).norm(),
                    .speed = @max(dist / flight_dur, 600.0),
                    .range = dist,
                    .width = 24.0,
                    .dmg = 0,
                    .flags = .{},
                    .ability = ctx.spell.def,
                    .color = style.vfx_pal.venom,
                    .blockable = false,
                    .reflectable = false,
                    .arc_h = 2.2,
                    .no_collide = true,
                    .vfx_slot = 1,
                    .vfx_variant = 0,
                });
            }
            if (g.fields.spawnGroundZone(e, u.team, dst, w_radius, sprout_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_brush_seed;
                g.fields.list[idx].no_vfx = true;
            }
        },
        2 => {
            // E: Triggerseed
            var target = e;
            var best_d = pos.dist(ctx.cursor) + 120.0;
            for (g.heroes[u.team]) |ally| {
                if (g.aliveUnit(ally) == null) continue;
                const ap = c.posOf(g, ally);
                if (ap.dist(pos) > e_range + 65.0) continue;
                const cd = ap.dist(ctx.cursor);
                if (cd < best_d) {
                    best_d = cd;
                    target = ally;
                }
            }
            if (c.summon.findOwned(g, e, tag_daisy)) |daisy| {
                const dp = c.posOf(g, daisy);
                if (dp.dist(pos) <= e_range + 65.0 and dp.dist(ctx.cursor) < best_d) {
                    target = daisy;
                }
            }
            const ri = c.rankIdx(ctx.spell.rank, 5);
            const shield_amt = 75.0 + 40.0 * @as(f32, @floatFromInt(ri)) + 0.50 * ctx.stats.ap;
            const tp = c.posOf(g, target);
            applyTriggerseedShield(g, e, target, shield_amt, e_dur + dt);
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 120.0, .a = ctx.spell.def, .src = e, .variant = 2 } });
            if (g.fields.spawnGroundZone(e, u.team, tp, e_radius, e_dur + dt * 3.0, 0, ctx.dmg, .magic)) |idx| {
                g.fields.list[idx].target = target;
                g.fields.list[idx].follow_target = true;
                g.fields.list[idx].slot = 2;
                g.fields.list[idx].tag = tag_e_seed;
                g.fields.list[idx].arm_t = shield_amt;
                g.fields.list[idx].heal = @floatFromInt(ctx.spell.rank);
                g.fields.list[idx].cd_refund_slot = u.team;
            }
        },
        3 => {
            // R: Daisy!
            if (c.summon.findOwned(g, e, tag_daisy)) |daisy| {
                // Recast: "Daisy, Wait!"
                h.cd[3] = 0;
                if (findFieldByTag(g, e, tag_daisy_order)) |idx| g.fields.list[idx] = .{};
                if (ctx.cursor.dist(pos) <= 150.0) {
                    if (g.w.get(daisy, .order)) |do| do.* = .{ .kind = .move, .point = pos };
                } else {
                    const dst = g.nav.snap(ctx.cursor);
                    if (g.fields.spawnGroundZone(e, u.team, dst, 60.0, r_dur, 0, 0, .magic)) |idx| {
                        g.fields.list[idx].tag = tag_daisy_order;
                        g.fields.list[idx].slot = 3;
                        g.fields.list[idx].no_vfx = true;
                    }
                    g.emit(.{ .area = .{ .p = dst, .dir = 0, .radius = 80.0, .a = ctx.spell.def, .src = e, .variant = 4 } });
                    if (g.w.get(daisy, .order)) |do| do.* = .{ .kind = .move, .point = dst };
                }
                return;
            }

            const ri = c.rankIdx(ctx.spell.rank, 3);
            const dir = c.dirTo(pos, ctx.cursor);
            const spawn_p = g.nav.snap(pos.add(dir.mul(r_spawn_dist)));
            const daisy_hp = c.effect.levelLerp(h.level, 1000.0, 4400.0) + 0.50 * ctx.stats.ap;
            const daisy_ad = ([3]f32{ 70, 100, 130 })[ri] + 0.15 * ctx.stats.ap;
            const daisy_as = ([3]f32{ 0.975, 1.088, 1.2 })[ri];
            const daisy_res = c.effect.levelLerp(h.level, 30.0, 90.0);

            const daisy = c.summon.spawn(g, .{
                .owner = e,
                .team = u.team,
                .kind = .pet,
                .p = spawn_p,
                .hp = daisy_hp,
                .ad = daisy_ad,
                .armor = daisy_res,
                .mr = daisy_res,
                .ms = 430,
                .range = 175,
                .attack_speed = daisy_as,
                .radius = 55,
                .ttl = r_dur,
                .leash = r_leash,
                .tag = tag_daisy,
            });
            if (g.w.get(daisy, .buffs)) |db| {
                db.add(.{ .kind = .ms, .value = 0.40, .time = 5.0, .src = e });
                db.add(.{ .kind = .regen, .value = 0.4, .time = r_dur, .src = e });
            }
            const full_cd = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
            if (g.fields.spawnGroundZone(e, u.team, spawn_p, 10, full_cd, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_r_cd_tracker;
                g.fields.list[idx].no_vfx = true;
            }
            h.cd[3] = 0;
            h.kit.dyn.u[2] = 0;
            h.kit.dyn.u[3] = 0;
            h.kit.dyn.u[5] = 1;
            g.emit(.{ .area = .{ .p = spawn_p, .dir = dir.angle(), .radius = 180.0, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;
    const b = g.w.get(e, .buffs) orelse return;
    const pos = c.posOf(g, e);
    const st = g.w.get(e, .stats) orelse return;

    // 1. W charges sync
    ensureWCharges(h);
    if (h.spell.charges[1].max > 1) {
        const ch = &h.spell.charges[1];
        const will_recharge = ch.charges < ch.max and ch.timer > 0 and ch.timer <= dt;
        h.kit.dyn.u[0] = ch.charges + @intFromBool(will_recharge);
    }

    // 2. Passive: prevent basic attacking non-epic wild monsters; plant/harvest groves
    if (g.w.get(e, .order)) |ord| {
        if (ord.kind == .attack) {
            if (g.w.get(ord.target, .unit)) |tu| {
                if (isNonEpicWild(tu.kind)) {
                    if (g.w.get(e, .attack)) |at| at.windup = 0;
                    const wp = c.posOf(g, ord.target);
                    if (pos.dist(wp) <= camp_interact_range) {
                        if (g.w.get(ord.target, .wild)) |w| {
                            interactCamp(g, e, h, w.camp, w.home);
                        }
                        ord.* = .{};
                    }
                }
            }
        }
    }
    if (g.w.get(e, .attack)) |at| {
        if (!at.target.isNone()) {
            if (g.w.get(at.target, .unit)) |tu| {
                if (isNonEpicWild(tu.kind)) at.windup = 0;
            }
        }
    }
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 250) {
        if (c.effect.blocksCast(b)) {
            h.kit.dyn.channel = .{};
            h.kit.dyn.u[1] = 0;
        }
    }

    // 3. Q recast window & ally dash on Q-rooted targets
    if (h.kit.dyn.u[4] != 0) {
        if (findMarker(b, e, tag_q_recast) != null and !findQRootedTarget(g, e).isNone()) {
            h.cd[0] = 0;
        } else {
            const base_cd = def.abilities[0].cooldown(h.rank[0], st.*);
            h.cd[0] = if (h.kit.dyn.u[4] == 2) base_cd * 0.5 else base_cd;
            h.cd_max[0] = base_cd;
            h.kit.dyn.u[4] = 0;
        }
    }
    for (g.heroes[u.team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const a_ord = g.w.get(ally, .order) orelse continue;
        if (a_ord.kind != .attack) continue;
        const tb = g.w.get(a_ord.target, .buffs) orelse continue;
        if (findMarker(tb, e, tag_q_root) == null) continue;
        const ab = g.w.get(ally, .buffs) orelse continue;
        if (findMarker(ab, e, tag_q_ally_dash) != null) continue;
        const am = g.w.get(ally, .mover) orelse continue;
        if (am.dash_t > 0) continue;
        const ast = g.w.get(ally, .stats) orelse continue;
        const ap = c.posOf(g, ally);
        const tp = c.posOf(g, a_ord.target);
        const dist = ap.dist(tp);
        if (dist > ast.range + 40 and dist <= 1200) {
            const dash_to = tp.add(ap.sub(tp).norm().mul(@max(60.0, ast.range - 20.0)));
            if (c.effect.dashUnit(g, ally, .{ .cursor = dash_to, .range = dist, .speed = 1600.0, .wall_mode = .cross_if_landable })) {
                addMarker(ab, e, tag_q_ally_dash, 2.0);
            }
        }
    }

    // 4. Process Fields: Groves, W Brushes, E Seeds
    var in_w_brush = u.brush != 0;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0) continue;
        switch (f.tag) {
            tag_grove_growing => if (f.owner.eql(e)) {
                const camp: u8 = @intFromFloat(@round(f.arm_t));
                if (f.left <= dt * 2.5 or !campHasLargeMonster(g, camp)) {
                    f.tag = tag_grove_ready;
                    f.left = 60.0;
                    f.dur = 60.0;
                }
            },
            tag_brush_seed => if (f.owner.eql(e)) {
                if (f.dur > 0.25 and f.left <= f.dur - 0.24 and f.tick_acc == 0) {
                    f.tick_acc = 1.0;
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 45.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
                }
                if (f.left <= dt * 2.5) {
                    f.tag = tag_brush;
                    f.slot = 1;
                    f.no_vfx = false;
                    f.tick_acc = 0;
                    f.left = w_dur;
                    f.dur = w_dur;
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = w_radius, .a = &def.abilities[1], .src = e, .variant = 0 } });
                }
            },
            tag_brush => if (f.owner.eql(e)) {
                if (g.fog and !g.inSight(f.team, f.p)) {
                    f.* = .{};
                    continue;
                }
                if (pos.dist(f.p) <= f.radius + u.radius) in_w_brush = true;
                if (f.dur - f.left <= w_vision_dur) {
                    var uq = g.w.query(&.{ .unit, .pos });
                    while (uq.next()) |r| {
                        const ru = r.get(.unit);
                        if (ru.alive and ru.team != u.team and r.get(.pos).p.dist(f.p) <= f.radius + 120) {
                            ru.reveal = @max(ru.reveal, 0.25);
                        }
                    }
                }
            },
            tag_e_seed => if (f.owner.eql(e)) {
                const center = if (g.aliveUnit(f.target) != null) c.posOf(g, f.target) else f.p;
                if (f.left <= 0.38 + dt * 3.5 and f.tick_acc == 0) {
                    f.tick_acc = 1.0;
                    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = e_radius, .a = &def.abilities[2], .src = e, .variant = 1 } });
                }
                if (f.left <= dt * 3.5) {
                    const rank: u8 = @intFromFloat(@round(f.heal));
                    const slow_amt = 0.40 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
                    const targets = c.effect.queryCircle(g, e, u.team, center, e_radius, .{});
                    var hit_heroes: u8 = 0;
                    for (targets.slice()) |dst| {
                        if (g.w.get(dst, .unit)) |tu| {
                            if (tu.kind == .hero) hit_heroes += 1;
                        }
                        g.hit(.{ .src = e, .dst = dst, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[2].style });
                        _ = c.effect.applyCc(g, e, dst, .slow, e_dur, slow_amt);
                    }
                    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = e_radius, .a = &def.abilities[2], .src = e, .variant = 0 } });
                    if (hit_heroes == 0 and g.aliveUnit(f.target) != null) {
                        const has_shield = if (g.w.get(f.target, .buffs)) |tb| blk: {
                            var found = false;
                            for (&tb.list) |*bx| {
                                if (bx.kind == .shield and bx.src.eql(e) and bx.time > 0 and bx.value > 0) {
                                    bx.* = .{};
                                    found = true;
                                }
                            }
                            if (found) tb.settle();
                            break :blk found;
                        } else false;
                        if (has_shield) applyTriggerseedShield(g, e, f.target, f.arm_t, e_dur);
                    }
                    f.* = .{};
                }
            },
            else => {},
        }
    }
    if (in_w_brush) addMarker(b, e, tag_w_empower, w_empower_linger);

    // 5. Daisy Pet management & Daisy Smash
    if (c.summon.findOwned(g, e, tag_daisy)) |daisy| {
        h.kit.dyn.u[5] = 1;
        h.cd[3] = 0;
        const d_ord = g.w.get(daisy, .order);
        if (d_ord) |ord| {
            if (ord.kind == .attack) {
                if (g.w.get(ord.target, .unit)) |tu| {
                    if (isNonEpicWild(tu.kind)) ord.* = .{};
                }
            }
        }
        if (findFieldByTag(g, e, tag_daisy_order)) |oidx| {
            const of = &g.fields.list[oidx];
            if (c.posOf(g, daisy).dist(of.p) <= 75.0) {
                of.* = .{};
            } else if (d_ord) |ord| {
                ord.* = .{ .kind = .move, .point = of.p };
            }
        }
        if (g.w.get(daisy, .attack)) |dat| {
            if (dat.anim > 0.92 and !dat.target.isNone() and g.aliveUnit(dat.target) != null) {
                if (h.kit.dyn.u[3] == 0) {
                    h.kit.dyn.u[3] = 1;
                    if (findFieldByTag(g, e, tag_r_cd_tracker)) |tidx| {
                        const tf = &g.fields.list[tidx];
                        if (!tf.target.eql(dat.target)) {
                            tf.target = dat.target;
                            h.kit.dyn.u[2] = 1;
                        } else {
                            h.kit.dyn.u[2] +|= 1;
                        }
                    }
                    const db = g.w.get(daisy, .buffs);
                    const on_smash_cd = if (db) |dbb| findMarker(dbb, e, tag_smash_cd) != null else false;
                    const d_pos = c.posOf(g, daisy);
                    const d_dir = c.dirTo(d_pos, c.posOf(g, dat.target));
                    if (h.kit.dyn.u[2] >= 3 and !on_smash_cd) {
                        h.kit.dyn.u[2] = 0;
                        if (db) |dbb| addMarker(dbb, e, tag_smash_cd, r_smash_cd);
                        const ri = c.rankIdx(h.rank[3], 3);
                        const smash_dmg = ([3]f32{ 90, 140, 190 })[ri] + 0.50 * st.ap;
                        _ = c.rectHit(g, e, d_pos, d_dir.angle(), r_smash_range, r_smash_half_width, &def.abilities[3], smash_dmg, .{ .kind = .knockup, .dur = 1.0 });
                        g.emit(.{ .area = .{ .p = d_pos, .dir = d_dir.angle(), .radius = r_smash_half_width, .a = &def.abilities[3], .src = e, .variant = 1 } });
                        if (g.fields.spawnGroundZone(e, u.team, d_pos, r_smash_range * 0.5, 1.15, 0, 0, .magic)) |widx| {
                            g.fields.list[widx].shape = .segment;
                            g.fields.list[widx].p = d_pos;
                            g.fields.list[widx].p2 = d_pos.add(d_dir.mul(r_smash_range));
                            g.fields.list[widx].half_width = r_smash_half_width;
                            g.fields.list[widx].dir = d_dir.angle();
                            g.fields.list[widx].tag = tag_daisy_wave;
                            g.fields.list[widx].slot = 3;
                        }
                    } else if (!on_smash_cd and (h.kit.dyn.u[2] == 1 or h.kit.dyn.u[2] == 2)) {
                        const tp = c.posOf(g, dat.target);
                        const stack_p = tp.sub(d_dir.mul(@min(d_pos.dist(tp) * 0.25, 45.0)));
                        g.emit(.{ .area = .{ .p = stack_p, .dir = d_dir.angle(), .radius = 90.0, .a = &def.abilities[3], .src = e, .variant = h.kit.dyn.u[2] + 1 } });
                    }
                }
            } else if (dat.anim < 0.8) {
                h.kit.dyn.u[3] = 0;
            }
        }
    } else {
        h.kit.dyn.u[5] = 0;
        if (findFieldByTag(g, e, tag_r_cd_tracker)) |tidx| {
            h.cd[3] = g.fields.list[tidx].left;
            h.cd_max[3] = g.fields.list[tidx].dur;
            g.fields.list[tidx] = .{};
            if (findFieldByTag(g, e, tag_daisy_order)) |oidx| g.fields.list[oidx] = .{};
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const dist = ctx.dist;
    return switch (ctx.slot) {
        0 => if (dist <= q_range * 0.9) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = ctx.tp.add(ctx.vel.mul(0.2)) } });
            break :blk true;
        } else false,
        1 => if (dist <= w_range * 0.8 and findMarker(g.w.get(e, .buffs).?, e, tag_w_empower) == null and ctx.h.spell.charges[1].charges > 0) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
            break :blk true;
        } else false,
        2 => if (dist <= e_radius * 0.95) blk: {
            g.command(e, .{ .cast = .{ .slot = 2, .at = ctx.p } });
            break :blk true;
        } else false,
        3 => if (c.summon.findOwned(g, e, tag_daisy) == null and dist <= 650) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = ctx.tp } });
            break :blk true;
        } else false,
        else => c.standardAiCombo(ctx),
    };
}

test "ivern: passive camp grove, Q root + recast dash, W brush + bonus AA, E shield + explosion + reshield, R Daisy" {
    const g = try c.testDuel(.ivern);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(p, .hero).?;

    // 1. W Brushmaker creates brush and empowers basic attacks
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    try std.testing.expectEqual(@as(u8, 3), h.spell.charges[1].charges);
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.55);
    try std.testing.expectEqual(@as(u8, 2), h.spell.charges[1].charges);
    try std.testing.expect(empoweredAttack(g, p, h));
    const mod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(mod.magic_bonus >= 45.0);
    try std.testing.expectEqual(@as(u8, 1), mod.vfx_slot);
    try std.testing.expectEqual(@as(u8, 1), mod.vfx_variant);
    const brush_idx = findFieldByTag(g, p, tag_brush).?;
    try std.testing.expectEqual(@as(u8, 1), g.fields.list[brush_idx].slot);

    // 1b. W ranged lob waits 0.44s (flight + ground seed pulse) before sprouting brush
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.30);
    var saw_lob_arc = false;
    var qp = g.w.query(&.{.proj});
    while (qp.next()) |r| {
        const pr = r.get(.proj);
        if (pr.src.eql(p) and pr.vfx_slot == 1) {
            try std.testing.expect(pr.arc_h >= 0.5 and pr.arc_h <= 5.0);
            saw_lob_arc = true;
        }
    }
    try std.testing.expect(saw_lob_arc);
    c.runSim(g, 0.15);
    try std.testing.expect(findFieldByTag(g, p, tag_brush_seed) != null);
    c.runSim(g, 0.35);
    try std.testing.expect(findFieldByTag(g, p, tag_brush_seed) == null);

    // 2. E Triggerseed on self with no enemy in 500 -> re-applies shield after 2s
    h.mp = g.w.get(p, .stats).?.mp;
    g.teleport(foe, .{ .x = 7400, .y = 7000 });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);
    const e_idx = findFieldByTag(g, p, tag_e_seed).?;
    try std.testing.expectEqual(@as(u8, 2), g.fields.list[e_idx].slot);
    c.runSim(g, 2.2);
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);
    var has_src_shield = false;
    for (g.w.get(p, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(p) and bx.time > 0) has_src_shield = true;
    }
    try std.testing.expect(has_src_shield);

    // 3. E Triggerseed near enemy -> explodes for damage + slow
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    const foe_hp_before_e = g.w.get(foe, .health).?.hp;
    h.cd[2] = 0;
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 2.3);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before_e);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // 4. Q Rootcaller hits foe -> roots, then recast dashes Ivern
    g.teleport(foe, .{ .x = 7100, .y = 7000 });
    g.tick();
    h.mp = g.w.get(p, .stats).?.mp;
    const foe_hp_before_q = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.9);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before_q);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(c.posOf(g, p).x > 6500);

    // 5. R Daisy summon & recast command
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.2);
    const daisy = c.summon.findOwned(g, p, tag_daisy).?;
    try std.testing.expect(g.aliveUnit(daisy) != null);
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6900, .y = 7200 } } });
    c.runSim(g, 0.3);
    try std.testing.expect(g.aliveUnit(daisy) != null);
    const order_idx = findFieldByTag(g, p, tag_daisy_order).?;
    try std.testing.expectEqual(@as(u8, 3), g.fields.list[order_idx].slot);

    // Daisy 3rd-hit rock wave knocks up foe
    g.teleport(foe, c.posOf(g, daisy).add(.{ .x = 120, .y = 0 }));
    if (g.w.get(daisy, .order)) |do| do.* = .{ .kind = .attack, .target = foe };
    g.fields.list[order_idx] = .{};
    var saw_knockup = false;
    const smash_end = g.time + 3.2;
    while (g.time < smash_end) {
        g.tick();
        if (g.w.get(foe, .buffs).?.has(.knockup)) {
            saw_knockup = true;
            break;
        }
    }
    try std.testing.expect(saw_knockup);

    // 6. Passive: plant grove on a non-epic monster camp and free it
    const monster_p = c.posOf(g, p).add(.{ .x = 120, .y = 0 });
    const monster = g.spawnMonster(.wolf_big, monster_p, 0, 1);
    g.tick();
    const gold_before = h.gold;
    g.command(p, .{ .attack = monster });
    c.runSim(g, 2.2);
    c.runSim(g, 1.3); // lvl 18 grove matures in 1.0s
    g.command(p, .{ .attack = monster });
    c.runSim(g, 0.2);
    try std.testing.expect(h.gold > gold_before);
}

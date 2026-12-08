//! Bard — The Wandering Caretaker (clean-room implementation from docs/wiki/bard.md).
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

const chime_spawn_interval: f32 = 30.0;
const chime_dur: f32 = 600.0;
const chime_collect_radius: f32 = 85.0;
const chime_ms_dur: f32 = 20.0;
const chime_max_ms_stacks: u8 = 10;
const max_active_chimes: u8 = 8;

const q_range: f32 = 850.0;
const q_tether_range: f32 = 300.0;
const q_half_width: f32 = 60.0;
const q_speed: f32 = 1500.0;
const q_slow_amt: f32 = 0.60;

const w_range: f32 = 800.0;
const w_recharge: f32 = 18.0;
const w_max_charges: u8 = 2;
const w_max_shrines: u8 = 3;
const w_shrine_radius: f32 = 75.0;
const w_charge_time: f32 = 5.0;
const w_vision_dur: f32 = 1.0;

const e_range: f32 = 900.0;
const e_dur: f32 = 10.0;
const e_enemy_speed: f32 = 900.0;
const e_ally_speed: f32 = 1197.0;
const e_portal_radius: f32 = 110.0;

const r_range: f32 = 3400.0;
const r_radius: f32 = 350.0;
const r_stasis_dur: f32 = 2.5;

// Buff tags
const tag_chime_ms: f32 = 721.0;
const tag_meep_recharge: f32 = 722.0;
const tag_combat_recent: f32 = 723.0;
const tag_e_cd: f32 = 724.0;

// Field tags
const tag_chime: u8 = 91;
const tag_chime_spawner: u8 = 92;
const tag_q_bolt: u8 = 93;
const tag_shrine: u8 = 94;
const tag_e_tunnel: u8 = 95;
const tag_r_flight: u8 = 96;
const tag_q_tether_flight: u8 = 97;
const tag_q_tether_stun: u8 = 98;

// dyn.u slots:
// u[0]: chimes collected (0..255)
// u[1]: current Meeps (0..9)
// u[2]: synced W charge count
// u[3]: chime OOC MS stacks (0..10)
// u[4]: initialized flag (0/1)

pub const def: data.HeroDef = .{
    .name = "巴德",
    .title = "流浪助手",
    .role = "辅助 / 游走",
    .lore = "星界之间的神秘旅者，收集散落的远古调和之音并引导小型灵体，在危难时刻以星界凝滞护佑世间平衡。",
    .passive = .{
        "旅者召唤",
        "战场各处生成可拾取的调和之音（回蓝、经验与脱战移速），并每隔数秒吸引木灵强化普攻；收集调和之音将永久增强木灵伤害与附带减速/锥形溅射。",
    },
    .base = .{
        .hp = 630,
        .mp = 350,
        .hp_regen = 1.1,
        .mp_regen = 1.2,
        .ad = 52,
        .armor = 34,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 335,
        .range = 500,
    },
    .per = .{
        .hp = 119.15,
        .mp = 57.84,
        .hp_regen = 0.127,
        .mp_regen = 0.104,
        .ad = 3.471,
        .armor = 5.784,
        .mr = 1.504,
    },
    .projectile_speed = 1800,
    .visual_base = .plume,
    .abilities = .{
        .{
            .name = "宇宙束缚",
            .desc = "发射能量箭矢造成魔法伤害并减速 60%；命中后继续飞行 300 码，若命中地形或第二名敌人则眩晕所有受击目标。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 11,
            .cd_per = 1,
            .mana = 60,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.80,
            .range = q_range,
            .radius = q_half_width,
            .speed = q_speed,
            .dtype = .magic,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "守护者神殿",
            .desc = "充能至多 2 层的治疗神殿，5 秒内积蓄能量，友军经过时获得治疗与移速加成；敌人踩踏会摧毁神殿（最多 3 座）。",
            .kind = .special,
            .style = .mend,
            .cd = 0.5,
            .mana = 70,
            .range = w_range,
            .radius = w_shrine_radius,
            .dtype = .magic,
            .windup = 0.25,
            .recover = 0.0,
        },
        .{
            .name = "神奇旅程",
            .desc = "在目标方向地形上开启持续 10 秒的单向魔法通道，所有英雄均可穿行，友军穿行速度提升 33%。",
            .kind = .special,
            .style = .wall_field,
            .cd = 22,
            .cd_per = 1.5,
            .mana = 30,
            .range = e_range,
            .dtype = .magic,
            .windup = 0.25,
            .recover = 0.0,
        },
        .{
            .name = "命运调和",
            .desc = "向远处降下星界凝滞弧光，使范围内所有英雄、小兵、史诗野怪与防御塔进入 2.5 秒凝滞状态，并眩晕与显形敌方单位。",
            .kind = .special,
            .style = .ult_control,
            .cd = 110,
            .cd_per = 15,
            .mana = 100,
            .range = r_range,
            .radius = r_radius,
            .dtype = .magic,
            .windup = 0,
            .recover = 0,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .zhonyas, .liandrys, .spirit_visage },
};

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

fn ensureWCharges(h: *comp.Hero) void {
    if (h.rank[1] >= 1 and h.spell.charges[1].max <= 1) {
        c.spellbook.initCharges(h, 1, w_max_charges, w_recharge, w_max_charges);
        h.kit.dyn.u[2] = h.spell.charges[1].charges;
    }
}

fn maxMeeps(chimes: u8) u8 {
    return 1 + @min(@as(u8, 8), chimes / 5);
}

fn meepRechargeTime(chimes: u8) f32 {
    return @max(4.0, 8.0 - 0.08 * @as(f32, @floatFromInt(chimes)));
}

fn meepDamage(chimes: u8, ap: f32) f32 {
    return 35.0 + 10.0 * @as(f32, @floatFromInt(chimes / 5)) + 0.40 * ap;
}

fn meepSlowAmount(chimes: u8) f32 {
    if (chimes < 5) return 0;
    return std.math.clamp(0.25 + 0.01 * @as(f32, @floatFromInt(chimes - 5)), 0.25, 0.75);
}

fn qCcDuration(rank: u8) f32 {
    return 1.0 + 0.2 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn findTunnel(g: *const Game, from: Vec2, cursor: Vec2) ?struct { entry: Vec2, exit: Vec2 } {
    const dir = c.dirTo(from, cursor);
    var d: f32 = 20.0;
    var wall_d: ?f32 = null;
    while (d <= e_range) : (d += 20.0) {
        if (!g.nav.walkable(from.add(dir.mul(d)))) {
            wall_d = d;
            break;
        }
    }
    const wd = wall_d orelse return null;
    const entry = from.add(dir.mul(@max(0.0, wd - 20.0)));
    var ed: f32 = wd + 20.0;
    while (ed <= wd + 1600.0) : (ed += 20.0) {
        const pt = from.add(dir.mul(ed));
        if (g.nav.walkable(pt)) {
            if (pt.dist(entry) >= 40.0) return .{ .entry = entry, .exit = pt };
            return null;
        }
    }
    return null;
}

fn countShrines(g: *const Game, owner: Entity) struct { count: u8, oldest: ?usize } {
    var count: u8 = 0;
    var oldest: ?usize = null;
    var oldest_left: f32 = std.math.floatMax(f32);
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .ground_zone and f.tag == tag_shrine and f.owner.eql(owner) and f.left > 0) {
            count += 1;
            if (f.left < oldest_left) {
                oldest_left = f.left;
                oldest = i;
            }
        }
    }
    return .{ .count = count, .oldest = oldest };
}

fn countChimes(g: *const Game, owner: Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == tag_chime and f.owner.eql(owner) and f.left > 0) n +|= 1;
    }
    return n;
}

fn spawnChime(g: *Game, e: Entity, team: u8, around: Vec2) void {
    if (countChimes(g, e) >= max_active_chimes) return;
    const rng = g.prng.random();
    var attempt: u8 = 0;
    while (attempt < 8) : (attempt += 1) {
        const ang = rng.float(f32) * std.math.tau;
        const rad = 450.0 + rng.float(f32) * 1400.0;
        const cand = g.nav.snap(around.add(Vec2.fromAngle(ang).mul(rad)));
        if (g.nav.walkable(cand)) {
            if (g.fields.spawnGroundZone(e, team, cand, chime_collect_radius, chime_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_chime;
                g.fields.list[idx].no_vfx = true;
            }
            return;
        }
    }
}

fn collectChime(g: *Game, e: Entity, h: *comp.Hero, st: *const data.Stats, b: *comp.Buffs) void {
    h.kit.dyn.u[0] +|= 1;
    h.mp = @min(st.mp, h.mp + st.mp * 0.12);
    const bonus_min = @max(0.0, @floor(g.time / 60.0 - 5.0));
    g.giveXp(e, 20.0 + bonus_min);
    h.kit.dyn.u[3] = @min(chime_max_ms_stacks, h.kit.dyn.u[3] + 1);
    addMarker(b, e, tag_chime_ms, chime_ms_dur);
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 1) {
        if (h.rank[1] >= 1 and h.spell.charges[1].max > 1) {
            return h.spell.charges[1].charges > 0;
        }
    }
    if (slot == 2) {
        if (g.w.get(e, .buffs)) |b| {
            if (c.effect.blocksDash(b)) return false;
        }
        if (cursor) |cur| {
            return findTunnel(g, c.posOf(g, e), cur) != null;
        }
    }
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return h.kit.dyn.u[1] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (h.kit.dyn.u[1] == 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    return .{ .magic_bonus = meepDamage(h.kit.dyn.u[0], st.ap), .hit_style = .bolt_magic };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const b = g.w.get(e, .buffs) orelse return;
    addMarker(b, e, tag_combat_recent, 2.0);
    if (h.kit.dyn.u[1] == 0) return;

    h.kit.dyn.u[1] -= 1;
    const chimes = h.kit.dyn.u[0];
    if (h.kit.dyn.u[1] < maxMeeps(chimes) and findMarker(b, e, tag_meep_recharge) == null) {
        addMarker(b, e, tag_meep_recharge, meepRechargeTime(chimes));
    }

    const slow_amt = meepSlowAmount(chimes);
    if (slow_amt > 0) {
        _ = c.effect.applyCc(g, e, target, .slow, 1.0, slow_amt);
    }

    if (chimes >= 15) {
        const st = g.w.get(e, .stats) orelse return;
        const u = g.w.get(e, .unit) orelse return;
        const dmg = meepDamage(chimes, st.ap);
        const tp = c.posOf(g, target);
        const dir = c.dirTo(c.posOf(g, e), tp);
        const cone_len: f32 = if (chimes >= 35) 450.0 else 300.0;

        const near = c.effect.queryCircle(g, e, u.team, tp, 150.0, .{ .exclude = target });
        const cone = c.effect.queryCone(g, e, u.team, tp, dir.angle(), cone_len, 0.55, .{ .exclude = target });

        var hit_buf: [32]Entity = @splat(.none);
        var hit_n: usize = 0;
        for (near.slice()) |dst| {
            if (hit_n < hit_buf.len) {
                hit_buf[hit_n] = dst;
                hit_n += 1;
            }
        }
        for (cone.slice()) |dst| {
            const dup = for (hit_buf[0..hit_n]) |prev| {
                if (prev.eql(dst)) break true;
            } else false;
            if (!dup and hit_n < hit_buf.len) {
                hit_buf[hit_n] = dst;
                hit_n += 1;
            }
        }
        for (hit_buf[0..hit_n]) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true } });
            if (slow_amt > 0) _ = c.effect.applyCc(g, e, dst, .slow, 1.0, slow_amt);
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dst;
    _ = h;
    _ = tu;
    _ = dealt;
    _ = flags;
    if (g.w.get(src, .buffs)) |b| addMarker(b, src, tag_combat_recent, 2.0);
}

fn killQProj(g: *Game, proj_e: Entity) void {
    if (!proj_e.isNone() and g.w.get(proj_e, .proj) != null) g.w.kill(proj_e);
}

fn syncQProj(g: *Game, proj_e: Entity, p: Vec2, face: f32) void {
    if (!proj_e.isNone() and g.w.get(proj_e, .proj) != null) {
        if (g.w.get(proj_e, .pos)) |pp| {
            pp.prev = pp.p;
            pp.p = p;
            pp.face = face;
        }
    }
}

fn findQTether(g: *Game, owner: Entity, first: Entity, tag: u8) ?*c.field.Field {
    for (&g.fields.list) |*tf| {
        if (tf.kind == .tether and tf.owner.eql(owner) and tf.slot == 0 and tf.tag == tag and tf.anchor_ent.eql(first) and tf.left > 0) {
            return tf;
        }
    }
    return null;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;

    switch (ctx.slot) {
        0 => {
            // Q: Cosmic Binding
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(u.radius));
            const vis_proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = 0,
                .range = 9999.0,
                .width = q_half_width,
                .dmg = 0,
                .dtype = .magic,
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .ability = &def.abilities[0],
                .color = style.gold,
                .size = 48,
            });
            if (g.fields.spawnGroundZone(e, u.team, start, @floatFromInt(ctx.spell.rank), 2.0, 0, ctx.dmg, .magic)) |idx| {
                g.fields.list[idx].tag = tag_q_bolt;
                g.fields.list[idx].slot = 0;
                g.fields.list[idx].no_vfx = true;
                g.fields.list[idx].p2 = dir;
                g.fields.list[idx].arm_t = q_range;
                g.fields.list[idx].half_width = q_half_width;
                g.fields.list[idx].target = .none;
                g.fields.list[idx].anchor_ent = vis_proj;
            } else {
                killQProj(g, vis_proj);
            }
        },
        1 => {
            // W: Caretaker's Shrine
            ensureWCharges(h);
            if (h.spell.charges[1].charges >= h.kit.dyn.u[2]) {
                _ = c.spellbook.consumeCharge(h, 1);
            }
            h.kit.dyn.u[2] = h.spell.charges[1].charges;

            const cur_shrines = countShrines(g, e);
            if (cur_shrines.count >= w_max_shrines) {
                if (cur_shrines.oldest) |old_idx| g.fields.list[old_idx] = .{};
            }
            const delta = ctx.cursor.sub(pos);
            const len = @min(delta.len(), w_range);
            const dst = g.nav.snap(pos.add(delta.norm().mul(len)));
            const ri = c.rankIdx(ctx.spell.rank, 5);
            const min_heal = 25.0 + 25.0 * @as(f32, @floatFromInt(ri)) + 0.40 * ctx.stats.ap;
            const ms_bonus = 0.20 + 0.025 * @as(f32, @floatFromInt(ri)) + 0.0006 * ctx.stats.ap;
            if (g.fields.spawnGroundZone(e, u.team, dst, w_shrine_radius, 100000.0, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_shrine;
                g.fields.list[idx].slot = 1;
                g.fields.list[idx].charge_dur = w_charge_time;
                g.fields.list[idx].heal = min_heal;
                g.fields.list[idx].arm_t = ms_bonus;
            }
            g.emit(.{ .area = .{ .p = dst, .dir = 0, .radius = w_shrine_radius, .a = &def.abilities[1], .src = e, .variant = 2 } });
        },
        2 => {
            // E: Magical Journey
            const tun = findTunnel(g, pos, ctx.cursor) orelse return;
            if (g.fields.spawnGroundZone(e, u.team, tun.entry, e_portal_radius, e_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_e_tunnel;
                g.fields.list[idx].shape = .segment;
                g.fields.list[idx].slot = 2;
                g.fields.list[idx].half_width = e_portal_radius;
                g.fields.list[idx].p2 = tun.exit;
            }
            g.emit(.{ .area = .{ .p = tun.entry, .dir = tun.exit.sub(tun.entry).angle(), .radius = e_portal_radius, .a = &def.abilities[2], .src = e } });
        },
        3 => {
            // R: Tempered Fate
            const delta = ctx.cursor.sub(pos);
            const dir = c.dirTo(pos, ctx.cursor);
            const len = @min(delta.len(), r_range);
            const dst = pos.add(dir.mul(len));
            const flight_t = @max(0.65, len / 2200.0);
            if (g.fields.spawnGroundZone(e, u.team, dst, r_radius, flight_t + 0.15, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_r_flight;
                g.fields.list[idx].slot = 3;
                g.fields.list[idx].no_vfx = true;
                g.fields.list[idx].p2 = pos;
            }
            g.fx(dst, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = r_radius, .team = u.team, .color = style.gold });
            if (len > 10.0) {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos,
                    .dir = dir,
                    .speed = len / flight_t,
                    .range = len,
                    .width = 40,
                    .dmg = 0,
                    .dtype = .magic,
                    .no_collide = true,
                    .blockable = false,
                    .reflectable = false,
                    .arc_h = 4.2,
                    .ability = &def.abilities[3],
                    .color = style.gold,
                    .size = 56,
                });
            }
        },
        else => {},
    }
}

fn stepQBolt(g: *Game, e: Entity, f: *c.field.Field) void {
    const from = f.p;
    const step = @min(q_speed * dt, f.arm_t);
    const next_p = from.add(f.p2.mul(step));
    const cc_dur = qCcDuration(@intFromFloat(@round(f.radius)));

    if (g.fields.checkProjectile(f.team, from, next_p, q_half_width)) |hit| {
        if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
            if (!f.target.isNone()) {
                if (findQTether(g, e, f.target, tag_q_tether_flight)) |tf| tf.* = .{};
            }
            killQProj(g, f.anchor_ent);
            f.* = .{};
            return;
        }
    }

    if (f.target.isNone()) {
        var first: Entity = .none;
        var best_d: f32 = std.math.floatMax(f32);
        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.targetable(r.e, f.team)) continue;
            const up = r.get(.pos).p;
            if (Vec2.segDist(up, from, next_p) > q_half_width + tu.radius) continue;
            const pd = up.sub(from).dot(f.p2);
            if (pd < best_d) {
                best_d = pd;
                first = r.e;
            }
        }
        if (!first.isNone()) {
            const fp = c.posOf(g, first);
            g.hit(.{ .src = e, .dst = first, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
            _ = c.effect.applyCc(g, e, first, .slow, cc_dur, q_slow_amt);
            f.target = first;
            f.p = fp;
            f.arm_t = q_tether_range;
            syncQProj(g, f.anchor_ent, fp, f.p2.angle());
            if (!f.anchor_ent.isNone()) if (g.w.get(f.anchor_ent, .proj)) |pr| {
                pr.vfx_variant = 1;
            };
            g.emit(.{ .area = .{ .p = fp, .dir = f.p2.angle(), .radius = 85, .a = &def.abilities[0], .src = e, .variant = 0 } });
            if (g.fields.spawnTether(e, .none, f.team, fp, 0, 1.0, 0, .magic)) |tidx| {
                g.fields.list[tidx].slot = 0;
                g.fields.list[tidx].tag = tag_q_tether_flight;
                g.fields.list[tidx].anchor_ent = first;
                g.fields.list[tidx].static_target = true;
                g.fields.list[tidx].resolve_pull = false;
                g.fields.list[tidx].p2 = fp;
            }
            return;
        }
        f.p = next_p;
        f.arm_t -= step;
        syncQProj(g, f.anchor_ent, next_p, f.p2.angle());
        if (f.arm_t <= 0) {
            killQProj(g, f.anchor_ent);
            f.* = .{};
        }
    } else {
        // Stage 2: continue 300 units behind primary target; stun if hitting terrain or second enemy
        if (!g.nav.walkable(next_p)) {
            if (g.aliveUnit(f.target) != null) {
                _ = c.effect.applyCc(g, e, f.target, .stun, cc_dur, 0);
                g.emit(.{ .area = .{ .p = c.posOf(g, f.target), .dir = f.p2.angle(), .radius = 95, .a = &def.abilities[0], .src = e, .variant = 1 } });
            }
            g.emit(.{ .area = .{ .p = next_p, .dir = f.p2.angle() + std.math.pi, .radius = 85, .a = &def.abilities[0], .src = e, .variant = 1 } });
            if (findQTether(g, e, f.target, tag_q_tether_flight)) |tf| {
                tf.tag = tag_q_tether_stun;
                tf.p2 = next_p;
                tf.dur = cc_dur;
                tf.left = cc_dur;
            }
            killQProj(g, f.anchor_ent);
            f.* = .{};
            return;
        }
        var second: Entity = .none;
        var best_d: f32 = std.math.floatMax(f32);
        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |r| {
            if (r.e.eql(f.target)) continue;
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.targetable(r.e, f.team)) continue;
            const up = r.get(.pos).p;
            if (Vec2.segDist(up, from, next_p) > q_half_width + tu.radius) continue;
            const pd = up.sub(from).dot(f.p2);
            if (pd < best_d) {
                best_d = pd;
                second = r.e;
            }
        }
        if (!second.isNone()) {
            const sp = c.posOf(g, second);
            g.hit(.{ .src = e, .dst = second, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
            _ = c.effect.applyCc(g, e, second, .stun, cc_dur, 0);
            g.emit(.{ .area = .{ .p = sp, .dir = f.p2.angle() + std.math.pi, .radius = 95, .a = &def.abilities[0], .src = e, .variant = 1 } });
            if (g.aliveUnit(f.target) != null) {
                _ = c.effect.applyCc(g, e, f.target, .stun, cc_dur, 0);
                g.emit(.{ .area = .{ .p = c.posOf(g, f.target), .dir = f.p2.angle(), .radius = 95, .a = &def.abilities[0], .src = e, .variant = 1 } });
            }
            if (findQTether(g, e, f.target, tag_q_tether_flight)) |tf| {
                tf.tag = tag_q_tether_stun;
                tf.target = second;
                tf.static_target = false;
                tf.dur = cc_dur;
                tf.left = cc_dur;
            }
            killQProj(g, f.anchor_ent);
            f.* = .{};
            return;
        }
        f.p = next_p;
        f.arm_t -= step;
        syncQProj(g, f.anchor_ent, next_p, f.p2.angle());
        if (findQTether(g, e, f.target, tag_q_tether_flight)) |tf| {
            tf.p2 = next_p;
        }
        if (f.arm_t <= 0) {
            if (findQTether(g, e, f.target, tag_q_tether_flight)) |tf| tf.* = .{};
            killQProj(g, f.anchor_ent);
            f.* = .{};
        }
    }
}

fn stepShrine(g: *Game, e: Entity, f: *c.field.Field) void {
    const elapsed = f.dur - f.left;
    if (elapsed >= w_charge_time and f.tick_acc == 0) {
        f.tick_acc = 1.0;
        g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = w_shrine_radius, .a = &def.abilities[1], .src = e, .variant = 1 } });
    }
    if (elapsed <= w_vision_dur) {
        var rq = g.w.query(&.{ .unit, .pos });
        while (rq.next()) |r| {
            const ru = r.get(.unit);
            if (ru.alive and ru.team != f.team and r.get(.pos).p.dist(f.p) <= 350.0) {
                ru.reveal = @max(ru.reveal, 0.25);
            }
        }
    }
    // Check enemy hero stepping on shrine -> destroys it
    for (g.heroes[1 - f.team]) |enemy| {
        if (g.aliveUnit(enemy) == null) continue;
        const eu = g.w.get(enemy, .unit).?;
        if (c.posOf(g, enemy).dist(f.p) <= f.radius + eu.radius) {
            f.* = .{};
            return;
        }
    }
    // Check allied hero (or Bard) stepping on shrine -> heal + MS
    for (g.heroes[f.team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        const au = g.w.get(ally, .unit).?;
        if (c.posOf(g, ally).dist(f.p) <= f.radius + au.radius) {
            const charge = std.math.clamp(elapsed / w_charge_time, 0.0, 1.0);
            const heal_amt = f.heal * (1.0 + charge);
            _ = c.effect.healUnit(g, e, ally, heal_amt);
            if (g.w.get(ally, .buffs)) |ab| {
                ab.add(.{ .kind = .ms, .value = f.arm_t, .time = 1.0, .dur = 1.0, .src = e });
            }
            g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 0 } });
            f.* = .{};
            return;
        }
    }
}

fn stepTunnel(g: *Game, e: Entity, f: *const c.field.Field) void {
    for (0..2) |t| {
        for (g.heroes[t]) |he| {
            if (g.aliveUnit(he) == null) continue;
            const hu = g.w.get(he, .unit).?;
            const hb = g.w.get(he, .buffs) orelse continue;
            if (c.effect.blocksDash(hb) or findMarker(hb, e, tag_e_cd) != null) continue;
            const hm = g.w.get(he, .mover) orelse continue;
            if (hm.dash_t > 0) continue;
            if (c.posOf(g, he).dist(f.p) <= f.radius) {
                const spd = if (hu.team == f.team) e_ally_speed else e_enemy_speed;
                const dist = c.posOf(g, he).dist(f.p2);
                if (c.effect.dashUnit(g, he, .{ .cursor = f.p2, .range = dist + 10.0, .speed = spd, .wall_mode = .free, .hide_body = true, .surf_y = 0.55 })) {
                    addMarker(hb, e, tag_e_cd, 1.5);
                    if (hu.team != f.team) hu.reveal = @max(hu.reveal, 1.5);
                }
            }
        }
    }
}

fn landTemperedFate(g: *Game, e: Entity, team: u8, center: Vec2) void {
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e } });
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const ru = r.get(.unit);
        if (!ru.alive) continue;
        if (r.get(.pos).p.dist(center) > r_radius + ru.radius) continue;
        if (ru.kind == .tower or ru.kind == .barracks or ru.kind == .core) {
            if (g.w.get(r.e, .tower)) |tw| tw.disabled = @max(tw.disabled, r_stasis_dur);
            if (g.w.get(r.e, .buffs)) |rb| rb.add(.{ .kind = .stasis, .time = r_stasis_dur, .src = e });
        } else if (g.w.get(r.e, .buffs)) |rb| {
            // Bypasses CC immunity (epic monsters / unstoppable) for stasis
            rb.add(.{ .kind = .stasis, .time = r_stasis_dur, .src = e });
            if (ru.team != team) {
                rb.add(.{ .kind = .stun, .time = r_stasis_dur, .src = e });
                ru.reveal = @max(ru.reveal, r_stasis_dur);
            }
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;
    const b = g.w.get(e, .buffs) orelse return;
    const hp = g.w.get(e, .health) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const pos = c.posOf(g, e);

    // First-tick init: start with 1 Meep + initial chime timer
    if (h.kit.dyn.u[4] == 0) {
        h.kit.dyn.u[4] = 1;
        h.kit.dyn.u[1] = 1;
        if (g.fields.spawnGroundZone(e, u.team, pos, 10, 0.5, 0, 0, .magic)) |idx| {
            g.fields.list[idx].tag = tag_chime_spawner;
            g.fields.list[idx].no_vfx = true;
        }
    }

    // W charges sync
    ensureWCharges(h);
    if (h.spell.charges[1].max > 1) {
        const ch = &h.spell.charges[1];
        const will_recharge = ch.charges < ch.max and ch.timer > 0 and ch.timer <= dt;
        h.kit.dyn.u[2] = ch.charges + @intFromBool(will_recharge);
    }

    // Meep recharge
    const chimes = h.kit.dyn.u[0];
    const cap_meeps = maxMeeps(chimes);
    if (h.kit.dyn.u[1] < cap_meeps) {
        if (findMarker(b, e, tag_meep_recharge) == null) {
            h.kit.dyn.u[1] += 1;
            if (h.kit.dyn.u[1] < cap_meeps) {
                addMarker(b, e, tag_meep_recharge, meepRechargeTime(chimes));
            }
        }
    }

    // Chime OOC MS buff
    if (findMarker(b, e, tag_chime_ms) == null) {
        h.kit.dyn.u[3] = 0;
    } else if (h.kit.dyn.u[3] > 0) {
        const ooc = (g.time - hp.last_hit >= 2.0) and (findMarker(b, e, tag_combat_recent) == null);
        if (ooc) {
            const ms_amt = @min(1.50, 0.24 + 0.14 * @as(f32, @floatFromInt(h.kit.dyn.u[3] - 1)));
            b.add(.{ .kind = .ms, .value = ms_amt, .time = 0.2, .src = e });
        }
    }

    // Process Bard fields
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        switch (f.tag) {
            tag_chime_spawner => if (f.left <= dt * 2.0) {
                spawnChime(g, e, u.team, pos);
                f.left = chime_spawn_interval;
                f.dur = chime_spawn_interval;
            },
            tag_chime => if (pos.dist(f.p) <= f.radius + u.radius) {
                collectChime(g, e, h, st, b);
                f.* = .{};
            },
            tag_q_bolt => stepQBolt(g, e, f),
            tag_shrine => stepShrine(g, e, f),
            tag_e_tunnel => stepTunnel(g, e, f),
            tag_r_flight => {
                const frac = std.math.clamp(1.0 - (f.left - 0.15) / @max(0.1, f.dur - 0.15), 0.0, 1.0);
                const cur_p = f.p2.add(f.p.sub(f.p2).mul(frac));
                var rq = g.w.query(&.{ .unit, .pos });
                while (rq.next()) |r| {
                    const ru = r.get(.unit);
                    if (ru.alive and ru.team != f.team and r.get(.pos).p.dist(cur_p) <= 400.0) {
                        ru.reveal = @max(ru.reveal, 0.25);
                    }
                }
                if (f.left <= 0.15 + dt) {
                    landTemperedFate(g, e, f.team, f.p);
                    f.* = .{};
                }
            },
            else => {},
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    const my_hp = g.w.get(e, .health) orelse return false;
    return switch (slot) {
        0 => if (dist <= q_range * 0.92) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            break :blk true;
        } else false,
        1 => if (my_hp.hp < my_hp.max * 0.8 and h.spell.charges[1].charges > 0) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            break :blk true;
        } else false,
        2 => false,
        3 => if (dist > 600 and dist <= r_range * 0.85 and ehp.hp < ehp.max * 0.65) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.4)) } });
            break :blk true;
        } else false,
        else => c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp),
    };
}

test "bard: meeps + chimes, Q two-target & wall stun, W shrine heal/destroy, E tunnel, R stasis" {
    const g = try c.testDuel(.bard);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(p, .hero).?;

    // 1. Passive Meeps empowered attack + Chime collection
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    try std.testing.expect(empoweredAttack(g, p, h));
    const mod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(mod.magic_bonus >= 35.0);

    // Spawn a chime at Bard's feet and verify collection restores MP and increments chimes
    h.mp = 100;
    const mp_before = h.mp;
    if (g.fields.spawnGroundZone(p, 0, c.posOf(g, p), chime_collect_radius, 60.0, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = tag_chime;
    }
    g.tick();
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[0]);
    try std.testing.expect(h.mp > mp_before);

    // 2. Q Cosmic Binding: hits first target + second minion behind -> stuns both!
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const m = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6920, .y = 7000 }, .prev = .{ .x = 6920, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = c.comp.Health{ .hp = 400, .max = 400 },
        .stats = c.data.Stats{ .hp = 400 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    const foe_hp_before_q = g.w.get(foe, .health).?.hp;
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before_q);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(m, .buffs).?.has(.stun));
    var saw_q_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.slot == 0 and f.tag == tag_q_tether_stun and f.left > 0) saw_q_tether = true;
    }
    try std.testing.expect(saw_q_tether);

    // 3. W Caretaker's Shrine: charge_dur set on placement, heals injured Bard and grants MS
    c.runSim(g, 2.0);
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 5900, .y = 7000 } } });
    c.runSim(g, 0.35);
    var saw_shrine_charge = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.tag == tag_shrine and f.left > 0 and f.charge_dur == w_charge_time) saw_shrine_charge = true;
    }
    try std.testing.expect(saw_shrine_charge);
    c.runSim(g, 0.55);
    g.w.get(p, .health).?.hp -= 400;
    const p_hp_before_w = g.w.get(p, .health).?.hp;
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(p, .health).?.hp > p_hp_before_w);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.ms));

    // 4. R Tempered Fate: telegraph_ring in flight, then stasis on enemy & ally & dragon
    const dragon = g.spawnMonster(.dragon, .{ .x = 7400, .y = 7000 }, 0, 10);
    g.teleport(foe, .{ .x = 7350, .y = 7000 });
    g.tick();
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7380, .y = 7000 } } });
    c.runSim(g, 0.1);
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == r_radius) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);
    c.runSim(g, 0.85);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stasis));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(dragon, .buffs).?.has(.stasis));

    // 5. E Magical Journey: find a nearby wall and open tunnel across it
    var wall_dir_pt: ?Vec2 = null;
    const p_pos = c.posOf(g, p);
    for (0..36) |ai| {
        const ang = @as(f32, @floatFromInt(ai)) * (std.math.tau / 36.0);
        const cand = p_pos.add(Vec2.fromAngle(ang).mul(500.0));
        if (findTunnel(g, p_pos, cand) != null) {
            wall_dir_pt = cand;
            break;
        }
    }
    if (wall_dir_pt) |wpt| {
        c.runSim(g, 2.0);
        h.mp = g.w.get(p, .stats).?.mp;
        g.command(p, .{ .cast = .{ .slot = 2, .at = wpt } });
        c.runSim(g, 0.5);
        var has_tunnel = false;
        for (g.fields.list) |f| {
            if (f.kind == .ground_zone and f.tag == tag_e_tunnel and f.slot == 2 and f.shape == .segment and f.left > 0) has_tunnel = true;
        }
        try std.testing.expect(has_tunnel);
    }
}

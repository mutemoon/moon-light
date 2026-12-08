//! Caitlyn (皮城女警): P Headshot, Q Piltover Peacemaker, W Yordle Snap Trap, E 90 Caliber Net, R Ace in the Hole.
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const dt = c.dt;
const effect = c.effect;
const projectile = c.projectile;
const spellbook = c.spellbook;
const kits = c.kits;
const kit_api = c.kit_api;

const trap_tag: u8 = 77;
const trap_radius: f32 = 65;
const trap_arm_t: f32 = 1.0;
const trap_root_dur: f32 = 1.5;
const trap_mark_dur: f32 = 3.0;
const net_mark_dur: f32 = 2.0;
const trap_mark_val: f32 = 77.0;
const net_mark_val: f32 = 78.0;
const r_lock_mark_val: f32 = 79.0;

const q_range: f32 = 1300;
const q_speed: f32 = 2200;
const q_narrow_hw: f32 = 60;
const q_wide_hw: f32 = 90;

const r_range: f32 = 3500;
const r_speed: f32 = 3200;
const r_channel_dur: f32 = 1.0;
const r_cancel_cd: f32 = 5.0;

pub const def: data.HeroDef = .{
    .name = "凯特琳",
    .title = "皮城女警",
    .role = "射手",
    .lore = "皮尔特沃夫的传奇女警，擅长超远距离狙击、精准爆头与精密陷阱封锁。",
    .passive = .{
        "爆头",
        "第6次普攻（草丛中双倍充能）或攻击被捕兽夹/口径网标记的敌人时触发爆头，造成随等级和暴击率提升的额外物理伤害，并对标记目标拥有1300射程。",
    },
    .base = .{
        .hp = 580,
        .mp = 315,
        .hp_regen = 0.7,
        .mp_regen = 1.48,
        .ad = 62,
        .armor = 27,
        .mr = 30,
        .attack_speed = 0.681,
        .ms = 325,
        .range = 650,
    },
    .per = .{
        .hp = 123.77,
        .mp = 46.27,
        .hp_regen = 0.127,
        .mp_regen = 0.162,
        .ad = 4.40,
        .armor = 5.44,
        .mr = 1.50,
        .as_pct = 0.04,
    },
    .projectile_speed = 2500,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .trinity_force, .bastionbreaker },
    .abilities = .{
        .{
            .name = "皮城和平使者",
            .desc = "发射穿透弹，命中首个敌人后弹体变宽但伤害降为60%；被捕兽夹揭示的目标始终承受全额伤害。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 10,
            .cd_per = 1,
            .mana = 55,
            .dmg = 50,
            .dmg_per = 40,
            .ad = 1.25,
            .dtype = .physical,
            .range = q_range,
            .radius = q_narrow_hw,
            .speed = q_speed,
            .pierce = true,
            .windup = 0.625,
            .recover = 0.05,
        },
        .{
            .name = "约德尔捕兽夹",
            .desc = "布置陷阱，1秒后激活并束缚首个踩中敌人1.5秒，揭示目标并赋予爆头标记（最多储存3–5层充能）。",
            .kind = .special,
            .style = .wall_field,
            .cd = 0.5,
            .mana = 20,
            .range = 800,
            .radius = trap_radius,
            .cc = .root,
            .cc_dur = trap_root_dur,
        },
        .{
            .name = "90口径网",
            .desc = "向前发射减速网并向反方向后跳390单位，命中目标造成魔法伤害、50%减速并赋予爆头标记。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 16,
            .cd_per = 2,
            .mana = 75,
            .dmg = 80,
            .dmg_per = 50,
            .ap = 0.8,
            .dtype = .magic,
            .range = 800,
            .radius = 70,
            .speed = 1600,
            .windup = 0.15,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.50,
            .cc_dur = 1.0,
        },
        .{
            .name = "绝杀",
            .desc = "锁定3500范围内一名敌方英雄引导1秒后发射追踪狙击弹，造成随暴击率加成的巨额物理伤害；被取消时返还至5秒冷却。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 90,
            .mana = 100,
            .dmg = 300,
            .dmg_per = 175,
            .dtype = .physical,
            .range = r_range,
            .radius = 40,
            .speed = r_speed,
            .windup = 0.375,
            .recover = 0.05,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const d = data.hero(h.kind);
    const base_ad = d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn trapMaxForRank(rank: u8) u8 {
    return switch (rank) {
        1, 2 => 3,
        3, 4 => 4,
        else => 5,
    };
}

fn trapRechargeForRank(rank: u8) f32 {
    return 26.0 - 4.0 * @as(f32, @floatFromInt(rank -| 1));
}

fn syncTrapCharges(h: *comp.Hero, st: data.Stats) void {
    if (h.rank[1] == 0) return;
    const max_c = trapMaxForRank(h.rank[1]);
    const recharge = trapRechargeForRank(h.rank[1]) * 100.0 / (100.0 + st.haste);
    if (h.kit.dyn.u[1] == 0) {
        spellbook.initCharges(h, 1, max_c, recharge, max_c);
        h.kit.dyn.u[1] = h.rank[1];
    } else if (h.kit.dyn.u[1] != h.rank[1]) {
        const ch = &h.spell.charges[1];
        ch.max = max_c;
        ch.recharge = @max(0.1, recharge);
        if (ch.timer > ch.recharge) ch.timer = ch.recharge;
        if (ch.charges < ch.max and ch.timer <= 0) ch.timer = ch.recharge;
        h.kit.dyn.u[1] = h.rank[1];
    }
}

fn setMarkBuff(g: *Game, src: Entity, dst: Entity, val: f32, dur: f32) void {
    const bf = g.w.get(dst, .buffs) orelse return;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
            bx.time = @max(bx.time, dur);
            return;
        }
    }
    bf.add(.{ .kind = .stats, .value = val, .time = dur, .src = src });
}

fn clearMarkBuff(g: *Game, src: Entity, dst: Entity, val: f32) void {
    if (dst.isNone()) return;
    const bf = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
            bx.* = .{};
            changed = true;
        }
    }
    if (changed) bf.settle();
}

fn hasMarkBuff(g: *const Game, src: Entity, dst: Entity, val: f32) bool {
    const bf = g.w.get(dst, .buffs) orelse return false;
    for (bf.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02 and bx.time > 0) return true;
    }
    return false;
}

fn hasActiveMark(g: *const Game, h: *const comp.Hero) bool {
    if (h.kit.dyn.f[1] > 0 and !h.kit.dyn.ent[1].isNone()) {
        if (g.w.get(h.kit.dyn.ent[1], .unit)) |u| if (u.alive) return true;
    }
    if (h.kit.dyn.f[2] > 0) return true;
    return false;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const a = &data.hero(h.kind).abilities[slot];
    if (slot == 0 and h.rank[0] > 0) {
        return 55.0 + 5.0 * @as(f32, @floatFromInt(h.rank[0] -| 1));
    }
    return a.mana;
}

pub fn extraRange(h: *const comp.Hero) f32 {
    if ((h.kit.dyn.f[1] > 0 and !h.kit.dyn.ent[1].isNone()) or h.kit.dyn.f[2] > 0) {
        return 650.0;
    }
    return 0;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    _ = h;
    return slot == 0 or slot == 1 or slot == 3;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = e;
    return h.kit.dyn.u[0] >= 5 or hasActiveMark(g, h);
}

fn findUltTarget(g: *Game, e: Entity, team: u8, pos: Vec2, cursor: ?Vec2) Entity {
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        if (!g.aimable(fe, team) or kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(pos) > r_range) continue;
        const score = if (cursor) |cur| fp.dist(cur) else fp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = fe;
        }
    }
    return best;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 3) {
        return !findUltTarget(g, e, c.teamOf(g, e), c.posOf(g, e), cursor).isNone();
    }
    return true;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const st = g.w.get(e, .stats).?.*;
    syncTrapCharges(h, st);

    // Emit Q and E windup telegraphs and R windup target lock-on.
    if (h.cast.slot == 0) {
        if (h.kit.dyn.u[2] == 0) {
            h.kit.dyn.u[2] = 1;
            const my_pos = c.posOf(g, e);
            const q_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + dt,
                .radius = q_range,
                .width = q_narrow_hw,
                .dir = q_dir.angle(),
                .to = my_pos.add(q_dir.mul(q_range)),
                .team = c.teamOf(g, e),
                .color = def.abilities[0].color,
            });
        }
    } else {
        h.kit.dyn.u[2] = 0;
    }

    if (h.cast.slot == 2) {
        if (h.kit.dyn.u[3] == 0) {
            h.kit.dyn.u[3] = 1;
            const my_pos = c.posOf(g, e);
            const e_dir = c.dirTo(my_pos, h.cast.at);
            const e_ab = &def.abilities[2];
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + dt,
                .radius = e_ab.range,
                .width = e_ab.radius,
                .dir = e_dir.angle(),
                .to = my_pos.add(e_dir.mul(e_ab.range)),
                .team = c.teamOf(g, e),
                .color = e_ab.color,
            });
        }
    } else {
        h.kit.dyn.u[3] = 0;
    }

    if (h.cast.slot == 3) {
        if (h.kit.dyn.u[4] == 0) {
            h.kit.dyn.u[4] = 1;
            const my_pos = c.posOf(g, e);
            const tgt = findUltTarget(g, e, c.teamOf(g, e), my_pos, h.cast.at);
            h.kit.dyn.ent[0] = tgt;
            if (!tgt.isNone()) {
                if (g.w.get(tgt, .unit)) |tu| tu.reveal = @max(tu.reveal, def.abilities[3].windup + 0.25);
                setMarkBuff(g, e, tgt, r_lock_mark_val, def.abilities[3].windup + r_channel_dur + 0.1);
                g.fx(c.posOf(g, tgt), .{
                    .kind = .telegraph_ring,
                    .dur = def.abilities[3].windup + r_channel_dur,
                    .radius = 115,
                    .team = c.teamOf(g, e),
                    .color = def.abilities[3].color,
                });
            }
        }
    } else if (h.kit.dyn.u[4] == 1) {
        h.kit.dyn.u[4] = 0;
        if (h.kit.dyn.u[6] == 0 and !h.kit.dyn.ent[0].isNone()) {
            clearMarkBuff(g, e, h.kit.dyn.ent[0], r_lock_mark_val);
            h.kit.dyn.ent[0] = .none;
        }
    }

    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] = @max(0.0, h.kit.dyn.f[1] - dt);
        if (h.kit.dyn.f[1] <= 0 or g.aliveUnit(h.kit.dyn.ent[1]) == null) {
            clearMarkBuff(g, e, h.kit.dyn.ent[1], trap_mark_val);
            h.kit.dyn.f[1] = 0;
            h.kit.dyn.ent[1] = .none;
        }
    }
    if (h.kit.dyn.f[2] > 0) {
        h.kit.dyn.f[2] = @max(0.0, h.kit.dyn.f[2] - dt);
    }

    // Detect enemies rooted by Caitlyn's Yordle Snap Trap and check active net marks.
    var has_net_mark = false;
    var bq = g.w.query(&.{ .buffs, .unit, .pos });
    while (bq.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive) continue;
        const bf = r.get(.buffs);
        var trap_snapped = false;
        for (&bf.list) |*x| {
            if (x.kind == .root and x.src.eql(e) and x.dur == 0) {
                x.dur = 1.0;
                trap_snapped = true;
            } else if (x.kind == .stats and x.src.eql(e) and @abs(x.value - net_mark_val) < 0.02 and x.time > 0) {
                has_net_mark = true;
            }
        }
        if (trap_snapped) {
            h.kit.dyn.ent[1] = r.e;
            h.kit.dyn.f[1] = trap_mark_dur;
            tu.reveal = @max(tu.reveal, trap_mark_dur);
            setMarkBuff(g, e, r.e, trap_mark_val, trap_mark_dur);
            g.emit(.{ .area = .{ .p = r.get(.pos).p, .dir = 0, .radius = trap_radius, .a = &def.abilities[1], .src = e } });
        }
    }
    if (!has_net_mark) h.kit.dyn.f[2] = 0;

    // Widen Piltover Peacemaker after its first hit and scale subsequent damage to 60%.
    if (!h.kit.dyn.ent[2].isNone()) {
        if (g.w.get(h.kit.dyn.ent[2], .proj)) |qp| {
            if (qp.nhits > 0) {
                if (qp.vfx_variant == 0) {
                    qp.vfx_variant = 1;
                    g.emit(.{ .area = .{ .p = c.posOf(g, h.kit.dyn.ent[2]), .dir = qp.dir.angle(), .radius = q_wide_hw, .a = &def.abilities[0], .src = e } });
                }
                qp.width = q_wide_hw;
                qp.dmg = h.kit.dyn.f[4] * 0.60;
            }
            if (qp.left <= 0) h.kit.dyn.ent[2] = .none;
        } else {
            h.kit.dyn.ent[2] = .none;
        }
    }

    if (!h.kit.dyn.ent[3].isNone()) {
        if (g.w.get(h.kit.dyn.ent[3], .proj)) |ep| {
            if (ep.left <= 0) h.kit.dyn.ent[3] = .none;
        } else {
            h.kit.dyn.ent[3] = .none;
        }
    }

    // Handle R channel: keep target revealed, face target, or refund to 5s on interrupt/loss.
    if (h.kit.dyn.u[6] == 1) {
        const ch = &h.kit.dyn.channel;
        if (!ch.active) {
            h.kit.dyn.u[6] = 0;
            clearMarkBuff(g, e, h.kit.dyn.ent[0], r_lock_mark_val);
            h.kit.dyn.ent[0] = .none;
            h.cd[3] = @min(h.cd[3], r_cancel_cd);
            h.cast_lock = 0;
        } else if (ch.slot == 3) {
            if (g.aliveUnit(ch.target)) |tu| {
                tu.reveal = @max(tu.reveal, 0.25);
                if (g.w.get(e, .unit)) |su| su.reveal = @max(su.reveal, 0.25);
                if (g.w.get(e, .pos)) |pos| {
                    pos.face = c.posOf(g, ch.target).sub(pos.p).angle();
                }
            } else {
                clearMarkBuff(g, e, ch.target, r_lock_mark_val);
                h.kit.dyn.ent[0] = .none;
                ch.* = .{};
                h.kit.dyn.u[6] = 0;
                h.cd[3] = @min(h.cd[3], r_cancel_cd);
                h.cast_lock = 0;
            }
        }
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) kit_api.BasicAttackMod {
    const st = g.w.get(e, .stats).?.*;
    const u = g.w.get(e, .unit).?;
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};

    const is_trapped = target.eql(h.kit.dyn.ent[1]) and h.kit.dyn.f[1] > 0;
    const is_netted = h.kit.dyn.f[2] > 0 and hasMarkBuff(g, e, target, net_mark_val);
    const is_stacked = h.kit.dyn.u[0] >= 5;

    if (!is_trapped and !is_netted and !is_stacked) {
        const gain: u8 = if (u.brush != 0) 2 else 1;
        h.kit.dyn.u[0] = @min(5, h.kit.dyn.u[0] + gain);
        return .{};
    }

    var trap_bonus: f32 = 0;
    if (is_trapped) {
        clearMarkBuff(g, e, target, trap_mark_val);
        h.kit.dyn.f[1] = 0;
        h.kit.dyn.ent[1] = .none;
        if (h.rank[1] > 0) {
            const w_rank: f32 = @floatFromInt(h.rank[1] -| 1);
            trap_bonus = 35.0 + 45.0 * w_rank + 0.30 * bonusAd(h, st);
        }
    } else if (is_netted) {
        clearMarkBuff(g, e, target, net_mark_val);
        h.kit.dyn.f[2] = 0;
    } else {
        h.kit.dyn.u[0] = 0;
    }

    const base_scale: f32 = if (tu.kind != .hero)
        1.10
    else if (h.level >= 13)
        1.00
    else if (h.level >= 7)
        0.80
    else
        0.60;
    const crit_scale = st.crit * (1.0 + st.crit_dmg);
    const bonus = st.ad * (base_scale + crit_scale) + trap_bonus;

    return .{
        .bonus = bonus,
        .hit_style = data.hero(h.kind).abilities[0].style,
        .vfx_slot = 3,
        .vfx_variant = 1,
    };
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure() or !flags.ability or flags.proc) return;

    const dst_pos = c.posOf(g, dst);

    // Check 90 Caliber Net projectile impact first to grant Net Headshot mark.
    if (!h.kit.dyn.ent[3].isNone()) {
        if (g.w.get(h.kit.dyn.ent[3], .proj)) |ep| {
            if (c.posOf(g, h.kit.dyn.ent[3]).dist(dst_pos) <= ep.width + tu.radius + 90.0) {
                h.kit.dyn.f[2] = net_mark_dur;
                setMarkBuff(g, src, dst, net_mark_val, net_mark_dur);
                h.kit.dyn.ent[3] = .none;
                return;
            }
        }
    }

    // Trapped targets take full Piltover Peacemaker damage even after the bolt has widened.
    if (dst.eql(h.kit.dyn.ent[1]) and h.kit.dyn.f[1] > 0 and !h.kit.dyn.ent[2].isNone()) {
        if (g.w.get(h.kit.dyn.ent[2], .proj)) |qp| {
            const hit_by_q = for (qp.hits[0..qp.nhits]) |he| {
                if (he.eql(dst)) break true;
            } else false;
            if (hit_by_q and qp.dmg < h.kit.dyn.f[4] * 0.9) {
                const q_ability = &data.hero(h.kind).abilities[0];
                g.hit(.{
                    .src = src,
                    .dst = dst,
                    .amount = h.kit.dyn.f[4] * 0.40,
                    .dtype = .physical,
                    .flags = .{ .ability = true, .proc = true },
                    .style = q_ability.style,
                });
            }
        }
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    if (slot != 3) return;
    h.kit.dyn.u[6] = 0;
    h.cast_lock = 0;
    clearMarkBuff(g, e, h.kit.dyn.ent[0], r_lock_mark_val);
    clearMarkBuff(g, e, target, r_lock_mark_val);
    h.kit.dyn.ent[0] = .none;
    if (g.aliveUnit(target) == null) {
        h.cd[3] = @min(h.cd[3], r_cancel_cd);
        return;
    }
    const u = g.w.get(e, .unit) orelse return;
    const r_ability = &data.hero(h.kind).abilities[3];
    const my_pos = c.posOf(g, e);
    const dir = c.dirTo(my_pos, c.posOf(g, target));
    const start = my_pos.add(dir.mul(u.radius));
    _ = projectile.spawnHoming(g, .{
        .src = e,
        .team = u.team,
        .start = start,
        .target = target,
        .speed = r_speed,
        .dmg = h.kit.dyn.f[6],
        .dtype = .physical,
        .flags = .{ .ability = true },
        .ability = r_ability,
        .color = r_ability.color,
        .size = 40,
    });
    g.emit(.{ .area = .{ .p = start, .dir = dir.angle(), .radius = 40, .a = r_ability, .src = e, .variant = 1 } });
}

fn trimOldestTrap(g: *Game, owner: Entity, max_traps: u8) void {
    while (true) {
        var count: u8 = 0;
        var oldest_idx: ?usize = null;
        var oldest_left: f32 = std.math.floatMax(f32);
        for (g.fields.list, 0..) |f, i| {
            if (f.kind != .trap or f.left <= 0 or !f.owner.eql(owner) or f.tag != trap_tag) continue;
            count += 1;
            if (f.left < oldest_left) {
                oldest_left = f.left;
                oldest_idx = i;
            }
        }
        if (count < max_traps) break;
        if (oldest_idx) |idx| {
            g.fields.list[idx] = .{};
        } else break;
    }
}

pub fn special(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const rank = ctx.spell.rank;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    const dir = c.dirTo(pos, ctx.cursor);

    switch (ctx.slot) {
        0 => {
            const r_f: f32 = @floatFromInt(rank -| 1);
            const ad_ratio = 1.25 + 0.20 * r_f;
            const full_dmg = 50.0 + 40.0 * r_f + ad_ratio * ctx.stats.ad;
            h.kit.dyn.f[4] = full_dmg;
            const q_ability = &data.hero(h.kind).abilities[0];
            h.kit.dyn.ent[2] = projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = q_speed,
                .range = q_range,
                .width = q_narrow_hw,
                .dmg = full_dmg,
                .dtype = .physical,
                .flags = .{ .ability = true },
                .pierce = true,
                .ability = q_ability,
                .color = a.color,
                .size = 45,
            });
        },
        1 => {
            const dist = @min(ctx.cursor.sub(pos).len(), a.range);
            const trap_pos = g.nav.snap(pos.add(dir.mul(dist)));
            const max_traps = trapMaxForRank(rank);
            trimOldestTrap(g, e, max_traps);
            const trap_dur = 25.0 + 5.0 * @as(f32, @floatFromInt(rank));
            if (g.fields.spawnTrap(e, u.team, trap_pos, trap_radius, trap_arm_t, trap_dur, 0, .physical, .root, trap_root_dur, 1.0, trap_tag)) |idx| {
                g.fields.list[idx].slot = 1;
            }
            g.fx(trap_pos, .{ .kind = .telegraph_ring, .dur = trap_arm_t, .radius = trap_radius, .team = u.team, .color = a.color });
        },
        2 => {
            const e_ability = &data.hero(h.kind).abilities[2];
            h.kit.dyn.ent[3] = projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = a.radius,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .pierce = false,
                .ability = e_ability,
                .color = a.color,
                .size = 38,
            });
            _ = effect.dashUnit(g, e, .{
                .cursor = pos.sub(dir.mul(390.0)),
                .range = 390.0,
                .speed = 1100.0,
                .wall_mode = .cross_if_landable,
            });
            if (g.w.get(e, .pos)) |p_comp| p_comp.face = dir.angle();
        },
        3 => {
            const target = findUltTarget(g, e, u.team, pos, ctx.cursor);
            if (target.isNone()) {
                h.kit.dyn.u[4] = 0;
                h.kit.dyn.ent[0] = .none;
                h.cd[3] = @min(h.cd[3], r_cancel_cd);
                return;
            }
            const r_f: f32 = @floatFromInt(rank -| 1);
            const crit_mult = 1.0 + ctx.stats.crit * (0.30 + 0.30 * ctx.stats.crit_dmg);
            h.kit.dyn.f[6] = (300.0 + 175.0 * r_f + bonusAd(h, ctx.stats)) * crit_mult;
            const had_windup_fx = h.kit.dyn.u[4] == 1;
            h.kit.dyn.u[4] = 0;
            h.kit.dyn.u[6] = 1;
            h.kit.dyn.ent[0] = target;
            h.cast_lock = @max(h.cast_lock, r_channel_dur);
            u.reveal = @max(u.reveal, r_channel_dur + 0.25);
            if (g.w.get(target, .unit)) |tu| tu.reveal = @max(tu.reveal, r_channel_dur + 0.25);
            setMarkBuff(g, e, target, r_lock_mark_val, r_channel_dur + 0.1);
            if (!had_windup_fx) {
                g.fx(c.posOf(g, target), .{
                    .kind = .telegraph_ring,
                    .dur = r_channel_dur,
                    .radius = 115,
                    .team = u.team,
                    .color = a.color,
                });
            }
            c.startChannel(h, 3, r_channel_dur, ctx.cursor, target, false);
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = a;
    switch (slot) {
        0 => if (dist <= 1150) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= 750) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.3)) } });
            return true;
        },
        2 => if (dist <= 450) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (canCast(g, e, h, 3, tp) and dist > st.range + 150 and dist <= r_range and ehp.hp < ehp.max * 0.55) {
            _ = p;
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "caitlyn kit" {
    if (@hasField(data.HeroKind, "caitlyn")) {
        const g = try c.testDuel(@field(data.HeroKind, "caitlyn"));
        defer g.destroy();

        const enemy = g.heroes[1][0];
        while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
        g.teleport(g.player, .{ .x = 6700, .y = 6700 });
        g.teleport(enemy, .{ .x = 7100, .y = 7100 });
        g.tick();

        const cait_h = g.w.get(g.player, .hero).?;

        // W trap arms after 1.0s with telegraph_ring & slot 1, roots enemy for 1.5s, marks, and grants 1300 Headshot range.
        const epos = c.posOf(g, enemy);
        g.command(g.player, .{ .cast = .{ .slot = 1, .at = epos } });
        g.tick();
        var saw_w_telegraph = false;
        var fq_w = g.w.query(&.{.fx});
        while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == trap_radius) {
            saw_w_telegraph = true;
        };
        try std.testing.expect(saw_w_telegraph);
        var saw_trap_slot = false;
        for (g.fields.list) |fld| if (fld.kind == .trap and fld.owner.eql(g.player) and fld.slot == 1) {
            saw_trap_slot = true;
        };
        try std.testing.expect(saw_trap_slot);
        c.runSim(g, 1.15);
        try std.testing.expect(g.w.get(enemy, .buffs).?.has(.root));
        try std.testing.expect(hasMarkBuff(g, g.player, enemy, trap_mark_val));
        try std.testing.expect(extraRange(cait_h) >= 650.0);

        // Headshot from long range hits trapped enemy and consumes mark.
        g.teleport(g.player, .{ .x = 6350, .y = 6350 });
        g.tick();
        const hp_before_hs = g.w.get(enemy, .health).?.hp;
        g.command(g.player, .{ .attack = enemy });
        c.runSim(g, 0.9);
        try std.testing.expect(g.w.get(enemy, .health).?.hp < hp_before_hs);
        try std.testing.expect(!hasMarkBuff(g, g.player, enemy, trap_mark_val));

        // E 90 Caliber Net emits telegraph_rect during windup, fires bolt, back-dashes Caitlyn, slows & marks.
        g.teleport(g.player, .{ .x = 6750, .y = 6750 });
        g.tick();
        const x_before_e = c.posOf(g, g.player).x;
        g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.08);
        var saw_e_telegraph = false;
        var fq_e = g.w.query(&.{.fx});
        while (fq_e.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
            saw_e_telegraph = true;
        };
        try std.testing.expect(saw_e_telegraph);
        c.runSim(g, 0.65);
        try std.testing.expect(c.posOf(g, g.player).x < x_before_e - 100.0);
        try std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));
        try std.testing.expect(hasMarkBuff(g, g.player, enemy, net_mark_val));

        // Q Piltover Peacemaker emits telegraph_rect during windup, pierces, widens (vfx_variant == 1), and damages enemy.
        const hp_before_q = g.w.get(enemy, .health).?.hp;
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.25);
        var saw_q_telegraph = false;
        var fq_q = g.w.query(&.{.fx});
        while (fq_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == q_narrow_hw) {
            saw_q_telegraph = true;
        };
        try std.testing.expect(saw_q_telegraph);
        c.runSim(g, 1.0);
        try std.testing.expect(g.w.get(enemy, .health).?.hp < hp_before_q);

        // R Ace in the Hole locks on during 0.375s windup, channels 1.0s with ent[0] = enemy, then snipes up to 3500 units away.
        g.teleport(enemy, .{ .x = 8900, .y = 8900 });
        g.tick();
        const hp_before_r = g.w.get(enemy, .health).?.hp;
        g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.20);
        try std.testing.expect(cait_h.kit.dyn.ent[0].eql(enemy));
        try std.testing.expect(hasMarkBuff(g, g.player, enemy, r_lock_mark_val));
        c.runSim(g, 0.50);
        try std.testing.expect(cait_h.kit.dyn.channel.active);
        try std.testing.expect(cait_h.kit.dyn.ent[0].eql(enemy));
        c.runSim(g, 1.8);
        try std.testing.expect(g.w.get(enemy, .health).?.hp < hp_before_r);
        try std.testing.expect(cait_h.kit.dyn.ent[0].isNone());
        try std.testing.expect(!hasMarkBuff(g, g.player, enemy, r_lock_mark_val));
    }
}

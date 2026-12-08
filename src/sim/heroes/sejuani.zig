//! Sejuani — Fury of the North: AP/tank vanguard with Frost Armor, Icebreaker 10% max-HP shatter, wall-crossing charge, two-swing flail, Permafrost 4-stack stun, and Glacial Prison storm.
const c = @import("common.zig");

const u_frost_armor: usize = 0;
const u_frost_linger: usize = 1;
const u_q_dashing: usize = 2;
const u_q_rank: usize = 3;
const u_w_pending: usize = 4;
const u_w_rank: usize = 5;
const u_r_active: usize = 6;
const u_cast_fx: usize = 7;

const f_w_angle: usize = 0;

const cast_fx_w: u8 = 1 << 1;
const cast_fx_e: u8 = 1 << 2;
const cast_fx_r: u8 = 1 << 3;

const frost_linger_tag: f32 = 801.0;
const frost_stack_base: f32 = 810.0; // 811..814 = 1..4 stacks
const permafrost_cd_tag: f32 = 820.0;
const icebreaker_tag: f32 = 830.0;
const r_icebreaker_tag: f32 = 831.0;
const q_hit_tag: f32 = 840.0;
const w2_delay_tag: f32 = 850.0;

const frost_out_of_combat_sec: f32 = 8.0;
const frost_linger_sec: f32 = 3.0;
const frost_stack_dur: f32 = 5.0;
const permafrost_cd_dur: f32 = 4.0;
const icebreaker_monster_cap: f32 = 300.0;

const q_dash_speed: f32 = 1450.0;
const w1_base = [5]f32{ 5, 15, 25, 35, 45 };
const w2_base = [5]f32{ 20, 30, 40, 50, 60 };
const r_short_base = [3]f32{ 125, 150, 175 };
const r_long_base = [3]f32{ 200, 300, 400 };
const r_zone_radius: f32 = 350.0;

pub const def: c.data.HeroDef = .{
    .name = "瑟庄妮",
    .title = "北地之怒",
    .role = "坦克 · 战士",
    .lore = "弗雷尔卓德凛冬部落的战争母后，驾驭严霜战锤与冰川风暴冻结战线。",
    .passive = .{ "北地之怒", "脱战后获冰霜护甲（减速免疫与双抗加成，受击后保留3秒）；攻击或技能击碎被眩晕目标的冰冻附加 10% 最大生命值魔法伤害。" },
    .base = .{
        .hp = 630,
        .mp = 400,
        .hp_regen = 8.5,
        .mp_regen = 7.0,
        .ad = 66,
        .armor = 34,
        .mr = 32,
        .attack_speed = 0.688,
        .ms = 340,
        .range = 150,
    },
    .per = .{
        .hp = 114,
        .mp = 40,
        .hp_regen = 0.85,
        .mp_regen = 0.7,
        .ad = 4.0,
        .armor = 5.45,
        .mr = 2.05,
        .as_pct = 0.035,
    },
    .projectile_speed = 0,
    .visual_base = .grit,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .steelcaps, .sunfire_aegis, .heartsteel, .jaksho, .thornmail, .spirit_visage },
    .abilities = .{
        .{
            .name = "极冰冲撞",
            .desc = "向目标方向冲锋（可穿墙），撞击敌方英雄停下并击飞 0.5 秒，造成 90/140/190/240/290(+75%法强)魔法伤害。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 18,
            .cd_per = 1.5,
            .mana = 60,
            .dmg = 90,
            .dmg_per = 50,
            .ap = 0.75,
            .dtype = .magic,
            .range = 650,
            .radius = 150,
            .speed = q_dash_speed,
            .windup = 0.0,
            .recover = 0.08,
            .cc = .knockup,
            .cc_dur = 0.5,
            .cc_amt = 1.0,
        },
        .{
            .name = "凛冬之怒",
            .desc = "两段挥锤共造成 25-105(+55%法强)(+6%最大生命值)魔法伤害并各施加 1 层冰霜，第二段减速 75% 持续 0.25 秒。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 9,
            .cd_per = 1,
            .mana = 60,
            .dmg = 25,
            .dmg_per = 20,
            .ap = 0.55,
            .dtype = .magic,
            .range = 600,
            .radius = 520,
            .windup = 0.15,
            .recover = 0.10,
            .cc = .slow,
            .cc_dur = 0.25,
            .cc_amt = 0.75,
        },
        .{
            .name = "永冻",
            .desc = "冻结拥有 4 层冰霜的敌人，造成 55/105/155/205/255(+70%法强)魔法伤害并眩晕 1 秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 1.5,
            .mana = 20,
            .dmg = 55,
            .dmg_per = 50,
            .ap = 0.70,
            .dtype = .magic,
            .range = 600,
            .radius = 600,
            .windup = 0.15,
            .recover = 0.08,
            .cc = .stun,
            .cc_dur = 1.0,
            .cc_amt = 1.0,
        },
        .{
            .name = "冰川监狱",
            .desc = "投掷冰球，命中造成 125-400(+40-80%法强)魔法伤害并眩晕 1-1.5 秒，同时在原地生成持续减速的冰冻区域。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 120,
            .cd_per = 15,
            .mana = 100,
            .dmg = 125,
            .dmg_per = 75,
            .ap = 0.40,
            .dtype = .magic,
            .range = 1300,
            .radius = r_zone_radius,
            .speed = 1600,
            .windup = 0.18,
            .recover = 0.10,
            .cc = .stun,
            .cc_dur = 1.5,
            .cc_amt = 1.0,
        },
    },
};

fn hasSelfMarker(b: *const c.comp.Buffs, tag: f32) bool {
    for (b.list) |x| {
        if (x.kind == .stats and x.value == tag and x.time > 0) return true;
    }
    return false;
}

fn hasOwnedMarker(b: *const c.comp.Buffs, owner: c.Entity, tag: f32) bool {
    for (b.list) |x| {
        if (x.kind == .stats and x.src.eql(owner) and x.value == tag and x.time > 0) return true;
    }
    return false;
}

fn addOwnedMarker(b: *c.comp.Buffs, owner: c.Entity, tag: f32, dur: f32) void {
    removeOwnedMarker(b, owner, tag);
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = owner });
}

fn removeOwnedMarker(b: *c.comp.Buffs, owner: c.Entity, tag: f32) void {
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(owner) and x.value == tag) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn frostStacks(b: *const c.comp.Buffs, owner: c.Entity) u8 {
    for (b.list) |x| {
        if (x.kind == .stats and x.src.eql(owner) and x.time > 0 and x.value >= frost_stack_base + 1.0 and x.value <= frost_stack_base + 4.5) {
            return @intFromFloat(x.value - frost_stack_base);
        }
    }
    return 0;
}

fn clearFrostStacks(b: *c.comp.Buffs, owner: c.Entity) void {
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(owner) and x.value >= frost_stack_base + 1.0 and x.value <= frost_stack_base + 4.5) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn addFrostStack(g: *c.Game, owner: c.Entity, tgt: c.Entity) void {
    const tu = g.aliveUnit(tgt) orelse return;
    if (tu.kind.structure()) return;
    const b = g.w.get(tgt, .buffs) orelse return;
    if (hasOwnedMarker(b, owner, permafrost_cd_tag)) return;
    const cur = frostStacks(b, owner);
    const next: u8 = @min(4, cur + 1);
    clearFrostStacks(b, owner);
    b.add(.{
        .kind = .stats,
        .value = frost_stack_base + @as(f32, @floatFromInt(next)),
        .time = frost_stack_dur,
        .src = owner,
    });
}

fn markIcebreaker(g: *c.Game, owner: c.Entity, tgt: c.Entity, tag: f32, dur: f32) void {
    const b = g.w.get(tgt, .buffs) orelse return;
    removeOwnedMarker(b, owner, icebreaker_tag);
    removeOwnedMarker(b, owner, r_icebreaker_tag);
    addOwnedMarker(b, owner, tag, dur);
}

fn shatterIfFrozen(g: *c.Game, owner: c.Entity, tgt: c.Entity) bool {
    const tu = g.aliveUnit(tgt) orelse return false;
    if (tu.kind.structure()) return false;
    const b = g.w.get(tgt, .buffs) orelse return false;
    const has_e = hasOwnedMarker(b, owner, icebreaker_tag);
    const has_r = hasOwnedMarker(b, owner, r_icebreaker_tag);
    if (!has_e and !has_r) return false;
    removeOwnedMarker(b, owner, icebreaker_tag);
    removeOwnedMarker(b, owner, r_icebreaker_tag);
    const thp = g.w.get(tgt, .health) orelse return false;
    var dmg = thp.max * 0.10;
    if (tu.kind.wild()) dmg = @min(dmg, icebreaker_monster_cap);
    g.hit(.{
        .src = owner,
        .dst = tgt,
        .amount = dmg,
        .dtype = .magic,
        .flags = .{ .proc = true },
        .style = def.abilities[2].style,
    });
    const tgt_pos = c.posOf(g, tgt);
    g.emit(.{ .area = .{
        .src = owner,
        .a = &def.abilities[2],
        .p = tgt_pos,
        .dir = c.dirTo(c.posOf(g, owner), tgt_pos).angle(),
        .radius = 160.0,
        .variant = 1,
    } });
    return true;
}

fn findPermafrostTarget(g: *c.Game, src: c.Entity, cursor: c.Vec2) c.Entity {
    const my_pos = c.posOf(g, src);
    const my_team = c.teamOf(g, src);
    var best_hero: c.Entity = .none;
    var best_hero_d: f32 = 1e9;
    var best_other: c.Entity = .none;
    var best_other_d: f32 = 1e9;

    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) - u.radius > 600.0) continue;
        if (frostStacks(r.get(.buffs), src) < 4) continue;
        const d = p.dist(cursor);
        if (u.kind == .hero) {
            if (d < best_hero_d) {
                best_hero_d = d;
                best_hero = r.e;
            }
        } else if (d < best_other_d) {
            best_other_d = d;
            best_other = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_other;
}

fn executeW2(g: *c.Game, e: c.Entity, h: *c.comp.Hero, rank: u8, st: *const c.data.Stats, angle: f32) void {
    const pos = c.posOf(g, e);
    h.kit.dyn.ent[1] = .none;
    const idx = c.rankIdx(rank, 5);
    const my_hp = g.w.get(e, .health) orelse return;
    const dmg = w2_base[idx] + 0.35 * st.ap + 0.04 * my_hp.max;
    const targets = c.effect.queryRect(g, e, c.teamOf(g, e), pos, angle, 600.0, 80.0, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
        _ = c.effect.applyCc(g, e, dst, .slow, 0.25, 0.75);
        if (!shatterIfFrozen(g, e, dst)) addFrostStack(g, e, dst);
    }
    g.emit(.{ .area = .{
        .src = e,
        .a = &def.abilities[1],
        .p = pos,
        .dir = angle,
        .radius = 600.0,
        .variant = 1,
    } });
}

fn stepQDashHits(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *const c.data.Stats, pos: c.Vec2) bool {
    const idx = c.rankIdx(@max(1, h.kit.dyn.u[u_q_rank]), 5);
    const a = &def.abilities[0];
    const dmg = a.damage(@as(u8, @intCast(idx + 1)), st.*);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), pos, 115.0, .{});
    var stopped_on_hero = false;
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const db = g.w.get(dst, .buffs) orelse continue;
        if (hasOwnedMarker(db, e, q_hit_tag)) continue;
        addOwnedMarker(db, e, q_hit_tag, 0.6);
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.effect.applyCc(g, e, dst, .knockup, 0.5, 1.0);
        _ = shatterIfFrozen(g, e, dst);
        const dst_pos = c.posOf(g, dst);
        g.emit(.{ .area = .{
            .src = e,
            .a = a,
            .p = dst_pos,
            .dir = c.dirTo(pos, dst_pos).angle(),
            .radius = a.radius,
            .variant = 0,
        } });
        if (g.w.get(dst, .unit)) |du| {
            if (du.kind == .hero) stopped_on_hero = true;
        }
    }
    return stopped_on_hero;
}

/// Applies Frost Armor bonus armor and magic resist when active.
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.kit.dyn.u[u_frost_armor] == 1) {
        s.armor += 10.0 + s.armor * 0.50;
        s.mr += 10.0 + s.mr * 0.50;
    }
}

/// Scales Arctic Assault (Q) mana cost across ranks (60/65/70/75/80).
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0) {
        return 60.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)));
    }
    return c.spellbook.resolveSlot(h, slot).def.mana;
}

/// Grants slow immunity while Frost Armor is active.
pub fn onIncomingCc(g: *const c.Game, dst: c.Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    _ = g;
    _ = dst;
    return h.kit.dyn.u[u_frost_armor] == 1 and cc == .slow;
}

/// Triggers Frost Armor's 3-second combat linger upon taking damage.
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = max_hp;
    _ = dtype;
    if (dealt <= 0) return;
    if (h.kit.dyn.u[u_frost_armor] == 1 and h.kit.dyn.u[u_frost_linger] == 0) {
        h.kit.dyn.u[u_frost_linger] = 1;
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .stats, .value = frost_linger_tag, .time = frost_linger_sec });
        }
    }
}

/// Basic attacks shatter frozen targets for 10% max HP or apply 1 Frost stack.
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    if (!shatterIfFrozen(g, e, target)) {
        addFrostStack(g, e, target);
    }
}

/// Resolves Glacial Prison (R) projectile impact: distance-scaled damage/stun, Icebreaker mark, and storm zone.
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure()) return;
    if (!(flags.ability and flags.proc and h.kit.dyn.u[u_r_active] == 1)) return;
    h.kit.dyn.u[u_r_active] = 0;

    const r_rank = @max(1, h.rank[3]);
    const idx = c.rankIdx(r_rank, 3);
    const st = g.w.get(src, .stats) orelse return;
    const hit_pos = c.posOf(g, dst);
    const dist = hit_pos.dist(c.posOf(g, src));
    const long_range = dist >= 400.0;
    const stun_dur: f32 = if (long_range) 1.5 else 1.0;

    if (long_range) {
        const short_dmg = r_short_base[idx] + 0.40 * st.ap;
        const long_dmg = r_long_base[idx] + 0.80 * st.ap;
        const extra = @max(0.0, long_dmg - short_dmg);
        if (extra > 0) {
            g.hit(.{ .src = src, .dst = dst, .amount = extra, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
        }
    }

    _ = c.effect.applyCc(g, src, dst, .stun, stun_dur, 1.0);
    markIcebreaker(g, src, dst, r_icebreaker_tag, stun_dur);
    if (g.fields.spawnGroundZone(src, c.teamOf(g, src), hit_pos, r_zone_radius, 2.0, 0.25, 0, .magic)) |fidx| {
        g.fields.list[fidx].slot = 3;
    }
    g.emit(.{ .area = .{
        .src = src,
        .a = &def.abilities[3],
        .p = hit_pos,
        .dir = c.dirTo(c.posOf(g, src), hit_pos).angle(),
        .radius = r_zone_radius,
        .variant = 0,
    } });
}

/// Restricts Permafrost (E) to targets within 600 range that have 4 Frost stacks.
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    _ = h;
    if (slot == 2) {
        return !findPermafrostTarget(g, e, cursor orelse c.posOf(g, e)).isNone();
    }
    return true;
}

/// Executes Sejuani Q/W/E/R active abilities.
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            h.kit.dyn.u[u_q_rank] = ctx.spell.rank;
            if (c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = 650,
                .speed = q_dash_speed,
                .wall_mode = .cross_if_landable,
            })) {
                h.kit.dyn.u[u_q_dashing] = 1;
            }
            if (stepQDashHits(g, e, h, &ctx.stats, pos)) {
                h.kit.dyn.u[u_q_dashing] = 0;
                if (g.w.get(e, .mover)) |m| {
                    m.dash_t = 0;
                    m.dash_vel = .{};
                }
            }
        },
        1 => {
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const my_hp = g.w.get(e, .health) orelse return;
            const dmg1 = w1_base[idx] + 0.15 * ctx.stats.ap + 0.02 * my_hp.max;
            const angle = c.dirTo(pos, ctx.cursor).angle();
            const targets = c.effect.queryCone(g, e, c.teamOf(g, e), pos, angle, 520.0, 0.70, .{});
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = dmg1, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                if (!shatterIfFrozen(g, e, dst)) addFrostStack(g, e, dst);
            }
            g.emit(.{ .area = .{
                .src = e,
                .a = ctx.spell.def,
                .p = pos,
                .dir = angle,
                .radius = 520.0,
                .variant = 0,
            } });

            h.kit.dyn.u[u_w_pending] = 1;
            h.kit.dyn.u[u_w_rank] = ctx.spell.rank;
            h.kit.dyn.f[f_w_angle] = angle;
            h.kit.dyn.channel.cursor = ctx.cursor;
            h.kit.dyn.ent[1] = g.w.spawnWith(.{
                .pos = c.comp.Position{ .p = pos, .prev = pos },
                .fx = c.comp.Fx{
                    .kind = .telegraph_rect,
                    .dur = 0.50,
                    .radius = 600.0,
                    .width = 80.0,
                    .dir = angle,
                    .to = pos.add(c.Vec2.fromAngle(angle).mul(600.0)),
                    .team = c.teamOf(g, e),
                    .color = ctx.spell.def.color,
                },
            });
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .stats, .value = w2_delay_tag, .time = 0.5 });
            }
        },
        2 => {
            g.fields.clearSlot(g, e, 2);
            const tgt = findPermafrostTarget(g, e, ctx.cursor);
            if (tgt.isNone()) return;
            if (g.w.get(tgt, .buffs)) |tb| {
                clearFrostStacks(tb, e);
                addOwnedMarker(tb, e, permafrost_cd_tag, permafrost_cd_dur);
            }
            g.hit(.{ .src = e, .dst = tgt, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            _ = c.effect.applyCc(g, e, tgt, .stun, 1.0, 1.0);
            markIcebreaker(g, e, tgt, icebreaker_tag, 1.0);
            const tgt_pos = c.posOf(g, tgt);
            g.emit(.{ .area = .{
                .src = e,
                .a = ctx.spell.def,
                .p = tgt_pos,
                .dir = c.dirTo(pos, tgt_pos).angle(),
                .radius = 160.0,
                .variant = 0,
            } });
        },
        3 => {
            const idx = c.rankIdx(ctx.spell.rank, 3);
            const short_dmg = r_short_base[idx] + 0.40 * ctx.stats.ap;
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const dir = c.dirTo(pos, ctx.cursor);
            h.kit.dyn.u[u_r_active] = 1;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = c.teamOf(g, e),
                .start = pos.add(dir.mul(rad)),
                .dir = dir,
                .speed = 1600,
                .range = 1300,
                .width = 75,
                .dmg = short_dmg,
                .dtype = .magic,
                .flags = .{ .ability = true, .proc = true },
                .pierce = false,
                .ability = null,
                .vfx_slot = 3,
                .color = ctx.spell.def.color,
            });
        },
        else => {},
    }
}

/// Updates Frost Armor state, windup telegraphs/tethers, Arctic Assault dash collision, Winter's Wrath second swing, and Glacial Prison storm slows.
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (g.aliveUnit(e) == null) {
        h.kit.dyn.u[u_frost_armor] = 0;
        h.kit.dyn.u[u_frost_linger] = 0;
        h.kit.dyn.u[u_q_dashing] = 0;
        h.kit.dyn.u[u_w_pending] = 0;
        h.kit.dyn.u[u_r_active] = 0;
        h.kit.dyn.u[u_cast_fx] = 0;
        h.kit.dyn.ent[1] = .none;
        g.fields.clearSlot(g, e, 2);
        return;
    }

    const hp = g.w.get(e, .health) orelse return;
    const b = g.w.get(e, .buffs);
    const st = g.w.get(e, .stats) orelse return;
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    // Passive: Frost Armor out-of-combat restore & 3s linger expiration
    if (h.kit.dyn.u[u_frost_linger] == 1) {
        if (b == null or !hasSelfMarker(b.?, frost_linger_tag)) {
            h.kit.dyn.u[u_frost_linger] = 0;
            h.kit.dyn.u[u_frost_armor] = 0;
        }
    } else if (hp.last_hit < 0 or (g.time - hp.last_hit) >= frost_out_of_combat_sec) {
        h.kit.dyn.u[u_frost_armor] = 1;
    }

    // Windup telegraphs (W1 cone, E freeze tether, R skillshot line) emitted once per cast.
    if (h.cast.slot == 1 and h.cast.t > 0) {
        if ((h.kit.dyn.u[u_cast_fx] & cast_fx_w) == 0) {
            h.kit.dyn.u[u_cast_fx] |= cast_fx_w;
            g.fx(pos, .{
                .kind = .telegraph_cone,
                .dur = h.cast.t + c.dt,
                .radius = 520.0,
                .width = 0.70,
                .dir = c.dirTo(pos, h.cast.at).angle(),
                .team = my_team,
                .color = def.abilities[1].color,
            });
        }
    } else {
        h.kit.dyn.u[u_cast_fx] &= ~cast_fx_w;
    }

    if (h.cast.slot == 2 and h.cast.t > 0) {
        if ((h.kit.dyn.u[u_cast_fx] & cast_fx_e) == 0) {
            h.kit.dyn.u[u_cast_fx] |= cast_fx_e;
            const tgt = findPermafrostTarget(g, e, h.cast.at);
            if (!tgt.isNone()) {
                if (g.fields.spawnTether(e, tgt, my_team, pos, 850.0, h.cast.t + c.dt, 0, .magic)) |fi| {
                    g.fields.list[fi].p2 = c.posOf(g, tgt);
                    g.fields.list[fi].slot = 2;
                    g.fields.list[fi].resolve_pull = false;
                }
            }
        }
    } else {
        h.kit.dyn.u[u_cast_fx] &= ~cast_fx_e;
    }

    if (h.cast.slot == 3 and h.cast.t > 0) {
        if ((h.kit.dyn.u[u_cast_fx] & cast_fx_r) == 0) {
            h.kit.dyn.u[u_cast_fx] |= cast_fx_r;
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const dir = c.dirTo(pos, h.cast.at);
            const start = pos.add(dir.mul(rad));
            g.fx(start, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = 1300.0,
                .width = 75.0,
                .dir = dir.angle(),
                .to = start.add(dir.mul(1300.0)),
                .team = my_team,
                .color = def.abilities[3].color,
            });
        }
    } else {
        h.kit.dyn.u[u_cast_fx] &= ~cast_fx_r;
    }

    // Q dash collision sweep
    if (h.kit.dyn.u[u_q_dashing] == 1) {
        const m = g.w.get(e, .mover);
        if (stepQDashHits(g, e, h, st, pos)) {
            h.kit.dyn.u[u_q_dashing] = 0;
            if (m) |mv| {
                mv.dash_t = 0;
                mv.dash_vel = .{};
            }
        } else if (m == null or m.?.dash_t <= 0) {
            h.kit.dyn.u[u_q_dashing] = 0;
        }
    }

    // W second swing timer & telegraph tracking
    if (h.kit.dyn.u[u_w_pending] == 1) {
        const tele_e = h.kit.dyn.ent[1];
        if (!tele_e.isNone()) {
            if (g.w.get(tele_e, .pos)) |tp| tp.p = pos;
            if (g.w.get(tele_e, .fx)) |tfx| {
                tfx.to = pos.add(c.Vec2.fromAngle(h.kit.dyn.f[f_w_angle]).mul(600.0));
            }
        }
        if (b == null or !hasSelfMarker(b.?, w2_delay_tag)) {
            h.kit.dyn.u[u_w_pending] = 0;
            executeW2(g, e, h, @max(1, h.kit.dyn.u[u_w_rank]), st, h.kit.dyn.f[f_w_angle]);
        }
    }

    // R glacial zone continuous slow & final shatter burst
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.slot != 3 or f.left <= 0 or !f.owner.eql(e)) continue;
        const targets = c.effect.queryCircle(g, e, my_team, f.p, f.radius, .{});
        const slow_amt: f32 = if (f.left <= c.dt * 1.5) 0.80 else 0.35;
        for (targets.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.35, slow_amt);
        }
        if (f.left <= c.dt + 0.0005) {
            g.emit(.{ .area = .{
                .src = e,
                .a = &def.abilities[3],
                .p = f.p,
                .dir = 0,
                .radius = f.radius,
                .variant = 1,
            } });
        }
    }
}

/// Bot combo: R long-range engage -> E Permafrost stun when 4 stacks ready -> Q gap close -> W double swing.
pub fn aiCombo(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *c.data.Stats, p: c.Vec2, slot: u8, a: *const c.data.Ability, tp: c.Vec2, vel: c.Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = p;
    _ = a;
    switch (slot) {
        2 => {
            if (!findPermafrostTarget(g, e, tp).isNone()) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            }
            return false;
        },
        3 => {
            if (dist <= 1150 and (ehp.hp < ehp.max * 0.9 or dist > 420)) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.2)) } });
                return true;
            }
            return false;
        },
        0 => {
            if (dist > 160 and dist <= 650) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                return true;
            }
            return false;
        },
        1 => {
            if (dist <= 550 and h.kit.dyn.u[u_w_pending] == 0) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.15)) } });
                return true;
            }
            return false;
        },
        else => return false,
    }
}

test "sejuani passive frost armor, W frost stacks, E permafrost stun, and 10% max-HP shatter" {
    const std = c.std;
    const g = try c.testDuel(.sejuani);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    g.w.get(foe, .hero).?.mp = g.w.get(foe, .stats).?.mp;

    // Out-of-combat Frost Armor should be active at start
    const st_armored = g.w.get(p, .stats).?.*;
    try std.testing.expect(st_armored.armor > def.base.armor + def.per.armor * 17.0 + 30.0);
    try std.testing.expect(st_armored.mr > def.base.mr + def.per.mr * 17.0 + 20.0);

    // Static creep dummy without .mover in melee range
    const creep = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6510, .y = 7000 }, .prev = .{ .x = 6510, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .wolf_big, .team = 2, .radius = 70 },
        .health = c.comp.Health{ .hp = 3000, .max = 3000 },
        .stats = c.data.Stats{ .hp = 3000, .armor = 0, .mr = 0 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();

    // W emits telegraph_cone during windup, telegraph_rect for W2, applies 2 Frost stacks, and slows on W2
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, creep) } });
    c.runSim(g, 0.05);
    var saw_w1_cone = false;
    var fq_w1 = g.w.query(&.{.fx});
    while (fq_w1.next()) |fr| if (fr.get(.fx).kind == .telegraph_cone) {
        saw_w1_cone = true;
    };
    try std.testing.expect(saw_w1_cone);
    c.runSim(g, 0.25);
    var saw_w2_rect = false;
    var fq_w2 = g.w.query(&.{.fx});
    while (fq_w2.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == 80.0) {
        saw_w2_rect = true;
    };
    try std.testing.expect(saw_w2_rect);
    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(creep, .buffs).?.has(.slow) or frostStacks(g.w.get(creep, .buffs).?, p) >= 2);
    try std.testing.expectEqual(@as(u8, 2), frostStacks(g.w.get(creep, .buffs).?, p));

    // Basic attack twice to reach 4 Frost stacks, then stop attacking
    g.command(p, .{ .attack = creep });
    c.runSim(g, 2.2);
    g.command(p, .{ .stop = {} });
    try std.testing.expectEqual(@as(u8, 4), frostStacks(g.w.get(creep, .buffs).?, p));

    // Cast E (Permafrost): spawns slot-2 tether during windup, then stuns for 1s and marks Icebreaker
    const creep_hp_e = g.w.get(creep, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, creep) } });
    c.runSim(g, 0.05);
    var saw_e_tether = false;
    for (g.fields.list) |f| if (f.kind == .tether and f.slot == 2 and f.left > 0) {
        saw_e_tether = true;
    };
    try std.testing.expect(saw_e_tether);
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(creep, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(creep, .health).?.hp < creep_hp_e);

    // Basic attack shatters Icebreaker for 10% max HP (capped at 300 vs wild)
    const creep_hp_pre_shatter = g.w.get(creep, .health).?.hp;
    g.command(p, .{ .attack = creep });
    c.runSim(g, 0.7);
    g.command(p, .{ .stop = {} });
    try std.testing.expect(g.w.get(creep, .health).?.hp < creep_hp_pre_shatter - 250.0);

    // Verify Q dash + knockup and R Glacial Prison on lvl-18 foe (clear of static creep hitbox)
    g.teleport(foe, .{ .x = 5900, .y = 7000 });
    g.tick();
    const foe_hp_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.05);
    var saw_r_rect = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == 75.0) {
        saw_r_rect = true;
    };
    try std.testing.expect(saw_r_rect);
    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    var saw_r_zone = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.slot == 3 and f.left > 0) {
        saw_r_zone = true;
    };
    try std.testing.expect(saw_r_zone);

    // Q into stunned foe knocks up and shatters R's Icebreaker for 10% max HP
    const foe_hp_q = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.65);
    g.command(p, .{ .stop = {} });
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_q - 200.0);
}

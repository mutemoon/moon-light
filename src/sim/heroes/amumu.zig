//! Amumu (阿木木) — tank/initiator with Cursed Touch (+10% pre-mitigation magic damage as true damage), 2-charge Q pull, W Despair aura, E Tantrum flat reduction & basic-hit CDR, and R AoE stun.
const std = @import("std");
const c = @import("common.zig");
const Vec2 = c.Vec2;
const Entity = c.Entity;

const curse_tag: u8 = 51;
const w_timer_tag: u8 = 53;

const curse_dur: f32 = 3.0;
const q_range: f32 = 1100;
const q_half_width: f32 = 80;
const q_speed: f32 = 1800;
const w_radius: f32 = 350;
const w_interval: f32 = 0.5;
const w_mana_per_sec: f32 = 8.0;
const e_radius: f32 = 350;
const r_radius: f32 = 550;

pub const def: c.data.HeroDef = .{
    .name = "阿木木",
    .title = "殇之木乃伊",
    .role = "坦克 / 先手",
    .lore = "孤独徘徊的古老木乃伊，以绷带先手开团，并用悲伤与诅咒撕裂敌阵。",
    .passive = .{ "诅咒之触", "普攻与绷带射击会诅咒敌人 3 秒（绝望可刷新）；诅咒目标受到即将到来的魔法伤害的 10% 额外真实伤害（减免前）。" },
    .base = .{
        .hp = 685,
        .mp = 285,
        .hp_regen = 1.8,
        .mp_regen = 1.48,
        .ad = 57,
        .armor = 33,
        .mr = 32,
        .attack_speed = 0.736,
        .ms = 335,
        .range = 125,
    },
    .per = .{
        .hp = 97.38,
        .mp = 41.4,
        .hp_regen = 0.176,
        .mp_regen = 0.114,
        .ad = 3.93,
        .armor = 4.14,
        .mr = 2.13,
        .as_pct = 0.0218,
    },
    .projectile_speed = 0,
    .visual_base = .grit,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .steelcaps, .sunfire_aegis, .liandrys, .unending_despair, .jaksho, .thornmail },
    .abilities = .{
        .{
            .name = "绷带射击",
            .desc = "最多储存 2 层充能。投掷绷带对首个命中的敌人造成 70/95/120/145/170 (+85% 法强) 魔法伤害、眩晕 1 秒、显形并拉向目标。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 16.0,
            .cd_per = 1.0,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 25,
            .ap = 0.85,
            .dtype = .magic,
            .range = q_range,
            .radius = q_half_width,
            .speed = q_speed,
            .cc = .stun,
            .cc_dur = 1.0,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "绝望之念",
            .desc = "切换：每秒消耗 8 法力，每 0.5 秒对 350 范围内敌人造成目标最大生命值百分比 (+0.25%/100 AP) 魔法伤害并刷新诅咒。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 1.0,
            .mana = 8,
            .dtype = .magic,
            .range = w_radius,
            .radius = w_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "悲伤木乃伊",
            .desc = "被动：减少物理伤害 5/7/9/11/13 (+3% 额外护甲)(+3% 额外魔抗)（上限 50%），被普攻命中减 0.75 秒冷却。主动：造成 65/95/125/155/185 (+50% AP) 魔法伤害。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 9.0,
            .cd_per = 1.0,
            .mana = 35,
            .dmg = 65,
            .dmg_per = 30,
            .ap = 0.50,
            .dtype = .magic,
            .range = e_radius,
            .radius = e_radius,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "木乃伊之咒",
            .desc = "诅咒并束缚周围敌人，造成 200/300/400 (+80% 法强) 魔法伤害并眩晕 1.5 秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 150.0,
            .cd_per = 25.0,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 100,
            .ap = 0.80,
            .dtype = .magic,
            .range = 550,
            .radius = 550,
            .cc = .stun,
            .cc_dur = 1.5,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
};

fn isCursed(g: *const c.Game, src: Entity, dst: Entity) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == curse_tag and f.owner.eql(src) and f.target.eql(dst) and f.left > 0) {
            return true;
        }
    }
    return false;
}

fn applyCurse(g: *c.Game, src: Entity, dst: Entity, dur: f32) void {
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure()) return;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.tag == curse_tag and f.owner.eql(src) and f.target.eql(dst)) {
            f.left = @max(f.left, dur);
            f.dur = @max(f.dur, dur);
            return;
        }
    }
    if (g.fields.spawnGroundZone(src, c.teamOf(g, src), c.posOf(g, dst), 40, dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = curse_tag;
        g.fields.list[idx].target = dst;
        g.fields.list[idx].no_vfx = true;
    }
}

fn refreshCurse(g: *c.Game, src: Entity, dst: Entity, dur: f32) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.tag == curse_tag and f.owner.eql(src) and f.target.eql(dst)) {
            f.left = @max(f.left, dur);
            return;
        }
    }
}

fn dealMagicWithCurse(g: *c.Game, src: Entity, dst: Entity, dmg: f32, style: c.data.Style, flags: c.comp.DamageFlags) void {
    if (dmg <= 0) return;
    g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .magic, .flags = flags, .style = style });
    if (isCursed(g, src, dst)) {
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = dmg * 0.10,
            .dtype = .true_damage,
            .flags = .{ .ability = true, .proc = true },
            .style = style,
        });
    }
}

fn clearFieldsByTag(g: *c.Game, owner: Entity, tag: u8) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(owner) and f.tag == tag) f.* = .{};
    }
}

fn tickDespair(g: *c.Game, e: Entity, h: *const c.comp.Hero) void {
    const rank = @max(1, h.rank[1]);
    const st = g.w.get(e, .stats) orelse return;
    const self_pos = c.posOf(g, e);
    const pct = 0.006 + 0.0015 * @as(f32, @floatFromInt(rank - 1)) + 0.000025 * st.ap;
    const flat = 5.0 + 2.0 * @as(f32, @floatFromInt(rank - 1));
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), self_pos, w_radius, .{});
    for (targets.slice()) |dst| {
        const dhp = g.w.get(dst, .health) orelse continue;
        refreshCurse(g, e, dst, curse_dur);
        const dmg = flat + dhp.max * pct;
        dealMagicWithCurse(g, e, dst, dmg, def.abilities[1].style, .{ .ability = true, .proc = true });
    }
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = self_pos, .dir = face, .radius = w_radius, .a = &def.abilities[1], .src = e } });
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot < 4 and h.spell.overrides[slot].active) {
        return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
    }
    const r = @max(1, h.rank[if (slot < 4) slot else 0]);
    return switch (slot) {
        0 => 50.0,
        1 => if (c.dynConst(h).u[0] != 0) 0.0 else w_mana_per_sec,
        2 => 35.0,
        3 => 100.0 + 50.0 * @as(f32, @floatFromInt(r - 1)),
        else => 0,
    };
}

pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 1;
}

pub fn onBasicAttack(g: *c.Game, e: Entity, target: Entity) void {
    applyCurse(g, e, target, curse_dur);
}

pub fn onHurt(g: *c.Game, e: Entity, h: *c.comp.Hero, _: f32, dealt: f32, dtype: c.data.DamageType) void {
    if (h.rank[2] == 0 or dtype != .physical or dealt <= 0) return;

    if (g.w.get(e, .stats)) |st| {
        const lv_add = @as(f32, @floatFromInt(@max(1, h.level) - 1));
        const base_ar = def.base.armor + def.per.armor * lv_add;
        const base_mr = def.base.mr + def.per.mr * lv_add;
        const bonus_ar = @max(0.0, st.armor - base_ar);
        const bonus_mr = @max(0.0, st.mr - base_mr);
        const flat = 5.0 + 2.0 * @as(f32, @floatFromInt(h.rank[2] - 1)) + 0.03 * bonus_ar + 0.03 * bonus_mr;
        const refund = @min(flat, dealt * 0.50);
        if (g.aliveUnit(e) != null and refund > 0) {
            if (g.w.get(e, .health)) |hp| hp.hp = @min(hp.max, hp.hp + refund);
        }
    }

    if (h.cd[2] > 0) {
        if (g.w.get(e, .health)) |hp| {
            if (g.w.get(hp.last_src, .attack)) |sat| {
                if (sat.target.eql(e)) {
                    h.cd[2] = @max(0.0, h.cd[2] - 0.75);
                }
            }
        }
    }
}

pub fn onDamageDealt(g: *c.Game, src: Entity, dst: Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc) return;
    const d = c.dyn(h);
    if (d.u[3] != 0 or d.u[1] == 0) return;

    applyCurse(g, src, dst, curse_dur);
    if (d.f[0] > 0) {
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = d.f[0] * 0.10,
            .dtype = .true_damage,
            .flags = .{ .ability = true, .proc = true },
            .style = def.abilities[0].style,
        });
    }
    if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, 2.0);
    if (c.effect.dashUnit(g, src, .{
        .cursor = c.posOf(g, dst),
        .range = q_range + 150.0,
        .speed = 2200.0,
        .wall_mode = .cross_if_landable,
    })) {
        if (g.w.get(src, .mover)) |m| if (m.dash_t > 0) {
            g.fields.clearSlot(g, src, 0);
            if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), q_range + 400.0, m.dash_t + 0.05, 0, .magic)) |idx| {
                g.fields.list[idx].slot = 0;
                g.fields.list[idx].resolve_pull = false;
            }
            d.u[4] = 1;
        };
    }
    d.u[1] = 0;
    d.f[0] = 0;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const team = c.teamOf(g, e);
    const self_pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            const d = c.dyn(ctx.h);
            const dir = c.dirTo(self_pos, ctx.cursor);
            const rad = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const start = self_pos.add(dir.mul(rad));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start,
                .dir = dir,
                .speed = q_speed,
                .range = q_range,
                .width = q_half_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = false,
                .ability = &def.abilities[0],
                .color = c.data.hero(.amumu).color,
            });
            d.u[1] = 1;
            d.f[0] = ctx.dmg;
        },
        1 => {
            const d = c.dyn(ctx.h);
            if (d.u[0] == 0) {
                d.u[0] = 1;
                clearFieldsByTag(g, e, w_timer_tag);
                if (g.fields.spawnGroundZone(e, team, self_pos, w_radius, w_interval, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].tag = w_timer_tag;
                    g.fields.list[idx].slot = 1;
                }
                tickDespair(g, e, ctx.h);
            } else {
                d.u[0] = 0;
                clearFieldsByTag(g, e, w_timer_tag);
            }
        },
        2 => {
            c.dyn(ctx.h).u[3] = 2;
            const targets = c.effect.queryCircle(g, e, team, self_pos, e_radius, .{});
            for (targets.slice()) |dst| {
                dealMagicWithCurse(g, e, dst, ctx.dmg, def.abilities[2].style, .{ .ability = true });
            }
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{ .p = self_pos, .dir = face, .radius = e_radius, .a = &def.abilities[2], .src = e } });
        },
        3 => {
            c.dyn(ctx.h).u[3] = 2;
            const targets = c.effect.queryCircle(g, e, team, self_pos, r_radius, .{});
            for (targets.slice()) |dst| {
                applyCurse(g, e, dst, curse_dur);
                dealMagicWithCurse(g, e, dst, ctx.dmg, def.abilities[3].style, .{ .ability = true });
                _ = c.effect.applyCc(g, e, dst, .stun, 1.5, 0);
            }
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{ .p = self_pos, .dir = face, .radius = r_radius, .a = &def.abilities[3], .src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[3] > 0) d.u[3] -= 1;

    // Emit windup telegraphs on the first active windup tick for Q and R
    if (h.cast.slot == 0 and h.cast.t > 0 and d.u[2] == 0) {
        d.u[2] = 1;
        const self_pos = c.posOf(g, e);
        const dir = c.dirTo(self_pos, h.cast.at);
        const rad = if (g.w.get(e, .unit)) |u| u.radius else 0;
        const start = self_pos.add(dir.mul(rad));
        g.fx(start, .{
            .kind = .telegraph_rect,
            .dur = h.cast.t + c.dt,
            .radius = q_range,
            .width = q_half_width,
            .dir = dir.angle(),
            .to = start.add(dir.mul(q_range)),
            .team = c.teamOf(g, e),
            .color = c.data.hero(.amumu).color,
        });
    } else if (h.cast.slot == 3 and h.cast.t > 0 and d.u[2] == 0) {
        d.u[2] = 1;
        g.fx(c.posOf(g, e), .{
            .kind = .telegraph_ring,
            .dur = h.cast.t + c.dt,
            .radius = r_radius,
            .inner = r_radius * 0.62,
            .team = c.teamOf(g, e),
            .color = c.data.hero(.amumu).color,
        });
    } else if (h.cast.slot >= 4) {
        d.u[2] = 0;
    }

    if (h.rank[0] > 0) {
        const haste = if (g.w.get(e, .stats)) |st| st.haste else 0;
        const base_cd = 16.0 - @as(f32, @floatFromInt(h.rank[0] - 1));
        const recharge = @max(0.1, base_cd * 100.0 / (100.0 + haste));
        if (h.spell.charges[0].max != 2) {
            c.spellbook.initCharges(h, 0, 2, recharge, 2);
        } else {
            h.spell.charges[0].recharge = recharge;
        }
    }

    // Clear Q flight tracker once Q projectile expires without hitting
    if (d.u[1] != 0) {
        var has_q_proj = false;
        var qp = g.w.query(&.{.proj});
        while (qp.next()) |r| {
            const p = r.get(.proj);
            if (p.src.eql(e) and p.ability == &def.abilities[0]) {
                has_q_proj = true;
                break;
            }
        }
        if (!has_q_proj) {
            d.u[1] = 0;
            d.f[0] = 0;
        }
    }

    // Keep Q pull tether synced during dash and clear slot 0 on arrival
    if (d.u[4] != 0) {
        const dashing = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
        if (!dashing) {
            d.u[4] = 0;
            g.fields.clearSlot(g, e, 0);
        } else {
            const cur_p = c.posOf(g, e);
            for (&g.fields.list) |*f| {
                if (f.kind == .tether and f.owner.eql(e) and f.slot == 0) {
                    f.p = cur_p;
                    break;
                }
            }
        }
    }

    // W Despair toggle drain and 0.5s pulse
    if (d.u[0] != 0) {
        if (g.aliveUnit(e) == null or h.rank[1] == 0) {
            d.u[0] = 0;
            clearFieldsByTag(g, e, w_timer_tag);
        } else {
            const cost = w_mana_per_sec * c.dt;
            if (h.mp < cost) {
                h.mp = 0;
                d.u[0] = 0;
                clearFieldsByTag(g, e, w_timer_tag);
            } else {
                h.mp -= cost;
                var found = false;
                for (&g.fields.list) |*f| {
                    if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == w_timer_tag) {
                        found = true;
                        f.p = c.posOf(g, e);
                        f.slot = 1;
                        if (f.left <= c.dt * 1.5) {
                            f.left = w_interval;
                            f.dur = w_interval;
                            tickDespair(g, e, h);
                        }
                        break;
                    }
                }
                if (!found) {
                    if (g.fields.spawnGroundZone(e, c.teamOf(g, e), c.posOf(g, e), w_radius, w_interval, 0, 0, .magic)) |idx| {
                        g.fields.list[idx].tag = w_timer_tag;
                        g.fields.list[idx].slot = 1;
                    }
                }
            }
        }
    }

    // Keep curse fields anchored to their targets
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == curse_tag) {
            if (g.aliveUnit(f.target) == null) {
                f.* = .{};
            } else {
                f.p = c.posOf(g, f.target);
            }
        }
    }
}

pub fn aiCombo(g: *c.Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = a;
    switch (slot) {
        0 => if (dist > 150.0 and dist <= 1050.0 and h.spell.charges[0].charges > 0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        3 => if (dist <= 520.0 and (ehp.hp < ehp.max * 0.85 or dist <= 400.0)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        1 => {
            const w_on = c.dynConst(h).u[0] != 0;
            if (!w_on and dist <= w_radius and h.mp >= 40.0) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            } else if (w_on and dist > w_radius + 100.0) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
        },
        2 => if (dist <= e_radius - 10.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "amumu Q two charges, pull + stun + reveal + curse, and W toggle mana shutoff" {
    const g = try c.testDuel(.amumu);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe_hp = g.w.get(foe, .health).?;
    foe_hp.hp = g.w.get(foe, .stats).?.hp;
    foe_hp.max = foe_hp.hp;

    try std.testing.expectEqual(@as(u8, 2), h.spell.charges[0].charges);

    // Q emits telegraph_rect during windup, hits foe, stuns, applies Curse, reveals, and pulls Amumu toward foe
    const start_dist = c.posOf(g, g.player).dist(c.posOf(g, foe));
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    g.tick();
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| {
        if (r.get(.fx).kind == .telegraph_rect) saw_q_telegraph = true;
    }
    try std.testing.expect(saw_q_telegraph);
    c.runSim(g, 0.55);
    var saw_q_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(g.player) and f.slot == 0 and !f.resolve_pull) saw_q_tether = true;
    }
    try std.testing.expect(saw_q_tether);
    c.runSim(g, 0.45);
    try std.testing.expectEqual(@as(u8, 1), h.spell.charges[0].charges);
    try std.testing.expect(c.posOf(g, g.player).dist(c.posOf(g, foe)) < start_dist * 0.5);
    try std.testing.expect(isCursed(g, g.player, foe));
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(g.player) and f.tag == curse_tag) {
            try std.testing.expect(f.no_vfx);
        }
        try std.testing.expect(!(f.kind == .tether and f.owner.eql(g.player) and f.slot == 0));
    }
    try std.testing.expect(foe_hp.hp < foe_hp.max);

    // W toggles on with slot 1 field, ticks damage, and auto-turns off when mana runs out
    h.mp = 12.0;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expect(c.dynConst(h).u[0] != 0);
    var saw_w_slot = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(g.player) and f.tag == w_timer_tag and f.slot == 1) saw_w_slot = true;
    }
    try std.testing.expect(saw_w_slot);
    c.runSim(g, 1.5);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[0]);
}

test "amumu E flat physical reduction, basic-attack CDR, and R AoE CC" {
    const g = try c.testDuel(.amumu);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe_hp = g.w.get(foe, .health).?;
    foe_hp.hp = g.w.get(foe, .stats).?.hp;
    foe_hp.max = foe_hp.hp;

    // E damages nearby foe and goes on cooldown; foe basic attacks reduce E cooldown
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(foe_hp.hp < foe_hp.max);
    const e_cd_before = h.cd[2];
    g.command(foe, .{ .attack = g.player });
    c.runSim(g, 1.3);
    g.command(foe, .stop);
    try std.testing.expect(h.cd[2] < e_cd_before - 1.6);

    // R emits telegraph_ring during windup, stuns, and damages enemies within 550 units
    const hp_before_r = foe_hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    var saw_r_telegraph = false;
    var r_fq = g.w.query(&.{.fx});
    while (r_fq.next()) |r| {
        if (r.get(.fx).kind == .telegraph_ring) saw_r_telegraph = true;
    }
    try std.testing.expect(saw_r_telegraph);
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(foe_hp.hp < hp_before_r);
}

test "amumu passive +10% true damage and E vs static creep dummy" {
    const g = try c.testDuel(.amumu);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6520, .y = 7000 }, .prev = .{ .x = 6520, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000, .mr = 0 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    c.runSim(g, 0.05);
    h.mp = g.w.get(g.player, .stats).?.mp;

    // Uncursed E deals 185 magic damage
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.45);
    const dmg_uncursed = 2000.0 - g.w.get(dummy, .health).?.hp;
    try std.testing.expect(dmg_uncursed > 180.0 and dmg_uncursed < 190.0);

    // Apply Curse via basic attack, then cast E again -> deals +10% true damage (~203.5)
    g.w.get(dummy, .health).?.hp = 2000.0;
    h.cd[2] = 0;
    g.command(g.player, .{ .attack = dummy });
    c.runSim(g, 0.8);
    g.command(g.player, .stop);
    try std.testing.expect(isCursed(g, g.player, dummy));

    const hp_pre_cursed_e = g.w.get(dummy, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.45);
    const dmg_cursed = hp_pre_cursed_e - g.w.get(dummy, .health).?.hp;
    try std.testing.expect(dmg_cursed > dmg_uncursed + 15.0);
}

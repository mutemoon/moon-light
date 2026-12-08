const c = @import("common.zig");
const style = @import("../../style.zig");

const q_mana = [5]f32{ 90, 95, 100, 105, 110 };
const q_dmg = [5]f32{ 55, 90, 125, 160, 195 };
const q_per_sec = [5]f32{ 10, 15, 20, 25, 30 };

const w_mana = [5]f32{ 50, 55, 60, 65, 70 };
const w_dmg = [5]f32{ 55, 85, 115, 145, 175 };
const w_ms_pct = [5]f32{ 0.06, 0.07, 0.08, 0.09, 0.10 };
const w_slow = [5]f32{ 0.20, 0.24, 0.28, 0.32, 0.36 };

const e_mana = [5]f32{ 70, 75, 80, 85, 90 };
const e_shield = [5]f32{ 80, 120, 160, 200, 240 };
const e_ad = [5]f32{ 10, 15, 20, 25, 30 };

const r_heal = [3]f32{ 25, 37.5, 50 };

const tag_q_charge: u8 = 71;
const q_charge_sentinel: f32 = 4.0;
const q_max_charge: f32 = 3.0;
const q_min_range: f32 = 1100;
const q_max_range: f32 = 1760;
const q_min_speed: f32 = 880;
const q_max_speed: f32 = 1408;
const q_half_width: f32 = 120;

const tailwind_range: f32 = 1200;
const tailwind_ms: f32 = 0.06;
const tailwind_dmg_ratio: f32 = 0.30;

const w_range: f32 = 550;
const w_speed: f32 = 1600;
const w_slow_dur: f32 = 2.0;

const e_range: f32 = 800;
const e_dur: f32 = 4.0;
const e_refund_frac: f32 = 0.20;

const r_radius: f32 = 700;
const r_knockback_max: f32 = 875;
const r_channel_dur: f32 = 3.0;
const r_tick_interval: f32 = 0.25;
const r_max_ticks: u8 = 12;

pub const def: c.data.HeroDef = .{
    .name = "Janna",
    .title = "风暴之怒",
    .role = "辅助 / 法师",
    .lore = "呼啸的狂风守护着同行者，也能在一瞬之间将逼近的敌人吹散。",
    .passive = .{ "顺风而行", "附近面向她的友方英雄获得6%额外移速；普攻和鹰风附加自身额外移速30%的魔法伤害。" },
    .base = .{
        .hp = 570,
        .mp = 350,
        .hp_regen = 1.1,
        .mp_regen = 2.3,
        .ad = 47,
        .armor = 28,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 84,
        .mp = 64,
        .hp_regen = 0.11,
        .mp_regen = 0.15,
        .ad = 2.5,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.025,
    },
    .projectile_speed = 1200,
    .visual_base = .plume,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "呼啸风暴",
            .desc = "召唤充能至多3秒的旋风；再次施放向目标方向发射，造成魔法伤害并击飞0-1.25秒。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 14,
            .mana = 90,
            .dmg = 55,
            .dmg_per = 35,
            .ap = 0.50,
            .dtype = .magic,
            .range = q_min_range,
            .radius = q_half_width,
            .speed = q_min_speed,
            .pierce = true,
            .cc = .knockup,
            .cc_dur = 0.50,
        },
        .{
            .name = "鹰风",
            .desc = "被动：幽灵单位且提升移速。主动：向目标发射空气元素，造成魔法伤害并减速2秒。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 55,
            .dmg_per = 30,
            .ap = 0.50,
            .dtype = .magic,
            .range = w_range,
            .radius = 55,
            .speed = w_speed,
            .windup = 0.245,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.20,
            .cc_dur = w_slow_dur,
        },
        .{
            .name = "风暴之眼",
            .desc = "为友方英雄、防御塔或自己提供4秒护盾与额外攻击力；技能命中英雄减速或击飞时返还20%冷却。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 16,
            .cd_per = 1.0,
            .mana = 70,
            .range = e_range,
            .shield = 80,
            .shield_per = 40,
            .buff_dur = e_dur,
        },
        .{
            .name = "孟番",
            .desc = "击退周围敌人并引导最多3秒，每0.25秒治疗自身与附近友军。",
            .kind = .special,
            .style = .ult_control,
            .cd = 130,
            .cd_per = 15,
            .mana = 100,
            .radius = r_radius,
            .buff_dur = r_channel_dur,
        },
    },
};

fn bonusMs(g: *const c.Game, e: c.Entity) f32 {
    const cur = if (g.w.get(e, .stats)) |st| st.ms else def.base.ms;
    return @max(0.0, cur - def.base.ms);
}

fn refundE(h: *c.comp.Hero) void {
    h.cd[2] *= (1.0 - e_refund_frac);
}

fn findQChargeField(g: *c.Game, e: c.Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.tag == tag_q_charge and f.owner.eql(e) and f.left > 0) return f;
    }
    return null;
}

fn clearQTelegraph(g: *c.Game, team: u8) void {
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_rect and fx.team == team and fx.width == q_half_width) {
            g.w.kill(fr.e);
        }
    }
}

fn updateQTelegraph(g: *c.Game, team: u8, origin: c.Vec2, dir: c.Vec2, range: f32) void {
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_rect and fx.team == team and fx.width == q_half_width) {
            fx.radius = range;
            fx.to = origin.add(dir.mul(range));
        }
    }
}

fn fireHowlingGale(g: *c.Game, e: c.Entity, h: *c.comp.Hero, origin: c.Vec2, dir: c.Vec2, charge_s: f32) void {
    const clamped_s = c.std.math.clamp(charge_s, 0.0, q_max_charge);
    const frac = clamped_s / q_max_charge;
    const rank = c.rankIdx(h.rank[0], 5);
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const dmg = q_dmg[rank] + 0.50 * st.ap + (q_per_sec[rank] + 0.10 * st.ap) * clamped_s;
    const range = q_min_range + (q_max_range - q_min_range) * frac;
    const speed = q_min_speed + (q_max_speed - q_min_speed) * frac;
    const knockup_dur = 0.50 + 0.25 * clamped_s;
    const team = c.teamOf(g, e);

    clearQTelegraph(g, team);

    const d = c.dyn(h);
    d.u[0] = 0;
    d.u[1] = @intFromFloat(@round(knockup_dur * 100.0));
    d.u[2] = 1;

    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = team,
        .start = origin,
        .dir = dir,
        .speed = speed,
        .range = range,
        .width = q_half_width,
        .dmg = dmg,
        .dtype = .magic,
        .flags = .{ .ability = true },
        .pierce = true,
        .ability = &def.abilities[0],
        .vfx_slot = 0,
        .hit_style = .zone_magic,
        .size = 64,
    });
    g.emit(.{ .area = .{ .p = origin, .dir = dir.angle(), .radius = q_half_width, .a = &def.abilities[0], .src = e } });

    const cd = def.abilities[0].cooldown(h.rank[0], st);
    h.cd[0] = cd;
    h.cd_max[0] = cd;
}

fn findWTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const aim_p = cursor orelse my_pos;
    var best_hero: c.Entity = .none;
    var best_hero_cur: f32 = c.std.math.floatMax(f32);
    var best_unit: c.Entity = .none;
    var best_unit_cur: f32 = c.std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) - u.radius > w_range) continue;
        const cur_d = p.dist(aim_p);
        if (u.kind == .hero) {
            if (cur_d < best_hero_cur) {
                best_hero_cur = cur_d;
                best_hero = r.e;
            }
        } else if (cur_d < best_unit_cur) {
            best_unit_cur = cur_d;
            best_unit = r.e;
        }
    }
    if (!best_hero.isNone() and (cursor == null or best_hero_cur <= 220 or best_unit.isNone() or best_hero_cur <= best_unit_cur + 80)) {
        return best_hero;
    }
    return best_unit;
}

fn findETarget(g: *c.Game, e: c.Entity, cursor: c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    var best: c.Entity = e;
    var best_cur: f32 = my_pos.dist(cursor);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team) continue;
        if (u.kind != .hero and u.kind != .tower) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) - u.radius > e_range) continue;
        const cur_d = p.dist(cursor);
        if (cur_d < best_cur) {
            best_cur = cur_d;
            best = r.e;
        }
    }
    return best;
}

fn monsoonHealPulse(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, ap: f32) void {
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const r = c.rankIdx(h.rank[3], 3);
    const heal_amt = r_heal[r] + 0.125 * ap;
    for (g.heroes[team]) |ally| {
        const u = g.aliveUnit(ally) orelse continue;
        if (!ally.eql(e) and c.kits.realmIsolated(g, e, ally)) continue;
        if (c.posOf(g, ally).dist(my_pos) - u.radius <= r_radius) {
            _ = c.effect.healUnit(g, e, ally, heal_amt);
        }
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) {
        d.u[0] = 0;
        d.u[5] = 0;
        if (findQChargeField(g, e)) |qf| qf.* = .{};
        clearQTelegraph(g, u.team);
        g.fields.clearSlot(g, e, 3);
        if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) h.kit.dyn.channel = .{};
        return;
    }

    // W passive companion Zephyr bird visible while W is learned and ready
    d.u[5] = if (h.rank[1] > 0 and h.cd[1] <= 0) 1 else 0;

    const my_pos = c.posOf(g, e);

    // Passive: Tailwind - 6% MS to nearby allied heroes facing Janna
    for (g.heroes[u.team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const apos = g.w.get(ally, .pos) orelse continue;
        const to_janna = my_pos.sub(apos.p);
        const dist = to_janna.len();
        if (dist > tailwind_range + 65.0) continue;
        if (dist <= 1.0 or c.Vec2.fromAngle(apos.face).dot(to_janna.norm()) > 0.0) {
            if (g.w.get(ally, .buffs)) |ab| {
                ab.add(.{ .kind = .ms, .value = tailwind_ms, .time = 0.25, .src = e });
            }
        }
    }

    // Q: Howling Gale charge tracking and auto-cast at 3s
    if (d.u[0] == 1) {
        if (findQChargeField(g, e)) |qf| {
            h.cd[0] = 0;
            const elapsed = q_charge_sentinel - qf.left;
            const frac = c.std.math.clamp(elapsed / q_max_charge, 0.0, 1.0);
            qf.radius = 55.0 + 45.0 * frac;
            updateQTelegraph(g, u.team, qf.p, qf.p2, q_min_range + (q_max_range - q_min_range) * frac);
            if (elapsed >= q_max_charge) {
                const origin = qf.p;
                const dir = qf.p2;
                qf.* = .{};
                fireHowlingGale(g, e, h, origin, dir, q_max_charge);
            }
        } else {
            d.u[0] = 0;
            clearQTelegraph(g, u.team);
        }
    }

    // E: Remove bonus AD buff if the shield broke early
    for (g.heroes[u.team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        const ahp = g.w.get(ally, .health) orelse continue;
        if (ahp.shield > 0) continue;
        const ab = g.w.get(ally, .buffs) orelse continue;
        var changed = false;
        for (&ab.list) |*b| {
            if (b.kind == .stats and b.src.eql(e) and b.stats.ad > 0) {
                b.* = .{};
                changed = true;
            }
        }
        if (changed) ab.settle();
    }

    // R: Monsoon channel periodic heals (every 0.25s up to 3.0s)
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) {
        if (g.w.get(e, .buffs)) |mb| {
            if (c.effect.blocksCast(mb)) {
                h.kit.dyn.channel = .{};
                g.fields.clearSlot(g, e, 3);
                return;
            }
        }
        const elapsed = h.kit.dyn.channel.dur - h.kit.dyn.channel.t;
        const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
        while (d.u[4] < r_max_ticks and elapsed >= r_tick_interval * @as(f32, @floatFromInt(d.u[4]))) {
            d.u[4] += 1;
            monsoonHealPulse(g, e, h, st.ap);
        }
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[1] > 0) {
        const pct = w_ms_pct[c.rankIdx(h.rank[1], 5)] + 0.02 * (s.ap / 100.0);
        s.ms += s.ms * pct;
    }
}

pub fn ghost(h: *const c.comp.Hero) bool {
    return h.rank[1] > 0;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => if (c.dynConst(h).u[0] == 1) 0 else q_mana[c.rankIdx(h.rank[0], 5)],
        1 => w_mana[c.rankIdx(h.rank[1], 5)],
        2 => e_mana[c.rankIdx(h.rank[2], 5)],
        3 => 100,
        else => 0,
    };
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    _ = h;
    _ = target;
    return .{ .magic_bonus = bonusMs(g, e) * tailwind_dmg_ratio };
}

pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    _ = h;
    if (slot == 1) return !findWTarget(g, e, cursor).isNone();
    return true;
}

pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    _ = p;
    if (g.w.get(e, .hero)) |h| {
        if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) {
            h.kit.dyn.channel = .{};
            g.fields.clearSlot(g, e, 3);
        }
    }
    return false;
}

pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 3 and h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) {
        h.kit.dyn.channel = .{};
        g.fields.clearSlot(g, e, 3);
    }
}

pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, target: c.Entity) void {
    _ = cursor;
    _ = target;
    if (slot != 3) return;
    const d = c.dyn(h);
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    while (d.u[4] < r_max_ticks) {
        d.u[4] += 1;
        monsoonHealPulse(g, e, h, st.ap);
    }
    g.fields.clearSlot(g, e, 3);
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    _ = cursor;
    if (slot == 0 and h.rank[0] > 0 and c.dynConst(h).u[0] == 1) {
        if (findQChargeField(g, e)) |qf| {
            const charge_s = q_charge_sentinel - qf.left;
            const origin = qf.p;
            const dir = qf.p2;
            qf.* = .{};
            fireHowlingGale(g, e, h, origin, dir, charge_s);
            return true;
        }
    }
    return false;
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or dealt <= 0) return;
    const db = g.w.get(dst, .buffs) orelse return;
    const d = c.dyn(h);

    if (db.has(.knockup)) {
        const k_dur = @as(f32, @floatFromInt(d.u[1])) / 100.0;
        if (k_dur > 0.50) {
            for (&db.list) |*b| {
                if (b.kind == .knockup and b.src.eql(src)) b.time = @max(b.time, k_dur);
            }
        }
        if (tu.kind == .hero and d.u[2] == 1) {
            d.u[2] = 0;
            refundE(h);
        }
    } else if (db.has(.slow) and d.u[3] == 1) {
        const st = if (g.w.get(src, .stats)) |s| s.* else def.base;
        const slow_amt = @min(0.99, w_slow[c.rankIdx(h.rank[1], 5)] + 0.06 * (st.ap / 100.0));
        for (&db.list) |*b| {
            if (b.kind == .slow and b.src.eql(src)) {
                b.value = @max(b.value, slow_amt);
                b.time = @max(b.time, w_slow_dur);
            }
        }
        if (tu.kind == .hero) {
            d.u[3] = 0;
            refundE(h);
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const team = c.teamOf(ctx.g, ctx.e);
    const my_pos = c.posOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => {
            if (d.u[0] == 1) {
                if (findQChargeField(ctx.g, ctx.e)) |qf| {
                    const charge_s = q_charge_sentinel - qf.left;
                    const origin = qf.p;
                    const dir = qf.p2;
                    qf.* = .{};
                    fireHowlingGale(ctx.g, ctx.e, ctx.h, origin, dir, charge_s);
                    return;
                }
            }
            const dir = c.dirTo(my_pos, ctx.cursor);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);
            if (ctx.g.fields.spawnGroundZone(ctx.e, team, my_pos, 55.0, q_charge_sentinel, 0, 0, .magic)) |idx| {
                ctx.g.fields.list[idx].tag = tag_q_charge;
                ctx.g.fields.list[idx].slot = 0;
                ctx.g.fields.list[idx].dir = dir.angle();
                ctx.g.fields.list[idx].charge_dur = q_max_charge;
                ctx.g.fields.list[idx].p2 = dir;
                d.u[0] = 1;
                ctx.h.cd[0] = 0;
                ctx.g.fx(my_pos, .{
                    .kind = .telegraph_rect,
                    .dur = q_max_charge,
                    .radius = q_min_range,
                    .width = q_half_width,
                    .dir = dir.angle(),
                    .to = my_pos.add(dir.mul(q_min_range)),
                    .team = team,
                    .color = style.vfx_pal.ice,
                });
            }
        },
        1 => {
            const tgt = findWTarget(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            const r = c.rankIdx(ctx.spell.rank, 5);
            const b_ms = bonusMs(ctx.g, ctx.e);
            const dmg = w_dmg[r] + 0.50 * ctx.stats.ap + 0.30 * b_ms;
            d.u[3] = 1;
            d.u[5] = 0;
            _ = c.projectile.spawnHoming(ctx.g, .{
                .src = ctx.e,
                .team = team,
                .start = my_pos,
                .target = tgt,
                .speed = w_speed,
                .dmg = dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = &def.abilities[1],
                .vfx_slot = 1,
                .hit_style = .bolt_magic,
                .size = 24,
            });
        },
        2 => {
            const tgt = findETarget(ctx.g, ctx.e, ctx.cursor);
            const r = c.rankIdx(ctx.spell.rank, 5);
            const shield_amt = e_shield[r] + 0.55 * ctx.stats.ap;
            const bonus_ad = e_ad[r] + 0.10 * ctx.stats.ap;
            const tgt_pos = c.posOf(ctx.g, tgt);
            if (ctx.g.w.get(tgt, .buffs)) |tb| {
                c.effect.shieldUnit(ctx.g, tgt, shield_amt, e_dur);
                for (&tb.list) |*bx| {
                    if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
                        bx.src = ctx.e;
                    }
                }
                tb.add(.{ .kind = .stats, .time = e_dur, .stats = .{ .ad = bonus_ad }, .src = ctx.e });
            } else if (ctx.g.w.get(tgt, .health)) |thp| {
                thp.shield += shield_amt;
                ctx.g.fx(tgt_pos, .{ .kind = .ring, .dur = e_dur, .radius = 110, .color = style.vfx_pal.ice });
            }
            ctx.g.emit(.{ .area = .{ .p = tgt_pos, .dir = 0, .radius = 125, .a = &def.abilities[2], .src = ctx.e } });
        },
        3 => {
            if (ctx.h.kit.dyn.channel.active) ctx.h.kit.dyn.channel = .{};
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            const enemies = c.effect.queryCircle(ctx.g, ctx.e, team, my_pos, r_radius, .{});
            var hit_hero = false;
            for (enemies.slice()) |dst| {
                const dist = c.posOf(ctx.g, dst).dist(my_pos);
                const push_amt = @max(100.0, r_knockback_max - dist);
                c.effect.displaceUnit(ctx.g, dst, my_pos, push_amt);
                if (c.effect.applyCc(ctx.g, ctx.e, dst, .knockup, 0.25, 0)) {
                    if (ctx.g.w.get(dst, .unit)) |du| if (du.kind == .hero) {
                        hit_hero = true;
                    };
                }
            }
            if (hit_hero) refundE(ctx.h);

            if (ctx.g.w.get(ctx.e, .order)) |ord| ord.* = .{};
            if (ctx.g.w.get(ctx.e, .mover)) |mov| c.movement.stop(mov);
            if (ctx.g.fields.spawnGroundZone(ctx.e, team, my_pos, r_radius, r_channel_dur, 0, 0, .magic)) |idx| {
                ctx.g.fields.list[idx].slot = 3;
                ctx.g.fields.list[idx].follow_owner = true;
            }
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = ctx.e } });
            c.startChannel(ctx.h, 3, r_channel_dur, ctx.cursor, ctx.e, false);
            d.u[4] = 1;
            monsoonHealPulse(ctx.g, ctx.e, ctx.h, ctx.stats.ap);
        },
        else => {},
    }
}

pub fn aiCombo(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *c.data.Stats, p: c.Vec2, slot: u8, a: *const c.data.Ability, tp: c.Vec2, vel: c.Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (c.dynConst(h).u[0] == 1) {
            if (dist <= q_max_range) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
                return true;
            }
        } else if (dist <= 1100) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= w_range) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= 750 and (my_hp.hp < my_hp.max * 0.9 or ehp.hp < ehp.max)) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        3 => if (dist <= 450 and (my_hp.hp < my_hp.max * 0.55 or dist <= 280)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "janna passive tailwind speeds facing allies and empowers basic attacks" {
    const g = try c.testDuel(.janna);
    defer g.destroy();
    const player = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(player, .hero).?.mp = g.w.get(player, .stats).?.mp;

    g.teleport(player, .{ .x = 6400, .y = 7000 });
    g.teleport(ally, .{ .x = 6000, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    // Ally faces toward Janna (+X)
    g.w.get(ally, .pos).?.face = 0;
    c.runSim(g, 0.1);
    const ally_buffs = g.w.get(ally, .buffs).?;
    try c.std.testing.expect(ally_buffs.has(.ms));

    // Janna W passive grants bonus MS which feeds Tailwind on-hit magic damage
    const mod = modifyBasicAttack(g, player, g.w.get(player, .hero).?, foe);
    try c.std.testing.expect(mod.magic_bonus > 0);
    try c.std.testing.expect(ghost(g.w.get(player, .hero).?));
}

test "janna q charges for higher damage/knockup and refunds e cooldown" {
    const g = try c.testDuel(.janna);
    defer g.destroy();
    const player = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(player, .hero).?.mp = g.w.get(player, .stats).?.mp;

    g.teleport(player, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(player, .hero).?;
    g.command(player, .{ .stop = {} });
    // Cast E first so we can verify Q triggers the 20% refund
    g.command(player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    const e_cd_before = h.cd[2];
    try c.std.testing.expect(e_cd_before > 5.0);

    // Start charging Q, wait 1.5s, verify telegraph_rect & slot 0 field, then recast
    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 1.5);
    try c.std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[0]);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try c.std.testing.expect(saw_q_telegraph);
    const e_cd_pre_recast = h.cd[2];
    g.command(player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.6);

    var saw_q_telegraph_after = false;
    var fq2 = g.w.query(&.{.fx});
    while (fq2.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph_after = true;
    };
    try c.std.testing.expect(!saw_q_telegraph_after);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try c.std.testing.expect(h.cd[2] < e_cd_pre_recast * 0.85);
}

test "janna w slows, e shields with ad, and r knocks back and heals" {
    const g = try c.testDuel(.janna);
    defer g.destroy();
    const player = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(player, .hero).?.mp = g.w.get(player, .stats).?.mp;

    g.teleport(player, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(player, .hero).?;
    const base_ad = g.w.get(player, .stats).?.ad;
    g.command(player, .{ .stop = {} });

    // Cast E on self: grants shield (tagged with src) + bonus AD
    g.command(player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    try c.std.testing.expect(g.w.get(player, .health).?.shield > 100);
    try c.std.testing.expect(g.w.get(player, .stats).?.ad > base_ad + 20);
    var shield_has_src = false;
    for (g.w.get(player, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(player)) shield_has_src = true;
    }
    try c.std.testing.expect(shield_has_src);

    // Cast W on foe: hides Zephyr bird while on CD, damages and slows
    try c.std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[5]);
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.5);
    try c.std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[5]);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // Damage Janna then cast R: spawns slot 3 field, knocks foe back and heals Janna, then move cancels field
    const jhp = g.w.get(player, .health).?;
    jhp.hp = jhp.max * 0.5;
    const hp_pre_r = jhp.hp;
    const dist_pre_r = c.posOf(g, foe).dist(c.posOf(g, player));
    g.command(player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 1.0);
    var saw_r_field = false;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.slot == 3 and f.owner.eql(player) and f.left > 0) saw_r_field = true;
    }
    try c.std.testing.expect(saw_r_field);
    try c.std.testing.expect(c.posOf(g, foe).dist(c.posOf(g, player)) > dist_pre_r + 150);
    try c.std.testing.expect(g.w.get(player, .health).?.hp > hp_pre_r + 150);
    try c.std.testing.expect(h.cd[3] > 50);

    _ = onMoveOrder(g, player, .{ .x = 6500, .y = 7000 });
    var saw_r_field_after = false;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.slot == 3 and f.owner.eql(player) and f.left > 0) saw_r_field_after = true;
    }
    try c.std.testing.expect(!saw_r_field_after);
}

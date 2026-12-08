//! Xayah (逆羽): Clean Cuts piercing Feathers, Double Daggers, Deadly Plumage AS/bonus hit, Bladecaller recall root, Featherstorm untargetable fan.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const feather_tag: u8 = 77;
const feather_dur: f32 = 6.0;
const passive_range: f32 = 950;
const passive_speed: f32 = 3200;
const q_range: f32 = 1100;
const q_telegraph_hw: f32 = 73;
const r_range: f32 = 1060;
const r_cone_half: f32 = 0.45;
const r_fire_delay: f32 = 0.75;
const dagger_speed: f32 = 2800;
const e_recall_speed: f32 = 3200;
const e_width: f32 = 65;
const e_root_dur: f32 = 1.25;
const w_dur: f32 = 4.0;
const r_untargetable_dur: f32 = 1.5;

const q_telegraph_flag: u8 = 1;

pub const def: data.HeroDef = .{
    .name = "霞",
    .title = "逆羽",
    .role = "射手",
    .lore = "反叛的瓦斯塔亚羽客，每次施法蓄积锐羽穿透敌阵并落羽于地，最终呼羽归巢禁锢群敌。",
    .passive = .{ "清洁之刃", "施放技能后获得3层羽毛（上限5层）；普攻穿透直线敌人并在终点留下持续6秒的羽毛。" },
    .base = .{
        .hp = 590,
        .mp = 340,
        .hp_regen = 3.25,
        .mp_regen = 8.25,
        .ad = 60,
        .armor = 25,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 325,
        .range = 525,
    },
    .per = .{
        .hp = 100,
        .mp = 40,
        .hp_regen = 0.55,
        .mp_regen = 0.75,
        .ad = 3.5,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.039,
    },
    .projectile_speed = 2100,
    .abilities = .{
        .{
            .name = "双刃",
            .desc = "向前方发射两把穿透飞羽，每把造成45/60/75/90/105(+50%额外AD)物理伤害并在终点留下2根羽毛。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 35,
            .dmg = 45,
            .dmg_per = 15,
            .range = q_range,
            .radius = 45,
            .speed = dagger_speed,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "致命羽衣",
            .desc = "4秒内获得35/40/45/50/55%攻速，普攻额外造成20%物理伤害，命中敌方英雄获得30%移速。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 18,
            .cd_per = 1,
            .mana = 60,
            .buff_dur = w_dur,
        },
        .{
            .name = "呼羽",
            .desc = "召回所有场上羽毛，对沿途敌人造成50/65/80/95/110(+40%额外AD)物理伤害（随暴击率提升，多羽递减）；命中3根及以上禁锢1.25秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 12,
            .cd_per = 1,
            .mana = 20,
            .dmg = 50,
            .dmg_per = 15,
            .range = 2400,
            .radius = e_width,
            .speed = e_recall_speed,
            .cc = .root,
            .cc_dur = e_root_dur,
            .windup = 0.10,
            .recover = 0.05,
        },
        .{
            .name = "暴羽漫天",
            .desc = "跃向空中获得1.5秒不可选中与移速加成，随后扇形齐射5把穿透飞羽造成200/300/400(+100%额外AD)物理伤害并留下5根羽毛。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 100,
            .range = r_range,
            .radius = 32,
            .speed = dagger_speed,
            .pierce = true,
        },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .botrk, .deaths_dance },
};

// DynState layout:
// u[0] = P Clean Cuts stored Feather stacks (0..5)
// u[1] = W Deadly Plumage rank (1..5)
// u[2] = Q telegraph emitted flag
// u[3] = R Featherstorm aerial height stage (0=ground, 1=rising, 2=apex, 3=descending)
// f[0] = P Clean Cuts stack decay timer
// f[1] = W Deadly Plumage remaining duration
// f[2] = R Featherstorm untargetable + ghost duration
// f[4] = R Featherstorm delayed volley countdown (0.75s)
// f[5] = R Featherstorm locked aim angle

fn bonusAd(st: data.Stats, level: u8) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn isFeather(f: *const c.field.Field, owner: Entity) bool {
    return f.kind == .ground_zone and f.tag == feather_tag and f.owner.eql(owner) and f.left > 0;
}

fn featherPos(f: *const c.field.Field) Vec2 {
    if (f.arm_t > 0 and f.tick_acc > 0) {
        const frac = 1.0 - f.arm_t / f.tick_acc;
        return f.p2.lerp(f.p, frac);
    }
    return f.p;
}

fn countFeathers(g: *const Game, owner: Entity) u8 {
    var n: u8 = 0;
    for (&g.fields.list) |*f| {
        if (isFeather(f, owner)) n +|= 1;
    }
    return n;
}

fn dropFeather(g: *Game, owner: Entity, team: u8, start: Vec2, end: Vec2, speed: f32) void {
    const clamped = Vec2.init(
        c.std.math.clamp(end.x, 50.0, c.game.map.wf - 50.0),
        c.std.math.clamp(end.y, 50.0, c.game.map.hf - 50.0),
    );
    const travel = if (speed > 0) start.dist(clamped) / speed else 0;
    const idx = g.fields.spawnGroundZone(owner, team, clamped, 48.0, travel + feather_dur, 0, 0, .physical) orelse return;
    g.fields.list[idx].tag = feather_tag;
    g.fields.list[idx].slot = 2;
    g.fields.list[idx].dir = c.dirTo(start, clamped).angle();
    g.fields.list[idx].no_vfx = travel > 0;
    g.fields.list[idx].arm_t = travel;
    g.fields.list[idx].tick_acc = travel;
    g.fields.list[idx].p2 = start;
}

fn isRecallMarkBuff(bx: *const comp.Buff, owner: Entity) bool {
    return bx.kind == .stats and bx.src.eql(owner) and bx.stats.ad == 0 and bx.stats.ap == 0 and bx.stats.armor == 0 and bx.stats.ms == 0;
}

fn clearRecallMarks(g: *Game, owner: Entity) void {
    var q = g.w.query(&.{.buffs});
    while (q.next()) |r| {
        const bf = r.get(.buffs);
        var changed = false;
        for (&bf.list) |*bx| {
            if (isRecallMarkBuff(bx, owner)) {
                bx.* = .{};
                changed = true;
            }
        }
        if (changed) bf.settle();
    }
}

fn recordRecallHit(g: *Game, owner: Entity, dst: Entity) u8 {
    const bf = g.w.get(dst, .buffs) orelse return 1;
    for (&bf.list) |*bx| {
        if (isRecallMarkBuff(bx, owner)) {
            bx.value += 1.0;
            bx.time = 0.9;
            return @intFromFloat(@round(bx.value));
        }
    }
    bf.add(.{ .kind = .stats, .value = 1.0, .time = 0.9, .src = owner });
    return 1;
}

fn fireUltVolley(g: *Game, e: Entity, h: *comp.Hero, angle: f32) void {
    const u = g.w.get(e, .unit) orelse return;
    const pos = g.w.get(e, .pos) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const sp = c.spellbook.resolveSlot(h, 3);
    const dmg = c.spellbook.computeDamage(sp, st.*) + 1.00 * bonusAd(st.*, h.level);
    pos.face = angle;

    g.emit(.{ .area = .{ .p = pos.p, .dir = angle, .radius = r_range, .a = sp.def, .src = e } });

    const offsets = [5]f32{ -0.40, -0.20, 0.0, 0.20, 0.40 };
    for (offsets) |off| {
        const dir_i = Vec2.fromAngle(angle + off);
        const start = pos.p.add(dir_i.mul(u.radius + 15.0));
        const end_p = start.add(dir_i.mul(r_range));
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = u.team,
            .start = start,
            .dir = dir_i,
            .speed = dagger_speed,
            .range = r_range,
            .width = 32,
            .dmg = dmg,
            .dtype = .physical,
            .pierce = true,
            .ability = sp.def,
            .color = sp.def.color,
            .size = 36,
            .vfx_slot = 3,
        });
        dropFeather(g, e, u.team, start, end_p, dagger_speed);
    }
}

fn stepRecallFeathers(g: *Game, e: Entity) void {
    const my_pos = c.posOf(g, e);
    const e_ab = &def.abilities[2];
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr_row| {
        const pr = pr_row.get(.proj);
        if (!pr.src.eql(e) or pr.vfx_slot != 2 or pr.mode != .boomerang_back) continue;
        const p_pos = pr_row.get(.pos);
        if (p_pos.p.dist(p_pos.prev) <= 0.01) continue;

        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |ur| {
            const tu = ur.get(.unit);
            if (tu.kind.structure() or !g.targetable(ur.e, pr.team)) continue;
            if (c.kits.realmIsolated(g, e, ur.e)) continue;
            const seen = for (pr.hits[0..pr.nhits]) |he| {
                if (he.eql(ur.e)) break true;
            } else false;
            if (seen or pr.nhits == pr.hits.len) continue;
            const up = ur.get(.pos).p;
            if (Vec2.segDist(up, p_pos.prev, p_pos.p) > pr.width + tu.radius) continue;

            pr.hits[pr.nhits] = ur.e;
            pr.nhits += 1;

            const total_hits = recordRecallHit(g, e, ur.e);
            const prev_hits = total_hits -| 1;
            const falloff: f32 = @max(0.10, 1.0 - 0.05 * @as(f32, @floatFromInt(prev_hits)));
            g.hit(.{
                .src = e,
                .dst = ur.e,
                .amount = pr.dmg * falloff,
                .dtype = .physical,
                .flags = .{ .ability = true, .proc = true },
                .style = e_ab.style,
            });
            if (total_hits == 3) {
                _ = c.effect.applyCc(g, e, ur.e, .root, e_root_dur, 0);
                g.emit(.{ .area = .{
                    .p = up,
                    .dir = c.dirTo(up, my_pos).angle(),
                    .radius = 160.0,
                    .a = e_ab,
                    .src = e,
                    .variant = 1,
                } });
            }
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) {
        d.f[2] = 0;
        d.f[4] = 0;
        d.u[3] = 0;
        return;
    }

    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.f[0] = 0;
            d.u[0] = 0;
        }
    }
    if (d.f[1] > 0) d.f[1] = @max(0.0, d.f[1] - c.dt);

    if (d.f[2] > 0) {
        d.f[2] = @max(0.0, d.f[2] - c.dt);
        if (d.f[2] <= 0) {
            d.u[3] = 0;
        } else {
            const elapsed = r_untargetable_dur - d.f[2];
            d.u[3] = if (elapsed < 0.15) 1 else if (elapsed < 1.25) 2 else 3;
        }
    } else {
        d.u[3] = 0;
    }

    if (d.f[4] > 0) {
        d.f[4] -= c.dt;
        if (d.f[4] <= 0) {
            d.f[4] = 0;
            fireUltVolley(g, e, h, d.f[5]);
        }
    }

    // Emit Q windup telegraph_rect once when cast begins.
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if ((d.u[2] & q_telegraph_flag) == 0) {
            d.u[2] |= q_telegraph_flag;
            const p = c.posOf(g, e);
            const dir = c.dirTo(p, h.cast.at);
            const start = p.add(dir.mul(u.radius));
            g.fx(start, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_range,
                .width = q_telegraph_hw,
                .dir = dir.angle(),
                .to = start.add(dir.mul(q_range)),
                .team = u.team,
                .color = style.vfx_pal.rose,
            });
        }
    } else {
        d.u[2] &= ~q_telegraph_flag;
    }

    for (&g.fields.list) |*f| {
        if (isFeather(f, e) and f.arm_t > 0) {
            f.arm_t = @max(0.0, f.arm_t - c.dt);
            if (f.arm_t <= 0) f.no_vfx = false;
        }
    }

    stepRecallFeathers(g, e);
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0) {
        const w_rank: u8 = @max(@as(u8, 1), d.u[1]);
        const as_bonus: f32 = 0.35 + 0.05 * @as(f32, @floatFromInt(w_rank -| 1));
        s.as_pct += as_bonus;
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 1) {
        const w_rank: u8 = @max(@as(u8, 1), h.rank[1]);
        return 60.0 - 5.0 * @as(f32, @floatFromInt(w_rank -| 1));
    }
    return c.spellbook.resolveSlot(h, slot).def.mana;
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[2] > 0;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    const alive = if (g.w.get(e, .unit)) |u| u.alive else false;
    return alive and c.dynConst(h).f[2] > 0;
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[0] > 0 or d.f[1] > 0;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    _ = cursor;
    if (slot == 2) return countFeathers(g, e) > 0;
    return true;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (slot < 4) {
        d.u[0] = @min(@as(u8, 5), d.u[0] + 3);
        d.f[0] = feather_dur;
    }
    if (slot == 3) {
        d.f[2] = r_untargetable_dur;
        d.u[3] = 1;
        d.f[4] = r_fire_delay;
        if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .ms, .value = 0.30, .time = r_untargetable_dur });
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    const w_active = d.f[1] > 0;
    if (d.u[0] > 0) {
        d.u[0] -= 1;
        if (d.u[0] == 0) d.f[0] = 0;

        if (g.w.get(e, .unit)) |u| {
            const pos = c.posOf(g, e);
            const tp = c.posOf(g, target);
            const dir = c.dirTo(pos, tp);
            const st = g.w.get(e, .stats).?.*;
            const pass_dmg = st.ad * c.effect.levelLerp(h.level, 0.35, 0.55);
            const start = pos.add(dir.mul(u.radius));
            const end_p = start.add(dir.mul(passive_range));

            const pe = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = passive_speed,
                .range = passive_range,
                .width = 50,
                .dmg = pass_dmg,
                .dtype = .physical,
                .flags = .{ .proc = true },
                .pierce = true,
                .color = data.hero(h.kind).color,
                .size = 28,
                .vfx_slot = 0,
            });
            if (g.w.get(pe, .proj)) |pr| {
                pr.hits[0] = target;
                pr.nhits = 1;
            }
            dropFeather(g, e, u.team, start, end_p, passive_speed);
        }
    }

    if (w_active) {
        return .{ .vfx_slot = 1, .extra_visual_shots = 1, .hit_style = .buff_haste };
    }
    return .{};
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc) return;
    const d = c.dyn(h);
    if (flags.basic and d.f[1] > 0) {
        const st = g.w.get(src, .stats).?.*;
        const mult: f32 = if (flags.crit) (1.75 + st.crit_dmg) else 1.0;
        const bonus = st.ad * mult * 0.20;
        if (bonus > 0) {
            g.hit(.{
                .src = src,
                .dst = dst,
                .amount = bonus,
                .dtype = .physical,
                .flags = .{ .basic = true, .proc = true },
                .style = .buff_haste,
            });
        }
        if (tu.kind == .hero) {
            if (g.w.get(src, .buffs)) |b| b.add(.{ .kind = .ms, .value = 0.30, .time = 1.5 });
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = ctx.g.w.get(ctx.e, .unit).?;
    const pos = ctx.g.w.get(ctx.e, .pos).?;

    switch (ctx.slot) {
        0 => {
            const dmg = ctx.dmg + 0.50 * bonusAd(ctx.stats, ctx.h.level);
            const dir = c.dirTo(pos.p, ctx.cursor);
            const perp = Vec2.init(-dir.y, dir.x);
            for ([2]f32{ -28.0, 28.0 }) |lat| {
                const start = pos.p.add(dir.mul(u.radius)).add(perp.mul(lat));
                const end_p = start.add(dir.mul(q_range));
                _ = c.projectile.spawnLinear(ctx.g, .{
                    .src = ctx.e,
                    .team = u.team,
                    .start = start,
                    .dir = dir,
                    .speed = dagger_speed,
                    .range = q_range,
                    .width = 45,
                    .dmg = dmg,
                    .dtype = .physical,
                    .pierce = true,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 36,
                    .vfx_slot = 0,
                });
                dropFeather(ctx.g, ctx.e, u.team, start, end_p, dagger_speed);
            }
        },
        1 => {
            d.f[1] = w_dur;
            d.u[1] = ctx.spell.rank;
        },
        2 => {
            clearRecallMarks(ctx.g, ctx.e);
            const base_dmg = (ctx.dmg + 0.40 * bonusAd(ctx.stats, ctx.h.level)) * (1.0 + 0.75 * ctx.stats.crit);
            for (&ctx.g.fields.list) |*f| {
                if (!isFeather(f, ctx.e)) continue;
                const fp = featherPos(f);
                f.* = .{};

                const dir = c.dirTo(fp, pos.p);
                const pe = c.projectile.spawnBoomerang(ctx.g, .{
                    .src = ctx.e,
                    .team = u.team,
                    .start = fp,
                    .dir = dir,
                    .speed = e_recall_speed,
                    .range = 0,
                    .width = e_width,
                    .dmg = base_dmg,
                    .return_dmg = base_dmg,
                    .dtype = .physical,
                    .return_dtype = .physical,
                    .pierce = true,
                    .color = ctx.spell.def.color,
                    .size = 38,
                    .vfx_slot = 2,
                });
                if (ctx.g.w.get(pe, .proj)) |pr| {
                    pr.mode = .boomerang_back;
                    pr.no_collide = true;
                    pr.pierce = true;
                    pr.hit_style = ctx.spell.def.style;
                }
            }
        },
        3 => {
            const aim_ang = c.dirTo(pos.p, ctx.cursor).angle();
            d.f[5] = aim_ang;
            ctx.g.fx(pos.p, .{
                .kind = .telegraph_cone,
                .dur = r_fire_delay,
                .radius = r_range,
                .width = r_cone_half,
                .dir = aim_ang,
                .team = u.team,
                .color = style.vfx_pal.rose,
            });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = h;
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        1 => if (dist <= st.range + 150.0) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => {
            var line_hits: u8 = 0;
            for (&g.fields.list) |*f| {
                if (!isFeather(f, e)) continue;
                const fp = featherPos(f);
                if (Vec2.segDist(tp, fp, p) <= e_width + 65.0) line_hits +|= 1;
            }
            if (line_hits >= 3 or (line_hits >= 2 and ehp.hp < ehp.max * 0.5)) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                return true;
            }
        },
        3 => if (my_hp.hp < my_hp.max * 0.45 or (dist <= r_range * 0.85 and ehp.hp < ehp.max * 0.40)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "xayah passive clean cuts stacks on cast, pierces line, and drops 6s feathers" {
    const g = try c.testDuel(.xayah);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6200, .y = 7000 });
    g.teleport(foe, .{ .x = 6600, .y = 7000 });

    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.1);
    try c.std.testing.expectEqual(@as(u8, 3), c.dynConst(g.w.get(p, .hero).?).u[0]);

    // Extra enemy behind primary target along attack line.
    const behind = g.w.spawnWith(.{
        .pos = comp.Position{ .p = .{ .x = 6950, .y = 7000 }, .prev = .{ .x = 6950, .y = 7000 } },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = comp.Health{ .hp = 500, .max = 500 },
        .stats = data.Stats{ .hp = 500 },
    });
    const behind_hp0 = g.w.get(behind, .health).?.hp;

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    try c.std.testing.expect(g.w.get(behind, .health).?.hp < behind_hp0);
    try c.std.testing.expect(countFeathers(g, p) >= 1);
}

test "xayah Q emits windup telegraph_rect, fires two piercing daggers, and leaves two planted feathers" {
    const g = try c.testDuel(.xayah);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6200, .y = 7000 });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.05);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_q_telegraph = true;
    }
    try c.std.testing.expect(saw_q_telegraph);

    c.runSim(g, 0.70);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try c.std.testing.expectEqual(@as(u8, 2), countFeathers(g, p));
}

test "xayah W boosts attack speed, deals 20% bonus damage with extra visual feather, and grants MS on hero hit" {
    const g = try c.testDuel(.xayah);
    defer g.destroy();

    const p = g.player;
    const ph = g.w.get(p, .hero).?;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6300, .y = 7000 });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    const as_before = g.w.get(p, .stats).?.as_pct;
    const ms_before = g.w.get(p, .stats).?.ms;

    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.1);
    try c.std.testing.expect(g.w.get(p, .stats).?.as_pct > as_before + 0.50);
    const mod = modifyBasicAttack(g, p, ph, foe);
    try c.std.testing.expectEqual(@as(u8, 1), mod.vfx_slot);
    try c.std.testing.expectEqual(@as(u8, 1), mod.extra_visual_shots);

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    try c.std.testing.expect(g.w.get(p, .stats).?.ms > ms_before + 50.0);
}

test "xayah E recalls feathers as moving projectiles, deals crit-scaled damage, and roots on 3+ hits" {
    const g = try c.testDuel(.xayah);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6200, .y = 7000 });
    g.teleport(foe, .{ .x = 6600, .y = 7000 });

    // Q drops 2 feathers + R drops 5 feathers behind foe.
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.75);
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 1.25);
    try c.std.testing.expect(countFeathers(g, p) >= 3);

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, p) } });
    c.runSim(g, 0.15);

    var saw_recall_proj = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        const pj = pr.get(.proj);
        if (pj.src.eql(p) and pj.vfx_slot == 2 and pj.mode == .boomerang_back) saw_recall_proj = true;
    }
    try c.std.testing.expect(saw_recall_proj);
    try c.std.testing.expectEqual(@as(u8, 0), countFeathers(g, p));

    c.runSim(g, 0.45);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
}

test "xayah R leaps untargetable with telegraph_cone, fires 5 daggers at 0.75s leaving 5 feathers" {
    const g = try c.testDuel(.xayah);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6200, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.1);
    try c.std.testing.expect(c.kits.untargetable(g, p));
    var saw_r_cone = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_cone) saw_r_cone = true;
    }
    try c.std.testing.expect(saw_r_cone);
    // Feathers have not fired yet before 0.75s aerial rise completes.
    try c.std.testing.expectEqual(@as(u8, 0), countFeathers(g, p));

    c.runSim(g, 1.15);
    try c.std.testing.expect(c.kits.untargetable(g, p));
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try c.std.testing.expectEqual(@as(u8, 5), countFeathers(g, p));

    c.runSim(g, 0.35);
    try c.std.testing.expect(!c.kits.untargetable(g, p));
}

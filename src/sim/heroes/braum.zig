//! Braum — The Heart of the Freljord: frontline warden with Concussive Blows, ice bolt, ally leap, directional shield, and glacial fissure.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const max_mark_slots = 3;
const stack_duration: f32 = 4.0;
const concussive_mark_tag: f32 = 4.17;
const bastion_mark_val: f32 = 88.0;
const q_base = [_]f32{ 75, 120, 165, 210, 255 };
const w_flat = [_]f32{ 20, 25, 30, 35, 40 };
const e_dur = [_]f32{ 3.0, 3.25, 3.5, 3.75, 4.0 };
const e_red = [_]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 };
const r_base = [_]f32{ 150, 250, 350 };
const r_slow = [_]f32{ 0.40, 0.50, 0.60 };

pub const def: data.HeroDef = .{
    .name = "布隆",
    .title = "弗雷尔卓德之心",
    .role = "守护辅助",
    .lore = "弗雷尔卓德的巨盾守卫者，以寒冰坚盾迎击飞弹、庇护盟友并震碎大地。",
    .passive = .{ "震荡猛击", "普攻与Q对目标叠加标记，友军普攻可继续叠层，满4层造成魔法伤害并眩晕目标。" },
    .base = .{ .hp = 610, .mp = 311, .hp_regen = 1.7, .mp_regen = 1.4, .armor = 35, .mr = 32, .ad = 55, .attack_speed = 0.644, .ms = 335, .range = 125 },
    .per = .{ .hp = 129.6, .mp = 52.0, .hp_regen = 0.23, .mp_regen = 0.19, .armor = 5.78, .mr = 2.37, .ad = 3.70, .as_pct = 0.035 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .steelcaps, .heartsteel, .thornmail, .jaksho, .spirit_visage },
    .abilities = .{
        .{
            .name = "寒冬之咬",
            .desc = "发射冰块造成附带最大生命值的魔法伤害、高额减速并叠加1层震荡猛击。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 45,
            .dmg = 75,
            .dmg_per = 45,
            .range = 1050,
            .radius = 60,
            .speed = 1700,
            .dtype = .magic,
            .windup = 0.25,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.70,
            .cc_dur = 2.0,
        },
        .{
            .name = "挺身而出",
            .desc = "跃向目标友军旁，为双方提供基于布隆双抗的护甲与魔抗加成。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12,
            .cd_per = 1.0,
            .mana = 40,
            .range = 650,
            .radius = 220,
            .speed = 1600,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "坚不可摧",
            .desc = "举起寒冰巨盾面向目标方向，格挡首枚敌方飞行物并减少后续所受伤害。",
            .kind = .special,
            .style = .wall_field,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 30,
            .range = 400,
            .radius = 160,
            .windup = 0.05,
        },
        .{
            .name = "冰川裂隙",
            .desc = "重击地面击飞直线敌人，并留下持续减速的冰霜裂隙。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.60,
            .range = 1200,
            .radius = 115,
            .speed = 2200,
            .dtype = .magic,
            .windup = 0.50,
            .recover = 0.15,
            .cc = .knockup,
            .cc_dur = 1.2,
        },
    },
};

fn procDmg(level: u8) f32 {
    return c.effect.levelLerp(level, 26.0, 216.0);
}

fn immuneDur(level: u8) f32 {
    return if (level >= 13) 4.0 else if (level >= 7) 6.0 else 8.0;
}

fn findMarkSlot(d: *const c.kits.DynState, target: Entity) ?usize {
    for (0..max_mark_slots) |i| {
        if (d.u[i] != 0 and d.ent[i].eql(target)) return i;
    }
    return null;
}

fn allocMarkSlot(d: *c.kits.DynState, target: Entity) usize {
    if (findMarkSlot(d, target)) |i| return i;
    var best: usize = 0;
    var best_t: f32 = c.std.math.floatMax(f32);
    for (0..max_mark_slots) |i| {
        if (d.u[i] == 0 or d.ent[i].isNone()) {
            d.ent[i] = target;
            d.u[i] = 0;
            d.f[i] = 0;
            d.f[8 + i] = -100;
            return i;
        }
        const score = if (d.u[i] == 255) d.f[i] + 100.0 else d.f[i];
        if (score < best_t) {
            best_t = score;
            best = i;
        }
    }
    d.ent[best] = target;
    d.u[best] = 0;
    d.f[best] = 0;
    d.f[8 + best] = -100;
    return best;
}

fn setConcussiveMark(g: *Game, src: Entity, dst: Entity, stacks: u8) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const val: f32 = @floatFromInt(stacks);
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.dur - concussive_mark_tag) < 0.01) {
            x.value = val;
            x.time = stack_duration;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = val, .time = stack_duration, .dur = concussive_mark_tag, .src = src });
}

fn clearConcussiveMark(g: *Game, src: Entity, dst: Entity) void {
    const b = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.dur - concussive_mark_tag) < 0.01) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
}

fn addBastionBuff(g: *Game, src: Entity, dst: Entity, armor: f32, mr: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - bastion_mark_val) < 0.01) {
            x.stats = .{ .armor = armor, .mr = mr };
            x.time = 3.0;
            return;
        }
    }
    b.add(.{
        .kind = .stats,
        .value = bastion_mark_val,
        .stats = .{ .armor = armor, .mr = mr },
        .time = 3.0,
        .src = src,
    });
}

fn applyConcussiveStack(g: *Game, src: Entity, h: *comp.Hero, target: Entity) void {
    const tu = g.aliveUnit(target) orelse return;
    if (tu.kind.structure()) return;
    const d = c.dyn(h);
    const slot = allocMarkSlot(d, target);
    if (d.u[slot] == 255) return;

    d.u[slot] += 1;
    if (d.u[slot] >= 4) {
        d.u[slot] = 255;
        d.f[slot] = immuneDur(h.level);
        clearConcussiveMark(g, src, target);
        const stun_dur = c.effect.levelLerp(h.level, 1.25, 1.75);
        g.hit(.{ .src = src, .dst = target, .amount = procDmg(h.level), .dtype = .magic, .flags = .{ .proc = true } });
        _ = c.effect.applyCc(g, src, target, .stun, stun_dur, 0);
    } else {
        d.f[slot] = stack_duration;
        setConcussiveMark(g, src, target, d.u[slot]);
    }
}

pub fn onAbilityCast(_: *Game, _: Entity, h: *comp.Hero, slot: u8) void {
    if (slot == 0 or slot == 3) {
        c.dyn(h).u[3] = slot + 1;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);

    // Emit windup telegraph_rect for Q and R once cast begins.
    if (d.u[3] != 0) {
        const cast_slot = d.u[3] - 1;
        d.u[3] = 0;
        if ((cast_slot == 0 or cast_slot == 3) and h.cast.slot == cast_slot and h.cast.t > 0) {
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            const ab = def.abilities[cast_slot];
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = ab.range,
                .width = ab.radius,
                .dir = dir.angle(),
                .to = pos.add(dir.mul(ab.range)),
                .team = my_team,
                .color = style.vfx_pal.ice,
            });
        }
    }

    // Emit W landing impact burst when leap finishes.
    if (d.u[4] == 1) {
        const dash_done = if (g.w.get(e, .mover)) |m| (m.dash_t <= 0 or m.dash_slot != 1) else true;
        if (dash_done) {
            d.u[4] = 0;
            const pos = c.posOf(g, e);
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = def.abilities[1].radius, .a = &def.abilities[1], .src = e } });
        }
    }

    // Tick Concussive Blows mark/immunity timers and allow allied hero basic attacks to add stacks.
    for (0..max_mark_slots) |i| {
        if (d.u[i] == 0) continue;
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            if (!d.ent[i].isNone()) clearConcussiveMark(g, e, d.ent[i]);
            d.u[i] = 0;
            d.f[i] = 0;
            d.ent[i] = .none;
            d.f[8 + i] = -100;
            continue;
        }
        if (d.u[i] >= 1 and d.u[i] < 4) {
            if (g.w.get(d.ent[i], .health)) |thp| {
                const src = thp.last_src;
                if (!src.isNone() and !src.eql(e) and thp.last_hit > d.f[8 + i] and g.time - thp.last_hit <= c.dt * 1.5) {
                    if (g.w.get(src, .unit)) |su| if (su.team == my_team and su.kind == .hero) {
                        if (g.w.get(src, .attack)) |sat| if (sat.anim > 0.5) {
                            d.f[8 + i] = thp.last_hit;
                            applyConcussiveStack(g, e, h, d.ent[i]);
                        };
                    };
                }
            }
        }
    }

    // Track Q bolt position for collision disambiguation.
    if (!d.ent[3].isNone()) {
        if (g.w.get(d.ent[3], .pos)) |ppos| {
            d.pt[0] = ppos.p;
        } else {
            d.ent[3] = .none;
        }
    }

    // Tick Unbreakable shield duration and emit intercept burst when blocking a projectile.
    if (d.f[4] > 0) {
        d.f[4] = @max(0.0, d.f[4] - c.dt);
        for (g.fields.list) |f| {
            if (f.kind != .intercept_first_proj or f.left <= 0 or !f.owner.eql(e) or f.slot != 2) continue;
            if (f.intercepted > d.u[5]) {
                d.u[5] = @intCast(@min(f.intercepted, 255));
                const mid = f.p.lerp(f.p2, 0.5);
                g.emit(.{ .area = .{ .p = mid, .dir = d.f[5], .radius = f.half_width, .a = &def.abilities[2], .src = e } });
            }
            break;
        }
    } else {
        d.u[5] = 0;
    }

    // Apply slowing aura from Braum's Glacial Fissure ground zones.
    d.f[3] += c.dt;
    if (d.f[3] >= 0.25) {
        d.f[3] -= 0.25;
        const slow_amt = if (h.rank[3] > 0) r_slow[c.rankIdx(h.rank[3], 3)] else 0.40;
        for (g.fields.list) |f| {
            if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (u.kind.structure() or !g.targetable(r.e, f.team)) continue;
                if (c.kits.realmIsolated(g, e, r.e)) continue;
                const rp = r.get(.pos).p;
                const hit_zone = if (f.shape == .segment)
                    Vec2.segDist(rp, f.p, f.p2) <= f.half_width + u.radius
                else
                    rp.dist(f.p) <= f.radius + u.radius;
                if (hit_zone) {
                    _ = c.effect.applyCc(g, e, r.e, .slow, 0.35, slow_amt);
                }
            }
        }
    }
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[4] > 0;
}

pub fn canCastDuringDash(_: *const comp.Hero, slot: u8) bool {
    return slot == 2;
}

pub fn modifyBasicAttack(_: *Game, _: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (findMarkSlot(d, target)) |i| {
        if (d.u[i] == 255 and d.f[i] > 0) {
            return .{ .magic_bonus = procDmg(h.level) * 0.40 };
        }
    }
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    applyConcussiveStack(g, e, h, target);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    const d = c.dyn(h);
    if (!d.ent[3].isNone()) {
        const q_pos = if (g.w.get(d.ent[3], .pos)) |p| p.p else d.pt[0];
        if (d.f[7] != g.time and c.posOf(g, dst).dist(q_pos) <= 150) {
            _ = c.effect.applyCc(g, src, dst, .slow, 2.0, 0.70);
            applyConcussiveStack(g, src, h, dst);
            d.ent[3] = .none;
        }
    }
}

pub fn damageMult(_: *const Game, _: Entity, h: *const comp.Hero, dtype: data.DamageType) f32 {
    const d = c.dynConst(h);
    if (d.f[4] > 0 and dtype != .true_damage) {
        return 1.0 - d.f[6];
    }
    return 1.0;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => { // Q: Winter's Bite
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const base = if (ctx.dmg > 0) ctx.dmg else q_base[idx];
            const total_dmg = base + ctx.stats.hp * 0.025;
            const range = if (a.range > 0) a.range else 1050;
            const speed = if (a.speed > 0) a.speed else 1700;
            const width = if (a.radius > 0) a.radius else 60;
            d.ent[3] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, total_dmg, speed, range, width, false);
            d.pt[0] = my_pos;
        },
        1 => { // W: Stand Behind Me
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const range = if (a.range > 0) a.range else 650;
            var ally = c.nearestAlly(ctx.g, ctx.e, my_team, ctx.cursor, range, true);
            if (ally.isNone() or c.posOf(ctx.g, ally).dist(my_pos) > range + 65) {
                ally = c.nearestAlly(ctx.g, ctx.e, my_team, my_pos, range, true);
            }
            const ally_pos = c.posOf(ctx.g, ally);
            var jumped = false;
            if (!ally.isNone() and !ally.eql(ctx.e)) {
                const enemy = c.nearestEnemy(ctx.g, ctx.e, ally_pos, 1500);
                const dest = if (!enemy.isNone()) blk: {
                    const to_enemy = c.dirTo(ally_pos, c.posOf(ctx.g, enemy));
                    break :blk ally_pos.add(to_enemy.mul(65));
                } else ally_pos;
                jumped = c.effect.dashUnit(ctx.g, ctx.e, .{
                    .cursor = dest,
                    .range = range + 100,
                    .speed = if (a.speed > 0) a.speed else 1600,
                    .slot = 1,
                    .wall_mode = .cross_if_landable,
                    .arc_h = 2.1,
                });
                if (jumped) d.u[4] = 1;
            }
            if (!jumped) {
                const face = if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face else 0;
                ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = face, .radius = a.radius, .a = a, .src = ctx.e } });
            }
            const hd = data.hero(ctx.h.kind);
            const lv_f: f32 = @floatFromInt(ctx.h.level -| 1);
            const bonus_ar = @max(0.0, ctx.stats.armor - (hd.base.armor + hd.per.armor * lv_f));
            const bonus_mr = @max(0.0, ctx.stats.mr - (hd.base.mr + hd.per.mr * lv_f));
            const flat = w_flat[idx];
            addBastionBuff(ctx.g, ctx.e, ctx.e, flat + bonus_ar * 0.36, flat + bonus_mr * 0.36);
            if (!ally.isNone() and !ally.eql(ctx.e)) {
                addBastionBuff(ctx.g, ctx.e, ally, flat + bonus_ar * 0.12, flat + bonus_mr * 0.12);
            }
        },
        2 => { // E: Unbreakable
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const dur = e_dur[idx];
            const dir = c.dirTo(my_pos, ctx.cursor);
            d.f[4] = dur;
            d.f[5] = dir.angle();
            d.f[6] = e_red[idx];
            d.u[5] = 0;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            if (ctx.g.fields.spawnShieldWall(ctx.e, my_team, my_pos, dir.angle(), 160, dur)) |fidx| {
                ctx.g.fields.list[fidx].slot = 2;
            }
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = 0.10, .time = dur, .src = ctx.e });
            }
        },
        3 => { // R: Glacial Fissure
            const idx = c.rankIdx(ctx.spell.rank, 3);
            const dmg = if (ctx.dmg > 0) ctx.dmg else r_base[idx] + ctx.stats.ap * 0.60;
            const range = if (a.range > 0) a.range else 1200;
            const half_w = if (a.radius > 0) a.radius else 115;
            const speed = if (a.speed > 0) a.speed else 2200;
            const dir = c.dirTo(my_pos, ctx.cursor);
            const angle = dir.angle();
            const slam_p = my_pos.add(dir.mul(70.0));
            d.f[7] = ctx.g.time;

            ctx.g.emit(.{ .area = .{ .p = slam_p, .dir = angle, .radius = 200, .a = a, .src = ctx.e } });

            _ = c.projectile.spawnLinear(ctx.g, .{
                .src = ctx.e,
                .team = my_team,
                .start = my_pos.add(dir.mul(40.0)),
                .dir = dir,
                .speed = speed,
                .range = range - 40.0,
                .width = half_w,
                .dmg = dmg,
                .dtype = .magic,
                .pierce = true,
                .blockable = false,
                .reflectable = false,
                .ability = a,
                .color = style.vfx_pal.ice,
                .size = 75,
                .vfx_slot = 3,
            });

            // Spawn persistent slowing Glacial Fissure segment along the path.
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            const seg_end = my_pos.add(dir.mul(range));
            if (ctx.g.fields.spawnGroundZone(ctx.e, my_team, slam_p, half_w, 4.0, 0.25, 0, .magic)) |fidx| {
                const f = &ctx.g.fields.list[fidx];
                f.shape = .segment;
                f.p = slam_p;
                f.p2 = seg_end;
                f.half_width = half_w;
                f.dir = angle;
                f.slot = 3;
            }
        },
        else => {},
    }
}

test "braum kit" {
    if (@hasField(data.HeroKind, "braum")) {
        const g = try c.testDuel(@field(data.HeroKind, "braum"));
        defer g.destroy();

        const braum = g.player;
        const enemy = g.heroes[1][0];
        while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
        g.tick();
        const bpos = c.posOf(g, braum);
        g.teleport(enemy, bpos.add(.{ .x = 120, .y = 0 }));
        const e_hp = g.w.get(enemy, .health).?;
        const init_hp = e_hp.hp;

        // Q emits windup telegraph_rect, slows and applies 1 Concussive Blows stack.
        g.command(braum, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.12);
        var saw_q_telegraph = false;
        var fq_q = g.w.query(&.{ .fx });
        while (fq_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
            saw_q_telegraph = true;
            break;
        };
        try c.std.testing.expect(saw_q_telegraph);
        c.runSim(g, 0.32);
        try c.std.testing.expect(e_hp.hp < init_hp);
        try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));
        try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.stats));

        // 3 more basic attacks reach 4 stacks -> stun + bonus burst, then bonus magic on immunity.
        for (0..3) |_| {
            g.command(braum, .{ .attack = enemy });
            c.runSim(g, 1.15);
        }
        try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.stun));
        const mod = modifyBasicAttack(g, braum, g.w.get(braum, .hero).?, enemy);
        try c.std.testing.expect(mod.magic_bonus > 0);

        // W leaps in parabolic arc and grants armor/MR buff to Braum and ally.
        const ally = g.heroes[0][1];
        g.teleport(ally, bpos.add(.{ .x = 0, .y = 300 }));
        g.command(braum, .{ .cast = .{ .slot = 1, .at = c.posOf(g, ally) } });
        c.runSim(g, 0.10);
        try c.std.testing.expect(g.w.get(braum, .mover).?.dash_arc_h > 1.5);
        try c.std.testing.expect(g.w.get(braum, .buffs).?.has(.stats));
        try c.std.testing.expect(g.w.get(ally, .buffs).?.has(.stats));
        c.runSim(g, 0.35);

        // E raises slot-2 shield wall, grants MS + ghost, and reduces incoming damage.
        g.command(braum, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.10);
        const bh = g.w.get(braum, .hero).?;
        try c.std.testing.expect(ghost(bh));
        try c.std.testing.expect(g.w.get(braum, .buffs).?.has(.ms));
        try c.std.testing.expect(damageMult(g, braum, bh, .physical) < 1.0);
        var has_e_wall = false;
        for (g.fields.list) |f| if (f.kind == .intercept_first_proj and f.owner.eql(braum) and f.slot == 2) {
            has_e_wall = true;
            break;
        };
        try c.std.testing.expect(has_e_wall);

        // R emits windup telegraph_rect, knocks up enemy along wave, and spawns slot-3 segment slow zone.
        g.teleport(enemy, c.posOf(g, braum).add(.{ .x = 300, .y = 0 }));
        g.command(braum, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.20);
        var saw_r_telegraph = false;
        var fq_r = g.w.query(&.{ .fx });
        while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == def.abilities[3].range) {
            saw_r_telegraph = true;
            break;
        };
        try c.std.testing.expect(saw_r_telegraph);
        c.runSim(g, 0.55);
        try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.knockup));
        var has_zone = false;
        for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(braum) and f.slot == 3 and f.shape == .segment) {
            has_zone = true;
            break;
        };
        try c.std.testing.expect(has_zone);
    }
}

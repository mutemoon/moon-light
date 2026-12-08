//! Jinx (金克丝) — The Loose Cannon: Get Excited! takedown haste, Q Pow-Pow/Fishbones toggle, W Zap, E Flame Chompers, R global rocket.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const excited_dur: f32 = 6.0;
const excited_ms_pct: f32 = 1.75;
const excited_as_per_stack: f32 = 0.25;
const powpow_stack_dur: f32 = 2.5;
const fishbones_mana_cost: f32 = 20.0;
const fishbones_splash_radius: f32 = 250.0;
const w_range: f32 = 1500.0;
const w_half_width: f32 = 60.0;
const w_speed: f32 = 3300.0;
const e_trigger_radius: f32 = 115.0;
const e_arm_time: f32 = 0.7;
const e_dur: f32 = 5.0;
const e_root_dur: f32 = 1.5;
const e_spacing: f32 = 130.0;
const e_trap_tag: u8 = 2;
const r_max_range: f32 = 22000.0;
const r_half_width: f32 = 70.0;
const r_splash_radius: f32 = 400.0;
const r_scale_dist: f32 = 1500.0;

pub const def: data.HeroDef = .{
    .name = "金克丝",
    .title = "暴走萝莉",
    .role = "射手",
    .lore = "手持轻机枪与火箭筒的狂躁爆破手，越混乱越狂热。",
    .passive = .{ "罪恶快感", "参与击杀敌方英雄、防御塔或史诗野怪时，在6秒内获得大幅衰减移速与可叠加的攻速加成。" },
    .base = .{
        .hp = 630,
        .mp = 260,
        .hp_regen = 3.75,
        .mp_regen = 6.7,
        .ad = 59,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 325,
        .range = 525,
    },
    .per = .{
        .hp = 105,
        .mp = 45,
        .hp_regen = 0.5,
        .mp_regen = 1.0,
        .ad = 3.15,
        .armor = 4.7,
        .mr = 1.3,
        .attack_speed = 0.02,
    },
    .projectile_speed = 2000,
    .visual_base = .plume,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .eclipse, .bastionbreaker },
    .abilities = .{
        .{
            .name = "枪炮交响曲",
            .desc = "切换轻机枪（叠满3层攻速加成）与火箭筒（每次普攻消耗20法力，增加80至180射程并造成110%AD范围溅射伤害）。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 0.9,
            .mana = 0,
            .range = 525,
        },
        .{
            .name = "震荡电磁波",
            .desc = "发射电磁冲击波，对首个命中的敌人造成物理伤害、显形并强力减速2秒。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 8,
            .cd_per = 1,
            .mana = 40,
            .dmg = 10,
            .dmg_per = 50,
            .ad = 1.40,
            .dtype = .physical,
            .range = 1500,
            .radius = 60,
            .speed = 3300,
            .windup = 0.50,
            .recover = 0.15,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 2.0,
        },
        .{
            .name = "嚼火者手雷",
            .desc = "投掷3枚成排排列的嚼火者陷阱，0.7秒武装后接触敌人造成魔法伤害并禁锢1.5秒。",
            .kind = .special,
            .style = .wall_field,
            .cd = 24,
            .cd_per = 3.5,
            .mana = 90,
            .dmg = 90,
            .dmg_per = 50,
            .ap = 1.0,
            .dtype = .magic,
            .range = 925,
            .radius = 115,
            .recover = 0.15,
            .cc = .root,
            .cc_amt = 1.0,
            .cc_dur = 1.5,
        },
        .{
            .name = "超究极死神飞弹",
            .desc = "发射全图飞弹，伤害随飞行距离最高提升至2倍，命中首名敌方英雄时引爆并附带目标已损失生命值斩杀伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 85,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 75,
            .ad = 0.75,
            .dtype = .physical,
            .range = 20000,
            .radius = 400,
            .speed = 1700,
            .windup = 0.45,
            .recover = 0.15,
        },
    },
};

fn triggerExcited(g: *Game, e: Entity, h: *comp.Hero, hero_takedown: bool) void {
    const d = c.dyn(h);
    d.f[0] = excited_dur;
    if (hero_takedown) {
        d.u[1] = @min(5, d.u[1] +| 1);
    } else if (d.u[1] == 0) {
        d.u[1] = 1;
    }
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .ms, .value = excited_ms_pct, .time = excited_dur, .dur = excited_dur });
    }
}

fn powPowAsBonus(rank: u8, stacks: u8) f32 {
    if (rank == 0 or stacks == 0) return 0;
    const first = 0.15 + 0.125 * @as(f32, @floatFromInt(rank - 1));
    const extra: f32 = @floatFromInt(stacks - 1);
    return first * (1.0 + 0.5 * extra);
}

fn fishbonesRangeBonus(rank: u8) f32 {
    if (rank == 0) return 0;
    return 80.0 + 25.0 * @as(f32, @floatFromInt(rank - 1));
}

fn detonateRocket(g: *Game, e: Entity, center: Vec2, primary: Entity, travel: f32, rank: u8, bonus_ad: f32, dir_ang: f32) void {
    const my_team = c.teamOf(g, e);
    const rf: f32 = @floatFromInt(@max(1, rank) - 1);
    const dist_mult = 1.0 + c.std.math.clamp(travel / r_scale_dist, 0.0, 1.0);
    const base_dmg = (150.0 + 75.0 * rf + 0.75 * bonus_ad) * dist_mult;
    const exec_pct = 0.25 + 0.10 * rf;

    if (!primary.isNone()) {
        if (g.w.get(primary, .health)) |php| {
            const missing = @max(0.0, php.max - php.hp);
            g.hit(.{
                .src = e,
                .dst = primary,
                .amount = base_dmg + missing * exec_pct,
                .dtype = .physical,
                .flags = .{ .ability = true },
                .style = .ult_burst,
            });
        }
    }

    const splash = c.effect.queryCircle(g, e, my_team, center, r_splash_radius, .{ .exclude = primary });
    for (splash.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const hp = g.w.get(dst, .health) orelse continue;
        const missing = @max(0.0, hp.max - hp.hp);
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = (base_dmg + missing * exec_pct) * 0.80,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .style = .ult_burst,
        });
    }

    g.emit(.{ .area = .{ .p = center, .dir = dir_ang, .radius = r_splash_radius, .a = &def.abilities[3], .src = e } });
}

fn stepDeathRocket(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.ent[1].isNone()) return;

    const pr = g.w.get(d.ent[1], .proj) orelse {
        d.ent[1] = .none;
        return;
    };
    const ppos = g.w.get(d.ent[1], .pos) orelse {
        g.w.kill(d.ent[1]);
        d.ent[1] = .none;
        return;
    };

    const my_team = c.teamOf(g, e);
    const from = ppos.prev;
    const to = ppos.p;
    const dir = pr.dir;
    const travel = r_max_range - pr.left;
    if (travel >= 1350.0) pr.speed = 2500.0;

    var first_hero: Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind != .hero or !g.targetable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (Vec2.segDist(tp, from, to) > r_half_width + tu.radius) continue;
        const proj_d = tp.sub(from).dot(dir);
        if (proj_d < best_d) {
            best_d = proj_d;
            first_hero = r.e;
        }
    }

    if (!first_hero.isNone()) {
        const hit_p = c.posOf(g, first_hero);
        const rank: u8 = @intFromFloat(@max(1.0, d.f[5]));
        detonateRocket(g, e, hit_p, first_hero, travel, rank, d.f[6], dir.angle());
        g.w.kill(d.ent[1]);
        d.ent[1] = .none;
        return;
    }

    if (travel >= r_max_range or to.x < -300.0 or to.x > 15100.0 or to.y < -300.0 or to.y > 15100.0) {
        g.w.kill(d.ent[1]);
        d.ent[1] = .none;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.f[0] = 0;
            d.u[1] = 0;
        }
    }

    // Emit W telegraph laser line during windup.
    if (h.cast.slot == 1) {
        if (d.u[3] == 0) {
            d.u[3] = 1;
            const my_pos = c.posOf(g, e);
            const w_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = w_range,
                .width = w_half_width,
                .dir = w_dir.angle(),
                .to = my_pos.add(w_dir.mul(w_range)),
                .team = c.teamOf(g, e),
                .color = data.hero(h.kind).abilities[1].color,
            });
        }
    } else {
        d.u[3] = 0;
    }

    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) {
        d.ent[0] = .none;
    }

    // Emit E detonation area when a tracked chomper trap triggers or expires.
    for (0..3) |k| {
        if (d.u[4 + k] == 0) continue;
        const tp = d.pt[1 + k];
        var still_there = false;
        for (g.fields.list) |f| {
            if (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.tag == e_trap_tag and f.p.dist(tp) < 2.0) {
                still_there = true;
                break;
            }
        }
        if (!still_there) {
            d.u[4 + k] = 0;
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = e_trigger_radius, .a = &def.abilities[2], .src = e } });
        }
    }

    stepDeathRocket(g, e, h);
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[0] > 0 and d.u[1] > 0) {
        s.as_pct += excited_as_per_stack * @as(f32, @floatFromInt(d.u[1]));
    }
    if (h.rank[0] > 0) {
        s.as_pct += powPowAsBonus(h.rank[0], d.stacks.count);
        if (d.u[0] == 1) s.as_pct -= 0.10;
    }
}

pub fn extraRange(h: *const comp.Hero) f32 {
    if (c.dynConst(h).u[0] != 1) return 0;
    return fishbonesRangeBonus(h.rank[0]);
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 0.0,
        1 => 40.0 + 5.0 * @as(f32, @floatFromInt(@max(1, h.rank[1]) - 1)),
        2 => 90.0,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dyn(h);
    if (d.u[0] == 1 and h.rank[0] > 0) {
        if (h.mp >= fishbones_mana_cost) {
            h.mp -= fishbones_mana_cost;
            // Only the first rocket attack retains Pow-Pow stacks after switching.
            d.stacks = .{};
            d.u[2] = 1;
            const st = g.w.get(e, .stats).?;
            return .{ .bonus = st.ad * 0.10 };
        }
        d.u[0] = 0;
    }
    d.u[2] = 0;
    if (h.rank[0] > 0) _ = d.stacks.add(3, powpow_stack_dur);
    return .{};
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    const d = c.dyn(h);

    // W Zap! rank-scaled slow upgrade and target reveal on bolt impact.
    if (!flags.basic and flags.ability and !flags.proc and !d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .pos)) |wp| {
            if (Vec2.segDist(c.posOf(g, dst), wp.prev, wp.p) <= w_half_width + tu.radius + 10.0) {
                if (d.f[1] > 0.401) {
                    if (g.w.get(dst, .buffs)) |db| {
                        if (db.has(.slow)) _ = c.effect.applyCc(g, src, dst, .slow, 2.0, d.f[1]);
                    }
                }
                if (g.w.get(dst, .unit)) |dst_u| {
                    dst_u.reveal = @max(dst_u.reveal, 2.0);
                    dst_u.stealth = .none;
                }
                d.ent[0] = .none;
            }
        }
    }

    if (!flags.basic or flags.proc) return;
    if (d.u[0] != 1 and d.u[2] != 1) return;
    d.u[2] = 0;

    const st = g.w.get(src, .stats).?;
    var raw_splash = st.ad * 1.10;
    if (flags.crit) raw_splash *= @max(1.0, 1.75 + st.crit_dmg);
    const center = c.posOf(g, dst);
    const my_team = c.teamOf(g, src);
    const nearby = c.effect.queryCircle(g, src, my_team, center, fishbones_splash_radius, .{ .exclude = dst });
    for (nearby.slice()) |other| {
        if (c.kits.realmIsolated(g, src, other)) continue;
        g.hit(.{
            .src = src,
            .dst = other,
            .amount = raw_splash,
            .dtype = .physical,
            .flags = .{ .basic = true, .crit = flags.crit, .proc = true },
            .style = .zone_phys,
        });
    }
    const splash_dir = c.dirTo(c.posOf(g, src), center).angle();
    g.emit(.{ .area = .{ .p = center, .dir = splash_dir, .radius = fishbones_splash_radius, .a = &def.abilities[0], .src = src } });
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim;
    if (victim_kind.structure() or victim_kind == .dragon or victim_kind == .baron) {
        triggerExcited(g, killer, kh, false);
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    triggerExcited(g, killer, h, true);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const rank = @max(1, ctx.spell.rank);

    switch (ctx.slot) {
        0 => {
            d.u[0] = if (d.u[0] == 0) 1 else 0;
            g.emit(.{ .form_swap = .{ .src = e, .form = d.u[0] } });
        },
        1 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const u = g.w.get(e, .unit).?;
            d.f[1] = 0.40 + 0.10 * @as(f32, @floatFromInt(rank - 1));
            d.ent[0] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = my_team,
                .start = pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = w_speed,
                .range = w_range,
                .width = w_half_width,
                .dmg = ctx.dmg,
                .dtype = .physical,
                .pierce = false,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 44,
            });
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const dist = @min(pos.dist(ctx.cursor), ctx.spell.def.range);
            const center = g.nav.snap(pos.add(dir.mul(dist)));
            const perp = Vec2.init(-dir.y, dir.x);
            const offsets = [3]f32{ -e_spacing, 0, e_spacing };
            for (offsets, 0..) |off, k| {
                const spot = g.nav.snap(center.add(perp.mul(off)));
                _ = g.fields.spawnTrap(e, my_team, spot, e_trigger_radius, e_arm_time, e_dur, ctx.dmg, .magic, .root, e_root_dur, 1.0, e_trap_tag);
                d.pt[1 + k] = spot;
                d.u[4 + k] = 1;
                g.fx(spot, .{
                    .kind = .telegraph_ring,
                    .dur = e_arm_time,
                    .radius = e_trigger_radius,
                    .team = my_team,
                    .color = ctx.spell.def.color,
                });
            }
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const u = g.w.get(e, .unit).?;
            const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level - 1));
            const bonus_ad = @max(0.0, ctx.stats.ad - base_ad);
            const start_p = pos.add(dir.mul(u.radius));
            d.pt[0] = start_p;
            d.f[5] = @floatFromInt(rank);
            d.f[6] = bonus_ad;
            const proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = my_team,
                .start = start_p,
                .dir = dir,
                .speed = 1700.0,
                .range = r_max_range,
                .width = r_half_width,
                .dmg = 0,
                .dtype = .physical,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 64,
            });
            if (g.w.get(proj, .proj)) |pr| {
                pr.nhits = @intCast(pr.hits.len);
            }
            d.ent[1] = proj;
            g.emit(.{ .shot = .{ .src = e, .p = pos, .dir = dir.angle() } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    const d = c.dynConst(h);
    return switch (slot) {
        0 => blk: {
            const want_rocket = dist > def.base.range + 40 and dist <= def.base.range + fishbonesRangeBonus(h.rank[0]) + 40 and h.mp >= 80;
            const want_minigun = (dist <= def.base.range or h.mp < 40) and d.u[0] == 1;
            if ((want_rocket and d.u[0] == 0) or want_minigun) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
                break :blk true;
            }
            break :blk false;
        },
        1 => if (dist > 250 and dist <= 1400) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.2)) } });
            break :blk true;
        } else false,
        3 => if (dist > st.range + 200 and dist <= 4500 and ehp.hp < ehp.max * 0.4) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.35)) } });
            break :blk true;
        } else false,
        else => c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp),
    };
}

test "jinx Q toggle range, Pow-Pow AS stacks, and Fishbones splash" {
    if (@hasField(data.HeroKind, "jinx")) {
        const kind = @field(data.HeroKind, "jinx");
        const g = try c.testDuel(kind);
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.tick();

        const spot: Vec2 = .{ .x = 6400, .y = 7000 };
        g.teleport(p, spot);
        g.teleport(foe, spot.add(.{ .x = 300, .y = 0 }));

        // Pow-Pow stacks AS on basic attack launch.
        const h = g.w.get(p, .hero).?;
        const as0 = g.w.get(p, .stats).?.as_pct;
        c.combat.launch(g, p, foe);
        g.tick();
        try c.std.testing.expectEqual(@as(u8, 1), h.kit.dyn.stacks.count);
        try c.std.testing.expect(g.w.get(p, .stats).?.as_pct > as0);

        // Toggle to Fishbones increases extraRange and drains 20 mana per shot.
        g.command(p, .{ .cast = .{ .slot = 0, .at = spot } });
        g.tick();
        try c.std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[0]);
        try c.std.testing.expectEqual(@as(f32, 180), extraRange(h));
        const mp_before = h.mp;
        g.events.clearRetainingCapacity();
        c.combat.launch(g, p, foe);
        try c.std.testing.expect(h.mp < mp_before);
        c.runSim(g, 0.3);
        var saw_q_area = false;
        for (g.events.items) |ev| {
            if (ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[0].name)) saw_q_area = true;
        }
        try c.std.testing.expect(saw_q_area);
    }
}

test "jinx W slow reveal, E chompers root, R global execute, and P get excited" {
    if (@hasField(data.HeroKind, "jinx")) {
        const kind = @field(data.HeroKind, "jinx");
        const g = try c.testDuel(kind);
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.tick();

        const spot: Vec2 = .{ .x = 6400, .y = 7000 };
        const foe_pos = spot.add(.{ .x = 450, .y = 0 });
        g.teleport(p, spot);
        g.teleport(foe, foe_pos);

        const foe_hp = g.w.get(foe, .health).?;
        const hp0 = foe_hp.hp;
        g.command(p, .{ .cast = .{ .slot = 1, .at = foe_pos } });
        g.tick();
        var saw_w_telegraph = false;
        var fq = g.w.query(&.{.fx});
        while (fq.next()) |r| {
            if (r.get(.fx).kind == .telegraph_rect) saw_w_telegraph = true;
        }
        try c.std.testing.expect(saw_w_telegraph);

        c.runSim(g, 0.7);
        try c.std.testing.expect(foe_hp.hp < hp0);
        try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
        try c.std.testing.expect(g.w.get(foe, .unit).?.reveal >= 1.5);

        // E traps arm in 0.7s, show telegraph_ring, root for 1.5s, and emit area on snap.
        g.events.clearRetainingCapacity();
        g.command(p, .{ .cast = .{ .slot = 2, .at = foe_pos } });
        c.runSim(g, 1.0);
        try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
        var saw_e_area = false;
        for (g.events.items) |ev| {
            if (ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[2].name)) saw_e_area = true;
        }
        try c.std.testing.expect(saw_e_area);

        // R global rocket deals missing-HP execute damage and emits area on detonation.
        foe_hp.hp = foe_hp.max * 0.4;
        const hp_pre_r = foe_hp.hp;
        g.events.clearRetainingCapacity();
        g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
        c.runSim(g, 0.8);
        try c.std.testing.expect(foe_hp.hp < hp_pre_r);
        var saw_r_area = false;
        for (g.events.items) |ev| {
            if (ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[3].name)) saw_r_area = true;
        }
        try c.std.testing.expect(saw_r_area);

        // Passive Get Excited! grants MS and bonus AS on takedown.
        onHeroTakedown(g, p, foe);
        g.tick();
        try c.std.testing.expect(g.w.get(p, .buffs).?.has(.ms));
        try c.std.testing.expect(g.w.get(p, .hero).?.kit.dyn.u[1] >= 1);
    }
}

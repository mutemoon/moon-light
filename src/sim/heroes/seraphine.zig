//! Seraphine (萨勒芬妮): Stage Presence (Echo + Notes), Q High Note, W Surround Sound, E Beat Drop, R Encore.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const q_range: f32 = 900;
const q_radius: f32 = 260;
const q_speed: f32 = 1300;
const w_radius: f32 = 800;
const w_dur: f32 = 2.5;
const e_range: f32 = 1300;
const e_speed: f32 = 1200;
const e_width: f32 = 70;
const e_cc_dur: f32 = 1.25;
const r_range: f32 = 1300;
const r_speed: f32 = 1600;
const r_width: f32 = 110;
const echo_delay: f32 = 0.25;
const note_dur: f32 = 6.0;
const max_notes: u8 = 20;

const tag_echo_q: u8 = 10;
const tag_echo_w: u8 = 11;
const tag_echo_e: u8 = 12;
const tag_w_heal: u8 = 13;
const tag_r_wave: u8 = 14;
const tag_q_detonate: u8 = 15;

pub const def: c.data.HeroDef = .{
    .name = "萨勒芬妮",
    .title = "星籁歌姬",
    .role = "辅助 · 法师",
    .lore = "以共鸣歌声串联舞台与人群，用双重回响掌控消耗、保护与团战开团。",
    .passive = .{ "舞台存在感", "基础技能叠满 2 层 Echo 后会再次释放；施法为自身与周围友军积攒音符，强化下次普攻射程并附带额外魔法伤害。" },
    .base = .{
        .hp = 570,
        .mp = 450,
        .hp_regen = 5.5,
        .mp_regen = 8.0,
        .ad = 50,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.669,
        .ms = 330,
        .range = 525,
    },
    .per = .{
        .hp = 104,
        .mp = 25,
        .hp_regen = 0.6,
        .mp_regen = 0.95,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1600,
    .abilities = .{
        .{
            .name = "高音",
            .desc = "向目标区域发射音符造成 60/85/110/135/160 (+50% 法强) 魔法伤害，按目标已损生命至多提升 75% 伤害。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 60,
            .dmg_per = 25,
            .ap = 0.50,
            .dtype = .magic,
            .range = q_range,
            .radius = q_radius,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "环绕音效",
            .desc = "为自身提供 20% (+2%/100 法强) 移速与护盾，为周围友军提供 8% (+0.8%/100 法强) 移速与护盾；护盾结束时治疗周围友军。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 22,
            .mana = 70,
            .range = w_radius,
            .radius = w_radius,
            .shield = 60,
            .shield_per = 20,
            .buff_dur = w_dur,
            .windup = 0.20,
            .recover = 0.10,
        },
        .{
            .name = "节拍下降",
            .desc = "发射穿透音波造成 70/100/130/160/190 (+50% 法强) 魔法伤害并减速 99%；对已减速敌人变为禁锢。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 11,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 30,
            .ap = 0.50,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "再来",
            .desc = "发射魅惑冲击波造成 150/200/250 (+40% 法强) 魔法伤害、魅惑 1.25/1.5/1.75 秒并施加递增减速，命中友军获得 4 层音符。",
            .kind = .special,
            .style = .ult_control,
            .cd = 160,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 50,
            .ap = 0.40,
            .dtype = .magic,
            .range = r_range,
            .radius = r_width,
            .speed = r_speed,
            .pierce = true,
            .windup = 0.50,
            .recover = 0.20,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .rabadons, .zhonyas, .void_staff },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 60 + 10 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))),
        1 => 70 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))),
        2 => 60,
        3 => 100,
        else => 0,
    };
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    const notes = @as(f32, @floatFromInt(c.dynConst(h).u[1]));
    return @min(300.0, notes * 25.0);
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[1] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    const notes = c.dynConst(h).u[1];
    if (notes == 0) return .{};
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const per_note = c.effect.levelLerp(h.level, 5.0, 20.0) + 0.04 * st.ap;
    return .{ .magic_bonus = @as(f32, @floatFromInt(notes)) * per_note };
}

pub fn onBasicAttack(g: *Game, e: Entity, _: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[1] == 0) return;
    d.u[1] = 0;
    if (g.w.get(e, .buffs)) |b| b.remove(.empower);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const slot = ctx.slot;
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    const team = c.teamOf(ctx.g, ctx.e);

    if (slot < 3) {
        const d = c.dyn(ctx.h);
        const echo_ready = d.u[0] >= 2;
        if (echo_ready) {
            d.u[0] = 0;
            const tag: u8 = switch (slot) {
                0 => tag_echo_q,
                1 => tag_echo_w,
                else => tag_echo_e,
            };
            if (ctx.g.fields.spawnGroundZone(ctx.e, team, ctx.cursor, 10, echo_delay + 0.10, 0, 0, .magic)) |idx| {
                ctx.g.fields.list[idx].tag = tag;
                ctx.g.fields.list[idx].arm_t = @floatFromInt(rank);
                ctx.g.fields.list[idx].no_vfx = true;
                ctx.g.fields.list[idx].slot = slot;
            }
        } else {
            d.u[0] += 1;
        }
        grantNearbyNotes(ctx.g, ctx.e, ctx.h);
    }

    switch (slot) {
        0 => fireQ(ctx.g, ctx.e, rank, ctx.cursor, ctx.stats),
        1 => fireW(ctx.g, ctx.e, rank, ctx.stats, false),
        2 => fireE(ctx.g, ctx.e, rank, ctx.cursor, ctx.stats),
        3 => fireR(ctx.g, ctx.e, rank, ctx.cursor, ctx.stats),
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = h;
    if (dealt <= 0 or !flags.ability or flags.proc) return;
    const b = g.w.get(dst, .buffs) orelse return;
    if (b.has(.slow)) {
        _ = c.effect.applyCc(g, src, dst, .root, e_cc_dur, 1.0);
    } else {
        _ = c.effect.applyCc(g, src, dst, .slow, e_cc_dur, 0.99);
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] > 0) {
        if (g.w.get(e, .buffs)) |b| {
            if (!b.has(.empower)) d.u[1] = 0;
        }
    }

    // Emit windup telegraphs for E (slot 2) and R (slot 3).
    if (h.cast.slot == 2 or h.cast.slot == 3) {
        const want: u8 = h.cast.slot + 1;
        if (d.u[2] != want) {
            d.u[2] = want;
            const my_pos = c.posOf(g, e);
            const cast_dir = c.dirTo(my_pos, h.cast.at);
            const ab = &def.abilities[h.cast.slot];
            const tel_col = if (h.cast.slot == 2) style.vfx_pal.ice else style.vfx_pal.aqua;
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = ab.range,
                .width = ab.radius,
                .dir = cast_dir.angle(),
                .to = my_pos.add(cast_dir.mul(ab.range)),
                .team = c.teamOf(g, e),
                .color = tel_col,
            });
        }
    } else {
        d.u[2] = 0;
    }

    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};

    // Ramp R's 40% -> 99% slow on charmed targets.
    var eq = g.w.query(&.{ .unit, .buffs });
    while (eq.next()) |r| {
        if (!r.get(.unit).alive) continue;
        const b = r.get(.buffs);
        if (!b.has(.charm) or !b.has(.slow)) continue;
        var charmed_by_me = false;
        var charm_dur: f32 = 1.25;
        for (b.list) |x| {
            if (x.kind == .charm and x.src.eql(e) and x.time > 0) {
                charmed_by_me = true;
                charm_dur = @max(0.5, x.time);
                break;
            }
        }
        if (!charmed_by_me) continue;
        for (&b.list) |*x| {
            if (x.kind == .slow and x.src.eql(e) and x.time > 0) {
                x.value = @min(0.99, x.value + (0.59 / charm_dur) * c.dt);
            }
        }
    }

    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        switch (f.tag) {
            tag_echo_q, tag_echo_w, tag_echo_e => {
                if (f.left <= 0.10) {
                    const rank: u8 = @max(@as(u8, 1), @as(u8, @intFromFloat(f.arm_t)));
                    const target = f.p;
                    const tag = f.tag;
                    f.* = .{};
                    if (g.aliveUnit(e) == null) continue;
                    grantNearbyNotes(g, e, h);
                    const my_p = c.posOf(g, e);
                    const cast_ang = c.dirTo(my_p, target).angle();
                    switch (tag) {
                        tag_echo_q => {
                            g.emit(.{ .cast = .{ .src = e, .slot = 0, .p = my_p, .dir = cast_ang, .a = &def.abilities[0] } });
                            fireQ(g, e, rank, target, st);
                        },
                        tag_echo_w => {
                            g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = my_p, .dir = cast_ang, .a = &def.abilities[1] } });
                            fireW(g, e, rank, st, true);
                        },
                        tag_echo_e => {
                            g.emit(.{ .cast = .{ .src = e, .slot = 2, .p = my_p, .dir = cast_ang, .a = &def.abilities[2] } });
                            fireE(g, e, rank, target, st);
                        },
                        else => {},
                    }
                }
            },
            tag_q_detonate => {
                if (f.left <= 0.10) {
                    const rank: u8 = @max(@as(u8, 1), @as(u8, @intFromFloat(f.arm_t)));
                    const center = f.p;
                    const ang = f.p2.angle();
                    f.* = .{};
                    if (g.aliveUnit(e) == null) continue;
                    detonateQ(g, e, rank, center, ang, st);
                }
            },
            tag_w_heal => {
                if (f.left <= 0.10) {
                    const rank: u8 = @max(@as(u8, 1), @as(u8, @intFromFloat(f.arm_t)));
                    f.* = .{};
                    if (g.aliveUnit(e) == null) continue;
                    resolveWHeal(g, e, rank, st);
                }
            },
            tag_r_wave => {
                stepRWave(g, e, h, f);
            },
            else => {},
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = h;
    _ = st;
    _ = a;
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    const team = c.teamOf(g, e);
    return switch (slot) {
        3 => blk: {
            if (dist <= r_range * 0.85) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.2)) } });
                break :blk true;
            }
            break :blk false;
        },
        2 => blk: {
            if (dist <= e_range * 0.90) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.22)) } });
                break :blk true;
            }
            break :blk false;
        },
        0 => blk: {
            if (dist <= q_range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.18)) } });
                break :blk true;
            }
            break :blk false;
        },
        1 => blk: {
            var injured_ally = my_hp.hp < my_hp.max * 0.85;
            if (!injured_ally) {
                for (g.heroes[team]) |ally| {
                    if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
                    if (c.posOf(g, ally).dist(p) <= w_radius) {
                        if (g.w.get(ally, .health)) |ahp| {
                            if (ahp.hp < ahp.max * 0.85) {
                                injured_ally = true;
                                break;
                            }
                        }
                    }
                }
            }
            if (injured_ally and dist <= q_range + 200) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                break :blk true;
            }
            break :blk false;
        },
        else => false,
    };
}

fn clampTarget(origin: Vec2, cursor: Vec2, max_range: f32) Vec2 {
    const d = cursor.sub(origin);
    const l = d.len();
    if (l <= max_range or l < 1e-4) return cursor;
    return origin.add(d.mul(max_range / l));
}

fn grantNearbyNotes(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    var gained: u8 = 1;
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(p) <= w_radius) gained +|= 1;
    }
    const d = c.dyn(h);
    d.u[1] = @min(max_notes, d.u[1] +| gained);
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .empower, .value = 1, .time = note_dur, .src = e });
    }
}

fn fireQ(g: *Game, e: Entity, rank: u8, cursor: Vec2, _: c.data.Stats) void {
    const p = c.posOf(g, e);
    const center = clampTarget(p, cursor, q_range);
    const team = c.teamOf(g, e);
    const dir = c.dirTo(p, center);
    const dist = @max(10.0, p.dist(center));
    const flight_t = @max(0.18, dist / q_speed);
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = team,
        .start = p,
        .dir = dir,
        .speed = dist / flight_t,
        .range = dist,
        .width = 24,
        .dmg = 0,
        .no_collide = true,
        .blockable = false,
        .reflectable = false,
        .arc_h = 1.35,
        .ability = &def.abilities[0],
        .vfx_slot = 0,
        .color = style.vfx_pal.ice,
    });
    g.fx(center, .{
        .kind = .telegraph_ring,
        .dur = flight_t,
        .radius = q_radius,
        .inner = 0,
        .team = team,
        .color = style.vfx_pal.ice,
    });
    if (g.fields.spawnGroundZone(e, team, center, q_radius, flight_t + 0.10, 0, 0, .magic)) |idx| {
        const f = &g.fields.list[idx];
        f.tag = tag_q_detonate;
        f.slot = 0;
        f.no_vfx = true;
        f.arm_t = @floatFromInt(rank);
        f.p2 = dir;
    }
}

fn detonateQ(g: *Game, e: Entity, rank: u8, center: Vec2, dir_angle: f32, st: c.data.Stats) void {
    const team = c.teamOf(g, e);
    const base_dmg = 60.0 + 25.0 * @as(f32, @floatFromInt(rank - 1)) + 0.50 * st.ap;
    const targets = c.effect.queryCircle(g, e, team, center, q_radius, .{});
    for (targets.slice()) |dst| {
        var mult: f32 = 1.0;
        if (g.w.get(dst, .health)) |hp| {
            const missing_frac = @max(0.0, hp.max - hp.hp) / @max(1.0, hp.max);
            mult = 1.0 + 0.75 * std.math.clamp(missing_frac / 0.75, 0.0, 1.0);
        }
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = base_dmg * mult,
            .dtype = .magic,
            .flags = .{ .ability = true, .proc = true },
            .style = .zone_magic,
        });
    }
    g.emit(.{ .area = .{ .p = center, .dir = dir_angle, .radius = q_radius, .a = &def.abilities[0], .src = e } });
}

fn shieldUnitWithSrc(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .dur = dur, .src = src });
    if (g.w.get(dst, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn fireW(g: *Game, e: Entity, rank: u8, st: c.data.Stats, echo_cast: bool) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const shield_val = 60.0 + 20.0 * @as(f32, @floatFromInt(rank - 1)) + 0.20 * st.ap;
    const self_ms = 0.20 + 0.02 * (st.ap / 100.0);
    const ally_ms = 0.08 + 0.008 * (st.ap / 100.0);

    shieldUnitWithSrc(g, e, e, shield_val, w_dur);
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .ms, .value = self_ms, .time = w_dur, .src = e });
    }
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(p) <= w_radius) {
            shieldUnitWithSrc(g, e, ally, shield_val, w_dur);
            if (g.w.get(ally, .buffs)) |ab| {
                ab.add(.{ .kind = .ms, .value = ally_ms, .time = w_dur, .src = e });
            }
        }
    }

    if (g.fields.spawnGroundZone(e, team, p, w_radius, w_dur + 0.10, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = tag_w_heal;
        g.fields.list[idx].arm_t = @floatFromInt(rank);
        g.fields.list[idx].slot = 1;
        g.fields.list[idx].no_vfx = true;
    }
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = w_radius, .a = &def.abilities[1], .src = e, .variant = if (echo_cast) 1 else 0 } });
}

fn resolveWHeal(g: *Game, e: Entity, rank: u8, st: c.data.Stats) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const base_heal = 35.0 + 10.0 * @as(f32, @floatFromInt(rank - 1)) + 0.15 * st.ap;
    for (g.heroes[team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(p) > w_radius) continue;
        const hp = g.w.get(ally, .health) orelse continue;
        const missing = @max(0.0, hp.max - hp.hp);
        _ = c.effect.healUnit(g, e, ally, base_heal + missing * 0.06);
        g.emit(.{ .area = .{ .p = ap, .dir = 0, .radius = 120, .a = &def.abilities[1], .src = e, .variant = 2 } });
        if (!ally.eql(e)) {
            if (g.fields.spawnTether(e, ally, team, p, 0, 0.42, 0, .magic)) |tidx| {
                g.fields.list[tidx].slot = 1;
                g.fields.list[tidx].resolve_pull = false;
            }
        }
    }
}

fn fireE(g: *Game, e: Entity, rank: u8, cursor: Vec2, st: c.data.Stats) void {
    const p = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const dir = c.dirTo(p, cursor);
    const dmg = 70.0 + 30.0 * @as(f32, @floatFromInt(rank - 1)) + 0.50 * st.ap;
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = p.add(dir.mul(u.radius)),
        .dir = dir,
        .speed = e_speed,
        .range = e_range,
        .width = e_width,
        .dmg = dmg,
        .dtype = .magic,
        .pierce = true,
        .ability = &def.abilities[2],
        .vfx_slot = 2,
        .color = style.vfx_pal.ice,
    });
}

fn fireR(g: *Game, e: Entity, rank: u8, cursor: Vec2, st: c.data.Stats) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const dir = c.dirTo(p, cursor);
    const dmg = 150.0 + 50.0 * @as(f32, @floatFromInt(rank - 1)) + 0.40 * st.ap;
    const charm_dur = 1.25 + 0.25 * @as(f32, @floatFromInt(rank - 1));
    const wave_dur = r_range / r_speed + 0.25;

    const proj_ent = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = team,
        .start = p,
        .dir = dir,
        .speed = r_speed,
        .range = r_range,
        .width = r_width,
        .dmg = 0,
        .pierce = true,
        .no_collide = true,
        .blockable = false,
        .reflectable = false,
        .ability = &def.abilities[3],
        .vfx_slot = 3,
        .color = style.vfx_pal.rose,
    });

    if (g.fields.spawnGroundZone(e, team, p, r_width, wave_dur, 0, dmg, .magic)) |idx| {
        const f = &g.fields.list[idx];
        f.tag = tag_r_wave;
        f.slot = 3;
        f.no_vfx = true;
        f.anchor_ent = proj_ent;
        f.p2 = dir;
        f.offset = .{ .x = r_range, .y = r_range * 3.0 };
        f.arm_t = -80.0;
        f.cc_dur = charm_dur;
    }
}

fn stepRWave(g: *Game, e: Entity, h: *c.comp.Hero, f: *c.field.Field) void {
    if (g.aliveUnit(e) == null) {
        f.* = .{};
        return;
    }
    const max_d = f.offset.x;
    const prev_d = f.arm_t;
    const next_d = @min(max_d, @max(0.0, prev_d) + r_speed * c.dt);
    const dir = f.p2;
    const perp = Vec2.init(-dir.y, dir.x);
    const team = f.team;
    var extended = false;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure() or c.kits.realmIsolated(g, e, r.e)) continue;
        const up = r.get(.pos).p;
        const rel = up.sub(f.p);
        const along = rel.dot(dir);
        if (along < prev_d or along >= next_d) continue;
        if (@abs(rel.dot(perp)) > f.radius + u.radius) continue;

        if (u.team == team) {
            if (u.kind == .hero and !r.e.eql(e)) {
                const d = c.dyn(h);
                d.u[1] = @min(max_notes, d.u[1] +| 4);
                if (g.w.get(e, .buffs)) |sb| sb.add(.{ .kind = .empower, .value = 1, .time = note_dur, .src = e });
                g.emit(.{ .area = .{ .p = up, .dir = dir.angle(), .radius = 120, .a = &def.abilities[3], .src = e, .variant = 2 } });
                extended = true;
            }
            continue;
        }
        if (!g.targetable(r.e, team)) continue;
        if (g.w.get(r.e, .buffs)) |b| {
            var already_charmed = false;
            for (b.list) |x| {
                if (x.kind == .charm and x.src.eql(e) and x.time > 0) {
                    already_charmed = true;
                    break;
                }
            }
            if (already_charmed) continue;
        }
        g.hit(.{
            .src = e,
            .dst = r.e,
            .amount = f.dmg,
            .dtype = .magic,
            .flags = .{ .ability = true, .proc = true },
            .style = .ult_control,
        });
        _ = c.effect.applyCc(g, e, r.e, .charm, f.cc_dur, 1.0);
        _ = c.effect.applyCc(g, e, r.e, .slow, f.cc_dur, 0.40);
        g.emit(.{ .area = .{ .p = up, .dir = dir.angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 1 } });
        if (u.kind == .hero) extended = true;
    }

    if (extended) {
        const new_max = @min(f.offset.y, @max(f.offset.x, next_d + r_range));
        if (new_max > f.offset.x) {
            f.offset.x = new_max;
            const rem = new_max - next_d;
            f.left = @max(f.left, rem / r_speed + 0.25);
            if (!f.anchor_ent.isNone()) {
                if (g.w.get(f.anchor_ent, .proj)) |pr| {
                    pr.left = @max(pr.left, rem);
                }
            }
        }
    }

    f.arm_t = next_d;
    if (next_d >= f.offset.x) f.* = .{};
}

test "seraphine Q missing-hp amp and Echo double cast" {
    const g = try c.testDuel(.seraphine);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = 9999;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const full_before = fhp.hp;
    // Cast Q (Echo 0 -> 1); emits telegraph_ring during flight before detonation
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.35);
    var saw_q_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == q_radius) {
        saw_q_ring = true;
    };
    try std.testing.expect(saw_q_ring);
    c.runSim(g, 0.50);
    const dmg_full = full_before - fhp.hp;
    try std.testing.expect(dmg_full > 50);

    // Lower foe HP to ~20% for max missing-HP amplification
    fhp.hp = fhp.max * 0.20;
    h.cd[0] = 0;
    const low_before = fhp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.85);
    const dmg_low = low_before - fhp.hp;
    try std.testing.expect(dmg_low > dmg_full * 1.4);
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(h).u[0]);

    // 3rd cast triggers Echo double cast
    fhp.hp = fhp.max;
    h.cd[0] = 0;
    const echo_before = fhp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 1.15);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[0]);
    try std.testing.expect(echo_before - fhp.hp > dmg_full * 1.8);
}

test "seraphine E slows then Echo E roots, W shields and heals, R charms and grants notes" {
    const g = try c.testDuel(.seraphine);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = 9999;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    const ally = g.heroes[0][1];
    g.teleport(ally, .{ .x = 6550, .y = 7000 });
    g.tick();

    // Prime Echo to 2 stacks with Q + W
    const my_hp = g.w.get(g.player, .health).?;
    my_hp.hp = my_hp.max * 0.6;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.8);
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expect(my_hp.shield > 0);
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(h).u[0]);

    // Echo E emits telegraph_rect during windup, slows on first wave and roots on second wave
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.12);
    var saw_e_rect = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == e_range) {
        saw_e_rect = true;
    };
    try std.testing.expect(saw_e_rect);
    c.runSim(g, 1.1);
    const fb = g.w.get(foe, .buffs).?;
    try std.testing.expect(fb.has(.root));

    // Wait for W shield end heal
    const hp_before_heal = my_hp.hp;
    c.runSim(g, 2.0);
    try std.testing.expect(my_hp.hp > hp_before_heal);
    try std.testing.expect(h.healing_done > 40);

    // Cast R through ally and foe: emits telegraph_rect during windup, extends, charms & grants notes
    c.dyn(h).u[1] = 0;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.15);
    var saw_r_rect = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == r_range) {
        saw_r_rect = true;
    };
    try std.testing.expect(saw_r_rect);
    c.runSim(g, 1.15);
    try std.testing.expect(c.dynConst(h).u[1] >= 4);
    try std.testing.expect(fb.has(.charm));
}

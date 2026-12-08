//! Heimerdinger (The Revered Inventor) — Turret engineer with 3-charge turrets, converging rockets, storm grenade, and UPGRADE!!! ultimates.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_range: f32 = 450;
const passive_ms_bonus: f32 = 0.20;
const q_range: f32 = 350;
const rq_range: f32 = 450;
const turret_tag: u8 = 1;
const apex_tag: u8 = 2;
const turret_range: f32 = 525;
const apex_range: f32 = 650;
const turret_beam_windup: f32 = 0.45;
const turret_beam_range: f32 = 750;
const w_range: f32 = 1150;
const w_speed: f32 = 1800;
const w_width: f32 = 32;
const w_spread: f32 = 68;
const e_range: f32 = 925;
const e_speed: f32 = 1200;
const e_arc_h: f32 = 2.4;
const e_outer_r: f32 = 250;
const e_inner_r: f32 = 125;
const re_outer_r: f32 = 350;
const re_inner_r: f32 = 175;
const re_bounce_dist: f32 = 240;
const re_bounce_dur: f32 = 0.36;
const re_bounce_arc_h: f32 = 1.45;
const r_window_dur: f32 = 6.0;
const rw_wave_gap: f32 = 0.14;

pub const def: data.HeroDef = .{
    .name = "Heimerdinger",
    .title = "The Revered Inventor",
    .role = "Mage",
    .lore = "A brilliant yordle inventor who controls zones with automated hextech turrets and rocket barrages.",
    .passive = .{ "Hextech Affinity", "Gains 20% movement speed near allied towers or his own turrets." },
    .base = .{
        .hp = 558,
        .mp = 385,
        .hp_regen = 7.0,
        .mp_regen = 8.0,
        .ad = 56,
        .armor = 19,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 340,
        .range = 550,
    },
    .per = .{
        .hp = 101,
        .mp = 55,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 2.7,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.0136,
    },
    .projectile_speed = 1400,
    .visual_base = .cord,
    .abilities = .{
        .{
            .name = "H-28G Evolution Turret",
            .desc = "Deploys an automated turret (3 charges, max 3 turrets) firing bolts and piercing charge beams.",
            .kind = .special,
            .style = .summon_cast,
            .cd = 1.0,
            .mana = 20,
            .dmg = 7,
            .ap = 0.35,
            .dtype = .magic,
            .range = q_range,
            .radius = 35,
            .windup = 0.20,
            .recover = 0.10,
        },
        .{
            .name = "Hextech Micro-Rockets",
            .desc = "Fires 5 converging rockets; targets hit by multiple rockets take reduced damage after the first.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 11,
            .cd_per = 1,
            .mana = 50,
            .dmg = 50,
            .dmg_per = 25,
            .ap = 0.55,
            .dtype = .magic,
            .range = w_range,
            .radius = w_width,
            .speed = w_speed,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "CH-2 Electron Storm Grenade",
            .desc = "Lobs a grenade that stuns enemies at the center for 1.5s, slows the outer ring by 35%, and charges turrets.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 11,
            .mana = 85,
            .dmg = 60,
            .dmg_per = 40,
            .ap = 0.60,
            .dtype = .magic,
            .range = e_range,
            .radius = e_outer_r,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "UPGRADE!!!",
            .desc = "Empowers the next basic ability within 6s: Apex Giant Turret, 4 Rocket Waves, or Triple-Bouncing Grenade.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .cd_per = 15,
            .mana = 100,
            .dmg = 100,
            .dmg_per = 100,
            .ap = 0.60,
            .dtype = .magic,
            .range = e_range,
            .windup = 0.0,
            .recover = 0.0,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .zhonyas, .void_staff, .riftmaker },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot < 3 and c.dynConst(h).recast.active()) return 0;
    const cost: f32 = switch (slot) {
        0 => 20.0,
        1 => 50.0 + 10.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)),
        2 => 85.0,
        3 => 100.0,
        else => 0,
    };
    return cost;
}

fn ensureQCharges(h: *comp.Hero) void {
    const dyn = c.dyn(h);
    if (dyn.u[5] == 0 and h.rank[0] > 0) {
        dyn.u[5] = 1;
        c.spellbook.initCharges(h, 0, 3, 20.0, 3);
    }
}

fn registerTurret(g: *Game, h: *comp.Hero, turret: Entity) void {
    const dyn = c.dyn(h);
    for (0..4) |i| {
        if (dyn.ent[i].isNone() or g.aliveUnit(dyn.ent[i]) == null) {
            dyn.ent[i] = turret;
            dyn.f[i] = 100.0;
            return;
        }
    }
    dyn.ent[0] = turret;
    dyn.f[0] = 100.0;
}

fn chargeAllTurrets(g: *Game, h: *comp.Hero, amount: f32) void {
    const dyn = c.dyn(h);
    for (0..4) |i| {
        if (!dyn.ent[i].isNone() and g.aliveUnit(dyn.ent[i]) != null and dyn.f[i] < 100.0) {
            dyn.f[i] = @min(100.0, dyn.f[i] + amount);
        }
    }
}

fn resetWTargets(dyn: *c.kits.DynState) void {
    dyn.f[10] = 0;
    dyn.f[11] = 0;
}

fn markWTargetSlot(slot: *f32, code: u32) enum { hit, added, full } {
    const cur: u32 = @intFromFloat(@max(0.0, slot.*));
    const lo = cur % 2048;
    const hi = cur / 2048;
    if (lo == code or hi == code) return .hit;
    if (lo == 0) {
        slot.* = @floatFromInt(hi * 2048 + code);
        return .added;
    }
    if (hi == 0) {
        slot.* = @floatFromInt(code * 2048 + lo);
        return .added;
    }
    return .full;
}

fn markWTarget(dyn: *c.kits.DynState, dst: Entity) bool {
    const code: u32 = @as(u32, dst.index) + 1;
    if (code >= 2048) return false;
    switch (markWTargetSlot(&dyn.f[10], code)) {
        .hit => return false,
        .added => return true,
        .full => {},
    }
    return switch (markWTargetSlot(&dyn.f[11], code)) {
        .hit => false,
        .added => true,
        .full => true,
    };
}

fn packBeamAngle(dyn: *c.kits.DynState, idx: usize, ang: f32) void {
    const tau = c.std.math.tau;
    const norm_a = @mod(ang, tau);
    const q: u32 = @min(@as(u32, 2047), @as(u32, @intFromFloat(@round(norm_a / tau * 2048.0))) % 2048);
    const slot = if (idx < 2) &dyn.pt[3].x else &dyn.pt[3].y;
    const cur: u32 = @intFromFloat(@max(0.0, slot.*));
    const lo = cur % 2048;
    const hi = cur / 2048;
    slot.* = @floatFromInt(if (idx % 2 == 0) (hi * 2048 + q) else (q * 2048 + lo));
}

fn readBeamAngle(dyn: *const c.kits.DynState, idx: usize) f32 {
    const tau = c.std.math.tau;
    const cur: u32 = @intFromFloat(@max(0.0, if (idx < 2) dyn.pt[3].x else dyn.pt[3].y));
    const q = if (idx % 2 == 0) (cur % 2048) else (cur / 2048);
    return @as(f32, @floatFromInt(q)) / 2048.0 * tau;
}

fn spawnRocketWave(g: *Game, e: Entity, h: *const comp.Hero, cursor: Vec2, sub_dmg: f32, a: *const data.Ability, vfx_variant: u8) void {
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const to = cursor.sub(pos);
    const aim_dist = c.std.math.clamp(to.len(), 200.0, w_range);
    const fwd = c.dirTo(pos, cursor);
    const perp = Vec2.init(-fwd.y, fwd.x);
    const converge_pt = pos.add(fwd.mul(aim_dist));
    const col = if (vfx_variant == 1) style.vfx_pal.ice else data.hero(h.kind).color;

    g.emit(.{ .area = .{ .p = pos.add(fwd.mul(u.radius)), .dir = fwd.angle(), .radius = 120, .a = a, .src = e, .variant = vfx_variant } });
    for (0..5) |i| {
        const offset: f32 = @as(f32, @floatFromInt(i)) - 2.0;
        const arc_fwd: f32 = 24.0 + (1.0 - @abs(offset)) * 18.0;
        const start = pos.add(fwd.mul(arc_fwd)).add(perp.mul(offset * w_spread));
        const dir = c.dirTo(start, converge_pt);
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = u.team,
            .start = start,
            .dir = dir,
            .speed = w_speed,
            .range = w_range,
            .width = w_width,
            .dmg = sub_dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .ability = a,
            .vfx_variant = vfx_variant,
            .color = col,
            .size = 24,
        });
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const dyn = c.dyn(h);

    if (ctx.slot == 3) {
        dyn.recast.arm(0, r_window_dur, 2);
        dyn.u[6] = 1;
        return;
    }

    const upgraded = dyn.recast.active();
    if (upgraded) {
        dyn.recast.reset();
        dyn.u[6] = 0;
        h.cd[ctx.slot] = 0;
    }

    switch (ctx.slot) {
        0 => {
            if (dyn.u[5] == 0) {
                dyn.u[5] = 1;
                c.spellbook.initCharges(h, 0, 3, 20.0, if (upgraded) 3 else 2);
            } else if (upgraded and h.spell.charges[0].max > 1 and h.spell.charges[0].charges < h.spell.charges[0].max) {
                h.spell.charges[0].charges += 1;
            }
            const to = ctx.cursor.sub(pos);
            if (upgraded) {
                const spawn_p = pos.add(to.norm().mul(@min(to.len(), rq_range)));
                c.summon.killOldest(g, e, apex_tag, 0);
                const r_rank = @max(@as(u8, 1), h.rank[3]);
                const rf: f32 = @floatFromInt(r_rank - 1);
                const hp = 725.0 + 150.0 * rf + 0.50 * ctx.stats.ap;
                const ad = 80.0 + 20.0 * rf + 0.35 * ctx.stats.ap;
                const t = c.summon.spawn(g, .{
                    .owner = e,
                    .team = u.team,
                    .kind = .turret,
                    .p = spawn_p,
                    .hp = hp,
                    .ad = ad,
                    .armor = 30,
                    .mr = 30,
                    .ms = 0,
                    .range = apex_range,
                    .attack_speed = 1.4,
                    .proj_speed = 1500,
                    .radius = 50,
                    .ttl = 8.0,
                    .tag = apex_tag,
                    .attack_vfx_slot = 0,
                    .attack_vfx_variant = 3,
                    .attack_hit_style = .ult_burst,
                    .attack_explode = 150,
                    .attack_dtype = .magic,
                });
                registerTurret(g, h, t);
                g.emit(.{ .area = .{ .p = spawn_p, .dir = c.dirTo(pos, spawn_p).angle(), .radius = 120, .a = ctx.spell.def, .src = e, .variant = 4 } });
            } else {
                const spawn_p = pos.add(to.norm().mul(@min(to.len(), q_range)));
                c.summon.killOldest(g, e, turret_tag, 2);
                const hp = 150.0 + 18.0 * @as(f32, @floatFromInt(h.level)) + 0.25 * ctx.stats.ap;
                const ad = c.effect.levelLerp(h.level, 7.0, 23.0) + 0.35 * ctx.stats.ap;
                const t = c.summon.spawn(g, .{
                    .owner = e,
                    .team = u.team,
                    .kind = .turret,
                    .p = spawn_p,
                    .hp = hp,
                    .ad = ad,
                    .armor = 20,
                    .mr = 20,
                    .ms = 0,
                    .range = turret_range,
                    .attack_speed = 1.25,
                    .proj_speed = 1400,
                    .radius = 35,
                    .ttl = 120.0,
                    .tag = turret_tag,
                    .attack_vfx_slot = 0,
                    .attack_vfx_variant = 2,
                    .attack_hit_style = .ult_burst,
                    .attack_dtype = .magic,
                });
                registerTurret(g, h, t);
                g.emit(.{ .area = .{ .p = spawn_p, .dir = c.dirTo(pos, spawn_p).angle(), .radius = 75, .a = ctx.spell.def, .src = e, .variant = 2 } });
            }
        },
        1 => {
            resetWTargets(dyn);
            if (upgraded) {
                const r_rank = @max(@as(u8, 1), h.rank[3]);
                const rf: f32 = @floatFromInt(r_rank - 1);
                const first_dmg = 135.0 + 45.0 * rf + 0.45 * ctx.stats.ap;
                const sub_dmg = 27.0 + 9.0 * rf + 0.09 * ctx.stats.ap;
                dyn.f[5] = 0.90;
                dyn.f[6] = first_dmg - sub_dmg;
                dyn.u[0] = r_rank;
                dyn.u[1] = 3;
                dyn.f[7] = rw_wave_gap;
                dyn.pt[2] = ctx.cursor;
                spawnRocketWave(g, e, h, ctx.cursor, sub_dmg, ctx.spell.def, 1);
            } else {
                const wf: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
                const sub_dmg = 10.0 + 5.0 * wf + 0.12 * ctx.stats.ap;
                dyn.f[5] = 0.80;
                dyn.f[6] = @max(0.0, ctx.dmg - sub_dmg);
                dyn.u[1] = 0;
                spawnRocketWave(g, e, h, ctx.cursor, sub_dmg, ctx.spell.def, 0);
            }
        },
        2 => {
            const to = ctx.cursor.sub(pos);
            const dist = @min(to.len(), e_range);
            const at = pos.add(to.norm().mul(dist));
            const flight_t = @max(c.dt, dist / e_speed);
            const dir = c.dirTo(pos, ctx.cursor);
            dyn.pt[0] = at;
            dyn.pt[1] = dir;
            dyn.f[8] = flight_t;
            if (upgraded) {
                const r_rank = @max(@as(u8, 1), h.rank[3]);
                dyn.f[9] = 100.0 + 100.0 * @as(f32, @floatFromInt(r_rank - 1)) + 0.60 * ctx.stats.ap;
                dyn.u[2] = 3;
                dyn.u[3] = 1;
                g.fx(at, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = re_outer_r, .inner = re_inner_r, .team = u.team, .color = style.vfx_pal.ice });
            } else {
                dyn.f[9] = ctx.dmg;
                dyn.u[2] = 1;
                dyn.u[3] = 0;
                g.fx(at, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = e_outer_r, .inner = e_inner_r, .team = u.team, .color = style.vfx_pal.ice });
            }
            if (dist > 10.0) {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos,
                    .dir = dir,
                    .speed = dist / flight_t,
                    .range = dist,
                    .width = 24,
                    .dmg = 0,
                    .flags = .{},
                    .ability = ctx.spell.def,
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                    .arc_h = e_arc_h,
                    .vfx_variant = if (upgraded) 1 else 0,
                    .color = if (upgraded) style.vfx_pal.ice else style.vfx_pal.violet,
                    .size = 28,
                });
            }
        },
        else => {},
    }
}

fn detonateGrenade(g: *Game, e: Entity, h: *comp.Hero, dyn: *c.kits.DynState) void {
    const u = g.w.get(e, .unit) orelse return;
    const at = dyn.pt[0];
    const is_re = dyn.u[3] == 1;
    const outer_r: f32 = if (is_re) re_outer_r else e_outer_r;
    const inner_r: f32 = if (is_re) re_inner_r else e_inner_r;
    const slow_amt: f32 = if (is_re) 0.50 else 0.35;
    const e_def = &data.hero(h.kind).abilities[2];

    const targets = c.effect.queryCircle(g, e, u.team, at, outer_r, .{});
    g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = outer_r, .a = e_def, .src = e, .variant = if (is_re) 1 else 0 } });
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const du = g.w.get(dst, .unit) orelse continue;
        const dp = c.posOf(g, dst);
        if (dp.dist(at) <= inner_r + du.radius) {
            _ = c.effect.applyCc(g, e, dst, .stun, 1.5, 1.0);
        } else {
            _ = c.effect.applyCc(g, e, dst, .slow, 2.0, slow_amt);
        }
        g.hit(.{ .src = e, .dst = dst, .amount = dyn.f[9], .dtype = .magic, .flags = .{ .ability = true }, .style = e_def.style });
        dyn.u[4] +|= 1;
    }
    if (targets.len > 0) chargeAllTurrets(g, h, 100.0);

    if (dyn.u[2] > 1) {
        dyn.u[2] -= 1;
        const next_at = at.add(dyn.pt[1].mul(re_bounce_dist));
        dyn.pt[0] = next_at;
        dyn.f[8] = re_bounce_dur;
        g.fx(next_at, .{ .kind = .telegraph_ring, .dur = re_bounce_dur, .radius = outer_r, .inner = inner_r, .team = u.team, .color = style.vfx_pal.ice });
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = u.team,
            .start = at,
            .dir = dyn.pt[1],
            .speed = re_bounce_dist / re_bounce_dur,
            .range = re_bounce_dist,
            .width = 24,
            .dmg = 0,
            .flags = .{},
            .ability = e_def,
            .blockable = false,
            .reflectable = false,
            .no_collide = true,
            .arc_h = re_bounce_arc_h,
            .vfx_variant = 1,
            .color = style.vfx_pal.ice,
            .size = 28,
        });
    } else {
        dyn.u[2] = 0;
        dyn.u[3] = 0;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    ensureQCharges(h);
    const dyn = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);
    const st = g.w.get(e, .stats).?.*;

    // Clear per-tick E pending hit count after damageSystem has processed last tick's hits
    dyn.u[4] = 0;

    // R UPGRADE window timer
    _ = dyn.recast.tick(c.dt);
    dyn.u[6] = if (dyn.recast.active()) 1 else 0;

    // W first-hit tracking window
    if (dyn.f[5] > 0) {
        dyn.f[5] -= c.dt;
        if (dyn.f[5] <= 0) {
            dyn.f[5] = 0;
            dyn.f[6] = 0;
            resetWTargets(dyn);
        }
    }

    // RW remaining rocket waves
    if (dyn.u[1] > 0) {
        dyn.f[7] -= c.dt;
        if (dyn.f[7] <= 0) {
            dyn.u[1] -= 1;
            dyn.f[7] = rw_wave_gap;
            const r_rank = @max(@as(u8, 1), dyn.u[0]);
            const sub_dmg = 27.0 + 9.0 * @as(f32, @floatFromInt(r_rank - 1)) + 0.09 * st.ap;
            dyn.f[5] = 0.80;
            spawnRocketWave(g, e, h, dyn.pt[2], sub_dmg, &data.hero(h.kind).abilities[1], 1);
        }
    }

    // E / RE grenade flight and bounce detonation
    if (dyn.u[2] > 0) {
        dyn.f[8] -= c.dt;
        if (dyn.f[8] <= 0) detonateGrenade(g, e, h, dyn);
    }

    // Passive: Hextech Affinity (+20% MS near allied towers or own turrets)
    var near_turret = false;
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |r| {
        const ru = r.get(.unit);
        if (!ru.alive or ru.team != u.team) continue;
        const is_own_turret = if (g.w.get(r.e, .summon)) |s| s.kind == .turret and s.owner.eql(e) else false;
        if (ru.kind != .tower and !is_own_turret) continue;
        if (r.get(.pos).p.dist(pos) <= passive_range + ru.radius) {
            near_turret = true;
            break;
        }
    }
    if (near_turret) {
        if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .ms, .value = passive_ms_bonus, .time = 0.20 });
    }

    // Turret beam charging, laser-sight telegraph windup & firing
    const q_def = &data.hero(h.kind).abilities[0];
    for (0..4) |i| {
        const te = dyn.ent[i];
        if (te.isNone()) continue;
        if (g.aliveUnit(te) == null) {
            dyn.ent[i] = .none;
            dyn.f[i] = 0;
            continue;
        }
        const ts = g.w.get(te, .summon) orelse continue;
        const tu = g.w.get(te, .unit) orelse continue;
        const tpos = c.posOf(g, te);
        const is_apex = ts.tag == apex_tag;
        const width: f32 = if (is_apex) 65.0 else 45.0;

        if (dyn.f[i] <= 100.0) {
            const rate: f32 = if (is_apex) 25.0 else 10.0;
            dyn.f[i] = @min(100.0, dyn.f[i] + rate * c.dt);
            if (dyn.f[i] < 100.0) continue;

            const range: f32 = if (is_apex) apex_range else turret_range;
            const tgt = c.effect.nearestTarget(g, e, u.team, tpos, range, .{});
            if (tgt.isNone()) continue;

            const dir = c.dirTo(tpos, c.posOf(g, tgt));
            const ang = dir.angle();
            packBeamAngle(dyn, i, ang);
            dyn.f[i] = 100.0 + turret_beam_windup;
            const beam_start = tpos.add(dir.mul(tu.radius));
            g.fx(beam_start, .{
                .kind = .telegraph_laser,
                .dur = turret_beam_windup,
                .radius = turret_beam_range,
                .width = 0,
                .dir = ang,
                .to = beam_start.add(dir.mul(turret_beam_range)),
                .team = u.team,
                .color = style.ui.bad,
                .up = if (is_apex) 0.94 else 0.68,
            });
            g.emit(.{ .area = .{
                .p = tpos,
                .dir = ang,
                .radius = if (is_apex) 85.0 else 55.0,
                .a = q_def,
                .src = e,
                .variant = if (is_apex) 6 else 5,
            } });
            continue;
        }

        const rem = (dyn.f[i] - 100.0) - c.dt;
        if (rem > 0) {
            dyn.f[i] = 100.0 + rem;
            continue;
        }

        dyn.f[i] = 0;
        const locked_ang = readBeamAngle(dyn, i);
        const dir = Vec2.fromAngle(locked_ang);
        const beam_start = tpos.add(dir.mul(tu.radius));
        const beam_dmg: f32 = if (is_apex)
            100.0 + 40.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[3]) - 1)) + 0.70 * st.ap
        else
            40.0 + 15.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[0]) - 1)) + 0.55 * st.ap;
        const beam_hits = c.effect.queryRect(g, e, u.team, beam_start, locked_ang, turret_beam_range, width, .{});
        for (beam_hits.slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = beam_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = q_def.style });
        }
        g.emit(.{ .area = .{
            .p = beam_start,
            .dir = locked_ang,
            .radius = turret_beam_range,
            .a = q_def,
            .src = e,
            .variant = if (is_apex) 1 else 0,
        } });
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc) return;
    const dyn = c.dyn(h);
    if (dyn.u[4] > 0) {
        dyn.u[4] -= 1;
        return;
    }
    if (dyn.f[5] > 0) {
        if (markWTarget(dyn, dst) and dyn.f[6] > 0) {
            g.hit(.{ .src = src, .dst = dst, .amount = dyn.f[6], .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = data.hero(h.kind).abilities[1].style });
        }
        if (tu.kind == .hero) chargeAllTurrets(g, h, 20.0);
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    _ = h;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist <= 900 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        0 => if (dist <= 650) {
            const place = p.add(c.dirTo(p, tp).mul(@min(dist * 0.5, q_range)));
            g.command(e, .{ .cast = .{ .slot = 0, .at = place } });
            return true;
        },
        2 => if (dist <= e_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= w_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "heimerdinger passive grants 20% MS near own turret and Q deploys 3-charge turrets with laser telegraph" {
    const g = try c.testDuel(.heimerdinger);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const base_ms = g.w.get(p, .stats).?.ms;
    const hp0 = g.w.get(foe, .health).?.hp;

    // Place a turret nearby -> grants +20% MS and enters 0.45s telegraph_laser before firing beam
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.35);
    try c.std.testing.expectEqual(@as(u8, 1), c.summon.countOwned(g, p, turret_tag));
    try c.std.testing.expectApproxEqAbs(base_ms * 1.20, g.w.get(p, .stats).?.ms, 1.0);
    var saw_beam_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_laser) saw_beam_telegraph = true;
    }
    try c.std.testing.expect(saw_beam_telegraph);

    c.runSim(g, 0.70);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
}

test "heimerdinger W rockets converge with diminished subsequent hits and E lobs arc grenade with telegraph" {
    const g = try c.testDuel(.heimerdinger);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.75);
    const w_dmg = hp0 - g.w.get(foe, .health).?.hp;
    // 1 full rocket (150) + 4 subsequent rockets (30 each = 120) before MR (~30-50) -> well over 140 post-mitigation
    try c.std.testing.expect(w_dmg > 140.0);

    // E grenade emits telegraph_ring with inner stun radius and lobbed arc_h projectile, then stuns center
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.35);
    var saw_e_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_ring and fx.radius == e_outer_r and fx.inner == e_inner_r) saw_e_telegraph = true;
    }
    try c.std.testing.expect(saw_e_telegraph);
    var saw_e_arc = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(p) and pr.get(.proj).arc_h > 0) saw_e_arc = true;
    }
    try c.std.testing.expect(saw_e_arc);

    c.runSim(g, 0.45);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "heimerdinger R upgrades Q into Apex turret, W into 4 rocket waves, and E into 3-bounce storm" {
    const g = try c.testDuel(.heimerdinger);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();

    // R -> Q spawns Apex turret and clears R active aura gate u[6]
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    try c.std.testing.expectEqual(@as(u8, 1), g.w.get(p, .hero).?.kit.dyn.u[6]);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.4);
    try c.std.testing.expectEqual(@as(u8, 1), c.summon.countOwned(g, p, apex_tag));
    try c.std.testing.expectEqual(@as(u8, 0), g.w.get(p, .hero).?.kit.dyn.u[6]);
    var saw_apex_splash = false;
    var sq = g.w.query(&.{.summon});
    while (sq.next()) |sr| {
        const sm = sr.get(.summon);
        if (sm.tag == apex_tag and sm.attack_vfx_slot == 0 and sm.attack_explode > 0) saw_apex_splash = true;
    }
    try c.std.testing.expect(saw_apex_splash);

    // Reset R CD & test R -> W 4 rocket waves
    g.w.get(p, .hero).?.cd[3] = 0;
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 1.2);
    try c.std.testing.expect(hp0 - g.w.get(foe, .health).?.hp > 350.0);

    // Reset R & E CDs, test R -> E triple-bounce telegraph_ring
    g.w.get(p, .hero).?.cd[3] = 0;
    g.w.get(p, .hero).?.cd[2] = 0;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.35);
    var saw_re_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_ring and fx.radius == re_outer_r and fx.inner == re_inner_r) saw_re_telegraph = true;
    }
    try c.std.testing.expect(saw_re_telegraph);
}

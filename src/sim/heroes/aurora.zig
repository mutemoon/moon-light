//! Aurora — The Witch Between Worlds.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const tag_passive_mark: u8 = 101;
const tag_q_curse: u8 = 102;
const tag_q2_hit: u8 = 103;

const q_range: f32 = 900;
const q_width: f32 = 105;
const q_speed: f32 = 1600;
const q_return_speed: f32 = 2000;
const q_return_width: f32 = 45;
const q_mark_dur: f32 = 3.0;
const q_windup: f32 = 0.25;

const w_range: f32 = 450;
const w_dash_speed: f32 = 1100;
const w_arc_h: f32 = 1.45;

const e_range: f32 = 825;
const e_half_width: f32 = 100;
const e_windup: f32 = 0.35;
const e_hop_dist: f32 = 250;
const e_hop_speed: f32 = 900;
const e_hop_arc_h: f32 = 1.35;

const r_range: f32 = 450;
const r_radius: f32 = 700;
const r_ring_dur: f32 = 3.0;
const r_windup: f32 = 0.45;
const r_dash_speed: f32 = 1400;
const r_leap_arc_h: f32 = 2.40;

pub const def: data.HeroDef = .{
    .name = "Aurora",
    .title = "The Witch Between Worlds",
    .role = "Burst Mage",
    .lore = "A vastayan witch able to step between the material and spirit realms, exorcising lingering spirits and bending dimensional boundaries.",
    .passive = .{ "Spirit Abjuration", "Damaging attacks and spells stack 3 times to exorcise a spirit, dealing % max HP magic damage, healing Aurora, and granting Realm Hopper speed." },
    .base = .{
        .hp = 607,
        .mp = 475,
        .hp_regen = 1.2,
        .mp_regen = 1.6,
        .armor = 23,
        .ad = 53,
        .mr = 32,
        .ms = 335,
        .attack_speed = 0.668,
        .range = 550,
    },
    .per = .{
        .hp = 127.24,
        .mp = 34.70,
        .hp_regen = 0.127,
        .mp_regen = 0.185,
        .armor = 5.205,
        .ad = 3.47,
        .mr = 1.504,
        .as_pct = 0.02,
    },
    .projectile_speed = 1800,
    .visual_base = .ash,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .zhonyas, .void_staff, .liandrys, .riftmaker },
    .abilities = .{
        .{
            .name = "Twofold Hex",
            .desc = "Fires a piercing bolt dealing magic damage and cursing enemies for 3s. Recast to draw cursed missiles back for missing-HP execute damage.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 9,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 45,
            .dmg_per = 25,
            .ap = 0.40,
            .dtype = .magic,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .pierce = true,
            .windup = q_windup,
            .recover = 0.10,
        },
        .{
            .name = "Across the Veil",
            .desc = "Leaps into the spirit realm, becoming invisible for 1-1.4s and gaining Realm Hopper movement speed. Resets cooldown on champion takedown.",
            .kind = .special,
            .style = .buff_haste,
            .cd = 22,
            .cd_per = 1,
            .mana = 80,
            .range = w_range,
            .radius = 300,
            .buff_dur = 4.0,
            .ms_pct = 0.20,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "The Weirding",
            .desc = "Unleashes a spirit blast in a line dealing magic damage and slowing by 80% for 1s while hopping backwards.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 15,
            .cd_per = 1,
            .mana = 80,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 0.70,
            .dtype = .magic,
            .range = e_range,
            .radius = e_half_width,
            .cc = .slow,
            .cc_amt = 0.80,
            .cc_dur = 1.0,
            .windup = e_windup,
            .recover = 0.10,
        },
        .{
            .name = "Between Worlds",
            .desc = "Leaps and unleashes a massive shockwave, spawning a 3s dimensional ring that slows edges and warps Aurora across opposite boundaries.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .dmg = 175,
            .dmg_per = 100,
            .ap = 0.70,
            .dtype = .magic,
            .range = r_range,
            .radius = r_radius,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = 2.0,
            .windup = r_windup,
            .recover = 0.10,
        },
    },
};

fn findField(g: *Game, owner: Entity, target: Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.target.eql(target) and f.tag == tag) {
            return i;
        }
    }
    return null;
}

fn hasQMarks(g: *const Game, owner: Entity) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag_q_curse) {
            return true;
        }
    }
    return false;
}

fn grantRealmHopper(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.f[0] = 4.0;
    const w_rank = h.rank[1];
    const ms_val: f32 = if (w_rank > 0) 0.20 + 0.05 * @as(f32, @floatFromInt(w_rank - 1)) else 0.15;
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .ms, .value = ms_val, .time = 4.0, .src = e });
    }
}

fn addSpirit(d: *c.kits.DynState) void {
    var min_idx: usize = 1;
    for (d.f[1..5], 1..) |t, i| {
        if (t <= 0) {
            d.f[i] = 4.0;
            return;
        }
        if (t < d.f[min_idx]) min_idx = i;
    }
    d.f[min_idx] = 4.0;
}

fn breakStealth(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.f[6] = 0;
    if (g.w.get(e, .unit)) |u| {
        if (u.stealth == .invisible) u.stealth = .none;
    }
    if (g.w.get(e, .buffs)) |b| b.remove(.stealth);
}

fn fireQ2(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const rank = h.rank[0];
    const st = g.w.get(e, .stats).?.*;
    const u = g.w.get(e, .unit).?;
    const base_dmg = 45.0 + 25.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.40 * st.ap;
    const q_def = &data.hero(h.kind).abilities[0];
    var spawned: u8 = 0;

    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e) or f.tag != tag_q_curse) continue;
        const tgt = f.target;
        f.* = .{};
        if (g.aliveUnit(tgt) == null or c.kits.realmIsolated(g, e, tgt)) continue;
        const tp = c.posOf(g, tgt);
        const dir = c.dirTo(tp, c.posOf(g, e));
        g.emit(.{ .area = .{ .p = tp, .dir = dir.angle(), .radius = 90, .a = q_def, .src = e, .variant = 2 } });
        _ = g.w.spawnWith(.{
            .pos = comp.Position{ .p = tp, .prev = tp, .face = dir.angle() },
            .proj = comp.Projectile{
                .src = e,
                .team = u.team,
                .speed = q_return_speed,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{},
                .mode = .boomerang_back,
                .dir = dir,
                .left = 0,
                .max_range = 1,
                .width = q_return_width,
                .pierce = true,
                .ability = q_def,
                .vfx_slot = 0,
                .vfx_variant = 1,
                .color = q_def.color,
                .size = 24,
                .return_dmg = base_dmg,
                .return_dtype = .magic,
                .origin_src = e,
            },
        });
        spawned += 1;
    }
    d.f[5] = 0;
    d.ent[0] = .none;
    d.u[0] = 0;
    d.u[3] = if (spawned > 0) 1 else 0;
}

fn endRRing(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.f[7] = 0;
    d.f[8] = 0;
    for (&g.fields.list) |*f| {
        if ((f.kind == .arena_cage or (f.kind == .ground_zone and f.slot == 3)) and f.owner.eql(e)) f.* = .{};
    }
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive) return false;
    return c.dynConst(h).f[10] > 0;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    const d = c.dynConst(h);
    if (slot == 0 and d.f[5] > 0) return false;
    if (slot == 3 and d.f[7] > 0) return false;
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    const d = c.dyn(h);
    if (slot == 0 and hasQMarks(g, e)) {
        fireQ2(g, e, h);
        return true;
    }
    if (slot == 3 and d.f[7] > 0 and d.f[7] <= r_ring_dur - 0.5) {
        endRRing(g, e, h);
        return true;
    }
    return false;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (slot != 1) breakStealth(g, e, h);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    const d = c.dyn(h);

    switch (ctx.slot) {
        0 => {
            const proj = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, q_speed, q_range, q_width, true);
            d.ent[0] = proj;
            d.u[0] = 0;
            d.u[3] = 0;
        },
        1 => {
            _ = c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = w_range, .speed = w_dash_speed, .slot = 1, .wall_mode = .cross_if_landable, .arc_h = w_arc_h });
            const invis_dur = 1.0 + 0.10 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            d.f[6] = invis_dur;
            u.stealth = .invisible;
            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .stealth, .value = 1, .time = invis_dur, .src = e });
            grantRealmHopper(g, e, h);
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const dir_angle = dir.angle();
            g.emit(.{ .area = .{ .p = pos, .dir = dir_angle, .radius = e_half_width, .a = ctx.spell.def, .src = e } });
            _ = c.rectHit(g, e, pos, dir_angle, e_range, e_half_width, ctx.spell.def, ctx.dmg, .{ .kind = .slow, .dur = 1.0, .amt = 0.80 });
            const back_cursor = pos.sub(dir.mul(e_hop_dist));
            _ = c.effect.dashUnit(g, e, .{ .cursor = back_cursor, .range = e_hop_dist, .speed = e_hop_speed, .slot = 2, .wall_mode = .cross_if_landable, .arc_h = e_hop_arc_h });
            if (g.w.get(e, .pos)) |p| p.face = dir_angle;
        },
        3 => {
            const center = if (d.u[2] == 1) d.pt[0] else blk: {
                const delta = ctx.cursor.sub(pos);
                const dist = @min(delta.len(), r_range);
                break :blk g.nav.snap(pos.add(delta.norm().mul(dist)));
            };
            d.u[2] = 0;
            d.f[10] = 0.20;
            grantRealmHopper(g, e, h);

            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_radius, .a = ctx.spell.def, .src = e } });
            _ = c.circleHit(g, e, center, r_radius, ctx.spell.def, ctx.dmg, .{ .kind = .slow, .dur = 2.0, .amt = 0.30 }, .{});

            const heroes_in = c.effect.queryCircle(g, e, u.team, center, r_radius, .{ .heroes_only = true });
            var cage_count: u8 = 0;
            for (heroes_in.slice()) |foe| {
                if (g.fields.spawnArenaCage(e, foe, u.team, center, r_radius, r_ring_dur)) |idx| {
                    g.fields.list[idx].slot = 3;
                    g.fields.list[idx].no_vfx = cage_count > 0;
                }
                cage_count += 1;
            }
            if (cage_count == 0) {
                const nearest_foe = c.nearestHero(g, e, center, r_radius + 300);
                if (!nearest_foe.isNone()) {
                    if (g.fields.spawnArenaCage(e, nearest_foe, u.team, center, r_radius, r_ring_dur)) |idx| {
                        g.fields.list[idx].slot = 3;
                    }
                } else if (g.fields.spawnGroundZone(e, u.team, center, r_radius, r_ring_dur, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].slot = 3;
                }
            }
            d.pt[0] = center;
            d.f[7] = r_ring_dur;
            d.f[8] = r_radius;
            d.f[9] = 0.35;
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const u = g.w.get(e, .unit).?;

    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[10] > 0) d.f[10] = @max(0.0, d.f[10] - c.dt);

    // Windup telegraphs + R leap initiation
    if (h.cast.slot < 4) {
        if (d.u[1] != h.cast.slot + 1) {
            d.u[1] = h.cast.slot + 1;
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            const dur = @max(h.cast.t, 0.05);
            switch (h.cast.slot) {
                0 => g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = dur,
                    .radius = q_range,
                    .width = q_width,
                    .dir = dir.angle(),
                    .to = pos.add(dir.mul(q_range)),
                    .team = u.team,
                    .color = style.vfx_pal.ice,
                }),
                2 => g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = dur,
                    .radius = e_range,
                    .width = e_half_width,
                    .dir = dir.angle(),
                    .to = pos.add(dir.mul(e_range)),
                    .team = u.team,
                    .color = style.vfx_pal.ice,
                }),
                3 => {
                    const delta = h.cast.at.sub(pos);
                    const dist = @min(delta.len(), r_range);
                    const center = g.nav.snap(pos.add(delta.norm().mul(dist)));
                    d.pt[0] = center;
                    d.u[2] = 1;
                    g.fx(center, .{
                        .kind = .telegraph_ring,
                        .dur = dur,
                        .radius = r_radius,
                        .inner = 160,
                        .team = u.team,
                        .color = style.vfx_pal.ice,
                    });
                    const leap_dist = pos.dist(center);
                    if (leap_dist >= 2.0) {
                        const spd = @max(leap_dist / @max(dur, 0.15), 550.0);
                        _ = c.effect.dashUnit(g, e, .{ .cursor = center, .range = r_range, .speed = spd, .slot = 3, .wall_mode = .cross_if_landable, .arc_h = r_leap_arc_h });
                    }
                    d.f[10] = dur + 0.15;
                },
                else => {},
            }
        }
    } else {
        d.u[1] = 0;
    }

    // W invisibility sync
    if (d.f[6] > 0) {
        if (u.stealth != .invisible or h.cast.slot < 4) {
            breakStealth(g, e, h);
        } else {
            d.f[6] -= c.dt;
            if (d.f[6] <= 0) breakStealth(g, e, h);
        }
    }

    // Active Spirit healing over 4s (max 4 spirits)
    var active_spirits: f32 = 0;
    for (d.f[1..5]) |*t| {
        if (t.* > 0) {
            active_spirits += 1;
            t.* = @max(0.0, t.* - c.dt);
        }
    }
    if (active_spirits > 0) {
        const per_sec = c.effect.levelLerp(h.level, 3.0, 22.0) + 0.02 * st.ap;
        _ = c.effect.healUnit(g, e, e, active_spirits * per_sec * c.dt);
    }

    // Track Q1 projectile hits and mark cursed targets
    if (!d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .proj)) |qp| {
            const start: usize = @min(@as(usize, d.u[0]), qp.nhits);
            for (qp.hits[start..qp.nhits]) |hit_e| {
                if (g.aliveUnit(hit_e) == null) continue;
                if (findField(g, e, hit_e, tag_q_curse)) |idx| {
                    g.fields.list[idx].left = q_mark_dur;
                    g.fields.list[idx].dur = q_mark_dur;
                } else if (g.fields.spawnGroundZone(e, u.team, c.posOf(g, hit_e), 65, q_mark_dur, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].target = hit_e;
                    g.fields.list[idx].tag = tag_q_curse;
                    g.fields.list[idx].slot = 0;
                    g.fields.list[idx].follow_target = true;
                }
                if (d.f[5] <= 0) d.f[5] = q_mark_dur;
            }
            d.u[0] = qp.nhits;
        } else {
            d.ent[0] = .none;
            d.u[0] = 0;
        }
    }

    // Q2 auto-recast when mark window ends
    if (d.f[5] > 0) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            if (hasQMarks(g, e)) {
                fireQ2(g, e, h);
            } else {
                d.f[5] = 0;
            }
        }
    }

    // Process Q2 return missiles hitting enemies and arrival flash at Aurora
    const q_def = &data.hero(h.kind).abilities[0];
    const my_q2_pos = c.posOf(g, e);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (!p.src.eql(e) or p.mode != .boomerang_back or p.return_dmg <= 0) continue;
        const prev_n: usize = @min(@as(usize, @intFromFloat(p.left)), p.nhits);
        for (p.hits[prev_n..p.nhits]) |dst| {
            const tu = g.aliveUnit(dst) orelse continue;
            const hp = g.w.get(dst, .health) orelse continue;
            const missing_frac = 1.0 - @min(1.0, hp.hp / @max(1.0, hp.max));
            var dmg = p.return_dmg * (1.0 + 0.5 * missing_frac);
            if (findField(g, e, dst, tag_q2_hit) != null) {
                dmg *= 0.20;
            } else if (g.fields.spawnGroundZone(e, u.team, c.posOf(g, dst), 0, 0.8, 0, 0, .magic)) |idx| {
                g.fields.list[idx].target = dst;
                g.fields.list[idx].tag = tag_q2_hit;
                g.fields.list[idx].no_vfx = true;
            }
            if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) {
                dmg *= 0.40;
            } else if (tu.kind.wild()) {
                dmg *= 0.50;
            }
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = q_def.style });
        }
        p.left = @floatFromInt(p.nhits);
        if (d.u[3] != 0 and pr.get(.pos).p.dist(my_q2_pos) <= 40.0 + q_return_speed * c.dt) {
            d.u[3] = 0;
            g.emit(.{ .area = .{ .p = my_q2_pos, .dir = g.w.get(e, .pos).?.face, .radius = 110, .a = q_def, .src = e, .variant = 1 } });
        }
    }

    // R dimensional ring edge slow + opposite boundary warp
    if (d.f[7] > 0) {
        d.f[7] -= c.dt;
        if (d.f[9] > 0) d.f[9] = @max(0.0, d.f[9] - c.dt);
        const center = d.pt[0];
        const ring_r = d.f[8];
        const my_pos = c.posOf(g, e);
        const rel = my_pos.sub(center);
        const dist = rel.len();
        if (d.f[9] <= 0 and dist >= ring_r - 55.0 and dist <= ring_r + 120.0) {
            const opp = g.nav.snap(center.sub(rel.norm().mul(ring_r - 75.0)));
            g.fx(my_pos, .{ .kind = .ring, .dur = 0.35, .radius = 160, .color = style.vfx_pal.rose });
            g.fx(my_pos, .{ .kind = .burst, .dur = 0.30, .radius = 180, .color = style.vfx_pal.rose });
            if (g.w.get(e, .pos)) |p| {
                p.p = opp;
                p.prev = opp;
            }
            g.flash(opp, e, .teleport);
            g.fx(opp, .{ .kind = .ring, .dur = 0.40, .radius = 180, .color = style.vfx_pal.ice });
            g.fx(opp, .{ .kind = .burst, .dur = 0.35, .radius = 200, .color = style.vfx_pal.ice });
            d.f[9] = 0.50;
            d.f[10] = 0.25;
        }
        const edge_enemies = c.effect.queryRing(g, e, u.team, center, @max(0.0, ring_r - 70.0), ring_r + 70.0, .{});
        for (edge_enemies.slice()) |foe| {
            _ = c.effect.applyCc(g, e, foe, .slow, 1.0, 0.50);
        }
        if (d.f[7] <= 0) endRRing(g, e, h);
    }

    // Cleanup dead-target tracking fields
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag >= tag_passive_mark and f.tag <= tag_q2_hit) {
            if (g.aliveUnit(f.target) == null) f.* = .{};
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure() or flags.proc or (!flags.basic and !flags.ability)) return;
    if (g.aliveUnit(dst) == null) return;

    const u = g.w.get(src, .unit) orelse return;
    const st = g.w.get(src, .stats).?.*;
    var stacks: u8 = 1;
    if (findField(g, src, dst, tag_passive_mark)) |idx| {
        g.fields.list[idx].hp_ticks += 1;
        g.fields.list[idx].left = 4.0;
        g.fields.list[idx].dur = 4.0;
        stacks = g.fields.list[idx].hp_ticks;
        if (stacks >= 3) g.fields.list[idx] = .{};
    } else if (g.fields.spawnGroundZone(src, u.team, c.posOf(g, dst), 0, 4.0, 0, 0, .magic)) |idx| {
        g.fields.list[idx].target = dst;
        g.fields.list[idx].tag = tag_passive_mark;
        g.fields.list[idx].hp_ticks = 1;
        g.fields.list[idx].no_vfx = true;
    }

    if (stacks >= 3) {
        const tgt_hp = g.w.get(dst, .health) orelse return;
        var dmg = tgt_hp.max * (0.01 + 0.0002 * st.ap);
        if (tu.kind.wild()) dmg = @min(dmg, c.effect.levelLerp(h.level, 100.0, 290.0));
        g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
        if (tu.kind == .hero) {
            addSpirit(c.dyn(h));
            grantRealmHopper(g, src, h);
        }
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const h = g.w.get(killer, .hero) orelse return;
    const hp = g.w.get(victim, .health) orelse return;
    var recent = hp.last_src.eql(killer) and g.time - hp.last_hit <= 3.0;
    if (!recent) {
        for (hp.credits) |cr| {
            if (cr.hero.eql(killer) and g.time - cr.time <= 3.0) {
                recent = true;
                break;
            }
        }
    }
    if (recent) h.cd[1] = 0;
}

test "aurora passive 3-hit exorcises spirit, deals % max hp magic damage, and heals" {
    const g = try c.testDuel(.aurora);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const pos = c.posOf(g, p);
    g.teleport(foe, pos.add(.{ .x = 300, .y = 0 }));
    g.tick();

    const my_hp = g.w.get(p, .health).?;
    my_hp.hp -= 250;
    const my_hp0 = my_hp.hp;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.2);

    try c.std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0 - 150);
    try c.std.testing.expect(g.w.get(p, .health).?.hp > my_hp0);
    try c.std.testing.expect(ghost(g.w.get(p, .hero).?));
}

test "aurora Q1 marks with telegraph_rect + slot 0 curse, and Q2 recast draws variant missiles back with execute damage" {
    const g = try c.testDuel(.aurora);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const pos = c.posOf(g, p);
    const tp = pos.add(.{ .x = 420, .y = 0 });
    g.teleport(foe, tp);
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    fhp.hp *= 0.5;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = tp } });
    c.runSim(g, 0.12);
    var saw_q_tele = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == q_range) {
        saw_q_tele = true;
    };
    try c.std.testing.expect(saw_q_tele);

    c.runSim(g, 0.6);
    const hp1 = fhp.hp;
    try c.std.testing.expect(hp1 < hp0);
    var saw_q_curse = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.tag == tag_q_curse and f.slot == 0 and f.follow_target) {
        saw_q_curse = true;
    };
    try c.std.testing.expect(saw_q_curse);

    g.command(p, .{ .cast = .{ .slot = 0, .at = tp } });
    c.runSim(g, 0.7);
    try c.std.testing.expect(fhp.hp < hp1);
}

test "aurora W hops in arc with stealth, E telegraphs rect and hops back, and R leaps with telegraph_ring before spawning dimensional ring" {
    const g = try c.testDuel(.aurora);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const pos0 = c.posOf(g, p);
    const tp = pos0.add(.{ .x = 350, .y = 0 });
    g.teleport(foe, tp);
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 1, .at = pos0.add(.{ .x = 0, .y = 200 }) } });
    c.runSim(g, 0.10);
    try c.std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.0);
    try c.std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
    c.runSim(g, 1.6);
    try c.std.testing.expectEqual(comp.Stealth.none, g.w.get(p, .unit).?.stealth);

    const pos_before_e = c.posOf(g, p);
    const hp_before_e = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.15);
    var saw_e_tele = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == e_range) {
        saw_e_tele = true;
    };
    try c.std.testing.expect(saw_e_tele);
    c.runSim(g, 0.30);
    try c.std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.0);
    c.runSim(g, 0.35);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e);
    try c.std.testing.expect(c.posOf(g, p).dist(pos_before_e) > 100);

    const hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.15);
    var saw_r_tele = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == r_radius) {
        saw_r_tele = true;
    };
    try c.std.testing.expect(saw_r_tele);
    try c.std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 2.0);
    c.runSim(g, 0.45);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
    var has_cage = false;
    for (g.fields.list) |f| if (f.kind == .arena_cage and f.owner.eql(p) and f.slot == 3) {
        has_cage = true;
        break;
    };
    try c.std.testing.expect(has_cage);
}

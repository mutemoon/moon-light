const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const elem_none: u8 = 0;
const elem_ice: u8 = 1;
const elem_rock: u8 = 2;
const elem_brush: u8 = 3;

const passive_cd: f32 = 25.0;
const q_windup: f32 = 0.25;
const q_base_range: f32 = 525;
const q_elem_range: f32 = 750;
const q_proj_speed: f32 = 1750;
const q_brush_dur: f32 = 3.5;
const q_brush_len: f32 = 580;
const q_brush_hw: f32 = 160;
const w_grab_range: f32 = 1100;
const w_dash_range: f32 = 300;
const e_dash_range: f32 = 650;
const e_dash_speed: f32 = 1650;
const r_windup: f32 = 0.25;
const r_range: f32 = 875;
const r_wave_speed: f32 = 2100;
const r_wave_hw: f32 = 140;
const r_wall_step_m: f32 = 1.55;
const r_wall_step_dt: f32 = 0.045;
const r_wall_steps_max: u8 = 10;

// Dynamic state slot indices (comp.Hero.kit.dyn)
const idx_elem: usize = 0;
const idx_eq_window: usize = 1;
const idx_telegraph: usize = 2;
const idx_q_flight: usize = 3;
const idx_r_wave: usize = 4;
const idx_r_shock: usize = 5;
const idx_r_steps: usize = 6;
const idx_e_pending: usize = 7;

const idx_e_timer: usize = 3;
const idx_q_dir: usize = 4;
const idx_brush_t: usize = 5;
const idx_eq_timer: usize = 6;
const idx_q_left: usize = 7;
const idx_r_dir: usize = 8;
const idx_r_left: usize = 9;
const idx_r_step_acc: usize = 10;

const mark_r_push: f32 = 76.0;
const mark_r_hit: f32 = 77.0;

pub const def: data.HeroDef = .{
    .name = "Qiyana",
    .title = "Empress of the Elements",
    .role = "Assassin",
    .lore = "Master of Ixtal's elemental arts, bending river, stone, and brush to her imperial will.",
    .passive = .{ "Royal Privilege", "First attack or ability against each enemy deals bonus physical damage; grabbing a new element resets this cooldown." },
    .base = .{ .hp = 590, .mp = 375, .hp_regen = 1.2, .mp_regen = 1.6, .ad = 66, .armor = 31, .mr = 32, .attack_speed = 0.688, .ms = 335, .range = 150 },
    .per = .{ .hp = 124, .mp = 50, .hp_regen = 0.18, .mp_regen = 0.14, .ad = 3.1, .armor = 4.7, .mr = 2.05, .as_pct = 0.021 },
    .projectile_speed = 0,
    .visual_base = .ash,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .black_cleaver, .deaths_dance },
    .abilities = .{
        .{
            .name = "Edge of Ixtal",
            .desc = "Slashes forward, unleashing held Element: Ice roots, Rock executes below 50% HP, Brush grants invisible stealth.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 7,
            .mana = 35,
            .dmg = 70,
            .dmg_per = 30,
            .ad = 0.85,
            .dtype = .physical,
            .range = q_elem_range,
            .radius = 85,
            .windup = q_windup,
            .recover = 0.08,
        },
        .{
            .name = "Terrashape",
            .desc = "Dashes and draws an Element from River (Ice), Wall (Rock), or Brush (Grass), resetting Q and granting AS, MS, and magic on-hit.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 7,
            .mana = 25,
            .range = w_grab_range,
            .speed = 1350,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "Audacity",
            .desc = "Dashes a fixed distance through an enemy for physical damage; Q cast during the dash auto-aims at the target.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 11,
            .cd_per = 1,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 40,
            .ad = 0.50,
            .dtype = .physical,
            .range = e_dash_range,
            .speed = e_dash_speed,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "Supreme Display of Talent",
            .desc = "Launches a wind blast knocking enemies back; detonates along wall, river, or brush for % max HP burst and stun.",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .mana = 100,
            .dmg = 100,
            .dmg_per = 100,
            .ad = 1.25,
            .dtype = .physical,
            .range = r_range,
            .radius = 280,
            .windup = r_windup,
            .recover = 0.1,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const d = data.hero(h.kind);
    return @max(0.0, st.ad - (d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}

fn passiveDmg(h: *const comp.Hero, st: data.Stats) f32 {
    return c.effect.levelLerp(h.level, 15, 91) + 0.30 * bonusAd(h, st) + 0.30 * st.ap;
}

fn elemColor(elem: u8) style.RGB {
    return switch (elem) {
        elem_ice => style.vfx_pal.ice,
        elem_rock => style.vfx_pal.ember,
        elem_brush => style.vfx_pal.venom,
        else => style.vfx_pal.aqua,
    };
}

fn isPassiveReady(h: *const comp.Hero, dst: Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| {
        if (d.ent[i].eql(dst) and d.f[i] > 0) return false;
    }
    return true;
}

fn markPassiveUsed(h: *comp.Hero, dst: Entity) void {
    const d = c.dyn(h);
    var free_idx: ?usize = null;
    var min_idx: usize = 0;
    var min_t: f32 = 1e9;
    for (0..3) |i| {
        if (d.ent[i].eql(dst)) {
            d.f[i] = passive_cd;
            return;
        }
        if (d.ent[i].isNone() or d.f[i] <= 0) {
            if (free_idx == null) free_idx = i;
        } else if (d.f[i] < min_t) {
            min_t = d.f[i];
            min_idx = i;
        }
    }
    const idx = free_idx orelse min_idx;
    d.ent[idx] = dst;
    d.f[idx] = passive_cd;
}

fn resetPassiveAll(h: *comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| {
        d.ent[i] = .none;
        d.f[i] = 0;
    }
}

fn classifyPoint(p: Vec2) ?u8 {
    const pm = p.mul(1.0 / c.game.map.unit_per_m);
    if (c.game.map.terrain.brushAt(pm) != 0 or c.game.map.terrain.brush(pm) <= 0.35) return elem_brush;
    if (c.game.map.terrain.water(pm) <= 0.35) return elem_ice;
    if (c.game.map.terrain.wall(pm) <= 0.85) return elem_rock;
    return null;
}

fn nearMatchingTerrain(p: Vec2, elem: u8) bool {
    const pm = p.mul(1.0 / c.game.map.unit_per_m);
    return switch (elem) {
        elem_ice => c.game.map.terrain.water(pm) <= 1.8,
        elem_rock => c.game.map.terrain.wall(pm) <= 2.2,
        elem_brush => c.game.map.terrain.brushAt(pm) != 0 or c.game.map.terrain.brush(pm) <= 1.8,
        else => false,
    };
}

fn pickElement(from: Vec2, cursor: Vec2) struct { elem: u8, grab_p: Vec2 } {
    const delta = cursor.sub(from);
    const len = @min(delta.len(), w_grab_range);
    const target_p = from.add(c.dirTo(from, cursor).mul(len));
    if (classifyPoint(target_p)) |el| return .{ .elem = el, .grab_p = target_p };

    for ([2]f32{ 180, 360 }) |rad| {
        for (0..8) |i| {
            const ang = @as(f32, @floatFromInt(i)) * (std.math.pi * 0.25);
            const sp = target_p.add(Vec2.fromAngle(ang).mul(rad));
            if (classifyPoint(sp)) |el| return .{ .elem = el, .grab_p = sp };
        }
    }
    if (classifyPoint(from)) |el| return .{ .elem = el, .grab_p = from };
    return .{ .elem = elem_rock, .grab_p = target_p };
}

fn wallGradM(pm: Vec2) Vec2 {
    const eps: f32 = 0.35;
    const gx = c.game.map.terrain.wall(.{ .x = pm.x + eps, .y = pm.y }) - c.game.map.terrain.wall(.{ .x = pm.x - eps, .y = pm.y });
    const gy = c.game.map.terrain.wall(.{ .x = pm.x, .y = pm.y + eps }) - c.game.map.terrain.wall(.{ .x = pm.x, .y = pm.y - eps });
    return (Vec2{ .x = gx, .y = gy }).norm();
}

fn projectWallEdge(p: Vec2) struct { pos: Vec2, normal: Vec2 } {
    const upm = c.game.map.unit_per_m;
    const pm = p.mul(1.0 / upm);
    const n = wallGradM(pm);
    const d = c.game.map.terrain.wall(pm);
    const edge_m = pm.add(n.mul(0.42 - d));
    return .{ .pos = edge_m.mul(upm), .normal = n };
}

fn stepWallWalker(p: Vec2, tang_ang: f32, cw: bool) ?struct { pos: Vec2, tang: f32 } {
    const upm = c.game.map.unit_per_m;
    const step_u = r_wall_step_m * upm;
    const cand = p.add(Vec2.fromAngle(tang_ang).mul(step_u));
    const pm = cand.mul(1.0 / upm);
    if (pm.x < 1.0 or pm.y < 1.0 or pm.x >= c.game.map.terrain.size - 1.0 or pm.y >= c.game.map.terrain.size - 1.0) return null;
    if (@abs(c.game.map.terrain.wall(pm)) > 1.8) return null;
    const proj = projectWallEdge(cand);
    const next_t = if (cw) Vec2{ .x = proj.normal.y, .y = -proj.normal.x } else Vec2{ .x = -proj.normal.y, .y = proj.normal.x };
    if (next_t.dot(Vec2.fromAngle(tang_ang)) < -0.25) return null;
    return .{ .pos = proj.pos, .tang = next_t.angle() };
}

fn hasMarker(g: *const Game, tgt: Entity, src: Entity, val: f32) bool {
    const bf = g.w.get(tgt, .buffs) orelse return false;
    for (bf.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.05) return true;
    }
    return false;
}

fn addMarker(g: *Game, tgt: Entity, src: Entity, val: f32, dur: f32) void {
    if (g.w.get(tgt, .buffs)) |bf| {
        bf.add(.{ .kind = .stats, .value = val, .time = dur, .src = src });
    }
}

fn clearVisualProj(g: *Game, src: Entity, slot: u8) void {
    var pq = g.w.query(&.{ .proj });
    while (pq.next()) |r| {
        const pr = r.get(.proj);
        if (pr.src.eql(src) and pr.vfx_slot == slot) g.w.kill(r.e);
    }
}

fn insideBrushField(g: *const Game, e: Entity, p: Vec2) bool {
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e) or f.slot != 0) continue;
        if (f.shape == .segment and Vec2.segDist(p, f.p, f.p2) <= f.half_width + 30.0) return true;
    }
    return false;
}

fn clearStealth(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[idx_brush_t] <= 0) return;
    d.f[idx_brush_t] = 0;
    if (g.w.get(e, .unit)) |u| if (u.stealth == .invisible) {
        u.stealth = .none;
    };
    if (g.w.get(e, .buffs)) |b| b.remove(.ms);
}

fn detonateQAt(g: *Game, e: Entity, h: *comp.Hero, elem: u8, det_p: Vec2, dir_ang: f32) void {
    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const a = &def.abilities[0];
    const rk = @as(f32, @floatFromInt(h.rank[0] -| 1));
    const bad = bonusAd(h, st.*);
    const q_dmg = 70.0 + 30.0 * rk + 0.85 * bad;
    const d = c.dyn(h);
    const dir = Vec2.fromAngle(dir_ang);

    var hit_list: [32]Entity = @splat(.none);
    var hit_n: usize = 0;
    const c_hits = c.effect.queryCircle(g, e, u.team, det_p, 190.0, .{});
    for (c_hits.slice()) |tgt| {
        hit_list[hit_n] = tgt;
        hit_n += 1;
    }
    const r_hits = c.effect.queryRect(g, e, u.team, det_p, dir_ang, 220.0, 95.0, .{});
    for (r_hits.slice()) |tgt| {
        const seen = for (hit_list[0..hit_n]) |prev| {
            if (prev.eql(tgt)) break true;
        } else false;
        if (!seen and hit_n < hit_list.len) {
            hit_list[hit_n] = tgt;
            hit_n += 1;
        }
    }

    for (hit_list[0..hit_n]) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt)) continue;
        var hit_dmg = q_dmg;
        if (elem == elem_rock) {
            if (g.w.get(tgt, .health)) |thp| {
                if (thp.hp < thp.max * 0.50) hit_dmg *= 1.60;
            }
        }
        g.hit(.{ .src = e, .dst = tgt, .amount = hit_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style, .variant = elem });
        if (elem == elem_ice) {
            _ = c.effect.applyCc(g, e, tgt, .root, 0.5, 1);
            _ = c.effect.applyCc(g, e, tgt, .slow, 1.0, 0.20);
        }
    }

    if (elem == elem_ice) {
        g.emit(.{ .area = .{ .p = det_p, .dir = dir_ang, .radius = 190, .a = a, .src = e, .variant = 11 } });
        g.emit(.{ .area = .{ .p = det_p.add(dir.mul(155)), .dir = dir_ang, .radius = 170, .a = a, .src = e, .variant = 14 } });
    } else if (elem == elem_rock) {
        g.emit(.{ .area = .{ .p = det_p, .dir = dir_ang, .radius = 200, .a = a, .src = e, .variant = 12 } });
    } else if (elem == elem_brush) {
        g.fields.clearSlot(g, e, 0);
        const start_p = d.pt[3];
        const end_p = start_p.add(dir.mul(q_brush_len));
        if (g.fields.spawnGroundZone(e, u.team, start_p, q_brush_hw, q_brush_dur, 0, 0, .physical)) |fidx| {
            g.fields.list[fidx].shape = .segment;
            g.fields.list[fidx].p = start_p;
            g.fields.list[fidx].p2 = end_p;
            g.fields.list[fidx].half_width = q_brush_hw;
            g.fields.list[fidx].dir = dir_ang;
            g.fields.list[fidx].slot = 0;
            g.fields.list[fidx].grid_rows = 4;
            g.fields.list[fidx].grid_cols = 3;
            g.fields.list[fidx].grid_wave_dur = 0.22;
        }
        if (insideBrushField(g, e, c.posOf(g, e))) {
            u.stealth = .invisible;
            u.reveal = 0;
            d.f[idx_brush_t] = q_brush_dur;
            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .ms, .value = 0.20, .time = q_brush_dur });
        }
        g.emit(.{ .area = .{ .p = det_p, .dir = dir_ang, .radius = 180, .a = a, .src = e, .variant = 13 } });
    }
}

fn detonateRAt(g: *Game, e: Entity, h: *comp.Hero, center: Vec2, radius: f32) void {
    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const a = &def.abilities[3];
    const rk = @as(f32, @floatFromInt(h.rank[3] -| 1));
    const bad = bonusAd(h, st.*);
    const base_r_dmg = 100.0 + 100.0 * rk + 1.25 * bad;
    const stun_dur = 0.50 + 0.25 * rk;

    const hits = c.effect.queryCircle(g, e, u.team, center, radius, .{});
    for (hits.slice()) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt) or hasMarker(g, tgt, e, mark_r_hit)) continue;
        addMarker(g, tgt, e, mark_r_hit, 1.2);
        const max_hp = if (g.w.get(tgt, .health)) |thp| thp.max else 0;
        const dmg = base_r_dmg + max_hp * 0.10;
        g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
        _ = c.effect.applyCc(g, e, tgt, .stun, stun_dur, 1);
    }
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return slot == 0 and c.dynConst(h).u[idx_eq_window] == 1;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[idx_elem] != elem_none and h.rank[1] > 0) {
        const rk = @as(f32, @floatFromInt(h.rank[1] -| 1));
        s.as_pct += 0.05 + 0.05 * rk;
        s.ms *= 1.0 + 0.03 + 0.02 * rk;
    }
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (slot != 0) clearStealth(g, e, h);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = g.w.get(e, .stats).?.*;
    var mod: c.kit_api.BasicAttackMod = .{};
    if (d.u[idx_elem] != elem_none and h.rank[1] > 0) {
        const rk = @as(f32, @floatFromInt(h.rank[1] -| 1));
        mod.magic_bonus = 8.0 + 14.0 * rk + 0.10 * bonusAd(h, st) + 0.45 * st.ap;
    }
    if (g.w.get(target, .unit)) |tu| {
        if (!tu.kind.structure() and isPassiveReady(h, target)) {
            mod.extra_phys = passiveDmg(h, st);
        }
    }
    return mod;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    clearStealth(g, e, h);
    if (g.w.get(target, .unit)) |tu| {
        if (!tu.kind.structure() and isPassiveReady(h, target)) {
            markPassiveUsed(h, target);
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    if (isPassiveReady(h, dst)) {
        markPassiveUsed(h, dst);
        const st = g.w.get(src, .stats).?.*;
        g.hit(.{ .src = src, .dst = dst, .amount = passiveDmg(h, st), .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
    }
}

fn tickTelegraphs(g: *Game, e: Entity, h: *comp.Hero, u: *const comp.Unit, pos: Vec2) void {
    _ = e;
    const d = c.dyn(h);
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (d.u[idx_telegraph] == 0) {
            d.u[idx_telegraph] = 1;
            const cdir = c.dirTo(pos, h.cast.at);
            if (h.cast.slot == 0) {
                const range: f32 = if (d.u[idx_elem] == elem_none) q_base_range else q_elem_range;
                const hw: f32 = if (d.u[idx_elem] == elem_none) 75.0 else 85.0;
                g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = range, .width = hw, .dir = cdir.angle(), .to = pos.add(cdir.mul(range)), .team = u.team, .color = elemColor(d.u[idx_elem]) });
            } else if (h.cast.slot == 3) {
                g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = r_range, .width = r_wave_hw, .dir = cdir.angle(), .to = pos.add(cdir.mul(r_range)), .team = u.team, .color = style.gold });
            }
        }
    } else {
        d.u[idx_telegraph] = 0;
    }
}

fn tickQFlight(g: *Game, e: Entity, h: *comp.Hero, u: *const comp.Unit) void {
    const d = c.dyn(h);
    if (d.u[idx_q_flight] == 0) return;
    const elem = d.u[idx_q_flight];
    const prev_p = d.pt[0];
    const step = @min(q_proj_speed * c.dt, d.f[idx_q_left]);
    const dir = Vec2.fromAngle(d.f[idx_q_dir]);
    const next_p = prev_p.add(dir.mul(step));
    d.pt[0] = next_p;
    d.f[idx_q_left] = @max(0.0, d.f[idx_q_left] - step);

    var hit_p: ?Vec2 = null;
    var best_d: f32 = std.math.floatMax(f32);
    var uq = g.w.query(&.{ .unit, .pos, .health });
    while (uq.next()) |ur| {
        const tu = ur.get(.unit);
        if (tu.kind.structure() or !g.targetable(ur.e, u.team) or c.kits.realmIsolated(g, e, ur.e)) continue;
        const tp = ur.get(.pos).p;
        if (Vec2.segDist(tp, prev_p, next_p) <= 85.0 + tu.radius) {
            const pd = tp.sub(prev_p).dot(dir);
            if (pd < best_d) {
                best_d = pd;
                hit_p = tp;
            }
        }
    }

    if (hit_p != null or d.f[idx_q_left] <= 0.01) {
        const det_p = hit_p orelse next_p;
        d.u[idx_q_flight] = 0;
        clearVisualProj(g, e, 0);
        detonateQAt(g, e, h, elem, det_p, d.f[idx_q_dir]);
    }
}

fn tickRWave(g: *Game, e: Entity, h: *comp.Hero, u: *const comp.Unit) void {
    const d = c.dyn(h);
    if (d.u[idx_r_wave] == 0) return;
    const a = &def.abilities[3];
    const prev_p = d.pt[1];
    const step = @min(r_wave_speed * c.dt, d.f[idx_r_left]);
    const dir = Vec2.fromAngle(d.f[idx_r_dir]);
    const perp = Vec2.init(-dir.y, dir.x);
    const next_p = prev_p.add(dir.mul(step));
    d.pt[1] = next_p;
    d.f[idx_r_left] = @max(0.0, d.f[idx_r_left] - step);

    // Knockback enemies swept by advancing wind wave (once per target).
    const pushed = c.effect.queryRect(g, e, u.team, prev_p, d.f[idx_r_dir], step + 70.0, r_wave_hw, .{});
    for (pushed.slice()) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt) or hasMarker(g, tgt, e, mark_r_push)) continue;
        addMarker(g, tgt, e, mark_r_push, 0.7);
        c.effect.displaceUnit(g, tgt, prev_p.sub(dir.mul(150.0)), 260.0);
    }

    // Check river, brush, and wall across the leading edge.
    var wall_hit: ?Vec2 = null;
    var env_emitted = false;
    for ([3]f32{ 0, -110, 110 }) |lat| {
        const sp = next_p.add(perp.mul(lat));
        const sp_m = sp.mul(1.0 / c.game.map.unit_per_m);
        if (c.game.map.terrain.wall(sp_m) <= 0.70) {
            wall_hit = sp;
            break;
        }
        if (c.game.map.terrain.water(sp_m) <= 0.35) {
            detonateRAt(g, e, h, sp, 260.0);
            if (d.u[idx_r_steps] == 0 and !env_emitted) {
                g.emit(.{ .area = .{ .p = sp, .dir = d.f[idx_r_dir], .radius = 240, .a = a, .src = e, .variant = 3 } });
                env_emitted = true;
            }
        } else if (c.game.map.terrain.brushAt(sp_m) != 0 or c.game.map.terrain.brush(sp_m) <= 0.35) {
            detonateRAt(g, e, h, sp, 260.0);
            if (d.u[idx_r_steps] == 0 and !env_emitted) {
                g.emit(.{ .area = .{ .p = sp, .dir = d.f[idx_r_dir], .radius = 240, .a = a, .src = e, .variant = 4 } });
                env_emitted = true;
            }
        }
    }
    if (env_emitted) {
        d.u[idx_r_steps] = 4;
    } else {
        d.u[idx_r_steps] -|= 1;
    }

    if (wall_hit) |wp| {
        const edge = projectWallEdge(wp);
        const tang_cw = Vec2{ .x = edge.normal.y, .y = -edge.normal.x };
        const tang_ccw = Vec2{ .x = -edge.normal.y, .y = edge.normal.x };
        d.u[idx_r_wave] = 0;
        d.u[idx_r_shock] = 1;
        d.u[idx_r_steps] = r_wall_steps_max;
        d.pt[1] = edge.pos;
        d.pt[2] = edge.pos;
        d.f[idx_r_dir] = tang_cw.angle();
        d.f[idx_r_left] = tang_ccw.angle();
        d.f[idx_r_step_acc] = r_wall_step_dt;
        clearVisualProj(g, e, 3);
        detonateRAt(g, e, h, edge.pos, 300.0);
        g.emit(.{ .area = .{ .p = edge.pos, .dir = tang_cw.angle(), .radius = 260, .a = a, .src = e, .variant = 2 } });
        return;
    }

    if (d.f[idx_r_left] <= 0.01) {
        d.u[idx_r_wave] = 0;
        clearVisualProj(g, e, 3);
    }
}

fn tickRShock(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[idx_r_shock] == 0) return;
    d.f[idx_r_step_acc] -= c.dt;
    if (d.f[idx_r_step_acc] > 0) return;
    d.f[idx_r_step_acc] = r_wall_step_dt;

    const a = &def.abilities[3];
    var any_step = false;
    if (stepWallWalker(d.pt[1], d.f[idx_r_dir], true)) |cw| {
        d.pt[1] = cw.pos;
        d.f[idx_r_dir] = cw.tang;
        detonateRAt(g, e, h, cw.pos, 280.0);
        g.emit(.{ .area = .{ .p = cw.pos, .dir = cw.tang, .radius = 250, .a = a, .src = e, .variant = 5 } });
        any_step = true;
    }
    if (stepWallWalker(d.pt[2], d.f[idx_r_left], false)) |ccw| {
        d.pt[2] = ccw.pos;
        d.f[idx_r_left] = ccw.tang;
        detonateRAt(g, e, h, ccw.pos, 280.0);
        g.emit(.{ .area = .{ .p = ccw.pos, .dir = ccw.tang, .radius = 250, .a = a, .src = e, .variant = 5 } });
        any_step = true;
    }

    d.u[idx_r_steps] -|= 1;
    const met = d.u[idx_r_steps] < r_wall_steps_max - 2 and d.pt[1].dist(d.pt[2]) < 160.0;
    if (!any_step or d.u[idx_r_steps] == 0 or met) {
        d.u[idx_r_shock] = 0;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = c.posOf(g, e);

    for (d.f[0..3]) |*t| {
        if (t.* > 0) t.* = @max(0.0, t.* - c.dt);
    }

    tickTelegraphs(g, e, h, u, pos);
    tickQFlight(g, e, h, u);
    tickRWave(g, e, h, u);
    tickRShock(g, e, h);

    if (d.u[idx_e_pending] == 1) {
        d.f[idx_e_timer] -= c.dt;
        const tgt = d.ent[3];
        const mv = g.w.get(e, .mover).?;
        const reached = if (!tgt.isNone() and g.aliveUnit(tgt) != null)
            pos.dist(c.posOf(g, tgt)) <= 145.0
        else
            true;
        if (reached or mv.dash_t <= 0 or d.f[idx_e_timer] <= 0) {
            d.u[idx_e_pending] = 0;
            if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
                const a = &def.abilities[2];
                const st = g.w.get(e, .stats).?.*;
                const rk = @as(f32, @floatFromInt(h.rank[2] -| 1));
                const e_dmg = 50.0 + 40.0 * rk + 0.50 * bonusAd(h, st);
                const tp = c.posOf(g, tgt);
                const slash_dir = if (g.w.get(e, .pos)) |ep| ep.face else c.dirTo(pos, tp).angle();
                g.hit(.{ .src = e, .dst = tgt, .amount = e_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                g.emit(.{ .area = .{ .p = tp, .dir = slash_dir, .radius = 165, .a = a, .src = e, .variant = 0 } });
            }
        }
    }

    if (d.f[idx_brush_t] > 0) {
        d.f[idx_brush_t] = @max(0.0, d.f[idx_brush_t] - c.dt);
        if (d.f[idx_brush_t] <= 0 or !insideBrushField(g, e, pos) or u.stealth != .invisible) {
            clearStealth(g, e, h);
        }
    }

    if (d.f[idx_eq_timer] > 0) {
        d.f[idx_eq_timer] = @max(0.0, d.f[idx_eq_timer] - c.dt);
        if (d.f[idx_eq_timer] <= 0) {
            d.u[idx_eq_window] = 0;
            d.ent[3] = .none;
        }
    }

    if (d.u[idx_elem] != elem_none and nearMatchingTerrain(pos, d.u[idx_elem])) {
        if (g.w.get(e, .buffs)) |b| {
            const rk = @as(f32, @floatFromInt(h.rank[1] -| 1));
            b.add(.{ .kind = .ms, .value = 0.05 + 0.02 * rk, .time = 0.25 });
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?;
    const a = ctx.spell.def;
    const rk = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
    const bad = bonusAd(h, ctx.stats);

    switch (ctx.slot) {
        0 => {
            var aim_p = ctx.cursor;
            if (d.u[idx_eq_window] == 1 and !d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
                aim_p = c.posOf(g, d.ent[3]);
            }
            const dir = c.dirTo(pos.p, aim_p);
            pos.face = dir.angle();
            const elem = d.u[idx_elem];
            d.u[idx_elem] = elem_none;
            clearStealth(g, e, h);

            if (elem == elem_none) {
                const q_dmg = 70.0 + 30.0 * rk + 0.85 * bad;
                const targets = c.effect.queryRect(g, e, u.team, pos.p, dir.angle(), q_base_range, 75.0, .{});
                for (targets.slice()) |tgt| {
                    if (c.kits.realmIsolated(g, e, tgt)) continue;
                    g.hit(.{ .src = e, .dst = tgt, .amount = q_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                }
                g.emit(.{ .area = .{ .p = pos.p.add(dir.mul(q_base_range * 0.45)), .dir = dir.angle(), .radius = 160, .a = a, .src = e, .variant = 0 } });
            } else {
                g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = 165, .a = a, .src = e, .variant = elem } });
                clearVisualProj(g, e, 0);
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos.p.add(dir.mul(u.radius)),
                    .dir = dir,
                    .speed = q_proj_speed,
                    .range = q_elem_range,
                    .width = 85.0,
                    .dmg = 0,
                    .ability = a,
                    .no_collide = true,
                    .blockable = true,
                    .reflectable = false,
                    .vfx_slot = 0,
                    .vfx_variant = elem,
                });
                d.u[idx_q_flight] = elem;
                d.pt[0] = pos.p;
                d.pt[3] = pos.p;
                d.f[idx_q_dir] = dir.angle();
                d.f[idx_q_left] = q_elem_range;
            }
        },
        1 => {
            const pick = pickElement(pos.p, ctx.cursor);
            if (pick.elem != d.u[idx_elem]) resetPassiveAll(h);
            d.u[idx_elem] = pick.elem;
            h.cd[0] = 0;
            const dash_dir = c.dirTo(pos.p, ctx.cursor);
            pos.face = dash_dir.angle();
            _ = c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = w_dash_range, .speed = 1350, .wall_mode = .cross_if_landable });
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnTether(e, e, u.team, pick.grab_p, w_grab_range + 400, 0.18, 0, .magic)) |fidx| {
                g.fields.list[fidx].slot = 1;
                g.fields.list[fidx].resolve_pull = false;
                g.fields.list[fidx].static_target = true;
            }
            g.emit(.{ .area = .{ .p = pick.grab_p, .dir = c.dirTo(pick.grab_p, pos.p).angle(), .radius = 130, .a = a, .src = e, .variant = 10 + pick.elem } });
            g.emit(.{ .area = .{ .p = pos.p, .dir = dash_dir.angle(), .radius = 175, .a = a, .src = e, .variant = pick.elem } });
        },
        2 => {
            const hero_t = c.nearestHero(g, e, ctx.cursor, 400);
            const tgt = if (!hero_t.isNone() and c.posOf(g, hero_t).dist(pos.p) <= e_dash_range)
                hero_t
            else blk: {
                const any_t = c.nearestEnemy(g, e, ctx.cursor, 400);
                if (!any_t.isNone() and c.posOf(g, any_t).dist(pos.p) <= e_dash_range) break :blk any_t;
                break :blk c.nearestEnemy(g, e, pos.p, e_dash_range);
            };
            const dest = if (!tgt.isNone()) c.posOf(g, tgt) else ctx.cursor;
            const dir = c.dirTo(pos.p, dest);
            pos.face = dir.angle();
            const dash_end = pos.p.add(dir.mul(e_dash_range));
            d.ent[3] = tgt;
            d.u[idx_eq_window] = 1;
            d.f[idx_eq_timer] = 0.55;
            _ = c.effect.dashUnit(g, e, .{ .cursor = dash_end, .range = e_dash_range, .speed = e_dash_speed, .wall_mode = .cross_if_landable });
            if (!tgt.isNone()) {
                d.u[idx_e_pending] = 1;
                d.f[idx_e_timer] = 0.42;
            }
        },
        3 => {
            const dir = c.dirTo(pos.p, ctx.cursor);
            pos.face = dir.angle();
            g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = 220, .a = a, .src = e, .variant = 1 } });
            clearVisualProj(g, e, 3);
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = pos.p.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = r_wave_speed,
                .range = r_range,
                .width = r_wave_hw,
                .dmg = 0,
                .ability = a,
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .vfx_slot = 3,
                .vfx_variant = 0,
            });
            d.u[idx_r_wave] = 1;
            d.u[idx_r_shock] = 0;
            d.u[idx_r_steps] = 0;
            d.pt[1] = pos.p;
            d.f[idx_r_dir] = dir.angle();
            d.f[idx_r_left] = r_range;
        },
        else => {},
    }
}

test "qiyana W grabs element and resets passive/Q, Q applies element effect, R detonates on terrain" {
    const g = try c.testDuel(.qiyana);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    // Base Q emits telegraph_rect during 0.25s windup and hits target
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.12);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);

    c.runSim(g, 0.30);
    const hp1 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp1 < hp0);
    try std.testing.expect(g.w.get(p, .hero).?.cd[0] > 0);

    // River point near mid-top river (~6200, 8200) -> Ice element resets Q CD & spawns slot-1 tether
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6200, .y = 8200 } } });
    c.runSim(g, 0.30);
    try std.testing.expectEqual(@as(f32, 0), g.w.get(p, .hero).?.cd[0]);
    try std.testing.expect(c.dyn(g.w.get(p, .hero).?).u[idx_elem] != elem_none);

    // Elemental Ice Q throws projectile & detonates on foe
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.72);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp1);

    // E dashes through foe and damages on arrival
    const hp_pre_e = g.w.get(foe, .health).?.hp;
    g.teleport(p, .{ .x = 6500, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_pre_e);

    // R in open lane (no terrain within 875u) knocks back without detonating
    g.teleport(p, .{ .x = 5600, .y = 5600 });
    g.teleport(foe, .{ .x = 5800, .y = 5800 });
    g.w.get(foe, .health).?.hp = g.w.get(foe, .health).?.max;
    const hp_open = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6200, .y = 6200 } } });
    c.runSim(g, 0.75);
    try std.testing.expectEqual(hp_open, g.w.get(foe, .health).?.hp);
    g.w.get(p, .hero).?.cd[3] = 0;
    g.w.get(p, .hero).?.mp = 375;

    // R near mid-lane wall (~6850, 6050) emits telegraph_rect, launches wave, and propagates wall shockwave
    g.teleport(p, .{ .x = 6900, .y = 6600 });
    g.teleport(foe, .{ .x = 6880, .y = 6350 });
    const hp2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6850, .y = 6050 } } });
    c.runSim(g, 0.12);
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_rect and r.get(.fx).radius == r_range) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);

    c.runSim(g, 0.85);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp2);
}

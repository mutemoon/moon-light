const c = @import("common.zig");

const K = .{ .none = @as(u8, 0), .ice = @as(u8, 1), .rock = @as(u8, 2), .brush = @as(u8, 3), .p_cd = @as(f32, 25.0), .q_windup = @as(f32, 0.25), .q_base = @as(f32, 525), .q_elem = @as(f32, 750), .q_spd = @as(f32, 1750), .b_dur = @as(f32, 3.5), .b_len = @as(f32, 580), .b_hw = @as(f32, 160), .w_grab = @as(f32, 1100), .w_dash = @as(f32, 300), .e_range = @as(f32, 650), .e_spd = @as(f32, 1650), .r_windup = @as(f32, 0.25), .r_range = @as(f32, 875), .r_spd = @as(f32, 2100), .r_hw = @as(f32, 140), .r_step_m = @as(f32, 1.55), .r_dt = @as(f32, 0.045), .r_max = @as(u8, 10), .mark_push = @as(f32, 76.0), .mark_hit = @as(f32, 77.0) };

pub const def: c.data.HeroDef = .{
    .name = "奇亚娜",
    .title = "元素女皇",
    .role = "刺客",
    .lore = "伊绪塔尔元素秘术的大师，将河流、岩石与草木纳于其帝国意志之中。",
    .passive = .{ "皇家特权", "对每个敌人的首次普攻或技能造成额外物理伤害；获取新元素会重置此冷却时间。" },
    .base = .{ .hp = 590, .mp = 375, .hp_regen = 1.2, .mp_regen = 1.6, .ad = 66, .armor = 31, .mr = 32, .attack_speed = 0.688, .ms = 335, .range = 150 },
    .per = .{ .hp = 124, .mp = 50, .hp_regen = 0.18, .mp_regen = 0.14, .ad = 3.1, .armor = 4.7, .mr = 2.05, .as_pct = 0.021 },
    .projectile_speed = 0,
    .visual_base = .ash,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .black_cleaver, .deaths_dance },
    .abilities = .{
        .{ .name = "伊绪塔尔之锋", .desc = "向前挥斩，释放所持元素：冰冻可禁锢，岩石对低于50%生命值的敌人斩杀，草木可隐身。", .kind = .special, .style = .arc_slash, .cd = 7, .mana = 35, .dmg = 70, .dmg_per = 30, .ad = 0.85, .dtype = .physical, .range = K.q_elem, .radius = 85, .windup = K.q_windup, .recover = 0.08 },
        .{ .name = "元素塑形", .desc = "突进并从河流(冰)、墙壁(岩)或草木(草)中抽取元素，重置Q并获得攻速、移速及附伤。", .kind = .special, .style = .dash_strike, .cd = 7, .mana = 25, .range = K.w_grab, .speed = 1350, .windup = 0, .recover = 0.05 },
        .{ .name = "天纵之勇", .desc = "穿过一名敌人进行固定距离突进并造成物理伤害；突进期间施放Q会自动锁定目标。", .kind = .special, .style = .dash_strike, .cd = 11, .cd_per = 1, .mana = 40, .dmg = 50, .dmg_per = 40, .ad = 0.50, .dtype = .physical, .range = K.e_range, .speed = K.e_spd, .windup = 0.05, .recover = 0.05 },
        .{ .name = "惊才绝景", .desc = "释放冲击波击退敌人；在墙壁、河流或草木处引爆，造成最大生命值百分比伤害与眩晕。", .kind = .special, .style = .ult_control, .cd = 120, .mana = 100, .dmg = 100, .dmg_per = 100, .ad = 1.25, .dtype = .physical, .range = K.r_range, .radius = 280, .windup = K.r_windup, .recover = 0.1 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const d = c.data.hero(h.kind);
    return @max(0.0, st.ad - (d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}
fn passiveDmg(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return c.effect.levelLerp(h.level, 15, 91) + 0.30 * bonusAd(h, st) + 0.30 * st.ap;
}
fn isPassiveReady(h: *const c.comp.Hero, dst: c.Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| if (d.ent[i].eql(dst) and d.f[i] > 0) return false;
    return true;
}
fn markPassiveUsed(h: *c.comp.Hero, dst: c.Entity) void {
    const d = c.dyn(h);
    var slot: usize = 0;
    var best_t: f32 = 1e9;
    for (0..3) |i| {
        if (d.ent[i].eql(dst)) {
            slot = i;
            break;
        }
        const t = if (d.ent[i].isNone() or d.f[i] <= 0) @as(f32, -1.0) else d.f[i];
        if (t < best_t) {
            best_t = t;
            slot = i;
        }
    }
    d.ent[slot] = dst;
    d.f[slot] = K.p_cd;
}
fn classifyPoint(p: c.Vec2) ?u8 {
    const pm = p.mul(1.0 / c.game.map.unit_per_m);
    if (c.game.map.terrain.brushAt(pm) != 0 or c.game.map.terrain.brush(pm) <= 0.35) return K.brush;
    if (c.game.map.terrain.water(pm) <= 0.35) return K.ice;
    if (c.game.map.terrain.wall(pm) <= 0.85) return K.rock;
    return null;
}
fn nearMatchingTerrain(p: c.Vec2, elem: u8) bool {
    const pm = p.mul(1.0 / c.game.map.unit_per_m);
    return switch (elem) {
        K.ice => c.game.map.terrain.water(pm) <= 1.8,
        K.rock => c.game.map.terrain.wall(pm) <= 2.2,
        K.brush => c.game.map.terrain.brushAt(pm) != 0 or c.game.map.terrain.brush(pm) <= 1.8,
        else => false,
    };
}
fn pickElement(from: c.Vec2, cursor: c.Vec2) struct { elem: u8, grab_p: c.Vec2 } {
    const target_p = from.add(c.dirTo(from, cursor).mul(@min(cursor.sub(from).len(), K.w_grab)));
    if (classifyPoint(target_p)) |el| return .{ .elem = el, .grab_p = target_p };
    for ([2]f32{ 180, 360 }) |rad| for (0..8) |i| {
        const sp = target_p.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * (c.std.math.pi * 0.25)).mul(rad));
        if (classifyPoint(sp)) |el| return .{ .elem = el, .grab_p = sp };
    };
    if (classifyPoint(from)) |el| return .{ .elem = el, .grab_p = from };
    return .{ .elem = K.rock, .grab_p = target_p };
}
fn projectWallEdge(p: c.Vec2) struct { pos: c.Vec2, normal: c.Vec2 } {
    const t = c.game.map.terrain;
    const upm = c.game.map.unit_per_m;
    const pm = p.mul(1.0 / upm);
    const eps: f32 = 0.35;
    const n = (c.Vec2{ .x = t.wall(.{ .x = pm.x + eps, .y = pm.y }) - t.wall(.{ .x = pm.x - eps, .y = pm.y }), .y = t.wall(.{ .x = pm.x, .y = pm.y + eps }) - t.wall(.{ .x = pm.x, .y = pm.y - eps }) }).norm();
    return .{ .pos = pm.add(n.mul(0.42 - t.wall(pm))).mul(upm), .normal = n };
}
fn stepWallWalker(p: c.Vec2, tang_ang: f32, cw: bool) ?struct { pos: c.Vec2, tang: f32 } {
    const upm = c.game.map.unit_per_m;
    const cand = p.add(c.Vec2.fromAngle(tang_ang).mul(K.r_step_m * upm));
    const pm = cand.mul(1.0 / upm);
    if (pm.x < 1.0 or pm.y < 1.0 or pm.x >= c.game.map.terrain.size - 1.0 or pm.y >= c.game.map.terrain.size - 1.0) return null;
    if (@abs(c.game.map.terrain.wall(pm)) > 1.8) return null;
    const proj = projectWallEdge(cand);
    const next_t = if (cw) c.Vec2{ .x = proj.normal.y, .y = -proj.normal.x } else c.Vec2{ .x = -proj.normal.y, .y = proj.normal.x };
    if (next_t.dot(c.Vec2.fromAngle(tang_ang)) < -0.25) return null;
    return .{ .pos = proj.pos, .tang = next_t.angle() };
}
fn hasMarker(g: *const c.Game, tgt: c.Entity, src: c.Entity, val: f32) bool {
    for ((c.buf(g, tgt) orelse return false).list) |bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.05) return true;
    return false;
}
fn clearVisualProj(g: *c.Game, src: c.Entity, slot: u8) void {
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |r| {
        const pr = r.get(.proj);
        if (pr.src.eql(src) and pr.vfx_slot == slot) g.w.kill(r.e);
    }
}
fn insideBrushField(g: *const c.Game, e: c.Entity, p: c.Vec2) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.slot == 0 and f.shape == .segment and c.Vec2.segDist(p, f.p, f.p2) <= f.half_width + 30.0) return true;
    return false;
}
fn clearStealth(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[5] <= 0) return;
    d.f[5] = 0;
    const u = c.unit(g, e);
    if (u != null and u.?.stealth == .invisible) u.?.stealth = .none;
    if (c.buf(g, e)) |b| b.remove(.ms);
}
fn detonateQAt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, elem: u8, det_p: c.Vec2, dir_ang: f32) void {
    const u = c.unit(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    const a = &def.abilities[0];
    const q_dmg = 70.0 + 30.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)) + 0.85 * bonusAd(h, st.*);
    const d = c.dyn(h);
    const dir = c.Vec2.fromAngle(dir_ang);
    var hit_list: [32]c.Entity = @splat(.none);
    var hit_n: usize = 0;
    for ([2]c.effect.TargetList{ c.effect.queryCircle(g, e, u.team, det_p, 190.0, .{}), c.effect.queryRect(g, e, u.team, det_p, dir_ang, 220.0, 95.0, .{}) }) |lst| outer: for (lst.slice()) |tgt| {
        for (hit_list[0..hit_n]) |prev| if (prev.eql(tgt)) continue :outer;
        if (hit_n < hit_list.len) {
            hit_list[hit_n] = tgt;
            hit_n += 1;
        }
    };
    for (hit_list[0..hit_n]) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt)) continue;
        var hit_dmg = q_dmg;
        const thp = if (elem == K.rock) c.hp(g, tgt) else null;
        if (thp != null and thp.?.hp < thp.?.max * 0.50) hit_dmg *= 1.60;
        g.hit(.{ .src = e, .dst = tgt, .amount = hit_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style, .variant = elem });
        if (elem == K.ice) {
            _ = c.applyCc(g, e, tgt, .root, 0.5, 1);
            _ = c.applyCc(g, e, tgt, .slow, 1.0, 0.20);
        }
    }
    if (elem == K.ice) {
        g.emit(.{ .area = .{ .p = det_p, .dir = dir_ang, .radius = 190, .a = a, .src = e, .variant = 11 } });
        g.emit(.{ .area = .{ .p = det_p.add(dir.mul(155)), .dir = dir_ang, .radius = 170, .a = a, .src = e, .variant = 14 } });
    } else if (elem == K.rock) g.emit(.{ .area = .{ .p = det_p, .dir = dir_ang, .radius = 200, .a = a, .src = e, .variant = 12 } }) else if (elem == K.brush) {
        g.fields.clearSlot(g, e, 0);
        const start_p = d.pt[3];
        if (c.spawnZone(g, e, start_p, K.b_hw, K.b_dur, .{ .dtype = .physical, .slot = 0 })) |f| {
            f.shape = .segment;
            f.p2 = start_p.add(dir.mul(K.b_len));
            f.half_width = K.b_hw;
            f.dir = dir_ang;
            f.grid_rows = 4;
            f.grid_cols = 3;
            f.grid_wave_dur = 0.22;
        }
        if (insideBrushField(g, e, c.posOf(g, e))) {
            u.stealth = .invisible;
            u.reveal = 0;
            d.f[5] = K.b_dur;
            c.addBuff(g, e, .{ .kind = .ms, .value = 0.20, .time = K.b_dur });
        }
        g.emit(.{ .area = .{ .p = det_p, .dir = dir_ang, .radius = 180, .a = a, .src = e, .variant = 13 } });
    }
}
fn detonateRAt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2, radius: f32) void {
    const u = c.unit(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    const a = &def.abilities[3];
    const rk: f32 = @floatFromInt(h.rank[3] -| 1);
    const base_r_dmg = 100.0 + 100.0 * rk + 1.25 * bonusAd(h, st.*);
    const stun_dur = 0.50 + 0.25 * rk;
    for (c.effect.queryCircle(g, e, u.team, center, radius, .{}).slice()) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt) or hasMarker(g, tgt, e, K.mark_hit)) continue;
        c.addBuff(g, tgt, .{ .kind = .stats, .value = K.mark_hit, .time = 1.2, .src = e });
        const max_hp = if (c.hp(g, tgt)) |thp| thp.max else 0;
        g.hit(.{ .src = e, .dst = tgt, .amount = base_r_dmg + max_hp * 0.10, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
        _ = c.applyCc(g, e, tgt, .stun, stun_dur, 1);
    }
}
fn tickTelegraphs(g: *c.Game, h: *c.comp.Hero, u: *const c.comp.Unit, pos: c.Vec2) void {
    const d = c.dyn(h);
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (d.u[2] == 0) {
            d.u[2] = 1;
            const cdir = c.dirTo(pos, h.cast.at);
            if (h.cast.slot == 0) {
                const range: f32 = if (d.u[0] == K.none) K.q_base else K.q_elem;
                const col = ([4]c.style.RGB{ c.style.vfx_pal.aqua, c.style.vfx_pal.ice, c.style.vfx_pal.ember, c.style.vfx_pal.venom })[@min(d.u[0], 3)];
                g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = range, .width = if (d.u[0] == K.none) @as(f32, 75.0) else 85.0, .dir = cdir.angle(), .to = pos.add(cdir.mul(range)), .team = u.team, .color = col });
            } else if (h.cast.slot == 3) g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = K.r_range, .width = K.r_hw, .dir = cdir.angle(), .to = pos.add(cdir.mul(K.r_range)), .team = u.team, .color = c.style.gold });
        }
    } else d.u[2] = 0;
}
fn tickQFlight(g: *c.Game, e: c.Entity, h: *c.comp.Hero, u: *const c.comp.Unit) void {
    const d = c.dyn(h);
    if (d.u[3] == 0) return;
    const elem = d.u[3];
    const prev_p = d.pt[0];
    const step = @min(K.q_spd * c.dt, d.f[7]);
    const dir = c.Vec2.fromAngle(d.f[4]);
    const next_p = prev_p.add(dir.mul(step));
    d.pt[0] = next_p;
    d.f[7] = @max(0.0, d.f[7] - step);
    var hit_p: ?c.Vec2 = null;
    var best_d: f32 = c.std.math.floatMax(f32);
    var uq = g.w.query(&.{ .unit, .pos, .health });
    while (uq.next()) |ur| {
        const tu = ur.get(.unit);
        if (tu.kind.structure() or !g.targetable(ur.e, u.team) or c.kits.realmIsolated(g, e, ur.e)) continue;
        const tp = ur.get(.pos).p;
        if (c.Vec2.segDist(tp, prev_p, next_p) <= 85.0 + tu.radius) {
            const pd = tp.sub(prev_p).dot(dir);
            if (pd < best_d) {
                best_d = pd;
                hit_p = tp;
            }
        }
    }
    if (hit_p != null or d.f[7] <= 0.01) {
        d.u[3] = 0;
        clearVisualProj(g, e, 0);
        detonateQAt(g, e, h, elem, hit_p orelse next_p, d.f[4]);
    }
}
fn tickRWave(g: *c.Game, e: c.Entity, h: *c.comp.Hero, u: *const c.comp.Unit) void {
    const d = c.dyn(h);
    if (d.u[4] == 0) return;
    const a = &def.abilities[3];
    const prev_p = d.pt[1];
    const step = @min(K.r_spd * c.dt, d.f[9]);
    const dir = c.Vec2.fromAngle(d.f[8]);
    const perp = c.Vec2.init(-dir.y, dir.x);
    const next_p = prev_p.add(dir.mul(step));
    d.pt[1] = next_p;
    d.f[9] = @max(0.0, d.f[9] - step);
    for (c.effect.queryRect(g, e, u.team, prev_p, d.f[8], step + 70.0, K.r_hw, .{}).slice()) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt) or hasMarker(g, tgt, e, K.mark_push)) continue;
        c.addBuff(g, tgt, .{ .kind = .stats, .value = K.mark_push, .time = 0.7, .src = e });
        c.displaceUnit(g, tgt, prev_p.sub(dir.mul(150.0)), 260.0);
    }
    var wall_hit: ?c.Vec2 = null;
    var env_emitted = false;
    for ([3]f32{ 0, -110, 110 }) |lat| {
        const sp = next_p.add(perp.mul(lat));
        const sp_m = sp.mul(1.0 / c.game.map.unit_per_m);
        if (c.game.map.terrain.wall(sp_m) <= 0.70) {
            wall_hit = sp;
            break;
        }
        const env_var: ?u8 = if (c.game.map.terrain.water(sp_m) <= 0.35) 3 else if (c.game.map.terrain.brushAt(sp_m) != 0 or c.game.map.terrain.brush(sp_m) <= 0.35) 4 else null;
        if (env_var) |v| {
            detonateRAt(g, e, h, sp, 260.0);
            if (d.u[6] == 0 and !env_emitted) {
                g.emit(.{ .area = .{ .p = sp, .dir = d.f[8], .radius = 240, .a = a, .src = e, .variant = v } });
                env_emitted = true;
            }
        }
    }
    if (env_emitted) d.u[6] = 4 else d.u[6] -|= 1;
    if (wall_hit) |wp| {
        const edge = projectWallEdge(wp);
        const tang_cw = c.Vec2{ .x = edge.normal.y, .y = -edge.normal.x };
        const tang_ccw = c.Vec2{ .x = -edge.normal.y, .y = edge.normal.x };
        d.u[4..7].* = .{ 0, 1, K.r_max };
        d.pt[1..3].* = .{ edge.pos, edge.pos };
        d.f[8..11].* = .{ tang_cw.angle(), tang_ccw.angle(), K.r_dt };
        clearVisualProj(g, e, 3);
        detonateRAt(g, e, h, edge.pos, 300.0);
        g.emit(.{ .area = .{ .p = edge.pos, .dir = tang_cw.angle(), .radius = 260, .a = a, .src = e, .variant = 2 } });
        return;
    }
    if (d.f[9] <= 0.01) {
        d.u[4] = 0;
        clearVisualProj(g, e, 3);
    }
}
fn tickRShock(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[5] == 0) return;
    d.f[10] -= c.dt;
    if (d.f[10] > 0) return;
    d.f[10] = K.r_dt;
    const a = &def.abilities[3];
    var any_step = false;
    for ([2]bool{ true, false }) |cw| {
        const pi: usize = if (cw) 1 else 2;
        const fi: usize = if (cw) 8 else 9;
        if (stepWallWalker(d.pt[pi], d.f[fi], cw)) |st| {
            d.pt[pi] = st.pos;
            d.f[fi] = st.tang;
            detonateRAt(g, e, h, st.pos, 280.0);
            g.emit(.{ .area = .{ .p = st.pos, .dir = st.tang, .radius = 250, .a = a, .src = e, .variant = 5 } });
            any_step = true;
        }
    }
    d.u[6] -|= 1;
    if (!any_step or d.u[6] == 0 or (d.u[6] < K.r_max - 2 and d.pt[1].dist(d.pt[2]) < 160.0)) d.u[5] = 0;
}

pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 and c.dynConst(h).u[1] == 1;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).u[0] != K.none and h.rank[1] > 0) {
        const rk: f32 = @floatFromInt(h.rank[1] -| 1);
        s.as_pct += 0.05 + 0.05 * rk;
        s.ms *= 1.0 + 0.03 + 0.02 * rk;
    }
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 0) clearStealth(g, e, h);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const st = c.st(g, e).?.*;
    var mod: c.kit_api.BasicAttackMod = .{};
    if (c.dynConst(h).u[0] != K.none and h.rank[1] > 0) mod.magic_bonus = 8.0 + 14.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)) + 0.10 * bonusAd(h, st) + 0.45 * st.ap;
    const tu = c.unit(g, target);
    if (tu != null and !tu.?.kind.structure() and isPassiveReady(h, target)) mod.extra_phys = passiveDmg(h, st);
    return mod;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    clearStealth(g, e, h);
    if (c.unit(g, target)) |tu| if (!tu.kind.structure() and isPassiveReady(h, target)) markPassiveUsed(h, target);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    if (isPassiveReady(h, dst)) {
        markPassiveUsed(h, dst);
        g.hit(.{ .src = src, .dst = dst, .amount = passiveDmg(h, c.st(g, src).?.*), .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const pos = c.posOf(g, e);
    for (d.f[0..3]) |*t| c.tickDown(t, c.dt);
    tickTelegraphs(g, h, u, pos);
    tickQFlight(g, e, h, u);
    tickRWave(g, e, h, u);
    tickRShock(g, e, h);
    if (d.u[7] == 1) {
        d.f[3] -= c.dt;
        const tgt = d.ent[3];
        const alive = !tgt.isNone() and g.aliveUnit(tgt) != null;
        const mv = c.mov(g, e).?;
        const reached = if (alive) pos.dist(c.posOf(g, tgt)) <= 145.0 else true;
        if (reached or mv.dash_t <= 0 or d.f[3] <= 0) {
            d.u[7] = 0;
            if (alive) {
                const a = &def.abilities[2];
                const tp = c.posOf(g, tgt);
                g.hit(.{ .src = e, .dst = tgt, .amount = 50.0 + 40.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)) + 0.50 * bonusAd(h, c.st(g, e).?.*), .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                g.emit(.{ .area = .{ .p = tp, .dir = if (c.pos(g, e)) |ep| ep.face else c.dirTo(pos, tp).angle(), .radius = 165, .a = a, .src = e, .variant = 0 } });
            }
        }
    }
    if (d.f[5] > 0) {
        c.tickDown(&d.f[5], c.dt);
        if (d.f[5] <= 0 or !insideBrushField(g, e, pos) or u.stealth != .invisible) clearStealth(g, e, h);
    }
    if (c.tickWindow(&d.f[6])) {
        d.u[1] = 0;
        d.ent[3] = .none;
    }
    if (d.u[0] != K.none and nearMatchingTerrain(pos, d.u[0])) c.addBuff(g, e, .{ .kind = .ms, .value = 0.05 + 0.02 * @as(f32, @floatFromInt(h.rank[1] -| 1)), .time = 0.25 });
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const pos = c.pos(g, e).?;
    const a = ctx.spell.def;
    switch (ctx.slot) {
        0 => {
            var aim_p = ctx.cursor;
            if (d.u[1] == 1 and !d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) aim_p = c.posOf(g, d.ent[3]);
            const dir = c.dirTo(pos.p, aim_p);
            pos.face = dir.angle();
            const elem = d.u[0];
            d.u[0] = K.none;
            clearStealth(g, e, h);
            if (elem == K.none) {
                const q_dmg = 70.0 + 30.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.85 * bonusAd(h, ctx.stats);
                for (c.effect.queryRect(g, e, u.team, pos.p, dir.angle(), K.q_base, 75.0, .{}).slice()) |tgt| {
                    if (c.kits.realmIsolated(g, e, tgt)) continue;
                    g.hit(.{ .src = e, .dst = tgt, .amount = q_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                }
                g.emit(.{ .area = .{ .p = pos.p.add(dir.mul(K.q_base * 0.45)), .dir = dir.angle(), .radius = 160, .a = a, .src = e, .variant = 0 } });
            } else {
                g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = 165, .a = a, .src = e, .variant = elem } });
                clearVisualProj(g, e, 0);
                _ = c.spawnLinear(g, e, aim_p, a, 0, .{ .start = pos.p.add(dir.mul(u.radius)), .dir = dir, .speed = K.q_spd, .range = K.q_elem, .width = 85.0, .dtype = .magic, .color = c.style.moon, .no_collide = true, .reflectable = false, .vfx_slot = 0, .vfx_variant = elem });
                d.u[3] = elem;
                d.pt[0] = pos.p;
                d.pt[3] = pos.p;
                d.f[4] = dir.angle();
                d.f[7] = K.q_elem;
            }
        },
        1 => {
            const pick = pickElement(pos.p, ctx.cursor);
            if (pick.elem != d.u[0]) {
                d.ent[0..3].* = @splat(.none);
                d.f[0..3].* = .{ 0, 0, 0 };
            }
            d.u[0] = pick.elem;
            h.cd[0] = 0;
            const dash_dir = c.dirTo(pos.p, ctx.cursor);
            pos.face = dash_dir.angle();
            _ = c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = K.w_dash, .speed = 1350, .wall_mode = .cross_if_landable });
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnTether(e, e, u.team, pick.grab_p, K.w_grab + 400, 0.18, 0, .magic)) |fidx| {
                g.fields.list[fidx].slot = 1;
                g.fields.list[fidx].resolve_pull = false;
                g.fields.list[fidx].static_target = true;
            }
            g.emit(.{ .area = .{ .p = pick.grab_p, .dir = c.dirTo(pick.grab_p, pos.p).angle(), .radius = 130, .a = a, .src = e, .variant = 10 + pick.elem } });
            g.emit(.{ .area = .{ .p = pos.p, .dir = dash_dir.angle(), .radius = 175, .a = a, .src = e, .variant = pick.elem } });
        },
        2 => {
            const hero_t = c.nearestHero(g, e, ctx.cursor, 400);
            const tgt = if (!hero_t.isNone() and c.posOf(g, hero_t).dist(pos.p) <= K.e_range) hero_t else blk: {
                const any_t = c.nearestEnemy(g, e, ctx.cursor, 400);
                break :blk if (!any_t.isNone() and c.posOf(g, any_t).dist(pos.p) <= K.e_range) any_t else c.nearestEnemy(g, e, pos.p, K.e_range);
            };
            const dir = c.dirTo(pos.p, if (!tgt.isNone()) c.posOf(g, tgt) else ctx.cursor);
            pos.face = dir.angle();
            d.ent[3] = tgt;
            d.u[1] = 1;
            d.f[6] = 0.55;
            _ = c.dashUnit(g, e, .{ .cursor = pos.p.add(dir.mul(K.e_range)), .range = K.e_range, .speed = K.e_spd, .wall_mode = .cross_if_landable });
            if (!tgt.isNone()) {
                d.u[7] = 1;
                d.f[3] = 0.42;
            }
        },
        3 => {
            const dir = c.dirTo(pos.p, ctx.cursor);
            pos.face = dir.angle();
            g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = 220, .a = a, .src = e, .variant = 1 } });
            clearVisualProj(g, e, 3);
            _ = c.spawnLinear(g, e, ctx.cursor, a, 0, .{ .start = pos.p.add(dir.mul(u.radius)), .dir = dir, .speed = K.r_spd, .range = K.r_range, .width = K.r_hw, .dtype = .magic, .color = c.style.moon, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 3, .vfx_variant = 0 });
            d.u[4..7].* = .{ 1, 0, 0 };
            d.pt[1] = pos.p;
            d.f[8..10].* = .{ dir.angle(), K.r_range };
        },
        else => {},
    }
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "qiyana W grabs element and resets passive/Q, Q applies element effect, R detonates on terrain" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.qiyana);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    r.foeAt(6700, 7000);
    const hp0 = r.foeHp(r.foe);
    castRun(&r, 0, r.foePos(), 0.12);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.30);
    const hp1 = r.foeHp(r.foe);
    try expect(hp1 < hp0 and h.cd[0] > 0);
    castRun(&r, 1, .{ .x = 6200, .y = 8200 }, 0.30);
    try expect(h.cd[0] == 0 and c.dyn(h).u[0] != K.none);
    r.foeAt(6800, 7000);
    castRun(&r, 0, r.foePos(), 0.72);
    try expect(r.foeHp(r.foe) < hp1);
    const hp_pre_e = r.foeHp(r.foe);
    r.meAt(6500, 7000);
    castRun(&r, 2, r.foePos(), 0.45);
    try expect(r.foeHp(r.foe) < hp_pre_e);
    r.meAt(5600, 5600);
    r.foeAt(5800, 5800);
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max;
    const hp_open = fhp.hp;
    castRun(&r, 3, .{ .x = 6200, .y = 6200 }, 0.75);
    try expect(hp_open == fhp.hp);
    h.cd[3] = 0;
    h.mp = 375;
    r.meAt(6900, 6600);
    r.foeAt(6880, 6350);
    const hp2 = fhp.hp;
    castRun(&r, 3, .{ .x = 6850, .y = 6050 }, 0.12);
    try expect(blk: {
        var fq = r.g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == K.r_range) break :blk true;
        break :blk false;
    });
    r.run(0.85);
    try expect(fhp.hp < hp2);
}

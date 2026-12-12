const c = @import("common.zig");

const K = .{ .brittle_dur = @as(f32, 3.0), .brittle_val = @as(f32, 7.0), .q_range = @as(f32, 750.0), .q_delay = @as(f32, 1.125), .q_dur = @as(f32, 4.0), .q_rad = @as(f32, 90.0), .w_range = @as(f32, 500.0), .w_ang = @as(f32, 0.50), .w_ticks = @as(u8, 5), .w_iv = @as(f32, 0.18), .e_range = @as(f32, 800.0), .e_spd = @as(f32, 1600.0), .e_rad = @as(f32, 350.0), .r_dist = @as(f32, 1200.0), .r1_spd = @as(f32, 950.0), .r2_spd = @as(f32, 1400.0), .r2_range = @as(f32, 1600.0), .r_w = @as(f32, 180.0) };

pub const def: c.data.HeroDef = .{
    .name = "奥恩",
    .title = "山隐之焰",
    .role = "坦克 / 战士",
    .lore = "弗雷尔卓德的熔铸半神独居火山深处，以炉火与重锤锻造足以撼动群山的器物。",
    .color = c.style.vfx_pal.ember,
    .passive = .{ "活体熔炉", "额外生命值、护甲与魔抗提升 10%（13 级后每打造一件大师之作再+4%）；可离线打造并在 13 级起升级传说装备；W 与 R 施加脆弱，普攻或定身引爆造成百分比最大生命魔法伤害并击飞。" },
    .base = .{ .hp = 660, .mp = 340, .hp_regen = 9.0, .mp_regen = 8.0, .ad = 69, .armor = 33, .mr = 32, .attack_speed = 0.625, .ms = 335, .range = 175 },
    .per = .{ .hp = 109, .mp = 65, .hp_regen = 0.9, .mp_regen = 0.6, .ad = 3.5, .armor = 5.2, .mr = 2.05, .as_pct = 0.02 },
    .projectile_speed = 0,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .sunfire_aegis, .steelcaps, .jaksho, .thornmail, .heartsteel, .unending_despair },
    .abilities = .{
        .{ .name = "火山裂缝", .desc = "猛击地面制造向前延伸的裂缝造成物理伤害与 40% 减速，1.125 秒后在终点升起持续 4 秒的岩浆柱。", .kind = .special, .style = .zone_phys, .cd = 9, .cd_per = 0.5, .mana = 45, .dmg = 20, .dmg_per = 25, .ad = 1.10, .dtype = .physical, .range = K.q_range, .radius = 80, .windup = 0.25, .recover = 0.15 },
        .{ .name = "吹息", .desc = "不可阻挡地向前喷吐烈焰，造成最大生命百分比魔法伤害，最后一口附加 3 秒脆弱。", .kind = .special, .style = .zone_magic, .cd = 12, .cd_per = 0.5, .mana = 45, .dmg = 80, .dmg_per = 50, .dtype = .magic, .range = K.w_range, .radius = K.w_ang, .windup = 0.10, .recover = 0.15 },
        .{ .name = "灼热冲锋", .desc = "向前冲锋，撞击地形或岩浆柱时引发冲击波，造成物理伤害并击飞眩晕敌人 1.25 秒。", .kind = .special, .style = .dash_strike, .cd = 14, .cd_per = 0.5, .mana = 35, .dmg = 80, .dmg_per = 45, .dtype = .physical, .range = K.e_range, .radius = K.e_rad, .speed = K.e_spd, .windup = 0.35, .recover = 0.15 },
        .{ .name = "熔铸之神呼唤", .desc = "召唤熔岩元素冲向自身造成魔法伤害、减速与脆弱；可再次施放头槌将其撞向新方向造成击飞眩晕与脆弱。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 20, .mana = 100, .dmg = 125, .dmg_per = 50, .ap = 0.20, .dtype = .magic, .range = 3000, .radius = K.r_w, .speed = K.r1_spd, .windup = 0.25, .recover = 0.15 },
    },
};

fn hasLegend(h: *const c.comp.Hero) bool {
    for (h.items) |it| if (it != .none and c.data.item(it).tier == .legendary) return true;
    return false;
}
fn bumpMasterwork(g: *c.Game, d: *c.kits.DynState, dst: c.Entity, bit: u16) void {
    d.perm_u |= bit;
    d.perm_u = (d.perm_u & 0x00FF) | ((((d.perm_u >> 8) & 0xF) + 1) << 8);
    g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.5, .radius = 140, .color = def.color });
}
fn stripBrittleBuff(g: *c.Game, src: c.Entity, dst: c.Entity) ?*c.comp.Buffs {
    const tb = c.buf(g, dst) orelse return null;
    var removed = false;
    for (&tb.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - K.brittle_val) < 0.02) {
        bx.* = .{};
        removed = true;
    };
    if (removed) tb.settle();
    return tb;
}
fn applyBrittle(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const d = c.dyn(h);
    if (stripBrittleBuff(g, src, target)) |tb| tb.add(.{ .kind = .stats, .value = K.brittle_val, .time = K.brittle_dur, .dur = K.brittle_dur, .stats = .{}, .src = src });
    var slot: usize = 0;
    var min_t: f32 = c.std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[i].eql(target) or d.ent[i].isNone() or d.f[i] <= 0) {
            slot = i;
            break;
        }
        if (d.f[i] < min_t) {
            min_t = d.f[i];
            slot = i;
        }
    }
    d.ent[slot] = target;
    d.f[slot] = K.brittle_dur;
}
fn hasBrittle(h: *const c.comp.Hero, target: c.Entity) bool {
    for (0..3) |i| if (c.dynConst(h).ent[i].eql(target) and c.dynConst(h).f[i] > 0) return true;
    return false;
}
fn consumeBrittle(g: *c.Game, src: c.Entity, h: *c.comp.Hero, dst: c.Entity, knockup_dur: f32) bool {
    const d = c.dyn(h);
    for (0..3) |i| if (d.ent[i].eql(dst) and d.f[i] > 0) {
        d.ent[i] = .none;
        d.f[i] = 0;
        _ = stripBrittleBuff(g, src, dst);
        if (c.hp(g, dst)) |dhp| g.hit(.{ .src = src, .dst = dst, .amount = (0.10 + 0.08 * (@as(f32, @floatFromInt(h.level -| 1)) / 17.0)) * dhp.max, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
        g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 120.0, .a = &def.abilities[1], .src = src, .variant = 3 } });
        if (knockup_dur > 0) _ = c.applyCc(g, src, dst, .knockup, knockup_dur, 0);
        return true;
    };
    return false;
}
fn stepW(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) return;
    const pos_comp = c.pos(g, e) orelse {
        d.u[1] = 0;
        return;
    };
    pos_comp.face = d.f[5];
    const next_p = c.kits.clampPos(g, e, pos_comp.p.add(c.Vec2.fromAngle(d.f[5]).mul(220.0 * c.dt)));
    if (g.nav.walkable(next_p)) pos_comp.p = next_p;
    if (c.mov(g, e)) |m| c.movement.stop(m);
    if (c.atk(g, e)) |at| at.windup = 0;
    d.f[4] -= c.dt;
    if (d.f[4] > 0) return;
    const r_f: f32 = @floatFromInt(@max(@as(u8, 1), d.u[2] & 0x0F) - 1);
    const final_tick = d.u[1] == 1;
    d.u[1] -= 1;
    d.f[4] = K.w_iv;
    for (c.effect.queryCone(g, e, c.teamOf(g, e), pos_comp.p, d.f[5], K.w_range, K.w_ang, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const dhp = c.hp(g, dst) orelse continue;
        g.hit(.{ .src = e, .dst = dst, .amount = @max(80.0 + 50.0 * r_f, dhp.max * (0.12 + 0.01 * r_f)) / @as(f32, @floatFromInt(K.w_ticks)), .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        if (final_tick) applyBrittle(g, e, h, dst);
    }
    g.emit(.{ .area = .{ .p = pos_comp.p, .dir = d.f[5], .radius = K.w_range, .a = &def.abilities[1], .src = e, .variant = if (final_tick) 2 else 1 } });
}
fn eDamage(h: *const c.comp.Hero, st: c.data.Stats, rank: u8) f32 {
    const lv_f: f32 = @floatFromInt(h.level -| 1);
    return (80.0 + 45.0 * @as(f32, @floatFromInt(rank -| 1))) + 0.40 * @max(0.0, st.armor - (def.base.armor + def.per.armor * lv_f)) + 0.40 * @max(0.0, st.mr - (def.base.mr + def.per.mr * lv_f));
}
fn triggerEShockwave(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2, rank: u8) void {
    for (&g.fields.list) |*f| if (f.kind == .terrain_wall and f.owner.eql(e) and f.p.dist(center) <= f.radius + 120.0) {
        if (f.nav_added) g.nav.circle(f.p, f.radius, false);
        f.* = .{};
    };
    const dmg = eDamage(h, if (c.st(g, e)) |s| s.* else def.base, rank);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, K.e_rad, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
        const cc_dur: f32 = if (consumeBrittle(g, e, h, dst, 0)) 1.25 * 1.30 else 1.25;
        _ = c.applyCc(g, e, dst, .knockup, cc_dur, 0);
        _ = c.applyCc(g, e, dst, .stun, cc_dur, 0);
    }
    g.emit(.{ .area = .{ .p = center, .dir = if (c.pos(g, e)) |ps| ps.face else 0.0, .radius = K.e_rad, .a = &def.abilities[2], .src = e } });
}
fn findWallOnDash(g: *const c.Game, e: c.Entity, start: c.Vec2, dir: c.Vec2) ?c.Vec2 {
    var dist: f32 = 20.0;
    while (dist <= K.e_range) : (dist += 20.0) {
        const sample = start.add(dir.mul(dist));
        if (!g.nav.walkable(sample)) return sample;
        for (g.fields.list) |f| if (f.kind == .terrain_wall and f.left > 0 and f.owner.eql(e) and sample.dist(f.p) <= f.radius + 35.0) return sample;
    }
    return null;
}
fn clearRam(g: *c.Game, d: *c.kits.DynState) void {
    d.u[5] = 0;
    if (!d.ent[3].isNone()) {
        g.w.kill(d.ent[3]);
        d.ent[3] = .none;
    }
}
fn launchR2(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, d.pt[3]);
    const launch_p = pos.add(dir.mul(45.0));
    d.u[5..7].* = .{ 2, 0 };
    d.u[7] &= 0xF0;
    d.f[7..11].* = .{ K.r2_range, launch_p.x, launch_p.y, dir.angle() };
    if (!d.ent[3].isNone()) {
        if (g.w.get(d.ent[3], .proj)) |pr| pr.vfx_variant = 1;
        if (c.pos(g, d.ent[3])) |rp| {
            rp.prev = launch_p;
            rp.p = launch_p;
            rp.face = d.f[10];
        }
    }
    g.fx(pos, .{ .kind = .telegraph_rect, .dur = K.r2_range / K.r2_spd, .radius = K.r2_range, .width = K.r_w, .dir = d.f[10], .to = pos.add(dir.mul(K.r2_range)), .team = c.teamOf(g, e), .color = c.style.vfx_pal.flame });
    g.emit(.{ .area = .{ .p = launch_p, .dir = d.f[10], .radius = 180.0, .a = &def.abilities[3], .src = e, .variant = 2 } });
}
fn sweepRamHits(g: *c.Game, e: c.Entity, h: *c.comp.Hero, from: c.Vec2, to: c.Vec2, is_r2: bool) void {
    const d = c.dyn(h);
    const r_f: f32 = @floatFromInt(@max(@as(u8, 1), d.u[7] >> 4) - 1);
    const team = c.teamOf(g, e);
    const st = if (c.st(g, e)) |s| s.* else def.base;
    var q = g.w.query(&.{ .unit, .pos, .health });
    outer: while (q.next()) |ur| {
        const u = ur.get(.unit);
        if (u.kind.structure() or !g.targetable(ur.e, team) or c.kits.realmIsolated(g, e, ur.e) or c.Vec2.segDist(ur.get(.pos).p, from, to) > K.r_w + u.radius) continue;
        if (u.kind == .hero) for (g.heroes[1 - team], 0..) |he, i| if (he.eql(ur.e)) {
            const bit = @as(u8, 1) << @intCast(i);
            if ((d.u[6] & bit) != 0) continue :outer;
            d.u[6] |= bit;
            break;
        };
        if (!is_r2) {
            g.hit(.{ .src = e, .dst = ur.e, .amount = (125.0 + 50.0 * r_f) + 0.20 * st.ap, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
            _ = c.applyCc(g, e, ur.e, .slow, 2.0, 0.40 + 0.10 * r_f);
        } else {
            const cc_dur: f32 = if (consumeBrittle(g, e, h, ur.e, 0)) 1.30 else 1.00;
            g.hit(.{ .src = e, .dst = ur.e, .amount = (250.0 + 100.0 * r_f) + 0.40 * st.ap, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
            _ = c.applyCc(g, e, ur.e, .knockup, cc_dur, 0);
            _ = c.applyCc(g, e, ur.e, .stun, cc_dur, 0);
            if (u.kind == .hero) g.emit(.{ .area = .{ .p = ur.get(.pos).p, .dir = d.f[10], .radius = K.r_w, .a = &def.abilities[3], .src = e, .variant = 0 } });
        }
        applyBrittle(g, e, h, ur.e);
    }
}
fn edgeBit(flag: *u8, active: bool, bit: u8) bool {
    if (active) {
        if ((flag.* & bit) == 0) {
            flag.* |= bit;
            return true;
        }
    } else flag.* &= ~bit;
    return false;
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| if (c.tickWindow(&d.f[i])) {
        d.ent[i] = .none;
    };
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const active = h.cast.t > 0;
    const dir = c.dirTo(pos, h.cast.at);
    const ang = dir.angle();
    if (edgeBit(&d.u[2], active and h.cast.slot == 0, 0x80)) g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = K.q_range, .width = 75.0, .dir = ang, .to = pos.add(dir.mul(K.q_range)), .team = team, .color = c.style.vfx_pal.ember });
    if (edgeBit(&d.u[2], active and h.cast.slot == 1, 0x10)) g.fx(pos, .{ .kind = .telegraph_cone, .dur = h.cast.t + c.dt, .radius = K.w_range, .width = K.w_ang, .dir = ang, .team = team, .color = c.style.vfx_pal.ember });
    if (edgeBit(&d.u[2], active and h.cast.slot == 2, 0x40)) {
        if (findWallOnDash(g, e, pos, dir)) |wp| {
            const dist = pos.dist(wp);
            const dash_dur = if (dist > 45.0) @max(0.05, (dist - 20.0) / K.e_spd) else 0.0;
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + dash_dur, .radius = dist, .width = 110.0, .dir = ang, .to = wp, .team = team, .color = c.style.vfx_pal.ember });
            g.fx(wp, .{ .kind = .telegraph_ring, .dur = h.cast.t + dash_dur, .radius = K.e_rad, .team = team, .color = c.style.vfx_pal.flame });
        } else g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + K.e_range / K.e_spd, .radius = K.e_range, .width = 110.0, .dir = ang, .to = pos.add(dir.mul(K.e_range)), .team = team, .color = c.style.vfx_pal.ember });
    }
    if (edgeBit(&d.u[2], active and h.cast.slot == 3, 0x20)) g.fx(pos, .{ .kind = .telegraph_rect, .dur = 1.6, .radius = K.r_dist, .width = K.r_w, .dir = ang, .to = pos.add(dir.mul(K.r_dist)), .team = team, .color = c.style.vfx_pal.blood });
    if (h.level >= 13) {
        if ((d.perm_u & (1 << 5)) == 0 and hasLegend(h)) bumpMasterwork(g, d, e, 1 << 5);
        if (h.level >= 14) {
            const max_allies: u16 = @min(@as(u16, 4), @as(u16, h.level - 13));
            var done: u16 = 0;
            for (0..5) |slot| done += @intFromBool((d.perm_u & (@as(u16, 1) << @intCast(slot))) != 0);
            if (done < max_allies) for (g.heroes[team], 0..) |ally, slot| {
                const bit: u16 = @as(u16, 1) << @intCast(slot);
                if (ally.eql(e) or g.aliveUnit(ally) == null or (d.perm_u & bit) != 0 or c.posOf(g, ally).dist(pos) > 600.0 or !hasLegend(c.hero(g, ally) orelse continue)) continue;
                bumpMasterwork(g, d, ally, bit);
                c.addBuff(g, ally, .{ .kind = .stats, .stats = .{ .hp = 200, .armor = 15, .mr = 15, .ad = 15, .ap = 25, .haste = 10 }, .time = 600.0, .src = e });
                done += 1;
                if (done >= max_allies) break;
            };
        }
    }
    if (d.u[0] != 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.u[0] = 0;
            if (g.fields.spawnTerrainWall(g, e, team, d.pt[0], K.q_rad, K.q_dur)) |idx| g.fields.list[idx].slot = 0;
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = K.q_rad, .a = &def.abilities[0], .src = e, .variant = 0 } });
        }
    }
    stepW(g, e, h);
    if (d.u[3] != 0) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0 or (if (c.mov(g, e)) |m| m.dash_t <= 0 else true)) {
            d.u[3] = 0;
            triggerEShockwave(g, e, h, d.pt[1], @max(@as(u8, 1), d.u[4]));
        }
    }
    if (d.u[5] == 0) return clearRam(g, d);
    const is_r2 = d.u[5] == 2;
    const old_p = c.Vec2.init(d.f[8], d.f[9]);
    const rdir = if (is_r2) c.Vec2.fromAngle(d.f[10]) else if (pos.sub(old_p).len() > 1.0) pos.sub(old_p).norm() else c.Vec2.fromAngle(d.f[10]);
    const step_v = (if (is_r2) K.r2_spd else K.r1_spd) * c.dt;
    const next_p = old_p.add(rdir.mul(step_v));
    d.f[8..10].* = .{ next_p.x, next_p.y };
    if (!is_r2) d.f[10] = rdir.angle();
    d.f[7] -= if (is_r2) step_v else c.dt;
    if (!d.ent[3].isNone()) if (c.pos(g, d.ent[3])) |rp| {
        rp.prev = old_p;
        rp.p = next_p;
        rp.face = d.f[10];
    };
    sweepRamHits(g, e, h, old_p, next_p, is_r2);
    if (is_r2) {
        if (d.f[7] <= 0) clearRam(g, d);
    } else {
        const armed = (d.u[7] & 0x0F) != 0;
        if (armed and next_p.dist(pos) <= 155.0) launchR2(g, e, h) else if (d.f[7] <= 0 or next_p.dist(pos) <= 80.0) {
            if (armed) launchR2(g, e, h) else clearRam(g, d);
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if ((d.perm_u & (1 << 5)) != 0) {
        s.hp += 250.0;
        s.armor += 15.0;
        s.mr += 15.0;
        s.haste += 15.0;
    }
    const lv_f: f32 = @floatFromInt(h.level -| 1);
    const mult = 0.10 + 0.04 * @as(f32, @floatFromInt((d.perm_u >> 8) & 0xF));
    s.hp += @max(0.0, s.hp - (def.base.hp + def.per.hp * lv_f)) * mult;
    s.armor += @max(0.0, s.armor - (def.base.armor + def.per.armor * lv_f)) * mult;
    s.mr += @max(0.0, s.mr - (def.base.mr + def.per.mr * lv_f)) * mult;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        1 => c.manaLinear(h.rank[1], 45.0, 5.0),
        2 => c.manaLinear(h.rank[2], 35.0, 5.0),
        else => def.abilities[if (slot < 4) slot else 0].mana,
    };
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const at = c.atk(g, e) orelse return false;
    return !at.target.isNone() and hasBrittle(h, at.target);
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (consumeBrittle(g, e, h, target, 0.50)) c.displaceUnit(g, target, c.posOf(g, e), 80.0);
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 3 and d.u[5] == 1 and (d.u[7] & 0x0F) == 0) {
        d.u[7] |= 1;
        d.pt[3] = cursor;
        const ram_p = c.Vec2.init(d.f[8], d.f[9]);
        _ = c.dashUnit(g, e, .{ .cursor = ram_p, .range = 350.0, .speed = 1100.0, .wall_mode = .stop_at_wall });
        if (ram_p.dist(c.posOf(g, e)) <= 155.0) launchR2(g, e, h);
        return true;
    }
    return false;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const rank = ctx.spell.rank;
    const pos = c.posOf(g, e);
    const d = c.dyn(h);
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.spell.origin_slot) {
        0 => {
            var line_len = K.q_range;
            for (c.effect.queryRect(g, e, c.teamOf(g, e), pos, dir.angle(), K.q_range, 75.0, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                if ((c.unit(g, dst) orelse continue).kind == .hero) {
                    const along = c.posOf(g, dst).sub(pos).dot(dir);
                    if (along > 0) line_len = @min(line_len, @min(K.q_range, along + 110.0));
                }
            }
            _ = c.rectHit(g, e, pos, dir.angle(), line_len, 75.0, &def.abilities[0], ctx.dmg, .{ .kind = .slow, .dur = 2.0, .amt = 0.40 });
            d.u[0] = 1;
            d.f[3] = K.q_delay;
            d.pt[0] = g.nav.snap(pos.add(dir.mul(line_len)));
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = line_len, .a = &def.abilities[0], .src = e, .variant = 1 } });
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = dir.angle(), .radius = K.q_rad, .a = &def.abilities[0], .src = e, .variant = 2 } });
            g.fx(d.pt[0], .{ .kind = .telegraph_ring, .dur = K.q_delay, .radius = K.q_rad, .team = c.teamOf(g, e), .color = c.style.vfx_pal.flame });
        },
        1 => {
            c.addBuff(g, e, .{ .kind = .unstoppable, .time = 0.75 });
            d.u[1] = K.w_ticks;
            d.u[2] = (d.u[2] & 0xF0) | (rank & 0x0F);
            d.f[4] = 0;
            d.f[5] = dir.angle();
            stepW(g, e, h);
        },
        2 => {
            const dmg = eDamage(h, ctx.stats, rank);
            if (findWallOnDash(g, e, pos, dir)) |wall_p| {
                const dist = pos.dist(wall_p);
                if (dist > 45.0) {
                    _ = c.dashHit(g, e, wall_p, dist - 20.0, K.e_spd, 110.0, &def.abilities[2], dmg, .{}, .stop_at_wall);
                    d.u[3..5].* = .{ 1, rank };
                    d.f[6] = @max(0.05, (dist - 20.0) / K.e_spd);
                    d.pt[1] = wall_p;
                } else triggerEShockwave(g, e, h, wall_p, rank);
            } else _ = c.dashHit(g, e, ctx.cursor, K.e_range, K.e_spd, 110.0, &def.abilities[2], dmg, .{}, .stop_at_wall);
        },
        3 => {
            const ram_start = pos.add(dir.mul(K.r_dist));
            const r1_dir = pos.sub(ram_start).norm();
            d.u[5..8].* = .{ 1, 0, rank << 4 };
            d.f[7..11].* = .{ 1.8, ram_start.x, ram_start.y, r1_dir.angle() };
            d.pt[2..4].* = .{ pos, ctx.cursor };
            if (!d.ent[3].isNone()) g.w.kill(d.ent[3]);
            d.ent[3] = c.spawnLinear(g, e, ctx.cursor, &def.abilities[3], 0, .{ .start = ram_start, .dir = r1_dir, .speed = 0, .range = 9999, .width = K.r_w, .color = c.style.vfx_pal.flame, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 3, .vfx_variant = 0 });
            g.emit(.{ .area = .{ .p = ram_start, .dir = d.f[10], .radius = K.r_w, .a = &def.abilities[3], .src = e, .variant = 1 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    if (ctx.slot == 3 and d.u[5] == 1 and (d.u[7] & 0x0F) == 0) return if (c.Vec2.init(d.f[8], d.f[9]).dist(ctx.p) <= 500.0) ctx.cast(ctx.tp.add(ctx.vel.mul(0.2))) else false;
    return switch (ctx.slot) {
        3 => if (d.u[5] == 0 and ctx.dist >= 220.0 and ctx.dist <= 1300.0 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) ctx.cast(ctx.tp.add(ctx.vel.mul(0.2))) else false,
        0 => c.aiLead(ctx, K.q_range * 0.92, 0.2),
        1 => c.aiLead(ctx, K.w_range * 0.88, 0.1),
        2 => if (ctx.dist <= K.e_range * 0.9) blk: {
            var aim_at = ctx.tp;
            for (ctx.g.fields.list) |f| if (f.kind == .terrain_wall and f.left > 0 and f.owner.eql(ctx.e) and f.p.dist(ctx.tp) <= K.e_rad) {
                aim_at = f.p;
                break;
            };
            break :blk if (findWallOnDash(ctx.g, ctx.e, ctx.p, c.dirTo(ctx.p, aim_at)) != null) ctx.cast(aim_at) else false;
        } else false,
        else => false,
    };
}
fn hasBrittleBuff(g: *c.Game, foe: c.Entity, src: c.Entity) bool {
    for ((c.buf(g, foe) orelse return false).list) |bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - K.brittle_val) < 0.02) return true;
    return false;
}
fn prepFoe(r: *c.Rig, x: f32) *c.comp.Health {
    r.maxFoe();
    r.meAt(6400, 7000);
    r.foeAt(x, 7000);
    r.run(0.05);
    c.hero(r.g, r.me).?.cd = .{ 0, 0, 0, 0 };
    r.fullMp();
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max;
    return fhp;
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "ornn P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.ornn);
    defer r.deinit();
    const fhp = prepFoe(&r, 6750);
    const hp0 = fhp.hp;
    castRun(&r, 0, .{ .x = 6750, .y = 7000 }, 0.05);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.30);
    try expect(r.hasFx(.telegraph_ring));
    r.run(1.15);
    try expect(fhp.hp < hp0 and r.hasBuff(r.foe, .slow) and for (r.g.fields.list) |f| {
        if (f.kind == .terrain_wall and f.owner.eql(r.me) and f.slot == 0 and f.left > 0) break true;
    } else false);
    const hp_before_e = fhp.hp;
    r.fullMp();
    castRun(&r, 2, .{ .x = 6900, .y = 7000 }, 0.05);
    try expect(r.hasFx(.telegraph_ring));
    r.run(0.75);
    try expect(fhp.hp < hp_before_e and (r.hasBuff(r.foe, .knockup) or r.hasBuff(r.foe, .stun)));
    const h = c.hero(r.g, r.me).?;
    const fhp_w = prepFoe(&r, 6650);
    const hpw0 = fhp_w.hp;
    castRun(&r, 1, .{ .x = 6650, .y = 7000 }, 0.04);
    try expect(r.hasFx(.telegraph_cone));
    r.run(0.86);
    try expect(fhp_w.hp < hpw0 and hasBrittle(h, r.foe) and hasBrittleBuff(r.g, r.foe, r.me));
    const hp_aa = fhp_w.hp;
    r.attack(r.foe);
    r.run(0.9);
    r.stop();
    try expect(!hasBrittle(h, r.foe) and !hasBrittleBuff(r.g, r.foe, r.me) and fhp_w.hp < hp_aa - 150.0);
    const fhp_r = prepFoe(&r, 6900);
    const hpr0 = fhp_r.hp;
    castRun(&r, 3, .{ .x = 6900, .y = 7000 }, 0.05);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.95);
    try expect(fhp_r.hp < hpr0 and !c.dynConst(h).ent[3].isNone());
    const hp_r2 = fhp_r.hp;
    castRun(&r, 3, .{ .x = 6900, .y = 7000 }, 1.3);
    try expect(fhp_r.hp < hp_r2 - 200.0 and (r.hasBuff(r.foe, .knockup) or r.hasBuff(r.foe, .stun)) and c.dynConst(h).ent[3].isNone());
    const base_st = c.st(r.g, r.me).?.*;
    r.g.giveGold(r.me, 5000, null);
    r.g.command(r.me, .{ .buy = .sunfire_aegis });
    r.run(0.15);
    const st = c.st(r.g, r.me).?.*;
    try expect(st.hp > base_st.hp + 750.0 and st.armor > base_st.armor + 70.0 and st.mr > base_st.mr + 15.0);
}

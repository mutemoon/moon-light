const c = @import("common.zig");

const K = .{ .t_q = @as(u8, 87), .t_sph = @as(u8, 88), .t_grab = @as(u8, 89), .t_fly = @as(u8, 90), .t_w = @as(u8, 91), .t_r_q = @as(u8, 92), .t_r_drop = @as(u8, 93), .sph_dur = @as(f32, 6.0), .sph_r = @as(f32, 70), .q_r = @as(f32, 210), .q_del = @as(f32, 0.60), .w_pick = @as(f32, 925), .w_throw = @as(f32, 950), .w_r = @as(f32, 225), .w_hold = @as(f32, 5.0), .e_r = @as(f32, 700), .e_spd = @as(f32, 2200), .e_ang = @as(f32, 0.38), .e_evo = @as(f32, 0.55), .e_stun = @as(f32, 1.25), .r_r = @as(f32, 675), .r_dt = @as(f32, 0.07) };

pub const def: c.data.HeroDef = .{
    .name = "辛德拉",
    .title = "暗黑元首",
    .role = "法师 / 爆发",
    .lore = "驾驭纯粹暗黑魔力的艾欧尼亚术士辛德拉，以愤怒碎片不断解放极限潜能，操控悬浮法球粉碎一切阻挡。",
    .passive = .{ "卓尔不凡", "通过连击命中英雄、击杀攻城车与升级收集至多 120 枚愤怒碎片：40 层 Q 双充能、60 层 W 附加真实伤害、80 层 E 广角减速、100 层 R 斩杀 15% 以下生命英雄、120 层 +15% 总法强" },
    .base = .{ .hp = 563, .mp = 480, .hp_regen = 1.3, .mp_regen = 1.6, .ad = 54, .armor = 25, .mr = 30, .attack_speed = 0.658, .ms = 330, .range = 550 },
    .per = .{ .hp = 104, .mp = 40, .hp_regen = 0.12, .mp_regen = 0.16, .ad = 2.9, .armor = 4.6, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1800,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{ .name = "暗黑法球", .desc = "召唤存在 6 秒的黑暗法球（至多 7 枚），造成 80/115/150/185/220 (+65% AP) 魔法伤害；40 层碎片获得 2 层充能。", .kind = .special, .style = .zone_magic, .cd = 7.0, .cd_per = 0.0, .mana = 40, .dmg = 80, .dmg_per = 35, .ap = 0.65, .dtype = .magic, .range = 800, .radius = K.q_r, .windup = 0.0, .recover = 0.0 },
        .{ .name = "意志之力", .desc = "抓取最近黑暗法球或小兵掷向目标区域，造成 70/100/130/160/190 (+65% AP) 魔法伤害并减速 25%；60 层碎片额外造成 12% 真实伤害。", .kind = .special, .style = .zone_magic, .cd = 12.0, .cd_per = 1.0, .mana = 60, .dmg = 70, .dmg_per = 30, .ap = 0.65, .dtype = .magic, .range = K.w_throw, .radius = K.w_r, .windup = 0.0, .recover = 0.0 },
        .{ .name = "弱者退散", .desc = "扇形击退敌人造成 60/95/130/165/200 (+60% AP) 魔法伤害，并将锥内法球沿直线推出眩晕沿途敌人 1.25 秒；80 层碎片扩大角度并附加 45% 减速。", .kind = .special, .style = .ult_control, .cd = 15.0, .cd_per = 0.0, .mana = 50, .dmg = 60, .dmg_per = 35, .ap = 0.60, .dtype = .magic, .range = K.e_r, .radius = K.e_ang, .windup = 0.25, .recover = 0.10 },
        .{ .name = "能量倾泻", .desc = "向目标敌方英雄发射 3 枚基础法球与至多 4 枚场上法球，每枚造成 80/120/160 (+20% AP) 魔法伤害；100 层碎片斩杀 15% 生命以下英雄。", .kind = .special, .style = .ult_burst, .cd = 120.0, .cd_per = 20.0, .mana = 100, .dmg = 80, .dmg_per = 40, .ap = 0.20, .dtype = .magic, .range = K.r_r, .radius = K.r_r, .windup = 0.25, .recover = 0.10 },
    },
};

fn addUnique(list: []c.Entity, len: anytype, ent: c.Entity) bool {
    for (list[0..len.*]) |x| if (x.eql(ent)) return false;
    if (len.* < list.len) {
        list[len.*] = ent;
        len.* += 1;
    }
    return true;
}
fn countSpheres(g: *const c.Game, owner: c.Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| n += @intFromBool(f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and (f.tag == K.t_sph or f.tag == K.t_grab or f.tag == K.t_r_q));
    return n;
}
fn spawnSphere(g: *c.Game, owner: c.Entity, p: c.Vec2) void {
    while (countSpheres(g, owner) >= 7) {
        var oldest_idx: ?usize = null;
        for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and (f.tag == K.t_sph or f.tag == K.t_r_q) and f.left > 0 and f.owner.eql(owner) and (oldest_idx == null or f.left < g.fields.list[oldest_idx.?].left)) {
            oldest_idx = i;
        };
        if (oldest_idx) |idx| g.fields.list[idx] = .{} else break;
    }
    _ = c.spawnZone(g, owner, p, K.sph_r, K.sph_dur, .{ .slot = 0, .tag = K.t_sph });
}
fn findOwnField(g: *c.Game, owner: c.Entity, kind: c.field.Kind, tag: u8) ?*c.field.Field {
    for (&g.fields.list) |*f| if (f.kind == kind and f.tag == tag and f.left > 0 and f.owner.eql(owner)) return f;
    return null;
}
fn snapTarget(g: *c.Game, dst: c.Entity, p: c.Vec2, stop_mov: bool) void {
    if (c.pos(g, dst)) |gp| {
        gp.p = p;
        gp.prev = p;
    }
    if (stop_mov) if (c.mov(g, dst)) |gm| c.movement.stop(gm);
}
fn spawnRSphereBolt(g: *c.Game, e: c.Entity, start: c.Vec2, tgt: c.Entity, dmg: f32, speed: f32, bi: u8) void {
    const pe = c.spawnHoming(g, e, tgt, &def.abilities[3], dmg, .{ .start = start, .speed = speed, .dtype = .magic, .size = 28, .arc_h = 0.25 + @as(f32, @floatFromInt(bi % 2)) * 0.25, .curve = (if ((bi & 1) == 0) @as(f32, -1.0) else 1.0) * (165.0 + @as(f32, @floatFromInt(bi % 3)) * 50.0) });
    if (c.spawnZone(g, e, c.posOf(g, tgt), 24, 3.0, .{ .slot = 3, .tag = K.t_r_drop, .no_vfx = true })) |f| f.target = pe;
}
fn nearestSphere(g: *c.Game, owner: c.Entity, origin: c.Vec2) ?*c.field.Field {
    var best: ?*c.field.Field = null;
    var best_d: f32 = K.w_pick;
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.tag == K.t_sph and f.left > 0 and f.owner.eql(owner) and f.p.dist(origin) <= best_d) {
        best_d = f.p.dist(origin);
        best = f;
    };
    return best;
}
fn findUnitTarget(g: *c.Game, owner: c.Entity, origin: c.Vec2, ref: c.Vec2, hero_only: bool) c.Entity {
    const team = c.teamOf(g, owner);
    var best: c.Entity = .none;
    var best_score: f32 = if (hero_only) c.std.math.floatMax(f32) else K.w_pick;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        const tp = r.get(.pos).p;
        const d = tp.dist(origin);
        if ((hero_only != (tu.kind == .hero)) or tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, owner, r.e) or (if (hero_only) d > K.r_r + tu.radius else d - tu.radius > K.w_pick)) continue;
        const score = if (hero_only) tp.dist(ref) else d - tu.radius;
        if (if (hero_only) score < best_score else score <= best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4 or (slot == 1 and c.dynConst(h).recast.active())) return 0;
    return c.manaLinear(h.rank[slot], ([4]f32{ 40, 60, 50, 100 })[slot], ([4]f32{ 5, 10, 0, 0 })[slot]);
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).perm_u >= 120) s.ap *= 1.15;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const pos = c.posOf(g, e);
    return switch (slot) {
        1 => c.dynConst(h).recast.active() or nearestSphere(g, e, pos) != null or !findUnitTarget(g, e, pos, pos, false).isNone(),
        3 => !findUnitTarget(g, e, pos, pos, true).isNone(),
        else => true,
    };
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 1 or !d.recast.active() or h.cast_lock > 0 or h.cd[1] > 0) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    const pos = c.posOf(g, e);
    const delta = cursor.sub(pos);
    const throw_p = g.nav.snap(pos.add(delta.norm().mul(@min(delta.len(), K.w_throw))));
    if (c.pos(g, e)) |ep| ep.face = c.dirTo(pos, throw_p).angle();
    g.fields.clearSlot(g, e, 1);
    h.cd[1] = @max(1.0, d.recast.full_cd - d.recast.elapsed);
    h.cd_max[1] = d.recast.full_cd;
    d.recast.reset();
    if (d.u[6] == 1) {
        if (findOwnField(g, e, .ground_zone, K.t_grab)) |sf| sf.* = .{};
        d.u[6] = 3;
    } else if (d.u[6] == 2) d.u[6] = 4 else return false;
    const flight_dist = @max(40.0, d.pt[0].dist(throw_p));
    const flight_dur = c.std.math.clamp(flight_dist / 2100.0, 0.25, 0.45);
    g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = pos, .dir = c.dirTo(pos, throw_p).angle(), .a = &def.abilities[1] } });
    g.fx(throw_p, .{ .kind = .telegraph_ring, .dur = flight_dur, .radius = K.w_r, .team = c.teamOf(g, e), .color = def.abilities[1].color });
    d.pt[1] = throw_p;
    d.pt[3].x = flight_dur + 0.10;
    d.ent[2] = c.spawnLinear(g, e, throw_p, &def.abilities[1], 0, .{ .start = d.pt[0], .dir = c.dirTo(d.pt[0], throw_p), .speed = flight_dist / flight_dur, .range = flight_dist, .width = 40, .dtype = .magic, .size = 34, .blockable = false, .reflectable = false, .arc_h = 1.35, .no_collide = true });
    return true;
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 0 and h.spell.charges[0].max >= 2) h.cd[0] = if (h.spell.charges[0].charges > 0) @min(h.cd[0], 1.25) else h.spell.charges[0].timer;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind != .hero) return;
    const d = c.dyn(h);
    if (c.hero(g, dst)) |dh| if (dh.slot < 5 and d.f[6 + dh.slot] <= 0) {
        if (d.f[1 + dh.slot] <= 0) d.u[1 + dh.slot] = 0;
        d.f[1 + dh.slot] = 4.0;
        d.u[1 + dh.slot] +|= 1;
        if (d.u[1 + dh.slot] >= 2) {
            d.perm_u = @min(@as(u16, 120), d.perm_u + 2);
            h.mp = @min(c.st(g, src).?.mp, h.mp + 20.0);
            d.u[1 + dh.slot] = 0;
            d.f[1 + dh.slot] = 0;
            d.f[6 + dh.slot] = 8.0;
        }
    };
    if (d.perm_u >= 100 and d.f[11] > 0 and dst.eql(d.ent[3])) if (c.hp(g, dst)) |dhp| if (dhp.hp > 0 and dhp.hp < dhp.max * 0.15) {
        g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 180, .a = &def.abilities[3], .src = src, .variant = 2 } });
        g.hit(.{ .src = src, .dst = dst, .amount = dhp.hp + dhp.shield + 999.0, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
    };
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind == .siege) c.dyn(kh).perm_u = @min(@as(u16, 120), c.dyn(kh).perm_u + 1);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const delta = ctx.cursor.sub(pos);
            const dst = ctx.g.nav.snap(pos.add(delta.norm().mul(@min(delta.len(), ctx.spell.def.range))));
            ctx.g.fx(dst, .{ .kind = .telegraph_ring, .dur = K.q_del, .radius = K.q_r, .team = team, .color = ctx.spell.def.color });
            ctx.g.emit(.{ .area = .{ .p = dst, .dir = 0, .radius = K.q_r, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            _ = c.spawnZone(ctx.g, ctx.e, dst, K.q_r, K.q_del + 0.20, .{ .slot = 0, .tag = K.t_q, .dmg = ctx.dmg, .no_vfx = true });
        },
        1 => {
            if (nearestSphere(ctx.g, ctx.e, pos)) |sf| {
                sf.tag = K.t_grab;
                sf.slot = 1;
                sf.left = K.sph_dur;
                sf.dur = K.sph_dur;
                d.u[6] = 1;
                d.ent[1] = .none;
                d.pt[0] = sf.p;
            } else {
                const grab = findUnitTarget(ctx.g, ctx.e, pos, pos, false);
                if (grab.isNone()) return;
                d.u[6] = 2;
                d.ent[1] = grab;
                d.pt[0] = c.posOf(ctx.g, grab);
                if (c.mov(ctx.g, grab)) |gm| c.movement.stop(gm);
            }
            d.f[0] = ctx.dmg;
            d.recast.arm(ctx.h.cd[1], K.w_hold, 2);
            ctx.h.cd[1] = 0.25;
            if (ctx.g.fields.allocSlot()) |fi| ctx.g.fields.list[fi] = .{ .kind = .tether, .owner = ctx.e, .target = if (d.u[6] == 2) d.ent[1] else .none, .team = team, .p = pos, .p2 = d.pt[0], .radius = 1400, .left = K.w_hold + 0.5, .dur = K.w_hold + 0.5, .tag = K.t_w, .slot = 1, .resolve_pull = false, .static_target = true };
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const cone_angle = dir.angle();
            const evolved = d.perm_u >= 80;
            const half_ang = if (evolved) K.e_evo else K.e_ang;
            var damaged: [32]c.Entity = @splat(.none);
            var damaged_n: usize = 0;
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = cone_angle, .radius = K.e_r, .a = ctx.spell.def, .src = ctx.e } });
            for (c.effect.queryCone(ctx.g, ctx.e, team, pos, cone_angle, K.e_r, half_ang, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(ctx.g, ctx.e, dst)) continue;
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                c.displaceUnit(ctx.g, dst, pos, @max(400.0, 800.0 - pos.dist(c.posOf(ctx.g, dst)) * 0.5));
                if (evolved) _ = c.applyCc(ctx.g, ctx.e, dst, .slow, K.e_stun, 0.45);
                _ = addUnique(&damaged, &damaged_n, dst);
            }
            for (&ctx.g.fields.list) |*f| {
                if (f.kind != .ground_zone or f.tag != K.t_sph or f.left <= 0 or !f.owner.eql(ctx.e)) continue;
                const rel = f.p.sub(pos);
                const dist = rel.len();
                if (dist > K.e_r + K.sph_r or (dist > 80 and @abs(c.math.lerpAngle(0, rel.angle() - cone_angle, 1)) > half_ang + 0.15)) continue;
                const sdir = if (dist < 5) dir else rel.norm();
                const old_p = f.p;
                const end_p = ctx.g.nav.snap(pos.add(sdir.mul(1200)));
                const travel = @max(80.0, old_p.dist(end_p));
                f.* = .{};
                const pe = c.spawnLinear(ctx.g, ctx.e, end_p, ctx.spell.def, 0, .{ .start = old_p, .dir = sdir, .speed = K.e_spd, .range = travel, .width = 85, .dtype = .magic, .size = 36, .reflectable = false, .no_collide = true });
                if (ctx.g.w.get(pe, .proj)) |pr| {
                    const copy_n = @min(damaged_n, pr.hits.len);
                    @memcpy(pr.hits[0..copy_n], damaged[0..copy_n]);
                    pr.nhits = @intCast(copy_n);
                }
                if (ctx.g.fields.allocSlot()) |fi| ctx.g.fields.list[fi] = .{ .kind = .ground_zone, .owner = ctx.e, .target = pe, .team = team, .p = old_p, .p2 = end_p, .radius = 85, .left = travel / K.e_spd + 0.4, .dur = travel / K.e_spd + 0.4, .slot = 2, .tag = K.t_fly, .dmg = ctx.dmg, .no_vfx = true };
            }
        },
        3 => {
            const tgt = findUnitTarget(ctx.g, ctx.e, pos, ctx.cursor, true);
            if (tgt.isNone()) return;
            d.ent[3] = tgt;
            d.f[11] = 1.5;
            var queued: usize = 0;
            for (&ctx.g.fields.list) |*f| {
                if (queued >= 4) break;
                if (f.kind == .ground_zone and f.tag == K.t_sph and f.left > 0 and f.owner.eql(ctx.e)) {
                    f.tag = K.t_r_q;
                    f.left = K.sph_dur;
                    f.dur = K.sph_dur;
                    queued += 1;
                }
            }
            spawnRSphereBolt(ctx.g, ctx.e, pos.add(c.Vec2.fromAngle(c.dirTo(pos, c.posOf(ctx.g, tgt)).angle() - 0.55).mul(55.0)), tgt, ctx.dmg, 1650.0, 0);
            d.u[7] = 2 | (1 << 4);
            d.pt[2] = .{ .x = K.r_dt, .y = ctx.dmg };
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    if (d.u[0] == 0) d.u[0] = 1;
    if (h.level > d.u[0]) {
        d.perm_u = @min(@as(u16, 120), d.perm_u + @as(u16, h.level - d.u[0]) * 5);
        d.u[0] = h.level;
    }
    for (d.f[1..6], d.u[1..6]) |*wt, *cnt| if (c.tickWindow(wt)) {
        cnt.* = 0;
    };
    for (d.f[6..11]) |*icd| c.tickDown(icd, c.dt);
    if (c.tickWindow(&d.f[11])) d.ent[3] = .none;
    if (h.cast_lock > 0 and h.cast.slot == 2) {
        if (d.pt[3].y == 0) {
            d.pt[3].y = 1;
            g.fx(pos, .{ .kind = .telegraph_cone, .dur = h.cast_lock + 0.02, .dir = c.dirTo(pos, h.cast.at).angle(), .radius = K.e_r, .width = if (d.perm_u >= 80) K.e_evo else K.e_ang, .team = team, .color = def.abilities[2].color });
        }
    } else d.pt[3].y = 0;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        if (f.tag == K.t_q and (f.dur - f.left) >= K.q_del) {
            const det_p = f.p;
            const det_dmg = f.dmg;
            f.* = .{};
            spawnSphere(g, e, det_p);
            _ = c.burstHit(g, e, det_p, K.q_r, &def.abilities[0], det_dmg, .{ .variant = 2 });
        } else if (f.tag == K.t_fly) {
            if (!f.target.isNone()) if (g.w.get(f.target, .proj)) |pr| {
                const cur_p = c.posOf(g, f.target);
                const step_d = f.p.dist(cur_p);
                if (step_d > 1.0) {
                    for (c.effect.queryRect(g, e, team, f.p, cur_p.sub(f.p).angle(), step_d, 85, .{}).slice()) |dst| {
                        if (c.kits.realmIsolated(g, e, dst)) continue;
                        _ = c.applyCc(g, e, dst, .stun, K.e_stun, 0);
                        if (addUnique(&pr.hits, &pr.nhits, dst)) g.hit(.{ .src = e, .dst = dst, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                    }
                    f.p = cur_p;
                }
                continue;
            };
            if (f.p.dist(f.p2) <= 150.0) {
                const final_d = f.p.dist(f.p2);
                if (final_d > 1.0) for (c.effect.queryRect(g, e, team, f.p, f.p2.sub(f.p).angle(), final_d, 85, .{}).slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) {
                    _ = c.applyCc(g, e, dst, .stun, K.e_stun, 0);
                };
                spawnSphere(g, e, f.p2);
            }
            f.* = .{};
        } else if (f.tag == K.t_r_drop) {
            const r3 = if (!d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) c.posOf(g, d.ent[3]) else null;
            if (f.target.isNone() or g.w.get(f.target, .proj) == null) {
                spawnSphere(g, e, g.nav.snap((r3 orelse f.p).add(c.Vec2.fromAngle(@as(f32, @floatFromInt(countSpheres(g, e))) * 1.85 + 0.4).mul(145.0))));
                f.* = .{};
            } else if (r3) |rp| f.p = rp;
        }
    }
    if (d.recast.active()) {
        d.pt[0] = d.pt[0].lerp(g.nav.snap(pos.add(c.Vec2.fromAngle((if (c.pos(g, e)) |p| p.face else 0) - 2.35).mul(110.0))), @min(1.0, c.dt * 14.0));
        var valid = true;
        if (d.u[6] == 1) {
            if (findOwnField(g, e, .ground_zone, K.t_grab)) |sf| {
                sf.p = d.pt[0];
                sf.left = K.sph_dur;
            } else valid = false;
        } else if (d.u[6] == 2 and !d.ent[1].isNone() and g.aliveUnit(d.ent[1]) != null) snapTarget(g, d.ent[1], d.pt[0], true) else valid = false;
        if (findOwnField(g, e, .tether, K.t_w)) |tf| {
            tf.p = pos;
            tf.p2 = d.pt[0];
            tf.left = @max(tf.left, 0.5);
        }
        if (if (!valid) @max(1.0, d.recast.full_cd - d.recast.elapsed) else if (d.recast.tick(c.dt)) |full_cd| blk: {
            if (d.u[6] == 1) if (findOwnField(g, e, .ground_zone, K.t_grab)) |sf| {
                sf.tag = K.t_sph;
                sf.slot = 0;
            };
            break :blk @max(1.0, full_cd - K.w_hold);
        } else null) |cd| {
            if (!valid) d.recast.reset();
            g.fields.clearSlot(g, e, 1);
            d.u[6] = 0;
            d.ent[1] = .none;
            h.cd[1] = cd;
        }
    } else if (d.u[6] == 3 or d.u[6] == 4) {
        d.pt[3].x -= c.dt;
        if (d.u[6] == 4 and !d.ent[1].isNone() and g.aliveUnit(d.ent[1]) != null and !d.ent[2].isNone() and c.pos(g, d.ent[2]) != null) snapTarget(g, d.ent[1], c.posOf(g, d.ent[2]), false);
        if (d.ent[2].isNone() or g.w.get(d.ent[2], .proj) == null or d.pt[3].x <= 0) {
            const grabbed = d.ent[1];
            if (d.u[6] == 3) spawnSphere(g, e, d.pt[1]) else if (!grabbed.isNone() and g.aliveUnit(grabbed) != null) snapTarget(g, grabbed, d.pt[1], true);
            d.u[6] = 0;
            d.ent[1..3].* = .{ .none, .none };
            d.pt[3].x = 0;
            const dmg = if (d.f[0] > 0) d.f[0] else c.abilityOf(h, 1).damage(h.rank[1], c.st(g, e).?.*);
            d.f[0] = 0;
            g.emit(.{ .area = .{ .p = d.pt[1], .dir = 0, .radius = K.w_r, .a = &def.abilities[1], .src = e } });
            for (c.effect.queryCircle(g, e, team, d.pt[1], K.w_r, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                if (d.perm_u >= 60) g.hit(.{ .src = e, .dst = dst, .amount = dmg * 0.12, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
                _ = c.applyCc(g, e, dst, .slow, 1.5, 0.25);
            }
        }
    }
    if ((d.u[7] & 0xF) > 0 or findOwnField(g, e, .ground_zone, K.t_r_q) != null) {
        if (!d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
            d.pt[2].x -= c.dt;
            while (d.pt[2].x <= 0) {
                d.pt[2].x += K.r_dt;
                var rem: u8 = d.u[7] & 0xF;
                const bi: u8 = d.u[7] >> 4;
                if (rem > 0) {
                    spawnRSphereBolt(g, e, pos.add(c.Vec2.fromAngle(c.dirTo(pos, c.posOf(g, d.ent[3])).angle() + (@as(f32, @floatFromInt(rem)) - 1.5) * 0.55).mul(55.0)), d.ent[3], d.pt[2].y, 1700.0, bi);
                    rem -= 1;
                } else if (findOwnField(g, e, .ground_zone, K.t_r_q)) |qf| {
                    const start = qf.p;
                    qf.* = .{};
                    spawnRSphereBolt(g, e, start, d.ent[3], d.pt[2].y, 1800.0, bi);
                } else break;
                d.u[7] = rem | (((bi + 1) & 0xF) << 4);
            }
        } else {
            d.u[7] = 0;
            for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.tag == K.t_r_q and f.owner.eql(e)) {
                f.tag = K.t_sph;
            };
        }
    }
    if (d.perm_u >= 40 and h.rank[0] > 0) {
        const q_cd = c.abilityOf(h, 0).cooldown(h.rank[0], c.st(g, e).?.*);
        if (h.spell.charges[0].max < 2) c.spellbook.initCharges(h, 0, 2, q_cd, 2) else h.spell.charges[0].recharge = @max(0.1, q_cd);
        if (h.spell.charges[0].charges > 0 and h.cd[0] > 1.25) h.cd[0] = 0;
    }
}

const t = c.std.testing;
test "syndra Q delays 0.6s with telegraph and spawns sphere, W grabs with tether and throws in arc, E launches sphere to stun" {
    var r = try c.Rig.init(.syndra);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6850, 7000);
    const h = c.hero(r.g, r.me).?;
    try t.expect(c.dyn(h).perm_u >= 80);
    r.cast(0, .{ .x = 6650, .y = 7000 });
    r.run(0.15);
    try t.expect(r.hasFx(.telegraph_ring) and countSpheres(r.g, r.me) == 0);
    r.run(0.55);
    try t.expectEqual(@as(u8, 1), countSpheres(r.g, r.me));
    const hp0 = r.foeHp(r.foe);
    r.cast(1, .{ .x = 6650, .y = 7000 });
    r.run(0.30);
    try t.expect(c.dyn(h).recast.active() and findOwnField(r.g, r.me, .tether, K.t_w) != null);
    r.cast(1, .{ .x = 6850, .y = 7000 });
    r.run(0.10);
    try t.expect(r.hasFx(.telegraph_ring));
    r.run(0.45);
    try t.expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .slow));
    r.foeAt(7200, 7000);
    r.cast(0, .{ .x = 6650, .y = 7000 });
    r.run(0.70);
    r.cast(2, .{ .x = 7200, .y = 7000 });
    r.run(0.10);
    try t.expect(r.hasFx(.telegraph_cone));
    r.run(0.55);
    try t.expect(r.hasBuff(r.foe, .stun));
}
test "syndra R fires 3 base + up to 4 active spheres staggered, drops spheres, and executes at 100 splinters" {
    var r = try c.Rig.init(.syndra);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6750, 7000);
    c.dyn(c.hero(r.g, r.me).?).perm_u = 120;
    for ([_]c.Vec2{ .{ .x = 6500, .y = 7050 }, .{ .x = 6500, .y = 6950 }, .{ .x = 6550, .y = 7050 }, .{ .x = 6550, .y = 6950 } }) |sp| spawnSphere(r.g, r.me, sp);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max * 0.20;
    r.cast(3, .{ .x = 6750, .y = 7000 });
    r.run(1.2);
    try t.expect(!c.unit(r.g, r.foe).?.alive);
}

const c = @import("common.zig");

const K = .{ .q_rng = @as(f32, 925), .q_spd = @as(f32, 1700), .q_w = @as(f32, 50), .w_rng = @as(f32, 650), .w_spd = @as(f32, 2500), .w_ttl = @as(f32, 5.0), .e_rad = @as(f32, 315), .e_refund = @as(f32, 2.0), .r_rng = @as(f32, 625), .r_dash = @as(f32, 0.6), .r_mark = @as(f32, 3.0), .r_ttl = @as(f32, 6.0), .p_cd = @as(f32, 10.0), .q_win = @as(f32, 0.8), .dm_tag = @as(f32, 814.0) };

pub const def: c.data.HeroDef = .{
    .name = "劫",
    .title = "影流之主",
    .role = "刺客",
    .lore = "执掌禁断影术的忍者宗师，借影分身同步斩击并在死亡标记爆发前收割猎物。",
    .passive = .{ "影忍法！灭魂劫", "普攻对生命值低于50%的敌人造成6–10%目标最大生命值的额外魔法伤害（同一目标10秒冷却）。" },
    .base = .{ .hp = 654, .mp = 200, .hp_regen = 1.4, .mp_regen = 0, .ad = 63, .armor = 32, .mr = 32, .attack_speed = 0.651, .ms = 345, .range = 125 },
    .per = .{ .hp = 99, .hp_regen = 0.13, .ad = 3.4, .armor = 4.7, .mr = 2.05, .as_pct = 0.033 },
    .projectile_speed = 0,
    .visual_base = .ash,
    .resource = .energy,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .eclipse, .ionian_boots, .bastionbreaker, .black_cleaver, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{ .name = "影奥义！诸刃", .desc = "劫与所有影分身同时向指针方向投掷手里剑，造成80–240(+100%额外AD)物理伤害；命中同一目标时回复W被动能量。", .kind = .special, .style = .bolt_phys, .cd = 6, .mana = 75, .dmg = 80, .dmg_per = 40, .ad = 1.0, .dtype = .physical, .range = K.q_rng, .radius = K.q_w, .speed = K.q_spd, .pierce = true, .windup = 0.25, .recover = 0.1 },
        .{ .name = "影奥义！分身", .desc = "向目标位置派出不可选中的影分身持续5秒，复制Q和E；再次激活与影分身交换位置。本体与分身命中同一目标回复30–50能量。", .kind = .special, .style = .summon_cast, .cd = 20, .cd_per = 1, .mana = 40, .range = K.w_rng, .radius = K.w_rng, .windup = 0.05, .recover = 0.05 },
        .{ .name = "影奥义！鬼斩", .desc = "劫与所有影分身对周围315码造成70–170(+80%额外AD)物理伤害；分身命中减速25–45%，本体每命中一名英雄减少W2秒冷却。", .kind = .special, .style = .arc_slash, .cd = 5, .cd_per = 0.5, .mana = 40, .dmg = 70, .dmg_per = 25, .ad = 0.8, .dtype = .physical, .range = K.e_rad, .radius = K.e_rad, .windup = 0, .recover = 0.05 },
        .{ .name = "禁奥义！瞬狱影杀阵", .desc = "不可选中0.6秒并突袭目标英雄，在起点留下影分身并标记目标3秒；期间存储30–55%伤害后引爆100%AD+存储伤害，可再次激活换位。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 10, .mana = 0, .dtype = .physical, .range = K.r_rng, .radius = K.r_rng, .windup = 0.05, .recover = 0.05 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn refundEnergy(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const gain = if (h.rank[1] == 0) 0 else 30.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
    if (gain > 0) h.mp = @min(if (c.st(g, e)) |st| st.mp else 200.0, h.mp + gain);
}
fn fxQRect(g: *c.Game, from: c.Vec2, to: c.Vec2, dur: f32, team: u8) f32 {
    const dir = c.dirTo(from, to);
    g.fx(from, .{ .kind = .telegraph_rect, .dur = dur, .radius = K.q_rng, .width = K.q_w, .dir = dir.angle(), .to = from.add(dir.mul(K.q_rng)), .team = team, .color = c.style.vfx_pal.blood });
    return dir.angle();
}
fn warpStop(g: *c.Game, e: c.Entity, to: c.Vec2, face: ?f32) void {
    if (c.pos(g, e)) |pos| {
        pos.p = to;
        pos.prev = to;
        if (face) |ang| pos.face = ang;
    }
    if (c.mov(g, e)) |m| c.movement.stop(m);
}
fn landWShadow(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, pos: c.Vec2, dir_ang: f32) void {
    h.kit.dyn.u[7] = 0;
    h.kit.dyn.f[10] = 0;
    killShadow(g, &h.kit.dyn.ent[0]);
    h.kit.dyn.ent[0] = spawnShadow(g, e, team, pos, dir_ang, K.w_ttl, 1);
    h.kit.dyn.u[0] = 0;
    g.emit(.{ .area = .{ .p = pos, .dir = dir_ang, .radius = 120, .a = &def.abilities[1], .src = e, .variant = 1 } });
}
fn resetRMark(d: *c.kits.DynState, clear_tgt: bool) void {
    d.f[7] = 0;
    d.f[8] = 0;
    d.f[11] = 0;
    if (clear_tgt) d.ent[2] = .none;
}
fn markEHit(buf: *[32]c.Entity, n: *usize, dst: c.Entity) bool {
    for (buf[0..n.*]) |prev| if (prev.eql(dst)) return false;
    if (n.* < buf.len) {
        buf[n.*] = dst;
        n.* += 1;
    }
    return true;
}
fn shadowSlotReady(g: *const c.Game, shadow: c.Entity, swapped: u8) bool {
    return swapped == 0 and !shadow.isNone() and c.unit(g, shadow) != null and c.unit(g, shadow).?.alive;
}
fn spawnShadow(g: *c.Game, owner: c.Entity, team: u8, pos: c.Vec2, face: f32, ttl: f32, tag: u8) c.Entity {
    const sh = c.summon.spawn(g, .{ .owner = owner, .team = team, .kind = .clone, .p = pos, .hp = 1000, .ad = 0, .armor = 0, .mr = 0, .ms = 0, .range = 0, .attack_speed = 0.01, .radius = 40, .ttl = ttl, .leash = 0, .untargetable = true, .tag = tag });
    if (c.pos(g, sh)) |sp| sp.face = face;
    return sh;
}
fn killShadow(g: *c.Game, slot_ent: *c.Entity) void {
    if (slot_ent.isNone()) return;
    if (c.unit(g, slot_ent.*)) |u| u.alive = false;
    g.w.kill(slot_ent.*);
    slot_ent.* = .none;
}
fn swapWithShadow(g: *c.Game, e: c.Entity, shadow: c.Entity, slot: u8, variant: u8) bool {
    if (g.aliveUnit(shadow) == null) return false;
    const old_p = (c.pos(g, e) orelse return false).p;
    const sh_pos = c.pos(g, shadow) orelse return false;
    const target_p = c.kits.clampPos(g, e, g.nav.snap(sh_pos.p));
    warpStop(g, e, target_p, null);
    sh_pos.p = old_p;
    sh_pos.prev = old_p;
    for ([2]c.Vec2{ old_p, target_p }) |ep| g.emit(.{ .area = .{ .p = ep, .dir = c.dirTo(old_p, target_p).angle(), .radius = 120, .a = &def.abilities[slot], .src = e, .variant = variant } });
    return true;
}
fn activeShadows(g: *c.Game, h: *const c.comp.Hero) [2]c.Entity {
    const d = c.dynConst(h);
    return .{ if (g.aliveUnit(d.ent[0]) != null) d.ent[0] else .none, if (g.aliveUnit(d.ent[1]) != null) d.ent[1] else .none };
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => c.manaLinear(h.rank[0], 75, -5),
        1 => if (h.kit.dyn.u[0] == 0 and !h.kit.dyn.ent[0].isNone()) 0 else c.manaLinear(h.rank[1], 40, -5),
        else => c.data.hero(h.kind).abilities[slot].mana,
    };
}
pub fn untargetable(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[6] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, _: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const tu = c.unit(g, target) orelse return .{};
    if (tu.kind.structure()) return .{};
    const thp = c.hp(g, target) orelse return .{};
    if (thp.hp > thp.max * 0.50) return .{};
    const d = c.dyn(h);
    const cd_ptr = if (c.hero(g, target)) |th| &d.f[th.slot] else &d.f[9];
    if (cd_ptr.* > 0) return .{};
    cd_ptr.* = K.p_cd;
    return .{ .magic_bonus = thp.max * (if (h.level >= 17) @as(f32, 0.10) else if (h.level >= 7) @as(f32, 0.08) else @as(f32, 0.06)) };
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    const d = c.dynConst(h);
    if (slot == 1 and d.u[7] != 0) return false;
    if (slot != 3) return true;
    if (d.f[6] <= 0 and shadowSlotReady(g, d.ent[1], d.u[1])) return true;
    const my_pos = c.posOf(g, e);
    const tgt = c.nearestHero(g, e, cursor orelse my_pos, K.r_rng);
    return !tgt.isNone() and c.posOf(g, tgt).dist(my_pos) <= K.r_rng + c.radiusOf(g, tgt) + 15.0;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 1 and shadowSlotReady(g, d.ent[0], d.u[0]) and swapWithShadow(g, e, d.ent[0], 1, 2)) {
        d.u[0] = 1;
        return true;
    }
    if (slot == 3 and d.f[6] <= 0 and shadowSlotReady(g, d.ent[1], d.u[1]) and swapWithShadow(g, e, d.ent[1], 3, 4)) {
        d.u[1] = 1;
        return true;
    }
    return false;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[5] = 0;
    for ([7]usize{ 0, 1, 2, 3, 4, 5, 9 }) |i| c.tickDown(&d.f[i], c.dt);
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d.u[6] == 0) {
            d.u[6] = 1;
            const dur = h.cast.t + c.dt;
            const team = c.teamOf(g, e);
            _ = fxQRect(g, c.posOf(g, e), h.cast.at, dur, team);
            for (activeShadows(g, h)) |sh| if (!sh.isNone()) {
                const ang = fxQRect(g, c.posOf(g, sh), h.cast.at, dur, team);
                if (c.pos(g, sh)) |ps| ps.face = ang;
            };
        }
    } else d.u[6] = 0;
    if (d.u[7] != 0 and c.tickWindow(&d.f[10])) landWShadow(g, e, h, c.teamOf(g, e), d.pt[0], c.dirTo(c.posOf(g, e), d.pt[0]).angle());
    for ([2]*c.Entity{ &d.ent[0], &d.ent[1] }) |sh_ptr| if (!sh_ptr.isNone()) {
        if (g.aliveUnit(sh_ptr.*) == null) {
            sh_ptr.* = .none;
        } else {
            if (c.ord(g, sh_ptr.*)) |ord| ord.* = .{};
            if (c.mov(g, sh_ptr.*)) |mov| c.movement.stop(mov);
        }
    };
    if (c.tickWindow(&d.f[6])) {
        const tgt = d.ent[2];
        if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
            const tp = c.posOf(g, tgt);
            const dir = c.dirTo(c.posOf(g, e), tp);
            const land = c.kits.clampPos(g, e, g.nav.snap(tp.add(dir.mul(90.0))));
            warpStop(g, e, land, tp.sub(land).angle());
            resetRMark(d, false);
            d.f[7] = K.r_mark;
            c.addBuff(g, tgt, .{ .kind = .stats, .value = K.dm_tag, .time = K.r_mark, .dur = K.r_mark, .src = e });
            g.emit(.{ .area = .{ .p = tp, .dir = dir.angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 2 } });
        } else resetRMark(d, true);
    }
    if (d.f[7] > 0) {
        const tgt = d.ent[2];
        if (tgt.isNone() or g.aliveUnit(tgt) == null) resetRMark(d, true) else {
            d.f[7] -= c.dt;
            if (d.f[7] > 0 and d.f[7] <= 0.15 and d.f[11] == 0) {
                d.f[11] = 1;
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 120, .a = &def.abilities[3], .src = e, .variant = 5 } });
            }
            if (d.f[7] <= 0) {
                const stored = d.f[8];
                resetRMark(d, true);
                const pop_dmg = c.st(g, e).?.*.ad + stored * (0.30 + 0.125 * @as(f32, @floatFromInt(c.rankIdx(h.rank[3], 3))));
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 120, .a = &def.abilities[3], .src = e, .variant = 3 } });
                g.hit(.{ .src = e, .dst = tgt, .amount = pop_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
            }
        }
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (d.f[7] > 0 and !d.ent[2].isNone() and dst.eql(d.ent[2]) and dealt > 0) d.f[8] += dealt;
    if (d.f[5] > 0 and d.u[5] == 0 and d.u[4] == 0 and flags.ability and !flags.proc and !tu.kind.structure()) {
        if (c.hero(g, dst)) |dh| {
            const bit: u8 = @as(u8, 1) << @intCast(dh.slot);
            if ((d.u[3] & bit) == 0) {
                d.u[3] |= bit;
                return;
            }
        } else if (d.ent[3].isNone() or !d.ent[3].eql(dst)) {
            d.ent[3] = dst;
            return;
        }
        d.u[4] = 1;
        refundEnergy(g, src, h);
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e).?;
    const my_pos = c.posOf(ctx.g, ctx.e);
    const a = ctx.spell.def;
    switch (ctx.spell.origin_slot) {
        0 => {
            const dmg = 80.0 + 40.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + bonusAd(ctx.h, ctx.stats);
            d.f[5] = K.q_win;
            d.u[3..5].* = .{ 0, 0 };
            d.ent[3] = .none;
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, dmg, K.q_spd, K.q_rng, K.q_w, true);
            for (activeShadows(ctx.g, ctx.h)) |sh| if (!sh.isNone()) {
                const sp = c.posOf(ctx.g, sh);
                const dir = c.dirTo(sp, ctx.cursor);
                if (c.pos(ctx.g, sh)) |ps| ps.face = dir.angle();
                _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, a, dmg, .{ .start = sp.add(dir.mul(40.0)), .dir = dir, .speed = K.q_spd, .range = K.q_rng, .width = K.q_w, .dtype = a.dtype, .pierce = true, .vfx_slot = 0 });
            };
        },
        1 => {
            killShadow(ctx.g, &d.ent[0]);
            const dir = c.dirTo(my_pos, ctx.cursor);
            const spawn_p = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(my_pos.add(dir.mul(@min(ctx.cursor.dist(my_pos), K.w_rng)))));
            const fly_dist = spawn_p.dist(my_pos);
            const fly_dur = fly_dist / K.w_spd;
            d.u[0] = 0;
            if (fly_dur > c.dt * 1.5) {
                _ = c.spawnLinear(ctx.g, ctx.e, spawn_p, a, 0, .{ .start = my_pos, .dir = c.dirTo(my_pos, spawn_p), .speed = K.w_spd, .range = fly_dist, .width = 45, .dtype = .magic, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 1 });
                d.pt[0] = spawn_p;
                d.f[10] = fly_dur;
                d.u[7] = 1;
            } else landWShadow(ctx.g, ctx.e, ctx.h, u.team, spawn_p, dir.angle());
        },
        2 => {
            const dmg = 70.0 + 25.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + 0.8 * bonusAd(ctx.h, ctx.stats);
            const slow_amt = 0.25 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)));
            d.u[2] = 0;
            d.u[5] = 1;
            var hit_buf: [32]c.Entity = @splat(.none);
            var hit_n: usize = 0;
            const my_face = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0;
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = my_face, .radius = K.e_rad, .a = a, .src = ctx.e } });
            for (c.effect.queryCircle(ctx.g, ctx.e, u.team, my_pos, K.e_rad, .{}).slice()) |dst| {
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                if (c.unit(ctx.g, dst)) |tu| if (tu.kind == .hero) c.tickDown(&ctx.h.cd[1], K.e_refund);
                _ = markEHit(&hit_buf, &hit_n, dst);
            }
            for (activeShadows(ctx.g, ctx.h)) |sh| if (!sh.isNone()) {
                const sp = c.posOf(ctx.g, sh);
                ctx.g.emit(.{ .area = .{ .p = sp, .dir = if (c.pos(ctx.g, sh)) |ps| ps.face else my_face, .radius = K.e_rad, .a = a, .src = ctx.e } });
                for (c.effect.queryCircle(ctx.g, ctx.e, u.team, sp, K.e_rad, .{}).slice()) |dst| {
                    _ = c.applyCc(ctx.g, ctx.e, dst, .slow, 1.5, slow_amt);
                    if (markEHit(&hit_buf, &hit_n, dst)) ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style }) else if (d.u[2] == 0) {
                        d.u[2] = 1;
                        refundEnergy(ctx.g, ctx.e, ctx.h);
                    }
                }
            };
        },
        3 => {
            const tgt = c.nearestHero(ctx.g, ctx.e, ctx.cursor, K.r_rng);
            if (tgt.isNone()) {
                ctx.h.cd[3] = 0;
                return;
            }
            const tp = c.posOf(ctx.g, tgt);
            killShadow(ctx.g, &d.ent[1]);
            d.ent[1] = spawnShadow(ctx.g, ctx.e, u.team, my_pos, c.dirTo(my_pos, tp).angle(), K.r_ttl, 2);
            d.u[1] = 0;
            d.ent[2] = tgt;
            d.f[6] = K.r_dash;
            resetRMark(d, false);
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(my_pos, tp).angle(), .radius = 140, .a = a, .src = ctx.e, .variant = 1 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    switch (ctx.slot) {
        3 => if (d.ent[1].isNone() and ctx.ehp.hp < ctx.ehp.max * 0.85) return c.aiTarget(ctx, K.r_rng * 0.92),
        1 => if (d.ent[0].isNone() and d.u[7] == 0) return c.aiTarget(ctx, K.w_rng * 1.15),
        2 => {
            var in_e = ctx.dist <= K.e_rad * 0.9;
            if (!in_e) for (activeShadows(ctx.g, ctx.h)) |sh| if (!sh.isNone() and c.posOf(ctx.g, sh).dist(ctx.tp) <= K.e_rad * 0.9) {
                in_e = true;
                break;
            };
            if (in_e) return ctx.cast(ctx.p);
        },
        0 => return c.aiLead(ctx, K.q_rng * 0.92, 0.2),
        else => {},
    }
    return false;
}

const t = c.std.testing;
fn hasZedArea(g: *c.Game, slot: usize, variant: ?u8) usize {
    var n: usize = 0;
    for (g.events.items) |ev| if (ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[slot].name) and (variant == null or ev.area.variant == variant.?)) {
        n += 1;
    };
    return n;
}
fn goZed(r: *c.Rig, slot: u8, at: c.Vec2, sec: ?f32) void {
    r.g.events.clearRetainingCapacity();
    r.cast(slot, at);
    if (sec) |s| r.run(s);
}
test "zed kit" {
    var r = try c.Rig.init(.zed);
    defer r.deinit();
    r.maxFoe();
    const start = r.myPos();
    const foe_pos = start.add(.{ .x = 400, .y = 0 });
    r.foeAt(foe_pos.x, foe_pos.y);
    const h = c.hero(r.g, r.me).?;
    try t.expectEqual(@as(f32, 200), c.st(r.g, r.me).?.mp);
    const w_pos = start.add(.{ .x = 300, .y = 0 });
    goZed(&r, 1, w_pos, 0.25);
    const w_shadow = h.kit.dyn.ent[0];
    try t.expect(!w_shadow.isNone() and c.kits.untargetable(r.g, w_shadow) and hasZedArea(r.g, 1, 1) > 0);
    h.mp = 120;
    goZed(&r, 0, foe_pos, 0.05);
    var fq = r.g.w.query(&.{.fx});
    try t.expect(while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == K.q_w) break true;
    } else false);
    r.run(0.45);
    goZed(&r, 2, foe_pos, 0.2);
    try t.expectEqual(@as(usize, 2), hasZedArea(r.g, 2, null));
    goZed(&r, 1, w_pos, null);
    try t.expect(r.myPos().dist(start) > 200 and hasZedArea(r.g, 1, 2) == 2);
    r.foeAt(r.myPos().x + 350, r.myPos().y);
    const hp0 = r.foeHp(r.foe);
    goZed(&r, 3, r.foePos(), 0.2);
    try t.expect(c.kits.untargetable(r.g, r.me) and !h.kit.dyn.ent[1].isNone());
    r.run(0.6);
    try t.expect(for (c.buf(r.g, r.foe).?.list) |bx| {
        if (bx.kind == .stats and bx.value == K.dm_tag and bx.time > 0) break true;
    } else false);
    r.attack(r.foe);
    r.run(3.3);
    try t.expect(r.foeHp(r.foe) < hp0);
    for ([_]u8{ 1, 2, 5, 3 }) |v| try t.expect(hasZedArea(r.g, 3, v) > 0);
    const p_before_r2 = r.myPos();
    goZed(&r, 3, p_before_r2, null);
    try t.expect(r.myPos().dist(p_before_r2) > 100 and hasZedArea(r.g, 3, 4) == 2);
}

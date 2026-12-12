const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 700), .w_r = @as(f32, 600), .w_spd = @as(f32, 1450), .w_rad = @as(f32, 240), .e_r = @as(f32, 950), .e_spd = @as(f32, 1750), .e_w = @as(f32, 55), .q_m = @as(f32, 11.0), .rq_m = @as(f32, 12.0), .e_t = @as(f32, 13.0), .re_t = @as(f32, 14.0) };

pub const def: c.data.HeroDef = .{
    .name = "乐芙兰",
    .title = "诡术妖姬",
    .role = "刺客",
    .lore = "黑色玫瑰的幻术大师，以镜像法术与突如其来的诡谲位移粉碎敌人。",
    .passive = .{ "镜像", "生命值跌破40%时，乐芙兰会隐形1秒并召唤一个持续8秒的分身（冷却60秒）。" },
    .base = .{ .hp = 598, .mp = 400, .hp_regen = 7.5, .mp_regen = 8.0, .ad = 55, .armor = 22, .mr = 30, .attack_speed = 0.658, .ms = 340, .range = 525 },
    .per = .{ .hp = 111, .mp = 55, .hp_regen = 0.55, .mp_regen = 0.8, .ad = 2.2, .armor = 4.7, .mr = 1.3, .as_pct = 0.015 },
    .projectile_speed = 1700,
    .visual_base = .aatrox,
    .resource = .mana,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .void_staff, .zhonyas, .liandrys },
    .abilities = .{
        .{ .name = "恶意魔印", .desc = "发射一颗法球造成魔法伤害并标记目标3.5秒。乐芙兰的下一次技能命中会引爆印记造成额外魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 6.0, .mana = 50, .dmg = 65, .dmg_per = 25, .ap = 0.4, .dtype = .magic, .range = K.q_r, .speed = 1400, .windup = 0.25, .recover = 0.05 },
        .{ .name = "魔影迷踪", .desc = "向目标位置突进，对范围内的敌人造成魔法伤害并留下一个持续4秒的返回印记，可再次施放闪回原地。", .kind = .special, .style = .dash_strike, .cd = 15.0, .cd_per = 1.25, .mana = 70, .dmg = 75, .dmg_per = 40, .ap = 0.8, .dtype = .magic, .range = K.w_r, .radius = K.w_rad, .speed = K.w_spd, .windup = 0.05, .recover = 0.05 },
        .{ .name = "幻影锁链", .desc = "射出一条链条造成基础魔法伤害并禁锢目标1.5秒，若未被挣脱则会在1.5秒后造成禁锢与额外魔法伤害。", .kind = .special, .style = .ult_control, .cd = 14.0, .cd_per = 0.75, .mana = 50, .dmg = 50, .dmg_per = 20, .ap = 0.4, .dtype = .magic, .range = K.e_r, .radius = K.e_w, .speed = K.e_spd, .windup = 0.25, .recover = 0.05 },
        .{ .name = "故技重施", .desc = "施放乐芙兰最近使用过的一项基础技能（Q、W或E）的强化模仿版，随R等级成长。", .kind = .special, .style = .ult_burst, .cd = 45.0, .cd_per = 10.0, .mana = 0, .dmg = 150, .dmg_per = 150, .ap = 0.8, .dtype = .magic, .range = K.e_r, .radius = K.w_rad, .speed = K.w_spd, .windup = 0, .recover = 0 },
    },
};

fn markBuff(g: *c.Game, src: c.Entity, dst: c.Entity, val: f32, dur: ?f32) void {
    const bf = c.buf(g, dst) orelse return;
    var changed = false;
    for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
        if (dur) |t| {
            bx.time = t;
            return;
        }
        bx.* = .{};
        changed = true;
    };
    if (dur) |t| bf.add(.{ .kind = .stats, .value = val, .time = t, .src = src }) else if (changed) bf.settle();
}
fn clearSigilMarks(g: *c.Game, src: c.Entity, dst: c.Entity) void {
    markBuff(g, src, dst, K.q_m, null);
    markBuff(g, src, dst, K.rq_m, null);
}
fn clearPadField(g: *c.Game, owner: c.Entity, pad_slot: u8) void {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(owner) and f.slot == pad_slot) {
        f.* = .{};
    };
}
fn findTargetNear(g: *c.Game, e: c.Entity, max_range: f32, cursor: ?c.Vec2) c.Entity {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > max_range) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn blinkBack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, pad: c.Vec2, is_mimic: bool) void {
    const pos = c.pos(g, e) orelse return;
    const old_pos = pos.p;
    const pad_slot: u8 = if (is_mimic) 3 else 1;
    clearPadField(g, e, pad_slot);
    g.flash(old_pos, e, .blink);
    const dst = c.kits.clampPos(g, e, g.nav.snap(pad));
    pos.p = dst;
    pos.prev = dst;
    if (c.ord(g, e)) |o| o.* = .{};
    if (c.mov(g, e)) |m| c.movement.stop(m);
    g.flash(dst, e, .blink);
    const ab = &c.data.hero(h.kind).abilities[pad_slot];
    const variant: u8 = if (is_mimic) 3 else 2;
    g.emit(.{ .area = .{ .p = old_pos, .dir = pos.face, .radius = 120, .a = ab, .src = e, .variant = variant } });
    g.emit(.{ .area = .{ .p = dst, .dir = pos.face, .radius = 120, .a = ab, .src = e, .variant = variant } });
}
fn detonateSigil(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[4] <= 0 or !dst.eql(d.ent[0])) return;
    const mark_dmg = d.f[5];
    const is_rq = d.u[4] == 1;
    d.f[4..6].* = .{ 0, 0 };
    d.u[4] = 0;
    d.ent[0] = .none;
    clearSigilMarks(g, src, dst);
    const ab = &c.data.hero(h.kind).abilities[if (is_rq) @as(usize, 3) else 0];
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 120, .a = ab, .src = src, .variant = if (is_rq) 2 else 1 } });
    if (mark_dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = mark_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .dash_strike });
}
fn applySigil(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, mark_dmg: f32, is_rq: bool) void {
    const d = c.dyn(h);
    clearSigilMarks(g, src, dst);
    d.ent[0] = dst;
    d.f[4..6].* = .{ 3.5, mark_dmg };
    d.u[4] = @intFromBool(is_rq);
    markBuff(g, src, dst, if (is_rq) K.rq_m else K.q_m, 3.5);
}
fn rTableDmg(rank: u8, vals: [3]f32, ap_ratio: f32, st: c.data.Stats) f32 {
    return vals[c.rankIdx(rank, 3)] + ap_ratio * st.ap;
}
fn eTetherDmg(e_rank: u8, st: c.data.Stats) f32 {
    return ([5]f32{ 70, 110, 150, 190, 230 })[c.rankIdx(e_rank, 5)] + 0.7 * st.ap;
}
fn tickTether(g: *c.Game, e: c.Entity, h: *c.comp.Hero, field_slot: *u8, target: *c.Entity, last_left: *f32, is_re: bool) void {
    if (field_slot.* == 0) return;
    const f = &g.fields.list[field_slot.* - 1];
    if (f.kind == .tether and f.owner.eql(e) and f.target.eql(target.*)) {
        last_left.* = f.left;
        return;
    }
    if (!target.*.isNone()) markBuff(g, e, target.*, if (is_re) K.re_t else K.e_t, null);
    if (last_left.* <= c.dt * 1.5 and g.aliveUnit(target.*) != null) {
        const st = c.st(g, e).?.*;
        const dmg = if (is_re) rTableDmg(h.rank[3], .{ 140, 280, 420 }, 0.8, st) else eTetherDmg(h.rank[2], st);
        _ = c.applyCc(g, e, target.*, .root, 1.5, if (is_re) @as(f32, 2.0) else 1.0);
        const ab = &c.data.hero(h.kind).abilities[if (is_re) @as(usize, 3) else 2];
        g.emit(.{ .area = .{ .p = c.posOf(g, target.*), .dir = 0, .radius = 115, .a = ab, .src = e, .variant = if (is_re) 4 else 0 } });
        if (dmg > 0) g.hit(.{ .src = e, .dst = target.*, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ab.style });
    }
    field_slot.* = 0;
    target.* = .none;
    last_left.* = 0;
}

pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, _: f32, _: c.data.DamageType) void {
    const hp = c.hp(g, e) orelse return;
    if (hp.hp <= 0 or max_hp <= 0 or hp.hp >= max_hp * 0.40 or h.kit.dyn.f[0] > 0) return;
    h.kit.dyn.f[0..2].* = .{ 60.0, 1.0 };
    const u = c.unit(g, e) orelse return;
    u.reveal = 0;
    u.stealth = .invisible;
    const st = c.st(g, e).?.*;
    const spawn_p = c.posOf(g, e).add(c.Vec2.fromAngle(g.prng.random().float(f32) * c.std.math.tau).mul(65.0));
    _ = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .clone, .p = spawn_p, .hp = max_hp * 0.8, .ad = 0, .armor = st.armor, .mr = st.mr, .ms = st.ms, .range = st.range, .attack_speed = st.attack_speed, .proj_speed = 1700, .radius = u.radius, .ttl = 8.0, .leash = 1200, .tag = 1 });
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot < 3) h.kit.dyn.u[0] = slot + 1;
    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] = 0;
        if (c.unit(g, e)) |u| u.stealth = .none;
    }
}
pub fn castWindup(h: *const c.comp.Hero, slot: u8) ?f32 {
    return if (slot == 3 and h.kit.dyn.u[0] >= 1 and h.kit.dyn.u[0] <= 3) ([3]f32{ 0.25, 0.05, 0.25 })[h.kit.dyn.u[0] - 1] else null;
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return if (slot == 3) h.kit.dyn.u[0] else 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return switch (slot) {
        0 => !findTargetNear(g, e, K.q_r, cursor).isNone(),
        3 => h.kit.dyn.f[10] > 0 or h.kit.dyn.u[0] == 2 or h.kit.dyn.u[0] == 3 or (h.kit.dyn.u[0] == 1 and !findTargetNear(g, e, K.q_r, cursor).isNone()),
        else => true,
    };
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const b = c.buf(g, e) orelse return false;
    const d = c.dyn(h);
    const is_r = slot == 3;
    if (!((slot == 1 and d.f[9] > 0) or (is_r and d.f[10] > 0))) return false;
    if (d.u[1] == @as(u8, if (is_r) 2 else 1) or c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
    const idx: usize = if (is_r) 1 else 0;
    blinkBack(g, e, h, d.pt[idx], is_r);
    d.f[9 + idx] = 0;
    return true;
}
fn castSigilOrb(g: *c.Game, e: c.Entity, a: *const c.data.Ability, dmg: f32, cursor: c.Vec2, is_mimic: bool) void {
    const target = findTargetNear(g, e, K.q_r, cursor);
    if (target.isNone()) return;
    _ = c.spawnHoming(g, e, target, a, dmg, .{ .speed = 1400, .dtype = .magic, .size = 24, .vfx_slot = if (is_mimic) 3 else 0, .vfx_variant = @intFromBool(is_mimic), .hit_style = a.style });
}
fn castChain(g: *c.Game, e: c.Entity, a: *const c.data.Ability, dmg: f32, cursor: c.Vec2, is_mimic: bool) void {
    _ = c.spawnLinear(g, e, cursor, a, dmg, .{ .speed = K.e_spd, .range = K.e_r, .width = K.e_w, .vfx_slot = if (is_mimic) 3 else 2, .vfx_variant = if (is_mimic) 2 else 0, .hit_style = a.style });
}
fn castDistortion(g: *c.Game, e: c.Entity, h: *c.comp.Hero, dmg: f32, cursor: c.Vec2, is_mimic: bool) void {
    const start_pos = c.posOf(g, e);
    if (!c.dashUnit(g, e, .{ .cursor = cursor, .range = K.w_r, .speed = K.w_spd, .wall_mode = .cross_if_landable })) return;
    const m = c.mov(g, e).?;
    if (m.dash_t > 0) {
        const d = c.dyn(h);
        const pad_slot: u8 = if (is_mimic) 3 else 1;
        clearPadField(g, e, pad_slot);
        if (c.spawnZone(g, e, start_pos, 95, 4.0, .{ .slot = pad_slot })) |f| f.dir = c.dirTo(start_pos, cursor).angle();
        d.u[1] = if (is_mimic) 2 else 1;
        d.f[6] = dmg;
        d.pt[if (is_mimic) @as(usize, 1) else 0] = start_pos;
        d.f[if (is_mimic) @as(usize, 10) else 9] = 4.0;
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    switch (ctx.slot) {
        0 => {
            ctx.h.kit.dyn.f[2] = ctx.dmg;
            castSigilOrb(ctx.g, ctx.e, a, ctx.dmg, ctx.cursor, false);
        },
        1 => castDistortion(ctx.g, ctx.e, ctx.h, ctx.dmg, ctx.cursor, false),
        2 => castChain(ctx.g, ctx.e, a, ctx.dmg, ctx.cursor, false),
        3 => switch (ctx.h.kit.dyn.u[0]) {
            1 => {
                ctx.h.kit.dyn.f[3] = rTableDmg(ctx.spell.rank, .{ 140, 280, 420 }, 0.8, ctx.stats);
                castSigilOrb(ctx.g, ctx.e, a, rTableDmg(ctx.spell.rank, .{ 70, 140, 210 }, 0.4, ctx.stats), ctx.cursor, true);
            },
            2 => castDistortion(ctx.g, ctx.e, ctx.h, rTableDmg(ctx.spell.rank, .{ 150, 300, 450 }, 0.8, ctx.stats), ctx.cursor, true),
            3 => castChain(ctx.g, ctx.e, a, rTableDmg(ctx.spell.rank, .{ 70, 140, 210 }, 0.4, ctx.stats), ctx.cursor, true),
            else => {},
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc) return;
    const dst_pos = c.posOf(g, dst);
    const abs = &c.data.hero(h.kind).abilities;
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (!p.src.eql(src) or !p.flags.ability) continue;
        const ppos = pr.get(.pos);
        if (p.mode == .homing and p.target.eql(dst) and ppos.p.dist(dst_pos) <= p.speed * c.dt + 5.0 and (p.ability == &abs[0] or p.ability == &abs[3])) {
            const is_rq = p.ability == &abs[3];
            p.target = .none;
            detonateSigil(g, src, dst, h);
            applySigil(g, src, dst, h, h.kit.dyn.f[if (is_rq) @as(usize, 3) else 2], is_rq);
            return;
        }
        if (p.mode == .linear and (p.ability == &abs[2] or p.ability == &abs[3]) and c.Vec2.segDist(dst_pos, ppos.prev, ppos.p) <= p.width + tu.radius + 5.0) {
            p.flags.ability = false;
            detonateSigil(g, src, dst, h);
            const is_re = p.ability == &abs[3];
            const st = c.st(g, src).?.*;
            const tether_dmg = if (is_re) rTableDmg(h.rank[3], .{ 140, 280, 420 }, 0.8, st) else eTetherDmg(h.rank[2], st);
            if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), 885, 1.5, tether_dmg, .magic)) |idx| {
                var f = &g.fields.list[idx];
                f.follow_owner = true;
                f.resolve_pull = false;
                f.slot = if (is_re) 3 else 2;
                markBuff(g, src, dst, if (is_re) K.re_t else K.e_t, 1.5);
                h.kit.dyn.u[if (is_re) @as(usize, 3) else 2] = @intCast(idx + 1);
                h.kit.dyn.ent[if (is_re) @as(usize, 2) else 1] = dst;
                h.kit.dyn.f[if (is_re) @as(usize, 8) else 7] = 1.5;
            }
            return;
        }
    }
    detonateSigil(g, src, dst, h);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = c.unit(g, e) orelse return;
    if (!u.alive) return;
    const d = c.dyn(h);
    if (d.u[1] > 0 and (if (c.mov(g, e)) |m| m.dash_t else 0) <= 0) {
        const is_mimic = d.u[1] == 2;
        const dmg = d.f[6];
        d.u[1] = 0;
        d.f[6] = 0;
        const pos = c.posOf(g, e);
        const ab = &c.data.hero(h.kind).abilities[if (is_mimic) @as(usize, 3) else 1];
        _ = c.circleHit(g, e, pos, K.w_rad, ab, dmg, .{}, .{});
        g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(g, e)) |p| p.face else 0, .radius = K.w_rad, .a = ab, .src = e, .variant = @intFromBool(is_mimic) } });
    }
    c.tickDown(&d.f[0], c.dt);
    if (d.f[1] > 0) if (u.stealth != .invisible) {
        d.f[1] = 0;
    } else {
        u.reveal = 0;
        if (c.tickWindow(&d.f[1])) u.stealth = .none;
    };
    if (c.tickWindow(&d.f[4])) {
        const old_dst = d.ent[0];
        d.f[5] = 0;
        d.u[4] = 0;
        d.ent[0] = .none;
        if (!old_dst.isNone()) clearSigilMarks(g, e, old_dst);
    }
    c.tickDown(&d.f[9], c.dt);
    c.tickDown(&d.f[10], c.dt);
    tickTether(g, e, h, &d.u[2], &d.ent[1], &d.f[7], false);
    tickTether(g, e, h, &d.u[3], &d.ent[2], &d.f[8], true);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiTarget(ctx, K.q_r),
        1 => if (ctx.h.kit.dyn.f[9] > 0) (if (my_hp.hp < my_hp.max * 0.30) ctx.cast(ctx.tp) else false) else c.aiTarget(ctx, K.w_r + 120),
        2 => c.aiLead(ctx, K.e_r * 0.9, 0.2),
        3 => if (ctx.h.kit.dyn.f[10] > 0) (if (my_hp.hp < my_hp.max * 0.30) ctx.cast(ctx.tp) else false) else if (ctx.h.kit.dyn.u[0] != 0) c.aiTarget(ctx, K.q_r) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn lbRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.leblanc);
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
test "leblanc Q mark detonates on W and W2 blinks back to pad" {
    var r = try lbRig(6750);
    defer r.deinit();
    const start_pos: c.Vec2 = .{ .x = 6400, .y = 7000 };
    const enemy_pos = r.foePos();
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, enemy_pos, 0.7);
    const hp_q = r.foeHp(r.foe);
    try expect(hp_q < hp0 and c.dynConst(c.hero(r.g, r.me).?).f[4] > 0 and r.hasBuff(r.foe, .stats));
    go(&r, 1, enemy_pos, 0.5);
    try expect(r.foeHp(r.foe) < hp_q and c.dynConst(c.hero(r.g, r.me).?).f[4] <= 0 and !r.hasBuff(r.foe, .stats) and r.myPos().dist(start_pos) > 100.0);
    r.cast(1, enemy_pos);
    r.tick();
    try expect(r.myPos().dist(start_pos) < 30.0);
}
test "leblanc E tethers and roots after 1.5s without pulling, R mimics last ability" {
    var r = try lbRig(6800);
    defer r.deinit();
    const enemy_pos = r.foePos();
    const hp0 = r.foeHp(r.foe);
    go(&r, 2, enemy_pos, 0.6);
    const hp_e1 = r.foeHp(r.foe);
    try expect(hp_e1 < hp0 and c.dynConst(c.hero(r.g, r.me).?).u[0] == 3);
    r.run(1.5);
    const hp_e2 = r.foeHp(r.foe);
    try expect(hp_e2 < hp_e1 and r.hasBuff(r.foe, .root) and r.foePos().dist(enemy_pos) < 5.0);
    go(&r, 3, r.foePos(), 0.6);
    try expect(r.foeHp(r.foe) < hp_e2);
}
test "leblanc P mirror image triggers below 40% HP with invisibility and clone" {
    var r = try lbRig(6700);
    defer r.deinit();
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.45;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = php.max * 0.15, .dtype = .true_damage });
    r.tick();
    try expect(c.unit(r.g, r.me).?.stealth == .invisible and c.summon.countOwned(r.g, r.me, 1) == 1);
}
test "leblanc R mimics Q with windup and W with RW2 blink back" {
    var r = try lbRig(6750);
    defer r.deinit();
    const start_pos: c.Vec2 = .{ .x = 6400, .y = 7000 };
    const enemy_pos = r.foePos();
    go(&r, 0, enemy_pos, 0.7);
    const hp_q = r.foeHp(r.foe);
    go(&r, 3, enemy_pos, 0.7);
    const h = c.hero(r.g, r.me).?;
    try expect(r.foeHp(r.foe) < hp_q and h.kit.dyn.u[4] == 1);
    h.cd[3] = 0;
    h.cd[1] = 0;
    r.meAt(start_pos.x, start_pos.y);
    go(&r, 1, enemy_pos, 0.5);
    r.cast(1, enemy_pos);
    r.tick();
    h.cd[3] = 0;
    go(&r, 3, enemy_pos, 0.5);
    try expect(r.myPos().dist(start_pos) > 100.0);
    r.cast(3, enemy_pos);
    r.tick();
    try expect(r.myPos().dist(start_pos) < 30.0);
}

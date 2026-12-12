const c = @import("common.zig");

const q_range: f32 = 850.0;
const q_half_width: f32 = 60.0;
const w_shrine_radius: f32 = 75.0;
const w_charge_time: f32 = 5.0;
const r_radius: f32 = 350.0;
const tag_chime_ms: f32 = 721.0;
const tag_meep_recharge: f32 = 722.0;
const tag_combat_recent: f32 = 723.0;
const tag_e_cd: f32 = 724.0;
const Tag = enum(u8) { chime = 91, spawner, q, shrine, tunnel, r, q_fly, q_stun };

pub const def: c.data.HeroDef = .{
    .name = "巴德",
    .title = "流浪助手",
    .role = "辅助 / 游走",
    .lore = "星界之间的神秘旅者，收集散落的远古调和之音并引导小型灵体，在危难时刻以星界凝滞护佑世间平衡。",
    .passive = .{ "旅者召唤", "战场各处生成可拾取的调和之音（回蓝、经验与脱战移速），并每隔数秒吸引木灵强化普攻；收集调和之音将永久增强木灵伤害与附带减速/锥形溅射。" },
    .base = .{ .hp = 630, .mp = 350, .hp_regen = 1.1, .mp_regen = 1.2, .ad = 52, .armor = 34, .mr = 30, .attack_speed = 0.658, .ms = 335, .range = 500 },
    .per = .{ .hp = 119.15, .mp = 57.84, .hp_regen = 0.127, .mp_regen = 0.104, .ad = 3.471, .armor = 5.784, .mr = 1.504 },
    .projectile_speed = 1800,
    .visual_base = .irelia,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .zhonyas, .liandrys, .spirit_visage },
    .abilities = .{
        .{ .name = "宇宙束缚", .desc = "发射能量箭矢造成魔法伤害并减速 60%；命中后继续飞行 300 码，若命中地形或第二名敌人则眩晕所有受击目标。", .kind = .special, .style = .bolt_magic, .cd = 11, .cd_per = 1, .mana = 60, .dmg = 80, .dmg_per = 40, .ap = 0.80, .range = q_range, .radius = q_half_width, .speed = 1500.0, .dtype = .magic, .windup = 0.25, .recover = 0.1 },
        .{ .name = "守护者神殿", .desc = "充能至多 2 层的治疗神殿，5 秒内积蓄能量，友军经过时获得治疗与移速加成；敌人踩踏会摧毁神殿（最多 3 座）。", .kind = .special, .style = .mend, .cd = 0.5, .mana = 70, .range = 800, .radius = w_shrine_radius, .dtype = .magic, .windup = 0.25, .recover = 0.0 },
        .{ .name = "神奇旅程", .desc = "在目标方向地形上开启持续 10 秒的单向魔法通道，所有英雄均可穿行，友军穿行速度提升 33%。", .kind = .special, .style = .wall_field, .cd = 22, .cd_per = 1.5, .mana = 30, .range = 900, .dtype = .magic, .windup = 0.25, .recover = 0.0 },
        .{ .name = "命运调和", .desc = "向远处降下星界凝滞弧光，使范围内所有英雄、小兵、史诗野怪与防御塔进入 2.5 秒凝滞状态，并眩晕与显形敌方单位。", .kind = .special, .style = .ult_control, .cd = 110, .cd_per = 15, .mana = 100, .range = 3400, .radius = r_radius, .dtype = .magic, .windup = 0, .recover = 0 },
    },
};

fn findMarker(b: *const c.comp.Buffs, src: c.Entity, tag: f32) ?*const c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    return null;
}
fn addMarker(b: *c.comp.Buffs, src: c.Entity, tag: f32, dur: f32) void {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
        x.time = dur;
        x.dur = 0;
        return;
    };
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = src });
}
fn ensureWCharges(h: *c.comp.Hero) void {
    if (h.rank[1] >= 1 and h.spell.charges[1].max <= 1) {
        c.spellbook.initCharges(h, 1, 2, 18.0, 2);
        h.kit.dyn.u[2] = h.spell.charges[1].charges;
    }
}
fn meepDamage(chimes: u8, ap: f32) f32 {
    return 35.0 + 10.0 * @as(f32, @floatFromInt(chimes / 5)) + 0.40 * ap;
}
fn armMeep(b: *c.comp.Buffs, e: c.Entity, count: u8, chimes: u8) void {
    if (count < 1 + @min(@as(u8, 8), chimes / 5) and findMarker(b, e, tag_meep_recharge) == null) addMarker(b, e, tag_meep_recharge, @max(4.0, 8.0 - 0.08 * @as(f32, @floatFromInt(chimes))));
}

fn findTunnel(g: *const c.Game, from: c.Vec2, cursor: c.Vec2) ?struct { entry: c.Vec2, exit: c.Vec2 } {
    const dir = c.dirTo(from, cursor);
    var d: f32 = 20.0;
    const wd = while (d <= 900.0) : (d += 20.0) {
        if (!g.nav.walkable(from.add(dir.mul(d)))) break d;
    } else return null;
    const entry = from.add(dir.mul(@max(0.0, wd - 20.0)));
    var ed: f32 = wd + 20.0;
    while (ed <= wd + 1600.0) : (ed += 20.0) {
        const pt = from.add(dir.mul(ed));
        if (g.nav.walkable(pt)) return if (pt.dist(entry) >= 40.0) .{ .entry = entry, .exit = pt } else null;
    }
    return null;
}

fn countShrines(g: *const c.Game, owner: c.Entity) struct { count: u8, oldest: ?usize } {
    var count: u8 = 0;
    var oldest: ?usize = null;
    var oldest_left: f32 = c.std.math.floatMax(f32);
    for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and f.tag == @backingInt(Tag.shrine) and f.owner.eql(owner) and f.left > 0) {
        count += 1;
        if (f.left < oldest_left) {
            oldest_left = f.left;
            oldest = i;
        }
    };
    return .{ .count = count, .oldest = oldest };
}

fn spawnChime(g: *c.Game, e: c.Entity, around: c.Vec2) void {
    var n: u8 = 0;
    for (g.fields.list) |f| n +|= @intFromBool(f.kind == .ground_zone and f.tag == @backingInt(Tag.chime) and f.owner.eql(e) and f.left > 0);
    if (n >= 8) return;
    const rng = g.prng.random();
    for (0..8) |_| {
        const ang = rng.float(f32) * c.std.math.tau;
        const rad = 450.0 + rng.float(f32) * 1400.0;
        const cand = g.nav.snap(around.add(c.Vec2.fromAngle(ang).mul(rad)));
        if (g.nav.walkable(cand)) {
            if (c.spawnZone(g, e, cand, 85.0, 600.0, .{ .tag = @backingInt(Tag.chime), .no_vfx = true })) |_| {}
            return;
        }
    }
}

pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot == 1 and h.rank[1] >= 1 and h.spell.charges[1].max > 1) return h.spell.charges[1].charges > 0;
    if (slot == 2) {
        if (c.buf(g, e)) |b| if (c.effect.blocksDash(b)) return false;
        if (cursor) |cur| return findTunnel(g, c.posOf(g, e), cur) != null;
    }
    return true;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[1] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[1] == 0) return .{};
    const st = c.st(g, e) orelse return .{};
    return .{ .magic_bonus = meepDamage(h.kit.dyn.u[0], st.ap), .hit_style = .bolt_magic };
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    addMarker(b, e, tag_combat_recent, 2.0);
    if (h.kit.dyn.u[1] == 0) return;
    h.kit.dyn.u[1] -= 1;
    const chimes = h.kit.dyn.u[0];
    armMeep(b, e, h.kit.dyn.u[1], chimes);
    const slow_amt = if (chimes < 5) 0 else c.std.math.clamp(0.25 + 0.01 * @as(f32, @floatFromInt(chimes - 5)), 0.25, 0.75);
    if (slow_amt > 0) _ = c.applyCc(g, e, target, .slow, 1.0, slow_amt);
    if (chimes >= 15) {
        const st = c.st(g, e) orelse return;
        const team = c.teamOf(g, e);
        const dmg = meepDamage(chimes, st.ap);
        const tp = c.posOf(g, target);
        const near = c.effect.queryCircle(g, e, team, tp, 150.0, .{ .exclude = target });
        const cone = c.effect.queryCone(g, e, team, tp, c.dirTo(c.posOf(g, e), tp).angle(), if (chimes >= 35) 450.0 else 300.0, 0.55, .{ .exclude = target });
        var hit_buf: [32]c.Entity = @splat(.none);
        var hit_n: usize = @min(near.len, hit_buf.len);
        @memcpy(hit_buf[0..hit_n], near.slice()[0..hit_n]);
        for (cone.slice()) |dst| if (hit_n < hit_buf.len and !for (hit_buf[0..hit_n]) |prev| {
            if (prev.eql(dst)) break true;
        } else false) {
            hit_buf[hit_n] = dst;
            hit_n += 1;
        };
        for (hit_buf[0..hit_n]) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true } });
            if (slow_amt > 0) _ = c.applyCc(g, e, dst, .slow, 1.0, slow_amt);
        }
    }
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, _: *c.comp.Hero, _: *const c.comp.Unit, _: f32, _: c.comp.DamageFlags) void {
    if (c.buf(g, src)) |b| addMarker(b, src, tag_combat_recent, 2.0);
}

fn killQProj(g: *c.Game, proj_e: c.Entity) void {
    if (!proj_e.isNone() and g.w.get(proj_e, .proj) != null) g.w.kill(proj_e);
}
fn syncQProj(g: *c.Game, proj_e: c.Entity, p: c.Vec2, face: f32) void {
    if (!proj_e.isNone() and g.w.get(proj_e, .proj) != null) if (c.pos(g, proj_e)) |pp| {
        pp.prev = pp.p;
        pp.p = p;
        pp.face = face;
    };
}
fn findQTether(g: *c.Game, owner: c.Entity, first: c.Entity, tag: u8) ?*c.field.Field {
    for (&g.fields.list) |*tf| if (tf.kind == .tether and tf.owner.eql(owner) and tf.slot == 0 and tf.tag == tag and tf.anchor_ent.eql(first) and tf.left > 0) return tf;
    return null;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(u.radius));
            const vis = c.spawnLinear(g, e, ctx.cursor, &def.abilities[0], 0, .{ .start = start, .dir = dir, .speed = 0, .range = 9999.0, .no_collide = true, .blockable = false, .reflectable = false, .color = c.style.gold, .size = 48 });
            if (c.spawnZone(g, e, start, @floatFromInt(ctx.spell.rank), 2.0, .{ .dmg = ctx.dmg, .slot = 0, .tag = @backingInt(Tag.q), .no_vfx = true })) |f| {
                f.p2 = dir;
                f.arm_t = q_range;
                f.half_width = q_half_width;
                f.target = .none;
                f.anchor_ent = vis;
            } else killQProj(g, vis);
        },
        1 => {
            ensureWCharges(h);
            if (h.spell.charges[1].charges >= h.kit.dyn.u[2]) _ = c.spellbook.consumeCharge(h, 1);
            h.kit.dyn.u[2] = h.spell.charges[1].charges;
            const cur = countShrines(g, e);
            if (cur.count >= 3) if (cur.oldest) |old_idx| {
                g.fields.list[old_idx] = .{};
            };
            const delta = ctx.cursor.sub(pos);
            const dst = g.nav.snap(pos.add(delta.norm().mul(@min(delta.len(), 800.0))));
            const ri: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
            if (c.spawnZone(g, e, dst, w_shrine_radius, 100000.0, .{ .slot = 1, .tag = @backingInt(Tag.shrine), .charge_dur = w_charge_time, .arm_t = 0.20 + 0.025 * ri + 0.0006 * ctx.stats.ap })) |f| f.heal = 25.0 + 25.0 * ri + 0.40 * ctx.stats.ap;
            g.emit(.{ .area = .{ .p = dst, .dir = 0, .radius = w_shrine_radius, .a = &def.abilities[1], .src = e, .variant = 2 } });
        },
        2 => {
            const tun = findTunnel(g, pos, ctx.cursor) orelse return;
            if (c.spawnZone(g, e, tun.entry, 110.0, 10.0, .{ .slot = 2, .tag = @backingInt(Tag.tunnel) })) |f| {
                f.shape = .segment;
                f.half_width = 110.0;
                f.p2 = tun.exit;
            }
            g.emit(.{ .area = .{ .p = tun.entry, .dir = tun.exit.sub(tun.entry).angle(), .radius = 110.0, .a = &def.abilities[2], .src = e } });
        },
        3 => {
            const delta = ctx.cursor.sub(pos);
            const dir = c.dirTo(pos, ctx.cursor);
            const len = @min(delta.len(), 3400.0);
            const dst = pos.add(dir.mul(len));
            const flight_t = @max(0.65, len / 2200.0);
            if (c.spawnZone(g, e, dst, r_radius, flight_t + 0.15, .{ .slot = 3, .tag = @backingInt(Tag.r), .no_vfx = true })) |f| f.p2 = pos;
            g.fx(dst, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = r_radius, .team = u.team, .color = c.style.gold });
            if (len > 10.0) _ = c.spawnLinear(g, e, dst, &def.abilities[3], 0, .{ .start = pos, .dir = dir, .speed = len / flight_t, .range = len, .width = 40, .no_collide = true, .blockable = false, .reflectable = false, .arc_h = 4.2, .color = c.style.gold, .size = 56 });
        },
        else => {},
    }
}

fn findBoltTarget(g: *c.Game, f: *const c.field.Field, from: c.Vec2, next_p: c.Vec2, exclude: c.Entity) c.Entity {
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var uq = g.w.query(&.{ .unit, .pos, .health });
    while (uq.next()) |r| {
        if (r.e.eql(exclude)) continue;
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, f.team)) continue;
        const up = r.get(.pos).p;
        if (c.Vec2.segDist(up, from, next_p) > q_half_width + tu.radius) continue;
        const pd = up.sub(from).dot(f.p2);
        if (pd < best_d) {
            best_d = pd;
            best = r.e;
        }
    }
    return best;
}

fn stunFirstQ(g: *c.Game, e: c.Entity, f: *c.field.Field, cc_dur: f32, p2_opt: ?c.Vec2, second: c.Entity) void {
    if (g.aliveUnit(f.target) != null) {
        _ = c.applyCc(g, e, f.target, .stun, cc_dur, 0);
        g.emit(.{ .area = .{ .p = c.posOf(g, f.target), .dir = f.p2.angle(), .radius = 95, .a = &def.abilities[0], .src = e, .variant = 1 } });
    }
    if (findQTether(g, e, f.target, @backingInt(Tag.q_fly))) |tf| {
        tf.tag = @backingInt(Tag.q_stun);
        tf.dur = cc_dur;
        tf.left = cc_dur;
        if (p2_opt) |p2| tf.p2 = p2 else {
            tf.target = second;
            tf.static_target = false;
        }
    }
    killQProj(g, f.anchor_ent);
    f.* = .{};
}

fn endQBolt(g: *c.Game, e: c.Entity, f: *c.field.Field) void {
    if (!f.target.isNone()) if (findQTether(g, e, f.target, @backingInt(Tag.q_fly))) |tf| {
        tf.* = .{};
    };
    killQProj(g, f.anchor_ent);
    f.* = .{};
}

fn stepQBolt(g: *c.Game, e: c.Entity, f: *c.field.Field) void {
    const from = f.p;
    const step = @min(1500.0 * c.dt, f.arm_t);
    const next_p = from.add(f.p2.mul(step));
    const cc_dur = 1.0 + 0.2 * @as(f32, @floatFromInt(c.rankIdx(@intFromFloat(@round(f.radius)), 5)));
    if (g.fields.checkProjectile(f.team, from, next_p, q_half_width)) |hit| if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
        endQBolt(g, e, f);
        return;
    };
    if (f.target.isNone()) {
        const first = findBoltTarget(g, f, from, next_p, .none);
        if (!first.isNone()) {
            const fp = c.posOf(g, first);
            g.hit(.{ .src = e, .dst = first, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
            _ = c.applyCc(g, e, first, .slow, cc_dur, 0.60);
            f.target = first;
            f.p = fp;
            f.arm_t = 300.0;
            syncQProj(g, f.anchor_ent, fp, f.p2.angle());
            if (!f.anchor_ent.isNone()) if (g.w.get(f.anchor_ent, .proj)) |pr| {
                pr.vfx_variant = 1;
            };
            g.emit(.{ .area = .{ .p = fp, .dir = f.p2.angle(), .radius = 85, .a = &def.abilities[0], .src = e, .variant = 0 } });
            if (g.fields.spawnTether(e, .none, f.team, fp, 0, 1.0, 0, .magic)) |tidx| {
                const tf = &g.fields.list[tidx];
                tf.slot = 0;
                tf.tag = @backingInt(Tag.q_fly);
                tf.anchor_ent = first;
                tf.static_target = true;
                tf.resolve_pull = false;
                tf.p2 = fp;
            }
            return;
        }
    } else if (!g.nav.walkable(next_p)) {
        stunFirstQ(g, e, f, cc_dur, next_p, .none);
        g.emit(.{ .area = .{ .p = next_p, .dir = f.p2.angle() + c.std.math.pi, .radius = 85, .a = &def.abilities[0], .src = e, .variant = 1 } });
        return;
    } else {
        const second = findBoltTarget(g, f, from, next_p, f.target);
        if (!second.isNone()) {
            g.hit(.{ .src = e, .dst = second, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
            _ = c.applyCc(g, e, second, .stun, cc_dur, 0);
            g.emit(.{ .area = .{ .p = c.posOf(g, second), .dir = f.p2.angle() + c.std.math.pi, .radius = 95, .a = &def.abilities[0], .src = e, .variant = 1 } });
            stunFirstQ(g, e, f, cc_dur, null, second);
            return;
        }
    }
    f.p = next_p;
    f.arm_t -= step;
    syncQProj(g, f.anchor_ent, next_p, f.p2.angle());
    if (!f.target.isNone()) if (findQTether(g, e, f.target, @backingInt(Tag.q_fly))) |tf| {
        tf.p2 = next_p;
    };
    if (f.arm_t <= 0) endQBolt(g, e, f);
}

fn revealAround(g: *c.Game, team: u8, center: c.Vec2, rad: f32) void {
    var rq = g.w.query(&.{ .unit, .pos });
    while (rq.next()) |r| {
        const ru = r.get(.unit);
        if (ru.alive and ru.team != team and r.get(.pos).p.dist(center) <= rad) ru.reveal = @max(ru.reveal, 0.25);
    }
}

fn stepShrine(g: *c.Game, e: c.Entity, f: *c.field.Field) void {
    const elapsed = f.dur - f.left;
    if (elapsed >= w_charge_time and f.tick_acc == 0) {
        f.tick_acc = 1.0;
        g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = w_shrine_radius, .a = &def.abilities[1], .src = e, .variant = 1 } });
    }
    if (elapsed <= 1.0) revealAround(g, f.team, f.p, 350.0);
    for (g.heroes[1 - f.team]) |enemy| {
        if (g.aliveUnit(enemy) == null) continue;
        if (c.posOf(g, enemy).dist(f.p) <= f.radius + c.radiusOf(g, enemy)) {
            f.* = .{};
            return;
        }
    }
    for (g.heroes[f.team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(f.p) <= f.radius + c.radiusOf(g, ally)) {
            _ = c.healUnit(g, e, ally, f.heal * (1.0 + c.std.math.clamp(elapsed / w_charge_time, 0.0, 1.0)));
            c.addBuff(g, ally, .{ .kind = .ms, .value = f.arm_t, .time = 1.0, .dur = 1.0, .src = e });
            g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 0 } });
            f.* = .{};
            return;
        }
    }
}

fn stepTunnel(g: *c.Game, e: c.Entity, f: *const c.field.Field) void {
    for (0..2) |t| for (g.heroes[t]) |he| {
        if (g.aliveUnit(he) == null) continue;
        const hu = c.unit(g, he).?;
        const hb = c.buf(g, he) orelse continue;
        if (c.effect.blocksDash(hb) or findMarker(hb, e, tag_e_cd) != null) continue;
        if ((c.mov(g, he) orelse continue).dash_t > 0 or c.posOf(g, he).dist(f.p) > f.radius) continue;
        const spd: f32 = if (hu.team == f.team) 1197.0 else 900.0;
        if (c.dashUnit(g, he, .{ .cursor = f.p2, .range = c.posOf(g, he).dist(f.p2) + 10.0, .speed = spd, .wall_mode = .free, .hide_body = true, .surf_y = 0.55 })) {
            addMarker(hb, e, tag_e_cd, 1.5);
            if (hu.team != f.team) hu.reveal = @max(hu.reveal, 1.5);
        }
    };
}

fn landTemperedFate(g: *c.Game, e: c.Entity, team: u8, center: c.Vec2) void {
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e } });
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const ru = r.get(.unit);
        if (!ru.alive or r.get(.pos).p.dist(center) > r_radius + ru.radius) continue;
        if (ru.kind == .tower or ru.kind == .barracks or ru.kind == .core) {
            if (g.w.get(r.e, .tower)) |tw| tw.disabled = @max(tw.disabled, 2.5);
            c.addBuff(g, r.e, .{ .kind = .stasis, .time = 2.5, .src = e });
        } else if (c.buf(g, r.e)) |rb| {
            rb.add(.{ .kind = .stasis, .time = 2.5, .src = e });
            if (ru.team != team) {
                rb.add(.{ .kind = .stun, .time = 2.5, .src = e });
                ru.reveal = @max(ru.reveal, 2.5);
            }
        }
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = c.unit(g, e) orelse return;
    if (!u.alive) return;
    const b = c.buf(g, e) orelse return;
    const hp = c.hp(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    const pos = c.posOf(g, e);
    const d = c.dyn(h);
    if (d.u[4] == 0) {
        d.u[4] = 1;
        d.u[1] = 1;
        _ = c.spawnZone(g, e, pos, 10, 0.5, .{ .tag = @backingInt(Tag.spawner), .no_vfx = true });
    }
    ensureWCharges(h);
    if (h.spell.charges[1].max > 1) {
        const ch = &h.spell.charges[1];
        d.u[2] = ch.charges + @intFromBool(ch.charges < ch.max and ch.timer > 0 and ch.timer <= c.dt);
    }
    if (d.u[1] < 1 + @min(@as(u8, 8), d.u[0] / 5) and findMarker(b, e, tag_meep_recharge) == null) {
        d.u[1] += 1;
        armMeep(b, e, d.u[1], d.u[0]);
    }
    if (findMarker(b, e, tag_chime_ms) == null) d.u[3] = 0 else if (d.u[3] > 0 and g.time - hp.last_hit >= 2.0 and findMarker(b, e, tag_combat_recent) == null) {
        b.add(.{ .kind = .ms, .value = @min(1.50, 0.24 + 0.14 * @as(f32, @floatFromInt(d.u[3] - 1))), .time = 0.2, .src = e });
    }
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        switch (f.tag) {
            @backingInt(Tag.spawner) => if (f.left <= c.dt * 2.0) {
                spawnChime(g, e, pos);
                f.left = 30.0;
                f.dur = 30.0;
            },
            @backingInt(Tag.chime) => if (pos.dist(f.p) <= f.radius + u.radius) {
                d.u[0] +|= 1;
                h.mp = @min(st.mp, h.mp + st.mp * 0.12);
                g.giveXp(e, 20.0 + @max(0.0, @floor(g.time / 60.0 - 5.0)));
                d.u[3] = @min(@as(u8, 10), d.u[3] + 1);
                addMarker(b, e, tag_chime_ms, 20.0);
                f.* = .{};
            },
            @backingInt(Tag.q) => stepQBolt(g, e, f),
            @backingInt(Tag.shrine) => stepShrine(g, e, f),
            @backingInt(Tag.tunnel) => stepTunnel(g, e, f),
            @backingInt(Tag.r) => {
                const frac = c.std.math.clamp(1.0 - (f.left - 0.15) / @max(0.1, f.dur - 0.15), 0.0, 1.0);
                revealAround(g, f.team, f.p2.add(f.p.sub(f.p2).mul(frac)), 400.0);
                if (f.left <= 0.15 + c.dt) {
                    landTemperedFate(g, e, f.team, f.p);
                    f.* = .{};
                }
            },
            else => {},
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, q_range * 0.92, 0.2),
        1 => if (my_hp.hp < my_hp.max * 0.8 and ctx.h.spell.charges[1].charges > 0) ctx.cast(ctx.p) else false,
        2 => false,
        3 => if (ctx.dist > 600 and ctx.dist <= 3400.0 * 0.85 and ctx.ehp.hp < ctx.ehp.max * 0.65) ctx.cast(ctx.tp.add(ctx.vel.mul(0.4))) else false,
        else => c.standardAiCombo(ctx),
    };
}

fn hasField(r: *const c.Rig, kind: c.field.Kind, slot: u8, tag: Tag, seg: bool, charge_dur: ?f32) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.slot == slot and f.tag == @backingInt(tag) and f.left > 0 and (!seg or f.shape == .segment) and (charge_dur == null or f.charge_dur == charge_dur.?)) return true;
    return false;
}

test "bard: meeps + chimes, Q two-target & wall stun, W shrine heal/destroy, E tunnel, R stasis" {
    var r = try c.Rig.init(.bard);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    r.foeAt(6750, 7000);
    try expect(empoweredAttack(h) and modifyBasicAttack(r.g, r.me, h).magic_bonus >= 35.0);
    h.mp = 100;
    const mp0 = h.mp;
    if (c.spawnZone(r.g, r.me, r.myPos(), 85.0, 60.0, .{ .tag = @backingInt(Tag.chime) })) |_| {}
    r.tick();
    try expect(h.kit.dyn.u[0] == 1 and h.mp > mp0);
    r.maxFoe();
    const m = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6920, .y = 7000 }, .prev = .{ .x = 6920, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 400, .max = 400 }, .stats = c.data.Stats{ .hp = 400 }, .buffs = c.comp.Buffs{} });
    r.tick();
    const foe_hp0 = r.foeHp(r.foe);
    r.fullMp();
    r.cast(0, r.foePos());
    r.run(0.8);
    try expect(r.foeHp(r.foe) < foe_hp0 and r.hasBuff(r.foe, .stun) and r.hasBuff(m, .stun) and hasField(&r, .tether, 0, .q_stun, false, null));
    r.run(2.0);
    r.fullMp();
    r.cast(1, .{ .x = 5900, .y = 7000 });
    r.run(0.35);
    try expect(hasField(&r, .ground_zone, 1, .shrine, false, w_charge_time));
    r.run(0.55);
    c.hp(r.g, r.me).?.hp -= 400;
    const hp_w = r.myHp();
    r.fullMp();
    r.cast(1, .{ .x = 6400, .y = 7000 });
    r.run(0.5);
    try expect(r.myHp() > hp_w and r.hasBuff(r.me, .ms));
    const dragon = r.g.spawnMonster(.dragon, .{ .x = 7400, .y = 7000 }, 0, 10);
    r.foeAt(7350, 7000);
    r.fullMp();
    r.cast(3, .{ .x = 7380, .y = 7000 });
    r.run(0.1);
    try expect(r.hasFx(.telegraph_ring));
    r.run(0.85);
    try expect(r.hasBuff(r.foe, .stasis) and r.hasBuff(r.foe, .stun) and r.hasBuff(dragon, .stasis));
    const p_pos = r.myPos();
    if (for (0..36) |ai| {
        const cand = p_pos.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(ai)) * (c.std.math.tau / 36.0)).mul(500.0));
        if (findTunnel(r.g, p_pos, cand) != null) break cand;
    } else null) |pt| {
        r.run(2.0);
        r.fullMp();
        r.cast(2, pt);
        r.run(0.5);
        try expect(hasField(&r, .ground_zone, 2, .tunnel, true, null));
    }
}

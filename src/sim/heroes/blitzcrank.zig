const c = @import("common.zig");

const q_range: f32 = 1115;
const q_speed: f32 = 1800;
const r_radius: f32 = 600;

pub const def: c.data.HeroDef = .{
    .name = "布里茨",
    .title = "蒸汽巨神",
    .role = "辅助 / 控制",
    .lore = "以高压蒸汽与静电驱动的古老铁甲巨像，擅长用飞爪开团控制。",
    .passive = .{ "法力护盾", "生命值被伤害降至 30% 及以下时，生成等于 35% 最大法力值、持续 10 秒的护盾（冷却 90 秒）。" },
    .base = .{ .hp = 600, .mp = 267, .hp_regen = 1.5, .mp_regen = 1.7, .ad = 62, .armor = 37, .mr = 32, .attack_speed = 0.625, .ms = 325, .range = 125 },
    .per = .{ .hp = 126.088, .mp = 46.27, .hp_regen = 0.1735, .mp_regen = 0.185, .ad = 4.049, .armor = 5.437, .mr = 2.371, .as_pct = 0.0113 },
    .projectile_speed = 0,
    .visual_base = .darius,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .ionian_boots, .heartsteel, .jaksho, .thornmail, .unending_despair, .zhonyas },
    .abilities = .{
        .{ .name = "机械飞爪", .desc = "发射右手抓取首个命中敌人，造成魔法伤害、眩晕 0.65 秒并拉向自身；飞行及命中后 0.25 秒内无法移动或攻击。", .kind = .special, .style = .bolt_magic, .cd = 20, .cd_per = 1, .mana = 100, .dmg = 110, .dmg_per = 50, .ap = 1.20, .dtype = .magic, .range = q_range, .radius = 70, .speed = q_speed, .windup = 0.25, .recover = 0, .cc = .stun, .cc_dur = 0.65, .push = -q_range },
        .{ .name = "过载运转", .desc = "5 秒内获得 30–70% 攻速和从 60–80% 衰减至 10% 的移速加成；结束时自身减速 30%，持续 1 秒。", .kind = .special, .style = .buff_haste, .cd = 15, .cd_per = 0, .mana = 75, .windup = 0, .recover = 0 },
        .{ .name = "能量铁拳", .desc = "重置普攻计时器，强化 5 秒内下次普攻造成额外 100% AD (+ 25% AP) 物理伤害（受暴击修正）并击飞 1 秒。", .kind = .special, .style = .zone_phys, .cd = 7, .cd_per = 0.5, .mana = 25, .windup = 0, .recover = 0 },
        .{ .name = "静电场", .desc = "被动：未冷却时普攻叠印记，每秒引爆闪电造成魔伤。主动：摧毁周围敌方护盾（非野怪），造成魔伤并沉默 0.75 秒。", .kind = .special, .style = .ult_burst, .cd = 60, .cd_per = 20, .mana = 100, .dmg = 275, .dmg_per = 125, .ap = 1.00, .dtype = .magic, .radius = r_radius, .windup = 0.25, .recover = 0.15, .cc = .silence, .cc_dur = 0.75 },
    },
};

fn secToTicks(sec: f32) u16 {
    return @intFromFloat(@ceil(sec / c.dt));
}
fn readU16(h: *const c.comp.Hero, idx: usize) u16 {
    return (@as(u16, h.kit.dyn.u[idx] & 0xff) << 8) | @as(u16, h.kit.dyn.u[idx + 1] & 0xff);
}
fn writeU16(h: *c.comp.Hero, idx: usize, v: u16) void {
    h.kit.dyn.u[idx] = @intCast((v >> 8) & 0xff);
    h.kit.dyn.u[idx + 1] = @intCast(v & 0xff);
}
fn isStaticMark(b: *const c.comp.Buff, owner: c.Entity) bool {
    return b.kind == .stats and b.src.eql(owner) and b.value >= 1.0 and b.stats.ad == 0 and b.stats.hp == 0 and b.stats.ms == 0 and b.stats.armor == 0;
}
fn qSelfLocked(h: *const c.comp.Hero) bool {
    return (h.kit.dyn.u[4] & 0x10) != 0 or readU16(h, 5) > 0;
}
fn lockSelf(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    h.cast_lock = @max(h.cast_lock, c.dt * 2);
    if (c.mov(g, e)) |m| c.movement.stop(m);
    if (c.atk(g, e)) |at| at.windup = 0;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const w_ticks = readU16(h, 2);
    if (w_ticks == 0) return;
    const frac = @min(1.0, @as(f32, @floatFromInt(w_ticks)) / @as(f32, @floatFromInt(secToTicks(5.0))));
    const r_idx: f32 = @floatFromInt(c.rankIdx(h.kit.dyn.u[4] & 0x0f, 5));
    const cur_ms = 0.10 + ((0.60 + 0.05 * r_idx) - 0.10) * frac;
    s.as_pct += 0.30 + 0.10 * r_idx;
    s.ms += s.ms * cur_ms;
}

pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt <= 0 or g.aliveUnit(e) == null) return;
    const hp = c.hp(g, e) orelse return;
    if (hp.hp <= 0 or hp.hp > max_hp * 0.30 or readU16(h, 0) > 0) return;
    const st = c.combat.heroStats(h, c.buf(g, e).?);
    c.shieldUnit(g, e, st.mp * 0.35, 10.0);
    writeU16(h, 0, secToTicks(90.0));
    g.fx(c.posOf(g, e), .{ .kind = .ring, .dur = 0.45, .radius = 120, .color = def.abilities[1].color });
}

pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    return if (c.hero(g, e)) |h| qSelfLocked(h) else false;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity) bool {
    return if (c.buf(g, e)) |b| b.has(.empower) else false;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero) c.kit_api.BasicAttackMod {
    const b = c.buf(g, e) orelse return .{};
    if (!b.has(.empower)) return .{};
    const st = c.combat.heroStats(h, b);
    return .{ .bonus = st.ad + st.ap * 0.25, .hit_style = def.abilities[2].style };
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const tu = c.unit(g, target) orelse return;
    if (c.buf(g, e)) |b| if (b.has(.empower)) {
        b.remove(.empower);
        _ = c.applyCc(g, e, target, .knockup, 1.0, 0);
        g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = c.dirTo(c.posOf(g, e), c.posOf(g, target)).angle(), .radius = 90, .a = &def.abilities[2], .src = e } });
    };
    if (h.rank[3] == 0 or h.cd[3] > 0 or tu.kind.structure() or !tu.alive) return;
    const tb = c.buf(g, target) orelse return;
    for (&tb.list) |*x| if (isStaticMark(x, e)) {
        x.value = @min(10.0, x.value + 1.0);
        return;
    };
    tb.add(.{ .kind = .stats, .value = 1.0, .time = 1.0 + c.dt, .src = e });
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if ((h.kit.dyn.u[4] & 0x10) == 0 or !flags.ability or flags.proc or dst.eql(src)) return;
    h.kit.dyn.u[4] |= 0x20;
    g.fields.clearSlot(g, src, 0);
    const src_p = c.posOf(g, src);
    const dst_p = c.posOf(g, dst);
    g.emit(.{ .area = .{ .p = dst_p, .dir = c.dirTo(src_p, dst_p).angle(), .radius = 70, .a = &def.abilities[0], .src = src } });
    if (c.unit(g, dst)) |du| du.reveal = @max(du.reveal, 1.5);
    const db = c.buf(g, dst) orelse return;
    const dm = c.mov(g, dst) orelse return;
    if (!db.has(.stun) or dm.dash_t > 0) return;
    c.displaceUnit(g, dst, src_p, -q_range);
    if (dm.dash_t > 0) if (g.fields.spawnTether(src, dst, c.teamOf(g, src), src_p, q_range + 200, dm.dash_t + c.dt * 4, 0, .magic)) |f_idx| {
        const f = &g.fields.list[f_idx];
        f.slot = 0;
        f.follow_owner = true;
        f.resolve_pull = false;
        f.tag = 1;
    };
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    switch (ctx.slot) {
        0 => {
            const u = c.unit(g, e) orelse return;
            const dir = c.dirTo(pos, ctx.cursor);
            if (c.pos(g, e)) |p| p.face = dir.angle();
            _ = c.spawnLinear(g, e, ctx.cursor, &def.abilities[0], ctx.dmg, .{ .start = pos.add(dir.mul(u.radius)), .dir = dir, .color = def.abilities[0].color });
            g.fields.clearSlot(g, e, 0);
            h.kit.dyn.u[4] = (h.kit.dyn.u[4] & 0x0f) | 0x10;
            h.cast_lock = @max(h.cast_lock, c.dt * 2);
            if (c.mov(g, e)) |m| c.movement.stop(m);
            if (c.ord(g, e)) |o| o.* = .{};
        },
        1 => {
            writeU16(h, 2, secToTicks(5.0));
            h.kit.dyn.u[4] = (h.kit.dyn.u[4] & 0xf0) | (ctx.spell.rank & 0x0f);
            h.kit.dyn.f[0] = 5.0;
            h.kit.dyn.f[1] = 0;
        },
        2 => {
            if (c.atk(g, e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
            c.addBuff(g, e, .{ .kind = .empower, .value = 1, .time = 5.0, .src = e });
        },
        3 => {
            for (c.effect.queryCircle(g, e, team, pos, r_radius, .{}).slice()) |dst| {
                const tu = c.unit(g, dst) orelse continue;
                if (!tu.kind.wild()) {
                    if (c.buf(g, dst)) |tb| tb.remove(.shield);
                    if (c.hp(g, dst)) |thp| thp.shield = 0;
                }
                _ = c.applyCc(g, e, dst, .silence, 0.75, 0);
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const p_cd = readU16(h, 0);
    if (p_cd > 0) writeU16(h, 0, p_cd - 1);
    c.castTelegraph(g, e, h, 0, &d.u[7], .{ .kind = .telegraph_rect, .color = c.style.gold, .ability = &def.abilities[0] });
    if (h.cast.slot == 3) {
        if ((d.u[7] & 0x02) == 0) {
            d.u[7] |= 0x02;
            g.fx(c.posOf(g, e), .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt, .radius = r_radius, .team = c.teamOf(g, e), .color = c.style.vfx_pal.violet });
        }
    } else d.u[7] &= ~@as(u8, 0x02);
    const w_ticks = readU16(h, 2);
    if (w_ticks > 0) {
        writeU16(h, 2, w_ticks - 1);
        d.f[0] = @as(f32, @floatFromInt(w_ticks - 1)) * c.dt;
        if (w_ticks == 1) {
            d.f[0] = 0;
            d.f[1] = 1.0;
            c.addBuff(g, e, .{ .kind = .slow, .value = 0.30, .time = 1.0, .src = e });
            g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |p| p.face else 0, .radius = 120, .a = &def.abilities[1], .src = e } });
        }
    } else d.f[0] = 0;
    c.tickDown(&d.f[1], c.dt);
    d.f[2] = if (h.rank[3] > 0 and h.cd[3] <= 0) 1.0 else 0.0;
    for (g.fields.list) |f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 0 and f.tag == 1) {
        const pulling = if (c.mov(g, f.target)) |dm| dm.dash_t > 0 and dm.dash_slot == 254 else false;
        if (!pulling or f.left <= c.dt * 2.0) {
            g.fields.clearSlot(g, e, 0);
            break;
        }
    };
    if ((d.u[4] & 0x10) != 0) {
        var pq = g.w.query(&.{.proj});
        const flying = while (pq.next()) |r| {
            if (r.get(.proj).src.eql(e) and r.get(.proj).ability == &def.abilities[0]) break true;
        } else false;
        if (flying) lockSelf(g, e, h) else {
            if ((d.u[4] & 0x20) != 0) {
                writeU16(h, 5, secToTicks(0.25));
                h.cast_lock = @max(h.cast_lock, 0.25);
            }
            d.u[4] &= 0x0f;
        }
    }
    const q_post = readU16(h, 5);
    if (q_post > 0) {
        writeU16(h, 5, q_post - 1);
        lockSelf(g, e, h);
    }
    if (h.rank[3] > 0) {
        const rr = c.rankIdx(h.rank[3], 3) + 1;
        const st = c.combat.heroStats(h, c.buf(g, e).?);
        const bolt_dmg = 50.0 * @as(f32, @floatFromInt(rr)) + (0.20 + 0.10 * @as(f32, @floatFromInt(rr))) * st.ap + 0.02 * st.mp;
        var mq = g.w.query(&.{ .unit, .buffs, .pos });
        while (mq.next()) |r| {
            const u = r.get(.unit);
            if (!u.alive or r.e.eql(e)) continue;
            const tb = r.get(.buffs);
            for (&tb.list) |*x| {
                if (!isStaticMark(x, e)) continue;
                if (x.time <= c.dt * 1.5) {
                    g.hit(.{ .src = e, .dst = r.e, .amount = bolt_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = def.abilities[3].style });
                    g.fx(r.get(.pos).p, .{ .kind = .sky_bolt, .dur = 0.34, .radius = 140, .color = c.style.vfx_pal.violet });
                    x.value -= 1.0;
                    if (x.value >= 1.0) x.time = 1.0 + c.dt else {
                        x.* = .{};
                        tb.settle();
                    }
                }
                break;
            }
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => if (ctx.dist >= 180 and ctx.dist <= q_range * 0.92) ctx.cast(ctx.tp.add(ctx.vel.mul(ctx.dist / q_speed))) else false,
        1 => c.aiBand(ctx, ctx.st.range + 40, 650, ctx.p),
        2 => c.aiSelf(ctx, ctx.st.range + 100),
        3 => if (ctx.dist <= r_radius * 0.9 and (ctx.ehp.shield > 0 or ctx.ehp.hp < ctx.ehp.max * 0.8)) ctx.cast(ctx.p) else false,
        else => false,
    };
}

fn blitzRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.blitzcrank);
    r.maxFoe();
    r.fullMp();
    r.foeAt(fx, 7000);
    return r;
}

test "blitzcrank passive mana barrier triggers once at <=30% HP with 90s cooldown" {
    var r = try blitzRig(6700);
    defer r.deinit();
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp = my_hp.max * 0.35;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = my_hp.max * 0.10, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.05);
    try c.std.testing.expect(my_hp.shield > c.st(r.g, r.me).?.mp * 0.30 and readU16(c.hero(r.g, r.me).?, 0) > 0);
}

test "blitzcrank Q rocket grab pulls enemy, stuns, and locks movement during flight" {
    var r = try blitzRig(6650);
    defer r.deinit();
    r.meAt(6000, 7000);
    const hp0 = r.foeHp(r.foe);
    const x0 = r.foePos().x;
    r.cast(0, r.foePos());
    r.run(0.10);
    try c.std.testing.expect(r.hasFx(.telegraph_rect));
    r.run(0.20);
    try c.std.testing.expect(qSelfLocked(c.hero(r.g, r.me).?));
    r.run(0.80);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 and r.foePos().x < x0 - 200 and c.unit(r.g, r.foe).?.reveal > 0);
    try c.std.testing.expect(!for (r.g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(r.me)) break true;
    } else false);
}

test "blitzcrank W overdrive grants AS and decaying MS then slows 30% for 1s" {
    var r = try blitzRig(6700);
    defer r.deinit();
    const ph = c.hero(r.g, r.me).?;
    const base_ms = c.st(r.g, r.me).?.ms;
    const base_as = c.st(r.g, r.me).?.as_pct;
    r.cast(1, r.myPos());
    r.run(0.1);
    const early_ms = c.st(r.g, r.me).?.ms;
    try c.std.testing.expect(c.st(r.g, r.me).?.as_pct >= base_as + 0.69 and early_ms > base_ms * 1.65 and ph.kit.dyn.f[0] > 4.0);
    r.run(4.0);
    const late_ms = c.st(r.g, r.me).?.ms;
    try c.std.testing.expect(late_ms < early_ms and late_ms > base_ms * 1.09);
    r.run(1.1);
    try c.std.testing.expect(r.hasBuff(r.me, .slow) and ph.kit.dyn.f[0] == 0 and ph.kit.dyn.f[1] > 0.5);
}

test "blitzcrank E power fist resets attack, deals bonus AD+AP physical dmg, and knocks up" {
    var r = try blitzRig(6490);
    defer r.deinit();
    c.atk(r.g, r.me).?.cd = 1.2;
    r.cast(2, r.myPos());
    r.run(0.05);
    try c.std.testing.expect(empoweredAttack(r.g, r.me) and c.atk(r.g, r.me).?.cd < 0.1);
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(1.0);
    r.g.command(r.me, .{ .move = r.myPos() });
    try c.std.testing.expect(!empoweredAttack(r.g, r.me) and r.foeHp(r.foe) < hp0 - 90 and r.hasBuff(r.foe, .knockup));
}

test "blitzcrank R passive marks target for delayed lightning; active breaks hero shields and silences" {
    var r = try blitzRig(6490);
    defer r.deinit();
    r.attack(r.foe);
    r.run(0.8);
    r.g.command(r.me, .{ .move = r.myPos() });
    const hp_aa = r.foeHp(r.foe);
    r.run(0.65);
    var saw_bolt = r.hasFx(.sky_bolt);
    r.run(0.45);
    saw_bolt = saw_bolt or r.hasFx(.sky_bolt);
    try c.std.testing.expect(saw_bolt and r.foeHp(r.foe) < hp_aa - 50);
    c.shieldUnit(r.g, r.foe, 400, 5.0);
    const wp = c.Vec2{ .x = 6550, .y = 7000 };
    const wild_e = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = wp, .prev = wp }, .unit = c.comp.Unit{ .kind = .wolf_big, .team = 2, .radius = 70 }, .health = c.comp.Health{ .hp = 800, .max = 800 }, .stats = c.data.Stats{ .hp = 800 }, .buffs = c.comp.Buffs{} });
    r.tick();
    c.shieldUnit(r.g, wild_e, 600, 5.0);
    const hp_r = r.foeHp(r.foe);
    r.cast(3, r.myPos());
    r.run(0.10);
    try c.std.testing.expect(r.hasFx(.telegraph_ring));
    r.run(0.40);
    try c.std.testing.expectEqual(@as(f32, 0), c.hp(r.g, r.foe).?.shield);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_r - 200 and r.hasBuff(r.foe, .silence) and c.hp(r.g, wild_e).?.shield > 0);
    try c.std.testing.expectApproxEqAbs(@as(f32, 800), r.foeHp(wild_e), 1.0);
}

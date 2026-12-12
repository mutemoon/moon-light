const c = @import("common.zig");
pub const def: c.data.HeroDef = .{
    .name = "盖伦",
    .title = "德玛西亚之力",
    .role = "重装战士",
    .lore = "德玛西亚无畏先锋的骄傲，身披禁魔重甲与巨剑，以坚定信念守护王国与正义。",
    .passive = .{ "坚韧", "脱离与英雄、史诗野怪和防御塔的交战8秒后，每秒回复最大生命值（1%-10%每5秒随等级成长）。" },
    .base = .{ .hp = 690, .hp_regen = 1.6, .ad = 69, .armor = 38, .mr = 32, .attack_speed = 0.625, .ms = 340, .range = 175 },
    .per = .{ .hp = 101.73, .hp_regen = 0.104, .ad = 4.65, .armor = 4.36, .mr = 1.61, .as_pct = 0.0365 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .none,
    .abilities = .{
        .{ .name = "致命打击", .desc = "清除自身所有减速并获得35%移速加成，重置普攻计时并在4秒内强化下次普攻，造成额外物理伤害与1.5秒沉默。", .kind = .special, .style = .arc_slash, .cd = 8.0, .mana = 0, .dtype = .physical, .cc = .silence, .cc_dur = 1.5 },
        .{ .name = "勇气", .desc = "被动击杀敌人叠加至多30点双抗；主动在4秒内获得25-41%伤害减免，前0.75秒额外获得护盾与60%韧性。", .kind = .special, .style = .buff_shield, .cd = 22.0, .cd_per = 2.5, .mana = 0 },
        .{ .name = "审判", .desc = "在3秒内旋转巨剑7次（随攻速提升），获得幽灵状态并对周围造成物理伤害；对最近敌人增伤25%，命中英雄6次后削减25%护甲。1秒后可提前取消。", .kind = .special, .style = .whirl, .cd = 9.0, .cd_per = 0.75, .mana = 0, .dtype = .physical, .radius = 325 },
        .{ .name = "德玛西亚正义", .desc = "揭露目标敌方英雄并召唤巨剑处决，造成150/250/350（+25/30/35%目标已损失生命值）真实伤害。", .kind = .special, .style = .ult_burst, .cd = 120.0, .cd_per = 20.0, .mana = 0, .dtype = .true_damage, .range = 400, .windup = 0.435, .recover = 0.10 },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .stridebreaker, .berserkers, .black_cleaver, .steraks_gage, .deaths_dance, .spirit_visage },
};

fn ultDmg(rank: u8, missing: f32) f32 {
    return ([3]f32{ 150, 250, 350 })[c.rankIdx(rank, 3)] + @max(0.0, missing) * ([3]f32{ 0.25, 0.30, 0.35 })[c.rankIdx(rank, 3)];
}
fn buffCcBit(kind: c.comp.BuffKind) ?u16 {
    inline for (.{ .slow, .root, .grounded, .silence, .disarm, .blind, .stun, .fear, .charm, .taunt, .polymorph }) |tag| if (kind == @field(c.comp.BuffKind, @tagName(tag))) return @as(u16, 1) << @intCast(@backingInt(@field(c.data.Cc, @tagName(tag))));
    return null;
}
fn bumpHeroHit(d: *c.kits.DynState, slot: u8) u8 {
    const s = @min(slot, 4);
    const byte_idx: usize = 5 + @as(usize, s / 2);
    const shift: u3 = if (s % 2 == 1) 4 else 0;
    const out = ((d.u[byte_idx] >> shift) & 0x0F) + 1;
    const next = if (out >= 7) @as(u8, 1) else out;
    d.u[byte_idx] = (d.u[byte_idx] & ~(@as(u8, 0x0F) << shift)) | ((next & 0x0F) << shift);
    return out;
}
fn applyArmorShred(g: *c.Game, src: c.Entity, dst: c.Entity) void {
    const db = c.buf(g, dst) orelse return;
    for (&db.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.stats.armor < 0) {
        x.time = 6.0;
        return;
    };
    const shred = (c.st(g, dst) orelse return).armor * 0.25;
    if (shred > 0) db.add(.{ .kind = .stats, .stats = .{ .armor = -shred }, .time = 6.0, .src = src });
}
fn stopE(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    @memset(d.f[4..7], 0);
    d.u[2] = 0;
    if (c.buf(g, e)) |b| {
        for (&b.list) |*x| {
            if (x.kind == .disarm and x.src.eql(e)) x.* = .{};
        }
        b.settle();
    }
}
fn spinTick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    const p = c.posOf(g, e);
    g.emit(.{ .area = .{ .p = p, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 325.0, .a = &def.abilities[2], .src = e } });
    const st = c.st(g, e).?.*;
    const idx = c.rankIdx(d.u[1], 5);
    const targets = c.effect.queryCircle(g, e, u.team, p, 325.0, .{});
    if (targets.len == 0) return;
    var nearest: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    for (targets.slice()) |dst| if (c.unit(g, dst)) |tu| {
        const dist = c.posOf(g, dst).dist(p) - tu.radius;
        if (dist < best_d) {
            best_d = dist;
            nearest = dst;
        }
    };
    const base_dmg = ([5]f32{ 4, 7, 10, 13, 16 })[idx] + ([5]f32{ 0.40, 0.43, 0.46, 0.49, 0.52 })[idx] * st.ad;
    for (targets.slice()) |dst| {
        var dmg = if (dst.eql(nearest)) base_dmg * 1.25 else base_dmg;
        const is_crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
        if (is_crit) dmg *= 1.39 + st.crit_dmg;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true, .crit = is_crit }, .style = .whirl });
        if (c.hero(g, dst)) |dh| if (bumpHeroHit(d, dh.slot) >= 6) applyArmorShred(g, e, dst);
    }
}
fn findUltTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const p = c.posOf(g, e);
    const u = c.unit(g, e) orelse return .none;
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.aimable(fe, u.team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        const fu = c.unit(g, fe) orelse continue;
        if (fp.dist(p) - fu.radius > 400.0) continue;
        const score = if (cursor) |cur| fp.dist(cur) else fp.dist(p);
        if (score < best_score) {
            best_score = score;
            best = fe;
        }
    }
    return best;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[1] == 0) return;
    const bonus = @min(30.0, @as(f32, @floatFromInt(h.kit.dyn.perm_u)) * 0.25);
    s.armor += bonus;
    s.mr += bonus;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[4] > 0;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[1] > 0) 50.0 else 0.0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[1] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (d.f[1] <= 0) return .{};
    return .{ .bonus = ([5]f32{ 30, 60, 90, 120, 150 })[c.rankIdx(@max(@as(u8, 1), d.u[0] & 0x0F), 5)] + 0.50 * c.st(g, e).?.ad, .hit_style = .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[1] <= 0) return;
    d.f[1] = 0;
    _ = c.applyCc(g, e, target, .silence, 1.5, 0);
    const tp = c.posOf(g, target);
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 150.0, .a = &def.abilities[0], .src = e } });
}
pub fn damageMult(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    const d = c.dynConst(h);
    return if (d.f[2] > 0 and dtype != .true_damage) 1.0 - ([5]f32{ 0.25, 0.29, 0.33, 0.37, 0.41 })[c.rankIdx(@max(@as(u8, 1), (d.u[0] >> 4) & 0x0F), 5)] else 1.0;
}
pub fn onIncomingCc(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    const d = c.dyn(h);
    if (d.f[3] <= 0 or cc == .none or cc == .knockup or cc == .suppress or cc == .stasis) return false;
    const next = (@as(u16, d.u[3]) | (@as(u16, d.u[4]) << 8)) | (@as(u16, 1) << @intCast(@backingInt(cc)));
    d.u[3..5].* = .{ @truncate(next), @truncate(next >> 8) };
    return false;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt <= 0) return;
    const su = c.unit(g, (c.hp(g, e) orelse return).last_src) orelse return;
    if (su.kind == .hero or su.kind.structure() or su.kind == .dragon or su.kind == .baron) c.dyn(h).f[0] = 8.0;
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, _: c.data.UnitKind) void {
    if (kh.rank[1] > 0) kh.kit.dyn.perm_u = @min(150, kh.kit.dyn.perm_u + 1);
}
pub fn onDeath(_: *c.Game, _: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    for (1..7) |i| d.f[i] = 0;
    d.u[2] = 0;
    d.ent[0] = .none;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 3) return;
    const target = findUltTarget(g, e, null);
    if (target.isNone()) return;
    c.dyn(h).ent[0] = target;
    if (c.unit(g, target)) |tu| tu.reveal = @max(tu.reveal, 2.0);
    g.fx(c.posOf(g, target), .{ .kind = .telegraph_ring, .dur = def.abilities[3].windup, .radius = 220.0, .inner = 90.0, .team = c.teamOf(g, e), .color = c.style.gold });
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 3) !findUltTarget(g, e, cursor).isNone() else true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 2 or d.f[4] <= 0) return false;
    if (d.f[5] >= 1.0) stopE(g, e, h);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const idx5 = c.rankIdx(ctx.spell.rank, 5);
    switch (ctx.spell.origin_slot) {
        0 => {
            d.u[0] = (d.u[0] & 0xF0) | (ctx.spell.rank & 0x0F);
            d.f[1] = 4.0;
            if (c.buf(ctx.g, ctx.e)) |b| {
                b.remove(.slow);
                b.add(.{ .kind = .ms, .value = 0.35, .time = c.effect.levelLerp(ctx.h.level, 1.0, 3.05) });
            }
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
        },
        1 => {
            d.u[0] = (d.u[0] & 0x0F) | ((ctx.spell.rank & 0x0F) << 4);
            ctx.h.cd[1] = ([5]f32{ 22, 19, 17, 14, 12 })[idx5] * 100.0 / (100.0 + ctx.stats.haste);
            ctx.h.cd_max[1] = ctx.h.cd[1];
            d.f[2] = 4.0;
            d.f[3] = 0.75;
            const bonus_hp = @max(0.0, ctx.stats.hp - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(ctx.h.level -| 1))));
            c.shieldUnit(ctx.g, ctx.e, ([5]f32{ 65, 85, 105, 125, 145 })[idx5] + 0.18 * bonus_hp, 0.75);
        },
        2 => {
            d.u[1] = ctx.spell.rank;
            ctx.h.cd[2] = ([5]f32{ 9.0, 8.25, 7.0, 6.75, 6.0 })[idx5] * 100.0 / (100.0 + ctx.stats.haste);
            ctx.h.cd_max[2] = ctx.h.cd[2];
            const total_spins: u8 = 7 + @as(u8, @intFromFloat(@min(20.0, @floor(@max(0.0, ctx.stats.as_pct) / 0.25))));
            const interval = 3.0 / @as(f32, @floatFromInt(total_spins));
            d.f[4..8].* = .{ 3.0, 0, interval, interval };
            d.u[2] = total_spins;
            @memset(d.u[5..8], 0);
            c.addBuff(ctx.g, ctx.e, .{ .kind = .disarm, .time = 3.0, .src = ctx.e });
        },
        3 => {
            var target = findUltTarget(ctx.g, ctx.e, ctx.cursor);
            if (target.isNone() and !d.ent[0].isNone() and ctx.g.aliveUnit(d.ent[0]) != null and c.posOf(ctx.g, d.ent[0]).dist(c.posOf(ctx.g, ctx.e)) <= 580.0) target = d.ent[0];
            d.ent[0] = .none;
            if (target.isNone()) return;
            const thp = c.hp(ctx.g, target) orelse return;
            if (c.unit(ctx.g, target)) |tu| tu.reveal = @max(tu.reveal, 1.5);
            const tp = c.posOf(ctx.g, target);
            ctx.g.hit(.{ .src = ctx.e, .dst = target, .amount = ultDmg(ctx.spell.rank, thp.max - thp.hp), .dtype = .true_damage, .flags = .{ .ability = true }, .style = .ult_burst });
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(ctx.g, ctx.e), tp).angle(), .radius = 250.0, .a = &def.abilities[3], .src = ctx.e } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const hp = c.hp(g, e) orelse return;
    if (d.f[0] > 0) c.tickDown(&d.f[0], c.dt) else if (hp.hp < hp.max) _ = c.healUnit(g, e, e, hp.max * (c.effect.levelLerp(h.level, 0.01, 0.10) / 5.0) * c.dt);
    for (1..4) |i| c.tickDown(&d.f[i], c.dt);
    const pending_cc: u16 = @as(u16, d.u[3]) | (@as(u16, d.u[4]) << 8);
    if (pending_cc != 0) {
        d.u[3..5].* = .{ 0, 0 };
        if (c.buf(g, e)) |b| for (&b.list) |*x| if (buffCcBit(x.kind)) |bit| if ((pending_cc & bit) != 0) {
            x.time *= 0.40;
        };
    }
    if (d.f[4] > 0) {
        c.tickDown(&d.f[4], c.dt);
        d.f[5] += c.dt;
        d.f[6] += c.dt;
        while (d.u[2] > 0 and d.f[6] >= d.f[7]) {
            d.f[6] -= d.f[7];
            d.u[2] -= 1;
            spinTick(g, e, h);
        }
        if (d.f[4] <= 0) stopE(g, e, h);
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiTarget(ctx, ctx.st.range + 260),
        1 => if (ctx.dist <= 400 and my_hp.hp < my_hp.max * 0.85) ctx.cast(ctx.p) else false,
        2 => if (c.dyn(ctx.h).f[4] <= 0) c.aiSelf(ctx, 325.0) else false,
        3 => if (ctx.dist <= 400.0 and ctx.h.rank[3] > 0 and (ctx.ehp.hp <= ultDmg(ctx.h.rank[3], ctx.ehp.max - ctx.ehp.hp) * 1.05 or ctx.ehp.hp < ctx.ehp.max * 0.45)) ctx.cast(ctx.tp) else false,
        else => false,
    };
}
fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.g.events.clearRetainingCapacity();
    r.cast(slot, .{ .x = x, .y = 7000 });
    if (sec == 0) r.tick() else r.run(sec);
}
fn sawArea(r: *const c.Rig, slot: usize) bool {
    for (r.g.events.items) |ev| if (ev == .area and ev.area.src.eql(r.me) and c.std.mem.eql(u8, ev.area.a.name, def.abilities[slot].name)) return true;
    return false;
}

test "garen P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.garen);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    r.foeAt(6550, 7000);
    php.hp = php.max * 0.50;
    const hp_before = php.hp;
    r.run(2.0);
    try expect(php.hp > hp_before + 30.0);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 50.0, .dtype = .physical, .flags = .{ .ability = true } });
    r.tick();
    try expect(c.dyn(h).f[0] > 7.5);
    r.foeAt(6540, 7000);
    _ = c.applyCc(r.g, r.foe, r.me, .slow, 3.0, 0.50);
    try expect(r.hasBuff(r.me, .slow));
    const hp_q = fhp.hp;
    go(&r, 0, 6540, 0);
    try expect(!r.hasBuff(r.me, .slow) and r.hasBuff(r.me, .ms));
    r.attack(r.foe);
    r.run(0.6);
    r.stop();
    try expect(fhp.hp < hp_q - 100.0 and r.hasBuff(r.foe, .silence) and sawArea(&r, 0));
    r.run(0.05);
    const armor0 = c.st(r.g, r.me).?.armor;
    for (0..4) |_| onKill(r.g, r.me, h, r.foe, .melee);
    r.run(0.05);
    try expect(c.st(r.g, r.me).?.armor >= armor0 + 0.9);
    go(&r, 1, 6400, 0.05);
    try expect(php.shield > 50.0 and damageMult(r.g, r.me, h, .physical) < 0.65);
    _ = c.applyCc(r.g, r.foe, r.me, .stun, 2.0, 0);
    r.tick();
    try expect(for (c.buf(r.g, r.me).?.list) |b| {
        if (b.kind == .stun) break b.time > 0 and b.time < 1.0;
    } else false);
    r.run(4.0);
    r.foeAt(6550, 7000);
    fhp.hp = fhp.max;
    const foe_hp_e = fhp.hp;
    const foe_armor0 = c.st(r.g, r.foe).?.armor;
    go(&r, 2, 6550, 0);
    try expect(ghost(h) and r.hasBuff(r.me, .disarm));
    r.run(2.5);
    try expect(fhp.hp < foe_hp_e - 200.0 and c.st(r.g, r.foe).?.armor < foe_armor0 * 0.85 and sawArea(&r, 2));
    go(&r, 2, 6550, 0);
    try expect(c.dyn(h).f[4] == 0 and !r.hasBuff(r.me, .disarm));
    r.foeAt(6600, 7000);
    fhp.hp = fhp.max * 0.50;
    const hp_r = fhp.hp;
    go(&r, 3, 6600, 0);
    try expect(blk: {
        var fq = r.g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 220.0) break :blk true;
        break :blk false;
    });
    r.run(0.65);
    try expect(hp_r - fhp.hp >= 350.0 + (fhp.max * 0.50) * 0.35 - 50.0 and sawArea(&r, 3));
}

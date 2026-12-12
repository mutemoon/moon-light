const c = @import("common.zig");

const K = .{ .w_r = @as(f32, 775.0), .e_hit_r = @as(f32, 150.0), .r_rad = @as(f32, 550.0) };

pub const def: c.data.HeroDef = .{
    .name = "凯南",
    .title = "狂暴之心",
    .role = "法师",
    .lore = "一位古老的平衡约德尔守护者，通过手里剑和风暴引导闪电。",
    .passive = .{ "风暴印记", "技能施加风暴印记持续6秒。达到3层时，目标会被眩晕1.25秒且凯南恢复25点能量。" },
    .base = .{ .hp = 611, .mp = 200, .hp_regen = 5.6, .ad = 48, .armor = 29, .mr = 30, .attack_speed = 0.625, .ms = 335, .range = 550 },
    .per = .{ .hp = 98, .hp_regen = 0.65, .ad = 3.75, .armor = 4.95, .mr = 1.3, .as_pct = 0.034 },
    .projectile_speed = 1700,
    .visual_base = .volibear,
    .resource = .energy,
    .abilities = .{
        .{ .name = "Q", .desc = "直线投掷高速手里剑，对首个命中的敌人造成魔法伤害。", .kind = .bolt, .style = .bolt_magic, .cd = 7, .cd_per = 0.75, .mana = 60, .dmg = 75, .dmg_per = 50, .ap = 0.75, .dtype = .magic, .range = 1050, .radius = 50, .speed = 1700, .windup = 0.25, .recover = 0.05 },
        .{ .name = "W", .desc = "被动：每5次普攻造成额外魔法伤害并施加风暴印记。主动：电击范围内所有带印记的敌人。", .kind = .special, .style = .zone_magic, .cd = 13, .cd_per = 1.75, .mana = 40, .dmg = 70, .dmg_per = 25, .ap = 0.80, .dtype = .magic, .range = K.w_r, .radius = K.w_r, .windup = 0.25, .recover = 0.05 },
        .{ .name = "E", .desc = "进入幽灵状态并获得巨幅衰减移速持续2秒，对穿过的敌人造成伤害并在退出时获得攻速加成。", .kind = .special, .style = .buff_haste, .cd = 10, .cd_per = 1, .mana = 80, .dmg = 80, .dmg_per = 40, .ap = 0.80, .dtype = .magic, .range = 200, .radius = 200 },
        .{ .name = "R", .desc = "召唤持续3秒的风暴，获得护甲与魔抗并每0.5秒用递增的闪电伤害打击附近敌人。", .kind = .special, .style = .ult_burst, .cd = 120, .mana = 0, .dmg = 40, .dmg_per = 35, .ap = 0.225, .dtype = .magic, .range = K.r_rad, .radius = K.r_rad, .windup = 0.25 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .zhonyas, .rabadons, .void_staff, .liandrys },
};

fn stormIdx(b: *const c.comp.Buffs, src: c.Entity) ?usize {
    for (b.list, 0..) |x, i| if (x.kind == .stats and x.src.eql(src) and x.dur <= -1.0) return i;
    return null;
}
fn unpackMeta(dur: f32) struct { e_id: u8, r_id: u8, r_hits: u8 } {
    const code: u32 = @intFromFloat(@round(-dur - 1.0));
    return .{ .e_id = @intCast((code >> 12) & 0xFF), .r_id = @intCast((code >> 4) & 0xFF), .r_hits = @intCast(code & 0xF) };
}
fn packMeta(e_id: u8, r_id: u8, r_hits: u8) f32 {
    return -@as(f32, @floatFromInt((@as(u32, e_id) << 12) | (@as(u32, r_id) << 4) | @as(u32, r_hits & 0xF))) - 1.0;
}
fn stormStacks(g: *const c.Game, src: c.Entity, dst: c.Entity) u8 {
    const b = c.buf(g, dst) orelse return 0;
    const x = b.list[stormIdx(b, src) orelse return 0];
    return if (x.time <= 0 or x.value < 1.0) 0 else @intFromFloat(x.value);
}
fn applyStormMark(g: *c.Game, src: c.Entity, dst: c.Entity) void {
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure() or c.kits.realmIsolated(g, src, dst)) return;
    const b = c.buf(g, dst) orelse return;
    if (stormIdx(b, src)) |idx| {
        const x = &b.list[idx];
        x.value += 1.0;
        x.time = 6.0;
        if (x.value >= 3.0) {
            const meta = unpackMeta(x.dur);
            if (meta.e_id == 0 and meta.r_id == 0) {
                x.* = .{};
                b.settle();
            } else {
                x.value = 0;
                x.time = @min(x.time, 3.5);
            }
            _ = c.applyCc(g, src, dst, .stun, 1.25, 0);
            if (c.hero(g, src)) |sh| if (c.data.hero(sh.kind).resource == .energy) {
                sh.mp = @min(if (c.st(g, src)) |st| st.mp else c.data.hero(sh.kind).base.mp, sh.mp + 25.0);
            };
        }
    } else b.add(.{ .kind = .stats, .value = 1.0, .time = 6.0, .dur = -1.0, .src = src });
}
fn nextCastId(cur: u8) u8 {
    return if (cur == 0 or cur >= 200) 1 else cur + 1;
}
fn stampMeta(b: *c.comp.Buffs, src: c.Entity, is_r: bool, id: u8, min_t: f32) ?u8 {
    if (stormIdx(b, src)) |idx| {
        const x = &b.list[idx];
        var m = unpackMeta(x.dur);
        const hits: u8 = if (is_r and m.r_id == id) m.r_hits else 0;
        if (is_r) {
            m.r_id = id;
            m.r_hits = @min(15, hits + 1);
        } else if (m.e_id == id) return null else m.e_id = id;
        x.dur = packMeta(m.e_id, m.r_id, m.r_hits);
        x.time = @max(x.time, min_t);
        return hits;
    }
    b.add(.{ .kind = .stats, .value = 0, .time = min_t, .dur = packMeta(if (!is_r) id else 0, if (is_r) id else 0, if (is_r) 1 else 0), .src = src });
    return 0;
}
fn sweepE(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    for (c.effect.queryCircle(g, e, u.team, c.posOf(g, e), K.e_hit_r, .{}).slice()) |dst| {
        const b = c.buf(g, dst) orelse continue;
        if (stampMeta(b, e, false, h.kit.dyn.u[2], 2.5) == null) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = h.kit.dyn.f[2], .dtype = .magic, .flags = .{ .ability = true }, .style = .buff_haste });
    }
}
fn pulseR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const pos = c.posOf(g, e);
    for (c.effect.queryCircle(g, e, u.team, pos, K.r_rad, .{}).slice()) |dst| {
        const b = c.buf(g, dst) orelse continue;
        const hits = stampMeta(b, e, true, h.kit.dyn.u[5], 3.2) orelse continue;
        g.fx(c.posOf(g, dst), .{ .kind = .sky_bolt, .dur = 0.32, .radius = 115.0, .color = c.style.vfx_pal.ice });
        g.hit(.{ .src = e, .dst = dst, .amount = h.kit.dyn.f[5] * (1.0 + 0.10 * @as(f32, @floatFromInt(@min(hits, 5)))), .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
    }
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_rad, .a = &c.data.hero(h.kind).abilities[3], .src = e, .variant = 1 } });
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 3) ([3]f32{ 60.0 - 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))), 40.0, 80.0 })[slot] else 0.0;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0) s.as_pct += 0.40 + 0.10 * @as(f32, @floatFromInt(c.rankIdx(if (d.u[1] > 0) d.u[1] else h.rank[2], 5)));
    if (d.f[3] > 0) {
        const res: f32 = 20.0 + 20.0 * @as(f32, @floatFromInt(c.rankIdx(if (d.u[3] > 0) d.u[3] else h.rank[3], 3)));
        s.armor += res;
        s.mr += res;
    }
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return h.rank[1] > 0 and c.dynConst(h).u[0] >= 4;
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (empoweredAttack(h)) .{ .hit_style = .bolt_magic, .vfx_slot = 1, .vfx_variant = 1 } else .{};
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (slot == 1 and !h.spell.overrides[1].active) {
        const u = g.aliveUnit(e) orelse return false;
        for (c.effect.queryCircle(g, e, u.team, c.posOf(g, e), K.w_r, .{}).slice()) |dst| if (stormStacks(g, e, dst) > 0) return true;
        return false;
    }
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        1 => {
            const u = ctx.g.aliveUnit(ctx.e) orelse return;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            for (c.effect.queryCircle(ctx.g, ctx.e, u.team, pos, K.w_r, .{}).slice()) |dst| {
                if (stormStacks(ctx.g, ctx.e, dst) == 0) continue;
                if (ctx.g.fields.spawnTether(ctx.e, dst, u.team, pos, 0, 0.45, 0, .magic)) |ti| {
                    const fld = &ctx.g.fields.list[ti];
                    fld.slot = 1;
                    fld.resolve_pull = false;
                    fld.follow_owner = true;
                }
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            }
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.w_r, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            d.u[2] = nextCastId(d.u[2]);
            d.u[1] = ctx.spell.rank;
            d.f[0] = 2.0;
            d.f[2] = ctx.dmg;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .ms, .value = 1.0, .time = 2.0, .dur = 2.0 });
            sweepE(ctx.g, ctx.e, ctx.h);
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.e_hit_r, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
        },
        3 => {
            d.u[5] = nextCastId(d.u[5]);
            d.u[3..5].* = .{ ctx.spell.rank, 5 };
            d.f[3..6].* = .{ 3.0, 0.5, ctx.dmg };
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            _ = c.spawnZone(ctx.g, ctx.e, pos, K.r_rad, 3.0, .{ .slot = 3, .follow_owner = true });
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_rad, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            pulseR(ctx.g, ctx.e, ctx.h);
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) {
        sweepE(g, e, h);
        if (c.tickWindow(&d.f[0])) {
            d.f[1] = 4.0;
            g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = K.e_hit_r, .a = &c.data.hero(h.kind).abilities[2], .src = e, .variant = 1 } });
        }
    }
    c.tickDown(&d.f[1], c.dt);
    if (d.f[3] > 0) {
        d.f[3] -= c.dt;
        if (d.u[4] > 0) {
            d.f[4] -= c.dt;
            if (d.f[4] <= 0) {
                d.f[4] += 0.5;
                d.u[4] -= 1;
                pulseR(g, e, h);
            }
        }
        if (d.f[3] <= 0) {
            d.f[3] = 0;
            d.u[4] = 0;
        }
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (tu.kind.structure()) return;
    if (flags.basic and !flags.proc) {
        if (h.rank[1] > 0) {
            if (h.kit.dyn.u[0] >= 4) {
                h.kit.dyn.u[0] = 0;
                const st = c.st(g, src).?.*;
                const hd = c.data.hero(h.kind);
                const bonus_ad = @max(0.0, st.ad - (hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
                const w_idx = c.rankIdx(h.rank[1], 5);
                const bonus = (35.0 + 10.0 * @as(f32, @floatFromInt(w_idx))) + bonus_ad * (0.80 + 0.10 * @as(f32, @floatFromInt(w_idx))) + 0.35 * st.ap;
                g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
                applyStormMark(g, src, dst);
            } else h.kit.dyn.u[0] += 1;
        }
    } else if (flags.ability and !flags.proc) applyStormMark(g, src, dst);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return if (ctx.slot == 2 and ctx.dist <= 450.0) ctx.cast(ctx.tp) else c.standardAiCombo(ctx);
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
fn hasField(r: *const c.Rig, kind: c.field.Kind, slot: u8) bool {
    for (r.g.fields.list) |fld| if (fld.kind == kind and fld.slot == slot and fld.owner.eql(r.me) and fld.left > 0 and (if (kind == .tether) fld.target.eql(r.foe) and !fld.resolve_pull else fld.follow_owner)) return true;
    return false;
}
test "kennen mark of the storm stuns at 3 stacks and restores 25 energy" {
    var r = try c.Rig.init(.kennen);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6700, 7000);
    const h = c.hero(r.g, r.me).?;
    h.mp = 200;
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 0.5);
    try expect(stormStacks(r.g, r.me, r.foe) == 1 and r.foeHp(r.foe) < hp0);
    go(&r, 1, r.myPos(), 0.35);
    try expect(stormStacks(r.g, r.me, r.foe) == 2 and hasField(&r, .tether, 1));
    const mp_before_e = h.mp;
    r.cast(2, r.foePos());
    r.g.teleport(r.me, r.foePos());
    r.run(0.15);
    try expect(r.hasBuff(r.foe, .stun) and stormStacks(r.g, r.me, r.foe) == 0 and h.mp >= mp_before_e - 80.0 + 25.0);
}
test "kennen W 5th basic attack, E ghost/AS exit, and R storm aura" {
    var r = try c.Rig.init(.kennen);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6750, 7000);
    const h = c.hero(r.g, r.me).?;
    h.kit.dyn.u[0] = 4;
    try expect(empoweredAttack(h));
    r.cast(2, r.foePos());
    r.tick();
    try expect(ghost(h));
    r.run(2.05);
    try expect(!ghost(h) and h.kit.dyn.f[1] > 3.5);
    const base_armor = c.st(r.g, r.me).?.armor;
    const hp_r0 = r.foeHp(r.foe);
    r.foeAt(6650, 7000);
    go(&r, 3, r.foePos(), 0.4);
    try expect(c.st(r.g, r.me).?.armor >= base_armor + 59.0 and hasField(&r, .ground_zone, 3) and r.hasFx(.sky_bolt));
    r.run(1.2);
    try expect(r.foeHp(r.foe) < hp_r0 and r.hasBuff(r.foe, .stun));
}

const c = @import("common.zig");

const K = .{ .fury_cap = @as(f32, 100.0), .fury_cost = @as(f32, 50.0), .q_rad = @as(f32, 325.0), .e_range = @as(f32, 450.0), .r_rad = @as(f32, 325.0) };

pub const def: c.data.HeroDef = .{
    .name = "雷克顿",
    .title = "沙漠巨鳄",
    .role = "近战 · 物理战士",
    .lore = "黄沙掩不住昔日飞升者的怒火，巨刃所向，血肉与护盾皆碎。",
    .passive = .{ "怒之领域", "普攻与技能命中积攒怒气（上限100，半血以下翻倍）；50怒气以上施放基础技能消耗50怒气获得强化" },
    .base = .{ .hp = 660, .mp = 100, .hp_regen = 1.6, .mp_regen = 0, .ad = 69, .armor = 35, .mr = 32, .attack_speed = 0.665, .ms = 345, .range = 150 },
    .per = .{ .hp = 111, .mp = 0, .hp_regen = 0.15, .mp_regen = 0, .ad = 4.15, .armor = 5.2, .mr = 2.05, .as_pct = 0.0275 },
    .projectile_speed = 0,
    .visual_base = .darius,
    .resource = .fury,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .eclipse, .steelcaps, .black_cleaver, .sundered_sky, .steraks_gage, .deaths_dance },
    .abilities = .{
        .{ .name = "冷酷猎杀", .desc = "挥动巨刃造成范围物理伤害并回复生命；50+怒气强化伤害、范围与治疗量", .kind = .special, .style = .arc_slash, .cd = 7, .cd_per = 0, .mana = 0, .dmg = 65, .dmg_per = 30, .ad = 0.60, .dtype = .physical, .range = 325, .radius = 325, .windup = 0.12, .recover = 0.16 },
        .{ .name = "残暴猛击", .desc = "重置普攻并打击两次且眩晕0.25秒；50+怒气改为三次打击、碎盾并眩晕0.75秒", .kind = .special, .style = .buff_haste, .cd = 16, .cd_per = 2, .mana = 0, .dmg = 120, .dmg_per = 40, .ad = 1.50, .dtype = .physical, .range = 300, .radius = 300, .windup = 0, .recover = 0, .cc = .stun, .cc_amt = 1, .cc_dur = 0.25 },
        .{ .name = "横冲直撞", .desc = "向前冲刺，命中敌人可在6秒内再次冲刺；50+怒气强化二段伤害并削减目标25%护甲4秒", .kind = .special, .style = .dash_strike, .cd = 16, .cd_per = 1.5, .mana = 0, .dmg = 50, .dmg_per = 20, .ad = 0.90, .dtype = .physical, .range = 450, .radius = 90, .speed = 1450, .windup = 0, .recover = 0.10 },
        .{ .name = "统治", .desc = "化身黑暗能量形态12秒，获额外最大生命、立即怒气及每秒怒气与范围魔法伤害", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 20, .mana = 0, .dmg = 40, .dmg_per = 40, .ap = 0.10, .dtype = .magic, .range = 325, .radius = 325, .windup = 0.25, .recover = 0.10 },
    },
};

fn gainFury(g: *const c.Game, e: c.Entity, h: *c.comp.Hero, base_amt: f32) void {
    if (base_amt <= 0) return;
    h.mp = @min(K.fury_cap, h.mp + base_amt * @as(f32, if (if (c.hp(g, e)) |hp| hp.hp < hp.max * 0.5 else false) 2.0 else 1.0));
}
fn runEDash(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2, dmg: f32, emp: bool, style: c.data.Style, comptime shred: bool) u8 {
    const start = c.posOf(g, e);
    if (!c.dashUnit(g, e, .{ .cursor = cursor, .range = K.e_range, .speed = 1450.0, .wall_mode = .cross_if_landable })) return 0;
    const m = c.mov(g, e) orelse return 0;
    const delta = start.add(m.dash_vel.mul(m.dash_t)).sub(start);
    const targets = c.effect.queryRect(g, e, c.teamOf(g, e), start, delta.angle(), delta.len(), 90.0, .{});
    var fury_gain: f32 = 0;
    for (targets.slice()) |dst| {
        if (shred and emp) {
            if (c.st(g, dst)) |ds| if (c.buf(g, dst)) |db| db.add(.{ .kind = .stats, .stats = .{ .armor = -ds.armor * 0.25 }, .time = 4.0, .src = e });
        } else {
            const tu = c.unit(g, dst);
            fury_gain += if (tu != null and tu.?.kind == .hero) 5.0 else 2.0;
        }
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = style, .variant = if (shred) @intFromBool(emp) else 0 });
    }
    if ((!shred or !emp) and fury_gain > 0) gainFury(g, e, h, @min(30.0, fury_gain));
    return targets.len;
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        h.mp = 0;
    }
    c.tickDown(&d.f[1], c.dt);
    _ = d.recast.tick(c.dt);
    if (d.f[2] <= 0) return;
    c.tickDown(&d.f[2], c.dt);
    const ri = c.rankIdx(@max(1, d.u[1]), 3);
    h.mp = @min(K.fury_cap, h.mp + ([3]f32{ 5, 10, 15 })[ri] * c.dt);
    d.f[3] += c.dt;
    if (d.f[3] >= 0.5) {
        d.f[3] -= 0.5;
        _ = c.circleHit(g, e, c.posOf(g, e), K.r_rad, &c.data.hero(h.kind).abilities[3], (([3]f32{ 40, 80, 120 })[ri] + 0.10 * c.st(g, e).?.ap) * 0.5, .{}, .{});
    }
    if (d.f[2] <= 0) {
        d.u[1..3].* = .{ 0, 0 };
        d.f[3] = 0;
        g.fields.clearSlot(g, e, 3);
    }
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return switch (slot) {
        0 => @intFromBool(h.mp >= K.fury_cost),
        2 => @intFromBool(c.dynConst(h).recast.active() and h.mp >= K.fury_cost),
        else => 0,
    };
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).f[2] > 0 and c.dynConst(h).u[1] > 0) s.hp += ([3]f32{ 250, 450, 650 })[c.rankIdx(c.dynConst(h).u[1], 3)];
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[1] > 0) 50.0 else 0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[1] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (c.dynConst(h).f[1] <= 0 or (c.unit(g, target) orelse return .{}).kind.structure()) return .{};
    const st = c.st(g, e).?.*;
    const emp = h.mp >= K.fury_cost;
    const total = if (emp) ([5]f32{ 180, 240, 300, 360, 420 })[c.rankIdx(@max(1, h.rank[1]), 5)] + 2.25 * st.ad else def.abilities[1].damage(h.rank[1], st);
    return .{ .extra_phys = @max(0.0, total - st.ad), .hit_style = .buff_haste, .instant = true, .vfx_slot = 1, .vfx_variant = @intFromBool(emp) };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const tu = c.unit(g, target) orelse return;
    if (tu.kind.structure()) return;
    const d = c.dyn(h);
    if (d.f[1] <= 0) return gainFury(g, e, h, 5.0);
    d.f[1] = 0;
    if (h.mp >= K.fury_cost) {
        h.mp -= K.fury_cost;
        if (c.buf(g, target)) |tb| tb.remove(.shield);
        if (c.hp(g, target)) |thp| thp.shield = 0;
        _ = c.applyCc(g, e, target, .stun, 0.75, 1);
    } else {
        _ = c.applyCc(g, e, target, .stun, 0.25, 1);
        gainFury(g, e, h, if (tu.kind == .hero) 10.0 else 5.0);
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 2 or !d.recast.active()) return false;
    const b = c.buf(g, e) orelse return false;
    if (c.effect.blocksCast(b) or c.effect.blocksDash(b) or h.cast_lock > 0 or (c.mov(g, e) orelse return false).dash_t > 0) return false;
    const ps = c.pos(g, e) orelse return false;
    const st = c.st(g, e).?.*;
    const a = &c.data.hero(h.kind).abilities[2];
    _ = d.recast.advance(0);
    const emp = h.mp >= K.fury_cost;
    if (emp) h.mp -= K.fury_cost;
    const dmg = if (emp) ([5]f32{ 70, 95, 120, 145, 170 })[c.rankIdx(@max(1, h.rank[2]), 5)] + 1.35 * st.ad else a.damage(h.rank[2], st);
    _ = runEDash(g, e, h, cursor, dmg, emp, a.style, true);
    ps.face = c.dirTo(ps.p, cursor).angle();
    h.cast_lock = a.recover;
    g.emit(.{ .release = .{ .src = e, .slot = 2, .p = ps.p, .dir = ps.face, .a = a, .variant = @intFromBool(emp) } });
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const ps = c.pos(g, e) orelse return;
    switch (ctx.spell.origin_slot) {
        0 => {
            const ri = c.rankIdx(ctx.spell.rank, 5);
            const emp = h.mp >= K.fury_cost;
            if (emp) h.mp -= K.fury_cost;
            const vfx_var: u8 = @intFromBool(emp);
            const rad: f32 = if (emp) 375.0 else K.q_rad;
            const base_dmg = if (emp) ([5]f32{ 95, 135, 175, 215, 255 })[ri] + 0.90 * ctx.stats.ad else ctx.dmg;
            g.emit(.{ .area = .{ .p = ps.p, .dir = ps.face, .radius = rad, .a = ctx.spell.def, .src = e, .variant = vfx_var } });
            var heal_total: f32 = 0;
            var fury_gain: f32 = 0;
            const h_base = if (emp) ([5]f32{ 7.0, 10.0, 13.0, 16.0, 19.0 })[ri] else ([5]f32{ 2.5, 4.0, 5.5, 7.0, 8.5 })[ri];
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), ps.p, rad, .{}).slice()) |dst| {
                const tu = c.unit(g, dst) orelse continue;
                const minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
                g.hit(.{ .src = e, .dst = dst, .amount = if (minion) base_dmg * 0.5 else base_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ctx.spell.def.style, .variant = vfx_var });
                if (tu.kind == .hero or tu.kind.wild() or minion) {
                    heal_total += if (minion) h_base else h_base * 4.0;
                    if (!emp) fury_gain += if (tu.kind == .hero) 10.0 else 2.5;
                }
            }
            if (heal_total > 0) _ = c.healUnit(g, e, e, heal_total);
            if (!emp and fury_gain > 0) gainFury(g, e, h, @min(30.0, fury_gain));
        },
        1 => {
            d.f[1] = 4.0;
            if (c.atk(g, e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        2 => if (runEDash(g, e, h, ctx.cursor, ctx.dmg, false, ctx.spell.def.style, false) > 0) d.recast.arm(h.cd_max[2], 6.0, 2),
        3 => {
            d.u[1] = @min(3, @max(1, ctx.spell.rank));
            d.u[2] = 1;
            d.f[2..4].* = .{ 12.0, 0.25 };
            gainFury(g, e, h, 20.0);
            g.fields.clearSlot(g, e, 3);
            _ = c.spawnZone(g, e, ps.p, K.r_rad, 12.0, .{ .slot = 3, .follow_owner = true });
            g.emit(.{ .area = .{ .p = ps.p, .dir = ps.face, .radius = K.r_rad, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist < 450 and (my_hp.hp < my_hp.max * 0.85 or ctx.ehp.hp > my_hp.max * 0.30)) ctx.cast(ctx.tp) else false,
        2 => if (c.dynConst(ctx.h).recast.active()) (if (ctx.dist < K.e_range + 80) ctx.cast(ctx.tp.add(ctx.vel.mul(0.1))) else false) else if (ctx.dist > ctx.st.range + 40 and ctx.dist <= K.e_range + 80) ctx.cast(ctx.tp) else false,
        1 => c.aiTarget(ctx, ctx.st.range + 120),
        0 => c.aiTarget(ctx, K.q_rad),
        else => false,
    };
}

fn rigAt(dx: f32, dy: f32) !c.Rig {
    var r = try c.Rig.init(.renekton);
    r.maxFoe();
    r.foeAt(r.myPos().x + dx, r.myPos().y + dy);
    r.run(0.05);
    return r;
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn atkRun(r: *c.Rig, sec: f32) void {
    r.attack(r.foe);
    r.run(sec);
    r.stop();
}

fn exp(ok: bool) !void {
    return c.std.testing.expect(ok);
}

test "renekton passive fury gain and low-hp doubling" {
    var r = try rigAt(120, 0);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    try exp(h.mp == 0);
    atkRun(&r, 0.45);
    try exp(h.mp >= 4.9 and h.mp <= 5.5);
    c.hp(r.g, r.me).?.hp = c.hp(r.g, r.me).?.max * 0.4;
    h.mp = 0;
    r.run(1.5);
    atkRun(&r, 0.45);
    try exp(h.mp >= 9.9 and h.mp <= 10.5);
}
test "renekton Q damages, heals, and empowers at 50 fury" {
    var r = try rigAt(220, 0);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.6;
    const hp0 = php.hp;
    const foe0 = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 0.35);
    try exp(r.foeHp(r.foe) < foe0 and php.hp > hp0 and h.mp >= 9.9);
    h.cd[0] = 0;
    h.mp = 60;
    try exp(castVariant(h, 0) == 1);
    php.hp = php.max * 0.5;
    const hp_emp = php.hp;
    const foe_emp = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 0.35);
    try exp(h.mp <= 10.1 and r.foeHp(r.foe) < foe_emp and php.hp - hp_emp > 45);
}
test "renekton W stuns and empowered W breaks shields" {
    var r = try rigAt(120, 0);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    c.shieldUnit(r.g, r.foe, 2000, 5.0);
    try exp(fhp.shield > 1500);
    h.mp = 60;
    r.cast(1, r.foePos());
    const m = modifyBasicAttack(r.g, r.me, h, r.foe);
    try exp(m.instant and m.vfx_slot == 1 and m.vfx_variant == 1 and m.hit_style.? == .buff_haste);
    atkRun(&r, 0.40);
    try exp(h.mp <= 10.1 and fhp.shield == 0 and r.hasBuff(r.foe, .stun));
}
test "renekton E dashes, unlocks recast on hit, and empowered E2 shreds armor" {
    var r = try rigAt(160, 160);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const armor0 = c.st(r.g, r.foe).?.armor;
    go(&r, 2, r.myPos().add(.{ .x = 320, .y = 320 }), 0.45);
    try exp(c.dynConst(h).recast.active() and h.mp >= 4.9);
    h.mp = 60;
    go(&r, 2, r.foePos(), 0.45);
    try exp(!c.dynConst(h).recast.active() and h.mp <= 10.1 and c.st(r.g, r.foe).?.armor < armor0 * 0.80);
}
test "renekton R grants bonus max HP, fury, and magic aura damage" {
    var r = try rigAt(180, 0);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const max0 = php.max;
    const foe0 = r.foeHp(r.foe);
    go(&r, 3, r.myPos(), 1.2);
    try exp(php.max > max0 + 600 and h.mp > 30 and r.foeHp(r.foe) < foe0 and for (r.g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.owner.eql(r.me) and fld.slot == 3 and fld.follow_owner and fld.left > 0) break true;
    } else false);
}

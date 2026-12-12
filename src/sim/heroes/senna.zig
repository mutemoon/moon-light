const c = @import("common.zig");

const K = .{ .q_rng = @as(f32, 1300), .q_hw = @as(f32, 75), .w_rng = @as(f32, 1300), .w_spd = @as(f32, 1200), .w_w = @as(f32, 65), .w_aoe = @as(f32, 280), .e_rad = @as(f32, 400), .r_rng = @as(f32, 20000), .r_dmg_hw = @as(f32, 140), .r_sh_hw = @as(f32, 450) };

pub const def: c.data.HeroDef = .{
    .name = "赛娜",
    .title = "涤魂圣枪",
    .role = "射手 / 辅助",
    .lore = "摆脱黑雾诅咒的圣枪游侠，以黑雾与圣光同时治愈盟友并贯穿敌人。",
    .passive = .{ "救赎", "收集黑雾层数：每层 +0.75 AD，每 20 层 +20 射程与 +10% 暴击，溢出暴击转化为生命偷取。" },
    .base = .{ .hp = 530, .mp = 350, .hp_regen = 0.7, .mp_regen = 2.3, .ad = 50, .armor = 25, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 600 },
    .per = .{ .hp = 89, .mp = 45, .hp_regen = 0.11, .mp_regen = 0.08, .ad = 0, .armor = 4.0, .mr = 1.3, .as_pct = 0.025 },
    .projectile_speed = 2500,
    .visual_base = .ash,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .eclipse, .black_cleaver, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{ .name = "穿透黑暗", .desc = "发射光束治疗友军，同时对敌人造成物理伤害并减速 15%。", .kind = .special, .style = .bolt_phys, .cd = 15, .mana = 70, .dmg = 30, .dmg_per = 25, .dtype = .physical, .range = K.q_rng, .radius = K.q_hw, .windup = 0.35, .recover = 0.10, .cc = .slow, .cc_amt = 0.15, .cc_dur = 1.5 },
        .{ .name = "最后拥抱", .desc = "投掷黑雾对命中敌人造成物理伤害并在短暂延迟后爆发，禁锢目标及周围敌人 1.25–2.25 秒。", .kind = .special, .style = .bolt_magic, .cd = 11, .mana = 50, .dmg = 70, .dmg_per = 40, .dtype = .physical, .range = K.w_rng, .radius = K.w_w, .speed = K.w_spd, .windup = 0.25, .recover = 0.10 },
        .{ .name = "黑雾之咒", .desc = "自身与 400 范围内友军获得伪装与 20% (+5%/100 AP) 移速加成。", .kind = .special, .style = .buff_haste, .cd = 26, .cd_per = 1.5, .mana = 70, .range = K.e_rad, .radius = K.e_rad, .windup = 0.25, .recover = 0.05 },
        .{ .name = "黎明阴影", .desc = "发射全图光束伤害并揭示敌人 3 秒，同时为友军提供护盾。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 20, .mana = 100, .dmg = 250, .dmg_per = 150, .ap = 0.70, .dtype = .physical, .range = K.r_rng, .radius = K.r_dmg_hw, .shield = 120, .shield_per = 40, .windup = 0.80, .recover = 0.25 },
    },
};

fn inRect(origin: c.Vec2, dir: c.Vec2, length: f32, half_width: f32, p: c.Vec2, radius: f32) bool {
    const rel = p.sub(origin);
    const along = rel.dot(dir);
    return along >= -radius and along <= length + radius and @abs(rel.dot(c.Vec2.init(-dir.y, dir.x))) <= half_width + radius;
}
fn beamAllies(g: *c.Game, e: c.Entity, team: u8, p: c.Vec2, dir: c.Vec2, rng: f32, hw: f32, val: f32, shield: bool) void {
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null or c.kits.realmIsolated(g, e, ally) or !inRect(p, dir, rng, hw, c.posOf(g, ally), c.radiusOf(g, ally))) continue;
        if (shield) c.shieldUnit(g, ally, val, 3.0) else _ = c.healUnit(g, e, ally, val);
    }
}
fn detonateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, burst_p: c.Vec2) void {
    const d = c.dyn(h);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), burst_p, K.w_aoe, .{}).slice()) |tgt| if (!c.kits.realmIsolated(g, e, tgt)) {
        _ = c.applyCc(g, e, tgt, .root, 1.25 + 0.25 * @as(f32, @floatFromInt(c.rankIdx(d.u[4], 5))), 0);
    };
    g.emit(.{ .area = .{ .p = burst_p, .dir = 0, .radius = K.w_aoe, .a = &def.abilities[1], .src = e } });
    d.u[3] = 0;
    d.f[10] = 0;
    d.ent[2] = .none;
}
fn syncMist(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st_opt: ?c.data.Stats) void {
    const d = c.dyn(h);
    for (g.heroes[c.teamOf(g, e)], 0..) |ally, idx| {
        const bit: u8 = @as(u8, 1) << @as(u3, @intCast(idx));
        if (st_opt) |st| if (g.aliveUnit(ally)) |au| if (c.posOf(g, ally).dist(c.posOf(g, e)) <= K.e_rad) {
            au.stealth = .camouflage;
            c.addBuff(g, ally, .{ .kind = .ms, .value = 0.20 + 0.05 * (st.ap / 100.0), .time = 0.2, .src = e });
            d.u[2] |= bit;
            continue;
        };
        if ((d.u[2] & bit) != 0) {
            if (if (st_opt != null) g.aliveUnit(ally) else c.unit(g, ally)) |au| au.stealth = .none;
            d.u[2] &= ~bit;
        }
    }
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return @floor(@as(f32, @floatFromInt(c.dynConst(h).perm_u)) / 20.0) * 20.0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const mist: f32 = @floatFromInt(c.dynConst(h).perm_u);
    s.ad += mist * 0.75;
    const total_crit = s.crit + @floor(mist / 20.0) * 0.10;
    if (total_crit > 1.0) {
        s.lifesteal += (total_crit - 1.0) * 0.35;
        s.crit = 1.0;
    } else s.crit = total_crit;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const r: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[slot]) - 1);
    return ([4]f32{ 70.0 + 10.0 * r, 50.0 + 5.0 * r, def.abilities[2].mana, def.abilities[3].mana })[slot];
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 0 or slot == 3) c.dyn(h).u[1] = slot + 1;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);
    const p = c.posOf(g, e);
    const bad = @max(0.0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(@max(@as(u8, 1), h.level) - 1))));
    switch (ctx.slot) {
        0 => {
            const rf: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
            const dir = c.dirTo(p, ctx.cursor);
            const q_heal = 40.0 + 20.0 * rf + 0.40 * bad + 0.50 * ctx.stats.ap;
            _ = c.rectHit(g, e, p, dir.angle(), K.q_rng, K.q_hw, ctx.spell.def, 30.0 + 25.0 * rf + 0.60 * bad, .{ .kind = .slow, .dur = 1.5, .amt = 0.15 });
            _ = c.healUnit(g, e, e, q_heal);
            beamAllies(g, e, my_team, p, dir, K.q_rng, K.q_hw, q_heal, false);
            g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = K.q_rng, .a = ctx.spell.def, .src = e } });
        },
        1 => {
            d.ent[1] = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, 70.0 + 40.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + 0.90 * bad, .{});
            d.pt[0] = c.posOf(g, d.ent[1]);
            d.u[4] = ctx.spell.rank;
            d.u[0] = 1;
        },
        2 => {
            const dur = 6.0 + 0.5 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)));
            d.f[11] = dur;
            _ = c.spawnZone(g, e, p, K.e_rad, dur, .{ .tag = 1, .follow_owner = true });
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = K.e_rad, .a = ctx.spell.def, .src = e } });
            syncMist(g, e, h, ctx.stats);
        },
        3 => {
            const rf: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 3));
            const dir = c.dirTo(p, ctx.cursor);
            const r_shield = 120.0 + 40.0 * rf + 0.50 * ctx.stats.ap;
            _ = c.rectHit(g, e, p, dir.angle(), K.r_rng, K.r_dmg_hw, ctx.spell.def, 250.0 + 150.0 * rf + 1.15 * bad + 0.70 * ctx.stats.ap, .{});
            c.shieldUnit(g, e, r_shield, 3.0);
            beamAllies(g, e, my_team, p, dir, K.r_rng, K.r_sh_hw, r_shield, true);
            var eq = g.w.query(&.{ .unit, .pos, .health });
            while (eq.next()) |er| {
                const eu = er.get(.unit);
                if (eu.alive and eu.team != my_team and !eu.kind.structure() and inRect(p, dir, K.r_rng, K.r_sh_hw, er.get(.pos).p, eu.radius)) eu.reveal = @max(eu.reveal, 3.0);
            }
            g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = K.r_rng, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (tu.kind.structure()) return;
    const d = c.dyn(h);
    if (tu.alive and tu.kind == .hero and (flags.basic or flags.ability)) if (c.hero(g, dst)) |dh| {
        const slot: usize = @min(@as(usize, dh.slot), 4);
        if (d.f[5 + slot] <= 0) if (d.f[slot] > 0) {
            d.perm_u +|= 1;
            d.f[slot] = 0;
            d.f[5 + slot] = 6.0;
            g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.25, .radius = 80, .color = c.data.hero(h.kind).color });
        } else {
            d.f[slot] = 4.0;
        };
    };
    if (!flags.ability or d.u[0] != 1 or c.posOf(g, dst).dist(d.pt[0]) > 220.0) return;
    d.u[0] = 0;
    d.ent[1] = .none;
    const hit_p = c.posOf(g, dst);
    if (!tu.alive) return detonateW(g, src, h, hit_p);
    d.u[3] = 1;
    d.ent[2] = dst;
    d.pt[1] = hit_p;
    d.f[10] = 1.0;
    g.fx(hit_p, .{ .kind = .telegraph_ring, .dur = 1.0, .radius = K.w_aoe, .team = c.teamOf(g, src), .color = c.data.hero(h.kind).abilities[1].color });
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    if (!victim_kind.structure()) kh.kit.dyn.perm_u +|= if (victim_kind == .hero or victim_kind == .siege or victim_kind == .dragon or victim_kind == .baron) 2 else 1;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    for (0..10) |i| c.tickDown(&d.f[i], c.dt);
    if (d.u[1] != 0) {
        const slot = d.u[1] - 1;
        d.u[1] = 0;
        if (h.cast.slot == slot and h.cast.t > 0) {
            const p = c.posOf(g, e);
            const dir = c.dirTo(p, h.cast.at);
            const rng = if (slot == 0) K.q_rng else K.r_rng;
            for (if (slot == 0) &[1]f32{K.q_hw} else &[2]f32{ K.r_dmg_hw, K.r_sh_hw }) |w| g.fx(p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = rng, .width = w, .dir = dir.angle(), .to = p.add(dir.mul(rng)), .team = c.teamOf(g, e), .color = c.data.hero(h.kind).abilities[slot].color });
        }
    }
    d.u[0] = @intFromBool(d.u[0] == 1 and !d.ent[1].isNone() and g.w.get(d.ent[1], .proj) != null);
    if (d.u[0] == 1) d.pt[0] = c.posOf(g, d.ent[1]) else d.ent[1] = .none;
    if (d.u[3] == 1) {
        if (!d.ent[2].isNone() and g.aliveUnit(d.ent[2]) != null) {
            d.pt[1] = c.posOf(g, d.ent[2]);
            if (c.tickWindow(&d.f[10])) detonateW(g, e, h, d.pt[1]);
        } else detonateW(g, e, h, d.pt[1]);
    }
    if (d.f[11] > 0) {
        c.tickDown(&d.f[11], c.dt);
        if (d.f[11] <= 0 or g.aliveUnit(e) == null) d.f[11] = 0;
        syncMist(g, e, h, if (d.f[11] > 0) c.st(g, e).?.* else null);
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (ctx.dist <= ctx.a.range * 0.92 or my_hp.hp < my_hp.max * 0.75) ctx.cast(ctx.tp.add(ctx.vel.mul(0.15))) else false,
        1 => c.aiLead(ctx, ctx.a.range * 0.90, 0.25),
        2 => if (ctx.dist < ctx.st.range + 150.0 and my_hp.hp < my_hp.max * 0.65) ctx.cast(ctx.p) else false,
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.65 or my_hp.hp < my_hp.max * 0.50) c.aiLead(ctx, 3000.0, 0.3) else false,
        else => false,
    };
}

fn sennaSetup(ax: f32, fx: ?f32) !c.Rig {
    var r = try c.Rig.init(.senna);
    r.maxFoe();
    r.run(0.05);
    r.fullMp();
    r.g.teleport(r.ally, .{ .x = ax, .y = 7000 });
    if (fx) |x| r.foeAt(x, 7000);
    r.tick();
    return r;
}
fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
fn exp(ok: bool) !void {
    return c.std.testing.expect(ok);
}

test "senna passive mist scales AD, range, crit, and excess crit lifesteal" {
    var r = try c.Rig.init(.senna);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    r.run(0.05);
    const base_ad = c.st(r.g, r.me).?.ad;
    try exp(extraRange(h) == 0);
    h.kit.dyn.perm_u = 40;
    r.run(0.05);
    const st40 = c.st(r.g, r.me).?;
    try exp(st40.ad >= base_ad + 29.9 and extraRange(h) == 40 and st40.crit >= 0.199);
    h.kit.dyn.perm_u = 220;
    r.run(0.05);
    const st220 = c.st(r.g, r.me).?;
    try exp(st220.crit <= 1.001 and st220.lifesteal > 0.03);
}
test "senna Q damages/slows enemy and heals ally in beam" {
    var r = try sennaSetup(6700, 7000);
    defer r.deinit();
    const ally_hp = c.hp(r.g, r.ally).?;
    ally_hp.hp = @max(50.0, ally_hp.max - 300.0);
    const before_ally = ally_hp.hp;
    const before_foe = r.foeHp(r.foe);
    go(&r, 0, 7000, 0.2);
    try exp(before_foe == r.foeHp(r.foe));
    r.run(0.3);
    try exp(ally_hp.hp > before_ally and r.foeHp(r.foe) < before_foe and r.hasBuff(r.foe, .slow));
}
test "senna W damages on hit and roots AoE after delay" {
    var r = try sennaSetup(6000, 6850);
    defer r.deinit();
    const foe2 = r.g.heroes[1][1];
    r.g.teleport(foe2, .{ .x = 6950, .y = 7100 });
    r.tick();
    const hp0 = r.foeHp(r.foe);
    go(&r, 1, 6850, 0.7);
    try exp(r.foeHp(r.foe) < hp0 and !r.hasBuff(r.foe, .root));
    r.run(1.2);
    try exp(r.hasBuff(r.foe, .root) and r.hasBuff(foe2, .root));
}
test "senna E grants camouflage, MS, and spawns mist ground field" {
    var r = try sennaSetup(6550, null);
    defer r.deinit();
    const base_ms = c.st(r.g, r.me).?.ms;
    go(&r, 2, r.myPos().x, 0.35);
    try exp(c.unit(r.g, r.me).?.stealth == .camouflage and c.unit(r.g, r.ally).?.stealth == .camouflage and c.st(r.g, r.me).?.ms > base_ms);
    try exp(for (r.g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(r.me) and f.left > 0) break true;
    } else false);
}
test "senna R global beam damages/reveals enemies and shields allies after windup" {
    var r = try sennaSetup(8500, 10000);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    go(&r, 3, 10000, 0.5);
    try exp(hp0 == r.foeHp(r.foe));
    r.run(0.4);
    try exp(c.hp(r.g, r.ally).?.shield > 0 and r.foeHp(r.foe) < hp0 and c.unit(r.g, r.foe).?.reveal > 0);
}

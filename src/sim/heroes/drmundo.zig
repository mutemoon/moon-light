const c = @import("common.zig");

const F = .{ .p_cd = 0, .can_t = 1, .w_t = 2, .w_acc = 3, .w_grey = 4, .e_t = 5, .r_t = 6, .r_bonus_hp = 7, .e_swat_t = 8 };
const U = .{ .p_pending = 0, .can_active = 1, .q_armed = 2, .w_rank = 3, .e_rank = 4, .r_rank = 5 };
const K = .{ .can_tag = 77, .can_r = 65.0, .w_dur = 3.0, .w_dt = 0.25, .w_r = 325.0 };
const q_tbl = .{ .cost = [5]f32{ 50, 60, 70, 80, 90 }, .pct = [5]f32{ 0.20, 0.225, 0.25, 0.275, 0.30 }, .min = [5]f32{ 80, 130, 180, 230, 280 } };
const w_tbl = .{ .tick = [5]f32{ 5, 8.75, 12.5, 16.25, 20 }, .burst = [5]f32{ 20, 35, 50, 65, 80 } };
const e_tbl = .{ .cost = [5]f32{ 10, 25, 40, 55, 70 }, .pad = [5]f32{ 0.02, 0.023, 0.026, 0.029, 0.032 }, .dmg = [5]f32{ 5, 15, 25, 35, 45 } };
const r_tbl = .{ .hp = [3]f32{ 0.15, 0.20, 0.25 }, .ms = [3]f32{ 0.15, 0.25, 0.35 }, .heal = [3]f32{ 0.20, 0.40, 0.60 } };

pub const def: c.data.HeroDef = .{
    .name = "蒙多医生",
    .title = "祖安狂人",
    .role = "战士 / 坦克",
    .lore = "祖安街头毫无痛觉的巨汉，用重度化学药剂与钝器向一切挡路者证明自己想去哪就去哪。",
    .passive = .{ "想去哪就去哪", "每5秒回复0.4-2.7%最大生命值；定期免疫一次硬控并掉落化学罐子，拾取后回血并缩减被动冷却。" },
    .base = .{ .hp = 613, .hp_regen = 1.4, .ad = 61, .armor = 32, .mr = 29, .attack_speed = 0.67, .ms = 345, .range = 125 },
    .per = .{ .hp = 103, .hp_regen = 0.15, .ad = 2.5, .armor = 3.7, .mr = 2.05, .as_pct = 0.033 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .heartsteel, .steelcaps, .sunfire_aegis, .spirit_visage, .unending_despair, .thornmail },
    .abilities = .{
        .{ .name = "病毒毒素", .desc = "消耗生命投掷骨锯，造成目标当前生命值20/22.5/25/27.5/30%魔法伤害（保底80/130/180/230/280）并减速40%持续2秒。", .kind = .special, .style = .bolt_magic, .cd = 4.0, .mana = 0, .dtype = .magic, .range = 1050, .radius = 60, .speed = 2000, .windup = 0.25, .recover = 0.05, .cc = .slow, .cc_amt = 0.40, .cc_dur = 2.0, .color = c.style.vfx_pal.magenta },
        .{ .name = "心脏电击器", .desc = "消耗8%当前生命充能最多3秒，持续电击周围敌人并存储所受伤害；再次激活造成范围魔法伤害并回复存储生命值。", .kind = .special, .style = .zone_magic, .cd = 17.0, .cd_per = 0.5, .mana = 0, .dtype = .magic, .radius = 325, .color = c.style.vfx_pal.violet },
        .{ .name = "钝器创伤", .desc = "被动提供2-3.2%最大生命值额外攻击力；主动消耗生命强化下次普攻并重置攻击计时，造成额外物理伤害。", .kind = .special, .style = .cleave, .cd = 9.0, .cd_per = 0.75, .mana = 0, .dtype = .physical, .range = 650, .radius = 65, .color = c.style.vfx_pal.ember },
        .{ .name = "最大剂量", .desc = "注射化学药剂持续10秒，获得15/20/25%已损失生命值的最大生命、15/25/35%移速与20/40/60%最大生命值回复。", .kind = .special, .style = .ult_burst, .cd = 120.0, .mana = 0, .color = c.style.vfx_pal.venom },
    },
};

fn bonusHp(h: *const c.comp.Hero, total_hp: f32) f32 {
    return @max(0.0, total_hp - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1))));
}
fn spendHealth(g: *c.Game, e: c.Entity, raw_cost: f32) void {
    const hp = c.hp(g, e) orelse return;
    if (hp.hp > 1.0 and raw_cost > 0) hp.hp = @max(1.0, hp.hp - raw_cost);
}
fn detonateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[F.w_t] <= 0) return;
    g.fields.clearSlot(g, e, 1);
    const u = c.unit(g, e) orelse {
        d.f[F.w_t] = 0;
        d.f[F.w_grey] = 0;
        return;
    };
    const pos = c.posOf(g, e);
    const burst = w_tbl.burst[c.rankIdx(d.u[U.w_rank], 5)] + 0.07 * bonusHp(h, c.st(g, e).?.hp);
    g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(g, e)) |p| p.face else 0, .radius = K.w_r, .a = &def.abilities[1], .src = e } });
    var hit_hero = false;
    for (c.effect.queryCircle(g, e, u.team, pos, K.w_r, .{}).slice()) |dst| {
        if (c.unit(g, dst)) |tu| if (tu.kind == .hero) {
            hit_hero = true;
        };
        g.hit(.{ .src = e, .dst = dst, .amount = burst, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
        g.fx(pos, .{ .kind = .arc_bolt, .radius = 12.0, .to = c.posOf(g, dst), .dur = 0.14, .up = 1.15, .inner = 0.90, .color = c.style.vfx_pal.magenta });
    }
    if (d.f[F.w_grey] > 0) _ = c.healUnit(g, e, e, if (hit_hero) d.f[F.w_grey] else d.f[F.w_grey] * 0.5);
    d.f[F.w_t] = 0;
    d.f[F.w_acc] = 0;
    d.f[F.w_grey] = 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[F.r_t] > 0) s.hp += d.f[F.r_bonus_hp];
    s.hp_regen += s.hp * (c.effect.levelLerp(h.level, 0.004, 0.027) / 5.0);
    if (h.rank[2] > 0) s.ad += s.hp * e_tbl.pad[c.rankIdx(h.rank[2], 5)];
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[F.e_t] > 0) 50.0 else 0.0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F.e_t] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (d.f[F.e_t] <= 0) return .{};
    return .{ .bonus = e_tbl.dmg[c.rankIdx(d.u[U.e_rank], 5)] + 0.05 * bonusHp(h, c.st(g, e).?.hp), .hit_style = .cleave, .vfx_slot = 2 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[F.e_t] <= 0) return;
    d.f[F.e_t] = 0;
    d.f[F.e_swat_t] = 0.05;
    const mp = c.posOf(g, e);
    const tp = c.posOf(g, target);
    d.pt[1] = mp;
    d.ent[0] = target;
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(mp, tp).angle(), .radius = 160.0, .a = &def.abilities[2], .src = e } });
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind.structure()) return;
    const d = c.dyn(kh);
    if (d.f[F.e_swat_t] <= 0 or !victim.eql(d.ent[0])) return;
    d.f[F.e_swat_t] = 0;
    d.ent[0] = .none;
    const vp = c.posOf(g, victim);
    const st = if (c.st(g, killer)) |s| s.* else return;
    const swat_dmg = st.ad + e_tbl.dmg[c.rankIdx(d.u[U.e_rank], 5)] + 0.05 * bonusHp(kh, st.hp);
    const victim_team: u8 = if (c.unit(g, victim)) |vu| vu.team else (1 - c.teamOf(g, killer));
    const victim_hero: u8 = if (victim_kind == .hero) (if (c.hero(g, victim)) |vh| @backingInt(vh.kind) else 255) else 255;
    _ = c.spawnLinear(g, killer, vp, &def.abilities[2], swat_dmg, .{ .start = vp, .dir = c.dirTo(d.pt[1], vp), .speed = 1600, .dtype = .physical, .pierce = true, .color = c.style.vfx_pal.ember, .vfx_slot = 2, .hit_style = .cleave, .victim_unit = victim, .victim_team = victim_team, .victim_hero = victim_hero, .has_victim_mesh = true });
    g.fx(vp, .{ .kind = .burst, .dur = 0.24, .radius = 120.0, .color = c.style.vfx_pal.ember });
}
pub fn onIncomingCc(g: *const c.Game, dst: c.Entity, h: *c.comp.Hero, cc: c.data.Cc) bool {
    const du = c.unit(g, dst) orelse return false;
    const d = c.dyn(h);
    if (!du.alive or d.f[F.p_cd] > 0 or !c.effect.isHardCc(cc)) return false;
    d.f[F.p_cd] = c.effect.levelLerp(h.level, 60.0, 15.0);
    d.u[U.p_pending] = 1;
    return true;
}
pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, _: c.data.DamageType) void {
    const d = c.dyn(h);
    if (d.f[F.w_t] <= 0 or dealt <= 0) return;
    d.f[F.w_grey] = @min(max_hp * 0.5, d.f[F.w_grey] + dealt * (if (d.f[F.w_t] >= K.w_dur - 0.75) @as(f32, 0.80) else 0.25));
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (!flags.proc and flags.ability and dealt == 0 and d.u[U.q_armed] != 0) {
        d.u[U.q_armed] = 0;
        const dhp = c.hp(g, dst) orelse return;
        const idx = c.rankIdx(h.rank[0], 5);
        g.hit(.{ .src = src, .dst = dst, .amount = @max(q_tbl.min[idx], dhp.hp * q_tbl.pct[idx]), .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_magic });
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot == 1 and c.dyn(h).f[F.w_t] > 0) {
        detonateW(g, e, h);
        return true;
    }
    return false;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const hp = c.hp(ctx.g, ctx.e) orelse return;
    const idx5 = c.rankIdx(ctx.spell.rank, 5);
    if (ctx.slot == 0) {
        spendHealth(ctx.g, ctx.e, q_tbl.cost[idx5]);
        d.u[U.q_armed] = 1;
        _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .vfx_slot = 0 });
    } else if (ctx.slot == 1) {
        spendHealth(ctx.g, ctx.e, hp.hp * 0.08);
        d.f[F.w_t] = K.w_dur;
        d.f[F.w_acc] = K.w_dt;
        d.f[F.w_grey] = 0;
        d.u[U.w_rank] = ctx.spell.rank;
        ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
        _ = c.spawnZone(ctx.g, ctx.e, c.posOf(ctx.g, ctx.e), K.w_r, K.w_dur, .{ .slot = 1, .follow_owner = true });
    } else if (ctx.slot == 2) {
        spendHealth(ctx.g, ctx.e, e_tbl.cost[idx5]);
        d.f[F.e_t] = 4.0;
        d.u[U.e_rank] = ctx.spell.rank;
        if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
    } else if (ctx.slot == 3) {
        const idx3 = c.rankIdx(ctx.spell.rank, 3);
        d.f[F.r_t] = 10.0;
        d.f[F.r_bonus_hp] = @max(0.0, hp.max - hp.hp) * r_tbl.hp[idx3];
        d.u[U.r_rank] = ctx.spell.rank;
        c.addMs(ctx.g, ctx.e, r_tbl.ms[idx3], 10.0, false);
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    const hp = c.hp(g, e) orelse return;
    const pos = c.posOf(g, e);
    if (d.f[F.e_swat_t] > 0) {
        d.f[F.e_swat_t] = 0;
        d.ent[0] = .none;
    }
    c.tickDown(&d.f[F.p_cd], c.dt);
    if (d.u[U.p_pending] != 0) {
        d.u[U.p_pending] = 0;
        spendHealth(g, e, hp.hp * 0.04);
        const drop_p = g.nav.snap(pos.add(c.Vec2.fromAngle((if (c.pos(g, e)) |p| p.face else 0) + 1.0).mul(260)));
        if (g.fields.spawnPickup(e, u.team, drop_p, K.can_r, 7.0, hp.max * 0.04, 255, 0, K.can_tag)) |idx| g.fields.list[idx].slot = 0;
        d.pt[0] = drop_p;
        d.f[F.can_t] = 7.0;
        d.u[U.can_active] = 1;
    }
    if (d.u[U.can_active] != 0) {
        c.tickDown(&d.f[F.can_t], c.dt);
        const has_can = for (g.fields.list) |f| {
            if (f.kind == .pickup and f.left > 0 and f.owner.eql(e) and f.tag == K.can_tag) break true;
        } else false;
        if (!has_can) {
            if (d.f[F.can_t] > 0.1 and pos.dist(d.pt[0]) <= K.can_r + 80.0) d.f[F.p_cd] = @max(0.0, d.f[F.p_cd] - 15.0);
            d.u[U.can_active] = 0;
            d.f[F.can_t] = 0;
        }
    }
    if (d.f[F.w_t] > 0) {
        d.f[F.w_acc] += c.dt;
        if (d.f[F.w_acc] >= K.w_dt) {
            d.f[F.w_acc] -= K.w_dt;
            const dmg = w_tbl.tick[c.rankIdx(d.u[U.w_rank], 5)];
            for (c.effect.queryCircle(g, e, u.team, pos, K.w_r, .{}).slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
                g.fx(pos, .{ .kind = .arc_bolt, .radius = 12.0, .to = c.posOf(g, dst), .dur = 0.11, .up = 1.15, .inner = 0.90, .color = c.style.vfx_pal.violet });
            }
        }
        d.f[F.w_t] = @max(0.0, d.f[F.w_t] - c.dt);
        if (d.f[F.w_t] <= 0) detonateW(g, e, h);
    }
    c.tickDown(&d.f[F.e_t], c.dt);
    if (d.f[F.r_t] > 0) {
        _ = c.healUnit(g, e, e, (hp.max * r_tbl.heal[c.rankIdx(d.u[U.r_rank], 3)] / 10.0) * c.dt);
        if (c.tickWindow(&d.f[F.r_t])) d.f[F.r_bonus_hp] = 0;
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    const d = c.dyn(ctx.h);
    if (ctx.slot == 3) return if (ctx.dist < 600 and my_hp.hp < my_hp.max * 0.65) ctx.cast(ctx.p) else false;
    if (ctx.slot == 0) return c.aiLead(ctx, 950, 0.25);
    if (ctx.slot == 1) return if (ctx.dist <= K.w_r and (d.f[F.w_t] <= 0 or d.f[F.w_t] <= 0.4 or d.f[F.w_grey] > my_hp.max * 0.15)) ctx.cast(ctx.p) else false;
    return if (ctx.slot == 2) c.aiTarget(ctx, ctx.st.range + 120) else false;
}

fn hasWField(g: *c.Game, owner: c.Entity) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(owner) and f.left > 0) return true;
    return false;
}
fn scanVictimProj(r: *c.Rig) bool {
    var saw = false;
    for (0..36) |_| {
        r.tick();
        var pq = r.g.w.query(&.{.proj});
        while (pq.next()) |pr| if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 2 and pr.get(.proj).has_victim_mesh) {
            saw = true;
        };
    }
    return saw;
}
fn duel(foe_x: ?f32) !c.Rig {
    var r = try c.Rig.init(.drmundo);
    if (foe_x) |fx| {
        r.maxFoe();
        r.foeAt(fx, 7000);
    }
    return r;
}
test "drmundo P blocks hard CC and spawns canister for heal + CD refund" {
    var r = try duel(6550);
    defer r.deinit();
    const hp = c.hp(r.g, r.me).?;
    const pre_hp = hp.hp;
    try c.std.testing.expect(!c.applyCc(r.g, r.foe, r.me, .stun, 2.0, 0) and !r.hasBuff(r.me, .stun));
    r.tick();
    const d = c.dyn(c.hero(r.g, r.me).?);
    const cd0 = d.f[F.p_cd];
    try c.std.testing.expect(hp.hp < pre_hp and cd0 > 5.0);
    r.meAt(d.pt[0].x, d.pt[0].y);
    r.run(0.1);
    try c.std.testing.expect(d.f[F.p_cd] < cd0 - 10.0);
}
test "drmundo Q deals % current HP magic damage and slows" {
    var r = try duel(6650);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    const my0 = r.myHp();
    r.cast(0, r.foePos());
    r.run(0.55);
    try c.std.testing.expect(r.myHp() < my0 and r.foeHp(r.foe) < hp0 - 100.0 and r.hasBuff(r.foe, .slow));
}
test "drmundo W stores grey health, ticks damage, and recasts for burst + heal" {
    var r = try duel(6550);
    defer r.deinit();
    const fhp0 = r.foeHp(r.foe);
    r.cast(1, r.myPos());
    r.run(0.35);
    try c.std.testing.expect(hasWField(r.g, r.me));
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 400.0, .dtype = .physical, .flags = .{ .ability = true } });
    r.run(0.1);
    try c.std.testing.expect(c.dyn(c.hero(r.g, r.me).?).f[F.w_grey] > 50.0);
    const hp_re = r.myHp();
    r.cast(1, r.myPos());
    r.run(0.1);
    try c.std.testing.expect(r.foeHp(r.foe) < fhp0 and r.myHp() > hp_re and c.dyn(c.hero(r.g, r.me).?).f[F.w_t] == 0 and !hasWField(r.g, r.me));
}
test "drmundo E grants passive AD from max HP, empowers basic attack, and swats killed unit" {
    var r = try duel(6520);
    defer r.deinit();
    r.run(0.05);
    const st = c.st(r.g, r.me).?;
    try c.std.testing.expect(st.ad >= def.base.ad + def.per.ad * 17.0 + st.hp * 0.03);
    const hp0 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.attack(r.foe);
    r.run(0.6);
    r.stop();
    try c.std.testing.expect(r.foeHp(r.foe) < hp0);
    const creep = r.g.spawnMinion(.melee, 1, 1, r.foePos(), false);
    c.hp(r.g, creep).?.hp = 10.0;
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 6850, .y = 7000 });
    r.tick();
    const f2_0 = r.foeHp(foe2);
    c.hero(r.g, r.me).?.cd[2] = 0;
    r.cast(2, r.foePos());
    r.attack(creep);
    const saw_v = scanVictimProj(&r);
    r.stop();
    try c.std.testing.expect(saw_v and r.foeHp(foe2) < f2_0);
}
test "drmundo R grants missing-HP bonus health, move speed, and sustained healing" {
    var r = try duel(null);
    defer r.deinit();
    const hp = c.hp(r.g, r.me).?;
    hp.hp = hp.max * 0.40;
    const max0 = hp.max;
    const hp0 = hp.hp;
    r.cast(3, r.myPos());
    r.run(0.1);
    try c.std.testing.expect(hp.max > max0 + 100.0 and r.hasBuff(r.me, .ms));
    r.run(2.0);
    try c.std.testing.expect(hp.hp > hp0 + 300.0);
}

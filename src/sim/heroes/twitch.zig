const c = @import("common.zig");

const K = .{ .poison_dur = @as(f32, 6.0), .poison_tick = @as(f32, 0.5), .cask_dur = @as(f32, 3.0), .cask_r = @as(f32, 250.0), .spray_dur = @as(f32, 6.0), .spray_extra = @as(f32, 300.0) };

pub const def: c.data.HeroDef = .{
    .name = "图奇",
    .title = "瘟疫之源",
    .role = "射手 / 刺客",
    .lore = "潜伏在月光暗巷的疫鼠射手，以淬毒弩矢不断叠加真实伤害并在暗影中展开穿透齐射。",
    .passive = .{ "致命毒液", "普攻与毒瓶为目标叠加最多6层毒液，持续6秒每秒造成1-5(+3%AP)真实伤害。" },
    .base = .{ .hp = 590, .mp = 300, .hp_regen = 3.75, .mp_regen = 7.25, .ad = 59, .armor = 27, .mr = 30, .attack_speed = 0.679, .ms = 330, .range = 550 },
    .per = .{ .hp = 98, .mp = 40, .hp_regen = 0.6, .mp_regen = 0.45, .ad = 3.1, .armor = 4.2, .mr = 1.3, .as_pct = 0.0338 },
    .projectile_speed = 2200,
    .visual_base = .ash,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{ .name = "埋伏", .desc = "1秒延迟后进入伪装并获得移速加成，破隐后获得持续4秒的攻速加成；参与击杀英雄重置冷却。", .kind = .special, .style = .buff_haste, .cd = 16, .mana = 40, .range = 500, .buff_dur = 10 },
        .{ .name = "毒瓶", .desc = "向目标区域投掷毒瓶，留下持续3秒的减速毒雾并每秒叠加1层致命毒液。", .kind = .special, .style = .zone_magic, .cd = 13, .cd_per = 1, .mana = 70, .dtype = .magic, .range = 950, .radius = K.cask_r, .windup = 0.24, .recover = 0.1, .cc = .slow, .cc_amt = 0.30, .cc_dur = 1.0 },
        .{ .name = "污染", .desc = "引爆周围中毒敌人身上的毒液层数，造成基础物理伤害与每层额外物理和法术伤害。", .kind = .special, .style = .bolt_phys, .cd = 12, .cd_per = 1, .mana = 50, .dmg = 20, .dmg_per = 10, .dtype = .physical, .range = 1200, .radius = 1200, .windup = 0.24, .recover = 0.1 },
        .{ .name = "火力全开", .desc = "获得额外射程与攻击力，持续6秒内普攻变为可穿透多名敌人的长程弩箭。", .kind = .special, .style = .ult_burst, .cd = 90, .mana = 100, .range = 1100, .buff_dur = K.spray_dur },
    },
};

fn setPoisonMark(g: *c.Game, src: c.Entity, target: c.Entity, stacks: u8) void {
    const bf = c.buf(g, target) orelse return;
    var changed = false;
    for (&bf.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value >= 0.5 and x.value <= 6.5) {
        x.* = .{};
        changed = true;
    };
    if (changed) bf.settle();
    if (stacks > 0) c.addBuff(g, target, .{ .kind = .stats, .value = @floatFromInt(stacks), .time = K.poison_dur, .dur = K.poison_dur, .src = src });
}
fn addPoisonStack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    if (g.aliveUnit(target) == null) return;
    const d = c.dyn(h);
    var idx: usize = 0;
    var best: f32 = c.std.math.floatMax(f32);
    for (0..4) |i| {
        if (d.ent[i].eql(target) and d.u[i] > 0) {
            d.u[i] = @min(@as(u8, 6), d.u[i] + 1);
            d.f[i] = K.poison_dur;
            return setPoisonMark(g, e, target, d.u[i]);
        }
        const score: f32 = if (d.u[i] == 0 or d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) -100.0 + @as(f32, @floatFromInt(i)) else d.f[i];
        if (score < best) {
            best = score;
            idx = i;
        }
    }
    if (!d.ent[idx].isNone() and !d.ent[idx].eql(target) and g.aliveUnit(d.ent[idx]) != null) setPoisonMark(g, e, d.ent[idx], 0);
    d.ent[idx] = target;
    d.u[idx] = 1;
    d.f[idx] = K.poison_dur;
    setPoisonMark(g, e, target, 1);
}
fn poisonStacksOf(h: *const c.comp.Hero, target: c.Entity) u8 {
    const d = c.dynConst(h);
    for (0..4) |i| if (d.ent[i].eql(target) and d.f[i] > 0) return d.u[i];
    return 0;
}
fn bonusAdOf(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn enterAsBuff(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.u[4] = 0;
    d.f[5] = 0;
    d.f[10] = 0;
    if (d.u[5] > 0) {
        d.f[6] = 4.0;
        d.u[6] = d.u[5];
        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 160, .a = &def.abilities[0], .src = e, .variant = 2 } });
    }
}
fn tickPoison(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const per_stack_per_sec = @as(f32, @floatFromInt(1 + @min(@as(u8, 4), (h.level -| 1) / 4))) + 0.03 * c.st(g, e).?.ap;
    var has_any = false;
    for (0..4) |i| {
        if (d.u[i] == 0 or d.f[i] <= 0) continue;
        const dead = g.aliveUnit(d.ent[i]) == null;
        if (dead or c.tickWindow(&d.f[i])) {
            if (!dead) setPoisonMark(g, e, d.ent[i], 0);
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            continue;
        }
        has_any = true;
    }
    if (!has_any) {
        d.f[4] = 0;
        return;
    }
    d.f[4] += c.dt;
    if (d.f[4] < K.poison_tick) return;
    d.f[4] -= K.poison_tick;
    for (0..4) |i| {
        if (d.u[i] == 0 or d.f[i] <= 0) continue;
        const target = d.ent[i];
        if (g.aliveUnit(target) == null or c.kits.realmIsolated(g, e, target)) continue;
        const dmg = per_stack_per_sec * @as(f32, @floatFromInt(d.u[i])) * K.poison_tick;
        if (dmg > 0) g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .zone_magic });
    }
}
fn tickAmbush(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    if (d.u[4] == 1 and c.tickWindow(&d.f[5])) {
        d.u[4] = 2;
        d.f[5] = 9.0 + @as(f32, @floatFromInt(c.std.math.clamp(d.u[5], 1, 5)));
        u.stealth = .camouflage;
        u.reveal = 0;
        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 140, .a = &def.abilities[0], .src = e, .variant = 1 } });
    } else if (d.u[4] == 2) {
        if (u.stealth != .camouflage) {
            enterAsBuff(g, e, d);
        } else if (c.tickWindow(&d.f[5])) {
            u.stealth = .none;
            enterAsBuff(g, e, d);
        } else d.f[10] = if (!c.nearestHero(g, e, c.posOf(g, e), 600.0).isNone()) 0.30 else 0.10;
    }
    if (c.tickWindow(&d.f[6])) d.u[6] = 0;
}
fn tickCask(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    const slow_amt: f32 = 0.25 + 0.05 * @as(f32, @floatFromInt(c.std.math.clamp(d.u[7], 1, 5)));
    if (c.tickWindow(&d.f[11])) {
        d.f[7..9].* = .{ K.cask_dur, 1.0 };
        g.fields.clearSlot(g, e, 1);
        _ = c.spawnZone(g, e, d.pt[0], K.cask_r, K.cask_dur, .{ .tick_interval = 1.0, .dtype = .magic, .slot = 1 });
        for (c.effect.queryCircle(g, e, team, d.pt[0], K.cask_r, .{}).slice()) |dst| {
            addPoisonStack(g, e, h, dst);
            _ = c.applyCc(g, e, dst, .slow, 0.5, slow_amt);
        }
        g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = K.cask_r, .a = &def.abilities[1], .src = e } });
    }
    if (d.f[7] <= 0) return;
    d.f[7] -= c.dt;
    const targets = c.effect.queryCircle(g, e, team, d.pt[0], K.cask_r, .{});
    for (targets.slice()) |dst| _ = c.applyCc(g, e, dst, .slow, 0.35, slow_amt);
    d.f[8] -= c.dt;
    if (d.f[8] <= 0) {
        d.f[8] += 1.0;
        for (targets.slice()) |dst| addPoisonStack(g, e, h, dst);
    }
    if (d.f[7] <= 0) {
        d.f[7..9].* = .{ 0, 0 };
        d.u[7] = 0;
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    tickPoison(g, e, h);
    tickAmbush(g, e, h);
    tickCask(g, e, h);
    c.tickDown(&c.dyn(h).f[9], c.dt);
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[4] == 2 and d.f[10] > 0) s.ms *= (1.0 + d.f[10]);
    if (d.f[6] > 0 and d.u[6] > 0) s.as_pct += 0.35 + 0.05 * @as(f32, @floatFromInt(c.std.math.clamp(d.u[6], 1, 5)));
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[9] > 0) K.spray_extra else 0.0;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 2) 50.0 + 10.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5))) else def.abilities[slot].mana;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if ((slot == 1 or slot == 2) and d.u[4] == 2) {
        if (c.unit(g, e)) |u| u.stealth = .none;
        enterAsBuff(g, e, d);
    }
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (c.dyn(h).f[9] <= 0) return .{};
    const my_pos = c.posOf(g, e);
    const dir = c.dirTo(my_pos, c.posOf(g, target));
    const st = c.st(g, e).?;
    const crit_roll = st.crit > 0 and g.prng.random().float(f32) < st.crit;
    const ra = &def.abilities[3];
    var hits: [12]c.Entity = @splat(.none);
    hits[0] = target;
    _ = g.w.spawnWith(.{ .pos = c.comp.Position{ .p = my_pos, .prev = my_pos, .face = dir.angle() }, .proj = c.comp.Projectile{ .src = e, .team = c.teamOf(g, e), .speed = 2200.0, .dmg = if (crit_roll) st.ad * (1.75 + st.crit_dmg) else st.ad, .dtype = .physical, .flags = .{ .basic = true, .crit = crit_roll }, .mode = .linear, .dir = dir, .left = 1100.0, .max_range = 1100.0, .width = 60.0, .pierce = true, .hits = hits, .nhits = 1, .ability = ra, .vfx_slot = 3, .hit_style = .ult_burst, .color = c.style.vfx_pal.venom, .size = 26, .origin_src = e, .start_p = my_pos } });
    g.emit(.{ .area = .{ .p = my_pos, .dir = dir.angle(), .radius = 120, .a = ra, .src = e, .variant = 1 } });
    return .{ .hit_style = .ult_burst, .vfx_slot = 3 };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.proc and !tu.kind.structure() and flags.basic) addPoisonStack(g, src, h, dst);
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    if (c.hero(g, killer)) |h| h.cd[0] = 0;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    switch (ctx.spell.origin_slot) {
        0 => {
            d.u[4] = 1;
            d.f[5] = 1.0;
            d.u[5] = c.std.math.clamp(ctx.spell.rank, 1, 5);
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 160, .a = a, .src = e, .variant = 0 } });
        },
        1 => {
            const center = g.nav.snap(pos.add(c.dirTo(pos, ctx.cursor).mul(@min(ctx.cursor.sub(pos).len(), a.range))));
            const actual_dist = pos.dist(center);
            const flight_t = c.std.math.clamp(actual_dist / 1400.0, 0.24, 0.56);
            d.pt[0] = center;
            d.f[11] = flight_t;
            d.f[7..9].* = .{ 0, 0 };
            d.u[7] = c.std.math.clamp(ctx.spell.rank, 1, 5);
            g.fx(center, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = a.radius, .team = team, .color = c.style.vfx_pal.venom });
            _ = c.spawnLinear(g, e, center, a, 0, .{ .start = pos, .dir = c.dirTo(pos, center), .speed = @max(1.0, actual_dist / flight_t), .range = @max(1.0, actual_dist), .width = 50, .dtype = .magic, .color = c.style.vfx_pal.venom, .size = 42, .reflectable = false, .arc_h = 3.1, .no_collide = true, .vfx_slot = 1 });
        },
        2 => {
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const base_dmg: f32 = 20.0 + 10.0 * @as(f32, @floatFromInt(r_idx));
            const per_stack_phys: f32 = 15.0 + 5.0 * @as(f32, @floatFromInt(r_idx)) + 0.35 * bonusAdOf(ctx.h, ctx.stats);
            const per_stack_magic: f32 = 0.30 * ctx.stats.ap;
            g.fields.clearSlot(g, e, 2);
            g.emit(.{ .area = .{ .p = pos, .dir = ctx.cursor.sub(pos).angle(), .radius = 120, .a = a, .src = e, .variant = 0 } });
            for (0..4) |i| {
                const stacks = d.u[i];
                if (stacks == 0 or d.f[i] <= 0) continue;
                const dst = d.ent[i];
                if (!g.targetable(dst, team) or c.kits.realmIsolated(g, e, dst)) continue;
                const tu = c.unit(g, dst) orelse continue;
                if (tu.kind.structure()) continue;
                const tp = c.posOf(g, dst);
                if (tp.dist(pos) > a.range + tu.radius) continue;
                const sf: f32 = @floatFromInt(stacks);
                g.hit(.{ .src = e, .dst = dst, .amount = base_dmg + sf * per_stack_phys, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                if (per_stack_magic > 0) g.hit(.{ .src = e, .dst = dst, .amount = sf * per_stack_magic, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = a.style });
                if (g.fields.spawnTether(e, dst, team, pos, 0, 0.20, 0, .physical)) |tidx| {
                    g.fields.list[tidx].slot = 2;
                    g.fields.list[tidx].resolve_pull = false;
                    g.fields.list[tidx].follow_owner = true;
                }
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 140, .a = a, .src = e, .variant = 1 } });
            }
        },
        3 => {
            c.addBuff(g, e, .{ .kind = .stats, .stats = .{ .ad = ([3]f32{ 30.0, 45.0, 60.0 })[c.rankIdx(ctx.spell.rank, 3)] }, .time = K.spray_dur });
            d.f[9] = K.spray_dur;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 160, .a = a, .src = e, .variant = 0 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => ctx.dist < 1100 and ctx.dist > ctx.st.range and c.dynConst(ctx.h).u[4] == 0 and ctx.cast(ctx.p),
        1 => ctx.dist <= ctx.a.range * 0.92 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.2))),
        2 => blk: {
            const foe = c.nearestEnemy(ctx.g, ctx.e, ctx.p, ctx.a.range);
            break :blk !foe.isNone() and poisonStacksOf(ctx.h, foe) >= 4 and ctx.cast(ctx.p);
        },
        3 => ctx.dist <= ctx.st.range + K.spray_extra * 0.85 and ctx.cast(ctx.tp),
        else => false,
    };
}

const t = c.std.testing;
fn hasField(r: *const c.Rig, kind: c.field.Kind, slot: u8) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.owner.eql(r.me) and f.slot == slot and f.left > 0 and (kind != .tether or !f.resolve_pull)) return true;
    return false;
}
fn hasProj(r: *const c.Rig, slot: u8, arc: bool, pierce: bool) bool {
    var pq = r.g.w.query(&.{.proj});
    return while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (p.src.eql(r.me) and p.vfx_slot == slot and (!arc or p.arc_h > 0) and (!pierce or p.pierce)) break true;
    } else false;
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "twitch kit" {
    if (!@hasField(c.data.HeroKind, "twitch")) return;
    var r = try c.Rig.init(@field(c.data.HeroKind, "twitch"));
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6700, 7000);
    const hp0 = r.foeHp(r.foe);
    const ms0 = c.st(r.g, r.me).?.ms;
    const as0 = c.st(r.g, r.me).?.as_pct;
    go(&r, 0, .{ .x = 6400, .y = 7000 }, 1.1);
    try t.expect(c.unit(r.g, r.me).?.stealth == .camouflage and c.st(r.g, r.me).?.ms > ms0);
    r.attack(r.foe);
    r.run(0.7);
    try t.expect(c.unit(r.g, r.me).?.stealth == .none and c.st(r.g, r.me).?.as_pct > as0 and r.foeHp(r.foe) < hp0 and poisonStacksOf(c.hero(r.g, r.me).?, r.foe) >= 1 and r.hasBuff(r.foe, .stats));
    r.stop();
    go(&r, 1, .{ .x = 6700, .y = 7000 }, 0.30);
    var fq = r.g.w.query(&.{.fx});
    try t.expect(hasProj(&r, 1, true, false) and while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.cask_r) break true;
    } else false);
    r.run(1.0);
    try t.expect(r.hasBuff(r.foe, .slow) and hasField(&r, .ground_zone, 1));
    const hp_before_e = r.foeHp(r.foe);
    go(&r, 2, .{ .x = 6700, .y = 7000 }, 0.30);
    try t.expect(hasField(&r, .tether, 2));
    r.run(0.25);
    try t.expect(r.foeHp(r.foe) < hp_before_e);
    const ad_r = c.st(r.g, r.me).?.ad;
    r.cast(3, .{ .x = 6700, .y = 7000 });
    r.tick();
    try t.expect(extraRange(c.hero(r.g, r.me).?) == 300.0 and c.st(r.g, r.me).?.ad > ad_r);
    const behind = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 7100, .y = 7000 }, .prev = .{ .x = 7100, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 800, .max = 800 }, .stats = c.data.Stats{ .hp = 800 } });
    r.attack(r.foe);
    r.run(0.32);
    try t.expect(hasProj(&r, 3, false, true));
    r.run(0.45);
    if (c.hp(r.g, behind)) |bhp| try t.expect(bhp.hp < 800.0);
}

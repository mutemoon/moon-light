const c = @import("common.zig");

const K = .{ .q_dur = @as(f32, 10.0), .q_rng = @as(f32, 25.0), .w_rng = @as(f32, 700.0), .w_dur = @as(f32, 5.0), .w_slow = @as(f32, 0.35), .w_crip = @as(f32, 0.75), .e_rng = @as(f32, 650.0), .e_r = @as(f32, 400.0), .e_dur = @as(f32, 5.0), .r_dur = @as(f32, 15.0), .r_base_r = @as(f32, 65.0), .r_aura_r = @as(f32, 350.0), .r_iv = @as(f32, 0.5), .r_cap = @as(f32, 240.0) };
pub const def: c.data.HeroDef = .{
    .name = "内瑟斯",
    .title = "沙漠死神",
    .role = "战士",
    .lore = "恕瑞玛的飞升者学者，汲取灵魂之力随时间不断壮大，化作死神终结战局。",
    .passive = .{ "噬魂者", "普攻附带基于等级的12/18/24%生命偷取" },
    .base = .{ .hp = 630, .mp = 326, .hp_regen = 1.8, .mp_regen = 1.5, .ad = 67, .armor = 34, .mr = 32, .attack_speed = 0.638, .ms = 350, .range = 150 },
    .per = .{ .hp = 104, .mp = 62, .hp_regen = 0.18, .mp_regen = 0.1, .ad = 3.5, .armor = 4.7, .mr = 2.05, .as_pct = 0.0348 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_shield, .trinity_force, .steelcaps, .heartsteel, .spirit_visage, .thornmail, .jaksho },
    .abilities = .{
        .{ .name = "汲魂", .desc = "强化下次普攻造成40-120(+Q层数)额外物理伤害，击杀目标永久叠加3层(英雄/大型单位12层)", .kind = .special, .style = .arc_slash, .cd = 7.5, .cd_per = 1.0, .mana = 20, .dmg = 40, .dmg_per = 20, .dtype = .physical, .range = 0 },
        .{ .name = "枯萎", .desc = "使目标敌人在5秒内移速衰减35%并渐增至47-95%，同时攻速降低衰减幅度的75%", .kind = .special, .style = .ult_control, .cd = 15, .cd_per = 1, .mana = 80, .dtype = .magic, .range = 700, .windup = 0.2, .recover = 0.1 },
        .{ .name = "灵魂烈火", .desc = "在目标区域点燃烈火造成50-170(+0.6AP)初始魔伤及5秒持续伤害，并削减区域内敌人30-50%护甲", .kind = .special, .style = .zone_magic, .cd = 12, .mana = 60, .dmg = 50, .dmg_per = 30, .ap = 0.6, .dtype = .magic, .range = 650, .radius = 400, .windup = 0.25, .recover = 0.15 },
        .{ .name = "死神降临", .desc = "化身死神持续15秒，获得300-600生命、40-70双抗、30-40%体型，每秒灼烧周围敌人并使汲魂冷却减半", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 20, .mana = 100, .dtype = .magic, .range = 0, .radius = 350, .windup = 0.2, .recover = 0.1 },
    },
};

fn rf(r: u8) f32 {
    return @floatFromInt(@max(1, r) - 1);
}
fn rActive(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[4] > 0;
}
fn qCooldown(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base = def.abilities[0].cooldown(@max(1, h.rank[0]), st);
    return if (rActive(h)) base * 0.5 else base;
}
fn pickWitherTarget(g: *c.Game, e: c.Entity, cursor: c.Vec2) c.Entity {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    var best = [2]c.Entity{ .none, .none };
    var dist = [2]f32{ c.std.math.floatMax(f32), c.std.math.floatMax(f32) };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > K.w_rng) continue;
        const idx: usize = @intFromBool(u.kind != .hero);
        const cd = tp.dist(cursor);
        if (cd < dist[idx]) {
            dist[idx] = cd;
            best[idx] = r.e;
        }
    }
    return if (!best[0].isNone()) best[0] else best[1];
}
fn upsertDebuff(b: *c.comp.Buffs, src: c.Entity, kind: c.comp.BuffKind, tag_or_val: f32, st_mod: c.data.Stats, dur: f32) void {
    for (&b.list) |*x| if (x.kind == kind and x.src.eql(src) and (kind != .stats or x.value == tag_or_val)) {
        if (kind == .stats) x.stats = st_mod else x.value = tag_or_val;
        x.time = dur;
        return;
    };
    b.add(.{ .kind = kind, .value = tag_or_val, .time = dur, .stats = st_mod, .src = src });
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.lifesteal += if (h.level >= 13) 0.24 else if (h.level >= 7) 0.18 else 0.12;
    if (rActive(h)) {
        const r_off = rf(c.dynConst(h).u[5]);
        s.hp += 300.0 + 150.0 * r_off;
        const res = 40.0 + 15.0 * r_off;
        s.armor += res;
        s.mr += res;
    }
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return (if (c.dynConst(h).u[0] == 1) K.q_rng else @as(f32, 0)) + (if (rActive(h)) @as(f32, 50.0) else 0);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 2) 60.0 + 10.0 * rf(h.rank[2]) else def.abilities[slot].mana;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot == 0) return c.dynConst(h).u[0] == 0;
    if (slot == 1) return !pickWitherTarget(g, e, cursor orelse c.posOf(g, e)).isNone();
    return true;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[0] == 1;
}
pub fn modifyBasicAttack(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    return if (d.u[0] != 1) .{} else .{ .bonus = 40.0 + 20.0 * rf(d.u[1]) + @as(f32, @floatFromInt(d.perm_u)), .hit_style = .arc_slash, .instant = true, .vfx_slot = 0 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.u[0] != 1) return;
    d.u[0] = 0;
    d.f[0] = 0;
    d.ent[0] = target;
    d.f[1] = g.time;
    d.u[2] = 0;
    const cd = qCooldown(h, c.statsOf(g, e));
    h.cd[0] = cd;
    h.cd_max[0] = cd;
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    c.dyn(h).u[2] = @intFromBool(flags.basic and !flags.proc and dst.eql(c.dynConst(h).ent[0]));
}
pub fn onKill(g: *c.Game, _: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    const d = c.dyn(kh);
    if (d.u[2] == 1 and victim.eql(d.ent[0]) and @abs(g.time - d.f[1]) <= c.dt * 0.5) {
        d.perm_u +|= switch (victim_kind) {
            .hero, .siege, .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => @as(u16, 12),
            else => 3,
        };
        d.ent[0] = .none;
        d.u[2] = 0;
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    switch (ctx.spell.origin_slot) {
        0 => {
            d.u[0..2].* = .{ 1, ctx.spell.rank };
            d.f[0] = K.q_dur;
            h.cd[0] = 0;
            if (c.atk(g, e)) |at| at.cd = 0;
        },
        1 => {
            const tgt = pickWitherTarget(g, e, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 85.0, .a = ctx.spell.def, .src = e } });
            if (c.applyCc(g, e, tgt, .slow, K.w_dur, K.w_slow)) {
                d.ent[1] = tgt;
                d.f[2] = K.w_dur;
                d.u[3] = ctx.spell.rank;
                if (c.buf(g, tgt)) |tb| upsertDebuff(tb, e, .stats, 1.0, .{ .as_pct = -(K.w_slow * K.w_crip) }, 0.2);
            }
        },
        2 => {
            const to = ctx.cursor.sub(pos);
            const center = pos.add(to.norm().mul(@min(to.len(), K.e_rng)));
            const r_off: f32 = @floatFromInt(ctx.spell.rank - 1);
            _ = c.circleHit(g, e, center, K.e_r, ctx.spell.def, 50.0 + 30.0 * r_off + 0.60 * ctx.stats.ap, .{}, .{});
            g.emit(.{ .area = .{ .p = center, .dir = to.angle(), .radius = K.e_r, .a = ctx.spell.def, .src = e } });
            g.fields.clearSlot(g, e, 2);
            _ = c.spawnZone(g, e, center, K.e_r, K.e_dur, .{ .slot = 2 });
            d.pt[0] = center;
            d.f[3] = K.e_dur;
            d.f[6..8].* = .{ 0, 10.0 + 6.0 * r_off + 0.12 * ctx.stats.ap };
            d.u[4] = ctx.spell.rank;
        },
        3 => {
            const r_off: f32 = @floatFromInt(ctx.spell.rank - 1);
            d.f[4..6].* = .{ K.r_dur, 0 };
            d.u[5] = ctx.spell.rank;
            if (h.cd[0] > 0) h.cd[0] *= 0.5;
            const aura_r = K.r_aura_r * (1.0 + 0.05 * r_off);
            if (c.unit(g, e)) |u| u.radius = K.r_base_r * (1.30 + 0.05 * r_off);
            g.fields.clearSlot(g, e, 3);
            _ = c.spawnZone(g, e, pos, aura_r, K.r_dur, .{ .slot = 3, .follow_owner = true });
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = aura_r, .a = ctx.spell.def, .src = e } });
            if (c.buf(g, e)) |b| {
                const s = c.combat.heroStats(h, b);
                if (c.st(g, e)) |st| st.* = s;
                if (c.hp(g, e)) |hp| {
                    if (s.hp > hp.max) hp.hp += s.hp - hp.max;
                    hp.max = s.hp;
                }
            }
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (h.cast.slot == 2 and h.cast.t > def.abilities[2].windup - 1.5 * c.dt) {
        const pos = c.posOf(g, e);
        const to = h.cast.at.sub(pos);
        g.fx(pos.add(to.norm().mul(@min(to.len(), K.e_rng))), .{ .kind = .telegraph_ring, .dur = def.abilities[2].windup, .radius = K.e_r, .team = c.teamOf(g, e), .color = c.style.vfx_pal.violet });
    }
    if (d.u[0] == 1 and c.tickWindow(&d.f[0])) {
        d.u[0] = 0;
        const cd = qCooldown(h, c.statsOf(g, e));
        h.cd[0] = cd;
        h.cd_max[0] = cd;
    }
    if (d.f[2] > 0) {
        const tgt = d.ent[1];
        if (g.aliveUnit(tgt) == null or c.tickWindow(&d.f[2])) {
            d.f[2] = 0;
            d.ent[1] = .none;
        } else if (c.buf(g, tgt)) |tb| {
            const prog = c.std.math.clamp((K.w_dur - d.f[2]) / K.w_dur, 0.0, 1.0);
            const cur_slow = K.w_slow + (0.47 + 0.12 * rf(d.u[3]) - K.w_slow) * prog;
            upsertDebuff(tb, e, .slow, cur_slow, .{}, @max(0.15, d.f[2]));
            upsertDebuff(tb, e, .stats, 1.0, .{ .as_pct = -(cur_slow * K.w_crip) }, 0.15);
        }
    }
    if (d.f[3] > 0) {
        if (c.tickWindow(&d.f[3])) {
            d.f[6..8].* = .{ 0, 0 };
        } else {
            d.f[6] += c.dt;
            const do_tick = d.f[6] >= 1.0;
            if (do_tick) d.f[6] -= 1.0;
            const shred_frac = 0.30 + 0.05 * rf(d.u[4]);
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), d.pt[0], K.e_r, .{}).slice()) |dst| {
                if (do_tick and d.f[7] > 0) g.hit(.{ .src = e, .dst = dst, .amount = d.f[7], .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                const tb = c.buf(g, dst) orelse continue;
                const tst = c.st(g, dst) orelse continue;
                var cur_shred: f32 = 0;
                for (tb.list) |x| if (x.kind == .stats and x.src.eql(e) and x.value == 2.0) {
                    cur_shred = x.stats.armor;
                    break;
                };
                upsertDebuff(tb, e, .stats, 2.0, .{ .armor = -(@max(0.0, tst.armor - cur_shred) * shred_frac) }, 0.15);
            }
        }
    }
    if (d.f[4] > 0) {
        d.f[4] -= c.dt;
        d.f[5] += c.dt;
        const r_off = rf(d.u[5]);
        if (d.f[5] >= K.r_iv) {
            d.f[5] -= K.r_iv;
            const pct_per_sec = 0.03 + 0.01 * r_off + c.statsOf(g, e).ap * 0.0001;
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), c.posOf(g, e), K.r_aura_r * (1.0 + 0.05 * r_off), .{}).slice()) |dst| if (c.hp(g, dst)) |thp| g.hit(.{ .src = e, .dst = dst, .amount = @min(K.r_cap, thp.max * pct_per_sec) * K.r_iv, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
        }
        if (d.f[4] <= 0) {
            d.f[4..6].* = .{ 0, 0 };
            g.fields.clearSlot(g, e, 3);
            if (c.unit(g, e)) |u| u.radius = K.r_base_r;
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist < 420 and (my_hp.hp < my_hp.max * 0.85 or ctx.ehp.hp > ctx.ehp.max * 0.35)) ctx.cast(ctx.p) else false,
        1 => if (ctx.dist < K.w_rng) ctx.cast(ctx.tp) else false,
        2 => if (ctx.dist < K.e_rng + 200) ctx.cast(ctx.tp) else false,
        0 => if (ctx.dist < 320 and c.dynConst(ctx.h).u[0] == 0) ctx.cast(ctx.p) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn qStrike(r: *c.Rig, target: c.Entity) void {
    r.fullMp();
    r.tick();
    r.cast(0, r.myPos());
    r.attack(target);
    r.run(0.5);
    r.stop();
}
fn hasZone(r: *c.Rig, slot: u8, follow: bool) bool {
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == slot and (!follow or f.follow_owner) and f.left > 0) return true;
    return false;
}

test "nasus P W E R" {
    var r = try c.Rig.init(.nasus);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6550, 7000);
    r.fullMp();
    const hp = c.hp(r.g, r.me).?;
    const st = c.st(r.g, r.me).?;
    const h = c.hero(r.g, r.me).?;
    hp.hp = hp.max * 0.5;
    const hp0 = hp.hp;
    r.attack(r.foe);
    r.run(1.2);
    r.stop();
    try expect(st.lifesteal >= 0.239 and hp.hp > hp0);
    r.foeAt(6800, 7000);
    const ms0 = c.st(r.g, r.foe).?.ms;
    const as0 = c.st(r.g, r.foe).?.as_pct;
    r.cast(1, .{ .x = 6800, .y = 7000 });
    r.run(0.35);
    const ms1 = c.st(r.g, r.foe).?.ms;
    const as1 = c.st(r.g, r.foe).?.as_pct;
    r.run(3.5);
    try expect(ms1 < ms0 * 0.70 and as1 < as0 - 0.20 and c.st(r.g, r.foe).?.ms < ms1 and c.st(r.g, r.foe).?.as_pct < as1);
    r.foeAt(6750, 7000);
    const armor0 = c.st(r.g, r.foe).?.armor;
    const e_hp0 = r.foeHp(r.foe);
    r.cast(2, .{ .x = 6750, .y = 7000 });
    r.run(0.10);
    const saw_e = r.hasFx(.telegraph_ring);
    r.run(0.40);
    const e_hp1 = r.foeHp(r.foe);
    r.run(2.2);
    try expect(saw_e and e_hp1 < e_hp0 and c.st(r.g, r.foe).?.armor < armor0 * 0.60 and hasZone(&r, 2, false) and r.foeHp(r.foe) < e_hp1);
    r.foeAt(6650, 7000);
    const hp_max0 = hp.max;
    const r_armor0 = st.armor;
    const mr0 = st.mr;
    const r_hp0 = r.foeHp(r.foe);
    r.fullMp();
    r.cast(3, r.myPos());
    r.run(1.0);
    try expect(hp.max > hp_max0 + 500 and st.armor > r_armor0 + 60 and st.mr > mr0 + 60 and c.unit(r.g, r.me).?.radius > K.r_base_r * 1.25 and r.foeHp(r.foe) < r_hp0 and hasZone(&r, 3, true));
    qStrike(&r, r.foe);
    try expect(h.cd[0] > 0 and h.cd[0] <= 2.0);
    r.run(14.0);
    r.foeAt(6550, 7000);
    const minion = r.g.spawnMinion(.melee, 1, 1, .{ .x = 6550, .y = 7000 }, false);
    c.hp(r.g, minion).?.hp = 40;
    h.cd[0] = 0;
    qStrike(&r, minion);
    try c.std.testing.expectEqual(@as(u16, 3), c.dynConst(h).perm_u);
    c.hp(r.g, r.foe).?.hp = 60;
    h.cd[0] = 0;
    qStrike(&r, r.foe);
    try c.std.testing.expectEqual(@as(u16, 15), c.dynConst(h).perm_u);
}

//! 约里克 (Yorick) — 牧魂人：掘墓唤鬼、黑暗围墙、迷雾小姐推进的近战战士。
const std = @import("std");
const c = @import("common.zig");

const dyn = c.dyn;
const dynConst = c.dynConst;

// DynState slot layout:
// f[0]: Q empowered basic-attack window (s)
// f[1]: W telegraph delay timer (s)
// f[2]: W active wall timer (s)
// f[3]: E mist glob flight timer (s)
// f[4]: E haste buff visual timer (s)
// f[5]: R summon vortex delay timer (s)
// f[6], f[7]: W target center (x, y)
// f[8], f[9]: E target landing point (x, y)
// f[10], f[11]: R summon spawn point (x, y)
// u[0]: stored grave count (0..4)
// u[1]: primed Q rank (1..5)
// u[2]: W pending telegraph active (0/1)
// u[3]: W wall active for expiry burst (0/1)
// u[4]: E projectile in flight rank (0 = none, 1..5 = rank)
// u[5]: R vortex pending rank (0 = none, 1..3 = rank)
// u[6]: Q2 Awakening armed flag (0/1)
// pt[0..4]: grave positions

const max_graves: u8 = 4;
const max_ghouls: u8 = 4;
const ghoul_tag: u8 = 1;
const maiden_tag: u8 = 2;
const grave_field_dur: f32 = 180.0;
const q_buff_dur: f32 = 5.0;
const w_delay: f32 = 0.65;
const w_dur: f32 = 4.0;
const w_ring_radius: f32 = 175;
const w_wall_radius: f32 = 48;
const e_aoe_radius: f32 = 175;
const e_speed: f32 = 1600.0;
const e_flight_min: f32 = 0.28;
const e_flight_max: f32 = 0.42;
const e_slow_dur: f32 = 2.0;
const e_slow_amt: f32 = 0.30;
const e_mark_dur: f32 = 4.0;
const e_haste_amt: f32 = 0.20;
const shred_tag_e: f32 = 20.0;
const r_delay: f32 = 0.45;
const r_aoe_radius: f32 = 240;

pub const def: c.data.HeroDef = .{
    .name = "约里克",
    .title = "牧魂人",
    .role = "近战 · 战士",
    .lore = "黑雾缠身，铁锹引渡；亡魂随他同行，直至暗影岛重归宁静。",
    .passive = .{ "灵魂牧人", "击杀敌人创造坟墓（上限 4 个）；最多同时驱使 4 个迷雾行者" },
    .base = .{ .hp = 650, .mp = 300, .hp_regen = 1.6, .mp_regen = 1.5, .ad = 65, .armor = 39, .mr = 32, .attack_speed = 0.65, .ms = 340, .range = 175 },
    .per = .{ .hp = 114, .mp = 60, .hp_regen = 0.16, .mp_regen = 0.15, .ad = 5.0, .armor = 5.2, .mr = 2.05, .as_pct = 0.02 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .abilities = .{
        .{
            .style = .arc_slash,
            .windup = 0,
            .recover = 0,
            .name = "终死",
            .desc = "重置普攻，下次攻击附 30-110 (+50% AD) 伤并回复 10-78 (+6-10% 已损生命)；再次施放从坟墓唤醒迷雾行者",
            .kind = .special,
            .cd = 6,
            .cd_per = 0.5,
            .mana = 20,
            .dmg = 30,
            .dmg_per = 20,
            .ad = 0.50,
            .range = 175,
            .radius = 175,
        },
        .{
            .style = .wall_field,
            .windup = 0.22,
            .recover = 0.10,
            .name = "黑暗阵列",
            .desc = "经短暂预警后在目标位置升起持续 4 秒的环形围墙地形，击退边缘敌人并将圈内敌人困于其中",
            .kind = .special,
            .cd = 20,
            .cd_per = 2,
            .mana = 70,
            .range = 600,
            .radius = 175,
        },
        .{
            .style = .zone_magic,
            .windup = 0.22,
            .recover = 0.08,
            .speed = 1600,
            .name = "哀伤之雾",
            .desc = "抛掷黑雾造成 6-8% 最大生命 (+3% AP) 魔伤、减速 30% 并标记目标削减 13-25% 护甲，自身获得移速加成",
            .kind = .special,
            .cd = 12,
            .cd_per = 1,
            .mana = 50,
            .ap = 0.03,
            .dtype = .magic,
            .range = 700,
            .radius = 175,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = 2.0,
        },
        .{
            .style = .summon_cast,
            .windup = 0.25,
            .recover = 0.10,
            .name = "群岛悲歌",
            .desc = "汇聚黑雾漩涡召唤迷雾小姐（持续直到死亡）并唤出 2/3/4 个迷雾行者协同作战",
            .kind = .special,
            .cd = 160,
            .cd_per = 30,
            .mana = 100,
            .range = 600,
            .radius = 240,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .black_cleaver, .steraks_gage, .deaths_dance, .spirit_visage },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const a = &c.data.hero(h.kind).abilities[slot];
    if (slot == 2) {
        const r: f32 = @floatFromInt(@max(1, h.rank[2]) - 1);
        return 50.0 + 5.0 * r;
    }
    return a.mana;
}

fn syncGraveFields(g: *c.Game, e: c.Entity, team: u8, h: *const c.comp.Hero) void {
    g.fields.clearSlot(g, e, 0);
    const d = dynConst(h);
    const n: usize = @min(d.u[0], max_graves);
    for (0..n) |i| {
        if (g.fields.spawnGroundZone(e, team, d.pt[i], 30.0, grave_field_dur, 0, 0, .magic)) |idx| {
            g.fields.list[idx].slot = 0;
        }
    }
}

fn pushGrave(g: *c.Game, e: c.Entity, team: u8, h: *c.comp.Hero, p: c.Vec2) void {
    const d = dyn(h);
    if (d.u[0] < max_graves) {
        d.pt[d.u[0]] = p;
        d.u[0] += 1;
    } else {
        for (0..max_graves - 1) |i| d.pt[i] = d.pt[i + 1];
        d.pt[max_graves - 1] = p;
    }
    syncGraveFields(g, e, team, h);
}

fn popGrave(h: *c.comp.Hero) ?c.Vec2 {
    const d = dyn(h);
    if (d.u[0] == 0) return null;
    d.u[0] -= 1;
    return d.pt[d.u[0]];
}

fn spawnMistWalker(g: *c.Game, owner: c.Entity, h: *const c.comp.Hero, team: u8, st: c.data.Stats, p: c.Vec2) void {
    const lv: f32 = @floatFromInt(h.level);
    _ = c.summon.spawn(g, .{
        .owner = owner,
        .team = team,
        .kind = .pet,
        .p = p,
        .hp = 110.0 + 15.0 * lv + 0.20 * st.hp,
        .ad = 18.0 + 6.0 * lv + 0.25 * st.ad,
        .armor = 20.0 + lv,
        .mr = 20.0 + lv,
        .ms = 380,
        .range = 130,
        .attack_speed = 1.0,
        .radius = 30,
        .ttl = 60.0,
        .leash = 1100,
        .tag = ghoul_tag,
        .attack_hit_style = .arc_slash,
    });
    c.summon.killOldest(g, owner, ghoul_tag, max_ghouls);
}

fn awakenGraves(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, st: c.data.Stats) bool {
    const d = dyn(h);
    if (d.u[0] == 0) return false;
    var raised = false;
    while (c.summon.countOwned(g, e, ghoul_tag) < max_ghouls) {
        const gp = popGrave(h) orelse break;
        spawnMistWalker(g, e, h, team, st, gp);
        g.emit(.{ .area = .{ .p = gp, .dir = 0, .radius = 85, .a = &def.abilities[0], .src = e, .variant = 1 } });
        raised = true;
    }
    if (raised) {
        d.u[6] = 0;
        syncGraveFields(g, e, team, h);
    }
    return raised;
}

fn applyEShred(g: *c.Game, src: c.Entity, dst: c.Entity, rank: u8) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const dst_st = g.w.get(dst, .stats) orelse return;
    const pct = 0.13 + 0.03 * @as(f32, @floatFromInt(@max(1, rank) - 1));

    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == shred_tag_e) {
            const base_armor = @max(0.0, dst_st.armor - x.stats.armor);
            const delta = -(base_armor * pct);
            x.time = e_mark_dur;
            x.stats.armor = delta;
            dst_st.armor = @max(0.0, base_armor + delta);
            return;
        }
    }
    const delta = -(dst_st.armor * pct);
    b.add(.{
        .kind = .stats,
        .value = shred_tag_e,
        .time = e_mark_dur,
        .stats = .{ .armor = delta },
        .src = src,
    });
    dst_st.armor = @max(0.0, dst_st.armor + delta);
}

fn directSummons(g: *c.Game, owner: c.Entity, target: c.Entity) void {
    if (target.isNone()) return;
    var q = g.w.query(&.{ .summon, .unit, .order });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner)) continue;
        if (s.tag == ghoul_tag or s.tag == maiden_tag) {
            r.get(.order).* = .{ .kind = .attack, .target = target };
        }
    }
}

fn deployWWall(g: *c.Game, e: c.Entity, center: c.Vec2) void {
    const team = c.teamOf(g, e);
    g.fields.clearSlot(g, e, 1);

    const near = c.effect.queryCircle(g, e, team, center, 240, .{});
    for (near.slice()) |dst| {
        const dp = c.posOf(g, dst);
        const dist_c = dp.dist(center);
        if (dist_c >= 110) {
            const push_amt: f32 = if (dist_c < w_ring_radius) -45.0 else 90.0;
            c.effect.displaceUnit(g, dst, center, push_amt);
        }
        if (dist_c < w_ring_radius) {
            if (g.fields.spawnArenaCage(e, dst, team, center, w_ring_radius, w_dur)) |idx| {
                g.fields.list[idx].slot = 1;
                g.fields.list[idx].no_vfx = true;
            }
        }
    }

    const ring_posts: usize = 6;
    for (0..ring_posts) |i| {
        const ang = @as(f32, @floatFromInt(i)) * (2.0 * std.math.pi / @as(f32, @floatFromInt(ring_posts)));
        const post_p = center.add(c.Vec2.fromAngle(ang).mul(200));
        if (g.fields.spawnTerrainWall(g, e, team, post_p, w_wall_radius, w_dur)) |idx| {
            g.fields.list[idx].slot = 1;
            g.fields.list[idx].no_vfx = true;
        }
    }

    if (g.fields.spawnGroundZone(e, team, center, w_ring_radius, w_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].slot = 1;
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = w_ring_radius, .a = &def.abilities[1], .src = e, .variant = 0 } });
}

fn detonateE(g: *c.Game, e: c.Entity, h: *c.comp.Hero, hit_p: c.Vec2, rank: u8) void {
    const team = c.teamOf(g, e);
    const st = if (g.w.get(e, .stats)) |sp| sp.* else c.data.Stats{};
    const pct = 0.06 + 0.005 * @as(f32, @floatFromInt(@max(1, rank) - 1));
    const ap_bonus = 0.03 * st.ap;
    const targets = c.effect.queryCircle(g, e, team, hit_p, e_aoe_radius, .{});

    var focus: c.Entity = .none;
    for (targets.slice()) |dst| {
        const max_hp = if (g.w.get(dst, .health)) |thp| thp.max else 0;
        const dmg = max_hp * pct + ap_bonus;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.effect.applyCc(g, e, dst, .slow, e_slow_dur, e_slow_amt);
        applyEShred(g, e, dst, rank);
        if (focus.isNone() or (g.w.get(dst, .unit) != null and g.w.get(dst, .unit).?.kind == .hero)) {
            focus = dst;
        }
    }
    if (targets.len > 0) {
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .ms, .value = e_haste_amt, .time = e_mark_dur, .src = e });
        }
        dyn(h).f[4] = e_mark_dur;
    }
    directSummons(g, e, focus);
    const dir_ang = hit_p.sub(c.posOf(g, e)).angle();
    g.emit(.{ .area = .{ .p = hit_p, .dir = dir_ang, .radius = e_aoe_radius, .a = &def.abilities[2], .src = e } });
}

fn summonMaiden(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, spawn_p: c.Vec2, rank: u8) void {
    const team = c.teamOf(g, e);
    const st = if (g.w.get(e, .stats)) |sp| sp.* else c.data.Stats{};
    c.summon.killOldest(g, e, maiden_tag, 0);
    g.fields.clearSlot(g, e, 3);

    const r_f: f32 = @floatFromInt(@max(1, rank));
    _ = c.summon.spawn(g, .{
        .owner = e,
        .team = team,
        .kind = .pet,
        .p = spawn_p,
        .hp = 400.0 + 600.0 * r_f + 0.60 * st.hp,
        .ad = 20.0 + 25.0 * r_f + 0.40 * st.ad,
        .armor = 30.0 + 10.0 * r_f,
        .mr = 30.0 + 10.0 * r_f,
        .ms = 360,
        .range = 500,
        .attack_speed = 0.9,
        .proj_speed = 0,
        .radius = 55,
        .ttl = 1e6,
        .leash = 1400,
        .tag = maiden_tag,
        .attack_hit_style = .summon_cast,
        .attack_dtype = .magic,
    });

    const ghoul_n: u8 = 1 + @max(1, rank);
    for (0..ghoul_n) |i| {
        const ang = @as(f32, @floatFromInt(i)) * (2.0 * std.math.pi / @as(f32, @floatFromInt(ghoul_n)));
        const gp = spawn_p.add(c.Vec2.fromAngle(ang).mul(95));
        spawnMistWalker(g, e, h, team, st, gp);
    }
    g.emit(.{ .area = .{ .p = spawn_p, .dir = 0, .radius = r_aoe_radius, .a = &def.abilities[3], .src = e, .variant = 0 } });
}

fn syncMaidenTether(g: *c.Game, e: c.Entity) void {
    const maiden = c.summon.findOwned(g, e, maiden_tag) orelse {
        g.fields.clearSlot(g, e, 3);
        return;
    };
    const ord = g.w.get(maiden, .order) orelse {
        g.fields.clearSlot(g, e, 3);
        return;
    };
    if (ord.kind != .attack or ord.target.isNone() or g.aliveUnit(ord.target) == null) {
        g.fields.clearSlot(g, e, 3);
        return;
    }
    const mp = c.posOf(g, maiden);
    const tp = c.posOf(g, ord.target);
    if (mp.dist(tp) > 650.0) {
        g.fields.clearSlot(g, e, 3);
        return;
    }

    for (&g.fields.list) |*f| {
        if (f.kind == .tether and f.owner.eql(e) and f.slot == 3 and f.anchor_ent.eql(maiden) and f.target.eql(ord.target) and f.left > 0) {
            f.left = 0.5;
            f.dur = 1.0;
            return;
        }
    }
    g.fields.clearSlot(g, e, 3);
    if (g.fields.spawnTether(e, ord.target, c.teamOf(g, e), mp, 700.0, 1.0, 0, .magic)) |idx| {
        g.fields.list[idx].slot = 3;
        g.fields.list[idx].anchor_ent = maiden;
        g.fields.list[idx].resolve_pull = false;
        g.fields.list[idx].left = 0.5;
    }
}

pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind.structure()) return;
    pushGrave(g, killer, c.teamOf(g, killer), kh, c.posOf(g, victim));
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return dynConst(h).f[0] > 0;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = dyn(h);
    if (d.f[0] <= 0) return .{};
    const st = if (g.w.get(e, .stats)) |sp| sp.* else c.data.Stats{};
    const r: f32 = @floatFromInt(@max(1, d.u[1]) - 1);
    return .{
        .bonus = 30.0 + 20.0 * r + 0.50 * st.ad,
        .hit_style = .arc_slash,
    };
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = dyn(h);
    if (d.f[0] <= 0) return;
    d.f[0] = 0;

    const my_p = c.posOf(g, e);
    const tgt_p = if (!target.isNone()) c.posOf(g, target) else my_p;
    const face = if (tgt_p.dist(my_p) > 1.0) tgt_p.sub(my_p).angle() else if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = tgt_p, .dir = face, .radius = 125, .a = &def.abilities[0], .src = e, .variant = 0 } });

    if (g.w.get(e, .health)) |hp| {
        const missing = @max(0.0, hp.max - hp.hp);
        const base_heal = c.effect.levelLerp(h.level, 10.0, 78.0);
        const miss_pct = c.effect.levelLerp(h.level, 0.06, 0.10);
        const healed = c.effect.healUnit(g, e, e, base_heal + missing * miss_pct);
        if (healed > 0) {
            g.emit(.{ .area = .{ .p = my_p, .dir = face, .radius = 85, .a = &def.abilities[0], .src = e, .variant = 2 } });
        }
    }
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 0) return false;
    const d = dyn(h);
    if (d.u[6] == 0 or d.u[0] == 0 or (d.f[0] <= 0 and h.cd[0] <= 0)) return false;
    const st = if (g.w.get(e, .stats)) |sp| sp.* else c.data.Stats{};
    const raised = awakenGraves(g, e, h, c.teamOf(g, e), st);
    if (raised) {
        g.emit(.{ .cast = .{ .src = e, .slot = 0, .p = c.posOf(g, e), .dir = if (g.w.get(e, .pos)) |ps| ps.face else 0, .a = &def.abilities[0] } });
    }
    return raised;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = dyn(h);
    const rank = @max(1, ctx.spell.rank);
    const u = g.w.get(e, .unit) orelse return;
    const p = c.posOf(g, e);
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => { // Q1: Last Rites
            d.f[0] = q_buff_dur;
            d.u[1] = rank;
            d.u[6] = 1;
            if (g.w.get(e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        1 => { // W: Dark Procession (0.65s telegraph ring -> ring wall)
            const delta = ctx.cursor.sub(p);
            const dist = @min(delta.len(), a.range);
            const center = g.nav.snap(p.add(delta.norm().mul(dist)));
            d.f[6] = center.x;
            d.f[7] = center.y;
            d.f[1] = w_delay;
            d.u[2] = 1;
            g.fx(center, .{ .kind = .telegraph_ring, .dur = w_delay, .radius = w_ring_radius, .inner = 135, .team = u.team, .color = a.color });
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = w_ring_radius, .a = a, .src = e, .variant = 1 } });
        },
        2 => { // E: Mourning Mist (lobbed arc projectile -> splash + curse mark + haste)
            const delta = ctx.cursor.sub(p);
            const dist = @min(delta.len(), a.range);
            const dir = delta.norm();
            const hit_p = p.add(dir.mul(dist));
            const flight_t = std.math.clamp(dist / e_speed, e_flight_min, e_flight_max);
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = p,
                .dir = dir,
                .speed = if (dist > 1.0) dist / flight_t else 1.0,
                .range = @max(dist, 1.0),
                .width = 60.0,
                .dmg = 0,
                .dtype = .magic,
                .ability = a,
                .color = a.color,
                .size = 45,
                .blockable = true,
                .reflectable = false,
                .arc_h = 1.4,
                .no_collide = true,
            });
            g.fx(hit_p, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = e_aoe_radius, .team = u.team, .color = a.color });
            d.f[8] = hit_p.x;
            d.f[9] = hit_p.y;
            d.f[3] = flight_t;
            d.u[4] = rank;
        },
        3 => { // R: Eulogy of the Isles (0.45s inward mist vortex -> Maiden + ghouls)
            const delta = ctx.cursor.sub(p);
            const dist = @min(delta.len(), a.range);
            const spawn_p = g.nav.snap(p.add(delta.norm().mul(dist)));
            d.f[10] = spawn_p.x;
            d.f[11] = spawn_p.y;
            d.f[5] = r_delay;
            d.u[5] = rank;
            g.fx(spawn_p, .{ .kind = .telegraph_ring, .dur = r_delay, .radius = r_aoe_radius, .inner = 110, .team = u.team, .color = a.color });
            g.emit(.{ .area = .{ .p = spawn_p, .dir = 0, .radius = r_aoe_radius, .a = a, .src = e, .variant = 1 } });
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = dyn(h);
    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[4] > 0) d.f[4] = @max(0.0, d.f[4] - c.dt);

    if (d.u[2] != 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            d.u[2] = 0;
            d.f[2] = w_dur;
            d.u[3] = 1;
            deployWWall(g, e, .{ .x = d.f[6], .y = d.f[7] });
        }
    }
    if (d.u[3] != 0) {
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.u[3] = 0;
            g.emit(.{ .area = .{ .p = .{ .x = d.f[6], .y = d.f[7] }, .dir = 0, .radius = w_ring_radius, .a = &def.abilities[1], .src = e, .variant = 2 } });
        }
    }
    if (d.u[4] != 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            const rank = d.u[4];
            d.u[4] = 0;
            detonateE(g, e, h, .{ .x = d.f[8], .y = d.f[9] }, rank);
        }
    }
    if (d.u[5] != 0) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            const rank = d.u[5];
            d.u[5] = 0;
            summonMaiden(g, e, h, .{ .x = d.f[10], .y = d.f[11] }, rank);
        }
    }

    syncMaidenTether(g, e);

    // If Q1 expired and graves remain while Q is off cooldown, allow AI/player Q2 Awakening automatically if Q2 wasn't manually pressed? No: keep Q2 explicit via intercept, and trigger AI Q2 in tick if AI has >= 3 graves and is attacking.
    if (d.u[6] != 0 and d.u[0] >= 3 and h.cd[0] > 0 and g.w.get(e, .bot) != null) {
        const st = if (g.w.get(e, .stats)) |sp| sp.* else c.data.Stats{};
        _ = awakenGraves(g, e, h, c.teamOf(g, e), st);
    }
}

pub fn aiCombo(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *c.data.Stats, p: c.Vec2, slot: u8, a: *const c.data.Ability, tp: c.Vec2, vel: c.Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = h;
    _ = p;
    _ = ehp;
    switch (slot) {
        3 => if (dist <= 650) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        2 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= a.range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.35)) } });
            return true;
        },
        0 => if (dist <= st.range + 100) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "yorick passive creates graves on kills up to max 4" {
    const g = try c.testDuel(.yorick);
    defer g.destroy();

    const me = g.player;
    const p = c.posOf(g, me);
    for (0..5) |i| {
        const mp = p.add(.{ .x = 120 + @as(f32, @floatFromInt(i)) * 20, .y = 0 });
        const m_e = g.w.spawnWith(.{
            .pos = c.comp.Position{ .p = mp, .prev = mp },
            .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
            .health = c.comp.Health{ .hp = 10, .max = 10 },
            .stats = c.data.Stats{ .hp = 10 },
        });
        g.tick();
        g.hit(.{ .src = me, .dst = m_e, .amount = 100, .dtype = .true_damage });
        c.runSim(g, 0.05);
    }

    const h = g.w.get(me, .hero).?;
    try std.testing.expectEqual(@as(u8, 4), dynConst(h).u[0]);
}

test "yorick Q1 resets attack, empowers damage, heals missing HP, and Q2 awakens mist walkers" {
    const g = try c.testDuel(.yorick);
    defer g.destroy();

    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const p = c.posOf(g, me);
    g.teleport(foe, p.add(.{ .x = 160, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(me, .hero).?;
    h.mp = g.w.get(me, .stats).?.mp;

    // Seed 3 graves via kills
    for (0..3) |i| {
        const mp = p.add(.{ .x = -120, .y = @as(f32, @floatFromInt(i)) * 40 });
        const m_e = g.w.spawnWith(.{
            .pos = c.comp.Position{ .p = mp, .prev = mp },
            .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
            .health = c.comp.Health{ .hp = 10, .max = 10 },
            .stats = c.data.Stats{ .hp = 10 },
        });
        g.tick();
        g.hit(.{ .src = me, .dst = m_e, .amount = 100, .dtype = .true_damage });
        c.runSim(g, 0.05);
    }
    try std.testing.expectEqual(@as(u8, 3), dynConst(h).u[0]);

    // Hurt Yorick so missing-HP heal is measurable
    const my_hp = g.w.get(me, .health).?;
    my_hp.hp = my_hp.max * 0.4;
    const hp_before_heal = my_hp.hp;

    const at = g.w.get(me, .attack).?;
    at.cd = 0.9;
    // Q1 activates empowered basic attack without immediately consuming graves
    g.command(me, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    try std.testing.expect(at.cd <= 0);
    try std.testing.expect(empoweredAttack(h));
    try std.testing.expectEqual(@as(u8, 3), dynConst(h).u[0]);

    // Q1 empowered basic attack deals bonus damage and heals
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(me, .stop);
    c.runSim(g, 0.05);

    try std.testing.expect(!empoweredAttack(h));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(me, .health).?.hp > hp_before_heal + 100);

    // Q2 Awakening recast raises Mist Walkers from all 3 graves
    g.command(me, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.05);
    try std.testing.expectEqual(@as(u8, 0), dynConst(h).u[0]);
    try std.testing.expectEqual(@as(u8, 3), c.summon.countOwned(g, me, ghoul_tag));
}

test "yorick W telegraphs ring, then creates 4s ring wall, displaces rim, and traps enemies inside" {
    const g = try c.testDuel(.yorick);
    defer g.destroy();

    const me = g.player;
    const foe_in = g.heroes[1][0];
    const foe_rim = g.heroes[1][1];
    while (g.w.get(foe_in, .hero).?.level < 18) g.giveXp(foe_in, 1000);
    while (g.w.get(foe_rim, .hero).?.level < 18) g.giveXp(foe_rim, 1000);

    const center = c.posOf(g, me).add(.{ .x = 350, .y = 0 });
    g.teleport(foe_in, center.add(.{ .x = 20, .y = 0 }));
    g.teleport(foe_rim, center.add(.{ .x = 185, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(me, .hero).?.mp = g.w.get(me, .stats).?.mp;
    const rim_before = c.posOf(g, foe_rim).dist(center);

    g.command(me, .{ .cast = .{ .slot = 1, .at = center } });
    c.runSim(g, 0.30);

    // During telegraph window, ring marker exists and walls have not erupted yet
    var saw_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_ring = true;
    };
    try std.testing.expect(saw_ring);

    // After windup (0.22s) + delay (0.65s), walls erupt
    c.runSim(g, 0.70);

    var wall_count: u8 = 0;
    var cage_count: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .terrain_wall and f.left > 0) wall_count += 1;
        if (f.kind == .arena_cage and f.left > 0) cage_count += 1;
    }
    try std.testing.expectEqual(@as(u8, 6), wall_count);
    try std.testing.expectEqual(@as(u8, 1), cage_count);
    try std.testing.expect(c.posOf(g, foe_rim).dist(center) > rim_before + 20);

    // Trapped enemy tries to walk far away, remains caged within ring radius
    g.command(foe_in, .{ .move = center.add(.{ .x = 800, .y = 0 }) });
    c.runSim(g, 1.0);
    try std.testing.expect(c.posOf(g, foe_in).dist(center) <= w_ring_radius + 5);

    // After 4s total, walls and cage expire
    c.runSim(g, 3.2);
    var active_after: u8 = 0;
    for (g.fields.list) |f| {
        if ((f.kind == .terrain_wall or f.kind == .arena_cage) and f.left > 0) active_after += 1;
    }
    try std.testing.expectEqual(@as(u8, 0), active_after);
}

test "yorick E lobs arc mist glob, deals max-hp magic damage, slows, shreds armor, hastes yorick, and directs summons" {
    const g = try c.testDuel(.yorick);
    defer g.destroy();

    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const p = c.posOf(g, me);
    const target_p = p.add(.{ .x = 500, .y = 0 });
    g.teleport(foe, target_p);
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(me, .hero).?;
    h.mp = g.w.get(me, .stats).?.mp;

    // Spawn a Mist Walker nearby to verify E redirects it onto the marked target
    spawnMistWalker(g, me, h, 0, g.w.get(me, .stats).?.*, p.add(.{ .x = 40, .y = 0 }));
    g.tick();

    const armor0 = g.w.get(foe, .stats).?.armor;
    const hp0 = g.w.get(foe, .health).?.hp;
    const ghoul_e = c.summon.findOwned(g, me, ghoul_tag).?;

    g.command(me, .{ .cast = .{ .slot = 2, .at = target_p } });
    c.runSim(g, 0.30);

    // Arc projectile should be in flight with telegraph_ring
    var saw_arc_proj = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(me) and pr.get(.proj).arc_h > 0) {
        saw_arc_proj = true;
    };
    try std.testing.expect(saw_arc_proj);

    // Wait for flight completion
    c.runSim(g, 0.45);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 50);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(foe, .stats).?.armor < armor0 * 0.80); // 25% armor shred at rank 5
    try std.testing.expect(g.w.get(me, .buffs).?.has(.ms));
    try std.testing.expect(g.w.get(ghoul_e, .order).?.target.eql(foe));
}

test "yorick R channels mist vortex, summons persistent Maiden with drain tether and up to 4 mist walkers" {
    const g = try c.testDuel(.yorick);
    defer g.destroy();

    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const p = c.posOf(g, me);
    g.teleport(foe, p.add(.{ .x = 400, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(me, .hero).?.mp = g.w.get(me, .stats).?.mp;
    g.command(me, .{ .cast = .{ .slot = 3, .at = p.add(.{ .x = 200, .y = 0 }) } });
    c.runSim(g, 0.35);

    // During vortex delay, telegraph ring is active and Maiden hasn't materialized yet
    try std.testing.expectEqual(@as(u8, 0), c.summon.countOwned(g, me, maiden_tag));

    // After windup (0.25s) + r_delay (0.45s), Maiden + 4 Mist Walkers materialize
    c.runSim(g, 0.50);
    try std.testing.expectEqual(@as(u8, 1), c.summon.countOwned(g, me, maiden_tag));
    try std.testing.expectEqual(@as(u8, 4), c.summon.countOwned(g, me, ghoul_tag));

    const foe_hp0 = g.w.get(foe, .health).?.hp;
    c.runSim(g, 2.0);

    var saw_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(me) and f.slot == 3 and f.left > 0) saw_tether = true;
    }
    try std.testing.expect(saw_tether);

    c.runSim(g, 10.0);
    try std.testing.expectEqual(@as(u8, 1), c.summon.countOwned(g, me, maiden_tag));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
}

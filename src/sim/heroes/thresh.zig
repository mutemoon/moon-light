//! 魂锁典狱官 锤石 (Thresh) — clean-room kit from docs/wiki/thresh.md.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const u_souls_lo: usize = 0;
const u_souls_hi: usize = 1;
const u_e_ticks_lo: usize = 2;
const u_e_ticks_hi: usize = 3;
const u_q_state: usize = 4;
const u_r_seq: usize = 5;

const q_idle: u8 = 0;
const q_flying: u8 = 1;
const q_tethered: u8 = 2;

const tag_soul: u8 = 71;
const tag_q_tether: u8 = 72;
const tag_lantern: u8 = 73;
const tag_box_wall: u8 = 74;

const q_proj_size: f32 = 43.5;
const q_proj_speed: f32 = 1900;
const q_proj_width: f32 = 70;
const q_stun_dur: f32 = 1.5;
const q_knockup_dur: f32 = 0.4;
const q_hit_cd_refund: f32 = 2.0;
const q_leap_speed: f32 = 1800;

const soul_dur: f32 = 8.0;
const soul_collect_range: f32 = 250;
const soul_drop_range: f32 = 1900;

const lantern_dur: f32 = 6.0;
const lantern_radius: f32 = 300;
const lantern_pull_radius: f32 = 175;
const lantern_leash: f32 = 1500;
const lantern_shield_dur: f32 = 4.0;
const lantern_dash_speed: f32 = 1600;

const e_passive_charge_sec: f32 = 10.0;
const e_rect_back: f32 = 250;
const e_rect_len: f32 = 775;
const e_rect_half_w: f32 = 110;
const e_slow_dur: f32 = 1.0;

const r_radius: f32 = 460;
const r_dur: f32 = 5.0;
const r_wall_half_w: f32 = 35;
const r_slow_dur: f32 = 2.0;
const r_marker_base: f32 = 900.0;

pub const def: c.data.HeroDef = .{
    .name = "锤石",
    .title = "魂锁典狱官",
    .role = "辅助",
    .lore = "生前冷酷无情的典狱官，如今以锁链与魂灯收割并囚禁亡魂。",
    .passive = .{
        "诅咒",
        "周围死亡的敌方英雄、大型小兵和大型野怪会掉落持续8秒的灵魂。自动收集后每层永久提供1点法术强度与1点护甲；护甲不随等级成长。",
    },
    .base = .{
        .hp = 600,
        .mp = 274,
        .hp_regen = 1.4,
        .mp_regen = 1.2,
        .ad = 56,
        .ap = 0,
        .armor = 33,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 450,
    },
    .per = .{
        .hp = 115,
        .mp = 44,
        .hp_regen = 0.11,
        .mp_regen = 0.16,
        .ad = 2.2,
        .armor = 0, // 护甲不会随等级增长
        .mr = 1.3,
        .as_pct = 0.035,
    },
    .projectile_speed = 1800,
    .visual_base = .cord,
    .abilities = .{
        .{
            .name = "死亡判决",
            .desc = "蓄力投出镰刀，命中首个敌人造成100/150/200/250/300(+90%法强)魔法伤害、眩晕1.5秒与击飞0.4秒，并返还2秒冷却。可再次激活冲向目标。",
            .kind = .special,
            .style = .cord_q,
            .cd = 19,
            .cd_per = 2.5,
            .mana = 70,
            .dmg = 100,
            .dmg_per = 50,
            .ap = 0.90,
            .dtype = .magic,
            .range = 1100,
            .radius = 70,
            .speed = 1900,
            .windup = 0.45,
            .recover = 0.10,
            .cc = .stun,
            .cc_dur = 1.5,
        },
        .{
            .name = "魂引之灯",
            .desc = "投出持续6秒的灯笼，为范围内首个友军提供50/70/90/110/130(+2×灵魂)护盾；友军接近灯笼可向锤石位移，过远则灯笼返回。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 21,
            .cd_per = 1.0,
            .mana = 50,
            .range = 950,
            .radius = 300,
            .windup = 0.15,
            .recover = 0.05,
            .shield = 50,
            .shield_per = 20,
            .buff_dur = 4.0,
        },
        .{
            .name = "厄运钟摆",
            .desc = "被动：随脱战时间蓄能（10秒满），普攻附带额外魔法伤害。主动：挥舞锁链击退并减速敌人20/25/30/35/40%，可打断引导。",
            .kind = .special,
            .style = .cord_e,
            .cd = 13,
            .cd_per = 0.75,
            .mana = 60,
            .dmg = 75,
            .dmg_per = 45,
            .ap = 0.70,
            .dtype = .magic,
            .range = 525,
            .radius = 220,
            .windup = 0.25,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.20,
            .cc_dur = 1.0,
        },
        .{
            .name = "幽魂监牢",
            .desc = "在自身周围生成持续5秒的五边形幽魂墙壁。敌方首次触墙受250/400/550(+100%法强)魔法伤害与99%减速，后续触墙仅受50%减速。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 250,
            .dmg_per = 150,
            .ap = 1.00,
            .dtype = .magic,
            .range = 460,
            .radius = 460,
            .windup = 0.30,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.99,
            .cc_dur = 2.0,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_shield,
        .ionian_boots,
        .jaksho,
        .thornmail,
        .unending_despair,
        .spirit_visage,
        .heartsteel,
    },
};

fn getSouls(h: *const c.comp.Hero) f32 {
    const lo: u16 = h.kit.dyn.u[u_souls_lo];
    const hi: u16 = h.kit.dyn.u[u_souls_hi];
    return @floatFromInt(lo | (hi << 8));
}

fn addSoul(h: *c.comp.Hero) void {
    const cur: u16 = @as(u16, h.kit.dyn.u[u_souls_lo]) | (@as(u16, h.kit.dyn.u[u_souls_hi]) << 8);
    const next = cur +| 1;
    h.kit.dyn.u[u_souls_lo] = @truncate(next);
    h.kit.dyn.u[u_souls_hi] = @truncate(next >> 8);
}

fn getEIdleSec(h: *const c.comp.Hero) f32 {
    const ticks: u16 = @as(u16, h.kit.dyn.u[u_e_ticks_lo]) | (@as(u16, h.kit.dyn.u[u_e_ticks_hi]) << 8);
    return @min(e_passive_charge_sec, @as(f32, @floatFromInt(ticks)) * c.dt);
}

fn tickEPassive(h: *c.comp.Hero) void {
    if (h.rank[2] == 0) return;
    const max_ticks_f = @ceil(e_passive_charge_sec / c.dt);
    const max_ticks: u16 = @intFromFloat(@min(65535.0, max_ticks_f));
    const cur: u16 = @as(u16, h.kit.dyn.u[u_e_ticks_lo]) | (@as(u16, h.kit.dyn.u[u_e_ticks_hi]) << 8);
    if (cur < max_ticks) {
        const next = cur + 1;
        h.kit.dyn.u[u_e_ticks_lo] = @truncate(next);
        h.kit.dyn.u[u_e_ticks_hi] = @truncate(next >> 8);
    }
}

fn resetEPassive(h: *c.comp.Hero) void {
    h.kit.dyn.u[u_e_ticks_lo] = 0;
    h.kit.dyn.u[u_e_ticks_hi] = 0;
}

fn dropsSoul(kind: c.data.UnitKind) bool {
    return switch (kind) {
        .hero, .siege, .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => true,
        else => false,
    };
}

fn hasSoulFieldFor(g: *const Game, owner: Entity, victim: Entity) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == tag_soul and f.owner.eql(owner) and f.target.eql(victim)) return true;
    }
    return false;
}

fn spawnSoul(g: *Game, owner: Entity, team: u8, victim: Entity, at: Vec2) void {
    if (hasSoulFieldFor(g, owner, victim)) return;
    if (g.fields.spawnGroundZone(owner, team, at, 35, soul_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = tag_soul;
        g.fields.list[idx].target = victim;
    }
}

fn findActiveFieldIdx(g: *const Game, owner: Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag) return i;
    }
    return null;
}

fn findLanternAlly(g: *Game, thresh: Entity, team: u8, lantern_pos: Vec2) Entity {
    var best: Entity = .none;
    var best_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or r.e.eql(thresh)) continue;
        const d = r.get(.pos).p.dist(lantern_pos);
        if (d <= lantern_radius and d < best_d) {
            best_d = d;
            best = r.e;
        }
    }
    if (!best.isNone()) return best;
    if (c.posOf(g, thresh).dist(lantern_pos) <= lantern_radius) return thresh;
    return .none;
}

fn hasBoxMarker(g: *const Game, dst: Entity, owner: Entity, marker_val: f32) bool {
    const b = g.w.get(dst, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.time > 0 and x.src.eql(owner) and @abs(x.value - marker_val) < 0.25) return true;
    }
    return false;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const souls = getSouls(h);
    s.ap += souls;
    s.armor += souls;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => if (h.kit.dyn.u[u_q_state] == q_tethered) 0 else 70,
        1 => 50 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))),
        2 => 60 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5))),
        3 => 100,
        else => 0,
    };
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const c.comp.Hero) bool {
    return h.rank[2] >= 1 and getEIdleSec(h) >= e_passive_charge_sec;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    if (h.rank[2] == 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const frac = @min(1.0, getEIdleSec(h) / e_passive_charge_sec);
    const ad_ratio: f32 = 0.80 + 0.30 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5)));
    const bonus = getSouls(h) * 1.5 + st.ad * ad_ratio * frac;
    return .{
        .magic_bonus = bonus,
        .hit_style = .cord_e,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, _: Entity) void {
    if (g.w.get(e, .hero)) |h| resetEPassive(h);
}

pub fn onKill(g: *Game, killer: Entity, _: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    if (!dropsSoul(victim_kind)) return;
    const u = g.w.get(killer, .unit) orelse return;
    const vp = c.posOf(g, victim);
    spawnSoul(g, killer, u.team, victim, vp);
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    h.kit.dyn.u[u_q_state] = q_idle;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and (f.tag == tag_q_tether or f.tag == tag_lantern)) {
            f.* = .{};
        }
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, _: ?Vec2) bool {
    if (slot == 0 and h.kit.dyn.u[u_q_state] == q_tethered) {
        const idx = findActiveFieldIdx(g, e, tag_q_tether) orelse return false;
        return g.aliveUnit(g.fields.list[idx].target) != null;
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, _: Vec2) bool {
    if (slot != 0 or h.kit.dyn.u[u_q_state] != q_tethered) return false;
    const idx = findActiveFieldIdx(g, e, tag_q_tether) orelse {
        h.kit.dyn.u[u_q_state] = q_idle;
        return false;
    };
    const f = g.fields.list[idx];
    const target = f.target;
    if (g.aliveUnit(target) == null) {
        g.fields.list[idx] = .{};
        h.kit.dyn.u[u_q_state] = q_idle;
        return false;
    }
    const my_pos = c.posOf(g, e);
    const tpos = c.posOf(g, target);
    _ = c.effect.dashUnit(g, e, .{
        .cursor = tpos,
        .range = tpos.dist(my_pos) + 40,
        .speed = q_leap_speed,
        .wall_mode = .free,
    });
    c.effect.displaceUnit(g, target, my_pos, -120);

    const elapsed = f.dur - f.left;
    h.cd[0] = @max(0.0, f.radius - elapsed);
    h.cd_max[0] = @max(1.0, f.half_width);
    g.fields.list[idx] = .{};
    h.kit.dyn.u[u_q_state] = q_idle;
    g.fx(my_pos, .{ .kind = .burst, .dur = 0.25, .radius = 110, .color = def.abilities[0].color });
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const u = g.w.get(e, .unit) orelse return;
    const my_pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q1: 投出飞镰，首个命中的非建筑敌方单位触发眩晕与二段牵引
            const dir = c.dirTo(my_pos, ctx.cursor);
            h.kit.dyn.u[u_q_state] = q_flying;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = my_pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = q_proj_speed,
                .range = ctx.spell.def.range,
                .width = q_proj_width,
                .dmg = 0,
                .dtype = .magic,
                .pierce = true,
                .ability = null,
                .color = ctx.spell.def.color,
                .size = q_proj_size,
            });
        },
        1 => {
            // W: 投掷魂引之灯，至多 950 范围
            if (findActiveFieldIdx(g, e, tag_lantern)) |old_idx| g.fields.list[old_idx] = .{};
            const delta = ctx.cursor.sub(my_pos);
            const dist = @min(ctx.spell.def.range, delta.len());
            const dest = g.nav.snap(my_pos.add(c.dirTo(my_pos, ctx.cursor).mul(dist)));
            const shield_amt = 50.0 + 20.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + 2.0 * getSouls(h);
            if (g.fields.spawnGroundZone(e, u.team, dest, lantern_radius, lantern_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_lantern;
                g.fields.list[idx].heal = shield_amt;
                const ally = findLanternAlly(g, e, u.team, dest);
                if (!ally.isNone()) {
                    c.effect.shieldUnit(g, ally, shield_amt, lantern_shield_dur);
                    g.fields.list[idx].intercepted = 1;
                }
            }
            g.fx(dest, .{ .kind = .ring, .dur = 0.6, .radius = lantern_radius, .color = ctx.spell.def.color });
        },
        2 => {
            // E: 厄运钟摆，沿施法方向将身前身后敌人击退、减速并打断引导
            const dir = c.dirTo(my_pos, ctx.cursor);
            const start = my_pos.sub(dir.mul(e_rect_back));
            const hits = c.effect.queryRect(g, e, u.team, start, dir.angle(), e_rect_len, e_rect_half_w, .{});
            const slow_amt: f32 = 0.20 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)));
            for (hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.effect.applyCc(g, e, dst, .slow, e_slow_dur, slow_amt);
                _ = c.effect.applyCc(g, e, dst, .knockup, 0.25, 0);
                if (g.w.get(dst, .hero)) |dh| {
                    dh.kit.dyn.channel.active = false;
                    dh.recall = 0;
                }
                const tp = c.posOf(g, dst);
                c.effect.displaceUnit(g, dst, tp.sub(dir.mul(200)), 200);
            }
            g.fx(my_pos.add(dir.mul(140)), .{ .kind = .cone, .dur = 0.30, .radius = 360, .dir = dir.angle(), .width = 0.9, .color = ctx.spell.def.color });
        },
        3 => {
            // R: 五边形幽魂监牢，持续 5 秒
            const seq = if (h.kit.dyn.u[u_r_seq] >= 250) @as(u8, 1) else h.kit.dyn.u[u_r_seq] + 1;
            h.kit.dyn.u[u_r_seq] = seq;
            const marker_val = r_marker_base + @as(f32, @floatFromInt(seq));
            var verts: [5]Vec2 = undefined;
            for (0..5) |i| {
                const ang = @as(f32, @floatFromInt(i)) * (2.0 * std.math.pi / 5.0) - std.math.pi * 0.5;
                verts[i] = my_pos.add(Vec2.fromAngle(ang).mul(r_radius));
            }
            for (0..5) |i| {
                const a = verts[i];
                const b = verts[(i + 1) % 5];
                const mid = a.add(b).mul(0.5);
                if (g.fields.spawnGroundZone(e, u.team, mid, r_wall_half_w, r_dur, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].shape = .segment;
                    g.fields.list[idx].p = a;
                    g.fields.list[idx].p2 = b;
                    g.fields.list[idx].half_width = r_wall_half_w;
                    g.fields.list[idx].heal = ctx.dmg;
                    g.fields.list[idx].reflect_mult = marker_val;
                    g.fields.list[idx].tag = tag_box_wall;
                }
            }
            g.fx(my_pos, .{ .kind = .ring, .dur = 0.5, .radius = r_radius, .color = ctx.spell.def.color });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const my_pos = c.posOf(g, e);
    tickEPassive(h);

    // 1. 检查周围刚死亡的掉落灵魂单位（英雄/大型小兵/大型野怪）
    var uq = g.w.query(&.{ .unit, .pos, .health });
    while (uq.next()) |r| {
        const tu = r.get(.unit);
        if (tu.alive or tu.team == u.team or !dropsSoul(tu.kind)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(my_pos) > soul_drop_range) continue;
        if (tu.kind == .hero) {
            const hp = r.get(.health);
            if (g.time - hp.last_hit > c.dt * 0.6) continue;
        }
        spawnSoul(g, e, u.team, r.e, tp);
    }

    // 2. 处理飞镰飞行命中与二段牵引
    if (h.kit.dyn.u[u_q_state] == q_flying) {
        var found_proj = false;
        var pq = g.w.query(&.{ .proj, .pos });
        while (pq.next()) |pr| {
            const p = pr.get(.proj);
            if (!p.src.eql(e) or @abs(p.size - q_proj_size) > 0.1) continue;
            found_proj = true;
            if (p.nhits > 0) {
                const target = p.hits[0];
                g.w.kill(pr.e);
                const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
                const q_dmg = def.abilities[0].damage(h.rank[0], st);
                g.hit(.{ .src = e, .dst = target, .amount = q_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
                _ = c.effect.applyCc(g, e, target, .stun, q_stun_dur, 0);
                _ = c.effect.applyCc(g, e, target, .knockup, q_knockup_dur, 0);
                c.effect.displaceUnit(g, target, my_pos, -80);

                const rem_cd = @max(0.0, h.cd[0] - q_hit_cd_refund);
                const full_cd = h.cd_max[0];
                if (g.aliveUnit(target) != null) {
                    if (g.fields.spawnGroundZone(e, u.team, my_pos, rem_cd, q_stun_dur, 0, 0, .magic)) |t_idx| {
                        g.fields.list[t_idx].target = target;
                        g.fields.list[t_idx].half_width = full_cd;
                        g.fields.list[t_idx].tag = tag_q_tether;
                        h.kit.dyn.u[u_q_state] = q_tethered;
                        h.cd[0] = 0;
                    } else {
                        h.cd[0] = rem_cd;
                        h.kit.dyn.u[u_q_state] = q_idle;
                    }
                } else {
                    h.cd[0] = rem_cd;
                    h.kit.dyn.u[u_q_state] = q_idle;
                }
            }
            break;
        }
        if (!found_proj) h.kit.dyn.u[u_q_state] = q_idle;
    }

    // 3. 灵魂自动收集、Q 牵引、W 灯笼、R 幽魂墙壁碰撞
    const lantern_idx = findActiveFieldIdx(g, e, tag_lantern);
    const lantern_pos: ?Vec2 = if (lantern_idx) |li| g.fields.list[li].p else null;

    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        switch (f.tag) {
            tag_soul => {
                const near_self = f.p.dist(my_pos) <= soul_collect_range;
                const near_lantern = if (lantern_pos) |lp| f.p.dist(lp) <= lantern_radius else false;
                if (near_self or near_lantern) {
                    addSoul(h);
                    g.fx(f.p, .{ .kind = .burst, .dur = 0.25, .radius = 55, .color = def.abilities[1].color });
                    f.* = .{};
                }
            },
            tag_q_tether => {
                const target_alive = g.aliveUnit(f.target) != null;
                const dist = if (target_alive) c.posOf(g, f.target).dist(my_pos) else 9999.0;
                if (!target_alive or dist > 1450 or f.left <= c.dt * 1.5) {
                    const elapsed = f.dur - f.left;
                    h.cd[0] = @max(0.0, f.radius - elapsed);
                    h.cd_max[0] = @max(1.0, f.half_width);
                    h.kit.dyn.u[u_q_state] = q_idle;
                    f.* = .{};
                } else {
                    h.cd[0] = 0;
                    f.tick_acc += c.dt;
                    if (f.tick_acc >= 0.45) {
                        f.tick_acc -= 0.45;
                        c.effect.displaceUnit(g, f.target, my_pos, -45);
                    }
                }
            },
            tag_lantern => {
                if (f.p.dist(my_pos) > lantern_leash) {
                    f.* = .{};
                    continue;
                }
                if (f.intercepted == 0) {
                    const ally = findLanternAlly(g, e, u.team, f.p);
                    if (!ally.isNone()) {
                        c.effect.shieldUnit(g, ally, f.heal, lantern_shield_dur);
                        f.intercepted = 1;
                    }
                }
                // 友军靠近灯笼中心且距离锤石足够远时触发位移
                if (my_pos.dist(f.p) > 320) {
                    var hq = g.w.query(&.{ .hero, .unit, .pos, .health });
                    while (hq.next()) |hr| {
                        const hu = hr.get(.unit);
                        if (!hu.alive or hu.team != u.team or hr.e.eql(e)) continue;
                        const hp_pos = hr.get(.pos).p;
                        if (hp_pos.dist(f.p) <= lantern_pull_radius) {
                            const a_hp = hr.get(.health);
                            const ab = g.w.get(hr.e, .buffs);
                            const injured = a_hp.hp < a_hp.max * 0.65;
                            const cc_ed = if (ab) |b| c.effect.blocksMove(b) or b.has(.slow) else false;
                            if (injured or cc_ed or my_pos.dist(hp_pos) > 450) {
                                _ = c.effect.dashUnit(g, hr.e, .{
                                    .cursor = my_pos,
                                    .range = my_pos.dist(hp_pos),
                                    .speed = lantern_dash_speed,
                                    .wall_mode = .free,
                                });
                                f.* = .{};
                                break;
                            }
                        }
                    }
                }
            },
            tag_box_wall => {
                var eq = g.w.query(&.{ .unit, .pos, .health });
                while (eq.next()) |er| {
                    const eu = er.get(.unit);
                    if (eu.kind.structure() or !g.targetable(er.e, u.team)) continue;
                    if (c.kits.realmIsolated(g, e, er.e)) continue;
                    const ep = er.get(.pos).p;
                    if (Vec2.segDist(ep, f.p, f.p2) > eu.radius + f.half_width) continue;

                    const marker = f.reflect_mult;
                    if (hasBoxMarker(g, er.e, e, marker)) {
                        _ = c.effect.applyCc(g, e, er.e, .slow, r_slow_dur, 0.50);
                    } else {
                        g.hit(.{ .src = e, .dst = er.e, .amount = f.heal, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
                        _ = c.effect.applyCc(g, e, er.e, .slow, r_slow_dur, 0.99);
                        if (g.w.get(er.e, .buffs)) |eb| {
                            eb.add(.{ .kind = .stats, .value = marker, .time = r_dur, .src = e, .stats = .{} });
                        }
                    }
                    g.fx(ep, .{ .kind = .burst, .dur = 0.25, .radius = 80, .color = def.abilities[3].color });
                    f.* = .{};
                    break;
                }
            },
            else => {},
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => {
            if (h.kit.dyn.u[u_q_state] == q_tethered) {
                if (dist > 280 and (ehp.hp < ehp.max * 0.65 or my_hp.hp > my_hp.max * 0.5)) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                    return true;
                }
                return false;
            }
            if (dist <= a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.22)) } });
                return true;
            }
        },
        1 => {
            const ally = c.nearestAlly(g, e, c.teamOf(g, e), p, a.range, false);
            if (!ally.isNone()) {
                if (g.w.get(ally, .health)) |ahp| if (ahp.hp < ahp.max * 0.85) {
                    g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, ally) } });
                    return true;
                };
            } else if (my_hp.hp < my_hp.max * 0.6) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
        },
        2 => if (dist <= a.range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p.add(p.sub(tp)) } });
            return true;
        },
        3 => if (dist <= a.range * 0.90 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.65)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "thresh passive souls grant ap and armor without armor growth" {
    const g = try c.testDuel(.thresh);
    defer g.destroy();
    const me = g.player;
    const h = g.w.get(me, .hero).?;
    try std.testing.expectEqual(@as(f32, 0), def.per.armor);

    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(me, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 8400, .y = 7000 });
    c.runSim(g, 0.05);
    h.mp = g.w.get(me, .stats).?.mp;

    const base_armor = g.w.get(me, .stats).?.armor;
    const base_ap = g.w.get(me, .stats).?.ap;
    try std.testing.expect(base_armor < 40);

    const creep = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6500, .y = 7000 }, .prev = .{ .x = 6500, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .siege, .team = 1, .radius = 55.7, .gold = 60, .xp = 120 },
        .health = c.comp.Health{ .hp = 10, .max = 1000 },
        .stats = c.data.Stats{ .hp = 1000 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    g.hit(.{ .src = me, .dst = creep, .amount = 500, .dtype = .true_damage, .flags = .{ .basic = true } });
    c.runSim(g, 0.25);

    const after_stats = g.w.get(me, .stats).?;
    try std.testing.expect(after_stats.armor >= base_armor + 1.0);
    try std.testing.expect(after_stats.ap >= base_ap + 1.0);
}

test "thresh Q hooks, refunds cd, and recasts Deathly Leap" {
    const g = try c.testDuel(.thresh);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(me, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    c.runSim(g, 0.05);
    const h = g.w.get(me, .hero).?;
    h.mp = g.w.get(me, .stats).?.mp;

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.85);

    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expectEqual(q_tethered, h.kit.dyn.u[u_q_state]);

    g.command(me, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(c.posOf(g, me).dist(c.posOf(g, foe)) < 260);
    try std.testing.expect(h.cd[0] > 0);
}

test "thresh W shields ally and pulls injured ally, E flays, R walls deal first-hit damage" {
    const g = try c.testDuel(.thresh);
    defer g.destroy();
    const me = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(me, .{ .x = 6000, .y = 7000 });
    g.teleport(ally, .{ .x = 6500, .y = 7000 });
    g.teleport(foe, .{ .x = 7600, .y = 7000 });
    c.runSim(g, 0.05);
    const h = g.w.get(me, .hero).?;
    h.mp = g.w.get(me, .stats).?.mp;

    // W 灯笼护盾与拉人
    g.w.get(ally, .health).?.hp = g.w.get(ally, .health).?.max * 0.4;
    g.command(me, .{ .cast = .{ .slot = 1, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 0 or c.posOf(g, ally).dist(c.posOf(g, me)) < 260);

    // E 主动击退与减速
    g.command(me, .stop);
    g.teleport(foe, .{ .x = 6250, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;
    const foe_hp_e = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 2, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.50);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_e);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // R 五边形幽魂监牢：首次触墙受伤+99%减速，二次触墙仅减速不受伤
    g.command(me, .stop);
    g.teleport(me, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6400, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;
    g.command(me, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.45);

    const top_wall_y = 7000.0 - r_radius;
    g.teleport(foe, .{ .x = 6400, .y = top_wall_y });
    const foe_hp_r1 = g.w.get(foe, .health).?.hp;
    c.runSim(g, 0.15);
    const foe_hp_r2 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp_r2 < foe_hp_r1);

    // 触碰另一面墙：不额外掉血
    const ang2 = (2.0 * std.math.pi / 5.0) - std.math.pi * 0.5;
    const ang3 = (4.0 * std.math.pi / 5.0) - std.math.pi * 0.5;
    const mid2 = Vec2.fromAngle(ang2).mul(r_radius).add(Vec2.fromAngle(ang3).mul(r_radius)).mul(0.5);
    g.teleport(foe, .{ .x = 6400.0 + mid2.x, .y = 7000.0 + mid2.y });
    c.runSim(g, 0.15);
    try std.testing.expect(g.w.get(foe, .health).?.hp >= foe_hp_r2 - 1.0);
}

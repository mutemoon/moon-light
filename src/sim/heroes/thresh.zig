//! 魂锁典狱官 锤石 (Thresh) — clean-room kit from docs/wiki/thresh.md.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const style = @import("../../style.zig");

const u_souls_lo: usize = 0;
const u_souls_hi: usize = 1;
const u_e_ticks_lo: usize = 2;
const u_e_ticks_hi: usize = 3;
const u_q_state: usize = 4;
const u_r_seq: usize = 5;
const u_cast_fx: usize = 6;
const u_w_flying: usize = 7;

const q_idle: u8 = 0;
const q_flying: u8 = 1;
const q_tethered: u8 = 2;
const q_leaping: u8 = 3;

const tag_soul: u8 = 71;
const tag_q_tether: u8 = 72;
const tag_lantern: u8 = 73;
const tag_box_wall: u8 = 74;
const tag_q_leap_tether: u8 = 75;
const tag_w_pull_tether: u8 = 76;

const q_proj_size: f32 = 43.5;
const q_proj_speed: f32 = 1900;
const q_proj_width: f32 = 70;
const q_stun_dur: f32 = 1.5;
const q_knockup_dur: f32 = 0.4;
const q_hit_cd_refund: f32 = 2.0;
const q_leap_speed: f32 = 1800;
const q_hook_marker: f32 = 72.0;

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
    .visual_base = .camille,
    .abilities = .{
        .{
            .name = "死亡判决",
            .desc = "蓄力投出镰刀，命中首个敌人造成100/150/200/250/300(+90%法强)魔法伤害、眩晕1.5秒与击飞0.4秒，并返还2秒冷却。可再次激活冲向目标。",
            .kind = .special,
            .style = .camille_q,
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
            .windup = 0.50,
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
            .style = .camille_e,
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
            .windup = 0.45,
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
        if ((f.kind == .ground_zone or f.kind == .tether) and f.left > 0 and f.owner.eql(owner) and f.tag == tag) return i;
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

fn applyLanternShield(g: *Game, thresh: Entity, dst: Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .src = thresh });
    if (g.w.get(dst, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn landLantern(g: *Game, e: Entity, team: u8, dest: Vec2, shield_amt: f32) void {
    g.fields.clearSlot(g, e, 1);
    const my_pos = c.posOf(g, e);
    if (g.fields.spawnGroundZone(e, team, dest, lantern_radius, lantern_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].slot = 1;
        g.fields.list[idx].tag = tag_lantern;
        g.fields.list[idx].heal = shield_amt;
        const ally = findLanternAlly(g, e, team, dest);
        if (!ally.isNone()) {
            applyLanternShield(g, e, ally, shield_amt, lantern_shield_dur);
            g.fields.list[idx].intercepted = 1;
        }
    }
    g.emit(.{ .area = .{ .p = dest, .dir = c.dirTo(my_pos, dest).angle(), .radius = lantern_radius, .a = &def.abilities[1], .src = e } });
}

fn hasBoxMarker(g: *const Game, dst: Entity, owner: Entity, marker_val: f32) bool {
    const b = g.w.get(dst, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.time > 0 and x.src.eql(owner) and @abs(x.value - marker_val) < 0.25) return true;
    }
    return false;
}

fn clearHookMarker(g: *Game, owner: Entity, dst: Entity) void {
    if (dst.isNone()) return;
    const b = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(owner) and @abs(x.value - q_hook_marker) < 0.25) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) b.settle();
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
        .hit_style = .camille_e,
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
    clearHookMarker(g, e, h.kit.dyn.ent[0]);
    h.kit.dyn.u[u_q_state] = q_idle;
    h.kit.dyn.u[u_cast_fx] = 0;
    h.kit.dyn.u[u_w_flying] = 0;
    h.kit.dyn.ent[0] = .none;
    h.kit.dyn.ent[1] = .none;
    g.fields.clearSlot(g, e, 0);
    g.fields.clearSlot(g, e, 1);
    g.fields.clearSlot(g, e, 3);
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
    const dash_range = tpos.dist(my_pos) + 40;
    const dash_dur = @max(0.12, dash_range / q_leap_speed);
    _ = c.effect.dashUnit(g, e, .{
        .cursor = tpos,
        .range = dash_range,
        .speed = q_leap_speed,
        .wall_mode = .free,
    });
    c.effect.displaceUnit(g, target, my_pos, -120);

    const elapsed = f.dur - f.left;
    h.cd[0] = @max(0.0, f.heal - elapsed);
    h.cd_max[0] = @max(1.0, f.half_width);
    g.fields.clearSlot(g, e, 0);
    h.kit.dyn.u[u_q_state] = q_leaping;
    h.kit.dyn.ent[0] = target;
    if (g.w.get(e, .unit)) |u| {
        if (g.fields.spawnTether(e, target, u.team, my_pos, 1600, dash_dur, 0, .magic)) |lt_idx| {
            g.fields.list[lt_idx].follow_owner = true;
            g.fields.list[lt_idx].resolve_pull = false;
            g.fields.list[lt_idx].slot = 0;
            g.fields.list[lt_idx].tag = tag_q_leap_tether;
        }
    }
    g.emit(.{ .area = .{ .p = my_pos, .dir = tpos.sub(my_pos).angle(), .radius = 110, .a = &def.abilities[0], .src = e, .variant = 1 } });
    return true;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or dst.eql(src) or tu.kind.structure()) return;
    if (h.kit.dyn.u[u_q_state] != q_flying) return;
    const q_ent = h.kit.dyn.ent[0];
    if (q_ent.isNone()) return;
    const q_killed = for (g.w.dead.items) |de| {
        if (de.eql(q_ent)) break true;
    } else false;
    if (!q_killed) return;
    const db = g.w.get(dst, .buffs) orelse return;
    if (!db.has(.stun)) return;

    const u = g.w.get(src, .unit) orelse return;
    const my_pos = c.posOf(g, src);
    _ = c.effect.applyCc(g, src, dst, .knockup, q_knockup_dur, 0);
    c.effect.displaceUnit(g, dst, my_pos, -80);

    const rem_cd = @max(0.0, h.cd[0] - q_hit_cd_refund);
    const full_cd = h.cd_max[0];
    h.kit.dyn.ent[0] = .none;
    if (g.aliveUnit(dst) != null and g.w.get(dst, .health).?.hp > 0) {
        if (g.fields.spawnTether(src, dst, u.team, my_pos, 1450, q_stun_dur + 0.1, 0, .magic)) |t_idx| {
            g.fields.list[t_idx].follow_owner = true;
            g.fields.list[t_idx].resolve_pull = false;
            g.fields.list[t_idx].slot = 0;
            g.fields.list[t_idx].tag = tag_q_tether;
            g.fields.list[t_idx].heal = rem_cd;
            g.fields.list[t_idx].half_width = full_cd;
            db.add(.{ .kind = .stats, .value = q_hook_marker, .time = q_stun_dur + 0.1, .src = src, .stats = .{} });
            h.kit.dyn.u[u_q_state] = q_tethered;
            h.kit.dyn.ent[0] = dst;
            h.cd[0] = 0;
            return;
        }
    }
    h.cd[0] = rem_cd;
    h.kit.dyn.u[u_q_state] = q_idle;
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
            h.kit.dyn.ent[0] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = my_pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = q_proj_speed,
                .range = ctx.spell.def.range,
                .width = q_proj_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = false,
                .ability = &def.abilities[0],
                .color = ctx.spell.def.color,
                .size = q_proj_size,
            });
        },
        1 => {
            // W: 抛物线投掷魂引之灯，至多 950 范围，落地生成 6 秒灯笼区域
            if (h.kit.dyn.u[u_w_flying] == 1 and !h.kit.dyn.ent[1].isNone()) {
                g.w.kill(h.kit.dyn.ent[1]);
            }
            h.kit.dyn.u[u_w_flying] = 0;
            h.kit.dyn.ent[1] = .none;
            g.fields.clearSlot(g, e, 1);

            const delta = ctx.cursor.sub(my_pos);
            const dist = @min(ctx.spell.def.range, delta.len());
            const dest = g.nav.snap(my_pos.add(c.dirTo(my_pos, ctx.cursor).mul(dist)));
            const shield_amt = 50.0 + 20.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + 2.0 * getSouls(h);
            const actual_dist = dest.dist(my_pos);
            if (actual_dist >= 35.0) {
                h.kit.dyn.u[u_w_flying] = 1;
                h.kit.dyn.pt[0] = dest;
                h.kit.dyn.f[0] = shield_amt;
                h.kit.dyn.ent[1] = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = my_pos,
                    .dir = c.dirTo(my_pos, dest),
                    .speed = 1750,
                    .range = actual_dist,
                    .width = 40,
                    .dmg = 0,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 32,
                    .blockable = false,
                    .reflectable = false,
                    .arc_h = 2.1,
                    .no_collide = true,
                });
            } else {
                landLantern(g, e, u.team, dest, shield_amt);
            }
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
            // 视觉扫荡镰刀波：无碰撞快速扫过全长矩形区域
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = 2450,
                .range = e_rect_len,
                .width = e_rect_half_w,
                .dmg = 0,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 64,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
            });
            g.emit(.{ .area = .{ .p = start, .dir = dir.angle(), .radius = e_rect_half_w, .a = ctx.spell.def, .src = e } });
        },
        3 => {
            // R: 五边形幽魂监牢，持续 5 秒
            g.fields.clearSlot(g, e, 3);
            const seq = if (h.kit.dyn.u[u_r_seq] >= 250) @as(u8, 1) else h.kit.dyn.u[u_r_seq] + 1;
            h.kit.dyn.u[u_r_seq] = seq;
            const marker_val = r_marker_base + @as(f32, @floatFromInt(seq));
            const base_ang = (if (g.w.get(e, .pos)) |p| p.face else 0.0) - std.math.pi * 0.5;
            var verts: [5]Vec2 = undefined;
            for (0..5) |i| {
                const ang = base_ang + @as(f32, @floatFromInt(i)) * (2.0 * std.math.pi / 5.0);
                verts[i] = my_pos.add(Vec2.fromAngle(ang).mul(r_radius));
            }
            for (0..5) |i| {
                const a = verts[i];
                const b = verts[(i + 1) % 5];
                const mid = a.add(b).mul(0.5);
                if (g.fields.spawnGroundZone(e, u.team, mid, r_wall_half_w, r_dur, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].slot = 3;
                    g.fields.list[idx].shape = .segment;
                    g.fields.list[idx].p = a;
                    g.fields.list[idx].p2 = b;
                    g.fields.list[idx].half_width = r_wall_half_w;
                    g.fields.list[idx].heal = ctx.dmg;
                    g.fields.list[idx].reflect_mult = marker_val;
                    g.fields.list[idx].tag = tag_box_wall;
                }
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const my_pos = c.posOf(g, e);
    tickEPassive(h);

    // 0. 前摇阶段发地面预警（Q 直线、E 双向矩形、R 五边形圆环）
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (h.kit.dyn.u[u_cast_fx] != h.cast.slot + 1) {
            h.kit.dyn.u[u_cast_fx] = h.cast.slot + 1;
            const dir = c.dirTo(my_pos, h.cast.at);
            const ab = &c.data.hero(h.kind).abilities[h.cast.slot];
            switch (h.cast.slot) {
                0 => g.fx(my_pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t,
                    .radius = ab.range,
                    .width = q_proj_width,
                    .dir = dir.angle(),
                    .to = my_pos.add(dir.mul(ab.range)),
                    .team = u.team,
                    .color = style.vfx_pal.spectral,
                }),
                2 => {
                    const start = my_pos.sub(dir.mul(e_rect_back));
                    g.fx(start, .{
                        .kind = .telegraph_rect,
                        .dur = h.cast.t,
                        .radius = e_rect_len,
                        .width = e_rect_half_w,
                        .dir = dir.angle(),
                        .to = start.add(dir.mul(e_rect_len)),
                        .team = u.team,
                        .color = style.vfx_pal.spectral,
                    });
                },
                3 => g.fx(my_pos, .{
                    .kind = .telegraph_ring,
                    .dur = h.cast.t,
                    .radius = r_radius,
                    .team = u.team,
                    .color = style.vfx_pal.spectral,
                }),
                else => {},
            }
        }
    } else {
        h.kit.dyn.u[u_cast_fx] = 0;
    }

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

    // 2. 飞镰未命中而消散时复位状态；灯笼飞行落地后生成地面灯笼场域
    if (h.kit.dyn.u[u_q_state] == q_flying) {
        const q_ent = h.kit.dyn.ent[0];
        if (q_ent.isNone() or g.w.get(q_ent, .proj) == null) {
            h.kit.dyn.u[u_q_state] = q_idle;
            h.kit.dyn.ent[0] = .none;
        }
    } else if (h.kit.dyn.u[u_q_state] == q_leaping) {
        const mv = g.w.get(e, .mover);
        const dashing = if (mv) |m| m.dash_t > 0 else false;
        const tgt = h.kit.dyn.ent[0];
        const close = !tgt.isNone() and g.aliveUnit(tgt) != null and c.posOf(g, tgt).dist(my_pos) <= 130.0;
        if (!dashing or close or g.aliveUnit(tgt) == null) {
            clearHookMarker(g, e, tgt);
            g.fields.clearSlot(g, e, 0);
            h.kit.dyn.u[u_q_state] = q_idle;
            h.kit.dyn.ent[0] = .none;
        }
    }
    if (h.kit.dyn.u[u_w_flying] == 1) {
        const w_ent = h.kit.dyn.ent[1];
        if (w_ent.isNone() or g.w.get(w_ent, .proj) == null) {
            h.kit.dyn.u[u_w_flying] = 0;
            h.kit.dyn.ent[1] = .none;
            landLantern(g, e, u.team, h.kit.dyn.pt[0], h.kit.dyn.f[0]);
        }
    }

    // 3. 灵魂自动收集、Q 牵引、W 灯笼、R 幽魂墙壁碰撞
    const lantern_idx = findActiveFieldIdx(g, e, tag_lantern);
    const lantern_pos: ?Vec2 = if (lantern_idx) |li| g.fields.list[li].p else null;

    for (&g.fields.list) |*f| {
        if ((f.kind != .ground_zone and f.kind != .tether) or f.left <= 0 or !f.owner.eql(e)) continue;
        switch (f.tag) {
            tag_soul => {
                const near_self = f.p.dist(my_pos) <= soul_collect_range;
                const near_lantern = if (lantern_pos) |lp| f.p.dist(lp) <= lantern_radius else false;
                if (near_self or near_lantern) {
                    addSoul(h);
                    g.fx(f.p, .{ .kind = .burst, .dur = 0.25, .radius = 55, .color = style.vfx_pal.spectral });
                    f.* = .{};
                }
            },
            tag_q_tether => {
                const target_alive = g.aliveUnit(f.target) != null;
                const dist = if (target_alive) c.posOf(g, f.target).dist(my_pos) else 9999.0;
                if (!target_alive or dist > 1450 or f.left <= 0.1 + c.dt * 1.5) {
                    const elapsed = f.dur - f.left;
                    h.cd[0] = @max(0.0, f.heal - elapsed);
                    h.cd_max[0] = @max(1.0, f.half_width);
                    clearHookMarker(g, e, f.target);
                    h.kit.dyn.u[u_q_state] = q_idle;
                    h.kit.dyn.ent[0] = .none;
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
                        applyLanternShield(g, e, ally, f.heal, lantern_shield_dur);
                        f.intercepted = 1;
                    }
                }
                // 友军靠近灯笼中心且距离锤石足够远时触发位移（落地后留 0.22s 展示灯笼光环与锁链）
                if (f.dur - f.left >= 0.22 and my_pos.dist(f.p) > 320) {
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
                                const pull_dist = my_pos.dist(hp_pos);
                                const pull_dur = @max(0.12, pull_dist / lantern_dash_speed);
                                _ = c.effect.dashUnit(g, hr.e, .{
                                    .cursor = my_pos,
                                    .range = pull_dist,
                                    .speed = lantern_dash_speed,
                                    .wall_mode = .free,
                                });
                                if (g.fields.spawnTether(e, hr.e, u.team, f.p, 1600, pull_dur, 0, .magic)) |wt_idx| {
                                    g.fields.list[wt_idx].follow_owner = true;
                                    g.fields.list[wt_idx].resolve_pull = false;
                                    g.fields.list[wt_idx].slot = 1;
                                    g.fields.list[wt_idx].tag = tag_w_pull_tether;
                                }
                                applyLanternShield(g, e, hr.e, f.heal, lantern_shield_dur);
                                applyLanternShield(g, e, e, f.heal, lantern_shield_dur);
                                g.emit(.{ .area = .{ .p = f.p, .dir = my_pos.sub(f.p).angle(), .radius = lantern_pull_radius, .a = &def.abilities[1], .src = e, .variant = 1 } });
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
                    g.emit(.{ .area = .{ .p = ep, .dir = f.p2.sub(f.p).angle(), .radius = 120, .a = &def.abilities[3], .src = e } });
                    f.* = .{};
                    break;
                }
            },
            else => {},
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const a = ctx.a;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        0 => {
            if (ctx.h.kit.dyn.u[u_q_state] == q_tethered) {
                if (dist > 280 and (ehp.hp < ehp.max * 0.65 or my_hp.hp > my_hp.max * 0.5)) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                    return true;
                }
                return false;
            }
            if (dist <= a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.22)) } });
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
    c.runSim(g, 0.10);
    var saw_q_tele = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_tele = true;
    };
    try std.testing.expect(saw_q_tele);
    c.runSim(g, 0.80);

    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(hasBoxMarker(g, foe, me, q_hook_marker));
    try std.testing.expectEqual(q_tethered, h.kit.dyn.u[u_q_state]);
    const t_idx = findActiveFieldIdx(g, me, tag_q_tether).?;
    try std.testing.expectEqual(c.field.Kind.tether, g.fields.list[t_idx].kind);
    try std.testing.expectEqual(@as(u8, 0), g.fields.list[t_idx].slot);

    g.command(me, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(c.posOf(g, me).dist(c.posOf(g, foe)) < 260);
    try std.testing.expectEqual(q_idle, h.kit.dyn.u[u_q_state]);
    try std.testing.expect(!hasBoxMarker(g, foe, me, q_hook_marker));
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

    // W 灯笼抛物线飞行、护盾与拉人
    g.w.get(ally, .health).?.hp = g.w.get(ally, .health).?.max * 0.4;
    g.command(me, .{ .cast = .{ .slot = 1, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[u_w_flying]);
    c.runSim(g, 0.70);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[u_w_flying]);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 0);
    try std.testing.expect(c.posOf(g, ally).dist(c.posOf(g, me)) < 260);

    // E 主动击退与减速
    g.command(me, .stop);
    g.teleport(foe, .{ .x = 6250, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;
    const foe_hp_e = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 2, .at = .{ .x = 6500, .y = 7000 } } });
    c.runSim(g, 0.08);
    var saw_e_tele = false;
    var efq = g.w.query(&.{.fx});
    while (efq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_e_tele = true;
    };
    try std.testing.expect(saw_e_tele);
    c.runSim(g, 0.42);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_e);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // R 五边形幽魂监牢：首次触墙受伤+99%减速，二次触墙仅减速不受伤
    g.command(me, .stop);
    g.teleport(me, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6400, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;
    g.command(me, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.08);
    var saw_r_tele = false;
    var rfq = g.w.query(&.{.fx});
    while (rfq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_r_tele = true;
    };
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 0.50);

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

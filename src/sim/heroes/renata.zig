//! Renata Glasc (The Chem-Baroness): Leverage mark, Handshake Q1/Q2, Bailout W revive, Loyalty Program E, Hostile Takeover R.
const c = @import("common.zig");
const std = c.std;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const effect = c.effect;
const dt = c.dt;

const q_throw_dist: f32 = 275;
const q_splash_radius: f32 = 160;
const w_dur: f32 = 5.0;
const w_burn_dur: f32 = 3.0;
const w_save_hp_frac: f32 = 0.20;
const e_shield_radius: f32 = 220;
const e_shield_dur: f32 = 3.0;
const r_wave_speed: f32 = 700;
const r_wave_range: f32 = 2000;
const r_wave_half_w: f32 = 250;
const tag_q_tether: u8 = 1;
const tag_w_aura: u8 = 2;
const tag_r_wave: u8 = 3;

const w_as = [5]f32{ 0.10, 0.15, 0.20, 0.25, 0.30 };
const w_ms = [5]f32{ 0.10, 0.125, 0.15, 0.175, 0.20 };
const r_berserk_dur = [3]f32{ 1.25, 1.75, 2.25 };

pub const def: data.HeroDef = .{
    .name = "烈娜塔",
    .title = "炼金男爵",
    .role = "辅助 / 法师",
    .lore = "来自祖安的炼金男爵，以化学科技与杠杆交易操控战场生死。",
    .passive = .{ "杠杆", "普攻标记敌人 6 秒造成最大生命值魔法伤害；友军攻击可引爆印记。" },
    .base = .{ .hp = 545, .mp = 350, .hp_regen = 1.1, .mp_regen = 2.3, .ad = 49, .armor = 27, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 550 },
    .per = .{ .hp = 94, .mp = 50, .hp_regen = 0.11, .mp_regen = 0.1, .ad = 3, .armor = 4.7, .mr = 1.3, .as_pct = 0.021 },
    .projectile_speed = 1800,
    .visual_base = .glint,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "握手",
            .desc = "发射钩爪禁锢首名命中敌人 1 秒，可再次施放将其扔向指定方向。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 16,
            .mana = 80,
            .dmg = 80,
            .dmg_per = 45,
            .ap = 0.80,
            .dtype = .magic,
            .range = 900,
            .radius = 70,
            .speed = 1450,
            .windup = 0.25,
            .recover = 0.10,
            .cc = .root,
            .cc_dur = 1.0,
        },
        .{
            .name = "紧急救援",
            .desc = "为友军提供攻速与移速加成；致命伤害后复活并持续燃烧，参与击杀可稳住生机。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 28,
            .cd_per = 1,
            .mana = 80,
            .range = 800,
            .buff_dur = w_dur,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "忠诚计划",
            .desc = "发射化学火箭为自身与友军提供护盾，对敌人造成魔法伤害并减速 30%。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 14,
            .cd_per = 1,
            .mana = 70,
            .dmg = 65,
            .dmg_per = 30,
            .ap = 0.55,
            .dtype = .magic,
            .range = 800,
            .radius = 90,
            .speed = 1450,
            .shield = 50,
            .shield_per = 15,
            .windup = 0.25,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = 2.0,
        },
        .{
            .name = "敌意收购",
            .desc = "释放化学云雾使敌人陷入狂暴，获得 100% 攻速并被迫攻击最近单位。",
            .kind = .special,
            .style = .ult_control,
            .cd = 150,
            .cd_per = 20,
            .mana = 100,
            .range = r_wave_range,
            .radius = r_wave_half_w,
            .speed = r_wave_speed,
            .windup = 0.75,
            .recover = 0.25,
        },
    },
};

fn markDamage(h: *const comp.Hero, st: data.Stats, target_max_hp: f32, target_kind: data.UnitKind) f32 {
    const base_pct = 0.01 + 0.01 * (@as(f32, @floatFromInt(@max(@as(u8, 1), h.level) - 1)) / 17.0);
    const total_pct = base_pct + 0.02 * (st.ap / 100.0);
    const raw = target_max_hp * total_pct;
    return if (target_kind.wild()) @min(raw, 300.0) else raw;
}

fn pickAllyHero(g: *Game, src: Entity, team: u8, cursor: Vec2, range: f32) Entity {
    const src_pos = c.posOf(g, src);
    var best: Entity = src;
    var best_d: f32 = std.math.floatMax(f32);
    for (g.heroes[team]) |fe| {
        if (g.aliveUnit(fe) == null) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(src_pos) > range + 65.0) continue;
        const cd = fp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = fe;
        }
    }
    return best;
}

fn grantShield(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    effect.shieldUnit(g, dst, amount, dur);
    if (g.w.get(dst, .buffs)) |b| {
        for (&b.list) |*bx| {
            if (bx.kind == .shield and bx.src.isNone()) bx.src = src;
        }
    }
}

fn shieldNearbyAllies(g: *Game, src: Entity, team: u8, center: Vec2, radius: f32, amount: f32, skip: Entity) void {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind != .hero) continue;
        if (r.e.eql(skip)) continue;
        if (!c.kits.realmIsolated(g, src, r.e) and r.get(.pos).p.dist(center) <= radius + u.radius) {
            grantShield(g, src, r.e, amount, e_shield_dur);
        }
    }
}

fn clearFieldsByTag(g: *Game, owner: Entity, tag: u8) void {
    for (&g.fields.list) |*f| {
        if (f.kind != .none and f.owner.eql(owner) and f.tag == tag) f.* = .{};
    }
}

fn findFieldByTag(g: *Game, owner: Entity, tag: u8) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind != .none and f.left > 0 and f.owner.eql(owner) and f.tag == tag) return f;
    }
    return null;
}

fn beginZombie(g: *Game, e: Entity, h: *comp.Hero, target: Entity) void {
    const tu = g.w.get(target, .unit) orelse return;
    const thp = g.w.get(target, .health) orelse return;
    tu.alive = true;
    thp.hp = thp.max;
    if (g.w.get(target, .hero)) |th| th.respawn = 0;
    h.kit.dyn.f[3] = 0;
    h.kit.dyn.f[4] = w_burn_dur;
    h.kit.dyn.f[5] = thp.max / w_burn_dur;
    h.kit.dyn.u[1] = @truncate(g.team_kills[c.teamOf(g, e)]);
    const tp = c.posOf(g, target);
    g.emit(.{ .heal = .{ .p = tp, .amount = thp.max } });
    g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 150, .a = &def.abilities[1], .src = e, .variant = 1 } });
}

fn saveZombie(g: *Game, e: Entity, h: *comp.Hero) void {
    const target = h.kit.dyn.ent[3];
    if (g.aliveUnit(target) != null) {
        if (g.w.get(target, .health)) |thp| {
            thp.hp = thp.max * w_save_hp_frac;
            const tp = c.posOf(g, target);
            g.emit(.{ .heal = .{ .p = tp, .amount = thp.hp } });
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 140, .a = &def.abilities[1], .src = e, .variant = 2 } });
        }
    }
    clearFieldsByTag(g, e, tag_w_aura);
    h.kit.dyn.f[4] = 0;
    h.kit.dyn.f[3] = 0;
    h.kit.dyn.ent[3] = .none;
}

fn restoreQCooldown(g: *Game, e: Entity, h: *comp.Hero) void {
    clearFieldsByTag(g, e, tag_q_tether);
    const rem = @max(0.0, h.kit.dyn.f[2] - h.kit.dyn.recast.elapsed);
    h.cd[0] = rem;
    h.kit.dyn.recast.reset();
    h.kit.dyn.ent[2] = .none;
}

fn isBerserkUnit(b: *const comp.Buffs, renata: Entity) bool {
    if (!b.has(.stun) or !b.has(.stats)) return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.src.eql(renata) and x.stats.as_pct >= 0.99 and x.time > 0) return true;
    }
    return false;
}

fn findBerserkVictim(g: *Game, attacker: Entity, attacker_team: u8, from: Vec2) Entity {
    var best_ally: Entity = .none;
    var best_ally_d: f32 = 1200.0;
    var best_any: Entity = .none;
    var best_any_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(attacker)) continue;
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure()) continue;
        const d = r.get(.pos).p.dist(from) - u.radius;
        if (u.team == attacker_team and d < best_ally_d) {
            best_ally_d = d;
            best_ally = r.e;
        }
        if (d < best_any_d) {
            best_any_d = d;
            best_any = r.e;
        }
    }
    return if (!best_ally.isNone()) best_ally else best_any;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (slot == 0 and h.kit.dyn.recast.active()) return 0;
    if (slot == 2) {
        const r = c.rankIdx(h.rank[2], 5);
        return 70.0 + 10.0 * @as(f32, @floatFromInt(r));
    }
    return def.abilities[slot].mana;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 0 or !h.kit.dyn.recast.active()) return false;
    if (g.w.get(e, .buffs)) |b| if (effect.blocksCast(b)) return false;
    const bound = h.kit.dyn.ent[2];
    if (g.aliveUnit(bound) == null) {
        restoreQCooldown(g, e, h);
        return false;
    }
    const bp = c.posOf(g, bound);
    const dir = c.dirTo(bp, cursor);
    const origin = bp.sub(dir.mul(100.0));
    effect.displaceUnit(g, bound, origin, q_throw_dist);
    const rem = @max(0.0, h.kit.dyn.f[2] - h.kit.dyn.recast.elapsed);
    h.cd[0] = rem;
    h.kit.dyn.recast.reset();
    h.kit.dyn.u[6] = 1;
    h.kit.dyn.f[2] = q_throw_dist / 1500.0;
    h.kit.dyn.pt[0] = dir;
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const my_team = c.teamOf(g, e);
    const p = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            const proj = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, 1450, 900, 70, false);
            h.kit.dyn.ent[1] = proj;
            h.kit.dyn.pt[0] = c.posOf(g, proj);
            h.kit.dyn.u[0] = 1;
        },
        1 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const target = pickAllyHero(g, e, my_team, ctx.cursor, 800);
            if (g.w.get(target, .buffs)) |tb| {
                tb.add(.{ .kind = .stats, .value = 1, .time = w_dur, .stats = .{ .as_pct = w_as[r] }, .src = e });
                tb.add(.{ .kind = .ms, .value = w_ms[r], .time = w_dur, .src = e });
            }
            h.kit.dyn.ent[3] = target;
            h.kit.dyn.f[3] = w_dur;
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.u[1] = @truncate(g.team_kills[my_team]);
            const tp = c.posOf(g, target);
            clearFieldsByTag(g, e, tag_w_aura);
            if (g.fields.spawnGroundZone(e, my_team, tp, 115.0, w_dur + 0.5, 0, 0, .magic)) |w_idx| {
                g.fields.list[w_idx].slot = 1;
                g.fields.list[w_idx].tag = tag_w_aura;
                g.fields.list[w_idx].target = target;
            }
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 125, .a = &def.abilities[1], .src = e } });
        },
        2 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const shield_amt = 50.0 + 15.0 * @as(f32, @floatFromInt(r)) + 0.50 * ctx.stats.ap;
            grantShield(g, e, e, shield_amt, e_shield_dur);
            shieldNearbyAllies(g, e, my_team, p, e_shield_radius, shield_amt, e);

            const d = ctx.cursor.sub(p);
            const dist = @min(800.0, d.len());
            const fly_len = @max(60.0, dist);
            const dir = c.dirTo(p, ctx.cursor);
            const dest = p.add(dir.mul(dist));
            const main_proj = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, 1450, fly_len, 90, true);
            if (dist >= 80.0) {
                if (g.w.get(main_proj, .proj)) |pr| pr.vfx_variant = 1;
                const perp = Vec2.init(-dir.y, dir.x);
                const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
                const base_s = p.add(dir.mul(rad));
                const fly_dur = @max(0.05, dist / 1450.0);
                for ([_]f32{ 48.0, -48.0 }) |side| {
                    const sp = base_s.add(perp.mul(side));
                    const s_delta = dest.sub(sp);
                    const s_len = @max(40.0, s_delta.len());
                    _ = c.projectile.spawnLinear(g, .{
                        .src = e,
                        .team = my_team,
                        .start = sp,
                        .dir = s_delta.mul(1.0 / s_len),
                        .speed = s_len / fly_dur,
                        .range = s_len,
                        .width = 40,
                        .dmg = 0,
                        .dtype = .magic,
                        .ability = ctx.spell.def,
                        .color = ctx.spell.def.color,
                        .blockable = false,
                        .reflectable = false,
                        .no_collide = true,
                        .vfx_variant = 0,
                    });
                }
            }
            h.kit.dyn.u[4] = 1;
            h.kit.dyn.pt[3] = dest;
            h.kit.dyn.f[7] = dist / 1450.0;
            h.kit.dyn.f[8] = shield_amt;
            h.kit.dyn.f[9] = ctx.dmg;
            h.kit.dyn.f[10] = p.x;
            h.kit.dyn.f[11] = p.y;
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            h.kit.dyn.pt[1] = p;
            h.kit.dyn.pt[2] = dir;
            h.kit.dyn.f[6] = r_wave_range;
            h.kit.dyn.u[2] = 1;
            h.kit.dyn.u[5] = 0;
            clearFieldsByTag(g, e, tag_r_wave);
            if (g.fields.spawnGroundZone(e, my_team, p, r_wave_half_w, r_wave_range / r_wave_speed + 0.3, 0, 0, .magic)) |r_idx| {
                g.fields.list[r_idx].slot = 3;
                g.fields.list[r_idx].tag = tag_r_wave;
            }
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!tu.alive or tu.kind.structure()) return;
    const st = g.w.get(src, .stats) orelse return;

    // Passive: Leverage mark on basic attack
    if (flags.basic) {
        const already_marked = h.kit.dyn.ent[0].eql(dst) and h.kit.dyn.f[0] > 0;
        if (!already_marked) {
            if (g.w.get(dst, .health)) |dhp| {
                const dmg = markDamage(h, st.*, dhp.max, tu.kind);
                g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .glint_q });
                h.kit.dyn.ent[0] = dst;
                h.kit.dyn.f[0] = 6.0;
                h.kit.dyn.f[1] = dhp.last_hit;
            }
        }
    }

    // Q1 Handshake hit detection -> open 1s Q2 recast window & persistent 3D tether
    if (flags.ability and h.kit.dyn.u[0] == 1) {
        if (c.posOf(g, dst).dist(h.kit.dyn.pt[0]) <= 220.0) {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.ent[2] = dst;
            h.kit.dyn.f[2] = h.cd[0];
            h.cd[0] = 0;
            h.kit.dyn.recast.arm(h.kit.dyn.f[2], 1.0, 2);
            clearFieldsByTag(g, src, tag_q_tether);
            if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), 1200.0, 1.5, 0, .magic)) |t_idx| {
                g.fields.list[t_idx].slot = 0;
                g.fields.list[t_idx].tag = tag_q_tether;
            }
        }
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = dealt;
    _ = dtype;
    if (h.kit.dyn.f[3] > 0 and h.kit.dyn.ent[3].eql(e) and h.kit.dyn.f[4] <= 0) {
        const hp = g.w.get(e, .health) orelse return;
        if (hp.hp <= 0) {
            _ = max_hp;
            beginZombie(g, e, h, e);
        }
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.f[3] > 0 and h.kit.dyn.ent[3].eql(e) and h.kit.dyn.f[4] <= 0) {
        beginZombie(g, e, h, e);
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    if (h.kit.dyn.f[4] > 0) saveZombie(g, killer, h);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const my_team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const st = g.w.get(e, .stats).?.*;

    // 0. Windup telegraphs for Q, E, and R
    if (h.cast.slot == 0 or h.cast.slot == 2 or h.cast.slot == 3) {
        if (h.kit.dyn.u[3] == 0 and h.cast.t > 0) {
            h.kit.dyn.u[3] = 1;
            const dir = c.dirTo(my_pos, h.cast.at);
            const tel_col = data.hero(h.kind).color;
            switch (h.cast.slot) {
                0 => g.fx(my_pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + dt,
                    .radius = 900,
                    .width = 70,
                    .dir = dir.angle(),
                    .to = my_pos.add(dir.mul(900)),
                    .team = my_team,
                    .color = tel_col,
                }),
                2 => {
                    const dist = @min(800.0, h.cast.at.sub(my_pos).len());
                    const fly_len = @max(60.0, dist);
                    const dest = my_pos.add(dir.mul(dist));
                    g.fx(my_pos, .{
                        .kind = .telegraph_rect,
                        .dur = h.cast.t + dt,
                        .radius = fly_len,
                        .width = 90,
                        .dir = dir.angle(),
                        .to = my_pos.add(dir.mul(fly_len)),
                        .team = my_team,
                        .color = tel_col,
                    });
                    g.fx(dest, .{
                        .kind = .telegraph_ring,
                        .dur = h.cast.t + dt,
                        .radius = e_shield_radius,
                        .inner = 90,
                        .team = my_team,
                        .color = tel_col,
                    });
                },
                3 => g.fx(my_pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + dt,
                    .radius = r_wave_range,
                    .width = r_wave_half_w,
                    .dir = dir.angle(),
                    .to = my_pos.add(dir.mul(r_wave_range)),
                    .team = my_team,
                    .color = tel_col,
                }),
                else => {},
            }
        }
    } else {
        h.kit.dyn.u[3] = 0;
    }

    // 1. Passive Leverage mark tracking & ally detonation
    if (!h.kit.dyn.ent[0].isNone()) {
        const mt = h.kit.dyn.ent[0];
        h.kit.dyn.f[0] = @max(0.0, h.kit.dyn.f[0] - dt);
        if (h.kit.dyn.f[0] <= 0 or g.aliveUnit(mt) == null) {
            h.kit.dyn.ent[0] = .none;
            h.kit.dyn.f[0] = 0;
        } else if (g.w.get(mt, .health)) |mhp| {
            if (mhp.last_hit > h.kit.dyn.f[1]) {
                h.kit.dyn.f[1] = mhp.last_hit;
                const lsrc = mhp.last_src;
                if (!lsrc.isNone() and !lsrc.eql(e) and c.teamOf(g, lsrc) == my_team) {
                    const mu = g.w.get(mt, .unit).?;
                    const dmg = markDamage(h, st, mhp.max, mu.kind);
                    g.hit(.{ .src = e, .dst = mt, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .glint_q });
                    h.kit.dyn.ent[0] = .none;
                    h.kit.dyn.f[0] = 0;
                }
            }
        }
    }

    // 2. Q1 projectile tracking, persistent 3D tether & Q2 recast window expiry
    if (h.kit.dyn.u[0] == 1) {
        const pe = h.kit.dyn.ent[1];
        if (!pe.isNone() and g.w.get(pe, .proj) != null) {
            h.kit.dyn.pt[0] = c.posOf(g, pe);
        } else {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.ent[1] = .none;
        }
    }
    if (h.kit.dyn.u[6] == 1) {
        const bound = h.kit.dyn.ent[2];
        const active_dash = if (g.aliveUnit(bound) != null) (if (g.w.get(bound, .mover)) |bm| bm.dash_t > 0 else false) else false;
        h.kit.dyn.f[2] -= dt;
        if (h.kit.dyn.f[2] <= 0 or !active_dash or g.aliveUnit(bound) == null) {
            h.kit.dyn.u[6] = 0;
            const land_p = if (g.w.get(bound, .pos)) |bp| bp.p else my_pos;
            const hits = effect.queryCircle(g, e, my_team, land_p, q_splash_radius, .{ .exclude = bound });
            if (hits.len > 0) {
                if (g.aliveUnit(bound) != null) _ = effect.applyCc(g, e, bound, .stun, 0.5, 0);
                const q_dmg = c.spellbook.resolveSlot(h, 0).def.damage(h.rank[0], st);
                _ = c.strikeList(g, e, hits, &def.abilities[0], q_dmg, .stun, 0.5, 0);
            }
            g.emit(.{ .area = .{ .p = land_p, .dir = h.kit.dyn.pt[0].angle(), .radius = q_splash_radius, .a = &def.abilities[0], .src = e } });
            h.kit.dyn.ent[2] = .none;
            clearFieldsByTag(g, e, tag_q_tether);
        } else if (findFieldByTag(g, e, tag_q_tether)) |tf| {
            tf.p = my_pos;
            tf.left = @max(tf.left, 0.5);
        }
    } else if (h.kit.dyn.recast.active()) {
        if (g.aliveUnit(h.kit.dyn.ent[2]) == null) {
            restoreQCooldown(g, e, h);
        } else if (h.kit.dyn.recast.tick(dt)) |_| {
            restoreQCooldown(g, e, h);
        } else if (findFieldByTag(g, e, tag_q_tether)) |tf| {
            tf.p = my_pos;
            tf.left = @max(tf.left, 0.5);
        }
    } else {
        clearFieldsByTag(g, e, tag_q_tether);
    }

    // 3. W Bailout buff / ally death interception / zombie burn + aura tracking
    if (h.kit.dyn.f[3] > 0) {
        h.kit.dyn.f[3] = @max(0.0, h.kit.dyn.f[3] - dt);
        const wt = h.kit.dyn.ent[3];
        if (!wt.isNone()) {
            if (g.w.get(wt, .unit)) |wu| {
                if (!wu.alive) beginZombie(g, e, h, wt);
            } else {
                h.kit.dyn.f[3] = 0;
                h.kit.dyn.ent[3] = .none;
            }
        }
        if (h.kit.dyn.f[3] <= 0 and h.kit.dyn.f[4] <= 0) {
            h.kit.dyn.ent[3] = .none;
        }
    }
    if (h.kit.dyn.f[4] > 0) {
        const wt = h.kit.dyn.ent[3];
        if (g.team_kills[my_team] > h.kit.dyn.u[1]) {
            saveZombie(g, e, h);
        } else if (g.aliveUnit(wt) == null) {
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.ent[3] = .none;
        } else {
            h.kit.dyn.f[4] -= dt;
            if (g.w.get(wt, .health)) |whp| {
                whp.hp -= h.kit.dyn.f[5] * dt;
                if (whp.hp <= 0 or h.kit.dyn.f[4] <= 0) {
                    whp.hp = 0;
                    const wt_team = c.teamOf(g, wt);
                    const killer = if (!whp.last_src.isNone() and c.teamOf(g, whp.last_src) != wt_team)
                        whp.last_src
                    else
                        g.heroes[1 - wt_team][0];
                    g.hit(.{ .src = killer, .dst = wt, .amount = 99999.0, .dtype = .true_damage, .flags = .{ .proc = true } });
                    h.kit.dyn.f[4] = 0;
                    h.kit.dyn.ent[3] = .none;
                }
            }
        }
    }
    if ((h.kit.dyn.f[3] > 0 or h.kit.dyn.f[4] > 0) and !h.kit.dyn.ent[3].isNone() and g.aliveUnit(h.kit.dyn.ent[3]) != null) {
        if (findFieldByTag(g, e, tag_w_aura)) |wf| {
            wf.p = c.posOf(g, h.kit.dyn.ent[3]);
            wf.left = @max(wf.left, 0.5);
        }
    } else {
        clearFieldsByTag(g, e, tag_w_aura);
    }

    // 3b. E rocket arrival detonation at target destination
    if (h.kit.dyn.u[4] == 1) {
        h.kit.dyn.f[7] -= dt;
        if (h.kit.dyn.f[7] <= 0) {
            h.kit.dyn.u[4] = 0;
            const start = Vec2{ .x = h.kit.dyn.f[10], .y = h.kit.dyn.f[11] };
            const dest = h.kit.dyn.pt[3];
            const dir_ang = c.dirTo(start, dest).angle();
            if (dest.dist(start) > e_shield_radius) {
                shieldNearbyAllies(g, e, my_team, dest, e_shield_radius, h.kit.dyn.f[8], e);
            }
            const hits = effect.queryCircle(g, e, my_team, dest, e_shield_radius, .{});
            for (hits.slice()) |tgt| {
                const tu = g.w.get(tgt, .unit) orelse continue;
                if (Vec2.segDist(c.posOf(g, tgt), start, dest) <= 90.0 + tu.radius) continue;
                c.abilities.strike(g, e, tgt, &def.abilities[2], h.kit.dyn.f[9]);
            }
            g.emit(.{ .area = .{ .p = dest, .dir = dir_ang, .radius = e_shield_radius, .a = &def.abilities[2], .src = e } });
        }
    }

    // 4. R chemical wave sweep & moving field
    if (h.kit.dyn.u[2] == 1) {
        const step_dist = @min(h.kit.dyn.f[6], r_wave_speed * dt);
        const cur_p = h.kit.dyn.pt[1];
        const dir = h.kit.dyn.pt[2];
        const next_p = cur_p.add(dir.mul(step_dist));
        if (g.fields.checkProjectile(my_team, cur_p, next_p, r_wave_half_w)) |hit| {
            if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                h.kit.dyn.u[2] = 0;
                h.kit.dyn.f[6] = 0;
                clearFieldsByTag(g, e, tag_r_wave);
            }
        }
        if (h.kit.dyn.u[2] == 1) {
            const dur = r_berserk_dur[c.rankIdx(h.rank[3], 3)];
            const targets = effect.queryRect(g, e, my_team, cur_p, dir.angle(), step_dist + 40.0, r_wave_half_w, .{});
            for (targets.slice()) |tgt| {
                const tb = g.w.get(tgt, .buffs) orelse continue;
                if (isBerserkUnit(tb, e)) continue;
                if (effect.applyCc(g, e, tgt, .stun, dur, 0)) {
                    tb.add(.{ .kind = .stats, .value = 1, .time = dur, .stats = .{ .as_pct = 1.0 }, .src = e });
                    g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = dir.angle(), .radius = 130, .a = &def.abilities[3], .src = e } });
                }
            }
            h.kit.dyn.pt[1] = next_p;
            h.kit.dyn.f[6] -= step_dist;
            if (h.kit.dyn.f[6] <= 0) {
                h.kit.dyn.u[2] = 0;
                clearFieldsByTag(g, e, tag_r_wave);
            } else {
                h.kit.dyn.u[5] +%= 1;
                if (h.kit.dyn.u[5] % 3 == 1) {
                    g.emit(.{ .area = .{ .p = next_p, .dir = dir.angle(), .radius = r_wave_half_w, .a = &def.abilities[3], .src = e, .variant = 1 } });
                }
                if (findFieldByTag(g, e, tag_r_wave)) |rf| {
                    rf.p = next_p;
                    rf.left = @max(rf.left, 0.25);
                }
            }
        }
    } else {
        clearFieldsByTag(g, e, tag_r_wave);
    }

    // 5. Berserk enemy unit AI override: walk toward & attack nearest unit at +100% AS
    var bq = g.w.query(&.{ .unit, .pos, .health, .stats, .buffs });
    while (bq.next()) |r| {
        const bu = r.get(.unit);
        if (!bu.alive or bu.team == my_team or bu.kind.structure()) continue;
        if (!isBerserkUnit(r.get(.buffs), e)) continue;
        const bpos = r.get(.pos);
        const bst = r.get(.stats).*;
        const victim = findBerserkVictim(g, r.e, bu.team, bpos.p);
        if (victim.isNone()) continue;
        const vp = c.posOf(g, victim);
        const vu = g.w.get(victim, .unit).?;
        const bdir = c.dirTo(bpos.p, vp);
        bpos.face = bdir.angle();
        const reach = bst.range + bu.radius + vu.radius;
        if (bpos.p.dist(vp) > reach) {
            bpos.p = c.kits.clampPos(g, r.e, g.nav.snap(bpos.p.add(bdir.mul(bst.ms * dt))));
        } else if (g.w.get(r.e, .attack)) |bat| {
            bat.cd -= dt;
            if (bat.cd <= 0) {
                bat.cd = bst.attackPeriod();
                bat.anim = 1.0;
                const hit_src = if (vu.team != my_team) e else r.e;
                g.hit(.{ .src = hit_src, .dst = victim, .amount = bst.ad, .dtype = .physical, .flags = .{ .basic = true, .proc = true } });
            }
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (slot == 0 and h.kit.dyn.recast.active()) {
        g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
        return true;
    }
    if (slot == 1) {
        const hp = g.w.get(e, .health) orelse return false;
        if (dist <= st.range + 200.0 and (hp.hp < hp.max * 0.55 or ehp.hp < ehp.max * 0.55)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        }
        return false;
    }
    if (slot == 3) {
        if (dist <= 1600.0 and ehp.hp < ehp.max * 0.85) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.25)) } });
            return true;
        }
        return false;
    }
    if (dist <= a.range * 0.9) {
        g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.2)) } });
        return true;
    }
    return false;
}

test "renata Q1 roots and Q2 throws enemy" {
    const g = try c.testDuel(.renata);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const before_hp = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_q_telegraph = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);

    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .health).?.hp < before_hp);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expect(h.kit.dyn.recast.active());
    try std.testing.expect(findFieldByTag(g, e, tag_q_tether) != null);

    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7500 } } });
    c.runSim(g, 0.3);
    try std.testing.expect(c.posOf(g, foe).y > 7050.0);
    try std.testing.expect(findFieldByTag(g, e, tag_q_tether) == null);
    try std.testing.expect(h.cd[0] > 5.0);
}

test "renata passive mark detonates on ally basic attack" {
    const g = try c.testDuel(.renata);
    defer g.destroy();
    const e = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.teleport(ally, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;

    g.command(e, .{ .attack = foe });
    c.runSim(g, 0.8);
    g.command(e, .stop);
    try std.testing.expect(h.kit.dyn.ent[0].eql(foe));
    try std.testing.expect(h.kit.dyn.f[0] > 0);

    const before_ally_hp = g.w.get(foe, .health).?.hp;
    g.command(ally, .{ .attack = foe });
    c.runSim(g, 1.0);
    g.command(ally, .stop);
    try std.testing.expect(g.w.get(foe, .health).?.hp < before_ally_hp);
    try std.testing.expect(h.kit.dyn.ent[0].isNone());
}

test "renata W revives on lethal damage and burns down" {
    const g = try c.testDuel(.renata);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, e) } });
    c.runSim(g, 0.3);
    try std.testing.expect(g.w.get(e, .stats).?.as_pct >= 0.29);
    try std.testing.expect(h.kit.dyn.f[3] > 0);
    try std.testing.expect(findFieldByTag(g, e, tag_w_aura) != null);

    g.hit(.{ .src = foe, .dst = e, .amount = 99999.0, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.15);
    try std.testing.expect(g.aliveUnit(e) != null);
    try std.testing.expect(h.kit.dyn.f[4] > 0);

    c.runSim(g, 3.2);
    try std.testing.expect(g.aliveUnit(e) == null);
}

test "renata E shields self and damages/slows enemy" {
    const g = try c.testDuel(.renata);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.teleport(foe2, .{ .x = 6750, .y = 7180 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const before_hp = g.w.get(foe, .health).?.hp;
    const before_hp2 = g.w.get(foe2, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_e_ring = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
        saw_e_ring = true;
    };
    try std.testing.expect(saw_e_ring);

    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(e, .health).?.shield > 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < before_hp);
    try std.testing.expect(g.w.get(foe2, .health).?.hp < before_hp2);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "renata R berserks enemy with +100% AS" {
    const g = try c.testDuel(.renata);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const base_as = g.w.get(foe, .stats).?.as_pct;
    g.command(e, .{ .cast = .{ .slot = 3, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.50);
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.stun));

    c.runSim(g, 0.90);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .stats).?.as_pct >= base_as + 0.99);
}

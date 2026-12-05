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
            .windup = 0.50,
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

fn shieldNearbyAllies(g: *Game, src: Entity, team: u8, center: Vec2, radius: f32, amount: f32, skip: Entity) void {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind != .hero) continue;
        if (r.e.eql(skip)) continue;
        if (!c.kits.realmIsolated(g, src, r.e) and r.get(.pos).p.dist(center) <= radius + u.radius) {
            effect.shieldUnit(g, r.e, amount, e_shield_dur);
        }
    }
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
    g.emit(.{ .heal = .{ .p = c.posOf(g, target), .amount = thp.max } });
    g.fx(c.posOf(g, target), .{ .kind = .ring, .dur = 0.5, .radius = 120, .color = data.hero(h.kind).color });
}

fn saveZombie(g: *Game, h: *comp.Hero) void {
    const target = h.kit.dyn.ent[3];
    if (g.aliveUnit(target) != null) {
        if (g.w.get(target, .health)) |thp| {
            thp.hp = thp.max * w_save_hp_frac;
            g.emit(.{ .heal = .{ .p = c.posOf(g, target), .amount = thp.hp } });
        }
    }
    h.kit.dyn.f[4] = 0;
    h.kit.dyn.f[3] = 0;
    h.kit.dyn.ent[3] = .none;
}

fn restoreQCooldown(h: *comp.Hero) void {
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
        restoreQCooldown(h);
        return false;
    }
    const bp = c.posOf(g, bound);
    const dir = c.dirTo(bp, cursor);
    const origin = bp.sub(dir.mul(100.0));
    effect.displaceUnit(g, bound, origin, q_throw_dist);
    const dest = bp.add(dir.mul(q_throw_dist));
    const hits = effect.queryCircle(g, e, c.teamOf(g, e), dest, q_splash_radius, .{ .exclude = bound });
    if (hits.len > 0) {
        _ = effect.applyCc(g, e, bound, .stun, 0.5, 0);
        const st = g.w.get(e, .stats).?.*;
        const q_dmg = c.spellbook.resolveSlot(h, 0).def.damage(h.rank[0], st);
        _ = c.strikeList(g, e, hits, &def.abilities[0], q_dmg, .stun, 0.5, 0);
    }
    g.fx(dest, .{ .kind = .burst, .dur = 0.3, .radius = q_splash_radius, .color = def.abilities[0].color });
    restoreQCooldown(h);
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
            g.fx(c.posOf(g, target), .{ .kind = .ring, .dur = 0.4, .radius = 120, .color = ctx.spell.def.color });
        },
        2 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const shield_amt = 50.0 + 15.0 * @as(f32, @floatFromInt(r)) + 0.50 * ctx.stats.ap;
            effect.shieldUnit(g, e, shield_amt, e_shield_dur);
            shieldNearbyAllies(g, e, my_team, p, e_shield_radius, shield_amt, e);

            const d = ctx.cursor.sub(p);
            const dist = @min(800.0, d.len());
            const dir = c.dirTo(p, ctx.cursor);
            const dest = p.add(dir.mul(dist));
            if (dest.dist(p) > e_shield_radius) {
                shieldNearbyAllies(g, e, my_team, dest, e_shield_radius, shield_amt, e);
            }
            _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, 1450, 800, 90, true);
            g.fx(dest, .{ .kind = .burst, .dur = 0.35, .radius = e_shield_radius, .color = ctx.spell.def.color });
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            h.kit.dyn.pt[1] = p;
            h.kit.dyn.pt[2] = dir;
            h.kit.dyn.f[6] = r_wave_range;
            h.kit.dyn.u[2] = 1;
            g.fx(p, .{ .kind = .beam, .dur = 0.6, .radius = r_wave_range, .width = r_wave_half_w, .dir = dir.angle(), .color = ctx.spell.def.color, .to = p.add(dir.mul(r_wave_range)) });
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

    // Q1 Handshake hit detection -> open 1s Q2 recast window
    if (flags.ability and h.kit.dyn.u[0] == 1) {
        if (c.posOf(g, dst).dist(h.kit.dyn.pt[0]) <= 220.0) {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.ent[2] = dst;
            h.kit.dyn.f[2] = h.cd[0];
            h.cd[0] = 0;
            h.kit.dyn.recast.arm(h.kit.dyn.f[2], 1.0, 2);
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
    if (h.kit.dyn.f[4] > 0) saveZombie(g, h);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const my_team = c.teamOf(g, e);
    const st = g.w.get(e, .stats).?.*;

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

    // 2. Q1 projectile tracking & Q2 recast window expiry
    if (h.kit.dyn.u[0] == 1) {
        const pe = h.kit.dyn.ent[1];
        if (!pe.isNone() and g.w.get(pe, .proj) != null) {
            h.kit.dyn.pt[0] = c.posOf(g, pe);
        } else {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.ent[1] = .none;
        }
    }
    if (h.kit.dyn.recast.active()) {
        if (g.aliveUnit(h.kit.dyn.ent[2]) == null) {
            restoreQCooldown(h);
        } else if (h.kit.dyn.recast.tick(dt)) |_| {
            restoreQCooldown(h);
        }
    }

    // 3. W Bailout buff / ally death interception / zombie burn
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
            saveZombie(g, h);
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

    // 4. R chemical wave sweep
    if (h.kit.dyn.u[2] == 1) {
        const step_dist = @min(h.kit.dyn.f[6], r_wave_speed * dt);
        const cur_p = h.kit.dyn.pt[1];
        const dir = h.kit.dyn.pt[2];
        const next_p = cur_p.add(dir.mul(step_dist));
        if (g.fields.checkProjectile(my_team, cur_p, next_p, r_wave_half_w)) |hit| {
            if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                h.kit.dyn.u[2] = 0;
                h.kit.dyn.f[6] = 0;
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
                }
            }
            h.kit.dyn.pt[1] = next_p;
            h.kit.dyn.f[6] -= step_dist;
            if (h.kit.dyn.f[6] <= 0) h.kit.dyn.u[2] = 0;
        }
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
    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(foe, .health).?.hp < before_hp);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expect(h.kit.dyn.recast.active());

    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7500 } } });
    c.runSim(g, 0.3);
    try std.testing.expect(c.posOf(g, foe).y > 7050.0);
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
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const before_hp = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(e, .health).?.shield > 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < before_hp);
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
    c.runSim(g, 1.2);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .stats).?.as_pct >= base_as + 0.99);
}

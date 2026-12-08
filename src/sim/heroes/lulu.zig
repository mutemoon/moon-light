//! Lulu — The Fae Sorceress: enchanter mage with Pix 3-bolt passive, Q dual Glitterlance, W Whimsy polymorph/haste, E shield/damage Pix tether, and R Wild Growth.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const slot_q: u8 = 0;
const slot_w: u8 = 1;
const slot_e: u8 = 2;
const slot_r: u8 = 3;

const idx_pix_prev_anim: usize = 0;
const idx_pix_away: usize = 1;
const idx_e_shield_on: usize = 2;

const idx_w_proj: usize = 0;
const idx_w_tgt: usize = 1;
const idx_w_poly_dur: usize = 0;
const idx_w_last_dist: usize = 1;

const pix_bolt_speed: f32 = 1600.0;
const q_range: f32 = 950.0;
const q_speed: f32 = 1450.0;
const q_width: f32 = 55.0;
const q_slow_amt: f32 = 0.80;
const q_slow_dur: f32 = 2.0;

const w_range: f32 = 650.0;
const w_proj_speed: f32 = 2250.0;
const w_ally_base_dur: f32 = 3.0;
const w_ally_ms_pct: f32 = 0.25;

const e_range: f32 = 650.0;
const e_shield_dur: f32 = 2.5;
const e_pix_ally_dur: f32 = 6.0;
const e_pix_enemy_dur: f32 = 4.0;

const r_range: f32 = 900.0;
const r_aura_radius: f32 = 400.0;
const r_dur: f32 = 7.0;
const r_knockup_dur: f32 = 1.0;
const r_size_mult: f32 = 1.35;

const tag_pix_host: u8 = 21;
const tag_wild_growth: u8 = 22;
const r_growth_mark_val: f32 = 77.0;

pub const def: c.data.HeroDef = .{
    .name = "璐璐",
    .title = "仙灵女巫",
    .role = "辅助 / 法师",
    .lore = "约德尔人仙灵女巫，与小精灵皮克斯同行，以幻化之术护佑同伴并捉弄来犯之敌。",
    .passive = .{ "皮克斯", "小精灵皮克斯随行协助普攻，每次普攻额外发射 3 发魔法螺栓，每发造成 5–43(+5%法强)魔法伤害。" },
    .base = .{
        .hp = 595,
        .mp = 350,
        .hp_regen = 1.2,
        .mp_regen = 2.2,
        .ad = 47,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 88,
        .mp = 55,
        .hp_regen = 0.11,
        .mp_regen = 0.16,
        .ad = 2.6,
        .armor = 4.9,
        .mr = 1.3,
        .as_pct = 0.0225,
    },
    .projectile_speed = 1450,
    .visual_base = .ash,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "闪光之矛",
            .desc = "璐璐与皮克斯各自射出魔法螺栓，造成 60/95/130/165/200(+50%法强)魔法伤害并减速 80%。",
            .kind = .special,
            .style = .glint_q,
            .cd = 7,
            .mana = 50,
            .dmg = 60,
            .dmg_per = 35,
            .ap = 0.50,
            .dtype = .magic,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .pierce = true,
            .cc = .slow,
            .cc_amt = q_slow_amt,
            .cc_dur = q_slow_dur,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "奇思妙想",
            .desc = "对友军施放提升 20–30% 攻速与 25% 移速；对敌人施放使其变形 1.2–2 秒。",
            .kind = .special,
            .style = .glint_w,
            .cd = 18,
            .mana = 65,
            .range = w_range,
            .windup = 0.18,
            .recover = 0.1,
        },
        .{
            .name = "帮助，皮克斯！",
            .desc = "将皮克斯派往目标：护盾友军或对敌人造成 70/110/150/190/230(+50%法强)魔法伤害。",
            .kind = .special,
            .style = .glint_e,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 0.50,
            .dtype = .magic,
            .range = e_range,
            .windup = 0.10,
            .recover = 0.1,
        },
        .{
            .name = "野性生长",
            .desc = "增大自身或友军体型并获得 275/425/575(+55%法强)额外生命值，击飞附近敌人 1 秒并减速 30–60%。",
            .kind = .special,
            .style = .glint_r,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .range = r_range,
            .radius = r_aura_radius,
            .windup = 0.10,
            .recover = 0.1,
        },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    const r: f32 = @floatFromInt(sp.rank -| 1);
    return switch (slot) {
        slot_q => 50.0 + 5.0 * r,
        slot_e => 60.0 + 5.0 * r,
        else => sp.def.mana,
    };
}

fn findPixField(g: *Game, owner: Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag_pix_host) return f;
    }
    return null;
}

fn clearPixField(g: *Game, owner: Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(owner) and f.tag == tag_pix_host) f.* = .{};
    }
}

fn pixHost(g: *Game, lulu: Entity) Entity {
    if (findPixField(g, lulu)) |f| {
        if (g.aliveUnit(f.target) != null) return f.target;
    }
    return lulu;
}

fn pixBoltDamage(g: *const Game, lulu: Entity, h: *const c.comp.Hero) f32 {
    const ap: f32 = if (g.w.get(lulu, .stats)) |st| st.ap else 0;
    return c.effect.levelLerp(h.level, 5.0, 43.0) + 0.05 * ap;
}

fn firePixVolley(g: *Game, lulu: Entity, host: Entity, target: Entity) void {
    const h = g.w.get(lulu, .hero) orelse return;
    const tu = g.aliveUnit(target) orelse return;
    if (tu.kind.structure()) return;
    const team = c.teamOf(g, lulu);
    if (tu.team == team) return;

    const host_pos = c.posOf(g, host);
    const dir = c.dirTo(host_pos, c.posOf(g, target));
    const perp = Vec2.init(-dir.y, dir.x);
    const bolt_dmg = pixBoltDamage(g, lulu, h);
    const offsets = [_]f32{ -22.0, 0.0, 22.0 };
    for (offsets) |off| {
        _ = c.projectile.spawnHoming(g, .{
            .src = lulu,
            .team = team,
            .start = host_pos.add(perp.mul(off)),
            .target = target,
            .speed = pix_bolt_speed,
            .dmg = bolt_dmg,
            .dtype = .magic,
            .flags = .{ .proc = true },
            .color = def.color,
            .size = 14,
            .vfx_slot = slot_e,
            .vfx_variant = 1,
        });
    }
}

fn shieldAllyWithSrc(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .dur = dur, .src = src });
    if (g.w.get(dst, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn selectDualTarget(g: *Game, lulu: Entity, cursor: Vec2, range: f32) struct { ally: Entity, enemy: Entity } {
    const team = c.teamOf(g, lulu);
    const my_pos = c.posOf(g, lulu);

    var best_ally: Entity = .none;
    var best_ally_d: f32 = 240.0;
    var aq = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (aq.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team) continue;
        if (c.kits.realmIsolated(g, lulu, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) > range + u.radius) continue;
        const dc = p.dist(cursor);
        if (dc < best_ally_d) {
            best_ally_d = dc;
            best_ally = r.e;
        }
    }

    var best_enemy: Entity = .none;
    var best_enemy_d: f32 = 240.0;
    var eq = g.w.query(&.{ .unit, .pos, .health });
    while (eq.next()) |r| {
        const u = r.get(.unit);
        if (!g.targetable(r.e, team) or u.kind.structure()) continue;
        if (c.kits.realmIsolated(g, lulu, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) > range + u.radius) continue;
        const dc = p.dist(cursor);
        if (dc < best_enemy_d) {
            best_enemy_d = dc;
            best_enemy = r.e;
        }
    }

    if (!best_ally.isNone() and !best_enemy.isNone()) {
        if (best_ally_d <= best_enemy_d) return .{ .ally = best_ally, .enemy = .none };
        return .{ .ally = .none, .enemy = best_enemy };
    }
    if (!best_ally.isNone()) return .{ .ally = best_ally, .enemy = .none };
    if (!best_enemy.isNone()) return .{ .ally = .none, .enemy = best_enemy };
    return .{ .ally = lulu, .enemy = .none };
}

fn selectAllyTarget(g: *Game, lulu: Entity, cursor: Vec2, range: f32) Entity {
    const team = c.teamOf(g, lulu);
    const my_pos = c.posOf(g, lulu);
    var best: Entity = lulu;
    var best_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team) continue;
        if (c.kits.realmIsolated(g, lulu, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) > range + u.radius) continue;
        const dc = p.dist(cursor);
        if (dc < best_d) {
            best_d = dc;
            best = r.e;
        }
    }
    return best;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const host = pixHost(g, e);
    if (!host.eql(e)) return;
    firePixVolley(g, e, e, target);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));

    switch (ctx.slot) {
        slot_q => {
            _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, q_speed, q_range, q_width, true);
            const host = pixHost(g, e);
            const host_pos = c.posOf(g, host);
            const dir_main = c.dirTo(my_pos, ctx.cursor);
            const pix_start = if (host.eql(e))
                my_pos.add(Vec2.init(-dir_main.y, dir_main.x).mul(65.0))
            else
                host_pos;
            const pix_dir = c.dirTo(pix_start, ctx.cursor);
            const pix_dmg = if (pix_start.dist(my_pos) >= 150.0) ctx.dmg else ctx.dmg * 0.25;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = pix_start,
                .dir = pix_dir,
                .speed = q_speed,
                .range = q_range,
                .width = q_width,
                .dmg = pix_dmg,
                .dtype = .magic,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .vfx_slot = slot_q,
            });
            g.emit(.{ .area = .{ .p = pix_start, .dir = pix_dir.angle(), .radius = 55, .a = ctx.spell.def, .src = e, .variant = 2 } });
        },
        slot_w => {
            const pick = selectDualTarget(g, e, ctx.cursor, w_range);
            if (!pick.enemy.isNone()) {
                const poly_dur = 1.2 + 0.2 * r_idx;
                const enemy_pos = c.posOf(g, pick.enemy);
                const w_dir = c.dirTo(my_pos, enemy_pos);
                const start = my_pos.add(w_dir.mul(35.0));
                const proj = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = team,
                    .start = start,
                    .target = pick.enemy,
                    .speed = w_proj_speed,
                    .dmg = 0,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 24,
                    .vfx_slot = slot_w,
                });
                ctx.h.kit.dyn.ent[idx_w_proj] = proj;
                ctx.h.kit.dyn.ent[idx_w_tgt] = pick.enemy;
                ctx.h.kit.dyn.f[idx_w_poly_dur] = poly_dur;
                ctx.h.kit.dyn.f[idx_w_last_dist] = start.dist(enemy_pos);
            } else if (!pick.ally.isNone()) {
                const dur = w_ally_base_dur + 0.25 * r_idx;
                const as_bonus = 0.20 + 0.025 * r_idx;
                if (g.w.get(pick.ally, .buffs)) |ab| {
                    ab.add(.{ .kind = .stats, .time = dur, .dur = dur, .stats = .{ .as_pct = as_bonus }, .src = e });
                    ab.add(.{ .kind = .ms, .value = w_ally_ms_pct, .time = dur, .dur = dur, .src = e });
                }
                g.emit(.{ .area = .{ .p = c.posOf(g, pick.ally), .dir = 0, .radius = 120, .a = ctx.spell.def, .src = e, .variant = 1 } });
            }
        },
        slot_e => {
            const pick = selectDualTarget(g, e, ctx.cursor, e_range);
            clearPixField(g, e);
            ctx.h.kit.dyn.u[idx_pix_prev_anim] = 0;

            if (!pick.enemy.isNone()) {
                const enemy_pos = c.posOf(g, pick.enemy);
                g.hit(.{ .src = e, .dst = pick.enemy, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                if (g.fields.spawnGroundZone(e, team, enemy_pos, 50, e_pix_enemy_dur, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].slot = slot_e;
                    g.fields.list[idx].target = pick.enemy;
                    g.fields.list[idx].tag = tag_pix_host;
                }
                ctx.h.kit.dyn.u[idx_pix_away] = 1;
                const d2 = enemy_pos.sub(my_pos);
                const mid_arc = my_pos.lerp(enemy_pos, 0.5).add(Vec2.init(-d2.y, d2.x).mul(0.18));
                g.fx(my_pos, .{ .kind = .bezier_arc, .dur = 0.16, .radius = 40, .width = 28, .up = 1.15, .mid = mid_arc, .to = enemy_pos, .color = ctx.spell.def.color });
                g.emit(.{ .area = .{ .p = enemy_pos, .dir = 0, .radius = 110, .a = ctx.spell.def, .src = e, .variant = 2 } });
            } else if (!pick.ally.isNone()) {
                const ally_pos = c.posOf(g, pick.ally);
                const shield_amt = 70.0 + 40.0 * r_idx + 0.50 * ctx.stats.ap;
                shieldAllyWithSrc(g, e, pick.ally, shield_amt, e_shield_dur);
                ctx.h.kit.dyn.u[idx_e_shield_on] = 4;
                if (!pick.ally.eql(e)) {
                    if (g.fields.spawnGroundZone(e, team, ally_pos, 50, e_pix_ally_dur, 0, 0, .magic)) |idx| {
                        g.fields.list[idx].slot = slot_e;
                        g.fields.list[idx].target = pick.ally;
                        g.fields.list[idx].tag = tag_pix_host;
                    }
                    ctx.h.kit.dyn.u[idx_pix_away] = 1;
                    const d2 = ally_pos.sub(my_pos);
                    const mid_arc = my_pos.lerp(ally_pos, 0.5).add(Vec2.init(-d2.y, d2.x).mul(0.18));
                    g.fx(my_pos, .{ .kind = .bezier_arc, .dur = 0.16, .radius = 40, .width = 28, .up = 1.15, .mid = mid_arc, .to = ally_pos, .color = ctx.spell.def.color });
                } else {
                    ctx.h.kit.dyn.u[idx_pix_away] = 0;
                }
                g.emit(.{ .area = .{ .p = ally_pos, .dir = 0, .radius = 120, .a = ctx.spell.def, .src = e, .variant = 1 } });
            }
        },
        slot_r => {
            const ally = selectAllyTarget(g, e, ctx.cursor, r_range);
            const bonus_hp = 275.0 + 150.0 * r_idx + 0.55 * ctx.stats.ap;
            const slow_amt = 0.30 + 0.15 * r_idx;

            if (g.w.get(ally, .buffs)) |ab| {
                ab.add(.{ .kind = .stats, .value = r_growth_mark_val, .time = r_dur, .dur = r_dur, .stats = .{ .hp = bonus_hp }, .src = e });
            }
            if (g.w.get(ally, .health)) |ahp| {
                ahp.max += bonus_hp;
                ahp.hp = @min(ahp.max, ahp.hp + bonus_hp);
            }

            // Enlarge ally radius and spawn Wild Growth aura field.
            var orig_rad: f32 = 65.0;
            if (g.w.get(ally, .unit)) |au| {
                var already = false;
                for (g.fields.list) |f| {
                    if (f.kind == .ground_zone and f.left > 0 and f.tag == tag_wild_growth and f.target.eql(ally)) {
                        already = true;
                        orig_rad = f.half_width;
                        break;
                    }
                }
                if (!already) {
                    orig_rad = au.radius;
                    au.radius = orig_rad * r_size_mult;
                }
            }

            // Clear any prior Wild Growth field on same target before spawning fresh one.
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == tag_wild_growth and f.target.eql(ally)) {
                    f.* = .{};
                }
            }
            const ally_pos = c.posOf(g, ally);
            if (g.fields.spawnGroundZone(e, team, ally_pos, r_aura_radius, r_dur + c.dt * 2.0, 0, slow_amt, .magic)) |idx| {
                g.fields.list[idx].slot = slot_r;
                g.fields.list[idx].target = ally;
                g.fields.list[idx].tag = tag_wild_growth;
                g.fields.list[idx].half_width = orig_rad;
            }

            const enemies = c.effect.queryCircle(g, e, team, ally_pos, r_aura_radius, .{});
            for (enemies.slice()) |dst| {
                _ = c.effect.applyCc(g, e, dst, .knockup, r_knockup_dur, 0);
                _ = c.effect.applyCc(g, e, dst, .slow, 0.5, slow_amt);
            }
            g.emit(.{ .area = .{ .p = ally_pos, .dir = 0, .radius = r_aura_radius, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);

    // Resolve Whimsy homing projectile arrival (polymorph + burst) if not intercepted far away.
    const w_proj = h.kit.dyn.ent[idx_w_proj];
    if (!w_proj.isNone()) {
        const w_tgt = h.kit.dyn.ent[idx_w_tgt];
        if (g.w.get(w_proj, .proj) != null and g.aliveUnit(w_tgt) != null) {
            h.kit.dyn.f[idx_w_last_dist] = c.posOf(g, w_proj).dist(c.posOf(g, w_tgt));
        } else {
            h.kit.dyn.ent[idx_w_proj] = .none;
            h.kit.dyn.ent[idx_w_tgt] = .none;
            if (g.aliveUnit(w_tgt) != null and h.kit.dyn.f[idx_w_last_dist] <= w_proj_speed * c.dt * 2.5 + 45.0) {
                const poly_dur = h.kit.dyn.f[idx_w_poly_dur];
                _ = c.effect.applyCc(g, e, w_tgt, .polymorph, poly_dur, 0);
                _ = c.effect.applyCc(g, e, w_tgt, .slow, poly_dur, 0.25);
                g.emit(.{ .area = .{ .p = c.posOf(g, w_tgt), .dir = 0, .radius = 120, .a = &def.abilities[slot_w], .src = e, .variant = 2 } });
            }
        }
    }

    // Sync Pix host position and assist shielded ally basic attacks.
    if (findPixField(g, e)) |pf| {
        if (g.aliveUnit(pf.target)) |tu| {
            pf.p = c.posOf(g, pf.target);
            h.kit.dyn.u[idx_pix_away] = 1;
            if (tu.team == team and !pf.target.eql(e)) {
                if (g.w.get(pf.target, .attack)) |at| {
                    const anim_pct: u8 = @intFromFloat(std.math.clamp(at.anim * 100.0, 0.0, 100.0));
                    const prev_pct = h.kit.dyn.u[idx_pix_prev_anim];
                    h.kit.dyn.u[idx_pix_prev_anim] = anim_pct;
                    if (anim_pct > prev_pct +| 20 and !at.target.isNone()) {
                        firePixVolley(g, e, pf.target, at.target);
                    }
                }
            }
        } else {
            pf.* = .{};
            h.kit.dyn.u[idx_pix_prev_anim] = 0;
            h.kit.dyn.u[idx_pix_away] = 0;
        }
    } else {
        h.kit.dyn.u[idx_pix_prev_anim] = 0;
        h.kit.dyn.u[idx_pix_away] = 0;
    }

    // Maintain Wild Growth slowing aura and restore ally radius on expiry.
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.tag != tag_wild_growth) continue;
        const alive = g.aliveUnit(f.target) != null;
        if (!alive or f.dur - f.left >= r_dur - c.dt * 0.25) {
            if (g.w.get(f.target, .unit)) |au| au.radius = f.half_width;
            f.* = .{};
            continue;
        }
        f.p = c.posOf(g, f.target);
        const slow_amt = f.dmg;
        const enemies = c.effect.queryCircle(g, e, team, f.p, r_aura_radius * 0.85, .{});
        for (enemies.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.25, slow_amt);
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = h;
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        slot_r => if (my_hp.hp < my_hp.max * 0.55 or (dist <= 380 and ehp.hp < ehp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        slot_q => if (dist <= 900) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        slot_e => {
            if (my_hp.hp < my_hp.max * 0.65) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
            if (dist <= 640) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
                return true;
            }
        },
        slot_w => {
            if (dist <= 620 and (dist <= 400 or ehp.hp > my_hp.hp * 0.6)) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
                return true;
            }
            if (dist <= 750 and my_hp.hp < my_hp.max * 0.85) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

fn prepDuelEnemy(g: *Game, foe: Entity, p: Vec2) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, p);
    g.tick();
}

test "lulu passive pix fires 3 bonus magic bolts on basic attack" {
    const g = try c.testDuel(.lulu);
    defer g.destroy();
    const foe = g.heroes[1][0];
    prepDuelEnemy(g, foe, .{ .x = 6800, .y = 7000 });
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .attack = foe });
    c.runSim(g, 0.75);
    g.command(g.player, .stop);

    const hp_after = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp_after < hp_before - 80.0);
}

test "lulu Q fires glitterlance and applies 80% slow" {
    const g = try c.testDuel(.lulu);
    defer g.destroy();
    const foe = g.heroes[1][0];
    prepDuelEnemy(g, foe, .{ .x = 6900, .y = 7000 });
    g.w.get(g.player, .hero).?.mp = 1000;
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = slot_q, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.85);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    const fb = g.w.get(foe, .buffs).?;
    try std.testing.expect(fb.has(.slow));
    var slow_val: f32 = 0;
    for (fb.list) |x| if (x.kind == .slow) {
        slow_val = @max(slow_val, x.value);
    };
    try std.testing.expect(slow_val >= 0.79);
}

test "lulu W polymorphs enemy and grants AS + MS to ally" {
    const g = try c.testDuel(.lulu);
    defer g.destroy();
    const foe = g.heroes[1][0];
    const ally = g.heroes[0][1];
    prepDuelEnemy(g, foe, .{ .x = 6750, .y = 7000 });
    g.teleport(ally, .{ .x = 6200, .y = 7000 });
    g.w.get(g.player, .hero).?.mp = 1000;
    c.runSim(g, 0.05);
    g.tick();

    // Enemy mode: polymorph.
    g.command(g.player, .{ .cast = .{ .slot = slot_w, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.polymorph));

    // Reset W cooldown and test ally mode: +AS and +MS.
    g.w.get(g.player, .hero).?.cd[slot_w] = 0;
    const base_as = g.w.get(ally, .stats).?.as_pct;
    const base_ms = g.w.get(ally, .stats).?.ms;
    g.command(g.player, .{ .cast = .{ .slot = slot_w, .at = .{ .x = 6200, .y = 7000 } } });
    c.runSim(g, 0.45);
    g.tick();

    try std.testing.expect(g.w.get(ally, .stats).?.as_pct >= base_as + 0.25);
    try std.testing.expect(g.w.get(ally, .stats).?.ms > base_ms * 1.15);
}

test "lulu E shields ally and damages enemy with Pix tether" {
    const g = try c.testDuel(.lulu);
    defer g.destroy();
    const foe = g.heroes[1][0];
    const ally = g.heroes[0][1];
    prepDuelEnemy(g, foe, .{ .x = 6850, .y = 7000 });
    g.teleport(ally, .{ .x = 6250, .y = 7000 });
    g.w.get(g.player, .hero).?.mp = 1000;
    g.tick();

    // Ally shield + src tag + slot_e Pix field.
    g.command(g.player, .{ .cast = .{ .slot = slot_e, .at = .{ .x = 6250, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 150.0);
    const has_src_shield = for (g.w.get(ally, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(g.player)) break true;
    } else false;
    try std.testing.expect(has_src_shield);
    try std.testing.expectEqual(slot_e, findPixField(g, g.player).?.slot);

    // Enemy damage + Pix attachment.
    g.w.get(g.player, .hero).?.cd[slot_e] = 0;
    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = slot_e, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(pixHost(g, g.player).eql(foe));
    try std.testing.expectEqual(slot_e, findPixField(g, g.player).?.slot);
}

test "lulu R enlarges ally, grants bonus HP, and knocks up + slows enemies" {
    const g = try c.testDuel(.lulu);
    defer g.destroy();
    const foe = g.heroes[1][0];
    prepDuelEnemy(g, foe, .{ .x = 6620, .y = 7000 });
    g.w.get(g.player, .hero).?.mp = 1000;
    c.runSim(g, 0.05);
    g.tick();

    const hp_before = g.w.get(g.player, .health).?.max;
    const rad_before = g.w.get(g.player, .unit).?.radius;

    g.command(g.player, .{ .cast = .{ .slot = slot_r, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.45);
    g.tick();

    try std.testing.expect(g.w.get(g.player, .health).?.max >= hp_before + 500.0);
    try std.testing.expect(g.w.get(g.player, .unit).?.radius > rad_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    const has_r_field = for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == tag_wild_growth and f.slot == slot_r) break true;
    } else false;
    try std.testing.expect(has_r_field);
    const has_r_mark = for (g.w.get(g.player, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(g.player) and @abs(bx.value - r_growth_mark_val) < 0.02) break true;
    } else false;
    try std.testing.expect(has_r_mark);
}

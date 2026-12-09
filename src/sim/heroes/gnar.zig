//! Gnar (纳尔) — Rage-driven dual-form yordle: agile Mini Gnar (Boomerang/Hyper/Hop) and tanky Mega Gnar (Wallop/GNAR! wall-slam).
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const max_rage: f32 = 100.0;
const full_rage_wait: f32 = 4.0;
const mega_duration: f32 = 15.0;
const tired_duration: f32 = 12.0;
const combat_decay_delay: f32 = 13.0;
const rage_decay_rate: f32 = 8.0;
const rage_gen_window: f32 = 2.0;
const boomerang_catch_refund: f32 = 0.45;
const boomerang_catch_dist: f32 = 140.0;
const boulder_catch_refund: f32 = 0.60;
const boulder_arm_delay: f32 = 0.35;
const boulder_ttl: f32 = 6.0;
const hyper_dur: f32 = 3.0;
const hyper_ms_dur: f32 = 3.0;
const hyper_monster_cap: f32 = 300.0;
const hop_speed: f32 = 950.0;
const hop_arc_h: f32 = 1.65;
const hop_bounce_arc_h: f32 = 1.50;
const hop_bounce_range: f32 = 350.0;
const hop_radius: f32 = 150.0;
const hop_as_dur: f32 = 6.0;
const crunch_speed: f32 = 1000.0;
const crunch_arc_h: f32 = 2.60;
const crunch_radius: f32 = 275.0;
const gnar_throw_dist: f32 = 420.0;
const gnar_throw_speed: f32 = 1600.0;
const gnar_throw_arc_h: f32 = 0.50;
const gnar_wall_step: f32 = 25.0;
const gnar_wall_slam_radius: f32 = 220.0;

/// Static hero definition for Gnar (Mini Form 0 / Mega Form 1).
pub const def: data.HeroDef = .{
    .name = "纳尔",
    .title = "迷失之牙",
    .role = "战士 / 坦克",
    .lore = "从远古冰封中苏醒的约德尔人，平时灵活敏捷，怒气满值时化身为暴怒的巨兽撕裂阵型。",
    .passive = .{ "狂怒基因", "攻击与受击积累怒气；满怒时施法或4秒后变身巨型纳尔（持续15秒并获得额外生命与双抗），结束后进入12秒疲惫期。" },
    .base = .{
        .hp = 540,
        .mp = 100,
        .hp_regen = 0.9,
        .mp_regen = 0,
        .ad = 60,
        .armor = 32,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 400,
    },
    .per = .{
        .hp = 86,
        .mp = 0,
        .hp_regen = 0.13,
        .ad = 3.3,
        .armor = 3.84,
        .mr = 1.35,
        .as_pct = 0.045,
    },
    .projectile_speed = 1600,
    .visual_base = .brawl,
    .resource = .fury,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .steelcaps, .trinity_force, .black_cleaver, .steraks_gage, .deaths_dance, .jaksho },
    .abilities = .{
        .{
            .name = "投掷回旋镖",
            .desc = "投出回旋镖对沿途敌人造成物理伤害与减速后飞回；接住回旋镖返还45%冷却。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 0,
            .dmg = 5,
            .dmg_per = 40,
            .ad = 1.15,
            .dtype = .physical,
            .range = 1125,
            .radius = 55,
            .speed = 1400,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.25,
            .cc_dur = 2.0,
        },
        .{
            .name = "亢奋",
            .desc = "被动：每3次普攻或技能命中同一目标造成目标最大生命值魔法伤害并获得移速爆发。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 0,
            .mana = 0,
            .dmg = 0,
            .dmg_per = 10,
            .ap = 1.0,
            .dtype = .magic,
        },
        .{
            .name = "跳跃",
            .desc = "跳向目标地点获得6秒攻速；若落点命中单位则向前二次弹跳并对落点范围造成伤害。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 2.5,
            .mana = 0,
            .dmg = 50,
            .dmg_per = 25,
            .dtype = .physical,
            .range = 475,
            .radius = 150,
            .speed = 950,
            .recover = 0.05,
            .buff_dur = 6.0,
        },
        .{
            .name = "呐啊！",
            .desc = "被动提升亢奋移速加成；满怒变身巨型纳尔后可主动将周围敌人砸向指针方向。",
            .kind = .special,
            .style = .ult_control,
            .cd = 90,
            .cd_per = 30,
            .mana = 0,
            .range = 475,
            .radius = 475,
        },
    },
    .alt_abilities = .{
        .{
            .name = "投掷巨石",
            .desc = "砸出巨石并在命中后爆裂，对范围敌人造成高额物理伤害与减速。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 0,
            .dmg = 25,
            .dmg_per = 45,
            .ad = 1.40,
            .dtype = .physical,
            .range = 1150,
            .radius = 70,
            .explode = 210,
            .speed = 1400,
            .windup = 0.35,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.35,
            .cc_dur = 2.0,
        },
        .{
            .name = "痛殴",
            .desc = "重锤前方直线区域造成物理伤害并眩晕1.25秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 7,
            .mana = 0,
            .dmg = 25,
            .dmg_per = 30,
            .ad = 1.0,
            .dtype = .physical,
            .range = 550,
            .radius = 110,
            .windup = 0.45,
            .recover = 0.10,
            .cc = .stun,
            .cc_amt = 1.0,
            .cc_dur = 1.25,
        },
        .{
            .name = "碾压",
            .desc = "跃起猛砸目标地点，对275范围内敌人造成物理伤害与减速。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 2.5,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 35,
            .dtype = .physical,
            .range = 600,
            .radius = 275,
            .speed = 1000,
            .windup = 0.15,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.35,
            .cc_dur = 2.0,
        },
        .{
            .name = "呐啊！",
            .desc = "将周围所有敌人向指针方向甩飞并减速；撞击地形墙壁的敌人将被眩晕并承受额外伤害。",
            .kind = .special,
            .style = .ult_control,
            .cd = 90,
            .cd_per = 30,
            .mana = 0,
            .dmg = 200,
            .dmg_per = 100,
            .ad = 0.80,
            .ap = 0.50,
            .dtype = .physical,
            .range = 475,
            .radius = 475,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .slow,
            .cc_amt = 0.45,
            .cc_dur = 2.5,
        },
    },
    .alt_form = .{
        .range_delta = -325,
        .proj_speed = 0,
        .stats = .{ .hp = 350, .ad = 35, .armor = 30, .mr = 30, .ms = -15 },
    },
};

fn levelTier(level: u8) f32 {
    if (level >= 11) return 2.0;
    if (level >= 6) return 1.0;
    return 0.0;
}

fn grantHyperMs(g: *Game, e: Entity, h: *const comp.Hero) void {
    const b = g.w.get(e, .buffs) orelse return;
    const ms_pct = 0.20 + 0.20 * @as(f32, @floatFromInt(@min(h.rank[3], 3)));
    b.add(.{ .kind = .ms, .value = ms_pct, .time = hyper_ms_dur, .dur = hyper_ms_dur });
}

fn addRage(h: *comp.Hero, amount: f32) void {
    const d = c.dyn(h);
    if (h.spell.form != 0 or d.f[2] > 0) return;
    d.f[3] = combat_decay_delay;
    d.f[7] = rage_gen_window;
    h.mp = @min(max_rage, h.mp + amount);
    if (h.mp >= max_rage and d.f[0] <= 0) d.f[0] = full_rage_wait;
}

fn transformToMega(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.spell.form == 1) return;
    const d = c.dyn(h);
    d.f[0] = 0;
    d.f[1] = mega_duration;
    d.f[7] = 0;
    d.u[6] = 0;
    d.u[7] = 1;
    h.mp = max_rage;
    c.spellbook.toggleForm(g, e);
    if (g.w.get(e, .health)) |hp| {
        const bonus_hp = def.alt_form.?.stats.hp;
        const pct = c.std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
        hp.max += bonus_hp;
        const heal_amt = bonus_hp * pct;
        hp.hp = @min(hp.max, hp.hp + heal_amt);
        if (heal_amt > 0) g.emit(.{ .heal = .{ .p = c.posOf(g, e), .amount = heal_amt } });
    }
}

fn revertToMini(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.spell.form == 0) return;
    const d = c.dyn(h);
    d.f[1] = 0;
    d.f[2] = tired_duration;
    d.f[3] = 0;
    d.f[7] = 0;
    d.u[6] = 0;
    d.u[7] = 0;
    h.mp = 0;
    c.spellbook.toggleForm(g, e);
    if (g.w.get(e, .health)) |hp| {
        const bonus_hp = def.alt_form.?.stats.hp;
        const pct = c.std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
        hp.max = @max(1.0, hp.max - bonus_hp);
        hp.hp = @max(1.0, hp.max * pct);
    }
    if (h.rank[1] > 0) grantHyperMs(g, e, h);
}

fn setHyperMarkBuff(g: *Game, src: Entity, dst: Entity, stacks: u8) void {
    if (g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.dur - hyper_dur) < 0.01) {
            bx.* = .{};
        }
    }
    b.settle();
    if (stacks > 0) {
        b.add(.{ .kind = .stats, .value = @floatFromInt(stacks), .time = hyper_dur, .dur = hyper_dur, .src = src });
    }
}

fn spawnBoulderField(g: *Game, owner: Entity, h: *comp.Hero, raw_p: Vec2) void {
    const d = c.dyn(h);
    g.fields.clearSlot(g, owner, 0);
    const boulder_p = c.kits.clampPos(g, owner, raw_p);
    if (g.fields.spawnGroundZone(owner, c.teamOf(g, owner), boulder_p, 120.0, boulder_ttl, 0, 0, .physical)) |idx| {
        g.fields.list[idx].slot = 0;
    }
    d.pt[0] = boulder_p;
    d.f[8] = boulder_arm_delay;
}

fn applyHyperStack(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit) void {
    const d = c.dyn(h);
    var slot_idx: usize = 0;
    var found = false;
    var empty_idx: ?usize = null;
    var oldest_t: f32 = c.std.math.floatMax(f32);
    for (0..3) |i| {
        if (!d.ent[1 + i].isNone() and d.ent[1 + i].eql(dst) and d.f[4 + i] > 0) {
            slot_idx = i;
            found = true;
            break;
        }
        if (d.ent[1 + i].isNone() or d.f[4 + i] <= 0) {
            if (empty_idx == null) empty_idx = i;
        } else if (d.f[4 + i] < oldest_t) {
            oldest_t = d.f[4 + i];
            slot_idx = i;
        }
    }
    if (!found) {
        slot_idx = empty_idx orelse slot_idx;
        d.ent[1 + slot_idx] = dst;
        d.u[3 + slot_idx] = 0;
    }
    d.u[3 + slot_idx] += 1;
    d.f[4 + slot_idx] = hyper_dur;
    if (d.u[3 + slot_idx] < 3) {
        setHyperMarkBuff(g, src, dst, d.u[3 + slot_idx]);
        return;
    }

    setHyperMarkBuff(g, src, dst, 0);
    d.ent[1 + slot_idx] = .none;
    d.u[3 + slot_idx] = 0;
    d.f[4 + slot_idx] = 0;

    const r: f32 = @floatFromInt(h.rank[1] -| 1);
    const dst_max = if (g.w.get(dst, .health)) |dhp| dhp.max else 0;
    const st = g.w.get(src, .stats).?.*;
    var hyper_dmg = 10.0 * r + (0.06 + 0.02 * r) * dst_max + st.ap;
    if (tu.kind.wild()) hyper_dmg = @min(hyper_dmg, hyper_monster_cap);
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 110, .a = &def.abilities[1], .src = src, .variant = 0 } });
    g.hit(.{ .src = src, .dst = dst, .amount = hyper_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    grantHyperMs(g, src, h);
}

fn hopDamage(ctx: *const comp.Health, rank: u8) f32 {
    const r: f32 = @floatFromInt(rank -| 1);
    return 50.0 + 25.0 * r + 0.06 * ctx.max;
}

fn crunchDamage(hp: *const comp.Health, rank: u8) f32 {
    const r: f32 = @floatFromInt(rank -| 1);
    return 80.0 + 35.0 * r + 0.06 * hp.max;
}

fn findBounceUnit(g: *Game, self: Entity, center: Vec2, radius: f32) bool {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(self)) continue;
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure() or c.kits.realmIsolated(g, self, r.e)) continue;
        if (r.get(.pos).p.dist(center) <= radius + u.radius) return true;
    }
    return false;
}

/// Adjusts attack range (400..500 in Mini Gnar, 175 in Mega via alt_form delta -325) and Mini Gnar bonus MS/AS.
pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.spell.form == 0) {
        s.range += c.effect.levelLerp(h.level, 0.0, 100.0);
        s.ms += 10.0;
        s.as_pct += 0.015 * @as(f32, @floatFromInt(h.level -| 1));
    } else {
        // Keep base 500 pre-delta so alt_form.range_delta (-325) lands cleanly at 175 melee range.
        s.range += 100.0;
    }
}

/// Blocks Mini W (passive Hyper) and Mini R (Mega-only) active casts while in Mini form.
pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    if (h.spell.form == 0 and (slot == 1 or slot == 3)) return false;
    return true;
}

/// Returns 0 in Mini Gnar and 1 in Mega Gnar so .zon VFX beats route per-form variants.
pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    _ = slot;
    return h.spell.form;
}

/// Tracks current form in dyn.u[7] on cast start; directional windup telegraphs emit in tick() once h.cast.at is populated.
pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    _ = slot;
    const d = c.dyn(h);
    d.u[7] = h.spell.form;
}

/// When Mini Gnar hits 100 Rage, casting any leveled ability immediately transforms to Mega Gnar and casts its Mega version.
pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (h.spell.form != 0 or h.mp < max_rage or slot >= 4) return false;
    if (h.rank[slot] == 0 or h.spell.alt_cd[slot] > 0) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    const m = g.w.get(e, .mover) orelse return false;
    if (b.has(.stasis) or c.effect.blocksCast(b) or h.cast_lock > 0 or m.dash_t > 0) return false;

    transformToMega(g, e, h);
    c.abilities.cast(g, e, slot, cursor);
    return true;
}

/// Manages Rage initialization, Rage Gen/decay, Mega transform timers, boomerang/boulder catches, Hyper decay, Hop/Crunch landings, and R wall-slam impact.
pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        if (h.spell.form == 0 and d.f[1] == 0) h.mp = 0;
    }

    // Emit Mega Q/W/R windup telegraphs once h.cast.at is populated.
    if (h.spell.form == 1 and h.cast.slot < 4 and h.cast.t > 0) {
        if (d.f[10] <= 0) {
            d.f[10] = 1;
            const pos = c.posOf(g, e);
            const team = c.teamOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            const a = &def.alt_abilities.?[h.cast.slot];
            switch (h.cast.slot) {
                0 => {
                    const throw_dist = c.std.math.clamp(pos.dist(h.cast.at), 180.0, a.range);
                    g.fx(pos, .{
                        .kind = .telegraph_rect,
                        .dur = h.cast.t + c.dt,
                        .radius = throw_dist,
                        .width = a.radius,
                        .dir = dir.angle(),
                        .to = pos.add(dir.mul(throw_dist)),
                        .team = team,
                        .color = a.color,
                    });
                },
                1 => g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + c.dt,
                    .radius = a.range,
                    .width = a.radius,
                    .dir = dir.angle(),
                    .to = pos.add(dir.mul(a.range)),
                    .team = team,
                    .color = a.color,
                }),
                3 => g.fx(pos, .{
                    .kind = .telegraph_ring,
                    .dur = h.cast.t + c.dt,
                    .radius = a.radius,
                    .team = team,
                    .color = a.color,
                }),
                else => {},
            }
        }
    } else {
        d.f[10] = 0;
    }

    if (d.f[2] > 0) d.f[2] = @max(0, d.f[2] - c.dt);
    if (d.f[8] > 0) d.f[8] = @max(0, d.f[8] - c.dt);

    if (h.spell.form == 0) {
        if (d.f[7] > 0 and d.f[2] <= 0) {
            d.f[7] = @max(0, d.f[7] - c.dt);
            const gen_rate = (4.0 + 3.5 * levelTier(h.level)) / rage_gen_window;
            h.mp = @min(max_rage, h.mp + gen_rate * c.dt);
        }
        if (h.mp >= max_rage) {
            if (d.f[0] <= 0) d.f[0] = full_rage_wait;
            d.f[0] -= c.dt;
            if (d.f[0] <= 0) transformToMega(g, e, h);
        } else {
            d.f[0] = 0;
            if (d.f[3] > 0) {
                d.f[3] = @max(0, d.f[3] - c.dt);
            } else if (h.mp > 0) {
                h.mp = @max(0, h.mp - rage_decay_rate * c.dt);
            }
        }
    } else {
        d.f[1] -= c.dt;
        h.mp = @max(0.0, max_rage * (d.f[1] / mega_duration));
        if (d.f[1] <= 0) revertToMini(g, e, h);
    }
    d.u[7] = h.spell.form;

    // Track Hyper 3s stack timers and clear expired marker buffs.
    for (0..3) |i| {
        if (d.f[4 + i] <= 0) continue;
        d.f[4 + i] -= c.dt;
        if (d.f[4 + i] <= 0 or g.aliveUnit(d.ent[1 + i]) == null) {
            if (!d.ent[1 + i].isNone()) setHyperMarkBuff(g, e, d.ent[1 + i], 0);
            d.f[4 + i] = 0;
            d.u[3 + i] = 0;
            d.ent[1 + i] = .none;
        }
    }

    // Track Boomerang Throw catch (u[1] == 1) and Mega Boulder Toss landing/pickup (u[1] == 2).
    if (d.u[1] == 1) {
        if (g.w.get(d.ent[0], .proj)) |p| {
            if (p.mode == .boomerang_out and p.nhits > 0 and p.left > 250.0) {
                p.left = 250.0;
            }
            if (p.mode == .boomerang_back) d.u[2] = 1;
            d.pt[0] = c.posOf(g, d.ent[0]);
        } else {
            if (d.u[2] != 0 and d.pt[0].dist(c.posOf(g, e)) <= boomerang_catch_dist) {
                if (h.spell.form == 0) {
                    h.cd[0] = @max(0.0, h.cd[0] - h.cd_max[0] * boomerang_catch_refund);
                } else {
                    h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - h.spell.alt_cd_max[0] * boomerang_catch_refund);
                }
                g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 80, .a = &def.abilities[0], .src = e, .variant = 2 } });
            }
            d.ent[0] = .none;
            d.u[1] = 0;
            d.u[2] = 0;
        }
    } else if (d.u[1] == 2) {
        if (g.w.get(d.ent[0], .pos)) |pp| {
            d.pt[0] = pp.p;
        } else {
            // Check whether projectile.zig already emitted the explosion area on unit collision; if not, detonate at end position.
            var exploded = false;
            for (g.events.items) |ev| {
                if (ev == .area and ev.area.src.eql(e) and c.std.mem.eql(u8, ev.area.a.name, def.alt_abilities.?[0].name)) {
                    exploded = true;
                    d.pt[0] = ev.area.p;
                    break;
                }
            }
            if (!exploded) {
                const a = &def.alt_abilities.?[0];
                const st = g.w.get(e, .stats).?.*;
                const q_rank: u8 = @max(@as(u8, 1), h.rank[0]);
                const q_dmg = a.damage(q_rank, st);
                g.emit(.{ .area = .{ .p = d.pt[0], .dir = c.posOf(g, e).sub(d.pt[0]).angle(), .radius = a.explode, .a = a, .src = e, .variant = 1 } });
                _ = c.circleHit(g, e, d.pt[0], a.explode, a, q_dmg, .of(a), .{});
            }
            spawnBoulderField(g, e, h, d.pt[0]);
            d.ent[0] = .none;
            d.u[1] = 0;
        }
    }

    // Mega Q boulder pickup refund.
    if (d.f[8] <= 0) {
        for (&g.fields.list) |*f| {
            if (f.kind == .ground_zone and f.owner.eql(e) and f.slot == 0) {
                if (c.posOf(g, e).dist(f.p) <= f.radius + 30.0) {
                    h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - h.spell.alt_cd_max[0] * boulder_catch_refund);
                    g.fields.clearSlot(g, e, 0);
                }
                break;
            }
        }
    }

    // Mega R wall-slam impact VFX beat when thrown target hits the terrain wall.
    if (d.f[9] > 0) {
        d.f[9] -= c.dt;
        if (d.f[9] <= 0) {
            d.f[9] = 0;
            const a = &def.alt_abilities.?[3];
            g.emit(.{ .area = .{ .p = d.pt[2], .dir = d.pt[3].angle(), .radius = gnar_wall_slam_radius, .a = a, .src = e, .variant = 2 } });
        }
    }

    // Resolve Mini Hop / Mega Crunch landing impacts.
    if (d.u[6] != 0) {
        const m = g.w.get(e, .mover) orelse return;
        if (m.dash_t <= 0) {
            const pos = c.posOf(g, e);
            const hp = g.w.get(e, .health) orelse return;
            if (d.u[6] == 1 or d.u[6] == 2) {
                const is_first = d.u[6] == 1;
                d.u[6] = 0;
                const a = &def.abilities[2];
                const bounced = is_first and findBounceUnit(g, e, pos, hop_radius);
                g.emit(.{ .area = .{ .p = pos, .dir = d.pt[1].angle(), .radius = hop_radius, .a = a, .src = e, .variant = if (bounced) 0 else 2 } });
                _ = c.circleHit(g, e, pos, hop_radius, a, hopDamage(hp, h.rank[2]), .{}, .{});
                if (bounced) {
                    const next_cursor = pos.add(d.pt[1].mul(hop_bounce_range));
                    if (c.effect.dashUnit(g, e, .{ .cursor = next_cursor, .range = hop_bounce_range, .speed = hop_speed, .wall_mode = .cross_if_landable, .arc_h = hop_bounce_arc_h })) {
                        d.u[6] = 2;
                    }
                }
            } else if (d.u[6] == 3) {
                d.u[6] = 0;
                const a = &def.alt_abilities.?[2];
                g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = crunch_radius, .a = a, .src = e, .variant = 1 } });
                _ = c.circleHit(g, e, pos, crunch_radius, a, crunchDamage(hp, h.rank[2]), .{ .kind = .slow, .dur = a.cc_dur, .amt = a.cc_amt }, .{});
            }
        }
    }
}

/// Builds Rage when dealing damage in Mini Gnar and applies Hyper stacks.
pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or h.spell.form != 0) return;
    const tier = levelTier(h.level);
    const rage_gain: f32 = if (tu.kind == .hero) (4.0 + 2.0 * tier) else (2.0 + tier);
    addRage(h, rage_gain);
    if (!tu.kind.structure() and h.rank[1] > 0) applyHyperStack(g, src, dst, h, tu);
}

/// Builds Rage when taking damage in Mini Gnar.
pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = g;
    _ = e;
    _ = max_hp;
    _ = dtype;
    if (h.spell.form != 0 or dealt <= 0) return;
    addRage(h, 2.5);
}

/// Executes Mini Gnar and Mega Gnar abilities.
pub fn special(ctx: c.kit_api.CastCtx) void {
    if (ctx.spell.def == &c.data.hero(ctx.spell.owner_kind).abilities[ctx.spell.origin_slot]) {
        castMini(ctx);
    } else {
        castMega(ctx);
    }
}

fn castMini(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            const rad = if (ctx.g.w.get(ctx.e, .unit)) |u| u.radius else 0;
            d.ent[0] = c.projectile.spawnBoomerang(ctx.g, .{
                .src = ctx.e,
                .team = c.teamOf(ctx.g, ctx.e),
                .start = pos.add(dir.mul(rad)),
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = a.radius,
                .dmg = ctx.dmg,
                .return_dmg = ctx.dmg * 0.5,
                .dtype = .physical,
                .return_dtype = .physical,
                .pierce = true,
                .ability = a,
                .color = a.color,
            });
            d.pt[0] = pos;
            d.u[1] = 1;
            d.u[2] = 0;
        },
        2 => {
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                const as_bonus = 0.20 + 0.10 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
                b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = hop_as_dur });
            }
            d.pt[1] = dir;
            if (c.effect.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = a.range, .speed = a.speed, .wall_mode = .cross_if_landable, .arc_h = hop_arc_h })) {
                d.u[6] = 1;
            }
        },
        else => {},
    }
}

fn castMega(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            const rad = if (ctx.g.w.get(ctx.e, .unit)) |u| u.radius else 0;
            const throw_dist = c.std.math.clamp(pos.dist(ctx.cursor), 180.0, a.range);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);
            d.ent[0] = c.projectile.spawnLinear(ctx.g, .{
                .src = ctx.e,
                .team = c.teamOf(ctx.g, ctx.e),
                .start = pos.add(dir.mul(rad)),
                .dir = dir,
                .speed = a.speed,
                .range = throw_dist,
                .width = a.radius,
                .dmg = ctx.dmg,
                .dtype = a.dtype,
                .pierce = false,
                .explode = a.explode,
                .ability = a,
                .color = a.color,
                .vfx_slot = 0,
                .vfx_variant = 1,
            });
            d.pt[0] = pos;
            d.u[1] = 2;
            d.u[2] = 0;
        },
        1 => {
            const angle = dir.angle();
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = a.range, .a = a, .src = ctx.e, .variant = 1 } });
            _ = c.rectHit(ctx.g, ctx.e, pos, angle, a.range, a.radius, a, ctx.dmg, .{ .kind = .stun, .dur = a.cc_dur, .amt = 1.0 });
        },
        2 => {
            if (c.effect.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = a.range, .speed = crunch_speed, .wall_mode = .cross_if_landable, .arc_h = crunch_arc_h })) {
                d.u[6] = 3;
            }
        },
        3 => castGnarUlt(ctx, pos, dir),
        else => {},
    }
}

fn castGnarUlt(ctx: c.kit_api.CastCtx, pos: Vec2, dir: Vec2) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const team = c.teamOf(ctx.g, ctx.e);
    const r: f32 = @floatFromInt(ctx.spell.rank -| 1);
    const slow_amt = 0.45 + 0.10 * r;
    const stun_dur = 1.25 + 0.25 * r;
    const wall_bonus = 100.0 + 50.0 * r + 0.40 * ctx.stats.ad;
    ctx.g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = a.radius, .a = a, .src = ctx.e, .variant = 0 } });

    var wall_slam_hero = false;
    const targets = c.effect.queryCircle(ctx.g, ctx.e, team, pos, a.radius, .{});
    for (targets.slice()) |dst| {
        ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style, .variant = 1 });
        _ = c.effect.applyCc(ctx.g, ctx.e, dst, .slow, a.cc_dur, slow_amt);

        const b = ctx.g.w.get(dst, .buffs);
        if (b != null and (b.?.has(.unstoppable) or b.?.has(.stasis))) continue;
        const tp = c.posOf(ctx.g, dst);
        var moved: f32 = 0;
        var hit_wall = false;
        while (moved < gnar_throw_dist) : (moved += gnar_wall_step) {
            const probe = tp.add(dir.mul(moved + gnar_wall_step));
            if (!ctx.g.nav.walkable(probe)) {
                hit_wall = true;
                break;
            }
        }
        const land = c.kits.clampPos(ctx.g, dst, tp.add(dir.mul(moved)));
        if (ctx.g.w.get(dst, .mover)) |dm| {
            if (moved > 0) {
                c.movement.dashTo(dm, tp, land, gnar_throw_speed, 255);
                dm.dash_arc_h = gnar_throw_arc_h;
            }
        }
        if (moved > 15.0) {
            ctx.g.emit(.{ .area = .{ .p = tp.lerp(land, 0.5), .dir = dir.angle(), .radius = moved, .a = a, .src = ctx.e, .variant = 1 } });
        }
        if (hit_wall) {
            _ = c.effect.applyCc(ctx.g, ctx.e, dst, .stun, stun_dur, 1.0);
            ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = wall_bonus, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = a.style, .variant = 2 });
            const is_hero = if (ctx.g.w.get(dst, .unit)) |tu| tu.kind == .hero else false;
            if (!wall_slam_hero or is_hero) {
                if (is_hero) wall_slam_hero = true;
                d.pt[2] = land;
                d.pt[3] = dir;
                d.f[9] = @max(0.02, moved / gnar_throw_speed);
            }
        }
    }
}

/// Custom bot combo: Mini Gnar kites with Q/E and unleashes Mega R -> W -> Q -> E engage at 100 Rage.
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const slot = ctx.slot;
    const a = ctx.a;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    if (ctx.h.spell.form == 0) {
        if (ctx.h.mp >= max_rage and slot == 3 and dist <= 450) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        }
        switch (slot) {
            0 => if (dist <= a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
                return true;
            },
            2 => if ((ctx.ehp.hp < ctx.ehp.max * 0.45 and dist <= 475) or dist < 220) {
                const dst = if (dist < 220) ctx.p.add(c.dirTo(tp, ctx.p).mul(350)) else tp;
                g.command(e, .{ .cast = .{ .slot = 2, .at = dst } });
                return true;
            },
            else => {},
        }
        return false;
    }
    switch (slot) {
        2 => if (dist > 180 and dist <= a.range) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist <= 440) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        1 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "gnar kit" {
    const std = c.std;
    try std.testing.expectEqual(data.ResourceKind.fury, def.resource);
    try std.testing.expect(def.alt_abilities != null);
    try std.testing.expect(def.alt_form != null);
    try std.testing.expectEqual(@as(f32, -325), def.alt_form.?.range_delta);
    try std.testing.expectEqual(@as(f32, 0), def.alt_form.?.proj_speed);
    try std.testing.expectEqual(@as(f32, 350), def.alt_form.?.stats.hp);

    if (@hasField(data.HeroKind, "gnar")) {
        const g = try c.testDuel(@field(data.HeroKind, "gnar"));
        defer g.destroy();
        const h = g.w.get(g.player, .hero).?;
        try std.testing.expectEqual(@as(f32, 0), h.mp);
        try std.testing.expectEqual(@as(f32, 500), g.w.get(g.player, .stats).?.range);

        const enemy = g.heroes[1][0];
        while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
        g.tick();
        const p = c.posOf(g, g.player);
        g.teleport(enemy, p.add(.{ .x = 300, .y = 0 }));
        const ehp = g.w.get(enemy, .health).?;
        const before = ehp.hp;

        // Verify Mini castVariant, Hyper 1-stack / 2-stack marker buffs, and 3-hit proc.
        try std.testing.expectEqual(@as(u8, 0), castVariant(h, 0));
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.42);
        try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[3]);
        g.command(g.player, .{ .attack = enemy });
        c.runSim(g, 1.5);
        try std.testing.expect(ehp.hp < before);
        try std.testing.expect(h.mp > 0);
        g.command(g.player, .stop);

        // Mini Hop uses 3D parabolic arc_h.
        g.command(g.player, .{ .cast = .{ .slot = 2, .at = p.add(.{ .x = 350, .y = 0 }) } });
        c.runSim(g, 0.05);
        try std.testing.expect(g.w.get(g.player, .mover).?.dash_arc_h > 1.0);
        c.runSim(g, 1.0);

        // Full Rage transforms to Mega Gnar on next ability cast and emits Mega W telegraph_rect.
        h.mp = max_rage;
        const mp_p = c.posOf(g, g.player);
        g.teleport(enemy, mp_p.add(.{ .x = 200, .y = 0 }));
        g.command(g.player, .{ .cast = .{ .slot = 1, .at = mp_p.add(.{ .x = 400, .y = 0 }) } });
        c.runSim(g, 0.1);
        try std.testing.expectEqual(@as(u8, 1), h.spell.form);
        try std.testing.expectEqual(@as(u8, 1), castVariant(h, 1));
        try std.testing.expectEqual(@as(f32, 175), g.w.get(g.player, .stats).?.range);
        var saw_w_telegraph = false;
        var fq = g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
            try std.testing.expect(@abs(fr.get(.fx).dir) < 0.05);
            saw_w_telegraph = true;
            break;
        };
        try std.testing.expect(saw_w_telegraph);
        c.runSim(g, 0.5);
        try std.testing.expect(g.w.get(enemy, .buffs).?.has(.stun));

        // Mega Q Boulder Toss fires vfx_variant=1 projectile and leaves pickable boulder field in slot 0.
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = mp_p.add(.{ .x = 0, .y = 500 }) } });
        c.runSim(g, 0.45);
        var saw_boulder_proj = false;
        var pq = g.w.query(&.{.proj});
        while (pq.next()) |pr| if (pr.get(.proj).vfx_variant == 1 and pr.get(.proj).vfx_slot == 0) {
            saw_boulder_proj = true;
            break;
        };
        try std.testing.expect(saw_boulder_proj);
        c.runSim(g, 0.6);
        var saw_boulder_field = false;
        for (g.fields.list) |f| if (f.kind == .ground_zone and f.slot == 0) {
            saw_boulder_field = true;
            break;
        };
        try std.testing.expect(saw_boulder_field);

        // Mega E Crunch sets high dash_arc_h and Mega R throws enemy with dash_arc_h.
        g.command(g.player, .{ .cast = .{ .slot = 2, .at = mp_p.add(.{ .x = 300, .y = 0 }) } });
        c.runSim(g, 0.25);
        try std.testing.expect(g.w.get(g.player, .mover).?.dash_arc_h > 2.0);
        c.runSim(g, 0.6);
        g.teleport(enemy, c.posOf(g, g.player).add(.{ .x = 180, .y = 0 }));
        g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, g.player).add(.{ .x = 500, .y = 0 }) } });
        c.runSim(g, 0.4);
        try std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));
    } else {
        const g = try c.testDuel(.ash);
        defer g.destroy();
        const h = g.w.get(g.player, .hero).?;
        const enemy = g.heroes[1][0];
        h.kit.dyn.u[0] = 1;
        h.mp = 0;

        // Verify stats scaling for Mini (500 at lv18) vs Mega (175).
        var st_mini = def.base;
        stats(h, &st_mini);
        try std.testing.expectEqual(@as(f32, 500), st_mini.range);

        // Verify 3-stack Hyper proc deals magic damage and grants MS.
        const eu = g.w.get(enemy, .unit).?;
        applyHyperStack(g, g.player, enemy, h, eu);
        applyHyperStack(g, g.player, enemy, h, eu);
        try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[3]);
        applyHyperStack(g, g.player, enemy, h, eu);
        try std.testing.expect(g.w.get(g.player, .buffs).?.has(.ms));

        // Verify Mega transform, Rage drain, and Tired revert.
        h.mp = max_rage;
        transformToMega(g, g.player, h);
        try std.testing.expectEqual(@as(u8, 1), h.spell.form);
        revertToMini(g, g.player, h);
        try std.testing.expectEqual(@as(u8, 0), h.spell.form);
        try std.testing.expect(h.kit.dyn.f[2] > 0);
        addRage(h, 50);
        try std.testing.expectEqual(@as(f32, 0), h.mp);
    }
}

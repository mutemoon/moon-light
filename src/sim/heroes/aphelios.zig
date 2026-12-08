//! Aphelios (The Weapon of the Faithful): 5-weapon Moonlight cycle (Calibrum, Severum,
//! Gravitum, Infernum, Crescendum), Phase swap (W), Queue Preview (E), and Moonlight Vigil (R).
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const std = c.std;
const dt = c.dt;

pub const Weapon = enum(u8) {
    calibrum = 0,
    severum = 1,
    gravitum = 2,
    infernum = 3,
    crescendum = 4,
};

const max_ammo: u8 = 50;
const q_ammo_cost: u8 = 10;
const q_mana_cost: f32 = 60;
const assemble_time: f32 = 1.0;
const calibrum_extra_range: f32 = 100.0;
const calibrum_mark_dur: f32 = 4.5;
const calibrum_mark_val: f32 = 1.0;
const calibrum_snipe_range: f32 = 1800.0;
const sentry_tag_base: u8 = 10;

const calibrum_q_ab: data.Ability = .{
    .name = "月影狙击",
    .desc = "发射远程狙击弹，命中首个敌人造成伤害并施加远程标记。",
    .kind = .bolt,
    .style = .bolt_phys,
    .cd = 10,
    .mana = 60,
    .dmg = 70,
    .ad = 0.42,
    .ap = 1.0,
    .dtype = .physical,
    .range = 1450,
    .radius = 60,
    .speed = 1850,
    .windup = 0.40,
    .recover = 0.1,
};

const severum_q_ab: data.Ability = .{
    .name = "夜袭",
    .desc = "高速旋转并以主副手武器连续攻击附近敌人，提升移速并强化治疗。",
    .kind = .self_buff,
    .style = .buff_haste,
    .cd = 10,
    .mana = 60,
    .dtype = .physical,
    .range = 550,
    .radius = 550,
    .windup = 0.05,
    .recover = 0.05,
};

const gravitum_q_ab: data.Ability = .{
    .name = "暗蚀",
    .desc = "引爆所有受坠明减速的敌人，造成魔法伤害并禁锢 1 秒。",
    .kind = .nova,
    .style = .zone_magic,
    .cd = 10,
    .mana = 60,
    .dmg = 50,
    .ap = 0.70,
    .dtype = .magic,
    .range = 1200,
    .radius = 1200,
    .cc = .root,
    .cc_dur = 1.0,
    .windup = 0.25,
    .recover = 0.1,
};

const infernum_q_ab: data.Ability = .{
    .name = "暝涌",
    .desc = "喷射锥形烈焰波造成魔法伤害，并以副手武器齐射命中目标。",
    .kind = .cone,
    .style = .arc_slash,
    .cd = 10,
    .mana = 60,
    .dmg = 20,
    .ap = 0.70,
    .dtype = .magic,
    .range = 550,
    .radius = 0.55,
    .windup = 0.40,
    .recover = 0.1,
};

const crescendum_q_ab: data.Ability = .{
    .name = "驻灵",
    .desc = "部署月光哨兵炮台，使用副手武器自动攻击附近敌人。",
    .kind = .special,
    .style = .summon_cast,
    .cd = 10,
    .mana = 60,
    .range = 475,
    .radius = 500,
    .windup = 0.25,
    .recover = 0.1,
};

const r_ab: data.Ability = .{
    .name = "清辉夜凝",
    .desc = "发射聚月光弹引爆范围伤害，并依主手武器追加清辉强化攻击。",
    .kind = .bolt,
    .style = .ult_burst,
    .cd = 120,
    .cd_per = 10,
    .mana = 100,
    .dmg = 125,
    .dmg_per = 50,
    .ad = 0.20,
    .ap = 1.0,
    .dtype = .physical,
    .range = 1300,
    .radius = 110,
    .speed = 1500,
    .explode = 250,
    .windup = 0.60,
    .recover = 0.15,
};

pub const def: data.HeroDef = .{
    .name = "厄斐琉斯",
    .title = "残月之肃",
    .role = "射手",
    .lore = "肩负五种月石兵器的沉默信徒，在主副手切换与月光轮转间织就致命弹幕。",
    .passive = .{ "杀手与先知", "持有通碧、断魄、坠明、荧焰、折镜五种武器各 50 发月光弹药，耗尽后自动轮换队列中的下一把武器。" },
    .base = .{
        .hp = 600,
        .mp = 348,
        .hp_regen = 0.65,
        .mp_regen = 1.3,
        .ad = 55,
        .ap = 0,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.665,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 108,
        .mp = 43.5,
        .hp_regen = 0.11,
        .mp_regen = 0.08,
        .ad = 2.4,
        .armor = 4.36,
        .mr = 1.35,
        .as_pct = 0.021,
    },
    .projectile_speed = 1750,
    .visual_base = .plume,
    .abilities = .{
        .{
            .name = "月光武器技能",
            .desc = "消耗 10 发月光施放当前主手武器专属技能：通碧狙击、断魄夜袭、坠明暗蚀、荧焰暝涌或折镜驻灵。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 10,
            .cd_per = 0.5,
            .mana = q_mana_cost,
            .dmg = 70,
            .dmg_per = 22.5,
            .ad = 0.45,
            .ap = 1.0,
            .dtype = .physical,
            .range = 1450,
            .radius = 120,
            .windup = 0.40,
            .recover = 0.1,
        },
        .{
            .name = "相位切换",
            .desc = "切换主手与副手武器，即时改变攻击射程、特效与 Q 技能形态。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 0.8,
            .mana = 0,
            .range = 550,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "武器先知",
            .desc = "激发月石共鸣获得攻速与穿甲脉冲；在训练场中可轮转预备武器队列预览。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 10,
            .cd_per = 1,
            .mana = 30,
            .range = 550,
            .windup = 0.1,
            .recover = 0.05,
        },
        .{
            .name = "清辉夜凝",
            .desc = "发射聚月光波轰击目标区域，并根据主手武器附带通碧标记、断魄回血、坠明强减速、荧焰溅射或折镜幻刃。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 10,
            .mana = 100,
            .dmg = 125,
            .dmg_per = 50,
            .ad = 0.20,
            .ap = 1.0,
            .dtype = .physical,
            .range = 1300,
            .radius = 250,
            .windup = 0.60,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .botrk, .bastionbreaker },
};

fn ensureInit(h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[6] != 0) return;
    d.u[0] = @intFromEnum(Weapon.calibrum);
    d.u[1] = @intFromEnum(Weapon.severum);
    d.u[2] = @intFromEnum(Weapon.gravitum);
    d.u[3] = @intFromEnum(Weapon.infernum);
    d.u[7] = @intFromEnum(Weapon.crescendum);
    d.u[4] = max_ammo;
    d.u[5] = max_ammo;
    d.u[6] = 1;
}

pub fn mainWeapon(h: *const comp.Hero) u8 {
    const d = c.dynConst(h);
    return if (d.u[6] == 0) @intFromEnum(Weapon.calibrum) else d.u[0];
}

pub fn offWeapon(h: *const comp.Hero) u8 {
    const d = c.dynConst(h);
    return if (d.u[6] == 0) @intFromEnum(Weapon.severum) else d.u[1];
}

fn weaponVariant(w: u8) u8 {
    return w + 1;
}

fn weaponColor(w: u8) [3]f32 {
    return switch (w) {
        @intFromEnum(Weapon.calibrum) => style.vfx_pal.spectral,
        @intFromEnum(Weapon.severum) => style.vfx_pal.rose,
        @intFromEnum(Weapon.gravitum) => style.vfx_pal.violet,
        @intFromEnum(Weapon.infernum) => style.vfx_pal.ice,
        else => style.moon,
    };
}

fn setCalibrumMark(g: *Game, src: Entity, h: *comp.Hero, dst: Entity) void {
    const d = c.dyn(h);
    if (!d.ent[0].isNone() and !d.ent[0].eql(dst)) clearCalibrumMark(g, src, h);
    d.ent[0] = dst;
    d.f[1] = calibrum_mark_dur;
    if (g.w.get(dst, .buffs)) |bf| {
        var changed = false;
        for (&bf.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - calibrum_mark_val) < 0.02) {
                bx.* = .{};
                changed = true;
            }
        }
        if (changed) bf.settle();
        bf.add(.{ .kind = .stats, .value = calibrum_mark_val, .time = calibrum_mark_dur, .dur = calibrum_mark_dur, .src = src });
    }
}

fn clearCalibrumMark(g: *Game, src: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const old = d.ent[0];
    d.ent[0] = .none;
    d.f[1] = 0;
    if (old.isNone()) return;
    if (g.w.get(old, .buffs)) |bf| {
        var changed = false;
        for (&bf.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - calibrum_mark_val) < 0.02) {
                bx.* = .{};
                changed = true;
            }
        }
        if (changed) bf.settle();
    }
}

pub fn castWindup(h: *const comp.Hero, slot: u8) ?f32 {
    return switch (slot) {
        0 => switch (mainWeapon(h)) {
            @intFromEnum(Weapon.calibrum) => calibrum_q_ab.windup,
            @intFromEnum(Weapon.severum) => severum_q_ab.windup,
            @intFromEnum(Weapon.gravitum) => gravitum_q_ab.windup,
            @intFromEnum(Weapon.infernum) => infernum_q_ab.windup,
            else => crescendum_q_ab.windup,
        },
        3 => r_ab.windup,
        else => null,
    };
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    return if (slot == 0 or slot == 3) weaponVariant(mainWeapon(h)) else 0;
}

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn qCooldown(h: *const comp.Hero, st: data.Stats) f32 {
    const base = c.effect.levelLerp(h.level, 10.0, 8.0);
    return base * 100.0 / (100.0 + st.haste);
}

fn spendAmmo(g: *Game, e: Entity, h: *comp.Hero, amount: u8) void {
    ensureInit(h);
    const d = c.dyn(h);
    if (d.u[4] > amount) {
        d.u[4] -= amount;
        return;
    }
    const spent = d.u[0];
    d.u[0] = d.u[2];
    d.u[2] = d.u[3];
    d.u[3] = d.u[7];
    d.u[7] = spent;
    d.u[4] = max_ammo;
    d.f[0] = assemble_time;
    h.cd[0] = assemble_time;
    h.cd_max[0] = assemble_time;
    g.emit(.{ .form_swap = .{ .src = e, .form = d.u[0] } });
}

fn hasGravitumSlowedEnemy(g: *Game, src: Entity) bool {
    const my_team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team == my_team or u.kind.structure()) continue;
        if (r.get(.pos).p.dist(my_pos) > 1400 + u.radius) continue;
        for (r.get(.buffs).list) |b| {
            if (b.kind == .slow and b.time > 0 and b.src.eql(src)) return true;
        }
    }
    return false;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    // Weapon Master bonus stats scaling with Q/W/E allocations.
    s.ad += 4.0 * @as(f32, @floatFromInt(h.rank[0]));
    s.as_pct += 0.09 * @as(f32, @floatFromInt(h.rank[1]));
    s.lethality += 4.5 * @as(f32, @floatFromInt(h.rank[2]));
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (mainWeapon(h) == @intFromEnum(Weapon.calibrum)) calibrum_extra_range else 0.0;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = cursor;
    if (slot >= 4) return false;
    const d = c.dynConst(h);
    if (slot == 0) {
        if (d.f[0] > 0) return false;
        if (mainWeapon(h) == @intFromEnum(Weapon.gravitum)) return hasGravitumSlowedEnemy(g, e);
        return true;
    }
    if (slot == 1) return d.f[0] <= 0;
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    ensureInit(h);
    const d = c.dyn(h);

    // W Phase swaps mainhand and offhand weapons at any rank once CD/assemble allow.
    if (slot == 1) {
        if (h.cd[1] > 0 or d.f[0] > 0 or h.cast_lock > 0) return false;
        const m = g.w.get(e, .mover) orelse return false;
        if (m.dash_t > 0) return false;

        const tmp_w = d.u[0];
        d.u[0] = d.u[1];
        d.u[1] = tmp_w;
        const tmp_a = d.u[4];
        d.u[4] = d.u[5];
        d.u[5] = tmp_a;

        const st = g.w.get(e, .stats).?.*;
        h.cd[1] = def.abilities[1].cooldown(@max(1, h.rank[1]), st);
        h.cd_max[1] = h.cd[1];
        h.cast_lock = 0.05;
        const pos = c.posOf(g, e);
        const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
        g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 90, .a = &def.abilities[1], .src = e, .variant = weaponVariant(d.u[0]) } });
        return true;
    }
    return false;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    ensureInit(h);
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    var mod: c.kit_api.BasicAttackMod = .{
        .vfx_slot = 0,
        .vfx_variant = weaponVariant(d.u[0]),
    };

    // Consume Calibrum mark on direct basic attack for bonus offhand-infused damage.
    if (!d.ent[0].isNone() and d.f[1] > 0 and target.eql(d.ent[0])) {
        clearCalibrumMark(g, e, h);
        mod.bonus += 15.0 + 15.0 * @as(f32, @floatFromInt(@max(1, h.rank[0]))) + 0.20 * bonusAd(h, st);
        applyWeaponOnHit(g, e, h, target, d.u[1], st, false);
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 105, .a = &def.abilities[0], .src = e, .variant = weaponVariant(@intFromEnum(Weapon.calibrum)) } });
    }

    switch (d.u[0]) {
        @intFromEnum(Weapon.infernum) => mod.bonus += st.ad * 0.10,
        @intFromEnum(Weapon.crescendum) => {
            if (d.stacks.count > 0) {
                mod.bonus += st.ad * 0.06 * @as(f32, @floatFromInt(d.stacks.count));
                mod.extra_visual_shots = @intCast(@min(d.stacks.count, 4));
                d.stacks.timer = 5.0;
            }
        },
        else => {},
    }

    spendAmmo(g, e, h, 1);
    return mod;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    ensureInit(ctx.h);
    const d = c.dyn(ctx.h);
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const st = ctx.stats;
    const u = g.w.get(e, .unit).?;
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, ctx.cursor);
    const color = data.hero(h.kind).color;
    const bad = bonusAd(h, st);

    switch (ctx.slot) {
        0 => {
            // Q: Weapon-specific Moonlight skill (costs 10 ammo + level-scaled 10..8s CD).
            h.cd[0] = qCooldown(h, st);
            h.cd_max[0] = h.cd[0];
            const active_w = d.u[0];
            spendAmmo(g, e, h, @min(q_ammo_cost, d.u[4]));

            switch (active_w) {
                @intFromEnum(Weapon.calibrum) => {
                    const dmg = c.effect.levelLerp(h.level, 70.0, 160.0) +
                        c.effect.levelLerp(h.level, 0.42, 0.60) * bad + 1.0 * st.ap;
                    const proj = c.fireBolt(g, e, ctx.cursor, &calibrum_q_ab, dmg, calibrum_q_ab.speed, calibrum_q_ab.range, calibrum_q_ab.radius, false);
                    if (g.w.get(proj, .proj)) |pr| {
                        pr.color = weaponColor(active_w);
                        pr.vfx_slot = 0;
                        pr.vfx_variant = weaponVariant(active_w);
                    }
                    d.ent[2] = proj;
                },
                @intFromEnum(Weapon.severum) => {
                    d.f[2] = 1.75;
                    const strikes = @floor(6.0 + 2.0 * st.as_pct);
                    d.f[4] = strikes;
                    d.f[7] = 1.75 / @max(1.0, strikes);
                    d.f[3] = 0.0;
                    if (g.w.get(e, .buffs)) |b| {
                        b.add(.{ .kind = .ms, .value = 0.25 + 0.001 * st.ap, .time = 1.75, .src = e });
                    }
                    g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = 140, .a = &def.abilities[0], .src = e, .variant = weaponVariant(active_w) } });
                },
                @intFromEnum(Weapon.gravitum) => {
                    const dmg = c.effect.levelLerp(h.level, 50.0, 140.0) +
                        c.effect.levelLerp(h.level, 0.32, 0.50) * bad + 0.70 * st.ap;
                    g.fields.clearSlot(g, e, 0);
                    var q = g.w.query(&.{ .unit, .pos, .buffs, .health });
                    while (q.next()) |r| {
                        const tu = r.get(.unit);
                        if (!g.targetable(r.e, u.team) or tu.kind.structure()) continue;
                        const tp = r.get(.pos).p;
                        if (tp.dist(pos) > 1400 + tu.radius) continue;
                        var slowed = false;
                        for (r.get(.buffs).list) |b| {
                            if (b.kind == .slow and b.time > 0 and b.src.eql(e)) {
                                slowed = true;
                                break;
                            }
                        }
                        if (!slowed) continue;
                        g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                        _ = c.effect.applyCc(g, e, r.e, .root, 1.0, 0);
                        if (g.fields.spawnTether(e, r.e, u.team, pos, 1450, 0.28, 0, .magic)) |ti| {
                            g.fields.list[ti].slot = 0;
                            g.fields.list[ti].resolve_pull = false;
                            g.fields.list[ti].follow_owner = true;
                        }
                        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 135, .a = &def.abilities[0], .src = e, .variant = weaponVariant(active_w) } });
                    }
                },
                @intFromEnum(Weapon.infernum) => {
                    const dmg = c.effect.levelLerp(h.level, 20.0, 110.0) +
                        c.effect.levelLerp(h.level, 0.10, 0.16) * bad + 0.70 * st.ap;
                    const angle = dir.angle();
                    const hits = c.effect.queryCone(g, e, u.team, pos, angle, infernum_q_ab.range, infernum_q_ab.radius, .{});
                    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = infernum_q_ab.range, .a = &def.abilities[0], .src = e, .variant = weaponVariant(active_w) } });
                    const off_w = d.u[1];
                    const bolt_dmg = st.ad * 0.85;
                    var fired: u8 = 0;
                    for (hits.slice()) |dst| {
                        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
                        if (fired < 6) {
                            fired += 1;
                            _ = c.projectile.spawnHoming(g, .{
                                .src = e,
                                .team = u.team,
                                .start = pos.add(dir.mul(u.radius)),
                                .target = dst,
                                .speed = 1800,
                                .dmg = bolt_dmg,
                                .dtype = .physical,
                                .flags = .{ .basic = true, .proc = true },
                                .color = weaponColor(off_w),
                                .size = 24,
                                .vfx_slot = 0,
                                .vfx_variant = weaponVariant(off_w),
                            });
                            applyWeaponOnHit(g, e, h, dst, off_w, st, false);
                        }
                    }
                },
                else => { // Crescendum - Sentry turret firing offhand weapon attacks
                    const delta = ctx.cursor.sub(pos);
                    const place = if (delta.len() > crescendum_q_ab.range) pos.add(dir.mul(crescendum_q_ab.range)) else ctx.cursor;
                    const turret_ad = c.effect.levelLerp(h.level, 35.0, 125.0) +
                        c.effect.levelLerp(h.level, 0.30, 0.42) * bad + 0.50 * st.ap;
                    const sentry_tag = sentry_tag_base + d.u[1];
                    _ = c.summon.spawn(g, .{
                        .owner = e,
                        .team = u.team,
                        .kind = .turret,
                        .p = place,
                        .hp = 200.0 + 20.0 * @as(f32, @floatFromInt(h.level)),
                        .ad = turret_ad,
                        .armor = 25,
                        .mr = 25,
                        .range = 500,
                        .attack_speed = 0.85 + st.as_pct * 0.5,
                        .proj_speed = 1450,
                        .radius = 35,
                        .ttl = 20.0,
                        .tag = sentry_tag,
                        .attack_vfx_slot = 0,
                        .attack_vfx_variant = weaponVariant(d.u[1]),
                    });
                    capSentries(g, e, 2);
                    g.emit(.{ .area = .{ .p = place, .dir = dir.angle(), .radius = 120, .a = &def.abilities[0], .src = e, .variant = weaponVariant(active_w) } });
                },
            }
        },
        2 => {
            // E: Passive Queue Preview / Minor Buff (AS + Lethality pulse; rotates reserve queue in sandbox).
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{
                    .kind = .stats,
                    .stats = .{
                        .as_pct = 0.20 + 0.05 * @as(f32, @floatFromInt(r_idx)),
                        .lethality = 8.0 + 4.0 * @as(f32, @floatFromInt(r_idx)),
                    },
                    .time = 4.0,
                    .src = e,
                });
            }
            if (g.sandbox) {
                const nxt = d.u[2];
                d.u[2] = d.u[3];
                d.u[3] = d.u[7];
                d.u[7] = nxt;
            }
            g.emit(.{ .form_swap = .{ .src = e, .form = d.u[2] } });
            g.fx(pos, .{ .kind = .burst, .dur = 0.3, .radius = 100, .color = color });
        },
        3 => {
            // R: Moonlight Vigil
            d.f[8] = 0;
            const explode_r: f32 = if (h.level >= 11) 350.0 else 250.0;
            const dmg = r_ab.damage(ctx.spell.rank, .{ .ad = bad, .ap = st.ap });
            const proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = r_ab.speed,
                .range = r_ab.range,
                .width = r_ab.radius,
                .dmg = dmg,
                .dtype = .physical,
                .explode = explode_r,
                .ability = &r_ab,
                .color = weaponColor(d.u[0]),
                .size = 65,
                .vfx_slot = 3,
                .vfx_variant = weaponVariant(d.u[0]),
            });
            d.ent[1] = proj;
            d.f[5] = @floatFromInt(d.u[0]);
            d.f[6] = @floatFromInt(ctx.spell.rank);
            d.f[10] = dir.angle();
        },
        else => {},
    }
}

fn capSentries(g: *Game, owner: Entity, max_keep: u8) void {
    while (true) {
        var count: u8 = 0;
        var oldest: Entity = .none;
        var min_ttl: f32 = std.math.floatMax(f32);
        var q = g.w.query(&.{ .summon, .unit });
        while (q.next()) |r| {
            const s = r.get(.summon);
            if (!r.get(.unit).alive or !s.owner.eql(owner) or s.kind != .turret) continue;
            count += 1;
            if (s.ttl < min_ttl) {
                min_ttl = s.ttl;
                oldest = r.e;
            }
        }
        if (count <= max_keep or oldest.isNone()) break;
        if (g.w.get(oldest, .unit)) |su| su.alive = false;
        g.w.kill(oldest);
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    ensureInit(h);
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const u = g.w.get(e, .unit).?;
    const pos = c.posOf(g, e);

    d.stacks.tick(dt);
    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - dt);
    if (d.f[8] > 0) d.f[8] = @max(0.0, d.f[8] - dt);

    // Emit windup telegraphs & R levitation gate while winding up Q or R.
    if (h.cast.slot == 0) {
        if (d.f[9] == 0) {
            d.f[9] = 1;
            const c_dir = c.dirTo(pos, h.cast.at);
            const w_col = weaponColor(d.u[0]);
            const tdur = h.cast.t + dt;
            switch (d.u[0]) {
                @intFromEnum(Weapon.calibrum) => g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = tdur,
                    .radius = calibrum_q_ab.range,
                    .width = calibrum_q_ab.radius,
                    .dir = c_dir.angle(),
                    .to = pos.add(c_dir.mul(calibrum_q_ab.range)),
                    .team = u.team,
                    .color = w_col,
                }),
                @intFromEnum(Weapon.infernum) => g.fx(pos, .{
                    .kind = .telegraph_cone,
                    .dur = tdur,
                    .radius = infernum_q_ab.range,
                    .width = infernum_q_ab.radius,
                    .dir = c_dir.angle(),
                    .team = u.team,
                    .color = w_col,
                }),
                @intFromEnum(Weapon.crescendum) => {
                    const delta = h.cast.at.sub(pos);
                    const place = if (delta.len() > crescendum_q_ab.range) pos.add(c_dir.mul(crescendum_q_ab.range)) else h.cast.at;
                    g.fx(place, .{
                        .kind = .telegraph_ring,
                        .dur = tdur,
                        .radius = 120,
                        .team = u.team,
                        .color = w_col,
                    });
                },
                else => {},
            }
        }
    } else if (h.cast.slot == 3) {
        if (d.f[9] == 0) {
            d.f[9] = 1;
            d.f[8] = h.cast.t + dt;
            const r_dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + dt,
                .radius = r_ab.range,
                .width = r_ab.radius,
                .dir = r_dir.angle(),
                .to = pos.add(r_dir.mul(r_ab.range)),
                .team = u.team,
                .color = weaponColor(d.u[0]),
            });
        }
    } else {
        d.f[9] = 0;
        if (d.f[8] > 0) d.f[8] = 0;
    }

    // Clear resolved projectile trackers at end of tick (after damageSystem ran).
    if (!d.ent[1].isNone() and g.w.get(d.ent[1], .proj) == null) d.ent[1] = .none;
    if (!d.ent[2].isNone() and g.w.get(d.ent[2], .proj) == null) d.ent[2] = .none;

    // Calibrum mark timer & 1800-range follow-up snipe when targeting marked enemy.
    if (d.f[1] > 0) {
        d.f[1] -= dt;
        if (d.f[1] <= 0 or g.aliveUnit(d.ent[0]) == null) {
            clearCalibrumMark(g, e, h);
        } else if (g.w.get(e, .order)) |ord| {
            const mp = c.posOf(g, d.ent[0]);
            const mdist = mp.dist(pos);
            const wants_target = (ord.kind == .attack and ord.target.eql(d.ent[0])) or
                ord.kind == .attack_move or g.w.has(e, .bot);
            if (wants_target and mdist <= calibrum_snipe_range) {
                const reach = st.range + u.radius + (g.w.get(d.ent[0], .unit).?.radius) + extraRange(h);
                if (mdist > reach) {
                    const marked = d.ent[0];
                    clearCalibrumMark(g, e, h);
                    const snipe_dmg = st.ad + 15.0 + 15.0 * @as(f32, @floatFromInt(@max(1, h.rank[0]))) + 0.20 * bonusAd(h, st);
                    _ = c.projectile.spawnHoming(g, .{
                        .src = e,
                        .team = u.team,
                        .start = pos,
                        .target = marked,
                        .speed = 2600,
                        .dmg = snipe_dmg,
                        .dtype = .physical,
                        .flags = .{ .basic = true, .proc = true },
                        .color = weaponColor(@intFromEnum(Weapon.calibrum)),
                        .size = 26,
                        .vfx_slot = 0,
                        .vfx_variant = weaponVariant(@intFromEnum(Weapon.calibrum)),
                    });
                    applyWeaponOnHit(g, e, h, marked, d.u[1], st, false);
                }
            }
        }
    }

    // Severum Q (Onslaught) rapid alternating hits + visible alternating bolts.
    if (d.f[2] > 0) {
        d.f[2] -= dt;
        d.f[3] -= dt;
        while (d.f[3] <= 0 and d.f[4] > 0) {
            d.f[3] += @max(dt, d.f[7]);
            const rem: u8 = @intFromFloat(d.f[4]);
            d.f[4] -= 1.0;
            var tgt = c.nearestHero(g, e, pos, severum_q_ab.range);
            if (tgt.isNone()) tgt = c.nearestEnemy(g, e, pos, severum_q_ab.range);
            if (!tgt.isNone()) {
                const strike_dmg = 10.0 + 10.0 * @as(f32, @floatFromInt(@max(1, h.rank[0]))) + 0.22 * st.ad;
                g.hit(.{ .src = e, .dst = tgt, .amount = strike_dmg, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .style = .arc_slash });
                const w_used = if (rem % 2 == 0) @intFromEnum(Weapon.severum) else d.u[1];
                const tp = c.posOf(g, tgt);
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos.add(c.dirTo(pos, tp).mul(u.radius * 0.7)),
                    .target = tgt,
                    .speed = 2400,
                    .dmg = 0,
                    .dtype = .physical,
                    .flags = .{},
                    .color = weaponColor(w_used),
                    .size = 20,
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                    .vfx_slot = 0,
                    .vfx_variant = weaponVariant(w_used),
                });
                applyWeaponOnHit(g, e, h, tgt, w_used, st, w_used == @intFromEnum(Weapon.severum));
                if (w_used == @intFromEnum(Weapon.severum)) {
                    const heal_pct = c.effect.levelLerp(h.level, 0.05, 0.1775);
                    applySeverumHeal(g, e, h, strike_dmg * heal_pct);
                }
            }
        }
        if (d.f[2] <= 0) {
            d.f[2] = 0;
            d.f[4] = 0;
        }
    }

    // Crescendum Sentry turrets apply their stored offhand weapon effect on each shot.
    var sq = g.w.query(&.{ .summon, .attack, .order, .unit });
    while (sq.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(e) or s.kind != .turret or s.tag < sentry_tag_base) continue;
        if (r.get(.attack).anim > 0.95) {
            const tgt = r.get(.order).target;
            if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
                applyWeaponOnHit(g, e, h, tgt, s.tag - sentry_tag_base, st, false);
            }
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    ensureInit(h);
    const d = c.dyn(h);
    const st = g.w.get(src, .stats).?.*;

    // Calibrum Q Moonshot projectile marks the struck enemy & emits teal impact burst.
    if (flags.ability and !flags.proc and !d.ent[2].isNone()) {
        const near_q = if (g.w.get(d.ent[2], .pos)) |qp| c.posOf(g, dst).dist(qp.p) <= 240 + tu.radius else false;
        if (near_q) {
            setCalibrumMark(g, src, h, dst);
            d.ent[2] = .none;
            const dst_p = c.posOf(g, dst);
            g.emit(.{ .area = .{ .p = dst_p, .dir = c.dirTo(c.posOf(g, src), dst_p).angle(), .radius = 110, .a = &def.abilities[0], .src = src, .variant = weaponVariant(@intFromEnum(Weapon.calibrum)) } });
        }
    }

    // R Moonlight Vigil impact triggers active mainhand weapon bonus effect & weapon-tinted .area.
    if (flags.ability and !flags.proc and !d.ent[1].isNone()) {
        const near_r = if (g.w.get(d.ent[1], .pos)) |rp| c.posOf(g, dst).dist(rp.p) <= 320 + tu.radius else false;
        if (near_r) {
            d.ent[1] = .none;
            const r_w: u8 = @intFromFloat(d.f[5]);
            const r_rank: u8 = @intFromFloat(@max(1.0, d.f[6]));
            const r_idx = c.rankIdx(r_rank, 3);
            const explode_r: f32 = if (h.level >= 11) 350.0 else 250.0;
            const dst_p = c.posOf(g, dst);
            g.emit(.{ .area = .{ .p = dst_p, .dir = d.f[10], .radius = explode_r, .a = &def.abilities[3], .src = src, .variant = weaponVariant(r_w) } });
            switch (r_w) {
                @intFromEnum(Weapon.calibrum) => {
                    setCalibrumMark(g, src, h, dst);
                    const bonus = 20.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.25 * bonusAd(h, st);
                    g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .physical, .flags = .{ .proc = true }, .style = .ult_burst });
                },
                @intFromEnum(Weapon.severum) => {
                    const heal_amt = 120.0 + 60.0 * @as(f32, @floatFromInt(r_idx));
                    applySeverumHeal(g, src, h, heal_amt);
                },
                @intFromEnum(Weapon.gravitum) => {
                    _ = c.effect.applyCc(g, src, dst, .slow, 3.5, 0.75);
                },
                @intFromEnum(Weapon.infernum) => {
                    const splash = 50.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.70 * st.ad;
                    const targets = c.effect.queryCircle(g, src, c.teamOf(g, src), dst_p, 300.0, .{});
                    for (targets.slice()) |sdst| {
                        g.hit(.{ .src = src, .dst = sdst, .amount = splash, .dtype = .physical, .flags = .{ .proc = true }, .style = .ult_burst });
                    }
                },
                @intFromEnum(Weapon.crescendum) => {
                    _ = d.stacks.add(20, 6.0);
                    _ = d.stacks.add(20, 6.0);
                    _ = d.stacks.add(20, 6.0);
                    _ = d.stacks.add(20, 6.0);
                    _ = d.stacks.add(20, 6.0);
                },
                else => {},
            }
        }
    }

    // Basic attacks trigger the current mainhand weapon's passive on-hit effect.
    if (flags.basic and !flags.proc and !tu.kind.structure()) {
        if (d.u[0] == @intFromEnum(Weapon.severum)) {
            const heal_pct = c.effect.levelLerp(h.level, 0.02, 0.07);
            applySeverumHeal(g, src, h, dealt * heal_pct);
        } else {
            applyWeaponOnHit(g, src, h, dst, d.u[0], st, false);
        }
    }
}

fn applyWeaponOnHit(g: *Game, src: Entity, h: *comp.Hero, dst: Entity, weapon_id: u8, st: data.Stats, is_onslaught_main: bool) void {
    const d = c.dyn(h);
    const tu = g.w.get(dst, .unit) orelse return;
    if (!tu.alive or tu.kind.structure()) return;
    const my_team = c.teamOf(g, src);
    const src_p = c.posOf(g, src);
    const dst_p = c.posOf(g, dst);

    switch (weapon_id) {
        @intFromEnum(Weapon.calibrum) => {
            setCalibrumMark(g, src, h, dst);
        },
        @intFromEnum(Weapon.severum) => {
            if (!is_onslaught_main) {
                const heal_pct = c.effect.levelLerp(h.level, 0.02, 0.07);
                applySeverumHeal(g, src, h, st.ad * heal_pct);
            }
        },
        @intFromEnum(Weapon.gravitum) => {
            _ = c.effect.applyCc(g, src, dst, .slow, 3.5, 0.30);
        },
        @intFromEnum(Weapon.infernum) => {
            const splash_dmg = st.ad * (if (tu.kind == .hero) @as(f32, 0.75) else @as(f32, 0.90));
            const angle = c.dirTo(src_p, dst_p).angle();
            const hits = c.effect.queryCone(g, src, my_team, dst_p, angle, 320.0, 0.75, .{ .exclude = dst });
            for (hits.slice()) |sdst| {
                g.hit(.{ .src = src, .dst = sdst, .amount = splash_dmg, .dtype = .physical, .flags = .{ .proc = true }, .style = .arc_slash });
            }
        },
        @intFromEnum(Weapon.crescendum) => {
            _ = d.stacks.add(20, 5.0);
        },
        else => {},
    }
}

fn applySeverumHeal(g: *Game, src: Entity, h: *comp.Hero, raw_heal: f32) void {
    if (raw_heal <= 0) return;
    const hp = g.w.get(src, .health) orelse return;
    const amp = c.kits.healAmp(h) * c.game.items.healAmp(h, g.w.get(src, .buffs));
    const effective = raw_heal * amp;
    const overflow = @max(0.0, hp.hp + effective - hp.max);
    _ = c.effect.healUnit(g, src, src, raw_heal);
    if (overflow > 0) {
        const cap = c.effect.levelLerp(h.level, 10.0, 160.0) + 0.06 * hp.max;
        const grant = @min(overflow, @max(0.0, cap - hp.shield));
        if (grant > 0) c.effect.shieldUnit(g, src, grant, 30.0);
    }
}

pub fn aiCombo(
    g: *Game,
    e: Entity,
    h: *comp.Hero,
    st: *data.Stats,
    p: Vec2,
    slot: u8,
    a: *const data.Ability,
    tp: Vec2,
    vel: Vec2,
    dist: f32,
    ehp: *const comp.Health,
) bool {
    _ = a;
    _ = st;
    ensureInit(h);
    const d = c.dyn(h);

    switch (slot) {
        3 => if (dist <= 1200 and (ehp.hp < ehp.max * 0.85 or dist <= 750)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        0 => {
            const ok = switch (d.u[0]) {
                @intFromEnum(Weapon.calibrum) => dist <= 1350,
                @intFromEnum(Weapon.severum) => dist <= 520,
                @intFromEnum(Weapon.gravitum) => hasGravitumSlowedEnemy(g, e),
                @intFromEnum(Weapon.infernum) => dist <= 520,
                else => dist <= 600,
            };
            if (ok) {
                const at = if (d.u[0] == @intFromEnum(Weapon.crescendum))
                    p.add(c.dirTo(p, tp).mul(@min(dist * 0.5, 250.0)))
                else
                    tp.add(vel.mul(0.18));
                g.command(e, .{ .cast = .{ .slot = 0, .at = at } });
                return true;
            }
        },
        1 => {
            if (d.u[0] == @intFromEnum(Weapon.gravitum) and !hasGravitumSlowedEnemy(g, e) and dist <= 550) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
        },
        2 => if (dist <= 750) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "aphelios kit" {
    try std.testing.expectEqual(@as(usize, 4), def.abilities.len);
    try std.testing.expectEqual(@as(f32, 550), def.base.range);

    if (@hasField(data.HeroKind, "aphelios")) {
        const g = try c.testDuel(@field(data.HeroKind, "aphelios"));
        defer g.destroy();
        const me = g.player;
        const foe = g.heroes[1][0];
        const mh = g.w.get(me, .hero).?;
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        c.runSim(g, 0.1);
        mh.mp = g.w.get(me, .stats).?.mp;

        // Initial state: Calibrum (+100 range) mainhand, Severum offhand, 50/50 ammo.
        try std.testing.expectEqual(@as(u8, 0), mainWeapon(mh));
        try std.testing.expectEqual(@as(u8, 1), offWeapon(mh));
        try std.testing.expectEqual(@as(f32, calibrum_extra_range), extraRange(mh));
        try std.testing.expectEqual(@as(u8, 50), mh.kit.dyn.u[4]);
        try std.testing.expectEqual(@as(u8, 50), mh.kit.dyn.u[5]);

        // W Phase swaps Calibrum <-> Severum, clears +100 range bonus, and emits swap area event.
        g.events.clearRetainingCapacity();
        g.command(me, .{ .cast = .{ .slot = 1, .at = c.posOf(g, me) } });
        try std.testing.expectEqual(@as(u8, 1), mainWeapon(mh));
        try std.testing.expectEqual(@as(u8, 0), offWeapon(mh));
        try std.testing.expectEqual(@as(f32, 0), extraRange(mh));
        var saw_w_area = false;
        for (g.events.items) |ev| {
            if (ev == .area and ev.area.src.eql(me) and ev.area.variant == 2) saw_w_area = true;
        }
        try std.testing.expect(saw_w_area);

        // Swap back to Calibrum, fire Moonshot Q (0.40s windup telegraph, spends 10 ammo -> 40), mark enemy.
        c.runSim(g, 0.9);
        g.command(me, .{ .cast = .{ .slot = 1, .at = c.posOf(g, me) } });
        try std.testing.expectEqual(@as(u8, 0), mainWeapon(mh));
        c.runSim(g, 0.1);
        g.teleport(foe, .{ .x = 7300, .y = 7000 });
        const hp0 = g.w.get(foe, .health).?.hp;
        g.command(me, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
        c.runSim(g, 0.05);
        var saw_q_telegraph = false;
        var fq_q = g.w.query(&.{.fx});
        while (fq_q.next()) |fr| {
            if (fr.get(.fx).kind == .telegraph_rect) saw_q_telegraph = true;
        }
        try std.testing.expect(saw_q_telegraph);
        c.runSim(g, 1.0);
        try std.testing.expectEqual(@as(u8, 40), mh.kit.dyn.u[4]);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.stats));

        // Burn remaining 40 Calibrum ammo via Q casts -> cycles automatically to Gravitum (2).
        for (0..4) |_| {
            c.runSim(g, 8.5);
            g.command(me, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
            c.runSim(g, 0.50);
        }
        try std.testing.expectEqual(@as(u8, 2), mainWeapon(mh));
        try std.testing.expectEqual(@as(u8, 50), mh.kit.dyn.u[4]);

        // Gravitum basic attack slows foe, then Binding Eclipse Q roots foe.
        c.runSim(g, 1.2);
        const fhp = g.w.get(foe, .health).?;
        fhp.hp = fhp.max;
        g.teleport(me, .{ .x = 6400, .y = 7000 });
        g.teleport(foe, .{ .x = 6800, .y = 7000 });
        g.command(me, .{ .attack = foe });
        c.runSim(g, 1.5);
        g.command(me, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
        c.runSim(g, 0.5);
        try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));

        // E Queue Preview rotates reserve queue in sandbox and grants AS/lethality buff.
        const q_next_before = mh.kit.dyn.u[2];
        g.command(me, .{ .cast = .{ .slot = 2, .at = c.posOf(g, me) } });
        c.runSim(g, 0.2);
        try std.testing.expect(mh.kit.dyn.u[2] != q_next_before);

        // R Moonlight Vigil levitates during 0.60s windup, emits telegraph_rect, and damages foe.
        g.command(me, .stop);
        fhp.hp = fhp.max;
        const hp_before_r = fhp.hp;
        g.command(me, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
        c.runSim(g, 0.1);
        try std.testing.expect(mh.kit.dyn.f[8] > 0);
        c.runSim(g, 1.0);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
    }
}

//! Rumble (兰博) — The Mechanized Menace. Clean-room implementation from `docs/wiki/rumble.md`.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const style = @import("../../style.zig");

const heat_max: f32 = 150.0;
const danger_zone: f32 = 50.0;
const overheat_dur: f32 = 4.0;
const heat_decay_delay: f32 = 4.0;
const heat_decay_rate: f32 = 10.0;
const overheat_as_bonus: f32 = 0.50;

const q_range: f32 = 600;
const q_half_angle: f32 = 0.55;
const q_dur: f32 = 3.0;
const q_tick_interval: f32 = 0.5;

const w_shield_dur: f32 = 1.5;
const w_ms_dur: f32 = 1.0;

const e_range: f32 = 950;
const e_speed: f32 = 1600;
const e_width: f32 = 45;
const e_recharge: f32 = 6.0;
const e_slow_dur: f32 = 2.0;
const e_shred_dur: f32 = 4.0;

const r_range: f32 = 1700;
const r_length: f32 = 900;
const r_half_width: f32 = 175;
const r_dur: f32 = 4.5;
const r_tick_interval: f32 = 0.25;
const r_slow_amt: f32 = 0.35;

const r_rocket_count: u8 = 5;
const r_rocket_stagger: f32 = 0.09;

// DynState layout:
// f[0] = current heat (0..150)
// f[1] = overheat remaining duration (>0 means skills disabled & basic attacks empowered)
// f[2] = heat decay delay timer
// f[3] = Q remaining flame duration
// f[4] = Q tick accumulator
// f[5] = Q danger zone damage multiplier (1.0 or 1.5)
// f[6..8] = E projectile danger zone multipliers (slots 6, 7)
// f[8] = R Equalizer remaining duration
// f[9] = R tick accumulator
// f[10] = R snapshot damage per tick
// f[11] = W movement speed remaining duration (for live thruster sparks)
// u[0] = initialized flag (0 -> resets h.mp to 0 and initializes E 2-charge bank)
// u[1] = Q snapshot rank
// u[2..4] = E projectile snapshot ranks (slots 2, 3)
// u[4] = W Scrap Shield orbiting cog count (4 when shielded, 0 otherwise)
// u[5] = R Equalizer packed counters: low nibble (0x0F) rockets launched, high nibble (0xF0) landed (0..5)
// u[6] = bitmask (0x01 = E telegraph, 0x02 = R telegraph, 0x04 = next E projectile ring-buffer index)
// u[7] = Danger Zone active flag (1 when heat >= 50)
// ent[0..2] = active E projectile entities
// pt[0] = R Equalizer line start position
// pt[1] = R Equalizer direction unit vector

pub const def: data.HeroDef = .{
    .name = "兰博",
    .title = "机械公敌",
    .role = "法师",
    .lore = "驾驶改装机甲的约德尔发明家，将热量推入危险区域放大纵火与铁锚威力，过热时以强力近战轰击压制对手。",
    .passive = .{ "机械猎手", "施放技能积攒热量（上限150）。50热量以上进入危险区域使Q/W/E强化50%；达到150热量过热4秒，期间禁用技能并强化普攻造成额外魔法伤害。" },
    .base = .{
        .hp = 625,
        .mp = 150,
        .hp_regen = 1.6,
        .mp_regen = 0,
        .ad = 61,
        .armor = 36,
        .mr = 32,
        .attack_speed = 0.644,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 105,
        .mp = 0,
        .hp_regen = 0.12,
        .mp_regen = 0,
        .ad = 3.2,
        .armor = 4.7,
        .mr = 1.55,
        .as_pct = 0.0185,
    },
    .projectile_speed = 0,
    .visual_base = .darius,
    .resource = .heat,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .riftmaker, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "纵火",
            .desc = "向前方锥形喷火3秒，每0.5秒造成魔法伤害与最大生命值百分比伤害；危险区域伤害提升50%",
            .kind = .special,
            .style = .arc_slash,
            .cd = 10,
            .cd_per = 1,
            .mana = 0,
            .dmg = 15,
            .dmg_per = 6,
            .ap = 0.25,
            .dtype = .magic,
            .range = q_range,
            .radius = q_half_angle,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "废铁护盾",
            .desc = "获得护盾与移动速度加成；危险区域护盾与移速均提升50%",
            .kind = .special,
            .style = .buff_shield,
            .cd = 6,
            .mana = 0,
            .shield = 25,
            .shield_per = 30,
            .ap = 0.30,
            .ms_pct = 0.10,
            .buff_dur = w_shield_dur,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "电能铁锚",
            .desc = "最多储存2发；发射带电铁锚造成魔法伤害、减速并削减魔抗；危险区域全效果提升50%",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 0.5,
            .mana = 0,
            .dmg = 55,
            .dmg_per = 25,
            .ap = 0.50,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .cc = .slow,
            .cc_amt = 0.15,
            .cc_dur = e_slow_dur,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "平等者",
            .desc = "召唤火箭弹幕在目标路径创造持续4.5秒的灼烧区域，持续造成魔法伤害并减速35%",
            .kind = .special,
            .style = .ult_burst,
            .cd = 130,
            .cd_per = 25,
            .mana = 0,
            .dmg = 30,
            .dmg_per = 20,
            .ap = 0.0875,
            .dtype = .magic,
            .range = r_range,
            .radius = r_half_width,
            .cc = .slow,
            .cc_amt = r_slow_amt,
            .cc_dur = 0.5,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
};

fn ensureInit(h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] != 0) return;
    d.u[0] = 1;
    d.f[0] = 0;
    h.mp = 0;
    c.spellbook.initCharges(h, 2, 2, e_recharge, 2);
}

fn dangerMult(heat: f32) f32 {
    return if (heat >= danger_zone) 1.5 else 1.0;
}

fn addHeat(h: *comp.Hero, gain: f32) f32 {
    const d = c.dyn(h);
    d.f[0] = @min(heat_max, d.f[0] + gain);
    d.f[2] = heat_decay_delay;
    const mult = dangerMult(d.f[0]);
    if (d.f[0] >= heat_max) {
        d.f[1] = overheat_dur;
    }
    h.mp = d.f[0];
    return mult;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (c.dynConst(h).f[1] > 0) {
        s.as_pct += overheat_as_bonus;
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    _ = h;
    _ = slot;
    return 0;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    const d = c.dynConst(h);
    if (d.f[1] > 0) return false;
    if (slot == 2 and d.u[0] != 0 and h.spell.charges[2].charges == 0) return false;
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).f[1] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (c.dynConst(h).f[1] <= 0) return .{};
    const st = g.w.get(e, .stats).?.*;
    const lv: f32 = @floatFromInt(h.level);
    return .{
        .magic_bonus = 5.0 + 2.5 * lv + 0.25 * st.ap,
        .hit_style = .arc_slash,
    };
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    ensureInit(ctx.h);
    switch (ctx.slot) {
        0 => castQ(ctx),
        1 => castW(ctx),
        2 => castE(ctx),
        3 => castR(ctx),
        else => {},
    }
}

fn castQ(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const mult = addHeat(ctx.h, 20.0);
    if (ctx.g.w.get(ctx.e, .pos)) |pos| {
        pos.face = c.dirTo(pos.p, ctx.cursor).angle();
    }
    d.f[3] = q_dur;
    d.f[4] = 0.0;
    d.f[5] = mult;
    d.u[1] = ctx.spell.rank;
}

fn castW(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const mult = addHeat(ctx.h, 20.0);
    const rank = ctx.spell.rank;
    const r_step: f32 = @floatFromInt(rank -| 1);
    const max_hp = if (g.w.get(e, .health)) |hp| hp.max else ctx.stats.hp;

    const shield_amt = (25.0 + 30.0 * r_step + 0.30 * ctx.stats.ap + 0.04 * max_hp) * mult;
    const ms_amt = (0.10 + 0.05 * r_step) * mult;

    c.effect.shieldUnit(g, e, shield_amt, w_shield_dur);
    if (g.w.get(e, .buffs)) |b| {
        for (&b.list) |*bx| {
            if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
                bx.src = e;
            }
        }
        b.add(.{ .kind = .ms, .value = ms_amt, .time = w_ms_dur, .src = e });
    }
    d.f[11] = w_ms_dur;
}

fn castE(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);

    const mult = addHeat(ctx.h, 20.0);
    const my_pos = c.posOf(g, e);
    const dir = c.dirTo(my_pos, ctx.cursor);
    const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;

    const idx: usize = if ((d.u[6] & 0x04) != 0) 1 else 0;
    d.u[6] ^= 0x04;
    d.f[6 + idx] = mult;
    d.u[2 + idx] = ctx.spell.rank;
    const pe = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = c.teamOf(g, e),
        .start = my_pos.add(dir.mul(rad)),
        .dir = dir,
        .speed = e_speed,
        .range = e_range,
        .width = e_width,
        .dmg = ctx.dmg * mult,
        .dtype = .magic,
        .pierce = false,
        .ability = null,
        .hit_style = .bolt_magic,
        .color = ctx.spell.def.color,
    });
    if (g.w.get(pe, .proj)) |pr| {
        pr.vfx_slot = 2;
        pr.vfx_variant = if (mult > 1.0) 1 else 0;
    }
    d.ent[idx] = pe;
}

fn rLineEndpoints(my_pos: Vec2, face: f32, cursor: Vec2) struct { start: Vec2, dir: Vec2 } {
    const delta = cursor.sub(my_pos);
    const dist = delta.len();
    const dir = if (dist < 1e-4) Vec2.fromAngle(face) else delta.mul(1.0 / dist);
    const center = if (dist > r_range) my_pos.add(dir.mul(r_range)) else cursor;
    return .{ .start = center.sub(dir.mul(r_length * 0.5)), .dir = dir };
}

fn castR(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    _ = addHeat(ctx.h, 100.0);

    const my_pos = c.posOf(g, e);
    const face = g.w.get(e, .pos).?.face;
    const line = rLineEndpoints(my_pos, face, ctx.cursor);

    const r_step: f32 = @floatFromInt(ctx.spell.rank -| 1);
    d.f[8] = r_dur;
    d.f[9] = 0.22;
    d.f[10] = 30.0 + 20.0 * r_step + 0.0875 * ctx.stats.ap;
    d.pt[0] = line.start;
    d.pt[1] = line.dir;
    d.u[5] = 0;

    g.fields.clearSlot(g, e, 3);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    ensureInit(h);
    const d = c.dyn(h);

    if (d.f[1] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            d.f[1] = 0;
            d.f[0] = 0;
        }
    } else if (d.f[2] > 0) {
        d.f[2] = @max(0.0, d.f[2] - c.dt);
    } else if (d.f[0] > 0) {
        d.f[0] = @max(0.0, d.f[0] - heat_decay_rate * c.dt);
    }
    h.mp = d.f[0];
    d.f[11] = @max(0.0, d.f[11] - c.dt);
    d.u[7] = if (d.f[0] >= danger_zone) 1 else 0;
    const has_shield = if (g.w.get(e, .health)) |hp| hp.shield > 0 else false;
    d.u[4] = if (has_shield) 4 else 0;

    // Emit windup telegraphs for E (harpoon line) and R (Equalizer bombardment corridor).
    if (h.cast.slot == 2) {
        if ((d.u[6] & 0x01) == 0) {
            d.u[6] |= 0x01;
            const my_pos = c.posOf(g, e);
            const e_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = e_range,
                .width = e_width,
                .dir = e_dir.angle(),
                .to = my_pos.add(e_dir.mul(e_range)),
                .team = c.teamOf(g, e),
                .color = style.vfx_pal.ice,
            });
        }
    } else {
        d.u[6] &= ~@as(u8, 0x01);
    }

    if (h.cast.slot == 3) {
        if ((d.u[6] & 0x02) == 0) {
            d.u[6] |= 0x02;
            const my_pos = c.posOf(g, e);
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            const line = rLineEndpoints(my_pos, face, h.cast.at);
            g.fx(line.start, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = r_length,
                .width = r_half_width,
                .dir = line.dir.angle(),
                .to = line.start.add(line.dir.mul(r_length)),
                .team = c.teamOf(g, e),
                .color = style.vfx_pal.flame,
            });
        }
    } else {
        d.u[6] &= ~@as(u8, 0x02);
    }

    tickQ(g, e, h, d);
    tickR(g, e, h, d);

    for (0..2) |i| {
        if (!d.ent[i].isNone() and g.w.get(d.ent[i], .proj) == null) {
            d.ent[i] = .none;
        }
    }
}

fn tickQ(g: *Game, e: Entity, h: *comp.Hero, d: *c.kits.DynState) void {
    _ = h;
    if (d.f[3] <= 0) return;
    d.f[3] = @max(0.0, d.f[3] - c.dt);
    d.f[4] -= c.dt;
    if (d.f[4] > 0) return;
    d.f[4] += q_tick_interval;

    const pos = g.w.get(e, .pos) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const q_base = [5]f32{ 15, 21, 25, 33, 40 };
    const rank = @max(@as(u8, 1), d.u[1]);
    const r_step: f32 = @floatFromInt(rank - 1);
    const base_dmg = q_base[c.rankIdx(rank, 5)] + 0.25 * st.ap;
    const max_hp_pct = 0.015 + 0.00125 * r_step;
    const mult = if (d.f[5] > 0) d.f[5] else 1.0;

    const targets = c.effect.queryCone(g, e, c.teamOf(g, e), pos.p, pos.face, q_range, q_half_angle, .{});
    for (targets.slice()) |dst| {
        const dst_max = if (g.w.get(dst, .health)) |hp| hp.max else 0;
        const total = (base_dmg + max_hp_pct * dst_max) * mult;
        g.hit(.{ .src = e, .dst = dst, .amount = total, .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
    }
    g.emit(.{ .area = .{
        .p = pos.p,
        .dir = pos.face,
        .radius = q_range,
        .a = &def.abilities[0],
        .src = e,
        .variant = if (mult > 1.0) 1 else 0,
    } });
}

fn tickR(g: *Game, e: Entity, h: *comp.Hero, d: *c.kits.DynState) void {
    _ = h;
    if (d.f[8] <= 0) return;
    const start = d.pt[0];
    const dir = d.pt[1];
    const elapsed = r_dur - d.f[8];
    var launched: u8 = d.u[5] & 0x0F;
    var landed: u8 = (d.u[5] >> 4) & 0x0F;
    while (launched < r_rocket_count and elapsed + 1e-4 >= @as(f32, @floatFromInt(launched)) * r_rocket_stagger) {
        const idx: f32 = @floatFromInt(launched);
        const seg_p = start.add(dir.mul(75.0 + idx * 187.5));
        const sky_p = seg_p.sub(dir.mul(140.0));
        g.fx(seg_p, .{
            .kind = .sky_drop,
            .dur = 0.28,
            .radius = 110.0,
            .color = style.vfx_pal.flame,
            .dir = dir.angle(),
            .to = sky_p,
            .team = c.teamOf(g, e),
            .up = 14.0,
        });
        launched += 1;
    }
    while (landed < r_rocket_count and elapsed + 1e-4 >= @as(f32, @floatFromInt(landed)) * r_rocket_stagger + 0.22) {
        if (landed == 2) {
            const team = c.teamOf(g, e);
            const end = start.add(dir.mul(r_length));
            if (g.fields.spawnGroundZone(e, team, start, r_half_width, @max(0.5, d.f[8]), 0, 0, .magic)) |fi| {
                const fl = &g.fields.list[fi];
                fl.slot = 3;
                fl.shape = .segment;
                fl.p2 = end;
                fl.half_width = r_half_width;
                fl.dir = dir.angle();
            }
        }
        const idx: f32 = @floatFromInt(landed);
        const seg_p = start.add(dir.mul(75.0 + idx * 187.5));
        g.emit(.{ .area = .{
            .p = seg_p,
            .dir = dir.angle(),
            .radius = r_half_width,
            .a = &def.abilities[3],
            .src = e,
            .variant = 0,
        } });
        landed += 1;
    }
    d.u[5] = (landed << 4) | launched;

    d.f[8] = @max(0.0, d.f[8] - c.dt);
    d.f[9] -= c.dt;
    if (d.f[9] > 0) return;
    d.f[9] += r_tick_interval;

    const targets = c.effect.queryRect(g, e, c.teamOf(g, e), start, dir.angle(), r_length, r_half_width, .{});
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[10], .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
        _ = c.effect.applyCc(g, e, dst, .slow, 0.5, r_slow_amt);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    if (!flags.ability or dealt <= 0) return;
    const d = c.dyn(h);
    const dst_pos = c.posOf(g, dst);

    for (0..2) |i| {
        const pe = d.ent[i];
        if (pe.isNone()) continue;
        const ppos = g.w.get(pe, .pos) orelse continue;
        if (ppos.p.dist(dst_pos) > 155) continue;

        const rank = @max(@as(u8, 1), d.u[2 + i]);
        const r_step: f32 = @floatFromInt(rank - 1);
        const mult = if (d.f[6 + i] > 0) d.f[6 + i] else 1.0;
        const slow_amt = (0.15 + 0.05 * r_step) * mult;
        const shred_pct = (0.10 + 0.02 * r_step) * mult;

        _ = c.effect.applyCc(g, src, dst, .slow, e_slow_dur, slow_amt);
        if (g.w.get(dst, .buffs)) |tb| {
            for (&tb.list) |*b| {
                if (b.kind == .stats and b.src.eql(src)) b.* = .{};
            }
            tb.settle();
            const cur_mr = if (g.w.get(dst, .stats)) |ts| @max(0.0, ts.mr) else 0;
            const shred_amt = cur_mr * shred_pct;
            if (shred_amt > 0) {
                tb.add(.{ .kind = .stats, .time = e_shred_dur, .stats = .{ .mr = -shred_amt }, .src = src });
            }
        }
        d.ent[i] = .none;
        break;
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const d = c.dynConst(ctx.h);
    if (d.f[1] > 0) return false;
    const my_hp = g.w.get(e, .health) orelse return false;

    switch (ctx.slot) {
        3 => if (dist <= r_range * 0.94 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85 or dist <= 900)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        2 => if ((d.u[0] == 0 or ctx.h.spell.charges[2].charges > 0) and dist <= e_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        0 => if (dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        1 => if (dist <= 650 and (my_hp.hp < my_hp.max * 0.9 or dist > ctx.st.range + 80 or d.f[0] < 130)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "Rumble heat Danger Zone empowers Q/W and 150 heat triggers Overheat" {
    const g = try c.testDuel(.rumble);
    defer g.destroy();

    const h = g.w.get(g.player, .hero).?;
    const foe = g.heroes[1][0];
    const my_pos = c.posOf(g, g.player);
    g.teleport(foe, my_pos.add(.{ .x = 300, .y = 0 }));
    g.tick();

    try std.testing.expectApproxEqAbs(@as(f32, 0), h.mp, 0.1);

    // W (+20 heat) -> E (+20 heat) -> E (+20 heat = 60, Danger Zone!)
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = my_pos } });
    c.runSim(g, 0.25);
    const shield_normal = g.w.get(g.player, .health).?.shield;
    try std.testing.expect(shield_normal > 0);
    try std.testing.expect(h.mp >= 15);

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.6);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.4);
    try std.testing.expect(h.mp >= 50);

    // W in Danger Zone gives 50% bigger shield (keep heat >= 50 via Q before W CD finishes).
    c.runSim(g, 3.5);
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 2.7);
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = my_pos } });
    c.runSim(g, 0.35);
    const shield_dz = g.w.get(g.player, .health).?.shield;
    try std.testing.expect(shield_dz > shield_normal * 1.4);

    // R (+100 heat) pushes to 150 -> triggers Overheat.
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);

    try std.testing.expect(c.dynConst(h).f[1] > 0);
    try std.testing.expect(!canCast(g, g.player, h, 0, null));
    try std.testing.expect(empoweredAttack(g, g.player, h));
    const mod = modifyBasicAttack(g, g.player, h, foe);
    try std.testing.expect(mod.magic_bonus > 20);
}

test "Rumble Q cone burns and E dual charges slow and shred MR" {
    const g = try c.testDuel(.rumble);
    defer g.destroy();

    const foe = g.heroes[1][0];
    const my_pos = c.posOf(g, g.player);
    g.teleport(foe, my_pos.add(.{ .x = 400, .y = 0 }));
    g.tick();

    const mr_before = g.w.get(foe, .stats).?.mr;
    const hp_before = g.w.get(foe, .health).?.hp;

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.55);
    g.w.flush();

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(foe, .stats).?.mr < mr_before);

    // Second E charge fires within 0.6s, then Q burns over 3s.
    c.runSim(g, 0.2);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    const hp_pre_q = g.w.get(foe, .health).?.hp;
    c.runSim(g, 2.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_pre_q);
}

test "Rumble R Equalizer creates sustained burning and slowing path" {
    const g = try c.testDuel(.rumble);
    defer g.destroy();

    const foe = g.heroes[1][0];
    const my_pos = c.posOf(g, g.player);
    const target_pos = my_pos.add(.{ .x = 800, .y = 800 });
    g.teleport(foe, target_pos);
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = target_pos } });
    g.tick();
    var saw_r_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);

    var area_count: u8 = 0;
    var saw_sky_drop = false;
    for (0..60) |_| {
        g.events.clearRetainingCapacity();
        g.tick();
        var fq_drop = g.w.query(&.{.fx});
        while (fq_drop.next()) |r| if (r.get(.fx).kind == .sky_drop) {
            saw_sky_drop = true;
        };
        for (g.events.items) |ev| switch (ev) {
            .area => |a| if (a.src.eql(g.player)) {
                area_count += 1;
            },
            else => {},
        };
    }

    try std.testing.expect(saw_sky_drop);
    try std.testing.expectEqual(@as(u8, r_rocket_count), area_count);
    var slot3_fields: u8 = 0;
    var has_segment = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(g.player) and f.slot == 3) {
            slot3_fields += 1;
            if (f.shape == .segment) has_segment = true;
        }
    }
    try std.testing.expectEqual(@as(u8, 1), slot3_fields);
    try std.testing.expect(has_segment);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before - 100);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "Rumble E emits telegraph_rect and tags projectile VFX slot and hit style" {
    const g = try c.testDuel(.rumble);
    defer g.destroy();

    const foe = g.heroes[1][0];
    const my_pos = c.posOf(g, g.player);
    g.teleport(foe, my_pos.add(.{ .x = 500, .y = 0 }));
    g.tick();

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    g.tick();
    var saw_e_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_e_telegraph = true;
    };
    try std.testing.expect(saw_e_telegraph);

    c.runSim(g, 0.25);
    var saw_proj = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |r| {
        const pr = r.get(.proj);
        if (pr.src.eql(g.player) and pr.vfx_slot == 2 and pr.hit_style == .bolt_magic) saw_proj = true;
    }
    try std.testing.expect(saw_proj);
}

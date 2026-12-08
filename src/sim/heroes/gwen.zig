//! Gwen — AP melee skirmisher with Thousand Cuts max-HP magic + hero heal, Q multi-snip cone with center true damage, W Hallowed Mist untargetability + resists, E dash + attack steroid, and R 3-cast Needlework.
const c = @import("common.zig");
const style = @import("../../style.zig");

const std = c.std;

const passive_base_pct: f32 = 0.01;
const passive_ap_per_ap: f32 = 0.00006; // +0.6% per 100 AP
const passive_heal_frac: f32 = 0.50;
const passive_wild_cap_base: f32 = 10.0;
const passive_wild_cap_ap: f32 = 0.15;

const q_max_stacks: u8 = 4;
const q_stack_dur: f32 = 6.0;
const q_snip_interval: f32 = 0.065;
const q_center_half_w: f32 = 65.0;
const q_final_base = [5]f32{ 60, 85, 110, 135, 160 };

const w_dur: f32 = 4.0;
const w_radius: f32 = 450.0;
const w_ms_bonus: f32 = 0.15;

const e_buff_dur: f32 = 4.0;
const e_extra_range: f32 = 75.0;
const e_as_bonus = [5]f32{ 0.20, 0.35, 0.50, 0.65, 0.80 };
const e_onhit_base: f32 = 15.0;
const e_onhit_ap: f32 = 0.20;
const e_cd_refund: f32 = 0.50;

const r_recast_window: f32 = 6.0;
const r_windup: f32 = 0.20;
const r_spread: f32 = 0.065;

const dyn_w_t: usize = 0;
const dyn_e_t: usize = 1;
const dyn_q_t: usize = 2;
const dyn_q_angle: usize = 3;
const dyn_q_snip_dmg: usize = 4;
const dyn_q_final_dmg: usize = 5;
const dyn_r_windup: usize = 6;
const dyn_r_dir: usize = 7;
const dyn_r_dmg: usize = 8;
const dyn_r_count: usize = 9;
const dyn_tele_q: usize = 10;
const dyn_tele_r: usize = 11;

const dyn_w_active: usize = 0;
const dyn_w_inside: usize = 1;
const dyn_w_rank: usize = 2;
const dyn_e_rank: usize = 3;
const dyn_e_refund: usize = 4;
const dyn_q_left: usize = 5;
const dyn_r_needles: usize = 6;
const dyn_w_moved: usize = 7;

pub const def: c.data.HeroDef = .{
    .name = "格温",
    .title = "灵罗娃娃",
    .role = "魔法 · 战士/刺客",
    .lore = "银剪裁雾，金针引线；灵罗娃娃以圣光迷雾护身，千刃剪碎一切阻拦。",
    .passive = .{ "千刃", "普攻与技能附带目标最大生命值魔法伤害，命中英雄时回复造成伤害的 50%" },
    .base = .{
        .hp = 620,
        .mp = 330,
        .hp_regen = 1.8,
        .mp_regen = 1.6,
        .ad = 63,
        .armor = 36,
        .mr = 32,
        .attack_speed = 0.69,
        .ms = 340,
        .range = 150,
    },
    .per = .{
        .hp = 109,
        .mp = 40,
        .hp_regen = 0.18,
        .mp_regen = 0.14,
        .ad = 3.0,
        .armor = 4.9,
        .mr = 2.05,
        .as_pct = 0.0225,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "剪刀连击",
            .desc = "消耗普攻积攒的层数连剪 2-6 次，最后一剪造成高额伤害；中轴线半数转为真实伤害",
            .kind = .special,
            .style = .arc_slash,
            .cd = 6.5,
            .cd_per = 0.75,
            .mana = 40,
            .dmg = 10,
            .dmg_per = 3.5,
            .ap = 0.05,
            .dtype = .magic,
            .range = 450,
            .radius = 0.55,
            .windup = 0.45,
            .recover = 0.10,
        },
        .{
            .name = "圣光迷雾",
            .desc = "召唤圣光迷雾持续 4 秒，身处其中获得双抗与移速加成，且圈外敌人无法选取或伤害自身",
            .kind = .special,
            .style = .wall_field,
            .cd = 22,
            .cd_per = 1,
            .mana = 60,
            .radius = w_radius,
            .windup = 0,
            .recover = 0,
            .buff_dur = w_dur,
        },
        .{
            .name = "踏跳斩",
            .desc = "向前突进并强化 4 秒内普攻，获得攻速、额外射程与附带魔法伤害；首击命中返还半数冷却",
            .kind = .special,
            .style = .dash_strike,
            .cd = 13,
            .cd_per = 0.5,
            .mana = 35,
            .dmg = 15,
            .dmg_per = 0,
            .ap = 0.20,
            .dtype = .magic,
            .range = 400,
            .speed = 1350,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "穿针引线",
            .desc = "6 秒内最多激活三次，依次射出 1/3/5 枚穿透针刺造成魔法伤害与减速，并触发千刃",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 30,
            .dmg_per = 20,
            .ap = 0.10,
            .dtype = .magic,
            .range = 1350,
            .radius = 70,
            .speed = 1800,
            .windup = r_windup,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.45,
            .cc_dur = 1.5,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_ring,
        .boots,
        .riftmaker,
        .ionian_boots,
        .rabadons,
        .zhonyas,
        .void_staff,
        .liandrys,
    },
};

fn applyThousandCuts(g: *c.Game, src: c.Entity, dst: c.Entity, st: c.data.Stats) void {
    const tu = g.w.get(dst, .unit) orelse return;
    if (!tu.alive or tu.kind.structure()) return;
    if (!g.targetable(dst, c.teamOf(g, src))) return;
    if (c.kits.blocksDamage(g, dst, src) or c.kits.realmIsolated(g, src, dst)) return;
    const thp = g.w.get(dst, .health) orelse return;

    const pct = passive_base_pct + passive_ap_per_ap * st.ap;
    var raw = thp.max * pct;
    if (tu.kind.wild()) raw = @min(raw, passive_wild_cap_base + passive_wild_cap_ap * st.ap);
    if (raw <= 0) return;

    g.hit(.{
        .src = src,
        .dst = dst,
        .amount = raw,
        .dtype = .magic,
        .flags = .{ .proc = true },
        .style = .arc_slash,
    });
    if (tu.kind == .hero) {
        var dst_st = (g.w.get(dst, .stats) orelse return).*;
        dst_st.mr = @max(0.0, dst_st.mr - c.game.items.flatMagicPen(g.w.get(src, .hero)));
        const mitigated = c.combat.mitigate(raw, .magic, st, dst_st) * c.kits.damageMult(g, dst, .magic);
        _ = c.effect.healUnit(g, src, src, mitigated * passive_heal_frac);
    }
}

fn deliverQSnip(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[dyn_q_left] == 0) return;
    const is_final = d.u[dyn_q_left] == 1;
    const snip_variant: u8 = if (is_final) 2 else @intCast(d.u[dyn_q_left] % 2);
    d.u[dyn_q_left] -= 1;
    d.f[dyn_q_t] = if (d.u[dyn_q_left] > 0) q_snip_interval else 0;

    const a = &def.abilities[0];
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const angle = d.f[dyn_q_angle];
    const dir = c.Vec2.fromAngle(angle);
    const perp = c.Vec2.init(-dir.y, dir.x);
    const dmg = if (is_final) d.f[dyn_q_final_dmg] else d.f[dyn_q_snip_dmg];

    const targets = c.effect.queryCone(g, e, team, p, angle, a.range, a.radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const dp = c.posOf(g, dst).sub(p);
        const du = g.w.get(dst, .unit) orelse continue;
        if (@abs(dp.dot(perp)) <= q_center_half_w + du.radius) {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            g.hit(.{ .src = e, .dst = dst, .amount = dmg * 0.5, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = a.style });
        } else {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        }
    }
    g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = a.range, .a = a, .src = e, .left = d.u[dyn_q_left], .variant = snip_variant } });
}

fn fireNeedles(g: *c.Game, src: c.Entity, cursor: c.Vec2, a: *const c.data.Ability, dmg: f32, count: u8, vfx_variant: u8) void {
    const p = c.posOf(g, src);
    const u = g.w.get(src, .unit) orelse return;
    const base_angle = c.dirTo(p, cursor).angle();
    const half: f32 = @as(f32, @floatFromInt(count - 1)) * 0.5;
    for (0..count) |i| {
        const off = (@as(f32, @floatFromInt(i)) - half) * r_spread;
        const dir = c.Vec2.fromAngle(base_angle + off);
        _ = c.projectile.spawnLinear(g, .{
            .src = src,
            .team = u.team,
            .start = p.add(dir.mul(u.radius)),
            .dir = dir,
            .speed = a.speed,
            .range = a.range,
            .width = a.radius,
            .dmg = dmg,
            .dtype = a.dtype,
            .pierce = true,
            .ability = a,
            .color = a.color,
            .size = 32,
            .vfx_variant = vfx_variant,
            .vfx_slot = 3,
        });
    }
}

fn emitRTelegraph(g: *c.Game, e: c.Entity, pos: c.Vec2, dir_ang: f32, dur: f32) void {
    const a = &def.abilities[3];
    const team = c.teamOf(g, e);
    g.fx(pos, .{
        .kind = .telegraph_rect,
        .dur = dur,
        .radius = a.range,
        .width = a.radius,
        .dir = dir_ang,
        .to = pos.add(c.Vec2.fromAngle(dir_ang).mul(a.range)),
        .team = team,
        .color = style.vfx_pal.ice,
    });
}

fn moveMistField(g: *c.Game, e: c.Entity, to: c.Vec2) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(e) and f.left > 0) {
            f.p = to;
        }
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    d.stacks.tick(c.dt);
    if (d.recast.tick(c.dt)) |_| {
        d.u[dyn_r_needles] = 0;
    }

    if (h.cast.slot == 0) {
        if (d.f[dyn_tele_q] == 0) {
            d.f[dyn_tele_q] = 1;
            const a = &def.abilities[0];
            const q_ang = c.dirTo(pos, h.cast.at).angle();
            const dur = h.cast.t + c.dt;
            g.fx(pos, .{ .kind = .telegraph_cone, .dur = dur, .radius = a.range, .width = a.radius, .dir = q_ang, .team = team, .color = style.vfx_pal.ice });
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = dur, .radius = a.range, .width = q_center_half_w, .dir = q_ang, .to = pos.add(c.Vec2.fromAngle(q_ang).mul(a.range)), .team = team, .color = style.moon });
        }
    } else {
        d.f[dyn_tele_q] = 0;
    }

    if (h.cast.slot == 3) {
        if (d.f[dyn_tele_r] == 0) {
            d.f[dyn_tele_r] = 1;
            emitRTelegraph(g, e, pos, c.dirTo(pos, h.cast.at).angle(), h.cast.t + c.dt);
        }
    } else {
        d.f[dyn_tele_r] = 0;
    }

    if (d.f[dyn_r_windup] > 0) {
        const alive = if (g.w.get(e, .unit)) |u| u.alive else false;
        const blocked = if (g.w.get(e, .buffs)) |b| c.effect.blocksCast(b) else false;
        if (!alive or blocked) {
            d.f[dyn_r_windup] = 0;
            d.f[dyn_r_count] = 0;
        } else {
            d.f[dyn_r_windup] -= c.dt;
            if (d.f[dyn_r_windup] <= 0) {
                d.f[dyn_r_windup] = 0;
                const count: u8 = @intFromFloat(@round(d.f[dyn_r_count]));
                const dir = d.f[dyn_r_dir];
                const sp = c.spellbook.resolveSlot(h, 3);
                const vfx_var: u8 = if (count == 3) 1 else 2;
                g.emit(.{ .release = .{ .src = e, .slot = 3, .p = pos, .dir = dir, .a = sp.def, .variant = vfx_var } });
                fireNeedles(g, e, pos.add(c.Vec2.fromAngle(dir).mul(500.0)), sp.def, d.f[dyn_r_dmg], count, vfx_var);
                d.u[dyn_r_needles] = if (count == 3) 5 else 0;
            }
        }
    }

    if (d.u[dyn_w_active] == 1) {
        d.f[dyn_w_t] -= c.dt;
        if (d.f[dyn_w_t] <= 0) {
            d.u[dyn_w_active] = 0;
            d.u[dyn_w_inside] = 0;
            d.u[dyn_w_moved] = 0;
            d.f[dyn_w_t] = 0;
            g.fields.clearSlot(g, e, 1);
        } else if (pos.dist(d.pt[0]) > w_radius) {
            if (d.u[dyn_w_moved] == 0) {
                d.u[dyn_w_moved] = 1;
                d.pt[0] = pos;
                d.u[dyn_w_inside] = 1;
                moveMistField(g, e, pos);
                g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_radius, .a = &def.abilities[1], .src = e, .variant = 1 } });
            } else {
                d.u[dyn_w_inside] = 0;
            }
        } else {
            d.u[dyn_w_inside] = 1;
        }
    }

    if (d.f[dyn_e_t] > 0) {
        if (d.u[dyn_e_refund] == 2) {
            const dashing = if (g.w.get(e, .mover)) |mv| mv.dash_t > 0 else false;
            if (!dashing) {
                d.u[dyn_e_refund] = 1;
                const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
                g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 180.0, .a = &def.abilities[2], .src = e, .variant = 2 } });
            }
        }
        d.f[dyn_e_t] = @max(0.0, d.f[dyn_e_t] - c.dt);
        if (d.f[dyn_e_t] <= 0) d.u[dyn_e_refund] = 0;
    }

    if (d.u[dyn_q_left] > 0) {
        if (g.w.get(e, .buffs)) |b| if (b.has(.stasis)) {
            d.u[dyn_q_left] = 0;
            d.f[dyn_q_t] = 0;
            return;
        };
        d.f[dyn_q_t] -= c.dt;
        if (d.f[dyn_q_t] <= 0) deliverQSnip(g, e, h);
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[dyn_w_active] == 1 and d.u[dyn_w_inside] == 1) {
        const r = c.rankIdx(d.u[dyn_w_rank], 5);
        const resist = 22.0 + 2.0 * @as(f32, @floatFromInt(r)) + 0.07 * s.ap;
        s.armor += resist;
        s.mr += resist;
        s.ms *= 1.0 + w_ms_bonus;
    }
    if (d.f[dyn_e_t] > 0) {
        const r = c.rankIdx(d.u[dyn_e_rank], 5);
        s.as_pct += e_as_bonus[r];
    }
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[dyn_e_t] > 0) e_extra_range else 0.0;
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[dyn_e_t] > 0;
}

pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    if (d.u[dyn_w_active] == 0 or d.u[dyn_w_inside] == 0) return false;
    const u = g.w.get(e, .unit) orelse return false;
    const enemy_team = 1 - u.team;
    for (g.heroes[enemy_team]) |fe| {
        const fu = g.w.get(fe, .unit) orelse continue;
        if (!fu.alive) continue;
        if (c.posOf(g, fe).dist(d.pt[0]) <= w_radius) return false;
    }
    return true;
}

pub fn blocksDamage(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, src: c.Entity) bool {
    _ = dst;
    const d = c.dynConst(h);
    if (d.u[dyn_w_active] == 0 or d.u[dyn_w_inside] == 0) return false;
    if (src.isNone()) return false;
    const spos = g.w.get(src, .pos) orelse return false;
    return spos.p.dist(d.pt[0]) > w_radius;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dynConst(h);
    if (d.f[dyn_e_t] <= 0) return .{};
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    return .{
        .magic_bonus = e_onhit_base + e_onhit_ap * st.ap,
        .hit_style = .dash_strike,
    };
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    _ = d.stacks.add(q_max_stacks, q_stack_dur);
    if (d.f[dyn_e_t] > 0) {
        if (d.u[dyn_e_refund] >= 1) {
            d.u[dyn_e_refund] = 0;
            h.cd[2] *= (1.0 - e_cd_refund);
        }
        const p = c.posOf(g, e);
        const dir = c.dirTo(p, c.posOf(g, target)).angle();
        g.emit(.{ .area = .{ .p = p, .dir = dir, .radius = 225.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
    }
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    applyThousandCuts(g, e, target, st);
}

pub fn onDamageDealt(
    g: *c.Game,
    src: c.Entity,
    dst: c.Entity,
    h: *c.comp.Hero,
    tu: *const c.comp.Unit,
    dealt: f32,
    flags: c.comp.DamageFlags,
) void {
    _ = h;
    _ = dealt;
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    const st = if (g.w.get(src, .stats)) |s| s.* else c.data.Stats{};
    applyThousandCuts(g, src, dst, st);
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 1) {
        if (d.u[dyn_w_active] == 1 and d.u[dyn_w_moved] == 0) {
            const p = c.posOf(g, e);
            d.u[dyn_w_moved] = 1;
            d.pt[0] = p;
            d.u[dyn_w_inside] = 1;
            moveMistField(g, e, p);
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = w_radius, .a = &def.abilities[1], .src = e, .variant = 1 } });
            return true;
        }
        return false;
    }
    if (slot != 3) return false;
    if (!d.recast.active()) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    if (h.cast.slot < 4 or h.cast_lock > 0 or d.f[dyn_r_windup] > 0) {
        h.queued = .{ .slot = slot, .at = cursor, .until = g.time + 0.35 };
        return true;
    }
    const stage = d.recast.advance(r_recast_window);
    const count: u8 = if (stage == 1) 3 else 5;
    const sp = c.spellbook.resolveSlot(h, 3);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const dmg = c.spellbook.computeDamage(sp, st);
    const pos = c.posOf(g, e);
    const dir_ang = c.dirTo(pos, cursor).angle();
    if (g.w.get(e, .pos)) |pcomp| pcomp.face = dir_ang;
    h.cast_lock = r_windup + 0.10;
    d.f[dyn_r_windup] = r_windup;
    d.f[dyn_r_dir] = dir_ang;
    d.f[dyn_r_dmg] = dmg;
    d.f[dyn_r_count] = @floatFromInt(count);
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = pos, .dir = dir_ang, .a = sp.def, .variant = stage } });
    emitRTelegraph(g, e, pos, dir_ang, r_windup + c.dt);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            const bonus = d.stacks.consume(q_max_stacks);
            const r = c.rankIdx(ctx.spell.rank, 5);
            d.f[dyn_q_angle] = c.dirTo(p, ctx.cursor).angle();
            d.f[dyn_q_snip_dmg] = ctx.dmg;
            d.f[dyn_q_final_dmg] = q_final_base[r] + 0.35 * ctx.stats.ap;
            d.u[dyn_q_left] = 2 + bonus;
            deliverQSnip(ctx.g, ctx.e, ctx.h);
        },
        1 => {
            d.pt[0] = p;
            d.f[dyn_w_t] = w_dur;
            d.u[dyn_w_active] = 1;
            d.u[dyn_w_inside] = 1;
            d.u[dyn_w_rank] = ctx.spell.rank;
            d.u[dyn_w_moved] = 0;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            if (ctx.g.fields.spawnGroundZone(ctx.e, c.teamOf(ctx.g, ctx.e), p, w_radius, w_dur, 0, 0, .magic)) |fi| {
                ctx.g.fields.list[fi].slot = 1;
            }
        },
        2 => {
            _ = c.effect.dashUnit(ctx.g, ctx.e, .{
                .cursor = ctx.cursor,
                .range = ctx.spell.def.range,
                .speed = ctx.spell.def.speed,
                .wall_mode = .cross_if_landable,
            });
            if (ctx.g.w.get(ctx.e, .attack)) |at| at.cd = 0;
            d.f[dyn_e_t] = e_buff_dur;
            d.u[dyn_e_rank] = ctx.spell.rank;
            d.u[dyn_e_refund] = 2;
        },
        3 => {
            fireNeedles(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, 1, 0);
            const full_cd = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
            d.recast.arm(full_cd, r_recast_window, 3);
            d.u[dyn_r_needles] = 3;
        },
        else => {},
    }
}

pub fn aiCombo(
    g: *c.Game,
    e: c.Entity,
    h: *c.comp.Hero,
    st: *c.data.Stats,
    p: c.Vec2,
    slot: u8,
    a: *const c.data.Ability,
    tp: c.Vec2,
    vel: c.Vec2,
    dist: f32,
    ehp: *const c.comp.Health,
) bool {
    const d = c.dynConst(h);
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= a.range * 0.88 and (d.stacks.count >= 2 or dist <= 280)) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.1)) } });
            return true;
        },
        1 => if (d.u[dyn_w_active] == 0 and dist <= 600 and (my_hp.hp < my_hp.max * 0.80 or dist > st.range + 100)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= a.range + st.range + e_extra_range and dist > st.range * 0.5) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => {
            if (d.recast.active() and dist <= a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.2)) } });
                return true;
            }
            if (!d.recast.active() and dist <= a.range * 0.90 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.2)) } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

// ----------------------------------------------------------------------- tests

fn setupDummy(g: *c.Game, foe: c.Entity, at: c.Vec2) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, at);
    c.runSim(g, 0.05);
    if (g.w.get(foe, .health)) |hp| hp.hp = hp.max;
    if (g.w.get(foe, .hero)) |fh| fh.mp = g.w.get(foe, .stats).?.mp;
    if (g.w.get(g.player, .health)) |hp| hp.hp = hp.max;
    if (g.w.get(g.player, .hero)) |ph| ph.mp = g.w.get(g.player, .stats).?.mp;
}

test "gwen passive Thousand Cuts deals bonus magic damage and heals on hero hits" {
    const g = try c.testDuel(.gwen);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, c.posOf(g, p).add(.{ .x = 120, .y = 0 }));

    const php = g.w.get(p, .health).?;
    const fhp = g.w.get(foe, .health).?;
    php.hp = php.max * 0.5;
    const hp_before = php.hp;
    const fhp_before = fhp.hp;

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    c.runSim(g, 0.05);

    try std.testing.expect(fhp.hp < fhp_before - 50.0);
    try std.testing.expect(php.hp > hp_before + 5.0);
    try std.testing.expect(c.dynConst(g.w.get(p, .hero).?).stacks.count >= 1);
}

test "gwen Q Snip Snip consumes stacks and delivers multi-snip damage" {
    const g = try c.testDuel(.gwen);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const foe_pos = c.posOf(g, p).add(.{ .x = 220, .y = 0 });
    setupDummy(g, foe, foe_pos);

    const h = g.w.get(p, .hero).?;
    for (0..4) |_| _ = c.dyn(h).stacks.add(4, 6.0);
    try std.testing.expectEqual(@as(u8, 4), c.dynConst(h).stacks.count);

    const fhp = g.w.get(foe, .health).?;
    const hp0 = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    c.runSim(g, 0.10);
    var saw_q_cone = false;
    var saw_q_center = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_cone) saw_q_cone = true;
        if (fx.kind == .telegraph_rect and fx.width == q_center_half_w) saw_q_center = true;
    }
    try std.testing.expect(saw_q_cone);
    try std.testing.expect(saw_q_center);

    c.runSim(g, 0.85); // remaining windup + all 6 snips
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).stacks.count);
    try std.testing.expect(fhp.hp < hp0 - 200.0);
}

test "gwen W Hallowed Mist grants resists, spawns slot 1 field, repositions once, and blocks outside attackers" {
    const g = try c.testDuel(.gwen);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const p0 = c.posOf(g, p);
    setupDummy(g, foe, p0.add(.{ .x = 650, .y = 0 }));

    const base_armor = g.w.get(p, .stats).?.armor;
    const base_mr = g.w.get(p, .stats).?.mr;
    g.command(p, .{ .cast = .{ .slot = 1, .at = p0 } });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    try std.testing.expect(g.w.get(p, .stats).?.armor >= base_armor + 29.0);
    try std.testing.expect(g.w.get(p, .stats).?.mr >= base_mr + 29.0);
    try std.testing.expect(untargetable(g, p, h));
    try std.testing.expect(blocksDamage(g, p, h, foe));

    var saw_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(p) and f.left > 0) saw_field = true;
    }
    try std.testing.expect(saw_field);

    // Enemy stepping inside mist can target and damage Gwen
    g.teleport(foe, p0.add(.{ .x = 150, .y = 0 }));
    g.tick();
    try std.testing.expect(!untargetable(g, p, h));
    try std.testing.expect(!blocksDamage(g, p, h, foe));

    // Gwen stepping out of mist once pulls the mist to her new position
    const p1 = p0.add(.{ .x = 500, .y = 500 });
    g.teleport(p, p1);
    g.tick();
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[dyn_w_moved]);
    try std.testing.expect(c.dynConst(h).pt[0].dist(p1) < 1.0);
    try std.testing.expect(untargetable(g, p, h));
}

test "gwen E Skip n Slash dashes, grants attack range and AS, and refunds cooldown on hit" {
    const g = try c.testDuel(.gwen);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const p0 = c.posOf(g, p);
    setupDummy(g, foe, p0.add(.{ .x = 450, .y = 0 }));

    const as0 = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.40);
    const h = g.w.get(p, .hero).?;
    try std.testing.expect(c.posOf(g, p).dist(p0) > 200.0);
    try std.testing.expect(extraRange(h) >= 75.0);
    try std.testing.expect(g.w.get(p, .stats).?.as_pct >= as0 + 0.79);

    const cd_before = h.cd[2];
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.40);
    g.command(p, .stop);
    c.runSim(g, 0.05);
    try std.testing.expect(h.cd[2] < cd_before * 0.65);
}

test "gwen R Needlework fires 1, 3, and 5 needles across 3 activations" {
    const g = try c.testDuel(.gwen);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const foe_pos = c.posOf(g, p).add(.{ .x = 500, .y = 0 });
    setupDummy(g, foe, foe_pos);

    const fhp = g.w.get(foe, .health).?;
    const hp0 = fhp.hp;

    // R1 (1 needle)
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
    c.runSim(g, 0.10);
    var saw_r_tele = false;
    var rfq = g.w.query(&.{.fx});
    while (rfq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_r_tele = true;
    }
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 0.55);
    const hp_after_r1 = fhp.hp;
    try std.testing.expect(hp_after_r1 < hp0 - 40.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(c.dynConst(g.w.get(p, .hero).?).recast.active());
    try std.testing.expectEqual(@as(u8, 3), c.dynConst(g.w.get(p, .hero).?).u[dyn_r_needles]);

    // R2 (3 needles)
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
    c.runSim(g, 0.65);
    const hp_after_r2 = fhp.hp;
    try std.testing.expect(hp_after_r2 < hp_after_r1 - 120.0);
    try std.testing.expect(c.dynConst(g.w.get(p, .hero).?).recast.active());
    try std.testing.expectEqual(@as(u8, 5), c.dynConst(g.w.get(p, .hero).?).u[dyn_r_needles]);

    // R3 (5 needles)
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
    c.runSim(g, 0.65);
    try std.testing.expect(fhp.hp < hp_after_r2 - 200.0);
    try std.testing.expect(!c.dynConst(g.w.get(p, .hero).?).recast.active());
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(g.w.get(p, .hero).?).u[dyn_r_needles]);
}

const c = @import("common.zig");
const tag_ww: u8 = 91;
const subj_mana = [3][5]f32{ .{ 80, 90, 100, 110, 120 }, .{ 90, 95, 100, 105, 110 }, .{ 50, 55, 60, 65, 70 } };
fn rankAbs(base: c.data.Ability, comptime fld: []const u8, vals: [5]f32) [5]c.data.Ability {
    var out: [5]c.data.Ability = @splat(base);
    for (vals, 0..) |v, i| @field(out[i], fld) = v;
    return out;
}
const qq_ab: c.data.Ability = .{ .name = "题材：灾厄", .desc = "发射火球爆炸，造成魔法伤害与目标最大生命百分比伤害。", .kind = .bolt, .style = .bolt_magic, .cd = 10, .cd_per = 1, .mana = 80, .dmg = 50, .dmg_per = 30, .ap = 0.70, .dtype = .magic, .range = 850, .radius = 65, .speed = 1600, .explode = 175, .windup = 0.2, .recover = 0.1 };
const qw_ab: c.data.Ability = .{ .name = "题材：灾厄", .desc = "1 秒后落雷，对已损生命目标造成额外魔法伤害。", .kind = .zone, .style = .zone_magic, .cd = 10, .cd_per = 1, .mana = 80, .dmg = 60, .dmg_per = 25, .ap = 0.25, .dtype = .magic, .range = 1800, .radius = 165, .delay = 1.0, .windup = 0.2, .recover = 0.1 };
const qe_ab: c.data.Ability = .{ .name = "题材：灾厄", .desc = "0.6 秒后沿路径喷发 7 次熔岩，造成持续魔法伤害与减速。", .kind = .zone, .style = .zone_magic, .cd = 10, .cd_per = 1, .mana = 80, .dmg = 20, .dmg_per = 15, .ap = 0.30, .dtype = .magic, .range = 1075, .radius = 135, .cc = .slow, .cc_amt = 0.30, .cc_dur = 0.5, .windup = 0.25, .recover = 0.1 };
const wq_ab: c.data.Ability = .{ .name = "瞬流", .desc = "制造水路，为友军提供移速加成与幽灵穿兵效果。", .kind = .zone, .style = .buff_haste, .cd = 18, .cd_per = 0.5, .mana = 90, .range = 900, .radius = 160, .windup = 0.15, .recover = 0.08 };
const ww_ab: c.data.Ability = .{ .name = "反映之池", .desc = "召唤护盾水域，3 秒内持续为范围内友军刷新护盾。", .kind = .zone, .style = .buff_shield, .cd = 18, .cd_per = 0.5, .mana = 90, .range = 1200, .radius = 260, .shield = 50, .shield_per = 20, .ap = 0.30, .windup = 0.15, .recover = 0.08 };
const we_ab: c.data.Ability = .{ .name = "闪耀之光", .desc = "强化接下来 3 次普攻或技能，造成额外魔法伤害并回复法力。", .kind = .self_buff, .style = .buff_haste, .cd = 18, .cd_per = 0.5, .mana = 90, .dmg = 20, .dmg_per = 10, .ap = 0.15, .dtype = .magic, .windup = 0.1, .recover = 0.05 };
const r_proj_ab: c.data.Ability = .{ .name = "洗笔 / 螺旋绝望", .desc = "发射绝望球，命中后扩张减速并引爆。", .kind = .bolt, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 10, .dtype = .magic, .range = 1340, .radius = 85, .speed = 1350, .windup = 0.25, .recover = 0.15 };
const eq_abs = rankAbs(.{ .name = "狰狞面孔", .desc = "发射恐惧面具，造成魔法伤害并恐惧命中目标。", .kind = .bolt, .style = .bolt_magic, .cd = 13, .cd_per = 0.5, .mana = 50, .dmg = 70, .dmg_per = 40, .ap = 0.65, .dtype = .magic, .range = 1050, .radius = 70, .speed = 1500, .cc = .fear, .windup = 0.2, .recover = 0.1 }, "cc_dur", .{ 1.000, 1.125, 1.250, 1.375, 1.500 });
const ew_abs = rankAbs(.{ .name = "深渊凝视", .desc = "放置暗影眼球陷阱，触发造成魔法伤害并禁锢目标。", .kind = .zone, .style = .zone_magic, .cd = 13, .cd_per = 0.5, .mana = 50, .dmg = 70, .dmg_per = 40, .ap = 0.65, .dtype = .magic, .range = 950, .radius = 160, .cc = .root, .windup = 0.2, .recover = 0.1 }, "cc_dur", .{ 1.2, 1.4, 1.6, 1.8, 2.0 });
const ee_abs = rankAbs(.{ .name = "题材：折磨", .desc = "召唤巨颚向中心聚拢敌人，造成魔法伤害与减速。", .kind = .zone, .style = .zone_magic, .cd = 13, .cd_per = 0.5, .mana = 50, .dmg = 70, .dmg_per = 40, .ap = 0.65, .dtype = .magic, .range = 850, .radius = 220, .delay = 0.25, .cc = .slow, .cc_dur = 1.25, .push = -120, .windup = 0.2, .recover = 0.1 }, "cc_amt", .{ 0.400, 0.475, 0.550, 0.625, 0.700 });

pub const def: c.data.HeroDef = .{
    .name = "彗",
    .title = "画魂异才",
    .role = "法师 / 辅助",
    .lore = "以灾厄、静谧与折磨三境入画的孤寂画师，每两笔同落敌身便会绽放灵思印记。",
    .passive = .{ "灵思印记", "伤害技能标记敌方英雄 4 秒；另一独立技能命中时消耗印记，0.85 秒后在目标脚下引爆范围魔法伤害。" },
    .base = .{ .hp = 580, .mp = 480, .hp_regen = 1.1, .mp_regen = 1.5, .ad = 54, .ap = 0, .armor = 21, .mr = 30, .attack_speed = 0.658, .ms = 330, .range = 550 },
    .per = .{ .hp = 104, .mp = 50, .hp_regen = 0.11, .mp_regen = 0.15, .ad = 3.3, .armor = 4.7, .mr = 1.3, .as_pct = 0.025 },
    .projectile_speed = 1500,
    .visual_base = .aatrox,
    .abilities = .{
        .{ .name = "题材：灾厄", .desc = "切入灾厄画境，再按 Q/W/E 施放毁灭之火、断魂闪电或熔岩裂缝。", .kind = .special, .style = .bolt_magic, .cd = 10, .cd_per = 1, .mana = 80, .dmg = 50, .dmg_per = 30, .ap = 0.70, .dtype = .magic, .range = 1075, .radius = 165, .windup = 0.2, .recover = 0.1 },
        .{ .name = "题材：静谧", .desc = "切入静谧画境，再按 Q/W/E 施放瞬流、反映之池或闪耀之光。", .kind = .special, .style = .buff_shield, .cd = 18, .cd_per = 0.5, .mana = 90, .range = 1200, .radius = 260, .shield = 50, .shield_per = 20, .ap = 0.30, .windup = 0.15, .recover = 0.08 },
        .{ .name = "题材：折磨", .desc = "切入折磨画境，再按 Q/W/E 施放狰狞面孔、深渊凝视或粉碎深渊。", .kind = .special, .style = .zone_magic, .cd = 13, .cd_per = 0.5, .mana = 50, .dmg = 70, .dmg_per = 40, .ap = 0.65, .dtype = .magic, .range = 1100, .radius = 220, .windup = 0.2, .recover = 0.1 },
        .{ .name = "洗笔 / 螺旋绝望", .desc = "在画境中施放洗笔退回常态；常态下发射绝望之球，3 秒内叠层减速并在结束时大范围引爆。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 200, .dmg_per = 125, .ap = 0.80, .dtype = .magic, .range = 1340, .radius = 350, .windup = 0.25, .recover = 0.15 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
};
fn clampCursor(origin: c.Vec2, cursor: c.Vec2, max_range: f32) c.Vec2 {
    const delta = cursor.sub(origin);
    const len = delta.len();
    return if (len <= max_range or len < 1e-5) cursor else origin.add(delta.mul(max_range / len));
}
fn beginSubCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, variant: u8, p: c.Vec2, rel_p: c.Vec2, face: f32, a: *const c.data.Ability) void {
    h.cast_lock = a.windup + a.recover;
    g.emit(.{ .cast = .{ .src = e, .slot = slot, .p = p, .dir = face, .a = a, .variant = variant } });
    g.emit(.{ .release = .{ .src = e, .slot = slot, .p = rel_p, .dir = face, .a = a, .variant = variant } });
}
fn subZoneRing(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, variant: u8, p: c.Vec2, cursor: c.Vec2, face: f32, team: u8, dur: f32, col: [3]f32, a: *const c.data.Ability) c.Vec2 {
    const tgt = clampCursor(p, cursor, a.range);
    beginSubCast(g, e, h, slot, variant, p, tgt, face, a);
    g.fx(tgt, .{ .kind = .telegraph_ring, .dur = dur, .radius = a.radius, .team = team, .color = col });
    return tgt;
}
fn fireSubjectBolt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, rank: u8, st: c.data.Stats, p: c.Vec2, cursor: c.Vec2, face: f32, team: u8, a: *const c.data.Ability, color: [3]f32) c.Entity {
    g.fx(p, .{ .kind = .telegraph_rect, .dur = a.windup, .radius = a.range, .width = a.radius, .dir = face, .team = team, .color = color });
    beginSubCast(g, e, h, slot, 2, p, p, face, a);
    return c.spawnLinear(g, e, cursor, a, a.damage(rank, st), .{ .color = color, .vfx_slot = slot, .vfx_variant = 0 });
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const d = c.dynConst(h);
    const s = if (d.u[0] != 0) (if (slot == 3) return 0 else d.u[0] - 1) else slot;
    if (s >= 3) return if (slot == 3) def.abilities[3].mana else 0;
    return subj_mana[s][c.rankIdx(h.rank[s], 5)];
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[8] > 0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[6] > 0;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (slot >= 4) return false;
    const d = c.dynConst(h);
    if (d.u[0] != 0 and slot == 3) return true;
    const s = if (d.u[0] != 0) d.u[0] - 1 else slot;
    return s < 4 and h.rank[s] > 0 and h.cd[s] <= 0;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot >= 4) return false;
    const d = c.dyn(h);
    if (d.u[0] != 0) {
        if (slot == 3) {
            d.u[0] = 0;
            d.f[0] = 0;
            return true;
        }
        const subj = d.u[0] - 1;
        if (subj >= 3 or h.rank[subj] == 0 or h.cd[subj] > 0) return false;
        const cost = subj_mana[subj][c.rankIdx(h.rank[subj], 5)];
        if (h.mp < cost) return false;
        if (h.cast_lock > 0 or (c.mov(g, e) orelse return false).dash_t > 0) {
            h.queued = .{ .slot = slot, .at = cursor, .until = g.time + 0.35 };
            return true;
        }
        const st = c.st(g, e).?.*;
        var haste_st = st;
        haste_st.haste += c.items.extraAbilityHaste(h, subj);
        h.queued = null;
        c.unit(g, e).?.reveal = 1.2;
        h.mp -= cost;
        h.cd[subj] = def.abilities[subj].cooldown(h.rank[subj], haste_st);
        h.cd_max[subj] = h.cd[subj];
        h.recall = 0;
        d.u[0] = 0;
        d.f[0] = 0;
        castSubjectSpell(g, e, h, subj, slot, h.rank[subj], st, cursor);
        return true;
    }
    if (slot < 3) {
        if (h.rank[slot] == 0 or h.cd[slot] > 0 or h.mp < subj_mana[slot][c.rankIdx(h.rank[slot], 5)]) return false;
        d.u[0] = slot + 1;
        d.f[0] = 6.0;
        const pos = c.pos(g, e).?;
        pos.face = c.dirTo(pos.p, cursor).angle();
        g.emit(.{ .cast = .{ .src = e, .slot = slot, .p = pos.p, .dir = pos.face, .a = &def.abilities[slot], .variant = 1 } });
        return true;
    }
    if (slot == 3 and h.rank[3] > 0 and h.cd[3] <= 0 and h.mp >= def.abilities[3].mana and h.cast_lock <= 0) if (c.mov(g, e)) |m| if (m.dash_t <= 0) {
        const p = c.posOf(g, e);
        g.fx(p, .{ .kind = .telegraph_rect, .dur = def.abilities[3].windup, .radius = r_proj_ab.range, .width = r_proj_ab.radius, .dir = c.dirTo(p, cursor).angle(), .team = c.teamOf(g, e), .color = c.style.vfx_pal.ember });
    };
    return false;
}
fn castSubjectSpell(g: *c.Game, e: c.Entity, h: *c.comp.Hero, subj: u8, sub: u8, rank: u8, st: c.data.Stats, cursor: c.Vec2) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const pos = c.pos(g, e).?;
    const r_idx = c.rankIdx(rank, 5);
    const dir = c.dirTo(pos.p, cursor);
    const face = dir.angle();
    if (!(subj == 1 and (sub == 1 or sub == 2))) pos.face = face;
    c.atk(g, e).?.windup = 0;
    d.u[2] +%= 1;
    if (d.u[2] == 0) d.u[2] = 1;
    switch (subj) {
        0 => switch (sub) {
            0 => d.ent[3] = fireSubjectBolt(g, e, h, 0, rank, st, pos.p, cursor, face, u.team, &qq_ab, c.style.vfx_pal.flame),
            1 => {
                d.f[6..8].* = .{ qw_ab.delay, qw_ab.damage(rank, st) };
                d.pt[3] = subZoneRing(g, e, h, 0, 3, pos.p, cursor, face, u.team, qw_ab.delay, c.style.vfx_pal.flame, &qw_ab);
            },
            else => {
                const start = pos.p.add(dir.mul(u.radius + 40));
                const end = start.add(dir.mul(qe_ab.range));
                d.pt[1..3].* = .{ start, end };
                d.f[9..12].* = .{ 0.6, qe_ab.damage(rank, st), @floatFromInt(rank) };
                d.u[1] = 7;
                beginSubCast(g, e, h, 0, 4, pos.p, start, face, &qe_ab);
                g.fx(start, .{ .kind = .telegraph_rect, .dur = 0.6, .radius = qe_ab.range, .width = qe_ab.radius, .dir = face, .to = end, .team = u.team, .color = c.style.vfx_pal.flame });
            },
        },
        1 => switch (sub) {
            0 => {
                const end = pos.p.add(dir.mul(wq_ab.range));
                const dur: f32 = 4.0 + 0.5 * @as(f32, @floatFromInt(r_idx));
                const ms_pct: f32 = 0.30 + 0.025 * @as(f32, @floatFromInt(r_idx));
                beginSubCast(g, e, h, 1, 2, pos.p, pos.p, face, &wq_ab);
                if (c.spawnZone(g, e, pos.p, wq_ab.radius, dur, .{ .slot = 1, .tag = 92, .cc_amt = ms_pct })) |f| {
                    f.shape = .segment;
                    f.half_width = wq_ab.radius;
                    f.p2 = end;
                }
                applyWqToAllies(g, e, u.team, pos.p, end, wq_ab.radius, ms_pct);
                d.f[8] = 0.6;
            },
            1 => {
                const tgt = clampCursor(pos.p, cursor, ww_ab.range);
                const shield_amt = ww_ab.shield + ww_ab.shield_per * @as(f32, @floatFromInt(r_idx)) + ww_ab.ap * st.ap;
                beginSubCast(g, e, h, 1, 3, pos.p, tgt, face, &ww_ab);
                g.emit(.{ .area = .{ .p = tgt, .dir = 0, .radius = ww_ab.radius, .a = &def.abilities[1], .src = e, .variant = 3 } });
                if (c.spawnZone(g, e, tgt, ww_ab.radius, 3.0, .{ .tick_interval = 0.5, .slot = 1, .tag = tag_ww })) |f| f.heal = shield_amt;
                shieldAlliesInPool(g, u.team, tgt, ww_ab.radius, shield_amt);
            },
            else => {
                d.u[6] = 3;
                c.addBuff(g, e, .{ .kind = .empower, .value = @floatFromInt(rank), .time = 9.0, .src = e });
                beginSubCast(g, e, h, 1, 4, pos.p, pos.p, face, &we_ab);
            },
        },
        else => switch (sub) {
            0 => _ = fireSubjectBolt(g, e, h, 2, rank, st, pos.p, cursor, face, u.team, &eq_abs[r_idx], c.style.vfx_pal.magenta),
            1 => {
                const a = &ew_abs[r_idx];
                _ = c.spawnTrap(g, e, subZoneRing(g, e, h, 2, 3, pos.p, cursor, face, u.team, 0.7, c.style.vfx_pal.violet, a), a.radius, .{ .arm_t = 0.7, .dur = 2.5, .dmg = a.damage(rank, st), .cc = .root, .cc_dur = a.cc_dur, .slot = 2 });
            },
            else => {
                const a = &ee_abs[r_idx];
                const tgt = subZoneRing(g, e, h, 2, 4, pos.p, cursor, face, u.team, a.delay, c.style.vfx_pal.magenta, a);
                _ = g.w.spawnWith(.{ .pos = c.comp.Position{ .p = tgt, .prev = tgt }, .zone = c.comp.Zone{ .src = e, .team = u.team, .ability = a, .dmg = a.damage(rank, st), .delay = a.delay, .total_delay = a.delay, .ticks = 1, .push = a.push } });
            },
        },
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    if (ctx.slot != 3) return;
    const d = c.dyn(ctx.h);
    d.u[2] +%= 1;
    if (d.u[2] == 0) d.u[2] = 1;
    const proj = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &r_proj_ab, r_proj_ab.dmg, .{ .color = c.style.vfx_pal.ember, .size = 55, .vfx_slot = 3, .vfx_variant = 0 });
    const r_idx = c.rankIdx(ctx.spell.rank, 3);
    if (c.spawnZone(ctx.g, ctx.e, c.posOf(ctx.g, ctx.e), 190, 2.0, .{ .slot = 3, .tag = 93, .no_vfx = true, .cc_amt = 200.0 + 125.0 * @as(f32, @floatFromInt(r_idx)) + 0.80 * ctx.stats.ap })) |f| {
        f.target = proj;
        f.heal = 2.5 * @as(f32, @floatFromInt(r_idx + 1)) + 0.0125 * ctx.stats.ap;
    }
}
fn clearMark(d: *c.kits.DynState, i: usize) void {
    d.ent[i] = .none;
    d.f[1 + i] = 0;
    d.u[3 + i] = 0;
}
fn tickAcc(acc: *f32, step: f32) bool {
    acc.* += c.dt;
    if (acc.* < step) return false;
    acc.* -= step;
    return true;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    if (d.u[0] != 0 and c.tickWindow(&d.f[0])) d.u[0] = 0;
    if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) == null) d.ent[3] = .none;
    c.tickDown(&d.f[8], c.dt);
    for (0..3) |i| if (c.tickWindow(&d.f[1 + i]) or (d.f[1 + i] > 0 and g.aliveUnit(d.ent[i]) == null)) clearMark(d, i);
    if (c.tickWindow(&d.f[4])) {
        const dmg = d.f[5];
        d.f[5] = 0;
        for (c.effect.queryCircle(g, e, u.team, d.pt[0], 220.0, .{}).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .zone_magic });
        g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = 220.0, .a = &def.abilities[3], .src = e, .variant = 3 } });
    }
    if (c.tickWindow(&d.f[6])) {
        const base_dmg = d.f[7];
        d.f[7] = 0;
        for (c.effect.queryCircle(g, e, u.team, d.pt[3], qw_ab.radius, .{}).slice()) |dst| {
            const hp = c.hp(g, dst) orelse continue;
            const missing = 1.0 - c.std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
            g.hit(.{ .src = e, .dst = dst, .amount = base_dmg * (1.0 + 1.25 * missing), .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        }
        g.fx(d.pt[3], .{ .kind = .sky_bolt, .dur = 0.36, .radius = qw_ab.radius, .color = c.style.vfx_pal.ember });
        g.emit(.{ .area = .{ .p = d.pt[3], .dir = 0, .radius = qw_ab.radius, .a = &def.abilities[0], .src = e, .variant = 3 } });
    }
    if (d.u[1] > 0 and c.tickWindow(&d.f[9])) {
        const first_tick = (d.u[1] == 7);
        d.u[1] -= 1;
        d.f[9] = 0.30;
        const seg = d.pt[2].sub(d.pt[1]);
        const angle = seg.angle();
        for (c.effect.queryRect(g, e, u.team, d.pt[1], angle, seg.len(), qe_ab.radius, .{}).slice()) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = d.f[10], .dtype = .magic, .flags = if (first_tick) .{ .ability = true } else .{ .proc = true }, .style = .zone_magic });
            _ = c.applyCc(g, e, dst, .slow, qe_ab.cc_dur, qe_ab.cc_amt);
        }
        g.emit(.{ .area = .{ .p = d.pt[1], .dir = angle, .radius = qe_ab.radius, .a = &def.abilities[0], .src = e, .variant = 4, .left = d.u[1] } });
    }
    if (d.u[6] > 0 and (c.buf(g, e) == null or !c.buf(g, e).?.has(.empower))) d.u[6] = 0;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;
        switch (f.tag) {
            tag_ww => if (tickAcc(&f.tick_acc, 0.5)) shieldAlliesInPool(g, u.team, f.p, f.radius, f.heal),
            92 => if (tickAcc(&f.tick_acc, 0.25)) applyWqToAllies(g, e, u.team, f.p, f.p2, f.radius, f.cc_amt),
            93 => if (!f.target.isNone()) {
                if (c.pos(g, f.target)) |tp| f.p = tp.p else f.* = .{};
            },
            94 => {
                if (g.aliveUnit(f.target) != null) f.p = c.posOf(g, f.target);
                f.radius = 190.0 + (380.0 - 190.0) * c.std.math.clamp((f.dur - f.left) / @max(0.01, f.dur), 0.0, 1.0);
                if (tickAcc(&f.tick_acc, 0.25)) {
                    f.hp_ticks = @min(12, f.hp_ticks + 1);
                    const stacks_f: f32 = @floatFromInt(f.hp_ticks);
                    for (c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{}).slice()) |dst| {
                        g.hit(.{ .src = e, .dst = dst, .amount = f.heal * stacks_f, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_control });
                        _ = c.applyCc(g, e, dst, .slow, 0.35, @min(0.90, 0.10 * stacks_f));
                    }
                }
                if (f.left <= c.dt) {
                    for (c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{}).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = f.cc_amt, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[3], .src = e, .variant = 2 } });
                    f.* = .{};
                }
            },
            else => {},
        }
    }
}
fn shieldAlliesInPool(g: *c.Game, team: u8, center: c.Vec2, radius: f32, amt: f32) void {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| if (r.get(.unit).alive and r.get(.unit).team == team and !r.get(.unit).kind.structure() and r.get(.pos).p.dist(center) <= radius + r.get(.unit).radius) c.shieldUnit(g, r.e, amt, 0.75);
}
fn applyWqToAllies(g: *c.Game, self_e: c.Entity, team: u8, start: c.Vec2, end: c.Vec2, radius: f32, ms_pct: f32) void {
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.alive and u.team == team and !u.kind.structure() and c.Vec2.segDist(r.get(.pos).p, start, end) <= radius + u.radius) {
            r.get(.buffs).add(.{ .kind = .ms, .value = ms_pct, .time = 0.6, .src = self_e });
            if (r.e.eql(self_e) and c.hero(g, self_e) != null) c.dyn(c.hero(g, self_e).?).f[8] = 0.6;
        }
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc) return;
    const d = c.dyn(h);
    const st = c.st(g, src).?.*;
    if (flags.ability and !d.ent[3].isNone()) if (c.pos(g, d.ent[3])) |qp| if (c.posOf(g, dst).dist(qp.p) <= 240 + tu.radius) {
        d.ent[3] = .none;
        if (c.hp(g, dst)) |thp| g.hit(.{ .src = src, .dst = dst, .amount = thp.max * (0.03 + 0.01 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)))), .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    };
    if (flags.ability) for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(src) or f.tag != 93 or f.target.isNone()) continue;
        const r_pos = if (c.pos(g, f.target)) |pp| pp.p else f.p;
        if (c.posOf(g, dst).dist(r_pos) <= 260 + tu.radius) {
            f.tag = 94;
            f.no_vfx = false;
            f.slot = 3;
            f.target = dst;
            f.p = c.posOf(g, dst);
            f.radius = 190;
            f.left = 3.0;
            f.dur = 3.0;
            f.charge_dur = 3.0;
            f.tick_acc = 0.25;
            f.hp_ticks = 0;
            g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 220, .a = &def.abilities[3], .src = src, .variant = 1 } });
            break;
        }
    };
    if (d.u[6] > 0 and (flags.basic or flags.ability)) {
        d.u[6] -= 1;
        var w_rank: u8 = @max(1, h.rank[1]);
        if (c.buf(g, src)) |b| for (b.list) |x| if (x.kind == .empower and x.value >= 1) {
            w_rank = @intFromFloat(x.value);
            break;
        };
        const w_idx = c.rankIdx(w_rank, 5);
        g.hit(.{ .src = src, .dst = dst, .amount = we_ab.dmg + we_ab.dmg_per * @as(f32, @floatFromInt(w_idx)) + we_ab.ap * st.ap, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
        h.mp = @min(st.mp, h.mp + (45.0 + 5.0 * @as(f32, @floatFromInt(w_idx))) / 3.0);
        if (d.u[6] == 0) if (c.buf(g, src)) |b| b.remove(.empower);
    }
    if (!flags.ability or tu.kind != .hero) return;
    const token = if (d.u[2] == 0) @as(u8, 1) else d.u[2];
    var hit_idx: ?usize = null;
    var free: ?usize = null;
    var oldest: usize = 0;
    for (0..3) |i| {
        if (d.f[1 + i] > 0 and d.ent[i].eql(dst)) {
            hit_idx = i;
            break;
        }
        if (d.f[1 + i] <= 0 and free == null) free = i;
        if (d.f[1 + i] < d.f[1 + oldest]) oldest = i;
    }
    if (hit_idx) |idx| {
        if (d.u[3 + idx] == token) {
            d.f[1 + idx] = 4.0;
            return;
        }
        clearMark(d, idx);
        d.pt[0] = c.posOf(g, dst);
        d.f[4..6].* = .{ 0.85, c.effect.levelLerp(h.level, 35.0, 252.94) + 0.35 * st.ap };
        g.fx(d.pt[0], .{ .kind = .telegraph_ring, .dur = 0.85, .radius = 220.0, .team = c.teamOf(g, src), .color = c.style.vfx_pal.ember });
    } else {
        const slot_i = free orelse oldest;
        d.ent[slot_i] = dst;
        d.f[1 + slot_i] = 4.0;
        d.u[3 + slot_i] = token;
    }
}
fn aiSub(ctx: c.kit_api.AiCtx, slot: u8, at: c.Vec2) bool {
    ctx.g.command(ctx.e, .{ .cast = .{ .slot = slot, .at = at } });
    return true;
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dyn(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    if (d.u[0] != 0) return switch (d.u[0] - 1) {
        0 => if (ctx.dist <= 820) aiSub(ctx, 0, ctx.tp.add(ctx.vel.mul(0.18))) else if (ctx.dist <= 1050) aiSub(ctx, 2, ctx.tp.add(ctx.vel.mul(0.20))) else if (ctx.dist <= 1750) aiSub(ctx, 1, ctx.tp.add(ctx.vel.mul(0.35))) else aiSub(ctx, 3, ctx.p),
        1 => if (my_hp.hp < my_hp.max * 0.65) aiSub(ctx, 1, ctx.p) else if (ctx.h.mp < ctx.st.mp * 0.50 or ctx.dist <= ctx.st.range + 200) aiSub(ctx, 2, ctx.p) else aiSub(ctx, 0, ctx.tp),
        2 => if (ctx.dist <= 820) aiSub(ctx, 2, ctx.tp.add(ctx.vel.mul(0.15))) else if (ctx.dist <= 1020) aiSub(ctx, 0, ctx.tp.add(ctx.vel.mul(0.18))) else if (ctx.dist <= 950) aiSub(ctx, 1, ctx.tp) else aiSub(ctx, 3, ctx.p),
        else => aiSub(ctx, 3, ctx.p),
    };
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 1250 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or ctx.dist <= 750)) ctx.cast(ctx.tp.add(ctx.vel.mul(0.20))) else false,
        2 => c.aiTarget(ctx, 1020),
        0 => c.aiTarget(ctx, 1500),
        1 => if (ctx.dist <= 900 and (my_hp.hp < my_hp.max * 0.70 or ctx.h.mp < ctx.st.mp * 0.45)) ctx.cast(ctx.p) else false,
        else => false,
    };
}
fn rZoneRadius(r: *const c.Rig, vfx_req: bool) f32 {
    for (r.g.fields.list) |fl| if (fl.kind == .ground_zone and fl.tag == 94 and fl.slot == 3 and (!vfx_req or !fl.no_vfx)) return fl.radius;
    return 0;
}

test "hwei kit" {
    const expect = c.std.testing.expect;
    try expect(def.abilities.len == 4 and def.skill_order[0] == 0);
    if (comptime !@hasField(c.data.HeroKind, "hwei")) return;
    var r = try c.Rig.init(@field(c.data.HeroKind, "hwei"));
    defer r.deinit();
    const mh = c.hero(r.g, r.me).?;
    r.maxFoe();
    r.foeAt(6900, 7000);
    r.run(0.1);
    r.g.events.clearRetainingCapacity();
    r.cast(0, r.foePos());
    try expect(mh.kit.dyn.u[0] == 1 and for (r.g.events.items) |ev| {
        if (ev == .cast and ev.cast.slot == 0 and ev.cast.variant == 1) break true;
    } else false);
    r.cast(3, r.foePos());
    try expect(mh.kit.dyn.u[0] == 0 and mh.cd[0] == 0 and mh.cd[3] == 0);
    const hp0 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    try expect(mh.kit.dyn.u[0] == 3);
    r.cast(2, r.foePos());
    try expect(mh.kit.dyn.u[0] == 0 and r.hasFx(.telegraph_ring));
    r.run(0.65);
    const hp_ee = r.foeHp(r.foe);
    try expect(hp_ee < hp0);
    r.cast(0, r.foePos());
    r.cast(0, r.foePos());
    try expect(r.hasFx(.telegraph_rect));
    r.run(1.6);
    try expect(r.foeHp(r.foe) < hp_ee);
    r.cast(1, r.myPos());
    r.cast(1, r.myPos());
    try expect(for (r.g.fields.list) |fl| {
        if (fl.kind == .ground_zone and fl.tag == tag_ww and fl.slot == 1) break true;
    } else false);
    r.run(0.4);
    try expect(c.hp(r.g, r.me).?.shield > 0);
    r.fullMp();
    r.meAt(6400, 7000);
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max;
    r.foeAt(6700, 7000);
    const hp_r = fhp.hp;
    r.g.events.clearRetainingCapacity();
    r.cast(3, r.foePos());
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.6);
    const r_zone_r0 = rZoneRadius(&r, true);
    try expect(r_zone_r0 >= 190.0);
    r.run(1.5);
    try expect(rZoneRadius(&r, false) > r_zone_r0);
    r.run(1.8);
    var vmask: u8 = 0;
    for (r.g.events.items) |ev| if (ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[3].name) and ev.area.variant <= 2) {
        vmask |= @as(u8, 1) << @intCast(ev.area.variant);
    };
    try expect(fhp.hp < hp_r and (vmask & 6) == 6);
}

const c = @import("common.zig");

const K = .{ .blight_dur = @as(f32, 6.0), .q_min = @as(f32, 895.0), .q_max = @as(f32, 1595.0), .q_w = @as(f32, 70.0), .w_dur = @as(f32, 6.0), .e_rad = @as(f32, 280.0), .e_dur = @as(f32, 4.0), .r_w = @as(f32, 90.0), .r_spread = @as(f32, 550.0), .r_root = @as(f32, 2.0) };

pub const def: c.data.HeroDef = .{
    .name = "韦鲁斯",
    .title = "惩戒之箭",
    .role = "射手 / 炮手",
    .lore = "背负暗裔弓矢的复仇射手，以枯萎印记层层侵蚀敌人，再用蓄力穿刺箭与腐败锁链将其贯穿禁锢。",
    .passive = .{ "复仇渴望", "击杀单位获得持续5秒的攻速加成（参与击杀英雄翻三倍），并随攻速获得额外攻击力与法强。" },
    .base = .{ .hp = 600, .mp = 360, .hp_regen = 3.7, .mp_regen = 8.0, .ad = 59, .armor = 27, .mr = 30, .attack_speed = 0.658, .ms = 330, .range = 575 },
    .per = .{ .hp = 105, .mp = 40, .hp_regen = 0.55, .mp_regen = 0.8, .ad = 3.4, .armor = 4.6, .mr = 1.3, .as_pct = 0.035 },
    .projectile_speed = 2200,
    .visual_base = .ash,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .eclipse, .bastionbreaker },
    .abilities = .{
        .{ .name = "穿刺之箭", .desc = "蓄力提升射程与伤害至1.6倍，再次施放射出穿透箭；引爆枯萎印记时返还基础技能冷却。", .kind = .special, .style = .bolt_phys, .cd = 16, .cd_per = 1, .mana = 50, .dmg = 55, .dmg_per = 42.5, .dtype = .physical, .range = K.q_max, .radius = K.q_w, .speed = 1900, .pierce = true },
        .{ .name = "枯萎箭袋", .desc = "被动：普攻造成额外魔法伤害并叠加最多3层枯萎，被技能引爆造成最大生命值魔法伤害。主动：强化下一发穿刺之箭附带已损失生命值魔法处决。", .kind = .special, .style = .buff_haste, .cd = 36, .cd_per = 3, .mana = 0, .buff_dur = K.w_dur },
        .{ .name = "箭雨", .desc = "向目标区域降下箭雨造成物理伤害，留下持续4秒的减速与40%重伤区域。", .kind = .special, .style = .zone_phys, .cd = 18, .cd_per = 2, .mana = 90, .dmg = 60, .dmg_per = 30, .dtype = .physical, .range = 925, .radius = K.e_rad, .windup = 0.24, .recover = 0.1, .cc = .slow, .cc_amt = 0.30, .cc_dur = 1.0 },
        .{ .name = "腐败锁链", .desc = "射出腐败锁链禁锢首个命中的敌方英雄2秒并叠加枯萎，随后向周围敌方英雄蔓延禁锢与伤害。", .kind = .special, .style = .ult_control, .cd = 100, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 1.0, .dtype = .magic, .range = 1370, .radius = K.r_w, .speed = 1500, .windup = 0.24, .recover = 0.1, .cc = .root, .cc_dur = K.r_root },
    },
};

fn bonusAdOf(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn clearBlightSlot(d: *c.kits.DynState, i: usize) void {
    d.ent[i] = .none;
    d.u[i] = 0;
    d.f[i] = 0;
}
fn syncBlightMark(g: *c.Game, src: c.Entity, dst: c.Entity, stacks: u8) void {
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value >= 0.5 and x.value <= 3.5) {
        if (stacks == 0) {
            x.* = .{};
            b.settle();
        } else {
            x.value = @floatFromInt(stacks);
            x.time = K.blight_dur;
        }
        return;
    };
    if (stacks > 0) b.add(.{ .kind = .stats, .value = @floatFromInt(stacks), .time = K.blight_dur, .src = src });
}
fn addBlight(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    if (g.aliveUnit(target) == null) return;
    const d = c.dyn(h);
    var idx: usize = 0;
    var best: f32 = c.std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[i].eql(target) and d.u[i] > 0) {
            d.u[i] = @min(@as(u8, 3), d.u[i] + 1);
            d.f[i] = K.blight_dur;
            return syncBlightMark(g, src, target, d.u[i]);
        }
        const score: f32 = if (d.u[i] == 0 or d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) -100.0 + @as(f32, @floatFromInt(i)) else d.f[i];
        if (score < best) {
            best = score;
            idx = i;
        }
    }
    if (!d.ent[idx].isNone() and d.u[idx] > 0) syncBlightMark(g, src, d.ent[idx], 0);
    d.ent[idx] = target;
    d.u[idx] = 1;
    d.f[idx] = K.blight_dur;
    syncBlightMark(g, src, target, 1);
}
fn popBlight(g: *c.Game, src: c.Entity, h: *c.comp.Hero, dst: c.Entity, tu: *const c.comp.Unit) void {
    const d = c.dyn(h);
    var stacks: u8 = 0;
    for (0..3) |i| if (d.ent[i].eql(dst) and d.f[i] > 0 and d.u[i] > 0) {
        stacks = d.u[i];
        clearBlightSlot(d, i);
        syncBlightMark(g, src, dst, 0);
        break;
    };
    if (stacks == 0 or h.rank[1] == 0) return;
    const sf: f32 = @floatFromInt(stacks);
    const pct = 0.03 + 0.01125 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))) + 0.00015 * c.st(g, src).?.ap;
    var pop_dmg = (c.hp(g, dst) orelse return).max * pct * sf;
    if (tu.kind != .hero) pop_dmg = @min(pop_dmg, 120.0 * sf);
    if (pop_dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = pop_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .buff_haste });
    for (0..3) |s| h.cd[s] = @max(0.0, h.cd[s] - h.cd_max[s] * (0.12 * sf));
}
fn fireQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2, charge_in: f32) void {
    const charge = c.std.math.clamp(charge_in, 0.0, 1.0);
    const st = c.st(g, e).?;
    const dmg = (55.0 + 42.5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))) + 0.95 * bonusAdOf(h, st.*)) * (1.0 + 0.6 * charge);
    const range = K.q_min + (K.q_max - K.q_min) * charge;
    const qa = &c.data.hero(h.kind).abilities[0];
    const p = c.posOf(g, e);
    const dir = c.dirTo(p, cursor);
    const dir_ang = dir.angle();
    if (c.pos(g, e)) |pos| pos.face = dir_ang;
    const d = c.dyn(h);
    const empowered = d.u[4] != 0 and d.f[7] > 0;
    if (empowered) {
        d.u[4] = 0;
        d.f[7] = 0;
        d.f[8..10].* = .{ (0.06 + 0.02 * @as(f32, @floatFromInt(c.rankIdx(@max(1, h.rank[1]), 5)))) * (1.0 + 0.5 * charge), 0.95 };
    }
    _ = c.spawnLinear(g, e, cursor, qa, dmg, .{ .start = p.add(dir.mul(c.radiusOf(g, e))), .dir = dir, .speed = 1900.0, .range = range, .width = K.q_w, .pierce = true, .color = if (empowered) c.style.vfx_pal.blood else qa.color, .vfx_variant = @intFromBool(empowered) });
    g.emit(.{ .area = .{ .p = p, .dir = dir_ang, .radius = K.q_w, .a = qa, .src = e, .variant = @intFromBool(empowered) } });
}
fn tickBlight(g: *c.Game, src: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.u[i] == 0 or d.f[i] <= 0) continue;
        const dead = g.aliveUnit(d.ent[i]) == null;
        if (dead or c.tickWindow(&d.f[i])) {
            if (!dead) syncBlightMark(g, src, d.ent[i], 0);
            clearBlightSlot(d, i);
        }
    }
}
fn detonateE(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2, rank: u8) void {
    const d = c.dyn(h);
    const ea = &c.data.hero(h.kind).abilities[2];
    const team = c.teamOf(g, e);
    const rf: f32 = @floatFromInt(c.rankIdx(rank, 5));
    const dmg = 60.0 + 30.0 * rf + 0.90 * bonusAdOf(h, c.st(g, e).?.*);
    for (c.effect.queryCircle(g, e, team, center, K.e_rad, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ea.style });
        _ = c.applyCc(g, e, dst, .slow, 1.0, 0.30 + 0.05 * rf);
        c.addBuff(g, dst, .{ .kind = .grievous, .value = 0.40, .time = 1.5, .src = e });
    }
    d.pt[0] = center;
    d.f[10..12].* = .{ K.e_dur, 0.25 };
    d.u[6] = rank;
    g.fields.clearSlot(g, e, 2);
    _ = c.spawnZone(g, e, center, K.e_rad, K.e_dur, .{ .tick_interval = 0.5, .dtype = .physical, .slot = 2 });
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.e_rad, .a = ea, .src = e } });
}
fn tickEZone(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if ((d.u[6] & 0x80) != 0 and c.tickWindow(&d.stacks.timer)) {
        d.u[6] &= 0x7f;
        detonateE(g, e, h, d.pt[3], d.u[6]);
    }
    if (d.f[10] <= 0) return;
    d.f[10] = @max(0.0, d.f[10] - c.dt);
    d.f[11] -= c.dt;
    if (d.f[11] <= 0) {
        d.f[11] += 0.25;
        const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(@max(1, d.u[6] & 0x7f), 5)));
        for (c.effect.queryCircle(g, e, c.teamOf(g, e), d.pt[0], K.e_rad, .{}).slice()) |dst| {
            _ = c.applyCc(g, e, dst, .slow, 0.35, slow_amt);
            c.addBuff(g, dst, .{ .kind = .grievous, .value = 0.40, .time = 0.5, .src = e });
        }
    }
    if (d.f[10] <= 0) d.f[11] = 0;
}
fn spawnSpreadTether(g: *c.Game, e: c.Entity, team: u8, primary: c.Entity, anchor: c.Vec2, other: c.Entity, dur: f32, dtype: c.data.DamageType) void {
    if (g.fields.spawnTether(e, other, team, anchor, K.r_spread, dur, 0, dtype)) |fidx| {
        g.fields.list[fidx].slot = 3;
        g.fields.list[fidx].anchor_ent = primary;
        g.fields.list[fidx].resolve_pull = false;
    }
}
fn hasSlotTether(g: *const c.Game, owner: c.Entity, target: c.Entity, slot: u8) bool {
    for (g.fields.list) |f| if (f.kind == .tether and f.owner.eql(owner) and f.slot == slot and f.target.eql(target)) return true;
    return false;
}
fn clearUltState(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    g.fields.clearSlot(g, e, 3);
    d.u[3] = 0;
    d.ent[3] = .none;
    d.f[3] = 0;
    d.u[5] = 0;
}
fn tickUlt(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const ra = &c.data.hero(h.kind).abilities[3];
    const team = c.teamOf(g, e);
    if (d.u[3] == 1) {
        const proj_e = d.ent[3];
        if (proj_e.isNone() or g.w.get(proj_e, .proj) == null) return clearUltState(g, e, d);
        const ppos_c = c.pos(g, proj_e) orelse return clearUltState(g, e, d);
        const hits_mid = c.effect.queryCircle(g, e, team, ppos_c.prev.lerp(ppos_c.p, 0.5), K.r_w, .{ .heroes_only = true });
        const hits = if (hits_mid.len > 0) hits_mid else c.effect.queryCircle(g, e, team, ppos_c.p, K.r_w, .{ .heroes_only = true });
        if (hits.len == 0) return;
        const primary = hits.slice()[0];
        g.w.kill(proj_e);
        const ppos = c.posOf(g, primary);
        g.hit(.{ .src = e, .dst = primary, .amount = d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
        _ = c.applyCc(g, e, primary, .root, K.r_root, 0);
        d.u[3] = 2;
        d.ent[3] = primary;
        d.f[3] = K.r_root;
        d.u[5] = 3;
        g.fields.clearSlot(g, e, 3);
        for (c.effect.queryCircle(g, e, team, ppos, K.r_spread, .{ .heroes_only = true, .exclude = primary }).slice()) |other| spawnSpreadTether(g, e, team, primary, ppos, other, K.r_root, ra.dtype);
        g.emit(.{ .area = .{ .p = ppos, .dir = 0, .radius = 120, .a = ra, .src = e, .variant = 0 } });
        g.fx(ppos, .{ .kind = .telegraph_ring, .dur = K.r_root, .radius = K.r_spread, .team = team, .color = ra.color });
    } else if (d.u[3] == 2) {
        const primary = d.ent[3];
        if (g.aliveUnit(primary) == null) return clearUltState(g, e, d);
        d.f[3] -= c.dt;
        while (d.u[5] > 0 and d.f[3] <= @as(f32, @floatFromInt(d.u[5])) * 0.5 + 0.001) {
            addBlight(g, e, h, primary);
            d.u[5] -= 1;
        }
        const anchor = c.posOf(g, primary);
        if (d.f[3] > 0.15) for (c.effect.queryCircle(g, e, team, anchor, K.r_spread, .{ .heroes_only = true, .exclude = primary }).slice()) |other| if (!hasSlotTether(g, e, other, 3)) spawnSpreadTether(g, e, team, primary, anchor, other, d.f[3], ra.dtype);
        if (d.f[3] <= 0) {
            g.fields.clearSlot(g, e, 3);
            for (c.effect.queryCircle(g, e, team, anchor, K.r_spread, .{ .heroes_only = true, .exclude = primary }).slice()) |other| {
                g.hit(.{ .src = e, .dst = other, .amount = d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
                _ = c.applyCc(g, e, other, .root, K.r_root, 0);
                for (0..3) |_| addBlight(g, e, h, other);
                g.emit(.{ .area = .{ .p = c.posOf(g, other), .dir = 0, .radius = 120, .a = ra, .src = e, .variant = 1 } });
            }
            clearUltState(g, e, d);
        }
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    tickBlight(g, e, h);
    tickEZone(g, e, h);
    tickUlt(g, e, h);
    const d = c.dyn(h);
    if (d.channel.active and d.channel.slot == 0) {
        const p = c.posOf(g, e);
        const dir = c.dirTo(p, d.channel.cursor);
        if (c.pos(g, e)) |pos| pos.face = dir.angle();
        const range = K.q_min + (K.q_max - K.q_min) * c.std.math.clamp((d.channel.dur - d.channel.t) / 1.25, 0.0, 1.0);
        const qa = &c.data.hero(h.kind).abilities[0];
        g.fx(p, .{ .kind = .telegraph_rect, .dur = c.dt * 0.95, .radius = range, .width = K.q_w, .dir = dir.angle(), .to = p.add(dir.mul(range)), .team = c.teamOf(g, e), .color = if (d.u[4] != 0 and d.f[7] > 0) c.style.vfx_pal.blood else qa.color });
    }
    if (h.cast.slot == 3 and h.cast.t > 0) {
        if ((d.u[7] & 0x80) == 0) {
            d.u[7] |= 0x80;
            const p = c.posOf(g, e);
            const dir = c.dirTo(p, h.cast.at);
            const ra = &c.data.hero(h.kind).abilities[3];
            g.fx(p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = ra.range, .width = K.r_w, .dir = dir.angle(), .to = p.add(dir.mul(ra.range)), .team = c.teamOf(g, e), .color = ra.color });
        }
    } else d.u[7] &= 0x7f;
    if (c.tickWindow(&d.f[5])) d.f[6] = 0;
    if (c.tickWindow(&d.f[7])) d.u[4] = 0;
    if (c.tickWindow(&d.f[9])) d.f[8] = 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[5] > 0 and d.f[6] > 0) {
        s.as_pct += d.f[6];
        const bonus_as = @max(0.0, s.as_pct);
        s.ad += bonus_as * 20.0;
        s.ap += bonus_as * 30.0;
    }
    if (d.channel.active and d.channel.slot == 0) s.ms *= 0.80;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0) 50.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))) else c.data.hero(h.kind).abilities[slot].mana;
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    if (c.hero(g, e)) |h| if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 0) {
        h.kit.dyn.channel.cursor = p;
    };
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (!d.channel.active or d.channel.slot != 0) return false;
    if (slot == 0) {
        const charge = c.std.math.clamp((d.channel.dur - d.channel.t) / 1.25, 0.0, 1.0);
        d.channel = .{};
        fireQ(g, e, h, cursor, charge);
        return true;
    }
    if (slot == 1 and c.abilities.ready(h, 1)) {
        const wa = &c.data.hero(h.kind).abilities[1];
        h.cd[1] = wa.cooldown(h.rank[1], c.st(g, e).?.*);
        h.cd_max[1] = h.cd[1];
        d.u[4] = 1;
        d.f[7] = K.w_dur;
        g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |pos| pos.face else 0, .a = wa } });
        return true;
    }
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot == 0) fireQ(g, e, h, cursor, 1.0);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure()) return;
    if (flags.basic) {
        if (h.rank[1] > 0) {
            const on_hit = 7.0 + 7.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))) + 0.35 * c.st(g, src).?.ap;
            g.hit(.{ .src = src, .dst = dst, .amount = on_hit, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_phys });
            addBlight(g, src, h, dst);
        }
        return;
    }
    if (!flags.ability) return;
    popBlight(g, src, h, dst, tu);
    const d = c.dyn(h);
    if (d.f[9] > 0 and d.f[8] > 0) if (c.hp(g, dst)) |dhp| {
        var exec_dmg = @max(0.0, dhp.max - dhp.hp) * d.f[8];
        if (tu.kind != .hero) exec_dmg = @min(exec_dmg, 300.0);
        if (exec_dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = exec_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_phys });
    };
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind == .hero) return;
    const d = c.dyn(kh);
    const base_as = c.effect.levelLerp(kh.level, 0.10, 0.20);
    if (d.f[5] <= 0 or base_as >= d.f[6]) d.f[6] = base_as;
    d.f[5] = 5.0;
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    const d = c.dyn(h);
    d.f[5..7].* = .{ 5.0, 3.0 * c.effect.levelLerp(h.level, 0.10, 0.20) };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const a = ctx.spell.def;
    const pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => c.startChannel(ctx.h, 0, 1.60, ctx.cursor, .none, true),
        1 => {
            d.u[4] = 1;
            d.f[7] = K.w_dur;
        },
        2 => {
            d.pt[3] = ctx.g.nav.snap(pos.add(c.dirTo(pos, ctx.cursor).mul(@min(ctx.cursor.sub(pos).len(), a.range))));
            d.u[6] = c.std.math.clamp(ctx.spell.rank, 1, 5) | 0x80;
            d.stacks.timer = 0.45;
            ctx.g.fx(d.pt[3], .{ .kind = .telegraph_ring, .dur = 0.45, .radius = a.radius, .team = c.teamOf(ctx.g, ctx.e), .color = a.color });
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(c.radiusOf(ctx.g, ctx.e)));
            d.u[3] = 1;
            d.ent[3] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, a, 0, .{ .start = start, .dir = dir, .speed = 1500.0, .width = K.r_w, .pierce = false, .no_collide = true });
            d.u[7] = c.std.math.clamp(ctx.spell.rank, 1, 3);
            d.pt[1..3].* = .{ start, dir };
            d.f[3..5].* = .{ a.range, 150.0 + 100.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 3))) + ctx.stats.ap };
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    if (d.channel.active and d.channel.slot == 0) return ctx.slot == 0 and d.channel.dur - d.channel.t >= 0.9 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.2)));
    return switch (ctx.slot) {
        0 => ctx.dist <= ctx.a.range * 0.9 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.25))),
        1 => ctx.dist <= K.q_max * 0.85 and ctx.ehp.hp < ctx.ehp.max * 0.75 and ctx.cast(ctx.p),
        2 => ctx.dist <= ctx.a.range * 0.92 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.2))),
        3 => ctx.dist <= ctx.a.range * 0.85 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.15))),
        else => false,
    };
}

const t = c.std.testing;
fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
test "varus kit" {
    if (!@hasField(c.data.HeroKind, "varus")) return;
    var r = try c.Rig.init(@field(c.data.HeroKind, "varus"));
    defer r.deinit();
    const foe2 = r.g.heroes[1][1];
    r.maxFoe();
    r.maxLevel(foe2);
    r.g.teleport(r.foe, .{ .x = 6750, .y = 7000 });
    r.g.teleport(foe2, .{ .x = 7000, .y = 7000 });
    r.tick();
    const hp0 = r.foeHp(r.foe);
    const as0 = c.st(r.g, r.me).?.as_pct;
    r.attack(r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6600, .y = 7000 }, .prev = .{ .x = 6600, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 10, .max = 500 }, .stats = c.data.Stats{ .hp = 500 } }));
    r.run(0.5);
    try t.expect(c.st(r.g, r.me).?.as_pct > as0);
    r.attack(r.foe);
    r.run(1.2);
    try t.expect(r.foeHp(r.foe) < hp0 and for (c.buf(r.g, r.foe).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(r.me) and bx.value >= 1.0) break true;
    } else false);
    const hp_wq = r.foeHp(r.foe);
    const hp2_wq = r.foeHp(foe2);
    r.cast(1, .{ .x = 6400, .y = 7000 });
    go(&r, 0, 7000, 1.3);
    try t.expect(r.hasFx(.telegraph_rect));
    go(&r, 0, 7000, 0.6);
    try t.expect(r.foeHp(r.foe) < hp_wq and r.foeHp(foe2) < hp2_wq);
    const hp_e = r.foeHp(r.foe);
    go(&r, 2, 6750, 0.35);
    try t.expect(r.hasFx(.telegraph_ring) and r.foeHp(r.foe) >= hp_e and !r.hasBuff(r.foe, .grievous));
    r.run(0.45);
    try t.expect(r.foeHp(r.foe) < hp_e and r.hasBuff(r.foe, .slow) and r.hasBuff(r.foe, .grievous) and for (r.g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.owner.eql(r.me) and fld.slot == 2) break true;
    } else false);
    const hp2_r = r.foeHp(foe2);
    go(&r, 3, 6750, 0.10);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.70);
    try t.expect(r.hasBuff(r.foe, .root) and r.hasFx(.telegraph_ring) and for (r.g.fields.list) |fld| {
        if (fld.kind == .tether and fld.owner.eql(r.me) and fld.slot == 3 and fld.anchor_ent.eql(r.foe) and fld.target.eql(foe2) and !fld.resolve_pull) break true;
    } else false);
    r.run(2.0);
    try t.expect(r.foeHp(foe2) < hp2_r and !hasSlotTether(r.g, r.me, foe2, 3));
}

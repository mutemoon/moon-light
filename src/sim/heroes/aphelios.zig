const c = @import("common.zig");

pub const Weapon = enum(u8) { calibrum = 0, severum = 1, gravitum = 2, infernum = 3, crescendum = 4 };

const K = .{ .cal_r = @as(f32, 100.0), .mark_dur = @as(f32, 4.5), .mark_val = @as(f32, 1.0), .sentry_tag = @as(u8, 10), .sev_r = @as(f32, 550.0), .inf_r = @as(f32, 550.0), .inf_hw = @as(f32, 0.55), .cres_r = @as(f32, 475.0) };
const weapon_colors = [5][3]f32{ c.style.vfx_pal.spectral, c.style.vfx_pal.rose, c.style.vfx_pal.violet, c.style.vfx_pal.ice, c.style.moon };
const q_windups = [_]f32{ 0.40, 0.05, 0.25, 0.40, 0.25 };
const calibrum_q_ab: c.data.Ability = .{ .name = "月影狙击", .desc = "发射远程狙击弹，命中首个敌人造成伤害并施加远程标记。", .kind = .bolt, .style = .bolt_phys, .cd = 10, .mana = 60, .dmg = 70, .ad = 0.42, .ap = 1.0, .dtype = .physical, .range = 1450, .radius = 60, .speed = 1850, .windup = 0.40, .recover = 0.1 };
const r_ab: c.data.Ability = .{ .name = "清辉夜凝", .desc = "发射聚月光弹引爆范围伤害，并依主手武器追加清辉强化攻击。", .kind = .bolt, .style = .ult_burst, .cd = 120, .cd_per = 10, .mana = 100, .dmg = 125, .dmg_per = 50, .ad = 0.20, .ap = 1.0, .dtype = .physical, .range = 1300, .radius = 110, .speed = 1500, .explode = 250, .windup = 0.60, .recover = 0.15 };

pub const def: c.data.HeroDef = .{
    .name = "厄斐琉斯",
    .title = "残月之肃",
    .role = "射手",
    .lore = "肩负五种月石兵器的沉默信徒，在主副手切换与月光轮转间织就致命弹幕。",
    .passive = .{ "杀手与先知", "持有通碧、断魄、坠明、荧焰、折镜五种武器各 50 发月光弹药，耗尽后自动轮换队列中的下一把武器。" },
    .base = .{ .hp = 600, .mp = 348, .hp_regen = 0.65, .mp_regen = 1.3, .ad = 55, .ap = 0, .armor = 26, .mr = 30, .attack_speed = 0.665, .ms = 325, .range = 550 },
    .per = .{ .hp = 108, .mp = 43.5, .hp_regen = 0.11, .mp_regen = 0.08, .ad = 2.4, .armor = 4.36, .mr = 1.35, .as_pct = 0.021 },
    .projectile_speed = 1750,
    .visual_base = .irelia,
    .abilities = .{
        .{ .name = "月光武器技能", .desc = "消耗 10 发月光施放当前主手武器专属技能：通碧狙击、断魄夜袭、坠明暗蚀、荧焰暝涌或折镜驻灵。", .kind = .special, .style = .bolt_phys, .cd = 10, .cd_per = 0.5, .mana = 60, .dmg = 70, .dmg_per = 22.5, .ad = 0.45, .ap = 1.0, .dtype = .physical, .range = 1450, .radius = 120, .windup = 0.40, .recover = 0.1 },
        .{ .name = "相位切换", .desc = "切换主手与副手武器，即时改变攻击射程、特效与 Q 技能形态。", .kind = .special, .style = .buff_haste, .cd = 0.8, .mana = 0, .range = 550, .windup = 0.05, .recover = 0.05 },
        .{ .name = "武器先知", .desc = "激发月石共鸣获得攻速与穿甲脉冲；在训练场中可轮转预备武器队列预览。", .kind = .special, .style = .buff_haste, .cd = 10, .cd_per = 1, .mana = 30, .range = 550, .windup = 0.1, .recover = 0.05 },
        .{ .name = "清辉夜凝", .desc = "发射聚月光波轰击目标区域，并根据主手武器附带通碧标记、断魄回血、坠明强减速、荧焰溅射或折镜幻刃。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 10, .mana = 100, .dmg = 125, .dmg_per = 50, .ad = 0.20, .ap = 1.0, .dtype = .physical, .range = 1300, .radius = 250, .windup = 0.60, .recover = 0.15 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .botrk, .bastionbreaker },
};

fn ensureInit(h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[6] == 0) d.u[0..8].* = .{ 0, 1, 2, 3, 50, 50, 1, 4 };
}
fn stripCalibrumMarkBuff(src: c.Entity, bf: *c.comp.Buffs) void {
    var changed = false;
    for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - K.mark_val) < 0.02) {
        bx.* = .{};
        changed = true;
    };
    if (changed) bf.settle();
}
fn calibrumMark(g: *c.Game, src: c.Entity, h: *c.comp.Hero, dst: c.Entity) void {
    const d = c.dyn(h);
    if (!d.ent[0].isNone() and (dst.isNone() or !d.ent[0].eql(dst))) if (c.buf(g, d.ent[0])) |bf| stripCalibrumMarkBuff(src, bf);
    d.ent[0] = dst;
    d.f[1] = if (dst.isNone()) 0 else K.mark_dur;
    if (!dst.isNone()) if (c.buf(g, dst)) |bf| {
        stripCalibrumMarkBuff(src, bf);
        bf.add(.{ .kind = .stats, .value = K.mark_val, .time = K.mark_dur, .dur = K.mark_dur, .src = src });
    };
}
fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn rotateQueue(d: *c.kits.DynState, push: u8) u8 {
    const out = d.u[2];
    d.u[2..4].* = .{ d.u[3], d.u[7] };
    d.u[7] = push;
    return out;
}
fn spendAmmo(g: *c.Game, e: c.Entity, h: *c.comp.Hero, amount: u8) void {
    ensureInit(h);
    const d = c.dyn(h);
    if (d.u[4] > amount) {
        d.u[4] -= amount;
        return;
    }
    d.u[0] = rotateQueue(d, d.u[0]);
    d.u[4] = 50;
    d.f[0] = 1.0;
    h.cd[0] = 1.0;
    h.cd_max[0] = 1.0;
    g.emit(.{ .form_swap = .{ .src = e, .form = d.u[0] } });
}
fn hasOwnSlow(bf: *const c.comp.Buffs, src: c.Entity) bool {
    for (bf.list) |b| if (b.kind == .slow and b.time > 0 and b.src.eql(src)) return true;
    return false;
}
fn hasGravitumSlowedEnemy(g: *c.Game, src: c.Entity) bool {
    const my_team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.alive and u.team != my_team and !u.kind.structure() and r.get(.pos).p.dist(my_pos) <= 1400 + u.radius and hasOwnSlow(r.get(.buffs), src)) return true;
    }
    return false;
}
fn capSentries(g: *c.Game, owner: c.Entity, max_keep: u8) void {
    while (true) {
        var count: u8 = 0;
        var oldest: c.Entity = .none;
        var min_ttl: f32 = c.std.math.floatMax(f32);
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
        if (c.unit(g, oldest)) |su| su.alive = false;
        g.w.kill(oldest);
    }
}
fn applyWeaponOnHit(g: *c.Game, src: c.Entity, h: *c.comp.Hero, dst: c.Entity, weapon_id: u8, st: c.data.Stats, is_onslaught_main: bool) void {
    const tu = c.unit(g, dst) orelse return;
    if (!tu.alive or tu.kind.structure()) return;
    switch (weapon_id) {
        0 => calibrumMark(g, src, h, dst),
        1 => if (!is_onslaught_main) applySeverumHeal(g, src, h, st.ad * c.effect.levelLerp(h.level, 0.02, 0.07)),
        2 => _ = c.applyCc(g, src, dst, .slow, 3.5, 0.30),
        3 => {
            const splash_dmg = st.ad * (if (tu.kind == .hero) @as(f32, 0.75) else @as(f32, 0.90));
            const dst_p = c.posOf(g, dst);
            for (c.effect.queryCone(g, src, c.teamOf(g, src), dst_p, c.dirTo(c.posOf(g, src), dst_p).angle(), 320.0, 0.75, .{ .exclude = dst }).slice()) |sdst| g.hit(.{ .src = src, .dst = sdst, .amount = splash_dmg, .dtype = .physical, .flags = .{ .proc = true }, .style = .arc_slash });
        },
        4 => _ = c.dyn(h).stacks.add(20, 5.0),
        else => {},
    }
}
fn applySeverumHeal(g: *c.Game, src: c.Entity, h: *c.comp.Hero, raw_heal: f32) void {
    if (raw_heal <= 0) return;
    const hp = c.hp(g, src) orelse return;
    const overflow = @max(0.0, hp.hp + raw_heal * c.kits.healAmp(h) * c.game.items.healAmp(h, c.buf(g, src)) - hp.max);
    _ = c.healUnit(g, src, src, raw_heal);
    if (overflow > 0) {
        const grant = @min(overflow, @max(0.0, c.effect.levelLerp(h.level, 10.0, 160.0) + 0.06 * hp.max - hp.shield));
        if (grant > 0) c.shieldUnit(g, src, grant, 30.0);
    }
}
pub fn mainWeapon(h: *const c.comp.Hero) u8 {
    const d = c.dynConst(h);
    return if (d.u[6] == 0) 0 else d.u[0];
}
pub fn offWeapon(h: *const c.comp.Hero) u8 {
    const d = c.dynConst(h);
    return if (d.u[6] == 0) 1 else d.u[1];
}
pub fn castWindup(h: *const c.comp.Hero, slot: u8) ?f32 {
    return switch (slot) {
        0 => q_windups[@min(mainWeapon(h), 4)],
        3 => r_ab.windup,
        else => null,
    };
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return if (slot == 0 or slot == 3) mainWeapon(h) + 1 else 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.ad += 4.0 * @as(f32, @floatFromInt(h.rank[0]));
    s.as_pct += 0.09 * @as(f32, @floatFromInt(h.rank[1]));
    s.lethality += 4.5 * @as(f32, @floatFromInt(h.rank[2]));
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (mainWeapon(h) == 0) K.cal_r else 0.0;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (slot >= 4) return false;
    const d = c.dynConst(h);
    if (slot == 0) return d.f[0] <= 0 and (mainWeapon(h) != 2 or hasGravitumSlowedEnemy(g, e));
    return if (slot == 1) d.f[0] <= 0 else true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    ensureInit(h);
    const d = c.dyn(h);
    if (slot != 1 or h.cd[1] > 0 or d.f[0] > 0 or h.cast_lock > 0) return false;
    const m = c.mov(g, e) orelse return false;
    if (m.dash_t > 0) return false;
    c.std.mem.swap(u8, &d.u[0], &d.u[1]);
    c.std.mem.swap(u8, &d.u[4], &d.u[5]);
    h.cd[1] = def.abilities[1].cooldown(@max(1, h.rank[1]), c.st(g, e).?.*);
    h.cd_max[1] = h.cd[1];
    h.cast_lock = 0.05;
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 90, .a = &def.abilities[1], .src = e, .variant = d.u[0] + 1 } });
    return true;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    ensureInit(h);
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    var mod: c.kit_api.BasicAttackMod = .{ .vfx_slot = 0, .vfx_variant = d.u[0] + 1 };
    if (!d.ent[0].isNone() and d.f[1] > 0 and target.eql(d.ent[0])) {
        calibrumMark(g, e, h, .none);
        mod.bonus += 15.0 + 15.0 * @as(f32, @floatFromInt(@max(1, h.rank[0]))) + 0.20 * bonusAd(h, st);
        applyWeaponOnHit(g, e, h, target, d.u[1], st, false);
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 105, .a = &def.abilities[0], .src = e, .variant = 1 } });
    }
    if (d.u[0] == 3) mod.bonus += st.ad * 0.10 else if (d.u[0] == 4 and d.stacks.count > 0) {
        mod.bonus += st.ad * 0.06 * @as(f32, @floatFromInt(d.stacks.count));
        mod.extra_visual_shots = @intCast(@min(d.stacks.count, 4));
        d.stacks.timer = 5.0;
    }
    spendAmmo(g, e, h, 1);
    return mod;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    ensureInit(ctx.h);
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e).?;
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    const bad = bonusAd(ctx.h, ctx.stats);
    switch (ctx.slot) {
        0 => {
            ctx.h.cd[0] = c.effect.levelLerp(ctx.h.level, 10.0, 8.0) * 100.0 / (100.0 + ctx.stats.haste);
            ctx.h.cd_max[0] = ctx.h.cd[0];
            const active_w = d.u[0];
            spendAmmo(ctx.g, ctx.e, ctx.h, @min(@as(u8, 10), d.u[4]));
            switch (active_w) {
                0 => d.ent[2] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &calibrum_q_ab, c.effect.levelLerp(ctx.h.level, 70.0, 160.0) + c.effect.levelLerp(ctx.h.level, 0.42, 0.60) * bad + 1.0 * ctx.stats.ap, .{ .color = weapon_colors[0], .vfx_slot = 0, .vfx_variant = 1 }),
                1 => {
                    const strikes = @floor(6.0 + 2.0 * ctx.stats.as_pct);
                    d.f[2..5].* = .{ 1.75, 0.0, strikes };
                    d.f[7] = 1.75 / @max(1.0, strikes);
                    c.addBuff(ctx.g, ctx.e, .{ .kind = .ms, .value = 0.25 + 0.001 * ctx.stats.ap, .time = 1.75, .src = ctx.e });
                    ctx.g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = 140, .a = &def.abilities[0], .src = ctx.e, .variant = active_w + 1 } });
                },
                2 => {
                    const dmg = c.effect.levelLerp(ctx.h.level, 50.0, 140.0) + c.effect.levelLerp(ctx.h.level, 0.32, 0.50) * bad + 0.70 * ctx.stats.ap;
                    ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);
                    var q = ctx.g.w.query(&.{ .unit, .pos, .buffs, .health });
                    while (q.next()) |r| {
                        const tu = r.get(.unit);
                        if (!ctx.g.targetable(r.e, u.team) or tu.kind.structure()) continue;
                        const tp = r.get(.pos).p;
                        if (tp.dist(pos) > 1400 + tu.radius or !hasOwnSlow(r.get(.buffs), ctx.e)) continue;
                        ctx.g.hit(.{ .src = ctx.e, .dst = r.e, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                        _ = c.applyCc(ctx.g, ctx.e, r.e, .root, 1.0, 0);
                        if (ctx.g.fields.spawnTether(ctx.e, r.e, u.team, pos, 1450, 0.28, 0, .magic)) |ti| {
                            const f = &ctx.g.fields.list[ti];
                            f.slot = 0;
                            f.resolve_pull = false;
                            f.follow_owner = true;
                        }
                        ctx.g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 135, .a = &def.abilities[0], .src = ctx.e, .variant = active_w + 1 } });
                    }
                },
                3 => {
                    const dmg = c.effect.levelLerp(ctx.h.level, 20.0, 110.0) + c.effect.levelLerp(ctx.h.level, 0.10, 0.16) * bad + 0.70 * ctx.stats.ap;
                    const angle = dir.angle();
                    const hits = c.effect.queryCone(ctx.g, ctx.e, u.team, pos, angle, K.inf_r, K.inf_hw, .{});
                    ctx.g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = K.inf_r, .a = &def.abilities[0], .src = ctx.e, .variant = active_w + 1 } });
                    const off_w = d.u[1];
                    const bolt_dmg = ctx.stats.ad * 0.85;
                    var fired: u8 = 0;
                    for (hits.slice()) |dst| {
                        ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
                        if (fired < 6) {
                            fired += 1;
                            _ = c.spawnHoming(ctx.g, ctx.e, dst, null, bolt_dmg, .{ .start = pos.add(dir.mul(u.radius)), .speed = 1800, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .color = weapon_colors[@min(off_w, 4)], .vfx_slot = 0, .vfx_variant = off_w + 1 });
                            applyWeaponOnHit(ctx.g, ctx.e, ctx.h, dst, off_w, ctx.stats, false);
                        }
                    }
                },
                else => {
                    const place = if (ctx.cursor.sub(pos).len() > K.cres_r) pos.add(dir.mul(K.cres_r)) else ctx.cursor;
                    _ = c.summon.spawn(ctx.g, .{ .owner = ctx.e, .team = u.team, .kind = .turret, .p = place, .hp = 200.0 + 20.0 * @as(f32, @floatFromInt(ctx.h.level)), .ad = c.effect.levelLerp(ctx.h.level, 35.0, 125.0) + c.effect.levelLerp(ctx.h.level, 0.30, 0.42) * bad + 0.50 * ctx.stats.ap, .armor = 25, .mr = 25, .range = 500, .attack_speed = 0.85 + ctx.stats.as_pct * 0.5, .proj_speed = 1450, .radius = 35, .ttl = 20.0, .tag = K.sentry_tag + d.u[1], .attack_vfx_slot = 0, .attack_vfx_variant = d.u[1] + 1 });
                    capSentries(ctx.g, ctx.e, 2);
                    ctx.g.emit(.{ .area = .{ .p = place, .dir = dir.angle(), .radius = 120, .a = &def.abilities[0], .src = ctx.e, .variant = active_w + 1 } });
                },
            }
        },
        2 => {
            const r_f: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
            c.addBuff(ctx.g, ctx.e, .{ .kind = .stats, .stats = .{ .as_pct = 0.20 + 0.05 * r_f, .lethality = 8.0 + 4.0 * r_f }, .time = 4.0, .src = ctx.e });
            if (ctx.g.sandbox) _ = rotateQueue(d, d.u[2]);
            ctx.g.emit(.{ .form_swap = .{ .src = ctx.e, .form = d.u[2] } });
            ctx.g.fx(pos, .{ .kind = .burst, .dur = 0.3, .radius = 100, .color = c.data.hero(ctx.h.kind).color });
        },
        3 => {
            d.f[8] = 0;
            d.ent[1] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &r_ab, r_ab.damage(ctx.spell.rank, .{ .ad = bad, .ap = ctx.stats.ap }), .{ .start = pos.add(dir.mul(u.radius)), .dir = dir, .explode = if (ctx.h.level >= 11) 350.0 else 250.0, .color = weapon_colors[@min(d.u[0], 4)], .size = 65, .vfx_slot = 3, .vfx_variant = d.u[0] + 1 });
            d.f[5..7].* = .{ @floatFromInt(d.u[0]), @floatFromInt(ctx.spell.rank) };
            d.f[10] = dir.angle();
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    ensureInit(h);
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const u = c.unit(g, e).?;
    const pos = c.posOf(g, e);
    d.stacks.tick(c.dt);
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[8], c.dt);
    if (h.cast.slot == 0 or h.cast.slot == 3) {
        if (d.f[9] == 0) {
            d.f[9] = 1;
            const c_dir = c.dirTo(pos, h.cast.at);
            const w_col = weapon_colors[@min(d.u[0], 4)];
            const tdur = h.cast.t + c.dt;
            if (h.cast.slot == 3 or d.u[0] == 0) {
                const ta = if (h.cast.slot == 3) &r_ab else &calibrum_q_ab;
                if (h.cast.slot == 3) d.f[8] = tdur;
                g.fx(pos, .{ .kind = .telegraph_rect, .dur = tdur, .radius = ta.range, .width = ta.radius, .dir = c_dir.angle(), .to = pos.add(c_dir.mul(ta.range)), .team = u.team, .color = w_col });
            } else switch (d.u[0]) {
                3 => g.fx(pos, .{ .kind = .telegraph_cone, .dur = tdur, .radius = K.inf_r, .width = K.inf_hw, .dir = c_dir.angle(), .team = u.team, .color = w_col }),
                4 => g.fx(if (h.cast.at.sub(pos).len() > K.cres_r) pos.add(c_dir.mul(K.cres_r)) else h.cast.at, .{ .kind = .telegraph_ring, .dur = tdur, .radius = 120, .team = u.team, .color = w_col }),
                else => {},
            }
        }
    } else d.f[8..10].* = .{ 0, 0 };
    if (!d.ent[1].isNone() and g.w.get(d.ent[1], .proj) == null) d.ent[1] = .none;
    if (!d.ent[2].isNone() and g.w.get(d.ent[2], .proj) == null) d.ent[2] = .none;
    if (d.f[1] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0 or g.aliveUnit(d.ent[0]) == null) calibrumMark(g, e, h, .none) else if (c.ord(g, e)) |ord| {
            const mdist = c.posOf(g, d.ent[0]).dist(pos);
            if (((ord.kind == .attack and ord.target.eql(d.ent[0])) or ord.kind == .attack_move or g.w.has(e, .bot)) and mdist <= 1800.0 and mdist > st.range + u.radius + c.radiusOf(g, d.ent[0]) + extraRange(h)) {
                const marked = d.ent[0];
                calibrumMark(g, e, h, .none);
                _ = c.spawnHoming(g, e, marked, null, st.ad + 15.0 + 15.0 * @as(f32, @floatFromInt(@max(1, h.rank[0]))) + 0.20 * bonusAd(h, st), .{ .start = pos, .speed = 2600, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .color = weapon_colors[0], .size = 26, .vfx_slot = 0, .vfx_variant = 1 });
                applyWeaponOnHit(g, e, h, marked, d.u[1], st, false);
            }
        }
    }
    if (d.f[2] > 0) {
        d.f[2] = @max(0.0, d.f[2] - c.dt);
        d.f[3] -= c.dt;
        while (d.f[3] <= 0 and d.f[4] > 0) {
            d.f[3] += @max(c.dt, d.f[7]);
            const w_used: u8 = if (@as(u8, @intFromFloat(d.f[4])) % 2 == 0) 1 else d.u[1];
            d.f[4] -= 1.0;
            var tgt = c.nearestHero(g, e, pos, K.sev_r);
            if (tgt.isNone()) tgt = c.nearestEnemy(g, e, pos, K.sev_r);
            if (!tgt.isNone()) {
                const strike_dmg = 10.0 + 10.0 * @as(f32, @floatFromInt(@max(1, h.rank[0]))) + 0.22 * st.ad;
                g.hit(.{ .src = e, .dst = tgt, .amount = strike_dmg, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .style = .arc_slash });
                _ = c.spawnHoming(g, e, tgt, null, 0, .{ .start = pos.add(c.dirTo(pos, c.posOf(g, tgt)).mul(u.radius * 0.7)), .speed = 2400, .dtype = .physical, .flags = .{}, .color = weapon_colors[@min(w_used, 4)], .size = 20, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 0, .vfx_variant = w_used + 1 });
                applyWeaponOnHit(g, e, h, tgt, w_used, st, w_used == 1);
                if (w_used == 1) applySeverumHeal(g, e, h, strike_dmg * c.effect.levelLerp(h.level, 0.05, 0.1775));
            }
        }
        if (d.f[2] == 0) d.f[4] = 0;
    }
    var sq = g.w.query(&.{ .summon, .attack, .order, .unit });
    while (sq.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(e) or s.kind != .turret or s.tag < K.sentry_tag or r.get(.attack).anim <= 0.95) continue;
        const tgt = r.get(.order).target;
        if (!tgt.isNone() and g.aliveUnit(tgt) != null) applyWeaponOnHit(g, e, h, tgt, s.tag - K.sentry_tag, st, false);
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    ensureInit(h);
    const d = c.dyn(h);
    const st = c.st(g, src).?.*;
    if (flags.ability and !flags.proc and !d.ent[2].isNone()) if (if (c.pos(g, d.ent[2])) |qp| c.posOf(g, dst).dist(qp.p) <= 240 + tu.radius else false) {
        calibrumMark(g, src, h, dst);
        d.ent[2] = .none;
        const dst_p = c.posOf(g, dst);
        g.emit(.{ .area = .{ .p = dst_p, .dir = c.dirTo(c.posOf(g, src), dst_p).angle(), .radius = 110, .a = &def.abilities[0], .src = src, .variant = 1 } });
    };
    if (flags.ability and !flags.proc and !d.ent[1].isNone()) if (if (c.pos(g, d.ent[1])) |rp| c.posOf(g, dst).dist(rp.p) <= 320 + tu.radius else false) {
        d.ent[1] = .none;
        const r_w: u8 = @intFromFloat(d.f[5]);
        const r_idx = c.rankIdx(@intFromFloat(@max(1.0, d.f[6])), 3);
        const dst_p = c.posOf(g, dst);
        g.emit(.{ .area = .{ .p = dst_p, .dir = d.f[10], .radius = if (h.level >= 11) 350.0 else 250.0, .a = &def.abilities[3], .src = src, .variant = r_w + 1 } });
        switch (r_w) {
            0 => {
                calibrumMark(g, src, h, dst);
                g.hit(.{ .src = src, .dst = dst, .amount = 20.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.25 * bonusAd(h, st), .dtype = .physical, .flags = .{ .proc = true }, .style = .ult_burst });
            },
            1 => applySeverumHeal(g, src, h, 120.0 + 60.0 * @as(f32, @floatFromInt(r_idx))),
            2 => _ = c.applyCc(g, src, dst, .slow, 3.5, 0.75),
            3 => {
                const splash = 50.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.70 * st.ad;
                for (c.effect.queryCircle(g, src, c.teamOf(g, src), dst_p, 300.0, .{}).slice()) |sdst| g.hit(.{ .src = src, .dst = sdst, .amount = splash, .dtype = .physical, .flags = .{ .proc = true }, .style = .ult_burst });
            },
            4 => {
                for (0..5) |_| _ = d.stacks.add(20, 6.0);
            },
            else => {},
        }
    };
    if (flags.basic and !flags.proc and !tu.kind.structure()) if (d.u[0] == 1) applySeverumHeal(g, src, h, dealt * c.effect.levelLerp(h.level, 0.02, 0.07)) else applyWeaponOnHit(g, src, h, dst, d.u[0], st, false);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    ensureInit(ctx.h);
    const d = c.dyn(ctx.h);
    return switch (ctx.slot) {
        3 => (ctx.ehp.hp < ctx.ehp.max * 0.85 or ctx.dist <= 750) and c.aiLead(ctx, 1200, 0.20),
        0 => switch (d.u[0]) {
            0 => ctx.dist <= 1350,
            1, 3 => ctx.dist <= 520,
            2 => hasGravitumSlowedEnemy(ctx.g, ctx.e),
            else => ctx.dist <= 600,
        } and ctx.cast(if (d.u[0] == 4) ctx.p.add(c.dirTo(ctx.p, ctx.tp).mul(@min(ctx.dist * 0.5, 250.0))) else ctx.tp.add(ctx.vel.mul(0.18))),
        1 => d.u[0] == 2 and !hasGravitumSlowedEnemy(ctx.g, ctx.e) and c.aiSelf(ctx, 550),
        2 => c.aiSelf(ctx, 750),
        else => false,
    };
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "aphelios kit" {
    const t = c.std.testing;
    try t.expect(def.abilities.len == 4 and def.base.range == 550);
    var r = try c.Rig.init(.aphelios);
    defer r.deinit();
    const mh = c.hero(r.g, r.me).?;
    r.maxFoe();
    r.run(0.1);
    r.fullMp();
    try t.expect(mainWeapon(mh) == 0 and offWeapon(mh) == 1 and extraRange(mh) == K.cal_r and mh.kit.dyn.u[4] == 50 and mh.kit.dyn.u[5] == 50);
    r.g.events.clearRetainingCapacity();
    r.cast(1, r.myPos());
    var saw_w_area = false;
    for (r.g.events.items) |ev| saw_w_area = saw_w_area or (ev == .area and ev.area.src.eql(r.me) and ev.area.variant == 2);
    try t.expect(mainWeapon(mh) == 1 and offWeapon(mh) == 0 and extraRange(mh) == 0 and saw_w_area);
    r.run(0.9);
    castRun(&r, 1, r.myPos(), 0.1);
    try t.expectEqual(@as(u8, 0), mainWeapon(mh));
    r.g.teleport(r.foe, .{ .x = 7300, .y = 7000 });
    const hp0 = r.foeHp(r.foe);
    castRun(&r, 0, r.foePos(), 0.05);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(1.0);
    try t.expect(mh.kit.dyn.u[4] == 40 and r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .stats));
    for (0..4) |_| {
        r.run(8.5);
        castRun(&r, 0, r.foePos(), 0.50);
    }
    try t.expect(mainWeapon(mh) == 2 and mh.kit.dyn.u[4] == 50);
    r.run(1.2);
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max;
    r.meAt(6400, 7000);
    r.foeAt(6800, 7000);
    r.attack(r.foe);
    r.run(1.5);
    castRun(&r, 0, r.foePos(), 0.5);
    try t.expect(r.hasBuff(r.foe, .root));
    const q_next_before = mh.kit.dyn.u[2];
    castRun(&r, 2, r.myPos(), 0.2);
    try t.expect(mh.kit.dyn.u[2] != q_next_before);
    r.stop();
    fhp.hp = fhp.max;
    castRun(&r, 3, r.foePos(), 0.1);
    try t.expect(mh.kit.dyn.f[8] > 0);
    r.run(1.0);
    try t.expect(r.foeHp(r.foe) < fhp.max);
}

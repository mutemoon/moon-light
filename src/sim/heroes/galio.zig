const c = @import("common.zig");

const K = .{ .w_chan = 2.0, .w_ramp = 1.25, .w_min = 175.0, .w_max = 350.0, .r_chan = 2.75, .q_tag = @as(u8, 1) };

pub const def: c.data.HeroDef = .{
    .name = "加里奥",
    .title = "巨神",
    .role = "守护者",
    .lore = "以禁魔石雕铸的巨像守卫，凭双翼护佑友军、以战风与嘲讽镇压法师。",
    .passive = .{ "巨石碾击", "周期性强化下次普攻，获得40%攻速并对目标周围造成基于等级、攻击、法强与额外魔抗的范围魔法伤害（AD部分可暴击）；技能命中英雄或史诗野怪减少3秒冷却" },
    .base = .{ .hp = 600, .mp = 410, .hp_regen = 1.6, .mp_regen = 1.9, .ad = 59, .armor = 24, .mr = 32, .attack_speed = 0.625, .ms = 340, .range = 150 },
    .per = .{ .hp = 130.89, .mp = 41.4, .hp_regen = 0.168, .mp_regen = 0.146, .ad = 3.61, .armor = 4.89, .mr = 2.13 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .merc_treads, .riftmaker, .zhonyas, .rabadons, .jaksho, .spirit_visage },
    .abilities = .{
        .{ .name = "战争之风", .desc = "向两侧发出两股交汇风爆造成70-210(+70%法强)魔法伤害，并在交汇处生成持续2秒的移动龙卷风，每0.5秒造成目标最大生命百分比魔法伤害", .kind = .special, .style = .bolt_magic, .cd = 11, .cd_per = 1, .mana = 70, .dmg = 70, .dmg_per = 35, .ap = 0.70, .dtype = .magic, .range = 825, .radius = 150, .speed = 1400, .windup = 0.25, .recover = 0.10 },
        .{ .name = "杜朗石像", .desc = "被动：脱战12/10/8秒获7.5%-13.5%最大生命护盾。主动：引导最多2秒获得双抗减伤并减速自身15%，再次释放或结束时嘲讽周围0.5-1.5秒并造成伤害", .kind = .special, .style = .buff_shield, .cd = 18, .cd_per = 1, .mana = 50, .dmg = 20, .dmg_per = 10, .ap = 0.30, .dtype = .magic, .range = 350, .radius = 350, .windup = 0, .recover = 0 },
        .{ .name = "正义之拳", .desc = "后撤一步后向前冲刺直到命中敌方英雄或地形，对穿过敌人造成90-250(+90%法强)魔法伤害（对非英雄减少80%）并击飞与暴露0.75秒", .kind = .special, .style = .dash_strike, .cd = 11, .cd_per = 1, .mana = 50, .dmg = 90, .dmg_per = 40, .ap = 0.90, .dtype = .magic, .range = 650, .radius = 200, .speed = 2300, .windup = 0, .recover = 0.10 },
        .{ .name = "英雄登场", .desc = "选定友军位置为落点，重置杜朗石像护盾并为区域内友军提供5秒护盾；2.75秒引导后着陆造成150/250/350(+70%法强)魔法伤害、击退并嘲讽0.75秒", .kind = .special, .style = .ult_control, .cd = 180, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 0.70, .dtype = .magic, .range = 4000, .radius = 650, .windup = 0, .recover = 0.15 },
    },
};

fn bonusStat(h: *const c.comp.Hero, val: f32, base: f32, per: f32) f32 {
    return @max(0.0, val - (base + per * @as(f32, @floatFromInt(h.level -| 1))));
}
fn wPassiveRecharge(level: u8) f32 {
    return if (level >= 11) 8.0 else if (level >= 6) 10.0 else 12.0;
}
fn wPassiveShieldAmount(h: *const c.comp.Hero, max_hp: f32) f32 {
    return if (h.rank[1] == 0) 0 else max_hp * (0.075 + 0.015 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))));
}
fn rRange(rank: u8) f32 {
    return 4000.0 + 750.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 3)));
}
fn wFrac(rem_t: f32) f32 {
    return c.std.math.clamp(c.std.math.clamp(K.w_chan - rem_t, 0.0, K.w_chan) / K.w_ramp, 0.0, 1.0);
}
fn clearDash(m: *c.comp.Mover) void {
    m.dash_t = 0;
    m.dash_dur = 0;
    m.dash_arc_h = 0;
    m.dash_surf_y = 0;
    m.dash_slot = 255;
}
fn refreshWPassiveShield(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[1] == 0) return;
    const hp = c.hp(g, e) orelse return;
    const delta = wPassiveShieldAmount(h, hp.max) - hp.shield;
    if (delta > 1.0) {
        c.shieldUnit(g, e, delta, 120.0);
        h.spell.alt_cd_max[2] = hp.shield;
    }
}
fn findTargetAlly(g: *c.Game, src: c.Entity, cursor: ?c.Vec2, max_range: f32) c.Entity {
    const my_pos = c.posOf(g, src);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (g.heroes[c.teamOf(g, src)]) |ally| {
        if (ally.eql(src) or g.aliveUnit(ally) == null) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(my_pos) > max_range) continue;
        const score = if (cursor) |cur| ap.dist(cur) else ap.dist(my_pos);
        if (score < best_score) {
            best_score = score;
            best = ally;
        }
    }
    return best;
}
fn releaseW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, rem_t: f32) void {
    if (h.kit.dyn.u[0] == 0) return;
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.u[1] = 1;
    h.kit.dyn.channel = .{};
    h.spell.alt_cd[2] = 2.0;
    g.fields.clearSlot(g, e, 1);
    if (c.buf(g, e)) |b| b.remove(.slow);
    const st = if (c.st(g, e)) |s| s.* else def.base;
    const frac = wFrac(rem_t);
    const radius = K.w_min + (K.w_max - K.w_min) * frac;
    const rank = @max(1, h.rank[1]);
    const w_def = &def.abilities[1];
    const dmg = w_def.damage(rank, st) * (1.0 + 2.0 * frac);
    const taunt_dur = 0.5 + 1.0 * frac;
    h.kit.dyn.u[2] = 1;
    const p = c.posOf(g, e);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), p, radius, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        if (dmg > 0) g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = w_def.style });
        if (c.unit(g, dst)) |du| if (du.kind == .hero) {
            _ = c.applyCc(g, e, dst, .taunt, taunt_dur, 0);
            _ = c.applyCc(g, e, dst, .slow, taunt_dur + 0.5, 0.75);
        };
    }
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = radius, .a = w_def, .src = e } });
    const cd = w_def.cooldown(rank, st);
    h.cd[1] = cd;
    h.cd_max[1] = cd;
}
fn beginForwardDash(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    h.kit.dyn.u[4] = 2;
    const target = c.posOf(g, e).add(c.Vec2.fromAngle(h.spell.alt_cd_max[0]).mul(def.abilities[2].range));
    if (!c.dashUnit(g, e, .{ .cursor = target, .range = def.abilities[2].range, .speed = def.abilities[2].speed, .wall_mode = .stop_at_wall })) h.kit.dyn.u[4] = 0;
}
fn sweepJusticePunch(g: *c.Game, e: c.Entity, h: *c.comp.Hero) bool {
    const p = c.posOf(g, e);
    const st = if (c.st(g, e)) |s| s.* else def.base;
    const e_def = &def.abilities[2];
    const full_dmg = e_def.damage(@max(1, h.kit.dyn.u[5]), st);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), p, 180.0, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const du = c.unit(g, dst) orelse continue;
        if (c.buf(g, dst)) |b| {
            const already = for (b.list) |x| {
                if (x.kind == .knockup and x.src.eql(e) and x.time > 0.45) break true;
            } else false;
            if (already) continue;
        }
        g.hit(.{ .src = e, .dst = dst, .amount = if (du.kind == .hero) full_dmg else full_dmg * 0.20, .dtype = .magic, .flags = .{ .ability = true }, .style = e_def.style });
        _ = c.applyCc(g, e, dst, .knockup, 0.75, 0);
        du.reveal = @max(du.reveal, 0.75);
        if (du.kind == .hero) return true;
    }
    return false;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0) return 70.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)));
    if (slot == 1 and h.kit.dyn.u[0] == 1) return 0;
    return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.spell.alt_cd[0] <= 0) s.as_pct += 0.40;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[0] <= 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (h.spell.alt_cd[0] > 0) return .{};
    const st = if (c.st(g, e)) |s| s.* else def.base;
    return .{ .magic_bonus = c.effect.levelLerp(h.level, 15.0, 126.76) + 0.40 * st.ap + 0.60 * bonusStat(h, st.mr, def.base.mr, def.per.mr), .crit_mult = 0.55, .hit_style = .sunder };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.spell.alt_cd[0] > 0) return;
    h.spell.alt_cd[0] = 5.0;
    const st = if (c.st(g, e)) |s| s.* else def.base;
    const tp = c.posOf(g, target);
    const ad_mult: f32 = if (st.crit > 0 and g.prng.random().float(f32) < st.crit) (2.30 + st.crit_dmg) else 1.0;
    const aoe_dmg = c.effect.levelLerp(h.level, 15.0, 126.76) + ad_mult * st.ad + 0.40 * st.ap + 0.60 * bonusStat(h, st.mr, def.base.mr, def.per.mr);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), tp, 250.0, .{ .exclude = target }).slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) g.hit(.{ .src = e, .dst = dst, .amount = aoe_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .sunder });
    g.fx(tp, .{ .kind = .ring, .dur = 0.25, .radius = 250.0, .color = def.abilities[0].color });
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 1) h.kit.dyn.u[2] = 1;
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or dealt <= 0 or h.kit.dyn.u[2] == 0) return;
    if (tu.kind == .hero or tu.kind == .dragon or tu.kind == .baron) {
        h.kit.dyn.u[2] = 0;
        h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - 3.0);
    }
}
pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt > 0) h.spell.alt_cd[1] = wPassiveRecharge(h.level);
}
pub fn damageMult(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    if ((h.kit.dyn.u[0] == 0 and h.spell.alt_cd[2] <= 0) or dtype == .true_damage) return 1.0;
    const st = if (c.st(g, dst)) |s| s.* else def.base;
    const r: f32 = @floatFromInt(c.rankIdx(@max(1, h.rank[1]), 5));
    const bmr = bonusStat(h, st.mr, def.base.mr, def.per.mr);
    const bhp = bonusStat(h, st.hp, def.base.hp, def.per.hp);
    if (dtype == .physical) return @max(0.10, 1.0 - @min(0.85, (0.125 + 0.025 * r) + 0.01 * (st.ap / 100.0) + 0.04 * (bmr / 100.0)));
    return @max(0.10, 1.0 - @min(0.90, (0.25 + 0.05 * r) + 0.04 * (st.ap / 100.0) + 0.08 * (bmr / 100.0) + 0.01 * (bhp / 100.0)));
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (h.kit.dyn.u[0] == 1) return slot == 1;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) return false;
    return if (slot == 3) !findTargetAlly(g, e, null, rRange(h.rank[3])).isNone() else true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot == 1 and h.kit.dyn.u[0] == 1) {
        releaseW(g, e, h, h.kit.dyn.channel.t);
        return true;
    }
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot == 1) {
        releaseW(g, e, h, 0.0);
        return;
    }
    if (slot != 3) return;
    h.kit.dyn.u[3] = 0;
    g.fields.clearSlot(g, e, 3);
    const land_p = c.kits.clampPos(g, e, g.nav.snap(cursor));
    if (c.mov(g, e)) |m| {
        clearDash(m);
        c.movement.stop(m);
    }
    if (c.pos(g, e)) |pos| {
        pos.p = land_p;
        pos.prev = land_p;
    }
    if (c.ord(g, e)) |o| o.* = .{};
    const st = if (c.st(g, e)) |s| s.* else def.base;
    const r_def = &def.abilities[3];
    const dmg = r_def.damage(@max(1, h.rank[3]), st);
    h.kit.dyn.u[2] = 1;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), land_p, r_def.radius, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = r_def.style });
        if (g.aliveUnit(dst)) |du| if (!du.kind.structure() and (if (c.buf(g, dst)) |db| !db.has(.unstoppable) and !db.has(.stasis) else true)) if (c.mov(g, dst)) |dm| if (c.pos(g, dst)) |dp| {
            const delta = dp.p.sub(land_p);
            const pdir = if (delta.len() < 5.0) c.Vec2.init(1, 0) else delta.norm();
            var step: f32 = 0;
            while (step < 180.0) {
                const next = @min(180.0, step + 20.0);
                if (!g.nav.walkable(dp.p.add(pdir.mul(next)))) break;
                step = next;
            }
            if (step > 20.0) c.movement.dashTo(dm, dp.p, c.kits.clampPos(g, dst, dp.p.add(pdir.mul(step))), 1500.0, 254);
        };
        _ = c.applyCc(g, e, dst, .knockup, 0.75, 0);
        _ = c.applyCc(g, e, dst, .taunt, 0.75, 0);
    }
    g.emit(.{ .area = .{ .p = land_p, .dir = 0, .radius = r_def.radius, .a = r_def, .src = e } });
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const p = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    if (ctx.slot == 0) {
        const dir = c.dirTo(p, ctx.cursor);
        const off = c.Vec2.init(-dir.y, dir.x).mul(95.0);
        const target = p.add(dir.mul(c.std.math.clamp(ctx.cursor.sub(p).len(), 120.0, ctx.spell.def.range)));
        const path_len = p.add(off).dist(target);
        const speed = ctx.spell.def.speed;
        ctx.h.kit.dyn.u[2] = 1;
        for ([2]f32{ 1, -1 }) |sgn| {
            const start = if (sgn > 0) p.add(off) else p.sub(off);
            _ = c.spawnLinear(ctx.g, ctx.e, target, ctx.spell.def, ctx.dmg * 0.5, .{ .start = start, .dir = c.dirTo(start, target), .speed = speed, .range = path_len, .width = 60.0, .pierce = true, .curve = 225.0 * sgn, .vfx_slot = 0 });
        }
        const travel_t = path_len / speed;
        if (c.spawnZone(ctx.g, ctx.e, target, ctx.spell.def.radius, travel_t + 2.05, .{ .slot = 0, .tag = K.q_tag, .arm_t = travel_t, .no_vfx = true })) |f| {
            f.p2 = dir;
            f.cc_amt = 0.02 + 0.01 * (ctx.stats.ap / 100.0);
            f.tick_acc = 0.5;
            f.hp_ticks = 4;
        }
    } else if (ctx.slot == 1) {
        ctx.h.kit.dyn.u[0] = 1;
        ctx.h.kit.dyn.u[1] = 0;
        ctx.h.cd[1] = 0;
        ctx.h.spell.alt_cd[2] = K.w_chan + 0.1;
        ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
        _ = c.spawnZone(ctx.g, ctx.e, p, K.w_min, K.w_chan + 0.10, .{ .slot = 1, .follow_owner = true });
        c.startChannel(ctx.h, 1, K.w_chan, ctx.cursor, .none, true);
    } else if (ctx.slot == 2) {
        const dir = c.dirTo(p, ctx.cursor);
        ctx.h.spell.alt_cd_max[0] = dir.angle();
        ctx.h.kit.dyn.u[4] = 1;
        ctx.h.kit.dyn.u[5] = @max(1, ctx.spell.rank);
        ctx.h.kit.dyn.u[2] = 1;
        if (!c.dashUnit(ctx.g, ctx.e, .{ .cursor = p.sub(dir.mul(180.0)), .range = 180.0, .speed = 480.0, .wall_mode = .stop_at_wall })) beginForwardDash(ctx.g, ctx.e, ctx.h);
    } else if (ctx.slot == 3) {
        const ally = findTargetAlly(ctx.g, ctx.e, ctx.cursor, rRange(ctx.spell.rank));
        if (ally.isNone()) return;
        const land_p = c.posOf(ctx.g, ally);
        ctx.h.spell.alt_cd[1] = 0;
        refreshWPassiveShield(ctx.g, ctx.e, ctx.h);
        const shield_amt = if (ctx.h.rank[1] > 0) wPassiveShieldAmount(ctx.h, if (c.hp(ctx.g, ctx.e)) |hp| hp.max else ctx.stats.hp) else (100.0 + 0.075 * ctx.stats.hp);
        for (ctx.g.heroes[team]) |fh| if (ctx.g.aliveUnit(fh) != null and c.posOf(ctx.g, fh).dist(land_p) <= ctx.spell.def.radius) c.shieldUnit(ctx.g, fh, shield_amt, 5.0);
        ctx.h.kit.dyn.u[3] = 1;
        ctx.h.kit.dyn.pt[0] = land_p;
        ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
        _ = c.spawnZone(ctx.g, ctx.e, land_p, ctx.spell.def.radius, K.r_chan + 0.05, .{ .slot = 3, .charge_dur = K.r_chan });
        c.startChannel(ctx.h, 3, K.r_chan, land_p, ally, false);
        ctx.g.fx(land_p, .{ .kind = .telegraph_ring, .dur = K.r_chan, .radius = ctx.spell.def.radius, .inner = 260.0, .team = team, .color = ctx.spell.def.color });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse {
        for ([_]usize{ 0, 1, 3, 4 }) |i| h.kit.dyn.u[i] = 0;
        g.fields.clearSlot(g, e, 1);
        g.fields.clearSlot(g, e, 3);
        return;
    };
    if (c.hp(g, e)) |hp| {
        if (hp.shield < h.spell.alt_cd_max[2] - 0.5) h.spell.alt_cd[1] = wPassiveRecharge(h.level);
        h.spell.alt_cd_max[2] = hp.shield;
        if (hp.last_hit > g.time - 0.1) h.spell.alt_cd[1] = wPassiveRecharge(h.level) else if (h.spell.alt_cd[1] <= 0) refreshWPassiveShield(g, e, h);
    }
    h.kit.dyn.u[1] = if (h.spell.alt_cd[2] > 0 and h.kit.dyn.u[0] == 0) 1 else 0;
    if (h.kit.dyn.u[0] == 1) {
        if (!h.kit.dyn.channel.active or h.kit.dyn.channel.slot != 1) releaseW(g, e, h, h.kit.dyn.channel.t) else {
            c.addBuff(g, e, .{ .kind = .slow, .value = 0.15, .time = 0.10, .src = e });
            const cur_r = K.w_min + (K.w_max - K.w_min) * wFrac(h.kit.dyn.channel.t);
            const cur_p = c.posOf(g, e);
            for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.slot == 1) {
                f.p = cur_p;
                f.radius = cur_r;
                break;
            };
        }
    }
    if (h.kit.dyn.u[3] > 0) {
        if (!h.kit.dyn.channel.active or h.kit.dyn.channel.slot != 3) {
            h.kit.dyn.u[3] = 0;
            g.fields.clearSlot(g, e, 3);
            if (c.mov(g, e)) |m| clearDash(m);
        } else if (h.kit.dyn.u[3] == 1 and K.r_chan - h.kit.dyn.channel.t >= 0.85) {
            h.kit.dyn.u[3] = 2;
            const land_p = h.kit.dyn.pt[0];
            const dist = c.posOf(g, e).dist(land_p);
            if (dist >= 2.0) _ = c.dashUnit(g, e, .{ .cursor = land_p, .range = dist + 20.0, .speed = dist / @max(0.25, h.kit.dyn.channel.t - 0.05), .wall_mode = .free, .arc_h = 5.5, .slot = 255 });
        }
    }
    if (h.kit.dyn.u[4] > 0) {
        if (c.mov(g, e)) |m| {
            if (h.kit.dyn.u[4] == 1) {
                if (m.dash_t <= 0) beginForwardDash(g, e, h);
            } else {
                const hit_hero = sweepJusticePunch(g, e, h);
                if (hit_hero or m.dash_t <= 0) {
                    if (hit_hero) {
                        m.dash_t = 0;
                        m.dash_dur = 0;
                        c.movement.stop(m);
                    }
                    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = h.spell.alt_cd_max[0], .radius = 180.0, .a = &def.abilities[2], .src = e } });
                    h.kit.dyn.u[4] = 0;
                }
            }
        } else h.kit.dyn.u[4] = 0;
    }
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e) or f.tag != K.q_tag) continue;
        if (f.arm_t > 0) {
            if (c.tickWindow(&f.arm_t)) {
                f.no_vfx = false;
                g.emit(.{ .area = .{ .p = f.p, .dir = f.p2.angle(), .radius = f.radius, .a = &def.abilities[0], .src = e } });
            }
            continue;
        }
        f.p = f.p.add(f.p2.mul(100.0 * c.dt));
        f.tick_acc -= c.dt;
        if (f.tick_acc <= 0 and f.hp_ticks > 0) {
            f.tick_acc += 0.5;
            f.hp_ticks -= 1;
            for (c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{}).slice()) |dst| {
                const du = c.unit(g, dst) orelse continue;
                if (c.hp(g, dst)) |dhp| g.hit(.{ .src = e, .dst = dst, .amount = if (du.kind.wild()) @min(dhp.max * f.cc_amt, 150.0) else dhp.max * f.cc_amt, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
            }
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const h = ctx.h;
    if (ctx.slot == 1) {
        if (h.kit.dyn.u[0] == 1) return if ((K.w_chan - h.kit.dyn.channel.t) >= K.w_ramp or ctx.dist > 320.0) ctx.cast(ctx.p) else false;
        return c.aiSelf(ctx, 320.0);
    }
    if (h.kit.dyn.u[0] == 1) return false;
    if (ctx.slot == 0) return c.aiLead(ctx, ctx.a.range * 0.92, 0.22);
    if (ctx.slot == 2) return c.aiBand(ctx, 150.0 - 0.0001, ctx.a.range * 0.95, ctx.tp);
    if (ctx.slot == 3) {
        const ally = findTargetAlly(ctx.g, ctx.e, ctx.tp, rRange(h.rank[3]));
        if (!ally.isNone()) if (c.hp(ctx.g, ally)) |ahp| if (ahp.hp < ahp.max * 0.70 and c.posOf(ctx.g, ally).dist(ctx.tp) <= ctx.a.radius * 0.85) return ctx.cast(c.posOf(ctx.g, ally));
    }
    return false;
}

fn galioDuel(foe_x: f32) !c.Rig {
    var r = try c.Rig.init(.galio);
    r.maxFoe();
    r.foeAt(foe_x, 7000);
    r.run(0.05);
    r.fullMp();
    if (c.hp(r.g, r.foe)) |fhp| fhp.hp = fhp.max;
    return r;
}
fn hasMatch(g: *c.Game, me: c.Entity, tag: u8) bool {
    if (tag == 0) {
        var q = g.w.query(&.{.proj});
        while (q.next()) |pr| if (pr.get(.proj).vfx_slot == 0 and @abs(pr.get(.proj).curve) >= 200.0) return true;
    } else if (tag == 1) {
        for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(me) and f.slot == 1 and f.radius >= K.w_max - 5.0) return true;
    } else {
        var q = g.w.query(&.{.fx});
        while (q.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).inner > 0) return true;
    }
    return false;
}
test "galio passive colossal smash deals aoe magic damage and ability hit reduces cd" {
    var r = try galioDuel(6520);
    defer r.deinit();
    const dummy = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000, .armor = 0, .mr = 0 } });
    r.tick();
    const h = c.hero(r.g, r.me).?;
    const dhp = c.hp(r.g, dummy).?;
    const d0 = dhp.hp;
    try c.std.testing.expect(h.spell.alt_cd[0] <= 0);
    r.attack(r.foe);
    r.run(1.1);
    r.stop();
    const cd0 = h.spell.alt_cd[0];
    try c.std.testing.expect(cd0 > 0 and r.foeHp(r.foe) < c.hp(r.g, r.foe).?.max and dhp.hp < d0);
    r.cast(0, r.foePos());
    r.run(0.8);
    try c.std.testing.expect(h.spell.alt_cd[0] < cd0 - 2.0);
}
test "galio Q converging winds and W charge taunt and DR" {
    var r = try galioDuel(6620);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    c.hp(r.g, r.me).?.hp = c.hp(r.g, r.me).?.max;
    r.cast(0, r.foePos());
    r.run(0.30);
    try c.std.testing.expect(hasMatch(r.g, r.me, 0));
    r.run(0.25);
    const blast = fhp.hp;
    try c.std.testing.expect(blast < fhp.max);
    r.run(2.2);
    try c.std.testing.expect(fhp.hp < blast);
    r.foeAt(6600, 7000);
    fhp.hp = fhp.max;
    try c.std.testing.expect(damageMult(r.g, r.me, h, .magic) == 1.0);
    r.cast(1, r.foePos());
    r.run(1.3);
    try c.std.testing.expect(damageMult(r.g, r.me, h, .magic) < 0.70 and hasMatch(r.g, r.me, 1));
    r.cast(1, r.foePos());
    r.run(0.1);
    try c.std.testing.expect(fhp.hp < fhp.max and r.hasBuff(r.foe, .taunt) and h.cd[1] > 0);
}
test "galio E justice punch knocks up and R hero entrance shields and taunts" {
    var r = try galioDuel(6750);
    defer r.deinit();
    r.g.teleport(r.ally, .{ .x = 7400, .y = 7000 });
    r.tick();
    const fhp = c.hp(r.g, r.foe).?;
    r.cast(2, .{ .x = 6850, .y = 7000 });
    r.run(0.8);
    try c.std.testing.expect(fhp.hp < fhp.max and r.hasBuff(r.foe, .knockup));
    r.run(1.0);
    r.foeAt(7520, 7000);
    fhp.hp = fhp.max;
    r.fullMp();
    r.cast(3, .{ .x = 7400, .y = 7000 });
    r.run(0.2);
    try c.std.testing.expect(c.hp(r.g, r.ally).?.shield > 0 and hasMatch(r.g, r.me, 2));
    r.run(2.7);
    try c.std.testing.expect(r.myPos().dist(.{ .x = 7400, .y = 7000 }) < 100.0 and fhp.hp < fhp.max and r.hasBuff(r.foe, .knockup) and r.hasBuff(r.foe, .taunt));
}

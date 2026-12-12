const c = @import("common.zig");
const tentacle_tag: u8 = 1;
const tentacle_reach: f32 = 802.75;
pub const def: c.data.HeroDef = .{
    .name = "俄洛伊",
    .title = "海兽祭司",
    .role = "战士 · 坦克",
    .lore = "以古神触须席卷战场的重装战士，将敌人的灵魂拖出体外并把阵地化为绝望深渊。",
    .passive = .{ "夺命者的预言", "定期在附近地形生成触须；触须挥击造成物理伤害并为俄洛伊回复 5% 已损生命值。" },
    .base = .{ .hp = 656, .mp = 350, .hp_regen = 9.5, .mp_regen = 7.5, .ad = 68, .armor = 35, .mr = 32, .attack_speed = 0.625, .ms = 350, .range = 125 },
    .per = .{ .hp = 115, .mp = 60, .hp_regen = 0.85, .mp_regen = 0.75, .ad = 5.0, .armor = 5.0, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .abilities = .{
        .{ .name = "触须重击", .desc = "被动提升触须伤害 10–30%；主动向前猛击一条触须造成物理伤害，命中英雄或灵魂回复 5% 已损生命值。", .kind = .special, .style = .zone_phys, .cd = 10, .cd_per = 1, .mana = 40, .dtype = .physical, .range = tentacle_reach, .radius = 95, .windup = 0.75, .recover = 0.15 },
        .{ .name = "残酷教训", .desc = "强化下次普攻获得 225 额外攻击距离并跃向目标，造成 3–5% (+3.5%/100 AD) 最大生命值额外物理伤害，并命令附近触须重击目标。", .kind = .special, .style = .cleave, .cd = 4, .mana = 30, .dtype = .physical, .range = 350, .windup = 0, .recover = 0.05 },
        .{ .name = "灵魂试炼", .desc = "向目标方向拉出敌方英雄的灵魂，灵魂受到的 25–45% (+8%/100 AD) 伤害会传递给本体；灵魂被击杀或本体拉断链接后会变为躯壳并定期生成触须。", .kind = .special, .style = .bolt_phys, .cd = 16, .cd_per = 1, .mana = 35, .dtype = .physical, .range = 950, .radius = 50, .windup = 0.25, .recover = 0.10 },
        .{ .name = "信仰之跃", .desc = "位移免疫地跃起砸地，对周围 500 范围敌人造成 150/250/350 (+50% 额外 AD) 物理伤害，每命中一名英雄召唤一条触须，8 秒内 W 冷却减半且触须加速挥击。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 25, .mana = 100, .dmg = 150, .dmg_per = 100, .dtype = .physical, .range = 500, .radius = 500, .windup = 0.50, .recover = 0.15 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .black_cleaver, .steelcaps, .steraks_gage, .sundered_sky, .spirit_visage, .deaths_dance },
};

fn spiritEchoRatio(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @min(1.0, 0.25 + 0.05 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[2]) - 1)) + 0.08 * (st.ad / 100.0));
}
fn isHeroOrSpirit(g: *const c.Game, spirit: c.Entity, dst: c.Entity) bool {
    return (if (c.unit(g, dst)) |du| du.kind == .hero else false) or (!spirit.isNone() and dst.eql(spirit));
}
fn spawnTentacleAt(g: *c.Game, owner: c.Entity, team: u8, pos: c.Vec2, max_keep: u8, untargetable: bool) c.Entity {
    const ent = c.summon.spawn(g, .{ .owner = owner, .team = team, .kind = .soldier, .p = g.nav.snap(pos), .hp = 200, .armor = 0, .mr = 0, .ms = 0, .range = tentacle_reach, .radius = 35, .ttl = 30.0, .leash = 0, .untargetable = untargetable, .tag = tentacle_tag });
    c.summon.killOldest(g, owner, tentacle_tag, max_keep);
    return ent;
}
fn hasTentacleNear(g: *c.Game, owner: c.Entity, p: c.Vec2, min_dist: f32) bool {
    var q = g.w.query(&.{ .summon, .unit, .pos });
    while (q.next()) |r| if (r.get(.unit).alive and r.get(.summon).owner.eql(owner) and r.get(.summon).tag == tentacle_tag and r.get(.pos).p.dist(p) < min_dist) return true;
    return false;
}
fn tentacleSlamHit(g: *c.Game, owner: c.Entity, h: *const c.comp.Hero, st: c.data.Stats, origin: c.Vec2, angle: f32, variant: u8) void {
    const dmg = (c.effect.levelLerp(h.level, 9.0, 200.0) + 1.10 * st.ad + 0.40 * st.ap) * (if (h.rank[0] > 0) 1.0 + 0.10 + 0.05 * @as(f32, @floatFromInt(h.rank[0] - 1)) else 1.0);
    const spirit = c.dynConst(h).ent[0];
    var healed: u8 = 0;
    for (c.effect.queryRect(g, owner, c.teamOf(g, owner), origin, angle, tentacle_reach, 95.0, .{}).slice()) |dst| {
        g.hit(.{ .src = owner, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .zone_phys });
        if (isHeroOrSpirit(g, spirit, dst)) healed +|= 1;
    }
    for (0..healed) |_| if (c.hp(g, owner)) |hp| {
        const missing = @max(0.0, hp.max - hp.hp);
        if (missing > 0) _ = c.healUnit(g, owner, owner, missing * 0.05);
    };
    g.emit(.{ .area = .{ .p = origin, .dir = angle, .radius = tentacle_reach, .a = &def.abilities[0], .src = owner, .variant = variant } });
}
fn commandTentaclesSlam(g: *c.Game, owner: c.Entity, h: *const c.comp.Hero, target_p: c.Vec2) void {
    const is_ult = c.dynConst(h).f[9] > 0;
    const delay: f32 = if (is_ult) 0.25 else 0.50;
    const team = c.teamOf(g, owner);
    var q = g.w.query(&.{ .summon, .unit, .pos });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner) or s.tag != tentacle_tag or r.get(.pos).p.dist(target_p) > tentacle_reach + 60.0) continue;
        const at = c.atk(g, r.e) orelse continue;
        const mv = c.mov(g, r.e) orelse continue;
        const ord = c.ord(g, r.e) orelse continue;
        if (at.cd > 0 or mv.stuck > 0) continue;
        const tpos = r.get(.pos);
        const dir = c.dirTo(tpos.p, target_p);
        const angle = dir.angle();
        tpos.face = angle;
        tpos.prev_face = angle;
        at.cd = if (is_ult) 2.0 else 3.5;
        mv.stuck = delay;
        ord.point = target_p;
        if (!is_ult) g.fx(tpos.p, .{ .kind = .telegraph_rect, .dur = delay, .radius = tentacle_reach, .width = 95.0, .dir = angle, .to = tpos.p.add(dir.mul(tentacle_reach)), .team = team, .color = c.style.vfx_pal.ember });
    }
}
fn clearSpirit(g: *c.Game, owner: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (!d.ent[0].isNone()) {
        if (c.unit(g, d.ent[0])) |su| su.alive = false;
        g.w.kill(d.ent[0]);
    }
    g.fields.clearSlot(g, owner, 2);
    d.ent[0..2].* = .{ .none, .none };
    d.f[2..4].* = .{ 0, 0 };
}
fn spawnSpirit(g: *c.Game, owner: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    clearSpirit(g, owner, h);
    const d = c.dyn(h);
    const op = c.posOf(g, owner);
    const tp = c.posOf(g, target);
    const pull_start = g.nav.snap(tp);
    const sp_pos = g.nav.snap(op.add(c.dirTo(op, tp).mul(130.0)));
    const t_hp = c.hp(g, target) orelse return;
    const t_st = c.st(g, target) orelse return;
    const t_u = c.unit(g, target) orelse return;
    const s_hp = @max(1.0, t_hp.hp);
    const spirit = c.summon.spawn(g, .{ .owner = owner, .team = t_u.team, .kind = .soldier, .p = pull_start, .hp = s_hp, .armor = t_st.armor, .mr = t_st.mr, .ms = 0, .range = 0, .radius = 45, .ttl = 7.5, .leash = 0, .tag = 2, .mimic_target = target });
    if (c.pos(g, spirit)) |spos| if (c.pos(g, target)) |tpos| {
        spos.face = tpos.face;
        spos.prev_face = tpos.face;
    };
    d.ent[0..2].* = .{ spirit, target };
    d.f[2..4].* = .{ 7.0, s_hp };
    d.f[6] = 0;
    d.pt[2..4].* = .{ pull_start, sp_pos };
    if (g.fields.spawnTether(owner, target, c.teamOf(g, owner), sp_pos, 1000.0, 7.0, 0, .true_damage)) |ti| {
        g.fields.list[ti].anchor_ent = spirit;
        g.fields.list[ti].resolve_pull = false;
        g.fields.list[ti].slot = 2;
    }
    if (c.spawnZone(g, owner, sp_pos, 125.0, 7.0, .{ .dtype = .true_damage, .slot = 2 })) |f| {
        f.follow_target = true;
        f.target = spirit;
    }
    g.emit(.{ .area = .{ .p = pull_start, .dir = c.dirTo(pull_start, sp_pos).angle(), .radius = @max(100.0, pull_start.dist(sp_pos)), .a = &def.abilities[2], .src = owner } });
    if (c.st(g, owner) != null) commandTentaclesSlam(g, owner, h, sp_pos);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    return sp.def.mana + (if (sp.origin_slot == 0 or sp.origin_slot == 2) 5.0 * @as(f32, @floatFromInt(sp.rank -| 1)) else 0);
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[7] > 0) 225.0 else 0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[7] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (c.dynConst(h).f[7] <= 0) return .{};
    const st = c.st(g, e) orelse return .{};
    const thp = c.hp(g, target) orelse return .{};
    const r = @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[1]) - 1));
    return .{ .extra_phys = @max(20.0 + 10.0 * r, thp.max * (0.03 + 0.005 * r + 0.035 * (st.ad / 100.0))), .hit_style = .cleave };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[7] <= 0) return;
    d.f[7] = 0;
    const tp = c.posOf(g, target);
    const p = c.posOf(g, e);
    const st = c.st(g, e) orelse return;
    const u = c.unit(g, e) orelse return;
    const tu = c.unit(g, target) orelse return;
    if (p.dist(tp) > st.range + u.radius + tu.radius + 10.0) _ = c.dashUnit(g, e, .{ .cursor = tp, .range = 250.0, .speed = 1400.0, .wall_mode = .cross_if_landable, .arc_h = 1.35 });
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(p, tp).angle(), .radius = 180.0, .a = &def.abilities[1], .src = e } });
    commandTentaclesSlam(g, e, h, tp);
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 3) {
        c.dyn(h).f[8] = 0.50;
        c.addBuff(g, e, .{ .kind = .unstoppable, .time = 0.50 });
    }
}
pub fn onIncomingCc(h: *c.comp.Hero, cc: c.data.Cc) bool {
    return c.dynConst(h).f[8] > 0 and cc == .knockup;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or dealt <= 0) return;
    const d = c.dyn(h);
    if (d.ent[0].isNone() or !dst.eql(d.ent[0]) or g.aliveUnit(d.ent[1]) == null) return;
    const st = c.st(g, src) orelse return;
    const echo = dealt * spiritEchoRatio(h, st.*);
    d.f[6] += dealt;
    if (echo > 0) g.hit(.{ .src = src, .dst = d.ent[1], .amount = echo, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .bolt_phys });
}
fn killSpiritVisualProj(g: *c.Game, d: *c.kits.DynState) void {
    if (d.ent[3].isNone()) return;
    g.w.kill(d.ent[3]);
    d.ent[3] = .none;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.aliveUnit(e) orelse return;
    const p = c.posOf(g, e);
    const st = c.st(g, e) orelse return;
    for (7..10) |i| c.tickDown(&d.f[i], c.dt);
    for ([_]struct { slot: u8, bit: u8, ring: bool, rng: f32, wid: f32, col: [3]f32 }{ .{ .slot = 0, .bit = 1, .ring = false, .rng = tentacle_reach, .wid = 95.0, .col = c.style.vfx_pal.ember }, .{ .slot = 2, .bit = 2, .ring = false, .rng = 950.0, .wid = 50.0, .col = c.style.vfx_pal.aqua }, .{ .slot = 3, .bit = 4, .ring = true, .rng = 500.0, .wid = 0, .col = c.style.vfx_pal.aqua } }) |cfg| {
        if (h.cast.slot == cfg.slot and h.cast.t > 0) {
            if ((d.u[1] & cfg.bit) == 0) {
                d.u[1] |= cfg.bit;
                const dir = c.dirTo(p, h.cast.at);
                if (cfg.ring) g.fx(p, .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt, .radius = cfg.rng, .team = u.team, .color = cfg.col }) else g.fx(p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = cfg.rng, .width = cfg.wid, .dir = dir.angle(), .to = p.add(dir.mul(cfg.rng)), .team = u.team, .color = cfg.col });
            }
        } else d.u[1] &= ~cfg.bit;
    }
    var tq = g.w.query(&.{ .summon, .unit, .mover, .order });
    while (tq.next()) |tr| {
        const s = tr.get(.summon);
        if (!tr.get(.unit).alive or !s.owner.eql(e) or s.tag != tentacle_tag or !c.tickWindow(&tr.get(.mover).stuck)) continue;
        if (c.pos(g, tr.e)) |tpos| {
            const ang = c.dirTo(tpos.p, tr.get(.order).point).angle();
            tentacleSlamHit(g, e, h, st.*, tpos.p, ang, 1);
            tpos.face = ang;
            tpos.prev_face = ang;
        }
        if (c.atk(g, tr.e)) |at| at.anim = 1.0;
    }
    c.tickDown(&d.f[0], c.dt);
    if (d.f[0] <= 0) {
        const cap: u8 = if (d.f[9] > 0) 6 else 4;
        d.f[0] = 1.0;
        if (c.summon.countOwned(g, e, tentacle_tag) < cap) outer: for ([_]f32{ 220, 380, 540, 700, 860 }) |rad| for (0..12) |ai| {
            const probe = p.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(ai)) * (c.std.math.tau / 12.0)).mul(rad));
            if (g.nav.walkable(probe)) continue;
            const spot = g.nav.snap(probe);
            if (spot.dist(p) <= 950.0 and !hasTentacleNear(g, e, spot, 480.0)) {
                _ = spawnTentacleAt(g, e, u.team, spot, cap, d.f[9] > 0);
                d.f[0] = @max(7.0, 20.0 - 0.75 * @as(f32, @floatFromInt(h.level -| 1)));
                break :outer;
            }
        };
    }
    if (d.u[0] == 1) {
        const prev = d.pt[0];
        const step = @min(1900.0 * c.dt, d.f[1]);
        const next = prev.add(d.pt[1].mul(step));
        d.pt[0] = next;
        d.f[1] -= step;
        const blocked = g.fields.checkProjectile(u.team, prev, next, 50.0) != null;
        var hit_ent: c.Entity = .none;
        if (!blocked) {
            var best_d: f32 = c.std.math.floatMax(f32);
            var uq = g.w.query(&.{ .unit, .pos, .health });
            while (uq.next()) |r| {
                const tu = r.get(.unit);
                if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
                const up = r.get(.pos).p;
                if (c.Vec2.segDist(up, prev, next) > 50.0 + tu.radius) continue;
                const proj_d = up.sub(prev).dot(d.pt[1]);
                if (proj_d < best_d) {
                    best_d = proj_d;
                    hit_ent = r.e;
                }
            }
        }
        if (blocked or !hit_ent.isNone() or d.f[1] <= 0) {
            d.u[0] = 0;
            killSpiritVisualProj(g, d);
            if (!blocked and !hit_ent.isNone() and c.unit(g, hit_ent).?.kind == .hero) spawnSpirit(g, e, h, hit_ent);
        }
    }
    if (!d.ent[0].isNone()) {
        const spirit = d.ent[0];
        const host = d.ent[1];
        d.f[2] -= c.dt;
        if (d.f[2] > 6.84) if (c.pos(g, spirit)) |spos| {
            const pull_u = c.std.math.clamp((7.0 - d.f[2]) / 0.16, 0.0, 1.0);
            const cur = d.pt[2].lerp(d.pt[3], pull_u * pull_u * (3.0 - 2.0 * pull_u));
            spos.p = cur;
            spos.prev = cur;
        };
        const spirit_hp_now: f32 = if (c.hp(g, spirit)) |shp| @max(0.0, shp.hp) else 0;
        const extra_lost = @max(0.0, @max(0.0, d.f[3] - spirit_hp_now) - d.f[6]);
        if (extra_lost > 0 and g.aliveUnit(host) != null) {
            const echo = extra_lost * spiritEchoRatio(h, st.*);
            if (echo > 0) g.hit(.{ .src = e, .dst = host, .amount = echo, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .bolt_phys });
        }
        d.f[3] = spirit_hp_now;
        d.f[6] = 0;
        if (g.aliveUnit(host) == null) clearSpirit(g, e, h) else if (g.aliveUnit(spirit) == null or spirit_hp_now <= 0 or c.posOf(g, host).dist(c.posOf(g, spirit)) > 1000.0) {
            clearSpirit(g, e, h);
            d.ent[2] = host;
            d.f[4..6].* = .{ 10.0, 0.25 };
            _ = c.applyCc(g, e, host, .slow, 1.5, 0.80);
            g.fields.clearSlot(g, e, 1);
            if (c.spawnZone(g, e, c.posOf(g, host), 120.0, 10.0, .{ .dtype = .true_damage, .slot = 1 })) |f| {
                f.follow_target = true;
                f.target = host;
            }
        } else if (d.f[2] <= 0) clearSpirit(g, e, h);
    } else d.f[6] = 0;
    if (!d.ent[2].isNone()) {
        const vessel = d.ent[2];
        if (c.tickWindow(&d.f[4]) or g.aliveUnit(vessel) == null) {
            d.ent[2] = .none;
            d.f[4] = 0;
            g.fields.clearSlot(g, e, 1);
        } else if (c.tickWindow(&d.f[5])) {
            d.f[5] = 3.0;
            const vp = c.posOf(g, vessel);
            if (!hasTentacleNear(g, e, vp, 450.0)) _ = spawnTentacleAt(g, e, u.team, vp.add(c.dirTo(vp, p).mul(220.0)), if (d.f[9] > 0) 6 else 4, d.f[9] > 0);
            commandTentaclesSlam(g, e, h, vp);
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const u = c.unit(g, e) orelse return;
    const p = c.posOf(g, e);
    switch (ctx.slot) {
        0 => tentacleSlamHit(g, e, ctx.h, ctx.stats, p, c.dirTo(p, ctx.cursor).angle(), 0),
        1 => {
            d.f[7] = 6.0;
            if (c.atk(g, e)) |at| at.cd = 0;
            if (d.f[9] > 0) ctx.h.cd[1] *= 0.5;
        },
        2 => {
            killSpiritVisualProj(g, d);
            d.u[0] = 1;
            d.pt[0..2].* = .{ p, c.dirTo(p, ctx.cursor) };
            d.f[1] = 950.0;
            d.ent[3] = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, 0, .{ .start = p, .dir = d.pt[1], .speed = 1900.0, .range = 950.0, .width = 50.0, .dtype = .physical, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 2 });
        },
        3 => {
            const bonus_ad = @max(0.0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1))));
            const dmg = 150.0 + 100.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.50 * bonus_ad;
            const hits = c.effect.queryCircle(g, e, u.team, p, 500.0, .{});
            var tent_spawns: u8 = 0;
            for (hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
                if (isHeroOrSpirit(g, d.ent[0], dst)) tent_spawns +|= 1;
            }
            d.f[9] = 8.0;
            if (tent_spawns > 0) {
                const count = @min(@as(u8, 6), tent_spawns);
                const base_ang = (if (c.pos(g, e)) |ep| ep.face else @as(f32, 0.0)) + 1.1;
                for (0..count) |i| _ = spawnTentacleAt(g, e, u.team, p.add(c.Vec2.fromAngle(base_ang + @as(f32, @floatFromInt(i)) * (c.std.math.tau / @as(f32, @floatFromInt(count)))).mul(220.0)), 6, true);
            }
            var q = g.w.query(&.{ .summon, .unit, .attack });
            while (q.next()) |r| {
                if (r.get(.unit).alive and r.get(.summon).owner.eql(e) and r.get(.summon).tag == tentacle_tag) r.get(.attack).cd = 0;
            }
            commandTentaclesSlam(g, e, ctx.h, if (hits.len == 1) c.posOf(g, hits.slice()[0]) else p);
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = 500.0, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 450 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) ctx.cast(ctx.p) else false,
        2 => if (c.dynConst(ctx.h).ent[0].isNone()) c.aiLead(ctx, 850, 0.15) else false,
        1 => c.aiTarget(ctx, 340),
        0 => c.aiLead(ctx, 750, 0.2),
        else => false,
    };
}
fn prepIllaoi(rig: *c.Rig, x: f32) f32 {
    rig.foeAt(x, 7000);
    const fh = c.hp(rig.g, rig.foe).?;
    fh.hp = c.st(rig.g, rig.foe).?.hp;
    rig.run(0.05);
    rig.fullMp();
    return fh.hp;
}

test "illaoi P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.illaoi);
    defer r.deinit();
    r.maxFoe();
    const ph = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    const foe_hp_q = prepIllaoi(&r, 6700);
    php.hp = php.max * 0.5;
    const hp_before = php.hp;
    r.cast(0, .{ .x = 6800, .y = 7000 });
    r.run(0.15);
    try expect(r.hasFx(.telegraph_rect) and @abs(foe_hp_q - fhp.hp) < 1.0);
    r.run(0.75);
    try expect(fhp.hp < foe_hp_q and php.hp > hp_before);
    const tent = spawnTentacleAt(r.g, r.me, 0, .{ .x = 6500, .y = 6850 }, 4, false);
    r.run(0.05);
    r.fullMp();
    fhp.hp = fhp.max;
    const foe_hp_w = fhp.hp;
    r.cast(1, .{ .x = 6700, .y = 7000 });
    try expect(empoweredAttack(ph) and extraRange(ph) > 0);
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    const hp_after_w = fhp.hp;
    try expect(!empoweredAttack(ph) and hp_after_w < foe_hp_w - 100.0 and c.atk(r.g, tent).?.cd > 0 and r.hasFx(.telegraph_rect));
    r.run(0.65);
    try expect(fhp.hp < hp_after_w - 50.0);
    c.summon.killOldest(r.g, r.me, tentacle_tag, 0);
    r.run(0.05);
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 6400, .y = 7200 });
    c.hp(r.g, foe2).?.hp = c.st(r.g, foe2).?.hp;
    const hp1 = prepIllaoi(&r, 6600);
    const hp2 = r.foeHp(foe2);
    r.cast(3, .{ .x = 6400, .y = 7000 });
    try expect(onIncomingCc(ph, .knockup));
    r.run(0.15);
    try expect(r.hasFx(.telegraph_ring));
    r.run(0.55);
    try expect(fhp.hp < hp1 - 120.0 and r.foeHp(foe2) < hp2 - 120.0 and c.summon.countOwned(r.g, r.me, tentacle_tag) >= 2 and c.dynConst(ph).f[9] > 0);
    r.cast(1, .{ .x = 6600, .y = 7000 });
    r.run(0.1);
    try expect(ph.cd[1] <= 2.1);
    c.summon.killOldest(r.g, r.me, tentacle_tag, 0);
    c.dyn(ph).f[9] = 0;
    c.dyn(ph).f[7] = 0;
    r.g.teleport(foe2, .{ .x = 12000, .y = 12000 });
    _ = prepIllaoi(&r, 6750);
    r.cast(2, .{ .x = 6750, .y = 7000 });
    r.run(0.15);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.50);
    const spirit = c.dynConst(ph).ent[0];
    try expect(!spirit.isNone() and r.g.aliveUnit(spirit) != null and r.g.w.get(spirit, .summon).?.mimic_target.eql(r.foe) and for (r.g.fields.list) |f| {
        if (f.kind == .tether and f.slot == 2 and f.owner.eql(r.me)) break true;
    } else false);
    const foe_hp_e = fhp.hp;
    r.g.hit(.{ .src = r.me, .dst = spirit, .amount = 500, .dtype = .physical, .flags = .{ .ability = true } });
    r.run(0.1);
    try expect(fhp.hp < foe_hp_e - 100.0);
    r.g.hit(.{ .src = r.me, .dst = spirit, .amount = 5000, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.4);
    try expect(c.dynConst(ph).ent[0].isNone() and c.dynConst(ph).ent[2].eql(r.foe) and c.dynConst(ph).f[4] > 0);
    c.summon.killOldest(r.g, r.me, tentacle_tag, 0);
    c.dyn(ph).f[0] = 0;
    const s = r.g.nav.snap(.{ .x = 5800, .y = 6600 });
    r.meAt(s.x, s.y);
    r.run(0.25);
    try expect(c.summon.countOwned(r.g, r.me, tentacle_tag) >= 1);
}

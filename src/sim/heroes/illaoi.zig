//! Illaoi (俄洛伊) — Kraken Priestess: passive tentacles, Q slam + amp, W harsh lunge, E spirit/vessel, R leap.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const tentacle_tag: u8 = 1;
const spirit_tag: u8 = 2;
const max_passive_tentacles: u8 = 4;
const max_ult_tentacles: u8 = 6;
const tentacle_reach: f32 = 802.75;
const tentacle_half_width: f32 = 95.0;
const spirit_range: f32 = 950.0;
const spirit_speed: f32 = 1900.0;
const spirit_dur: f32 = 7.0;
const spirit_leash: f32 = 1000.0;
const vessel_dur: f32 = 10.0;
const w_bonus_range: f32 = 225.0;

pub const def: c.data.HeroDef = .{
    .name = "俄洛伊",
    .title = "海兽祭司",
    .role = "战士 · 坦克",
    .lore = "以古神触须席卷战场的重装战士，将敌人的灵魂拖出体外并把阵地化为绝望深渊。",
    .passive = .{ "夺命者的预言", "定期在附近地形生成触须；触须挥击造成物理伤害并为俄洛伊回复 5% 已损生命值。" },
    .base = .{
        .hp = 656,
        .mp = 350,
        .hp_regen = 9.5,
        .mp_regen = 7.5,
        .ad = 68,
        .armor = 35,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 350,
        .range = 125,
    },
    .per = .{
        .hp = 115,
        .mp = 60,
        .hp_regen = 0.85,
        .mp_regen = 0.75,
        .ad = 5.0,
        .armor = 5.0,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .abilities = .{
        .{
            .name = "触须重击",
            .desc = "被动提升触须伤害 10–30%；主动向前猛击一条触须造成物理伤害，命中英雄或灵魂回复 5% 已损生命值。",
            .kind = .special,
            .style = .zone_phys,
            .cd = 10,
            .cd_per = 1,
            .mana = 40,
            .dtype = .physical,
            .range = 802.75,
            .radius = 95,
            .windup = 0.75,
            .recover = 0.15,
        },
        .{
            .name = "残酷教训",
            .desc = "强化下次普攻获得 225 额外攻击距离并跃向目标，造成 3–5% (+3.5%/100 AD) 最大生命值额外物理伤害，并命令附近触须重击目标。",
            .kind = .special,
            .style = .cleave,
            .cd = 4,
            .mana = 30,
            .dtype = .physical,
            .range = 350,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "灵魂试炼",
            .desc = "向目标方向拉出敌方英雄的灵魂，灵魂受到的 25–45% (+8%/100 AD) 伤害会传递给本体；灵魂被击杀或本体拉断链接后会变为躯壳并定期生成触须。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 16,
            .cd_per = 1,
            .mana = 35,
            .dtype = .physical,
            .range = 950,
            .radius = 50,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "信仰之跃",
            .desc = "位移免疫地跃起砸地，对周围 500 范围敌人造成 150/250/350 (+50% 额外 AD) 物理伤害，每命中一名英雄召唤一条触须，8 秒内 W 冷却减半且触须加速挥击。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 25,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .dtype = .physical,
            .range = 500,
            .radius = 500,
            .windup = 0.50,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .black_cleaver, .steelcaps, .steraks_gage, .sundered_sky, .spirit_visage, .deaths_dance },
};

fn baseAd(h: *const c.comp.Hero) f32 {
    return def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
}

fn passiveCd(level: u8) f32 {
    return @max(7.0, 20.0 - 0.75 * @as(f32, @floatFromInt(level -| 1)));
}

fn tentacleDamage(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base = c.effect.levelLerp(h.level, 9.0, 200.0) + 1.10 * st.ad + 0.40 * st.ap;
    const q_amp: f32 = if (h.rank[0] > 0) 1.0 + 0.10 + 0.05 * @as(f32, @floatFromInt(h.rank[0] - 1)) else 1.0;
    return base * q_amp;
}

fn spiritEchoRatio(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const rank = @max(@as(u8, 1), h.rank[2]);
    const base = 0.25 + 0.05 * @as(f32, @floatFromInt(rank - 1));
    return @min(1.0, base + 0.08 * (st.ad / 100.0));
}

fn healMissingPct(g: *Game, e: Entity, pct: f32) void {
    const hp = g.w.get(e, .health) orelse return;
    const missing = @max(0.0, hp.max - hp.hp);
    if (missing > 0) _ = c.effect.healUnit(g, e, e, missing * pct);
}

fn spawnTentacleAt(g: *Game, owner: Entity, team: u8, pos: Vec2, max_keep: u8, untargetable: bool) Entity {
    const snapped = g.nav.snap(pos);
    const ent = c.summon.spawn(g, .{
        .owner = owner,
        .team = team,
        .kind = .soldier,
        .p = snapped,
        .hp = 200,
        .armor = 0,
        .mr = 0,
        .ms = 0,
        .range = tentacle_reach,
        .radius = 35,
        .ttl = 30.0,
        .leash = 0,
        .untargetable = untargetable,
        .tag = tentacle_tag,
    });
    c.summon.killOldest(g, owner, tentacle_tag, max_keep);
    return ent;
}

fn hasTentacleNear(g: *Game, owner: Entity, p: Vec2, min_dist: f32) bool {
    var q = g.w.query(&.{ .summon, .unit, .pos });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner) or s.tag != tentacle_tag) continue;
        if (r.get(.pos).p.dist(p) < min_dist) return true;
    }
    return false;
}

fn findTerrainSpot(g: *Game, owner: Entity, around: Vec2, min_tent_sep: f32) ?Vec2 {
    const radii = [_]f32{ 220, 380, 540, 700, 860 };
    for (radii) |rad| {
        for (0..12) |ai| {
            const ang = @as(f32, @floatFromInt(ai)) * (std.math.tau / 12.0);
            const probe = around.add(Vec2.fromAngle(ang).mul(rad));
            if (g.nav.walkable(probe)) continue;
            const spot = g.nav.snap(probe);
            if (spot.dist(around) > 950.0) continue;
            if (!hasTentacleNear(g, owner, spot, min_tent_sep)) return spot;
        }
    }
    return null;
}

fn executeTentacleSlam(g: *Game, owner: Entity, h: *const c.comp.Hero, st: c.data.Stats, tent: Entity, target_p: Vec2) void {
    const tpos = g.w.get(tent, .pos) orelse return;
    const at = g.w.get(tent, .attack) orelse return;
    const dir = c.dirTo(tpos.p, target_p);
    const angle = dir.angle();
    tpos.face = angle;
    tpos.prev_face = angle;
    at.anim = 1.0;

    const team = c.teamOf(g, owner);
    const dmg = tentacleDamage(h, st);
    const hits = c.effect.queryRect(g, owner, team, tpos.p, angle, tentacle_reach, tentacle_half_width, .{});
    const spirit = c.dynConst(h).ent[0];
    var healed_count: u8 = 0;
    for (hits.slice()) |dst| {
        g.hit(.{ .src = owner, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .zone_phys });
        const is_hero = if (g.w.get(dst, .unit)) |du| du.kind == .hero else false;
        if (is_hero or (!spirit.isNone() and dst.eql(spirit))) healed_count +|= 1;
    }
    for (0..healed_count) |_| healMissingPct(g, owner, 0.05);
    g.emit(.{ .area = .{ .p = tpos.p, .dir = angle, .radius = tentacle_reach, .a = &def.abilities[0], .src = owner, .variant = 1 } });
}

fn slamTentacle(g: *Game, owner: Entity, h: *const c.comp.Hero, st: c.data.Stats, tent: Entity, target_p: Vec2) bool {
    _ = st;
    _ = g.aliveUnit(tent) orelse return false;
    const at = g.w.get(tent, .attack) orelse return false;
    const mv = g.w.get(tent, .mover) orelse return false;
    const ord = g.w.get(tent, .order) orelse return false;
    if (at.cd > 0 or mv.stuck > 0) return false;
    const tpos = g.w.get(tent, .pos) orelse return false;
    const dir = c.dirTo(tpos.p, target_p);
    const angle = dir.angle();
    tpos.face = angle;
    tpos.prev_face = angle;
    const is_ult = c.dynConst(h).f[9] > 0;
    const slam_delay: f32 = if (is_ult) 0.25 else 0.50;
    at.cd = if (is_ult) 2.0 else 3.5;
    mv.stuck = slam_delay;
    ord.point = target_p;

    if (!is_ult) {
        g.fx(tpos.p, .{
            .kind = .telegraph_rect,
            .dur = slam_delay,
            .radius = tentacle_reach,
            .width = tentacle_half_width,
            .dir = angle,
            .to = tpos.p.add(dir.mul(tentacle_reach)),
            .team = c.teamOf(g, owner),
            .color = style.vfx_pal.ember,
        });
    }
    return true;
}

fn commandTentaclesSlam(g: *Game, owner: Entity, h: *const c.comp.Hero, st: c.data.Stats, target_p: Vec2) void {
    var q = g.w.query(&.{ .summon, .unit, .pos });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner) or s.tag != tentacle_tag) continue;
        if (r.get(.pos).p.dist(target_p) <= tentacle_reach + 60.0) {
            _ = slamTentacle(g, owner, h, st, r.e, target_p);
        }
    }
}

fn clearSpirit(g: *Game, owner: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (!d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .unit)) |su| su.alive = false;
        g.w.kill(d.ent[0]);
    }
    g.fields.clearSlot(g, owner, 2);
    d.ent[0] = .none;
    d.ent[1] = .none;
    d.f[2] = 0;
    d.f[3] = 0;
}

fn triggerVessel(g: *Game, owner: Entity, h: *c.comp.Hero, host: Entity) void {
    const d = c.dyn(h);
    d.ent[2] = host;
    d.f[4] = vessel_dur;
    d.f[5] = 0.25;
    _ = c.effect.applyCc(g, owner, host, .slow, 1.5, 0.80);
    g.fields.clearSlot(g, owner, 1);
    if (g.fields.spawnGroundZone(owner, c.teamOf(g, owner), c.posOf(g, host), 120.0, vessel_dur, 0, 0, .true_damage)) |zi| {
        g.fields.list[zi].follow_target = true;
        g.fields.list[zi].target = host;
        g.fields.list[zi].slot = 1;
    }
}

fn spawnSpirit(g: *Game, owner: Entity, h: *c.comp.Hero, target: Entity) void {
    clearSpirit(g, owner, h);
    const d = c.dyn(h);
    const op = c.posOf(g, owner);
    const tp = c.posOf(g, target);
    const dir = c.dirTo(op, tp);
    const pull_start = g.nav.snap(tp);
    const sp_pos = g.nav.snap(op.add(dir.mul(130.0)));
    const t_hp = g.w.get(target, .health) orelse return;
    const t_st = g.w.get(target, .stats) orelse return;
    const t_u = g.w.get(target, .unit) orelse return;
    const s_hp = @max(1.0, t_hp.hp);

    const spirit = c.summon.spawn(g, .{
        .owner = owner,
        .team = t_u.team,
        .kind = .soldier,
        .p = pull_start,
        .hp = s_hp,
        .armor = t_st.armor,
        .mr = t_st.mr,
        .ms = 0,
        .range = 0,
        .radius = 45,
        .ttl = spirit_dur + 0.5,
        .leash = 0,
        .tag = spirit_tag,
        .mimic_target = target,
    });
    if (g.w.get(spirit, .pos)) |spos| {
        if (g.w.get(target, .pos)) |tpos| {
            spos.face = tpos.face;
            spos.prev_face = tpos.face;
        }
    }
    d.ent[0] = spirit;
    d.ent[1] = target;
    d.f[2] = spirit_dur;
    d.f[3] = s_hp;
    d.f[6] = 0;
    d.pt[2] = pull_start;
    d.pt[3] = sp_pos;

    const my_team = c.teamOf(g, owner);
    if (g.fields.spawnTether(owner, target, my_team, sp_pos, spirit_leash, spirit_dur, 0, .true_damage)) |ti| {
        g.fields.list[ti].anchor_ent = spirit;
        g.fields.list[ti].resolve_pull = false;
        g.fields.list[ti].slot = 2;
    }
    if (g.fields.spawnGroundZone(owner, my_team, sp_pos, 125.0, spirit_dur, 0, 0, .true_damage)) |zi| {
        g.fields.list[zi].follow_target = true;
        g.fields.list[zi].target = spirit;
        g.fields.list[zi].slot = 2;
    }

    g.emit(.{ .area = .{
        .p = pull_start,
        .dir = c.dirTo(pull_start, sp_pos).angle(),
        .radius = @max(100.0, pull_start.dist(sp_pos)),
        .a = &def.abilities[2],
        .src = owner,
    } });

    if (g.w.get(owner, .stats)) |st| {
        commandTentaclesSlam(g, owner, h, st.*, sp_pos);
    }
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    const extra: f32 = if (sp.origin_slot == 0 or sp.origin_slot == 2)
        5.0 * @as(f32, @floatFromInt(sp.rank -| 1))
    else
        0;
    return sp.def.mana + extra;
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[7] > 0) w_bonus_range else 0;
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[7] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (c.dynConst(h).f[7] <= 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const thp = g.w.get(target, .health) orelse return .{};
    const rank = @max(@as(u8, 1), h.rank[1]);
    const pct = 0.03 + 0.005 * @as(f32, @floatFromInt(rank - 1)) + 0.035 * (st.ad / 100.0);
    const min_dmg = 20.0 + 10.0 * @as(f32, @floatFromInt(rank - 1));
    return .{
        .extra_phys = @max(min_dmg, thp.max * pct),
        .hit_style = .cleave,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[7] <= 0) return;
    d.f[7] = 0;

    const tp = c.posOf(g, target);
    const pos = c.posOf(g, e);
    const st = g.w.get(e, .stats) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const tu = g.w.get(target, .unit) orelse return;
    if (pos.dist(tp) > st.range + u.radius + tu.radius + 10.0) {
        _ = c.effect.dashUnit(g, e, .{ .cursor = tp, .range = 250.0, .speed = 1400.0, .wall_mode = .cross_if_landable, .arc_h = 1.35 });
    }
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 180.0, .a = &def.abilities[1], .src = e } });
    commandTentaclesSlam(g, e, h, st.*, tp);
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 3) {
        c.dyn(h).f[8] = 0.50;
        if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .unstoppable, .time = 0.50 });
    }
}

pub fn onIncomingCc(h: *c.comp.Hero, cc: c.data.Cc) bool {
    return c.dynConst(h).f[8] > 0 and cc == .knockup;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = tu;
    if (flags.proc or dealt <= 0) return;
    const d = c.dyn(h);
    if (d.ent[0].isNone() or !dst.eql(d.ent[0])) return;
    const host = d.ent[1];
    if (g.aliveUnit(host) == null) return;
    const st = g.w.get(src, .stats) orelse return;
    const echo = dealt * spiritEchoRatio(h, st.*);
    d.f[6] += dealt;
    if (echo > 0) {
        g.hit(.{ .src = src, .dst = host, .amount = echo, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .bolt_phys });
    }
}

fn killSpiritVisualProj(g: *Game, d: *c.kits.DynState) void {
    if (!d.ent[3].isNone()) {
        g.w.kill(d.ent[3]);
        d.ent[3] = .none;
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.aliveUnit(e) orelse return;
    const pos = c.posOf(g, e);
    const st = g.w.get(e, .stats) orelse return;

    d.f[7] = @max(0.0, d.f[7] - c.dt);
    d.f[8] = @max(0.0, d.f[8] - c.dt);
    d.f[9] = @max(0.0, d.f[9] - c.dt);

    // Windup telegraphs for Q (0), E (2), R (3).
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if ((d.u[1] & 1) == 0) {
            d.u[1] |= 1;
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = tentacle_reach,
                .width = tentacle_half_width,
                .dir = dir.angle(),
                .to = pos.add(dir.mul(tentacle_reach)),
                .team = u.team,
                .color = style.vfx_pal.ember,
            });
        }
    } else {
        d.u[1] &= ~@as(u8, 1);
    }

    if (h.cast.slot == 2 and h.cast.t > 0) {
        if ((d.u[1] & 2) == 0) {
            d.u[1] |= 2;
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = spirit_range,
                .width = 50.0,
                .dir = dir.angle(),
                .to = pos.add(dir.mul(spirit_range)),
                .team = u.team,
                .color = style.vfx_pal.aqua,
            });
        }
    } else {
        d.u[1] &= ~@as(u8, 2);
    }

    if (h.cast.slot == 3 and h.cast.t > 0) {
        if ((d.u[1] & 4) == 0) {
            d.u[1] |= 4;
            g.fx(pos, .{
                .kind = .telegraph_ring,
                .dur = h.cast.t + c.dt,
                .radius = 500.0,
                .team = u.team,
                .color = style.vfx_pal.aqua,
            });
        }
    } else {
        d.u[1] &= ~@as(u8, 4);
    }

    // Resolve pending tentacle slams after their telegraph windup.
    var tq = g.w.query(&.{ .summon, .unit, .mover, .order });
    while (tq.next()) |tr| {
        const s = tr.get(.summon);
        if (!tr.get(.unit).alive or !s.owner.eql(e) or s.tag != tentacle_tag) continue;
        const mv = tr.get(.mover);
        if (mv.stuck > 0) {
            mv.stuck -= c.dt;
            if (mv.stuck <= 0) {
                mv.stuck = 0;
                executeTentacleSlam(g, e, h, st.*, tr.e, tr.get(.order).point);
            }
        }
    }

    // Passive: periodic tentacle spawn near terrain.
    d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[0] <= 0) {
        const cap = if (d.f[9] > 0) max_ult_tentacles else max_passive_tentacles;
        if (c.summon.countOwned(g, e, tentacle_tag) < cap) {
            if (findTerrainSpot(g, e, pos, 480.0)) |spot| {
                _ = spawnTentacleAt(g, e, u.team, spot, cap, d.f[9] > 0);
                d.f[0] = passiveCd(h.level);
            } else {
                d.f[0] = 1.0;
            }
        } else {
            d.f[0] = 1.0;
        }
    }

    // E tendril projectile flight.
    if (d.u[0] == 1) {
        const prev = d.pt[0];
        const step = @min(spirit_speed * c.dt, d.f[1]);
        const next = prev.add(d.pt[1].mul(step));
        d.pt[0] = next;
        d.f[1] -= step;

        if (g.fields.checkProjectile(u.team, prev, next, 50.0) != null) {
            d.u[0] = 0;
            killSpiritVisualProj(g, d);
        } else {
            var hit_ent: Entity = .none;
            var best_d: f32 = std.math.floatMax(f32);
            var uq = g.w.query(&.{ .unit, .pos, .health });
            while (uq.next()) |r| {
                const tu = r.get(.unit);
                if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
                const up = r.get(.pos).p;
                if (Vec2.segDist(up, prev, next) > 50.0 + tu.radius) continue;
                const proj_d = up.sub(prev).dot(d.pt[1]);
                if (proj_d < best_d) {
                    best_d = proj_d;
                    hit_ent = r.e;
                }
            }
            if (!hit_ent.isNone()) {
                d.u[0] = 0;
                killSpiritVisualProj(g, d);
                if (g.w.get(hit_ent, .unit).?.kind == .hero) {
                    spawnSpirit(g, e, h, hit_ent);
                }
            } else if (d.f[1] <= 0) {
                d.u[0] = 0;
                killSpiritVisualProj(g, d);
            }
        }
    }

    // Active E Spirit tracking: pull-in glide, ally damage echo, leash break, or Spirit kill -> Vessel.
    if (!d.ent[0].isNone()) {
        const spirit = d.ent[0];
        const host = d.ent[1];
        d.f[2] -= c.dt;

        if (d.f[2] > spirit_dur - 0.16) {
            const pull_u = std.math.clamp((spirit_dur - d.f[2]) / 0.16, 0.0, 1.0);
            const su = pull_u * pull_u * (3.0 - 2.0 * pull_u);
            if (g.w.get(spirit, .pos)) |spos| {
                const cur = d.pt[2].lerp(d.pt[3], su);
                spos.p = cur;
                spos.prev = cur;
            }
        }

        const spirit_hp_now: f32 = if (g.w.get(spirit, .health)) |shp| @max(0.0, shp.hp) else 0;
        const hp_lost = @max(0.0, d.f[3] - spirit_hp_now);
        const extra_lost = @max(0.0, hp_lost - d.f[6]);
        if (extra_lost > 0 and g.aliveUnit(host) != null) {
            const echo = extra_lost * spiritEchoRatio(h, st.*);
            if (echo > 0) g.hit(.{ .src = e, .dst = host, .amount = echo, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .bolt_phys });
        }
        d.f[3] = spirit_hp_now;
        d.f[6] = 0;

        const spirit_dead = g.aliveUnit(spirit) == null or spirit_hp_now <= 0;
        const host_dead = g.aliveUnit(host) == null;
        const leash_broken = !host_dead and c.posOf(g, host).dist(c.posOf(g, spirit)) > spirit_leash;

        if (host_dead) {
            clearSpirit(g, e, h);
        } else if (spirit_dead or leash_broken) {
            clearSpirit(g, e, h);
            triggerVessel(g, e, h, host);
        } else if (d.f[2] <= 0) {
            clearSpirit(g, e, h);
        }
    } else {
        d.f[6] = 0;
    }

    // Vessel debuff: spawns tentacles and slams nearby tentacles on host every 3s.
    if (!d.ent[2].isNone()) {
        const vessel = d.ent[2];
        d.f[4] -= c.dt;
        if (d.f[4] <= 0 or g.aliveUnit(vessel) == null) {
            d.ent[2] = .none;
            d.f[4] = 0;
            g.fields.clearSlot(g, e, 1);
        } else {
            d.f[5] -= c.dt;
            if (d.f[5] <= 0) {
                d.f[5] = 3.0;
                const vp = c.posOf(g, vessel);
                if (!hasTentacleNear(g, e, vp, 450.0)) {
                    const cap = if (d.f[9] > 0) max_ult_tentacles else max_passive_tentacles;
                    const off = c.dirTo(vp, pos).mul(220.0);
                    _ = spawnTentacleAt(g, e, u.team, vp.add(off), cap, d.f[9] > 0);
                }
                commandTentaclesSlam(g, e, h, st.*, vp);
            }
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q: Tentacle Smash
            const dir = c.dirTo(pos, ctx.cursor);
            const angle = dir.angle();
            const dmg = tentacleDamage(h, ctx.stats);
            const hits = c.effect.queryRect(g, e, u.team, pos, angle, tentacle_reach, tentacle_half_width, .{});
            var heal_hits: u8 = 0;
            for (hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .zone_phys });
                const is_hero = if (g.w.get(dst, .unit)) |du| du.kind == .hero else false;
                if (is_hero or (!d.ent[0].isNone() and dst.eql(d.ent[0]))) heal_hits +|= 1;
            }
            for (0..heal_hits) |_| healMissingPct(g, e, 0.05);
            g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = tentacle_reach, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        1 => {
            // W: Harsh Lesson
            d.f[7] = 6.0;
            if (g.w.get(e, .attack)) |at| at.cd = 0;
            if (d.f[9] > 0) h.cd[1] *= 0.5;
        },
        2 => {
            // E: Test of Spirit
            killSpiritVisualProj(g, d);
            d.u[0] = 1;
            d.pt[0] = pos;
            d.pt[1] = c.dirTo(pos, ctx.cursor);
            d.f[1] = spirit_range;
            d.ent[3] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = pos,
                .dir = d.pt[1],
                .speed = spirit_speed,
                .range = spirit_range,
                .width = 50.0,
                .dmg = 0,
                .dtype = .physical,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .vfx_slot = 2,
            });
        },
        3 => {
            // R: Leap of Faith
            const bonus_ad = @max(0.0, ctx.stats.ad - baseAd(h));
            const dmg = 150.0 + 100.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.50 * bonus_ad;
            const hits = c.effect.queryCircle(g, e, u.team, pos, 500.0, .{});
            var tent_spawns: u8 = 0;
            for (hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
                const is_hero = if (g.w.get(dst, .unit)) |du| du.kind == .hero else false;
                if (is_hero or (!d.ent[0].isNone() and dst.eql(d.ent[0]))) tent_spawns +|= 1;
            }
            d.f[9] = 8.0;
            if (tent_spawns > 0) {
                const count = @min(max_ult_tentacles, tent_spawns);
                const base_ang = (if (g.w.get(e, .pos)) |ep| ep.face else @as(f32, 0.0)) + 1.1;
                for (0..count) |i| {
                    const ang = base_ang + @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, @floatFromInt(count)));
                    _ = spawnTentacleAt(g, e, u.team, pos.add(Vec2.fromAngle(ang).mul(220.0)), max_ult_tentacles, true);
                }
            }
            var q = g.w.query(&.{ .summon, .unit, .attack });
            while (q.next()) |r| {
                const s = r.get(.summon);
                if (r.get(.unit).alive and s.owner.eql(e) and s.tag == tentacle_tag) {
                    r.get(.attack).cd = 0;
                }
            }
            const slam_target = if (hits.len == 1) c.posOf(g, hits.slice()[0]) else pos;
            commandTentaclesSlam(g, e, h, ctx.stats, slam_target);
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 500.0, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist <= 450 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        2 => if (dist <= 850 and c.dynConst(h).ent[0].isNone()) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        1 => if (dist <= 340) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        0 => if (dist <= 750) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        else => {},
    }
    return false;
}

fn levelDummy(g: *Game, foe: Entity) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(foe, .health).?.hp = g.w.get(foe, .stats).?.hp;
}

test "illaoi P spawns tentacle near terrain" {
    const g = try c.testDuel(.illaoi);
    defer g.destroy();
    const p = g.player;
    const spot: Vec2 = .{ .x = 5800, .y = 6600 };
    g.teleport(p, g.nav.snap(spot));
    g.tick();
    c.runSim(g, 0.25);
    try std.testing.expect(c.summon.countOwned(g, p, tentacle_tag) >= 1);
}

test "illaoi Q emits windup telegraph_rect, slams forward, deals physical damage, and heals missing hp" {
    const g = try c.testDuel(.illaoi);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.5;
    const hp_before = php.hp;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.15);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_q_telegraph = true;
    }
    try std.testing.expect(saw_q_telegraph);
    try std.testing.expectApproxEqAbs(foe_hp0, g.w.get(foe, .health).?.hp, 1.0);

    c.runSim(g, 0.75);

    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(php.hp > hp_before);
}

test "illaoi W empowers attack range, leaps with arc_h, and commands delayed tentacle slam" {
    const g = try c.testDuel(.illaoi);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    const tent = spawnTentacleAt(g, p, 0, .{ .x = 6500, .y = 6850 }, max_passive_tentacles, false);
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    try std.testing.expect(empoweredAttack(ph));
    try std.testing.expect(extraRange(ph) > 0);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);

    try std.testing.expect(!empoweredAttack(ph));
    const hp_after_w = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp_after_w < foe_hp0 - 100.0);
    try std.testing.expect(g.w.get(tent, .attack).?.cd > 0);

    var saw_tent_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_tent_telegraph = true;
    }
    try std.testing.expect(saw_tent_telegraph);

    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_after_w - 50.0);
}

test "illaoi E pulls spirit with tether field, echoes damage, and creates vessel on spirit death" {
    const g = try c.testDuel(.illaoi);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.15);
    var saw_e_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_e_telegraph = true;
    }
    try std.testing.expect(saw_e_telegraph);

    c.runSim(g, 0.50);
    const spirit = c.dynConst(ph).ent[0];
    try std.testing.expect(!spirit.isNone());
    try std.testing.expect(g.aliveUnit(spirit) != null);
    try std.testing.expect(g.w.get(spirit, .summon).?.mimic_target.eql(foe));

    var saw_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.slot == 2 and f.owner.eql(p)) saw_tether = true;
    }
    try std.testing.expect(saw_tether);

    // Damage the spirit directly and confirm echo damage hits host hero.
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.hit(.{ .src = p, .dst = spirit, .amount = 500, .dtype = .physical, .flags = .{ .ability = true } });
    c.runSim(g, 0.1);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before - 100.0);

    // Kill the spirit and confirm Vessel triggers.
    g.hit(.{ .src = p, .dst = spirit, .amount = 5000, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.4);
    try std.testing.expect(c.dynConst(ph).ent[0].isNone());
    try std.testing.expect(c.dynConst(ph).ent[2].eql(foe));
    try std.testing.expect(c.dynConst(ph).f[4] > 0);
}

test "illaoi R emits telegraph_ring, deals damage, spawns tentacles per hero, and halves W cooldown" {
    const g = try c.testDuel(.illaoi);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    levelDummy(g, foe);
    levelDummy(g, foe2);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.teleport(foe2, .{ .x = 6400, .y = 7200 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    const hp1 = g.w.get(foe, .health).?.hp;
    const hp2 = g.w.get(foe2, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    try std.testing.expect(onIncomingCc(ph, .knockup));
    c.runSim(g, 0.15);
    var saw_r_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring) saw_r_telegraph = true;
    }
    try std.testing.expect(saw_r_telegraph);

    c.runSim(g, 0.55);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp1 - 120.0);
    try std.testing.expect(g.w.get(foe2, .health).?.hp < hp2 - 120.0);
    try std.testing.expect(c.summon.countOwned(g, p, tentacle_tag) >= 2);
    try std.testing.expect(c.dynConst(ph).f[9] > 0);

    // W cooldown is halved during R.
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expect(ph.cd[1] <= 2.1);
}

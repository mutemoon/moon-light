//! Taric (塔里克) — The Shield of Valoran. Melee warden support with Bravado empowered attacks, Starlight's Touch charges, Bastion link, Dazzle stun, and Cosmic Radiance invulnerability.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

// DynState layout:
// u[0]: Bravado empowered attack charges remaining (0..2)
// u[1]: Q charge bank initialized flag
// u[2]: W Bastion active link flag (0/1)
// f[0]: Bravado remaining window duration
// f[1]: R Cosmic Radiance landing delay timer (2.5s)
// f[2]: R Cosmic Radiance active invulnerability timer (2.5s)
// ent[0]: W Bastion linked ally entity
// ent[1]: E Dazzle self telegraph_rect entity
// ent[2]: E Dazzle Bastion ally telegraph_rect entity
// ent[3]: R Cosmic Radiance self telegraph_ring entity
// pt[0]: E Dazzle aim direction from Taric
// pt[1]: E Dazzle aim direction from Bastion ally
// pt[2]: R Cosmic Radiance Bastion ally last tracked pos

const bravado_charges_u: usize = 0;
const q_init_u: usize = 1;
const bastion_active_u: usize = 2;
const bravado_timer_f: usize = 0;
const r_delay_f: usize = 1;
const r_invuln_f: usize = 2;
const bastion_ent: usize = 0;
const e_self_fx_ent: usize = 1;
const e_ally_fx_ent: usize = 2;
const r_self_fx_ent: usize = 3;
const e_dir_pt: usize = 0;
const e_ally_dir_pt: usize = 1;
const r_ally_prev_pt: usize = 2;

const bastion_stat_tag: f32 = 2.0;
const r_invuln_tag: f32 = 3.0;

const bravado_dur: f32 = 4.0;
const q_radius: f32 = 325.0;
const q_recharge: f32 = 15.0;
const q_max_charges: u8 = 5;
const w_link_range: f32 = 1300.0;
const w_shield_dur: f32 = 2.5;
const e_range: f32 = 575.0;
const e_half_width: f32 = 70.0;
const e_channel_dur: f32 = 1.0;
const e_stun_dur: f32 = 1.5;
const r_radius: f32 = 400.0;
const r_delay_dur: f32 = 2.5;
const r_invuln_dur: f32 = 2.5;

pub const def: c.data.HeroDef = .{
    .name = "塔里克",
    .title = "瓦罗兰之盾",
    .role = "辅助 · 坦克",
    .lore = "攀登巨神峰的星灵守护者，以星光庇护友军，借壁垒共鸣战技，并在危急时刻降下宇宙光辉令众人免于陨落。",
    .passive = .{ "炫耀", "施放技能后强化接下来2次普攻，获得100%攻速、附带额外魔法伤害，并减少基础技能冷却时间。" },
    .base = .{ .hp = 645, .mp = 300, .hp_regen = 6.0, .mp_regen = 8.5, .ad = 55, .armor = 47, .mr = 28, .attack_speed = 0.625, .ms = 340, .range = 150 },
    .per = .{ .hp = 99, .mp = 60, .hp_regen = 0.5, .mp_regen = 0.8, .ad = 3.5, .armor = 4.6, .mr = 2.05, .as_pct = 0.02 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_shield, .steelcaps, .sunfire_aegis, .thornmail, .unending_despair, .jaksho, .spirit_visage },
    .abilities = .{
        .{
            .name = "星之触碰",
            .desc = "消耗全部充能（至多5层）治疗自身、周围友军以及壁垒连接友军周围的同伴。",
            .kind = .special,
            .style = .mend,
            .cd = 3,
            .mana = 60,
            .range = q_radius,
            .radius = q_radius,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "壁垒",
            .desc = "被动提升护甲并与一名友军建立壁垒连接共享护甲和技能释放；主动为自身与目标友军提供基于最大生命值的护盾。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 15,
            .mana = 60,
            .range = 800,
            .buff_dur = w_shield_dur,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "炫光",
            .desc = "1秒延迟后从自身与壁垒友军处射出星光，对沿途敌人造成魔法伤害并眩晕1.5秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 16,
            .cd_per = 1,
            .mana = 40,
            .dmg = 90,
            .dmg_per = 40,
            .ap = 0.5,
            .dtype = .magic,
            .range = e_range,
            .radius = e_half_width,
            .windup = 0,
            .recover = 0.1,
            .cc = .stun,
            .cc_dur = e_stun_dur,
        },
        .{
            .name = "宇宙光辉",
            .desc = "2.5秒延迟后召唤星辉降临自身与壁垒友军周围，使自己与附近友军在2.5秒内免疫伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 180,
            .cd_per = 30,
            .mana = 100,
            .range = r_radius,
            .radius = r_radius,
            .windup = 0,
            .recover = 0.1,
        },
    },
};

fn bonusArmor(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base_armor = def.base.armor + def.per.armor * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.armor - base_armor);
}

fn activeBastionAlly(g: *Game, e: Entity, h: *const c.comp.Hero) Entity {
    const ally = c.dynConst(h).ent[bastion_ent];
    if (ally.isNone() or ally.eql(e) or g.aliveUnit(ally) == null) return .none;
    if (c.posOf(g, e).dist(c.posOf(g, ally)) > w_link_range) return .none;
    return ally;
}

fn findBastionTarget(g: *Game, e: Entity, cursor: Vec2) Entity {
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const max_r = def.abilities[1].range;
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(e)) continue;
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or c.kits.realmIsolated(g, e, r.e)) continue;
        if (r.get(.pos).p.dist(my_pos) - u.radius > max_r) continue;
        const score = r.get(.pos).p.dist(cursor);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn refreshBastionBuff(g: *Game, src: Entity, ally: Entity, bonus_armor: f32) void {
    const ab = g.w.get(ally, .buffs) orelse return;
    for (&ab.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - bastion_stat_tag) < 0.02) {
            x.stats = .{ .armor = bonus_armor };
            x.time = 0.25;
            x.dur = 0.25;
            return;
        }
    }
    ab.add(.{ .kind = .stats, .value = bastion_stat_tag, .time = 0.25, .dur = 0.25, .stats = .{ .armor = bonus_armor }, .src = src });
}

fn clearBastionBuff(g: *Game, src: Entity, ally: Entity) void {
    if (ally.isNone()) return;
    const ab = g.w.get(ally, .buffs) orelse return;
    var changed = false;
    for (&ab.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - bastion_stat_tag) < 0.02) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) ab.settle();
}

fn applySourcedShield(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .dur = dur, .src = src });
    if (g.w.get(dst, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn applyMarkerBuff(g: *Game, src: Entity, dst: Entity, tag_val: f32, dur: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - tag_val) < 0.02) {
            x.time = dur;
            x.dur = dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = tag_val, .time = dur, .dur = dur, .src = src });
}

fn pulseBastionTether(g: *Game, e: Entity, ally: Entity, dur: f32) void {
    if (ally.isNone() or g.aliveUnit(ally) == null) return;
    for (&g.fields.list) |*f| {
        if (f.kind == .tether and f.owner.eql(e) and f.slot == 1) {
            if (f.target.eql(ally) and f.left >= dur) return;
        }
    }
    g.fields.clearSlot(g, e, 1);
    if (g.fields.spawnTether(e, ally, c.teamOf(g, e), c.posOf(g, e), w_link_range, dur, 0, .magic)) |idx| {
        const f = &g.fields.list[idx];
        f.slot = 1;
        f.resolve_pull = false;
        f.anchor_ent = e;
    }
}

fn spawnTrackFx(g: *Game, p: Vec2, f: c.comp.Fx) Entity {
    return g.w.spawnWith(.{ .pos = c.comp.Position{ .p = p, .prev = p }, .fx = f });
}

fn killFxEnt(g: *Game, ent: *Entity) void {
    if (!ent.isNone()) {
        if (g.w.get(ent.*, .fx) != null) g.w.kill(ent.*);
        ent.* = .none;
    }
}

fn syncRectFx(g: *Game, ent: *Entity, p: Vec2, dir: Vec2, range: f32) void {
    if (ent.isNone()) return;
    const fx = g.w.get(ent.*, .fx) orelse {
        ent.* = .none;
        return;
    };
    if (g.w.get(ent.*, .pos)) |ps| {
        ps.prev = ps.p;
        ps.p = p;
    }
    fx.to = p.add(dir.mul(range));
}

fn syncRingFx(g: *Game, ent: *Entity, p: Vec2) void {
    if (ent.isNone()) return;
    if (g.w.get(ent.*, .fx) == null) {
        ent.* = .none;
        return;
    }
    if (g.w.get(ent.*, .pos)) |ps| {
        ps.prev = ps.p;
        ps.p = p;
    }
}

fn spawnESegmentField(g: *Game, e: Entity, team: u8, origin: Vec2, dir: Vec2, tag: u8) void {
    if (g.fields.spawnGroundZone(e, team, origin, e_range, e_channel_dur, 0, 0, .magic)) |idx| {
        const f = &g.fields.list[idx];
        f.shape = .segment;
        f.slot = 2;
        f.tag = tag;
        f.half_width = e_half_width;
        f.p2 = origin.add(dir.mul(e_range));
    }
}

fn syncESegmentFields(g: *Game, e: Entity, my_pos: Vec2, self_dir: Vec2, ally: Entity, ally_dir: Vec2) void {
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.shape != .segment or !f.owner.eql(e) or f.slot != 2) continue;
        if (f.tag == 0) {
            f.p = my_pos;
            f.p2 = my_pos.add(self_dir.mul(e_range));
        } else if (!ally.isNone()) {
            const ap = c.posOf(g, ally);
            f.p = ap;
            f.p2 = ap.add(ally_dir.mul(e_range));
        } else {
            f.* = .{};
        }
    }
}

fn spawnRDelayField(g: *Game, e: Entity, team: u8, p: Vec2, target: Entity) void {
    if (g.fields.spawnGroundZone(e, team, p, r_radius, r_delay_dur, 0, 0, .magic)) |idx| {
        const f = &g.fields.list[idx];
        f.slot = 3;
        f.charge_dur = r_delay_dur;
        if (target.eql(e)) {
            f.follow_owner = true;
        } else {
            f.follow_target = true;
            f.target = target;
        }
    }
}

fn grantBravado(h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[bravado_charges_u] = 2;
    d.f[bravado_timer_f] = bravado_dur;
}

fn appendUnique(list: *[32]Entity, len: *u8, ent: Entity) void {
    for (list[0..len.*]) |x| if (x.eql(ent)) return;
    if (len.* < list.len) {
        list[len.*] = ent;
        len.* += 1;
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (h.rank[1] > 0) {
        const armor_pct = 0.06 + 0.01 * @as(f32, @floatFromInt(h.rank[1] -| 1));
        s.armor += s.armor * armor_pct;
    }
    if (d.u[bravado_charges_u] > 0 and d.f[bravado_timer_f] > 0) {
        s.as_pct += 1.0;
    }
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[bravado_charges_u] > 0 and d.f[bravado_timer_f] > 0;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    _ = slot;
    grantBravado(h);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dynConst(h);
    if (d.u[bravado_charges_u] == 0 or d.f[bravado_timer_f] <= 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const dmg = c.effect.levelLerp(h.level, 25.0, 101.0) + 0.15 * bonusArmor(h, st.*);
    return .{
        .magic_bonus = dmg,
        .hit_style = .whet,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[bravado_charges_u] == 0 or d.f[bravado_timer_f] <= 0) return;
    d.u[bravado_charges_u] -= 1;
    if (d.u[bravado_charges_u] == 0) d.f[bravado_timer_f] = 0;

    const refund = c.effect.levelLerp(h.level, 1.0, 2.0);
    for (0..3) |i| {
        h.cd[i] = @max(0.0, h.cd[i] - refund);
    }
    if (h.rank[0] > 0 and h.spell.charges[0].max > 1 and h.spell.charges[0].charges < h.spell.charges[0].max) {
        const ch = &h.spell.charges[0];
        if (ch.timer <= 0) ch.timer = ch.recharge;
        ch.timer -= refund;
        while (ch.timer <= 0 and ch.charges < ch.max) {
            ch.charges += 1;
            ch.timer = if (ch.charges < ch.max) ch.timer + ch.recharge else 0;
        }
    }
}

pub fn blocksDamage(h: *const c.comp.Hero, src: Entity) bool {
    _ = src;
    return c.dynConst(h).f[r_invuln_f] > 0;
}

pub fn damageMult(h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    _ = dtype;
    return if (c.dynConst(h).f[r_invuln_f] > 0) 0.0 else 1.0;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q - Starlight's Touch: consume 1 (via abilities.cast) + all remaining charges.
            const remaining = h.spell.charges[0].charges;
            const used = @min(q_max_charges, @as(u8, 1) + remaining);
            h.spell.charges[0].charges = 0;
            if (h.spell.charges[0].max > 1 and h.spell.charges[0].timer <= 0) {
                h.spell.charges[0].timer = h.spell.charges[0].recharge;
            }

            const my_max_hp = if (g.w.get(e, .health)) |hp| hp.max else ctx.stats.hp;
            const per_charge = 25.0 + 0.15 * ctx.stats.ap + 0.01 * my_max_hp;
            const heal_amt = per_charge * @as(f32, @floatFromInt(used));

            const ally = activeBastionAlly(g, e, h);
            var targets: [32]Entity = @splat(.none);
            var n: u8 = 0;
            appendUnique(&targets, &n, e);

            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (!u.alive or u.team != my_team or u.kind.structure()) continue;
                if (c.kits.realmIsolated(g, e, r.e)) continue;
                const rp = r.get(.pos).p;
                const near_self = rp.dist(my_pos) - u.radius <= q_radius;
                const near_ally = !ally.isNone() and rp.dist(c.posOf(g, ally)) - u.radius <= q_radius;
                if (near_self or near_ally) appendUnique(&targets, &n, r.e);
            }

            for (targets[0..n]) |dst| {
                _ = c.effect.healUnit(g, e, dst, heal_amt);
            }
            g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = q_radius, .a = a, .src = e } });
            if (!ally.isNone()) {
                g.emit(.{ .area = .{ .p = c.posOf(g, ally), .dir = 0, .radius = q_radius, .a = a, .src = e } });
                pulseBastionTether(g, e, ally, 0.45);
            }
        },
        1 => {
            // W - Bastion: link ally (or self), shield self and linked ally.
            const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const shield_pct = 0.07 + 0.01 * r_idx;
            const my_max_hp = if (g.w.get(e, .health)) |hp| hp.max else ctx.stats.hp;
            applySourcedShield(g, e, e, my_max_hp * shield_pct, w_shield_dur);

            const target = findBastionTarget(g, e, ctx.cursor);
            const d = c.dyn(h);
            const prev_ally = d.ent[bastion_ent];
            if (!target.isNone()) {
                if (!prev_ally.isNone() and !prev_ally.eql(target)) {
                    clearBastionBuff(g, e, prev_ally);
                }
                d.ent[bastion_ent] = target;
                d.u[bastion_active_u] = 1;
                const thp = g.w.get(target, .health);
                const tmax = if (thp) |hp| hp.max else 0;
                if (tmax > 0) applySourcedShield(g, e, target, tmax * shield_pct, w_shield_dur);
                if (h.rank[1] > 0) {
                    const armor_pct = 0.06 + 0.01 * r_idx;
                    refreshBastionBuff(g, e, target, ctx.stats.armor * armor_pct);
                }
                pulseBastionTether(g, e, target, 0.85);
                g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = 0, .radius = 120.0, .a = a, .src = e } });
            }
            g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = 120.0, .a = a, .src = e } });
        },
        2 => {
            // E - Dazzle: 1.0s movable windup, then stun beam from self and Bastion ally.
            const d = c.dyn(h);
            killFxEnt(g, &d.ent[e_self_fx_ent]);
            killFxEnt(g, &d.ent[e_ally_fx_ent]);
            g.fields.clearSlot(g, e, 2);
            d.pt[e_dir_pt] = c.dirTo(my_pos, ctx.cursor);
            const ally = activeBastionAlly(g, e, h);
            if (!ally.isNone()) {
                d.pt[e_ally_dir_pt] = c.dirTo(c.posOf(g, ally), ctx.cursor);
            }
            c.startChannel(h, 2, e_channel_dur, ctx.cursor, .none, true);
            spawnESegmentField(g, e, my_team, my_pos, d.pt[e_dir_pt], 0);
            d.ent[e_self_fx_ent] = spawnTrackFx(g, my_pos, .{
                .kind = .telegraph_rect,
                .dur = e_channel_dur,
                .radius = e_range,
                .width = e_half_width,
                .dir = d.pt[e_dir_pt].angle(),
                .to = my_pos.add(d.pt[e_dir_pt].mul(e_range)),
                .team = my_team,
                .color = style.vfx_pal.ice,
            });
            if (!ally.isNone()) {
                const ap = c.posOf(g, ally);
                spawnESegmentField(g, e, my_team, ap, d.pt[e_ally_dir_pt], 1);
                d.ent[e_ally_fx_ent] = spawnTrackFx(g, ap, .{
                    .kind = .telegraph_rect,
                    .dur = e_channel_dur,
                    .radius = e_range,
                    .width = e_half_width,
                    .dir = d.pt[e_ally_dir_pt].angle(),
                    .to = ap.add(d.pt[e_ally_dir_pt].mul(e_range)),
                    .team = my_team,
                    .color = style.vfx_pal.ice,
                });
                pulseBastionTether(g, e, ally, 0.45);
            }
        },
        3 => {
            // R - Cosmic Radiance: 2.5s delay then 2.5s invulnerability around self and Bastion ally.
            const d = c.dyn(h);
            killFxEnt(g, &d.ent[r_self_fx_ent]);
            g.fields.clearSlot(g, e, 3);
            d.f[r_delay_f] = r_delay_dur;

            spawnRDelayField(g, e, my_team, my_pos, e);
            d.ent[r_self_fx_ent] = spawnTrackFx(g, my_pos, .{
                .kind = .telegraph_ring,
                .dur = r_delay_dur,
                .radius = r_radius,
                .team = my_team,
                .color = style.gold,
            });

            const ally = activeBastionAlly(g, e, h);
            if (!ally.isNone()) {
                const ap = c.posOf(g, ally);
                d.pt[r_ally_prev_pt] = ap;
                spawnRDelayField(g, e, my_team, ap, ally);
                g.fx(ap, .{
                    .kind = .telegraph_ring,
                    .dur = r_delay_dur,
                    .radius = r_radius,
                    .team = my_team,
                    .color = style.gold,
                });
                pulseBastionTether(g, e, ally, 0.45);
            }
        },
        else => {},
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot != 2) return;
    const st = g.w.get(e, .stats) orelse return;
    const a = &def.abilities[2];
    const rank = @max(@as(u8, 1), h.rank[2]);
    const dmg = a.damage(rank, st.*) + 0.5 * bonusArmor(h, st.*);
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const d = c.dyn(h);

    killFxEnt(g, &d.ent[e_self_fx_ent]);
    killFxEnt(g, &d.ent[e_ally_fx_ent]);
    g.fields.clearSlot(g, e, 2);

    var hits: [32]Entity = @splat(.none);
    var n: u8 = 0;

    const dir_self = d.pt[e_dir_pt];
    const self_list = c.effect.queryRect(g, e, my_team, my_pos, dir_self.angle(), e_range, e_half_width, .{});
    for (self_list.slice()) |dst| appendUnique(&hits, &n, dst);
    g.emit(.{ .area = .{ .p = my_pos, .dir = dir_self.angle(), .radius = e_range, .a = a, .src = e } });

    const ally = activeBastionAlly(g, e, h);
    if (!ally.isNone()) {
        const ap = c.posOf(g, ally);
        const dir_ally = d.pt[e_ally_dir_pt];
        const ally_list = c.effect.queryRect(g, e, my_team, ap, dir_ally.angle(), e_range, e_half_width, .{});
        for (ally_list.slice()) |dst| appendUnique(&hits, &n, dst);
        g.emit(.{ .area = .{ .p = ap, .dir = dir_ally.angle(), .radius = e_range, .a = a, .src = e } });
        pulseBastionTether(g, e, ally, 0.45);
    }

    for (hits[0..n]) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.effect.applyCc(g, e, dst, .stun, e_stun_dur, 0);
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    // Maintain Q Starlight's Touch multi-charge bank up to rank (max 5).
    if (h.rank[0] > 0) {
        const cap: u8 = @min(q_max_charges, h.rank[0]);
        if (d.u[q_init_u] == 0) {
            d.u[q_init_u] = 1;
            c.spellbook.initCharges(h, 0, cap, q_recharge, cap);
        } else if (h.spell.charges[0].max != cap) {
            h.spell.charges[0].max = cap;
            if (h.spell.charges[0].charges < cap and h.spell.charges[0].timer <= 0) {
                h.spell.charges[0].timer = h.spell.charges[0].recharge;
            }
        }
    }

    // Bravado decay timer.
    if (d.f[bravado_timer_f] > 0) {
        d.f[bravado_timer_f] -= c.dt;
        if (d.f[bravado_timer_f] <= 0) {
            d.f[bravado_timer_f] = 0;
            d.u[bravado_charges_u] = 0;
        }
    }

    // Bastion link distance/life check and armor sharing.
    const ally = activeBastionAlly(g, e, h);
    if (ally.isNone()) {
        clearBastionBuff(g, e, d.ent[bastion_ent]);
        d.ent[bastion_ent] = .none;
        d.u[bastion_active_u] = 0;
        g.fields.clearSlot(g, e, 1);
    } else {
        d.u[bastion_active_u] = 1;
        if (h.rank[1] > 0) {
            if (g.w.get(e, .stats)) |st| {
                const armor_pct = 0.06 + 0.01 * @as(f32, @floatFromInt(h.rank[1] -| 1));
                refreshBastionBuff(g, e, ally, st.armor * armor_pct);
            }
        }
    }

    // Track E telegraph_rect positions during movable channel, or clean up if interrupted.
    if (d.channel.active and d.channel.slot == 2) {
        syncRectFx(g, &d.ent[e_self_fx_ent], my_pos, d.pt[e_dir_pt], e_range);
        if (!ally.isNone()) {
            syncRectFx(g, &d.ent[e_ally_fx_ent], c.posOf(g, ally), d.pt[e_ally_dir_pt], e_range);
        } else {
            killFxEnt(g, &d.ent[e_ally_fx_ent]);
        }
        syncESegmentFields(g, e, my_pos, d.pt[e_dir_pt], ally, d.pt[e_ally_dir_pt]);
    } else {
        if (!d.ent[e_self_fx_ent].isNone() or !d.ent[e_ally_fx_ent].isNone()) {
            g.fields.clearSlot(g, e, 2);
        }
        killFxEnt(g, &d.ent[e_self_fx_ent]);
        killFxEnt(g, &d.ent[e_ally_fx_ent]);
    }

    // Cosmic Radiance delay -> track telegraph_ring -> 2.5s invulnerability aura.
    if (d.f[r_delay_f] > 0) {
        syncRingFx(g, &d.ent[r_self_fx_ent], my_pos);
        if (!ally.isNone()) {
            const ap = c.posOf(g, ally);
            var fq = g.w.query(&.{ .fx, .pos });
            while (fq.next()) |fr| {
                if (fr.e.eql(d.ent[r_self_fx_ent])) continue;
                const fx = fr.get(.fx);
                if (fx.kind == .telegraph_ring and fx.team == my_team and fx.radius == r_radius) {
                    const ps = fr.get(.pos);
                    if (ps.p.dist(d.pt[r_ally_prev_pt]) < 40.0) {
                        ps.prev = ps.p;
                        ps.p = ap;
                        d.pt[r_ally_prev_pt] = ap;
                        break;
                    }
                }
            }
        }

        d.f[r_delay_f] -= c.dt;
        if (d.f[r_delay_f] <= 0) {
            d.f[r_delay_f] = 0;
            d.f[r_invuln_f] = r_invuln_dur;
            killFxEnt(g, &d.ent[r_self_fx_ent]);
            g.fields.clearSlot(g, e, 3);

            applyMarkerBuff(g, e, e, r_invuln_tag, r_invuln_dur);
            g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e, .variant = 0 } });
            if (!ally.isNone()) {
                g.emit(.{ .area = .{ .p = c.posOf(g, ally), .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e, .variant = 0 } });
            }

            var q = g.w.query(&.{ .hero, .unit, .pos, .health });
            while (q.next()) |r| {
                if (r.e.eql(e)) continue;
                const u = r.get(.unit);
                if (!u.alive or u.team != my_team or c.kits.realmIsolated(g, e, r.e)) continue;
                const rp = r.get(.pos).p;
                const near_self = rp.dist(my_pos) - u.radius <= r_radius;
                const near_ally = !ally.isNone() and rp.dist(c.posOf(g, ally)) - u.radius <= r_radius;
                if (near_self or near_ally) {
                    c.effect.shieldUnit(g, r.e, 50000.0, r_invuln_dur);
                    applyMarkerBuff(g, e, r.e, r_invuln_tag, r_invuln_dur);
                    if (!r.e.eql(ally)) {
                        g.emit(.{ .area = .{ .p = rp, .dir = 0, .radius = 140.0, .a = &def.abilities[3], .src = e, .variant = 1 } });
                    }
                }
            }
        }
    }

    if (d.f[r_invuln_f] > 0) {
        d.f[r_invuln_f] = @max(0.0, d.f[r_invuln_f] - c.dt);
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    killFxEnt(g, &d.ent[e_self_fx_ent]);
    killFxEnt(g, &d.ent[e_ally_fx_ent]);
    g.fields.clearSlot(g, e, 2);
    killFxEnt(g, &d.ent[r_self_fx_ent]);
    clearBastionBuff(g, e, d.ent[bastion_ent]);
    d.ent[bastion_ent] = .none;
    d.u[bastion_active_u] = 0;
    d.f[r_delay_f] = 0;
    d.f[r_invuln_f] = 0;
    g.fields.clearSlot(g, e, 1);
    g.fields.clearSlot(g, e, 2);
    g.fields.clearSlot(g, e, 3);
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (my_hp.hp < my_hp.max * 0.8 and h.spell.charges[0].charges >= 1) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
            return true;
        },
        1 => if (dist <= 650 and my_hp.hp < my_hp.max * 0.85) {
            const ally = c.nearestAlly(g, e, c.teamOf(g, e), p, a.range, false);
            const at = if (!ally.isNone()) c.posOf(g, ally) else p;
            g.command(e, .{ .cast = .{ .slot = 1, .at = at } });
            return true;
        },
        2 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        3 => if (dist <= 500 and my_hp.hp < my_hp.max * 0.5) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "taric bravado passive, Q charge heal, and W bastion tether/shield" {
    const g = try c.testDuel(.taric);
    defer g.destroy();

    const p = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(ally, .hero).?.level < 18) g.giveXp(ally, 1000);
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(ally, .{ .x = 6550, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();

    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    // Damage Taric and ally to test Q multi-charge heal & W Bastion echo.
    const php = g.w.get(p, .health).?;
    const ahp = g.w.get(ally, .health).?;
    php.hp = php.max * 0.4;
    ahp.hp = ahp.max * 0.4;

    // Cast W on ally -> grants sourced shield, Bastion link, tether on slot 1, and 2 Bravado stacks.
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, ally) } });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(p, .health).?.shield > 100.0);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 50.0);
    try std.testing.expect(empoweredAttack(ph));
    var has_w_tether = false;
    for (&g.fields.list) |*f| {
        if (f.kind == .tether and f.owner.eql(p) and f.slot == 1 and !f.resolve_pull) has_w_tether = true;
    }
    try std.testing.expect(has_w_tether);
    var has_w_area = false;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (ar.src.eql(p) and std.mem.eql(u8, ar.a.name, def.abilities[1].name)) {
            has_w_area = true;
        },
        else => {},
    };
    try std.testing.expect(has_w_area);

    // Basic attack consumes Bravado stack and reduces W cooldown.
    const w_cd_before = ph.cd[1];
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.0);
    g.command(p, .{ .stop = {} });
    try std.testing.expect(ph.cd[1] < w_cd_before - 1.5);

    // Cast Q with 5 charges -> heals both Taric and ally > 150 HP and emits .area events.
    ph.mp = g.w.get(p, .stats).?.mp;
    const hp_before_q = g.w.get(p, .health).?.hp;
    const ally_hp_before_q = g.w.get(ally, .health).?.hp;
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, p) } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(p, .health).?.hp > hp_before_q + 150.0);
    try std.testing.expect(g.w.get(ally, .health).?.hp > ally_hp_before_q + 150.0);
    try std.testing.expectEqual(@as(u8, 0), ph.spell.charges[0].charges);
    var q_area_count: usize = 0;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (ar.src.eql(p) and std.mem.eql(u8, ar.a.name, def.abilities[0].name)) {
            q_area_count += 1;
        },
        else => {},
    };
    try std.testing.expectEqual(@as(usize, 2), q_area_count);
}

test "taric E dazzle telegraph_rect stun and R cosmic radiance invulnerability" {
    const g = try c.testDuel(.taric);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    // Cast E Dazzle toward foe -> immediate telegraph_rect -> 1.0s channel -> area + stun, no flat beam.
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.3);
    var saw_e_rect = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_rect and fx.width == e_half_width and fx.radius == e_range) saw_e_rect = true;
    }
    try std.testing.expect(saw_e_rect);
    var saw_e_field = false;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.shape == .segment and f.owner.eql(p) and f.slot == 2) saw_e_field = true;
    }
    try std.testing.expect(saw_e_field);

    c.runSim(g, 0.85);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    var saw_old_beam = false;
    var fq_after_e = g.w.query(&.{.fx});
    while (fq_after_e.next()) |fr| {
        if (fr.get(.fx).kind == .beam) saw_old_beam = true;
    }
    try std.testing.expect(!saw_old_beam);
    var saw_e_area = false;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (ar.src.eql(p) and std.mem.eql(u8, ar.a.name, def.abilities[2].name)) {
            saw_e_area = true;
        },
        else => {},
    };
    try std.testing.expect(saw_e_area);

    // Cast R Cosmic Radiance -> telegraph_ring & slot 3 field -> 2.5s delay -> blocksDamage & area.
    ph.mp = g.w.get(p, .stats).?.mp;
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.5);
    var saw_r_ring = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_ring and fx.radius == r_radius) saw_r_ring = true;
    }
    try std.testing.expect(saw_r_ring);
    var saw_r_field = false;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 3) saw_r_field = true;
    }
    try std.testing.expect(saw_r_field);

    c.runSim(g, 1.8);
    try std.testing.expect(!blocksDamage(ph, foe));
    c.runSim(g, 0.4);
    try std.testing.expect(blocksDamage(ph, foe));
    var saw_r_area = false;
    for (g.events.items) |ev| switch (ev) {
        .area => |ar| if (ar.src.eql(p) and std.mem.eql(u8, ar.a.name, def.abilities[3].name)) {
            saw_r_area = true;
        },
        else => {},
    };
    try std.testing.expect(saw_r_area);

    // Hits while invulnerable do not reduce Taric HP.
    const hp_invuln = g.w.get(p, .health).?.hp;
    g.hit(.{ .src = foe, .dst = p, .amount = 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);
    try std.testing.expect(g.w.get(p, .health).?.hp >= hp_invuln);
}

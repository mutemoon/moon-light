const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 325.0), .w_link = @as(f32, 1300.0), .w_dur = @as(f32, 2.5), .e_r = @as(f32, 575.0), .e_hw = @as(f32, 70.0), .e_dur = @as(f32, 1.0), .e_stun = @as(f32, 1.5), .r_r = @as(f32, 400.0), .r_dur = @as(f32, 2.5), .w_tag = @as(f32, 2.0), .r_tag = @as(f32, 3.0) };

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
        .{ .name = "星之触碰", .desc = "消耗全部充能（至多5层）治疗自身、周围友军以及壁垒连接友军周围的同伴。", .kind = .special, .style = .mend, .cd = 3, .mana = 60, .range = K.q_r, .radius = K.q_r, .windup = 0.25, .recover = 0.1 },
        .{ .name = "壁垒", .desc = "被动提升护甲并与一名友军建立壁垒连接共享护甲和技能释放；主动为自身与目标友军提供基于最大生命值的护盾。", .kind = .special, .style = .buff_shield, .cd = 15, .mana = 60, .range = 800, .buff_dur = K.w_dur, .windup = 0.2, .recover = 0.1 },
        .{ .name = "炫光", .desc = "1秒延迟后从自身与壁垒友军处射出星光，对沿途敌人造成魔法伤害并眩晕1.5秒。", .kind = .special, .style = .ult_control, .cd = 16, .cd_per = 1, .mana = 40, .dmg = 90, .dmg_per = 40, .ap = 0.5, .dtype = .magic, .range = K.e_r, .radius = K.e_hw, .windup = 0, .recover = 0.1, .cc = .stun, .cc_dur = K.e_stun },
        .{ .name = "宇宙光辉", .desc = "2.5秒延迟后召唤星辉降临自身与壁垒友军周围，使自己与附近友军在2.5秒内免疫伤害。", .kind = .special, .style = .ult_burst, .cd = 180, .cd_per = 30, .mana = 100, .range = K.r_r, .radius = K.r_r, .windup = 0, .recover = 0.1 },
    },
};

fn bonusArmor(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.armor - (def.base.armor + def.per.armor * @as(f32, @floatFromInt(h.level -| 1))));
}
fn activeBastionAlly(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) c.Entity {
    const ally = c.dynConst(h).ent[0];
    return if (ally.isNone() or ally.eql(e) or g.aliveUnit(ally) == null or c.posOf(g, e).dist(c.posOf(g, ally)) > K.w_link) .none else ally;
}
fn setTaggedBuff(g: *c.Game, src: c.Entity, dst: c.Entity, tag_val: f32, dur: f32, st_val: ?c.data.Stats) void {
    if (dst.isNone()) return;
    const b = c.buf(g, dst) orelse return;
    var changed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and @abs(x.value - tag_val) < 0.02) {
        if (st_val) |sv| {
            x.stats = sv;
            x.time = dur;
            x.dur = dur;
            return;
        }
        x.* = .{};
        changed = true;
    };
    if (st_val) |sv| b.add(.{ .kind = .stats, .value = tag_val, .time = dur, .dur = dur, .stats = sv, .src = src }) else if (changed) b.settle();
}
fn applySourcedShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32) void {
    if (amount <= 0 or g.aliveUnit(dst) == null) return;
    const b = c.buf(g, dst) orelse return;
    b.add(.{ .kind = .shield, .value = amount * (if (c.hero(g, dst)) |dh| c.items.shieldAmp(dh) else 1.0), .time = K.w_dur, .dur = K.w_dur, .src = src });
    if (c.hp(g, dst)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| total += if (x.kind == .shield and x.value > 0 and x.time > 0) x.value else 0;
        hp.shield = total;
    }
}
fn pulseBastionTether(g: *c.Game, e: c.Entity, ally: c.Entity, dur: f32) void {
    if (ally.isNone() or g.aliveUnit(ally) == null) return;
    for (&g.fields.list) |*f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 1 and f.target.eql(ally) and f.left >= dur) return;
    g.fields.clearSlot(g, e, 1);
    if (g.fields.allocSlot()) |fi| g.fields.list[fi] = .{ .kind = .tether, .owner = e, .target = ally, .team = c.teamOf(g, e), .p = c.posOf(g, e), .radius = K.w_link, .left = dur, .dur = dur, .slot = 1, .resolve_pull = false, .anchor_ent = e };
}
fn killFxEnt(g: *c.Game, ent: *c.Entity) void {
    if (!ent.isNone()) {
        if (g.w.get(ent.*, .fx) != null) g.w.kill(ent.*);
        ent.* = .none;
    }
}
fn clearESegments(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    killFxEnt(g, &d.ent[1]);
    killFxEnt(g, &d.ent[2]);
    g.fields.clearSlot(g, e, 2);
}
fn syncTrackPos(g: *c.Game, ent: *c.Entity, p: c.Vec2) ?*c.comp.Fx {
    if (!ent.isNone()) if (g.w.get(ent.*, .fx)) |fx| {
        if (c.pos(g, ent.*)) |ps| {
            ps.prev = ps.p;
            ps.p = p;
        }
        return fx;
    };
    ent.* = .none;
    return null;
}
fn startESegment(g: *c.Game, e: c.Entity, team: u8, origin: c.Vec2, dir: c.Vec2, tag: u8, out_fx: *c.Entity) void {
    if (g.fields.allocSlot()) |fi| g.fields.list[fi] = .{ .kind = .ground_zone, .shape = .segment, .owner = e, .team = team, .p = origin, .p2 = origin.add(dir.mul(K.e_r)), .radius = K.e_r, .half_width = K.e_hw, .left = K.e_dur, .dur = K.e_dur, .slot = 2, .tag = tag };
    out_fx.* = g.w.spawnWith(.{ .pos = c.comp.Position{ .p = origin, .prev = origin }, .fx = c.comp.Fx{ .kind = .telegraph_rect, .dur = K.e_dur, .radius = K.e_r, .width = K.e_hw, .dir = dir.angle(), .to = origin.add(dir.mul(K.e_r)), .team = team, .color = c.style.vfx_pal.ice } });
}
fn spawnRBeacon(g: *c.Game, e: c.Entity, team: u8, p: c.Vec2, target: c.Entity) c.Entity {
    if (g.fields.allocSlot()) |fi| g.fields.list[fi] = .{ .kind = .ground_zone, .owner = e, .target = if (target.eql(e)) .none else target, .team = team, .p = p, .radius = K.r_r, .left = K.r_dur, .dur = K.r_dur, .follow_owner = target.eql(e), .follow_target = !target.eql(e), .slot = 3, .charge_dur = K.r_dur };
    return g.w.spawnWith(.{ .pos = c.comp.Position{ .p = p, .prev = p }, .fx = c.comp.Fx{ .kind = .telegraph_ring, .dur = K.r_dur, .radius = K.r_r, .team = team, .color = c.style.gold } });
}
fn appendUnique(list: *[32]c.Entity, len: *u8, ent: c.Entity) void {
    for (list[0..len.*]) |x| if (x.eql(ent)) return;
    if (len.* < list.len) {
        list[len.*] = ent;
        len.* += 1;
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[1] > 0) s.armor += s.armor * c.manaLinear(h.rank[1], 0.06, 0.01);
    if (empoweredAttack(h)) s.as_pct += 1.0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[0] > 0 and c.dynConst(h).f[0] > 0;
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    c.dyn(h).u[0] = 2;
    c.dyn(h).f[0] = 4.0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (!empoweredAttack(h)) return .{};
    const st = c.st(g, e) orelse return .{};
    return .{ .magic_bonus = c.effect.levelLerp(h.level, 25.0, 101.0) + 0.15 * bonusArmor(h, st.*), .hit_style = .whet };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.u[0] == 0 or d.f[0] <= 0) return;
    d.u[0] -= 1;
    if (d.u[0] == 0) d.f[0] = 0;
    const refund = c.effect.levelLerp(h.level, 1.0, 2.0);
    for (0..3) |i| c.tickDown(&h.cd[i], refund);
    const ch = &h.spell.charges[0];
    if (h.rank[0] > 0 and ch.max > 1 and ch.charges < ch.max) {
        if (ch.timer <= 0) ch.timer = ch.recharge;
        ch.timer -= refund;
        while (ch.timer <= 0 and ch.charges < ch.max) {
            ch.charges += 1;
            ch.timer = if (ch.charges < ch.max) ch.timer + ch.recharge else 0;
        }
    }
}
pub fn blocksDamage(h: *const c.comp.Hero, _: c.Entity) bool {
    return c.dynConst(h).f[2] > 0;
}
pub fn damageMult(h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    return if (c.dynConst(h).f[2] > 0) 0.0 else 1.0;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);
    const d = c.dyn(ctx.h);
    const ally = activeBastionAlly(ctx.g, ctx.e, ctx.h);
    switch (ctx.slot) {
        0 => {
            const heal_amt = (25.0 + 0.15 * ctx.stats.ap + 0.01 * (if (c.hp(ctx.g, ctx.e)) |hp| hp.max else ctx.stats.hp)) * @as(f32, @floatFromInt(@min(@as(u8, 5), @as(u8, 1) + ctx.h.spell.charges[0].charges)));
            ctx.h.spell.charges[0].charges = 0;
            if (ctx.h.spell.charges[0].max > 1 and ctx.h.spell.charges[0].timer <= 0) ctx.h.spell.charges[0].timer = ctx.h.spell.charges[0].recharge;
            var targets: [32]c.Entity = @splat(.none);
            var n: u8 = 0;
            appendUnique(&targets, &n, ctx.e);
            var q = ctx.g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                const rp = r.get(.pos).p;
                if (u.alive and u.team == my_team and !u.kind.structure() and !c.kits.realmIsolated(ctx.g, ctx.e, r.e) and (rp.dist(my_pos) - u.radius <= K.q_r or (!ally.isNone() and rp.dist(c.posOf(ctx.g, ally)) - u.radius <= K.q_r))) appendUnique(&targets, &n, r.e);
            }
            for (targets[0..n]) |dst| _ = c.healUnit(ctx.g, ctx.e, dst, heal_amt);
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = K.q_r, .a = ctx.spell.def, .src = ctx.e } });
            if (!ally.isNone()) {
                ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, ally), .dir = 0, .radius = K.q_r, .a = ctx.spell.def, .src = ctx.e } });
                pulseBastionTether(ctx.g, ctx.e, ally, 0.45);
            }
        },
        1 => {
            const shield_pct = c.manaLinear(ctx.spell.rank, 0.07, 0.01);
            applySourcedShield(ctx.g, ctx.e, ctx.e, (if (c.hp(ctx.g, ctx.e)) |hp| hp.max else ctx.stats.hp) * shield_pct);
            var target: c.Entity = .none;
            var best_score: f32 = c.std.math.floatMax(f32);
            var q = ctx.g.w.query(&.{ .hero, .unit, .pos, .health });
            while (q.next()) |r| {
                const rp = r.get(.pos).p;
                if (!r.e.eql(ctx.e) and r.get(.unit).alive and r.get(.unit).team == my_team and !c.kits.realmIsolated(ctx.g, ctx.e, r.e) and rp.dist(my_pos) - r.get(.unit).radius <= def.abilities[1].range and rp.dist(ctx.cursor) < best_score) {
                    best_score = rp.dist(ctx.cursor);
                    target = r.e;
                }
            }
            if (!target.isNone()) {
                if (!d.ent[0].eql(target)) setTaggedBuff(ctx.g, ctx.e, d.ent[0], K.w_tag, 0, null);
                d.ent[0] = target;
                d.u[2] = 1;
                if (c.hp(ctx.g, target)) |hp| applySourcedShield(ctx.g, ctx.e, target, hp.max * shield_pct);
                if (ctx.h.rank[1] > 0) setTaggedBuff(ctx.g, ctx.e, target, K.w_tag, 0.25, .{ .armor = ctx.stats.armor * c.manaLinear(ctx.spell.rank, 0.06, 0.01) });
                pulseBastionTether(ctx.g, ctx.e, target, 0.85);
                ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, target), .dir = 0, .radius = 120.0, .a = ctx.spell.def, .src = ctx.e } });
            }
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = 120.0, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            clearESegments(ctx.g, ctx.e, d);
            d.pt[0] = c.dirTo(my_pos, ctx.cursor);
            if (!ally.isNone()) d.pt[1] = c.dirTo(c.posOf(ctx.g, ally), ctx.cursor);
            c.startChannel(ctx.h, 2, K.e_dur, ctx.cursor, .none, true);
            startESegment(ctx.g, ctx.e, my_team, my_pos, d.pt[0], 0, &d.ent[1]);
            if (!ally.isNone()) {
                startESegment(ctx.g, ctx.e, my_team, c.posOf(ctx.g, ally), d.pt[1], 1, &d.ent[2]);
                pulseBastionTether(ctx.g, ctx.e, ally, 0.45);
            }
        },
        3 => {
            killFxEnt(ctx.g, &d.ent[3]);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            d.f[1] = K.r_dur;
            d.ent[3] = spawnRBeacon(ctx.g, ctx.e, my_team, my_pos, ctx.e);
            if (!ally.isNone()) {
                d.pt[2] = c.posOf(ctx.g, ally);
                _ = spawnRBeacon(ctx.g, ctx.e, my_team, d.pt[2], ally);
                pulseBastionTether(ctx.g, ctx.e, ally, 0.45);
            }
        },
        else => {},
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot != 2) return;
    const st = c.st(g, e) orelse return;
    const a = &def.abilities[2];
    const dmg = a.damage(@max(@as(u8, 1), h.rank[2]), st.*) + 0.5 * bonusArmor(h, st.*);
    const my_team = c.teamOf(g, e);
    const d = c.dyn(h);
    clearESegments(g, e, d);
    var hits: [32]c.Entity = @splat(.none);
    var n: u8 = 0;
    const ally = activeBastionAlly(g, e, h);
    for ([2]struct { ent: c.Entity, dir: c.Vec2 }{ .{ .ent = e, .dir = d.pt[0] }, .{ .ent = ally, .dir = d.pt[1] } }) |o| {
        if (o.ent.isNone()) continue;
        const p = c.posOf(g, o.ent);
        for (c.effect.queryRect(g, e, my_team, p, o.dir.angle(), K.e_r, K.e_hw, .{}).slice()) |dst| appendUnique(&hits, &n, dst);
        g.emit(.{ .area = .{ .p = p, .dir = o.dir.angle(), .radius = K.e_r, .a = a, .src = e } });
    }
    if (!ally.isNone()) pulseBastionTether(g, e, ally, 0.45);
    for (hits[0..n]) |dst| if (!c.kits.realmIsolated(g, e, dst)) {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.applyCc(g, e, dst, .stun, K.e_stun, 0);
    };
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    if (h.rank[0] > 0) {
        const cap: u8 = @min(@as(u8, 5), h.rank[0]);
        if (d.u[1] == 0) {
            d.u[1] = 1;
            c.spellbook.initCharges(h, 0, cap, 15.0, cap);
        } else if (h.spell.charges[0].max != cap) {
            h.spell.charges[0].max = cap;
            if (h.spell.charges[0].charges < cap and h.spell.charges[0].timer <= 0) h.spell.charges[0].timer = h.spell.charges[0].recharge;
        }
    }
    if (c.tickWindow(&d.f[0])) d.u[0] = 0;
    const ally = activeBastionAlly(g, e, h);
    if (ally.isNone()) {
        setTaggedBuff(g, e, d.ent[0], K.w_tag, 0, null);
        d.ent[0] = .none;
        d.u[2] = 0;
        g.fields.clearSlot(g, e, 1);
    } else {
        d.u[2] = 1;
        if (h.rank[1] > 0) if (c.st(g, e)) |st| setTaggedBuff(g, e, ally, K.w_tag, 0.25, .{ .armor = st.armor * c.manaLinear(h.rank[1], 0.06, 0.01) });
    }
    if (d.channel.active and d.channel.slot == 2) {
        if (syncTrackPos(g, &d.ent[1], my_pos)) |fx| fx.to = my_pos.add(d.pt[0].mul(K.e_r));
        if (ally.isNone()) killFxEnt(g, &d.ent[2]) else if (syncTrackPos(g, &d.ent[2], c.posOf(g, ally))) |fx| fx.to = c.posOf(g, ally).add(d.pt[1].mul(K.e_r));
        for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.shape == .segment and f.owner.eql(e) and f.slot == 2) {
            const pair: [2]c.Vec2 = if (f.tag == 0) .{ my_pos, d.pt[0] } else if (!ally.isNone()) .{ c.posOf(g, ally), d.pt[1] } else {
                f.* = .{};
                continue;
            };
            f.p = pair[0];
            f.p2 = pair[0].add(pair[1].mul(K.e_r));
        };
    } else if (!d.ent[1].isNone() or !d.ent[2].isNone()) clearESegments(g, e, d);
    if (d.f[1] > 0) {
        _ = syncTrackPos(g, &d.ent[3], my_pos);
        if (!ally.isNone()) {
            const ap = c.posOf(g, ally);
            var fq = g.w.query(&.{ .fx, .pos });
            while (fq.next()) |fr| {
                const ps = fr.get(.pos);
                if (!fr.e.eql(d.ent[3]) and fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).team == my_team and fr.get(.fx).radius == K.r_r and ps.p.dist(d.pt[2]) < 40.0) {
                    ps.prev = ps.p;
                    ps.p = ap;
                    d.pt[2] = ap;
                    break;
                }
            }
        }
        if (c.tickWindow(&d.f[1])) {
            d.f[2] = K.r_dur;
            killFxEnt(g, &d.ent[3]);
            g.fields.clearSlot(g, e, 3);
            setTaggedBuff(g, e, e, K.r_tag, K.r_dur, .{});
            g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = K.r_r, .a = &def.abilities[3], .src = e, .variant = 0 } });
            if (!ally.isNone()) g.emit(.{ .area = .{ .p = c.posOf(g, ally), .dir = 0, .radius = K.r_r, .a = &def.abilities[3], .src = e, .variant = 0 } });
            var q = g.w.query(&.{ .hero, .unit, .pos, .health });
            while (q.next()) |r| {
                const rp = r.get(.pos).p;
                if (!r.e.eql(e) and r.get(.unit).alive and r.get(.unit).team == my_team and !c.kits.realmIsolated(g, e, r.e) and (rp.dist(my_pos) - r.get(.unit).radius <= K.r_r or (!ally.isNone() and rp.dist(c.posOf(g, ally)) - r.get(.unit).radius <= K.r_r))) {
                    c.shieldUnit(g, r.e, 50000.0, K.r_dur);
                    setTaggedBuff(g, e, r.e, K.r_tag, K.r_dur, .{});
                    if (!r.e.eql(ally)) g.emit(.{ .area = .{ .p = rp, .dir = 0, .radius = 140.0, .a = &def.abilities[3], .src = e, .variant = 1 } });
                }
            }
        }
    }
    c.tickDown(&d.f[2], c.dt);
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    clearESegments(g, e, d);
    killFxEnt(g, &d.ent[3]);
    setTaggedBuff(g, e, d.ent[0], K.w_tag, 0, null);
    d.ent[0] = .none;
    d.u[2] = 0;
    d.f[1..3].* = .{ 0, 0 };
    g.fields.clearSlot(g, e, 1);
    g.fields.clearSlot(g, e, 3);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => my_hp.hp < my_hp.max * 0.8 and ctx.h.spell.charges[0].charges >= 1 and ctx.cast(ctx.p),
        1 => if (ctx.dist <= 650 and my_hp.hp < my_hp.max * 0.85) blk: {
            const ally = c.nearestAlly(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), ctx.p, ctx.a.range, false);
            break :blk ctx.cast(if (!ally.isNone()) c.posOf(ctx.g, ally) else ctx.p);
        } else false,
        2 => c.aiLead(ctx, ctx.a.range * 0.9, 0.25),
        3 => ctx.dist <= 500 and my_hp.hp < my_hp.max * 0.5 and ctx.cast(ctx.p),
        else => false,
    };
}

const t = c.std.testing;
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) f32 {
    const hp0 = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    r.cast(slot, at);
    r.run(sec);
    return hp0;
}
fn hasAreaName(g: *c.Game, src: c.Entity, slot: usize) usize {
    var n: usize = 0;
    for (g.events.items) |ev| n += @intFromBool(ev == .area and ev.area.src.eql(src) and c.std.mem.eql(u8, ev.area.a.name, def.abilities[slot].name));
    return n;
}
fn hasFieldSlot(g: *c.Game, kind: c.field.Kind, owner: c.Entity, slot: u8, seg: bool) bool {
    for (g.fields.list) |f| if (f.kind == kind and f.owner.eql(owner) and f.slot == slot and (!seg or f.shape == .segment)) return true;
    return false;
}
fn hasFxSpec(g: *c.Game, kind: c.comp.FxKind, rad: f32, width: ?f32) bool {
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == kind and fr.get(.fx).radius == rad and (width == null or fr.get(.fx).width == width.?)) return true;
    return false;
}
test "taric bravado passive, Q charge heal, and W bastion tether/shield" {
    var r = try c.Rig.init(.taric);
    defer r.deinit();
    r.maxFoe();
    r.maxLevel(r.ally);
    r.fullMp();
    r.g.teleport(r.ally, .{ .x = 6550, .y = 7000 });
    r.foeAt(6520, 7000);
    const ph = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const ahp = c.hp(r.g, r.ally).?;
    for ([_]*c.comp.Health{ php, ahp }) |hp| hp.hp = hp.max * 0.4;
    _ = castRun(&r, 1, c.posOf(r.g, r.ally), 0.35);
    try t.expect(php.shield > 100.0 and ahp.shield > 50.0 and empoweredAttack(ph) and hasFieldSlot(r.g, .tether, r.me, 1, false) and hasAreaName(r.g, r.me, 1) >= 1);
    const w_cd0 = ph.cd[1];
    r.attack(r.foe);
    r.run(1.0);
    r.stop();
    try t.expect(ph.cd[1] < w_cd0 - 1.5);
    r.fullMp();
    const q_hp0 = [2]f32{ php.hp, ahp.hp };
    _ = castRun(&r, 0, r.myPos(), 0.45);
    try t.expect(php.hp > q_hp0[0] + 150.0 and ahp.hp > q_hp0[1] + 150.0 and ph.spell.charges[0].charges == 0 and hasAreaName(r.g, r.me, 0) == 2);
}
test "taric E dazzle telegraph_rect stun and R cosmic radiance invulnerability" {
    var r = try c.Rig.init(.taric);
    defer r.deinit();
    r.maxFoe();
    r.fullMp();
    r.foeAt(6750, 7000);
    const ph = c.hero(r.g, r.me).?;
    const foe_hp_before = castRun(&r, 2, r.foePos(), 0.3);
    try t.expect(hasFxSpec(r.g, .telegraph_rect, K.e_r, K.e_hw) and hasFieldSlot(r.g, .ground_zone, r.me, 2, true));
    r.run(0.85);
    try t.expect(r.hasBuff(r.foe, .stun) and r.foeHp(r.foe) < foe_hp_before and !r.hasFx(.beam) and hasAreaName(r.g, r.me, 2) >= 1);
    r.fullMp();
    _ = castRun(&r, 3, r.myPos(), 0.5);
    try t.expect(hasFxSpec(r.g, .telegraph_ring, K.r_r, null) and hasFieldSlot(r.g, .ground_zone, r.me, 3, false));
    r.run(1.8);
    try t.expect(!blocksDamage(ph, r.foe));
    r.run(0.4);
    try t.expect(blocksDamage(ph, r.foe) and hasAreaName(r.g, r.me, 3) >= 1);
    const hp_invuln = r.myHp();
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.05);
    try t.expect(r.myHp() >= hp_invuln);
}

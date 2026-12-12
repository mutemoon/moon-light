const c = @import("common.zig");

const K = .{ .tag_q = @as(f32, 8101.0), .tag_r = @as(f32, 8102.0), .w_spd = @as(f32, 1300.0), .w_w = @as(f32, 60.0), .e_rad = @as(f32, 375.0), .e_spd = @as(f32, 1600.0), .r_leap = @as(f32, 0.42) };
const U = .{ .w_charge = 0, .in_mist = 1, .w_orbs = 2, .w_rank = 3, .r_leap = 4, .r_rank = 5, .e_fly = 6, .q_tele = 7 };
const F = .{ .w_t = 3, .w_dmg = 4, .r_t = 5, .r_dmg = 6, .r_crit = 7, .r_dir = 8, .e_dur = 9 };

fn makeWBoltDef(range: f32, stun_dur: f32) c.data.Ability {
    return .{ .name = "千载幽咽", .desc = "黑雾冲击命中首位敌人造成魔法伤害与眩晕", .kind = .bolt, .style = .bolt_magic, .cd = 0, .mana = 0, .dtype = .magic, .range = range, .radius = K.w_w, .speed = K.w_spd, .cc = .stun, .cc_dur = stun_dur };
}
const w_bolt_tiers = [5]c.data.Ability{ makeWBoltDef(450.0, 0.25), makeWBoltDef(562.5, 0.50), makeWBoltDef(675.0, 0.75), makeWBoltDef(787.5, 1.00), makeWBoltDef(900.0, 1.25) };
const e_wave_def: c.data.Ability = .{ .name = "茫茫焦土", .desc = "向前掷出黑雾灵体展开迷雾", .kind = .bolt, .style = .zone_magic, .cd = 0, .mana = 0, .dtype = .magic, .range = 750, .radius = 65, .speed = K.e_spd };

pub const def: c.data.HeroDef = .{
    .name = "佛耶戈",
    .title = "破败之王",
    .role = "战士 / 刺客",
    .lore = "执念不灭的亡国君王，操纵黑雾侵蚀疆场，并占据败者躯壳继续杀戮。",
    .passive = .{ "君命已逝", "参与击杀敌方英雄后可占据其亡魂，回复生命并暂获其基础技能与一次免费痛贯天灵。" },
    .base = .{ .hp = 630, .mp = 0, .hp_regen = 1.6, .mp_regen = 0, .ad = 57, .armor = 34, .mr = 32, .attack_speed = 0.658, .ms = 345, .range = 200 },
    .per = .{ .hp = 109, .mp = 0, .hp_regen = 0.16, .mp_regen = 0, .ad = 3.5, .armor = 5.0, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .trinity_force, .sundered_sky, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{ .name = "破败王剑", .desc = "被动使普攻附带当前生命百分比额外伤害并在技能命中后触发双击回血；主动向前刺出一道破败剑气。", .kind = .special, .style = .arc_slash, .cd = 5, .cd_per = 0.5, .mana = 0, .dmg = 20, .dmg_per = 10, .ad = 0.40, .dtype = .physical, .range = 600, .radius = 65, .windup = 0.35, .recover = 0.10 },
        .{ .name = "千载幽咽", .desc = "蓄力凝聚黑雾后向前短距突进并掷出冲击波，随蓄力延长射程与眩晕时长。", .kind = .special, .style = .dash_strike, .cd = 14, .cd_per = 2, .mana = 0, .dmg = 80, .dmg_per = 40, .ad = 0.60, .dtype = .magic, .range = 900.0, .radius = K.w_w, .speed = K.w_spd, .windup = 0.0, .recover = 0.10, .cc = .stun, .cc_dur = 1.25 },
        .{ .name = "茫茫焦土", .desc = "向前释放黑雾灵体并展开持续黑雾区域，佛耶戈身处黑雾内获得伪装、移速与攻速加成。", .kind = .special, .style = .zone_magic, .cd = 22, .cd_per = 3, .mana = 0, .range = 750, .radius = K.e_rad, .buff_dur = 8.0, .windup = 0.12, .recover = 0.08 },
        .{ .name = "痛贯天灵", .desc = "跃向目标地点重斩范围内生命最低的敌人造成已损失生命处决伤害，并击退其余敌人。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 30, .mana = 0, .dmg = 150, .dmg_per = 75, .ad = 0.60, .dtype = .physical, .range = 500, .radius = 300, .windup = 0.10, .recover = 0.12 },
    },
};

fn qOnHitMagic(g: *const c.Game, h: *const c.comp.Hero, target: c.Entity) f32 {
    if (h.rank[0] == 0) return 0;
    const tu = c.unit(g, target) orelse return 0;
    if (tu.kind.structure()) return 0;
    const thp = c.hp(g, target) orelse return 0;
    const raw = thp.hp * (0.05 + 0.01 * @as(f32, @floatFromInt(h.rank[0])));
    return if (tu.kind == .hero) raw else @min(raw, 250.0);
}
fn tagBuff(g: *c.Game, src: c.Entity, dst: c.Entity, tag: f32, dur: f32) void {
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - tag) < 0.1) {
        if (dur > 0) {
            bx.time = dur;
            bx.dur = dur;
        } else {
            bx.* = .{};
            b.settle();
        }
        return;
    };
    if (dur > 0) b.add(.{ .kind = .stats, .value = tag, .time = dur, .dur = dur, .src = src });
}
fn markTarget(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const d = c.dyn(h);
    tagBuff(g, src, target, K.tag_q, 5.0);
    var slot: ?usize = null;
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            slot = i;
            break;
        }
        if (slot == null and (d.ent[i].isNone() or d.f[i] <= 0)) slot = i;
    }
    const idx = slot orelse 0;
    d.ent[idx] = target;
    d.f[idx] = 5.0;
}
fn hasMark(h: *const c.comp.Hero, target: c.Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| if (d.f[i] > 0 and d.ent[i].eql(target)) return true;
    return false;
}
fn consumeMark(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) bool {
    const d = c.dyn(h);
    for (0..3) |i| if (d.f[i] > 0 and d.ent[i].eql(target)) {
        d.ent[i] = .none;
        d.f[i] = 0;
        tagBuff(g, src, target, K.tag_q, 0);
        return true;
    };
    return false;
}
fn insideOwnMist(g: *const c.Game, e: c.Entity, pos: c.Vec2) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.containsPoint(pos)) return true;
    return false;
}
fn clearWCharge(d: *c.kits.DynState) void {
    d.u[U.w_charge] = 0;
    d.u[U.w_orbs] = 0;
    d.f[F.w_t] = 0;
}
fn releaseW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2) void {
    const d = c.dyn(h);
    const charge = c.std.math.clamp(d.f[F.w_t] / 1.0, 0.0, 1.0);
    const dmg = d.f[F.w_dmg];
    d.channel = .{};
    clearWCharge(d);
    const u = c.unit(g, e) orelse return;
    const pos_comp = c.pos(g, e) orelse return;
    const pos = pos_comp.p;
    const dir = c.dirTo(pos, cursor);
    pos_comp.face = dir.angle();
    const bolt_def = &w_bolt_tiers[@min(@as(usize, 4), @as(usize, @intFromFloat(@round(charge * 4.0))))];
    _ = c.dashUnit(g, e, .{ .cursor = cursor, .range = 300.0, .speed = 1100.0, .wall_mode = .cross_if_landable });
    g.fx(pos, .{ .kind = .telegraph_rect, .dur = 0.16, .radius = bolt_def.range, .width = K.w_w, .dir = dir.angle(), .team = u.team, .color = c.style.vfx_pal.spectral });
    g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = K.w_w, .a = &def.abilities[1], .src = e } });
    _ = c.spawnLinear(g, e, cursor, bolt_def, dmg, .{ .start = pos.add(dir.mul(u.radius)), .dir = dir, .speed = K.w_spd, .range = bolt_def.range, .width = K.w_w, .dtype = .magic, .pierce = false, .color = c.style.vfx_pal.spectral, .vfx_slot = 1 });
    h.cd[1] = def.abilities[1].cooldown(@max(@as(u8, 1), d.u[U.w_rank]), c.statsOf(g, e));
    h.cd_max[1] = h.cd[1];
    h.cast_lock = def.abilities[1].recover;
}
fn resolveRSlam(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    const targets = c.effect.queryCircle(g, e, u.team, d.pt[0], def.abilities[3].radius, .{});
    var primary: c.Entity = .none;
    var best_hp: f32 = c.std.math.floatMax(f32);
    var best_is_hero = false;
    for (targets.slice()) |dst| {
        const tu = c.unit(g, dst) orelse continue;
        const thp = c.hp(g, dst) orelse continue;
        const is_hero = tu.kind == .hero;
        if ((is_hero and !best_is_hero) or (is_hero == best_is_hero and thp.hp < best_hp)) {
            best_is_hero = is_hero;
            best_hp = thp.hp;
            primary = dst;
        }
    }
    const crit = d.f[F.r_crit];
    const crit_mult: f32 = 1.0 + crit * 0.75;
    const exec_pct: f32 = 0.15 + 0.05 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[U.r_rank]) -| 1));
    const a = &def.abilities[3];
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        markTarget(g, e, h, dst);
        if (dst.eql(primary)) {
            const thp = c.hp(g, dst).?;
            g.hit(.{ .src = e, .dst = dst, .amount = (d.f[F.r_dmg] + @max(0.0, thp.max - thp.hp) * exec_pct) * crit_mult, .dtype = .physical, .flags = .{ .ability = true, .crit = crit > 0 }, .style = a.style });
            _ = c.applyCc(g, e, dst, .slow, 0.25, 0.99);
            tagBuff(g, e, dst, K.tag_r, 1.4);
        } else {
            g.hit(.{ .src = e, .dst = dst, .amount = d.f[F.r_dmg] * crit_mult, .dtype = .physical, .flags = .{ .ability = true, .crit = crit > 0 }, .style = a.style });
            c.displaceUnit(g, dst, d.pt[0], 250.0);
        }
    }
    g.emit(.{ .area = .{ .p = d.pt[0], .dir = d.f[F.r_dir], .radius = a.radius, .a = a, .src = e, .variant = 0 } });
    if (!primary.isNone()) g.emit(.{ .area = .{ .p = c.posOf(g, primary), .dir = d.f[F.r_dir], .radius = a.radius, .a = a, .src = e, .variant = 1 } });
    if (h.spell.morph.active) c.spellbook.endMorph(g, e);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| if (c.tickWindow(&d.f[i])) {
        d.ent[i] = .none;
    };
    const pos_comp = c.pos(g, e) orelse return;
    const pos = pos_comp.p;
    const u = c.unit(g, e) orelse return;
    if (c.castEdge(h, 0, &d.u[U.q_tele])) g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = def.abilities[0].range, .width = def.abilities[0].radius, .dir = c.dirTo(pos, h.cast.at).angle(), .team = u.team, .color = c.style.vfx_pal.spectral });
    if (d.u[U.w_charge] == 1) {
        if (!d.channel.active or d.channel.slot != 1) clearWCharge(d) else {
            d.f[F.w_t] = @min(3.0, d.f[F.w_t] + c.dt);
            pos_comp.face = c.dirTo(pos, d.channel.cursor).angle();
        }
    }
    if (d.u[U.e_fly] == 1) {
        if (!d.ent[3].isNone()) {
            if (c.pos(g, d.ent[3])) |wp| d.pt[1] = wp.p else {
                d.u[U.e_fly] = 0;
                d.ent[3] = .none;
                if (g.fields.spawnWallContour(e, u.team, d.pt[1], K.e_rad, d.f[F.e_dur], 1800.0, 2)) |fi| g.fields.list[fi].dir = d.pt[2].angle();
                g.emit(.{ .area = .{ .p = d.pt[1], .dir = d.pt[2].angle(), .radius = K.e_rad, .a = &def.abilities[2], .src = e } });
            }
        } else d.u[U.e_fly] = 0;
    }
    if (d.u[U.r_leap] == 1 and c.tickWindow(&d.f[F.r_t])) {
        d.u[U.r_leap] = 0;
        resolveRSlam(g, e, h);
    }
    const in_mist = insideOwnMist(g, e, pos);
    d.u[U.in_mist] = @intFromBool(in_mist);
    if (in_mist) {
        if (u.reveal <= 0) u.stealth = .camouflage;
    } else if (u.stealth == .camouflage) u.stealth = .none;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[U.w_charge] == 1) s.ms *= 0.85;
    if (d.u[U.in_mist] != 0) {
        const r_idx: f32 = @floatFromInt(@max(1, h.rank[2]) - 1);
        s.ms *= 1.0 + 0.30 + 0.05 * r_idx;
        s.as_pct += 0.20 + 0.10 * r_idx;
    }
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const d = c.dynConst(h);
    return d.u[U.r_leap] != 1 and !(d.u[U.w_charge] == 1 and slot != 1);
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot == 1 and h.kit.dyn.u[U.w_charge] == 1) {
        if (c.buf(g, e)) |b| if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
        releaseW(g, e, h, cursor);
        return true;
    }
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot == 1 and h.kit.dyn.u[U.w_charge] == 1) releaseW(g, e, h, cursor);
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const d = c.dyn(c.hero(g, e) orelse return);
    if (d.u[U.w_charge] == 1 and d.channel.active and d.channel.slot == 1) {
        d.channel.cursor = p;
        if (c.pos(g, e)) |ps| ps.face = c.dirTo(ps.p, p).angle();
    }
}
pub fn onIncomingCc(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, _: c.data.Cc) bool {
    return h.kit.dyn.u[U.r_leap] == 1;
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const ku = c.unit(g, killer) orelse return;
    const vu = c.unit(g, victim) orelse return;
    if (ku.team == vu.team or vu.kind != .hero) return;
    const vh = c.hero(g, victim) orelse return;
    const vhp = c.hp(g, victim) orelse return;
    for (g.fields.list) |f| if (f.kind == .corpse and f.left > 0 and f.owner.eql(victim)) return;
    _ = g.fields.spawnCorpse(victim, vu.team, c.posOf(g, victim), .{ .kind = vh.kind, .level = vh.level, .items = vh.items, .max_hp = vhp.max }, 8.0);
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    if (h.spell.morph.active) return false;
    const u = c.unit(g, e) orelse return false;
    const idx = c.field.Pool.findNearestCorpse(&g.fields, p, 1 - u.team, 150.0) orelse return false;
    if (g.fields.list[idx].p.dist(c.posOf(g, e)) > 350.0) return false;
    return c.spellbook.beginMorph(g, e, idx);
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.f[0] > 0 or d.f[1] > 0 or d.f[2] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, _: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    return .{ .magic_bonus = qOnHitMagic(g, h, target), .hit_style = if (hasMark(h, target)) .cleave else null };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (!consumeMark(g, e, h, target)) return;
    const tu = c.unit(g, target) orelse return;
    if (tu.kind.structure()) return;
    const second_phys = c.statsOf(g, e).ad * (0.20 + 0.05 * @as(f32, @floatFromInt(@max(1, h.rank[0]) - 1)));
    const second_magic = qOnHitMagic(g, h, target);
    g.hit(.{ .src = e, .dst = target, .amount = second_phys, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .style = .cleave });
    if (second_magic > 0) g.hit(.{ .src = e, .dst = target, .amount = second_magic, .dtype = .magic, .flags = .{ .proc = true } });
    _ = c.healUnit(g, e, e, (second_phys + second_magic) * if (tu.kind == .hero) @as(f32, 1.35) else 0.50);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.ability and !flags.proc and !tu.kind.structure()) markTarget(g, src, h, dst);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    return if (ctx.slot == 1 and d.u[U.w_charge] == 1 and (d.f[F.w_t] >= 0.85 or ctx.dist <= 400.0)) ctx.cast(ctx.tp) else false;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            const targets = c.effect.queryRect(g, e, u.team, pos, dir.angle(), a.range, a.radius, .{});
            _ = c.strikeList(g, e, targets, a, ctx.dmg, .{});
            for (targets.slice()) |dst| markTarget(g, e, ctx.h, dst);
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = a.radius, .a = a, .src = e } });
        },
        1 => {
            d.u[U.w_charge] = 1;
            d.u[U.w_orbs] = 3;
            d.u[U.w_rank] = @max(1, ctx.spell.rank);
            d.f[F.w_t .. F.w_dmg + 1].* = .{ 0, ctx.dmg };
            c.startChannel(ctx.h, 1, 3.0, ctx.cursor, .none, true);
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = 0.18, .radius = 450.0 + 300.0, .width = K.w_w, .dir = dir.angle(), .team = u.team, .color = c.style.vfx_pal.spectral });
        },
        2 => {
            g.fields.clearSlot(g, e, 2);
            const start = pos.add(dir.mul(u.radius));
            d.u[U.e_fly] = 1;
            d.ent[3] = c.spawnLinear(g, e, ctx.cursor, &e_wave_def, 0, .{ .start = start, .dir = dir, .speed = K.e_spd, .range = a.range, .width = e_wave_def.radius, .dtype = .magic, .no_collide = true, .stop_on_wall = true, .blockable = false, .reflectable = false, .color = c.style.vfx_pal.spectral, .vfx_slot = 2 });
            d.pt[1..3].* = .{ start, dir };
            d.f[F.e_dur] = a.buff_dur;
        },
        3 => {
            const land_p = c.kits.clampPos(g, e, pos.add(dir.mul(@min(pos.dist(ctx.cursor), a.range))));
            const leap_dist = pos.dist(land_p);
            if (leap_dist >= 5.0) _ = c.dashUnit(g, e, .{ .cursor = land_p, .range = a.range, .speed = leap_dist / K.r_leap, .wall_mode = .free, .arc_h = 2.6 });
            d.u[U.r_leap] = 1;
            d.u[U.r_rank] = @max(1, ctx.spell.rank);
            d.f[F.r_t .. F.r_dir + 1].* = .{ K.r_leap, ctx.dmg, ctx.stats.crit, dir.angle() };
            d.pt[0] = land_p;
            g.fx(land_p, .{ .kind = .telegraph_ring, .dur = K.r_leap, .radius = a.radius, .team = u.team, .color = c.style.vfx_pal.spectral });
        },
        else => {},
    }
}

fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn statsWith(h: *const c.comp.Hero, st: c.data.Stats) c.data.Stats {
    var s = st;
    stats(h, &s);
    return s;
}

test "viego kit" {
    _ = c.kit_api.build(@This());
    const exp = c.std.testing.expect;
    try exp(def.abilities.len == 4 and def.resource == .none and def.base.hp > 0 and def.build.len > 0);
    const kind: c.data.HeroKind = if (@hasField(c.data.HeroKind, "viego")) @field(c.data.HeroKind, "viego") else .warden;
    var r = try c.Rig.init(kind);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const u = c.unit(r.g, r.me).?;
    const foe2 = r.g.heroes[1][1];
    r.g.teleport(r.foe, r.myPos().add(.{ .x = 200, .y = 0 }));
    r.g.teleport(foe2, r.myPos().add(.{ .x = 260, .y = 40 }));
    const st = c.st(r.g, r.me).?.*;
    const foe_hp0 = r.foeHp(r.foe);
    h.rank = .{ 5, 5, 5, 3 };
    go(&r, 0, r.foePos(), 0.05);
    try exp(r.hasFx(.telegraph_rect));
    r.run(0.35);
    try exp(hasMark(h, r.foe) and modifyBasicAttack(r.g, r.me, h, r.foe).magic_bonus > 0);
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.5;
    const hp_ds = php.hp;
    onBasicAttack(r.g, r.me, r.foe);
    try exp(!hasMark(h, r.foe));
    r.run(0.1);
    try exp(r.foeHp(r.foe) < foe_hp0 and php.hp > hp_ds);
    go(&r, 1, r.foePos(), 0.55);
    try exp(h.kit.dyn.u[U.w_charge] == 1 and h.kit.dyn.u[U.w_orbs] == 3 and statsWith(h, st).ms < st.ms);
    go(&r, 1, r.foePos(), 0.35);
    try exp(h.kit.dyn.u[U.w_charge] == 0 and r.hasBuff(r.foe, .stun));
    go(&r, 2, r.myPos().add(.{ .x = 500, .y = 0 }), 0.65);
    const mist = for (r.g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 2 and f.owner.eql(r.me) and f.left > 0) break f;
    } else return error.TestUnexpectedResult;
    try exp(mist.containsPoint(mist.p));
    r.g.teleport(r.me, mist.p);
    u.reveal = 0;
    tick(r.g, r.me, h);
    const mst = statsWith(h, st);
    try exp(u.stealth == .camouflage and mst.ms > st.ms and mst.as_pct > st.as_pct);
    onHeroTakedown(r.g, r.me, foe2);
    try exp(c.field.Pool.findNearestCorpse(&r.g.fields, c.posOf(r.g, foe2), 1 - u.team, 100) != null);
    r.g.teleport(r.me, c.posOf(r.g, foe2));
    try exp(onMoveOrder(r.g, r.me, c.posOf(r.g, foe2)) and h.spell.morph.active);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max * 0.25;
    go(&r, 3, r.foePos(), 0.18);
    try exp(r.hasFx(.telegraph_ring));
    r.run(0.50);
    try exp(!h.spell.morph.active and h.kind == kind);
}

const c = @import("common.zig");

const U = .{ .init = 0, .q_ch = 1, .q_rk = 2, .w_drag = 3, .e_rk = 4, .r_dash = 5, .tel = 6, .form = 7 };
const F = .{ .q_t = 0, .w_t = 1, .w_ext = 2, .w_tick = 3, .w_dmg = 4, .r_dmg = 5 };
const PT = .{ .w_trail = 0, .r_start = 1 };
const K = .{ .fury_cap = @as(f32, 100.0), .fury_atk = @as(f32, 2.0), .fury_drain = @as(f32, 5.0), .q_dur = @as(f32, 6.0), .q_r = @as(f32, 300.0), .q_cone = @as(f32, 0.95), .w_dur = @as(f32, 3.0), .w_ext = @as(f32, 4.0), .w_dt = @as(f32, 0.5), .w_r_h = @as(f32, 325.0), .w_r_d = @as(f32, 425.0), .w_step = @as(f32, 85.0), .w_trail_r = @as(f32, 140.0), .w_trail_dur = @as(f32, 2.0), .e_r = @as(f32, 925.0), .e_spd = @as(f32, 1600.0), .e_w = @as(f32, 65.0), .e_mark_dur = @as(f32, 5.0), .e_mark = @as(f32, 51.0), .e_wind = @as(f32, 0.25), .e_cone = @as(f32, 0.42), .r_wind = @as(f32, 0.15), .r_r = @as(f32, 850.0), .r_spd = @as(f32, 1650.0), .r_arc = @as(f32, 1.65), .r_rad = @as(f32, 350.0), .r_push = @as(f32, 160.0) };

pub const def: c.data.HeroDef = .{
    .name = "希瓦娜",
    .title = "龙血武姬",
    .role = "战士 · 打野",
    .lore = "半龙之躯流淌着炽热龙血，积蓄狂怒化作巨龙焚尽战场。",
    .passive = .{ "龙族血统", "击杀大型野怪 +1 层、英雄参与击杀 +3 层，每层永久提供 +0.3 护甲和魔抗" },
    .base = .{ .hp = 665, .mp = 100, .hp_regen = 1.7, .mp_regen = 0, .ad = 66, .armor = 38, .mr = 32, .attack_speed = 0.66, .ms = 350, .range = 150 },
    .per = .{ .hp = 109, .mp = 0, .hp_regen = 0.16, .mp_regen = 0, .ad = 3.4, .armor = 4.5, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .aatrox,
    .resource = .fury,
    .abilities = .{
        .{ .name = "龙牙突击", .desc = "重置普攻并使下次普攻连击两次，额外造成 20/35/50/65/80% AD (+25% AP) 伤害", .kind = .special, .style = .arc_slash, .cd = 8.0, .cd_per = 0.5, .mana = 0, .dmg = 0, .dmg_per = 0, .ad = 0.20, .ap = 0.25, .dtype = .physical, .range = K.q_r, .radius = K.q_r, .windup = 0, .recover = 0 },
        .{ .name = "烈火燎原", .desc = "周身环绕烈焰旋涡持续 3 秒，提供移动速度并每 0.5 秒造成 10-30 (+10% 额外AD) 魔法伤害，普攻可延长时间", .kind = .special, .style = .buff_shield, .cd = 12.0, .cd_per = 0, .mana = 0, .dmg = 20, .dmg_per = 12, .ad = 0.20, .dtype = .magic, .range = K.w_r_h, .radius = K.w_r_h, .buff_dur = K.w_dur, .windup = 0, .recover = 0.05 },
        .{ .name = "烈焰吐息", .desc = "喷吐穿透火球造成 60/100/140/180/220 (+40% AD) (+90% AP) 魔法伤害并标记敌人 5 秒，普攻额外造成 3% 最大生命值魔法伤害", .kind = .special, .style = .bolt_magic, .cd = 12.0, .cd_per = 1.0, .mana = 0, .dmg = 60, .dmg_per = 40, .ad = 0.40, .ap = 0.90, .dtype = .magic, .range = K.e_r, .radius = K.e_w, .speed = K.e_spd, .windup = K.e_wind, .recover = 0.12 },
        .{ .name = "魔龙降世", .desc = "消耗 100 怒气飞扑并变身巨龙，获得 +150-350 生命值与 +25-75 射程，造成 150/250/350 (+100% AP) 魔法伤害并击退沿途敌人", .kind = .special, .style = .ult_burst, .cd = 0, .cd_per = 0, .mana = 0, .dmg = 150, .dmg_per = 100, .ap = 1.0, .dtype = .magic, .range = K.r_r, .radius = K.r_rad, .speed = K.r_spd, .windup = K.r_wind, .recover = 0.15 },
    },
    .alt_abilities = .{
        .{ .name = "龙牙突击·龙", .desc = "龙形态下顺劈前方锥形范围内的所有敌人", .kind = .special, .style = .arc_slash, .cd = 8.0, .cd_per = 0.5, .mana = 0, .dmg = 0, .dmg_per = 0, .ad = 0.20, .ap = 0.25, .dtype = .physical, .range = K.q_r, .radius = K.q_r, .windup = 0, .recover = 0 },
        .{ .name = "烈火燎原·龙", .desc = "龙形态下烈焰旋涡范围扩大至 425 码，并在经过地面留下焦灼火径", .kind = .special, .style = .buff_shield, .cd = 12.0, .cd_per = 0, .mana = 0, .dmg = 20, .dmg_per = 12, .ad = 0.20, .dtype = .magic, .range = K.w_r_d, .radius = K.w_r_d, .buff_dur = K.w_dur, .windup = 0, .recover = 0.05 },
        .{ .name = "烈焰吐息·龙", .desc = "龙形态下向扇形喷吐 5 枚穿透火球并标记命中的所有敌人", .kind = .special, .style = .bolt_magic, .cd = 12.0, .cd_per = 1.0, .mana = 0, .dmg = 60, .dmg_per = 40, .ad = 0.40, .ap = 0.90, .dtype = .magic, .range = K.e_r, .radius = K.e_w, .speed = K.e_spd, .windup = K.e_wind, .recover = 0.12 },
        .{ .name = "魔龙降世", .desc = "已处于龙形态，持续消耗怒气维持变身", .kind = .special, .style = .ult_burst, .cd = 0, .cd_per = 0, .mana = 0, .range = K.r_r, .radius = K.r_rad, .windup = 0, .recover = 0 },
    },
    .alt_form = .{ .stats = .{} },
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .spear_shojin, .sundered_sky, .steraks_gage, .deaths_dance },
};

fn hasFlameMark(g: *const c.Game, src: c.Entity, dst: c.Entity) bool {
    const bf = c.buf(g, dst) orelse return false;
    for (bf.list) |bx| if (bx.kind == .stats and bx.time > 0 and bx.src.eql(src) and @abs(bx.value - K.e_mark) < 0.02) return true;
    return false;
}
fn toggleDragonForm(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const saved_cd, const saved_max = .{ h.cd, h.cd_max };
    c.spellbook.toggleForm(g, e);
    h.cd, h.cd_max = .{ saved_cd, saved_max };
    c.dyn(h).u[U.form] = h.spell.form;
}
fn appendUnique(list: *c.effect.TargetList, tgt: c.Entity) void {
    for (list.slice()) |x| if (x.eql(tgt)) return;
    if (list.len < list.items.len) {
        list.items[list.len] = tgt;
        list.len += 1;
    }
}
fn pulseBurnout(g: *c.Game, e: c.Entity, h: *c.comp.Hero, d: *c.kits.DynState) void {
    const dmg = d.f[F.w_dmg];
    if (dmg <= 0) return;
    const pos, const team = .{ c.posOf(g, e), c.teamOf(g, e) };
    const radius = if (h.spell.form == 1 or d.u[U.w_drag] == 1) K.w_r_d else K.w_r_h;
    var list: c.effect.TargetList = .{};
    for (c.effect.queryCircle(g, e, team, pos, radius, .{}).slice()) |tgt| appendUnique(&list, tgt);
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.slot == 1 and f.left > 0 and f.owner.eql(e)) for (c.effect.queryCircle(g, e, team, f.p, f.radius, .{}).slice()) |tgt| appendUnique(&list, tgt);
    for (list.slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .buff_shield });
}
fn landDragonDescent(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    const end_pos, const start_pos, const team, const dmg = .{ c.posOf(g, e), d.pt[PT.r_start], c.teamOf(g, e), d.f[F.r_dmg] };
    var list: c.effect.TargetList = .{};
    const delta = end_pos.sub(start_pos);
    if (delta.len() > 10.0) for (c.effect.queryRect(g, e, team, start_pos, delta.angle(), delta.len(), K.r_rad * 0.5, .{}).slice()) |tgt| appendUnique(&list, tgt);
    for (c.effect.queryCircle(g, e, team, end_pos, K.r_rad, .{}).slice()) |tgt| appendUnique(&list, tgt);
    const push_origin = if (delta.len() > 10.0) start_pos else end_pos;
    const impact_dir = if (delta.len() > 1.0) delta.angle() else if (c.pos(g, e)) |p| p.face else 0;
    g.emit(.{ .area = .{ .p = end_pos, .dir = impact_dir, .radius = K.r_rad, .a = &def.abilities[3], .src = e } });
    for (list.slice()) |tgt| {
        g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
        c.displaceUnit(g, tgt, push_origin, K.r_push);
    }
}
fn fireEProj(g: *c.Game, e: c.Entity, start: c.Vec2, dir: c.Vec2, dmg: f32, a: *const c.data.Ability, variant: u8) void {
    _ = c.spawnLinear(g, e, start, a, dmg, .{ .start = start, .dir = dir, .speed = K.e_spd, .range = K.e_r, .width = K.e_w, .dtype = .magic, .pierce = true, .color = a.color, .vfx_slot = 2, .vfx_variant = variant });
}
pub fn castVariant(h: *const c.comp.Hero, _: u8) u8 {
    return h.spell.form;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.perm_u > 0) {
        const res = @as(f32, @floatFromInt(d.perm_u)) * 0.3;
        s.armor += res;
        s.mr += res;
    }
    if (h.spell.form == 1 and h.rank[3] > 0) {
        const r_idx = @as(f32, @floatFromInt(h.rank[3] - 1));
        s.hp += 150.0 + 100.0 * r_idx;
        s.range += 25.0 + 25.0 * r_idx;
    }
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const u = c.unit(g, e) orelse return false;
    return u.alive and c.dynConst(h).u[U.q_ch] > 0 and c.dynConst(h).f[F.q_t] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = c.st(g, e) orelse return .{};
    var mark_magic: f32 = 0;
    if (hasFlameMark(g, e, target)) if (c.hp(g, target)) |thp| {
        const tu = c.unit(g, target);
        mark_magic = if (tu != null and tu.?.kind != .hero) @min(150.0, thp.max * 0.03) else thp.max * 0.03;
    };
    if (d.u[U.q_ch] == 0 or d.f[F.q_t] <= 0) return if (mark_magic > 0) .{ .magic_bonus = mark_magic } else .{};
    const ad_ratio = 0.20 + 0.15 * @as(f32, @floatFromInt(@max(1, d.u[U.q_rk]) -| 1));
    return .{ .extra_phys = ad_ratio * st.ad, .magic_bonus = 0.25 * st.ap + mark_magic, .hit_style = .arc_slash, .instant = true, .vfx_slot = 0, .vfx_variant = h.spell.form };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    h.mp = @min(K.fury_cap, h.mp + K.fury_atk);
    const d = c.dyn(h);
    if (d.f[F.w_t] > 0 and d.f[F.w_ext] < K.w_ext) {
        const add_t = @min(1.0, K.w_ext - d.f[F.w_ext]);
        d.f[F.w_t] += add_t;
        d.f[F.w_ext] += add_t;
    }
    if (d.u[U.q_ch] > 0 and d.f[F.q_t] > 0) {
        d.u[U.q_ch] -= 1;
        if (d.u[U.q_ch] == 0) d.f[F.q_t] = 0;
        if (h.spell.form == 1) if (c.st(g, e)) |st| {
            const cleave_phys = (1.20 + 0.15 * @as(f32, @floatFromInt(@max(1, d.u[U.q_rk]) -| 1))) * st.ad;
            const cleave_mag = 0.25 * st.ap;
            const pos = c.posOf(g, e);
            const face = if (c.pos(g, e)) |ps| ps.face else c.dirTo(pos, c.posOf(g, target)).angle();
            for (c.effect.queryCone(g, e, c.teamOf(g, e), pos, face, K.q_r, K.q_cone, .{ .exclude = target }).slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = cleave_phys, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = .arc_slash, .variant = 1 });
                if (cleave_mag > 0) g.hit(.{ .src = e, .dst = dst, .amount = cleave_mag, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash, .variant = 1 });
            }
        };
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, _: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt > 0 and flags.ability and !flags.proc and !flags.basic and !tu.kind.structure()) c.addBuff(g, dst, .{ .kind = .stats, .value = K.e_mark, .time = K.e_mark_dur, .dur = K.e_mark_dur, .src = src });
}
pub fn onKill(kh: *c.comp.Hero, victim_kind: c.data.UnitKind) void {
    switch (victim_kind) {
        .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => kh.kit.dyn.perm_u +|= 1,
        else => {},
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity) void {
    if (c.hero(g, killer)) |kh| kh.kit.dyn.perm_u +|= 3;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 3 or (h.spell.form == 0 and h.mp >= K.fury_cap);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g, const e, const h = .{ ctx.g, ctx.e, ctx.h };
    const d = c.dyn(h);
    switch (ctx.slot) {
        0 => {
            d.u[U.q_ch], d.u[U.q_rk], d.f[F.q_t] = .{ 1, @max(1, ctx.spell.rank), K.q_dur };
            if (c.atk(g, e)) |at| at.cd = 0;
        },
        1 => {
            const rank = @max(1, ctx.spell.rank);
            const bonus_ad = @max(0.0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
            const pulse_dmg = (20.0 + 12.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.20 * bonus_ad) * K.w_dt;
            c.addMs(g, e, 0.30 + 0.05 * @as(f32, @floatFromInt(rank -| 1)), K.w_dur, true);
            d.u[U.w_drag] = @intFromBool(h.spell.form == 1);
            d.f[F.w_t .. F.w_dmg + 1].* = .{ K.w_dur, 0, K.w_dt - 0.05, pulse_dmg };
            d.pt[PT.w_trail] = c.posOf(g, e);
            if (h.spell.form == 1) _ = c.spawnZone(g, e, d.pt[PT.w_trail], K.w_trail_r, K.w_trail_dur, .{ .slot = 1 });
        },
        2 => {
            const rank = @max(1, ctx.spell.rank);
            const dmg = 60.0 + 40.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.40 * ctx.stats.ad + 0.90 * ctx.stats.ap;
            const p, const rad = .{ c.posOf(g, e), c.radiusOf(g, e) };
            const dir = c.dirTo(p, ctx.cursor);
            d.u[U.e_rk] = rank;
            if (h.spell.form == 0) fireEProj(g, e, p.add(dir.mul(rad)), dir, dmg, ctx.spell.def, 0) else for ([_]f32{ -0.40, -0.20, 0.0, 0.20, 0.40 }) |ang_off| {
                const fdir = c.Vec2.fromAngle(dir.angle() + ang_off);
                fireEProj(g, e, p.add(fdir.mul(rad)), fdir, dmg, ctx.spell.def, 1);
            }
        },
        3 => {
            if (h.spell.form != 0 or h.mp < K.fury_cap) return;
            toggleDragonForm(g, e, h);
            c.addBuff(g, e, .{ .kind = .unstoppable, .time = 0.65 });
            d.pt[PT.r_start] = c.posOf(g, e);
            d.f[F.r_dmg] = 150.0 + 100.0 * @as(f32, @floatFromInt(@max(1, ctx.spell.rank) -| 1)) + ctx.stats.ap;
            if (c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = K.r_r, .speed = K.r_spd, .wall_mode = .cross_if_landable, .arc_h = K.r_arc })) d.u[U.r_dash] = 1 else {
                d.u[U.r_dash] = 0;
                landDragonDescent(g, e, d);
            }
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[U.init] == 0) {
        d.u[U.init] = 1;
        if (!g.sandbox) h.mp = 0;
    }
    d.u[U.form] = h.spell.form;
    const tel_slot = h.cast.slot == 2 or h.cast.slot == 3;
    if (tel_slot) tickTelegraph(g, e, h, d) else d.u[U.tel] = 0;
    if (c.tickWindow(&d.f[F.q_t])) d.u[U.q_ch] = 0;
    if (d.f[F.w_t] > 0) {
        d.f[F.w_t] -= c.dt;
        if (h.spell.form == 1) {
            d.u[U.w_drag] = 1;
            const pos = c.posOf(g, e);
            if (pos.dist(d.pt[PT.w_trail]) >= K.w_step) {
                d.pt[PT.w_trail] = pos;
                _ = c.spawnZone(g, e, pos, K.w_trail_r, K.w_trail_dur, .{ .slot = 1 });
            }
        }
        d.f[F.w_tick] += c.dt;
        if (d.f[F.w_tick] >= K.w_dt) {
            d.f[F.w_tick] -= K.w_dt;
            pulseBurnout(g, e, h, d);
        }
        if (d.f[F.w_t] <= 0) {
            d.f[F.w_t .. F.w_dmg + 1].* = .{ 0, 0, 0, 0 };
            d.u[U.w_drag] = 0;
        }
    }
    if (d.u[U.r_dash] == 1 and (if (c.mov(g, e)) |m| m.dash_t <= 0 else true)) {
        d.u[U.r_dash] = 0;
        landDragonDescent(g, e, d);
    }
    if (h.spell.form == 1) {
        h.mp = @max(0.0, h.mp - K.fury_drain * c.dt);
        if (h.mp <= 0) toggleDragonForm(g, e, h);
    } else if (h.rank[3] > 0) h.mp = @min(K.fury_cap, h.mp + (1.0 + 0.5 * @as(f32, @floatFromInt(h.rank[3] - 1))) * c.dt);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        3 => if (ctx.h.spell.form == 0 and ctx.h.mp >= K.fury_cap) c.aiTarget(ctx, K.r_r) else false,
        2 => c.aiLead(ctx, K.e_r * 0.95, 0.2),
        1 => c.aiSelf(ctx, K.w_r_d),
        0 => c.aiTarget(ctx, ctx.st.range + 120.0),
        else => false,
    };
}
fn tickTelegraph(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, d: *c.kits.DynState) void {
    if (d.u[U.tel] != 0) return;
    d.u[U.tel] = 1;
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, h.cast.at);
    const team, const dur = .{ c.teamOf(g, e), h.cast.t + c.dt };
    if (h.cast.slot == 2 and h.spell.form == 1) {
        g.fx(pos, .{ .kind = .telegraph_cone, .dur = dur, .radius = K.e_r, .width = K.e_cone, .dir = dir.angle(), .team = team, .color = c.style.vfx_pal.flame });
        return;
    }
    const radius, const width = if (h.cast.slot == 2) .{ K.e_r, K.e_w } else .{ @min(pos.dist(h.cast.at), K.r_r), K.r_rad * 0.5 };
    g.fx(pos, .{ .kind = .telegraph_rect, .dur = dur, .radius = radius, .width = width, .dir = dir.angle(), .to = pos.add(dir.mul(radius)), .team = team, .color = c.style.vfx_pal.flame });
}
fn shyRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.shyvana);
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}
fn dragonOn(r: *c.Rig, h: *c.comp.Hero, slot: usize) void {
    h.mp = 100.0;
    toggleDragonForm(r.g, r.me, h);
    h.cd[slot] = 0;
}

test "Shyvana P: Scalemail stacks armor and MR on large monsters and hero takedowns" {
    var r = try shyRig(6550);
    defer r.deinit();
    const h, const st = .{ c.hero(r.g, r.me).?, c.st(r.g, r.me).? };
    const armor0, const mr0 = .{ st.armor, st.mr };
    const camp_mob = r.g.spawnMonster(.turtle, .{ .x = 6520, .y = 7100 }, 0, 0);
    c.hp(r.g, camp_mob).?.hp = 1.0;
    r.g.hit(.{ .src = r.me, .dst = camp_mob, .amount = 50.0, .dtype = .true_damage, .flags = .{ .basic = true } });
    r.run(0.05);
    try c.std.testing.expectEqual(@as(u16, 1), h.kit.dyn.perm_u);
    try c.std.testing.expectApproxEqAbs(armor0 + 0.3, st.armor, 0.05);
    try c.std.testing.expectApproxEqAbs(mr0 + 0.3, st.mr, 0.05);
    c.hp(r.g, r.foe).?.hp = 1.0;
    r.g.hit(.{ .src = r.me, .dst = r.foe, .amount = 50.0, .dtype = .true_damage, .flags = .{ .basic = true } });
    r.run(0.05);
    try c.std.testing.expectEqual(@as(u16, 4), h.kit.dyn.perm_u);
    try c.std.testing.expectApproxEqAbs(armor0 + 1.2, st.armor, 0.05);
    try c.std.testing.expectApproxEqAbs(mr0 + 1.2, st.mr, 0.05);
}
test "Shyvana Q: Twin Bite resets attack, deals twin hit damage, and cleaves frontal cone in Dragon form" {
    var r = try shyRig(6550);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 6640, .y = 7060 });
    r.tick();
    const h, const at = .{ c.hero(r.g, r.me).?, c.atk(r.g, r.me).? };
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.5);
    r.stop();
    const basic_dmg = hp0 - r.foeHp(r.foe);
    at.cd = 0.9;
    r.cast(0, r.foePos());
    r.run(0.05);
    const mod_h = modifyBasicAttack(r.g, r.me, h, r.foe);
    try expect(basic_dmg > 20.0 and at.cd <= 0 and h.kit.dyn.u[U.q_ch] == 1 and mod_h.instant and mod_h.vfx_slot == 0 and mod_h.vfx_variant == 0);
    const hp1 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.5);
    r.stop();
    try expect(hp1 - r.foeHp(r.foe) > basic_dmg * 1.4 and h.kit.dyn.u[U.q_ch] == 0);
    dragonOn(&r, h, 0);
    r.tick();
    r.cast(0, r.foePos());
    r.run(0.05);
    try expect(modifyBasicAttack(r.g, r.me, h, r.foe).vfx_variant == 1);
    const f2_before = r.foeHp(foe2);
    r.attack(r.foe);
    r.run(0.5);
    try expect(r.foeHp(foe2) < f2_before - 50.0);
}
test "Shyvana W: Burnout grants MS, pulses AoE fire damage, and leaves trail in Dragon form" {
    var r = try shyRig(6580);
    defer r.deinit();
    const ms0, const fhp_before = .{ c.st(r.g, r.me).?.ms, r.foeHp(r.foe) };
    r.cast(1, r.myPos());
    r.run(0.15);
    try c.std.testing.expect(c.st(r.g, r.me).?.ms > ms0 * 1.25);
    r.run(1.5);
    try c.std.testing.expect(r.foeHp(r.foe) < fhp_before - 40.0);
    dragonOn(&r, c.hero(r.g, r.me).?, 1);
    r.cast(1, r.myPos());
    r.run(0.1);
    var has_trail = false;
    for (r.g.fields.list) |f| has_trail = has_trail or (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(r.me));
    try c.std.testing.expect(has_trail);
}
test "Shyvana E: Flame Breath telegraphs, pierces and marks targets, and fires 5-fireball fan in Dragon form" {
    var r = try shyRig(6700);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 6950, .y = 7000 });
    r.tick();
    const hp0, const hp20 = .{ r.foeHp(r.foe), r.foeHp(foe2) };
    r.cast(2, .{ .x = 6950, .y = 7000 });
    r.run(0.10);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.65);
    try expect(r.foeHp(r.foe) < hp0 - 100.0 and r.foeHp(foe2) < hp20 - 100.0 and hasFlameMark(r.g, r.me, r.foe) and hasFlameMark(r.g, r.me, foe2));
    dragonOn(&r, c.hero(r.g, r.me).?, 2);
    r.cast(2, .{ .x = 6950, .y = 7000 });
    r.run(0.10);
    try expect(r.hasFx(.telegraph_cone));
    r.run(0.20);
    var n_proj: usize = 0;
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| n_proj += @intFromBool(pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_variant == 1);
    try c.std.testing.expectEqual(@as(usize, 5), n_proj);
}
test "Shyvana R: Dragon's Descent requires 100 Fury, telegraphs, transforms, dashes, and pushes enemies" {
    var r = try shyRig(6950);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    h.mp = 50.0;
    try expect(!canCast(r.g, r.me, h, 3, .{ .x = 6950, .y = 7000 }));
    h.mp = 100.0;
    const max_hp0, const range0, const fhp0, const foe_x0 = .{ c.hp(r.g, r.me).?.max, c.st(r.g, r.me).?.range, r.foeHp(r.foe), r.foePos().x };
    r.cast(3, .{ .x = 6950, .y = 7000 });
    r.run(0.08);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.7);
    try expect(h.spell.form == 1 and r.foeHp(r.foe) < fhp0 - 150.0 and r.foePos().x > foe_x0 + 40.0);
    try c.std.testing.expectApproxEqAbs(max_hp0 + 350.0, c.hp(r.g, r.me).?.max, 1.0);
    try c.std.testing.expectApproxEqAbs(range0 + 75.0, c.st(r.g, r.me).?.range, 1.0);
}

const c = @import("common.zig");

const K = .{ .heat_max = @as(f32, 150.0), .dz = @as(f32, 50.0), .oh_dur = @as(f32, 4.0), .q_rng = @as(f32, 600), .q_ha = @as(f32, 0.55), .e_rng = @as(f32, 950), .e_spd = @as(f32, 1600), .e_w = @as(f32, 45), .r_rng = @as(f32, 1700), .r_len = @as(f32, 900), .r_hw = @as(f32, 175), .r_dur = @as(f32, 4.5), .r_slow = @as(f32, 0.35), .r_cnt = @as(u8, 5), .r_stag = @as(f32, 0.09) };

pub const def: c.data.HeroDef = .{
    .name = "兰博",
    .title = "机械公敌",
    .role = "法师",
    .lore = "驾驶改装机甲的约德尔发明家，将热量推入危险区域放大纵火与铁锚威力，过热时以强力近战轰击压制对手。",
    .passive = .{ "机械猎手", "施放技能积攒热量（上限150）。50热量以上进入危险区域使Q/W/E强化50%；达到150热量过热4秒，期间禁用技能并强化普攻造成额外魔法伤害。" },
    .base = .{ .hp = 625, .mp = 150, .hp_regen = 1.6, .mp_regen = 0, .ad = 61, .armor = 36, .mr = 32, .attack_speed = 0.644, .ms = 345, .range = 125 },
    .per = .{ .hp = 105, .mp = 0, .hp_regen = 0.12, .mp_regen = 0, .ad = 3.2, .armor = 4.7, .mr = 1.55, .as_pct = 0.0185 },
    .projectile_speed = 0,
    .visual_base = .darius,
    .resource = .heat,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .riftmaker, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "纵火", .desc = "向前方锥形喷火3秒，每0.5秒造成魔法伤害与最大生命值百分比伤害；危险区域伤害提升50%", .kind = .special, .style = .arc_slash, .cd = 10, .cd_per = 1, .mana = 0, .dmg = 15, .dmg_per = 6, .ap = 0.25, .dtype = .magic, .range = K.q_rng, .radius = K.q_ha, .windup = 0, .recover = 0 },
        .{ .name = "废铁护盾", .desc = "获得护盾与移动速度加成；危险区域护盾与移速均提升50%", .kind = .special, .style = .buff_shield, .cd = 6, .mana = 0, .shield = 25, .shield_per = 30, .ap = 0.30, .ms_pct = 0.10, .buff_dur = 1.5, .windup = 0, .recover = 0 },
        .{ .name = "电能铁锚", .desc = "最多储存2发；发射带电铁锚造成魔法伤害、减速并削减魔抗；危险区域全效果提升50%", .kind = .special, .style = .bolt_magic, .cd = 0.5, .mana = 0, .dmg = 55, .dmg_per = 25, .ap = 0.50, .dtype = .magic, .range = K.e_rng, .radius = K.e_w, .speed = K.e_spd, .cc = .slow, .cc_amt = 0.15, .cc_dur = 2.0, .windup = 0.2, .recover = 0.1 },
        .{ .name = "平等者", .desc = "召唤火箭弹幕在目标路径创造持续4.5秒的灼烧区域，持续造成魔法伤害并减速35%", .kind = .special, .style = .ult_burst, .cd = 130, .cd_per = 25, .mana = 0, .dmg = 30, .dmg_per = 20, .ap = 0.0875, .dtype = .magic, .range = K.r_rng, .radius = K.r_hw, .cc = .slow, .cc_amt = K.r_slow, .cc_dur = 0.5, .windup = 0.25, .recover = 0.15 },
    },
};

fn ensureInit(h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] != 0) return;
    d.u[0] = 1;
    d.f[0] = 0;
    h.mp = 0;
    c.spellbook.initCharges(h, 2, 2, 6.0, 2);
}
fn addHeat(h: *c.comp.Hero, gain: f32) f32 {
    const d = c.dyn(h);
    d.f[0] = @min(K.heat_max, d.f[0] + gain);
    d.f[2] = 4.0;
    if (d.f[0] >= K.heat_max) d.f[1] = K.oh_dur;
    h.mp = d.f[0];
    return if (d.f[0] >= K.dz) 1.5 else 1.0;
}
fn rLineEndpoints(my_pos: c.Vec2, face: f32, cursor: c.Vec2) [2]c.Vec2 {
    const delta = cursor.sub(my_pos);
    const dist = delta.len();
    const dir = if (dist < 1e-4) c.Vec2.fromAngle(face) else delta.mul(1.0 / dist);
    return .{ (if (dist > K.r_rng) my_pos.add(dir.mul(K.r_rng)) else cursor).sub(dir.mul(K.r_len * 0.5)), dir };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).f[1] > 0) s.as_pct += 0.50;
}
pub fn manaCost(_: *const c.comp.Hero, _: u8) f32 {
    return 0;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const d = c.dynConst(h);
    if (d.f[1] > 0) return false;
    return !(slot == 2 and d.u[0] != 0 and h.spell.charges[2].charges == 0);
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[1] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (c.dynConst(h).f[1] <= 0) return .{};
    return .{ .magic_bonus = 5.0 + 2.5 * @as(f32, @floatFromInt(h.level)) + 0.25 * c.st(g, e).?.ap, .hit_style = .arc_slash };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    if (ctx.slot >= 4) return;
    ensureInit(ctx.h);
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const r_step: f32 = @floatFromInt(ctx.spell.rank -| 1);
    const mult = addHeat(ctx.h, if (ctx.slot == 3) 100.0 else 20.0);
    switch (ctx.slot) {
        0 => {
            if (c.pos(g, e)) |ps| ps.face = c.dirTo(ps.p, ctx.cursor).angle();
            d.f[3..6].* = .{ 3.0, 0.0, mult };
            d.u[1] = ctx.spell.rank;
        },
        1 => {
            c.shieldUnit(g, e, (25.0 + 30.0 * r_step + 0.30 * ctx.stats.ap + 0.04 * (if (c.hp(g, e)) |hp| hp.max else ctx.stats.hp)) * mult, 1.5);
            if (c.buf(g, e)) |b| {
                for (&b.list) |*bx| if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
                    bx.src = e;
                };
                b.add(.{ .kind = .ms, .value = (0.10 + 0.05 * r_step) * mult, .time = 1.0, .src = e });
            }
            d.f[11] = 1.0;
        },
        2 => {
            const idx: usize = if ((d.u[6] & 0x04) != 0) 1 else 0;
            d.u[6] ^= 0x04;
            d.f[6 + idx] = mult;
            d.u[2 + idx] = ctx.spell.rank;
            d.ent[idx] = c.spawnLinear(g, e, ctx.cursor, null, ctx.dmg * mult, .{ .speed = K.e_spd, .range = K.e_rng, .width = K.e_w, .dtype = .magic, .hit_style = .bolt_magic, .color = ctx.spell.def.color, .vfx_slot = 2, .vfx_variant = @intFromBool(mult > 1.0) });
        },
        3 => {
            d.f[8..11].* = .{ K.r_dur, 0.22, 30.0 + 20.0 * r_step + 0.0875 * ctx.stats.ap };
            d.pt[0..2].* = rLineEndpoints(c.posOf(g, e), c.pos(g, e).?.face, ctx.cursor);
            d.u[5] = 0;
            g.fields.clearSlot(g, e, 3);
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    ensureInit(h);
    const d = c.dyn(h);
    if (d.f[1] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) d.f[0..2].* = .{ 0, 0 };
    } else if (d.f[2] > 0) c.tickDown(&d.f[2], c.dt) else if (d.f[0] > 0) c.tickDown(&d.f[0], 10.0 * c.dt);
    h.mp = d.f[0];
    c.tickDown(&d.f[11], c.dt);
    d.u[7] = @intFromBool(d.f[0] >= K.dz);
    d.u[4] = if (if (c.hp(g, e)) |hp| hp.shield > 0 else false) 4 else 0;
    const my_pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    if (h.cast.slot == 2 or h.cast.slot == 3) {
        const bit: u8 = if (h.cast.slot == 2) 0x01 else 0x02;
        if ((d.u[6] & bit) == 0) {
            d.u[6] = (d.u[6] & 0x04) | bit;
            const r_line: [2]c.Vec2 = if (h.cast.slot == 3) rLineEndpoints(my_pos, if (c.pos(g, e)) |ps| ps.face else 0, h.cast.at) else .{ my_pos, c.dirTo(my_pos, h.cast.at) };
            const len = if (h.cast.slot == 2) K.e_rng else K.r_len;
            g.fx(r_line[0], .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = len, .width = if (h.cast.slot == 2) K.e_w else K.r_hw, .dir = r_line[1].angle(), .to = r_line[0].add(r_line[1].mul(len)), .team = team, .color = if (h.cast.slot == 2) c.style.vfx_pal.ice else c.style.vfx_pal.flame });
        }
    } else d.u[6] &= ~@as(u8, 0x03);
    if (d.f[3] > 0) {
        c.tickDown(&d.f[3], c.dt);
        d.f[4] -= c.dt;
        if (d.f[4] <= 0) {
            d.f[4] += 0.5;
            if (c.pos(g, e)) |pos| {
                const rank = @max(@as(u8, 1), d.u[1]);
                const base_dmg = ([5]f32{ 15, 21, 25, 33, 40 })[c.rankIdx(rank, 5)] + 0.25 * c.st(g, e).?.ap;
                const mult = if (d.f[5] > 0) d.f[5] else 1.0;
                for (c.effect.queryCone(g, e, team, pos.p, pos.face, K.q_rng, K.q_ha, .{}).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = (base_dmg + (0.015 + 0.00125 * @as(f32, @floatFromInt(rank - 1))) * (if (c.hp(g, dst)) |hp| hp.max else 0)) * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
                g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = K.q_rng, .a = &def.abilities[0], .src = e, .variant = @intFromBool(mult > 1.0) } });
            }
        }
    }
    if (d.f[8] > 0) {
        const start = d.pt[0];
        const dir = d.pt[1];
        const elapsed = K.r_dur - d.f[8];
        var launched: u8 = d.u[5] & 0x0F;
        var landed: u8 = (d.u[5] >> 4) & 0x0F;
        while (launched < K.r_cnt and elapsed + 1e-4 >= @as(f32, @floatFromInt(launched)) * K.r_stag) : (launched += 1) {
            const seg_p = start.add(dir.mul(75.0 + @as(f32, @floatFromInt(launched)) * 187.5));
            g.fx(seg_p, .{ .kind = .sky_drop, .dur = 0.28, .radius = 110.0, .color = c.style.vfx_pal.flame, .dir = dir.angle(), .to = seg_p.sub(dir.mul(140.0)), .team = team, .up = 14.0 });
        }
        while (landed < K.r_cnt and elapsed + 1e-4 >= @as(f32, @floatFromInt(landed)) * K.r_stag + 0.22) : (landed += 1) {
            if (landed == 2) if (c.spawnZone(g, e, start, K.r_hw, @max(0.5, d.f[8]), .{ .slot = 3 })) |fl| {
                fl.shape = .segment;
                fl.p2 = start.add(dir.mul(K.r_len));
                fl.half_width = K.r_hw;
                fl.dir = dir.angle();
            };
            g.emit(.{ .area = .{ .p = start.add(dir.mul(75.0 + @as(f32, @floatFromInt(landed)) * 187.5)), .dir = dir.angle(), .radius = K.r_hw, .a = &def.abilities[3], .src = e, .variant = 0 } });
        }
        d.u[5] = (landed << 4) | launched;
        c.tickDown(&d.f[8], c.dt);
        d.f[9] -= c.dt;
        if (d.f[9] <= 0) {
            d.f[9] += 0.25;
            for (c.effect.queryRect(g, e, team, start, dir.angle(), K.r_len, K.r_hw, .{}).slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = d.f[10], .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
                _ = c.applyCc(g, e, dst, .slow, 0.5, K.r_slow);
            }
        }
    }
    for (0..2) |i| if (!d.ent[i].isNone() and g.w.get(d.ent[i], .proj) == null) {
        d.ent[i] = .none;
    };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or dealt <= 0) return;
    const d = c.dyn(h);
    for (0..2) |i| {
        const pe = d.ent[i];
        if (pe.isNone() or c.posOf(g, pe).dist(c.posOf(g, dst)) > 155) continue;
        const r_step: f32 = @floatFromInt(@max(@as(u8, 1), d.u[2 + i]) - 1);
        const mult = if (d.f[6 + i] > 0) d.f[6 + i] else 1.0;
        _ = c.applyCc(g, src, dst, .slow, 2.0, (0.15 + 0.05 * r_step) * mult);
        if (c.buf(g, dst)) |tb| {
            for (&tb.list) |*b| if (b.kind == .stats and b.src.eql(src)) {
                b.* = .{};
            };
            tb.settle();
            const shred_amt = (if (c.st(g, dst)) |ts| @max(0.0, ts.mr) else 0) * (0.10 + 0.02 * r_step) * mult;
            if (shred_amt > 0) tb.add(.{ .kind = .stats, .time = 4.0, .stats = .{ .mr = -shred_amt }, .src = src });
        }
        d.ent[i] = .none;
        break;
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    if (d.f[1] > 0) return false;
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85 or ctx.dist <= 900) c.aiLead(ctx, K.r_rng * 0.94, 0.25) else false,
        2 => (d.u[0] == 0 or ctx.h.spell.charges[2].charges > 0) and c.aiLead(ctx, K.e_rng * 0.92, 0.2),
        0 => c.aiLead(ctx, K.q_rng * 0.92, 0.15),
        1 => if (my_hp.hp < my_hp.max * 0.9 or ctx.dist > ctx.st.range + 80 or d.f[0] < 130) c.aiSelf(ctx, 650) else false,
        else => false,
    };
}

fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn exp(ok: bool) !void {
    return c.std.testing.expect(ok);
}

test "Rumble heat Danger Zone empowers Q/W and 150 heat triggers Overheat" {
    var r = try c.Rig.init(.rumble);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    r.foeAt(r.myPos().x + 300, r.myPos().y);
    try c.std.testing.expectApproxEqAbs(@as(f32, 0), h.mp, 0.1);
    go(&r, 1, r.myPos(), 0.25);
    const shield_n = c.hp(r.g, r.me).?.shield;
    try exp(shield_n > 0 and h.mp >= 15);
    go(&r, 2, r.foePos(), 0.6);
    go(&r, 2, r.foePos(), 0.4);
    try exp(h.mp >= 50);
    r.run(3.5);
    go(&r, 0, r.foePos(), 2.7);
    go(&r, 1, r.myPos(), 0.35);
    try exp(c.hp(r.g, r.me).?.shield > shield_n * 1.4);
    go(&r, 3, r.foePos(), 0.5);
    try exp(c.dynConst(h).f[1] > 0 and !canCast(r.g, r.me, h, 0, null) and empoweredAttack(r.g, r.me, h) and modifyBasicAttack(r.g, r.me, h, r.foe).magic_bonus > 20);
}
test "Rumble Q cone burns and E dual charges slow and shred MR" {
    var r = try c.Rig.init(.rumble);
    defer r.deinit();
    r.foeAt(r.myPos().x + 400, r.myPos().y);
    const mr0 = c.st(r.g, r.foe).?.mr;
    const hp0 = r.foeHp(r.foe);
    go(&r, 2, r.foePos(), 0.55);
    r.g.w.flush();
    try exp(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .slow) and c.st(r.g, r.foe).?.mr < mr0);
    r.run(0.2);
    go(&r, 2, r.foePos(), 0.45);
    const hp_q = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 2.0);
    try exp(r.foeHp(r.foe) < hp_q);
}
test "Rumble R Equalizer creates sustained burning and slowing path" {
    var r = try c.Rig.init(.rumble);
    defer r.deinit();
    const target_pos = r.myPos().add(.{ .x = 800, .y = 800 });
    r.foeAt(target_pos.x, target_pos.y);
    const hp0 = r.foeHp(r.foe);
    r.cast(3, target_pos);
    r.tick();
    try exp(r.hasFx(.telegraph_rect));
    var area_count: u8 = 0;
    var saw_drop = false;
    for (0..60) |_| {
        r.g.events.clearRetainingCapacity();
        r.tick();
        if (r.hasFx(.sky_drop)) saw_drop = true;
        for (r.g.events.items) |ev| if (ev == .area and ev.area.src.eql(r.me)) {
            area_count += 1;
        };
    }
    var slot3_n: u8 = 0;
    var has_seg = false;
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == 3) {
        slot3_n += 1;
        if (f.shape == .segment) has_seg = true;
    };
    try exp(saw_drop and area_count == K.r_cnt and slot3_n == 1 and has_seg and r.foeHp(r.foe) < hp0 - 100 and r.hasBuff(r.foe, .slow));
}
test "Rumble E emits telegraph_rect and tags projectile VFX slot and hit style" {
    var r = try c.Rig.init(.rumble);
    defer r.deinit();
    r.foeAt(r.myPos().x + 500, r.myPos().y);
    r.cast(2, r.foePos());
    r.tick();
    try exp(r.hasFx(.telegraph_rect));
    r.run(0.25);
    var pq = r.g.w.query(&.{.proj});
    try exp(while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 2 and pr.get(.proj).hit_style == .bolt_magic) break true;
    } else false);
}

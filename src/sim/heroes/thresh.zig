const c = @import("common.zig");

const K = .{ .q_st = @as(usize, 4), .r_seq = @as(usize, 5), .cast_fx = @as(usize, 6), .w_fly = @as(usize, 7), .q_idle = @as(u8, 0), .q_fly = @as(u8, 1), .q_teth = @as(u8, 2), .q_leap = @as(u8, 3), .t_soul = @as(u8, 71), .t_q = @as(u8, 72), .t_w = @as(u8, 73), .t_box = @as(u8, 74), .t_leap = @as(u8, 75), .t_wpull = @as(u8, 76), .q_spd = @as(f32, 1900), .q_w = @as(f32, 70), .q_stun = @as(f32, 1.5), .q_mark = @as(f32, 72.0), .w_r = @as(f32, 300), .w_dur = @as(f32, 6.0), .w_sh_dur = @as(f32, 4.0), .e_sec = @as(f32, 10.0), .e_len = @as(f32, 775), .e_hw = @as(f32, 110), .r_r = @as(f32, 460), .r_dur = @as(f32, 5.0) };

pub const def: c.data.HeroDef = .{
    .name = "锤石",
    .title = "魂锁典狱官",
    .role = "辅助",
    .lore = "生前冷酷无情的典狱官，如今以锁链与魂灯收割并囚禁亡魂。",
    .passive = .{ "诅咒", "周围死亡的敌方英雄、大型小兵和大型野怪会掉落持续8秒的灵魂。自动收集后每层永久提供1点法术强度与1点护甲；护甲不随等级成长。" },
    .base = .{ .hp = 600, .mp = 274, .hp_regen = 1.4, .mp_regen = 1.2, .ad = 56, .ap = 0, .armor = 33, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 450 },
    .per = .{ .hp = 115, .mp = 44, .hp_regen = 0.11, .mp_regen = 0.16, .ad = 2.2, .armor = 0, .mr = 1.3, .as_pct = 0.035 },
    .projectile_speed = 1800,
    .visual_base = .camille,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .ionian_boots, .jaksho, .thornmail, .unending_despair, .spirit_visage, .heartsteel },
    .abilities = .{
        .{ .name = "死亡判决", .desc = "蓄力投出镰刀，命中首个敌人造成100/150/200/250/300(+90%法强)魔法伤害、眩晕1.5秒与击飞0.4秒，并返还2秒冷却。可再次激活冲向目标。", .kind = .special, .style = .camille_q, .cd = 19, .cd_per = 2.5, .mana = 70, .dmg = 100, .dmg_per = 50, .ap = 0.90, .dtype = .magic, .range = 1100, .radius = K.q_w, .speed = K.q_spd, .windup = 0.50, .recover = 0.10, .cc = .stun, .cc_dur = K.q_stun },
        .{ .name = "魂引之灯", .desc = "投出持续6秒的灯笼，为范围内首个友军提供50/70/90/110/130(+2×灵魂)护盾；友军接近灯笼可向锤石位移，过远则灯笼返回。", .kind = .special, .style = .buff_shield, .cd = 21, .cd_per = 1.0, .mana = 50, .range = 950, .radius = K.w_r, .windup = 0.15, .recover = 0.05, .shield = 50, .shield_per = 20, .buff_dur = K.w_sh_dur },
        .{ .name = "厄运钟摆", .desc = "被动：随脱战时间蓄能（10秒满），普攻附带额外魔法伤害。主动：挥舞锁链击退并减速敌人20/25/30/35/40%，可打断引导。", .kind = .special, .style = .camille_e, .cd = 13, .cd_per = 0.75, .mana = 60, .dmg = 75, .dmg_per = 45, .ap = 0.70, .dtype = .magic, .range = 525, .radius = 220, .windup = 0.25, .recover = 0.10, .cc = .slow, .cc_amt = 0.20, .cc_dur = 1.0 },
        .{ .name = "幽魂监牢", .desc = "在自身周围生成持续5秒的五边形幽魂墙壁。敌方首次触墙受250/400/550(+100%法强)魔法伤害与99%减速，后续触墙仅受50%减速。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 250, .dmg_per = 150, .ap = 1.00, .dtype = .magic, .range = K.r_r, .radius = K.r_r, .windup = 0.45, .recover = 0.10, .cc = .slow, .cc_amt = 0.99, .cc_dur = 2.0 },
    },
};

fn u16At(h: *const c.comp.Hero, lo: usize) u16 {
    return c.std.mem.readInt(u16, c.dynConst(h).u[lo..][0..2], .little);
}
fn setU16(h: *c.comp.Hero, lo: usize, val: u16) void {
    c.std.mem.writeInt(u16, c.dyn(h).u[lo..][0..2], val, .little);
}
fn resetQ(h: *c.comp.Hero) void {
    c.dyn(h).u[K.q_st] = K.q_idle;
    c.dyn(h).ent[0] = .none;
}
fn syncHookCd(h: *c.comp.Hero, f: c.field.Field) void {
    h.cd[0] = @max(0.0, f.heal - (f.dur - f.left));
    h.cd_max[0] = @max(1.0, f.half_width);
}
fn spawnSlotTether(g: *c.Game, e: c.Entity, dst: c.Entity, team: u8, anchor: c.Vec2, max_d: f32, dur: f32, slot: u8, tag: u8) ?*c.field.Field {
    const idx = g.fields.allocSlot() orelse return null;
    g.fields.list[idx] = .{ .kind = .tether, .owner = e, .target = dst, .team = team, .p = anchor, .radius = max_d, .left = dur, .dur = dur, .follow_owner = true, .resolve_pull = false, .slot = slot, .tag = tag };
    return &g.fields.list[idx];
}
fn dropsSoul(k: c.data.UnitKind) bool {
    return k == .hero or k == .siege or k == .blue_buff or k == .red_buff or k == .wolf_big or k == .turtle or k == .hen_big or k == .bug_big or k == .dragon or k == .baron;
}
fn findActiveFieldIdx(g: *const c.Game, owner: c.Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| if ((f.kind == .ground_zone or f.kind == .tether) and f.left > 0 and f.owner.eql(owner) and f.tag == tag) return i;
    return null;
}
fn applyLanternShield(g: *c.Game, thresh: c.Entity, dst: c.Entity, amount: f32) void {
    if (amount <= 0 or g.aliveUnit(dst) == null) return;
    const b = c.buf(g, dst) orelse return;
    b.add(.{ .kind = .shield, .value = amount * (if (c.hero(g, dst)) |dh| c.items.shieldAmp(dh) else 1.0), .time = K.w_sh_dur, .src = thresh });
    if (c.hp(g, dst)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| total += if (x.kind == .shield and x.value > 0 and x.time > 0) x.value else 0;
        hp.shield = total;
    }
}
fn tryShieldLantern(g: *c.Game, e: c.Entity, team: u8, f: *c.field.Field) void {
    if (f.intercepted != 0) return;
    var ally: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const d = r.get(.pos).p.dist(f.p);
        if (!r.e.eql(e) and r.get(.unit).alive and r.get(.unit).team == team and d <= K.w_r and d < best_d) {
            best_d = d;
            ally = r.e;
        }
    }
    const dst = if (!ally.isNone()) ally else if (c.posOf(g, e).dist(f.p) <= K.w_r) e else return;
    applyLanternShield(g, e, dst, f.heal);
    f.intercepted = 1;
}
fn landLantern(g: *c.Game, e: c.Entity, team: u8, dest: c.Vec2, shield_amt: f32) void {
    g.fields.clearSlot(g, e, 1);
    if (c.spawnZone(g, e, dest, K.w_r, K.w_dur, .{ .slot = 1, .tag = K.t_w })) |f| {
        f.heal = shield_amt;
        tryShieldLantern(g, e, team, f);
    }
    g.emit(.{ .area = .{ .p = dest, .dir = c.dirTo(c.posOf(g, e), dest).angle(), .radius = K.w_r, .a = &def.abilities[1], .src = e } });
}
fn markerBuff(g: *const c.Game, dst: c.Entity, owner: c.Entity, val: f32, clear: bool) bool {
    if (dst.isNone()) return false;
    const b = c.buf(g, dst) orelse return false;
    var changed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(owner) and @abs(x.value - val) < 0.25) {
        if (!clear) {
            if (x.time > 0) return true;
        } else {
            x.* = .{};
            changed = true;
        }
    };
    if (changed) b.settle();
    return false;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const souls: f32 = @floatFromInt(u16At(h, 0));
    s.ap += souls;
    s.armor += souls;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4 or (slot == 0 and c.dynConst(h).u[K.q_st] == K.q_teth)) return 0;
    return c.manaLinear(h.rank[slot], ([4]f32{ 70, 50, 60, 100 })[slot], ([4]f32{ 0, 5, 5, 0 })[slot]);
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.rank[2] >= 1 and @as(f32, @floatFromInt(u16At(h, 2))) * c.dt >= K.e_sec;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (h.rank[2] == 0) return .{};
    const st = c.st(g, e) orelse return .{};
    return .{ .magic_bonus = @as(f32, @floatFromInt(u16At(h, 0))) * 1.5 + st.ad * (0.80 + 0.30 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5)))) * @min(1.0, @as(f32, @floatFromInt(u16At(h, 2))) * c.dt / K.e_sec), .hit_style = .camille_e };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    if (c.hero(g, e)) |h| setU16(h, 2, 0);
}
pub fn onKill(g: *c.Game, killer: c.Entity, _: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (!dropsSoul(victim_kind)) return;
    const u = c.unit(g, killer) orelse return;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.tag == K.t_soul and f.owner.eql(killer) and f.target.eql(victim)) return;
    if (g.fields.allocSlot()) |fi| g.fields.list[fi] = .{ .kind = .ground_zone, .owner = killer, .target = victim, .team = u.team, .p = c.posOf(g, victim), .radius = 35, .left = 8.0, .dur = 8.0, .tag = K.t_soul };
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    _ = markerBuff(g, d.ent[0], e, K.q_mark, true);
    resetQ(h);
    d.u[K.cast_fx..8].* = .{ 0, 0 };
    d.ent[1] = .none;
    for ([3]u8{ 0, 1, 3 }) |s| g.fields.clearSlot(g, e, s);
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (slot == 0 and c.dynConst(h).u[K.q_st] == K.q_teth) return if (findActiveFieldIdx(g, e, K.t_q)) |idx| g.aliveUnit(g.fields.list[idx].target) != null else false;
    return true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 0 or d.u[K.q_st] != K.q_teth) return false;
    if (findActiveFieldIdx(g, e, K.t_q)) |idx| {
        const f = g.fields.list[idx];
        if (g.aliveUnit(f.target) != null) {
            const my_pos = c.posOf(g, e);
            const tpos = c.posOf(g, f.target);
            const dash_range = tpos.dist(my_pos) + 40;
            _ = c.dashUnit(g, e, .{ .cursor = tpos, .range = dash_range, .speed = 1800, .wall_mode = .free });
            c.displaceUnit(g, f.target, my_pos, -120);
            syncHookCd(h, f);
            g.fields.clearSlot(g, e, 0);
            d.u[K.q_st] = K.q_leap;
            d.ent[0] = f.target;
            if (c.unit(g, e)) |u| _ = spawnSlotTether(g, e, f.target, u.team, my_pos, 1600, @max(0.12, dash_range / 1800), 0, K.t_leap);
            g.emit(.{ .area = .{ .p = my_pos, .dir = tpos.sub(my_pos).angle(), .radius = 110, .a = &def.abilities[0], .src = e, .variant = 1 } });
            return true;
        }
        g.fields.list[idx] = .{};
    }
    d.u[K.q_st] = K.q_idle;
    return false;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (!flags.ability or flags.proc or dst.eql(src) or tu.kind.structure() or d.u[K.q_st] != K.q_fly or d.ent[0].isNone()) return;
    if (!for (g.w.dead.items) |de| {
        if (de.eql(d.ent[0])) break true;
    } else false) return;
    const db = c.buf(g, dst) orelse return;
    if (!db.has(.stun)) return;
    const u = c.unit(g, src) orelse return;
    const my_pos = c.posOf(g, src);
    _ = c.applyCc(g, src, dst, .knockup, 0.4, 0);
    c.displaceUnit(g, dst, my_pos, -80);
    d.ent[0] = .none;
    if (g.aliveUnit(dst) != null and c.hp(g, dst).?.hp > 0) if (spawnSlotTether(g, src, dst, u.team, my_pos, 1450, K.q_stun + 0.1, 0, K.t_q)) |tf| {
        tf.heal = @max(0.0, h.cd[0] - 2.0);
        tf.half_width = h.cd_max[0];
        db.add(.{ .kind = .stats, .value = K.q_mark, .time = K.q_stun + 0.1, .src = src, .stats = .{} });
        d.u[K.q_st] = K.q_teth;
        d.ent[0] = dst;
        h.cd[0] = 0;
        return;
    };
    h.cd[0] = @max(0.0, h.cd[0] - 2.0);
    d.u[K.q_st] = K.q_idle;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const my_pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            d.u[K.q_st] = K.q_fly;
            d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &def.abilities[0], ctx.dmg, .{ .speed = K.q_spd, .range = ctx.spell.def.range, .width = K.q_w, .pierce = false, .color = ctx.spell.def.color, .size = 43.5 });
        },
        1 => {
            if (d.u[K.w_fly] == 1 and !d.ent[1].isNone()) ctx.g.w.kill(d.ent[1]);
            d.u[K.w_fly] = 0;
            d.ent[1] = .none;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            const dest = ctx.g.nav.snap(my_pos.add(c.dirTo(my_pos, ctx.cursor).mul(@min(ctx.spell.def.range, ctx.cursor.sub(my_pos).len()))));
            const shield_amt = c.manaLinear(ctx.spell.rank, 50.0, 20.0) + 2.0 * @as(f32, @floatFromInt(u16At(ctx.h, 0)));
            const dist = dest.dist(my_pos);
            if (dist >= 35.0) {
                d.u[K.w_fly] = 1;
                d.pt[0] = dest;
                d.f[0] = shield_amt;
                d.ent[1] = c.spawnLinear(ctx.g, ctx.e, dest, ctx.spell.def, 0, .{ .start = my_pos, .dir = c.dirTo(my_pos, dest), .speed = 1750, .range = dist, .width = 40, .dtype = .magic, .size = 32, .blockable = false, .reflectable = false, .arc_h = 2.1, .no_collide = true });
            } else landLantern(ctx.g, ctx.e, u.team, dest, shield_amt);
        },
        2 => {
            const dir = c.dirTo(my_pos, ctx.cursor);
            const start = my_pos.sub(dir.mul(250));
            const slow_amt = c.manaLinear(ctx.spell.rank, 0.20, 0.05);
            for (c.effect.queryRect(ctx.g, ctx.e, u.team, start, dir.angle(), K.e_len, K.e_hw, .{}).slice()) |dst| {
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.applyCc(ctx.g, ctx.e, dst, .slow, 1.0, slow_amt);
                _ = c.applyCc(ctx.g, ctx.e, dst, .knockup, 0.25, 0);
                if (c.hero(ctx.g, dst)) |dh| {
                    dh.kit.dyn.channel.active = false;
                    dh.recall = 0;
                }
                c.displaceUnit(ctx.g, dst, c.posOf(ctx.g, dst).sub(dir.mul(200)), 200);
            }
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = start, .dir = dir, .speed = 2450, .range = K.e_len, .width = K.e_hw, .size = 64, .blockable = false, .reflectable = false, .no_collide = true });
            ctx.g.emit(.{ .area = .{ .p = start, .dir = dir.angle(), .radius = K.e_hw, .a = ctx.spell.def, .src = ctx.e } });
        },
        3 => {
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            d.u[K.r_seq] = if (d.u[K.r_seq] >= 250) 1 else d.u[K.r_seq] + 1;
            const step = 2.0 * c.std.math.pi / 5.0;
            const base = (if (c.pos(ctx.g, ctx.e)) |p| p.face else 0.0) - c.std.math.pi * 0.5;
            for (0..5) |i| if (ctx.g.fields.allocSlot()) |fi| {
                ctx.g.fields.list[fi] = .{ .kind = .ground_zone, .shape = .segment, .owner = ctx.e, .team = u.team, .p = my_pos.add(c.Vec2.fromAngle(base + @as(f32, @floatFromInt(i)) * step).mul(K.r_r)), .p2 = my_pos.add(c.Vec2.fromAngle(base + @as(f32, @floatFromInt((i + 1) % 5)) * step).mul(K.r_r)), .radius = 35, .half_width = 35, .left = K.r_dur, .dur = K.r_dur, .slot = 3, .tag = K.t_box, .heal = ctx.dmg, .reflect_mult = 900.0 + @as(f32, @floatFromInt(d.u[K.r_seq])) };
            };
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.aliveUnit(e) orelse return;
    const my_pos = c.posOf(g, e);
    if (h.rank[2] > 0) setU16(h, 2, @min(@as(u16, @intFromFloat(@min(65535.0, @ceil(K.e_sec / c.dt)))), u16At(h, 2) +| 1));
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (d.u[K.cast_fx] != h.cast.slot + 1) {
            d.u[K.cast_fx] = h.cast.slot + 1;
            const dir = c.dirTo(my_pos, h.cast.at);
            if (h.cast.slot == 3) g.fx(my_pos, .{ .kind = .telegraph_ring, .dur = h.cast.t, .radius = K.r_r, .team = u.team, .color = c.style.vfx_pal.spectral }) else if (h.cast.slot == 0 or h.cast.slot == 2) {
                const flay = h.cast.slot == 2;
                const org = if (flay) my_pos.sub(dir.mul(250)) else my_pos;
                const len = if (flay) K.e_len else c.abilityOf(h, 0).range;
                g.fx(org, .{ .kind = .telegraph_rect, .dur = h.cast.t, .radius = len, .width = if (flay) K.e_hw else K.q_w, .dir = dir.angle(), .to = org.add(dir.mul(len)), .team = u.team, .color = c.style.vfx_pal.spectral });
            }
        }
    } else d.u[K.cast_fx] = 0;
    var uq = g.w.query(&.{ .unit, .pos, .health });
    while (uq.next()) |r| if (!r.get(.unit).alive and r.get(.unit).team != u.team and dropsSoul(r.get(.unit).kind) and r.get(.pos).p.dist(my_pos) <= 1900 and (r.get(.unit).kind != .hero or g.time - r.get(.health).last_hit <= c.dt * 0.6)) onKill(g, e, h, r.e, r.get(.unit).kind);
    if (d.u[K.q_st] == K.q_fly and (d.ent[0].isNone() or g.w.get(d.ent[0], .proj) == null)) resetQ(h) else if (d.u[K.q_st] == K.q_leap) {
        if (!(if (c.mov(g, e)) |m| m.dash_t > 0 else false) or g.aliveUnit(d.ent[0]) == null or c.posOf(g, d.ent[0]).dist(my_pos) <= 130.0) {
            _ = markerBuff(g, d.ent[0], e, K.q_mark, true);
            g.fields.clearSlot(g, e, 0);
            resetQ(h);
        }
    }
    if (d.u[K.w_fly] == 1 and (d.ent[1].isNone() or g.w.get(d.ent[1], .proj) == null)) {
        d.u[K.w_fly] = 0;
        d.ent[1] = .none;
        landLantern(g, e, u.team, d.pt[0], d.f[0]);
    }
    const lantern_pos: ?c.Vec2 = if (findActiveFieldIdx(g, e, K.t_w)) |li| g.fields.list[li].p else null;
    for (&g.fields.list) |*f| {
        if ((f.kind != .ground_zone and f.kind != .tether) or f.left <= 0 or !f.owner.eql(e)) continue;
        switch (f.tag) {
            K.t_soul => if (f.p.dist(my_pos) <= 250 or (if (lantern_pos) |lp| f.p.dist(lp) <= K.w_r else false)) {
                setU16(h, 0, u16At(h, 0) +| 1);
                g.fx(f.p, .{ .kind = .burst, .dur = 0.25, .radius = 55, .color = c.style.vfx_pal.spectral });
                f.* = .{};
            },
            K.t_q => if (g.aliveUnit(f.target) == null or c.posOf(g, f.target).dist(my_pos) > 1450 or f.left <= 0.1 + c.dt * 1.5) {
                syncHookCd(h, f.*);
                _ = markerBuff(g, f.target, e, K.q_mark, true);
                resetQ(h);
                f.* = .{};
            } else {
                h.cd[0] = 0;
                f.tick_acc += c.dt;
                if (f.tick_acc >= 0.45) {
                    f.tick_acc -= 0.45;
                    c.displaceUnit(g, f.target, my_pos, -45);
                }
            },
            K.t_w => if (f.p.dist(my_pos) > 1500) {
                f.* = .{};
            } else {
                tryShieldLantern(g, e, u.team, f);
                if (f.dur - f.left >= 0.22 and my_pos.dist(f.p) > 320) {
                    var hq = g.w.query(&.{ .hero, .unit, .pos, .health });
                    while (hq.next()) |hr| {
                        const hp_pos = hr.get(.pos).p;
                        if (!hr.get(.unit).alive or hr.get(.unit).team != u.team or hr.e.eql(e) or hp_pos.dist(f.p) > 175) continue;
                        if (hr.get(.health).hp < hr.get(.health).max * 0.65 or (if (c.buf(g, hr.e)) |b| c.effect.blocksMove(b) or b.has(.slow) else false) or my_pos.dist(hp_pos) > 450) {
                            const pull_dist = my_pos.dist(hp_pos);
                            _ = c.dashUnit(g, hr.e, .{ .cursor = my_pos, .range = pull_dist, .speed = 1600, .wall_mode = .free });
                            _ = spawnSlotTether(g, e, hr.e, u.team, f.p, 1600, @max(0.12, pull_dist / 1600), 1, K.t_wpull);
                            applyLanternShield(g, e, hr.e, f.heal);
                            applyLanternShield(g, e, e, f.heal);
                            g.emit(.{ .area = .{ .p = f.p, .dir = my_pos.sub(f.p).angle(), .radius = 175, .a = &def.abilities[1], .src = e, .variant = 1 } });
                            f.* = .{};
                            break;
                        }
                    }
                }
            },
            K.t_box => {
                var eq = g.w.query(&.{ .unit, .pos, .health });
                while (eq.next()) |er| {
                    const eu = er.get(.unit);
                    const ep = er.get(.pos).p;
                    if (eu.kind.structure() or !g.targetable(er.e, u.team) or c.kits.realmIsolated(g, e, er.e) or c.Vec2.segDist(ep, f.p, f.p2) > eu.radius + f.half_width) continue;
                    if (markerBuff(g, er.e, e, f.reflect_mult, false)) _ = c.applyCc(g, e, er.e, .slow, 2.0, 0.50) else {
                        g.hit(.{ .src = e, .dst = er.e, .amount = f.heal, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
                        _ = c.applyCc(g, e, er.e, .slow, 2.0, 0.99);
                        c.addBuff(g, er.e, .{ .kind = .stats, .value = f.reflect_mult, .time = K.r_dur, .src = e, .stats = .{} });
                    }
                    g.emit(.{ .area = .{ .p = ep, .dir = f.p2.sub(f.p).angle(), .radius = 120, .a = &def.abilities[3], .src = e } });
                    f.* = .{};
                    break;
                }
            },
            else => {},
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    if (ctx.slot == 1) {
        const ally = c.nearestAlly(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), ctx.p, ctx.a.range, false);
        if (!ally.isNone()) return if (c.hp(ctx.g, ally)) |ahp| ahp.hp < ahp.max * 0.85 and ctx.cast(c.posOf(ctx.g, ally)) else false;
        return my_hp.hp < my_hp.max * 0.6 and ctx.cast(ctx.p);
    }
    return switch (ctx.slot) {
        0 => if (c.dynConst(ctx.h).u[K.q_st] == K.q_teth) (ctx.dist > 280 and (ctx.ehp.hp < ctx.ehp.max * 0.65 or my_hp.hp > my_hp.max * 0.5) and ctx.cast(ctx.tp)) else c.aiLead(ctx, ctx.a.range * 0.92, 0.22),
        2 => c.aiCast(ctx, ctx.a.range * 0.90, ctx.p.add(ctx.p.sub(ctx.tp))),
        3 => (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.65) and c.aiSelf(ctx, ctx.a.range * 0.90),
        else => false,
    };
}

const t = c.std.testing;
fn prep(r: *c.Rig, mx: f32, fx: f32) void {
    r.stop();
    r.meAt(mx, 7000);
    r.foeAt(fx, 7000);
    r.run(0.05);
    r.fullMp();
}
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) f32 {
    const hp0 = r.foeHp(r.foe);
    r.cast(slot, at);
    r.run(sec);
    return hp0;
}
test "thresh passive souls grant ap and armor without armor growth" {
    var r = try c.Rig.init(.thresh);
    defer r.deinit();
    r.maxFoe();
    prep(&r, 6400, 8400);
    try t.expectEqual(@as(f32, 0), def.per.armor);
    const st0 = c.st(r.g, r.me).?.*;
    try t.expect(st0.armor < 40);
    const creep = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6500, .y = 7000 }, .prev = .{ .x = 6500, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .siege, .team = 1, .radius = 55.7, .gold = 60, .xp = 120 }, .health = c.comp.Health{ .hp = 10, .max = 1000 }, .stats = c.data.Stats{ .hp = 1000 }, .buffs = c.comp.Buffs{} });
    r.tick();
    r.g.hit(.{ .src = r.me, .dst = creep, .amount = 500, .dtype = .true_damage, .flags = .{ .basic = true } });
    r.run(0.25);
    try t.expect(c.st(r.g, r.me).?.armor >= st0.armor + 1.0 and c.st(r.g, r.me).?.ap >= st0.ap + 1.0);
}
test "thresh Q hooks, refunds cd, and recasts Deathly Leap" {
    var r = try c.Rig.init(.thresh);
    defer r.deinit();
    r.maxFoe();
    prep(&r, 6400, 6900);
    const h = c.hero(r.g, r.me).?;
    const foe_hp0 = castRun(&r, 0, .{ .x = 6900, .y = 7000 }, 0.10);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.80);
    try t.expect(r.foeHp(r.foe) < foe_hp0 and r.hasBuff(r.foe, .stun) and markerBuff(r.g, r.foe, r.me, K.q_mark, false) and c.dynConst(h).u[K.q_st] == K.q_teth);
    const f = r.g.fields.list[findActiveFieldIdx(r.g, r.me, K.t_q).?];
    try t.expect(f.kind == .tether and f.slot == 0);
    _ = castRun(&r, 0, .{ .x = 6900, .y = 7000 }, 0.45);
    try t.expect(r.myPos().dist(r.foePos()) < 260 and c.dynConst(h).u[K.q_st] == K.q_idle and !markerBuff(r.g, r.foe, r.me, K.q_mark, false) and h.cd[0] > 0);
}
test "thresh W shields ally and pulls injured ally, E flays, R walls deal first-hit damage" {
    var r = try c.Rig.init(.thresh);
    defer r.deinit();
    r.maxFoe();
    r.g.teleport(r.ally, .{ .x = 6500, .y = 7000 });
    prep(&r, 6000, 7600);
    const h = c.hero(r.g, r.me).?;
    const ahp = c.hp(r.g, r.ally).?;
    ahp.hp = ahp.max * 0.4;
    _ = castRun(&r, 1, .{ .x = 6500, .y = 7000 }, 0.25);
    try t.expectEqual(@as(u8, 1), c.dynConst(h).u[K.w_fly]);
    r.run(0.70);
    try t.expect(c.dynConst(h).u[K.w_fly] == 0 and ahp.shield > 0 and c.posOf(r.g, r.ally).dist(r.myPos()) < 260);
    prep(&r, 6000, 6250);
    const foe_hp_e = castRun(&r, 2, .{ .x = 6500, .y = 7000 }, 0.08);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.42);
    try t.expect(r.foeHp(r.foe) < foe_hp_e and r.hasBuff(r.foe, .slow));
    prep(&r, 6400, 6400);
    _ = castRun(&r, 3, .{ .x = 6400, .y = 7000 }, 0.08);
    try t.expect(r.hasFx(.telegraph_ring));
    r.run(0.50);
    r.foeAt(6400, 7000.0 - K.r_r);
    const foe_hp_r1 = r.foeHp(r.foe);
    r.run(0.15);
    const foe_hp_r2 = r.foeHp(r.foe);
    try t.expect(foe_hp_r2 < foe_hp_r1);
    const mid2 = c.Vec2.fromAngle(-0.1 * c.std.math.pi).mul(K.r_r).add(c.Vec2.fromAngle(0.3 * c.std.math.pi).mul(K.r_r)).mul(0.5);
    r.foeAt(6400.0 + mid2.x, 7000.0 + mid2.y);
    r.run(0.15);
    try t.expect(r.foeHp(r.foe) >= foe_hp_r2 - 1.0);
}

const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 950.0), .q_spd = @as(f32, 1450.0), .q_w = @as(f32, 55.0), .w_r = @as(f32, 650.0), .w_spd = @as(f32, 2250.0), .e_r = @as(f32, 650.0), .r_r = @as(f32, 900.0), .r_aura = @as(f32, 400.0), .r_dur = @as(f32, 7.0), .pix_tag = @as(u8, 21), .r_tag = @as(u8, 22), .r_mark = @as(f32, 77.0) };

pub const def: c.data.HeroDef = .{
    .name = "璐璐",
    .title = "仙灵女巫",
    .role = "辅助 / 法师",
    .lore = "约德尔人仙灵女巫，与小精灵皮克斯同行，以幻化之术护佑同伴并捉弄来犯之敌。",
    .passive = .{ "皮克斯", "小精灵皮克斯随行协助普攻，每次普攻额外发射 3 发魔法螺栓，每发造成 5–43(+5%法强)魔法伤害。" },
    .base = .{ .hp = 595, .mp = 350, .hp_regen = 1.2, .mp_regen = 2.2, .ad = 47, .armor = 26, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 550 },
    .per = .{ .hp = 88, .mp = 55, .hp_regen = 0.11, .mp_regen = 0.16, .ad = 2.6, .armor = 4.9, .mr = 1.3, .as_pct = 0.0225 },
    .projectile_speed = 1450,
    .visual_base = .ash,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "闪光之矛", .desc = "璐璐与皮克斯各自射出魔法螺栓，造成 60/95/130/165/200(+50%法强)魔法伤害并减速 80%。", .kind = .special, .style = .fiora_q, .cd = 7, .mana = 50, .dmg = 60, .dmg_per = 35, .ap = 0.50, .dtype = .magic, .range = K.q_r, .radius = K.q_w, .speed = K.q_spd, .pierce = true, .cc = .slow, .cc_amt = 0.80, .cc_dur = 2.0, .windup = 0.25, .recover = 0.1 },
        .{ .name = "奇思妙想", .desc = "对友军施放提升 20–30% 攻速与 25% 移速；对敌人施放使其变形 1.2–2 秒。", .kind = .special, .style = .fiora_w, .cd = 18, .mana = 65, .range = K.w_r, .windup = 0.18, .recover = 0.1 },
        .{ .name = "帮助，皮克斯！", .desc = "将皮克斯派往目标：护盾友军或对敌人造成 70/110/150/190/230(+50%法强)魔法伤害。", .kind = .special, .style = .fiora_e, .cd = 10, .cd_per = 0.5, .mana = 60, .dmg = 70, .dmg_per = 40, .ap = 0.50, .dtype = .magic, .range = K.e_r, .windup = 0.10, .recover = 0.1 },
        .{ .name = "野性生长", .desc = "增大自身或友军体型并获得 275/425/575(+55%法强)额外生命值，击飞附近敌人 1 秒并减速 30–60%。", .kind = .special, .style = .fiora_r, .cd = 120, .cd_per = 20, .mana = 100, .range = K.r_r, .radius = K.r_aura, .windup = 0.10, .recover = 0.1 },
    },
};
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    const r: f32 = @floatFromInt(sp.rank -| 1);
    return if (slot == 0) 50.0 + 5.0 * r else if (slot == 2) 60.0 + 5.0 * r else sp.def.mana;
}
fn findPixField(g: *c.Game, owner: c.Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == K.pix_tag) return f;
    return null;
}
fn pixHost(g: *c.Game, lulu: c.Entity) c.Entity {
    if (findPixField(g, lulu)) |f| if (g.aliveUnit(f.target) != null) return f.target;
    return lulu;
}
fn firePixVolley(g: *c.Game, lulu: c.Entity, host: c.Entity, target: c.Entity) void {
    const h = c.hero(g, lulu) orelse return;
    const tu = g.aliveUnit(target) orelse return;
    if (tu.kind.structure() or tu.team == c.teamOf(g, lulu)) return;
    const host_pos = c.posOf(g, host);
    const dir = c.dirTo(host_pos, c.posOf(g, target));
    const perp = c.Vec2.init(-dir.y, dir.x);
    const bolt_dmg = c.effect.levelLerp(h.level, 5.0, 43.0) + 0.05 * (if (c.st(g, lulu)) |st| st.ap else 0);
    for ([_]f32{ -22.0, 0.0, 22.0 }) |off| _ = c.spawnHoming(g, lulu, target, null, bolt_dmg, .{ .start = host_pos.add(perp.mul(off)), .speed = 1600, .dtype = .magic, .flags = .{ .proc = true }, .color = def.color, .size = 14, .vfx_slot = 2, .vfx_variant = 1 });
}
fn shieldAllyWithSrc(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = c.buf(g, dst) orelse return;
    b.add(.{ .kind = .shield, .value = amount * (if (c.hero(g, dst)) |dh| c.items.shieldAmp(dh) else 1.0), .time = dur, .dur = dur, .src = src });
    if (c.hp(g, dst)) |dhp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        dhp.shield = total;
    }
}
fn nearestCursorTarget(g: *c.Game, lulu: c.Entity, cursor: c.Vec2, range: f32, max_d: f32, fallback: c.Entity, comptime ally: bool) struct { e: c.Entity, d: f32 } {
    const team = c.teamOf(g, lulu);
    const my_pos = c.posOf(g, lulu);
    var best = fallback;
    var best_d = max_d;
    var q = if (ally) g.w.query(&.{ .hero, .unit, .pos, .health }) else g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const ok = if (ally) (u.alive and u.team == team) else (g.targetable(r.e, team) and !u.kind.structure());
        if (!ok or c.kits.realmIsolated(g, lulu, r.e) or r.get(.pos).p.dist(my_pos) > range + u.radius) continue;
        const dc = r.get(.pos).p.dist(cursor);
        if (dc < best_d) {
            best_d = dc;
            best = r.e;
        }
    }
    return .{ .e = best, .d = best_d };
}
fn selectDualTarget(g: *c.Game, lulu: c.Entity, cursor: c.Vec2, range: f32) struct { ally: c.Entity, enemy: c.Entity } {
    const ally = nearestCursorTarget(g, lulu, cursor, range, 240.0, .none, true);
    const enemy = nearestCursorTarget(g, lulu, cursor, range, 240.0, .none, false);
    if (!enemy.e.isNone() and (ally.e.isNone() or enemy.d < ally.d)) return .{ .ally = .none, .enemy = enemy.e };
    return .{ .ally = if (!ally.e.isNone()) ally.e else lulu, .enemy = .none };
}
fn attachPix(g: *c.Game, e: c.Entity, h: *c.comp.Hero, my_pos: c.Vec2, tgt: c.Entity, tgt_pos: c.Vec2, dur: f32, a: *const c.data.Ability) void {
    if (c.spawnZone(g, e, tgt_pos, 50, dur, .{ .slot = 2, .tag = K.pix_tag })) |f| f.target = tgt;
    c.dyn(h).u[1] = 1;
    const d2 = tgt_pos.sub(my_pos);
    g.fx(my_pos, .{ .kind = .bezier_arc, .dur = 0.16, .radius = 40, .width = 28, .up = 1.15, .mid = my_pos.lerp(tgt_pos, 0.5).add(c.Vec2.init(-d2.y, d2.x).mul(0.18)), .to = tgt_pos, .color = a.color });
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    if (pixHost(g, e).eql(e)) firePixVolley(g, e, e, target);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const my_pos = c.posOf(ctx.g, ctx.e);
    const r_idx = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
    switch (ctx.slot) {
        0 => {
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, K.q_spd, K.q_r, K.q_w, true);
            const host = pixHost(ctx.g, ctx.e);
            const dir_main = c.dirTo(my_pos, ctx.cursor);
            const pix_start = if (host.eql(ctx.e)) my_pos.add(c.Vec2.init(-dir_main.y, dir_main.x).mul(65.0)) else c.posOf(ctx.g, host);
            const pix_dir = c.dirTo(pix_start, ctx.cursor);
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, if (pix_start.dist(my_pos) >= 150.0) ctx.dmg else ctx.dmg * 0.25, .{ .start = pix_start, .dir = pix_dir, .speed = K.q_spd, .range = K.q_r, .width = K.q_w, .pierce = true, .vfx_slot = 0 });
            ctx.g.emit(.{ .area = .{ .p = pix_start, .dir = pix_dir.angle(), .radius = 55, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
        },
        1 => {
            const pick = selectDualTarget(ctx.g, ctx.e, ctx.cursor, K.w_r);
            if (!pick.enemy.isNone()) {
                const ep = c.posOf(ctx.g, pick.enemy);
                const start = my_pos.add(c.dirTo(my_pos, ep).mul(35.0));
                d.ent[0..2].* = .{ c.spawnHoming(ctx.g, ctx.e, pick.enemy, ctx.spell.def, 0, .{ .start = start, .speed = K.w_spd, .size = 24, .vfx_slot = 1 }), pick.enemy };
                d.f[0..2].* = .{ 1.2 + 0.2 * r_idx, start.dist(ep) };
            } else if (!pick.ally.isNone()) {
                const dur = 3.0 + 0.25 * r_idx;
                c.addBuff(ctx.g, pick.ally, .{ .kind = .stats, .time = dur, .dur = dur, .stats = .{ .as_pct = 0.20 + 0.025 * r_idx }, .src = ctx.e });
                c.addBuff(ctx.g, pick.ally, .{ .kind = .ms, .value = 0.25, .time = dur, .dur = dur, .src = ctx.e });
                ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, pick.ally), .dir = 0, .radius = 120, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            }
        },
        2 => {
            const pick = selectDualTarget(ctx.g, ctx.e, ctx.cursor, K.e_r);
            if (findPixField(ctx.g, ctx.e)) |pf| pf.* = .{};
            d.u[0] = 0;
            if (!pick.enemy.isNone()) {
                const ep = c.posOf(ctx.g, pick.enemy);
                ctx.g.hit(.{ .src = ctx.e, .dst = pick.enemy, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                attachPix(ctx.g, ctx.e, ctx.h, my_pos, pick.enemy, ep, 4.0, ctx.spell.def);
                ctx.g.emit(.{ .area = .{ .p = ep, .dir = 0, .radius = 110, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
            } else if (!pick.ally.isNone()) {
                const ap = c.posOf(ctx.g, pick.ally);
                shieldAllyWithSrc(ctx.g, ctx.e, pick.ally, 70.0 + 40.0 * r_idx + 0.50 * ctx.stats.ap, 2.5);
                d.u[2] = 4;
                if (!pick.ally.eql(ctx.e)) attachPix(ctx.g, ctx.e, ctx.h, my_pos, pick.ally, ap, 6.0, ctx.spell.def) else d.u[1] = 0;
                ctx.g.emit(.{ .area = .{ .p = ap, .dir = 0, .radius = 120, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            }
        },
        3 => {
            const ally = nearestCursorTarget(ctx.g, ctx.e, ctx.cursor, K.r_r, c.std.math.floatMax(f32), ctx.e, true).e;
            const bonus_hp = 275.0 + 150.0 * r_idx + 0.55 * ctx.stats.ap;
            const slow_amt = 0.30 + 0.15 * r_idx;
            c.addBuff(ctx.g, ally, .{ .kind = .stats, .value = K.r_mark, .time = K.r_dur, .dur = K.r_dur, .stats = .{ .hp = bonus_hp }, .src = ctx.e });
            if (c.hp(ctx.g, ally)) |ahp| {
                ahp.max += bonus_hp;
                ahp.hp = @min(ahp.max, ahp.hp + bonus_hp);
            }
            var orig_rad: f32 = 65.0;
            if (c.unit(ctx.g, ally)) |au| {
                for (ctx.g.fields.list) |f| {
                    if (f.kind == .ground_zone and f.left > 0 and f.tag == K.r_tag and f.target.eql(ally)) {
                        orig_rad = f.half_width;
                        break;
                    }
                } else {
                    orig_rad = au.radius;
                    au.radius = orig_rad * 1.35;
                }
            }
            for (&ctx.g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(ctx.e) and f.tag == K.r_tag and f.target.eql(ally)) {
                f.* = .{};
            };
            const ally_pos = c.posOf(ctx.g, ally);
            if (c.spawnZone(ctx.g, ctx.e, ally_pos, K.r_aura, K.r_dur + c.dt * 2.0, .{ .dmg = slow_amt, .slot = 3, .tag = K.r_tag })) |f| {
                f.target = ally;
                f.half_width = orig_rad;
            }
            for (c.effect.queryCircle(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), ally_pos, K.r_aura, .{}).slice()) |dst| {
                _ = c.applyCc(ctx.g, ctx.e, dst, .knockup, 1.0, 0);
                _ = c.applyCc(ctx.g, ctx.e, dst, .slow, 0.5, slow_amt);
            }
            ctx.g.emit(.{ .area = .{ .p = ally_pos, .dir = 0, .radius = K.r_aura, .a = ctx.spell.def, .src = ctx.e } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const d = c.dyn(h);
    if (!d.ent[0].isNone()) {
        const w_tgt = d.ent[1];
        if (g.w.get(d.ent[0], .proj) != null and g.aliveUnit(w_tgt) != null) {
            d.f[1] = c.posOf(g, d.ent[0]).dist(c.posOf(g, w_tgt));
        } else {
            d.ent[0..2].* = .{ .none, .none };
            if (g.aliveUnit(w_tgt) != null and d.f[1] <= K.w_spd * c.dt * 2.5 + 45.0) {
                _ = c.applyCc(g, e, w_tgt, .polymorph, d.f[0], 0);
                _ = c.applyCc(g, e, w_tgt, .slow, d.f[0], 0.25);
                g.emit(.{ .area = .{ .p = c.posOf(g, w_tgt), .dir = 0, .radius = 120, .a = &def.abilities[1], .src = e, .variant = 2 } });
            }
        }
    }
    if (findPixField(g, e)) |pf| {
        if (g.aliveUnit(pf.target)) |tu| {
            pf.p = c.posOf(g, pf.target);
            d.u[1] = 1;
            if (tu.team == team and !pf.target.eql(e)) if (c.atk(g, pf.target)) |at| {
                const anim_pct: u8 = @intFromFloat(c.std.math.clamp(at.anim * 100.0, 0.0, 100.0));
                const prev_pct = d.u[0];
                d.u[0] = anim_pct;
                if (anim_pct > prev_pct +| 20 and !at.target.isNone()) firePixVolley(g, e, pf.target, at.target);
            };
        } else {
            pf.* = .{};
            d.u[0..2].* = .{ 0, 0 };
        }
    } else d.u[0..2].* = .{ 0, 0 };
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.tag != K.r_tag) continue;
        if (g.aliveUnit(f.target) == null or f.dur - f.left >= K.r_dur - c.dt * 0.25) {
            if (c.unit(g, f.target)) |au| au.radius = f.half_width;
            f.* = .{};
            continue;
        }
        f.p = c.posOf(g, f.target);
        for (c.effect.queryCircle(g, e, team, f.p, K.r_aura * 0.85, .{}).slice()) |dst| _ = c.applyCc(g, e, dst, .slow, 0.25, f.dmg);
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (my_hp.hp < my_hp.max * 0.55 or (ctx.dist <= 380 and ctx.ehp.hp < ctx.ehp.max * 0.85)) ctx.cast(ctx.p) else false,
        0 => c.aiLead(ctx, 900, 0.2),
        2 => if (my_hp.hp < my_hp.max * 0.65) ctx.cast(ctx.p) else c.aiTarget(ctx, 640),
        1 => if (ctx.dist <= 620 and (ctx.dist <= 400 or ctx.ehp.hp > my_hp.hp * 0.6)) ctx.cast(ctx.tp) else if (ctx.dist <= 750 and my_hp.hp < my_hp.max * 0.85) ctx.cast(ctx.p) else false,
        else => false,
    };
}
fn luluRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.lulu);
    r.maxFoe();
    r.fullMp();
    r.foeAt(fx, 7000);
    return r;
}
test "lulu passive pix fires 3 bonus magic bolts on basic attack" {
    var r = try luluRig(6800);
    defer r.deinit();
    const hp_before = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.75);
    r.stop();
    try c.std.testing.expect(r.foeHp(r.foe) < hp_before - 80.0);
}
test "lulu Q fires glitterlance and applies 80% slow" {
    var r = try luluRig(6900);
    defer r.deinit();
    const hp_before = r.foeHp(r.foe);
    r.cast(0, .{ .x = 6900, .y = 7000 });
    r.run(0.85);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_before and r.hasBuff(r.foe, .slow) and for (c.buf(r.g, r.foe).?.list) |x| {
        if (x.kind == .slow and x.value >= 0.79) break true;
    } else false);
}
test "lulu W polymorphs enemy and grants AS + MS to ally" {
    var r = try luluRig(6750);
    defer r.deinit();
    r.g.teleport(r.ally, .{ .x = 6200, .y = 7000 });
    r.run(0.05);
    r.tick();
    r.cast(1, .{ .x = 6750, .y = 7000 });
    r.run(0.45);
    try c.std.testing.expect(r.hasBuff(r.foe, .polymorph));
    c.hero(r.g, r.me).?.cd[1] = 0;
    const base_as = c.st(r.g, r.ally).?.as_pct;
    const base_ms = c.st(r.g, r.ally).?.ms;
    r.cast(1, .{ .x = 6200, .y = 7000 });
    r.run(0.45);
    r.tick();
    try c.std.testing.expect(c.st(r.g, r.ally).?.as_pct >= base_as + 0.25 and c.st(r.g, r.ally).?.ms > base_ms * 1.15);
}
test "lulu E shields ally and damages enemy with Pix tether" {
    var r = try luluRig(6850);
    defer r.deinit();
    r.g.teleport(r.ally, .{ .x = 6250, .y = 7000 });
    r.tick();
    r.cast(2, .{ .x = 6250, .y = 7000 });
    r.run(0.45);
    try c.std.testing.expect(c.hp(r.g, r.ally).?.shield > 150.0 and findPixField(r.g, r.me).?.slot == 2 and for (c.buf(r.g, r.ally).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(r.me)) break true;
    } else false);
    c.hero(r.g, r.me).?.cd[2] = 0;
    const hp_before = r.foeHp(r.foe);
    r.cast(2, .{ .x = 6850, .y = 7000 });
    r.run(0.45);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_before and pixHost(r.g, r.me).eql(r.foe) and findPixField(r.g, r.me).?.slot == 2);
}
test "lulu R enlarges ally, grants bonus HP, and knocks up + slows enemies" {
    var r = try luluRig(6620);
    defer r.deinit();
    r.run(0.05);
    r.tick();
    const hp_before = c.hp(r.g, r.me).?.max;
    const rad_before = c.unit(r.g, r.me).?.radius;
    r.cast(3, .{ .x = 6400, .y = 7000 });
    r.run(0.45);
    r.tick();
    try c.std.testing.expect(c.hp(r.g, r.me).?.max >= hp_before + 500.0 and c.unit(r.g, r.me).?.radius > rad_before and r.hasBuff(r.foe, .knockup) and r.hasBuff(r.foe, .slow));
    try c.std.testing.expect((for (r.g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == K.r_tag and f.slot == 3) break true;
    } else false) and for (c.buf(r.g, r.me).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(r.me) and @abs(bx.value - K.r_mark) < 0.02) break true;
    } else false);
}

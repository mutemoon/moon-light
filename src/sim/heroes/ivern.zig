const c = @import("common.zig");
const K = .{ .brush = 83, .e_seed = 84, .r_cd = 85, .daisy_ord = 86, .brush_seed = 87, .daisy = 11 };
pub const def: c.data.HeroDef = .{
    .name = "艾翁",
    .title = "翠神",
    .role = "辅助 / 法师",
    .lore = "半人半树的森林守护者，在各处密林游走并培育生命，无法伤害普通野怪而是通过种植树丛温和地解放它们。",
    .passive = .{ "森林之友", "无法攻击非史诗野怪；引导 2 秒在营地种植树丛并在成熟后释放全部野怪获得全额金币与经验。" },
    .base = .{ .hp = 630, .mp = 450, .hp_regen = 1.4, .mp_regen = 1.2, .ad = 50, .armor = 27, .mr = 30, .attack_speed = 0.644, .ms = 330, .range = 475 },
    .per = .{ .hp = 99, .mp = 60, .hp_regen = 0.17, .mp_regen = 0.15, .ad = 3.0, .armor = 4.7, .mr = 1.3, .as_pct = 0.034 },
    .projectile_speed = 1600,
    .visual_base = .irelia,
    .abilities = .{
        .{ .name = "根除者", .desc = "投出藤蔓造成魔法伤害并禁锢首个命中的敌人；艾翁与友军可向被禁锢目标冲撞至攻击距离，命中非史诗野怪冷却减半。", .kind = .special, .style = .bolt_magic, .cd = 14, .cd_per = 1, .mana = 60, .dmg = 80, .dmg_per = 45, .ap = 0.70, .range = 1150, .radius = 80.0, .speed = 1300.0, .dtype = .magic, .cc = .root, .cc_dur = 1.6, .windup = 0.25, .recover = 0.1 },
        .{ .name = "灌丛制造者", .desc = "至多充能 3 层的草丛生成技能；在草丛中及离开后 3 秒内，普攻附带额外魔法伤害。", .kind = .special, .style = .zone_magic, .cd = 0.5, .mana = 30, .range = 1000, .radius = 175, .dtype = .magic, .windup = 0.25, .recover = 0.0 },
        .{ .name = "荆棘之种", .desc = "为友方英雄、黛西或自身提供护盾，2 秒后爆炸造成范围魔法伤害与减速；未命中敌方英雄时护盾重新施加。", .kind = .special, .style = .buff_shield, .cd = 11, .cd_per = 1, .mana = 70, .dmg = 70, .dmg_per = 20, .ap = 0.80, .shield = 75, .shield_per = 40, .range = 750.0, .radius = 500, .dtype = .magic, .windup = 0, .recover = 0 },
        .{ .name = "黛西！", .desc = "召唤哨兵黛西作战 45 秒并可再次施放指挥其移动或跟随；黛西第 3 次普攻打出击飞冲击波。", .kind = .special, .style = .summon_cast, .cd = 140, .cd_per = 10, .mana = 100, .range = 350.0, .dtype = .magic, .windup = 0, .recover = 0 },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons },
};

fn isNonEpicWild(k: c.data.UnitKind) bool {
    return k.wild() and k != .dragon and k != .baron;
}
fn isWildTarget(g: *const c.Game, target: c.Entity) bool {
    return if (c.unit(g, target)) |tu| isNonEpicWild(tu.kind) else false;
}
fn cancelChannel(h: *c.comp.Hero) void {
    h.kit.dyn.channel = .{};
    h.kit.dyn.u[1] = 0;
}
fn finishQWindow(h: *c.comp.Hero, st: c.data.Stats) void {
    const base_cd = def.abilities[0].cooldown(h.rank[0], st);
    h.cd[0] = if (h.kit.dyn.u[4] == 2) base_cd * 0.5 else base_cd;
    h.cd_max[0] = base_cd;
    h.kit.dyn.u[4] = 0;
}
fn findMarker(b: *const c.comp.Buffs, src: c.Entity, tag: f32) ?*const c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    return null;
}
fn addMarker(b: *c.comp.Buffs, src: c.Entity, tag: f32, dur: f32) void {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
        x.time = dur;
        x.dur = 0;
        return;
    };
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = src });
}
fn clearBuffs(b: *c.comp.Buffs, src: c.Entity, kind: c.comp.BuffKind, tag: f32) bool {
    var changed = false;
    for (&b.list) |*x| if (x.kind == kind and x.src.eql(src) and (if (tag > 0) x.value == tag else x.time > 0 and x.value > 0)) {
        x.* = .{};
        changed = true;
    };
    if (changed) b.settle();
    return changed;
}
fn ensureWCharges(h: *c.comp.Hero) void {
    if (h.rank[1] >= 1 and h.spell.charges[1].max <= 1) {
        c.spellbook.initCharges(h, 1, 3, 20.0, 3);
        h.kit.dyn.u[0] = h.spell.charges[1].charges;
    }
}
fn findQRootedTarget(g: *c.Game, src: c.Entity) c.Entity {
    var q = g.w.query(&.{ .unit, .buffs, .pos });
    while (q.next()) |r| if (r.get(.unit).alive and findMarker(r.get(.buffs), src, 711.0) != null) return r.e;
    return .none;
}
fn findFieldByTag(g: *c.Game, owner: c.Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| if (f.kind != .none and f.tag == tag and f.owner.eql(owner) and f.left > 0) return i;
    return null;
}
fn findGroveForCamp(g: *c.Game, owner: c.Entity, home: c.Vec2) ?usize {
    for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and (f.tag == 81 or f.tag == 82) and f.owner.eql(owner) and f.left > 0 and f.p.dist(home) < 120) return i;
    return null;
}
fn campHasLargeMonster(g: *c.Game, camp: u8) bool {
    var q = g.w.query(&.{ .wild, .unit });
    while (q.next()) |r| {
        const k = r.get(.unit).kind;
        if (r.get(.unit).alive and r.get(.wild).camp == camp and (k == .blue_buff or k == .red_buff or k == .wolf_big or k == .turtle or k == .hen_big or k == .bug_big)) return true;
    }
    return false;
}
fn freeCamp(g: *c.Game, ivern: c.Entity, camp: u8, home: c.Vec2) void {
    var q = g.w.query(&.{ .wild, .unit, .health, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or r.get(.wild).camp != camp) continue;
        u.alive = false;
        r.get(.health).hp = 0;
        g.giveGold(ivern, u.gold, r.get(.pos).p);
        g.giveXp(ivern, u.xp);
        g.w.kill(r.e);
    }
    if (findGroveForCamp(g, ivern, home)) |idx| g.fields.list[idx] = .{};
    g.fx(home, .{ .kind = .burst, .dur = 0.5, .radius = 220, .color = def.abilities[1].color });
}
fn interactCamp(g: *c.Game, e: c.Entity, h: *c.comp.Hero, camp: u8, home: c.Vec2) void {
    if (c.effect.blocksCast(c.buf(g, e) orelse return)) return;
    if (findGroveForCamp(g, e, home)) |idx| {
        if (g.fields.list[idx].tag == 82 or !campHasLargeMonster(g, camp)) freeCamp(g, e, camp, home);
        return;
    }
    if (h.kit.dyn.channel.active) return;
    const hp = c.hp(g, e) orelse return;
    const hp_cost = c.effect.levelLerp(h.level, 94.5, 45.0);
    const mp_cost = c.effect.levelLerp(h.level, 90.0, 37.9);
    if (hp.hp <= hp_cost or h.mp < mp_cost) return;
    hp.hp -= hp_cost;
    h.mp -= mp_cost;
    h.kit.dyn.u[1] = camp + 1;
    c.startChannel(h, 250, 2.0, home, .none, false);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if ((slot == 0 and h.kit.dyn.u[4] != 0) or (slot == 3 and h.kit.dyn.u[5] != 0)) 0 else def.abilities[slot].mana;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return if (slot == 1 and h.rank[1] >= 1 and h.spell.charges[1].max > 1) h.spell.charges[1].charges > 0 else true;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return h.rank[1] > 0 and findMarker(c.buf(g, e) orelse return false, e, 714.0) != null;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (h.rank[1] == 0 or isWildTarget(g, target)) return .{};
    if (findMarker(c.buf(g, e) orelse return .{}, e, 714.0) == null) return .{};
    const st = c.st(g, e) orelse return .{};
    return .{ .magic_bonus = 20.0 + 7.5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))) + 0.20 * st.ap, .hit_style = .zone_magic, .vfx_slot = 1, .vfx_variant = 1 };
}
fn applyTriggerseedShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    c.shieldUnit(g, dst, amount, dur);
    for (&(c.buf(g, dst) orelse return).list) |*bx| if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
        bx.src = src;
    };
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 250) {
        if (h.kit.dyn.channel.dur - h.kit.dyn.channel.t < 0.15) return true;
        cancelChannel(h);
    }
    var q = g.w.query(&.{ .wild, .unit, .pos });
    while (q.next()) |r| if (r.get(.unit).alive and isNonEpicWild(r.get(.unit).kind) and r.get(.pos).p.dist(p) <= r.get(.unit).radius + 40 and c.posOf(g, e).dist(r.get(.pos).p) <= 300.0) {
        interactCamp(g, e, h, r.get(.wild).camp, r.get(.wild).home);
        return true;
    };
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot != 250 or h.kit.dyn.u[1] == 0) return;
    const camp = h.kit.dyn.u[1] - 1;
    h.kit.dyn.u[1] = 0;
    if (c.effect.blocksCast(c.buf(g, e) orelse return)) return;
    if (!campHasLargeMonster(g, camp)) return freeCamp(g, e, camp, cursor);
    if (c.spawnZone(g, e, cursor, 160.0, c.effect.levelLerp(h.level, 40.0, 1.0) + 0.15, .{ .tag = 81, .no_vfx = true, .arm_t = @floatFromInt(camp) })) |_| {}
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability) return;
    const db = c.buf(g, dst) orelse return;
    if (!db.has(.root) or findMarker(db, src, 711.0) != null) return;
    const ri = c.rankIdx(h.rank[0], 5);
    const root_dur: f32 = 1.6 + 0.1 * @as(f32, @floatFromInt(ri));
    if (ri > 0) _ = c.applyCc(g, src, dst, .root, root_dur, 0);
    if (c.unit(g, dst)) |du| du.reveal = @max(du.reveal, root_dur);
    addMarker(db, src, 711.0, root_dur);
    const is_wild = isNonEpicWild(tu.kind);
    if (is_wild) h.cd[0] *= 0.5;
    if (c.buf(g, src)) |sb| {
        addMarker(sb, src, 712.0, root_dur);
        h.kit.dyn.u[4] = if (is_wild) 2 else 1;
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 0 or h.rank[0] == 0 or h.kit.dyn.u[4] == 0) return false;
    if (c.mov(g, e)) |mv| if (mv.dash_t > 0) return false;
    const rooted = findQRootedTarget(g, e);
    const b = c.buf(g, e) orelse return false;
    if (rooted.isNone() or c.effect.blocksDash(b)) return false;
    const st = c.st(g, e) orelse return false;
    const p = c.posOf(g, e);
    const tp = c.posOf(g, rooted);
    const dist = p.dist(tp);
    const stop_r = @max(60.0, st.range - 25.0);
    if (c.pos(g, e)) |ep| ep.face = tp.sub(p).angle();
    if (dist > stop_r) {
        if (c.dashUnit(g, e, .{ .cursor = tp.add(p.sub(tp).norm().mul(stop_r)), .range = dist - stop_r, .speed = 1600.0, .wall_mode = .cross_if_landable })) {
            if (c.unit(g, e)) |u| if (g.fields.spawnTether(e, rooted, u.team, p, 1400.0, @max(0.12, (dist - stop_r) / 1600.0), 0, .magic)) |ti| {
                const tf = &g.fields.list[ti];
                tf.follow_owner = true;
                tf.resolve_pull = false;
                tf.slot = 0;
                tf.tag = 88;
                tf.no_vfx = true;
            };
            g.emit(.{ .area = .{ .p = p, .dir = tp.sub(p).angle(), .radius = 90.0, .a = &def.abilities[0], .src = e, .variant = 1 } });
        }
    }
    _ = clearBuffs(b, e, .stats, 712.0);
    finishQWindow(h, st.*);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    switch (ctx.slot) {
        0 => _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, 1300.0, 1150.0, 80.0, false),
        1 => {
            ensureWCharges(h);
            h.kit.dyn.u[0] = h.spell.charges[1].charges;
            const delta = ctx.cursor.sub(p);
            const dst = g.nav.snap(p.add(delta.norm().mul(@min(delta.len(), 1000.0))));
            const dist = p.dist(dst);
            if (dist > 40.0) _ = c.spawnLinear(g, e, dst, ctx.spell.def, 0, .{ .start = p, .dir = dst.sub(p).norm(), .speed = @max(dist / 0.24, 600.0), .range = dist, .width = 24.0, .flags = .{}, .color = c.style.vfx_pal.venom, .blockable = false, .reflectable = false, .arc_h = 2.2, .no_collide = true, .vfx_slot = 1, .vfx_variant = 0 });
            _ = c.spawnZone(g, e, dst, 175.0, if (dist > 40.0) @as(f32, 0.44) else 0.15, .{ .tag = K.brush_seed, .no_vfx = true });
        },
        2 => {
            var target = e;
            var best_d = p.dist(ctx.cursor) + 120.0;
            for (g.heroes[u.team]) |ally| if (g.aliveUnit(ally) != null and c.posOf(g, ally).dist(p) <= 815.0 and c.posOf(g, ally).dist(ctx.cursor) < best_d) {
                best_d = c.posOf(g, ally).dist(ctx.cursor);
                target = ally;
            };
            if (c.summon.findOwned(g, e, K.daisy)) |daisy| if (c.posOf(g, daisy).dist(p) <= 815.0 and c.posOf(g, daisy).dist(ctx.cursor) < best_d) {
                target = daisy;
            };
            const shield_amt = 75.0 + 40.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + 0.50 * ctx.stats.ap;
            const tp = c.posOf(g, target);
            applyTriggerseedShield(g, e, target, shield_amt, 2.0 + c.dt);
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 120.0, .a = ctx.spell.def, .src = e, .variant = 2 } });
            if (c.spawnZone(g, e, tp, 500.0, 2.0 + c.dt * 3.0, .{ .dmg = ctx.dmg, .slot = 2, .tag = K.e_seed, .arm_t = shield_amt })) |f| {
                f.target = target;
                f.follow_target = true;
                f.heal = @floatFromInt(ctx.spell.rank);
                f.cd_refund_slot = u.team;
            }
        },
        3 => {
            if (c.summon.findOwned(g, e, K.daisy)) |daisy| {
                h.cd[3] = 0;
                if (findFieldByTag(g, e, K.daisy_ord)) |idx| g.fields.list[idx] = .{};
                const follow = ctx.cursor.dist(p) <= 150.0;
                const dst = if (follow) p else g.nav.snap(ctx.cursor);
                if (!follow) {
                    _ = c.spawnZone(g, e, dst, 60.0, 45.0, .{ .slot = 3, .tag = K.daisy_ord, .no_vfx = true });
                    g.emit(.{ .area = .{ .p = dst, .dir = 0, .radius = 80.0, .a = ctx.spell.def, .src = e, .variant = 4 } });
                }
                if (c.ord(g, daisy)) |do| do.* = .{ .kind = .move, .point = dst };
                return;
            }
            const ri = c.rankIdx(ctx.spell.rank, 3);
            const dir = c.dirTo(p, ctx.cursor);
            const spawn_p = g.nav.snap(p.add(dir.mul(350.0)));
            const daisy_res = c.effect.levelLerp(h.level, 30.0, 90.0);
            const daisy = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .pet, .p = spawn_p, .hp = c.effect.levelLerp(h.level, 1000.0, 4400.0) + 0.50 * ctx.stats.ap, .ad = ([3]f32{ 70, 100, 130 })[ri] + 0.15 * ctx.stats.ap, .armor = daisy_res, .mr = daisy_res, .ms = 430, .range = 175, .attack_speed = ([3]f32{ 0.975, 1.088, 1.2 })[ri], .radius = 55, .ttl = 45.0, .leash = 2500.0, .tag = K.daisy });
            if (c.buf(g, daisy)) |db| {
                db.add(.{ .kind = .ms, .value = 0.40, .time = 5.0, .src = e });
                db.add(.{ .kind = .regen, .value = 0.4, .time = 45.0, .src = e });
            }
            _ = c.spawnZone(g, e, spawn_p, 10, ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats), .{ .tag = K.r_cd, .no_vfx = true });
            h.cd[3] = 0;
            h.kit.dyn.u[2..4].* = .{ 0, 0 };
            h.kit.dyn.u[5] = 1;
            g.emit(.{ .area = .{ .p = spawn_p, .dir = dir.angle(), .radius = 180.0, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}
fn tickDaisy(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: c.data.Stats, daisy: c.Entity) void {
    h.kit.dyn.u[5] = 1;
    h.cd[3] = 0;
    const d_ord = c.ord(g, daisy);
    if (d_ord != null and d_ord.?.kind == .attack and isWildTarget(g, d_ord.?.target)) d_ord.?.* = .{};
    if (findFieldByTag(g, e, K.daisy_ord)) |oidx| {
        const of = &g.fields.list[oidx];
        if (c.posOf(g, daisy).dist(of.p) <= 75.0) of.* = .{} else if (d_ord) |ord| ord.* = .{ .kind = .move, .point = of.p };
    }
    const dat = c.atk(g, daisy) orelse return;
    if (dat.anim < 0.8) h.kit.dyn.u[3] = 0;
    if (dat.anim <= 0.92 or dat.target.isNone() or g.aliveUnit(dat.target) == null or h.kit.dyn.u[3] != 0) return;
    h.kit.dyn.u[3] = 1;
    if (findFieldByTag(g, e, K.r_cd)) |tidx| {
        const tf = &g.fields.list[tidx];
        if (!tf.target.eql(dat.target)) {
            tf.target = dat.target;
            h.kit.dyn.u[2] = 1;
        } else h.kit.dyn.u[2] +|= 1;
    }
    const db = c.buf(g, daisy);
    const on_smash_cd = if (db) |dbb| findMarker(dbb, e, 715.0) != null else false;
    const d_pos = c.posOf(g, daisy);
    const d_dir = c.dirTo(d_pos, c.posOf(g, dat.target));
    if (h.kit.dyn.u[2] >= 3 and !on_smash_cd) {
        h.kit.dyn.u[2] = 0;
        if (db) |dbb| addMarker(dbb, e, 715.0, 3.0);
        _ = c.rectHit(g, e, d_pos, d_dir.angle(), 800.0, 100.0, &def.abilities[3], ([3]f32{ 90, 140, 190 })[c.rankIdx(h.rank[3], 3)] + 0.50 * st.ap, .{ .kind = .knockup, .dur = 1.0 });
        g.emit(.{ .area = .{ .p = d_pos, .dir = d_dir.angle(), .radius = 100.0, .a = &def.abilities[3], .src = e, .variant = 1 } });
        if (c.spawnZone(g, e, d_pos, 400.0, 1.15, .{ .slot = 3, .tag = 89 })) |wf| {
            wf.shape = .segment;
            wf.p2 = d_pos.add(d_dir.mul(800.0));
            wf.half_width = 100.0;
            wf.dir = d_dir.angle();
        }
    } else if (!on_smash_cd and (h.kit.dyn.u[2] == 1 or h.kit.dyn.u[2] == 2)) {
        const tp = c.posOf(g, dat.target);
        g.emit(.{ .area = .{ .p = tp.sub(d_dir.mul(@min(d_pos.dist(tp) * 0.25, 45.0))), .dir = d_dir.angle(), .radius = 90.0, .a = &def.abilities[3], .src = e, .variant = h.kit.dyn.u[2] + 1 } });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const b = c.buf(g, e) orelse return;
    const p = c.posOf(g, e);
    const st = c.st(g, e) orelse return;
    ensureWCharges(h);
    if (h.spell.charges[1].max > 1) {
        const ch = &h.spell.charges[1];
        h.kit.dyn.u[0] = ch.charges + @intFromBool(ch.charges < ch.max and ch.timer > 0 and ch.timer <= c.dt);
    }
    if (c.ord(g, e)) |ord| if (ord.kind == .attack and isWildTarget(g, ord.target)) {
        if (c.atk(g, e)) |at| at.windup = 0;
        if (p.dist(c.posOf(g, ord.target)) <= 300.0) {
            if (g.w.get(ord.target, .wild)) |w| interactCamp(g, e, h, w.camp, w.home);
            ord.* = .{};
        }
    };
    if (c.atk(g, e) != null and !c.atk(g, e).?.target.isNone() and isWildTarget(g, c.atk(g, e).?.target)) c.atk(g, e).?.windup = 0;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 250 and c.effect.blocksCast(b)) cancelChannel(h);
    if (h.kit.dyn.u[4] != 0) {
        if (findMarker(b, e, 712.0) != null and !findQRootedTarget(g, e).isNone()) h.cd[0] = 0 else finishQWindow(h, st.*);
    }
    for (g.heroes[u.team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const a_ord = c.ord(g, ally) orelse continue;
        const tb = if (a_ord.kind == .attack) c.buf(g, a_ord.target) orelse continue else continue;
        const ab = c.buf(g, ally) orelse continue;
        const am = c.mov(g, ally) orelse continue;
        const ast = c.st(g, ally) orelse continue;
        if (findMarker(tb, e, 711.0) == null or findMarker(ab, e, 713.0) != null or am.dash_t > 0) continue;
        const ap = c.posOf(g, ally);
        const tp = c.posOf(g, a_ord.target);
        const dist = ap.dist(tp);
        if (dist > ast.range + 40 and dist <= 1200 and c.dashUnit(g, ally, .{ .cursor = tp.add(ap.sub(tp).norm().mul(@max(60.0, ast.range - 20.0))), .range = dist, .speed = 1600.0, .wall_mode = .cross_if_landable })) addMarker(ab, e, 713.0, 2.0);
    }
    var in_w_brush = u.brush != 0;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        switch (f.tag) {
            81 => if (f.left <= c.dt * 2.5 or !campHasLargeMonster(g, @intFromFloat(@round(f.arm_t)))) {
                f.tag = 82;
                f.left = 60.0;
                f.dur = 60.0;
            },
            K.brush_seed => {
                if (f.dur > 0.25 and f.left <= f.dur - 0.24 and f.tick_acc == 0) {
                    f.tick_acc = 1.0;
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 45.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
                }
                if (f.left <= c.dt * 2.5) {
                    f.tag = K.brush;
                    f.slot = 1;
                    f.no_vfx = false;
                    f.tick_acc = 0;
                    f.left = 45.0;
                    f.dur = 45.0;
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 175.0, .a = &def.abilities[1], .src = e, .variant = 0 } });
                }
            },
            K.brush => {
                if (g.fog and !g.inSight(f.team, f.p)) {
                    f.* = .{};
                    continue;
                }
                if (p.dist(f.p) <= f.radius + u.radius) in_w_brush = true;
                if (f.dur - f.left <= 8.0) {
                    var uq = g.w.query(&.{ .unit, .pos });
                    while (uq.next()) |r| {
                        const ru = r.get(.unit);
                        if (ru.alive and ru.team != u.team and r.get(.pos).p.dist(f.p) <= f.radius + 120) ru.reveal = @max(ru.reveal, 0.25);
                    }
                }
            },
            K.e_seed => {
                const center = if (g.aliveUnit(f.target) != null) c.posOf(g, f.target) else f.p;
                if (f.left <= 0.38 + c.dt * 3.5 and f.tick_acc == 0) {
                    f.tick_acc = 1.0;
                    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = 500.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
                }
                if (f.left <= c.dt * 3.5) {
                    const slow_amt = 0.40 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(@intFromFloat(@round(f.heal)), 5)));
                    var hit_heroes: u8 = 0;
                    for (c.effect.queryCircle(g, e, u.team, center, 500.0, .{}).slice()) |dst| {
                        hit_heroes += @intFromBool(if (c.unit(g, dst)) |tu| tu.kind == .hero else false);
                        g.hit(.{ .src = e, .dst = dst, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[2].style });
                        _ = c.applyCc(g, e, dst, .slow, 2.0, slow_amt);
                    }
                    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = 500.0, .a = &def.abilities[2], .src = e, .variant = 0 } });
                    if (hit_heroes == 0 and g.aliveUnit(f.target) != null) if (c.buf(g, f.target)) |tb| if (clearBuffs(tb, e, .shield, 0)) applyTriggerseedShield(g, e, f.target, f.arm_t, 2.0);
                    f.* = .{};
                }
            },
            else => {},
        }
    }
    if (in_w_brush) addMarker(b, e, 714.0, 3.0);
    if (c.summon.findOwned(g, e, K.daisy)) |daisy| tickDaisy(g, e, h, st.*, daisy) else {
        h.kit.dyn.u[5] = 0;
        if (findFieldByTag(g, e, K.r_cd)) |tidx| {
            h.cd[3] = g.fields.list[tidx].left;
            h.cd_max[3] = g.fields.list[tidx].dur;
            g.fields.list[tidx] = .{};
            if (findFieldByTag(g, e, K.daisy_ord)) |oidx| g.fields.list[oidx] = .{};
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, 1150.0 * 0.9, 0.2),
        1 => if (ctx.dist <= 1000.0 * 0.8 and findMarker(c.buf(ctx.g, ctx.e).?, ctx.e, 714.0) == null and ctx.h.spell.charges[1].charges > 0) ctx.cast(ctx.p) else false,
        2 => c.aiSelf(ctx, 500.0 * 0.95),
        3 => if (c.summon.findOwned(ctx.g, ctx.e, K.daisy) == null) c.aiTarget(ctx, 650) else false,
        else => c.standardAiCombo(ctx),
    };
}
fn goIvern(rig: *c.Rig, slot: u8, x: f32, y: f32, dt: f32) void {
    rig.cast(slot, .{ .x = x, .y = y });
    rig.run(dt);
}
fn prepIvern(rig: *c.Rig, h: *c.comp.Hero, x: f32) f32 {
    rig.foeAt(x, 7000);
    h.cd[2] = 0;
    rig.fullMp();
    return rig.foeHp(rig.foe);
}

test "ivern: passive camp grove, Q root + recast dash, W brush + bonus AA, E shield + explosion + reshield, R Daisy" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.ivern);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    r.foeAt(6750, 7000);
    try expect(h.spell.charges[1].charges == 3);
    goIvern(&r, 1, 6400, 7000, 0.55);
    const mod = modifyBasicAttack(r.g, r.me, h, r.foe);
    try expect(h.spell.charges[1].charges == 2 and empoweredAttack(r.g, r.me, h) and mod.magic_bonus >= 45.0 and mod.vfx_slot == 1 and mod.vfx_variant == 1 and r.g.fields.list[findFieldByTag(r.g, r.me, K.brush).?].slot == 1);
    goIvern(&r, 1, 6700, 7000, 0.30);
    try expect(blk: {
        var qp = r.g.w.query(&.{.proj});
        while (qp.next()) |pr| if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 1) break :blk pr.get(.proj).arc_h >= 0.5 and pr.get(.proj).arc_h <= 5.0;
        break :blk false;
    });
    r.run(0.15);
    try expect(findFieldByTag(r.g, r.me, K.brush_seed) != null);
    r.run(0.35);
    try expect(findFieldByTag(r.g, r.me, K.brush_seed) == null);
    _ = prepIvern(&r, h, 7400);
    goIvern(&r, 2, 6400, 7000, 0.2);
    try expect(c.hp(r.g, r.me).?.shield > 0 and r.g.fields.list[findFieldByTag(r.g, r.me, K.e_seed).?].slot == 2);
    r.run(2.2);
    try expect(c.hp(r.g, r.me).?.shield > 0 and for (c.buf(r.g, r.me).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(r.me) and bx.time > 0) break true;
    } else false);
    const foe_hp_e = prepIvern(&r, h, 6650);
    goIvern(&r, 2, 6400, 7000, 2.3);
    try expect(r.foeHp(r.foe) < foe_hp_e and r.hasBuff(r.foe, .slow));
    const foe_hp_q = prepIvern(&r, h, 7100);
    goIvern(&r, 0, 7100, 7000, 0.9);
    try expect(r.foeHp(r.foe) < foe_hp_q and r.hasBuff(r.foe, .root));
    goIvern(&r, 0, 7100, 7000, 0.5);
    try expect(r.myPos().x > 6500);
    r.fullMp();
    goIvern(&r, 3, 7000, 7000, 0.2);
    const daisy = c.summon.findOwned(r.g, r.me, K.daisy).?;
    try expect(r.g.aliveUnit(daisy) != null);
    goIvern(&r, 3, 6900, 7200, 0.3);
    const order_idx = findFieldByTag(r.g, r.me, K.daisy_ord).?;
    try expect(r.g.aliveUnit(daisy) != null and r.g.fields.list[order_idx].slot == 3);
    r.g.teleport(r.foe, c.posOf(r.g, daisy).add(.{ .x = 120, .y = 0 }));
    if (c.ord(r.g, daisy)) |do| do.* = .{ .kind = .attack, .target = r.foe };
    r.g.fields.list[order_idx] = .{};
    const smash_end = r.g.time + 3.2;
    while (r.g.time < smash_end and !r.hasBuff(r.foe, .knockup)) r.tick();
    try expect(r.hasBuff(r.foe, .knockup));
    const monster = r.g.spawnMonster(.wolf_big, r.myPos().add(.{ .x = 120, .y = 0 }), 0, 1);
    r.tick();
    const gold0 = h.gold;
    r.attack(monster);
    r.run(3.5);
    r.attack(monster);
    r.run(0.2);
    try expect(h.gold > gold0);
}

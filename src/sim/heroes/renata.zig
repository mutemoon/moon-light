const c = @import("common.zig");

const K = .{ .w_dur = @as(f32, 5.0), .e_rad = @as(f32, 220), .r_spd = @as(f32, 700), .r_rng = @as(f32, 2000), .r_hw = @as(f32, 250), .tag_q = @as(u8, 1), .tag_w = @as(u8, 2), .tag_r = @as(u8, 3) };

pub const def: c.data.HeroDef = .{
    .name = "烈娜塔",
    .title = "炼金男爵",
    .role = "辅助 / 法师",
    .lore = "来自祖安的炼金男爵，以化学科技与杠杆交易操控战场生死。",
    .passive = .{ "杠杆", "普攻标记敌人 6 秒造成最大生命值魔法伤害；友军攻击可引爆印记。" },
    .base = .{ .hp = 545, .mp = 350, .hp_regen = 1.1, .mp_regen = 2.3, .ad = 49, .armor = 27, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 550 },
    .per = .{ .hp = 94, .mp = 50, .hp_regen = 0.11, .mp_regen = 0.1, .ad = 3, .armor = 4.7, .mr = 1.3, .as_pct = 0.021 },
    .projectile_speed = 1800,
    .visual_base = .fiora,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "握手", .desc = "发射钩爪禁锢首名命中敌人 1 秒，可再次施放将其扔向指定方向。", .kind = .special, .style = .bolt_magic, .cd = 16, .mana = 80, .dmg = 80, .dmg_per = 45, .ap = 0.80, .dtype = .magic, .range = 900, .radius = 70, .speed = 1450, .windup = 0.25, .recover = 0.10, .cc = .root, .cc_dur = 1.0 },
        .{ .name = "紧急救援", .desc = "为友军提供攻速与移速加成；致命伤害后复活并持续燃烧，参与击杀可稳住生机。", .kind = .special, .style = .buff_haste, .cd = 28, .cd_per = 1, .mana = 80, .range = 800, .buff_dur = K.w_dur, .windup = 0.05, .recover = 0.05 },
        .{ .name = "忠诚计划", .desc = "发射化学火箭为自身与友军提供护盾，对敌人造成魔法伤害并减速 30%。", .kind = .special, .style = .buff_shield, .cd = 14, .cd_per = 1, .mana = 70, .dmg = 65, .dmg_per = 30, .ap = 0.55, .dtype = .magic, .range = 800, .radius = 90, .speed = 1450, .shield = 50, .shield_per = 15, .windup = 0.25, .recover = 0.10, .cc = .slow, .cc_amt = 0.30, .cc_dur = 2.0 },
        .{ .name = "敌意收购", .desc = "释放化学云雾使敌人陷入狂暴，获得 100% 攻速并被迫攻击最近单位。", .kind = .special, .style = .ult_control, .cd = 150, .cd_per = 20, .mana = 100, .range = K.r_rng, .radius = K.r_hw, .speed = K.r_spd, .windup = 0.75, .recover = 0.25 },
    },
};

fn markDamage(h: *const c.comp.Hero, st: c.data.Stats, max_hp: f32, kind: c.data.UnitKind) f32 {
    const raw = max_hp * ((0.01 + 0.01 * (@as(f32, @floatFromInt(@max(@as(u8, 1), h.level) - 1)) / 17.0)) + 0.02 * (st.ap / 100.0));
    return if (kind.wild()) @min(raw, 300.0) else raw;
}
fn shieldNearby(g: *c.Game, src: c.Entity, team: u8, center: c.Vec2, amount: f32, inc_self: bool) void {
    for (g.heroes[team]) |ally| if (g.aliveUnit(ally)) |u| if ((inc_self and ally.eql(src)) or (!ally.eql(src) and !c.kits.realmIsolated(g, src, ally) and c.posOf(g, ally).dist(center) <= K.e_rad + u.radius)) {
        c.shieldUnit(g, ally, amount, 3.0);
        if (c.buf(g, ally)) |b| for (&b.list) |*bx| if (bx.kind == .shield and bx.src.isNone()) {
            bx.src = src;
        };
    };
}
fn setTag(g: *c.Game, owner: c.Entity, tag: u8, p_opt: ?c.Vec2) void {
    for (&g.fields.list) |*f| if (f.kind != .none and f.owner.eql(owner) and f.tag == tag) {
        if (p_opt) |p| {
            if (f.left > 0) {
                f.p = p;
                f.left = @max(f.left, if (tag == K.tag_r) @as(f32, 0.25) else 0.5);
                return;
            }
        } else f.* = .{};
    };
}
fn beginZombie(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const tu = c.unit(g, target) orelse return;
    const thp = c.hp(g, target) orelse return;
    tu.alive = true;
    thp.hp = thp.max;
    if (c.hero(g, target)) |th| th.respawn = 0;
    c.dyn(h).f[3..6].* = .{ 0, 3.0, thp.max / 3.0 };
    c.dyn(h).u[1] = @truncate(g.team_kills[c.teamOf(g, e)]);
    const p = c.posOf(g, target);
    g.emit(.{ .heal = .{ .p = p, .amount = thp.max } });
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = 150, .a = &def.abilities[1], .src = e, .variant = 1 } });
}
fn clearW(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.f[3..5].* = .{ 0, 0 };
    d.ent[3] = .none;
    setTag(g, e, K.tag_w, null);
}
fn saveZombie(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const target = c.dyn(h).ent[3];
    if (g.aliveUnit(target) != null) if (c.hp(g, target)) |thp| {
        thp.hp = thp.max * 0.20;
        const p = c.posOf(g, target);
        g.emit(.{ .heal = .{ .p = p, .amount = thp.hp } });
        g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = 140, .a = &def.abilities[1], .src = e, .variant = 2 } });
    };
    clearW(g, e, h);
}
fn restoreQCooldown(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    setTag(g, e, K.tag_q, null);
    h.cd[0] = @max(0.0, d.f[2] - d.recast.elapsed);
    d.recast.reset();
    d.ent[2] = .none;
}
fn isBerserk(b: *const c.comp.Buffs, renata: c.Entity) bool {
    if (!b.has(.stun) or !b.has(.stats)) return false;
    for (b.list) |x| if (x.kind == .stats and x.src.eql(renata) and x.stats.as_pct >= 0.99 and x.time > 0) return true;
    return false;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4 or (slot == 0 and c.dynConst(h).recast.active())) return 0;
    return if (slot == 2) c.manaLinear(h.rank[2], 70.0, 10.0) else def.abilities[slot].mana;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 0 or !d.recast.active()) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    const bound = d.ent[2];
    if (g.aliveUnit(bound) == null) {
        restoreQCooldown(g, e, h);
        return false;
    }
    const bp = c.posOf(g, bound);
    const dir = c.dirTo(bp, cursor);
    c.displaceUnit(g, bound, bp.sub(dir.mul(100.0)), 275);
    h.cd[0] = @max(0.0, d.f[2] - d.recast.elapsed);
    d.recast.reset();
    d.u[6] = 1;
    d.f[2] = 275.0 / 1500.0;
    d.pt[0] = dir;
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);
    const p = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            d.ent[1] = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, 1450, 900, 70, false);
            d.pt[0] = c.posOf(g, d.ent[1]);
            d.u[0] = 1;
        },
        1 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            var target = e;
            var best_d = c.std.math.floatMax(f32);
            for (g.heroes[my_team]) |fe| if (g.aliveUnit(fe) != null and c.posOf(g, fe).dist(p) <= 865.0 and c.posOf(g, fe).dist(ctx.cursor) < best_d) {
                target = fe;
                best_d = c.posOf(g, fe).dist(ctx.cursor);
            };
            if (c.buf(g, target)) |tb| {
                tb.add(.{ .kind = .stats, .value = 1, .time = K.w_dur, .stats = .{ .as_pct = ([5]f32{ 0.10, 0.15, 0.20, 0.25, 0.30 })[r] }, .src = e });
                tb.add(.{ .kind = .ms, .value = ([5]f32{ 0.10, 0.125, 0.15, 0.175, 0.20 })[r], .time = K.w_dur, .src = e });
            }
            d.ent[3] = target;
            d.f[3..5].* = .{ K.w_dur, 0 };
            d.u[1] = @truncate(g.team_kills[my_team]);
            const tp = c.posOf(g, target);
            setTag(g, e, K.tag_w, null);
            if (c.spawnZone(g, e, tp, 115.0, K.w_dur + 0.5, .{ .slot = 1, .tag = K.tag_w })) |f| f.target = target;
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 125, .a = &def.abilities[1], .src = e } });
        },
        2 => {
            const shield_amt = 50.0 + 15.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + 0.50 * ctx.stats.ap;
            shieldNearby(g, e, my_team, p, shield_amt, true);
            const dist = @min(800.0, ctx.cursor.sub(p).len());
            const dir = c.dirTo(p, ctx.cursor);
            const dest = p.add(dir.mul(dist));
            const main_proj = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, 1450, @max(60.0, dist), 90, true);
            if (dist >= 80.0) {
                if (g.w.get(main_proj, .proj)) |pr| pr.vfx_variant = 1;
                for ([_]f32{ 48.0, -48.0 }) |side| {
                    const sp = p.add(dir.mul(c.radiusOf(g, e))).add(c.Vec2.init(-dir.y, dir.x).mul(side));
                    const s_len = @max(40.0, dest.sub(sp).len());
                    _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, 0, .{ .start = sp, .dir = dest.sub(sp).mul(1.0 / s_len), .speed = s_len / @max(0.05, dist / 1450.0), .range = s_len, .width = 40, .dtype = .magic, .pierce = false, .blockable = false, .reflectable = false, .no_collide = true });
                }
            }
            d.u[4] = 1;
            d.pt[3] = dest;
            d.f[7..12].* = .{ dist / 1450.0, shield_amt, ctx.dmg, p.x, p.y };
        },
        3 => {
            d.pt[1..3].* = .{ p, c.dirTo(p, ctx.cursor) };
            d.f[6] = K.r_rng;
            d.u[2] = 1;
            d.u[5] = 0;
            setTag(g, e, K.tag_r, null);
            _ = c.spawnZone(g, e, p, K.r_hw, K.r_rng / K.r_spd + 0.3, .{ .slot = 3, .tag = K.tag_r });
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!tu.alive or tu.kind.structure()) return;
    const st = c.st(g, src) orelse return;
    const d = c.dyn(h);
    if (flags.basic and !(d.ent[0].eql(dst) and d.f[0] > 0)) if (c.hp(g, dst)) |dhp| {
        g.hit(.{ .src = src, .dst = dst, .amount = markDamage(h, st.*, dhp.max, tu.kind), .dtype = .magic, .flags = .{ .proc = true }, .style = .fiora_q });
        d.ent[0] = dst;
        d.f[0..2].* = .{ 6.0, dhp.last_hit };
    };
    if (flags.ability and d.u[0] == 1 and c.posOf(g, dst).dist(d.pt[0]) <= 220.0) {
        d.u[0] = 0;
        d.ent[1] = .none;
        d.ent[2] = dst;
        d.f[2] = h.cd[0];
        h.cd[0] = 0;
        d.recast.arm(d.f[2], 1.0, 2);
        setTag(g, src, K.tag_q, null);
        if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), 1200.0, 1.5, 0, .magic)) |ti| {
            g.fields.list[ti].slot = 0;
            g.fields.list[ti].tag = K.tag_q;
        }
    }
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    if (c.dynConst(h).f[3] > 0 and c.dynConst(h).ent[3].eql(e) and c.dynConst(h).f[4] <= 0 and (c.hp(g, e) orelse return).hp <= 0) beginZombie(g, e, h, e);
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (c.dynConst(h).f[3] > 0 and c.dynConst(h).ent[3].eql(e) and c.dynConst(h).f[4] <= 0) beginZombie(g, e, h, e);
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    if (c.hero(g, killer)) |h| if (c.dynConst(h).f[4] > 0) saveZombie(g, killer, h);
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const st = c.st(g, e).?.*;
    const col = c.data.hero(h.kind).color;
    if (h.cast.slot == 0 or h.cast.slot == 2 or h.cast.slot == 3) {
        if (d.u[3] == 0 and h.cast.t > 0) {
            d.u[3] = 1;
            const dir = c.dirTo(my_pos, h.cast.at);
            const dur = h.cast.t + c.dt;
            switch (h.cast.slot) {
                0 => g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = dur, .radius = 900, .width = 70, .dir = dir.angle(), .to = my_pos.add(dir.mul(900)), .team = my_team, .color = col }),
                2 => {
                    const e_dist = @min(800.0, h.cast.at.sub(my_pos).len());
                    const rad = @max(60.0, e_dist);
                    g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = dur, .radius = rad, .width = 90, .dir = dir.angle(), .to = my_pos.add(dir.mul(rad)), .team = my_team, .color = col });
                    g.fx(my_pos.add(dir.mul(e_dist)), .{ .kind = .telegraph_ring, .dur = dur, .radius = K.e_rad, .inner = 90, .team = my_team, .color = col });
                },
                3 => g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = dur, .radius = K.r_rng, .width = K.r_hw, .dir = dir.angle(), .to = my_pos.add(dir.mul(K.r_rng)), .team = my_team, .color = col }),
                else => {},
            }
        }
    } else d.u[3] = 0;
    if (!d.ent[0].isNone()) {
        const mt = d.ent[0];
        c.tickDown(&d.f[0], c.dt);
        if (d.f[0] <= 0 or g.aliveUnit(mt) == null) d.f[0] = 0 else if (c.hp(g, mt)) |mhp| if (mhp.last_hit > d.f[1]) {
            d.f[1] = mhp.last_hit;
            if (!mhp.last_src.isNone() and !mhp.last_src.eql(e) and c.teamOf(g, mhp.last_src) == my_team) {
                g.hit(.{ .src = e, .dst = mt, .amount = markDamage(h, st, mhp.max, c.unit(g, mt).?.kind), .dtype = .magic, .flags = .{ .proc = true }, .style = .fiora_q });
                d.f[0] = 0;
            }
        };
        if (d.f[0] <= 0) d.ent[0] = .none;
    }
    d.u[0] = @intFromBool(d.u[0] == 1 and !d.ent[1].isNone() and g.w.get(d.ent[1], .proj) != null);
    if (d.u[0] == 1) d.pt[0] = c.posOf(g, d.ent[1]) else d.ent[1] = .none;
    if (d.u[6] == 1) {
        const bound = d.ent[2];
        d.f[2] -= c.dt;
        if (d.f[2] > 0 and g.aliveUnit(bound) != null and (if (c.mov(g, bound)) |bm| bm.dash_t > 0 else false)) setTag(g, e, K.tag_q, my_pos) else {
            d.u[6] = 0;
            const land_p = if (c.pos(g, bound)) |bp| bp.p else my_pos;
            const hits = c.effect.queryCircle(g, e, my_team, land_p, 160, .{ .exclude = bound });
            if (hits.len > 0) {
                if (g.aliveUnit(bound) != null) _ = c.applyCc(g, e, bound, .stun, 0.5, 0);
                _ = c.strikeList(g, e, hits, &def.abilities[0], c.abilityOf(h, 0).damage(h.rank[0], st), .{ .kind = .stun, .dur = 0.5 });
            }
            g.emit(.{ .area = .{ .p = land_p, .dir = d.pt[0].angle(), .radius = 160, .a = &def.abilities[0], .src = e } });
            d.ent[2] = .none;
            setTag(g, e, K.tag_q, null);
        }
    } else if (d.recast.active()) {
        if (g.aliveUnit(d.ent[2]) == null or d.recast.tick(c.dt) != null) restoreQCooldown(g, e, h) else setTag(g, e, K.tag_q, my_pos);
    } else setTag(g, e, K.tag_q, null);
    if (d.f[3] > 0) {
        c.tickDown(&d.f[3], c.dt);
        if (c.unit(g, d.ent[3])) |wu| {
            if (!wu.alive) beginZombie(g, e, h, d.ent[3]);
        } else clearW(g, e, h);
        if (d.f[3] <= 0 and d.f[4] <= 0) d.ent[3] = .none;
    }
    if (d.f[4] > 0) {
        if (g.team_kills[my_team] > d.u[1]) saveZombie(g, e, h) else if (g.aliveUnit(d.ent[3]) != null) {
            d.f[4] -= c.dt;
            const whp = c.hp(g, d.ent[3]).?;
            whp.hp -= d.f[5] * c.dt;
            if (whp.hp > 0 and d.f[4] > 0) setTag(g, e, K.tag_w, c.posOf(g, d.ent[3])) else {
                whp.hp = 0;
                const wt_team = c.teamOf(g, d.ent[3]);
                g.hit(.{ .src = if (!whp.last_src.isNone() and c.teamOf(g, whp.last_src) != wt_team) whp.last_src else g.heroes[1 - wt_team][0], .dst = d.ent[3], .amount = 99999.0, .dtype = .true_damage, .flags = .{ .proc = true } });
                clearW(g, e, h);
            }
        } else clearW(g, e, h);
    } else if (d.f[3] > 0 and g.aliveUnit(d.ent[3]) != null) setTag(g, e, K.tag_w, c.posOf(g, d.ent[3])) else setTag(g, e, K.tag_w, null);
    if (d.u[4] == 1) {
        d.f[7] -= c.dt;
        if (d.f[7] <= 0) {
            d.u[4] = 0;
            const start = c.Vec2{ .x = d.f[10], .y = d.f[11] };
            const dest = d.pt[3];
            if (dest.dist(start) > K.e_rad) shieldNearby(g, e, my_team, dest, d.f[8], false);
            for (c.effect.queryCircle(g, e, my_team, dest, K.e_rad, .{}).slice()) |tgt| if (c.Vec2.segDist(c.posOf(g, tgt), start, dest) > 90.0 + c.radiusOf(g, tgt)) c.abilities.strike(g, e, tgt, &def.abilities[2], d.f[9]);
            g.emit(.{ .area = .{ .p = dest, .dir = c.dirTo(start, dest).angle(), .radius = K.e_rad, .a = &def.abilities[2], .src = e } });
        }
    }
    if (d.u[2] == 1) {
        const step_dist = @min(d.f[6], K.r_spd * c.dt);
        const next_p = d.pt[1].add(d.pt[2].mul(step_dist));
        if (if (g.fields.checkProjectile(my_team, d.pt[1], next_p, K.r_hw)) |hit| (hit.kind == .block_proj or hit.kind == .intercept_first_proj) else false) d.f[6] = 0 else {
            const dur = ([3]f32{ 1.25, 1.75, 2.25 })[c.rankIdx(h.rank[3], 3)];
            for (c.effect.queryRect(g, e, my_team, d.pt[1], d.pt[2].angle(), step_dist + 40.0, K.r_hw, .{}).slice()) |tgt| {
                const tb = c.buf(g, tgt) orelse continue;
                if (!isBerserk(tb, e) and c.applyCc(g, e, tgt, .stun, dur, 0)) {
                    tb.add(.{ .kind = .stats, .value = 1, .time = dur, .stats = .{ .as_pct = 1.0 }, .src = e });
                    g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = d.pt[2].angle(), .radius = 130, .a = &def.abilities[3], .src = e } });
                }
            }
            d.pt[1] = next_p;
            d.f[6] -= step_dist;
        }
        if (d.f[6] <= 0) {
            d.u[2] = 0;
            setTag(g, e, K.tag_r, null);
        } else {
            d.u[5] +%= 1;
            if (d.u[5] % 3 == 1) g.emit(.{ .area = .{ .p = next_p, .dir = d.pt[2].angle(), .radius = K.r_hw, .a = &def.abilities[3], .src = e, .variant = 1 } });
            setTag(g, e, K.tag_r, next_p);
        }
    } else setTag(g, e, K.tag_r, null);
    var bq = g.w.query(&.{ .unit, .pos, .health, .stats, .buffs });
    while (bq.next()) |r| {
        const bu = r.get(.unit);
        if (!bu.alive or bu.team == my_team or bu.kind.structure() or !isBerserk(r.get(.buffs), e)) continue;
        const bpos = r.get(.pos);
        const bst = r.get(.stats).*;
        var best: [2]struct { e: c.Entity, d: f32 } = .{ .{ .e = .none, .d = 1200.0 }, .{ .e = .none, .d = c.std.math.floatMax(f32) } };
        var vq = g.w.query(&.{ .unit, .pos, .health });
        while (vq.next()) |vr| {
            const vu = vr.get(.unit);
            if (vr.e.eql(r.e) or !vu.alive or vu.kind.structure()) continue;
            const dist = vr.get(.pos).p.dist(bpos.p) - vu.radius;
            if (vu.team == bu.team and dist < best[0].d) best[0] = .{ .e = vr.e, .d = dist };
            if (dist < best[1].d) best[1] = .{ .e = vr.e, .d = dist };
        }
        const victim = if (!best[0].e.isNone()) best[0].e else best[1].e;
        if (victim.isNone()) continue;
        const vp = c.posOf(g, victim);
        const vu = c.unit(g, victim).?;
        const bdir = c.dirTo(bpos.p, vp);
        bpos.face = bdir.angle();
        if (bpos.p.dist(vp) > bst.range + bu.radius + vu.radius) {
            bpos.p = c.kits.clampPos(g, r.e, g.nav.snap(bpos.p.add(bdir.mul(bst.ms * c.dt))));
            continue;
        }
        const bat = c.atk(g, r.e) orelse continue;
        bat.cd -= c.dt;
        if (bat.cd > 0) continue;
        bat.cd = bst.attackPeriod();
        bat.anim = 1.0;
        g.hit(.{ .src = if (vu.team != my_team) e else r.e, .dst = victim, .amount = bst.ad, .dtype = .physical, .flags = .{ .basic = true, .proc = true } });
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => if (c.dynConst(ctx.h).recast.active()) ctx.cast(ctx.p) else c.aiLead(ctx, ctx.a.range * 0.9, 0.2),
        1 => if (c.hp(ctx.g, ctx.e)) |mh| (if (ctx.dist <= ctx.st.range + 200.0 and (mh.hp < mh.max * 0.55 or ctx.ehp.hp < ctx.ehp.max * 0.55)) ctx.cast(ctx.p) else false) else false,
        3 => if (ctx.dist <= 1600.0 and ctx.ehp.hp < ctx.ehp.max * 0.85) ctx.cast(ctx.tp.add(ctx.vel.mul(0.25))) else false,
        else => c.aiLead(ctx, ctx.a.range * 0.9, 0.2),
    };
}

fn renataRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.renata);
    r.maxFoe();
    r.foeAt(fx, 7000);
    r.run(0.05);
    r.fullMp();
    return r;
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn exp(ok: bool) !void {
    return c.std.testing.expect(ok);
}
fn hasTagField(r: *const c.Rig, tag: u8) bool {
    for (r.g.fields.list) |f| if (f.kind != .none and f.left > 0 and f.owner.eql(r.me) and f.tag == tag) return true;
    return false;
}

test "renata Q1 roots and Q2 throws enemy" {
    var r = try renataRig(6800);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 6800, .y = 7000 }, 0.10);
    try exp(r.hasFx(.telegraph_rect));
    r.run(0.45);
    try exp(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .root) and h.kit.dyn.recast.active() and hasTagField(&r, K.tag_q));
    go(&r, 0, .{ .x = 6800, .y = 7500 }, 0.3);
    try exp(r.foePos().y > 7050.0 and !hasTagField(&r, K.tag_q) and h.cd[0] > 5.0);
}
test "renata passive mark detonates on ally basic attack" {
    var r = try renataRig(6700);
    defer r.deinit();
    r.g.teleport(r.ally, .{ .x = 6550, .y = 7000 });
    r.run(0.05);
    const h = c.hero(r.g, r.me).?;
    r.attack(r.foe);
    r.run(0.8);
    r.stop();
    try exp(h.kit.dyn.ent[0].eql(r.foe) and h.kit.dyn.f[0] > 0);
    const hp0 = r.foeHp(r.foe);
    r.g.command(r.ally, .{ .attack = r.foe });
    r.run(1.0);
    try exp(r.foeHp(r.foe) < hp0 and h.kit.dyn.ent[0].isNone());
}
test "renata W revives on lethal damage and burns down" {
    var r = try renataRig(6700);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    go(&r, 1, r.myPos(), 0.3);
    try exp(c.st(r.g, r.me).?.as_pct >= 0.29 and h.kit.dyn.f[3] > 0 and hasTagField(&r, K.tag_w));
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 99999.0, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.15);
    try exp(r.g.aliveUnit(r.me) != null and h.kit.dyn.f[4] > 0);
    r.run(3.2);
    try exp(r.g.aliveUnit(r.me) == null);
}
test "renata E shields self and damages/slows enemy" {
    var r = try renataRig(6750);
    defer r.deinit();
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 6750, .y = 7180 });
    r.run(0.05);
    const hp1 = r.foeHp(r.foe);
    const hp2 = r.foeHp(foe2);
    go(&r, 2, .{ .x = 6750, .y = 7000 }, 0.10);
    try exp(r.hasFx(.telegraph_ring));
    r.run(0.55);
    try exp(c.hp(r.g, r.me).?.shield > 0 and r.foeHp(r.foe) < hp1 and r.foeHp(foe2) < hp2 and r.hasBuff(r.foe, .slow));
}
test "renata R berserks enemy with +100% AS" {
    var r = try renataRig(6700);
    defer r.deinit();
    const base_as = c.st(r.g, r.foe).?.as_pct;
    go(&r, 3, .{ .x = 6700, .y = 7000 }, 0.50);
    try exp(r.hasFx(.telegraph_rect) and !r.hasBuff(r.foe, .stun));
    r.run(0.90);
    try exp(r.hasBuff(r.foe, .stun) and c.st(r.g, r.foe).?.as_pct >= base_as + 0.99);
}

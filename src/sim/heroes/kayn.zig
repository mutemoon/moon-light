const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const effect = c.effect;
const map = c.game.map;

const DYN_E_T: usize = 0;
const DYN_E_OUT: usize = 1;
const DYN_SA_T: usize = 2;
const DYN_SA_CD: usize = 3;
const DYN_SA_COMBAT: usize = 4;
const DYN_R_INFEST_T: usize = 5;
const DYN_W_SHADOW_T: usize = 6;
const DYN_MARK_T0: usize = 7; // slots 7, 8, 9 correspond to ent[1], ent[2], ent[3]
const DYN_R_HEAL_WIN: usize = 10;
const DYN_E_CONTOUR_T: usize = 11;

const U_Q_SPIN: usize = 0;
const U_Q_RANK: usize = 1;
const U_E_RANK: usize = 2;
const U_E_HEALED: usize = 3;
const U_E_MOVING: usize = 4;
const U_R_RANK: usize = 5;
const U_W_RANK: usize = 6;
const U_W_TELEGRAPH: usize = 7;

const R_MARK_BUFF_VAL: f32 = 77.0;

const ORB_THRESHOLD: u16 = 1000;

pub const def: data.HeroDef = .{
    .name = "凯隐",
    .title = "暗影收割者",
    .role = "近战 · 刺客战士",
    .lore = "凡躯握魔镰，暗影与暗裔在刃锋间角力，胜者将重塑他的形态。",
    .passive = .{ "暗裔之镰", "对英雄造成伤害积蓄灵珠解锁变身：暗影刺客（蓝凯）获开战额外魔伤与技能强化；暗裔杀手（红凯）获技能吸血与百分比生命重创" },
    .base = .{ .hp = 650, .mp = 410, .hp_regen = 1.6, .mp_regen = 2.3, .ad = 68, .armor = 38, .mr = 32, .attack_speed = 0.669, .ms = 340, .range = 175 },
    .per = .{ .hp = 109, .mp = 50, .hp_regen = 0.14, .mp_regen = 0.14, .ad = 3.3, .armor = 4.5, .mr = 2.05, .as_pct = 0.027 },
    .projectile_speed = 0,
    .visual_base = .ash,
    .abilities = .{
        .{ .style = .dash_strike, .windup = 0, .recover = 0.10, .name = "收割斩", .desc = "突刺并旋斩造成两段物理伤害，可翻越薄墙；红凯附带目标最大生命值物理伤害", .kind = .special, .cd = 7, .cd_per = 0.5, .mana = 40, .dmg = 75, .dmg_per = 30, .ad = 0.85, .range = 350, .radius = 350 },
        .{ .style = .arc_slash, .windup = 0.55, .recover = 0.10, .name = "刀锋之掠", .desc = "向前挥镰造成物理伤害并减速 90%；蓝凯可移动施法且增距，红凯额外击飞 0.75 秒", .kind = .special, .cd = 13, .cd_per = 1, .mana = 55, .dmg = 85, .dmg_per = 45, .ad = 1.10, .range = 700, .radius = 95, .cc = .slow, .cc_amt = 0.90, .cc_dur = 1.5 },
        .{ .style = .buff_haste, .windup = 0, .recover = 0, .name = "影步", .desc = "幽灵穿墙并加速，首次入墙回血；蓝凯冷却大减、移速暴涨且免疫减速", .kind = .special, .cd = 21, .cd_per = 2, .mana = 40, .range = 400 },
        .{ .style = .ult_burst, .windup = 0, .recover = 0.10, .name = "暗影寄生", .desc = "寄生被伤害标记的敌方英雄至多 2.5 秒期间不可选中，再按或期满爆出；蓝凯增距并刷新被动，红凯附最大生命伤并回复 50% 伤害量", .kind = .special, .cd = 120, .cd_per = 20, .mana = 40, .dmg = 300, .dmg_per = 50, .ad = 1.50, .range = 550, .radius = 550 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .boots, .eclipse, .ionian_boots, .bastionbreaker, .black_cleaver, .deaths_dance, .steraks_gage },
};

/// 0 = base, 1 = shadow assassin (blue), 2 = darkin / rhaast (red).
pub fn formOf(h: *const comp.Hero) u8 {
    return @truncate(c.dynConst(h).perm_u & 3);
}

fn setForm(h: *comp.Hero, form: u8) void {
    const d = c.dyn(h);
    const prog = @max(ORB_THRESHOLD, d.perm_u >> 2);
    d.perm_u = (prog << 2) | (form & 3);
    if (form == 1) {
        d.f[DYN_SA_T] = 3.0;
        d.f[DYN_SA_CD] = 8.0;
    }
}

fn isMagicHero(kind: data.HeroKind) bool {
    const hd = data.hero(kind);
    var mag_n: u8 = 0;
    var phys_n: u8 = 0;
    var sum_ap: f32 = 0;
    var sum_ad: f32 = 0;
    for (hd.abilities) |a| {
        if (a.dmg <= 0 and a.ad <= 0 and a.ap <= 0) continue;
        if (a.dtype == .magic) mag_n += 1 else if (a.dtype == .physical) phys_n += 1;
        sum_ap += a.ap;
        sum_ad += a.ad;
    }
    return mag_n > phys_n or (mag_n == phys_n and sum_ap > sum_ad);
}

fn rRange(h: *const comp.Hero) f32 {
    return if (formOf(h) == 1) 750.0 else 550.0;
}

fn wRange(h: *const comp.Hero) f32 {
    return if (formOf(h) == 1) 900.0 else 700.0;
}

fn findMarkedTarget(g: *Game, e: Entity, h: *const comp.Hero, cursor: ?Vec2) Entity {
    const d = c.dynConst(h);
    const p = c.posOf(g, e);
    const max_r = rRange(h);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.f[DYN_MARK_T0 + i] <= 0) continue;
        const cand = d.ent[1 + i];
        if (cand.isNone() or g.aliveUnit(cand) == null) continue;
        const u = g.w.get(cand, .unit) orelse continue;
        if (u.team == c.teamOf(g, e)) continue;
        if (c.kits.realmIsolated(g, e, cand)) continue;
        const cp = c.posOf(g, cand);
        if (cp.dist(p) > max_r + u.radius) continue;
        const score = if (cursor) |cur| cp.dist(cur) else cp.dist(p);
        if (score < best_score) {
            best_score = score;
            best = cand;
        }
    }
    return best;
}

fn qStrike(g: *Game, e: Entity, h: *const comp.Hero, rank: u8, targets: effect.TargetList, a: *const data.Ability, base_dmg: f32) void {
    const form = formOf(h);
    const hp_pct = 0.04 + 0.005 * @as(f32, @floatFromInt(rank -| 1));
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        var dmg = base_dmg;
        if (form == 2) {
            if (g.w.get(dst, .health)) |thp| dmg += thp.max * hp_pct;
        }
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
    }
}

fn fireW(g: *Game, e: Entity, h: *const comp.Hero, origin: Vec2, dir: Vec2, rank: u8) void {
    const a = &def.abilities[1];
    const st = (g.w.get(e, .stats) orelse return).*;
    const dmg = a.damage(rank, st);
    const len = wRange(h);
    const form = formOf(h);
    g.emit(.{ .area = .{ .p = origin, .dir = dir.angle(), .radius = len, .a = a, .src = e, .variant = if (form == 1) 1 else 0 } });
    const targets = effect.queryRect(g, e, c.teamOf(g, e), origin, dir.angle(), len, a.radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
        _ = effect.applyCc(g, e, dst, .slow, 1.5, 0.90);
        if (form == 2) _ = effect.applyCc(g, e, dst, .knockup, 0.75, 1.0);
    }
}

fn eruptR(g: *Game, e: Entity, h: *comp.Hero, opt_cursor: ?Vec2) void {
    const d = c.dyn(h);
    const target = d.ent[0];
    const rank = @max(@as(u8, 1), d.u[U_R_RANK]);
    d.f[DYN_R_INFEST_T] = 0;
    d.ent[0] = .none;
    g.fields.clearSlot(g, e, 3);

    const form = formOf(h);
    const pos = g.w.get(e, .pos) orelse return;
    const tp = if (!target.isNone() and g.aliveUnit(target) != null) c.posOf(g, target) else pos.p;
    const exit_dir = if (opt_cursor) |cur| (if (cur.dist(tp) > 10.0) c.dirTo(tp, cur) else d.pt[1]) else d.pt[1];
    const exit_dist: f32 = if (form == 1) 400.0 else 250.0;
    const raw_exit = tp.add(exit_dir.mul(exit_dist));
    const safe_exit = c.kits.clampPos(g, e, g.nav.snap(.{
        .x = std.math.clamp(raw_exit.x, 50.0, map.wf - 50.0),
        .y = std.math.clamp(raw_exit.y, 50.0, map.hf - 50.0),
    }));
    pos.p = safe_exit;
    pos.prev = safe_exit;
    pos.face = exit_dir.angle();

    const a = &def.abilities[3];
    const st = (g.w.get(e, .stats) orelse return).*;
    var dmg = a.damage(rank, st);
    if (!target.isNone() and g.aliveUnit(target) != null) {
        if (form == 2) {
            if (g.w.get(target, .health)) |thp| dmg += thp.max * 0.20;
            d.f[DYN_R_HEAL_WIN] = 0.1;
        }
        g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
    }
    if (form == 1) {
        d.f[DYN_SA_CD] = 0;
        d.f[DYN_SA_T] = 3.0;
    }
    g.emit(.{ .area = .{ .p = tp, .dir = exit_dir.angle(), .radius = 220, .a = a, .src = e, .variant = if (form == 2) 3 else 2 } });
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    return switch (sp.origin_slot) {
        1 => 55.0 - 5.0 * @as(f32, @floatFromInt(sp.rank -| 1)),
        else => sp.def.mana,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[DYN_E_T] > 0) {
        const ms_mult: f32 = if (formOf(h) == 1) 2.10 else 1.40;
        s.ms *= ms_mult;
    }
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[DYN_E_T] > 0;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).f[DYN_R_INFEST_T] > 0;
}

pub fn onIncomingCc(g: *const Game, dst: Entity, h: *comp.Hero, cc: data.Cc) bool {
    _ = g;
    _ = dst;
    return c.dynConst(h).f[DYN_E_T] > 0 and formOf(h) == 1 and cc == .slow;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return c.dynConst(h).f[DYN_E_T] > 0 and (slot == 0 or slot == 1 or slot == 3);
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    const d = c.dynConst(h);
    if (d.f[DYN_R_INFEST_T] > 0) return slot == 3;
    if (slot == 0) {
        if (g.w.get(e, .buffs)) |b| if (effect.blocksDash(b)) return false;
    }
    if (slot == 3) {
        return !findMarkedTarget(g, e, h, cursor).isNone();
    }
    return true;
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    const d = c.dyn(h);
    if (d.f[DYN_R_INFEST_T] > 0) return true;
    if (d.f[DYN_E_T] <= 0) return false;

    const pos = g.w.get(e, .pos) orelse return false;
    const clamped: Vec2 = .{
        .x = std.math.clamp(p.x, 50.0, map.wf - 50.0),
        .y = std.math.clamp(p.y, 50.0, map.hf - 50.0),
    };
    if (!g.nav.los(pos.p, clamped) or map.wall(pos.p) or map.wall(clamped)) {
        d.pt[0] = clamped;
        d.u[U_E_MOVING] = 1;
        return true;
    }
    d.u[U_E_MOVING] = 0;
    return false;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (slot == 3 and d.f[DYN_R_INFEST_T] > 0) {
        eruptR(g, e, h, cursor);
        return true;
    }
    if (slot == 1 and formOf(h) == 1 and d.f[DYN_R_INFEST_T] <= 0) {
        if (!c.abilities.ready(h, 1)) return false;
        const b = g.w.get(e, .buffs) orelse return false;
        if (effect.blocksCast(b)) return false;
        if (h.cast_lock > 0) return false;

        const pos = g.w.get(e, .pos) orelse return false;
        var st = (g.w.get(e, .stats) orelse return false).*;
        st.haste += c.items.extraAbilityHaste(h, 1);
        const sp = c.spellbook.resolveSlot(h, 1);

        if (g.w.get(e, .unit)) |u| u.reveal = 1.2;
        h.mp -= manaCost(h, 1);
        h.cd[1] = sp.def.cooldown(sp.rank, st);
        h.cd_max[1] = h.cd[1];
        h.recall = 0;
        const dir = c.dirTo(pos.p, cursor);
        const len = wRange(h);
        g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = pos.p, .dir = dir.angle(), .a = sp.def, .variant = 1 } });
        g.fx(pos.p, .{
            .kind = .telegraph_rect,
            .dur = 0.55,
            .radius = len,
            .width = sp.def.radius,
            .dir = dir.angle(),
            .to = pos.p.add(dir.mul(len)),
            .team = c.teamOf(g, e),
            .color = style.vfx_pal.ice,
        });

        d.f[DYN_W_SHADOW_T] = 0.55;
        d.u[U_W_RANK] = sp.rank;
        d.pt[2] = pos.p;
        d.pt[3] = dir;
        return true;
    }
    return false;
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = max_hp;
    _ = dtype;
    if (dealt <= 0) return;
    const hp = g.w.get(e, .health) orelse return;
    if (!hp.last_src.isNone()) {
        if (g.w.get(hp.last_src, .unit)) |su| {
            if (su.kind == .hero) c.dyn(h).f[DYN_SA_COMBAT] = 1.0;
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (dealt <= 0 or tu.kind != .hero) return;
    const d = c.dyn(h);
    d.f[DYN_SA_COMBAT] = 1.0;

    // Passive mark for R (3.15s)
    var mark_slot: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[1 + i].eql(dst)) {
            mark_slot = i;
            break;
        }
        if (d.f[DYN_MARK_T0 + i] < oldest_t) {
            oldest_t = d.f[DYN_MARK_T0 + i];
            mark_slot = i;
        }
    }
    d.ent[1 + mark_slot] = dst;
    d.f[DYN_MARK_T0 + mark_slot] = 3.15;
    if (g.w.get(dst, .buffs)) |tb| {
        var found = false;
        for (&tb.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - R_MARK_BUFF_VAL) < 0.02) {
                bx.time = 3.15;
                bx.dur = 3.15;
                found = true;
                break;
            }
        }
        if (!found) tb.add(.{ .kind = .stats, .value = R_MARK_BUFF_VAL, .time = 3.15, .dur = 3.15, .src = src });
    }

    var form = formOf(h);
    if (form == 0) {
        if (g.w.get(dst, .hero)) |eh| {
            const pts_f = @max(1.0, dealt * (1.0 + g.time / 180.0));
            if (isMagicHero(eh.kind)) d.perm_f -= pts_f else d.perm_f += pts_f;
            const cur: u32 = d.perm_u >> 2;
            const add_u: u32 = @intFromFloat(pts_f);
            const next_pts: u16 = @intCast(@min(@as(u32, 16000), cur + add_u));
            if (next_pts >= ORB_THRESHOLD) {
                const new_form: u16 = if (d.perm_f >= 0) 1 else 2;
                d.perm_u = (next_pts << 2) | new_form;
                form = @truncate(new_form);
                if (form == 1) {
                    d.f[DYN_SA_T] = 3.0;
                    d.f[DYN_SA_CD] = 8.0;
                }
                g.emit(.{ .form_swap = .{ .src = src, .form = form } });
            } else {
                d.perm_u = (next_pts << 2);
            }
        }
    }

    if (form == 1 and !flags.proc) {
        if (d.f[DYN_SA_T] <= 0 and d.f[DYN_SA_CD] <= 0) {
            d.f[DYN_SA_T] = 3.0;
            d.f[DYN_SA_CD] = 8.0;
        }
        if (d.f[DYN_SA_T] > 0) {
            const pct = 0.15 + 0.015 * @as(f32, @floatFromInt(h.level -| 1));
            g.hit(.{ .src = src, .dst = dst, .amount = dealt * pct, .dtype = .magic, .flags = .{ .proc = true } });
        }
    } else if (form == 2 and flags.ability and !flags.proc) {
        if (d.f[DYN_R_HEAL_WIN] > 0) {
            _ = effect.healUnit(g, src, src, dealt * 0.50);
            d.f[DYN_R_HEAL_WIN] = 0;
        } else {
            _ = effect.healUnit(g, src, src, dealt * 0.25);
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const form = formOf(h);

    for (0..3) |i| {
        if (d.f[DYN_MARK_T0 + i] > 0) {
            d.f[DYN_MARK_T0 + i] = @max(0, d.f[DYN_MARK_T0 + i] - c.dt);
            if (d.f[DYN_MARK_T0 + i] <= 0) d.ent[1 + i] = .none;
        }
    }
    if (d.f[DYN_R_HEAL_WIN] > 0) d.f[DYN_R_HEAL_WIN] = @max(0, d.f[DYN_R_HEAL_WIN] - c.dt);

    if (d.f[DYN_SA_T] > 0) d.f[DYN_SA_T] = @max(0, d.f[DYN_SA_T] - c.dt);
    if (d.f[DYN_SA_COMBAT] > 0) {
        d.f[DYN_SA_COMBAT] = @max(0, d.f[DYN_SA_COMBAT] - c.dt);
    } else if (form == 1 and d.f[DYN_SA_T] <= 0 and d.f[DYN_SA_CD] > 0) {
        d.f[DYN_SA_CD] = @max(0, d.f[DYN_SA_CD] - c.dt);
    }

    if (d.f[DYN_W_SHADOW_T] > 0) {
        d.f[DYN_W_SHADOW_T] -= c.dt;
        if (d.f[DYN_W_SHADOW_T] <= 0) {
            d.f[DYN_W_SHADOW_T] = 0;
            fireW(g, e, h, d.pt[2], d.pt[3], @max(@as(u8, 1), d.u[U_W_RANK]));
        }
    }

    const pos = g.w.get(e, .pos) orelse return;
    const m = g.w.get(e, .mover) orelse return;
    const b = g.w.get(e, .buffs) orelse return;

    // Emit W telegraph_rect once during windup
    if (h.cast.slot == 1) {
        if (d.u[U_W_TELEGRAPH] == 0) {
            d.u[U_W_TELEGRAPH] = 1;
            const w_dir = c.dirTo(pos.p, h.cast.at);
            const len = wRange(h);
            g.fx(pos.p, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = len,
                .width = def.abilities[1].radius,
                .dir = w_dir.angle(),
                .to = pos.p.add(w_dir.mul(len)),
                .team = c.teamOf(g, e),
                .color = if (form == 1) style.vfx_pal.ice else style.vfx_pal.blood,
            });
        }
    } else {
        d.u[U_W_TELEGRAPH] = 0;
    }

    // R Infest
    if (d.f[DYN_R_INFEST_T] > 0) {
        const tgt = d.ent[0];
        if (tgt.isNone() or g.aliveUnit(tgt) == null) {
            d.f[DYN_R_INFEST_T] = 0;
            d.ent[0] = .none;
            g.fields.clearSlot(g, e, 3);
            pos.p = g.nav.snap(pos.p);
            pos.prev = pos.p;
        } else {
            const tp = c.posOf(g, tgt);
            pos.p = tp;
            pos.prev = tp;
            c.movement.stop(m);
            m.dash_t = 0;
            d.f[DYN_R_INFEST_T] -= c.dt;
            if (d.f[DYN_R_INFEST_T] <= 0) eruptR(g, e, h, null);
        }
        return;
    }

    // Q spin landing
    if (d.u[U_Q_SPIN] != 0 and m.dash_t <= 0) {
        d.u[U_Q_SPIN] = 0;
        const qr = @max(@as(u8, 1), d.u[U_Q_RANK]);
        const qa = &def.abilities[0];
        const st = (g.w.get(e, .stats) orelse return).*;
        const dmg = qa.damage(qr, st);
        g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 350, .a = qa, .src = e, .variant = 2 } });
        const targets = effect.queryCircle(g, e, c.teamOf(g, e), pos.p, 350.0, .{});
        qStrike(g, e, h, qr, targets, qa, dmg);
    }

    // E Shadow Step
    if (d.f[DYN_E_T] > 0) {
        if (effect.blocksMove(b) or b.has(.silence)) {
            d.f[DYN_E_T] = 0;
            d.f[DYN_E_OUT] = 0;
            d.f[DYN_E_CONTOUR_T] = 0;
            d.u[U_E_MOVING] = 0;
            if (!g.nav.walkable(pos.p)) {
                m.dash_t = 0;
                pos.p = g.nav.snap(pos.p);
            }
            return;
        }
        d.f[DYN_E_CONTOUR_T] -= c.dt;
        if (d.f[DYN_E_CONTOUR_T] <= 0) {
            d.f[DYN_E_CONTOUR_T] = 0.14;
            g.fx(pos.p, .{ .kind = .wall_contour, .dur = 0.22, .radius = 750, .color = style.vfx_pal.ice });
        }
        if (map.wall(pos.p)) {
            d.f[DYN_E_OUT] = 0;
            if (d.u[U_E_HEALED] == 0) {
                d.u[U_E_HEALED] = 1;
                const er = @max(@as(u8, 1), d.u[U_E_RANK]);
                const st = (g.w.get(e, .stats) orelse return).*;
                const heal_amt = 80.0 + 10.0 * @as(f32, @floatFromInt(er - 1)) + 0.40 * st.ap;
                _ = effect.healUnit(g, e, e, heal_amt);
                g.fx(pos.p, .{ .kind = .burst, .dur = 0.35, .radius = 130, .color = style.vfx_pal.ice });
            }
        } else {
            d.f[DYN_E_OUT] += c.dt;
        }

        d.f[DYN_E_T] -= c.dt;
        if (d.f[DYN_E_T] <= 0 or d.f[DYN_E_OUT] >= 1.5) {
            d.f[DYN_E_T] = 0;
            d.f[DYN_E_OUT] = 0;
            d.f[DYN_E_CONTOUR_T] = 0;
            d.u[U_E_MOVING] = 0;
            if (!g.nav.walkable(pos.p)) {
                m.dash_t = 0;
                pos.p = g.nav.snap(pos.p);
            }
        } else if (d.u[U_Q_SPIN] == 0) {
            if (d.u[U_E_MOVING] != 0) {
                const dest = d.pt[0];
                const delta = dest.sub(pos.p);
                const spd = g.w.get(e, .stats).?.ms;
                if (delta.len() <= @max(15.0, spd * c.dt) and (g.nav.walkable(dest) and !map.wall(dest))) {
                    d.u[U_E_MOVING] = 0;
                    m.dash_t = 0;
                } else if (delta.len() <= spd * c.dt) {
                    pos.p = dest;
                    d.u[U_E_MOVING] = 0;
                    m.dash_t = c.dt * 2.0;
                    m.dash_vel = Vec2.fromAngle(pos.face).mul(0.01);
                    m.dash_slot = 255;
                } else if (g.nav.walkable(pos.p) and g.nav.walkable(dest) and !map.wall(dest) and g.nav.los(pos.p, dest)) {
                    d.u[U_E_MOVING] = 0;
                    m.dash_t = 0;
                    if (g.w.get(e, .order)) |o| {
                        if (o.kind == .idle) o.* = .{ .kind = .move, .point = dest };
                    }
                } else {
                    m.dash_t = c.dt * 2.0;
                    m.dash_vel = delta.norm().mul(spd);
                    m.dash_slot = 255;
                }
            } else if (!g.nav.walkable(pos.p)) {
                m.dash_t = c.dt * 2.0;
                m.dash_vel = Vec2.fromAngle(pos.face).mul(0.01);
                m.dash_slot = 255;
            }
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            const m = ctx.g.w.get(ctx.e, .mover).?;
            if (effect.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = 350.0, .speed = 1400.0, .slot = 255, .min_dist = 50.0, .wall_mode = .cross_if_landable })) {
                const end = p.add(m.dash_vel.mul(m.dash_t));
                const delta = end.sub(p);
                ctx.g.emit(.{ .area = .{ .p = p, .dir = delta.angle(), .radius = 120, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
                const targets = effect.queryRect(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), p, delta.angle(), @max(delta.len(), 120.0), 120.0, .{});
                qStrike(ctx.g, ctx.e, ctx.h, ctx.spell.rank, targets, ctx.spell.def, ctx.dmg);
                d.u[U_Q_SPIN] = 1;
                d.u[U_Q_RANK] = ctx.spell.rank;
                ctx.h.cast_lock = @max(ctx.h.cast_lock, m.dash_t + 0.08);
            } else {
                const face = if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face else 0;
                ctx.g.emit(.{ .area = .{ .p = p, .dir = face, .radius = 350, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
                const targets = effect.queryCircle(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), p, 350.0, .{});
                qStrike(ctx.g, ctx.e, ctx.h, ctx.spell.rank, targets, ctx.spell.def, ctx.dmg);
                qStrike(ctx.g, ctx.e, ctx.h, ctx.spell.rank, targets, ctx.spell.def, ctx.dmg);
            }
        },
        1 => {
            const dir = c.dirTo(p, ctx.cursor);
            fireW(ctx.g, ctx.e, ctx.h, p, dir, ctx.spell.rank);
        },
        2 => {
            const er = ctx.spell.rank;
            d.f[DYN_E_T] = 7.0 + 0.5 * @as(f32, @floatFromInt(er - 1));
            d.f[DYN_E_OUT] = 0;
            d.f[DYN_E_CONTOUR_T] = 0.14;
            d.u[U_E_RANK] = er;
            d.u[U_E_HEALED] = 0;
            ctx.g.fx(p, .{ .kind = .wall_contour, .dur = 0.25, .radius = 750, .color = style.vfx_pal.ice });
            if (formOf(ctx.h) == 1) {
                ctx.h.cd[ctx.slot] *= 0.45;
                ctx.h.cd_max[ctx.slot] = ctx.h.cd[ctx.slot];
                if (ctx.g.w.get(ctx.e, .buffs)) |b| b.remove(.slow);
            }
        },
        3 => {
            const target = findMarkedTarget(ctx.g, ctx.e, ctx.h, ctx.cursor);
            if (target.isNone()) return;
            const tp = c.posOf(ctx.g, target);
            d.ent[0] = target;
            d.f[DYN_R_INFEST_T] = 2.5;
            d.u[U_R_RANK] = ctx.spell.rank;
            d.pt[1] = c.dirTo(p, tp);
            d.f[DYN_E_T] = 0;
            d.f[DYN_E_CONTOUR_T] = 0;
            d.u[U_E_MOVING] = 0;
            if (ctx.g.w.get(ctx.e, .mover)) |m| {
                c.movement.stop(m);
                m.dash_t = 0;
            }
            if (ctx.g.w.get(ctx.e, .pos)) |pos| {
                pos.p = tp;
                pos.prev = tp;
            }
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = d.pt[1].angle(), .radius = 160, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            if (ctx.g.fields.spawnGroundZone(ctx.e, c.teamOf(ctx.g, ctx.e), tp, 115.0, 2.5, 0, 0, .physical)) |idx| {
                ctx.g.fields.list[idx].slot = 3;
                ctx.g.fields.list[idx].follow_target = true;
                ctx.g.fields.list[idx].target = target;
                ctx.g.fields.list[idx].dir = d.pt[1].angle() - 0.35;
            }
            if (formOf(ctx.h) == 1) {
                ctx.h.cd[ctx.slot] *= 0.75;
                ctx.h.cd_max[ctx.slot] = ctx.h.cd[ctx.slot];
            }
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = a;
    const d = c.dynConst(h);
    if (d.f[DYN_R_INFEST_T] > 0) {
        if (slot == 3 and d.f[DYN_R_INFEST_T] < 1.8) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        }
        return false;
    }
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        2 => if (dist > st.range + 150.0 and dist < 900.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        1 => if (dist <= wRange(h) * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        0 => if (dist <= 400.0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        3 => if ((ehp.hp < ehp.max * 0.65 or my_hp.hp < my_hp.max * 0.45) and !findMarkedTarget(g, e, h, tp).isNone()) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

fn prepDuel(g: *Game) struct { p: Entity, foe: Entity } {
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const php = g.w.get(p, .health).?;
    php.hp = php.max;
    return .{ .p = p, .foe = foe };
}

test "kayn P: physical damage unlocks Shadow Assassin (blue) with bonus burst" {
    const g = try c.testDuel(.kayn);
    defer g.destroy();
    const d = prepDuel(g);
    const ph = g.w.get(d.p, .hero).?;
    const fhp = g.w.get(d.foe, .health).?;

    // Deal repeated damage to physical hero (warden) to unlock blue form
    for (0..6) |_| {
        fhp.hp = fhp.max;
        g.command(d.p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, d.foe) } });
        c.runSim(g, 0.70);
        ph.cd = @splat(0);
        ph.mp = g.w.get(d.p, .stats).?.mp;
    }
    try std.testing.expectEqual(@as(u8, 1), formOf(ph));
}

test "kayn P: magic damage hero unlocks Darkin (red) and heals on ability damage" {
    const g = try c.testDuel(.kayn);
    defer g.destroy();
    const d = prepDuel(g);
    const ph = g.w.get(d.p, .hero).?;
    const magic_foe = g.heroes[1][4];
    while (g.w.get(magic_foe, .hero).?.level < 18) g.giveXp(magic_foe, 1000);
    g.teleport(magic_foe, .{ .x = 6650, .y = 7000 });
    g.teleport(d.foe, .{ .x = 12000, .y = 12000 });
    g.tick();
    c.runSim(g, 0.05);

    const mhp = g.w.get(magic_foe, .health).?;
    for (0..6) |_| {
        mhp.hp = mhp.max;
        g.command(d.p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, magic_foe) } });
        c.runSim(g, 0.70);
        ph.cd = @splat(0);
        ph.mp = g.w.get(d.p, .stats).?.mp;
    }
    try std.testing.expectEqual(@as(u8, 2), formOf(ph));

    // Red Kayn ability damage heals Kayn
    const php = g.w.get(d.p, .health).?;
    php.hp = php.max * 0.5;
    const hp_before = php.hp;
    mhp.hp = mhp.max;
    g.command(d.p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, magic_foe) } });
    c.runSim(g, 0.70);
    try std.testing.expect(php.hp > hp_before);
}

test "kayn Q: dashes and spins for two hits, and red form deals bonus % max HP damage" {
    const g = try c.testDuel(.kayn);
    defer g.destroy();
    const d = prepDuel(g);
    const ph = g.w.get(d.p, .hero).?;
    const fhp = g.w.get(d.foe, .health).?;

    const hp0 = fhp.hp;
    g.command(d.p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, d.foe) } });
    c.runSim(g, 0.4);
    const base_dmg = hp0 - fhp.hp;
    try std.testing.expect(base_dmg > 180.0);

    // Compare against Red form Q (% max HP bonus)
    setForm(ph, 2);
    ph.cd = @splat(0);
    ph.mp = g.w.get(d.p, .stats).?.mp;
    g.teleport(d.p, .{ .x = 6400, .y = 7000 });
    g.tick();
    fhp.hp = fhp.max;
    const hp1 = fhp.hp;
    g.command(d.p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, d.foe) } });
    c.runSim(g, 0.4);
    const red_dmg = hp1 - fhp.hp;
    try std.testing.expect(red_dmg > base_dmg + 100.0);
}

test "kayn W: slows in base, knocks up in red, and allows moving while casting in blue" {
    const g = try c.testDuel(.kayn);
    defer g.destroy();
    const d = prepDuel(g);
    const ph = g.w.get(d.p, .hero).?;
    const fhp = g.w.get(d.foe, .health).?;
    const fb = g.w.get(d.foe, .buffs).?;

    // Base W emits telegraph_rect during windup, then slows on impact
    const hp0 = fhp.hp;
    g.command(d.p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, d.foe) } });
    c.runSim(g, 0.10);
    var saw_w_rect = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_w_rect = true;
    };
    try std.testing.expect(saw_w_rect);
    c.runSim(g, 0.60);
    try std.testing.expect(fhp.hp < hp0 - 150.0);
    try std.testing.expect(fb.has(.slow));

    // Red W knocks up
    setForm(ph, 2);
    ph.cd = @splat(0);
    ph.mp = g.w.get(d.p, .stats).?.mp;
    fhp.hp = fhp.max;
    g.command(d.p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, d.foe) } });
    c.runSim(g, 0.70);
    try std.testing.expect(fb.has(.knockup));

    // Blue W casts via shadow without locking Kayn's movement
    setForm(ph, 1);
    ph.cd = @splat(0);
    ph.mp = g.w.get(d.p, .stats).?.mp;
    fhp.hp = fhp.max;
    const start_p = c.posOf(g, d.p);
    g.command(d.p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, d.foe) } });
    g.command(d.p, .{ .move = .{ .x = start_p.x - 400.0, .y = start_p.y } });
    c.runSim(g, 0.70);
    try std.testing.expect(c.posOf(g, d.p).dist(start_p) > 50.0);
    try std.testing.expect(fhp.hp < fhp.max);
}

test "kayn E: grants speed, traverses terrain walls with first-entry heal, and blue resists slow" {
    const g = try c.testDuel(.kayn);
    defer g.destroy();
    const d = prepDuel(g);
    const ph = g.w.get(d.p, .hero).?;

    // Find a nearby terrain wall around mid
    var wall_pt: ?Vec2 = null;
    var step: f32 = 100.0;
    while (step <= 3500.0) : (step += 50.0) {
        const cand: Vec2 = .{ .x = 6400.0 + step, .y = 7000.0 - step };
        if (map.wall(cand)) {
            wall_pt = cand;
            break;
        }
    }
    const wp = wall_pt orelse return error.TestUnexpectedResult;
    const entry_pt = g.nav.snap(wp);
    g.teleport(d.p, entry_pt);
    g.tick();
    c.runSim(g, 0.05);

    const php = g.w.get(d.p, .health).?;
    php.hp = php.max * 0.5;
    const hp_before = php.hp;

    g.command(d.p, .{ .cast = .{ .slot = 2, .at = wp } });
    c.runSim(g, 0.05);
    try std.testing.expect(c.kits.ghost(ph));
    var saw_wall_contour = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| if (fr.get(.fx).kind == .wall_contour) {
        saw_wall_contour = true;
    };
    try std.testing.expect(saw_wall_contour);

    g.command(d.p, .{ .move = wp });
    c.runSim(g, 1.1);
    try std.testing.expect(php.hp > hp_before + 50.0);

    // Blue E resists incoming slow
    setForm(ph, 1);
    ph.cd = @splat(0);
    g.command(d.p, .{ .cast = .{ .slot = 2, .at = entry_pt } });
    c.runSim(g, 0.05);
    try std.testing.expect(!effect.applyCc(g, d.foe, d.p, .slow, 1.5, 0.5));
}

test "kayn R: requires mark, becomes untargetable during infest, and erupts behind target" {
    const g = try c.testDuel(.kayn);
    defer g.destroy();
    const d = prepDuel(g);
    const ph = g.w.get(d.p, .hero).?;
    const fhp = g.w.get(d.foe, .health).?;

    // Without mark, R cannot cast
    try std.testing.expect(!canCast(g, d.p, ph, 3, c.posOf(g, d.foe)));

    // Hit with Q to mark target
    g.command(d.p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, d.foe) } });
    c.runSim(g, 0.4);
    try std.testing.expect(canCast(g, d.p, ph, 3, c.posOf(g, d.foe)));

    // Cast R1 -> becomes untargetable and spawns slot 3 field on target
    g.command(d.p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, d.foe) } });
    c.runSim(g, 0.1);
    try std.testing.expect(c.kits.untargetable(g, d.p));
    var has_r_field = false;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(d.p) and f.slot == 3) {
        has_r_field = true;
    };
    try std.testing.expect(has_r_field);

    // Recast R2 -> erupts, clears field, and deals burst damage
    const hp_before_r2 = fhp.hp;
    g.command(d.p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, d.foe).add(.{ .x = 200, .y = 0 }) } });
    c.runSim(g, 0.1);
    try std.testing.expect(!c.kits.untargetable(g, d.p));
    var has_r_field_after = false;
    for (g.fields.list) |f| if (f.kind != .none and f.owner.eql(d.p) and f.slot == 3) {
        has_r_field_after = true;
    };
    try std.testing.expect(!has_r_field_after);
    try std.testing.expect(fhp.hp < hp_before_r2 - 200.0);
}

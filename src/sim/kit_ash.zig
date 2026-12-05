//! 隙 (ash): 落灰 stacks, 开刃, 回风, 借壁 wall perch, 过林 three-trunk run. Spec: docs/heroes.md#ash.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const map = @import("map.zig");
const movement = @import("movement.zig");
const combat = @import("combat.zig");
const abilities = @import("abilities.zig");
const kit_api = @import("kit_api.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const Ability = data.Ability;
const dt = types.dt;
const tune = data.ash;

pub const Phase = enum(u2) { none, draw, run, vault };

pub const State = struct {
    stacks: u8 = 0, // 落灰
    phase: Phase = .none,
    /// draw: points planted, pts[0] being where the run starts. run: index of the segment being perched on / flown.
    n: u8 = 0,
    seg: u8 = 0,
    pts: [4]Vec2 = @splat(.{}),
    /// draw: seconds left to plant. run / vault: perch seconds left; < 0 while in flight.
    t: f32 = 0,
    aim: Vec2 = .{}, // vault: latest cursor
    normal: Vec2 = .{}, // vault: out of the wall
};

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    s.lethality += lethality(&h.kit.ash);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, _: *comp.Hero) kit_api.BasicAttackMod {
    const b = takeWhet(g, e);
    return .{ .bonus = b, .hit_style = if (b > 0) .whet else null };
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    if (h.kit.ash.phase == .vault and h.kit.ash.t > 0) {
        vaultRelease(g, e, p);
        return true;
    }
    return false;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (h.kit.ash.phase == .draw and slot == 3) {
        plant(g, e, cursor);
        return true;
    }
    if (h.kit.ash.phase == .vault and h.kit.ash.t > 0 and slot == 2) {
        vaultRelease(g, e, cursor);
        return true;
    }
    if (busy(h)) return true;
    if (slot == 2 and abilities.ready(h, 2)) {
        const a = &data.hero(.ash).abilities[2];
        if (wallAhead(g, g.w.get(e, .pos).?.p, cursor, a.range) == null) return true;
    }
    return false;
}

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .whet => whet(ctx.g, ctx.e, ctx.spell.def, ctx.dmg),
        .whirl => whirl(ctx.g, ctx.e, ctx.spell.def),
        .vault => vaultBegin(ctx.g, ctx.e, ctx.cursor),
        .grove => groveBegin(ctx.g, ctx.e, ctx.cursor),
        else => {},
    }
}

pub fn lethality(k: *const State) f32 {
    return @as(f32, @floatFromInt(k.stacks)) * tune.stack_lethality;
}

pub fn onKill(h: *comp.Hero, victim: data.UnitKind) void {
    if (h.kind != .ash) return;
    if (victim == .melee or victim == .ranged or victim == .siege or victim.wild()) h.kit.ash.stacks = @min(tune.stack_cap, h.kit.ash.stacks +| 1);
}

pub fn onDeath(h: *comp.Hero) void {
    h.kit.ash = .{ .stacks = h.kit.ash.stacks / 2 };
}

/// Busy with a perch or a run: other casts are swallowed.
pub fn busy(h: *const comp.Hero) bool {
    return h.kind == .ash and h.kit.ash.phase != .none;
}

// ------------------------------------------------------------ Q 开刃 / W 回风

pub fn whet(g: *Game, e: Entity, a: *const Ability, dmg: f32) void {
    _ = a;
    g.w.get(e, .attack).?.cd = 0;
    g.w.get(e, .buffs).?.add(.{ .kind = .whet, .value = dmg, .time = tune.whet_time });
}

/// The 开刃 bonus riding on the next basic attack, consumed; grants decaying speed on hit.
pub fn takeWhet(g: *Game, e: Entity) f32 {
    const b = g.w.get(e, .buffs) orelse return 0;
    for (b.list) |x| if (x.kind == .whet) {
        b.remove(.whet);
        b.add(.{ .kind = .ms, .value = tune.whet_ms, .time = tune.whet_ms_dur, .dur = tune.whet_ms_dur });
        return x.value;
    };
    return 0;
}

/// One basic attack on every enemy around; 开刃 empowers all of them and is spent once on hit.
pub fn whirl(g: *Game, e: Entity, a: *const Ability) void {
    const p = g.w.get(e, .pos).?.p;
    const team = g.w.get(e, .unit).?.team;
    const b = g.w.get(e, .buffs);
    var bonus: f32 = 0;
    if (b) |bf| for (bf.list) |x| if (x.kind == .whet) {
        bonus = x.value;
        break;
    };
    g.emit(.{ .area = .{ .p = p, .dir = g.w.get(e, .pos).?.face, .radius = a.radius, .a = a, .src = e } });
    var hit_any = false;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (r.get(.pos).p.dist(p) > a.radius + u.radius) continue;
        hit_any = true;
        const s = combat.swing(g, e, bonus);
        g.hit(.{ .src = e, .dst = r.e, .amount = s.dmg, .dtype = .physical, .flags = s.flags, .style = a.style });
    }
    if (hit_any and bonus > 0) _ = takeWhet(g, e);
}

// -------------------------------------------------------------- E 借壁

pub const Wall = struct { p: Vec2, n: Vec2 };

fn obstacleAt(g: *const Game, pt: Vec2) bool {
    if (map.wall(pt)) return true;
    var q = @constCast(g).w.query(&.{ .tower, .unit, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.kind.structure()) continue;
        if (pt.dist(r.get(.pos).p) <= u.radius) return true;
    }
    return false;
}

/// First wall or structure along `from → to` within `reach`: where to cling and which way is out.
pub fn wallAhead(g: *const Game, from: Vec2, to: Vec2, reach: f32) ?Wall {
    const d = to.sub(from);
    if (d.len() < 1) return null;
    const dir = d.norm();
    var s: f32 = 20;
    while (s <= reach) : (s += 20) {
        if (!obstacleAt(g, from.add(dir.mul(s)))) continue;
        var back = s - 20;
        while (back > 0 and !g.nav.walkable(from.add(dir.mul(back)))) back -= 20;
        const at = from.add(dir.mul(@max(back, 0)));
        var n: Vec2 = .{};
        for (0..16) |i| {
            const o = Vec2.fromAngle(@as(f32, @floatFromInt(i)) * std.math.tau / 16);
            if (obstacleAt(g, at.add(o.mul(90)))) n = n.sub(o);
        }
        return .{ .p = at, .n = if (n.len() < 0.01) dir.mul(-1) else n.norm() };
    }
    return null;
}

pub fn vaultBegin(g: *Game, e: Entity, cursor: Vec2) void {
    const pos = g.w.get(e, .pos).?;
    const h = g.w.get(e, .hero).?;
    const a = &data.hero(.ash).abilities[2];
    const w = wallAhead(g, pos.p, cursor, a.range) orelse return;
    g.emit(.{ .kit = .{ .src = e, .tag = .vault, .p = pos.p, .to = w.p } });
    pos.p = w.p;
    pos.face = w.n.angle();
    movement.stop(g.w.get(e, .mover).?);
    h.kit.ash.phase = .vault;
    h.kit.ash.t = tune.vault_perch;
    h.kit.ash.aim = cursor;
    h.kit.ash.normal = w.n;
    h.cast_lock = tune.vault_perch + 0.1;
}

/// Launch direction: toward the cursor, clamped to the cone out of the wall.
pub fn vaultDir(k: *const State, from: Vec2) Vec2 {
    const want = k.aim.sub(from);
    const base = k.normal.angle();
    if (want.len() < 1) return k.normal;
    const off = std.math.clamp(math.lerpAngle(0, want.angle() - base, 1), -tune.vault_cone, tune.vault_cone);
    return Vec2.fromAngle(base + off);
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind == .ash and h.kit.ash.phase == .vault and h.kit.ash.t > 0) h.kit.ash.aim = p;
}

/// Launch off the wall/structure immediately toward `cursor` (clamped to the wall cone).
pub fn vaultRelease(g: *Game, e: Entity, cursor: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const k = &h.kit.ash;
    if (h.kind != .ash or k.phase != .vault or k.t <= 0) return;
    k.aim = cursor;
    vaultLaunch(g, e);
}

fn vaultLaunch(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.ash;
    const pos = g.w.get(e, .pos).?;
    const m = g.w.get(e, .mover).?;
    const dir = vaultDir(k, pos.p);
    pos.face = dir.angle();
    var l: f32 = tune.vault_dist;
    while (l > 50 and !g.nav.walkable(pos.p.add(dir.mul(l)))) l -= 25;
    const to = pos.p.add(dir.mul(l));
    k.pts[0] = pos.p;
    k.pts[1] = to;
    g.emit(.{ .kit = .{ .src = e, .tag = .launch, .p = pos.p, .to = to } });
    movement.dashTo(m, pos.p, to, tune.vault_speed, 255);
    k.t = -1;
}

fn vaultHit(g: *Game, e: Entity, k: *const State) void {
    const h = g.w.get(e, .hero).?;
    const a = &data.hero(.ash).abilities[2];
    const dmg = a.damage(@max(1, h.rank[2]), g.w.get(e, .stats).?.*);
    const team = g.w.get(e, .unit).?.team;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (segDist(r.get(.pos).p, k.pts[0], k.pts[1]) > a.radius + u.radius) continue;
        abilities.strike(g, e, r.e, a, dmg);
    }
}

// -------------------------------------------------------------- R 过林

pub fn groveBegin(g: *Game, e: Entity, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.ash;
    k.* = .{ .stacks = k.stacks, .phase = .draw, .n = 1, .t = tune.grove_draw };
    k.pts[0] = g.w.get(e, .pos).?.p;
    movement.stop(g.w.get(e, .mover).?);
    plant(g, e, cursor);
}

/// R pressed again while drawing.
pub fn plant(g: *Game, e: Entity, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.ash;
    if (k.phase != .draw or k.n >= 4) return;
    const a = &data.hero(.ash).abilities[3];
    const prev = k.pts[k.n - 1];
    const d = cursor.sub(prev);
    const dir = if (d.len() < 1) Vec2.fromAngle(g.w.get(e, .pos).?.face) else d.norm();
    var l = std.math.clamp(d.len(), 120, a.range);
    while (l > 120 and !g.nav.walkable(prev.add(dir.mul(l)))) l -= 25;
    const p = g.nav.snap(prev.add(dir.mul(l)));
    k.pts[k.n] = p;
    g.emit(.{ .kit = .{ .src = e, .tag = .plant, .p = prev, .to = p, .seg = k.n - 1 } });
    k.n += 1;
    h.cast_lock = @max(h.cast_lock, 0.2);
}

/// Damage along one flown segment, scaled by its place in the run.
fn slash(g: *Game, e: Entity, k: *const State) void {
    const h = g.w.get(e, .hero).?;
    const a = &data.hero(.ash).abilities[3];
    const from = k.pts[k.seg];
    const to = k.pts[k.seg + 1];
    const dmg = a.damage(@max(1, h.rank[3]), g.w.get(e, .stats).?.*) * tune.grove_mult[@min(k.seg, 2)];
    const team = g.w.get(e, .unit).?.team;
    g.emit(.{ .kit = .{ .src = e, .tag = .slash, .p = from, .to = to, .seg = k.seg } });
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (segDist(r.get(.pos).p, from, to) > a.radius + u.radius) continue;
        abilities.strike(g, e, r.e, a, dmg);
    }
}

pub fn segDist(p: Vec2, a: Vec2, b: Vec2) f32 {
    const ab = b.sub(a);
    const l2 = ab.dot(ab);
    const t = if (l2 < 1) 0 else std.math.clamp(p.sub(a).dot(ab) / l2, 0, 1);
    return p.dist(a.add(ab.mul(t)));
}

fn cancel(g: *Game, e: Entity, h: *comp.Hero) void {
    h.kit.ash = .{ .stacks = h.kit.ash.stacks };
    h.cast_lock = 0;
    g.emit(.{ .kit = .{ .src = e, .tag = .ash_end, .p = g.w.get(e, .pos).?.p } });
}

fn finish(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    cancel(g, e, h);
    h.cast_lock = data.hero(.ash).abilities[slot].recover;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.ash;
    if (k.phase == .none) return;
    const m = g.w.get(e, .mover).?;
    const pos = g.w.get(e, .pos).?;
    // A stun on the ground or on a perch ends it; one caught mid-flight still lands.
    if (g.w.get(e, .buffs).?.has(.stun) and m.dash_t <= 0) return cancel(g, e, h);
    h.cast_lock = @max(h.cast_lock, 0.1);
    switch (k.phase) {
        .none => {},
        .draw => {
            k.t -= dt;
            if (k.n < 4 and k.t > 0) return;
            if (k.n < 2) return cancel(g, e, h);
            k.phase = .run;
            k.seg = 0;
            k.pts[0] = pos.p;
            k.t = tune.grove_perch[0];
            g.emit(.{ .kit = .{ .src = e, .tag = .perch, .p = pos.p, .to = k.pts[1], .seg = 0 } });
        },
        .run => if (k.t > 0) {
            k.t -= dt;
            pos.face = k.pts[k.seg + 1].sub(pos.p).angle();
            if (k.t <= 0) {
                movement.dashTo(m, pos.p, k.pts[k.seg + 1], tune.grove_speed, 255);
                k.t = -1;
            }
        } else if (m.dash_t <= 0) {
            slash(g, e, k);
            k.seg += 1;
            if (k.seg + 1 >= k.n) return finish(g, e, h, 3);
            k.t = tune.grove_perch[@min(k.seg, 2)];
            g.emit(.{ .kit = .{ .src = e, .tag = .perch, .p = pos.p, .to = k.pts[k.seg + 1], .seg = k.seg } });
        },
        .vault => if (k.t > 0) {
            k.t -= dt;
            const dir = vaultDir(k, pos.p);
            pos.face = dir.angle();
            if (k.t <= 0) vaultLaunch(g, e);
        } else if (m.dash_t <= 0) {
            vaultHit(g, e, k);
            finish(g, e, h, 2);
        },
    }
}

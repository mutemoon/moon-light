//! Path following, dashes, crowd separation, terrain sliding.
const std = @import("std");
const math = @import("../math.zig");
const comp = @import("components.zig");
const map = @import("map.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const dt = types.dt;

pub fn stop(m: *comp.Mover) void {
    m.len = 0;
    m.i = 0;
    m.moving = false;
}

/// Request movement to `goal`; re-plans only when the goal drifts or the unit is stuck.
pub fn moveTo(g: *Game, m: *comp.Mover, from: Vec2, goal: Vec2) void {
    if (m.repath > 0 and m.len > 0 and m.goal.dist(goal) < 150) {
        // Cheap tracking of moving targets on the final leg.
        if (m.i + 1 == m.len and g.nav.walkable(goal)) m.path[m.i] = goal;
        m.goal = goal;
        m.moving = true;
        return;
    }
    if (m.len > 0 and m.goal.dist(goal) < 5) {
        m.moving = true;
        return;
    }
    if (g.nav.budget <= 0) return;
    m.len = g.nav.findPath(from, goal, &m.path);
    m.i = 0;
    m.goal = goal;
    m.repath = 0.35;
    m.stuck = 0;
    m.moving = true;
}

pub fn dashTo(m: *comp.Mover, from: Vec2, to: Vec2, speed: f32, slot: u8) void {
    const d = to.sub(from);
    stop(m);
    m.dash_t = @max(d.len() / speed, dt);
    m.dash_vel = d.mul(1 / m.dash_t);
    m.dash_slot = slot;
}

fn slide(g: *Game, p: Vec2, d: Vec2) Vec2 {
    const full = p.add(d);
    if (g.nav.walkable(full)) return full;
    const x = p.add(.{ .x = d.x, .y = 0 });
    if (g.nav.walkable(x)) return x;
    const y = p.add(.{ .x = 0, .y = d.y });
    if (g.nav.walkable(y)) return y;
    return p;
}

/// Every living walker as flat lists, padded to whole vectors: where it stands and which way it walks (zero when it
/// stands still). Nobody is ever moved by someone else, so a walker that bumps into a body must go around it or wait.
const Bodies = struct {
    const cap = comp.Mover.max_count + 8;
    x: [cap]f32 = undefined,
    y: [cap]f32 = undefined,
    r: [cap]f32 = undefined,
    /// heading, unit length or zero
    hx: [cap]f32 = undefined,
    hy: [cap]f32 = undefined,
    e: [cap]types.Entity = undefined,
    pos: [cap]*comp.Position = undefined,
    n: usize = 0,
    /// Bodies bucketed by square cells of `cell` units: `order[start[c]..start[c + 1]]` are cell c's.
    start: [cells * cells + 1]u16 = undefined,
    order: [cap]u16 = undefined,

    const cell: f32 = 512;
    const cells: usize = @intFromFloat(@ceil(map.width / cell));
    /// Widest body there is, for how far around a cell to look.
    const widest: f32 = 120;

    fn cellOf(v: f32) usize {
        return @intFromFloat(std.math.clamp(@floor(v / cell), 0, @as(f32, cells - 1)));
    }

    /// A body (other than `self`) overlapping a circle of `radius` at `at`, if any.
    fn near(b: *const Bodies, at: Vec2, radius: f32, self: types.Entity) ?usize {
        const reach = radius + widest;
        for (cellOf(at.y - reach)..cellOf(at.y + reach) + 1) |cy| for (cellOf(at.x - reach)..cellOf(at.x + reach) + 1) |cx| {
            const c = cy * cells + cx;
            for (b.order[b.start[c]..b.start[c + 1]]) |oi| {
                const i: usize = oi;
                if (b.e[i].eql(self)) continue;
                if (Vec2.init(b.x[i], b.y[i]).dist(at) < radius + b.r[i]) return i;
            }
        };
        return null;
    }

    fn fill(b: *Bodies, g: *Game) void {
        b.n = 0;
        var q = g.w.query(&.{ .mover, .pos, .unit });
        while (q.next()) |r| {
            const u = r.get(.unit);
            const m = r.get(.mover);
            if (!u.alive or m.dash_t > 0) continue;
            const pos = r.get(.pos);
            const h = heading(m, pos.p);
            b.x[b.n] = pos.p.x;
            b.y[b.n] = pos.p.y;
            b.r[b.n] = u.radius;
            b.hx[b.n] = h.x;
            b.hy[b.n] = h.y;
            b.e[b.n] = r.e;
            b.pos[b.n] = pos;
            b.n += 1;
        }
        // Counting sort into cells.
        @memset(&b.start, 0);
        for (0..b.n) |i| b.start[cellOf(b.y[i]) * cells + cellOf(b.x[i]) + 1] += 1;
        for (1..b.start.len) |c| b.start[c] += b.start[c - 1];
        var fill_at = b.start;
        for (0..b.n) |i| {
            const c = cellOf(b.y[i]) * cells + cellOf(b.x[i]);
            b.order[fill_at[c]] = @intCast(i);
            fill_at[c] += 1;
        }
        for (b.n..b.n + 8) |i| {
            b.x[i] = std.math.inf(f32); // never near anyone
            b.y[i] = 0;
            b.r[i] = 0;
            b.hx[i] = 0;
            b.hy[i] = 0;
        }
    }
};

/// Direction a walker is heading along its path, or zero when it stands still.
fn heading(m: *const comp.Mover, p: Vec2) Vec2 {
    if (!m.moving or m.i >= m.len) return .{};
    const d = m.path[m.i].sub(p);
    const l = d.len();
    return if (l < 1) .{} else d.mul(1 / l);
}

/// How far ahead a walker looks for someone in its way, beyond the two radii.
pub const dodge_look: f32 = 220;
/// Clearance kept when passing a body.
const dodge_gap: f32 = 15;

/// Where a walker going from `p` towards `to` should head instead, when a body stands in its lane (or comes the
/// other way): beside the nearest one, on the side it is already off-centre to (else the side the path turns to
/// next). Someone walking the same way is followed, not passed. Null when the way is clear, the blocker is what it is
/// walking to, or neither side is walkable.
fn dodge(g: *Game, bodies: *const Bodies, m: *comp.Mover, self: types.Entity, radius: f32, p: Vec2, to: Vec2, next: ?Vec2) ?Vec2 {
    const d = to.sub(p);
    const l = d.len();
    if (l < 1) return null;
    const dir = d.mul(1 / l);
    const perp = Vec2.init(-dir.y, dir.x);
    const target = if (g.w.get(self, .order)) |o| o.target else types.Entity.none;
    var best: ?usize = null;
    var best_t: f32 = std.math.floatMax(f32);
    // Only cells the look-ahead box can touch.
    const reach_max = radius + Bodies.widest;
    const ahead_max = @min(reach_max + dodge_look, l + Bodies.widest);
    const tip = p.add(dir.mul(ahead_max));
    const x0 = Bodies.cellOf(@min(p.x, tip.x) - reach_max);
    const x1 = Bodies.cellOf(@max(p.x, tip.x) + reach_max);
    const y0 = Bodies.cellOf(@min(p.y, tip.y) - reach_max);
    const y1 = Bodies.cellOf(@max(p.y, tip.y) + reach_max);
    for (y0..y1 + 1) |cy| for (x0..x1 + 1) |cx| {
        const c = cy * Bodies.cells + cx;
        for (bodies.order[bodies.start[c]..bodies.start[c + 1]]) |oi| {
            const i: usize = oi;
            const at = Vec2.init(bodies.x[i], bodies.y[i]);
            const rel = at.sub(p);
            const reach = radius + bodies.r[i];
            const t = rel.dot(dir);
            if (t <= 0 or t > @min(reach + dodge_look, l + bodies.r[i])) continue;
            if (@abs(rel.dot(perp)) >= reach) continue;
            // Someone walking the same way is followed, not passed.
            if (bodies.hx[i] * dir.x + bodies.hy[i] * dir.y > 0) continue;
            const e = bodies.e[i];
            if (e.eql(self) or e.eql(target)) continue;
            // Walking to that very spot (a move order onto a unit): nothing to go around.
            if (at.dist(to) < reach) continue;
            if (t < best_t) {
                best_t = t;
                best = i;
            }
        }
    };
    const i = best orelse return null;
    const at = Vec2.init(bodies.x[i], bodies.y[i]);
    const off = at.sub(p).dot(perp);
    // Keep the side chosen while the pass goes on (blockers trade places as we move); else pass on the side it leaves open (left when dead ahead,
    // unless the path turns right), so two walkers meeting head-on both keep left and slip past each other.
    const locked = m.dodge_side != 0; // still stepping around the same knot of bodies as last tick
    const lean: f32 = if (locked) m.dodge_side else if (off > 20) -1 else if (off < -20) 1 else blk: {
        const turn = if (next) |nx| nx.sub(to).dot(perp) else 0;
        break :blk if (turn < -20) -1 else 1;
    };
    // A side whose way out is narrower than us is no way at all, so walk out past every body there. Switch from
    // the leaning side only for a clearly shorter detour (never while locked), so the choice does not flicker.
    var pick: ?Vec2 = null;
    var pick_off: f32 = std.math.floatMax(f32);
    var pick_side: f32 = 0;
    for ([_]f32{ lean, -lean }, 0..) |side, k| {
        if (k == 1 and locked and pick != null) break;
        const lat = passLane(bodies, self, radius, p, dir, perp, best_t, off + side * (radius + bodies.r[i] + dodge_gap), side) orelse continue;
        const aim = p.add(dir.mul(best_t)).add(perp.mul(lat));
        const margin: f32 = if (k == 1) 40 else 0;
        if (@abs(lat) + margin >= pick_off or !g.nav.walkable(aim) or !g.nav.los(p, aim)) continue;
        pick = aim;
        pick_off = @abs(lat);
        pick_side = side;
    }
    if (pick != null) {
        m.dodge_e = bodies.e[i];
        m.dodge_side = pick_side;
    }
    return pick;
}

/// Moves from `p` by `d`, but slides along any body the step would run into instead of entering it (the inward
/// part of the step is dropped), then along walls.
fn glide(g: *Game, bodies: *const Bodies, self: types.Entity, radius: f32, p: Vec2, d: Vec2) Vec2 {
    var step = d;
    for (0..2) |_| {
        const j = bodies.near(p.add(step), radius, self) orelse break;
        const out = p.sub(Vec2.init(bodies.x[j], bodies.y[j]));
        const ol = out.len();
        if (ol < 1e-3) break;
        const n = out.mul(1 / ol);
        const inward = step.dot(n);
        if (inward >= 0) break;
        step = step.sub(n.mul(inward));
    }
    return slide(g, p, step);
}

/// Sideways offset (from `p`, along `perp`) at distance `t` ahead where a body of `radius` fits, starting from
/// `lat` and moving only towards `side`: each body in the way pushes it out past that body. Null when a crowd
/// runs on past a few bodies.
fn passLane(bodies: *const Bodies, self: types.Entity, radius: f32, p: Vec2, dir: Vec2, perp: Vec2, t: f32, start: f32, side: f32) ?f32 {
    var lat = start;
    for (0..6) |_| {
        const spot = p.add(dir.mul(t)).add(perp.mul(lat));
        const j = bodies.near(spot, radius + dodge_gap / 2, self) orelse return lat;
        const out = Vec2.init(bodies.x[j], bodies.y[j]).sub(p).dot(perp) + side * (radius + bodies.r[j] + dodge_gap);
        // Only ever further out on this side.
        lat = if (side > 0) @max(lat + 1, out) else @min(lat - 1, out);
    }
    return null;
}

pub fn system(g: *Game) void {
    var bodies: Bodies = undefined;
    bodies.fill(g);
    var q = g.w.query(&.{ .mover, .pos, .unit, .stats, .buffs });
    while (q.next()) |r| {
        const m = r.get(.mover);
        const pos = r.get(.pos);
        const u = r.get(.unit);
        m.repath -= dt;
        if (!u.alive) continue;
        if (!g.nav.walkable(pos.p)) pos.p = g.nav.snap(pos.p);
        if (m.dash_t > 0) {
            const step = @min(dt, m.dash_t);
            pos.p = pos.p.add(m.dash_vel.mul(step));
            pos.face = m.dash_vel.angle();
            m.dash_t -= dt;
            if (m.dash_t <= 0) {
                m.dash_t = 0;
                pos.p = g.nav.snap(pos.p);
                const slot = m.dash_slot;
                m.dash_slot = 255;
                if (slot < 4) abilities.dashImpact(g, r.e, slot);
            }
            continue;
        }
        const b = r.get(.buffs);
        if (b.has(.stun) or b.has(.root) or !m.moving) continue;
        const before = pos.p;
        var budget = r.get(.stats).ms * dt;
        // Step around whoever stands in the way: shouldering through is not allowed.
        if (m.i < m.len) {
            const next: ?Vec2 = if (m.i + 1 < m.len) m.path[m.i + 1] else null;
            const aim_or = dodge(g, &bodies, m, r.e, u.radius, pos.p, m.path[m.i], next);
            if (aim_or == null) {
                m.dodge_e = .none;
                m.dodge_side = 0;
            }
            if (aim_or) |aim| {
                const d = aim.sub(pos.p);
                const l = d.len();
                if (l > 1) {
                    const step = @min(budget, l);
                    const was = pos.p;
                    pos.p = glide(g, &bodies, r.e, u.radius, pos.p, d.mul(step / l));
                    if (pos.p.dist(was) > 0.5) pos.face = pos.p.sub(was).angle();
                    budget = 0;
                }
            }
        }
        while (budget > 0 and m.i < m.len) {
            const to = m.path[m.i];
            const d = to.sub(pos.p);
            const l = d.len();
            if (l < 5) {
                m.i += 1;
                continue;
            }
            const step = @min(budget, l);
            const was = pos.p;
            pos.p = glide(g, &bodies, r.e, u.radius, pos.p, d.mul(step / l));
            pos.face = if (pos.p.dist(was) > 0.5) pos.p.sub(was).angle() else d.angle();
            budget -= step;
            if (step == l) m.i += 1;
        }
        // Progress since the last step began, so a body that stopped us (in `separate`) counts as being stuck.
        const progress = before.dist(m.from);
        m.from = before;
        if (m.i >= m.len) {
            m.moving = false;
            m.len = 0;
        } else if (progress < r.get(.stats).ms * dt * 0.25) {
            m.stuck += dt;
            if (m.stuck > 0.5) {
                // Force a full re-plan on the next moveTo.
                m.stuck = 0;
                m.len = 0;
            }
        } else m.stuck = 0;
    }
    separate(g);
}

/// Undo overlaps without anyone being moved by someone else: a walker heading into a body steps back out of it
/// (both halfway when they walk into each other); standing units, and walkers heading away, stay put.
fn separate(g: *Game) void {
    var store: Bodies = undefined;
    const b = &store;
    b.fill(g);
    const V = @Vector(8, f32);
    for (0..b.n) |i| {
        var j0 = i + 1;
        while (j0 < b.n) : (j0 += 8) {
            var bits = overlaps(V, b.x[i], b.y[i], b.r[i], b.x[j0..][0..8], b.y[j0..][0..8], b.r[j0..][0..8]);
            while (bits != 0) {
                const k = @ctz(bits);
                bits &= bits - 1;
                const j = j0 + k;
                if (j >= b.n) break;
                const pa = Vec2.init(b.x[i], b.y[i]);
                const pb = Vec2.init(b.x[j], b.y[j]);
                const d = pb.sub(pa);
                const min = b.r[i] + b.r[j];
                const l = d.len();
                if (l >= min) continue;
                const dir = if (l < 1e-3) Vec2.fromAngle(@floatFromInt(i * 7 + j)) else d.mul(1 / l);
                const a_in = Vec2.init(b.hx[i], b.hy[i]).dot(dir) > 0;
                const b_in = Vec2.init(b.hx[j], b.hy[j]).dot(dir) < 0;
                if (!a_in and !b_in) continue;
                const share: f32 = if (a_in and b_in) 0.5 else 1;
                const gap = min - l;
                if (a_in) {
                    b.pos[i].p = slide(g, pa, dir.mul(-gap * share));
                    b.x[i] = b.pos[i].p.x;
                    b.y[i] = b.pos[i].p.y;
                }
                if (b_in) {
                    b.pos[j].p = slide(g, pb, dir.mul(gap * share));
                    b.x[j] = b.pos[j].p.x;
                    b.y[j] = b.pos[j].p.y;
                }
                // `i` may have moved: screen the rest of this group again.
                const rest = overlaps(V, b.x[i], b.y[i], b.r[i], b.x[j0..][0..8], b.y[j0..][0..8], b.r[j0..][0..8]);
                bits = rest & ~((@as(u8, 2) << @intCast(k)) -% 1);
            }
        }
    }
}

/// Lanes of the group whose box touches body `i`'s: a superset of the overlaps (the pair loop tests each exactly).
inline fn overlaps(comptime V: type, x: f32, y: f32, r: f32, gx: *const [8]f32, gy: *const [8]f32, gr: *const [8]f32) u8 {
    const dx = @as(V, gx.*) - @as(V, @splat(x));
    const dy = @as(V, gy.*) - @as(V, @splat(y));
    const min = @as(V, @splat(r)) + @as(V, gr.*);
    return @bitCast((@abs(dx) <= min) & (@abs(dy) <= min));
}

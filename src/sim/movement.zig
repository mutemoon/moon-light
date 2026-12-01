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

/// Bodies heroes steer around: every living walker, where it stood when this pass began.
const Bodies = struct {
    const cap = comp.Mover.max_count;
    p: [cap]Vec2 = undefined,
    r: [cap]f32 = undefined,
    e: [cap]types.Entity = undefined,
    n: usize = 0,

    fn of(g: *Game) Bodies {
        var b: Bodies = .{};
        var q = g.w.query(&.{ .mover, .pos, .unit });
        while (q.next()) |r| {
            const u = r.get(.unit);
            if (!u.alive or r.get(.mover).dash_t > 0) continue;
            b.p[b.n] = r.get(.pos).p;
            b.r[b.n] = u.radius;
            b.e[b.n] = r.e;
            b.n += 1;
        }
        return b;
    }
};

/// How far ahead a hero looks for someone in its way, beyond the two radii.
pub const dodge_look: f32 = 220;
/// Clearance kept when passing a body.
const dodge_gap: f32 = 15;

/// Where a hero walking from `p` towards `to` should head instead, when a body stands in its lane: beside the
/// nearest blocker, on the side it is already off-centre to (else the side the path turns to next). Null when the
/// way is clear, the blocker is what it is walking to, or neither side is walkable.
fn dodge(g: *Game, bodies: *const Bodies, self: types.Entity, radius: f32, p: Vec2, to: Vec2, next: ?Vec2) ?Vec2 {
    const d = to.sub(p);
    const l = d.len();
    if (l < 1) return null;
    const dir = d.mul(1 / l);
    const perp = Vec2.init(-dir.y, dir.x);
    const target = if (g.w.get(self, .order)) |o| o.target else types.Entity.none;
    var best: ?usize = null;
    var best_t: f32 = std.math.floatMax(f32);
    for (0..bodies.n) |i| {
        const e = bodies.e[i];
        if (e.eql(self) or e.eql(target)) continue;
        const rel = bodies.p[i].sub(p);
        const reach = radius + bodies.r[i];
        const t = rel.dot(dir);
        if (t <= 0 or t > @min(reach + dodge_look, l + bodies.r[i])) continue;
        if (@abs(rel.dot(perp)) >= reach) continue;
        // Walking to that very spot (a move order onto a unit): nothing to go around.
        if (bodies.p[i].dist(to) < reach) continue;
        if (t < best_t) {
            best_t = t;
            best = i;
        }
    }
    const i = best orelse return null;
    const rel = bodies.p[i].sub(p);
    const off = rel.dot(perp);
    var side: f32 = if (off > 1) -1 else if (off < -1) 1 else blk: {
        const turn = if (next) |nx| nx.sub(to).dot(perp) else 0;
        break :blk if (turn < 0) -1 else 1;
    };
    const clear = radius + bodies.r[i] + dodge_gap;
    for (0..2) |_| {
        const aim = bodies.p[i].add(perp.mul(side * clear));
        if (g.nav.walkable(aim) and g.nav.los(p, aim)) return aim;
        side = -side;
    }
    return null;
}

pub fn system(g: *Game) void {
    const bodies = Bodies.of(g);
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
        // Heroes step around whoever stands in their way instead of shouldering through.
        if (u.kind == .hero and m.i < m.len) {
            const next: ?Vec2 = if (m.i + 1 < m.len) m.path[m.i + 1] else null;
            if (dodge(g, &bodies, r.e, u.radius, pos.p, m.path[m.i], next)) |aim| {
                const d = aim.sub(pos.p);
                const l = d.len();
                if (l > 1) {
                    const step = @min(budget, l);
                    pos.p = slide(g, pos.p, d.mul(step / l));
                    pos.face = d.angle();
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
            pos.p = slide(g, pos.p, d.mul(step / l));
            pos.face = d.angle();
            budget -= step;
            if (step == l) m.i += 1;
        }
        if (m.i >= m.len) {
            m.moving = false;
            m.len = 0;
        } else if (pos.p.dist(before) < r.get(.stats).ms * dt * 0.25) {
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

/// Push overlapping mobile units apart. Moving units yield to standing ones.
/// Pairs go in (i, j) order and each push moves its pair at once, as a plain double loop would; eight `j` are
/// screened at a time, and the screen is redone after any push since it moved `i`.
fn separate(g: *Game) void {
    const cap = 1024;
    const V = @Vector(8, f32);
    var pos: [cap]*comp.Position = undefined;
    var xs: [cap + 8]f32 = undefined;
    var ys: [cap + 8]f32 = undefined;
    var rs: [cap + 8]f32 = undefined;
    var ws: [cap]f32 = undefined;
    var n: usize = 0;
    var q = g.w.query(&.{ .mover, .pos, .unit });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const m = r.get(.mover);
        if (!u.alive or m.dash_t > 0 or n == cap) continue;
        pos[n] = r.get(.pos);
        xs[n] = pos[n].p.x;
        ys[n] = pos[n].p.y;
        rs[n] = u.radius;
        ws[n] = if (m.moving) 1.0 else 0.35;
        n += 1;
    }
    for (n..n + 8) |k| {
        xs[k] = std.math.inf(f32); // never overlaps
        ys[k] = 0;
        rs[k] = 0;
    }
    for (0..n) |i| {
        var j0 = i + 1;
        while (j0 < n) : (j0 += 8) {
            var bits = overlaps(V, xs[i], ys[i], rs[i], xs[j0..][0..8], ys[j0..][0..8], rs[j0..][0..8]);
            while (bits != 0) {
                const k = @ctz(bits);
                bits &= bits - 1;
                const j = j0 + k;
                if (j >= n) break;
                const a = pos[i];
                const b = pos[j];
                const d = b.p.sub(a.p);
                const min = rs[i] + rs[j];
                if (@abs(d.x) > min or @abs(d.y) > min) continue;
                const l = d.len();
                if (l >= min) continue;
                const dir = if (l < 1e-3) Vec2.fromAngle(@floatFromInt(i * 7 + j)) else d.mul(1 / l);
                const push = (min - l) * 0.4;
                const t = ws[i] / (ws[i] + ws[j]);
                a.p = slide(g, a.p, dir.mul(-push * t));
                b.p = slide(g, b.p, dir.mul(push * (1 - t)));
                xs[i] = a.p.x;
                ys[i] = a.p.y;
                xs[j] = b.p.x;
                ys[j] = b.p.y;
                // `i` moved: screen the rest of this group again.
                const rest = overlaps(V, xs[i], ys[i], rs[i], xs[j0..][0..8], ys[j0..][0..8], rs[j0..][0..8]);
                bits = rest & ~((@as(u8, 2) << @intCast(k)) -% 1);
            }
        }
    }
}

/// Lanes of the group that overlap body `i`, by the same tests the pair loop makes.
inline fn overlaps(comptime V: type, x: f32, y: f32, r: f32, gx: *const [8]f32, gy: *const [8]f32, gr: *const [8]f32) u8 {
    const dx = @as(V, gx.*) - @as(V, @splat(x));
    const dy = @as(V, gy.*) - @as(V, @splat(y));
    const min = @as(V, @splat(r)) + @as(V, gr.*);
    const near = (@abs(dx) <= min) & (@abs(dy) <= min) & (@sqrt(dx * dx + dy * dy) < min);
    return @bitCast(near);
}

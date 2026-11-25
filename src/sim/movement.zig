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

pub fn system(g: *Game) void {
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
fn separate(g: *Game) void {
    const Body = struct { pos: *comp.Position, r: f32, w: f32 };
    var buf: [1024]Body = undefined;
    var n: usize = 0;
    var q = g.w.query(&.{ .mover, .pos, .unit });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const m = r.get(.mover);
        if (!u.alive or m.dash_t > 0 or n == buf.len) continue;
        buf[n] = .{ .pos = r.get(.pos), .r = u.radius, .w = if (m.moving) 1.0 else 0.35 };
        n += 1;
    }
    for (0..n) |i| for (i + 1..n) |j| {
        const a = buf[i];
        const b = buf[j];
        const d = b.pos.p.sub(a.pos.p);
        const min = a.r + b.r;
        if (@abs(d.x) > min or @abs(d.y) > min) continue;
        const l = d.len();
        if (l >= min) continue;
        const dir = if (l < 1e-3) Vec2.fromAngle(@floatFromInt(i * 7 + j)) else d.mul(1 / l);
        const push = (min - l) * 0.4;
        const t = a.w / (a.w + b.w);
        a.pos.p = slide(g, a.pos.p, dir.mul(-push * t));
        b.pos.p = slide(g, b.pos.p, dir.mul(push * (1 - t)));
    };
}

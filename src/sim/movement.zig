//! Path following, dashes, crowd separation, terrain sliding.
const std = @import("std");
const math = @import("math");
const comp = @import("components.zig");
const map = @import("map.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const kits = @import("kits.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const dt = types.dt;

pub fn stop(m: *comp.Mover) void {
    m.detour_n = 0;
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
    m.detour_n = 0;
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
    m.dash_dur = m.dash_t;
    m.dash_vel = d.mul(1 / m.dash_t);
    m.dash_arc_h = 0;
    m.dash_hide_body = false;
    m.dash_surf_y = 0;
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

const detour = @import("detour.zig");
const Bodies = detour.Bodies;

/// Moves from `p` by `d`, but slides along any body the step would run into instead of entering it (the inward
/// part of the step is dropped), then along walls.
fn glide(g: *Game, bodies: *const Bodies, self: types.Entity, team: u8, radius: f32, p: Vec2, d: Vec2) Vec2 {
    var step = d;
    for (0..2) |_| {
        const j = bodies.near(p.add(step), radius, self, team) orelse break;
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

/// Clamps `p` inside the circular mid-lane 1v1 arena (walkable) when `g.arena_radius > 0`.
pub fn clampArena(g: *const Game, p: Vec2) Vec2 {
    if (g.arena_radius <= 0) return p;
    const c = Vec2.init(map.wf * 0.5, map.hf * 0.5);
    const d = p.sub(c);
    const l = d.len();
    if (l <= g.arena_radius) return p;
    const dir = d.mul(1.0 / l);
    var rad = g.arena_radius;
    while (rad >= 0) : (rad -= 25.0) {
        const q = c.add(dir.mul(rad));
        if (g.nav.walkable(q)) return q;
    }
    return c;
}

pub fn clampArenaHeroes(g: *Game) void {
    if (g.arena_radius <= 0) return;
    var q = g.w.query(&.{ .hero, .unit, .pos });
    while (q.next()) |r| if (r.get(.unit).alive) {
        const pos = r.get(.pos);
        pos.p = clampArena(g, pos.p);
    };
}

fn boundHero(g: *Game, u: *const comp.Unit, e: types.Entity, p: Vec2) Vec2 {
    const q = if (g.arena_radius > 0 and u.kind == .hero) clampArena(g, p) else p;
    return g.fields.clampPos(g, e, q);
}

fn findForcedMove(g: *const Game, b: *const comp.Buffs, pos: Vec2) ?struct { dir: Vec2, scale: f32 } {
    for (b.list) |x| {
        if ((x.kind == .fear or x.kind == .charm) and !x.src.isNone()) {
            const sp = (g.w.get(x.src, .pos) orelse continue).p;
            const d = if (x.kind == .fear) pos.sub(sp) else sp.sub(pos);
            if (d.len() < 1e-3) return null;
            return .{ .dir = d.norm(), .scale = 0.6 };
        }
    }
    return null;
}

pub fn system(g: *Game) void {
    if (g.arena_radius > 0 and g.arena_rate > 0 and g.time >= g.arena_delay) {
        g.arena_radius = @max(g.arena_min, g.arena_radius - g.arena_rate * dt);
    }
    var bodies: Bodies = undefined;
    bodies.fill(g);
    var q = g.w.query(&.{ .mover, .pos, .unit, .stats, .buffs });
    while (q.next()) |r| {
        const m = r.get(.mover);
        const pos = r.get(.pos);
        const u = r.get(.unit);
        m.repath -= dt;
        if (!u.alive) continue;
        if (m.dash_t <= 0 and !g.nav.walkable(pos.p)) pos.p = g.nav.snap(pos.p);
        pos.p = boundHero(g, u, r.e, pos.p);
        const b = r.get(.buffs);
        if (m.dash_t > 0) {
            if (b.has(.stasis) or (m.dash_slot != 254 and (b.has(.knockup) or b.has(.suppress)))) {
                m.dash_t = 0;
                m.dash_dur = 0;
                m.dash_arc_h = 0;
                m.dash_hide_body = false;
                m.dash_surf_y = 0;
                m.dash_slot = 255;
                pos.p = boundHero(g, u, r.e, g.nav.snap(pos.p));
                continue;
            }
            const step = @min(dt, m.dash_t);
            pos.p = boundHero(g, u, r.e, pos.p.add(m.dash_vel.mul(step)));
            const casting = if (g.w.get(r.e, .hero)) |h| h.cast.slot < 4 else false;
            if (!casting) pos.face = m.dash_vel.angle();
            m.dash_t -= dt;
            if (m.dash_t <= 0) {
                m.dash_t = 0;
                m.dash_dur = 0;
                m.dash_arc_h = 0;
                m.dash_hide_body = false;
                m.dash_surf_y = 0;
                pos.p = boundHero(g, u, r.e, g.nav.snap(pos.p));
                const slot = m.dash_slot;
                m.dash_slot = 255;
                if (slot < 4) abilities.dashImpact(g, r.e, slot);
            }
            continue;
        }
        if (b.has(.stun) or b.has(.root) or b.has(.knockup) or b.has(.suppress) or b.has(.stasis)) continue;
        if (findForcedMove(g, b, pos.p)) |fm| {
            const ghost = if (g.w.get(r.e, .hero)) |h| kits.ghost(h) else false;
            const step = r.get(.stats).ms * fm.scale * dt;
            const raw = if (ghost) slide(g, pos.p, fm.dir.mul(step)) else glide(g, &bodies, r.e, u.team, u.radius, pos.p, fm.dir.mul(step));
            pos.p = boundHero(g, u, r.e, raw);
            pos.face = fm.dir.angle();
            continue;
        }
        if (!m.moving) continue;
        const ghost = if (g.w.get(r.e, .hero)) |h| kits.ghost(h) else false;
        const before = pos.p;
        var budget = r.get(.stats).ms * dt;
        // Bodies in the way: walk a planned detour round them, re-planned only when it is blocked in turn.
        if (!ghost and m.i < m.len) {
            const target = if (g.w.get(r.e, .order)) |o| o.target else types.Entity.none;
            m.detour_wait -= dt;
            const reach = u.radius + detour.look;
            const end = m.path[m.len - 1];
            const way_blocked = if (m.detour_n > 0)
                detour.blocked(&bodies, r.e, u.team, target, u.radius, pos.p, m.detour[m.detour_i], reach, end)
            else
                detour.blocked(&bodies, r.e, u.team, target, u.radius, pos.p, m.path[m.i], reach, end) or
                    (m.i + 1 < m.len and pos.p.dist(m.path[m.i]) < reach and detour.blocked(&bodies, r.e, u.team, target, u.radius, m.path[m.i], m.path[m.i + 1], reach - pos.p.dist(m.path[m.i]), end));
            if (way_blocked) {
                if (m.detour_wait <= 0) {
                    m.detour_n = 0;
                    m.detour_wait = 0.8; // after a failed plan wait a while; after a good one, re-plan sooner if blocked again
                    if (detour.plan(g, &bodies, r.e, u.team, target, u.radius, pos.p, m.path[m.i..m.len])) |d| {
                        m.detour = d.points;
                        m.detour_n = d.n;
                        m.detour_i = 0;
                        m.detour_rejoin = @intCast(m.i + d.rejoin);
                        m.detour_wait = 0.2;
                    }
                }
                if (m.detour_n == 0) budget = 0; // no way round yet: wait (an old detour is kept until the next plan)
            }
        }
        // Only the last step's heading shows, so take its angle once.
        var face_to: ?Vec2 = null;
        const lock_face = if (g.w.get(r.e, .hero)) |h| (h.cast.slot < 4 and h.cast.owner_kind == .camille and h.cast.origin_slot == 1) else false;
        defer if (face_to) |v| if (!lock_face) {
            pos.face = v.angle();
        };
        while (budget > 0 and m.detour_n > 0) {
            const to = m.detour[m.detour_i];
            const d = to.sub(pos.p);
            const l = d.len();
            if (l < 3) {
                m.detour_i += 1;
                if (m.detour_i >= m.detour_n) {
                    m.detour_n = 0;
                    m.i = m.detour_rejoin;
                }
                continue;
            }
            const step = @min(budget, l);
            const was = pos.p;
            const raw = if (ghost) slide(g, pos.p, d.mul(step / l)) else glide(g, &bodies, r.e, u.team, u.radius, pos.p, d.mul(step / l));
            pos.p = boundHero(g, u, r.e, raw);
            face_to = if (pos.p.dist(was) > 0.5) pos.p.sub(was) else d;
            budget -= step;
            if (step < l) break;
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
            const raw = if (ghost) slide(g, pos.p, d.mul(step / l)) else glide(g, &bodies, r.e, u.team, u.radius, pos.p, d.mul(step / l));
            pos.p = boundHero(g, u, r.e, raw);
            face_to = if (pos.p.dist(was) > 0.5) pos.p.sub(was) else d;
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
                m.detour_n = 0;
            }
        } else m.stuck = 0;
    }
    separate(g, &bodies);
    clampArenaHeroes(g);
}

/// Undo overlaps without anyone being moved by someone else: a walker heading into a body steps back out of it
/// (both halfway when they walk into each other); standing units, and walkers heading away, stay put.
fn separate(g: *Game, b: *Bodies) void {
    b.refresh();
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
                if (detour.pack(b.team[i], b.team[j])) continue;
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

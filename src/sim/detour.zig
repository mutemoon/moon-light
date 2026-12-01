//! Local layer of movement. The route (map.zig) sees only terrain and buildings; when bodies stand in its way, plan
//! a short path around them on a small grid, bodies as obstacles grown by both radii, and rejoin the route.
//! Nobody makes way for anyone: a walker goes around, or waits, and only re-plans when its way is blocked again.
const std = @import("std");
const math = @import("../math.zig");
const comp = @import("components.zig");
const map = @import("map.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const Vec2 = math.Vec2;
const Game = game.Game;

/// Every living walker as flat lists, padded to whole vectors: where it stands and which way it walks (zero when it
/// stands still). Nobody is ever moved by someone else, so a walker that bumps into a body must go around it or wait.
pub const Bodies = struct {
    const cap = comp.Mover.max_count + 8;
    x: [cap]f32 = undefined,
    y: [cap]f32 = undefined,
    r: [cap]f32 = undefined,
    /// heading, unit length or zero
    hx: [cap]f32 = undefined,
    hy: [cap]f32 = undefined,
    e: [cap]types.Entity = undefined,
    team: [cap]u8 = undefined,
    pos: [cap]*comp.Position = undefined,
    mover: [cap]*comp.Mover = undefined,
    n: usize = 0,
    /// Bodies bucketed by square cells of `cell` units: `order[start[c]..start[c + 1]]` are cell c's.
    start: [cells * cells + 1]u16 = undefined,
    order: [cap]u16 = undefined,
    /// Position and radius in cell order (`order`), padded, for screening a cell's bodies eight at a time.
    sx: [cap + 8]f32 = undefined,
    sy: [cap + 8]f32 = undefined,
    sr: [cap + 8]f32 = undefined,

    const V = @Vector(8, f32);
    const lane: @Vector(8, u32) = std.simd.iota(u32, 8);

    /// Lanes of `order[k..k + 8]` (those before `end`) whose box comes within `reach` (plus their radius) of `at`.
    inline fn boxed(b: *const Bodies, k: usize, end: usize, at: Vec2, reach: f32) u8 {
        const dx = @abs(@as(V, b.sx[k..][0..8].*) - @as(V, @splat(at.x)));
        const dy = @abs(@as(V, b.sy[k..][0..8].*) - @as(V, @splat(at.y)));
        const lim = @as(V, b.sr[k..][0..8].*) + @as(V, @splat(reach));
        const live = @as(@Vector(8, u32), @splat(@intCast(k))) + lane < @as(@Vector(8, u32), @splat(@intCast(end)));
        return @bitCast(live & (dx < lim) & (dy < lim));
    }

    pub const cell: f32 = 512;
    pub const cells: usize = @intFromFloat(@ceil(map.width / cell));
    /// Widest body there is, for how far around a cell to look.
    pub const widest: f32 = 120;

    pub fn cellOf(v: f32) usize {
        return @intFromFloat(std.math.clamp(@floor(v / cell), 0, @as(f32, cells - 1)));
    }

    /// A body (other than `self`) overlapping a circle of `radius` at `at`, if any.
    pub fn near(b: *const Bodies, at: Vec2, radius: f32, self: types.Entity, team: u8) ?usize {
        const reach = radius + widest;
        for (cellOf(at.y - reach)..cellOf(at.y + reach) + 1) |cy| for (cellOf(at.x - reach)..cellOf(at.x + reach) + 1) |cx| {
            const c = cy * cells + cx;
            const end = b.start[c + 1];
            var k: usize = b.start[c];
            while (k < end) : (k += 8) {
                // Screen by box, then the exact test, in the same order as one by one.
                var bits = b.boxed(k, end, at, radius);
                while (bits != 0) {
                    const i: usize = b.order[k + @ctz(bits)];
                    bits &= bits - 1;
                    if (b.e[i].eql(self) or pack(team, b.team[i])) continue;
                    if (Vec2.init(b.x[i], b.y[i]).dist(at) < radius + b.r[i]) return i;
                }
            }
        };
        return null;
    }

    /// Positions and headings again after everyone moved (the cells are left as they were).
    pub fn refresh(b: *Bodies) void {
        for (0..b.n) |i| {
            const p = b.pos[i].p;
            const h = heading(b.mover[i], p);
            b.x[i] = p.x;
            b.y[i] = p.y;
            b.hx[i] = h.x;
            b.hy[i] = h.y;
        }
    }

    pub fn fill(b: *Bodies, g: *Game) void {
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
            b.team[b.n] = u.team;
            b.pos[b.n] = pos;
            b.mover[b.n] = m;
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
            b.sx[fill_at[c]] = b.x[i];
            b.sy[fill_at[c]] = b.y[i];
            b.sr[fill_at[c]] = b.r[i];
            fill_at[c] += 1;
        }
        for (b.n..b.n + 8) |k| {
            b.sx[k] = std.math.inf(f32);
            b.sy[k] = 0;
            b.sr[k] = 0;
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
pub fn heading(m: *const comp.Mover, p: Vec2) Vec2 {
    if (!m.moving or m.i >= m.len) return .{};
    const d = m.path[m.i].sub(p);
    const l = d.len();
    return if (l < 1) .{} else d.mul(1 / l);
}

/// Monsters of the jungle move as packs and never block one another (a camp walking home goes through itself).
pub fn pack(team_a: u8, team_b: u8) bool {
    return team_a == neutral and team_b == neutral;
}
const neutral = @import("jungle.zig").neutral;

/// How far ahead (beyond the two radii) a walker checks its way for bodies.
pub const look: f32 = 260;
/// Extra room kept from a body when planning around it.
const gap: f32 = 8;
/// How far inside that room a walker on a detour may drift before it counts as blocked.
const slack: f32 = 10;
/// The planning window: `win` cells of `win_cell` units a side, centred on the walker.
const win = 36;
const win_cell: f32 = 25; // half a nav cell, so the window's ground is read straight off the nav grid
const half: f32 = win * win_cell / 2;
/// How far along the route a detour may rejoin it, and how far past the last body in the way.
const reach_max: f32 = 2 * half - 5 * win_cell;
const rejoin_past: f32 = 300;

/// A body is in the way of a walker heading `dir` when it stands still or comes towards it; one walking the same way
/// is followed, not passed.
fn obstacle(b: *const Bodies, i: usize, dir: Vec2) bool {
    return b.hx[i] * dir.x + b.hy[i] * dir.y <= 0;
}

/// Whether a body (not `self` or `target`) blocks the way from `p` to `q`, looking at most `upto` along it.
/// Bodies already behind (or level with) the walker do not count: it is leaving them.
/// A body next to `end` (where the walk ends) is not in the way: the walker is arriving beside it.
pub fn blocked(b: *const Bodies, self: types.Entity, team: u8, target: types.Entity, radius: f32, p: Vec2, q: Vec2, upto: f32, end: ?Vec2) bool {
    const d = q.sub(p);
    const l = d.len();
    if (l < 1) return false;
    const dir = d.mul(1 / l);
    const run = @min(l, upto);
    const tip = p.add(dir.mul(run));
    const pad = radius + Bodies.widest;
    for (Bodies.cellOf(@min(p.y, tip.y) - pad)..Bodies.cellOf(@max(p.y, tip.y) + pad) + 1) |cy| for (Bodies.cellOf(@min(p.x, tip.x) - pad)..Bodies.cellOf(@max(p.x, tip.x) + pad) + 1) |cx| {
        const c = cy * Bodies.cells + cx;
        const cend = b.start[c + 1];
        var k: usize = b.start[c];
        while (k < cend) : (k += 8) {
            // Screen: ahead within the run, and sideways within reach (the exact test below needs both).
            const V = Bodies.V;
            const rx = @as(V, b.sx[k..][0..8].*) - @as(V, @splat(p.x));
            const ry = @as(V, b.sy[k..][0..8].*) - @as(V, @splat(p.y));
            const br: V = b.sr[k..][0..8].*;
            const tv = rx * @as(V, @splat(dir.x)) + ry * @as(V, @splat(dir.y));
            const lat = @abs(ry * @as(V, @splat(dir.x)) - rx * @as(V, @splat(dir.y)));
            const live = @as(@Vector(8, u32), @splat(@intCast(k))) + Bodies.lane < @as(@Vector(8, u32), @splat(@intCast(cend)));
            var bits: u8 = @bitCast(live & (tv > @as(V, @splat(0))) & (tv <= @as(V, @splat(run)) + br) & (lat < br + @as(V, @splat(radius))));
            while (bits != 0) {
                const i: usize = b.order[k + @ctz(bits)];
                bits &= bits - 1;
                const rel = Vec2.init(b.x[i], b.y[i]).sub(p);
                const t = rel.dot(dir);
                if (t <= 0 or t > run + b.r[i]) continue;
                if (b.e[i].eql(self) or b.e[i].eql(target) or pack(team, b.team[i]) or !obstacle(b, i, dir)) continue;
                if (end) |e| if (Vec2.init(b.x[i], b.y[i]).dist(e) < radius + b.r[i] + gap) continue;
                // A little slack below what plans keep (`gap` plus a cell), so a fresh detour is not judged blocked.
                if (rel.sub(dir.mul(@min(t, run))).len() < radius + b.r[i] - slack) return true;
            }
        }
    };
    return false;
}

pub const max_points = 6;
pub const Detour = struct { n: u8, points: [max_points]Vec2, rejoin: u8 };

/// A way around the bodies on the route (`route[0]` is the next waypoint) that rejoins it past them: the points to
/// walk, and how many waypoints of the route it skips. Null when nothing blocks, or no way exists (then wait).
pub fn plan(g: *Game, b: *const Bodies, self: types.Entity, team: u8, target: types.Entity, radius: f32, p: Vec2, route: []const Vec2) ?Detour {
    if (route.len == 0) return null;
    const head = route[0].sub(p);
    if (head.len() < 1) return null;
    const dir = head.norm();
    // Mostly ahead of the walker, on the world's 25-unit lattice (the map is a whole number of cells, so this stays
    // half-turn symmetric).
    const centre = p.add(dir.mul(half - 3 * win_cell));
    const origin = Vec2.init(@floor((centre.x - half) / win_cell) * win_cell, @floor((centre.y - half) / win_cell) * win_cell);
    // Free cells: walkable ground away from every body in the way, by both radii.
    var free: [win * win]bool = undefined;
    const ox: i32 = @intFromFloat(origin.x / win_cell);
    const oy: i32 = @intFromFloat(origin.y / win_cell);
    for (0..win) |y| {
        const wy = oy + @as(i32, @intCast(y)); // in half nav cells
        for (0..win) |x| {
            const wx = ox + @as(i32, @intCast(x));
            free[y * win + x] = g.nav.openCell(@divFloor(wx, 2), @divFloor(wy, 2));
        }
    }
    const pad = radius + Bodies.widest + gap;
    for (Bodies.cellOf(p.y - half - pad)..Bodies.cellOf(p.y + half + pad) + 1) |cy| for (Bodies.cellOf(p.x - half - pad)..Bodies.cellOf(p.x + half + pad) + 1) |cx| {
        const c = cy * Bodies.cells + cx;
        for (b.order[b.start[c]..b.start[c + 1]]) |oi| {
            const i: usize = oi;
            if (b.e[i].eql(self) or b.e[i].eql(target) or pack(team, b.team[i]) or !obstacle(b, i, dir)) continue;
            const at = Vec2.init(b.x[i], b.y[i]);
            if (at.dist(route[route.len - 1]) < radius + b.r[i] + gap) continue; // beside where the walk ends
            const grow = radius + b.r[i] + gap;
            const x0 = winCell(at.x - grow - origin.x) orelse 0;
            const x1 = winCell(at.x + grow - origin.x) orelse win - 1;
            const y0 = winCell(at.y - grow - origin.y) orelse 0;
            const y1 = winCell(at.y + grow - origin.y) orelse win - 1;
            if (at.x + grow < origin.x or at.y + grow < origin.y or at.x - grow > origin.x + 2 * half or at.y - grow > origin.y + 2 * half) continue;
            for (y0..y1 + 1) |y| for (x0..x1 + 1) |x| {
                if (cellCentre(origin, x, y).dist(at) < grow) free[y * win + x] = false;
            };
        }
    };
    // Rejoin: walk the route in short steps; the furthest free spot past the last blocked one, within the window.
    var rejoin_at: ?Vec2 = null;
    var rejoin_i: u8 = 0;
    var seen_block = false;
    var far = p; // the last route sample inside the window
    var far_i: u8 = 0;
    var from = p;
    var walked: f32 = 0;
    var last_block: f32 = 0;
    seg: for (route, 0..) |wp, k| {
        const d = wp.sub(from);
        const l = d.len();
        var s: f32 = win_cell;
        while (s <= l) : (s += win_cell) {
            walked += win_cell;
            if (walked > reach_max) break :seg;
            const at = from.add(d.mul(s / l));
            if (winCell2(origin, at) == null) break :seg; // the route leaves the window
            if (seen_block and rejoin_at != null and walked > last_block + rejoin_past) break :seg;
            far = at;
            far_i = @intCast(k);
            const ok = isFree(&free, origin, at);
            if (!ok) {
                seen_block = true;
                last_block = walked;
                rejoin_at = null;
            } else if (seen_block) {
                // As far along as the window allows, so the way back to the route is a gentle slope.
                rejoin_at = at;
                rejoin_i = @intCast(k);
            }
        }
        walked += l - (s - win_cell);
        // The route's end itself, when free past the bodies.
        if (k + 1 == route.len and seen_block and walked <= last_block + rejoin_past and isFree(&free, origin, wp)) {
            rejoin_at = wp;
            rejoin_i = @intCast(k);
        }
        from = wp;
    }
    if (!seen_block) return null;
    // No free spot past the bodies inside the window: head for the far end anyway, as near as it can be reached.
    const rejoins = rejoin_at != null;
    const goal_at = rejoin_at orelse far;
    const start = winCell2(origin, p) orelse return null;
    const goal = winCell2(origin, goal_at) orelse return null;
    // A* over the window, eight neighbours, no corner cutting.
    var gs: [win * win]f32 = @splat(std.math.floatMax(f32));
    var parent: [win * win]u16 = undefined;
    var closed: [win * win]bool = @splat(false);
    const Node = struct { f: f32, c: u16 };
    var heap: [win * win * 4]Node = undefined;
    var hn: usize = 0;
    free[start] = true;
    gs[start] = 0;
    parent[start] = @intCast(start);
    heap[0] = .{ .f = 0, .c = @intCast(start) };
    hn = 1;
    const gx: f32 = @floatFromInt(goal % win);
    const gy: f32 = @floatFromInt(goal / win);
    // Neighbour order breaks ties; the far side's units search it turned half round, so both sides of the
    // (half-turn symmetric) map make the same choices.
    const fwd = [8][2]i32{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1 }, .{ 0, 1 }, .{ 1, 1 } };
    const rev = [8][2]i32{ .{ 1, 1 }, .{ 0, 1 }, .{ -1, 1 }, .{ 1, 0 }, .{ -1, 0 }, .{ 1, -1 }, .{ 0, -1 }, .{ -1, -1 } };
    const dirs = if (team == 1) &rev else &fwd;
    var found = false;
    var best: usize = start;
    var best_h: f32 = octile(@floatFromInt(start % win), @floatFromInt(start / win), gx, gy);
    const start_h = best_h;
    while (hn > 0) {
        // pop min
        const top = heap[0];
        hn -= 1;
        if (hn > 0) {
            const last = heap[hn];
            var i: usize = 0;
            while (true) {
                var c = i * 2 + 1;
                if (c >= hn) break;
                if (c + 1 < hn and heap[c + 1].f < heap[c].f) c += 1;
                if (last.f <= heap[c].f) break;
                heap[i] = heap[c];
                i = c;
            }
            heap[i] = last;
        }
        const c: usize = top.c;
        if (closed[c]) continue;
        closed[c] = true;
        const hc = octile(@floatFromInt(c % win), @floatFromInt(c / win), gx, gy);
        if (hc < best_h) {
            best_h = hc;
            best = c;
        }
        if (c == goal) {
            found = true;
            break;
        }
        const cx: i32 = @intCast(c % win);
        const cy: i32 = @intCast(c / win);
        for (dirs) |dd| {
            const nx = cx + dd[0];
            const ny = cy + dd[1];
            if (nx >= 0 and ny >= 0 and nx < win and ny < win) {
                const nc: usize = @intCast(ny * win + nx);
                const diag = dd[0] != 0 and dd[1] != 0;
                const ok = free[nc] and (!diag or (free[@intCast(cy * win + nx)] and free[@intCast(ny * win + cx)]));
                if (ok and !closed[nc]) {
                    const ng = gs[c] + @as(f32, if (diag) 1.41421 else 1);
                    if (ng < gs[nc] and hn < heap.len) {
                        gs[nc] = ng;
                        parent[nc] = @intCast(c);
                        const ax = @abs(@as(f32, @floatFromInt(nx)) - gx);
                        const ay = @abs(@as(f32, @floatFromInt(ny)) - gy);
                        var i = hn;
                        const node: Node = .{ .f = ng + @max(ax, ay) + 0.41421 * @min(ax, ay), .c = @as(u16, @intCast(nc)) };
                        hn += 1;
                        while (i > 0) {
                            const pi = (i - 1) / 2;
                            if (heap[pi].f <= node.f) break;
                            heap[i] = heap[pi];
                            i = pi;
                        }
                        heap[i] = node;
                    }
                }
            }
        }
    }
    // Unreachable: settle for the reachable cell nearest to it, if that is real progress (else wait).
    const end_cell = if (found) goal else best;
    if (!found and best_h > start_h - 4) return null;
    // Cells back to the start, then string-pull over the free cells.
    var raw: [win * win]Vec2 = undefined;
    var rl: usize = 0;
    var c: usize = end_cell;
    while (c != start) : (c = parent[c]) {
        raw[rl] = cellCentre(origin, c % win, c / win);
        rl += 1;
    }
    std.mem.reverse(Vec2, raw[0..rl]);
    if (rl == 0) return null;
    const end_at = if (found) goal_at else raw[rl - 1];
    raw[rl - 1] = end_at;
    // Back on the route only when the goal was the rejoin spot; else carry on from the same waypoint.
    var out: Detour = .{ .n = 0, .points = @splat(.{}), .rejoin = if (found and rejoins) rejoin_i else if (found) far_i else 0 };
    var cur = p;
    var i: usize = 0;
    while (i < rl and out.n < max_points) {
        var j = rl - 1;
        while (j > i and !clearLine(&free, origin, cur, raw[j])) j -= 1;
        out.points[out.n] = raw[j];
        out.n += 1;
        cur = raw[j];
        i = j + 1;
    }
    const last = out.points[out.n - 1];
    if (last.x != end_at.x or last.y != end_at.y) return null; // too winding for the point budget
    return out;
}

fn octile(x: f32, y: f32, gx: f32, gy: f32) f32 {
    const ax = @abs(x - gx);
    const ay = @abs(y - gy);
    return @max(ax, ay) + 0.41421 * @min(ax, ay);
}

fn cellCentre(origin: Vec2, x: usize, y: usize) Vec2 {
    return origin.add(.{ .x = (@as(f32, @floatFromInt(x)) + 0.5) * win_cell, .y = (@as(f32, @floatFromInt(y)) + 0.5) * win_cell });
}
fn winCell(v: f32) ?usize {
    if (v < 0) return null;
    const i: usize = @intFromFloat(v / win_cell);
    return if (i < win) i else null;
}
fn winCell2(origin: Vec2, p: Vec2) ?usize {
    const x = winCell(p.x - origin.x) orelse return null;
    const y = winCell(p.y - origin.y) orelse return null;
    return y * win + x;
}
fn isFree(free: *const [win * win]bool, origin: Vec2, p: Vec2) bool {
    const c = winCell2(origin, p) orelse return false;
    return free[c];
}
/// Every sample along a→b (each 0.4 cell) on a free cell; eight samples at a time, each lane the scalar step.
fn clearLine(free: *const [win * win]bool, origin: Vec2, a: Vec2, b: Vec2) bool {
    const steps: usize = @intFromFloat(a.dist(b) / (win_cell * 0.4) + 1);
    const V = @Vector(8, f32);
    const U = @Vector(8, u32);
    const sf: V = @splat(@floatFromInt(steps));
    const ex: V = @splat(b.x - a.x);
    const ey: V = @splat(b.y - a.y);
    var base: usize = 0;
    while (base <= steps) : (base += 8) {
        const idx = @as(U, @splat(@intCast(base))) + std.simd.iota(u32, 8);
        const t = @as(V, @floatFromInt(idx)) / sf;
        // a.lerp(b, t) - origin, as the scalar path computes it
        const x = (@as(V, @splat(a.x)) + ex * t) - @as(V, @splat(origin.x));
        const y = (@as(V, @splat(a.y)) + ey * t) - @as(V, @splat(origin.y));
        inline for (0..8) |k| {
            if (idx[k] <= steps) {
                const c = winCell2Raw(x[k], y[k]) orelse return false;
                if (!free[c]) return false;
            }
        }
    }
    return true;
}
fn winCell2Raw(x: f32, y: f32) ?usize {
    const cx = winCell(x) orelse return null;
    const cy = winCell(y) orelse return null;
    return cy * win + cx;
}

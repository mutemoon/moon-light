//! Lanes, structures and spots read from moon.map (via terrain.zig), and the navigation grid.
const std = @import("std");
const math = @import("../math.zig");
pub const terrain = @import("terrain.zig");
const Vec2 = math.Vec2;

/// Simulation units per metre: the presentation layer divides world positions and sizes by this.
pub const unit_per_m: f32 = 100;
pub const width = 14000;
pub const height = 14000;
pub const wf: f32 = width;
pub const hf: f32 = height;

pub const lane_count = 3;
pub const lane_half_width: f32 = 420;

/// Waypoints from team 0's core to team 1's core. lane 0 = top-left corner, 1 = diagonal, 2 = bottom-right corner.
pub const lanes = [lane_count][]const Vec2{ &side(false), &mid, &side(true) };
const mid = blk: {
    const h = terrain.lane(1);
    var out: [h.len * 2 - 1]Vec2 = undefined;
    for (h, 0..) |q, i| {
        out[i] = cells(q[0], q[1]);
        out[out.len - 1 - i] = turned(out[i]);
    }
    break :blk out;
};
/// Side lanes reflect across the river axis; bottom is top with x and y swapped.
fn side(comptime swap: bool) [terrain.lane(0).len * 2 - 1]Vec2 {
    const h = terrain.lane(0);
    var out: [h.len * 2 - 1]Vec2 = undefined;
    for (h, 0..) |q, i| {
        const p = cells(q[0], q[1]);
        const r = v(wf - p.y, hf - p.x);
        out[i] = if (swap) v(p.y, p.x) else p;
        out[out.len - 1 - i] = if (swap) v(r.y, r.x) else r;
    }
    return out;
}
/// Grid cells -> units.
fn cells(x: f32, y: f32) Vec2 {
    return v(x * terrain.cell_m * unit_per_m, y * terrain.cell_m * unit_per_m);
}

pub const Spot = struct { p: Vec2, kind: u8 };
/// Every mark in the props layer of team 0's half, at its cell centre.
pub const spots = blk: {
    @setEvalBranchQuota(4000000);
    var out: [256]Spot = undefined;
    var k: usize = 0;
    for (0..terrain.n) |y| for (0..terrain.n - y) |x| {
        if (x + y == terrain.n - 1 and x >= terrain.n / 2) continue;
        const c = terrain.at(.props, x, y);
        if (c == '.') continue;
        out[k] = .{ .p = cells(@as(f32, x) + 0.5, @as(f32, y) + 0.5), .kind = c };
        k += 1;
    };
    const final = out[0..k].*;
    break :blk final;
};
fn only(comptime kind: u8) Vec2 {
    for (spots) |s| if (s.kind == kind) return s.p;
    unreachable;
}

fn v(x: f32, y: f32) Vec2 {
    return .{ .x = x, .y = y };
}

/// Half turn about the centre: swaps the bases, and the top lane with the bottom lane.
pub fn turned(p: Vec2) Vec2 {
    return .{ .x = wf - p.x, .y = hf - p.y };
}

pub fn forTeam(p: Vec2, team: u8) Vec2 {
    return if (team == 0) p else turned(p);
}

/// k-th waypoint as seen by `team` walking toward the enemy.
pub fn waypoint(lane: usize, team: u8, k: usize) Vec2 {
    const l = lanes[lane];
    return if (team == 0) l[k] else l[l.len - 1 - k];
}

pub const fountain = only('F');
pub const fountain_radius: f32 = 650;
pub const core = only('C');

pub const TowerSpot = struct { p: Vec2, lane: u8, tier: u8 };
/// Team 0's towers; team 1's are turned, which also swaps their side lanes (`laneFor`).
/// Tiers as marked in moon.map (1..4, minus one). Lane is meaningless for guards.
pub const tier_outer = 0;
pub const tier_inner = 1;
pub const tier_guard = 2;
pub const tier_high = 3;
/// Order they must fall in: outer, inner, high, guards, core.
pub const towers = blk: {
    @setEvalBranchQuota(100000);
    var out: [16]TowerSpot = undefined;
    var k: usize = 0;
    for (spots) |s| if (s.kind >= '1' and s.kind <= '4') {
        out[k] = .{ .p = s.p, .lane = laneOf(s.p), .tier = s.kind - '1' };
        k += 1;
    };
    const final = out[0..k].*;
    break :blk final;
};
fn laneOf(p: Vec2) u8 {
    return if (@abs(p.x - p.y) < 1200) 1 else if (p.y > p.x) 0 else 2;
}
/// Team 0's barracks, by lane.
pub const barracks = blk: {
    var out: [lane_count]Vec2 = undefined;
    for (spots) |s| if (s.kind == 'B') {
        out[laneOf(s.p)] = s.p;
    };
    break :blk out;
};
/// Team 0's jungle camps (`b w t r h g` in moon.map); team 1's are turned.
pub const camps = blk: {
    var out: [16]Spot = undefined;
    var k: usize = 0;
    for (spots) |s| if (std.mem.indexOfScalar(u8, "bwtrhg", s.kind) != null) {
        out[k] = s;
        k += 1;
    };
    const final = out[0..k].*;
    break :blk final;
};
/// Team 0's lane tower of a tier.
pub fn tower(lane: u8, tier: u8) Vec2 {
    for (towers) |t| if (t.lane == lane and t.tier == tier) return t.p;
    unreachable;
}
pub fn laneFor(lane: u8, team: u8) u8 {
    return if (team == 0) lane else lane_count - 1 - lane;
}

pub const unit_clearance: f32 = 45;
pub const tower_radius: f32 = 110;
pub const core_radius: f32 = 220;
pub const barracks_radius: f32 = 150;

pub const max_path = 24;

/// Navigation cell size in units; the grid is width/cell_size cells on a side.
pub const cell_size: f32 = 50;
const grid = width / 50;
const n = grid * grid;

const Node = struct { f: f32, c: u32 };

/// Search memory, one per thread and shared by all its matches: a search leaves nothing behind that the next can see.
const Scratch = struct {
    const Cell = struct { g: f32 = 0, stamp: u32 = 0, closed: u32 = 0, parent: u32 = 0 };
    cell: [n]Cell = @splat(.{}),
    gen: u32 = 0,
    heap: [n * 8]Node = undefined,
    heap_len: usize = 0,

    fn begin(s: *Scratch) u32 {
        s.gen +%= 1;
        if (s.gen == 0) {
            s.cell = @splat(.{});
            s.gen = 1;
        }
        s.heap_len = 0;
        return s.gen;
    }

    fn push(s: *Scratch, node: Node) void {
        if (s.heap_len == s.heap.len) return;
        var i = s.heap_len;
        s.heap_len += 1;
        while (i > 0) {
            const p = (i - 1) / 2;
            if (s.heap[p].f <= node.f) break;
            s.heap[i] = s.heap[p];
            i = p;
        }
        s.heap[i] = node;
    }

    fn pop(s: *Scratch) ?Node {
        if (s.heap_len == 0) return null;
        const top = s.heap[0];
        s.heap_len -= 1;
        if (s.heap_len == 0) return top;
        const last = s.heap[s.heap_len];
        var i: usize = 0;
        while (true) {
            var c = i * 2 + 1;
            if (c >= s.heap_len) break;
            if (c + 1 < s.heap_len and s.heap[c + 1].f < s.heap[c].f) c += 1;
            if (last.f <= s.heap[c].f) break;
            s.heap[i] = s.heap[c];
            i = c;
        }
        s.heap[i] = last;
        return top;
    }
};
threadlocal var scratch: Scratch = .{};

/// Walking distances from a few landmarks over bare terrain, in eighths of a cell. Structures only lengthen a trip,
/// so the differences bound it from below and keep searches narrow. Read-only after `ensure`.
const marks = 8;
const Row = [marks]i16;
var rows: [n]Row = undefined;
var terrain_blocked: [n]u8 = undefined;
var ready = false;

/// Build the shared tables. Call once before any thread starts a match.
pub fn ensure() void {
    if (ready) return;
    terrain.ensure();
    for (&terrain_blocked, 0..) |*b, c| b.* = @intFromBool(terrain.wall(center(c).mul(1 / unit_per_m)) < unit_clearance / unit_per_m);
    const bare: Nav = .{ .blocked = terrain_blocked };
    for (0..marks) |k| {
        // Corners and edge middles: every long trip points away from some of them.
        const at = ([marks][2]f32{ .{ 0.08, 0.08 }, .{ 0.92, 0.92 }, .{ 0.08, 0.92 }, .{ 0.92, 0.08 }, .{ 0.5, 0.08 }, .{ 0.5, 0.92 }, .{ 0.08, 0.5 }, .{ 0.92, 0.5 } })[k];
        const sc = &scratch;
        const gen = sc.begin();
        const start = cellOf(bare.snap(v(at[0] * wf, at[1] * hf)));
        sc.cell[start] = .{ .stamp = gen };
        sc.push(.{ .f = 0, .c = @intCast(start) });
        for (&rows) |*r| r[k] = 0;
        while (sc.pop()) |nd| {
            const here = &sc.cell[nd.c];
            if (here.closed == gen) continue;
            here.closed = gen;
            rows[nd.c][k] = @intFromFloat(@min(here.g * 8, 32000));
            var it: Steps = .{ .c = nd.c };
            while (it.next(&bare)) |s| {
                const next = &sc.cell[s.c];
                if (next.closed == gen or (next.stamp == gen and next.g <= here.g + s.cost)) continue;
                next.stamp = gen;
                next.g = here.g + s.cost;
                sc.push(.{ .f = next.g, .c = @intCast(s.c) });
            }
        }
    }
    ready = true;
}

/// Open neighbours of a cell; diagonals may not cut corners.
const Steps = struct {
    c: usize,
    i: u8 = 0,
    const dirs = [8][2]i32{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1 }, .{ 0, 1 }, .{ 1, 1 } };

    fn next(s: *Steps, nav: *const Nav) ?struct { c: usize, cost: f32 } {
        const cx: i32 = @intCast(s.c % grid);
        const cy: i32 = @intCast(s.c / grid);
        while (s.i < dirs.len) {
            const dx, const dy = dirs[s.i];
            s.i += 1;
            const nx = cx + dx;
            const ny = cy + dy;
            if (nx < 0 or ny < 0 or nx >= grid or ny >= grid) continue;
            const nc: usize = @intCast(ny * grid + nx);
            if (nav.blocked[nc] != 0) continue;
            if (dx == 0 or dy == 0) return .{ .c = nc, .cost = 1 };
            if (nav.blocked[@intCast(cy * grid + nx)] != 0 or nav.blocked[@intCast(ny * grid + cx)] != 0) continue;
            return .{ .c = nc, .cost = 1.41421 };
        }
        return null;
    }
};

fn cellOf(p: Vec2) usize {
    const x: usize = @intFromFloat(std.math.clamp(@floor(p.x / cell_size), 0, grid - 1));
    const y: usize = @intFromFloat(std.math.clamp(@floor(p.y / cell_size), 0, grid - 1));
    return y * grid + x;
}

fn center(c: usize) Vec2 {
    return v((@as(f32, @floatFromInt(c % grid)) + 0.5) * cell_size, (@as(f32, @floatFromInt(c / grid)) + 0.5) * cell_size);
}

/// About 6 ms of searching; a trip across the whole map takes a few thousand cells.
pub const tick_budget: i32 = 24000;

pub const Nav = struct {
    blocked: [n]u8, // reference count so structures can be removed
    /// Cells searches may still expand this tick; whoever comes after it runs out asks again next tick.
    budget: i32 = tick_budget,

    pub fn reset(nav: *Nav) void {
        ensure();
        nav.* = .{ .blocked = terrain_blocked };
    }

    /// Adds or removes the cells whose centres lie within `r + unit_clearance` of `p`.
    pub fn circle(nav: *Nav, p: Vec2, r: f32, add: bool) void {
        const rr = r + unit_clearance;
        const x0: usize = @intFromFloat(std.math.clamp(@floor((p.x - rr) / cell_size), 0, grid - 1));
        const x1: usize = @intFromFloat(std.math.clamp(@floor((p.x + rr) / cell_size), 0, grid - 1));
        const y0: usize = @intFromFloat(std.math.clamp(@floor((p.y - rr) / cell_size), 0, grid - 1));
        const y1: usize = @intFromFloat(std.math.clamp(@floor((p.y + rr) / cell_size), 0, grid - 1));
        for (y0..y1 + 1) |y| for (x0..x1 + 1) |x| {
            if (center(y * grid + x).dist(p) >= rr) continue;
            const b = &nav.blocked[y * grid + x];
            if (add) b.* += 1 else b.* -|= 1;
        };
    }

    pub fn walkable(nav: *const Nav, p: Vec2) bool {
        if (p.x < 0 or p.y < 0 or p.x >= wf or p.y >= hf) return false;
        return nav.blocked[cellOf(p)] == 0;
    }

    /// Nearest walkable point (the input itself when already walkable). Searches outward ring by ring.
    pub fn snap(nav: *const Nav, p: Vec2) Vec2 {
        if (nav.walkable(p)) return p;
        const c = cellOf(p);
        const cx: i32 = @intCast(c % grid);
        const cy: i32 = @intCast(c / grid);
        var best = p;
        var bd: f32 = std.math.floatMax(f32);
        var r: i32 = 0;
        while (r < grid) : (r += 1) {
            var dy: i32 = -r;
            while (dy <= r) : (dy += 1) {
                const edge_row = dy == -r or dy == r;
                var dx: i32 = -r;
                while (dx <= r) : (dx += if (edge_row or r == 0) 1 else 2 * r) {
                    const x = cx + dx;
                    const y = cy + dy;
                    if (x < 0 or y < 0 or x >= grid or y >= grid) continue;
                    const q: usize = @intCast(y * grid + x);
                    if (nav.blocked[q] != 0) continue;
                    const d = center(q).dist(p);
                    if (d < bd) {
                        bd = d;
                        best = center(q);
                    }
                }
            }
            if (bd <= @as(f32, @floatFromInt(r)) * cell_size) break;
        }
        return best;
    }

    pub fn los(nav: *const Nav, a: Vec2, b: Vec2) bool {
        const d = a.dist(b);
        const steps: usize = @intFromFloat(d / (cell_size * 0.3) + 1);
        for (0..steps + 1) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
            if (!nav.walkable(a.lerp(b, t))) return false;
        }
        return true;
    }

    /// Lower bound in cells: open-ground distance, or what the landmarks prove.
    fn hCells(c: usize, goal: usize) f32 {
        const dx = @abs(@as(f32, @floatFromInt(c % grid)) - @as(f32, @floatFromInt(goal % grid)));
        const dy = @abs(@as(f32, @floatFromInt(c / grid)) - @as(f32, @floatFromInt(goal / grid)));
        const far: f32 = @floatFromInt(@reduce(.Max, @abs(@as(@Vector(marks, i16), rows[c]) - @as(@Vector(marks, i16), rows[goal]))));
        return @max(@max(dx, dy) + 0.41421 * @min(dx, dy), (far - 1) / 8);
    }

    /// Fills `out` with smoothed waypoints ending at the (snapped) goal.
    pub fn findPath(nav: *Nav, from_raw: Vec2, to_raw: Vec2, out: *[max_path]Vec2) usize {
        const from = nav.snap(from_raw);
        const to = nav.snap(to_raw);
        if (nav.los(from, to)) {
            out[0] = to;
            return 1;
        }
        const start = cellOf(from);
        const goal = cellOf(to);
        const sc = &scratch;
        const gen = sc.begin();
        sc.cell[start] = .{ .stamp = gen, .parent = @intCast(start) };
        sc.push(.{ .f = 0, .c = @intCast(start) });
        var best = start;
        var best_h: f32 = hCells(start, goal);
        while (sc.pop()) |nd| {
            nav.budget -= 1;
            const c: usize = nd.c;
            const here = &sc.cell[c];
            if (here.closed == gen) continue;
            here.closed = gen;
            const h0 = hCells(c, goal);
            if (h0 < best_h) {
                best_h = h0;
                best = c;
            }
            if (c == goal) break;
            var it: Steps = .{ .c = c };
            while (it.next(nav)) |e| {
                const next = &sc.cell[e.c];
                const ng = here.g + e.cost;
                if (next.closed == gen or (next.stamp == gen and next.g <= ng)) continue;
                next.stamp = gen;
                next.g = ng;
                next.parent = @intCast(c);
                sc.push(.{ .f = ng + hCells(e.c, goal), .c = @intCast(e.c) });
            }
        }
        // Reconstruct, then string-pull from the start.
        var raw: [1024]Vec2 = undefined;
        var rl: usize = 0;
        var c = best;
        while (c != start and rl < raw.len) : (c = sc.cell[c].parent) {
            raw[rl] = center(c);
            rl += 1;
        }
        std.mem.reverse(Vec2, raw[0..rl]);
        if (best == goal and rl > 0) raw[rl - 1] = to;
        var cur = from;
        var i: usize = 0;
        var count: usize = 0;
        while (i < rl and count < max_path) {
            var j = rl - 1;
            while (j > i and !nav.los(cur, raw[j])) j -= 1;
            out[count] = raw[j];
            cur = raw[j];
            count += 1;
            i = j + 1;
        }
        return count;
    }
};

test "terrain is fair, connected and clear of the lanes" {
    const nav = try std.testing.allocator.create(Nav);
    defer std.testing.allocator.destroy(nav);
    nav.reset();
    var out: [max_path]Vec2 = undefined;
    const home = v(2400, 2400);
    const k = nav.findPath(home, turned(home), &out);
    try std.testing.expect(out[k - 1].dist(turned(home)) < 1);
    var prev = home;
    for (out[0..k]) |p| {
        try std.testing.expect(nav.los(prev, p));
        prev = p;
    }
    for (lanes) |l| for (1..l.len) |i| try std.testing.expect(nav.los(l[i - 1], l[i]));
    for (towers) |t| try std.testing.expect(nav.walkable(t.p));
    for (barracks) |p| try std.testing.expect(terrain.plateau(p.mul(1 / unit_per_m)) == 1);
    for (towers) |t| try std.testing.expectEqual(@as(u8, if (t.tier >= tier_guard) 1 else 0), terrain.plateau(t.p.mul(1 / unit_per_m)));
    // Both teams get the same ground.
    for (0..grid) |y| for (0..grid) |x| try std.testing.expectEqual(nav.blocked[y * grid + x], nav.blocked[(grid - 1 - y) * grid + (grid - 1 - x)]);
    // No sealed pockets: flood from the lane reaches (almost) every open cell.
    const seen = try std.testing.allocator.alloc(bool, n);
    defer std.testing.allocator.free(seen);
    @memset(seen, false);
    const stack = try std.testing.allocator.alloc(usize, n);
    defer std.testing.allocator.free(stack);
    var sp: usize = 1;
    stack[0] = cellOf(home);
    seen[stack[0]] = true;
    var reached: usize = 0;
    while (sp > 0) {
        sp -= 1;
        const c = stack[sp];
        reached += 1;
        for ([_]usize{ c - 1, c + 1, c - grid, c + grid }) |q| if (nav.blocked[q] == 0 and !seen[q]) {
            seen[q] = true;
            stack[sp] = q;
            sp += 1;
        };
    }
    var open: usize = 0;
    for (nav.blocked) |b| open += @intFromBool(b == 0);
    const frac = @as(f32, @floatFromInt(open)) / n;
    std.debug.print("terrain: open {d:.1}% of the square, {d} sealed cells\n", .{ frac * 100, open - reached });
    try std.testing.expect(open - reached < 40);
}

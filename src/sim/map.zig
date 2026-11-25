//! Map layout (square; bases at bottom-left and top-right, mirror-symmetric across the
//! top-left/bottom-right anti-diagonal) and the navigation grid.
const std = @import("std");
const math = @import("../math.zig");
const Vec2 = math.Vec2;

/// Simulation units per metre: the presentation layer divides world positions and sizes by this.
pub const unit_per_m: f32 = 100;
pub const width = 14000;
pub const height = 14000;
pub const wf: f32 = width;
pub const hf: f32 = height;

pub const lane_count = 3;
pub const lane_half_width: f32 = 420;

/// Waypoints from team 0's core to team 1's core.
/// lane 0 hugs the top-left edge, lane 1 is the main diagonal, lane 2 hugs the bottom-right edge.
pub const lanes = [lane_count][]const Vec2{
    &.{ v(2377, 2642), v(1849, 5283), v(2377, 7660), v(3962, 10038), v(6340, 11623), v(8717, 12151), v(11358, 11623) },
    &.{ v(2377, 2377), v(4491, 4491), v(7000, 7000), v(9509, 9509), v(11623, 11623) },
    &.{ v(2642, 2377), v(5283, 1849), v(7660, 2377), v(10038, 3962), v(11623, 6340), v(12151, 8717), v(11623, 11358) },
};

fn v(x: f32, y: f32) Vec2 {
    return .{ .x = x, .y = y };
}

/// Reflection across the anti-diagonal x + y = S: swaps the two bases, keeps each lane's own side.
pub fn mirror(p: Vec2) Vec2 {
    return .{ .x = wf - p.y, .y = hf - p.x };
}

pub fn forTeam(p: Vec2, team: u8) Vec2 {
    return if (team == 0) p else mirror(p);
}

/// k-th waypoint as seen by `team` walking toward the enemy.
pub fn waypoint(lane: usize, team: u8, k: usize) Vec2 {
    const l = lanes[lane];
    return if (team == 0) l[k] else l[l.len - 1 - k];
}

pub const fountain = v(792, 792);
pub const fountain_radius: f32 = 650;
pub const core = v(1849, 1849);

pub const TowerSpot = struct { p: Vec2, lane: u8, tier: u8 };
/// tier 0 = outer, 1 = inner, 2 = core guards (lane is meaningless for guards)
pub const towers = [_]TowerSpot{
    .{ .p = v(3170, 8321), .lane = 0, .tier = 0 },
    .{ .p = v(2113, 5943), .lane = 0, .tier = 1 },
    .{ .p = v(5811, 6340), .lane = 1, .tier = 0 },
    .{ .p = v(4755, 4094), .lane = 1, .tier = 1 },
    .{ .p = v(8321, 3170), .lane = 2, .tier = 0 },
    .{ .p = v(5943, 2113), .lane = 2, .tier = 1 },
    .{ .p = v(2642, 3302), .lane = 1, .tier = 2 },
    .{ .p = v(3302, 2642), .lane = 1, .tier = 2 },
};

pub const Rock = struct { p: Vec2, r: f32 };
/// Team 0 half only (x + y < S); mirrored at load. No rock sits on the axis.
pub const rocks = [_]Rock{
    .{ .p = v(3434, 6075), .r = 320 },
    .{ .p = v(3962, 6868), .r = 340 },
    .{ .p = v(4491, 7660), .r = 280 },
    .{ .p = v(5283, 7925), .r = 260 },
    .{ .p = v(6075, 3434), .r = 320 },
    .{ .p = v(6868, 3962), .r = 340 },
    .{ .p = v(7660, 4491), .r = 280 },
    .{ .p = v(7925, 5283), .r = 260 },
    .{ .p = v(1057, 10566), .r = 550 },
    .{ .p = v(1849, 11623), .r = 500 },
    .{ .p = v(10566, 1057), .r = 550 },
    .{ .p = v(11623, 1849), .r = 500 },
    .{ .p = v(264, 3962), .r = 400 },
    .{ .p = v(3962, 264), .r = 400 },
};


pub const unit_clearance: f32 = 45;
pub const tower_radius: f32 = 110;
pub const core_radius: f32 = 220;

pub const max_path = 24;

/// Navigation cell size in units; the grid is width/cell_size cells on a side.
pub const cell_size: f32 = 50;
const grid = width / 50;
const n = grid * grid;

pub const Nav = struct {
    blocked: [n]u8, // reference count so structures can be removed
    g: [n]f32,
    stamp: [n]u32,
    closed: [n]u32,
    parent: [n]u32,
    gen: u32,
    heap: [n * 8]Node,
    heap_len: usize,

    const Node = struct { f: f32, c: u32 };

    pub fn reset(nav: *Nav) void {
        nav.blocked = @splat(0);
        nav.stamp = @splat(0);
        nav.closed = @splat(0);
        nav.gen = 0;
        for (0..grid) |y| for (0..grid) |x| {
            if (x < 2 or y < 2 or x >= grid - 2 or y >= grid - 2) nav.blocked[y * grid + x] = 1;
        };
        for (rocks) |r| {
            nav.circle(r.p, r.r, true);
            nav.circle(mirror(r.p), r.r, true);
        }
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

    fn cellOf(p: Vec2) usize {
        const x: usize = @intFromFloat(std.math.clamp(@floor(p.x / cell_size), 0, grid - 1));
        const y: usize = @intFromFloat(std.math.clamp(@floor(p.y / cell_size), 0, grid - 1));
        return y * grid + x;
    }

    pub fn walkable(nav: *const Nav, p: Vec2) bool {
        if (p.x < 0 or p.y < 0 or p.x >= wf or p.y >= hf) return false;
        return nav.blocked[cellOf(p)] == 0;
    }

    fn center(c: usize) Vec2 {
        return v((@as(f32, @floatFromInt(c % grid)) + 0.5) * cell_size, (@as(f32, @floatFromInt(c / grid)) + 0.5) * cell_size);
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

    fn push(nav: *Nav, node: Node) void {
        if (nav.heap_len == nav.heap.len) return;
        var i = nav.heap_len;
        nav.heap_len += 1;
        while (i > 0) {
            const p = (i - 1) / 2;
            if (nav.heap[p].f <= node.f) break;
            nav.heap[i] = nav.heap[p];
            i = p;
        }
        nav.heap[i] = node;
    }

    fn pop(nav: *Nav) ?Node {
        if (nav.heap_len == 0) return null;
        const top = nav.heap[0];
        nav.heap_len -= 1;
        if (nav.heap_len == 0) return top;
        const last = nav.heap[nav.heap_len];
        var i: usize = 0;
        while (true) {
            var c = i * 2 + 1;
            if (c >= nav.heap_len) break;
            if (c + 1 < nav.heap_len and nav.heap[c + 1].f < nav.heap[c].f) c += 1;
            if (last.f <= nav.heap[c].f) break;
            nav.heap[i] = nav.heap[c];
            i = c;
        }
        nav.heap[i] = last;
        return top;
    }

    /// Cost is in cells (1 per step); the heuristic converts the distance to the goal into cells too.
    fn hCells(c: usize, goal: usize) f32 {
        return center(c).dist(center(goal)) / cell_size;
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
        nav.gen += 1;
        const gen = nav.gen;
        nav.heap_len = 0;
        nav.g[start] = 0;
        nav.stamp[start] = gen;
        nav.parent[start] = @intCast(start);
        nav.push(.{ .f = 0, .c = @intCast(start) });
        var best = start;
        var best_h: f32 = hCells(start, goal);
        while (nav.pop()) |nd| {
            const c: usize = nd.c;
            if (nav.closed[c] == gen) continue;
            nav.closed[c] = gen;
            const h0 = hCells(c, goal);
            if (h0 < best_h) {
                best_h = h0;
                best = c;
            }
            if (c == goal) break;
            const cx: i32 = @intCast(c % grid);
            const cy: i32 = @intCast(c / grid);
            var dy: i32 = -1;
            while (dy <= 1) : (dy += 1) {
                var dx: i32 = -1;
                while (dx <= 1) : (dx += 1) {
                    if (dx == 0 and dy == 0) continue;
                    const nx = cx + dx;
                    const ny = cy + dy;
                    if (nx < 0 or ny < 0 or nx >= grid or ny >= grid) continue;
                    const nc: usize = @intCast(ny * grid + nx);
                    if (nav.blocked[nc] != 0 or nav.closed[nc] == gen) continue;
                    // no corner cutting
                    if (dx != 0 and dy != 0) {
                        if (nav.blocked[@intCast(cy * grid + nx)] != 0) continue;
                        if (nav.blocked[@intCast(ny * grid + cx)] != 0) continue;
                    }
                    const step: f32 = if (dx != 0 and dy != 0) 1.41421 else 1;
                    const ng = nav.g[c] + step;
                    if (nav.stamp[nc] == gen and nav.g[nc] <= ng) continue;
                    nav.stamp[nc] = gen;
                    nav.g[nc] = ng;
                    nav.parent[nc] = @intCast(c);
                    nav.push(.{ .f = ng + hCells(nc, goal), .c = @intCast(nc) });
                }
            }
        }
        // Reconstruct, then string-pull from the start.
        var raw: [1024]Vec2 = undefined;
        var rl: usize = 0;
        var c = best;
        while (c != start and rl < raw.len) : (c = nav.parent[c]) {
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

test "paths exist between bases and around rocks" {
    const nav = try std.testing.allocator.create(Nav);
    defer std.testing.allocator.destroy(nav);
    nav.reset();
    var out: [max_path]Vec2 = undefined;
    const k = nav.findPath(v(2900, 2900), v(11100, 11100), &out);
    try std.testing.expect(k > 0);
    try std.testing.expect(out[k - 1].dist(v(11100, 11100)) < 0.1);
    var prev = v(2900, 2900);
    for (out[0..k]) |p| {
        try std.testing.expect(nav.los(prev, p));
        prev = p;
    }
    // Lanes are never obstructed by terrain.
    for (lanes) |l| for (1..l.len) |i| try std.testing.expect(nav.los(l[i - 1], l[i]));
    for (towers) |t| try std.testing.expect(nav.walkable(t.p));
}

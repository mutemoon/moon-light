//! Map layout (mirror-symmetric in x) and the navigation grid.
const std = @import("std");
const math = @import("../math.zig");
const Vec2 = math.Vec2;

pub const width = 140;
pub const height = 80;
pub const wf: f32 = width;
pub const hf: f32 = height;

pub const lane_count = 3;
pub const lane_half_width: f32 = 4.2;

/// Waypoints from team 0's core to team 1's core.
pub const lanes = [lane_count][]const Vec2{
    &.{ v(17, 43), v(20, 54), v(26, 63), v(36, 68), v(52, 70), v(70, 70.5), v(88, 70), v(104, 68), v(114, 63), v(120, 54), v(123, 43) },
    &.{ v(18, 40), v(36, 40), v(54, 40), v(70, 40), v(86, 40), v(104, 40), v(122, 40) },
    &.{ v(17, 37), v(20, 26), v(26, 17), v(36, 12), v(52, 10), v(70, 9.5), v(88, 10), v(104, 12), v(114, 17), v(120, 26), v(123, 37) },
};

fn v(x: f32, y: f32) Vec2 {
    return .{ .x = x, .y = y };
}

pub fn mirror(p: Vec2) Vec2 {
    return .{ .x = wf - p.x, .y = p.y };
}

pub fn forTeam(p: Vec2, team: u8) Vec2 {
    return if (team == 0) p else mirror(p);
}

/// k-th waypoint as seen by `team` walking toward the enemy.
pub fn waypoint(lane: usize, team: u8, k: usize) Vec2 {
    const l = lanes[lane];
    return if (team == 0) l[k] else l[l.len - 1 - k];
}

pub const fountain = v(5, 40);
pub const fountain_radius: f32 = 6.5;
pub const core = v(14, 40);

pub const TowerSpot = struct { p: Vec2, lane: u8, tier: u8 };
/// tier 0 = outer, 1 = inner, 2 = core guards (lane is meaningless for guards)
pub const towers = [_]TowerSpot{
    .{ .p = v(53, 66.5), .lane = 0, .tier = 0 },
    .{ .p = v(31, 63), .lane = 0, .tier = 1 },
    .{ .p = v(55, 43.6), .lane = 1, .tier = 0 },
    .{ .p = v(35, 36.4), .lane = 1, .tier = 1 },
    .{ .p = v(53, 13.5), .lane = 2, .tier = 0 },
    .{ .p = v(31, 17), .lane = 2, .tier = 1 },
    .{ .p = v(20, 45), .lane = 1, .tier = 2 },
    .{ .p = v(20, 35), .lane = 1, .tier = 2 },
};

pub const Rock = struct { p: Vec2, r: f32 };
/// Left half only; mirrored at load.
pub const rocks = [_]Rock{
    .{ .p = v(29, 50), .r = 3.2 },  .{ .p = v(33, 54), .r = 3.4 },  .{ .p = v(40, 49), .r = 2.8 },
    .{ .p = v(45, 51), .r = 3.6 },  .{ .p = v(42, 60), .r = 2.6 },  .{ .p = v(48, 60), .r = 3.4 },
    .{ .p = v(56, 53), .r = 3.4 },  .{ .p = v(60, 59), .r = 3.2 },  .{ .p = v(61, 48), .r = 2.4 },
    .{ .p = v(29, 30), .r = 3.2 },  .{ .p = v(33, 26), .r = 3.4 },  .{ .p = v(40, 31), .r = 2.8 },
    .{ .p = v(45, 29), .r = 3.6 },  .{ .p = v(42, 20), .r = 2.6 },  .{ .p = v(48, 20), .r = 3.4 },
    .{ .p = v(56, 27), .r = 3.4 },  .{ .p = v(60, 21), .r = 3.2 },  .{ .p = v(61, 32), .r = 2.4 },
    .{ .p = v(9, 60), .r = 6.0 },   .{ .p = v(8, 72), .r = 8.0 },   .{ .p = v(18, 74), .r = 7.0 },
    .{ .p = v(9, 20), .r = 6.0 },   .{ .p = v(8, 8), .r = 8.0 },    .{ .p = v(18, 6), .r = 7.0 },
    .{ .p = v(2, 52), .r = 4.0 },   .{ .p = v(2, 28), .r = 4.0 },
};

pub const unit_clearance: f32 = 0.45;
pub const tower_radius: f32 = 1.1;
pub const core_radius: f32 = 2.2;

pub const max_path = 24;

pub const Nav = struct {
    const n = width * height;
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
        for (0..height) |y| for (0..width) |x| {
            if (x < 2 or y < 2 or x >= width - 2 or y >= height - 2) nav.blocked[y * width + x] = 1;
        };
        for (rocks) |r| {
            nav.circle(r.p, r.r, true);
            nav.circle(mirror(r.p), r.r, true);
        }
    }

    pub fn circle(nav: *Nav, p: Vec2, r: f32, add: bool) void {
        const rr = r + unit_clearance;
        for (0..height) |y| for (0..width) |x| {
            const c = v(@as(f32, @floatFromInt(x)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5);
            if (c.dist(p) >= rr) continue;
            const b = &nav.blocked[y * width + x];
            if (add) b.* += 1 else b.* -|= 1;
        };
    }

    fn cellOf(p: Vec2) usize {
        const x: usize = @intFromFloat(std.math.clamp(p.x, 0, wf - 1));
        const y: usize = @intFromFloat(std.math.clamp(p.y, 0, hf - 1));
        return y * width + x;
    }

    pub fn walkable(nav: *const Nav, p: Vec2) bool {
        if (p.x < 0 or p.y < 0 or p.x >= wf or p.y >= hf) return false;
        return nav.blocked[cellOf(p)] == 0;
    }

    fn center(c: usize) Vec2 {
        return v(@as(f32, @floatFromInt(c % width)) + 0.5, @as(f32, @floatFromInt(c / width)) + 0.5);
    }

    /// Nearest walkable point (the input itself when already walkable).
    pub fn snap(nav: *const Nav, p: Vec2) Vec2 {
        if (nav.walkable(p)) return p;
        var best = p;
        var bd: f32 = std.math.floatMax(f32);
        for (0..n) |c| {
            if (nav.blocked[c] != 0) continue;
            const d = center(c).dist(p);
            if (d < bd) {
                bd = d;
                best = center(c);
            }
        }
        return best;
    }

    pub fn los(nav: *const Nav, a: Vec2, b: Vec2) bool {
        const d = a.dist(b);
        const steps: usize = @intFromFloat(d / 0.3 + 1);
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
        var best_h: f32 = center(start).dist(center(goal));
        while (nav.pop()) |nd| {
            const c: usize = nd.c;
            if (nav.closed[c] == gen) continue;
            nav.closed[c] = gen;
            const h0 = center(c).dist(center(goal));
            if (h0 < best_h) {
                best_h = h0;
                best = c;
            }
            if (c == goal) break;
            const cx: i32 = @intCast(c % width);
            const cy: i32 = @intCast(c / width);
            var dy: i32 = -1;
            while (dy <= 1) : (dy += 1) {
                var dx: i32 = -1;
                while (dx <= 1) : (dx += 1) {
                    if (dx == 0 and dy == 0) continue;
                    const nx = cx + dx;
                    const ny = cy + dy;
                    if (nx < 0 or ny < 0 or nx >= width or ny >= height) continue;
                    const nc: usize = @intCast(ny * width + nx);
                    if (nav.blocked[nc] != 0 or nav.closed[nc] == gen) continue;
                    // no corner cutting
                    if (dx != 0 and dy != 0) {
                        if (nav.blocked[@intCast(cy * width + nx)] != 0) continue;
                        if (nav.blocked[@intCast(ny * width + cx)] != 0) continue;
                    }
                    const step: f32 = if (dx != 0 and dy != 0) 1.41421 else 1;
                    const ng = nav.g[c] + step;
                    if (nav.stamp[nc] == gen and nav.g[nc] <= ng) continue;
                    nav.stamp[nc] = gen;
                    nav.g[nc] = ng;
                    nav.parent[nc] = @intCast(c);
                    nav.push(.{ .f = ng + center(nc).dist(center(goal)), .c = @intCast(nc) });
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
    const k = nav.findPath(v(22, 50), v(118, 30), &out);
    try std.testing.expect(k > 0);
    try std.testing.expect(out[k - 1].dist(v(118, 30)) < 0.1);
    var prev = v(22, 50);
    for (out[0..k]) |p| {
        try std.testing.expect(nav.los(prev, p));
        prev = p;
    }
    // Lanes are never obstructed by terrain.
    for (lanes) |l| for (1..l.len) |i| try std.testing.expect(nav.los(l[i - 1], l[i]));
    for (towers) |t| try std.testing.expect(nav.walkable(t.p));
}

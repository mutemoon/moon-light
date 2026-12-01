//! Lanes, structures and spots read from moon.map (via terrain.zig), and the navigation grid.
const std = @import("std");
const math = @import("../math.zig");
pub const terrain = @import("terrain.zig");
const Vec2 = math.Vec2;

/// Simulation units per metre: the presentation layer divides world positions and sizes by this.
pub const unit_per_m: f32 = 100;
pub const width = 14800;
pub const height = 14800;
pub const wf: f32 = width;
pub const hf: f32 = height;

pub const lane_count = 3;
pub const lane_half_width: f32 = 420;

/// Waypoints from team 0's core to team 1's core. lane 0 = top-left corner, 1 = diagonal, 2 = bottom-right corner.
pub const lanes = [lane_count][]const Vec2{ &top_lane, &mid_lane, &bot_lane };
const top_lane = [_]Vec2{
    v(1549, 1658), v(1171, 3580), v(1163, 4289), v(1516, 6700), v(986, 10445),
    v(1700, 12600), v(2600, 13200), v(4318, 13872), v(7934, 13408), v(10474, 13658), v(11257, 13664), v(13240, 13235),
};
const mid_lane = [_]Vec2{
    v(1549, 1658), v(3199, 3208), v(3656, 3697), v(5042, 4818), v(5842, 6397),
    v(7400, 7400), v(8963, 8508), v(9774, 10108), v(11124, 11208), v(11599, 11665), v(13240, 13235),
};
const bot_lane = [_]Vec2{
    v(1549, 1658), v(3460, 1242), v(4274, 1258), v(6913, 1489), v(10511, 1020),
    v(12600, 1700), v(13200, 2600), v(13874, 4508), v(13324, 8218), v(13624, 10558), v(13604, 11311), v(13240, 13235),
};

pub const Spot = struct { p: Vec2, kind: u8 };
/// Key map spots on team 0's half (used for camps, props, and scatter).
pub const spots = [_]Spot{
    .{ .p = v(3790, 7930), .kind = 'b' }, // Blue buff
    .{ .p = v(2203, 8500), .kind = 't' }, // Gromp -> turtle
    .{ .p = v(3750, 6491), .kind = 'w' }, // Wolves
    .{ .p = v(6999, 5360), .kind = 'h' }, // Raptors -> hen
    .{ .p = v(7658, 3913), .kind = 'r' }, // Red buff
    .{ .p = v(8424, 2691), .kind = 'g' }, // Krugs -> bug
};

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

pub const fountain = v(622, 622);
pub const fountain_radius: f32 = 650;
pub const core = v(1549, 1658);

pub const TowerSpot = struct { p: Vec2, lane: u8, tier: u8 };
/// Team 0's towers; team 1's are turned, which also swaps their side lanes (`laneFor`).
pub const tier_outer = 0;
pub const tier_inner = 1;
pub const tier_guard = 2;
pub const tier_high = 3;
/// Order they must fall in: outer, inner, high, guards, core.
pub const towers = [_]TowerSpot{
    .{ .p = v(986, 10445), .lane = 0, .tier = tier_outer },
    .{ .p = v(1516, 6700), .lane = 0, .tier = tier_inner },
    .{ .p = v(1163, 4289), .lane = 0, .tier = tier_high },
    .{ .p = v(5842, 6397), .lane = 1, .tier = tier_outer },
    .{ .p = v(5042, 4818), .lane = 1, .tier = tier_inner },
    .{ .p = v(3656, 3697), .lane = 1, .tier = tier_high },
    .{ .p = v(10511, 1020), .lane = 2, .tier = tier_outer },
    .{ .p = v(6913, 1489), .lane = 2, .tier = tier_inner },
    .{ .p = v(4274, 1258), .lane = 2, .tier = tier_high },
    .{ .p = v(2174, 1808), .lane = 1, .tier = tier_guard },
    .{ .p = v(1742, 2268), .lane = 1, .tier = tier_guard },
};
/// Team 0's barracks, by lane.
pub const barracks = [lane_count]Vec2{
    v(1171, 3580),
    v(3199, 3208),
    v(3460, 1242),
};
/// Team 0's jungle camps; team 1's are turned.
pub const camps = spots;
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
const words = (grid + 63) / 64;
const n = grid * grid;

const Node = struct { f: f32, c: u32 };
const heap_cap = n * 8;

/// Search memory, one per thread and shared by all its matches: a search leaves nothing behind that the next can see.
const Scratch = struct {
    const Cell = struct { g: f32 = 0, stamp: u32 = 0, closed: u32 = 0, parent: u32 = 0 };
    cell: [n]Cell = @splat(.{}),
    gen: u32 = 0,
    heap: [heap_cap + 1]Node = undefined,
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
        if (s.heap_len == heap_cap) return;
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
            // Branch-free pick of the smaller child (the slot past the end is padding, never chosen).
            c += @intFromBool(c + 1 < s.heap_len) & @intFromBool(s.heap[c + 1].f < s.heap[c].f);
            if (last.f <= s.heap[c].f) break;
            s.heap[i] = s.heap[c];
            i = c;
        }
        s.heap[i] = last;
        return top;
    }
};
threadlocal var scratch: Scratch = .{};
/// Opaque to the optimiser (an empty asm), so a search looks its thread's scratch up once instead of in every loop turn.
fn myScratch() *Scratch {
    return asm ("" : [ret] "=r" (-> *Scratch) : [in] "0" (&scratch));
}

/// Walking distances from a few landmarks over bare terrain, in eighths of a cell. Structures only lengthen a trip,
/// so the differences bound it from below and keep searches narrow. Read-only after `ensure`.
const marks = 8;
const Row = [marks]i16;
var rows: [n]Row = undefined;
var terrain_blocked: [n]u8 = undefined;
var ready = false;

/// Build the shared tables. Call once before any thread starts a match.
/// Static terrain only (no structures), plus everything past the map edge: what 隙 can cling to.
pub fn wall(p: Vec2) bool {
    if (p.x < 0 or p.y < 0 or p.x >= wf or p.y >= hf) return true;
    return terrain_blocked[cellOf(p)] != 0;
}

pub fn ensure() void {
    if (ready) return;
    terrain.ensure();
    for (&terrain_blocked, 0..) |*b, c| b.* = @intFromBool(terrain.wall(center(c).mul(1 / unit_per_m)) < 0);
    var bare: Nav = .{ .blocked = terrain_blocked };
    for (0..marks) |k| {
        // Corners and edge middles: every long trip points away from some of them.
        const at = ([marks][2]f32{ .{ 0.08, 0.08 }, .{ 0.92, 0.92 }, .{ 0.08, 0.92 }, .{ 0.92, 0.08 }, .{ 0.5, 0.08 }, .{ 0.5, 0.92 }, .{ 0.08, 0.5 }, .{ 0.92, 0.5 } })[k];
        const sc = myScratch();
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

/// Jump point search on the nav grid, diagonals only between two open sides (the `Steps` rule).
const Jumper = struct {
    nav: *const Nav,
    goal: usize,

    inline fn open(j: Jumper, x: i32, y: i32) bool {
        if (x < 0 or y < 0 or x >= grid or y >= grid) return false;
        return j.nav.blocked[@intCast(y * grid + x)] == 0;
    }

    /// Directions worth trying from cell `c` reached from `parent` (all eight at the start).
    fn neighbours(j: Jumper, c: usize, parent: u32, out: *[8][2]i32) usize {
        const x: i32 = @intCast(c % grid);
        const y: i32 = @intCast(c / grid);
        var k: usize = 0;
        if (parent == c) {
            var it: Steps = .{ .c = c };
            while (it.next(j.nav)) |s| {
                out[k] = .{ @as(i32, @intCast(s.c % grid)) - x, @as(i32, @intCast(s.c / grid)) - y };
                k += 1;
            }
            return k;
        }
        const px: i32 = @intCast(parent % grid);
        const py: i32 = @intCast(parent / grid);
        const dx = std.math.sign(x - px);
        const dy = std.math.sign(y - py);
        if (dx != 0 and dy != 0) {
            const vert = j.open(x, y + dy);
            const horz = j.open(x + dx, y);
            if (vert) {
                out[k] = .{ 0, dy };
                k += 1;
            }
            if (horz) {
                out[k] = .{ dx, 0 };
                k += 1;
            }
            if (vert and horz) {
                out[k] = .{ dx, dy };
                k += 1;
            }
        } else if (dx != 0) {
            const ahead = j.open(x + dx, y);
            const up = j.open(x, y + 1);
            const down = j.open(x, y - 1);
            if (ahead) {
                out[k] = .{ dx, 0 };
                k += 1;
                if (up) {
                    out[k] = .{ dx, 1 };
                    k += 1;
                }
                if (down) {
                    out[k] = .{ dx, -1 };
                    k += 1;
                }
            }
            if (up) {
                out[k] = .{ 0, 1 };
                k += 1;
            }
            if (down) {
                out[k] = .{ 0, -1 };
                k += 1;
            }
        } else {
            const ahead = j.open(x, y + dy);
            const right = j.open(x + 1, y);
            const left = j.open(x - 1, y);
            if (ahead) {
                out[k] = .{ 0, dy };
                k += 1;
                if (right) {
                    out[k] = .{ 1, dy };
                    k += 1;
                }
                if (left) {
                    out[k] = .{ -1, dy };
                    k += 1;
                }
            }
            if (right) {
                out[k] = .{ 1, 0 };
                k += 1;
            }
            if (left) {
                out[k] = .{ -1, 0 };
                k += 1;
            }
        }
        return k;
    }

    /// Walks a straight line from (x, y) until the goal, a forced turn (a jump point) or a wall: `straightSlow`
    /// a word (64 cells) at a time on the open-cell bitsets.
    fn straight(j: Jumper, x0: i32, y0: i32, dx: i32, dy: i32) ?usize {
        if (x0 < 0 or y0 < 0 or x0 >= grid or y0 >= grid) return null;
        const zero: [words]u64 = @splat(0);
        const along_x = dx != 0;
        const line: usize = @intCast(if (along_x) y0 else x0);
        const pos: usize = @intCast(if (along_x) x0 else y0);
        const d = if (along_x) dx else dy;
        const set = if (along_x) &j.nav.orow else &j.nav.ocol;
        const o = &set[line];
        const u = if (line > 0) &set[line - 1] else &zero;
        const w = if (line + 1 < grid) &set[line + 1] else &zero;
        const gl = if (along_x) j.goal / grid else j.goal % grid;
        const gp = if (along_x) j.goal % grid else j.goal / grid;
        const at = struct {
            fn cell(ax: bool, ln: usize, i: usize) usize {
                return if (ax) ln * grid + i else i * grid + ln;
            }
        }.cell;
        if (d > 0) {
            var wi = pos >> 6;
            var mask = ~@as(u64, 0) << @intCast(pos & 63);
            while (wi < words) : (wi += 1) {
                const up = (u[wi] << 1) | (if (wi > 0) u[wi - 1] >> 63 else 0); // bit i: cell i - 1
                const dn = (w[wi] << 1) | (if (wi > 0) w[wi - 1] >> 63 else 0);
                var ev = ~o[wi] | (u[wi] & ~up) | (w[wi] & ~dn);
                if (gl == line and gp >> 6 == wi) ev |= @as(u64, 1) << @intCast(gp & 63);
                ev &= mask;
                mask = ~@as(u64, 0);
                if (ev != 0) {
                    const i = wi * 64 + @ctz(ev);
                    if (i >= grid or (o[wi] >> @intCast(i & 63)) & 1 == 0) return null;
                    return at(along_x, line, i);
                }
            }
            return null;
        }
        var wi: usize = pos >> 6;
        var mask = ~@as(u64, 0) >> @intCast(63 - (pos & 63));
        while (true) {
            const up = (u[wi] >> 1) | (if (wi + 1 < words) u[wi + 1] << 63 else 0); // bit i: cell i + 1
            const dn = (w[wi] >> 1) | (if (wi + 1 < words) w[wi + 1] << 63 else 0);
            var ev = ~o[wi] | (u[wi] & ~up) | (w[wi] & ~dn);
            if (gl == line and gp >> 6 == wi) ev |= @as(u64, 1) << @intCast(gp & 63);
            ev &= mask;
            mask = ~@as(u64, 0);
            if (ev != 0) {
                const i = wi * 64 + 63 - @clz(ev);
                if ((o[wi] >> @intCast(i & 63)) & 1 == 0) return null;
                return at(along_x, line, i);
            }
            if (wi == 0) return null;
            wi -= 1;
        }
    }

    /// The plain cell-by-cell walk `straight` must match (kept for the test).
    fn straightSlow(j: Jumper, x0: i32, y0: i32, dx: i32, dy: i32) ?usize {
        var x = x0;
        var y = y0;
        while (true) {
            if (!j.open(x, y)) return null;
            const c: usize = @intCast(y * grid + x);
            if (c == j.goal) return c;
            if (dx != 0) {
                if ((j.open(x, y - 1) and !j.open(x - dx, y - 1)) or (j.open(x, y + 1) and !j.open(x - dx, y + 1))) return c;
            } else {
                if ((j.open(x - 1, y) and !j.open(x - 1, y - dy)) or (j.open(x + 1, y) and !j.open(x + 1, y - dy))) return c;
            }
            x += dx;
            y += dy;
        }
    }

    /// The next jump point from (x, y) moving along (dx, dy), or null.
    fn jump(j: Jumper, x0: i32, y0: i32, dx: i32, dy: i32) ?usize {
        if (dx == 0 or dy == 0) return j.straight(x0, y0, dx, dy);
        var x = x0;
        var y = y0;
        while (true) {
            if (!j.open(x, y)) return null;
            const c: usize = @intCast(y * grid + x);
            if (c == j.goal) return c;
            if (j.straight(x + dx, y, dx, 0) != null or j.straight(x, y + dy, 0, dy) != null) return c;
            if (!(j.open(x + dx, y) and j.open(x, y + dy))) return null;
            x += dx;
            y += dy;
        }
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

    /// Recent `snap` answers for unwalkable points (orders aim at buildings every tick). Cleared whenever `blocked` changes.
    snaps: [snap_slots]SnapMemo = @splat(.{}),
    /// `blocked` as open-cell bitsets by row and by column, for jump point search to scan whole runs at once.
    orow: [grid][words]u64 = undefined,
    ocol: [grid][words]u64 = undefined,

    const snap_slots = 64;
    const SnapMemo = struct { key: u64 = 0, used: bool = false, at: Vec2 = .{ .x = 0, .y = 0 } };

    pub fn reset(nav: *Nav) void {
        ensure();
        nav.* = .{ .blocked = terrain_blocked };
        nav.refreshBits(0, 0, grid - 1, grid - 1);
    }

    /// Rebuilds the bitsets of rows y0..y1 and columns x0..x1 from `blocked`.
    fn refreshBits(nav: *Nav, x0: usize, y0: usize, x1: usize, y1: usize) void {
        for (y0..y1 + 1) |y| {
            nav.orow[y] = @splat(0);
            for (0..grid) |x| if (nav.blocked[y * grid + x] == 0) {
                nav.orow[y][x >> 6] |= @as(u64, 1) << @intCast(x & 63);
            };
        }
        for (x0..x1 + 1) |x| {
            nav.ocol[x] = @splat(0);
            for (0..grid) |y| if (nav.blocked[y * grid + x] == 0) {
                nav.ocol[x][y >> 6] |= @as(u64, 1) << @intCast(y & 63);
            };
        }
    }

    /// Adds or removes the cells whose centres lie within `r + unit_clearance` of `p`.
    pub fn circle(nav: *Nav, p: Vec2, r: f32, add: bool) void {
        const rr = r + unit_clearance;
        const x0: usize = @intFromFloat(std.math.clamp(@floor((p.x - rr) / cell_size), 0, grid - 1));
        const x1: usize = @intFromFloat(std.math.clamp(@floor((p.x + rr) / cell_size), 0, grid - 1));
        const y0: usize = @intFromFloat(std.math.clamp(@floor((p.y - rr) / cell_size), 0, grid - 1));
        const y1: usize = @intFromFloat(std.math.clamp(@floor((p.y + rr) / cell_size), 0, grid - 1));
        nav.snaps = @splat(.{});
        for (y0..y1 + 1) |y| for (x0..x1 + 1) |x| {
            if (center(y * grid + x).dist(p) >= rr) continue;
            const b = &nav.blocked[y * grid + x];
            if (add) b.* += 1 else b.* -|= 1;
        };
        nav.refreshBits(x0, y0, x1, y1);
    }

    /// Whether nav cell (x, y) is open; off the map is not.
    pub fn openCell(nav: *const Nav, x: i32, y: i32) bool {
        if (x < 0 or y < 0 or x >= grid or y >= grid) return false;
        return nav.blocked[@intCast(y * grid + x)] == 0;
    }

    pub fn walkable(nav: *const Nav, p: Vec2) bool {
        if (p.x < 0 or p.y < 0 or p.x >= wf or p.y >= hf) return false;
        return nav.blocked[cellOf(p)] == 0;
    }

    /// Nearest walkable point (the input itself when already walkable). Searches outward ring by ring.
    pub fn snap(nav: *Nav, p: Vec2) Vec2 {
        if (nav.walkable(p)) return p;
        const key = @as(u64, @as(u32, @bitCast(p.x))) << 32 | @as(u32, @bitCast(p.y));
        const slot = &nav.snaps[@as(usize, @truncate((key *% 0x9e3779b97f4a7c15) >> 58))];
        if (slot.used and slot.key == key) return slot.at;
        const at = nav.ring(p);
        slot.* = .{ .key = key, .used = true, .at = at };
        return at;
    }

    fn ring(nav: *const Nav, p: Vec2) Vec2 {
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

    /// Samples the segment every 0.3 cells. Eight samples at a time; each lane computes exactly what one scalar step would.
    pub fn los(nav: *const Nav, a: Vec2, b: Vec2) bool {
        return nav.losStride(a, b, 1);
    }

    /// `los`, visiting the samples with stride `stride` first and the rest after: the answer is the same, but a wall
    /// across a long segment is found sooner (string pulling mostly asks about segments that are blocked).
    noinline fn losStride(nav: *const Nav, a: Vec2, b: Vec2, comptime stride: usize) bool {
        const d = a.dist(b);
        const steps: usize = @intFromFloat(d / (cell_size * 0.3) + 1);
        const V = @Vector(8, f32);
        const U = @Vector(8, u32);
        const steps_f: V = @splat(@floatFromInt(steps));
        const ax: V = @splat(a.x);
        const ay: V = @splat(a.y);
        const ex: V = @splat(b.x - a.x);
        const ey: V = @splat(b.y - a.y);
        const zero: V = @splat(0);
        const cs: V = @splat(cell_size);
        const top: V = @splat(grid - 1);
        inline for (0..stride) |phase| {
            var base: usize = phase;
            while (base <= steps) : (base += 8 * stride) {
                const idx = @as(U, @splat(@intCast(base))) + std.simd.iota(u32, 8) * @as(U, @splat(stride));
                const t = @as(V, @floatFromInt(idx)) / steps_f;
                const x = ax + ex * t;
                const y = ay + ey * t;
                const off = (x < zero) | (y < zero) | (x >= @as(V, @splat(wf))) | (y >= @as(V, @splat(hf)));
                const gx: U = @intFromFloat(@max(zero, @min(@floor(x / cs), top)));
                const gy: U = @intFromFloat(@max(zero, @min(@floor(y / cs), top)));
                const cell = gy * @as(U, @splat(grid)) + gx;
                inline for (0..8) |k| {
                    if (idx[k] <= steps and (off[k] or nav.blocked[cell[k]] != 0)) return false;
                }
            }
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

    /// `hCells` with the goal's half worked out once per search.
    const Goal = struct {
        x: f32,
        y: f32,
        row: @Vector(marks, i16),
        fn of(goal: usize) Goal {
            return .{ .x = @floatFromInt(goal % grid), .y = @floatFromInt(goal / grid), .row = rows[goal] };
        }
        inline fn h(gl: Goal, cx: usize, cy: usize, c: usize) f32 {
            const dx = @abs(@as(f32, @floatFromInt(cx)) - gl.x);
            const dy = @abs(@as(f32, @floatFromInt(cy)) - gl.y);
            const far: f32 = @floatFromInt(@reduce(.Max, @abs(@as(@Vector(marks, i16), rows[c]) - gl.row)));
            return @max(@max(dx, dy) + 0.41421 * @min(dx, dy), (far - 1) / 8);
        }
    };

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
        const sc = myScratch();
        const gen = sc.begin();
        sc.cell[start] = .{ .stamp = gen, .parent = @intCast(start) };
        sc.push(.{ .f = 0, .c = @intCast(start) });
        var best = start;
        var best_h: f32 = hCells(start, goal);
        const goal_at: Goal = .of(goal);
        const jumper: Jumper = .{ .nav = nav, .goal = goal };
        // Jump point search: only cells where the way forks are queued; straight runs are skipped over.
        while (sc.pop()) |nd| {
            nav.budget -= 1;
            const c: usize = nd.c;
            const here = &sc.cell[c];
            if (here.closed == gen) continue;
            here.closed = gen;
            const cx: i32 = @intCast(c % grid);
            const cy: i32 = @intCast(c / grid);
            const h0 = goal_at.h(@intCast(cx), @intCast(cy), c);
            if (h0 < best_h) {
                best_h = h0;
                best = c;
            }
            if (c == goal) break;
            var dirs: [8][2]i32 = undefined;
            const nd_n = jumper.neighbours(c, here.parent, &dirs);
            for (dirs[0..nd_n]) |d| {
                const jp = jumper.jump(cx + d[0], cy + d[1], d[0], d[1]) orelse continue;
                const jx: i32 = @intCast(jp % grid);
                const jy: i32 = @intCast(jp / grid);
                const ax: f32 = @floatFromInt(@abs(jx - cx));
                const ay: f32 = @floatFromInt(@abs(jy - cy));
                const ng = here.g + @max(ax, ay) + 0.41421 * @min(ax, ay);
                const next = &sc.cell[jp];
                if (next.closed == gen or (next.stamp == gen and next.g <= ng)) continue;
                next.stamp = gen;
                next.g = ng;
                next.parent = @intCast(c);
                sc.push(.{ .f = ng + goal_at.h(@intCast(jx), @intCast(jy), jp), .c = @intCast(jp) });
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
            while (j > i and !nav.losStride(cur, raw[j], 4)) j -= 1;
            out[count] = raw[j];
            cur = raw[j];
            count += 1;
            i = j + 1;
        }
        return count;
    }
};

test "jump search: the bitset straight scan matches the cell-by-cell walk" {
    const nav = try std.testing.allocator.create(Nav);
    defer std.testing.allocator.destroy(nav);
    nav.reset();
    nav.circle(v(5000, 5000), 300, true); // a structure added and one taken away, so the bitsets follow `blocked`
    nav.circle(towers[0].p, tower_radius, false);
    for ([_]usize{ 0, 4321, 77777, n - 1 }) |goal| {
        const j: Jumper = .{ .nav = nav, .goal = goal };
        var c: usize = 0;
        while (c < n) : (c += 7) {
            const x: i32 = @intCast(c % grid);
            const y: i32 = @intCast(c / grid);
            for ([_][2]i32{ .{ 1, 0 }, .{ -1, 0 }, .{ 0, 1 }, .{ 0, -1 } }) |d| {
                try std.testing.expectEqual(j.straightSlow(x, y, d[0], d[1]), j.straight(x, y, d[0], d[1]));
            }
        }
    }
}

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
        const cx = c % grid;
        const cy = c / grid;
        const nbs = [_]?usize{ if (cx > 0) c - 1 else null, if (cx + 1 < grid) c + 1 else null, if (cy > 0) c - grid else null, if (cy + 1 < grid) c + grid else null };
        for (nbs) |mq| if (mq) |q| if (nav.blocked[q] == 0 and !seen[q]) {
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

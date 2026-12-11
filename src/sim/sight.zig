const std = @import("std");
const math = @import("math");
const map = @import("map.zig");
const comp = @import("components.zig");
const data = @import("data.zig");
const Game = @import("game.zig").Game;
const types = @import("types.zig");
const jungle = @import("jungle.zig");
const wards = @import("wards.zig");
const Vec2 = math.Vec2;
const dt = types.dt;

pub const n = @as(usize, @intFromFloat(map.width / map.unit_per_m));
pub const Grid = [n * n]u8;

pub fn reachOf(k: data.UnitKind) f32 {
    return switch (k) {
        .hero => 1400,
        .tower, .core, .barracks => 900,
        .melee, .ranged, .siege => 800,
        .summon => 600,
        else => 0,
    };
}
fn cell(v: f32) usize {
    return @intFromFloat(std.math.clamp(@floor(v / map.unit_per_m), 0, @as(f32, n - 1)));
}
pub const Eyes = struct {
    const cap = comp.Unit.max_count + 40;
    n: usize = 0,
    x: [cap]f32 = undefined,
    y: [cap]f32 = undefined,
    lim: [cap]f32 = undefined,
    range: [cap]f32 = undefined,
};
pub fn record(g: *Game) void {
    for (&g.eyes) |*e| e.n = 0;
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        var reach = reachOf(u.kind);
        if (!u.alive or u.team >= 2 or reach == 0) continue;
        if (g.w.get(r.e, .buffs)) |bf| if (bf.has(.nearsight)) {
            reach = @min(reach, 450.0);
        };
        const e = &g.eyes[u.team];
        const p = r.get(.pos).p;
        e.x[e.n] = p.x;
        e.y[e.n] = p.y;
        e.lim[e.n] = sqLimit(reach);
        e.range[e.n] = reach;
        e.n += 1;
    }
    for (g.wards.list) |w| {
        if (!w.active or w.team >= 2) continue;
        const e = &g.eyes[w.team];
        if (e.n + 8 >= Eyes.cap) continue;
        e.x[e.n] = w.p.x;
        e.y[e.n] = w.p.y;
        e.lim[e.n] = sqLimit(wards.sight_radius);
        e.range[e.n] = wards.sight_radius;
        e.n += 1;
    }
    for (&g.eyes) |*e| for (e.n..e.n + 8) |i| {
        e.x[i] = std.math.inf(f32);
        e.y[i] = 0;
        e.lim[i] = 0;
    };
    g.sight_painted = false;
}
pub fn paint(g: *Game) void {
    g.sight_painted = true;
    for (&g.sight_cells) |*s| @memset(s, 0);
    for (&g.eyes, 0..) |*e, team| for (0..e.n) |i| {
        const p = Vec2.init(e.x[i], e.y[i]);
        const range = e.range[i];
        const lim = e.lim[i];
        const x0 = cell(p.x - range);
        const x1 = cell(p.x + range);
        const mid = cell(p.x);
        const grid = &g.sight_cells[team];
        const y0 = cell(p.y - range);
        const y1 = cell(p.y + range);
        const V = @Vector(8, f32);
        const lane_i: V = std.simd.iota(f32, 8);
        const x0f: V = @splat(@floatFromInt(x0));
        const x1f: V = @splat(@floatFromInt(x1));
        const midf: V = @splat(@floatFromInt(mid));
        const px: V = @splat(p.x);
        const m: V = @splat(map.unit_per_m);
        const one: V = @splat(1);
        const half_cell: V = @splat(0.5);
        var base = y0;
        while (base <= y1) : (base += 8) {
            const cy = (@as(V, @splat(@floatFromInt(base))) + lane_i + half_cell) * m;
            const dy = cy - @as(V, @splat(p.y));
            const dy2 = dy * dy;
            const half = @sqrt(@max(@as(V, @splat(0)), @as(V, @splat(range * range)) - dy2));
            const lo_f = @max(x0f, @min(@ceil((px - half) / m - half_cell), midf));
            const hi_f = @max(midf, @min(@floor((px + half) / m - half_cell), x1f));
            const lim_v: V = @splat(lim);
            const in_mid = square((midf + half_cell) * m - px) + dy2 <= lim_v;
            const in_lo = square((lo_f + half_cell) * m - px) + dy2 <= lim_v;
            const in_lo1 = square((lo_f - one + half_cell) * m - px) + dy2 <= lim_v;
            const in_hi = square((hi_f + half_cell) * m - px) + dy2 <= lim_v;
            const in_hi1 = square((hi_f + one + half_cell) * m - px) + dy2 <= lim_v;
            inline for (0..8) |k| {
                const y = base + k;
                if (y <= y1 and in_mid[k]) {
                    var lo: usize = @intFromFloat(lo_f[k]);
                    var hi: usize = @intFromFloat(hi_f[k]);
                    if (!(in_lo[k] and (lo == x0 or !in_lo1[k]))) {
                        if (in_lo[k]) {
                            while (lo > x0 and lit(lo - 1, cy[k], p, lim)) lo -= 1;
                        } else while (!lit(lo, cy[k], p, lim)) lo += 1;
                    }
                    if (!(in_hi[k] and (hi == x1 or !in_hi1[k]))) {
                        if (in_hi[k]) {
                            while (hi < x1 and lit(hi + 1, cy[k], p, lim)) hi += 1;
                        } else while (!lit(hi, cy[k], p, lim)) hi -= 1;
                    }
                    fill(grid[y * n + lo .. y * n + hi + 1]);
                }
            }
        }
    };
}
inline fn square(v: @Vector(8, f32)) @Vector(8, f32) {
    return v * v;
}
inline fn lit(x: usize, cy: f32, p: Vec2, lim: f32) bool {
    const d = Vec2.init((@as(f32, @floatFromInt(x)) + 0.5) * map.unit_per_m, cy).sub(p);
    return d.dot(d) <= lim;
}
fn sqLimit(range: f32) f32 {
    return switch (@as(u32, @intFromFloat(range))) {
        inline 1400, 900, 800 => |r| comptime rootLimit(r),
        else => rootLimit(range),
    };
}
fn rootLimit(r: f32) f32 {
    @setEvalBranchQuota(10000);
    var x = r * r;
    while (@sqrt(x) > r) x = std.math.nextAfter(f32, x, 0);
    while (@sqrt(std.math.nextAfter(f32, x, std.math.inf(f32))) <= r) x = std.math.nextAfter(f32, x, std.math.inf(f32));
    return x;
}
inline fn fill(s: []u8) void {
    if (s.len < 8) return @memset(s, 255);
    var i: usize = 0;
    while (i + 8 <= s.len) : (i += 8) @as(*align(1) u64, @ptrCast(s.ptr + i)).* = ~@as(u64, 0);
    @as(*align(1) u64, @ptrCast(s.ptr + s.len - 8)).* = ~@as(u64, 0);
}
pub fn inSight(g: *const Game, team: u8, p: Vec2) bool {
    if (team >= 2 or !g.fog) return true;
    const V = @Vector(8, f32);
    const cx: V = @splat((@as(f32, @floatFromInt(cell(p.x))) + 0.5) * map.unit_per_m);
    const cy: V = @splat((@as(f32, @floatFromInt(cell(p.y))) + 0.5) * map.unit_per_m);
    const e = &g.eyes[team];
    var i: usize = 0;
    while (i < e.n) : (i += 8) {
        const dx = cx - @as(V, e.x[i..][0..8].*);
        const dy = cy - @as(V, e.y[i..][0..8].*);
        if (@reduce(.Or, dx * dx + dy * dy <= @as(V, e.lim[i..][0..8].*))) return true;
    }
    return false;
}

pub const ledge_sight: f32 = 350;

pub fn coverSystem(g: *Game) void {
    var climbed: [2]bool = @splat(false);
    var cq = g.w.query(&.{ .unit, .pos, .mover });
    while (cq.next()) |r| {
        const on = map.terrain.plateau(r.get(.pos).p.mul(1 / map.unit_per_m));
        const u = r.get(.unit);
        if (u.team == jungle.neutral) continue;
        u.sheltered = u.alive and on == u.team + 1;
        if (u.alive and on != 0 and on != u.team + 1) climbed[on - 1] = true;
    }
    const cap = comp.Mover.max_count + 8;
    var wx: [cap]f32 = undefined;
    var wy: [cap]f32 = undefined;
    var wt: [cap]u8 = undefined;
    var wn: usize = 0;
    var lq = g.w.query(&.{ .unit, .pos, .mover });
    while (lq.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive) continue;
        wx[wn] = r.get(.pos).p.x;
        wy[wn] = r.get(.pos).p.y;
        wt[wn] = u.team;
        wn += 1;
    }
    for (wn..wn + 8) |i| {
        wx[i] = std.math.inf(f32);
        wy[i] = 0;
        wt[i] = 255;
    }
    var sq = g.w.query(&.{ .unit, .pos, .mover });
    while (sq.next()) |r| {
        const u = r.get(.unit);
        if (!u.sheltered) continue;
        u.sheltered = !climbed[u.team] and !enemyNear(wx[0 .. wn + 8], wy[0 .. wn + 8], wt[0 .. wn + 8], r.get(.pos).p, u.team, ledge_sight);
    }
    var q = g.w.query(&.{ .unit, .pos, .mover });
    while (q.next()) |r| {
        const u = r.get(.unit);
        u.brush = map.terrain.brushAt(r.get(.pos).p.mul(1 / map.unit_per_m));
        u.reveal = @max(0, u.reveal - dt);
    }
}

fn enemyNear(xs: []const f32, ys: []const f32, ts: []const u8, p: Vec2, team: u8, range: f32) bool {
    const V = @Vector(8, f32);
    var i: usize = 0;
    while (i + 8 <= xs.len) : (i += 8) {
        const dx = @as(V, xs[i..][0..8].*) - @as(V, @splat(p.x));
        const dy = @as(V, ys[i..][0..8].*) - @as(V, @splat(p.y));
        const foe = @as(@Vector(8, u8), ts[i..][0..8].*) != @as(@Vector(8, u8), @splat(team));
        if (@reduce(.Or, foe & (@sqrt(dx * dx + dy * dy) < @as(V, @splat(range))))) return true;
    }
    return false;
}

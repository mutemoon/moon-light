//! The one source of terrain: src/sim/moon.map (a 70x70 grid) -> smooth fields on a 0.25 m lattice. Metres.
//! Navigation, ground, wall meshes, vegetation and the minimap all sample these fields; nothing is placed by hand.
const std = @import("std");
const Vec2 = @import("../math.zig").Vec2;

pub const size: f32 = 140;
pub const n = 70;
pub const cell_m: f32 = size / @as(f32, n);
const text = @embedFile("moon.map");
/// FNV64 of the map: peers and replays on another map must not match.
pub const fingerprint: u64 = blk: {
    @setEvalBranchQuota(200000);
    var h: u64 = 0xcbf29ce484222325;
    for (text) |c| h = (h ^ c) *% 0x100000001b3;
    break :blk h;
};

pub const Layer = enum { terrain, height, props };
pub const water_level: f32 = -0.32;
const bed: f32 = -0.85;

/// Character at cell (x, y); y grows upward. The far half is the near half turned 180 degrees.
pub fn at(comptime layer: Layer, x0: usize, y0: usize) u8 {
    var x = x0;
    var y = y0;
    if (x + y > n - 1 or (x + y == n - 1 and x >= n / 2)) {
        x = n - 1 - x;
        y = n - 1 - y;
    }
    return raw(layer, x, y);
}
fn raw(comptime layer: Layer, x: usize, y: usize) u8 {
    return text[starts[@backingInt(layer)] + (n - 1 - y) * (n + 1) + x];
}
const starts = blk: {
    @setEvalBranchQuota(2000000);
    var out: [3]usize = undefined;
    for (&out, [_][]const u8{ "[terrain]\n", "[height]\n", "[props]\n" }) |*o, tag| o.* = std.mem.indexOf(u8, text, tag).? + tag.len;
    const final = out;
    break :blk final;
};

pub const seed: f32 = blk: {
    @setEvalBranchQuota(20000);
    const i = std.mem.indexOf(u8, text, "\nseed ").? + 6;
    const e = std.mem.indexOfScalarPos(u8, text, i, '\n').?;
    break :blk std.fmt.parseFloat(f32, text[i..e]) catch unreachable;
};

/// `k`-th `lane` line: points in cells, from team 0's core to the river axis.
pub fn lane(comptime k: usize) []const [2]f32 {
    @setEvalBranchQuota(100000);
    comptime var i: usize = 0;
    comptime for (0..k + 1) |_| {
        i = std.mem.indexOfPos(u8, text, i, "\nlane ").? + 6;
    };
    const line = comptime text[i..std.mem.indexOfScalarPos(u8, text, i, '\n').?];
    const pts = comptime blk: {
        var out: [std.mem.count(u8, line, ",")][2]f32 = undefined;
        var it = std.mem.tokenizeScalar(u8, line, ' ');
        for (&out) |*o| {
            const tok = it.next().?;
            const c = std.mem.indexOfScalar(u8, tok, ',').?;
            o.* = .{ std.fmt.parseFloat(f32, tok[0..c]) catch unreachable, std.fmt.parseFloat(f32, tok[c + 1 ..]) catch unreachable };
        }
        const final = out;
        break :blk final;
    };
    return &pts;
}

// ------------------------------------------------------------------ fields
const res = 560;
const pitch: f32 = size / @as(f32, res);
const total = res * res;
pub const Field = [total]f32;

var f_wall: Field = undefined; // metres to wall, negative inside
var f_water: Field = undefined;
var f_brush: Field = undefined;
var f_ground: Field = undefined; // elevation of the floor
var f_rise: Field = undefined; // wall top above the floor
var f_built: Field = undefined; // 0 wild rock, 1 kiln masonry
var f_lane: Field = undefined;
var f_pave: Field = undefined;
var f_ash: Field = undefined;
var brush_id: [total]u8 = undefined;
var tmp: Field = undefined;
var ready = false;

fn hash(x: f32, y: f32) f32 {
    const s = @sin(x * 127.1 + y * 311.7 + seed * 17.3) * 43758.547;
    return s - @floor(s);
}
/// Value noise in -0.5..0.5.
pub fn noise(x: f32, y: f32) f32 {
    const ix = @floor(x);
    const iy = @floor(y);
    var fx = x - ix;
    var fy = y - iy;
    fx = fx * fx * (3 - 2 * fx);
    fy = fy * fy * (3 - 2 * fy);
    const a = hash(ix, iy) + (hash(ix + 1, iy) - hash(ix, iy)) * fx;
    const b = hash(ix, iy + 1) + (hash(ix + 1, iy + 1) - hash(ix, iy + 1)) * fx;
    return a + (b - a) * fy - 0.5;
}
pub fn smooth(a: f32, b: f32, x: f32) f32 {
    const t = std.math.clamp((x - a) / (b - a), 0, 1);
    return t * t * (3 - 2 * t);
}
fn fbm(x: f32, y: f32) f32 {
    return noise(x * 0.16, y * 0.16) * 1.5 + noise(x * 0.43 + 5, y * 0.43) * 0.8 + noise(x * 1.1, y * 1.1 + 8) * 0.28;
}
/// Edge wobble. Odd under the half turn, so both teams get the same shapes.
fn warp(x: f32, y: f32) [2]f32 {
    const rx = size - x;
    const ry = size - y;
    return .{ (fbm(x + 11, y) - fbm(rx + 11, ry)) * 0.75, (fbm(x, y + 47) - fbm(rx, ry + 47)) * 0.75 };
}

fn center(i: usize) f32 {
    return (@as(f32, @floatFromInt(i)) + 0.5) * pitch;
}

/// Bilinear sample of a per-cell value, cell centres at half integers.
fn cellSample(v: *const [n * n]f32, x: f32, y: f32) f32 {
    const cx = std.math.clamp(x / cell_m - 0.5, 0, n - 1.001);
    const cy = std.math.clamp(y / cell_m - 0.5, 0, n - 1.001);
    const i: usize = @intFromFloat(cx);
    const j: usize = @intFromFloat(cy);
    const fx = cx - @floor(cx);
    const fy = cy - @floor(cy);
    const g = v[j * n + i ..];
    const a = g[0] + (g[1] - g[0]) * fx;
    const b = g[n] + (g[n + 1] - g[n]) * fx;
    return a + (b - a) * fy;
}

/// Three box blurs: a Gaussian of about `r` texels.
fn blur(f: *Field, r: usize) void {
    const k = 1 / @as(f32, @floatFromInt(2 * r + 1));
    for (0..2) |_| {
        for ([2]usize{ 1, res }) |stride| {
            const other: usize = if (stride == 1) res else 1;
            for (0..res) |line| {
                const o = line * other;
                var sum: f32 = f[o] * @as(f32, @floatFromInt(r + 1));
                for (1..r) |i| sum += f[o + @min(i, res - 1) * stride];
                // Window is [i - r, i + r], clamped at the ends.
                for (0..res) |i| {
                    sum += f[o + @min(i + r, res - 1) * stride];
                    tmp[i] = sum * k;
                    sum -= f[o + (i -| r) * stride];
                }
                for (0..res) |i| f[o + i * stride] = tmp[i];
            }
        }
    }
}

const big: f32 = 1e8;
/// Squared distance to the zero set (Felzenszwalb), in place.
fn edt(f: *Field) void {
    const S = struct {
        var v: [res]usize = undefined;
        var z: [res + 1]f32 = undefined;
        var d: [res]f32 = undefined;
    };
    for ([2]usize{ 1, res }) |stride| {
        const other: usize = if (stride == 1) res else 1;
        for (0..res) |line| {
            const o = line * other;
            var k: usize = 0;
            S.v[0] = 0;
            S.z[0] = -big;
            S.z[1] = big;
            for (1..res) |q| {
                const fq = f[o + q * stride] + @as(f32, @floatFromInt(q * q));
                var s: f32 = undefined;
                while (true) {
                    const p = S.v[k];
                    s = (fq - f[o + p * stride] - @as(f32, @floatFromInt(p * p))) / @as(f32, @floatFromInt(2 * (q - p)));
                    if (s > S.z[k] or k == 0) break;
                    k -= 1;
                }
                if (s <= S.z[k]) {
                    S.v[k] = q;
                } else {
                    k += 1;
                    S.v[k] = q;
                    S.z[k] = s;
                }
                S.z[k + 1] = big;
            }
            k = 0;
            for (0..res) |q| {
                while (S.z[k + 1] < @as(f32, @floatFromInt(q))) k += 1;
                const dq = @as(f32, @floatFromInt(q)) - @as(f32, @floatFromInt(S.v[k]));
                S.d[q] = dq * dq + f[o + S.v[k] * stride];
            }
            for (0..res) |q| f[o + q * stride] = S.d[q];
        }
    }
}

/// Coverage (inside where > 0.5) -> signed distance in metres, negative inside. Destroys `c_`.
fn signed(c_: *Field, out: *Field) void {
    for (c_, out) |c, *o| o.* = if (c > 0.5) 0 else big;
    for (c_) |*c| c.* = if (c.* > 0.5) big else 0;
    edt(out); // distance to inside
    edt(c_); // distance to outside
    for (out, c_) |*o, c| o.* = (@sqrt(o.*) - @sqrt(c)) * pitch;
    blur(out, 1);
    turn(out);
}

/// Copies the near half onto the far half, turned 180 degrees.
fn turn(f: *Field) void {
    for (0..total / 2) |i| f[total - 1 - i] = f[i];
}

var cov: Field = undefined;

/// Coverage of the cells matching `set`, with wobbling edges.
fn cover(out: *Field, comptime set: []const u8, wob: f32, r: usize) void {
    var v: [n * n]f32 = undefined;
    for (0..n) |y| for (0..n) |x| {
        v[y * n + x] = if (std.mem.indexOfScalar(u8, set, at(.terrain, x, y)) != null) 1 else 0;
    };
    for (0..res) |j| for (0..res) |i| {
        const x = center(i);
        const y = center(j);
        const w = if (wob > 0) warp(x, y) else [2]f32{ 0, 0 };
        out[j * res + i] = cellSample(&v, x + w[0] * wob, y + w[1] * wob);
    };
    if (r > 0) blur(out, r);
}

/// Builds every field. Call once before sharing between threads.
pub fn ensure() void {
    if (ready) return;
    @setRuntimeSafety(false);
    // Walls: wild rock wanders, masonry stays cut.
    cover(&f_built, "M", 0.10, 1);
    cover(&cov, "#", 1.0, 2);
    for (&cov, &f_built) |*c, b| c.* = @max(c.*, b);
    signed(&cov, &f_wall);
    blur(&f_built, 4);
    for (&f_built) |*b| b.* = smooth(0.01, 0.10, b.*);
    cover(&cov, "~", 0.9, 4);
    signed(&cov, &f_water);
    cover(&cov, "\"", 0.6, 2);
    signed(&cov, &f_brush);
    cover(&f_lane, "=", 0.30, 5);
    cover(&f_pave, "o", 0.0, 1);
    cover(&f_ash, ":", 0.9, 8);
    // Elevation: cell levels, relaxed into ramps; rivers cut a smooth bed.
    var hv: [n * n]f32 = undefined;
    var rv: [n * n]f32 = undefined;
    var hw: [n * n]f32 = undefined;
    for (0..n) |y| for (0..n) |x| {
        const t = at(.terrain, x, y);
        const h = at(.height, x, y);
        const solid = t == '#' or t == 'M';
        const level: f32 = if (h == '.') 0 else @floatFromInt(h - '0');
        hv[y * n + x] = if (solid) 0 else level * 0.3;
        hw[y * n + x] = if (solid) 0 else 1;
        rv[y * n + x] = if (!solid) 0 else if (h == '.') 2.2 else level * 0.4;
    };
    // Floor under walls takes the mean of the open cells around it.
    for (0..6) |_| {
        var nh = hv;
        for (0..n) |y| for (0..n) |x| if (hw[y * n + x] == 0) {
            var s: f32 = 0;
            var c: f32 = 0;
            for ([_]usize{ 0, 1, 2 }) |dy| for ([_]usize{ 0, 1, 2 }) |dx| {
                const xx = @min(n - 1, (x + dx) -| 1);
                const yy = @min(n - 1, (y + dy) -| 1);
                if (hw[yy * n + xx] > 0) {
                    s += hv[yy * n + xx];
                    c += 1;
                }
            };
            if (c > 0) nh[y * n + x] = s / c;
        };
        for (0..n * n) |i| if (hw[i] == 0 and nh[i] != 0) {
            hw[i] = 1;
        };
        hv = nh;
    }
    for (0..res) |j| for (0..res) |i| {
        const k = j * res + i;
        f_ground[k] = cellSample(&hv, center(i), center(j));
        f_rise[k] = cellSample(&rv, center(i), center(j));
    };
    blur(&f_ground, 7);
    blur(&f_rise, 3);
    for (0..res) |j| for (0..res) |i| {
        const k = j * res + i;
        const x = center(i);
        const y = center(j);
        const firm = @max(f_lane[k], f_pave[k]);
        const bump = (noise(x * 0.22, y * 0.22) + noise(size * 0.22 - x * 0.22, size * 0.22 - y * 0.22)) * 0.16;
        f_ground[k] += bump * (1 - firm);
        // Trodden lanes lie flat on the lowland floor, from base mouth to river; the bank below still climbs out of the water.
        f_ground[k] += -f_ground[k] * smooth(0.1, 0.9, f_lane[k]) * (1 - f_pave[k]);
        const d = f_water[k];
        // River embankment: a long climb from the water to a crest, easing off behind it. Roads cut a longer, lower ramp through.
        const road = smooth(0.1, 0.9, f_lane[k]);
        const run = d - 4.5 * road;
        const bank = -0.22 * smooth(9, 1, run) + 0.85 * smooth(2, 11, run) * smooth(23, 12, run);
        f_ground[k] += bank * (1 - smooth(0.2, 0.9, f_ground[k])) * (1 - f_pave[k]) * smooth(1.2, 3.0, d + 1.2);
        const cut = smooth(1.5, -2.6, d) * (1 - 0.72 * smooth(0.3, 0.7, f_lane[k]));
        f_ground[k] += (bed - f_ground[k]) * cut;
    };
    blur(&f_ground, 1);
    for ([_]*Field{ &f_ground, &f_rise, &f_built, &f_lane, &f_pave, &f_ash }) |f| turn(f);
    flood();
    ready = true;
}

/// Numbers each connected brush patch (0 = none).
fn flood() void {
    @memset(&brush_id, 0);
    const S = struct {
        var stack: [total]u32 = undefined;
    };
    var id: u8 = 0;
    for (0..total) |s0| {
        if (f_brush[s0] > 0 or brush_id[s0] != 0) continue;
        id += 1;
        var sp: usize = 1;
        S.stack[0] = @intCast(s0);
        brush_id[s0] = id;
        while (sp > 0) {
            sp -= 1;
            const c: usize = S.stack[sp];
            for ([_]usize{ c -| 1, c + 1, c -| res, c + res }) |q| {
                if (q >= total or f_brush[q] > 0 or brush_id[q] != 0) continue;
                brush_id[q] = id;
                S.stack[sp] = @intCast(q);
                sp += 1;
            }
        }
    }
}

fn sample(f: *const Field, p: Vec2) f32 {
    const x = std.math.clamp(p.x / pitch - 0.5, 0, res - 1.001);
    const y = std.math.clamp(p.y / pitch - 0.5, 0, res - 1.001);
    const i: usize = @intFromFloat(x);
    const j: usize = @intFromFloat(y);
    const fx = x - @floor(x);
    const fy = y - @floor(y);
    const g = f[j * res + i ..];
    const a = g[0] + (g[1] - g[0]) * fx;
    const b = g[res] + (g[res + 1] - g[res]) * fx;
    return a + (b - a) * fy;
}
fn outside(p: Vec2) f32 {
    return @max(0, @max(@max(-p.x, p.x - size), @max(-p.y, p.y - size)));
}

/// Distance to the nearest wall, negative inside. Everything beyond the map is wall.
pub fn wall(p: Vec2) f32 {
    return sample(&f_wall, p) - outside(p);
}
pub fn water(p: Vec2) f32 {
    return sample(&f_water, p) + outside(p) * 4;
}
pub fn brush(p: Vec2) f32 {
    return sample(&f_brush, p);
}
pub fn brushAt(p: Vec2) u8 {
    if (p.x < 0 or p.y < 0 or p.x >= size or p.y >= size) return 0;
    return brush_id[@as(usize, @intFromFloat(p.y / pitch)) * res + @as(usize, @intFromFloat(p.x / pitch))];
}
/// Team (+1) whose high ground `p` stands on, 0 = none. Open cells of level 5 and up.
pub fn plateau(p: Vec2) u8 {
    if (p.x < 0 or p.y < 0 or p.x >= size or p.y >= size) return 0;
    const x: usize = @intFromFloat(p.x / cell_m);
    const y: usize = @intFromFloat(p.y / cell_m);
    const t = at(.terrain, x, y);
    const h = at(.height, x, y);
    if (t == '#' or t == 'M' or h == '.' or h < '5') return 0;
    return if (x + y < n - 1) 1 else 2;
}
pub fn ground(p: Vec2) f32 {
    return sample(&f_ground, p);
}
/// Floor height anywhere, flat outside the map (the hero-select stage stands there).
pub fn floor(p: Vec2) f32 {
    const o = outside(p);
    return if (o <= 0) ground(p) else ground(p) * @max(0, 1 - o / 3);
}
pub fn rise(p: Vec2) f32 {
    return sample(&f_rise, p);
}
pub fn built(p: Vec2) f32 {
    return sample(&f_built, p);
}
pub fn laneAt(p: Vec2) f32 {
    return sample(&f_lane, p);
}
pub fn pave(p: Vec2) f32 {
    return sample(&f_pave, p);
}
pub fn ash(p: Vec2) f32 {
    return sample(&f_ash, p);
}

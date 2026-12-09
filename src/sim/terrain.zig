//! The one source of terrain: src/sim/navgrid.dat (295x296 grid from moon-lol, 0.5 m/cell) -> smooth fields on a 0.25 m lattice. Metres.
//! Navigation, ground, wall meshes, vegetation and the minimap all sample these fields; nothing is placed by hand.
const std = @import("std");
const Vec2 = @import("math").Vec2;

pub const size: f32 = 148;
pub const n = 296;
pub const cell_m: f32 = size / @as(f32, n);
const nav_data = @embedFile("navgrid.dat");
/// FNV64 of the map: peers and replays on another map must not match.
pub const fingerprint: u64 = blk: {
    @setEvalBranchQuota(200000);
    var h: u64 = 0xcbf29ce484222325;
    for (nav_data[0..@min(nav_data.len, 65536)]) |c| h = (h ^ c) *% 0x100000001b3;
    h ^= nav_data.len;
    break :blk h;
};

pub const water_level: f32 = -0.32;
pub const seed: f32 = 7;

fn readU16(off: usize) usize {
    return std.mem.readInt(u16, nav_data[off..][0..2], .little);
}
fn readI16(off: usize) i16 {
    return std.mem.readInt(i16, nav_data[off..][0..2], .little);
}

const gx = readU16(0);
const gy = readU16(2);
const hx = readU16(4);
const hy = readU16(6);
const flags_off = 8;
const heights_off = flags_off + gx * gy;

const f_wall_bit: u8 = 1;
const f_brush_bit: u8 = 2;
const f_river_bit: u8 = 4;
const f_lane_bit: u8 = 8;
const f_base_bit: u8 = 16;

fn cellFlags(x: usize, y: usize) u8 {
    if (x >= gx or y >= gy) return f_wall_bit;
    return nav_data[flags_off + y * gx + x];
}

// ------------------------------------------------------------------ fields
const res = 592;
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
var wall_id: [total]u16 = undefined;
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
    edt(out);
    edt(c_);
    for (out, c_) |*o, c| o.* = (@sqrt(o.*) - @sqrt(c)) * pitch;
    blur(out, 1);
}

var cov: Field = undefined;

fn coverMask(out: *Field, bit: u8, r: usize) void {
    var v: [n * n]f32 = undefined;
    for (0..n) |y| for (0..n) |x| {
        v[y * n + x] = if ((cellFlags(x, y) & bit) != 0) 1 else 0;
    };
    for (0..res) |j| for (0..res) |i| {
        out[j * res + i] = cellSample(&v, center(i), center(j));
    };
    if (r > 0) blur(out, r);
}

fn sampleHeight(x_m: f32, y_m: f32) f32 {
    const w_m = @as(f32, @floatFromInt(gx)) * cell_m;
    const h_m = @as(f32, @floatFromInt(gy)) * cell_m;
    const rx = std.math.clamp(x_m / w_m, 0, 1) * @as(f32, @floatFromInt(hx - 1));
    const ry = std.math.clamp(y_m / h_m, 0, 1) * @as(f32, @floatFromInt(hy - 1));
    const i: usize = @min(hx - 2, @as(usize, @intFromFloat(rx)));
    const j: usize = @min(hy - 2, @as(usize, @intFromFloat(ry)));
    const fx = rx - @as(f32, @floatFromInt(i));
    const fy = ry - @as(f32, @floatFromInt(j));
    const h00: f32 = @floatFromInt(readI16(heights_off + (j * hx + i) * 2));
    const h10: f32 = @floatFromInt(readI16(heights_off + (j * hx + i + 1) * 2));
    const h01: f32 = @floatFromInt(readI16(heights_off + ((j + 1) * hx + i) * 2));
    const h11: f32 = @floatFromInt(readI16(heights_off + ((j + 1) * hx + i + 1) * 2));
    const a = h00 + (h10 - h00) * fx;
    const b = h01 + (h11 - h01) * fx;
    return (a + (b - a) * fy) / 1000.0;
}

/// Builds every field. Call once before sharing between threads.
pub fn ensure() void {
    if (ready) return;
    @setRuntimeSafety(false);
    coverMask(&cov, f_wall_bit, 1);
    signed(&cov, &f_wall);
    coverMask(&cov, f_river_bit, 2);
    signed(&cov, &f_water);
    coverMask(&cov, f_brush_bit, 1);
    signed(&cov, &f_brush);
    coverMask(&f_lane, f_lane_bit, 3);
    coverMask(&f_pave, f_base_bit, 2);

    var built_v: [n * n]f32 = undefined;
    var ash_v: [n * n]f32 = undefined;
    var rise_v: [n * n]f32 = undefined;
    for (0..n) |y| for (0..n) |x| {
        const f = cellFlags(x, y);
        const is_base = (f & f_base_bit) != 0;
        var near_base = is_base;
        if (!near_base) {
            const x0 = x -| 2;
            const y0 = y -| 2;
            const x1 = @min(n - 1, x + 2);
            const y1 = @min(n - 1, y + 2);
            var yy = y0;
            while (yy <= y1) : (yy += 1) {
                var xx = x0;
                while (xx <= x1) : (xx += 1) {
                    if ((cellFlags(xx, yy) & f_base_bit) != 0) {
                        near_base = true;
                        break;
                    }
                }
                if (near_base) break;
            }
        }
        built_v[y * n + x] = if (near_base) 1 else 0;
        ash_v[y * n + x] = if (x + y >= n - 1 and !is_base and (f & (f_lane_bit | f_river_bit | f_wall_bit)) == 0) 1 else 0;
        rise_v[y * n + x] = if ((f & f_wall_bit) != 0) (if (near_base) 2.4 else 2.2) else 0;
    };
    for (0..res) |j| for (0..res) |i| {
        const k = j * res + i;
        const x = center(i);
        const y = center(j);
        f_built[k] = cellSample(&built_v, x, y);
        f_ash[k] = cellSample(&ash_v, x, y);
        f_rise[k] = cellSample(&rise_v, x, y);
        f_ground[k] = sampleHeight(x, y);
    };
    blur(&f_built, 4);
    for (&f_built) |*b| b.* = smooth(0.01, 0.25, b.*);
    blur(&f_ash, 8);
    blur(&f_rise, 2);
    blur(&f_ground, 1);
    flood();
    ready = true;
}

/// Numbers each connected brush patch (0 = none) and each connected wall component (0 = open ground).
fn flood() void {
    @memset(&brush_id, 0);
    @memset(&wall_id, 0);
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
    var wid: u16 = 0;
    for (0..total) |s0| {
        if (f_wall[s0] >= 0 or wall_id[s0] != 0) continue;
        wid +|= 1;
        if (wid == 0) wid = 1;
        var sp: usize = 1;
        S.stack[0] = @intCast(s0);
        wall_id[s0] = wid;
        while (sp > 0) {
            sp -= 1;
            const c: usize = S.stack[sp];
            const cx = c % res;
            const cy = c / res;
            const nb = [_]usize{
                if (cx > 0) c - 1 else total,
                if (cx + 1 < res) c + 1 else total,
                if (cy > 0) c - res else total,
                if (cy + 1 < res) c + res else total,
            };
            for (nb) |q| {
                if (q >= total or f_wall[q] >= 0 or wall_id[q] != 0) continue;
                wall_id[q] = wid;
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
/// Connected wall island ID (0 = open ground), used for perimeter-wrapping fields.
pub fn wallIdAt(p: Vec2) u16 {
    if (p.x < 0 or p.y < 0 or p.x >= size or p.y >= size) return 0;
    return wall_id[@as(usize, @intFromFloat(p.y / pitch)) * res + @as(usize, @intFromFloat(p.x / pitch))];
}
/// Returns `wallIdAt(p)` if inside a wall, else walks along `-grad(wall(p))` up to `max_dist_m`.
pub fn nearestWallId(p: Vec2, max_dist_m: f32) u16 {
    const id0 = wallIdAt(p);
    if (id0 != 0) return id0;
    const e: f32 = 0.25;
    var cur = p;
    const steps: usize = @max(1, @as(usize, @intFromFloat(@ceil(max_dist_m / 0.35))));
    for (0..steps) |_| {
        const gx2 = wall(.{ .x = cur.x + e, .y = cur.y }) - wall(.{ .x = cur.x - e, .y = cur.y });
        const gy2 = wall(.{ .x = cur.x, .y = cur.y + e }) - wall(.{ .x = cur.x, .y = cur.y - e });
        const glen = @sqrt(gx2 * gx2 + gy2 * gy2);
        if (glen < 1e-4) break;
        cur = .{ .x = cur.x - gx2 / glen * 0.35, .y = cur.y - gy2 / glen * 0.35 };
        if (cur.dist(p) > max_dist_m + 0.5) break;
        const nid = wallIdAt(cur);
        if (nid != 0) return nid;
    }
    return 0;
}
/// Team (+1) whose high ground `p` stands on, 0 = none. Open cells in Base/Spawn.
pub fn plateau(p: Vec2) u8 {
    if (p.x < 0 or p.y < 0 or p.x >= size or p.y >= size) return 0;
    const x: usize = @intFromFloat(p.x / cell_m);
    const y: usize = @intFromFloat(p.y / cell_m);
    const f = cellFlags(x, y);
    if ((f & f_wall_bit) != 0 or (f & f_base_bit) == 0) return 0;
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

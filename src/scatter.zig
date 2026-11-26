//! Everything that stands still on the land, grown from moon.map with a fixed seed: groves on the walls, scrub at their
//! feet, reeds in the brush, and the marked set pieces. Built once at start; drawn by view.zig.
const std = @import("std");
const math = @import("math.zig");
const map = @import("sim/map.zig");
const assets = @import("assets.zig");
const walls = @import("sculpt/terrain.zig");
const style = @import("style.zig");
const T = map.terrain;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;

/// `vein` > 0: faint glowing fissures in `hue` (camp stones only).
pub const Item = struct { asset: assets.Asset, p: Vec2, y: f32, yaw: f32, s: Vec3, hue: [3]f32 = style.gold, vein: f32 = 0 };
pub const Lamp = struct { p: Vec2, team: u8 };
pub var items: std.ArrayList(Item) = .empty;
/// Items of chunk i are items[first[i]..first[i + 1]].
pub var first: [assets.chunks * assets.chunks + 1]u32 = @splat(0);
pub const Glow = struct { p: Vec2, hot: bool };
pub var glows: std.ArrayList(Glow) = .empty;
pub var lamps: std.ArrayList(Lamp) = .empty;

fn rnd(a: i32, b: i32, c: i32) f32 {
    var x: u64 = @bitCast(@as(i64, a) * 73856093 + @as(i64, b) * 19349663 + @as(i64, c) * 83492791 + @as(i64, @trunc(T.seed)) * 2654435761);
    x ^= x >> 30;
    x *%= 0xBF58476D1CE4E5B9;
    x ^= x >> 27;
    x *%= 0x94D049BB133111EB;
    x ^= x >> 31;
    return @as(f32, @floatFromInt(x % 65536)) / 65536;
}

fn chunkOf(p: Vec2) ?usize {
    const x = (p.x + assets.chunk_margin) / assets.chunk_m;
    const y = (p.y + assets.chunk_margin) / assets.chunk_m;
    if (x < 0 or y < 0 or x >= assets.chunks or y >= assets.chunks) return null;
    return @as(usize, @intFromFloat(y)) * assets.chunks + @as(usize, @intFromFloat(x));
}

const Bins = struct {
    gpa: std.mem.Allocator,
    l: [assets.chunks * assets.chunks]std.ArrayList(Item) = @splat(.empty),
    fn put(b: *Bins, a: assets.Asset, p: Vec2, y: f32, yaw: f32, k: f32, tall: f32) void {
        // Trees are sculpted slender; in the field they stand a fifth lower, keeping the tiers but not the height.
        // Girth follows 2:8: one tree in five is broad (well over twice the crown area of the rest), the others slim.
        const tree_ = switch (a) {
            .pine_a, .pine_b, .oak, .sapling => true,
            else => false,
        };
        var girth: f32 = 1;
        var squat: f32 = 1;
        if (tree_) {
            const h = rnd(@intFromFloat(p.x * 7), @intFromFloat(p.y * 7), 91);
            girth = if (h < 0.2) 1.40 + 1.5 * h else 0.70 + 0.28 * (h - 0.2) / 0.8;
            squat = if (h < 0.2) 0.92 else 0.78;
        }
        b.add(.{ .asset = a, .p = p, .y = y, .yaw = yaw, .s = .init(k * girth, k * tall * squat, k * girth) });
    }
    fn add(b: *Bins, it: Item) void {
        const c = chunkOf(it.p) orelse return;
        b.l[c].append(b.gpa, it) catch {};
    }
};

pub fn build(gpa: std.mem.Allocator) !void {
    if (items.items.len > 0) return;
    T.ensure();
    var b: Bins = .{ .gpa = gpa };
    groups(&b);
    forest(&b);
    undergrowth(&b);
    for (&b.l) |*l| for (l.items) |it| if (it.asset == .caps or (it.asset == .bloom and rnd(@intFromFloat(it.p.x * 8), @intFromFloat(it.p.y * 8), 51) < 0.22)) try glows.append(gpa, .{ .p = it.p, .hot = false });
    facing(&b);
    fallen(&b);
    reeds(&b);
    setPieces(gpa, &b);
    for (&b.l, 0..) |*l, i| {
        first[i] = @intCast(items.items.len);
        try items.appendSlice(gpa, l.items);
        l.deinit(gpa);
    }
    first[b.l.len] = @intCast(items.items.len);
}
pub fn deinit(gpa: std.mem.Allocator) void {
    items.deinit(gpa);
    lamps.deinit(gpa);
    glows.deinit(gpa);
    glows = .empty;
    items = .empty;
    lamps = .empty;
}

/// Stands of one kind: each region has a dominant tree and a few strangers.
fn tree(p: Vec2, r: f32) assets.Asset {
    const kind = T.noise(p.x * 0.055 + 9, p.y * 0.055 + 33) + (r - 0.5) * 0.22;
    if (kind > 0.10) return if (r < 0.80) .oak else .sapling;
    if (kind < -0.16) return if (r < 0.72) .sapling else if (r < 0.92) .oak else .snag;
    return if (r < 0.52) .pine_a else if (r < 0.90) .pine_b else if (r < 0.95) .snag else .oak;
}

/// Uphill direction of the distance to the nearest wall: out of the wall.
fn out(p: Vec2) Vec2 {
    const e: f32 = 0.5;
    return .{ .x = T.wall(p.add(.{ .x = e })) - T.wall(p.sub(.{ .x = e })), .y = T.wall(p.add(.{ .y = e })) - T.wall(p.sub(.{ .y = e })) };
}

/// The forest floor. Walked ground stays bare; growth banks up against walls, water and the verge of the lanes, in drifts.
fn undergrowth(b: *Bins) void {
    const gap: f32 = 0.62;
    const n: i32 = @trunc(T.size / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{ .x = (@as(f32, @floatFromInt(i)) + rnd(i, j, 31)) * gap, .y = (@as(f32, @floatFromInt(j)) + rnd(i, j, 32)) * gap };
            const d = T.wall(p);
            if (d < 0.05 or T.pave(p) > 0.05) continue;
            const r = rnd(i, j, 33);
            const size = rnd(i, j, 34);
            const yaw = rnd(i, j, 35) * std.math.tau;
            const y = T.floor(p) - 0.04;
            const w = T.water(p);
            const drift = T.noise(p.x * 0.30 + 21, p.y * 0.30);
            const patch = T.noise(p.x * 0.11, p.y * 0.11 + 55);
            if (w < 0.9) { // the river's edge
                if (w < -0.9) {
                    if (w > -2.4 and patch > 0.14 and drift > 0.0 and r < 0.16) b.put(.lily, p, T.water_level + 0.01, yaw, 0.5 + 0.8 * size * size, 1);
                } else if (T.laneAt(p) < 0.1 and w > -0.5) {
                    if (drift > 0.10 and r < 0.34) b.put(.rush, p, @max(y, T.water_level - 0.1), yaw, 0.65 + 0.5 * size, 0.8 + 0.4 * r) else if (drift < -0.04 and r < 0.025) b.put(.caps, p, y, yaw, 0.8 + 0.5 * size, 1) else if (drift < -0.04 and r < 0.24) b.put(.pebbles, p, y - 0.02, yaw, 0.35 + 0.9 * size * size * size, 1);
                }
                continue;
            }
            const lane = T.laneAt(p);
            const ash = T.ash(p);
            if (lane > 0.42 or T.brush(p) < 0.2) continue;
            if (ash > 0.3) {
                if (d < 1.4 and r < 0.04) b.put(if (r < 0.022) .rubble else .pebbles, p, y, yaw, 0.25 + 0.4 * size, 0.8);
                continue;
            }
            const built = T.built(p);
            const hug = T.smooth(2.4, 0.2, d) + T.smooth(0.02, 0.2, lane) * 0.35;
            const lush = hug * 0.85 + drift * 0.9 + patch * 0.7 - built * 0.25;
            if (d < 0.75 and patch > -0.05 and r > 0.985) {
                b.put(if (size < 0.55) .stump else .log, p, y, if (size < 0.55) yaw else out(p).angle() + 1.35 + 0.4 * size, 0.6 + 0.4 * rnd(i, j, 36), 1);
            } else if (patch > 0.16 and drift > 0.10 and d < 2 and r < 0.14) {
                b.put(.bloom, p, y, yaw, 0.55 + 0.7 * size * size, 0.8 + 0.3 * r);
            } else if (lush > 0.75 and d < 1.2 and r < 0.10) {
                b.put(.fern, p, y, yaw, 0.5 + 0.75 * size * size, 0.9 + 0.4 * r);
            } else if (lush > 0.50 and r < 0.30 * lush) {
                b.put(.grass, p, y, yaw, 0.65 + 0.75 * size * size, 0.75 + 0.5 * rnd(i, j, 36));
            } else if (d < 1.8 and drift < -0.12 and r < 0.10) {
                b.put(.pebbles, p, y - 0.02, yaw, 0.30 + 0.7 * size * size, 1);
            }
        }
    }
}

/// Things that cling to wall faces: ivy over the lip, roots reaching the floor.
fn facing(b: *Bins) void {
    const gap: f32 = 0.8;
    const n: i32 = @trunc(T.size / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{ .x = (@as(f32, @floatFromInt(i)) + rnd(i, j, 41)) * gap, .y = (@as(f32, @floatFromInt(j)) + rnd(i, j, 42)) * gap };
            const d = T.wall(p);
            if (@abs(d) > 0.6) continue;
            const r = rnd(i, j, 43);
            const size = rnd(i, j, 44);
            const damp = T.noise(p.x * 0.13 + 80, p.y * 0.13) + T.noise(p.x * 0.4, p.y * 0.4 + 12) * 0.5;
            const face = out(p).angle() + (size - 0.5) * 0.3;
            if (d < -0.15 and d > -0.5 and damp > 0.06 and r < 0.6) {
                const y = walls.topAt(p);
                const k = 0.6 + 0.6 * size;
                if (y - T.floor(p) > 0.9) b.put(.vine, p.add(Vec2.fromAngle(face).mul(0.12)), y + 0.02, face, k, @min(1, (y - T.floor(p)) / (1.5 * k)));
            } else if (d > -0.1 and d < 0.25 and damp < -0.10 and T.built(p) < 0.4 and r < 0.16 and T.water(p) > 0.5) {
                b.put(.roots, p, T.floor(p) - 0.04, face, 0.55 + 0.5 * size, 1);
            }
        }
    }
}

/// The red zone is the jungle between the bottom lane and mid on each side (and its turn): kiln ash, red camp light.
fn redZone(p: Vec2) bool {
    return (p.x - p.y) * (T.size - p.x - p.y) > 0;
}

/// Now and then a great trunk lies along a wall's lip, half sunk into it: a stretch of wall made of wood.
fn fallen(b: *Bins) void {
    const beat_: f32 = 7.5;
    const n: i32 = @trunc(T.size / beat_);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            if (rnd(i, j, 71) > 0.30) continue;
            const p0: Vec2 = .{ .x = (@as(f32, @floatFromInt(i)) + 0.2 + 0.6 * rnd(i, j, 72)) * beat_, .y = (@as(f32, @floatFromInt(j)) + 0.2 + 0.6 * rnd(i, j, 73)) * beat_ };
            const d0 = T.wall(p0);
            if (d0 > 2.5 or d0 < -2.5) continue;
            const p = onto(p0, -0.35);
            if (@abs(T.wall(p) + 0.35) > 0.25 or T.rise(p) < 0.7) continue;
            // Lie along the lip, and only where the lip runs straight enough for the whole length.
            const o = out(p).norm();
            const al: Vec2 = .{ .x = -o.y, .y = o.x };
            const k = 1.15 + 0.35 * rnd(i, j, 74);
            if (@abs(T.wall(p.add(al.mul(1.9 * k))) + 0.35) > 0.6 or @abs(T.wall(p.sub(al.mul(1.9 * k))) + 0.35) > 0.6) continue;
            if (T.laneAt(p) > 0.2) continue;
            const flip: f32 = if (rnd(i, j, 75) < 0.5) 0 else std.math.pi;
            // Lies at the foot of the wall face, its back sunk into the turf: from outside it reads as the wall itself.
            b.put(.trunk, p, T.floor(p) - 0.06 * k, al.angle() + flip, k, 1);
        }
    }
}

/// Walls are dressed in groups, never sprinkled: a lead, a half-size second, small followers, and something low in front.
/// Between groups the turf stays bare. Anchors sit on a jittered lattice and slide to the nearest wall.
const beat: f32 = 4.4;
fn groups(b: *Bins) void {
    const n: i32 = @trunc((T.size + 4) / beat);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p0: Vec2 = .{ .x = -2 + (@as(f32, @floatFromInt(i)) + 0.1 + 0.8 * rnd(i, j, 1)) * beat, .y = -2 + (@as(f32, @floatFromInt(j)) + 0.1 + 0.8 * rnd(i, j, 2)) * beat };
            const d0 = T.wall(p0);
            if (d0 > 1.6 or d0 < -3.2) continue;
            const p = onto(p0, -0.85 - 0.5 * rnd(i, j, 3));
            const d = T.wall(p);
            if (d > -0.3 or T.rise(p) < 0.5) continue;
            const role = rnd(i, j, 4);
            const o = out(p).norm();
            const along: Vec2 = .{ .x = -o.y, .y = o.x };
            group(b, p, o, along, if (rnd(i, j, 5) < 0.5) -1 else 1, role, i, j);
        }
    }
}
/// `x` along the wall, `y` out of it, metres.
fn at(p: Vec2, o: Vec2, along: Vec2, x: f32, y: f32) Vec2 {
    return p.add(along.mul(x)).add(o.mul(y));
}
fn stand(b: *Bins, a: assets.Asset, p: Vec2, sink: f32, yaw: f32, k0: f32, tall: f32) void {
    const d = T.wall(p);
    if (T.laneAt(p) > 0.35 or T.pave(p) > 0.1 or T.brush(p) < 0.15) return;
    if (d > 0 and T.water(p) < 0.5) return;
    // Nothing tall may hide a fighter standing behind it, nothing may stand in a path.
    // A split stone is broad and low: it may grow further before it could hide anyone.
    const room: f32 = if (a == .cleft) 0.40 else 0;
    const k = if (d < 0) @min(k0, 0.50 + room + -d * 0.50) else @min(k0, 0.55);
    if (d > 0.75) return;
    b.put(a, p, if (d < 0) walls.topAt(p) - sink * k else T.floor(p) - sink * k, yaw, k, tall);
}
fn group(b: *Bins, p: Vec2, o: Vec2, al: Vec2, hand: f32, role: f32, i: i32, j: i32) void {
    const r = rnd(i, j, 7);
    const yaw = rnd(i, j, 8) * std.math.tau;
    const face = o.angle();
    const red = redZone(p);
    const lead = tree(p, rnd(i, j, 6));
    if (role < 0.42) { // grove
        const k = 0.98 + 0.30 * r;
        stand(b, lead, at(p, o, al, 0, -0.35), 0.12, yaw, k, 1.0 + 0.35 * rnd(i, j, 9));
        stand(b, lead, at(p, o, al, hand * (1.35 + 0.3 * r), -0.1), 0.10, yaw + 2, k * 0.64, 1.0 + 0.4 * rnd(i, j, 14));
        if (r > 0.35) stand(b, .sapling, at(p, o, al, hand * -1.15, 0.0), 0.10, yaw + 4, k * 0.46, 0.95);
        stand(b, .bush, at(p, o, al, hand * 0.60, 0.50), 0.05, yaw + 1, 0.62 + 0.2 * r, 0.95);
        stand(b, .bush, at(p, o, al, hand * 2.2, 0.35), 0.05, yaw + 5, 0.40, 0.9);
        stand(b, .boulder, at(p, o, al, hand * -0.9, 0.95), 0.15, yaw + 3, 0.55, 1);
        foot(b, p, o, al, hand, i, j);
    } else if (role < 0.70) { // outcrop, or on masonry a working corner
        const k = 0.85 + 0.35 * r;
        {
            // One outcrop in five is led by a split stone instead, and of those one in five is a giant.
            const split = rnd(i, j, 15) < 0.2;
            const giant: f32 = if (rnd(i, j, 16) < 0.2) 1.45 else 0.85;
            if (split) stand(b, .cleft, at(p, o, al, 0, 0.15), 0.2, face + r * 3, k * giant, 0.9 + 0.2 * r) else stand(b, .crag, at(p, o, al, 0, 0.05), 0.25, face + (r - 0.5), k, 0.85 + 0.35 * r);
            stand(b, .ledge, at(p, o, al, hand * 1.6, 0.1), 0.15, face + r * 2, k * 0.72, 1);
            stand(b, .boulder, at(p, o, al, hand * 2.0, 1.0), 0.2, yaw, 0.48, 1);
            stand(b, .boulder, at(p, o, al, hand * -1.15, 0.85), 0.2, yaw + 2, 0.62, 0.9);
            if (r > 0.4) stand(b, lead, at(p, o, al, hand * 1.0, -0.9), 0.1, yaw, 0.75, 1.0);
            if (red and r < 0.3) stand(b, .saggar, at(p, o, al, hand * -1.9, 0.6), 0.08, yaw, 0.5, 1);
        }
        stand(b, .bush, at(p, o, al, hand * -0.5, 0.45), 0.05, yaw, 0.46, 0.9);
        foot(b, p, o, al, -hand, i, j);
    } else if (role < 0.84) { // a pause: one low thing
        stand(b, if (r < 0.4) .bush else if (r < 0.75) .ledge else .stump, at(p, o, al, 0, 0.2), 0.1, yaw, 0.6, 0.9);
    }
}
/// What gathers at the foot of a group: a fan that thins with distance.
fn foot(b: *Bins, p: Vec2, o: Vec2, al: Vec2, hand: f32, i: i32, j: i32) void {
    const f = onto(p, 0.30);
    for (0..9) |n_| {
        const n: i32 = @intCast(n_);
        const u_ = rnd(i, j, 60 + n);
        const w = rnd(i, j, 80 + n);
        const q = at(f, o, al, hand * (u_ * u_ * 3.4 - 0.9), w * w * 1.1 - 0.1);
        if (T.wall(q) < 0.05 or T.laneAt(q) > 0.4 or T.water(q) < 0.6 or T.brush(q) < 0.2 or T.ash(q) > 0.4) continue;
        const k = 1.15 - 0.7 * u_;
        const a: assets.Asset = if (n_ < 2) .fern else if (n_ < 6) .grass else if (rnd(i, j, 10) < 0.3) .bloom else if (n_ < 8) .pebbles else .grass;
        const glow = n_ == 2 and rnd(i, j, 13) < 0.30; // now and then a ring of moon caps in the damp at the foot
        b.put(if (glow) .caps else a, q, T.floor(q) - 0.04, rnd(i, j, 99 + n) * std.math.tau, if (glow) 0.9 + 0.5 * w else k * (if (a == .pebbles) @as(f32, 0.6) else 0.95), 1);
    }
}
/// The wood outside the playfield: rows that climb and close up, canopy against canopy.
fn forest(b: *Bins) void {
    const gap: f32 = 1.75;
    const n: i32 = @trunc((T.size + 18) / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{ .x = -9 + (@as(f32, @floatFromInt(i)) + rnd(i, j, 21)) * gap, .y = -9 + (@as(f32, @floatFromInt(j)) + rnd(i, j, 22)) * gap };
            const deep = -T.wall(p);
            if (deep < 2.4) continue;
            const wood = T.noise(p.x * 0.10 + 40, p.y * 0.10);
            const r = rnd(i, j, 23);
            if (wood < -0.24) {
                if (r < 0.14) b.put(if (r < 0.06) .crag else .boulder, p, walls.topAt(p) - 0.2, r * 60, 0.7 + r * 3, 1);
                continue;
            }
            const size = rnd(i, j, 24);
            if (r < 0.16) b.put(.bush, p, walls.topAt(p) - 0.06, r * 60, 0.6 + size * 0.5, 1) else b.put(tree(p, rnd(i, j, 25)), p, walls.topAt(p) - 0.12, r * 60, @min(0.30 + deep * 0.28, 0.75 + size * size * 0.95), 0.95 + 0.3 * rnd(i, j, 26));
        }
    }
}

fn reeds(b: *Bins) void {
    const gap: f32 = 0.50;
    const n: i32 = @trunc(T.size / gap);
    var j: i32 = 0;
    while (j < n) : (j += 1) {
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const p: Vec2 = .{ .x = (@as(f32, @floatFromInt(i)) + rnd(i, j, 11)) * gap, .y = (@as(f32, @floatFromInt(j)) + rnd(i, j, 12)) * gap };
            const d = T.brush(p);
            if (d > 0.05 or T.wall(p) < 0.15) continue;
            const k = 0.72 + 0.5 * rnd(i, j, 13) * T.smooth(0.1, -1.0, d) + T.noise(p.x * 0.5, p.y * 0.5) * 0.3;
            b.put(.reed, p, T.floor(p) - 0.03, rnd(i, j, 14) * std.math.tau, k, 1.0 + 0.25 * rnd(i, j, 15));
        }
    }
}

/// Walks downhill in wall distance so marked pieces sit on walls wherever the map moves them.
fn onto(p0: Vec2, want: f32) Vec2 {
    var p = p0;
    for (0..40) |_| {
        const d = T.wall(p);
        if (@abs(d - want) < 0.12) break;
        const e: f32 = 0.4;
        const g: Vec2 = .{ .x = T.wall(p.add(.{ .x = e })) - T.wall(p.sub(.{ .x = e })), .y = T.wall(p.add(.{ .y = e })) - T.wall(p.sub(.{ .y = e })) };
        p = p.add(g.norm().mul(std.math.clamp(want - d, -0.3, 0.3)));
    }
    return p;
}

fn setPieces(gpa: std.mem.Allocator, b: *Bins) void {
    for (map.spots, 0..) |s, si| for (0..2) |t| {
        const team: u8 = @intCast(t);
        const p0 = map.forTeam(s.p, team).mul(1 / map.unit_per_m);
        const id: i32 = @intCast(si);
        const r = rnd(id, 5, 21);
        const turn: f32 = if (team == 0) 0 else std.math.pi;
        const yaw = r * std.math.tau + turn;
        switch (s.kind) {
            'L' => {
                const p = if (T.wall(p0) < 0.4) onto(p0, 0.45) else p0;
                lamps.append(gpa, .{ .p = p, .team = team }) catch {};
            },
            'P' => {
                const p = onto(p0, -1.0);
                b.put(.pine_a, p, walls.topAt(p) - 0.1, yaw, 1.25 + 0.4 * r, 1.15);
            },
            'R' => {
                const p = onto(p0, -0.5);
                b.put(.crag, p, walls.topAt(p) - 0.3, yaw, 0.95 + 0.3 * r, 1.15);
            },
            'J' => {
                const p = onto(p0, -0.2);
                b.put(.jar, p, T.floor(p) - 0.05, yaw, 0.8 + 0.35 * r, 1);
            },
            'S' => {
                const p = onto(p0, -0.9);
                b.put(.saggar, p, walls.topAt(p) - 0.06, yaw, 0.8 + 0.3 * r, 1);
                b.put(.saggar, p.add(Vec2.fromAngle(yaw).mul(1.3)), T.floor(p), yaw + 2, 0.5, 0.8);
            },
            'K' => { // faces out of the wall
                const p = onto(p0, -0.12);
                const e: f32 = 0.5;
                const g: Vec2 = .{ .x = T.wall(p.add(.{ .x = e })) - T.wall(p.sub(.{ .x = e })), .y = T.wall(p.add(.{ .y = e })) - T.wall(p.sub(.{ .y = e })) };
                b.put(.mouth, p, T.floor(p), g.angle(), 1.25, 1.1);
                glows.append(gpa, .{ .p = p.add(g.norm().mul(0.9)), .hot = true }) catch {};
            },
            'c', 'b', 'r', 'w', 't', 'h', 'g' => { // camp dressing: offset, never on the spot itself
                const big = s.kind != 'c';
                const o = onto(p0, 0.5);
                b.put(if (s.kind == 'r') .saggar else .rock_b, o, T.floor(o) - 0.08, yaw, if (big) 0.75 else 0.5, 1);
                if (big) {
                    const q = p0.add(Vec2.fromAngle(yaw).mul(0.6));
                    b.put(.rubble, q, T.floor(q) - 0.2, yaw, 0.9, 0.6);
                }
                // One or two stones at the wall foot carry faint fissures: blue light in the blue zone, red in the red.
                const hue = style.team[if (redZone(p0)) 1 else 0];
                const side = Vec2.fromAngle(yaw + 1.9);
                const a0 = onto(p0.add(side.mul(2.2)), -0.15);
                b.add(.{ .asset = if (big) .crag else .boulder, .p = a0, .y = T.floor(a0) - 0.15, .yaw = yaw * 3, .s = .init(0.75, if (big) 0.8 else 0.75, 0.75), .hue = hue, .vein = 1 });
                if (big) {
                    const a1 = onto(p0.add(side.mul(-2.6)), 0.05);
                    b.add(.{ .asset = .boulder, .p = a1, .y = T.floor(a1) - 0.12, .yaw = yaw * 5 + 1, .s = .init(0.55, 0.5, 0.55), .hue = hue, .vein = 0.7 });
                }
            },
            else => {},
        }
    };
}

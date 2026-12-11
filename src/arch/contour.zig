const std = @import("std");
const math = @import("math");
const Vec2 = math.Vec2;

pub const Loop = struct {
    pts: []Vec2,
    area: f32,
    centroid: Vec2,
    min_p: Vec2,
    max_p: Vec2,
};

pub const ContourSet = struct {
    loops: []Loop,

    pub fn deinit(cs: *ContourSet, gpa: std.mem.Allocator) void {
        for (cs.loops) |l| gpa.free(l.pts);
        gpa.free(cs.loops);
    }
};

fn edgeKey(horiz: u1, ix: u32, iy: u32) u64 {
    return (@as(u64, horiz) << 40) | (@as(u64, iy) << 20) | @as(u64, ix);
}

const EdgeSeg = struct {
    a_key: u64,
    b_key: u64,
    a_pt: Vec2,
};

pub fn extract(
    gpa: std.mem.Allocator,
    origin: Vec2,
    nx: usize,
    ny: usize,
    step: f32,
    smooth_iters: u32,
    simplify_eps: f32,
    comptime eval: fn (Vec2) f32,
) !ContourSet {
    const gw = nx + 1;
    const gh = ny + 1;
    const grid = try gpa.alloc(f32, gw * gh);
    defer gpa.free(grid);
    for (0..gh) |j| {
        const y = origin.y + @as(f32, @floatFromInt(j)) * step;
        for (0..gw) |i| {
            const x = origin.x + @as(f32, @floatFromInt(i)) * step;
            const v = eval(.{ .x = x, .y = y });
            grid[j * gw + i] = if (@abs(v) < 1e-5) 1e-5 else v;
        }
    }

    var segs: std.ArrayList(EdgeSeg) = .empty;
    defer segs.deinit(gpa);

    for (0..ny) |j| {
        const y0 = origin.y + @as(f32, @floatFromInt(j)) * step;
        const y1 = y0 + step;
        for (0..nx) |i| {
            const x0 = origin.x + @as(f32, @floatFromInt(i)) * step;
            const x1 = x0 + step;
            const v0 = grid[j * gw + i];
            const v1 = grid[j * gw + i + 1];
            const v2 = grid[(j + 1) * gw + i + 1];
            const v3 = grid[(j + 1) * gw + i];
            var mask: u4 = 0;
            if (v0 < 0) mask |= 1;
            if (v1 < 0) mask |= 2;
            if (v2 < 0) mask |= 4;
            if (v3 < 0) mask |= 8;
            if (mask == 0 or mask == 15) continue;

            const iu: u32 = @intCast(i);
            const ju: u32 = @intCast(j);
            const e_keys = [4]u64{
                edgeKey(1, iu, ju),
                edgeKey(0, iu + 1, ju),
                edgeKey(1, iu, ju + 1),
                edgeKey(0, iu, ju),
            };
            const e_pts = [4]Vec2{
                .{ .x = x0 + step * interp(v0, v1), .y = y0 },
                .{ .x = x1, .y = y0 + step * interp(v1, v2) },
                .{ .x = x0 + step * interp(v3, v2), .y = y1 },
                .{ .x = x0, .y = y0 + step * interp(v0, v3) },
            };

            const center_neg = (v0 + v1 + v2 + v3) < 0;
            const pairs: [2][2]u8 = switch (mask) {
                1 => .{ .{ 3, 0 }, .{ 9, 9 } },
                2 => .{ .{ 0, 1 }, .{ 9, 9 } },
                3 => .{ .{ 3, 1 }, .{ 9, 9 } },
                4 => .{ .{ 1, 2 }, .{ 9, 9 } },
                5 => if (center_neg) .{ .{ 3, 2 }, .{ 1, 0 } } else .{ .{ 3, 0 }, .{ 1, 2 } },
                6 => .{ .{ 0, 2 }, .{ 9, 9 } },
                7 => .{ .{ 3, 2 }, .{ 9, 9 } },
                8 => .{ .{ 2, 3 }, .{ 9, 9 } },
                9 => .{ .{ 2, 0 }, .{ 9, 9 } },
                10 => if (center_neg) .{ .{ 0, 3 }, .{ 2, 1 } } else .{ .{ 0, 1 }, .{ 2, 3 } },
                11 => .{ .{ 2, 1 }, .{ 9, 9 } },
                12 => .{ .{ 1, 3 }, .{ 9, 9 } },
                13 => .{ .{ 1, 0 }, .{ 9, 9 } },
                14 => .{ .{ 0, 3 }, .{ 9, 9 } },
                else => .{ .{ 9, 9 }, .{ 9, 9 } },
            };
            for (pairs) |pr| {
                if (pr[0] >= 4) continue;
                try segs.append(gpa, .{
                    .a_key = e_keys[pr[1]],
                    .b_key = e_keys[pr[0]],
                    .a_pt = e_pts[pr[1]],
                });
            }
        }
    }

    var map = std.AutoHashMap(u64, usize).init(gpa);
    defer map.deinit();
    try map.ensureTotalCapacity(@intCast(segs.items.len));
    for (segs.items, 0..) |sg, idx| {
        map.putAssumeCapacity(sg.a_key, idx);
    }

    const visited = try gpa.alloc(bool, segs.items.len);
    defer gpa.free(visited);
    @memset(visited, false);

    var loops: std.ArrayList(Loop) = .empty;
    errdefer {
        for (loops.items) |l| gpa.free(l.pts);
        loops.deinit(gpa);
    }

    var raw: std.ArrayList(Vec2) = .empty;
    defer raw.deinit(gpa);

    for (0..segs.items.len) |start_idx| {
        if (visited[start_idx]) continue;
        raw.clearRetainingCapacity();
        var cur = start_idx;
        var closed = false;
        while (!visited[cur]) {
            visited[cur] = true;
            try raw.append(gpa, segs.items[cur].a_pt);
            const next_key = segs.items[cur].b_key;
            if (next_key == segs.items[start_idx].a_key) {
                closed = true;
                break;
            }
            cur = map.get(next_key) orelse break;
        }
        if (!closed or raw.items.len < 4) continue;

        if (smooth_iters > 0) try taubinSmooth(gpa, raw.items, smooth_iters);
        const simp = try simplifyClosed(gpa, raw.items, simplify_eps);
        if (simp.len < 3) {
            gpa.free(simp);
            continue;
        }
        const stats = loopStats(simp);
        if (@abs(stats.area) < 0.85) {
            gpa.free(simp);
            continue;
        }
        try loops.append(gpa, .{
            .pts = simp,
            .area = stats.area,
            .centroid = stats.centroid,
            .min_p = stats.min_p,
            .max_p = stats.max_p,
        });
    }

    return .{ .loops = try loops.toOwnedSlice(gpa) };
}

fn interp(va: f32, vb: f32) f32 {
    const denom = va - vb;
    if (@abs(denom) < 1e-8) return 0.5;
    return std.math.clamp(va / denom, 0.02, 0.98);
}

fn taubinSmooth(gpa: std.mem.Allocator, pts: []Vec2, iters: u32) !void {
    const tmp = try gpa.alloc(Vec2, pts.len);
    defer gpa.free(tmp);
    const n = pts.len;
    for (0..iters) |_| {
        for ([_]f32{ 0.45, -0.46 }) |lam| {
            for (0..n) |i| {
                const prev = pts[(i + n - 1) % n];
                const cur = pts[i];
                const next = pts[(i + 1) % n];
                const avg = Vec2{ .x = (prev.x + next.x) * 0.5, .y = (prev.y + next.y) * 0.5 };
                tmp[i] = .{ .x = cur.x + (avg.x - cur.x) * lam, .y = cur.y + (avg.y - cur.y) * lam };
            }
            @memcpy(pts, tmp);
        }
    }
}

fn simplifyClosed(gpa: std.mem.Allocator, pts: []const Vec2, eps: f32) ![]Vec2 {
    if (pts.len <= 4 or eps <= 0) return gpa.dupe(Vec2, pts);
    var i_a: usize = 0;
    var best_x: f32 = -1e9;
    for (pts, 0..) |p, i| {
        if (p.x > best_x) {
            best_x = p.x;
            i_a = i;
        }
    }
    var i_b: usize = (i_a + pts.len / 2) % pts.len;
    var best_d2: f32 = -1;
    for (pts, 0..) |p, i| {
        const dx = p.x - pts[i_a].x;
        const dy = p.y - pts[i_a].y;
        const d2 = dx * dx + dy * dy;
        if (d2 > best_d2) {
            best_d2 = d2;
            i_b = i;
        }
    }
    var keep = try gpa.alloc(bool, pts.len);
    defer gpa.free(keep);
    @memset(keep, false);
    keep[i_a] = true;
    keep[i_b] = true;
    rdpArc(pts, i_a, i_b, eps * eps, keep);
    rdpArc(pts, i_b, i_a, eps * eps, keep);
    var out: std.ArrayList(Vec2) = .empty;
    for (pts, 0..) |p, i| if (keep[i]) try out.append(gpa, p);
    return out.toOwnedSlice(gpa);
}

fn rdpArc(pts: []const Vec2, ia: usize, ib: usize, eps2: f32, keep: []bool) void {
    const n = pts.len;
    const a = pts[ia];
    const b = pts[ib];
    var best_i: usize = ia;
    var best_d2: f32 = -1;
    var k = (ia + 1) % n;
    while (k != ib) : (k = (k + 1) % n) {
        const d2 = ptSegDist2(pts[k], a, b);
        if (d2 > best_d2) {
            best_d2 = d2;
            best_i = k;
        }
    }
    if (best_d2 > eps2 and best_i != ia) {
        keep[best_i] = true;
        rdpArc(pts, ia, best_i, eps2, keep);
        rdpArc(pts, best_i, ib, eps2, keep);
    }
}

fn ptSegDist2(p: Vec2, a: Vec2, b: Vec2) f32 {
    const abx = b.x - a.x;
    const aby = b.y - a.y;
    const len2 = abx * abx + aby * aby;
    if (len2 < 1e-8) return (p.x - a.x) * (p.x - a.x) + (p.y - a.y) * (p.y - a.y);
    const t = std.math.clamp(((p.x - a.x) * abx + (p.y - a.y) * aby) / len2, 0.0, 1.0);
    const dx = p.x - (a.x + abx * t);
    const dy = p.y - (a.y + aby * t);
    return dx * dx + dy * dy;
}

pub fn offsetLoop(gpa: std.mem.Allocator, pts: []const Vec2, dist: f32) ![]Vec2 {
    const n = pts.len;
    const out = try gpa.alloc(Vec2, n);
    for (0..n) |i| {
        const prev = pts[(i + n - 1) % n];
        const cur = pts[i];
        const next = pts[(i + 1) % n];
        const n0 = leftNormal(prev, cur);
        const n1 = leftNormal(cur, next);
        var bx = n0.x + n1.x;
        var by = n0.y + n1.y;
        const bl = @sqrt(bx * bx + by * by);
        if (bl < 1e-4) {
            out[i] = .{ .x = cur.x + n0.x * dist, .y = cur.y + n0.y * dist };
        } else {
            bx /= bl;
            by /= bl;
            const cos_half = @max(bx * n0.x + by * n0.y, 0.50);
            const scale = std.math.clamp(dist / cos_half, -@abs(dist) * 1.9, @abs(dist) * 1.9);
            out[i] = .{ .x = cur.x + bx * scale, .y = cur.y + by * scale };
        }
    }
    return out;
}

pub fn offsetLoopClean(gpa: std.mem.Allocator, pts: []const Vec2, dist: f32) ![]Vec2 {
    const raw = try offsetLoop(gpa, pts, dist);
    defer gpa.free(raw);
    const n = pts.len;
    var out: std.ArrayList(Vec2) = .empty;
    errdefer out.deinit(gpa);
    for (0..n) |i| {
        const j = (i + 1) % n;
        const ox = pts[j].x - pts[i].x;
        const oy = pts[j].y - pts[i].y;
        const nx_ = raw[j].x - raw[i].x;
        const ny_ = raw[j].y - raw[i].y;
        if (ox * nx_ + oy * ny_ <= 0.0) continue;
        if (out.items.len > 0 and out.items[out.items.len - 1].dist(raw[i]) < 0.14) continue;
        try out.append(gpa, raw[i]);
    }
    if (out.items.len >= 3 and out.items[out.items.len - 1].dist(out.items[0]) < 0.14) {
        _ = out.pop();
    }
    return out.toOwnedSlice(gpa);
}

pub fn leftNormal(a: Vec2, b: Vec2) Vec2 {
    const dx = b.x - a.x;
    const dy = b.y - a.y;
    const l = @sqrt(dx * dx + dy * dy);
    if (l < 1e-6) return .{ .x = 0, .y = 1 };
    return .{ .x = -dy / l, .y = dx / l };
}

pub fn loopStats(pts: []const Vec2) struct { area: f32, centroid: Vec2, min_p: Vec2, max_p: Vec2 } {
    var a2: f32 = 0;
    var cx: f32 = 0;
    var cy: f32 = 0;
    var mn = Vec2{ .x = 1e9, .y = 1e9 };
    var mx = Vec2{ .x = -1e9, .y = -1e9 };
    for (0..pts.len) |i| {
        const p = pts[i];
        const q = pts[(i + 1) % pts.len];
        const cr = p.x * q.y - q.x * p.y;
        a2 += cr;
        cx += (p.x + q.x) * cr;
        cy += (p.y + q.y) * cr;
        mn.x = @min(mn.x, p.x);
        mn.y = @min(mn.y, p.y);
        mx.x = @max(mx.x, p.x);
        mx.y = @max(mx.y, p.y);
    }
    const area = a2 * 0.5;
    const inv = if (@abs(a2) > 1e-5) 1.0 / (3.0 * a2) else 0.0;
    return .{
        .area = area,
        .centroid = if (@abs(a2) > 1e-5) .{ .x = cx * inv, .y = cy * inv } else .{ .x = (mn.x + mx.x) * 0.5, .y = (mn.y + mx.y) * 0.5 },
        .min_p = mn,
        .max_p = mx,
    };
}

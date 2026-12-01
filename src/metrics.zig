//! Measures a hero the way an art director would: what share of the picture is loud, how lopsided, how uneven.
//! Rasterises the posed gameplay LOD on the CPU. Targets live here and are explained in docs/art.md.
const std = @import("std");
const math = @import("math");
const sk = @import("skeleton.zig");
const rig = @import("rig.zig");
const anim = @import("anim.zig");
const style = @import("style.zig");
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;

const N = 260;
const Pixel = struct { z: f32 = -1e9, mat: u8 = 255, bone: u8 = 255, n: [3]f32 = .{ 0, 0, 0 } };
var buf: [N * N]Pixel = undefined;

const Mesh = struct { verts: []const sk.Vertex, idx: []const u32, pos: []Vec3, nrm: []Vec3 };

fn draw(m: Mesh, yaw: f32, pitch: f32) void {
    buf = @splat(.{});
    const fwd = Vec3.init(-@cos(yaw) * @cos(pitch), -@sin(pitch), -@sin(yaw) * @cos(pitch));
    const right = fwd.cross(.init(0, 1, 0)).norm();
    const up = right.cross(fwd);
    const k: f32 = @as(f32, N) / 3.1;
    var i: usize = 0;
    while (i < m.idx.len) : (i += 3) {
        var s: [3][3]f32 = undefined;
        for (0..3) |j| {
            const p = m.pos[m.idx[i + j]].sub(.init(0, 1.15, 0));
            s[j] = .{ p.dot(right) * k + N / 2, @as(f32, N) / 2 - p.dot(up) * k, -p.dot(fwd) };
        }
        const area = (s[1][0] - s[0][0]) * (s[2][1] - s[0][1]) - (s[2][0] - s[0][0]) * (s[1][1] - s[0][1]);
        if (@abs(area) < 1e-6) continue;
        const x0: i32 = @intFromFloat(@max(0, @floor(@min(s[0][0], @min(s[1][0], s[2][0])))));
        const x1: i32 = @intFromFloat(@min(N - 1, @ceil(@max(s[0][0], @max(s[1][0], s[2][0])))));
        const y0: i32 = @intFromFloat(@max(0, @floor(@min(s[0][1], @min(s[1][1], s[2][1])))));
        const y1: i32 = @intFromFloat(@min(N - 1, @ceil(@max(s[0][1], @max(s[1][1], s[2][1])))));
        var y = y0;
        while (y <= y1) : (y += 1) {
            var x = x0;
            while (x <= x1) : (x += 1) {
                const fx = @as(f32, @floatFromInt(x)) + 0.5;
                const fy = @as(f32, @floatFromInt(y)) + 0.5;
                const w0 = ((s[1][0] - fx) * (s[2][1] - fy) - (s[2][0] - fx) * (s[1][1] - fy)) / area;
                const w1 = ((s[2][0] - fx) * (s[0][1] - fy) - (s[0][0] - fx) * (s[2][1] - fy)) / area;
                const w2 = 1 - w0 - w1;
                if (w0 < 0 or w1 < 0 or w2 < 0) continue;
                const z = w0 * s[0][2] + w1 * s[1][2] + w2 * s[2][2];
                const px = &buf[@as(usize, @intCast(y)) * N + @as(usize, @intCast(x))];
                if (z <= px.z) continue;
                const v = m.verts[m.idx[i]];
                const n = m.nrm[m.idx[i]];
                px.* = .{ .z = z, .mat = v.bones[2], .bone = v.bones[0], .n = .{ n.x, n.y, n.z } };
            }
        }
    }
}

const Group = enum { body, head, jewel, arms, legs, cloth, weapon, flue };
fn group(b: u8, mat: u8) Group {
    const B = sk.Bone;
    const bone: B = @enumFromInt(b);
    const m: style.Mat = @enumFromInt(mat);
    return switch (bone) {
        .head, .neck => .head,
        .shell_l => .jewel,
        .shell_r => .flue,
        .arm_l, .fore_l, .hand_l, .arm_r, .fore_r, .hand_r => .arms,
        .thigh_l, .shin_l, .foot_l, .thigh_r, .shin_r, .foot_r, .hips => .legs,
        .weapon, .offhand => .weapon,
        .cape0, .cape1, .cape2, .cape3, .cape4, .skirt_f, .skirt_b, .skirt_l, .skirt_r => .cloth,
        else => if (m == .dye or m == .silk_team or m == .anime_cloth or m == .anime_cloth_team) .cloth else .body,
    };
}

var failed: usize = 0;
fn line(name: []const u8, val: f32, lo: f32, hi: f32) void {
    const ok = val >= lo and val <= hi;
    if (!ok) failed += 1;
    std.debug.print("  {s} {s:<26} {d:5.1}   target {d:.0}-{d:.0}\n", .{ if (ok) "ok" else "XX", name, val, lo, hi });
}

pub fn run(gpa: std.mem.Allocator, verts: []const sk.Vertex, idx: []const u32, hero: usize) !void {
    const o = rig.solve(hero, Mat4.identity, anim.idlePose(@fromBackingInt(@intCast(hero)), .{ .time = 1 }), .{});
    const pos = try gpa.alloc(Vec3, verts.len);
    defer gpa.free(pos);
    const nrm = try gpa.alloc(Vec3, verts.len);
    defer gpa.free(nrm);
    for (verts, pos, nrm) |v, *p, *n| {
        var q = Vec3.init(0, 0, 0);
        var m = Vec3.init(0, 0, 0);
        for (0..2) |j| {
            const w = @as(f32, @floatFromInt(v.weights[j])) / 255;
            if (w == 0) continue;
            const a = o.skin[v.bones[j]].apply(.init(v.p[0], v.p[1], v.p[2]));
            const z = o.skin[v.bones[j]].apply(.init(0, 0, 0));
            const b = o.skin[v.bones[j]].apply(.init(v.n[0], v.n[1], v.n[2]));
            q = q.add(Vec3.init(a[0], a[1], a[2]).mul(w));
            m = m.add(Vec3.init(b[0] - z[0], b[1] - z[1], b[2] - z[2]).mul(w));
        }
        p.* = q;
        n.* = m;
    }
    const mesh: Mesh = .{ .verts = verts, .idx = idx, .pos = pos, .nrm = nrm };

    var tier: [5]f32 = @splat(0);
    var mats: [64]f32 = @splat(0);
    var groups: [8]f32 = @splat(0);
    var total: f32 = 0;
    for (0..12) |i| {
        draw(mesh, @as(f32, @floatFromInt(i)) * std.math.tau / 12.0, 0.98);
        for (buf) |p| if (p.mat != 255) {
            total += 1;
            mats[p.mat] += 1;
            tier[@intFromEnum(style.materials.get(@enumFromInt(p.mat)).tier)] += 1;
            groups[@intFromEnum(group(p.bone, p.mat))] += 1;
        };
    }
    std.debug.print("game camera, 12 yaws\n", .{});
    const pc = 100 / total;
    line("base %", tier[0] * pc, 62, 80);
    line("second %", tier[1] * pc, 8, 25);
    line("accent %", tier[2] * pc, 4, 11);
    line("spark %", tier[3] * pc, 0.3, 4);
    line("team %", tier[4] * pc, 5, 12);
    std.debug.print("  materials:", .{});
    for (0..6) |_| {
        var b: usize = 0;
        for (mats, 0..) |x, i| if (x > mats[b]) {
            b = i;
        };
        std.debug.print(" {t} {d:.0}%", .{ @as(style.Mat, @enumFromInt(b)), mats[b] * pc });
        mats[b] = 0;
    }
    std.debug.print("\n  masses:", .{});
    var ladder: [8]f32 = undefined;
    var g2 = groups;
    for (&ladder) |*l| {
        var b: usize = 0;
        for (g2, 0..) |x, i| if (x > g2[b]) {
            b = i;
        };
        l.* = g2[b] * pc;
        std.debug.print(" {t} {d:.0}%", .{ @as(Group, @enumFromInt(b)), l.* });
        g2[b] = -1;
    }
    std.debug.print("\n", .{});
    line("largest mass %", ladder[0], 38, 60);
    line("largest / second", ladder[0] / @max(ladder[1], 0.1), 2, 9);

    line("5th / 2nd mass % (even=100)", ladder[4] / @max(ladder[1], 0.1) * 100, 0, 60);

    draw(mesh, 0, 0.06);
    var both: f32 = 0;
    var any: f32 = 0;
    for (0..N) |y| for (0..N) |x| {
        const a = buf[y * N + x].mat != 255;
        const b = buf[y * N + N - 1 - x].mat != 255;
        if (a or b) any += 1;
        if (a and b) both += 1;
    };
    std.debug.print("front\n", .{});
    line("mirror overlap %", both / any * 100, 0, 65);
    // Detail: material borders and creases per 16px cell; the busiest fifth should own about half.
    const C = 16;
    var cells: std.ArrayList(f32) = .empty;
    defer cells.deinit(gpa);
    var sum: f32 = 0;
    var cy: usize = 0;
    while (cy + C <= N) : (cy += C) {
        var cx: usize = 0;
        while (cx + C <= N) : (cx += C) {
            var cover: f32 = 0;
            var e: f32 = 0;
            for (cy..cy + C - 1) |y| for (cx..cx + C - 1) |x| {
                const p = buf[y * N + x];
                if (p.mat == 255) continue;
                cover += 1;
                for ([_]Pixel{ buf[y * N + x + 1], buf[(y + 1) * N + x] }) |r| {
                    if (r.mat == 255) continue;
                    const d = p.n[0] * r.n[0] + p.n[1] * r.n[1] + p.n[2] * r.n[2];
                    if (p.mat != r.mat) e += 1 else if (d < 0.8) e += 0.5;
                }
            };
            if (cover < C * C / 3) continue;
            try cells.append(gpa, e);
            sum += e;
        }
    }
    std.mem.sort(f32, cells.items, {}, std.sort.desc(f32));
    var top: f32 = 0;
    for (cells.items[0..@max(1, cells.items.len / 5)]) |x| top += x;
    line("detail in busiest fifth %", top / @max(sum, 1) * 100, 38, 75);
    std.debug.print("{d} out of range\n", .{failed});
}

//! Build-time tool: bakes Studio Guofeng anime heroes and polygonises SDF props into skinned meshes.
const std = @import("std");
const sdf = @import("sdf.zig");
const sk = @import("../skeleton.zig");
const heroes = @import("anatomy.zig");
const props = @import("props.zig");
const style = @import("../style.zig");
const assets = @import("../assets.zig");
const studio_bake = @import("studio_bake");

const hero_count = std.enums.values(studio_bake.HeroId).len;
const arch_count = std.enums.values(studio_bake.BodyArchetype).len;
const wpn_count = std.enums.values(studio_bake.WeaponAsset).len;
const hair_count = std.enums.values(studio_bake.HairAsset).len;
const acc_count = std.enums.values(studio_bake.AccAsset).len;
const modular_count = arch_count + wpn_count + hair_count + acc_count;
const sculpts = props.all ++ @import("flora.zig").all ++ @import("stone.zig").all ++ @import("wild.zig").all ++ @import("kit_props.zig").all;
comptime {
    std.debug.assert(hero_count + sculpts.len + modular_count == assets.named);
    const mod_start = hero_count + sculpts.len;
    for (std.enums.values(studio_bake.BodyArchetype), 0..) |e, i| std.debug.assert(std.mem.eql(u8, @tagName(e), @tagName(@as(assets.Asset, @enumFromInt(mod_start + i)))));
    for (std.enums.values(studio_bake.WeaponAsset), 0..) |e, i| std.debug.assert(std.mem.eql(u8, @tagName(e), @tagName(@as(assets.Asset, @enumFromInt(mod_start + arch_count + i)))));
    for (std.enums.values(studio_bake.HairAsset), 0..) |e, i| std.debug.assert(std.mem.eql(u8, @tagName(e), @tagName(@as(assets.Asset, @enumFromInt(mod_start + arch_count + wpn_count + i)))));
    for (std.enums.values(studio_bake.AccAsset), 0..) |e, i| std.debug.assert(std.mem.eql(u8, @tagName(e), @tagName(@as(assets.Asset, @enumFromInt(mod_start + arch_count + wpn_count + hair_count + i)))));
    std.debug.assert(@sizeOf(sk.Vertex) == @sizeOf(studio_bake.BakeVertex));
    std.debug.assert(@offsetOf(sk.Vertex, "p") == @offsetOf(studio_bake.BakeVertex, "p"));
    std.debug.assert(@offsetOf(sk.Vertex, "n") == @offsetOf(studio_bake.BakeVertex, "n"));
    std.debug.assert(@offsetOf(sk.Vertex, "color") == @offsetOf(studio_bake.BakeVertex, "color"));
    std.debug.assert(@offsetOf(sk.Vertex, "mat") == @offsetOf(studio_bake.BakeVertex, "mat"));
    std.debug.assert(@offsetOf(sk.Vertex, "bones") == @offsetOf(studio_bake.BakeVertex, "bones"));
    std.debug.assert(@offsetOf(sk.Vertex, "weights") == @offsetOf(studio_bake.BakeVertex, "weights"));
    std.debug.assert(@intFromEnum(style.Family.anime_skin) == studio_bake.Fam.anime_skin);
    std.debug.assert(@intFromEnum(style.Family.anime_hair) == studio_bake.Fam.anime_hair);
    std.debug.assert(@intFromEnum(style.Family.anime_cloth) == studio_bake.Fam.anime_cloth);
    std.debug.assert(@intFromEnum(style.Family.anime_metal) == studio_bake.Fam.anime_metal);
    std.debug.assert(@intFromEnum(style.Family.anime_eye) == studio_bake.Fam.anime_eye);
    std.debug.assert(@intFromEnum(style.Mat.glaze_amber) == studio_bake.MatId.anime_accent);
    std.debug.assert(@intFromEnum(style.Mat.anime_skin) == studio_bake.MatId.anime_skin);
    std.debug.assert(@intFromEnum(style.Mat.anime_cloth_team) == studio_bake.MatId.anime_cloth_team);
    std.debug.assert(@intFromEnum(style.Mat.anime_glow) == studio_bake.MatId.anime_glow);
}
fn material(i: u8) style.Material {
    return style.materials.get(@enumFromInt(i));
}
const Meter = @import("meter.zig").Meter;
const V = sdf.V;
const v = sdf.v;

const Out = struct { verts: std.ArrayList(sk.Vertex) = .empty, idx: std.ArrayList(u32) = .empty };

fn u8f(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0, 1) * 255);
}

fn mirrorBone(b: u8) u8 {
    const B = sk.Bone;
    return switch (@as(B, @enumFromInt(b))) {
        .arm_r, .fore_r, .hand_r, .thigh_r, .shin_r, .foot_r => b - 3,
        .weapon => @intFromEnum(B.offhand),
        .skirt_r => @intFromEnum(B.skirt_l),
        .shell_r => @intFromEnum(B.shell_l),
        else => b,
    };
}

/// Union of every part (with mirroring), for occlusion queries.
fn scene(parts: []const heroes.Part, p: V, self: usize) f32 {
    var d: f32 = 0.3;
    for (parts, 0..) |*q, i| {
        // Moving accessories should not darken the body, or be darkened by it.
        if (i != self and (q.loose or parts[self].loose)) continue;
        for (0..@as(usize, if (q.mirror) 2 else 1)) |side| {
            const pp = if (side == 1) v(p.x, p.y, -p.z) else p;
            if (pp.x < q.lo.x - 0.2 or pp.y < q.lo.y - 0.2 or pp.z < q.lo.z - 0.2) continue;
            if (pp.x > q.hi.x + 0.2 or pp.y > q.hi.y + 0.2 or pp.z > q.hi.z + 0.2) continue;
            d = @min(d, q.f(pp).d);
        }
    }
    return d;
}

fn polygonise(gpa: std.mem.Allocator, out: *Out, parts: []const heroes.Part, pi: usize, lod: f32) !void {
    const part = &parts[pi];
    const h = part.cell * lod;
    const n = [3]usize{
        @as(usize, @intFromFloat((part.hi.x - part.lo.x) / h)) + 2,
        @as(usize, @intFromFloat((part.hi.y - part.lo.y) / h)) + 2,
        @as(usize, @intFromFloat((part.hi.z - part.lo.z) / h)) + 2,
    };
    const grid = try gpa.alloc(f32, n[0] * n[1] * n[2]);
    defer gpa.free(grid);
    const ids = try gpa.alloc(u32, grid.len);
    defer gpa.free(ids);
    @memset(ids, std.math.maxInt(u32));
    const at = struct {
        fn f(nn: [3]usize, x: usize, y: usize, z: usize) usize {
            return (z * nn[1] + y) * nn[0] + x;
        }
    }.f;
    for (0..n[2]) |z| for (0..n[1]) |y| for (0..n[0]) |x| {
        const p = part.lo.add(v(@floatFromInt(x), @floatFromInt(y), @floatFromInt(z)).mul(h));
        // Close the surface at the bounds.
        const border = x == 0 or y == 0 or z == 0 or x == n[0] - 1 or y == n[1] - 1 or z == n[2] - 1;
        grid[at(n, x, y, z)] = if (border) @max(part.f(p).d, 0.001) else part.f(p).d;
    };
    for (0..n[2] - 1) |z| for (0..n[1] - 1) |y| for (0..n[0] - 1) |x| {
        var mask: u8 = 0;
        var c: [8]f32 = undefined;
        for (0..8) |k| {
            c[k] = grid[at(n, x + (k & 1), y + (k >> 1 & 1), z + (k >> 2))];
            if (c[k] < 0) mask |= @as(u8, 1) << @intCast(k);
        }
        if (mask == 0 or mask == 255) continue;
        var sum = v(0, 0, 0);
        var cnt: f32 = 0;
        for (0..8) |a| for ([_]usize{ 1, 2, 4 }) |bit| {
            const b = a | bit;
            if (b == a or (c[a] < 0) == (c[b] < 0)) continue;
            const t = c[a] / (c[a] - c[b]);
            const pa = v(@floatFromInt(a & 1), @floatFromInt(a >> 1 & 1), @floatFromInt(a >> 2));
            const pb = v(@floatFromInt(b & 1), @floatFromInt(b >> 1 & 1), @floatFromInt(b >> 2));
            sum = sum.add(pa.add(pb.sub(pa).mul(t)));
            cnt += 1;
        };
        var p = part.lo.add(v(@floatFromInt(x), @floatFromInt(y), @floatFromInt(z)).add(sum.mul(1 / cnt)).mul(h));
        // Newton steps sharpen creases that averaging rounds off.
        for (0..2) |_| {
            const g = grad(part.f, p, h * 0.3);
            const gl = @max(sdf.len(g), 0.3);
            const step = sdf.clamp(part.f(p).d / gl, -h * 0.4, h * 0.4);
            p = p.sub(g.mul(step / gl));
        }
        const nrm = grad(part.f, p, h * 0.7).norm();
        ids[at(n, x, y, z)] = @intCast(out.verts.items.len);
        try out.verts.append(gpa, shadeVertex(parts, pi, p, nrm, h));
    };
    // Quads across sign-changing edges.
    for (1..n[2] - 1) |z| for (1..n[1] - 1) |y| for (1..n[0] - 1) |x| {
        const d0 = grid[at(n, x, y, z)];
        const axes = [3][3]usize{ .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 0, 1 } };
        for (axes, 0..) |ax, ai| {
            const d1 = grid[at(n, x + ax[0], y + ax[1], z + ax[2])];
            if ((d0 < 0) == (d1 < 0)) continue;
            const b1 = axes[(ai + 1) % 3];
            const b2 = axes[(ai + 2) % 3];
            const q = [4]u32{
                ids[at(n, x, y, z)],
                ids[at(n, x - b1[0], y - b1[1], z - b1[2])],
                ids[at(n, x - b1[0] - b2[0], y - b1[1] - b2[1], z - b1[2] - b2[2])],
                ids[at(n, x - b2[0], y - b2[1], z - b2[2])],
            };
            for (q) |i| {
                if (i == std.math.maxInt(u32)) break;
            } else {
                const order: [6]u8 = if (d0 < 0) .{ 0, 1, 2, 0, 2, 3 } else .{ 0, 2, 1, 0, 3, 2 };
                for (order) |o| try out.idx.append(gpa, q[o]);
            }
        }
    };
}

fn grad(f: *const fn (V) sdf.S, p: V, e: f32) V {
    return v(
        f(p.add(v(e, 0, 0))).d - f(p.sub(v(e, 0, 0))).d,
        f(p.add(v(0, e, 0))).d - f(p.sub(v(0, e, 0))).d,
        f(p.add(v(0, 0, e))).d - f(p.sub(v(0, 0, e))).d,
    ).mul(0.5 / e);
}

fn shadeVertex(parts: []const heroes.Part, pi: usize, p: V, nrm: V, h: f32) sk.Vertex {
    const part = &parts[pi];
    // Ambient occlusion against the whole figure.
    var occ: f32 = 0;
    var w: f32 = 1;
    for (1..6) |i| {
        const r = std.math.clamp(h * 1.6, 0.022, 0.05) * @as(f32, @floatFromInt(i));
        occ += @max(0, r - scene(parts, p.add(nrm.mul(r * 1.05 + 0.003)), pi)) / r * w;
        w *= 0.75;
    }
    const ao = std.math.clamp(1 - occ * 0.42, 0.12, 1);
    // Supersample the material so colour borders are antialiased across vertices.
    const s1 = (if (@abs(nrm.y) < 0.9) v(0, 1, 0) else v(1, 0, 0)).cross(nrm).norm();
    const s2 = nrm.cross(s1);
    var sum: [6]f32 = @splat(0); // rgb, glow, metal, rough
    var team: f32 = 0;
    var plain: f32 = 0;
    const centre = material(part.f(p).m);
    for (0..13) |i| {
        const a = @as(f32, @floatFromInt(i)) * 2.399;
        const rr = h * 0.75 * @sqrt(@as(f32, @floatFromInt(i)) / 12.0);
        const q = material(part.f(p.add(s1.mul(@cos(a) * rr)).add(s2.mul(@sin(a) * rr))).m);
        sum[3] += q.glow;
        sum[4] += q.metal;
        sum[5] += q.rough;
        if (q.team) {
            team += 1;
        } else {
            plain += 1;
            for (0..3) |k| sum[k] += q.col[k];
        }
    }
    for (0..3) |k| sum[k] /= @max(plain, 1);
    // Convexity from tangential samples.
    const t1 = (if (@abs(nrm.y) < 0.9) v(0, 1, 0) else v(1, 0, 0)).cross(nrm).norm();
    const t2 = nrm.cross(t1);
    const e = h * 1.3;
    var curv: f32 = 0;
    for ([_]V{ t1, t2, t1.mul(-1), t2.mul(-1) }) |t| curv += part.f(p.add(t.mul(e))).d;
    const edge = std.math.clamp(0.5 + curv / e * 0.55, 0, 1);

    var vt: sk.Vertex = .{
        .p = .{ p.x, p.y, p.z },
        .n = .{ nrm.x, nrm.y, nrm.z },
        .color = .{ u8f(sum[0]), u8f(sum[1]), u8f(sum[2]), u8f(sum[3] / 13) },
        .mat = .{ u8f(sum[4] / 13), u8f(sum[5] / 13), u8f(ao), u8f(edge) },
        .bones = .{ 0, 0, part.f(p).m, @intFromEnum(centre.fam) },
        .weights = .{ 255, 0, 0, u8f(team / 13) },
    };
    skin(part, p, &vt);
    return vt;
}

fn skin(part: *const heroes.Part, p: V, vt: *sk.Vertex) void {
    const ch = part.chain;
    if (ch.len == 1) {
        vt.bones[0] = @intFromEnum(ch[0].b);
        return;
    }
    // A chain lists bones top to bottom; each takes over below its joint height.
    var best: [2]f32 = .{ 1, 0 };
    var idx: [2]usize = .{ 0, 0 };
    if (part.fixed_blend > 0) {
        idx = .{ 0, 1 };
        best = .{ 1 - part.fixed_blend, part.fixed_blend };
    } else {
        for (ch[1..], 1..) |c, i| {
            const t = sdf.smooth(c.y + part.band, c.y - part.band, p.y);
            if (t <= 0) break;
            idx = .{ i - 1, i };
            best = .{ 1 - t, t };
        }
    }
    vt.bones[0] = @intFromEnum(ch[idx[0]].b);
    vt.bones[1] = @intFromEnum(ch[idx[1]].b);
    vt.weights[0] = u8f(best[0]);
    vt.weights[1] = 255 - vt.weights[0];
}

/// Cell multipliers: [full detail, gameplay]. Props are already authored at gameplay scale.
fn cellScale(asset: usize, lod: usize) f32 {
    _ = asset;
    return if (lod == 0) 0.8 else 1.45;
}
const lod_count = 2;
const Job = struct { asset: usize, lod: usize, part: usize, out: Out = .{} };

fn build(gpa: std.mem.Allocator, j: *Job) !void {
    const parts = sculpts[j.asset - hero_count];
    const part = &parts[j.part];
    const out = &j.out;
    try polygonise(gpa, out, parts, j.part, cellScale(j.asset, j.lod));
    if (out.verts.items.len == 0) std.debug.print("sculpt: {t} part '{s}' is empty\n", .{ @as(assets.Asset, @enumFromInt(j.asset)), part.name });
    try @import("foliage.zig").append(gpa, &out.verts, &out.idx, part.leaves);
    if (!part.mirror) return;
    const ve = out.verts.items.len;
    const ie = out.idx.items.len;
    for (0..ve) |i| {
        var q = out.verts.items[i];
        q.p[2] = -q.p[2];
        q.n[2] = -q.n[2];
        if (part.mbone) |b| {
            q.bones[0] = b;
        } else for (q.bones[0..2]) |*b| {
            b.* = mirrorBone(b.*);
        }
        try out.verts.append(gpa, q);
    }
    var i: usize = 0;
    while (i < ie) : (i += 3) {
        const a = out.idx.items[i..][0..3].*;
        const d: u32 = @intCast(ve);
        try out.idx.appendSlice(gpa, &.{ a[0] + d, a[2] + d, a[1] + d });
    }
}

fn worker(gpa: std.mem.Allocator, jobs: []Job, next: *std.atomic.Value(usize), meter: *Meter) void {
    while (!meter.stop.load(.acquire)) {
        const i = next.fetchAdd(1, .monotonic);
        if (i >= jobs.len) return;
        build(gpa, &jobs[i]) catch @panic("sculpt failed");
        _ = meter.done.fetchAdd(1, .monotonic);
    }
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const path = it.next() orelse return error.MissingOutput;
    var meter: Meter = .{};
    try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = path, .data = try make(gpa, init.io, &meter) });
}

/// Every named mesh as one blob (skeleton.zig's Header). A stopped meter gives error.Stopped.
pub fn make(gpa: std.mem.Allocator, io: std.Io, meter: *Meter) ![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // 1. Bake all Studio heroes + modular bodies/weapons/hair/accessories
    var baked: [hero_count][lod_count]studio_bake.BakedOutput = undefined;
    var baked_ready: usize = 0;
    defer for (0..baked_ready) |hi| for (0..lod_count) |li| {
        gpa.free(baked[hi][li].verts);
        gpa.free(baked[hi][li].indices);
    };
    var baked_mod: [modular_count][lod_count]studio_bake.BakedOutput = undefined;
    var mod_ready: usize = 0;
    defer for (0..mod_ready) |mi| for (0..lod_count) |li| {
        gpa.free(baked_mod[mi][li].verts);
        gpa.free(baked_mod[mi][li].indices);
    };
    _ = meter.total.fetchAdd(@intCast(hero_count + modular_count), .monotonic);
    studio_bake.initJobs(io);
    defer studio_bake.deinitJobs();
    for (0..hero_count) |hi| {
        if (meter.stop.load(.acquire)) return error.Stopped;
        baked[hi] = try studio_bake.bakeHeroPair(gpa, @enumFromInt(hi));
        baked_ready += 1;
        _ = meter.done.fetchAdd(1, .monotonic);
    }
    for (0..arch_count) |ai| {
        if (meter.stop.load(.acquire)) return error.Stopped;
        baked_mod[ai] = try studio_bake.bakeModularBody(gpa, @enumFromInt(ai));
        mod_ready += 1;
        _ = meter.done.fetchAdd(1, .monotonic);
    }
    for (0..wpn_count) |wi| {
        if (meter.stop.load(.acquire)) return error.Stopped;
        baked_mod[arch_count + wi] = try studio_bake.bakeWeapon(gpa, @enumFromInt(wi));
        mod_ready += 1;
        _ = meter.done.fetchAdd(1, .monotonic);
    }
    for (0..hair_count) |hi| {
        if (meter.stop.load(.acquire)) return error.Stopped;
        baked_mod[arch_count + wpn_count + hi] = try studio_bake.bakeHair(gpa, @enumFromInt(hi));
        mod_ready += 1;
        _ = meter.done.fetchAdd(1, .monotonic);
    }
    for (0..acc_count) |ai| {
        if (meter.stop.load(.acquire)) return error.Stopped;
        baked_mod[arch_count + wpn_count + hair_count + ai] = try studio_bake.bakeAcc(gpa, @enumFromInt(ai));
        mod_ready += 1;
        _ = meter.done.fetchAdd(1, .monotonic);
    }

    // 2. Polygonise SDF props/flora/stone/wild in parallel
    var list: std.ArrayList(Job) = .empty;
    for (0..lod_count) |l| for (sculpts, hero_count..) |parts, a| for (0..parts.len) |q| try list.append(arena, .{ .asset = a, .lod = l, .part = q });
    const jobs = list.items;
    defer for (jobs) |*j| {
        j.out.verts.deinit(gpa);
        j.out.idx.deinit(gpa);
    };
    _ = meter.total.fetchAdd(@intCast(jobs.len), .monotonic);
    var next: std.atomic.Value(usize) = .init(0);
    try meter.crew(worker, .{ gpa, jobs, &next, meter });
    if (meter.stop.load(.acquire)) return error.Stopped;

    var heads: [assets.named * 2]sk.Header = undefined;
    var verts: std.ArrayList(sk.Vertex) = .empty;
    defer verts.deinit(gpa);
    var idx: std.ArrayList(u32) = .empty;
    defer idx.deinit(gpa);
    const mod_start = hero_count + sculpts.len;
    for (0..assets.named) |a| for (0..lod_count) |l| {
        const v0 = verts.items.len;
        const first = idx.items.len;
        if (a < hero_count) {
            const b = baked[a][l];
            const base: u32 = @intCast(verts.items.len);
            const b_verts: []const sk.Vertex = @ptrCast(b.verts);
            try verts.appendSlice(gpa, b_verts);
            for (b.indices) |i| try idx.append(gpa, i + base);
        } else if (a >= mod_start) {
            const b = baked_mod[a - mod_start][l];
            const base: u32 = @intCast(verts.items.len);
            const b_verts: []const sk.Vertex = @ptrCast(b.verts);
            try verts.appendSlice(gpa, b_verts);
            for (b.indices) |i| try idx.append(gpa, i + base);
        } else {
            for (jobs) |*j| {
                if (j.asset != a or j.lod != l) continue;
                const base: u32 = @intCast(verts.items.len);
                try verts.appendSlice(gpa, j.out.verts.items);
                for (j.out.idx.items) |i| try idx.append(gpa, i + base);
            }
        }
        heads[a * 2 + l] = .{ .first_index = @intCast(first), .index_count = @intCast(idx.items.len - first), .first_vertex = @intCast(v0), .vertex_count = @intCast(verts.items.len - v0) };
    };
    return std.mem.concat(gpa, u8, &.{ std.mem.sliceAsBytes(heads[0..]), std.mem.sliceAsBytes(verts.items), std.mem.sliceAsBytes(idx.items) });
}

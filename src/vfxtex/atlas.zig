//! Paints every texture into one mipmapped RGBA8 array, all cores in parallel.
//! Layout: mip 0 (all layers), mip 1 (all layers), ... so each mip uploads with one buffer copy.
const std = @import("std");
const root = @import("root.zig");
const F = @import("field.zig");

pub const Atlas = struct {
    data: []u8,
    offsets: [root.mips]usize,
    layers: u32,
    ms: f32,

    pub fn deinit(a: *Atlas, gpa: std.mem.Allocator) void {
        gpa.free(a.data);
    }
    pub fn mipSize(m: u32) u32 {
        return root.size >> @intCast(m);
    }
    /// RGBA8 pixels of one layer at one mip level.
    pub fn layer(a: *const Atlas, l: u32, m: u32) []const u8 {
        const s = mipSize(m);
        const n = @as(usize, s) * s * 4;
        return a.data[a.offsets[m] + n * l ..][0..n];
    }
};

fn seedOf(name: []const u8) u32 {
    var h: u32 = 2166136261;
    for (name) |ch| h = (h ^ ch) *% 16777619;
    return h;
}

/// Paints one layer's mip 0 into `out` (size*size*4).
pub fn paint(l: u32, out: []u8) void {
    const en = root.entry(l).e;
    const n = root.size;
    const g: u32 = en.grid;
    const cs = n / g;
    const frames = g * g;
    const seed = seedOf(en.name);
    const px = 2.0 / @as(f32, @floatFromInt(cs));
    for (0..n) |j| for (0..n) |i| {
        const ci: u32 = @intCast(i / cs);
        const cj: u32 = @intCast(j / cs);
        const x = (@as(f32, @floatFromInt(i % cs)) + 0.5) / @as(f32, @floatFromInt(cs)) * 2 - 1;
        const y = (@as(f32, @floatFromInt(j % cs)) + 0.5) / @as(f32, @floatFromInt(cs)) * 2 - 1;
        const frame = cj * g + ci;
        var v = en.gen(.{
            .x = x,
            .y = y,
            .u = (@as(f32, @floatFromInt(i)) + 0.5) / @as(f32, @floatFromInt(n)),
            .v = (@as(f32, @floatFromInt(j)) + 0.5) / @as(f32, @floatFromInt(n)),
            .t = @as(f32, @floatFromInt(frame)) / @as(f32, @floatFromInt(frames)),
            .frame = frame,
            .frames = frames,
            .px = px,
            .seed = seed,
        });
        // Keep cell borders clear so linear filtering and mips never bleed between frames.
        const ex = if (en.tile_u) 0 else @abs(x);
        if (!en.tile) v[0] *= F.sstep(1.0, 0.93, @max(ex, @abs(y)));
        const o = (j * n + i) * 4;
        for (0..4) |k| out[o + k] = @intFromFloat(F.clamp01(v[k]) * 255 + 0.5);
    };
}

fn down(src: []const u8, dst: []u8, s: u32) void {
    const h = s / 2;
    for (0..h) |y| for (0..h) |x| for (0..4) |k| {
        var sum: u32 = 0;
        for (0..2) |dy| for (0..2) |dx| {
            sum += src[((y * 2 + dy) * s + x * 2 + dx) * 4 + k];
        };
        dst[(y * h + x) * 4 + k] = @intCast((sum + 2) / 4);
    };
}

const Job = struct {
    a: *Atlas,
    next: *std.atomic.Value(u32),
    fn run(j: Job) void {
        while (true) {
            const l = j.next.fetchAdd(1, .monotonic);
            if (l >= j.a.layers) return;
            const base = j.a.data[j.a.offsets[0] + @as(usize, root.size) * root.size * 4 * l ..];
            paint(l, base[0 .. root.size * root.size * 4]);
            var s = root.size;
            for (1..root.mips) |m| {
                const ms: u32 = @intCast(m);
                const src = j.a.layer(l, ms - 1);
                const n = @as(usize, s / 2) * (s / 2) * 4;
                const dst = j.a.data[j.a.offsets[m] + n * l ..][0..n];
                down(src, dst, s);
                s /= 2;
            }
        }
    }
};

/// Paints every layer. `threads` 0 = all cores.
pub fn build(gpa: std.mem.Allocator, threads: usize) !Atlas {
    var a: Atlas = .{ .data = &.{}, .offsets = undefined, .layers = root.count, .ms = 0 };
    var total: usize = 0;
    for (0..root.mips) |m| {
        a.offsets[m] = total;
        const s = Atlas.mipSize(@intCast(m));
        total += @as(usize, s) * s * 4 * a.layers;
    }
    a.data = try gpa.alloc(u8, total);
    const t0 = nowNs();
    var next = std.atomic.Value(u32).init(0);
    const nt = if (threads == 0) @min(std.Thread.getCpuCount() catch 4, 32) else threads;
    var hs: [32]?std.Thread = @splat(null);
    for (0..nt) |i| hs[i] = std.Thread.spawn(.{}, Job.run, .{Job{ .a = &a, .next = &next }}) catch null;
    Job.run(.{ .a = &a, .next = &next });
    for (hs[0..nt]) |h| if (h) |t| t.join();
    a.ms = @as(f32, @floatFromInt(nowNs() - t0)) / 1e6;
    return a;
}

fn nowNs() u64 {
    var ts: std.posix.timespec = undefined;
    if (@import("builtin").os.tag == .windows) return 0;
    _ = std.posix.system.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

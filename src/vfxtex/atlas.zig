const root = @import("root.zig");
const F = @import("field.zig");

pub const Atlas = struct {
    data: []u8,
    offsets: [root.mips]usize,
    layers: u32,
    ms: f32,
    pub fn deinit(a: *Atlas, gpa: F.std.mem.Allocator) void {
        gpa.free(a.data);
    }
    pub fn layer(a: *const Atlas, l: u32, m: u32) []const u8 {
        const s = root.size >> @intCast(m);
        const n = @as(usize, s) * s * 4;
        return a.data[a.offsets[m] + n * l ..][0..n];
    }
};
pub fn paint(l: u32, out: []u8) void {
    const en = for (&root.sets) |*s| {
        if (l >= s.base and l < s.base + s.entries.len) break &s.entries[l - s.base];
    } else unreachable;
    F.paintGrid(root.size, en.grid, en.tile_u, en.tile, F.seedOf(en.name), false, out, en.gen, struct {
        fn f(gen: root.motif.Gen, p: root.motif.P) [4]f32 {
            return gen(p);
        }
    }.f);
}
pub fn build(gpa: F.std.mem.Allocator, threads: usize) !Atlas {
    var a: Atlas = .{ .data = &.{}, .offsets = undefined, .layers = root.count, .ms = 0 };
    a.data = try gpa.alloc(u8, F.mipOffsets(&a.offsets, root.size, a.layers));
    const t0 = nowNs();
    F.runPool(32, threads, a.layers, &a, struct {
        fn f(at: *Atlas, l: u32) void {
            const n0 = @as(usize, root.size) * root.size * 4;
            paint(l, at.data[at.offsets[0] + n0 * l ..][0..n0]);
            F.mipChain(at.data, &at.offsets, l, root.size, root.mips);
        }
    }.f);
    a.ms = @as(f32, @floatFromInt(nowNs() - t0)) / 1e6;
    return a;
}
fn nowNs() u64 {
    if (@import("builtin").os.tag == .windows) return 0;
    var ts: F.std.posix.timespec = undefined;
    _ = F.std.posix.system.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

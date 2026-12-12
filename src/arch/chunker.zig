const std = @import("std");
const math = @import("math");
const assets = @import("../assets.zig");
const mesh_mod = @import("mesh.zig");
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const CadMesh = mesh_mod.CadMesh;

pub const total_chunks = assets.chunks * assets.chunks;

pub fn simToWorld(p: Vec2, y_up: f32) Vec3 {
    return Vec3.init(p.x, y_up, -p.y);
}

pub fn simToXZ(p: Vec2) Vec2 {
    return .{ .x = p.x, .y = -p.y };
}

pub fn chunkIndex(sim_p: Vec2) usize {
    const max_c: f32 = @floatFromInt(assets.chunks - 1);
    const cx: usize = @intFromFloat(std.math.clamp(@floor((sim_p.x + assets.chunk_margin) / assets.chunk_m), 0.0, max_c));
    const cy: usize = @intFromFloat(std.math.clamp(@floor((sim_p.y + assets.chunk_margin) / assets.chunk_m), 0.0, max_c));
    return cy * assets.chunks + cx;
}

pub const ChunkGrid = struct {
    gpa: std.mem.Allocator,
    chunks: [total_chunks]CadMesh,

    pub fn init(gpa: std.mem.Allocator) ChunkGrid {
        var g: ChunkGrid = .{ .gpa = gpa, .chunks = undefined };
        for (&g.chunks) |*cm| cm.* = CadMesh.init(gpa);
        return g;
    }

    pub fn deinit(g: *ChunkGrid) void {
        for (&g.chunks) |*cm| cm.deinit();
    }

    pub fn at(g: *ChunkGrid, sim_p: Vec2) *CadMesh {
        return &g.chunks[chunkIndex(sim_p)];
    }

    pub fn scatterMesh(g: *ChunkGrid, src: *const CadMesh) !void {
        var remap = std.AutoHashMap(u64, u32).init(g.gpa);
        defer remap.deinit();
        try remap.ensureTotalCapacity(@intCast(src.verts.items.len));
        var i: usize = 0;
        while (i + 2 < src.idx.items.len) : (i += 3) {
            const tri = [3]u32{ src.idx.items[i], src.idx.items[i + 1], src.idx.items[i + 2] };
            const v0 = src.verts.items[tri[0]].p;
            const v1 = src.verts.items[tri[1]].p;
            const v2 = src.verts.items[tri[2]].p;
            const ci = chunkIndex(.{ .x = (v0[0] + v1[0] + v2[0]) / 3.0, .y = -(v0[2] + v1[2] + v2[2]) / 3.0 });
            const dst = &g.chunks[ci];
            for (tri) |sv| {
                const gop = try remap.getOrPut((@as(u64, @intCast(ci)) << 32) | @as(u64, sv));
                if (!gop.found_existing) {
                    gop.value_ptr.* = @intCast(dst.verts.items.len);
                    try dst.verts.append(g.gpa, src.verts.items[sv]);
                }
                try dst.idx.append(g.gpa, gop.value_ptr.*);
            }
        }
    }
};

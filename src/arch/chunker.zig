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
    const fx = (sim_p.x + assets.chunk_margin) / assets.chunk_m;
    const fy = (sim_p.y + assets.chunk_margin) / assets.chunk_m;
    const cx: usize = @intFromFloat(std.math.clamp(@floor(fx), 0.0, @as(f32, assets.chunks - 1)));
    const cy: usize = @intFromFloat(std.math.clamp(@floor(fy), 0.0, @as(f32, assets.chunks - 1)));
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
            const v0 = src.verts.items[tri[0]];
            const v1 = src.verts.items[tri[1]];
            const v2 = src.verts.items[tri[2]];
            const cx = (v0.p[0] + v1.p[0] + v2.p[0]) / 3.0;
            const cz = (v0.p[2] + v1.p[2] + v2.p[2]) / 3.0;
            const ci = chunkIndex(.{ .x = cx, .y = -cz });
            const dst = &g.chunks[ci];
            for (tri) |sv| {
                const key: u64 = (@as(u64, @intCast(ci)) << 32) | @as(u64, sv);
                const gop = try remap.getOrPut(key);
                if (!gop.found_existing) {
                    const dv: u32 = @intCast(dst.verts.items.len);
                    try dst.verts.append(g.gpa, src.verts.items[sv]);
                    gop.value_ptr.* = dv;
                }
                try dst.idx.append(g.gpa, gop.value_ptr.*);
            }
        }
    }
};

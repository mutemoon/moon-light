const std = @import("std");
const math = @import("math");
const T = @import("../sim/terrain.zig");
const params = @import("params.zig");
const mesh_mod = @import("mesh.zig");
const contour = @import("contour.zig");
const chunker = @import("chunker.zig");
const bases = @import("bases.zig");
const perimeter = @import("perimeter.zig");
const landmarks = @import("landmarks.zig");
const ruins = @import("ruins.zig");

const Vec2 = math.Vec2;
const CadMesh = mesh_mod.CadMesh;
const ChunkGrid = chunker.ChunkGrid;

pub const dragon_pit = landmarks.dragon_pit;
pub const baron_pit = landmarks.baron_pit;

fn evalWallField(p: Vec2) f32 {
    return T.wall(p);
}

pub fn compile(gpa: std.mem.Allocator, grid: *ChunkGrid, cfg: params.MapArch) !void {
    T.ensure();

    const step = @max(cfg.contour_step_m, 0.35);
    const span_m: f32 = T.size + 4.0;
    const n_cells: usize = @intFromFloat(@ceil(span_m / step));
    var cs = try contour.extract(gpa, .{ .x = -2.0, .y = -2.0 }, n_cells, n_cells, step, cfg.smooth_iters, cfg.simplify_eps_m, evalWallField);
    defer cs.deinit(gpa);

    try bases.buildAll(gpa, grid, cfg);

    var tmp = CadMesh.init(gpa);
    defer tmp.deinit();

    for (cs.loops) |loop| {
        if (loop.area < -1000.0) {
            try perimeter.buildPerimeterRing(gpa, &tmp, loop, cfg);
        } else if (loop.area > 0.85) {
            const is_base = T.built(loop.centroid) > 0.38;
            const is_pit = loop.centroid.dist(dragon_pit) < 12.5 or loop.centroid.dist(baron_pit) < 12.5;
            if (is_base) {
                try bases.buildBaseGateWall(gpa, &tmp, loop, cfg);
            } else {
                try ruins.buildRuinIsland(gpa, &tmp, loop, is_pit, cfg);
            }
        }
    }

    try landmarks.buildAll(&tmp, cfg);

    try grid.scatterMesh(&tmp);
}

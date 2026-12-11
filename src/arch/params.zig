const std = @import("std");

pub const MapArch = struct {
    seed: u32 = 7,

    contour_step_m: f32 = 0.50,
    simplify_eps_m: f32 = 0.26,
    smooth_iters: u32 = 2,

    terrace_tiers: u32 = 5,
    terrace_r_inner: f32 = 7.4,
    terrace_r_outer: f32 = 23.6,
    terrace_curb_h: f32 = 0.14,
    base_wall_h: f32 = 2.75,
    blue_cloister_r: f32 = 7.5,
    blue_cloister_h: f32 = 3.55,
    red_citadel_r: f32 = 8.4,
    red_citadel_h: f32 = 9.4,
    red_citadel_blades: u32 = 9,

    outer_wall_thick: f32 = 2.15,
    outer_wall_h: f32 = 2.45,
    bastion_r: f32 = 3.3,
    bastion_h: f32 = 5.8,
    pipe_breach_radius: f32 = 0.44,
    overpass_enable: bool = true,

    canal_curb_h: f32 = 0.34,
    canal_curb_w: f32 = 0.62,
    bridge_width: f32 = 3.85,
    bridge_deck_t: f32 = 0.32,
    bridge_parapet_h: f32 = 0.48,
    pit_ring_h: f32 = 3.05,
    pit_crane_enable: bool = true,
    pit_crane_h: f32 = 8.4,
    pit_crane_boom: f32 = 8.4,

    ruin_plinth_h: f32 = 0.56,
    ruin_wall_h_min: f32 = 1.55,
    ruin_wall_h_max: f32 = 3.35,
    ruin_core_inset: f32 = 0.88,
    ruin_beam_density: f32 = 0.82,
    ruin_pipe_density: f32 = 0.72,
    ruin_breach_chance: f32 = 0.88,
    ruin_rebar_density: f32 = 0.90,
    ruin_slab_density: f32 = 0.75,
    ruin_cable_density: f32 = 0.82,
    ruin_rubble_density: f32 = 0.85,
};

const embedded_zon = @embedFile("map_arch.zon");

pub fn load(gpa: std.mem.Allocator) MapArch {
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    var diag: std.zon.parse.Diagnostics = undefined;
    return std.zon.parse.fromSlice(MapArch, .{
        .gpa = gpa,
        .arena = arena.allocator(),
        .source = embedded_zon,
        .diagnostics = &diag,
        .ignore_unknown_fields = true,
    }) catch .{};
}

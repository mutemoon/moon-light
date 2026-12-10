//! CPU-side draw lists and the extern structs that mirror shader inputs.
//! Renderer re-exports these, so callers keep using renderer.Scene and friends.
const std = @import("std");
const math = @import("math");
const assets = @import("../assets.zig");
const style = @import("../style.zig");

fn v4(c: style.RGB) [4]f32 {
    return .{ c[0], c[1], c[2], 1 };
}

pub const StyleUniform = extern struct {
    sun_col: [4]f32,
    sky_col: [4]f32,
    bounce_col: [4]f32,
    rim_col: [4]f32,
    moss_lo: [4]f32,
    moss_hi: [4]f32,
    fern_lo: [4]f32,
    litter: [4]f32,
    road_hi: [4]f32,
    road_mid: [4]f32,
    road_lo: [4]f32,
    mark: [4]f32,
};

pub fn defaultStyle() StyleUniform {
    return .{
        .sun_col = v4(style.sun_col),
        .sky_col = v4(style.sky_col),
        .bounce_col = v4(style.bounce_col),
        .rim_col = v4(style.rim_col),
        .moss_lo = v4(style.moss_lo),
        .moss_hi = v4(style.moss_hi),
        .fern_lo = v4(style.fern_lo),
        .litter = v4(style.litter),
        .road_hi = v4(style.road_hi),
        .road_mid = v4(style.road_mid),
        .road_lo = v4(style.road_lo),
        .mark = v4(style.mark),
    };
}

const Mat4 = math.Mat4;
pub const max_lights = 16;
pub const mesh_kinds = assets.count * 2;
/// Fog of war grid: one byte per metre, 255 in sight, 110 seen before, 0 never seen.
pub const fog_side = 148;
pub const Fog = [fog_side * fog_side]u8;

/// tex2 on Decal, Particle and Ribbon (m): second texture layer (-1 none) whose shape multiplies the first, its uv scroll per second, its scale.
pub const Decal = extern struct { rect: [4]f32, color: [4]f32, shape: [4]f32, extra: [4]f32, tex2: [4]f32 = .{ -1, 0, 0, 1 } };
/// Must match decal.frag.
pub const DK = enum(u8) { ring, disc, glow, cone, strip, shock, dial, seam, arc, swirl, scorch, ripple, trail, fissure, arc_band, pie, trapezoid, darkin_ring, vital };
/// tex: procedural texture layer (-1 = analytic `kind`), grid (+16 variants), flow speed, erosion; see shaders/vfxtex.glsl.
pub const Particle = extern struct { pos_size: [4]f32, color: [4]f32, axis: [4]f32, param: [4]f32, tex: [4]f32 = .{ -1, 0, 0, 0 }, tex2: [4]f32 = .{ -1, 0, 0, 1 } };
/// Trail quad: a,b newer edge, c,d older edge; w = age.
/// A trail quad (fx.x < 0) or one cell of a textured 3D shell: fx = (layer, grid, flow, erode), sh = (life, seed, v0, v1), ctr = (centre, rim).
pub const Ribbon = extern struct { a: [4]f32, b: [4]f32, c: [4]f32, d: [4]f32, color: [4]f32, fx: [4]f32 = .{ -1, 0, 0, 0 }, sh: [4]f32 = .{ 0, 0, 0, 1 }, ctr: [4]f32 = .{ 0, 0, 0, 0 }, m: [4]f32 = .{ -1, 0, 0, 1 } };
pub const UiQuad = extern struct { rect: [4]f32, uv: [4]f32, color: [4]f32, border: [4]f32, param: [4]f32 };
/// inst: bone base, all-white (outline checks), frozen, glow boost. team: rgb, crack frequency. hue: rgb, crack amount.
/// hit: world direction toward the blow (x, z), strength, damage type. fade_pal: brush fade, palette base in bones[] (-1 = off).
pub const Skinned = extern struct { inst: [4]f32, team: [4]f32, hue: [4]f32 = .{ 0, 0, 0, 0 }, hit: [4]f32 = .{ 0, 0, 0, 0 }, fade_pal: [2]f32 = .{ 0, -1 } };
pub const FrameUniform = extern struct { view_proj: Mat4, light_proj: Mat4, eye: [4]f32, sun: [4]f32, screen: [4]f32, light_pos: [max_lights][4]f32, light_col: [max_lights][4]f32, style: StyleUniform };

/// CPU-side draw list, rebuilt every frame.
pub const Scene = struct {
    uniform: FrameUniform = undefined,
    decals: std.ArrayList(Decal) = .empty,
    ui: std.ArrayList(UiQuad) = .empty,
    particles: std.ArrayList(Particle) = .empty,
    particles_top: std.ArrayList(Particle) = .empty,
    ribbons: std.ArrayList(Ribbon) = .empty,
    lights: std.ArrayList([2][4]f32) = .empty,
    /// Indexed by asset * 2 + lod.
    skinned: [mesh_kinds]std.ArrayList(Skinned) = @splat(.empty),
    bones: std.ArrayList(Mat4) = .empty,
    /// Ground tiles to draw; `water_tile` and up are water surfaces.
    tiles: std.ArrayList(u32) = .empty,
    /// Fog of war for the viewer's side; null draws the map with no fog.
    fog: ?*const Fog = null,

    pub fn clear(s: *Scene) void {
        s.fog = null;
        s.decals.clearRetainingCapacity();
        s.ui.clearRetainingCapacity();
        s.particles.clearRetainingCapacity();
        s.particles_top.clearRetainingCapacity();
        s.ribbons.clearRetainingCapacity();
        s.lights.clearRetainingCapacity();
        for (&s.skinned) |*k| k.clearRetainingCapacity();
        s.bones.clearRetainingCapacity();
        s.tiles.clearRetainingCapacity();
    }
    pub fn deinit(s: *Scene, gpa: std.mem.Allocator) void {
        s.decals.deinit(gpa);
        s.tiles.deinit(gpa);
        s.ui.deinit(gpa);
        s.particles.deinit(gpa);
        s.particles_top.deinit(gpa);
        s.ribbons.deinit(gpa);
        s.lights.deinit(gpa);
        for (&s.skinned) |*k| k.deinit(gpa);
        s.bones.deinit(gpa);
    }
};

/// Font pixels plus the rows touched since the last upload.
pub const AtlasSource = struct { pixels: []const u8, dirty_lo: *u32, dirty_hi: *u32 };

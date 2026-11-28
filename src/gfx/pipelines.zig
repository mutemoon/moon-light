//! Graphics pipelines for every render pass of the main renderer.
const c = @import("c");
const R = @import("renderer.zig");
const ui_pass = @import("ui_pass.zig");
const vfx_pass = @import("vfx_pass.zig");
const skin_pass = @import("skin_pass.zig");
const vk = @import("vk.zig");
const Renderer = R.Renderer;

pub fn initPipelines(r: *Renderer) !void {
    r.p_ground = try vk.createPipeline(r.dev, r.layout, @embedFile("ground.vert"), @embedFile("ground.frag"), .{ .samples = r.profile.samples });
    r.p_ui = try ui_pass.createPipeline(r.dev, r.layout, r.format.format, @embedFile("ui.vert"), @embedFile("ui.frag"));
    r.vfx = try vfx_pass.createPipelines(r.dev, r.layout, R.hdr_format, R.depth_format, r.profile.samples, .{
        .decal_vs = @embedFile("decal.vert"),
        .decal_fs = @embedFile("decal.frag"),
        .particle_vs = @embedFile("particle.vert"),
        .particle_fs = @embedFile("particle.frag"),
        .ribbon_vs = @embedFile("ribbon.vert"),
        .ribbon_fs = @embedFile("ribbon.frag"),
    });
    r.skin = try skin_pass.createPipelines(r.dev, r.layout, r.format.format, r.profile.samples, r.profile.cull_back, .{
        .skin_vs = @embedFile("skin.vert"),
        .skin_fs = @embedFile("skin.frag"),
        .shadow_vs = @embedFile("skin_shadow.vert"),
        .full_vs = @embedFile("full.vert"),
        .down_fs = @embedFile("down.frag"),
        .up_fs = @embedFile("up.frag"),
        .composite_fs = @embedFile("composite.frag"),
    });
}

//! Shared Vulkan VFX pipelines (decal, ribbon, particle, overlay particle) and draw calls used by the main renderer and look-vfx.
const std = @import("std");
const c = @import("c");
const scene = @import("scene.zig");
const vk = @import("vk.zig");

pub const max_decals: usize = 2048;
pub const max_particles: usize = 8192;
pub const max_ribbons: usize = 8192;
pub const decal_verts: u32 = 12 * 12 * 6;

pub const ParticleCounts = struct { base: usize, top: usize };

pub const Shaders = struct {
    decal_vs: []const u8,
    decal_fs: []const u8,
    particle_vs: []const u8,
    particle_fs: []const u8,
    ribbon_vs: []const u8,
    ribbon_fs: []const u8,
};

pub const Pipelines = struct {
    decal: c.VkPipeline,
    particle: c.VkPipeline,
    particle_top: c.VkPipeline,
    ribbon: c.VkPipeline,

    pub fn deinit(p: Pipelines, dev: c.VkDevice) void {
        c.vkDestroyPipeline(dev, p.decal, null);
        c.vkDestroyPipeline(dev, p.particle, null);
        c.vkDestroyPipeline(dev, p.particle_top, null);
        c.vkDestroyPipeline(dev, p.ribbon, null);
    }
};

pub fn createPipelines(dev: c.VkDevice, layout: c.VkPipelineLayout, color_format: c.VkFormat, depth_format: c.VkFormat, samples: u32, comptime sh: Shaders) !Pipelines {
    var inst: [8]c.VkVertexInputAttributeDescription = undefined;
    for (&inst, 0..) |*a, i| a.* = .{
        .location = @intCast(i),
        .binding = 0,
        .format = c.VK_FORMAT_R32G32B32A32_SFLOAT,
        .offset = @intCast(i * 16),
    };
    const part_desc: vk.PipelineDesc = .{
        .strides = &.{@sizeOf(scene.Particle)},
        .attrs = inst[0..5],
        .strip = true,
        .blend = .premul,
        .samples = samples,
        .color_format = color_format,
        .depth_format = depth_format,
        .depth_write = false,
    };
    var top_desc = part_desc;
    top_desc.depth_test = false;
    return .{
        .decal = try vk.createPipeline(dev, layout, sh.decal_vs, sh.decal_fs, .{
            .strides = &.{@sizeOf(scene.Decal)},
            .attrs = inst[0..4],
            .blend = .premul,
            .samples = samples,
            .color_format = color_format,
            .depth_format = depth_format,
            .depth_write = false,
        }),
        .particle = try vk.createPipeline(dev, layout, sh.particle_vs, sh.particle_fs, part_desc),
        .particle_top = try vk.createPipeline(dev, layout, sh.particle_vs, sh.particle_fs, top_desc),
        .ribbon = try vk.createPipeline(dev, layout, sh.ribbon_vs, sh.ribbon_fs, .{
            .strides = &.{@sizeOf(scene.Ribbon)},
            .attrs = &inst,
            .strip = true,
            .blend = .premul,
            .samples = samples,
            .color_format = color_format,
            .depth_format = depth_format,
            .depth_write = false,
        }),
    };
}

/// Packs depth-tested particles followed by overlay particles into one vertex buffer.
pub fn uploadParticles(dst: [*]u8, s: *const scene.Scene) ParticleCounts {
    const np = @min(s.particles.items.len, max_particles);
    const base_bytes = std.mem.sliceAsBytes(s.particles.items[0..np]);
    @memcpy(dst[0..base_bytes.len], base_bytes);
    const nt = @min(s.particles_top.items.len, max_particles - np);
    const top_bytes = std.mem.sliceAsBytes(s.particles_top.items[0..nt]);
    @memcpy(dst[base_bytes.len..][0..top_bytes.len], top_bytes);
    return .{ .base = np, .top = nt };
}

pub fn draw(cmd: c.VkCommandBuffer, p: Pipelines, decals: c.VkBuffer, nd: usize, ribbons: c.VkBuffer, nr: usize, particles: c.VkBuffer, np: usize, nt: usize) void {
    const zero: c.VkDeviceSize = 0;
    if (nd > 0) {
        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, p.decal);
        c.vkCmdBindVertexBuffers(cmd, 0, 1, &decals, &zero);
        c.vkCmdDraw(cmd, decal_verts, @intCast(nd), 0, 0);
    }
    if (nr > 0) {
        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, p.ribbon);
        c.vkCmdBindVertexBuffers(cmd, 0, 1, &ribbons, &zero);
        c.vkCmdDraw(cmd, 4, @intCast(nr), 0, 0);
    }
    if (np > 0) {
        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, p.particle);
        c.vkCmdBindVertexBuffers(cmd, 0, 1, &particles, &zero);
        c.vkCmdDraw(cmd, 4, @intCast(np), 0, 0);
    }
    if (nt > 0) {
        const off: c.VkDeviceSize = @intCast(np * @sizeOf(scene.Particle));
        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, p.particle_top);
        c.vkCmdBindVertexBuffers(cmd, 0, 1, &particles, &off);
        c.vkCmdDraw(cmd, 4, @intCast(nt), 0, 0);
    }
}

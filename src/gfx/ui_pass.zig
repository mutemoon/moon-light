//! Shared Vulkan UI pipeline and draw call used by both the main renderer and the standalone look-ui tool.
const std = @import("std");
const c = @import("c");
const scene = @import("scene.zig");
const vk = @import("vk.zig");

pub const UiQuad = scene.UiQuad;
pub const max_ui: usize = 8192;

pub fn createPipeline(dev: c.VkDevice, layout: c.VkPipelineLayout, color_format: c.VkFormat, comptime vs_raw: []const u8, comptime fs_raw: []const u8) !c.VkPipeline {
    var attrs: [5]c.VkVertexInputAttributeDescription = undefined;
    for (&attrs, 0..) |*a, i| a.* = .{
        .location = @intCast(i),
        .binding = 0,
        .format = c.VK_FORMAT_R32G32B32A32_SFLOAT,
        .offset = @intCast(i * 16),
    };
    return vk.createPipeline(dev, layout, vs_raw, fs_raw, .{
        .strides = &.{@sizeOf(UiQuad)},
        .attrs = &attrs,
        .strip = true,
        .blend = .alpha,
        .color_format = color_format,
        .depth_format = c.VK_FORMAT_UNDEFINED,
        .depth_test = false,
        .depth_write = false,
    });
}

pub fn draw(cmd: c.VkCommandBuffer, pipe: c.VkPipeline, vbuf: c.VkBuffer, count: usize) void {
    if (count == 0) return;
    const zero: c.VkDeviceSize = 0;
    c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
    c.vkCmdBindVertexBuffers(cmd, 0, 1, &vbuf, &zero);
    c.vkCmdDraw(cmd, 4, @intCast(count), 0, 0);
}

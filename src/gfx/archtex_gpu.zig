const std = @import("std");
const c = @import("c");
const vk = @import("vk.zig");
const trim = @import("../matgen/trim.zig");

pub const binding: u32 = 7;

pub const Gpu = struct {
    img: c.VkImage,
    mem: c.VkDeviceMemory,
    view: c.VkImageView,
    sampler: c.VkSampler,
    staging: ?vk.Buffer,
    offsets: [trim.mips]usize,

    pub fn init(gpa: std.mem.Allocator, dev: c.VkDevice, mp: c.VkPhysicalDeviceMemoryProperties, max_aniso: f32) !Gpu {
        var at = try trim.build(gpa);
        defer at.deinit(gpa);
        var g: Gpu = undefined;
        const fmt = c.VK_FORMAT_R8G8B8A8_UNORM;
        const ci: c.VkImageCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
            .imageType = c.VK_IMAGE_TYPE_2D,
            .format = fmt,
            .extent = .{ .width = trim.size, .height = trim.size, .depth = 1 },
            .mipLevels = trim.mips,
            .arrayLayers = trim.layers,
            .samples = c.VK_SAMPLE_COUNT_1_BIT,
            .tiling = c.VK_IMAGE_TILING_OPTIMAL,
            .usage = c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT,
        };
        try vk.check(c.vkCreateImage(dev, &ci, null, &g.img));
        var req: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(dev, g.img, &req);
        const ai: c.VkMemoryAllocateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
            .allocationSize = req.size,
            .memoryTypeIndex = try vk.memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT),
        };
        try vk.check(c.vkAllocateMemory(dev, &ai, null, &g.mem));
        try vk.check(c.vkBindImageMemory(dev, g.img, g.mem, 0));
        const vi: c.VkImageViewCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
            .image = g.img,
            .viewType = c.VK_IMAGE_VIEW_TYPE_2D_ARRAY,
            .format = fmt,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .levelCount = trim.mips, .layerCount = trim.layers },
        };
        try vk.check(c.vkCreateImageView(dev, &vi, null, &g.view));
        const si: c.VkSamplerCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
            .magFilter = c.VK_FILTER_LINEAR,
            .minFilter = c.VK_FILTER_LINEAR,
            .mipmapMode = c.VK_SAMPLER_MIPMAP_MODE_LINEAR,
            .addressModeU = c.VK_SAMPLER_ADDRESS_MODE_REPEAT,
            .addressModeV = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .addressModeW = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .mipLodBias = -0.40,
            .anisotropyEnable = if (max_aniso >= 2.0) c.VK_TRUE else c.VK_FALSE,
            .maxAnisotropy = if (max_aniso >= 2.0) max_aniso else 1.0,
            .maxLod = @floatFromInt(trim.mips),
        };
        try vk.check(c.vkCreateSampler(dev, &si, null, &g.sampler));
        const st = try vk.createBuffer(dev, mp, at.data.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        @memcpy(st.ptr[0..at.data.len], at.data);
        g.staging = st;
        g.offsets = at.offsets;
        return g;
    }

    pub fn record(g: *const Gpu, cmd: c.VkCommandBuffer) void {
        const st = g.staging orelse return;
        const b0: c.VkImageMemoryBarrier2 = .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
            .srcStageMask = c.VK_PIPELINE_STAGE_2_TOP_OF_PIPE_BIT,
            .srcAccessMask = 0,
            .dstStageMask = c.VK_PIPELINE_STAGE_2_TRANSFER_BIT,
            .dstAccessMask = c.VK_ACCESS_2_TRANSFER_WRITE_BIT,
            .oldLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
            .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
            .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
            .image = g.img,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .levelCount = trim.mips, .layerCount = trim.layers },
        };
        c.vkCmdPipelineBarrier2(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_DEPENDENCY_INFO, .imageMemoryBarrierCount = 1, .pImageMemoryBarriers = &b0 });
        var regs: [trim.mips]c.VkBufferImageCopy = undefined;
        for (&regs, 0..) |*r, m| {
            const s = trim.size >> @intCast(m);
            r.* = .{
                .bufferOffset = g.offsets[m],
                .imageSubresource = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .mipLevel = @intCast(m), .layerCount = trim.layers },
                .imageExtent = .{ .width = s, .height = s, .depth = 1 },
            };
        }
        c.vkCmdCopyBufferToImage(cmd, st.buf, g.img, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, regs.len, &regs);
        const b1: c.VkImageMemoryBarrier2 = .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
            .srcStageMask = c.VK_PIPELINE_STAGE_2_TRANSFER_BIT,
            .srcAccessMask = c.VK_ACCESS_2_TRANSFER_WRITE_BIT,
            .dstStageMask = c.VK_PIPELINE_STAGE_2_FRAGMENT_SHADER_BIT,
            .dstAccessMask = c.VK_ACCESS_2_SHADER_READ_BIT,
            .oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
            .newLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
            .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
            .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
            .image = g.img,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .levelCount = trim.mips, .layerCount = trim.layers },
        };
        c.vkCmdPipelineBarrier2(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_DEPENDENCY_INFO, .imageMemoryBarrierCount = 1, .pImageMemoryBarriers = &b1 });
    }

    pub fn dropStaging(g: *Gpu, dev: c.VkDevice) void {
        if (g.staging) |st| vk.destroyBuffer(dev, st);
        g.staging = null;
    }

    pub fn deinit(g: *Gpu, dev: c.VkDevice) void {
        g.dropStaging(dev);
        c.vkDestroySampler(dev, g.sampler, null);
        c.vkDestroyImageView(dev, g.view, null);
        c.vkDestroyImage(dev, g.img, null);
        c.vkFreeMemory(dev, g.mem, null);
    }

    pub fn info(g: *const Gpu) c.VkDescriptorImageInfo {
        return .{ .sampler = g.sampler, .imageView = g.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
    }
};

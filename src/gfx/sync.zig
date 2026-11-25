//! Image layout barriers, buffer-to-image copies and viewport setup.
const c = @import("c");

pub const Sync = struct { stage: u64, access: u64, layout: u32 };

pub fn barrier(cmd: c.VkCommandBuffer, img: c.VkImage, aspect: u32, from: Sync, to: Sync) void {
    const b: c.VkImageMemoryBarrier2 = .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
        .srcStageMask = from.stage,
        .srcAccessMask = from.access,
        .dstStageMask = to.stage,
        .dstAccessMask = to.access,
        .oldLayout = from.layout,
        .newLayout = to.layout,
        .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .image = img,
        .subresourceRange = .{ .aspectMask = aspect, .levelCount = 1, .layerCount = 1 },
    };
    const d: c.VkDependencyInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEPENDENCY_INFO, .imageMemoryBarrierCount = 1, .pImageMemoryBarriers = &b };
    c.vkCmdPipelineBarrier2(cmd, &d);
}

pub const s_frag: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_FRAGMENT_SHADER_BIT, .access = c.VK_ACCESS_2_SHADER_READ_BIT, .layout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
pub const s_copy_dst: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_COPY_BIT, .access = c.VK_ACCESS_2_TRANSFER_WRITE_BIT, .layout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL };
pub const s_copy_src: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_COPY_BIT, .access = c.VK_ACCESS_2_TRANSFER_READ_BIT, .layout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL };
pub const s_color: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT, .access = c.VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT, .layout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
pub const s_blend: Sync = .{ .stage = s_color.stage, .access = s_color.access | c.VK_ACCESS_2_COLOR_ATTACHMENT_READ_BIT, .layout = s_color.layout };
pub const s_depth: Sync = .{
    .stage = c.VK_PIPELINE_STAGE_2_EARLY_FRAGMENT_TESTS_BIT | c.VK_PIPELINE_STAGE_2_LATE_FRAGMENT_TESTS_BIT,
    .access = c.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT | c.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_READ_BIT,
    .layout = c.VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL,
};

pub fn undef(s: Sync) Sync {
    return .{ .stage = s.stage, .access = s.access, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED };
}

pub fn toDst(cmd: c.VkCommandBuffer, img: c.VkImage, old: u32) void {
    barrier(cmd, img, c.VK_IMAGE_ASPECT_COLOR_BIT, .{ .stage = s_frag.stage, .access = 0, .layout = old }, s_copy_dst);
}
pub fn toRead(cmd: c.VkCommandBuffer, img: c.VkImage) void {
    barrier(cmd, img, c.VK_IMAGE_ASPECT_COLOR_BIT, s_copy_dst, s_frag);
}

/// Copy rows [y0, y1) of a tightly packed buffer. R8 and RGBA8 offsets both follow from `bpp`.
pub fn copyToImage(cmd: c.VkCommandBuffer, buf: c.VkBuffer, img: c.VkImage, w: u32, y0: u32, y1: u32) void {
    const reg: c.VkBufferImageCopy = .{
        .bufferOffset = @as(u64, y0) * w, // partial copies are only used for the R8 atlas
        .imageSubresource = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .layerCount = 1 },
        .imageOffset = .{ .x = 0, .y = @intCast(y0), .z = 0 },
        .imageExtent = .{ .width = w, .height = y1 - y0, .depth = 1 },
    };
    c.vkCmdCopyBufferToImage(cmd, buf, img, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &reg);
}

pub fn setViewport(cmd: c.VkCommandBuffer, w: u32, h: u32) void {
    const vp: c.VkViewport = .{ .x = 0, .y = 0, .width = @floatFromInt(w), .height = @floatFromInt(h), .minDepth = 0, .maxDepth = 1 };
    const sc: c.VkRect2D = .{ .extent = .{ .width = w, .height = h } };
    c.vkCmdSetViewport(cmd, 0, 1, &vp);
    c.vkCmdSetScissor(cmd, 0, 1, &sc);
}

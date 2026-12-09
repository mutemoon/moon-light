//! Uploads the procedural effect textures (src/vfxtex) as one mipmapped 2D array: set 0, binding 6 everywhere.
const std = @import("std");
const c = @import("c");
const vk = @import("vk.zig");
const vt = @import("../vfxtex/root.zig");
const rt = vt.runtime;

pub const binding: u32 = 6;

pub const Gpu = struct {
    img: c.VkImage,
    mem: c.VkDeviceMemory,
    view: c.VkImageView,
    sampler: c.VkSampler,
    staging: ?vk.Buffer,
    dyn_staging: vk.Buffer,
    static_layers: u32,
    layers: u32,
    ms: f32,
    offsets: [vt.mips]usize,
    dyn_offsets: [vt.mips]usize,
    dyn_slot_bytes: usize,

    /// Paints every static texture and prepares staging buffers for static + dynamic 16-slot hero uploads.
    pub fn init(gpa: std.mem.Allocator, dev: c.VkDevice, mp: c.VkPhysicalDeviceMemoryProperties) !Gpu {
        var at = try vt.atlas.build(gpa, 0);
        defer at.deinit(gpa);
        var g: Gpu = undefined;
        g.static_layers = at.layers;
        g.layers = rt.total_layers;
        g.ms = at.ms;
        const fmt = c.VK_FORMAT_R8G8B8A8_UNORM;
        const ci: c.VkImageCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, .imageType = c.VK_IMAGE_TYPE_2D, .format = fmt, .extent = .{ .width = vt.size, .height = vt.size, .depth = 1 }, .mipLevels = vt.mips, .arrayLayers = g.layers, .samples = c.VK_SAMPLE_COUNT_1_BIT, .tiling = c.VK_IMAGE_TILING_OPTIMAL, .usage = c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT };
        try vk.check(c.vkCreateImage(dev, &ci, null, &g.img));
        var req: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(dev, g.img, &req);
        const ai: c.VkMemoryAllocateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = req.size, .memoryTypeIndex = try vk.memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) };
        try vk.check(c.vkAllocateMemory(dev, &ai, null, &g.mem));
        try vk.check(c.vkBindImageMemory(dev, g.img, g.mem, 0));
        const vi: c.VkImageViewCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = g.img, .viewType = c.VK_IMAGE_VIEW_TYPE_2D_ARRAY, .format = fmt, .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .levelCount = vt.mips, .layerCount = g.layers } };
        try vk.check(c.vkCreateImageView(dev, &vi, null, &g.view));
        const si: c.VkSamplerCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
            .magFilter = c.VK_FILTER_LINEAR,
            .minFilter = c.VK_FILTER_LINEAR,
            .mipmapMode = c.VK_SAMPLER_MIPMAP_MODE_LINEAR,
            .addressModeU = c.VK_SAMPLER_ADDRESS_MODE_REPEAT,
            .addressModeV = c.VK_SAMPLER_ADDRESS_MODE_REPEAT,
            .addressModeW = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .maxLod = @floatFromInt(vt.mips),
        };
        try vk.check(c.vkCreateSampler(dev, &si, null, &g.sampler));
        const st = try vk.createBuffer(dev, mp, at.data.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        @memcpy(st.ptr[0..at.data.len], at.data);
        g.staging = st;
        g.offsets = at.offsets;
        const dyn_len = rt.slotMipOffsets(&g.dyn_offsets);
        g.dyn_slot_bytes = dyn_len;
        g.dyn_staging = try vk.createBuffer(dev, mp, dyn_len * rt.dyn_slots, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        return g;
    }
    fn layoutRange(cmd: c.VkCommandBuffer, img: c.VkImage, base_layer: u32, layers: u32, old: u32, new: u32, src_stage: u64, dst_stage: u64, src_access: u64, dst_access: u64) void {
        const b: c.VkImageMemoryBarrier2 = .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
            .srcStageMask = src_stage,
            .srcAccessMask = src_access,
            .dstStageMask = dst_stage,
            .dstAccessMask = dst_access,
            .oldLayout = old,
            .newLayout = new,
            .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
            .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
            .image = img,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .levelCount = vt.mips, .baseArrayLayer = base_layer, .layerCount = layers },
        };
        const d: c.VkDependencyInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEPENDENCY_INFO, .imageMemoryBarrierCount = 1, .pImageMemoryBarriers = &b };
        c.vkCmdPipelineBarrier2(cmd, &d);
    }

    /// Copies static layers, clears dynamic slots, and leaves the whole array shader-readable.
    pub fn record(g: *const Gpu, cmd: c.VkCommandBuffer) void {
        const st = g.staging orelse return;
        layoutRange(cmd, g.img, 0, g.layers, c.VK_IMAGE_LAYOUT_UNDEFINED, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, c.VK_PIPELINE_STAGE_2_TOP_OF_PIPE_BIT, c.VK_PIPELINE_STAGE_2_TRANSFER_BIT, 0, c.VK_ACCESS_2_TRANSFER_WRITE_BIT);
        var regs: [vt.mips]c.VkBufferImageCopy = undefined;
        for (&regs, 0..) |*r, m| {
            const s = vt.size >> @intCast(m);
            r.* = .{
                .bufferOffset = g.offsets[m],
                .imageSubresource = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .mipLevel = @intCast(m), .layerCount = g.static_layers },
                .imageExtent = .{ .width = s, .height = s, .depth = 1 },
            };
        }
        c.vkCmdCopyBufferToImage(cmd, st.buf, g.img, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, regs.len, &regs);
        const zero: c.VkClearColorValue = .{ .float32 = .{ 0, 0, 0, 0 } };
        const dyn_rng: c.VkImageSubresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .levelCount = vt.mips, .baseArrayLayer = g.static_layers, .layerCount = g.layers - g.static_layers };
        c.vkCmdClearColorImage(cmd, g.img, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, &zero, 1, &dyn_rng);
        layoutRange(cmd, g.img, 0, g.layers, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, c.VK_PIPELINE_STAGE_2_TRANSFER_BIT, c.VK_PIPELINE_STAGE_2_ALL_GRAPHICS_BIT, c.VK_ACCESS_2_TRANSFER_WRITE_BIT, c.VK_ACCESS_2_SHADER_READ_BIT);
    }
    /// Uploads one 16-layer hero slot (all mips) into `[dyn_base + slot*16 .. +16]`.
    pub fn recordSlotUpload(g: *const Gpu, cmd: c.VkCommandBuffer, slot_idx: u32, mips_bytes: []const u8) void {
        const base = g.static_layers + slot_idx * rt.max_per_hero;
        const slot_off = @as(usize, slot_idx) * g.dyn_slot_bytes;
        @memcpy(g.dyn_staging.ptr[slot_off .. slot_off + mips_bytes.len], mips_bytes);
        layoutRange(cmd, g.img, base, rt.max_per_hero, c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, c.VK_PIPELINE_STAGE_2_ALL_GRAPHICS_BIT, c.VK_PIPELINE_STAGE_2_TRANSFER_BIT, c.VK_ACCESS_2_SHADER_READ_BIT, c.VK_ACCESS_2_TRANSFER_WRITE_BIT);
        var regs: [vt.mips]c.VkBufferImageCopy = undefined;
        for (&regs, 0..) |*r, m| {
            const s = vt.size >> @intCast(m);
            r.* = .{
                .bufferOffset = slot_off + g.dyn_offsets[m],
                .imageSubresource = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .mipLevel = @intCast(m), .baseArrayLayer = base, .layerCount = rt.max_per_hero },
                .imageExtent = .{ .width = s, .height = s, .depth = 1 },
            };
        }
        c.vkCmdCopyBufferToImage(cmd, g.dyn_staging.buf, g.img, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, regs.len, &regs);
        layoutRange(cmd, g.img, base, rt.max_per_hero, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, c.VK_PIPELINE_STAGE_2_TRANSFER_BIT, c.VK_PIPELINE_STAGE_2_ALL_GRAPHICS_BIT, c.VK_ACCESS_2_TRANSFER_WRITE_BIT, c.VK_ACCESS_2_SHADER_READ_BIT);
    }
    /// After the upload has finished on the GPU.
    pub fn dropStaging(g: *Gpu, dev: c.VkDevice) void {
        if (g.staging) |st| vk.destroyBuffer(dev, st);
        g.staging = null;
    }
    pub fn deinit(g: *Gpu, dev: c.VkDevice) void {
        g.dropStaging(dev);
        vk.destroyBuffer(dev, g.dyn_staging);
        c.vkDestroySampler(dev, g.sampler, null);
        c.vkDestroyImageView(dev, g.view, null);
        c.vkDestroyImage(dev, g.img, null);
        c.vkFreeMemory(dev, g.mem, null);
    }
    pub fn info(g: *const Gpu) c.VkDescriptorImageInfo {
        return .{ .sampler = g.sampler, .imageView = g.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
    }
    /// A write for binding 6 of `set`, pointing at `ii` (must outlive the update call).
    pub fn write(set: c.VkDescriptorSet, ii: *const c.VkDescriptorImageInfo) c.VkWriteDescriptorSet {
        return .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = set, .dstBinding = binding, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = ii };
    }
    pub fn layoutBinding() c.VkDescriptorSetLayoutBinding {
        return .{ .binding = binding, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT };
    }
};

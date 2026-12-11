const c = @import("c");
const assets = @import("../assets.zig");
const sk = @import("../skeleton.zig");
const profile_mod = @import("profile.zig");
const scene = @import("scene.zig");
const sync = @import("sync.zig");
const vk = @import("vk.zig");

pub const max_skinned: usize = 4096;
pub const max_bones: usize = 16384;
pub const bloom_levels: usize = profile_mod.max_bloom_levels;
pub const hdr_format: c.VkFormat = c.VK_FORMAT_R16G16B16A16_SFLOAT;
pub const depth_format: c.VkFormat = c.VK_FORMAT_D32_SFLOAT;

pub const Shaders = struct {
    skin_vs: []const u8,
    skin_fs: []const u8,
    shadow_vs: []const u8,
    full_vs: []const u8,
    down_fs: []const u8,
    up_fs: []const u8,
    composite_fs: []const u8,
};

pub const Pipelines = struct {
    skin: c.VkPipeline,
    shadow: c.VkPipeline,
    down: c.VkPipeline,
    up: c.VkPipeline,
    composite: c.VkPipeline,

    pub fn deinit(p: Pipelines, dev: c.VkDevice) void {
        inline for (.{ p.skin, p.shadow, p.down, p.up, p.composite }) |x| c.vkDestroyPipeline(dev, x, null);
    }
};

pub fn createPipelines(dev: c.VkDevice, layout: c.VkPipelineLayout, out_format: c.VkFormat, samples: u32, cull_back: bool, comptime sh: Shaders) !Pipelines {
    const v3 = c.VK_FORMAT_R32G32B32_SFLOAT;
    const v4 = c.VK_FORMAT_R32G32B32A32_SFLOAT;
    const un = c.VK_FORMAT_R8G8B8A8_UNORM;
    const skin_attrs = [_]c.VkVertexInputAttributeDescription{
        .{ .location = 0, .binding = 0, .format = v3, .offset = 0 },
        .{ .location = 4, .binding = 0, .format = c.VK_FORMAT_R8G8B8A8_UINT, .offset = 32 },
        .{ .location = 5, .binding = 0, .format = un, .offset = 36 },
        .{ .location = 6, .binding = 1, .format = v4, .offset = 0 },
        .{ .location = 1, .binding = 0, .format = c.VK_FORMAT_R16G16_SNORM, .offset = 12 },
        .{ .location = 11, .binding = 0, .format = c.VK_FORMAT_R16G16_SFLOAT, .offset = 16 },
        .{ .location = 12, .binding = 0, .format = c.VK_FORMAT_R8G8B8A8_SNORM, .offset = 20 },
        .{ .location = 2, .binding = 0, .format = un, .offset = 24 },
        .{ .location = 3, .binding = 0, .format = un, .offset = 28 },
        .{ .location = 7, .binding = 1, .format = v4, .offset = 16 },
        .{ .location = 8, .binding = 1, .format = v4, .offset = 32 },
        .{ .location = 9, .binding = 1, .format = v4, .offset = 48 },
        .{ .location = 10, .binding = 1, .format = c.VK_FORMAT_R32G32_SFLOAT, .offset = 64 },
    };
    const sstr = [_]u32{ @sizeOf(sk.Vertex), @sizeOf(scene.Skinned) };
    const fs: vk.PipelineDesc = .{ .depth_format = c.VK_FORMAT_UNDEFINED, .depth_test = false, .depth_write = false };
    var up = fs;
    up.blend = .add;
    var cp = fs;
    cp.color_format = out_format;
    return .{
        .skin = try vk.createPipeline(dev, layout, sh.skin_vs, sh.skin_fs, .{
            .strides = &sstr,
            .per_vertex = true,
            .attrs = &skin_attrs,
            .samples = samples,
            .color_format = hdr_format,
            .depth_format = depth_format,
            .cull_back = cull_back,
        }),
        .shadow = try vk.createPipeline(dev, layout, sh.shadow_vs, null, .{
            .strides = &sstr,
            .per_vertex = true,
            .attrs = skin_attrs[0..4],
            .color_format = hdr_format,
            .depth_format = depth_format,
            .shadow = true,
            .cull_back = cull_back,
        }),
        .down = try vk.createPipeline(dev, layout, sh.full_vs, sh.down_fs, fs),
        .up = try vk.createPipeline(dev, layout, sh.full_vs, sh.up_fs, up),
        .composite = try vk.createPipeline(dev, layout, sh.full_vs, sh.composite_fs, cp),
    };
}

pub fn drawSkinned(cmd: c.VkCommandBuffer, pipe: c.VkPipeline, geo: c.VkBuffer, index_off: u64, skinned_buf: c.VkBuffer, heads: []const sk.Header, s: *const scene.Scene, force_lod: bool) void {
    c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
    const bufs = [_]c.VkBuffer{ geo, skinned_buf };
    const offs = [_]c.VkDeviceSize{ 0, 0 };
    c.vkCmdBindVertexBuffers(cmd, 0, 2, &bufs, &offs);
    c.vkCmdBindIndexBuffer(cmd, geo, index_off, c.VK_INDEX_TYPE_UINT32);
    var first: u32 = 0;
    for (s.skinned[0..@min(s.skinned.len, heads.len)], 0..) |list, i| {
        const n: u32 = @intCast(list.items.len);
        if (n == 0) continue;
        const h = heads[if (force_lod) i | 1 else i];
        const shade = !force_lod or i / 2 >= assets.named or !assets.small(@enumFromInt(i / 2));
        if (shade) {
            const inst_off: c.VkDeviceSize = @as(c.VkDeviceSize, first) * @sizeOf(scene.Skinned);
            c.vkCmdBindVertexBuffers(cmd, 1, 1, &skinned_buf, &inst_off);
            c.vkCmdDrawIndexed(cmd, h.index_count, n, h.first_index, 0, 0);
        }
        first += n;
    }
}

pub fn drawMesh(cmd: c.VkCommandBuffer, pipe: c.VkPipeline, geo: c.VkBuffer, index_off: u64, skinned_buf: c.VkBuffer, inst_off: c.VkDeviceSize, h: sk.Header, count: u32) void {
    if (count == 0) return;
    c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
    const bufs = [_]c.VkBuffer{ geo, skinned_buf };
    const offs = [_]c.VkDeviceSize{ 0, inst_off };
    c.vkCmdBindVertexBuffers(cmd, 0, 2, &bufs, &offs);
    c.vkCmdBindIndexBuffer(cmd, geo, index_off, c.VK_INDEX_TYPE_UINT32);
    c.vkCmdDrawIndexed(cmd, h.index_count, count, h.first_index, 0, 0);
}

pub fn bloomExtent(e: c.VkExtent2D, i: usize) c.VkExtent2D {
    const s: u5 = @intCast(i + 1);
    return .{ .width = @max(1, e.width >> s), .height = @max(1, e.height >> s) };
}

pub fn updatePostSets(dev: c.VkDevice, smp: c.VkSampler, hdr: vk.Image, bloom: []const vk.Image, post_sets: []const c.VkDescriptorSet) void {
    for (post_sets, 0..) |set, i| {
        const a = if (i == 0 or i == bloom_levels + 1) hdr.view else bloom[i - 1].view;
        const b = if (i == bloom_levels + 1) bloom[0].view else a;
        const ro = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
        const ii = [_]c.VkDescriptorImageInfo{ .{ .sampler = smp, .imageView = a, .imageLayout = ro }, .{ .sampler = smp, .imageView = b, .imageLayout = ro } };
        const ws: c.VkWriteDescriptorSet = .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = set, .dstBinding = 0, .descriptorCount = 2, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &ii };
        c.vkUpdateDescriptorSets(dev, 1, &ws, 0, null);
    }
}

pub fn fullscreen(cmd: c.VkCommandBuffer, pipe: c.VkPipeline, layout: c.VkPipelineLayout, view: c.VkImageView, ext: c.VkExtent2D, load: bool, post_set: c.VkDescriptorSet, mode: f32) void {
    const ca: c.VkRenderingAttachmentInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
        .imageView = view,
        .imageLayout = sync.s_color.layout,
        .loadOp = if (load) c.VK_ATTACHMENT_LOAD_OP_LOAD else c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
        .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
    };
    const ri: c.VkRenderingInfo = .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO, .renderArea = .{ .extent = ext }, .layerCount = 1, .colorAttachmentCount = 1, .pColorAttachments = &ca };
    c.vkCmdBeginRendering(cmd, &ri);
    sync.setViewport(cmd, ext.width, ext.height);
    c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
    c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, layout, 1, 1, &post_set, 0, null);
    c.vkCmdPushConstants(cmd, layout, c.VK_SHADER_STAGE_FRAGMENT_BIT, 0, 4, &mode);
    c.vkCmdDraw(cmd, 3, 1, 0, 0);
}

pub fn drawBloom(cmd: c.VkCommandBuffer, p: Pipelines, layout: c.VkPipelineLayout, post_sets: []const c.VkDescriptorSet, hdr: vk.Image, bloom: []const vk.Image, levels: usize, se: c.VkExtent2D) void {
    const col = c.VK_IMAGE_ASPECT_COLOR_BIT;
    sync.barrier(cmd, hdr.img, col, sync.s_color, sync.s_frag);
    for (0..levels) |i| {
        sync.barrier(cmd, bloom[i].img, col, .{ .stage = sync.s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, sync.s_color);
        fullscreen(cmd, p.down, layout, bloom[i].view, bloomExtent(se, i), false, post_sets[i], if (i == 0) 1 else 0);
        c.vkCmdEndRendering(cmd);
        sync.barrier(cmd, bloom[i].img, col, sync.s_color, sync.s_frag);
    }
    var lvl: usize = levels - 1;
    while (lvl > 0) : (lvl -= 1) {
        sync.barrier(cmd, bloom[lvl - 1].img, col, sync.s_frag, sync.s_blend);
        fullscreen(cmd, p.up, layout, bloom[lvl - 1].view, bloomExtent(se, lvl - 1), true, post_sets[lvl + 1], 0);
        c.vkCmdEndRendering(cmd);
        sync.barrier(cmd, bloom[lvl - 1].img, col, sync.s_blend, sync.s_frag);
    }
}

pub fn beginComposite(cmd: c.VkCommandBuffer, pipe: c.VkPipeline, layout: c.VkPipelineLayout, post_set: c.VkDescriptorSet, out_view: c.VkImageView, ext: c.VkExtent2D) void {
    fullscreen(cmd, pipe, layout, out_view, ext, false, post_set, 0);
}

const std = @import("std");
const c = @import("c");
const ui_kit = @import("ui_kit");
const stage3d = @import("stage3d.zig");

const vk = ui_kit.vk;
const sync = ui_kit.sync;
const scene_mod = ui_kit.scene;
const text_mod = ui_kit.text;
const ui_mod = ui_kit.ui;
const ui_pass = ui_kit.ui_pass;

pub const UiOverlay = struct {
    gpa: std.mem.Allocator,
    dev: c.VkDevice,
    font: text_mod.Font,
    sc: scene_mod.Scene = .{},
    dsl: c.VkDescriptorSetLayout,
    layout: c.VkPipelineLayout,
    pipe: c.VkPipeline,
    smp: c.VkSampler,
    dummy: vk.Image,
    font_im: vk.Image,
    ubo: vk.Buffer,
    vbuf: vk.Buffer,
    dum_st: vk.Buffer,
    font_st: vk.Buffer,
    dpool: c.VkDescriptorPool,
    dset: c.VkDescriptorSet,
    images_ready: bool = false,
    vfxtex: ui_kit.vfxtex_gpu.Gpu,

    pub fn init(gpa: std.mem.Allocator, dev: c.VkDevice, mp: c.VkPhysicalDeviceMemoryProperties, color_format: c.VkFormat) !UiOverlay {
        var font = try text_mod.Font.init(gpa);
        errdefer font.deinit();
        var vfxtex = try ui_kit.vfxtex_gpu.Gpu.init(gpa, dev, mp);
        errdefer vfxtex.deinit(dev);

        var bindings: [6]c.VkDescriptorSetLayoutBinding = undefined;
        bindings[0] = .{ .binding = 0, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_ALL_GRAPHICS };
        for ([3]u32{ 1, 2, 3 }, 1..) |b, i| bindings[i] = .{ .binding = b, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT };
        bindings[4] = .{ .binding = 5, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT };
        bindings[5] = ui_kit.vfxtex_gpu.Gpu.layoutBinding();
        const ps = [_]c.VkDescriptorPoolSize{ .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1 }, .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 5 } };
        const ds = try stage3d.createDescSetup(dev, &bindings, 1, &ps, 0, 0);
        const pipe = try ui_pass.createPipeline(dev, ds.layout, color_format, @embedFile("ui.vert"), @embedFile("ui.frag"));

        var smp: c.VkSampler = undefined;
        try vk.check(c.vkCreateSampler(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, .magFilter = c.VK_FILTER_LINEAR, .minFilter = c.VK_FILTER_LINEAR }, null, &smp));

        const col = c.VK_IMAGE_ASPECT_COLOR_BIT;
        const dummy = try vk.createImage(dev, mp, 1, 1, c.VK_FORMAT_R8G8B8A8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col);
        const font_im = try vk.createImage(dev, mp, text_mod.atlas_size, text_mod.atlas_size, c.VK_FORMAT_R8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col);
        const ubo = try vk.createBuffer(dev, mp, @sizeOf(scene_mod.FrameUniform), c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
        const vbuf = try vk.createBuffer(dev, mp, @sizeOf(ui_pass.UiQuad) * ui_pass.max_ui, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        const dum_st = try vk.createBuffer(dev, mp, 4, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        @memset(dum_st.ptr[0..4], 0);
        const font_st = try vk.createBuffer(dev, mp, font.pixels.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        @memset(font_st.ptr[0..font.pixels.len], 0);

        var dset: c.VkDescriptorSet = undefined;
        try vk.check(c.vkAllocateDescriptorSets(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = ds.dpool, .descriptorSetCount = 1, .pSetLayouts = &ds.dsl }, &dset));

        const bi: c.VkDescriptorBufferInfo = .{ .buffer = ubo.buf, .range = @sizeOf(scene_mod.FrameUniform) };
        const di: c.VkDescriptorImageInfo = .{ .sampler = smp, .imageView = dummy.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
        const fi: c.VkDescriptorImageInfo = .{ .sampler = smp, .imageView = font_im.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
        const vti = vfxtex.info();
        var ws: [6]c.VkWriteDescriptorSet = undefined;
        ws[0] = ui_kit.vfxtex_gpu.Gpu.write(dset, &vti);
        ws[1] = .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 0, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .pBufferInfo = &bi };
        for ([4]struct { b: u32, info: *const c.VkDescriptorImageInfo }{ .{ .b = 1, .info = &di }, .{ .b = 2, .info = &di }, .{ .b = 3, .info = &fi }, .{ .b = 5, .info = &di } }, 2..) |ib, idx| {
            ws[idx] = .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = ib.b, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = ib.info };
        }
        c.vkUpdateDescriptorSets(dev, ws.len, &ws, 0, null);

        return .{ .gpa = gpa, .dev = dev, .font = font, .dsl = ds.dsl, .layout = ds.layout, .pipe = pipe, .smp = smp, .dummy = dummy, .font_im = font_im, .ubo = ubo, .vbuf = vbuf, .dum_st = dum_st, .font_st = font_st, .dpool = ds.dpool, .dset = dset, .vfxtex = vfxtex };
    }

    pub fn deinit(self: *UiOverlay) void {
        self.vfxtex.deinit(self.dev);
        c.vkDestroyDescriptorPool(self.dev, self.dpool, null);
        for ([4]vk.Buffer{ self.font_st, self.dum_st, self.vbuf, self.ubo }) |b| vk.destroyBuffer(self.dev, b);
        for ([2]vk.Image{ self.font_im, self.dummy }) |im| vk.destroyImage(self.dev, im);
        c.vkDestroySampler(self.dev, self.smp, null);
        c.vkDestroyPipeline(self.dev, self.pipe, null);
        c.vkDestroyPipelineLayout(self.dev, self.layout, null);
        c.vkDestroyDescriptorSetLayout(self.dev, self.dsl, null);
        self.sc.deinit(self.gpa);
        self.font.deinit();
    }

    pub fn beginFrame(self: *UiOverlay, fb_w: u32, fb_h: u32, virt_h: f32, time_sec: f32, mx_px: f32, my_px: f32, clicked: bool, rclicked: bool) ui_mod.Ui {
        self.sc.clear();
        const fw: f32 = @floatFromInt(@max(fb_w, 1));
        const fh: f32 = @floatFromInt(@max(fb_h, 1));
        const k = fh / virt_h;
        self.sc.uniform = .{ .view_proj = .identity, .light_proj = .identity, .eye = .{ 0, 0, 0, 1 }, .sun = .{ 0, 1, 0, time_sec }, .screen = .{ fw, fh, 0, 0 }, .light_pos = @splat(@splat(0)), .light_col = @splat(@splat(0)), .style = scene_mod.defaultStyle() };
        return .{ .gpa = self.gpa, .s = &self.sc, .font = &self.font, .k = k, .w = fw / k, .h = virt_h, .mx = mx_px / k, .my = my_px / k, .clicked = clicked, .rclicked = rclicked };
    }

    pub fn record(self: *UiOverlay, cmd: c.VkCommandBuffer, fb_w: u32, fb_h: u32, color_view: c.VkImageView) void {
        if (!self.images_ready) {
            sync.toDst(cmd, self.dummy.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
            sync.copyToImage(cmd, self.dum_st.buf, self.dummy.img, 1, 0, 1);
            sync.toRead(cmd, self.dummy.img);
            self.vfxtex.record(cmd);
        }
        if (!self.images_ready or self.font.dirty_lo < self.font.dirty_hi) {
            const lo: u32 = if (!self.images_ready) 0 else self.font.dirty_lo;
            const hi: u32 = if (!self.images_ready) text_mod.atlas_size else self.font.dirty_hi;
            const off: usize = @as(usize, lo) * text_mod.atlas_size;
            const len: usize = @as(usize, hi - lo) * text_mod.atlas_size;
            @memcpy(self.font_st.ptr[off..][0..len], self.font.pixels[off..][0..len]);
            sync.toDst(cmd, self.font_im.img, if (!self.images_ready) c.VK_IMAGE_LAYOUT_UNDEFINED else c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
            sync.copyToImage(cmd, self.font_st.buf, self.font_im.img, text_mod.atlas_size, lo, hi);
            sync.toRead(cmd, self.font_im.img);
            self.font.dirty_lo = text_mod.atlas_size;
            self.font.dirty_hi = 0;
            self.images_ready = true;
        }
        const nu = @min(self.sc.ui.items.len, ui_pass.max_ui);
        if (nu == 0) return;

        @memcpy(self.ubo.ptr[0..@sizeOf(scene_mod.FrameUniform)], std.mem.asBytes(&self.sc.uniform));
        const ub = std.mem.sliceAsBytes(self.sc.ui.items[0..nu]);
        @memcpy(self.vbuf.ptr[0..ub.len], ub);

        stage3d.beginRenderPass(cmd, color_view, null, null, .{ .width = fb_w, .height = fb_h }, null);
        sync.setViewport(cmd, fb_w, fb_h);
        c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dset, 0, null);
        ui_pass.draw(cmd, self.pipe, self.vbuf.buf, nu);
        c.vkCmdEndRendering(cmd);
    }
};

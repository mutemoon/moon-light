//! Shared Vulkan 2D UI Overlay Pass (`render/ui_overlay.zig`).
//! 100% REUSES the main game's native UI engine (`ui_kit`: `src/ui.zig`, `src/gfx/text.zig`,
//! `src/gfx/ui_pass.zig`, `src/style.zig`, and `shaders/ui.{vert,frag}`) with zero duplicate UI shaders!
//! Works identically on the interactive swapchain (`app/view_main.zig`) AND offscreen images (`render/offscreen.zig`).
const std = @import("std");
const c = @import("c");
const ui_kit = @import("ui_kit");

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

    pub fn init(
        gpa: std.mem.Allocator,
        dev: c.VkDevice,
        mp: c.VkPhysicalDeviceMemoryProperties,
        color_format: c.VkFormat,
    ) !UiOverlay {
        var font = try text_mod.Font.init(gpa);
        errdefer font.deinit();

        const bindings = [_]c.VkDescriptorSetLayoutBinding{
            .{ .binding = 0, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_ALL_GRAPHICS },
            .{ .binding = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
            .{ .binding = 2, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
            .{ .binding = 3, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
            .{ .binding = 5, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
            ui_kit.vfxtex_gpu.Gpu.layoutBinding(),
        };
        var vfxtex = try ui_kit.vfxtex_gpu.Gpu.init(gpa, dev, mp);
        errdefer vfxtex.deinit(dev);
        var dsl: c.VkDescriptorSetLayout = undefined;
        try vk.check(c.vkCreateDescriptorSetLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = bindings.len, .pBindings = &bindings }, null, &dsl));
        var layout: c.VkPipelineLayout = undefined;
        try vk.check(c.vkCreatePipelineLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1, .pSetLayouts = &dsl }, null, &layout));
        const pipe = try ui_pass.createPipeline(dev, layout, color_format, @embedFile("ui.vert"), @embedFile("ui.frag"));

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

        const ps = [_]c.VkDescriptorPoolSize{
            .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1 },
            .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 5 },
        };
        var dpool: c.VkDescriptorPool = undefined;
        try vk.check(c.vkCreateDescriptorPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = 1, .poolSizeCount = ps.len, .pPoolSizes = &ps }, null, &dpool));
        var dset: c.VkDescriptorSet = undefined;
        try vk.check(c.vkAllocateDescriptorSets(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = dpool, .descriptorSetCount = 1, .pSetLayouts = &dsl }, &dset));

        const bi: c.VkDescriptorBufferInfo = .{ .buffer = ubo.buf, .range = @sizeOf(scene_mod.FrameUniform) };
        const di: c.VkDescriptorImageInfo = .{ .sampler = smp, .imageView = dummy.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
        const fi: c.VkDescriptorImageInfo = .{ .sampler = smp, .imageView = font_im.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
        const vti = vfxtex.info();
        const ws = [_]c.VkWriteDescriptorSet{
            ui_kit.vfxtex_gpu.Gpu.write(dset, &vti),
            .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 0, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .pBufferInfo = &bi },
            .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 1, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &di },
            .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 2, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &di },
            .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 3, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &fi },
            .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 5, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &di },
        };
        c.vkUpdateDescriptorSets(dev, ws.len, &ws, 0, null);

        return .{
            .gpa = gpa,
            .dev = dev,
            .font = font,
            .dsl = dsl,
            .layout = layout,
            .pipe = pipe,
            .smp = smp,
            .dummy = dummy,
            .font_im = font_im,
            .ubo = ubo,
            .vbuf = vbuf,
            .dum_st = dum_st,
            .font_st = font_st,
            .dpool = dpool,
            .dset = dset,
            .vfxtex = vfxtex,
        };
    }

    pub fn deinit(self: *UiOverlay) void {
        self.vfxtex.deinit(self.dev);
        c.vkDestroyDescriptorPool(self.dev, self.dpool, null);
        vk.destroyBuffer(self.dev, self.font_st);
        vk.destroyBuffer(self.dev, self.dum_st);
        vk.destroyBuffer(self.dev, self.vbuf);
        vk.destroyBuffer(self.dev, self.ubo);
        vk.destroyImage(self.dev, self.font_im);
        vk.destroyImage(self.dev, self.dummy);
        c.vkDestroySampler(self.dev, self.smp, null);
        c.vkDestroyPipeline(self.dev, self.pipe, null);
        c.vkDestroyPipelineLayout(self.dev, self.layout, null);
        c.vkDestroyDescriptorSetLayout(self.dev, self.dsl, null);
        self.sc.deinit(self.gpa);
        self.font.deinit();
    }

    /// Starts a fresh immediate-mode UI frame using the main game's `Ui` struct (720p virtual height by default).
    pub fn beginFrame(
        self: *UiOverlay,
        fb_w: u32,
        fb_h: u32,
        virt_h: f32,
        time_sec: f32,
        mx_px: f32,
        my_px: f32,
        clicked: bool,
        rclicked: bool,
    ) ui_mod.Ui {
        self.sc.clear();
        const fw: f32 = @floatFromInt(@max(fb_w, 1));
        const fh: f32 = @floatFromInt(@max(fb_h, 1));
        const k = fh / virt_h;
        self.sc.uniform = .{
            .view_proj = .identity,
            .light_proj = .identity,
            .eye = .{ 0, 0, 0, 1 },
            .sun = .{ 0, 1, 0, time_sec },
            .screen = .{ fw, fh, 0, 0 },
            .light_pos = @splat(@splat(0)),
            .light_col = @splat(@splat(0)),
            .style = scene_mod.defaultStyle(),
        };
        return .{
            .gpa = self.gpa,
            .s = &self.sc,
            .font = &self.font,
            .k = k,
            .w = fw / k,
            .h = virt_h,
            .mx = mx_px / k,
            .my = my_px / k,
            .clicked = clicked,
            .rclicked = rclicked,
        };
    }

    /// Uploads dirty font atlas rows and renders all queued `UiQuad`s on top of `color_view` (`LOAD_OP_LOAD`).
    pub fn record(self: *UiOverlay, cmd: c.VkCommandBuffer, fb_w: u32, fb_h: u32, color_view: c.VkImageView) void {
        if (!self.images_ready) {
            sync.toDst(cmd, self.dummy.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
            sync.copyToImage(cmd, self.dum_st.buf, self.dummy.img, 1, 0, 1);
            sync.toRead(cmd, self.dummy.img);

            @memcpy(self.font_st.ptr[0..self.font.pixels.len], self.font.pixels);
            sync.toDst(cmd, self.font_im.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
            sync.copyToImage(cmd, self.font_st.buf, self.font_im.img, text_mod.atlas_size, 0, text_mod.atlas_size);
            sync.toRead(cmd, self.font_im.img);
            self.vfxtex.record(cmd);
            self.font.dirty_lo = text_mod.atlas_size;
            self.font.dirty_hi = 0;
            self.images_ready = true;
        } else if (self.font.dirty_lo < self.font.dirty_hi) {
            const lo = self.font.dirty_lo;
            const hi = self.font.dirty_hi;
            const off: usize = @as(usize, lo) * text_mod.atlas_size;
            const len: usize = @as(usize, hi - lo) * text_mod.atlas_size;
            @memcpy(self.font_st.ptr[off..][0..len], self.font.pixels[off..][0..len]);
            sync.toDst(cmd, self.font_im.img, c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
            sync.copyToImage(cmd, self.font_st.buf, self.font_im.img, text_mod.atlas_size, lo, hi);
            sync.toRead(cmd, self.font_im.img);
            self.font.dirty_lo = text_mod.atlas_size;
            self.font.dirty_hi = 0;
        }

        const nu = @min(self.sc.ui.items.len, ui_pass.max_ui);
        if (nu == 0) return;

        @memcpy(self.ubo.ptr[0..@sizeOf(scene_mod.FrameUniform)], std.mem.asBytes(&self.sc.uniform));
        const ub = std.mem.sliceAsBytes(self.sc.ui.items[0..nu]);
        @memcpy(self.vbuf.ptr[0..ub.len], ub);

        const ca: c.VkRenderingAttachmentInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
            .imageView = color_view,
            .imageLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_LOAD,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
        };
        const ri: c.VkRenderingInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO,
            .renderArea = .{ .extent = .{ .width = fb_w, .height = fb_h } },
            .layerCount = 1,
            .colorAttachmentCount = 1,
            .pColorAttachments = &ca,
        };
        c.vkCmdBeginRendering(cmd, &ri);
        sync.setViewport(cmd, fb_w, fb_h);
        c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dset, 0, null);
        ui_pass.draw(cmd, self.pipe, self.vbuf.buf, nu);
        c.vkCmdEndRendering(cmd);
    }
};

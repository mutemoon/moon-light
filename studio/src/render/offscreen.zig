//! Thin Offscreen Vulkan 1.3 Host (`render/offscreen.zig`) for Headless Agent Diagnostics (`studio-look`).
//! Delegates ALL 3D rendering to `render/stage3d.zig` and ALL 2D UI rendering to `render/ui_overlay.zig`
//! (which reuses the main game's native `ui_kit`!), eliminating 100% of duplicate Vulkan code.
const std = @import("std");
const builtin = @import("builtin");
const c = @import("c");
const math = @import("ui_kit").math;
const png = @import("ui_kit").png;
const ui_kit = @import("ui_kit");
const compiler = @import("../pipeline/compiler.zig");
const overlay_gen = @import("../pipeline/overlay_gen.zig");
const trace_mod = @import("../anatomy/trace.zig");
const stage3d = @import("stage3d.zig");
const ui_overlay = @import("ui_overlay.zig");
const win_vk = if (builtin.os.tag == .windows) @import("win_vk") else struct {};
comptime {
    _ = win_vk;
}

const vk = ui_kit.vk;
const sync = ui_kit.sync;

pub const Vec3 = math.Vec3;
pub const Mat4 = math.Mat4;
pub const StudioVertex = compiler.StudioVertex;
pub const IndexRange = compiler.IndexRange;
pub const StudioUBO = stage3d.StudioUBO;
pub const ViewMode = stage3d.ViewMode;
pub const SkinMode = stage3d.SkinMode;
pub const LayerFlags = stage3d.LayerFlags;
pub const ProcessView = stage3d.ProcessView;
pub const check = vk.check;

pub const Panel = struct {
    x: u32,
    y: u32,
    w: u32,
    h: u32,
    eye: Vec3,
    at: Vec3,
    fov_deg: f32 = 30.0,
    light_dir: Vec3 = Vec3.init(0.45, 0.55, 0.70),
    mode: ViewMode = .toon,
    layers: LayerFlags = .{},
    process: ProcessView = .{},
    outline_scale: f32 = 1.0,
    draw_stage: bool = true,
};

pub const OffscreenStage = struct {
    gpa: std.mem.Allocator,
    inst: c.VkInstance,
    phys: c.VkPhysicalDevice,
    mp: c.VkPhysicalDeviceMemoryProperties,
    dev: c.VkDevice,
    queue: c.VkQueue,
    cpool: c.VkCommandPool,
    cmd: c.VkCommandBuffer,
    fence: c.VkFence,
    stage: stage3d.Stage3D,
    ui_ov: ui_overlay.UiOverlay,
    msaa_img: vk.Image,
    depth_img: vk.Image,
    resolve_img: vk.Image,
    readback: vk.Buffer,
    max_w: u32,
    max_h: u32,

    pub fn init(gpa: std.mem.Allocator, comp: *const compiler.CompiledMesh, max_w: u32, max_h: u32) !OffscreenStage {
        if (builtin.os.tag == .windows and !win_vk.load()) return error.Vulkan;

        const app: c.VkApplicationInfo = .{ .sType = c.VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = "moon-studio", .apiVersion = (1 << 22) | (3 << 12) };
        var inst: c.VkInstance = undefined;
        try check(c.vkCreateInstance(&.{ .sType = c.VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app }, null, &inst));

        var cnt: u32 = 8;
        var devs: [8]c.VkPhysicalDevice = undefined;
        try check(c.vkEnumeratePhysicalDevices(inst, &cnt, &devs));
        var phys: c.VkPhysicalDevice = null;
        var qf: u32 = 0;
        var best: i32 = -1;
        for (devs[0..cnt]) |d| {
            var props: c.VkPhysicalDeviceProperties = undefined;
            c.vkGetPhysicalDeviceProperties(d, &props);
            if (props.apiVersion < (1 << 22) | (3 << 12)) continue;
            const sc: i32 = if (props.deviceType == c.VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) 2 else 1;
            var nqf: u32 = 16;
            var qfs: [16]c.VkQueueFamilyProperties = undefined;
            c.vkGetPhysicalDeviceQueueFamilyProperties(d, &nqf, &qfs);
            for (qfs[0..nqf], 0..) |q, qi| if (q.queueFlags & c.VK_QUEUE_GRAPHICS_BIT != 0 and sc > best) {
                best = sc;
                phys = d;
                qf = @intCast(qi);
                break;
            };
        }
        if (phys == null) return error.NoSuitableGpu;
        var mp: c.VkPhysicalDeviceMemoryProperties = undefined;
        c.vkGetPhysicalDeviceMemoryProperties(phys, &mp);

        const prio: f32 = 1;
        const qci: c.VkDeviceQueueCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = qf, .queueCount = 1, .pQueuePriorities = &prio };
        var f13: c.VkPhysicalDeviceVulkan13Features = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1 };
        var dev: c.VkDevice = undefined;
        try check(c.vkCreateDevice(phys, &.{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .pNext = &f13, .queueCreateInfoCount = 1, .pQueueCreateInfos = &qci }, null, &dev));
        var queue: c.VkQueue = undefined;
        c.vkGetDeviceQueue(dev, qf, 0, &queue);

        var cpool: c.VkCommandPool = undefined;
        try check(c.vkCreateCommandPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = qf }, null, &cpool));
        var cmd: c.VkCommandBuffer = undefined;
        try check(c.vkAllocateCommandBuffers(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = cpool, .commandBufferCount = 1 }, &cmd));
        var fence: c.VkFence = undefined;
        try check(c.vkCreateFence(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, .flags = c.VK_FENCE_CREATE_SIGNALED_BIT }, null, &fence));

        const col_fmt = c.VK_FORMAT_B8G8R8A8_UNORM;
        const dep_fmt = c.VK_FORMAT_D32_SFLOAT;
        const smp_cnt = c.VK_SAMPLE_COUNT_4_BIT;

        var stage = try stage3d.Stage3D.init(gpa, phys, dev, mp, col_fmt, dep_fmt, smp_cnt, 16, cmd, queue, fence);
        stage.uploadMesh(comp);
        const ui_ov = try ui_overlay.UiOverlay.init(gpa, dev, mp, col_fmt);

        const col_a = c.VK_IMAGE_ASPECT_COLOR_BIT;
        const msaa_img = try vk.createImage(dev, mp, max_w, max_h, col_fmt, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, smp_cnt, col_a);
        const depth_img = try vk.createImage(dev, mp, max_w, max_h, dep_fmt, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, smp_cnt, c.VK_IMAGE_ASPECT_DEPTH_BIT);
        const resolve_img = try vk.createImage(dev, mp, max_w, max_h, col_fmt, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT, 1, col_a);
        const readback = try vk.createBuffer(dev, mp, @as(usize, max_w) * max_h * 4, c.VK_BUFFER_USAGE_TRANSFER_DST_BIT);

        return .{
            .gpa = gpa,
            .inst = inst,
            .phys = phys,
            .mp = mp,
            .dev = dev,
            .queue = queue,
            .cpool = cpool,
            .cmd = cmd,
            .fence = fence,
            .stage = stage,
            .ui_ov = ui_ov,
            .msaa_img = msaa_img,
            .depth_img = depth_img,
            .resolve_img = resolve_img,
            .readback = readback,
            .max_w = max_w,
            .max_h = max_h,
        };
    }

    pub fn uploadMesh(st: *OffscreenStage, comp: *const compiler.CompiledMesh) void {
        st.stage.uploadMesh(comp);
    }

    pub fn uploadOverlay(st: *OffscreenStage, ov: *const overlay_gen.OverlayBuffers) void {
        st.stage.uploadOverlay(ov);
    }

    pub fn deinit(st: *OffscreenStage) void {
        _ = c.vkDeviceWaitIdle(st.dev);
        vk.destroyBuffer(st.dev, st.readback);
        vk.destroyImage(st.dev, st.resolve_img);
        vk.destroyImage(st.dev, st.depth_img);
        vk.destroyImage(st.dev, st.msaa_img);
        st.ui_ov.deinit();
        st.stage.deinit();
        c.vkDestroyFence(st.dev, st.fence, null);
        c.vkDestroyCommandPool(st.dev, st.cpool, null);
        c.vkDestroyDevice(st.dev, null);
        c.vkDestroyInstance(st.inst, null);
    }

    fn beginCmd(st: *OffscreenStage) !void {
        try check(c.vkWaitForFences(st.dev, 1, &st.fence, 1, std.math.maxInt(u64)));
        try check(c.vkResetFences(st.dev, 1, &st.fence));
        try check(c.vkResetCommandPool(st.dev, st.cpool, 0));
        try check(c.vkBeginCommandBuffer(st.cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = c.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT }));
    }

    fn submitCmd(st: *OffscreenStage) !void {
        try check(c.vkEndCommandBuffer(st.cmd));
        const cbi: c.VkCommandBufferSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = st.cmd };
        try check(c.vkQueueSubmit2(st.queue, 1, &.{ .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2, .commandBufferInfoCount = 1, .pCommandBufferInfos = &cbi }, st.fence));
        try check(c.vkWaitForFences(st.dev, 1, &st.fence, 1, std.math.maxInt(u64)));
    }

    pub fn renderSheet(
        st: *OffscreenStage,
        w: u32,
        h: u32,
        panels: []const Panel,
        head_fwd: Vec3,
        head_right: Vec3,
        head_up: Vec3,
        clear_col: [3]f32,
    ) ![]u8 {
        return st.renderSheetEx(w, h, panels, head_fwd, head_right, head_up, clear_col, null, false);
    }

    pub fn renderSheetEx(
        st: *OffscreenStage,
        w: u32,
        h: u32,
        panels: []const Panel,
        head_fwd: Vec3,
        head_right: Vec3,
        head_up: Vec3,
        clear_col: [3]f32,
        trace: ?*const trace_mod.SculptTrace,
        draw_ui: bool,
    ) ![]u8 {
        std.debug.assert(w <= st.max_w and h <= st.max_h and panels.len <= st.stage.max_panels);

        for (panels, 0..) |p, pi| {
            const effective_skin = if (p.process.active and p.process.stage == .skin_wrap and p.process.progress < 0.78)
                SkinMode.xray_glass
            else
                p.layers.skin;
            const effective_xray = if (p.process.active and p.process.stage == .skin_wrap)
                std.math.clamp(0.30 + p.process.progress * 0.70, 0.25, 0.88)
            else
                p.layers.xray_alpha;
            const dark_stage = p.process.active or (p.layers.skin != .opaque_skin) or (p.mode != .toon);
            st.stage.writePanelUbo(
                pi,
                p.w,
                p.h,
                .{ .eye = p.eye, .at = p.at, .fov_deg = p.fov_deg, .light_dir = p.light_dir, .outline_scale = p.outline_scale },
                p.mode,
                effective_skin,
                effective_xray,
                dark_stage,
                head_fwd,
                head_right,
                head_up,
            );
        }

        try st.beginCmd();
        const col_a = c.VK_IMAGE_ASPECT_COLOR_BIT;
        sync.barrier(st.cmd, st.msaa_img.img, col_a, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(st.cmd, st.resolve_img.img, col_a, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(st.cmd, st.depth_img.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, sync.undef(sync.s_depth), sync.s_depth);

        const ca: c.VkRenderingAttachmentInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
            .imageView = st.msaa_img.view,
            .imageLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
            .resolveMode = c.VK_RESOLVE_MODE_AVERAGE_BIT,
            .resolveImageView = st.resolve_img.view,
            .resolveImageLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .clearValue = .{ .color = .{ .float32 = .{ clear_col[0], clear_col[1], clear_col[2], 1.0 } } },
        };
        const da: c.VkRenderingAttachmentInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
            .imageView = st.depth_img.view,
            .imageLayout = c.VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .clearValue = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } },
        };
        c.vkCmdBeginRendering(st.cmd, &.{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO,
            .renderArea = .{ .extent = .{ .width = w, .height = h } },
            .layerCount = 1,
            .colorAttachmentCount = 1,
            .pColorAttachments = &ca,
            .pDepthAttachment = &da,
        });

        for (panels, 0..) |p, pi| {
            const vp: c.VkViewport = .{ .x = @floatFromInt(p.x), .y = @floatFromInt(p.y), .width = @floatFromInt(p.w), .height = @floatFromInt(p.h), .minDepth = 0, .maxDepth = 1 };
            const sc: c.VkRect2D = .{ .offset = .{ .x = @intCast(p.x), .y = @intCast(p.y) }, .extent = .{ .width = p.w, .height = p.h } };
            c.vkCmdSetViewport(st.cmd, 0, 1, &vp);
            c.vkCmdSetScissor(st.cmd, 0, 1, &sc);
            st.stage.recordPanel(st.cmd, pi, p.mode, p.layers, p.process, trace, p.draw_stage);
        }
        c.vkCmdEndRendering(st.cmd);

        if (draw_ui) {
            sync.barrier(st.cmd, st.resolve_img.img, col_a, sync.s_color, sync.s_blend);
            st.ui_ov.record(st.cmd, w, h, st.resolve_img.view);
            sync.barrier(st.cmd, st.resolve_img.img, col_a, sync.s_blend, sync.s_copy_src);
        } else {
            sync.barrier(st.cmd, st.resolve_img.img, col_a, sync.s_color, sync.s_copy_src);
        }

        c.vkCmdCopyImageToBuffer(st.cmd, st.resolve_img.img, c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, st.readback.buf, 1, &.{
            .imageSubresource = .{ .aspectMask = col_a, .layerCount = 1 },
            .imageExtent = .{ .width = w, .height = h, .depth = 1 },
        });
        try st.submitCmd();

        const n = @as(usize, w) * h;
        const rgb = try st.gpa.alloc(u8, n * 3);
        const src = st.readback.ptr;
        for (0..n) |i| {
            rgb[i * 3 + 0] = src[i * 4 + 2];
            rgb[i * 3 + 1] = src[i * 4 + 1];
            rgb[i * 3 + 2] = src[i * 4 + 0];
        }
        return rgb;
    }

    pub fn saveRgbPng(st: *OffscreenStage, io: std.Io, path: []const u8, rgb: []const u8, w: u32, h: u32) !void {
        try png.write(st.gpa, io, path, rgb, w, h);
    }
};

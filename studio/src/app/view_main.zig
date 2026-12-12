const std = @import("std");
const builtin = @import("builtin");
const c = @import("c");
const ui_kit = @import("ui_kit");
const jobs = @import("../core/jobs.zig");
const trace_mod = @import("../anatomy/trace.zig");
const skin_wrap = @import("../skin/wrap.zig");
const async_worker = @import("../pipeline/async_worker.zig");
const overlay_gen = @import("../pipeline/overlay_gen.zig");
const stage3d = @import("../render/stage3d.zig");
const gpu_wrap = @import("../render/gpu_wrap.zig");
const ui_overlay = @import("../render/ui_overlay.zig");
const widgets = @import("../ui/widgets.zig");
const state_mod = @import("../ui/state.zig");
const panel = @import("../ui/panel.zig");
const vfx_page = @import("../ui/vfx_page.zig");

const win_win = if (builtin.os.tag == .windows) @import("win_win") else struct {};
comptime {
    _ = win_win;
}

const vk = ui_kit.vk;
const sync = ui_kit.sync;
const Vec3 = ui_kit.math.Vec3;

const InputQueue = struct { scroll_y: f32 = 0.0, l_pressed: bool = false, l_released: bool = false, r_pressed: bool = false, l_down: bool = false, r_down: bool = false };
var g_st: state_mod.StudioState = .{};
var g_in: InputQueue = .{};

fn keyCb(_: ?*c.GLFWwindow, key: c_int, _: c_int, action: c_int, _: c_int) callconv(.c) void {
    if (action != c.GLFW_PRESS and action != c.GLFW_REPEAT) return;
    if (key == 'V') {
        g_st.page = if (g_st.page == .vfx) .anatomy else .vfx;
        return;
    }
    if (g_st.page == .vfx) {
        switch (key) {
            c.GLFW_KEY_LEFT => vfx_page.key(&g_st, .left),
            c.GLFW_KEY_RIGHT => vfx_page.key(&g_st, .right),
            c.GLFW_KEY_UP => vfx_page.key(&g_st, .up),
            c.GLFW_KEY_DOWN => vfx_page.key(&g_st, .down),
            '1'...'6' => g_st.vfx.view = @intCast(key - '1'),
            else => {},
        }
        return;
    }
    if (action != c.GLFW_PRESS) return;
    const mode_map = [6]stage3d.ViewMode{ .toon, .clay, .zebra, .wire_clay, .shade_normal, .silhouette };
    inline for (.{ .{ 'F', .face }, .{ 'B', .body }, .{ 'H', .wrist }, .{ 'J', .sole }, .{ 'R', .reset } }) |fk| if (key == fk[0]) {
        g_st.focusCamera(fk[1]);
        return;
    };
    switch (key) {
        '1'...'6' => g_st.mode = mode_map[@intCast(key - '1')],
        'Q' => g_st.layers.bone = !g_st.layers.bone,
        'W' => g_st.layers.muscle = !g_st.layers.muscle,
        'E' => g_st.layers.fat = !g_st.layers.fat,
        'T' => g_st.layers.vessel = !g_st.layers.vessel,
        'Y' => g_st.layers.skin = @fromBackingInt(@intCast((@backingInt(g_st.layers.skin) + 1) % 4)),
        'G' => g_st.selectPreset(@fromBackingInt(@intCast((@backingInt(g_st.params.preset) + 1) % 5))),
        'O' => {
            g_st.process.active = !g_st.process.active;
            if (g_st.process.active and g_st.process.stage == .styled_final) g_st.process.stage = .bones;
            g_st.dirty_overlay = true;
        },
        c.GLFW_KEY_TAB => g_st.left_open = !g_st.left_open,
        'P' => {
            g_st.pose = if (g_st.pose == .contrapposto) .a_pose else .contrapposto;
            g_st.dirty_mesh = true;
        },
        'D' => g_st.want_diag = true,
        ' ', 'S' => if (key == ' ' and g_st.process.active) {
            g_st.process_playing = !g_st.process_playing;
        } else {
            g_st.want_feedback = true;
        },
        else => {},
    }
}

fn mouseCb(_: ?*c.GLFWwindow, button: c_int, action: c_int, _: c_int) callconv(.c) void {
    const down = (action == c.GLFW_PRESS);
    if (button == c.GLFW_MOUSE_BUTTON_LEFT) {
        g_in.l_down = down;
        if (down) g_in.l_pressed = true else if (action == c.GLFW_RELEASE) g_in.l_released = true;
    } else if (button == c.GLFW_MOUSE_BUTTON_RIGHT) {
        g_in.r_down = down;
        if (down) g_in.r_pressed = true;
    }
}
fn scrollCb(_: ?*c.GLFWwindow, _: f64, yoff: f64) callconv(.c) void {
    g_in.scroll_y += @floatCast(yoff);
}
fn sizeCb(_: ?*c.GLFWwindow, w: c_int, h: c_int) callconv(.c) void {
    if (w > 0 and h > 0) {
        g_st.w = @intCast(w);
        g_st.h = @intCast(h);
        g_st.resized = true;
    }
}

fn gpuAcquire(gpa: std.mem.Allocator) ?*anyopaque {
    const ptr = gpa.create(gpu_wrap.GpuSkinSolver) catch return null;
    ptr.* = gpu_wrap.GpuSkinSolver.initStandalone(gpa) catch {
        gpa.destroy(ptr);
        return null;
    };
    return @ptrCast(ptr);
}
fn gpuHook(raw: *anyopaque) skin_wrap.GpuWrapHook {
    return @as(*gpu_wrap.GpuSkinSolver, @ptrCast(@alignCast(raw))).hook();
}
fn gpuRelease(gpa: std.mem.Allocator, raw: *anyopaque) void {
    const ptr: *gpu_wrap.GpuSkinSolver = @ptrCast(@alignCast(raw));
    ptr.deinit();
    gpa.destroy(ptr);
}

const Swapchain = struct {
    dev: c.VkDevice,
    phys: c.VkPhysicalDevice,
    mp: c.VkPhysicalDeviceMemoryProperties,
    surf: c.VkSurfaceKHR,
    fmt: c.VkSurfaceFormatKHR,
    sc: c.VkSwapchainKHR = null,
    imgs: [8]c.VkImage = undefined,
    views: [8]c.VkImageView = @splat(null),
    cnt: u32 = 0,
    ext: c.VkExtent2D = .{ .width = 1440, .height = 860 },
    msaa: vk.Image = undefined,
    depth: vk.Image = undefined,
    valid: bool = false,

    fn rebuild(self: *Swapchain) !void {
        _ = c.vkDeviceWaitIdle(self.dev);
        self.destroy();
        var caps: c.VkSurfaceCapabilitiesKHR = undefined;
        try vk.check(c.vkGetPhysicalDeviceSurfaceCapabilitiesKHR(self.phys, self.surf, &caps));
        if (caps.currentExtent.width == 0 or caps.currentExtent.height == 0) return;
        self.ext = caps.currentExtent;
        const img_c = @min(caps.minImageCount + 1, if (caps.maxImageCount > 0) caps.maxImageCount else 8);
        try vk.check(c.vkCreateSwapchainKHR(self.dev, &.{ .sType = c.VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR, .surface = self.surf, .minImageCount = img_c, .imageFormat = self.fmt.format, .imageColorSpace = self.fmt.colorSpace, .imageExtent = self.ext, .imageArrayLayers = 1, .imageUsage = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, .preTransform = caps.currentTransform, .compositeAlpha = c.VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR, .presentMode = c.VK_PRESENT_MODE_FIFO_KHR, .clipped = 1 }, null, &self.sc));
        self.cnt = self.imgs.len;
        const ir = c.vkGetSwapchainImagesKHR(self.dev, self.sc, &self.cnt, &self.imgs);
        if (ir != c.VK_INCOMPLETE) try vk.check(ir);
        for (0..self.cnt) |i| self.views[i] = try vk.createView(self.dev, self.imgs[i], self.fmt.format, c.VK_IMAGE_ASPECT_COLOR_BIT);
        self.msaa = try vk.createImage(self.dev, self.mp, self.ext.width, self.ext.height, self.fmt.format, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, c.VK_SAMPLE_COUNT_4_BIT, c.VK_IMAGE_ASPECT_COLOR_BIT);
        self.depth = try vk.createImage(self.dev, self.mp, self.ext.width, self.ext.height, c.VK_FORMAT_D32_SFLOAT, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, c.VK_SAMPLE_COUNT_4_BIT, c.VK_IMAGE_ASPECT_DEPTH_BIT);
        self.valid = true;
    }

    fn destroy(self: *Swapchain) void {
        if (!self.valid) return;
        _ = c.vkDeviceWaitIdle(self.dev);
        vk.destroyImage(self.dev, self.msaa);
        vk.destroyImage(self.dev, self.depth);
        for (0..self.cnt) |i| c.vkDestroyImageView(self.dev, self.views[i], null);
        c.vkDestroySwapchainKHR(self.dev, self.sc, null);
        self.valid = false;
    }
};

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    jobs.initGlobal(io);
    defer jobs.deinitGlobal();
    if (c.glfwInit() == 0) return error.GlfwInit;
    defer c.glfwTerminate();
    c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);
    const win = c.glfwCreateWindow(1440, 860, "Moon Studio - 解剖参数雕刻与因果可视化导演台", null, null) orelse return error.Window;
    defer c.glfwDestroyWindow(win);
    _ = c.glfwSetKeyCallback(win, keyCb);
    _ = c.glfwSetMouseButtonCallback(win, mouseCb);
    _ = c.glfwSetScrollCallback(win, scrollCb);
    _ = c.glfwSetFramebufferSizeCallback(win, sizeCb);

    var n_ext: u32 = 0;
    const ext = c.glfwGetRequiredInstanceExtensions(&n_ext) orelse return error.VulkanUnavailable;
    const inst = try vk.createInstance("moon-studio", ext[0..n_ext]);
    defer c.vkDestroyInstance(inst, null);
    var surf: c.VkSurfaceKHR = undefined;
    try vk.check(c.glfwCreateWindowSurface(inst, win, null, &surf));
    defer c.vkDestroySurfaceKHR(inst, surf, null);

    const gp = try stage3d.pickGpu(inst, c.VK_QUEUE_GRAPHICS_BIT, surf);
    const dq = try stage3d.createDevice(gp.phys, gp.qf, true, true);
    defer c.vkDestroyDevice(dq.dev, null);
    const cf = try stage3d.createCmdFence(dq.dev, gp.qf, true);
    defer c.vkDestroyFence(dq.dev, cf.fence, null);
    defer c.vkDestroyCommandPool(dq.dev, cf.cpool, null);
    var sems: [2]c.VkSemaphore = undefined;
    for (&sems) |*sm| try vk.check(c.vkCreateSemaphore(dq.dev, &.{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO }, null, sm));
    defer for (sems) |sm| c.vkDestroySemaphore(dq.dev, sm, null);

    var fmts: [128]c.VkSurfaceFormatKHR = undefined;
    var nf: u32 = fmts.len;
    const fr = c.vkGetPhysicalDeviceSurfaceFormatsKHR(gp.phys, surf, &nf, &fmts);
    if (fr != c.VK_INCOMPLETE) try vk.check(fr);
    var sfmt = fmts[0];
    for (fmts[0..nf]) |f| if (f.format == c.VK_FORMAT_B8G8R8A8_UNORM) {
        sfmt = f;
        break;
    };

    var stage = try stage3d.Stage3D.init(gpa, gp.phys, dq.dev, gp.mp, sfmt.format, c.VK_FORMAT_D32_SFLOAT, c.VK_SAMPLE_COUNT_4_BIT, 2, cf.cmd, dq.queue, cf.fence);
    defer stage.deinit();
    var ui_ov = try ui_overlay.UiOverlay.init(gpa, dq.dev, gp.mp, sfmt.format);
    defer ui_ov.deinit();
    defer _ = c.vkDeviceWaitIdle(dq.dev);
    var swap: Swapchain = .{ .dev = dq.dev, .phys = gp.phys, .mp = gp.mp, .surf = surf, .fmt = sfmt };
    try swap.rebuild();
    defer swap.destroy();

    var worker = try async_worker.AsyncSculptWorker.init(gpa, io, g_st.params, g_st.pose, .{ .acquire_fn = gpuAcquire, .hook_fn = gpuHook, .release_fn = gpuRelease });
    defer worker.deinit();
    var main_trace = trace_mod.SculptTrace.init(gpa);
    defer main_trace.deinit();
    try worker.initialUpload(stage3d.Stage3D, &stage, stage3d.Stage3D.uploadDirtyLayers, &main_trace);

    var ov_bufs = overlay_gen.OverlayBuffers.init(gpa);
    defer ov_bufs.deinit();
    try overlay_gen.buildOverlay(&ov_bufs, &main_trace, g_st.process.stage, g_st.process.progress, g_st.process.show_guides);
    stage.uploadOverlay(&ov_bufs);

    var ui_input: widgets.InputState = .{};
    const clock = std.Io.Clock.awake;
    var last_t = clock.now(io);
    var total_t: f32 = 0.0;

    while (c.glfwWindowShouldClose(win) == 0) {
        c.glfwPollEvents();
        const now = clock.now(io);
        const dt: f32 = std.math.clamp(@as(f32, @floatFromInt(last_t.durationTo(now).nanoseconds)) / 1e9, 0.0005, 0.1);
        last_t = now;
        total_t += dt;

        if (g_st.resized) {
            g_st.resized = false;
            try swap.rebuild();
        }
        if (!swap.valid) {
            c.glfwWaitEvents();
            continue;
        }
        g_st.stepProcess(dt);

        var mx: f64 = 0;
        var my: f64 = 0;
        c.glfwGetCursorPos(win, &mx, &my);
        var win_w: c_int = 1;
        var win_h: c_int = 1;
        c.glfwGetWindowSize(win, &win_w, &win_h);
        const px_x: f64 = @as(f64, @floatFromInt(swap.ext.width)) / @as(f64, @floatFromInt(@max(win_w, 1)));
        const px_y: f64 = @as(f64, @floatFromInt(swap.ext.height)) / @as(f64, @floatFromInt(@max(win_h, 1)));
        mx *= px_x;
        my *= px_y;
        g_st.cursor_x = mx;
        g_st.cursor_y = my;

        var base_ui = ui_ov.beginFrame(swap.ext.width, swap.ext.height, 720.0, total_t, @floatCast(mx), @floatCast(my), g_in.l_pressed, g_in.r_pressed);
        ui_input = .{ .down = g_in.l_down, .just_pressed = g_in.l_pressed, .just_released = g_in.l_released, .scroll_y = g_in.scroll_y, .active_slider = ui_input.active_slider };

        const tel = panel.telemetryFromWorker(worker);
        var su: widgets.StudioUi = .{ .u = &base_ui, .in = &ui_input };
        panel.draw(&su, &g_st, &tel);

        if (g_in.l_pressed and !base_ui.captured and ui_input.active_slider == 0) g_st.orbiting = true;
        if (g_in.r_pressed and !base_ui.captured) g_st.lighting = true;
        if (!g_in.l_down) g_st.orbiting = false;
        if (!g_in.r_down) g_st.lighting = false;
        if (g_st.has_mouse) {
            const dx: f32 = @floatCast((mx - g_st.last_x) / px_x);
            const dy: f32 = @floatCast((my - g_st.last_y) / px_y);
            if (g_st.orbiting) {
                g_st.yaw -= dx * 0.008;
                g_st.pitch = std.math.clamp(g_st.pitch + dy * 0.008, -1.2, 1.2);
            }
            if (g_st.lighting) {
                g_st.light_yaw += dx * 0.010;
                g_st.light_elev = std.math.clamp(g_st.light_elev - dy * 0.008, -0.5, 1.35);
            }
        }
        if (!base_ui.captured and @abs(ui_input.scroll_y) > 1e-4) g_st.dist = std.math.clamp(g_st.dist * std.math.pow(f32, 0.88, ui_input.scroll_y), 0.35, 6.5);
        g_st.last_x = mx;
        g_st.last_y = my;
        g_st.has_mouse = true;
        g_in = .{ .l_down = g_in.l_down, .r_down = g_in.r_down };

        const need_skin = g_st.needsSkinSolve();
        const use_gpu = (g_st.backend == .gpu_compute);
        if (g_st.dirty_mesh or (need_skin and worker.snapshot().skin_stale and !worker.isBusy())) {
            g_st.dirty_mesh = false;
            g_st.dirty_preview = false;
            worker.submit(g_st.params, g_st.pose, 2, need_skin, use_gpu);
        } else if (g_st.dirty_preview) {
            g_st.dirty_preview = false;
            worker.submit(g_st.params, g_st.pose, 1, need_skin, use_gpu);
        }

        try vk.check(c.vkWaitForFences(dq.dev, 1, &cf.fence, 1, std.math.maxInt(u64)));
        if (try worker.tryConsumeReady(stage3d.Stage3D, &stage, stage3d.Stage3D.uploadDirtyLayers, &main_trace)) g_st.dirty_overlay = true;
        if (g_st.dirty_overlay) {
            g_st.dirty_overlay = false;
            try overlay_gen.buildOverlay(&ov_bufs, &main_trace, g_st.process.stage, g_st.process.progress, g_st.process.show_guides);
            stage.uploadOverlay(&ov_bufs);
        }

        const snap = worker.snapshot();
        if (g_st.want_diag) {
            g_st.want_diag = false;
            std.debug.print("[Studio Audit] anchor_shift(mean={d:.2}mm max={d:.2}mm) | muscle_gap(mean={d:.3}mm max={d:.3}mm) | fat(muscle={d} bone={d} shift={d:.2}mm) | skin_pen={d:.3}mm\n", .{ snap.trace_stats.mean_anchor_shift_mm, snap.trace_stats.max_anchor_shift_mm, snap.attach_audit.meanGapMm(), snap.attach_audit.max_gap_mm, snap.trace_stats.fat_muscle_supported, snap.trace_stats.fat_bone_supported, snap.trace_stats.mean_fat_shift_mm, snap.wrap_pen_mm });
        }

        const cam = g_st.cameraVectors();
        if (g_st.want_feedback) {
            g_st.want_feedback = false;
            const fw = cam.at.sub(cam.eye).norm();
            const rt = fw.cross(Vec3.init(0, 1, 0)).norm();
            const up = rt.cross(fw);
            const aspect = @as(f32, @floatFromInt(swap.ext.width)) / @as(f32, @floatFromInt(swap.ext.height));
            const tan_h = @tan(28.0 * std.math.pi / 360.0);
            const nx: f32 = @floatCast((g_st.cursor_x / @as(f64, @floatFromInt(swap.ext.width))) * 2.0 - 1.0);
            const ny: f32 = @floatCast(1.0 - (g_st.cursor_y / @as(f64, @floatFromInt(swap.ext.height))) * 2.0);
            const rdir = fw.add(rt.mul(nx * aspect * tan_h)).add(up.mul(ny * tan_h)).norm();
            const rh = worker.raycastLayers(g_st.layers.bone, g_st.layers.muscle, g_st.layers.fat, g_st.layers.vessel, g_st.layers.skin == .opaque_skin, cam.eye, rdir);
            if (rh.hit) {
                const hp = cam.eye.add(rdir.mul(rh.t));
                std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};
                var buf: [512]u8 = undefined;
                const msg = std.fmt.bufPrint(&buf, "{{ \"region\": \"{s}\", \"world_pos\": [{d:.4}, {d:.4}, {d:.4}], \"camera_yaw_deg\": {d:.1}, \"light_yaw_deg\": {d:.1} }}\n", .{ @tagName(rh.region), hp.x, hp.y, hp.z, g_st.yaw * 180.0 / std.math.pi, g_st.light_yaw * 180.0 / std.math.pi }) catch "";
                std.debug.print("Director Pick -> {s}", .{msg});
                std.Io.Dir.cwd().writeFile(io, .{ .sub_path = "zig-out/studio/feedback.json", .data = msg }) catch {};
            }
        }

        const es = stage3d.effectiveSkin(g_st.process, g_st.layers);
        stage.writePanelUbo(0, swap.ext.width, swap.ext.height, .{ .eye = cam.eye, .at = cam.at, .fov_deg = 28.0, .light_dir = cam.light_dir, .light_yaw = g_st.light_yaw, .outline_scale = 0.85 }, g_st.mode, es.skin, es.xray, g_st.process.active or g_st.layers.skin != .opaque_skin or g_st.mode != .toon, snap.pose.head_fwd, snap.pose.head_right, snap.pose.head_up);

        var img_idx: u32 = 0;
        if (c.vkAcquireNextImageKHR(dq.dev, swap.sc, std.math.maxInt(u64), sems[0], null, &img_idx) == c.VK_ERROR_OUT_OF_DATE_KHR) {
            g_st.resized = true;
            continue;
        }
        try stage3d.beginCmd(dq.dev, cf.cpool, cf.cmd, cf.fence);
        const col_a = c.VK_IMAGE_ASPECT_COLOR_BIT;
        sync.barrier(cf.cmd, swap.imgs[img_idx], col_a, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(cf.cmd, swap.msaa.img, col_a, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(cf.cmd, swap.depth.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, sync.undef(sync.s_depth), sync.s_depth);

        const bg = if (g_st.mode == .silhouette) [4]f32{ 1, 1, 1, 1 } else if (!g_st.process.active and g_st.layers.skin == .opaque_skin and g_st.mode == .toon) [4]f32{ 0.86, 0.88, 0.92, 1 } else [4]f32{ 0.12, 0.14, 0.18, 1 };
        stage3d.beginRenderPass(cf.cmd, swap.msaa.view, swap.views[img_idx], swap.depth.view, swap.ext, bg);
        sync.setViewport(cf.cmd, swap.ext.width, swap.ext.height);
        if (g_st.page != .vfx) stage.recordPanel(cf.cmd, 0, g_st.mode, g_st.layers, g_st.process, &main_trace, g_st.pitch >= -0.05);
        c.vkCmdEndRendering(cf.cmd);

        sync.barrier(cf.cmd, swap.imgs[img_idx], col_a, sync.s_color, sync.s_blend);
        ui_ov.record(cf.cmd, swap.ext.width, swap.ext.height, swap.views[img_idx]);
        sync.barrier(cf.cmd, swap.imgs[img_idx], col_a, sync.s_blend, .{ .stage = c.VK_PIPELINE_STAGE_2_BOTTOM_OF_PIPE_BIT, .access = 0, .layout = c.VK_IMAGE_LAYOUT_PRESENT_SRC_KHR });
        try vk.check(c.vkEndCommandBuffer(cf.cmd));
        try vk.check(c.vkQueueSubmit2(dq.queue, 1, &.{
            .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2,
            .waitSemaphoreInfoCount = 1,
            .pWaitSemaphoreInfos = &c.VkSemaphoreSubmitInfo{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = sems[0], .stageMask = c.VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT },
            .commandBufferInfoCount = 1,
            .pCommandBufferInfos = &c.VkCommandBufferSubmitInfo{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = cf.cmd },
            .signalSemaphoreInfoCount = 1,
            .pSignalSemaphoreInfos = &c.VkSemaphoreSubmitInfo{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = sems[1], .stageMask = c.VK_PIPELINE_STAGE_2_ALL_GRAPHICS_BIT },
        }, cf.fence));
        _ = c.vkQueuePresentKHR(dq.queue, &.{ .sType = c.VK_STRUCTURE_TYPE_PRESENT_INFO_KHR, .waitSemaphoreCount = 1, .pWaitSemaphores = &sems[1], .swapchainCount = 1, .pSwapchains = &swap.sc, .pImageIndices = &img_idx });
    }
}

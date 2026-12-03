//! Moon Studio Interactive Director (`app/view_main.zig` -> `zig build studio`).
//! Clean thin application shell:
//!   - Swapchain + Window + Input dispatch ONLY
//!   - All 3D Vulkan rendering delegated to `render/stage3d.zig`
//!   - All 2D UI rendering delegated to `render/ui_overlay.zig` (100% reusing the main game's `ui_kit`!)
//!   - All parametric anatomy & incremental caching delegated to `pipeline/character.zig`
//!   - All interactive controls & sculpt-process playback delegated to `ui/panel.zig`
const std = @import("std");
const builtin = @import("builtin");
const c = @import("c");
const math = @import("ui_kit").math;
const ui_kit = @import("ui_kit");
const spec = @import("../core/spec.zig");
const params_mod = @import("../core/params.zig");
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
const Vec3 = math.Vec3;

const InputQueue = struct {
    scroll_y: f32 = 0.0,
    l_pressed: bool = false,
    l_released: bool = false,
    r_pressed: bool = false,
    l_down: bool = false,
    r_down: bool = false,
};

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
    switch (key) {
        '1' => g_st.mode = .toon,
        '2' => g_st.mode = .clay,
        '3' => g_st.mode = .zebra,
        '4' => g_st.mode = .wire_clay,
        '5' => g_st.mode = .shade_normal,
        '6' => g_st.mode = .silhouette,
        'Q' => g_st.layers.bone = !g_st.layers.bone,
        'W' => g_st.layers.muscle = !g_st.layers.muscle,
        'E' => g_st.layers.fat = !g_st.layers.fat,
        'T' => g_st.layers.vessel = !g_st.layers.vessel,
        'Y' => {
            g_st.layers.skin = switch (g_st.layers.skin) {
                .opaque_skin => .xray_glass,
                .xray_glass => .split_ecorche,
                .split_ecorche => .none,
                .none => .opaque_skin,
            };
        },
        'G' => {
            const next_i = (@intFromEnum(g_st.params.preset) + 1) % 5;
            g_st.selectPreset(@enumFromInt(next_i));
        },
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
        'F' => g_st.focusCamera(.face),
        'B' => g_st.focusCamera(.body),
        'H' => g_st.focusCamera(.wrist),
        'J' => g_st.focusCamera(.sole),
        'R' => g_st.focusCamera(.reset),
        ' ' => {
            if (g_st.process.active) {
                g_st.process_playing = !g_st.process_playing;
            } else {
                g_st.want_feedback = true;
            }
        },
        'S' => g_st.want_feedback = true,
        else => {},
    }
}

fn mouseCb(_: ?*c.GLFWwindow, button: c_int, action: c_int, _: c_int) callconv(.c) void {
    if (button == c.GLFW_MOUSE_BUTTON_LEFT) {
        if (action == c.GLFW_PRESS) {
            g_in.l_down = true;
            g_in.l_pressed = true;
        } else if (action == c.GLFW_RELEASE) {
            g_in.l_down = false;
            g_in.l_released = true;
        }
    } else if (button == c.GLFW_MOUSE_BUTTON_RIGHT) {
        if (action == c.GLFW_PRESS) {
            g_in.r_down = true;
            g_in.r_pressed = true;
        } else if (action == c.GLFW_RELEASE) {
            g_in.r_down = false;
        }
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
    const ptr: *gpu_wrap.GpuSkinSolver = @ptrCast(@alignCast(raw));
    return ptr.hook();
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
        try vk.check(c.vkCreateSwapchainKHR(self.dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
            .surface = self.surf,
            .minImageCount = img_c,
            .imageFormat = self.fmt.format,
            .imageColorSpace = self.fmt.colorSpace,
            .imageExtent = self.ext,
            .imageArrayLayers = 1,
            .imageUsage = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT,
            .preTransform = caps.currentTransform,
            .compositeAlpha = c.VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR,
            .presentMode = c.VK_PRESENT_MODE_FIFO_KHR,
            .clipped = 1,
        }, null, &self.sc));
        self.cnt = self.imgs.len;
        const ir = c.vkGetSwapchainImagesKHR(self.dev, self.sc, &self.cnt, &self.imgs);
        if (ir != c.VK_INCOMPLETE) try vk.check(ir);
        for (0..self.cnt) |i| {
            self.views[i] = try vk.createView(self.dev, self.imgs[i], self.fmt.format, c.VK_IMAGE_ASPECT_COLOR_BIT);
        }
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

    // 1. Vulkan 1.3 Instance, Surface, Physical & Logical Device
    var n_ext: u32 = 0;
    const ext = c.glfwGetRequiredInstanceExtensions(&n_ext);
    if (ext == null) return error.VulkanUnavailable;
    const inst = try vk.createInstance("moon-studio", ext[0..n_ext]);
    defer c.vkDestroyInstance(inst, null);

    var surf: c.VkSurfaceKHR = undefined;
    try vk.check(c.glfwCreateWindowSurface(inst, win, null, &surf));
    defer c.vkDestroySurfaceKHR(inst, surf, null);

    var cnt: u32 = 8;
    var devs: [8]c.VkPhysicalDevice = undefined;
    try vk.check(c.vkEnumeratePhysicalDevices(inst, &cnt, &devs));
    var phys: c.VkPhysicalDevice = null;
    var qf: u32 = 0;
    var best: i32 = -1;
    for (devs[0..cnt]) |d| {
        var props: c.VkPhysicalDeviceProperties = undefined;
        c.vkGetPhysicalDeviceProperties(d, &props);
        if (props.apiVersion < (1 << 22) | (3 << 12)) continue;
        const sc_score: i32 = if (props.deviceType == c.VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) 2 else 1;
        var nqf: u32 = 16;
        var qfs: [16]c.VkQueueFamilyProperties = undefined;
        c.vkGetPhysicalDeviceQueueFamilyProperties(d, &nqf, &qfs);
        for (qfs[0..nqf], 0..) |q, qi| {
            var ok: c.VkBool32 = 0;
            _ = c.vkGetPhysicalDeviceSurfaceSupportKHR(d, @intCast(qi), surf, &ok);
            if (ok != 0 and q.queueFlags & c.VK_QUEUE_GRAPHICS_BIT != 0 and sc_score > best) {
                best = sc_score;
                phys = d;
                qf = @intCast(qi);
                break;
            }
        }
    }
    if (phys == null) return error.NoSuitableGpu;
    var mp: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(phys, &mp);

    const prio: f32 = 1;
    const qci: c.VkDeviceQueueCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = qf, .queueCount = 1, .pQueuePriorities = &prio };
    var f13: c.VkPhysicalDeviceVulkan13Features = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1 };
    var dext: [2][*c]const u8 = .{ "VK_KHR_swapchain", undefined };
    const n_dext = vk.addPortabilitySubset(phys, &dext, 1);
    var dev: c.VkDevice = undefined;
    try vk.check(c.vkCreateDevice(phys, &.{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .pNext = &f13, .queueCreateInfoCount = 1, .pQueueCreateInfos = &qci, .enabledExtensionCount = n_dext, .ppEnabledExtensionNames = &dext }, null, &dev));
    defer c.vkDestroyDevice(dev, null);
    var queue: c.VkQueue = undefined;
    c.vkGetDeviceQueue(dev, qf, 0, &queue);

    var cpool: c.VkCommandPool = undefined;
    try vk.check(c.vkCreateCommandPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = qf }, null, &cpool));
    defer c.vkDestroyCommandPool(dev, cpool, null);
    var cmd: c.VkCommandBuffer = undefined;
    try vk.check(c.vkAllocateCommandBuffers(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = cpool, .commandBufferCount = 1 }, &cmd));
    var fence: c.VkFence = undefined;
    try vk.check(c.vkCreateFence(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, .flags = c.VK_FENCE_CREATE_SIGNALED_BIT }, null, &fence));
    defer c.vkDestroyFence(dev, fence, null);
    var sem_acq: c.VkSemaphore = undefined;
    var sem_ren: c.VkSemaphore = undefined;
    try vk.check(c.vkCreateSemaphore(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO }, null, &sem_acq));
    defer c.vkDestroySemaphore(dev, sem_acq, null);
    try vk.check(c.vkCreateSemaphore(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO }, null, &sem_ren));
    defer c.vkDestroySemaphore(dev, sem_ren, null);

    var fmts: [128]c.VkSurfaceFormatKHR = undefined;
    var nf: u32 = fmts.len;
    // MoltenVK lists many HDR colour spaces; VK_INCOMPLETE still fills the array.
    const fr = c.vkGetPhysicalDeviceSurfaceFormatsKHR(phys, surf, &nf, &fmts);
    if (fr != c.VK_INCOMPLETE) try vk.check(fr);
    var sfmt = fmts[0];
    for (fmts[0..nf]) |f| if (f.format == c.VK_FORMAT_B8G8R8A8_UNORM) {
        sfmt = f;
        break;
    };

    // 2. Shared 3D Stage + Reused Main-Game UI Overlay + Swapchain
    var stage = try stage3d.Stage3D.init(gpa, phys, dev, mp, sfmt.format, c.VK_FORMAT_D32_SFLOAT, c.VK_SAMPLE_COUNT_4_BIT, 2, cmd, queue, fence);
    defer {
        _ = c.vkDeviceWaitIdle(dev);
        stage.deinit();
    }
    var ui_ov = try ui_overlay.UiOverlay.init(gpa, dev, mp, sfmt.format);
    defer {
        _ = c.vkDeviceWaitIdle(dev);
        ui_ov.deinit();
    }
    var swap: Swapchain = .{ .dev = dev, .phys = phys, .mp = mp, .surf = surf, .fmt = sfmt };
    try swap.rebuild();
    defer swap.destroy();

    // 3. Non-Blocking Asynchronous Sculpt Worker (24-Thread CPU + Optional Isolated GPU Compute + 6-Slot Partial Upload)
    const gpu_prov: async_worker.GpuProvider = .{
        .acquire_fn = gpuAcquire,
        .hook_fn = gpuHook,
        .release_fn = gpuRelease,
    };
    var worker = try async_worker.AsyncSculptWorker.init(gpa, io, g_st.params, g_st.pose, gpu_prov);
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

        // Advance sculpt-process playback animation
        g_st.stepProcess(dt);

        var mx: f64 = 0;
        var my: f64 = 0;
        c.glfwGetCursorPos(win, &mx, &my);
        // GLFW reports the cursor in window points; UI, picking and the swapchain are in framebuffer pixels (2x on Retina).
        var win_w: c_int = 1;
        var win_h: c_int = 1;
        c.glfwGetWindowSize(win, &win_w, &win_h);
        const px_x: f64 = @as(f64, @floatFromInt(swap.ext.width)) / @as(f64, @floatFromInt(@max(win_w, 1)));
        const px_y: f64 = @as(f64, @floatFromInt(swap.ext.height)) / @as(f64, @floatFromInt(@max(win_h, 1)));
        mx *= px_x;
        my *= px_y;
        g_st.cursor_x = mx;
        g_st.cursor_y = my;

        // Build immediate-mode UI frame using the main game's native `ui.zig` (ALWAYS locked at 60fps!)
        var base_ui = ui_ov.beginFrame(
            swap.ext.width,
            swap.ext.height,
            720.0,
            total_t,
            @floatCast(mx),
            @floatCast(my),
            g_in.l_pressed,
            g_in.r_pressed,
        );
        ui_input.down = g_in.l_down;
        ui_input.just_pressed = g_in.l_pressed;
        ui_input.just_released = g_in.l_released;
        ui_input.scroll_y = g_in.scroll_y;
        ui_input.any_slider_changed = false;
        ui_input.slider_committed = false;

        const tel = panel.TelemetryView.fromWorker(worker);
        var su: widgets.StudioUi = .{ .u = &base_ui, .in = &ui_input };
        panel.draw(&su, &g_st, &tel);

        // Route remaining viewport pointer events cleanly (UI panels capture clicks/scroll first!)
        if (g_in.l_pressed and !base_ui.captured and ui_input.active_slider == 0) g_st.orbiting = true;
        if (g_in.r_pressed and !base_ui.captured) g_st.lighting = true;
        if (!g_in.l_down) g_st.orbiting = false;
        if (!g_in.r_down) g_st.lighting = false;

        if (g_st.has_mouse) {
            // Orbit/light speed stays per window point, independent of display scale.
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
        if (!base_ui.captured and @abs(ui_input.scroll_y) > 1e-4) {
            g_st.dist = std.math.clamp(g_st.dist * std.math.pow(f32, 0.88, ui_input.scroll_y), 0.35, 6.5);
        }
        g_st.last_x = mx;
        g_st.last_y = my;
        g_st.has_mouse = true;
        g_in.l_pressed = false;
        g_in.l_released = false;
        g_in.r_pressed = false;
        g_in.scroll_y = 0.0;

        // Non-Blocking Async Sculpt Dispatch (< 1us Latest-Wins submit -> NEVER blocks render loop!)
        const need_skin = g_st.needsSkinSolve();
        const snap_now = worker.snapshot();
        const use_gpu = (g_st.backend == .gpu_compute);
        if (g_st.dirty_mesh or (need_skin and snap_now.skin_stale and !worker.isBusy())) {
            g_st.dirty_mesh = false;
            g_st.dirty_preview = false;
            worker.submit(g_st.params, g_st.pose, 2, need_skin, use_gpu);
        } else if (g_st.dirty_preview) {
            g_st.dirty_preview = false;
            worker.submit(g_st.params, g_st.pose, 1, need_skin, use_gpu);
        }

        // Wait on previous frame fence BEFORE touching GPU vertex/overlay buffers -> zero Vulkan hazards & zero DeviceWaitIdle!
        try vk.check(c.vkWaitForFences(dev, 1, &fence, 1, std.math.maxInt(u64)));
        if (try worker.tryConsumeReady(stage3d.Stage3D, &stage, stage3d.Stage3D.uploadDirtyLayers, &main_trace)) {
            g_st.dirty_overlay = true;
        }
        if (g_st.dirty_overlay) {
            g_st.dirty_overlay = false;
            try overlay_gen.buildOverlay(&ov_bufs, &main_trace, g_st.process.stage, g_st.process.progress, g_st.process.show_guides);
            stage.uploadOverlay(&ov_bufs);
        }

        const snap = worker.snapshot();

        if (g_st.want_diag) {
            g_st.want_diag = false;
            std.debug.print(
                "[Studio Audit] anchor_shift(mean={d:.2}mm max={d:.2}mm) | muscle_gap(mean={d:.3}mm max={d:.3}mm) | fat(muscle={d} bone={d} shift={d:.2}mm) | skin_pen={d:.3}mm\n",
                .{
                    snap.trace_stats.mean_anchor_shift_mm,
                    snap.trace_stats.max_anchor_shift_mm,
                    snap.attach_audit.meanGapMm(),
                    snap.attach_audit.max_gap_mm,
                    snap.trace_stats.fat_muscle_supported,
                    snap.trace_stats.fat_bone_supported,
                    snap.trace_stats.mean_fat_shift_mm,
                    snap.wrap_pen_mm,
                },
            );
        }

        // Camera & optional 3D raycast feedback
        const at = Vec3.init(0, g_st.target_y, 0);
        const eye = at.add(Vec3.init(@sin(g_st.yaw) * @cos(g_st.pitch) * g_st.dist, @sin(g_st.pitch) * g_st.dist, @cos(g_st.yaw) * @cos(g_st.pitch) * g_st.dist));
        const light_dir = Vec3.init(@sin(g_st.light_yaw) * @cos(g_st.light_elev), @sin(g_st.light_elev), @cos(g_st.light_yaw) * @cos(g_st.light_elev)).norm();

        if (g_st.want_feedback) {
            g_st.want_feedback = false;
            const fw = at.sub(eye).norm();
            const rt = fw.cross(Vec3.init(0, 1, 0)).norm();
            const up = rt.cross(fw);
            const aspect = @as(f32, @floatFromInt(swap.ext.width)) / @as(f32, @floatFromInt(swap.ext.height));
            const tan_h = @tan(28.0 * std.math.pi / 360.0);
            const nx: f32 = @floatCast((g_st.cursor_x / @as(f64, @floatFromInt(swap.ext.width))) * 2.0 - 1.0);
            const ny: f32 = @floatCast(1.0 - (g_st.cursor_y / @as(f64, @floatFromInt(swap.ext.height))) * 2.0);
            const rdir = fw.add(rt.mul(nx * aspect * tan_h)).add(up.mul(ny * tan_h)).norm();
            const rh = worker.raycastLayers(
                g_st.layers.bone,
                g_st.layers.muscle,
                g_st.layers.fat,
                g_st.layers.vessel,
                g_st.layers.skin == .opaque_skin,
                eye,
                rdir,
            );
            if (rh.hit) {
                const hp = eye.add(rdir.mul(rh.t));
                std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};
                var buf: [512]u8 = undefined;
                const msg = std.fmt.bufPrint(&buf, "{{ \"region\": \"{s}\", \"world_pos\": [{d:.4}, {d:.4}, {d:.4}], \"camera_yaw_deg\": {d:.1}, \"light_yaw_deg\": {d:.1} }}\n", .{ @tagName(rh.region), hp.x, hp.y, hp.z, g_st.yaw * 180.0 / std.math.pi, g_st.light_yaw * 180.0 / std.math.pi }) catch "";
                std.debug.print("Director Pick -> {s}", .{msg});
                std.Io.Dir.cwd().writeFile(io, .{ .sub_path = "zig-out/studio/feedback.json", .data = msg }) catch {};
            }
        }

        const effective_skin = if (g_st.process.active and g_st.process.stage == .skin_wrap and g_st.process.progress < 0.78)
            stage3d.SkinMode.xray_glass
        else
            g_st.layers.skin;
        const effective_xray = if (g_st.process.active and g_st.process.stage == .skin_wrap)
            std.math.clamp(0.30 + g_st.process.progress * 0.70, 0.25, 0.88)
        else
            g_st.layers.xray_alpha;

        const dark_stage = g_st.process.active or (g_st.layers.skin != .opaque_skin) or (g_st.mode != .toon);
        stage.writePanelUbo(
            0,
            swap.ext.width,
            swap.ext.height,
            .{ .eye = eye, .at = at, .fov_deg = 28.0, .light_dir = light_dir, .light_yaw = g_st.light_yaw, .outline_scale = 0.85 },
            g_st.mode,
            effective_skin,
            effective_xray,
            dark_stage,
            snap.pose.head_fwd,
            snap.pose.head_right,
            snap.pose.head_up,
        );

        // 4. Record & Submit Single Vulkan Frame: 4xMSAA 3D Pass -> Resolve -> 1x Game UI Overlay Pass -> Present
        var img_idx: u32 = 0;
        const acq = c.vkAcquireNextImageKHR(dev, swap.sc, std.math.maxInt(u64), sem_acq, null, &img_idx);
        if (acq == c.VK_ERROR_OUT_OF_DATE_KHR) {
            g_st.resized = true;
            continue;
        }
        try vk.check(c.vkResetFences(dev, 1, &fence));
        try vk.check(c.vkResetCommandPool(dev, cpool, 0));
        try vk.check(c.vkBeginCommandBuffer(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = c.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT }));

        const col_a = c.VK_IMAGE_ASPECT_COLOR_BIT;
        sync.barrier(cmd, swap.imgs[img_idx], col_a, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(cmd, swap.msaa.img, col_a, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(cmd, swap.depth.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, sync.undef(sync.s_depth), sync.s_depth);

        const bg = if (g_st.mode == .silhouette)
            [4]f32{ 1, 1, 1, 1 }
        else if (!g_st.process.active and g_st.layers.skin == .opaque_skin and g_st.mode == .toon)
            [4]f32{ 0.86, 0.88, 0.92, 1 }
        else
            [4]f32{ 0.12, 0.14, 0.18, 1 };

        const ca: c.VkRenderingAttachmentInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
            .imageView = swap.msaa.view,
            .imageLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
            .resolveMode = c.VK_RESOLVE_MODE_AVERAGE_BIT,
            .resolveImageView = swap.views[img_idx],
            .resolveImageLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .clearValue = .{ .color = .{ .float32 = bg } },
        };
        const da: c.VkRenderingAttachmentInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
            .imageView = swap.depth.view,
            .imageLayout = c.VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .clearValue = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } },
        };
        c.vkCmdBeginRendering(cmd, &.{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO,
            .renderArea = .{ .extent = swap.ext },
            .layerCount = 1,
            .colorAttachmentCount = 1,
            .pColorAttachments = &ca,
            .pDepthAttachment = &da,
        });
        sync.setViewport(cmd, swap.ext.width, swap.ext.height);
        if (g_st.page != .vfx) stage.recordPanel(cmd, 0, g_st.mode, g_st.layers, g_st.process, &main_trace, g_st.pitch >= -0.05);
        c.vkCmdEndRendering(cmd);

        // Reuse the main game's native 2D UI pass directly onto the resolved swapchain image!
        sync.barrier(cmd, swap.imgs[img_idx], col_a, sync.s_color, sync.s_blend);
        ui_ov.record(cmd, swap.ext.width, swap.ext.height, swap.views[img_idx]);

        sync.barrier(cmd, swap.imgs[img_idx], col_a, sync.s_blend, .{
            .stage = c.VK_PIPELINE_STAGE_2_BOTTOM_OF_PIPE_BIT,
            .access = 0,
            .layout = c.VK_IMAGE_LAYOUT_PRESENT_SRC_KHR,
        });
        try vk.check(c.vkEndCommandBuffer(cmd));

        const wait_i: c.VkSemaphoreSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = sem_acq, .stageMask = c.VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT };
        const sig_i: c.VkSemaphoreSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = sem_ren, .stageMask = c.VK_PIPELINE_STAGE_2_ALL_GRAPHICS_BIT };
        const cbi: c.VkCommandBufferSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = cmd };
        try vk.check(c.vkQueueSubmit2(queue, 1, &.{ .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2, .waitSemaphoreInfoCount = 1, .pWaitSemaphoreInfos = &wait_i, .commandBufferInfoCount = 1, .pCommandBufferInfos = &cbi, .signalSemaphoreInfoCount = 1, .pSignalSemaphoreInfos = &sig_i }, fence));
        _ = c.vkQueuePresentKHR(queue, &.{ .sType = c.VK_STRUCTURE_TYPE_PRESENT_INFO_KHR, .waitSemaphoreCount = 1, .pWaitSemaphores = &sem_ren, .swapchainCount = 1, .pSwapchains = &swap.sc, .pImageIndices = &img_idx });
    }
}

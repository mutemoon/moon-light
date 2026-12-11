const std = @import("std");
const builtin = @import("builtin");
const c = @import("c");
const win_vk = if (builtin.os.tag == .windows) @import("../win/vulkan.zig") else struct {};
comptime {
    _ = win_vk;
}
const vk = @import("vk.zig");
const sync = @import("sync.zig");
const png = @import("png.zig");

pub const format: c.VkFormat = c.VK_FORMAT_B8G8R8A8_UNORM;

pub const Offscreen = struct {
    inst: c.VkInstance,
    phys: c.VkPhysicalDevice,
    mp: c.VkPhysicalDeviceMemoryProperties,
    max_aniso: f32,
    qf: u32,
    dev: c.VkDevice,
    queue: c.VkQueue,
    cpool: c.VkCommandPool,
    cmd: c.VkCommandBuffer,
    fence: c.VkFence,
    target: vk.Image,
    readback: vk.Buffer,
    w: u32,
    h: u32,

    pub fn init(app_name: [*:0]const u8, w: u32, h: u32) !Offscreen {
        if (builtin.os.tag == .windows and !win_vk.load()) return error.Vulkan;
        var ext: [2][*c]const u8 = undefined;
        var ne: u32 = 0;
        var flags: u32 = 0;
        if (hasInstanceExt("VK_KHR_portability_enumeration")) {
            ext[ne] = "VK_KHR_portability_enumeration";
            ne += 1;
            flags |= c.VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR;
        }
        const app: c.VkApplicationInfo = .{ .sType = c.VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = app_name, .apiVersion = (1 << 22) | (3 << 12) };
        var inst: c.VkInstance = undefined;
        try vk.check(c.vkCreateInstance(&.{ .sType = c.VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .flags = flags, .pApplicationInfo = &app, .enabledExtensionCount = ne, .ppEnabledExtensionNames = &ext }, null, &inst));
        errdefer c.vkDestroyInstance(inst, null);

        var count: u32 = 0;
        try vk.check(c.vkEnumeratePhysicalDevices(inst, &count, null));
        var devs: [8]c.VkPhysicalDevice = undefined;
        count = @min(count, devs.len);
        _ = c.vkEnumeratePhysicalDevices(inst, &count, &devs);
        var phys: c.VkPhysicalDevice = null;
        var qf: u32 = 0;
        var best: i32 = -1;
        for (devs[0..count]) |d| {
            var props: c.VkPhysicalDeviceProperties = undefined;
            c.vkGetPhysicalDeviceProperties(d, &props);
            if (props.apiVersion < (1 << 22) | (3 << 12)) continue;
            const score: i32 = if (props.deviceType == c.VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) 2 else 1;
            var n_qf: u32 = 16;
            var qfs: [16]c.VkQueueFamilyProperties = undefined;
            c.vkGetPhysicalDeviceQueueFamilyProperties(d, &n_qf, &qfs);
            for (qfs[0..n_qf], 0..) |q, i| if (q.queueFlags & c.VK_QUEUE_GRAPHICS_BIT != 0 and score > best) {
                best = score;
                phys = d;
                qf = @intCast(i);
                break;
            };
        }
        if (phys == null) return error.NoSuitableGpu;
        var mp: c.VkPhysicalDeviceMemoryProperties = undefined;
        c.vkGetPhysicalDeviceMemoryProperties(phys, &mp);
        var pfeats: c.VkPhysicalDeviceFeatures = undefined;
        c.vkGetPhysicalDeviceFeatures(phys, &pfeats);
        var pprops: c.VkPhysicalDeviceProperties = undefined;
        c.vkGetPhysicalDeviceProperties(phys, &pprops);
        const max_aniso: f32 = if (pfeats.samplerAnisotropy != 0) @min(pprops.limits.maxSamplerAnisotropy, 16.0) else 1.0;

        const prio: f32 = 1;
        const qci: c.VkDeviceQueueCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = qf, .queueCount = 1, .pQueuePriorities = &prio };
        var f13: c.VkPhysicalDeviceVulkan13Features = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1 };
        const en_feats: c.VkPhysicalDeviceFeatures = .{ .samplerAnisotropy = pfeats.samplerAnisotropy };
        const portability = hasDeviceExt(phys, "VK_KHR_portability_subset");
        var psub: c.VkPhysicalDevicePortabilitySubsetFeaturesKHR = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PORTABILITY_SUBSET_FEATURES_KHR, .mutableComparisonSamplers = 1 };
        if (portability) f13.pNext = &psub;
        const dext = [_][*c]const u8{"VK_KHR_portability_subset"};
        var dev: c.VkDevice = undefined;
        try vk.check(c.vkCreateDevice(phys, &.{
            .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
            .pNext = &f13,
            .queueCreateInfoCount = 1,
            .pQueueCreateInfos = &qci,
            .enabledExtensionCount = if (portability) 1 else 0,
            .ppEnabledExtensionNames = &dext,
            .pEnabledFeatures = &en_feats,
        }, null, &dev));
        errdefer c.vkDestroyDevice(dev, null);
        var queue: c.VkQueue = undefined;
        c.vkGetDeviceQueue(dev, qf, 0, &queue);

        var cpool: c.VkCommandPool = undefined;
        try vk.check(c.vkCreateCommandPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = qf }, null, &cpool));
        errdefer c.vkDestroyCommandPool(dev, cpool, null);
        var cmd: c.VkCommandBuffer = undefined;
        try vk.check(c.vkAllocateCommandBuffers(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = cpool, .commandBufferCount = 1 }, &cmd));
        var fence: c.VkFence = undefined;
        try vk.check(c.vkCreateFence(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, .flags = c.VK_FENCE_CREATE_SIGNALED_BIT }, null, &fence));
        errdefer c.vkDestroyFence(dev, fence, null);

        const target = try vk.createImage(dev, mp, w, h, format, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT, 1, c.VK_IMAGE_ASPECT_COLOR_BIT);
        errdefer vk.destroyImage(dev, target);
        const readback = try vk.createBuffer(dev, mp, @as(usize, w) * h * 4, c.VK_BUFFER_USAGE_TRANSFER_DST_BIT);
        return .{ .inst = inst, .phys = phys, .mp = mp, .max_aniso = max_aniso, .qf = qf, .dev = dev, .queue = queue, .cpool = cpool, .cmd = cmd, .fence = fence, .target = target, .readback = readback, .w = w, .h = h };
    }

    pub fn deinit(o: *Offscreen) void {
        _ = c.vkDeviceWaitIdle(o.dev);
        vk.destroyBuffer(o.dev, o.readback);
        vk.destroyImage(o.dev, o.target);
        c.vkDestroyFence(o.dev, o.fence, null);
        c.vkDestroyCommandPool(o.dev, o.cpool, null);
        c.vkDestroyDevice(o.dev, null);
        c.vkDestroyInstance(o.inst, null);
    }

    pub fn begin(o: *Offscreen) !c.VkCommandBuffer {
        try vk.check(c.vkWaitForFences(o.dev, 1, &o.fence, 1, std.math.maxInt(u64)));
        try vk.check(c.vkResetFences(o.dev, 1, &o.fence));
        try vk.check(c.vkResetCommandPool(o.dev, o.cpool, 0));
        try vk.check(c.vkBeginCommandBuffer(o.cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = c.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT }));
        return o.cmd;
    }

    pub fn submit(o: *Offscreen) !void {
        try vk.check(c.vkEndCommandBuffer(o.cmd));
        const cbi: c.VkCommandBufferSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = o.cmd };
        try vk.check(c.vkQueueSubmit2(o.queue, 1, &.{ .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2, .commandBufferInfoCount = 1, .pCommandBufferInfos = &cbi }, o.fence));
        try vk.check(c.vkWaitForFences(o.dev, 1, &o.fence, 1, std.math.maxInt(u64)));
    }

    pub fn endAndReadback(o: *Offscreen, bgra_out: []u8) !void {
        const col = c.VK_IMAGE_ASPECT_COLOR_BIT;
        sync.barrier(o.cmd, o.target.img, col, sync.s_blend, sync.s_copy_src);
        const copy_back: c.VkBufferImageCopy = .{ .imageSubresource = .{ .aspectMask = col, .layerCount = 1 }, .imageExtent = .{ .width = o.w, .height = o.h, .depth = 1 } };
        c.vkCmdCopyImageToBuffer(o.cmd, o.target.img, sync.s_copy_src.layout, o.readback.buf, 1, &copy_back);
        try o.submit();
        @memcpy(bgra_out, o.readback.ptr[0..bgra_out.len]);
    }
};

pub fn writePng(gpa: std.mem.Allocator, io: std.Io, path: []const u8, bgra: []const u8, w: u32, h: u32) !void {
    const n = @as(usize, w) * h;
    const rgb = try gpa.alloc(u8, n * 3);
    defer gpa.free(rgb);
    for (0..n) |i| {
        rgb[i * 3] = bgra[i * 4 + 2];
        rgb[i * 3 + 1] = bgra[i * 4 + 1];
        rgb[i * 3 + 2] = bgra[i * 4];
    }
    try png.write(gpa, io, path, rgb, w, h);
}

fn hasInstanceExt(name: []const u8) bool {
    var props: [256]c.VkExtensionProperties = undefined;
    var n: u32 = props.len;
    _ = c.vkEnumerateInstanceExtensionProperties(null, &n, &props);
    for (props[0..n]) |*p| if (std.mem.eql(u8, std.mem.sliceTo(&p.extensionName, 0), name)) return true;
    return false;
}

fn hasDeviceExt(phys: c.VkPhysicalDevice, name: []const u8) bool {
    var props: [512]c.VkExtensionProperties = undefined;
    var n: u32 = props.len;
    _ = c.vkEnumerateDeviceExtensionProperties(phys, null, &n, &props);
    for (props[0..n]) |*p| if (std.mem.eql(u8, std.mem.sliceTo(&p.extensionName, 0), name)) return true;
    return false;
}

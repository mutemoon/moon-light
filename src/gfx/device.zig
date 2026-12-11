const std = @import("std");
const c = @import("c");
const platform = @import("../platform.zig");
const R = @import("renderer.zig");
const Renderer = R.Renderer;
const check = R.check;

const MetalSurfaceCreateInfoEXT = extern struct {
    sType: c.VkStructureType = 1000217000,
    pNext: ?*const anyopaque = null,
    flags: u32 = 0,
    pLayer: ?*const anyopaque,
};
const PfnCreateMetalSurfaceEXT = *const fn (c.VkInstance, *const MetalSurfaceCreateInfoEXT, ?*const c.VkAllocationCallbacks, *c.VkSurfaceKHR) callconv(.c) c.VkResult;

pub fn initDevice(r: *Renderer, validate: bool) !void {
    var ext: [16][*c]const u8 = undefined;
    var ne: usize = 0;
    if (platform.is_ios) {
        ext[ne] = "VK_KHR_surface";
        ne += 1;
        ext[ne] = "VK_EXT_metal_surface";
        ne += 1;
    } else {
        var n: u32 = 0;
        const glfw_ext = c.glfwGetRequiredInstanceExtensions(&n);
        if (glfw_ext == null) return error.VulkanUnavailable;
        while (ne < n) : (ne += 1) ext[ne] = glfw_ext[ne];
    }
    var flags: u32 = 0;
    if (instanceExt("VK_KHR_portability_enumeration")) {
        ext[ne] = "VK_KHR_portability_enumeration";
        ne += 1;
        flags |= c.VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR;
    }
    if (validate) {
        ext[ne] = "VK_EXT_debug_utils";
        ne += 1;
    }
    const layers = [_][*c]const u8{"VK_LAYER_KHRONOS_validation"};
    const app: c.VkApplicationInfo = .{ .sType = c.VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = "moon-light", .apiVersion = (1 << 22) | (3 << 12) };
    const ici: c.VkInstanceCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
        .flags = flags,
        .pApplicationInfo = &app,
        .enabledLayerCount = if (validate) 1 else 0,
        .ppEnabledLayerNames = &layers,
        .enabledExtensionCount = @intCast(ne),
        .ppEnabledExtensionNames = &ext,
    };
    try check(c.vkCreateInstance(&ici, null, &r.instance));
    if (validate) {
        const mi: c.VkDebugUtilsMessengerCreateInfoEXT = .{
            .sType = c.VK_STRUCTURE_TYPE_DEBUG_UTILS_MESSENGER_CREATE_INFO_EXT,
            .messageSeverity = c.VK_DEBUG_UTILS_MESSAGE_SEVERITY_WARNING_BIT_EXT | c.VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT,
            .messageType = c.VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT | c.VK_DEBUG_UTILS_MESSAGE_TYPE_GENERAL_BIT_EXT,
            .pfnUserCallback = debugCallback,
        };
        const f: c.PFN_vkCreateDebugUtilsMessengerEXT = @ptrCast(c.vkGetInstanceProcAddr(r.instance, "vkCreateDebugUtilsMessengerEXT"));
        if (f) |create| _ = create(r.instance, &mi, null, &r.messenger);
    }
    if (platform.is_ios) {
        const create_metal: PfnCreateMetalSurfaceEXT = @ptrCast(c.vkGetInstanceProcAddr(r.instance, "vkCreateMetalSurfaceEXT") orelse return error.VulkanUnavailable);
        const sci: MetalSurfaceCreateInfoEXT = .{ .pLayer = r.platform.handle };
        try check(create_metal(r.instance, &sci, null, &r.surface));
    } else {
        try check(c.glfwCreateWindowSurface(r.instance, r.platform.glfwWindow(), null, &r.surface));
    }

    var count: u32 = 0;
    try check(c.vkEnumeratePhysicalDevices(r.instance, &count, null));
    var devs: [8]c.VkPhysicalDevice = undefined;
    count = @min(count, devs.len);
    _ = c.vkEnumeratePhysicalDevices(r.instance, &count, &devs);
    r.phys = null;
    var best: i32 = -1;
    for (devs[0..count]) |d| {
        var props: c.VkPhysicalDeviceProperties = undefined;
        c.vkGetPhysicalDeviceProperties(d, &props);
        if (props.apiVersion < (1 << 22) | (3 << 12)) continue;
        const score: i32 = if (props.deviceType == c.VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) 2 else 1;
        var fams: [16]c.VkQueueFamilyProperties = undefined;
        var nf: u32 = fams.len;
        c.vkGetPhysicalDeviceQueueFamilyProperties(d, &nf, &fams);
        for (fams[0..nf], 0..) |f, i| {
            var ok: c.VkBool32 = 0;
            _ = c.vkGetPhysicalDeviceSurfaceSupportKHR(d, @intCast(i), r.surface, &ok);
            if (ok != 0 and f.queueFlags & c.VK_QUEUE_GRAPHICS_BIT != 0 and score > best) {
                best = score;
                r.phys = d;
                r.family = @intCast(i);
                break;
            }
        }
    }
    if (r.phys == null) return error.NoSuitableGpu;
    c.vkGetPhysicalDeviceMemoryProperties(r.phys, &r.mem_props);
    var pfeats: c.VkPhysicalDeviceFeatures = undefined;
    c.vkGetPhysicalDeviceFeatures(r.phys, &pfeats);
    var pprops: c.VkPhysicalDeviceProperties = undefined;
    c.vkGetPhysicalDeviceProperties(r.phys, &pprops);
    r.max_aniso = if (pfeats.samplerAnisotropy != 0) @min(pprops.limits.maxSamplerAnisotropy, 16.0) else 1.0;

    const prio: f32 = 1;
    const qci: c.VkDeviceQueueCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = r.family, .queueCount = 1, .pQueuePriorities = &prio };
    var f13: c.VkPhysicalDeviceVulkan13Features = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1, .shaderDemoteToHelperInvocation = 1 };
    const en_feats: c.VkPhysicalDeviceFeatures = .{ .samplerAnisotropy = pfeats.samplerAnisotropy };
    const is_sim = @import("builtin").target.abi == .simulator;
    const portability = deviceExt(r, "VK_KHR_portability_subset");
    var psub: c.VkPhysicalDevicePortabilitySubsetFeaturesKHR = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PORTABILITY_SUBSET_FEATURES_KHR, .mutableComparisonSamplers = 1 };
    if (portability and !is_sim) f13.pNext = &psub;
    var dext: [2][*c]const u8 = .{ "VK_KHR_swapchain", "VK_KHR_portability_subset" };
    const dci: c.VkDeviceCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
        .pNext = &f13,
        .queueCreateInfoCount = 1,
        .pQueueCreateInfos = &qci,
        .enabledExtensionCount = if (portability) 2 else 1,
        .ppEnabledExtensionNames = &dext,
        .pEnabledFeatures = &en_feats,
    };
    try check(c.vkCreateDevice(r.phys, &dci, null, &r.dev));
    c.vkGetDeviceQueue(r.dev, r.family, 0, &r.queue);

    var fmts: [64]c.VkSurfaceFormatKHR = undefined;
    var nfmt: u32 = fmts.len;
    _ = c.vkGetPhysicalDeviceSurfaceFormatsKHR(r.phys, r.surface, &nfmt, &fmts);
    r.format = for (fmts[0..nfmt]) |f| {
        if (f.format == c.VK_FORMAT_B8G8R8A8_SRGB and f.colorSpace == c.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) break f;
    } else for (fmts[0..nfmt]) |f| {
        if (f.format == c.VK_FORMAT_R8G8B8A8_SRGB and f.colorSpace == c.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) break f;
    } else return error.NoSrgbSurface;
}

fn debugCallback(_: c.VkDebugUtilsMessageSeverityFlagBitsEXT, _: c.VkDebugUtilsMessageTypeFlagsEXT, d: [*c]const c.VkDebugUtilsMessengerCallbackDataEXT, _: ?*anyopaque) callconv(.c) c.VkBool32 {
    std.debug.print("[vk] {s}\n", .{std.mem.span(d.*.pMessage)});
    return 0;
}

fn instanceExt(name: []const u8) bool {
    var props: [256]c.VkExtensionProperties = undefined;
    var n: u32 = props.len;
    _ = c.vkEnumerateInstanceExtensionProperties(null, &n, &props);
    for (props[0..n]) |*p| if (std.mem.eql(u8, std.mem.sliceTo(&p.extensionName, 0), name)) return true;
    return false;
}

fn deviceExt(r: *Renderer, name: []const u8) bool {
    var props: [512]c.VkExtensionProperties = undefined;
    var n: u32 = props.len;
    _ = c.vkEnumerateDeviceExtensionProperties(r.phys, null, &n, &props);
    for (props[0..n]) |*p| if (std.mem.eql(u8, std.mem.sliceTo(&p.extensionName, 0), name)) return true;
    return false;
}

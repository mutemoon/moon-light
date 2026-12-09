//! Swapchain, HDR/MSAA/depth targets and the bloom chain sizes.
const std = @import("std");
const c = @import("c");
const R = @import("renderer.zig");
const skin_pass = @import("skin_pass.zig");
const Renderer = R.Renderer;
const check = R.check;
const hdr_format = R.hdr_format;
const depth_format = R.depth_format;
const max_bloom_levels = R.bloom_levels;
pub const bloomExtent = skin_pass.bloomExtent;

// ---------------------------------------------------------- swapchain

pub fn destroySwapchainViews(r: *Renderer) void {
    if (r.views.len == 0) return;
    for (r.views) |v| c.vkDestroyImageView(r.dev, v, null);
    for (r.present_sems) |s| c.vkDestroySemaphore(r.dev, s, null);
    r.gpa.free(r.views);
    r.gpa.free(r.images);
    r.gpa.free(r.present_sems);
    r.views = &.{};
    r.destroyImage(r.msaa);
    r.destroyImage(r.hdr);
    for (r.bloom) |b| r.destroyImage(b);
    r.destroyImage(r.depth);
}

pub fn createSwapchain(r: *Renderer) !void {
    _ = c.vkDeviceWaitIdle(r.dev);
    var caps: c.VkSurfaceCapabilitiesKHR = undefined;
    try check(c.vkGetPhysicalDeviceSurfaceCapabilitiesKHR(r.phys, r.surface, &caps));
    var ext = caps.currentExtent;
    if (ext.width == std.math.maxInt(u32)) {
        const fb = r.platform.framebufferSize();
        ext.width = std.math.clamp(fb.w, caps.minImageExtent.width, caps.maxImageExtent.width);
        ext.height = std.math.clamp(fb.h, caps.minImageExtent.height, caps.maxImageExtent.height);
    }
    if (ext.width == 0 or ext.height == 0) return error.Minimized;
    var count = @max(caps.minImageCount + 1, 3);
    if (caps.maxImageCount > 0) count = @min(count, caps.maxImageCount);
    var pm_count: u32 = 0;
    _ = c.vkGetPhysicalDeviceSurfacePresentModesKHR(r.phys, r.surface, &pm_count, null);
    var pms: [16]c.VkPresentModeKHR = undefined;
    const pm_n = @min(pm_count, pms.len);
    if (pm_n > 0) _ = c.vkGetPhysicalDeviceSurfacePresentModesKHR(r.phys, r.surface, &pm_count, &pms);
    var present_mode: c.VkPresentModeKHR = c.VK_PRESENT_MODE_FIFO_KHR;
    for (pms[0..pm_n]) |pm| if (pm == c.VK_PRESENT_MODE_MAILBOX_KHR) {
        present_mode = c.VK_PRESENT_MODE_MAILBOX_KHR;
        break;
    };
    r.fifo = (present_mode == c.VK_PRESENT_MODE_FIFO_KHR);
    const old = r.swapchain;
    const ci: c.VkSwapchainCreateInfoKHR = .{
        .sType = c.VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
        .surface = r.surface,
        .minImageCount = count,
        .imageFormat = r.format.format,
        .imageColorSpace = r.format.colorSpace,
        .imageExtent = ext,
        .imageArrayLayers = 1,
        .imageUsage = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT,
        .preTransform = caps.currentTransform,
        .compositeAlpha = c.VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR,
        .presentMode = present_mode,
        .clipped = 1,
        .oldSwapchain = old,
    };
    var sc: c.VkSwapchainKHR = undefined;
    try check(c.vkCreateSwapchainKHR(r.dev, &ci, null, &sc));
    destroySwapchainViews(r);
    if (old != null) c.vkDestroySwapchainKHR(r.dev, old, null);
    r.swapchain = sc;
    r.extent = ext;
    r.scene_extent = r.profile.sceneExtent(ext);
    const se = r.scene_extent;
    var n: u32 = 0;
    try check(c.vkGetSwapchainImagesKHR(r.dev, sc, &n, null));
    r.images = try r.gpa.alloc(c.VkImage, n);
    r.views = try r.gpa.alloc(c.VkImageView, n);
    r.present_sems = try r.gpa.alloc(c.VkSemaphore, n);
    try check(c.vkGetSwapchainImagesKHR(r.dev, sc, &n, r.images.ptr));
    for (r.images, r.views, r.present_sems) |im, *v, *s| {
        v.* = try r.createView(im, r.format.format, c.VK_IMAGE_ASPECT_COLOR_BIT);
        s.* = try r.createSemaphore();
    }
    const rt = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT;
    r.hdr = try r.createImage(se.width, se.height, hdr_format, rt, 1, c.VK_IMAGE_ASPECT_COLOR_BIT);
    const bl = r.profile.bloom_levels;
    for (0..max_bloom_levels) |i| {
        const e = bloomExtent(se, @min(i, bl - 1));
        r.bloom[i] = try r.createImage(e.width, e.height, hdr_format, rt, 1, c.VK_IMAGE_ASPECT_COLOR_BIT);
    }
    skin_pass.updatePostSets(r.dev, r.sampler, r.hdr, &r.bloom, &r.post_sets);
    const trans: c_int = if (r.profile.transient_msaa_depth) c.VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT else 0;
    r.msaa = try r.createImage(se.width, se.height, hdr_format, @intCast(c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | trans), r.profile.samples, c.VK_IMAGE_ASPECT_COLOR_BIT);
    r.depth = try r.createImage(se.width, se.height, depth_format, @intCast(c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | trans), r.profile.samples, c.VK_IMAGE_ASPECT_DEPTH_BIT);
    r.needs_resize = false;
}

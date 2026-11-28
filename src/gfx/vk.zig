//! Shared Vulkan memory, buffer and image helpers used by both the main renderer and standalone tools.
const std = @import("std");
const c = @import("c");

pub const Buffer = struct { buf: c.VkBuffer, mem: c.VkDeviceMemory, ptr: [*]u8 };
pub const Image = struct { img: c.VkImage, mem: c.VkDeviceMemory, view: c.VkImageView };

pub fn check(r: c.VkResult) !void {
    if (r == c.VK_SUCCESS) return;
    std.debug.print("vulkan error: {d}\n", .{r});
    return error.Vulkan;
}

pub fn memType(mp: c.VkPhysicalDeviceMemoryProperties, bits: u32, want: u32) !u32 {
    for (0..mp.memoryTypeCount) |i| {
        if (bits & (@as(u32, 1) << @intCast(i)) != 0 and mp.memoryTypes[i].propertyFlags & want == want) return @intCast(i);
    }
    return error.NoMemoryType;
}

pub fn createBuffer(dev: c.VkDevice, mp: c.VkPhysicalDeviceMemoryProperties, size: usize, usage: u32) !Buffer {
    var b: Buffer = undefined;
    const ci: c.VkBufferCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = size, .usage = usage };
    try check(c.vkCreateBuffer(dev, &ci, null, &b.buf));
    var req: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(dev, b.buf, &req);
    const host = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    var ai: c.VkMemoryAllocateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = req.size, .memoryTypeIndex = try memType(mp, req.memoryTypeBits, host) };
    const plain = ai.memoryTypeIndex;
    if (usage & c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT != 0) ai.memoryTypeIndex = memType(mp, req.memoryTypeBits, host | c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) catch plain;
    if (c.vkAllocateMemory(dev, &ai, null, &b.mem) != c.VK_SUCCESS) {
        ai.memoryTypeIndex = plain;
        try check(c.vkAllocateMemory(dev, &ai, null, &b.mem));
    }
    try check(c.vkBindBufferMemory(dev, b.buf, b.mem, 0));
    var p: ?*anyopaque = null;
    try check(c.vkMapMemory(dev, b.mem, 0, size, 0, &p));
    b.ptr = @ptrCast(p.?);
    return b;
}

pub fn destroyBuffer(dev: c.VkDevice, b: Buffer) void {
    c.vkDestroyBuffer(dev, b.buf, null);
    c.vkFreeMemory(dev, b.mem, null);
}

pub fn createView(dev: c.VkDevice, img: c.VkImage, format: c.VkFormat, aspect: u32) !c.VkImageView {
    const vi: c.VkImageViewCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = img, .viewType = c.VK_IMAGE_VIEW_TYPE_2D, .format = format, .subresourceRange = .{ .aspectMask = aspect, .levelCount = 1, .layerCount = 1 } };
    var v: c.VkImageView = undefined;
    try check(c.vkCreateImageView(dev, &vi, null, &v));
    return v;
}

pub fn createImage(dev: c.VkDevice, mp: c.VkPhysicalDeviceMemoryProperties, w: u32, h: u32, format: c.VkFormat, usage: u32, smp: u32, aspect: u32) !Image {
    var im: Image = undefined;
    const ci: c.VkImageCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, .imageType = c.VK_IMAGE_TYPE_2D, .format = format, .extent = .{ .width = w, .height = h, .depth = 1 }, .mipLevels = 1, .arrayLayers = 1, .samples = @intCast(smp), .tiling = c.VK_IMAGE_TILING_OPTIMAL, .usage = usage };
    try check(c.vkCreateImage(dev, &ci, null, &im.img));
    var req: c.VkMemoryRequirements = undefined;
    c.vkGetImageMemoryRequirements(dev, im.img, &req);
    const mem_idx = if (usage & c.VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT != 0) memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_LAZILY_ALLOCATED_BIT) catch try memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) else try memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
    const ai: c.VkMemoryAllocateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = req.size, .memoryTypeIndex = mem_idx };
    try check(c.vkAllocateMemory(dev, &ai, null, &im.mem));
    try check(c.vkBindImageMemory(dev, im.img, im.mem, 0));
    im.view = try createView(dev, im.img, format, aspect);
    return im;
}

pub fn destroyImage(dev: c.VkDevice, im: Image) void {
    c.vkDestroyImageView(dev, im.view, null);
    c.vkDestroyImage(dev, im.img, null);
    c.vkFreeMemory(dev, im.mem, null);
}

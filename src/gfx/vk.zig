//! Shared Vulkan memory, buffer, image and graphics pipeline helpers used by the main renderer and standalone tools.
const std = @import("std");
const c = @import("c");

pub const Buffer = struct { buf: c.VkBuffer, mem: c.VkDeviceMemory, ptr: [*]u8 };
pub const Image = struct { img: c.VkImage, mem: c.VkDeviceMemory, view: c.VkImageView };

pub fn check(r: c.VkResult) !void {
    if (r == c.VK_SUCCESS) return;
    std.debug.print("vulkan error: {d}\n", .{r});
    return error.Vulkan;
}

pub fn hasInstanceExt(name: []const u8) bool {
    var props: [256]c.VkExtensionProperties = undefined;
    var n: u32 = props.len;
    _ = c.vkEnumerateInstanceExtensionProperties(null, &n, &props);
    for (props[0..n]) |*p| if (std.mem.eql(u8, std.mem.sliceTo(&p.extensionName, 0), name)) return true;
    return false;
}

pub fn hasDeviceExt(phys: c.VkPhysicalDevice, name: []const u8) bool {
    var props: [512]c.VkExtensionProperties = undefined;
    var n: u32 = props.len;
    _ = c.vkEnumerateDeviceExtensionProperties(phys, null, &n, &props);
    for (props[0..n]) |*p| if (std.mem.eql(u8, std.mem.sliceTo(&p.extensionName, 0), name)) return true;
    return false;
}

/// Vulkan 1.3 instance with `exts` plus portability enumeration when offered (MoltenVK is hidden without it).
pub fn createInstance(app_name: [*c]const u8, exts: []const [*c]const u8) !c.VkInstance {
    var ext: [16][*c]const u8 = undefined;
    @memcpy(ext[0..exts.len], exts);
    var ne = exts.len;
    var flags: u32 = 0;
    if (hasInstanceExt("VK_KHR_portability_enumeration")) {
        ext[ne] = "VK_KHR_portability_enumeration";
        ne += 1;
        flags |= c.VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR;
    }
    const app: c.VkApplicationInfo = .{ .sType = c.VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = app_name, .apiVersion = (1 << 22) | (3 << 12) };
    var inst: c.VkInstance = undefined;
    try check(c.vkCreateInstance(&.{ .sType = c.VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .flags = flags, .pApplicationInfo = &app, .enabledExtensionCount = @intCast(ne), .ppEnabledExtensionNames = &ext }, null, &inst));
    return inst;
}

/// Appends VK_KHR_portability_subset when the device exposes it (the spec requires enabling it). Returns the new count.
pub fn addPortabilitySubset(phys: c.VkPhysicalDevice, ext: [][*c]const u8, n: u32) u32 {
    if (!hasDeviceExt(phys, "VK_KHR_portability_subset")) return n;
    ext[n] = "VK_KHR_portability_subset";
    return n + 1;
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

pub fn createShader(dev: c.VkDevice, comptime raw: []const u8) !c.VkShaderModule {
    const code: [raw.len]u8 align(4) = raw.*;
    const ci: c.VkShaderModuleCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = raw.len, .pCode = @ptrCast(&code) };
    var m: c.VkShaderModule = undefined;
    try check(c.vkCreateShaderModule(dev, &ci, null, &m));
    return m;
}

pub const PipelineDesc = struct {
    strides: []const u32 = &.{},
    per_vertex: bool = false,
    attrs: []const c.VkVertexInputAttributeDescription = &.{},
    strip: bool = false,
    blend: enum { none, alpha, premul, add } = .none,
    samples: u32 = c.VK_SAMPLE_COUNT_1_BIT,
    color_format: c.VkFormat = c.VK_FORMAT_R16G16B16A16_SFLOAT,
    depth_format: c.VkFormat = c.VK_FORMAT_D32_SFLOAT,
    depth_test: bool = true,
    depth_write: bool = true,
    shadow: bool = false,
    cull_back: bool = false,
};

pub fn createPipeline(dev: c.VkDevice, layout: c.VkPipelineLayout, comptime vs_raw: []const u8, comptime fs_raw: ?[]const u8, d: PipelineDesc) !c.VkPipeline {
    const vm = try createShader(dev, vs_raw);
    defer c.vkDestroyShaderModule(dev, vm, null);
    const fm: c.VkShaderModule = if (fs_raw) |f| try createShader(dev, f) else null;
    defer if (fm != null) c.vkDestroyShaderModule(dev, fm, null);
    const stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vm, .pName = "main" },
        .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = fm, .pName = "main" },
    };
    var binds: [2]c.VkVertexInputBindingDescription = undefined;
    for (d.strides, 0..) |s, i| binds[i] = .{
        .binding = @intCast(i),
        .stride = s,
        .inputRate = if (i == 0 and d.per_vertex) c.VK_VERTEX_INPUT_RATE_VERTEX else c.VK_VERTEX_INPUT_RATE_INSTANCE,
    };
    const vi: c.VkPipelineVertexInputStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
        .vertexBindingDescriptionCount = @intCast(d.strides.len),
        .pVertexBindingDescriptions = &binds,
        .vertexAttributeDescriptionCount = @intCast(d.attrs.len),
        .pVertexAttributeDescriptions = d.attrs.ptr,
    };
    const ia: c.VkPipelineInputAssemblyStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
        .topology = if (d.strip) c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP else c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
    };
    const vp: c.VkPipelineViewportStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO, .viewportCount = 1, .scissorCount = 1 };
    const rs: c.VkPipelineRasterizationStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
        .polygonMode = c.VK_POLYGON_MODE_FILL,
        .cullMode = if (d.cull_back) c.VK_CULL_MODE_BACK_BIT else c.VK_CULL_MODE_NONE,
        .frontFace = c.VK_FRONT_FACE_COUNTER_CLOCKWISE,
        .lineWidth = 1,
        .depthBiasEnable = if (d.shadow) 1 else 0,
        .depthBiasConstantFactor = 1.5,
        .depthBiasSlopeFactor = 2.0,
    };
    const ms: c.VkPipelineMultisampleStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
        .rasterizationSamples = if (d.shadow or d.depth_format == c.VK_FORMAT_UNDEFINED) c.VK_SAMPLE_COUNT_1_BIT else d.samples,
    };
    const ds: c.VkPipelineDepthStencilStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = @intFromBool(d.depth_test and d.depth_format != c.VK_FORMAT_UNDEFINED),
        .depthWriteEnable = @intFromBool(d.depth_write and d.depth_format != c.VK_FORMAT_UNDEFINED),
        .depthCompareOp = c.VK_COMPARE_OP_LESS_OR_EQUAL,
    };
    const att: c.VkPipelineColorBlendAttachmentState = .{
        .blendEnable = @intFromBool(d.blend != .none),
        .srcColorBlendFactor = if (d.blend == .alpha) c.VK_BLEND_FACTOR_SRC_ALPHA else c.VK_BLEND_FACTOR_ONE,
        .dstColorBlendFactor = if (d.blend == .add) c.VK_BLEND_FACTOR_ONE else c.VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
        .colorBlendOp = c.VK_BLEND_OP_ADD,
        .srcAlphaBlendFactor = c.VK_BLEND_FACTOR_ZERO,
        .dstAlphaBlendFactor = c.VK_BLEND_FACTOR_ONE,
        .alphaBlendOp = c.VK_BLEND_OP_ADD,
        .colorWriteMask = 0xf,
    };
    const cb: c.VkPipelineColorBlendStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO, .attachmentCount = if (d.shadow) 0 else 1, .pAttachments = &att };
    const dyn = [_]c.VkDynamicState{ c.VK_DYNAMIC_STATE_VIEWPORT, c.VK_DYNAMIC_STATE_SCISSOR };
    const dy: c.VkPipelineDynamicStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO, .dynamicStateCount = dyn.len, .pDynamicStates = &dyn };
    var fmt = d.color_format;
    const ri: c.VkPipelineRenderingCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
        .colorAttachmentCount = if (d.shadow) 0 else 1,
        .pColorAttachmentFormats = &fmt,
        .depthAttachmentFormat = d.depth_format,
    };
    const ci: c.VkGraphicsPipelineCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,
        .pNext = &ri,
        .stageCount = if (fs_raw != null) 2 else 1,
        .pStages = &stages,
        .pVertexInputState = &vi,
        .pInputAssemblyState = &ia,
        .pViewportState = &vp,
        .pRasterizationState = &rs,
        .pMultisampleState = &ms,
        .pDepthStencilState = &ds,
        .pColorBlendState = &cb,
        .pDynamicState = &dy,
        .layout = layout,
    };
    var p: c.VkPipeline = undefined;
    try check(c.vkCreateGraphicsPipelines(dev, null, 1, &ci, null, &p));
    return p;
}

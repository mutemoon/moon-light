//! Shader modules and the graphics pipelines for every render pass.
const std = @import("std");
const c = @import("c");
const R = @import("renderer.zig");
const Renderer = R.Renderer;
const sk = @import("../skeleton.zig");
const check = R.check;
const hdr_format = R.hdr_format;
const depth_format = R.depth_format;
const Decal = R.Decal;
const Particle = R.Particle;
const Ribbon = R.Ribbon;
const UiQuad = R.UiQuad;
const Skinned = R.Skinned;

// ---------------------------------------------------------- pipelines

pub fn shader(r: *Renderer, comptime name: []const u8) !c.VkShaderModule {
    const raw = @embedFile(name);
    const code: [raw.len]u8 align(4) = raw.*;
    const ci: c.VkShaderModuleCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = raw.len, .pCode = @ptrCast(&code) };
    var m: c.VkShaderModule = undefined;
    try check(c.vkCreateShaderModule(r.dev, &ci, null, &m));
    return m;
}

pub const PipelineDesc = struct {
    strides: []const u32, // first may be per-vertex
    per_vertex: bool,
    attrs: []const c.VkVertexInputAttributeDescription,
    strip: bool,
    blend: enum { none, alpha, premul, add } = .none,
    post: bool = false, // single-sampled, no depth
    to_swapchain: bool = false,
    depth_test: bool = true,
    depth_write: bool = true,
    shadow: bool = false,
    cull_back: bool = false,
};

pub fn pipeline(r: *Renderer, comptime vs: []const u8, comptime fs: ?[]const u8, d: PipelineDesc) !c.VkPipeline {
    const vm = try shader(r, vs);
    defer c.vkDestroyShaderModule(r.dev, vm, null);
    const fm: c.VkShaderModule = if (fs) |f| try shader(r, f) else null;
    defer if (fm != null) c.vkDestroyShaderModule(r.dev, fm, null);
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
    const ms: c.VkPipelineMultisampleStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO, .rasterizationSamples = if (d.shadow or d.post) c.VK_SAMPLE_COUNT_1_BIT else r.profile.samples };
    const ds: c.VkPipelineDepthStencilStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = @intFromBool(d.depth_test and !d.post),
        .depthWriteEnable = @intFromBool(d.depth_write and !d.post),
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
    const hdr_fmt: c.VkFormat = hdr_format;
    const ri: c.VkPipelineRenderingCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
        .colorAttachmentCount = if (d.shadow) 0 else 1,
        .pColorAttachmentFormats = if (d.to_swapchain) &r.format.format else &hdr_fmt,
        .depthAttachmentFormat = if (d.post) c.VK_FORMAT_UNDEFINED else depth_format,
    };
    const ci: c.VkGraphicsPipelineCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,
        .pNext = &ri,
        .stageCount = if (fs != null) 2 else 1,
        .pStages = &stages,
        .pVertexInputState = &vi,
        .pInputAssemblyState = &ia,
        .pViewportState = &vp,
        .pRasterizationState = &rs,
        .pMultisampleState = &ms,
        .pDepthStencilState = &ds,
        .pColorBlendState = &cb,
        .pDynamicState = &dy,
        .layout = r.layout,
    };
    var p: c.VkPipeline = undefined;
    try check(c.vkCreateGraphicsPipelines(r.dev, null, 1, &ci, null, &p));
    return p;
}

pub fn initPipelines(r: *Renderer) !void {
    const v3 = c.VK_FORMAT_R32G32B32_SFLOAT;
    const v4 = c.VK_FORMAT_R32G32B32A32_SFLOAT;
    const A = c.VkVertexInputAttributeDescription;
    r.p_ground = try pipeline(r, "ground.vert", "ground.frag", .{ .strides = &.{}, .per_vertex = false, .attrs = &.{}, .strip = false });
    var inst: [5]A = undefined;
    for (&inst, 0..) |*a, i| a.* = .{ .location = @intCast(i), .binding = 0, .format = v4, .offset = @intCast(i * 16) };
    r.p_decal = try pipeline(r, "decal.vert", "decal.frag", .{ .strides = &.{@sizeOf(Decal)}, .per_vertex = false, .attrs = inst[0..4], .strip = false, .blend = .premul, .depth_write = false });
    r.p_ui = try pipeline(r, "ui.vert", "ui.frag", .{ .strides = &.{@sizeOf(UiQuad)}, .per_vertex = false, .attrs = &inst, .strip = true, .blend = .alpha, .post = true, .to_swapchain = true });
    const un = c.VK_FORMAT_R8G8B8A8_UNORM;
    const skin_attrs = [_]A{
        .{ .location = 0, .binding = 0, .format = v3, .offset = 0 },
        .{ .location = 4, .binding = 0, .format = c.VK_FORMAT_R8G8B8A8_UINT, .offset = 32 },
        .{ .location = 5, .binding = 0, .format = un, .offset = 36 },
        .{ .location = 6, .binding = 1, .format = v4, .offset = 0 },
        .{ .location = 1, .binding = 0, .format = v3, .offset = 12 },
        .{ .location = 2, .binding = 0, .format = un, .offset = 24 },
        .{ .location = 3, .binding = 0, .format = un, .offset = 28 },
        .{ .location = 7, .binding = 1, .format = v4, .offset = 16 },
        .{ .location = 8, .binding = 1, .format = v4, .offset = 32 },
        .{ .location = 9, .binding = 1, .format = v4, .offset = 48 },
        .{ .location = 10, .binding = 1, .format = c.VK_FORMAT_R32_SFLOAT, .offset = 64 },
    };
    const sstr = [_]u32{ @sizeOf(sk.Vertex), @sizeOf(Skinned) };
    r.p_skin = try pipeline(r, "skin.vert", "skin.frag", .{ .strides = &sstr, .per_vertex = true, .attrs = &skin_attrs, .strip = false, .cull_back = r.profile.cull_back });
    r.p_skin_shadow = try pipeline(r, "skin_shadow.vert", null, .{ .strides = &sstr, .per_vertex = true, .attrs = skin_attrs[0..4], .strip = false, .shadow = true, .cull_back = r.profile.cull_back });
    r.p_particle = try pipeline(r, "particle.vert", "particle.frag", .{ .strides = &.{@sizeOf(Particle)}, .per_vertex = false, .attrs = inst[0..4], .strip = true, .blend = .premul, .depth_write = false });
    r.p_ribbon = try pipeline(r, "ribbon.vert", "ribbon.frag", .{ .strides = &.{@sizeOf(Ribbon)}, .per_vertex = false, .attrs = &inst, .strip = true, .blend = .premul, .depth_write = false });
    const fs: PipelineDesc = .{ .strides = &.{}, .per_vertex = false, .attrs = &.{}, .strip = false, .post = true };
    r.p_down = try pipeline(r, "full.vert", "down.frag", fs);
    var up = fs;
    up.blend = .add;
    r.p_up = try pipeline(r, "full.vert", "up.frag", up);
    var cp = fs;
    cp.to_swapchain = true;
    r.p_composite = try pipeline(r, "full.vert", "composite.frag", cp);
}

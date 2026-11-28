//! Shared Vulkan UI pipeline and draw call used by both the main renderer and the standalone look-ui tool.
const std = @import("std");
const c = @import("c");
const scene = @import("scene.zig");

pub const UiQuad = scene.UiQuad;
pub const max_ui: usize = 8192;

pub fn createShader(dev: c.VkDevice, comptime raw: []const u8) !c.VkShaderModule {
    const code: [raw.len]u8 align(4) = raw.*;
    const ci: c.VkShaderModuleCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
        .codeSize = raw.len,
        .pCode = @ptrCast(&code),
    };
    var m: c.VkShaderModule = undefined;
    if (c.vkCreateShaderModule(dev, &ci, null, &m) != c.VK_SUCCESS) return error.Vulkan;
    return m;
}

pub fn createPipeline(dev: c.VkDevice, layout: c.VkPipelineLayout, color_format: c.VkFormat, comptime vs_raw: []const u8, comptime fs_raw: []const u8) !c.VkPipeline {
    const vm = try createShader(dev, vs_raw);
    defer c.vkDestroyShaderModule(dev, vm, null);
    const fm = try createShader(dev, fs_raw);
    defer c.vkDestroyShaderModule(dev, fm, null);
    const stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vm, .pName = "main" },
        .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = fm, .pName = "main" },
    };
    var attrs: [5]c.VkVertexInputAttributeDescription = undefined;
    for (&attrs, 0..) |*a, i| a.* = .{
        .location = @intCast(i),
        .binding = 0,
        .format = c.VK_FORMAT_R32G32B32A32_SFLOAT,
        .offset = @intCast(i * 16),
    };
    const bind: c.VkVertexInputBindingDescription = .{
        .binding = 0,
        .stride = @sizeOf(UiQuad),
        .inputRate = c.VK_VERTEX_INPUT_RATE_INSTANCE,
    };
    const vi: c.VkPipelineVertexInputStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
        .vertexBindingDescriptionCount = 1,
        .pVertexBindingDescriptions = &bind,
        .vertexAttributeDescriptionCount = attrs.len,
        .pVertexAttributeDescriptions = &attrs,
    };
    const ia: c.VkPipelineInputAssemblyStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
        .topology = c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP,
    };
    const vp: c.VkPipelineViewportStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO,
        .viewportCount = 1,
        .scissorCount = 1,
    };
    const rs: c.VkPipelineRasterizationStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
        .polygonMode = c.VK_POLYGON_MODE_FILL,
        .cullMode = c.VK_CULL_MODE_NONE,
        .frontFace = c.VK_FRONT_FACE_COUNTER_CLOCKWISE,
        .lineWidth = 1,
    };
    const ms: c.VkPipelineMultisampleStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
        .rasterizationSamples = c.VK_SAMPLE_COUNT_1_BIT,
    };
    const ds: c.VkPipelineDepthStencilStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = 0,
        .depthWriteEnable = 0,
    };
    const att: c.VkPipelineColorBlendAttachmentState = .{
        .blendEnable = 1,
        .srcColorBlendFactor = c.VK_BLEND_FACTOR_SRC_ALPHA,
        .dstColorBlendFactor = c.VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
        .colorBlendOp = c.VK_BLEND_OP_ADD,
        .srcAlphaBlendFactor = c.VK_BLEND_FACTOR_ZERO,
        .dstAlphaBlendFactor = c.VK_BLEND_FACTOR_ONE,
        .alphaBlendOp = c.VK_BLEND_OP_ADD,
        .colorWriteMask = 0xf,
    };
    const cb: c.VkPipelineColorBlendStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
        .attachmentCount = 1,
        .pAttachments = &att,
    };
    const dyn = [_]c.VkDynamicState{ c.VK_DYNAMIC_STATE_VIEWPORT, c.VK_DYNAMIC_STATE_SCISSOR };
    const dy: c.VkPipelineDynamicStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO,
        .dynamicStateCount = dyn.len,
        .pDynamicStates = &dyn,
    };
    var fmt = color_format;
    const ri: c.VkPipelineRenderingCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
        .colorAttachmentCount = 1,
        .pColorAttachmentFormats = &fmt,
        .depthAttachmentFormat = c.VK_FORMAT_UNDEFINED,
    };
    const ci: c.VkGraphicsPipelineCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,
        .pNext = &ri,
        .stageCount = stages.len,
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
    if (c.vkCreateGraphicsPipelines(dev, null, 1, &ci, null, &p) != c.VK_SUCCESS) return error.Vulkan;
    return p;
}

pub fn draw(cmd: c.VkCommandBuffer, pipe: c.VkPipeline, vbuf: c.VkBuffer, count: usize) void {
    if (count == 0) return;
    const zero: c.VkDeviceSize = 0;
    c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
    c.vkCmdBindVertexBuffers(cmd, 0, 1, &vbuf, &zero);
    c.vkCmdDraw(cmd, 4, @intCast(count), 0, 0);
}

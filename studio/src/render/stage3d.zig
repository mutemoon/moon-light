const std = @import("std");
const c = @import("c");
const ui_kit = @import("ui_kit");
const compiler = @import("../pipeline/compiler.zig");
const overlay_gen = @import("../pipeline/overlay_gen.zig");
const trace_mod = @import("../anatomy/trace.zig");
const face_tex = @import("../skin/face_tex.zig");

const math = ui_kit.math;
const vk = ui_kit.vk;
const sync = ui_kit.sync;

pub const Vec3 = math.Vec3;
pub const Mat4 = math.Mat4;
pub const StudioVertex = compiler.StudioVertex;
pub const IndexRange = compiler.IndexRange;
pub const OverlayVertex = overlay_gen.OverlayVertex;
pub const SculptStage = trace_mod.SculptStage;
pub const SculptTrace = trace_mod.SculptTrace;

pub const StudioUBO = extern struct { view_proj: Mat4, eye_pos: [4]f32, light_dir: [4]f32, head_fwd: [4]f32, head_right: [4]f32, head_up: [4]f32, params: [4]f32 };

pub const ViewMode = enum(u32) { toon = 0, clay = 1, zebra = 2, geo_normal = 3, wire_clay = 4, silhouette = 5, shade_normal = 6 };
pub const SkinMode = enum(u8) { none = 0, opaque_skin = 1, xray_glass = 2, split_ecorche = 3 };

pub const LayerFlags = struct { bone: bool = false, muscle: bool = false, fat: bool = false, vessel: bool = false, skin: SkinMode = .opaque_skin, xray_alpha: f32 = 0.65 };
pub const ProcessView = struct { active: bool = false, stage: SculptStage = .styled_final, progress: f32 = 1.0, show_guides: bool = true, xray_guides: bool = true };
pub const CameraParams = struct { eye: Vec3, at: Vec3, fov_deg: f32 = 28.0, light_dir: Vec3 = Vec3.init(0.45, 0.55, 0.70), light_yaw: f32 = 0.52, outline_scale: f32 = 0.85 };
pub const DrawSlot = struct { v_off: i32 = 0, i_off: u32 = 0, count: u32 = 0 };

pub fn effectiveSkin(p: ProcessView, l: LayerFlags) struct { skin: SkinMode, xray: f32 } {
    return .{
        .skin = if (p.active and p.stage == .skin_wrap and p.progress < 0.78) SkinMode.xray_glass else l.skin,
        .xray = if (p.active and p.stage == .skin_wrap) std.math.clamp(0.30 + p.progress * 0.70, 0.25, 0.88) else l.xray_alpha,
    };
}

pub fn drawRange(cmd: c.VkCommandBuffer, r: DrawSlot) void {
    if (r.count > 0) c.vkCmdDrawIndexed(cmd, r.count, 1, r.i_off, r.v_off, 0);
}

pub const GpuPick = struct { phys: c.VkPhysicalDevice, qf: u32, mp: c.VkPhysicalDeviceMemoryProperties };

pub fn pickGpu(inst: c.VkInstance, queue_bit: u32, surf: ?c.VkSurfaceKHR) !GpuPick {
    var cnt: u32 = 8;
    var devs: [8]c.VkPhysicalDevice = undefined;
    try vk.check(c.vkEnumeratePhysicalDevices(inst, &cnt, &devs));
    var best_phys: c.VkPhysicalDevice = null;
    var best_qf: u32 = 0;
    var best_score: i32 = -1;
    for (devs[0..cnt]) |d| {
        var props: c.VkPhysicalDeviceProperties = undefined;
        c.vkGetPhysicalDeviceProperties(d, &props);
        if (props.apiVersion < (1 << 22) | (3 << 12)) continue;
        const sc: i32 = if (props.deviceType == c.VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) 2 else 1;
        var nqf: u32 = 16;
        var qfs: [16]c.VkQueueFamilyProperties = undefined;
        c.vkGetPhysicalDeviceQueueFamilyProperties(d, &nqf, &qfs);
        for (qfs[0..nqf], 0..) |q, qi| {
            var ok: c.VkBool32 = 1;
            if (surf) |sf| _ = c.vkGetPhysicalDeviceSurfaceSupportKHR(d, @intCast(qi), sf, &ok);
            if (ok != 0 and (q.queueFlags & queue_bit) != 0 and sc > best_score) {
                best_score = sc;
                best_phys = d;
                best_qf = @intCast(qi);
                break;
            }
        }
    }
    if (best_phys == null) return error.NoSuitableGpu;
    var mp: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(best_phys, &mp);
    return .{ .phys = best_phys, .qf = best_qf, .mp = mp };
}

pub fn createDevice(phys: c.VkPhysicalDevice, qf: u32, with_swapchain: bool, dyn_render: bool) !struct { dev: c.VkDevice, queue: c.VkQueue } {
    const prio: f32 = 1.0;
    const qci: c.VkDeviceQueueCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = qf, .queueCount = 1, .pQueuePriorities = &prio };
    var f13: c.VkPhysicalDeviceVulkan13Features = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = @intFromBool(dyn_render), .synchronization2 = 1 };
    var dext: [2][*c]const u8 = .{ "VK_KHR_swapchain", undefined };
    const n_dext = vk.addPortabilitySubset(phys, &dext, if (with_swapchain) 1 else 0);
    var dev: c.VkDevice = undefined;
    try vk.check(c.vkCreateDevice(phys, &.{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .pNext = &f13, .queueCreateInfoCount = 1, .pQueueCreateInfos = &qci, .enabledExtensionCount = n_dext, .ppEnabledExtensionNames = &dext }, null, &dev));
    var queue: c.VkQueue = undefined;
    c.vkGetDeviceQueue(dev, qf, 0, &queue);
    return .{ .dev = dev, .queue = queue };
}

pub fn createCmdFence(dev: c.VkDevice, qf: u32, signaled: bool) !struct { cpool: c.VkCommandPool, cmd: c.VkCommandBuffer, fence: c.VkFence } {
    var cpool: c.VkCommandPool = undefined;
    try vk.check(c.vkCreateCommandPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = qf }, null, &cpool));
    errdefer c.vkDestroyCommandPool(dev, cpool, null);
    var cmd: c.VkCommandBuffer = undefined;
    try vk.check(c.vkAllocateCommandBuffers(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = cpool, .commandBufferCount = 1 }, &cmd));
    var fence: c.VkFence = undefined;
    try vk.check(c.vkCreateFence(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, .flags = if (signaled) c.VK_FENCE_CREATE_SIGNALED_BIT else 0 }, null, &fence));
    return .{ .cpool = cpool, .cmd = cmd, .fence = fence };
}

pub fn beginCmd(dev: c.VkDevice, cpool: ?c.VkCommandPool, cmd: c.VkCommandBuffer, fence: ?c.VkFence) !void {
    if (fence) |f| {
        try vk.check(c.vkWaitForFences(dev, 1, &f, 1, std.math.maxInt(u64)));
        try vk.check(c.vkResetFences(dev, 1, &f));
    }
    if (cpool) |p| try vk.check(c.vkResetCommandPool(dev, p, 0));
    try vk.check(c.vkBeginCommandBuffer(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = c.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT }));
}

pub fn submitCmd(dev: c.VkDevice, queue: c.VkQueue, cmd: c.VkCommandBuffer, fence: c.VkFence, reset_fence: bool) !void {
    try vk.check(c.vkEndCommandBuffer(cmd));
    if (reset_fence) try vk.check(c.vkResetFences(dev, 1, &fence));
    const cbi: c.VkCommandBufferSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = cmd };
    try vk.check(c.vkQueueSubmit2(queue, 1, &.{ .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2, .commandBufferInfoCount = 1, .pCommandBufferInfos = &cbi }, fence));
    try vk.check(c.vkWaitForFences(dev, 1, &fence, 1, std.math.maxInt(u64)));
}

pub fn memBarrier(cmd: c.VkCommandBuffer, src_stage: u64, src_acc: u64, dst_stage: u64, dst_acc: u64) void {
    const mb: c.VkMemoryBarrier2 = .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_BARRIER_2, .srcStageMask = src_stage, .srcAccessMask = src_acc, .dstStageMask = dst_stage, .dstAccessMask = dst_acc };
    c.vkCmdPipelineBarrier2(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_DEPENDENCY_INFO, .memoryBarrierCount = 1, .pMemoryBarriers = &mb });
}

pub fn createDescSetup(dev: c.VkDevice, binds: []const c.VkDescriptorSetLayoutBinding, max_sets: u32, p_sizes: []const c.VkDescriptorPoolSize, push_size: u32, push_stages: u32) !struct { dsl: c.VkDescriptorSetLayout, layout: c.VkPipelineLayout, dpool: c.VkDescriptorPool } {
    var dsl: c.VkDescriptorSetLayout = undefined;
    try vk.check(c.vkCreateDescriptorSetLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = @intCast(binds.len), .pBindings = binds.ptr }, null, &dsl));
    errdefer c.vkDestroyDescriptorSetLayout(dev, dsl, null);
    const pcr: c.VkPushConstantRange = .{ .stageFlags = push_stages, .offset = 0, .size = push_size };
    var layout: c.VkPipelineLayout = undefined;
    try vk.check(c.vkCreatePipelineLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1, .pSetLayouts = &dsl, .pushConstantRangeCount = if (push_size > 0) 1 else 0, .pPushConstantRanges = if (push_size > 0) &pcr else null }, null, &layout));
    errdefer c.vkDestroyPipelineLayout(dev, layout, null);
    var dpool: c.VkDescriptorPool = undefined;
    try vk.check(c.vkCreateDescriptorPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = max_sets, .poolSizeCount = @intCast(p_sizes.len), .pPoolSizes = p_sizes.ptr }, null, &dpool));
    return .{ .dsl = dsl, .layout = layout, .dpool = dpool };
}

pub fn beginRenderPass(cmd: c.VkCommandBuffer, color_view: c.VkImageView, resolve_view: ?c.VkImageView, depth_view: ?c.VkImageView, ext: c.VkExtent2D, clear_col: ?[4]f32) void {
    const ca: c.VkRenderingAttachmentInfo = .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO, .imageView = color_view, .imageLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL, .resolveMode = if (resolve_view != null) c.VK_RESOLVE_MODE_AVERAGE_BIT else 0, .resolveImageView = resolve_view orelse null, .resolveImageLayout = if (resolve_view != null) c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL else c.VK_IMAGE_LAYOUT_UNDEFINED, .loadOp = if (clear_col != null) c.VK_ATTACHMENT_LOAD_OP_CLEAR else c.VK_ATTACHMENT_LOAD_OP_LOAD, .storeOp = if (resolve_view != null) c.VK_ATTACHMENT_STORE_OP_DONT_CARE else c.VK_ATTACHMENT_STORE_OP_STORE, .clearValue = if (clear_col) |cc| .{ .color = .{ .float32 = cc } } else std.mem.zeroes(c.VkClearValue) };
    const da: c.VkRenderingAttachmentInfo = .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO, .imageView = depth_view orelse null, .imageLayout = c.VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL, .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE, .clearValue = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } } };
    c.vkCmdBeginRendering(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO, .renderArea = .{ .extent = ext }, .layerCount = 1, .colorAttachmentCount = 1, .pColorAttachments = &ca, .pDepthAttachment = if (depth_view != null) &da else null });
}

const PipeCfg = struct { stride: u32 = @sizeOf(StudioVertex), attrs: []const c.VkVertexInputAttributeDescription = &mesh_attrs, topology: u32 = c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, cull: u32 = c.VK_CULL_MODE_NONE, blend: bool = false, depth_test: bool = true, depth_write: bool = true };

fn createPipe(dev: c.VkDevice, layout: c.VkPipelineLayout, color_fmt: c.VkFormat, depth_fmt: c.VkFormat, samples: u32, vm: c.VkShaderModule, fm: c.VkShaderModule, cfg: PipeCfg) !c.VkPipeline {
    const stages = [_]c.VkPipelineShaderStageCreateInfo{ .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vm, .pName = "main" }, .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = fm, .pName = "main" } };
    const bind: c.VkVertexInputBindingDescription = .{ .binding = 0, .stride = cfg.stride, .inputRate = c.VK_VERTEX_INPUT_RATE_VERTEX };
    const att: c.VkPipelineColorBlendAttachmentState = .{ .blendEnable = @intFromBool(cfg.blend), .srcColorBlendFactor = c.VK_BLEND_FACTOR_SRC_ALPHA, .dstColorBlendFactor = c.VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA, .colorBlendOp = c.VK_BLEND_OP_ADD, .srcAlphaBlendFactor = c.VK_BLEND_FACTOR_ONE, .dstAlphaBlendFactor = c.VK_BLEND_FACTOR_ZERO, .alphaBlendOp = c.VK_BLEND_OP_ADD, .colorWriteMask = 0xf };
    const dyn = [_]c.VkDynamicState{ c.VK_DYNAMIC_STATE_VIEWPORT, c.VK_DYNAMIC_STATE_SCISSOR };
    var fmt = color_fmt;
    var pipe: c.VkPipeline = undefined;
    try vk.check(c.vkCreateGraphicsPipelines(dev, null, 1, &.{
        .sType = c.VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,
        .pNext = &c.VkPipelineRenderingCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO, .colorAttachmentCount = 1, .pColorAttachmentFormats = &fmt, .depthAttachmentFormat = depth_fmt },
        .stageCount = stages.len,
        .pStages = &stages,
        .pVertexInputState = &c.VkPipelineVertexInputStateCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO, .vertexBindingDescriptionCount = 1, .pVertexBindingDescriptions = &bind, .vertexAttributeDescriptionCount = @intCast(cfg.attrs.len), .pVertexAttributeDescriptions = cfg.attrs.ptr },
        .pInputAssemblyState = &c.VkPipelineInputAssemblyStateCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO, .topology = cfg.topology },
        .pViewportState = &c.VkPipelineViewportStateCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO, .viewportCount = 1, .scissorCount = 1 },
        .pRasterizationState = &c.VkPipelineRasterizationStateCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO, .polygonMode = c.VK_POLYGON_MODE_FILL, .cullMode = cfg.cull, .frontFace = c.VK_FRONT_FACE_COUNTER_CLOCKWISE, .lineWidth = 1.0 },
        .pMultisampleState = &c.VkPipelineMultisampleStateCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO, .rasterizationSamples = @intCast(samples) },
        .pDepthStencilState = &c.VkPipelineDepthStencilStateCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO, .depthTestEnable = @intFromBool(cfg.depth_test), .depthWriteEnable = @intFromBool(cfg.depth_write), .depthCompareOp = c.VK_COMPARE_OP_LESS_OR_EQUAL },
        .pColorBlendState = &c.VkPipelineColorBlendStateCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO, .attachmentCount = 1, .pAttachments = &att },
        .pDynamicState = &c.VkPipelineDynamicStateCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO, .dynamicStateCount = dyn.len, .pDynamicStates = &dyn },
        .layout = layout,
    }, null, &pipe));
    return pipe;
}

fn attrDesc(comptime T: type, comptime spec_list: anytype) [spec_list.len]c.VkVertexInputAttributeDescription {
    var out: [spec_list.len]c.VkVertexInputAttributeDescription = undefined;
    inline for (spec_list, 0..) |it, i| out[i] = .{ .location = i, .binding = 0, .format = it[1], .offset = @offsetOf(T, it[0]) };
    return out;
}
const mesh_attrs = attrDesc(StudioVertex, .{ .{ "pos", c.VK_FORMAT_R32G32B32_SFLOAT }, .{ "geo_n", c.VK_FORMAT_R32G32B32_SFLOAT }, .{ "shade_n", c.VK_FORMAT_R32G32B32_SFLOAT }, .{ "smooth_n", c.VK_FORMAT_R32G32B32_SFLOAT }, .{ "uv", c.VK_FORMAT_R32G32_SFLOAT }, .{ "quad_uv", c.VK_FORMAT_R32G32_SFLOAT }, .{ "color", c.VK_FORMAT_R32G32B32A32_SFLOAT }, .{ "meta", c.VK_FORMAT_R32G32B32A32_SFLOAT } });
const ov_attrs = attrDesc(OverlayVertex, .{ .{ "pos", c.VK_FORMAT_R32G32B32_SFLOAT }, .{ "color", c.VK_FORMAT_R32G32B32A32_SFLOAT } });

const PipeId = enum(usize) { main, outline, overhair, xray_skin, ov_line_depth, ov_line_xray, ov_tri_depth, ov_tri_xray };

pub const Stage3D = struct {
    gpa: std.mem.Allocator,
    dev: c.VkDevice,
    dsl: c.VkDescriptorSetLayout,
    layout: c.VkPipelineLayout,
    dpool: c.VkDescriptorPool,
    dsets: []c.VkDescriptorSet,
    smp: c.VkSampler,
    pipes: [8]c.VkPipeline,
    sdf_img: vk.Image,
    eye_img: vk.Image,
    ubo_buf: vk.Buffer,
    vbuf: vk.Buffer,
    ibuf: vk.Buffer,
    ov_line_buf: vk.Buffer,
    ov_tri_buf: vk.Buffer,
    vbuf_cap: usize,
    ibuf_cap: usize,
    ov_line_cap: usize,
    ov_tri_cap: usize,
    ov_line_count: u32 = 0,
    ov_tri_count: u32 = 0,
    max_panels: usize,
    ubo_stride: usize,
    slots: [6]DrawSlot = @splat(.{}),
    uploaded_gens: [6]u64 = @splat(0),

    pub fn init(gpa: std.mem.Allocator, phys: c.VkPhysicalDevice, dev: c.VkDevice, mp: c.VkPhysicalDeviceMemoryProperties, color_fmt: c.VkFormat, depth_fmt: c.VkFormat, samples: u32, max_panels: usize, cmd: c.VkCommandBuffer, queue: c.VkQueue, fence: c.VkFence) !Stage3D {
        var props: c.VkPhysicalDeviceProperties = undefined;
        c.vkGetPhysicalDeviceProperties(phys, &props);
        const align_ubo: usize = @max(256, @as(usize, @intCast(props.limits.minUniformBufferOffsetAlignment)));
        const ubo_stride = (@sizeOf(StudioUBO) + align_ubo - 1) & ~(align_ubo - 1);
        const max_draws = max_panels * 3;

        const binds = [_]c.VkDescriptorSetLayoutBinding{
            .{ .binding = 0, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT },
            .{ .binding = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
            .{ .binding = 2, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
        };
        const ps = [_]c.VkDescriptorPoolSize{ .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = @intCast(max_draws) }, .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = @intCast(max_draws * 2) } };
        const ds = try createDescSetup(dev, &binds, @intCast(max_draws), &ps, 0, 0);

        const sh = [3]struct { vs: c.VkShaderModule, fs: c.VkShaderModule }{ .{ .vs = try vk.createShader(dev, @embedFile("toon.vert")), .fs = try vk.createShader(dev, @embedFile("toon.frag")) }, .{ .vs = try vk.createShader(dev, @embedFile("outline.vert")), .fs = try vk.createShader(dev, @embedFile("outline.frag")) }, .{ .vs = try vk.createShader(dev, @embedFile("overlay3d.vert")), .fs = try vk.createShader(dev, @embedFile("overlay3d.frag")) } };
        defer for (sh) |s| {
            c.vkDestroyShaderModule(dev, s.vs, null);
            c.vkDestroyShaderModule(dev, s.fs, null);
        };
        const cfgs = [8]struct { s: u8, cfg: PipeCfg }{
            .{ .s = 0, .cfg = .{ .cull = c.VK_CULL_MODE_BACK_BIT } },
            .{ .s = 1, .cfg = .{ .cull = c.VK_CULL_MODE_FRONT_BIT } },
            .{ .s = 0, .cfg = .{ .blend = true, .depth_test = false, .depth_write = false } },
            .{ .s = 0, .cfg = .{ .cull = c.VK_CULL_MODE_BACK_BIT, .blend = true, .depth_write = false } },
            .{ .s = 2, .cfg = .{ .stride = @sizeOf(OverlayVertex), .attrs = &ov_attrs, .topology = c.VK_PRIMITIVE_TOPOLOGY_LINE_LIST, .blend = true, .depth_write = false } },
            .{ .s = 2, .cfg = .{ .stride = @sizeOf(OverlayVertex), .attrs = &ov_attrs, .topology = c.VK_PRIMITIVE_TOPOLOGY_LINE_LIST, .blend = true, .depth_test = false, .depth_write = false } },
            .{ .s = 2, .cfg = .{ .stride = @sizeOf(OverlayVertex), .attrs = &ov_attrs, .blend = true, .depth_write = false } },
            .{ .s = 2, .cfg = .{ .stride = @sizeOf(OverlayVertex), .attrs = &ov_attrs, .blend = true, .depth_test = false, .depth_write = false } },
        };
        var pipes: [8]c.VkPipeline = undefined;
        for (cfgs, 0..) |it, i| pipes[i] = try createPipe(dev, ds.layout, color_fmt, depth_fmt, samples, sh[it.s].vs, sh[it.s].fs, it.cfg);

        var smp: c.VkSampler = undefined;
        try vk.check(c.vkCreateSampler(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, .magFilter = c.VK_FILTER_LINEAR, .minFilter = c.VK_FILTER_LINEAR, .addressModeU = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE, .addressModeV = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE, .addressModeW = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE }, null, &smp));

        const col_a = c.VK_IMAGE_ASPECT_COLOR_BIT;
        const sdf_img = try vk.createImage(dev, mp, face_tex.SDF_SIZE, face_tex.SDF_SIZE, c.VK_FORMAT_R8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col_a);
        const eye_img = try vk.createImage(dev, mp, face_tex.EYE_SIZE, face_tex.EYE_SIZE, c.VK_FORMAT_R8G8B8A8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col_a);
        const ov_cap: usize = 4 * 1024 * 1024;
        var bufs: [5]vk.Buffer = undefined;
        for ([5]struct { sz: usize, u: u32 }{ .{ .sz = ubo_stride * max_draws, .u = c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT }, .{ .sz = 192 * 1024 * 1024, .u = c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT }, .{ .sz = 32 * 1024 * 1024, .u = c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT }, .{ .sz = ov_cap, .u = c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT }, .{ .sz = ov_cap, .u = c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT } }, 0..) |bs, i| bufs[i] = try vk.createBuffer(dev, mp, bs.sz, bs.u);

        const layouts = try gpa.alloc(c.VkDescriptorSetLayout, max_draws);
        defer gpa.free(layouts);
        @memset(layouts, ds.dsl);
        const dsets = try gpa.alloc(c.VkDescriptorSet, max_draws);
        try vk.check(c.vkAllocateDescriptorSets(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = ds.dpool, .descriptorSetCount = @intCast(max_draws), .pSetLayouts = layouts.ptr }, dsets.ptr));

        const img_i = [2]c.VkDescriptorImageInfo{ .{ .sampler = smp, .imageView = sdf_img.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL }, .{ .sampler = smp, .imageView = eye_img.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL } };
        for (0..max_draws) |di| {
            const bi: c.VkDescriptorBufferInfo = .{ .buffer = bufs[0].buf, .offset = di * ubo_stride, .range = @sizeOf(StudioUBO) };
            const ws = [_]c.VkWriteDescriptorSet{ .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dsets[di], .dstBinding = 0, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .pBufferInfo = &bi }, .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dsets[di], .dstBinding = 1, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &img_i[0] }, .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dsets[di], .dstBinding = 2, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &img_i[1] } };
            c.vkUpdateDescriptorSets(dev, ws.len, &ws, 0, null);
        }

        const sdf_px = try face_tex.generateFaceSdf(gpa);
        defer gpa.free(sdf_px);
        const eye_px = try face_tex.generateEyeAtlas(gpa);
        defer gpa.free(eye_px);
        const stg = try vk.createBuffer(dev, mp, sdf_px.len + eye_px.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        defer vk.destroyBuffer(dev, stg);
        try beginCmd(dev, null, cmd, fence);
        var st_off: usize = 0;
        for ([2]struct { dst: c.VkImage, px: []const u8, sz: u32 }{ .{ .dst = sdf_img.img, .px = sdf_px, .sz = face_tex.SDF_SIZE }, .{ .dst = eye_img.img, .px = eye_px, .sz = face_tex.EYE_SIZE } }) |im| {
            @memcpy(stg.ptr[st_off..][0..im.px.len], im.px);
            sync.toDst(cmd, im.dst, c.VK_IMAGE_LAYOUT_UNDEFINED);
            c.vkCmdCopyBufferToImage(cmd, stg.buf, im.dst, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &.{ .bufferOffset = st_off, .imageSubresource = .{ .aspectMask = col_a, .layerCount = 1 }, .imageExtent = .{ .width = im.sz, .height = im.sz, .depth = 1 } });
            sync.toRead(cmd, im.dst);
            st_off += im.px.len;
        }
        try submitCmd(dev, queue, cmd, fence, false);

        return .{ .gpa = gpa, .dev = dev, .dsl = ds.dsl, .layout = ds.layout, .dpool = ds.dpool, .dsets = dsets, .smp = smp, .pipes = pipes, .sdf_img = sdf_img, .eye_img = eye_img, .ubo_buf = bufs[0], .vbuf = bufs[1], .ibuf = bufs[2], .ov_line_buf = bufs[3], .ov_tri_buf = bufs[4], .vbuf_cap = 192 * 1024 * 1024, .ibuf_cap = 32 * 1024 * 1024, .ov_line_cap = ov_cap, .ov_tri_cap = ov_cap, .max_panels = max_panels, .ubo_stride = ubo_stride };
    }

    pub fn deinit(self: *Stage3D) void {
        self.gpa.free(self.dsets);
        for ([5]vk.Buffer{ self.ov_tri_buf, self.ov_line_buf, self.ibuf, self.vbuf, self.ubo_buf }) |b| vk.destroyBuffer(self.dev, b);
        for ([2]vk.Image{ self.eye_img, self.sdf_img }) |im| vk.destroyImage(self.dev, im);
        c.vkDestroySampler(self.dev, self.smp, null);
        for (self.pipes) |p| c.vkDestroyPipeline(self.dev, p, null);
        c.vkDestroyDescriptorPool(self.dev, self.dpool, null);
        c.vkDestroyPipelineLayout(self.dev, self.layout, null);
        c.vkDestroyDescriptorSetLayout(self.dev, self.dsl, null);
    }

    fn writeSlotBytes(self: *Stage3D, v_base: u32, i_base: u32, verts: []const StudioVertex, indices: []const u32) void {
        if (verts.len > 0) @memcpy(self.vbuf.ptr[@as(usize, v_base) * @sizeOf(StudioVertex) ..][0 .. verts.len * @sizeOf(StudioVertex)], std.mem.sliceAsBytes(verts));
        if (indices.len > 0) @memcpy(self.ibuf.ptr[@as(usize, i_base) * @sizeOf(u32) ..][0 .. indices.len * @sizeOf(u32)], std.mem.sliceAsBytes(indices));
    }

    pub fn uploadMesh(self: *Stage3D, comp: *const compiler.CompiledMesh) void {
        std.debug.assert(std.mem.sliceAsBytes(comp.verts).len <= self.vbuf_cap and std.mem.sliceAsBytes(comp.indices).len <= self.ibuf_cap);
        self.writeSlotBytes(0, 0, comp.verts, comp.indices);
        for ([6]IndexRange{ comp.bone_range, comp.muscle_range, comp.fat_range, comp.vessel_range, comp.skin_range, comp.stage_range }, 0..) |r, i| self.slots[i] = .{ .v_off = 0, .i_off = r.offset, .count = r.count };
        self.uploaded_gens = @splat(0);
    }

    pub fn uploadDirtyLayers(self: *Stage3D, layers: [6]*const compiler.LayerCompiled, gens: [6]u64) void {
        const v_caps = [6]u32{ 720_000, 720_000, 48_000, 48_000, 360_000, 1024 };
        const i_caps = [6]u32{ 1_100_000, 1_080_000, 72_000, 72_000, 560_000, 1536 };
        var v_base: u32 = 0;
        var i_base: u32 = 0;
        for (0..6) |si| {
            const ly = layers[si];
            if (gens[si] != self.uploaded_gens[si] or gens[si] == 0) {
                const vc = @min(ly.verts.len, v_caps[si]);
                const ic = @min(ly.indices.len, i_caps[si]);
                self.writeSlotBytes(v_base, i_base, ly.verts[0..vc], ly.indices[0..ic]);
                self.slots[si] = .{ .v_off = @intCast(v_base), .i_off = i_base, .count = @intCast(ic) };
                self.uploaded_gens[si] = gens[si];
            }
            v_base += v_caps[si];
            i_base += i_caps[si];
        }
    }

    pub fn uploadOverlay(self: *Stage3D, ov: *const overlay_gen.OverlayBuffers) void {
        const nl = @min(ov.lines.items.len, self.ov_line_cap / @sizeOf(OverlayVertex));
        const nt = @min(ov.tris.items.len, self.ov_tri_cap / @sizeOf(OverlayVertex));
        if (nl > 0) @memcpy(self.ov_line_buf.ptr[0 .. nl * @sizeOf(OverlayVertex)], std.mem.sliceAsBytes(ov.lines.items[0..nl]));
        if (nt > 0) @memcpy(self.ov_tri_buf.ptr[0 .. nt * @sizeOf(OverlayVertex)], std.mem.sliceAsBytes(ov.tris.items[0..nt]));
        self.ov_line_count = @intCast(nl);
        self.ov_tri_count = @intCast(nt);
    }

    pub fn writePanelUbo(self: *Stage3D, panel_idx: usize, w: u32, h: u32, cam: CameraParams, mode: ViewMode, skin_mode: SkinMode, xray_alpha: f32, dark_stage: bool, head_fwd: Vec3, head_right: Vec3, head_up: Vec3) void {
        std.debug.assert(panel_idx < self.max_panels);
        const aspect = @as(f32, @floatFromInt(@max(w, 1))) / @as(f32, @floatFromInt(@max(h, 1)));
        const proj = Mat4.perspective(cam.fov_deg * std.math.pi / 180.0, aspect, 0.04, 25.0);
        const view = Mat4.lookAt(cam.eye, cam.at, Vec3.init(0, 1, 0));
        const l = cam.light_dir.norm();
        var ubo: StudioUBO = .{ .view_proj = proj.mul(view), .eye_pos = .{ cam.eye.x, cam.eye.y, cam.eye.z, @floatFromInt(@backingInt(mode)) }, .light_dir = .{ l.x, l.y, l.z, cam.light_yaw }, .head_fwd = .{ head_fwd.x, head_fwd.y, head_fwd.z, cam.outline_scale }, .head_right = .{ head_right.x, head_right.y, head_right.z, @floatFromInt(h) }, .head_up = .{ head_up.x, head_up.y, head_up.z, if (dark_stage) 1.0 else 0.0 }, .params = .{ 0.85, 0.90, 0.0, if (skin_mode == .split_ecorche) -1.0 else 0.0 } };
        const base = panel_idx * 3;
        const p2s = [3][2]f32{ .{ 0.0, if (skin_mode == .split_ecorche) -1.0 else 0.0 }, .{ 0.50, if (skin_mode == .split_ecorche) -1.0 else 0.0 }, .{ 0.0, xray_alpha } };
        for (p2s, 0..) |pv, oi| {
            ubo.params[2] = pv[0];
            ubo.params[3] = pv[1];
            @memcpy(self.ubo_buf.ptr[(base + oi) * self.ubo_stride ..][0..@sizeOf(StudioUBO)], std.mem.asBytes(&ubo));
        }
    }

    fn computeBoneSubRange(self: *const Stage3D, tr: ?*const SculptTrace, progress: f32) DrawSlot {
        const slot = self.slots[0];
        const trace = tr orelse return slot;
        const p = std.math.clamp(progress, 0.0, 1.0);
        const ri: usize = @min(4, @as(usize, @intFromFloat(@ceil(p * 5.0))) -| 1);
        const bp = trace.bone_parts[ri];
        const total_quads = bp.quad_start + @min(@as(u32, @intFromFloat(@ceil(@as(f32, @floatFromInt(bp.quad_count)) * std.math.clamp(p * 5.0 - @as(f32, @floatFromInt(ri)), 0.08, 1.0)))), bp.quad_count);
        return .{ .v_off = slot.v_off, .i_off = slot.i_off, .count = @min(total_quads * 6, slot.count) };
    }

    fn computeItemSubRange(slot: DrawSlot, items: anytype, progress: f32) DrawSlot {
        if (items.len == 0) return slot;
        const p = std.math.clamp(progress, 0.0, 1.0);
        if (p >= 0.999) return slot;
        const show = @min(items.len, @max(1, @as(usize, @intFromFloat(@ceil(p * @as(f32, @floatFromInt(items.len)))))));
        const last = items[show - 1];
        return .{ .v_off = slot.v_off, .i_off = slot.i_off, .count = @min((last.quad_start + last.quad_count) * 6, slot.count) };
    }

    inline fn bindPipe(self: *const Stage3D, cmd: c.VkCommandBuffer, id: PipeId) void {
        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.pipes[@backingInt(id)]);
    }

    inline fn bindDsetAndPipe(self: *const Stage3D, cmd: c.VkCommandBuffer, dset_idx: usize, pid: PipeId) void {
        c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dsets[dset_idx], 0, null);
        self.bindPipe(cmd, pid);
    }

    pub fn recordPanel(self: *const Stage3D, cmd: c.VkCommandBuffer, panel_idx: usize, mode: ViewMode, layers: LayerFlags, proc: ProcessView, trace: ?*const SculptTrace, draw_stage: bool) void {
        const base = panel_idx * 3;
        const voff: u64 = 0;
        c.vkCmdBindVertexBuffers(cmd, 0, 1, &self.vbuf.buf, &voff);
        c.vkCmdBindIndexBuffer(cmd, self.ibuf.buf, 0, c.VK_INDEX_TYPE_UINT32);
        self.bindDsetAndPipe(cmd, base, .main);

        var vis: [5]DrawSlot = @splat(.{});
        var out_vis: [3]DrawSlot = @splat(.{});
        var do_overhair = false;
        var do_xray = false;
        if (!proc.active or proc.stage == .styled_final) {
            for ([4]bool{ layers.bone, layers.muscle, layers.fat, layers.vessel }, 0..) |on, i| if (on) {
                vis[i] = self.slots[i];
            };
            const opq = layers.skin == .opaque_skin or layers.skin == .split_ecorche;
            if (opq) vis[4] = self.slots[4];
            if (mode == .toon) {
                out_vis = .{ vis[0], vis[1], vis[4] };
                do_overhair = opq;
            }
            do_xray = (layers.skin == .xray_glass);
        } else {
            switch (proc.stage) {
                .blueprint => {},
                .bones => vis[0] = self.computeBoneSubRange(trace, proc.progress),
                .bone_anchors, .muscle_paths => vis[0] = self.slots[0],
                .muscles => {
                    vis[0] = self.slots[0];
                    vis[1] = if (trace) |tr| computeItemSubRange(self.slots[1], tr.muscles.items, proc.progress) else self.slots[1];
                },
                .fat_attach => {
                    vis[0..2].* = self.slots[0..2].*;
                    vis[2] = if (trace) |tr| computeItemSubRange(self.slots[2], tr.fats.items, proc.progress) else self.slots[2];
                },
                .skin_wrap => {
                    vis[0..4].* = self.slots[0..4].*;
                    if (proc.progress >= 0.78) vis[4] = self.slots[4] else do_xray = true;
                },
                .styled_final => unreachable,
            }
            if (mode == .toon and proc.stage != .skin_wrap) out_vis = .{ vis[0], vis[1], .{} };
        }

        for (vis) |slot| drawRange(cmd, slot);
        if (draw_stage) drawRange(cmd, self.slots[5]);
        if (out_vis[0].count > 0 or out_vis[1].count > 0 or out_vis[2].count > 0) {
            self.bindPipe(cmd, .outline);
            for (out_vis) |slot| drawRange(cmd, slot);
        }
        if (do_overhair) {
            self.bindDsetAndPipe(cmd, base + 1, .overhair);
            drawRange(cmd, self.slots[4]);
        }
        if (do_xray) {
            self.bindDsetAndPipe(cmd, base + 2, .xray_skin);
            drawRange(cmd, self.slots[4]);
        }
        if (proc.active and proc.show_guides and (self.ov_line_count > 0 or self.ov_tri_count > 0)) {
            c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dsets[base], 0, null);
            for ([2]struct { cnt: u32, buf: c.VkBuffer, pid: PipeId }{ .{ .cnt = self.ov_line_count, .buf = self.ov_line_buf.buf, .pid = if (proc.xray_guides) .ov_line_xray else .ov_line_depth }, .{ .cnt = self.ov_tri_count, .buf = self.ov_tri_buf.buf, .pid = if (proc.xray_guides) .ov_tri_xray else .ov_tri_depth } }) |ov| if (ov.cnt > 0) {
                c.vkCmdBindVertexBuffers(cmd, 0, 1, &ov.buf, &voff);
                self.bindPipe(cmd, ov.pid);
                c.vkCmdDraw(cmd, ov.cnt, 1, 0, 0);
            };
        }
    }
};

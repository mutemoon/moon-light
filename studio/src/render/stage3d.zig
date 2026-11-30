//! Shared Vulkan 1.3 3D Studio Rendering Stage (`render/stage3d.zig`).
//! Used identically by BOTH the interactive director (`app/view_main.zig`) and the headless diagnostic observatory (`render/offscreen.zig`)
//! so zero Vulkan pipeline/descriptor/geometry code is ever duplicated!
//!
//! Supports:
//!   - 4x MSAA + D32 Depth 5-Layer Anatomy & 3-Render-2 rendering (main, outline, over-hair brow, X-Ray glass skin)
//!   - Progressive Sculpt-Process Playback (per-region bone reveal, per-muscle growth, per-fat-pad attachment)
//!   - 3D Causal Provenance Overlays (`overlay3d.{vert,frag}`: lines & octahedron markers in depth + xray passes)
const std = @import("std");
const c = @import("c");
const math = @import("ui_kit").math;
const ui_kit = @import("ui_kit");
const compiler = @import("../pipeline/compiler.zig");
const overlay_gen = @import("../pipeline/overlay_gen.zig");
const trace_mod = @import("../anatomy/trace.zig");
const face_tex = @import("../skin/face_tex.zig");

const vk = ui_kit.vk;
const sync = ui_kit.sync;

pub const Vec3 = math.Vec3;
pub const Mat4 = math.Mat4;
pub const StudioVertex = compiler.StudioVertex;
pub const IndexRange = compiler.IndexRange;
pub const OverlayVertex = overlay_gen.OverlayVertex;
pub const SculptStage = trace_mod.SculptStage;
pub const SculptTrace = trace_mod.SculptTrace;

pub const StudioUBO = extern struct {
    view_proj: Mat4,
    eye_pos: [4]f32, // xyz = camera, w = view_mode
    light_dir: [4]f32, // xyz = normalized sun dir, w = yaw
    head_fwd: [4]f32, // xyz = head forward, w = outline_scale
    head_right: [4]f32, // xyz = head right (+x), w = screen_h
    head_up: [4]f32, // xyz = head up (+y), w = reserved
    params: [4]f32, // x = rim_str, y = sss_str, z = over_hair_alpha, w = xray_skin_alpha (>0 glass, <-0.5 split)
};

pub const ViewMode = enum(u32) {
    toon = 0,
    clay = 1,
    zebra = 2,
    geo_normal = 3,
    wire_clay = 4,
    silhouette = 5,
    shade_normal = 6,

    pub fn label(self: ViewMode) []const u8 {
        return switch (self) {
            .toon => "3渲2/解剖",
            .clay => "泥塑",
            .zebra => "斑马纹",
            .geo_normal => "几何法线",
            .wire_clay => "四边线框",
            .silhouette => "纯黑剪影",
            .shade_normal => "编译法线",
        };
    }
};

pub const SkinMode = enum(u8) {
    none = 0,
    opaque_skin = 1,
    xray_glass = 2,
    split_ecorche = 3,

    pub fn label(self: SkinMode) []const u8 {
        return switch (self) {
            .none => "隐藏表皮",
            .opaque_skin => "实体表皮",
            .xray_glass => "透视玻璃皮",
            .split_ecorche => "对半剥皮",
        };
    }
};

pub const LayerFlags = struct {
    bone: bool = false,
    muscle: bool = false,
    fat: bool = false,
    vessel: bool = false,
    skin: SkinMode = .opaque_skin,
    xray_alpha: f32 = 0.65,
};

pub const ProcessView = struct {
    active: bool = false,
    stage: SculptStage = .styled_final,
    progress: f32 = 1.0,
    show_guides: bool = true,
    xray_guides: bool = true,
};

pub const CameraParams = struct {
    eye: Vec3,
    at: Vec3,
    fov_deg: f32 = 28.0,
    light_dir: Vec3 = Vec3.init(0.45, 0.55, 0.70),
    light_yaw: f32 = 0.52,
    outline_scale: f32 = 0.85,
};

pub const DrawSlot = struct {
    v_off: i32 = 0,
    i_off: u32 = 0,
    count: u32 = 0,
};

pub fn drawRange(cmd: c.VkCommandBuffer, r: DrawSlot) void {
    if (r.count > 0) c.vkCmdDrawIndexed(cmd, r.count, 1, r.i_off, r.v_off, 0);
}

fn createMeshPipeline(
    dev: c.VkDevice,
    layout: c.VkPipelineLayout,
    color_fmt: c.VkFormat,
    depth_fmt: c.VkFormat,
    samples: u32,
    comptime vs_raw: []const u8,
    comptime fs_raw: []const u8,
    cull_mode: u32,
    alpha_blend: bool,
    depth_test: bool,
    depth_write: bool,
) !c.VkPipeline {
    const vm = try vk.createShader(dev, vs_raw);
    defer c.vkDestroyShaderModule(dev, vm, null);
    const fm = try vk.createShader(dev, fs_raw);
    defer c.vkDestroyShaderModule(dev, fm, null);

    const stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vm, .pName = "main" },
        .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = fm, .pName = "main" },
    };
    const bind: c.VkVertexInputBindingDescription = .{
        .binding = 0,
        .stride = @sizeOf(StudioVertex),
        .inputRate = c.VK_VERTEX_INPUT_RATE_VERTEX,
    };
    const attrs = [_]c.VkVertexInputAttributeDescription{
        .{ .location = 0, .binding = 0, .format = c.VK_FORMAT_R32G32B32_SFLOAT, .offset = @offsetOf(StudioVertex, "pos") },
        .{ .location = 1, .binding = 0, .format = c.VK_FORMAT_R32G32B32_SFLOAT, .offset = @offsetOf(StudioVertex, "geo_n") },
        .{ .location = 2, .binding = 0, .format = c.VK_FORMAT_R32G32B32_SFLOAT, .offset = @offsetOf(StudioVertex, "shade_n") },
        .{ .location = 3, .binding = 0, .format = c.VK_FORMAT_R32G32B32_SFLOAT, .offset = @offsetOf(StudioVertex, "smooth_n") },
        .{ .location = 4, .binding = 0, .format = c.VK_FORMAT_R32G32_SFLOAT, .offset = @offsetOf(StudioVertex, "uv") },
        .{ .location = 5, .binding = 0, .format = c.VK_FORMAT_R32G32_SFLOAT, .offset = @offsetOf(StudioVertex, "quad_uv") },
        .{ .location = 6, .binding = 0, .format = c.VK_FORMAT_R32G32B32A32_SFLOAT, .offset = @offsetOf(StudioVertex, "color") },
        .{ .location = 7, .binding = 0, .format = c.VK_FORMAT_R32G32B32A32_SFLOAT, .offset = @offsetOf(StudioVertex, "meta") },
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
        .topology = c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
    };
    const vp: c.VkPipelineViewportStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO, .viewportCount = 1, .scissorCount = 1 };
    const rs: c.VkPipelineRasterizationStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
        .polygonMode = c.VK_POLYGON_MODE_FILL,
        .cullMode = cull_mode,
        .frontFace = c.VK_FRONT_FACE_COUNTER_CLOCKWISE,
        .lineWidth = 1.0,
    };
    const ms: c.VkPipelineMultisampleStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO, .rasterizationSamples = @intCast(samples) };
    const ds: c.VkPipelineDepthStencilStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = @intFromBool(depth_test),
        .depthWriteEnable = @intFromBool(depth_write),
        .depthCompareOp = c.VK_COMPARE_OP_LESS_OR_EQUAL,
    };
    const att: c.VkPipelineColorBlendAttachmentState = .{
        .blendEnable = @intFromBool(alpha_blend),
        .srcColorBlendFactor = c.VK_BLEND_FACTOR_SRC_ALPHA,
        .dstColorBlendFactor = c.VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
        .colorBlendOp = c.VK_BLEND_OP_ADD,
        .srcAlphaBlendFactor = c.VK_BLEND_FACTOR_ONE,
        .dstAlphaBlendFactor = c.VK_BLEND_FACTOR_ZERO,
        .alphaBlendOp = c.VK_BLEND_OP_ADD,
        .colorWriteMask = 0xf,
    };
    const cb: c.VkPipelineColorBlendStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO, .attachmentCount = 1, .pAttachments = &att };
    const dyn = [_]c.VkDynamicState{ c.VK_DYNAMIC_STATE_VIEWPORT, c.VK_DYNAMIC_STATE_SCISSOR };
    const dy: c.VkPipelineDynamicStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO, .dynamicStateCount = dyn.len, .pDynamicStates = &dyn };
    var fmt = color_fmt;
    const ri: c.VkPipelineRenderingCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
        .colorAttachmentCount = 1,
        .pColorAttachmentFormats = &fmt,
        .depthAttachmentFormat = depth_fmt,
    };
    var pipe: c.VkPipeline = undefined;
    try vk.check(c.vkCreateGraphicsPipelines(dev, null, 1, &.{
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
    }, null, &pipe));
    return pipe;
}

fn createOverlayPipeline(
    dev: c.VkDevice,
    layout: c.VkPipelineLayout,
    color_fmt: c.VkFormat,
    depth_fmt: c.VkFormat,
    samples: u32,
    topology: u32,
    depth_test: bool,
) !c.VkPipeline {
    const vm = try vk.createShader(dev, @embedFile("overlay3d.vert"));
    defer c.vkDestroyShaderModule(dev, vm, null);
    const fm = try vk.createShader(dev, @embedFile("overlay3d.frag"));
    defer c.vkDestroyShaderModule(dev, fm, null);

    const stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vm, .pName = "main" },
        .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = fm, .pName = "main" },
    };
    const bind: c.VkVertexInputBindingDescription = .{
        .binding = 0,
        .stride = @sizeOf(OverlayVertex),
        .inputRate = c.VK_VERTEX_INPUT_RATE_VERTEX,
    };
    const attrs = [_]c.VkVertexInputAttributeDescription{
        .{ .location = 0, .binding = 0, .format = c.VK_FORMAT_R32G32B32_SFLOAT, .offset = @offsetOf(OverlayVertex, "pos") },
        .{ .location = 1, .binding = 0, .format = c.VK_FORMAT_R32G32B32A32_SFLOAT, .offset = @offsetOf(OverlayVertex, "color") },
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
        .topology = topology,
    };
    const vp: c.VkPipelineViewportStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO, .viewportCount = 1, .scissorCount = 1 };
    const rs: c.VkPipelineRasterizationStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
        .polygonMode = c.VK_POLYGON_MODE_FILL,
        .cullMode = c.VK_CULL_MODE_NONE,
        .frontFace = c.VK_FRONT_FACE_COUNTER_CLOCKWISE,
        .lineWidth = 1.0,
    };
    const ms: c.VkPipelineMultisampleStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO, .rasterizationSamples = @intCast(samples) };
    const ds: c.VkPipelineDepthStencilStateCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = @intFromBool(depth_test),
        .depthWriteEnable = 0,
        .depthCompareOp = c.VK_COMPARE_OP_LESS_OR_EQUAL,
    };
    const att: c.VkPipelineColorBlendAttachmentState = .{
        .blendEnable = 1,
        .srcColorBlendFactor = c.VK_BLEND_FACTOR_SRC_ALPHA,
        .dstColorBlendFactor = c.VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
        .colorBlendOp = c.VK_BLEND_OP_ADD,
        .srcAlphaBlendFactor = c.VK_BLEND_FACTOR_ONE,
        .dstAlphaBlendFactor = c.VK_BLEND_FACTOR_ZERO,
        .alphaBlendOp = c.VK_BLEND_OP_ADD,
        .colorWriteMask = 0xf,
    };
    const cb: c.VkPipelineColorBlendStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO, .attachmentCount = 1, .pAttachments = &att };
    const dyn = [_]c.VkDynamicState{ c.VK_DYNAMIC_STATE_VIEWPORT, c.VK_DYNAMIC_STATE_SCISSOR };
    const dy: c.VkPipelineDynamicStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO, .dynamicStateCount = dyn.len, .pDynamicStates = &dyn };
    var fmt = color_fmt;
    const ri: c.VkPipelineRenderingCreateInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
        .colorAttachmentCount = 1,
        .pColorAttachmentFormats = &fmt,
        .depthAttachmentFormat = depth_fmt,
    };
    var pipe: c.VkPipeline = undefined;
    try vk.check(c.vkCreateGraphicsPipelines(dev, null, 1, &.{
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
    }, null, &pipe));
    return pipe;
}

pub const Stage3D = struct {
    gpa: std.mem.Allocator,
    dev: c.VkDevice,
    dsl: c.VkDescriptorSetLayout,
    layout: c.VkPipelineLayout,
    dpool: c.VkDescriptorPool,
    dsets: []c.VkDescriptorSet,
    smp: c.VkSampler,
    p_main: c.VkPipeline,
    p_outline: c.VkPipeline,
    p_overhair: c.VkPipeline,
    p_xray_skin: c.VkPipeline,
    p_ov_line_depth: c.VkPipeline,
    p_ov_line_xray: c.VkPipeline,
    p_ov_tri_depth: c.VkPipeline,
    p_ov_tri_xray: c.VkPipeline,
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
    bone_r: DrawSlot = .{},
    muscle_r: DrawSlot = .{},
    fat_r: DrawSlot = .{},
    vessel_r: DrawSlot = .{},
    skin_r: DrawSlot = .{},
    stage_r: DrawSlot = .{},
    uploaded_gens: [6]u64 = @splat(0),

    pub fn init(
        gpa: std.mem.Allocator,
        phys: c.VkPhysicalDevice,
        dev: c.VkDevice,
        mp: c.VkPhysicalDeviceMemoryProperties,
        color_fmt: c.VkFormat,
        depth_fmt: c.VkFormat,
        samples: u32,
        max_panels: usize,
        cmd: c.VkCommandBuffer,
        queue: c.VkQueue,
        fence: c.VkFence,
    ) !Stage3D {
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
        var dsl: c.VkDescriptorSetLayout = undefined;
        try vk.check(c.vkCreateDescriptorSetLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = binds.len, .pBindings = &binds }, null, &dsl));
        var layout: c.VkPipelineLayout = undefined;
        try vk.check(c.vkCreatePipelineLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1, .pSetLayouts = &dsl }, null, &layout));

        const p_main = try createMeshPipeline(dev, layout, color_fmt, depth_fmt, samples, @embedFile("toon.vert"), @embedFile("toon.frag"), c.VK_CULL_MODE_BACK_BIT, false, true, true);
        const p_outline = try createMeshPipeline(dev, layout, color_fmt, depth_fmt, samples, @embedFile("outline.vert"), @embedFile("outline.frag"), c.VK_CULL_MODE_FRONT_BIT, false, true, true);
        const p_overhair = try createMeshPipeline(dev, layout, color_fmt, depth_fmt, samples, @embedFile("toon.vert"), @embedFile("toon.frag"), c.VK_CULL_MODE_NONE, true, false, false);
        const p_xray_skin = try createMeshPipeline(dev, layout, color_fmt, depth_fmt, samples, @embedFile("toon.vert"), @embedFile("toon.frag"), c.VK_CULL_MODE_BACK_BIT, true, true, false);
        const p_ov_line_depth = try createOverlayPipeline(dev, layout, color_fmt, depth_fmt, samples, c.VK_PRIMITIVE_TOPOLOGY_LINE_LIST, true);
        const p_ov_line_xray = try createOverlayPipeline(dev, layout, color_fmt, depth_fmt, samples, c.VK_PRIMITIVE_TOPOLOGY_LINE_LIST, false);
        const p_ov_tri_depth = try createOverlayPipeline(dev, layout, color_fmt, depth_fmt, samples, c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, true);
        const p_ov_tri_xray = try createOverlayPipeline(dev, layout, color_fmt, depth_fmt, samples, c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, false);

        var smp: c.VkSampler = undefined;
        try vk.check(c.vkCreateSampler(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
            .magFilter = c.VK_FILTER_LINEAR,
            .minFilter = c.VK_FILTER_LINEAR,
            .addressModeU = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .addressModeV = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .addressModeW = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
        }, null, &smp));

        const col_a = c.VK_IMAGE_ASPECT_COLOR_BIT;
        const sdf_img = try vk.createImage(dev, mp, face_tex.SDF_SIZE, face_tex.SDF_SIZE, c.VK_FORMAT_R8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col_a);
        const eye_img = try vk.createImage(dev, mp, face_tex.EYE_SIZE, face_tex.EYE_SIZE, c.VK_FORMAT_R8G8B8A8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col_a);

        const ubo_buf = try vk.createBuffer(dev, mp, ubo_stride * max_draws, c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
        const vbuf_cap: usize = 192 * 1024 * 1024;
        const ibuf_cap: usize = 32 * 1024 * 1024;
        const vbuf = try vk.createBuffer(dev, mp, vbuf_cap, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        const ibuf = try vk.createBuffer(dev, mp, ibuf_cap, c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT);
        const ov_line_cap: usize = 4 * 1024 * 1024;
        const ov_tri_cap: usize = 4 * 1024 * 1024;
        const ov_line_buf = try vk.createBuffer(dev, mp, ov_line_cap, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        const ov_tri_buf = try vk.createBuffer(dev, mp, ov_tri_cap, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);

        const ps = [_]c.VkDescriptorPoolSize{
            .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = @intCast(max_draws) },
            .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = @intCast(max_draws * 2) },
        };
        var dpool: c.VkDescriptorPool = undefined;
        try vk.check(c.vkCreateDescriptorPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = @intCast(max_draws), .poolSizeCount = ps.len, .pPoolSizes = &ps }, null, &dpool));
        const layouts = try gpa.alloc(c.VkDescriptorSetLayout, max_draws);
        defer gpa.free(layouts);
        @memset(layouts, dsl);
        const dsets = try gpa.alloc(c.VkDescriptorSet, max_draws);
        try vk.check(c.vkAllocateDescriptorSets(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = dpool, .descriptorSetCount = @intCast(max_draws), .pSetLayouts = layouts.ptr }, dsets.ptr));

        const sdf_i: c.VkDescriptorImageInfo = .{ .sampler = smp, .imageView = sdf_img.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
        const eye_i: c.VkDescriptorImageInfo = .{ .sampler = smp, .imageView = eye_img.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
        for (0..max_draws) |di| {
            const bi: c.VkDescriptorBufferInfo = .{ .buffer = ubo_buf.buf, .offset = di * ubo_stride, .range = @sizeOf(StudioUBO) };
            const ws = [_]c.VkWriteDescriptorSet{
                .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dsets[di], .dstBinding = 0, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .pBufferInfo = &bi },
                .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dsets[di], .dstBinding = 1, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &sdf_i },
                .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dsets[di], .dstBinding = 2, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &eye_i },
            };
            c.vkUpdateDescriptorSets(dev, ws.len, &ws, 0, null);
        }

        // Upload Face SDF & Eye Atlas once
        {
            const sdf_px = try face_tex.generateFaceSdf(gpa);
            defer gpa.free(sdf_px);
            const eye_px = try face_tex.generateEyeAtlas(gpa);
            defer gpa.free(eye_px);
            const s_st = try vk.createBuffer(dev, mp, sdf_px.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
            defer vk.destroyBuffer(dev, s_st);
            const e_st = try vk.createBuffer(dev, mp, eye_px.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
            defer vk.destroyBuffer(dev, e_st);
            @memcpy(s_st.ptr[0..sdf_px.len], sdf_px);
            @memcpy(e_st.ptr[0..eye_px.len], eye_px);

            try vk.check(c.vkWaitForFences(dev, 1, &fence, 1, std.math.maxInt(u64)));
            try vk.check(c.vkResetFences(dev, 1, &fence));
            try vk.check(c.vkBeginCommandBuffer(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = c.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT }));
            sync.toDst(cmd, sdf_img.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
            sync.toDst(cmd, eye_img.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
            c.vkCmdCopyBufferToImage(cmd, s_st.buf, sdf_img.img, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &.{ .imageSubresource = .{ .aspectMask = col_a, .layerCount = 1 }, .imageExtent = .{ .width = face_tex.SDF_SIZE, .height = face_tex.SDF_SIZE, .depth = 1 } });
            c.vkCmdCopyBufferToImage(cmd, e_st.buf, eye_img.img, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &.{ .imageSubresource = .{ .aspectMask = col_a, .layerCount = 1 }, .imageExtent = .{ .width = face_tex.EYE_SIZE, .height = face_tex.EYE_SIZE, .depth = 1 } });
            sync.toRead(cmd, sdf_img.img);
            sync.toRead(cmd, eye_img.img);
            try vk.check(c.vkEndCommandBuffer(cmd));
            const cbi: c.VkCommandBufferSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = cmd };
            try vk.check(c.vkQueueSubmit2(queue, 1, &.{ .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2, .commandBufferInfoCount = 1, .pCommandBufferInfos = &cbi }, fence));
            try vk.check(c.vkWaitForFences(dev, 1, &fence, 1, std.math.maxInt(u64)));
        }

        return .{
            .gpa = gpa,
            .dev = dev,
            .dsl = dsl,
            .layout = layout,
            .dpool = dpool,
            .dsets = dsets,
            .smp = smp,
            .p_main = p_main,
            .p_outline = p_outline,
            .p_overhair = p_overhair,
            .p_xray_skin = p_xray_skin,
            .p_ov_line_depth = p_ov_line_depth,
            .p_ov_line_xray = p_ov_line_xray,
            .p_ov_tri_depth = p_ov_tri_depth,
            .p_ov_tri_xray = p_ov_tri_xray,
            .sdf_img = sdf_img,
            .eye_img = eye_img,
            .ubo_buf = ubo_buf,
            .vbuf = vbuf,
            .ibuf = ibuf,
            .ov_line_buf = ov_line_buf,
            .ov_tri_buf = ov_tri_buf,
            .vbuf_cap = vbuf_cap,
            .ibuf_cap = ibuf_cap,
            .ov_line_cap = ov_line_cap,
            .ov_tri_cap = ov_tri_cap,
            .max_panels = max_panels,
            .ubo_stride = ubo_stride,
        };
    }

    pub fn deinit(self: *Stage3D) void {
        self.gpa.free(self.dsets);
        vk.destroyBuffer(self.dev, self.ov_tri_buf);
        vk.destroyBuffer(self.dev, self.ov_line_buf);
        vk.destroyBuffer(self.dev, self.ibuf);
        vk.destroyBuffer(self.dev, self.vbuf);
        vk.destroyBuffer(self.dev, self.ubo_buf);
        vk.destroyImage(self.dev, self.eye_img);
        vk.destroyImage(self.dev, self.sdf_img);
        c.vkDestroySampler(self.dev, self.smp, null);
        c.vkDestroyPipeline(self.dev, self.p_ov_tri_xray, null);
        c.vkDestroyPipeline(self.dev, self.p_ov_tri_depth, null);
        c.vkDestroyPipeline(self.dev, self.p_ov_line_xray, null);
        c.vkDestroyPipeline(self.dev, self.p_ov_line_depth, null);
        c.vkDestroyPipeline(self.dev, self.p_xray_skin, null);
        c.vkDestroyPipeline(self.dev, self.p_overhair, null);
        c.vkDestroyPipeline(self.dev, self.p_outline, null);
        c.vkDestroyPipeline(self.dev, self.p_main, null);
        c.vkDestroyDescriptorPool(self.dev, self.dpool, null);
        c.vkDestroyPipelineLayout(self.dev, self.layout, null);
        c.vkDestroyDescriptorSetLayout(self.dev, self.dsl, null);
    }

    pub fn uploadMesh(self: *Stage3D, comp: *const compiler.CompiledMesh) void {
        const vb = std.mem.sliceAsBytes(comp.verts);
        const ib = std.mem.sliceAsBytes(comp.indices);
        std.debug.assert(vb.len <= self.vbuf_cap and ib.len <= self.ibuf_cap);
        @memcpy(self.vbuf.ptr[0..vb.len], vb);
        @memcpy(self.ibuf.ptr[0..ib.len], ib);
        self.bone_r = .{ .v_off = 0, .i_off = comp.bone_range.offset, .count = comp.bone_range.count };
        self.muscle_r = .{ .v_off = 0, .i_off = comp.muscle_range.offset, .count = comp.muscle_range.count };
        self.fat_r = .{ .v_off = 0, .i_off = comp.fat_range.offset, .count = comp.fat_range.count };
        self.vessel_r = .{ .v_off = 0, .i_off = comp.vessel_range.offset, .count = comp.vessel_range.count };
        self.skin_r = .{ .v_off = 0, .i_off = comp.skin_range.offset, .count = comp.skin_range.count };
        self.stage_r = .{ .v_off = 0, .i_off = comp.stage_range.offset, .count = comp.stage_range.count };
        self.uploaded_gens = @splat(0);
    }

    /// Zero-repack incremental GPU upload: ONLY copies the dirty anatomical layer(s) into fixed
    /// hardware `vertexOffset` slots inside `vbuf`/`ibuf` (editing Fat uploads only ~40 KB in 0.02ms!).
    pub fn uploadDirtyLayers(self: *Stage3D, layers: [6]*const compiler.LayerCompiled, gens: [6]u64) void {
        // Fixed non-overlapping vertex & index budgets fitting comfortably in 192 MB VB / 32 MB IB
        const v_caps = [6]u32{ 720_000, 720_000, 48_000, 48_000, 360_000, 1024 };
        const i_caps = [6]u32{ 1_100_000, 1_080_000, 72_000, 72_000, 560_000, 1536 };
        const dst_slots = [6]*DrawSlot{ &self.bone_r, &self.muscle_r, &self.fat_r, &self.vessel_r, &self.skin_r, &self.stage_r };

        var v_base: u32 = 0;
        var i_base: u32 = 0;
        for (0..6) |si| {
            const ly = layers[si];
            if (gens[si] != self.uploaded_gens[si] or gens[si] == 0) {
                const vc = @min(ly.verts.len, v_caps[si]);
                const ic = @min(ly.indices.len, i_caps[si]);
                if (vc > 0) {
                    const vb = std.mem.sliceAsBytes(ly.verts[0..vc]);
                    @memcpy(self.vbuf.ptr[@as(usize, v_base) * @sizeOf(StudioVertex) ..][0..vb.len], vb);
                }
                if (ic > 0) {
                    const ib = std.mem.sliceAsBytes(ly.indices[0..ic]);
                    @memcpy(self.ibuf.ptr[@as(usize, i_base) * @sizeOf(u32) ..][0..ib.len], ib);
                }
                dst_slots[si].* = .{ .v_off = @intCast(v_base), .i_off = i_base, .count = @intCast(ic) };
                self.uploaded_gens[si] = gens[si];
            }
            v_base += v_caps[si];
            i_base += i_caps[si];
        }
    }

    pub fn uploadOverlay(self: *Stage3D, ov: *const overlay_gen.OverlayBuffers) void {
        const max_lv = self.ov_line_cap / @sizeOf(OverlayVertex);
        const max_tv = self.ov_tri_cap / @sizeOf(OverlayVertex);
        const nl = @min(ov.lines.items.len, max_lv);
        const nt = @min(ov.tris.items.len, max_tv);
        if (nl > 0) {
            const lb = std.mem.sliceAsBytes(ov.lines.items[0..nl]);
            @memcpy(self.ov_line_buf.ptr[0..lb.len], lb);
        }
        if (nt > 0) {
            const tb = std.mem.sliceAsBytes(ov.tris.items[0..nt]);
            @memcpy(self.ov_tri_buf.ptr[0..tb.len], tb);
        }
        self.ov_line_count = @intCast(nl);
        self.ov_tri_count = @intCast(nt);
    }

    pub fn writePanelUbo(
        self: *Stage3D,
        panel_idx: usize,
        w: u32,
        h: u32,
        cam: CameraParams,
        mode: ViewMode,
        skin_mode: SkinMode,
        xray_alpha: f32,
        dark_stage: bool,
        head_fwd: Vec3,
        head_right: Vec3,
        head_up: Vec3,
    ) void {
        std.debug.assert(panel_idx < self.max_panels);
        const aspect = @as(f32, @floatFromInt(@max(w, 1))) / @as(f32, @floatFromInt(@max(h, 1)));
        const proj = Mat4.perspective(cam.fov_deg * std.math.pi / 180.0, aspect, 0.04, 25.0);
        const view = Mat4.lookAt(cam.eye, cam.at, Vec3.init(0, 1, 0));
        const l = cam.light_dir.norm();
        const split_flag: f32 = if (skin_mode == .split_ecorche) -1.0 else 0.0;

        var ubo: StudioUBO = .{
            .view_proj = proj.mul(view),
            .eye_pos = .{ cam.eye.x, cam.eye.y, cam.eye.z, @floatFromInt(@intFromEnum(mode)) },
            .light_dir = .{ l.x, l.y, l.z, cam.light_yaw },
            .head_fwd = .{ head_fwd.x, head_fwd.y, head_fwd.z, cam.outline_scale },
            .head_right = .{ head_right.x, head_right.y, head_right.z, @floatFromInt(h) },
            .head_up = .{ head_up.x, head_up.y, head_up.z, if (dark_stage) 1.0 else 0.0 },
            .params = .{ 0.85, 0.90, 0.0, split_flag },
        };
        const base = panel_idx * 3;
        @memcpy(self.ubo_buf.ptr[(base + 0) * self.ubo_stride ..][0..@sizeOf(StudioUBO)], std.mem.asBytes(&ubo));
        ubo.params[2] = 0.50;
        @memcpy(self.ubo_buf.ptr[(base + 1) * self.ubo_stride ..][0..@sizeOf(StudioUBO)], std.mem.asBytes(&ubo));
        ubo.params[2] = 0.0;
        ubo.params[3] = xray_alpha;
        @memcpy(self.ubo_buf.ptr[(base + 2) * self.ubo_stride ..][0..@sizeOf(StudioUBO)], std.mem.asBytes(&ubo));
    }

    fn computeBoneSubRange(self: *const Stage3D, tr: ?*const SculptTrace, progress: f32) DrawSlot {
        const trace = tr orelse return self.bone_r;
        const p = std.math.clamp(progress, 0.0, 1.0);
        const active_regions: usize = @min(5, @max(1, @as(usize, @intFromFloat(@ceil(p * 5.0)))));
        var total_quads: u32 = 0;
        for (0..active_regions) |ri| {
            const bp = trace.bone_parts[ri];
            if (ri + 1 == active_regions) {
                const sub_t = std.math.clamp(p * 5.0 - @as(f32, @floatFromInt(ri)), 0.08, 1.0);
                const partial: u32 = @intFromFloat(@ceil(@as(f32, @floatFromInt(bp.quad_count)) * sub_t));
                total_quads = bp.quad_start + @min(partial, bp.quad_count);
            } else {
                total_quads = bp.quad_start + bp.quad_count;
            }
        }
        return .{ .v_off = self.bone_r.v_off, .i_off = self.bone_r.i_off, .count = @min(total_quads * 6, self.bone_r.count) };
    }

    fn computeMuscleSubRange(self: *const Stage3D, tr: ?*const SculptTrace, progress: f32) DrawSlot {
        const trace = tr orelse return self.muscle_r;
        const nm = trace.muscles.items.len;
        if (nm == 0) return self.muscle_r;
        const p = std.math.clamp(progress, 0.0, 1.0);
        if (p >= 0.999) return self.muscle_r;
        const show_m = @min(nm, @max(1, @as(usize, @intFromFloat(@ceil(p * @as(f32, @floatFromInt(nm)))))));
        const last = trace.muscles.items[show_m - 1];
        const end_quads = last.quad_start + last.quad_count;
        return .{ .v_off = self.muscle_r.v_off, .i_off = self.muscle_r.i_off, .count = @min(end_quads * 6, self.muscle_r.count) };
    }

    fn computeFatSubRange(self: *const Stage3D, tr: ?*const SculptTrace, progress: f32) DrawSlot {
        const trace = tr orelse return self.fat_r;
        const nf = trace.fats.items.len;
        if (nf == 0) return self.fat_r;
        const p = std.math.clamp(progress, 0.0, 1.0);
        if (p >= 0.999) return self.fat_r;
        const show_f = @min(nf, @max(1, @as(usize, @intFromFloat(@ceil(p * @as(f32, @floatFromInt(nf)))))));
        const last = trace.fats.items[show_f - 1];
        const end_quads = last.quad_start + last.quad_count;
        return .{ .v_off = self.fat_r.v_off, .i_off = self.fat_r.i_off, .count = @min(end_quads * 6, self.fat_r.count) };
    }

    /// Records all 3D geometry & 3D causal overlay draw calls for panel `panel_idx` inside an active dynamic render pass.
    pub fn recordPanel(
        self: *const Stage3D,
        cmd: c.VkCommandBuffer,
        panel_idx: usize,
        mode: ViewMode,
        layers: LayerFlags,
        proc: ProcessView,
        trace: ?*const SculptTrace,
        draw_stage: bool,
    ) void {
        const base = panel_idx * 3;
        const voff: u64 = 0;
        c.vkCmdBindVertexBuffers(cmd, 0, 1, &self.vbuf.buf, &voff);
        c.vkCmdBindIndexBuffer(cmd, self.ibuf.buf, 0, c.VK_INDEX_TYPE_UINT32);
        c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dsets[base + 0], 0, null);
        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_main);

        if (!proc.active or proc.stage == .styled_final) {
            if (layers.bone) drawRange(cmd, self.bone_r);
            if (layers.muscle) drawRange(cmd, self.muscle_r);
            if (layers.fat) drawRange(cmd, self.fat_r);
            if (layers.vessel) drawRange(cmd, self.vessel_r);
            if (layers.skin == .opaque_skin or layers.skin == .split_ecorche) drawRange(cmd, self.skin_r);
            if (draw_stage) drawRange(cmd, self.stage_r);

            if (mode == .toon) {
                c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_outline);
                if (layers.bone) drawRange(cmd, self.bone_r);
                if (layers.muscle) drawRange(cmd, self.muscle_r);
                if (layers.skin == .opaque_skin or layers.skin == .split_ecorche) drawRange(cmd, self.skin_r);
                if (layers.skin == .opaque_skin or layers.skin == .split_ecorche) {
                    c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dsets[base + 1], 0, null);
                    c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_overhair);
                    drawRange(cmd, self.skin_r);
                }
            }
            if (layers.skin == .xray_glass) {
                c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dsets[base + 2], 0, null);
                c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_xray_skin);
                drawRange(cmd, self.skin_r);
            }
        } else {
            // Progressive Sculpt-Process Playback!
            switch (proc.stage) {
                .blueprint => {
                    if (draw_stage) drawRange(cmd, self.stage_r);
                },
                .bones => {
                    const br = self.computeBoneSubRange(trace, proc.progress);
                    drawRange(cmd, br);
                    if (draw_stage) drawRange(cmd, self.stage_r);
                    if (mode == .toon) {
                        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_outline);
                        drawRange(cmd, br);
                    }
                },
                .bone_anchors, .muscle_paths => {
                    drawRange(cmd, self.bone_r);
                    if (draw_stage) drawRange(cmd, self.stage_r);
                    if (mode == .toon) {
                        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_outline);
                        drawRange(cmd, self.bone_r);
                    }
                },
                .muscles => {
                    const mr = self.computeMuscleSubRange(trace, proc.progress);
                    drawRange(cmd, self.bone_r);
                    drawRange(cmd, mr);
                    if (draw_stage) drawRange(cmd, self.stage_r);
                    if (mode == .toon) {
                        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_outline);
                        drawRange(cmd, self.bone_r);
                        drawRange(cmd, mr);
                    }
                },
                .fat_attach => {
                    const fr = self.computeFatSubRange(trace, proc.progress);
                    drawRange(cmd, self.bone_r);
                    drawRange(cmd, self.muscle_r);
                    drawRange(cmd, fr);
                    if (draw_stage) drawRange(cmd, self.stage_r);
                    if (mode == .toon) {
                        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_outline);
                        drawRange(cmd, self.bone_r);
                        drawRange(cmd, self.muscle_r);
                    }
                },
                .skin_wrap => {
                    drawRange(cmd, self.bone_r);
                    drawRange(cmd, self.muscle_r);
                    drawRange(cmd, self.fat_r);
                    drawRange(cmd, self.vessel_r);
                    if (proc.progress >= 0.78) drawRange(cmd, self.skin_r);
                    if (draw_stage) drawRange(cmd, self.stage_r);
                    if (proc.progress < 0.78) {
                        c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dsets[base + 2], 0, null);
                        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.p_xray_skin);
                        drawRange(cmd, self.skin_r);
                    }
                },
                .styled_final => unreachable,
            }
        }

        // Draw 3D Causal Provenance Overlays (lines + 3D octahedron markers)!
        if (proc.active and proc.show_guides and (self.ov_line_count > 0 or self.ov_tri_count > 0)) {
            c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, self.layout, 0, 1, &self.dsets[base + 0], 0, null);
            const use_xray = proc.xray_guides;
            if (self.ov_line_count > 0) {
                c.vkCmdBindVertexBuffers(cmd, 0, 1, &self.ov_line_buf.buf, &voff);
                c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, if (use_xray) self.p_ov_line_xray else self.p_ov_line_depth);
                c.vkCmdDraw(cmd, self.ov_line_count, 1, 0, 0);
            }
            if (self.ov_tri_count > 0) {
                c.vkCmdBindVertexBuffers(cmd, 0, 1, &self.ov_tri_buf.buf, &voff);
                c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, if (use_xray) self.p_ov_tri_xray else self.p_ov_tri_depth);
                c.vkCmdDraw(cmd, self.ov_tri_count, 1, 0, 0);
            }
        }
    }
};

//! Vulkan 1.3 renderer: dynamic rendering, synchronization2, 4x MSAA, one shadow map,
//! one skinned-mesh pipeline for every asset, ground decals, particles and an SDF/glyph UI batch.
const std = @import("std");
const c = @import("c");
const math = @import("../math.zig");
const style = @import("../style.zig");
const assets = @import("../assets.zig");
const sk = @import("../skeleton.zig");
const device = @import("device.zig");
const pipelines = @import("pipelines.zig");
const profile_mod = @import("profile.zig");
const scene = @import("scene.zig");
const swapchain = @import("swapchain.zig");
const sync = @import("sync.zig");
const Platform = @import("../platform.zig").Platform;
const Sync = sync.Sync;
const barrier = sync.barrier;
const undef = sync.undef;
const toDst = sync.toDst;
const toRead = sync.toRead;
const copyToImage = sync.copyToImage;
const setViewport = sync.setViewport;
const s_frag = sync.s_frag;
const s_copy_dst = sync.s_copy_dst;
const s_copy_src = sync.s_copy_src;
const s_color = sync.s_color;
const s_blend = sync.s_blend;
const s_depth = sync.s_depth;
const bloomExtent = swapchain.bloomExtent;
const Mat4 = math.Mat4;

const frames = 2;
const max_decals = 2048;
const all_sight: scene.Fog = @splat(255);
/// Mirrored in ground.vert and decal.vert.
pub const tile_row = 14;
pub const water_tile = tile_row * tile_row;
const tile_verts = 28 * 28 * 6;
const decal_verts = 12 * 12 * 6;
const max_ui = 8192;
const max_particles = 8192;
const max_ribbons = 1024;
pub const bloom_levels = profile_mod.max_bloom_levels;
pub const hdr_format = c.VK_FORMAT_R16G16B16A16_SFLOAT;
pub const max_lights = scene.max_lights;
pub const depth_format = c.VK_FORMAT_D32_SFLOAT;
pub const atlas_size = 2048;

pub const Decal = scene.Decal;
pub const Fog = scene.Fog;
pub const Particle = scene.Particle;
pub const Ribbon = scene.Ribbon;
pub const UiQuad = scene.UiQuad;
pub const Skinned = scene.Skinned;
pub const FrameUniform = scene.FrameUniform;
pub const Scene = scene.Scene;
pub const AtlasSource = scene.AtlasSource;
const mesh_kinds = scene.mesh_kinds;
const max_skinned = 4096;
const max_bones = 16384;

pub fn check(r: c.VkResult) !void {
    if (r == c.VK_SUCCESS) return;
    std.debug.print("vulkan error: {d}\n", .{r});
    return error.Vulkan;
}

const Buffer = struct { buf: c.VkBuffer, mem: c.VkDeviceMemory, ptr: [*]u8 };
const Image = struct { img: c.VkImage, mem: c.VkDeviceMemory, view: c.VkImageView };

const Frame = struct {
    pool: c.VkCommandPool,
    cmd: c.VkCommandBuffer,
    fence: c.VkFence,
    acquired: c.VkSemaphore,
    uniform: Buffer,
    decals: Buffer,
    ui: Buffer,
    particles: Buffer,
    ribbons: Buffer,
    skinned: Buffer,
    bones: Buffer,
    fog: Image, // fog of war grid, per frame so a frame still in flight never reads a rewrite
    fog_staging: Buffer,
    set: c.VkDescriptorSet,
};

pub const Renderer = struct {
    gpa: std.mem.Allocator,
    platform: *const Platform,
    profile: profile_mod.Profile,
    instance: c.VkInstance,
    messenger: c.VkDebugUtilsMessengerEXT = null,
    surface: c.VkSurfaceKHR,
    phys: c.VkPhysicalDevice,
    mem_props: c.VkPhysicalDeviceMemoryProperties,
    family: u32,
    dev: c.VkDevice,
    queue: c.VkQueue,
    format: c.VkSurfaceFormatKHR,

    swapchain: c.VkSwapchainKHR = null,
    extent: c.VkExtent2D = .{ .width = 0, .height = 0 },
    scene_extent: c.VkExtent2D = .{ .width = 0, .height = 0 },
    paused: bool = false,
    images: []c.VkImage = &.{},
    views: []c.VkImageView = &.{},
    present_sems: []c.VkSemaphore = &.{},
    msaa: Image = undefined,
    hdr: Image = undefined,
    bloom: [bloom_levels]Image = undefined,
    post_layout: c.VkDescriptorSetLayout,
    post_pool: c.VkDescriptorPool,
    /// [0] hdr, [1..levels] bloom[i-1], last: hdr + bloom[0] for the composite
    post_sets: [bloom_levels + 2]c.VkDescriptorSet,
    depth: Image = undefined,

    shadow: Image,
    ground: Image,
    font: Image,
    font_staging: Buffer,
    sampler: c.VkSampler,
    shadow_sampler: c.VkSampler,
    set_layout: c.VkDescriptorSetLayout,
    desc_pool: c.VkDescriptorPool,
    layout: c.VkPipelineLayout,
    p_ground: c.VkPipeline,
    p_decal: c.VkPipeline,
    p_ui: c.VkPipeline,
    p_particle: c.VkPipeline,
    p_ribbon: c.VkPipeline,
    p_down: c.VkPipeline,
    p_up: c.VkPipeline,
    p_composite: c.VkPipeline,

    geo: Buffer,
    heads: [mesh_kinds]sk.Header,
    index_off: u64,
    p_skin: c.VkPipeline,
    p_skin_shadow: c.VkPipeline,
    frame: [frames]Frame,
    cur: usize = 0,
    needs_resize: bool = false,
    /// When set, the next draw copies the BGRA frame here (extent.width * height * 4 bytes).
    capture: ?[]u8 = null,
    io: std.Io,

    pub fn init(gpa: std.mem.Allocator, io: std.Io, plat: *const Platform, ground_px: []const u8, gw: u32, gh: u32, validate: bool) !*Renderer {
        const r = try gpa.create(Renderer);
        errdefer gpa.destroy(r);
        r.* = undefined;
        r.gpa = gpa;
        r.io = io;
        r.platform = plat;
        r.profile = profile_mod.Profile.default();
        r.swapchain = null;
        r.images = &.{};
        r.views = &.{};
        r.present_sems = &.{};
        r.cur = 0;
        r.needs_resize = false;
        r.paused = false;
        r.capture = null;
        r.messenger = null;
        try device.initDevice(r, validate);
        try r.initResources(ground_px, gw, gh);
        try pipelines.initPipelines(r);
        try swapchain.createSwapchain(r);
        return r;
    }

    fn memType(r: *Renderer, bits: u32, want: u32) !u32 {
        for (0..r.mem_props.memoryTypeCount) |i| {
            if (bits & (@as(u32, 1) << @intCast(i)) != 0 and r.mem_props.memoryTypes[i].propertyFlags & want == want) return @intCast(i);
        }
        return error.NoMemoryType;
    }

    fn createBuffer(r: *Renderer, size: usize, usage: u32) !Buffer {
        var b: Buffer = undefined;
        const ci: c.VkBufferCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = size, .usage = usage };
        try check(c.vkCreateBuffer(r.dev, &ci, null, &b.buf));
        var req: c.VkMemoryRequirements = undefined;
        c.vkGetBufferMemoryRequirements(r.dev, b.buf, &req);
        const host = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
        var ai: c.VkMemoryAllocateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = req.size, .memoryTypeIndex = try r.memType(req.memoryTypeBits, host) };
        // Meshes are read every frame: keep them in video memory when the CPU can write there too.
        const plain = ai.memoryTypeIndex;
        if (usage & c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT != 0) ai.memoryTypeIndex = r.memType(req.memoryTypeBits, host | c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) catch plain;
        if (c.vkAllocateMemory(r.dev, &ai, null, &b.mem) != c.VK_SUCCESS) {
            ai.memoryTypeIndex = plain;
            try check(c.vkAllocateMemory(r.dev, &ai, null, &b.mem));
        }
        try check(c.vkBindBufferMemory(r.dev, b.buf, b.mem, 0));
        var p: ?*anyopaque = null;
        try check(c.vkMapMemory(r.dev, b.mem, 0, size, 0, &p));
        b.ptr = @ptrCast(p.?);
        return b;
    }

    fn destroyBuffer(r: *Renderer, b: Buffer) void {
        c.vkDestroyBuffer(r.dev, b.buf, null);
        c.vkFreeMemory(r.dev, b.mem, null);
    }

    pub fn createImage(r: *Renderer, w: u32, h: u32, format: c.VkFormat, usage: u32, smp: u32, aspect: u32) !Image {
        var im: Image = undefined;
        const ci: c.VkImageCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, .imageType = c.VK_IMAGE_TYPE_2D, .format = format, .extent = .{ .width = w, .height = h, .depth = 1 }, .mipLevels = 1, .arrayLayers = 1, .samples = @intCast(smp), .tiling = c.VK_IMAGE_TILING_OPTIMAL, .usage = usage };
        try check(c.vkCreateImage(r.dev, &ci, null, &im.img));
        var req: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(r.dev, im.img, &req);
        const mem_idx = if (usage & c.VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT != 0) r.memType(req.memoryTypeBits, c.VK_MEMORY_PROPERTY_LAZILY_ALLOCATED_BIT) catch try r.memType(req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) else try r.memType(req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
        const ai: c.VkMemoryAllocateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = req.size, .memoryTypeIndex = mem_idx };
        try check(c.vkAllocateMemory(r.dev, &ai, null, &im.mem));
        try check(c.vkBindImageMemory(r.dev, im.img, im.mem, 0));
        im.view = try r.createView(im.img, format, aspect);
        return im;
    }

    pub fn createView(r: *Renderer, img: c.VkImage, format: c.VkFormat, aspect: u32) !c.VkImageView {
        const vi: c.VkImageViewCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = img, .viewType = c.VK_IMAGE_VIEW_TYPE_2D, .format = format, .subresourceRange = .{ .aspectMask = aspect, .levelCount = 1, .layerCount = 1 } };
        var v: c.VkImageView = undefined;
        try check(c.vkCreateImageView(r.dev, &vi, null, &v));
        return v;
    }

    pub fn destroyImage(r: *Renderer, im: Image) void {
        c.vkDestroyImageView(r.dev, im.view, null);
        c.vkDestroyImage(r.dev, im.img, null);
        c.vkFreeMemory(r.dev, im.mem, null);
    }

    /// `blob` holds two LODs per named asset, `land` one mesh per wall chunk; they share one buffer.
    pub fn setMeshes(r: *Renderer, blob: []const u8, land: []const u8) !void {
        const H = sk.Header;
        const hs = assets.named * 2 * @sizeOf(H);
        const ls = (assets.count - assets.named) * @sizeOf(H);
        @memcpy(std.mem.sliceAsBytes(r.heads[0 .. assets.named * 2]), blob[0..hs]);
        var nv: u32 = 0;
        var ni: u32 = 0;
        for (r.heads[0 .. assets.named * 2]) |h| {
            nv += h.vertex_count;
            ni += h.index_count;
        }
        const lh = try r.gpa.alloc(H, assets.count - assets.named);
        defer r.gpa.free(lh);
        @memcpy(std.mem.sliceAsBytes(lh), land[0..ls]);
        var lv: u32 = 0;
        for (lh, 0..) |h, k| {
            for (0..2) |l| r.heads[(assets.named + k) * 2 + l] = .{ .first_index = h.first_index + ni, .index_count = h.index_count, .first_vertex = h.first_vertex + nv, .vertex_count = h.vertex_count };
            lv += h.vertex_count;
        }
        const vs = @sizeOf(sk.Vertex);
        r.index_off = @as(u64, nv + lv) * vs;
        _ = c.vkDeviceWaitIdle(r.dev);
        r.destroyBuffer(r.geo);
        r.geo = try r.createBuffer(blob.len - hs + land.len - ls, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT | c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT);
        var o: usize = 0;
        for ([_][]const u8{ blob[hs..][0 .. nv * vs], land[ls..][0 .. lv * vs], blob[hs + nv * vs ..] }) |part| {
            @memcpy(r.geo.ptr[o..][0..part.len], part);
            o += part.len;
        }
        const land_idx = land[ls + lv * vs ..];
        const dst: [*]align(1) u32 = @ptrCast(r.geo.ptr + o);
        for (0..land_idx.len / 4) |k| dst[k] = std.mem.readInt(u32, land_idx[k * 4 ..][0..4], .little) + nv;
    }

    fn initResources(r: *Renderer, ground_px: []const u8, gw: u32, gh: u32) !void {
        // Nothing to draw until `setMeshes`.
        r.heads = @splat(std.mem.zeroes(sk.Header));
        r.index_off = 0;
        r.geo = try r.createBuffer(64, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT | c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT);
        r.shadow = try r.createImage(r.profile.shadow_size, r.profile.shadow_size, depth_format, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT, 1, c.VK_IMAGE_ASPECT_DEPTH_BIT);
        r.ground = try r.createImage(gw, gh, c.VK_FORMAT_R8G8B8A8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, c.VK_IMAGE_ASPECT_COLOR_BIT);
        r.font = try r.createImage(atlas_size, atlas_size, c.VK_FORMAT_R8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, c.VK_IMAGE_ASPECT_COLOR_BIT);
        r.font_staging = try r.createBuffer(atlas_size * atlas_size, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        @memset(r.font_staging.ptr[0 .. atlas_size * atlas_size], 0);

        var si: c.VkSamplerCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
            .magFilter = c.VK_FILTER_LINEAR,
            .minFilter = c.VK_FILTER_LINEAR,
            .addressModeU = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .addressModeV = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .addressModeW = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
        };
        try check(c.vkCreateSampler(r.dev, &si, null, &r.sampler));
        si.compareEnable = 1;
        si.compareOp = c.VK_COMPARE_OP_LESS_OR_EQUAL;
        try check(c.vkCreateSampler(r.dev, &si, null, &r.shadow_sampler));

        var binds: [6]c.VkDescriptorSetLayoutBinding = undefined;
        for (&binds, 0..) |*b, i| b.* = .{
            .binding = @intCast(i),
            .descriptorType = if (i == 0) c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER else if (i == 4) c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER else c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        };
        const li: c.VkDescriptorSetLayoutCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = binds.len, .pBindings = &binds };
        try check(c.vkCreateDescriptorSetLayout(r.dev, &li, null, &r.set_layout));
        var pb: [2]c.VkDescriptorSetLayoutBinding = undefined;
        for (&pb, 0..) |*b, i| b.* = .{ .binding = @intCast(i), .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT };
        const pl: c.VkDescriptorSetLayoutCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = 2, .pBindings = &pb };
        try check(c.vkCreateDescriptorSetLayout(r.dev, &pl, null, &r.post_layout));
        const ps: c.VkDescriptorPoolSize = .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = r.post_sets.len * 2 };
        const pp: c.VkDescriptorPoolCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = r.post_sets.len, .poolSizeCount = 1, .pPoolSizes = &ps };
        try check(c.vkCreateDescriptorPool(r.dev, &pp, null, &r.post_pool));
        for (&r.post_sets) |*s| {
            const pa: c.VkDescriptorSetAllocateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = r.post_pool, .descriptorSetCount = 1, .pSetLayouts = &r.post_layout };
            try check(c.vkAllocateDescriptorSets(r.dev, &pa, s));
        }
        const layouts = [_]c.VkDescriptorSetLayout{ r.set_layout, r.post_layout };
        const range: c.VkPushConstantRange = .{ .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT, .offset = 0, .size = 4 };
        const pli: c.VkPipelineLayoutCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 2, .pSetLayouts = &layouts, .pushConstantRangeCount = 1, .pPushConstantRanges = &range };
        try check(c.vkCreatePipelineLayout(r.dev, &pli, null, &r.layout));

        const sizes = [_]c.VkDescriptorPoolSize{
            .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = frames },
            .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = frames * 4 },
            .{ .type = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = frames },
        };
        const dpi: c.VkDescriptorPoolCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = frames, .poolSizeCount = sizes.len, .pPoolSizes = &sizes };
        try check(c.vkCreateDescriptorPool(r.dev, &dpi, null, &r.desc_pool));

        for (&r.frame) |*f| {
            const cpi: c.VkCommandPoolCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = r.family };
            try check(c.vkCreateCommandPool(r.dev, &cpi, null, &f.pool));
            const cai: c.VkCommandBufferAllocateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = f.pool, .level = c.VK_COMMAND_BUFFER_LEVEL_PRIMARY, .commandBufferCount = 1 };
            try check(c.vkAllocateCommandBuffers(r.dev, &cai, &f.cmd));
            const fi: c.VkFenceCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, .flags = c.VK_FENCE_CREATE_SIGNALED_BIT };
            try check(c.vkCreateFence(r.dev, &fi, null, &f.fence));
            f.acquired = try r.createSemaphore();
            f.uniform = try r.createBuffer(@sizeOf(FrameUniform), c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
            f.decals = try r.createBuffer(@sizeOf(Decal) * max_decals, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
            f.particles = try r.createBuffer(@sizeOf(Particle) * max_particles, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
            f.ribbons = try r.createBuffer(@sizeOf(Ribbon) * max_ribbons, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
            f.skinned = try r.createBuffer(@sizeOf(Skinned) * max_skinned, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
            f.bones = try r.createBuffer(@sizeOf(Mat4) * max_bones, c.VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
            f.fog = try r.createImage(scene.fog_side, scene.fog_side, c.VK_FORMAT_R8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, c.VK_IMAGE_ASPECT_COLOR_BIT);
            f.fog_staging = try r.createBuffer(scene.fog_side * scene.fog_side, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
            f.ui = try r.createBuffer(@sizeOf(UiQuad) * max_ui, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
            const dai: c.VkDescriptorSetAllocateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = r.desc_pool, .descriptorSetCount = 1, .pSetLayouts = &r.set_layout };
            try check(c.vkAllocateDescriptorSets(r.dev, &dai, &f.set));
            const bi: c.VkDescriptorBufferInfo = .{ .buffer = f.uniform.buf, .range = @sizeOf(FrameUniform) };
            const bb: c.VkDescriptorBufferInfo = .{ .buffer = f.bones.buf, .range = @sizeOf(Mat4) * max_bones };
            const ro = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
            const ii = [_]c.VkDescriptorImageInfo{
                .{ .sampler = r.sampler, .imageView = r.ground.view, .imageLayout = ro },
                .{ .sampler = r.shadow_sampler, .imageView = r.shadow.view, .imageLayout = ro },
                .{ .sampler = r.sampler, .imageView = r.font.view, .imageLayout = ro },
                .{ .sampler = r.sampler, .imageView = f.fog.view, .imageLayout = ro },
            };
            var ws: [6]c.VkWriteDescriptorSet = undefined;
            for (&ws, 0..) |*w, i| w.* = .{
                .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
                .dstSet = f.set,
                .dstBinding = @intCast(i),
                .descriptorCount = 1,
                .descriptorType = binds[i].descriptorType,
                .pBufferInfo = if (i == 0) &bi else if (i == 4) &bb else null,
                .pImageInfo = if (i > 0 and i < 4) &ii[i - 1] else if (i == 5) &ii[3] else null,
            };
            c.vkUpdateDescriptorSets(r.dev, 6, &ws, 0, null);
        }

        // One-shot upload of the ground mask; clear the font atlas.
        const staging = try r.createBuffer(ground_px.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        defer r.destroyBuffer(staging);
        @memcpy(staging.ptr[0..ground_px.len], ground_px);
        const cmd = r.frame[0].cmd;
        try begin(cmd);
        toDst(cmd, r.ground.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
        copyToImage(cmd, staging.buf, r.ground.img, gw, 0, gh);
        toRead(cmd, r.ground.img);
        toDst(cmd, r.font.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
        copyToImage(cmd, r.font_staging.buf, r.font.img, atlas_size, 0, atlas_size);
        toRead(cmd, r.font.img);
        for (&r.frame) |*f| { // start with no fog: every cell in sight
            @memset(f.fog_staging.ptr[0 .. scene.fog_side * scene.fog_side], 255);
            toDst(cmd, f.fog.img, c.VK_IMAGE_LAYOUT_UNDEFINED); copyToImage(cmd, f.fog_staging.buf, f.fog.img, scene.fog_side, 0, scene.fog_side); toRead(cmd, f.fog.img);
        }
        try check(c.vkEndCommandBuffer(cmd));
        const ci: c.VkCommandBufferSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = cmd };
        const sub: c.VkSubmitInfo2 = .{ .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2, .commandBufferInfoCount = 1, .pCommandBufferInfos = &ci };
        try check(c.vkQueueSubmit2(r.queue, 1, &sub, null));
        try check(c.vkQueueWaitIdle(r.queue));
    }

    pub fn createSemaphore(r: *Renderer) !c.VkSemaphore {
        const si: c.VkSemaphoreCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO };
        var s: c.VkSemaphore = undefined;
        try check(c.vkCreateSemaphore(r.dev, &si, null, &s));
        return s;
    }

    // -------------------------------------------------------------- frame

    /// Begin a single-attachment pass and draw one fullscreen triangle.
    fn fullscreen(r: *Renderer, cmd: c.VkCommandBuffer, pipe: c.VkPipeline, view: c.VkImageView, ext: c.VkExtent2D, load: bool, set: usize, mode: f32) void {
        const ca: c.VkRenderingAttachmentInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
            .imageView = view,
            .imageLayout = s_color.layout,
            .loadOp = if (load) c.VK_ATTACHMENT_LOAD_OP_LOAD else c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
        };
        const ri: c.VkRenderingInfo = .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO, .renderArea = .{ .extent = ext }, .layerCount = 1, .colorAttachmentCount = 1, .pColorAttachments = &ca };
        c.vkCmdBeginRendering(cmd, &ri);
        setViewport(cmd, ext.width, ext.height);
        c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
        c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, r.layout, 1, 1, &r.post_sets[set], 0, null);
        c.vkCmdPushConstants(cmd, r.layout, c.VK_SHADER_STAGE_FRAGMENT_BIT, 0, 4, &mode);
        c.vkCmdDraw(cmd, 3, 1, 0, 0);
    }

    fn begin(cmd: c.VkCommandBuffer) !void {
        const bi: c.VkCommandBufferBeginInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = c.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT };
        try check(c.vkBeginCommandBuffer(cmd, &bi));
    }

    fn drawSkinned(r: *Renderer, f: *Frame, s: *const Scene, pipe: c.VkPipeline, force_lod: bool) void {
        c.vkCmdBindPipeline(f.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
        const bufs = [_]c.VkBuffer{ r.geo.buf, f.skinned.buf };
        const offs = [_]c.VkDeviceSize{ 0, 0 };
        c.vkCmdBindVertexBuffers(f.cmd, 0, 2, &bufs, &offs);
        c.vkCmdBindIndexBuffer(f.cmd, r.geo.buf, r.index_off, c.VK_INDEX_TYPE_UINT32);
        var first: u32 = 0;
        for (s.skinned, 0..) |list, i| {
            const n: u32 = @intCast(list.items.len);
            const h = r.heads[if (force_lod) i | 1 else i];
            // Indices are already absolute within the shared vertex buffer.
            const shade = !force_lod or i / 2 >= assets.named or !assets.small(@enumFromInt(i / 2));
            if (n > 0 and shade) {
                const inst_off: c.VkDeviceSize = @as(c.VkDeviceSize, first) * @sizeOf(Skinned);
                c.vkCmdBindVertexBuffers(f.cmd, 1, 1, &f.skinned.buf, &inst_off);
                c.vkCmdDrawIndexed(f.cmd, h.index_count, n, h.first_index, 0, 0);
            }
            first += n;
        }
    }

    pub fn draw(r: *Renderer, s: *Scene, atlas: AtlasSource) !void {
        if (r.paused) return;
        if (r.needs_resize) swapchain.createSwapchain(r) catch |e| switch (e) {
            error.Minimized => return,
            else => return e,
        };
        const f = &r.frame[r.cur];
        try check(c.vkWaitForFences(r.dev, 1, &f.fence, 1, std.math.maxInt(u64)));
        var idx: u32 = 0;
        const ar = c.vkAcquireNextImageKHR(r.dev, r.swapchain, std.math.maxInt(u64), f.acquired, null, &idx);
        if (ar == c.VK_ERROR_OUT_OF_DATE_KHR) {
            r.needs_resize = true;
            return;
        }
        if (ar == c.VK_SUBOPTIMAL_KHR) r.needs_resize = true else try check(ar);
        try check(c.vkResetFences(r.dev, 1, &f.fence));
        try check(c.vkResetCommandPool(r.dev, f.pool, 0));

        // Upload this frame's data.
        @memcpy(f.uniform.ptr[0..@sizeOf(FrameUniform)], std.mem.asBytes(&s.uniform));
        const nd = @min(s.decals.items.len, max_decals);
        const db = std.mem.sliceAsBytes(s.decals.items[0..nd]);
        @memcpy(f.decals.ptr[0..db.len], db);
        var ns: usize = 0;
        const sp: [*]Skinned = @ptrCast(@alignCast(f.skinned.ptr));
        for (&s.skinned) |*l| {
            l.items.len = @min(l.items.len, max_skinned - ns);
            @memcpy(sp[ns..][0..l.items.len], l.items);
            ns += l.items.len;
        }
        const bn = std.mem.sliceAsBytes(s.bones.items[0..@min(s.bones.items.len, max_bones)]);
        @memcpy(f.bones.ptr[0..bn.len], bn);
        const np = @min(s.particles.items.len, max_particles);
        const pbytes = std.mem.sliceAsBytes(s.particles.items[0..np]);
        @memcpy(f.particles.ptr[0..pbytes.len], pbytes);
        const nr = @min(s.ribbons.items.len, max_ribbons);
        const rb = std.mem.sliceAsBytes(s.ribbons.items[0..nr]);
        @memcpy(f.ribbons.ptr[0..rb.len], rb);
        const nu = @min(s.ui.items.len, max_ui);
        const ub = std.mem.sliceAsBytes(s.ui.items[0..nu]);
        @memcpy(f.ui.ptr[0..ub.len], ub);
        // No fog unless the scene brings a grid: an all-sight grid leaves the picture as it is.
        const fog: *const scene.Fog = s.fog orelse &all_sight;
        @memcpy(f.fog_staging.ptr[0..fog.len], fog);

        const cmd = f.cmd;
        try begin(cmd);
        if (atlas.dirty_lo.* < atlas.dirty_hi.*) {
            const lo = atlas.dirty_lo.*;
            const hi = atlas.dirty_hi.*;
            // Glyphs are append-only, so rewriting rows an earlier frame may still be reading is harmless.
            @memcpy(r.font_staging.ptr[lo * atlas_size .. hi * atlas_size], atlas.pixels[lo * atlas_size .. hi * atlas_size]);
            toDst(cmd, r.font.img, c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
            copyToImage(cmd, r.font_staging.buf, r.font.img, atlas_size, lo, hi);
            toRead(cmd, r.font.img);
            atlas.dirty_lo.* = atlas_size;
            atlas.dirty_hi.* = 0;
        }
        toDst(cmd, f.fog.img, c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL); copyToImage(cmd, f.fog_staging.buf, f.fog.img, scene.fog_side, 0, scene.fog_side); toRead(cmd, f.fog.img);
        c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, r.layout, 0, 1, &f.set, 0, null);

        // Shadow pass.
        barrier(cmd, r.shadow.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, .{ .stage = s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, s_depth);
        {
            const da: c.VkRenderingAttachmentInfo = .{
                .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
                .imageView = r.shadow.view,
                .imageLayout = s_depth.layout,
                .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
                .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
                .clearValue = .{ .depthStencil = .{ .depth = 1, .stencil = 0 } },
            };
            const ri: c.VkRenderingInfo = .{
                .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO,
                .renderArea = .{ .extent = .{ .width = r.profile.shadow_size, .height = r.profile.shadow_size } },
                .layerCount = 1,
                .pDepthAttachment = &da,
            };
            c.vkCmdBeginRendering(cmd, &ri);
            setViewport(cmd, r.profile.shadow_size, r.profile.shadow_size);
            r.drawSkinned(f, s, r.p_skin_shadow, true);
            c.vkCmdEndRendering(cmd);
        }
        barrier(cmd, r.shadow.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, s_depth, s_frag);

        // Main pass (uses scene_extent for mobile fillrate scaling).
        const se = r.scene_extent;
        const use_msaa = r.profile.samples > 1;
        barrier(cmd, r.hdr.img, c.VK_IMAGE_ASPECT_COLOR_BIT, .{ .stage = s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, s_color);
        if (use_msaa) barrier(cmd, r.msaa.img, c.VK_IMAGE_ASPECT_COLOR_BIT, undef(s_color), s_color);
        barrier(cmd, r.depth.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, undef(s_depth), s_depth);
        {
            const ca: c.VkRenderingAttachmentInfo = .{
                .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
                .imageView = if (use_msaa) r.msaa.view else r.hdr.view,
                .imageLayout = s_color.layout,
                .resolveMode = if (use_msaa) c.VK_RESOLVE_MODE_AVERAGE_BIT else c.VK_RESOLVE_MODE_NONE,
                .resolveImageView = if (use_msaa) r.hdr.view else null,
                .resolveImageLayout = if (use_msaa) s_color.layout else c.VK_IMAGE_LAYOUT_UNDEFINED,
                .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
                .storeOp = if (use_msaa) c.VK_ATTACHMENT_STORE_OP_DONT_CARE else c.VK_ATTACHMENT_STORE_OP_STORE,
                .clearValue = .{ .color = .{ .float32 = style.clear_col } },
            };
            const da: c.VkRenderingAttachmentInfo = .{
                .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
                .imageView = r.depth.view,
                .imageLayout = s_depth.layout,
                .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
                .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
                .clearValue = .{ .depthStencil = .{ .depth = 1, .stencil = 0 } },
            };
            const ri: c.VkRenderingInfo = .{
                .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO,
                .renderArea = .{ .extent = se },
                .layerCount = 1,
                .colorAttachmentCount = 1,
                .pColorAttachments = &ca,
                .pDepthAttachment = &da,
            };
            c.vkCmdBeginRendering(cmd, &ri);
            setViewport(cmd, se.width, se.height);
            r.drawSkinned(f, s, r.p_skin, false);
            c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, r.p_ground);
            for (s.tiles.items) |i| c.vkCmdDraw(cmd, if (i < water_tile) tile_verts else 6, 1, i * tile_verts, 0);
            const zero: c.VkDeviceSize = 0;
            if (nd > 0) {
                c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, r.p_decal);
                c.vkCmdBindVertexBuffers(cmd, 0, 1, &f.decals.buf, &zero);
                c.vkCmdDraw(cmd, decal_verts, @intCast(nd), 0, 0);
            }
            if (nr > 0) {
                c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, r.p_ribbon);
                c.vkCmdBindVertexBuffers(cmd, 0, 1, &f.ribbons.buf, &zero);
                c.vkCmdDraw(cmd, 4, @intCast(nr), 0, 0);
            }
            if (np > 0) {
                c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, r.p_particle);
                c.vkCmdBindVertexBuffers(cmd, 0, 1, &f.particles.buf, &zero);
                c.vkCmdDraw(cmd, 4, @intCast(np), 0, 0);
            }
            c.vkCmdEndRendering(cmd);
        }

        // Bloom: progressive downsample, then additive tent upsample.
        const col = c.VK_IMAGE_ASPECT_COLOR_BIT;
        const bl = r.profile.bloom_levels;
        barrier(cmd, r.hdr.img, col, s_color, s_frag);
        for (0..bl) |i| {
            barrier(cmd, r.bloom[i].img, col, .{ .stage = s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, s_color);
            r.fullscreen(cmd, r.p_down, r.bloom[i].view, bloomExtent(se, i), false, i, if (i == 0) 1 else 0);
            c.vkCmdEndRendering(cmd);
            barrier(cmd, r.bloom[i].img, col, s_color, s_frag);
        }
        var lvl: usize = bl - 1;
        while (lvl > 0) : (lvl -= 1) {
            barrier(cmd, r.bloom[lvl - 1].img, col, s_frag, s_blend);
            r.fullscreen(cmd, r.p_up, r.bloom[lvl - 1].view, bloomExtent(se, lvl - 1), true, lvl + 1, 0);
            c.vkCmdEndRendering(cmd);
            barrier(cmd, r.bloom[lvl - 1].img, col, s_blend, s_frag);
        }

        // Tonemap to the swapchain, then UI on top.
        barrier(cmd, r.images[idx], col, .{ .stage = s_color.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, s_blend);
        r.fullscreen(cmd, r.p_composite, r.views[idx], r.extent, false, bloom_levels + 1, 0);
        if (nu > 0) {
            const zero: c.VkDeviceSize = 0;
            c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, r.p_ui);
            c.vkCmdBindVertexBuffers(cmd, 0, 1, &f.ui.buf, &zero);
            c.vkCmdDraw(cmd, 4, @intCast(nu), 0, 0);
        }
        c.vkCmdEndRendering(cmd);

        var shot: ?Buffer = null;
        defer if (shot) |b| r.destroyBuffer(b);
        const present: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_NONE, .access = 0, .layout = c.VK_IMAGE_LAYOUT_PRESENT_SRC_KHR };
        if (r.capture != null) {
            shot = try r.createBuffer(@as(usize, r.extent.width) * r.extent.height * 4, c.VK_BUFFER_USAGE_TRANSFER_DST_BIT);
            barrier(cmd, r.images[idx], c.VK_IMAGE_ASPECT_COLOR_BIT, s_color, s_copy_src);
            const reg: c.VkBufferImageCopy = .{
                .imageSubresource = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .layerCount = 1 },
                .imageExtent = .{ .width = r.extent.width, .height = r.extent.height, .depth = 1 },
            };
            c.vkCmdCopyImageToBuffer(cmd, r.images[idx], s_copy_src.layout, shot.?.buf, 1, &reg);
            barrier(cmd, r.images[idx], c.VK_IMAGE_ASPECT_COLOR_BIT, s_copy_src, present);
        } else barrier(cmd, r.images[idx], c.VK_IMAGE_ASPECT_COLOR_BIT, s_color, present);
        try check(c.vkEndCommandBuffer(cmd));

        const wait: c.VkSemaphoreSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = f.acquired, .stageMask = c.VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT };
        const sig: c.VkSemaphoreSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = r.present_sems[idx], .stageMask = c.VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT };
        const ci: c.VkCommandBufferSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = cmd };
        const sub: c.VkSubmitInfo2 = .{
            .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2,
            .waitSemaphoreInfoCount = 1,
            .pWaitSemaphoreInfos = &wait,
            .commandBufferInfoCount = 1,
            .pCommandBufferInfos = &ci,
            .signalSemaphoreInfoCount = 1,
            .pSignalSemaphoreInfos = &sig,
        };
        try check(c.vkQueueSubmit2(r.queue, 1, &sub, f.fence));
        if (shot) |b| {
            try check(c.vkWaitForFences(r.dev, 1, &f.fence, 1, std.math.maxInt(u64)));
            const out = r.capture.?;
            @memcpy(out, b.ptr[0..out.len]);
            r.capture = null;
        }
        const pi: c.VkPresentInfoKHR = .{
            .sType = c.VK_STRUCTURE_TYPE_PRESENT_INFO_KHR,
            .waitSemaphoreCount = 1,
            .pWaitSemaphores = &r.present_sems[idx],
            .swapchainCount = 1,
            .pSwapchains = &r.swapchain,
            .pImageIndices = &idx,
        };
        const pr = c.vkQueuePresentKHR(r.queue, &pi);
        if (pr == c.VK_ERROR_OUT_OF_DATE_KHR or pr == c.VK_SUBOPTIMAL_KHR) r.needs_resize = true else try check(pr);
        r.cur = (r.cur + 1) % frames;
    }

    pub fn deinit(r: *Renderer) void {
        _ = c.vkDeviceWaitIdle(r.dev);
        swapchain.destroySwapchainViews(r);
        c.vkDestroySwapchainKHR(r.dev, r.swapchain, null);
        for (&r.frame) |*f| {
            c.vkDestroyCommandPool(r.dev, f.pool, null);
            c.vkDestroyFence(r.dev, f.fence, null);
            c.vkDestroySemaphore(r.dev, f.acquired, null);
            for ([_]Buffer{ f.uniform, f.decals, f.ui, f.particles, f.ribbons, f.skinned, f.bones, f.fog_staging }) |b| r.destroyBuffer(b); r.destroyImage(f.fog);
        }
        for ([_]c.VkPipeline{ r.p_ground, r.p_decal, r.p_ui, r.p_particle, r.p_ribbon, r.p_down, r.p_up, r.p_composite, r.p_skin, r.p_skin_shadow }) |p| c.vkDestroyPipeline(r.dev, p, null);
        c.vkDestroyPipelineLayout(r.dev, r.layout, null);
        c.vkDestroyDescriptorPool(r.dev, r.desc_pool, null);
        c.vkDestroyDescriptorPool(r.dev, r.post_pool, null);
        c.vkDestroyDescriptorSetLayout(r.dev, r.post_layout, null);
        c.vkDestroyDescriptorSetLayout(r.dev, r.set_layout, null);
        c.vkDestroySampler(r.dev, r.sampler, null);
        c.vkDestroySampler(r.dev, r.shadow_sampler, null);
        for ([_]Image{ r.shadow, r.ground, r.font }) |im| r.destroyImage(im);
        r.destroyBuffer(r.geo);
        r.destroyBuffer(r.font_staging);
        c.vkDestroyDevice(r.dev, null);
        c.vkDestroySurfaceKHR(r.instance, r.surface, null);
        if (r.messenger != null) {
            const f: c.PFN_vkDestroyDebugUtilsMessengerEXT = @ptrCast(c.vkGetInstanceProcAddr(r.instance, "vkDestroyDebugUtilsMessengerEXT"));
            if (f) |destroy| destroy(r.instance, r.messenger, null);
        }
        c.vkDestroyInstance(r.instance, null);
        r.gpa.destroy(r);
    }
};

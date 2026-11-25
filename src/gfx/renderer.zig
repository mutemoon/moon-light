//! Vulkan 1.3 renderer: dynamic rendering, synchronization2, 4x MSAA, one shadow map,
//! one skinned-mesh pipeline for every asset, ground decals, particles and an SDF/glyph UI batch.
const std = @import("std");
const c = @import("c");
const math = @import("../math.zig");
const assets = @import("../assets.zig");
const sk = @import("../skeleton.zig");
const Mat4 = math.Mat4;

const frames = 2;
const max_decals = 2048;
/// Mirrored in ground.vert and decal.vert.
pub const tile_row = 14;
pub const water_tile = tile_row * tile_row;
const tile_verts = 28 * 28 * 6;
const decal_verts = 12 * 12 * 6;
const max_ui = 8192;
const max_particles = 8192;
const max_ribbons = 1024;
const bloom_levels = 5;
const hdr_format = c.VK_FORMAT_R16G16B16A16_SFLOAT;
pub const max_lights = 16;
const shadow_size = 2048;
const samples = c.VK_SAMPLE_COUNT_4_BIT;
const depth_format = c.VK_FORMAT_D32_SFLOAT;
pub const atlas_size = 2048;

pub const Decal = extern struct { rect: [4]f32, color: [4]f32, shape: [4]f32, extra: [4]f32 };
pub const Particle = extern struct { pos_size: [4]f32, color: [4]f32, axis: [4]f32, param: [4]f32 };
/// Trail quad: a,b newer edge, c,d older edge; w = age.
pub const Ribbon = extern struct { a: [4]f32, b: [4]f32, c: [4]f32, d: [4]f32, color: [4]f32 };
pub const UiQuad = extern struct { rect: [4]f32, uv: [4]f32, color: [4]f32, border: [4]f32, param: [4]f32 };
/// inst: bone base, flash, frozen, glow boost. team: rgb, crack frequency. hue: rgb, crack amount.
pub const Skinned = extern struct { inst: [4]f32, team: [4]f32, hue: [4]f32 = .{ 0, 0, 0, 0 } };
const max_skinned = 4096;
const max_bones = 16384;
const mesh_kinds = assets.count * 2;
pub const FrameUniform = extern struct { view_proj: Mat4, light_proj: Mat4, eye: [4]f32, sun: [4]f32, screen: [4]f32, light_pos: [max_lights][4]f32, light_col: [max_lights][4]f32 };

/// CPU-side draw list, rebuilt every frame.
pub const Scene = struct {
    uniform: FrameUniform = undefined,
    decals: std.ArrayList(Decal) = .empty,
    ui: std.ArrayList(UiQuad) = .empty,
    particles: std.ArrayList(Particle) = .empty,
    ribbons: std.ArrayList(Ribbon) = .empty,
    lights: std.ArrayList([2][4]f32) = .empty,
    /// Indexed by asset * 2 + lod.
    skinned: [mesh_kinds]std.ArrayList(Skinned) = @splat(.empty),
    bones: std.ArrayList(Mat4) = .empty,
    /// Ground tiles to draw; `water_tile` and up are water surfaces.
    tiles: std.ArrayList(u32) = .empty,

    pub fn clear(s: *Scene) void {
        s.decals.clearRetainingCapacity();
        s.ui.clearRetainingCapacity();
        s.particles.clearRetainingCapacity();
        s.ribbons.clearRetainingCapacity();
        s.lights.clearRetainingCapacity();
        for (&s.skinned) |*k| k.clearRetainingCapacity();
        s.bones.clearRetainingCapacity();
        s.tiles.clearRetainingCapacity();
    }
    pub fn deinit(s: *Scene, gpa: std.mem.Allocator) void {
        s.decals.deinit(gpa);
        s.tiles.deinit(gpa);
        s.ui.deinit(gpa);
        s.particles.deinit(gpa);
        s.ribbons.deinit(gpa);
        s.lights.deinit(gpa);
        for (&s.skinned) |*k| k.deinit(gpa);
        s.bones.deinit(gpa);
    }
};

/// Font pixels plus the rows touched since the last upload.
pub const AtlasSource = struct { pixels: []const u8, dirty_lo: *u32, dirty_hi: *u32 };

fn check(r: c.VkResult) !void {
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
    set: c.VkDescriptorSet,
};

pub const Renderer = struct {
    gpa: std.mem.Allocator,
    window: *c.GLFWwindow,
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

    pub fn init(gpa: std.mem.Allocator, io: std.Io, window: *c.GLFWwindow, ground_px: []const u8, gw: u32, gh: u32, validate: bool) !*Renderer {
        const r = try gpa.create(Renderer);
        errdefer gpa.destroy(r);
        r.* = undefined;
        r.gpa = gpa;
        r.io = io;
        r.window = window;
        r.swapchain = null;
        r.images = &.{};
        r.views = &.{};
        r.present_sems = &.{};
        r.cur = 0;
        r.needs_resize = false;
        r.capture = null;
        r.messenger = null;
        try r.initDevice(validate);
        try r.initResources(ground_px, gw, gh);
        try r.initPipelines();
        try r.createSwapchain();
        return r;
    }

    fn initDevice(r: *Renderer, validate: bool) !void {
        var n: u32 = 0;
        const glfw_ext = c.glfwGetRequiredInstanceExtensions(&n);
        if (glfw_ext == null) return error.VulkanUnavailable;
        var ext: [16][*c]const u8 = undefined;
        var ne: usize = 0;
        while (ne < n) : (ne += 1) ext[ne] = glfw_ext[ne];
        // Required for MoltenVK to be enumerated; absent on native drivers.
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
        const app: c.VkApplicationInfo = .{ .sType = c.VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = "moon-moba", .apiVersion = (1 << 22) | (3 << 12) };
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
        try check(c.glfwCreateWindowSurface(r.instance, r.window, null, &r.surface));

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

        const prio: f32 = 1;
        const qci: c.VkDeviceQueueCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = r.family, .queueCount = 1, .pQueuePriorities = &prio };
        var f13: c.VkPhysicalDeviceVulkan13Features = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1, .shaderDemoteToHelperInvocation = 1 };
        // Portability drivers (MoltenVK) gate comparison samplers behind a feature bit.
        const portability = r.deviceExt("VK_KHR_portability_subset");
        var psub: c.VkPhysicalDevicePortabilitySubsetFeaturesKHR = .{ .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PORTABILITY_SUBSET_FEATURES_KHR, .mutableComparisonSamplers = 1 };
        if (portability) f13.pNext = &psub;
        var dext: [2][*c]const u8 = .{ "VK_KHR_swapchain", "VK_KHR_portability_subset" };
        const dci: c.VkDeviceCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
            .pNext = &f13,
            .queueCreateInfoCount = 1,
            .pQueueCreateInfos = &qci,
            .enabledExtensionCount = if (portability) 2 else 1,
            .ppEnabledExtensionNames = &dext,
        };
        try check(c.vkCreateDevice(r.phys, &dci, null, &r.dev));
        c.vkGetDeviceQueue(r.dev, r.family, 0, &r.queue);

        var fmts: [64]c.VkSurfaceFormatKHR = undefined;
        var nfmt: u32 = fmts.len;
        _ = c.vkGetPhysicalDeviceSurfaceFormatsKHR(r.phys, r.surface, &nfmt, &fmts);
        r.format = for (fmts[0..nfmt]) |f| {
            if (f.format == c.VK_FORMAT_B8G8R8A8_SRGB and f.colorSpace == c.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) break f;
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
        const ai: c.VkMemoryAllocateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
            .allocationSize = req.size,
            .memoryTypeIndex = try r.memType(req.memoryTypeBits, c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT),
        };
        try check(c.vkAllocateMemory(r.dev, &ai, null, &b.mem));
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

    fn createImage(r: *Renderer, w: u32, h: u32, format: c.VkFormat, usage: u32, smp: u32, aspect: u32) !Image {
        var im: Image = undefined;
        const ci: c.VkImageCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
            .imageType = c.VK_IMAGE_TYPE_2D,
            .format = format,
            .extent = .{ .width = w, .height = h, .depth = 1 },
            .mipLevels = 1,
            .arrayLayers = 1,
            .samples = @intCast(smp),
            .tiling = c.VK_IMAGE_TILING_OPTIMAL,
            .usage = usage,
        };
        try check(c.vkCreateImage(r.dev, &ci, null, &im.img));
        var req: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(r.dev, im.img, &req);
        const ai: c.VkMemoryAllocateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
            .allocationSize = req.size,
            .memoryTypeIndex = try r.memType(req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT),
        };
        try check(c.vkAllocateMemory(r.dev, &ai, null, &im.mem));
        try check(c.vkBindImageMemory(r.dev, im.img, im.mem, 0));
        im.view = try r.createView(im.img, format, aspect);
        return im;
    }

    fn createView(r: *Renderer, img: c.VkImage, format: c.VkFormat, aspect: u32) !c.VkImageView {
        const vi: c.VkImageViewCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
            .image = img,
            .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
            .format = format,
            .subresourceRange = .{ .aspectMask = aspect, .levelCount = 1, .layerCount = 1 },
        };
        var v: c.VkImageView = undefined;
        try check(c.vkCreateImageView(r.dev, &vi, null, &v));
        return v;
    }

    fn destroyImage(r: *Renderer, im: Image) void {
        c.vkDestroyImageView(r.dev, im.view, null);
        c.vkDestroyImage(r.dev, im.img, null);
        c.vkFreeMemory(r.dev, im.mem, null);
    }

    fn loadBlob(r: *Renderer, comptime name: []const u8) ![]u8 {
        const dir = try std.process.executableDirPathAlloc(r.io, r.gpa);
        defer r.gpa.free(dir);
        const path = try std.fs.path.join(r.gpa, &.{ dir, "../" ++ name });
        defer r.gpa.free(path);
        return std.Io.Dir.cwd().readFileAlloc(r.io, path, r.gpa, .unlimited) catch
            std.Io.Dir.cwd().readFileAlloc(r.io, "zig-out/" ++ name, r.gpa, .unlimited);
    }

    fn initResources(r: *Renderer, ground_px: []const u8, gw: u32, gh: u32) !void {
        // assets.bin holds two LODs per named asset, terrain.bin one mesh per wall chunk; they share one buffer.
        const blob = try r.loadBlob("assets.bin");
        defer r.gpa.free(blob);
        const land = try r.loadBlob("terrain.bin");
        defer r.gpa.free(land);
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
        r.geo = try r.createBuffer(blob.len - hs + land.len - ls, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT | c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT);
        var o: usize = 0;
        for ([_][]const u8{ blob[hs..][0 .. nv * vs], land[ls..][0 .. lv * vs], blob[hs + nv * vs ..] }) |part| {
            @memcpy(r.geo.ptr[o..][0..part.len], part);
            o += part.len;
        }
        const land_idx = land[ls + lv * vs ..];
        const dst: [*]align(1) u32 = @ptrCast(r.geo.ptr + o);
        for (0..land_idx.len / 4) |k| dst[k] = std.mem.readInt(u32, land_idx[k * 4 ..][0..4], .little) + nv;

        r.shadow = try r.createImage(shadow_size, shadow_size, depth_format, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT, 1, c.VK_IMAGE_ASPECT_DEPTH_BIT);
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

        var binds: [5]c.VkDescriptorSetLayoutBinding = undefined;
        for (&binds, 0..) |*b, i| b.* = .{
            .binding = @intCast(i),
            .descriptorType = if (i == 0) c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER else if (i == 4) c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER else c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        };
        const li: c.VkDescriptorSetLayoutCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = 5, .pBindings = &binds };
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
            .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = frames * 3 },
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
            };
            var ws: [5]c.VkWriteDescriptorSet = undefined;
            for (&ws, 0..) |*w, i| w.* = .{
                .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
                .dstSet = f.set,
                .dstBinding = @intCast(i),
                .descriptorCount = 1,
                .descriptorType = binds[i].descriptorType,
                .pBufferInfo = if (i == 0) &bi else if (i == 4) &bb else null,
                .pImageInfo = if (i > 0 and i < 4) &ii[i - 1] else null,
            };
            c.vkUpdateDescriptorSets(r.dev, 5, &ws, 0, null);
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
        try check(c.vkEndCommandBuffer(cmd));
        const ci: c.VkCommandBufferSubmitInfo = .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, .commandBuffer = cmd };
        const sub: c.VkSubmitInfo2 = .{ .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2, .commandBufferInfoCount = 1, .pCommandBufferInfos = &ci };
        try check(c.vkQueueSubmit2(r.queue, 1, &sub, null));
        try check(c.vkQueueWaitIdle(r.queue));
    }

    fn createSemaphore(r: *Renderer) !c.VkSemaphore {
        const si: c.VkSemaphoreCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO };
        var s: c.VkSemaphore = undefined;
        try check(c.vkCreateSemaphore(r.dev, &si, null, &s));
        return s;
    }

    // ---------------------------------------------------------- pipelines

    fn shader(r: *Renderer, comptime name: []const u8) !c.VkShaderModule {
        const raw = @embedFile(name);
        const code: [raw.len]u8 align(4) = raw.*;
        const ci: c.VkShaderModuleCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = raw.len, .pCode = @ptrCast(&code) };
        var m: c.VkShaderModule = undefined;
        try check(c.vkCreateShaderModule(r.dev, &ci, null, &m));
        return m;
    }

    const PipelineDesc = struct {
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
    };

    fn pipeline(r: *Renderer, comptime vs: []const u8, comptime fs: ?[]const u8, d: PipelineDesc) !c.VkPipeline {
        const vm = try r.shader(vs);
        defer c.vkDestroyShaderModule(r.dev, vm, null);
        const fm: c.VkShaderModule = if (fs) |f| try r.shader(f) else null;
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
            .cullMode = c.VK_CULL_MODE_NONE,
            .lineWidth = 1,
            .depthBiasEnable = if (d.shadow) 1 else 0,
            .depthBiasConstantFactor = 1.5,
            .depthBiasSlopeFactor = 2.0,
        };
        const ms: c.VkPipelineMultisampleStateCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO, .rasterizationSamples = if (d.shadow or d.post) c.VK_SAMPLE_COUNT_1_BIT else samples };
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

    fn initPipelines(r: *Renderer) !void {
        const v3 = c.VK_FORMAT_R32G32B32_SFLOAT;
        const v4 = c.VK_FORMAT_R32G32B32A32_SFLOAT;
        const A = c.VkVertexInputAttributeDescription;
        r.p_ground = try r.pipeline("ground.vert", "ground.frag", .{ .strides = &.{}, .per_vertex = false, .attrs = &.{}, .strip = false });
        var inst: [5]A = undefined;
        for (&inst, 0..) |*a, i| a.* = .{ .location = @intCast(i), .binding = 0, .format = v4, .offset = @intCast(i * 16) };
        r.p_decal = try r.pipeline("decal.vert", "decal.frag", .{ .strides = &.{@sizeOf(Decal)}, .per_vertex = false, .attrs = inst[0..4], .strip = false, .blend = .premul, .depth_write = false });
        r.p_ui = try r.pipeline("ui.vert", "ui.frag", .{ .strides = &.{@sizeOf(UiQuad)}, .per_vertex = false, .attrs = &inst, .strip = true, .blend = .alpha, .post = true, .to_swapchain = true });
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
        };
        const sstr = [_]u32{ @sizeOf(sk.Vertex), @sizeOf(Skinned) };
        r.p_skin = try r.pipeline("skin.vert", "skin.frag", .{ .strides = &sstr, .per_vertex = true, .attrs = &skin_attrs, .strip = false });
        r.p_skin_shadow = try r.pipeline("skin_shadow.vert", null, .{ .strides = &sstr, .per_vertex = true, .attrs = skin_attrs[0..4], .strip = false, .shadow = true });
        r.p_particle = try r.pipeline("particle.vert", "particle.frag", .{ .strides = &.{@sizeOf(Particle)}, .per_vertex = false, .attrs = inst[0..4], .strip = true, .blend = .premul, .depth_write = false });
        r.p_ribbon = try r.pipeline("ribbon.vert", "ribbon.frag", .{ .strides = &.{@sizeOf(Ribbon)}, .per_vertex = false, .attrs = &inst, .strip = true, .blend = .premul, .depth_write = false });
        const fs: PipelineDesc = .{ .strides = &.{}, .per_vertex = false, .attrs = &.{}, .strip = false, .post = true };
        r.p_down = try r.pipeline("full.vert", "down.frag", fs);
        var up = fs;
        up.blend = .add;
        r.p_up = try r.pipeline("full.vert", "up.frag", up);
        var cp = fs;
        cp.to_swapchain = true;
        r.p_composite = try r.pipeline("full.vert", "composite.frag", cp);
    }

    // ---------------------------------------------------------- swapchain

    fn destroySwapchainViews(r: *Renderer) void {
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

    fn createSwapchain(r: *Renderer) !void {
        _ = c.vkDeviceWaitIdle(r.dev);
        var caps: c.VkSurfaceCapabilitiesKHR = undefined;
        try check(c.vkGetPhysicalDeviceSurfaceCapabilitiesKHR(r.phys, r.surface, &caps));
        var ext = caps.currentExtent;
        if (ext.width == std.math.maxInt(u32)) {
            var w: c_int = 0;
            var h: c_int = 0;
            c.glfwGetFramebufferSize(r.window, &w, &h);
            ext.width = std.math.clamp(@as(u32, @intCast(w)), caps.minImageExtent.width, caps.maxImageExtent.width);
            ext.height = std.math.clamp(@as(u32, @intCast(h)), caps.minImageExtent.height, caps.maxImageExtent.height);
        }
        if (ext.width == 0 or ext.height == 0) return error.Minimized;
        var count = @max(caps.minImageCount + 1, 3);
        if (caps.maxImageCount > 0) count = @min(count, caps.maxImageCount);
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
            .presentMode = c.VK_PRESENT_MODE_FIFO_KHR,
            .clipped = 1,
            .oldSwapchain = old,
        };
        var sc: c.VkSwapchainKHR = undefined;
        try check(c.vkCreateSwapchainKHR(r.dev, &ci, null, &sc));
        r.destroySwapchainViews();
        if (old != null) c.vkDestroySwapchainKHR(r.dev, old, null);
        r.swapchain = sc;
        r.extent = ext;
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
        r.hdr = try r.createImage(ext.width, ext.height, hdr_format, rt, 1, c.VK_IMAGE_ASPECT_COLOR_BIT);
        for (&r.bloom, 0..) |*b, i| {
            const e = bloomExtent(ext, i);
            b.* = try r.createImage(e.width, e.height, hdr_format, rt, 1, c.VK_IMAGE_ASPECT_COLOR_BIT);
        }
        for (r.post_sets, 0..) |set, i| {
            const a = if (i == 0 or i == bloom_levels + 1) r.hdr.view else r.bloom[i - 1].view;
            const b = if (i == bloom_levels + 1) r.bloom[0].view else a;
            const ro = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
            const ii = [_]c.VkDescriptorImageInfo{ .{ .sampler = r.sampler, .imageView = a, .imageLayout = ro }, .{ .sampler = r.sampler, .imageView = b, .imageLayout = ro } };
            const ws: c.VkWriteDescriptorSet = .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = set, .dstBinding = 0, .descriptorCount = 2, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &ii };
            c.vkUpdateDescriptorSets(r.dev, 1, &ws, 0, null);
        }
        r.msaa = try r.createImage(ext.width, ext.height, hdr_format, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, samples, c.VK_IMAGE_ASPECT_COLOR_BIT);
        r.depth = try r.createImage(ext.width, ext.height, depth_format, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, samples, c.VK_IMAGE_ASPECT_DEPTH_BIT);
        r.needs_resize = false;
    }

    // -------------------------------------------------------------- frame

    fn bloomExtent(e: c.VkExtent2D, i: usize) c.VkExtent2D {
        const s: u5 = @intCast(i + 1);
        return .{ .width = @max(1, e.width >> s), .height = @max(1, e.height >> s) };
    }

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

    const Sync = struct { stage: u64, access: u64, layout: u32 };

    fn barrier(cmd: c.VkCommandBuffer, img: c.VkImage, aspect: u32, from: Sync, to: Sync) void {
        const b: c.VkImageMemoryBarrier2 = .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
            .srcStageMask = from.stage,
            .srcAccessMask = from.access,
            .dstStageMask = to.stage,
            .dstAccessMask = to.access,
            .oldLayout = from.layout,
            .newLayout = to.layout,
            .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
            .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
            .image = img,
            .subresourceRange = .{ .aspectMask = aspect, .levelCount = 1, .layerCount = 1 },
        };
        const d: c.VkDependencyInfo = .{ .sType = c.VK_STRUCTURE_TYPE_DEPENDENCY_INFO, .imageMemoryBarrierCount = 1, .pImageMemoryBarriers = &b };
        c.vkCmdPipelineBarrier2(cmd, &d);
    }

    const s_frag: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_FRAGMENT_SHADER_BIT, .access = c.VK_ACCESS_2_SHADER_READ_BIT, .layout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
    const s_copy_dst: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_COPY_BIT, .access = c.VK_ACCESS_2_TRANSFER_WRITE_BIT, .layout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL };
    const s_copy_src: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_COPY_BIT, .access = c.VK_ACCESS_2_TRANSFER_READ_BIT, .layout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL };
    const s_color: Sync = .{ .stage = c.VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT, .access = c.VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT, .layout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
    const s_blend: Sync = .{ .stage = s_color.stage, .access = s_color.access | c.VK_ACCESS_2_COLOR_ATTACHMENT_READ_BIT, .layout = s_color.layout };
    const s_depth: Sync = .{
        .stage = c.VK_PIPELINE_STAGE_2_EARLY_FRAGMENT_TESTS_BIT | c.VK_PIPELINE_STAGE_2_LATE_FRAGMENT_TESTS_BIT,
        .access = c.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT | c.VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_READ_BIT,
        .layout = c.VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL,
    };

    fn undef(s: Sync) Sync {
        return .{ .stage = s.stage, .access = s.access, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED };
    }

    fn toDst(cmd: c.VkCommandBuffer, img: c.VkImage, old: u32) void {
        barrier(cmd, img, c.VK_IMAGE_ASPECT_COLOR_BIT, .{ .stage = s_frag.stage, .access = 0, .layout = old }, s_copy_dst);
    }
    fn toRead(cmd: c.VkCommandBuffer, img: c.VkImage) void {
        barrier(cmd, img, c.VK_IMAGE_ASPECT_COLOR_BIT, s_copy_dst, s_frag);
    }

    /// Copy rows [y0, y1) of a tightly packed buffer. R8 and RGBA8 offsets both follow from `bpp`.
    fn copyToImage(cmd: c.VkCommandBuffer, buf: c.VkBuffer, img: c.VkImage, w: u32, y0: u32, y1: u32) void {
        const reg: c.VkBufferImageCopy = .{
            .bufferOffset = @as(u64, y0) * w, // partial copies are only used for the R8 atlas
            .imageSubresource = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .layerCount = 1 },
            .imageOffset = .{ .x = 0, .y = @intCast(y0), .z = 0 },
            .imageExtent = .{ .width = w, .height = y1 - y0, .depth = 1 },
        };
        c.vkCmdCopyBufferToImage(cmd, buf, img, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &reg);
    }

    fn setViewport(cmd: c.VkCommandBuffer, w: u32, h: u32) void {
        const vp: c.VkViewport = .{ .x = 0, .y = 0, .width = @floatFromInt(w), .height = @floatFromInt(h), .minDepth = 0, .maxDepth = 1 };
        const sc: c.VkRect2D = .{ .extent = .{ .width = w, .height = h } };
        c.vkCmdSetViewport(cmd, 0, 1, &vp);
        c.vkCmdSetScissor(cmd, 0, 1, &sc);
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
            if (n > 0) c.vkCmdDrawIndexed(f.cmd, h.index_count, n, h.first_index, 0, first);
            first += n;
        }
    }

    pub fn draw(r: *Renderer, s: *Scene, atlas: AtlasSource) !void {
        if (r.needs_resize) r.createSwapchain() catch |e| switch (e) {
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
                .renderArea = .{ .extent = .{ .width = shadow_size, .height = shadow_size } },
                .layerCount = 1,
                .pDepthAttachment = &da,
            };
            c.vkCmdBeginRendering(cmd, &ri);
            setViewport(cmd, shadow_size, shadow_size);
            r.drawSkinned(f, s, r.p_skin_shadow, true);
            c.vkCmdEndRendering(cmd);
        }
        barrier(cmd, r.shadow.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, s_depth, s_frag);

        // Main pass.
        barrier(cmd, r.hdr.img, c.VK_IMAGE_ASPECT_COLOR_BIT, .{ .stage = s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, s_color);
        barrier(cmd, r.msaa.img, c.VK_IMAGE_ASPECT_COLOR_BIT, undef(s_color), s_color);
        barrier(cmd, r.depth.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, undef(s_depth), s_depth);
        {
            const ca: c.VkRenderingAttachmentInfo = .{
                .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
                .imageView = r.msaa.view,
                .imageLayout = s_color.layout,
                .resolveMode = c.VK_RESOLVE_MODE_AVERAGE_BIT,
                .resolveImageView = r.hdr.view,
                .resolveImageLayout = s_color.layout,
                .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
                .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
                .clearValue = .{ .color = .{ .float32 = .{ 0.01, 0.015, 0.02, 1 } } },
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
                .renderArea = .{ .extent = r.extent },
                .layerCount = 1,
                .colorAttachmentCount = 1,
                .pColorAttachments = &ca,
                .pDepthAttachment = &da,
            };
            c.vkCmdBeginRendering(cmd, &ri);
            setViewport(cmd, r.extent.width, r.extent.height);
            r.drawSkinned(f, s, r.p_skin, false);
            c.vkCmdBindPipeline(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, r.p_ground);
            for (s.tiles.items) |i| c.vkCmdDraw(cmd, if (i < water_tile) tile_verts else 6, 1, 0, i);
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
        barrier(cmd, r.hdr.img, col, s_color, s_frag);
        for (0..bloom_levels) |i| {
            barrier(cmd, r.bloom[i].img, col, .{ .stage = s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, s_color);
            r.fullscreen(cmd, r.p_down, r.bloom[i].view, bloomExtent(r.extent, i), false, i, if (i == 0) 1 else 0);
            c.vkCmdEndRendering(cmd);
            barrier(cmd, r.bloom[i].img, col, s_color, s_frag);
        }
        var lvl: usize = bloom_levels - 1;
        while (lvl > 0) : (lvl -= 1) {
            barrier(cmd, r.bloom[lvl - 1].img, col, s_frag, s_blend);
            r.fullscreen(cmd, r.p_up, r.bloom[lvl - 1].view, bloomExtent(r.extent, lvl - 1), true, lvl + 1, 0);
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
        r.destroySwapchainViews();
        c.vkDestroySwapchainKHR(r.dev, r.swapchain, null);
        for (&r.frame) |*f| {
            c.vkDestroyCommandPool(r.dev, f.pool, null);
            c.vkDestroyFence(r.dev, f.fence, null);
            c.vkDestroySemaphore(r.dev, f.acquired, null);
            for ([_]Buffer{ f.uniform, f.decals, f.ui, f.particles, f.ribbons, f.skinned, f.bones }) |b| r.destroyBuffer(b);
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

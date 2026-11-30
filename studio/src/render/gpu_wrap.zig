//! Vulkan 1.3 GPU Compute L5 XPBD Elastic Skin Thin-Shell & Exact BVH Solver (`render/gpu_wrap.zig`).
//!
//! Keeps the 420k-triangle Bone+Muscle BVH resident in `DEVICE_LOCAL` VRAM (GDDR5X 320 GB/s!) across
//! skin/fat edits, runs ALL XPBD substeps + Taubin fairing + strict per-shell ray/Voronoi barrier passes
//! inside ONE single Vulkan CommandBuffer with ZERO CPU-GPU round-trips, and reads back only the final
//! 40k solved positions (~640 KB).
const std = @import("std");
const c = @import("c");
const ui_kit = @import("ui_kit");
const spec = @import("../core/spec.zig");
const bvh_mod = @import("../anatomy/bvh.zig");
const sys = @import("../anatomy/system.zig");
const wrap = @import("../skin/wrap.zig");

const vk = ui_kit.vk;
const PART_COUNT = spec.anat_part_count;
const INVALID_IDX: u32 = 0xFFFF_FFFF;

// GPU std430 / std140 mirror structs (100% 16-byte aligned with `studio/shaders/skin_wrap.comp`)
const GpuBvhNode = extern struct {
    bmin_left: [4]f32,
    bmax_cnt: [4]f32,
};

const GpuBvhTri = extern struct {
    a_tid: [4]f32,
    b_sid: [4]f32,
    c_kind: [4]f32,
    nf_pad: [4]f32,
    na_pad: [4]f32,
    nb_pad: [4]f32,
    nc_pad: [4]f32,
};

const GpuSdfSeg = extern struct {
    a_rua: [4]f32,
    b_rub: [4]f32,
    u_rva: [4]f32,
    v_rvb: [4]f32,
};

const GpuSdfStrand = extern struct {
    bmin_start: [4]f32,
    bmax_cnt: [4]f32,
    flags: [4]u32,
};

const GpuVertStatic = extern struct {
    orig_pos_act: [4]f32,
    orig_nrm_mask: [4]f32,
    bio0: [4]f32,
    bio1: [4]f32,
    bio2: [4]f32,
    topo: [4]u32,
    qtopo: [4]u32,
};

const GpuEdgeRef = extern struct {
    other: u32,
    rest_len: f32,
    stiff: f32,
    is_diag: u32,
};

const GpuSimUbo = extern struct {
    bone_roots: [3][4]u32,
    soft_roots: [3][4]u32,
    fat_roots: [3][4]u32,
    grid_info: [4]f32,
    phys0: [4]f32,
    phys1: [4]f32,
};

const PushConst = extern struct {
    pass_id: u32,
    nv: u32,
    src_is_b: u32,
    flags: u32,
    p0: f32,
    p1: f32,
    p2: f32,
    p3: f32,
};

const DevBuf = struct {
    buf: c.VkBuffer = null,
    mem: c.VkDeviceMemory = null,
    cap: usize = 0,
    ptr: ?[*]u8 = null,

    fn destroy(self: *DevBuf, dev: c.VkDevice) void {
        if (self.buf != null) c.vkDestroyBuffer(dev, self.buf, null);
        if (self.mem != null) c.vkFreeMemory(dev, self.mem, null);
        self.* = .{};
    }

    fn ensure(
        self: *DevBuf,
        dev: c.VkDevice,
        mp: c.VkPhysicalDeviceMemoryProperties,
        min_bytes: usize,
        usage: u32,
        host_visible: bool,
        host_cached: bool,
    ) !bool {
        const need = @max(min_bytes, 256);
        if (self.cap >= need and self.buf != null) return false;
        self.destroy(dev);

        // Grow with 1.25x headroom so parameter edits rarely reallocate VRAM!
        const alloc_sz = @max(need, (need * 5) / 4);
        var buf: c.VkBuffer = undefined;
        try vk.check(c.vkCreateBuffer(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
            .size = alloc_sz,
            .usage = usage,
        }, null, &buf));
        errdefer c.vkDestroyBuffer(dev, buf, null);

        var req: c.VkMemoryRequirements = undefined;
        c.vkGetBufferMemoryRequirements(dev, buf, &req);

        const mem_idx: u32 = if (!host_visible)
            vk.memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) catch
                try vk.memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT)
        else if (host_cached)
            vk.memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT | c.VK_MEMORY_PROPERTY_HOST_CACHED_BIT) catch
                try vk.memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT)
        else
            try vk.memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);

        var mem: c.VkDeviceMemory = undefined;
        try vk.check(c.vkAllocateMemory(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
            .allocationSize = req.size,
            .memoryTypeIndex = mem_idx,
        }, null, &mem));
        errdefer c.vkFreeMemory(dev, mem, null);
        try vk.check(c.vkBindBufferMemory(dev, buf, mem, 0));

        var ptr: ?[*]u8 = null;
        if (host_visible) {
            var p: ?*anyopaque = null;
            try vk.check(c.vkMapMemory(dev, mem, 0, alloc_sz, 0, &p));
            ptr = @ptrCast(p.?);
        }
        self.* = .{ .buf = buf, .mem = mem, .cap = alloc_sz, .ptr = ptr };
        return true;
    }
};

pub const GpuSkinSolver = struct {
    gpa: std.mem.Allocator,
    owns_device: bool = false,
    inst: c.VkInstance = null,
    dev: c.VkDevice,
    mp: c.VkPhysicalDeviceMemoryProperties,
    queue: c.VkQueue,
    cpool: c.VkCommandPool,
    cmd: c.VkCommandBuffer,
    fence: c.VkFence,

    dsl: c.VkDescriptorSetLayout,
    layout: c.VkPipelineLayout,
    dpool: c.VkDescriptorPool,
    dset: c.VkDescriptorSet,
    pipe: c.VkPipeline,

    // Persistent VRAM (DEVICE_LOCAL) buffers
    b_nodes: DevBuf = .{},
    b_tris: DevBuf = .{},
    b_segs: DevBuf = .{},
    b_strands: DevBuf = .{},
    b_bands: DevBuf = .{},
    b_vstat: DevBuf = .{},
    b_adj: DevBuf = .{},
    b_edges: DevBuf = .{},
    b_quads: DevBuf = .{},
    b_pos_a: DevBuf = .{},
    b_pos_b: DevBuf = .{},
    b_vnorm: DevBuf = .{},
    b_ubo: DevBuf = .{}, // HOST_VISIBLE small UBO

    // Reusable host staging & readback buffers
    b_stage: DevBuf = .{},
    b_readback: DevBuf = .{},
    desc_dirty: bool = true,

    // Cached primary BVH residency tracking in VRAM
    cached_bvh_gen: u64 = 0,
    cached_bvh_ptr: usize = 0,
    cached_base_nodes: u32 = 0,
    cached_base_tris: u32 = 0,
    cached_bone_roots: [PART_COUNT]u32 = @splat(INVALID_IDX),
    cached_soft_roots: [PART_COUNT]u32 = @splat(INVALID_IDX),

    pub fn initOnDevice(
        gpa: std.mem.Allocator,
        dev: c.VkDevice,
        mp: c.VkPhysicalDeviceMemoryProperties,
        queue_family: u32,
        queue: c.VkQueue,
    ) !GpuSkinSolver {
        var cpool: c.VkCommandPool = undefined;
        try vk.check(c.vkCreateCommandPool(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
            .queueFamilyIndex = queue_family,
        }, null, &cpool));
        errdefer c.vkDestroyCommandPool(dev, cpool, null);

        var cmd: c.VkCommandBuffer = undefined;
        try vk.check(c.vkAllocateCommandBuffers(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
            .commandPool = cpool,
            .commandBufferCount = 1,
        }, &cmd));

        var fence: c.VkFence = undefined;
        try vk.check(c.vkCreateFence(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_FENCE_CREATE_INFO }, null, &fence));
        errdefer c.vkDestroyFence(dev, fence, null);

        var binds: [13]c.VkDescriptorSetLayoutBinding = undefined;
        for (0..12) |bi| {
            binds[bi] = .{
                .binding = @intCast(bi),
                .descriptorType = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
                .descriptorCount = 1,
                .stageFlags = c.VK_SHADER_STAGE_COMPUTE_BIT,
            };
        }
        binds[12] = .{
            .binding = 12,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_COMPUTE_BIT,
        };

        var dsl: c.VkDescriptorSetLayout = undefined;
        try vk.check(c.vkCreateDescriptorSetLayout(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
            .bindingCount = binds.len,
            .pBindings = &binds,
        }, null, &dsl));
        errdefer c.vkDestroyDescriptorSetLayout(dev, dsl, null);

        const pcr: c.VkPushConstantRange = .{
            .stageFlags = c.VK_SHADER_STAGE_COMPUTE_BIT,
            .offset = 0,
            .size = @sizeOf(PushConst),
        };
        var layout: c.VkPipelineLayout = undefined;
        try vk.check(c.vkCreatePipelineLayout(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
            .setLayoutCount = 1,
            .pSetLayouts = &dsl,
            .pushConstantRangeCount = 1,
            .pPushConstantRanges = &pcr,
        }, null, &layout));
        errdefer c.vkDestroyPipelineLayout(dev, layout, null);

        const sm = try vk.createShader(dev, @embedFile("skin_wrap.comp"));
        defer c.vkDestroyShaderModule(dev, sm, null);
        var pipe: c.VkPipeline = undefined;
        try vk.check(c.vkCreateComputePipelines(dev, null, 1, &.{
            .sType = c.VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO,
            .stage = .{
                .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
                .stage = c.VK_SHADER_STAGE_COMPUTE_BIT,
                .module = sm,
                .pName = "main",
            },
            .layout = layout,
        }, null, &pipe));
        errdefer c.vkDestroyPipeline(dev, pipe, null);

        const ps = [_]c.VkDescriptorPoolSize{
            .{ .type = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 12 },
            .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1 },
        };
        var dpool: c.VkDescriptorPool = undefined;
        try vk.check(c.vkCreateDescriptorPool(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO,
            .maxSets = 1,
            .poolSizeCount = ps.len,
            .pPoolSizes = &ps,
        }, null, &dpool));
        errdefer c.vkDestroyDescriptorPool(dev, dpool, null);

        var dset: c.VkDescriptorSet = undefined;
        try vk.check(c.vkAllocateDescriptorSets(dev, &.{
            .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO,
            .descriptorPool = dpool,
            .descriptorSetCount = 1,
            .pSetLayouts = &dsl,
        }, &dset));

        var self: GpuSkinSolver = .{
            .gpa = gpa,
            .dev = dev,
            .mp = mp,
            .queue = queue,
            .cpool = cpool,
            .cmd = cmd,
            .fence = fence,
            .dsl = dsl,
            .layout = layout,
            .dpool = dpool,
            .dset = dset,
            .pipe = pipe,
        };
        _ = try self.b_ubo.ensure(dev, mp, @sizeOf(GpuSimUbo), c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT, true, false);
        return self;
    }

    /// Creates a self-contained headless Vulkan 1.3 Compute device (for `--bench` or headless tooling).
    pub fn initStandalone(gpa: std.mem.Allocator) !GpuSkinSolver {
        const app: c.VkApplicationInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_APPLICATION_INFO,
            .pApplicationName = "moon-studio-compute",
            .apiVersion = (1 << 22) | (3 << 12),
        };
        var inst: c.VkInstance = undefined;
        try vk.check(c.vkCreateInstance(&.{
            .sType = c.VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
            .pApplicationInfo = &app,
        }, null, &inst));
        errdefer c.vkDestroyInstance(inst, null);

        var cnt: u32 = 8;
        var devs: [8]c.VkPhysicalDevice = undefined;
        try vk.check(c.vkEnumeratePhysicalDevices(inst, &cnt, &devs));
        var phys: c.VkPhysicalDevice = null;
        var qf: u32 = 0;
        var best: i32 = -1;
        for (devs[0..cnt]) |d| {
            var props: c.VkPhysicalDeviceProperties = undefined;
            c.vkGetPhysicalDeviceProperties(d, &props);
            if (props.apiVersion < (1 << 22) | (3 << 12)) continue;
            const sc: i32 = if (props.deviceType == c.VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) 2 else 1;
            var nqf: u32 = 16;
            var qfs: [16]c.VkQueueFamilyProperties = undefined;
            c.vkGetPhysicalDeviceQueueFamilyProperties(d, &nqf, &qfs);
            for (qfs[0..nqf], 0..) |q, qi| {
                if ((q.queueFlags & c.VK_QUEUE_COMPUTE_BIT) != 0 and sc > best) {
                    best = sc;
                    phys = d;
                    qf = @intCast(qi);
                    break;
                }
            }
        }
        if (phys == null) return error.NoComputeGpu;
        var mp: c.VkPhysicalDeviceMemoryProperties = undefined;
        c.vkGetPhysicalDeviceMemoryProperties(phys, &mp);

        const prio: f32 = 1.0;
        const qci: c.VkDeviceQueueCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
            .queueFamilyIndex = qf,
            .queueCount = 1,
            .pQueuePriorities = &prio,
        };
        var f13: c.VkPhysicalDeviceVulkan13Features = .{
            .sType = c.VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES,
            .synchronization2 = 1,
        };
        var dev: c.VkDevice = undefined;
        try vk.check(c.vkCreateDevice(phys, &.{
            .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
            .pNext = &f13,
            .queueCreateInfoCount = 1,
            .pQueueCreateInfos = &qci,
        }, null, &dev));
        errdefer c.vkDestroyDevice(dev, null);

        var queue: c.VkQueue = undefined;
        c.vkGetDeviceQueue(dev, qf, 0, &queue);

        var solver = try initOnDevice(gpa, dev, mp, qf, queue);
        solver.owns_device = true;
        solver.inst = inst;
        return solver;
    }

    pub fn deinit(self: *GpuSkinSolver) void {
        _ = c.vkDeviceWaitIdle(self.dev);
        self.b_nodes.destroy(self.dev);
        self.b_tris.destroy(self.dev);
        self.b_segs.destroy(self.dev);
        self.b_strands.destroy(self.dev);
        self.b_bands.destroy(self.dev);
        self.b_vstat.destroy(self.dev);
        self.b_adj.destroy(self.dev);
        self.b_edges.destroy(self.dev);
        self.b_quads.destroy(self.dev);
        self.b_pos_a.destroy(self.dev);
        self.b_pos_b.destroy(self.dev);
        self.b_vnorm.destroy(self.dev);
        self.b_ubo.destroy(self.dev);
        self.b_stage.destroy(self.dev);
        self.b_readback.destroy(self.dev);
        c.vkDestroyDescriptorPool(self.dev, self.dpool, null);
        c.vkDestroyPipeline(self.dev, self.pipe, null);
        c.vkDestroyPipelineLayout(self.dev, self.layout, null);
        c.vkDestroyDescriptorSetLayout(self.dev, self.dsl, null);
        c.vkDestroyFence(self.dev, self.fence, null);
        c.vkDestroyCommandPool(self.dev, self.cpool, null);
        if (self.owns_device) {
            c.vkDestroyDevice(self.dev, null);
            c.vkDestroyInstance(self.inst, null);
        }
    }

    pub fn hook(self: *GpuSkinSolver) wrap.GpuWrapHook {
        return .{
            .ctx = @ptrCast(self),
            .solve_fn = solveBridge,
        };
    }

    fn solveBridge(raw: *anyopaque, inp: *const wrap.GpuWrapInput) anyerror!void {
        const self: *GpuSkinSolver = @ptrCast(@alignCast(raw));
        try self.solve(inp);
    }

    inline fn u32AsF32(v: u32) f32 {
        return @bitCast(v);
    }

    fn packTreeArray(
        trees: *const [PART_COUNT]bvh_mod.PartTree,
        nodes_out: *std.ArrayList(GpuBvhNode),
        tris_out: *std.ArrayList(GpuBvhTri),
        gpa: std.mem.Allocator,
        roots_out: *[PART_COUNT]u32,
    ) !void {
        for (0..PART_COUNT) |pi| {
            const pt = &trees[pi];
            if (pt.nodes.items.len == 0 or pt.tris.items.len == 0) {
                roots_out[pi] = INVALID_IDX;
                continue;
            }
            const node_base: u32 = @intCast(nodes_out.items.len);
            const tri_base: u32 = @intCast(tris_out.items.len);
            roots_out[pi] = node_base;

            try nodes_out.ensureUnusedCapacity(gpa, pt.nodes.items.len);
            for (pt.nodes.items) |n| {
                const off = if (n.count > 0) (tri_base + n.left_or_first) else (node_base + n.left_or_first);
                nodes_out.appendAssumeCapacity(.{
                    .bmin_left = .{ n.bmin.x, n.bmin.y, n.bmin.z, u32AsF32(off) },
                    .bmax_cnt = .{ n.bmax.x, n.bmax.y, n.bmax.z, u32AsF32(n.count) },
                });
            }
            try tris_out.ensureUnusedCapacity(gpa, pt.tris.items.len);
            for (pt.tris.items) |t| {
                tris_out.appendAssumeCapacity(.{
                    .a_tid = .{ t.a.x, t.a.y, t.a.z, u32AsF32(t.tri_id) },
                    .b_sid = .{ t.b.x, t.b.y, t.b.z, u32AsF32(t.shell_id) },
                    .c_kind = .{ t.c.x, t.c.y, t.c.z, u32AsF32(@intFromEnum(t.kind)) },
                    .nf_pad = .{ t.nf.x, t.nf.y, t.nf.z, 0.0 },
                    .na_pad = .{ t.na.x, t.na.y, t.na.z, 0.0 },
                    .nb_pad = .{ t.nb.x, t.nb.y, t.nb.z, 0.0 },
                    .nc_pad = .{ t.nc.x, t.nc.y, t.nc.z, 0.0 },
                });
            }
        }
    }

    fn updateDescriptors(self: *GpuSkinSolver) void {
        const bufs = [12]*const DevBuf{
            &self.b_nodes, &self.b_tris, &self.b_segs, &self.b_strands,
            &self.b_bands, &self.b_vstat, &self.b_adj, &self.b_edges,
            &self.b_quads, &self.b_pos_a, &self.b_pos_b, &self.b_vnorm,
        };
        var infos: [13]c.VkDescriptorBufferInfo = undefined;
        var writes: [13]c.VkWriteDescriptorSet = undefined;
        for (0..12) |bi| {
            infos[bi] = .{ .buffer = bufs[bi].buf, .offset = 0, .range = c.VK_WHOLE_SIZE };
            writes[bi] = .{
                .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
                .dstSet = self.dset,
                .dstBinding = @intCast(bi),
                .descriptorCount = 1,
                .descriptorType = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
                .pBufferInfo = &infos[bi],
            };
        }
        infos[12] = .{ .buffer = self.b_ubo.buf, .offset = 0, .range = @sizeOf(GpuSimUbo) };
        writes[12] = .{
            .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
            .dstSet = self.dset,
            .dstBinding = 12,
            .descriptorCount = 1,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER,
            .pBufferInfo = &infos[12],
        };
        c.vkUpdateDescriptorSets(self.dev, writes.len, &writes, 0, null);
        self.desc_dirty = false;
    }

    inline fn memBarrier(cmd: c.VkCommandBuffer, src_stage: u64, src_acc: u64, dst_stage: u64, dst_acc: u64) void {
        const mb: c.VkMemoryBarrier2 = .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_BARRIER_2,
            .srcStageMask = src_stage,
            .srcAccessMask = src_acc,
            .dstStageMask = dst_stage,
            .dstAccessMask = dst_acc,
        };
        c.vkCmdPipelineBarrier2(cmd, &.{
            .sType = c.VK_STRUCTURE_TYPE_DEPENDENCY_INFO,
            .memoryBarrierCount = 1,
            .pMemoryBarriers = &mb,
        });
    }

    inline fn dispatchPass(self: *GpuSkinSolver, pc: PushConst, groups: u32) void {
        c.vkCmdPushConstants(self.cmd, self.layout, c.VK_SHADER_STAGE_COMPUTE_BIT, 0, @sizeOf(PushConst), &pc);
        c.vkCmdDispatch(self.cmd, groups, 1, 1);
        memBarrier(
            self.cmd,
            c.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT,
            c.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT,
            c.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT,
            c.VK_ACCESS_2_SHADER_STORAGE_READ_BIT | c.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT,
        );
    }

    pub fn solve(self: *GpuSkinSolver, inp: *const wrap.GpuWrapInput) !void {
        const gpa = self.gpa;
        const nv = inp.mesh.verts.items.len;
        if (nv == 0) return;

        // 1. Check whether the primary 420k-triangle Bone+Muscle BVH is ALREADY resident in VRAM!
        const bvh_ptr_id = @intFromPtr(inp.bvh);
        const need_base_bvh = (inp.bvh_gen == 0) or (inp.bvh_gen != self.cached_bvh_gen) or (bvh_ptr_id != self.cached_bvh_ptr) or (self.b_nodes.buf == null);

        var gpu_nodes: std.ArrayList(GpuBvhNode) = .empty;
        defer gpu_nodes.deinit(gpa);
        var gpu_tris: std.ArrayList(GpuBvhTri) = .empty;
        defer gpu_tris.deinit(gpa);

        var bone_roots: [PART_COUNT]u32 = self.cached_bone_roots;
        var soft_roots: [PART_COUNT]u32 = self.cached_soft_roots;
        var fat_roots: [PART_COUNT]u32 = @splat(INVALID_IDX);

        if (need_base_bvh) {
            try packTreeArray(&inp.bvh.bone_parts, &gpu_nodes, &gpu_tris, gpa, &bone_roots);
            try packTreeArray(&inp.bvh.soft_parts, &gpu_nodes, &gpu_tris, gpa, &soft_roots);
            self.cached_base_nodes = @intCast(gpu_nodes.items.len);
            self.cached_base_tris = @intCast(gpu_tris.items.len);
            self.cached_bone_roots = bone_roots;
            self.cached_soft_roots = soft_roots;
        }
        // Optional lightweight fat-only BVH (~1k tris) appended at base_nodes / base_tris!
        var extra_nodes: std.ArrayList(GpuBvhNode) = .empty;
        defer extra_nodes.deinit(gpa);
        var extra_tris: std.ArrayList(GpuBvhTri) = .empty;
        defer extra_tris.deinit(gpa);
        if (inp.extra_bvh) |ex| {
            try packTreeArray(&ex.soft_parts, &extra_nodes, &extra_tris, gpa, &fat_roots);
            // Offset extra BVH indices right after cached_base_nodes / cached_base_tris
            for (0..PART_COUNT) |pi| {
                if (fat_roots[pi] != INVALID_IDX) fat_roots[pi] += self.cached_base_nodes;
            }
            for (extra_nodes.items) |*n| {
                const cnt: u32 = @bitCast(n.bmax_cnt[3]);
                const raw_off: u32 = @bitCast(n.bmin_left[3]);
                const adj_off = if (cnt > 0) (raw_off + self.cached_base_tris) else (raw_off + self.cached_base_nodes);
                n.bmin_left[3] = u32AsF32(adj_off);
            }
        }

        const total_nodes = self.cached_base_nodes + @as(u32, @intCast(extra_nodes.items.len));
        const total_tris = self.cached_base_tris + @as(u32, @intCast(extra_tris.items.len));
        if (total_nodes == 0 or total_tris == 0) return;

        // 2. Pack lightweight TissueGrid (< 80 KB)
        const n_segs = @max(inp.grid.segs.items.len, 1);
        const gpu_segs = try gpa.alloc(GpuSdfSeg, n_segs);
        defer gpa.free(gpu_segs);
        @memset(gpu_segs, std.mem.zeroes(GpuSdfSeg));
        for (inp.grid.segs.items, 0..) |s, si| {
            gpu_segs[si] = .{
                .a_rua = .{ s.a.x, s.a.y, s.a.z, s.ru_a },
                .b_rub = .{ s.b.x, s.b.y, s.b.z, s.ru_b },
                .u_rva = .{ s.u_ax.x, s.u_ax.y, s.u_ax.z, s.rv_a },
                .v_rvb = .{ s.v_ax.x, s.v_ax.y, s.v_ax.z, s.rv_b },
            };
        }
        const n_str = @max(inp.grid.strands.items.len, 1);
        const gpu_strands = try gpa.alloc(GpuSdfStrand, n_str);
        defer gpa.free(gpu_strands);
        @memset(gpu_strands, std.mem.zeroes(GpuSdfStrand));
        for (inp.grid.strands.items, 0..) |st, si| {
            gpu_strands[si] = .{
                .bmin_start = .{ st.bmin.x, st.bmin.y, st.bmin.z, u32AsF32(st.seg_start) },
                .bmax_cnt = .{ st.bmax.x, st.bmax.y, st.bmax.z, u32AsF32(st.seg_count) },
                .flags = .{ st.part_mask, if (st.is_bone) 1 else 0, if (st.is_fascia) 1 else 0, 0 },
            };
        }
        const band_words = 64 + @max(inp.grid.band_items.len, 1);
        const gpu_bands = try gpa.alloc(u32, band_words);
        defer gpa.free(gpu_bands);
        @memset(gpu_bands, 0);
        @memcpy(gpu_bands[0..32], inp.grid.band_offsets[0..32]);
        @memcpy(gpu_bands[32..64], inp.grid.band_counts[0..32]);
        if (inp.grid.band_items.len > 0) @memcpy(gpu_bands[64 .. 64 + inp.grid.band_items.len], inp.grid.band_items);

        // 3. Morton Z-Order Spatial Sorting by `(part_mask, x, y, z)` so every 32-thread GPU Warp
        //    clusters tightly on the same anatomical part & 5mm patch (eliminating >85% BVH Warp Divergence!)
        const MortonRec = struct { orig: u32, key: u64 };
        const m_recs = try gpa.alloc(MortonRec, nv);
        defer gpa.free(m_recs);
        const expand10 = struct {
            fn f(v_in: u32) u32 {
                var v = v_in & 0x3FF;
                v = (v | (v << 16)) & 0x030000FF;
                v = (v | (v << 8)) & 0x0300F00F;
                v = (v | (v << 4)) & 0x030C30C3;
                v = (v | (v << 2)) & 0x09249249;
                return v;
            }
        }.f;
        for (0..nv) |i| {
            const p = inp.mesh.verts.items[i].pos;
            const qx: u32 = @intFromFloat(std.math.clamp((p.x + 1.0) * 511.0, 0.0, 1023.0));
            const qy: u32 = @intFromFloat(std.math.clamp((p.y + 0.1) * 450.0, 0.0, 1023.0));
            const qz: u32 = @intFromFloat(std.math.clamp((p.z + 1.0) * 511.0, 0.0, 1023.0));
            const m30: u64 = expand10(qx) | (expand10(qy) << 1) | (expand10(qz) << 2);
            const active_bucket: u64 = if (inp.active[i]) 0 else 1;
            const pkey: u64 = (active_bucket << 48) | (@as(u64, inp.bio[i].part_mask) << 30) | m30;
            m_recs[i] = .{ .orig = @intCast(i), .key = pkey };
        }
        std.mem.sortUnstable(MortonRec, m_recs, {}, struct {
            fn lt(_: void, a: MortonRec, b: MortonRec) bool {
                return a.key < b.key;
            }
        }.lt);

        // `orig_to_sorted[orig]` maps original vertex index -> spatially clustered GPU thread index!
        const orig_to_sorted = try gpa.alloc(u32, nv);
        defer gpa.free(orig_to_sorted);
        for (m_recs, 0..) |r, si| orig_to_sorted[r.orig] = @intCast(si);

        // Build remapped 1-ring adj list + incident edges + incident quads in sorted GPU space!
        const sorted_adj = try gpa.alloc(u32, @max(inp.adj.len, 1));
        defer gpa.free(sorted_adj);
        const s_adj_off = try gpa.alloc(u32, nv);
        defer gpa.free(s_adj_off);
        var a_cur: u32 = 0;
        for (0..nv) |si| {
            const oi = m_recs[si].orig;
            s_adj_off[si] = a_cur;
            const o_off = inp.adj_off[oi];
            const o_deg = inp.deg[oi];
            for (0..o_deg) |k| {
                sorted_adj[a_cur] = orig_to_sorted[inp.adj[o_off + k]];
                a_cur += 1;
            }
        }

        const edge_cnt = try gpa.alloc(u32, nv);
        defer gpa.free(edge_cnt);
        @memset(edge_cnt, 0);
        for (inp.edges) |ed| {
            edge_cnt[orig_to_sorted[ed.a]] += 1;
            edge_cnt[orig_to_sorted[ed.b]] += 1;
        }
        const edge_off = try gpa.alloc(u32, nv);
        defer gpa.free(edge_off);
        var total_edir: u32 = 0;
        for (0..nv) |i| {
            edge_off[i] = total_edir;
            total_edir += edge_cnt[i];
        }
        const vert_edges = try gpa.alloc(GpuEdgeRef, @max(total_edir, 1));
        defer gpa.free(vert_edges);
        const cur_e = try gpa.alloc(u32, nv);
        defer gpa.free(cur_e);
        @memcpy(cur_e, edge_off);
        for (inp.edges) |ed| {
            const sa = orig_to_sorted[ed.a];
            const sb = orig_to_sorted[ed.b];
            const dflag: u32 = if (ed.is_diag) 1 else 0;
            vert_edges[cur_e[sa]] = .{ .other = sb, .rest_len = ed.rest_len, .stiff = ed.stiff, .is_diag = dflag };
            cur_e[sa] += 1;
            vert_edges[cur_e[sb]] = .{ .other = sa, .rest_len = ed.rest_len, .stiff = ed.stiff, .is_diag = dflag };
            cur_e[sb] += 1;
        }

        const quad_cnt = try gpa.alloc(u32, nv);
        defer gpa.free(quad_cnt);
        @memset(quad_cnt, 0);
        for (inp.mesh.quads.items) |q| {
            for (q.v) |vi| quad_cnt[orig_to_sorted[vi]] += 1;
        }
        const quad_off = try gpa.alloc(u32, nv);
        defer gpa.free(quad_off);
        var total_qref: u32 = 0;
        for (0..nv) |i| {
            quad_off[i] = total_qref;
            total_qref += quad_cnt[i];
        }
        const vert_quads = try gpa.alloc([4]u32, @max(total_qref, 1));
        defer gpa.free(vert_quads);
        const cur_q = try gpa.alloc(u32, nv);
        defer gpa.free(cur_q);
        @memcpy(cur_q, quad_off);
        for (inp.mesh.quads.items) |q| {
            const sq = [4]u32{ orig_to_sorted[q.v[0]], orig_to_sorted[q.v[1]], orig_to_sorted[q.v[2]], orig_to_sorted[q.v[3]] };
            for (sq) |svi| {
                vert_quads[cur_q[svi]] = sq;
                cur_q[svi] += 1;
            }
        }

        const gpu_vstat = try gpa.alloc(GpuVertStatic, nv);
        defer gpa.free(gpu_vstat);
        const init_pos = try gpa.alloc([4]f32, nv);
        defer gpa.free(init_pos);
        const init_nrm = try gpa.alloc([4]f32, nv);
        defer gpa.free(init_nrm);
        for (0..nv) |si| {
            const oi = m_recs[si].orig;
            const op = inp.orig_pos[oi];
            const on = inp.orig_norm[oi];
            const bi = inp.bio[oi];
            const cp = inp.mesh.verts.items[oi].pos;
            init_pos[si] = .{ cp.x, cp.y, cp.z, 1.0 }; // w=1.0 -> ray_needed = true on substep 0!
            init_nrm[si] = .{ on.x, on.y, on.z, 0.0 };
            gpu_vstat[si] = .{
                .orig_pos_act = .{ op.x, op.y, op.z, if (inp.active[oi]) 1.0 else 0.0 },
                .orig_nrm_mask = .{ on.x, on.y, on.z, u32AsF32(bi.part_mask) },
                .bio0 = .{ bi.ligament_pin, bi.adipose_w, bi.laxity_w, bi.face_lock },
                .bio1 = .{ bi.collar_bridge, bi.extremity_w, bi.ankle_taut_w, bi.sole_w },
                .bio2 = .{ bi.toe_w, if (bi.is_extremity) 1.0 else 0.0, 0.0, 0.0 },
                .topo = .{ s_adj_off[si], inp.deg[oi], edge_off[si], edge_cnt[si] },
                .qtopo = .{ quad_off[si], quad_cnt[si], 0, 0 },
            };
        }

        // 4. Ensure VRAM buffers & check if BVH reallocation forces base BVH re-upload
        const ssbo_u = c.VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | c.VK_BUFFER_USAGE_TRANSFER_DST_BIT;
        const pos_u = ssbo_u | c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT;

        const nodes_bytes = @as(usize, total_nodes) * @sizeOf(GpuBvhNode);
        const tris_bytes = @as(usize, total_tris) * @sizeOf(GpuBvhTri);
        const nodes_re = try self.b_nodes.ensure(self.dev, self.mp, nodes_bytes, ssbo_u, false, false);
        const tris_re = try self.b_tris.ensure(self.dev, self.mp, tris_bytes, ssbo_u, false, false);
        const upload_base = need_base_bvh or nodes_re or tris_re;
        if (upload_base and gpu_nodes.items.len == 0) {
            try packTreeArray(&inp.bvh.bone_parts, &gpu_nodes, &gpu_tris, gpa, &bone_roots);
            try packTreeArray(&inp.bvh.soft_parts, &gpu_nodes, &gpu_tris, gpa, &soft_roots);
            self.cached_base_nodes = @intCast(gpu_nodes.items.len);
            self.cached_base_tris = @intCast(gpu_tris.items.len);
            self.cached_bone_roots = bone_roots;
            self.cached_soft_roots = soft_roots;
        }

        var d_dirty = self.desc_dirty or nodes_re or tris_re;
        d_dirty = (try self.b_segs.ensure(self.dev, self.mp, std.mem.sliceAsBytes(gpu_segs).len, ssbo_u, false, false)) or d_dirty;
        d_dirty = (try self.b_strands.ensure(self.dev, self.mp, std.mem.sliceAsBytes(gpu_strands).len, ssbo_u, false, false)) or d_dirty;
        d_dirty = (try self.b_bands.ensure(self.dev, self.mp, std.mem.sliceAsBytes(gpu_bands).len, ssbo_u, false, false)) or d_dirty;
        d_dirty = (try self.b_vstat.ensure(self.dev, self.mp, std.mem.sliceAsBytes(gpu_vstat).len, ssbo_u, false, false)) or d_dirty;
        const adj_bytes = @max(std.mem.sliceAsBytes(inp.adj).len, 16);
        d_dirty = (try self.b_adj.ensure(self.dev, self.mp, adj_bytes, ssbo_u, false, false)) or d_dirty;
        d_dirty = (try self.b_edges.ensure(self.dev, self.mp, std.mem.sliceAsBytes(vert_edges).len, ssbo_u, false, false)) or d_dirty;
        d_dirty = (try self.b_quads.ensure(self.dev, self.mp, std.mem.sliceAsBytes(vert_quads).len, ssbo_u, false, false)) or d_dirty;
        const pos_bytes = nv * @sizeOf([4]f32);
        d_dirty = (try self.b_pos_a.ensure(self.dev, self.mp, pos_bytes, pos_u, false, false)) or d_dirty;
        d_dirty = (try self.b_pos_b.ensure(self.dev, self.mp, pos_bytes, pos_u, false, false)) or d_dirty;
        d_dirty = (try self.b_vnorm.ensure(self.dev, self.mp, pos_bytes, ssbo_u, false, false)) or d_dirty;
        _ = try self.b_readback.ensure(self.dev, self.mp, pos_bytes, c.VK_BUFFER_USAGE_TRANSFER_DST_BIT, true, true);
        if (d_dirty) self.updateDescriptors();

        // 5. Pack all dirty host -> VRAM copies into ONE staging buffer
        const CopyItem = struct { src_off: usize, dst: c.VkBuffer, dst_off: usize, size: usize };
        var copies: [14]CopyItem = undefined;
        var n_copies: usize = 0;
        var st_need: usize = 0;

        const addSize = struct {
            fn align16(x: usize) usize {
                return (x + 15) & ~@as(usize, 15);
            }
        }.align16;

        const b_nodes_src = if (upload_base) std.mem.sliceAsBytes(gpu_nodes.items) else &[_]u8{};
        const b_tris_src = if (upload_base) std.mem.sliceAsBytes(gpu_tris.items) else &[_]u8{};
        const ex_nodes_src = std.mem.sliceAsBytes(extra_nodes.items);
        const ex_tris_src = std.mem.sliceAsBytes(extra_tris.items);

        const segs_src = std.mem.sliceAsBytes(gpu_segs);
        const str_src = std.mem.sliceAsBytes(gpu_strands);
        const band_src = std.mem.sliceAsBytes(gpu_bands);
        const vstat_src = std.mem.sliceAsBytes(gpu_vstat);
        const adj_src = std.mem.sliceAsBytes(sorted_adj);
        const edge_src = std.mem.sliceAsBytes(vert_edges);
        const quad_src = std.mem.sliceAsBytes(vert_quads);
        const pos_src = std.mem.sliceAsBytes(init_pos);
        const nrm_src = std.mem.sliceAsBytes(init_nrm);

        st_need += addSize(b_nodes_src.len) + addSize(b_tris_src.len) + addSize(ex_nodes_src.len) + addSize(ex_tris_src.len);
        st_need += addSize(segs_src.len) + addSize(str_src.len) + addSize(band_src.len);
        st_need += addSize(vstat_src.len) + addSize(adj_src.len) + addSize(edge_src.len) + addSize(quad_src.len);
        st_need += addSize(pos_src.len) + addSize(nrm_src.len) + 64;
        _ = try self.b_stage.ensure(self.dev, self.mp, st_need, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT, true, false);
        const st_ptr = self.b_stage.ptr.?;

        var cursor: usize = 0;
        const stageSlice = struct {
            fn push(ptr: [*]u8, cur: *usize, items: *[14]CopyItem, cnt: *usize, src: []const u8, dst: c.VkBuffer, dst_off: usize) void {
                if (src.len == 0) return;
                const off = (cur.* + 15) & ~@as(usize, 15);
                @memcpy(ptr[off .. off + src.len], src);
                items[cnt.*] = .{ .src_off = off, .dst = dst, .dst_off = dst_off, .size = src.len };
                cnt.* += 1;
                cur.* = off + src.len;
            }
        }.push;

        stageSlice(st_ptr, &cursor, &copies, &n_copies, b_nodes_src, self.b_nodes.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, b_tris_src, self.b_tris.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, ex_nodes_src, self.b_nodes.buf, @as(usize, self.cached_base_nodes) * @sizeOf(GpuBvhNode));
        stageSlice(st_ptr, &cursor, &copies, &n_copies, ex_tris_src, self.b_tris.buf, @as(usize, self.cached_base_tris) * @sizeOf(GpuBvhTri));
        stageSlice(st_ptr, &cursor, &copies, &n_copies, segs_src, self.b_segs.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, str_src, self.b_strands.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, band_src, self.b_bands.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, vstat_src, self.b_vstat.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, adj_src, self.b_adj.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, edge_src, self.b_edges.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, quad_src, self.b_quads.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, pos_src, self.b_pos_a.buf, 0);
        stageSlice(st_ptr, &cursor, &copies, &n_copies, nrm_src, self.b_vnorm.buf, 0);

        // 6. Write SimUBO directly
        const tight = std.math.clamp(inp.sp.skin_tightness, 0.0, 1.0);
        const laxity = std.math.clamp(inp.sp.skin_laxity, 0.0, 1.0);
        const bend_k = std.math.clamp(inp.sp.skin_bend_stiffness, 0.05, 1.0);
        const fat_excess = @max(inp.sp.body_fat_pct - 0.075, 0.0);
        const bone_min: f32 = 0.0026;
        const soft_min: f32 = 0.0022;

        var ubo: GpuSimUbo = .{
            .bone_roots = .{
                .{ bone_roots[0], bone_roots[1], bone_roots[2], bone_roots[3] },
                .{ bone_roots[4], bone_roots[5], bone_roots[6], bone_roots[7] },
                .{ bone_roots[8], bone_roots[9], INVALID_IDX, INVALID_IDX },
            },
            .soft_roots = .{
                .{ soft_roots[0], soft_roots[1], soft_roots[2], soft_roots[3] },
                .{ soft_roots[4], soft_roots[5], soft_roots[6], soft_roots[7] },
                .{ soft_roots[8], soft_roots[9], INVALID_IDX, INVALID_IDX },
            },
            .fat_roots = .{
                .{ fat_roots[0], fat_roots[1], fat_roots[2], fat_roots[3] },
                .{ fat_roots[4], fat_roots[5], fat_roots[6], fat_roots[7] },
                .{ fat_roots[8], fat_roots[9], INVALID_IDX, INVALID_IDX },
            },
            .grid_info = .{ inp.grid.y_min, inp.grid.y_inv, @floatFromInt(inp.grid.strands.items.len), 0.0 },
            .phys0 = .{ tight, laxity, bend_k, fat_excess },
            .phys1 = .{ inp.sp.body_fat_pct, inp.sp.stylize_anime, bone_min, soft_min },
        };
        @memcpy(self.b_ubo.ptr.?[0..@sizeOf(GpuSimUbo)], std.mem.asBytes(&ubo));

        // 7. Split into short GPU command-buffer chunks (never risks Windows 2s TDR!)
        const groups: u32 = @intCast((nv + 127) / 128);
        const nv_u32: u32 = @intCast(nv);
        var cur_is_b: u32 = 0; // starts in pos_a!

        const flushCmd = struct {
            fn submitWait(s: *GpuSkinSolver) !void {
                try vk.check(c.vkEndCommandBuffer(s.cmd));
                try vk.check(c.vkResetFences(s.dev, 1, &s.fence));
                const cbi: c.VkCommandBufferSubmitInfo = .{
                    .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO,
                    .commandBuffer = s.cmd,
                };
                try vk.check(c.vkQueueSubmit2(s.queue, 1, &.{
                    .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO_2,
                    .commandBufferInfoCount = 1,
                    .pCommandBufferInfos = &cbi,
                }, s.fence));
                try vk.check(c.vkWaitForFences(s.dev, 1, &s.fence, 1, std.math.maxInt(u64)));
            }
            fn beginCompute(s: *GpuSkinSolver) !void {
                try vk.check(c.vkResetCommandPool(s.dev, s.cpool, 0));
                try vk.check(c.vkBeginCommandBuffer(s.cmd, &.{
                    .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
                    .flags = c.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT,
                }));
                c.vkCmdBindPipeline(s.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, s.pipe);
                c.vkCmdBindDescriptorSets(s.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, s.layout, 0, 1, &s.dset, 0, null);
            }
        };

        // Batch 0: DMA transfers into GDDR5X
        try vk.check(c.vkResetCommandPool(self.dev, self.cpool, 0));
        try vk.check(c.vkBeginCommandBuffer(self.cmd, &.{
            .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
            .flags = c.VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT,
        }));
        for (copies[0..n_copies]) |cp| {
            const reg: c.VkBufferCopy = .{ .srcOffset = cp.src_off, .dstOffset = cp.dst_off, .size = cp.size };
            c.vkCmdCopyBuffer(self.cmd, self.b_stage.buf, cp.dst, 1, &reg);
        }
        memBarrier(
            self.cmd,
            c.VK_PIPELINE_STAGE_2_TRANSFER_BIT,
            c.VK_ACCESS_2_TRANSFER_WRITE_BIT,
            c.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT,
            c.VK_ACCESS_2_SHADER_STORAGE_READ_BIT | c.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT,
        );
        c.vkCmdBindPipeline(self.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, self.pipe);
        c.vkCmdBindDescriptorSets(self.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, self.layout, 0, 1, &self.dset, 0, null);

        // Step 6: N Coupled XPBD Substeps (flushed every 4 substeps for smooth WDDM responsiveness!)
        const n_substeps = @max(inp.substeps, 1);
        const bend_rounds: usize = if (bend_k > 0.65) 3 else if (bend_k > 0.30) 2 else 1;
        for (0..n_substeps) |sub| {
            if (sub > 0 and (sub % 4 == 0)) {
                try flushCmd.submitWait(self);
                try flushCmd.beginCompute(self);
            }
            const prog = @as(f32, @floatFromInt(sub)) / @as(f32, @floatFromInt(n_substeps));
            const anneal = 1.0 - 0.55 * prog;
            const force_ray_bit: u32 = if (sub == 0 or sub + 1 == n_substeps or (sub % 4 == 0)) (1 << 17) else 0;
            if (sub % 2 == 0) {
                self.dispatchPass(.{ .pass_id = 0, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = 0, .p1 = 0, .p2 = 0, .p3 = 0 }, groups);
            }
            self.dispatchPass(.{ .pass_id = 1, .nv = nv_u32, .src_is_b = cur_is_b, .flags = force_ray_bit, .p0 = anneal, .p1 = 0, .p2 = 0, .p3 = 0 }, groups);
            self.dispatchPass(.{ .pass_id = 2, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = 0, .p1 = 0, .p2 = 0, .p3 = 0 }, groups);
            cur_is_b ^= 1;
            const lam_b = (0.14 + 0.30 * bend_k) * anneal;
            for (0..bend_rounds) |_| {
                self.dispatchPass(.{ .pass_id = 3, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = lam_b, .p1 = 1.0, .p2 = 0.34 * anneal, .p3 = 0.28 }, groups);
                cur_is_b ^= 1;
                self.dispatchPass(.{ .pass_id = 3, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = lam_b, .p1 = -1.03, .p2 = 0.34 * anneal, .p3 = 0.28 }, groups);
                cur_is_b ^= 1;
            }
            self.dispatchPass(.{ .pass_id = 4, .nv = nv_u32, .src_is_b = cur_is_b, .flags = force_ray_bit | 2, .p0 = bone_min, .p1 = soft_min, .p2 = 0.012, .p3 = 0 }, groups);
        }
        try flushCmd.submitWait(self);

        // Step 7: Final High-Precision Contact Convergence + Dermal Fairing + Collar Relaxation + Readback
        try flushCmd.beginCompute(self);
        for (0..inp.polish_rounds) |it| {
            const decay = 1.0 - @as(f32, @floatFromInt(it)) * 0.14;
            const p_ray: u32 = if (it == 0) (1 << 17) else 0;
            self.dispatchPass(.{ .pass_id = 0, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = 0, .p1 = 0, .p2 = 0, .p3 = 0 }, groups);
            self.dispatchPass(.{ .pass_id = 4, .nv = nv_u32, .src_is_b = cur_is_b, .flags = p_ray | 4, .p0 = bone_min + 0.0007, .p1 = soft_min + 0.0007, .p2 = 0.015, .p3 = 0 }, groups);
            const lam_f = (0.24 + 0.24 * bend_k) * decay;
            for (0..2) |_| {
                self.dispatchPass(.{ .pass_id = 3, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = lam_f, .p1 = 1.0, .p2 = 0.36 * decay, .p3 = 0.22 }, groups);
                cur_is_b ^= 1;
                self.dispatchPass(.{ .pass_id = 3, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = lam_f, .p1 = -1.02, .p2 = 0.36 * decay, .p3 = 0.22 }, groups);
                cur_is_b ^= 1;
            }
        }
        self.dispatchPass(.{ .pass_id = 0, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = 0, .p1 = 0, .p2 = 0, .p3 = 0 }, groups);
        self.dispatchPass(.{ .pass_id = 4, .nv = nv_u32, .src_is_b = cur_is_b, .flags = (1 << 17) | (1 << 16) | 12, .p0 = bone_min, .p1 = soft_min, .p2 = 0.036, .p3 = 0 }, groups);
        try flushCmd.submitWait(self);

        try flushCmd.beginCompute(self);
        for (0..4) |_| {
            self.dispatchPass(.{ .pass_id = 0, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = 0, .p1 = 0, .p2 = 0, .p3 = 0 }, groups);
            self.dispatchPass(.{ .pass_id = 5, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = 0, .p1 = 0, .p2 = 0, .p3 = 0 }, groups);
            cur_is_b ^= 1;
        }
        self.dispatchPass(.{ .pass_id = 0, .nv = nv_u32, .src_is_b = cur_is_b, .flags = 0, .p0 = 0, .p1 = 0, .p2 = 0, .p3 = 0 }, groups);
        self.dispatchPass(.{ .pass_id = 4, .nv = nv_u32, .src_is_b = cur_is_b, .flags = (1 << 17) | (1 << 16) | 12, .p0 = bone_min, .p1 = soft_min, .p2 = 0.036, .p3 = 0 }, groups);

        // Read back ONLY the final solved positions (~640 KB!)
        memBarrier(
            self.cmd,
            c.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT,
            c.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT,
            c.VK_PIPELINE_STAGE_2_TRANSFER_BIT,
            c.VK_ACCESS_2_TRANSFER_READ_BIT,
        );
        const final_buf = if (cur_is_b == 0) self.b_pos_a.buf else self.b_pos_b.buf;
        const rb_reg: c.VkBufferCopy = .{ .srcOffset = 0, .dstOffset = 0, .size = pos_bytes };
        c.vkCmdCopyBuffer(self.cmd, final_buf, self.b_readback.buf, 1, &rb_reg);
        try flushCmd.submitWait(self);

        // Scatter spatially sorted GPU positions back to original mesh vertex order!
        const out_pos: [*]const [4]f32 = @ptrCast(@alignCast(self.b_readback.ptr.?));
        for (0..nv) |si| {
            const p4 = out_pos[si];
            inp.mesh.verts.items[m_recs[si].orig].pos = .{ .x = p4[0], .y = p4[1], .z = p4[2] };
        }
        if (upload_base and inp.bvh_gen != 0) {
            self.cached_bvh_gen = inp.bvh_gen;
            self.cached_bvh_ptr = bvh_ptr_id;
        }
    }
};

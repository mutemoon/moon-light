const std = @import("std");
const c = @import("c");
const ui_kit = @import("ui_kit");
const spec = @import("../core/spec.zig");
const jobs = @import("../core/jobs.zig");
const bvh_mod = @import("../anatomy/bvh.zig");
const wrap = @import("../skin/wrap.zig");
const stage3d = @import("stage3d.zig");

const vk = ui_kit.vk;
const PART_COUNT = spec.anat_part_count;
const INVALID_IDX: u32 = 0xFFFF_FFFF;

const GpuBvhNode = extern struct { bmin_left: [4]f32, bmax_cnt: [4]f32 };
const GpuBvhTri = extern struct { a_tid: [4]f32, b_sid: [4]f32, c_kind: [4]f32, nf_pad: [4]f32, na_pad: [4]f32, nb_pad: [4]f32, nc_pad: [4]f32 };
const GpuSdfSeg = extern struct { a_rua: [4]f32, b_rub: [4]f32, u_rva: [4]f32, v_rvb: [4]f32 };
const GpuSdfStrand = extern struct { bmin_start: [4]f32, bmax_cnt: [4]f32, flags: [4]u32 };
const GpuVertStatic = extern struct { orig_pos_act: [4]f32, orig_nrm_mask: [4]f32, bio0: [4]f32, bio1: [4]f32, bio2: [4]f32, topo: [4]u32, qtopo: [4]u32 };
const GpuEdgeRef = extern struct { other: u32, rest_len: f32, stiff: f32, is_diag: u32 };
const GpuSimUbo = extern struct { bone_roots: [3][4]u32, soft_roots: [3][4]u32, fat_roots: [3][4]u32, grid_info: [4]f32, phys0: [4]f32, phys1: [4]f32 };
const PushConst = extern struct { pass_id: u32, nv: u32, src_is_b: u32, flags: u32, p0: f32, p1: f32, p2: f32, p3: f32 };
const MortonRec = struct { orig: u32, key: u64 };
const BufId = enum(usize) { nodes = 0, tris = 1, segs = 2, strands = 3, bands = 4, vstat = 5, adj = 6, edges = 7, quads = 8, pos_a = 9, pos_b = 10, vnorm = 11, ubo = 12, stage = 13, readback = 14 };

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
    fn ensure(self: *DevBuf, dev: c.VkDevice, mp: c.VkPhysicalDeviceMemoryProperties, min_bytes: usize, usage: u32, host_vis: bool, host_cached: bool) !bool {
        const need = @max(min_bytes, 256);
        if (self.cap >= need and self.buf != null) return false;
        self.destroy(dev);
        const alloc_sz = @max(need, (need * 5) / 4);
        var buf: c.VkBuffer = undefined;
        try vk.check(c.vkCreateBuffer(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = alloc_sz, .usage = usage }, null, &buf));
        errdefer c.vkDestroyBuffer(dev, buf, null);
        var req: c.VkMemoryRequirements = undefined;
        c.vkGetBufferMemoryRequirements(dev, buf, &req);
        const hc = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
        const mem_idx: u32 = if (!host_vis) vk.memType(mp, req.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) catch try vk.memType(mp, req.memoryTypeBits, hc) else if (host_cached) vk.memType(mp, req.memoryTypeBits, hc | c.VK_MEMORY_PROPERTY_HOST_CACHED_BIT) catch try vk.memType(mp, req.memoryTypeBits, hc) else try vk.memType(mp, req.memoryTypeBits, hc);
        var mem: c.VkDeviceMemory = undefined;
        try vk.check(c.vkAllocateMemory(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = req.size, .memoryTypeIndex = mem_idx }, null, &mem));
        errdefer c.vkFreeMemory(dev, mem, null);
        try vk.check(c.vkBindBufferMemory(dev, buf, mem, 0));
        var ptr: ?[*]u8 = null;
        if (host_vis) {
            var p: ?*anyopaque = null;
            try vk.check(c.vkMapMemory(dev, mem, 0, alloc_sz, 0, &p));
            ptr = @ptrCast(p.?);
        }
        self.* = .{ .buf = buf, .mem = mem, .cap = alloc_sz, .ptr = ptr };
        return true;
    }
};

fn buildPrefix(counts: []const u32, offsets: []u32) u32 {
    var total: u32 = 0;
    for (counts, 0..) |cnt, i| {
        offsets[i] = total;
        total += cnt;
    }
    return total;
}

inline fn u32AsF32(v: u32) f32 {
    return @bitCast(v);
}

fn expand10(v_in: u32) u32 {
    var v = v_in & 0x3FF;
    v = (v | (v << 16)) & 0x030000FF;
    v = (v | (v << 8)) & 0x0300F00F;
    v = (v | (v << 4)) & 0x030C30C3;
    return (v | (v << 2)) & 0x09249249;
}

fn rootsTo4x3(r: [PART_COUNT]u32) [3][4]u32 {
    return .{ .{ r[0], r[1], r[2], r[3] }, .{ r[4], r[5], r[6], r[7] }, .{ r[8], r[9], INVALID_IDX, INVALID_IDX } };
}

fn packTreeArray(trees: *const [PART_COUNT]bvh_mod.PartTree, nodes_out: *std.ArrayList(GpuBvhNode), tris_out: *std.ArrayList(GpuBvhTri), gpa: std.mem.Allocator, roots_out: *[PART_COUNT]u32) !void {
    for (0..PART_COUNT) |pi| {
        const pt = &trees[pi];
        if (pt.nodes.items.len == 0 or pt.tris.items.len == 0) {
            roots_out[pi] = INVALID_IDX;
            continue;
        }
        const nb: u32 = @intCast(nodes_out.items.len);
        const tb: u32 = @intCast(tris_out.items.len);
        roots_out[pi] = nb;
        try nodes_out.ensureUnusedCapacity(gpa, pt.nodes.items.len);
        for (pt.nodes.items) |n| nodes_out.appendAssumeCapacity(.{ .bmin_left = .{ n.bmin.x, n.bmin.y, n.bmin.z, u32AsF32(if (n.count > 0) tb + n.left_or_first else nb + n.left_or_first) }, .bmax_cnt = .{ n.bmax.x, n.bmax.y, n.bmax.z, u32AsF32(n.count) } });
        try tris_out.ensureUnusedCapacity(gpa, pt.tris.items.len);
        for (pt.tris.items) |t| tris_out.appendAssumeCapacity(.{ .a_tid = .{ t.a.x, t.a.y, t.a.z, u32AsF32(t.tri_id) }, .b_sid = .{ t.b.x, t.b.y, t.b.z, u32AsF32(t.shell_id) }, .c_kind = .{ t.c.x, t.c.y, t.c.z, u32AsF32(@backingInt(t.kind)) }, .nf_pad = .{ t.nf.x, t.nf.y, t.nf.z, 0 }, .na_pad = .{ t.na.x, t.na.y, t.na.z, 0 }, .nb_pad = .{ t.nb.x, t.nb.y, t.nb.z, 0 }, .nc_pad = .{ t.nc.x, t.nc.y, t.nc.z, 0 } });
    }
}

const CpuUploadBufs = struct { segs: []GpuSdfSeg, strands: []GpuSdfStrand, bands: []u32, m_recs: []MortonRec, sorted_adj: []u32, vert_edges: []GpuEdgeRef, vert_quads: [][4]u32, vstat: []GpuVertStatic, init_pos: [][4]f32, init_nrm: [][4]f32 };

fn initCsr(gpa: std.mem.Allocator, counts: []const u32, cur: []u32) !struct { off: []u32, total: usize } {
    const off = try gpa.alloc(u32, counts.len);
    const tot = buildPrefix(counts, off);
    @memcpy(cur, off);
    return .{ .off = off, .total = @max(tot, 1) };
}

fn freeCpuBufs(bufs: *CpuUploadBufs, gpa: std.mem.Allocator) void {
    inline for (.{ "segs", "strands", "bands", "m_recs", "sorted_adj", "vert_edges", "vert_quads", "vstat", "init_pos", "init_nrm" }) |f| gpa.free(@field(bufs, f));
}

fn buildCpuBufs(gpa: std.mem.Allocator, inp: *const wrap.GpuWrapInput, nv: usize) !CpuUploadBufs {
    const segs = try jobs.allocFill(GpuSdfSeg, gpa, @max(inp.grid.segs.items.len, 1), std.mem.zeroes(GpuSdfSeg));
    for (inp.grid.segs.items, 0..) |s, si| segs[si] = .{ .a_rua = .{ s.a.x, s.a.y, s.a.z, s.ru_a }, .b_rub = .{ s.b.x, s.b.y, s.b.z, s.ru_b }, .u_rva = .{ s.u_ax.x, s.u_ax.y, s.u_ax.z, s.rv_a }, .v_rvb = .{ s.v_ax.x, s.v_ax.y, s.v_ax.z, s.rv_b } };

    const strands = try jobs.allocFill(GpuSdfStrand, gpa, @max(inp.grid.strands.items.len, 1), std.mem.zeroes(GpuSdfStrand));
    for (inp.grid.strands.items, 0..) |st, si| strands[si] = .{ .bmin_start = .{ st.bmin.x, st.bmin.y, st.bmin.z, u32AsF32(st.seg_start) }, .bmax_cnt = .{ st.bmax.x, st.bmax.y, st.bmax.z, u32AsF32(st.seg_count) }, .flags = .{ st.part_mask, @intFromBool(st.is_bone), @intFromBool(st.is_fascia), 0 } };

    const bands = try jobs.allocFill(u32, gpa, 64 + @max(inp.grid.band_items.len, 1), 0);
    @memcpy(bands[0..32], inp.grid.band_offsets[0..32]);
    @memcpy(bands[32..64], inp.grid.band_counts[0..32]);
    if (inp.grid.band_items.len > 0) @memcpy(bands[64 .. 64 + inp.grid.band_items.len], inp.grid.band_items);

    const m_recs = try gpa.alloc(MortonRec, nv);
    for (0..nv) |i| {
        const p = inp.mesh.verts.items[i].pos;
        const m30: u64 = expand10(@intFromFloat(std.math.clamp((p.x + 1.0) * 511.0, 0.0, 1023.0))) | (expand10(@intFromFloat(std.math.clamp((p.y + 0.1) * 450.0, 0.0, 1023.0))) << 1) | (expand10(@intFromFloat(std.math.clamp((p.z + 1.0) * 511.0, 0.0, 1023.0))) << 2);
        m_recs[i] = .{ .orig = @intCast(i), .key = (@as(u64, if (inp.active[i]) 0 else 1) << 48) | (@as(u64, inp.bio[i].part_mask) << 30) | m30 };
    }
    std.mem.sortUnstable(MortonRec, m_recs, {}, struct {
        fn lt(_: void, a: MortonRec, b: MortonRec) bool {
            return a.key < b.key;
        }
    }.lt);

    const orig_to_sorted = try gpa.alloc(u32, nv);
    defer gpa.free(orig_to_sorted);
    for (m_recs, 0..) |r, si| orig_to_sorted[r.orig] = @intCast(si);

    const sorted_adj = try gpa.alloc(u32, @max(inp.adj.len, 1));
    const s_adj_off = try gpa.alloc(u32, nv);
    defer gpa.free(s_adj_off);
    var a_cur: u32 = 0;
    for (0..nv) |si| {
        const oi = m_recs[si].orig;
        s_adj_off[si] = a_cur;
        for (0..inp.deg[oi]) |k| {
            sorted_adj[a_cur] = orig_to_sorted[inp.adj[inp.adj_off[oi] + k]];
            a_cur += 1;
        }
    }

    const cnt = try jobs.allocFill(u32, gpa, nv, 0);
    defer gpa.free(cnt);
    const edge_cnt = try jobs.allocFill(u32, gpa, nv, 0);
    defer gpa.free(edge_cnt);
    const cur = try gpa.alloc(u32, nv);
    defer gpa.free(cur);

    for (inp.edges) |ed| {
        edge_cnt[orig_to_sorted[ed.a]] += 1;
        edge_cnt[orig_to_sorted[ed.b]] += 1;
    }
    const e_csr = try initCsr(gpa, edge_cnt, cur);
    defer gpa.free(e_csr.off);
    const vert_edges = try gpa.alloc(GpuEdgeRef, e_csr.total);
    for (inp.edges) |ed| {
        const sa = orig_to_sorted[ed.a];
        const sb = orig_to_sorted[ed.b];
        const df: u32 = @intFromBool(ed.is_diag);
        vert_edges[cur[sa]] = .{ .other = sb, .rest_len = ed.rest_len, .stiff = ed.stiff, .is_diag = df };
        cur[sa] += 1;
        vert_edges[cur[sb]] = .{ .other = sa, .rest_len = ed.rest_len, .stiff = ed.stiff, .is_diag = df };
        cur[sb] += 1;
    }

    for (inp.mesh.quads.items) |q| for (q.v) |vi| {
        cnt[orig_to_sorted[vi]] += 1;
    };
    const q_csr = try initCsr(gpa, cnt, cur);
    defer gpa.free(q_csr.off);
    const vert_quads = try gpa.alloc([4]u32, q_csr.total);
    for (inp.mesh.quads.items) |q| {
        const sq = [4]u32{ orig_to_sorted[q.v[0]], orig_to_sorted[q.v[1]], orig_to_sorted[q.v[2]], orig_to_sorted[q.v[3]] };
        for (sq) |svi| {
            vert_quads[cur[svi]] = sq;
            cur[svi] += 1;
        }
    }

    const vstat = try gpa.alloc(GpuVertStatic, nv);
    const init_pos = try gpa.alloc([4]f32, nv);
    const init_nrm = try gpa.alloc([4]f32, nv);
    for (0..nv) |si| {
        const oi = m_recs[si].orig;
        const op = inp.orig_pos[oi];
        const on = inp.orig_norm[oi];
        const bi = inp.bio[oi];
        const cp = inp.mesh.verts.items[oi].pos;
        init_pos[si] = .{ cp.x, cp.y, cp.z, 1.0 };
        init_nrm[si] = .{ on.x, on.y, on.z, 0.0 };
        vstat[si] = .{ .orig_pos_act = .{ op.x, op.y, op.z, if (inp.active[oi]) 1.0 else 0.0 }, .orig_nrm_mask = .{ on.x, on.y, on.z, u32AsF32(bi.part_mask) }, .bio0 = .{ bi.ligament_pin, bi.adipose_w, bi.laxity_w, bi.face_lock }, .bio1 = .{ bi.collar_bridge, bi.extremity_w, bi.ankle_taut_w, bi.sole_w }, .bio2 = .{ bi.toe_w, if (bi.is_extremity) 1.0 else 0.0, 0.0, 0.0 }, .topo = .{ s_adj_off[si], inp.deg[oi], e_csr.off[si], edge_cnt[si] }, .qtopo = .{ q_csr.off[si], cnt[si], 0, 0 } };
    }
    return .{ .segs = segs, .strands = strands, .bands = bands, .m_recs = m_recs, .sorted_adj = sorted_adj, .vert_edges = vert_edges, .vert_quads = vert_quads, .vstat = vstat, .init_pos = init_pos, .init_nrm = init_nrm };
}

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
    bufs: [15]DevBuf = @splat(.{}),
    desc_dirty: bool = true,
    cached_bvh_gen: u64 = 0,
    cached_bvh_ptr: usize = 0,
    cached_base_nodes: u32 = 0,
    cached_base_tris: u32 = 0,
    cached_bone_roots: [PART_COUNT]u32 = @splat(INVALID_IDX),
    cached_soft_roots: [PART_COUNT]u32 = @splat(INVALID_IDX),

    inline fn bf(self: *GpuSkinSolver, id: BufId) *DevBuf {
        return &self.bufs[@backingInt(id)];
    }

    pub fn initOnDevice(gpa: std.mem.Allocator, dev: c.VkDevice, mp: c.VkPhysicalDeviceMemoryProperties, queue_family: u32, queue: c.VkQueue) !GpuSkinSolver {
        const cf = try stage3d.createCmdFence(dev, queue_family, false);
        errdefer {
            c.vkDestroyFence(dev, cf.fence, null);
            c.vkDestroyCommandPool(dev, cf.cpool, null);
        }
        var binds: [13]c.VkDescriptorSetLayoutBinding = undefined;
        for (0..13) |bi| binds[bi] = .{ .binding = @intCast(bi), .descriptorType = if (bi < 12) c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER else c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_COMPUTE_BIT };
        const ps = [_]c.VkDescriptorPoolSize{ .{ .type = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 12 }, .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1 } };
        const ds = try stage3d.createDescSetup(dev, &binds, 1, &ps, @sizeOf(PushConst), c.VK_SHADER_STAGE_COMPUTE_BIT);
        const sm = try vk.createShader(dev, @embedFile("skin_wrap.comp"));
        defer c.vkDestroyShaderModule(dev, sm, null);
        var pipe: c.VkPipeline = undefined;
        try vk.check(c.vkCreateComputePipelines(dev, null, 1, &.{ .sType = c.VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO, .stage = .{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = c.VK_SHADER_STAGE_COMPUTE_BIT, .module = sm, .pName = "main" }, .layout = ds.layout }, null, &pipe));
        var dset: c.VkDescriptorSet = undefined;
        try vk.check(c.vkAllocateDescriptorSets(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = ds.dpool, .descriptorSetCount = 1, .pSetLayouts = &ds.dsl }, &dset));

        var self: GpuSkinSolver = .{ .gpa = gpa, .dev = dev, .mp = mp, .queue = queue, .cpool = cf.cpool, .cmd = cf.cmd, .fence = cf.fence, .dsl = ds.dsl, .layout = ds.layout, .dpool = ds.dpool, .dset = dset, .pipe = pipe };
        _ = try self.bf(.ubo).ensure(dev, mp, @sizeOf(GpuSimUbo), c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT, true, false);
        return self;
    }

    pub fn initStandalone(gpa: std.mem.Allocator) !GpuSkinSolver {
        const inst = try vk.createInstance("moon-studio-compute", &.{});
        errdefer c.vkDestroyInstance(inst, null);
        const gp = try stage3d.pickGpu(inst, c.VK_QUEUE_COMPUTE_BIT, null);
        const dq = try stage3d.createDevice(gp.phys, gp.qf, false, false);
        errdefer c.vkDestroyDevice(dq.dev, null);
        var solver = try initOnDevice(gpa, dq.dev, gp.mp, gp.qf, dq.queue);
        solver.owns_device = true;
        solver.inst = inst;
        return solver;
    }

    pub fn deinit(self: *GpuSkinSolver) void {
        _ = c.vkDeviceWaitIdle(self.dev);
        for (&self.bufs) |*b| b.destroy(self.dev);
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
        return .{ .ctx = @ptrCast(self), .solve_fn = solveBridge };
    }
    fn solveBridge(raw: *anyopaque, inp: *const wrap.GpuWrapInput) anyerror!void {
        try @as(*GpuSkinSolver, @ptrCast(@alignCast(raw))).solve(inp);
    }

    fn updateDescriptors(self: *GpuSkinSolver) void {
        var infos: [13]c.VkDescriptorBufferInfo = undefined;
        var writes: [13]c.VkWriteDescriptorSet = undefined;
        for (0..13) |bi| {
            infos[bi] = .{ .buffer = self.bufs[bi].buf, .offset = 0, .range = if (bi < 12) c.VK_WHOLE_SIZE else @sizeOf(GpuSimUbo) };
            writes[bi] = .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = self.dset, .dstBinding = @intCast(bi), .descriptorCount = 1, .descriptorType = if (bi < 12) c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER else c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .pBufferInfo = &infos[bi] };
        }
        c.vkUpdateDescriptorSets(self.dev, writes.len, &writes, 0, null);
        self.desc_dirty = false;
    }

    inline fn dispatchPass(self: *GpuSkinSolver, pass_id: u32, nv_u32: u32, src_is_b: u32, flags: u32, p0: f32, p1: f32, p2: f32, p3: f32, groups: u32) void {
        const pc: PushConst = .{ .pass_id = pass_id, .nv = nv_u32, .src_is_b = src_is_b, .flags = flags, .p0 = p0, .p1 = p1, .p2 = p2, .p3 = p3 };
        c.vkCmdPushConstants(self.cmd, self.layout, c.VK_SHADER_STAGE_COMPUTE_BIT, 0, @sizeOf(PushConst), &pc);
        c.vkCmdDispatch(self.cmd, groups, 1, 1);
        stage3d.memBarrier(self.cmd, c.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT, c.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT, c.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT, c.VK_ACCESS_2_SHADER_STORAGE_READ_BIT | c.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT);
    }

    fn beginCompute(self: *GpuSkinSolver) !void {
        try stage3d.beginCmd(self.dev, self.cpool, self.cmd, null);
        self.bindCompute();
    }
    fn bindCompute(self: *GpuSkinSolver) void {
        c.vkCmdBindPipeline(self.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, self.pipe);
        c.vkCmdBindDescriptorSets(self.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, self.layout, 0, 1, &self.dset, 0, null);
    }
    fn flushBatch(self: *GpuSkinSolver, reopen: bool) !void {
        try stage3d.submitCmd(self.dev, self.queue, self.cmd, self.fence, true);
        if (reopen) try self.beginCompute();
    }
    fn packBaseBvh(self: *GpuSkinSolver, bvh: *const bvh_mod.PartBarrierBvh, nodes: *std.ArrayList(GpuBvhNode), tris: *std.ArrayList(GpuBvhTri)) !void {
        try packTreeArray(&bvh.bone_parts, nodes, tris, self.gpa, &self.cached_bone_roots);
        try packTreeArray(&bvh.soft_parts, nodes, tris, self.gpa, &self.cached_soft_roots);
        self.cached_base_nodes = @intCast(nodes.items.len);
        self.cached_base_tris = @intCast(tris.items.len);
    }

    fn runPingPongBend(self: *GpuSkinSolver, nv_u32: u32, cur_is_b: *u32, rounds: usize, lam: f32, p1_b: f32, p2: f32, p3: f32, groups: u32) void {
        for (0..rounds) |_| {
            self.dispatchPass(3, nv_u32, cur_is_b.*, 0, lam, 1.0, p2, p3, groups);
            cur_is_b.* ^= 1;
            self.dispatchPass(3, nv_u32, cur_is_b.*, 0, lam, p1_b, p2, p3, groups);
            cur_is_b.* ^= 1;
        }
    }

    fn runSmoothClamp(self: *GpuSkinSolver, nv_u32: u32, cur_is_b: u32, flags: u32, bone_min: f32, soft_min: f32, p2: f32, groups: u32) void {
        self.dispatchPass(0, nv_u32, cur_is_b, 0, 0, 0, 0, 0, groups);
        self.dispatchPass(4, nv_u32, cur_is_b, flags, bone_min, soft_min, p2, 0, groups);
    }

    pub fn solve(self: *GpuSkinSolver, inp: *const wrap.GpuWrapInput) !void {
        const gpa = self.gpa;
        const nv = inp.mesh.verts.items.len;
        if (nv == 0) return;

        const bvh_ptr_id = @intFromPtr(inp.bvh);
        const need_base_bvh = (inp.bvh_gen == 0) or (inp.bvh_gen != self.cached_bvh_gen) or (bvh_ptr_id != self.cached_bvh_ptr) or (self.bf(.nodes).buf == null);
        var gpu_nodes: std.ArrayList(GpuBvhNode) = .empty;
        defer gpu_nodes.deinit(gpa);
        var gpu_tris: std.ArrayList(GpuBvhTri) = .empty;
        defer gpu_tris.deinit(gpa);
        var fat_roots: [PART_COUNT]u32 = @splat(INVALID_IDX);

        if (need_base_bvh) try self.packBaseBvh(inp.bvh, &gpu_nodes, &gpu_tris);
        var extra_nodes: std.ArrayList(GpuBvhNode) = .empty;
        defer extra_nodes.deinit(gpa);
        var extra_tris: std.ArrayList(GpuBvhTri) = .empty;
        defer extra_tris.deinit(gpa);
        if (inp.extra_bvh) |ex| {
            try packTreeArray(&ex.soft_parts, &extra_nodes, &extra_tris, gpa, &fat_roots);
            for (0..PART_COUNT) |pi| if (fat_roots[pi] != INVALID_IDX) {
                fat_roots[pi] += self.cached_base_nodes;
            };
            for (extra_nodes.items) |*n| {
                const cnt: u32 = @bitCast(n.bmax_cnt[3]);
                const raw_off: u32 = @bitCast(n.bmin_left[3]);
                n.bmin_left[3] = u32AsF32(raw_off + if (cnt > 0) self.cached_base_tris else self.cached_base_nodes);
            }
        }
        const total_nodes = self.cached_base_nodes + @as(u32, @intCast(extra_nodes.items.len));
        const total_tris = self.cached_base_tris + @as(u32, @intCast(extra_tris.items.len));
        if (total_nodes == 0 or total_tris == 0) return;

        var cpu = try buildCpuBufs(gpa, inp, nv);
        defer freeCpuBufs(&cpu, gpa);

        const ssbo_u = c.VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | c.VK_BUFFER_USAGE_TRANSFER_DST_BIT;
        const pos_u = ssbo_u | c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT;
        const pos_bytes = nv * @sizeOf([4]f32);
        const nodes_re = try self.bf(.nodes).ensure(self.dev, self.mp, @as(usize, total_nodes) * @sizeOf(GpuBvhNode), ssbo_u, false, false);
        const tris_re = try self.bf(.tris).ensure(self.dev, self.mp, @as(usize, total_tris) * @sizeOf(GpuBvhTri), ssbo_u, false, false);
        const upload_base = need_base_bvh or nodes_re or tris_re;
        if (upload_base and gpu_nodes.items.len == 0) try self.packBaseBvh(inp.bvh, &gpu_nodes, &gpu_tris);

        const xfers = [_]struct { id: BufId, src: []const u8, off: usize = 0, min_b: usize = 0, usage: u32 = 0 }{
            .{ .id = .segs, .src = std.mem.sliceAsBytes(cpu.segs), .usage = ssbo_u },
            .{ .id = .strands, .src = std.mem.sliceAsBytes(cpu.strands), .usage = ssbo_u },
            .{ .id = .bands, .src = std.mem.sliceAsBytes(cpu.bands), .usage = ssbo_u },
            .{ .id = .vstat, .src = std.mem.sliceAsBytes(cpu.vstat), .usage = ssbo_u },
            .{ .id = .adj, .src = std.mem.sliceAsBytes(cpu.sorted_adj), .min_b = @max(std.mem.sliceAsBytes(inp.adj).len, 16), .usage = ssbo_u },
            .{ .id = .edges, .src = std.mem.sliceAsBytes(cpu.vert_edges), .usage = ssbo_u },
            .{ .id = .quads, .src = std.mem.sliceAsBytes(cpu.vert_quads), .usage = ssbo_u },
            .{ .id = .pos_a, .src = std.mem.sliceAsBytes(cpu.init_pos), .min_b = pos_bytes, .usage = pos_u },
            .{ .id = .pos_b, .src = &.{}, .min_b = pos_bytes, .usage = pos_u },
            .{ .id = .vnorm, .src = std.mem.sliceAsBytes(cpu.init_nrm), .min_b = pos_bytes, .usage = ssbo_u },
            .{ .id = .nodes, .src = if (upload_base) std.mem.sliceAsBytes(gpu_nodes.items) else &.{} },
            .{ .id = .tris, .src = if (upload_base) std.mem.sliceAsBytes(gpu_tris.items) else &.{} },
            .{ .id = .nodes, .src = std.mem.sliceAsBytes(extra_nodes.items), .off = @as(usize, self.cached_base_nodes) * @sizeOf(GpuBvhNode) },
            .{ .id = .tris, .src = std.mem.sliceAsBytes(extra_tris.items), .off = @as(usize, self.cached_base_tris) * @sizeOf(GpuBvhTri) },
        };
        var d_dirty = self.desc_dirty or nodes_re or tris_re;
        var st_need: usize = 64;
        for (xfers) |x| {
            if (x.usage != 0) d_dirty = (try self.bf(x.id).ensure(self.dev, self.mp, @max(x.src.len, x.min_b), x.usage, false, false)) or d_dirty;
            st_need += (x.src.len + 15) & ~@as(usize, 15);
        }
        _ = try self.bf(.readback).ensure(self.dev, self.mp, pos_bytes, c.VK_BUFFER_USAGE_TRANSFER_DST_BIT, true, true);
        if (d_dirty) self.updateDescriptors();
        _ = try self.bf(.stage).ensure(self.dev, self.mp, st_need, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT, true, false);
        const st_ptr = self.bf(.stage).ptr.?;

        const bend_k = std.math.clamp(inp.sp.skin_bend_stiffness, 0.05, 1.0);
        const bone_min: f32 = 0.0026;
        const soft_min: f32 = 0.0022;
        const ubo: GpuSimUbo = .{ .bone_roots = rootsTo4x3(self.cached_bone_roots), .soft_roots = rootsTo4x3(self.cached_soft_roots), .fat_roots = rootsTo4x3(fat_roots), .grid_info = .{ inp.grid.y_min, inp.grid.y_inv, @floatFromInt(inp.grid.strands.items.len), 0.0 }, .phys0 = .{ std.math.clamp(inp.sp.skin_tightness, 0.0, 1.0), std.math.clamp(inp.sp.skin_laxity, 0.0, 1.0), bend_k, @max(inp.sp.body_fat_pct - 0.075, 0.0) }, .phys1 = .{ inp.sp.body_fat_pct, inp.sp.stylize_anime, bone_min, soft_min } };
        @memcpy(self.bf(.ubo).ptr.?[0..@sizeOf(GpuSimUbo)], std.mem.asBytes(&ubo));

        const groups: u32 = @intCast((nv + 127) / 128);
        const nv_u32: u32 = @intCast(nv);
        var cur_is_b: u32 = 0;

        try stage3d.beginCmd(self.dev, self.cpool, self.cmd, null);
        var cursor: usize = 0;
        for (xfers) |x| if (x.src.len > 0) {
            const s_off = (cursor + 15) & ~@as(usize, 15);
            @memcpy(st_ptr[s_off .. s_off + x.src.len], x.src);
            const reg: c.VkBufferCopy = .{ .srcOffset = s_off, .dstOffset = x.off, .size = x.src.len };
            c.vkCmdCopyBuffer(self.cmd, self.bf(.stage).buf, self.bf(x.id).buf, 1, &reg);
            cursor = s_off + x.src.len;
        };
        stage3d.memBarrier(self.cmd, c.VK_PIPELINE_STAGE_2_TRANSFER_BIT, c.VK_ACCESS_2_TRANSFER_WRITE_BIT, c.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT, c.VK_ACCESS_2_SHADER_STORAGE_READ_BIT | c.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT);
        self.bindCompute();

        const n_substeps = @max(inp.substeps, 1);
        const bend_rounds: usize = if (bend_k > 0.65) 3 else if (bend_k > 0.30) 2 else 1;
        for (0..n_substeps) |sub| {
            if (sub > 0 and (sub % 4 == 0)) try self.flushBatch(true);
            const anneal = 1.0 - 0.55 * (@as(f32, @floatFromInt(sub)) / @as(f32, @floatFromInt(n_substeps)));
            const force_ray: u32 = if (sub == 0 or sub + 1 == n_substeps or (sub % 4 == 0)) (1 << 17) else 0;
            if (sub % 2 == 0) self.dispatchPass(0, nv_u32, cur_is_b, 0, 0, 0, 0, 0, groups);
            self.dispatchPass(1, nv_u32, cur_is_b, force_ray, anneal, 0, 0, 0, groups);
            self.dispatchPass(2, nv_u32, cur_is_b, 0, 0, 0, 0, 0, groups);
            cur_is_b ^= 1;
            self.runPingPongBend(nv_u32, &cur_is_b, bend_rounds, (0.14 + 0.30 * bend_k) * anneal, -1.03, 0.34 * anneal, 0.28, groups);
            self.dispatchPass(4, nv_u32, cur_is_b, force_ray | 2, bone_min, soft_min, 0.012, 0, groups);
        }
        try self.flushBatch(true);

        for (0..inp.polish_rounds) |it| {
            const decay = 1.0 - @as(f32, @floatFromInt(it)) * 0.14;
            self.runSmoothClamp(nv_u32, cur_is_b, (if (it == 0) @as(u32, 1 << 17) else 0) | 4, bone_min + 0.0007, soft_min + 0.0007, 0.015, groups);
            self.runPingPongBend(nv_u32, &cur_is_b, 2, (0.24 + 0.24 * bend_k) * decay, -1.02, 0.36 * decay, 0.22, groups);
        }
        self.runSmoothClamp(nv_u32, cur_is_b, (1 << 17) | (1 << 16) | 12, bone_min, soft_min, 0.036, groups);
        try self.flushBatch(true);

        for (0..4) |_| {
            self.dispatchPass(0, nv_u32, cur_is_b, 0, 0, 0, 0, 0, groups);
            self.dispatchPass(5, nv_u32, cur_is_b, 0, 0, 0, 0, 0, groups);
            cur_is_b ^= 1;
        }
        self.runSmoothClamp(nv_u32, cur_is_b, (1 << 17) | (1 << 16) | 12, bone_min, soft_min, 0.036, groups);

        stage3d.memBarrier(self.cmd, c.VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT, c.VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT, c.VK_PIPELINE_STAGE_2_TRANSFER_BIT, c.VK_ACCESS_2_TRANSFER_READ_BIT);
        const final_buf = if (cur_is_b == 0) self.bf(.pos_a).buf else self.bf(.pos_b).buf;
        const rb_reg: c.VkBufferCopy = .{ .srcOffset = 0, .dstOffset = 0, .size = pos_bytes };
        c.vkCmdCopyBuffer(self.cmd, final_buf, self.bf(.readback).buf, 1, &rb_reg);
        try self.flushBatch(false);

        const out_pos: [*]const [4]f32 = @ptrCast(@alignCast(self.bf(.readback).ptr.?));
        for (0..nv) |si| {
            const p4 = out_pos[si];
            inp.mesh.verts.items[cpu.m_recs[si].orig].pos = .{ .x = p4[0], .y = p4[1], .z = p4[2] };
        }
        if (upload_base and inp.bvh_gen != 0) {
            self.cached_bvh_gen = inp.bvh_gen;
            self.cached_bvh_ptr = bvh_ptr_id;
        }
    }
};

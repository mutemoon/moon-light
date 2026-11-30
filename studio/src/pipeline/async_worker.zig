//! Non-Blocking Asynchronous Sculpt Worker (`pipeline/async_worker.zig`).
//! Decouples procedural sculpting (L0–L6) from the interactive 60fps UI & camera render loop:
//!   - Dedicated background thread with zero idle CPU usage (`std.Io` futex sleep)
//!   - Latest-Wins request coalescing: rapid 120Hz slider drags never queue a backlog
//!   - Progressive Two-Stage Sculpting: live drag runs LOD1 (~59ms skin / 0.6ms fat) -> mouse release auto-refines LOD2
//!   - Zero-copy 6-slot GPU handoff: main thread uploads ONLY dirty layer slices (`< 2.5ms`) right after its frame fence
//!   - Pure DAG-clean: zero Vulkan imports (optional GPU Compute solver injected via `GpuProvider` callbacks from `app/`)
const std = @import("std");
const spec = @import("../core/spec.zig");
const params_mod = @import("../core/params.zig");
const jobs = @import("../core/jobs.zig");
const pose_mod = @import("../anatomy/pose.zig");
const trace_mod = @import("../anatomy/trace.zig");
const ba = @import("../anatomy/anchors.zig");
const skin_wrap = @import("../skin/wrap.zig");
const compiler = @import("compiler.zig");
const character = @import("character.zig");

const FutexMutex = struct {
    state: std.atomic.Value(u32) = .init(0), // 0 = unlocked, 1 = locked

    fn lock(self: *FutexMutex, io: std.Io) void {
        var spins: usize = 0;
        while (self.state.cmpxchgWeak(0, 1, .acquire, .monotonic) != null) {
            if (spins < 64) {
                spins += 1;
                std.atomic.spinLoopHint();
            } else {
                io.futexWaitUncancelable(u32, &self.state.raw, 1);
            }
        }
    }

    fn unlock(self: *FutexMutex, io: std.Io) void {
        self.state.store(0, .release);
        io.futexWake(u32, &self.state.raw, 1);
    }
};

pub const GpuProvider = struct {
    acquire_fn: *const fn (gpa: std.mem.Allocator) ?*anyopaque,
    hook_fn: *const fn (handle: *anyopaque) skin_wrap.GpuWrapHook,
    release_fn: *const fn (gpa: std.mem.Allocator, handle: *anyopaque) void,
};

pub const SculptRequest = struct {
    gen: u64 = 0,
    params: params_mod.AnatomyParams = params_mod.AnatomyParams.fromPreset(.anime_teen),
    pose: pose_mod.PoseKind = .contrapposto,
    subdiv_levels: u32 = 2,
    solve_skin: bool = true,
    use_gpu: bool = false,
};

pub const WorkerSnapshot = struct {
    trace_stats: trace_mod.TraceStats = .{},
    timing: character.RebuildTiming = .{},
    attach_audit: ba.AttachmentAudit = .{},
    wrap_pen_mm: f32 = 0.0,
    non_manifold_edges: usize = 0,
    skin_stale: bool = false,
    is_preview_lod1: bool = false,
    gpu_ready: bool = false,
    pose: pose_mod.PoseResult = undefined,
    has_pose: bool = false,
};

pub const RayHit = struct {
    hit: bool = false,
    t: f32 = 1e9,
    region: spec.Region = .body_skin,
};

pub const AsyncSculptWorker = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    pipe: character.CharacterPipeline,
    gpu_provider: ?GpuProvider = null,
    gpu_handle: ?*anyopaque = null,
    gpu_init_tried: bool = false,

    thread: ?std.Thread = null,
    req_mtx: FutexMutex = .{},
    pipe_mtx: FutexMutex = .{},

    pending_req: SculptRequest = .{},
    completed_gen: u64 = 0,
    wake_seq: std.atomic.Value(u32) = .init(0),
    ready_flag: std.atomic.Value(u32) = .init(0), // 1 = ready for main thread GPU upload
    busy_flag: std.atomic.Value(u32) = .init(0), // 1 = worker currently rebuilding
    stop_flag: std.atomic.Value(u32) = .init(0),

    staged_snap: WorkerSnapshot = .{},
    cached_snap: WorkerSnapshot = .{},

    pub fn init(
        gpa: std.mem.Allocator,
        io: std.Io,
        init_params: params_mod.AnatomyParams,
        init_pose: pose_mod.PoseKind,
        gpu_provider: ?GpuProvider,
    ) !*AsyncSculptWorker {
        const self = try gpa.create(AsyncSculptWorker);
        errdefer gpa.destroy(self);

        var pipe = character.CharacterPipeline.init(gpa);
        pipe.pack_merged = false; // Zero-repack 6-slot GPU upload mode!
        pipe.full_audit = false;
        pipe.debug_profile = false;

        self.* = .{
            .gpa = gpa,
            .io = io,
            .pipe = pipe,
            .gpu_provider = gpu_provider,
        };
        errdefer self.pipe.deinit();

        // Fast initial cold build (~750ms on 24 threads) so frame 0 opens immediately with full LOD2 character!
        _ = try self.pipe.rebuildEx(io, init_params, init_pose, 2, true, true);
        self.pending_req = .{
            .gen = 1,
            .params = init_params,
            .pose = init_pose,
            .subdiv_levels = 2,
            .solve_skin = true,
            .use_gpu = false,
        };
        self.completed_gen = 1;
        self.staged_snap = self.captureSnapshot(false);
        self.cached_snap = self.staged_snap;

        self.thread = try std.Thread.spawn(.{}, workerMain, .{self});
        return self;
    }

    pub fn deinit(self: *AsyncSculptWorker) void {
        self.stop_flag.store(1, .release);
        self.ready_flag.store(0, .release);
        self.io.futexWake(u32, &self.ready_flag.raw, 1);
        _ = self.wake_seq.fetchAdd(1, .release);
        self.io.futexWake(u32, &self.wake_seq.raw, 1);
        if (self.thread) |th| th.join();
        if (self.gpu_handle) |gh| {
            if (self.gpu_provider) |gp| gp.release_fn(self.gpa, gh);
            self.gpu_handle = null;
        }
        self.pipe.deinit();
        self.gpa.destroy(self);
    }

    /// Initial upload helper before entering the 60fps loop (main thread owns `pipe` until first `submit`).
    pub fn initialUpload(self: *AsyncSculptWorker, comptime UploadCtx: type, ctx: *UploadCtx, comptime upload_fn: fn (*UploadCtx, [6]*const compiler.LayerCompiled, [6]u64) void, main_trace: *trace_mod.SculptTrace) !void {
        self.pipe_mtx.lock(self.io);
        defer self.pipe_mtx.unlock(self.io);
        upload_fn(ctx, self.pipe.layerSlices(), self.pipe.layer_gens);
        try main_trace.cloneFrom(&self.pipe.trace);
    }

    /// Non-blocking Latest-Wins submit (< 1 microsecond!). Never stalls the UI thread.
    pub fn submit(
        self: *AsyncSculptWorker,
        params: params_mod.AnatomyParams,
        pose: pose_mod.PoseKind,
        subdiv_levels: u32,
        solve_skin: bool,
        use_gpu: bool,
    ) void {
        self.req_mtx.lock(self.io);
        self.pending_req.gen +%= 1;
        if (self.pending_req.gen == 0) self.pending_req.gen = 1;
        self.pending_req.params = params;
        self.pending_req.pose = pose;
        self.pending_req.subdiv_levels = subdiv_levels;
        self.pending_req.solve_skin = solve_skin;
        self.pending_req.use_gpu = use_gpu;
        self.req_mtx.unlock(self.io);

        self.busy_flag.store(1, .release);
        _ = self.wake_seq.fetchAdd(1, .release);
        self.io.futexWake(u32, &self.wake_seq.raw, 1);
    }

    pub fn isBusy(self: *const AsyncSculptWorker) bool {
        return self.busy_flag.load(.acquire) != 0 or self.ready_flag.load(.acquire) != 0;
    }

    pub fn snapshot(self: *const AsyncSculptWorker) WorkerSnapshot {
        return self.cached_snap;
    }

    /// Non-blocking per-frame poll called right after Vulkan frame fence wait.
    /// When a background build finishes, copies ONLY dirty GPU layer slices (`< 2.5ms`) + tiny trace clone (`< 0.05ms`).
    pub fn tryConsumeReady(
        self: *AsyncSculptWorker,
        comptime UploadCtx: type,
        ctx: *UploadCtx,
        comptime upload_fn: fn (*UploadCtx, [6]*const compiler.LayerCompiled, [6]u64) void,
        main_trace: *trace_mod.SculptTrace,
    ) !bool {
        if (self.ready_flag.load(.acquire) == 0) return false;
        // Worker is guaranteed parked waiting on `ready_flag == 0` -> zero lock contention!
        upload_fn(ctx, self.pipe.layerSlices(), self.pipe.layer_gens);
        try main_trace.cloneFrom(&self.pipe.trace);
        self.cached_snap = self.staged_snap;

        self.ready_flag.store(0, .release);
        self.io.futexWake(u32, &self.ready_flag.raw, 1);
        return true;
    }

    /// Thread-safe raycast across the 5 compiled layers for explicit `Space`/`S` director picking.
    pub fn raycastLayers(
        self: *AsyncSculptWorker,
        show_bone: bool,
        show_muscle: bool,
        show_fat: bool,
        show_vessel: bool,
        show_skin: bool,
        orig: spec.Vec3,
        dir: spec.Vec3,
    ) RayHit {
        self.pipe_mtx.lock(self.io);
        defer self.pipe_mtx.unlock(self.io);

        var out: RayHit = .{};
        const layers = self.pipe.layerSlices();
        const flags = [5]bool{ show_bone, show_muscle, show_fat, show_vessel, show_skin };
        for (0..5) |li| {
            if (!flags[li]) continue;
            const verts = layers[li].verts;
            const idx = layers[li].indices;
            var i: usize = 0;
            while (i + 2 < idx.len) : (i += 3) {
                const v0 = verts[idx[i]];
                const v1 = verts[idx[i + 1]];
                const v2 = verts[idx[i + 2]];
                const p0 = spec.Vec3.init(v0.pos[0], v0.pos[1], v0.pos[2]);
                const p1 = spec.Vec3.init(v1.pos[0], v1.pos[1], v1.pos[2]);
                const p2 = spec.Vec3.init(v2.pos[0], v2.pos[1], v2.pos[2]);
                const e1 = p1.sub(p0);
                const e2 = p2.sub(p0);
                const h = dir.cross(e2);
                const a = e1.dot(h);
                if (@abs(a) < 1e-6) continue;
                const f = 1.0 / a;
                const s = orig.sub(p0);
                const u = f * s.dot(h);
                if (u < 0.0 or u > 1.0) continue;
                const q = s.cross(e1);
                const v = f * dir.dot(q);
                if (v < 0.0 or u + v > 1.0) continue;
                const t = f * e2.dot(q);
                if (t > 0.02 and t < out.t) {
                    out.hit = true;
                    out.t = t;
                    out.region = @enumFromInt(@as(u8, @intFromFloat(@round(v0.meta[0]))));
                }
            }
        }
        return out;
    }

    fn captureSnapshot(self: *const AsyncSculptWorker, is_preview: bool) WorkerSnapshot {
        const b = self.pipe.built;
        return .{
            .trace_stats = self.pipe.trace.stats,
            .timing = self.pipe.last_timing,
            .attach_audit = if (b) |ch| ch.attach_audit else self.pipe.muscle_audit,
            .wrap_pen_mm = if (b) |ch| ch.wrap.max_penetration_mm else self.pipe.wrap_stats_cache.max_penetration_mm,
            .non_manifold_edges = if (b) |ch| ch.manifold.non_manifold_edges else self.pipe.manifold.non_manifold_edges,
            .skin_stale = self.pipe.skin_stale,
            .is_preview_lod1 = is_preview,
            .gpu_ready = self.gpu_handle != null,
            .pose = if (b) |ch| ch.pose else self.pipe.pr_pre_ground,
            .has_pose = b != null,
        };
    }

    fn workerMain(self: *AsyncSculptWorker) void {
        var seen_seq = self.wake_seq.load(.acquire);
        while (self.stop_flag.load(.acquire) == 0) {
            // Wait until main thread consumes previous ready layers (at most 1 render frame!)
            while (self.ready_flag.load(.acquire) != 0) {
                if (self.stop_flag.load(.acquire) != 0) return;
                self.io.futexWaitUncancelable(u32, &self.ready_flag.raw, 1);
            }
            if (self.stop_flag.load(.acquire) != 0) return;

            // Atomically grab the LATEST request (automatically coalescing intermediate slider drags!)
            self.req_mtx.lock(self.io);
            const job = self.pending_req;
            const has_work = (job.gen != self.completed_gen);
            self.req_mtx.unlock(self.io);

            if (!has_work) {
                self.busy_flag.store(0, .release);
                const cur_seq = self.wake_seq.load(.acquire);
                if (cur_seq == seen_seq and self.stop_flag.load(.acquire) == 0) {
                    self.io.futexWaitUncancelable(u32, &self.wake_seq.raw, seen_seq);
                }
                seen_seq = self.wake_seq.load(.acquire);
                continue;
            }

            self.busy_flag.store(1, .release);

            // Lazily spin up isolated standalone Vulkan Compute solver ONLY if user toggles GPU Compute!
            if (job.use_gpu and !self.gpu_init_tried) {
                self.gpu_init_tried = true;
                if (self.gpu_provider) |gp| {
                    self.gpu_handle = gp.acquire_fn(self.gpa);
                }
            }
            self.pipe.gpu_hook = if (job.use_gpu and self.gpu_handle != null)
                self.gpu_provider.?.hook_fn(self.gpu_handle.?)
            else
                null;

            self.pipe_mtx.lock(self.io);
            _ = self.pipe.rebuildEx(self.io, job.params, job.pose, job.subdiv_levels, true, job.solve_skin) catch {};
            self.staged_snap = self.captureSnapshot(job.subdiv_levels <= 1 and job.solve_skin);
            self.pipe_mtx.unlock(self.io);

            self.completed_gen = job.gen;
            self.ready_flag.store(1, .release);

            // Check if no newer request arrived during this rebuild
            self.req_mtx.lock(self.io);
            const still_pending = (self.pending_req.gen != self.completed_gen);
            self.req_mtx.unlock(self.io);
            if (!still_pending) self.busy_flag.store(0, .release);
        }
    }

    pub fn threadCount() usize {
        return jobs.threadCount();
    }
};

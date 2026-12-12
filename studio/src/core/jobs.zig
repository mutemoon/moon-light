const std = @import("std");

const MAX_WORKERS: usize = 31;
const WorkFn = *const fn (ctx: *anyopaque, start: usize, end: usize) void;

pub const Pool = struct {
    io: std.Io,
    threads: [MAX_WORKERS]std.Thread = undefined,
    worker_count: usize = 0,
    initialized: bool = false,
    dispatch_busy: std.atomic.Value(u32) = .init(0),
    stop: std.atomic.Value(u32) = .init(0),
    epoch: std.atomic.Value(u32) = .init(0),
    finished: std.atomic.Value(u32) = .init(0),
    cur_fn: ?WorkFn = null,
    cur_ctx: ?*anyopaque = null,
    cur_total: usize = 0,
    cur_grain: usize = 1,
    cur_workers: u32 = 0,
    next_idx: std.atomic.Value(usize) = .init(0),

    fn workerMain(self: *Pool, worker_id: u32) void {
        var seen_epoch: u32 = 0;
        while (true) {
            var cur = self.epoch.load(.acquire);
            if (cur == seen_epoch) {
                var spins: usize = 0;
                while (cur == seen_epoch and spins < 128) : (spins += 1) {
                    std.atomic.spinLoopHint();
                    cur = self.epoch.load(.acquire);
                }
                while (cur == seen_epoch) {
                    if (self.stop.load(.acquire) != 0) return;
                    self.io.futexWaitUncancelable(u32, &self.epoch.raw, seen_epoch);
                    cur = self.epoch.load(.acquire);
                }
            }
            if (self.stop.load(.acquire) != 0) return;
            seen_epoch = cur;
            if (worker_id < self.cur_workers) {
                self.drainChunks();
                if (self.finished.fetchAdd(1, .acq_rel) + 1 == self.cur_workers) {
                    self.io.futexWake(u32, &self.finished.raw, 1);
                }
            }
        }
    }

    inline fn drainChunks(self: *Pool) void {
        const func = self.cur_fn.?;
        const ctx = self.cur_ctx.?;
        const total = self.cur_total;
        const grain = self.cur_grain;
        while (true) {
            const start = self.next_idx.fetchAdd(grain, .monotonic);
            if (start >= total) break;
            func(ctx, start, @min(start + grain, total));
        }
    }
};

var g_pool: Pool = .{ .io = undefined };

pub fn initGlobal(io: std.Io) void {
    if (g_pool.initialized) return;
    const cpus = std.Thread.getCpuCount() catch 4;
    const n_workers: usize = if (cpus > 1) @min(cpus - 1, MAX_WORKERS) else 0;
    g_pool.io = io;
    g_pool.stop.store(0, .release);
    g_pool.epoch.store(0, .release);
    g_pool.dispatch_busy.store(0, .release);
    var spawned: usize = 0;
    for (0..n_workers) |i| {
        g_pool.threads[spawned] = std.Thread.spawn(.{}, Pool.workerMain, .{ &g_pool, @as(u32, @intCast(i)) }) catch break;
        spawned += 1;
    }
    g_pool.worker_count = spawned;
    g_pool.initialized = true;
}

pub fn deinitGlobal() void {
    if (!g_pool.initialized) return;
    g_pool.stop.store(1, .release);
    _ = g_pool.epoch.fetchAdd(1, .release);
    g_pool.io.futexWake(u32, &g_pool.epoch.raw, @intCast(g_pool.worker_count));
    for (0..g_pool.worker_count) |i| g_pool.threads[i].join();
    g_pool.worker_count = 0;
    g_pool.initialized = false;
}

pub fn nowTime(io: std.Io) std.Io.Timestamp {
    return std.Io.Clock.awake.now(io);
}
pub fn elapsedMs(io: std.Io, t0: std.Io.Timestamp) f32 {
    return @as(f32, @floatFromInt(@max(t0.durationTo(nowTime(io)).nanoseconds, 0))) / 1_000_000.0;
}
pub fn allocFill(comptime T: type, gpa: std.mem.Allocator, n: usize, val: T) ![]T {
    const out = try gpa.alloc(T, n);
    @memset(out, val);
    return out;
}
pub fn threadCount() usize {
    return if (g_pool.initialized) g_pool.worker_count + 1 else 1;
}
pub fn argVal(a: []const u8, pfx: []const u8) ?[]const u8 {
    return if (std.mem.startsWith(u8, a, pfx)) a[pfx.len..] else null;
}

pub fn parallelFor(total: usize, grain_in: usize, comptime Ctx: type, ctx: *Ctx, comptime func: fn (*Ctx, usize, usize) void) void {
    if (total == 0) return;
    const grain = @max(grain_in, 1);
    if (!g_pool.initialized or g_pool.worker_count == 0 or total <= grain) {
        func(ctx, 0, total);
        return;
    }
    if (g_pool.dispatch_busy.cmpxchgStrong(0, 1, .acquire, .monotonic) != null) {
        func(ctx, 0, total);
        return;
    }
    defer g_pool.dispatch_busy.store(0, .release);

    const Trampoline = struct {
        fn call(raw: *anyopaque, s: usize, e: usize) void {
            func(@ptrCast(@alignCast(raw)), s, e);
        }
    };
    const chunks = (total + grain - 1) / grain;
    const needed_workers: u32 = @intCast(@min(g_pool.worker_count, chunks - 1));
    if (needed_workers == 0) {
        func(ctx, 0, total);
        return;
    }
    g_pool.cur_fn = Trampoline.call;
    g_pool.cur_ctx = @ptrCast(ctx);
    g_pool.cur_total = total;
    g_pool.cur_grain = grain;
    g_pool.cur_workers = needed_workers;
    g_pool.next_idx.store(0, .monotonic);
    g_pool.finished.store(0, .release);
    _ = g_pool.epoch.fetchAdd(1, .release);
    g_pool.io.futexWake(u32, &g_pool.epoch.raw, @intCast(g_pool.worker_count));
    g_pool.drainChunks();

    while (g_pool.finished.load(.acquire) < needed_workers) {
        var spins: usize = 0;
        while (spins < 64) : (spins += 1) {
            std.atomic.spinLoopHint();
            if (g_pool.finished.load(.acquire) >= needed_workers) return;
        }
        const done2 = g_pool.finished.load(.acquire);
        if (done2 >= needed_workers) break;
        g_pool.io.futexWaitUncancelable(u32, &g_pool.finished.raw, done2);
    }
}

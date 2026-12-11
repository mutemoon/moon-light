const std = @import("std");

pub const Meter = struct {
    done: std.atomic.Value(u32) = .init(0),
    total: std.atomic.Value(u32) = .init(0),
    stop: std.atomic.Value(bool) = .init(false),

    pub fn crew(_: *Meter, comptime work: anytype, args: anytype) !void {
        var threads: [8]std.Thread = undefined;
        const n = std.math.clamp(std.Thread.getCpuCount() catch 4, 1, threads.len);
        var started: usize = 0;
        defer for (threads[0..started]) |t| t.join();
        for (threads[0..n]) |*t| {
            t.* = std.Thread.spawn(.{}, work, args) catch |e| if (started > 0) return else return e;
            started += 1;
        }
    }
};

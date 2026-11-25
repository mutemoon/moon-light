//! Dedicated game server. Each worker thread owns one UDP port and a set of rooms, and shares nothing.
//! `moba-gamed --port 27600 --workers 1 --wait 2 --code CODE [--code CODE ...]`; rooms are dealt to workers in turn.
//! Prints one JSON line per worker every ten seconds.
const std = @import("std");
const serve = @import("net/serve.zig");
const game = @import("sim/game.zig");

const Config = struct {
    port: u16 = 27600,
    workers: u8 = 1,
    wait: u4 = 2,
    rematch: f32 = 25,
    seconds: f64 = 0, // stop after this long; 0 = run forever
    codes: std.ArrayList([]const u8) = .empty,
};

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var cfg: Config = .{};
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const eq = std.mem.eql;
    while (it.next()) |a| {
        const v = it.next() orelse return error.MissingArgument;
        if (eq(u8, a, "--port")) cfg.port = try std.fmt.parseInt(u16, v, 10) else if (eq(u8, a, "--workers")) cfg.workers = try std.fmt.parseInt(u8, v, 10) else if (eq(u8, a, "--wait")) cfg.wait = try std.fmt.parseInt(u4, v, 10) else if (eq(u8, a, "--rematch")) cfg.rematch = try std.fmt.parseFloat(f32, v) else if (eq(u8, a, "--seconds")) cfg.seconds = try std.fmt.parseFloat(f64, v) else if (eq(u8, a, "--rooms")) {
            // Load tests: LOAD-0, LOAD-1, ...
            for (0..try std.fmt.parseInt(u32, v, 10)) |i| try cfg.codes.append(arena, try std.fmt.allocPrint(arena, "LOAD-{d}", .{i}));
        } else if (eq(u8, a, "--code")) try cfg.codes.append(arena, v) else return error.UnknownArgument;
    }
    if (cfg.codes.items.len == 0 or cfg.workers == 0 or cfg.wait == 0 or cfg.wait > 10) {
        std.debug.print("usage: moba-gamed --code CODE [--port 27600] [--workers 1] [--wait 2] [--rematch 25] [--seconds 0]\n", .{});
        return error.Usage;
    }
    // Built once, before any thread reads it.
    game.map.ensure();
    const threads = try init.gpa.alloc(std.Thread, cfg.workers);
    defer init.gpa.free(threads);
    for (threads, 0..) |*t, i| {
        var mine: std.ArrayList([]const u8) = .empty;
        for (cfg.codes.items, 0..) |code, k| if (k % cfg.workers == i) try mine.append(arena, code);
        t.* = try std.Thread.spawn(.{}, run, .{ init.gpa, init.io, serve.Options{ .port = cfg.port + @as(u16, @intCast(i)), .codes = mine.items, .wait = cfg.wait, .rematch = cfg.rematch, .worker = i, .seconds = cfg.seconds } });
    }
    for (threads) |t| t.join();
}

fn run(gpa: std.mem.Allocator, io: std.Io, o: serve.Options) void {
    serve.work(gpa, io, o) catch |e| {
        // A dead worker means dead matches: leave loudly so the supervisor restarts us.
        std.debug.print("worker {d}: {s}\n", .{ o.worker, @errorName(e) });
        std.process.exit(1);
    };
}

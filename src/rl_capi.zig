const std = @import("std");
const env = @import("rl/env.zig");

const gpa = std.heap.c_allocator;

fn parse(cfg_json: [*:0]const u8) !std.json.Parsed(env.Config) {
    return std.json.parseFromSlice(env.Config, gpa, std.mem.span(cfg_json), .{ .ignore_unknown_fields = false });
}

export fn moon_describe(cfg_json: [*:0]const u8, out: [*]u8, cap: usize) i64 {
    var w: std.Io.Writer = .fixed(out[0 .. cap - 1]);
    const p = parse(cfg_json) catch |e| {
        w.print("bad config: {t}", .{e}) catch {};
        out[w.end] = 0;
        return -1;
    };
    defer p.deinit();
    env.describe(p.value, &w) catch return -1;
    out[w.end] = 0;
    return @intCast(w.end);
}

export fn moon_create(cfg_json: [*:0]const u8, obs: [*]f32, mask: [*]u8, actions: [*]i32, rewards: [*]f32, terminals: [*]u8, truncations: [*]u8, stats: [*]f32) ?*env.Batch {
    const p = parse(cfg_json) catch return null;
    defer p.deinit();
    return env.Batch.create(gpa, p.value, .{ .obs = obs, .mask = mask, .actions = actions, .rewards = rewards, .terminals = terminals, .truncations = truncations, .stats = stats }) catch null;
}

export fn moon_reset(b: *env.Batch, seed: u64) void {
    b.reset(seed);
}

export fn moon_step(b: *env.Batch) void {
    b.step();
}

export fn moon_step_async(b: *env.Batch) void {
    b.launch(.step);
}

export fn moon_step_wait(b: *env.Batch) void {
    b.wait();
}

export fn moon_destroy(b: *env.Batch) void {
    b.destroy();
}

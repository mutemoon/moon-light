//! C ABI of the RL environment (src/rl/env.zig) for python/moonrl. Buffers belong to the caller and must outlive the
//! handle; sizes come from `moon_describe` for the same config JSON.
const std = @import("std");
const env = @import("rl/env.zig");
const bridge = @import("rl/bridge.zig");

const gpa = std.heap.c_allocator;

fn parse(cfg_json: [*:0]const u8) !std.json.Parsed(env.Config) {
    return std.json.parseFromSlice(env.Config, gpa, std.mem.span(cfg_json), .{ .ignore_unknown_fields = false });
}

/// Writes the layout for this config as JSON into `out` (NUL-terminated). Returns its length, or -1 with the error
/// text in `out`.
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

/// Starts a step and returns; the buffers are the workers' until `moon_step_wait`.
export fn moon_step_async(b: *env.Batch) void {
    b.launch(.step);
}

export fn moon_step_wait(b: *env.Batch) void {
    b.wait();
}

export fn moon_destroy(b: *env.Batch) void {
    b.destroy();
}

export fn moon_state_size() usize {
    return @sizeOf(bridge.BridgeState);
}

export fn moon_export_state(b: *const env.Batch, env_idx: u32, out: [*]u8, cap: usize) i64 {
    if (env_idx >= b.envs.len or cap < @sizeOf(bridge.BridgeState)) return -1;
    var tmp: bridge.BridgeState = undefined;
    bridge.exportEnv(b, env_idx, &tmp);
    @memcpy(out[0..@sizeOf(bridge.BridgeState)], std.mem.asBytes(&tmp));
    return @intCast(@sizeOf(bridge.BridgeState));
}

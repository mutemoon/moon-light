//! `zig build sfx`: a bot match as its first hero hears it -> zig-out/sfx/match.wav, plus how often each cue played.
const std = @import("std");
const game = @import("sim/game.zig");
const cues = @import("audio/cues.zig");
const bake = @import("audio/bake.zig");
const Sound = @import("audio/sound.zig").Sound;

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    var it = init.minimal.args.iterate();
    _ = it.next();
    const blob = try std.Io.Dir.cwd().readFileAlloc(init.io, it.next() orelse return error.MissingSounds, gpa, .unlimited);
    defer gpa.free(blob);
    const seconds = if (it.next()) |s| try std.fmt.parseFloat(f32, s) else 90;
    const skip = if (it.next()) |s| try std.fmt.parseFloat(f32, s) else 300;
    const seed = if (it.next()) |s| try std.fmt.parseInt(u64, s, 10) else 1;

    const keep = try gpa.alignedAlloc(u8, .@"4", blob.len);
    defer gpa.free(keep);
    @memcpy(keep, blob);
    var s: Sound = .{};
    try s.load(keep);
    const g = try game.Game.create(gpa, .{ .seed = seed, .autoplay = true });
    defer g.destroy();
    while (g.time < skip and g.winner == null) {
        g.tick();
        g.events.clearRetainingCapacity();
    }
    var pcm: std.ArrayList(i16) = .empty;
    defer pcm.deinit(gpa);
    const step = cues.rate / 30;
    var clipped: usize = 0;
    var ns: u64 = 0;
    var tail: u32 = 90;
    while (pcm.items.len < @as(usize, @intFromFloat(seconds * cues.rate)) * 2 and tail > 0) {
        g.tick();
        s.match(g, .{ .at = g.w.get(g.player, .pos).?.p, .side = 0 }, game.dt);
        g.events.clearRetainingCapacity();
        if (g.winner != null) tail -= 1;
        const out = try pcm.addManyAsSlice(gpa, step * 2);
        const t0 = std.Io.Clock.awake.now(init.io);
        s.m.render(out);
        ns += @intCast(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds);
        for (out) |x| clipped += @intFromBool(@abs(@as(i32, x)) >= 32700);
    }
    try std.Io.Dir.cwd().createDirPath(init.io, "zig-out/sfx");
    try bake.wav(init.io, "zig-out/sfx/match.wav", pcm.items, 2);
    const secs = @as(f64, @floatFromInt(pcm.items.len)) / 2 / cues.rate;
    var sum: f64 = 0;
    for (pcm.items) |x| sum += @as(f64, @floatFromInt(x)) * @as(f64, @floatFromInt(x));
    const rms = @sqrt(sum / @as(f64, @floatFromInt(@max(1, pcm.items.len)))) / 32768;
    std.debug.print("\nmatch.wav {d:.0}s  rms {d:.1} dBFS  clipped {d}  mix {d:.2}% of one core\n", .{ secs, 20 * std.math.log10(@max(rms, 1e-6)), clipped, @as(f64, @floatFromInt(ns)) / secs / 1e7 });
    for (std.enums.values(cues.Cue), s.plays) |q, n| if (n > 0) std.debug.print("  {t} {d}", .{ q, n });
    std.debug.print("\n", .{});
}

//! Replay contact sheet: `zig build look -- replay:FILE|DIR`. The list, then the match at several moments, one side's
//! sight and both; prints scan time, snapshot sizes and the cost of a jump.
const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const replay_view = @import("replay_view.zig");
const view_state = @import("view_state.zig");
const Sheet = look.Sheet;
const warm = look.warm;

pub fn replaySheet(a: *App, topic: []const u8, path: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 960, .th = 540 };
    const clock = std.Io.Clock.awake;

    a.replays.modal_open = true;
    a.replays.refresh(a.io, null);
    try warm(a, 0.3);
    try s.add("list");
    a.replays.modal_open = false;

    const t0 = clock.now(a.io);
    try a.watch(path);
    const v = a.replay orelse return error.BadReplay;
    while (!v.done()) a.io.sleep(.fromMilliseconds(5), .awake) catch {};
    const scan_s = @as(f64, @floatFromInt(t0.durationTo(clock.now(a.io)).nanoseconds)) / 1e9;
    var bytes: usize = 0;
    for (v.snaps) |x| bytes += x.len;
    std.debug.print("replay {s}: {d} ticks ({d:.1} min), {d} orders, scanned in {d:.2} s, {d} snapshots {d:.1} MB ({d:.0} KB each), {d} marks\n", .{
        v.name,                               v.tape.end,                                         @as(f32, @floatFromInt(v.tape.end)) / 1800, v.tape.cmds.len, scan_s, v.snaps.len,
        @as(f64, @floatFromInt(bytes)) / 1e6, @as(f64, @floatFromInt(bytes / v.snaps.len)) / 1e3, v.mark_n.load(.acquire),
    });

    a.replays.drawer_open = true;
    try warm(a, 1.0);
    try s.add("start (drawer open)");
    a.replays.drawer_open = false;

    // Jumps: back and forth across the match, the slowest one counts.
    var worst: f64 = 0;
    for ([_]f32{ 0.9, 0.2, 0.55, 0.1, 0.8, 0.35 }) |k| {
        const t1 = clock.now(a.io);
        v.seek(a.g, @intFromFloat(k * @as(f32, @floatFromInt(v.tape.end))));
        worst = @max(worst, @as(f64, @floatFromInt(t1.durationTo(clock.now(a.io)).nanoseconds)) / 1e6);
    }
    std.debug.print("worst jump {d:.1} ms\n", .{worst});
    v.speed = 4;
    try warm(a, 1.5);
    try s.add("35% one side");
    view_state.reveal = true;
    try warm(a, 0.2);
    try s.add("35% both sides");

    v.seek(a.g, v.tape.end * 7 / 10);
    view_state.reveal = false;
    a.cam.locked = false;
    a.cam.zoom = 60;
    // Pointer over the timeline: the time under it shows.
    const r = replay_view.Viewer.rect(&a.ui, false);
    a.fake_mouse = .{ .x = r.x + 14 + (r.w - 28) * 0.62, .y = r.y + 60 };
    try warm(a, 1.0);
    try s.add("70% zoomed out, hover");
    a.fake_mouse = null;

    v.seek(a.g, v.tape.end -| 30);
    a.cam.locked = true;
    a.cam.zoom = 22;
    try warm(a, 2.0);
    try s.add("end");
    try s.finish(topic);
}

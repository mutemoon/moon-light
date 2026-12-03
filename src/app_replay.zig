//! The app's side of watching a replay (replay_view.zig): opening one, its keys and panel, the list in the front menu.
const std = @import("std");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const view_state = @import("view_state.zig");
const replay_view = @import("replay_view.zig");
const replay = @import("net/replay.zig");
const ui_mod = @import("ui.zig");
const Key = @import("platform.zig").Key;
const App = @import("app.zig").App;

/// Watch a replay file, or the newest one inside a folder. A bad file only leaves a notice.
pub fn watch(a: *App, path_in: []const u8) !void {
    const newest = replay_view.newestIn(a.io, path_in);
    defer if (newest) |p| std.heap.smp_allocator.free(p);
    const path = newest orelse path_in;
    const bytes = std.Io.Dir.cwd().readFileAlloc(a.io, path, a.gpa, .limited(256 << 20)) catch {
        a.notice = "打不开这份回放";
        return;
    };
    defer a.gpa.free(bytes);
    const v = replay_view.Viewer.open(bytes, path) catch |e| {
        a.notice = if (e == error.ProtocolMismatch) "这份回放来自不兼容的版本" else "读不懂这份回放";
        return;
    };
    stop(a);
    a.training = null;
    a.pause = .{};
    try a.newGame(v.options());
    if (v.tape.setup) |s| _ = replay.applySetup(a.g, s);
    a.g.sealed = true;
    a.hud.watching = true;
    a.replay = v;
    v.point(a.g);
    a.selecting = false;
    a.cam.locked = true;
    a.cam.at = a.g.w.get(a.g.player, .pos).?.p;
    a.ui.captured = true;
}

pub fn stop(a: *App) void {
    if (a.replay) |v| v.close();
    a.replay = null;
    view_state.reveal = false;
    a.hud.watching = false;
}

/// Space, arrows, V and the number keys, instead of orders.
pub fn keys(a: *App, v: *replay_view.Viewer, hit: *const [512]bool) void {
    const g = a.g;
    if (hit[Key.space]) v.toggle(g);
    if (hit[Key.left]) v.nudge(g, -10);
    if (hit[Key.right]) v.nudge(g, 10);
    if (hit[Key.up]) v.faster(true);
    if (hit[Key.down]) v.faster(false);
    if (hit[Key.v]) view_state.reveal = !view_state.reveal;
    for (0..2 * game.team_size) |i| if (hit[@intCast(if (i == 9) Key.key_0 else Key.key_1 + @as(c_int, @intCast(i)))]) {
        v.follow = @intCast(i);
        v.point(g);
        a.cam.locked = true;
    };
}

/// The transport bar over the match; a jump drops effects and HUD memory of the old moment.
pub fn panel(a: *App, v: *replay_view.Viewer) void {
    v.panel(&a.ui, a.g, a.plat.mouseDownLeft(), &view_state.reveal);
    if (!v.jumped) return;
    v.jumped = false;
    a.fx.reset();
    a.snd.reset();
    a.hud = .{ .shop_open = false, .scoreboard = false, .watching = true };
}

pub fn openList(a: *App) void {
    a.picking = .empty;
    replay_view.find(a.io, &a.picking.?);
}

/// The front menu's replay list, drawn over the line-up. Esc or a pick closes it.
pub fn list(a: *App, b: view.Builder, time: f32, escape: bool) !void {
    const found = &a.picking.?;
    view.showcase(b, time, null, 0);
    a.g.events.clearRetainingCapacity();
    const choice = replay_view.picker(&a.ui, found.items);
    if (choice == .open) try watch(a, found.items[choice.open].path);
    if (choice != .none or escape) {
        replay_view.freeFound(found);
        a.picking = null;
    }
}

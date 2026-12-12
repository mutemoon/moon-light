const std = @import("std");
const look = @import("look.zig");
const ai_weights = @import("rl/weights.zig");
const App = @import("app.zig").App;

pub fn duelSheet(a: *App, topic: []const u8) !void {
    if (a.ai_weights == null) {
        a.ai_weights = ai_weights.Store.start(a.gpa, a.io, .{ .override_path = "zig-out/ai/duel.moonai" }) catch null;
    }
    var s: look.Sheet = .{ .app = a, .cols = 2, .tw = 960, .th = 540 };
    try look.warm(a, 0.4);
    try s.add("home");

    a.client.page = .duel;
    try look.warm(a, 0.25);
    try s.add("duel_setup");

    try a.startLocalDuel(.riven);
    try look.warm(a, 0.15);
    try s.add("duel_countdown");

    if (a.duel) |d| {
        d.countdown = 0;
        d.go_flash = 0;
    }
    try look.warm(a, 1.4);
    try s.add("duel_live");

    if (a.duel) |d| {
        d.drawer_open = true;
        d.drawer_h = d.human_idx;
        d.drawer_a = d.ai_idx;
        d.drawer_mode = d.mode;
        d.drawer_greedy = d.greedy;
    }
    try look.warm(a, 0.1);
    try s.add("duel_drawer");

    if (a.duel) |d| {
        d.drawer_open = false;
        d.round_over = true;
        d.human_won_last = true;
        d.human_wins = 2;
        d.ai_wins = 1;
        d.history[0] = false;
        d.history[1] = true;
        d.history[2] = true;
        d.history_n = 3;
        d.human_dmg = 1480;
        d.ai_dmg = 1090;
        d.winner_hp_pct = 38;
        d.end_delay = 0.6;
    }
    if (a.ai_weights) |w| {
        w.latest_version.store(2, .release);
        w.state.store(.ready_hot, .release);
    }
    try look.warm(a, 0.1);
    try s.add("duel_end");
    try s.finish(topic);
}

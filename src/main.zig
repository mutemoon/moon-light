const std = @import("std");
const c = @import("c");
const game = @import("sim/game.zig");
const App = @import("app.zig").App;
const look = @import("look.zig");
const net_play = @import("net_play.zig");
const online = @import("online.zig");
const update = @import("update.zig");
const forge = @import("forge.zig");
const config = @import("config");

const Args = struct {
    validate: bool = false,
    autoplay: bool = false,
    train: bool = false,
    forge: bool = false, // dev: sculpt and keep the meshes, then exit
    hero: ?game.data.HeroKind = null,
    seed: ?u64 = null,
    skip: f32 = 0, // fast-forward seconds before the first frame
    script: ?[]const u8 = null,
    level: ?u8 = null, // dev: start at this level with abilities ranked up
    join: ?[]const u8 = null, // invite to join at once
    control: []const u8 = config.control, // control plane address, empty = no lobby
    ident: ?u64 = null, // dev: several clients on one machine
    look: ?[]const u8 = null, // dev: render a contact sheet and exit
    replay: ?[]const u8 = null, // watch a replay file, or the newest in a folder
    duel: ?u16 = null, // connect to local RL server port for 1v1
};

fn parseArgs(init: std.process.Init) !Args {
    var a: Args = .{};
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const eq = std.mem.eql;
    while (it.next()) |s| {
        if (eq(u8, s, "--validate")) {
            a.validate = true;
        } else if (eq(u8, s, "--autoplay")) {
            a.autoplay = true;
        } else if (eq(u8, s, "--forge")) {
            a.forge = true;
        } else if (eq(u8, s, "--train")) {
            a.train = true;
        } else {
            const v = it.next() orelse return error.MissingArgument;
            if (eq(u8, s, "--hero")) {
                a.hero = std.meta.stringToEnum(game.data.HeroKind, v) orelse return error.UnknownHero;
            } else if (eq(u8, s, "--seed")) {
                a.seed = try std.fmt.parseInt(u64, v, 10);
            } else if (eq(u8, s, "--skip")) {
                a.skip = try std.fmt.parseFloat(f32, v);
            } else if (eq(u8, s, "--level")) {
                a.level = try std.fmt.parseInt(u8, v, 10);
            } else if (eq(u8, s, "--script")) {
                a.script = v;
            } else if (eq(u8, s, "--join")) {
                a.join = v;
            } else if (eq(u8, s, "--control")) {
                a.control = v;
            } else if (eq(u8, s, "--ident")) {
                a.ident = try std.fmt.parseInt(u64, v, 10);
            } else if (eq(u8, s, "--look")) {
                a.look = v;
            } else if (eq(u8, s, "--replay")) {
                a.replay = v;
            } else if (eq(u8, s, "--duel")) {
                a.duel = try std.fmt.parseInt(u16, v, 10);
            } else return error.UnknownArgument;
        }
    }
    return a;
}

const windows = @import("builtin").os.tag == .windows;
const window = if (windows) @import("win/window.zig") else struct {};
comptime {
    _ = window;
}

pub fn main(init: std.process.Init) !void {
    if (!windows) return play(init);
    window.keepLog();
    play(init) catch |e| {
        if (init.environ_map.get("MOON_QUIET") == null) window.alert(e);
        return e;
    };
}

fn play(init: std.process.Init) !void {
    const args = parseArgs(init) catch |e| {
        std.debug.print("usage: moba [--hero H] [--seed N] [--train] [--duel PORT] [--autoplay] [--validate] [--skip SEC] [--level N] [--script '...'] [--look TOPIC] [--replay FILE|DIR]\n", .{});
        return e;
    };
    if (args.forge) return forge.selfTest(init.gpa, init.io, init.environ_map);
    if (args.look) |topic| return look.run(init.gpa, init.io, topic, args.validate, init.environ_map);

    const clock = std.Io.Clock.awake;
    var last = clock.now(init.io);
    const a = try App.init(init.gpa, init.io, .{
        .validate = args.validate,
        .seed = args.seed orelse @truncate(@as(u96, @bitCast(last.nanoseconds))),
        .hero = args.hero,
        .autoplay = args.autoplay,
        .env = init.environ_map,
    });
    defer a.deinit();
    a.script = args.script;
    a.snd.start(init.gpa, init.io);
    a.settings.cfg.applyAudio(&a.snd);
    a.ident = args.ident orelse try net_play.identity(init.io, init.environ_map.get("HOME") orelse init.environ_map.get("USERPROFILE"));
    const root: ?[]u8 = if (config.update_url.len > 0) try update.packageRoot(init.gpa, init.io) else null;
    defer if (root) |r| init.gpa.free(r);
    if (root) |r| {
        if (config.forge) forge.dropShipped(init.io, r);
        var key: [32]u8 = undefined;
        _ = try std.fmt.hexToBytes(&key, config.update_key);
        a.updater = try update.Updater.start(init.gpa, init.io, .{ .url = config.update_url, .key = key, .build = config.build, .root = r });
    }
    if (args.control.len > 0) a.online = try online.Online.start(init.gpa, init.io, args.control, init.environ_map.get("HOME") orelse init.environ_map.get("USERPROFILE"));
    if (args.join) |s| a.join(s);
    if (args.train) try a.startTraining(args.hero orelse .warden);
    if (args.duel) |port| try a.startDuel(args.hero orelse .shard, port);
    if (args.replay) |p| {
        try a.watch(p);
        if (a.replay == null) std.debug.print("replay {s}: {s}\n", .{ p, a.notice });
    }
    while (a.g.time < args.skip and a.g.winner == null) a.g.tick();
    if (args.level) |lv| look.levelTo(a.g, lv);
    a.g.events.clearRetainingCapacity();

    while (c.glfwWindowShouldClose(a.plat.glfwWindow()) == 0) {
        try a.r.waitFrame();
        c.glfwPollEvents();
        const now = clock.now(init.io);
        const real: f32 = @as(f32, @floatFromInt(last.durationTo(now).nanoseconds)) / 1e9;
        last = now;
        a.hud.fps = a.hud.fps * 0.95 + 0.05 / @max(real, 1e-4);
        try a.frame(@min(real, 0.1), true);
        if (a.updater) |u| if (u.state.load(.acquire) == .ready) return update.relaunch(init.gpa, init.io, root.?);
    }
}

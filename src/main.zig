const std = @import("std");
const c = @import("c");
const game = @import("sim/game.zig");
const App = @import("app.zig").App;
const look = @import("look.zig");
const net_play = @import("net_play.zig");
const online = @import("online.zig");
const update = @import("update.zig");
const forge = @import("forge.zig");
const ai_weights = @import("rl/weights.zig");
const config = @import("config");

const Args = struct {
    validate: bool = false,
    autoplay: bool = false,
    train: bool = false,
    forge: bool = false,
    hero: ?game.data.HeroKind = null,
    seed: ?u64 = null,
    skip: f32 = 0,
    script: ?[]const u8 = null,
    level: ?u8 = null,
    join: ?[]const u8 = null,
    control: []const u8 = config.control,
    ident: ?u64 = null,
    look: ?[]const u8 = null,
    replay: ?[]const u8 = null,
    duel_port: ?u16 = null,
    duel_local: bool = false,
    model: ?[]const u8 = null,
    ai_url: []const u8 = config.ai_url,
};

fn parseArgs(init: std.process.Init) !Args {
    var a: Args = .{};
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const eq = std.mem.eql;
    var pending: ?[]const u8 = null;
    while (true) {
        const s = if (pending) |p| blk: {
            pending = null;
            break :blk p;
        } else (it.next() orelse break);
        if (eq(u8, s, "--validate")) {
            a.validate = true;
        } else if (eq(u8, s, "--autoplay")) {
            a.autoplay = true;
        } else if (eq(u8, s, "--forge")) {
            a.forge = true;
        } else if (eq(u8, s, "--train")) {
            a.train = true;
        } else if (eq(u8, s, "--duel")) {
            const nxt = it.next();
            if (nxt == null) {
                a.duel_local = true;
            } else if (eq(u8, nxt.?, "local") or eq(u8, nxt.?, "0")) {
                a.duel_local = true;
            } else if (std.fmt.parseInt(u16, nxt.?, 10)) |p| {
                if (p == 0) a.duel_local = true else a.duel_port = p;
            } else |_| {
                a.duel_local = true;
                pending = nxt;
            }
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
            } else if (eq(u8, s, "--model")) {
                a.model = v;
            } else if (eq(u8, s, "--ai-url")) {
                a.ai_url = v;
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
        std.debug.print("usage: moba [--hero H] [--seed N] [--train] [--duel [PORT|local]] [--model PATH] [--ai-url URL] [--autoplay] [--validate] [--skip SEC] [--level N] [--script '...'] [--look TOPIC] [--replay FILE|DIR]\n", .{});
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
    {
        const ai_cache = ai_weights.cacheFolder(init.gpa, init.environ_map, "");
        defer if (ai_cache) |p| init.gpa.free(p);
        a.ai_weights = ai_weights.Store.start(init.gpa, init.io, .{
            .url = args.ai_url,
            .key = ai_weights.resolveKey(config.ai_key, @embedFile("release.pub")),
            .cache_dir = ai_cache,
            .override_path = args.model,
        }) catch null;
    }
    if (args.control.len > 0) a.online = try online.Online.start(init.gpa, init.io, args.control, init.environ_map.get("HOME") orelse init.environ_map.get("USERPROFILE"));
    if (args.join) |s| a.join(s);
    if (args.train) try a.startTraining(args.hero orelse .warden);
    if (args.duel_port) |port| try a.startDuel(args.hero orelse .riven, port) else if (args.duel_local) try a.startLocalDuel(args.hero orelse .riven);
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

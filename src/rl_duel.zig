//! Live 1v1 arena vs trained RL PolicyV2 over local TCP loopback (`python/rl_server.py`).
const std = @import("std");
const c = @import("c");
const math = @import("math");
const game = @import("sim/game.zig");
const ai = @import("sim/ai.zig");
const replay = @import("net/replay.zig");
const rl_env = @import("rl/env.zig");
const style = @import("style.zig");
const ui_mod = @import("ui.zig");
const plat_mod = @import("platform.zig");
const App = @import("app.zig").App;
const Game = game.Game;
const map = game.map;
const Vec2 = math.Vec2;
const is_ios = plat_mod.is_ios;

pub const Mode = enum { fair_lv6, uni_rand };

const cross9_heroes = [_]game.data.HeroKind{ .shard, .grit, .glint, .pyre, .plume, .cord, .soot, .storm, .brawl };

fn heroIdx(h: game.data.HeroKind) usize {
    for (cross9_heroes, 0..) |ch, i| {
        if (ch == h) return i;
    }
    return 0;
}

fn heroName(h: game.data.HeroKind) []const u8 {
    return game.data.hero(h).name;
}

pub const Duel = struct {
    stream: ?std.Io.net.Stream = null,
    port: u16 = 17777,
    human_idx: usize = 0,
    ai_idx: usize = 1,
    mode: Mode = .fair_lv6,
    round: u32 = 0,
    human_wins: u32 = 0,
    ai_wins: u32 = 0,
    round_over: bool = false,
    human_won_last: bool = false,
    tick_acc: u32 = 0,
    frameskip: u32 = 4,
    need_reset: bool = true,
    connected: bool = false,
    structs: [2][rl_env.struct_n]game.Entity = @splat(@splat(.none)),
    agent: rl_env.Agent = .{ .seat = 5, .team = 1 },
};

pub fn start(a: *App, hero: game.data.HeroKind, port: u16) !void {
    stop(a);
    a.training = null;
    const d = try a.gpa.create(Duel);
    const hi = heroIdx(hero);
    d.* = .{
        .port = port,
        .human_idx = hi,
        .ai_idx = (hi + 1) % cross9_heroes.len,
    };
    const addr: std.Io.net.IpAddress = .{ .ip4 = .loopback(port) };
    d.stream = addr.connect(a.io, .{ .mode = .stream }) catch null;
    if (d.stream) |s| {
        var rbuf: [16]u8 = undefined;
        var rd = std.Io.net.Stream.Reader.init(s, a.io, &rbuf);
        var fs_byte: [1]u8 = .{4};
        if (rd.interface.readSliceAll(&fs_byte)) |_| {
            d.frameskip = @max(1, @as(u32, fs_byte[0]));
        } else |_| {
            failConn(d, a.io);
        }
    }
    d.connected = d.stream != null;
    a.duel = d;
    try resetRound(a, d);
}

pub fn stop(a: *App) void {
    const d = a.duel orelse return;
    if (d.stream) |s| s.close(a.io);
    a.gpa.destroy(d);
    a.duel = null;
}

pub fn resetRound(a: *App, d: *Duel) !void {
    d.round += 1;
    const seed = a.seed ^ (@as(u64, d.round) *% 0x9E3779B97F4A7C15);
    const human_h = cross9_heroes[d.human_idx];
    const ai_h = cross9_heroes[d.ai_idx];
    var roster: game.Roster = @splat(@splat(.{ .control = .none, .hero = .shard }));
    roster[0][0] = .{ .hero = human_h, .control = .human };
    roster[1][0] = .{ .hero = ai_h, .control = .human };
    try a.newGame(.{ .seed = seed, .roster = roster, .fog = true, .lanes = 0, .side = 0 });

    var setup: replay.Setup = .{
        .seat_mask = (1 << 0) | (1 << 5),
        .no_tower_attack = true,
        .start_gold = 1200,
    };
    if (d.mode == .fair_lv6) {
        setup.start_level = 6;
        setup.arena_radius = 1000;
        setup.arena_min = 260;
        setup.arena_rate = 35;
        setup.arena_delay_ds = 40;
        setup.spawn_mid = 420;
    } else {
        var rng = std.Random.DefaultPrng.init(seed ^ 0x517cc1b727220a95);
        const rand = rng.random();
        var cx: f32 = map.wf * 0.5;
        var cy: f32 = map.hf * 0.5;
        var tries: usize = 0;
        while (tries < 32) : (tries += 1) {
            const tx = 2200.0 + rand.float(f32) * (map.wf - 4400.0);
            const ty = 2200.0 + rand.float(f32) * (map.hf - 4400.0);
            const cand = Vec2.init(tx, ty);
            if (!a.g.nav.walkable(cand)) continue;
            var ok_n: usize = 0;
            for (0..8) |k| {
                const p8 = cand.add(Vec2.fromAngle(@as(f32, @floatFromInt(k)) * std.math.tau / 8.0).mul(200.0));
                if (a.g.nav.walkable(p8)) ok_n += 1;
            }
            if (ok_n >= 4) {
                cx = tx;
                cy = ty;
                break;
            }
        }
        setup.arena_cx = @intFromFloat(@round(cx));
        setup.arena_cy = @intFromFloat(@round(cy));
        setup.spawn_angle_deg = rand.intRangeLessThan(u16, 0, 360);
        setup.start_level = rand.intRangeAtMost(u8, 3, 6);
        setup.spawn_mid = rand.intRangeAtMost(u16, 200, 750);
        setup.arena_radius = 1000;
        setup.arena_min = 240;
        setup.arena_rate = 45;
        setup.arena_delay_ds = 25;
        setup.hp_bp[0] = rand.intRangeAtMost(u16, 1500, 10000);
        setup.hp_bp[5] = rand.intRangeAtMost(u16, 1500, 10000);
        for ([_]usize{ 0, 5 }) |si| {
            for (0..4) |slot| {
                if (rand.float(f32) < 0.30) setup.skill_cd_ds[si][slot] = @intCast(rand.intRangeAtMost(u16, 5, 50));
                if (rand.float(f32) < 0.15) setup.skill_cd_ds[si][slot] = 255;
            }
            if (rand.float(f32) < 0.45) {
                setup.skill_cd_ds[si][4] = if (rand.boolean()) 255 else @intCast(rand.intRangeAtMost(u16, 20, 80));
            }
        }
    }

    const bots = replay.applySetup(a.g, setup);
    d.structs = rl_env.Batch.scanStructs(a.g);
    d.agent = .{ .seat = 5, .team = 1, .e = a.g.heroes[1][0], .up = bots[5] };
    d.tick_acc = 0;
    d.need_reset = true;
    d.round_over = false;
    a.g.events.clearRetainingCapacity();
    a.selecting = false;
    a.cam.locked = true;
    a.cam.at = a.g.w.get(a.g.player, .pos).?.p;
    a.cam.zoom = 13.5;
    a.ui.captured = true;
}

fn failConn(d: *Duel, io: std.Io) void {
    if (d.stream) |s| s.close(io);
    d.stream = null;
    d.connected = false;
}

pub fn onTick(d: *Duel, g: *Game, io: std.Io) void {
    const h_alive = g.w.get(g.player, .unit).?.alive;
    const a_alive = g.w.get(d.agent.e, .unit).?.alive;
    if (!d.round_over and (!h_alive or !a_alive)) {
        d.round_over = true;
        d.human_won_last = h_alive;
        if (h_alive) d.human_wins += 1 else d.ai_wins += 1;
        return;
    }
    if (d.round_over) return;
    d.tick_acc += 1;
    if ((d.tick_acc - 1) % d.frameskip != 0) return;

    ai.upkeep(g, d.agent.e, &d.agent.up, g.w.get(d.agent.e, .hero).?);
    const s = d.stream orelse return;
    var obs: [rl_env.obs_n]f32 = undefined;
    var mask: [rl_env.mask_n]u8 = undefined;
    rl_env.observeGame(g, &d.structs, &d.agent, 2000, 0, &obs, &mask);

    var pkt: [1 + rl_env.obs_n * 4 + rl_env.mask_n]u8 = undefined;
    pkt[0] = @intFromBool(d.need_reset);
    @memcpy(pkt[1..][0 .. rl_env.obs_n * 4], std.mem.sliceAsBytes(&obs));
    @memcpy(pkt[1 + rl_env.obs_n * 4 ..][0..rl_env.mask_n], &mask);

    var wbuf: [128]u8 = undefined;
    var rbuf: [64]u8 = undefined;
    var wr = std.Io.net.Stream.Writer.init(s, io, &wbuf);
    wr.interface.writeAll(&pkt) catch return failConn(d, io);
    wr.interface.flush() catch return failConn(d, io);

    var rd = std.Io.net.Stream.Reader.init(s, io, &rbuf);
    var act_out: [4]i32 = undefined;
    rd.interface.readSliceAll(std.mem.asBytes(&act_out)) catch return failConn(d, io);
    d.need_reset = false;
    rl_env.applyAction(g, &d.agent, act_out);
}

const f_keys = [_]c_int{
    if (is_ios) 290 else c.GLFW_KEY_F1,
    if (is_ios) 291 else c.GLFW_KEY_F2,
    if (is_ios) 292 else c.GLFW_KEY_F3,
    if (is_ios) 293 else c.GLFW_KEY_F4,
};

pub fn panel(d: *Duel, a: *App, u: *ui_mod.Ui, pressed: []const bool) void {
    const r: ui_mod.Rect = if (is_ios)
        .{ .x = 12 + u.safe_left + 188, .y = 12 + u.safe_top, .w = 228, .h = 194 }
    else
        .{ .x = 10, .y = 28, .w = 242, .h = 194 };
    u.panel(r);

    const ms = (d.frameskip * 1000 + 15) / 30;
    var hdr_buf: [48]u8 = undefined;
    const hdr = if (d.connected)
        (std.fmt.bufPrint(&hdr_buf, "人机 1v1 · {d}ms", .{ms}) catch "人机 1v1")
    else
        "未连接 RL 服务";
    const hdr_col = if (d.connected) style.ui.sprout else style.ui.bad;
    u.label(r.x + 12, r.y + 18, 13, .left, ui_mod.rgba(hdr_col, 1), hdr);

    var buf: [64]u8 = undefined;
    const score = std.fmt.bufPrint(&buf, "你 {d} : {d} AI", .{ d.human_wins, d.ai_wins }) catch "";
    u.label(r.x + r.w - 12, r.y + 18, 13, .right, ui_mod.rgba(style.ui.xp, 1), score);

    var m_buf: [64]u8 = undefined;
    const matchup = std.fmt.bufPrint(&m_buf, "你: {s}  vs  AI: {s}", .{
        heroName(cross9_heroes[d.human_idx]),
        heroName(cross9_heroes[d.ai_idx]),
    }) catch "";
    u.label(r.x + 12, r.y + 40, 12, .left, ui_mod.rgba(style.ui.text, 1), matchup);

    const status = if (d.round_over)
        (if (d.human_won_last) "你赢了！按 F1 再来一局" else "AI 获胜！按 F1 再来一局")
    else if (d.mode == .fair_lv6)
        "模式: 6级满血竞技场"
    else
        "模式: 全随机地形遭遇战";
    const st_col = if (d.round_over) (if (d.human_won_last) style.ui.good else style.ui.bad) else style.ui.dim;
    u.label(r.x + 12, r.y + 60, 12, .left, ui_mod.rgba(st_col, 1), status);

    const rows = [_]struct { key: []const u8, name: []const u8 }{
        .{ .key = "F1", .name = "再来一局" },
        .{ .key = "F2", .name = "换我方英雄 (9上单)" },
        .{ .key = "F3", .name = "换AI英雄 (9上单)" },
        .{ .key = "F4", .name = if (d.mode == .fair_lv6) "切到全随机遭遇战" else "切到6级满血对拼" },
    };
    for (rows, 0..) |row, i| {
        const b: ui_mod.Rect = .{ .x = r.x + 10, .y = r.y + 78 + @as(f32, @floatFromInt(i)) * 27, .w = r.w - 20, .h = 23 };
        if (u.hover(b)) u.round(b, 4, ui_mod.rgba(style.ui.moss, 0.5), @splat(0), 0);
        u.label(b.x + 8, b.y + 11.5, 12, .left, ui_mod.rgba(style.ui.sprout, 1), row.key);
        u.label(b.x + 34, b.y + 11.5, 12, .left, ui_mod.rgba(style.ui.text, 1), row.name);
        if (!u.button(b) and !pressed[@intCast(f_keys[i])]) continue;
        switch (i) {
            0 => resetRound(a, d) catch {},
            1 => {
                d.human_idx = (d.human_idx + 1) % cross9_heroes.len;
                if (d.human_idx == d.ai_idx) d.ai_idx = (d.ai_idx + 1) % cross9_heroes.len;
                resetRound(a, d) catch {};
            },
            2 => {
                d.ai_idx = (d.ai_idx + 1) % cross9_heroes.len;
                if (d.ai_idx == d.human_idx) d.ai_idx = (d.ai_idx + 1) % cross9_heroes.len;
                resetRound(a, d) catch {};
            },
            else => {
                d.mode = if (d.mode == .fair_lv6) .uni_rand else .fair_lv6;
                resetRound(a, d) catch {};
            },
        }
    }
}

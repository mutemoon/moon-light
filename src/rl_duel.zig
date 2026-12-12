const std = @import("std");
const c = @import("c");
const math = @import("math");
const game = @import("sim/game.zig");
const ai = @import("sim/ai.zig");
const replay = @import("net/replay.zig");
const rl_env = @import("rl/env.zig");
const policy_mod = @import("rl/policy.zig");
const weights_mod = @import("rl/weights.zig");
const style = @import("style.zig");
const ui_mod = @import("ui.zig");
const plat_mod = @import("platform.zig");
const App = @import("app.zig").App;
const Game = game.Game;
const map = game.map;
const Vec2 = math.Vec2;
const is_ios = plat_mod.is_ios;

pub const Mode = enum { fair_lv6, uni_rand };
pub const Backend = enum { local, tcp };

const cross9_heroes = [_]game.data.HeroKind{ .riven, .darius, .fiora, .aatrox, .irelia, .camille, .mordekaiser, .volibear, .sett };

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
    backend: Backend = .tcp,
    stream: ?std.Io.net.Stream = null,
    loaded: ?*weights_mod.Loaded = null,
    pstate: ?policy_mod.State = null,
    waiting_weights: bool = false,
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
    frameskip: u32 = 2,
    need_reset: bool = true,
    connected: bool = false,
    structs: [2][rl_env.struct_n]game.Entity = @splat(@splat(.none)),
    agent: rl_env.Agent = .{ .seat = 5, .team = 1 },
};

fn bindLocalWeights(a: *App, d: *Duel) void {
    const store = a.ai_weights orelse return;
    const next = store.acquire() orelse return;
    if (d.loaded) |cur| {
        if (cur == next) {
            next.release();
            return;
        }
    }
    const need_state = if (d.pstate) |*ps|
        ps.h_dim != next.policy.header.h_dim or ps.d_ent != next.policy.header.d_ent or ps.self_in != next.policy.header.selfIn()
    else
        true;
    if (need_state) {
        const ns = policy_mod.State.init(a.gpa, &next.policy) catch {
            next.release();
            return;
        };
        if (d.pstate) |*old_ps| old_ps.deinit(a.gpa);
        d.pstate = ns;
    } else if (d.pstate) |*ps| {
        ps.reset();
    }
    if (d.loaded) |old_l| old_l.release();
    d.loaded = next;
    d.frameskip = @max(1, next.policy.header.frameskip);
    d.waiting_weights = false;
    d.connected = true;
}

pub fn startLocal(a: *App, hero: game.data.HeroKind) !void {
    stop(a);
    a.training = null;
    if (a.ai_weights) |w| w.recheck();
    const d = try a.gpa.create(Duel);
    const hi = heroIdx(hero);
    d.* = .{
        .backend = .local,
        .human_idx = hi,
        .ai_idx = (hi + 1) % cross9_heroes.len,
        .waiting_weights = true,
        .connected = false,
    };
    bindLocalWeights(a, d);
    a.duel = d;
    try resetRound(a, d);
}

pub fn pollWeights(a: *App, d: *Duel) void {
    if (d.backend != .local or !d.waiting_weights) return;
    bindLocalWeights(a, d);
    if (!d.waiting_weights) resetRound(a, d) catch {};
}

pub fn start(a: *App, hero: game.data.HeroKind, port: u16) !void {
    stop(a);
    a.training = null;
    const d = try a.gpa.create(Duel);
    const hi = heroIdx(hero);
    d.* = .{
        .backend = .tcp,
        .port = port,
        .human_idx = hi,
        .ai_idx = (hi + 1) % cross9_heroes.len,
        .frameskip = 4,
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
    if (d.pstate) |*ps| ps.deinit(a.gpa);
    if (d.loaded) |l| l.release();
    a.gpa.destroy(d);
    a.duel = null;
}

pub fn resetRound(a: *App, d: *Duel) !void {
    d.round += 1;
    if (d.backend == .local) {
        bindLocalWeights(a, d);
        if (d.pstate) |*ps| ps.reset();
    }
    const seed = a.seed ^ (@as(u64, d.round) *% 0x9E3779B97F4A7C15);
    const human_h = cross9_heroes[d.human_idx];
    const ai_h = cross9_heroes[d.ai_idx];
    var roster: game.Roster = @splat(@splat(.{ .control = .none, .hero = .riven }));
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
    if (d.backend == .local and d.waiting_weights) return;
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
    var obs: [rl_env.obs_n]f32 = undefined;
    var mask: [rl_env.mask_n]u8 = undefined;
    rl_env.observeGame(g, &d.structs, &d.agent, 2000, 0, &obs, &mask);

    if (d.backend == .local) {
        const l = d.loaded orelse return;
        const ps = &(d.pstate orelse return);
        if (d.need_reset) {
            ps.reset();
            d.need_reset = false;
        }
        const act_out = policy_mod.act(&l.policy, ps, &obs, &mask, true, null);
        rl_env.applyAction(g, &d.agent, act_out);
        return;
    }

    const s = d.stream orelse return;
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
    plat_mod.Key.f1,
    plat_mod.Key.f2,
    plat_mod.Key.f3,
    plat_mod.Key.f4,
};

pub fn panel(d: *Duel, a: *App, u: *ui_mod.Ui, pressed: []const bool) void {
    const is_local = d.backend == .local;
    const panel_h: f32 = if (is_local) 240 else 194;
    const r: ui_mod.Rect = if (is_ios)
        .{ .x = 12 + u.safe_left + 188, .y = 12 + u.safe_top, .w = 236, .h = panel_h }
    else
        .{ .x = 10, .y = 28, .w = 248, .h = panel_h };
    u.panel(r);

    const ms = (d.frameskip * 1000 + 15) / 30;
    var hdr_buf: [48]u8 = undefined;
    const hdr = if (is_local)
        (if (d.waiting_weights) "人机 1v1 · 准备权重" else "人机 1v1 · 本地")
    else if (d.connected)
        (std.fmt.bufPrint(&hdr_buf, "人机 1v1 · {d}ms", .{ms}) catch "人机 1v1")
    else
        "未连接 RL 服务";
    const hdr_col = if (is_local and d.waiting_weights) style.ui.honey else if (d.connected) style.ui.sprout else style.ui.bad;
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

    const status = if (d.waiting_weights)
        "等待 AI 权重下载完成..."
    else if (d.round_over)
        (if (d.human_won_last) "你赢了！按 F1 再来一局" else "AI 获胜！按 F1 再来一局")
    else if (d.mode == .fair_lv6)
        "模式: 6级满血竞技场"
    else
        "模式: 全随机地形遭遇战";
    const st_col = if (d.round_over) (if (d.human_won_last) style.ui.good else style.ui.bad) else style.ui.dim;
    u.label(r.x + 12, r.y + 60, 12, .left, ui_mod.rgba(st_col, 1), status);

    const snap: ?weights_mod.Snapshot = if (is_local and a.ai_weights != null) a.ai_weights.?.snapshot() else null;
    if (is_local) {
        if (snap) |sn| {
            if (sn.state == .downloading) {
                const total = @max(@as(u64, 1), sn.total);
                const frac = @as(f32, @floatFromInt(@min(total, sn.done))) / @as(f32, @floatFromInt(total));
                u.bar(.{ .x = r.x + 12, .y = r.y + 74, .w = r.w - 24, .h = 10 }, frac, ui_mod.rgba(style.ui.moss_hi, 1));
            } else if (sn.state == .ready_hot) {
                u.print(r.x + 12, r.y + 79, 11, .left, ui_mod.rgba(style.ui.honey, 1), "新权重 v{d} 已就绪，F1 下局生效", .{sn.latest_version});
            } else if (sn.has_policy) {
                if (sn.tagSlice().len > 0) {
                    u.print(r.x + 12, r.y + 79, 11, .left, ui_mod.rgba(style.ui.dim, 1), "权重 v{d} · {s}", .{ sn.active_version, sn.tagSlice() });
                } else {
                    u.print(r.x + 12, r.y + 79, 11, .left, ui_mod.rgba(style.ui.dim, 1), "权重 v{d}", .{sn.active_version});
                }
            } else {
                const msg = switch (sn.state) {
                    .checking => "正在检查服务器权重...",
                    .offline => "无法连接更新服务，稍后重试",
                    .incompatible => "云端权重格式不兼容",
                    .failed => "权重下载校验失败",
                    else => "尚无本地权重",
                };
                u.label(r.x + 12, r.y + 79, 11, .left, ui_mod.rgba(style.ui.bad, 1), msg);
            }
        } else if (d.loaded) |l| {
            u.print(r.x + 12, r.y + 79, 11, .left, ui_mod.rgba(style.ui.dim, 1), "权重 v{d} · {s}", .{ l.policy.header.version, l.policy.header.tagSlice() });
        }
    }

    const rows = [_]struct { key: []const u8, name: []const u8 }{
        .{ .key = "F1", .name = "再来一局" },
        .{ .key = "F2", .name = "换我方英雄 (9上单)" },
        .{ .key = "F3", .name = "换AI英雄 (9上单)" },
        .{ .key = "F4", .name = if (d.mode == .fair_lv6) "切到全随机遭遇战" else "切到6级满血对拼" },
    };
    const row_y0: f32 = if (is_local) r.y + 96 else r.y + 78;
    for (rows, 0..) |row, i| {
        const b: ui_mod.Rect = .{ .x = r.x + 10, .y = row_y0 + @as(f32, @floatFromInt(i)) * 27, .w = r.w - 20, .h = 23 };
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

    if (is_local and a.ai_weights != null) {
        const upd_r: ui_mod.Rect = .{ .x = r.x + 10, .y = row_y0 + 110, .w = r.w - 20, .h = 23 };
        const sn = snap.?;
        const busy = sn.state == .checking or sn.state == .downloading;
        if (!busy and u.hover(upd_r)) u.round(upd_r, 4, ui_mod.rgba(style.ui.moss, 0.5), @splat(0), 0);
        const upd_txt = switch (sn.state) {
            .checking => "正在检查 AI 权重更新...",
            .downloading => std.fmt.bufPrint(&buf, "下载中 {d:.1} / {d:.1} MB", .{ @as(f32, @floatFromInt(sn.done)) / 1e6, @as(f32, @floatFromInt(sn.total)) / 1e6 }) catch "下载中...",
            .ready_hot => "已缓存新版权重 · 点此重新检查",
            .offline, .failed => "检查更新失败 · 点此重试",
            else => "检查 AI 权重更新",
        };
        u.label(upd_r.x + upd_r.w * 0.5, upd_r.y + 11.5, 11, .center, ui_mod.rgba(if (busy) style.ui.dim else style.ui.honey, 1), upd_txt);
        if (!busy and u.button(upd_r)) a.ai_weights.?.recheck();
    }
}

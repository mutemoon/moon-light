//! Panels around a match: the front menu, gates over everything, the in-game menu, the surrender vote, a LAN room.
//! They only draw and say what was clicked.
const std = @import("std");
const ui = @import("ui.zig");
const style = @import("style.zig");
const game = @import("sim/game.zig");
const update_mod = @import("update.zig");
const is_ios = @import("platform.zig").is_ios;
const Ui = ui.Ui;
const Rect = ui.Rect;

const white = ui.rgba(style.ui.text, 1);
const dim = ui.rgba(style.ui.dim, 1);
const leaf_c = ui.rgba(style.ui.sprout, 1);
const honey = ui.rgba(style.ui.honey, 1);
const bad = ui.rgba(style.ui.bad, 1);

pub fn button(u: *Ui, r: Rect, label: []const u8, enabled: bool) bool {
    u.panel(r);
    if (enabled and u.hover(r)) u.slab(r, 1);
    u.label(r.x + r.w / 2, r.y + r.h / 2, 14, .center, if (enabled) leaf_c else dim, label);
    return enabled and u.button(r);
}

const front_w: f32 = 236;
pub const Front = enum { lobby, train, host, join, replay };
/// Everything that can be started besides picking a hero. `rooms`: open rooms known, null while signed out.
pub fn front(u: *Ui, online: bool, rooms: ?usize, notice: []const u8) ?Front {
    const x = u.w - 28 - u.safe_right - front_w;
    const top = 24 + u.safe_top;
    var out: ?Front = null;
    const big: Rect = .{ .x = x, .y = top, .w = front_w, .h = 92 };
    u.panel(big);
    if (online and u.hover(big)) u.slab(big, 1);
    u.label(x + front_w / 2, big.y + 34, 22, .center, if (online) honey else dim, if (is_ios) "联机大厅" else "联机大厅  O");
    var buf: [64]u8 = undefined;
    const line = if (!online) "这个版本没有配置服务器" else if (rooms) |n| (if (n == 0) "房间列表 · 开房 · 好友 · 排位" else std.fmt.bufPrint(&buf, "{d} 个房间在等人", .{n}) catch "") else "登录后看房间、开房、加好友";
    u.label(x + front_w / 2, big.y + 66, 13, .center, dim, line);
    if (online and u.button(big)) out = .lobby;
    const labels = if (is_ios)
        [_]struct { Front, []const u8 }{ .{ .join, "粘贴邀请码加入" }, .{ .host, "开局域网房间" }, .{ .train, "训练场" } }
    else
        [_]struct { Front, []const u8 }{ .{ .join, "粘贴邀请码加入  J" }, .{ .host, "开局域网房间  L" }, .{ .train, "训练场  T" }, .{ .replay, "看回放  R" } };
    for (labels, 0..) |e, i| {
        if (button(u, .{ .x = x, .y = top + 104 + @as(f32, @floatFromInt(i)) * 46, .w = front_w, .h = 38 }, e[1], true)) out = e[0];
    }
    if (notice.len > 0) u.label(u.w - 28 - u.safe_right, top + 104 + @as(f32, @floatFromInt(labels.len)) * 46 + 12, 13, .right, bad, notice);
    return out;
}

/// Covers the game while an update is fetched; there is no way around it.
pub fn updateGate(u: *Ui, up: *update_mod.Updater) void {
    const state = up.state.load(.acquire);
    switch (state) {
        .off, .checking, .current, .unreachable_ => return,
        else => {},
    }
    u.captured = true;
    u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 0.86));
    const r: Rect = .{ .x = u.w / 2 - 240, .y = u.h / 2 - 90, .w = 480, .h = 180 };
    u.panel(r);
    const x = u.w / 2;
    switch (state) {
        .failed => {
            u.label(x, r.y + 60, 20, .center, white, "更新没有成功");
            u.label(x, r.y + 104, 14, .center, dim, switch (up.problem.load(.acquire)) {
                .read_only => "没有写权限。把游戏移到别的文件夹再打开",
                .translocated => "先把月境拖进“应用程序”文件夹再打开",
                .network => "网络断了。关掉游戏重新打开，会接着下载",
                else => "更新包不完整或来源不对。稍后重新打开，或找朋友要新包",
            });
        },
        .ready => u.label(x, r.y + 90, 20, .center, white, "更新完成，正在重启"),
        else => {
            u.label(x, r.y + 52, 20, .center, white, "有新版本，正在更新");
            const total = @max(1, up.total.load(.acquire));
            const done = @min(total, up.done.load(.acquire));
            const k = @as(f32, @floatFromInt(done)) / @as(f32, @floatFromInt(total));
            u.bar(.{ .x = r.x + 40, .y = r.y + 92, .w = 400, .h = 14 }, k, ui.rgba(style.ui.moss_hi, 1));
            u.print(x, r.y + 134, 14, .center, dim, "{d:.1} / {d:.1} MB", .{ @as(f32, @floatFromInt(done)) / 1e6, @as(f32, @floatFromInt(total)) / 1e6 });
        },
    }
}

/// First start of a package: the world is being sculpted, and there is nothing else to see yet.
pub fn forgeGate(u: *Ui, done: f32, failed: bool) void {
    u.captured = true;
    u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 1));
    const x = u.w / 2;
    u.label(x, u.h / 2 - 96, 40, .center, white, "月 境");
    if (failed) {
        u.label(x, u.h / 2, 16, .center, bad, "没能把世界捏出来：内存可能不够，关掉别的程序再打开");
        return;
    }
    u.label(x, u.h / 2 - 20, 15, .center, dim, "正在把陶土捏成世界，第一次打开要等一会儿");
    u.bar(.{ .x = x - 200, .y = u.h / 2 + 16, .w = 400, .h = 14 }, done, ui.rgba(style.ui.moss_hi, 1));
    u.print(x, u.h / 2 + 54, 14, .center, dim, "{d:.0}%", .{@floor(done * 100)});
}

/// The `i`-th room found on the local network.
pub fn roomButton(u: *Ui, i: usize, humans: u8, same_version: bool) bool {
    const r: Rect = .{ .x = u.w - 28 - u.safe_right - front_w, .y = 364 + u.safe_top + @as(f32, @floatFromInt(i)) * 40, .w = front_w, .h = 34 };
    u.panel(r);
    if (same_version and u.hover(r)) u.slab(r, 1);
    var buf: [48]u8 = undefined;
    const text = if (same_version) std.fmt.bufPrint(&buf, "加入局域网 · {d} 人", .{humans}) catch return false else "局域网 · 版本不同";
    u.label(r.x + r.w / 2, r.y + 17, 13, .center, if (same_version) leaf_c else dim, text);
    return same_version and u.button(r);
}

/// Picks the side to play; the far side's view is turned so it reads the same.
pub fn sideButton(u: *Ui, side: u8) bool {
    const r: Rect = .{ .x = 28 + u.safe_left, .y = 24 + u.safe_top, .w = 140, .h = 36 };
    u.panel(r);
    if (u.hover(r)) u.slab(r, 1);
    const label = if (is_ios) (if (side == 0) "蓝方出战" else "红方出战") else (if (side == 0) "蓝方出战  Tab" else "红方出战  Tab");
    u.label(r.x + r.w / 2, r.y + 18, 14, .center, leaf_c, label);
    return u.button(r);
}

/// Line over a match that is waiting for something.
pub fn status(u: *Ui, s: []const u8) void {
    const p: Rect = .{ .x = u.w / 2 - 170, .y = 92 + u.safe_top, .w = 340, .h = 40 };
    u.panel(p);
    u.label(u.w / 2, p.y + 20, 15, .center, leaf_c, s);
}
pub fn latency(u: *Ui, rtt: f32) void {
    if (is_ios) {
        u.print(u.w - 110 - u.safe_right, 28 + u.safe_top, 12, .right, dim, "延迟 {d:.0}ms", .{rtt});
    } else {
        u.print(94, 46, 12, .left, dim, "延迟 {d:.0} 毫秒", .{rtt});
    }
}

/// Opened with Esc during a match.
pub const Pause = struct {
    open: bool = false,
    ask: ?Ask = null,
    const Ask = enum { surrender, leave };
    pub const Choice = enum { none, settings, feedback, surrender, leave };
    /// How the match is being played, which decides what leaving means.
    pub const Kind = enum { alone, training, lan_host, guest, arranged, replay };

    /// The button in the corner.
    pub fn corner(p: *Pause, u: *Ui) void {
        const r: Rect = if (is_ios)
            .{ .x = u.w - 14 - u.safe_right - 84, .y = 12 + u.safe_top, .w = 84, .h = 34 }
        else
            .{ .x = 10, .y = 34, .w = 76, .h = 24 };
        if (button(u, r, if (is_ios) "菜单" else "菜单 Esc", true)) p.toggle();
    }
    pub fn toggle(p: *Pause) void {
        p.* = .{ .open = !p.open };
    }

    pub fn draw(p: *Pause, u: *Ui, kind: Kind, g: *const game.Game, side: u8) Choice {
        if (!p.open) return .none;
        u.captured = true;
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 0.6));
        const r: Rect = .{ .x = u.w / 2 - 190, .y = u.h / 2 - 175, .w = 380, .h = 350 };
        u.panel(r);
        const x = r.x + r.w / 2;
        const wide: Rect = .{ .x = r.x + 60, .y = r.y + 84, .w = 260, .h = 44 };
        if (p.ask) |a| {
            u.label(x, r.y + 72, 20, .center, white, if (a == .surrender) "真的要投降吗？" else "真的要退出吗？");
            u.label(x, r.y + 116, 14, .center, dim, switch (a) {
                .surrender => if (kind == .alone) "这局会立刻判负" else "发起投票：队友都同意才算，10 分钟后七成就够",
                .leave => switch (kind) {
                    .alone => "这局不会保留",
                    .training, .replay => "回到主界面",
                    .lan_host => "房间会关掉，里面的人都会断开",
                    .guest => "机器人会接替你，再用邀请码可以回来",
                    .arranged => "机器人会接替你，可以从大厅回来或放弃",
                },
            });
            if (button(u, .{ .x = r.x + 60, .y = r.y + 180, .w = 260, .h = 44 }, if (a == .surrender) "投降" else if (kind == .replay) "退出回放" else "退出对局", true)) {
                p.* = .{};
                return if (a == .surrender) .surrender else .leave;
            }
            if (button(u, .{ .x = r.x + 60, .y = r.y + 236, .w = 260, .h = 44 }, "算了", true)) p.ask = null;
            return .none;
        }
        u.label(x, r.y + 42, 20, .center, white, if (kind == .alone or kind == .training) "已暂停" else if (kind == .replay) "回放" else "菜单");
        if (button(u, .{ .x = wide.x, .y = r.y + 72, .w = wide.w, .h = 40 }, "继续", true)) p.open = false;
        if (button(u, .{ .x = wide.x, .y = r.y + 122, .w = wide.w, .h = 40 }, "设置与改键", true)) return .settings;
        if (button(u, .{ .x = wide.x, .y = r.y + 172, .w = wide.w, .h = 40 }, "意见反馈", true)) return .feedback;
        const v = &g.surrender[side];
        var buf: [64]u8 = undefined;
        const can = kind != .training and g.winner == null and v.left <= 0 and v.cool <= 0;
        const label = if (v.cool > 0) std.fmt.bufPrint(&buf, "投降（{d:.0} 秒后）", .{@ceil(v.cool)}) catch "投降" else if (v.left > 0) "正在投票" else "投降";
        if (kind != .replay and button(u, .{ .x = wide.x, .y = r.y + 222, .w = wide.w, .h = 40 }, label, can)) p.ask = .surrender;
        if (button(u, .{ .x = wide.x, .y = r.y + 272, .w = wide.w, .h = 40 }, if (kind == .replay) "退出回放" else "退出对局", true)) p.ask = .leave;
        return .none;
    }
};

/// The team's open vote; returns an answer when one was clicked.
pub fn vote(u: *Ui, g: *game.Game, side: u8) ?bool {
    const v = &g.surrender[side];
    if (v.left <= 0 or g.winner != null) return null;
    const r: Rect = .{ .x = 10 + u.safe_left, .y = if (is_ios) 244 + u.safe_top else 250, .w = 250, .h = 112 };
    u.panel(r);
    u.label(r.x + 16, r.y + 24, 15, .left, honey, "投降投票");
    u.print(r.x + r.w - 16, r.y + 24, 13, .right, dim, "{d:.0} 秒", .{@ceil(v.left)});
    u.print(r.x + 16, r.y + 50, 13, .left, white, "{d} 人同意 · {d} 人不同意 · 共 {d} 人", .{ @popCount(v.yes), @popCount(v.no), @max(@popCount(v.voters), 1) });
    const slot = g.w.get(g.player, .hero).?.slot;
    if ((v.yes | v.no) >> @intCast(slot) & 1 != 0) {
        u.label(r.x + 16, r.y + 84, 13, .left, dim, "已投，等队友");
        return null;
    }
    if (button(u, .{ .x = r.x + 14, .y = r.y + 70, .w = 106, .h = 30 }, "同意", true)) return true;
    if (button(u, .{ .x = r.x + 130, .y = r.y + 70, .w = 106, .h = 30 }, "继续打", true)) return false;
    return null;
}

/// Under the final scoreboard.
pub fn endButton(u: *Ui, lobby: bool) bool {
    const label = if (is_ios) (if (lobby) "回到大厅" else "回到主界面") else (if (lobby) "回到大厅  Enter" else "回到主界面  Enter");
    return button(u, .{ .x = u.w / 2 - 110, .y = u.h - 60 - u.safe_bottom, .w = 220, .h = 44 }, label, true);
}

pub const LanChoice = union(enum) { none, copy, start, bots: u16 };
/// The host's view of a LAN room before it starts: who sits where, and which seats bots take.
pub fn lanRoom(u: *Ui, code: []const u8, taken: u16, bots_in: u16, copied: bool) LanChoice {
    const r: Rect = .{ .x = u.w / 2 - 270, .y = 130, .w = 540, .h = 420 };
    u.panel(r);
    var out: LanChoice = .none;
    u.label(r.x + 28, r.y + 34, 20, .left, white, "局域网房间");
    u.print(r.x + r.w - 170, r.y + 34, 18, .right, honey, "{s}", .{code});
    if (button(u, .{ .x = r.x + r.w - 156, .y = r.y + 18, .w = 128, .h = 32 }, if (copied) "已复制" else "复制邀请码", true)) out = .copy;
    const bots = bots_in & ~taken;
    for (0..2) |t| {
        const x = r.x + 28 + @as(f32, @floatFromInt(t)) * 250;
        u.label(x, r.y + 76, 15, .left, ui.rgba(style.team[t], 1), if (t == 0) "蓝方" else "红方");
        for (0..game.team_size) |i| {
            const bit = @as(u16, 1) << @intCast(t * game.team_size + i);
            const b: Rect = .{ .x = x, .y = r.y + 94 + @as(f32, @floatFromInt(i)) * 46, .w = 234, .h = 38 };
            u.slot(b);
            const person = taken & bit != 0;
            u.label(b.x + 14, b.y + 19, 14, .left, if (person) white else dim, if (person) "玩家" else if (bots & bit != 0) "机器人" else "空座");
            if (!person and button(u, .{ .x = b.x + b.w - 86, .y = b.y + 4, .w = 80, .h = 30 }, if (bots & bit != 0) "移除" else "加人机", true)) out = .{ .bots = bots ^ bit };
        }
    }
    const y = r.y + 350;
    const all: u16 = (1 << 2 * game.team_size) - 1;
    if (button(u, .{ .x = r.x + 28, .y = y, .w = 130, .h = 42 }, "补满人机", bots | taken != all)) out = .{ .bots = all & ~taken };
    if (button(u, .{ .x = r.x + 168, .y = y, .w = 130, .h = 42 }, "清空人机", bots != 0)) out = .{ .bots = 0 };
    if (button(u, .{ .x = r.x + 308, .y = y, .w = 204, .h = 42 }, "开始", taken != 0)) out = .start;
    return out;
}

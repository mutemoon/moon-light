//! Lobby screens drawn over the select scene: sign in, queue, rooms, friends, result. Talks to online.zig only.
const std = @import("std");
const ui_mod = @import("ui.zig");
const style = @import("style.zig");
const online = @import("online.zig");
const api = @import("net/api.zig");
const types = @import("sim/types.zig");
const data = @import("sim/data.zig");
const Ui = ui_mod.Ui;
const Rect = ui_mod.Rect;
const rgba = ui_mod.rgba;

const white = rgba(style.ui.text, 1);
const dim = rgba(style.ui.dim, 1);
const leaf = rgba(style.ui.sprout, 1);
const honey = rgba(style.ui.honey, 1);
const bad = rgba(style.ui.bad, 1);

/// What the keyboard produced this frame.
pub const Typing = struct {
    chars: [32]u21 = undefined,
    n: usize = 0,
    backspace: bool = false,
    tab: bool = false,
    enter: bool = false,
    paste: []const u8 = "",
};

const Field = enum { email, password, room_name, room_password, join_code, join_password, friend };
const Limits = struct { max: usize, secret: bool = false, upper: bool = false };
fn limits(f: Field) Limits {
    return switch (f) {
        .email => .{ .max = 120 },
        .password => .{ .max = 128, .secret = true },
        .room_name => .{ .max = 60 },
        .room_password, .join_password => .{ .max = 32 },
        .join_code => .{ .max = 6, .upper = true },
        .friend => .{ .max = 48 },
    };
}

pub const Action = enum { none, close, enter_match };

pub const Screen = struct {
    text: [std.enums.values(Field).len]online.Text(128) = @splat(.{}),
    focus: ?Field = null,
    scroll: usize = 0,
    v: online.Online.View = undefined,
    blink: f32 = 0,

    fn str(s: *Screen, f: Field) []const u8 {
        return s.text[@intFromEnum(f)].str();
    }
    fn clear(s: *Screen, f: Field) void {
        s.text[@intFromEnum(f)] = .{};
    }

    fn typed(s: *Screen, t: *const Typing) void {
        const f = s.focus orelse return;
        const x = &s.text[@intFromEnum(f)];
        for (t.chars[0..t.n]) |cp| s.push(x, f, cp);
        if (t.paste.len > 0) if (std.unicode.Utf8View.init(t.paste)) |view| {
            var it = view.iterator();
            while (it.nextCodepoint()) |cp| s.push(x, f, cp);
        } else |_| {};
        if (t.backspace and x.len > 0) {
            x.len -= 1;
            while (x.len > 0 and x.buf[x.len] & 0xC0 == 0x80) x.len -= 1;
        }
    }
    fn push(_: *Screen, x: *online.Text(128), f: Field, cp_in: u21) void {
        const l = limits(f);
        var cp = cp_in;
        if (cp < 32 or cp == 127) return;
        if (l.upper and cp < 128) cp = std.ascii.toUpper(@intCast(cp));
        var enc: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(cp, &enc) catch return;
        if (x.len + n > @min(l.max, x.buf.len)) return;
        @memcpy(x.buf[x.len..][0..n], enc[0..n]);
        x.len += @intCast(n);
    }

    /// A text box. True when Enter was pressed in it.
    fn input(s: *Screen, u: *Ui, r: Rect, f: Field, hint: []const u8, t: *const Typing) bool {
        const focused = s.focus == f;
        u.round(r, 3, rgba(style.ui.slot, 0.95), if (focused) leaf else rgba(style.ui.bark, 1), 1);
        if (u.button(r)) s.focus = f;
        const x = s.str(f);
        var shown: [512]u8 = undefined;
        var n: usize = 0;
        if (limits(f).secret) {
            var it = (std.unicode.Utf8View.init(x) catch unreachable).iterator();
            while (it.nextCodepoint()) |_| if (n + 3 <= shown.len) {
                @memcpy(shown[n..][0..3], "•");
                n += 3;
            };
        } else {
            @memcpy(shown[0..x.len], x);
            n = x.len;
        }
        // Keep the end in view.
        var from: usize = 0;
        while (from < n and u.textWidth(14, shown[from..n]) > r.w - 22) {
            from += 1;
            while (from < n and shown[from] & 0xC0 == 0x80) from += 1;
        }
        const mid = r.y + r.h / 2;
        if (n == 0 and !focused) u.label(r.x + 10, mid, 14, .left, dim, hint) else u.label(r.x + 10, mid, 14, .left, white, shown[from..n]);
        if (focused and @mod(s.blink, 1.0) < 0.55) u.rect(.{ .x = r.x + 11 + u.textWidth(14, shown[from..n]), .y = r.y + 8, .w = 1.5, .h = r.h - 16 }, leaf);
        return focused and t.enter;
    }

    fn button(u: *Ui, r: Rect, label: []const u8, enabled: bool) bool {
        u.panel(r);
        if (enabled and u.hover(r)) u.slab(r, 1);
        u.label(r.x + r.w / 2, r.y + r.h / 2, 14, .center, if (enabled) leaf else dim, label);
        return enabled and u.button(r);
    }
    fn link(u: *Ui, x: f32, y: f32, label: []const u8) bool {
        const w = u.textWidth(13, label);
        const r: Rect = .{ .x = x - w - 6, .y = y - 11, .w = w + 12, .h = 22 };
        u.label(x, y, 13, .right, if (u.hover(r)) white else leaf, label);
        return u.button(r);
    }

    pub fn draw(s: *Screen, u: *Ui, o: *online.Online, t: *const Typing, dt: f32) Action {
        s.blink += dt;
        s.typed(t);
        o.view(&s.v);
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, rgba(style.ink, 0.55));
        u.shadowed(u.w / 2, 46, 34, .center, white, "大厅", .{});
        if (button(u, .{ .x = 28, .y = 24, .w = 96, .h = 36 }, "返回", true)) return .close;
        if (s.v.state == .signed_out) {
            s.signIn(u, o, t);
            return .none;
        }
        if (!s.v.lobby.ready) {
            u.label(u.w / 2, u.h / 2, 16, .center, dim, if (s.v.state == .lost) "连不上大厅，正在重试" else "正在进入大厅");
            if (button(u, .{ .x = u.w / 2 - 60, .y = u.h / 2 + 30, .w = 120, .h = 34 }, "退出登录", true)) o.send("logout", .{});
            return .none;
        }
        const left: Rect = .{ .x = u.w / 2 - 480, .y = 90, .w = 640, .h = 560 };
        const right: Rect = .{ .x = left.x + left.w + 20, .y = 90, .w = 300, .h = 560 };
        u.panel(left);
        u.panel(right);
        s.friends(u, o, right, t);
        s.failure(u, left.x + left.w / 2, left.y + left.h + 20);
        if (s.v.state == .lost) u.label(left.x + left.w, 74, 13, .right, honey, "连接断了，正在重连");
        const l = &s.v.lobby;
        if (l.invite.len > 0) {
            u.label(left.x + left.w / 2, left.y + 200, 22, .center, honey, "对局已就绪");
            if (button(u, .{ .x = left.x + 240, .y = left.y + 240, .w = 160, .h = 44 }, "进入对局", true)) return .enter_match;
        } else if (l.result != null) {
            s.result(u, o, left);
        } else if (l.room != null) {
            s.room(u, o, left);
        } else if (l.queue_since) |since| {
            s.queue(u, o, left, since);
        } else s.choose(u, o, left, t);
        return .none;
    }

    fn failure(s: *Screen, u: *Ui, x: f32, y: f32) void {
        const f = s.v.failure orelse return;
        u.label(x, y, 14, .center, bad, switch (f) {
            .offline => "连不上服务器",
            .refused, .version_mismatch => "服务器不认识这个请求，请更新客户端",
            .bad_request => "填写的内容不符合要求",
            .unauthorized => "邮箱或密码不对",
            .forbidden => "没有权限：密码不对，或邮箱还没验证",
            .not_found => "找不到，可能已经没有了",
            .conflict => "位置被占了，或者你已经在房间、队列或对局里",
            .rate_limited => "操作太频繁，稍等一会儿",
            .unavailable => "暂时没有可用的对局服务器",
        });
    }

    fn signIn(s: *Screen, u: *Ui, o: *online.Online, t: *const Typing) void {
        const r: Rect = .{ .x = u.w / 2 - 190, .y = 190, .w = 380, .h = 300 };
        u.panel(r);
        u.label(r.x + r.w / 2, r.y + 40, 20, .center, white, "登录");
        if (t.tab) s.focus = if (s.focus == .email) .password else .email;
        const a = s.input(u, .{ .x = r.x + 40, .y = r.y + 76, .w = 300, .h = 38 }, .email, "邮箱", t);
        const b = s.input(u, .{ .x = r.x + 40, .y = r.y + 126, .w = 300, .h = 38 }, .password, "密码", t);
        const full = s.str(.email).len > 2 and s.str(.password).len >= 10;
        const go = button(u, .{ .x = r.x + 40, .y = r.y + 184, .w = 300, .h = 40 }, if (s.v.busy) "正在登录" else "登录", full and !s.v.busy);
        if ((go or a or b) and full and !s.v.busy) {
            o.send("login", .{ .email = .{ .v = s.str(.email) }, .password = .{ .v = s.str(.password) }, .platform = .client });
            s.clear(.password);
        }
        u.label(r.x + r.w / 2, r.y + 256, 13, .center, dim, "没有账号？在官网注册");
        s.failure(u, r.x + r.w / 2, r.y + r.h + 24);
    }

    fn choose(s: *Screen, u: *Ui, o: *online.Online, r: Rect, t: *const Typing) void {
        const x = r.x + 36;
        u.label(x, r.y + 44, 20, .left, white, "排位");
        u.label(x, r.y + 74, 14, .left, dim, "十名玩家，按分数配成两队");
        if (button(u, .{ .x = x, .y = r.y + 94, .w = 160, .h = 40 }, "开始排队", !s.v.busy)) o.send("enqueue", .{});
        u.label(x, r.y + 190, 20, .left, white, "自定义房间");
        u.label(x, r.y + 220, 14, .left, dim, "空座由机器人补上");
        const y1 = r.y + 246;
        const a = s.input(u, .{ .x = x, .y = y1, .w = 240, .h = 38 }, .room_name, "房间名", t);
        const b = s.input(u, .{ .x = x + 252, .y = y1, .w = 190, .h = 38 }, .room_password, "密码，可不填", t);
        const named = s.str(.room_name).len > 0 and !s.v.busy;
        if ((button(u, .{ .x = x + 454, .y = y1, .w = 114, .h = 38 }, "开房间", named) or a or b) and named)
            o.send("createRoom", .{ .name = .{ .v = s.str(.room_name) }, .password = password(s.str(.room_password)) });
        const y2 = y1 + 52;
        const c = s.input(u, .{ .x = x, .y = y2, .w = 240, .h = 38 }, .join_code, "6 位房间码", t);
        const d = s.input(u, .{ .x = x + 252, .y = y2, .w = 190, .h = 38 }, .join_password, "密码，没有就不填", t);
        const coded = s.str(.join_code).len == 6 and !s.v.busy;
        if ((button(u, .{ .x = x + 454, .y = y2, .w = 114, .h = 38 }, "加入", coded) or c or d) and coded)
            o.send("joinRoom", .{ .code = .{ .v = s.str(.join_code) }, .password = password(s.str(.join_password)) });
        if (!s.v.lobby.verified) u.label(x, r.y + r.h - 40, 14, .left, honey, "邮箱还没验证：先点开验证邮件里的链接，再重新登录");
    }
    fn password(x: []const u8) ?api.RoomPassword {
        return if (x.len == 0) null else .{ .v = x };
    }

    fn queue(s: *Screen, u: *Ui, o: *online.Online, r: Rect, since: u53) void {
        const now: i64 = @intCast(@divTrunc(std.Io.Clock.real.now(o.io).nanoseconds, std.time.ns_per_ms));
        const secs: u64 = @intCast(@divTrunc(@max(0, now - @as(i64, since)), 1000));
        u.label(r.x + r.w / 2, r.y + 180, 18, .center, white, "正在找对手");
        u.print(r.x + r.w / 2, r.y + 230, 40, .center, honey, "{d}:{d:0>2}", .{ secs / 60, secs % 60 });
        if (button(u, .{ .x = r.x + 250, .y = r.y + 290, .w = 140, .h = 40 }, "不等了", !s.v.busy)) o.send("dequeue", .{});
    }

    fn room(s: *Screen, u: *Ui, o: *online.Online, r: Rect) void {
        const l = &s.v.lobby;
        const rm = &l.room.?;
        const hosting = rm.host.is(l.id.str());
        u.label(r.x + 36, r.y + 40, 20, .left, white, rm.name.str());
        u.print(r.x + r.w - 36, r.y + 40, 16, .right, honey, "房间码 {s}{s}", .{ rm.code.str(), if (rm.locked) " · 有密码" else "" });
        var mine: ?usize = null;
        var waiting: u32 = 0;
        for (rm.seat, 0..) |x, i| if (x.id.len > 0) {
            if (x.id.is(l.id.str())) mine = i else if (!rm.host.is(x.id.str()) and !x.ready) waiting += 1;
        };
        for (0..2) |team| {
            const x = r.x + 36 + @as(f32, @floatFromInt(team)) * 296;
            u.label(x, r.y + 84, 15, .left, rgba(style.team[team], 1), if (team == 0) "蓝方" else "红方");
            for (0..types.team_size) |slot| {
                const i = team * types.team_size + slot;
                const seat = &rm.seat[i];
                const b: Rect = .{ .x = x, .y = r.y + 104 + @as(f32, @floatFromInt(slot)) * 62, .w = 272, .h = 54 };
                u.round(b, 3, rgba(style.ui.slot, 0.8), rgba(style.ui.bark, if (mine == i) 1 else 0.5), 1);
                const mid = b.y + 27;
                if (seat.id.len == 0) {
                    u.label(b.x + 14, mid, 14, .left, dim, switch (seat.kind) {
                        .open => "空座",
                        .closed => "已关",
                        else => "机器人",
                    });
                    if (seat.kind == .open and !s.v.busy and link(u, b.x + b.w - 12, mid, "坐这里"))
                        o.send("takeSeat", .{ .team = @intCast(team), .slot = @intCast(slot), .hero = .warden, .ready = false });
                    continue;
                }
                u.label(b.x + 14, b.y + 18, 15, .left, white, seat.name.str());
                u.label(b.x + 14, b.y + 38, 12, .left, dim, if (rm.host.is(seat.id.str())) "房主" else if (seat.ready) "已准备" else "没准备");
                u.label(b.x + 110, b.y + 38, 12, .left, dim, data.hero(seat.hero).name);
                if (hosting and mine != i and !s.v.busy and link(u, b.x + b.w - 12, mid, "请出"))
                    o.send("arrangeSeat", .{ .team = @intCast(team), .slot = @intCast(slot), .kind = .open });
            }
        }
        const y = r.y + 446;
        if (hosting) {
            var buf: [48]u8 = undefined;
            const label = if (waiting == 0) "开始" else std.fmt.bufPrint(&buf, "还有 {d} 人没准备", .{waiting}) catch "等待";
            if (button(u, .{ .x = r.x + 36, .y = y, .w = 200, .h = 42 }, label, waiting == 0 and !s.v.busy)) o.send("startRoom", .{});
        } else if (mine) |i| {
            if (button(u, .{ .x = r.x + 36, .y = y, .w = 200, .h = 42 }, if (rm.seat[i].ready) "取消准备" else "准备", !s.v.busy))
                o.send("takeSeat", .{ .team = @intCast(i / types.team_size), .slot = @intCast(i % types.team_size), .hero = rm.seat[i].hero, .ready = !rm.seat[i].ready });
        }
        if (button(u, .{ .x = r.x + 252, .y = y, .w = 120, .h = 42 }, "离开", !s.v.busy)) o.send("leaveRoom", .{});
    }

    fn result(s: *Screen, u: *Ui, o: *online.Online, r: Rect) void {
        const l = &s.v.lobby;
        const x = &l.result.?;
        var mine: ?*const online.Player = null;
        for (x.players[0..x.n]) |*p| if (p.id.is(l.id.str())) {
            mine = p;
        };
        const won = if (mine) |m| x.winner == m.team else false;
        u.label(r.x + r.w / 2, r.y + 60, 30, .center, if (!x.finished) dim else if (won) honey else white, if (!x.finished) "对局中止，不计分" else if (won) "胜利" else "落败");
        if (mine) |m| if (x.ranked and x.finished) u.print(r.x + r.w / 2, r.y + 98, 16, .center, if (m.delta >= 0) rgba(style.ui.good, 1) else bad, "{s}{d} 分", .{ if (m.delta > 0) "+" else "", m.delta });
        for (x.players[0..x.n], 0..) |*p, i| {
            const y = r.y + 140 + @as(f32, @floatFromInt(i)) * 32;
            u.label(r.x + 60, y, 14, .left, rgba(style.team[p.team & 1], 1), if (p.team == 0) "蓝方" else "红方");
            u.label(r.x + 130, y, 14, .left, white, p.name.str());
            u.print(r.x + 340, y, 14, .left, white, "{d} / {d} / {d}", .{ p.kills, p.deaths, p.assists });
            u.print(r.x + 470, y, 14, .left, dim, "补刀 {d}", .{p.cs});
        }
        if (button(u, .{ .x = r.x + 250, .y = r.y + r.h - 70, .w = 140, .h = 42 }, "好", true)) o.dismissResult();
    }

    fn friends(s: *Screen, u: *Ui, o: *online.Online, r: Rect, t: *const Typing) void {
        const l = &s.v.lobby;
        u.label(r.x + 20, r.y + 32, 17, .left, white, l.name.str());
        var rank_buf: [48]u8 = undefined;
        u.label(r.x + 20, r.y + 56, 13, .left, dim, rankText(&rank_buf, l.rank));
        if (link(u, r.x + r.w - 20, r.y + 32, "退出")) o.send("logout", .{});
        const enter = s.input(u, .{ .x = r.x + 20, .y = r.y + 80, .w = 190, .h = 34 }, .friend, "好友的名字", t);
        const named = s.str(.friend).len > 1 and !s.v.busy;
        if ((button(u, .{ .x = r.x + 218, .y = r.y + 80, .w = 62, .h = 34 }, "加", named) or enter) and named) {
            o.send("friendRequest", .{ .name = .{ .v = s.str(.friend) } });
            s.clear(.friend);
        }
        const rows = 9;
        s.scroll = @min(s.scroll, l.friends_n -| rows);
        var order: [online.max_friends]u16 = undefined;
        for (order[0..l.friends_n], 0..) |*x, i| x.* = @intCast(i);
        std.mem.sort(u16, order[0..l.friends_n], l, before);
        if (l.friends_n == 0) u.label(r.x + 20, r.y + 146, 13, .left, dim, "还没有好友");
        for (order[0..l.friends_n][s.scroll..], 0..) |k, row| {
            if (row == rows) break;
            const f = &l.friends[k];
            const y = r.y + 146 + @as(f32, @floatFromInt(row)) * 42;
            u.label(r.x + 20, y - 7, 14, .left, if (f.presence == .offline and f.state == .accepted) dim else white, f.name.str());
            u.label(r.x + 20, y + 11, 12, .left, dim, switch (f.state) {
                .incoming => "想加你",
                .outgoing => "等对方同意",
                .blocked => "已屏蔽",
                .accepted => switch (f.presence) {
                    .offline => "离线",
                    .online => "在线",
                    .in_room => "在房间",
                    .in_queue => "排队中",
                    .in_match => "对局中",
                },
            });
            if (s.v.busy) continue;
            if (link(u, r.x + r.w - 20, y, if (f.state == .incoming) "不要" else "删")) o.send("friendRemove", .{ .id = .{ .v = f.id.str() } });
            if (f.state == .incoming and link(u, r.x + r.w - 66, y, "同意")) o.send("friendAccept", .{ .id = .{ .v = f.id.str() } });
        }
        if (l.friends_n > rows) {
            if (s.scroll > 0 and link(u, r.x + r.w - 80, r.y + r.h - 22, "上一页")) s.scroll -|= rows;
            if (s.scroll + rows < l.friends_n and link(u, r.x + r.w - 20, r.y + r.h - 22, "下一页")) s.scroll += rows;
        }
    }
    fn before(l: *const online.Lobby, a: u16, b: u16) bool {
        const x = &l.friends[a];
        const y = &l.friends[b];
        const ka = key(x);
        const kb = key(y);
        return if (ka != kb) ka < kb else std.mem.lessThan(u8, x.name.str(), y.name.str());
    }
    fn key(f: *const online.Friend) u8 {
        return switch (f.state) {
            .incoming => 0,
            .accepted => if (f.presence == .offline) 2 else 1,
            .outgoing => 3,
            .blocked => 4,
        };
    }
};

pub fn rankText(buf: []u8, r: api.Rank) []const u8 {
    if (r.placements_left > 0) return std.fmt.bufPrint(buf, "定级还差 {d} 局", .{r.placements_left}) catch "";
    const tier = switch (r.tier) {
        .clay => "陶",
        .biscuit => "坯",
        .glaze => "釉",
        .kiln => "窑",
        .crackle => "裂",
        .kintsugi => "金缮",
        .moon => "月",
    };
    return std.fmt.bufPrint(buf, "{s} {d} · {d} 分", .{ tier, r.division, r.points }) catch "";
}

test "fields: limits, case and whole characters" {
    var s: Screen = .{};
    s.focus = .join_code;
    s.typed(&.{ .paste = "abc2def9" });
    try std.testing.expectEqualStrings("ABC2DE", s.str(.join_code));
    s.focus = .friend;
    s.typed(&.{ .paste = "磐石\n" });
    s.typed(&.{ .backspace = true });
    try std.testing.expectEqualStrings("磐", s.str(.friend));
}

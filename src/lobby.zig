const std = @import("std");
const ui_mod = @import("ui.zig");
const style = @import("style.zig");
const online = @import("online.zig");
const api = @import("net/api.zig");
const types = @import("sim/types.zig");
const data = @import("sim/data.zig");
const button = @import("menu.zig").button;
const Ui = ui_mod.Ui;
const Rect = ui_mod.Rect;
const rgba = ui_mod.rgba;

const white = rgba(style.ui.text, 1);
const dim = rgba(style.ui.dim, 1);
const leaf = rgba(style.ui.sprout, 1);
const honey = rgba(style.ui.honey, 1);
const bad = rgba(style.ui.bad, 1);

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

pub const Action = enum { none, close, enter_match, copy, paste, website };

pub const Screen = struct {
    text: [std.enums.values(Field).len]online.Text(128) = @splat(.{}),
    focus: ?Field = null,
    scroll: usize = 0,
    page: usize = 0,
    making: bool = false,
    hidden: bool = false,
    copied: f32 = 0,
    code: online.Text(6) = .{},
    todo: Action = .none,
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

    fn link(u: *Ui, x: f32, y: f32, label: []const u8) bool {
        const w = u.textWidth(13, label);
        const r: Rect = .{ .x = x - w - 6, .y = y - 11, .w = w + 12, .h = 22 };
        u.label(x, y, 13, .right, if (u.hover(r)) white else leaf, label);
        return u.button(r);
    }

    pub fn sanitizeFocus(s: *Screen) void {
        const f = s.focus orelse return;
        if (s.v.state == .signed_out) {
            if (f != .email and f != .password) s.focus = null;
            return;
        }
        const l = &s.v.lobby;
        if (!l.ready) {
            s.focus = null;
            return;
        }
        const keep = if (l.invite.len > 0 or l.result != null or l.room != null or l.queue_since != null)
            f == .friend
        else if (s.making)
            f == .room_name or f == .room_password or f == .friend
        else
            f == .join_code or f == .join_password or f == .friend;
        if (!keep) s.focus = null;
    }

    pub fn draw(s: *Screen, u: *Ui, o: *online.Online, t: *const Typing, dt: f32) Action {
        s.blink += dt;
        s.copied = @max(0, s.copied - dt);
        s.todo = .none;
        o.view(&s.v);
        s.sanitizeFocus();
        s.typed(t);
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, rgba(style.ink, 0.55));
        u.shadowed(u.w / 2, 46 + u.safe_top, 34, .center, white, "大厅", .{});
        if (button(u, .{ .x = 28 + u.safe_left, .y = 24 + u.safe_top, .w = 96, .h = 36 }, "返回", true)) {
            s.focus = null;
            return .close;
        }
        if (s.v.state == .signed_out) {
            s.signIn(u, o, t);
            return s.todo;
        }
        if (!s.v.lobby.ready) {
            u.label(u.w / 2, u.h / 2, 16, .center, dim, if (s.v.state == .lost) "连不上大厅，正在重试" else "正在进入大厅");
            if (button(u, .{ .x = u.w / 2 - 60, .y = u.h / 2 + 30, .w = 120, .h = 34 }, "退出登录", true)) {
                s.focus = null;
                o.send("logout", .{});
            }
            return .none;
        }
        const pad = 20;
        const avail = @max(620, u.w - u.safe_left - u.safe_right - 40);
        const lw = @min(640, (avail - pad) * 640 / 940);
        const rw = @min(300, avail - pad - lw);
        const x0 = u.safe_left + (u.w - u.safe_left - u.safe_right - (lw + pad + rw)) * 0.5;
        const top_y = 90 + u.safe_top;
        const pan_h = @min(560, u.h - top_y - 30 - u.safe_bottom);
        const left: Rect = .{ .x = x0, .y = top_y, .w = lw, .h = pan_h };
        const right: Rect = .{ .x = left.x + left.w + pad, .y = top_y, .w = rw, .h = pan_h };
        u.panel(left);
        u.panel(right);
        s.friends(u, o, right, t);
        s.failure(u, left.x + left.w / 2, left.y + left.h + 20);
        if (s.v.state == .lost) u.label(left.x + left.w, 74, 13, .right, honey, "连接断了，正在重连");
        const l = &s.v.lobby;
        if (l.invite.len > 0) {
            u.label(left.x + left.w / 2, left.y + 200, 22, .center, honey, "对局已就绪");
            if (button(u, .{ .x = left.x + 240, .y = left.y + 240, .w = 160, .h = 44 }, "进入对局", true)) return .enter_match;
            u.label(left.x + left.w / 2, left.y + 322, 13, .center, dim, "不想打了可以放弃，机器人会替你打完；排位照样算分");
            if (button(u, .{ .x = left.x + 240, .y = left.y + 344, .w = 160, .h = 36 }, "放弃这局", !s.v.busy)) o.send("leaveMatch", .{});
        } else if (l.result != null) {
            s.result(u, o, left);
        } else if (l.room != null) {
            s.room(u, o, left);
        } else if (l.queue_since) |since| {
            s.queue(u, o, left, since);
        } else if (s.making) {
            s.make(u, o, left, t);
        } else s.choose(u, o, left, t);
        return s.todo;
    }

    pub fn pasteCode(s: *Screen, o: *online.Online, text: []const u8) bool {
        const code = codeIn(text) orelse return false;
        s.text[@intFromEnum(Field.join_code)] = .of(&code);
        o.send("joinRoom", .{ .code = .{ .v = &code }, .password = password(s.str(.join_password)) });
        return true;
    }
    pub fn codeIn(text: []const u8) ?[6]u8 {
        const x = std.mem.trim(u8, text, " \t\r\n");
        if (x.len != 6) return null;
        var out: [6]u8 = undefined;
        for (x, &out) |c, *d| {
            d.* = std.ascii.toUpper(c);
            if (std.mem.indexOfScalar(u8, "ABCDEFGHJKLMNPQRSTUVWXYZ23456789", d.*) == null) return null;
        }
        return out;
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
        u.label(r.x + r.w / 2 - 20, r.y + 260, 13, .center, dim, "大厅要登录才能看房间。没有账号？");
        if (link(u, r.x + r.w - 40, r.y + 260, "去注册")) s.todo = .website;
        s.failure(u, r.x + r.w / 2, r.y + r.h + 24);
    }

    fn choose(s: *Screen, u: *Ui, o: *online.Online, r: Rect, t: *const Typing) void {
        const x = r.x + 28;
        const free = !s.v.busy and s.v.lobby.verified;
        u.label(x, r.y + 38, 20, .left, white, "房间");
        u.print(x + 56, r.y + 39, 13, .left, dim, "{d} 个在等人", .{s.v.rooms_n});
        if (button(u, .{ .x = r.x + r.w - 298, .y = r.y + 18, .w = 130, .h = 40 }, "创建房间", free)) {
            s.making = true;
            s.hidden = false;
            var buf: [96]u8 = undefined;
            s.text[@intFromEnum(Field.room_name)] = .of(std.fmt.bufPrint(&buf, "{s}的房间", .{s.v.lobby.name.str()}) catch "");
            s.focus = .room_name;
        }
        if (button(u, .{ .x = r.x + r.w - 158, .y = r.y + 18, .w = 130, .h = 40 }, "排位", free)) {
            s.focus = null;
            o.send("enqueue", .{});
        }
        const rows = 7;
        if (s.page * rows >= s.v.rooms_n) s.page = 0;
        const from = s.page * rows;
        for (s.v.rooms[from..s.v.rooms_n], 0..) |*m, i| {
            if (i == rows) break;
            const b: Rect = .{ .x = x, .y = r.y + 74 + @as(f32, @floatFromInt(i)) * 50, .w = r.w - 56, .h = 44 };
            u.slot(b);
            const mid = b.y + 22;
            u.label(b.x + 14, mid - 8, 15, .left, white, m.name.str());
            u.print(b.x + 14, mid + 11, 12, .left, dim, "房主 {s}", .{m.host.str()});
            if (m.locked) u.label(b.x + 318, mid, 13, .center, honey, "有密码");
            u.print(b.x + 420, mid - 8, 14, .center, white, "{d} / {d} 人", .{ m.players, m.seats });
            if (m.bots > 0) u.print(b.x + 420, mid + 11, 12, .center, dim, "人机 {d}", .{m.bots});
            const full = m.players + m.bots >= m.seats;
            if (button(u, .{ .x = b.x + b.w - 94, .y = b.y + 6, .w = 86, .h = 32 }, if (full) "满了" else "加入", free and !full)) {
                if (m.locked) {
                    s.text[@intFromEnum(Field.join_code)] = .of(m.code.str());
                    s.focus = .join_password;
                } else {
                    s.focus = null;
                    o.send("joinRoom", .{ .code = .{ .v = m.code.str() }, .password = null });
                }
            }
        }
        if (s.v.rooms_n == 0) {
            u.label(r.x + r.w / 2, r.y + 210, 16, .center, dim, "现在没有公开的房间");
            u.label(r.x + r.w / 2, r.y + 240, 13, .center, dim, "开一个等朋友来，或在下面输入邀请码");
        }
        if (s.v.rooms_n > rows) {
            u.print(r.x + r.w / 2, r.y + 436, 12, .center, dim, "第 {d} 页", .{s.page + 1});
            if (s.page > 0 and link(u, r.x + r.w / 2 - 50, r.y + 436, "上一页")) s.page -= 1;
            if (from + rows < s.v.rooms_n and link(u, r.x + r.w / 2 + 100, r.y + 436, "下一页")) s.page += 1;
        }
        const y = r.y + 462;
        u.label(x, y, 14, .left, dim, "用邀请码加入（私有房间只能这样进）");
        const c = s.input(u, .{ .x = x, .y = y + 18, .w = 150, .h = 38 }, .join_code, "6 位邀请码", t);
        const d = s.input(u, .{ .x = x + 160, .y = y + 18, .w = 160, .h = 38 }, .join_password, "密码，没有不填", t);
        const coded = s.str(.join_code).len == 6 and free;
        if ((button(u, .{ .x = x + 330, .y = y + 18, .w = 90, .h = 38 }, "加入", coded) or c or d) and coded)
            o.send("joinRoom", .{ .code = .{ .v = s.str(.join_code) }, .password = password(s.str(.join_password)) });
        if (button(u, .{ .x = x + 430, .y = y + 18, .w = 154, .h = 38 }, "粘贴邀请码", free)) s.todo = .paste;
        if (!s.v.lobby.verified) u.label(x, r.y + r.h - 18, 13, .left, honey, "邮箱还没验证：先点开验证邮件里的链接，再重新登录");
    }

    fn make(s: *Screen, u: *Ui, o: *online.Online, r: Rect, t: *const Typing) void {
        const x = r.x + 120;
        u.label(r.x + r.w / 2, r.y + 60, 22, .center, white, "创建房间");
        u.label(x, r.y + 114, 14, .left, dim, "房间名");
        const a = s.input(u, .{ .x = x, .y = r.y + 130, .w = 400, .h = 40 }, .room_name, "房间名", t);
        u.label(x, r.y + 200, 14, .left, dim, "谁能看见");
        for ([_][]const u8{ "公开", "私有" }, 0..) |text, i| {
            const b: Rect = .{ .x = x + @as(f32, @floatFromInt(i)) * 204, .y = r.y + 216, .w = 196, .h = 42 };
            if (button(u, b, text, true)) s.hidden = i == 1;
            if (s.hidden == (i == 1)) u.round(b, 3, @splat(0), leaf, 2);
        }
        u.label(x, r.y + 276, 13, .left, dim, if (s.hidden) "不进房间列表，只有拿到邀请码的人能进" else "出现在大厅的房间列表里，谁都能加入");
        u.label(x, r.y + 318, 14, .left, dim, "密码（可不填）");
        const b = s.input(u, .{ .x = x, .y = r.y + 334, .w = 400, .h = 40 }, .room_password, "密码", t);
        if (t.tab) s.focus = if (s.focus == .room_name) .room_password else .room_name;
        const named = s.str(.room_name).len > 0 and !s.v.busy;
        if ((button(u, .{ .x = x, .y = r.y + 410, .w = 256, .h = 44 }, "创建", named) or a or b) and named) {
            o.send("createRoom", .{ .name = .{ .v = s.str(.room_name) }, .password = password(s.str(.room_password)), .hidden = s.hidden });
            s.making = false;
            s.focus = null;
        }
        if (button(u, .{ .x = x + 268, .y = r.y + 410, .w = 132, .h = 44 }, "取消", true)) {
            s.making = false;
            s.focus = null;
        }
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
        u.print(r.x + 36, r.y + 66, 12, .left, dim, "{s}{s}", .{ if (rm.hidden) "私有" else "公开", if (rm.locked) " · 有密码" else "" });
        u.print(r.x + r.w - 178, r.y + 44, 22, .right, honey, "{s}", .{rm.code.str()});
        if (button(u, .{ .x = r.x + r.w - 164, .y = r.y + 26, .w = 128, .h = 36 }, if (s.copied > 0) "已复制" else "复制邀请码", true)) {
            s.code = rm.code;
            s.copied = 2;
            s.todo = .copy;
        }
        var mine: ?usize = null;
        var waiting: u32 = 0;
        for (rm.seat, 0..) |x, i| if (x.id.len > 0) {
            if (x.id.is(l.id.str())) mine = i else if (!rm.host.is(x.id.str()) and !x.ready) waiting += 1;
        };
        for (0..2) |team| {
            const x = r.x + 36 + @as(f32, @floatFromInt(team)) * 296;
            u.label(x, r.y + 94, 15, .left, rgba(style.team[team], 1), if (team == 0) "蓝方" else "红方");
            for (0..types.team_size) |slot| {
                const i = team * types.team_size + slot;
                const seat = &rm.seat[i];
                const b: Rect = .{ .x = x, .y = r.y + 112 + @as(f32, @floatFromInt(slot)) * 62, .w = 272, .h = 54 };
                u.round(b, 3, rgba(style.ui.slot, 0.8), rgba(style.ui.bark, if (mine == i) 1 else 0.5), 1);
                const mid = b.y + 27;
                if (seat.id.len == 0) {
                    u.label(b.x + 14, mid, 14, .left, dim, switch (seat.kind) {
                        .open => "空座",
                        .closed => "已关",
                        else => "机器人",
                    });
                    if (s.v.busy) continue;
                    var right = b.x + b.w - 12;
                    if (hosting) {
                        const to: api.SeatKind = if (seat.kind == .open) .bot else .open;
                        if (link(u, right, mid, if (seat.kind == .open) "加人机" else if (seat.kind == .bot) "移除" else "打开"))
                            o.send("arrangeSeat", .{ .team = @intCast(team), .slot = @intCast(slot), .kind = to });
                        right -= 62;
                        if (seat.kind == .open and link(u, right, mid, "关闭"))
                            o.send("arrangeSeat", .{ .team = @intCast(team), .slot = @intCast(slot), .kind = .closed });
                        right -= 48;
                    }
                    if (seat.kind == .open and link(u, right, mid, "坐这里"))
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
        const y = r.y + 440;
        if (hosting) {
            var buf: [48]u8 = undefined;
            const label = if (waiting == 0) "开始" else std.fmt.bufPrint(&buf, "还有 {d} 人没准备", .{waiting}) catch "等待";
            if (button(u, .{ .x = r.x + 36, .y = y, .w = 200, .h = 42 }, label, waiting == 0 and !s.v.busy)) o.send("startRoom", .{});
        } else if (mine) |i| {
            if (button(u, .{ .x = r.x + 36, .y = y, .w = 200, .h = 42 }, if (rm.seat[i].ready) "取消准备" else "准备", !s.v.busy))
                o.send("takeSeat", .{ .team = @intCast(i / types.team_size), .slot = @intCast(i % types.team_size), .hero = rm.seat[i].hero, .ready = !rm.seat[i].ready });
        }
        if (button(u, .{ .x = r.x + r.w - 136, .y = y, .w = 100, .h = 42 }, "离开", !s.v.busy)) o.send("leaveRoom", .{});
        if (!hosting) return;
        var open: u32 = 0;
        var bots: u32 = 0;
        for (rm.seat) |x| if (x.id.len == 0) {
            open += @intFromBool(x.kind == .open);
            bots += @intFromBool(x.kind == .bot);
        };
        if (button(u, .{ .x = r.x + 252, .y = y, .w = 116, .h = 42 }, "补满人机", open > 0 and !s.v.busy)) arrangeAll(o, rm, .open, .bot);
        if (button(u, .{ .x = r.x + 376, .y = y, .w = 116, .h = 42 }, "清空人机", bots > 0 and !s.v.busy)) arrangeAll(o, rm, .bot, .open);
        u.label(r.x + 36, y + 62, 12, .left, dim, "空座开局后就空着；要人机就自己加");
    }

    fn arrangeAll(o: *online.Online, rm: *const online.Room, from: api.SeatKind, to: api.SeatKind) void {
        for (rm.seat, 0..) |x, i| if (x.id.len == 0 and x.kind == from)
            o.send("arrangeSeat", .{ .team = @intCast(i / types.team_size), .slot = @intCast(i % types.team_size), .kind = to });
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
        if (link(u, r.x + r.w - 20, r.y + 32, "退出")) {
            s.focus = null;
            o.send("logout", .{});
        }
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
        .iron => "黑铁",
        .bronze => "黄铜",
        .silver => "白银",
        .gold => "黄金",
        .platinum => "铂金",
        .emerald => "翡翠",
        .diamond => "钻石",
        .master => "大师",
        .grandmaster => "宗师",
        .challenger => "王者",
    };
    const apex = r.tier == .master or r.tier == .grandmaster or r.tier == .challenger;
    if (apex) return std.fmt.bufPrint(buf, "{s} · {d} 分", .{ tier, r.points }) catch "";
    return std.fmt.bufPrint(buf, "{s} {d} · {d} 分", .{ tier, r.division, r.points }) catch "";
}

test "room codes: six letters of the code alphabet, whatever the case" {
    try std.testing.expectEqualStrings("ABC2DE", &Screen.codeIn(" abc2de\n").?);
    for ([_][]const u8{ "", "ABC2D", "ABC2DEF", "ABC1DE", "moon://1.2.3.4:5/ABCD" }) |x| try std.testing.expect(Screen.codeIn(x) == null);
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

test "lobby: stale focus clears across login, queue, and match transitions" {
    var s: Screen = .{};
    s.v = .{ .lobby = .{}, .state = .signed_out, .failure = null, .busy = false, .rooms = undefined, .rooms_n = 0 };
    s.focus = .email;
    s.sanitizeFocus();
    try std.testing.expectEqual(@as(?Field, .email), s.focus);

    s.v.state = .live;
    s.v.lobby.ready = true;
    s.sanitizeFocus();
    try std.testing.expectEqual(@as(?Field, null), s.focus);

    s.focus = .join_code;
    s.v.lobby.queue_since = 1;
    s.sanitizeFocus();
    try std.testing.expectEqual(@as(?Field, null), s.focus);
    s.focus = .friend;
    s.sanitizeFocus();
    try std.testing.expectEqual(@as(?Field, .friend), s.focus);
}

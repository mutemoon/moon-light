//! In-game and front-menu player feedback modal: submits to the control plane or appends locally to feedback_log.txt.
const std = @import("std");
const ui = @import("ui.zig");
const style = @import("style.zig");
const api = @import("net/api.zig");
const online_mod = @import("online.zig");
const lobby_mod = @import("lobby.zig");
const update_mod = @import("update.zig");

const Ui = ui.Ui;
const Rect = ui.Rect;
const rgba = ui.rgba;

const white = rgba(style.ui.text, 1);
const dim = rgba(style.ui.dim, 1);
const leaf = rgba(style.ui.sprout, 1);
const honey = rgba(style.ui.honey, 1);
const bad = rgba(style.ui.bad, 1);
const rim_lo = rgba(style.ui.bark, 1);

const log_file = "feedback_log.txt";
const max_msg_bytes = 400;
const max_contact_bytes = 64;

pub const Context = struct {
    build: u32 = 0,
    mode: []const u8 = "home",
    hero: []const u8 = "",
    match_s: u32 = 0,
};

const CategorySpec = struct { kind: api.FeedbackCategory, label: []const u8 };
const categories = [_]CategorySpec{
    .{ .kind = .bug, .label = "Bug 缺陷" },
    .{ .kind = .balance, .label = "英雄平衡" },
    .{ .kind = .feel, .label = "操作手感" },
    .{ .kind = .idea, .label = "功能建议" },
};

const LineSpan = struct { start: usize, end: usize };

pub const Panel = struct {
    open: bool = false,
    category: api.FeedbackCategory = .bug,
    focus: enum { message, contact } = .message,
    msg: online_mod.Text(max_msg_bytes) = .{},
    contact: online_mod.Text(max_contact_bytes) = .{},
    state: enum { idle, sending, sent_online, saved_local, failed } = .idle,
    note: [96]u8 = undefined,
    note_len: usize = 0,
    last_seq: u32 = 0,
    blink: f32 = 0,
    pending_backup: bool = false,

    pub fn toggle(p: *Panel) void {
        if (p.open) {
            p.close();
        } else {
            p.open = true;
            p.focus = .message;
            p.blink = 0;
            if (p.state == .failed) {
                p.state = .idle;
                p.note_len = 0;
            }
        }
    }

    pub fn close(p: *Panel) void {
        p.open = false;
    }

    fn setNote(p: *Panel, s: []const u8) void {
        const n = @min(s.len, p.note.len);
        @memcpy(p.note[0..n], s[0..n]);
        p.note_len = n;
    }

    fn noteStr(p: *const Panel) []const u8 {
        return p.note[0..p.note_len];
    }

    /// Appends UTF-8 typing/paste input into the focused buffer while filtering invalid control chars.
    pub fn applyTyping(p: *Panel, t: *const lobby_mod.Typing) void {
        if (t.tab) p.focus = if (p.focus == .message) .contact else .message;
        const allow_nl = p.focus == .message;
        for (t.chars[0..t.n]) |cp| p.pushCodepoint(cp, allow_nl);
        if (allow_nl and t.enter) p.pushCodepoint('\n', true);
        if (t.paste.len > 0) p.pushPaste(t.paste, allow_nl);
        if (t.backspace) p.backspace();
    }

    fn pushPaste(p: *Panel, raw: []const u8, allow_nl: bool) void {
        const view = std.unicode.Utf8View.init(raw) catch return;
        var it = view.iterator();
        var prev_cr = false;
        while (it.nextCodepoint()) |cp| {
            if (cp == '\r') {
                if (allow_nl) p.pushCodepoint('\n', true);
                prev_cr = true;
                continue;
            }
            if (cp == '\n' and prev_cr) {
                prev_cr = false;
                continue;
            }
            prev_cr = false;
            p.pushCodepoint(cp, allow_nl);
        }
    }

    fn pushCodepoint(p: *Panel, cp: u21, allow_nl: bool) void {
        if (cp == '\n') {
            if (!allow_nl) return;
        } else if (cp < 32 or cp == 127) {
            return;
        }
        var enc: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(cp, &enc) catch return;
        switch (p.focus) {
            .message => appendBytes(&p.msg.buf, &p.msg.len, max_msg_bytes, enc[0..n]),
            .contact => appendBytes(&p.contact.buf, &p.contact.len, max_contact_bytes, enc[0..n]),
        }
    }

    fn backspace(p: *Panel) void {
        switch (p.focus) {
            .message => popCodepoint(&p.msg.buf, &p.msg.len),
            .contact => popCodepoint(&p.contact.buf, &p.contact.len),
        }
    }

    fn clearDraft(p: *Panel) void {
        p.msg = .{};
        p.state = .idle;
        p.note_len = 0;
        p.pending_backup = false;
    }

    pub fn draw(p: *Panel, u: *Ui, io: std.Io, online: ?*online_mod.Online, typing: *const lobby_mod.Typing, ctx: Context, dt: f32) void {
        if (!p.open) return;
        p.blink += dt;
        p.applyTyping(typing);
        p.syncOnline(io, online, ctx);

        u.captured = true;
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, rgba(style.ink, 0.65));
        const r: Rect = .{ .x = u.w / 2 - 270, .y = u.h / 2 - 230, .w = 540, .h = 460 };
        u.panel(r);

        u.label(r.x + 22, r.y + 26, 20, .left, leaf, "意见反馈");
        const close_r: Rect = .{ .x = r.x + r.w - 38, .y = r.y + 12, .w = 26, .h = 26 };
        u.slot(close_r);
        u.label(close_r.x + 13, close_r.y + 13, 16, .center, white, "×");
        if (u.button(close_r)) {
            p.close();
            return;
        }

        // Category pills
        for (categories, 0..) |cat, i| {
            const cr: Rect = .{ .x = r.x + 22 + @as(f32, @floatFromInt(i)) * 126, .y = r.y + 54, .w = 118, .h = 28 };
            const sel = p.category == cat.kind;
            u.round(cr, 3, if (sel) rgba(style.ui.moss, 0.85) else rgba(style.ui.slot, 0.9), if (sel) leaf else rim_lo, 1.2);
            u.label(cr.x + cr.w / 2, cr.y + 14, 13, .center, if (sel) leaf else dim, cat.label);
            if (u.button(cr)) p.category = cat.kind;
        }

        // Multiline message input
        const msg_r: Rect = .{ .x = r.x + 22, .y = r.y + 92, .w = r.w - 44, .h = 160 };
        const msg_focused = p.focus == .message;
        u.round(msg_r, 3, rgba(style.ui.slot, 0.95), if (msg_focused) leaf else rim_lo, 1.1);
        if (u.button(msg_r)) p.focus = .message;
        drawMultiline(u, msg_r, p.msg.str(), msg_focused, p.blink);
        u.print(msg_r.x + msg_r.w - 10, msg_r.y + msg_r.h - 13, 11, .right, dim, "{d}/{d}", .{ p.msg.len, max_msg_bytes });

        // Contact input (optional)
        const ct_r: Rect = .{ .x = r.x + 22, .y = r.y + 264, .w = r.w - 44, .h = 34 };
        const ct_focused = p.focus == .contact;
        u.round(ct_r, 3, rgba(style.ui.slot, 0.95), if (ct_focused) leaf else rim_lo, 1.1);
        if (u.button(ct_r)) p.focus = .contact;
        drawSingleLine(u, ct_r, p.contact.str(), "联系方式（选填，邮箱 / QQ / 微信）", ct_focused, p.blink);

        var ctx_buf: [160]u8 = undefined;
        const ctx_str = formatContext(&ctx_buf, ctx);
        u.print(r.x + 22, r.y + 316, 12, .left, dim, "附带环境：{s}", .{ctx_str});

        if (p.note_len > 0) {
            const col = switch (p.state) {
                .sent_online => leaf,
                .saved_local, .sending => honey,
                else => bad,
            };
            u.label(r.x + 22, r.y + 346, 13, .left, col, p.noteStr());
        } else {
            u.label(r.x + 22, r.y + 346, 12, .left, dim, if (online != null) "提交后将直达反馈库；断网时自动本地保存" else "当前离线：提交后将保存至本地 feedback_log.txt");
        }

        const clr_r: Rect = .{ .x = r.x + 22, .y = r.y + r.h - 50, .w = 112, .h = 36 };
        u.round(clr_r, 3, rgba(style.ui.slot, 0.9), rim_lo, 1);
        u.label(clr_r.x + clr_r.w / 2, clr_r.y + 18, 13, .center, dim, "清空");
        if (u.button(clr_r) and p.state != .sending) p.clearDraft();

        const valid = trimmedCodepoints(p.msg.str()) >= 4;
        const can_send = valid and p.state != .sending;
        const sub_r: Rect = .{ .x = r.x + r.w - 166, .y = r.y + r.h - 50, .w = 144, .h = 36 };
        u.round(sub_r, 3, if (can_send) rgba(style.ui.moss, 0.85) else rgba(style.ui.slot, 0.6), if (can_send) leaf else rim_lo, 1.2);
        u.label(sub_r.x + sub_r.w / 2, sub_r.y + 18, 14, .center, if (can_send) leaf else dim, if (p.state == .sending) "提交中..." else "提交反馈");
        if (can_send and u.button(sub_r)) p.submit(io, online, ctx_str);
    }

    fn submit(p: *Panel, io: std.Io, online: ?*online_mod.Online, ctx_str: []const u8) void {
        const msg = p.msg.str();
        const ct = std.mem.trim(u8, p.contact.str(), " \t\r\n");
        if (online) |o| {
            p.last_seq = o.feedbackStatus().seq;
            p.state = .sending;
            p.pending_backup = true;
            p.setNote("正在提交到服务器...");
            o.send("feedback", .{
                .category = p.category,
                .message = .{ .v = msg },
                .contact = if (ct.len > 0) .{ .v = ct } else null,
                .context = .{ .v = ctx_str },
            });
            return;
        }
        p.saveLocally(io, ctx_str, "离线模式，已保存至 feedback_log.txt");
    }

    fn syncOnline(p: *Panel, io: std.Io, online: ?*online_mod.Online, ctx: Context) void {
        if (p.state != .sending) return;
        const o = online orelse return;
        const st = o.feedbackStatus();
        if (st.seq == p.last_seq) return;
        p.last_seq = st.seq;
        if (st.ok) {
            p.pending_backup = false;
            p.state = .sent_online;
            p.msg = .{};
            p.setNote("已提交，感谢反馈！");
            return;
        }
        if (st.err) |e| switch (e) {
            .offline, .unavailable, .refused => if (p.pending_backup) {
                var ctx_buf: [160]u8 = undefined;
                p.saveLocally(io, formatContext(&ctx_buf, ctx), "服务器暂不可达，已保存至 feedback_log.txt");
                return;
            },
            .rate_limited => p.setNote("提交太频繁，请稍后再试"),
            .bad_request => p.setNote("内容不符合格式要求，请检查换行与字符"),
            else => p.setNote("提交失败，请稍后重试"),
        };
        p.pending_backup = false;
        p.state = .failed;
    }

    fn saveLocally(p: *Panel, io: std.Io, ctx_str: []const u8, ok_note: []const u8) void {
        p.pending_backup = false;
        const ct = std.mem.trim(u8, p.contact.str(), " \t\r\n");
        if (appendLocal(io, p.category, ctx_str, ct, p.msg.str())) {
            p.state = .saved_local;
            p.msg = .{};
            p.setNote(ok_note);
        } else {
            p.state = .failed;
            p.setNote("本地写入失败，请检查目录写入权限");
        }
    }
};

fn appendBytes(buf: []u8, len: *u16, max_bytes: usize, bytes: []const u8) void {
    const cur: usize = len.*;
    if (cur + bytes.len > max_bytes) return;
    @memcpy(buf[cur..][0..bytes.len], bytes);
    len.* = @intCast(cur + bytes.len);
}

fn popCodepoint(buf: []u8, len: *u16) void {
    if (len.* == 0) return;
    len.* -= 1;
    while (len.* > 0 and buf[len.*] & 0xC0 == 0x80) len.* -= 1;
}

pub fn trimmedCodepoints(s: []const u8) usize {
    const trimmed = std.mem.trim(u8, s, " \t\r\n");
    const view = std.unicode.Utf8View.init(trimmed) catch return 0;
    var it = view.iterator();
    var count: usize = 0;
    while (it.nextCodepoint()) |_| count += 1;
    return count;
}

pub fn formatContext(buf: *[160]u8, ctx: Context) []const u8 {
    const raw = if (ctx.hero.len > 0)
        std.fmt.bufPrint(buf, "v{d} {s} {s} {s} {d}s", .{ ctx.build, update_mod.platform, ctx.mode, ctx.hero, ctx.match_s }) catch return ""
    else
        std.fmt.bufPrint(buf, "v{d} {s} {s}", .{ ctx.build, update_mod.platform, ctx.mode }) catch return "";
    var clean_len: usize = 0;
    for (raw) |ch| {
        if (ch < 32 or ch == 127) continue;
        buf[clean_len] = ch;
        clean_len += 1;
    }
    return buf[0..clean_len];
}

pub fn appendLocal(io: std.Io, cat: api.FeedbackCategory, ctx_str: []const u8, contact: []const u8, msg: []const u8) bool {
    var existing_buf: [64 * 1024]u8 = undefined;
    const prev = std.Io.Dir.cwd().readFile(io, log_file, &existing_buf) catch "";
    var out_buf: [66 * 1024]u8 = undefined;
    var w = std.Io.Writer.fixed(&out_buf);
    if (prev.len > 0) {
        // Keep the newest entries if the log approaches the buffer cap.
        const keep = if (prev.len > 60 * 1024) prev[prev.len - 48 * 1024 ..] else prev;
        w.writeAll(keep) catch return false;
    }
    w.print("[{s}] [{s}]", .{ @tagName(cat), ctx_str }) catch return false;
    if (contact.len > 0) w.print(" [{s}]", .{contact}) catch return false;
    w.print("\n{s}\n---\n", .{msg}) catch return false;
    std.Io.Dir.cwd().writeFile(io, .{ .sub_path = log_file, .data = w.buffered() }) catch return false;
    return true;
}

fn drawMultiline(u: *Ui, r: Rect, txt: []const u8, focused: bool, blink: f32) void {
    const max_w = r.w - 24;
    if (txt.len == 0) {
        u.label(r.x + 12, r.y + 20, 13, .left, dim, "请描述遇到的问题、复现步骤或建议（支持换行与粘贴，至少 4 个字）");
        if (focused and @mod(blink, 1.0) < 0.55) u.rect(.{ .x = r.x + 12, .y = r.y + 11, .w = 1.5, .h = 18 }, leaf);
        return;
    }
    var spans: [32]LineSpan = undefined;
    var count: usize = 0;
    var start: usize = 0;
    var pos: usize = 0;
    if (std.unicode.Utf8View.init(txt)) |view| {
        var it = view.iterator();
        while (it.nextCodepointSlice()) |cp| {
            const next = pos + cp.len;
            if (cp.len == 1 and cp[0] == '\n') {
                if (count < spans.len) {
                    spans[count] = .{ .start = start, .end = pos };
                    count += 1;
                }
                start = next;
            } else if (pos > start and u.textWidth(14, txt[start..next]) > max_w) {
                if (count < spans.len) {
                    spans[count] = .{ .start = start, .end = pos };
                    count += 1;
                }
                start = pos;
            }
            pos = next;
        }
    } else |_| {}
    if (count < spans.len) {
        spans[count] = .{ .start = start, .end = txt.len };
        count += 1;
    }
    const max_vis: usize = 6;
    const from_line = if (count > max_vis) count - max_vis else 0;
    for (spans[from_line..count], 0..) |sp, row| {
        const ly = r.y + 20 + @as(f32, @floatFromInt(row)) * 21;
        u.label(r.x + 12, ly, 14, .left, white, txt[sp.start..sp.end]);
    }
    if (focused and @mod(blink, 1.0) < 0.55 and count > from_line) {
        const last = spans[count - 1];
        const cx = r.x + 13 + u.textWidth(14, txt[last.start..last.end]);
        const cy = r.y + 11 + @as(f32, @floatFromInt(count - 1 - from_line)) * 21;
        u.rect(.{ .x = cx, .y = cy, .w = 1.5, .h = 18 }, leaf);
    }
}

fn drawSingleLine(u: *Ui, r: Rect, txt: []const u8, hint: []const u8, focused: bool, blink: f32) void {
    var from: usize = 0;
    while (from < txt.len and u.textWidth(14, txt[from..]) > r.w - 24) {
        from += 1;
        while (from < txt.len and txt[from] & 0xC0 == 0x80) from += 1;
    }
    const mid = r.y + r.h / 2;
    if (txt.len == 0 and !focused) {
        u.label(r.x + 12, mid, 13, .left, dim, hint);
    } else {
        u.label(r.x + 12, mid, 14, .left, white, txt[from..]);
    }
    if (focused and @mod(blink, 1.0) < 0.55) {
        u.rect(.{ .x = r.x + 13 + u.textWidth(14, txt[from..]), .y = r.y + 8, .w = 1.5, .h = r.h - 16 }, leaf);
    }
}

test "feedback: utf8 backspace, multiline paste normalization, and min codepoints" {
    var p: Panel = .{};
    const typing: lobby_mod.Typing = .{
        .paste = "第一行\r\n第二行\u{0000}磐",
        .enter = false,
    };
    p.applyTyping(&typing);
    try std.testing.expectEqualStrings("第一行\n第二行磐", p.msg.str());
    try std.testing.expectEqual(@as(usize, 8), trimmedCodepoints(p.msg.str()));

    p.applyTyping(&.{ .backspace = true });
    try std.testing.expectEqualStrings("第一行\n第二行", p.msg.str());

    p.applyTyping(&.{ .tab = true, .paste = "a@b.c\nignored" });
    try std.testing.expect(p.focus == .contact);
    try std.testing.expectEqualStrings("a@b.cignored", p.contact.str());

    var ctx_buf: [160]u8 = undefined;
    const ctx = formatContext(&ctx_buf, .{ .build = 42, .mode = "match", .hero = "磐", .match_s = 123 });
    try std.testing.expect(std.mem.startsWith(u8, ctx, "v42 "));
    try std.testing.expect(std.mem.endsWith(u8, ctx, " match 磐 123s"));
}

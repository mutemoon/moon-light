//! Hero browser state, role filtering, UTF-8 search, quick strip, and 160-hero modal grid.
const std = @import("std");
const game = @import("sim/game.zig");
const view = @import("view_state.zig");
const ui = @import("ui.zig");
const icons = @import("icons.zig");
const style = @import("style.zig");
const is_ios = @import("platform.zig").is_ios;

const data = game.data;
const Ui = ui.Ui;
const Rect = ui.Rect;

pub const Role = enum(u8) {
    all,
    original,
    fighter,
    mage,
    assassin,
    marksman,
    tank,
    support,

    pub fn label(r: Role) []const u8 {
        return switch (r) {
            .all => "全部",
            .original => "原创",
            .fighter => "战士",
            .mage => "法师",
            .assassin => "刺客",
            .marksman => "射手",
            .tank => "坦克",
            .support => "辅助",
        };
    }
};

fn containsFold(hay: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (hay.len < needle.len) return false;
    var i: usize = 0;
    while (i + needle.len <= hay.len) : (i += 1) {
        var ok = true;
        for (0..needle.len) |j| {
            if (std.ascii.toLower(hay[i + j]) != std.ascii.toLower(needle[j])) {
                ok = false;
                break;
            }
        }
        if (ok) return true;
    }
    return false;
}

fn anyMatch(hay: []const u8, comptime needles: []const []const u8) bool {
    inline for (needles) |n| {
        if (containsFold(hay, n)) return true;
    }
    return false;
}

pub fn matchesRole(kind: data.HeroKind, role: Role) bool {
    if (role == .all) return true;
    if (role == .original) return kind == .warden or kind == .ash;
    const rs = data.hero(kind).role;
    return switch (role) {
        .all, .original => unreachable,
        .fighter => anyMatch(rs, &.{ "战士", "斗士", "Fighter", "Skirmisher", "Bruiser", "Juggernaut", "近战" }),
        .mage => anyMatch(rs, &.{ "法师", "法刺", "炮台", "Mage", "巫", "术士" }),
        .assassin => anyMatch(rs, &.{ "刺客", "法刺", "Assassin", "潜" }),
        .marksman => anyMatch(rs, &.{ "射手", "ADC", "Marksman", "炮手" }),
        .tank => anyMatch(rs, &.{ "坦克", "Tank", "守护", "先锋", "承伤", "重装" }),
        .support => anyMatch(rs, &.{ "辅助", "Support", "游走" }),
    };
}

fn searchAlias(kind: data.HeroKind) []const u8 {
    return switch (kind) {
        .aatrox => "剑魔",
        .fiora => "剑姬",
        .irelia => "刀妹",
        .darius => "诺手",
        .mordekaiser => "铁男",
        .volibear => "狗熊",
        else => "",
    };
}

pub fn matchesQuery(kind: data.HeroKind, query: []const u8) bool {
    if (query.len == 0) return true;
    const d = data.hero(kind);
    return containsFold(@tagName(kind), query) or
        containsFold(searchAlias(kind), query) or
        containsFold(d.name, query) or
        containsFold(d.title, query) or
        containsFold(d.role, query);
}

pub const PickerState = struct {
    role: Role = .all,
    query: [32]u8 = @splat(0),
    query_len: usize = 0,
    focused: bool = false,
    drawer_open: bool = false,
    page: usize = 0,
    offset: usize = 0,
    blink: f32 = 0,

    pub fn querySlice(self: *const PickerState) []const u8 {
        return self.query[0..self.query_len];
    }

    pub fn clearQuery(self: *PickerState) void {
        self.query_len = 0;
        self.page = 0;
        self.offset = 0;
    }

    pub fn filter(self: *const PickerState, out: *[data.hero_count]data.HeroKind) []data.HeroKind {
        var n: usize = 0;
        const q = self.querySlice();
        for (std.enums.values(data.HeroKind)) |k| {
            if (matchesRole(k, self.role) and matchesQuery(k, q)) {
                out[n] = k;
                n += 1;
            }
        }
        return out[0..n];
    }

    pub fn stageWindow(self: *PickerState, list: []const data.HeroKind) [3]data.HeroKind {
        if (list.len == 0) {
            self.offset = 0;
            return .{ .warden, .ash, .aatrox };
        }
        if (list.len == 1) {
            self.offset = 0;
            return .{ list[0], list[0], list[0] };
        }
        if (list.len == 2) {
            self.offset = 0;
            return .{ list[0], list[1], list[0] };
        }
        const max_off = list.len - 3;
        self.offset = @min(self.offset, max_off);
        return .{ list[self.offset], list[self.offset + 1], list[self.offset + 2] };
    }

    pub fn handleTyping(self: *PickerState, chars: []const u21, backspace: bool, esc: bool) void {
        if (esc) {
            if (self.query_len > 0) {
                self.clearQuery();
            } else {
                self.focused = false;
                self.drawer_open = false;
            }
            return;
        }
        if (!self.focused) return;
        var changed = false;
        if (backspace and self.query_len > 0) {
            while (self.query_len > 0) {
                self.query_len -= 1;
                if ((self.query[self.query_len] & 0xC0) != 0x80) break;
            }
            changed = true;
        }
        for (chars) |cp| {
            if (cp < 0x20 or cp == 0x7f) continue;
            var enc: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(cp, &enc) catch continue;
            if (self.query_len + n > self.query.len) break;
            @memcpy(self.query[self.query_len .. self.query_len + n], enc[0..n]);
            self.query_len += n;
            changed = true;
        }
        if (changed) {
            self.page = 0;
            self.offset = 0;
        }
    }

    fn drawControls(self: *PickerState, u: *Ui, row_rect: Rect, match_count: usize, show_drawer_btn: bool) void {
        const white = ui.rgba(style.ui.text, 1);
        const dim = ui.rgba(style.ui.dim, 1);
        const sprout = ui.rgba(style.ui.sprout, 1);
        const bark = ui.rgba(style.ui.bark, 1);
        const slot_bg = ui.rgba(style.ui.slot, 0.85);

        const roles = std.enums.values(Role);
        const rw: f32 = 46;
        const rgap: f32 = 4;
        var rx = row_rect.x;
        for (roles) |r| {
            const br: Rect = .{ .x = rx, .y = row_rect.y, .w = rw, .h = row_rect.h };
            const sel = self.role == r;
            const hov = u.hover(br);
            u.round(br, 4, if (sel) ui.rgba(style.ui.moss, 0.9) else if (hov) ui.rgba(style.ui.moss, 0.45) else slot_bg, if (sel) sprout else bark, 1);
            u.label(br.x + rw * 0.5, br.y + br.h * 0.5, 11, .center, if (sel) white else dim, r.label());
            if (u.button(br)) {
                self.role = r;
                self.page = 0;
                self.offset = 0;
            }
            rx += rw + rgap;
        }

        const drawer_w: f32 = if (show_drawer_btn) 98 else 0;
        const search_x = rx + 6;
        const search_w = @max(120, row_rect.x + row_rect.w - search_x - (if (show_drawer_btn) drawer_w + 6 else 0));
        const sr: Rect = .{ .x = search_x, .y = row_rect.y, .w = search_w, .h = row_rect.h };
        const s_hov = u.hover(sr);
        u.round(sr, 4, slot_bg, if (self.focused) sprout else if (s_hov) ui.rgba(style.ui.moss_hi, 0.8) else bark, if (self.focused) 1.5 else 1);

        if (self.query_len == 0) {
            u.label(sr.x + 8, sr.y + sr.h * 0.5, 11, .left, dim, "搜索英雄名 / 英文ID");
        } else {
            u.label(sr.x + 8, sr.y + sr.h * 0.5, 11, .left, white, self.querySlice());
        }
        if (self.focused and @mod(self.blink, 1.0) < 0.55) {
            const cx = sr.x + 8 + (if (self.query_len > 0) u.textWidth(11, self.querySlice()) else 0);
            u.rect(.{ .x = @min(cx, sr.x + sr.w - 22), .y = sr.y + 5, .w = 1.5, .h = sr.h - 10 }, sprout);
        }

        var clear_clicked = false;
        if (self.query_len > 0) {
            const cr: Rect = .{ .x = sr.x + sr.w - 22, .y = sr.y + 2, .w = 20, .h = sr.h - 4 };
            u.label(cr.x + 10, cr.y + cr.h * 0.5, 12, .center, if (u.hover(cr)) white else dim, "×");
            if (u.button(cr)) {
                self.clearQuery();
                clear_clicked = true;
            }
        }
        if (!clear_clicked and u.button(sr)) {
            self.focused = true;
        } else if (u.clicked and !u.hover(sr)) {
            self.focused = false;
        }

        if (show_drawer_btn) {
            const db: Rect = .{ .x = sr.x + sr.w + 6, .y = row_rect.y, .w = drawer_w, .h = row_rect.h };
            u.panel(db);
            if (self.drawer_open or u.hover(db)) u.slab(db, 1);
            u.print(db.x + drawer_w * 0.5, db.y + db.h * 0.5, 11, .center, if (self.drawer_open) sprout else white, "全览 ({d})", .{match_count});
            if (u.button(db)) self.drawer_open = !self.drawer_open;
        }
    }

    /// Top strip on the hero-select stage: role tabs + search + 9 visible quick pills.
    pub fn drawBar(self: *PickerState, u: *Ui, hovered: *?usize, card_y: f32, scroll: f32) ?data.HeroKind {
        var buf: [data.hero_count]data.HeroKind = undefined;
        const list = self.filter(&buf);
        const white = ui.rgba(style.ui.text, 1);
        const dim = ui.rgba(style.ui.dim, 1);
        const leaf_c = ui.rgba(style.ui.sprout, 1);
        const rim = ui.rgba(style.ui.bark_hi, 1);

        const win_n: usize = 9;
        const pw: f32 = 88;
        const gap: f32 = 5;
        const bw: f32 = 28;
        const strip_w = @as(f32, @floatFromInt(win_n)) * pw + @as(f32, @floatFromInt(win_n - 1)) * gap;
        const x0 = u.w / 2 - strip_w * 0.5;

        // Row 1: role filter tabs + search bar + full-grid drawer toggle.
        const bar_r: Rect = .{ .x = x0, .y = card_y - 78, .w = strip_w, .h = 28 };
        self.drawControls(u, bar_r, list.len, true);

        // Row 2: fast paging (<< / < / up to 9 filtered pills / > / >>).
        const y = card_y - 44;
        if (list.len == 0) {
            const empty_r: Rect = .{ .x = x0, .y = y, .w = strip_w, .h = 34 };
            u.panel(empty_r);
            u.label(u.w / 2, y + 17, 13, .center, dim, "未找到匹配英雄，请清除搜索词或切换定位");
            return null;
        }

        const shown_n = @min(list.len, win_n);
        const max_off = if (list.len > 3) list.len - 3 else 0;
        self.offset = @min(self.offset, max_off);
        const win_start = if (list.len <= win_n) 0 else @min(if (self.offset > 3) self.offset - 3 else 0, list.len - win_n);

        const step_back: Rect = .{ .x = x0 - bw * 2 - 12, .y = y, .w = bw, .h = 34 };
        const prev_r: Rect = .{ .x = x0 - bw - 6, .y = y, .w = bw, .h = 34 };
        const next_r: Rect = .{ .x = x0 + strip_w + 6, .y = y, .w = bw, .h = 34 };
        const step_fwd: Rect = .{ .x = x0 + strip_w + bw + 12, .y = y, .w = bw, .h = 34 };
        const nav_btns = [_]struct { r: Rect, txt: []const u8, delta: isize }{
            .{ .r = step_back, .txt = "<<", .delta = -9 },
            .{ .r = prev_r, .txt = "<", .delta = -1 },
            .{ .r = next_r, .txt = ">", .delta = 1 },
            .{ .r = step_fwd, .txt = ">>", .delta = 9 },
        };
        for (nav_btns) |btn| {
            u.panel(btn.r);
            if (u.hover(btn.r)) u.slab(btn.r, 1);
            u.label(btn.r.x + bw * 0.5, y + 17, 13, .center, white, btn.txt);
            if (u.button(btn.r) and max_off > 0) {
                self.offset = shiftOffset(self.offset, max_off, btn.delta);
            }
        }

        const strip_area: Rect = .{ .x = x0, .y = y, .w = strip_w, .h = 34 };
        if (scroll != 0 and max_off > 0 and u.hover(strip_area)) {
            const delta: isize = if (scroll < 0) 3 else -3;
            self.offset = shiftOffset(self.offset, max_off, delta);
        }

        var picked: ?data.HeroKind = null;
        const start_x = u.w / 2 - (@as(f32, @floatFromInt(shown_n)) * pw + @as(f32, @floatFromInt(shown_n - 1)) * gap) * 0.5;
        for (list[win_start .. win_start + shown_n], 0..) |k, col| {
            const li = win_start + col;
            const d = data.hero(k);
            const pr: Rect = .{ .x = start_x + @as(f32, @floatFromInt(col)) * (pw + gap), .y = y, .w = pw, .h = 34 };
            const hov = !u.captured and u.hover(pr);
            const in_win = li >= self.offset and li < @min(list.len, self.offset + 3);
            u.panel(pr);
            if (hov or in_win) u.slab(pr, if (hov) 2 else 1);
            u.icon(.{ .x = pr.x + 5, .y = pr.y + 5, .w = 24, .h = 24 }, 12, icons.hero(k), d.color, 1, if (in_win) leaf_c else rim);
            u.label(pr.x + 34, pr.y + 17, 13, .left, white, d.name);
            u.label(pr.x + pw - 6, pr.y + 17, 10, .right, ui.rgba(d.color, 1), d.title);
            if (hov) {
                hovered.* = @intFromEnum(k);
                if (!in_win and max_off > 0) self.offset = @min(if (li > 0) li - 1 else 0, max_off);
            }
            if (!self.drawer_open and u.button(pr)) picked = k;
        }
        return picked;
    }

    /// Full paginated 160-hero modal browser (8x5 = 40/page) usable in Hero Select & Training.
    pub fn drawGridModal(self: *PickerState, u: *Ui, title: []const u8, current: ?data.HeroKind, scroll: f32) ?data.HeroKind {
        var buf: [data.hero_count]data.HeroKind = undefined;
        const list = self.filter(&buf);
        const white = ui.rgba(style.ui.text, 1);
        const dim = ui.rgba(style.ui.dim, 1);
        const sprout = ui.rgba(style.ui.sprout, 1);
        const bark = ui.rgba(style.ui.bark, 1);

        // Dim backdrop captures clicks behind the modal.
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 0.72));
        const mw = @min(940, u.w - 40);
        const mh = @min(520, u.h - 40);
        const mx = (u.w - mw) * 0.5;
        const my = (u.h - mh) * 0.5;
        const mr: Rect = .{ .x = mx, .y = my, .w = mw, .h = mh };
        u.panel(mr);

        u.label(mx + 18, my + 22, 18, .left, sprout, title);
        const close_r: Rect = .{ .x = mx + mw - 42, .y = my + 10, .w = 28, .h = 24 };
        u.round(close_r, 4, ui.rgba(style.ui.slot, 0.8), if (u.hover(close_r)) sprout else bark, 1);
        u.label(close_r.x + 14, close_r.y + 12, 14, .center, white, "×");
        if (u.button(close_r)) {
            self.drawer_open = false;
            self.focused = false;
            return null;
        }

        const ctrl_r: Rect = .{ .x = mx + 16, .y = my + 42, .w = mw - 32, .h = 28 };
        self.drawControls(u, ctrl_r, list.len, false);

        const cols: usize = 8;
        const rows_n: usize = 5;
        const per_page: usize = cols * rows_n;
        const pages = @max(1, (list.len + per_page - 1) / per_page);
        if (self.page >= pages) self.page = 0;

        if (scroll != 0 and pages > 1 and u.hover(mr)) {
            if (scroll < 0) self.page = (self.page + 1) % pages else self.page = if (self.page > 0) self.page - 1 else pages - 1;
        }

        var picked: ?data.HeroKind = null;
        if (list.len == 0) {
            u.label(mx + mw * 0.5, my + mh * 0.5, 14, .center, dim, "未找到匹配英雄");
        } else {
            const start = self.page * per_page;
            const end = @min(start + per_page, list.len);
            const gx0 = mx + 16;
            const gy0 = my + 80;
            const gap_x: f32 = 8;
            const gap_y: f32 = 8;
            const cw = (mw - 32 - gap_x * @as(f32, @floatFromInt(cols - 1))) / @as(f32, @floatFromInt(cols));
            const ch = (mh - 134 - gap_y * @as(f32, @floatFromInt(rows_n - 1))) / @as(f32, @floatFromInt(rows_n));

            for (list[start..end], 0..) |k, i| {
                const col = i % cols;
                const row = i / cols;
                const cr: Rect = .{
                    .x = gx0 + @as(f32, @floatFromInt(col)) * (cw + gap_x),
                    .y = gy0 + @as(f32, @floatFromInt(row)) * (ch + gap_y),
                    .w = cw,
                    .h = ch,
                };
                const d = data.hero(k);
                const is_cur = if (current) |ck| ck == k else false;
                const hov = u.hover(cr);
                const bg = ui.rgba(if (is_cur or hov) style.ui.moss else style.ui.slot, if (is_cur) 0.92 else if (hov) 0.78 else 0.72);
                const brd = if (is_cur or hov) sprout else ui.rgba(d.color, 0.55);
                u.round(cr, 5, bg, brd, if (is_cur) 1.8 else 1);
                u.icon(.{ .x = cr.x + 6, .y = cr.y + (ch - 30) * 0.5, .w = 30, .h = 30 }, 15, icons.hero(k), d.color, 1, brd);
                u.label(cr.x + 42, cr.y + ch * 0.36, 12, .left, white, d.name);
                u.label(cr.x + 42, cr.y + ch * 0.68, 10, .left, ui.rgba(d.color, 1), d.title);
                if (u.button(cr)) {
                    picked = k;
                    self.drawer_open = false;
                    self.focused = false;
                }
            }
        }

        // Bottom pagination bar.
        const py = my + mh - 38;
        const pb: Rect = .{ .x = mx + mw * 0.5 - 150, .y = py, .w = 64, .h = 26 };
        const nb: Rect = .{ .x = mx + mw * 0.5 + 86, .y = py, .w = 64, .h = 26 };
        for ([_]struct { r: Rect, txt: []const u8, prev: bool }{
            .{ .r = pb, .txt = "上一页", .prev = true },
            .{ .r = nb, .txt = "下一页", .prev = false },
        }) |btn| {
            u.round(btn.r, 4, ui.rgba(style.ui.slot, 0.8), if (u.hover(btn.r)) sprout else bark, 1);
            u.label(btn.r.x + btn.r.w * 0.5, btn.r.y + 13, 11, .center, white, btn.txt);
            if (pages > 1 and u.button(btn.r)) {
                self.page = if (btn.prev) (if (self.page > 0) self.page - 1 else pages - 1) else (self.page + 1) % pages;
            }
        }
        u.print(mx + mw * 0.5, py + 13, 12, .center, dim, "第 {d} / {d} 页 · 共 {d} 位", .{ self.page + 1, pages, list.len });
        return picked;
    }
};

fn shiftOffset(cur: usize, max_off: usize, delta: isize) usize {
    const signed: isize = @as(isize, @intCast(cur)) + delta;
    if (signed < 0) return max_off;
    if (signed > @as(isize, @intCast(max_off))) return 0;
    return @intCast(signed);
}

var ios_skill_tip: ?usize = null;

/// Full hero-select overlay: title, role/search bar, three stage cards, and optional 160-hero grid modal.
pub fn drawSelectScreen(picker: *PickerState, u: *Ui, hovered: *?usize, scroll: f32) ?data.HeroKind {
    const white = ui.rgba(style.ui.text, 1);
    const dim = ui.rgba(style.ui.dim, 1);
    const leaf_c = ui.rgba(style.ui.sprout, 1);
    const rim = ui.rgba(style.ui.bark_hi, 1);
    const rim_lo = ui.rgba(style.ui.bark, 1);
    hovered.* = null;
    u.shadowed(u.w / 2, 46 + u.safe_top, 40, .center, white, "月 光", .{});
    u.shadowed(u.w / 2, 84 + u.safe_top, 13, .center, dim, if (is_ios) "点技能看详情 · 点卡片出战" else "择一侠客，踏月应战 · 按定位或名称筛选全部 160 位英雄", .{});
    var picked: ?data.HeroKind = null;
    const card_y = 522 - u.safe_bottom * 0.7;
    var buf: [data.hero_count]data.HeroKind = undefined;
    const stage_kinds = picker.stageWindow(picker.filter(&buf));
    if (picker.drawBar(u, hovered, card_y, scroll)) |ek| picked = ek;
    const blocked = u.captured or picker.drawer_open;
    for (stage_kinds, 0..) |k, i| {
        const hi = @intFromEnum(k);
        const d = data.hero(k);
        const cx = u.w / 2 + view.slotOffset(i) * 388;
        const hit: Rect = .{ .x = cx - 180, .y = 100 + u.safe_top, .w = 360, .h = (card_y + 188) - (100 + u.safe_top) };
        const hov = !blocked and u.hover(hit);
        if (hov) hovered.* = hi;
        const r: Rect = .{ .x = cx - 176, .y = card_y, .w = 352, .h = 188 };
        u.panel(r);
        if (hov) u.slab(r, 1);
        u.icon(.{ .x = r.x + 12, .y = r.y + 10, .w = 40, .h = 40 }, 20, icons.hero(k), d.color, 1, rim);
        u.label(r.x + 62, r.y + 23, 20, .left, white, d.name);
        u.label(r.x + 62, r.y + 42, 12, .left, ui.rgba(d.color, 1), d.title);
        if (d.alt_abilities != null) {
            u.print(r.x + r.w - 14, r.y + 23, 11, .right, dim, "双形态 · {s}", .{d.role});
        } else {
            u.label(r.x + r.w - 14, r.y + 23, 12, .right, dim, d.role);
        }
        u.print(r.x + 14, r.y + 70, 12, .left, leaf_c, "{s}", .{d.passive[0]});
        const pw = @max(34.0, u.textWidth(12, d.passive[0]) + 8.0);
        wrapText(u, r.x + 14 + pw, r.y + 70, 12, r.w - 28 - pw, dim, d.passive[1]);
        var skill_tapped = false;
        for (d.abilities, 0..) |a, j| {
            const bx = r.x + 14 + @as(f32, @floatFromInt(j)) * 84;
            const b: Rect = .{ .x = bx, .y = r.y + 94, .w = 44, .h = 44 };
            const sel_sk = is_ios and ios_skill_tip == j;
            u.icon(b, 4, icons.ability(a.style), d.color, 1, if (sel_sk) leaf_c else rim_lo);
            u.print(bx + 50, r.y + 106, 12, .left, leaf_c, "{c}", .{"QWER"[j]});
            u.label(bx + 50, r.y + 124, 12, .left, white, a.name);
            if (is_ios and u.button(.{ .x = bx, .y = r.y + 94, .w = 80, .h = 44 })) {
                ios_skill_tip = if (ios_skill_tip == j) null else j;
                skill_tapped = true;
            }
        }
        var tip: ?usize = if (is_ios) ios_skill_tip else null;
        if (!is_ios) for (0..4) |j| if (u.hover(.{ .x = r.x + 14 + @as(f32, @floatFromInt(j)) * 84, .y = r.y + 94, .w = 80, .h = 44 })) {
            tip = j;
        };
        wrapText(u, r.x + 14, r.y + 158, 12, r.w - 28, dim, if (tip) |j| d.abilities[j].desc else d.lore);
        if (!skill_tapped and !blocked and u.button(hit)) picked = k;
    }
    if (picker.drawer_open) {
        if (picker.drawGridModal(u, "全部 160 位英雄", null, scroll)) |gk| picked = gk;
    }
    return picked;
}

fn wrapText(u: *Ui, x: f32, y0: f32, size: f32, w: f32, col: ui.Color, str: []const u8) void {
    var y = y0;
    var start: usize = 0;
    var i: usize = 0;
    while (i < str.len) {
        const n = std.unicode.utf8ByteSequenceLength(str[i]) catch 1;
        if (u.textWidth(size, str[start .. i + n]) > w) {
            u.label(x, y, size, .left, col, str[start..i]);
            y += size * 1.45;
            start = i;
        }
        i += n;
    }
    u.label(x, y, size, .left, col, str[start..]);
}

test "hero_select: filters all 160 heroes by role and multilingual search query" {
    var st: PickerState = .{};
    var buf: [data.hero_count]data.HeroKind = undefined;
    try std.testing.expectEqual(@as(usize, 160), st.filter(&buf).len);

    // Every role returns a non-empty strict subset
    for (std.enums.values(Role)) |r| {
        if (r == .all) continue;
        st.role = r;
        const sub = st.filter(&buf);
        try std.testing.expect(sub.len > 0 and sub.len < 160);
    }
    st.role = .original;
    const orig = st.filter(&buf);
    try std.testing.expectEqual(@as(usize, 2), orig.len);
    try std.testing.expectEqual(data.HeroKind.warden, orig[0]);
    try std.testing.expectEqual(data.HeroKind.ash, orig[1]);
    st.role = .all;

    // English ID & Chinese name searches across wave heroes
    const checks = [_]struct { q: []const u8, want: data.HeroKind }{
        .{ .q = "yasuo", .want = .yasuo },
        .{ .q = "mel", .want = .mel },
        .{ .q = "亚索", .want = .yasuo },
        .{ .q = "viego", .want = .viego },
        .{ .q = "sylas", .want = .sylas },
        .{ .q = "jayce", .want = .jayce },
        .{ .q = "yorick", .want = .yorick },
    };
    for (checks) |chk| {
        st.clearQuery();
        @memcpy(st.query[0..chk.q.len], chk.q);
        st.query_len = chk.q.len;
        const res = st.filter(&buf);
        var found = false;
        for (res) |k| if (k == chk.want) {
            found = true;
            break;
        };
        try std.testing.expect(found);
        _ = st.stageWindow(res);
    }

    // Typing, UTF-8 backspace, and Esc clearing
    st.clearQuery();
    st.focused = true;
    st.handleTyping(&.{ 'y', 'a', 's' }, false, false);
    try std.testing.expectEqualStrings("yas", st.querySlice());
    st.handleTyping(&.{}, true, false);
    try std.testing.expectEqualStrings("ya", st.querySlice());
    st.handleTyping(&.{}, false, true);
    try std.testing.expectEqual(@as(usize, 0), st.query_len);
}

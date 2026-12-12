const std = @import("std");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const view_state = @import("view_state.zig");
const ui = @import("ui.zig");
const style = @import("style.zig");
const icons = @import("icons.zig");
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const hero_select = @import("hero_select.zig");
const draft_mod = @import("client_draft.zig");
const duel_setup = @import("duel_setup.zig");
const weights_mod = @import("rl/weights.zig");

const data = game.data;
const Ui = ui.Ui;
const Rect = ui.Rect;

pub const Page = enum { home, draft, duel, heroes, lobby, replays };

pub const Action = union(enum) {
    none,
    launch_match: struct { roster: game.Roster, side: u8 },
    start_training: data.HeroKind,
    start_duel: duel_setup.Launch,
    recheck_ai,
    host_lan,
    join_clipboard,
    join_lan_idx: usize,
    open_replays,
    toggle_settings,
    toggle_feedback,
};

pub const LanRoomInfo = struct {
    humans: u8,
    same_version: bool,
};

pub const State = struct {
    page: Page = .home,
    draft: draft_mod.DraftState = .{},
    duel_setup: duel_setup.State = .{},
    hero_view: data.HeroKind = .warden,
    hero_picker: hero_select.PickerState = .{},
    hero_yaw: f32 = 0,
    hero_dragging: bool = false,
    hero_drag_x: f32 = 0,
    preview_slot: ?u8 = null,
    preview_t: f32 = 0,
    lan_open: bool = false,

    pub fn activePicker(st: *State) ?*hero_select.PickerState {
        return switch (st.page) {
            .draft => &st.draft.picker,
            .heroes => &st.hero_picker,
            else => null,
        };
    }

    pub fn renderBackdrop(
        st: *const State,
        g: *game.Game,
        b: view.Builder,
        cam: *view.Camera,
        fx: *vfx.Vfx,
        alpha: f32,
        time: f32,
        dt: f32,
        aspect: f32,
        side: u8,
    ) void {
        switch (st.page) {
            .home, .lobby, .replays => {
                view_state.side = 0;
                cam.homeVista(aspect, time);
                view.build(g, b, cam, fx, alpha, time, dt);
            },
            .draft => {
                cam.studioFramed(aspect, 0.0, 1.08, 9.6);
                view.stageHero(b, st.draft.activeHero(), time, st.draft.yaw, null, 0, if (st.draft.active_team == 0) side else 1 - side);
            },
            .duel => {
                cam.studioFramed(aspect, 0.0, 1.15, 10.6);
                view.stageDuel(b, duel_setup.cross9_heroes[st.duel_setup.human_idx], duel_setup.cross9_heroes[st.duel_setup.ai_idx], time, st.duel_setup.yaw);
            },
            .heroes => {
                cam.studioFramed(aspect, -1.25, 1.24, 7.1);
                view.stageHero(b, st.hero_view, time, st.hero_yaw, st.preview_slot, st.preview_t, 0);
            },
        }
    }

    pub fn isStudioPage(st: *const State) bool {
        return st.page == .draft or st.page == .duel or st.page == .heroes;
    }

    pub fn tick(st: *State, dt: f32) void {
        if (st.activePicker()) |p| p.blink += dt;
        if (st.preview_slot) |slot| {
            st.preview_t += dt;
            if (slot >= 4 or st.preview_t >= anim.clips(st.hero_view).casts[slot].length()) {
                st.preview_slot = null;
                st.preview_t = 0;
            }
        }
    }

    pub fn drawTopBar(st: *State, u: *Ui, settings_open: bool, feedback_open: bool, lobby_online: bool) Action {
        const white = ui.rgba(style.ui.text, 1);
        const dim = ui.rgba(style.ui.dim, 1);
        const acc = ui.rgba(style.ui.obs_accent, 1);
        const rim = ui.rgba(style.ui.obs_rim, 0.9);
        const bar_h: f32 = 48;
        const bar_y = u.safe_top;

        u.rect(.{ .x = 0, .y = bar_y, .w = u.w, .h = bar_h }, ui.rgba(style.ui.obs_bg, 0.90));
        u.hairline(.{ .x = 0, .y = bar_y + bar_h, .w = u.w, .h = 1 }, rim);
        if (u.hover(.{ .x = 0, .y = bar_y, .w = u.w, .h = bar_h })) u.captured = true;

        const brand_r: Rect = .{ .x = 20 + u.safe_left, .y = bar_y, .w = 72, .h = bar_h };
        u.label(brand_r.x + 36, bar_y + 24, 20, .center, acc, "月光");
        if (u.button(brand_r)) {
            if (st.activePicker()) |pk| pk.focused = false;
            st.page = .home;
        }
        u.hairline(.{ .x = brand_r.x + 80, .y = bar_y + 12, .w = 1, .h = 24 }, rim);

        var act: Action = .none;
        const tabs = [_]struct { p: Page, txt: []const u8 }{
            .{ .p = .home, .txt = "首页" },
            .{ .p = .heroes, .txt = "英雄" },
            .{ .p = .replays, .txt = "回放" },
            .{ .p = .lobby, .txt = "联机" },
        };
        var tx = brand_r.x + 96;
        for (tabs) |tb| {
            const tr: Rect = .{ .x = tx, .y = bar_y, .w = 74, .h = bar_h };
            const active = st.page == tb.p or (tb.p == .home and (st.page == .draft or st.page == .duel));
            const hov = u.hover(tr);
            if (active) u.hairline(.{ .x = tx + 10, .y = bar_y + bar_h - 2, .w = 54, .h = 2 }, acc);
            const en = tb.p != .lobby or lobby_online;
            u.label(tx + 37, bar_y + 24, 14, .center, if (!en) ui.rgba(style.ui.dim, 0.45) else if (active or hov) white else dim, tb.txt);
            if (u.button(tr)) {
                if (st.activePicker()) |pk| pk.focused = false;
                st.page = tb.p;
                if (tb.p == .replays) act = .open_replays;
            }
            tx += 78;
        }

        const set_r: Rect = .{ .x = u.w - 20 - u.safe_right - 76, .y = bar_y + 9, .w = 76, .h = 30 };
        const fb_r: Rect = .{ .x = set_r.x - 84, .y = bar_y + 9, .w = 76, .h = 30 };
        u.slate(fb_r, 4, ui.rgba(if (feedback_open) style.ui.obs_hi else style.ui.obs_bg, 0.9), if (feedback_open) acc else rim, if (u.hover(fb_r)) 0.8 else 0.0);
        u.label(fb_r.x + 38, fb_r.y + 15, 12, .center, if (feedback_open) acc else white, "反馈");
        if (u.button(fb_r)) act = .toggle_feedback;
        u.slate(set_r, 4, ui.rgba(if (settings_open) style.ui.obs_hi else style.ui.obs_bg, 0.9), if (settings_open) acc else rim, if (u.hover(set_r)) 0.8 else 0.0);
        u.label(set_r.x + 38, set_r.y + 15, 12, .center, if (settings_open) acc else white, "设置");
        if (u.button(set_r)) act = .toggle_settings;
        return act;
    }

    pub fn draw(
        st: *State,
        u: *Ui,
        side: *u8,
        scroll: f32,
        mouse_down: bool,
        online: bool,
        lobby_rooms: ?usize,
        lan_rooms: []const LanRoomInfo,
        notice: []const u8,
        settings_open: bool,
        feedback_open: bool,
        ai_snap: ?weights_mod.Snapshot,
    ) Action {
        var act = st.drawTopBar(u, settings_open, feedback_open, online);
        if (settings_open or feedback_open) return act;

        switch (st.page) {
            .home => {
                const sub = st.drawHome(u, online, lobby_rooms, lan_rooms, notice, ai_snap);
                if (sub != .none) act = sub;
            },
            .draft => switch (draft_mod.draw(&st.draft, u, side, scroll, mouse_down)) {
                .none => {},
                .back => st.page = .home,
                .launch => act = .{ .launch_match = .{ .roster = st.draft.buildRoster(side.*, false), .side = side.* } },
            },
            .duel => switch (duel_setup.draw(&st.duel_setup, u, mouse_down, ai_snap)) {
                .none => {},
                .back => st.page = .home,
                .launch => |cfg| act = .{ .start_duel = cfg },
                .recheck_ai => act = .recheck_ai,
            },
            .heroes => {
                const sub = st.drawHeroes(u, scroll, mouse_down);
                if (sub != .none) act = sub;
            },
            .lobby => {
                if (!online) st.drawOfflineLobby(u);
            },
            .replays => {},
        }
        return act;
    }

    fn drawHome(
        st: *State,
        u: *Ui,
        online: bool,
        lobby_rooms: ?usize,
        lan_rooms: []const LanRoomInfo,
        notice: []const u8,
        ai_snap: ?weights_mod.Snapshot,
    ) Action {
        const white = ui.rgba(style.ui.text, 1);
        const dim = ui.rgba(style.ui.dim, 1);
        const acc = ui.rgba(style.ui.obs_accent, 1);
        const rim = ui.rgba(style.ui.obs_rim, 0.9);
        const acc_hi = ui.rgba(style.ui.obs_accent_hi, 1);
        const good = ui.rgba(style.ui.good, 1);
        const honey = ui.rgba(style.ui.honey, 1);

        u.scrim(.{ .x = 0, .y = 0, .w = u.w * 0.45, .h = u.h }, 0, ui.rgba(style.ui.obs_bg, 0.48));
        u.scrim(.{ .x = u.w * 0.56, .y = 0, .w = u.w * 0.44, .h = u.h }, 1, ui.rgba(style.ui.obs_bg, 0.84));
        u.scrim(.{ .x = 0, .y = u.h - 220, .w = u.w, .h = 220 }, 2, ui.rgba(style.ui.obs_bg, 0.72));

        const bx = 42 + u.safe_left;
        const by = u.h - 118 - u.safe_bottom;
        u.shadowed(bx, by, 54, .left, white, "月 光", .{});
        u.hairline(.{ .x = bx + 2, .y = by + 34, .w = 48, .h = 2 }, acc);
        const chip_r: Rect = .{ .x = bx, .y = by + 48, .w = 104, .h = 30 };
        u.slate(chip_r, 5, ui.rgba(style.ui.obs_bg, 0.86), rim, if (u.hover(chip_r)) 0.85 else 0.1);
        u.print(chip_r.x + 52, chip_r.y + 15, 12, .center, acc, "{d} 英雄", .{data.hero_count});
        if (u.button(chip_r)) st.page = .heroes;

        const rw: f32 = 324;
        const rx = u.w - 36 - u.safe_right - rw;
        const ry: f32 = 160 + u.safe_top;
        var out: Action = .none;

        const play_r: Rect = .{ .x = rx, .y = ry, .w = rw, .h = 58 };
        if (u.cta(play_r, 10, "开始对局", true)) st.page = .draft;

        const duel_r: Rect = .{ .x = rx, .y = ry + 68, .w = rw, .h = 64 };
        const duel_hov = u.hover(duel_r);
        u.slateBar(duel_r, 8, ui.rgba(if (duel_hov) style.ui.obs_hi else style.ui.obs_bg, 0.94), if (duel_hov) acc else rim, 1, if (duel_hov) 0.9 else 0.15);
        u.icon(.{ .x = duel_r.x + 14, .y = duel_r.y + 14, .w = 36, .h = 36 }, 6, icons.stat_attack, style.ui.obs_accent, 1, if (duel_hov) acc else rim);
        u.label(duel_r.x + 60, duel_r.y + 22, 16, .left, if (duel_hov) acc_hi else white, "AI 单挑");
        u.label(duel_r.x + 60, duel_r.y + 44, 11, .left, dim, "1v1 对战 · 本地模型");
        if (ai_snap) |sn| {
            var bbuf: [32]u8 = undefined;
            if (sn.state == .ready_hot) {
                const msg = std.fmt.bufPrint(&bbuf, "有更新 v{d}", .{sn.latest_version}) catch "有更新";
                u.label(duel_r.x + rw - 14, duel_r.y + 22, 11, .right, honey, msg);
            } else if (sn.state == .downloading) {
                const total = @max(@as(u64, 1), sn.total);
                const frac = @as(f32, @floatFromInt(@min(total, sn.done))) / @as(f32, @floatFromInt(total));
                const msg = std.fmt.bufPrint(&bbuf, "下载 {d:.0}%", .{frac * 100.0}) catch "下载中";
                u.label(duel_r.x + rw - 14, duel_r.y + 22, 11, .right, acc_hi, msg);
                u.bar(.{ .x = duel_r.x + 14, .y = duel_r.y + duel_r.h - 6, .w = rw - 28, .h = 3 }, frac, acc);
            } else if (sn.has_policy) {
                const msg = std.fmt.bufPrint(&bbuf, "v{d}", .{sn.active_version}) catch "就绪";
                u.label(duel_r.x + rw - 14, duel_r.y + 22, 11, .right, good, msg);
            } else if (sn.state == .offline or sn.state == .failed) {
                u.label(duel_r.x + rw - 14, duel_r.y + 22, 11, .right, dim, "待下载");
            } else {
                u.label(duel_r.x + rw - 14, duel_r.y + 22, 11, .right, dim, "检查中...");
            }
        }
        if (u.button(duel_r)) st.page = .duel;

        const tile_w: f32 = 156;
        const tile_h: f32 = 76;
        const tgap: f32 = 12;
        const tiles_y = ry + 142;
        const entries = [_]struct { title: []const u8, icon_id: u8, col: [3]f32, kind: enum { train, lan, lobby, replay } }{
            .{ .title = "训练场", .icon_id = icons.ability(.cleave), .col = style.ui.obs_accent, .kind = .train },
            .{ .title = "局域网", .icon_id = icons.hud_tower, .col = style.ui.sprout, .kind = .lan },
            .{ .title = "联机大厅", .icon_id = icons.hud_cs, .col = style.ui.mp, .kind = .lobby },
            .{ .title = "回放", .icon_id = icons.ability(.mend), .col = style.ui.dim, .kind = .replay },
        };
        for (entries, 0..) |e, idx| {
            const col_i: f32 = @floatFromInt(idx % 2);
            const row_i: f32 = @floatFromInt(idx / 2);
            const tr: Rect = .{
                .x = rx + col_i * (tile_w + tgap),
                .y = tiles_y + row_i * (tile_h + tgap),
                .w = tile_w,
                .h = tile_h,
            };
            const hov = u.hover(tr);
            const active = e.kind == .lan and st.lan_open;
            const en = e.kind != .lobby or online;
            u.slateBar(
                tr,
                6,
                ui.rgba(if (active) style.ui.obs_hi else style.ui.obs_bg, if (en) 0.90 else 0.55),
                if (active) acc else rim,
                if (active) 3 else 0,
                if (hov and en) 0.85 else 0.0,
            );
            u.icon(.{ .x = tr.x + 14, .y = tr.y + 20, .w = 34, .h = 34 }, 6, e.icon_id, e.col, if (en) 1 else 0.4, rim);
            u.label(tr.x + 58, tr.y + 37, 15, .left, if (en) white else dim, e.title);
            if (e.kind == .lobby and lobby_rooms != null and lobby_rooms.? > 0) {
                u.print(tr.x + tr.w - 12, tr.y + 18, 11, .right, acc, "{d}", .{lobby_rooms.?});
            }
            if (e.kind == .lan and lan_rooms.len > 0) {
                u.round(.{ .x = tr.x + tr.w - 18, .y = tr.y + 14, .w = 6, .h = 6 }, 3, good, @splat(0), 0);
            }
            if (en and u.button(tr)) switch (e.kind) {
                .train => out = .{ .start_training = st.draft.ally[0] },
                .lan => st.lan_open = !st.lan_open,
                .lobby => st.page = .lobby,
                .replay => out = .open_replays,
            };
        }

        var bottom_y = tiles_y + 2 * tile_h + tgap + 14;
        if (st.lan_open) {
            const bw = (rw - 10) * 0.5;
            const host_r: Rect = .{ .x = rx, .y = bottom_y, .w = bw, .h = 36 };
            const join_r: Rect = .{ .x = rx + bw + 10, .y = bottom_y, .w = bw, .h = 36 };
            for ([_]struct { br: Rect, txt: []const u8, host: bool }{
                .{ .br = host_r, .txt = "创建房间", .host = true },
                .{ .br = join_r, .txt = "邀请码", .host = false },
            }) |b| {
                u.slate(b.br, 5, ui.rgba(style.ui.obs_hi, 0.92), rim, if (u.hover(b.br)) 0.85 else 0.0);
                u.label(b.br.x + bw * 0.5, b.br.y + 18, 13, .center, white, b.txt);
                if (u.button(b.br)) out = if (b.host) .host_lan else .join_clipboard;
            }
            bottom_y += 44;
            for (lan_rooms, 0..) |rm, ri| {
                const rr: Rect = .{ .x = rx, .y = bottom_y + @as(f32, @floatFromInt(ri)) * 38, .w = rw, .h = 32 };
                u.slateBar(rr, 4, ui.rgba(style.ui.obs_bg, 0.88), if (rm.same_version) good else rim, 1, if (rm.same_version and u.hover(rr)) 0.8 else 0.0);
                if (rm.same_version) u.print(rr.x + 14, rr.y + 16, 12, .left, white, "局域网 · {d} 人", .{rm.humans}) else u.label(rr.x + 14, rr.y + 16, 12, .left, dim, "版本不符");
                if (rm.same_version and u.button(rr)) out = .{ .join_lan_idx = ri };
            }
            bottom_y += @as(f32, @floatFromInt(lan_rooms.len)) * 38;
        }
        if (notice.len > 0) u.label(rx + rw, bottom_y + 12, 12, .right, ui.rgba(style.ui.bad, 1), notice);
        return out;
    }

    fn drawHeroes(st: *State, u: *Ui, scroll: f32, mouse_down: bool) Action {
        const white = ui.rgba(style.ui.text, 1);
        const dim = ui.rgba(style.ui.dim, 1);
        const acc = ui.rgba(style.ui.obs_accent, 1);
        const rim = ui.rgba(style.ui.obs_rim, 0.9);
        const top = 58 + u.safe_top;
        const left_x = 20 + u.safe_left;
        const panel_w: f32 = 456;
        const panel_h = u.h - top - 16 - u.safe_bottom;
        const panel_r: Rect = .{ .x = left_x, .y = top, .w = panel_w, .h = panel_h };

        u.slate(panel_r, 8, ui.rgba(style.ui.obs_bg, 0.88), rim, 0.05);
        if (u.hover(panel_r)) u.captured = true;

        var buf: [data.hero_count]data.HeroKind = undefined;
        const list = st.hero_picker.filter(&buf);
        const cols: usize = 4;
        const rows_n: usize = 7;
        const per_page: usize = cols * rows_n;
        const pages = @max(1, (list.len + per_page - 1) / per_page);
        if (st.hero_picker.page >= pages) st.hero_picker.page = 0;
        if (scroll != 0 and pages > 1 and u.hover(panel_r)) {
            st.hero_picker.page = if (scroll < 0) (st.hero_picker.page + 1) % pages else (if (st.hero_picker.page > 0) st.hero_picker.page - 1 else pages - 1);
        }

        const filter_h = draft_mod.drawFilterBar(&st.hero_picker, u, .{ .x = left_x + 10, .y = top + 10, .w = panel_w - 20, .h = 28 }, pages);

        if (list.len == 0) {
            u.label(left_x + panel_w * 0.5, top + panel_h * 0.5, 13, .center, dim, "无匹配");
        } else {
            const start = st.hero_picker.page * per_page;
            const end = @min(start + per_page, list.len);
            const gx0 = left_x + 10;
            const gy0 = top + 18 + filter_h;
            const gap: f32 = 6;
            const cw = (panel_w - 20 - gap * @as(f32, @floatFromInt(cols - 1))) / @as(f32, @floatFromInt(cols));
            const ch = (panel_h - 28 - filter_h - gap * @as(f32, @floatFromInt(rows_n - 1))) / @as(f32, @floatFromInt(rows_n));
            for (list[start..end], 0..) |k, idx| {
                const c = idx % cols;
                const r_i = idx / cols;
                const cr: Rect = .{
                    .x = gx0 + @as(f32, @floatFromInt(c)) * (cw + gap),
                    .y = gy0 + @as(f32, @floatFromInt(r_i)) * (ch + gap),
                    .w = cw,
                    .h = ch,
                };
                const hd = data.hero(k);
                const cur = k == st.hero_view;
                const hov = u.hover(cr);
                u.slate(
                    cr,
                    5,
                    ui.rgba(if (cur or hov) style.ui.obs_hi else style.ui.obs_bg, if (cur) 0.95 else 0.78),
                    if (cur) acc else if (hov) ui.rgba(hd.color, 0.9) else rim,
                    if (cur) 1.0 else if (hov) 0.7 else 0.0,
                );
                const ic_sz: f32 = @min(34, ch - 26);
                u.icon(.{ .x = cr.x + (cw - ic_sz) * 0.5, .y = cr.y + 6, .w = ic_sz, .h = ic_sz }, ic_sz * 0.5, icons.hero(k), hd.color, 1, if (cur) acc else ui.rgba(hd.color, 0.6));
                draft_mod.fitLabel(u, cr.x + cw * 0.5, cr.y + ch - 12, cw - 8, 12, .center, if (cur or hov) white else dim, hd.name);
                if (u.button(cr)) {
                    st.hero_view = k;
                    st.preview_slot = null;
                    st.preview_t = 0;
                }
            }
        }

        const sx = left_x + panel_w + 18;
        const sw = u.w - 20 - u.safe_right - sx;
        const bar_h: f32 = 122;
        const bar_y = u.h - 16 - u.safe_bottom - bar_h;
        const stage_r: Rect = .{ .x = sx, .y = top, .w = sw, .h = bar_y - top - 8 };
        if (mouse_down) {
            if (st.hero_dragging) {
                st.hero_yaw += (u.mx - st.hero_drag_x) * 0.012;
                st.hero_drag_x = u.mx;
            } else if (u.hover(stage_r)) {
                st.hero_dragging = true;
                st.hero_drag_x = u.mx;
            }
        } else st.hero_dragging = false;

        const bar_r: Rect = .{ .x = sx, .y = bar_y, .w = sw, .h = bar_h };
        u.slateBar(bar_r, 8, ui.rgba(style.ui.obs_bg, 0.90), rim, 1, 0.1);
        if (u.hover(bar_r)) u.captured = true;

        const hd = data.hero(st.hero_view);
        u.label(bar_r.x + 20, bar_r.y + 26, 26, .left, white, hd.name);
        const name_w = u.textWidth(26, hd.name);
        u.label(bar_r.x + 28 + name_w, bar_r.y + 28, 12, .left, ui.rgba(hd.color, 1), hd.role);
        if (hd.alt_abilities != null) {
            u.label(bar_r.x + 36 + name_w + u.textWidth(12, hd.role), bar_r.y + 28, 11, .left, acc, "双形态");
        }

        var act: Action = .none;
        const draft_r: Rect = .{ .x = bar_r.x + sw - 128, .y = bar_r.y + 14, .w = 112, .h = 34 };
        if (u.cta(draft_r, 6, "选入备战", true)) {
            st.hero_picker.focused = false;
            st.draft.active_team = 0;
            st.draft.active_slot = 0;
            st.draft.ally[0] = st.hero_view;
            st.page = .draft;
        }
        const train_r: Rect = .{ .x = draft_r.x - 94, .y = bar_r.y + 14, .w = 84, .h = 34 };
        u.slate(train_r, 5, ui.rgba(style.ui.obs_hi, 0.9), rim, if (u.hover(train_r)) 0.85 else 0.0);
        u.label(train_r.x + 42, train_r.y + 17, 13, .center, white, "试玩");
        if (u.button(train_r)) {
            st.hero_picker.focused = false;
            act = .{ .start_training = st.hero_view };
        }

        const passive_r: Rect = .{ .x = bar_r.x + 20, .y = bar_r.y + 58, .w = 46, .h = 46 };
        const p_hov = u.hover(passive_r);
        u.slate(passive_r, 5, ui.rgba(style.ui.obs_hi, 0.9), if (p_hov) acc else rim, if (p_hov) 0.9 else 0.0);
        u.label(passive_r.x + 23, passive_r.y + 23, 13, .center, acc, "被动");

        var tip_skill: ?usize = null;
        for (hd.abilities, 0..) |ab, j| {
            const bx = bar_r.x + 82 + @as(f32, @floatFromInt(j)) * 56;
            const br: Rect = .{ .x = bx, .y = bar_r.y + 58, .w = 46, .h = 46 };
            const hov = u.hover(br);
            const playing = if (st.preview_slot) |ps| ps == j else false;
            if (hov) tip_skill = j;
            u.icon(br, 5, icons.ability(ab.style), hd.color, 1, if (playing or hov) acc else rim);
            u.label(br.x + 4, br.y + 9, 10, .left, acc, "QWER"[j .. j + 1]);
            if (u.button(br)) {
                st.preview_slot = @intCast(j);
                st.preview_t = 0;
            }
        }

        u.print(bar_r.x + sw - 18, bar_r.y + 72, 12, .right, dim, "生命 {d:.0}  攻击 {d:.0}  移速 {d:.0}", .{ hd.base.hp, hd.base.ad, hd.base.ms });

        if (p_hov) {
            draft_mod.drawTooltip(u, passive_r.x + 23, bar_r.y, hd.passive[0], hd.passive[1], hd.color);
        } else if (tip_skill) |j| {
            const ab = hd.abilities[j];
            draft_mod.drawTooltip(u, bar_r.x + 82 + @as(f32, @floatFromInt(j)) * 56 + 23, bar_r.y, ab.name, ab.desc, hd.color);
        }
        return act;
    }

    fn drawOfflineLobby(_: *State, u: *Ui) void {
        const r: Rect = .{ .x = u.w * 0.5 - 200, .y = u.h * 0.5 - 64, .w = 400, .h = 128 };
        u.slate(r, 8, ui.rgba(style.ui.obs_bg, 0.92), ui.rgba(style.ui.obs_rim, 0.9), 0.0);
        u.label(r.x + 200, r.y + 64, 15, .center, ui.rgba(style.ui.dim, 1), "未连接联机服务器");
    }
};

//! 5v5 Tactical Draft / Champion Select screen (Proposal 3: Obsidian Terminal).
const std = @import("std");
const game = @import("sim/game.zig");
const ui = @import("ui.zig");
const style = @import("style.zig");
const icons = @import("icons.zig");
const hero_select = @import("hero_select.zig");

const data = game.data;
const Ui = ui.Ui;
const Rect = ui.Rect;

pub const Action = enum { none, back, launch };

pub const DraftState = struct {
    ally: [game.team_size]data.HeroKind = .{ .warden, .ash, .aatrox, .riven, .fiora },
    enemy: [game.team_size]data.HeroKind = .{ .darius, .irelia, .camille, .mordekaiser, .volibear },
    active_team: u8 = 0, // 0 = ally, 1 = enemy
    active_slot: u8 = 0,
    yaw: f32 = 0,
    dragging: bool = false,
    drag_x: f32 = 0,
    picker: hero_select.PickerState = .{},
    rng_state: u64 = 0x9E3779B97F4A7C15,

    pub fn activeHero(d: *const DraftState) data.HeroKind {
        return if (d.active_team == 0) d.ally[d.active_slot] else d.enemy[d.active_slot];
    }

    pub fn assignActive(d: *DraftState, k: data.HeroKind) void {
        if (d.active_team == 0) {
            d.ally[d.active_slot] = k;
        } else {
            d.enemy[d.active_slot] = k;
        }
    }

    /// Randomizes all 10 seats to distinct heroes from the 160-hero roster.
    pub fn randomize(d: *DraftState) void {
        var pool: [data.hero_count]data.HeroKind = undefined;
        for (std.enums.values(data.HeroKind), 0..) |k, i| pool[i] = k;
        var prng = std.Random.DefaultPrng.init(d.rng_state);
        const rnd = prng.random();
        for (0..10) |i| {
            const j = i + rnd.uintLessThan(usize, data.hero_count - i);
            const tmp = pool[i];
            pool[i] = pool[j];
            pool[j] = tmp;
        }
        d.rng_state = rnd.int(u64) ^ 0xBF58476D1CE4E5B9;
        for (0..game.team_size) |i| {
            d.ally[i] = pool[i];
            d.enemy[i] = pool[game.team_size + i];
        }
    }

    /// Converts draft selections into a deterministic `game.Roster` aligned with `side`.
    pub fn buildRoster(d: *const DraftState, side: u8, autoplay: bool) game.Roster {
        var r: game.Roster = undefined;
        const my_t: usize = @intCast(side & 1);
        const foe_t: usize = 1 - my_t;
        for (0..game.team_size) |i| {
            r[my_t][i] = .{ .control = if (i == 0 and !autoplay) .human else .bot, .hero = d.ally[i] };
            r[foe_t][i] = .{ .control = .bot, .hero = d.enemy[i] };
        }
        return r;
    }
};

pub fn fitLabel(u: *Ui, x: f32, y: f32, max_w: f32, base_sz: f32, al: ui.Align, col: ui.Color, str: []const u8) void {
    var sz = base_sz;
    while (sz > 9.5 and u.textWidth(sz, str) > max_w) sz -= 1;
    if (u.textWidth(sz, str) <= max_w) {
        u.label(x, y, sz, al, col, str);
        return;
    }
    var end = str.len;
    while (end > 0) {
        end -= 1;
        if (end == 0 or (str[end] & 0xC0) != 0x80) {
            if (u.textWidth(sz, str[0..end]) <= max_w) break;
        }
    }
    u.label(x, y, sz, al, col, str[0..end]);
}

/// Crisp obsidian filter bar (7 role tabs + search + < page >) shared by Draft & Hero Library.
pub fn drawFilterBar(picker: *hero_select.PickerState, u: *Ui, r: Rect, pages: usize) f32 {
    const white = ui.rgba(style.ui.text, 1);
    const dim = ui.rgba(style.ui.dim, 1);
    const acc = ui.rgba(style.ui.obs_accent, 1);
    const rim = ui.rgba(style.ui.obs_rim, 0.9);
    const roles = std.enums.values(hero_select.Role);
    const n_roles: f32 = @floatFromInt(roles.len);
    const rgap: f32 = 3;
    const pg_w: f32 = 96;
    const min_sw: f32 = 88;
    const single_rw: f32 = 44;
    const single_tabs_w = n_roles * single_rw + (n_roles - 1) * rgap;
    const single_row = r.w >= single_tabs_w + 6 + min_sw + 6 + pg_w;
    const rw: f32 = if (single_row) single_rw else (r.w - (n_roles - 1) * rgap) / n_roles;

    var rx = r.x;
    const ry = r.y;
    for (roles) |role| {
        const br: Rect = .{ .x = rx, .y = ry, .w = rw, .h = r.h };
        const sel = picker.role == role;
        const hov = u.hover(br);
        u.slateBar(
            br,
            4,
            ui.rgba(if (sel) style.ui.obs_hi else style.ui.obs_bg, if (sel) 0.92 else 0.78),
            if (sel) acc else rim,
            if (sel) 3 else 0,
            if (hov) 0.8 else 0.0,
        );
        u.label(br.x + rw * 0.5, br.y + r.h * 0.5, 11, .center, if (sel) white else dim, role.label());
        if (u.button(br)) {
            picker.role = role;
            picker.page = 0;
        }
        rx += rw + rgap;
    }

    const sx = if (single_row) r.x + single_tabs_w + 6 else r.x;
    const sy = if (single_row) r.y else r.y + r.h + 4;
    const sw = if (single_row) r.x + r.w - sx - pg_w - 6 else r.w - pg_w - 6;
    const sr: Rect = .{ .x = sx, .y = sy, .w = sw, .h = r.h };
    const s_hov = u.hover(sr);
    u.slate(sr, 4, ui.rgba(style.ui.obs_bg, 0.92), if (picker.focused) acc else rim, if (s_hov or picker.focused) 0.7 else 0.0);
    if (picker.query_len == 0) {
        u.label(sr.x + 8, sr.y + sr.h * 0.5, 11, .left, dim, "搜索");
    } else {
        fitLabel(u, sr.x + 8, sr.y + sr.h * 0.5, sr.w - 28, 11, .left, white, picker.querySlice());
    }
    if (picker.focused and @mod(picker.blink, 1.0) < 0.55) {
        const cx = sr.x + 8 + (if (picker.query_len > 0) u.textWidth(11, picker.querySlice()) else 0);
        u.rect(.{ .x = @min(cx, sr.x + sr.w - 20), .y = sy + 6, .w = 1.5, .h = sr.h - 12 }, acc);
    }
    var cleared = false;
    if (picker.query_len > 0) {
        const cr: Rect = .{ .x = sr.x + sr.w - 20, .y = sy + 2, .w = 18, .h = sr.h - 4 };
        u.label(cr.x + 9, cr.y + cr.h * 0.5, 12, .center, if (u.hover(cr)) white else dim, "×");
        if (u.button(cr)) {
            picker.clearQuery();
            cleared = true;
        }
    }
    if (!cleared and u.button(sr)) {
        picker.focused = true;
    } else if (u.clicked and !u.hover(sr)) {
        picker.focused = false;
    }

    const px = sr.x + sr.w + 6;
    const prev_r: Rect = .{ .x = px, .y = sy, .w = 24, .h = r.h };
    const next_r: Rect = .{ .x = px + pg_w - 24, .y = sy, .w = 24, .h = r.h };
    for ([_]struct { br: Rect, txt: []const u8, prev: bool }{
        .{ .br = prev_r, .txt = "<", .prev = true },
        .{ .br = next_r, .txt = ">", .prev = false },
    }) |btn| {
        u.slate(btn.br, 4, ui.rgba(style.ui.obs_bg, 0.85), rim, if (u.hover(btn.br)) 0.8 else 0.0);
        u.label(btn.br.x + 12, btn.br.y + r.h * 0.5, 12, .center, white, btn.txt);
        if (pages > 1 and u.button(btn.br)) {
            picker.page = if (btn.prev) (if (picker.page > 0) picker.page - 1 else pages - 1) else (picker.page + 1) % pages;
        }
    }
    u.print(px + pg_w * 0.5, sy + r.h * 0.5, 11, .center, dim, "{d}/{d}", .{ picker.page + 1, pages });
    return if (single_row) r.h else r.h * 2 + 4;
}

pub fn drawTooltip(u: *Ui, anchor_x: f32, anchor_y: f32, title: []const u8, desc: []const u8, hue: [3]f32) void {
    const white = ui.rgba(style.ui.text, 1);
    const dim = ui.rgba(style.ui.dim, 1);
    const tw: f32 = 280;
    const lines = u.labelWrap(0, 0, 11, tw - 24, 16, dim, desc, false);
    const th: f32 = 38 + @as(f32, @floatFromInt(lines)) * 16;
    const tx = std.math.clamp(anchor_x - tw * 0.5, 16, u.w - tw - 16);
    const ty = @max(56 + u.safe_top, anchor_y - th - 10);
    const r: Rect = .{ .x = tx, .y = ty, .w = tw, .h = th };
    u.captured = true;
    u.slateBar(r, 6, ui.rgba(style.ui.obs_bg, 0.96), ui.rgba(hue, 0.9), 1, 0.25);
    u.label(r.x + 14, r.y + 16, 13, .left, white, title);
    _ = u.labelWrap(r.x + 14, r.y + 34, 11, tw - 24, 16, dim, desc, true);
}

/// Full 5v5 Tactical Draft overlay rendered below the persistent 48px top bar.
pub fn draw(d: *DraftState, u: *Ui, side: *u8, scroll: f32, mouse_down: bool) Action {
    const white = ui.rgba(style.ui.text, 1);
    const dim = ui.rgba(style.ui.dim, 1);
    const acc = ui.rgba(style.ui.obs_accent, 1);
    const rim = ui.rgba(style.ui.obs_rim, 0.9);
    const ally_c = ui.rgba(style.team[0], 0.95);
    const enemy_c = ui.rgba(style.team[1], 0.95);
    const top = 56 + u.safe_top;
    const dock_h: f32 = 66 + u.safe_bottom;
    const dock_y = u.h - dock_h;
    const col_w: f32 = 224;
    const left_x: f32 = 20 + u.safe_left;
    const right_x: f32 = u.w - 20 - u.safe_right - col_w;
    var act: Action = .none;

    // Atmospheric edge scrims framing the central 3D spotlight.
    u.scrim(.{ .x = 0, .y = 0, .w = left_x + col_w + 80, .h = u.h }, 0, ui.rgba(style.ui.obs_bg, 0.72));
    u.scrim(.{ .x = right_x - 80, .y = 0, .w = u.w - (right_x - 80), .h = u.h }, 1, ui.rgba(style.ui.obs_bg, 0.72));

    // Left 5 Ally seats + side toggle button.
    for (0..game.team_size) |i| {
        const sy = top + @as(f32, @floatFromInt(i)) * 82;
        const sr: Rect = .{ .x = left_x, .y = sy, .w = col_w, .h = 74 };
        const sel = d.active_team == 0 and d.active_slot == i;
        const hov = u.hover(sr);
        const k = d.ally[i];
        const hd = data.hero(k);
        u.slateBar(sr, 6, ui.rgba(if (sel) style.ui.obs_hi else style.ui.obs_bg, if (sel) 0.94 else 0.84), if (sel) acc else ally_c, 1, if (sel or hov) 0.9 else 0.1);
        u.icon(.{ .x = sr.x + 14, .y = sr.y + 17, .w = 40, .h = 40 }, 20, icons.hero(k), hd.color, 1, if (sel) acc else ally_c);
        fitLabel(u, sr.x + 64, sr.y + 37, col_w - 94, 15, .left, white, hd.name);
        if (i == 0) u.label(sr.x + col_w - 14, sr.y + 37, 11, .right, acc, "我");
        if (u.button(sr)) {
            d.active_team = 0;
            d.active_slot = @intCast(i);
        }
    }
    const side_r: Rect = .{ .x = left_x, .y = top + 5 * 82 + 6, .w = col_w, .h = 34 };
    const side_hov = u.hover(side_r);
    u.slateBar(side_r, 5, ui.rgba(style.ui.obs_bg, 0.88), if (side.* == 0) ally_c else enemy_c, 1, if (side_hov) 0.9 else 0.2);
    u.label(side_r.x + col_w * 0.5, side_r.y + 17, 13, .center, white, if (side.* == 0) "蓝方" else "红方");
    if (u.button(side_r)) side.* ^= 1;

    // Right 5 Enemy seats + randomize 10 heroes button.
    for (0..game.team_size) |i| {
        const sy = top + @as(f32, @floatFromInt(i)) * 82;
        const sr: Rect = .{ .x = right_x, .y = sy, .w = col_w, .h = 74 };
        const sel = d.active_team == 1 and d.active_slot == i;
        const hov = u.hover(sr);
        const k = d.enemy[i];
        const hd = data.hero(k);
        u.slateBar(sr, 6, ui.rgba(if (sel) style.ui.obs_hi else style.ui.obs_bg, if (sel) 0.94 else 0.84), if (sel) acc else enemy_c, 2, if (sel or hov) 0.9 else 0.1);
        u.icon(.{ .x = sr.x + col_w - 54, .y = sr.y + 17, .w = 40, .h = 40 }, 20, icons.hero(k), hd.color, 1, if (sel) acc else enemy_c);
        fitLabel(u, sr.x + col_w - 64, sr.y + 37, col_w - 82, 15, .right, white, hd.name);
        if (u.button(sr)) {
            d.active_team = 1;
            d.active_slot = @intCast(i);
        }
    }
    const rnd_r: Rect = .{ .x = right_x, .y = top + 5 * 82 + 6, .w = col_w, .h = 34 };
    u.slate(rnd_r, 5, ui.rgba(style.ui.obs_bg, 0.88), rim, if (u.hover(rnd_r)) 0.9 else 0.1);
    u.label(rnd_r.x + col_w * 0.5, rnd_r.y + 17, 13, .center, white, "随机阵容");
    if (u.button(rnd_r)) d.randomize();

    // Center 3D hero viewport drag-to-rotate + clean name/role overlay.
    const cx = left_x + col_w + 18;
    const cw = right_x - 18 - cx;
    const deck_y: f32 = 282;
    const stage_r: Rect = .{ .x = cx, .y = top, .w = cw, .h = deck_y - top - 6 };
    if (mouse_down) {
        if (d.dragging) {
            d.yaw += (u.mx - d.drag_x) * 0.012;
            d.drag_x = u.mx;
        } else if (u.hover(stage_r)) {
            d.dragging = true;
            d.drag_x = u.mx;
        }
    } else d.dragging = false;

    const ah = d.activeHero();
    const ahd = data.hero(ah);
    u.label(cx + 8, deck_y - 34, 28, .left, white, ahd.name);
    u.print(cx + 10 + u.textWidth(28, ahd.name) + 12, deck_y - 30, 12, .left, ui.rgba(ahd.color, 0.95), "{s}", .{ahd.role});

    // Lower-Center 160-Hero Picker Deck (8 cols x 4 rows = 32/page).
    const deck_h = dock_y - deck_y - 10;
    const deck_r: Rect = .{ .x = cx, .y = deck_y, .w = cw, .h = deck_h };
    u.slate(deck_r, 8, ui.rgba(style.ui.obs_bg, 0.84), rim, 0.05);
    if (u.hover(deck_r)) u.captured = true;

    var buf: [data.hero_count]data.HeroKind = undefined;
    const list = d.picker.filter(&buf);
    const cols: usize = 8;
    const rows_n: usize = 4;
    const per_page: usize = cols * rows_n;
    const pages = @max(1, (list.len + per_page - 1) / per_page);
    if (d.picker.page >= pages) d.picker.page = 0;
    if (scroll != 0 and pages > 1 and u.hover(deck_r)) {
        d.picker.page = if (scroll < 0) (d.picker.page + 1) % pages else (if (d.picker.page > 0) d.picker.page - 1 else pages - 1);
    }

    const filter_h = drawFilterBar(&d.picker, u, .{ .x = cx + 10, .y = deck_y + 10, .w = cw - 20, .h = 28 }, pages);

    if (list.len == 0) {
        u.label(cx + cw * 0.5, deck_y + deck_h * 0.56, 13, .center, dim, "无匹配");
    } else {
        const start = d.picker.page * per_page;
        const end = @min(start + per_page, list.len);
        const gx0 = cx + 10;
        const gy0 = deck_y + 18 + filter_h;
        const gap: f32 = 6;
        const cell_w = (cw - 20 - gap * @as(f32, @floatFromInt(cols - 1))) / @as(f32, @floatFromInt(cols));
        const cell_h = (deck_h - 28 - filter_h - gap * @as(f32, @floatFromInt(rows_n - 1))) / @as(f32, @floatFromInt(rows_n));
        for (list[start..end], 0..) |k, idx| {
            const c = idx % cols;
            const r_idx = idx / cols;
            const cr: Rect = .{
                .x = gx0 + @as(f32, @floatFromInt(c)) * (cell_w + gap),
                .y = gy0 + @as(f32, @floatFromInt(r_idx)) * (cell_h + gap),
                .w = cell_w,
                .h = cell_h,
            };
            const hd = data.hero(k);
            const cur = k == ah;
            const hov = u.hover(cr);
            u.slate(
                cr,
                5,
                ui.rgba(if (cur or hov) style.ui.obs_hi else style.ui.obs_bg, if (cur) 0.96 else 0.78),
                if (cur) acc else if (hov) ui.rgba(hd.color, 0.9) else rim,
                if (cur) 1.0 else if (hov) 0.7 else 0.0,
            );
            const ic_sz: f32 = @min(34, cell_h - 26);
            u.icon(.{ .x = cr.x + (cell_w - ic_sz) * 0.5, .y = cr.y + 6, .w = ic_sz, .h = ic_sz }, ic_sz * 0.5, icons.hero(k), hd.color, 1, if (cur) acc else ui.rgba(hd.color, 0.6));
            fitLabel(u, cr.x + cell_w * 0.5, cr.y + cell_h - 12, cell_w - 8, 12, .center, if (cur or hov) white else dim, hd.name);
            if (u.button(cr)) d.assignActive(k);
        }
    }

    // Bottom Dock: Back + Q/W/E/R strip (hover tooltip only) + Lock In CTA.
    u.rect(.{ .x = 0, .y = dock_y, .w = u.w, .h = dock_h }, ui.rgba(style.ui.obs_bg, 0.94));
    u.hairline(.{ .x = 0, .y = dock_y, .w = u.w, .h = 1 }, rim);

    const back_r: Rect = .{ .x = left_x, .y = dock_y + 12, .w = 96, .h = 42 };
    u.slate(back_r, 6, ui.rgba(style.ui.obs_hi, 0.9), rim, if (u.hover(back_r)) 0.8 else 0.0);
    u.label(back_r.x + 48, back_r.y + 21, 13, .center, white, "返回");
    if (u.button(back_r)) act = .back;

    const sk_x0 = u.w * 0.5 - 102;
    var tip_idx: ?usize = null;
    for (ahd.abilities, 0..) |ab, j| {
        const bx = sk_x0 + @as(f32, @floatFromInt(j)) * 52;
        const br: Rect = .{ .x = bx, .y = dock_y + 11, .w = 44, .h = 44 };
        const hov = u.hover(br);
        if (hov) tip_idx = j;
        u.icon(br, 5, icons.ability(ab.style), ahd.color, 1, if (hov) acc else rim);
        u.label(br.x + 4, br.y + 8, 10, .left, acc, "QWER"[j .. j + 1]);
    }
    if (tip_idx) |j| {
        const ab = ahd.abilities[j];
        drawTooltip(u, sk_x0 + @as(f32, @floatFromInt(j)) * 52 + 22, dock_y, ab.name, ab.desc, ahd.color);
    }

    const cta_r: Rect = .{ .x = right_x + col_w - 220, .y = dock_y + 11, .w = 220, .h = 44 };
    if (u.cta(cta_r, 8, "锁定开战", true)) act = .launch;
    return act;
}

test "client_draft: custom roster assembly and 10-seat randomization" {
    var d: DraftState = .{};
    d.assignActive(.yasuo);
    try std.testing.expectEqual(data.HeroKind.yasuo, d.ally[0]);
    d.active_team = 1;
    d.active_slot = 3;
    d.assignActive(.mel);
    try std.testing.expectEqual(data.HeroKind.mel, d.enemy[3]);

    const r0 = d.buildRoster(0, false);
    try std.testing.expectEqual(game.types.Control.human, r0[0][0].control);
    try std.testing.expectEqual(data.HeroKind.yasuo, r0[0][0].hero);
    try std.testing.expectEqual(game.types.Control.bot, r0[1][3].control);
    try std.testing.expectEqual(data.HeroKind.mel, r0[1][3].hero);

    const r1 = d.buildRoster(1, true);
    try std.testing.expectEqual(game.types.Control.bot, r1[1][0].control);
    try std.testing.expectEqual(data.HeroKind.yasuo, r1[1][0].hero);
    try std.testing.expectEqual(data.HeroKind.mel, r1[0][3].hero);

    d.randomize();
    var seen: [10]data.HeroKind = undefined;
    for (0..5) |i| {
        seen[i] = d.ally[i];
        seen[i + 5] = d.enemy[i];
    }
    for (0..10) |i| for (i + 1..10) |j| try std.testing.expect(seen[i] != seen[j]);
}

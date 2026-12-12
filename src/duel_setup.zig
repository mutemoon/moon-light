const std = @import("std");
const game = @import("sim/game.zig");
const ui = @import("ui.zig");
const style = @import("style.zig");
const icons = @import("icons.zig");
const draft_mod = @import("client_draft.zig");
const weights_mod = @import("rl/weights.zig");

const data = game.data;
const Ui = ui.Ui;
const Rect = ui.Rect;

pub const cross9_heroes = [_]data.HeroKind{ .riven, .darius, .fiora, .aatrox, .irelia, .camille, .mordekaiser, .volibear, .sett };

pub const Mode = enum { fair_lv6, uni_rand };

pub const Launch = struct {
    human_idx: usize,
    ai_idx: usize,
    mode: Mode,
    greedy: bool,
};

pub const Action = union(enum) {
    none,
    back,
    launch: Launch,
    recheck_ai,
};

pub const State = struct {
    human_idx: usize = 0,
    ai_idx: usize = 1,
    mode: Mode = .fair_lv6,
    greedy: bool = true,
    yaw: f32 = 0,
    dragging: bool = false,
    drag_x: f32 = 0,
    rng_state: u64 = 0x517CC1B727220A95,

    pub fn randomize(st: *State) void {
        var prng = std.Random.DefaultPrng.init(st.rng_state);
        const rnd = prng.random();
        const hi = rnd.uintLessThan(usize, cross9_heroes.len);
        const off = 1 + rnd.uintLessThan(usize, cross9_heroes.len - 1);
        st.human_idx = hi;
        st.ai_idx = (hi + off) % cross9_heroes.len;
        st.rng_state = rnd.int(u64) ^ 0xBF58476D1CE4E5B9;
    }

    pub fn assignHuman(st: *State, idx: usize) void {
        if (idx >= cross9_heroes.len) return;
        if (idx == st.ai_idx) st.ai_idx = st.human_idx;
        st.human_idx = idx;
    }

    pub fn assignAi(st: *State, idx: usize) void {
        if (idx >= cross9_heroes.len) return;
        if (idx == st.human_idx) st.human_idx = st.ai_idx;
        st.ai_idx = idx;
    }
};

pub fn heroIdx(h: data.HeroKind) usize {
    for (cross9_heroes, 0..) |ch, i| if (ch == h) return i;
    return 0;
}

const Tip = struct { x: f32, y: f32, title: []const u8, desc: []const u8, hue: [3]f32 };

pub fn draw(st: *State, u: *Ui, mouse_down: bool, ai_snap: ?weights_mod.Snapshot) Action {
    const white = ui.rgba(style.ui.text, 1);
    const dim = ui.rgba(style.ui.dim, 1);
    const acc = ui.rgba(style.ui.obs_accent, 1);
    const acc_hi = ui.rgba(style.ui.obs_accent_hi, 1);
    const rim = ui.rgba(style.ui.obs_rim, 0.9);
    const ally_c = ui.rgba(style.team[0], 0.95);
    const enemy_c = ui.rgba(style.team[1], 0.95);
    const good = ui.rgba(style.ui.good, 1);
    const honey = ui.rgba(style.ui.honey, 1);

    const top = 56 + u.safe_top;
    const dock_h: f32 = 72 + u.safe_bottom;
    const dock_y = u.h - dock_h;
    const col_w: f32 = 276;
    const left_x: f32 = 20 + u.safe_left;
    const right_x: f32 = u.w - 20 - u.safe_right - col_w;
    var act: Action = .none;
    var tip: ?Tip = null;

    u.scrim(.{ .x = 0, .y = 0, .w = left_x + col_w + 90, .h = u.h }, 0, ui.rgba(style.ui.obs_bg, 0.72));
    u.scrim(.{ .x = right_x - 90, .y = 0, .w = u.w - (right_x - 90), .h = u.h }, 1, ui.rgba(style.ui.obs_bg, 0.72));

    const panel_h = dock_y - top - 10;
    if (drawSideColumn(st, u, .{ .x = left_x, .y = top, .w = col_w, .h = panel_h }, true, &tip)) |clicked| {
        st.assignHuman(clicked);
    }
    if (drawSideColumn(st, u, .{ .x = right_x, .y = top, .w = col_w, .h = panel_h }, false, &tip)) |clicked| {
        st.assignAi(clicked);
    }

    const cx = left_x + col_w + 18;
    const cw = right_x - 18 - cx;
    const vs_w = @min(@as(f32, 540), cw);
    const vs_r: Rect = .{ .x = cx + (cw - vs_w) * 0.5, .y = top, .w = vs_w, .h = 56 };
    u.slateBar(vs_r, 8, ui.rgba(style.ui.obs_bg, 0.90), rim, 0, 0.1);
    if (u.hover(vs_r)) u.captured = true;

    const hk = cross9_heroes[st.human_idx];
    const ak = cross9_heroes[st.ai_idx];
    const hd_h = data.hero(hk);
    const hd_a = data.hero(ak);
    u.icon(.{ .x = vs_r.x + 12, .y = vs_r.y + 10, .w = 36, .h = 36 }, 18, icons.hero(hk), hd_h.color, 1, ally_c);
    draft_mod.fitLabel(u, vs_r.x + 56, vs_r.y + 20, vs_w * 0.3, 15, .left, white, hd_h.name);
    u.label(vs_r.x + 56, vs_r.y + 39, 10, .left, ally_c, "我方");

    u.label(vs_r.x + vs_w * 0.5, vs_r.y + 20, 18, .center, acc_hi, "VS");
    u.label(vs_r.x + vs_w * 0.5, vs_r.y + 40, 10, .center, dim, "1v1 · 本地模型");

    u.icon(.{ .x = vs_r.x + vs_w - 48, .y = vs_r.y + 10, .w = 36, .h = 36 }, 18, icons.hero(ak), hd_a.color, 1, enemy_c);
    draft_mod.fitLabel(u, vs_r.x + vs_w - 56, vs_r.y + 20, vs_w * 0.3, 15, .right, white, hd_a.name);
    u.label(vs_r.x + vs_w - 56, vs_r.y + 39, 10, .right, enemy_c, "AI");

    const deck_w = @min(@as(f32, 620), cw);
    const deck_h: f32 = 152;
    const deck_x = cx + (cw - deck_w) * 0.5;
    const deck_y = dock_y - deck_h - 10;
    const stage_r: Rect = .{ .x = cx, .y = vs_r.y + vs_r.h + 4, .w = cw, .h = deck_y - (vs_r.y + vs_r.h + 8) };
    if (mouse_down) {
        if (st.dragging) {
            st.yaw += (u.mx - st.drag_x) * 0.012;
            st.drag_x = u.mx;
        } else if (u.hover(stage_r)) {
            st.dragging = true;
            st.drag_x = u.mx;
        }
    } else st.dragging = false;
    u.label(cx + cw * 0.5, deck_y - 12, 10, .center, dim, "拖拽旋转");

    const deck_r: Rect = .{ .x = deck_x, .y = deck_y, .w = deck_w, .h = deck_h };
    u.slate(deck_r, 8, ui.rgba(style.ui.obs_bg, 0.88), rim, 0.05);
    if (u.hover(deck_r)) u.captured = true;

    const mw = (deck_w - 30) * 0.5;
    const modes = [_]struct { m: Mode, name: []const u8, sub: []const u8 }{
        .{ .m = .fair_lv6, .name = "标准 6 级", .sub = "中路缩圈 · 满状态开局" },
        .{ .m = .uni_rand, .name = "随机遭遇", .sub = "随机地形、等级、血量与冷却" },
    };
    for (modes, 0..) |item, i| {
        const mr: Rect = .{ .x = deck_x + 10 + @as(f32, @floatFromInt(i)) * (mw + 10), .y = deck_y + 8, .w = mw, .h = 62 };
        const sel = st.mode == item.m;
        const hov = u.hover(mr);
        u.slateBar(mr, 6, ui.rgba(if (sel) style.ui.obs_hi else style.ui.slot, if (sel) 0.95 else 0.78), if (sel) acc else rim, if (sel) 1 else 0, if (hov) 0.8 else 0.0);
        u.label(mr.x + 14, mr.y + 22, 14, .left, if (sel) acc_hi else white, item.name);
        u.label(mr.x + 14, mr.y + 44, 11, .left, dim, item.sub);
        if (u.button(mr)) st.mode = item.m;
    }

    const row2_y = deck_y + 78;
    const sw = (deck_w - 30) * 0.36;
    const ew = deck_w - 30 - sw;
    const style_r: Rect = .{ .x = deck_x + 10, .y = row2_y, .w = sw, .h = 64 };
    u.slate(style_r, 6, ui.rgba(style.ui.slot, 0.86), rim, 0.05);
    u.label(style_r.x + 12, style_r.y + 16, 11, .left, dim, "AI 出招");
    const seg_gap: f32 = 6;
    const seg_w = (sw - 24 - seg_gap) * 0.5;
    const seg_y = style_r.y + 28;
    const seg_h: f32 = 28;
    for ([_]struct { label: []const u8, g: bool }{
        .{ .label = "稳定", .g = true },
        .{ .label = "随机", .g = false },
    }, 0..) |opt, i| {
        const sr: Rect = .{ .x = style_r.x + 12 + @as(f32, @floatFromInt(i)) * (seg_w + seg_gap), .y = seg_y, .w = seg_w, .h = seg_h };
        const sel = st.greedy == opt.g;
        const hov = u.hover(sr);
        u.slate(sr, 4, ui.rgba(if (sel) style.ui.obs_hi else style.ui.obs_bg, if (sel) 0.96 else 0.72), if (sel) acc else rim, if (sel) 0.85 else if (hov) 0.65 else 0.0);
        u.label(sr.x + seg_w * 0.5, sr.y + seg_h * 0.5, 12, .center, if (sel) acc_hi else if (hov) white else dim, opt.label);
        if (u.button(sr)) st.greedy = opt.g;
    }

    const eng_r: Rect = .{ .x = style_r.x + sw + 10, .y = row2_y, .w = ew, .h = 64 };
    u.slate(eng_r, 6, ui.rgba(style.ui.slot, 0.86), rim, 0.05);
    u.label(eng_r.x + 12, eng_r.y + 16, 11, .left, dim, "AI 模型");
    const chk_r: Rect = .{ .x = eng_r.x + ew - 84, .y = eng_r.y + 18, .w = 74, .h = 28 };
    const chk_busy = if (ai_snap) |sn| sn.state == .checking or sn.state == .downloading else false;
    u.slate(chk_r, 4, ui.rgba(style.ui.obs_hi, 0.92), if (chk_busy) rim else acc, if (!chk_busy and u.hover(chk_r)) 0.85 else 0.05);
    u.label(chk_r.x + 37, chk_r.y + 14, 11, .center, if (chk_busy) dim else acc_hi, if (chk_busy) "更新中" else "检查更新");
    if (!chk_busy and u.button(chk_r)) act = .recheck_ai;

    if (ai_snap) |sn| {
        var buf: [48]u8 = undefined;
        if (sn.state == .downloading) {
            const total = @max(@as(u64, 1), sn.total);
            const pct = @as(f32, @floatFromInt(@min(total, sn.done))) * 100.0 / @as(f32, @floatFromInt(total));
            u.print(eng_r.x + 12, eng_r.y + 34, 12, .left, acc_hi, "下载中 {d:.0}% ({d:.1}/{d:.1} MB)", .{ pct, @as(f32, @floatFromInt(sn.done)) / 1e6, @as(f32, @floatFromInt(total)) / 1e6 });
            u.bar(.{ .x = eng_r.x + 12, .y = eng_r.y + 49, .w = ew - 108, .h = 7 }, pct / 100.0, acc);
        } else if (sn.state == .ready_hot) {
            const msg = std.fmt.bufPrint(&buf, "新版 v{d} 已就绪", .{sn.latest_version}) catch "新版已就绪";
            u.label(eng_r.x + 12, eng_r.y + 39, 12, .left, honey, msg);
        } else if (sn.has_policy) {
            const tag = if (sn.tagSlice().len > 0) sn.tagSlice() else "local";
            const msg = std.fmt.bufPrint(&buf, "v{d} · {s}", .{ sn.active_version, tag }) catch "已就绪";
            u.label(eng_r.x + 12, eng_r.y + 39, 12, .left, good, msg);
        } else {
            const msg = switch (sn.state) {
                .checking => "检查更新中...",
                .offline => "离线 · 点击检查更新",
                .incompatible => "版本不兼容",
                .failed => "下载失败 · 点击重试",
                else => "未下载 · 点击获取",
            };
            u.label(eng_r.x + 12, eng_r.y + 39, 12, .left, honey, msg);
        }
    } else {
        u.label(eng_r.x + 12, eng_r.y + 39, 12, .left, dim, "本地模型未启用");
    }

    u.rect(.{ .x = 0, .y = dock_y, .w = u.w, .h = dock_h }, ui.rgba(style.ui.obs_bg, 0.94));
    u.hairline(.{ .x = 0, .y = dock_y, .w = u.w, .h = 1 }, rim);
    if (u.hover(.{ .x = 0, .y = dock_y, .w = u.w, .h = dock_h })) u.captured = true;

    const back_r: Rect = .{ .x = left_x, .y = dock_y + 15, .w = 132, .h = 40 };
    u.slate(back_r, 6, ui.rgba(style.ui.obs_hi, 0.9), rim, if (u.hover(back_r)) 0.85 else 0.0);
    u.label(back_r.x + 66, back_r.y + 20, 14, .center, white, "返回");
    if (u.button(back_r)) act = .back;

    const has_policy = if (ai_snap) |sn| sn.has_policy else false;
    const is_dl = if (ai_snap) |sn| sn.state == .downloading or sn.state == .checking else false;
    var cta_buf: [32]u8 = undefined;
    const cta_label = if (has_policy)
        "开始单挑"
    else if (ai_snap) |sn|
        (if (sn.state == .downloading)
            (std.fmt.bufPrint(&cta_buf, "下载中 {d:.0}%", .{@as(f32, @floatFromInt(@min(@max(@as(u64, 1), sn.total), sn.done))) * 100.0 / @as(f32, @floatFromInt(@max(@as(u64, 1), sn.total)))}) catch "下载中...")
        else if (sn.state == .checking)
            "检查中..."
        else
            "下载模型")
    else
        "开始单挑";

    const go_r: Rect = .{ .x = u.w * 0.5 - 120, .y = dock_y + 13, .w = 240, .h = 44 };
    if (has_policy) {
        if (u.cta(go_r, 8, cta_label, true)) {
            act = .{ .launch = .{ .human_idx = st.human_idx, .ai_idx = st.ai_idx, .mode = st.mode, .greedy = st.greedy } };
        }
    } else if (u.cta(go_r, 8, cta_label, !is_dl)) {
        act = .recheck_ai;
    }

    const rnd_r: Rect = .{ .x = right_x + col_w - 132, .y = dock_y + 15, .w = 132, .h = 40 };
    u.slate(rnd_r, 6, ui.rgba(style.ui.obs_hi, 0.9), rim, if (u.hover(rnd_r)) 0.85 else 0.0);
    u.label(rnd_r.x + 66, rnd_r.y + 20, 14, .center, white, "随机对阵");
    if (u.button(rnd_r)) st.randomize();

    if (tip) |t| draft_mod.drawTooltip(u, t.x, t.y, t.title, t.desc, t.hue);
    return act;
}

fn drawSideColumn(st: *const State, u: *Ui, r: Rect, is_human: bool, tip: *?Tip) ?usize {
    const white = ui.rgba(style.ui.text, 1);
    const dim = ui.rgba(style.ui.dim, 1);
    const acc = ui.rgba(style.ui.obs_accent, 1);
    const rim = ui.rgba(style.ui.obs_rim, 0.9);
    const team_c = ui.rgba(style.team[if (is_human) 0 else 1], 0.95);
    const cur_idx = if (is_human) st.human_idx else st.ai_idx;
    const other_idx = if (is_human) st.ai_idx else st.human_idx;
    const cur_k = cross9_heroes[cur_idx];
    const cur_hd = data.hero(cur_k);

    u.slateBar(r, 8, ui.rgba(style.ui.obs_bg, 0.90), team_c, if (is_human) 1 else 2, 0.06);
    if (u.hover(r)) u.captured = true;

    u.label(r.x + 14, r.y + 20, 14, .left, team_c, if (is_human) "我方英雄" else "AI 英雄");
    draft_mod.fitLabel(u, r.x + r.w - 14, r.y + 20, 148, 13, .right, white, cur_hd.name);
    u.hairline(.{ .x = r.x + 12, .y = r.y + 36, .w = r.w - 24, .h = 1 }, rim);

    const gap: f32 = 8;
    const cw = (r.w - 24 - 2 * gap) / 3.0;
    const ch: f32 = 88;
    const gx0 = r.x + 12;
    const gy0 = r.y + 44;
    var picked: ?usize = null;

    for (cross9_heroes, 0..) |k, i| {
        const col_i: f32 = @floatFromInt(i % 3);
        const row_i: f32 = @floatFromInt(i / 3);
        const cr: Rect = .{ .x = gx0 + col_i * (cw + gap), .y = gy0 + row_i * (ch + gap), .w = cw, .h = ch };
        const hd = data.hero(k);
        const sel = i == cur_idx;
        const other = i == other_idx;
        const hov = u.hover(cr);
        u.slate(
            cr,
            6,
            ui.rgba(if (sel or hov) style.ui.obs_hi else style.ui.slot, if (sel) 0.95 else 0.82),
            if (sel) acc else if (hov) ui.rgba(hd.color, 0.9) else rim,
            if (sel) 1.0 else if (hov) 0.7 else 0.0,
        );
        u.icon(.{ .x = cr.x + (cw - 40) * 0.5, .y = cr.y + 8, .w = 40, .h = 40 }, 20, icons.hero(k), hd.color, 1, if (sel) acc else ui.rgba(hd.color, 0.65));
        draft_mod.fitLabel(u, cr.x + cw * 0.5, cr.y + 62, cw - 8, 12, .center, if (sel or hov) white else dim, hd.name);
        if (sel) {
            u.label(cr.x + cw * 0.5, cr.y + 77, 9.5, .center, acc, if (is_human) "已选" else "AI");
        } else if (other) {
            draft_mod.fitLabel(u, cr.x + cw * 0.5, cr.y + 77, cw - 8, 9.5, .center, dim, if (is_human) "AI(互换)" else "我方(互换)");
        } else {
            draft_mod.fitLabel(u, cr.x + cw * 0.5, cr.y + 77, cw - 8, 9.5, .center, dim, hd.role);
        }
        if (hov) tip.* = .{ .x = cr.x + cw * 0.5, .y = cr.y, .title = hd.name, .desc = hd.passive[1], .hue = hd.color };
        if (u.button(cr)) picked = i;
    }

    const sy = gy0 + 3 * (ch + gap) + 6;
    u.hairline(.{ .x = r.x + 12, .y = sy, .w = r.w - 24, .h = 1 }, rim);
    u.label(r.x + 14, sy + 16, 11, .left, dim, "技能（悬停查看）");
    u.print(r.x + r.w - 14, sy + 16, 11, .right, ui.rgba(cur_hd.color, 1), "{s}", .{cur_hd.role});

    const ks = [_][]const u8{ "Q", "W", "E", "R" };
    const sz: f32 = 48;
    const sgap = (r.w - 24 - 4 * sz) / 3.0;
    const ky = sy + 28;
    for (0..4) |s_i| {
        const ab = cur_hd.abilities[s_i];
        const kr: Rect = .{ .x = r.x + 12 + @as(f32, @floatFromInt(s_i)) * (sz + sgap), .y = ky, .w = sz, .h = sz };
        const khov = u.hover(kr);
        u.slate(kr, 5, ui.rgba(style.ui.obs_hi, 0.9), if (khov) acc else rim, if (khov) 0.9 else 0.0);
        u.icon(.{ .x = kr.x + 4, .y = kr.y + 4, .w = sz - 8, .h = sz - 8 }, 4, icons.ability(ab.style), ab.color, 1, if (khov) acc else ui.rgba(ab.color, 0.5));
        u.shadowed(kr.x + 6, kr.y + 10, 10, .left, white, "{s}", .{ks[s_i]});
        if (khov) tip.* = .{ .x = kr.x + sz * 0.5, .y = kr.y, .title = ab.name, .desc = ab.desc, .hue = ab.color };
    }

    const py = ky + sz + 12;
    u.print(r.x + 14, py, 11, .left, acc, "被动 · {s}", .{cur_hd.passive[0]});
    const avail_h = r.y + r.h - (py + 12);
    if (avail_h >= 34) {
        _ = u.labelWrap(r.x + 14, py + 15, 10.5, r.w - 28, 14, dim, cur_hd.passive[1], true);
    }
    return picked;
}

//! Effect-texture browser (`V` / top bar 特效贴图): every procedural VFX texture, per hero, with channel views.
//! Textures come from the game's `src/vfxtex` (painted at startup, no image files); drawn with ui.frag mode 12.
const std = @import("std");
const ui_kit = @import("ui_kit");
const widgets = @import("widgets.zig");
const state_mod = @import("state.zig");

const vt = ui_kit.vfxtex;
const style = ui_kit.style;
const StudioUi = widgets.StudioUi;
const Rect = widgets.Rect;
const Color = widgets.Color;
const rgba = widgets.rgba;

const view_names = [_][]const u8{ "成品", "形状 R", "热芯 G", "溶解 B", "流动 A", "动态" };
const view_hints = [_][]const u8{
    "按英雄色着色：边缘饱和压暗，热芯沿同一色相提亮（不发白）",
    "R 形状：覆盖度与轮廓",
    "G 热芯：0 用边缘色，1 用提亮色",
    "B 溶解序：数值小的先消失；负值溶解时按它描入",
    "A 流动细节：整层可平铺，沿 u 滚动打散形状",
    "动态：序列帧逐帧播放；单帧贴图演示流动、描入与溶解",
};

fn tintOf(set: usize) [3]f32 {
    return if (set == 0) style.moon else style.hue[set - 1];
}

fn slotName(s: vt.Slot) []const u8 {
    return switch (s) {
        .shared => "通用",
        .A => "普攻",
        .P => "被动",
        .Q => "Q",
        .W => "W",
        .E => "E",
        .R => "R",
        .hit => "受击",
    };
}

/// Draws texture `layer` into `r`. `view` as in VfxBrowse; `time` drives the live view.
pub fn texQuad(u: *ui_kit.ui.Ui, r: Rect, layer: u32, view: u8, tint: [3]f32, time: f32) void {
    const e = vt.entry(layer).e;
    var uv: [4]f32 = .{ 0, 0, 1, 1 };
    var v: f32 = @floatFromInt(view);
    var t: f32 = 0;
    if (view == 5) {
        const loop = @mod(time, 2.4) / 2.4;
        if (e.grid > 1) {
            const g: f32 = @floatFromInt(e.grid);
            const n = g * g;
            const f = if (e.variants) @floor(@mod(time * 1.5, n)) else @floor(loop * n);
            const cx = @mod(f, g);
            const cy = @floor(f / g);
            uv = .{ cx / g, cy / g, (cx + 1) / g, (cy + 1) / g };
            v = 0;
        } else t = loop;
    }
    u.quad(r, uv, .{ tint[0], tint[1], tint[2], 1 }, .{ @floatFromInt(layer), v, t, 0 }, .{ 12, 0, 0, 0 });
}

pub fn draw(su: *StudioUi, st: *state_mod.StudioState, time: f32) void {
    const u = su.u;
    const b = &st.vfx;
    const top: f32 = 50;
    const full: Rect = .{ .x = 8, .y = top, .w = u.w - 16, .h = u.h - top - 8 };
    su.woodPanel(full);
    if (u.hover(full)) u.captured = true;

    // Left: sets.
    const lw: f32 = 168;
    var y: f32 = top + 12;
    u.label(full.x + 12, y + 8, 12.5, .left, widgets.col_honey, "英雄");
    y += 22;
    var total_flip: usize = 0;
    for (vt.sets, 0..) |s, si| {
        for (s.entries) |e| if (e.grid > 1) {
            total_flip += 1;
        };
        const r: Rect = .{ .x = full.x + 10, .y = y, .w = lw - 12, .h = 26 };
        const t = tintOf(si);
        var buf: [64]u8 = undefined;
        const lbl = std.fmt.bufPrint(&buf, "{s}  {d}", .{ s.title, s.entries.len }) catch s.title;
        if (su.pillButton(r, lbl, b.set == si, .{ t[0], t[1], t[2], 1 }, 11.5)) {
            b.set = si;
            b.sel = 0;
            b.scroll = 0;
        }
        y += 30;
    }
    y += 8;
    u.print(full.x + 12, y, 10.5, .left, widgets.col_dim, "共 {d} 张 · 序列帧/变体 {d}", .{ vt.count, total_flip });
    u.label(full.x + 12, y + 16, 10.5, .left, widgets.col_dim, "全部由代码绘制，无图片");
    u.label(full.x + 12, y + 32, 10.5, .left, widgets.col_dim, "← → 选贴图  ↑ ↓ 选英雄");
    u.label(full.x + 12, y + 48, 10.5, .left, widgets.col_dim, "1–6 切视图  V 返回解剖");

    // Right: preview and facts.
    const rw: f32 = @min(380, u.w * 0.32);
    const rx = full.x + full.w - rw - 10;
    const set = &vt.sets[@min(b.set, vt.sets.len - 1)];
    b.sel = @min(b.sel, set.entries.len - 1);
    const e = &set.entries[b.sel];
    const layer: u32 = set.base + @as(u32, @intCast(b.sel));
    const tint = tintOf(b.set);
    su.card(.{ .x = rx, .y = top + 10, .w = rw, .h = full.h - 20 });
    const pv: Rect = .{ .x = rx + 10, .y = top + 20, .w = rw - 20, .h = rw - 20 };
    u.rect(pv, rgba(style.ink, 1));
    texQuad(u, pv, layer, b.view, tint, time);
    var vy = pv.y + pv.h + 8;
    const bw = (rw - 20 - 5 * 4) / 6;
    for (view_names, 0..) |vn, vi| {
        const r: Rect = .{ .x = rx + 10 + @as(f32, @floatFromInt(vi)) * (bw + 4), .y = vy, .w = bw, .h = 24 };
        if (su.pillButton(r, vn, b.view == vi, widgets.col_sprout, 10.5)) b.view = @intCast(vi);
    }
    vy += 32;
    u.label(rx + 12, vy, 14, .left, widgets.col_text, e.name);
    vy += 20;
    u.print(rx + 12, vy, 11, .left, widgets.col_dim, "{s} · {s} · 第 {d} 层 · 256²×4 通道 · 9 级 mip", .{ set.title, slotName(e.slot), layer });
    vy += 16;
    if (e.grid > 1) {
        u.print(rx + 12, vy, 11, .left, widgets.col_dim, "{s}：{d}×{d} = {d} 格", .{ if (e.variants) "随机变体" else "序列帧", e.grid, e.grid, @as(u32, e.grid) * e.grid });
        vy += 16;
    }
    if (e.tile_u) {
        u.label(rx + 12, vy, 11, .left, widgets.col_dim, "沿 u 平铺（长索、链、丝）");
        vy += 16;
    }
    if (e.tile) {
        u.label(rx + 12, vy, 11, .left, widgets.col_dim, "双向平铺遮罩：二维滚动着乘在另一张贴图上");
        vy += 16;
    }
    _ = u.labelWrap(rx + 12, vy + 4, 11, rw - 24, 15, widgets.col_dim, view_hints[b.view], true);

    // Centre: thumbnail grid of the set, each with its four channels underneath.
    const gx = full.x + lw + 8;
    const gw = rx - gx - 10;
    const cell: f32 = 112;
    const gap: f32 = 10;
    const cols: usize = @max(1, @as(usize, @intFromFloat(@floor((gw + gap) / (cell + gap)))));
    u.label(gx + 4, top + 20, 13.5, .left, .{ tint[0], tint[1], tint[2], 1 }, set.title);
    u.print(gx + 4 + u.textWidth(13.5, set.title) + 10, top + 21, 10.5, .left, widgets.col_dim, "{d} 张", .{set.entries.len});
    const area: Rect = .{ .x = gx, .y = top + 36, .w = gw, .h = full.h - 46 };
    if (u.hover(area)) b.scroll = @max(0, b.scroll - su.in.scroll_y * 40);
    const rows = (set.entries.len + cols - 1) / cols;
    const row_h = cell + 16 + 28 + gap;
    b.scroll = @min(b.scroll, @max(0, @as(f32, @floatFromInt(rows)) * row_h - area.h));
    for (set.entries, 0..) |en, i| {
        const cx = gx + @as(f32, @floatFromInt(i % cols)) * (cell + gap);
        const cy = area.y + @as(f32, @floatFromInt(i / cols)) * row_h - b.scroll;
        if (cy + row_h < area.y or cy > area.y + area.h) continue;
        const r: Rect = .{ .x = cx, .y = cy, .w = cell, .h = cell };
        const sel = i == b.sel;
        u.round(.{ .x = r.x - 3, .y = r.y - 3, .w = r.w + 6, .h = r.h + 6 + 16 + 26 }, 4, rgba(style.ink, 0.95), if (sel) .{ tint[0], tint[1], tint[2], 1 } else widgets.col_bark, if (sel) 2 else 1);
        const l: u32 = set.base + @as(u32, @intCast(i));
        texQuad(u, r, l, if (b.view == 5) 5 else 0, tint, time);
        for (0..4) |ch| {
            const q: Rect = .{ .x = cx + @as(f32, @floatFromInt(ch)) * (cell / 4), .y = cy + cell + 16, .w = cell / 4 - 2, .h = cell / 4 - 2 };
            texQuad(u, q, l, @intCast(ch + 1), tint, time);
        }
        u.label(cx + 2, cy + cell + 8, 10, .left, if (sel) widgets.col_text else widgets.col_dim, en.name);
        if (u.button(.{ .x = r.x, .y = r.y, .w = r.w, .h = r.h + 44 })) b.sel = i;
    }
}

/// Keyboard: arrows pick texture / set, 1-6 views.
pub fn key(st: *state_mod.StudioState, k: enum { left, right, up, down }) void {
    const b = &st.vfx;
    const n = vt.sets[b.set].entries.len;
    switch (k) {
        .left => b.sel = if (b.sel == 0) n - 1 else b.sel - 1,
        .right => b.sel = (b.sel + 1) % n,
        .up => {
            b.set = if (b.set == 0) vt.sets.len - 1 else b.set - 1;
            b.sel = 0;
        },
        .down => {
            b.set = (b.set + 1) % vt.sets.len;
            b.sel = 0;
        },
    }
}

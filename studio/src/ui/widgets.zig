//! Studio Immediate-Mode Widget Kit (`ui/widgets.zig`).
//! Built 100% on top of the main game's native `ui_kit.ui.Ui` + `ui_kit.style.ui` forest palette
//! (zero extra shaders, zero external UI dependencies — pine-wood slabs, carved slots, glossy bars, crisp CJK text!).
const std = @import("std");
const ui_kit = @import("ui_kit");

pub const Ui = ui_kit.ui.Ui;
pub const Rect = ui_kit.ui.Rect;
pub const Color = ui_kit.ui.Color;
pub const Align = ui_kit.ui.Align;
pub const style = ui_kit.style;
pub const rgba = ui_kit.ui.rgba;

pub const col_text = rgba(style.ui.text, 1.0);
pub const col_dim = rgba(style.ui.dim, 1.0);
pub const col_sprout = rgba(style.ui.sprout, 1.0);
pub const col_honey = rgba(style.ui.honey, 1.0);
pub const col_moss = rgba(style.ui.moss, 0.96);
pub const col_moss_hi = rgba(style.ui.moss_hi, 1.0);
pub const col_good = rgba(style.ui.good, 1.0);
pub const col_bad = rgba(style.ui.bad, 1.0);
pub const col_bark = rgba(style.ui.bark, 0.92);
pub const col_bark_hi = rgba(style.ui.bark_hi, 0.95);
pub const col_slot = rgba(style.ui.slot, 0.94);
pub const col_ink_bg = rgba(style.ink, 0.86);
pub const col_panel_soft = rgba(style.ui.panel, 0.90);

pub const InputState = struct {
    down: bool = false,
    just_pressed: bool = false,
    just_released: bool = false,
    scroll_y: f32 = 0.0,
    active_slider: u64 = 0,
    any_slider_changed: bool = false,
    slider_committed: bool = false,
};

pub const StudioUi = struct {
    u: *Ui,
    in: *InputState,

    pub fn hashId(label: []const u8) u64 {
        return std.hash.Wyhash.hash(0x57AD10, label);
    }

    pub fn woodPanel(self: *StudioUi, r: Rect) void {
        self.u.panel(r);
    }

    pub fn card(self: *StudioUi, r: Rect) void {
        self.u.round(r, 5, col_panel_soft, col_bark, 1.2);
        if (self.u.hover(r)) self.u.captured = true;
    }

    pub fn subCard(self: *StudioUi, r: Rect) void {
        self.u.round(r, 4, col_slot, rgba(style.ui.bark, 0.55), 1.0);
    }

    /// Compact pill / toggle button. Returns true on click.
    pub fn pillButton(self: *StudioUi, r: Rect, label: []const u8, active: bool, accent: Color, font_sz: f32) bool {
        const hov = self.u.hover(r);
        const bg = if (active)
            Color{ accent[0] * 0.28 + style.ui.panel[0] * 0.72, accent[1] * 0.28 + style.ui.panel[1] * 0.72, accent[2] * 0.28 + style.ui.panel[2] * 0.72, 0.96 }
        else if (hov)
            rgba(style.ui.panel, 0.96)
        else
            rgba(style.ui.slot, 0.88);
        const bd = if (active) accent else if (hov) col_bark_hi else col_bark;
        self.u.round(r, 4, bg, bd, if (active) 1.4 else 1.0);
        const tc = if (active) accent else if (hov) col_text else col_dim;
        self.u.label(r.x + r.w * 0.5, r.y + r.h * 0.5, font_sz, .center, tc, label);
        return self.u.button(r);
    }

    /// Action button with wood-slab look.
    pub fn actionButton(self: *StudioUi, r: Rect, label: []const u8, highlight: bool) bool {
        self.u.slab(r, if (highlight or self.u.hover(r)) 1.0 else 0.0);
        self.u.label(r.x + r.w * 0.5, r.y + r.h * 0.5, 11.5, .center, if (highlight) col_honey else col_sprout, label);
        return self.u.button(r);
    }

    /// Horizontal toggle switch row (`label` on left, crisp ON/OFF pill on right). Returns true when toggled!
    pub fn toggleRow(self: *StudioUi, r: Rect, label: []const u8, value: *bool, accent: Color) bool {
        const hov = self.u.hover(r);
        self.u.round(r, 4, if (hov) rgba(style.ui.panel, 0.92) else rgba(style.ui.slot, 0.72), if (value.*) accent else col_bark, 1.0);
        self.u.label(r.x + 8, r.y + r.h * 0.5, 11.5, .left, if (value.*) col_text else col_dim, label);

        const sw_w: f32 = 42;
        const sw_h: f32 = 17;
        const sw: Rect = .{ .x = r.x + r.w - sw_w - 6, .y = r.y + (r.h - sw_h) * 0.5, .w = sw_w, .h = sw_h };
        self.u.round(sw, 8.5, if (value.*) rgba(.{ accent[0], accent[1], accent[2] }, 0.35) else col_slot, if (value.*) accent else col_bark, 1.0);
        const knob_x = if (value.*) sw.x + sw.w - 15 else sw.x + 2;
        self.u.round(.{ .x = knob_x, .y = sw.y + 2, .w = 13, .h = 13 }, 6.5, if (value.*) accent else col_dim, .{ 0, 0, 0, 0 }, 0);
        if (self.u.button(r)) {
            value.* = !value.*;
            return true;
        }
        return false;
    }

    /// Smooth draggable slider with label, formatted numeric readout, glossy game-bar fill, and thumb knob.
    /// Sets `in.slider_committed = true` when user finishes dragging (or clicks directly on the track) so
    /// heavy geometry rebuilds run crisply without stalling 60fps cursor tracking!
    pub fn slider(
        self: *StudioUi,
        r: Rect,
        id_key: []const u8,
        label: []const u8,
        value: *f32,
        min_v: f32,
        max_v: f32,
        comptime fmt: []const u8,
        scale_disp: f32,
        accent: Color,
    ) bool {
        const id = hashId(id_key);
        const track: Rect = .{ .x = r.x + 2, .y = r.y + 18, .w = r.w - 4, .h = 10 };
        const hit: Rect = .{ .x = r.x, .y = r.y + 13, .w = r.w, .h = 18 };
        const hov = self.u.hover(hit);
        if (hov or self.u.hover(r)) self.u.captured = true;

        var changed = false;
        if (hov and self.in.just_pressed) {
            self.in.active_slider = id;
        }
        if (self.in.active_slider == id) {
            self.u.captured = true;
            if (self.in.down) {
                const t = std.math.clamp((self.u.mx - track.x) / @max(track.w, 1.0), 0.0, 1.0);
                const nv = min_v + (max_v - min_v) * t;
                if (@abs(nv - value.*) > 1e-5) {
                    value.* = nv;
                    changed = true;
                    self.in.any_slider_changed = true;
                }
            }
            if (self.in.just_released or !self.in.down) {
                self.in.active_slider = 0;
                self.in.slider_committed = true;
            }
        }

        const active = (self.in.active_slider == id);
        const t = std.math.clamp((value.* - min_v) / @max(max_v - min_v, 1e-6), 0.0, 1.0);

        // Label + live numeric value
        self.u.label(r.x + 2, r.y + 8, 11.0, .left, if (active or hov) col_text else col_dim, label);
        self.u.print(r.x + r.w - 2, r.y + 8, 11.0, .right, if (active) col_honey else col_sprout, fmt, .{value.* * scale_disp});

        // Slot track + glossy fill using game native ui.frag mode 6!
        self.u.round(track, 4, col_slot, if (active or hov) col_bark_hi else rgba(style.ui.bark, 0.72), 1.0);
        if (t > 0.005) {
            const fill_w = @max(4.0, (track.w - 2.0) * t);
            const edge: Color = .{ @min(accent[0] * 1.35, 1), @min(accent[1] * 1.35, 1), @min(accent[2] * 1.35, 1), 1 };
            self.u.quad(.{ .x = track.x + 1, .y = track.y + 1, .w = fill_w, .h = track.h - 2 }, @splat(0), accent, edge, .{ 6, 3, 0, 0 });
        }
        // Thumb knob
        const kx = track.x + track.w * t;
        self.u.round(
            .{ .x = kx - 5, .y = track.y - 2, .w = 10, .h = track.h + 4 },
            5,
            if (active) col_honey else if (hov) col_text else col_sprout,
            col_slot,
            1.2,
        );
        return changed;
    }

    pub fn sectionHeader(self: *StudioUi, r: Rect, title: []const u8, accent: Color) void {
        self.u.rect(.{ .x = r.x, .y = r.y + r.h * 0.5 - 5, .w = 3, .h = 10 }, accent);
        self.u.label(r.x + 8, r.y + r.h * 0.5, 11.5, .left, accent, title);
        self.u.rect(.{ .x = r.x + 92, .y = r.y + r.h * 0.5, .w = @max(0, r.w - 94), .h = 1 }, rgba(style.ui.bark, 0.55));
    }

    pub fn colorDotLabel(self: *StudioUi, x: f32, y: f32, dot_col: Color, text: []const u8) f32 {
        self.u.round(.{ .x = x, .y = y - 4, .w = 8, .h = 8 }, 4, dot_col, col_slot, 0.8);
        self.u.label(x + 11, y, 10.0, .left, col_dim, text);
        return x + 15 + self.u.textWidth(10.0, text);
    }
};

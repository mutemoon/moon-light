const std = @import("std");
const builtin = @import("builtin");
const c = @import("c");

pub const is_ios = builtin.os.tag == .ios;
pub const is_windows = builtin.os.tag == .windows;
pub const is_macos = builtin.os.tag == .macos;

pub const Key = struct {
    pub const escape: c_int = if (is_ios) 256 else c.GLFW_KEY_ESCAPE;
    pub const enter: c_int = if (is_ios) 257 else c.GLFW_KEY_ENTER;
    pub const tab: c_int = if (is_ios) 258 else c.GLFW_KEY_TAB;
    pub const backspace: c_int = if (is_ios) 259 else c.GLFW_KEY_BACKSPACE;
    pub const space: c_int = if (is_ios) 32 else c.GLFW_KEY_SPACE;
    pub const left_ctrl: c_int = if (is_ios) 341 else c.GLFW_KEY_LEFT_CONTROL;
    pub const left_alt: c_int = if (is_ios) 342 else c.GLFW_KEY_LEFT_ALT;
    pub const left_super: c_int = if (is_ios) 343 else c.GLFW_KEY_LEFT_SUPER;
    pub const q: c_int = if (is_ios) 'Q' else c.GLFW_KEY_Q;
    pub const w: c_int = if (is_ios) 'W' else c.GLFW_KEY_W;
    pub const e: c_int = if (is_ios) 'E' else c.GLFW_KEY_E;
    pub const r: c_int = if (is_ios) 'R' else c.GLFW_KEY_R;
    pub const a: c_int = if (is_ios) 'A' else c.GLFW_KEY_A;
    pub const s: c_int = if (is_ios) 'S' else c.GLFW_KEY_S;
    pub const d: c_int = if (is_ios) 'D' else c.GLFW_KEY_D;
    pub const f: c_int = if (is_ios) 'F' else c.GLFW_KEY_F;
    pub const g: c_int = if (is_ios) 'G' else c.GLFW_KEY_G;
    pub const b: c_int = if (is_ios) 'B' else c.GLFW_KEY_B;
    pub const p: c_int = if (is_ios) 'P' else c.GLFW_KEY_P;
    pub const y: c_int = if (is_ios) 'Y' else c.GLFW_KEY_Y;
    pub const o: c_int = if (is_ios) 'O' else c.GLFW_KEY_O;
    pub const t: c_int = if (is_ios) 'T' else c.GLFW_KEY_T;
    pub const l: c_int = if (is_ios) 'L' else c.GLFW_KEY_L;
    pub const j: c_int = if (is_ios) 'J' else c.GLFW_KEY_J;
    pub const v: c_int = if (is_ios) 'V' else c.GLFW_KEY_V;
    pub const key_1: c_int = if (is_ios) '1' else c.GLFW_KEY_1;
    pub const key_0: c_int = if (is_ios) '0' else c.GLFW_KEY_0;
    pub const right: c_int = if (is_ios) 262 else c.GLFW_KEY_RIGHT;
    pub const left: c_int = if (is_ios) 263 else c.GLFW_KEY_LEFT;
    pub const down: c_int = if (is_ios) 264 else c.GLFW_KEY_DOWN;
    pub const up: c_int = if (is_ios) 265 else c.GLFW_KEY_UP;
    pub const f1: c_int = if (is_ios) 290 else c.GLFW_KEY_F1;
    pub const f2: c_int = if (is_ios) 291 else c.GLFW_KEY_F2;
    pub const f3: c_int = if (is_ios) 292 else c.GLFW_KEY_F3;
    pub const f4: c_int = if (is_ios) 293 else c.GLFW_KEY_F4;
};

pub const TextInputFn = *const fn (?*anyopaque, bool) callconv(.c) void;
pub const ClipboardGetFn = *const fn (?*anyopaque, [*]u8, usize) callconv(.c) usize;
pub const ClipboardSetFn = *const fn (?*anyopaque, [*:0]const u8) callconv(.c) void;

pub const Platform = struct {
    handle: ?*anyopaque = null,
    fb_w: u32 = 1280,
    fb_h: u32 = 720,
    safe_insets: [4]f32 = .{ 0, 0, 0, 0 },
    focused: bool = true,
    active: bool = true,
    thermal: u8 = 0,
    bundle_path: []const u8 = "",
    cache_path: []const u8 = "",
    host_ctx: ?*anyopaque = null,
    on_text_input: ?TextInputFn = null,
    on_clipboard_get: ?ClipboardGetFn = null,
    on_clipboard_set: ?ClipboardSetFn = null,
    clip_buf: [256]u8 = undefined,

    pub fn glfwWindow(p: *const Platform) *c.GLFWwindow {
        return @ptrCast(@alignCast(p.handle.?));
    }

    pub fn framebufferSize(p: *const Platform) struct { w: u32, h: u32 } {
        if (is_ios) return .{ .w = p.fb_w, .h = p.fb_h };
        var w: c_int = 0;
        var h: c_int = 0;
        c.glfwGetFramebufferSize(p.glfwWindow(), &w, &h);
        return .{ .w = @intCast(@max(w, 0)), .h = @intCast(@max(h, 0)) };
    }

    pub fn windowSize(p: *const Platform) struct { w: u32, h: u32 } {
        if (is_ios) return .{ .w = p.fb_w, .h = p.fb_h };
        var w: c_int = 0;
        var h: c_int = 0;
        c.glfwGetWindowSize(p.glfwWindow(), &w, &h);
        return .{ .w = @intCast(@max(w, 1)), .h = @intCast(@max(h, 1)) };
    }

    pub fn cursorPos(p: *const Platform) struct { x: f64, y: f64 } {
        if (is_ios) return .{ .x = 0, .y = 0 };
        var mx: f64 = 0;
        var my: f64 = 0;
        c.glfwGetCursorPos(p.glfwWindow(), &mx, &my);
        return .{ .x = mx, .y = my };
    }

    pub fn mouseDownLeft(p: *const Platform) bool {
        if (is_ios) return false;
        return c.glfwGetMouseButton(p.glfwWindow(), c.GLFW_MOUSE_BUTTON_LEFT) == c.GLFW_PRESS;
    }

    pub fn isFocused(p: *const Platform) bool {
        if (is_ios) return p.active;
        return c.glfwGetWindowAttrib(p.glfwWindow(), c.GLFW_FOCUSED) != 0;
    }

    pub fn waitEvents(_: *const Platform) void {
        if (!is_ios) c.glfwWaitEvents();
    }

    pub fn clipboardGet(p: *Platform) ?[]const u8 {
        if (is_ios) {
            const cb = p.on_clipboard_get orelse return null;
            const n = cb(p.host_ctx, &p.clip_buf, p.clip_buf.len);
            return if (n > 0) p.clip_buf[0..@min(n, p.clip_buf.len)] else null;
        }
        if (c.glfwGetClipboardString(p.glfwWindow())) |s| return std.mem.span(s);
        return null;
    }

    pub fn clipboardSet(p: *const Platform, words: []const u8) void {
        var buf: [256]u8 = undefined;
        const z = std.fmt.bufPrintSentinel(&buf, "{s}", .{words}, 0) catch return;
        if (is_ios) {
            if (p.on_clipboard_set) |cb| cb(p.host_ctx, z);
            return;
        }
        c.glfwSetClipboardString(p.glfwWindow(), z);
    }

    pub fn setTextInput(p: *const Platform, on: bool) void {
        if (is_ios) {
            if (p.on_text_input) |cb| cb(p.host_ctx, on);
        } else if (is_windows) {
            @import("win/window.zig").textInput(on);
        } else if (is_macos) {
            if (p.handle) |w| @import("mac_ime.zig").setTextInput(w, on);
        }
    }

    pub fn detachTextInput(p: *const Platform) void {
        if (is_macos) {
            if (p.handle) |w| @import("mac_ime.zig").detach(w);
        } else {
            p.setTextInput(false);
        }
    }
};

pub fn playScript(
    script: []const u8,
    frame: u64,
    mouse: *?@import("math").Vec2,
    on_key: *const fn (?*anyopaque, c_int, c_int, c_int, c_int) callconv(.c) void,
    on_mouse: *const fn (?*anyopaque, c_int, c_int, c_int) callconv(.c) void,
) !void {
    if (is_ios) return;
    var it = std.mem.tokenizeScalar(u8, script, ' ');
    while (it.next()) |tok| {
        var f = std.mem.splitScalar(u8, tok, ':');
        const at = try std.fmt.parseInt(u64, f.first(), 10);
        const act = f.next() orelse return error.BadScript;
        const a = f.next() orelse return error.BadScript;
        const eq = std.mem.eql;
        if (eq(u8, act, "tap") or eq(u8, act, "down") or eq(u8, act, "up")) {
            const key: c_int = if (eq(u8, a, "ctrl")) Key.left_ctrl else a[0];
            if (at == frame and !eq(u8, act, "up")) on_key(null, key, 0, c.GLFW_PRESS, 0);
            if ((at == frame and eq(u8, act, "up")) or (at + 1 == frame and eq(u8, act, "tap"))) on_key(null, key, 0, c.GLFW_RELEASE, 0);
        } else if (at == frame) {
            mouse.* = .{ .x = try std.fmt.parseFloat(f32, a), .y = try std.fmt.parseFloat(f32, f.next() orelse return error.BadScript) };
            if (eq(u8, act, "click")) on_mouse(null, c.GLFW_MOUSE_BUTTON_LEFT, c.GLFW_PRESS, 0);
            if (eq(u8, act, "rclick")) on_mouse(null, c.GLFW_MOUSE_BUTTON_RIGHT, c.GLFW_PRESS, 0);
        }
    }
}

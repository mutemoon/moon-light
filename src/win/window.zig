//! Win32 window, input and clipboard behind the GLFW calls in include/GLFW/glfw3.h. One window, main thread only.
const std = @import("std");
const c = @import("c");
const vulkan = @import("vulkan.zig");

pub const HWND = *opaque {};
const W = std.unicode.utf8ToUtf16LeStringLiteral;
const Point = extern struct { x: i32 = 0, y: i32 = 0 };
const Rect = extern struct { l: i32 = 0, t: i32 = 0, r: i32 = 0, b: i32 = 0 };
const TrackMouse = extern struct { size: u32 = @sizeOf(TrackMouse), flags: u32, hwnd: HWND, hover_time: u32 = 0 };
const Msg = extern struct { hwnd: ?HWND, message: u32, wp: usize, lp: isize, time: u32, pt: Point, private: u32 };
const WndProc = *const fn (HWND, u32, usize, isize) callconv(.winapi) isize;
const WndClass = extern struct {
    size: u32 = @sizeOf(WndClass),
    style: u32 = 0,
    proc: WndProc,
    cls_extra: i32 = 0,
    wnd_extra: i32 = 0,
    instance: ?*anyopaque,
    icon: ?*anyopaque = null,
    cursor: ?*anyopaque,
    background: ?*anyopaque = null,
    menu: ?[*:0]const u16 = null,
    name: [*:0]const u16,
    icon_small: ?*anyopaque = null,
};
const BitmapInfoHeader = extern struct {
    size: u32 = @sizeOf(BitmapInfoHeader),
    width: i32,
    height: i32,
    planes: u16 = 1,
    bit_count: u16 = 32,
    compression: u32 = 0,
    size_image: u32 = 0,
    x_pels: i32 = 0,
    y_pels: i32 = 0,
    clr_used: u32 = 0,
    clr_important: u32 = 0,
};
const IconInfo = extern struct {
    f_icon: i32 = 0,
    x_hot: u32,
    y_hot: u32,
    hbm_mask: ?*anyopaque,
    hbm_color: ?*anyopaque,
};

extern "kernel32" fn GetModuleHandleW(?[*:0]const u16) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn GlobalAlloc(u32, usize) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn GlobalFree(*anyopaque) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn GlobalLock(*anyopaque) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn GlobalUnlock(*anyopaque) callconv(.winapi) i32;
extern "kernel32" fn GetStdHandle(u32) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn SetStdHandle(u32, *anyopaque) callconv(.winapi) i32;
extern "kernel32" fn CreateFileW([*:0]const u16, u32, u32, ?*anyopaque, u32, u32, ?*anyopaque) callconv(.winapi) *anyopaque;
extern "kernel32" fn GetTempPathW(u32, [*]u16) callconv(.winapi) u32;
extern "gdi32" fn CreateDIBSection(?*anyopaque, *const BitmapInfoHeader, u32, *?*anyopaque, ?*anyopaque, u32) callconv(.winapi) ?*anyopaque;
extern "gdi32" fn CreateBitmap(i32, i32, u32, u32, ?*const anyopaque) callconv(.winapi) ?*anyopaque;
extern "gdi32" fn DeleteObject(*anyopaque) callconv(.winapi) i32;
extern "user32" fn SetProcessDpiAwarenessContext(isize) callconv(.winapi) i32;
extern "user32" fn GetDpiForSystem() callconv(.winapi) u32;
extern "user32" fn AdjustWindowRectExForDpi(*Rect, u32, i32, u32, u32) callconv(.winapi) i32;
extern "user32" fn LoadCursorW(?*anyopaque, usize) callconv(.winapi) ?*anyopaque;
extern "user32" fn SetCursor(?*anyopaque) callconv(.winapi) ?*anyopaque;
extern "user32" fn CreateIconIndirect(*const IconInfo) callconv(.winapi) ?*anyopaque;
extern "user32" fn DestroyIcon(*anyopaque) callconv(.winapi) i32;
extern "user32" fn TrackMouseEvent(*TrackMouse) callconv(.winapi) i32;
extern "user32" fn RegisterClassExW(*const WndClass) callconv(.winapi) u16;
extern "user32" fn CreateWindowExW(u32, [*:0]const u16, [*:0]const u16, u32, i32, i32, i32, i32, ?HWND, ?*anyopaque, ?*anyopaque, ?*anyopaque) callconv(.winapi) ?HWND;
extern "user32" fn DestroyWindow(HWND) callconv(.winapi) i32;
extern "user32" fn ShowWindow(HWND, i32) callconv(.winapi) i32;
extern "user32" fn DefWindowProcW(HWND, u32, usize, isize) callconv(.winapi) isize;
extern "user32" fn TranslateMessage(*const Msg) callconv(.winapi) i32;
extern "user32" fn PeekMessageW(*Msg, ?HWND, u32, u32, u32) callconv(.winapi) i32;
extern "user32" fn DispatchMessageW(*const Msg) callconv(.winapi) isize;
extern "user32" fn MsgWaitForMultipleObjects(u32, ?*anyopaque, i32, u32, u32) callconv(.winapi) u32;
extern "user32" fn GetClientRect(HWND, *Rect) callconv(.winapi) i32;
extern "user32" fn GetCursorPos(*Point) callconv(.winapi) i32;
extern "user32" fn ScreenToClient(HWND, *Point) callconv(.winapi) i32;
extern "user32" fn GetForegroundWindow() callconv(.winapi) ?HWND;
extern "user32" fn SetCapture(HWND) callconv(.winapi) ?HWND;
extern "user32" fn ReleaseCapture() callconv(.winapi) i32;
extern "user32" fn SetWindowPos(HWND, ?HWND, i32, i32, i32, i32, u32) callconv(.winapi) i32;
extern "user32" fn OpenClipboard(?HWND) callconv(.winapi) i32;
extern "user32" fn GetClipboardData(u32) callconv(.winapi) ?*anyopaque;
extern "user32" fn EmptyClipboard() callconv(.winapi) i32;
extern "user32" fn SetClipboardData(u32, *anyopaque) callconv(.winapi) ?*anyopaque;
extern "user32" fn CloseClipboard() callconv(.winapi) i32;
extern "user32" fn MessageBoxW(?HWND, [*:0]const u16, [*:0]const u16, u32) callconv(.winapi) i32;
extern "imm32" fn ImmAssociateContext(HWND, ?*anyopaque) callconv(.winapi) ?*anyopaque;

var hwnd: ?HWND = null;
var visible = true;
var closing = false;
var held: [512]bool = @splat(false);
var buttons: [2]bool = @splat(false);
var on_error: c.GLFWerrorfun = null;
var on_key: c.GLFWkeyfun = null;
var on_mouse: c.GLFWmousebuttonfun = null;
var on_scroll: c.GLFWscrollfun = null;
var on_char: c.GLFWcharfun = null;
var high_half: u16 = 0; // first half of a character outside the basic plane
var on_size: c.GLFWframebuffersizefun = null;
var on_cursor_enter: c.GLFWcursorenterfun = null;
var on_focus: c.GLFWwindowfocusfun = null;
var hovered = false;
var cursor_hidden = false;
var default_cursor: ?*anyopaque = null;
var active_cursor: ?*anyopaque = null;
var clip: [1024]u8 = undefined;

fn win() ?*c.GLFWwindow {
    return @ptrCast(hwnd);
}

/// There is no console: keep stderr (panics, Vulkan errors) in %TEMP%\moon-light.log unless it is redirected.
pub fn keepLog() void {
    const stderr: u32 = @bitCast(@as(i32, -12));
    if (GetStdHandle(stderr)) |h| if (@intFromPtr(h) != std.math.maxInt(usize)) return;
    var path: [300]u16 = undefined;
    const name = W("moon-light.log");
    const n = GetTempPathW(path.len - name.len - 1, &path);
    if (n == 0 or n > path.len - name.len - 1) return;
    @memcpy(path[n..][0..name.len], name);
    path[n + name.len] = 0;
    const h = CreateFileW(path[0 .. n + name.len :0], 0x40000000, 1, null, 2, 0x80, null); // write, share read, replace
    if (@intFromPtr(h) != std.math.maxInt(usize)) _ = SetStdHandle(stderr, h);
}

/// Last words for the player.
pub fn alert(e: anyerror) void {
    var text: [512:0]u16 = undefined;
    const why = switch (e) {
        error.GlfwInit, error.VulkanUnavailable => "没有找到 Vulkan。请到显卡厂商官网安装最新显卡驱动。",
        error.NoSuitableGpu, error.Vulkan, error.NoSrgbSurface => "显卡或驱动不支持 Vulkan 1.3。请安装最新显卡驱动后再试。",
        error.FileNotFound => "缺少 assets.bin 或 terrain.bin。请把压缩包完整解压后再运行。",
        else => "游戏无法继续运行。",
    };
    var utf8: [512]u8 = undefined;
    const s = std.fmt.bufPrint(&utf8, "{s}\n\n{s}", .{ why, @errorName(e) }) catch why;
    const n = std.unicode.utf8ToUtf16Le(&text, s) catch return;
    text[n] = 0;
    _ = MessageBoxW(null, &text, W("月光"), 0x10);
}

fn key(vk: usize, action: c_int) void {
    const k: usize = switch (vk) {
        'A'...'Z', '0'...'9', ' ' => vk,
        0x1B => c.GLFW_KEY_ESCAPE,
        0x0D => c.GLFW_KEY_ENTER,
        0x08 => c.GLFW_KEY_BACKSPACE,
        0x09 => c.GLFW_KEY_TAB,
        0x11 => c.GLFW_KEY_LEFT_CONTROL,
        0x12 => c.GLFW_KEY_LEFT_ALT,
        0x25 => c.GLFW_KEY_LEFT,
        0x26 => c.GLFW_KEY_UP,
        0x27 => c.GLFW_KEY_RIGHT,
        0x28 => c.GLFW_KEY_DOWN,
        else => return,
    };
    if (action == c.GLFW_RELEASE and !held[k]) return;
    held[k] = action != c.GLFW_RELEASE;
    if (on_key) |f| f(win(), @intCast(k), 0, action, 0);
}

var ime: ?*anyopaque = null;
/// The input method is off while playing (it would swallow QWER) and on while a text box is in use.
pub fn textInput(on: bool) void {
    if (hwnd) |h| _ = ImmAssociateContext(h, if (on) ime else null);
}

fn char(unit: u16) void {
    const f = on_char orelse return;
    if (unit & 0xFC00 == 0xD800) {
        high_half = unit;
        return;
    }
    const cp: u32 = if (unit & 0xFC00 == 0xDC00) blk: {
        if (high_half == 0) return;
        break :blk 0x10000 + ((@as(u32, high_half) & 0x3FF) << 10) + (unit & 0x3FF);
    } else unit;
    high_half = 0;
    if (cp >= 32 and cp != 127) f(win(), cp);
}

fn mouse(h: HWND, b: usize, action: c_int) void {
    buttons[b] = action == c.GLFW_PRESS;
    if (action == c.GLFW_PRESS) _ = SetCapture(h) else if (!buttons[0] and !buttons[1]) _ = ReleaseCapture();
    if (on_mouse) |f| f(win(), @intCast(b), action, 0);
}

fn proc(h: HWND, msg: u32, wp: usize, lp: isize) callconv(.winapi) isize {
    switch (msg) {
        0x0010 => closing = true, // close
        0x0014 => return 1, // erase background
        0x0005 => if (on_size) |f| f(win(), @intCast(lp & 0xffff), @intCast((lp >> 16) & 0xffff)),
        0x0007 => if (on_focus) |f| f(win(), 1), // gained focus
        0x0008 => { // lost focus: nothing stays held
            for (&held, 0..) |*d, k| if (d.*) {
                d.* = false;
                if (on_key) |f| f(win(), @intCast(k), 0, c.GLFW_RELEASE, 0);
            };
            buttons = @splat(false);
            if (on_focus) |f| f(win(), 0);
        },
        0x0020 => { // WM_SETCURSOR
            if (@as(u16, @truncate(@as(usize, @bitCast(lp)))) == 1) {
                _ = SetCursor(if (cursor_hidden) null else (active_cursor orelse default_cursor));
                return 1;
            }
            return DefWindowProcW(h, msg, wp, lp);
        },
        0x0024 => { // size limits: a window for contact sheets may exceed the screen
            if (visible) return DefWindowProcW(h, msg, wp, lp);
            const limits: *[10]i32 = @ptrFromInt(@as(usize, @bitCast(lp)));
            limits[8] = 8192;
            limits[9] = 8192;
        },
        0x0100 => key(wp, if (lp & (1 << 30) != 0) c.GLFW_REPEAT else c.GLFW_PRESS),
        0x0102 => char(@truncate(wp)),
        0x0101 => key(wp, c.GLFW_RELEASE),
        0x0105 => { // a key let go while Alt is down
            key(wp, c.GLFW_RELEASE);
            return DefWindowProcW(h, msg, wp, lp);
        },
        0x0112 => return if (wp & 0xfff0 == 0xf100) 0 else DefWindowProcW(h, msg, wp, lp), // Alt must not open the menu
        0x0200 => { // WM_MOUSEMOVE
            if (!hovered) {
                hovered = true;
                var tm: TrackMouse = .{ .flags = 0x00000002, .hwnd = h }; // TME_LEAVE
                _ = TrackMouseEvent(&tm);
                if (on_cursor_enter) |f| f(win(), 1);
            }
        },
        0x02A3 => { // WM_MOUSELEAVE
            hovered = false;
            if (on_cursor_enter) |f| f(win(), 0);
        },
        0x0201, 0x0203 => mouse(h, 0, c.GLFW_PRESS),
        0x0202 => mouse(h, 0, c.GLFW_RELEASE),
        0x0204, 0x0206 => mouse(h, 1, c.GLFW_PRESS),
        0x0205 => mouse(h, 1, c.GLFW_RELEASE),
        0x020A => if (on_scroll) |f| f(win(), 0, @as(f64, @floatFromInt(@as(i16, @bitCast(@as(u16, @truncate(wp >> 16)))))) / 120),
        0x02E0 => { // moved to a screen with another scale
            const r: *const Rect = @ptrFromInt(@as(usize, @bitCast(lp)));
            _ = SetWindowPos(h, null, r.l, r.t, r.r - r.l, r.b - r.t, 0x14);
        },
        else => return DefWindowProcW(h, msg, wp, lp),
    }
    return 0;
}

fn size() Point {
    var r: Rect = .{};
    _ = GetClientRect(hwnd orelse return .{}, &r);
    return .{ .x = r.r, .y = r.b };
}

export fn glfwInit() c_int {
    _ = SetProcessDpiAwarenessContext(-4); // per monitor, v2: window units are pixels
    return @intFromBool(vulkan.load());
}
export fn glfwTerminate() void {}
export fn glfwSetErrorCallback(f: c.GLFWerrorfun) c.GLFWerrorfun {
    on_error = f;
    return null;
}
export fn glfwWindowHint(hint: c_int, value: c_int) void {
    if (hint == c.GLFW_VISIBLE) visible = value != 0;
}
export fn glfwCreateWindow(w: c_int, h: c_int, title: [*:0]const u8, _: ?*anyopaque, _: ?*c.GLFWwindow) ?*c.GLFWwindow {
    const instance = GetModuleHandleW(null);
    default_cursor = LoadCursorW(null, 32512);
    active_cursor = default_cursor;
    const cls: WndClass = .{ .style = 0x3, .proc = proc, .instance = instance, .cursor = default_cursor, .name = W("moon-light") };
    if (RegisterClassExW(&cls) == 0) return null;
    var name: [64:0]u16 = undefined;
    const n = std.unicode.utf8ToUtf16Le(&name, std.mem.span(title)) catch 0;
    name[n] = 0;
    const style: u32 = 0x00CF0000; // overlapped, resizable
    const dpi: i32 = @intCast(GetDpiForSystem());
    var r: Rect = .{ .r = @divTrunc(w * dpi, 96), .b = @divTrunc(h * dpi, 96) };
    _ = AdjustWindowRectExForDpi(&r, style, 0, 0, @intCast(dpi));
    const def: i32 = std.math.minInt(i32);
    hwnd = CreateWindowExW(0, W("moon-light"), &name, style, def, def, r.r - r.l, r.b - r.t, null, null, instance, null) orelse return null;
    // A Chinese input method would swallow Q W E R.
    ime = ImmAssociateContext(hwnd.?, null);
    if (visible) _ = ShowWindow(hwnd.?, 5);
    return win();
}
export fn glfwDestroyWindow(_: ?*c.GLFWwindow) void {
    if (hwnd) |h| _ = DestroyWindow(h);
    hwnd = null;
}
export fn glfwWindowShouldClose(_: ?*c.GLFWwindow) c_int {
    return @intFromBool(closing);
}
export fn glfwPollEvents() void {
    var m: Msg = undefined;
    while (PeekMessageW(&m, null, 0, 0, 1) != 0) {
        _ = TranslateMessage(&m); // key presses become WM_CHAR, input methods included
        _ = DispatchMessageW(&m);
    }
}
/// Returns after 20 ms at the latest, so a minimised client keeps its connection.
export fn glfwWaitEvents() void {
    _ = MsgWaitForMultipleObjects(0, null, 0, 20, 0x04FF);
    glfwPollEvents();
}
export fn glfwSetKeyCallback(_: ?*c.GLFWwindow, f: c.GLFWkeyfun) c.GLFWkeyfun {
    on_key = f;
    return null;
}
export fn glfwSetMouseButtonCallback(_: ?*c.GLFWwindow, f: c.GLFWmousebuttonfun) c.GLFWmousebuttonfun {
    on_mouse = f;
    return null;
}
export fn glfwSetScrollCallback(_: ?*c.GLFWwindow, f: c.GLFWscrollfun) c.GLFWscrollfun {
    on_scroll = f;
    return null;
}
export fn glfwSetCharCallback(_: ?*c.GLFWwindow, f: c.GLFWcharfun) c.GLFWcharfun {
    on_char = f;
    return null;
}
export fn glfwSetFramebufferSizeCallback(_: ?*c.GLFWwindow, f: c.GLFWframebuffersizefun) c.GLFWframebuffersizefun {
    on_size = f;
    return null;
}
export fn glfwSetCursorEnterCallback(_: ?*c.GLFWwindow, f: c.GLFWcursorenterfun) c.GLFWcursorenterfun {
    on_cursor_enter = f;
    return null;
}
export fn glfwSetWindowFocusCallback(_: ?*c.GLFWwindow, f: c.GLFWwindowfocusfun) c.GLFWwindowfocusfun {
    on_focus = f;
    return null;
}
export fn glfwSetInputMode(_: ?*c.GLFWwindow, mode: c_int, value: c_int) void {
    if (mode != c.GLFW_CURSOR) return;
    cursor_hidden = value == c.GLFW_CURSOR_HIDDEN;
    _ = SetCursor(if (cursor_hidden) null else (active_cursor orelse default_cursor));
}
pub fn systemDpi() u32 {
    return GetDpiForSystem();
}
export fn glfwCreateCursor(image: *const c.GLFWimage, xhot: c_int, yhot: c_int) ?*c.GLFWcursor {
    if (image.width <= 0 or image.height <= 0 or image.pixels == null) return null;
    const w: usize = @intCast(image.width);
    const h: usize = @intCast(image.height);
    const bmi: BitmapInfoHeader = .{ .width = image.width, .height = -image.height };
    var bits: ?*anyopaque = null;
    const hbm_color = CreateDIBSection(null, &bmi, 0, &bits, null, 0) orelse return null;
    defer _ = DeleteObject(hbm_color);
    const dst: [*]u8 = @ptrCast(bits orelse return null);
    const src: [*]const u8 = @ptrCast(image.pixels);
    for (0..w * h) |i| {
        const s = i * 4;
        dst[s + 0] = src[s + 2];
        dst[s + 1] = src[s + 1];
        dst[s + 2] = src[s + 0];
        dst[s + 3] = src[s + 3];
    }
    const hbm_mask = CreateBitmap(image.width, image.height, 1, 1, null) orelse return null;
    defer _ = DeleteObject(hbm_mask);
    const ii: IconInfo = .{
        .f_icon = 0,
        .x_hot = @intCast(@max(xhot, 0)),
        .y_hot = @intCast(@max(yhot, 0)),
        .hbm_mask = hbm_mask,
        .hbm_color = hbm_color,
    };
    return @ptrCast(CreateIconIndirect(&ii));
}
export fn glfwDestroyCursor(cur: ?*c.GLFWcursor) void {
    if (cur) |p| _ = DestroyIcon(@ptrCast(p));
}
export fn glfwSetCursor(_: ?*c.GLFWwindow, cur: ?*c.GLFWcursor) void {
    active_cursor = if (cur) |p| @ptrCast(p) else default_cursor;
    if (hovered and !cursor_hidden) _ = SetCursor(active_cursor);
}
export fn glfwGetFramebufferSize(_: ?*c.GLFWwindow, x: *c_int, y: *c_int) void {
    const s = size();
    x.* = s.x;
    y.* = s.y;
}
export fn glfwGetWindowSize(w: ?*c.GLFWwindow, x: *c_int, y: *c_int) void {
    glfwGetFramebufferSize(w, x, y);
}
export fn glfwGetCursorPos(_: ?*c.GLFWwindow, x: *f64, y: *f64) void {
    var p: Point = .{};
    _ = GetCursorPos(&p);
    if (hwnd) |h| _ = ScreenToClient(h, &p);
    x.* = @floatFromInt(p.x);
    y.* = @floatFromInt(p.y);
}
export fn glfwGetMouseButton(_: ?*c.GLFWwindow, b: c_int) c_int {
    return @intFromBool(buttons[@intCast(b)]);
}
export fn glfwGetWindowAttrib(_: ?*c.GLFWwindow, attrib: c_int) c_int {
    return switch (attrib) {
        c.GLFW_HOVERED => @intFromBool(hovered),
        else => @intFromBool(GetForegroundWindow() == hwnd),
    };
}
export fn glfwGetClipboardString(_: ?*c.GLFWwindow) ?[*:0]const u8 {
    if (OpenClipboard(hwnd) == 0) return null;
    defer _ = CloseClipboard();
    const h = GetClipboardData(13) orelse return null; // unicode text
    const p: [*:0]const u16 = @ptrCast(@alignCast(GlobalLock(h) orelse return null));
    defer _ = GlobalUnlock(h);
    const s = std.mem.span(p);
    const n = std.unicode.utf16LeToUtf8(clip[0 .. clip.len - 1], s[0..@min(s.len, 300)]) catch return null;
    clip[n] = 0;
    return clip[0..n :0];
}
export fn glfwSetClipboardString(_: ?*c.GLFWwindow, text: [*:0]const u8) void {
    const s = std.mem.span(text);
    // The clipboard takes over memory it accepts. UTF-16 never needs more units than UTF-8 has bytes.
    const h = GlobalAlloc(2, (s.len + 1) * 2) orelse return;
    const units: [*]u16 = @ptrCast(@alignCast(GlobalLock(h) orelse {
        _ = GlobalFree(h);
        return;
    }));
    const n = std.unicode.utf8ToUtf16Le(units[0..s.len], s) catch 0;
    units[n] = 0;
    _ = GlobalUnlock(h);
    if (OpenClipboard(hwnd) == 0) {
        _ = GlobalFree(h);
        return;
    }
    defer _ = CloseClipboard();
    _ = EmptyClipboard();
    if (SetClipboardData(13, h) == null) _ = GlobalFree(h);
}

var extensions = [_][*:0]const u8{ "VK_KHR_surface", "VK_KHR_win32_surface" };
export fn glfwGetRequiredInstanceExtensions(n: *c_uint) [*][*:0]const u8 {
    n.* = extensions.len;
    return &extensions;
}
const SurfaceInfo = extern struct { sType: c_int = 1000009000, pNext: ?*anyopaque = null, flags: u32 = 0, instance: ?*anyopaque, window: ?HWND };
export fn glfwCreateWindowSurface(instance: c.VkInstance, _: ?*c.GLFWwindow, _: ?*const c.VkAllocationCallbacks, out: *c.VkSurfaceKHR) c.VkResult {
    const f: ?*const fn (c.VkInstance, *const SurfaceInfo, ?*const anyopaque, *c.VkSurfaceKHR) callconv(.c) c.VkResult =
        @ptrCast(c.vkGetInstanceProcAddr(instance, "vkCreateWin32SurfaceKHR"));
    const create = f orelse return c.VK_ERROR_EXTENSION_NOT_PRESENT;
    return create(instance, &.{ .instance = GetModuleHandleW(null), .window = hwnd }, null, out);
}

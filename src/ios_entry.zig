const std = @import("std");
const c = @import("c");
const config = @import("config");
const App = @import("app.zig").App;
const plat_mod = @import("platform.zig");
const touch_mod = @import("touch.zig");
const online = @import("online.zig");
const net_play = @import("net_play.zig");
const ai_weights = @import("rl/weights.zig");
const profile_mod = @import("gfx/profile.zig");
const swapchain = @import("gfx/swapchain.zig");

pub const Handle = struct {
    app: *App,
    threaded: std.Io.Threaded,
    bundle_dir: []u8,
    cache_dir: []u8,
};

export fn moon_init(
    metal_layer: ?*anyopaque,
    fb_w: u32,
    fb_h: u32,
    bundle_path: [*:0]const u8,
    cache_path: [*:0]const u8,
) ?*Handle {
    const gpa = std.heap.c_allocator;
    const h = gpa.create(Handle) catch return null;
    h.threaded = .init(gpa, .{});
    const io = h.threaded.io();
    h.bundle_dir = gpa.dupe(u8, std.mem.span(bundle_path)) catch return null;
    h.cache_dir = gpa.dupe(u8, std.mem.span(cache_path)) catch return null;

    const app = App.init(gpa, io, .{
        .metal_layer = metal_layer,
        .fb_w = fb_w,
        .fb_h = fb_h,
        .bundle_path = h.bundle_dir,
        .cache_path = h.cache_dir,
    }) catch |e| {
        std.debug.print("moon_init failed: {t}\n", .{e});
        return null;
    };
    app.snd.startAt(gpa, io, h.bundle_dir);
    app.ident = net_play.identity(io, h.cache_dir) catch 1;
    if (config.control.len > 0) {
        app.online = online.Online.start(gpa, io, config.control, h.cache_dir) catch null;
    }
    {
        const ai_cache = ai_weights.cacheFolder(gpa, null, h.cache_dir);
        defer if (ai_cache) |p| gpa.free(p);
        app.ai_weights = ai_weights.Store.start(gpa, io, .{
            .url = config.ai_url,
            .key = ai_weights.resolveKey(config.ai_key, @embedFile("release.pub")),
            .cache_dir = ai_cache,
            .bundle_dir = h.bundle_dir,
        }) catch null;
    }
    h.app = app;
    return h;
}

export fn moon_set_text_callback(h: ?*Handle, ctx: ?*anyopaque, cb: ?plat_mod.TextInputFn) void {
    const p = &(h orelse return).app.plat.*;
    p.host_ctx = ctx;
    p.on_text_input = cb;
}

export fn moon_set_clipboard_callbacks(h: ?*Handle, ctx: ?*anyopaque, get_fn: ?plat_mod.ClipboardGetFn, set_fn: ?plat_mod.ClipboardSetFn) void {
    const p = &(h orelse return).app.plat.*;
    p.host_ctx = ctx;
    p.on_clipboard_get = get_fn;
    p.on_clipboard_set = set_fn;
}

export fn moon_frame(h: ?*Handle, dt: f32) void {
    const a = (h orelse return).app;
    if (!a.plat.active) return;
    const clamped = @min(@max(dt, 1e-4), 0.1);
    a.hud.fps = a.hud.fps * 0.95 + 0.05 / clamped;
    a.frame(clamped, true) catch |e| std.debug.print("moon_frame: {t}\n", .{e});
}

export fn moon_resize(h: ?*Handle, fb_w: u32, fb_h: u32, top: f32, left: f32, bottom: f32, right: f32) void {
    const a = (h orelse return).app;
    a.plat.fb_w = fb_w;
    a.plat.fb_h = fb_h;
    a.plat.safe_insets = .{ top, left, bottom, right };
    a.r.needs_resize = true;
}

export fn moon_touch(h: ?*Handle, id: u64, phase: u8, px: f32, py: f32) void {
    const a = (h orelse return).app;
    if (phase > 3) return;
    a.onTouch(id, @enumFromInt(phase), px, py);
}

export fn moon_text_char(h: ?*Handle, cp: u32) void {
    _ = h orelse return;
    if (cp <= 0x10FFFF) App.injectChar(@intCast(cp));
}

export fn moon_text_backspace(h: ?*Handle) void {
    _ = h orelse return;
    App.injectBackspace();
}

export fn moon_set_lifecycle(h: ?*Handle, active: bool) void {
    const a = (h orelse return).app;
    a.plat.active = active;
    a.r.paused = !active;
    if (!active) _ = c.vkDeviceWaitIdle(a.r.dev);
}

export fn moon_set_thermal(h: ?*Handle, level: u8) void {
    const a = (h orelse return).app;
    if (a.plat.thermal == level) return;
    a.plat.thermal = level;
    a.r.profile = profile_mod.Profile.mobile_smooth.forThermal(level);
    a.r.needs_resize = true;
}

export fn moon_deinit(h: ?*Handle) void {
    const ptr = h orelse return;
    const gpa = std.heap.c_allocator;
    ptr.app.deinit();
    ptr.threaded.deinit();
    gpa.free(ptr.bundle_dir);
    gpa.free(ptr.cache_dir);
    gpa.destroy(ptr);
}

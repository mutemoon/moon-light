const std = @import("std");
const builtin = @import("builtin");

extern "kernel32" fn LoadLibraryW([*:0]const u16) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn GetProcAddress(*anyopaque, [*:0]const u8) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn FreeLibrary(*anyopaque) callconv(.winapi) i32;

pub const SharedLib = struct {
    handle: if (builtin.os.tag == .windows) *anyopaque else std.DynLib,

    pub fn open(gpa: std.mem.Allocator, path_utf8: []const u8) !SharedLib {
        if (builtin.os.tag == .windows) {
            const wpath = try std.unicode.utf8ToUtf16LeAllocZ(gpa, path_utf8);
            defer gpa.free(wpath);
            return .{ .handle = LoadLibraryW(wpath.ptr) orelse return error.DllLoadFailed };
        }
        return .{ .handle = try std.DynLib.open(path_utf8) };
    }
    pub fn close(self: *SharedLib) void {
        if (builtin.os.tag == .windows) _ = FreeLibrary(self.handle) else self.handle.close();
    }
    pub fn lookup(self: *SharedLib, comptime T: type, name: [:0]const u8) ?T {
        if (builtin.os.tag == .windows) {
            return @ptrCast(@alignCast(GetProcAddress(self.handle, name.ptr) orelse return null));
        }
        return self.handle.lookup(T, name);
    }
};

pub const RgbImage = struct {
    gpa: std.mem.Allocator,
    rgb: []u8,
    w: u32,
    h: u32,

    pub fn deinit(self: *RgbImage) void {
        self.gpa.free(self.rgb);
    }
};

pub fn writeFastPng(gpa: std.mem.Allocator, io: std.Io, path: []const u8, rgb: []const u8, w: u32, h: u32) !void {
    const row_bytes: usize = @as(usize, w) * 3 + 1;
    const raw_len: usize = row_bytes * @as(usize, h);
    const raw = try gpa.alloc(u8, raw_len);
    defer gpa.free(raw);
    var s1: u32 = 1;
    var s2: u32 = 0;
    for (0..h) |y| {
        const dst = raw[y * row_bytes ..][0..row_bytes];
        dst[0] = 0;
        @memcpy(dst[1..], rgb[y * @as(usize, w) * 3 ..][0 .. @as(usize, w) * 3]);
        for (dst) |b| {
            s1 += b;
            if (s1 >= 65521) s1 -= 65521;
            s2 += s1;
            if (s2 >= 65521) s2 -= 65521;
        }
    }
    const max_blk: usize = 65535;
    const idat = try gpa.alloc(u8, 2 + raw_len + ((raw_len + max_blk - 1) / max_blk) * 5 + 4);
    defer gpa.free(idat);
    idat[0] = 0x78;
    idat[1] = 0x01;
    var pos: usize = 2;
    var off: usize = 0;
    while (off < raw_len) {
        const blen: u16 = @intCast(@min(raw_len - off, max_blk));
        idat[pos] = if (off + blen >= raw_len) 1 else 0;
        std.mem.writeInt(u16, idat[pos + 1 ..][0..2], blen, .little);
        std.mem.writeInt(u16, idat[pos + 3 ..][0..2], ~blen, .little);
        pos += 5;
        @memcpy(idat[pos .. pos + blen], raw[off .. off + blen]);
        pos += blen;
        off += blen;
    }
    std.mem.writeInt(u32, idat[pos..][0..4], (s2 << 16) | s1, .big);
    pos += 4;

    if (std.mem.lastIndexOfAny(u8, path, "/\\")) |slash| std.Io.Dir.cwd().createDirPath(io, path[0..slash]) catch {};
    const f = try std.Io.Dir.cwd().createFile(io, path, .{});
    defer f.close(io);
    var wbuf: [16384]u8 = undefined;
    var fw = f.writer(io, &wbuf);
    const o = &fw.interface;
    try o.writeAll("\x89PNG\r\n\x1a\n");
    var hdr: [13]u8 = .{ 0, 0, 0, 0, 0, 0, 0, 0, 8, 2, 0, 0, 0 };
    std.mem.writeInt(u32, hdr[0..4], w, .big);
    std.mem.writeInt(u32, hdr[4..8], h, .big);
    try writeChunk(o, "IHDR", &hdr);
    try writeChunk(o, "IDAT", idat[0..pos]);
    try writeChunk(o, "IEND", "");
    try o.flush();
}

fn writeChunk(o: *std.Io.Writer, tag: *const [4]u8, data: []const u8) !void {
    try o.writeInt(u32, @intCast(data.len), .big);
    try o.writeAll(tag);
    try o.writeAll(data);
    var crc: std.hash.Crc32 = .init();
    crc.update(tag);
    crc.update(data);
    try o.writeInt(u32, crc.final(), .big);
}

const GdiplusStartupInput = extern struct { GdiplusVersion: u32 = 1, DebugEventCallback: ?*anyopaque = null, SuppressBackgroundThread: i32 = 0, SuppressExternalCodecs: i32 = 0 };
const GpRect = extern struct { x: i32, y: i32, w: i32, h: i32 };
const BitmapData = extern struct { width: u32 = 0, height: u32 = 0, stride: i32 = 0, pixel_format: i32 = 0, scan0: ?[*]u8 = null, reserved: usize = 0 };

pub fn loadImageRgb(gpa: std.mem.Allocator, path_utf8: []const u8) ?RgbImage {
    if (builtin.os.tag != .windows) return null;
    var lib = SharedLib.open(gpa, "gdiplus.dll") catch return null;
    defer lib.close();
    const pStartup = lib.lookup(*const fn (*usize, *const GdiplusStartupInput, ?*anyopaque) callconv(.winapi) i32, "GdiplusStartup") orelse return null;
    const pShutdown = lib.lookup(*const fn (usize) callconv(.winapi) void, "GdiplusShutdown") orelse return null;
    const pLoad = lib.lookup(*const fn ([*:0]const u16, *?*anyopaque) callconv(.winapi) i32, "GdipCreateBitmapFromFile") orelse return null;
    const pDispose = lib.lookup(*const fn (?*anyopaque) callconv(.winapi) i32, "GdipDisposeImage") orelse return null;
    const pGetW = lib.lookup(*const fn (?*anyopaque, *u32) callconv(.winapi) i32, "GdipGetImageWidth") orelse return null;
    const pGetH = lib.lookup(*const fn (?*anyopaque, *u32) callconv(.winapi) i32, "GdipGetImageHeight") orelse return null;
    const pLock = lib.lookup(*const fn (?*anyopaque, *const GpRect, u32, i32, *BitmapData) callconv(.winapi) i32, "GdipBitmapLockBits") orelse return null;
    const pUnlock = lib.lookup(*const fn (?*anyopaque, *BitmapData) callconv(.winapi) i32, "GdipBitmapUnlockBits") orelse return null;

    var token: usize = 0;
    const inp: GdiplusStartupInput = .{};
    if (pStartup(&token, &inp, null) != 0) return null;
    defer pShutdown(token);
    const wpath = std.unicode.utf8ToUtf16LeAllocZ(gpa, path_utf8) catch return null;
    defer gpa.free(wpath);
    var bmp: ?*anyopaque = null;
    if (pLoad(wpath.ptr, &bmp) != 0 or bmp == null) return null;
    defer _ = pDispose(bmp);
    var iw: u32 = 0;
    var ih: u32 = 0;
    if (pGetW(bmp, &iw) != 0 or pGetH(bmp, &ih) != 0 or iw == 0 or ih == 0) return null;
    const rect: GpRect = .{ .x = 0, .y = 0, .w = @intCast(iw), .h = @intCast(ih) };
    var bd: BitmapData = .{};
    if (pLock(bmp, &rect, 1, 0x21808, &bd) != 0 or bd.scan0 == null) return null;
    defer _ = pUnlock(bmp, &bd);

    const out = gpa.alloc(u8, @as(usize, iw) * ih * 3) catch return null;
    const base = bd.scan0.?;
    for (0..ih) |y| {
        const row_off: isize = @as(isize, @intCast(y)) * bd.stride;
        const src_row: [*]const u8 = if (row_off >= 0) base + @as(usize, @intCast(row_off)) else base - @as(usize, @intCast(-row_off));
        const dst_row = out[y * @as(usize, iw) * 3 ..][0 .. @as(usize, iw) * 3];
        for (0..iw) |x| dst_row[x * 3 ..][0..3].* = .{ src_row[x * 3 + 2], src_row[x * 3 + 1], src_row[x * 3] };
    }
    return .{ .gpa = gpa, .rgb = out, .w = iw, .h = ih };
}

fn bilerpAxis(coord: f32, limit: u32) struct { a0: u32, a1: u32, w: f32 } {
    const k0: u32 = @intFromFloat(@max(0.0, @min(@floor(coord), @as(f32, @floatFromInt(limit)))));
    return .{ .a0 = k0, .a1 = @min(k0 + 1, limit), .w = std.math.clamp(coord - @as(f32, @floatFromInt(k0)), 0.0, 1.0) };
}

pub fn stitchSideBySide(gpa: std.mem.Allocator, ref_img: *const RgbImage, render_rgb: []const u8, render_w: u32, render_h: u32) !RgbImage {
    const aspect = @as(f32, @floatFromInt(ref_img.w)) / @as(f32, @floatFromInt(@max(ref_img.h, 1)));
    const max_ref_w = @max(@as(u32, 256), (render_w * 3) / 4);
    var ref_dw: u32 = @intFromFloat(@round(@as(f32, @floatFromInt(render_h)) * aspect));
    var ref_dh: u32 = render_h;
    if (ref_dw > max_ref_w) {
        ref_dw = max_ref_w;
        ref_dh = @max(@as(u32, 64), @as(u32, @intFromFloat(@round(@as(f32, @floatFromInt(ref_dw)) / @max(aspect, 0.1)))));
    }
    const pad_y: u32 = (render_h -| ref_dh) / 2;
    const div_w: u32 = 4;
    const out_w: u32 = ref_dw + div_w + render_w;
    const out = try gpa.alloc(u8, @as(usize, out_w) * render_h * 3);
    var i: usize = 0;
    while (i < out.len) : (i += 3) out[i..][0..3].* = .{ 22, 25, 30 };

    const sx_scale = @as(f32, @floatFromInt(ref_img.w)) / @as(f32, @floatFromInt(@max(ref_dw, 1)));
    const sy_scale = @as(f32, @floatFromInt(ref_img.h)) / @as(f32, @floatFromInt(@max(ref_dh, 1)));
    for (0..ref_dh) |dy| {
        const y = bilerpAxis((@as(f32, @floatFromInt(dy)) + 0.5) * sy_scale - 0.5, ref_img.h - 1);
        const dst_row = out[((dy + pad_y) * out_w) * 3 ..];
        for (0..ref_dw) |dx| {
            const x = bilerpAxis((@as(f32, @floatFromInt(dx)) + 0.5) * sx_scale - 0.5, ref_img.w - 1);
            const c00 = ref_img.rgb[(y.a0 * ref_img.w + x.a0) * 3 ..][0..3];
            const c10 = ref_img.rgb[(y.a0 * ref_img.w + x.a1) * 3 ..][0..3];
            const c01 = ref_img.rgb[(y.a1 * ref_img.w + x.a0) * 3 ..][0..3];
            const c11 = ref_img.rgb[(y.a1 * ref_img.w + x.a1) * 3 ..][0..3];
            inline for (0..3) |ch| {
                const top = @as(f32, @floatFromInt(c00[ch])) * (1.0 - x.w) + @as(f32, @floatFromInt(c10[ch])) * x.w;
                const bot = @as(f32, @floatFromInt(c01[ch])) * (1.0 - x.w) + @as(f32, @floatFromInt(c11[ch])) * x.w;
                dst_row[dx * 3 + ch] = @intFromFloat(std.math.clamp(top * (1.0 - y.w) + bot * y.w + 0.5, 0.0, 255.0));
            }
        }
    }
    for (0..render_h) |y| {
        const div_off = (y * out_w + ref_dw) * 3;
        for (0..div_w) |d| out[div_off + d * 3 ..][0..3].* = .{ 212, 172, 92 };
        const dst_off = (y * out_w + ref_dw + div_w) * 3;
        @memcpy(out[dst_off .. dst_off + render_w * 3], render_rgb[y * render_w * 3 ..][0 .. render_w * 3]);
    }
    return .{ .gpa = gpa, .rgb = out, .w = out_w, .h = render_h };
}

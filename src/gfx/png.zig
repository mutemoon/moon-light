//! Minimal PNG writer (RGB8).
const std = @import("std");

pub fn write(gpa: std.mem.Allocator, io: std.Io, path: []const u8, rgb: []const u8, w: u32, h: u32) !void {
    var raw: std.Io.Writer.Allocating = try .initCapacity(gpa, 1 << 20);
    defer raw.deinit();
    const win = try gpa.alloc(u8, std.compress.flate.max_window_len * 2);
    defer gpa.free(win);
    var z = try std.compress.flate.Compress.init(&raw.writer, win, .zlib, .fastest);
    for (0..h) |y| {
        try z.writer.writeByte(0);
        try z.writer.writeAll(rgb[y * w * 3 ..][0 .. w * 3]);
    }
    try z.finish();

    const f = try std.Io.Dir.cwd().createFile(io, path, .{});
    defer f.close(io);
    var buf: [8192]u8 = undefined;
    var fw = f.writer(io, &buf);
    const o = &fw.interface;
    try o.writeAll("\x89PNG\r\n\x1a\n");
    var hdr: [13]u8 = .{ 0, 0, 0, 0, 0, 0, 0, 0, 8, 2, 0, 0, 0 };
    std.mem.writeInt(u32, hdr[0..4], w, .big);
    std.mem.writeInt(u32, hdr[4..8], h, .big);
    try chunk(o, "IHDR", &hdr);
    try chunk(o, "IDAT", raw.written());
    try chunk(o, "IEND", "");
    try o.flush();
}

fn chunk(o: *std.Io.Writer, tag: *const [4]u8, data: []const u8) !void {
    try o.writeInt(u32, @intCast(data.len), .big);
    try o.writeAll(tag);
    try o.writeAll(data);
    var crc: std.hash.Crc32 = .init();
    crc.update(tag);
    crc.update(data);
    try o.writeInt(u32, crc.final(), .big);
}

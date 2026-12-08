//! Pipes raw 60fps BGRA frames straight into `ffmpeg` to encode an H.264 MP4 without temporary PNGs.
const std = @import("std");

pub const Video = struct {
    io: std.Io,
    child: std.process.Child,
    expected_bytes: usize,

    pub fn init(gpa: std.mem.Allocator, io: std.Io, out_path: []const u8, w: u32, h: u32) !Video {
        return initFps(gpa, io, out_path, w, h, 60.0);
    }

    pub fn initFps(gpa: std.mem.Allocator, io: std.Io, out_path: []const u8, w: u32, h: u32, fps: f32) !Video {
        const size = try std.fmt.allocPrint(gpa, "{d}x{d}", .{ w, h });
        defer gpa.free(size);
        const fps_str = try std.fmt.allocPrint(gpa, "{d:.3}", .{@max(fps, 1.0)});
        defer gpa.free(fps_str);
        const child = try std.process.spawn(io, .{
            .argv = &.{
                "ffmpeg", "-y", "-loglevel", "error",
                "-f", "rawvideo", "-pix_fmt", "bgra", "-s", size, "-r", fps_str, "-i", "pipe:0",
                "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", out_path,
            },
            .stdin = .pipe,
            .stdout = .ignore,
            .stderr = .inherit,
        });
        return .{ .io = io, .child = child, .expected_bytes = @as(usize, w) * h * 4 };
    }

    pub fn pushFrame(v: *Video, bgra: []const u8) !void {
        std.debug.assert(bgra.len == v.expected_bytes);
        try v.child.stdin.?.writeStreamingAll(v.io, bgra);
    }

    pub fn finish(v: *Video) !void {
        if (v.child.stdin) |f| {
            f.close(v.io);
            v.child.stdin = null;
        }
        const term = try v.child.wait(v.io);
        if (!term.success()) return error.FfmpegFailed;
    }

    pub fn abort(v: *Video) void {
        v.child.kill(v.io);
    }
};

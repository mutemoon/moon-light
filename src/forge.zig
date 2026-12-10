//! Where the meshes come from. A build tree has them as files. A package ships only the program, which sculpts them on
//! first start, on a thread of its own, and keeps them in the user's cache until a build with other meshes arrives.
const std = @import("std");
const builtin = @import("builtin");
const config = @import("config");
const Meter = @import("sculpt/meter.zig").Meter;
const Dir = std.Io.Dir;

pub const Blobs = struct {
    meshes: []u8,
    land: []u8,
    pub fn free(b: Blobs, gpa: std.mem.Allocator) void {
        gpa.free(b.meshes);
        gpa.free(b.land);
    }
};
const asset_key = if (config.forge) @embedFile("asset_key") else "none";
const names = [_][]const u8{ "assets.bin", "terrain.bin" };
/// Every file this module keeps is called this, so that old ones can be told apart and removed.
const prefix = "meshes-";
const magic = "MOONMESH";

/// The files a build leaves beside itself, or inside an iOS app bundle.
pub fn built(gpa: std.mem.Allocator, io: std.Io, bundle_dir: []const u8) !Blobs {
    const meshes = try builtFile(gpa, io, bundle_dir, names[0]);
    errdefer gpa.free(meshes);
    return .{ .meshes = meshes, .land = try builtFile(gpa, io, bundle_dir, names[1]) };
}
fn builtFile(gpa: std.mem.Allocator, io: std.Io, bundle_dir: []const u8, comptime name: []const u8) ![]u8 {
    if (bundle_dir.len > 0) {
        const p = try std.fs.path.join(gpa, &.{ bundle_dir, name });
        defer gpa.free(p);
        if (Dir.cwd().readFileAlloc(io, p, gpa, .unlimited)) |buf| return buf else |_| {}
    }
    const dir = try std.process.executableDirPathAlloc(io, gpa);
    defer gpa.free(dir);
    for ([_][]const u8{ "", ".." }) |up| {
        const path = try std.fs.path.join(gpa, &.{ dir, up, name });
        defer gpa.free(path);
        return Dir.cwd().readFileAlloc(io, path, gpa, .unlimited) catch continue;
    }
    return Dir.cwd().readFileAlloc(io, "zig-out/" ++ name, gpa, .unlimited);
}

pub const Forge = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    /// Folder of the cache, or null to keep nothing.
    folder: ?[]u8,
    meter: Meter = .{},
    state: std.atomic.Value(State) = .init(.working),
    result: ?Blobs = null,
    thread: ?std.Thread = null,
    pub const State = enum(u8) { working, done, failed };

    /// Only for packages (`config.forge`). `cache_path` (if non-empty, e.g. iOS) or `env` finds the user's cache folder.
    pub fn start(gpa: std.mem.Allocator, io: std.Io, env: ?*const std.process.Environ.Map, cache_path: []const u8) !*Forge {
        const f = try gpa.create(Forge);
        errdefer gpa.destroy(f);
        const folder = if (cache_path.len > 0)
            (std.fs.path.join(gpa, &.{ cache_path, "forge" }) catch null)
        else if (env) |e|
            cacheFolder(gpa, e)
        else
            null;
        f.* = .{ .gpa = gpa, .io = io, .folder = folder };
        f.thread = try std.Thread.spawn(.{}, work, .{f});
        return f;
    }
    pub fn finish(f: *Forge) void {
        f.meter.stop.store(true, .release);
        if (f.thread) |t| t.join();
        if (f.result) |r| r.free(f.gpa);
        if (f.folder) |x| f.gpa.free(x);
        f.gpa.destroy(f);
    }
    /// 0..1
    pub fn progress(f: *const Forge) f32 {
        const total = f.meter.total.load(.monotonic);
        if (total == 0) return 0;
        return @as(f32, @floatFromInt(f.meter.done.load(.monotonic))) / @as(f32, @floatFromInt(total));
    }

    fn work(f: *Forge) void {
        if (f.load()) |b| {
            f.result = b;
        } else |_| {
            f.result = f.make() catch |e| {
                if (e != error.Stopped) std.debug.print("forge: {t}\n", .{e});
                f.state.store(.failed, .release);
                return;
            };
            f.save(f.result.?) catch |e| std.debug.print("forge: not kept: {t}\n", .{e});
        }
        f.state.store(.done, .release);
    }

    fn make(f: *Forge) !Blobs {
        // Ordinary builds read files and need not compile the sculptor.
        if (!config.forge) return error.NotAPackage;
        const land = try @import("sculpt/terrain.zig").make(f.gpa, &f.meter);
        errdefer f.gpa.free(land);
        return .{ .land = land, .meshes = try @import("sculpt/main.zig").make(f.gpa, f.io, &f.meter) };
    }

    const file_name = prefix ++ asset_key ++ ".bin";
    const Head = extern struct { magic: [8]u8, meshes: u64, land: u64, sum: u64 };
    fn sum(b: Blobs) u64 {
        var h: std.hash.XxHash3 = .init(0);
        h.update(b.meshes);
        h.update(b.land);
        return h.final();
    }

    fn load(f: *Forge) !Blobs {
        var dir = try Dir.cwd().openDir(f.io, f.folder orelse return error.NoCache, .{});
        defer dir.close(f.io);
        const all = try dir.readFileAlloc(f.io, file_name, f.gpa, .unlimited);
        defer f.gpa.free(all);
        const h = @sizeOf(Head);
        if (all.len < h) return error.Damaged;
        const head = std.mem.bytesToValue(Head, all[0..h]);
        if (!std.mem.eql(u8, &head.magic, magic) or head.meshes > all.len or head.land > all.len or h + head.meshes + head.land != all.len) return error.Damaged;
        const split = h + @as(usize, @intCast(head.meshes));
        const view: Blobs = .{ .meshes = all[h..split], .land = all[split..] };
        if (sum(view) != head.sum) return error.Damaged;
        const meshes = try f.gpa.dupe(u8, view.meshes);
        errdefer f.gpa.free(meshes);
        return .{ .meshes = meshes, .land = try f.gpa.dupe(u8, view.land) };
    }
    fn save(f: *Forge, b: Blobs) !void {
        const folder = f.folder orelse return error.NoCache;
        try Dir.cwd().createDirPath(f.io, folder);
        var dir = try Dir.cwd().openDir(f.io, folder, .{ .iterate = true });
        defer dir.close(f.io);
        const tmp = prefix ++ "new";
        {
            var file = try dir.createFile(f.io, tmp, .{});
            defer file.close(f.io);
            const head: Head = .{ .magic = magic.*, .meshes = b.meshes.len, .land = b.land.len, .sum = sum(b) };
            for ([_][]const u8{ std.mem.asBytes(&head), b.meshes, b.land }) |part| try file.writeStreamingAll(f.io, part);
        }
        try dir.rename(tmp, dir, file_name, f.io);
        var it = dir.iterate();
        while (try it.next(f.io)) |e| {
            if (std.mem.startsWith(u8, e.name, prefix) and !std.mem.eql(u8, e.name, file_name)) dir.deleteFile(f.io, e.name) catch {};
        }
    }

    fn cacheFolder(gpa: std.mem.Allocator, env: *const std.process.Environ.Map) ?[]u8 {
        const parts: [2][]const u8 = switch (builtin.os.tag) {
            .windows => .{ env.get("LOCALAPPDATA") orelse return null, "moon-light" },
            .macos, .ios => .{ env.get("HOME") orelse return null, "Library/Caches/cn.mutemoon.moba" },
            else => .{ env.get("HOME") orelse return null, ".cache/moon-light" },
        };
        return std.fs.path.join(gpa, &parts) catch null;
    }
};

/// Packages once shipped the meshes; an updated one has no use for them.
pub fn dropShipped(io: std.Io, root: []const u8) void {
    var dir = Dir.cwd().openDir(io, root, .{}) catch return;
    defer dir.close(io);
    for (names) |n| {
        dir.deleteFile(io, n) catch {};
        var buf: [32]u8 = undefined;
        dir.deleteFile(io, std.fmt.bufPrint(&buf, "{s}.old", .{n}) catch continue) catch {};
    }
}

/// Package scripts and CI: build, keep, and read back the meshes without a window.
pub fn selfTest(gpa: std.mem.Allocator, io: std.Io, env: *const std.process.Environ.Map) !void {
    const f = try Forge.start(gpa, io, env, "");
    defer f.finish();
    f.thread.?.join();
    f.thread = null;
    if (f.state.load(.acquire) != .done) return error.ForgeFailed;
    const kept = try f.load();
    defer kept.free(gpa);
    if (Forge.sum(kept) != Forge.sum(f.result.?)) return error.Damaged;
    std.debug.print("{{\"ok\":true,\"key\":\"{s}\",\"meshes\":{d},\"land\":{d},\"forged\":{d}}}\n", .{ asset_key, kept.meshes.len, kept.land.len, f.meter.done.load(.monotonic) });
}

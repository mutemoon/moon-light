//! Mandatory updates. A signed list names every file of the newest build; only files that differ are fetched, checked,
//! and swapped in together, then the game restarts. Nothing is trusted that the release key has not signed.
const std = @import("std");
const builtin = @import("builtin");
const Ed25519 = std.crypto.sign.Ed25519;
const Sha256 = std.crypto.hash.sha2.Sha256;
const Dir = std.Io.Dir;

pub const File = struct { path: []const u8, size: u64, sha256: []const u8 };
pub const Manifest = struct { platform: []const u8, build: u32, files: []const File };

pub const platform = @tagName(builtin.os.tag) ++ "-" ++ @tagName(builtin.cpu.arch);
const stage = ".update";
const old = ".old";

pub const State = enum(u8) { off, checking, current, unreachable_, fetching, installing, ready, failed };
pub const Problem = enum(u8) { none, read_only, translocated, damaged, network };

pub const Options = struct { url: []const u8, key: [32]u8, build: u32, root: []const u8, platform: []const u8 = platform };

/// Relative, inside the game, and meaning the same on every system.
pub fn safePath(p: []const u8) bool {
    if (p.len == 0 or p.len > 200 or p[0] == '/') return false;
    var it = std.mem.splitScalar(u8, p, '/');
    while (it.next()) |part| {
        if (part.len == 0 or part[0] == ' ' or std.mem.eql(u8, part, ".") or std.mem.eql(u8, part, "..") or part[part.len - 1] == '.') return false;
        if (std.ascii.eqlIgnoreCase(part, stage)) return false;
        for (part) |c| if (c < 32 or std.mem.indexOfScalar(u8, "\\:*?\"<>|", c) != null) return false;
    }
    return true;
}

pub fn verify(list: []const u8, sig: []const u8, key: [32]u8) error{Forged}!void {
    if (sig.len != 64) return error.Forged;
    const pk = Ed25519.PublicKey.fromBytes(key) catch return error.Forged;
    Ed25519.Signature.fromBytes(sig[0..64].*).verify(list, pk) catch return error.Forged;
}

pub const Updater = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    o: Options,
    thread: ?std.Thread = null,
    state: std.atomic.Value(State) = .init(.checking),
    problem: std.atomic.Value(Problem) = .init(.none),
    done: std.atomic.Value(u64) = .init(0),
    total: std.atomic.Value(u64) = .init(0),
    stop: std.atomic.Value(bool) = .init(false),
    again: std.atomic.Value(bool) = .init(false),
    /// A match is on: no new checks until it ends.
    hold: std.atomic.Value(bool) = .init(false),

    pub fn start(gpa: std.mem.Allocator, io: std.Io, o: Options) !*Updater {
        const u = try gpa.create(Updater);
        u.* = .{ .gpa = gpa, .io = io, .o = o };
        u.thread = try std.Thread.spawn(.{}, work, .{u});
        return u;
    }
    pub fn finish(u: *Updater) void {
        u.stop.store(true, .release);
        if (u.thread) |t| t.join();
        u.gpa.destroy(u);
    }
    /// The server just told us that our version is not its own.
    pub fn recheck(u: *Updater) void {
        u.again.store(true, .release);
    }

    fn work(u: *Updater) void {
        while (true) {
            u.once();
            switch (u.state.load(.acquire)) {
                .ready, .failed => return,
                else => {},
            }
            // Look again every five minutes, or after a minute when the server was away.
            const rest: u32 = if (u.state.load(.acquire) == .current) 3000 else 600;
            var waited: u32 = 0;
            while (waited < rest or u.hold.load(.acquire)) : (waited += 1) {
                if (u.stop.load(.acquire)) return;
                if (waited >= 50 and u.again.swap(false, .acq_rel)) break;
                u.io.sleep(.fromMilliseconds(100), .awake) catch return;
            }
        }
    }

    pub fn once(u: *Updater) void {
        u.attempt() catch |e| {
            std.debug.print("update stopped: {s}\n", .{@errorName(e)});
            switch (e) {
                error.Offline => {
                    // Once an update has begun there is no going back to an old game.
                    if (u.state.load(.acquire) == .fetching) u.fail(.network) else u.state.store(.unreachable_, .release);
                },
                error.Forged, error.Damaged => u.fail(.damaged),
                error.Stopped => {},
                else => u.fail(if (u.state.load(.acquire) == .fetching or u.state.load(.acquire) == .installing) .read_only else .damaged),
            }
        };
    }
    fn fail(u: *Updater, p: Problem) void {
        u.problem.store(p, .release);
        u.state.store(.failed, .release);
    }

    fn attempt(u: *Updater) !void {
        var arena_state: std.heap.ArenaAllocator = .init(u.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        var http: std.http.Client = .{ .allocator = u.gpa, .io = u.io };
        defer http.deinit();
        const list = try u.get(&http, arena, try std.fmt.allocPrint(arena, "{s}/{s}.json", .{ u.o.url, u.o.platform }));
        const sig = try u.get(&http, arena, try std.fmt.allocPrint(arena, "{s}/{s}.json.sig", .{ u.o.url, u.o.platform }));
        try verify(list, sig, u.o.key);
        const m = std.json.parseFromSliceLeaky(Manifest, arena, list, .{ .ignore_unknown_fields = true }) catch return error.Damaged;
        if (!std.mem.eql(u8, m.platform, u.o.platform)) return error.Forged;
        for (m.files) |f| if (!safePath(f.path) or f.sha256.len != 64) return error.Damaged;
        var root = try Dir.cwd().openDir(u.io, u.o.root, .{});
        defer root.close(u.io);
        if (m.build <= u.o.build) {
            for (m.files) |f| root.deleteFile(u.io, try std.fmt.allocPrint(arena, "{s}" ++ old, .{f.path})) catch {};
            root.deleteTree(u.io, stage) catch {};
            u.state.store(.current, .release);
            return;
        }
        if (std.mem.indexOf(u8, u.o.root, "/AppTranslocation/") != null) return u.fail(.translocated);
        u.state.store(.fetching, .release);
        var wanted: std.ArrayList(File) = .empty;
        var total: u64 = 0;
        for (m.files) |f| {
            if (try u.same(root, f.path, f)) continue;
            try wanted.append(arena, f);
            total += f.size;
        }
        u.total.store(total, .release);
        u.done.store(0, .release);
        try root.createDirPath(u.io, stage);
        for (wanted.items) |f| {
            const at = try std.fmt.allocPrint(arena, stage ++ "/{s}", .{f.sha256});
            // A file fetched before an interruption is still good.
            if (try u.same(root, at, f)) {
                _ = u.done.fetchAdd(f.size, .acq_rel);
                continue;
            }
            try u.fetch(&http, arena, root, at, f);
        }
        u.state.store(.installing, .release);
        std.debug.print("update: installing {d} files\n", .{wanted.items.len});
        try u.install(arena, root, wanted.items);
        u.state.store(.ready, .release);
    }

    /// The log is all we get from a machine that cannot reach us.
    fn offline(e: anyerror) error{Offline} {
        std.debug.print("update: {s}\n", .{@errorName(e)});
        return error.Offline;
    }

    fn get(u: *Updater, http: *std.http.Client, arena: std.mem.Allocator, url: []const u8) ![]const u8 {
        var out: std.Io.Writer.Allocating = .init(arena);
        const res = http.fetch(.{ .location = .{ .url = url }, .response_writer = &out.writer }) catch |e| return offline(e);
        if (u.stop.load(.acquire)) return error.Stopped;
        if (res.status != .ok) return error.Offline;
        return out.written();
    }

    fn same(u: *Updater, root: Dir, path: []const u8, f: File) !bool {
        var file = root.openFile(u.io, path, .{}) catch return false;
        defer file.close(u.io);
        if ((file.stat(u.io) catch return false).size != f.size) return false;
        var buf: [64 * 1024]u8 = undefined;
        var r = file.reader(u.io, &buf);
        var h: Sha256 = .init(.{});
        while (true) {
            if (u.stop.load(.acquire)) return error.Stopped;
            const part = r.interface.peekGreedy(1) catch |e| switch (e) {
                error.EndOfStream => break,
                else => return false,
            };
            h.update(part);
            r.interface.toss(part.len);
        }
        return std.mem.eql(u8, &std.fmt.bytesToHex(h.finalResult(), .lower), f.sha256);
    }

    fn fetch(u: *Updater, http: *std.http.Client, arena: std.mem.Allocator, root: Dir, at: []const u8, f: File) !void {
        const url = try std.fmt.allocPrint(arena, "{s}/f/{s}.gz", .{ u.o.url, f.sha256 });
        var req = http.request(.GET, std.Uri.parse(url) catch return error.Damaged, .{ .headers = .{ .accept_encoding = .omit } }) catch |e| return offline(e);
        defer req.deinit();
        req.sendBodiless() catch |e| return offline(e);
        var res = req.receiveHead(&.{}) catch |e| return offline(e);
        if (res.head.status != .ok) return error.Offline;
        var transfer: [16 * 1024]u8 = undefined;
        var window: [std.compress.flate.max_window_len]u8 = undefined;
        var inflate: std.compress.flate.Decompress = .init(res.reader(&transfer), .gzip, &window);
        var file = try root.createFile(u.io, at, .{});
        defer file.close(u.io);
        var buf: [64 * 1024]u8 = undefined;
        var w = file.writer(u.io, &buf);
        var h: Sha256 = .init(.{});
        var size: u64 = 0;
        while (true) {
            if (u.stop.load(.acquire)) return error.Stopped;
            const part = inflate.reader.peekGreedy(1) catch |e| switch (e) {
                error.EndOfStream => break,
                else => return error.Offline,
            };
            size += part.len;
            if (size > f.size) return error.Damaged;
            h.update(part);
            try w.interface.writeAll(part);
            _ = u.done.fetchAdd(part.len, .acq_rel);
            inflate.reader.toss(part.len);
        }
        try w.interface.flush();
        if (size != f.size or !std.mem.eql(u8, &std.fmt.bytesToHex(h.finalResult(), .lower), f.sha256)) return error.Damaged;
    }

    /// Windows lets a running program be renamed, but not through the access std asks for.
    fn move(u: *Updater, arena: std.mem.Allocator, root: Dir, from: []const u8, to: []const u8) !void {
        if (builtin.os.tag != .windows) return root.rename(from, root, to, u.io);
        const a = try std.unicode.wtf8ToWtf16LeAllocZ(arena, try std.fs.path.join(arena, &.{ u.o.root, from }));
        const b = try std.unicode.wtf8ToWtf16LeAllocZ(arena, try std.fs.path.join(arena, &.{ u.o.root, to }));
        for ([_][:0]u16{ a, b }) |p| for (p) |*c| if (c.* == '/') {
            c.* = '\\';
        };
        if (MoveFileExW(a, b, 1) != 0) return; // replace what is there
        return switch (GetLastError()) {
            2, 3 => error.FileNotFound,
            else => |code| {
                std.debug.print("update: cannot move {s}: {d}\n", .{ from, code });
                return error.CannotReplace;
            },
        };
    }
    extern "kernel32" fn MoveFileExW([*:0]const u16, [*:0]const u16, u32) callconv(.winapi) i32;
    extern "kernel32" fn GetLastError() callconv(.winapi) u32;

    /// Swap every file by renaming, which also works on a running program; undo everything if one cannot be swapped.
    fn install(u: *Updater, arena: std.mem.Allocator, root: Dir, files: []const File) !void {
        var n: usize = 0;
        errdefer for (files[0..n]) |f| u.restore(arena, root, f);
        for (files) |f| {
            if (std.mem.lastIndexOfScalar(u8, f.path, '/')) |i| try root.createDirPath(u.io, f.path[0..i]);
            const aside = try std.fmt.allocPrint(arena, "{s}" ++ old, .{f.path});
            const from = try std.fmt.allocPrint(arena, stage ++ "/{s}", .{f.sha256});
            root.deleteFile(u.io, aside) catch {};
            u.move(arena, root, f.path, aside) catch |e| switch (e) {
                error.FileNotFound => {},
                else => return e,
            };
            n += 1;
            // Two paths may share one content, so copy rather than move.
            try root.copyFile(from, root, f.path, u.io, .{});
            if (Dir.Permissions.has_executable_bit) try root.setFilePermissions(u.io, f.path, .fromMode(0o755), .{});
        }
        root.deleteTree(u.io, stage) catch {};
    }
    fn restore(u: *Updater, arena: std.mem.Allocator, root: Dir, f: File) void {
        const aside = std.fmt.allocPrint(arena, "{s}" ++ old, .{f.path}) catch return;
        root.deleteFile(u.io, f.path) catch {};
        u.move(arena, root, aside, f.path) catch {};
    }
};

/// Folder the files of a package live in, or null when this is not a package (a build tree).
pub fn packageRoot(gpa: std.mem.Allocator, io: std.Io) !?[]u8 {
    const dir = try std.process.executableDirPathAlloc(io, gpa);
    if (builtin.os.tag == .windows) return dir;
    defer gpa.free(dir);
    const tail = ".app/Contents/MacOS";
    if (!std.mem.endsWith(u8, dir, tail)) return null;
    return try gpa.dupe(u8, dir[0 .. dir.len - "/Contents/MacOS".len]);
}

/// Start the new build; the caller then exits.
pub fn relaunch(gpa: std.mem.Allocator, io: std.Io, root: []const u8) !void {
    if (builtin.os.tag == .windows) {
        const exe = try std.fs.path.join(gpa, &.{ root, "moba.exe" });
        defer gpa.free(exe);
        _ = try std.process.spawn(io, .{ .argv = &.{exe}, .cwd = .{ .path = root } });
    } else {
        _ = try std.process.spawn(io, .{ .argv = &.{ "/usr/bin/open", "-n", root } });
    }
}

test "paths stay inside the game" {
    for ([_][]const u8{ "moba.exe", "Contents/MacOS/moba", "Contents/_CodeSignature/CodeResources", "Contents/Resources/a b.txt" }) |p| try std.testing.expect(safePath(p));
    for ([_][]const u8{ "", "/etc/passwd", "../x", "a/../../x", "a//b", "a\\b", "C:x", "a/.", ".update/x", "a/", "x.", "a\x00b" }) |p| try std.testing.expect(!safePath(p));
}

test "only the release key's word counts" {
    const pair = try Ed25519.KeyPair.generateDeterministic(@splat(3));
    const sig = (try pair.sign("list", null)).toBytes();
    try verify("list", &sig, pair.public_key.toBytes());
    try std.testing.expectError(error.Forged, verify("lisT", &sig, pair.public_key.toBytes()));
    const other = try Ed25519.KeyPair.generateDeterministic(@splat(4));
    try std.testing.expectError(error.Forged, verify("list", &sig, other.public_key.toBytes()));
    try std.testing.expectError(error.Forged, verify("list", sig[1..], pair.public_key.toBytes()));
}

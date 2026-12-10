//! Names the meshes of a build: `asset_key OUT (-d DIR | FILE)...` writes a digest of paths. Packages ship this instead of them.
const std = @import("std");

const Entry = struct {
    norm: []const u8,
    orig: []const u8,
};

fn lessThan(_: void, a: Entry, b: Entry) bool {
    return std.mem.lessThan(u8, a.norm, b.norm);
}

fn hashDir(gpa: std.mem.Allocator, io: std.Io, h: *std.crypto.hash.sha2.Sha256, root: []const u8) !void {
    var dir = try std.Io.Dir.cwd().openDir(io, root, .{ .iterate = true });
    defer dir.close(io);
    var entries: std.ArrayList(Entry) = .empty;
    defer {
        for (entries.items) |e| {
            gpa.free(e.norm);
            gpa.free(e.orig);
        }
        entries.deinit(gpa);
    }
    var walker = try dir.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const norm = try gpa.dupe(u8, entry.path);
        errdefer gpa.free(norm);
        std.mem.replaceScalar(u8, norm, '\\', '/');
        const orig = try gpa.dupe(u8, entry.path);
        errdefer gpa.free(orig);
        try entries.append(gpa, .{ .norm = norm, .orig = orig });
    }
    std.mem.sort(Entry, entries.items, {}, lessThan);
    for (entries.items) |e| {
        const bytes = try dir.readFileAlloc(io, e.orig, gpa, .unlimited);
        defer gpa.free(bytes);
        h.update(root);
        h.update("/");
        h.update(e.norm);
        h.update(&.{0});
        h.update(bytes);
    }
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    defer it.deinit();
    _ = it.next();
    const out = it.next() orelse return error.Usage;
    var h: std.crypto.hash.sha2.Sha256 = .init(.{});
    while (it.next()) |arg| {
        if (std.mem.eql(u8, arg, "-d")) {
            const dir_path = it.next() orelse return error.Usage;
            try hashDir(gpa, io, &h, dir_path);
            continue;
        }
        const bytes = try std.Io.Dir.cwd().readFileAlloc(io, arg, gpa, .unlimited);
        defer gpa.free(bytes);
        h.update(arg);
        h.update(&.{0});
        h.update(bytes);
    }
    const hex = std.fmt.bytesToHex(h.finalResult(), .lower);
    try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = out, .data = hex[0..16] });
}

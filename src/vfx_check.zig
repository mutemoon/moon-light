//! `zig build check-vfx`: static validator & motif fingerprint deduplication check across `assets/vfx/*.zon`.
const std = @import("std");
const zon = @import("vfx_zon.zig");
const data = @import("sim/data.zig");

fn validateOne(
    gpa: std.mem.Allocator,
    io: std.Io,
    path: []const u8,
    seen_fp: *std.AutoHashMap(u64, []const u8),
    count: *usize,
    tex_total: *usize,
    err_buf: *[192]u8,
    err_len: *usize,
) !void {
    const base = std.fs.path.basename(path);
    if (!std.mem.endsWith(u8, base, ".zon")) {
        std.debug.print("check-vfx: {s}: expected .zon file\n", .{path});
        std.process.exit(1);
    }
    const stem = base[0 .. base.len - 4];
    const kind = std.meta.stringToEnum(data.HeroKind, stem) orelse {
        std.debug.print("check-vfx: {s}: unknown HeroKind '{s}'\n", .{ path, stem });
        std.process.exit(1);
    };
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const def = zon.parseFile(gpa, arena.allocator(), io, path, err_buf, err_len) catch |e| {
        std.debug.print("check-vfx: {s} ({t})\n", .{ err_buf[0..err_len.*], e });
        std.process.exit(1);
    };
    const fp = zon.validateHeroVfx(&def, path, err_buf, err_len) catch |e| {
        std.debug.print("check-vfx: {s} ({t})\n", .{ err_buf[0..err_len.*], e });
        std.process.exit(1);
    };
    zon.validateSkillGeometry(&def, kind, path, err_buf, err_len) catch |e| {
        std.debug.print("check-vfx: {s} ({t})\n", .{ err_buf[0..err_len.*], e });
        std.process.exit(1);
    };
    if (seen_fp.get(fp)) |other| {
        std.debug.print("check-vfx: duplicate motif fingerprint between {s} and {s}\n", .{ other, path });
        std.process.exit(1);
    }
    try seen_fp.put(fp, try gpa.dupe(u8, path));
    count.* += 1;
    tex_total.* += def.textures.len;
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    var seen_fp: std.AutoHashMap(u64, []const u8) = .init(gpa);
    defer {
        var vit = seen_fp.valueIterator();
        while (vit.next()) |v| gpa.free(v.*);
        seen_fp.deinit();
    }

    var count: usize = 0;
    var tex_total: usize = 0;
    var err_buf: [192]u8 = undefined;
    var err_len: usize = 0;

    var arg_it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = arg_it.next();
    var any_arg = false;
    while (arg_it.next()) |arg| {
        any_arg = true;
        try validateOne(gpa, io, arg, &seen_fp, &count, &tex_total, &err_buf, &err_len);
    }

    if (!any_arg) {
        var dir = std.Io.Dir.cwd().openDir(io, "assets/vfx", .{ .iterate = true }) catch |e| {
            std.debug.print("check-vfx: open assets/vfx failed: {t}\n", .{e});
            std.process.exit(1);
        };
        defer dir.close(io);

        var it = dir.iterate();
        while (try it.next(io)) |entry| {
            if (entry.kind != .file or !std.mem.endsWith(u8, entry.name, ".zon")) continue;
            const path = try std.fmt.allocPrint(gpa, "assets/vfx/{s}", .{entry.name});
            defer gpa.free(path);
            try validateOne(gpa, io, path, &seen_fp, &count, &tex_total, &err_buf, &err_len);
        }
    }
    if (count == 0) {
        std.debug.print("check-vfx: no .zon files found\n", .{});
        std.process.exit(1);
    }
    std.debug.print("vfx ok: {d} heroes, {d} unique layered procedural textures\n", .{ count, tex_total });
}

const std = @import("std");
const zon = @import("vfx_zon.zig");
const data = @import("sim/data.zig");

fn fail(comptime fmt: []const u8, args: anytype) noreturn {
    std.debug.print("check-vfx: " ++ fmt ++ "\n", args);
    std.process.exit(1);
}
fn validateOne(gpa: std.mem.Allocator, io: std.Io, path: []const u8, seen_fp: *std.AutoHashMap(u64, []const u8), count: *usize, tex_total: *usize, err_buf: *[192]u8, err_len: *usize) !void {
    const base = std.fs.path.basename(path);
    if (!std.mem.endsWith(u8, base, ".zon")) fail("{s}: expected .zon file", .{path});
    const kind = std.meta.stringToEnum(data.HeroKind, base[0 .. base.len - 4]) orelse fail("{s}: unknown HeroKind '{s}'", .{ path, base[0 .. base.len - 4] });
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const def = zon.parseFile(gpa, arena.allocator(), io, path, err_buf, err_len) catch |e| fail("{s} ({t})", .{ err_buf[0..err_len.*], e });
    const fp = zon.validateHeroVfx(&def, path, err_buf, err_len) catch |e| fail("{s} ({t})", .{ err_buf[0..err_len.*], e });
    zon.validateSkillGeometry(&def, kind, path, err_buf, err_len) catch |e| fail("{s} ({t})", .{ err_buf[0..err_len.*], e });
    if (seen_fp.get(fp)) |other| fail("duplicate motif fingerprint between {s} and {s}", .{ other, path });
    try seen_fp.put(fp, try gpa.dupe(u8, path));
    count.* += 1;
    tex_total.* += def.textures.len;
}
pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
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
    while (arg_it.next()) |arg| try validateOne(gpa, init.io, arg, &seen_fp, &count, &tex_total, &err_buf, &err_len);
    if (count == 0) {
        var dir = std.Io.Dir.cwd().openDir(init.io, "assets/vfx", .{ .iterate = true }) catch |e| fail("open assets/vfx failed: {t}", .{e});
        defer dir.close(init.io);
        var it = dir.iterate();
        while (try it.next(init.io)) |entry| if (entry.kind == .file and std.mem.endsWith(u8, entry.name, ".zon")) {
            const path = try std.fmt.allocPrint(gpa, "assets/vfx/{s}", .{entry.name});
            defer gpa.free(path);
            try validateOne(gpa, init.io, path, &seen_fp, &count, &tex_total, &err_buf, &err_len);
        };
    }
    if (count == 0) fail("no .zon files found", .{});
    std.debug.print("vfx ok: {d} heroes, {d} unique layered procedural textures\n", .{ count, tex_total });
}

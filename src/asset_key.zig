//! Names the meshes of a build: `asset_key OUT FILE...` writes a digest of the files. Packages ship this instead of them.
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var it = try init.minimal.args.iterateAllocator(arena);
    defer it.deinit();
    _ = it.next();
    const out = it.next() orelse return error.Usage;
    var h: std.crypto.hash.sha2.Sha256 = .init(.{});
    while (it.next()) |path| h.update(try std.Io.Dir.cwd().readFileAlloc(init.io, path, arena, .unlimited));
    const hex = std.fmt.bytesToHex(h.finalResult(), .lower);
    try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = out, .data = hex[0..16] });
}

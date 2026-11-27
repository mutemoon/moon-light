//! `zig build proto` writes everything the web side takes from Zig; `--check` fails when a committed file is stale.
const std = @import("std");
const gen_ts = @import("net/gen_ts.zig");
const gen_site = @import("net/gen_site.zig");

const outputs = [_]struct { path: []const u8, write: *const fn (*std.Io.Writer) std.Io.Writer.Error!void }{
    .{ .path = "web/proto/gen.ts", .write = gen_ts.generate },
    .{ .path = "web/site/src/palette.css", .write = gen_site.palette },
    .{ .path = "web/site/src/game.ts", .write = gen_site.game },
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var it = try init.minimal.args.iterateAllocator(init.gpa);
    defer it.deinit();
    _ = it.next();
    const check = if (it.next()) |a| std.mem.eql(u8, a, "--check") else false;
    var stale = false;
    for (outputs) |o| {
        var out: std.Io.Writer.Allocating = .init(init.gpa);
        defer out.deinit();
        try o.write(&out.writer);
        if (!check) {
            try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = o.path, .data = out.written() });
            continue;
        }
        const have = std.Io.Dir.cwd().readFileAlloc(io, o.path, init.gpa, .unlimited) catch "";
        defer if (have.len > 0) init.gpa.free(have);
        if (std.mem.eql(u8, have, out.written())) continue;
        std.debug.print("{s} is stale: run `zig build proto`\n", .{o.path});
        stale = true;
    }
    if (stale) return error.ProtoStale;
}

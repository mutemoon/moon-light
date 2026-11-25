//! `zig build proto` writes web/proto/gen.ts; `--check` fails when the committed file is stale.
const std = @import("std");
const gen_ts = @import("net/gen_ts.zig");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const path = "web/proto/gen.ts";
    var it = init.minimal.args.iterate();
    _ = it.next();
    const check = if (it.next()) |a| std.mem.eql(u8, a, "--check") else false;
    var out: std.Io.Writer.Allocating = .init(init.gpa);
    defer out.deinit();
    try gen_ts.generate(&out.writer);
    if (!check) return std.Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = out.written() });
    const have = std.Io.Dir.cwd().readFileAlloc(io, path, init.gpa, .unlimited) catch "";
    defer if (have.len > 0) init.gpa.free(have);
    if (!std.mem.eql(u8, have, out.written())) {
        std.debug.print("{s} is stale: run `zig build proto`\n", .{path});
        return error.ProtoStale;
    }
}

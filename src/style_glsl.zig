//! Build step: prints style.zig as GLSL constants.
const std = @import("std");
const style = @import("style.zig");

pub fn main(init: std.process.Init) !void {
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const file = try std.Io.Dir.cwd().createFile(init.io, it.next().?, .{});
    defer file.close(init.io);
    var buf: [8192]u8 = undefined;
    var w = file.writer(init.io, &buf);
    const o = &w.interface;
    try o.writeAll("// Generated from src/style.zig\n");
    inline for (@typeInfo(style).@"struct".decl_names) |n| {
        const v = @field(style, n);
        if (@TypeOf(v) == [3]f32) try o.print("const vec3 ST_{s} = vec3({d:.4}, {d:.4}, {d:.4});\n", .{ n, v[0], v[1], v[2] });
    }
    for (style.hue, 0..) |h, i| try o.print("const vec3 ST_hue{d} = vec3({d:.4}, {d:.4}, {d:.4});\n", .{ i, h[0], h[1], h[2] });
    for (std.enums.values(style.Family), 0..) |f, i| try o.print("const uint FAM_{s} = {d}u;\n", .{ @tagName(f), i });
    try o.flush();

    const ui_file = try std.Io.Dir.cwd().createFile(init.io, it.next().?, .{});
    defer ui_file.close(init.io);
    var ubuf: [4096]u8 = undefined;
    var uw = ui_file.writer(init.io, &ubuf);
    const uo = &uw.interface;
    try uo.writeAll("// Generated from src/style.zig (style.ui)\n");
    inline for (@typeInfo(style.ui).@"struct".decl_names) |n| {
        const v = @field(style.ui, n);
        if (@TypeOf(v) == [3]f32) try uo.print("const vec3 ST_ui_{s} = vec3({d:.4}, {d:.4}, {d:.4});\n", .{ n, v[0], v[1], v[2] });
    }
    try uo.flush();
}

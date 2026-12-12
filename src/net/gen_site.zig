const std = @import("std");
const style = @import("../style.zig");
const data = @import("../sim/data.zig");
const Writer = std.Io.Writer;

fn byte(x: f32) u8 {
    return @intFromFloat(@round(x * 255));
}

pub fn palette(w: *Writer) Writer.Error!void {
    try w.writeAll(":root {\n");
    inline for (@typeInfo(style.ui).@"struct".decl_names) |n| {
        const c = @field(style.ui, n);
        if (@TypeOf(c) == style.RGB) try w.print("  --{s}: #{x:0>2}{x:0>2}{x:0>2};\n", .{ n, byte(c[0]), byte(c[1]), byte(c[2]) });
    }
    try w.print("  --gold: #{x:0>2}{x:0>2}{x:0>2};\n  --night: #{x:0>2}{x:0>2}{x:0>2};\n}}\n", .{ byte(style.gold[0]), byte(style.gold[1]), byte(style.gold[2]), byte(style.night[0]), byte(style.night[1]), byte(style.night[2]) });
}

pub fn game(w: *Writer) Writer.Error!void {
    try w.writeAll(
        \\import type { HeroKind } from "@moon/proto/gen";
        \\
        \\export interface Hero {
        \\  name: string;
        \\  title: string;
        \\  role: string;
        \\  lore: string;
        \\  passive: { name: string; text: string };
        \\  abilities: { name: string; text: string }[];
        \\}
        \\
        \\type Pair = readonly [string, string];
        \\const pair = ([name, text]: Pair) => ({ name, text });
        \\const hero = (name: string, title: string, role: string, lore: string, passive: Pair, ...abilities: Pair[]): Hero => ({
        \\  name,
        \\  title,
        \\  role,
        \\  lore,
        \\  passive: pair(passive),
        \\  abilities: abilities.map(pair),
        \\});
        \\
        \\export const heroes: Record<HeroKind, Hero> = {
        \\
    );
    for (std.enums.values(data.HeroKind)) |kind| {
        const d = data.hero(kind);
        try w.print("  {s}: hero(", .{@tagName(kind)});
        for ([_][]const u8{ d.name, d.title, d.role, d.lore }, 0..) |field, i| {
            if (i > 0) try w.writeAll(", ");
            try writeStr(w, field);
        }
        try w.writeAll(",\n    ");
        try writePair(w, d.passive[0], d.passive[1]);
        try w.writeByte(',');
        for (d.abilities, 0..) |a, i| {
            try w.writeAll(if (i % 2 == 0) "\n    " else " ");
            try writePair(w, a.name, a.desc);
            if (i + 1 < d.abilities.len) try w.writeByte(',');
        }
        try w.writeAll("),\n");
    }
    try w.writeAll("};\n");
}

fn writeStr(w: *Writer, s: []const u8) Writer.Error!void {
    try w.writeByte('"');
    for (s) |ch| switch (ch) {
        '"' => try w.writeAll("\\\""),
        '\\' => try w.writeAll("\\\\"),
        '\n' => try w.writeAll("\\n"),
        '\r' => try w.writeAll("\\r"),
        '\t' => try w.writeAll("\\t"),
        else => try w.writeByte(ch),
    };
    try w.writeByte('"');
}

fn writePair(w: *Writer, name: []const u8, text: []const u8) Writer.Error!void {
    try w.writeByte('[');
    try writeStr(w, name);
    try w.writeAll(", ");
    try writeStr(w, text);
    try w.writeByte(']');
}

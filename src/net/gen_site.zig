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
    try w.writeAll("import type { HeroKind } from \"@moon/proto/gen\";\n\nexport interface Hero {\n  name: string;\n  title: string;\n  role: string;\n  lore: string;\n  passive: { name: string; text: string };\n  abilities: { name: string; text: string }[];\n}\n\nexport const heroes: Record<HeroKind, Hero> = {\n");
    for (std.enums.values(data.HeroKind)) |kind| {
        const d = data.hero(kind);
        try w.print("  {s}: {{\n    name: \"{s}\",\n    title: \"{s}\",\n    role: \"{s}\",\n    lore: \"{s}\",\n    passive: {{ name: \"{s}\", text: \"{s}\" }},\n    abilities: [\n", .{ @tagName(kind), d.name, d.title, d.role, d.lore, d.passive[0], d.passive[1] });
        for (d.abilities) |a| try w.print("      {{ name: \"{s}\", text: \"{s}\" }},\n", .{ a.name, a.desc });
        try w.writeAll("    ],\n  },\n");
    }
    try w.writeAll("};\n");
}

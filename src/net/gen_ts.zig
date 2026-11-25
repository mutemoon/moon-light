//! Writes the TypeScript side of api.zig: types, a runtime schema table, and the route table. The hand-written
//! validator and client are web/proto/runtime.ts, which only interpret these tables.
const std = @import("std");
const api = @import("api.zig");
const wire = @import("wire.zig");
const rep = @import("rep.zig");
const Writer = std.Io.Writer;

fn isNamed(comptime T: type) ?[]const u8 {
    inline for (comptime @typeInfo(api).@"struct".decl_names) |d| {
        if (comptime isWire(d) and @field(api, d) == T) return d;
    }
    return null;
}

/// Declarations of api.zig that become TypeScript types.
fn isWire(comptime name: []const u8) bool {
    for ([_][]const u8{ "Route", "Format", "Time" }) |skip| if (std.mem.eql(u8, name, skip)) return false;
    const D = @field(api, name);
    if (@TypeOf(D) != type) return false;
    return switch (@typeInfo(D)) {
        .@"struct", .@"enum", .@"union" => true,
        else => false,
    };
}

fn tsType(w: *Writer, comptime T: type) Writer.Error!void {
    if (comptime isNamed(T)) |n| return w.writeAll(n);
    switch (@typeInfo(T)) {
        .bool => try w.writeAll("boolean"),
        .int => try w.writeAll("number"),
        .optional => |o| {
            try tsType(w, o.child);
            try w.writeAll(" | null");
        },
        else => try tsBody(w, T),
    }
}

fn tsBody(w: *Writer, comptime T: type) Writer.Error!void {
    switch (@typeInfo(T)) {
        .@"enum" => |e| inline for (e.field_names, 0..) |n, i| try w.print("{s}\"{s}\"", .{ if (i == 0) "" else " | ", n }),
        .@"union" => |u| inline for (u.field_names, u.field_types) |n, F| {
            try w.print("\n  | {{ type: \"{s}\"; data: ", .{n});
            try tsType(w, F);
            try w.writeAll(" }");
        },
        .@"struct" => |s| {
            if (@hasDecl(T, "wire_str")) return w.writeAll("string");
            if (@hasDecl(T, "wire_list")) {
                try w.writeAll("Array<");
                try tsType(w, T.wire_list.child);
                return w.writeAll(">");
            }
            if (s.field_names.len == 0) return w.writeAll("Record<string, never>");
            try w.writeAll("{ ");
            inline for (s.field_names, s.field_types, 0..) |n, F, i| {
                try w.print("{s}{s}: ", .{ if (i == 0) "" else "; ", n });
                try tsType(w, F);
            }
            try w.writeAll(" }");
        },
        else => @compileError("not a JSON type: " ++ @typeName(T)),
    }
}

fn schema(w: *Writer, comptime T: type, top: bool) Writer.Error!void {
    if (!top) if (comptime isNamed(T)) |n| return w.print("[\"ref\", \"{s}\"]", .{n});
    switch (@typeInfo(T)) {
        .bool => try w.writeAll("[\"bool\"]"),
        .int => |i| {
            if (i.bits > 53) @compileError("integer too wide for JSON: " ++ @typeName(T));
            try w.print("[\"int\", {d}, {d}]", .{ std.math.minInt(T), std.math.maxInt(T) });
        },
        .optional => |o| {
            try w.writeAll("[\"opt\", ");
            try schema(w, o.child, false);
            try w.writeAll("]");
        },
        .@"enum" => |e| {
            try w.writeAll("[\"enum\", [");
            inline for (e.field_names, 0..) |n, i| try w.print("{s}\"{s}\"", .{ if (i == 0) "" else ", ", n });
            try w.writeAll("]]");
        },
        .@"union" => |u| {
            try w.writeAll("[\"union\", { ");
            inline for (u.field_names, u.field_types, 0..) |n, F, i| {
                try w.print("{s}{s}: ", .{ if (i == 0) "" else ", ", n });
                try schema(w, F, false);
            }
            try w.writeAll(" }]");
        },
        .@"struct" => |s| {
            if (@hasDecl(T, "wire_str")) return w.print("[\"str\", {d}, {d}, \"{s}\"]", .{ T.wire_str.min, T.wire_str.max, @tagName(T.wire_str.format) });
            if (@hasDecl(T, "wire_list")) {
                try w.print("[\"list\", {d}, ", .{T.wire_list.max});
                try schema(w, T.wire_list.child, false);
                return w.writeAll("]");
            }
            try w.writeAll("[\"obj\", { ");
            inline for (s.field_names, s.field_types, 0..) |n, F, i| {
                try w.print("{s}{s}: ", .{ if (i == 0) "" else ", ", n });
                try schema(w, F, false);
            }
            try w.writeAll(" }]");
        },
        else => @compileError("not a JSON type: " ++ @typeName(T)),
    }
}

/// Field order and bit widths of the sealed grant, and one worked example, for web/proto/grant.ts.
fn grantLayout(w: *Writer) Writer.Error!void {
    try w.print("\nexport const grantLayout = {{ bytes: {d}, anySeat: {d}, fields: [", .{ wire.grant_bytes, rep.seats });
    const s = @typeInfo(wire.Grant).@"struct";
    inline for (s.field_names, s.field_types, 0..) |n, F, i| {
        const width = switch (@typeInfo(F)) {
            .int => |x| x.bits,
            .array => |x| x.len * 8,
            else => @compileError("grant field"),
        };
        try w.print("{s}[\"{s}\", {d}]", .{ if (i == 0) "" else ", ", n, width });
    }
    var k: wire.Key = undefined;
    for (&k, 0..) |*b, i| b.* = @intCast(i);
    const t = wire.sealGrant(k, .{ .match = @splat(0x11), .ident = @splat(0x22), .seat = 3, .humans = 9, .expires_ms = 0x123456789a, .key = k, .empty = 0x201 }, @splat(7));
    var buf: [wire.Ticket.text_len]u8 = undefined;
    try w.print("] }} as const;\nexport const grantExample = \"{s}\";\n", .{t.text(&buf)});
}

pub fn generate(w: *Writer) Writer.Error!void {
    @setEvalBranchQuota(100000);
    try w.writeAll("// Generated by `zig build proto` from src/net/api.zig. Do not edit; `zig build check` fails when stale.\n");
    try w.writeAll("import type { RouteInfo, Schema } from \"./runtime.ts\";\n\n");
    inline for (comptime @typeInfo(api).@"struct".decl_names) |d| if (comptime isWire(d)) {
        const T = @field(api, d);
        // Aliases of one type keep the first name.
        if (comptime std.mem.eql(u8, isNamed(T).?, d)) {
            try w.print("export type {s} = ", .{d});
            try tsBody(w, T);
            try w.writeAll(";\n");
        }
    };
    try w.writeAll("\nexport const schemas: Record<string, Schema> = {\n");
    inline for (comptime @typeInfo(api).@"struct".decl_names) |d| if (comptime isWire(d)) {
        if (comptime std.mem.eql(u8, isNamed(@field(api, d)).?, d)) {
            try w.print("  {s}: ", .{d});
            try schema(w, @field(api, d), true);
            try w.writeAll(",\n");
        }
    };
    try w.writeAll("};\n\nexport const routes = {\n");
    inline for (api.routes) |r| try w.print("  {s}: {{ method: \"{s}\", path: \"{s}\", auth: \"{s}\", req: \"{s}\", res: \"{s}\" }},\n", .{ r.name, @tagName(r.method), r.path, @tagName(r.auth), comptime isNamed(r.req).?, comptime isNamed(r.res).? });
    try w.writeAll("} as const satisfies Record<string, RouteInfo>;\n\nexport interface Routes {\n");
    inline for (api.routes) |r| try w.print("  {s}: {{ req: {s}; res: {s} }};\n", .{ r.name, comptime isNamed(r.req).?, comptime isNamed(r.res).? });
    try w.writeAll("}\n");
    try grantLayout(w);
}

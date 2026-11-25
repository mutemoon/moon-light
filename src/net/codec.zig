//! Compile-time binary codec: any plain Zig type is its own wire format. A bare float is a compile error, so
//! every number on the wire has a chosen range and precision.
const std = @import("std");
const bits = @import("bits.zig");
const Vec2 = @import("../math.zig").Vec2;

pub const Error = bits.Error;

/// World position: 1/8 unit over 0..16384, clamped. The map is 14000 units wide.
const PosInt = u17;
const pos_scale: f32 = 8;

pub fn packPos(x: f32) PosInt {
    if (!std.math.isFinite(x)) return 0;
    return @intFromFloat(std.math.clamp(@round(x * pos_scale), 0, std.math.maxInt(PosInt)));
}

pub fn unpackPos(x: PosInt) f32 {
    return @as(f32, @floatFromInt(x)) / pos_scale;
}

fn TagInt(comptime E: type) type {
    const info = @typeInfo(E).@"enum";
    comptime var max: comptime_int = 0;
    inline for (info.field_names) |n| max = @max(max, @intFromEnum(@field(E, n)));
    return std.math.IntFittingRange(0, max);
}

pub noinline fn encode(w: *bits.Writer, v: anytype) Error!void {
    const T = @TypeOf(v);
    if (T == Vec2) {
        try w.int(PosInt, packPos(v.x));
        return w.int(PosInt, packPos(v.y));
    }
    switch (@typeInfo(T)) {
        .void => {},
        .bool => try w.int(u1, @intFromBool(v)),
        .int => |i| try w.int(@Int(.unsigned, i.bits), @bitCast(v)),
        .@"enum" => try w.int(TagInt(T), @intCast(@intFromEnum(v))),
        .optional => {
            try w.int(u1, @intFromBool(v != null));
            if (v) |x| try encode(w, x);
        },
        .array => for (v) |x| try encode(w, x),
        .@"struct" => |s| if (s.backing_integer) |B| {
            try w.int(B, @bitCast(v));
        } else inline for (s.field_names) |n| try encode(w, @field(v, n)),
        .@"union" => {
            try encode(w, std.meta.activeTag(v));
            switch (v) {
                inline else => |x| try encode(w, x),
            }
        },
        else => @compileError("not a wire type: " ++ @typeName(T)),
    }
}

pub noinline fn decode(r: *bits.Reader, comptime T: type) Error!T {
    if (T == Vec2) {
        const x = try r.int(PosInt);
        const y = try r.int(PosInt);
        return .{ .x = unpackPos(x), .y = unpackPos(y) };
    }
    switch (@typeInfo(T)) {
        .void => return {},
        .bool => return try r.int(u1) == 1,
        .int => |i| return @bitCast(try r.int(@Int(.unsigned, i.bits))),
        .@"enum" => return std.enums.fromInt(T, try r.int(TagInt(T))) orelse error.BadValue,
        .optional => |o| return if (try r.int(u1) == 1) try decode(r, o.child) else null,
        .array => |a| {
            var out: T = undefined;
            for (&out) |*x| x.* = try decode(r, a.child);
            return out;
        },
        .@"struct" => |s| {
            if (s.backing_integer) |B| return @bitCast(try r.int(B));
            var out: T = undefined;
            inline for (s.field_names, s.field_types) |n, F| @field(out, n) = try decode(r, F);
            return out;
        },
        .@"union" => switch (try decode(r, std.meta.Tag(T))) {
            inline else => |tag| return @unionInit(T, @tagName(tag), try decode(r, @FieldType(T, @tagName(tag)))),
        },
        else => @compileError("not a wire type: " ++ @typeName(T)),
    }
}

/// One whole message. Trailing bytes are an error.
pub fn pack(buf: []u8, v: anytype) Error![]const u8 {
    var w: bits.Writer = .{ .buf = buf };
    try encode(&w, v);
    return w.finish();
}

pub fn unpack(comptime T: type, buf: []const u8) Error!T {
    var r: bits.Reader = .{ .buf = buf };
    const v = try decode(&r, T);
    try r.finish();
    return v;
}

/// Structural description of a wire type: field names, order and widths, but not Zig type names.
pub fn describe(comptime T: type) []const u8 {
    if (T == Vec2) return "pos" ++ std.fmt.comptimePrint("{d}", .{@typeInfo(PosInt).int.bits});
    return switch (@typeInfo(T)) {
        .void => "void",
        .bool => "bool",
        .int => |i| std.fmt.comptimePrint("{c}{d}", .{ if (i.signedness == .signed) 'i' else 'u', i.bits }),
        .@"enum" => |e| comptime blk: {
            var s: []const u8 = "e(";
            for (e.field_names) |n| s = s ++ n ++ std.fmt.comptimePrint("={d},", .{@intFromEnum(@field(T, n))});
            break :blk s ++ ")";
        },
        .optional => |o| "?" ++ describe(o.child),
        .array => |a| std.fmt.comptimePrint("[{d}]", .{a.len}) ++ describe(a.child),
        .@"struct" => |st| comptime blk: {
            if (st.backing_integer) |B| break :blk "p" ++ describe(B);
            var s: []const u8 = "{";
            for (st.field_names, st.field_types) |n, F| s = s ++ n ++ ":" ++ describe(F) ++ ",";
            break :blk s ++ "}";
        },
        .@"union" => |u| comptime blk: {
            var s: []const u8 = "(";
            for (u.field_names, u.field_types) |n, F| s = s ++ n ++ ":" ++ describe(F) ++ "|";
            break :blk s ++ ")";
        },
        else => @compileError("not a wire type: " ++ @typeName(T)),
    };
}

/// Changes whenever the wire layout changes; peers exchange it before anything else.
pub fn fingerprint(comptime T: type) u64 {
    return comptime blk: {
        @setEvalBranchQuota(200000);
        break :blk std.hash.Fnv1a_64.hash(describe(T));
    };
}

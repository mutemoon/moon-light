//! Digest of the whole match state, for replays and desync checks. Storage order counts: it decides iteration order.
const std = @import("std");
const comp = @import("components.zig");
const data = @import("data.zig");
const Game = @import("game.zig").Game;
const Hasher = std.hash.Wyhash;

pub fn of(g: *Game) u64 {
    var h: Hasher = .init(0);
    inline for (comptime std.enums.values(comp.World.Tag)) |tag| {
        var q = g.w.query(&.{tag});
        while (q.next()) |r| {
            if (g.w.has(r.e, .fx)) continue;
            put(&h, r.e);
            put(&h, r.get(tag).*);
        }
    }
    put(&h, g.prng.s);
    inline for (.{ "time", "next_wave", "wave", "file", "file_at", "team_kills", "towers_lost", "lane_open", "winner", "surrender", "absent", "camps", "wards", "fields", "objectives", "gold_hist", "gold_hist_n" }) |n| put(&h, @field(g, n));
    return h.final();
}

fn put(h: *Hasher, v: anytype) void {
    const T = @TypeOf(v);
    switch (@typeInfo(T)) {
        .void => {},
        .bool => h.update(&.{@intFromBool(v)}),
        .int => h.update(std.mem.asBytes(&v)),
        .float => put(h, @as(u32, @bitCast(v))),
        .@"enum" => put(h, @intFromEnum(v)),
        .optional => {
            put(h, v != null);
            if (v) |x| put(h, x);
        },
        .array => for (v) |x| put(h, x),
        .@"struct" => |s| if (T == comp.Mover) {
            // Path points past `len` are undefined.
            for (v.path[0..v.len]) |p| put(h, p);
            inline for (s.field_names) |n| if (!comptime std.mem.eql(u8, n, "path")) put(h, @field(v, n));
        } else if (T == comp.Buffs) {
            put(h, v.list); // `kinds` is derived from it
        } else if (T == comp.Hero) {
            // Undo slots past `undo_n` are undefined (reused memory: they made the digest differ run to run).
            for (v.undo_buf[0..v.undo_n]) |u| put(h, u);
            inline for (s.field_names) |n| if (!comptime std.mem.eql(u8, n, "undo_buf")) put(h, @field(v, n));
        } else inline for (s.field_names) |n| put(h, @field(v, n)),
        .pointer => {
            if (T != *const data.Ability) @compileError("pointer in match state: " ++ @typeName(T));
            h.update(v.name);
        },
        else => @compileError("cannot hash " ++ @typeName(T)),
    }
}

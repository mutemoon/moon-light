//! sim.Event on the wire. The union itself is the schema: this walks it, turning handles into NetIds, ability
//! pointers into references, and amounts into half floats.
const std = @import("std");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const rep = @import("rep.zig");
const game = @import("../sim/game.zig");
const data = game.data;
const Vec2 = @import("../math.zig").Vec2;
const Event = game.Event;

fn put(w: *bits.Writer, t: *const rep.Tracker, v: anytype) bits.Error!void {
    const T = @TypeOf(v);
    if (T == game.Entity) return codec.encode(w, t.id(v));
    if (T == *const data.Ability) return codec.encode(w, rep.abilityRef(v));
    if (T == Vec2) return codec.encode(w, v);
    switch (@typeInfo(T)) {
        .float => return w.int(u16, @bitCast(@as(f16, @floatCast(if (std.math.isFinite(v)) v else 0)))),
        .@"struct" => |s| inline for (s.field_names) |n| try put(w, t, @field(v, n)),
        else => return codec.encode(w, v),
    }
}

fn get(r: *bits.Reader, m: *const rep.Mirror, comptime T: type) bits.Error!T {
    if (T == game.Entity) return m.entity(try codec.decode(r, rep.NetId));
    if (T == *const data.Ability) return rep.ability(try codec.decode(r, rep.AbilityRef));
    if (T == Vec2) return codec.decode(r, Vec2);
    switch (@typeInfo(T)) {
        .float => {
            const x: f16 = @bitCast(try r.int(u16));
            return if (std.math.isFinite(x)) x else error.BadValue;
        },
        .@"struct" => |s| {
            var out: T = undefined;
            inline for (s.field_names, s.field_types) |n, F| @field(out, n) = try get(r, m, F);
            return out;
        },
        else => return codec.decode(r, T),
    }
}

/// Who is allowed to hear of it: anyone who can see one of the units it names.
fn heard(g: *game.Game, e: Event, team: u8) bool {
    switch (e) {
        .kill => return true,
        inline else => |x| {
            const X = @TypeOf(x);
            if (X == void) return true;
            var named = false;
            inline for (@typeInfo(X).@"struct".field_names, @typeInfo(X).@"struct".field_types) |n, F| if (F == game.Entity) {
                if (g.w.valid(@field(x, n))) {
                    named = true;
                    if (g.seen(@field(x, n), team)) return true;
                }
            };
            return !named;
        },
    }
}

/// One tick's events for one team, already encoded.
pub const Block = struct {
    buf: [480]u8 = undefined,
    len: u16 = 0,
    count: u8 = 0,
    dropped: u8 = 0,

    pub fn fill(b: *Block, t: *const rep.Tracker, g: *game.Game, team: u8) void {
        b.len = 0;
        b.count = 0;
        b.dropped = 0;
        for (g.events.items) |e| {
            if (!heard(g, e, team)) continue;
            // Gold is personal.
            if (e == .gold and g.w.get(e.gold.hero, .unit).?.team != team) continue;
            var w: bits.Writer = .{ .buf = b.buf[b.len..] };
            one(&w, t, e) catch {
                b.dropped +|= 1;
                continue;
            };
            const bytes = w.finish() catch {
                b.dropped +|= 1;
                continue;
            };
            if (b.count == 255) break;
            b.len += @intCast(bytes.len);
            b.count += 1;
        }
    }
    fn one(w: *bits.Writer, t: *const rep.Tracker, e: Event) bits.Error!void {
        try codec.encode(w, std.meta.activeTag(e));
        switch (e) {
            inline else => |x| try put(w, t, x),
        }
    }

    pub fn write(b: *const Block, w: *bits.Writer) bits.Error!void {
        try w.int(u8, b.count);
        try w.int(u9, @intCast(b.len));
        for (b.buf[0..b.len]) |x| try w.int(u8, x);
    }
    pub fn read(b: *Block, r: *bits.Reader) bits.Error!void {
        b.count = try r.int(u8);
        b.len = try r.int(u9);
        if (b.len > b.buf.len) return error.BadValue;
        for (b.buf[0..b.len]) |*x| x.* = try r.int(u8);
    }

    /// Hand the events to a mirrored game.
    pub fn emit(b: *const Block, m: *const rep.Mirror) bits.Error!void {
        var at: usize = 0;
        for (0..b.count) |_| {
            var r: bits.Reader = .{ .buf = b.buf[at..b.len] };
            switch (try codec.decode(&r, std.meta.Tag(Event))) {
                .flash => {
                    const x = try get(&r, m, @FieldType(Event, "flash"));
                    m.g.flashLight(x.p, x.kind);
                },
                inline else => |tag| m.g.emit(@unionInit(Event, @tagName(tag), try get(&r, m, @FieldType(Event, @tagName(tag))))),
            }
            at += r.pos;
        }
    }
};

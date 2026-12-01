//! Sparse-set ECS with fixed capacity.
//!
//! `Spec` is a struct whose fields name the components: `struct { pos: Position, ... }`.
//! Storage never reallocates, so component pointers stay valid while components are
//! *added*. Removal swaps, so despawning is deferred: `kill()` marks, `flush()` applies.
const std = @import("std");

pub const Entity = packed struct(u32) {
    index: u16 = 0,
    gen: u16 = 0,

    pub const none: Entity = .{};
    pub fn eql(a: Entity, b: Entity) bool {
        return @as(u32, @bitCast(a)) == @as(u32, @bitCast(b));
    }
    pub fn isNone(a: Entity) bool {
        return a.gen == 0;
    }
};

pub fn World(comptime Spec: type, comptime capacity: u16) type {
    return struct {
        const Self = @This();
        pub const capacity_n = capacity;
        pub const Tag = std.meta.FieldEnum(Spec);
        const ncomp = @typeInfo(Tag).@"enum".field_names.len;
        const absent: u16 = std.math.maxInt(u16);

        fn T(comptime tag: Tag) type {
            return @FieldType(Spec, @tagName(tag));
        }

        /// Most entities that may hold one component: `C.max_count` when declared, else every entity.
        pub fn maxOf(comptime C: type) u16 {
            return if (@typeInfo(C) == .@"struct" and @hasDecl(C, "max_count")) @min(C.max_count, capacity) else capacity;
        }

        pub fn Store(comptime C: type) type {
            return struct {
                len: u16 = 0,
                sparse: [capacity]u16,
                dense: [maxOf(C)]u16,
                data: [maxOf(C)]C,
            };
        }

        const Store0 = struct { len: *u16, sparse: *[capacity]u16, dense: *[capacity]u16 };

        gpa: std.mem.Allocator,
        stores: [ncomp]*anyopaque,
        gens: [capacity]u16,
        alive: [capacity]bool,
        free: [capacity]u16,
        free_len: u16,
        dead: std.ArrayList(Entity),
        count: u32,

        pub fn init(gpa: std.mem.Allocator) !*Self {
            const w = try gpa.create(Self);
            w.gpa = gpa;
            w.gens = @splat(1);
            w.alive = @splat(false);
            w.dead = .empty;
            w.count = 0;
            w.free_len = capacity;
            for (0..capacity) |i| w.free[i] = @intCast(capacity - 1 - i);
            inline for (comptime std.enums.values(Tag)) |tag| {
                const s = try gpa.create(Store(T(tag)));
                s.len = 0;
                s.sparse = @splat(absent);
                w.stores[@intFromEnum(tag)] = s;
            }
            return w;
        }

        pub fn deinit(w: *Self) void {
            inline for (comptime std.enums.values(Tag)) |tag| w.gpa.destroy(w.store(tag));
            w.dead.deinit(w.gpa);
            w.gpa.destroy(w);
        }

        fn store(w: *Self, comptime tag: Tag) *Store(T(tag)) {
            return @ptrCast(@alignCast(w.stores[@intFromEnum(tag)]));
        }

        pub fn spawn(w: *Self) Entity {
            if (w.free_len == 0) @panic("ecs: entity capacity exhausted");
            w.free_len -= 1;
            const i = w.free[w.free_len];
            w.alive[i] = true;
            w.count += 1;
            return .{ .index = i, .gen = w.gens[i] };
        }

        /// Spawn with components, e.g. `spawnWith(.{ .pos = p, .health = h })`.
        pub fn spawnWith(w: *Self, comps: anytype) Entity {
            const e = w.spawn();
            inline for (comptime std.meta.fieldNames(@TypeOf(comps))) |name| {
                w.set(e, @field(Tag, name), @field(comps, name));
            }
            return e;
        }

        pub fn valid(w: *const Self, e: Entity) bool {
            return e.gen != 0 and e.index < capacity and w.alive[e.index] and w.gens[e.index] == e.gen;
        }

        pub fn set(w: *Self, e: Entity, comptime tag: Tag, value: T(tag)) void {
            std.debug.assert(w.valid(e));
            const s = w.store(tag);
            if (s.sparse[e.index] == absent) {
                if (s.len == s.data.len) @panic("ecs: component capacity exhausted: " ++ @tagName(tag));
                s.sparse[e.index] = s.len;
                s.dense[s.len] = e.index;
                s.len += 1;
            }
            s.data[s.sparse[e.index]] = value;
        }

        pub fn get(w: *Self, e: Entity, comptime tag: Tag) ?*T(tag) {
            if (!w.valid(e)) return null;
            const s = w.store(tag);
            const i = s.sparse[e.index];
            return if (i == absent) null else &s.data[i];
        }

        /// Every stored value of one component, in storage order (the order queries driven by it visit).
        pub fn items(w: *Self, comptime tag: Tag) []T(tag) {
            const s = w.store(tag);
            return s.data[0..s.len];
        }

        pub fn has(w: *Self, e: Entity, comptime tag: Tag) bool {
            return w.get(e, tag) != null;
        }

        /// Deferred: entity stays queryable until `flush`.
        pub fn kill(w: *Self, e: Entity) void {
            if (w.valid(e)) w.dead.append(w.gpa, e) catch @panic("oom");
        }

        pub fn flush(w: *Self) void {
            for (w.dead.items) |e| {
                if (!w.valid(e)) continue; // killed twice in one tick
                inline for (comptime std.enums.values(Tag)) |tag| removeFrom(w.store(tag), e.index);
                w.alive[e.index] = false;
                w.gens[e.index] +%= 1;
                if (w.gens[e.index] == 0) w.gens[e.index] = 1;
                w.free[w.free_len] = e.index;
                w.free_len += 1;
                w.count -= 1;
            }
            w.dead.clearRetainingCapacity();
        }

        fn removeFrom(s: anytype, idx: u16) void {
            const at = s.sparse[idx];
            if (at == absent) return;
            s.len -= 1;
            const last = s.dense[s.len];
            s.data[at] = s.data[s.len];
            s.dense[at] = last;
            s.sparse[last] = at;
            s.sparse[idx] = absent;
        }

        /// Appends the whole world as bytes (only filled rows of each store). Between ticks: nothing awaits `flush`.
        pub fn save(w: *Self, gpa: std.mem.Allocator, out: *std.ArrayList(u8)) !void {
            std.debug.assert(w.dead.items.len == 0);
            try out.appendSlice(gpa, std.mem.asBytes(&w.gens));
            try out.appendSlice(gpa, std.mem.asBytes(&w.alive));
            try out.appendSlice(gpa, std.mem.asBytes(&w.free_len));
            try out.appendSlice(gpa, std.mem.sliceAsBytes(w.free[0..w.free_len]));
            try out.appendSlice(gpa, std.mem.asBytes(&w.count));
            inline for (comptime std.enums.values(Tag)) |tag| {
                const s = w.store(tag);
                try out.appendSlice(gpa, std.mem.asBytes(&s.len));
                try out.appendSlice(gpa, std.mem.asBytes(&s.sparse));
                try out.appendSlice(gpa, std.mem.sliceAsBytes(s.dense[0..s.len]));
                try out.appendSlice(gpa, std.mem.sliceAsBytes(s.data[0..s.len]));
            }
        }

        /// Puts back what `save` wrote; returns the bytes it used.
        pub fn load(w: *Self, bytes: []const u8) usize {
            var at: usize = 0;
            const take = struct {
                fn f(dst: []u8, src: []const u8, pos: *usize) void {
                    @memcpy(dst, src[pos.*..][0..dst.len]);
                    pos.* += dst.len;
                }
            }.f;
            w.dead.clearRetainingCapacity();
            take(std.mem.asBytes(&w.gens), bytes, &at);
            take(std.mem.asBytes(&w.alive), bytes, &at);
            take(std.mem.asBytes(&w.free_len), bytes, &at);
            take(std.mem.sliceAsBytes(w.free[0..w.free_len]), bytes, &at);
            take(std.mem.asBytes(&w.count), bytes, &at);
            inline for (comptime std.enums.values(Tag)) |tag| {
                const s = w.store(tag);
                take(std.mem.asBytes(&s.len), bytes, &at);
                take(std.mem.asBytes(&s.sparse), bytes, &at);
                take(std.mem.sliceAsBytes(s.dense[0..s.len]), bytes, &at);
                take(std.mem.sliceAsBytes(s.data[0..s.len]), bytes, &at);
            }
            return at;
        }

        /// Iterate entities holding every listed component, driven by the smallest set.
        pub fn query(w: *Self, comptime tags: []const Tag) Query(tags) {
            var best: u16 = absent;
            var dense: []const u16 = &.{};
            inline for (tags) |tag| {
                const s = w.store(tag);
                if (s.len < best) {
                    best = s.len;
                    dense = s.dense[0..s.len];
                }
            }
            return .{ .w = w, .dense = dense };
        }

        pub fn Query(comptime tags: []const Tag) type {
            return struct {
                w: *Self,
                dense: []const u16,
                i: usize = 0,

                pub const Row = struct {
                    e: Entity,
                    w: *Self,

                    pub fn get(r: Row, comptime tag: Tag) *T(tag) {
                        const s = r.w.store(tag);
                        return &s.data[s.sparse[r.e.index]];
                    }
                };

                pub fn next(q: *@This()) ?Row {
                    outer: while (q.i < q.dense.len) {
                        const idx = q.dense[q.i];
                        q.i += 1;
                        inline for (tags) |tag| {
                            if (q.w.store(tag).sparse[idx] == absent) continue :outer;
                        }
                        return .{ .e = .{ .index = idx, .gen = q.w.gens[idx] }, .w = q.w };
                    }
                    return null;
                }
            };
        }
    };
}

test "spawn, query, deferred kill, generations" {
    const W = World(struct { a: u32, b: f32 }, 16);
    const w = try W.init(std.testing.allocator);
    defer w.deinit();
    const e1 = w.spawnWith(.{ .a = 1, .b = 1.5 });
    const e2 = w.spawnWith(.{ .a = 2 });
    const e3 = w.spawnWith(.{ .a = 3, .b = 3.5 });
    var sum: u32 = 0;
    var q = w.query(&.{ .a, .b });
    while (q.next()) |r| sum += r.get(.a).*;
    try std.testing.expectEqual(@as(u32, 4), sum);
    w.kill(e1);
    w.kill(e1);
    try std.testing.expect(w.valid(e1));
    w.flush();
    try std.testing.expect(!w.valid(e1));
    try std.testing.expectEqual(@as(u32, 2), w.count);
    try std.testing.expectEqual(@as(u32, 3), w.get(e3, .a).?.*);
    const e4 = w.spawnWith(.{ .a = 9 });
    try std.testing.expectEqual(e1.index, e4.index); // slot reused
    try std.testing.expect(w.get(e1, .a) == null); // stale handle rejected
    try std.testing.expect(w.get(e2, .b) == null);
}

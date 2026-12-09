//! `zig build deps [-- edges]`: the `src/sim` import graph and its cycles (docs/sim-layers.md).
//! `edges` also lists the imports inside each cycle, leaving out those from `heroes/`.
//! lint.zig calls `analyze` and holds the number of modules in cycles to its budget.
const std = @import("std");

pub const root = "src/sim";

pub const Report = struct {
    /// Module names: paths under `root` without `.zig`, sorted.
    names: []const []const u8,
    /// Imports of each module, as indices into `names`.
    deps: []const []const u32,
    /// Strongly connected components with more than one module, largest first.
    cycles: []const []const u32,
    edges: usize,

    pub fn inCycles(r: Report) usize {
        var n: usize = 0;
        for (r.cycles) |c| n += c.len;
        return n;
    }
};

/// Everything is allocated in `arena`.
pub fn analyze(arena: std.mem.Allocator, io: std.Io) !Report {
    var dir = try std.Io.Dir.cwd().openDir(io, root, .{ .iterate = true });
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var walker = try dir.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.path, ".zig")) continue;
        const name = try arena.dupe(u8, entry.path[0 .. entry.path.len - 4]);
        std.mem.replaceScalar(u8, name, '\\', '/');
        try names.append(arena, name);
    }
    std.mem.sort([]const u8, names.items, {}, lessThan);

    const deps = try arena.alloc([]const u32, names.items.len);
    var edges: usize = 0;
    for (names.items, deps) |name, *out| {
        const text = try dir.readFileAlloc(io, try std.fmt.allocPrint(arena, "{s}.zig", .{name}), arena, .unlimited);
        var list: std.ArrayList(u32) = .empty;
        var from: usize = 0;
        while (std.mem.indexOfPos(u8, text, from, "@import(\"")) |i| {
            const start = i + "@import(\"".len;
            const end = std.mem.indexOfScalarPos(u8, text, start, '"') orelse break;
            from = end;
            const target = try resolve(arena, name, text[start..end]) orelse continue;
            const j = indexOf(names.items, target) orelse continue;
            if (std.mem.indexOfScalar(u32, list.items, j) == null) try list.append(arena, j);
        }
        edges += list.items.len;
        out.* = list.items;
    }
    return .{ .names = names.items, .deps = deps, .cycles = try tarjan(arena, deps), .edges = edges };
}

/// `importer`'s `@import` path as a module name under `root`, or null when it leaves `root` or is not a .zig file.
fn resolve(arena: std.mem.Allocator, importer: []const u8, path: []const u8) !?[]const u8 {
    if (!std.mem.endsWith(u8, path, ".zig")) return null;
    var parts: std.ArrayList([]const u8) = .empty;
    var dir_it = std.mem.splitScalar(u8, importer, '/');
    while (dir_it.next()) |p| try parts.append(arena, p);
    _ = parts.pop(); // the importer's own file name
    var it = std.mem.splitScalar(u8, path[0 .. path.len - 4], '/');
    while (it.next()) |p| {
        if (std.mem.eql(u8, p, ".")) continue;
        if (std.mem.eql(u8, p, "..")) {
            if (parts.items.len == 0) return null;
            _ = parts.pop();
        } else try parts.append(arena, p);
    }
    return try std.mem.join(arena, "/", parts.items);
}

fn indexOf(names: []const []const u8, name: []const u8) ?u32 {
    for (names, 0..) |n, i| if (std.mem.eql(u8, n, name)) return @intCast(i);
    return null;
}

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

/// Tarjan's strongly connected components; only those with two or more modules.
fn tarjan(arena: std.mem.Allocator, deps: []const []const u32) ![]const []const u32 {
    const none = std.math.maxInt(u32);
    const S = struct {
        deps: []const []const u32,
        index: []u32,
        low: []u32,
        on: []bool,
        stack: std.ArrayList(u32) = .empty,
        out: std.ArrayList([]const u32) = .empty,
        next: u32 = 0,
        arena: std.mem.Allocator,

        fn visit(s: *@This(), v: u32) !void {
            s.index[v] = s.next;
            s.low[v] = s.next;
            s.next += 1;
            try s.stack.append(s.arena, v);
            s.on[v] = true;
            for (s.deps[v]) |w| {
                if (s.index[w] == none) {
                    try s.visit(w);
                    s.low[v] = @min(s.low[v], s.low[w]);
                } else if (s.on[w]) s.low[v] = @min(s.low[v], s.index[w]);
            }
            if (s.low[v] != s.index[v]) return;
            var comp: std.ArrayList(u32) = .empty;
            while (true) {
                const w = s.stack.pop().?;
                s.on[w] = false;
                try comp.append(s.arena, w);
                if (w == v) break;
            }
            if (comp.items.len < 2) return;
            std.mem.sort(u32, comp.items, {}, std.sort.asc(u32));
            try s.out.append(s.arena, comp.items);
        }
    };
    var s: S = .{ .deps = deps, .index = try arena.alloc(u32, deps.len), .low = try arena.alloc(u32, deps.len), .on = try arena.alloc(bool, deps.len), .arena = arena };
    @memset(s.index, none);
    @memset(s.on, false);
    for (0..deps.len) |v| if (s.index[v] == none) try s.visit(@intCast(v));
    std.mem.sort([]const u32, s.out.items, {}, struct {
        fn larger(_: void, a: []const u32, b: []const u32) bool {
            return a.len > b.len or (a.len == b.len and a[0] < b[0]);
        }
    }.larger);
    return s.out.items;
}

fn hero(name: []const u8) bool {
    return std.mem.startsWith(u8, name, "heroes/");
}

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const show_edges = if (args.next()) |a| std.mem.eql(u8, a, "edges") else false;
    var arena: std.heap.ArenaAllocator = .init(init.gpa);
    defer arena.deinit();
    const r = try analyze(arena.allocator(), init.io);
    std.debug.print("{s}: {d} modules, {d} imports; {d} modules in {d} cycles\n", .{ root, r.names.len, r.edges, r.inCycles(), r.cycles.len });
    for (r.cycles) |c| {
        var heroes: usize = 0;
        for (c) |v| heroes += @intFromBool(hero(r.names[v]));
        std.debug.print("cycle of {d} ({d} under heroes/):", .{ c.len, heroes });
        for (c) |v| if (!hero(r.names[v])) std.debug.print(" {s}", .{r.names[v]});
        std.debug.print("\n", .{});
        if (!show_edges) continue;
        for (c) |v| {
            if (hero(r.names[v])) continue;
            for (r.deps[v]) |w| if (std.mem.indexOfScalar(u32, c, w) != null) std.debug.print("  {s} -> {s}\n", .{ r.names[v], r.names[w] });
        }
    }
}

test "resolve keeps paths inside the root" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("game", (try resolve(a, "heroes/ahri", "../game.zig")).?);
    try std.testing.expectEqualStrings("heroes/common", (try resolve(a, "heroes/ahri", "common.zig")).?);
    try std.testing.expectEqual(null, try resolve(a, "game", "../style.zig"));
    try std.testing.expectEqual(null, try resolve(a, "game", "std"));
}

test "tarjan finds only multi-module cycles" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    // 0 -> 1 -> 2 -> 0 is a cycle; 3 -> 0 and the self-free leaf 4 are not.
    const deps = [_][]const u32{ &.{1}, &.{2}, &.{ 0, 4 }, &.{0}, &.{} };
    const cycles = try tarjan(arena.allocator(), &deps);
    try std.testing.expectEqual(1, cycles.len);
    try std.testing.expectEqualSlices(u32, &.{ 0, 1, 2 }, cycles[0]);
}

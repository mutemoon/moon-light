//! `zig build lint`: the consistency rules a compiler can't see (docs/workflow.md). Waive one line with `lint:ok`.
const std = @import("std");
const data = @import("sim/data.zig");
const deps = @import("deps.zig");

/// Modules of `src/sim` inside import cycles (docs/sim-layers.md). It may only fall: lower it to the new count.
const sim_cycle_budget = 188;

const Rule = enum { color, shader_color, size };
var failures: usize = 0;

fn fail(path: []const u8, line: usize, comptime fmt: []const u8, args: anytype) void {
    failures += 1;
    std.debug.print("{s}:{d}: " ++ fmt ++ "\n", .{ path, line } ++ args);
}

/// `.{ 0.1, 0.2, 0.3 }` / `rgb(0.1, ...)`: three or four bare numeric literals, not all equal.
fn literalTriple(s: []const u8, open: []const u8, close: u8) bool {
    var from: usize = 0;
    while (std.mem.indexOfPos(u8, s, from, open)) |i| {
        from = i + open.len;
        const end = std.mem.indexOfScalarPos(u8, s, from, close) orelse return false;
        var it = std.mem.splitScalar(u8, s[from..end], ',');
        var n: usize = 0;
        var first: f32 = 0;
        var varied = false;
        const ok = while (it.next()) |p| {
            const x = std.fmt.parseFloat(f32, std.mem.trim(u8, p, " ")) catch break false;
            if (x < 0 or x > 1) break false;
            if (n == 0) first = x;
            varied = varied or (n < 3 and x != first);
            n += 1;
        } else true;
        if (ok and (n == 3 or n == 4) and varied) return true;
    }
    return false;
}

fn check(gpa: std.mem.Allocator, io: std.Io, path: []const u8, max_lines: usize, colors: bool, shader: bool) !void {
    const text = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .unlimited);
    defer gpa.free(text);
    var it = std.mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (it.next()) |line| {
        n += 1;
        if (std.mem.indexOf(u8, line, "lint:ok") != null) continue;
        if (colors and (literalTriple(line, ".{ ", '}') or literalTriple(line, "rgb(", ')')) and std.mem.indexOf(u8, line, "f32{ ") == null)
            fail(path, n, "colour literal outside style.zig", .{});
        if (shader and literalTriple(line, "vec3(", ')') and std.mem.indexOf(u8, line, "0, 1, 0") == null)
            fail(path, n, "colour literal outside style.zig (shader)", .{});
    }
    if (std.mem.startsWith(u8, path, "src/sculpt/warden") and std.mem.indexOf(u8, text, ".mirror = true") != null) fail(path, 1, "mirrored hero part: sculpt each side", .{});
    if (n > max_lines) fail(path, n, "{d} lines, budget {d}: split it", .{ n, max_lines });
}

fn checkRecipesArea(gpa: std.mem.Allocator, io: std.Io) !void {
    const src = try std.Io.Dir.cwd().readFileAlloc(io, "src/recipes.zig", gpa, .unlimited);
    defer gpa.free(src);
    const area_start = std.mem.indexOf(u8, src, ".area =>") orelse {
        fail("src/recipes.zig", 1, "missing .area dispatch", .{});
        return;
    };
    const area_end = std.mem.indexOfPos(u8, src, area_start, ".shot =>") orelse src.len;
    const area_blk = src[area_start..area_end];
    for (0..data.core_hero_count) |idx| {
        var pat_buf: [16]u8 = undefined;
        const pat = try std.fmt.bufPrint(&pat_buf, "{d} =>", .{idx});
        if (std.mem.indexOf(u8, area_blk, pat) == null) {
            fail("src/recipes.zig", 1, ".area missing explicit dispatch for core hero {d}", .{idx});
        }
    }
    if (std.mem.indexOf(u8, area_blk, "else =>")) |ep| {
        const else_blk = area_blk[ep..];
        if (std.mem.indexOf(u8, else_blk, "v.shock(") != null and std.mem.indexOf(u8, else_blk, "a.a.kind == .nova") == null) {
            fail("src/recipes.zig", 1, ".area else fallback emits blind v.shock without .nova/.zone guard", .{});
        }
    }
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    for ([_][]const u8{ "src/app.zig", "src/main.zig", "src/training.zig", "src/look.zig", "src/look_online.zig", "src/look_camps.zig", "src/view.zig", "src/scatter.zig", "src/vfx.zig", "src/recipes.zig", "src/recipes_warden.zig", "src/recipes_ash.zig", "src/recipes_hit.zig", "src/vfx_zon_play.zig", "src/vfx_zon_kit.zig", "src/vfx_zon_beats.zig", "src/vfx_zon_after.zig", "src/vfx_zon_live.zig", "src/vfx_zon_unit.zig", "src/vfx_zon_proj.zig", "src/vfx_zon_field.zig", "src/vfx_zon_wall.zig", "src/metrics.zig", "src/hud.zig", "src/menu.zig", "src/lobby.zig", "src/feedback.zig", "src/forge.zig", "src/ui.zig", "src/anim.zig", "src/sim/data.zig", "src/sim/combat.zig", "src/sim/game.zig", "src/sim/abilities.zig", "src/sim/kits.zig", "src/sim/ai.zig", "src/gfx/renderer.zig", "src/gfx/device.zig", "src/gfx/pipelines.zig", "src/gfx/swapchain.zig", "src/gfx/sync.zig" }) |p| try check(gpa, io, p, 700, true, false);
    for ([_][]const u8{ "src/sculpt/anatomy.zig", "src/sculpt/props.zig", "src/sculpt/flora.zig", "src/sculpt/foliage.zig", "src/sculpt/stone.zig", "src/sculpt/wild.zig", "src/sculpt/warden.zig", "src/sculpt/ash.zig", "src/sculpt/terrain.zig" }) |p| try check(gpa, io, p, 500, false, false);
    for ([_][]const u8{ "shaders/skin.frag", "shaders/ground.frag", "shaders/paint.glsl", "shaders/ui.frag", "shaders/decal.frag", "shaders/icons.glsl", "shaders/lit.glsl" }) |p| try check(gpa, io, p, 300, false, true);
    for ([_]struct { []const u8, usize }{ .{ "AGENTS.md", 125 }, .{ "docs/art.md", 100 }, .{ "docs/heroes.md", 120 }, .{ "docs/standard.md", 80 }, .{ "docs/arch.md", 70 }, .{ "docs/sim-layers.md", 50 }, .{ "docs/workflow.md", 90 }, .{ "docs/backlog.md", 80 }, .{ "docs/net-arch.md", 190 }, .{ "docs/web.md", 90 }, .{ "docs/rl.md", 80 } }) |d| try check(gpa, io, d[0], d[1], false, false);
    try checkRecipesArea(gpa, io);

    // Every hero has a spec sheet, and no two heroes share a hue.
    const heroes = try std.Io.Dir.cwd().readFileAlloc(io, "docs/heroes.md", gpa, .unlimited);
    defer gpa.free(heroes);
    for (std.enums.values(data.HeroKind)) |k| {
        const is_core = @intFromEnum(k) < data.core_hero_count;
        if (is_core and std.mem.indexOf(u8, heroes, @tagName(k)) == null) fail("docs/heroes.md", 1, "no sheet for {t}", .{k});
        const d = data.hero(k);
        if (d.lore.len == 0 or d.passive[1].len == 0) fail("src/sim/data.zig", 1, "{t} lacks lore or passive", .{k});
        if (is_core) {
            for (d.abilities) |a| if (std.mem.indexOf(u8, heroes, a.name) == null) fail("docs/heroes.md", 1, "{s} missing from the sheet", .{a.name});
        }
    }
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    const in_cycles = (try deps.analyze(arena.allocator(), io)).inCycles();
    if (in_cycles > sim_cycle_budget) fail("src/lint.zig", 1, "{d} sim modules in import cycles, budget {d}: break the new cycle (zig build deps -- edges)", .{ in_cycles, sim_cycle_budget });
    if (in_cycles < sim_cycle_budget) fail("src/lint.zig", 1, "{d} sim modules in import cycles: lower sim_cycle_budget from {d}", .{ in_cycles, sim_cycle_budget });
    if (failures > 0) std.process.exit(1);
    std.debug.print("lint ok\n", .{});
}

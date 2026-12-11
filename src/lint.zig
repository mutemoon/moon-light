const std = @import("std");
const data = @import("sim/data.zig");
const deps = @import("deps.zig");

const sim_cycle_budget = 188;
const comment_err_msg = "禁止写注释：请把决策/说明/妥协写进 docs";

const Rule = enum { color, shader_color, size };
const Lang = enum { zig, glsl, ts, tsx };
var failures: usize = 0;

fn fail(path: []const u8, line: usize, comptime fmt: []const u8, args: anytype) void {
    failures += 1;
    std.debug.print("{s}:{d}: " ++ fmt ++ "\n", .{ path, line } ++ args);
}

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

fn isBareLintOk(text: []const u8, start: usize, end: usize) bool {
    var ls = start;
    while (ls > 0 and text[ls - 1] != '\n') ls -= 1;
    const before = std.mem.trim(u8, text[ls..start], " \t");
    if (before.len == 0) return false;
    const raw = std.mem.trimEnd(u8, text[start..end], " \t\r");
    return std.mem.eql(u8, raw, "// lint:ok");
}

fn isIdentStart(c: u8) bool {
    return std.ascii.isAlphabetic(c) or c == '_' or c == '$';
}

fn isIdentChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_' or c == '$';
}

fn isRegexKeyword(word: []const u8) bool {
    const kws = [_][]const u8{
        "return", "throw", "case", "delete", "void", "typeof", "in",
        "instanceof", "of", "new", "yield", "await", "else", "do",
    };
    for (kws) |kw| if (std.mem.eql(u8, word, kw)) return true;
    return false;
}

fn scanZigComments(gpa: std.mem.Allocator, text: []const u8, bad_lines: *std.ArrayList(usize)) !void {
    var i: usize = 0;
    var line: usize = 1;
    while (i < text.len) {
        const c = text[i];
        if (c == '\n') {
            line += 1;
            i += 1;
            continue;
        }
        if (c == '\\' and i + 1 < text.len and text[i + 1] == '\\') {
            i += 2;
            while (i < text.len and text[i] != '\n') i += 1;
            continue;
        }
        if (c == '"') {
            i += 1;
            while (i < text.len) {
                if (text[i] == '\\') {
                    if (i + 1 < text.len and text[i + 1] == '\n') line += 1;
                    i = @min(text.len, i + 2);
                } else if (text[i] == '"') {
                    i += 1;
                    break;
                } else {
                    if (text[i] == '\n') line += 1;
                    i += 1;
                }
            }
            continue;
        }
        if (c == '\'') {
            i += 1;
            while (i < text.len) {
                if (text[i] == '\\') {
                    if (i + 1 < text.len and text[i + 1] == '\n') line += 1;
                    i = @min(text.len, i + 2);
                } else if (text[i] == '\'') {
                    i += 1;
                    break;
                } else {
                    if (text[i] == '\n') line += 1;
                    i += 1;
                }
            }
            continue;
        }
        if (c == '/' and i + 1 < text.len and text[i + 1] == '/') {
            const start = i;
            i += 2;
            while (i < text.len and text[i] != '\n') i += 1;
            if (!isBareLintOk(text, start, i)) try bad_lines.append(gpa, line);
            continue;
        }
        if (c == '/' and i + 1 < text.len and text[i + 1] == '*') {
            const start_line = line;
            try bad_lines.append(gpa, start_line);
            i += 2;
            while (i < text.len) {
                if (text[i] == '\n') {
                    line += 1;
                    i += 1;
                } else if (text[i] == '*' and i + 1 < text.len and text[i + 1] == '/') {
                    i += 2;
                    break;
                } else {
                    i += 1;
                }
            }
            continue;
        }
        i += 1;
    }
}

fn scanGlslComments(gpa: std.mem.Allocator, text: []const u8, bad_lines: *std.ArrayList(usize)) !void {
    var i: usize = 0;
    var line: usize = 1;
    while (i < text.len) {
        const c = text[i];
        if (c == '\n') {
            line += 1;
            i += 1;
            continue;
        }
        if (c == '"') {
            i += 1;
            while (i < text.len) {
                if (text[i] == '\\') {
                    if (i + 1 < text.len and text[i + 1] == '\n') line += 1;
                    i = @min(text.len, i + 2);
                } else if (text[i] == '"') {
                    i += 1;
                    break;
                } else {
                    if (text[i] == '\n') line += 1;
                    i += 1;
                }
            }
            continue;
        }
        if (c == '/' and i + 1 < text.len and text[i + 1] == '/') {
            const start = i;
            const start_line = line;
            var continued = false;
            i += 2;
            while (i < text.len) {
                if (text[i] == '\\' and i + 1 < text.len and text[i + 1] == '\n') {
                    continued = true;
                    line += 1;
                    i += 2;
                } else if (text[i] == '\n') {
                    break;
                } else {
                    i += 1;
                }
            }
            if (continued or !isBareLintOk(text, start, i)) try bad_lines.append(gpa, start_line);
            continue;
        }
        if (c == '/' and i + 1 < text.len and text[i + 1] == '*') {
            try bad_lines.append(gpa, line);
            i += 2;
            while (i < text.len) {
                if (text[i] == '\n') {
                    line += 1;
                    i += 1;
                } else if (text[i] == '*' and i + 1 < text.len and text[i + 1] == '/') {
                    i += 2;
                    break;
                } else {
                    i += 1;
                }
            }
            continue;
        }
        i += 1;
    }
}

fn scanTsComments(gpa: std.mem.Allocator, text: []const u8, is_tsx: bool, bad_lines: *std.ArrayList(usize)) !void {
    const Mode = enum { ts, jsx_tag, jsx_text };
    const BraceKind = enum { brace, template, jsx_expr };
    const Frame = struct { kind: BraceKind, next_can_regex: bool };

    var modes: std.ArrayList(Mode) = .empty;
    defer modes.deinit(gpa);
    try modes.append(gpa, .ts);

    var braces: std.ArrayList(Frame) = .empty;
    defer braces.deinit(gpa);

    var i: usize = 0;
    var line: usize = 1;
    var can_start_regex = true;

    while (i < text.len) {
        const mode = modes.items[modes.items.len - 1];
        const c = text[i];

        if (mode == .jsx_text) {
            if (c == '\n') {
                line += 1;
                i += 1;
                continue;
            }
            if (c == '{') {
                try braces.append(gpa, .{ .kind = .jsx_expr, .next_can_regex = true });
                try modes.append(gpa, .ts);
                can_start_regex = true;
                i += 1;
                continue;
            }
            if (c == '<') {
                if (i + 1 < text.len and text[i + 1] == '/') {
                    i += 2;
                    while (i < text.len and text[i] != '>') {
                        if (text[i] == '\n') line += 1;
                        i += 1;
                    }
                    if (i < text.len) i += 1;
                    if (modes.items.len > 1) _ = modes.pop();
                    can_start_regex = false;
                    continue;
                }
                if (i + 1 < text.len and (text[i + 1] == '>' or isIdentStart(text[i + 1]))) {
                    try modes.append(gpa, .jsx_tag);
                    i += 1;
                    continue;
                }
            }
            i += 1;
            continue;
        }

        if (c == '\n') {
            line += 1;
            i += 1;
            continue;
        }
        if (c == ' ' or c == '\t' or c == '\r') {
            i += 1;
            continue;
        }
        if (c == '/' and i + 1 < text.len and text[i + 1] == '/') {
            const start = i;
            i += 2;
            while (i < text.len and text[i] != '\n') i += 1;
            if (!isBareLintOk(text, start, i)) try bad_lines.append(gpa, line);
            continue;
        }
        if (c == '/' and i + 1 < text.len and text[i + 1] == '*') {
            try bad_lines.append(gpa, line);
            i += 2;
            while (i < text.len) {
                if (text[i] == '\n') {
                    line += 1;
                    i += 1;
                } else if (text[i] == '*' and i + 1 < text.len and text[i + 1] == '/') {
                    i += 2;
                    break;
                } else {
                    i += 1;
                }
            }
            continue;
        }
        if (c == '"' or c == '\'') {
            i += 1;
            while (i < text.len) {
                if (text[i] == '\\') {
                    if (i + 1 < text.len and text[i + 1] == '\n') line += 1;
                    i = @min(text.len, i + 2);
                } else if (text[i] == c) {
                    i += 1;
                    break;
                } else {
                    if (text[i] == '\n') line += 1;
                    i += 1;
                }
            }
            can_start_regex = false;
            continue;
        }
        if (c == '`') {
            i += 1;
            while (i < text.len) {
                if (text[i] == '\\') {
                    if (i + 1 < text.len and text[i + 1] == '\n') line += 1;
                    i = @min(text.len, i + 2);
                } else if (text[i] == '$' and i + 1 < text.len and text[i + 1] == '{') {
                    i += 2;
                    try braces.append(gpa, .{ .kind = .template, .next_can_regex = false });
                    try modes.append(gpa, .ts);
                    can_start_regex = true;
                    break;
                } else if (text[i] == '`') {
                    i += 1;
                    can_start_regex = false;
                    break;
                } else {
                    if (text[i] == '\n') line += 1;
                    i += 1;
                }
            }
            continue;
        }

        if (mode == .jsx_tag) {
            if (c == '{') {
                try braces.append(gpa, .{ .kind = .jsx_expr, .next_can_regex = false });
                try modes.append(gpa, .ts);
                can_start_regex = true;
                i += 1;
                continue;
            }
            if (c == '/' and i + 1 < text.len and text[i + 1] == '>') {
                i += 2;
                if (modes.items.len > 1) _ = modes.pop();
                can_start_regex = false;
                continue;
            }
            if (c == '>') {
                i += 1;
                modes.items[modes.items.len - 1] = .jsx_text;
                continue;
            }
            i += 1;
            continue;
        }

        if (is_tsx and can_start_regex and c == '<') {
            if (i + 1 < text.len and text[i + 1] == '/') {
                i += 2;
                can_start_regex = false;
                continue;
            }
            if (i + 1 < text.len and (text[i + 1] == '>' or isIdentStart(text[i + 1]))) {
                try modes.append(gpa, .jsx_tag);
                i += 1;
                can_start_regex = true;
                continue;
            }
        }

        if (c == '/' and can_start_regex) {
            i += 1;
            var in_class = false;
            while (i < text.len) {
                if (text[i] == '\\') {
                    i = @min(text.len, i + 2);
                } else if (text[i] == '[') {
                    in_class = true;
                    i += 1;
                } else if (text[i] == ']' and in_class) {
                    in_class = false;
                    i += 1;
                } else if (text[i] == '/' and !in_class) {
                    i += 1;
                    while (i < text.len and std.ascii.isAlphabetic(text[i])) i += 1;
                    break;
                } else if (text[i] == '\n') {
                    line += 1;
                    i += 1;
                    break;
                } else {
                    i += 1;
                }
            }
            can_start_regex = false;
            continue;
        }

        if (c == '{') {
            try braces.append(gpa, .{ .kind = .brace, .next_can_regex = false });
            can_start_regex = true;
            i += 1;
            continue;
        }
        if (c == '}') {
            if (braces.pop()) |fr| {
                if (fr.kind == .template) {
                    if (modes.items.len > 1) _ = modes.pop();
                    i += 1;
                    while (i < text.len) {
                        if (text[i] == '\\') {
                            if (i + 1 < text.len and text[i + 1] == '\n') line += 1;
                            i = @min(text.len, i + 2);
                        } else if (text[i] == '$' and i + 1 < text.len and text[i + 1] == '{') {
                            i += 2;
                            try braces.append(gpa, .{ .kind = .template, .next_can_regex = false });
                            try modes.append(gpa, .ts);
                            can_start_regex = true;
                            break;
                        } else if (text[i] == '`') {
                            i += 1;
                            can_start_regex = false;
                            break;
                        } else {
                            if (text[i] == '\n') line += 1;
                            i += 1;
                        }
                    }
                    continue;
                } else if (fr.kind == .jsx_expr) {
                    if (modes.items.len > 1) _ = modes.pop();
                    can_start_regex = fr.next_can_regex;
                    i += 1;
                    continue;
                }
            }
            can_start_regex = false;
            i += 1;
            continue;
        }
        if ((c == '+' and i + 1 < text.len and text[i + 1] == '+') or
            (c == '-' and i + 1 < text.len and text[i + 1] == '-'))
        {
            can_start_regex = false;
            i += 2;
            continue;
        }
        if (c == '=' and i + 1 < text.len and text[i + 1] == '>') {
            can_start_regex = true;
            i += 2;
            continue;
        }
        if (isIdentStart(c)) {
            const s = i;
            while (i < text.len and isIdentChar(text[i])) i += 1;
            can_start_regex = isRegexKeyword(text[s..i]);
            continue;
        }
        if (std.ascii.isDigit(c)) {
            while (i < text.len and (isIdentChar(text[i]) or text[i] == '.')) i += 1;
            can_start_regex = false;
            continue;
        }
        if (c == ')' or c == ']' or c == '}') {
            can_start_regex = false;
        } else if (std.mem.indexOfScalar(u8, "([{:;,=?+-*%&|^!~<>", c) != null) {
            can_start_regex = true;
        }
        i += 1;
    }
}

fn findCommentLines(gpa: std.mem.Allocator, text: []const u8, lang: Lang) ![]usize {
    var list: std.ArrayList(usize) = .empty;
    errdefer list.deinit(gpa);
    switch (lang) {
        .zig => try scanZigComments(gpa, text, &list),
        .glsl => try scanGlslComments(gpa, text, &list),
        .ts => try scanTsComments(gpa, text, false, &list),
        .tsx => try scanTsComments(gpa, text, true, &list),
    }
    return list.toOwnedSlice(gpa);
}

fn langForPath(path: []const u8) ?Lang {
    if (std.mem.endsWith(u8, path, ".zig")) return .zig;
    if (std.mem.endsWith(u8, path, ".glsl") or
        std.mem.endsWith(u8, path, ".vert") or
        std.mem.endsWith(u8, path, ".frag") or
        std.mem.endsWith(u8, path, ".comp")) return .glsl;
    if (std.mem.endsWith(u8, path, ".tsx")) return .tsx;
    if (std.mem.endsWith(u8, path, ".ts")) return .ts;
    return null;
}

fn hasSkippedDir(path: []const u8) bool {
    var it = std.mem.splitAny(u8, path, "/\\");
    while (it.next()) |seg| {
        if (std.mem.eql(u8, seg, "node_modules") or
            std.mem.eql(u8, seg, "dist") or
            std.mem.eql(u8, seg, ".git") or
            std.mem.eql(u8, seg, ".zig-cache") or
            std.mem.eql(u8, seg, "zig-out")) return true;
    }
    return false;
}

fn checkFileCommentsLang(gpa: std.mem.Allocator, io: std.Io, path: []const u8, lang: Lang) !void {
    const text = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .unlimited);
    defer gpa.free(text);
    const bad = try findCommentLines(gpa, text, lang);
    defer gpa.free(bad);
    for (bad) |ln| fail(path, ln, "{s}", .{comment_err_msg});
}

fn checkFileComments(gpa: std.mem.Allocator, io: std.Io, path: []const u8) !void {
    const lang = langForPath(path) orelse return;
    try checkFileCommentsLang(gpa, io, path, lang);
}

fn checkDirComments(gpa: std.mem.Allocator, io: std.Io, root: []const u8) !void {
    var dir = std.Io.Dir.cwd().openDir(io, root, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer dir.close(io);
    var walker = try dir.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        if (hasSkippedDir(entry.path)) continue;
        if (langForPath(entry.path) == null) continue;
        const full = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ root, entry.path });
        defer gpa.free(full);
        std.mem.replaceScalar(u8, full, '\\', '/');
        try checkFileComments(gpa, io, full);
    }
}

fn checkAllComments(gpa: std.mem.Allocator, io: std.Io) !void {
    try checkFileComments(gpa, io, "build.zig");
    try checkFileCommentsLang(gpa, io, "src/c.h", .glsl);
    for ([_][]const u8{ "src", "studio/src", "shaders", "studio/shaders", "web" }) |root| {
        try checkDirComments(gpa, io, root);
    }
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
    for ([_][]const u8{ "src/app.zig", "src/main.zig", "src/training.zig", "src/look.zig", "src/look_online.zig", "src/look_camps.zig", "src/view.zig", "src/scatter.zig", "src/vfx.zig", "src/recipes.zig", "src/recipes_warden.zig", "src/recipes_ash.zig", "src/recipes_hit.zig", "src/vfx_zon_play.zig", "src/vfx_zon_kit.zig", "src/vfx_zon_beats.zig", "src/vfx_zon_after.zig", "src/vfx_zon_live.zig", "src/vfx_zon_unit.zig", "src/vfx_zon_proj.zig", "src/vfx_zon_field.zig", "src/vfx_zon_wall.zig", "src/metrics.zig", "src/hud.zig", "src/hud_cc.zig", "src/menu.zig", "src/lobby.zig", "src/feedback.zig", "src/forge.zig", "src/ui.zig", "src/anim.zig", "src/sim/data.zig", "src/sim/combat.zig", "src/sim/game.zig", "src/sim/abilities.zig", "src/sim/kits.zig", "src/sim/ai.zig", "src/gfx/renderer.zig", "src/gfx/device.zig", "src/gfx/pipelines.zig", "src/gfx/swapchain.zig", "src/gfx/sync.zig" }) |p| try check(gpa, io, p, 700, true, false);
    for ([_][]const u8{ "src/sculpt/anatomy.zig", "src/sculpt/props.zig", "src/sculpt/flora.zig", "src/sculpt/foliage.zig", "src/sculpt/stone.zig", "src/sculpt/wild.zig", "src/sculpt/warden.zig", "src/sculpt/ash.zig", "src/sculpt/terrain.zig" }) |p| try check(gpa, io, p, 500, false, false);
    for ([_][]const u8{ "shaders/skin.frag", "shaders/ground.frag", "shaders/paint.glsl", "shaders/ui.frag", "shaders/decal.frag", "shaders/icons.glsl", "shaders/lit.glsl" }) |p| try check(gpa, io, p, 300, false, true);
    for ([_]struct { []const u8, usize }{ .{ "AGENTS.md", 125 }, .{ "docs/art.md", 100 }, .{ "docs/heroes.md", 120 }, .{ "docs/standard.md", 80 }, .{ "docs/arch.md", 70 }, .{ "docs/sim-layers.md", 50 }, .{ "docs/workflow.md", 90 }, .{ "docs/decisions.md", 120 }, .{ "docs/backlog.md", 80 }, .{ "docs/net-arch.md", 190 }, .{ "docs/web.md", 90 }, .{ "docs/rl.md", 80 } }) |d| try check(gpa, io, d[0], d[1], false, false);
    try checkRecipesArea(gpa, io);
    try checkAllComments(gpa, io);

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

test "no-comments: catches all comment forms and rejects lint:ok prose" {
    const alloc = std.testing.allocator;
    const zig_bad = try findCommentLines(alloc,
        \\//! module doc
        \\/// symbol doc
        \\const x = 1; // inline comment
        \\const y = 2; // lint:ok extra prose
        \\// lint:ok
        \\/* block */
    , .zig);
    defer alloc.free(zig_bad);
    try std.testing.expectEqualSlices(usize, &.{ 1, 2, 3, 4, 5, 6 }, zig_bad);

    const glsl_bad = try findCommentLines(alloc,
        \\vec3 a = vec3(1.0); // trailing
        \\/* multi
        \\   line */
        \\float b = 1.0; // lint:ok why
    , .glsl);
    defer alloc.free(glsl_bad);
    try std.testing.expectEqualSlices(usize, &.{ 1, 2, 4 }, glsl_bad);

    const tsx_bad = try findCommentLines(alloc,
        \\const a = 1; // ts line
        \\/** jsdoc */
        \\const b = `x/${/* tpl comment */ 1}`;
        \\export const C = () => <div>{/* jsx comment */}</div>;
    , .tsx);
    defer alloc.free(tsx_bad);
    try std.testing.expectEqualSlices(usize, &.{ 1, 2, 3, 4 }, tsx_bad);
}

test "no-comments: ignores strings, multiline literals, regexes, JSX text, and bare lint:ok" {
    const alloc = std.testing.allocator;
    const zig_ok = try findCommentLines(alloc,
        \\const u1 = "https://example.com/a//b";
        \\const u2 = "file:///tmp/x/*y*/";
        \\const c1 = '/';
        \\const c2 = '\'';
        \\const c3 = '\\';
        \\const ml =
        \\    \\ // not a zig comment
        \\    \\ /* also raw */
        \\;
        \\const p = .{ 1, 0, 0, 1 }; // lint:ok
    , .zig);
    defer alloc.free(zig_ok);
    try std.testing.expectEqual(@as(usize, 0), zig_ok.len);

    const glsl_ok = try findCommentLines(alloc,
        \\#include "common.glsl"
        \\const char* s = "http://x//y";
        \\vec3 c = vec3(0.1, 0.2, 0.3); // lint:ok
    , .glsl);
    defer alloc.free(glsl_ok);
    try std.testing.expectEqual(@as(usize, 0), glsl_ok.len);

    const tsx_ok = try findCommentLines(alloc,
        \\const url = "https://moon.example/a//b";
        \\const tpl = `moon://${host}//t.${t}`;
        \\const re1 = /^moon:\/\/[a-z]+\/t\./;
        \\const re2 = /\/+$/;
        \\const re3 = /[//]/;
        \\const div = a / b;
        \\export const V = () => <div className="a/b">https://moon.example 1/2</div>;
    , .tsx);
    defer alloc.free(tsx_ok);
    try std.testing.expectEqual(@as(usize, 0), tsx_ok.len);
    try std.testing.expect(std.mem.indexOf(u8, comment_err_msg, "请把决策/说明/妥协写进 docs") != null);
}

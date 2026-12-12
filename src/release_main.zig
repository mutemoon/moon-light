const std = @import("std");
const builtin = @import("builtin");
const update = @import("update.zig");
const policy = @import("rl/policy.zig");
const weights = @import("rl/weights.zig");
const Ed25519 = std.crypto.sign.Ed25519;
const Dir = std.Io.Dir;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    var it = try init.minimal.args.iterateAllocator(arena);
    _ = it.next();
    const cmd = it.next() orelse return error.Usage;
    if (std.mem.eql(u8, cmd, "keygen")) {
        const path = it.next() orelse return error.Usage;
        var seed: [32]u8 = undefined;
        try io.randomSecure(&seed);
        const hex = std.fmt.bytesToHex(seed, .lower);
        const perms: std.Io.File.Permissions = if (builtin.os.tag == .windows) .default_file else .fromMode(0o600);
        var file = try Dir.cwd().createFile(io, path, .{ .exclusive = true, .permissions = perms });
        defer file.close(io);
        try file.writeStreamingAll(io, &hex);
        const pair = try Ed25519.KeyPair.generateDeterministic(seed);
        var buf: [128]u8 = undefined;
        var w = std.Io.File.stdout().writerStreaming(io, &buf);
        try w.interface.print("{s}\n", .{std.fmt.bytesToHex(pair.public_key.toBytes(), .lower)});
        return w.interface.flush();
    }
    if (std.mem.eql(u8, cmd, "pack-ai")) return packAi(io, arena, &it);
    if (!std.mem.eql(u8, cmd, "pack")) return error.Usage;
    const root_path = it.next() orelse return error.Usage;
    const platform = it.next() orelse return error.Usage;
    const build = try std.fmt.parseInt(u32, it.next() orelse return error.Usage, 10);
    const key_path = it.next() orelse return error.Usage;
    const out_path = it.next() orelse return error.Usage;
    const pair = try loadSigningKey(io, key_path);

    var root = try Dir.cwd().openDir(io, root_path, .{ .iterate = true });
    defer root.close(io);
    try Dir.cwd().createDirPath(io, try std.fmt.allocPrint(arena, "{s}/f", .{out_path}));
    var files: std.ArrayList(update.File) = .empty;
    var walker = try root.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |e| {
        if (e.kind == .directory) continue;
        if (e.kind != .file) return error.OnlyPlainFiles;
        const path = try arena.dupe(u8, e.path);
        if (!update.safePath(path)) return error.UnsafePath;
        const text = try root.readFileAlloc(io, path, arena, .unlimited);
        var digest: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(text, &digest, .{});
        const name = try arena.dupe(u8, &std.fmt.bytesToHex(digest, .lower));
        try files.append(arena, .{ .path = path, .size = text.len, .sha256 = name });
        const gz = try std.fmt.allocPrint(arena, "{s}/f/{s}.gz", .{ out_path, name });
        if (Dir.cwd().access(io, gz, .{})) |_| continue else |_| {}
        const full = try std.fs.path.join(arena, &.{ root_path, path });
        const z = try std.process.run(arena, io, .{ .argv = &.{ "gzip", "-9nc", full }, .stdout_limit = .unlimited });
        if (z.term != .exited or z.term.exited != 0) return error.Gzip;
        try Dir.cwd().writeFile(io, .{ .sub_path = gz, .data = z.stdout });
    }
    std.mem.sort(update.File, files.items, {}, struct {
        fn less(_: void, a: update.File, b: update.File) bool {
            return std.mem.lessThan(u8, a.path, b.path);
        }
    }.less);
    const list = try std.json.Stringify.valueAlloc(arena, update.Manifest{ .platform = platform, .build = build, .files = files.items }, .{});
    const base = try std.fmt.allocPrint(arena, "{s}/{s}.json", .{ out_path, platform });
    try Dir.cwd().writeFile(io, .{ .sub_path = base, .data = list });
    const sig = (try pair.sign(list, null)).toBytes();
    try Dir.cwd().writeFile(io, .{ .sub_path = try std.fmt.allocPrint(arena, "{s}.sig", .{base}), .data = &sig });
    try update.verify(list, &sig, pair.public_key.toBytes());
    std.debug.print("{s} build {d}: {d} files\n", .{ platform, build, files.items.len });
}

fn loadSigningKey(io: std.Io, key_path: []const u8) !Ed25519.KeyPair {
    var raw_buf: [128]u8 = undefined;
    const raw = try Dir.cwd().readFile(io, key_path, &raw_buf);
    const got = std.mem.trim(u8, raw, " \t\r\n");
    if (got.len != 64) return error.BadKey;
    var seed: [32]u8 = undefined;
    _ = try std.fmt.hexToBytes(&seed, got);
    return try Ed25519.KeyPair.generateDeterministic(seed);
}

fn writeGzip(arena: std.mem.Allocator, io: std.Io, src_path: []const u8, out_dir: []const u8, sha_hex: []const u8) !void {
    const gz = try std.fmt.allocPrint(arena, "{s}/f/{s}.gz", .{ out_dir, sha_hex });
    if (Dir.cwd().access(io, gz, .{})) |_| return else |_| {}
    const z = try std.process.run(arena, io, .{ .argv = &.{ "gzip", "-9nc", src_path }, .stdout_limit = .unlimited });
    if (z.term != .exited or z.term.exited != 0) return error.Gzip;
    try Dir.cwd().writeFile(io, .{ .sub_path = gz, .data = z.stdout });
}

fn packAi(io: std.Io, arena: std.mem.Allocator, it: anytype) !void {
    const in_path = it.next() orelse return error.Usage;
    const key_path = it.next() orelse return error.Usage;
    const out_path = it.next() orelse return error.Usage;
    const pair = try loadSigningKey(io, key_path);
    const bytes = try Dir.cwd().readFileAlloc(io, in_path, arena, .limited(weights.max_weight_bytes));
    const hdr = try policy.parseHeader(bytes);
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
    const sha_hex = std.fmt.bytesToHex(digest, .lower);
    try Dir.cwd().createDirPath(io, try std.fmt.allocPrint(arena, "{s}/f", .{out_path}));
    try writeGzip(arena, io, in_path, out_path, &sha_hex);
    const list = try std.json.Stringify.valueAlloc(arena, weights.Manifest{
        .channel = weights.channel_name,
        .version = hdr.version,
        .format = policy.format_version,
        .obs_n = hdr.obs_n,
        .tag = hdr.tagSlice(),
        .size = bytes.len,
        .sha256 = &sha_hex,
    }, .{});
    const base = try std.fmt.allocPrint(arena, "{s}/{s}.json", .{ out_path, weights.channel_name });
    try Dir.cwd().writeFile(io, .{ .sub_path = base, .data = list });
    const sig = (try pair.sign(list, null)).toBytes();
    try Dir.cwd().writeFile(io, .{ .sub_path = try std.fmt.allocPrint(arena, "{s}.sig", .{base}), .data = &sig });
    try update.verify(list, &sig, pair.public_key.toBytes());
    std.debug.print("ai-duel v{d} ({s}): {d} bytes, sha256={s}\n", .{ hdr.version, hdr.tagSlice(), bytes.len, &sha_hex });
}

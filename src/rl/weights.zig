const std = @import("std");
const builtin = @import("builtin");
const policy_mod = @import("policy.zig");
const update = @import("../update.zig");
const Dir = std.Io.Dir;
const Sha256 = std.crypto.hash.sha2.Sha256;

pub const channel_name = "ai-duel";
pub const max_weight_bytes: u64 = 32 * 1024 * 1024;
const file_name = "duel.moonai";
const tmp_name = "duel.tmp";

pub const Manifest = struct {
    channel: []const u8,
    version: u32,
    format: u32,
    obs_n: u32,
    tag: []const u8,
    size: u64,
    sha256: []const u8,
};

pub const State = enum(u8) { idle, checking, current, downloading, ready_hot, offline, incompatible, failed };
pub const Source = enum(u8) { none, override, bundled, cached };

pub const Options = struct {
    url: []const u8 = "",
    key: ?[32]u8 = null,
    expected_obs_n: u32 = 1808,
    cache_dir: ?[]const u8 = null,
    bundle_dir: []const u8 = "",
    override_path: ?[]const u8 = null,
};

pub const Loaded = struct {
    gpa: std.mem.Allocator,
    policy: policy_mod.Policy,
    source: Source,
    sha256: [64]u8,
    refs: std.atomic.Value(u32) = .init(1),

    pub fn retain(l: *Loaded) *Loaded {
        _ = l.refs.fetchAdd(1, .acq_rel);
        return l;
    }

    pub fn release(l: *Loaded) void {
        if (l.refs.fetchSub(1, .acq_rel) == 1) {
            const gpa = l.gpa;
            l.policy.deinit(gpa);
            gpa.destroy(l);
        }
    }
};

pub const Snapshot = struct {
    state: State = .idle,
    source: Source = .none,
    active_version: u32 = 0,
    latest_version: u32 = 0,
    done: u64 = 0,
    total: u64 = 0,
    tag_buf: [32]u8 = @splat(0),
    tag_len: u8 = 0,
    has_policy: bool = false,

    pub fn tagSlice(sn: *const Snapshot) []const u8 {
        return sn.tag_buf[0..sn.tag_len];
    }
};

pub fn resolveKey(raw: []const u8, fallback_pub: []const u8) ?[32]u8 {
    for ([_][]const u8{ raw, fallback_pub }) |cand| {
        const trimmed = std.mem.trim(u8, cand, " \t\r\n");
        if (trimmed.len != 64) continue;
        var out: [32]u8 = undefined;
        if (std.fmt.hexToBytes(&out, trimmed)) |_| return out else |_| {}
    }
    return null;
}

pub fn cacheFolder(gpa: std.mem.Allocator, env: ?*const std.process.Environ.Map, cache_path: []const u8) ?[]u8 {
    if (cache_path.len > 0) return std.fs.path.join(gpa, &.{ cache_path, "ai" }) catch null;
    const e = env orelse return null;
    return switch (builtin.os.tag) {
        .windows => blk: {
            const base = e.get("LOCALAPPDATA") orelse break :blk null;
            break :blk std.fs.path.join(gpa, &.{ base, "moon-light", "ai" }) catch null;
        },
        .macos, .ios => blk: {
            const home = e.get("HOME") orelse break :blk null;
            break :blk std.fs.path.join(gpa, &.{ home, "Library/Caches/cn.mutemoon.moba/ai" }) catch null;
        },
        else => blk: {
            const home = e.get("HOME") orelse break :blk null;
            break :blk std.fs.path.join(gpa, &.{ home, ".cache/moon-light/ai" }) catch null;
        },
    };
}

pub const Store = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    url: []u8,
    key: ?[32]u8,
    expected_obs_n: u32,
    cache_dir: ?[]u8,
    bundle_dir: []u8,
    override_path: ?[]u8,
    mutex: std.Io.Mutex = .init,
    active: ?*Loaded = null,
    state: std.atomic.Value(State) = .init(.idle),
    done: std.atomic.Value(u64) = .init(0),
    total: std.atomic.Value(u64) = .init(0),
    latest_version: std.atomic.Value(u32) = .init(0),
    last_fetched: std.atomic.Value(u64) = .init(0),
    stop: std.atomic.Value(bool) = .init(false),
    again: std.atomic.Value(bool) = .init(false),
    hold: std.atomic.Value(bool) = .init(false),
    thread: ?std.Thread = null,

    pub fn init(gpa: std.mem.Allocator, io: std.Io, o: Options) !*Store {
        const s = try gpa.create(Store);
        errdefer gpa.destroy(s);
        const url = try gpa.dupe(u8, o.url);
        errdefer gpa.free(url);
        const bundle_dir = try gpa.dupe(u8, o.bundle_dir);
        errdefer gpa.free(bundle_dir);
        const cache_dir: ?[]u8 = if (o.cache_dir) |p| try gpa.dupe(u8, p) else null;
        errdefer if (cache_dir) |p| gpa.free(p);
        const override_path: ?[]u8 = if (o.override_path) |p| try gpa.dupe(u8, p) else null;
        errdefer if (override_path) |p| gpa.free(p);
        s.* = .{
            .gpa = gpa,
            .io = io,
            .url = url,
            .key = o.key,
            .expected_obs_n = o.expected_obs_n,
            .cache_dir = cache_dir,
            .bundle_dir = bundle_dir,
            .override_path = override_path,
        };
        return s;
    }

    pub fn start(gpa: std.mem.Allocator, io: std.Io, o: Options) !*Store {
        const s = try init(gpa, io, o);
        errdefer s.finish();
        s.loadLocal();
        if (s.override_path == null and s.url.len > 0 and s.key != null) {
            s.thread = try std.Thread.spawn(.{}, work, .{s});
        }
        return s;
    }

    pub fn finish(s: *Store) void {
        s.stop.store(true, .release);
        if (s.thread) |t| t.join();
        s.lock();
        const prev = s.active;
        s.active = null;
        s.unlock();
        if (prev) |p| p.release();
        const gpa = s.gpa;
        gpa.free(s.url);
        gpa.free(s.bundle_dir);
        if (s.cache_dir) |p| gpa.free(p);
        if (s.override_path) |p| gpa.free(p);
        gpa.destroy(s);
    }

    fn lock(s: *Store) void {
        s.mutex.lockUncancelable(s.io);
    }

    fn unlock(s: *Store) void {
        s.mutex.unlock(s.io);
    }

    pub fn acquire(s: *Store) ?*Loaded {
        s.lock();
        defer s.unlock();
        return if (s.active) |a| a.retain() else null;
    }

    pub fn snapshot(s: *Store) Snapshot {
        s.lock();
        defer s.unlock();
        var out: Snapshot = .{
            .state = s.state.load(.acquire),
            .latest_version = s.latest_version.load(.acquire),
            .done = s.done.load(.acquire),
            .total = s.total.load(.acquire),
        };
        if (s.active) |a| {
            out.has_policy = true;
            out.source = a.source;
            out.active_version = a.policy.header.version;
            out.tag_buf = a.policy.header.tag_buf;
            out.tag_len = a.policy.header.tag_len;
        }
        return out;
    }

    pub fn recheck(s: *Store) void {
        s.again.store(true, .release);
    }

    pub fn loadLocal(s: *Store) void {
        if (s.override_path) |ov| {
            const loaded = loadFromPath(s.gpa, s.io, ov, .override, s.expected_obs_n) catch {
                s.state.store(.failed, .release);
                return;
            };
            s.installLoaded(loaded);
            s.latest_version.store(loaded.policy.header.version, .release);
            s.state.store(.current, .release);
            return;
        }

        var best: ?*Loaded = null;
        if (s.cache_dir) |cd| {
            const cp = std.fs.path.join(s.gpa, &.{ cd, file_name }) catch null;
            if (cp) |path| {
                defer s.gpa.free(path);
                if (loadFromPath(s.gpa, s.io, path, .cached, s.expected_obs_n)) |cand| {
                    best = pickBetter(best, cand);
                } else |_| {}
            }
        }

        var arena_state: std.heap.ArenaAllocator = .init(s.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        var candidates: [5]?[]const u8 = .{ null, null, "zig-out/ai/" ++ file_name, "assets/ai/" ++ file_name, null };
        var idx: usize = 0;
        if (s.bundle_dir.len > 0) {
            candidates[idx] = std.fs.path.join(arena, &.{ s.bundle_dir, "ai", file_name }) catch null;
            idx += 1;
        }
        if (std.process.executableDirPathAlloc(s.io, arena)) |exe_dir| {
            candidates[idx] = std.fs.path.join(arena, &.{ exe_dir, "ai", file_name }) catch null;
            idx += 1;
            const parent_cand = std.fs.path.join(arena, &.{ exe_dir, "..", "ai", file_name }) catch null;
            if (idx < 4) candidates[idx] = parent_cand else candidates[4] = parent_cand;
        } else |_| {}

        for (candidates) |maybe_path| {
            const path = maybe_path orelse continue;
            if (loadFromPath(s.gpa, s.io, path, .bundled, s.expected_obs_n)) |cand| {
                best = pickBetter(best, cand);
            } else |_| {}
        }

        if (best) |chosen| {
            s.installLoaded(chosen);
            s.latest_version.store(chosen.policy.header.version, .release);
            s.state.store(.current, .release);
        }
    }

    fn pickBetter(prev: ?*Loaded, cand: *Loaded) *Loaded {
        const cur = prev orelse return cand;
        const cv = cand.policy.header.version;
        const pv = cur.policy.header.version;
        if (cv > pv or (cv == pv and cand.source == .cached and cur.source != .cached)) {
            cur.release();
            return cand;
        }
        cand.release();
        return cur;
    }

    fn installLoaded(s: *Store, next: *Loaded) void {
        s.lock();
        const old = s.active;
        s.active = next;
        s.unlock();
        if (old) |p| p.release();
    }

    fn work(s: *Store) void {
        while (true) {
            s.once();
            const st = s.state.load(.acquire);
            const rest: u32 = switch (st) {
                .current, .ready_hot, .incompatible => 18000,
                else => 600,
            };
            var waited: u32 = 0;
            while (waited < rest or s.hold.load(.acquire)) : (waited += 1) {
                if (s.stop.load(.acquire)) return;
                if (waited >= 50 and s.again.swap(false, .acq_rel)) break;
                s.io.sleep(.fromMilliseconds(100), .awake) catch return;
            }
        }
    }

    pub fn once(s: *Store) void {
        s.last_fetched.store(0, .release);
        if (s.override_path != null or s.url.len == 0 or s.key == null) return;
        s.attempt() catch |e| {
            switch (e) {
                error.Stopped => {},
                error.Offline => s.state.store(.offline, .release),
                error.Incompatible => s.state.store(.incompatible, .release),
                error.Forged, error.Damaged, error.UnsupportedFormat, error.InvalidHeader, error.DamagedPayload => s.state.store(.failed, .release),
                else => s.state.store(.failed, .release),
            }
        };
    }

    fn attempt(s: *Store) !void {
        const key = s.key orelse return;
        s.lock();
        const had_active = s.active != null;
        const cur_ver: u32 = if (s.active) |a| a.policy.header.version else 0;
        const prev_hot = s.state.load(.acquire) == .ready_hot;
        s.unlock();

        if (!prev_hot) s.state.store(.checking, .release);

        var arena_state: std.heap.ArenaAllocator = .init(s.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();

        var http: std.http.Client = .{ .allocator = s.gpa, .io = s.io };
        defer http.deinit();

        const list_url = try std.fmt.allocPrint(arena, "{s}/{s}.json", .{ s.url, channel_name });
        const sig_url = try std.fmt.allocPrint(arena, "{s}/{s}.json.sig", .{ s.url, channel_name });
        const list = try s.get(&http, arena, list_url);
        const sig = try s.get(&http, arena, sig_url);
        try update.verify(list, sig, key);

        const m = std.json.parseFromSliceLeaky(Manifest, arena, list, .{ .ignore_unknown_fields = true }) catch return error.Damaged;
        if (!std.mem.eql(u8, m.channel, channel_name)) return error.Forged;
        if (m.sha256.len != 64 or m.version == 0 or m.size <= policy_mod.header_size or m.size > max_weight_bytes) return error.Damaged;
        if (m.format != policy_mod.format_version or m.obs_n != s.expected_obs_n) return error.Incompatible;

        if (had_active and m.version <= cur_ver) {
            s.latest_version.store(@max(cur_ver, m.version), .release);
            s.state.store(if (prev_hot) .ready_hot else .current, .release);
            return;
        }

        const cd = s.cache_dir orelse return error.NoCacheDir;
        try Dir.cwd().createDirPath(s.io, cd);
        var dir = try Dir.cwd().openDir(s.io, cd, .{});
        defer dir.close(s.io);

        s.total.store(m.size, .release);
        s.done.store(0, .release);
        s.state.store(.downloading, .release);

        errdefer dir.deleteFile(s.io, tmp_name) catch {};
        try s.fetchGzip(&http, arena, dir, m);

        const bytes = dir.readFileAlloc(s.io, tmp_name, s.gpa, .limited(max_weight_bytes)) catch return error.Damaged;
        defer s.gpa.free(bytes);
        if (bytes.len != m.size) return error.Damaged;

        var sha: [Sha256.digest_length]u8 = undefined;
        Sha256.hash(bytes, &sha, .{});
        const hex = std.fmt.bytesToHex(sha, .lower);
        if (!std.mem.eql(u8, &hex, m.sha256)) return error.Damaged;

        var pol = try policy_mod.Policy.fromBytes(s.gpa, bytes);
        errdefer pol.deinit(s.gpa);
        if (pol.header.version != m.version or pol.header.obs_n != s.expected_obs_n) return error.Damaged;

        try s.moveReplace(arena, dir, cd, tmp_name, file_name);

        const loaded = try s.gpa.create(Loaded);
        loaded.* = .{
            .gpa = s.gpa,
            .policy = pol,
            .source = .cached,
            .sha256 = hex,
        };
        s.installLoaded(loaded);
        s.last_fetched.store(m.size, .release);
        s.latest_version.store(m.version, .release);
        s.state.store(if (had_active) .ready_hot else .current, .release);
    }

    fn get(s: *Store, http: *std.http.Client, arena: std.mem.Allocator, url: []const u8) ![]const u8 {
        var out: std.Io.Writer.Allocating = .init(arena);
        const res = http.fetch(.{ .location = .{ .url = url }, .response_writer = &out.writer }) catch return error.Offline;
        if (s.stop.load(.acquire)) return error.Stopped;
        if (res.status != .ok) return error.Offline;
        return out.written();
    }

    fn fetchGzip(s: *Store, http: *std.http.Client, arena: std.mem.Allocator, dir: Dir, m: Manifest) !void {
        const url = try std.fmt.allocPrint(arena, "{s}/f/{s}.gz", .{ s.url, m.sha256 });
        var req = http.request(.GET, std.Uri.parse(url) catch return error.Damaged, .{ .headers = .{ .accept_encoding = .omit } }) catch return error.Damaged;
        defer req.deinit();
        req.sendBodiless() catch return error.Damaged;
        var res = req.receiveHead(&.{}) catch return error.Damaged;
        if (res.head.status != .ok) return error.Damaged;
        var transfer: [16 * 1024]u8 = undefined;
        var window: [std.compress.flate.max_window_len]u8 = undefined;
        var inflate: std.compress.flate.Decompress = .init(res.reader(&transfer), .gzip, &window);
        var file = try dir.createFile(s.io, tmp_name, .{});
        defer file.close(s.io);
        var buf: [64 * 1024]u8 = undefined;
        var w = file.writer(s.io, &buf);
        var h: Sha256 = .init(.{});
        var size: u64 = 0;
        while (true) {
            if (s.stop.load(.acquire)) return error.Stopped;
            const part = inflate.reader.peekGreedy(1) catch |e| switch (e) {
                error.EndOfStream => break,
                else => return error.Damaged,
            };
            size += part.len;
            if (size > m.size) return error.Damaged;
            h.update(part);
            try w.interface.writeAll(part);
            _ = s.done.fetchAdd(part.len, .acq_rel);
            inflate.reader.toss(part.len);
        }
        try w.interface.flush();
        if (size != m.size or !std.mem.eql(u8, &std.fmt.bytesToHex(h.finalResult(), .lower), m.sha256)) return error.Damaged;
    }

    fn moveReplace(s: *Store, arena: std.mem.Allocator, dir: Dir, cd: []const u8, from: []const u8, to: []const u8) !void {
        if (builtin.os.tag != .windows) return dir.rename(from, dir, to, s.io);
        const a = try std.unicode.wtf8ToWtf16LeAllocZ(arena, try std.fs.path.join(arena, &.{ cd, from }));
        const b = try std.unicode.wtf8ToWtf16LeAllocZ(arena, try std.fs.path.join(arena, &.{ cd, to }));
        for ([_][:0]u16{ a, b }) |p| for (p) |*ch| if (ch.* == '/') {
            ch.* = '\\';
        };
        if (MoveFileExW(a, b, 1) != 0) return;
        return error.CannotReplace;
    }

    extern "kernel32" fn MoveFileExW([*:0]const u16, [*:0]const u16, u32) callconv(.winapi) i32;
};

fn loadFromPath(gpa: std.mem.Allocator, io: std.Io, path: []const u8, source: Source, expected_obs_n: u32) !*Loaded {
    const bytes = try Dir.cwd().readFileAlloc(io, path, gpa, .limited(max_weight_bytes));
    defer gpa.free(bytes);
    var pol = try policy_mod.Policy.fromBytes(gpa, bytes);
    errdefer pol.deinit(gpa);
    if (pol.header.obs_n != expected_obs_n) return error.Incompatible;
    var sha: [Sha256.digest_length]u8 = undefined;
    Sha256.hash(bytes, &sha, .{});
    const loaded = try gpa.create(Loaded);
    loaded.* = .{
        .gpa = gpa,
        .policy = pol,
        .source = source,
        .sha256 = std.fmt.bytesToHex(sha, .lower),
    };
    return loaded;
}

test "weights store selects newer local cached vs bundled weight" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    const base = "zig-out/test-weights-sel";
    Dir.cwd().deleteTree(io, base) catch {};
    defer Dir.cwd().deleteTree(io, base) catch {};
    try Dir.cwd().createDirPath(io, base ++ "/cache");
    try Dir.cwd().createDirPath(io, base ++ "/bundle/ai");

    const v1 = try policy_mod.buildTestBlob(gpa, true, 1, 1808, 64, 16, 1);
    defer gpa.free(v1);
    const v2 = try policy_mod.buildTestBlob(gpa, true, 2, 1808, 64, 16, 2);
    defer gpa.free(v2);

    try Dir.cwd().writeFile(io, .{ .sub_path = base ++ "/bundle/ai/" ++ file_name, .data = v2 });
    try Dir.cwd().writeFile(io, .{ .sub_path = base ++ "/cache/" ++ file_name, .data = v1 });

    const s = try Store.start(gpa, io, .{ .cache_dir = base ++ "/cache", .bundle_dir = base ++ "/bundle" });
    defer s.finish();
    const sn = s.snapshot();
    try std.testing.expect(sn.has_policy);
    try std.testing.expectEqual(@as(u32, 2), sn.active_version);
    try std.testing.expectEqual(Source.bundled, sn.source);

    const v3 = try policy_mod.buildTestBlob(gpa, true, 3, 1808, 64, 16, 3);
    defer gpa.free(v3);
    try Dir.cwd().writeFile(io, .{ .sub_path = base ++ "/cache/" ++ file_name, .data = v3 });

    const s2 = try Store.start(gpa, io, .{ .cache_dir = base ++ "/cache", .bundle_dir = base ++ "/bundle" });
    defer s2.finish();
    const sn2 = s2.snapshot();
    try std.testing.expectEqual(@as(u32, 3), sn2.active_version);
    try std.testing.expectEqual(Source.cached, sn2.source);
}

test "manifest parsing and signature verification accept valid metadata and reject tampering" {
    const gpa = std.testing.allocator;
    const pair = try std.crypto.sign.Ed25519.KeyPair.generateDeterministic(@splat(9));
    const json =
        \\{"channel":"ai-duel","version":2,"format":1,"obs_n":1808,"tag":"test","size":1234,"sha256":"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"}
    ;
    const sig = (try pair.sign(json, null)).toBytes();
    try update.verify(json, &sig, pair.public_key.toBytes());
    const parsed = try std.json.parseFromSlice(Manifest, gpa, json, .{ .ignore_unknown_fields = true });
    defer parsed.deinit();
    try std.testing.expectEqualStrings(channel_name, parsed.value.channel);
    try std.testing.expectEqual(@as(u32, 2), parsed.value.version);
    var bad_json = try gpa.dupe(u8, json);
    defer gpa.free(bad_json);
    bad_json[25] = '9';
    try std.testing.expectError(error.Forged, update.verify(bad_json, &sig, pair.public_key.toBytes()));
}

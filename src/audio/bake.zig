const std = @import("std");
const cues = @import("cues.zig");
const adpcm = @import("adpcm.zig");
const Sound = cues.Sound;
const Layer = cues.Layer;
const rate: f32 = cues.rate;
const pi = std.math.pi;

fn db(x: f32) f32 {
    return std.math.pow(f32, 10, x / 20);
}
fn toDb(x: f32) f32 {
    return 20 * std.math.log10(@max(x, 1e-6));
}
fn samples(sec: f32) usize {
    return @intFromFloat(@max(0, sec) * rate);
}

fn loudness(x: []const f32, sec: f32) f32 {
    const n = @max(1, @min(x.len, samples(sec)));
    var sum: f64 = 0;
    var best: f64 = 0;
    for (x, 0..) |v, i| {
        sum += @as(f64, v) * v;
        if (i >= n) sum -= @as(f64, x[i - n]) * x[i - n];
        best = @max(best, sum);
    }
    return @floatCast(@sqrt(best / @as(f64, @floatFromInt(n))));
}
fn peak(x: []const f32) f32 {
    var p: f32 = 0;
    for (x) |v| p = @max(p, @abs(v));
    return p;
}

const ClipCache = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    dir: []const u8,
    map: std.StringHashMap([]f32),

    fn load(self: *ClipCache, name: []const u8) ![]f32 {
        if (self.map.get(name)) |cached| return cached;
        const gpa = self.gpa;
        const full = try std.fmt.allocPrint(gpa, "{s}/{s}.wav", .{ self.dir, name });
        const d = std.Io.Dir.cwd().readFileAlloc(self.io, full, gpa, .unlimited) catch |e| {
            std.debug.print("bake: missing clip '{s}' ({t})\n", .{ full, e });
            return e;
        };
        defer gpa.free(d);
        if (d.len < 44 or !std.mem.eql(u8, d[0..4], "RIFF") or std.mem.readInt(u16, d[22..24], .little) != 1 or std.mem.readInt(u32, d[24..28], .little) != cues.rate) {
            std.debug.print("bake: bad wav header in '{s}'\n", .{full});
            return error.BadClip;
        }
        var at: usize = 12;
        while (at + 8 <= d.len and !std.mem.eql(u8, d[at..][0..4], "data")) {
            at += 8 + std.mem.readInt(u32, d[at + 4 ..][0..4], .little);
        }
        if (at + 8 > d.len) return error.BadClip;
        const n = std.mem.readInt(u32, d[at + 4 ..][0..4], .little) / 2;
        const raw = d[at + 8 ..];
        const x = try gpa.alloc(f32, n);
        for (x, 0..) |*v, i| v.* = @as(f32, @floatFromInt(std.mem.readInt(i16, raw[i * 2 ..][0..2], .little))) / 32768;
        const p = peak(x);
        var first: usize = 0;
        while (first < x.len and @abs(x[first]) < p * 0.04) first += 1;
        const y = x[first -| 44 ..];
        const k = 0.25 / @max(loudness(y, 0.03), 1e-4);
        for (y) |*v| v.* *= k;
        try self.map.put(name, y);
        return y;
    }
};

fn filter(x: []f32, hz: f32, high: bool) void {
    if (hz <= 0) return;
    const w = 2 * pi * @min(hz, rate * 0.45) / rate;
    const al = @sin(w) / (2 * 0.7071);
    const c = @cos(w);
    const b1 = if (high) -(1 + c) else 1 - c;
    const b0 = @abs(b1) / 2;
    const a = 1 + al;
    var s: [4]f32 = @splat(0);
    for (x) |*v| {
        const y = (b0 * v.* + b1 * s[0] + b0 * s[1] + 2 * c * s[2] - (1 - al) * s[3]) / a;
        s = .{ v.*, s[0], y, s[2] };
        v.* = y;
    }
}

fn layer(gpa: std.mem.Allocator, cache: *ClipCache, l: Layer) ![]f32 {
    const src = try cache.load(l.clip);
    const r0 = @max(0.15, l.rate);
    const r1 = if (l.rate_end > 0) @max(0.15, l.rate_end) else r0;
    const avg_r = 0.5 * (r0 + r1);
    const from = @min(@as(f32, @floatFromInt(samples(l.from * r0))), @as(f32, @floatFromInt(src.len - 1)));
    const avail = (@as(f32, @floatFromInt(src.len - 1)) - from) / avg_r;
    const n: usize = @max(2, @as(usize, @intFromFloat(@min(avail, l.len * rate))));
    const out = try gpa.alloc(f32, n);
    if (r0 == r1) {
        for (out, 0..) |*v, i| {
            const p = @min(from + @as(f32, @floatFromInt(i)) * r0, @as(f32, @floatFromInt(src.len - 1)));
            const j: usize = @intFromFloat(p);
            const f = p - @as(f32, @floatFromInt(j));
            v.* = src[j] + (src[@min(j + 1, src.len - 1)] - src[j]) * f;
        }
    } else {
        var p: f32 = from;
        const denom: f32 = @floatFromInt(@max(1, n - 1));
        for (out, 0..) |*v, i| {
            const clp = @min(p, @as(f32, @floatFromInt(src.len - 1)));
            const j: usize = @intFromFloat(clp);
            const f = clp - @as(f32, @floatFromInt(j));
            v.* = src[j] + (src[@min(j + 1, src.len - 1)] - src[j]) * f;
            const t = @as(f32, @floatFromInt(i)) / denom;
            p += r0 + (r1 - r0) * t;
        }
    }
    if (l.rev) std.mem.reverse(f32, out);
    filter(out, l.hp, true);
    filter(out, l.lp, false);
    const ni: f32 = @floatFromInt(@max(1, @min(n, samples(l.in))));
    const no: f32 = @floatFromInt(@max(1, @min(n, samples(l.out))));
    for (out, 0..) |*v, i| {
        const a = @min(1, @as(f32, @floatFromInt(i)) / ni);
        const b = @min(1, @as(f32, @floatFromInt(n - 1 - i)) / no);
        v.* *= db(l.db) * a * b * b;
    }
    return out;
}

fn room(gpa: std.mem.Allocator, x: []f32, wet: f32) !void {
    const tail = try gpa.alloc(f32, x.len);
    @memset(tail, 0);
    for ([_]usize{ 1693, 1933, 2311, 2689 }) |d| {
        const buf = try gpa.alloc(f32, d);
        @memset(buf, 0);
        var lp: f32 = 0;
        for (x, tail, 0..) |v, *t, i| {
            const y = buf[i % d];
            lp += (y - lp) * 0.35;
            buf[i % d] = v + lp * 0.8;
            t.* += y * 0.25;
        }
    }
    for ([_]usize{ 347, 113 }) |d| {
        const buf = try gpa.alloc(f32, d);
        @memset(buf, 0);
        for (tail, 0..) |*t, i| {
            const y = buf[i % d];
            const v = t.* + y * 0.5;
            buf[i % d] = v;
            t.* = y - v * 0.5;
        }
    }
    filter(tail, 180, true);
    for (x, tail) |*v, t| v.* += t * wet;
}

fn take(gpa: std.mem.Allocator, cache: *ClipCache, s: *const Sound, layers: []const Layer) ![]i16 {
    var len: usize = 0;
    var parts: [16][]f32 = undefined;
    for (layers, 0..) |l, i| {
        parts[i] = try layer(gpa, cache, l);
        len = @max(len, samples(l.at) + parts[i].len);
    }
    const tail_s: f32 = if (s.room > 0) @min(0.85, 0.22 + s.room * 1.6) else 0;
    var x = try gpa.alloc(f32, len + samples(tail_s));
    @memset(x, 0);
    for (layers, 0..) |l, i| {
        const at = samples(l.at);
        for (parts[i], x[at..][0..parts[i].len]) |v, *o| o.* += v;
    }
    filter(x, 28, true);
    if (s.room > 0) try room(gpa, x, s.room * 1.6);
    if (s.drive > 0) {
        const k = (0.5 + 2.5 * s.drive) / @max(peak(x), 1e-4);
        for (x) |*v| v.* = std.math.tanh(v.* * k);
    }
    if (s.loop > 0) {
        const f = samples(s.loop);
        const n = x.len - f;
        for (0..f) |i| {
            const a = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(f));
            x[i] = x[i] * @sqrt(a) + x[n + i] * @sqrt(1 - a);
        }
        x = x[0..n];
    }
    const k = db(s.level) / @max(loudness(x, 0.05), 1e-5);
    for (x) |*v| {
        const y = v.* * k;
        const m = @abs(y);
        v.* = if (m < 0.6) y else std.math.sign(y) * (0.6 + 0.35 * std.math.tanh((m - 0.6) / 0.35));
    }
    if (s.loop == 0) {
        var end = x.len;
        while (end > 2 and @abs(x[end - 1]) < 0.001) end -= 1;
        x = x[0..end];
        const no = @min(x.len, samples(0.01));
        for (x[x.len - no ..], 0..) |*v, i| v.* *= 1 - @as(f32, @floatFromInt(i + 1)) / @as(f32, @floatFromInt(no));
    }
    const out = try gpa.alloc(i16, x.len);
    for (out, x) |*o, v| o.* = @intFromFloat(@round(v * 32767));
    return out;
}

fn recipeHash(s: *const Sound) u64 {
    var h: u64 = 14695981039346656037;
    const mix = struct {
        fn bytes(acc: *u64, bs: []const u8) void {
            for (bs) |b| acc.* = (acc.* ^ b) *% 1099511628211;
        }
        fn f(acc: *u64, v: f32) void {
            const bits: u32 = @bitCast(v);
            bytes(acc, std.mem.asBytes(&bits));
        }
    };
    mix.f(&h, s.level);
    mix.f(&h, s.room);
    mix.f(&h, s.drive);
    for (s.takes) |t| {
        for (t) |l| {
            mix.bytes(&h, l.clip);
            mix.f(&h, l.at);
            mix.f(&h, l.from);
            mix.f(&h, l.len);
            mix.f(&h, l.rate);
            mix.f(&h, l.rate_end);
            mix.f(&h, l.db);
            mix.f(&h, l.hp);
            mix.f(&h, l.lp);
            mix.f(&h, l.in);
            mix.f(&h, l.out);
            const rv: u8 = @intFromBool(l.rev);
            mix.bytes(&h, &.{rv});
        }
        mix.bytes(&h, &.{0xFF});
    }
    return h;
}

fn waveHash(pcm: []const i16) u64 {
    var h: u64 = 14695981039346656037;
    const bins = 16;
    const step = @max(1, pcm.len / bins);
    var max_rms: f64 = 1e-6;
    var rms: [bins]f64 = @splat(0);
    var zcr: [bins]u32 = @splat(0);
    for (0..bins) |bi| {
        const a = @min(pcm.len, bi * step);
        const b = @min(pcm.len, if (bi + 1 == bins) pcm.len else (bi + 1) * step);
        var e: f64 = 0;
        var z: u32 = 0;
        var prev: i16 = 0;
        for (pcm[a..b], 0..) |s, k| {
            const fs: f64 = @floatFromInt(s);
            e += fs * fs;
            if (k > 0 and (prev < 0) != (s < 0)) z += 1;
            prev = s;
        }
        rms[bi] = @sqrt(e / @as(f64, @floatFromInt(@max(1, b - a))));
        max_rms = @max(max_rms, rms[bi]);
        zcr[bi] = z;
    }
    const dur_bucket: u32 = @intCast(pcm.len / 2205);
    for (std.mem.asBytes(&dur_bucket)) |b| h = (h ^ b) *% 1099511628211;
    for (0..bins) |bi| {
        const qr: u8 = @intFromFloat(std.math.clamp(rms[bi] / max_rms * 255.0, 0, 255));
        const qz: u8 = @truncate(zcr[bi] >> 2);
        h = (h ^ qr) *% 1099511628211;
        h = (h ^ qz) *% 1099511628211;
    }
    return h;
}

pub fn wav(io: std.Io, path: []const u8, pcm: []const i16, channels: u16) !void {
    const file = try std.Io.Dir.cwd().createFile(io, path, .{});
    defer file.close(io);
    var buf: [4096]u8 = undefined;
    var w = file.writer(io, &buf);
    const bytes: u32 = @intCast(pcm.len * 2);
    try w.interface.writeAll("RIFF");
    try w.interface.writeInt(u32, 36 + bytes, .little);
    try w.interface.writeAll("WAVEfmt ");
    try w.interface.writeInt(u32, 16, .little);
    try w.interface.writeInt(u16, 1, .little);
    try w.interface.writeInt(u16, channels, .little);
    try w.interface.writeInt(u32, cues.rate, .little);
    try w.interface.writeInt(u32, @as(u32, cues.rate) * channels * 2, .little);
    try w.interface.writeInt(u16, channels * 2, .little);
    try w.interface.writeInt(u16, 16, .little);
    try w.interface.writeAll("data");
    try w.interface.writeInt(u32, bytes, .little);
    try w.interface.writeAll(std.mem.sliceAsBytes(pcm));
    try w.interface.flush();
}

pub fn main(init: std.process.Init) !void {
    var arena: std.heap.ArenaAllocator = .init(init.gpa);
    defer arena.deinit();
    const gpa = arena.allocator();
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const clips_dir = it.next() orelse return error.MissingClipsDir;
    const path = it.next() orelse return error.MissingOutput;
    var dir: ?[]const u8 = null;
    var only_prefix: ?[]const u8 = null;
    while (it.next()) |arg| {
        if (std.mem.eql(u8, arg, "--only")) {
            only_prefix = it.next();
        } else if (dir == null) {
            dir = arg;
        }
    }
    if (dir) |d| try std.Io.Dir.cwd().createDirPath(init.io, d);

    var cache: ClipCache = .{ .io = init.io, .gpa = gpa, .dir = clips_dir, .map = .init(gpa) };
    var heads: [cues.count]cues.Header = undefined;
    var encoded_stream: std.ArrayList(u8) = .empty;
    var bad: u32 = 0;
    var dup_recipe: u32 = 0;
    var dup_wave: u32 = 0;

    var seen_recipe: std.AutoHashMap(u64, cues.Cue) = .init(gpa);
    var seen_wave: std.AutoHashMap(u64, cues.Cue) = .init(gpa);

    for (std.enums.values(cues.Cue), &heads) |q, *h| {
        const s = cues.sound(q);
        const is_hero_cue = @intFromEnum(q) >= cues.warden_cue_base;
        if (is_hero_cue) {
            const rh = recipeHash(s);
            if (seen_recipe.get(rh)) |other| {
                std.debug.print("bake: DUPLICATE recipe: {t} == {t}\n", .{ q, other });
                dup_recipe += 1;
            } else try seen_recipe.put(rh, q);
        }
        h.* = .{ .takes = @splat(.{ .first = 0, .len = 0, .scale = 1 }), .n = @intCast(s.takes.len) };
        var take_arena: std.heap.ArenaAllocator = .init(init.gpa);
        defer take_arena.deinit();
        const tgpa = take_arena.allocator();
        for (s.takes, 0..) |layers, i| {
            _ = take_arena.reset(.retain_capacity);
            const x = try take(tgpa, &cache, s, layers);
            if (is_hero_cue and i == 0) {
                const wh = waveHash(x);
                if (seen_wave.get(wh)) |other| {
                    std.debug.print("bake: DUPLICATE waveform fingerprint: {t} == {t}\n", .{ q, other });
                    dup_wave += 1;
                } else try seen_wave.put(wh, q);
            }
            const enc = try adpcm.encode(tgpa, x);
            h.takes[i] = .{
                .first = @intCast(encoded_stream.items.len),
                .len = @intCast(x.len),
                .scale = enc.scale,
            };
            try encoded_stream.appendSlice(gpa, enc.bytes);

            const f = try tgpa.alloc(f32, x.len);
            for (f, x) |*o, v| o.* = @as(f32, @floatFromInt(v)) / 32768;
            const pk = peak(f);
            var on: usize = 0;
            while (on < f.len and @abs(f[on]) < pk * 0.3) on += 1;
            const lev = loudness(f, 0.05);
            const ok = pk > 0.003 and pk < 0.97 and @abs(toDb(lev) - s.level) < 3;
            if (!ok) {
                bad += 1;
                std.debug.print("bake BAD: {t}_{d}  dur {d:5.2}s  onset {d:4.0}ms  peak {d:6.1}  loud {d:6.1} (want {d:5.1})\n", .{ q, i, @as(f32, @floatFromInt(x.len)) / rate, @as(f32, @floatFromInt(on)) / rate * 1000, toDb(pk), toDb(lev), s.level });
            }
            if (dir) |d| {
                const qname = @tagName(q);
                const emit_wav = if (only_prefix) |pre| std.mem.startsWith(u8, qname, pre) else true;
                if (emit_wav) {
                    try wav(init.io, try std.fmt.allocPrint(tgpa, "{s}/{s}_{d}.wav", .{ d, qname, i }), x, 1);
                    if (only_prefix != null or !is_hero_cue or i == 0) {
                        std.debug.print("{s:<18} {d}  {d:5.2}s  onset {d:4.0}ms  peak {d:6.1}  loud {d:6.1}{s}\n", .{ qname, i, @as(f32, @floatFromInt(x.len)) / rate, @as(f32, @floatFromInt(on)) / rate * 1000, toDb(pk), toDb(lev), if (ok) "" else "  BAD" });
                    }
                }
            }
        }
    }
    if (bad > 0 or dup_recipe > 0 or dup_wave > 0) {
        std.debug.print("bake failed: bad_level={d} dup_recipe={d} dup_wave={d}\n", .{ bad, dup_recipe, dup_wave });
        return error.BakeValidationFailed;
    }

    const file = try std.Io.Dir.cwd().createFile(init.io, path, .{});
    defer file.close(io_from(init));
    var buf: [65536]u8 = undefined;
    var w = file.writer(init.io, &buf);
    const fh: cues.FileHeader = .{};
    try w.interface.writeAll(std.mem.asBytes(&fh));
    try w.interface.writeAll(std.mem.sliceAsBytes(heads[0..]));
    try w.interface.writeAll(encoded_stream.items);
    try w.interface.flush();
    if (dir != null) {
        const mb = @as(f64, @floatFromInt(@sizeOf(cues.FileHeader) + @sizeOf(cues.Header) * cues.count + encoded_stream.items.len)) / 1e6;
        std.debug.print("bake ok: {d} cues, {d} CC0 clips used, {d:.2} MB (IMA-ADPCM)\n", .{ cues.count, cache.map.count(), mb });
    }
}

fn io_from(init: std.process.Init) std.Io {
    return init.io;
}

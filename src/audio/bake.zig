//! Build tool: cut, repitch, filter, layer and level the recorded clips as cues.zig says -> sounds.bin.
//! `bake OUT` writes the file; `bake OUT DIR` also writes every take as DIR/<cue>_<n>.wav and prints a table.
const std = @import("std");
const cues = @import("cues.zig");
const Sound = cues.Sound;
const Layer = cues.Layer;
const rate: f32 = cues.rate;
const pi = std.math.pi;

const Clip = struct { name: []const u8, data: []const u8 };
/// Only the clips the table names, embedded so that the build caches on their contents.
const clips = blk: {
    @setEvalBranchQuota(2_000_000);
    var list: []const Clip = &.{};
    for (std.enums.values(cues.Cue)) |q| for (cues.sound(q).takes) |t| for (t) |l| {
        for (list) |x| {
            if (std.mem.eql(u8, x.name, l.clip)) break;
        } else list = list ++ &[_]Clip{.{ .name = l.clip, .data = @embedFile("clips/" ++ l.clip ++ ".wav") }};
    };
    break :blk list;
};

fn db(x: f32) f32 {
    return std.math.pow(f32, 10, x / 20);
}
fn toDb(x: f32) f32 {
    return 20 * std.math.log10(@max(x, 1e-6));
}
fn samples(sec: f32) usize {
    return @intFromFloat(@max(0, sec) * rate);
}

/// Loudest `sec` window, RMS.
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

/// PCM of a mono 16-bit wav, from its onset, at one common loudness.
fn load(gpa: std.mem.Allocator, name: []const u8) ![]f32 {
    const d = for (clips) |c| {
        if (std.mem.eql(u8, c.name, name)) break c.data;
    } else unreachable;
    if (!std.mem.eql(u8, d[0..4], "RIFF") or std.mem.readInt(u16, d[22..24], .little) != 1 or std.mem.readInt(u32, d[24..28], .little) != cues.rate) return error.BadClip;
    var at: usize = 12;
    while (!std.mem.eql(u8, d[at..][0..4], "data")) at += 8 + std.mem.readInt(u32, d[at + 4 ..][0..4], .little);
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
    return y;
}

/// Two-pole Butterworth, low- or high-pass.
fn filter(x: []f32, hz: f32, high: bool) void {
    if (hz <= 0) return;
    const w = 2 * pi * @min(hz, rate * 0.45) / rate;
    const al = @sin(w) / (2 * 0.7071);
    const c = @cos(w);
    const b1 = if (high) -(1 + c) else 1 - c;
    const b0 = @abs(b1) / 2;
    const a = 1 + al;
    var s: [4]f32 = @splat(0); // x1 x2 y1 y2
    for (x) |*v| {
        const y = (b0 * v.* + b1 * s[0] + b0 * s[1] + 2 * c * s[2] - (1 - al) * s[3]) / a;
        s = .{ v.*, s[0], y, s[2] };
        v.* = y;
    }
}

fn layer(gpa: std.mem.Allocator, l: Layer) ![]f32 {
    const src = try load(gpa, l.clip);
    const from = @min(@as(f32, @floatFromInt(samples(l.from * l.rate))), @as(f32, @floatFromInt(src.len - 1)));
    const avail = (@as(f32, @floatFromInt(src.len - 1)) - from) / l.rate;
    const n: usize = @intFromFloat(@min(avail, l.len * rate));
    const out = try gpa.alloc(f32, n);
    for (out, 0..) |*v, i| {
        const p = from + @as(f32, @floatFromInt(i)) * l.rate;
        const j: usize = @intFromFloat(p);
        const f = p - @as(f32, @floatFromInt(j));
        v.* = src[j] + (src[@min(j + 1, src.len - 1)] - src[j]) * f;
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

/// Open-air tail: parallel damped combs into two all-passes.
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

fn take(gpa: std.mem.Allocator, s: *const Sound, layers: []const Layer) ![]i16 {
    var len: usize = 0;
    var parts: [16][]f32 = undefined;
    for (layers, 0..) |l, i| {
        parts[i] = try layer(gpa, l);
        len = @max(len, samples(l.at) + parts[i].len);
    }
    var x = try gpa.alloc(f32, len + if (s.room > 0) samples(0.9) else 0);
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
        // Soft ceiling: transparent to 0.6, never reaches 0.95.
        v.* = if (m < 0.6) y else std.math.sign(y) * (0.6 + 0.35 * std.math.tanh((m - 0.6) / 0.35));
    }
    if (s.loop == 0) {
        var end = x.len;
        while (end > 1 and @abs(x[end - 1]) < 0.0006) end -= 1;
        x = x[0..end];
        const no = @min(x.len, samples(0.01));
        for (x[x.len - no ..], 0..) |*v, i| v.* *= 1 - @as(f32, @floatFromInt(i + 1)) / @as(f32, @floatFromInt(no));
    }
    const out = try gpa.alloc(i16, x.len);
    for (out, x) |*o, v| o.* = @intFromFloat(@round(v * 32767));
    return out;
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
    var it = try init.minimal.args.iterateAllocator(gpa);
    defer it.deinit();
    _ = it.next();
    const path = it.next() orelse return error.MissingOutput;
    const dir = it.next();
    if (dir) |d| try std.Io.Dir.cwd().createDirPath(init.io, d);
    var heads: [cues.count]cues.Header = undefined;
    var pcm: std.ArrayList(i16) = .empty;
    var bad: u32 = 0;
    for (std.enums.values(cues.Cue), &heads) |q, *h| {
        const s = cues.sound(q);
        h.* = .{ .takes = @splat(.{ .first = 0, .len = 0 }), .n = @intCast(s.takes.len) };
        for (s.takes, 0..) |layers, i| {
            const x = try take(gpa, s, layers);
            h.takes[i] = .{ .first = @intCast(pcm.items.len), .len = @intCast(x.len) };
            try pcm.appendSlice(gpa, x);
            const f = try gpa.alloc(f32, x.len);
            for (f, x) |*o, v| o.* = @as(f32, @floatFromInt(v)) / 32768;
            // When the sound is first as loud as a third of its peak: how late it feels after its trigger.
            const pk = peak(f);
            var on: usize = 0;
            while (on < f.len and @abs(f[on]) < pk * 0.3) on += 1;
            const lev = loudness(f, 0.05);
            const ok = pk > 0.003 and pk < 0.97 and @abs(toDb(lev) - s.level) < 3;
            if (!ok) bad += 1;
            if (dir) |d| {
                try wav(init.io, try std.fmt.allocPrint(gpa, "{s}/{t}_{d}.wav", .{ d, q, i }), x, 1);
                std.debug.print("{t:<13} {d}  {d:5.2}s  onset {d:4.0}ms  peak {d:6.1}  loud {d:6.1}{s}\n", .{ q, i, @as(f32, @floatFromInt(x.len)) / rate, @as(f32, @floatFromInt(on)) / rate * 1000, toDb(pk), toDb(lev), if (ok) "" else "  BAD" });
            }
        }
    }
    if (bad > 0) {
        std.debug.print("bake: {d} takes miss their level (run with a directory to list them)\n", .{bad});
        return error.BadLevel;
    }
    const file = try std.Io.Dir.cwd().createFile(init.io, path, .{});
    defer file.close(init.io);
    var buf: [65536]u8 = undefined;
    var w = file.writer(init.io, &buf);
    try w.interface.writeAll(std.mem.sliceAsBytes(heads[0..]));
    try w.interface.writeAll(std.mem.sliceAsBytes(pcm.items));
    try w.interface.flush();
}

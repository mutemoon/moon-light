const std = @import("std");

const index_table = [16]i8{ -1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8 };
const step_table = [89]i32{
    7,     8,     9,     10,    11,    12,    13,    14,    16,    17,
    19,    21,    23,    25,    28,    31,    34,    37,    41,    45,
    50,    55,    60,    66,    73,    80,    88,    97,    107,   118,
    130,   143,   157,   173,   190,   209,   230,   253,   279,   307,
    337,   371,   408,   449,   494,   544,   598,   658,   724,   796,
    876,   963,   1060,  1166,  1282,  1411,  1552,  1707,  1878,  2066,
    2272,  2499,  2749,  3024,  3327,  3660,  4026,  4428,  4871,  5358,
    5894,  6484,  7132,  7845,  8630,  9493,  10442, 11487, 12635, 13899,
    15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
};

pub const Encoded = struct {
    bytes: []u8,
    scale: f32,
};

pub fn byteCount(samples: u64) u64 {
    return if (samples == 0) 0 else 4 + samples / 2;
}

fn decodeNibble(pred: *i32, idx: *i8, nib: u4) i16 {
    const step = step_table[@intCast(idx.*)];
    var diff: i32 = step >> 3;
    if ((nib & 1) != 0) diff += step >> 2;
    if ((nib & 2) != 0) diff += step >> 1;
    if ((nib & 4) != 0) diff += step;
    if ((nib & 8) != 0) pred.* -= diff else pred.* += diff;
    pred.* = std.math.clamp(pred.*, -32768, 32767);
    idx.* = std.math.clamp(idx.* + index_table[nib], 0, 88);
    return @intCast(pred.*);
}

fn normSample(raw_s: i16, inv: f32) i32 {
    return @intFromFloat(std.math.clamp(@round(@as(f32, @floatFromInt(raw_s)) * inv), -32768.0, 32767.0));
}

pub fn encode(gpa: std.mem.Allocator, pcm: []const i16) !Encoded {
    var pk: u32 = 0;
    for (pcm) |s| pk = @max(pk, @abs(@as(i32, s)));
    const target: f32 = 0.94 * 32767.0;
    const inv: f32 = if (pk > 1) target / @as(f32, @floatFromInt(pk)) else 1.0;
    const scale: f32 = if (pk > 1) @as(f32, @floatFromInt(pk)) / target else 1.0;

    const out = try gpa.alloc(u8, @intCast(byteCount(pcm.len)));
    @memset(out, 0);
    if (pcm.len == 0) return .{ .bytes = out, .scale = scale };

    var pred: i32 = normSample(pcm[0], inv);
    var idx: i8 = 0;
    if (pcm.len >= 2) {
        const d0: i32 = @intCast(@abs(normSample(pcm[1], inv) - pred));
        for (step_table, 0..) |st, si| {
            idx = @intCast(si);
            if (st * 2 >= d0) break;
        }
    }
    std.mem.writeInt(i16, out[0..2], @intCast(pred), .little);
    out[2] = @intCast(idx);
    out[3] = 0;

    for (pcm[1..], 0..) |raw_s, ni| {
        const s = normSample(raw_s, inv);
        const step = step_table[@intCast(idx)];
        var diff = s - pred;
        var nib: u4 = 0;
        if (diff < 0) {
            nib = 8;
            diff = -diff;
        }
        if (diff >= step) {
            nib |= 4;
            diff -= step;
        }
        if (diff >= (step >> 1)) {
            nib |= 2;
            diff -= (step >> 1);
        }
        if (diff >= (step >> 2)) {
            nib |= 1;
        }
        _ = decodeNibble(&pred, &idx, nib);
        if ((ni & 1) == 0) {
            out[4 + (ni >> 1)] = nib;
        } else {
            out[4 + (ni >> 1)] |= @as(u8, nib) << 4;
        }
    }
    return .{ .bytes = out, .scale = scale };
}

pub const Decoder = struct {
    pred: i32 = 0,
    idx: i8 = 0,
    pos: u32 = 0,
    prev: i16 = 0,
    cur: i16 = 0,

    pub fn reset(d: *Decoder) void {
        d.* = .{};
    }

    fn advance(d: *Decoder, data: []const u8) void {
        if (d.pos == 0) {
            const p0 = std.mem.readInt(i16, data[0..2], .little);
            d.pred = p0;
            d.idx = @intCast(@min(data[2], 88));
            d.prev = p0;
            d.cur = p0;
            d.pos = 1;
            return;
        }
        const ni = d.pos - 1;
        const byte = data[4 + (ni >> 1)];
        const nib: u4 = if ((ni & 1) == 0) @truncate(byte & 0x0F) else @truncate(byte >> 4);
        d.prev = d.cur;
        d.cur = decodeNibble(&d.pred, &d.idx, nib);
        d.pos += 1;
    }

    pub fn pair(d: *Decoder, data: []const u8, len: u32, j: u32, loop: bool) [2]i16 {
        if (j + 2 < d.pos) d.reset();
        const need = @min(j + 2, len);
        while (d.pos < need) d.advance(data);
        if (j + 1 < len) return .{ d.prev, d.cur };
        if (loop) {
            const first = std.mem.readInt(i16, data[0..2], .little);
            return .{ d.cur, first };
        }
        return .{ d.cur, d.cur };
    }
};

test "adpcm roundtrip keeps high SNR for loud and quiet signals" {
    const gpa = std.testing.allocator;
    for ([_]f32{ 0.8, 0.008 }) |amp| {
        var pcm: [2048]i16 = undefined;
        for (&pcm, 0..) |*s, i| {
            const t = @as(f32, @floatFromInt(i)) / 44100.0;
            const env = @min(1.0, @as(f32, @floatFromInt(i)) / 44.0);
            const v = amp * env * (@sin(2 * std.math.pi * 330.0 * t) * 0.6 + @sin(2 * std.math.pi * 880.0 * t) * 0.4);
            s.* = @intFromFloat(@round(v * 32767.0));
        }
        const enc = try encode(gpa, &pcm);
        defer gpa.free(enc.bytes);
        var dec: Decoder = .{};
        var sig_e: f64 = 0;
        var err_e: f64 = 0;
        for (pcm, 0..) |orig, i| {
            const p = dec.pair(enc.bytes, pcm.len, @intCast(i), false);
            const rec: f64 = @as(f64, @floatFromInt(p[0])) * enc.scale;
            const o: f64 = @floatFromInt(orig);
            sig_e += o * o;
            err_e += (o - rec) * (o - rec);
        }
        const snr = 10.0 * std.math.log10(sig_e / @max(err_e, 1e-9));
        if (snr <= 34.0) std.debug.print("amp={d} snr={d:.2} dB\n", .{ amp, snr });
        try std.testing.expect(snr > 34.0);
        dec.reset();
        const a = dec.pair(enc.bytes, pcm.len, 0, true);
        const b = dec.pair(enc.bytes, pcm.len, 0, true);
        try std.testing.expectEqual(a, b);
        _ = dec.pair(enc.bytes, pcm.len, pcm.len - 1, true);
        const c = dec.pair(enc.bytes, pcm.len, 0, true);
        try std.testing.expectEqual(a, c);
    }
}

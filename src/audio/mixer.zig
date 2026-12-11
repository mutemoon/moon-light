const std = @import("std");
const cues = @import("cues.zig");
const adpcm = @import("adpcm.zig");
const Cue = cues.Cue;

pub const Cmd = struct {
    op: enum { play, loop, master, bus, clear },
    cue: Cue = .ui_click,
    bus: cues.Bus = .world,
    take: u8 = 0,
    gain: f32 = 1,
    pan: f32 = 0,
    pitch: f32 = 1,
    dull: f32 = 0,
};

const ring_size = 256;
const max_voices = 48;

const Voice = struct {
    on: bool = false,
    loop: bool = false,
    stop: bool = false,
    cue: Cue = .ui_click,
    pos: f64 = 0,
    pitch: f32 = 1,
    gain: f32 = 0,
    target: f32 = 0,
    l: f32 = 1,
    r: f32 = 1,
    coef: f32 = 1,
    lp: f32 = 0,
    scale: f32 = 1,
    len: u32 = 0,
    data: []const u8 = &.{},
    dec: adpcm.Decoder = .{},
};

pub const Mixer = struct {
    heads: []align(4) const cues.Header = &.{},
    data: []const u8 = &.{},
    ring: [ring_size]Cmd = undefined,
    head: std.atomic.Value(u32) = .init(0),
    tail: std.atomic.Value(u32) = .init(0),
    voices: [max_voices]Voice = @splat(.{}),
    master: f32 = 1,
    bus_gain: [5]f32 = @splat(1),
    volume: f32 = 1,
    squash: f32 = 1,

    pub fn init(blob: []align(4) const u8) !Mixer {
        const fh_bytes = @sizeOf(cues.FileHeader);
        const hb = @sizeOf(cues.Header) * cues.count;
        if (blob.len < fh_bytes + hb) return error.BadSounds;
        const fh: *const cues.FileHeader = @ptrCast(blob[0..fh_bytes]);
        if (!std.mem.eql(u8, &fh.magic, &cues.magic) or fh.cue_count != cues.count) return error.BadSounds;
        const m: Mixer = .{
            .heads = std.mem.bytesAsSlice(cues.Header, @as([]align(4) const u8, @alignCast(blob[fh_bytes .. fh_bytes + hb]))),
            .data = blob[fh_bytes + hb ..],
        };
        for (m.heads) |h| {
            if (h.n == 0 or h.n > cues.max_takes) return error.BadSounds;
            for (h.takes[0..h.n]) |t| {
                const need_bytes: u64 = adpcm.byteCount(t.len);
                if (t.len < 2 or @as(u64, t.first) + need_bytes > m.data.len or !(t.scale >= 0 and t.scale <= 2.0)) return error.BadSounds;
            }
        }
        return m;
    }

    pub fn post(m: *Mixer, c: Cmd) void {
        const h = m.head.load(.monotonic);
        if (h -% m.tail.load(.acquire) >= ring_size) return;
        m.ring[h % ring_size] = c;
        m.head.store(h +% 1, .release);
    }

    fn obey(m: *Mixer, c: Cmd) void {
        switch (c.op) {
            .master => m.master = c.gain,
            .bus => m.bus_gain[@intFromEnum(c.bus)] = c.gain,
            .clear => for (&m.voices) |*v| {
                v.stop = true;
                v.target = 0;
            },
            .loop => {
                for (&m.voices) |*v| if (v.on and v.loop and !v.stop and v.cue == c.cue) {
                    v.target = c.gain;
                    v.stop = c.gain <= 0;
                    return;
                };
                if (c.gain > 0) m.start(c, true);
            },
            .play => m.start(c, false),
        }
    }
    fn start(m: *Mixer, c: Cmd, loop: bool) void {
        const v = for (&m.voices) |*v| {
            if (!v.on) break v;
        } else blk: {
            var best: ?*Voice = null;
            for (&m.voices) |*v| if (!v.loop and (best == null or v.gain < best.?.gain)) {
                best = v;
            };
            const b = best orelse return;
            if (b.gain > c.gain) return;
            break :blk b;
        };
        const h = &m.heads[@intFromEnum(c.cue)];
        const t = h.takes[@min(c.take, h.n - 1)];
        const a = (c.pan + 1) * std.math.pi / 4.0;
        const nbytes: usize = @intCast(adpcm.byteCount(t.len));
        v.* = .{
            .on = true,
            .loop = loop,
            .cue = c.cue,
            .pitch = c.pitch,
            .gain = if (loop) 0 else c.gain,
            .target = c.gain,
            .l = @cos(a) * std.math.sqrt2,
            .r = @sin(a) * std.math.sqrt2,
            .coef = 1 - 0.85 * std.math.clamp(c.dull, 0, 1),
            .scale = t.scale,
            .len = t.len,
            .data = m.data[t.first..][0..nbytes],
            .dec = .{},
        };
    }

    pub fn render(m: *Mixer, out: []i16) void {
        var t = m.tail.load(.monotonic);
        const h = m.head.load(.acquire);
        while (t != h) : (t +%= 1) m.obey(m.ring[t % ring_size]);
        m.tail.store(t, .release);

        var i: usize = 0;
        while (i + 1 < out.len) : (i += 2) {
            var l: f32 = 0;
            var r: f32 = 0;
            for (&m.voices) |*v| {
                if (!v.on) continue;
                const j: u32 = @intFromFloat(v.pos);
                const f: f32 = @floatCast(v.pos - @as(f64, @floatFromInt(j)));
                const pair = v.dec.pair(v.data, v.len, j, v.loop);
                const a: f32 = @as(f32, @floatFromInt(pair[0])) * v.scale;
                const b: f32 = @as(f32, @floatFromInt(pair[1])) * v.scale;
                v.lp += (a + (b - a) * f - v.lp) * v.coef;
                v.gain += (v.target - v.gain) * 0.0004;
                const bg = m.bus_gain[@intFromEnum(cues.sound(v.cue).bus)];
                l += v.lp * v.gain * bg * v.l;
                r += v.lp * v.gain * bg * v.r;
                v.pos += v.pitch;
                if (v.pos >= @as(f64, @floatFromInt(v.len))) {
                    if (v.loop) v.pos -= @floatFromInt(v.len) else v.on = false;
                }
                if (v.stop and v.gain < 0.001) v.on = false;
            }
            m.volume += (m.master - m.volume) * 0.001;
            l *= m.volume / 32768;
            r *= m.volume / 32768;
            const p = @max(@abs(l), @abs(r)) * m.squash;
            if (p > 0.9) m.squash *= 0.9 / p else m.squash += (1 - m.squash) * 0.0001;
            out[i] = @intFromFloat(std.math.clamp(l * m.squash, -1, 1) * 32767);
            out[i + 1] = @intFromFloat(std.math.clamp(r * m.squash, -1, 1) * 32767);
        }
    }
};

fn blobFor(gpa: std.mem.Allocator, samples: usize) ![]align(4) u8 {
    const pcm = try gpa.alloc(i16, samples);
    defer gpa.free(pcm);
    for (pcm) |*s| s.* = 8000;
    const enc = try adpcm.encode(gpa, pcm);
    defer gpa.free(enc.bytes);

    const fh_bytes = @sizeOf(cues.FileHeader);
    const hb = @sizeOf(cues.Header) * cues.count;
    const buf = try gpa.alignedAlloc(u8, .@"4", fh_bytes + hb + enc.bytes.len);
    const fh: *cues.FileHeader = @ptrCast(buf[0..fh_bytes]);
    fh.* = .{};
    const heads = std.mem.bytesAsSlice(cues.Header, @as([]align(4) u8, @alignCast(buf[fh_bytes .. fh_bytes + hb])));
    for (heads) |*h| h.* = .{ .takes = @splat(.{ .first = 0, .len = @intCast(samples), .scale = enc.scale }), .n = 1 };
    @memcpy(buf[fh_bytes + hb ..], enc.bytes);
    return buf;
}

test "a one-shot plays once, a loop until stopped" {
    const gpa = std.testing.allocator;
    const blob = try blobFor(gpa, 100);
    defer gpa.free(blob);
    var m = try Mixer.init(blob);
    var out: [4000]i16 = undefined;
    m.post(.{ .op = .play, .cue = .hit });
    m.render(&out);
    try std.testing.expect(out[40] > 6000 and out[300] == 0);
    m.post(.{ .op = .loop, .cue = .recall });
    for (0..10) |_| m.render(&out);
    try std.testing.expect(out[3000] > 6000);
    m.post(.{ .op = .loop, .cue = .recall, .gain = 0 });
    for (0..20) |_| m.render(&out);
    try std.testing.expect(out[3000] == 0);
}
test "crowds never clip and never overflow the ring" {
    const gpa = std.testing.allocator;
    const blob = try blobFor(gpa, 100);
    defer gpa.free(blob);
    var m = try Mixer.init(blob);
    var out: [400]i16 = undefined;
    for (0..600) |_| m.post(.{ .op = .play, .cue = .hit, .pan = 1 });
    m.render(&out);
    for (out) |x| try std.testing.expect(@abs(@as(i32, x)) <= 32767);
    try std.testing.expect(out[41] > 22000);
}
test "a damaged file is refused" {
    const gpa = std.testing.allocator;
    const b = try blobFor(gpa, 100);
    defer gpa.free(b);
    try std.testing.expectError(error.BadSounds, Mixer.init(b[0..100]));
    try std.testing.expectError(error.BadSounds, Mixer.init(b[0 .. b.len - 20]));
    b[0] = 'X';
    try std.testing.expectError(error.BadSounds, Mixer.init(b));
}

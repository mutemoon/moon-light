//! Voices and the mix. The game thread posts commands through a lock-free ring; the device thread calls `render`.
const std = @import("std");
const cues = @import("cues.zig");
const Cue = cues.Cue;

pub const Cmd = struct {
    op: enum { play, loop, master, bus, clear },
    cue: Cue = .ui_click,
    bus: cues.Bus = .world,
    take: u8 = 0,
    gain: f32 = 1, // linear; for `loop` the target, 0 stops; for `master`/`bus` the volume
    pan: f32 = 0, // -1 left .. 1 right
    pitch: f32 = 1,
    dull: f32 = 0, // 0 clear .. 1 distant
};

const ring_size = 256; // power of two
const max_voices = 48;

const Voice = struct {
    on: bool = false,
    loop: bool = false,
    stop: bool = false, // fading out
    cue: Cue = .ui_click,
    pos: f64 = 0,
    pitch: f32 = 1,
    gain: f32 = 0,
    target: f32 = 0,
    l: f32 = 1,
    r: f32 = 1,
    coef: f32 = 1,
    lp: f32 = 0,
    pcm: []const i16 = &.{},
};

pub const Mixer = struct {
    heads: []align(4) const cues.Header = &.{},
    pcm: []align(2) const i16 = &.{},
    ring: [ring_size]Cmd = undefined,
    head: std.atomic.Value(u32) = .init(0), // written by the game
    tail: std.atomic.Value(u32) = .init(0), // written by the device
    voices: [max_voices]Voice = @splat(.{}),
    master: f32 = 1,
    bus_gain: [5]f32 = @splat(1),
    volume: f32 = 1,
    squash: f32 = 1,

    pub fn init(blob: []align(4) const u8) !Mixer {
        const hb = @sizeOf(cues.Header) * cues.count;
        if (blob.len < hb or (blob.len - hb) % 2 != 0) return error.BadSounds;
        const m: Mixer = .{ .heads = std.mem.bytesAsSlice(cues.Header, blob[0..hb]), .pcm = std.mem.bytesAsSlice(i16, @as([]align(2) const u8, @alignCast(blob[hb..]))) };
        // A file from another build must not send the device thread out of bounds.
        for (m.heads) |h| {
            if (h.n == 0 or h.n > cues.max_takes) return error.BadSounds;
            for (h.takes[0..h.n]) |t| if (t.len < 2 or @as(u64, t.first) + t.len > m.pcm.len) return error.BadSounds;
        }
        return m;
    }

    /// Game thread. A full ring drops the sound.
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
            // Steal the quietest one-shot.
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
            .pcm = m.pcm[t.first..][0..t.len],
        };
    }

    /// Device thread: interleaved stereo.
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
                const j: usize = @intFromFloat(v.pos);
                const f: f32 = @floatCast(v.pos - @as(f64, @floatFromInt(j)));
                const k = if (j + 1 < v.pcm.len) j + 1 else if (v.loop) 0 else j;
                const a: f32 = @floatFromInt(v.pcm[j]);
                const b: f32 = @floatFromInt(v.pcm[k]);
                v.lp += (a + (b - a) * f - v.lp) * v.coef;
                v.gain += (v.target - v.gain) * 0.0004;
                const bg = m.bus_gain[@intFromEnum(cues.sound(v.cue).bus)];
                l += v.lp * v.gain * bg * v.l;
                r += v.lp * v.gain * bg * v.r;
                v.pos += v.pitch;
                if (v.pos >= @as(f64, @floatFromInt(v.pcm.len))) {
                    if (v.loop) v.pos -= @floatFromInt(v.pcm.len) else v.on = false;
                }
                if (v.stop and v.gain < 0.001) v.on = false;
            }
            m.volume += (m.master - m.volume) * 0.001;
            l *= m.volume / 32768;
            r *= m.volume / 32768;
            // Limiter: ducks at once, recovers over about 0.2 s.
            const p = @max(@abs(l), @abs(r)) * m.squash;
            if (p > 0.9) m.squash *= 0.9 / p else m.squash += (1 - m.squash) * 0.0001;
            out[i] = @intFromFloat(std.math.clamp(l * m.squash, -1, 1) * 32767);
            out[i + 1] = @intFromFloat(std.math.clamp(r * m.squash, -1, 1) * 32767);
        }
    }
};

fn blobFor(buf: []align(4) u8, samples: usize) []align(4) u8 {
    const hb = @sizeOf(cues.Header) * cues.count;
    const heads = std.mem.bytesAsSlice(cues.Header, buf[0..hb]);
    for (heads) |*h| h.* = .{ .takes = @splat(.{ .first = 0, .len = @intCast(samples) }), .n = 1 };
    const pcm = std.mem.bytesAsSlice(i16, buf[hb..][0 .. samples * 2]);
    for (pcm) |*s| s.* = 8000;
    return buf[0 .. hb + samples * 2];
}

test "a one-shot plays once, a loop until stopped" {
    var buf: [16384]u8 align(4) = undefined;
    var m = try Mixer.init(blobFor(&buf, 100));
    var out: [4000]i16 = undefined;
    m.post(.{ .op = .play, .cue = .hit });
    m.render(&out);
    try std.testing.expect(out[20] > 7000 and out[300] == 0);
    m.post(.{ .op = .loop, .cue = .recall });
    for (0..10) |_| m.render(&out);
    try std.testing.expect(out[3000] > 7000);
    m.post(.{ .op = .loop, .cue = .recall, .gain = 0 });
    for (0..20) |_| m.render(&out);
    try std.testing.expect(out[3000] == 0);
}
test "crowds never clip and never overflow the ring" {
    var buf: [16384]u8 align(4) = undefined;
    var m = try Mixer.init(blobFor(&buf, 100));
    var out: [400]i16 = undefined;
    for (0..600) |_| m.post(.{ .op = .play, .cue = .hit, .pan = 1 });
    m.render(&out);
    for (out) |x| try std.testing.expect(@abs(@as(i32, x)) <= 32767);
    try std.testing.expect(out[21] > 25000);
}
test "a damaged file is refused" {
    var buf: [16384]u8 align(4) = undefined;
    const b = blobFor(&buf, 100);
    try std.testing.expectError(error.BadSounds, Mixer.init(b[0..100]));
    try std.testing.expectError(error.BadSounds, Mixer.init(b[0 .. b.len - 40]));
}

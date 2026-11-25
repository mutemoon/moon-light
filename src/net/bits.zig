//! Bit-packed reader and writer over caller-owned buffers. No allocation; every read is bounds checked.
const std = @import("std");

pub const Error = error{ NoSpace, Truncated, BadValue };

pub const Writer = struct {
    buf: []u8,
    pos: usize = 0,
    acc: u64 = 0,
    n: u32 = 0, // bits held in acc, always < 8 between calls

    pub fn int(w: *Writer, comptime T: type, v: T) Error!void {
        const bits = @typeInfo(T).int.bits;
        comptime std.debug.assert(@typeInfo(T).int.signedness == .unsigned and bits <= 64);
        if (bits > 32) {
            try w.int(u32, @truncate(v));
            return w.int(@Int(.unsigned, bits - 32), @truncate(v >> 32));
        }
        w.acc |= @as(u64, v) << @intCast(w.n);
        w.n += bits;
        while (w.n >= 8) {
            if (w.pos == w.buf.len) return error.NoSpace;
            w.buf[w.pos] = @truncate(w.acc);
            w.pos += 1;
            w.acc >>= 8;
            w.n -= 8;
        }
    }

    /// Flush the partial byte; returns everything written.
    pub fn finish(w: *Writer) Error![]const u8 {
        if (w.n > 0) {
            if (w.pos == w.buf.len) return error.NoSpace;
            w.buf[w.pos] = @truncate(w.acc);
            w.pos += 1;
            w.acc = 0;
            w.n = 0;
        }
        return w.buf[0..w.pos];
    }
};

pub const Reader = struct {
    buf: []const u8,
    pos: usize = 0,
    acc: u64 = 0,
    n: u32 = 0,

    pub fn int(r: *Reader, comptime T: type) Error!T {
        const bits = @typeInfo(T).int.bits;
        if (bits > 32) {
            const lo = try r.int(u32);
            const hi = try r.int(@Int(.unsigned, bits - 32));
            return (@as(T, hi) << 32) | lo;
        }
        while (r.n < bits) {
            if (r.pos == r.buf.len) return error.Truncated;
            r.acc |= @as(u64, r.buf[r.pos]) << @intCast(r.n);
            r.pos += 1;
            r.n += 8;
        }
        const v: T = @truncate(r.acc);
        r.acc >>= @intCast(bits);
        r.n -= bits;
        return v;
    }

    /// The message must be used up: only zero padding may remain.
    pub fn finish(r: *Reader) Error!void {
        if (r.pos != r.buf.len or r.acc != 0) return error.BadValue;
    }
};

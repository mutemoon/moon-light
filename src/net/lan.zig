//! Finding games on the local network. A probe goes out by broadcast; a host that wants to be found answers with its
//! room code. Nothing here is secret: whoever is on the network may join.
const std = @import("std");
const wire = @import("wire.zig");

pub const port = 27600;
pub const probe_len = 64; // an answer is never longer than the question
const ask = "MOONLAN?";
const say = "MOONLAN!";
pub const max_code = 24;

pub fn probe(buf: *[probe_len]u8) []const u8 {
    @memset(buf, 0);
    buf[0..8].* = ask.*;
    return buf;
}
pub fn isProbe(b: []const u8) bool {
    return b.len == probe_len and std.mem.startsWith(u8, b, ask);
}

/// say, protocol (u64), humans (u8), code length (u8), code
pub fn answer(buf: *[probe_len]u8, code: []const u8, humans: u8) []const u8 {
    std.debug.assert(code.len <= max_code);
    buf[0..8].* = say.*;
    std.mem.writeInt(u64, buf[8..16], wire.proto, .little);
    buf[16] = humans;
    buf[17] = @intCast(code.len);
    @memcpy(buf[18..][0..code.len], code);
    return buf[0 .. 18 + code.len];
}
pub const Found = struct { same_version: bool, humans: u8, code: []const u8 };
pub fn parse(b: []const u8) ?Found {
    if (b.len < 18 or !std.mem.startsWith(u8, b, say)) return null;
    const n = b[17];
    if (n < 4 or n > max_code or b.len != 18 + @as(usize, n)) return null;
    for (b[18..]) |c| if (!std.ascii.isAlphanumeric(c)) return null;
    return .{ .same_version = std.mem.readInt(u64, b[8..16], .little) == wire.proto, .humans = b[16], .code = b[18..] };
}

test "lan packets: round trip, and nothing else parses" {
    var a: [probe_len]u8 = undefined;
    var b: [probe_len]u8 = undefined;
    try std.testing.expect(isProbe(probe(&a)));
    const f = parse(answer(&b, "ABCD23", 3)).?;
    try std.testing.expect(f.same_version and f.humans == 3 and std.mem.eql(u8, f.code, "ABCD23"));
    try std.testing.expect(parse(&a) == null and !isProbe(b[0..24]));
    var prng: std.Random.DefaultPrng = .init(1);
    for (0..5000) |_| {
        var x: [probe_len]u8 = undefined;
        prng.random().bytes(&x);
        x[0..8].* = say.*;
        _ = parse(x[0..prng.random().uintAtMost(usize, probe_len)]);
    }
}

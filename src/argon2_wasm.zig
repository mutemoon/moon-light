//! Argon2id for the control plane (WebCrypto has none): `zig build proto` writes web/server/src/auth/argon2.wasm.
const std = @import("std");
const argon2 = std.crypto.pwhash.argon2;

/// OWASP's small profile: 19 MiB, two passes, one lane.
const params: argon2.Params = .{ .t = 2, .m = 19 * 1024, .p = 1 };
var work: [20 * 1024 * 1024]u8 align(64) = undefined;
var in: [1024]u8 = undefined;
var salt: [16]u8 = undefined;
var out: [32]u8 = undefined;

export fn inPtr() [*]u8 {
    return &in;
}
export fn saltPtr() [*]u8 {
    return &salt;
}
export fn outPtr() [*]u8 {
    return &out;
}
/// 1 when `out` holds the hash of `in[0..len]` with `salt`.
export fn hash(len: u32) u32 {
    if (len > in.len) return 0;
    var fba: std.heap.FixedBufferAllocator = .init(&work);
    argon2.kdf(fba.allocator(), &out, in[0..len], &salt, params, .argon2id, std.Io.failing) catch return 0;
    @memset(in[0..len], 0);
    return 1;
}

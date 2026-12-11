const std = @import("std");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const rep = @import("rep.zig");
const game = @import("../sim/game.zig");
const replay = @import("replay.zig");
const Aes = std.crypto.aead.aes_gcm.Aes256Gcm;
const Sha = std.crypto.hash.sha2.Sha256;

pub const mtu = 1200;
pub const Key = [32]u8;
pub const Rand = [16]u8;
pub const proto: u64 = codec.fingerprint(struct { cmd: game.Command, g: rep.Globals, own: rep.Own, b: rep.Body, roster: game.Roster, up: Up, down: DownHead }) ^ replay.fingerprint;

pub const Kind = enum(u8) { connect = 1, accept = 2, up = 3, down = 4 };
pub const max_commands = 16;
pub const Up = struct { match: u8, ack: u32, stamp: u16, first: u16, count: u5 };
pub const DownHead = struct { tick: u32, base: u32, cmd_ack: u16, stamp: u16, seat: rep.Seat };

pub const Id = [16]u8;
pub const no_id: Id = @splat(0);
pub const Grant = struct { match: Id, ident: Id, seat: rep.Seat, humans: u4, expires_ms: u64, key: Key, empty: u10 };
pub const Accept = struct { conn: u32, seat: rep.Seat, srand: Rand };

pub fn roomKey(code: []const u8) Key {
    var k: Key = undefined;
    var h: Sha = .init(.{});
    h.update("moon-room-1");
    h.update(code);
    h.final(&k);
    return k;
}

pub fn derive(grant: Key, crand: Rand, srand: Rand, label: []const u8) Key {
    var k: Key = undefined;
    var h: Sha = .init(.{});
    h.update(&grant);
    h.update(&crand);
    h.update(&srand);
    h.update(label);
    h.final(&k);
    return k;
}

const tag = Aes.tag_length;
const nonce = Aes.nonce_length;

fn seqNonce(seq: u32) [nonce]u8 {
    var n: [nonce]u8 = @splat(0);
    std.mem.writeInt(u32, n[0..4], seq, .little);
    return n;
}

fn seal(out: []u8, head: usize, body: []const u8, n: [nonce]u8, key: Key) []const u8 {
    Aes.encrypt(out[head..][0..body.len], out[head + body.len ..][0..tag], body, out[0..head], n, key);
    return out[0 .. head + body.len + tag];
}
fn open(out: []u8, pkt: []const u8, head: usize, n: [nonce]u8, key: Key) error{Forged}![]const u8 {
    if (pkt.len < head + tag or pkt.len - head - tag > out.len) return error.Forged;
    const len = pkt.len - head - tag;
    Aes.decrypt(out[0..len], pkt[head..][0..len], pkt[head + len ..][0..tag].*, pkt[0..head], n, key) catch return error.Forged;
    return out[0..len];
}

pub const grant_bytes = 80;
pub const blob_len = nonce + grant_bytes + tag;
const grant_label = "moon-grant-1";
pub const Ticket = struct {
    blob: [blob_len]u8,
    key: Key,

    pub const text_len = std.base64.url_safe_no_pad.Encoder.calcSize(blob_len + 32);
    pub fn parse(t: []const u8) error{BadTicket}!Ticket {
        if (t.len != text_len) return error.BadTicket;
        var raw: [blob_len + 32]u8 = undefined;
        std.base64.url_safe_no_pad.Decoder.decode(&raw, t) catch return error.BadTicket;
        return .{ .blob = raw[0..blob_len].*, .key = raw[blob_len..].* };
    }
    pub fn text(t: Ticket, out: *[text_len]u8) []const u8 {
        var raw: [blob_len + 32]u8 = undefined;
        raw[0..blob_len].* = t.blob;
        raw[blob_len..].* = t.key;
        return std.base64.url_safe_no_pad.Encoder.encode(out, &raw);
    }
};

pub fn sealGrant(server: Key, g: Grant, rnd: [nonce]u8) Ticket {
    var t: Ticket = .{ .blob = undefined, .key = g.key };
    var body: [grant_bytes]u8 = @splat(0);
    _ = codec.pack(&body, g) catch unreachable;
    t.blob[0..nonce].* = rnd;
    Aes.encrypt(t.blob[nonce..][0..grant_bytes], t.blob[nonce + grant_bytes ..][0..tag], &body, grant_label, rnd, server);
    return t;
}
fn openGrant(server: Key, blob: *const [blob_len]u8) error{Forged}!Grant {
    var body: [grant_bytes]u8 = undefined;
    Aes.decrypt(&body, blob[nonce..][0..grant_bytes], blob[nonce + grant_bytes ..][0..tag].*, grant_label, blob[0..nonce].*, server) catch return error.Forged;
    var r: bits.Reader = .{ .buf = &body };
    return codec.decode(&r, Grant) catch error.Forged;
}

pub fn sealConnect(out: *[mtu]u8, t: *const Ticket, crand: Rand) []const u8 {
    return sealConnectAs(out, t, crand, proto);
}
pub fn sealConnectAs(out: *[mtu]u8, t: *const Ticket, crand: Rand, version: u64) []const u8 {
    @memset(out, 0);
    out[0] = @intFromEnum(Kind.connect);
    std.mem.writeInt(u64, out[1..9], version, .little);
    out[9..][0..16].* = crand;
    out[25..][0..blob_len].* = t.blob;
    return out;
}
pub const Connect = struct { grant: Grant, crand: Rand, same_version: bool };
pub fn openConnect(pkt: []const u8, server: Key) error{Forged}!Connect {
    if (pkt.len != mtu) return error.Forged;
    return .{ .grant = try openGrant(server, pkt[25..][0..blob_len]), .crand = pkt[9..][0..16].*, .same_version = std.mem.readInt(u64, pkt[1..9], .little) == proto };
}

pub fn sealAccept(out: *[mtu]u8, key: Key, crand: Rand, a: ?Accept, rnd: [nonce]u8) []const u8 {
    out[0] = @intFromEnum(Kind.accept);
    out[1..][0..nonce].* = rnd;
    var buf: [64]u8 = undefined;
    const body = codec.pack(&buf, a) catch unreachable;
    return seal(out, 1 + nonce, body, rnd, derive(key, crand, @splat(0), "accept"));
}
pub fn openAccept(pkt: []const u8, key: Key, crand: Rand) error{ Forged, Version }!Accept {
    if (pkt.len < 1 + nonce) return error.Forged;
    var buf: [64]u8 = undefined;
    const body = try open(&buf, pkt, 1 + nonce, pkt[1..][0..nonce].*, derive(key, crand, @splat(0), "accept"));
    return (codec.unpack(?Accept, body) catch return error.Forged) orelse error.Version;
}

pub const up_head = 1 + 4 + 4;
pub const down_head = 1 + 4;
pub const max_body = mtu - up_head - tag;

pub fn sealUp(out: *[mtu]u8, conn: u32, seq: u32, body: []const u8, key: Key) []const u8 {
    out[0] = @intFromEnum(Kind.up);
    std.mem.writeInt(u32, out[1..5], conn, .little);
    std.mem.writeInt(u32, out[5..9], seq, .little);
    return seal(out, up_head, body, seqNonce(seq), key);
}
pub fn upConn(pkt: []const u8) ?u32 {
    return if (pkt.len >= up_head + tag) std.mem.readInt(u32, pkt[1..5], .little) else null;
}
pub fn openUp(out: []u8, pkt: []const u8, key: Key) error{Forged}!struct { seq: u32, body: []const u8 } {
    const seq = std.mem.readInt(u32, pkt[5..9], .little);
    return .{ .seq = seq, .body = try open(out, pkt, up_head, seqNonce(seq), key) };
}
pub fn sealDown(out: *[mtu]u8, seq: u32, body: []const u8, key: Key) []const u8 {
    out[0] = @intFromEnum(Kind.down);
    std.mem.writeInt(u32, out[1..5], seq, .little);
    return seal(out, down_head, body, seqNonce(seq), key);
}
pub fn openDown(out: []u8, pkt: []const u8, key: Key) error{Forged}!struct { seq: u32, body: []const u8 } {
    if (pkt.len < down_head + tag) return error.Forged;
    const seq = std.mem.readInt(u32, pkt[1..5], .little);
    return .{ .seq = seq, .body = try open(out, pkt, down_head, seqNonce(seq), key) };
}

pub const Window = struct {
    top: u32 = 0,
    mask: u64 = 0,
    pub fn fresh(w: *Window, seq: u32) bool {
        if (seq > w.top) {
            const d = seq - w.top;
            w.mask = if (d >= 64) 0 else w.mask << @intCast(d);
            w.mask |= 1;
            w.top = seq;
            return true;
        }
        const d = w.top - seq;
        if (seq == 0 or d >= 64) return false;
        const bit = @as(u64, 1) << @intCast(d);
        if (w.mask & bit != 0) return false;
        w.mask |= bit;
        return true;
    }
};

pub const frag_body = max_body - 5;
pub const max_frags = 8;
pub fn fragHead(out: []u8, tick: u32, index: usize, count: usize) void {
    std.mem.writeInt(u32, out[0..4], tick, .little);
    out[4] = @intCast(index | count << 4);
}

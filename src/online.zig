//! The client's side of the control plane: requests on one thread, live messages on another, and a plain copy of the
//! lobby for the UI to draw. Shapes come from net/api.zig.
const std = @import("std");
const api = @import("net/api.zig");
const types = @import("sim/types.zig");

pub const seats = 2 * types.team_size;
pub const max_friends = 300;

/// Bounded text that can live in copied state.
pub fn Text(comptime n: usize) type {
    return struct {
        buf: [n]u8 = undefined,
        len: u16 = 0,
        const Self = @This();
        pub fn of(s: []const u8) Self {
            var t: Self = .{};
            t.set(s);
            return t;
        }
        pub fn set(t: *Self, s: []const u8) void {
            var k = @min(s.len, n);
            // Never cut a character in half.
            while (k > 0 and k < s.len and s[k] & 0xC0 == 0x80) k -= 1;
            @memcpy(t.buf[0..k], s[0..k]);
            t.len = @intCast(k);
        }
        pub fn str(t: *const Self) []const u8 {
            return t.buf[0..t.len];
        }
        pub fn is(t: *const Self, s: []const u8) bool {
            return std.mem.eql(u8, t.str(), s);
        }
    };
}
pub const Id = Text(36);
pub const Name = Text(64);

pub const Friend = struct { id: Id, name: Name, presence: api.Presence, state: api.FriendState };
pub const Seat = struct { kind: api.SeatKind = .open, id: Id = .{}, name: Name = .{}, ready: bool = false, hero: api.HeroKind = .warden };
pub const Room = struct { code: Text(6), name: Text(96), host: Id, locked: bool, hidden: bool, seat: [seats]Seat };
pub const RoomLine = struct { code: Text(6), name: Text(96), host: Name, locked: bool, players: u8, bots: u8, seats: u8 };
pub const Player = struct { id: Id, name: Name, team: u8, kills: u16, deaths: u16, assists: u16, cs: u16, delta: i16 };
pub const Result = struct { match: Id, ranked: bool, finished: bool, winner: ?u8, players: [seats]Player, n: usize };

pub const Lobby = struct {
    ready: bool = false, // hello has arrived
    id: Id = .{},
    name: Name = .{},
    verified: bool = false,
    rank: api.Rank = .{ .tier = .clay, .division = 4, .points = 0, .wins = 0, .losses = 0, .placements_left = 5 },
    friends: [max_friends]Friend = undefined,
    friends_n: usize = 0,
    room: ?Room = null,
    queue_since: ?u53 = null,
    match: Id = .{},
    invite: Text(512) = .{},
    result: ?Result = null,

    fn friend(l: *Lobby, f: api.Friend) void {
        const x: Friend = .{ .id = .of(f.profile.id.v), .name = .of(f.profile.name.v), .presence = f.profile.presence, .state = f.state };
        for (l.friends[0..l.friends_n]) |*have| if (have.id.is(f.profile.id.v)) {
            have.* = x;
            return;
        };
        if (l.friends_n == max_friends) return;
        l.friends[l.friends_n] = x;
        l.friends_n += 1;
    }
    fn enterRoom(l: *Lobby, r: api.Room) void {
        var room: Room = .{ .code = .of(r.code.v), .name = .of(r.name.v), .host = .of(r.host.v), .locked = r.locked, .hidden = r.hidden, .seat = @splat(.{}) };
        for (r.seats.v) |s| {
            if (s.slot >= types.team_size) continue;
            const x = &room.seat[@as(usize, s.team) * types.team_size + s.slot];
            x.* = .{ .kind = s.kind, .ready = s.ready, .hero = s.hero };
            if (s.profile) |p| {
                x.id.set(p.id.v);
                x.name.set(p.name.v);
            }
        }
        l.room = room;
    }
    fn enterMatch(l: *Lobby, m: api.MatchReady) void {
        l.match.set(m.match.v);
        l.invite.set(m.invite.v);
        l.room = null;
        l.queue_since = null;
        l.result = null;
    }

    pub fn apply(l: *Lobby, push: api.Push) void {
        if (push != .hello and !l.ready) return;
        switch (push) {
            .hello => |h| {
                const result = l.result;
                l.* = .{ .ready = true, .id = .of(h.account.id.v), .name = .of(h.account.name.v), .verified = h.account.email_verified, .rank = h.rank, .result = result };
                for (h.friends.v) |f| l.friend(f);
                if (h.room) |r| l.enterRoom(r);
                if (h.queue) |q| l.queue_since = q.since;
                if (h.match) |m| l.enterMatch(m);
            },
            .profile => |p| for (l.friends[0..l.friends_n]) |*f| if (f.id.is(p.id.v)) {
                f.presence = p.presence;
                f.name.set(p.name.v);
            },
            .friend => |f| l.friend(f),
            .friend_removed => |id| for (l.friends[0..l.friends_n], 0..) |f, i| if (f.id.is(id.v)) {
                l.friends_n -= 1;
                l.friends[i] = l.friends[l.friends_n];
                break;
            },
            .room => |r| l.enterRoom(r),
            .room_left => |code| if (l.room) |r| {
                if (r.code.is(code.v)) l.room = null;
            },
            .queue => |q| l.queue_since = q.since,
            .queue_left => l.queue_since = null,
            .match_ready => |m| l.enterMatch(m),
            .match_left => |id| if (l.match.is(id.v)) {
                l.match = .{};
                l.invite = .{};
            },
            .match_over => |m| {
                // One we walked out of is no longer our business.
                if (!l.match.is(m.id.v)) return;
                l.match = .{};
                l.invite = .{};
                var r: Result = .{ .match = .of(m.id.v), .ranked = m.mode == .ranked, .finished = m.state == .finished, .winner = if (m.winner) |w| w else null, .players = undefined, .n = 0 };
                for (m.players.v) |p| {
                    if (r.n == seats) break;
                    r.players[r.n] = .{ .id = .of(p.profile.id.v), .name = .of(p.profile.name.v), .team = p.team, .kills = p.kills, .deaths = p.deaths, .assists = p.assists, .cs = p.cs, .delta = p.points_delta };
                    r.n += 1;
                }
                l.result = r;
            },
        }
    }
};

/// {"type": tag, "data": payload}, as the website's types say it.
pub fn parsePush(arena: std.mem.Allocator, bytes: []const u8) !api.Push {
    const Envelope = struct { type: std.meta.Tag(api.Push), data: std.json.Value };
    const e = try std.json.parseFromSliceLeaky(Envelope, arena, bytes, .{ .ignore_unknown_fields = true });
    switch (e.type) {
        inline else => |tag| return @unionInit(api.Push, @tagName(tag), try std.json.parseFromValueLeaky(@FieldType(api.Push, @tagName(tag)), arena, e.data, .{ .ignore_unknown_fields = true })),
    }
}

pub const Failure = enum { offline, refused, bad_request, unauthorized, forbidden, not_found, conflict, rate_limited, version_mismatch, unavailable };
pub const State = enum { signed_out, connecting, live, lost };

/// The route table without its types, so that it can be indexed while running.
const Plain = struct { name: []const u8, method: api.Method, path: []const u8 };
const plain = blk: {
    var out: [api.routes.len]Plain = undefined;
    for (&out, api.routes) |*p, r| p.* = .{ .name = r.name, .method = r.method, .path = r.path };
    const final = out;
    break :blk final;
};

const Job = struct { quiet: bool, route: u8, body: [1536]u8, len: usize };
const jobs_max = 24;

pub const Online = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    base: []const u8,
    home: ?[]const u8,
    mutex: std.Io.Mutex = .init,
    lobby: Lobby = .{},
    state: State = .signed_out,
    failure: ?Failure = null,
    rooms: [50]RoomLine = undefined,
    rooms_n: usize = 0,
    busy: u32 = 0,
    feedback_seq: u32 = 0,
    feedback_ok: bool = false,
    feedback_err: ?Failure = null,
    token: Text(64) = .{},
    jobs: [jobs_max]Job = undefined,
    jobs_n: usize = 0,
    /// The live connection, so that signing out can cut it.
    stream: ?std.Io.net.Stream = null,
    epoch: u32 = 0,
    threads: [2]?std.Thread = .{ null, null },
    stop: std.atomic.Value(bool) = .init(false),

    pub fn start(gpa: std.mem.Allocator, io: std.Io, base: []const u8, home: ?[]const u8) !*Online {
        const o = try gpa.create(Online);
        o.* = .{ .gpa = gpa, .io = io, .base = base, .home = home };
        o.loadToken();
        if (o.token.len > 0) o.state = .connecting;
        o.threads[0] = try std.Thread.spawn(.{}, work, .{o});
        o.threads[1] = try std.Thread.spawn(.{}, listen, .{o});
        return o;
    }
    pub fn finish(o: *Online) void {
        o.stop.store(true, .release);
        o.lock();
        o.cut();
        o.unlock();
        for (o.threads) |t| if (t) |x| x.join();
        o.gpa.destroy(o);
    }
    fn lock(o: *Online) void {
        o.mutex.lockUncancelable(o.io);
    }
    fn unlock(o: *Online) void {
        o.mutex.unlock(o.io);
    }
    fn cut(o: *Online) void {
        if (o.stream) |s| s.shutdown(o.io, .both) catch {};
    }

    pub const View = struct { lobby: Lobby, state: State, failure: ?Failure, busy: bool, rooms: [50]RoomLine, rooms_n: usize };
    pub const FeedbackStatus = struct { seq: u32, ok: bool, err: ?Failure };
    pub fn view(o: *Online, out: *View) void {
        o.lock();
        defer o.unlock();
        out.* = .{ .lobby = o.lobby, .state = o.state, .failure = o.failure, .busy = o.busy > 0, .rooms = o.rooms, .rooms_n = o.rooms_n };
    }
    pub fn feedbackStatus(o: *Online) FeedbackStatus {
        o.lock();
        defer o.unlock();
        return .{ .seq = o.feedback_seq, .ok = o.feedback_ok, .err = o.feedback_err };
    }
    pub fn dismissFailure(o: *Online) void {
        o.lock();
        defer o.unlock();
        o.failure = null;
    }
    pub fn dismissResult(o: *Online) void {
        o.lock();
        defer o.unlock();
        o.lobby.result = null;
    }

    fn routeIndex(comptime name: []const u8) comptime_int {
        inline for (api.routes, 0..) |r, i| if (comptime std.mem.eql(u8, r.name, name)) return i;
        @compileError("no route " ++ name);
    }
    /// Queue a request; the outcome shows up in `view`.
    pub fn send(o: *Online, comptime name: []const u8, req: api.routes[routeIndex(name)].req) void {
        o.queue(name, req, false);
    }
    /// Background refresh: never blocks a button, and its failure is nobody's news.
    pub fn poll(o: *Online, comptime name: []const u8, req: api.routes[routeIndex(name)].req) void {
        o.queue(name, req, true);
    }
    fn queue(o: *Online, comptime name: []const u8, req: api.routes[routeIndex(name)].req, quiet: bool) void {
        o.lock();
        defer o.unlock();
        if (o.jobs_n == jobs_max) return;
        const j = &o.jobs[o.jobs_n];
        var w: std.Io.Writer = .fixed(&j.body);
        std.json.Stringify.value(req, .{}, &w) catch {
            o.failure = .bad_request;
            return;
        };
        j.quiet = quiet;
        j.route = routeIndex(name);
        j.len = w.end;
        o.jobs_n += 1;
        if (quiet) return;
        o.busy += 1;
        o.failure = null;
    }

    // ------------------------------------------------------------- requests

    fn work(o: *Online) void {
        var http: std.http.Client = .{ .allocator = o.gpa, .io = o.io };
        defer http.deinit();
        while (!o.stop.load(.acquire)) {
            o.lock();
            const job: ?Job = if (o.jobs_n > 0) o.jobs[0] else null;
            o.unlock();
            const j = job orelse {
                o.io.sleep(.fromMilliseconds(30), .awake) catch return;
                continue;
            };
            const failure = o.perform(&http, &j);
            const is_feedback = std.mem.eql(u8, plain[j.route].name, "feedback");
            o.lock();
            std.mem.copyForwards(Job, o.jobs[0 .. jobs_max - 1], o.jobs[1..jobs_max]);
            o.jobs_n -= 1;
            if (!j.quiet) {
                o.busy -= 1;
                if (is_feedback) {
                    o.feedback_seq +%= 1;
                    o.feedback_ok = failure == null;
                    o.feedback_err = failure;
                } else if (failure) |f| o.failure = f;
            }
            o.unlock();
        }
    }

    fn perform(o: *Online, http: *std.http.Client, j: *const Job) ?Failure {
        var arena_state: std.heap.ArenaAllocator = .init(o.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        const r = plain[j.route];
        const url = std.fmt.allocPrint(arena, "{s}{s}", .{ o.base, r.path }) catch return .offline;
        o.lock();
        const token = o.token;
        o.unlock();
        const auth = std.fmt.allocPrint(arena, "Bearer {s}", .{token.str()}) catch return .offline;
        var out: std.Io.Writer.Allocating = .init(arena);
        const res = http.fetch(.{
            .location = .{ .url = url },
            .method = switch (r.method) {
                .GET => .GET,
                .POST => .POST,
                .DELETE => .DELETE,
            },
            .payload = if (r.method == .POST) j.body[0..j.len] else null,
            .headers = .{ .content_type = .{ .override = "application/json" }, .authorization = if (token.len > 0) .{ .override = auth } else .default },
            .response_writer = &out.writer,
        }) catch return .offline;
        if (res.status.class() != .success) {
            if (std.mem.eql(u8, r.name, "logout")) o.signedOut();
            const e = std.json.parseFromSliceLeaky(api.ApiError, arena, out.written(), .{ .ignore_unknown_fields = true }) catch return .refused;
            return std.meta.stringToEnum(Failure, @tagName(e.code)) orelse .refused;
        }
        if (std.mem.eql(u8, r.name, "login")) {
            const s = std.json.parseFromSliceLeaky(api.Session, arena, out.written(), .{ .ignore_unknown_fields = true }) catch return .refused;
            const fresh = s.token orelse return .refused;
            o.lock();
            o.token.set(fresh.v);
            o.state = .connecting;
            o.epoch +%= 1;
            o.unlock();
            o.saveToken();
        }
        if (std.mem.eql(u8, r.name, "logout")) o.signedOut();
        if (std.mem.eql(u8, r.name, "rooms")) {
            const list = std.json.parseFromSliceLeaky(api.Rooms, arena, out.written(), .{ .ignore_unknown_fields = true }) catch return .refused;
            o.lock();
            defer o.unlock();
            o.rooms_n = @min(list.rooms.v.len, o.rooms.len);
            for (list.rooms.v[0..o.rooms_n], o.rooms[0..o.rooms_n]) |x, *y| y.* = .{ .code = .of(x.code.v), .name = .of(x.name.v), .host = .of(x.host.v), .locked = x.locked, .players = x.players, .bots = x.bots, .seats = x.seats };
        }
        return null;
    }

    fn signedOut(o: *Online) void {
        o.lock();
        o.token = .{};
        o.lobby = .{};
        o.state = .signed_out;
        o.epoch +%= 1;
        o.cut();
        o.unlock();
        o.saveToken();
    }

    const token_file = ".moon-light-session";
    fn loadToken(o: *Online) void {
        const path = o.home orelse return;
        var dir = std.Io.Dir.cwd().openDir(o.io, path, .{}) catch return;
        defer dir.close(o.io);
        var buf: [64]u8 = undefined;
        o.token.set(dir.readFile(o.io, token_file, &buf) catch return);
    }
    fn saveToken(o: *Online) void {
        const path = o.home orelse return;
        var dir = std.Io.Dir.cwd().openDir(o.io, path, .{}) catch return;
        defer dir.close(o.io);
        if (o.token.len == 0) {
            dir.deleteFile(o.io, token_file) catch {};
            return;
        }
        const only_me: std.Io.File.Permissions = if (@import("builtin").os.tag == .windows) .default_file else .fromMode(0o600);
        dir.writeFile(o.io, .{ .sub_path = token_file, .data = o.token.str(), .flags = .{ .permissions = only_me } }) catch {};
    }

    // ---------------------------------------------------------------- live

    fn listen(o: *Online) void {
        var wait: u32 = 0;
        while (!o.stop.load(.acquire)) {
            o.lock();
            const token = o.token;
            const epoch = o.epoch;
            o.unlock();
            if (token.len == 0 or wait > 0) {
                wait -|= 1;
                o.io.sleep(.fromMilliseconds(100), .awake) catch return;
                continue;
            }
            const end = o.connection(token.str(), epoch);
            o.lock();
            o.stream = null;
            if (o.epoch == epoch) {
                // A refused token is gone for good; anything else may come back.
                if (end) |_| {
                    o.state = .lost;
                } else |e| {
                    o.state = if (e == error.Unauthorized) .signed_out else .lost;
                    if (e == error.Unauthorized) {
                        o.token = .{};
                        o.lobby = .{};
                    }
                }
                wait = 20;
            }
            const gone = o.token.len == 0;
            o.unlock();
            if (gone) o.saveToken();
        }
    }

    fn connection(o: *Online, token: []const u8, epoch: u32) !void {
        var http: std.http.Client = .{ .allocator = o.gpa, .io = o.io };
        defer http.deinit();
        var buf: [1024]u8 = undefined;
        const url = try std.fmt.bufPrint(&buf, "{s}/v1/events", .{o.base});
        var auth_buf: [96]u8 = undefined;
        const auth = try std.fmt.bufPrint(&auth_buf, "Bearer {s}", .{token});
        var nonce: [16]u8 = undefined;
        o.io.random(&nonce);
        var key: [24]u8 = undefined;
        _ = std.base64.standard.Encoder.encode(&key, &nonce);
        var req = try http.request(.GET, try std.Uri.parse(url), .{
            .redirect_behavior = .unhandled,
            .keep_alive = false,
            .headers = .{ .authorization = .{ .override = auth }, .connection = .{ .override = "Upgrade" }, .accept_encoding = .omit },
            .extra_headers = &.{ .{ .name = "Upgrade", .value = "websocket" }, .{ .name = "Sec-WebSocket-Version", .value = "13" }, .{ .name = "Sec-WebSocket-Key", .value = &key } },
        });
        defer req.deinit();
        try req.sendBodiless();
        const res = try req.receiveHead(&.{});
        if (res.head.status == .unauthorized) return error.Unauthorized;
        if (res.head.status != .switching_protocols) return error.Refused;
        const conn = req.connection.?;
        conn.closing = true;
        o.lock();
        o.stream = conn.stream_reader.stream;
        const stale = o.epoch != epoch;
        o.unlock();
        if (stale or o.stop.load(.acquire)) return;
        var pinger = try std.Thread.spawn(.{}, keepAlive, .{ o, conn, epoch });
        defer pinger.join();
        defer {
            o.lock();
            o.stream = null;
            o.unlock();
        }
        const r = conn.reader();
        var message: std.ArrayList(u8) = .empty;
        defer message.deinit(o.gpa);
        while (true) {
            const f = try readFrame(r);
            const at = message.items.len;
            if (at + f.len > 512 * 1024) return error.TooLong;
            switch (f.op) {
                0, 1 => {
                    try message.resize(o.gpa, at + f.len);
                    try r.readSliceAll(message.items[at..]);
                    if (!f.fin) continue;
                    try o.receive(message.items, epoch);
                    message.clearRetainingCapacity();
                },
                8 => return,
                else => try r.discardAll(f.len),
            }
        }
    }

    fn receive(o: *Online, text: []const u8, epoch: u32) !void {
        var arena: std.heap.ArenaAllocator = .init(o.gpa);
        defer arena.deinit();
        // A newer server may say things this build does not know.
        const push = parsePush(arena.allocator(), text) catch return;
        o.lock();
        defer o.unlock();
        if (o.epoch != epoch) return error.Stale;
        o.lobby.apply(push);
        o.state = .live;
    }

    /// Proxies drop quiet connections; a ping every twenty seconds keeps ours.
    fn keepAlive(o: *Online, conn: *std.http.Client.Connection, epoch: u32) void {
        var tick: u32 = 0;
        while (true) : (tick += 1) {
            o.io.sleep(.fromMilliseconds(100), .awake) catch return;
            o.lock();
            const over = o.stream == null or o.epoch != epoch or o.stop.load(.acquire);
            if (over) o.cut();
            o.unlock();
            if (over) return;
            if (tick % 200 != 199) continue;
            // Client frames are masked; an empty one needs no mask bytes applied.
            conn.writer().writeAll(&.{ 0x89, 0x80, 1, 2, 3, 4 }) catch return;
            conn.flush() catch return;
        }
    }
};

/// The website, in the player's own browser. `base` comes from the build or the command line, never from the network.
pub fn openSite(io: std.Io, base: []const u8) void {
    const argv: []const []const u8 = switch (@import("builtin").os.tag) {
        .windows => &.{ "rundll32.exe", "url.dll,FileProtocolHandler", base },
        .macos => &.{ "/usr/bin/open", base },
        else => &.{ "xdg-open", base },
    };
    _ = std.process.spawn(io, .{ .argv = argv }) catch {};
}

const Frame = struct { fin: bool, op: u4, len: usize };
fn readFrame(r: *std.Io.Reader) !Frame {
    const head = (try r.takeArray(2)).*;
    if (head[0] & 0x70 != 0 or head[1] & 0x80 != 0) return error.BadFrame; // no extensions, servers do not mask
    const short = head[1] & 0x7f;
    const len: u64 = switch (short) {
        126 => try r.takeInt(u16, .big),
        127 => try r.takeInt(u64, .big),
        else => short,
    };
    return .{ .fin = head[0] & 0x80 != 0, .op = @truncate(head[0]), .len = std.math.cast(usize, len) orelse return error.TooLong };
}

test "lobby: pushes land where they belong" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const l = try std.testing.allocator.create(Lobby);
    defer std.testing.allocator.destroy(l);
    l.* = .{};
    const id = "01890a5d-ac96-774b-bcce-b302099a8057";
    l.apply(try parsePush(a, "{\"type\":\"queue_left\",\"data\":{}}"));
    try std.testing.expect(!l.ready);
    l.apply(try parsePush(a, "{\"type\":\"hello\",\"data\":{\"account\":{\"id\":\"" ++ id ++ "\",\"name\":\"磐\",\"email_verified\":true,\"created_at\":1},\"rank\":{\"tier\":\"glaze\",\"division\":4,\"points\":1500,\"wins\":0,\"losses\":0,\"placements_left\":5},\"friends\":[{\"profile\":{\"id\":\"" ++ id ++ "\",\"name\":\"釉\",\"presence\":\"online\",\"rank\":null},\"state\":\"accepted\",\"since\":1}],\"room\":null,\"queue\":null,\"match\":null}}"));
    try std.testing.expect(l.ready and l.friends_n == 1 and l.name.is("磐") and l.rank.tier == .glaze);
    l.apply(try parsePush(a, "{\"type\":\"room\",\"data\":{\"code\":\"ABCDEF\",\"name\":\"窑\",\"host\":\"" ++ id ++ "\",\"locked\":true,\"hidden\":false,\"seats\":[{\"team\":1,\"slot\":3,\"kind\":\"human\",\"profile\":{\"id\":\"" ++ id ++ "\",\"name\":\"磐\",\"presence\":\"in_room\",\"rank\":null},\"hero\":\"warden\",\"ready\":true}]}}"));
    try std.testing.expect(l.room.?.seat[8].ready and l.room.?.seat[8].name.is("磐"));
    l.apply(try parsePush(a, "{\"type\":\"room_left\",\"data\":\"ZZZZZZ\"}"));
    try std.testing.expect(l.room != null);
    l.apply(try parsePush(a, "{\"type\":\"match_ready\",\"data\":{\"match\":\"" ++ id ++ "\",\"mode\":\"custom\",\"invite\":\"moon://x\",\"expires_at\":5}}"));
    try std.testing.expect(l.room == null and l.invite.is("moon://x"));
    l.apply(try parsePush(a, "{\"type\":\"match_over\",\"data\":{\"id\":\"" ++ id ++ "\",\"mode\":\"custom\",\"state\":\"finished\",\"started_at\":1,\"duration_s\":9,\"winner\":1,\"players\":[]}}"));
    try std.testing.expect(l.invite.len == 0 and l.result.?.winner.? == 1);
    l.apply(try parsePush(a, "{\"type\":\"friend_removed\",\"data\":\"" ++ id ++ "\"}"));
    try std.testing.expect(l.friends_n == 0);
    try std.testing.expectError(error.InvalidEnumTag, parsePush(a, "{\"type\":\"nonsense\",\"data\":{}}"));
}

test "text never splits a character" {
    const t: Text(4) = .of("磐磐");
    try std.testing.expectEqualStrings("磐", t.str());
}

test "frames: three length forms, refusals" {
    var r: std.Io.Reader = .fixed(&[_]u8{ 0x81, 5, 0x82, 126, 1, 0, 0x01, 127, 0, 0, 0, 0, 0, 1, 0, 0, 0xc1, 0 });
    try std.testing.expectEqual(Frame{ .fin = true, .op = 1, .len = 5 }, try readFrame(&r));
    try std.testing.expectEqual(@as(usize, 256), (try readFrame(&r)).len);
    try std.testing.expectEqual(Frame{ .fin = false, .op = 1, .len = 65536 }, try readFrame(&r));
    try std.testing.expectError(error.BadFrame, readFrame(&r));
}

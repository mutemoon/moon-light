//! Control-plane contract: the only place request and response shapes are written. web/proto/gen.ts is generated
//! from this file by `zig build proto`; JSON only. Rules for strings live in the type (`Str(min, max, format)`).
const std = @import("std");
const types = @import("../sim/types.zig");
const data = @import("../sim/data.zig");

pub const Format = enum { text, multiline, email, id, name, code };

/// A JSON string with limits, carried by generated validators on both sides.
pub fn Str(comptime min: u32, comptime max: u32, comptime f: Format) type {
    return struct {
        pub const wire_str = .{ .min = min, .max = max, .format = f };
        v: []const u8,
        pub const jsonParse = Bare(@This(), []const u8).jsonParse;
        pub const jsonParseFromValue = Bare(@This(), []const u8).jsonParseFromValue;
        pub const jsonStringify = Bare(@This(), []const u8).jsonStringify;
    };
}
pub fn List(comptime T: type, comptime max: u32) type {
    return struct {
        pub const wire_list = .{ .child = T, .max = max };
        v: []const T,
        pub const jsonParse = Bare(@This(), []const T).jsonParse;
        pub const jsonParseFromValue = Bare(@This(), []const T).jsonParseFromValue;
        pub const jsonStringify = Bare(@This(), []const T).jsonStringify;
    };
}
/// In JSON the wrapper is invisible: only the value appears.
fn Bare(comptime Self: type, comptime V: type) type {
    return struct {
        pub fn jsonParse(gpa: std.mem.Allocator, source: anytype, o: std.json.ParseOptions) !Self {
            return .{ .v = try std.json.innerParse(V, gpa, source, o) };
        }
        pub fn jsonParseFromValue(gpa: std.mem.Allocator, source: std.json.Value, o: std.json.ParseOptions) !Self {
            return .{ .v = try std.json.innerParseFromValue(V, gpa, source, o) };
        }
        pub fn jsonStringify(s: Self, w: anytype) !void {
            try w.write(s.v);
        }
    };
}

pub const Id = Str(36, 36, .id); // UUIDv7, lower case
pub const Email = Str(3, 254, .email);
pub const Name = Str(2, 16, .name);
pub const Password = Str(10, 128, .text);
pub const Token = Str(43, 43, .text); // 32 random bytes, base64url
pub const Time = u53; // unix milliseconds, safe in a JS number

pub const Platform = enum { web, client };
pub const Presence = enum { offline, online, in_room, in_queue, in_match };
pub const FriendState = enum { outgoing, incoming, accepted, blocked };
pub const RoomMode = enum { custom, ranked };
pub const SeatKind = enum { open, closed, human, bot };
pub const Tier = enum { clay, biscuit, glaze, kiln, crackle, kintsugi, moon };
pub const ErrorCode = enum { bad_request, unauthorized, forbidden, not_found, conflict, rate_limited, version_mismatch, unavailable };

pub const HeroKind = data.HeroKind;

pub const Empty = struct {};
pub const ApiError = struct { code: ErrorCode, request_id: Id, retry_after_ms: ?u32 };
pub const Account = struct { id: Id, name: Name, email_verified: bool, created_at: Time };
pub const Profile = struct { id: Id, name: Name, presence: Presence, rank: ?Rank };
pub const Rank = struct { tier: Tier, division: u8, points: u16, wins: u32, losses: u32, placements_left: u8 };

pub const Register = struct { email: Email, password: Password, name: Name };
pub const Login = struct { email: Email, password: Password, platform: Platform };
/// `token` is null for the website, whose session lives in an HttpOnly cookie.
pub const Session = struct { token: ?Token, expires_at: Time, account: Account };
pub const VerifyEmail = struct { token: Token };
pub const ForgotPassword = struct { email: Email };
pub const ResetPassword = struct { token: Token, password: Password };

pub const Friend = struct { profile: Profile, state: FriendState, since: Time };
pub const Friends = struct { friends: List(Friend, 300) };
pub const FriendTarget = struct { id: Id };
pub const FriendName = struct { name: Name };

pub const RoomSeat = struct { team: u1, slot: u8, kind: SeatKind, profile: ?Profile, hero: HeroKind, ready: bool };
pub const Code = Str(6, 6, .code);
pub const RoomName = Str(1, 24, .text);
pub const RoomPassword = Str(1, 32, .text);
/// `hidden`: private, left out of the list and entered by code only.
pub const Room = struct { code: Code, name: RoomName, host: Id, locked: bool, hidden: bool, seats: List(RoomSeat, 2 * types.team_size) };
pub const CreateRoom = struct { name: RoomName, password: ?RoomPassword, hidden: bool };
pub const JoinRoom = struct { code: Code, password: ?RoomPassword };
/// One line of the room list. `players` and `bots` sit on some of `seats` usable seats.
pub const RoomSummary = struct { code: Code, name: RoomName, host: Name, locked: bool, players: u8, bots: u8, seats: u8 };
pub const Rooms = struct { rooms: List(RoomSummary, 50) };
/// Where the caller wants to sit, and as whom.
pub const TakeSeat = struct { team: u1, slot: u8, hero: HeroKind, ready: bool };
/// Host only; putting `open`, `closed` or `bot` on a person's seat removes them from the room.
pub const ArrangeSeat = struct { team: u1, slot: u8, kind: SeatKind };

pub const Queue = struct { since: Time, waiting: u32 };
/// `invite` goes into the game client as is: moon://host:port/t.<ticket>
pub const MatchReady = struct { match: Id, mode: RoomMode, invite: Str(1, 512, .text), expires_at: Time };
pub const PlayerResult = struct { profile: Profile, team: u1, hero: HeroKind, kills: u16, deaths: u16, assists: u16, cs: u16, points_delta: i16 };
pub const MatchState = enum { running, finished, abandoned };
pub const Match = struct { id: Id, mode: RoomMode, state: MatchState, started_at: Time, duration_s: u16, winner: ?u1, players: List(PlayerResult, 2 * types.team_size) };
pub const Matches = struct { matches: List(Match, 50) };

pub const Standing = struct { place: u32, profile: Profile };
pub const Leaderboard = struct { season: u16, standings: List(Standing, 100) };

/// Everything a page needs when it connects.
pub const Hello = struct { account: Account, rank: Rank, friends: List(Friend, 300), room: ?Room, queue: ?Queue, match: ?MatchReady };
/// Messages on the /v1/events WebSocket, server to page. The first is `hello`.
pub const Push = union(enum) {
    hello: Hello,
    profile: Profile,
    friend: Friend,
    friend_removed: Id,
    room: Room,
    room_left: Code,
    queue: Queue,
    queue_left: Empty,
    match_ready: MatchReady,
    match_over: Match,
    match_left: Id,
};

/// Game server to control plane, signed with the fleet key (header x-moon-sig = hex HMAC-SHA256 of "time.body").
pub const ServerId = Str(1, 64, .name);
pub const Heartbeat = struct { server: ServerId, host: Str(1, 255, .text), port: u16, workers: u8, proto: Str(16, 16, .text), rooms: u32, capacity: u32, draining: bool };
pub const Outcome = struct { seat: u8, left: bool, kills: u16, deaths: u16, assists: u16, cs: u16 };
/// `winner` null: nobody finished it.
pub const MatchReport = struct { server: ServerId, match: Id, winner: ?u1, duration_s: u16, outcomes: List(Outcome, 2 * types.team_size) };

pub const FeedbackCategory = enum { bug, balance, feel, idea };
pub const FeedbackMessage = Str(4, 400, .multiline);
pub const FeedbackContact = Str(0, 80, .text);
pub const FeedbackContext = Str(0, 160, .text);
pub const SubmitFeedback = struct {
    category: FeedbackCategory,
    message: FeedbackMessage,
    contact: ?FeedbackContact,
    context: FeedbackContext,
};
pub const FeedbackReceipt = struct { id: Id };

pub const Method = enum { GET, POST, DELETE };
pub const Auth = enum { none, session, verified, fleet };
pub const Route = struct { name: []const u8, method: Method, path: []const u8, auth: Auth, req: type, res: type };

fn route(comptime name: []const u8, comptime method: Method, comptime path: []const u8, comptime auth: Auth, comptime Req: type, comptime Res: type) Route {
    return .{ .name = name, .method = method, .path = path, .auth = auth, .req = Req, .res = Res };
}

pub const routes = [_]Route{
    route("register", .POST, "/v1/auth/register", .none, Register, Empty),
    route("login", .POST, "/v1/auth/login", .none, Login, Session),
    route("logout", .POST, "/v1/auth/logout", .session, Empty, Empty),
    route("resendVerify", .POST, "/v1/auth/resend", .session, Empty, Empty),
    route("verifyEmail", .POST, "/v1/auth/verify", .none, VerifyEmail, Empty),
    route("forgotPassword", .POST, "/v1/auth/forgot", .none, ForgotPassword, Empty),
    route("resetPassword", .POST, "/v1/auth/reset", .none, ResetPassword, Empty),
    route("me", .GET, "/v1/me", .session, Empty, Account),
    route("friends", .GET, "/v1/friends", .session, Empty, Friends),
    route("friendRequest", .POST, "/v1/friends/request", .verified, FriendName, Friend),
    route("friendAccept", .POST, "/v1/friends/accept", .verified, FriendTarget, Friend),
    route("friendRemove", .POST, "/v1/friends/remove", .session, FriendTarget, Empty),
    route("friendBlock", .POST, "/v1/friends/block", .session, FriendTarget, Empty),
    route("rooms", .GET, "/v1/rooms", .session, Empty, Rooms),
    route("createRoom", .POST, "/v1/rooms", .verified, CreateRoom, Room),
    route("joinRoom", .POST, "/v1/rooms/join", .verified, JoinRoom, Room),
    route("takeSeat", .POST, "/v1/rooms/seat", .verified, TakeSeat, Room),
    route("arrangeSeat", .POST, "/v1/rooms/arrange", .verified, ArrangeSeat, Room),
    route("leaveRoom", .POST, "/v1/rooms/leave", .session, Empty, Empty),
    route("startRoom", .POST, "/v1/rooms/start", .verified, Empty, Empty),
    route("enqueue", .POST, "/v1/queue", .verified, Empty, Queue),
    route("dequeue", .DELETE, "/v1/queue", .session, Empty, Empty),
    route("leaveMatch", .POST, "/v1/match/leave", .session, Empty, Empty),
    route("matches", .GET, "/v1/matches", .session, Empty, Matches),
    route("leaderboard", .GET, "/v1/leaderboard", .none, Empty, Leaderboard),
    route("heartbeat", .POST, "/v1/fleet/heartbeat", .fleet, Heartbeat, Empty),
    route("report", .POST, "/v1/fleet/report", .fleet, MatchReport, Empty),
    route("feedback", .POST, "/v1/feedback", .none, SubmitFeedback, FeedbackReceipt),
};

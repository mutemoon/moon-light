//! Control-plane contract: the only place request and response shapes are written. web/proto/gen.ts is generated
//! from this file by `zig build proto`; JSON only. Rules for strings live in the type (`Str(min, max, format)`).
const std = @import("std");
const types = @import("../sim/types.zig");
const data = @import("../sim/data.zig");

pub const Format = enum { text, email, id, name };

/// A JSON string with limits, carried by generated validators on both sides.
pub fn Str(comptime min: u32, comptime max: u32, comptime f: Format) type {
    return struct {
        pub const wire_str = .{ .min = min, .max = max, .format = f };
        v: []const u8,
    };
}
pub fn List(comptime T: type, comptime max: u32) type {
    return struct {
        pub const wire_list = .{ .child = T, .max = max };
        v: []const T,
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
pub const Session = struct { token: Token, expires_at: Time, account: Account };
pub const VerifyEmail = struct { token: Token };
pub const ForgotPassword = struct { email: Email };
pub const ResetPassword = struct { token: Token, password: Password };

pub const Friend = struct { profile: Profile, state: FriendState, since: Time };
pub const Friends = struct { friends: List(Friend, 300) };
pub const FriendTarget = struct { id: Id };

pub const RoomSeat = struct { team: u1, slot: u8, kind: SeatKind, profile: ?Profile, hero: ?data.HeroKind, ready: bool };
pub const Room = struct { id: Id, code: Str(6, 6, .text), name: Str(1, 24, .text), mode: RoomMode, host: Id, seats: List(RoomSeat, 2 * types.team_size), private: bool };
pub const CreateRoom = struct { name: Str(1, 24, .text), private: bool, password: ?Str(1, 32, .text) };
pub const JoinRoom = struct { code: Str(6, 6, .text), password: ?Str(1, 32, .text) };
pub const SetSeat = struct { room: Id, team: u1, slot: u8, kind: SeatKind, hero: ?data.HeroKind, ready: bool };
pub const RoomTarget = struct { room: Id };

pub const Enqueue = struct { proto: Str(16, 16, .text) };
pub const Queue = struct { ticket: Id, since: Time, estimate_s: u16 };
/// Everything a client needs to dial a game server; `grant` is a signed, single-use connect token.
pub const MatchReady = struct { match: Id, host: Str(1, 255, .text), port: u16, grant: Str(1, 2048, .text), expires_at: Time };
pub const PlayerResult = struct { profile: Profile, team: u1, hero: data.HeroKind, kills: u16, deaths: u16, assists: u16, cs: u16, points_delta: i16 };
pub const Match = struct { id: Id, mode: RoomMode, started_at: Time, duration_s: u16, winner: ?u1, players: List(PlayerResult, 2 * types.team_size) };
pub const Matches = struct { matches: List(Match, 50) };

/// Server-sent events on /v1/events.
pub const Push = union(enum) {
    presence: Profile,
    friend: Friend,
    room: Room,
    room_closed: Id,
    match_ready: MatchReady,
    queue_cancelled: Id,
};

pub const Method = enum { GET, POST, DELETE };
pub const Auth = enum { none, session, verified };
pub const Route = struct { name: []const u8, method: Method, path: []const u8, auth: Auth, req: type, res: type };

fn route(comptime name: []const u8, comptime method: Method, comptime path: []const u8, comptime auth: Auth, comptime Req: type, comptime Res: type) Route {
    return .{ .name = name, .method = method, .path = path, .auth = auth, .req = Req, .res = Res };
}

pub const routes = [_]Route{
    route("register", .POST, "/v1/auth/register", .none, Register, Empty),
    route("login", .POST, "/v1/auth/login", .none, Login, Session),
    route("logout", .POST, "/v1/auth/logout", .session, Empty, Empty),
    route("verifyEmail", .POST, "/v1/auth/verify", .none, VerifyEmail, Empty),
    route("forgotPassword", .POST, "/v1/auth/forgot", .none, ForgotPassword, Empty),
    route("resetPassword", .POST, "/v1/auth/reset", .none, ResetPassword, Empty),
    route("me", .GET, "/v1/me", .session, Empty, Account),
    route("friends", .GET, "/v1/friends", .session, Empty, Friends),
    route("friendRequest", .POST, "/v1/friends/request", .verified, FriendTarget, Friend),
    route("friendAccept", .POST, "/v1/friends/accept", .verified, FriendTarget, Friend),
    route("friendRemove", .POST, "/v1/friends/remove", .session, FriendTarget, Empty),
    route("friendBlock", .POST, "/v1/friends/block", .session, FriendTarget, Empty),
    route("createRoom", .POST, "/v1/rooms", .verified, CreateRoom, Room),
    route("joinRoom", .POST, "/v1/rooms/join", .verified, JoinRoom, Room),
    route("setSeat", .POST, "/v1/rooms/seat", .verified, SetSeat, Room),
    route("leaveRoom", .POST, "/v1/rooms/leave", .verified, RoomTarget, Empty),
    route("startRoom", .POST, "/v1/rooms/start", .verified, RoomTarget, Empty),
    route("enqueue", .POST, "/v1/queue", .verified, Enqueue, Queue),
    route("dequeue", .DELETE, "/v1/queue", .session, Empty, Empty),
    route("matches", .GET, "/v1/matches", .session, Empty, Matches),
};

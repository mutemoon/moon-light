import type { RouteInfo, Schema } from "./runtime.ts";

export type Id = string;
export type Email = string;
export type Name = string;
export type Password = string;
export type Token = string;
export type Platform = "web" | "client";
export type Presence = "offline" | "online" | "in_room" | "in_queue" | "in_match";
export type FriendState = "outgoing" | "incoming" | "accepted" | "blocked";
export type RoomMode = "custom" | "ranked";
export type SeatKind = "open" | "closed" | "human" | "bot";
export type Tier = "iron" | "bronze" | "silver" | "gold" | "platinum" | "emerald" | "diamond" | "master" | "grandmaster" | "challenger";
export type ErrorCode = "bad_request" | "unauthorized" | "forbidden" | "not_found" | "conflict" | "rate_limited" | "version_mismatch" | "unavailable";
export type HeroKind = "warden" | "ash" | "aatrox" | "riven" | "fiora" | "irelia" | "camille" | "darius" | "mordekaiser" | "volibear" | "sett" | "ahri" | "yasuo" | "mel" | "sylas" | "viego" | "jayce" | "elise" | "nidalee" | "gnar" | "hwei" | "aphelios" | "zed" | "orianna" | "gangplank" | "braum" | "samira" | "ashe" | "caitlyn" | "corki" | "draven" | "ezreal" | "graves" | "jhin" | "jinx" | "kaisa" | "kalista" | "lucian" | "missfortune" | "nilah" | "quinn" | "sivir" | "smolder" | "tristana" | "twitch" | "varus" | "vayne" | "xayah" | "zeri" | "akali" | "akshan" | "diana" | "ekko" | "evelynn" | "fizz" | "katarina" | "khazix" | "leblanc" | "naafiri" | "pyke" | "qiyana" | "rengar" | "shaco" | "talon" | "yone" | "anivia" | "annie" | "aurora" | "brand" | "cassiopeia" | "heimerdinger" | "kennen" | "lissandra" | "lux" | "malzahar" | "neeko" | "ryze" | "syndra" | "taliyah" | "teemo" | "twisted_fate" | "veigar" | "velkoz" | "vex" | "viktor" | "vladimir" | "xerath" | "ziggs" | "zoe" | "zyra" | "swain" | "rumble" | "fiddlesticks" | "ivern" | "bard" | "alistar" | "blitzcrank" | "janna" | "karma" | "leona" | "lulu" | "milio" | "morgana" | "nami" | "nautilus" | "rakan" | "rell" | "renata" | "senna" | "seraphine" | "sona" | "soraka" | "tahm_kench" | "taric" | "thresh" | "yuumi" | "zilean" | "amumu" | "galio" | "maokai" | "nunu" | "ornn" | "rammus" | "sejuani" | "shen" | "sion" | "skarner" | "zac" | "drmundo" | "garen" | "gragas" | "gwen" | "illaoi" | "jarvan" | "jax" | "kayle" | "kled" | "nasus" | "olaf" | "pantheon" | "renekton" | "singed" | "trundle" | "tryndamere" | "belveth" | "briar" | "hecarim" | "kayn" | "kindred" | "leesin" | "masteryi" | "nocturne" | "reksai" | "shyvana" | "udyr" | "urgot" | "vi" | "warwick" | "wukong" | "yorick";
export type Empty = Record<string, never>;
export type ApiError = { code: ErrorCode; request_id: Id; retry_after_ms: number | null };
export type Account = { id: Id; name: Name; email_verified: boolean; created_at: number };
export type Profile = { id: Id; name: Name; presence: Presence; rank: Rank | null };
export type Rank = { tier: Tier; division: number; points: number; wins: number; losses: number; placements_left: number };
export type Register = { email: Email; password: Password; name: Name };
export type Login = { email: Email; password: Password; platform: Platform };
export type Session = { token: Token | null; expires_at: number; account: Account };
export type VerifyEmail = { token: Token };
export type ForgotPassword = { email: Email };
export type ResetPassword = { token: Token; password: Password };
export type Friend = { profile: Profile; state: FriendState; since: number };
export type Friends = { friends: Array<Friend> };
export type FriendTarget = { id: Id };
export type FriendName = { name: Name };
export type RoomSeat = { team: number; slot: number; kind: SeatKind; profile: Profile | null; hero: HeroKind; ready: boolean };
export type Code = string;
export type RoomName = string;
export type RoomPassword = string;
export type Room = { code: Code; name: RoomName; host: Id; locked: boolean; hidden: boolean; seats: Array<RoomSeat> };
export type CreateRoom = { name: RoomName; password: RoomPassword | null; hidden: boolean };
export type JoinRoom = { code: Code; password: RoomPassword | null };
export type RoomSummary = { code: Code; name: RoomName; host: Name; locked: boolean; players: number; bots: number; seats: number };
export type Rooms = { rooms: Array<RoomSummary> };
export type TakeSeat = { team: number; slot: number; hero: HeroKind; ready: boolean };
export type ArrangeSeat = { team: number; slot: number; kind: SeatKind };
export type Queue = { since: number; waiting: number };
export type MatchReady = { match: Id; mode: RoomMode; invite: string; expires_at: number };
export type PlayerResult = { profile: Profile; team: number; hero: HeroKind; kills: number; deaths: number; assists: number; cs: number; points_delta: number };
export type MatchState = "running" | "finished" | "abandoned";
export type Match = { id: Id; mode: RoomMode; state: MatchState; started_at: number; duration_s: number; winner: number | null; players: Array<PlayerResult> };
export type Matches = { matches: Array<Match> };
export type Standing = { place: number; profile: Profile };
export type Leaderboard = { season: number; standings: Array<Standing> };
export type Hello = { account: Account; rank: Rank; friends: Array<Friend>; room: Room | null; queue: Queue | null; match: MatchReady | null };
export type Push = 
  | { type: "hello"; data: Hello }
  | { type: "profile"; data: Profile }
  | { type: "friend"; data: Friend }
  | { type: "friend_removed"; data: Id }
  | { type: "room"; data: Room }
  | { type: "room_left"; data: Code }
  | { type: "queue"; data: Queue }
  | { type: "queue_left"; data: Empty }
  | { type: "match_ready"; data: MatchReady }
  | { type: "match_over"; data: Match }
  | { type: "match_left"; data: Id };
export type ServerId = string;
export type Heartbeat = { server: ServerId; host: string; port: number; workers: number; proto: string; rooms: number; capacity: number; draining: boolean };
export type Outcome = { seat: number; left: boolean; kills: number; deaths: number; assists: number; cs: number };
export type MatchReport = { server: ServerId; match: Id; winner: number | null; duration_s: number; outcomes: Array<Outcome> };
export type FeedbackCategory = "bug" | "balance" | "feel" | "idea";
export type FeedbackMessage = string;
export type FeedbackContact = string;
export type FeedbackContext = string;
export type SubmitFeedback = { category: FeedbackCategory; message: FeedbackMessage; contact: FeedbackContact | null; context: FeedbackContext };
export type FeedbackReceipt = { id: Id };
export type Method = "GET" | "POST" | "DELETE";
export type Auth = "none" | "session" | "verified" | "fleet";

export const schemas: Record<string, Schema> = {
  Id: ["str", 36, 36, "id"],
  Email: ["str", 3, 254, "email"],
  Name: ["str", 2, 16, "name"],
  Password: ["str", 10, 128, "text"],
  Token: ["str", 43, 43, "text"],
  Platform: ["enum", ["web", "client"]],
  Presence: ["enum", ["offline", "online", "in_room", "in_queue", "in_match"]],
  FriendState: ["enum", ["outgoing", "incoming", "accepted", "blocked"]],
  RoomMode: ["enum", ["custom", "ranked"]],
  SeatKind: ["enum", ["open", "closed", "human", "bot"]],
  Tier: ["enum", ["iron", "bronze", "silver", "gold", "platinum", "emerald", "diamond", "master", "grandmaster", "challenger"]],
  ErrorCode: ["enum", ["bad_request", "unauthorized", "forbidden", "not_found", "conflict", "rate_limited", "version_mismatch", "unavailable"]],
  HeroKind: ["enum", ["warden", "ash", "aatrox", "riven", "fiora", "irelia", "camille", "darius", "mordekaiser", "volibear", "sett", "ahri", "yasuo", "mel", "sylas", "viego", "jayce", "elise", "nidalee", "gnar", "hwei", "aphelios", "zed", "orianna", "gangplank", "braum", "samira", "ashe", "caitlyn", "corki", "draven", "ezreal", "graves", "jhin", "jinx", "kaisa", "kalista", "lucian", "missfortune", "nilah", "quinn", "sivir", "smolder", "tristana", "twitch", "varus", "vayne", "xayah", "zeri", "akali", "akshan", "diana", "ekko", "evelynn", "fizz", "katarina", "khazix", "leblanc", "naafiri", "pyke", "qiyana", "rengar", "shaco", "talon", "yone", "anivia", "annie", "aurora", "brand", "cassiopeia", "heimerdinger", "kennen", "lissandra", "lux", "malzahar", "neeko", "ryze", "syndra", "taliyah", "teemo", "twisted_fate", "veigar", "velkoz", "vex", "viktor", "vladimir", "xerath", "ziggs", "zoe", "zyra", "swain", "rumble", "fiddlesticks", "ivern", "bard", "alistar", "blitzcrank", "janna", "karma", "leona", "lulu", "milio", "morgana", "nami", "nautilus", "rakan", "rell", "renata", "senna", "seraphine", "sona", "soraka", "tahm_kench", "taric", "thresh", "yuumi", "zilean", "amumu", "galio", "maokai", "nunu", "ornn", "rammus", "sejuani", "shen", "sion", "skarner", "zac", "drmundo", "garen", "gragas", "gwen", "illaoi", "jarvan", "jax", "kayle", "kled", "nasus", "olaf", "pantheon", "renekton", "singed", "trundle", "tryndamere", "belveth", "briar", "hecarim", "kayn", "kindred", "leesin", "masteryi", "nocturne", "reksai", "shyvana", "udyr", "urgot", "vi", "warwick", "wukong", "yorick"]],
  Empty: ["obj", {  }],
  ApiError: ["obj", { code: ["ref", "ErrorCode"], request_id: ["ref", "Id"], retry_after_ms: ["opt", ["int", 0, 4294967295]] }],
  Account: ["obj", { id: ["ref", "Id"], name: ["ref", "Name"], email_verified: ["bool"], created_at: ["int", 0, 9007199254740991] }],
  Profile: ["obj", { id: ["ref", "Id"], name: ["ref", "Name"], presence: ["ref", "Presence"], rank: ["opt", ["ref", "Rank"]] }],
  Rank: ["obj", { tier: ["ref", "Tier"], division: ["int", 0, 255], points: ["int", 0, 65535], wins: ["int", 0, 4294967295], losses: ["int", 0, 4294967295], placements_left: ["int", 0, 255] }],
  Register: ["obj", { email: ["ref", "Email"], password: ["ref", "Password"], name: ["ref", "Name"] }],
  Login: ["obj", { email: ["ref", "Email"], password: ["ref", "Password"], platform: ["ref", "Platform"] }],
  Session: ["obj", { token: ["opt", ["ref", "Token"]], expires_at: ["int", 0, 9007199254740991], account: ["ref", "Account"] }],
  VerifyEmail: ["obj", { token: ["ref", "Token"] }],
  ForgotPassword: ["obj", { email: ["ref", "Email"] }],
  ResetPassword: ["obj", { token: ["ref", "Token"], password: ["ref", "Password"] }],
  Friend: ["obj", { profile: ["ref", "Profile"], state: ["ref", "FriendState"], since: ["int", 0, 9007199254740991] }],
  Friends: ["obj", { friends: ["list", 300, ["ref", "Friend"]] }],
  FriendTarget: ["obj", { id: ["ref", "Id"] }],
  FriendName: ["obj", { name: ["ref", "Name"] }],
  RoomSeat: ["obj", { team: ["int", 0, 1], slot: ["int", 0, 255], kind: ["ref", "SeatKind"], profile: ["opt", ["ref", "Profile"]], hero: ["ref", "HeroKind"], ready: ["bool"] }],
  Code: ["str", 6, 6, "code"],
  RoomName: ["str", 1, 24, "text"],
  RoomPassword: ["str", 1, 32, "text"],
  Room: ["obj", { code: ["ref", "Code"], name: ["ref", "RoomName"], host: ["ref", "Id"], locked: ["bool"], hidden: ["bool"], seats: ["list", 10, ["ref", "RoomSeat"]] }],
  CreateRoom: ["obj", { name: ["ref", "RoomName"], password: ["opt", ["ref", "RoomPassword"]], hidden: ["bool"] }],
  JoinRoom: ["obj", { code: ["ref", "Code"], password: ["opt", ["ref", "RoomPassword"]] }],
  RoomSummary: ["obj", { code: ["ref", "Code"], name: ["ref", "RoomName"], host: ["ref", "Name"], locked: ["bool"], players: ["int", 0, 255], bots: ["int", 0, 255], seats: ["int", 0, 255] }],
  Rooms: ["obj", { rooms: ["list", 50, ["ref", "RoomSummary"]] }],
  TakeSeat: ["obj", { team: ["int", 0, 1], slot: ["int", 0, 255], hero: ["ref", "HeroKind"], ready: ["bool"] }],
  ArrangeSeat: ["obj", { team: ["int", 0, 1], slot: ["int", 0, 255], kind: ["ref", "SeatKind"] }],
  Queue: ["obj", { since: ["int", 0, 9007199254740991], waiting: ["int", 0, 4294967295] }],
  MatchReady: ["obj", { match: ["ref", "Id"], mode: ["ref", "RoomMode"], invite: ["str", 1, 512, "text"], expires_at: ["int", 0, 9007199254740991] }],
  PlayerResult: ["obj", { profile: ["ref", "Profile"], team: ["int", 0, 1], hero: ["ref", "HeroKind"], kills: ["int", 0, 65535], deaths: ["int", 0, 65535], assists: ["int", 0, 65535], cs: ["int", 0, 65535], points_delta: ["int", -32768, 32767] }],
  MatchState: ["enum", ["running", "finished", "abandoned"]],
  Match: ["obj", { id: ["ref", "Id"], mode: ["ref", "RoomMode"], state: ["ref", "MatchState"], started_at: ["int", 0, 9007199254740991], duration_s: ["int", 0, 65535], winner: ["opt", ["int", 0, 1]], players: ["list", 10, ["ref", "PlayerResult"]] }],
  Matches: ["obj", { matches: ["list", 50, ["ref", "Match"]] }],
  Standing: ["obj", { place: ["int", 0, 4294967295], profile: ["ref", "Profile"] }],
  Leaderboard: ["obj", { season: ["int", 0, 65535], standings: ["list", 100, ["ref", "Standing"]] }],
  Hello: ["obj", { account: ["ref", "Account"], rank: ["ref", "Rank"], friends: ["list", 300, ["ref", "Friend"]], room: ["opt", ["ref", "Room"]], queue: ["opt", ["ref", "Queue"]], match: ["opt", ["ref", "MatchReady"]] }],
  Push: ["union", { hello: ["ref", "Hello"], profile: ["ref", "Profile"], friend: ["ref", "Friend"], friend_removed: ["ref", "Id"], room: ["ref", "Room"], room_left: ["ref", "Code"], queue: ["ref", "Queue"], queue_left: ["ref", "Empty"], match_ready: ["ref", "MatchReady"], match_over: ["ref", "Match"], match_left: ["ref", "Id"] }],
  ServerId: ["str", 1, 64, "name"],
  Heartbeat: ["obj", { server: ["ref", "ServerId"], host: ["str", 1, 255, "text"], port: ["int", 0, 65535], workers: ["int", 0, 255], proto: ["str", 16, 16, "text"], rooms: ["int", 0, 4294967295], capacity: ["int", 0, 4294967295], draining: ["bool"] }],
  Outcome: ["obj", { seat: ["int", 0, 255], left: ["bool"], kills: ["int", 0, 65535], deaths: ["int", 0, 65535], assists: ["int", 0, 65535], cs: ["int", 0, 65535] }],
  MatchReport: ["obj", { server: ["ref", "ServerId"], match: ["ref", "Id"], winner: ["opt", ["int", 0, 1]], duration_s: ["int", 0, 65535], outcomes: ["list", 10, ["ref", "Outcome"]] }],
  FeedbackCategory: ["enum", ["bug", "balance", "feel", "idea"]],
  FeedbackMessage: ["str", 4, 400, "multiline"],
  FeedbackContact: ["str", 0, 80, "text"],
  FeedbackContext: ["str", 0, 160, "text"],
  SubmitFeedback: ["obj", { category: ["ref", "FeedbackCategory"], message: ["ref", "FeedbackMessage"], contact: ["opt", ["ref", "FeedbackContact"]], context: ["ref", "FeedbackContext"] }],
  FeedbackReceipt: ["obj", { id: ["ref", "Id"] }],
  Method: ["enum", ["GET", "POST", "DELETE"]],
  Auth: ["enum", ["none", "session", "verified", "fleet"]],
};

export const routes = {
  register: { method: "POST", path: "/v1/auth/register", auth: "none", req: "Register", res: "Empty" },
  login: { method: "POST", path: "/v1/auth/login", auth: "none", req: "Login", res: "Session" },
  logout: { method: "POST", path: "/v1/auth/logout", auth: "session", req: "Empty", res: "Empty" },
  resendVerify: { method: "POST", path: "/v1/auth/resend", auth: "session", req: "Empty", res: "Empty" },
  verifyEmail: { method: "POST", path: "/v1/auth/verify", auth: "none", req: "VerifyEmail", res: "Empty" },
  forgotPassword: { method: "POST", path: "/v1/auth/forgot", auth: "none", req: "ForgotPassword", res: "Empty" },
  resetPassword: { method: "POST", path: "/v1/auth/reset", auth: "none", req: "ResetPassword", res: "Empty" },
  me: { method: "GET", path: "/v1/me", auth: "session", req: "Empty", res: "Account" },
  friends: { method: "GET", path: "/v1/friends", auth: "session", req: "Empty", res: "Friends" },
  friendRequest: { method: "POST", path: "/v1/friends/request", auth: "verified", req: "FriendName", res: "Friend" },
  friendAccept: { method: "POST", path: "/v1/friends/accept", auth: "verified", req: "FriendTarget", res: "Friend" },
  friendRemove: { method: "POST", path: "/v1/friends/remove", auth: "session", req: "FriendTarget", res: "Empty" },
  friendBlock: { method: "POST", path: "/v1/friends/block", auth: "session", req: "FriendTarget", res: "Empty" },
  rooms: { method: "GET", path: "/v1/rooms", auth: "session", req: "Empty", res: "Rooms" },
  createRoom: { method: "POST", path: "/v1/rooms", auth: "verified", req: "CreateRoom", res: "Room" },
  joinRoom: { method: "POST", path: "/v1/rooms/join", auth: "verified", req: "JoinRoom", res: "Room" },
  takeSeat: { method: "POST", path: "/v1/rooms/seat", auth: "verified", req: "TakeSeat", res: "Room" },
  arrangeSeat: { method: "POST", path: "/v1/rooms/arrange", auth: "verified", req: "ArrangeSeat", res: "Room" },
  leaveRoom: { method: "POST", path: "/v1/rooms/leave", auth: "session", req: "Empty", res: "Empty" },
  startRoom: { method: "POST", path: "/v1/rooms/start", auth: "verified", req: "Empty", res: "Empty" },
  enqueue: { method: "POST", path: "/v1/queue", auth: "verified", req: "Empty", res: "Queue" },
  dequeue: { method: "DELETE", path: "/v1/queue", auth: "session", req: "Empty", res: "Empty" },
  leaveMatch: { method: "POST", path: "/v1/match/leave", auth: "session", req: "Empty", res: "Empty" },
  matches: { method: "GET", path: "/v1/matches", auth: "session", req: "Empty", res: "Matches" },
  leaderboard: { method: "GET", path: "/v1/leaderboard", auth: "none", req: "Empty", res: "Leaderboard" },
  heartbeat: { method: "POST", path: "/v1/fleet/heartbeat", auth: "fleet", req: "Heartbeat", res: "Empty" },
  report: { method: "POST", path: "/v1/fleet/report", auth: "fleet", req: "MatchReport", res: "Empty" },
  feedback: { method: "POST", path: "/v1/feedback", auth: "none", req: "SubmitFeedback", res: "FeedbackReceipt" },
} as const satisfies Record<string, RouteInfo>;

export interface Routes {
  register: { req: Register; res: Empty };
  login: { req: Login; res: Session };
  logout: { req: Empty; res: Empty };
  resendVerify: { req: Empty; res: Empty };
  verifyEmail: { req: VerifyEmail; res: Empty };
  forgotPassword: { req: ForgotPassword; res: Empty };
  resetPassword: { req: ResetPassword; res: Empty };
  me: { req: Empty; res: Account };
  friends: { req: Empty; res: Friends };
  friendRequest: { req: FriendName; res: Friend };
  friendAccept: { req: FriendTarget; res: Friend };
  friendRemove: { req: FriendTarget; res: Empty };
  friendBlock: { req: FriendTarget; res: Empty };
  rooms: { req: Empty; res: Rooms };
  createRoom: { req: CreateRoom; res: Room };
  joinRoom: { req: JoinRoom; res: Room };
  takeSeat: { req: TakeSeat; res: Room };
  arrangeSeat: { req: ArrangeSeat; res: Room };
  leaveRoom: { req: Empty; res: Empty };
  startRoom: { req: Empty; res: Empty };
  enqueue: { req: Empty; res: Queue };
  dequeue: { req: Empty; res: Empty };
  leaveMatch: { req: Empty; res: Empty };
  matches: { req: Empty; res: Matches };
  leaderboard: { req: Empty; res: Leaderboard };
  heartbeat: { req: Heartbeat; res: Empty };
  report: { req: MatchReport; res: Empty };
  feedback: { req: SubmitFeedback; res: FeedbackReceipt };
}

export const grantLayout = { bytes: 80, anySeat: 10, fields: [["match", 128], ["ident", 128], ["seat", 4], ["humans", 4], ["expires_ms", 64], ["key", 256], ["empty", 10]] } as const;
export const grantExample = "BwcHBwcHBwcHBwcHHnu3TX4exuXXjAKRkUDlioN-r1Gq1aM73Jl82Cb8EDm03okotVL0kgL-oP_BE9wgvEC6Q96tDAWS-PDwfqyW5lK96SiS1DffU9o1QOeDENoJaHOMfZIXZEVhDg0K7F6EAAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8";

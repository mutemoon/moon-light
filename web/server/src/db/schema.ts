import { sql } from "drizzle-orm";
import { check, index, integer, primaryKey, sqliteTable, text, uniqueIndex } from "drizzle-orm/sqlite-core";

export const emailPurposes = ["verify", "reset"] as const;
export const platforms = ["web", "client"] as const;
export const friendshipStates = ["pending", "accepted"] as const;
export const matchModes = ["custom", "ranked"] as const;
export const matchStates = ["running", "finished", "abandoned"] as const;
export const auditKinds = ["REGISTERED", "LOGGED_IN", "LOGIN_REJECTED", "EMAIL_VERIFIED", "PASSWORD_RESET"] as const;
export const feedbackCategories = ["bug", "balance", "feel", "idea"] as const;

export const accounts = sqliteTable(
  "accounts",
  {
    id: text("id").primaryKey(),
    created_at: integer("created_at").notNull(),
    name: text("name").notNull(),
    name_key: text("name_key").notNull(),
  },
  (t) => [uniqueIndex("idx_accounts_name_key").on(t.name_key)],
);

export const credentials = sqliteTable(
  "credentials",
  {
    account_id: text("account_id")
      .primaryKey()
      .references(() => accounts.id),
    email: text("email").notNull(),
    password_hash: text("password_hash").notNull(),
    verified_at: integer("verified_at"),
  },
  (t) => [uniqueIndex("idx_credentials_email").on(t.email)],
);

export const emailTokens = sqliteTable(
  "email_tokens",
  {
    token_hash: text("token_hash").primaryKey(),
    created_at: integer("created_at").notNull(),
    account_id: text("account_id")
      .notNull()
      .references(() => accounts.id),
    purpose: text("purpose", { enum: emailPurposes }).notNull(),
    expires_at: integer("expires_at").notNull(),
  },
  (t) => [index("idx_email_tokens_account").on(t.account_id, t.purpose), index("idx_email_tokens_expiry").on(t.expires_at)],
);

export const sessions = sqliteTable(
  "sessions",
  {
    token_hash: text("token_hash").primaryKey(),
    created_at: integer("created_at").notNull(),
    account_id: text("account_id")
      .notNull()
      .references(() => accounts.id),
    platform: text("platform", { enum: platforms }).notNull(),
    expires_at: integer("expires_at").notNull(),
  },
  (t) => [index("idx_sessions_account").on(t.account_id), index("idx_sessions_expiry").on(t.expires_at)],
);

export const friendships = sqliteTable(
  "friendships",
  {
    lo_id: text("lo_id")
      .notNull()
      .references(() => accounts.id),
    hi_id: text("hi_id")
      .notNull()
      .references(() => accounts.id),
    created_by: text("created_by").notNull(),
    created_at: integer("created_at").notNull(),
    state: text("state", { enum: friendshipStates }).notNull(),
  },
  (t) => [primaryKey({ columns: [t.lo_id, t.hi_id] }), index("idx_friendships_hi").on(t.hi_id), check("friendships_order", sql`${t.lo_id} < ${t.hi_id}`)],
);

export const blocks = sqliteTable(
  "blocks",
  {
    created_by: text("created_by")
      .notNull()
      .references(() => accounts.id),
    blocked_id: text("blocked_id")
      .notNull()
      .references(() => accounts.id),
    created_at: integer("created_at").notNull(),
  },
  (t) => [primaryKey({ columns: [t.created_by, t.blocked_id] })],
);

export const ratings = sqliteTable(
  "ratings",
  {
    account_id: text("account_id")
      .notNull()
      .references(() => accounts.id),
    season: integer("season").notNull(),
    points: integer("points").notNull(),
    wins: integer("wins").notNull(),
    losses: integer("losses").notNull(),
  },
  (t) => [primaryKey({ columns: [t.account_id, t.season] }), index("idx_ratings_board").on(t.season, t.points)],
);

export const matches = sqliteTable(
  "matches",
  {
    id: text("id").primaryKey(),
    created_at: integer("created_at").notNull(),
    mode: text("mode", { enum: matchModes }).notNull(),
    server: text("server").notNull(),
    state: text("state", { enum: matchStates }).notNull(),
    settled_by: text("settled_by"),
    winner: integer("winner"),
    duration_s: integer("duration_s").notNull(),
  },
  (t) => [index("idx_matches_server_state").on(t.server, t.state)],
);

export const matchPlayers = sqliteTable(
  "match_players",
  {
    match_id: text("match_id")
      .notNull()
      .references(() => matches.id),
    account_id: text("account_id")
      .notNull()
      .references(() => accounts.id),
    seat: integer("seat").notNull(),
    hero: text("hero").notNull(),
    left: integer("left", { mode: "boolean" }).notNull(),
    kills: integer("kills").notNull(),
    deaths: integer("deaths").notNull(),
    assists: integer("assists").notNull(),
    cs: integer("cs").notNull(),
    points_delta: integer("points_delta").notNull(),
  },
  (t) => [primaryKey({ columns: [t.match_id, t.account_id] }), uniqueIndex("idx_match_players_seat").on(t.match_id, t.seat), index("idx_match_players_account").on(t.account_id, t.match_id)],
);

export const ratingEvents = sqliteTable(
  "rating_events",
  {
    match_id: text("match_id")
      .notNull()
      .references(() => matches.id),
    account_id: text("account_id")
      .notNull()
      .references(() => accounts.id),
    created_at: integer("created_at").notNull(),
    season: integer("season").notNull(),
    delta: integer("delta").notNull(),
  },
  (t) => [primaryKey({ columns: [t.match_id, t.account_id] })],
);

export const auditEvents = sqliteTable(
  "audit_events",
  {
    id: text("id").primaryKey(),
    created_by: text("created_by"),
    created_at: integer("created_at").notNull(),
    kind: text("kind", { enum: auditKinds }).notNull(),
    ip: text("ip").notNull(),
  },
  (t) => [index("idx_audit_events_account").on(t.created_by, t.created_at), index("idx_audit_events_created").on(t.created_at)],
);

export const feedback = sqliteTable(
  "feedback",
  {
    id: text("id").primaryKey(),
    created_at: integer("created_at").notNull(),
    account_id: text("account_id").references(() => accounts.id),
    category: text("category", { enum: feedbackCategories }).notNull(),
    message: text("message").notNull(),
    contact: text("contact"),
    context: text("context").notNull(),
    ip: text("ip").notNull(),
  },
  (t) => [index("idx_feedback_created").on(t.created_at)],
);

export type AccountRow = typeof accounts.$inferSelect;
export type RatingRow = typeof ratings.$inferSelect;
export type MatchRow = typeof matches.$inferSelect;
export type MatchPlayerRow = typeof matchPlayers.$inferSelect;
export type FeedbackRow = typeof feedback.$inferSelect;

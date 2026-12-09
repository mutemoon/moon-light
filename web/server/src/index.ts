import { Hono } from "hono";
import type { ApiError } from "@moon/proto/gen";
import { forgotPassword, login, register, resendVerify, resetPassword, verifyEmail } from "./auth/service.ts";
import { authenticate, closeSession } from "./auth/session.ts";
import { feedback } from "./db/schema.ts";
import { type Env, fleetOf, hubOf, queueOf, roomOf } from "./env.ts";
import { acceptFriend, blockFriend, listFriends, removeFriend, requestFriend } from "./friends/service.ts";
import { history, settle } from "./match/settle.ts";
import { leaderboard, profileOf, standingsOf } from "./profile/service.ts";
import { newStanding } from "./rating/rating.ts";
import { type AppEnv, bind } from "./shared/contract.ts";
import { DomainError, domainErrorOf } from "./shared/errors.ts";
import { newRoomCode, uuidv7 } from "./shared/ids.ts";
import { enforce } from "./shared/limiter.ts";

const PER_ACCOUNT = { burst: 40, perMinute: 60 };
const FEEDBACK_LIMIT = { burst: 5, perMinute: 6 };

const app = new Hono<AppEnv>();

app.use("*", async (c, next) => {
  c.set("requestId", uuidv7());
  const start = Date.now();
  await next();
  c.header("x-request-id", c.get("requestId"));
  console.log(JSON.stringify({ id: c.get("requestId"), method: c.req.method, path: c.req.path, status: c.res.status, ms: Date.now() - start }));
});

app.onError((error, c) => {
  const domain = domainErrorOf(error);
  if (domain === null) console.error(JSON.stringify({ id: c.get("requestId"), error: error.message, stack: error.stack }));
  const known = domain ?? new DomainError("unavailable");
  const body: ApiError = { code: known.code, request_id: c.get("requestId"), retry_after_ms: known.retryAfterMs };
  return c.json(body, known.status);
});

app.notFound((c) => {
  const body: ApiError = { code: "not_found", request_id: c.get("requestId"), retry_after_ms: null };
  return c.json(body, 404);
});

app.get("/health", (c) => c.json({ status: "ok" }));

app.get("/v1/events", () => {
  throw new DomainError("bad_request");
});

const roomFor = (env: Env, account: string) => {
  const activity = hubOf(env, account).activity();
  if (activity?.kind !== "room") throw new DomainError("not_found");
  return roomOf(env, activity.code);
};

bind(app, "register", async (call, req) => {
  await register(call, req);
  return {};
});
bind(app, "login", login);
bind(app, "logout", async ({ c }) => {
  await closeSession(c);
  return {};
});
bind(app, "resendVerify", async (call) => {
  await resendVerify(call);
  return {};
});
bind(app, "verifyEmail", async (call, { token }) => {
  await verifyEmail(call, token);
  return {};
});
bind(app, "forgotPassword", async (call, { email }) => {
  await forgotPassword(call, email);
  return {};
});
bind(app, "resetPassword", async (call, req) => {
  await resetPassword(call, req);
  return {};
});
bind(app, "me", async ({ account }) => account);

bind(app, "friends", async ({ env, account }) => ({ friends: await listFriends(env, account.id) }));
bind(app, "friendRequest", async ({ env, account }, { name }) => {
  enforce(env, `friend:${account.id}`, PER_ACCOUNT);
  return requestFriend(env, account.id, name);
});
bind(app, "friendAccept", async ({ env, account }, { id }) => acceptFriend(env, account.id, id));
bind(app, "friendRemove", async ({ env, account }, { id }) => {
  removeFriend(env, account.id, id);
  return {};
});
bind(app, "friendBlock", async ({ env, account }, { id }) => {
  blockFriend(env, account.id, id);
  return {};
});

bind(app, "createRoom", async ({ env, account }, { name, password, hidden }) => {
  enforce(env, `room:${account.id}`, PER_ACCOUNT);
  const host = await profileOf(env, account.id);
  for (;;) {
    const code = newRoomCode();
    const room = await roomOf(env, code).create(code, name, password, hidden, host);
    if (room !== null) return room;
  }
});
bind(app, "rooms", async ({ env, account }) => {
  enforce(env, `rooms:${account.id}`, PER_ACCOUNT);
  return { rooms: queueOf(env).rooms() };
});
bind(app, "joinRoom", async ({ env, account }, { code, password }) => {
  enforce(env, `room:${account.id}`, PER_ACCOUNT);
  return roomOf(env, code).join(await profileOf(env, account.id), password);
});
bind(app, "takeSeat", async ({ env, account }, req) => roomFor(env, account.id).take(account.id, req));
bind(app, "arrangeSeat", async ({ env, account }, req) => roomFor(env, account.id).arrange(account.id, req));
bind(app, "leaveRoom", async ({ env, account }) => {
  await roomFor(env, account.id).leave(account.id);
  return {};
});
bind(app, "startRoom", async ({ env, account }) => {
  await roomFor(env, account.id).start(account.id);
  return {};
});

bind(app, "enqueue", async ({ env, account }) => {
  const standing = standingsOf(env, [account.id]).get(account.id) ?? newStanding();
  return queueOf(env).enter(account.id, standing.points);
});
bind(app, "dequeue", async ({ env, account }) => {
  await queueOf(env).leave(account.id);
  return {};
});
bind(app, "leaveMatch", async ({ env, account }) => {
  await hubOf(env, account.id).leaveMatch();
  return {};
});
bind(app, "matches", async ({ env, account }) => ({ matches: history(env, account.id) }));
bind(app, "leaderboard", async ({ env, ip }) => {
  enforce(env, `board:${ip}`, PER_ACCOUNT);
  return leaderboard(env);
});

bind(app, "heartbeat", async ({ env }, beat) => {
  fleetOf(env).heartbeat(beat);
  return {};
});
bind(app, "report", async ({ env }, report) => {
  await settle(env, report);
  return {};
});
bind(app, "feedback", async ({ c, env, ip }, req) => {
  enforce(env, `feedback:${ip}`, FEEDBACK_LIMIT);
  const actor = await authenticate(c);
  const id = uuidv7();
  const contact = req.contact !== null && req.contact.trim().length > 0 ? req.contact.trim() : null;
  env.db.insert(feedback).values({
    id,
    created_at: Date.now(),
    account_id: actor?.id ?? null,
    category: req.category,
    message: req.message,
    contact,
    context: req.context,
    ip,
  }).run();
  console.log(JSON.stringify({ event: "feedback", id, category: req.category, account: actor?.name ?? null, context: req.context }));
  return { id };
});

export default app;

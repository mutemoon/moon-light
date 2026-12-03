import path from "node:path";
import { fileURLToPath } from "node:url";
import { serve } from "@hono/node-server";
import { WebSocketServer } from "ws";
import { sweepExpired } from "./auth/service.ts";
import { authenticateHeaders } from "./auth/session.ts";
import { openSqliteDatabase, runSqlMigrations } from "./db/client.ts";
import { createRuntime, type Env, hubOf, stopRuntime } from "./env.ts";
import app from "./index.ts";

const DEFAULT_PORT = 8790;
const DEFAULT_HOST = "127.0.0.1";
const DEFAULT_FLEET_KEY = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f";
const SWEEP_INTERVAL_MS = 6 * 3600 * 1000;

const currentDir = path.dirname(fileURLToPath(import.meta.url));
const port = Number.parseInt(process.env["PORT"] ?? String(DEFAULT_PORT), 10);
const hostname = process.env["HOST"] ?? DEFAULT_HOST;
const databasePath = process.env["DATABASE_PATH"] ?? path.resolve(currentDir, "../.data/moba.sqlite");
const migrationsDir = process.env["MIGRATIONS_DIR"] ?? path.resolve(currentDir, "../migrations");

const { sqlite, db } = openSqliteDatabase(databasePath);
const migrationResult = runSqlMigrations(sqlite, migrationsDir);
if (migrationResult.applied.length > 0) {
  console.log(`[moba-server] Applied migrations: ${migrationResult.applied.join(", ")}`);
}

const mailMode = process.env["MAIL_MODE"] === "smtp" ? "smtp" : "log";
const env: Env = {
  db,
  runtime: createRuntime(),
  SITE_ORIGINS: process.env["SITE_ORIGINS"] ?? "http://localhost:5391",
  SITE_URL: process.env["SITE_URL"] ?? "http://localhost:5391",
  MAIL_MODE: mailMode,
  MAIL_HOST: process.env["MAIL_HOST"],
  MAIL_FROM: process.env["MAIL_FROM"],
  MAIL_PASSWORD: process.env["MAIL_PASSWORD"],
  RANKED_SIZE: process.env["RANKED_SIZE"] ?? "10",
  FLEET_KEY: process.env["FLEET_KEY"] ?? DEFAULT_FLEET_KEY,
};

const wss = new WebSocketServer({ noServer: true });
const rejectUpgrade = (socket: { write(chunk: string): boolean; destroy(): void }, status: string) => {
  socket.write(`HTTP/1.1 ${status}\r\nConnection: close\r\n\r\n`);
  socket.destroy();
};

const server = serve({ fetch: (request) => app.fetch(request, env), hostname, port }, (info) => {
  console.log(`[moba-server] Listening on http://${info.address}:${info.port}`);
});

server.on("upgrade", (req, socket, head) => {
  const pathname = new URL(req.url ?? "/", "http://localhost").pathname;
  if (pathname !== "/v1/events") {
    rejectUpgrade(socket, "404 Not Found");
    return;
  }
  const origin = req.headers.origin;
  if (origin !== undefined && !env.SITE_ORIGINS.split(",").includes(origin)) {
    rejectUpgrade(socket, "403 Forbidden");
    return;
  }
  void authenticateHeaders(env, req.headers.authorization, req.headers.cookie)
    .then((account) => {
      if (account === null) {
        rejectUpgrade(socket, "401 Unauthorized");
        return;
      }
      wss.handleUpgrade(req, socket, head, (ws) => {
        void hubOf(env, account.id).connect(account, ws);
      });
    })
    .catch(() => rejectUpgrade(socket, "500 Internal Server Error"));
});

const sweepTimer = setInterval(() => {
  sweepExpired(env);
}, SWEEP_INTERVAL_MS);
sweepTimer.unref();

const shutdown = () => {
  clearInterval(sweepTimer);
  stopRuntime(env.runtime);
  for (const client of wss.clients) client.close();
  wss.close();
  server.close(() => {
    sqlite.close();
    process.exit(0);
  });
};

process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);

import { type ChildProcess, execFileSync, spawn } from "node:child_process";
import { createHmac } from "node:crypto";
import { mkdtempSync, rmSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { Account, Push, Routes } from "@moon/proto/gen";
import { routes, schemas } from "@moon/proto/gen";
import { call, check } from "@moon/proto/runtime";

const ROOT = join(import.meta.dirname, "..");
const WRANGLER = join(ROOT, "node_modules/.bin/wrangler");
const FLEET_KEY = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f";
const START_TIMEOUT_MS = 60_000;
const WAIT_MS = 20_000;

let ip = 0;
const plainFetch = globalThis.fetch;
globalThis.fetch = (input, init) => {
  const headers = new Headers(init?.headers);
  headers.set("x-real-ip", `10.0.0.${ip}`);
  return plainFetch(input, { ...init, headers });
};

export const PASSWORD = "correct horse battery";

const sleep = (ms: number) => new Promise((done) => setTimeout(done, ms));

async function freePort(): Promise<number> {
  return new Promise((resolve, reject) => {
    const probe = createServer().listen(0, "127.0.0.1", () => {
      const address = probe.address();
      if (address === null || typeof address === "string") return reject(new Error("port"));
      probe.close(() => resolve(address.port));
    });
  });
}

export async function until<T>(what: string, get: () => T | undefined | null | false | Promise<T | undefined | null | false>, ms = WAIT_MS): Promise<T> {
  for (const end = Date.now() + ms; Date.now() < end; await sleep(25)) {
    const value = await get();
    if (value) return value;
  }
  throw new Error(`timed out: ${what}`);
}

export class Server {
  readonly base: string;
  output = "";
  private readonly child: ChildProcess;
  private readonly dir: string;

  private constructor(base: string, dir: string, child: ChildProcess) {
    this.base = base;
    this.dir = dir;
    this.child = child;
    const collect = (chunk: Buffer) => {
      this.output += chunk.toString();
    };
    child.stdout?.on("data", collect);
    child.stderr?.on("data", collect);
  }

  static async start(vars: Record<string, string> = {}): Promise<Server> {
    const dir = mkdtempSync(join(tmpdir(), "moon-server-"));
    const options = { cwd: ROOT, env: { ...process.env, CI: "1", WRANGLER_SEND_METRICS: "false" } };
    execFileSync(WRANGLER, ["d1", "migrations", "apply", "DB", "--local", "--persist-to", dir], { ...options, stdio: "pipe" });
    const port = await freePort();
    const flags = Object.entries(vars).flatMap(([k, v]) => ["--var", `${k}:${v}`]);
    const child = spawn(WRANGLER, ["dev", "--port", String(port), "--inspector-port", "0", "--persist-to", dir, "--show-interactive-dev-session=false", ...flags], { ...options, detached: true });
    const server = new Server(`http://127.0.0.1:${port}`, dir, child);
    await until("wrangler dev", () => fetch(`${server.base}/health`).then((r) => r.ok).catch(() => false), START_TIMEOUT_MS).catch((e) => {
      throw new Error(`${e}\n${server.output}`);
    });
    return server;
  }

  stop(): void {
    if (this.child.pid !== undefined) process.kill(-this.child.pid, "SIGKILL");
    rmSync(this.dir, { recursive: true, force: true });
  }

  async mailTo(email: string, page: string): Promise<string> {
    const pattern = new RegExp(`"to":"${email}"[^\\n]*/${page}#([A-Za-z0-9_-]{43})`, "g");
    const found = await until(`mail to ${email}`, () => [...this.output.matchAll(pattern)].at(-1));
    return found[1] ?? "";
  }

  async fleet<K extends "heartbeat" | "report">(name: K, body: Routes[K]["req"], key = FLEET_KEY): Promise<number> {
    const text = JSON.stringify(body);
    const time = String(Date.now());
    const signature = createHmac("sha256", Buffer.from(key, "hex")).update(`${time}.${text}`).digest("hex");
    const headers = { "content-type": "application/json", "x-moon-time": time, "x-moon-sig": signature };
    return (await fetch(this.base + routes[name].path, { method: "POST", headers, body: text })).status;
  }

  heartbeat(server = "test", port = 27700): Promise<number> {
    return this.fleet("heartbeat", { server, host: "127.0.0.1", port, workers: 1, proto: "0".repeat(16), rooms: 0, capacity: 10, draining: false });
  }

  async player(name: string): Promise<Player> {
    const email = `${name.toLowerCase()}@example.com`;
    ip += 1;
    await call(this.base, "register", { email, password: PASSWORD, name });
    await call(this.base, "verifyEmail", { token: await this.mailTo(email, "verify") });
    const session = await call(this.base, "login", { email, password: PASSWORD, platform: "client" });
    if (session.token === null) throw new Error("no token");
    return new Player(this, email, session.account, session.token);
  }
}

type PushData = { [P in Push as P["type"]]: P["data"] };

export class Player {
  readonly pushes: Push[] = [];
  readonly email: string;
  readonly account: Account;
  readonly token: string;
  private readonly server: Server;
  private socket: WebSocket | null = null;

  constructor(server: Server, email: string, account: Account, token: string) {
    this.server = server;
    this.email = email;
    this.account = account;
    this.token = token;
  }

  call<K extends keyof Routes>(name: K, req: Routes[K]["req"]): Promise<Routes[K]["res"]> {
    return call(this.server.base, name, req, this.token);
  }

  async connect(): Promise<void> {
    const options = { headers: { authorization: `Bearer ${this.token}` } };
    const socket = new WebSocket(`${this.server.base.replace("http", "ws")}/v1/events`, options as never);
    socket.onmessage = ({ data }) => {
      const message: unknown = JSON.parse(String(data));
      const bad = check(["ref", "Push"], message);
      if (bad !== null) throw new Error(`push ${bad}: ${data}`);
      this.pushes.push(message as Push);
    };
    this.socket = socket;
    await this.next("hello");
  }

  disconnect(): void {
    this.socket?.close();
  }

  async next<T extends keyof PushData>(type: T, accept: (data: PushData[T]) => boolean = () => true): Promise<PushData[T]> {
    const wanted = (p: Push) => p.type === type && accept(p.data as PushData[T]);
    const found = await until(`${this.account.name} ${type}`, () => {
      const at = this.pushes.findIndex(wanted);
      return at < 0 ? null : this.pushes.splice(at, 1);
    });
    return found[0]?.data as PushData[T];
  }
}

export const refused = (code: string) => (error: unknown) =>
  typeof error === "object" && error !== null && "error" in error && (error.error as { code: string } | null)?.code === code;

if (schemas["Push"] === undefined) throw new Error("schemas");

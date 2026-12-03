import { timingSafeEqual } from "node:crypto";
import { readFileSync } from "node:fs";

const argon2 = new WebAssembly.Module(readFileSync(new URL("./argon2.wasm", import.meta.url)));

interface Argon2 {
  memory: WebAssembly.Memory;
  inPtr(): number;
  saltPtr(): number;
  outPtr(): number;
  hash(length: number): number;
}

const SCHEME = "argon2id-19456-2-1";
const HASH_BYTES = 32;
const SALT_BYTES = 16;

function isArgon2(exports: WebAssembly.Exports | Argon2): exports is Argon2 {
  return "hash" in exports && "memory" in exports;
}

function derive(password: string, salt: Uint8Array): Uint8Array {
  const { exports } = new WebAssembly.Instance(argon2, {});
  if (!isArgon2(exports)) throw new Error("argon2.wasm");
  const bytes = new TextEncoder().encode(password);
  const memory = new Uint8Array(exports.memory.buffer);
  memory.set(bytes, exports.inPtr());
  memory.set(salt, exports.saltPtr());
  if (exports.hash(bytes.length) !== 1) throw new Error("argon2 failed");
  return new Uint8Array(exports.memory.buffer).slice(exports.outPtr(), exports.outPtr() + HASH_BYTES);
}

const encode = (bytes: Uint8Array) => Buffer.from(bytes).toString("base64");
const decode = (text: string) => new Uint8Array(Buffer.from(text, "base64"));

export function hashPassword(password: string): string {
  const salt = crypto.getRandomValues(new Uint8Array(SALT_BYTES));
  return [SCHEME, encode(salt), encode(derive(password, salt))].join("$");
}

export function verifyPassword(password: string, stored: string): boolean {
  const [scheme, salt, hash] = stored.split("$");
  if (scheme !== SCHEME || salt === undefined || hash === undefined) return false;
  const expected = decode(hash);
  const actual = derive(password, decode(salt));
  return actual.byteLength === expected.byteLength && timingSafeEqual(actual, expected);
}

export const DECOY_HASH = `${SCHEME}$${encode(new Uint8Array(SALT_BYTES))}$${encode(new Uint8Array(HASH_BYTES))}`;

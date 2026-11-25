import { grantLayout } from "./gen.ts";

export interface Grant {
  match: string;
  ident: string;
  seat: number;
  humans: number;
  expires_ms: number;
  key: Uint8Array;
  empty: number;
}

const LABEL = new TextEncoder().encode("moon-grant-1");

function uuidBytes(id: string): Uint8Array {
  return Uint8Array.from(id.replaceAll("-", "").match(/../g) ?? [], (h) => Number.parseInt(h, 16));
}

function pack(grant: Grant): Uint8Array<ArrayBuffer> {
  const out = new Uint8Array(grantLayout.bytes);
  let bit = 0;
  const put = (value: bigint, width: number) => {
    for (let i = 0; i < width; i++, bit++) {
      if ((value >> BigInt(i)) & 1n) out[bit >> 3] = (out[bit >> 3] ?? 0) | (1 << (bit & 7));
    }
  };
  const values: { [field: string]: number | Uint8Array } = { ...grant, match: uuidBytes(grant.match), ident: uuidBytes(grant.ident) };
  for (const [name, width] of grantLayout.fields) {
    const value = values[name];
    if (value instanceof Uint8Array) {
      if (value.length * 8 !== width) throw new Error(`grant.${name}`);
      for (const byte of value) put(BigInt(byte), 8);
    } else if (value !== undefined) put(BigInt(value), width);
  }
  return out;
}

function base64url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

export async function sealTicket(serverKey: Uint8Array<ArrayBuffer>, grant: Grant, nonce: Uint8Array<ArrayBuffer>): Promise<string> {
  const key = await crypto.subtle.importKey("raw", serverKey, "AES-GCM", false, ["encrypt"]);
  const sealed = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv: nonce, additionalData: LABEL }, key, pack(grant)));
  return base64url(Uint8Array.from([...nonce, ...sealed, ...grant.key]));
}

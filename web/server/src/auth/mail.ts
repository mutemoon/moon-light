import type { Env } from "../env.ts";
import { sha256, toHex, uuidv7 } from "../shared/ids.ts";

export interface Mail {
  to: string;
  subject: string;
  text: string;
}

const ENDPOINT = "dm.aliyuncs.com";
const VERSION = "2015-11-23";
const ACTION = "SingleSendMail";
const ALGORITHM = "ACS3-HMAC-SHA256";

const required = (value: string | undefined, name: string): string => {
  if (value === undefined) throw new Error(`${name} is not set`);
  return value;
};

const percent = (text: string) => encodeURIComponent(text).replace(/[!'()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`);

async function hmac(secret: string, text: string): Promise<string> {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return toHex(new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(text))));
}

async function sendAliyun(env: Env, mail: Mail): Promise<void> {
  const query = Object.entries({
    AccountName: required(env.MAIL_FROM, "MAIL_FROM"),
    AddressType: "1",
    ReplyToAddress: "false",
    Subject: mail.subject,
    TextBody: mail.text,
    ToAddress: mail.to,
  })
    .map(([k, v]) => `${percent(k)}=${percent(v)}`)
    .sort()
    .join("&");
  const bodyHash = await sha256("");
  const headers: Record<string, string> = {
    host: ENDPOINT,
    "x-acs-action": ACTION,
    "x-acs-content-sha256": bodyHash,
    "x-acs-date": new Date().toISOString().replace(/\.\d+Z$/, "Z"),
    "x-acs-signature-nonce": uuidv7(),
    "x-acs-version": VERSION,
  };
  const names = Object.keys(headers).sort();
  const canonical = ["POST", "/", query, ...names.map((n) => `${n}:${headers[n]}`), "", names.join(";"), bodyHash].join("\n");
  const signature = await hmac(required(env.ALIBABA_CLOUD_ACCESS_KEY_SECRET, "ALIBABA_CLOUD_ACCESS_KEY_SECRET"), `${ALGORITHM}\n${await sha256(canonical)}`);
  const id = required(env.ALIBABA_CLOUD_ACCESS_KEY_ID, "ALIBABA_CLOUD_ACCESS_KEY_ID");
  const res = await fetch(`https://${ENDPOINT}/?${query}`, {
    method: "POST",
    headers: { ...headers, authorization: `${ALGORITHM} Credential=${id},SignedHeaders=${names.join(";")},Signature=${signature}` },
  });
  if (!res.ok) throw new Error(`mail: HTTP ${res.status} ${await res.text()}`);
}

export async function sendMail(env: Env, mail: Mail): Promise<void> {
  if (env.MAIL_MODE === "aliyun") return sendAliyun(env, mail);
  console.log(JSON.stringify({ mail }));
}

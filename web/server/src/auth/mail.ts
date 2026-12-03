import { connect as tlsConnect, type TLSSocket } from "node:tls";
import type { Env } from "../env.ts";

export interface Mail {
  to: string;
  subject: string;
  text: string;
}

const CRLF = "\r\n";
const LINE = 76;
const CLIENT_NAME = "moon-server";

const required = (value: string | undefined, name: string): string => {
  if (value === undefined || value === "") throw new Error(`${name} is not set`);
  return value;
};

const base64 = (text: string) => Buffer.from(text, "utf8").toString("base64");
const wrapped = (text: string) => base64(text).replace(new RegExp(`.{${LINE}}`, "g"), `$&${CRLF}`);

export function compose(from: string, mail: Mail, date: Date): string {
  if (/[\r\n<>]/.test(mail.to)) throw new Error("address");
  return [
    `From: =?utf-8?B?${base64("月境")}?= <${from}>`,
    `To: <${mail.to}>`,
    `Subject: =?utf-8?B?${base64(mail.subject)}?=`,
    `Date: ${date.toUTCString().replace("GMT", "+0000")}`,
    "MIME-Version: 1.0",
    "Content-Type: text/plain; charset=utf-8",
    "Content-Transfer-Encoding: base64",
    "",
    wrapped(mail.text),
    "",
  ].join(CRLF);
}

function connectTls(host: string, port: number): Promise<TLSSocket> {
  return new Promise((resolve, reject) => {
    const socket = tlsConnect({ host, port, servername: host });
    const onError = (error: Error) => reject(error);
    socket.once("error", onError);
    socket.once("secureConnect", () => {
      socket.off("error", onError);
      resolve(socket);
    });
  });
}

function writeAll(socket: TLSSocket, text: string): Promise<void> {
  return new Promise((resolve, reject) => {
    socket.write(text, "utf8", (error) => (error ? reject(error) : resolve()));
  });
}

async function sendSmtp(env: Env, mail: Mail): Promise<void> {
  const from = required(env.MAIL_FROM, "MAIL_FROM");
  const host = required(env.MAIL_HOST, "MAIL_HOST");
  const socket = await connectTls(host, 465);
  socket.setEncoding("utf8");
  const iterator = socket[Symbol.asyncIterator]();
  let pending = "";

  const reply = async (): Promise<string> => {
    for (;;) {
      const done = /^(?:\d{3}-.*\r\n)*(\d{3}) .*\r\n/.exec(pending);
      if (done?.[1] !== undefined) {
        pending = pending.slice(done[0].length);
        return done[1];
      }
      const chunk = await iterator.next();
      if (chunk.done) throw new Error("mail: connection closed");
      pending += String(chunk.value);
    }
  };

  const step = async (line: string | null, expect: string, name: string) => {
    if (line !== null) await writeAll(socket, line + CRLF);
    const code = await reply();
    if (code !== expect) throw new Error(`mail: ${name} answered ${code}`);
  };

  try {
    await step(null, "220", "greeting");
    await step(`EHLO ${CLIENT_NAME}`, "250", "EHLO");
    await step("AUTH LOGIN", "334", "AUTH");
    await step(base64(from), "334", "user");
    await step(base64(required(env.MAIL_PASSWORD, "MAIL_PASSWORD")), "235", "password");
    await step(`MAIL FROM:<${from}>`, "250", "MAIL");
    await step(`RCPT TO:<${mail.to}>`, "250", "RCPT");
    await step("DATA", "354", "DATA");
    await step(`${compose(from, mail, new Date())}${CRLF}.`, "250", "body");
    await writeAll(socket, `QUIT${CRLF}`);
  } finally {
    socket.destroy();
  }
}

export async function sendMail(env: Env, mail: Mail): Promise<void> {
  if (env.MAIL_MODE === "smtp") return sendSmtp(env, mail);
  console.log(JSON.stringify({ mail }));
}

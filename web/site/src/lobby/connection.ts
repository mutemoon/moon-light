import { useEffect, useReducer, useState } from "react";
import type { Push } from "@moon/proto/gen";
import { check } from "@moon/proto/runtime";
import { type Lobby, reduce } from "./state.ts";

const RETRY_MS = [500, 1000, 2000, 4000, 8000] as const;

function isPush(value: unknown): value is Push {
  return check(["ref", "Push"], value) === null;
}

export type Connection = "connecting" | "open" | "lost";

export function useLobby(): { lobby: Lobby | null; connection: Connection } {
  const [lobby, dispatch] = useReducer(reduce, null);
  const [connection, setConnection] = useState<Connection>("connecting");
  useEffect(() => {
    let socket: WebSocket;
    let timer: ReturnType<typeof setTimeout>;
    let tries = 0;
    let done = false;
    const open = () => {
      socket = new WebSocket(`${location.protocol === "https:" ? "wss" : "ws"}://${location.host}/v1/events`);
      socket.onmessage = ({ data }) => {
        const message: unknown = JSON.parse(String(data));
        if (!isPush(message)) throw new Error(`unexpected push ${String(data)}`);
        tries = 0;
        setConnection("open");
        dispatch(message);
      };
      socket.onclose = () => {
        if (done) return;
        setConnection("lost");
        timer = setTimeout(open, RETRY_MS[Math.min(tries, RETRY_MS.length - 1)]);
        tries += 1;
      };
    };
    open();
    return () => {
      done = true;
      clearTimeout(timer);
      socket.close();
    };
  }, []);
  return { lobby, connection };
}

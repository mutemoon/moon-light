import { type FormEvent, useEffect, useState } from "react";
import type { Account, Friend, Match, MatchReady, Presence, Queue, Room, RoomSeat } from "@moon/proto/gen";
import { api, explain, useAction } from "../api.ts";
import { heroes } from "../game.ts";
import { useLobby } from "../lobby/connection.ts";
import type { Lobby } from "../lobby/state.ts";
import { link } from "../router.ts";
import { rankText } from "./ranks.tsx";

const PRESENCE: Record<Presence, string> = { offline: "离线", online: "在线", in_room: "在房间", in_queue: "排队中", in_match: "对局中" };
const TEAMS = ["蓝方", "红方"] as const;

const field = (form: FormData, name: string) => String(form.get(name) ?? "").trim();
const optional = (text: string) => (text === "" ? null : text);

export function LobbyPage() {
  const [account, setAccount] = useState<Account | null | undefined>(undefined);
  useEffect(() => {
    api("me", {}).then(setAccount, () => setAccount(null));
  }, []);
  if (account === undefined) return <p className="empty">正在进入</p>;
  if (account === null)
    return (
      <section className="panel narrow">
        <h1>先登录</h1>
        <a className="button" {...link("/login")}>
          登录
        </a>
        <p className="foot">
          <a {...link("/register")}>注册账号</a>
        </p>
      </section>
    );
  return <Connected />;
}

function Connected() {
  const { lobby, connection } = useLobby();
  const { busy, error, run } = useAction();
  if (lobby === null) return <p className="empty">{connection === "lost" ? "连不上大厅，正在重试" : "正在进入"}</p>;
  const act: Act = { busy, run };
  return (
    <div className="lobby">
      {connection === "lost" && <p className="notice">连接断了，正在重连</p>}
      {!lobby.account.email_verified && <Unverified act={act} />}
      {error !== null && (
        <p className="bad" role="alert">
          {error}
        </p>
      )}
      <div className="columns">
        <div>
          <Stage lobby={lobby} act={act} />
          {lobby.lastMatch !== null && <Result match={lobby.lastMatch} me={lobby.account.id} />}
        </div>
        <aside>
          <Me lobby={lobby} act={act} />
          <Friends friends={lobby.friends} act={act} />
        </aside>
      </div>
    </div>
  );
}

interface Act {
  busy: boolean;
  run: (work: () => Promise<unknown>) => void;
}

function Unverified({ act }: { act: Act }) {
  return (
    <p className="notice">
      邮箱还没验证，验证后才能加好友和开局。
      <button type="button" className="link" disabled={act.busy} onClick={() => act.run(() => api("resendVerify", {}))}>
        重新寄一封
      </button>
    </p>
  );
}

function Stage({ lobby, act }: { lobby: Lobby; act: Act }) {
  if (lobby.match !== null) return <Ready ready={lobby.match} />;
  if (lobby.room !== null) return <RoomPanel room={lobby.room} me={lobby.account.id} act={act} />;
  if (lobby.queue !== null) return <Waiting queue={lobby.queue} act={act} />;
  return <Choose act={act} />;
}

function Ready({ ready }: { ready: MatchReady }) {
  const [copied, setCopied] = useState(false);
  const copy = () => navigator.clipboard.writeText(ready.invite).then(() => setCopied(true));
  return (
    <section className="panel ready">
      <h2>对局已就绪</h2>
      <p>复制入场券，回到游戏按 J。入场券只属于你，不要给别人。</p>
      <button type="button" className="button" onClick={copy}>
        {copied ? "已复制，回游戏按 J" : "复制入场券"}
      </button>
    </section>
  );
}

function Waiting({ queue, act }: { queue: Queue; act: Act }) {
  const [now, setNow] = useState(Date.now());
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(timer);
  }, []);
  const seconds = Math.max(0, Math.floor((now - queue.since) / 1000));
  return (
    <section className="panel">
      <h2>正在找对手</h2>
      <p className="clock">
        {Math.floor(seconds / 60)}:{String(seconds % 60).padStart(2, "0")}
      </p>
      <p>你进队时有 {queue.waiting} 人在等。</p>
      <button type="button" className="button quiet" disabled={act.busy} onClick={() => act.run(() => api("dequeue", {}))}>
        不等了
      </button>
    </section>
  );
}

function Choose({ act }: { act: Act }) {
  const create = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    act.run(() => api("createRoom", { name: field(form, "name"), password: optional(field(form, "password")) }));
  };
  const join = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    act.run(() => api("joinRoom", { code: field(form, "code").toUpperCase(), password: optional(field(form, "password")) }));
  };
  return (
    <section className="panel">
      <h2>排位</h2>
      <p>十名玩家，按分数配成两队。</p>
      <button type="button" className="button" disabled={act.busy} onClick={() => act.run(() => api("enqueue", {}))}>
        开始排队
      </button>
      <h2>自定义房间</h2>
      <p>空座由机器人补上。</p>
      <form className="row" onSubmit={create}>
        <input name="name" aria-label="房间名" placeholder="房间名" maxLength={24} required />
        <input name="password" aria-label="房间密码" placeholder="密码，可不填" maxLength={32} />
        <button type="submit" className="button" disabled={act.busy}>
          开房间
        </button>
      </form>
      <form className="row" onSubmit={join}>
        <input name="code" aria-label="房间码" placeholder="6 位房间码" maxLength={6} required />
        <input name="password" aria-label="房间密码" placeholder="密码，没有就不填" maxLength={32} />
        <button type="submit" className="button quiet" disabled={act.busy}>
          加入
        </button>
      </form>
    </section>
  );
}

function RoomPanel({ room, me, act }: { room: Room; me: string; act: Act }) {
  const mine = room.seats.find((s) => s.profile?.id === me);
  const hosting = room.host === me;
  const waiting = room.seats.filter((s) => s.profile !== null && s.profile.id !== room.host && !s.ready).length;
  const ready = () => mine !== undefined && act.run(() => api("takeSeat", { team: mine.team, slot: mine.slot, hero: mine.hero, ready: !mine.ready }));
  return (
    <section className="panel">
      <h2>
        {room.name}
        <small>
          房间码 <b className="code">{room.code}</b>
          {room.locked && "，有密码"}
        </small>
      </h2>
      <div className="teams">
        {TEAMS.map((name, team) => (
          <div key={name}>
            <h3>{name}</h3>
            <ol>
              {room.seats
                .filter((s) => s.team === team)
                .map((seat) => (
                  <Seat key={seat.slot} seat={seat} host={room.host} hosting={hosting} me={me} act={act} />
                ))}
            </ol>
          </div>
        ))}
      </div>
      <div className="row">
        {hosting ? (
          <button type="button" className="button" disabled={act.busy || waiting > 0} onClick={() => act.run(() => api("startRoom", {}))}>
            {waiting > 0 ? `还有 ${waiting} 人没准备` : "开始"}
          </button>
        ) : (
          <button type="button" className="button" disabled={act.busy} onClick={ready}>
            {mine?.ready ? "取消准备" : "准备"}
          </button>
        )}
        <button type="button" className="button quiet" disabled={act.busy} onClick={() => act.run(() => api("leaveRoom", {}))}>
          离开
        </button>
      </div>
    </section>
  );
}

function Seat({ seat, host, hosting, me, act }: { seat: RoomSeat; host: string; hosting: boolean; me: string; act: Act }) {
  const { team, slot } = seat;
  const sit = () => act.run(() => api("takeSeat", { team, slot, hero: "warden", ready: false }));
  const clear = () => act.run(() => api("arrangeSeat", { team, slot, kind: "open" }));
  if (seat.profile === null)
    return (
      <li className="seat">
        <span className="dim">{seat.kind === "open" ? "空座" : "机器人"}</span>
        {seat.kind === "open" && (
          <button type="button" className="link" disabled={act.busy} onClick={sit}>
            坐这里
          </button>
        )}
      </li>
    );
  return (
    <li className="seat">
      <span>
        {seat.profile.name}
        <small>
          {heroes[seat.hero].name}
          {seat.profile.id === host ? "，房主" : seat.ready ? "，已准备" : ""}
        </small>
      </span>
      {hosting && seat.profile.id !== me && (
        <button type="button" className="link" disabled={act.busy} onClick={clear}>
          请出
        </button>
      )}
    </li>
  );
}

function Result({ match, me }: { match: Match; me: string }) {
  const mine = match.players.find((p) => p.profile.id === me);
  const won = mine !== undefined && mine.team === match.winner;
  const title = match.state === "abandoned" ? "对局中止，不计分" : won ? "胜利" : "落败";
  return (
    <section className="panel">
      <h2>
        {title}
        {match.mode === "ranked" && mine !== undefined && match.state === "finished" && (
          <small>
            {mine.points_delta > 0 ? "+" : ""}
            {mine.points_delta} 分
          </small>
        )}
      </h2>
      <table>
        <tbody>
          {match.players.map((p) => (
            <tr key={p.profile.id}>
              <td>{TEAMS[p.team]}</td>
              <td>{p.profile.name}</td>
              <td>
                {p.kills} / {p.deaths} / {p.assists}
              </td>
              <td>补刀 {p.cs}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </section>
  );
}

function Me({ lobby, act }: { lobby: Lobby; act: Act }) {
  const leave = () =>
    act.run(async () => {
      await api("logout", {});
      location.assign("/");
    });
  return (
    <section className="me">
      <b>{lobby.account.name}</b>
      <span className="dim">{rankText(lobby.rank)}</span>
      <button type="button" className="link" onClick={leave}>
        退出
      </button>
    </section>
  );
}

const ORDER: Record<Friend["state"], number> = { incoming: 0, accepted: 1, outgoing: 2, blocked: 3 };
const byUse = (a: Friend, b: Friend) =>
  ORDER[a.state] - ORDER[b.state] || Number(a.profile.presence === "offline") - Number(b.profile.presence === "offline") || a.profile.name.localeCompare(b.profile.name);

function Friends({ friends, act }: { friends: Friend[]; act: Act }) {
  const [error, setError] = useState<string | null>(null);
  const add = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = event.currentTarget;
    setError(null);
    api("friendRequest", { name: field(new FormData(form), "name") }).then(
      () => form.reset(),
      (e: unknown) => setError(explain(e)),
    );
  };
  return (
    <section className="friends">
      <h2>好友</h2>
      <form className="row" onSubmit={add}>
        <input name="name" aria-label="好友名字" placeholder="对方的名字" maxLength={16} required />
        <button type="submit" className="button quiet">
          加
        </button>
      </form>
      {error !== null && (
        <p className="bad" role="alert">
          {error}
        </p>
      )}
      {friends.length === 0 && <p className="dim">还没有好友。</p>}
      <ul>
        {[...friends].sort(byUse).map(({ profile, state }) => (
          <li key={profile.id} className={profile.presence === "offline" ? "seat away" : "seat"}>
            <span>
              {profile.name}
              <small>{state === "accepted" ? PRESENCE[profile.presence] : state === "incoming" ? "想加你" : "等对方同意"}</small>
            </span>
            {state === "incoming" && (
              <button type="button" className="link" disabled={act.busy} onClick={() => act.run(() => api("friendAccept", { id: profile.id }))}>
                同意
              </button>
            )}
            <button type="button" className="link" disabled={act.busy} onClick={() => act.run(() => api("friendRemove", { id: profile.id }))}>
              {state === "incoming" ? "不要" : "删"}
            </button>
          </li>
        ))}
      </ul>
    </section>
  );
}

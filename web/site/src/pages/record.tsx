import { useEffect, useState } from "react";
import type { Account, Match } from "@moon/proto/gen";
import { api, useAction } from "../api.ts";
import { link } from "../router.ts";

const TEAMS = ["蓝方", "红方"] as const;

interface Mine {
  account: Account;
  matches: Match[];
}

export function Record() {
  const [mine, setMine] = useState<Mine | null | undefined>(undefined);
  useEffect(() => {
    Promise.all([api("me", {}), api("matches", {})]).then(
      ([account, { matches }]) => setMine({ account, matches }),
      () => setMine(null),
    );
  }, []);
  if (mine === undefined) return <p className="empty">正在取战绩</p>;
  if (mine === null)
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
  return <Matches {...mine} />;
}

function Matches({ account, matches }: Mine) {
  const { busy, error, run } = useAction();
  const leave = () =>
    run(async () => {
      await api("logout", {});
      location.assign(import.meta.env.BASE_URL);
    });
  return (
    <section className="panel">
      <h1>{account.name}</h1>
      {!account.email_verified && (
        <p className="notice">
          邮箱还没验证，验证后才能在游戏里加好友和开局。
          <button type="button" className="link" disabled={busy} onClick={() => run(() => api("resendVerify", {}))}>
            重新寄一封
          </button>
        </p>
      )}
      {error !== null && (
        <p className="bad" role="alert">
          {error}
        </p>
      )}
      {matches.length === 0 && <p className="dim">还没有对局。打开游戏，从大厅开始。</p>}
      {matches.length > 0 && (
        <table>
          <thead>
            <tr>
              <th>时间</th>
              <th>模式</th>
              <th>结果</th>
              <th>击杀、阵亡、助攻</th>
              <th>补刀</th>
              <th>分</th>
            </tr>
          </thead>
          <tbody>
            {matches.map((m) => (
              <Row key={m.id} match={m} me={account.id} />
            ))}
          </tbody>
        </table>
      )}
      <p>
        <button type="button" className="link" onClick={leave}>
          退出登录
        </button>
      </p>
    </section>
  );
}

function Row({ match, me }: { match: Match; me: string }) {
  const mine = match.players.find((p) => p.profile.id === me);
  if (mine === undefined) return null;
  const result = match.state === "running" ? "进行中" : match.state === "abandoned" ? "中止" : mine.team === match.winner ? "胜" : "负";
  return (
    <tr>
      <td>{new Date(match.started_at).toLocaleString("zh-CN")}</td>
      <td>{match.mode === "ranked" ? "排位" : "自定义"}</td>
      <td>
        {TEAMS[mine.team]} {result}
      </td>
      <td>
        {mine.kills} / {mine.deaths} / {mine.assists}
      </td>
      <td>{mine.cs}</td>
      <td>{match.mode === "ranked" ? mine.points_delta : ""}</td>
    </tr>
  );
}

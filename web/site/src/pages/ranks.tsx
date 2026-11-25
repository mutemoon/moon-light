import { useEffect, useState } from "react";
import type { Leaderboard, Rank, Tier } from "@moon/proto/gen";
import { api, explain } from "../api.ts";

const TIER: Record<Tier, string> = { clay: "陶", biscuit: "坯", glaze: "釉", kiln: "窑", crackle: "裂", kintsugi: "金缮", moon: "月" };

export const rankText = (rank: Rank) => (rank.placements_left > 0 ? `定级还差 ${rank.placements_left} 局` : `${TIER[rank.tier]} ${rank.division}`);

export function Ranks() {
  const [board, setBoard] = useState<Leaderboard | null>(null);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    api("leaderboard", {}).then(setBoard, (e: unknown) => setError(explain(e)));
  }, []);
  if (error !== null) return <p className="empty">{error}</p>;
  if (board === null) return <p className="empty">正在取排行</p>;
  if (board.standings.length === 0) return <p className="empty">第 {board.season} 赛季还没有人打过排位。</p>;
  return (
    <section className="panel">
      <h1>第 {board.season} 赛季</h1>
      <table>
        <thead>
          <tr>
            <th>名次</th>
            <th>玩家</th>
            <th>段位</th>
            <th>分</th>
            <th>胜负</th>
          </tr>
        </thead>
        <tbody>
          {board.standings.map(({ place, profile }) => (
            <tr key={profile.id}>
              <td>{place}</td>
              <td>{profile.name}</td>
              <td>{profile.rank === null ? "" : rankText(profile.rank)}</td>
              <td>{profile.rank?.points}</td>
              <td>
                {profile.rank?.wins} 胜 {profile.rank?.losses} 负
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </section>
  );
}

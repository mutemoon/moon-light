import type { Leaderboard, Rank } from "@moon/proto/gen";
import { RefreshCw, Search } from "lucide-react";
import { useCallback, useEffect, useMemo, useState } from "react";
import { api, explain } from "../api.ts";
import { formatRank, ObsidianCard, SectionHeader, TIER_META, TIER_ORDER, TierPill } from "../ui/obsidian.tsx";

export const rankText = formatRank;

function winRateOf(rank: Rank | null): number {
  if (rank === null) return 0;
  const total = rank.wins + rank.losses;
  if (total <= 0) return 0;
  return Math.round((rank.wins / total) * 100);
}

const PODIUM_BORDERS = [
  "border-obs-accent/70",
  "border-sprout/55",
  "border-physical/55",
] as const;

export function Ranks() {
  const [board, setBoard] = useState<Leaderboard | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [query, setQuery] = useState("");

  const load = useCallback(() => {
    setError(null);
    setBoard(null);
    api("leaderboard", {}).then(setBoard, (err: unknown) => setError(explain(err)));
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const filtered = useMemo(() => {
    if (board === null) return [];
    const normalized = query.trim().toLowerCase();
    if (normalized.length === 0) return board.standings;
    return board.standings.filter((item) => {
      if (item.profile.name.toLowerCase().includes(normalized)) return true;
      if (item.profile.rank !== null && formatRank(item.profile.rank).toLowerCase().includes(normalized)) {
        return true;
      }
      return false;
    });
  }, [board, query]);

  return (
    <div className="bg-obs-bg py-12 sm:py-16">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title={board === null ? "排行" : `第 ${board.season} 赛季排行`}
          right={
            <button
              type="button"
              onClick={load}
              className="inline-flex cursor-pointer items-center gap-2 border border-obs-rim bg-obs-hi px-3.5 py-2 text-xs font-medium text-dim transition hover:border-obs-rim-hi hover:text-text"
            >
              <RefreshCw className="h-3.5 w-3.5" />
              刷新
            </button>
          }
        />

        <div className="mt-6 flex flex-wrap gap-2">
          {TIER_ORDER.map((tier) => (
            <span
              key={tier}
              className={`inline-flex items-center gap-1.5 border px-2.5 py-1 text-xs font-semibold ${TIER_META[tier].badgeClass}`}
            >
              <span className={`h-1.5 w-1.5 rounded-full ${TIER_META[tier].dotClass}`} />
              {TIER_META[tier].name}
            </span>
          ))}
        </div>

        {error !== null && (
          <ObsidianCard className="mt-8">
            <div className="flex flex-col items-center px-6 py-14 text-center">
              <p className="text-sm text-bad">{error}</p>
              <button
                type="button"
                onClick={load}
                className="mt-4 inline-flex cursor-pointer items-center gap-2 border border-obs-accent bg-obs-accent/15 px-4 py-2 text-xs font-semibold text-obs-accent-hi transition hover:bg-obs-accent/25"
              >
                <RefreshCw className="h-3.5 w-3.5" />
                重试
              </button>
            </div>
          </ObsidianCard>
        )}

        {error === null && board === null && (
          <div className="mt-8 space-y-3">
            {[0, 1, 2, 3, 4].map((row) => (
              <div key={row} className="h-14 animate-pulse border border-obs-rim bg-obs-hi/60" />
            ))}
          </div>
        )}

        {error === null && board !== null && board.standings.length === 0 && (
          <ObsidianCard className="mt-8">
            <div className="px-6 py-16 text-center text-sm text-dim">
              第 {board.season} 赛季还没有排位记录。
            </div>
          </ObsidianCard>
        )}

        {error === null && board !== null && board.standings.length > 0 && (
          <>
            {query.trim().length === 0 && (
              <div className="mt-8 grid gap-4 md:grid-cols-3">
                {board.standings.slice(0, 3).map(({ place, profile }, idx) => {
                  const border = PODIUM_BORDERS[idx] ?? PODIUM_BORDERS[2];
                  const rate = winRateOf(profile.rank);
                  return (
                    <div key={profile.id} className={`border bg-obs-hi/95 p-5 ${border}`}>
                      <span className="font-mono text-xs font-bold text-obs-accent-hi">#{place}</span>
                      <div className="mt-2 font-serif text-2xl font-bold text-text">{profile.name}</div>
                      <div className="mt-2">
                        {profile.rank !== null && (
                          <TierPill
                            tier={profile.rank.tier}
                            division={profile.rank.division}
                            placementsLeft={profile.rank.placements_left}
                          />
                        )}
                      </div>
                      <div className="mt-4 flex items-baseline justify-between border-t border-obs-rim/70 pt-3 text-xs tabular-nums">
                        <span className="font-mono text-lg font-bold text-obs-accent-hi">
                          {profile.rank?.points ?? 0} 分
                        </span>
                        <span className="font-mono text-dim">
                          {profile.rank?.wins ?? 0} 胜 {profile.rank?.losses ?? 0} 负 · {rate}%
                        </span>
                      </div>
                    </div>
                  );
                })}
              </div>
            )}

            <div className="mt-8 border border-obs-rim bg-obs-hi/90">
              <div className="flex flex-wrap items-center justify-between gap-3 border-b border-obs-rim px-5 py-4">
                <span className="font-mono text-xs text-dim">{filtered.length} 人</span>
                <div className="relative w-full sm:w-64">
                  <Search className="pointer-events-none absolute top-1/2 left-3 h-4 w-4 -translate-y-1/2 text-dim" />
                  <input
                    type="search"
                    value={query}
                    onChange={(event) => setQuery(event.target.value)}
                    placeholder="搜索玩家或段位..."
                    aria-label="搜索排行"
                    className="w-full border border-obs-rim bg-obs-bg py-1.5 pr-3 pl-9 text-xs text-text placeholder:text-dim/70 focus:border-obs-accent focus:outline-none"
                  />
                </div>
              </div>

              <div className="overflow-x-auto">
                <table className="w-full border-collapse text-left text-sm tabular-nums">
                  <thead>
                    <tr className="border-b border-obs-rim/80 bg-obs-bg/50 text-xs font-medium text-dim">
                      <th className="px-5 py-3">名次</th>
                      <th className="px-5 py-3">玩家</th>
                      <th className="px-5 py-3">段位</th>
                      <th className="px-5 py-3">分</th>
                      <th className="px-5 py-3">胜负</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-obs-rim/50">
                    {filtered.map(({ place, profile }) => {
                      const rate = winRateOf(profile.rank);
                      return (
                        <tr key={profile.id} className="transition hover:bg-obs-top/45">
                          <td className="px-5 py-3.5 font-mono text-xs font-bold text-obs-accent-hi">#{place}</td>
                          <td className="px-5 py-3.5 font-medium text-text">{profile.name}</td>
                          <td className="px-5 py-3.5">
                            {profile.rank !== null && (
                              <TierPill
                                tier={profile.rank.tier}
                                division={profile.rank.division}
                                placementsLeft={profile.rank.placements_left}
                              />
                            )}
                          </td>
                          <td className="px-5 py-3.5 font-mono font-semibold text-text">{profile.rank?.points ?? 0}</td>
                          <td className="px-5 py-3.5">
                            <div className="flex items-center gap-3">
                              <span className="font-mono text-xs text-dim">
                                {profile.rank?.wins ?? 0} 胜 {profile.rank?.losses ?? 0} 负
                              </span>
                              <svg viewBox="0 0 100 6" className="hidden h-1.5 w-20 overflow-hidden bg-obs-bg sm:block">
                                <rect x="0" y="0" width={rate} height="6" className="fill-sprout" />
                              </svg>
                              <span className="font-mono text-xs text-sprout">{rate}%</span>
                            </div>
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            </div>
          </>
        )}
      </div>
    </div>
  );
}

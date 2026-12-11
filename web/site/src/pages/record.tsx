import type { Account, Match } from "@moon/proto/gen";
import { ChevronDown, ChevronUp, LogOut, MailWarning } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { api, useAction } from "../api.ts";
import { heroes } from "../game.ts";
import { HeroPortrait } from "../heroes/portrait.tsx";
import { link } from "../router.ts";
import { ObsidianCard, SectionHeader } from "../ui/obsidian.tsx";

const TEAMS = ["蓝方", "红方"] as const;

interface Mine {
  account: Account;
  matches: Match[];
}

function formatDuration(seconds: number): string {
  const mins = Math.floor(seconds / 60);
  const secs = seconds % 60;
  return `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}`;
}

export function Record() {
  const [mine, setMine] = useState<Mine | null | undefined>(undefined);

  useEffect(() => {
    Promise.all([api("me", {}), api("matches", {})]).then(
      ([account, { matches }]) => setMine({ account, matches }),
      () => setMine(null),
    );
  }, []);

  if (mine === undefined) {
    return (
      <div className="mx-auto max-w-5xl px-4 py-16 sm:px-6">
        <div className="space-y-4">
          <div className="h-24 animate-pulse border border-obs-rim bg-obs-hi/60" />
          <div className="h-56 animate-pulse border border-obs-rim bg-obs-hi/60" />
        </div>
      </div>
    );
  }

  if (mine === null) {
    return (
      <div className="mx-auto max-w-md px-4 py-20 sm:px-6">
        <ObsidianCard accent>
          <div className="p-8 text-center">
            <h1 className="font-serif text-3xl font-bold text-text">战绩</h1>
            <p className="mt-2 text-sm text-dim">登录后查看对局记录。</p>
            <div className="mt-6 flex flex-wrap items-center justify-center gap-3">
              <a
                {...link("/login")}
                className="bg-gradient-to-b from-obs-accent-hi to-obs-accent px-6 py-2.5 text-sm font-bold text-obs-bg transition [clip-path:polygon(10px_0,100%_0,100%_calc(100%-10px),calc(100%-10px)_100%,0_100%,0_10px)] hover:brightness-110"
              >
                登录
              </a>
              <a
                {...link("/register")}
                className="border border-obs-rim bg-obs-top px-6 py-2.5 text-sm font-medium text-text transition hover:border-obs-rim-hi"
              >
                注册
              </a>
            </div>
          </div>
        </ObsidianCard>
      </div>
    );
  }

  return <Matches {...mine} />;
}

function Matches({ account, matches }: Mine) {
  const { busy, error, run } = useAction();
  const [resent, setResent] = useState(false);
  const [modeFilter, setModeFilter] = useState<"all" | "ranked" | "custom">("all");
  const [expandedId, setExpandedId] = useState<string | null>(null);

  const leave = () =>
    run(async () => {
      await api("logout", {});
      location.assign(import.meta.env.BASE_URL);
    });

  const resend = () =>
    run(async () => {
      await api("resendVerify", {});
      setResent(true);
    });

  const summary = useMemo(() => {
    let finished = 0;
    let wins = 0;
    let kills = 0;
    let deaths = 0;
    let assists = 0;
    let cs = 0;
    for (const m of matches) {
      const p = m.players.find((item) => item.profile.id === account.id);
      if (p === undefined) continue;
      kills += p.kills;
      deaths += p.deaths;
      assists += p.assists;
      cs += p.cs;
      if (m.state === "finished" && m.winner !== null) {
        finished += 1;
        if (p.team === m.winner) wins += 1;
      }
    }
    const count = matches.length;
    const winRate = finished > 0 ? Math.round((wins / finished) * 100) : 0;
    const kdaRatio = count > 0 ? ((kills + assists) / Math.max(1, deaths)).toFixed(2) : "0.00";
    const avgCs = count > 0 ? Math.round(cs / count) : 0;
    return { count, winRate, kdaRatio, avgCs };
  }, [account.id, matches]);

  const visibleMatches = useMemo(() => {
    if (modeFilter === "all") return matches;
    return matches.filter((m) => m.mode === modeFilter);
  }, [matches, modeFilter]);

  return (
    <div className="bg-obs-bg py-12 sm:py-16">
      <div className="mx-auto max-w-6xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title={account.name}
          right={
            <button
              type="button"
              disabled={busy}
              onClick={leave}
              className="inline-flex cursor-pointer items-center gap-2 border border-obs-rim bg-obs-hi px-3.5 py-2 text-xs font-medium text-dim transition hover:border-bad/60 hover:text-bad"
            >
              <LogOut className="h-3.5 w-3.5" />
              退出登录
            </button>
          }
        />

        {!account.email_verified && (
          <div className="mt-6 flex flex-wrap items-center justify-between gap-3 border border-obs-accent/60 bg-obs-accent/10 px-5 py-3.5 text-sm">
            <div className="flex items-center gap-2.5 text-obs-accent-hi">
              <MailWarning className="h-4 w-4 shrink-0" />
              <span>邮箱还没验证，验证后才能在游戏里加好友和开局。</span>
            </div>
            <button
              type="button"
              disabled={busy}
              onClick={resend}
              className="cursor-pointer border border-obs-accent/60 bg-obs-bg px-3 py-1.5 text-xs font-semibold text-obs-accent-hi transition hover:bg-obs-accent/20 disabled:opacity-50"
            >
              {resent ? "已重新寄出" : "重新寄一封"}
            </button>
          </div>
        )}

        {error !== null && (
          <p role="alert" className="mt-4 border border-bad/50 bg-bad/10 px-4 py-3 text-sm text-bad">
            {error}
          </p>
        )}

        <div className="mt-6 grid grid-cols-2 gap-4 sm:grid-cols-4">
          <div className="border border-obs-rim bg-obs-hi/90 p-5">
            <div className="text-xs text-dim">场次</div>
            <div className="mt-2 font-mono text-2xl font-bold text-text tabular-nums">{summary.count}</div>
          </div>
          <div className="border border-obs-rim bg-obs-hi/90 p-5">
            <div className="text-xs text-dim">胜率</div>
            <div className="mt-2 font-mono text-2xl font-bold text-sprout tabular-nums">{summary.winRate}%</div>
          </div>
          <div className="border border-obs-rim bg-obs-hi/90 p-5">
            <div className="text-xs text-dim">KDA</div>
            <div className="mt-2 font-mono text-2xl font-bold text-obs-accent-hi tabular-nums">{summary.kdaRatio}</div>
          </div>
          <div className="border border-obs-rim bg-obs-hi/90 p-5">
            <div className="text-xs text-dim">场均补刀</div>
            <div className="mt-2 font-mono text-2xl font-bold text-text tabular-nums">{summary.avgCs}</div>
          </div>
        </div>

        <div className="mt-6 flex gap-2">
          {(
            [
              { id: "all", label: "全部" },
              { id: "ranked", label: "排位" },
              { id: "custom", label: "自定义" },
            ] as const
          ).map((tab) => (
            <button
              key={tab.id}
              type="button"
              onClick={() => setModeFilter(tab.id)}
              className={`cursor-pointer border px-3.5 py-1.5 text-xs font-medium transition ${
                modeFilter === tab.id
                  ? "border-obs-accent bg-obs-accent/15 text-obs-accent-hi"
                  : "border-obs-rim bg-obs-hi/70 text-dim hover:text-text"
              }`}
            >
              {tab.label}
            </button>
          ))}
        </div>

        {visibleMatches.length === 0 ? (
          <ObsidianCard className="mt-4">
            <div className="px-6 py-16 text-center text-sm text-dim">还没有对局。</div>
          </ObsidianCard>
        ) : (
          <div className="mt-4 space-y-3">
            {visibleMatches.map((match) => (
              <MatchCard
                key={match.id}
                match={match}
                me={account.id}
                expanded={expandedId === match.id}
                onToggle={() => setExpandedId((cur) => (cur === match.id ? null : match.id))}
              />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

function MatchCard(props: { match: Match; me: string; expanded: boolean; onToggle: () => void }) {
  const { match, me, expanded, onToggle } = props;
  const mine = match.players.find((p) => p.profile.id === me);
  if (mine === undefined) return null;

  const won = match.state === "finished" && mine.team === match.winner;
  const lost = match.state === "finished" && match.winner !== null && mine.team !== match.winner;
  const resultLabel =
    match.state === "running"
      ? "进行中"
      : match.state === "abandoned"
        ? "中止"
        : won
          ? "胜"
          : lost
            ? "负"
            : "平";

  const stripeClass = won ? "bg-good" : lost ? "bg-bad" : "bg-obs-accent";
  const resultTextClass = won ? "text-good" : lost ? "text-bad" : "text-obs-accent-hi";
  const hero = heroes[mine.hero];
  const bluePlayers = match.players.filter((p) => p.team === 0);
  const redPlayers = match.players.filter((p) => p.team === 1);

  return (
    <div className="border border-obs-rim bg-obs-hi/90 transition hover:border-obs-rim-hi">
      <button
        type="button"
        onClick={onToggle}
        aria-expanded={expanded}
        className="relative flex w-full cursor-pointer flex-wrap items-center justify-between gap-4 px-5 py-4 pl-6 text-left"
      >
        <span className={`absolute inset-y-0 left-0 w-1.5 ${stripeClass}`} />

        <div className="flex items-center gap-4">
          <HeroPortrait id={mine.hero} variant="avatar" className="h-12 w-12 shrink-0 border border-obs-rim" />
          <div>
            <div className="flex flex-wrap items-center gap-2">
              <span className={`font-serif text-lg font-bold ${resultTextClass}`}>{resultLabel}</span>
              <span className="border border-obs-rim bg-obs-bg px-2 py-0.5 text-[11px] text-dim">
                {match.mode === "ranked" ? "排位" : "自定义"}
              </span>
              <span className="text-xs text-sprout">{TEAMS[mine.team]}</span>
            </div>
            <div className="mt-0.5 flex items-center gap-2 text-xs text-text">
              <span className="font-serif font-semibold">{hero.name}</span>
              <span className="font-mono text-dim">{formatDuration(match.duration_s)}</span>
            </div>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-6 font-mono text-xs tabular-nums">
          <span className="text-sm font-bold text-text">
            {mine.kills} / <span className="text-bad">{mine.deaths}</span> / {mine.assists}
          </span>
          <span className="text-dim">{mine.cs} 刀</span>
          {match.mode === "ranked" && (
            <span
              className={`font-bold ${
                mine.points_delta > 0 ? "text-good" : mine.points_delta < 0 ? "text-bad" : "text-dim"
              }`}
            >
              {mine.points_delta > 0 ? `+${mine.points_delta}` : mine.points_delta}
            </span>
          )}
          <span className="hidden text-dim sm:inline">{new Date(match.started_at).toLocaleString("zh-CN")}</span>
          <span className="text-dim">{expanded ? <ChevronUp className="h-4 w-4" /> : <ChevronDown className="h-4 w-4" />}</span>
        </div>
      </button>

      {expanded && (
        <div className="grid gap-4 border-t border-obs-rim bg-obs-bg/85 p-5 md:grid-cols-2">
          <TeamBoard label="蓝方" teamPlayers={bluePlayers} me={me} winner={match.winner === 0} />
          <TeamBoard label="红方" teamPlayers={redPlayers} me={me} winner={match.winner === 1} />
        </div>
      )}
    </div>
  );
}

function TeamBoard(props: {
  label: string;
  teamPlayers: Match["players"];
  me: string;
  winner: boolean;
}) {
  return (
    <div className="border border-obs-rim/80 bg-obs-hi/65 p-3.5">
      <div className="mb-2.5 flex items-center justify-between border-b border-obs-rim/60 pb-2 text-xs">
        <span className="font-semibold text-text">{props.label}</span>
        {props.winner && <span className="font-mono font-semibold text-good">胜</span>}
      </div>
      <div className="space-y-2">
        {props.teamPlayers.map((player, idx) => {
          const hero = heroes[player.hero];
          const isMe = player.profile.id === props.me;
          return (
            <div
              key={`${player.profile.id}-${idx}`}
              className={`flex items-center justify-between gap-2 px-2 py-1.5 text-xs tabular-nums ${
                isMe ? "border border-obs-accent/50 bg-obs-accent/10" : ""
              }`}
            >
              <div className="flex min-w-0 items-center gap-2.5">
                <HeroPortrait id={player.hero} variant="avatar" className="h-8 w-8 shrink-0 border border-obs-rim" />
                <div className="min-w-0">
                  <div className={`truncate font-medium ${isMe ? "text-obs-accent-hi" : "text-text"}`}>
                    {player.profile.name}
                  </div>
                  <div className="truncate text-[11px] text-dim">{hero.name}</div>
                </div>
              </div>
              <div className="flex shrink-0 items-center gap-4 font-mono">
                <span className="text-text">
                  {player.kills}/{player.deaths}/{player.assists}
                </span>
                <span className="w-12 text-right text-dim">{player.cs} 刀</span>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
}

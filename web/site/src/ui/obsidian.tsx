import type { Rank, Tier } from "@moon/proto/gen";
import type { ReactNode } from "react";

export type PlatformKind = "windows" | "mac" | "ios";

export interface TierMeta {
  name: string;
  badgeClass: string;
  dotClass: string;
}

export const TIER_ORDER: readonly Tier[] = [
  "iron",
  "bronze",
  "silver",
  "gold",
  "platinum",
  "emerald",
  "diamond",
  "master",
  "grandmaster",
  "challenger",
];

export const APEX_TIERS = new Set<Tier>(["master", "grandmaster", "challenger"]);

export const TIER_META: Record<Tier, TierMeta> = {
  iron: {
    name: "黑铁",
    badgeClass: "border-zinc-600/60 bg-zinc-900/70 text-zinc-300",
    dotClass: "bg-zinc-500",
  },
  bronze: {
    name: "黄铜",
    badgeClass: "border-amber-800/60 bg-amber-950/50 text-amber-300",
    dotClass: "bg-amber-700",
  },
  silver: {
    name: "白银",
    badgeClass: "border-slate-400/55 bg-slate-800/65 text-slate-200",
    dotClass: "bg-slate-300",
  },
  gold: {
    name: "黄金",
    badgeClass: "border-obs-accent/65 bg-obs-accent/20 text-obs-accent-hi",
    dotClass: "bg-obs-accent",
  },
  platinum: {
    name: "铂金",
    badgeClass: "border-cyan-400/55 bg-cyan-950/50 text-cyan-200",
    dotClass: "bg-cyan-400",
  },
  emerald: {
    name: "翡翠",
    badgeClass: "border-emerald-400/55 bg-emerald-950/50 text-emerald-200",
    dotClass: "bg-emerald-400",
  },
  diamond: {
    name: "钻石",
    badgeClass: "border-sky-400/60 bg-sky-950/55 text-sky-200",
    dotClass: "bg-sky-400",
  },
  master: {
    name: "大师",
    badgeClass: "border-purple-400/60 bg-purple-950/55 text-purple-200",
    dotClass: "bg-purple-400",
  },
  grandmaster: {
    name: "宗师",
    badgeClass: "border-rose-400/60 bg-rose-950/55 text-rose-200",
    dotClass: "bg-rose-400",
  },
  challenger: {
    name: "王者",
    badgeClass: "border-obs-accent-hi/80 bg-obs-accent/25 text-obs-accent-hi",
    dotClass: "bg-obs-accent-hi",
  },
};

export function formatRank(rank: Rank): string {
  if (rank.placements_left > 0) return `定级还差 ${rank.placements_left} 局`;
  if (APEX_TIERS.has(rank.tier)) return TIER_META[rank.tier].name;
  return `${TIER_META[rank.tier].name} ${rank.division}`;
}

export function detectPlatform(): PlatformKind {
  if (typeof navigator === "undefined") return "windows";
  const ua = navigator.userAgent.toLowerCase();
  if (/iphone|ipad|ipod/.test(ua)) return "ios";
  if (/macintosh|mac os x/.test(ua)) return "mac";
  return "windows";
}

export function MoonMark(props: { className?: string }) {
  return (
    <svg viewBox="0 0 36 36" fill="none" aria-hidden="true" className={props.className ?? "h-8 w-8"}>
      <circle cx="18" cy="18" r="16" className="stroke-obs-accent/55" strokeWidth="1" />
      <path
        d="M21.5 6.5A11.5 11.5 0 1 0 29.5 23.8A9.2 9.2 0 1 1 21.5 6.5Z"
        className="fill-obs-accent-hi"
      />
      <polygon points="24,11 27,15 24,19 21,15" className="fill-sprout" />
    </svg>
  );
}

export function SectionHeader(props: { title: string; right?: ReactNode }) {
  return (
    <div className="flex flex-wrap items-center justify-between gap-4">
      <h2 className="font-serif text-2xl font-bold tracking-wide text-text sm:text-3xl">{props.title}</h2>
      {props.right}
    </div>
  );
}

export function ObsidianCard(props: {
  children: ReactNode;
  className?: string;
  innerClassName?: string;
  accent?: boolean;
}) {
  const shellBg = props.accent === true ? "bg-obs-accent/65" : "bg-obs-rim";
  return (
    <div
      className={`p-px transition-colors [clip-path:polygon(14px_0,100%_0,100%_calc(100%-14px),calc(100%-14px)_100%,0_100%,0_14px)] ${shellBg} ${props.className ?? ""}`}
    >
      <div
        className={`h-full w-full bg-obs-hi/95 [clip-path:polygon(13px_0,100%_0,100%_calc(100%-13px),calc(100%-13px)_100%,0_100%,0_13px)] ${props.innerClassName ?? ""}`}
      >
        {props.children}
      </div>
    </div>
  );
}

export function TierPill(props: { tier: Tier; division?: number; placementsLeft?: number }) {
  if (props.placementsLeft !== undefined && props.placementsLeft > 0) {
    return (
      <span className="inline-flex items-center gap-1.5 border border-obs-rim bg-obs-top/70 px-2.5 py-0.5 text-xs text-dim">
        <span className="h-1.5 w-1.5 rounded-full bg-dim" />
        定级还差 {props.placementsLeft} 局
      </span>
    );
  }
  const meta = TIER_META[props.tier];
  const showDiv = props.division !== undefined && !APEX_TIERS.has(props.tier);
  return (
    <span className={`inline-flex items-center gap-1.5 border px-2.5 py-0.5 text-xs font-medium ${meta.badgeClass}`}>
      <span className={`h-1.5 w-1.5 rounded-full ${meta.dotClass}`} />
      {meta.name}
      {showDiv ? ` ${props.division}` : ""}
    </span>
  );
}

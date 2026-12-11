import type { HeroKind } from "@moon/proto/gen";
import { heroById } from "./catalog.ts";

const COL_TRANSFORMS = [
  "translate-x-0",
  "-translate-x-[20%]",
  "-translate-x-[40%]",
  "-translate-x-[60%]",
  "-translate-x-[80%]",
] as const;

const ROW_TRANSFORMS = [
  "translate-y-0",
  "-translate-y-[25%]",
  "-translate-y-[50%]",
  "-translate-y-[75%]",
] as const;

const STUDIO_HIGHRES: Partial<Record<HeroKind, string>> = {
  warden: "media/warden-hero.webp",
  aatrox: "media/aatrox-hero.webp",
};

export function HeroPortrait(props: {
  id: HeroKind;
  alt?: string;
  variant?: "card" | "avatar";
  highRes?: boolean;
  className?: string;
}) {
  const base = import.meta.env.BASE_URL;
  const entry = heroById(props.id);
  const index = entry?.index ?? 0;
  const label = props.alt ?? (entry !== undefined ? `${entry.hero.name} · ${entry.hero.title}` : props.id);
  const variant = props.variant ?? "card";

  const studioPath = props.highRes === true ? STUDIO_HIGHRES[props.id] : undefined;
  if (studioPath !== undefined) {
    return (
      <div
        className={`relative overflow-hidden bg-obs-bg ${variant === "avatar" ? "aspect-square" : "aspect-[3/4]"} ${props.className ?? ""}`}
      >
        <img
          src={`${base}${studioPath}`}
          alt={label}
          className="pointer-events-none h-full w-full object-cover object-top select-none"
        />
      </div>
    );
  }

  const sheet = Math.floor(index / 20);
  const local = index % 20;
  const col = local % 5;
  const row = Math.floor(local / 5);
  const colClass = COL_TRANSFORMS[col] ?? "translate-x-0";
  const rowClass = ROW_TRANSFORMS[row] ?? "translate-y-0";

  if (variant === "avatar") {
    return (
      <div className={`relative aspect-square overflow-hidden bg-obs-bg ${props.className ?? ""}`}>
        <div className="relative -mt-[4%] aspect-[3/4] w-full">
          <img
            src={`${base}media/heroes-${sheet}.webp`}
            alt={label}
            className={`pointer-events-none absolute top-0 left-0 h-[400%] w-[500%] max-w-none select-none ${colClass} ${rowClass}`}
          />
        </div>
      </div>
    );
  }

  return (
    <div className={`relative aspect-[3/4] overflow-hidden bg-obs-bg ${props.className ?? ""}`}>
      <img
        src={`${base}media/heroes-${sheet}.webp`}
        alt={label}
        className={`pointer-events-none absolute top-0 left-0 h-[400%] w-[500%] max-w-none select-none ${colClass} ${rowClass}`}
      />
    </div>
  );
}

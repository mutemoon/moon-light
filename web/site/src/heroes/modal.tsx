import { ChevronLeft, ChevronRight, X } from "lucide-react";
import { useEffect } from "react";
import type { HeroEntry } from "./catalog.ts";
import { HeroPortrait } from "./portrait.tsx";

const SKILL_KEYS = ["P", "Q", "W", "E", "R"] as const;

export function HeroModal(props: {
  entry: HeroEntry;
  onClose: () => void;
  onPrev?: () => void;
  onNext?: () => void;
}) {
  const { entry, onClose, onPrev, onNext } = props;

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") onClose();
      if (event.key === "ArrowLeft" && onPrev !== undefined) onPrev();
      if (event.key === "ArrowRight" && onNext !== undefined) onNext();
    };
    addEventListener("keydown", onKeyDown);
    return () => removeEventListener("keydown", onKeyDown);
  }, [onClose, onPrev, onNext]);

  const skills = [
    { key: "P", name: entry.hero.passive.name, text: entry.hero.passive.text },
    ...entry.hero.abilities.map((ability, idx) => ({
      key: SKILL_KEYS[idx + 1] ?? "R",
      name: ability.name,
      text: ability.text,
    })),
  ];

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-obs-bg/85 p-3 backdrop-blur-md sm:p-6"
      role="dialog"
      aria-modal="true"
      aria-labelledby="hero-modal-title"
      onClick={onClose}
    >
      <div
        className="relative max-h-[92vh] w-full max-w-4xl overflow-y-auto bg-obs-rim p-px shadow-2xl shadow-black/80 [clip-path:polygon(16px_0,100%_0,100%_calc(100%-16px),calc(100%-16px)_100%,0_100%,0_16px)]"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="bg-obs-bg/98 [clip-path:polygon(15px_0,100%_0,100%_calc(100%-15px),calc(100%-15px)_100%,0_100%,0_15px)]">
          <div className="flex items-center justify-between border-b border-obs-rim/80 bg-obs-hi/75 px-5 py-3 sm:px-6">
            <span className="font-mono text-xs text-dim">
              {entry.index + 1} / 160
            </span>
            <div className="flex items-center gap-2">
              {onPrev !== undefined && (
                <button
                  type="button"
                  onClick={onPrev}
                  aria-label="上一位"
                  className="inline-flex h-8 w-8 cursor-pointer items-center justify-center border border-obs-rim bg-obs-top/80 text-dim transition hover:border-obs-rim-hi hover:text-text"
                >
                  <ChevronLeft className="h-4 w-4" />
                </button>
              )}
              {onNext !== undefined && (
                <button
                  type="button"
                  onClick={onNext}
                  aria-label="下一位"
                  className="inline-flex h-8 w-8 cursor-pointer items-center justify-center border border-obs-rim bg-obs-top/80 text-dim transition hover:border-obs-rim-hi hover:text-text"
                >
                  <ChevronRight className="h-4 w-4" />
                </button>
              )}
              <button
                type="button"
                onClick={onClose}
                aria-label="关闭"
                className="inline-flex h-8 w-8 cursor-pointer items-center justify-center border border-obs-rim bg-obs-top/80 text-dim transition hover:border-obs-accent hover:text-obs-accent-hi"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
          </div>

          <div className="grid gap-6 p-5 sm:p-7 lg:grid-cols-[minmax(0,280px)_minmax(0,1fr)] lg:items-start lg:gap-8">
            <div className="overflow-hidden border border-obs-rim bg-obs-bg">
              <HeroPortrait id={entry.id} highRes className="w-full" />
            </div>

            <div>
              <div className="flex flex-wrap items-baseline gap-x-3 gap-y-1.5">
                <h2 id="hero-modal-title" className="font-serif text-3xl font-bold text-text">
                  {entry.hero.name}
                </h2>
                <span className="font-serif text-base text-obs-accent-hi">{entry.hero.title}</span>
                <span className="border border-obs-rim bg-obs-top/70 px-2 py-0.5 text-xs text-sprout">
                  {entry.hero.role}
                </span>
              </div>

              <p className="mt-3 text-sm leading-relaxed text-dim">{entry.hero.lore}</p>

              <div className="mt-5 divide-y divide-obs-rim/70 border border-obs-rim bg-obs-hi/60">
                {skills.map((skill) => (
                  <div key={skill.key} className="grid grid-cols-[2.25rem_minmax(0,1fr)] gap-3 px-4 py-3">
                    <span className="inline-flex h-7 w-7 items-center justify-center bg-obs-top font-mono text-xs font-bold text-obs-accent-hi">
                      {skill.key}
                    </span>
                    <div>
                      <div className="text-sm font-semibold text-text">{skill.name}</div>
                      <p className="mt-0.5 text-xs leading-relaxed text-dim">{skill.text}</p>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

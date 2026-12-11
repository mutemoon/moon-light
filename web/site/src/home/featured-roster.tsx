import type { HeroKind } from "@moon/proto/gen";
import { ArrowRight } from "lucide-react";
import { useState } from "react";
import { CORE_HEROES } from "../heroes/catalog.ts";
import { HeroPortrait } from "../heroes/portrait.tsx";
import { link } from "../router.ts";
import { ObsidianCard, SectionHeader } from "../ui/obsidian.tsx";

const SKILL_KEYS = ["P", "Q", "W", "E", "R"] as const;

export function FeaturedRoster() {
  const [selectedId, setSelectedId] = useState<HeroKind>("warden");

  const active = CORE_HEROES.find((entry) => entry.id === selectedId) ?? CORE_HEROES[0];
  if (active === undefined) return null;

  const skills = [
    { key: "P", name: active.hero.passive.name, text: active.hero.passive.text },
    ...active.hero.abilities.map((ability, idx) => ({
      key: SKILL_KEYS[idx + 1] ?? "R",
      name: ability.name,
      text: ability.text,
    })),
  ];

  return (
    <section className="border-b border-obs-rim/70 bg-obs-bg py-16 sm:py-20">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title="英雄"
          right={
            <a
              {...link("/heroes")}
              className="inline-flex items-center gap-2 border border-obs-rim bg-obs-hi px-4 py-2 text-xs font-medium text-obs-accent-hi transition hover:border-obs-accent"
            >
              全部 160 位
              <ArrowRight className="h-3.5 w-3.5" />
            </a>
          }
        />

        <div className="mt-6 flex gap-2 overflow-x-auto pb-2" role="tablist" aria-label="英雄切换">
          {CORE_HEROES.map((entry) => {
            const isSelected = entry.id === active.id;
            return (
              <button
                key={entry.id}
                type="button"
                role="tab"
                aria-selected={isSelected}
                onClick={() => setSelectedId(entry.id)}
                className={`flex shrink-0 cursor-pointer items-center gap-2 border px-3 py-2 text-left transition ${
                  isSelected
                    ? "border-obs-accent bg-obs-top/90 text-obs-accent-hi"
                    : "border-obs-rim bg-obs-hi/75 text-text hover:border-obs-rim-hi"
                }`}
              >
                <HeroPortrait
                  id={entry.id}
                  variant="avatar"
                  className={`h-8 w-8 shrink-0 border ${isSelected ? "border-obs-accent" : "border-obs-rim"}`}
                />
                <span className="font-serif text-sm font-semibold">{entry.hero.name}</span>
              </button>
            );
          })}
        </div>

        <ObsidianCard className="mt-4">
          <div className="grid gap-8 p-5 sm:p-8 lg:grid-cols-[minmax(0,4fr)_minmax(0,8fr)] lg:items-start">
            <div className="overflow-hidden border border-obs-rim bg-obs-bg">
              <HeroPortrait id={active.id} highRes className="mx-auto w-full max-w-sm" />
            </div>

            <div>
              <div className="flex flex-wrap items-baseline gap-x-3 gap-y-1.5">
                <h3 className="font-serif text-3xl font-bold text-text">{active.hero.name}</h3>
                <span className="font-serif text-base text-obs-accent-hi">{active.hero.title}</span>
                <span className="border border-obs-rim bg-obs-top/80 px-2.5 py-0.5 text-xs text-sprout">
                  {active.hero.role}
                </span>
              </div>

              <p className="mt-3 text-sm leading-relaxed text-dim">{active.hero.lore}</p>

              <div className="mt-5 divide-y divide-obs-rim/70 border border-obs-rim bg-obs-bg/65">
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

              <div className="mt-4">
                <a
                  {...link(`/heroes?h=${active.id}`)}
                  className="inline-flex items-center gap-1.5 text-xs font-medium text-sprout transition hover:text-obs-accent-hi"
                >
                  查看详情
                  <ArrowRight className="h-3.5 w-3.5" />
                </a>
              </div>
            </div>
          </div>
        </ObsidianCard>
      </div>
    </section>
  );
}

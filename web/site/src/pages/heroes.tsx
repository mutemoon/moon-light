import { Search, X } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { HERO_LIST, type HeroEntry, isHeroKind, ROLE_CATEGORIES, type RoleCategory } from "../heroes/catalog.ts";
import { HeroModal } from "../heroes/modal.tsx";
import { HeroPortrait } from "../heroes/portrait.tsx";
import { useSearch } from "../router.ts";
import { SectionHeader } from "../ui/obsidian.tsx";

const CATEGORY_COUNTS: Record<RoleCategory, number> = {
  全部: HERO_LIST.length,
  战士: HERO_LIST.filter((e) => e.categories.includes("战士")).length,
  法师: HERO_LIST.filter((e) => e.categories.includes("法师")).length,
  刺客: HERO_LIST.filter((e) => e.categories.includes("刺客")).length,
  射手: HERO_LIST.filter((e) => e.categories.includes("射手")).length,
  坦克: HERO_LIST.filter((e) => e.categories.includes("坦克")).length,
  辅助: HERO_LIST.filter((e) => e.categories.includes("辅助")).length,
};

function matchesQuery(entry: HeroEntry, q: string): boolean {
  if (q.length === 0) return true;
  if (entry.hero.name.toLowerCase().includes(q)) return true;
  if (entry.hero.title.toLowerCase().includes(q)) return true;
  if (entry.hero.role.toLowerCase().includes(q)) return true;
  if (entry.id.toLowerCase().includes(q)) return true;
  if (entry.hero.passive.name.toLowerCase().includes(q)) return true;
  return entry.hero.abilities.some((a) => a.name.toLowerCase().includes(q));
}

export function Heroes() {
  const search = useSearch();
  const [category, setCategory] = useState<RoleCategory>("全部");
  const [query, setQuery] = useState("");
  const [selected, setSelected] = useState<HeroEntry | null>(() => {
    const param = new URLSearchParams(search).get("h");
    if (param !== null && isHeroKind(param)) {
      return HERO_LIST.find((entry) => entry.id === param) ?? null;
    }
    return null;
  });

  useEffect(() => {
    const param = new URLSearchParams(search).get("h");
    if (param !== null && isHeroKind(param)) {
      const hit = HERO_LIST.find((entry) => entry.id === param) ?? null;
      if (hit !== null) setSelected(hit);
    }
  }, [search]);

  const filtered = useMemo(() => {
    const normalized = query.trim().toLowerCase();
    return HERO_LIST.filter(
      (entry) => entry.categories.includes(category) && matchesQuery(entry, normalized),
    );
  }, [category, query]);

  const selectedIndex = selected === null ? -1 : filtered.findIndex((entry) => entry.id === selected.id);

  function openHero(entry: HeroEntry) {
    setSelected(entry);
    const url = new URL(location.href);
    url.searchParams.set("h", entry.id);
    history.replaceState(null, "", url.pathname + url.search);
  }

  function closeHero() {
    setSelected(null);
    const url = new URL(location.href);
    url.searchParams.delete("h");
    history.replaceState(null, "", url.pathname + url.search);
  }

  function stepHero(delta: number) {
    if (filtered.length === 0) return;
    const baseIdx = selectedIndex >= 0 ? selectedIndex : 0;
    const nextIdx = (baseIdx + delta + filtered.length) % filtered.length;
    const target = filtered[nextIdx];
    if (target !== undefined) openHero(target);
  }

  return (
    <div className="bg-obs-bg py-12 sm:py-16">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title="英雄"
          right={
            <span className="font-mono text-xs text-dim">
              {filtered.length} / {HERO_LIST.length}
            </span>
          }
        />

        <div className="mt-6 flex flex-col gap-4 border border-obs-rim bg-obs-hi/85 p-4 lg:flex-row lg:items-center lg:justify-between">
          <div className="flex flex-wrap gap-2" role="tablist" aria-label="定位筛选">
            {ROLE_CATEGORIES.map((cat) => {
              const active = cat === category;
              return (
                <button
                  key={cat}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  onClick={() => setCategory(cat)}
                  className={`inline-flex cursor-pointer items-center gap-1.5 border px-3 py-1.5 text-xs font-medium transition ${
                    active
                      ? "border-obs-accent bg-obs-accent/15 text-obs-accent-hi"
                      : "border-obs-rim bg-obs-bg/70 text-dim hover:border-obs-rim-hi hover:text-text"
                  }`}
                >
                  <span>{cat}</span>
                  <span className={`font-mono text-[11px] ${active ? "text-obs-accent" : "text-dim/80"}`}>
                    {CATEGORY_COUNTS[cat]}
                  </span>
                </button>
              );
            })}
          </div>

          <div className="relative w-full lg:w-72">
            <Search className="pointer-events-none absolute top-1/2 left-3 h-4 w-4 -translate-y-1/2 text-dim" />
            <input
              type="search"
              value={query}
              onChange={(event) => setQuery(event.target.value)}
              placeholder="搜索英雄..."
              aria-label="搜索英雄"
              className="w-full border border-obs-rim bg-obs-bg py-2 pr-9 pl-9 text-sm text-text placeholder:text-dim/70 focus:border-obs-accent focus:outline-none"
            />
            {query.length > 0 && (
              <button
                type="button"
                onClick={() => setQuery("")}
                aria-label="清空搜索"
                className="absolute top-1/2 right-2.5 -translate-y-1/2 cursor-pointer text-dim hover:text-text"
              >
                <X className="h-4 w-4" />
              </button>
            )}
          </div>
        </div>

        {filtered.length === 0 ? (
          <div className="mt-8 border border-obs-rim bg-obs-hi/60 px-6 py-16 text-center">
            <p className="text-sm text-dim">没有匹配的英雄</p>
            <button
              type="button"
              onClick={() => {
                setCategory("全部");
                setQuery("");
              }}
              className="mt-4 cursor-pointer border border-obs-accent bg-obs-accent/15 px-4 py-2 text-xs font-semibold text-obs-accent-hi transition hover:bg-obs-accent/25"
            >
              重置筛选
            </button>
          </div>
        ) : (
          <div className="mt-6 grid grid-cols-2 gap-3.5 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5">
            {filtered.map((entry) => (
              <button
                key={entry.id}
                type="button"
                onClick={() => openHero(entry)}
                className="group flex cursor-pointer flex-col overflow-hidden border border-obs-rim bg-obs-hi text-left transition hover:-translate-y-0.5 hover:border-obs-accent"
              >
                <div className="relative w-full overflow-hidden bg-obs-bg">
                  <HeroPortrait
                    id={entry.id}
                    className="w-full transition-transform duration-300 group-hover:scale-[1.03]"
                  />
                </div>

                <div className="flex flex-1 flex-col justify-between border-t border-obs-rim/70 bg-obs-hi/95 p-3">
                  <div>
                    <div className="truncate font-serif text-base font-bold text-text group-hover:text-obs-accent-hi">
                      {entry.hero.name}
                    </div>
                    <div className="mt-0.5 truncate text-xs text-obs-accent-hi/90">{entry.hero.title}</div>
                  </div>
                  <div className="mt-2 truncate text-[11px] text-sprout">{entry.hero.role}</div>
                </div>
              </button>
            ))}
          </div>
        )}
      </div>

      {selected !== null && (
        <HeroModal
          entry={selected}
          onClose={closeHero}
          onPrev={filtered.length > 1 ? () => stepHero(-1) : undefined}
          onNext={filtered.length > 1 ? () => stepHero(1) : undefined}
        />
      )}
    </div>
  );
}

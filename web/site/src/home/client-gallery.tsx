import { useState } from "react";
import { ObsidianCard, SectionHeader } from "../ui/obsidian.tsx";

const CLIENT_VIEWS = [
  { id: "home", label: "首页", image: "media/ui-client-home.webp" },
  { id: "draft", label: "选人", image: "media/ui-draft.webp" },
  { id: "codex", label: "英雄库", image: "media/ui-codex.webp" },
  { id: "shop", label: "商店", image: "media/ui-shop.webp" },
  { id: "replay", label: "回放", image: "media/ui-replay.webp" },
  { id: "summary", label: "结算", image: "media/ui-summary.webp" },
] as const;

export function ClientGallery() {
  const base = import.meta.env.BASE_URL;
  const [activeIdx, setActiveIdx] = useState(0);
  const view = CLIENT_VIEWS[activeIdx] ?? CLIENT_VIEWS[0];
  if (view === undefined) return null;

  return (
    <section className="border-b border-obs-rim/70 bg-obs-bg py-16 sm:py-20">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title="界面"
          right={
            <div className="flex flex-wrap gap-2" role="tablist" aria-label="界面截图">
              {CLIENT_VIEWS.map((item, idx) => {
                const active = idx === activeIdx;
                return (
                  <button
                    key={item.id}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    onClick={() => setActiveIdx(idx)}
                    className={`cursor-pointer border px-3.5 py-2 text-xs font-medium transition ${
                      active
                        ? "border-obs-accent bg-obs-accent/15 text-obs-accent-hi"
                        : "border-obs-rim bg-obs-hi/75 text-dim hover:border-obs-rim-hi hover:text-text"
                    }`}
                  >
                    {item.label}
                  </button>
                );
              })}
            </div>
          }
        />

        <ObsidianCard className="mt-6">
          <div className="overflow-hidden bg-slot">
            <img
              src={`${base}${view.image}`}
              alt={view.label}
              loading="lazy"
              className="aspect-video w-full object-cover"
            />
          </div>
        </ObsidianCard>
      </div>
    </section>
  );
}

import { useState } from "react";
import { ObsidianCard, SectionHeader } from "../ui/obsidian.tsx";

interface WorldTab {
  id: string;
  label: string;
  image: string;
  imageAlt: string;
  points: readonly string[];
}

const TABS: readonly WorldTab[] = [
  {
    id: "map",
    label: "高地",
    image: "media/scene-sanctuary.webp",
    imageAlt: "蓝方高地与月心",
    points: [
      "每路依次为外塔、内塔、高地塔、兵营、双门牙塔与月心。",
      "兵营失能 150 秒后以六成血量重启，敌方英雄在高地上时暂停。",
      "高地台地与光学隐蔽场遮挡视野，可用饰品守卫显形。",
    ],
  },
  {
    id: "jungle",
    label: "野区",
    image: "media/scene-baron.webp",
    imageAlt: "河道团战与野区",
    points: [
      "每半场 6 组野区自律机营地，蓝区掉落冷核增益，红区掉落过载增益。",
      "河道刷新潮汐灵龙，击杀累积至四层获得龙魂。",
      "河道刷新月渊巨像，击杀后全队获得推进增益。",
    ],
  },
  {
    id: "combat",
    label: "对抗",
    image: "media/scene-duel.webp",
    imageAlt: "英雄交锋与地面判定",
    points: [
      "技能按预兆、命中、余韵三段呈现，预兆对齐实际判定区域。",
      "物理、魔法、真实三种伤害有各自的受击轮廓。",
      "部分英雄技能可阻挡或反弹来袭弹道。",
    ],
  },
] as const;

export function WorldBattlefield() {
  const base = import.meta.env.BASE_URL;
  const [activeIndex, setActiveIndex] = useState(0);
  const current = TABS[activeIndex] ?? TABS[0];
  if (current === undefined) return null;

  return (
    <section className="border-b border-obs-rim/70 bg-obs-bg py-16 sm:py-20">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title="战场"
          right={
            <div className="flex flex-wrap gap-2" role="tablist" aria-label="战场分类">
              {TABS.map((tab, idx) => {
                const selected = idx === activeIndex;
                return (
                  <button
                    key={tab.id}
                    type="button"
                    role="tab"
                    aria-selected={selected}
                    onClick={() => setActiveIndex(idx)}
                    className={`cursor-pointer border px-4 py-2 text-xs font-medium transition ${
                      selected
                        ? "border-obs-accent bg-obs-accent/15 text-obs-accent-hi"
                        : "border-obs-rim bg-obs-hi/75 text-dim hover:border-obs-rim-hi hover:text-text"
                    }`}
                  >
                    {tab.label}
                  </button>
                );
              })}
            </div>
          }
        />

        <ObsidianCard className="mt-6">
          <div className="grid lg:grid-cols-[minmax(0,7fr)_minmax(0,5fr)]">
            <div className="overflow-hidden border-b border-obs-rim bg-slot lg:border-r lg:border-b-0">
              <img
                src={`${base}${current.image}`}
                alt={current.imageAlt}
                loading="lazy"
                className="h-full min-h-[240px] w-full object-cover"
              />
            </div>

            <div className="flex flex-col justify-center p-6 sm:p-8">
              <ul className="space-y-4">
                {current.points.map((point, idx) => (
                  <li key={point} className="flex gap-3 border-b border-obs-rim/60 pb-4 last:border-b-0 last:pb-0">
                    <span className="font-mono text-xs font-bold text-obs-accent">0{idx + 1}</span>
                    <p className="text-sm leading-relaxed text-text/90">{point}</p>
                  </li>
                ))}
              </ul>
            </div>
          </div>
        </ObsidianCard>
      </div>
    </section>
  );
}

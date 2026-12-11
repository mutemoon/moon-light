import { ArrowRight } from "lucide-react";
import { link } from "../router.ts";
import { SectionHeader, TIER_META, TIER_ORDER } from "../ui/obsidian.tsx";

export function TiersPreview() {
  return (
    <section className="bg-obs-bg py-16 sm:py-20">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title="段位"
          right={
            <a
              {...link("/ranks")}
              className="inline-flex items-center gap-2 border border-obs-rim bg-obs-hi px-4 py-2 text-xs font-medium text-obs-accent-hi transition hover:border-obs-accent"
            >
              排行
              <ArrowRight className="h-3.5 w-3.5" />
            </a>
          }
        />

        <div className="mt-6 grid grid-cols-2 gap-3 sm:grid-cols-5">
          {TIER_ORDER.map((tier, idx) => {
            const meta = TIER_META[tier];
            return (
              <div
                key={tier}
                className="flex items-center justify-between border border-obs-rim bg-obs-hi/85 px-4 py-4"
              >
                <div className="flex items-baseline gap-2.5">
                  <span className="font-mono text-xs text-dim">{String(idx + 1).padStart(2, "0")}</span>
                  <span className="font-serif text-xl font-bold text-text">{meta.name}</span>
                </div>
                <span className={`h-2.5 w-2.5 rounded-full ${meta.dotClass}`} />
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
}

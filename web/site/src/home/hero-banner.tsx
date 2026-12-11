import { ArrowRight, Download, Play } from "lucide-react";
import { useEffect, useState } from "react";
import { link } from "../router.ts";
import { detectPlatform, type PlatformKind } from "../ui/obsidian.tsx";

const PLATFORM_CTA: Record<PlatformKind, { label: string; file: string }> = {
  windows: { label: "下载 Windows 版", file: "moon-light-windows.zip" },
  mac: { label: "下载 Mac 版", file: "moon-light-mac.zip" },
  ios: { label: "下载 iOS 版", file: "moon-light-ios.ipa" },
};

export function HeroBanner(props: { onWatchTrailer: () => void; dlBase: string; mediaBase: string }) {
  const base = import.meta.env.BASE_URL;
  const [platform, setPlatform] = useState<PlatformKind>("windows");
  const [reducedMotion, setReducedMotion] = useState(false);

  useEffect(() => {
    setPlatform(detectPlatform());
    if (typeof matchMedia === "function") {
      setReducedMotion(matchMedia("(prefers-reduced-motion: reduce)").matches);
    }
  }, []);

  const primary = PLATFORM_CTA[platform];

  return (
    <section className="relative isolate flex min-h-[76vh] items-center overflow-hidden border-b border-obs-rim/80 bg-obs-bg">
      <div className="pointer-events-none absolute inset-0 -z-10">
        {reducedMotion ? (
          <img
            src={`${base}media/scene-baron.webp`}
            alt=""
            className="h-full w-full object-cover object-center opacity-75"
          />
        ) : (
          <video
            src={`${props.mediaBase}/trailer.mp4`}
            poster={`${base}media/scene-baron.webp`}
            autoPlay
            muted
            loop
            playsInline
            preload="metadata"
            className="h-full w-full object-cover object-center opacity-75"
          />
        )}
        <div className="absolute inset-0 bg-gradient-to-r from-obs-bg via-obs-bg/78 to-obs-bg/25" />
        <div className="absolute inset-0 bg-gradient-to-t from-obs-bg via-transparent to-obs-bg/55" />
      </div>

      <div className="mx-auto w-full max-w-7xl px-4 py-20 sm:px-6 sm:py-28 lg:px-8">
        <h1 className="font-serif text-6xl font-bold tracking-[0.22em] text-text sm:text-7xl lg:text-8xl">
          月光
        </h1>

        <p className="mt-4 text-base text-obs-accent-hi sm:text-lg">
          5v5 对战 · 160 位英雄
        </p>

        <div className="mt-8 flex flex-wrap items-center gap-3.5">
          <button
            type="button"
            onClick={props.onWatchTrailer}
            className="inline-flex cursor-pointer items-center gap-2.5 bg-gradient-to-b from-obs-accent-hi to-obs-accent px-6 py-3.5 text-sm font-bold tracking-wider text-obs-bg transition [clip-path:polygon(12px_0,100%_0,100%_calc(100%-12px),calc(100%-12px)_100%,0_100%,0_12px)] hover:brightness-110"
          >
            <Play className="h-4 w-4 fill-current" />
            观看实机演示
          </button>

          <a
            href={`${props.dlBase}/${primary.file}`}
            className="inline-flex items-center gap-2 border border-sprout/50 bg-obs-cta/90 px-5 py-3.5 text-sm font-semibold text-text backdrop-blur-sm transition hover:border-sprout hover:bg-moss/40"
          >
            <Download className="h-4 w-4 text-sprout" />
            <span>{primary.label}</span>
          </a>

          <a
            {...link("/heroes")}
            className="inline-flex items-center gap-2 border border-obs-rim bg-obs-hi/80 px-5 py-3.5 text-sm font-medium text-dim backdrop-blur-sm transition hover:border-obs-rim-hi hover:text-text"
          >
            <span>全部英雄</span>
            <ArrowRight className="h-4 w-4" />
          </a>
        </div>

        <p className="mt-5 flex flex-wrap items-center gap-x-4 gap-y-1 text-xs text-dim">
          <a {...link("/#download")} className="transition hover:text-obs-accent-hi">
            Windows · macOS · iOS
          </a>
          <span className="text-obs-rim">·</span>
          <a {...link("/register")} className="text-sprout transition hover:text-obs-accent-hi">
            注册账号
          </a>
        </p>
      </div>
    </section>
  );
}

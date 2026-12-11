import { RotateCcw, Volume2, VolumeX } from "lucide-react";
import { type RefObject, useEffect, useState } from "react";
import { SectionHeader } from "../ui/obsidian.tsx";

export interface Chapter {
  id: string;
  label: string;
  time: number;
}

const DEFAULT_CHAPTERS: readonly Chapter[] = [
  { id: "01", label: "月境觉醒", time: 0 },
  { id: "02", label: "三路交锋", time: 3.25 },
  { id: "03", label: "大龙团战", time: 21.9 },
  { id: "04", label: "月心破局", time: 32.55 },
];

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null;
}

function parseChapters(raw: unknown): Chapter[] {
  const list = Array.isArray(raw)
    ? raw
    : isRecord(raw) && Array.isArray(raw.chapters)
      ? raw.chapters
      : [];
  const parsed: Chapter[] = [];
  for (let i = 0; i < list.length; i += 1) {
    const item = list[i];
    if (!isRecord(item)) continue;
    const idRaw = typeof item.id === "string" ? item.id : typeof item.num === "string" ? item.num : `0${i + 1}`;
    const titleRaw =
      typeof item.label === "string" ? item.label : typeof item.title === "string" ? item.title : "";
    const labelRaw = titleRaw.startsWith(`${idRaw} `) ? titleRaw.slice(idRaw.length + 1) : titleRaw;
    const timeRaw =
      typeof item.time === "number" ? item.time : typeof item.time_s === "number" ? item.time_s : Number.NaN;
    if (labelRaw.length > 0 && Number.isFinite(timeRaw) && timeRaw >= 0) {
      parsed.push({ id: idRaw, label: labelRaw, time: timeRaw });
    }
  }
  return parsed;
}

function formatTime(seconds: number): string {
  const whole = Math.max(0, Math.floor(seconds));
  const mins = Math.floor(whole / 60);
  const secs = whole % 60;
  return `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}`;
}

export function CinemaReel(props: {
  reelRef: RefObject<HTMLElement | null>;
  videoRef: RefObject<HTMLVideoElement | null>;
  mediaBase: string;
}) {
  const base = import.meta.env.BASE_URL;
  const [chapters, setChapters] = useState<readonly Chapter[]>(DEFAULT_CHAPTERS);
  const [currentTime, setCurrentTime] = useState(0);
  const [muted, setMuted] = useState(false);

  useEffect(() => {
    let active = true;
    const controller = new AbortController();
    fetch(`${base}trailer-chapters.json`, { signal: controller.signal })
      .then((res) => (res.ok ? res.json() : Promise.reject(new Error("fetch failed"))))
      .then((data: unknown) => {
        if (!active) return;
        const next = parseChapters(data);
        if (next.length > 0) setChapters(next);
      })
      .catch(() => {});
    return () => {
      active = false;
      controller.abort();
    };
  }, [base]);

  let activeChapter = 0;
  for (let i = 0; i < chapters.length; i += 1) {
    const ch = chapters[i];
    if (ch !== undefined && currentTime + 0.15 >= ch.time) {
      activeChapter = i;
    }
  }

  function toggleMute() {
    const video = props.videoRef.current;
    if (video === null) return;
    const next = !video.muted;
    video.muted = next;
    setMuted(next);
  }

  function replayTrailer() {
    const video = props.videoRef.current;
    if (video === null) return;
    video.currentTime = 0;
    setCurrentTime(0);
    video.muted = false;
    setMuted(false);
    void video.play().catch(() => {});
  }

  function jumpToChapter(time: number) {
    const video = props.videoRef.current;
    if (video === null) return;
    video.currentTime = time;
    setCurrentTime(time);
    video.muted = false;
    setMuted(false);
    void video.play().catch(() => {});
  }

  return (
    <section id="reel" ref={props.reelRef} className="border-b border-obs-rim/70 bg-obs-bg py-16 sm:py-20">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title="实机演示"
          right={
            <div className="flex flex-wrap items-center gap-2.5">
              <button
                type="button"
                aria-pressed={!muted}
                onClick={toggleMute}
                className="inline-flex cursor-pointer items-center gap-1.5 border border-obs-rim bg-obs-hi px-3.5 py-2 text-xs font-medium text-text transition hover:border-obs-rim-hi"
              >
                {muted ? <VolumeX className="h-3.5 w-3.5 text-bad" /> : <Volume2 className="h-3.5 w-3.5 text-sprout" />}
                {muted ? "开启声音" : "静音"}
              </button>
              <button
                type="button"
                onClick={replayTrailer}
                className="inline-flex cursor-pointer items-center gap-1.5 border border-obs-rim bg-obs-hi px-3.5 py-2 text-xs font-medium text-text transition hover:border-obs-accent hover:text-obs-accent-hi"
              >
                <RotateCcw className="h-3.5 w-3.5" />
                重播
              </button>
            </div>
          }
        />

        <div className="mt-6 bg-obs-accent/70 p-px shadow-2xl shadow-black/75 [clip-path:polygon(16px_0,100%_0,100%_calc(100%-16px),calc(100%-16px)_100%,0_100%,0_16px)]">
          <div className="relative aspect-video overflow-hidden bg-slot [clip-path:polygon(15px_0,100%_0,100%_calc(100%-15px),calc(100%-15px)_100%,0_100%,0_15px)]">
            <video
              ref={props.videoRef}
              src={`${props.mediaBase}/trailer.mp4`}
              poster={`${props.mediaBase}/trailer-poster.jpg`}
              controls
              playsInline
              preload="metadata"
              onTimeUpdate={(event) => setCurrentTime(event.currentTarget.currentTime)}
              onVolumeChange={(event) => setMuted(event.currentTarget.muted)}
              className="block h-full w-full bg-slot object-cover"
            />
          </div>
        </div>

        <div role="group" aria-label="章节" className="mt-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          {chapters.map((ch, idx) => {
            const active = idx === activeChapter;
            return (
              <button
                key={ch.id}
                type="button"
                aria-current={active ? "true" : undefined}
                onClick={() => jumpToChapter(ch.time)}
                className={`relative flex cursor-pointer items-center justify-between gap-3 border px-4 py-3 text-left transition ${
                  active
                    ? "border-obs-accent bg-obs-top/80 text-obs-accent-hi"
                    : "border-obs-rim bg-obs-hi/80 text-text hover:border-obs-rim-hi"
                }`}
              >
                {active && <span className="absolute inset-x-0 top-0 h-0.5 bg-obs-accent" />}
                <div className="flex min-w-0 items-baseline gap-2.5">
                  <span className="font-mono text-xs font-bold text-obs-accent tabular-nums">{ch.id}</span>
                  <span className="truncate font-serif text-sm font-semibold">{ch.label}</span>
                </div>
                <span className={`font-mono text-xs tabular-nums ${active ? "text-sprout" : "text-dim"}`}>
                  {formatTime(ch.time)}
                </span>
              </button>
            );
          })}
        </div>
      </div>
    </section>
  );
}

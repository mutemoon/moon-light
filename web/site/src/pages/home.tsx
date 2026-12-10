import { useEffect, useRef, useState } from "react";
import { heroes } from "../game.ts";
import { link } from "../router.ts";

const KEYS = ["Q", "W", "E", "R"] as const;

interface Chapter {
  id: string;
  label: string;
  time: number;
}

const DEFAULT_CHAPTERS: readonly Chapter[] = [
  { id: "01", label: "月境觉醒", time: 0 },
  { id: "02", label: "三路交锋", time: 3.2 },
  { id: "03", label: "大龙团战", time: 21.0 },
  { id: "04", label: "月心破局", time: 31.2 },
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
      typeof item.label === "string"
        ? item.label
        : typeof item.title === "string"
          ? item.title
          : "";
    const labelRaw = titleRaw.startsWith(`${idRaw} `) ? titleRaw.slice(idRaw.length + 1) : titleRaw;
    const timeRaw =
      typeof item.time === "number"
        ? item.time
        : typeof item.time_s === "number"
          ? item.time_s
          : Number.NaN;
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

export function Home() {
  const hero = heroes.warden;
  const base = import.meta.env.BASE_URL;
  const dlBase = (
    (import.meta.env.VITE_DOWNLOAD_BASE as string | undefined) ||
    `${base}download`
  ).replace(/\/+$/, "");
  const mediaBase = (
    (import.meta.env.VITE_MEDIA_BASE as string | undefined) || base.replace(/\/+$/, "")
  ).replace(/\/+$/, "");

  const reelRef = useRef<HTMLElement | null>(null);
  const videoRef = useRef<HTMLVideoElement | null>(null);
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

  function watchTrailer() {
    reelRef.current?.scrollIntoView({ behavior: "smooth", block: "start" });
    const video = videoRef.current;
    if (video === null) return;
    video.muted = false;
    setMuted(false);
    void video.play().catch(() => {});
  }

  function toggleMute() {
    const video = videoRef.current;
    if (video === null) return;
    const next = !video.muted;
    video.muted = next;
    setMuted(next);
  }

  function replayTrailer() {
    const video = videoRef.current;
    if (video === null) return;
    video.currentTime = 0;
    setCurrentTime(0);
    video.muted = false;
    setMuted(false);
    void video.play().catch(() => {});
  }

  function jumpToChapter(time: number) {
    const video = videoRef.current;
    if (video === null) return;
    video.currentTime = time;
    setCurrentTime(time);
    video.muted = false;
    setMuted(false);
    void video.play().catch(() => {});
  }

  return (
    <>
      <section className="cover">
        <div className="cover-text">
          <h1>月光</h1>
          <p className="lead">160 位英雄，全代码雕刻的东方月影战场。</p>
          <p>
            零外部美术资产，SDF 雕刻与 Vulkan 单一管线直出。五对五方图对决、双形态切换、真实地形遮挡，每一击破招与团战碰撞皆由实时演算呈现。
          </p>
          <p className="row">
            <button type="button" className="button cta" onClick={watchTrailer}>
              观看实机宣传片
            </button>
            <a className="button" href={`${dlBase}/moon-light-windows.zip`}>
              下载 Windows 版
            </a>
            <a className="button quiet" href={`${dlBase}/moon-light-mac.zip`}>
              下载 Mac 版
            </a>
            <a className="button quiet" href={`${dlBase}/moon-light-ios.ipa`}>
              下载 iOS 版 (IPA)
            </a>
          </p>
          <p className="dim">
            Windows 10 以上，显卡支持 Vulkan 1.3。Mac 要 Apple 芯片、macOS 27 以上。iOS 需用 Sideloadly 侧载安装 IPA。先<a {...link("/register")}>注册账号</a>。
          </p>
        </div>
        <img src={`${base}warden.jpg`} alt={`${hero.name}，${hero.title}，身上的裂痕透出窑火`} width="520" height="520" />
      </section>
      <section className="reel" id="reel" ref={reelRef}>
        <div className="reel-head">
          <div>
            <p className="reel-kicker">实机演算影院</p>
            <h2>
              月影破局
              <small>160 位英雄 · 全代码雕刻 · 实录声效</small>
            </h2>
          </div>
          <div className="reel-actions">
            <button type="button" className="button quiet" aria-pressed={!muted} onClick={toggleMute}>
              {muted ? "开启声音" : "静音"}
            </button>
            <button type="button" className="button quiet" onClick={replayTrailer}>
              重播
            </button>
          </div>
        </div>
        <div className="reel-frame">
          <video
            ref={videoRef}
            src={`${mediaBase}/trailer.mp4`}
            poster={`${mediaBase}/trailer-poster.jpg`}
            controls
            playsInline
            preload="metadata"
            onTimeUpdate={(e) => setCurrentTime(e.currentTarget.currentTime)}
            onVolumeChange={(e) => setMuted(e.currentTarget.muted)}
          />
        </div>
        <div className="reel-chapters" role="group" aria-label="宣传片章节">
          {chapters.map((ch, i) => (
            <button
              key={ch.id}
              type="button"
              className={i === activeChapter ? "chapter active" : "chapter"}
              aria-current={i === activeChapter ? "true" : undefined}
              onClick={() => jumpToChapter(ch.time)}
            >
              <span className="chapter-num">{ch.id}</span>
              <span className="chapter-label">{ch.label}</span>
              <span className="chapter-time">{formatTime(ch.time)}</span>
            </button>
          ))}
        </div>
      </section>
      <section className="hero">
        <div>
          <h2>
            {hero.name}
            <small>
              {hero.title}，{hero.role}
            </small>
          </h2>
          <p>
            <b>{hero.passive.name}</b>
            {hero.passive.text}
          </p>
          <dl>
            {hero.abilities.map((a, i) => (
              <div key={a.name}>
                <dt>
                  <kbd>{KEYS[i]}</kbd>
                  {a.name}
                </dt>
                <dd>{a.text}</dd>
              </div>
            ))}
          </dl>
        </div>
        <img src={`${base}warden-stand.jpg`} alt={`${hero.name}全身`} width="520" height="520" loading="lazy" />
      </section>
      <section className="field">
        <img src={`${base}base.jpg`} alt="蓝方基地：月心与高塔" width="790" height="440" loading="lazy" />
        <p>所有造型、地形、特效都由代码雕成。</p>
      </section>
    </>
  );
}

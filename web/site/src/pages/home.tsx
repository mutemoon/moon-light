import { useRef } from "react";
import { CinemaReel } from "../home/cinema-reel.tsx";
import { ClientGallery } from "../home/client-gallery.tsx";
import { DownloadHub } from "../home/download-hub.tsx";
import { FeaturedRoster } from "../home/featured-roster.tsx";
import { HeroBanner } from "../home/hero-banner.tsx";
import { TiersPreview } from "../home/tiers-preview.tsx";
import { WorldBattlefield } from "../home/world-battlefield.tsx";

export function Home() {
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

  function watchTrailer() {
    reelRef.current?.scrollIntoView({ behavior: "smooth", block: "start" });
    const video = videoRef.current;
    if (video === null) return;
    video.muted = false;
    void video.play().catch(() => {});
  }

  return (
    <>
      <HeroBanner onWatchTrailer={watchTrailer} dlBase={dlBase} mediaBase={mediaBase} />
      <CinemaReel reelRef={reelRef} videoRef={videoRef} mediaBase={mediaBase} />
      <FeaturedRoster />
      <WorldBattlefield />
      <ClientGallery />
      <DownloadHub dlBase={dlBase} />
      <TiersPreview />
    </>
  );
}

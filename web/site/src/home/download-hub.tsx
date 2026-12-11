import { Download, Laptop, Monitor, Smartphone } from "lucide-react";
import { useEffect, useState } from "react";
import { link } from "../router.ts";
import { detectPlatform, ObsidianCard, type PlatformKind, SectionHeader } from "../ui/obsidian.tsx";

const PLATFORMS: readonly {
  key: PlatformKind;
  name: string;
  file: string;
  button: string;
  icon: typeof Monitor;
  req: string;
  note: string;
}[] = [
  {
    key: "windows",
    name: "Windows",
    file: "moon-light-windows.zip",
    button: "下载 Windows 版",
    icon: Monitor,
    req: "Windows 10 / 11，显卡支持 Vulkan 1.3",
    note: "解压后运行 moba.exe；首次运行可能需要等待资源准备。",
  },
  {
    key: "mac",
    name: "macOS",
    file: "moon-light-mac.zip",
    button: "下载 Mac 版",
    icon: Laptop,
    req: "Apple 芯片，macOS 27 及以上",
    note: "首次打开会在本机生成资源，之后直接进入。",
  },
  {
    key: "ios",
    name: "iOS",
    file: "moon-light-ios.ipa",
    button: "下载 iOS 版",
    icon: Smartphone,
    req: "iPhone / iPad",
    note: "需使用 Sideloadly 或 AltStore 侧载安装 IPA。",
  },
] as const;

export function DownloadHub(props: { dlBase: string }) {
  const [detected, setDetected] = useState<PlatformKind>("windows");

  useEffect(() => {
    setDetected(detectPlatform());
  }, []);

  return (
    <section id="download" className="border-b border-obs-rim/70 bg-obs-bg py-16 sm:py-20">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <SectionHeader
          title="下载"
          right={
            <a
              {...link("/register")}
              className="border border-sprout/45 bg-obs-cta px-4 py-2 text-xs font-medium text-sprout transition hover:border-sprout hover:text-text"
            >
              注册账号
            </a>
          }
        />

        <div className="mt-6 grid gap-5 lg:grid-cols-3">
          {PLATFORMS.map((item) => {
            const Icon = item.icon;
            const current = item.key === detected;
            return (
              <ObsidianCard key={item.key} accent={current}>
                <div className="flex h-full flex-col justify-between p-6">
                  <div>
                    <div className="flex items-center justify-between gap-3">
                      <span
                        className={`inline-flex h-10 w-10 items-center justify-center border ${
                          current
                            ? "border-obs-accent bg-obs-accent/20 text-obs-accent-hi"
                            : "border-obs-rim bg-obs-top text-sprout"
                        }`}
                      >
                        <Icon className="h-5 w-5" />
                      </span>
                      {current && (
                        <span className="border border-obs-accent/60 bg-obs-accent/15 px-2.5 py-0.5 text-[11px] font-medium text-obs-accent-hi">
                          当前设备
                        </span>
                      )}
                    </div>

                    <h3 className="mt-4 font-serif text-2xl font-bold text-text">{item.name}</h3>
                    <p className="mt-3 text-xs text-text/90">{item.req}</p>
                    <p className="mt-1.5 text-xs leading-relaxed text-dim">{item.note}</p>
                  </div>

                  <a
                    href={`${props.dlBase}/${item.file}`}
                    className={`mt-6 inline-flex w-full items-center justify-center gap-2 py-3 text-sm font-bold transition [clip-path:polygon(10px_0,100%_0,100%_calc(100%-10px),calc(100%-10px)_100%,0_100%,0_10px)] ${
                      current
                        ? "bg-gradient-to-b from-obs-accent-hi to-obs-accent text-obs-bg hover:brightness-110"
                        : "border border-moss-hi/70 bg-moss/45 text-text hover:bg-moss/70"
                    }`}
                  >
                    <Download className="h-4 w-4" />
                    {item.button}
                  </a>
                </div>
              </ObsidianCard>
            );
          })}
        </div>
      </div>
    </section>
  );
}

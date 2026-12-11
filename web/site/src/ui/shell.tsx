import type { Account } from "@moon/proto/gen";
import { Download, Menu, User, X } from "lucide-react";
import { type ReactNode, useEffect, useState } from "react";
import { api } from "../api.ts";
import { link, usePath } from "../router.ts";
import { MoonMark } from "./obsidian.tsx";

const NAV_ITEMS = [
  { path: "/", label: "首页" },
  { path: "/heroes", label: "英雄" },
  { path: "/ranks", label: "排行" },
  { path: "/record", label: "战绩" },
  { path: "/feedback", label: "反馈" },
] as const;

export function Shell(props: { children: ReactNode }) {
  const path = usePath();
  const base = import.meta.env.BASE_URL;
  const dlBase = (
    (import.meta.env.VITE_DOWNLOAD_BASE as string | undefined) ||
    `${base}download`
  ).replace(/\/+$/, "");

  const [menuOpen, setMenuOpen] = useState(false);
  const [account, setAccount] = useState<Account | null>(null);

  useEffect(() => {
    setMenuOpen(false);
  }, [path]);

  useEffect(() => {
    let active = true;
    api("me", {})
      .then((me) => {
        if (active) setAccount(me);
      })
      .catch(() => {
        if (active) setAccount(null);
      });
    return () => {
      active = false;
    };
  }, [path]);

  return (
    <div className="flex min-h-screen flex-col bg-obs-bg text-text">
      <header className="sticky top-0 z-40 border-b border-obs-rim/80 bg-obs-bg/90 backdrop-blur-md">
        <div className="mx-auto flex h-16 max-w-7xl items-center justify-between gap-4 px-4 sm:px-6 lg:px-8">
          <div className="flex items-center gap-8">
            <a {...link("/")} className="flex items-center gap-2.5 focus-visible:outline-none">
              <MoonMark className="h-7 w-7" />
              <span className="font-serif text-xl font-bold tracking-[0.25em] text-text">月光</span>
            </a>

            <nav aria-label="主导航" className="hidden items-center gap-1 md:flex">
              {NAV_ITEMS.map((item) => {
                const active = path === item.path;
                return (
                  <a
                    key={item.path}
                    {...link(item.path)}
                    aria-current={active ? "page" : undefined}
                    className={`relative px-3.5 py-2 text-sm font-medium transition ${
                      active ? "text-obs-accent-hi" : "text-dim hover:text-text"
                    }`}
                  >
                    {item.label}
                    {active && <span className="absolute inset-x-3 -bottom-[17px] h-0.5 bg-obs-accent" />}
                  </a>
                );
              })}
            </nav>
          </div>

          <div className="hidden items-center gap-3 md:flex">
            {account !== null ? (
              <a
                {...link("/record")}
                className="inline-flex items-center gap-2 border border-obs-rim bg-obs-hi px-3 py-1.5 text-xs font-medium text-sprout transition hover:border-obs-rim-hi hover:text-text"
              >
                <User className="h-3.5 w-3.5 text-obs-accent" />
                <span>{account.name}</span>
              </a>
            ) : (
              <a
                {...link("/login")}
                className="inline-flex items-center border border-obs-rim bg-obs-hi/80 px-3.5 py-1.5 text-xs font-medium text-dim transition hover:border-obs-rim-hi hover:text-text"
              >
                登录
              </a>
            )}

            <a
              {...link("/#download")}
              className="inline-flex items-center gap-1.5 bg-gradient-to-b from-obs-accent-hi to-obs-accent px-4 py-2 text-xs font-bold tracking-wider text-obs-bg transition [clip-path:polygon(8px_0,100%_0,100%_calc(100%-8px),calc(100%-8px)_100%,0_100%,0_8px)] hover:brightness-110"
            >
              <Download className="h-3.5 w-3.5" />
              下载
            </a>
          </div>

          <button
            type="button"
            onClick={() => setMenuOpen((prev) => !prev)}
            aria-expanded={menuOpen}
            aria-label={menuOpen ? "关闭菜单" : "打开菜单"}
            className="inline-flex h-9 w-9 items-center justify-center border border-obs-rim bg-obs-hi text-dim transition hover:border-obs-rim-hi hover:text-text md:hidden"
          >
            {menuOpen ? <X className="h-5 w-5" /> : <Menu className="h-5 w-5" />}
          </button>
        </div>

        {menuOpen && (
          <div className="border-t border-obs-rim bg-obs-hi/98 px-4 py-4 md:hidden">
            <nav aria-label="移动端导航" className="grid gap-1">
              {NAV_ITEMS.map((item) => {
                const active = path === item.path;
                return (
                  <a
                    key={item.path}
                    {...link(item.path)}
                    aria-current={active ? "page" : undefined}
                    className={`flex items-center justify-between border px-3.5 py-2.5 text-sm font-medium ${
                      active
                        ? "border-obs-accent/50 bg-obs-accent/10 text-obs-accent-hi"
                        : "border-transparent text-dim hover:bg-obs-top/60 hover:text-text"
                    }`}
                  >
                    <span>{item.label}</span>
                  </a>
                );
              })}
            </nav>
            <div className="mt-4 grid grid-cols-2 gap-2.5 border-t border-obs-rim pt-4">
              {account !== null ? (
                <a
                  {...link("/record")}
                  className="inline-flex items-center justify-center gap-1.5 border border-obs-rim bg-obs-top px-3 py-2 text-xs font-medium text-sprout"
                >
                  <User className="h-3.5 w-3.5" />
                  {account.name}
                </a>
              ) : (
                <a
                  {...link("/login")}
                  className="inline-flex items-center justify-center border border-obs-rim bg-obs-top px-3 py-2 text-xs font-medium text-text"
                >
                  登录 / 注册
                </a>
              )}
              <a
                {...link("/#download")}
                className="inline-flex items-center justify-center gap-1.5 bg-gradient-to-b from-obs-accent-hi to-obs-accent px-3 py-2 text-xs font-bold text-obs-bg"
              >
                <Download className="h-3.5 w-3.5" />
                下载
              </a>
            </div>
          </div>
        )}
      </header>

      <main className="flex-1">{props.children}</main>

      <footer className="border-t border-obs-rim/80 bg-obs-bg py-10">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-6 px-4 text-xs text-dim sm:px-6 lg:px-8">
          <div className="flex items-center gap-2.5">
            <MoonMark className="h-6 w-6" />
            <span className="font-serif text-base font-bold tracking-[0.22em] text-text">月光</span>
          </div>

          <div className="flex flex-wrap items-center gap-x-6 gap-y-2">
            <a {...link("/heroes")} className="transition hover:text-text">
              英雄
            </a>
            <a {...link("/ranks")} className="transition hover:text-text">
              排行
            </a>
            <a {...link("/record")} className="transition hover:text-text">
              战绩
            </a>
            <a {...link("/feedback")} className="transition hover:text-text">
              反馈
            </a>
            <a href={`${dlBase}/moon-light-windows.zip`} className="transition hover:text-obs-accent-hi">
              Windows
            </a>
            <a href={`${dlBase}/moon-light-mac.zip`} className="transition hover:text-obs-accent-hi">
              macOS
            </a>
            <a href={`${dlBase}/moon-light-ios.ipa`} className="transition hover:text-obs-accent-hi">
              iOS
            </a>
            <a {...link("/register")} className="text-sprout transition hover:text-obs-accent-hi">
              注册
            </a>
          </div>
        </div>
      </footer>
    </div>
  );
}

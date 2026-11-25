import { type MouseEvent, useSyncExternalStore } from "react";

const CHANGED = "moon:navigate";

const subscribe = (listener: () => void) => {
  addEventListener("popstate", listener);
  addEventListener(CHANGED, listener);
  return () => {
    removeEventListener("popstate", listener);
    removeEventListener(CHANGED, listener);
  };
};

const BASE = import.meta.env.BASE_URL.replace(/\/$/, "");
const current = () => (location.pathname.startsWith(BASE) ? location.pathname.slice(BASE.length) : location.pathname) || "/";

export const usePath = () => useSyncExternalStore(subscribe, current);

export function go(path: string): void {
  history.pushState(null, "", BASE + path);
  scrollTo(0, 0);
  dispatchEvent(new Event(CHANGED));
}

export const link = (path: string) => ({
  href: BASE + path,
  onClick: (event: MouseEvent) => {
    if (event.metaKey || event.ctrlKey || event.shiftKey) return;
    event.preventDefault();
    go(path);
  },
});

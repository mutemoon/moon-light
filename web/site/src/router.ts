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
const currentPath = () => (location.pathname.startsWith(BASE) ? location.pathname.slice(BASE.length) : location.pathname) || "/";
const currentSearch = () => location.search;

export const usePath = () => useSyncExternalStore(subscribe, currentPath);
export const useSearch = () => useSyncExternalStore(subscribe, currentSearch);

export function go(path: string): void {
  const hashIndex = path.indexOf("#");
  const hash = hashIndex >= 0 ? path.slice(hashIndex + 1) : "";
  history.pushState(null, "", BASE + path);
  dispatchEvent(new Event(CHANGED));
  if (hash.length > 0) {
    requestAnimationFrame(() => {
      document.getElementById(hash)?.scrollIntoView({ behavior: "smooth", block: "start" });
    });
    return;
  }
  scrollTo(0, 0);
}

export const link = (path: string) => ({
  href: BASE + path,
  onClick: (event: MouseEvent) => {
    if (event.metaKey || event.ctrlKey || event.shiftKey) return;
    event.preventDefault();
    go(path);
  },
});

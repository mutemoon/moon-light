import type { ReactElement } from "react";
import { Forgot, Login, Register, Reset, Verify } from "./pages/account.tsx";
import { Feedback } from "./pages/feedback.tsx";
import { Heroes } from "./pages/heroes.tsx";
import { Home } from "./pages/home.tsx";
import { Ranks } from "./pages/ranks.tsx";
import { Record } from "./pages/record.tsx";
import { link, usePath } from "./router.ts";
import { ObsidianCard } from "./ui/obsidian.tsx";
import { Shell } from "./ui/shell.tsx";

const PAGES: { [path: string]: () => ReactElement } = {
  "/": Home,
  "/heroes": Heroes,
  "/ranks": Ranks,
  "/record": Record,
  "/feedback": Feedback,
  "/login": Login,
  "/register": Register,
  "/verify": Verify,
  "/forgot": Forgot,
  "/reset": Reset,
};

function NotFound() {
  return (
    <div className="mx-auto max-w-md px-4 py-24 text-center">
      <ObsidianCard>
        <div className="p-8">
          <h1 className="font-serif text-2xl font-bold text-text">找不到这个页面</h1>
          <a
            {...link("/")}
            className="mt-6 inline-block bg-gradient-to-b from-obs-accent-hi to-obs-accent px-5 py-2.5 text-xs font-bold text-obs-bg"
          >
            返回首页
          </a>
        </div>
      </ObsidianCard>
    </div>
  );
}

export function App() {
  const path = usePath();
  const Page = PAGES[path];
  return <Shell>{Page === undefined ? <NotFound /> : <Page />}</Shell>;
}

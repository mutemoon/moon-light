import type { ReactElement } from "react";
import { Forgot, Login, Register, Reset, Verify } from "./pages/account.tsx";
import { Home } from "./pages/home.tsx";
import { LobbyPage } from "./pages/lobby.tsx";
import { Ranks } from "./pages/ranks.tsx";
import { link, usePath } from "./router.ts";

const PAGES: Record<string, () => ReactElement> = {
  "/": Home,
  "/lobby": LobbyPage,
  "/ranks": Ranks,
  "/login": Login,
  "/register": Register,
  "/verify": Verify,
  "/forgot": Forgot,
  "/reset": Reset,
};

export function App() {
  const path = usePath();
  const Page = PAGES[path];
  return (
    <>
      <header className="bar">
        <a className="mark" {...link("/")}>
          月境
        </a>
        <nav>
          <a aria-current={path === "/lobby" ? "page" : undefined} {...link("/lobby")}>
            大厅
          </a>
          <a aria-current={path === "/ranks" ? "page" : undefined} {...link("/ranks")}>
            排行
          </a>
        </nav>
      </header>
      <main>{Page === undefined ? <p className="empty">这里什么都没有。</p> : <Page />}</main>
    </>
  );
}

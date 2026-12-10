import { heroes } from "../game.ts";
import { link } from "../router.ts";

const KEYS = ["Q", "W", "E", "R"] as const;

export function Home() {
  const hero = heroes.warden;
  const dlBase = (
    (import.meta.env.VITE_DOWNLOAD_BASE as string | undefined) ||
    `${import.meta.env.BASE_URL}download`
  ).replace(/\/+$/, "");
  return (
    <>
      <section className="cover">
        <div className="cover-text">
          <h1>月光</h1>
          <p className="lead">{hero.lore}</p>
          <p>五对五。一张对称的方图，三条路，两座月心。挨的打会变成你的弹药。</p>
          <p className="row">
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
        <img src={`${import.meta.env.BASE_URL}warden.jpg`} alt={`${hero.name}，${hero.title}，身上的裂痕透出窑火`} width="520" height="520" />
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
        <img src={`${import.meta.env.BASE_URL}warden-stand.jpg`} alt={`${hero.name}全身`} width="520" height="520" loading="lazy" />
      </section>
      <section className="field">
        <img src={`${import.meta.env.BASE_URL}base.jpg`} alt="蓝方基地：月心与高塔" width="790" height="440" loading="lazy" />
        <p>所有造型、地形、特效都由代码雕成。</p>
      </section>
    </>
  );
}

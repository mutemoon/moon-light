import { heroes } from "../game.ts";
import { link } from "../router.ts";

const KEYS = ["Q", "W", "E", "R"] as const;

export function Home() {
  const hero = heroes.warden;
  return (
    <>
      <section className="cover">
        <div className="cover-text">
          <h1>月境</h1>
          <p className="lead">{hero.lore}</p>
          <p>五对五。一张对称的方图，三条路，两座月心。挨的打会变成你的弹药。</p>
          <a className="button" {...link("/register")}>
            注册账号
          </a>
        </div>
        <img src="/warden.jpg" alt={`${hero.name}，${hero.title}，身上的裂痕透出窑火`} width="520" height="520" />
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
        <img src="/warden-stand.jpg" alt={`${hero.name}全身`} width="520" height="520" loading="lazy" />
      </section>
      <section className="field">
        <img src="/base.jpg" alt="蓝方基地：月心与高塔" width="790" height="440" loading="lazy" />
        <p>所有造型、地形、特效都由代码雕成。</p>
      </section>
    </>
  );
}

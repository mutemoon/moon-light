"""Automated tactical behavior auditor & Chinese match timeline reporter for PolicyV2."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
import torch

HERE = Path(__file__).resolve().parent
PY_ROOT = HERE.parent
if str(PY_ROOT) not in sys.path:
    sys.path.insert(0, str(PY_ROOT))

from moonrl import MoonEnv  # noqa: E402
from moonrl.policy_v2 import (  # noqa: E402
    ATTACK,
    ATTACK_MOVE,
    BLINK,
    E,
    MOVE,
    NOOP,
    POTION,
    Q,
    R,
    RECALL,
    STOP,
    W,
    load_v2,
)

# Observation layout constants synchronized with `src/rl/env.zig`
VIEW_DIST = 2000.0
TIME_SCALE = 1800.0
SELF_ALIVE = 0
SELF_HP = 1
SELF_MP = 3
SELF_LVL = 5
SELF_POT = 63
SELF_KILLS = 66
SELF_DEATHS = 67
SELF_CS = 68
SELF_SHARD = 85
SELF_GRIT = 86

GLOB_TIME = 96

OFF_HERO = 112
HERO_F = 24
FOE_HERO_ACTIVE = OFF_HERO + 5 * HERO_F + 0
FOE_HERO_VIS = OFF_HERO + 5 * HERO_F + 1
FOE_HERO_ALIVE = OFF_HERO + 5 * HERO_F + 3
FOE_HERO_HP = OFF_HERO + 5 * HERO_F + 6

OFF_STRUCT = 352
STRUCT_F = 4
STRUCT_N = 30

OFF_ENT = 472
ENT_F = 48
ENT_N = 24
ENT_PRESENT = 0
ENT_DIST = 3
ENT_FOE = 5
ENT_HERO = 7
ENT_TOWER = 11
ENT_HP = 15
ENT_AGGRO = 19

HERO_CN = {"shard": "缺", "grit": "砺"}
SKILL_NAMES = {Q: "Q", W: "W", E: "E", R: "R"}


def fmt_mmss(sec: float) -> str:
    s = max(0, int(round(sec)))
    return f"{s // 60:02d}:{s % 60:02d}"


def obs_context(obs: np.ndarray) -> dict:
    """Extract readable combat & spatial context from a single seat observation vector."""
    t_sec = float(obs[GLOB_TIME]) * TIME_SCALE
    hp = float(obs[SELF_HP])
    mp = float(obs[SELF_MP])
    lvl = int(round(float(obs[SELF_LVL]) * 18.0))
    cs = int(round(float(obs[SELF_CS]) * 200.0))
    kills = int(round(float(obs[SELF_KILLS]) * 10.0))
    deaths = int(round(float(obs[SELF_DEATHS]) * 10.0))
    pots = int(round(float(obs[SELF_POT]) * 3.0))
    hero = "shard" if obs[SELF_SHARD] > 0.5 else ("grit" if obs[SELF_GRIT] > 0.5 else "other")

    ents = obs[OFF_ENT : OFF_ENT + ENT_N * ENT_F].reshape(ENT_N, ENT_F)
    present = ents[:, ENT_PRESENT] > 0.5
    is_foe = present & (ents[:, ENT_FOE] > 0.5)
    foe_any = bool(is_foe.any())

    foe_hero_rows = is_foe & (ents[:, ENT_HERO] > 0.5)
    foe_hero_vis = bool(foe_hero_rows.any()) or (obs[FOE_HERO_VIS] > 0.5 and obs[FOE_HERO_ALIVE] > 0.5)
    foe_hero_dist = float("inf")
    foe_hero_hp = float(obs[FOE_HERO_HP]) if (obs[FOE_HERO_VIS] > 0.5 and obs[FOE_HERO_ALIVE] > 0.5) else None
    if foe_hero_rows.any():
        dists = ents[:, ENT_DIST] * VIEW_DIST
        idx = int(np.flatnonzero(foe_hero_rows)[np.argmin(dists[foe_hero_rows])])
        foe_hero_dist = float(dists[idx])
        foe_hero_hp = float(ents[idx, ENT_HP])

    structs = obs[OFF_STRUCT : OFF_STRUCT + STRUCT_N * STRUCT_F].reshape(STRUCT_N, STRUCT_F)
    tower_aggro = bool((structs[15:, 3] > 0.5).any())
    if not tower_aggro and is_foe.any():
        tower_aggro = bool((is_foe & (ents[:, ENT_TOWER] > 0.5) & (ents[:, ENT_AGGRO] > 0.5)).any())

    return {
        "alive": bool(obs[SELF_ALIVE] > 0.5),
        "t_sec": t_sec,
        "hp": hp,
        "mp": mp,
        "lvl": lvl,
        "cs": cs,
        "kills": kills,
        "deaths": deaths,
        "pots": pots,
        "hero": hero,
        "foe_any": foe_any,
        "foe_hero_vis": foe_hero_vis,
        "foe_hero_dist": foe_hero_dist,
        "foe_hero_hp": foe_hero_hp,
        "tower_aggro": tower_aggro,
    }


class EpisodeTracker:
    """Step-by-step behavioral tracker & timeline builder for one SOLO episode."""

    def __init__(self, matchup: str = "", h0: str = "shard", h1: str = "grit", record_events: bool = True):
        self.matchup = matchup
        self.h0 = h0
        self.h1 = h1
        self.record_events = record_events

        self.steps = 0
        self.alive_steps = 0
        self.idle_steps = 0
        self.casts = [0, 0, 0, 0, 0]  # Q, W, E, R, BLINK

        self.first_contact_s: float | None = None
        self.last_lvl = 1

        self.bk_events: list[dict] = []
        self.qwe_total = 0
        self.qwe_vis = 0
        self.r_events: list[dict] = []
        self.pot_events: list[dict] = []
        self.rec_events: list[dict] = []
        self.events: list[str] = []

    def step(self, obs_row: np.ndarray, act_type: int) -> None:
        self.steps += 1
        ctx = obs_context(obs_row)
        t_sec = ctx["t_sec"]
        if not ctx["alive"]:
            return
        self.alive_steps += 1

        if self.first_contact_s is None and ctx["foe_hero_vis"]:
            self.first_contact_s = t_sec
            if self.record_events:
                d_str = f"{ctx['foe_hero_dist']:.0f}码" if np.isfinite(ctx["foe_hero_dist"]) else "远距离"
                self.events.append(f"{fmt_mmss(t_sec)} 首次发现敌方英雄({d_str}, 己HP={ctx['hp']*100:.0f}%)")

        if self.record_events and ctx["lvl"] > self.last_lvl:
            self.last_lvl = ctx["lvl"]
            if ctx["lvl"] in (2, 4, 6):
                self.events.append(f"{fmt_mmss(t_sec)} 升至{ctx['lvl']}级 (CS={ctx['cs']})")

        if act_type in (NOOP, STOP):
            self.idle_steps += 1
            return

        if act_type == Q:
            self.casts[0] += 1
        elif act_type == W:
            self.casts[1] += 1
        elif act_type == E:
            self.casts[2] += 1
        elif act_type == R:
            self.casts[3] += 1
        elif act_type == BLINK:
            self.casts[4] += 1

        if act_type in (Q, W, E):
            self.qwe_total += 1
            if ctx["foe_any"]:
                self.qwe_vis += 1
            return

        if act_type == BLINK:
            vis = ctx["foe_hero_vis"]
            dist = ctx["foe_hero_dist"]
            fhp = ctx["foe_hero_hp"]
            clutch = (
                ctx["hp"] < 0.45
                or (fhp is not None and fhp < 0.40)
                or ctx["tower_aggro"]
            )
            close = vis and np.isfinite(dist) and dist < 900.0
            early = (not vis and t_sec < 20.0) or (
                t_sec < 15.0 and not clutch and (fhp is None or fhp > 0.85) and ctx["hp"] > 0.85
            )
            ev = {
                "t": t_sec,
                "hp": ctx["hp"],
                "vis": vis,
                "dist": dist,
                "fhp": fhp,
                "close": close,
                "clutch": clutch,
                "early": early,
            }
            self.bk_events.append(ev)
            if self.record_events and len(self.bk_events) <= 3:
                if vis:
                    d_txt = f"距敌{dist:.0f}码" if np.isfinite(dist) else "敌在远方"
                    f_txt = f"敌HP={fhp*100:.0f}%" if fhp is not None else ""
                    tag = " [关键交闪]" if clutch else (" [开局白给?]" if early else "")
                    self.events.append(f"{fmt_mmss(t_sec)} 交闪现(己HP={ctx['hp']*100:.0f}%, {d_txt} {f_txt}){tag}")
                else:
                    tag = " [开局盲闪!]" if early else " [无视野空闪!]"
                    self.events.append(f"{fmt_mmss(t_sec)} 交闪现(己HP={ctx['hp']*100:.0f}%, 视野无敌方英雄){tag}")
            return

        if act_type == R:
            ev = {
                "t": t_sec,
                "hp": ctx["hp"],
                "vis": ctx["foe_hero_vis"],
                "dist": ctx["foe_hero_dist"],
                "fhp": ctx["foe_hero_hp"],
            }
            self.r_events.append(ev)
            if self.record_events and len(self.r_events) <= 4:
                if ctx["foe_hero_vis"]:
                    f_txt = f"{ctx['foe_hero_hp']*100:.0f}%" if ctx["foe_hero_hp"] is not None else "?"
                    d_txt = f"{ctx['foe_hero_dist']:.0f}码" if np.isfinite(ctx["foe_hero_dist"]) else "远距离"
                    self.events.append(f"{fmt_mmss(t_sec)} 开大招R(己HP={ctx['hp']*100:.0f}%, 敌HP={f_txt}, {d_txt})")
                else:
                    self.events.append(f"{fmt_mmss(t_sec)} 开大招R(己HP={ctx['hp']*100:.0f}%, 视野无敌方英雄) [空大?]")
            return

        if act_type == POTION:
            self.pot_events.append({"t": t_sec, "hp": ctx["hp"]})
            if self.record_events and len(self.pot_events) <= 3:
                tag = " [满血嗑药!]" if ctx["hp"] > 0.85 else ""
                self.events.append(f"{fmt_mmss(t_sec)} 喝血瓶(己HP={ctx['hp']*100:.0f}%){tag}")
            return

        if act_type == RECALL:
            self.rec_events.append({"t": t_sec, "hp": ctx["hp"]})
            if self.record_events and len(self.rec_events) <= 3:
                tag = " [高血量回城]" if ctx["hp"] > 0.80 else ""
                self.events.append(f"{fmt_mmss(t_sec)} 回城(己HP={ctx['hp']*100:.0f}%){tag}")

    def finalize(self, stat_row: np.ndarray) -> dict:
        win = float(stat_row[2])
        kills = int(round(float(stat_row[3])))
        deaths = int(round(float(stat_row[4])))
        cs = int(round(float(stat_row[6])))
        secs = float(stat_row[10]) * 60.0
        forf = float(stat_row[13])
        outcome = "胜" if win > 0.75 else ("负" if win < 0.25 else "平")
        return {
            "matchup": self.matchup,
            "h0": self.h0,
            "h1": self.h1,
            "win": win,
            "outcome": outcome,
            "kills": kills,
            "deaths": deaths,
            "cs": cs,
            "secs": secs,
            "forf": forf,
            "casts": list(self.casts),
            "alive_steps": self.alive_steps,
            "idle_steps": self.idle_steps,
            "first_contact_s": self.first_contact_s,
            "bk_events": list(self.bk_events),
            "qwe_total": self.qwe_total,
            "qwe_vis": self.qwe_vis,
            "r_events": list(self.r_events),
            "pot_events": list(self.pot_events),
            "rec_events": list(self.rec_events),
            "events": list(self.events),
            "stat_row": np.asarray(stat_row, dtype=np.float64),
        }


def detect_warnings(summary: dict, solo_kw: dict | None = None) -> list[str]:
    """Detect behavioral anomalies from aggregated audit metrics."""
    warns: list[str] = []
    solo_kw = solo_kw or {}
    bk_cnt = summary["bk_cnt"]
    if bk_cnt >= 0.30:
        if summary["bk_early"] >= 0.35 or (summary["bk_t"] is not None and summary["bk_t"] < 15.0):
            warns.append("开局秒交闪现")
        if summary["bk_vis"] < 0.50:
            warns.append("无视野空闪")
        elif summary["bk_clutch"] < 0.25:
            warns.append("非关键时刻交闪")
    if summary["qwe_cnt"] >= 3.0 and summary["qwe_vis"] < 0.55:
        warns.append("空地乱甩技能")
    if summary["r_cnt"] >= 0.30 and summary["r_vis"] < 0.60:
        warns.append("无视野空大")
    if summary["pot_cnt"] >= 0.30 and summary["pot_hp"] is not None and summary["pot_hp"] > 0.85:
        warns.append("满血喝药")
    if summary["rec_cnt"] >= 0.30 and summary["rec_hp"] is not None and summary["rec_hp"] > 0.80:
        warns.append("满血回城")
    if summary["idle_frac"] > 0.15:
        warns.append("发呆占比过高")
    if summary["forfeit"] > 0.05:
        warns.append("脱战判负过高")
    if int(solo_kw.get("solo_cs", 0)) > 0 and summary["avg_sec"] > 40.0 and summary["cs"] < 2.0:
        warns.append("几乎不补刀")
    return warns


def aggregate_episodes(episodes: list[dict], solo_kw: dict | None = None, max_timelines: int = 4) -> dict:
    """Aggregate tracked episodes into eval metrics, tactical behavior audit, and readable timelines."""
    def _agg_subset(eps: list[dict]) -> dict:
        if not eps:
            return {
                "wr": 0.0, "kw": 0.0, "sec": 0.0, "cs": 0.0, "forf": 0.0,
                "casts": [0.0, 0.0, 0.0, 0.0, 0.0],
            }
        arr = np.asarray([e["stat_row"] for e in eps], dtype=np.float64)
        carr = np.asarray([e["casts"] for e in eps], dtype=np.float64)
        win = arr[:, 2]
        kills = arr[:, 3]
        cs = arr[:, 6]
        secs = arr[:, 10] * 60.0
        forf = arr[:, 13]
        kw = float(((win > 0.75) & (kills >= 1.0)).mean())
        return {
            "wr": float(win.mean()),
            "kw": kw,
            "sec": float(secs.mean()),
            "cs": float(cs.mean()),
            "forf": float(forf.mean()),
            "casts": [float(x) for x in carr.mean(0)],
        }

    sh_m = [e for e in episodes if e["matchup"] == "sh_m"]
    gr_m = [e for e in episodes if e["matchup"] == "gr_m"]
    sh_x = [e for e in episodes if e["matchup"] == "sh_x"]
    gr_x = [e for e in episodes if e["matchup"] == "gr_x"]
    sh_all = [e for e in episodes if e["h0"] == "shard"]
    gr_all = [e for e in episodes if e["h0"] == "grit"]
    tot = _agg_subset(episodes)

    n = max(1, len(episodes))
    contacts = [e["first_contact_s"] for e in episodes if e["first_contact_s"] is not None]
    bks = [ev for e in episodes for ev in e["bk_events"]]
    first_bks = [e["bk_events"][0]["t"] for e in episodes if e["bk_events"]]
    rs = [ev for e in episodes for ev in e["r_events"]]
    pots = [ev for e in episodes for ev in e["pot_events"]]
    recs = [ev for e in episodes for ev in e["rec_events"]]
    qwe_tot = sum(e["qwe_total"] for e in episodes)
    qwe_vis = sum(e["qwe_vis"] for e in episodes)
    alive_tot = max(1, sum(e["alive_steps"] for e in episodes))
    idle_tot = sum(e["idle_steps"] for e in episodes)
    r_foe_hps = [ev["fhp"] for ev in rs if ev["fhp"] is not None]

    audit_summary = {
        "games": len(episodes),
        "wr": tot["wr"],
        "kw": tot["kw"],
        "avg_sec": tot["sec"],
        "cs": tot["cs"],
        "forfeit": tot["forf"],
        "contact_s": float(np.mean(contacts)) if contacts else None,
        "bk_cnt": len(bks) / n,
        "bk_t": float(np.mean(first_bks)) if first_bks else None,
        "bk_early": float(np.mean([1.0 if ev["early"] else 0.0 for ev in bks])) if bks else 0.0,
        "bk_vis": float(np.mean([1.0 if ev["vis"] else 0.0 for ev in bks])) if bks else 0.0,
        "bk_close": float(np.mean([1.0 if ev["close"] else 0.0 for ev in bks])) if bks else 0.0,
        "bk_clutch": float(np.mean([1.0 if ev["clutch"] else 0.0 for ev in bks])) if bks else 0.0,
        "qwe_cnt": qwe_tot / n,
        "qwe_vis": (qwe_vis / qwe_tot) if qwe_tot > 0 else 1.0,
        "r_cnt": len(rs) / n,
        "r_vis": float(np.mean([1.0 if ev["vis"] else 0.0 for ev in rs])) if rs else 1.0,
        "r_foe_hp": float(np.mean(r_foe_hps)) if r_foe_hps else None,
        "pot_cnt": len(pots) / n,
        "pot_hp": float(np.mean([ev["hp"] for ev in pots])) if pots else None,
        "rec_cnt": len(recs) / n,
        "rec_hp": float(np.mean([ev["hp"] for ev in recs])) if recs else None,
        "idle_frac": idle_tot / alive_tot,
    }
    audit_summary["warnings"] = detect_warnings(audit_summary, solo_kw)

    # Pick representative timelines (1 per matchup key where available)
    chosen: list[dict] = []
    for bucket in (sh_m, gr_m, sh_x, gr_x):
        if bucket and len(chosen) < max_timelines:
            chosen.append(bucket[0])
    if not chosen:
        chosen = episodes[:max_timelines]

    timelines = [format_episode_timeline(e, idx + 1) for idx, e in enumerate(chosen)]
    audit_summary["timelines"] = timelines

    return {
        "games": len(episodes),
        "win_rate": tot["wr"],
        "kill_win": tot["kw"],
        "avg_sec": tot["sec"],
        "cs": tot["cs"],
        "forfeit": tot["forf"],
        "sh_m": _agg_subset(sh_m),
        "gr_m": _agg_subset(gr_m),
        "sh_x": _agg_subset(sh_x),
        "gr_x": _agg_subset(gr_x),
        "shard": _agg_subset(sh_all),
        "grit": _agg_subset(gr_all),
        "audit": audit_summary,
    }


def format_episode_timeline(ep: dict, idx: int = 1) -> str:
    """Format one episode into a concise readable Chinese timeline."""
    h0 = HERO_CN.get(ep["h0"], ep["h0"])
    h1 = HERO_CN.get(ep["h1"], ep["h1"])
    q, w, e_c, r, bk = ep["casts"]
    air_qwe = ep["qwe_total"] - ep["qwe_vis"]
    m_tag = ep["matchup"] or f"{ep['h0']}_vs_{ep['h1']}"
    head = (
        f"  [局{idx} {m_tag}] {h0} vs {h1} -> "
        f"{ep['outcome']} ({ep['secs']:.0f}s, K/D={ep['kills']}/{ep['deaths']}, CS={ep['cs']}, "
        f"技能Q/W/E/R/闪={q}/{w}/{e_c}/{r}/{bk}, 空地QWE={air_qwe}/{ep['qwe_total']})"
    )
    lines = [head]
    for ev in ep["events"][:10]:
        lines.append(f"    - {ev}")
    if len(ep["events"]) > 10:
        lines.append(f"    - ...(其余 {len(ep['events']) - 10} 条略)")
    if ep["forf"] > 0.5:
        lines.append("    - [判负] 长时间脱战/离开兵线判负")
    return "\n".join(lines)


def format_audit_line(report: dict, tag: str = "AUDIT") -> str:
    """Return a compact single-line behavioral audit summary with automatic [WARN] tags."""
    a = report["audit"] if "audit" in report else report
    bk_t = f"{a['bk_t']:.1f}s" if a["bk_t"] is not None else "-"
    ct_t = f"{a['contact_s']:.1f}s" if a["contact_s"] is not None else "-"
    pot_s = f"{a['pot_hp']*100:.0f}%" if a["pot_hp"] is not None else "-"
    rec_s = f"{a['rec_hp']*100:.0f}%" if a["rec_hp"] is not None else "-"
    rf_s = f"{a['r_foe_hp']*100:.0f}%" if a["r_foe_hp"] is not None else "-"
    qwe_s = f"{a['qwe_vis']*100:.0f}%" if a["qwe_cnt"] > 0 else "-"
    r_s = f"r(vis={a['r_vis']*100:.0f}% fhp={rf_s})" if a["r_cnt"] > 0 else "r(n=0)"
    w_str = f"WARN:[{', '.join(a['warnings'])}]" if a["warnings"] else "OK"
    return (
        f"[{tag}] contact={ct_t} | bk(n={a['bk_cnt']:.2f} t={bk_t} early={a['bk_early']*100:.0f}% "
        f"vis={a['bk_vis']*100:.0f}% close={a['bk_close']*100:.0f}% clutch={a['bk_clutch']*100:.0f}%) | "
        f"qwe_vis={qwe_s} {r_s} | "
        f"pot_hp={pot_s} rec_hp={rec_s} idle={a['idle_frac']*100:.1f}% | {w_str}"
    )


def format_audit_report(report: dict, title: str = "") -> str:
    """Return multi-line Chinese audit summary + representative match timelines."""
    a = report["audit"] if "audit" in report else report
    lines = []
    if title:
        lines.append(f"=== {title} ===")
    lines.append(format_audit_line(report, tag="AUDIT"))
    if a["warnings"]:
        lines.append("  异常提醒: " + "；".join(a["warnings"]))
    else:
        lines.append("  异常提醒: 无异常")
    for tl in a.get("timelines", []):
        lines.append(tl)
    return "\n".join(lines)


def _seats_pair(h0: str, h1: str) -> list[dict]:
    seats = [{"control": "none", "hero": "warden"} for _ in range(10)]
    seats[0] = {"control": "agent", "hero": h0}
    seats[5] = {"control": "agent", "hero": h1}
    return seats


@torch.no_grad()
def audit_policy(
    policy,
    opp,
    games: int,
    solo_kw: dict,
    seed: int = 1_000_003,
    greedy: bool = False,
    max_timelines: int = 4,
) -> dict:
    """Run SOLO evaluation matches and produce behavioral audit + timelines."""
    q = max(1, games // 4)
    dev = next(policy.parameters()).device
    opp_dev = opp.to(dev)
    policy.eval()
    opp_dev.eval()
    torch.manual_seed(0)

    specs = [
        ("sh_m", "shard", "shard", q, seed),
        ("gr_m", "grit", "grit", q, seed + 100),
        ("sh_x", "shard", "grit", q, seed + 200),
        ("gr_x", "grit", "shard", max(1, games - 3 * q), seed + 300),
    ]
    envs = [
        MoonEnv(
            num_envs=n_e,
            seats=_seats_pair(h0, h1),
            threads=min(12, max(1, n_e // 2)),
            waves=0b010,
            fog=True,
            swap_sides=True,
            seed=sd,
            **solo_kw,
        )
        for _, h0, h1, n_e, sd in specs
        if n_e > 0
    ]
    for env, (_, _, _, _, sd) in zip(envs, specs):
        env.reset(seed=sd)

    episodes: list[dict] = []
    for env, (mkey, h0, h1, n_e, _) in zip(envs, specs):
        if n_e <= 0:
            continue
        N = 2 * n_e
        h_pol = policy.init_hidden(n_e, dev)
        h_opp = opp_dev.init_hidden(n_e, dev)
        finished = np.zeros(n_e, dtype=bool)
        trackers = [EpisodeTracker(mkey, h0, h1, record_events=(i == 0)) for i in range(n_e)]
        left = n_e
        while left > 0:
            obs_np = env.observations
            obs_t = torch.from_numpy(obs_np).to(dev)
            mask_t = torch.from_numpy(env.action_masks).to(dev)
            a_pol, _, _, h_pol = policy.act(obs_t[0::2], mask_t[0::2], h_pol, greedy=greedy)
            a_opp, _, _, h_opp = opp_dev.act(obs_t[1::2], mask_t[1::2], h_opp, greedy=greedy)

            a_p_np = a_pol.cpu().numpy()
            a_np = np.empty((N, 4), dtype=np.int32)
            a_np[0::2] = a_p_np
            a_np[1::2] = a_opp.cpu().numpy()

            for idx in np.flatnonzero(~finished):
                trackers[idx].step(obs_np[2 * idx], int(a_p_np[idx, 0]))

            _, _, term, trunc, _ = env.step(a_np)
            done_e = (term | trunc)[0::2]
            if done_e.any():
                d_t = torch.from_numpy(done_e).to(dev).view(1, n_e, 1)
                h_pol = h_pol * (~d_t).to(h_pol.dtype)
                h_opp = h_opp * (~d_t).to(h_opp.dtype)
                for idx in np.flatnonzero(done_e):
                    if not finished[idx]:
                        finished[idx] = True
                        episodes.append(trackers[idx].finalize(env.stats[2 * idx]))
                        left -= 1
        env.close()

    return aggregate_episodes(episodes, solo_kw=solo_kw, max_timelines=max_timelines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpt", required=True)
    ap.add_argument("--opp", default="")
    ap.add_argument("--games", type=int, default=32)
    ap.add_argument("--solo-kills", type=int, default=1)
    ap.add_argument("--solo-towers", type=int, default=1)
    ap.add_argument("--solo-cs", type=int, default=30)
    ap.add_argument("--start-level", type=int, default=1)
    ap.add_argument("--start-gold", type=float, default=0.0)
    ap.add_argument("--spawn-mid", type=float, default=1200.0)
    ap.add_argument("--start-hp-min", type=float, default=1.0)
    ap.add_argument("--max-minutes", type=float, default=5.0)
    ap.add_argument("--leash", type=float, default=1500.0)
    ap.add_argument("--leash-self-only", type=int, default=1)
    ap.add_argument("--greedy", action="store_true")
    ap.add_argument("--both", action="store_true", help="evaluate both sample and greedy")
    ap.add_argument("--seed", type=int, default=1_000_003)
    ap.add_argument("--out", default="", help="optional text output file")
    args = ap.parse_args()

    dev = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    pol = load_v2(args.ckpt, dev)
    opp = load_v2(args.opp or args.ckpt, dev)
    solo_kw = dict(
        solo_kills=args.solo_kills,
        solo_towers=args.solo_towers,
        solo_cs=args.solo_cs,
        start_level=args.start_level,
        start_gold=args.start_gold,
        spawn_mid=args.spawn_mid,
        start_hp_min=args.start_hp_min,
        max_minutes=args.max_minutes,
        leash=args.leash,
        leash_self_only=bool(args.leash_self_only),
    )

    modes = [False, True] if args.both else [bool(args.greedy)]
    blocks = []
    for gr in modes:
        mode_name = "GREEDY" if gr else "SAMPLE"
        rep = audit_policy(pol, opp, args.games, solo_kw, seed=args.seed, greedy=gr, max_timelines=4)
        sc_s = "/".join(f"{x:.1f}" for x in rep["shard"]["casts"])
        sc_g = "/".join(f"{x:.1f}" for x in rep["grit"]["casts"])
        stat_line = (
            f"[{mode_name}] games={rep['games']} wr={rep['win_rate']:.3f} "
            f"(sh_m={rep['sh_m']['wr']:.3f} gr_m={rep['gr_m']['wr']:.3f} | "
            f"sh_x={rep['sh_x']['wr']:.3f} gr_x={rep['gr_x']['wr']:.3f}) "
            f"kw={rep['kill_win']*100:.0f}% sec={rep['avg_sec']:.0f} cs={rep['cs']:.1f} forf={rep['forfeit']:.3f} | "
            f"sh(q/w/e/r/bk)={sc_s} | gr(q/w/e/r/bk)={sc_g}"
        )
        txt = stat_line + "\n" + format_audit_report(rep, title=f"{Path(args.ckpt).name} ({mode_name}, spawn_mid={args.spawn_mid:.0f}, cs={args.solo_cs})")
        print(txt, flush=True)
        blocks.append(txt)

    if args.out:
        Path(args.out).write_text("\n\n".join(blocks) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()

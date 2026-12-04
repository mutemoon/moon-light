"""Pure Self-Play Recurrent PPO on SOLO rules (First Blood / First Tower / N CS) with PolicyV2.

Zero scripted bots, zero BC, zero priors, zero manual dense rewards: pure +1 / -1 outcome reward,
shared dual-hero PolicyV2 (`shard` 缺 vs `grit` 砺), and PFSP historical pool.
"""

from __future__ import annotations

import argparse
import copy
import csv
import json
import math
import os
import random
import subprocess
import sys
import time
from collections import deque
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl import MoonEnv, solo_seats  # noqa: E402
from moonrl.policy_v2 import (  # noqa: E402
    BLINK,
    E,
    Q,
    R,
    W,
    PolicyV2,
    load_v2,
    save_v2,
)

HERE = Path(__file__).resolve().parent


def args_parser():
    ap = argparse.ArgumentParser()
    a = ap.add_argument
    a("--name", default="solo")
    a("--tag", default="solo")
    a("--seed", type=int, default=1)
    a("--envs", type=int, default=192, help="total matches (split 50/50 shard-vs-grit & grit-vs-shard)")
    a("--threads", type=int, default=0, help="total native threads (0 = os.cpu_count())")
    a("--frameskip", type=int, default=4)
    a("--rollout", type=int, default=128)
    a("--seq-len", type=int, default=16)
    a("--minibatch-chunks", type=int, default=256)
    a("--epochs", type=int, default=3)
    a("--lr", type=float, default=3e-4)
    a("--lr-end", type=float, default=-1.0)
    a("--gamma", type=float, default=0.998)
    a("--lam", type=float, default=0.95)
    a("--clip", type=float, default=0.2)
    a("--ent", type=float, default=0.01)
    a("--ent-end", type=float, default=0.003)
    a("--vf", type=float, default=0.5)
    a("--max-grad", type=float, default=0.5)
    a("--h-dim", type=int, default=192)
    a("--d-ent", type=int, default=64)
    a("--n-heads", type=int, default=4)

    # SOLO & curriculum env settings
    a("--solo-kills", type=int, default=1)
    a("--solo-towers", type=int, default=1)
    a("--solo-cs", type=int, default=100)
    a("--max-minutes", type=float, default=8.0)
    a("--leash", type=float, default=1500.0)
    a("--leash-self-only", type=int, default=1)
    a("--start-level", type=int, default=1)
    a("--start-gold", type=float, default=0.0)
    a("--spawn-mid", type=float, default=0.0)
    a("--start-hp-min", type=float, default=1.0)
    a("--mix-duel-frac", type=float, default=0.0, help="fraction of envs running face-to-face duel curriculum")
    a("--mirror-frac", type=float, default=0.67, help="fraction of envs running mirror matchups (split evenly shard/grit)")
    a("--duel-spawn-mid", type=float, default=350.0)
    a("--duel-start-level", type=int, default=6)
    a("--duel-start-gold", type=float, default=1200.0)
    a("--duel-start-hp-min", type=float, default=0.45)
    a("--duel-max-minutes", type=float, default=2.0)

    # Self-play & opponent pool
    a("--init", default="")
    a("--pool-latest", type=float, default=0.5)
    a("--pool-hist", type=float, default=0.5)
    a("--snapshot-every", type=int, default=20)
    a("--snapshot-keep", type=int, default=32)

    # Budget & eval
    a("--steps", type=float, default=0)
    a("--minutes", type=float, default=4.0)
    a("--save-every", type=float, default=1e6)
    a("--eval-every", type=float, default=2e6)
    a("--eval-games", type=int, default=64)
    a("--bench-ckpts", default="", help="comma-separated label=path or path list of frozen benchmarks")
    a("--window", type=int, default=200)
    a("--torch-threads", type=int, default=1)
    a("--device", default="auto", choices=("auto", "cpu", "cuda"))
    a("--out", default=str(HERE / "runs"))
    a("--log", default=str(HERE / "experiments.jsonl"))
    return ap


def _git_rev() -> str:
    try:
        return subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], cwd=HERE, text=True).strip()
    except Exception:
        return "?"


def _loadavg() -> float:
    return float(os.getloadavg()[0]) if hasattr(os, "getloadavg") else 0.0


def _make_solo_env(num_envs: int, h0: str, h1: str, threads: int, seed: int, solo_kw: dict) -> MoonEnv:
    return MoonEnv(
        num_envs=num_envs,
        seats=solo_seats(h0, h1),
        threads=threads,
        waves=0b010,
        fog=True,
        swap_sides=True,
        seed=seed,
        **solo_kw,
    )


def _summarize_group(rows: list[tuple[np.ndarray, np.ndarray]]) -> dict:
    if not rows:
        return {"wr": 0.0, "kw": 0.0, "sec": 0.0, "cs": 0.0, "forf": 0.0, "casts": [0.0] * 5}
    st = np.stack([r[0] for r in rows])
    ca = np.stack([r[1] for r in rows])
    return {
        "wr": float(st[:, 2].mean()),
        "kw": float(((st[:, 2] > 0.75) & (st[:, 3] >= 1.0)).mean()),
        "sec": float(st[:, 10].mean() * 60.0),
        "cs": float(st[:, 6].mean()),
        "forf": float(st[:, 13].mean()),
        "casts": [float(x) for x in ca.mean(axis=0)],
    }


@torch.no_grad()
def eval_solo_vs_bench(
    policy: PolicyV2,
    bench: PolicyV2,
    games: int,
    solo_kw: dict,
    seed: int = 1_000_003,
    greedy: bool = False,
) -> dict:
    """Evaluate `policy` (seat 0) vs frozen `bench` (seat 5) over the 4 `shard`/`grit` matchups."""
    q = max(1, games // 4)
    dev = next(policy.parameters()).device
    opp_dev = bench.to(dev)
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
            seats=solo_seats(h0, h1),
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

    track = (Q, W, E, R, BLINK)
    by_matchup: dict[str, list[tuple[np.ndarray, np.ndarray]]] = {m: [] for m, _, _, _, _ in specs}
    by_hero: dict[str, list[tuple[np.ndarray, np.ndarray]]] = {"shard": [], "grit": []}
    all_rows: list[tuple[np.ndarray, np.ndarray]] = []

    for env, (mkey, h0, _, n_e, _) in zip(envs, specs):
        N = 2 * n_e
        h_pol = policy.init_hidden(n_e, dev)
        h_opp = opp_dev.init_hidden(n_e, dev)
        finished = np.zeros(n_e, dtype=bool)
        casts = np.zeros((n_e, len(track)), dtype=np.float32)
        left = n_e
        while left > 0:
            obs_t = torch.from_numpy(env.observations).to(dev)
            mask_t = torch.from_numpy(env.action_masks).to(dev)
            a_pol, _, _, h_pol = policy.act(obs_t[0::2], mask_t[0::2], h_pol, greedy=greedy)
            a_opp, _, _, h_opp = opp_dev.act(obs_t[1::2], mask_t[1::2], h_opp, greedy=greedy)
            a_p_np = a_pol.cpu().numpy()
            a_np = np.empty((N, 4), dtype=np.int32)
            a_np[0::2] = a_p_np
            a_np[1::2] = a_opp.cpu().numpy()

            active = ~finished
            for ci, act_id in enumerate(track):
                casts[active, ci] += (a_p_np[active, 0] == act_id).astype(np.float32)

            _, _, term, trunc, _ = env.step(a_np)
            done_e = (term | trunc)[0::2]
            if done_e.any():
                d_t = torch.from_numpy(done_e).to(dev).view(1, n_e, 1)
                h_pol = h_pol * (~d_t).to(h_pol.dtype)
                h_opp = h_opp * (~d_t).to(h_opp.dtype)
                for idx in np.flatnonzero(done_e):
                    if not finished[idx]:
                        finished[idx] = True
                        item = (env.stats[2 * idx].copy(), casts[idx].copy())
                        by_matchup[mkey].append(item)
                        by_hero[h0].append(item)
                        all_rows.append(item)
                        left -= 1
        env.close()

    tot = _summarize_group(all_rows)
    return {
        "games": len(all_rows),
        "win_rate": tot["wr"],
        "kill_win": tot["kw"],
        "avg_sec": tot["sec"],
        "cs": tot["cs"],
        "forfeit": tot["forf"],
        "sh_m": _summarize_group(by_matchup["sh_m"]),
        "gr_m": _summarize_group(by_matchup["gr_m"]),
        "sh_x": _summarize_group(by_matchup["sh_x"]),
        "gr_x": _summarize_group(by_matchup["gr_x"]),
        "shard": _summarize_group(by_hero["shard"]),
        "grit": _summarize_group(by_hero["grit"]),
    }


def _parse_benchmarks(spec: str, init_bench_path: Path) -> list[tuple[str, Path]]:
    out = [("bench_init", init_bench_path)]
    if spec:
        for idx, tok in enumerate(spec.split(",")):
            tok = tok.strip()
            if not tok:
                continue
            if "=" in tok:
                lbl, p = tok.split("=", 1)
                out.append((lbl.strip(), Path(p.strip())))
            else:
                p = Path(tok)
                out.append((f"{p.parent.name[-10:]}_{idx}", p))
    return out


def main(argv=None):
    cfg = args_parser().parse_args(argv)
    assert cfg.rollout % cfg.seq_len == 0, "--rollout must be divisible by --seq-len"
    torch.manual_seed(cfg.seed)
    np.random.seed(cfg.seed)
    random.seed(cfg.seed)
    torch.set_num_threads(cfg.torch_threads)
    device = torch.device("cuda" if (cfg.device == "cuda" or (cfg.device == "auto" and torch.cuda.is_available())) else "cpu")

    run_id = time.strftime("%Y%m%d-%H%M%S") + f"-{cfg.name}-s{cfg.seed}"
    out = Path(cfg.out) / run_id
    out.mkdir(parents=True, exist_ok=True)
    gpu_name = torch.cuda.get_device_name(0) if device.type == "cuda" else "cpu"
    meta = {"id": run_id, "git": _git_rev(), "load": _loadavg(), "gpu": gpu_name, "config": vars(cfg)}
    (out / "config.json").write_text(json.dumps(meta, indent=1))

    main_solo_kw = dict(
        frameskip=cfg.frameskip,
        max_minutes=cfg.max_minutes,
        leash=cfg.leash,
        leash_self_only=bool(cfg.leash_self_only),
        solo_kills=cfg.solo_kills,
        solo_towers=cfg.solo_towers,
        solo_cs=cfg.solo_cs,
        start_level=cfg.start_level,
        start_gold=cfg.start_gold,
        spawn_mid=cfg.spawn_mid,
        start_hp_min=cfg.start_hp_min,
    )
    duel_solo_kw = dict(
        frameskip=cfg.frameskip,
        max_minutes=cfg.duel_max_minutes,
        leash=cfg.leash,
        leash_self_only=bool(cfg.leash_self_only),
        solo_kills=1,
        solo_towers=0,
        solo_cs=0,
        start_level=cfg.duel_start_level,
        start_gold=cfg.duel_start_gold,
        spawn_mid=cfg.duel_spawn_mid,
        start_hp_min=cfg.duel_start_hp_min,
    )

    e_duel = int(round(cfg.envs * cfg.mix_duel_frac))
    if e_duel > 0 and e_duel % 2 == 1:
        e_duel += 1
    e_duel = min(e_duel, cfg.envs - (cfg.envs % 2))
    e_main = cfg.envs - e_duel

    def _add_group_specs(specs_out: list, kind: str, count: int, kw: dict, base_seed: int):
        if count <= 0:
            return
        n_mir = int(round(count * cfg.mirror_frac))
        n_mir = min(max(0, n_mir), count)
        if n_mir % 2 == 1:
            n_mir = n_mir + 1 if n_mir < count else n_mir - 1
        n_crs = count - n_mir
        sh_m = n_mir // 2
        gr_m = n_mir - sh_m
        sh_x = n_crs // 2
        gr_x = n_crs - sh_x
        pairs = [("shard", "shard", sh_m), ("grit", "grit", gr_m), ("shard", "grit", sh_x), ("grit", "shard", gr_x)]
        for i, (h0, h1, n_e) in enumerate(pairs):
            if n_e > 0:
                specs_out.append((kind, h0, h1, n_e, kw, base_seed + i + 1))

    env_specs = []
    _add_group_specs(env_specs, "main", e_main, main_solo_kw, cfg.seed * 1000)
    _add_group_specs(env_specs, "duel", e_duel, duel_solo_kw, cfg.seed * 1000 + 100)

    tot_t = cfg.threads if cfg.threads > 0 else (os.cpu_count() or 8)
    tot_e = sum(s[3] for s in env_specs)
    envs: list[MoonEnv] = []
    env_meta = []
    used_t = 0
    for idx, (kind, h0, h1, n_e, kw, sd) in enumerate(env_specs):
        if idx == len(env_specs) - 1:
            nt = max(1, tot_t - used_t)
        else:
            nt = max(1, round(tot_t * n_e / tot_e))
            used_t += nt
        e = _make_solo_env(n_e, h0, h1, threads=nt, seed=sd, solo_kw=kw)
        e.reset(seed=sd)
        envs.append(e)
        env_meta.append((kind, h0, h1, n_e, e.num_agents))

    N = sum(m[4] for m in env_meta)
    E_tot = N // 2
    T, L = cfg.rollout, cfg.seq_len
    C = T // L
    obs_n = envs[0].obs_size
    mask_n = envs[0].action_masks.shape[1]

    policy = PolicyV2(obs_n, envs[0].action_dims, cfg.h_dim, cfg.d_ent, cfg.n_heads).to(device)
    if cfg.init:
        ck = torch.load(cfg.init, map_location=device, weights_only=False)
        policy.load_state_dict(ck["state"])

    bench_init_path = out / "bench_init.pt"
    save_v2(copy.deepcopy(policy).cpu().eval(), bench_init_path, step=0)
    bench_specs = _parse_benchmarks(cfg.bench_ckpts, bench_init_path)
    benches = [(lbl, load_v2(p, "cpu")) for lbl, p in bench_specs]

    opt = torch.optim.Adam(policy.parameters(), lr=cfg.lr, eps=1e-5)

    snapshots: list[dict] = [{k: v.detach().cpu().clone() for k, v in policy.state_dict().items()}]
    snap_wr: list[float] = [0.5]
    hist_policy = copy.deepcopy(policy).to(device).eval()
    for p in hist_policy.parameters():
        p.requires_grad_(False)
    active_hist_idx = 0

    opp_mode = torch.zeros(E_tot, dtype=torch.int64, device=device)  # 0=latest, 1=hist

    def assign_opp_modes(env_mask: torch.Tensor, sl=slice(None)):
        k = int(env_mask.sum().item())
        if k == 0:
            return
        tot = cfg.pool_latest + (cfg.pool_hist if snapshots else 0.0)
        if tot <= 0.0:
            opp_mode[sl][env_mask] = 0
            return
        u = torch.rand(k, device=device) * tot
        opp_mode[sl][env_mask] = (u >= cfg.pool_latest).to(torch.int64)

    assign_opp_modes(torch.ones(E_tot, dtype=torch.bool, device=device))

    b_obs = torch.zeros((T, N, obs_n), dtype=torch.float32, device=device)
    b_mask = torch.zeros((T, N, mask_n), dtype=torch.uint8, device=device)
    b_act = torch.zeros((T, N, 4), dtype=torch.int64, device=device)
    b_logp = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_val = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_rew = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_done = torch.zeros((T, N), dtype=torch.bool, device=device)
    b_learn = torch.zeros((T, N), dtype=torch.bool, device=device)
    b_h0 = torch.zeros((C, N, cfg.h_dim), dtype=torch.float32, device=device)

    obs_cur = torch.zeros((N, obs_n), dtype=torch.float32, device=device)
    mask_cur = torch.zeros((N, mask_n), dtype=torch.uint8, device=device)
    rew_cur = torch.zeros(N, dtype=torch.float32, device=device)
    done_cur = torch.zeros(N, dtype=torch.bool, device=device)

    h_latest = policy.init_hidden(N, device)
    h_opp = hist_policy.init_hidden(N, device)

    # Row-to-slice map + boolean masks for shard vs grit seat-0 tracking
    row_slices = []
    seat0_is_shard = np.zeros(E_tot, dtype=bool)
    seat0_is_main = np.zeros(E_tot, dtype=bool)
    r_off, e_off = 0, 0
    for kind, h0, h1, n_e, na_e in env_meta:
        row_slices.append((r_off, r_off + na_e, e_off, e_off + n_e))
        seat0_is_shard[e_off : e_off + n_e] = (h0 == "shard")
        seat0_is_main[e_off : e_off + n_e] = (kind == "main")
        r_off += na_e
        e_off += n_e

    def _sync_obs():
        for env_i, (r0, r1, _, _) in zip(envs, row_slices):
            obs_cur[r0:r1].copy_(torch.from_numpy(env_i.observations), non_blocking=True)
            mask_cur[r0:r1].copy_(torch.from_numpy(env_i.action_masks), non_blocking=True)

    _sync_obs()

    # Rolling windows for shard / grit main SOLO stats + live action casts per hero
    win_main = {"shard": deque(maxlen=cfg.window), "grit": deque(maxlen=cfg.window)}
    track_acts = (Q, W, E, R, BLINK)
    live_casts = np.zeros((N, len(track_acts)), dtype=np.int32)
    cast_win = {"shard": deque(maxlen=cfg.window), "grit": deque(maxlen=cfg.window)}

    curve_f = open(out / "curve.csv", "w", newline="")
    curve = csv.writer(curve_f, lineterminator="\n")
    curve.writerow([
        "step", "seconds", "sps", "episodes", "sh_wr", "sh_kw", "sh_sec", "gr_wr", "gr_kw", "gr_sec",
        "forf", "pg_loss", "v_loss", "entropy", "type_entropy", "lr", "bench_wr",
    ])

    budget_steps = cfg.steps if cfg.steps > 0 else float("inf")
    budget_secs = cfg.minutes * 60.0 if cfg.minutes > 0 else float("inf")
    step, train_secs, episodes, updates = 0, 0.0, 0, 0
    best_sc = (-1.0, -1.0, -1e9)
    evals: list[dict] = []
    next_save = cfg.save_every if cfg.save_every > 0 else float("inf")
    next_eval = cfg.eval_every if cfg.eval_every > 0 else float("inf")

    def mark_best(ev_all: list[dict]):
        nonlocal best_sc
        # Score using the primary (last/strongest or average) benchmark winrate + kill_win
        primary = ev_all[-1]
        sc = (round(primary["win_rate"], 4), round(primary["kill_win"], 4), -primary["avg_sec"])
        if sc > best_sc:
            best_sc = sc
            save_v2(copy.deepcopy(policy).cpu().eval(), out / "best.pt", step=primary["step"], eval=ev_all)

    def _pick_pfsp_snapshot() -> int:
        if len(snapshots) == 1:
            return 0
        wrs = np.asarray(snap_wr, dtype=np.float64)
        weights = np.clip(1.0 - wrs, 0.1, 0.9) ** 2
        probs = weights / weights.sum()
        return int(np.random.choice(len(snapshots), p=probs))

    try:
        while True:
            t_start = time.perf_counter()
            frac = min(1.0, max(step / budget_steps, train_secs / budget_secs))
            lr = cfg.lr if cfg.lr_end < 0.0 else (cfg.lr + (cfg.lr_end - cfg.lr) * frac)
            for pg in opt.param_groups:
                pg["lr"] = lr
            ent_coef = cfg.ent if cfg.ent_end < 0.0 else (cfg.ent + (cfg.ent_end - cfg.ent) * frac)

            active_hist_idx = _pick_pfsp_snapshot()
            hist_policy.load_state_dict(snapshots[active_hist_idx])

            policy.eval()
            with torch.no_grad():
                for t in range(T):
                    b_obs[t].copy_(obs_cur)
                    b_mask[t].copy_(mask_cur)

                    learn_now = torch.ones(N, dtype=torch.bool, device=device)
                    learn_now[1::2] = (opp_mode == 0)
                    b_learn[t].copy_(learn_now)

                    if t % L == 0:
                        b_h0[t // L].copy_(h_latest[0])

                    a_all = torch.zeros((N, 4), dtype=torch.int64, device=device)
                    lp_all = torch.zeros(N, dtype=torch.float32, device=device)
                    v_all = torch.zeros(N, dtype=torch.float32, device=device)

                    if learn_now.any():
                        al, lpl, vl, hl_next = policy.act(obs_cur[learn_now], mask_cur[learn_now], h_latest[:, learn_now])
                        a_all[learn_now], lp_all[learn_now], v_all[learn_now] = al, lpl, vl
                        h_latest[:, learn_now] = hl_next
                    if (~learn_now).any():
                        opp_idx = ~learn_now
                        ah, _, _, ho_next = hist_policy.act(obs_cur[opp_idx], mask_cur[opp_idx], h_opp[:, opp_idx])
                        a_all[opp_idx] = ah
                        h_opp[:, opp_idx] = ho_next

                    b_act[t].copy_(a_all)
                    b_logp[t].copy_(lp_all)
                    b_val[t].copy_(v_all)

                    a_np = a_all.to(torch.int32).cpu().numpy()
                    # Count casts for main-stage seat-0 heroes
                    for ci, act_id in enumerate(track_acts):
                        live_casts[0::2, ci] += (a_np[0::2, 0] == act_id).astype(np.int32)

                    for env_i, (r0, r1, _, _) in zip(envs, row_slices):
                        env_i.send(a_np[r0:r1])

                    for env_i, (r0, r1, e0, e1) in zip(envs, row_slices):
                        _, r_i, term_i, trunc_i, info_i = env_i.recv()
                        d_i = term_i | trunc_i
                        rew_cur[r0:r1].copy_(torch.from_numpy(r_i), non_blocking=True)
                        done_cur[r0:r1].copy_(torch.from_numpy(d_i), non_blocking=True)
                        if info_i:
                            er = info_i["episode_rows"]
                            even_er = er[(er % 2) == 0]
                            for row in even_er:
                                env_g = e0 + int(row // 2)
                                row_g = 2 * env_g
                                st = env_i.stats[row].copy()
                                h_name = "shard" if seat0_is_shard[env_g] else "grit"
                                if seat0_is_main[env_g]:
                                    win_main[h_name].append(st)
                                    cast_win[h_name].append(live_casts[row_g].copy())
                                if opp_mode[env_g].item() == 1:
                                    snap_wr[active_hist_idx] = 0.9 * snap_wr[active_hist_idx] + 0.1 * float(st[2])
                                live_casts[row_g] = 0
                            episodes += len(even_er)
                            done_e = torch.from_numpy(d_i[0::2]).to(device)
                            assign_opp_modes(done_e, slice(e0, e1))

                    b_rew[t].copy_(rew_cur)
                    b_done[t].copy_(done_cur)
                    not_done = (~done_cur).to(h_latest.dtype).view(1, N, 1)
                    h_latest.mul_(not_done)
                    h_opp.mul_(not_done)
                    # Keep h_latest clean zero for non-learning rows
                    h_latest[:, ~learn_now] = 0.0
                    _sync_obs()

                _, _, nxt_v, _ = policy.act(obs_cur, mask_cur, h_latest)
            t_roll = time.perf_counter() - t_start

            learner_steps_now = int(b_learn.sum().item())
            step += learner_steps_now

            # Pure sparse outcomes [-1, +1]: GAE directly without reward normalization
            adv = torch.zeros((T, N), dtype=torch.float32, device=device)
            last = torch.zeros(N, dtype=torch.float32, device=device)
            for t in reversed(range(T)):
                nv = nxt_v if t == T - 1 else b_val[t + 1]
                nonterm = (~b_done[t]).to(torch.float32)
                delta = b_rew[t] + cfg.gamma * nv * nonterm - b_val[t]
                last = delta + cfg.gamma * cfg.lam * nonterm * last
                adv[t] = last
            ret = adv + b_val

            # Chunk `[T, N]` -> `[C, L, N]` then transpose `[C * N, L]` for recurrent PPO minibatches
            c_obs = b_obs.view(C, L, N, obs_n).permute(0, 2, 1, 3).reshape(C * N, L, obs_n)
            c_mask = b_mask.view(C, L, N, mask_n).permute(0, 2, 1, 3).reshape(C * N, L, mask_n)
            c_act = b_act.view(C, L, N, 4).permute(0, 2, 1, 3).reshape(C * N, L, 4)
            c_logp = b_logp.view(C, L, N).permute(0, 2, 1).reshape(C * N, L)
            c_adv = adv.view(C, L, N).permute(0, 2, 1).reshape(C * N, L)
            c_ret = ret.view(C, L, N).permute(0, 2, 1).reshape(C * N, L)
            c_done = b_done.view(C, L, N).permute(0, 2, 1).reshape(C * N, L)
            c_learn = b_learn.view(C, L, N).permute(0, 2, 1).reshape(C * N, L)
            c_h0 = b_h0.reshape(C * N, cfg.h_dim)

            # Filter chunks that contain at least one learning step
            valid_chunks = torch.nonzero(c_learn.any(dim=1), as_tuple=False).squeeze(1)
            n_chunks = valid_chunks.shape[0]

            policy.train()
            stats_list = []
            t_upd0 = time.perf_counter()
            for _ in range(cfg.epochs):
                perm = valid_chunks[torch.randperm(n_chunks, device=device)]
                for i in range(0, n_chunks, cfg.minibatch_chunks):
                    ci = perm[i : i + cfg.minibatch_chunks]
                    # Evaluate `[L, B, ...]`
                    mb_obs = c_obs[ci].transpose(0, 1)
                    mb_mask = c_mask[ci].transpose(0, 1)
                    mb_act = c_act[ci].transpose(0, 1)
                    mb_done = c_done[ci].transpose(0, 1)
                    mb_h0 = c_h0[ci].unsqueeze(0)
                    mb_lrn = c_learn[ci].transpose(0, 1).to(torch.float32)
                    mb_old_lp = c_logp[ci].transpose(0, 1)
                    mb_ret = c_ret[ci].transpose(0, 1)
                    mb_adv = c_adv[ci].transpose(0, 1)

                    lrn_sum = mb_lrn.sum().clamp_min(1.0)
                    lp, ent, val, tent = policy.evaluate_seq(mb_obs, mb_mask, mb_act, mb_h0, mb_done)

                    # Per-hero advantage normalization (obs[..., 85] == is_shard)
                    is_shard = mb_obs[:, :, 85] > 0.5
                    m_sh = mb_lrn * is_shard.to(mb_lrn.dtype)
                    m_gr = mb_lrn * (~is_shard).to(mb_lrn.dtype)
                    n_sh = m_sh.sum()
                    n_gr = m_gr.sum()
                    ad = torch.zeros_like(mb_adv)
                    if n_sh >= 2.0:
                        mu_s = (mb_adv * m_sh).sum() / n_sh
                        var_s = ((mb_adv - mu_s).square() * m_sh).sum() / n_sh
                        ad = torch.where(is_shard, (mb_adv - mu_s) / torch.sqrt(var_s + 1e-8), ad)
                    if n_gr >= 2.0:
                        mu_g = (mb_adv * m_gr).sum() / n_gr
                        var_g = ((mb_adv - mu_g).square() * m_gr).sum() / n_gr
                        ad = torch.where(~is_shard, (mb_adv - mu_g) / torch.sqrt(var_g + 1e-8), ad)

                    ratio = (lp - mb_old_lp).exp()
                    pg1 = -ad * ratio
                    pg2 = -ad * ratio.clamp(1.0 - cfg.clip, 1.0 + cfg.clip)
                    pg_loss = (torch.max(pg1, pg2) * mb_lrn).sum() / lrn_sum
                    v_loss = 0.5 * ((val - mb_ret).square() * mb_lrn).sum() / lrn_sum
                    ent_m = (ent * mb_lrn).sum() / lrn_sum
                    loss = pg_loss + cfg.vf * v_loss - ent_coef * ent_m

                    opt.zero_grad()
                    loss.backward()
                    torch.nn.utils.clip_grad_norm_(policy.parameters(), cfg.max_grad)
                    opt.step()

                    with torch.no_grad():
                        ent_val = (ent * mb_lrn).sum() / lrn_sum
                        tent_val = (tent * mb_lrn).sum() / lrn_sum
                    stats_list.append([pg_loss.item(), v_loss.item(), ent_val.item(), tent_val.item()])
            t_upd = time.perf_counter() - t_upd0

            updates += 1
            if updates % cfg.snapshot_every == 0:
                if len(snapshots) >= cfg.snapshot_keep:
                    snapshots.pop(0)
                    snap_wr.pop(0)
                snapshots.append({k: v.detach().cpu().clone() for k, v in policy.state_dict().items()})
                snap_wr.append(0.5)

            train_secs += time.perf_counter() - t_start
            pg_l, v_l, ent_m, tent_m = np.mean(stats_list, axis=0)

            def _win_summary(dq):
                if not dq:
                    return float("nan"), float("nan"), float("nan"), float("nan")
                a = np.asarray(dq, dtype=np.float64)
                wr = float(a[:, 2].mean())
                kw = float(((a[:, 2] > 0.75) & (a[:, 3] >= 1.0)).mean())
                sec = float(a[:, 10].mean() * 60.0)
                forf = float(a[:, 13].mean())
                return wr, kw, sec, forf

            sh_wr, sh_kw, sh_sec, sh_forf = _win_summary(win_main["shard"])
            gr_wr, gr_kw, gr_sec, gr_forf = _win_summary(win_main["grit"])
            tot_forf = np.nanmean([sh_forf, gr_forf]) if (math.isfinite(sh_forf) or math.isfinite(gr_forf)) else float("nan")

            bench_str = ""
            if step >= next_save:
                save_v2(copy.deepcopy(policy).cpu().eval(), out / f"step_{step}.pt", step=step)
                next_save += cfg.save_every

            if step >= next_eval:
                ev_all = []
                for lbl, b_pol in benches:
                    ev = eval_solo_vs_bench(policy, b_pol, cfg.eval_games, main_solo_kw, seed=1_000_003)
                    ev["bench"] = lbl
                    ev["step"] = step
                    ev["seconds"] = round(train_secs, 1)
                    ev_all.append(ev)
                    sc_s = "/".join(f"{x:.1f}" for x in ev["shard"]["casts"])
                    sc_g = "/".join(f"{x:.1f}" for x in ev["grit"]["casts"])
                    print(
                        f"[BENCH {lbl}] step={step} wr={ev['win_rate']:.3f} "
                        f"(sh_m={ev['sh_m']['wr']:.3f} gr_m={ev['gr_m']['wr']:.3f} | "
                        f"sh_x={ev['sh_x']['wr']:.3f} gr_x={ev['gr_x']['wr']:.3f}) "
                        f"kw={ev['kill_win']*100:.0f}% sec={ev['avg_sec']:.0f} cs={ev['cs']:.1f} forf={ev['forfeit']:.3f} | "
                        f"sh(q/w/e/r/bk)={sc_s} | gr(q/w/e/r/bk)={sc_g}",
                        flush=True,
                    )
                evals.extend(ev_all)
                mark_best(ev_all)
                bench_str = f"{ev_all[-1]['win_rate']:.3f}"
                next_eval += cfg.eval_every

            sps = step / max(train_secs, 1e-6)
            curve.writerow([
                step, f"{train_secs:.1f}", f"{sps:.0f}", episodes,
                f"{sh_wr:.4f}", f"{sh_kw:.4f}", f"{sh_sec:.1f}",
                f"{gr_wr:.4f}", f"{gr_kw:.4f}", f"{gr_sec:.1f}",
                f"{tot_forf:.4f}", f"{pg_l:.4f}", f"{v_l:.4f}", f"{ent_m:.3f}", f"{tent_m:.3f}", f"{lr:.2e}", bench_str,
            ])
            curve_f.flush()

            print(
                f"{step:9d} {train_secs:5.1f}s {sps:6.0f}sps ep={episodes:4d} "
                f"sh({sh_wr:.2f} kw={sh_kw:.2f} {sh_sec:4.0f}s) gr({gr_wr:.2f} kw={gr_kw:.2f} {gr_sec:4.0f}s) | "
                f"vl={v_l:.3f} H={ent_m:.2f}(t={tent_m:.2f}) (r={t_roll:.2f}s u={t_upd:.2f}s) {bench_str}",
                flush=True,
            )

            if not np.isfinite(v_l) or v_l > 5000.0:
                print(f"stopping: v_loss={v_l:.4f}", flush=True)
                break
            if step >= budget_steps or train_secs >= budget_secs:
                break
    finally:
        for e in envs:
            e.close()
        curve_f.close()

    cpu_pol = copy.deepcopy(policy).cpu().eval()
    save_v2(cpu_pol, out / "model.pt", step=step)

    final_ev = []
    if cfg.eval_games > 0:
        for lbl, b_pol in benches:
            ev = eval_solo_vs_bench(cpu_pol, b_pol, cfg.eval_games, main_solo_kw, seed=1_000_003)
            ev["bench"] = lbl
            ev["step"] = step
            ev["seconds"] = round(train_secs, 1)
            final_ev.append(ev)
            sc_s = "/".join(f"{x:.1f}" for x in ev["shard"]["casts"])
            sc_g = "/".join(f"{x:.1f}" for x in ev["grit"]["casts"])
            print(
                f"[FINAL {lbl}] step={step} wr={ev['win_rate']:.3f} "
                f"(sh_m={ev['sh_m']['wr']:.3f} gr_m={ev['gr_m']['wr']:.3f} | "
                f"sh_x={ev['sh_x']['wr']:.3f} gr_x={ev['gr_x']['wr']:.3f}) "
                f"kw={ev['kill_win']*100:.0f}% sec={ev['avg_sec']:.0f} cs={ev['cs']:.1f} forf={ev['forfeit']:.3f} | "
                f"sh(q/w/e/r/bk)={sc_s} | gr(q/w/e/r/bk)={sc_g}",
                flush=True,
            )
        g_lbl, g_pol = benches[-1]
        ev_g = eval_solo_vs_bench(cpu_pol, g_pol, min(32, cfg.eval_games), main_solo_kw, seed=1_000_003, greedy=True)
        sc_sg = "/".join(f"{x:.1f}" for x in ev_g["shard"]["casts"])
        sc_gg = "/".join(f"{x:.1f}" for x in ev_g["grit"]["casts"])
        print(
            f"[FINAL-GREEDY {g_lbl}] step={step} wr={ev_g['win_rate']:.3f} "
            f"(sh_m={ev_g['sh_m']['wr']:.3f} gr_m={ev_g['gr_m']['wr']:.3f} | "
            f"sh_x={ev_g['sh_x']['wr']:.3f} gr_x={ev_g['gr_x']['wr']:.3f}) "
            f"kw={ev_g['kill_win']*100:.0f}% sec={ev_g['avg_sec']:.0f} cs={ev_g['cs']:.1f} forf={ev_g['forfeit']:.3f} | "
            f"sh(q/w/e/r/bk)={sc_sg} | gr(q/w/e/r/bk)={sc_gg}",
            flush=True,
        )
        mark_best(final_ev)
    (out / "eval.json").write_text(json.dumps(evals + final_ev, indent=1))

    primary_fin = final_ev[-1] if final_ev else None
    summary = {
        "id": run_id,
        "git": _git_rev(),
        "load": _loadavg(),
        "arch": "v2",
        "sim": "moonenv-solo+cuda",
        "gpu": gpu_name,
        "preset": f"solo-k{cfg.solo_kills}-t{cfg.solo_towers}-c{cfg.solo_cs}",
        "seed": cfg.seed,
        "tag": cfg.tag,
        "steps": step,
        "train_seconds": round(train_secs, 1),
        "sps": round(step / max(train_secs, 1e-6)),
        "episodes": episodes,
        "eval_win": round(primary_fin["win_rate"], 4) if primary_fin else None,
        "eval_games": cfg.eval_games if primary_fin else 0,
        "eval_bench": primary_fin,
    }
    with open(cfg.log, "a") as f:
        f.write(json.dumps(summary) + "\n")
    print(json.dumps(summary), flush=True)


if __name__ == "__main__":
    main()

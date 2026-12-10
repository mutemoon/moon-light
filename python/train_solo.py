"""Pure Self-Play Recurrent PPO on SOLO rules (First Blood / First Tower / N CS) with PolicyV2.

Zero scripted bots, zero BC, zero priors, zero manual dense rewards: pure +1 / -1 outcome reward,
shared dual-hero PolicyV2 (`riven` 锐雯 vs `darius` 德莱厄斯), and PFSP historical pool.
"""

from __future__ import annotations

import argparse
import copy
import csv
import json
import math
import os
import random
import shutil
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
    a("--envs", type=int, default=192, help="total matches (split 50/50 riven-vs-darius & darius-vs-riven)")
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
    a("--spawn-mid-max", type=float, default=0.0)
    a("--start-hp-min", type=float, default=1.0)
    a("--start-hp-max", type=float, default=1.0)
    a("--foe-hp-min", type=float, default=0.0)
    a("--foe-hp-max", type=float, default=0.0)
    a("--no-tower-attack", action="store_true", help="disable all tower targeting and shots")
    a("--arena-radius", type=float, default=0.0, help="clamp heroes inside circular 1v1 mid arena (0 = off)")
    a("--arena-min", type=float, default=0.0, help="minimum radius when shrinking")
    a("--arena-rate", type=float, default=0.0, help="shrink rate in units/sec (0 = static ring)")
    a("--arena-delay", type=float, default=0.0, help="seconds before arena starts shrinking")
    a("--matchups", default="all", help="all or comma-separated subset of sh_m,gr_m,sh_x,gr_x")
    a("--mix-duel-frac", type=float, default=0.0, help="fraction of envs running face-to-face duel curriculum")
    a("--mirror-frac", type=float, default=0.67, help="fraction of envs running mirror matchups (split evenly riven/darius)")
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
    a("--device", default="auto", choices=("auto", "cpu", "cuda", "mps"))
    a("--record-replays", type=int, default=10, help="replays to record after training into <replay-dir>/<run_id>/ (0 disables)")
    a("--replay-dir", default=str(HERE.parent / "replays"), help="root directory for grouped training replays")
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


_ALL_MATCHUPS = (
    ("sh_m", "riven", "riven"),
    ("gr_m", "darius", "darius"),
    ("sh_x", "riven", "darius"),
    ("gr_x", "darius", "riven"),
)
SOLO_HERO_IDX = (0, 5)


def _active_k_ent(obs_arr: np.ndarray) -> int:
    nz = np.flatnonzero((obs_arr[:, 472::48] > 0.5).any(axis=0))
    return int(nz[-1]) + 1 if nz.size else 1


def _parse_matchups(spec: str) -> list[tuple[str, str, str]]:
    if not spec or spec.strip().lower() == "all":
        return list(_ALL_MATCHUPS)
    wanted = {tok.strip() for tok in spec.split(",") if tok.strip()}
    out = [m for m in _ALL_MATCHUPS if m[0] in wanted]
    if not out:
        raise ValueError(f"unknown --matchups {spec!r}")
    return out


def _summarize_group(rows: list[tuple[np.ndarray, np.ndarray]]) -> dict:
    if not rows:
        return {"wr": 0.0, "kw": 0.0, "sec": 0.0, "kill_sec": None, "cs": 0.0, "forf": 0.0, "casts": [0.0] * 5}
    st = np.stack([r[0] for r in rows])
    ca = np.stack([r[1] for r in rows])
    kw_mask = (st[:, 2] > 0.75) & (st[:, 3] >= 1.0)
    return {
        "wr": float(st[:, 2].mean()),
        "kw": float(kw_mask.mean()),
        "sec": float(st[:, 10].mean() * 60.0),
        "kill_sec": float(st[kw_mask, 10].mean() * 60.0) if kw_mask.any() else None,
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
    matchups: list[tuple[str, str, str]] | None = None,
) -> dict:
    """Evaluate `policy` (seat 0) vs frozen `bench` (seat 5) over selected `riven`/`darius` matchups."""
    active_m = matchups or list(_ALL_MATCHUPS)
    dev = next(policy.parameters()).device
    opp_dev = bench.to(dev)
    policy.eval()
    opp_dev.eval()
    torch.manual_seed(0)

    k_m = len(active_m)
    base_n = max(1, games // k_m)
    rem = max(0, games - base_n * k_m)
    specs = [
        (key, h0, h1, base_n + (1 if idx < rem else 0), seed + idx * 100)
        for idx, (key, h0, h1) in enumerate(active_m)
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
    by_matchup: dict[str, list[tuple[np.ndarray, np.ndarray]]] = {m[0]: [] for m in _ALL_MATCHUPS}
    by_hero: dict[str, list[tuple[np.ndarray, np.ndarray]]] = {"riven": [], "darius": []}
    all_rows: list[tuple[np.ndarray, np.ndarray]] = []

    for env, (mkey, h0, _, n_e, _) in zip(envs, specs):
        N = 2 * n_e
        h_pol = policy.init_hidden(n_e, dev)
        h_opp = opp_dev.init_hidden(n_e, dev)
        finished = np.zeros(n_e, dtype=bool)
        casts = np.zeros((n_e, len(track)), dtype=np.float32)
        left = n_e
        while left > 0:
            obs_np = env.observations
            k_step = _active_k_ent(obs_np)
            obs_t = torch.from_numpy(obs_np).to(dev)
            mask_t = torch.from_numpy(env.action_masks).to(dev)
            a_pol, _, _, h_pol = policy.act(obs_t[0::2], mask_t[0::2], h_pol, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX)
            a_opp, _, _, h_opp = opp_dev.act(obs_t[1::2], mask_t[1::2], h_opp, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX)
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
        "kill_sec": tot["kill_sec"],
        "cs": tot["cs"],
        "forfeit": tot["forf"],
        "sh_m": _summarize_group(by_matchup["sh_m"]),
        "gr_m": _summarize_group(by_matchup["gr_m"]),
        "sh_x": _summarize_group(by_matchup["sh_x"]),
        "gr_x": _summarize_group(by_matchup["gr_x"]),
        "riven": _summarize_group(by_hero["riven"]),
        "darius": _summarize_group(by_hero["darius"]),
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


def _resolve_device(spec: str) -> torch.device:
    if spec == "auto":
        if torch.cuda.is_available():
            return torch.device("cuda")
        if getattr(torch.backends, "mps", None) is not None and torch.backends.mps.is_available():
            return torch.device("mps")
        return torch.device("cpu")
    return torch.device(spec)


def _sync_device(device: torch.device) -> None:
    if device.type == "cuda":
        torch.cuda.synchronize()
    elif device.type == "mps":
        torch.mps.synchronize()


def record_training_replays(
    pol_cpu: PolicyV2,
    benches: list[tuple[str, PolicyV2]],
    active_matchups: list[tuple[str, str, str]],
    main_solo_kw: dict,
    max_minutes: float,
    out_dir: Path,
    count: int,
    seed: int,
) -> int:
    if count <= 0:
        return 0
    from record_solo import record_one

    rec_kw = {k: v for k, v in main_solo_kw.items() if k not in ("frameskip", "max_minutes", "leash", "leash_self_only")}
    if out_dir.exists():
        for p in out_dir.glob("*.moonrep"):
            p.unlink()
    out_dir.mkdir(parents=True, exist_ok=True)
    tmp_dir = out_dir / "_tmp"
    dev_cpu = torch.device("cpu")
    n_bench = (count // 2) if benches else 0
    b_lbl, b_pol = benches[-1] if benches else ("", pol_cpu)
    recorded = 0
    try:
        for idx in range(1, count + 1):
            key, h0, h1 = active_matchups[(idx - 1) % len(active_matchups)]
            is_bench = idx <= n_bench
            red_pol = b_pol if is_bench else pol_cpu
            mode = f"vs_{b_lbl}" if is_bench else "self"
            greedy = is_bench
            raw_file, st, casts = record_one(
                pol_cpu, red_pol, h0, h1, seed * 10000 + idx * 17, max_minutes, greedy, tmp_dir, dev_cpu, rec_kw
            )
            win = float(st[2])
            kills, deaths = int(round(st[3])), int(round(st[4]))
            secs = int(round(float(st[10]) * 60.0))
            outcome = "win" if win > 0.75 else ("loss" if win < 0.25 else "draw")
            dest = out_dir / f"{idx:02d}_{mode}_{key}_{outcome}_{secs}s_k{kills}d{deaths}.moonrep"
            shutil.move(str(raw_file), str(dest))
            recorded += 1
            cast_str = "/".join(str(x) for x in casts)
            print(
                f"[REC {idx:02d}/{count}] {dest.name} | {h0} vs {h1} ({mode}) | {outcome} "
                f"k/d={kills}/{deaths} sec={secs}s | casts(q/w/e/r/bk)={cast_str}",
                flush=True,
            )
    finally:
        if tmp_dir.exists():
            shutil.rmtree(tmp_dir)
    print(f"Replay: zig build run -Doptimize=fast -- --replay {out_dir}", flush=True)
    return recorded


def main(argv=None):
    cfg = args_parser().parse_args(argv)
    assert cfg.rollout % cfg.seq_len == 0, "--rollout must be divisible by --seq-len"
    torch.manual_seed(cfg.seed)
    np.random.seed(cfg.seed)
    random.seed(cfg.seed)
    torch.set_num_threads(cfg.torch_threads)
    device = _resolve_device(cfg.device)

    run_id = time.strftime("%Y%m%d-%H%M%S") + f"-{cfg.name}-s{cfg.seed}"
    out = Path(cfg.out) / run_id
    out.mkdir(parents=True, exist_ok=True)
    gpu_name = torch.cuda.get_device_name(0) if device.type == "cuda" else ("Apple MPS" if device.type == "mps" else "cpu")
    meta = {"id": run_id, "git": _git_rev(), "load": _loadavg(), "gpu": gpu_name, "config": vars(cfg)}
    (out / "config.json").write_text(json.dumps(meta, indent=1))

    active_matchups = _parse_matchups(cfg.matchups)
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
        spawn_mid_max=cfg.spawn_mid_max,
        start_hp_min=cfg.start_hp_min,
        start_hp_max=cfg.start_hp_max,
        foe_hp_min=cfg.foe_hp_min,
        foe_hp_max=cfg.foe_hp_max,
        no_tower_attack=bool(cfg.no_tower_attack),
        arena_radius=float(cfg.arena_radius),
        arena_min=float(cfg.arena_min),
        arena_rate=float(cfg.arena_rate),
        arena_delay=float(cfg.arena_delay),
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
        if len(active_matchups) == len(_ALL_MATCHUPS):
            n_mir = int(round(count * cfg.mirror_frac))
            n_mir = min(max(0, n_mir), count)
            if n_mir % 2 == 1:
                n_mir = n_mir + 1 if n_mir < count else n_mir - 1
            n_crs = count - n_mir
            sh_m = n_mir // 2
            gr_m = n_mir - sh_m
            sh_x = n_crs // 2
            gr_x = n_crs - sh_x
            pairs = [("riven", "riven", sh_m), ("darius", "darius", gr_m), ("riven", "darius", sh_x), ("darius", "riven", gr_x)]
        else:
            k_m = len(active_matchups)
            base_n = count // k_m
            rem = count % k_m
            pairs = [(h0, h1, base_n + (1 if i < rem else 0)) for i, (_, h0, h1) in enumerate(active_matchups)]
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

    tot_pool = cfg.pool_latest + (cfg.pool_hist if snapshots else 0.0)
    hist_frac = (cfg.pool_hist / tot_pool) if (tot_pool > 0.0 and cfg.pool_hist > 0.0) else 0.0

    # Static per-pool split: first `n_lat` envs run latest vs latest; remaining `n_his` run latest vs hist.
    row_slices = []
    seat0_is_riven = np.zeros(E_tot, dtype=bool)
    seat0_is_main = np.zeros(E_tot, dtype=bool)
    env_is_hist = np.zeros(E_tot, dtype=bool)
    learn_rows_list: list[int] = []
    hist_rows_list: list[int] = []
    r_off, e_off = 0, 0
    for kind, h0, h1, n_e, na_e in env_meta:
        row_slices.append((r_off, r_off + na_e, e_off, e_off + n_e))
        seat0_is_riven[e_off : e_off + n_e] = (h0 == "riven")
        seat0_is_main[e_off : e_off + n_e] = (kind == "main")
        n_his = int(round(n_e * hist_frac))
        n_lat = n_e - n_his
        env_is_hist[e_off + n_lat : e_off + n_e] = True
        for e_local in range(n_e):
            rg = r_off + 2 * e_local
            learn_rows_list.append(rg)
            if e_local < n_lat:
                learn_rows_list.append(rg + 1)
            else:
                hist_rows_list.append(rg + 1)
        r_off += na_e
        e_off += n_e
    learn_rows_np = np.asarray(learn_rows_list, dtype=np.int64)
    hist_rows_np = np.asarray(hist_rows_list, dtype=np.int64)
    N_lrn = int(learn_rows_np.size)
    N_hst = int(hist_rows_np.size)

    b_obs = torch.zeros((T, N_lrn, obs_n), dtype=torch.float32, device=device)
    b_mask = torch.zeros((T, N_lrn, mask_n), dtype=torch.uint8, device=device)
    b_act = torch.zeros((T, N_lrn, 4), dtype=torch.int64, device=device)
    b_logp = torch.zeros((T, N_lrn), dtype=torch.float32, device=device)
    b_val = torch.zeros((T, N_lrn), dtype=torch.float32, device=device)
    b_rew = torch.zeros((T, N_lrn), dtype=torch.float32, device=device)
    b_done = torch.zeros((T, N_lrn), dtype=torch.bool, device=device)
    b_h0 = torch.zeros((C, N_lrn, cfg.h_dim), dtype=torch.float32, device=device)

    obs_np = np.zeros((N, obs_n), dtype=np.float32)
    mask_np = np.zeros((N, mask_n), dtype=np.uint8)
    act_np = np.zeros((N, 4), dtype=np.int32)
    rew_np = np.zeros(N, dtype=np.float32)
    done_np = np.zeros(N, dtype=np.bool_)

    h_latest = policy.init_hidden(N_lrn, device)
    h_opp = hist_policy.init_hidden(N_hst, device) if N_hst > 0 else None

    for env_i, (r0, r1, _, _) in zip(envs, row_slices):
        obs_np[r0:r1] = env_i.observations
        mask_np[r0:r1] = env_i.action_masks

    # Rolling windows for riven / darius main SOLO stats + live action casts per hero
    win_main = {"riven": deque(maxlen=cfg.window), "darius": deque(maxlen=cfg.window)}
    track_acts = (Q, W, E, R, BLINK)
    live_casts = np.zeros((N, len(track_acts)), dtype=np.int32)
    cast_win = {"riven": deque(maxlen=cfg.window), "darius": deque(maxlen=cfg.window)}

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
            k_ent_rollout = 1
            with torch.no_grad():
                for t in range(T):
                    k_ent_step = _active_k_ent(obs_np)
                    if k_ent_step > k_ent_rollout:
                        k_ent_rollout = k_ent_step

                    obs_lrn_t = torch.from_numpy(obs_np[learn_rows_np]).to(device)
                    mask_lrn_t = torch.from_numpy(mask_np[learn_rows_np]).to(device)
                    if t % L == 0:
                        b_h0[t // L].copy_(h_latest[0])

                    al, lpl, vl, hl_next = policy.act(
                        obs_lrn_t, mask_lrn_t, h_latest, k_ent=k_ent_step, hero_idx=SOLO_HERO_IDX
                    )
                    if N_hst > 0:
                        obs_hst_t = torch.from_numpy(obs_np[hist_rows_np]).to(device)
                        mask_hst_t = torch.from_numpy(mask_np[hist_rows_np]).to(device)
                        ah, _, _, ho_next = hist_policy.act(
                            obs_hst_t, mask_hst_t, h_opp, k_ent=k_ent_step, hero_idx=SOLO_HERO_IDX
                        )
                        a_both_np = torch.cat([al, ah], dim=0).to(torch.int32).cpu().numpy()
                        act_np[learn_rows_np] = a_both_np[:N_lrn]
                        act_np[hist_rows_np] = a_both_np[N_lrn:]
                    else:
                        act_np[learn_rows_np] = al.to(torch.int32).cpu().numpy()

                    # Dispatch Zig worker threads immediately, then record rollout buffers in parallel
                    for env_i, (r0, r1, _, _) in zip(envs, row_slices):
                        env_i.send(act_np[r0:r1])

                    b_obs[t].copy_(obs_lrn_t)
                    b_mask[t].copy_(mask_lrn_t)
                    b_act[t].copy_(al)
                    b_logp[t].copy_(lpl)
                    b_val[t].copy_(vl)
                    h_latest.copy_(hl_next)
                    if N_hst > 0:
                        h_opp.copy_(ho_next)

                    for ci, act_id in enumerate(track_acts):
                        live_casts[0::2, ci] += (act_np[0::2, 0] == act_id).astype(np.int32)

                    for env_i, (r0, r1, e0, _) in zip(envs, row_slices):
                        _, r_i, term_i, trunc_i, info_i = env_i.recv()
                        d_i = term_i | trunc_i
                        rew_np[r0:r1] = r_i
                        done_np[r0:r1] = d_i
                        obs_np[r0:r1] = env_i.observations
                        mask_np[r0:r1] = env_i.action_masks
                        if info_i:
                            er = info_i["episode_rows"]
                            even_er = er[(er % 2) == 0]
                            for row in even_er:
                                env_g = e0 + int(row // 2)
                                row_g = 2 * env_g
                                st = env_i.stats[row].copy()
                                h_name = "riven" if seat0_is_riven[env_g] else "darius"
                                if seat0_is_main[env_g]:
                                    win_main[h_name].append(st)
                                    cast_win[h_name].append(live_casts[row_g].copy())
                                if env_is_hist[env_g]:
                                    snap_wr[active_hist_idx] = 0.9 * snap_wr[active_hist_idx] + 0.1 * float(st[2])
                                live_casts[row_g] = 0
                            episodes += len(even_er)

                    rew_lrn_t = torch.from_numpy(rew_np[learn_rows_np]).to(device)
                    done_lrn_t = torch.from_numpy(done_np[learn_rows_np]).to(device)
                    b_rew[t].copy_(rew_lrn_t)
                    b_done[t].copy_(done_lrn_t)
                    h_latest.mul_((~done_lrn_t).to(h_latest.dtype).view(1, N_lrn, 1))
                    if N_hst > 0:
                        done_hst_t = torch.from_numpy(done_np[hist_rows_np]).to(device)
                        h_opp.mul_((~done_hst_t).to(h_opp.dtype).view(1, N_hst, 1))

                obs_lrn_t = torch.from_numpy(obs_np[learn_rows_np]).to(device)
                mask_lrn_t = torch.from_numpy(mask_np[learn_rows_np]).to(device)
                _, _, nxt_v, _ = policy.act(
                    obs_lrn_t, mask_lrn_t, h_latest, k_ent=_active_k_ent(obs_np), hero_idx=SOLO_HERO_IDX
                )
            _sync_device(device)
            t_roll = time.perf_counter() - t_start

            step += T * N_lrn

            # Pure sparse outcomes [-1, +1]: GAE directly without reward normalization
            adv = torch.zeros((T, N_lrn), dtype=torch.float32, device=device)
            last = torch.zeros(N_lrn, dtype=torch.float32, device=device)
            for t in reversed(range(T)):
                nv = nxt_v if t == T - 1 else b_val[t + 1]
                nonterm = (~b_done[t]).to(torch.float32)
                delta = b_rew[t] + cfg.gamma * nv * nonterm - b_val[t]
                last = delta + cfg.gamma * cfg.lam * nonterm * last
                adv[t] = last
            ret = adv + b_val

            # Chunk `[T, N_lrn]` -> `[C * N_lrn, L]` for recurrent PPO minibatches
            n_chunks = C * N_lrn
            c_obs = b_obs.view(C, L, N_lrn, obs_n).permute(0, 2, 1, 3).reshape(n_chunks, L, obs_n)
            c_mask = b_mask.view(C, L, N_lrn, mask_n).permute(0, 2, 1, 3).reshape(n_chunks, L, mask_n)
            c_act = b_act.view(C, L, N_lrn, 4).permute(0, 2, 1, 3).reshape(n_chunks, L, 4)
            c_logp = b_logp.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
            c_adv = adv.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
            c_ret = ret.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
            c_done = b_done.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
            c_h0 = b_h0.reshape(n_chunks, cfg.h_dim)

            policy.train()
            stat_acc = torch.zeros(4, dtype=torch.float32, device=device)
            n_mb = 0
            t_upd0 = time.perf_counter()
            for _ in range(cfg.epochs):
                perm = torch.randperm(n_chunks, device=device)
                for i in range(0, n_chunks, cfg.minibatch_chunks):
                    ci = perm[i : i + cfg.minibatch_chunks]
                    # Evaluate `[L, B, ...]`
                    mb_obs = c_obs[ci].transpose(0, 1)
                    mb_mask = c_mask[ci].transpose(0, 1)
                    mb_act = c_act[ci].transpose(0, 1)
                    mb_done = c_done[ci].transpose(0, 1)
                    mb_h0 = c_h0[ci].unsqueeze(0)
                    mb_old_lp = c_logp[ci].transpose(0, 1)
                    mb_ret = c_ret[ci].transpose(0, 1)
                    mb_adv = c_adv[ci].transpose(0, 1)

                    lp, ent, val, tent = policy.evaluate_seq(
                        mb_obs, mb_mask, mb_act, mb_h0, mb_done, k_ent=k_ent_rollout, hero_idx=SOLO_HERO_IDX
                    )

                    # Branchless per-hero advantage normalization (obs[..., 85] == is_riven)
                    m_sh = (mb_obs[:, :, 85] > 0.5).to(mb_adv.dtype)
                    m_gr = 1.0 - m_sh
                    n_sh = m_sh.sum().clamp_min(1.0)
                    n_gr = m_gr.sum().clamp_min(1.0)
                    mu_s = (mb_adv * m_sh).sum() / n_sh
                    var_s = ((mb_adv - mu_s).square() * m_sh).sum() / n_sh
                    mu_g = (mb_adv * m_gr).sum() / n_gr
                    var_g = ((mb_adv - mu_g).square() * m_gr).sum() / n_gr
                    ad = (
                        m_sh * (mb_adv - mu_s) / torch.sqrt(var_s + 1e-8)
                        + m_gr * (mb_adv - mu_g) / torch.sqrt(var_g + 1e-8)
                    )

                    ratio = (lp - mb_old_lp).exp()
                    pg1 = -ad * ratio
                    pg2 = -ad * ratio.clamp(1.0 - cfg.clip, 1.0 + cfg.clip)
                    pg_loss = torch.max(pg1, pg2).mean()
                    v_loss = 0.5 * (val - mb_ret).square().mean()
                    ent_m = ent.mean()
                    loss = pg_loss + cfg.vf * v_loss - ent_coef * ent_m

                    opt.zero_grad()
                    loss.backward()
                    torch.nn.utils.clip_grad_norm_(policy.parameters(), cfg.max_grad)
                    opt.step()

                    with torch.no_grad():
                        stat_acc[0] += pg_loss
                        stat_acc[1] += v_loss
                        stat_acc[2] += ent_m
                        stat_acc[3] += tent.mean()
                    n_mb += 1
            _sync_device(device)
            t_upd = time.perf_counter() - t_upd0

            updates += 1
            if updates % cfg.snapshot_every == 0:
                if len(snapshots) >= cfg.snapshot_keep:
                    snapshots.pop(0)
                    snap_wr.pop(0)
                snapshots.append({k: v.detach().cpu().clone() for k, v in policy.state_dict().items()})
                snap_wr.append(0.5)

            train_secs += time.perf_counter() - t_start
            pg_l, v_l, ent_m, tent_m = (stat_acc / max(1, n_mb)).cpu().tolist()

            def _win_summary(dq):
                if not dq:
                    return float("nan"), float("nan"), float("nan"), float("nan")
                a = np.asarray(dq, dtype=np.float64)
                wr = float(a[:, 2].mean())
                kw = float(((a[:, 2] > 0.75) & (a[:, 3] >= 1.0)).mean())
                sec = float(a[:, 10].mean() * 60.0)
                forf = float(a[:, 13].mean())
                return wr, kw, sec, forf

            sh_wr, sh_kw, sh_sec, sh_forf = _win_summary(win_main["riven"])
            gr_wr, gr_kw, gr_sec, gr_forf = _win_summary(win_main["darius"])
            tot_forf = np.nanmean([sh_forf, gr_forf]) if (math.isfinite(sh_forf) or math.isfinite(gr_forf)) else float("nan")

            bench_str = ""
            if step >= next_save:
                save_v2(copy.deepcopy(policy).cpu().eval(), out / f"step_{step}.pt", step=step)
                next_save += cfg.save_every

            if step >= next_eval:
                ev_all = []
                for lbl, b_pol in benches:
                    ev = eval_solo_vs_bench(policy, b_pol, cfg.eval_games, main_solo_kw, seed=1_000_003, matchups=active_matchups)
                    ev["bench"] = lbl
                    ev["step"] = step
                    ev["seconds"] = round(train_secs, 1)
                    ev_all.append(ev)
                    sc_s = "/".join(f"{x:.1f}" for x in ev["riven"]["casts"])
                    sc_g = "/".join(f"{x:.1f}" for x in ev["darius"]["casts"])
                    ksec = "-" if ev["kill_sec"] is None else f"{ev['kill_sec']:.2f}s"
                    print(
                        f"[BENCH {lbl}] step={step} wr={ev['win_rate']:.3f} "
                        f"(sh_m={ev['sh_m']['wr']:.3f} gr_m={ev['gr_m']['wr']:.3f} | "
                        f"sh_x={ev['sh_x']['wr']:.3f} gr_x={ev['gr_x']['wr']:.3f}) "
                        f"kw={ev['kill_win']*100:.0f}% ksec={ksec} sec={ev['avg_sec']:.1f}s cs={ev['cs']:.1f} forf={ev['forfeit']:.3f} | "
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
            ev = eval_solo_vs_bench(cpu_pol, b_pol, cfg.eval_games, main_solo_kw, seed=1_000_003, matchups=active_matchups)
            ev["bench"] = lbl
            ev["step"] = step
            ev["seconds"] = round(train_secs, 1)
            final_ev.append(ev)
            sc_s = "/".join(f"{x:.1f}" for x in ev["riven"]["casts"])
            sc_g = "/".join(f"{x:.1f}" for x in ev["darius"]["casts"])
            ksec = "-" if ev["kill_sec"] is None else f"{ev['kill_sec']:.2f}s"
            print(
                f"[FINAL {lbl}] step={step} wr={ev['win_rate']:.3f} "
                f"(sh_m={ev['sh_m']['wr']:.3f} gr_m={ev['gr_m']['wr']:.3f} | "
                f"sh_x={ev['sh_x']['wr']:.3f} gr_x={ev['gr_x']['wr']:.3f}) "
                f"kw={ev['kill_win']*100:.0f}% ksec={ksec} sec={ev['avg_sec']:.1f}s cs={ev['cs']:.1f} forf={ev['forfeit']:.3f} | "
                f"sh(q/w/e/r/bk)={sc_s} | gr(q/w/e/r/bk)={sc_g}",
                flush=True,
            )
        g_lbl, g_pol = benches[-1]
        ev_g = eval_solo_vs_bench(cpu_pol, g_pol, min(32, cfg.eval_games), main_solo_kw, seed=1_000_003, greedy=True, matchups=active_matchups)
        sc_sg = "/".join(f"{x:.1f}" for x in ev_g["riven"]["casts"])
        sc_gg = "/".join(f"{x:.1f}" for x in ev_g["darius"]["casts"])
        ksec_g = "-" if ev_g["kill_sec"] is None else f"{ev_g['kill_sec']:.2f}s"
        print(
            f"[FINAL-GREEDY {g_lbl}] step={step} wr={ev_g['win_rate']:.3f} "
            f"(sh_m={ev_g['sh_m']['wr']:.3f} gr_m={ev_g['gr_m']['wr']:.3f} | "
            f"sh_x={ev_g['sh_x']['wr']:.3f} gr_x={ev_g['gr_x']['wr']:.3f}) "
            f"kw={ev_g['kill_win']*100:.0f}% ksec={ksec_g} sec={ev_g['avg_sec']:.1f}s cs={ev_g['cs']:.1f} forf={ev_g['forfeit']:.3f} | "
            f"sh(q/w/e/r/bk)={sc_sg} | gr(q/w/e/r/bk)={sc_gg}",
            flush=True,
        )
        mark_best(final_ev)
    (out / "eval.json").write_text(json.dumps(evals + final_ev, indent=1))

    best_path = out / "best.pt"
    rec_pol = load_v2(best_path, "cpu") if best_path.exists() else cpu_pol
    rep_dir = Path(cfg.replay_dir) / run_id
    replays_recorded = record_training_replays(
        rec_pol, benches, active_matchups, main_solo_kw, cfg.max_minutes, rep_dir, cfg.record_replays, cfg.seed
    )

    primary_fin = final_ev[-1] if final_ev else None
    summary = {
        "id": run_id,
        "git": _git_rev(),
        "load": _loadavg(),
        "arch": "v2",
        "sim": f"moonenv-solo+{device.type}",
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
        "replay_dir": str(rep_dir) if replays_recorded > 0 else "",
        "replays_recorded": replays_recorded,
    }
    with open(cfg.log, "a") as f:
        f.write(json.dumps(summary) + "\n")
    print(json.dumps(summary), flush=True)


if __name__ == "__main__":
    main()

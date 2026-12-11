"""Pure Self-Play Recurrent PPO on SOLO rules (First Blood / First Tower / N CS) with PolicyV2.

Zero scripted bots, zero BC, zero priors, zero manual dense rewards: pure +1 / -1 outcome reward,
shared dual-hero PolicyV2 (`riven` 锐雯 vs `darius` 德莱厄斯), and PFSP historical pool.
"""

from __future__ import annotations

import argparse
import contextlib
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
    load_v2_warmstart,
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
    a("--arch", default="v2", choices=("v2", "trxl", "resgru", "deltanet", "mamba2", "polar", "polar2", "lstm"))
    a("--ctx-len", type=int, default=16)
    a("--n-layers", type=int, default=2)
    a("--ffn-dim", type=int, default=0)

    # SOLO & curriculum env settings
    a("--solo-kills", type=int, default=1)
    a("--solo-towers", type=int, default=1)
    a("--solo-cs", type=int, default=100)
    a("--max-minutes", type=float, default=8.0)
    a("--leash", type=float, default=1500.0)
    a("--leash-self-only", type=int, default=1)
    a("--start-level", type=int, default=1)
    a("--start-level-max", type=int, default=0)
    a("--start-gold", type=float, default=0.0)
    a("--waves", type=int, default=2, help="lane wave bitmask (2=mid, 0=off)")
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
    a("--arena-rand-center", action="store_true", help="randomize arena center & angle across the map")
    a("--rand-cd-prob", type=float, default=0.0, help="probability a skill Q/W/E/R starts on partial cooldown")
    a("--rand-cd-max", type=float, default=0.0, help="max initial skill cooldown in seconds")
    a("--rand-disable-prob", type=float, default=0.0, help="probability a skill Q/W/E/R is disabled for the match")
    a("--rand-blink-prob", type=float, default=0.0, help="probability blink starts disabled or on cooldown")
    a("--matchups", default="cross3", help="cross9 (all 9 top heroes, 72 cross pairs) | cross3 (6 cross pairs) | cross2 | comma-separated cross pairs")
    a("--mix-duel-frac", type=float, default=0.0, help="fraction of envs running face-to-face duel curriculum")
    a("--mirror-frac", type=float, default=0.67, help="fraction of envs running mirror matchups (split evenly riven/darius)")
    a("--duel-spawn-mid", type=float, default=350.0)
    a("--duel-start-level", type=int, default=6)
    a("--duel-start-gold", type=float, default=1200.0)
    a("--duel-start-hp-min", type=float, default=0.45)
    a("--duel-max-minutes", type=float, default=2.0)

    # Self-play & opponent pool
    a("--init", default="")
    a("--resume", default="", help="resume from a previous run dir or train_state.pt (restores policy, Adam, PFSP pool, counters)")
    a("--init-pool", default="", help="seed PFSP snapshot pool from checkpoints in a previous run dir (for legacy runs without train_state.pt)")
    a("--pool-latest", type=float, default=0.5)
    a("--pool-hist", type=float, default=0.5)
    a("--snapshot-every", type=int, default=20)
    a("--snapshot-keep", type=int, default=32)
    a("--frozen-opp", default="", help="frozen opponent checkpoint path for Exploiter training (disables snapshot pool updates)")

    # Budget & eval
    a("--steps", type=float, default=0)
    a("--minutes", type=float, default=-1.0, help="wall-clock budget in minutes (-1 = 4.0 if --steps==0 else unlimited)")
    a("--save-every", type=float, default=1e6)
    a("--eval-every", type=float, default=2e6)
    a("--eval-games", type=int, default=64)
    a("--bench-ckpts", default="", help="comma-separated label=path or path list of frozen benchmarks")
    a("--window", type=int, default=200)
    a("--torch-threads", type=int, default=1)
    a("--device", default="auto", choices=("auto", "cpu", "cuda", "mps"))
    a("--bf16", action="store_true", help="enable bfloat16 autocast on CUDA (A100/H100 TensorCores)")
    a("--compile-rollout", default="auto", choices=("auto", "on", "off"), help="torch.compile(reduce-overhead) CUDA rollout step")
    a("--fast-ops", default="auto", choices=("auto", "on", "off"), help="use C/AMX rollout + Metal GRU/logp_ent/GAE ops for arch=v2 on MPS")
    a("--terrain-rays", default="brush", choices=("none", "brush", "blink", "both"), help="extra 16-dir terrain ray channels")
    a("--combat-vis", default="on", choices=("on", "off"), help="16-float combat perception block (self AA cd + foe facing/aim/threats/vitals-on-me)")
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
    kw = dict(solo_kw)
    waves = int(kw.pop("waves", 0b010))
    return MoonEnv(
        num_envs=num_envs,
        seats=solo_seats(h0, h1),
        threads=threads,
        waves=waves,
        fog=True,
        swap_sides=True,
        seed=seed,
        **kw,
    )


_HERO_ORDER = ("warden", "ash", "aatrox", "riven", "fiora", "irelia", "camille", "darius", "mordekaiser", "volibear", "sett")
_HERO_ID = {h: i for i, h in enumerate(_HERO_ORDER)}
_ID_TO_HERO = {i: h for i, h in enumerate(_HERO_ORDER)}
_HEROES = ("riven", "darius", "fiora")
_HEROES_9 = ("aatrox", "riven", "fiora", "irelia", "camille", "darius", "mordekaiser", "volibear", "sett")
_HERO_SHORT = {
    "aatrox": "aa",
    "riven": "ri",
    "fiora": "fi",
    "irelia": "ir",
    "camille": "ca",
    "darius": "da",
    "mordekaiser": "mo",
    "volibear": "vo",
    "sett": "se",
}
_POOL_MASK_9 = 0x7FC
_CROSS_2 = (
    ("sh_x", "riven", "darius"),
    ("gr_x", "darius", "riven"),
)
_ALL_MATCHUPS = (
    ("sh_x", "riven", "darius"),
    ("gr_x", "darius", "riven"),
    ("sh_gl", "riven", "fiora"),
    ("gl_sh", "fiora", "riven"),
    ("gr_gl", "darius", "fiora"),
    ("gl_gr", "fiora", "darius"),
)
SOLO_HERO_IDX = (0, 5)


def _active_k_ent(obs_arr: np.ndarray) -> int:
    nz = np.flatnonzero((obs_arr[:, 472:1624:48] > 0.5).any(axis=0))
    return int(nz[-1]) + 1 if nz.size else 1


def _parse_matchups(spec: str) -> list[tuple[str, str, str]]:
    low = spec.strip().lower()
    if not low or low in ("all", "cross3"):
        return list(_ALL_MATCHUPS)
    if low == "cross2":
        return list(_CROSS_2)
    wanted = {tok.strip() for tok in spec.split(",") if tok.strip()}
    if wanted & {"sh_m", "gr_m", "gl_m"}:
        raise ValueError("mirror matchups (sh_m/gr_m/gl_m) are disabled; use cross3 or cross2")
    out = [m for m in _ALL_MATCHUPS if m[0] in wanted]
    if not out:
        raise ValueError(f"unknown --matchups {spec!r}")
    return out


def _matchup_pool(spec: str) -> tuple[list[tuple[str, str, str]], int, tuple[str, ...]]:
    if spec.strip().lower() == "cross9":
        return [("cross9", "aatrox", "riven")], _POOL_MASK_9, _HEROES_9
    return _parse_matchups(spec), 0, _HEROES


def _cross9_replay_pairs() -> list[tuple[str, str, str]]:
    pairs: list[tuple[str, str, str]] = []
    n = len(_HEROES_9)
    for off in (1, 4):
        for i in range(n):
            h0, h1 = _HEROES_9[i], _HEROES_9[(i + off) % n]
            pairs.append((f"{_HERO_SHORT[h0]}_{_HERO_SHORT[h1]}", h0, h1))
    return pairs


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
    pool_mask: int = 0,
    heroes: tuple[str, ...] | None = None,
) -> dict:
    """Evaluate `policy` (seat 0) vs frozen `bench` (seat 5) over selected matchups or a hero pool."""
    active_m = matchups or list(_ALL_MATCHUPS)
    active_heroes = heroes or (_HEROES_9 if pool_mask != 0 else _HEROES)
    dev = next(policy.parameters()).device
    opp_dev = bench.to(dev)
    policy.eval()
    opp_dev.eval()
    torch.manual_seed(0)

    fs_pol = max(1, int(getattr(policy, "frameskip", 4)))
    fs_opp = max(1, int(getattr(opp_dev, "frameskip", 4)))
    env_fs = math.gcd(fs_pol, fs_opp)
    stride_pol = fs_pol // env_fs
    stride_opp = fs_opp // env_fs

    eval_kw = {
        k: v
        for k, v in solo_kw.items()
        if k not in ("hero_pool_mask", "hero_pair_offset", "hero_pool_shuffle")
    }
    eval_kw["frameskip"] = env_fs
    eval_waves = int(eval_kw.pop("waves", 0b010))

    if pool_mask != 0:
        specs = []
        rem_e = max(1, games)
        pair_off = 0
        chunk_idx = 0
        while rem_e > 0:
            cur_e = min(288, rem_e)
            specs.append(("cross9", "aatrox", "riven", cur_e, seed + chunk_idx * 100, pair_off))
            pair_off += cur_e
            rem_e -= cur_e
            chunk_idx += 1
    else:
        k_m = len(active_m)
        base_n = max(1, games // k_m)
        rem = max(0, games - base_n * k_m)
        specs = [
            (key, h0, h1, base_n + (1 if idx < rem else 0), seed + idx * 100, 0)
            for idx, (key, h0, h1) in enumerate(active_m)
            if base_n + (1 if idx < rem else 0) > 0
        ]

    track = (Q, W, E, R, BLINK)
    by_matchup: dict[str, list[tuple[np.ndarray, np.ndarray]]] = {} if pool_mask != 0 else {m[0]: [] for m in _ALL_MATCHUPS}
    by_hero: dict[str, list[tuple[np.ndarray, np.ndarray]]] = {h: [] for h in active_heroes}
    all_rows: list[tuple[np.ndarray, np.ndarray]] = []

    for mkey, h0_def, h1_def, n_e, sd, pair_off in specs:
        env = MoonEnv(
            num_envs=n_e,
            seats=solo_seats(h0_def, h1_def),
            threads=min(12, max(1, n_e // 2)),
            waves=eval_waves,
            fog=True,
            swap_sides=True,
            seed=sd,
            hero_pool_mask=pool_mask,
            hero_pair_offset=pair_off,
            hero_pool_shuffle=False,
            **eval_kw,
        )
        try:
            env.reset(seed=sd)
            N = 2 * n_e
            h_pol = policy.init_hidden(n_e, dev)
            h_opp = opp_dev.init_hidden(n_e, dev)
            finished = np.zeros(n_e, dtype=bool)
            casts = np.zeros((n_e, len(track)), dtype=np.float32)
            left = n_e
            step_idx = 0
            zero_act = np.zeros((n_e, 4), dtype=np.int32)
            while left > 0:
                run_pol = (step_idx % stride_pol) == 0
                run_opp = (step_idx % stride_opp) == 0
                if run_pol or run_opp:
                    obs_np = env.observations
                    k_step = _active_k_ent(obs_np)
                    obs_t = torch.from_numpy(obs_np).to(dev)
                    mask_t = torch.from_numpy(env.action_masks).to(dev)
                if run_pol:
                    a_pol, _, _, h_pol = policy.act(obs_t[0::2], mask_t[0::2], h_pol, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX)
                    a_p_np = a_pol.cpu().numpy()
                else:
                    a_p_np = zero_act
                if run_opp:
                    a_opp, _, _, h_opp = opp_dev.act(obs_t[1::2], mask_t[1::2], h_opp, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX)
                    a_o_np = a_opp.cpu().numpy()
                else:
                    a_o_np = zero_act
                a_np = np.empty((N, 4), dtype=np.int32)
                a_np[0::2] = a_p_np
                a_np[1::2] = a_o_np

                active = ~finished
                if run_pol:
                    for ci, act_id in enumerate(track):
                        casts[active, ci] += (a_p_np[active, 0] == act_id).astype(np.float32)

                _, _, term, trunc, _ = env.step(a_np)
                step_idx += 1
                done_e = (term | trunc)[0::2]
                if done_e.any():
                    d_t = torch.from_numpy(done_e).to(dev).view(1, n_e, 1)
                    h_pol = h_pol * (~d_t).to(h_pol.dtype)
                    h_opp = h_opp * (~d_t).to(h_opp.dtype)
                    for idx in np.flatnonzero(done_e):
                        if not finished[idx]:
                            finished[idx] = True
                            st = env.stats[2 * idx].copy()
                            item = (st, casts[idx].copy())
                            if pool_mask != 0:
                                h0 = _ID_TO_HERO.get(int(round(float(st[17]))), h0_def)
                                h1 = _ID_TO_HERO.get(int(round(float(st[18]))), h1_def)
                                pkey = f"{_HERO_SHORT.get(h0, h0[:2])}_{_HERO_SHORT.get(h1, h1[:2])}"
                                by_matchup.setdefault(pkey, []).append(item)
                                if h0 in by_hero:
                                    by_hero[h0].append(item)
                            else:
                                by_matchup[mkey].append(item)
                                by_hero[h0_def].append(item)
                            all_rows.append(item)
                            left -= 1
        finally:
            env.close()

    tot = _summarize_group(all_rows)
    res = {
        "games": len(all_rows),
        "win_rate": tot["wr"],
        "kill_win": tot["kw"],
        "avg_sec": tot["sec"],
        "kill_sec": tot["kill_sec"],
        "cs": tot["cs"],
        "forfeit": tot["forf"],
    }
    if pool_mask != 0:
        res["cross9"] = tot
        res["by_pair"] = {k: _summarize_group(v)["wr"] for k, v in sorted(by_matchup.items()) if v}
    else:
        for m in _ALL_MATCHUPS:
            res[m[0]] = _summarize_group(by_matchup[m[0]])
    for h in active_heroes:
        res[h] = _summarize_group(by_hero[h])
    return res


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

    rec_kw = {
        k: v
        for k, v in main_solo_kw.items()
        if k not in ("frameskip", "max_minutes", "leash", "leash_self_only", "hero_pool_mask", "hero_pair_offset", "hero_pool_shuffle")
    }
    if out_dir.exists():
        for p in out_dir.glob("*.moonrep"):
            p.unlink()
    out_dir.mkdir(parents=True, exist_ok=True)
    tmp_dir = out_dir / "_tmp"
    dev_cpu = torch.device("cpu")
    n_bench = (count // 2) if benches else 0
    b_lbl, b_pol = benches[-1] if benches else ("", pol_cpu)
    if benches:
        b_pol = b_pol.to(dev_cpu)
    pol_cpu = pol_cpu.to(dev_cpu)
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
    eff_minutes = (0.0 if cfg.steps > 0 else 4.0) if cfg.minutes < 0.0 else cfg.minutes
    assert cfg.rollout % cfg.seq_len == 0, "--rollout must be divisible by --seq-len"
    torch.manual_seed(cfg.seed)
    np.random.seed(cfg.seed)
    random.seed(cfg.seed)
    torch.set_num_threads(cfg.torch_threads)
    device = _resolve_device(cfg.device)
    if device.type == "cuda":
        torch.set_float32_matmul_precision("high")
        torch.backends.cuda.matmul.allow_tf32 = True
        torch.backends.cudnn.allow_tf32 = True
    use_bf16 = bool(cfg.bf16 and device.type == "cuda")
    amp_ctx = (lambda: torch.amp.autocast("cuda", dtype=torch.bfloat16)) if use_bf16 else contextlib.nullcontext

    run_id = time.strftime("%Y%m%d-%H%M%S") + f"-{cfg.name}-s{cfg.seed}"
    out = Path(cfg.out) / run_id
    out.mkdir(parents=True, exist_ok=True)
    gpu_name = torch.cuda.get_device_name(0) if device.type == "cuda" else ("Apple MPS" if device.type == "mps" else "cpu")
    meta = {"id": run_id, "git": _git_rev(), "load": _loadavg(), "gpu": gpu_name, "config": vars(cfg)}
    (out / "config.json").write_text(json.dumps(meta, indent=1))

    active_matchups, pool_mask, active_heroes = _matchup_pool(cfg.matchups)
    active_hero_ids = tuple(_HERO_ID[h] for h in active_heroes)
    main_solo_kw = dict(
        frameskip=cfg.frameskip,
        max_minutes=cfg.max_minutes,
        leash=cfg.leash,
        leash_self_only=bool(cfg.leash_self_only),
        solo_kills=cfg.solo_kills,
        solo_towers=cfg.solo_towers,
        solo_cs=cfg.solo_cs,
        waves=cfg.waves,
        start_level=cfg.start_level,
        start_level_max=cfg.start_level_max,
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
        arena_rand_center=bool(cfg.arena_rand_center),
        rand_cd_prob=float(cfg.rand_cd_prob),
        rand_cd_max=float(cfg.rand_cd_max),
        rand_disable_prob=float(cfg.rand_disable_prob),
        rand_blink_prob=float(cfg.rand_blink_prob),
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
    if pool_mask != 0:
        main_solo_kw["hero_pool_mask"] = pool_mask
        main_solo_kw["hero_pool_shuffle"] = True
        duel_solo_kw["hero_pool_mask"] = pool_mask
        duel_solo_kw["hero_pool_shuffle"] = True

    e_duel = int(round(cfg.envs * cfg.mix_duel_frac))
    if e_duel > 0 and e_duel % 2 == 1:
        e_duel += 1
    e_duel = min(e_duel, cfg.envs - (cfg.envs % 2))
    e_main = cfg.envs - e_duel

    def _add_group_specs(specs_out: list, kind: str, count: int, kw: dict, base_seed: int):
        if count <= 0:
            return
        if pool_mask != 0:
            specs_out.append((kind, "aatrox", "riven", count, kw, base_seed + 1))
            return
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

    terrain_map = {"none": (0, 0), "brush": (1, 0), "blink": (0, 1), "both": (1, 1)}
    use_combat_vis = cfg.combat_vis == "on"
    resumed_state = None
    if cfg.resume:
        r_p = Path(cfg.resume)
        ts_path = (r_p / "train_state.pt") if r_p.is_dir() else r_p
        resumed_state = torch.load(ts_path, map_location="cpu", weights_only=False)
        c = resumed_state["config"]
        tc = c.get("terrain_ch")
        cv = c.get("combat_vis")
        policy = PolicyV2(
            c["obs_n"],
            c["dims"],
            c["h_dim"],
            c["d_ent"],
            c["n_heads"],
            terrain_ch=tuple(tc) if tc is not None else None,
            combat_vis=bool(cv) if cv is not None else None,
            frameskip=int(c.get("frameskip", cfg.frameskip)),
            arch=str(c.get("arch", cfg.arch)),
            ctx_len=int(c.get("ctx_len", cfg.ctx_len)),
            n_layers=int(c.get("n_layers", cfg.n_layers)),
            ffn_dim=int(c.get("ffn_dim", cfg.ffn_dim)),
        )
        policy.load_state_dict(resumed_state["policy"])
        policy = policy.to(device)
    elif cfg.init:
        policy = load_v2_warmstart(cfg.init, device, obs_n=obs_n, combat_vis=use_combat_vis, frameskip=cfg.frameskip)
    else:
        policy = PolicyV2(
            obs_n,
            envs[0].action_dims,
            cfg.h_dim,
            cfg.d_ent,
            cfg.n_heads,
            terrain_ch=terrain_map[cfg.terrain_rays],
            combat_vis=use_combat_vis,
            frameskip=cfg.frameskip,
            arch=cfg.arch,
            ctx_len=cfg.ctx_len,
            n_layers=cfg.n_layers,
            ffn_dim=cfg.ffn_dim,
        ).to(device)

    bench_init_path = out / "bench_init.pt"
    resume_bench_src = (Path(cfg.resume) if Path(cfg.resume).is_dir() else Path(cfg.resume).parent) / "bench_init.pt" if cfg.resume else None
    if resume_bench_src is not None and resume_bench_src.is_file() and resume_bench_src.resolve() != bench_init_path.resolve():
        shutil.copy2(resume_bench_src, bench_init_path)
    elif not bench_init_path.is_file():
        save_v2(copy.deepcopy(policy).cpu().eval(), bench_init_path, step=0)
    bench_specs = _parse_benchmarks(cfg.bench_ckpts, bench_init_path)
    benches = [(lbl, load_v2(p, "cpu")) for lbl, p in bench_specs]

    if cfg.frozen_opp:
        snapshots: list[dict] = []
        snap_wr: list[float] = [0.5]
        hist_policy = load_v2(cfg.frozen_opp, device=device).eval()
        assert hist_policy.frameskip == cfg.frameskip, (
            f"frozen_opp frameskip={hist_policy.frameskip} != cfg.frameskip={cfg.frameskip}"
        )
    elif resumed_state is not None:
        snapshots = [
            {k: (v.float() if v.is_floating_point() else v.clone()) for k, v in sd.items()}
            for sd in resumed_state["snapshots"]
        ]
        snap_wr = [float(x) for x in resumed_state["snap_wr"]]
        while len(snapshots) > cfg.snapshot_keep:
            snapshots.pop(0)
            snap_wr.pop(0)
        if not snapshots:
            snapshots = [{k: v.detach().cpu().clone() for k, v in policy.state_dict().items()}]
            snap_wr = [0.5]
        hist_policy = copy.deepcopy(policy).to(device).eval()
        hist_policy.load_state_dict(snapshots[0])
    elif cfg.init_pool:
        pool_dir = Path(cfg.init_pool)
        pool_paths: list[Path] = []
        if (pool_dir / "bench_init.pt").is_file():
            pool_paths.append(pool_dir / "bench_init.pt")
        step_pts: list[tuple[int, Path]] = []
        for sp in pool_dir.glob("step_*.pt"):
            try:
                step_pts.append((int(sp.stem.split("_", 1)[1]), sp))
            except Exception:
                pass
        step_pts.sort(key=lambda x: x[0])
        pool_paths.extend(p for _, p in step_pts)
        if (pool_dir / "model.pt").is_file():
            pool_paths.append(pool_dir / "model.pt")
        if len(pool_paths) > cfg.snapshot_keep:
            pool_paths = pool_paths[-cfg.snapshot_keep :]
        snapshots = []
        for pp in pool_paths:
            ck_p = torch.load(pp, map_location="cpu", weights_only=False)
            snapshots.append({k: (v.float() if v.is_floating_point() else v.clone()) for k, v in ck_p["state"].items()})
        if not snapshots:
            snapshots = [{k: v.detach().cpu().clone() for k, v in policy.state_dict().items()}]
        snap_wr = [0.5] * len(snapshots)
        hist_policy = copy.deepcopy(policy).to(device).eval()
        hist_policy.load_state_dict(snapshots[0])
        print(f"[init_pool] loaded {len(snapshots)} snapshots from {cfg.init_pool}", flush=True)
    else:
        snapshots = [{k: v.detach().cpu().clone() for k, v in policy.state_dict().items()}]
        snap_wr = [0.5]
        hist_policy = copy.deepcopy(policy).to(device).eval()
    for p in hist_policy.parameters():
        p.requires_grad_(False)
    active_hist_idx = 0

    frozen_opp_v2_ok = (not cfg.frozen_opp) or (getattr(hist_policy, "arch", "v2") == "v2")
    valid_h = (policy.h_dim == 64) or (128 <= policy.h_dim <= 2048 and policy.h_dim % 128 == 0)
    can_fast = (
        policy.arch == "v2"
        and device.type == "mps"
        and valid_h
        and frozen_opp_v2_ok
    )
    if cfg.fast_ops == "on" and not can_fast:
        raise RuntimeError(
            f"--fast-ops on requires arch=v2, device=mps, (H==64 or (128<=H<=2048 & H%128==0)) "
            f"(got arch={policy.arch} dev={device.type} h_dim={policy.h_dim})"
        )
    use_fast = (cfg.fast_ops == "on") or (cfg.fast_ops == "auto" and can_fast)
    opt_kw = dict(lr=cfg.lr, eps=1e-5)
    if device.type == "cuda":
        opt_kw["fused"] = True
    elif use_fast and device.type == "mps":
        opt_kw["foreach"] = True
    opt = torch.optim.Adam(policy.parameters(), **opt_kw)
    if resumed_state is not None and "opt" in resumed_state:
        opt.load_state_dict(resumed_state["opt"])
        for st_dict in opt.state.values():
            for sk, sv in list(st_dict.items()):
                if torch.is_tensor(sv):
                    st_dict[sk] = sv.to(device=device)

    tot_pool = cfg.pool_latest + (cfg.pool_hist if (snapshots or cfg.frozen_opp) else 0.0)
    hist_frac = (cfg.pool_hist / tot_pool) if (tot_pool > 0.0 and cfg.pool_hist > 0.0) else 0.0

    # Static per-pool split: first `n_lat` envs run latest vs latest; remaining `n_his` run latest vs hist.
    row_slices = []
    seat0_hero: list[str] = []
    seat0_is_main = np.zeros(E_tot, dtype=bool)
    env_is_hist = np.zeros(E_tot, dtype=bool)
    learn_rows_list: list[int] = []
    hist_rows_list: list[int] = []
    r_off, e_off = 0, 0
    for kind, h0, h1, n_e, na_e in env_meta:
        row_slices.append((r_off, r_off + na_e, e_off, e_off + n_e))
        seat0_hero.extend([h0] * n_e)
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
    if cfg.frozen_opp:
        print(
            f"[frozen_opp] {cfg.frozen_opp} (arch={hist_policy.arch} fs={hist_policy.frameskip}) "
            f"hist_frac={hist_frac:.2f} learn_rows={N_lrn} hist_rows={N_hst}",
            flush=True,
        )

    use_cuda_rollout = (not use_fast) and (device.type == "cuda")
    if use_cuda_rollout:
        obs_pin = torch.zeros((N, obs_n), dtype=torch.float32, pin_memory=True)
        mask_pin = torch.zeros((N, mask_n), dtype=torch.uint8, pin_memory=True)
        act_pin = torch.zeros((N, 4), dtype=torch.int32, pin_memory=True)
        done_pin = torch.zeros(N, dtype=torch.bool, pin_memory=True)
        obs_np = obs_pin.numpy()
        mask_np = mask_pin.numpy()
        act_np = act_pin.numpy()
        done_np = done_pin.numpy()
    else:
        obs_pin = mask_pin = act_pin = done_pin = None
        obs_np = np.zeros((N, obs_n), dtype=np.float32)
        mask_np = np.zeros((N, mask_n), dtype=np.uint8)
        act_np = np.zeros((N, 4), dtype=np.int32)
        done_np = np.zeros(N, dtype=np.bool_)
    rew_np = np.zeros(N, dtype=np.float32)

    if use_fast:
        from moonrl.fast_ops import FastPolicyRunner, fast_act_pair, fast_slice_ent_np, fused_gae_mps

        lrn_runner = FastPolicyRunner(policy, max_B=N_lrn, hero_idx=SOLO_HERO_IDX, n_slices=3)
        hst_runner = FastPolicyRunner(hist_policy, max_B=N_hst, hero_idx=SOLO_HERO_IDX, n_slices=1) if N_hst > 0 else None
        if cfg.frozen_opp and hst_runner is not None:
            hst_runner.sync_from_policy(hist_policy)
        b_self_np = np.zeros((T, N_lrn, lrn_runner.self_in), dtype=np.float32)
        b_hero_np = np.zeros((T, N_lrn, 2, 24), dtype=np.float32)
        b_ent_np = np.zeros((T, N_lrn, 24, 48), dtype=np.float32)
        ent_compact_flat = np.empty(T * N_lrn * 24 * 48, dtype=np.float32)
        b_hid_np = np.zeros((T, N_lrn), dtype=np.int32)
        b_mask_np = np.zeros((T, N_lrn, mask_n), dtype=np.uint8)
        b_act_np = np.zeros((T, N_lrn, 4), dtype=np.int64)
        b_logp_np = np.zeros((T, N_lrn), dtype=np.float32)
        b_val_np = np.zeros((T, N_lrn), dtype=np.float32)
        b_rew_np = np.zeros((T, N_lrn), dtype=np.float32)
        b_done_np = np.zeros((T, N_lrn), dtype=np.bool_)
        b_h0_np = np.zeros((C, N_lrn, policy.state_dim), dtype=np.float32)
        h_latest_np = np.zeros((N_lrn, policy.state_dim), dtype=np.float32)
        h_latest_next_np = np.zeros((N_lrn, policy.state_dim), dtype=np.float32)
        h_opp_np = np.zeros((N_hst, hist_policy.state_dim), dtype=np.float32) if N_hst > 0 else None
        h_opp_next_np = np.zeros((N_hst, hist_policy.state_dim), dtype=np.float32) if N_hst > 0 else None
        nxt_v_np = np.zeros(N_lrn, dtype=np.float32)
        fast_seed_rng = np.random.default_rng(cfg.seed * 10007 + 13)
        use_compile_rollout = False
        _cuda_steps: dict[int, object] = {}
        print(
            f"[fast_ops] enabled C/AMX rollout + Metal GRU/logp_ent/GAE (h_dim={policy.h_dim} learn={N_lrn} hist={N_hst})",
            flush=True,
        )
    else:
        lrn_runner = hst_runner = None
        b_obs = torch.zeros((T, N_lrn, obs_n), dtype=torch.float32, device=device)
        b_mask = torch.zeros((T, N_lrn, mask_n), dtype=torch.uint8, device=device)
        b_act = torch.zeros((T, N_lrn, 4), dtype=torch.int64, device=device)
        b_logp = torch.zeros((T, N_lrn), dtype=torch.float32, device=device)
        b_val = torch.zeros((T, N_lrn), dtype=torch.float32, device=device)
        b_rew = torch.zeros((T, N_lrn), dtype=torch.float32, device=device)
        b_done = torch.zeros((T, N_lrn), dtype=torch.bool, device=device)
        b_h0 = torch.zeros((C, N_lrn, policy.state_dim), dtype=torch.float32, device=device)
        h_latest = policy.init_hidden(N_lrn, device)
        h_opp = hist_policy.init_hidden(N_hst, device) if N_hst > 0 else None
        use_compile_rollout = False
        _cuda_steps = {}
        if use_cuda_rollout:
            b_rew_cpu = torch.zeros((T, N_lrn), dtype=torch.float32, pin_memory=True)
            b_done_cpu = torch.zeros((T, N_lrn), dtype=torch.bool, pin_memory=True)
            b_rew_np = b_rew_cpu.numpy()
            b_done_np = b_done_cpu.numpy()
            obs_gpu = torch.zeros((N, obs_n), dtype=torch.float32, device=device)
            mask_gpu = torch.zeros((N, mask_n), dtype=torch.uint8, device=device)
            done_gpu = torch.zeros(N, dtype=torch.bool, device=device)
            learn_rows_t = torch.from_numpy(learn_rows_np).to(device)
            hist_rows_t = torch.from_numpy(hist_rows_np).to(device)
            use_compile_rollout = (cfg.compile_rollout == "on") or (cfg.compile_rollout == "auto" and policy.arch == "v2")

            def _get_cuda_step(k_ent_c: int):
                fn = _cuda_steps.get(k_ent_c)
                if fn is not None:
                    return fn

                def _raw_step(obs_g, mask_g, h_l, h_o):
                    with amp_ctx():
                        obs_l = obs_g[learn_rows_t]
                        mask_l = mask_g[learn_rows_t]
                        al, lpl, vl, hl_next = policy.act(
                            obs_l, mask_l, h_l, k_ent=k_ent_c, hero_idx=SOLO_HERO_IDX
                        )
                        act_out = torch.empty((N, 4), dtype=torch.int32, device=device)
                        act_out.index_copy_(0, learn_rows_t, al.to(torch.int32))
                        if N_hst > 0:
                            obs_h = obs_g[hist_rows_t]
                            mask_h = mask_g[hist_rows_t]
                            ah, _, _, ho_next = hist_policy.act(
                                obs_h, mask_h, h_o, k_ent=k_ent_c, hero_idx=SOLO_HERO_IDX
                            )
                            act_out.index_copy_(0, hist_rows_t, ah.to(torch.int32))
                        else:
                            ho_next = h_l
                    return obs_l, mask_l, al, lpl, vl, hl_next, ho_next, act_out

                compiled = torch.compile(_raw_step, mode="reduce-overhead") if use_compile_rollout else _raw_step
                _cuda_steps[k_ent_c] = compiled
                return compiled

            print(
                f"[cuda_rollout] pinned=on compile={'on' if use_compile_rollout else 'off'} (learn={N_lrn} hist={N_hst})",
                flush=True,
            )

    for env_i, (r0, r1, _, _) in zip(envs, row_slices):
        obs_np[r0:r1] = env_i.observations
        mask_np[r0:r1] = env_i.action_masks

    # Rolling windows for main SOLO stats + live action casts per hero
    win_main = {h: deque(maxlen=cfg.window) for h in active_heroes}
    track_acts = (Q, W, E, R, BLINK)
    live_casts = np.zeros((N, len(track_acts)), dtype=np.int32)
    cast_win = {h: deque(maxlen=cfg.window) for h in active_heroes}

    curve_f = open(out / "curve.csv", "w", newline="")
    curve = csv.writer(curve_f, lineterminator="\n")
    if pool_mask != 0:
        curve.writerow(
            ["step", "seconds", "sps", "episodes", "win_rate", "kw", "sec"]
            + [f"{_HERO_SHORT[h]}_wr" for h in active_heroes]
            + [f"{_HERO_SHORT[h]}_kw" for h in active_heroes]
            + [f"{_HERO_SHORT[h]}_sec" for h in active_heroes]
            + ["forf", "pg_loss", "v_loss", "entropy", "type_entropy", "lr", "bench_wr"]
        )
    else:
        curve.writerow([
            "step", "seconds", "sps", "episodes", "sh_wr", "sh_kw", "sh_sec", "gr_wr", "gr_kw", "gr_sec",
            "gl_wr", "gl_kw", "gl_sec", "forf", "pg_loss", "v_loss", "entropy", "type_entropy", "lr", "bench_wr",
        ])

    budget_steps = cfg.steps if cfg.steps > 0 else float("inf")
    budget_secs = eff_minutes * 60.0 if eff_minutes > 0 else float("inf")
    if resumed_state is not None:
        step = int(resumed_state["step"])
        train_secs = float(resumed_state["train_secs"])
        episodes = int(resumed_state["episodes"])
        updates = int(resumed_state["updates"])
        best_sc = tuple(resumed_state.get("best_sc", (-1.0, -1.0, -1e9))) if (out / "best.pt").exists() else (-1.0, -1.0, -1e9)
        if cfg.steps > 0 and cfg.steps <= step:
            raise RuntimeError(f"--steps ({cfg.steps}) must exceed resumed step ({step})")
        print(f"[resume] {ts_path} step={step} updates={updates} snapshots={len(snapshots)}", flush=True)
    else:
        step, train_secs, episodes, updates = 0, 0.0, 0, 0
        best_sc = (-1.0, -1.0, -1e9)
    step_start = step
    secs_start = train_secs
    evals: list[dict] = []
    next_save = (step_start + cfg.save_every) if cfg.save_every > 0 else float("inf")
    next_eval = (step_start + cfg.eval_every) if cfg.eval_every > 0 else float("inf")

    def _save_train_state(ts_out: Path, pol_cpu=None):
        p_sd = (pol_cpu.state_dict() if pol_cpu is not None else {k: v.detach().cpu().clone() for k, v in policy.state_dict().items()})
        snaps_fp16 = [
            {k: (v.half() if v.is_floating_point() else v.clone()) for k, v in sd.items()}
            for sd in snapshots
        ]
        payload = {
            "config": policy.config,
            "policy": p_sd,
            "opt": opt.state_dict(),
            "snapshots": snaps_fp16,
            "snap_wr": list(snap_wr),
            "step": int(step),
            "updates": int(updates),
            "episodes": int(episodes),
            "train_secs": float(train_secs),
            "best_sc": best_sc,
        }
        tmp_ts = ts_out.with_suffix(".pt.tmp")
        torch.save(payload, tmp_ts)
        tmp_ts.replace(ts_out)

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
            step_prog = ((step - step_start) / max(1.0, budget_steps - step_start)) if math.isfinite(budget_steps) else 0.0
            sec_prog = ((train_secs - secs_start) / max(1.0, budget_secs)) if math.isfinite(budget_secs) else 0.0
            frac = min(1.0, max(step_prog, sec_prog))
            lr = cfg.lr if cfg.lr_end < 0.0 else (cfg.lr + (cfg.lr_end - cfg.lr) * frac)
            for pg in opt.param_groups:
                pg["lr"] = lr
            ent_coef = cfg.ent if cfg.ent_end < 0.0 else (cfg.ent + (cfg.ent_end - cfg.ent) * frac)

            if not cfg.frozen_opp:
                active_hist_idx = _pick_pfsp_snapshot()
                if use_fast:
                    if hst_runner is not None:
                        hst_runner.sync_from_state_dict(snapshots[active_hist_idx])
                else:
                    hist_policy.load_state_dict(snapshots[active_hist_idx])

            if use_fast:
                lrn_runner.sync_from_policy(policy)
            policy.eval()
            k_ent_rollout = 1
            with torch.no_grad():
                for t in range(T):
                    k_ent_step = _active_k_ent(obs_np)
                    if k_ent_step > k_ent_rollout:
                        k_ent_rollout = k_ent_step

                    if use_fast:
                        if t % L == 0:
                            np.copyto(b_h0_np[t // L], h_latest_np)
                        s_lrn = int(fast_seed_rng.integers(1, (1 << 63) - 1, dtype=np.int64))
                        s_hst = int(fast_seed_rng.integers(1, (1 << 63) - 1, dtype=np.int64))
                        fast_act_pair(
                            lrn_runner, learn_rows_np, N_lrn, h_latest_np, h_latest_next_np,
                            b_act_np[t], b_logp_np[t], b_val_np[t],
                            b_self_np[t], b_hero_np[t], b_ent_np[t], b_hid_np[t], b_mask_np[t],
                            hst_runner, hist_rows_np if N_hst > 0 else None, N_hst, h_opp_np, h_opp_next_np,
                            obs_np, mask_np, k_ent_step, False, s_lrn, s_hst, act_np,
                        )
                        for env_i, (r0, r1, _, _) in zip(envs, row_slices):
                            env_i.send(act_np[r0:r1])
                        h_latest_np, h_latest_next_np = h_latest_next_np, h_latest_np
                        if N_hst > 0:
                            h_opp_np, h_opp_next_np = h_opp_next_np, h_opp_np
                    elif use_cuda_rollout:
                        obs_gpu.copy_(obs_pin, non_blocking=True)
                        mask_gpu.copy_(mask_pin, non_blocking=True)
                        if t % L == 0:
                            b_h0[t // L].copy_(h_latest[0])
                        k_ent_c = 8 if k_ent_step <= 8 else (12 if k_ent_step <= 12 else 24)
                        if use_compile_rollout:
                            torch.compiler.cudagraph_mark_step_begin()
                        obs_l, mask_l, al, lpl, vl, hl_next, ho_next, act_out = _get_cuda_step(k_ent_c)(
                            obs_gpu, mask_gpu, h_latest, h_opp if N_hst > 0 else h_latest
                        )
                        act_pin.copy_(act_out, non_blocking=False)

                        # Dispatch Zig worker threads immediately, then record rollout buffers in parallel
                        for env_i, (r0, r1, _, _) in zip(envs, row_slices):
                            env_i.send(act_np[r0:r1])

                        b_obs[t].copy_(obs_l)
                        b_mask[t].copy_(mask_l)
                        b_act[t].copy_(al)
                        b_logp[t].copy_(lpl)
                        b_val[t].copy_(vl)
                        h_latest.copy_(hl_next)
                        if N_hst > 0:
                            h_opp.copy_(ho_next)
                    else:
                        obs_lrn_t = torch.from_numpy(obs_np[learn_rows_np]).to(device)
                        mask_lrn_t = torch.from_numpy(mask_np[learn_rows_np]).to(device)
                        if t % L == 0:
                            b_h0[t // L].copy_(h_latest[0])

                        with amp_ctx():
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
                                h_name = (
                                    _ID_TO_HERO.get(int(round(float(st[17]))), seat0_hero[env_g])
                                    if pool_mask != 0
                                    else seat0_hero[env_g]
                                )
                                if seat0_is_main[env_g] and h_name in win_main:
                                    win_main[h_name].append(st)
                                    cast_win[h_name].append(live_casts[row_g].copy())
                                if env_is_hist[env_g]:
                                    snap_wr[active_hist_idx] = 0.9 * snap_wr[active_hist_idx] + 0.1 * float(st[2])
                                live_casts[row_g] = 0
                            episodes += len(even_er)

                    if use_fast:
                        b_rew_np[t] = rew_np[learn_rows_np]
                        done_lrn = done_np[learn_rows_np]
                        b_done_np[t] = done_lrn
                        if done_lrn.any():
                            h_latest_np[done_lrn] = 0.0
                        if N_hst > 0:
                            done_hst = done_np[hist_rows_np]
                            if done_hst.any():
                                h_opp_np[done_hst] = 0.0
                    elif use_cuda_rollout:
                        b_rew_np[t] = rew_np[learn_rows_np]
                        b_done_np[t] = done_np[learn_rows_np]
                        done_gpu.copy_(done_pin, non_blocking=True)
                        h_latest.mul_((~done_gpu[learn_rows_t]).to(h_latest.dtype).view(1, N_lrn, 1))
                        if N_hst > 0:
                            h_opp.mul_((~done_gpu[hist_rows_t]).to(h_opp.dtype).view(1, N_hst, 1))
                    else:
                        rew_lrn_t = torch.from_numpy(rew_np[learn_rows_np]).to(device)
                        done_lrn_t = torch.from_numpy(done_np[learn_rows_np]).to(device)
                        b_rew[t].copy_(rew_lrn_t)
                        b_done[t].copy_(done_lrn_t)
                        h_latest.mul_((~done_lrn_t).to(h_latest.dtype).view(1, N_lrn, 1))
                        if N_hst > 0:
                            done_hst_t = torch.from_numpy(done_np[hist_rows_np]).to(device)
                            h_opp.mul_((~done_hst_t).to(h_opp.dtype).view(1, N_hst, 1))

                if use_fast:
                    lrn_runner.value(obs_np, learn_rows_np, N_lrn, _active_k_ent(obs_np), h_latest_np, nxt_v_np)
                else:
                    if use_cuda_rollout:
                        b_rew.copy_(b_rew_cpu, non_blocking=True)
                        b_done.copy_(b_done_cpu, non_blocking=True)
                        obs_gpu.copy_(obs_pin, non_blocking=True)
                        mask_gpu.copy_(mask_pin, non_blocking=True)
                        obs_lrn_t = obs_gpu[learn_rows_t]
                        mask_lrn_t = mask_gpu[learn_rows_t]
                    else:
                        obs_lrn_t = torch.from_numpy(obs_np[learn_rows_np]).to(device)
                        mask_lrn_t = torch.from_numpy(mask_np[learn_rows_np]).to(device)
                    with amp_ctx():
                        _, _, nxt_v, _ = policy.act(
                            obs_lrn_t, mask_lrn_t, h_latest, k_ent=_active_k_ent(obs_np), hero_idx=SOLO_HERO_IDX
                        )
                    _sync_device(device)
            t_roll = time.perf_counter() - t_start

            step += T * N_lrn
            n_chunks = C * N_lrn

            if use_fast:
                t_upd0 = time.perf_counter()
                k_ent_upd = 8 if k_ent_rollout <= 8 else (10 if k_ent_rollout <= 10 else (12 if k_ent_rollout <= 12 else (16 if k_ent_rollout <= 16 else 24)))
                g_self = torch.from_numpy(b_self_np).to(device)
                g_hero = torch.from_numpy(b_hero_np).to(device)
                ent_view = fast_slice_ent_np(b_ent_np, k_ent_upd, ent_compact_flat)
                g_ent = torch.from_numpy(ent_view).to(device)
                g_hid = torch.from_numpy(b_hid_np).to(device)
                g_mask = torch.from_numpy(b_mask_np).to(device)
                g_act = torch.from_numpy(b_act_np).to(device)
                g_logp = torch.from_numpy(b_logp_np).to(device)
                g_val = torch.from_numpy(b_val_np).to(device)
                g_rew = torch.from_numpy(b_rew_np).to(device)
                g_done = torch.from_numpy(b_done_np).to(device)
                g_nxt_v = torch.from_numpy(nxt_v_np).to(device)
                g_h0 = torch.from_numpy(b_h0_np).to(device)

                adv, ret = fused_gae_mps(g_rew, g_val, g_done, g_nxt_v, cfg.gamma, cfg.lam)

                c_self = g_self.view(C, L, N_lrn, lrn_runner.self_in).permute(0, 2, 1, 3).reshape(n_chunks, L, lrn_runner.self_in)
                c_hero = g_hero.view(C, L, N_lrn, 2, 24).permute(0, 2, 1, 3, 4).reshape(n_chunks, L, 2, 24)
                c_ent = g_ent.view(C, L, N_lrn, k_ent_upd, 48).permute(0, 2, 1, 3, 4).reshape(n_chunks, L, k_ent_upd, 48)
                c_hid = g_hid.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_mask = g_mask.view(C, L, N_lrn, mask_n).permute(0, 2, 1, 3).reshape(n_chunks, L, mask_n)
                c_act = g_act.view(C, L, N_lrn, 4).permute(0, 2, 1, 3).reshape(n_chunks, L, 4)
                c_logp = g_logp.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_adv = adv.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_ret = ret.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_done = g_done.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_h0 = g_h0.reshape(n_chunks, policy.state_dim)

                policy.train()
                stat_acc = torch.zeros(4, dtype=torch.float32, device=device)
                n_mb = 0
                for _ in range(cfg.epochs):
                    perm = torch.randperm(n_chunks, device=device)
                    for i in range(0, n_chunks, cfg.minibatch_chunks):
                        ci = perm[i : i + cfg.minibatch_chunks]
                        mb_self = c_self[ci].transpose(0, 1)
                        mb_hero = c_hero[ci].transpose(0, 1)
                        mb_ent = c_ent[ci].transpose(0, 1)
                        mb_hid = c_hid[ci].transpose(0, 1)
                        mb_mask = c_mask[ci].transpose(0, 1)
                        mb_act = c_act[ci].transpose(0, 1)
                        mb_done = c_done[ci].transpose(0, 1)
                        mb_h0 = c_h0[ci].unsqueeze(0)
                        mb_old_lp = c_logp[ci].transpose(0, 1)
                        mb_ret = c_ret[ci].transpose(0, 1)
                        mb_adv = c_adv[ci].transpose(0, 1)

                        lp, ent, val, tent = policy.evaluate_seq_compact(
                            mb_self, mb_hero, mb_ent, mb_hid, mb_mask, mb_act, mb_h0, mb_done, use_fast_mps=True
                        )

                        with torch.no_grad():
                            ad = torch.zeros_like(mb_adv)
                            for hid_val in active_hero_ids:
                                mh = (mb_hid == hid_val).to(mb_adv.dtype)
                                nh = mh.sum().clamp_min(1.0)
                                mu_h = (mb_adv * mh).sum() / nh
                                var_h = ((mb_adv - mu_h).square() * mh).sum() / nh
                                ad = ad + mh * (mb_adv - mu_h) * torch.rsqrt(var_h + 1e-8)

                        ratio = (lp - mb_old_lp).exp()
                        pg1 = -ad * ratio
                        pg2 = -ad * ratio.clamp(1.0 - cfg.clip, 1.0 + cfg.clip)
                        pg_loss = torch.max(pg1, pg2).mean()
                        v_loss = 0.5 * (val - mb_ret).square().mean()
                        ent_m = ent.mean()
                        loss = pg_loss + cfg.vf * v_loss - ent_coef * ent_m

                        opt.zero_grad(set_to_none=True)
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
            else:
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
                c_obs = b_obs.view(C, L, N_lrn, obs_n).permute(0, 2, 1, 3).reshape(n_chunks, L, obs_n)
                c_mask = b_mask.view(C, L, N_lrn, mask_n).permute(0, 2, 1, 3).reshape(n_chunks, L, mask_n)
                c_act = b_act.view(C, L, N_lrn, 4).permute(0, 2, 1, 3).reshape(n_chunks, L, 4)
                c_logp = b_logp.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_adv = adv.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_ret = ret.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_done = b_done.view(C, L, N_lrn).permute(0, 2, 1).reshape(n_chunks, L)
                c_h0 = b_h0.reshape(n_chunks, policy.state_dim)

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

                        with amp_ctx():
                            lp, ent, val, tent = policy.evaluate_seq(
                                mb_obs, mb_mask, mb_act, mb_h0, mb_done, k_ent=k_ent_rollout, hero_idx=SOLO_HERO_IDX
                            )

                        # Branchless per-hero advantage normalization across all active hero IDs (zero host sync)
                        with torch.no_grad():
                            mb_hid = policy._hero_id(mb_obs.reshape(L * mb_obs.shape[1], -1)).view(L, mb_obs.shape[1])
                            ad = torch.zeros_like(mb_adv)
                            for hid_val in active_hero_ids:
                                mh = (mb_hid == hid_val).to(mb_adv.dtype)
                                nh = mh.sum().clamp_min(1.0)
                                mu_h = (mb_adv * mh).sum() / nh
                                var_h = ((mb_adv - mu_h).square() * mh).sum() / nh
                                ad = ad + mh * (mb_adv - mu_h) * torch.rsqrt(var_h + 1e-8)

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
            if (not cfg.frozen_opp) and (updates % cfg.snapshot_every == 0):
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

            hero_stats = {h: _win_summary(win_main[h]) for h in active_heroes}
            if pool_mask != 0:
                all_main = [st for h in active_heroes for st in win_main[h]]
                tot_wr, tot_kw, tot_sec, tot_forf = _win_summary(all_main)
            else:
                sh_wr, sh_kw, sh_sec, sh_forf = hero_stats["riven"]
                gr_wr, gr_kw, gr_sec, gr_forf = hero_stats["darius"]
                gl_wr, gl_kw, gl_sec, gl_forf = hero_stats["fiora"]
                forf_vals = [x for x in (sh_forf, gr_forf, gl_forf) if math.isfinite(x)]
                tot_forf = float(np.mean(forf_vals)) if forf_vals else float("nan")

            def _fmt_ev(tag: str, ev: dict):
                if pool_mask != 0:
                    m_parts = " ".join(f"{_HERO_SHORT[h]}={ev[h]['wr']:.2f}" for h in active_heroes if h in ev)
                    c_parts = " | ".join(
                        f"{_HERO_SHORT[h]}({'/'.join(f'{x:.1f}' for x in ev[h]['casts'])})" for h in active_heroes if h in ev
                    )
                else:
                    m_parts = " ".join(f"{m[0]}={ev[m[0]]['wr']:.3f}" for m in active_matchups)
                    c_parts = " | ".join(
                        f"{h[:2]}({'/'.join(f'{x:.1f}' for x in ev[h]['casts'])})" for h in active_heroes if h in ev
                    )
                ksec = "-" if ev["kill_sec"] is None else f"{ev['kill_sec']:.2f}s"
                print(
                    f"[{tag}] step={ev['step']} wr={ev['win_rate']:.3f} ({m_parts}) "
                    f"kw={ev['kill_win']*100:.0f}% ksec={ksec} sec={ev['avg_sec']:.1f}s cs={ev['cs']:.1f} forf={ev['forfeit']:.3f} | {c_parts}",
                    flush=True,
                )

            bench_str = ""
            if step >= next_save:
                save_v2(copy.deepcopy(policy).cpu().eval(), out / f"step_{step}.pt", step=step)
                _save_train_state(out / "train_state.pt")
                next_save += cfg.save_every

            if step >= next_eval:
                ev_all = []
                for lbl, b_pol in benches:
                    ev = eval_solo_vs_bench(
                        policy, b_pol, cfg.eval_games, main_solo_kw, seed=1_000_003,
                        matchups=active_matchups, pool_mask=pool_mask, heroes=active_heroes,
                    )
                    ev["bench"] = lbl
                    ev["step"] = step
                    ev["seconds"] = round(train_secs, 1)
                    ev_all.append(ev)
                    _fmt_ev(f"BENCH {lbl}", ev)
                evals.extend(ev_all)
                mark_best(ev_all)
                bench_str = f"{ev_all[-1]['win_rate']:.3f}"
                next_eval += cfg.eval_every

            sps = (step - step_start) / max(train_secs - secs_start, 1e-6)
            if pool_mask != 0:
                curve.writerow(
                    [step, f"{train_secs:.1f}", f"{sps:.0f}", episodes, f"{tot_wr:.4f}", f"{tot_kw:.4f}", f"{tot_sec:.1f}"]
                    + [f"{hero_stats[h][0]:.4f}" for h in active_heroes]
                    + [f"{hero_stats[h][1]:.4f}" for h in active_heroes]
                    + [f"{hero_stats[h][2]:.1f}" for h in active_heroes]
                    + [f"{tot_forf:.4f}", f"{pg_l:.4f}", f"{v_l:.4f}", f"{ent_m:.3f}", f"{tent_m:.3f}", f"{lr:.2e}", bench_str]
                )
            else:
                curve.writerow([
                    step, f"{train_secs:.1f}", f"{sps:.0f}", episodes,
                    f"{sh_wr:.4f}", f"{sh_kw:.4f}", f"{sh_sec:.1f}",
                    f"{gr_wr:.4f}", f"{gr_kw:.4f}", f"{gr_sec:.1f}",
                    f"{gl_wr:.4f}", f"{gl_kw:.4f}", f"{gl_sec:.1f}",
                    f"{tot_forf:.4f}", f"{pg_l:.4f}", f"{v_l:.4f}", f"{ent_m:.3f}", f"{tent_m:.3f}", f"{lr:.2e}", bench_str,
                ])
            curve_f.flush()

            if pool_mask != 0:
                h_str = " ".join(f"{_HERO_SHORT[h]}={hero_stats[h][0]:.2f}" for h in active_heroes)
                print(
                    f"{step:9d} {train_secs:5.1f}s {sps:6.0f}sps ep={episodes:5d} "
                    f"wr={tot_wr:.3f}({tot_sec:2.0f}s) [{h_str}] | "
                    f"vl={v_l:.3f} H={ent_m:.2f}(t={tent_m:.2f}) (r={t_roll:.2f}s u={t_upd:.2f}s) {bench_str}",
                    flush=True,
                )
            else:
                gl_str = f" gl({gl_wr:.2f} {gl_sec:3.0f}s)" if math.isfinite(gl_wr) else ""
                print(
                    f"{step:9d} {train_secs:5.1f}s {sps:6.0f}sps ep={episodes:4d} "
                    f"sh({sh_wr:.2f} {sh_sec:3.0f}s) gr({gr_wr:.2f} {gr_sec:3.0f}s){gl_str} | "
                    f"vl={v_l:.3f} H={ent_m:.2f}(t={tent_m:.2f}) (r={t_roll:.2f}s u={t_upd:.2f}s) {bench_str}",
                    flush=True,
                )

            if not np.isfinite(v_l) or v_l > 5000.0:
                print(f"stopping: v_loss={v_l:.4f}", flush=True)
                break
            if step >= budget_steps or (train_secs - secs_start) >= budget_secs:
                break
    finally:
        for e in envs:
            e.close()
        if lrn_runner is not None:
            lrn_runner.close()
        if hst_runner is not None:
            hst_runner.close()
        curve_f.close()

    cpu_pol = copy.deepcopy(policy).cpu().eval()
    save_v2(cpu_pol, out / "model.pt", step=step)
    _save_train_state(out / "train_state.pt", pol_cpu=cpu_pol)

    final_ev = []
    if cfg.eval_games > 0:
        eval_pol = policy.eval() if device.type in ("cuda", "mps") else cpu_pol
        for lbl, b_pol in benches:
            ev = eval_solo_vs_bench(
                eval_pol, b_pol, cfg.eval_games, main_solo_kw, seed=1_000_003,
                matchups=active_matchups, pool_mask=pool_mask, heroes=active_heroes,
            )
            ev["bench"] = lbl
            ev["step"] = step
            ev["seconds"] = round(train_secs, 1)
            final_ev.append(ev)
            _fmt_ev(f"FINAL {lbl}", ev)
        g_lbl, g_pol = benches[-1]
        g_games = min(72, cfg.eval_games) if pool_mask != 0 else min(36, cfg.eval_games)
        ev_g = eval_solo_vs_bench(
            eval_pol, g_pol, g_games, main_solo_kw, seed=1_000_003, greedy=True,
            matchups=active_matchups, pool_mask=pool_mask, heroes=active_heroes,
        )
        ev_g["step"] = step
        _fmt_ev(f"FINAL-GREEDY {g_lbl}", ev_g)
        mark_best(final_ev)
    (out / "eval.json").write_text(json.dumps(evals + final_ev, indent=1))

    best_path = out / "best.pt"
    rec_pol = load_v2(best_path, "cpu") if best_path.exists() else cpu_pol
    rep_dir = Path(cfg.replay_dir) / run_id
    rep_matchups = _cross9_replay_pairs() if pool_mask != 0 else active_matchups
    replays_recorded = record_training_replays(
        rec_pol, benches, rep_matchups, main_solo_kw, cfg.max_minutes, rep_dir, cfg.record_replays, cfg.seed
    )

    primary_fin = final_ev[-1] if final_ev else None
    summary = {
        "id": run_id,
        "git": _git_rev(),
        "load": _loadavg(),
        "arch": policy.arch,
        "params": int(sum(p.numel() for p in policy.parameters())),
        "fast_ops": bool(use_fast),
        "frozen_opp": cfg.frozen_opp,
        "sim": f"moonenv-solo+{device.type}",
        "gpu": gpu_name,
        "preset": f"solo-k{cfg.solo_kills}-t{cfg.solo_towers}-c{cfg.solo_cs}",
        "seed": cfg.seed,
        "tag": cfg.tag,
        "steps": step,
        "train_seconds": round(train_secs, 1),
        "sps": round((step - step_start) / max(train_secs - secs_start, 1e-6)),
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

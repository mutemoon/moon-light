"""P4 long-horizon statistical parity: CPU MoonEnv self-play vs GPU GpuMoonEnv(preset="selfplay").

Runs without PyTorch by default using a deterministic numpy mid-lane laning policy,
or loads a `model.pt` checkpoint when `--checkpoint` is provided.

Usage:
    PYTHONPATH=python python python/moongpu/parity_p4.py --games 32 --hero ash
    PYTHONPATH=python python/moongpu/parity_p4.py --games 200 --hero mixed
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

import numpy as np

_PY_DIR = str(Path(__file__).resolve().parents[1])
if _PY_DIR not in sys.path:
    sys.path.insert(0, _PY_DIR)

from moonrl import MoonEnv, preset_seats
from moongpu import GpuMoonEnv, STAT_N, STAT_NAMES


def heuristic_actions(obs: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Fast vectorized numpy laning policy for P4 statistical parity (no torch dependency)."""
    n = obs.shape[0]
    acts = np.zeros((n, 4), dtype=np.int32)
    alive = obs[:, 0] > 0.5
    hp = obs[:, 1]
    in_fountain = obs[:, 60] > 0.5

    # Entity block: [n, 24, 48]
    ent = obs[:, 472:].reshape(n, 24, 48)
    ent_aim = mask[:, 13:37] > 0
    ent_dist = np.where(ent_aim, ent[:, :, 3], 99.0)
    ent_hp = ent[:, :, 15]
    ent_hero = ent[:, :, 7] > 0.5
    # Priority score: lower is better (prefer close enemies / heroes / low-HP minions)
    score = ent_dist - np.where(ent_hero, 0.15, 0.0) - np.where(ent_hp < 0.30, 0.10, 0.0)
    score = np.where(ent_aim, score, 99.0)
    best_k = np.argmin(score, axis=1)
    best_d = ent_dist[np.arange(n), best_k]
    has_tgt = ent_aim[np.arange(n), best_k]

    # Ash R drawing phase -> finish planting rapidly
    ash_draw = obs[:, 44] > 0.5
    ash_vault = obs[:, 46] > 0.5

    for i in range(n):
        if not alive[i]:
            continue
        if in_fountain[i] and hp[i] < 0.85:
            continue  # stay in fountain to heal
        if ash_draw[i] and mask[i, 7]:
            acts[i] = [7, 2, 1, 0]
            continue
        if ash_vault[i]:
            acts[i] = [1, 2, 1, 0]
            continue
        if hp[i] < 0.22 and not in_fountain[i]:
            acts[i] = [1, 10, 2, 0]  # retreat SW toward spawn
            continue

        k = int(best_k[i])
        tgt_slot = k + 1 if has_tgt[i] else 0
        # Heal with potion if hurt
        if hp[i] < 0.65 and mask[i, 11]:
            acts[i] = [11, 0, 0, 0]
            continue
        # Cast combat spells when an enemy is close
        if has_tgt[i] and best_d[i] <= 0.30:
            if mask[i, 7]:
                acts[i] = [7, 2, 1, tgt_slot]
                continue
            if mask[i, 4]:
                acts[i] = [4, 2, 0, tgt_slot]
                continue
            if mask[i, 5]:
                acts[i] = [5, 2, 0, tgt_slot]
                continue
            if mask[i, 6]:
                # Only cast E if Ash isn't blindly throwing it or Warden dash onto target
                acts[i] = [6, 2, 1, tgt_slot]
                continue
        if has_tgt[i] and best_d[i] <= 0.45 and mask[i, 3]:
            acts[i] = [3, 0, 0, tgt_slot]
            continue
        # March along mid lane
        acts[i] = [2, 2, 1, 0]
    return acts


def make_policy_fn(checkpoint: str | None):
    if not checkpoint:
        return heuristic_actions
    import torch
    from moonrl.policy import load

    device = "cuda" if torch.cuda.is_available() else "cpu"
    pol = load(checkpoint).to(device)
    pol.eval()

    def fn(obs: np.ndarray, mask: np.ndarray) -> np.ndarray:
        with torch.no_grad():
            o = torch.from_numpy(obs).to(device)
            m = torch.from_numpy(mask).to(device)
            a, _, _ = pol.act(o, m, greedy=False)
            return a.cpu().numpy().astype(np.int32)

    return fn


def collect_cpu(games: int, hero: str, seed: int, frameskip: int, max_minutes: float, policy_fn) -> dict:
    t0 = time.perf_counter()
    if hero == "mixed":
        n_aw = max(1, round(games * 0.4))
        n_wa = max(1, round(games * 0.4))
        n_aa = max(1, round(games * 0.1))
        n_ww = max(1, games - n_aw - n_wa - n_aa)
        specs = [("ash", "warden", n_aw), ("warden", "ash", n_wa), ("ash", "ash", n_aa), ("warden", "warden", n_ww)]
    elif hero == "ash":
        specs = [("ash", "warden", games)]
    elif hero == "warden":
        specs = [("warden", "warden", games)]
    else:
        raise ValueError(f"unsupported hero: {hero}")

    all_rows = []
    for idx, (h0, h1, cnt) in enumerate(specs):
        if cnt <= 0:
            continue
        seats = preset_seats("1v1", agent_hero=h0, foe_hero=h1)
        seats[5]["control"] = "agent"
        env = MoonEnv(
            num_envs=cnt, seats=seats, leash=1500.0, waves=0b010,
            frameskip=frameskip, max_minutes=max_minutes, swap_sides=True, fog=True,
            seed=seed + idx * 10000,
        )
        try:
            env.reset(seed=seed + idx * 10000)
            n = env.num_agents
            first = np.full((n, len(env.stat_names)), np.nan, np.float32)
            left = n
            while left:
                a = policy_fn(env.observations, env.action_masks)
                _, _, _, _, info = env.step(a)
                if info:
                    rows = info["episode_rows"]
                    new = rows[np.isnan(first[rows, 0])]
                    first[new] = env.stats[new]
                    left -= len(new)
            all_rows.append(first)
        finally:
            env.close()
    mat = np.concatenate(all_rows, axis=0)
    return _summarize(mat, time.perf_counter() - t0, (0, 0, 0))


def collect_gpu(games: int, hero: str, seed: int, frameskip: int, max_minutes: float, policy_fn) -> dict:
    t0 = time.perf_counter()
    kw = dict(num_envs=games, preset="selfplay", frameskip=frameskip, max_minutes=max_minutes, swap_sides=True, fog=True, seed=seed)
    if hero == "mixed":
        kw.update(agent_hero="ash", foe_hero="warden", matchup="mixed")
    elif hero == "ash":
        kw.update(agent_hero="ash", foe_hero="warden", matchup="fixed")
    else:
        kw.update(agent_hero="warden", foe_hero="warden", matchup="fixed")

    env = GpuMoonEnv(**kw)
    try:
        env.reset(seed=seed)
        n = env.num_agents
        first = np.full((n, STAT_N), np.nan, np.float32)
        left = n
        while left:
            a = policy_fn(env.observations, env.action_masks)
            _, _, _, _, info = env.step(a)
            if info:
                rows = info["episode_rows"]
                new = rows[np.isnan(first[rows, 0])]
                first[new] = env.stats[new]
                left -= len(new)
        ov = env.overflows()
    finally:
        env.close()
    return _summarize(first, time.perf_counter() - t0, ov)


def _summarize(mat: np.ndarray, elapsed: float, overflows: tuple[int, int, int]) -> dict:
    seat0 = mat[0::2]
    idx = {k: i for i, k in enumerate(STAT_NAMES)}
    return {
        "episodes": int(mat.shape[0] // 2),
        "seconds": elapsed,
        "seat0_win": float(np.mean(seat0[:, idx["win"]])),
        "min_med": float(np.median(seat0[:, idx["minutes"]])),
        "min_mean": float(np.mean(seat0[:, idx["minutes"]])),
        "cs": float(np.mean(mat[:, idx["cs"]])),
        "gold": float(np.mean(mat[:, idx["gold"]])),
        "kills": float(np.mean(mat[:, idx["kills"]])),
        "forfeit": float(np.mean(mat[:, idx["forfeit"]])),
        "dealt": float(np.mean(mat[:, idx["dealt"]])),
        "taken": float(np.mean(mat[:, idx["taken"]])),
        "overflows": overflows,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--games", type=int, default=32)
    ap.add_argument("--hero", default="ash", choices=("warden", "ash", "mixed"))
    ap.add_argument("--seed", type=int, default=1000003)
    ap.add_argument("--frameskip", type=int, default=4)
    ap.add_argument("--max-minutes", type=float, default=12.0)
    ap.add_argument("--checkpoint", default="")
    args = ap.parse_args()

    pol = make_policy_fn(args.checkpoint or None)
    cpu = collect_cpu(args.games, args.hero, args.seed, args.frameskip, args.max_minutes, pol)
    gpu = collect_gpu(args.games, args.hero, args.seed, args.frameskip, args.max_minutes, pol)

    print(f"=== P4 Statistical Parity ({args.hero}, {args.games} selfplay games, max_min={args.max_minutes}) ===")
    print(f"{'metric':14s} {'CPU':>12s} {'GPU':>12s} {'diff':>12s}")
    for key in ("seat0_win", "min_med", "min_mean", "cs", "gold", "kills", "forfeit", "dealt", "taken"):
        c, g = cpu[key], gpu[key]
        print(f"{key:14s} {c:12.3f} {g:12.3f} {g - c:+12.3f}")
    print(f"elapsed: CPU={cpu['seconds']:.2f}s | GPU={gpu['seconds']:.2f}s | GPU overflows={gpu['overflows']}")
    assert gpu["overflows"] == (0, 0, 0), f"GPU slot overflow: {gpu['overflows']}"


if __name__ == "__main__":
    main()

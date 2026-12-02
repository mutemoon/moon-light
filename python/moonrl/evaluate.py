"""Fixed evaluation protocol: the same `games` matches (one per env row, seeds fixed by `seed`) against bot 磐.

Win rate counts a 30-minute draw as 0.5, as `zig build rl-bench -- baseline` does (bot 隙: 5v5 0.27, 1v1 mid-only 0.025).
Rows that finish early keep playing until every row has finished once; only the first episode of each row counts.
`record_dir`: also save each counted match as a replay there (`zig build run -- --replay DIR` to watch).
"""

from __future__ import annotations

import time

import numpy as np
import torch

from . import MoonEnv

EVAL_SEED = 1_000_003  # never used for training


def evaluate(policy, preset: str = "1v1", games: int = 200, seed: int = EVAL_SEED, greedy: bool = False, torch_seed: int = 0,
             record_dir=None, **env_kw) -> dict:
    torch.manual_seed(torch_seed)
    t0 = time.perf_counter()
    if record_dir is not None:
        env_kw.update(record=1, record_dir=str(record_dir))
    with MoonEnv(num_envs=games, preset=preset, seed=seed, **env_kw) as env:
        env.reset(seed=seed)
        n = env.num_agents
        first = np.full((n, len(env.stat_names)), np.nan, np.float32)
        left = n
        steps = 0
        dev = next(policy.parameters()).device
        while left:
            with torch.no_grad():
                a, _, _ = policy.act(
                    torch.from_numpy(env.observations).to(dev),
                    torch.from_numpy(env.action_masks).to(dev),
                    greedy=greedy,
                )
            _, _, _, _, info = env.step(a.cpu().numpy())
            steps += n
            if info:
                rows = info["episode_rows"]
                new = rows[np.isnan(first[rows, 0])]
                first[new] = env.stats[new]
                left -= len(new)
        names = env.stat_names
    s = {k: float(v) for k, v in zip(names, first.mean(0))}
    win = first[:, names.index("win")]
    return {
        "preset": preset,
        "games": games,
        "seed": seed,
        "greedy": greedy,
        "win_rate": float(win.mean()),
        "wins": int((win == 1).sum()),
        "draws": int((win == 0.5).sum()),
        "stats": s,
        "eval_steps": steps,
        "eval_seconds": time.perf_counter() - t0,
    }


def main():
    import argparse
    import json

    from .policy import load

    ap = argparse.ArgumentParser(description="evaluate a checkpoint on the fixed protocol")
    ap.add_argument("checkpoint")
    ap.add_argument("--preset", default="1v1")
    ap.add_argument("--games", type=int, default=200)
    ap.add_argument("--greedy", action="store_true")
    ap.add_argument("--frameskip", type=int, default=4)
    ap.add_argument("--max-minutes", type=float, default=30)
    ap.add_argument("--record", metavar="DIR", help="save every match as a replay in DIR")
    a = ap.parse_args()
    torch.set_num_threads(1)
    print(json.dumps(evaluate(load(a.checkpoint), a.preset, a.games, greedy=a.greedy, record_dir=a.record,
                              frameskip=a.frameskip, max_minutes=a.max_minutes)))


if __name__ == "__main__":
    main()

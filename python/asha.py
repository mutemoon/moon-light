"""Successive halving over PPO configs (synchronous ASHA): every trial x seed trains to a rung, the worse half of
trials (by the seed-mean of --metric) is cut, survivors resume to the next rung. Budgets are agent steps.

    python/.venv/bin/python python/asha.py --grid '{"lr":[1e-4,3e-4,1e-3],"ent":[0.003,0.01]}' \\
        --seeds 2 --rungs 2e6,4e6,8e6 -- --preset 1v1

Trials that hit a hard stop (nan, value blow-up, entropy collapse) score -inf. Survivors of the last rung get the
fixed 200-game evaluation and a row in experiments.jsonl; every rung result goes to runs/asha-<time>/rungs.jsonl.
Run the whole sweep under `lockf /tmp/moba-bench.lock` when seconds matter.
"""

import argparse
import itertools
import json
import math
import sys
import time
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import train_ppo  # noqa: E402

HERE = Path(__file__).resolve().parent
HARD = {"nan", "value_blowup", "entropy_collapse"}


def flag(k):
    return "--" + k.replace("_", "-")


def main():
    argv = sys.argv[1:]
    common = []
    if "--" in argv:
        i = argv.index("--")
        argv, common = argv[:i], argv[i + 1 :]
    ap = argparse.ArgumentParser()
    ap.add_argument("--grid", required=True, help='JSON {param: [values]}; params are train_ppo flags with _ for -')
    ap.add_argument("--seeds", type=int, default=2)
    ap.add_argument("--rungs", default="2e6,4e6,8e6")
    ap.add_argument("--keep", type=float, default=0.5)
    ap.add_argument("--metric", default="train_return", choices=["train_return", "train_win"])
    ap.add_argument("--eval-games", type=int, default=200)
    ap.add_argument("--name", default="asha")
    ap.add_argument("--log", default=str(HERE / "experiments.jsonl"))
    ap.add_argument("--out", default=str(HERE / "runs"))
    a = ap.parse_args(argv)

    grid = json.loads(a.grid)
    keys = list(grid)
    trials = [dict(zip(keys, vals)) for vals in itertools.product(*(grid[k] for k in keys))]
    rungs = [int(float(x)) for x in a.rungs.split(",")]
    root = Path(a.out) / f"{a.name}-{time.strftime('%Y%m%d-%H%M%S')}"
    root.mkdir(parents=True)
    (root / "sweep.json").write_text(json.dumps({"grid": grid, "seeds": a.seeds, "rungs": rungs, "keep": a.keep, "metric": a.metric, "common": common}, indent=1))
    rung_log = root / "rungs.jsonl"
    dirs = {}  # (trial, seed) -> run dir
    alive = list(range(len(trials)))
    for ri, budget in enumerate(rungs):
        last = ri == len(rungs) - 1
        scores = {}
        for ti in alive:
            vals = []
            for seed in range(1, a.seeds + 1):
                args = list(common) + ["--seed", str(seed), "--steps", str(rungs[-1]), "--minutes", "0", "--stop-at", str(budget),
                                       "--out", str(root), "--name", f"t{ti}", "--tag", a.name]
                for k, v in trials[ti].items():
                    args += [flag(k), str(v)]
                if (ti, seed) in dirs:
                    args += ["--resume", str(dirs[(ti, seed)])]
                args += ["--eval-games", str(a.eval_games if last else 0), "--log", str(a.log if last else rung_log)]
                row = train_ppo.main(args)
                dirs[(ti, seed)] = root / row["id"]
                bad = row["stop"] in HARD
                vals.append(-math.inf if bad else row[a.metric] if row[a.metric] is not None else -1e9)  # no episode yet: last, not dead
                with open(rung_log, "a") as f:
                    f.write(json.dumps({"rung": ri, "budget": budget, "trial": ti, "params": trials[ti], "seed": seed, "score": vals[-1],
                                        "stop": row["stop"], "seconds": row["train_seconds"], "eval_win": row["eval_win"]}) + "\n")
                if bad:
                    break  # one hard failure kills the trial
            scores[ti] = float(np.mean(vals))
            print(f"[asha] rung {ri} ({budget:.0e}) trial {ti} {trials[ti]} score {scores[ti]:.3f}", flush=True)
        ranked = sorted(alive, key=lambda t: -scores[t])
        if not last:
            alive = [t for t in ranked[: max(1, math.ceil(len(ranked) * a.keep))] if scores[t] > -math.inf] or ranked[:1]
        print(f"[asha] after rung {ri}: " + ", ".join(f"t{t}={scores[t]:.3f}" for t in ranked), flush=True)
    best = ranked[0]
    print(json.dumps({"best": trials[best], "score": scores[best], "dir": str(root)}))


if __name__ == "__main__":
    main()

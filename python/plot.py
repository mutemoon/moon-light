"""Learning curves and the experiment table.

    python/.venv/bin/python python/plot.py                 # every run in runs/ -> runs/curves.png
    python/.venv/bin/python python/plot.py --tag first-1v1 --metric win
    python/.venv/bin/python python/plot.py --table         # experiments.jsonl as a table

Each run is drawn twice: against agent steps and against training seconds (evaluation excluded). Dots are
fixed-seed evaluations (eval_win); lines are the rolling training-episode stats.
"""

import argparse
import csv
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
BASELINE = {"1v1": 0.025, "5v5": 0.27}  # 1v1: mid waves only (0.07 with all lanes)


def read_curve(d: Path):
    with open(d / "curve.csv") as f:
        return list(csv.DictReader(f))


def runs(root: Path, tag: str | None, ids: list[str]):
    out = []
    for d in sorted(root.iterdir()):
        if not (d / "curve.csv").exists():
            continue
        meta = json.loads((d / "config.json").read_text())
        c = meta["config"]
        if tag and c.get("tag") != tag:
            continue
        if ids and not any(i in d.name for i in ids):
            continue
        out.append((d.name, c, read_curve(d)))
    return out


def table(path: Path):
    rows = [json.loads(line) for line in path.read_text().splitlines() if line.strip()]
    cols = ["id", "preset", "tag", "steps", "train_seconds", "sps", "stop", "train_win", "eval_win", "milestones"]
    print("\t".join(cols))
    for r in rows:
        print("\t".join(str(r.get(k, "")) for k in cols))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="*", help="substrings of run ids to include")
    ap.add_argument("--root", default=str(HERE / "runs"))
    ap.add_argument("--tag")
    ap.add_argument("--metric", default="win", help="curve.csv column for the lines")
    ap.add_argument("--out", default=None)
    ap.add_argument("--table", action="store_true")
    a = ap.parse_args()
    if a.table:
        return table(HERE / "experiments.jsonl")

    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    plt.rcParams["font.sans-serif"] = ["PingFang SC", "Hiragino Sans GB", "Arial Unicode MS", "Noto Sans CJK SC", "DejaVu Sans"]

    rs = runs(Path(a.root), a.tag, a.ids)
    if not rs:
        raise SystemExit("no runs")
    fig, axes = plt.subplots(1, 2, figsize=(12, 4.5), sharey=True)
    for name, c, rows in rs:
        label = name.split("-", 2)[-1]
        for ax, x in zip(axes, ("step", "seconds")):
            xs = [float(r[x]) for r in rows]
            ys = [float(r[a.metric]) if r[a.metric] not in ("", "nan") else float("nan") for r in rows]
            (ln,) = ax.plot(xs, ys, lw=1.4, label=label)
            ev = [(float(r[x]), float(r["eval_win"])) for r in rows if r.get("eval_win")]
            if ev and a.metric == "win":
                ax.plot(*zip(*ev), "o", color=ln.get_color(), ms=5)
    preset = rs[0][1].get("preset", "1v1")
    for ax, xl in zip(axes, ("agent steps", "training seconds (no eval)")):
        if a.metric == "win" and preset in BASELINE:
            ax.axhline(BASELINE[preset], color="gray", ls="--", lw=1, label=f"bot 隙 {BASELINE[preset]}")
        ax.set_xlabel(xl)
        ax.grid(alpha=0.3)
    axes[0].set_ylabel(f"{a.metric} (rolling training episodes; dots = fixed-seed eval)")
    axes[0].legend(fontsize=8)
    fig.suptitle(f"{preset} PPO vs bot 磐")
    fig.tight_layout()
    out = a.out or str(Path(a.root) / f"curves-{a.metric}.png")
    fig.savefig(out, dpi=110)
    print(out)


if __name__ == "__main__":
    main()

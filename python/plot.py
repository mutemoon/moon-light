"""Learning curves and the SOLO experiment table.

    python/.venv/bin/python python/plot.py                 # every run in runs/ -> runs/curves-bench_wr.png
    python/.venv/bin/python python/plot.py --tag solo --metric sh_wr
    python/.venv/bin/python python/plot.py --table         # experiments.jsonl as a table
"""

import argparse
import csv
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent


def read_curve(d: Path):
    with open(d / "curve.csv") as f:
        return list(csv.DictReader(f))


def runs(root: Path, tag: str | None, ids: list[str]):
    out = []
    for d in sorted(root.iterdir()):
        if not d.is_dir() or not (d / "curve.csv").exists():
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
    cols = ["id", "preset", "tag", "steps", "train_seconds", "sps", "episodes", "eval_win"]
    print("\t".join(cols))
    for r in rows:
        print("\t".join(str(r.get(k, "")) for k in cols))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="*", help="substrings of run ids to include")
    ap.add_argument("--root", default=str(HERE / "runs"))
    ap.add_argument("--tag")
    ap.add_argument("--metric", default="bench_wr", help="curve.csv column for the lines")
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
    for name, _, rows in rs:
        label = name.split("-", 2)[-1]
        for ax, x in zip(axes, ("step", "seconds")):
            pts = [
                (float(r[x]), float(r[a.metric]))
                for r in rows
                if r.get(a.metric) not in (None, "", "nan")
            ]
            if pts:
                ax.plot(*zip(*pts), "-o" if a.metric == "bench_wr" else "-", lw=1.4, ms=3.5, label=label)
    for ax, xl in zip(axes, ("agent steps", "training seconds (no eval)")):
        ax.set_xlabel(xl)
        ax.grid(alpha=0.3)
    axes[0].set_ylabel(a.metric)
    axes[0].legend(fontsize=8)
    fig.suptitle("SOLO PPO (锐雯 riven vs 德莱厄斯 darius)")
    fig.tight_layout()
    out = a.out or str(Path(a.root) / f"curves-{a.metric}.png")
    fig.savefig(out, dpi=110)
    print(out)


if __name__ == "__main__":
    main()

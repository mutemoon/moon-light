"""Record deterministic `.moonrep` SOLO replays for PolicyV2 checkpoints.

Uses standard Lv1 fountain-start rules (`start_level=1, spawn_mid=0, fog=True`) so recorded
`.moonrep` files play back identically in the game client (`zig build run -- --replay DIR`).
"""

from __future__ import annotations

import argparse
import shutil
import sys
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl import MoonEnv  # noqa: E402
from moonrl.audit import (  # noqa: E402
    EpisodeTracker,
    aggregate_episodes,
    format_audit_line,
    format_episode_timeline,
)
from moonrl.policy_v2 import BLINK, E, Q, R, W, load_v2  # noqa: E402


def _seats_pair(h0: str, h1: str) -> list[dict]:
    seats = [{"control": "none", "hero": "warden"} for _ in range(10)]
    seats[0] = {"control": "agent", "hero": h0}
    seats[5] = {"control": "agent", "hero": h1}
    return seats


def record_one(
    pol_blue,
    pol_red,
    matchup: str,
    h0: str,
    h1: str,
    seed: int,
    max_minutes: float,
    greedy: bool,
    tmp_dir: Path,
    device: torch.device,
    solo_kw: dict,
) -> tuple[Path, np.ndarray, list[int], dict]:
    if tmp_dir.exists():
        shutil.rmtree(tmp_dir)
    tmp_dir.mkdir(parents=True, exist_ok=True)

    env = MoonEnv(
        num_envs=1,
        seats=_seats_pair(h0, h1),
        threads=1,
        waves=0b010,
        fog=True,
        swap_sides=False,
        max_minutes=max_minutes,
        leash=1500.0,
        leash_self_only=True,
        record=1,
        record_dir=str(tmp_dir),
        seed=seed,
        **solo_kw,
    )
    track = (Q, W, E, R, BLINK)
    casts = [0] * len(track)
    tracker = EpisodeTracker(matchup, h0, h1, record_events=True)
    try:
        env.reset(seed=seed)
        hb = pol_blue.init_hidden(1, device)
        hr = pol_red.init_hidden(1, device)
        st = None
        while True:
            obs_np = env.observations
            obs_t = torch.from_numpy(obs_np).to(device)
            mask_t = torch.from_numpy(env.action_masks).to(device)
            with torch.no_grad():
                ab, _, _, hb = pol_blue.act(obs_t[0:1], mask_t[0:1], hb, greedy=greedy)
                ar, _, _, hr = pol_red.act(obs_t[1:2], mask_t[1:2], hr, greedy=greedy)
            act_b = int(ab[0, 0].item())
            tracker.step(obs_np[0], act_b)
            for i, tid in enumerate(track):
                if act_b == tid:
                    casts[i] += 1
            a_np = np.vstack([ab.cpu().numpy(), ar.cpu().numpy()]).astype(np.int32)
            _, _, term, trunc, info = env.step(a_np)
            if bool(term[0] or trunc[0]):
                st = env.stats[0].copy()
                break
    finally:
        env.close()

    files = sorted(tmp_dir.glob("*.moonrep"))
    if not files:
        raise RuntimeError(f"No .moonrep written under {tmp_dir}")
    return files[0], st, casts, tracker.finalize(st)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpt", required=True, help="Blue seat-0 PolicyV2 checkpoint")
    ap.add_argument("--opp", default="", help="Red seat-5 PolicyV2 checkpoint (default: same as --ckpt)")
    ap.add_argument("--out", default="replays/solo", help="Output directory for .moonrep files")
    ap.add_argument("--games-per-matchup", type=int, default=2)
    ap.add_argument("--max-minutes", type=float, default=5.0)
    ap.add_argument("--solo-kills", type=int, default=1)
    ap.add_argument("--solo-towers", type=int, default=1)
    ap.add_argument("--solo-cs", type=int, default=100)
    ap.add_argument("--start-level", type=int, default=1)
    ap.add_argument("--start-gold", type=float, default=0.0)
    ap.add_argument("--spawn-mid", type=float, default=0.0)
    ap.add_argument("--start-hp-min", type=float, default=1.0)
    ap.add_argument("--mirror-self", type=int, default=0, help="also record N sh_m + N gr_m self-play matches of --ckpt")
    ap.add_argument("--seed", type=int, default=20261202)
    ap.add_argument("--greedy", action="store_true")
    args = ap.parse_args()

    solo_kw = dict(
        solo_kills=args.solo_kills,
        solo_towers=args.solo_towers,
        solo_cs=args.solo_cs,
        start_level=args.start_level,
        start_gold=args.start_gold,
        spawn_mid=args.spawn_mid,
        start_hp_min=args.start_hp_min,
    )

    dev = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    pol_b = load_v2(args.ckpt, dev)
    pol_r = load_v2(args.opp or args.ckpt, dev)
    torch.manual_seed(0)

    out_dir = Path(args.out)
    if out_dir.exists():
        for p in out_dir.glob("*.moonrep"):
            p.unlink()
        if (out_dir / "_tmp").exists():
            shutil.rmtree(out_dir / "_tmp")
    out_dir.mkdir(parents=True, exist_ok=True)
    tmp_dir = out_dir / "_tmp"

    matchups = [
        ("sh_m", "shard", "shard"),
        ("gr_m", "grit", "grit"),
        ("sh_x", "shard", "grit"),
        ("gr_x", "grit", "shard"),
    ]

    def _run_and_log(tag_idx: int, key: str, h0: str, h1: str, red_pol, sd: int, label_extra: str = ""):
        raw_file, st, casts, ep = record_one(pol_b, red_pol, key, h0, h1, sd, args.max_minutes, args.greedy, tmp_dir, dev, solo_kw)
        # stats: 2=win, 3=kills, 4=deaths, 6=cs, 10=minutes, 13=forfeit
        win, kills, deaths, cs = float(st[2]), int(round(st[3])), int(round(st[4])), int(round(st[6]))
        secs = int(round(float(st[10]) * 60.0))
        forf = int(round(st[13]))
        outcome = "win" if win > 0.75 else ("loss" if win < 0.25 else "draw")
        dest = out_dir / f"{tag_idx:02d}_{key}_{outcome}_{secs}s_k{kills}d{deaths}.moonrep"
        shutil.move(str(raw_file), str(dest))
        cast_str = "/".join(str(x) for x in casts)
        rep = aggregate_episodes([ep], solo_kw=solo_kw, max_timelines=1)
        print(
            f"[{tag_idx:02d}] {dest.name:36s} | {h0} vs {h1}{label_extra} | {outcome:4s} "
            f"k/d={kills}/{deaths} cs={cs} sec={secs:3d}s forf={forf} | blue(q/w/e/r/bk)={cast_str}",
            flush=True,
        )
        print("  " + format_audit_line(rep, tag="AUDIT"), flush=True)
        print(format_episode_timeline(ep, tag_idx), flush=True)
        return ep

    idx = 0
    all_eps = []
    for key, h0, h1 in matchups:
        for g in range(args.games_per_matchup):
            idx += 1
            all_eps.append(_run_and_log(idx, key, h0, h1, pol_r, args.seed + idx * 17))

    if args.mirror_self > 0:
        for key, h0, h1 in (("sh_self", "shard", "shard"), ("gr_self", "grit", "grit")):
            for g in range(args.mirror_self):
                idx += 1
                all_eps.append(_run_and_log(idx, key, h0, h1, pol_b, args.seed + idx * 17, " (self)"))

    if all_eps:
        tot_rep = aggregate_episodes(all_eps, solo_kw=solo_kw, max_timelines=0)
        print("\n=== 录制汇总审计 ===", flush=True)
        print(format_audit_line(tot_rep, tag="SUMMARY"), flush=True)

    if tmp_dir.exists():
        shutil.rmtree(tmp_dir)


if __name__ == "__main__":
    main()

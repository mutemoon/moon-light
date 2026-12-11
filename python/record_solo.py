"""Record deterministic `.moonrep` SOLO replays for PolicyV2 checkpoints.

Uses standard Lv1 fountain-start rules (`start_level=1, spawn_mid=0, fog=True`) so recorded
`.moonrep` files play back identically in the game client (`zig build run -- --replay DIR`).
"""

from __future__ import annotations

import argparse
import math
import shutil
import sys
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl import MoonEnv, solo_seats  # noqa: E402
from moonrl.policy_v2 import BLINK, E, Q, R, W, load_v2  # noqa: E402

SOLO_HERO_IDX = (0, 5)


def _active_k_ent(obs_arr: np.ndarray) -> int:
    nz = np.flatnonzero((obs_arr[:, 472:1624:48] > 0.5).any(axis=0))
    return int(nz[-1]) + 1 if nz.size else 1


def record_one(
    pol_blue,
    pol_red,
    h0: str,
    h1: str,
    seed: int,
    max_minutes: float,
    greedy: bool,
    tmp_dir: Path,
    device: torch.device,
    solo_kw: dict,
) -> tuple[Path, np.ndarray, list[int]]:
    if tmp_dir.exists():
        shutil.rmtree(tmp_dir)
    tmp_dir.mkdir(parents=True, exist_ok=True)

    fs_b = max(1, int(getattr(pol_blue, "frameskip", 4)))
    fs_r = max(1, int(getattr(pol_red, "frameskip", 4)))
    env_fs = math.gcd(fs_b, fs_r)
    stride_b = fs_b // env_fs
    stride_r = fs_r // env_fs

    kw = dict(solo_kw)
    kw["frameskip"] = env_fs
    waves = int(kw.pop("waves", 0b010))
    env = MoonEnv(
        num_envs=1,
        seats=solo_seats(h0, h1),
        threads=1,
        waves=waves,
        fog=True,
        swap_sides=False,
        max_minutes=max_minutes,
        leash=1500.0,
        leash_self_only=True,
        record=1,
        record_dir=str(tmp_dir),
        seed=seed,
        **kw,
    )
    track = (Q, W, E, R, BLINK)
    casts = [0] * len(track)
    step_idx = 0
    zero_act = np.zeros((1, 4), dtype=np.int32)
    try:
        env.reset(seed=seed)
        hb = pol_blue.init_hidden(1, device)
        hr = pol_red.init_hidden(1, device)
        st = None
        while True:
            run_b = (step_idx % stride_b) == 0
            run_r = (step_idx % stride_r) == 0
            if run_b or run_r:
                obs_np = env.observations
                k_step = _active_k_ent(obs_np)
                obs_t = torch.from_numpy(obs_np).to(device)
                mask_t = torch.from_numpy(env.action_masks).to(device)
            with torch.no_grad():
                if run_b:
                    ab, _, _, hb = pol_blue.act(
                        obs_t[0:1], mask_t[0:1], hb, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX
                    )
                    ab_np = ab.cpu().numpy().astype(np.int32)
                    act_b = int(ab_np[0, 0])
                    for i, tid in enumerate(track):
                        if act_b == tid:
                            casts[i] += 1
                else:
                    ab_np = zero_act
                if run_r:
                    ar, _, _, hr = pol_red.act(
                        obs_t[1:2], mask_t[1:2], hr, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX
                    )
                    ar_np = ar.cpu().numpy().astype(np.int32)
                else:
                    ar_np = zero_act
            a_np = np.vstack([ab_np, ar_np]).astype(np.int32)
            _, _, term, trunc, _ = env.step(a_np)
            step_idx += 1
            if bool(term[0] or trunc[0]):
                st = env.stats[0].copy()
                break
    finally:
        env.close()

    files = sorted(tmp_dir.glob("*.moonrep"))
    if not files:
        raise RuntimeError(f"No .moonrep written under {tmp_dir}")
    return files[0], st, casts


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
    ap.add_argument("--start-level-max", type=int, default=0)
    ap.add_argument("--start-gold", type=float, default=0.0)
    ap.add_argument("--waves", type=int, default=2)
    ap.add_argument("--spawn-mid", type=float, default=0.0)
    ap.add_argument("--spawn-mid-max", type=float, default=0.0)
    ap.add_argument("--start-hp-min", type=float, default=1.0)
    ap.add_argument("--start-hp-max", type=float, default=1.0)
    ap.add_argument("--foe-hp-min", type=float, default=0.0)
    ap.add_argument("--foe-hp-max", type=float, default=0.0)
    ap.add_argument("--no-tower-attack", action="store_true")
    ap.add_argument("--arena-radius", type=float, default=0.0)
    ap.add_argument("--arena-min", type=float, default=0.0)
    ap.add_argument("--arena-rate", type=float, default=0.0)
    ap.add_argument("--arena-delay", type=float, default=0.0)
    ap.add_argument("--arena-rand-center", action="store_true")
    ap.add_argument("--rand-cd-prob", type=float, default=0.0)
    ap.add_argument("--rand-cd-max", type=float, default=0.0)
    ap.add_argument("--rand-disable-prob", type=float, default=0.0)
    ap.add_argument("--rand-blink-prob", type=float, default=0.0)
    ap.add_argument("--matchups", default="all", help="all | cross9 | comma-separated subset of sh_m,gr_m,sh_x,gr_x")
    ap.add_argument("--mirror-self", type=int, default=0, help="also record N sh_m + N gr_m self-play matches of --ckpt")
    ap.add_argument("--seed", type=int, default=20261202)
    ap.add_argument("--greedy", action="store_true")
    args = ap.parse_args()

    solo_kw = dict(
        solo_kills=args.solo_kills,
        solo_towers=args.solo_towers,
        solo_cs=args.solo_cs,
        waves=args.waves,
        start_level=args.start_level,
        start_level_max=args.start_level_max,
        start_gold=args.start_gold,
        spawn_mid=args.spawn_mid,
        spawn_mid_max=args.spawn_mid_max,
        start_hp_min=args.start_hp_min,
        start_hp_max=args.start_hp_max,
        foe_hp_min=args.foe_hp_min,
        foe_hp_max=args.foe_hp_max,
        no_tower_attack=bool(args.no_tower_attack),
        arena_radius=float(args.arena_radius),
        arena_min=float(args.arena_min),
        arena_rate=float(args.arena_rate),
        arena_delay=float(args.arena_delay),
        arena_rand_center=bool(args.arena_rand_center),
        rand_cd_prob=float(args.rand_cd_prob),
        rand_cd_max=float(args.rand_cd_max),
        rand_disable_prob=float(args.rand_disable_prob),
        rand_blink_prob=float(args.rand_blink_prob),
    )

    if torch.cuda.is_available():
        dev = torch.device("cuda")
    elif getattr(torch.backends, "mps", None) is not None and torch.backends.mps.is_available():
        dev = torch.device("mps")
    else:
        dev = torch.device("cpu")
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

    all_matchups = [
        ("sh_m", "riven", "riven"),
        ("gr_m", "darius", "darius"),
        ("sh_x", "riven", "darius"),
        ("gr_x", "darius", "riven"),
    ]
    heroes_9 = ("aatrox", "riven", "fiora", "irelia", "camille", "darius", "mordekaiser", "volibear", "sett")
    short_9 = {"aatrox": "aa", "riven": "ri", "fiora": "fi", "irelia": "ir", "camille": "ca", "darius": "da", "mordekaiser": "mo", "volibear": "vo", "sett": "se"}
    low_m = args.matchups.strip().lower()
    if low_m == "all":
        matchups = all_matchups
    elif low_m == "cross9":
        matchups = [
            (f"{short_9[heroes_9[i]]}_{short_9[heroes_9[(i + off) % 9]]}", heroes_9[i], heroes_9[(i + off) % 9])
            for off in (1, 4)
            for i in range(9)
        ]
    else:
        wanted = {tok.strip() for tok in args.matchups.split(",") if tok.strip()}
        matchups = [m for m in all_matchups if m[0] in wanted]
        if not matchups:
            raise ValueError(f"unknown --matchups {args.matchups!r}")

    def _run_and_log(tag_idx: int, key: str, h0: str, h1: str, red_pol, sd: int, label_extra: str = ""):
        raw_file, st, casts = record_one(pol_b, red_pol, h0, h1, sd, args.max_minutes, args.greedy, tmp_dir, dev, solo_kw)
        # stats: 2=win, 3=kills, 4=deaths, 6=cs, 10=minutes, 13=forfeit
        win, kills, deaths, cs = float(st[2]), int(round(st[3])), int(round(st[4])), int(round(st[6]))
        secs = int(round(float(st[10]) * 60.0))
        forf = int(round(st[13]))
        outcome = "win" if win > 0.75 else ("loss" if win < 0.25 else "draw")
        dest = out_dir / f"{tag_idx:02d}_{key}_{outcome}_{secs}s_k{kills}d{deaths}.moonrep"
        shutil.move(str(raw_file), str(dest))
        cast_str = "/".join(str(x) for x in casts)
        print(
            f"[{tag_idx:02d}] {dest.name:36s} | {h0} vs {h1}{label_extra} | {outcome:4s} "
            f"k/d={kills}/{deaths} cs={cs} sec={secs:3d}s forf={forf} | blue(q/w/e/r/bk)={cast_str}",
            flush=True,
        )

    idx = 0
    for key, h0, h1 in matchups:
        for _ in range(args.games_per_matchup):
            idx += 1
            _run_and_log(idx, key, h0, h1, pol_r, args.seed + idx * 17)

    if args.mirror_self > 0:
        for key, h0, h1 in (("sh_self", "riven", "riven"), ("gr_self", "darius", "darius")):
            for _ in range(args.mirror_self):
                idx += 1
                _run_and_log(idx, key, h0, h1, pol_b, args.seed + idx * 17, " (self)")

    if tmp_dir.exists():
        shutil.rmtree(tmp_dir)
    print(f"\nReplay: zig build run -Doptimize=fast -- --replay {out_dir}", flush=True)


if __name__ == "__main__":
    main()

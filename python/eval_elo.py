"""OpenAI Five-style Bradley-Terry / Elo ladder evaluator for 月境 PolicyV2 checkpoints."""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
import time
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl import MoonEnv, solo_seats  # noqa: E402
from moonrl.policy_v2 import BLINK, E, Q, R, W, PolicyV2, load_v2  # noqa: E402

SOLO_HERO_IDX = (0, 5)
_HERO_ORDER = ("warden", "ash", "aatrox", "riven", "fiora", "irelia", "camille", "darius", "mordekaiser", "volibear", "sett")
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
_TRACK_CASTS = (Q, W, E, R, BLINK)
_LOG10_OVER_400 = math.log(10.0) / 400.0
_ELO_SCALE = 400.0 / math.log(10.0)

PRESETS: dict[str, dict] = {
    "uni-rand": {
        "frameskip": 4,
        "waves": 0,
        "solo_kills": 1,
        "solo_towers": 1,
        "solo_cs": 100,
        "max_minutes": 0.45,
        "leash": 1500.0,
        "leash_self_only": True,
        "start_level": 3,
        "start_level_max": 6,
        "start_gold": 1200.0,
        "spawn_mid": 200.0,
        "spawn_mid_max": 750.0,
        "start_hp_min": 0.15,
        "start_hp_max": 1.0,
        "foe_hp_min": 0.15,
        "foe_hp_max": 1.0,
        "no_tower_attack": True,
        "arena_radius": 1000.0,
        "arena_min": 240.0,
        "arena_rate": 45.0,
        "arena_delay": 2.5,
        "arena_rand_center": True,
        "rand_cd_prob": 0.30,
        "rand_cd_max": 5.0,
        "rand_disable_prob": 0.15,
        "rand_blink_prob": 0.45,
    },
    "fullhp-lv5": {
        "frameskip": 4,
        "waves": 0,
        "solo_kills": 1,
        "solo_towers": 1,
        "solo_cs": 100,
        "max_minutes": 0.50,
        "leash": 1500.0,
        "leash_self_only": True,
        "start_level": 5,
        "start_level_max": 0,
        "start_gold": 1200.0,
        "spawn_mid": 350.0,
        "spawn_mid_max": 650.0,
        "start_hp_min": 1.0,
        "start_hp_max": 1.0,
        "foe_hp_min": 1.0,
        "foe_hp_max": 1.0,
        "no_tower_attack": True,
        "arena_radius": 1050.0,
        "arena_min": 260.0,
        "arena_rate": 40.0,
        "arena_delay": 3.0,
        "arena_rand_center": False,
        "rand_cd_prob": 0.0,
        "rand_cd_max": 0.0,
        "rand_disable_prob": 0.0,
        "rand_blink_prob": 0.0,
    },
    "fullhp-lv6": {
        "frameskip": 4,
        "waves": 0,
        "solo_kills": 1,
        "solo_towers": 1,
        "solo_cs": 100,
        "max_minutes": 0.50,
        "leash": 1500.0,
        "leash_self_only": True,
        "start_level": 6,
        "start_level_max": 0,
        "start_gold": 1500.0,
        "spawn_mid": 350.0,
        "spawn_mid_max": 650.0,
        "start_hp_min": 1.0,
        "start_hp_max": 1.0,
        "foe_hp_min": 1.0,
        "foe_hp_max": 1.0,
        "no_tower_attack": True,
        "arena_radius": 1050.0,
        "arena_min": 260.0,
        "arena_rate": 40.0,
        "arena_delay": 3.0,
        "arena_rand_center": False,
        "rand_cd_prob": 0.0,
        "rand_cd_max": 0.0,
        "rand_disable_prob": 0.0,
        "rand_blink_prob": 0.0,
    },
    "standard-solo": {
        "frameskip": 4,
        "waves": 2,
        "solo_kills": 1,
        "solo_towers": 1,
        "solo_cs": 100,
        "max_minutes": 4.0,
        "leash": 1500.0,
        "leash_self_only": True,
        "start_level": 1,
        "start_level_max": 0,
        "start_gold": 0.0,
        "spawn_mid": 0.0,
        "spawn_mid_max": 0.0,
        "start_hp_min": 1.0,
        "start_hp_max": 1.0,
        "foe_hp_min": 0.0,
        "foe_hp_max": 0.0,
        "no_tower_attack": False,
        "arena_radius": 0.0,
        "arena_min": 0.0,
        "arena_rate": 0.0,
        "arena_delay": 0.0,
        "arena_rand_center": False,
        "rand_cd_prob": 0.0,
        "rand_cd_max": 0.0,
        "rand_disable_prob": 0.0,
        "rand_blink_prob": 0.0,
    },
    "terrain-duel": {
        "frameskip": 4,
        "waves": 0,
        "solo_kills": 1,
        "solo_towers": 1,
        "solo_cs": 100,
        "max_minutes": 0.50,
        "leash": 1500.0,
        "leash_self_only": True,
        "start_level": 5,
        "start_level_max": 0,
        "start_gold": 1200.0,
        "spawn_mid": 250.0,
        "spawn_mid_max": 700.0,
        "start_hp_min": 0.70,
        "start_hp_max": 1.0,
        "foe_hp_min": 0.70,
        "foe_hp_max": 1.0,
        "no_tower_attack": True,
        "arena_radius": 1000.0,
        "arena_min": 260.0,
        "arena_rate": 35.0,
        "arena_delay": 4.0,
        "arena_rand_center": True,
        "rand_cd_prob": 0.0,
        "rand_cd_max": 0.0,
        "rand_disable_prob": 0.0,
        "rand_blink_prob": 0.0,
    },
}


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
        raise ValueError("mirror matchups (sh_m/gr_m/gl_m) are disabled to avoid out-of-distribution evaluation; use cross3 or cross2")
    out = [m for m in _ALL_MATCHUPS if m[0] in wanted]
    if not out:
        raise ValueError(f"unknown --matchups {spec!r}")
    return out


def _matchup_pool(spec: str) -> tuple[list[tuple[str, str, str]], int, tuple[str, ...]]:
    if spec.strip().lower() == "cross9":
        return [("cross9", "aatrox", "riven")], _POOL_MASK_9, _HEROES_9
    return _parse_matchups(spec), 0, _HEROES


def _resolve_device(spec: str) -> torch.device:
    if spec == "auto":
        if torch.cuda.is_available():
            return torch.device("cuda")
        if getattr(torch.backends, "mps", None) and torch.backends.mps.is_available():
            return torch.device("mps")
        return torch.device("cpu")
    return torch.device(spec)


def _short_run_tag(name: str) -> str:
    return re.sub(r"^\d{8}-\d{6}-", "", name)


def _format_step_label(step: int) -> str:
    if step >= 1_000_000:
        return f"{step / 1e6:.1f}M"
    if step >= 1_000:
        return f"{step / 1e3:.0f}k"
    return str(step)


def _unique_label(base: str, used: set[str]) -> str:
    lbl = base
    n = 2
    while lbl in used:
        lbl = f"{base}_{n}"
        n += 1
    used.add(lbl)
    return lbl


def collect_checkpoints(
    ckpt_args: list[str],
    run_dirs: list[str],
    run_final_only: bool = False,
) -> list[tuple[str, Path]]:
    """Discover and deduplicate checkpoint `(label, path)` entries from CLI args."""
    entries: list[tuple[str, Path]] = []
    used_labels: set[str] = set()
    multi_run = len(run_dirs) > 1

    for raw in ckpt_args:
        if "=" in raw:
            lbl, p_str = raw.split("=", 1)
            p = Path(p_str.strip())
            lbl = _unique_label(lbl.strip(), used_labels)
        else:
            p = Path(raw.strip())
            stem = p.stem
            if stem.startswith("step_") and stem[5:].isdigit():
                base = _format_step_label(int(stem[5:]))
            elif stem in ("model", "best"):
                base = f"{_short_run_tag(p.parent.name)}:{stem}"
            else:
                base = stem
            lbl = _unique_label(base, used_labels)
        if not p.is_file():
            raise FileNotFoundError(f"checkpoint not found: {p}")
        entries.append((lbl, p))

    bench_added = False
    for r_str in run_dirs:
        rdir = Path(r_str)
        if not rdir.is_dir():
            raise NotADirectoryError(f"run dir not found: {rdir}")
        tag = _short_run_tag(rdir.name)
        prefix = f"{tag}:" if multi_run else ""

        if run_final_only:
            bench_p = rdir / "bench_init.pt"
            if not bench_added and bench_p.is_file():
                entries.append((_unique_label("bench_init", used_labels), bench_p))
                bench_added = True
            final_p = rdir / "model.pt"
            if not final_p.is_file():
                raise FileNotFoundError(f"missing model.pt in {rdir}")
            entries.append((_unique_label(tag, used_labels), final_p))
            continue

        bench_p = rdir / "bench_init.pt"
        if bench_p.is_file():
            entries.append((_unique_label(f"{prefix}bench_init", used_labels), bench_p))

        step_files: list[tuple[int, Path]] = []
        for sf in rdir.glob("step_*.pt"):
            tail = sf.stem[5:]
            if tail.isdigit():
                step_files.append((int(tail), sf))
        step_files.sort(key=lambda x: x[0])
        for st_val, sf in step_files:
            entries.append((_unique_label(f"{prefix}{_format_step_label(st_val)}", used_labels), sf))

        for name, alias in (("best.pt", "best"), ("model.pt", "final")):
            fp = rdir / name
            if fp.is_file():
                entries.append((_unique_label(f"{prefix}{alias}", used_labels), fp))

    if len(entries) < 2:
        raise ValueError("need at least 2 checkpoints to run an Elo tournament")
    return entries


def _empty_side_acc(heroes: tuple[str, ...] = _HEROES) -> dict:
    return {
        "score": 0.0,
        "games": 0,
        "hero_score": {h: 0.0 for h in heroes},
        "hero_games": {h: 0 for h in heroes},
        "hero_casts_sum": {h: np.zeros(len(_TRACK_CASTS), dtype=np.float64) for h in heroes},
        "pair_score": {},
        "pair_games": {},
        "kill_wins": 0,
        "kill_secs": [],
        "all_secs": [],
        "casts_sum": np.zeros(len(_TRACK_CASTS), dtype=np.float64),
    }


def _record_agent_sample(acc: dict, hero: str, foe: str, stat: np.ndarray, casts: np.ndarray) -> None:
    wr = float(stat[2])
    sec = float(stat[10]) * 60.0
    is_kw = (wr > 0.75) and (float(stat[3]) >= 1.0)
    acc["score"] += wr
    acc["games"] += 1
    if hero in acc["hero_score"]:
        acc["hero_score"][hero] += wr
        acc["hero_games"][hero] += 1
        acc["hero_casts_sum"][hero] += casts
    pkey = f"{_HERO_SHORT.get(hero, hero[:2])}_{_HERO_SHORT.get(foe, foe[:2])}"
    acc["pair_score"][pkey] = acc["pair_score"].get(pkey, 0.0) + wr
    acc["pair_games"][pkey] = acc["pair_games"].get(pkey, 0) + 1
    if is_kw:
        acc["kill_wins"] += 1
        acc["kill_secs"].append(sec)
    acc["all_secs"].append(sec)
    acc["casts_sum"] += casts


def _merge_side_acc(dst: dict, src: dict, heroes: tuple[str, ...] = _HEROES) -> None:
    dst["score"] += src["score"]
    dst["games"] += src["games"]
    for h in heroes:
        dst["hero_score"][h] += src["hero_score"][h]
        dst["hero_games"][h] += src["hero_games"][h]
        dst["hero_casts_sum"][h] += src["hero_casts_sum"][h]
    for k, v in src["pair_score"].items():
        dst["pair_score"][k] = dst["pair_score"].get(k, 0.0) + v
        dst["pair_games"][k] = dst["pair_games"].get(k, 0) + src["pair_games"][k]
    dst["kill_wins"] += src["kill_wins"]
    dst["kill_secs"].extend(src["kill_secs"])
    dst["all_secs"].extend(src["all_secs"])
    dst["casts_sum"] += src["casts_sum"]


@torch.no_grad()
def play_pair(
    pol_a: PolicyV2,
    pol_b: PolicyV2,
    games: int,
    env_kw: dict,
    matchups: list[tuple[str, str, str]],
    seed: int = 1_000_003,
    greedy: bool = False,
    heroes: tuple[str, ...] = _HEROES,
    pool_mask: int = 0,
) -> tuple[np.ndarray, dict, dict]:
    """Run symmetric head-to-head matches between `pol_a` (seat 0) and `pol_b` (seat 5)."""
    dev = next(pol_a.parameters()).device
    pol_a.eval()
    pol_b.eval()
    torch.manual_seed(seed)

    fs_a = max(1, int(getattr(pol_a, "frameskip", 4)))
    fs_b = max(1, int(getattr(pol_b, "frameskip", 4)))
    env_fs = math.gcd(fs_a, fs_b)
    stride_a = fs_a // env_fs
    stride_b = fs_b // env_fs

    kw = {k: v for k, v in env_kw.items() if k not in ("hero_pool_mask", "hero_pair_offset", "hero_pool_shuffle")}
    kw["frameskip"] = env_fs
    waves = int(kw.pop("waves", 0b010))
    acc_a = _empty_side_acc(heroes)
    acc_b = _empty_side_acc(heroes)
    outcomes_a: list[float] = []
    max_envs = 288 if pool_mask != 0 else 256

    if pool_mask != 0:
        specs = [("cross9", "aatrox", "riven", max(1, games), seed)]
    else:
        k_m = len(matchups)
        base_n = max(1, games // k_m)
        rem = max(0, games - base_n * k_m)
        specs = [
            (key, h0, h1, base_n + (1 if idx < rem else 0), seed + idx * 100)
            for idx, (key, h0, h1) in enumerate(matchups)
        ]

    for _, h0_def, h1_def, n_e, sd in specs:
        rem_e = n_e
        chunk_idx = 0
        pair_off = 0
        while rem_e > 0:
            cur_e = min(max_envs, rem_e)
            cur_sd = sd + chunk_idx * 10_000
            cur_off = pair_off if pool_mask != 0 else 0
            rem_e -= cur_e
            pair_off += cur_e
            chunk_idx += 1

            env = MoonEnv(
                num_envs=cur_e,
                seats=solo_seats(h0_def, h1_def),
                threads=min(12, max(1, cur_e // 2)),
                waves=waves,
                fog=True,
                swap_sides=True,
                seed=cur_sd,
                hero_pool_mask=pool_mask,
                hero_pair_offset=cur_off,
                hero_pool_shuffle=False,
                **kw,
            )
            env.reset(seed=cur_sd)
            N = 2 * cur_e
            h_a = pol_a.init_hidden(cur_e, dev)
            h_b = pol_b.init_hidden(cur_e, dev)
            finished = np.zeros(cur_e, dtype=bool)
            casts_a = np.zeros((cur_e, len(_TRACK_CASTS)), dtype=np.float32)
            casts_b = np.zeros((cur_e, len(_TRACK_CASTS)), dtype=np.float32)
            left = cur_e
            step_idx = 0
            zero_act = np.zeros((cur_e, 4), dtype=np.int32)
            try:
                while left > 0:
                    run_a = (step_idx % stride_a) == 0
                    run_b = (step_idx % stride_b) == 0
                    if run_a or run_b:
                        obs_np = env.observations
                        k_step = _active_k_ent(obs_np)
                        obs_t = torch.from_numpy(obs_np).to(dev)
                        mask_t = torch.from_numpy(env.action_masks).to(dev)
                    if run_a:
                        a_a, _, _, h_a = pol_a.act(
                            obs_t[0::2], mask_t[0::2], h_a, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX
                        )
                        a_a_np = a_a.cpu().numpy()
                    else:
                        a_a_np = zero_act
                    if run_b:
                        a_b, _, _, h_b = pol_b.act(
                            obs_t[1::2], mask_t[1::2], h_b, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX
                        )
                        a_b_np = a_b.cpu().numpy()
                    else:
                        a_b_np = zero_act
                    a_np = np.empty((N, 4), dtype=np.int32)
                    a_np[0::2] = a_a_np
                    a_np[1::2] = a_b_np

                    active = ~finished
                    for ci, act_id in enumerate(_TRACK_CASTS):
                        if run_a:
                            casts_a[active, ci] += (a_a_np[active, 0] == act_id).astype(np.float32)
                        if run_b:
                            casts_b[active, ci] += (a_b_np[active, 0] == act_id).astype(np.float32)

                    _, _, term, trunc, _ = env.step(a_np)
                    step_idx += 1
                    done_e = (term | trunc)[0::2]
                    if done_e.any():
                        d_t = torch.from_numpy(done_e).to(dev).view(1, cur_e, 1)
                        h_a = h_a * (~d_t).to(h_a.dtype)
                        h_b = h_b * (~d_t).to(h_b.dtype)
                        for idx in np.flatnonzero(done_e):
                            if not finished[idx]:
                                finished[idx] = True
                                st_a = env.stats[2 * idx].copy()
                                st_b = env.stats[2 * idx + 1].copy()
                                if pool_mask != 0:
                                    ha = _ID_TO_HERO.get(int(round(float(st_a[17]))), h0_def)
                                    hb = _ID_TO_HERO.get(int(round(float(st_b[17]))), h1_def)
                                else:
                                    ha, hb = h0_def, h1_def
                                _record_agent_sample(acc_a, ha, hb, st_a, casts_a[idx])
                                _record_agent_sample(acc_b, hb, ha, st_b, casts_b[idx])
                                outcomes_a.append(float(st_a[2]))
                                left -= 1
            finally:
                env.close()

    return np.asarray(outcomes_a, dtype=np.float64), acc_a, acc_b


def _solve_bt(
    W_mat: np.ndarray,
    N_mat: np.ndarray,
    anchor_idx: int = 0,
    anchor_elo: float = 1000.0,
    prior: float = 0.25,
    max_iter: int = 2000,
    tol: float = 1e-10,
) -> np.ndarray:
    """Hunter (2004) MM fixed-point solver for Bradley-Terry Elo ratings."""
    M = N_mat.shape[0]
    played = N_mat > 0
    np.fill_diagonal(played, False)
    w_tilde = np.where(played, W_mat + prior, 0.0)
    n_tilde = np.where(played, N_mat + 2.0 * prior, 0.0)
    wins_total = w_tilde.sum(axis=1)

    p = np.ones(M, dtype=np.float64)
    for _ in range(max_iter):
        denom = (n_tilde / (p[:, None] + p[None, :])).sum(axis=1)
        p_new = wins_total / np.maximum(denom, 1e-12)
        p_new = np.maximum(p_new, 1e-12)
        p_new /= p_new[anchor_idx]
        if np.max(np.abs(np.log(p_new) - np.log(p))) < tol:
            p = p_new
            break
        p = p_new

    return anchor_elo + _ELO_SCALE * np.log(p)


def fit_bradley_terry_elo(
    pair_outcomes: dict[tuple[int, int], np.ndarray],
    n_models: int,
    anchor_idx: int = 0,
    anchor_elo: float = 1000.0,
    prior: float = 0.25,
    bootstrap: int = 200,
    seed: int = 1_000_003,
) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray, np.ndarray, np.ndarray, float]:
    """Fit Bradley-Terry Elo ratings with bootstrap SE/90% CI and pairwise calibration MAE."""
    W_mat = np.zeros((n_models, n_models), dtype=np.float64)
    N_mat = np.zeros((n_models, n_models), dtype=np.float64)
    for (i, j), arr in pair_outcomes.items():
        n_ij = float(len(arr))
        w_ij = float(arr.sum())
        W_mat[i, j] = w_ij
        W_mat[j, i] = n_ij - w_ij
        N_mat[i, j] = n_ij
        N_mat[j, i] = n_ij

    elo = _solve_bt(W_mat, N_mat, anchor_idx=anchor_idx, anchor_elo=anchor_elo, prior=prior)

    if bootstrap > 0 and pair_outcomes:
        rng = np.random.default_rng(seed)
        boot = np.empty((bootstrap, n_models), dtype=np.float64)
        Wb = np.zeros_like(W_mat)
        for b in range(bootstrap):
            Wb.fill(0.0)
            for (i, j), arr in pair_outcomes.items():
                n_ij = len(arr)
                idx = rng.integers(0, n_ij, size=n_ij)
                w_ij = float(arr[idx].sum())
                Wb[i, j] = w_ij
                Wb[j, i] = float(n_ij) - w_ij
            boot[b] = _solve_bt(Wb, N_mat, anchor_idx=anchor_idx, anchor_elo=anchor_elo, prior=prior)
        se = np.std(boot, axis=0, ddof=1 if bootstrap > 1 else 0)
        se[anchor_idx] = 0.0
        ci_lo = np.percentile(boot, 5.0, axis=0)
        ci_hi = np.percentile(boot, 95.0, axis=0)
    else:
        se = np.zeros(n_models, dtype=np.float64)
        ci_lo = elo.copy()
        ci_hi = elo.copy()

    # Pairwise calibration MAE against Bradley-Terry expected score
    errs: list[float] = []
    for (i, j), arr in pair_outcomes.items():
        obs_wr = float(arr.mean())
        pred_wr = 1.0 / (1.0 + 10.0 ** ((elo[j] - elo[i]) / 400.0))
        errs.append(abs(obs_wr - pred_wr))
    bt_mae = float(np.mean(errs)) if errs else 0.0
    return elo, se, ci_lo, ci_hi, W_mat, N_mat, bt_mae


def _pick_anchor_idx(labels: list[str], anchor_spec: str) -> int:
    if anchor_spec:
        for i, lbl in enumerate(labels):
            if lbl == anchor_spec:
                return i
        for i, lbl in enumerate(labels):
            if anchor_spec in lbl:
                return i
        raise ValueError(f"anchor {anchor_spec!r} not found in {labels}")
    for i, lbl in enumerate(labels):
        if "bench_init" in lbl:
            return i
    return 0


def _self_test() -> None:
    true_elo = np.array([1000.0, 1150.0, 1320.0, 1480.0], dtype=np.float64)
    pairs_exact: dict[tuple[int, int], np.ndarray] = {}
    for i in range(4):
        for j in range(i + 1, 4):
            p_ij = 1.0 / (1.0 + 10.0 ** ((true_elo[j] - true_elo[i]) / 400.0))
            n = 10000
            k = int(round(p_ij * n))
            arr = np.zeros(n, dtype=np.float64)
            arr[:k] = 1.0
            pairs_exact[(i, j)] = arr
    elo, se, ci_lo, ci_hi, _, _, mae = fit_bradley_terry_elo(
        pairs_exact, 4, anchor_idx=0, anchor_elo=1000.0, prior=0.01, bootstrap=60, seed=42
    )
    max_err = float(np.max(np.abs(elo - true_elo)))
    assert max_err < 1.0, f"BT recovery error too large: {max_err:.4f}"
    assert np.isfinite(elo).all() and np.isfinite(se).all()
    assert se[0] == 0.0 and np.all(se[1:] > 0.0)
    assert np.all(ci_lo <= elo + 1e-9) and np.all(ci_hi >= elo - 1e-9)
    assert mae < 0.002, f"unexpected BT MAE: {mae}"

    # 100% sweep test (A > B > C with zero losses)
    sweep_pairs = {
        (0, 1): np.zeros(64, dtype=np.float64),  # 1 beats 0 64/64
        (0, 2): np.zeros(64, dtype=np.float64),  # 2 beats 0 64/64
        (1, 2): np.zeros(64, dtype=np.float64),  # 2 beats 1 64/64
    }
    elo_s, se_s, _, _, _, _, _ = fit_bradley_terry_elo(
        sweep_pairs, 3, anchor_idx=0, anchor_elo=1000.0, prior=0.25, bootstrap=50, seed=7
    )
    assert np.isfinite(elo_s).all() and np.isfinite(se_s).all()
    assert elo_s[2] > elo_s[1] > elo_s[0] == 1000.0
    print(f"self-test passed: max_elo_err={max_err:.3f}, mae={mae:.5f}, sweep={np.round(elo_s, 1).tolist()}")


def _fmt_pct(score: float, games: int) -> str:
    return f"{100.0 * score / games:5.1f}%" if games > 0 else "   -  "


def _fmt_num(vals: list[float], suffix: str = "") -> str:
    return f"{float(np.mean(vals)):5.2f}{suffix}" if vals else "   -  "


def main() -> None:
    ap = argparse.ArgumentParser(description="Round-robin Bradley-Terry / Elo ladder evaluator for PolicyV2 checkpoints")
    ap.add_argument("ckpts", nargs="*", help="checkpoints as label=path or path")
    ap.add_argument("--run", action="append", default=[], help="run directory containing checkpoints (repeatable)")
    ap.add_argument("--run-final-only", action="store_true", help="when using --run, evaluate only model.pt per run + first bench_init.pt")
    ap.add_argument("--preset", default="uni-rand", choices=tuple(PRESETS.keys()))
    ap.add_argument("--matchups", default="cross3", help="cross9 (all 9 top heroes, 72 cross pairs) | cross3 (6 pairs) | cross2 | comma-separated cross pairs")
    ap.add_argument("--games", type=int, default=1024, help="games per unordered pair")
    ap.add_argument("--greedy", action="store_true", help="use argmax greedy action selection instead of stochastic")
    ap.add_argument("--anchor", default="", help="checkpoint label to pin to --anchor-elo (default: bench_init or first)")
    ap.add_argument("--anchor-elo", type=float, default=1000.0)
    ap.add_argument("--prior", type=float, default=0.25, help="Laplace virtual-tie prior per pair for BT regularization")
    ap.add_argument("--bootstrap", type=int, default=200, help="bootstrap resamples for Elo SE / CI")
    ap.add_argument("--seed", type=int, default=1_000_003)
    ap.add_argument("--device", default="auto", choices=("auto", "cpu", "cuda", "mps"))
    ap.add_argument("--max-minutes", type=float, default=None)
    ap.add_argument("--start-level", type=int, default=None)
    ap.add_argument("--start-level-max", type=int, default=None)
    ap.add_argument("--arena-radius", type=float, default=None)
    ap.add_argument("--out", "--json", dest="out", default="", help="optional path to save JSON report")
    ap.add_argument("--self-test", action="store_true", help="run Bradley-Terry unit tests and exit")
    args = ap.parse_args()

    if args.self_test:
        _self_test()
        return

    entries = collect_checkpoints(args.ckpts, args.run, run_final_only=args.run_final_only)
    matchups, pool_mask, active_heroes = _matchup_pool(args.matchups)
    dev = _resolve_device(args.device)

    env_kw = dict(PRESETS[args.preset])
    if args.max_minutes is not None:
        env_kw["max_minutes"] = float(args.max_minutes)
    if args.start_level is not None:
        env_kw["start_level"] = int(args.start_level)
    if args.start_level_max is not None:
        env_kw["start_level_max"] = int(args.start_level_max)
    if args.arena_radius is not None:
        env_kw["arena_radius"] = float(args.arena_radius)

    labels = [lbl for lbl, _ in entries]
    paths = [p for _, p in entries]
    steps: list[int | None] = []
    policies: list[PolicyV2] = []
    for p in paths:
        ck = torch.load(p, map_location="cpu", weights_only=False)
        st_val = ck.get("step")
        steps.append(int(st_val) if st_val is not None else None)
        policies.append(load_v2(p, dev))

    anchor_idx = _pick_anchor_idx(labels, args.anchor)
    M = len(entries)
    acc_all = [_empty_side_acc(active_heroes) for _ in range(M)]
    pair_outcomes: dict[tuple[int, int], np.ndarray] = {}

    t0 = time.perf_counter()
    for i in range(M):
        for j in range(i + 1, M):
            out_a, acc_a, acc_b = play_pair(
                policies[i],
                policies[j],
                games=args.games,
                env_kw=env_kw,
                matchups=matchups,
                seed=args.seed,
                greedy=args.greedy,
                heroes=active_heroes,
                pool_mask=pool_mask,
            )
            pair_outcomes[(i, j)] = out_a
            _merge_side_acc(acc_all[i], acc_a, active_heroes)
            _merge_side_acc(acc_all[j], acc_b, active_heroes)
    elapsed = time.perf_counter() - t0

    elo, se, ci_lo, ci_hi, W_mat, N_mat, bt_mae = fit_bradley_terry_elo(
        pair_outcomes,
        M,
        anchor_idx=anchor_idx,
        anchor_elo=args.anchor_elo,
        prior=args.prior,
        bootstrap=args.bootstrap,
        seed=args.seed,
    )

    order = sorted(range(M), key=lambda idx: (-float(elo[idx]), idx))
    mode_str = "greedy" if args.greedy else "stochastic"
    m_str = ",".join(m[0] for m in matchups)
    print(
        f"Elo Ladder | preset={args.preset} matchups={m_str} games/pair={args.games} "
        f"mode={mode_str} dev={dev.type} anchor={labels[anchor_idx]}@{args.anchor_elo:.0f} "
        f"bt_mae={bt_mae:.3f} time={elapsed:.1f}s"
    )
    if len(active_heroes) > 3:
        h_hdr = " ".join(f"{_HERO_SHORT[h].title():>5}" for h in active_heroes)
        print(
            f"{'Rank':>4}  {'Model':<20}  {'Elo ± SE':>14}  {'Avg WR':>7}  {h_hdr}  "
            f"{'Kill%':>6}  {'KSec':>6}  {'Q / W / E / R / Bk'}"
        )
        print("-" * 145)
    else:
        print(
            f"{'Rank':>4}  {'Model':<20}  {'Elo ± SE':>14}  {'Avg WR':>7}  {'Riven':>6}  "
            f"{'Darius':>6}  {'Fiora':>6}  {'Kill%':>6}  {'KSec':>6}  {'Q / W / E / R / Bk'}"
        )
        print("-" * 110)

    leaderboard: list[dict] = []
    for rank, idx in enumerate(order, 1):
        acc = acc_all[idx]
        g = acc["games"]
        wr = acc["score"] / g if g else 0.0
        hero_wr = {
            h: (acc["hero_score"][h] / acc["hero_games"][h] if acc["hero_games"][h] else None)
            for h in active_heroes
        }
        hero_casts = {
            h: ((acc["hero_casts_sum"][h] / acc["hero_games"][h]).tolist() if acc["hero_games"][h] else [0.0] * len(_TRACK_CASTS))
            for h in active_heroes
        }
        pair_wr = {
            pk: (acc["pair_score"][pk] / acc["pair_games"][pk])
            for pk in sorted(acc["pair_games"])
            if acc["pair_games"][pk] > 0
        }
        kw_rate = acc["kill_wins"] / g if g else 0.0
        ksec = float(np.mean(acc["kill_secs"])) if acc["kill_secs"] else None
        casts_avg = (acc["casts_sum"] / g).tolist() if g else [0.0] * len(_TRACK_CASTS)

        elo_str = f"{elo[idx]:6.1f} ± {se[idx]:4.1f}"
        casts_str = "/".join(f"{c:4.2f}" for c in casts_avg)
        if len(active_heroes) > 3:
            h_cells = " ".join(f"{_fmt_pct(acc['hero_score'][h], acc['hero_games'][h]):>5}" for h in active_heroes)
            print(
                f"{rank:>4}  {labels[idx]:<20}  {elo_str:>14}  {_fmt_pct(acc['score'], g):>7}  {h_cells}  "
                f"{100.0 * kw_rate:5.1f}%  {_fmt_num(acc['kill_secs'], 's'):>6}  {casts_str}"
            )
        else:
            sh_g = acc["hero_games"]["riven"]
            gr_g = acc["hero_games"]["darius"]
            gl_g = acc["hero_games"]["fiora"]
            print(
                f"{rank:>4}  {labels[idx]:<20}  {elo_str:>14}  {_fmt_pct(acc['score'], g):>7}  "
                f"{_fmt_pct(acc['hero_score']['riven'], sh_g):>6}  "
                f"{_fmt_pct(acc['hero_score']['darius'], gr_g):>6}  "
                f"{_fmt_pct(acc['hero_score']['fiora'], gl_g):>6}  "
                f"{100.0 * kw_rate:5.1f}%  {_fmt_num(acc['kill_secs'], 's'):>6}  {casts_str}"
            )
        leaderboard.append(
            {
                "rank": rank,
                "label": labels[idx],
                "path": str(paths[idx]),
                "step": steps[idx],
                "frameskip": int(getattr(policies[idx], "frameskip", 4)),
                "elo": float(elo[idx]),
                "se": float(se[idx]),
                "ci90": [float(ci_lo[idx]), float(ci_hi[idx])],
                "games": g,
                "avg_wr": wr,
                "riven_wr": hero_wr.get("riven"),
                "darius_wr": hero_wr.get("darius"),
                "fiora_wr": hero_wr.get("fiora"),
                "hero_wr": hero_wr,
                "hero_games": {h: acc["hero_games"][h] for h in active_heroes},
                "hero_casts": hero_casts,
                "pair_wr": pair_wr,
                "kill_win": kw_rate,
                "avg_kill_sec": ksec,
                "avg_sec": float(np.mean(acc["all_secs"])) if acc["all_secs"] else None,
                "casts": casts_avg,
            }
        )

    col_w = max(8, max(len(labels[i]) for i in order) + 1)
    print("\nPairwise Win Rate (row beats col, %):")
    hdr = f"{'Model':<{col_w}} " + " ".join(f"{labels[j]:>{col_w}}" for j in order)
    print(hdr)
    for i in order:
        cells = []
        for j in order:
            if i == j:
                cells.append(f"{'-':>{col_w}}")
            else:
                pct = 100.0 * W_mat[i, j] / N_mat[i, j] if N_mat[i, j] > 0 else 0.0
                cells.append(f"{pct:>{col_w - 1}.1f}%")
        print(f"{labels[i]:<{col_w}} " + " ".join(cells))

    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        pairwise_json = {}
        for i in range(M):
            for j in range(M):
                if i != j and N_mat[i, j] > 0:
                    pairwise_json[f"{labels[i]}__vs__{labels[j]}"] = {
                        "score": float(W_mat[i, j]),
                        "games": int(N_mat[i, j]),
                        "wr": float(W_mat[i, j] / N_mat[i, j]),
                        "bt_pred": float(1.0 / (1.0 + 10.0 ** ((elo[j] - elo[i]) / 400.0))),
                    }
        payload = {
            "preset": args.preset,
            "matchups": [m[0] for m in matchups],
            "games_per_pair": args.games,
            "greedy": bool(args.greedy),
            "anchor": labels[anchor_idx],
            "anchor_elo": float(args.anchor_elo),
            "prior": float(args.prior),
            "bootstrap": int(args.bootstrap),
            "bt_mae": bt_mae,
            "elapsed_sec": elapsed,
            "env_kw": env_kw,
            "leaderboard": leaderboard,
            "pairwise": pairwise_json,
        }
        out_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n")
        print(f"\nSaved JSON report -> {out_path}")


if __name__ == "__main__":
    main()

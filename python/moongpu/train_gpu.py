"""Zero-copy GPU self-play PPO trainer on GpuMoonEnv + PyTorch CUDA.

Uses `GpuMoonEnv.gpu_arrays()` (`__cuda_array_interface__` v3) so observations, masks, actions,
rewards and episode flags remain in GPU memory across rollout collection and PPO updates.
Checkpoints (`model.pt`) use `moonrl.policy.Policy` directly and can be evaluated on CPU `MoonEnv`.

Usage (on machine with PyTorch + CUDA, e.g. Colab or local CUDA venv):
    PYTHONPATH=python python python/moongpu/train_gpu.py --envs 4096 --matchup mixed --steps 50000000
"""

from __future__ import annotations

import argparse
import copy
import csv
import json
import math
import os
import random
import subprocess
import sys
import time
from collections import deque
from pathlib import Path

import numpy as np
import torch

_PY_DIR = str(Path(__file__).resolve().parents[1])
if _PY_DIR not in sys.path:
    sys.path.insert(0, _PY_DIR)

from moonrl.evaluate import evaluate  # noqa: E402
from moonrl.policy import Policy, load as load_policy, save as save_policy  # noqa: E402
from moongpu import GpuMoonEnv, STAT_NAMES  # noqa: E402

HERE = Path(__file__).resolve().parents[1]
WIN_MILESTONES = (0.1, 0.2, 0.3, 0.5, 0.8)


def args_parser():
    ap = argparse.ArgumentParser()
    a = ap.add_argument
    a("--name", default="gpu-ppo")
    a("--seed", type=int, default=1)
    a("--envs", type=int, default=2048)
    a("--rollout", type=int, default=64)
    a("--minibatch", type=int, default=32768)
    a("--epochs", type=int, default=3)
    a("--lr", type=float, default=3e-4)
    a("--anneal", type=int, default=1)
    a("--gamma", type=float, default=0.995)
    a("--lam", type=float, default=0.95)
    a("--clip", type=float, default=0.2)
    a("--ent", type=float, default=0.01)
    a("--vf", type=float, default=0.5)
    a("--max-grad", type=float, default=0.5)
    a("--norm-reward", type=int, default=1)
    a("--hidden", type=int, default=256)
    a("--layers", type=int, default=2)
    a("--frameskip", type=int, default=4)
    a("--reward", default="{}")
    a("--max-minutes", type=float, default=30.0)
    a("--matchup", default="mixed", choices=("mixed", "ash", "warden"))
    a("--steps", type=float, default=0, help="learner agent-step budget (0 = only --minutes)")
    a("--minutes", type=float, default=20.0, help="training wall-clock budget in minutes")
    a("--init", default="", help="initial model.pt checkpoint")
    a("--ref", default="", help="KL reference checkpoint (defaults to --init)")
    a("--kl-ref", type=float, default=0.0)
    a("--kl-end", type=float, default=-1.0, help="if >=0, linearly decay kl-ref toward kl-end over training")
    a("--step-penalty", type=float, default=0.0, help="per-step non-terminal reward offset (e.g. -0.0004)")
    a("--vf-warmup", type=int, default=0)
    a("--anchors", default="", help="comma-separated fixed anchor model.pt checkpoints for opponent pool")
    a("--pool-latest", type=float, default=0.5)
    a("--pool-hist", type=float, default=0.3)
    a("--pool-anchor", type=float, default=0.2)
    a("--snapshot-every", type=int, default=10, help="updates between saving historical opponent snapshots")
    a("--snapshot-keep", type=int, default=20, help="ring buffer size for historical opponent snapshots")
    a("--eval-hero", default="ash", choices=("ash", "warden"))
    a("--eval-games", type=int, default=100)
    a("--eval-every", type=float, default=0)
    a("--eval-every-games", type=int, default=64)
    a("--save-every", type=float, default=2e7)
    a("--window", type=int, default=200)
    a("--out", default=str(HERE / "runs"))
    a("--log", default=str(HERE / "experiments.jsonl"))
    a("--tag", default="")
    return ap


class GpuRewardScale:
    """Running discounted-return std normalization directly on CUDA tensors."""

    def __init__(self, n: int, gamma: float, device: torch.device):
        self.ret = torch.zeros(n, dtype=torch.float64, device=device)
        self.gamma = gamma
        self.count = 1e-4
        self.mean = 0.0
        self.var = 1.0

    def __call__(self, r: torch.Tensor, done: torch.Tensor) -> torch.Tensor:
        self.ret.mul_(self.gamma).add_(r.to(torch.float64))
        bm = float(self.ret.mean().item())
        bv = float(self.ret.var(unbiased=False).item())
        bc = self.ret.numel()
        d = bm - self.mean
        tot = self.count + bc
        self.mean += d * bc / tot
        self.var = (self.var * self.count + bv * bc + d * d * self.count * bc / tot) / tot
        self.count = tot
        self.ret[done] = 0.0
        return r / math.sqrt(self.var + 1e-8)


def _git_rev() -> str:
    try:
        return subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], cwd=HERE, text=True).strip()
    except Exception:
        return "?"


def _loadavg() -> float:
    return float(os.getloadavg()[0]) if hasattr(os, "getloadavg") else 0.0


def _nan_none(x: float, nd: int):
    return None if not math.isfinite(x) else round(x, nd)


def _make_policy_copy(src: Policy, device: torch.device) -> Policy:
    c = copy.deepcopy(src).to(device)
    c.eval()
    for p in c.parameters():
        p.requires_grad_(False)
    return c


def main(argv=None):
    cfg = args_parser().parse_args(argv)
    if not torch.cuda.is_available():
        raise RuntimeError("CUDA device is required for train_gpu.py")

    device = torch.device("cuda")
    torch.manual_seed(cfg.seed)
    np.random.seed(cfg.seed)
    random.seed(cfg.seed)

    run_id = time.strftime("%Y%m%d-%H%M%S") + f"-{cfg.name}-s{cfg.seed}"
    out = Path(cfg.out) / run_id
    out.mkdir(parents=True, exist_ok=True)
    gpu_name = torch.cuda.get_device_name(0)
    meta = {"id": run_id, "git": _git_rev(), "load": _loadavg(), "gpu": gpu_name, "config": vars(cfg)}
    (out / "config.json").write_text(json.dumps(meta, indent=1))

    agent_hero = "warden" if cfg.matchup == "warden" else "ash"
    foe_hero = "warden"
    matchup = "mixed" if cfg.matchup == "mixed" else "fixed"
    env = GpuMoonEnv(
        num_envs=cfg.envs,
        preset="selfplay",
        frameskip=cfg.frameskip,
        max_minutes=cfg.max_minutes,
        swap_sides=True,
        fog=True,
        reward=json.loads(cfg.reward),
        agent_hero=agent_hero,
        foe_hero=foe_hero,
        matchup=matchup,
        seed=cfg.seed,
    )
    env.reset(seed=cfg.seed)
    arr = env.gpu_arrays()

    obs_dev = torch.as_tensor(arr["observations"], device=device)
    mask_dev = torch.as_tensor(arr["action_masks"], device=device)
    act_dev = torch.as_tensor(arr["actions"], device=device)
    rew_dev = torch.as_tensor(arr["rewards"], device=device)
    term_dev = torch.as_tensor(arr["terminals"], device=device)
    trunc_dev = torch.as_tensor(arr["truncations"], device=device)
    stats_dev = torch.as_tensor(arr["stats"], device=device)

    E = cfg.envs
    N = env.num_agents  # 2 * E
    T = cfg.rollout
    obs_n = env.obs_size
    mask_n = mask_dev.shape[1]

    policy = Policy(obs_n, env.action_dims, cfg.hidden, cfg.layers).to(device)
    if cfg.init:
        ck = torch.load(cfg.init, map_location=device, weights_only=False)
        policy.load_state_dict(ck["state"])
    ref = None
    if cfg.init and cfg.kl_ref > 0.0:
        ref = load_policy(cfg.ref or cfg.init).to(device)
        ref.eval()
        for p in ref.parameters():
            p.requires_grad_(False)

    opt = torch.optim.Adam(policy.parameters(), lr=cfg.lr, eps=1e-5)
    scale = GpuRewardScale(N, cfg.gamma, device) if cfg.norm_reward else None

    anchors: list[Policy] = []
    if cfg.anchors:
        for tok in cfg.anchors.split(","):
            tok = tok.strip()
            if tok:
                anchors.append(load_policy(tok).to(device))
    snapshots: deque[dict] = deque(maxlen=cfg.snapshot_keep)
    snapshots.append({k: v.detach().cpu().clone() for k, v in policy.state_dict().items()})
    hist_policy = _make_policy_copy(policy, device)

    # Opponent mode per env for seat 1 (odd rows): 0=latest, 1=hist_snapshot, 2=anchor
    opp_mode = torch.zeros(E, dtype=torch.int64, device=device)

    def assign_opp_modes(env_mask: torch.Tensor):
        k = int(env_mask.sum().item())
        if k == 0:
            return
        p_latest = cfg.pool_latest
        p_hist = cfg.pool_hist if len(snapshots) > 0 else 0.0
        p_anc = cfg.pool_anchor if len(anchors) > 0 else 0.0
        tot = p_latest + p_hist + p_anc
        if tot <= 0.0:
            opp_mode[env_mask] = 0
            return
        u = torch.rand(k, device=device) * tot
        m = torch.zeros(k, dtype=torch.int64, device=device)
        m = torch.where(u >= p_latest, torch.ones_like(m), m)
        if p_anc > 0.0:
            m = torch.where(u >= (p_latest + p_hist), torch.full_like(m, 2), m)
        opp_mode[env_mask] = m

    assign_opp_modes(torch.ones(E, dtype=torch.bool, device=device))

    # Rollout buffers on GPU (store all N rows, filter by learn_mask during PPO update)
    b_obs = torch.zeros((T, N, obs_n), dtype=torch.float32, device=device)
    b_mask = torch.zeros((T, N, mask_n), dtype=torch.uint8, device=device)
    b_act = torch.zeros((T, N, 4), dtype=torch.int64, device=device)
    b_logp = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_val = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_rew = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_done = torch.zeros((T, N), dtype=torch.bool, device=device)
    b_learn = torch.zeros((T, N), dtype=torch.bool, device=device)

    window: deque[np.ndarray] = deque(maxlen=cfg.window)
    curve_f = open(out / "curve.csv", "w", newline="")
    curve = csv.writer(curve_f, lineterminator="\n")
    curve.writerow([
        "step", "seconds", "sps", "episodes", "ret", "win", "kills", "deaths", "cs", "gold",
        "minutes", "level", "pg_loss", "v_loss", "entropy", "type_entropy", "kl", "clipfrac", "lr", "eval_win",
    ])

    budget_steps = cfg.steps if cfg.steps > 0 else float("inf")
    budget_secs = cfg.minutes * 60.0 if cfg.minutes > 0 else float("inf")
    step, train_secs, episodes, updates = 0, 0.0, 0, 0
    best_score = (-1.0, -1e9, -1e9)
    milestones: dict[str, dict] = {}
    evals: list[dict] = []
    next_save = cfg.save_every if cfg.save_every > 0 else float("inf")
    next_eval = cfg.eval_every if cfg.eval_every > 0 else float("inf")

    def mark(ev: dict):
        nonlocal best_score
        for m in WIN_MILESTONES:
            if str(m) not in milestones and ev["win_rate"] >= m:
                milestones[str(m)] = {"step": ev["step"], "seconds": ev["seconds"]}
        st = ev["stats"]
        sc = (float(ev["win_rate"]), float(st["kills"] - st["deaths"]), -float(st["minutes"]))
        if sc > best_score:
            best_score = sc
            save_policy(copy.deepcopy(policy).cpu().eval(), out / "best.pt", step=ev["step"], eval=ev)

    try:
        while True:
            t_start = time.perf_counter()
            frac = min(1.0, max(step / budget_steps, train_secs / budget_secs))
            lr = cfg.lr * (1.0 - frac) if cfg.anneal else cfg.lr
            for pg in opt.param_groups:
                pg["lr"] = lr

            # Refresh active historical snapshot & anchor once per rollout
            if len(snapshots) > 0:
                hist_policy.load_state_dict(random.choice(snapshots))
            active_anchor = random.choice(anchors) if anchors else None

            policy.eval()
            with torch.no_grad():
                for t in range(T):
                    b_obs[t].copy_(obs_dev)
                    b_mask[t].copy_(mask_dev)

                    # Rows belonging to latest policy: all even rows + odd rows with opp_mode == 0
                    learn_now = torch.ones(N, dtype=torch.bool, device=device)
                    learn_now[1::2] = (opp_mode == 0)
                    b_learn[t].copy_(learn_now)

                    a_all = torch.zeros((N, 4), dtype=torch.int64, device=device)
                    lp_all = torch.zeros(N, dtype=torch.float32, device=device)
                    v_all = torch.zeros(N, dtype=torch.float32, device=device)

                    if learn_now.any():
                        al, lpl, vl = policy.act(obs_dev[learn_now], mask_dev[learn_now])
                        a_all[learn_now], lp_all[learn_now], v_all[learn_now] = al, lpl, vl

                    hist_mask = torch.zeros(N, dtype=torch.bool, device=device)
                    hist_mask[1::2] = (opp_mode == 1)
                    if hist_mask.any():
                        ah, _, _ = hist_policy.act(obs_dev[hist_mask], mask_dev[hist_mask])
                        a_all[hist_mask] = ah

                    if active_anchor is not None:
                        anc_mask = torch.zeros(N, dtype=torch.bool, device=device)
                        anc_mask[1::2] = (opp_mode == 2)
                        if anc_mask.any():
                            aa, _, _ = active_anchor.act(obs_dev[anc_mask], mask_dev[anc_mask])
                            a_all[anc_mask] = aa

                    b_act[t].copy_(a_all)
                    b_logp[t].copy_(lp_all)
                    b_val[t].copy_(v_all)
                    act_dev.copy_(a_all.to(torch.int32))
                    torch.cuda.current_stream().synchronize()
                    env.step_device()
                    env.sync()

                    done_now = (term_dev != 0) | (trunc_dev != 0)
                    if cfg.step_penalty != 0.0:
                        b_rew[t].copy_(torch.where(done_now, rew_dev, rew_dev + cfg.step_penalty))
                    else:
                        b_rew[t].copy_(rew_dev)
                    b_done[t].copy_(done_now)
                    if done_now[0::2].any():
                        done_e = done_now[0::2]
                        episodes += int(done_e.sum().item())
                        done_stats = stats_dev[0::2][done_e].detach().cpu().numpy()
                        for row in done_stats:
                            window.append(row)
                        assign_opp_modes(done_e)

                _, _, _, _, _, nxt_v, _ = policy._heads(obs_dev, mask_dev)
            t_roll = time.perf_counter() - t_start

            learner_steps_now = int(b_learn.sum().item())
            step += learner_steps_now

            # Reward scaling & GAE on GPU
            r_scaled = b_rew.clone()
            if scale is not None:
                for t in range(T):
                    r_scaled[t] = scale(r_scaled[t], b_done[t])
            adv = torch.zeros((T, N), dtype=torch.float32, device=device)
            last = torch.zeros(N, dtype=torch.float32, device=device)
            for t in reversed(range(T)):
                nv = nxt_v if t == T - 1 else b_val[t + 1]
                nonterm = (~b_done[t]).to(torch.float32)
                delta = r_scaled[t] + cfg.gamma * nv * nonterm - b_val[t]
                last = delta + cfg.gamma * cfg.lam * nonterm * last
                adv[t] = last
            ret = adv + b_val

            # Zero-copy flat views; index only learner trajectories per minibatch
            l_idx = torch.nonzero(b_learn.reshape(-1), as_tuple=False).squeeze(1)
            flat_obs = b_obs.reshape(T * N, obs_n)
            flat_mask = b_mask.reshape(T * N, mask_n)
            flat_act = b_act.reshape(T * N, 4)
            flat_logp = b_logp.reshape(-1)
            flat_adv = adv.reshape(-1)
            flat_ret = ret.reshape(-1)

            kl_coef = cfg.kl_ref if cfg.kl_end < 0.0 else (cfg.kl_ref + (cfg.kl_end - cfg.kl_ref) * frac)
            policy.train()
            m_tot = l_idx.shape[0]
            stats_list = []
            t_upd0 = time.perf_counter()
            for _ in range(cfg.epochs):
                perm = torch.randperm(m_tot, device=device)
                for i in range(0, m_tot, cfg.minibatch):
                    idx = l_idx[perm[i : i + cfg.minibatch]]
                    mb_obs, mb_mask, mb_act = flat_obs[idx], flat_mask[idx], flat_act[idx]
                    if updates < cfg.vf_warmup:
                        with torch.no_grad():
                            h_det = policy.trunk(mb_obs)
                            lp, ent, _, tent = policy.evaluate(mb_obs, mb_mask, mb_act)
                        value = policy.v(h_det).squeeze(1)
                        v_loss = 0.5 * (value - flat_ret[idx]).square().mean()
                        loss = cfg.vf * v_loss
                        pg_loss = torch.zeros((), device=device)
                        ratio = torch.ones_like(lp)
                    else:
                        lp, ent, value, tent = policy.evaluate(mb_obs, mb_mask, mb_act)
                        ratio = (lp - flat_logp[idx]).exp()
                        ad = flat_adv[idx]
                        ad = (ad - ad.mean()) / (ad.std() + 1e-8)
                        pg_loss = torch.max(-ad * ratio, -ad * ratio.clamp(1.0 - cfg.clip, 1.0 + cfg.clip)).mean()
                        v_loss = 0.5 * (value - flat_ret[idx]).square().mean()
                        loss = pg_loss + cfg.vf * v_loss - cfg.ent * ent.mean()
                        if ref is not None and kl_coef > 0.0:
                            with torch.no_grad():
                                lr_ref, _, _, _ = ref.evaluate(mb_obs, mb_mask, mb_act)
                            d = lr_ref.clamp_min(-30.0) - lp
                            loss = loss + kl_coef * ((d.exp() - 1.0) - d).mean()
                    opt.zero_grad()
                    loss.backward()
                    torch.nn.utils.clip_grad_norm_(policy.parameters(), cfg.max_grad)
                    opt.step()
                    with torch.no_grad():
                        lr_ = lp - flat_logp[idx]
                        kl = ((ratio - 1.0) - lr_).mean()
                        cf = ((ratio - 1.0).abs() > cfg.clip).float().mean()
                    stats_list.append([pg_loss.item(), v_loss.item(), ent.mean().item(), tent.mean().item(), kl.item(), cf.item()])
            t_upd = time.perf_counter() - t_upd0

            updates += 1
            if updates % cfg.snapshot_every == 0:
                snapshots.append({k: v.detach().cpu().clone() for k, v in policy.state_dict().items()})
            train_secs += time.perf_counter() - t_start
            pg_l, v_l, ent_m, tent_m, kl_m, cf_m = np.mean(stats_list, axis=0)

            ws = {k: float(x) for k, x in zip(STAT_NAMES, np.mean(window, 0))} if window else {k: float("nan") for k in STAT_NAMES}
            eval_win = ""
            if step >= next_eval:
                cpu_pol = copy.deepcopy(policy).cpu().eval()
                ev = evaluate(cpu_pol, "1v1", cfg.eval_every_games, frameskip=cfg.frameskip, agent_hero=cfg.eval_hero)
                ev.update(step=step, seconds=round(train_secs, 1))
                evals.append(ev)
                eval_win = round(ev["win_rate"], 4)
                mark(ev)
                st_ev = ev["stats"]
                print(
                    f"[EVAL] step={step} win={eval_win:.3f} k/d={st_ev['kills']:.2f}/{st_ev['deaths']:.2f} "
                    f"cs={st_ev['cs']:.1f} min={st_ev['minutes']:.1f} forfeit={st_ev['forfeit']:.3f}",
                    flush=True,
                )
                next_eval += cfg.eval_every
            if cfg.save_every and step >= next_save:
                save_policy(copy.deepcopy(policy).cpu().eval(), out / "model.pt", step=step)
                next_save += cfg.save_every

            curve.writerow([
                step, round(train_secs, 2), round(step / max(train_secs, 1e-6)), episodes,
                round(ws["return"], 3), round(ws["win"], 4), round(ws["kills"], 3), round(ws["deaths"], 3),
                round(ws["cs"], 2), round(ws["gold"], 1), round(ws["minutes"], 2), round(ws["level"], 2),
                round(pg_l, 5), round(v_l, 5), round(ent_m, 4), round(tent_m, 4), round(kl_m, 5), round(cf_m, 4),
                lr, eval_win,
            ])
            curve_f.flush()
            vram_mb = torch.cuda.max_memory_allocated(device) / (1024 * 1024)
            print(
                f"{step:>10d} {train_secs:7.1f}s {step / max(train_secs, 1e-6):7.0f}sps ep {episodes:6d} "
                f"ret {ws['return']:7.2f} win {ws['win']:.3f} k/d {ws['kills']:.2f}/{ws['deaths']:.2f} cs {ws['cs']:5.1f} | "
                f"vl {v_l:.3f} H {ent_m:.2f} kl {kl_m:.4f} (r={t_roll:.2f}s u={t_upd:.2f}s {vram_mb:.0f}MB) {eval_win}",
                flush=True,
            )

            if step >= budget_steps or train_secs >= budget_secs:
                break

        save_policy(copy.deepcopy(policy).cpu().eval(), out / "model.pt", step=step)
        final = None
        if cfg.eval_games > 0:
            cpu_pol = copy.deepcopy(policy).cpu().eval()
            final = evaluate(cpu_pol, "1v1", cfg.eval_games, frameskip=cfg.frameskip, agent_hero=cfg.eval_hero)
            final.update(step=step, seconds=round(train_secs, 1))
            evals.append(final)
            mark(final)
        (out / "eval.json").write_text(json.dumps(evals, indent=1))
        row = {
            "id": run_id,
            "git": meta["git"],
            "load": meta["load"],
            "sim": "gpu",
            "gpu": gpu_name,
            "preset": f"gpu-{cfg.matchup}",
            "seed": cfg.seed,
            "tag": cfg.tag,
            "steps": step,
            "train_seconds": round(train_secs, 1),
            "sps": round(step / max(train_secs, 1e-6)),
            "episodes": episodes,
            "train_win": _nan_none(ws["win"], 4),
            "train_return": _nan_none(ws["return"], 3),
            "eval_win": round(final["win_rate"], 4) if final else None,
            "eval_games": cfg.eval_games,
            "eval_stats": {k: round(v, 3) for k, v in final["stats"].items()} if final else None,
            "milestones": milestones,
        }
        with open(cfg.log, "a", encoding="utf-8") as f:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")
        print(json.dumps(row, ensure_ascii=False))
    finally:
        curve_f.close()
        env.close()


if __name__ == "__main__":
    main()

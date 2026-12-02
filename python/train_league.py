"""Hybrid League Self-Play PPO on exact MoonEnv (bot + 1v1 selfplay) + CUDA policy/update.

Runs native MoonEnv pools (bot warden 1v1 + 1v1 mirror selfplay with latest/snapshot/anchor)
in parallel across CPU cores while keeping rollout buffers, GAE, and PPO updates on CUDA.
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

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl import MoonEnv  # noqa: E402
from moonrl.evaluate import evaluate  # noqa: E402
from moonrl.policy import Policy, load as load_policy, save  # noqa: E402

HERE = Path(__file__).resolve().parent
WIN_MILESTONES = (0.1, 0.2, 0.3, 0.5, 0.8, 0.9)


def args_parser():
    ap = argparse.ArgumentParser()
    a = ap.add_argument
    a("--name", default="league")
    a("--tag", default="league")
    a("--seed", type=int, default=1)
    a("--bot-envs", type=int, default=160)
    a("--sp-envs", type=int, default=64)
    a("--sp-foe-hero", default="ash", choices=("ash", "warden"))
    a("--threads", type=int, default=0, help="total native threads (0 = os.cpu_count())")
    a("--rollout", type=int, default=128)
    a("--minibatch", type=int, default=4096)
    a("--epochs", type=int, default=3)
    a("--lr", type=float, default=2e-4)
    a("--lr-end", type=float, default=8e-5)
    a("--gamma", type=float, default=0.995)
    a("--lam", type=float, default=0.95)
    a("--clip", type=float, default=0.2)
    a("--ent", type=float, default=0.002)
    a("--ent-end", type=float, default=-1.0)
    a("--vf", type=float, default=0.5)
    a("--max-grad", type=float, default=0.5)
    a("--norm-reward", type=int, default=1)
    a("--hidden", type=int, default=256)
    a("--layers", type=int, default=2)
    a("--frameskip", type=int, default=4)
    a("--max-minutes", type=float, default=30.0)
    a("--foe-power", type=float, default=1.0)
    a("--reward", default="{}")
    a("--step-penalty", type=float, default=0.0)
    a("--init", default="")
    a("--ref", default="")
    a("--kl-ref", type=float, default=0.0)
    a("--kl-end", type=float, default=-1.0)
    a("--vf-warmup", type=int, default=0)
    a("--skill-bias-lift", default="", help="comma-separated 12 floats added to pi.bias[:12] after --init")
    a("--pool-latest", type=float, default=0.5)
    a("--pool-hist", type=float, default=0.5)
    a("--pool-anchor", type=float, default=0.0)
    a("--anchors", default="")
    a("--snapshot-every", type=int, default=25)
    a("--snapshot-keep", type=int, default=32)
    a("--steps", type=float, default=0)
    a("--minutes", type=float, default=12.0)
    a("--save-every", type=float, default=5e6)
    a("--eval-every", type=float, default=1e7)
    a("--eval-every-games", type=int, default=50)
    a("--eval-games", type=int, default=100)
    a("--eval-greedy", type=int, default=0)
    a("--window", type=int, default=200)
    a("--torch-threads", type=int, default=1)
    a("--device", default="auto", choices=("auto", "cpu", "cuda"))
    a("--out", default=str(HERE / "runs"))
    a("--log", default=str(HERE / "experiments.jsonl"))
    return ap


class GpuRewardScale:
    """Running std of discounted return on device (CleanRL NormalizeReward)."""

    def __init__(self, n: int, gamma: float, device: torch.device):
        self.ret = torch.zeros(n, dtype=torch.float64, device=device)
        self.gamma = float(gamma)
        self.count, self.mean, self.var = 1e-4, 0.0, 1.0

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


def eval_score(ev: dict):
    """Score checkpoint balancing winrate, kill differential, anti-stall speed, and zero forfeits."""
    st = ev["stats"]
    wr = float(ev["win_rate"])
    kd = float(st["kills"] - st["deaths"])
    mins = float(st["minutes"])
    forf = float(st.get("forfeit", 0.0))
    if forf > 0.035:
        return (-1, -forf, wr, kd)
    if wr >= 0.85:
        return (1, kd + 15.0 * min(wr, 0.96) - 0.25 * max(0.0, mins - 18.0), wr, -mins)
    return (0, wr, kd, -mins)


def _sp_seats(foe_hero: str) -> list[dict]:
    seats = [{"control": "none", "hero": "warden"} for _ in range(10)]
    seats[0] = {"control": "agent", "hero": "ash"}
    seats[5] = {"control": "agent", "hero": foe_hero}
    return seats


def _split_threads(tot_t: int, bot_envs: int, sp_envs: int) -> tuple[int, int]:
    if bot_envs > 0 and sp_envs > 0:
        bot_t = max(1, round(tot_t * bot_envs / (bot_envs + sp_envs)))
        if tot_t >= 2 and bot_t >= tot_t:
            bot_t = tot_t - 1
        sp_t = max(1, tot_t - bot_t)
        return bot_t, sp_t
    return max(1, tot_t), max(1, tot_t)


def main(argv=None):
    cfg = args_parser().parse_args(argv)
    if cfg.bot_envs <= 0 and cfg.sp_envs <= 0:
        raise ValueError("at least one of --bot-envs or --sp-envs must be > 0")

    torch.manual_seed(cfg.seed)
    np.random.seed(cfg.seed)
    random.seed(cfg.seed)
    torch.set_num_threads(cfg.torch_threads)
    device = torch.device("cuda" if (cfg.device == "cuda" or (cfg.device == "auto" and torch.cuda.is_available())) else "cpu")

    run_id = time.strftime("%Y%m%d-%H%M%S") + f"-{cfg.name}-s{cfg.seed}"
    out = Path(cfg.out) / run_id
    out.mkdir(parents=True, exist_ok=True)
    gpu_name = torch.cuda.get_device_name(0) if device.type == "cuda" else "cpu"
    meta = {"id": run_id, "git": _git_rev(), "load": _loadavg(), "gpu": gpu_name, "config": vars(cfg)}
    (out / "config.json").write_text(json.dumps(meta, indent=1))

    tot_t = cfg.threads if cfg.threads > 0 else (os.cpu_count() or 8)
    bot_t, sp_t = _split_threads(tot_t, cfg.bot_envs, cfg.sp_envs)
    rew_dict = json.loads(cfg.reward)

    bot_env = (
        MoonEnv(
            num_envs=cfg.bot_envs,
            preset="1v1",
            agent_hero="ash",
            threads=bot_t,
            frameskip=cfg.frameskip,
            max_minutes=cfg.max_minutes,
            foe_power=cfg.foe_power,
            swap_sides=True,
            fog=True,
            reward=rew_dict,
            seed=cfg.seed * 1000 + 1,
        )
        if cfg.bot_envs > 0
        else None
    )
    sp_env = (
        MoonEnv(
            num_envs=cfg.sp_envs,
            seats=_sp_seats(cfg.sp_foe_hero),
            leash=1500.0,
            waves=0b010,
            swap_sides=True,
            fog=True,
            frameskip=cfg.frameskip,
            max_minutes=cfg.max_minutes,
            reward=rew_dict,
            threads=sp_t,
            seed=cfg.seed * 1000 + 2,
        )
        if cfg.sp_envs > 0
        else None
    )

    if bot_env is not None:
        bot_env.reset(seed=cfg.seed * 1000 + 1)
    if sp_env is not None:
        sp_env.reset(seed=cfg.seed * 1000 + 2)

    ref_env = bot_env if bot_env is not None else sp_env
    assert ref_env is not None
    n_bot = bot_env.num_agents if bot_env is not None else 0
    n_sp = sp_env.num_agents if sp_env is not None else 0
    N = n_bot + n_sp
    T = cfg.rollout
    obs_n = ref_env.obs_size
    mask_n = ref_env.action_masks.shape[1]
    stat_names = list(ref_env.stat_names)

    policy = Policy(obs_n, ref_env.action_dims, cfg.hidden, cfg.layers).to(device)
    if cfg.init:
        ck = torch.load(cfg.init, map_location=device, weights_only=False)
        policy.load_state_dict(ck["state"])
    if cfg.skill_bias_lift:
        lifts = [float(x) for x in cfg.skill_bias_lift.split(",")]
        if len(lifts) != 12:
            raise ValueError(f"--skill-bias-lift needs 12 values, got {len(lifts)}")
        with torch.no_grad():
            policy.pi.bias[:12].add_(torch.tensor(lifts, dtype=policy.pi.bias.dtype, device=device))
    ref = None
    if cfg.init and (cfg.kl_ref > 0.0 or cfg.kl_end > 0.0):
        if cfg.ref:
            ref = load_policy(cfg.ref).to(device)
            ref.eval()
            for p in ref.parameters():
                p.requires_grad_(False)
        else:
            ref = _make_policy_copy(policy, device)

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

    sp_e = cfg.sp_envs
    opp_mode = torch.zeros(sp_e, dtype=torch.int64, device=device)

    def assign_opp_modes(env_mask: torch.Tensor):
        if sp_e == 0:
            return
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

    if sp_e > 0:
        assign_opp_modes(torch.ones(sp_e, dtype=torch.bool, device=device))

    b_obs = torch.zeros((T, N, obs_n), dtype=torch.float32, device=device)
    b_mask = torch.zeros((T, N, mask_n), dtype=torch.uint8, device=device)
    b_act = torch.zeros((T, N, 4), dtype=torch.int64, device=device)
    b_logp = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_val = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_rew = torch.zeros((T, N), dtype=torch.float32, device=device)
    b_done = torch.zeros((T, N), dtype=torch.bool, device=device)
    b_learn = torch.zeros((T, N), dtype=torch.bool, device=device)

    obs_cur = torch.zeros((N, obs_n), dtype=torch.float32, device=device)
    mask_cur = torch.zeros((N, mask_n), dtype=torch.uint8, device=device)
    rew_cur = torch.zeros(N, dtype=torch.float32, device=device)
    done_cur = torch.zeros(N, dtype=torch.bool, device=device)

    def _sync_obs_from_envs():
        if bot_env is not None:
            obs_cur[:n_bot].copy_(torch.from_numpy(bot_env.observations), non_blocking=True)
            mask_cur[:n_bot].copy_(torch.from_numpy(bot_env.action_masks), non_blocking=True)
        if sp_env is not None:
            obs_cur[n_bot:].copy_(torch.from_numpy(sp_env.observations), non_blocking=True)
            mask_cur[n_bot:].copy_(torch.from_numpy(sp_env.action_masks), non_blocking=True)

    _sync_obs_from_envs()

    bot_window: deque[np.ndarray] = deque(maxlen=cfg.window)
    sp_window: deque[np.ndarray] = deque(maxlen=cfg.window)
    curve_f = open(out / "curve.csv", "w", newline="")
    curve = csv.writer(curve_f, lineterminator="\n")
    curve.writerow([
        "step", "seconds", "sps", "bot_ep", "sp_ep", "bot_ret", "bot_win", "bot_kills", "bot_deaths", "bot_cs",
        "bot_min", "sp_win", "sp_kills", "sp_deaths", "sp_cs", "pg_loss", "v_loss", "entropy", "type_entropy",
        "kl", "kl_coef", "clipfrac", "lr", "eval_win",
    ])

    budget_steps = cfg.steps if cfg.steps > 0 else float("inf")
    budget_secs = cfg.minutes * 60.0 if cfg.minutes > 0 else float("inf")
    step, train_secs, bot_episodes, sp_episodes, updates = 0, 0.0, 0, 0, 0
    best_sc = (-2, -1e9, -1e9, -1e9)
    milestones: dict[str, dict] = {}
    evals: list[dict] = []
    next_save = cfg.save_every if cfg.save_every > 0 else float("inf")
    next_eval = cfg.eval_every if cfg.eval_every > 0 else float("inf")

    def mark(ev: dict):
        nonlocal best_sc
        for m in WIN_MILESTONES:
            if str(m) not in milestones and ev["win_rate"] >= m:
                milestones[str(m)] = {"step": ev["step"], "seconds": ev["seconds"]}
        sc = eval_score(ev)
        if sc > best_sc:
            best_sc = sc
            save(copy.deepcopy(policy).cpu().eval(), out / "best.pt", step=ev["step"], eval=ev)

    try:
        while True:
            t_start = time.perf_counter()
            frac = min(1.0, max(step / budget_steps, train_secs / budget_secs))
            lr = (cfg.lr + (cfg.lr_end - cfg.lr) * frac) if cfg.lr_end >= 0.0 else cfg.lr
            for pg in opt.param_groups:
                pg["lr"] = lr
            kl_coef = cfg.kl_ref if cfg.kl_end < 0.0 else (cfg.kl_ref + (cfg.kl_end - cfg.kl_ref) * frac)
            ent_coef = cfg.ent if cfg.ent_end < 0.0 else (cfg.ent + (cfg.ent_end - cfg.ent) * frac)

            if len(snapshots) > 0:
                hist_policy.load_state_dict(random.choice(snapshots))
            active_anchor = random.choice(anchors) if anchors else None

            policy.eval()
            with torch.no_grad():
                for t in range(T):
                    b_obs[t].copy_(obs_cur)
                    b_mask[t].copy_(mask_cur)

                    learn_now = torch.ones(N, dtype=torch.bool, device=device)
                    if n_sp > 0:
                        learn_now[n_bot + 1 :: 2] = (opp_mode == 0)
                    b_learn[t].copy_(learn_now)

                    a_all = torch.zeros((N, 4), dtype=torch.int64, device=device)
                    lp_all = torch.zeros(N, dtype=torch.float32, device=device)
                    v_all = torch.zeros(N, dtype=torch.float32, device=device)

                    if learn_now.any():
                        al, lpl, vl = policy.act(obs_cur[learn_now], mask_cur[learn_now])
                        a_all[learn_now], lp_all[learn_now], v_all[learn_now] = al, lpl, vl

                    if n_sp > 0:
                        hist_mask = torch.zeros(N, dtype=torch.bool, device=device)
                        hist_mask[n_bot + 1 :: 2] = (opp_mode == 1)
                        if hist_mask.any():
                            ah, _, _ = hist_policy.act(obs_cur[hist_mask], mask_cur[hist_mask])
                            a_all[hist_mask] = ah

                        if active_anchor is not None:
                            anc_mask = torch.zeros(N, dtype=torch.bool, device=device)
                            anc_mask[n_bot + 1 :: 2] = (opp_mode == 2)
                            if anc_mask.any():
                                aa, _, _ = active_anchor.act(obs_cur[anc_mask], mask_cur[anc_mask])
                                a_all[anc_mask] = aa

                    b_act[t].copy_(a_all)
                    b_logp[t].copy_(lp_all)
                    b_val[t].copy_(v_all)

                    a_np = a_all.to(torch.int32).cpu().numpy()
                    if bot_env is not None:
                        bot_env.send(a_np[:n_bot])
                    if sp_env is not None:
                        sp_env.send(a_np[n_bot:])

                    if bot_env is not None:
                        _, r_b, term_b, trunc_b, info_b = bot_env.recv()
                        d_b = term_b | trunc_b
                        if cfg.step_penalty != 0.0:
                            r_b = np.where(d_b, r_b, r_b + cfg.step_penalty)
                        rew_cur[:n_bot].copy_(torch.from_numpy(r_b), non_blocking=True)
                        done_cur[:n_bot].copy_(torch.from_numpy(d_b), non_blocking=True)
                        if info_b:
                            for row in bot_env.stats[info_b["episode_rows"]]:
                                bot_window.append(row.copy())
                            bot_episodes += info_b["episodes"]

                    if sp_env is not None:
                        _, r_s, term_s, trunc_s, info_s = sp_env.recv()
                        d_s = term_s | trunc_s
                        if cfg.step_penalty != 0.0:
                            r_s = np.where(d_s, r_s, r_s + cfg.step_penalty)
                        rew_cur[n_bot:].copy_(torch.from_numpy(r_s), non_blocking=True)
                        done_cur[n_bot:].copy_(torch.from_numpy(d_s), non_blocking=True)
                        if info_s:
                            er = info_s["episode_rows"]
                            even_rows = er[(er % 2) == 0]
                            for row in sp_env.stats[even_rows]:
                                sp_window.append(row.copy())
                            sp_episodes += len(even_rows)
                            done_e = torch.from_numpy(d_s[0::2]).to(device)
                            assign_opp_modes(done_e)

                    b_rew[t].copy_(rew_cur)
                    b_done[t].copy_(done_cur)
                    _sync_obs_from_envs()

                _, _, _, _, _, nxt_v, _ = policy._heads(obs_cur, mask_cur)
            t_roll = time.perf_counter() - t_start

            learner_steps_now = int(b_learn.sum().item())
            step += learner_steps_now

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

            l_idx = torch.nonzero(b_learn.reshape(-1), as_tuple=False).squeeze(1)
            flat_obs = b_obs.reshape(T * N, obs_n)
            flat_mask = b_mask.reshape(T * N, mask_n)
            flat_act = b_act.reshape(T * N, 4)
            flat_logp = b_logp.reshape(-1)
            flat_adv = adv.reshape(-1)
            flat_ret = ret.reshape(-1)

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
                        loss = pg_loss + cfg.vf * v_loss - ent_coef * ent.mean()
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

            bw = {k: float(x) for k, x in zip(stat_names, np.mean(bot_window, 0))} if bot_window else {k: float("nan") for k in stat_names}
            sw = {k: float(x) for k, x in zip(stat_names, np.mean(sp_window, 0))} if sp_window else {k: float("nan") for k in stat_names}
            eval_win = ""

            if step >= next_save:
                save(copy.deepcopy(policy).cpu().eval(), out / f"step_{step}.pt", step=step)
                next_save += cfg.save_every

            if step >= next_eval:
                policy.eval()
                ev = evaluate(policy, preset="1v1", games=cfg.eval_every_games, agent_hero="ash", frameskip=cfg.frameskip, max_minutes=cfg.max_minutes)
                ev["step"], ev["seconds"] = step, round(train_secs, 1)
                evals.append(ev)
                mark(ev)
                eval_win = f"{ev['win_rate']:.3f}"
                est = ev["stats"]
                print(
                    f"[EVAL] step={step} win={ev['win_rate']:.3f} k/d={est['kills']:.2f}/{est['deaths']:.2f} "
                    f"cs={est['cs']:.1f} min={est['minutes']:.1f} forfeit={est['forfeit']:.3f}",
                    flush=True,
                )
                next_eval += cfg.eval_every

            sps = step / max(train_secs, 1e-6)
            curve.writerow([
                step, f"{train_secs:.1f}", f"{sps:.0f}", bot_episodes, sp_episodes,
                f"{bw['return']:.3f}", f"{bw['win']:.4f}", f"{bw['kills']:.2f}", f"{bw['deaths']:.2f}", f"{bw['cs']:.1f}", f"{bw['minutes']:.1f}",
                f"{sw['win']:.4f}", f"{sw['kills']:.2f}", f"{sw['deaths']:.2f}", f"{sw['cs']:.1f}",
                f"{pg_l:.4f}", f"{v_l:.4f}", f"{ent_m:.3f}", f"{tent_m:.3f}", f"{kl_m:.5f}", f"{kl_coef:.4f}", f"{cf_m:.4f}", f"{lr:.2e}", eval_win,
            ])
            curve_f.flush()

            print(
                f"{step:10d} {train_secs:6.1f}s {sps:7.0f}sps "
                f"bot({bot_episodes:4d} w={bw['win']:.3f} kd={bw['kills']:.2f}/{bw['deaths']:.2f} cs={bw['cs']:4.1f} m={bw['minutes']:4.1f}) "
                f"sp({sp_episodes:4d} w={sw['win']:.3f} kd={sw['kills']:.2f}/{sw['deaths']:.2f} cs={sw['cs']:4.1f}) | "
                f"vl={v_l:.3f} H={ent_m:.2f} kl={kl_m:.4f} klc={kl_coef:.3f} lr={lr:.1e} (r={t_roll:.2f}s u={t_upd:.2f}s) {eval_win}",
                flush=True,
            )

            if not np.isfinite(v_l) or v_l > 5000.0:
                print(f"stopping: v_loss={v_l:.4f}", flush=True)
                break
            if step >= budget_steps or train_secs >= budget_secs:
                break
    finally:
        if bot_env is not None:
            bot_env.close()
        if sp_env is not None:
            sp_env.close()
        curve_f.close()

    cpu_pol = copy.deepcopy(policy).cpu().eval()
    save(cpu_pol, out / "model.pt", step=step)

    final_ev = None
    if cfg.eval_games > 0:
        final_ev = evaluate(
            cpu_pol,
            preset="1v1",
            games=cfg.eval_games,
            greedy=bool(cfg.eval_greedy),
            agent_hero="ash",
            frameskip=cfg.frameskip,
            max_minutes=30.0,
        )
        final_ev["step"], final_ev["seconds"] = step, round(train_secs, 1)
        evals.append(final_ev)
        mark(final_ev)
    (out / "eval.json").write_text(json.dumps(evals, indent=1))

    bw_fin = {k: float(x) for k, x in zip(stat_names, np.mean(bot_window, 0))} if bot_window else {}
    summary = {
        "id": run_id,
        "git": _git_rev(),
        "load": _loadavg(),
        "sim": "moonenv+cuda",
        "gpu": gpu_name,
        "preset": f"league-bot{cfg.bot_envs}-sp{cfg.sp_envs}",
        "seed": cfg.seed,
        "tag": cfg.tag,
        "steps": step,
        "train_seconds": round(train_secs, 1),
        "sps": round(step / max(train_secs, 1e-6)),
        "episodes": bot_episodes + sp_episodes,
        "bot_episodes": bot_episodes,
        "sp_episodes": sp_episodes,
        "train_win": _nan_none(bw_fin.get("win", float("nan")), 4),
        "train_return": _nan_none(bw_fin.get("return", float("nan")), 3),
        "eval_win": round(final_ev["win_rate"], 4) if final_ev else None,
        "eval_games": cfg.eval_games if final_ev else 0,
        "eval_stats": {k: round(v, 3) for k, v in final_ev["stats"].items()} if final_ev else None,
        "milestones": milestones,
    }
    with open(cfg.log, "a") as f:
        f.write(json.dumps(summary) + "\n")
    print(json.dumps(summary), flush=True)


if __name__ == "__main__":
    main()

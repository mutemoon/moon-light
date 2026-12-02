"""PPO for 隙 on MoonEnv. One run = one row in experiments.jsonl + runs/<id>/{config.json,curve.csv,eval.json,model.pt}.

    python/.venv/bin/python python/train_ppo.py --preset 1v1 --minutes 10 --seed 1
    lockf /tmp/moba-bench.lock <the above>      # when timing matters (docs/rl.md)

Rollouts overlap: the batch is two MoonEnv halves; the policy acts on one half while the other steps natively.
Stops early on: entropy collapse, value-loss blow-up / NaN, no gain in rolling return for --patience-steps.
"""

from __future__ import annotations

import argparse
import copy
import csv
import json
import math
import os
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
from moonrl.policy import Policy, save  # noqa: E402

HERE = Path(__file__).resolve().parent
WIN_MILESTONES = (0.1, 0.2, 0.3, 0.5, 0.8)


def args_parser():
    ap = argparse.ArgumentParser()
    a = ap.add_argument
    a("--name", default="ppo")
    a("--preset", default="1v1")
    a("--seed", type=int, default=1)
    a("--steps", type=float, default=0, help="agent-step budget (0 = only --minutes)")
    a("--minutes", type=float, default=10, help="training wall-clock budget, excluding evaluation")
    a("--envs", type=int, default=64)
    a("--threads", type=int, default=0, help="native threads per half (0 = one per core)")
    a("--rollout", type=int, default=128)
    a("--minibatch", type=int, default=2048)
    a("--epochs", type=int, default=3)
    a("--lr", type=float, default=3e-4)
    a("--anneal", type=int, default=1, help="linear lr decay over the budget")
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
    a("--reward", default="{}", help='JSON reward weights over the env defaults, e.g. {"gold":0.01}')
    a("--max-minutes", type=float, default=30, help="training matches truncate here (evaluation always 30)")
    a("--foe-power", type=float, default=1.0, help="curriculum: share of enemy-hero damage the agent keeps (evaluation always 1)")
    a("--agent-hero", default="ash", help="ash (隙) or warden (磐: the mirror match, a sanity check)")
    a("--ref", default="", help="reference policy for --kl-ref (default: --init)")
    a("--kl-ref", type=float, default=0, help="KL penalty toward the --init policy (keeps what cloning taught)")
    a("--save-every", type=float, default=2e6, help="checkpoint every N agent steps (0 = only at the end)")
    a("--vf-warmup", type=int, default=0, help="first N updates train only the value head (after --init)")
    a("--init", default="", help="start from these weights (model.pt), fresh optimizer and counters")
    a("--torch-threads", type=int, default=1)
    a("--eval-games", type=int, default=50, help="final fixed-seed evaluation (0 = skip; 200 for a result, 50 to screen)")
    a("--eval-every", type=float, default=0, help="also evaluate every N agent steps")
    a("--eval-every-games", type=int, default=64)
    a("--min-type-entropy", type=float, default=0.05)
    a("--patience-steps", type=float, default=0, help="stop if rolling return has not improved for this many steps (0 = off)")
    a("--window", type=int, default=100, help="episodes in the rolling training stats")
    a("--out", default=str(HERE / "runs"))
    a("--log", default=str(HERE / "experiments.jsonl"))
    a("--tag", default="")
    a("--resume", default="", help="run dir to continue (weights, optimizer, counters; fresh matches)")
    a("--stop-at", type=float, default=0, help="pause at this many agent steps (stop = 'rung'); resume later")
    a("--device", default="auto", choices=("auto", "cpu", "cuda"))
    a("--step-penalty", type=float, default=0.0)
    a("--kl-end", type=float, default=-1.0)
    return ap


class RewardScale:
    """Divide rewards by the running std of the discounted return (CleanRL NormalizeReward)."""

    def __init__(self, n, gamma):
        self.ret = np.zeros(n, np.float64)
        self.gamma = gamma
        self.count, self.mean, self.var = 1e-4, 0.0, 1.0

    def __call__(self, r, done):
        self.ret = self.ret * self.gamma + r
        b = self.ret
        bm, bv, bc = b.mean(), b.var(), len(b)
        d = bm - self.mean
        tot = self.count + bc
        self.mean += d * bc / tot
        self.var = (self.var * self.count + bv * bc + d * d * self.count * bc / tot) / tot
        self.count = tot
        self.ret[done] = 0
        return r / math.sqrt(self.var + 1e-8)


def nan_none(x, nd):
    return None if not np.isfinite(x) else round(x, nd)


def git_rev():
    try:
        return subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], cwd=HERE, text=True).strip()
    except Exception:
        return "?"


def main(argv=None):
    cfg = args_parser().parse_args(argv)
    torch.manual_seed(cfg.seed)
    np.random.seed(cfg.seed)
    torch.set_num_threads(cfg.torch_threads)
    dev = torch.device("cuda" if (cfg.device == "cuda" or (cfg.device == "auto" and torch.cuda.is_available())) else "cpu")
    if cfg.resume:
        out = Path(cfg.resume)
        run_id = out.name
    else:
        run_id = time.strftime("%Y%m%d-%H%M%S") + f"-{cfg.name}-s{cfg.seed}"
        out = Path(cfg.out) / run_id
    out.mkdir(parents=True, exist_ok=True)
    meta = {"id": run_id, "git": git_rev(), "load": os.getloadavg()[0] if hasattr(os, "getloadavg") else 0.0, "config": vars(cfg)}
    (out / "config.json").write_text(json.dumps(meta, indent=1))
    state = torch.load(out / "state.pt", weights_only=False) if cfg.resume else None

    half = cfg.envs // 2
    kw = dict(preset=cfg.preset, threads=cfg.threads, frameskip=cfg.frameskip, reward=json.loads(cfg.reward), max_minutes=cfg.max_minutes, foe_power=cfg.foe_power, agent_hero=cfg.agent_hero)
    envs = [MoonEnv(num_envs=half, seed=cfg.seed * 1000 + h, **kw) for h in (0, 1)]
    for e in envs:
        e.reset()
    na = envs[0].num_agents
    N, T = 2 * na, cfg.rollout
    obs_n, mask_n = envs[0].obs_size, envs[0].action_masks.shape[1]
    stat_names = envs[0].stat_names
    policy = Policy(obs_n, envs[0].action_dims, cfg.hidden, cfg.layers).to(dev)
    if cfg.init:
        policy.load_state_dict(torch.load(cfg.init, map_location=dev, weights_only=False)["state"])
    ref = None
    if cfg.init and cfg.kl_ref > 0:
        from moonrl.policy import load as load_policy
        ref = load_policy(cfg.ref or cfg.init).to(dev)
    opt = torch.optim.Adam(policy.parameters(), lr=cfg.lr, eps=1e-5)
    scale = RewardScale(N, cfg.gamma) if cfg.norm_reward else None

    obs = torch.zeros((T, N, obs_n))
    masks = torch.zeros((T, N, mask_n), dtype=torch.uint8)
    acts = torch.zeros((T, N, 4), dtype=torch.long)
    logps = torch.zeros((T, N))
    vals = torch.zeros((T, N))
    rews = np.zeros((T, N), np.float32)
    dones = np.zeros((T, N), np.float32)

    window = deque(maxlen=cfg.window)
    curve_f = open(out / "curve.csv", "a" if state else "w", newline="")
    curve = csv.writer(curve_f, lineterminator="\n")
    curve_cols = ["step", "seconds", "sps", "episodes", "ret", "win", "kills", "deaths", "cs", "gold", "minutes", "level",
                  "pg_loss", "v_loss", "entropy", "type_entropy", "kl", "clipfrac", "lr", "eval_win"]
    if not state:
        curve.writerow(curve_cols)

    budget_steps = cfg.steps if cfg.steps > 0 else float("inf")
    budget_secs = cfg.minutes * 60 if cfg.minutes > 0 else float("inf")
    step, train_secs, episodes = 0, 0.0, 0
    best_ret, best_ret_step = -float("inf"), 0
    best_eval_score = (-1.0, -1e9, -1e9)
    milestones = {}
    stop = "budget"
    if state:
        policy.load_state_dict(state["policy"])
        opt.load_state_dict(state["opt"])
        step, train_secs, episodes = state["step"], state["train_secs"], state["episodes"]
        best_ret, best_ret_step, milestones = state["best_ret"], state["best_ret_step"], state["milestones"]
        window.extend(state["window"])
        if scale and state["scale"]:
            scale.count, scale.mean, scale.var = state["scale"]
    evals = json.loads((out / "eval.json").read_text()) if cfg.resume and (out / "eval.json").exists() else []
    v_hist = []
    low_ent = 0
    high_v = 0
    updates = 0

    next_save = step + cfg.save_every
    next_eval = (step // cfg.eval_every + 1) * cfg.eval_every if cfg.eval_every > 0 else float("inf")  # after resume too

    def mark(ev):  # milestones come from fixed-seed evaluations (training wins count 30-min draws as 0.5)
        nonlocal best_eval_score
        for m in WIN_MILESTONES:
            if str(m) not in milestones and ev["win_rate"] >= m:
                milestones[str(m)] = {"step": ev["step"], "seconds": ev["seconds"]}
        st = ev["stats"]
        sc = (float(ev["win_rate"]), float(st["kills"] - st["deaths"]), -float(st["minutes"]))
        if sc > best_eval_score:
            best_eval_score = sc
            save(copy.deepcopy(policy).cpu().eval(), out / "best.pt", step=ev["step"], eval=ev)

    def checkpoint():  # weights + everything --resume needs; also every --save-every steps, so a killed run keeps its work
        cpu_pol = copy.deepcopy(policy).cpu().eval()
        save(cpu_pol, out / "model.pt", step=step)
        torch.save({"policy": cpu_pol.state_dict(), "opt": opt.state_dict(), "step": step, "train_secs": train_secs, "episodes": episodes,
                    "best_ret": best_ret, "best_ret_step": best_ret_step, "milestones": milestones, "window": list(window),
                    "scale": (scale.count, scale.mean, scale.var) if scale else None}, out / "state.pt")
        (out / "eval.json").write_text(json.dumps(evals, indent=1))

    def act_half(h, t):
        e = envs[h]
        sl = slice(h * na, (h + 1) * na)
        o = torch.from_numpy(e.observations)
        m = torch.from_numpy(e.action_masks)
        obs[t, sl] = o
        masks[t, sl] = m
        a, lp, v = policy.act(o.to(dev), m.to(dev))
        a_cpu = a.cpu()
        acts[t, sl], logps[t, sl], vals[t, sl] = a_cpu, lp.cpu(), v.cpu()
        e.send(a_cpu.numpy())

    def recv_half(h, t):
        nonlocal episodes
        e = envs[h]
        sl = slice(h * na, (h + 1) * na)
        _, r, term, trunc, info = e.recv()
        rews[t, sl] = r
        dones[t, sl] = term | trunc
        if info:
            for row in e.stats[info["episode_rows"]]:
                window.append(row.copy())
            episodes += info["episodes"]

    while True:
        t_start = time.perf_counter()
        frac = min(1.0, max(step / budget_steps, train_secs / budget_secs))
        lr = cfg.lr * (1 - frac) if cfg.anneal else cfg.lr
        for g in opt.param_groups:
            g["lr"] = lr

        policy.eval()
        for t in range(T):
            for h in (0, 1):
                if t > 0:
                    recv_half(h, t - 1)
                act_half(h, t)
        for h in (0, 1):
            recv_half(h, T - 1)
        with torch.no_grad():
            nxt = torch.cat([policy._heads(torch.from_numpy(e.observations).to(dev), torch.from_numpy(e.action_masks).to(dev))[5].cpu() for e in envs]).numpy()
        step += T * N

        r = rews.copy()
        if cfg.step_penalty != 0.0:
            r += cfg.step_penalty * (1.0 - dones)
        if scale:
            for t in range(T):
                r[t] = scale(r[t], dones[t].astype(bool))
        v = vals.numpy()
        adv = np.zeros((T, N), np.float32)
        last = np.zeros(N, np.float32)
        for t in reversed(range(T)):
            nv = nxt if t == T - 1 else v[t + 1]
            nonterm = 1.0 - dones[t]
            delta = r[t] + cfg.gamma * nv * nonterm - v[t]
            last = delta + cfg.gamma * cfg.lam * nonterm * last
            adv[t] = last
        ret = adv + v

        policy.train()
        b_obs = obs.reshape(T * N, -1).to(dev)
        b_mask = masks.reshape(T * N, -1).to(dev)
        b_act = acts.reshape(T * N, -1).to(dev)
        b_logp = logps.reshape(-1).to(dev)
        b_adv = torch.from_numpy(adv.reshape(-1)).to(dev)
        b_ret = torch.from_numpy(ret.reshape(-1)).to(dev)
        kl_coef = cfg.kl_ref if cfg.kl_end < 0 else (cfg.kl_ref + (cfg.kl_end - cfg.kl_ref) * frac)
        stats = []
        for _ in range(cfg.epochs):
            perm = torch.randperm(T * N, device=dev)
            for i in range(0, T * N, cfg.minibatch):
                idx = perm[i : i + cfg.minibatch]
                if updates < cfg.vf_warmup:
                    with torch.no_grad():
                        h_det = policy.trunk(b_obs[idx])
                        lp, ent, _, tent = policy.evaluate(b_obs[idx], b_mask[idx], b_act[idx])
                    value = policy.v(h_det).squeeze(1)
                    vl = 0.5 * (value - b_ret[idx]).square().mean()
                    loss = cfg.vf * vl
                    pg = torch.zeros((), device=dev)
                    ratio = torch.ones_like(lp)
                else:
                    lp, ent, value, tent = policy.evaluate(b_obs[idx], b_mask[idx], b_act[idx])
                    ratio = (lp - b_logp[idx]).exp()
                    ad = b_adv[idx]
                    ad = (ad - ad.mean()) / (ad.std() + 1e-8)
                    pg = torch.max(-ad * ratio, -ad * ratio.clamp(1 - cfg.clip, 1 + cfg.clip)).mean()
                    vl = 0.5 * (value - b_ret[idx]).square().mean()
                    loss = pg + cfg.vf * vl - cfg.ent * ent.mean()
                    if ref is not None and kl_coef > 0:
                        with torch.no_grad():
                            lr_ref, _, _, _ = ref.evaluate(b_obs[idx], b_mask[idx], b_act[idx])
                        lr_ref = lr_ref.clamp_min(-30)
                        d = lr_ref - lp
                        loss = loss + kl_coef * ((d.exp() - 1) - d).mean()  # k3 estimate of KL(pi || ref)
                opt.zero_grad()
                loss.backward()
                torch.nn.utils.clip_grad_norm_(policy.parameters(), cfg.max_grad)
                opt.step()
                with torch.no_grad():
                    lr_ = lp - b_logp[idx]
                    kl = ((ratio - 1) - lr_).mean()
                    cf = ((ratio - 1).abs() > cfg.clip).float().mean()
                stats.append([pg.item(), vl.item(), ent.mean().item(), tent.mean().item(), kl.item(), cf.item()])
        updates += 1
        train_secs += time.perf_counter() - t_start
        pg_l, v_l, ent_m, tent_m, kl_m, cf_m = np.mean(stats, 0)

        # rolling training stats
        ws = {k: float(x) for k, x in zip(stat_names, np.mean(window, 0))} if window else {k: float("nan") for k in stat_names}
        if len(window) >= min(cfg.window, 20):
            if ws["return"] > best_ret:
                best_ret, best_ret_step = ws["return"], step

        eval_win = ""
        if step >= next_eval:
            ev = evaluate(copy.deepcopy(policy).cpu().eval(), cfg.preset, cfg.eval_every_games, frameskip=cfg.frameskip, agent_hero=cfg.agent_hero)
            ev.update(step=step, seconds=round(train_secs, 1))
            evals.append(ev)
            eval_win = round(ev["win_rate"], 4)
            mark(ev)
            next_eval += cfg.eval_every
        if cfg.save_every and step >= next_save:
            checkpoint()
            next_save += cfg.save_every

        curve.writerow([step, round(train_secs, 2), round(step / train_secs), episodes, round(ws["return"], 3), round(ws["win"], 4),
                        round(ws["kills"], 3), round(ws["deaths"], 3), round(ws["cs"], 2), round(ws["gold"], 1), round(ws["minutes"], 2),
                        round(ws["level"], 2), round(pg_l, 5), round(v_l, 5), round(ent_m, 4), round(tent_m, 4), round(kl_m, 5),
                        round(cf_m, 4), lr, eval_win])
        curve_f.flush()
        print(f"{step:>10d} {train_secs:7.1f}s {step / train_secs:6.0f}sps ep {episodes:5d} ret {ws['return']:7.2f} win {ws['win']:.3f} "
              f"k/d {ws['kills']:.2f}/{ws['deaths']:.2f} cs {ws['cs']:5.1f} min {ws['minutes']:4.1f} | vl {v_l:.3f} H {ent_m:.2f} Ht {tent_m:.2f} "
              f"kl {kl_m:.4f} cf {cf_m:.3f} {eval_win}", flush=True)

        # hard stops
        v_hist.append(v_l)
        low_ent = low_ent + 1 if tent_m < cfg.min_type_entropy else 0
        base_v = np.median(v_hist[: max(3, len(v_hist) // 4)])
        high_v = high_v + 1 if len(v_hist) > 10 and v_l > max(20 * base_v, 5.0) else 0
        if not np.isfinite(v_l) or not np.isfinite(pg_l):
            stop = "nan"
        elif high_v >= 3:
            stop = "value_blowup"
        elif low_ent >= 5:
            stop = "entropy_collapse"
        elif cfg.patience_steps and step - best_ret_step > cfg.patience_steps and best_ret_step > 0:
            stop = "stagnant"
        elif step >= budget_steps or train_secs >= budget_secs:
            stop = "budget"
        elif cfg.stop_at and step >= cfg.stop_at:
            stop = "rung"
        else:
            continue
        break

    for e in envs:
        e.close()
    curve_f.close()
    checkpoint()
    final = None
    if cfg.eval_games:
        final = evaluate(copy.deepcopy(policy).cpu().eval(), cfg.preset, cfg.eval_games, frameskip=cfg.frameskip, record_dir=out / "replays", agent_hero=cfg.agent_hero)
        final.update(step=step, seconds=round(train_secs, 1))
        evals.append(final)
        mark(final)
    (out / "eval.json").write_text(json.dumps(evals, indent=1))
    row = {
        "id": run_id, "git": meta["git"], "load": meta["load"], "preset": cfg.preset, "seed": cfg.seed, "tag": cfg.tag,
        "config": {k: v for k, v in vars(cfg).items() if k not in ("out", "log", "name", "tag", "seed", "preset")},
        "steps": step, "train_seconds": round(train_secs, 1), "sps": round(step / train_secs), "episodes": episodes, "stop": stop,
        "train_win": nan_none(ws["win"], 4), "train_return": nan_none(ws["return"], 3),
        "eval_win": round(final["win_rate"], 4) if final else None, "eval_games": cfg.eval_games,
        "eval_stats": {k: round(v, 3) for k, v in final["stats"].items()} if final else None,
        "milestones": {str(k): v for k, v in milestones.items()},
    }
    with open(cfg.log, "a") as f:
        f.write(json.dumps(row, ensure_ascii=False) + "\n")
    print(json.dumps(row, ensure_ascii=False))
    return row


if __name__ == "__main__":
    main()

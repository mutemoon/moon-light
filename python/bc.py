"""Behaviour cloning from the bot brain (env teacher mode), online: every rollout of teacher play is trained on and
dropped, so nothing is stored. Writes runs/<id>/{config.json,curve.csv,eval.json,model.pt} and a row in
experiments.jsonl; the model starts PPO with `train_ppo.py --init runs/<id>/model.pt`.

    python/.venv/bin/python python/bc.py --agent-hero warden --steps 3e6
"""

import argparse
import csv
import json
import os
import sys
import time
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl import MoonEnv  # noqa: E402
from moonrl.evaluate import evaluate  # noqa: E402
from moonrl.policy import Policy, save  # noqa: E402
from train_ppo import git_rev  # noqa: E402

HERE = Path(__file__).resolve().parent


def main():
    ap = argparse.ArgumentParser()
    a = ap.add_argument
    a("--preset", default="1v1")
    a("--agent-hero", default="warden")
    a("--steps", type=float, default=3e6)
    a("--envs", type=int, default=64)
    a("--rollout", type=int, default=128)
    a("--minibatch", type=int, default=2048)
    a("--epochs", type=int, default=2)
    a("--lr", type=float, default=1e-3)
    a("--hidden", type=int, default=256)
    a("--layers", type=int, default=2)
    a("--seed", type=int, default=1)
    a("--eval-games", type=int, default=50)
    a("--name", default="bc")
    a("--tag", default="bc")
    a("--device", default="auto", choices=("auto", "cpu", "cuda"))
    cfg = ap.parse_args()
    dev = torch.device("cuda" if (cfg.device == "cuda" or (cfg.device == "auto" and torch.cuda.is_available())) else "cpu")
    torch.manual_seed(cfg.seed)
    torch.set_num_threads(1)
    run_id = time.strftime("%Y%m%d-%H%M%S") + f"-{cfg.name}-{cfg.agent_hero}-s{cfg.seed}"
    out = HERE / "runs" / run_id
    out.mkdir(parents=True)
    loadavg = os.getloadavg()[0] if hasattr(os, "getloadavg") else 0.0
    (out / "config.json").write_text(json.dumps({"id": run_id, "git": git_rev(), "load": loadavg, "device": str(dev), "config": {**vars(cfg), "algo": "bc"}}, indent=1))

    env = MoonEnv(num_envs=cfg.envs, preset=cfg.preset, agent_hero=cfg.agent_hero, teacher=True, seed=cfg.seed * 7919)
    env.reset()
    N, T = env.num_agents, cfg.rollout
    policy = Policy(env.obs_size, env.action_dims, cfg.hidden, cfg.layers).to(dev)
    opt = torch.optim.Adam(policy.parameters(), lr=cfg.lr, eps=1e-5)
    obs = torch.zeros((T, N, env.obs_size))
    masks = torch.zeros((T, N, env.action_masks.shape[1]), dtype=torch.uint8)
    acts = torch.zeros((T, N, 4), dtype=torch.long)
    curve_f = open(out / "curve.csv", "w", newline="")
    curve = csv.writer(curve_f, lineterminator="\n")
    curve.writerow(["step", "seconds", "loss", "type_acc", "lr"])
    step, secs = 0, 0.0
    while step < cfg.steps:
        t0 = time.perf_counter()
        for t in range(T):
            obs[t] = torch.from_numpy(env.observations)
            masks[t] = torch.from_numpy(env.action_masks)
            env.step(env.actions)  # teacher overwrites env.actions with what it did from obs[t]
            acts[t] = torch.from_numpy(env.actions)
        step += T * N
        bo, bm, ba = obs.reshape(T * N, -1).to(dev), masks.reshape(T * N, -1).to(dev), acts.reshape(T * N, -1).to(dev)
        for g in opt.param_groups:
            g["lr"] = cfg.lr * (1 - step / cfg.steps)
        losses, accs, illegal = [], [], []
        for _ in range(cfg.epochs):
            perm = torch.randperm(T * N, device=dev)
            for i in range(0, T * N, cfg.minibatch):
                idx = perm[i : i + cfg.minibatch]
                lp, _, _, _ = policy.evaluate(bo[idx], bm[idx], ba[idx])
                ok = lp > -1e4  # the brain sometimes orders what the masks forbid (e.g. a target out of the list)
                illegal.append(1 - ok.float().mean().item())
                loss = -lp[ok].mean()
                opt.zero_grad()
                loss.backward()
                torch.nn.utils.clip_grad_norm_(policy.parameters(), 1.0)
                opt.step()
                with torch.no_grad():
                    lt = policy._heads(bo[idx], bm[idx])[0]
                    accs.append((lt.argmax(1) == ba[idx, 0]).float().mean().item())
                losses.append(loss.item())
        secs += time.perf_counter() - t0
        curve.writerow([step, round(secs, 2), round(float(np.mean(losses)), 4), round(float(np.mean(accs)), 4), opt.param_groups[0]["lr"]])
        curve_f.flush()
        print(f"{step:>9d} {secs:6.1f}s loss {np.mean(losses):.3f} type-acc {np.mean(accs):.3f} illegal {np.mean(illegal):.3f}", flush=True)
    env.close()
    curve_f.close()
    cpu_policy = policy.cpu().eval()
    save(cpu_policy, out / "model.pt", step=step)
    if not cfg.eval_games:
        return
    ev = evaluate(cpu_policy, cfg.preset, cfg.eval_games, agent_hero=cfg.agent_hero)
    ev.update(step=step, seconds=round(secs, 1))
    (out / "eval.json").write_text(json.dumps([ev], indent=1))
    row = {"id": run_id, "git": git_rev(), "preset": cfg.preset, "seed": cfg.seed, "tag": cfg.tag, "config": {**vars(cfg), "algo": "bc"},
           "steps": step, "train_seconds": round(secs, 1), "stop": "budget", "eval_win": round(ev["win_rate"], 4), "eval_games": cfg.eval_games,
           "eval_stats": {k: round(v, 3) for k, v in ev["stats"].items()}, "milestones": {}}
    with open(HERE / "experiments.jsonl", "a") as f:
        f.write(json.dumps(row, ensure_ascii=False) + "\n")
    print(json.dumps({k: row[k] for k in ("id", "train_seconds", "eval_win", "eval_stats")}, ensure_ascii=False))


if __name__ == "__main__":
    main()

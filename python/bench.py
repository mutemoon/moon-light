"""End-to-end throughput of MoonEnv from Python: `uv run --project python python/bench.py [--envs 64] [--preset 5v5]`.

Modes, each reported as agent steps/s and sim ticks/s:
  native   the step call alone (actions left as they are)
  random   + sampling masked random actions in numpy each step
  mlp      + a small numpy MLP policy (obs -> 256 -> 256 -> heads), single process, synchronous
  overlap  two half-size envs: the policy runs on one half while the other steps (send/recv)
"""

import argparse
import time

import numpy as np

from moonrl import MoonEnv


class Mlp:
    def __init__(self, n_in, dims, hidden=256, seed=0):
        r = np.random.default_rng(seed)
        self.w1 = (r.standard_normal((n_in, hidden)) / np.sqrt(n_in)).astype(np.float32)
        self.w2 = (r.standard_normal((hidden, hidden)) / np.sqrt(hidden)).astype(np.float32)
        self.heads = [(r.standard_normal((hidden, d)) / np.sqrt(hidden)).astype(np.float32) for d in dims]
        self.rng = r

    def act(self, obs, mask, out):
        h = np.maximum(obs @ self.w1, 0)
        h = np.maximum(h @ self.w2, 0)
        t = mask.shape[1] - self.heads[3].shape[1]
        for i, w in enumerate(self.heads):
            logits = h @ w
            if i == 0:
                logits = np.where(mask[:, :t] > 0, logits, -1e9)
            elif i == 3:
                logits = np.where(mask[:, t:] > 0, logits, -1e9)
            g = -np.log(-np.log(self.rng.random(logits.shape, dtype=np.float32) + 1e-9) + 1e-9)  # Gumbel-max sample
            out[:, i] = np.argmax(logits + g, axis=1)


def run(env, steps, act):
    obs, _ = env.reset(seed=3)
    for _ in range(20):  # warm up
        act(env)
        env.step(env.actions)
    t0 = time.perf_counter()
    episodes = 0
    for _ in range(steps):
        act(env)
        _, _, term, trunc, info = env.step(env.actions)
        episodes += info.get("episodes", 0)
    return time.perf_counter() - t0, episodes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--envs", type=int, default=64)
    ap.add_argument("--threads", type=int, default=0)
    ap.add_argument("--steps", type=int, default=1000)
    ap.add_argument("--frameskip", type=int, default=4)
    ap.add_argument("--preset", default="5v5")
    ap.add_argument("--modes", default="native,random,mlp,overlap")
    a = ap.parse_args()
    rng = np.random.default_rng(0)

    def report(name, env_agents, env_count, steps, secs, eps):
        sps = env_agents * steps / secs
        tps = env_count * steps * a.frameskip / secs
        print(f"{name:8s} {sps:10.0f} agent steps/s {tps:10.0f} ticks/s  ({secs:.2f} s, {eps} episodes)", flush=True)

    modes = a.modes.split(",")
    kw = dict(threads=a.threads, frameskip=a.frameskip, preset=a.preset)
    if {"native", "random", "mlp"} & set(modes):
        with MoonEnv(num_envs=a.envs, **kw) as env:
            print(f"{a.envs} envs x {env.agents_per_env} agents, obs {env.obs_size}, actions {list(env.action_dims)}, preset {a.preset}")
            pol = Mlp(env.obs_size, env.action_dims)
            if "native" in modes:
                report("native", env.num_agents, a.envs, a.steps, *run(env, a.steps, lambda e: None))
            if "random" in modes:
                report("random", env.num_agents, a.envs, a.steps, *run(env, a.steps, lambda e: e.sample_actions(rng)))
            if "mlp" in modes:
                report("mlp", env.num_agents, a.envs, a.steps, *run(env, a.steps, lambda e: pol.act(e.observations, e.action_masks, e.actions)))
    if "overlap" in modes:
        half = a.envs // 2
        envs = [MoonEnv(num_envs=half, seed=s, **kw) for s in (1, 2)]
        pol = Mlp(envs[0].obs_size, envs[0].action_dims)
        for e in envs:
            e.reset()
            pol.act(e.observations, e.action_masks, e.actions)
            e.send(e.actions)
        t0 = time.perf_counter()
        eps = 0
        for _ in range(a.steps):
            for e in envs:
                _, _, _, _, info = e.recv()  # this half's step is done; the other half is still stepping
                eps += info.get("episodes", 0)
                pol.act(e.observations, e.action_masks, e.actions)
                e.send(e.actions)
        secs = time.perf_counter() - t0
        for e in envs:
            e.close()
        report("overlap", envs[0].num_agents * 2, half * 2, a.steps, secs, eps)


if __name__ == "__main__":
    main()

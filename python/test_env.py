"""`uv run --project python python/test_env.py`: determinism, thread independence, masks and buffer sanity."""

import numpy as np

from moonrl import MoonEnv


def rollout(threads, steps=1500, preset="5v5", num_envs=6):
    rng = np.random.default_rng(42)
    with MoonEnv(num_envs=num_envs, threads=threads, preset=preset, max_minutes=3) as env:
        obs, _ = env.reset(seed=9)
        h = [obs.copy()]
        rews, dones = [], 0
        for _ in range(steps):
            a = env.sample_actions(rng)
            m = env.action_masks
            t = env.action_dims[0]
            assert m[np.arange(len(a)), a[:, 0]].all() and m[np.arange(len(a)), t + a[:, 3]].all()
            obs, r, term, trunc, info = env.step(a)
            assert np.isfinite(obs).all() and np.abs(obs).max() < 50, np.abs(obs).max()
            h.append(obs.copy())
            rews.append(r.copy())
            dones += int((term | trunc).sum())
        return np.stack(h), np.stack(rews), dones


def main():
    a, ra, da = rollout(1)
    b, rb, db = rollout(8)
    assert np.array_equal(a, b) and np.array_equal(ra, rb), "results depend on thread count"
    assert da > 0, "3-minute cap should truncate episodes"
    print(f"5v5: identical over 1 vs 8 threads, {da} episode ends, reward range {ra.min():.2f}..{ra.max():.2f}")
    c, rc, dc = rollout(4, preset="selfplay", steps=600)
    print(f"selfplay: {c.shape[1]} agents, {dc} episode ends")
    print("ok")


if __name__ == "__main__":
    main()

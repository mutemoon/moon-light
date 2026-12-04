"""`PYTHONPATH=python python3 python/test_env.py`: SOLO determinism, thread independence, masks, and pure sparse rewards."""

import numpy as np

from moonrl import MoonEnv, solo_seats


def rollout(threads, steps=1500, h0="shard", h1="grit", num_envs=6):
    rng = np.random.default_rng(42)
    with MoonEnv(
        num_envs=num_envs,
        threads=threads,
        seats=solo_seats(h0, h1),
        solo_kills=1,
        solo_towers=1,
        solo_cs=30,
        max_minutes=3,
    ) as env:
        obs, _ = env.reset(seed=9)
        h = [obs.copy()]
        rews, dones = [], 0
        for _ in range(steps):
            a = env.sample_actions(rng)
            m = env.action_masks
            t = env.action_dims[0]
            assert m[np.arange(len(a)), a[:, 0]].all() and m[np.arange(len(a)), t + a[:, 3]].all()
            obs, r, term, trunc, _ = env.step(a)
            assert np.isfinite(obs).all() and np.abs(obs).max() < 50, np.abs(obs).max()
            assert np.isin(r, (-1.0, 0.0, 1.0)).all(), f"non-sparse reward values: {np.unique(r)}"
            h.append(obs.copy())
            rews.append(r.copy())
            dones += int((term | trunc).sum())
        return np.stack(h), np.stack(rews), dones


def main():
    a, ra, da = rollout(1, h0="shard", h1="grit")
    b, rb, db = rollout(8, h0="shard", h1="grit")
    assert np.array_equal(a, b) and np.array_equal(ra, rb), "results depend on thread count"
    assert da > 0, "SOLO / 3-minute cap should end episodes"
    print(f"shard vs grit: identical over 1 vs 8 threads, {da} episode ends, rewards={np.unique(ra).tolist()}")

    c, rc, dc = rollout(4, h0="shard", h1="shard", steps=600)
    d, rd, dd = rollout(4, h0="grit", h1="grit", steps=600)
    print(f"mirrors: sh_m={dc} ends {np.unique(rc).tolist()}, gr_m={dd} ends {np.unique(rd).tolist()}")
    print("ok")


if __name__ == "__main__":
    main()

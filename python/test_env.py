"""`PYTHONPATH=python python3 python/test_env.py`: SOLO determinism, thread independence, masks, and pure sparse rewards."""

import numpy as np

from moonrl import MoonEnv, solo_seats


def rollout(threads, steps=1500, h0="riven", h1="darius", num_envs=6):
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
    a, ra, da = rollout(1, h0="riven", h1="darius")
    b, rb, db = rollout(8, h0="riven", h1="darius")
    assert np.array_equal(a, b) and np.array_equal(ra, rb), "results depend on thread count"
    assert da > 0, "SOLO / 3-minute cap should end episodes"
    print(f"riven vs darius: identical over 1 vs 8 threads, {da} episode ends, rewards={np.unique(ra).tolist()}")

    c, rc, dc = rollout(4, h0="riven", h1="riven", steps=600)
    d, rd, dd = rollout(4, h0="darius", h1="darius", steps=600)
    print(f"mirrors: sh_m={dc} ends {np.unique(rc).tolist()}, gr_m={dd} ends {np.unique(rd).tolist()}")

    # Verify Curriculum 1 asymmetric HP + randomized spawn_mid
    def c1_check(threads):
        rng = np.random.default_rng(7)
        with MoonEnv(
            num_envs=16,
            threads=threads,
            seats=solo_seats("riven", "darius"),
            solo_kills=1,
            max_minutes=0.25,
            start_level=6,
            start_gold=1200.0,
            spawn_mid=150.0,
            spawn_mid_max=450.0,
            start_hp_min=0.80,
            start_hp_max=1.0,
            foe_hp_min=0.08,
            foe_hp_max=0.22,
        ) as env:
            obs, _ = env.reset(seed=17)
            hp_self = obs[0::2, 1]
            hp_foe = obs[1::2, 1]
            assert (hp_self >= 0.79).all() and (hp_self <= 1.001).all(), hp_self
            assert (hp_foe >= 0.075).all() and (hp_foe <= 0.225).all(), hp_foe
            rews = []
            for _ in range(120):
                a = env.sample_actions(rng)
                _, r, _, _, _ = env.step(a)
                assert np.isin(r, (-1.0, 0.0, 1.0)).all()
                rews.append(r.copy())
            return obs.copy(), np.stack(rews)

    o1, r1 = c1_check(1)
    o8, r8 = c1_check(8)
    assert np.array_equal(o1, o8) and np.array_equal(r1, r8), "c1 results depend on thread count"
    print(f"c1 setup: self_hp={o1[0::2,1].min():.2f}..{o1[0::2,1].max():.2f}, foe_hp={o1[1::2,1].min():.2f}..{o1[1::2,1].max():.2f}, ok")

    test_arena_and_no_tower_attack()
    print("ok")


def test_arena_and_no_tower_attack():
    # Heroes cannot walk, dash, or blink outside arena_radius, and recall is masked off.
    arena_r = 950.0
    wf = 14800.0
    cx = wf * 0.5
    with MoonEnv(
        num_envs=4,
        threads=2,
        seats=solo_seats("riven", "darius"),
        start_level=5,
        spawn_mid=600.0,
        arena_radius=arena_r,
        no_tower_attack=True,
        max_minutes=0.25,
        waves=0b000,
        seed=7,
    ) as env:
        obs, _ = env.reset(seed=7)
        recall_idx = env.action_names.index("recall")
        max_dist = 0.0
        for step_i in range(60):
            assert (env.action_masks[:, recall_idx] == 0).all(), "recall should be masked inside arena"
            # Spam outward moves, blinks, E, Q towards corners (0,0) and (wf,wf)
            a = np.zeros((env.num_agents, 4), dtype=np.int32)
            # dir=2 -> (+cos45,+sin45), dir=10 -> (-cos45,-sin45) in frame; use dir=10 & far dist=2 to run back to fountain
            act_seq = (1, 8, 6, 4)  # move, blink, E, Q
            a[:, 0] = act_seq[step_i % len(act_seq)]
            a[:, 1] = 10
            a[:, 2] = 2
            obs, _, _, _, _ = env.step(a)
            pos = obs[:, 9:11] * wf
            dist = np.hypot(pos[:, 0] - cx, pos[:, 1] - cx)
            max_dist = max(max_dist, float(dist.max()))
            assert (dist <= arena_r + 1.0).all(), f"escaped arena: {dist.max()} > {arena_r}"

    # Verify disabled towers deal 0 damage even when spawned right under enemy mid outer tower.
    with MoonEnv(
        num_envs=2,
        threads=1,
        seats=solo_seats("riven", "darius"),
        spawn_mid=1850.0,
        no_tower_attack=True,
        arena_radius=0.0,
        max_minutes=0.1,
        waves=0b000,
        seed=11,
    ) as env:
        env.reset(seed=11)
        a = np.zeros((env.num_agents, 4), dtype=np.int32)
        for _ in range(30):
            env.step(a)
        assert float(env.stats[:, 15].max()) == 0.0, f"tower dealt damage: {env.stats[:, 15]}"

    # Verify shrinking arena pulls heroes standing near outer edge inward to <= arena_min.
    with MoonEnv(
        num_envs=2,
        threads=1,
        seats=solo_seats("riven", "darius"),
        spawn_mid=700.0,
        arena_radius=900.0,
        arena_min=300.0,
        arena_rate=200.0,
        arena_delay=0.5,
        no_tower_attack=True,
        max_minutes=0.25,
        waves=0b000,
        seed=13,
    ) as env:
        obs, _ = env.reset(seed=13)
        a = np.zeros((env.num_agents, 4), dtype=np.int32)
        for _ in range(35):  # 35 * 4 / 30 = 4.67s > 0.5 + (900-300)/200 = 3.5s
            obs, _, _, _, _ = env.step(a)
        pos = obs[:, 9:11] * wf
        dist = np.hypot(pos[:, 0] - cx, pos[:, 1] - cx)
        assert (dist <= 305.0).all(), f"shrink failed: {dist}"
        max_shrunk = float(dist.max())
    print(f"arena + no_tower_attack: max_dist={max_dist:.1f} <= {arena_r:.0f}, shrink_max={max_shrunk:.1f} <= 305, tower_dmg=0.0, ok")


if __name__ == "__main__":
    main()

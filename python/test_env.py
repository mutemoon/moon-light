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
    test_unified_random_arena()


def test_unified_random_arena():
    def run_uni(threads):
        rng = np.random.default_rng(99)
        with MoonEnv(
            num_envs=16,
            threads=threads,
            seats=solo_seats("riven", "darius"),
            solo_kills=1,
            waves=0,
            max_minutes=0.25,
            start_level=3,
            start_level_max=6,
            start_gold=1200.0,
            spawn_mid=200.0,
            spawn_mid_max=750.0,
            start_hp_min=0.15,
            start_hp_max=1.0,
            foe_hp_min=0.15,
            foe_hp_max=1.0,
            no_tower_attack=True,
            arena_radius=1000.0,
            arena_min=240.0,
            arena_rate=45.0,
            arena_delay=2.5,
            arena_rand_center=True,
            rand_cd_prob=0.35,
            rand_cd_max=5.0,
            rand_disable_prob=0.15,
            rand_blink_prob=0.45,
            seed=23,
        ) as env:
            obs0, _ = env.reset(seed=23)
            m0 = env.action_masks.copy()
            rews = []
            for _ in range(90):
                a = env.sample_actions(rng)
                _, r, _, _, _ = env.step(a)
                assert np.isin(r, (-1.0, 0.0, 1.0)).all()
                assert (env.stats[:, 12] == 0).all(), "random-center arena should never trigger mid-lane leash forfeit"
                rews.append(r.copy())
            return obs0.copy(), m0, np.stack(rews)

    o1, m1, r1 = run_uni(1)
    o8, m8, r8 = run_uni(8)
    assert np.array_equal(o1, o8) and np.array_equal(m1, m8) and np.array_equal(r1, r8), "unified arena not deterministic across threads"
    # Check varied centers, levels (3..6 -> 3/18..6/18), HP, and masked skills (Q/W/E/R/blink at indices 4..8)
    lvs = np.round(o1[:, 5] * 18.0).astype(int)
    assert len(set(lvs.tolist())) >= 2, f"expected varied levels, got {lvs}"
    assert np.unique(np.round(o1[:, 9:11], 2), axis=0).shape[0] >= 8, "expected randomized arena locations"
    assert (m1[:, 4:9] == 0).any() and (m1[:, 4:9] == 1).any(), "expected mix of ready and CD/disabled skills"
    assert o1.shape[1] == 1808, f"expected obs width 1808, got {o1.shape[1]}"
    brush_r = o1[:, 1624:1640]
    blink_r = o1[:, 1640:1656]
    assert np.isfinite(brush_r).all() and (brush_r >= 0.0).all() and (brush_r <= 1.0).all() and (brush_r > 0.0).any()
    assert np.isin(blink_r, (0.0, 0.5, 1.0)).all() and (blink_r == 1.0).any() and (blink_r == 0.0).any()
    print(f"unified random arena: levels={sorted(set(lvs.tolist()))}, hp={o1[:,1].min():.2f}..{o1[:,1].max():.2f}, blink_ready={m1[:,8].mean():.2f}, brush_hit={(brush_r > 0).mean():.2f}, blink_ok={(blink_r > 0).mean():.2f}, ok")
    test_glint_vitals()


def test_glint_vitals():
    def run_gl(threads):
        rng = np.random.default_rng(17)
        with MoonEnv(
            num_envs=8,
            threads=threads,
            seats=solo_seats("fiora", "riven"),
            solo_kills=1,
            waves=0,
            max_minutes=0.25,
            start_level=6,
            start_gold=1200.0,
            spawn_mid=220.0,
            spawn_mid_max=360.0,
            no_tower_attack=True,
            arena_radius=900.0,
            seed=31,
        ) as env:
            obs0, _ = env.reset(seed=31)
            obs_list = [obs0.copy()]
            for _ in range(30):
                a = env.sample_actions(rng)
                obs, r, _, _, _ = env.step(a)
                assert np.isfinite(obs).all() and np.isin(r, (-1.0, 0.0, 1.0)).all()
                obs_list.append(obs.copy())
            return np.stack(obs_list)

    g1 = run_gl(1)
    g8 = run_gl(4)
    assert np.array_equal(g1, g8), "fiora arena not deterministic across threads"
    gl_rows = g1[:, 0::2]  # seat 0 = fiora
    assert (gl_rows[:, :, 93] == 1.0).all(), "expected is_fiora bit == 1"
    assert (gl_rows[:, :, 85] == 0.0).all() and (gl_rows[:, :, 86] == 0.0).all()
    vitals = gl_rows[:, :, [90, 91, 94, 95]]
    assert (vitals.sum(axis=-1) >= 1.0).any(), "expected fiora compass vitals when facing riven"
    sh_rows = g1[:, 1::2]  # seat 5 = riven facing fiora
    foe_vitals_on_me = sh_rows[:, :, [1666, 1667, 1668, 1669]]
    assert (foe_vitals_on_me.sum(axis=-1) >= 1.0).any(), "expected riven to see fiora vitals placed on it"
    foe_face_norm = np.hypot(sh_rows[1:, :, 1658], sh_rows[1:, :, 1659])
    assert np.allclose(foe_face_norm, 1.0, atol=1e-4), f"expected unit foe facing norm, got {foe_face_norm}"
    assert (g1[:, :, 1656] >= 0.0).all() and (g1[:, :, 1656] <= 1.0).all()
    print(f"fiora arena: vital_active={(vitals.sum(axis=-1) >= 1.0).mean():.2f}, foe_vital_seen={(foe_vitals_on_me.sum(axis=-1) >= 1.0).mean():.2f}, ok")
    test_cross9_full_obs()


def test_cross9_full_obs():
    def run_c9(threads):
        rng = np.random.default_rng(77)
        with MoonEnv(
            num_envs=72,
            threads=threads,
            seats=solo_seats("aatrox", "riven"),
            hero_pool_mask=0x7FC,
            hero_pair_offset=0,
            hero_pool_shuffle=False,
            solo_kills=1,
            solo_towers=0,
            solo_cs=0,
            waves=0,
            max_minutes=0.05,
            start_level=6,
            start_gold=1200.0,
            spawn_mid=220.0,
            spawn_mid_max=360.0,
            no_tower_attack=True,
            arena_radius=1000.0,
            arena_rand_center=True,
            seed=43,
        ) as env:
            obs0, _ = env.reset(seed=43)
            obs_list = [obs0.copy()]
            done_stats = np.zeros((144, env.stats.shape[1]), dtype=np.float32)
            done_mask = np.zeros(72, dtype=bool)
            for _ in range(40):
                a = env.sample_actions(rng)
                obs, r, term, trunc, info = env.step(a)
                assert np.isfinite(obs).all() and np.isin(r, (-1.0, 0.0, 1.0)).all()
                d_e = (term | trunc)[0::2]
                if d_e.any():
                    for idx in np.flatnonzero(d_e):
                        if not done_mask[idx]:
                            done_mask[idx] = True
                            done_stats[2 * idx] = env.stats[2 * idx].copy()
                            done_stats[2 * idx + 1] = env.stats[2 * idx + 1].copy()
                obs_list.append(obs.copy())
            assert done_mask.all(), f"not all cross9 envs finished within 40 steps: {done_mask.sum()}/72"
            return np.stack(obs_list), done_stats

    c1, st1 = run_c9(1)
    c8, st8 = run_c9(8)
    assert np.array_equal(c1, c8) and np.array_equal(st1, st8), "cross9 not deterministic across threads"
    assert c1.shape[2] == 1808, f"expected obs width 1808, got {c1.shape[2]}"
    oh0 = c1[0, :, 1672:1683]
    assert np.allclose(oh0.sum(axis=-1), 1.0), "expected exact 1-hot hero encoding in [1672:1683]"
    h_obs = oh0.argmax(axis=-1)
    s_hero = np.round(st1[:, 17]).astype(int)
    s_foe = np.round(st1[:, 18]).astype(int)
    assert np.array_equal(h_obs, s_hero), "obs[1672:1683] mismatch with episode stats[:, 17]"
    assert (s_hero != s_foe).all(), "mirror matchup detected in cross9"
    even_pairs = set(zip(s_hero[0::2].tolist(), s_foe[0::2].tolist()))
    assert len(even_pairs) == 72, f"expected 72 distinct cross pairs, got {len(even_pairs)}"
    assert set(s_hero.tolist()) == set(range(2, 11)), f"missing hero IDs: {set(s_hero.tolist())}"

    kit_blk = c1[:, :, 1720:1776]
    proj_blk = c1[:, :, 1776:1808]
    assert np.isfinite(kit_blk).all() and (np.abs(kit_blk) > 1e-6).any(), "expected non-zero hero kit features"
    assert np.isfinite(proj_blk).all(), "expected finite projectile observation block"
    print(f"cross9 full obs: pairs={len(even_pairs)}, heroes={sorted(set(s_hero.tolist()))}, proj_active={(proj_blk[..., 0] > 0.5).mean():.3f}, ok")


if __name__ == "__main__":
    main()

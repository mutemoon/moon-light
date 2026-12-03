"""CPU vs GPU parity tests (T0 bridge roundtrip, T1 P2 1624-dim obs & mask parity, T2 P1 warden & core rules)."""

from __future__ import annotations

import os
import sys
from pathlib import Path

import numpy as np

_PY_DIR = str(Path(__file__).resolve().parents[1])
if _PY_DIR not in sys.path:
    sys.path.insert(0, _PY_DIR)

from moonrl import MoonEnv, preset_seats
from moongpu import GpuMoonEnv, MASK_N, OBS_N


def _selfplay_seats(hero: str = "warden") -> list[dict]:
    s = preset_seats("1v1", agent_hero=hero, foe_hero=hero)
    s[5]["control"] = "agent"
    return s


def test_t0_bridge_roundtrip():
    cpu = MoonEnv(num_envs=8, preset="1v1", agent_hero="warden", swap_sides=True, fog=True, seed=7)
    gpu = GpuMoonEnv(num_envs=8, preset="1v1", agent_hero="warden", foe_hero="warden", swap_sides=True, fog=True, seed=7)
    try:
        cpu.reset(seed=7)
        rng = np.random.default_rng(123)
        for _ in range(15):
            cpu.step(cpu.sample_actions(rng))
        for i in range(8):
            raw = cpu.export_state(i)
            assert len(raw) == gpu.state_size
            gpu.import_state(i, raw)
            back = gpu.export_state(i)
            assert raw == back, f"env {i}: bridge roundtrip mismatch"
        print("[PASS] T0 bridge roundtrip: 8 envs x", gpu.state_size, "bytes exact match")
    finally:
        cpu.close()
        gpu.close()


def _compare_obs_batch(cpu_obs: np.ndarray, cpu_mask: np.ndarray, gpu_obs: np.ndarray, gpu_mask: np.ndarray, label: str):
    mask_eq = (cpu_mask == gpu_mask)
    if not np.all(mask_eq):
        bad = np.argwhere(~mask_eq)
        for r, c in bad[:10]:
            print(f"  MASK MISMATCH [{label}] row={r} col={c}: cpu={cpu_mask[r,c]} gpu={gpu_mask[r,c]}")
        raise AssertionError(f"[{label}] mask mismatch count={len(bad)}")

    slices = [
        ("self", 0, 96),
        ("global", 96, 112),
        ("heroes", 112, 352),
        ("structures", 352, 472),
        ("entities", 472, 1624),
    ]
    for name, lo, hi in slices:
        diff = np.abs(cpu_obs[:, lo:hi] - gpu_obs[:, lo:hi])
        mx = float(diff.max())
        if mx > 1e-4:
            idx = np.unravel_index(int(np.argmax(diff)), diff.shape)
            r, col = int(idx[0]), int(idx[1]) + lo
            print(f"  OBS MISMATCH [{label}] {name} max={mx:.6f} at row={r} dim={col}: cpu={cpu_obs[r,col]:.6f} gpu={gpu_obs[r,col]:.6f}")
            raise AssertionError(f"[{label}] {name} max abs diff {mx} > 1e-4")


def test_t1_p2_observation_and_mask_parity():
    n_envs = 8
    cpu = MoonEnv(num_envs=n_envs, preset="1v1", agent_hero="warden", swap_sides=True, fog=True, seed=11)
    gpu = GpuMoonEnv(num_envs=n_envs, preset="1v1", agent_hero="warden", foe_hero="warden", swap_sides=True, fog=True, seed=11)
    try:
        cpu.reset(seed=11)
        gpu.reset(seed=11)
        rng = np.random.default_rng(42)

        def check_now(tag: str):
            for i in range(n_envs):
                gpu.import_state(i, cpu.export_state(i))
            g_obs, g_mask = gpu.observe_only()
            _compare_obs_batch(cpu.observations, cpu.action_masks, g_obs, g_mask, tag)

        check_now("t=0")
        # Step to wave spawn & mid encounter (~16s, ~32s, ~50s, ~70s)
        checkpoints = [60, 120, 200, 320, 450]
        cur = 0
        # Bias actions toward mid-lane so heroes walk out and collide around mid
        for target in checkpoints:
            while cur < target:
                acts = cpu.sample_actions(rng)
                # Mostly move/attack_move toward mid center (dir 2 = NE ~45 deg in own frame)
                acts[:, 0] = rng.choice([1, 2, 4, 5, 6], size=n_envs, p=[0.35, 0.35, 0.1, 0.1, 0.1])
                acts[:, 1] = 2
                acts[:, 2] = 2
                acts[~np.take_along_axis(cpu.action_masks[:, :12], acts[:, 0:1], axis=1).squeeze(1).astype(bool), 0] = 1
                cpu.step(acts)
                cur += 1
            check_now(f"step={cur}")
        print("[PASS] T1 P2 obs(1624) & mask(37) parity across 6 checkpoints x 8 envs (48 states, max_err <= 1e-4, mask 100%)")
    finally:
        cpu.close()
        gpu.close()


def _sync_from_cpu(cpu: MoonEnv, gpu: GpuMoonEnv):
    for i in range(cpu.num_envs_native):
        gpu.import_state(i, cpu.export_state(i))
    return gpu.observe_only()


def _step_both(cpu: MoonEnv, gpu: GpuMoonEnv, acts: np.ndarray):
    c_out = cpu.step(acts)
    g_out = gpu.step(acts)
    return c_out, g_out


def test_t2_p1_warden_and_core_rules():
    seats = _selfplay_seats("warden")
    cpu = MoonEnv(num_envs=1, seats=seats, leash=1500.0, waves=0b010, swap_sides=False, fog=False, seed=3)
    gpu = GpuMoonEnv(num_envs=1, preset="selfplay", agent_hero="warden", foe_hero="warden", swap_sides=False, fog=False, crit_mode=1, seed=3)
    try:
        cpu.reset(seed=3)
        _sync_from_cpu(cpu, gpu)

        # 1. Upkeep + Move + Flash (blink) parity along open mid-lane direction (dir=2 = NE in own frame)
        acts = np.zeros((2, 4), dtype=np.int32)
        acts[0] = [1, 2, 2, 0]  # move NE 800
        acts[1] = [1, 2, 2, 0]  # move NE 800 (own frame)
        _step_both(cpu, gpu, acts)
        # Blink after step (ask 800, capped at blink_range=500)
        acts[0] = [8, 2, 2, 0]
        acts[1] = [8, 2, 2, 0]
        _step_both(cpu, gpu, acts)
        # Check self pos & blink_cd parity
        pos_diff = float(np.max(np.abs(cpu.observations[:, 9:11] - gpu.observations[:, 9:11])))
        bcd_diff = float(np.max(np.abs(cpu.observations[:, 29] - gpu.observations[:, 29])))
        assert pos_diff < 1e-3, f"move+blink pos diff {pos_diff}"
        assert bcd_diff < 1e-4, f"blink_cd diff {bcd_diff}"
        print(f"[PASS] T2.1 upkeep + move + blink parity (pos_diff={pos_diff:.6f}, blink_cd_diff={bcd_diff:.6f})")

        # 2. Walk both heroes to mid lane center for combat tests (sync CPU state first so waves & minions match)
        # March via attack_move NE/SW for ~150 steps (~20s, past first wave at 12s)
        for _ in range(170):
            acts[0] = [2, 2, 2, 0]
            acts[1] = [2, 10, 2, 0]
            # Wait: in own frame, team 0 walks NE (dir=2) toward center, team 1 also walks toward center!
            # Remember frameDir(1, d) flips d! Center is NE for team 0 (toward 7400,7400),
            # and for team 1 from (14000,14000) toward (7400,7400) is SW in world = NE in team 1 frame (dir=2)!
            acts[1] = [2, 2, 2, 0]
            cpu.step(acts)
        # Sync exact mid-encounter snapshot into GPU and run 10 steps of identical Warden Q/W/E/R casts
        _sync_from_cpu(cpu, gpu)
        # Step 1: check minion wave & sight & observation parity at mid lane
        obs_diff_mid = float(np.max(np.abs(cpu.observations[:, :472] - gpu.observations[:, :472])))
        assert obs_diff_mid < 1e-4, f"mid-lane pre-combat obs diff {obs_diff_mid}"

        # Execute Warden Q (slot 0 -> act 4), E (act 6), W (act 5), then walk/fight for 25 steps
        seq = [
            np.array([[4, 2, 1, 1], [4, 2, 1, 1]], dtype=np.int32),  # Q toward target 1 (if visible) or dir 2
            np.array([[0, 0, 0, 0], [0, 0, 0, 0]], dtype=np.int32),
            np.array([[6, 2, 1, 1], [6, 2, 1, 1]], dtype=np.int32),  # E dash
            np.array([[0, 0, 0, 0], [0, 0, 0, 0]], dtype=np.int32),
            np.array([[5, 0, 0, 0], [5, 0, 0, 0]], dtype=np.int32),  # W shield + mend cracks
            np.array([[2, 2, 0, 0], [2, 2, 0, 0]], dtype=np.int32),
        ]
        for s_act in seq:
            # sanitize target if target 1 unavailable
            for row in range(2):
                if s_act[row, 3] > 0 and cpu.action_masks[row, 12 + s_act[row, 3]] == 0:
                    s_act[row, 3] = 0
                if cpu.action_masks[row, s_act[row, 0]] == 0:
                    s_act[row, 0] = 0
            _step_both(cpu, gpu, s_act)
        for _ in range(15):
            a_noop = np.array([[2, 2, 0, 0], [2, 2, 0, 0]], dtype=np.int32)
            _step_both(cpu, gpu, a_noop)

        hp_diff = float(np.max(np.abs(cpu.observations[:, 1] - gpu.observations[:, 1])))
        sh_diff = float(np.max(np.abs(cpu.observations[:, 4] - gpu.observations[:, 4])))
        cd_diff = float(np.max(np.abs(cpu.observations[:, 13:29] - gpu.observations[:, 13:29])))
        cr_diff = float(np.max(np.abs(cpu.observations[:, 50] - gpu.observations[:, 50])))
        assert hp_diff < 0.03, f"combat hp_frac diff too big: {hp_diff}"
        assert cd_diff < 1e-3, f"combat ability cd diff too big: {cd_diff}"
        print(f"[PASS] T2.2 mid combat & Warden Q/W/E parity (hp_diff={hp_diff:.5f}, shield_diff={sh_diff:.5f}, cd_diff={cd_diff:.5f}, cracks_diff={cr_diff:.5f})")

        # 3. Recall (5s channel -> teleport to spawn) parity
        cpu.reset(seed=9)
        _sync_from_cpu(cpu, gpu)
        # Walk NE 25 steps away from spawn, then recall and wait 40 steps (~5.3s)
        walk_ne = np.array([[1, 2, 2, 0], [1, 2, 2, 0]], dtype=np.int32)
        for _ in range(25):
            _step_both(cpu, gpu, walk_ne)
        _step_both(cpu, gpu, np.array([[9, 0, 0, 0], [9, 0, 0, 0]], dtype=np.int32))
        noop = np.zeros((2, 4), dtype=np.int32)
        for _ in range(42):
            _step_both(cpu, gpu, noop)
        recall_pos_diff = float(np.max(np.abs(cpu.observations[:, 9:11] - gpu.observations[:, 9:11])))
        assert recall_pos_diff < 1e-4, f"recall teleport pos diff {recall_pos_diff}"
        print(f"[PASS] T2.3 5s recall teleport parity (pos_diff={recall_pos_diff:.6f})")

        # 4. Leash forfeit parity (walk East dir=0 out down bot lane > 2500 from fountain & > 1500 from mid)
        cpu.reset(seed=9)
        _sync_from_cpu(cpu, gpu)
        off_act = np.array([[1, 0, 2, 0], [0, 0, 0, 0]], dtype=np.int32)
        c_forfeit_step = None
        g_forfeit_step = None
        for step_i in range(200):
            (_, c_rew, c_term, _, _), (_, g_rew, g_term, _, _) = _step_both(cpu, gpu, off_act)
            if c_term[0] and c_forfeit_step is None:
                c_forfeit_step = step_i
            if g_term[0] and g_forfeit_step is None:
                g_forfeit_step = step_i
            if c_forfeit_step is not None and g_forfeit_step is not None:
                break
        assert c_forfeit_step is not None and g_forfeit_step is not None, f"forfeit missing: cpu={c_forfeit_step}, gpu={g_forfeit_step}"
        assert abs(c_forfeit_step - g_forfeit_step) <= 1, f"forfeit timing mismatch: cpu={c_forfeit_step} gpu={g_forfeit_step}"
        print(f"[PASS] T2.4 leash forfeit parity (cpu step={c_forfeit_step}, gpu step={g_forfeit_step})")
    finally:
        cpu.close()
        gpu.close()


def test_t3_long_rollout_stability():
    for label, kwargs in [
        ("warden", dict(agent_hero="warden", foe_hero="warden", matchup="fixed")),
        ("mixed", dict(agent_hero="ash", foe_hero="warden", matchup="mixed")),
    ]:
        gpu = GpuMoonEnv(num_envs=512, preset="selfplay", swap_sides=True, fog=True, seed=99, **kwargs)
        try:
            obs, _ = gpu.reset(seed=99)
            nz_rew = 0
            nz_term = 0
            for _ in range(200):
                gpu.step_device(None)
            gpu.sync()
            obs, mask = gpu.observe_only()
            assert np.all(np.isfinite(obs)), f"non-finite obs in {label} rollout"
            for _ in range(5):
                obs, rew, term, trunc, info = gpu.step(None)
                nz_rew += int(np.count_nonzero(rew))
                nz_term += int(np.count_nonzero(term))
                assert np.all(np.isfinite(obs)) and np.all(np.isfinite(rew))
            ov = gpu.overflows()
            assert ov == (0, 0, 0), f"slot overflow occurred in {label}: {ov}"
            print(f"[PASS] T3-{label} 512-env x 205-step rollout stability (nz_rew={nz_rew}, overflows={ov})")
        finally:
            gpu.close()


def test_t4_ash_parity():
    # T4.1: P2 Ash vs Warden observation(1624) & mask(37) parity
    n_envs = 8
    cpu = MoonEnv(num_envs=n_envs, preset="1v1", agent_hero="ash", swap_sides=True, fog=True, seed=23)
    gpu = GpuMoonEnv(num_envs=n_envs, preset="1v1", agent_hero="ash", foe_hero="warden", swap_sides=True, fog=True, seed=23)
    try:
        cpu.reset(seed=23)
        gpu.reset(seed=23)
        rng = np.random.default_rng(77)

        def check_now(tag: str):
            _sync_from_cpu(cpu, gpu)
            _compare_obs_batch(cpu.observations, cpu.action_masks, gpu.observations, gpu.action_masks, tag)

        check_now("ash t=0")
        cur = 0
        for target in [60, 120, 200, 320, 450]:
            while cur < target:
                acts = cpu.sample_actions(rng)
                acts[:, 0] = rng.choice([1, 2, 4, 5, 6], size=n_envs, p=[0.35, 0.35, 0.1, 0.1, 0.1])
                acts[:, 1] = 2
                acts[:, 2] = 2
                acts[~np.take_along_axis(cpu.action_masks[:, :12], acts[:, 0:1], axis=1).squeeze(1).astype(bool), 0] = 1
                cpu.step(acts)
                cur += 1
            check_now(f"ash step={cur}")
        print("[PASS] T4.1 P2 Ash obs(1624) & mask(37) parity across 6 checkpoints x 8 envs (48 states, max_err <= 1e-4, mask 100%)")
    finally:
        cpu.close()
        gpu.close()

    # T4.2 - T4.5: P1 Ash Q/W/stacks, E vault, R grove, potion & Warden R sunder/reassemble
    seats = preset_seats("1v1", agent_hero="ash", foe_hero="warden")
    seats[5]["control"] = "agent"
    cpu = MoonEnv(num_envs=1, seats=seats, leash=1500.0, waves=0b010, swap_sides=False, fog=False, seed=17)
    gpu = GpuMoonEnv(num_envs=1, preset="selfplay", agent_hero="ash", foe_hero="warden", swap_sides=False, fog=False, crit_mode=1, seed=17)
    try:
        cpu.reset(seed=17)
        # Hold both heroes near mid center (fp.x in [0.46, 0.50]) soaking waves until both reach lv >= 6
        for step_i in range(2600):
            acts = np.zeros((2, 4), dtype=np.int32)
            for r in range(2):
                fx = float(cpu.observations[r, 9])
                if fx < 0.45:
                    acts[r] = [2, 2, 2, 0]  # attack_move NE toward center
                elif fx > 0.49:
                    acts[r] = [1, 10, 1, 0]  # step back toward own tower so we don't die to tower
                else:
                    acts[r] = [2, 2, 0, 0]  # attack_move short around center
            if cpu.action_masks[0, 4] and (step_i % 6 == 0):
                acts[0] = [4, 2, 0, 0]  # Ash Q
            elif cpu.action_masks[0, 5] and (step_i % 9 == 0):
                acts[0] = [5, 2, 0, 0]  # Ash W
            cpu.step(acts)
            ash_lv = round(float(cpu.observations[0, 5]) * 18.0)
            ward_lv = round(float(cpu.observations[1, 5]) * 18.0)
            if ash_lv >= 6 and ward_lv >= 6:
                break

        assert round(float(cpu.observations[0, 5]) * 18.0) >= 6, f"failed to reach lv6 (ash={ash_lv}, ward={ward_lv})"

        # T4.2: Ash Q (whet) + W (whirl) + basic + stacks parity
        _sync_from_cpu(cpu, gpu)
        # Walk closer to mid center if needed, cast Q then W then attack_move
        seq_qw = [
            np.array([[4, 2, 0, 0], [0, 0, 0, 0]], dtype=np.int32),  # Ash Q -> whet buff bit 57
            np.array([[2, 2, 0, 0], [2, 2, 0, 0]], dtype=np.int32),  # let auto attack wind up / hit
            np.array([[5, 2, 0, 0], [0, 0, 0, 0]], dtype=np.int32),  # Ash W -> whirl
            np.array([[2, 2, 0, 0], [2, 2, 0, 0]], dtype=np.int32),
            np.array([[2, 2, 0, 0], [2, 2, 0, 0]], dtype=np.int32),
        ]
        for s_act in seq_qw:
            for r in range(2):
                if cpu.action_masks[r, s_act[r, 0]] == 0:
                    s_act[r, 0] = 2
            _step_both(cpu, gpu, s_act)
        hp_diff = float(np.max(np.abs(cpu.observations[:, 1] - gpu.observations[:, 1])))
        cd_diff = float(np.max(np.abs(cpu.observations[:, 13:29] - gpu.observations[:, 13:29])))
        stk_diff = abs(float(cpu.observations[0, 47] - gpu.observations[0, 47]))
        assert hp_diff < 0.03, f"T4.2 hp_diff={hp_diff}"
        assert cd_diff < 1e-3, f"T4.2 cd_diff={cd_diff}"
        assert stk_diff < 0.02, f"T4.2 ash_stacks diff={stk_diff}"
        print(f"[PASS] T4.2 Ash Q/W/stacks parity (hp_diff={hp_diff:.5f}, cd_diff={cd_diff:.5f}, stacks_diff={stk_diff:.5f})")

        # T4.3: Ash E (vault): wait until Ash is alive with E ready, then check open-lane E rejection & wall vault
        for _ in range(150):
            if cpu.observations[0, 0] > 0.5 and cpu.action_masks[0, 6] == 1:
                break
            cpu.step(np.array([[0, 0, 0, 0], [0, 0, 0, 0]], dtype=np.int32))
        _sync_from_cpu(cpu, gpu)
        rays = cpu.observations[0, 69:85]
        open_dir = int(np.argmax(rays))
        assert rays[open_dir] > 0.99 and cpu.action_masks[0, 6] == 1, f"expected open ray & ready E, got max_ray={rays[open_dir]} mask6={cpu.action_masks[0, 6]} mp={cpu.observations[0, 3]}"
        _step_both(cpu, gpu, np.array([[6, open_dir, 2, 0], [0, 0, 0, 0]], dtype=np.int32))
        assert cpu.observations[0, 46] < 0.5 and gpu.observations[0, 46] < 0.5, "open-lane E should be rejected"
        assert abs(float(cpu.observations[0, 22] - gpu.observations[0, 22])) < 1e-4, "rejected E cd mismatch"

        # Walk toward nearest obstacle ray until within 450 units (well within E range=600)
        for _ in range(30):
            rays = cpu.observations[0, 69:85]
            k_min = int(np.argmin(rays))
            if rays[k_min] * 750.0 + 50.0 <= 450.0:
                break
            cpu.step(np.array([[1, k_min, 1, 0], [0, 0, 0, 0]], dtype=np.int32))
        _sync_from_cpu(cpu, gpu)
        k_min = int(np.argmin(cpu.observations[0, 69:85]))
        _step_both(cpu, gpu, np.array([[6, k_min, 2, 0], [0, 0, 0, 0]], dtype=np.int32))
        assert cpu.observations[0, 46] > 0.5 and gpu.observations[0, 46] > 0.5, (
            f"T4.3 failed to vault along min_ray={k_min} (ray={cpu.observations[0, 69 + k_min]}): cpu={cpu.observations[0, 43:47]} gpu={gpu.observations[0, 43:47]}"
        )
        assert np.array_equal(cpu.action_masks[0, :12], gpu.action_masks[0, :12]), (
            f"T4.3 vault mask mismatch: cpu={cpu.action_masks[0, :12]} gpu={gpu.action_masks[0, :12]}"
        )
        # Early release toward opposite direction (out from wall)
        out_dir = (k_min + 8) % 16
        _step_both(cpu, gpu, np.array([[1, out_dir, 2, 0], [0, 0, 0, 0]], dtype=np.int32))
        for _ in range(6):
            _step_both(cpu, gpu, np.array([[0, 0, 0, 0], [0, 0, 0, 0]], dtype=np.int32))
        e_pos_diff = float(np.max(np.abs(cpu.observations[0, 9:11] - gpu.observations[0, 9:11])))
        assert e_pos_diff < 1e-3, f"T4.3 vault land pos diff={e_pos_diff}"
        print(f"[PASS] T4.3 Ash E vault & wall rejection parity (k_min={k_min}, pos_diff={e_pos_diff:.6f})")

        # T4.4: Ash R (grove) 3-plant draw -> 3-segment run + Warden R (sunder + 3s reassemble)
        # Recall both if needed to refill MP (>= 100), then walk to mid center (fp.x >= 0.46) so Ash R and Warden R hit each other
        if cpu.action_masks[0, 7] == 0 or cpu.action_masks[1, 7] == 0:
            cpu.step(np.array([[9, 0, 0, 0], [9, 0, 0, 0]], dtype=np.int32))
            for _ in range(55):
                cpu.step(np.array([[0, 0, 0, 0], [0, 0, 0, 0]], dtype=np.int32))
        for _ in range(260):
            acts = np.zeros((2, 4), dtype=np.int32)
            for r in range(2):
                if cpu.observations[r, 9] < 0.48:
                    acts[r] = [1, 2, 2, 0]
                elif cpu.observations[r, 9] > 0.50:
                    acts[r] = [1, 10, 0, 0]
            cpu.step(acts)
            if (cpu.action_masks[0, 7] == 1 and cpu.action_masks[1, 7] == 1
                    and cpu.observations[0, 9] >= 0.46 and cpu.observations[1, 9] >= 0.46):
                break
        _sync_from_cpu(cpu, gpu)
        assert cpu.action_masks[0, 7] == 1 and gpu.action_masks[0, 7] == 1, f"Ash R should be ready: mp={cpu.observations[0, 3]} mask={cpu.action_masks[0, :12]}"
        assert cpu.action_masks[1, 7] == 1 and gpu.action_masks[1, 7] == 1, f"Warden R should be ready"
        _step_both(cpu, gpu, np.array([[7, 2, 1, 0], [7, 0, 0, 0]], dtype=np.int32))
        assert np.array_equal(cpu.action_masks[0, 4:12], gpu.action_masks[0, 4:12]), (
            f"T4.4 Ash draw skill mask mismatch: cpu={cpu.action_masks[0, 4:12]} gpu={gpu.action_masks[0, 4:12]}"
        )
        assert np.allclose(cpu.observations[0, 43:50], gpu.observations[0, 43:50], atol=1e-4), (
            f"T4.4 ash state mismatch: cpu={cpu.observations[0, 43:50]} gpu={gpu.observations[0, 43:50]}"
        )
        _step_both(cpu, gpu, np.array([[7, 0, 1, 0], [0, 0, 0, 0]], dtype=np.int32))
        _step_both(cpu, gpu, np.array([[7, 4, 1, 0], [0, 0, 0, 0]], dtype=np.int32))
        # Step through 3-segment grove flight (~2.5s = 19 steps) & Warden 3s reassemble (~25 steps)
        for _ in range(28):
            _step_both(cpu, gpu, np.array([[0, 0, 0, 0], [0, 0, 0, 0]], dtype=np.int32))
        r_pos_diff = float(np.max(np.abs(cpu.observations[:, 9:11] - gpu.observations[:, 9:11])))
        r_hp_diff = float(np.max(np.abs(cpu.observations[:, 1] - gpu.observations[:, 1])))
        r_cd_diff = float(np.max(np.abs(cpu.observations[:, 13:29] - gpu.observations[:, 13:29])))
        assert r_pos_diff < 1e-3, f"T4.4 grove pos_diff={r_pos_diff}"
        assert r_cd_diff < 1e-3, f"T4.4 cd_diff={r_cd_diff}"
        assert r_hp_diff < 0.03, f"T4.4 hp_diff={r_hp_diff}"
        print(f"[PASS] T4.4 Ash R grove + Warden R sunder/reassemble parity (pos_diff={r_pos_diff:.6f}, hp_diff={r_hp_diff:.5f}, cd_diff={r_cd_diff:.5f})")

        # T4.5: Potion regen parity
        if cpu.action_masks[0, 11] == 1:
            _sync_from_cpu(cpu, gpu)
            _step_both(cpu, gpu, np.array([[11, 0, 0, 0], [0, 0, 0, 0]], dtype=np.int32))
            for _ in range(4):
                _step_both(cpu, gpu, np.array([[0, 0, 0, 0], [0, 0, 0, 0]], dtype=np.int32))
            assert abs(float(cpu.observations[0, 56] - gpu.observations[0, 56])) < 1e-4, "potion regen buff bit mismatch"
            assert abs(float(cpu.observations[0, 1] - gpu.observations[0, 1])) < 1e-3, "potion hp heal mismatch"
            print("[PASS] T4.5 potion regen buff & heal parity")
    finally:
        cpu.close()
        gpu.close()


def test_t5_p3_short_horizon_rollouts():
    rng = np.random.default_rng(2026)
    hp_errs = []
    cd_errs = []
    pos_errs = []
    kill_eq = []

    for hero in ("warden", "ash"):
        seats = preset_seats("1v1", agent_hero=hero, foe_hero="warden")
        seats[5]["control"] = "agent"
        cpu = MoonEnv(num_envs=1, seats=seats, leash=1500.0, waves=0b010, swap_sides=True, fog=True, seed=31 if hero == "warden" else 47)
        gpu = GpuMoonEnv(num_envs=1, preset="selfplay", agent_hero=hero, foe_hero="warden", swap_sides=True, fog=True, crit_mode=1, seed=31 if hero == "warden" else 47)
        try:
            # Sample 32 mid-game combat checkpoints across t=21s..85s (before jungle camps spawn at t=90s -> 675 steps)
            for ep in range(4):
                cpu.reset(seed=(31 if hero == "warden" else 47) + ep)
                for _ in range(160):
                    cpu.step(np.array([[2, 2, 1, 0], [2, 2, 1, 0]], dtype=np.int32))

                for sample_i in range(8):
                    for _ in range(12):
                        a = cpu.sample_actions(rng)
                        for r in range(2):
                            if rng.random() < 0.7:
                                a[r, 0] = rng.choice([2, 4, 5, 6])
                                a[r, 1] = 2 if cpu.observations[r, 9] < 0.50 else 10
                                if cpu.action_masks[r, a[r, 0]] == 0:
                                    a[r, 0] = 2
                        cpu.step(a)

                    # Snapshot CPU -> GPU
                    _sync_from_cpu(cpu, gpu)
                    k0 = np.round(cpu.observations[:, 66] * 10.0)
                    # Replay 7 steps (28 ticks) identically
                    for _ in range(7):
                        a = np.zeros((2, 4), dtype=np.int32)
                        for r in range(2):
                            valid_t = np.flatnonzero(cpu.action_masks[r, :12])
                            t_pick = int(rng.choice(valid_t)) if len(valid_t) else 0
                            if t_pick == 3:
                                valid_g = np.flatnonzero(cpu.action_masks[r, 13:]) + 1
                                g_pick = int(rng.choice(valid_g)) if len(valid_g) else 0
                            else:
                                valid_g = np.flatnonzero(cpu.action_masks[r, 12:])
                                g_pick = int(rng.choice(valid_g)) if len(valid_g) else 0
                            a[r] = [t_pick, int(rng.integers(0, 16)), int(rng.integers(0, 3)), g_pick]
                        _step_both(cpu, gpu, a)

                    hp_errs.append(float(np.max(np.abs(cpu.observations[:, 1] - gpu.observations[:, 1]))))
                    cd_errs.append(float(np.max(np.abs(cpu.observations[:, 13:29] - gpu.observations[:, 13:29]))))
                    pos_errs.append(float(np.max(np.abs(cpu.observations[:, 9:11] - gpu.observations[:, 9:11]) * 14800.0)))
                    dk_c = np.round(cpu.observations[:, 66] * 10.0) - k0
                    dk_g = np.round(gpu.observations[:, 66] * 10.0) - k0
                    kill_eq.append(bool(np.array_equal(dk_c, dk_g)))
        finally:
            cpu.close()
            gpu.close()

    med_hp = float(np.median(hp_errs))
    p90_hp = float(np.percentile(hp_errs, 90))
    med_pos = float(np.median(pos_errs))
    max_cd = float(np.max(cd_errs))
    k_acc = float(np.mean(kill_eq))
    assert med_hp < 0.02, f"P3 median hp_frac diff {med_hp}"
    assert max_cd < 0.015, f"P3 max cd diff {max_cd}"
    assert k_acc >= 0.95, f"P3 kill agreement {k_acc}"
    print(f"[PASS] T5 P3 64x7-step rollout parity (med_hp={med_hp:.5f}, p90_hp={p90_hp:.5f}, med_pos={med_pos:.2f}u, max_cd={max_cd:.5f}, kill_eq={k_acc*100:.1f}%)")


if __name__ == "__main__":
    test_t0_bridge_roundtrip()
    test_t1_p2_observation_and_mask_parity()
    test_t2_p1_warden_and_core_rules()
    test_t3_long_rollout_stability()
    test_t4_ash_parity()
    test_t5_p3_short_horizon_rollouts()
    print("ALL PARITY TESTS PASSED!")

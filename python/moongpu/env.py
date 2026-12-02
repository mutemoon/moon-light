"""CUDA-accelerated vectorised 月境 environment compatible with moonrl.MoonEnv."""

from __future__ import annotations

import ctypes
import os
from pathlib import Path
from typing import Any

import numpy as np

from ._build import load_moongpu

_ROOT = Path(__file__).resolve().parents[2]

OBS_N = 1624
MASK_N = 37
STAT_N = 17
ACTION_DIMS = np.array([12, 16, 3, 25], dtype=np.int64)
STAT_NAMES = [
    "return", "steps", "win", "kills", "deaths", "assists", "cs", "gold",
    "dealt", "taken", "minutes", "level", "off_lane", "forfeit",
    "taken_hero", "taken_tower", "taken_other",
]
ACTION_NAMES = [
    "noop", "move", "attack_move", "attack", "q", "w", "e", "r",
    "blink", "recall", "stop", "potion",
]
DEFAULT_REWARD = {
    "win": 10.0,
    "kill": 1.0,
    "death": -1.0,
    "assist": 0.5,
    "tower": 1.0,
    "tower_lost": -1.0,
    "gold": 0.002,
    "xp": 0.0005,
    "dealt": 0.001,
    "taken": -0.0005,
    "off_lane": -0.02,
}


class _SimConfigC(ctypes.Structure):
    _fields_ = [
        ("frameskip", ctypes.c_int32),
        ("max_ticks", ctypes.c_int32),
        ("view", ctypes.c_float),
        ("leash", ctypes.c_float),
        ("leash_grace", ctypes.c_float),
        ("swap_sides", ctypes.c_int32),
        ("fog", ctypes.c_int32),
        ("hero0", ctypes.c_int32),
        ("hero1", ctypes.c_int32),
        ("crit_mode", ctypes.c_int32),
        ("reward", ctypes.c_float * 11),
        ("matchup_mode", ctypes.c_int32),
    ]


class _DevicePtrsC(ctypes.Structure):
    _fields_ = [
        ("obs_d", ctypes.c_void_p),
        ("mask_d", ctypes.c_void_p),
        ("actions_d", ctypes.c_void_p),
        ("rewards_d", ctypes.c_void_p),
        ("terminals_d", ctypes.c_void_p),
        ("truncations_d", ctypes.c_void_p),
        ("stats_d", ctypes.c_void_p),
    ]


class _CudaArrayView:
    """Zero-copy __cuda_array_interface__ view (consumed directly by torch.as_tensor(..., device='cuda'))."""

    def __init__(self, ptr: int, shape: tuple[int, ...], typestr: str):
        self.__cuda_array_interface__ = {
            "shape": shape,
            "typestr": typestr,
            "data": (int(ptr), False),
            "version": 3,
        }


def _hero_id(name: str) -> int:
    if name == "warden":
        return 0
    if name == "ash":
        return 1
    raise ValueError(f"moongpu v1 supports 'warden' and 'ash', got {name!r}")


class GpuMoonEnv:
    """CUDA-accelerated 1v1 mid-lane MoonEnv compatible with moonrl.MoonEnv."""

    def __init__(
        self,
        num_envs: int = 1024,
        frameskip: int = 4,
        preset: str = "1v1",
        max_minutes: float = 30.0,
        fog: bool = True,
        swap_sides: bool = True,
        reward: dict[str, float] | None = None,
        leash: float = 1500.0,
        leash_grace: float = 5.0,
        agent_hero: str = "warden",
        foe_hero: str = "warden",
        crit_mode: int = 0,
        matchup: str = "fixed",
        seed: int = 1,
        static_path: str | os.PathLike | None = None,
    ):
        if preset not in ("1v1", "selfplay"):
            raise ValueError(f"moongpu supports preset '1v1' or 'selfplay', got {preset!r}")
        if matchup not in ("fixed", "mixed"):
            raise ValueError(f"moongpu supports matchup 'fixed' or 'mixed', got {matchup!r}")

        self.lib = load_moongpu()
        s_stat = ctypes.c_size_t()
        s_state = ctypes.c_size_t()
        self.lib.mgpu_struct_sizes(ctypes.byref(s_stat), ctypes.byref(s_state))
        self.state_size = int(s_state.value)

        spath = Path(static_path) if static_path else (_ROOT / "zig-out" / "rl" / "static.bin")
        if not spath.exists():
            raise FileNotFoundError(f"{spath} not found; run `zig build rl-export` first")
        static_bytes = spath.read_bytes()
        if len(static_bytes) != int(s_stat.value):
            raise RuntimeError(f"static.bin size {len(static_bytes)} != StaticData {s_stat.value}; run `zig build rl-export`")

        self.num_envs_native = int(num_envs)
        self.agents_per_env = 1 if preset == "1v1" else 2
        self.num_agents = self.num_envs_native * self.agents_per_env
        self.obs_size = OBS_N
        self.action_dims = ACTION_DIMS.copy()
        self.stat_names = list(STAT_NAMES)
        self.action_names = list(ACTION_NAMES)
        self.frameskip = int(frameskip)

        rew_dict = dict(DEFAULT_REWARD)
        if reward:
            rew_dict.update(reward)
        rew_order = ["win", "kill", "death", "assist", "tower", "tower_lost", "gold", "xp", "dealt", "taken", "off_lane"]

        cfg = _SimConfigC()
        cfg.frameskip = int(frameskip)
        cfg.max_ticks = int(max_minutes * 60.0 * 30.0)
        cfg.view = 2000.0
        cfg.leash = float(leash)
        cfg.leash_grace = float(leash_grace)
        cfg.swap_sides = 1 if swap_sides else 0
        cfg.fog = 1 if fog else 0
        cfg.hero0 = _hero_id(agent_hero)
        cfg.hero1 = _hero_id(foe_hero)
        cfg.crit_mode = int(crit_mode)
        cfg.matchup_mode = 1 if matchup == "mixed" else 0
        for idx, name in enumerate(rew_order):
            cfg.reward[idx] = float(rew_dict[name])

        self._static_buf = ctypes.create_string_buffer(static_bytes, len(static_bytes))
        self._h = self.lib.mgpu_create(
            ctypes.cast(self._static_buf, ctypes.c_void_p),
            len(static_bytes),
            self.num_envs_native,
            self.agents_per_env,
            ctypes.byref(cfg),
        )
        if not self._h:
            raise RuntimeError("mgpu_create failed")

        n = self.num_agents
        self.observations = np.zeros((n, OBS_N), np.float32)
        self.action_masks = np.zeros((n, MASK_N), np.uint8)
        self.actions = np.zeros((n, 4), np.int32)
        self.rewards = np.zeros(n, np.float32)
        self.terminals = np.zeros(n, np.bool_)
        self.truncations = np.zeros(n, np.bool_)
        self.stats = np.zeros((n, STAT_N), np.float32)
        self._seed = int(seed)

        self._ptrs = _DevicePtrsC()
        self.lib.mgpu_get_device_ptrs(self._h, ctypes.byref(self._ptrs))

    def _f32_p(self, a: np.ndarray) -> ctypes.POINTER(ctypes.c_float):
        return a.ctypes.data_as(ctypes.POINTER(ctypes.c_float))

    def _u8_p(self, a: np.ndarray) -> ctypes.POINTER(ctypes.c_uint8):
        return a.ctypes.data_as(ctypes.POINTER(ctypes.c_uint8))

    def _i32_p(self, a: np.ndarray) -> ctypes.POINTER(ctypes.c_int32):
        return a.ctypes.data_as(ctypes.POINTER(ctypes.c_int32))

    def reset(self, seed: int | None = None):
        s = self._seed if seed is None else int(seed)
        self.lib.mgpu_reset(self._h, s)
        self.lib.mgpu_observe_only(self._h, self._f32_p(self.observations), self._u8_p(self.action_masks))
        self.rewards.fill(0)
        self.terminals.fill(False)
        self.truncations.fill(False)
        return self.observations, {}

    def step(self, actions: np.ndarray | None):
        act_p = None
        if actions is not None:
            arr = np.asarray(actions, dtype=np.int32)
            if not arr.flags["C_CONTIGUOUS"]:
                arr = np.ascontiguousarray(arr)
            np.copyto(self.actions, arr)
            act_p = self._i32_p(self.actions)
        self.lib.mgpu_step_host(
            self._h,
            act_p,
            self._f32_p(self.observations),
            self._u8_p(self.action_masks),
            self._f32_p(self.rewards),
            self._u8_p(self.terminals),
            self._u8_p(self.truncations),
            self._f32_p(self.stats),
        )
        done = np.flatnonzero(self.terminals | self.truncations)
        info: dict[str, Any] = {}
        if len(done) > 0:
            info["episode_rows"] = done
            info["episode"] = dict(zip(self.stat_names, self.stats[done].mean(axis=0).tolist()))
        return self.observations, self.rewards, self.terminals, self.truncations, info

    def step_device(self, actions_gpu: Any = None):
        ptr = None
        if actions_gpu is not None:
            if hasattr(actions_gpu, "data_ptr"):
                ptr = ctypes.c_void_p(int(actions_gpu.data_ptr()))
            elif hasattr(actions_gpu, "__cuda_array_interface__"):
                ptr = ctypes.c_void_p(int(actions_gpu.__cuda_array_interface__["data"][0]))
            else:
                ptr = ctypes.c_void_p(int(actions_gpu))
        self.lib.mgpu_step_device(self._h, ptr)

    def sync(self):
        self.lib.mgpu_sync(self._h)

    def gpu_arrays(self) -> dict[str, _CudaArrayView]:
        n = self.num_agents
        p = self._ptrs
        return {
            "observations": _CudaArrayView(p.obs_d, (n, OBS_N), "<f4"),
            "action_masks": _CudaArrayView(p.mask_d, (n, MASK_N), "|u1"),
            "actions": _CudaArrayView(p.actions_d, (n, 4), "<i4"),
            "rewards": _CudaArrayView(p.rewards_d, (n,), "<f4"),
            "terminals": _CudaArrayView(p.terminals_d, (n,), "|u1"),
            "truncations": _CudaArrayView(p.truncations_d, (n,), "|u1"),
            "stats": _CudaArrayView(p.stats_d, (n, STAT_N), "<f4"),
        }

    def import_state(self, env_idx: int, state_bytes: bytes):
        buf = ctypes.create_string_buffer(state_bytes, len(state_bytes))
        rc = self.lib.mgpu_import_state(self._h, env_idx, buf, len(state_bytes))
        if rc != 0:
            raise ValueError(f"mgpu_import_state failed ({rc})")

    def export_state(self, env_idx: int) -> bytes:
        buf = ctypes.create_string_buffer(self.state_size)
        rc = self.lib.mgpu_export_state(self._h, env_idx, buf, self.state_size)
        if rc != 0:
            raise ValueError(f"mgpu_export_state failed ({rc})")
        return buf.raw

    def observe_only(self):
        self.lib.mgpu_observe_only(self._h, self._f32_p(self.observations), self._u8_p(self.action_masks))
        return self.observations, self.action_masks

    def step_ticks(self, env_idx: int, ticks: int):
        self.lib.mgpu_step_ticks(self._h, env_idx, ticks)

    def overflows(self) -> tuple[int, int, int]:
        m, p, d = ctypes.c_uint64(), ctypes.c_uint64(), ctypes.c_uint64()
        self.lib.mgpu_get_overflows(self._h, ctypes.byref(m), ctypes.byref(p), ctypes.byref(d))
        return int(m.value), int(p.value), int(d.value)

    def close(self):
        if getattr(self, "_h", None):
            self.lib.mgpu_destroy(self._h)
            self._h = None

    def __del__(self):
        self.close()

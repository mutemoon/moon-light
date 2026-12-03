"""Vectorised 月境 environment: many matches stepped in parallel by native worker threads.

Every buffer below is a numpy array the native side writes into directly (no copies). Agents of all matches are
flattened into one batch axis (PufferLib style): row = env * agents_per_env + agent. See docs/rl.md.

    env = MoonEnv(num_envs=64)            # 隙 (agent) + 4 bot 磐 vs 5 bot 磐
    obs, info = env.reset(seed=1)
    obs, rew, term, trunc, info = env.step(actions)   # actions: int32 [num_agents, 4]
    env.action_masks                       # uint8 [num_agents, 12 + 1 + ent_k], refreshed every step

Returned arrays are the live buffers: copy them if you keep them past the next step.
"""

from __future__ import annotations

import ctypes
import json
import os
from pathlib import Path

import numpy as np

try:
    import gymnasium as gym
except ImportError:  # spaces are optional
    gym = None

__all__ = ["MoonEnv", "preset_seats", "load_library"]

_ROOT = Path(__file__).resolve().parents[2]


def load_library(path: str | os.PathLike | None = None) -> ctypes.CDLL:
    """libmoonrl from `path`, $MOONRL_LIB, or zig-out/lib of this checkout (`zig build rl`)."""
    if path is None:
        path = os.environ.get("MOONRL_LIB")
    if path is None:
        for rel in (
            ("lib", "libmoonrl.dylib"),
            ("lib", "libmoonrl.so"),
            ("lib", "moonrl.dll"),
            ("bin", "moonrl.dll"),
        ):
            p = _ROOT / "zig-out" / rel[0] / rel[1]
            if p.exists():
                path = p
                break
    if path is None:
        raise FileNotFoundError("libmoonrl not found: run `zig build rl` or set MOONRL_LIB")
    lib = ctypes.CDLL(str(path))  # CDLL releases the GIL during calls
    vp, u64 = ctypes.c_void_p, ctypes.c_uint64
    lib.moon_describe.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_size_t]
    lib.moon_describe.restype = ctypes.c_int64
    lib.moon_create.argtypes = [ctypes.c_char_p] + [vp] * 7
    lib.moon_create.restype = vp
    lib.moon_reset.argtypes = [vp, u64]
    for f in (lib.moon_step, lib.moon_step_async, lib.moon_step_wait, lib.moon_destroy):
        f.argtypes = [vp]
        f.restype = None
    if hasattr(lib, "moon_state_size"):
        lib.moon_state_size.argtypes = []
        lib.moon_state_size.restype = ctypes.c_size_t
        lib.moon_export_state.argtypes = [vp, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_size_t]
        lib.moon_export_state.restype = ctypes.c_int64
    return lib


def preset_seats(name: str = "5v5", agent_hero: str = "ash", foe_hero: str = "warden", ally_hero: str = "warden") -> list[dict]:
    """Seats 0-4 are one team, 5-9 the other; seat 0 and seat 5 play mid.

    5v5:      agent in seat 0, bots everywhere else.
    1v1:      agent mid against one bot mid; other seats empty (waves still march in all lanes).
    selfplay: an agent mid on each side, bots elsewhere.
    """
    seats = [{"control": "bot", "hero": ally_hero} for _ in range(5)] + [{"control": "bot", "hero": foe_hero} for _ in range(5)]
    seats[0] = {"control": "agent", "hero": agent_hero}
    if name == "1v1":
        for i in (1, 2, 3, 4, 6, 7, 8, 9):
            seats[i]["control"] = "none"
    elif name == "selfplay":
        seats[5] = {"control": "agent", "hero": foe_hero}
    elif name != "5v5":
        raise ValueError(f"unknown preset {name!r}")
    return seats


class MoonEnv:
    """Gymnasium-style vector env over all agents of `num_envs` matches (auto-reset in the same step)."""

    def __init__(
        self,
        num_envs: int = 64,
        threads: int = 0,
        frameskip: int = 4,
        preset: str = "5v5",
        seats: list[dict] | None = None,
        max_minutes: float = 30,
        fog: bool = True,
        swap_sides: bool = True,
        reward: dict | None = None,
        leash: float | None = None,
        leash_grace: float = 5,
        waves: int | None = None,
        foe_power: float = 1.0,
        agent_hero: str = "ash",
        teacher: bool = False,
        seed: int = 1,
        record: int = 0,
        record_dir: str | os.PathLike = "replays",
        lib: ctypes.CDLL | str | None = None,
        solo_kills: int = 0,
        solo_towers: int = 0,
        solo_cs: int = 0,
        leash_self_only: bool = False,
        start_level: int = 1,
        start_gold: float = 0.0,
        spawn_mid: float = 0.0,
        start_hp_min: float = 1.0,
    ):
        """`record`: write the first `record` matches of every row as replays into `record_dir` (one
        `r<row>-e<episode>-<win|loss|draw>.moonrep` each); watch them with `zig build run -- --replay <file or dir>`."""
        self.lib = lib if isinstance(lib, ctypes.CDLL) else load_library(lib)
        self.config = {
            "num_envs": num_envs,
            "threads": threads,
            "frameskip": frameskip,
            "max_minutes": max_minutes,
            "seats": seats if seats is not None else preset_seats(preset, agent_hero=agent_hero),
            "fog": fog,
            "swap_sides": swap_sides,
            "seed": seed,
            "reward": reward or {},
            # 1v1 means laning against the bot mid: 15 m from the mid lane's centre line, base excepted
            "leash": (1500.0 if preset == "1v1" and seats is None else 0.0) if leash is None else float(leash),
            "leash_grace": leash_grace,
            "foe_power": foe_power,
            "teacher": teacher,  # bot brain plays the agent seats; env.actions holds its encoded orders after each step
            "waves": (0b010 if preset == "1v1" and seats is None else 0b111) if waves is None else int(waves),  # 1v1: mid waves only
            "record": record,
            "record_dir": str(record_dir),
            "solo_kills": int(solo_kills),
            "solo_towers": int(solo_towers),
            "solo_cs": int(solo_cs),
            "leash_self_only": bool(leash_self_only),
            "start_level": int(start_level),
            "start_gold": float(start_gold),
            "spawn_mid": float(spawn_mid),
            "start_hp_min": float(start_hp_min),
        }
        cfg = json.dumps(self.config).encode()
        out = ctypes.create_string_buffer(1 << 14)
        if self.lib.moon_describe(cfg, out, len(out)) < 0:
            raise ValueError(out.value.decode())
        self.layout = json.loads(out.value)
        L = self.layout
        self.num_envs_native = num_envs
        self.agents_per_env = L["agents_per_env"]
        if self.agents_per_env == 0:
            raise ValueError("no seat has control 'agent'")
        n = num_envs * self.agents_per_env
        self.num_agents = n
        self.obs_size = L["obs"]
        self.action_dims = np.array(L["action_dims"], np.int64)
        self.stat_names = L["stats"]
        self.action_names = L["actions"]

        self.observations = np.zeros((n, L["obs"]), np.float32)
        self.action_masks = np.zeros((n, L["mask"]), np.uint8)
        self.actions = np.zeros((n, 4), np.int32)
        self.rewards = np.zeros(n, np.float32)
        self.terminals = np.zeros(n, np.bool_)
        self.truncations = np.zeros(n, np.bool_)
        self.stats = np.zeros((n, len(self.stat_names)), np.float32)
        bufs = [a.ctypes.data for a in (self.observations, self.action_masks, self.actions, self.rewards, self.terminals, self.truncations, self.stats)]
        self._h = self.lib.moon_create(cfg, *bufs)
        if not self._h:
            raise RuntimeError("moon_create failed")
        self._seed = seed
        self._pending = False

        if gym is not None:
            from gymnasium.vector.utils import batch_space

            self.single_observation_space = gym.spaces.Box(-np.inf, np.inf, (L["obs"],), np.float32)
            self.single_action_space = gym.spaces.MultiDiscrete(self.action_dims)
            self.observation_space = batch_space(self.single_observation_space, n)
            self.action_space = batch_space(self.single_action_space, n)
        self.num_envs = n  # gymnasium / PufferLib meaning: rows of the batch
        self.emulated = None
        self.render_mode = None

    # ------------------------------------------------------------ gym API

    def reset(self, seed: int | None = None):
        self._finish()
        if seed is not None:
            self._seed = seed
        self.lib.moon_reset(self._h, ctypes.c_uint64(self._seed))
        self.rewards[:] = 0
        self.terminals[:] = False
        self.truncations[:] = False
        return self.observations, {}

    def step(self, actions):
        self.send(actions)
        return self.recv()

    def send(self, actions):
        """Starts the step and returns at once; leave the buffers alone until `recv`."""
        self._finish()
        if actions is not self.actions:
            np.copyto(self.actions, actions, casting="unsafe")
        self.lib.moon_step_async(self._h)
        self._pending = True

    def recv(self):
        self._finish()
        return self.observations, self.rewards, self.terminals, self.truncations, self._infos()

    def _finish(self):
        if self._pending:
            self.lib.moon_step_wait(self._h)
            self._pending = False

    def _infos(self):
        done = self.terminals | self.truncations
        if not done.any():
            return {}
        rows = self.stats[done]
        return {"episode": {k: float(v) for k, v in zip(self.stat_names, rows.mean(0))}, "episodes": int(done.sum()), "episode_rows": np.flatnonzero(done)}

    def sample_actions(self, rng: np.random.Generator | None = None) -> np.ndarray:
        """Uniform random legal actions (masks respected), for tests and benchmarks."""
        rng = rng or np.random.default_rng()
        n, t = self.num_agents, self.action_dims[0]
        m = self.action_masks
        a = self.actions
        a[:, 0] = np.argmax(rng.random((n, t)) * m[:, :t], axis=1)
        a[:, 1] = rng.integers(0, self.action_dims[1], n)
        a[:, 2] = rng.integers(0, self.action_dims[2], n)
        a[:, 3] = np.argmax(rng.random((n, self.action_dims[3])) * m[:, t:], axis=1)
        return a

    def export_state(self, env_idx: int) -> bytes:
        """Exports the match state into the shared BridgeState byte layout (requires moon_export_state)."""
        self._finish()
        n = int(self.lib.moon_state_size())
        buf = ctypes.create_string_buffer(n)
        rc = self.lib.moon_export_state(self._h, int(env_idx), buf, n)
        if rc < 0:
            raise ValueError(f"moon_export_state failed for env_idx={env_idx}")
        return buf.raw

    def close(self):
        if getattr(self, "_h", None):
            self._finish()
            self.lib.moon_destroy(self._h)
            self._h = None

    def __del__(self):
        self.close()

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()

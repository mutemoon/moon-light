"""Throughput benchmark for moongpu (device-only zero-copy vs host-roundtrip)."""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

_PY_DIR = str(Path(__file__).resolve().parents[1])
if _PY_DIR not in sys.path:
    sys.path.insert(0, _PY_DIR)

from moongpu import GpuMoonEnv


def run_bench(num_envs: int, steps: int, frameskip: int, preset: str, host: bool, hero: str, matchup: str):
    env = GpuMoonEnv(
        num_envs=num_envs, frameskip=frameskip, preset=preset,
        agent_hero=hero, foe_hero="warden", matchup=matchup, seed=1,
    )
    try:
        env.reset(seed=1)
        warmup = 15
        for _ in range(warmup):
            if host:
                env.step(None)
            else:
                env.step_device(None)
        if not host:
            env.sync()

        t0 = time.perf_counter()
        for _ in range(steps):
            if host:
                env.step(None)
            else:
                env.step_device(None)
        if not host:
            env.sync()
        dt = time.perf_counter() - t0

        total_agent_steps = num_envs * env.agents_per_env * steps
        total_sim_frames = num_envs * steps * frameskip
        astep_s = total_agent_steps / dt
        frame_s = total_sim_frames / dt
        vram_mb = (num_envs * env.state_size + env.num_agents * (1624 * 4 + 37 + 16 + 4 + 2 + 17 * 4)) / (1024 * 1024)
        ov = env.overflows()
        mode = "host" if host else "device"
        tag = f"{matchup}" if matchup == "mixed" else hero
        print(
            f"[{mode}:{tag}] envs={num_envs:5d} agents={env.num_agents:5d} frameskip={frameskip} "
            f"elapsed={dt:.3f}s | {astep_s:10,.0f} agent_steps/s | {frame_s:10,.0f} sim_frames/s "
            f"| ~VRAM={vram_mb:6.1f}MB | overflows={ov}",
            flush=True,
        )
    finally:
        env.close()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--envs", type=str, default="1024,4096,8192,16384")
    p.add_argument("--steps", type=int, default=200)
    p.add_argument("--frameskip", type=int, default=4)
    p.add_argument("--preset", type=str, default="selfplay")
    p.add_argument("--hero", type=str, default="warden", choices=("warden", "ash"))
    p.add_argument("--matchup", type=str, default="fixed", choices=("fixed", "mixed"))
    p.add_argument("--host", action="store_true")
    args = p.parse_args()

    for tok in args.envs.split(","):
        n = int(tok.strip())
        run_bench(n, args.steps, args.frameskip, args.preset, args.host, args.hero, args.matchup)


if __name__ == "__main__":
    main()

"""Unified SOLO (PolicyV2 + MoonEnv) throughput benchmark for local and Google Colab.

Runs three sections and prints copy-ready Markdown tables:
  1. `sim`   : Native MoonEnv SOLO throughput (1-pool & 4-pool thread/env scaling)
  2. `model` : PolicyV2 act() inference & evaluate_seq() update microbenchmarks
  3. `e2e`   : Full Recurrent PPO SOLO loop time breakdown (sim / act / copy / upd)

Usage:
  PYTHONPATH=python python python/bench_solo.py --preset local --json zig-out/local_bench.json
  PYTHONPATH=python python python/bench_solo.py --preset colab --json /content/colab_bench.json
"""

from __future__ import annotations

import argparse
import copy
import gc
import json
import os
import platform
import sys
import time
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl import MoonEnv, solo_seats  # noqa: E402
from moonrl.policy_v2 import PolicyV2  # noqa: E402

SOLO_KW = dict(
    frameskip=4,
    waves=0b010,
    fog=True,
    swap_sides=True,
    solo_kills=1,
    solo_towers=0,
    solo_cs=0,
    spawn_mid=500.0,
    start_level=6,
    start_gold=1200.0,
    start_hp_min=0.65,
    max_minutes=2.0,
    leash=1500.0,
    leash_self_only=True,
)

MODEL_SIZES = {
    "S": (128, 48, 4),
    "M": (192, 64, 4),
    "L": (256, 64, 4),
}


def _cpu_model() -> str:
    if platform.system() == "Linux":
        try:
            for line in Path("/proc/cpuinfo").read_text().splitlines():
                if line.startswith("model name"):
                    return line.split(":", 1)[1].strip()
        except Exception:
            pass
    elif platform.system() == "Windows":
        try:
            import winreg

            with winreg.OpenKey(
                winreg.HKEY_LOCAL_MACHINE, r"HARDWARE\DESCRIPTION\System\CentralProcessor\0"
            ) as k:
                return str(winreg.QueryValueEx(k, "ProcessorNameString")[0]).strip()
        except Exception:
            pass
    return platform.processor() or platform.machine()


def _resolve_lib_path() -> str:
    env_p = os.environ.get("MOONRL_LIB")
    if env_p:
        return env_p
    root = Path(__file__).resolve().parents[1]
    for rel in (
        ("lib", "libmoonrl.dylib"),
        ("lib", "libmoonrl.so"),
        ("lib", "moonrl.dll"),
        ("bin", "moonrl.dll"),
    ):
        p = root / "zig-out" / rel[0] / rel[1]
        if p.exists():
            return str(p)
    return "unresolved"


def _has_mps() -> bool:
    return getattr(torch.backends, "mps", None) is not None and torch.backends.mps.is_available()


def _sync_device(device: torch.device) -> None:
    if device.type == "cuda":
        torch.cuda.synchronize()
    elif device.type == "mps":
        torch.mps.synchronize()


def _vram_mb(device: torch.device) -> float:
    if device.type == "cuda":
        return round(torch.cuda.max_memory_allocated(device) / (1024**2), 1)
    if device.type == "mps" and hasattr(torch.mps, "current_allocated_memory"):
        return round(torch.mps.current_allocated_memory() / (1024**2), 1)
    return 0.0


def collect_sys_info() -> dict:
    has_cuda = torch.cuda.is_available()
    has_mps = _has_mps()
    info = {
        "os": f"{platform.system()} {platform.release()}",
        "cpu": _cpu_model(),
        "cpu_cores": os.cpu_count() or 1,
        "python": platform.python_version(),
        "torch": torch.__version__,
        "cuda": torch.version.cuda if has_cuda else None,
        "mps": has_mps,
        "gpu": torch.cuda.get_device_name(0) if has_cuda else ("Apple MPS" if has_mps else "CPU only"),
        "vram_gb": round(torch.cuda.get_device_properties(0).total_memory / (1024**3), 1) if has_cuda else 0.0,
        "sm": ".".join(map(str, torch.cuda.get_device_capability(0))) if has_cuda else ("mps" if has_mps else "-"),
        "bf16": bool(has_cuda and torch.cuda.is_bf16_supported()),
        "moonrl_lib": _resolve_lib_path(),
    }
    return info


def _cleanup_cuda():
    gc.collect()
    if torch.cuda.is_available():
        torch.cuda.empty_cache()
    if _has_mps():
        torch.mps.empty_cache()


def _is_oom(exc: BaseException) -> bool:
    s = str(exc).lower()
    return isinstance(exc, torch.cuda.OutOfMemoryError) or "out of memory" in s


def _make_4pools(envs_tot: int, threads: int, mirror_frac: float = 0.67, seed: int = 1):
    n_mir = int(round(envs_tot * mirror_frac))
    n_mir = min(max(0, n_mir), envs_tot)
    if n_mir % 2 == 1:
        n_mir = n_mir + 1 if n_mir < envs_tot else n_mir - 1
    n_crs = envs_tot - n_mir
    specs = [
        ("riven", "riven", n_mir // 2),
        ("darius", "darius", n_mir - n_mir // 2),
        ("riven", "darius", n_crs // 2),
        ("darius", "riven", n_crs - n_crs // 2),
    ]
    specs = [s for s in specs if s[2] > 0]
    tot_t = threads if threads > 0 else (os.cpu_count() or 8)
    tot_e = sum(s[2] for s in specs)
    envs, meta = [], []
    used_t = 0
    for idx, (h0, h1, n_e) in enumerate(specs):
        nt = max(1, tot_t - used_t) if idx == len(specs) - 1 else max(1, round(tot_t * n_e / tot_e))
        used_t += nt
        e = MoonEnv(num_envs=n_e, seats=solo_seats(h0, h1), threads=nt, seed=seed + idx, **SOLO_KW)
        e.reset(seed=seed + idx)
        envs.append(e)
        meta.append((h0, h1, n_e, e.num_agents, nt))
    return envs, meta


def _bench_sim_one(pool_mode: str, n_envs: int, threads: int, steps: int, act_mode: str) -> dict:
    rng = np.random.default_rng(7)
    if pool_mode == "1pool":
        e = MoonEnv(
            num_envs=n_envs,
            seats=solo_seats("riven", "darius"),
            threads=threads,
            seed=11,
            **SOLO_KW,
        )
        envs = [e]
        e.reset(seed=11)
        tot_agents = e.num_agents
        pools_str = f"1 ({threads or (os.cpu_count() or 1)}t)"
    else:
        envs, meta = _make_4pools(n_envs, threads, seed=11)
        tot_agents = sum(m[3] for m in meta)
        pools_str = f"{len(envs)} ({','.join(str(m[4]) for m in meta)}t)"

    try:
        for _ in range(20):
            for e in envs:
                if act_mode == "rand":
                    e.sample_actions(rng)
                e.send(e.actions)
            for e in envs:
                e.recv()

        t0 = time.perf_counter()
        eps = 0
        for _ in range(steps):
            for e in envs:
                if act_mode == "rand":
                    e.sample_actions(rng)
                e.send(e.actions)
            for e in envs:
                _, _, _, _, info = e.recv()
                eps += info.get("episodes", 0)
        secs = time.perf_counter() - t0
    finally:
        for e in envs:
            e.close()

    agent_sps = tot_agents * steps / secs
    ticks_s = n_envs * steps * SOLO_KW["frameskip"] / secs
    return {
        "mode": f"{pool_mode}/{act_mode}",
        "envs": n_envs,
        "threads": threads if threads > 0 else (os.cpu_count() or 1),
        "pools": pools_str,
        "agent_sps": round(agent_sps),
        "ticks_s": round(ticks_s),
        "ms_step": round(secs * 1000.0 / steps, 3),
        "episodes": eps,
    }


def run_sim_section(preset: str, cpu_n: int) -> list[dict]:
    steps = 60 if preset == "quick" else 200
    rows = []
    t_cands = sorted(set([t for t in (2, 4, 8, 12, 16, 24) if t <= cpu_n] + [min(2, cpu_n), cpu_n]))

    if preset == "quick":
        configs = [
            ("1pool", 128, 2, "noop"),
            ("1pool", 192, cpu_n, "noop"),
            ("1pool", 192, cpu_n, "rand"),
            ("4pool", 192, cpu_n, "rand"),
        ]
    else:
        configs = []
        # 1-pool thread scaling at envs=192
        for th in t_cands:
            configs.append(("1pool", 192, th, "noop"))
        # 1-pool env scaling at threads=auto (noop & rand)
        for ne in (64, 128, 192, 256, 384):
            configs.append(("1pool", ne, cpu_n, "noop"))
            configs.append(("1pool", ne, cpu_n, "rand"))
        # 4-pool SOLO scaling (same layout as train_solo.py)
        for ne in (128, 192, 256, 384):
            configs.append(("4pool", ne, cpu_n, "rand"))
        # Simulated Colab CPU caps when running on higher-core hosts
        if cpu_n > 2:
            configs.append(("4pool", 192, 2, "rand"))
        if cpu_n > 12:
            configs.append(("4pool", 256, 12, "rand"))

    # Deduplicate keeping order
    seen = set()
    uniq = []
    for c in configs:
        if c not in seen:
            seen.add(c)
            uniq.append(c)

    print("\n=== Section A: Pure MoonEnv SOLO Throughput ===", flush=True)
    for pool_mode, ne, th, am in uniq:
        r = _bench_sim_one(pool_mode, ne, th, steps, am)
        rows.append(r)
        print(
            f"  {r['mode']:11s} envs={r['envs']:3d} th={r['threads']:2d} pools={r['pools']:16s} -> "
            f"{r['agent_sps']:7d} agent_sps | {r['ticks_s']:7d} ticks/s | {r['ms_step']:6.3f} ms/step",
            flush=True,
        )
    return rows


def _autocast_ctx(device: torch.device, prec: str):
    if device.type != "cuda" or prec == "fp32":
        return _NullCtx()
    dtype = torch.float16 if prec == "fp16" else torch.bfloat16
    return torch.amp.autocast("cuda", dtype=dtype)


class _NullCtx:
    def __enter__(self):
        return None

    def __exit__(self, *args):
        return False


def _bench_model_one(
    size_lbl: str,
    backend_lbl: str,
    device: torch.device,
    prec: str,
    use_compile: bool,
    preset: str,
) -> dict:
    h_dim, d_ent, n_heads = MODEL_SIZES[size_lbl]
    cpu_threads = min(4, os.cpu_count() or 1)
    if device.type == "cpu":
        torch.set_num_threads(cpu_threads)
    elif device.type == "cuda":
        torch.cuda.reset_peak_memory_stats(device)

    try:
        pol = PolicyV2(1624, (12, 16, 3, 25), h_dim=h_dim, d_ent=d_ent, n_heads=n_heads).to(device)
        n_params = sum(p.numel() for p in pol.parameters())
        fn_act = torch.compile(pol.act, mode="default") if use_compile else pol.act
        fn_seq = torch.compile(pol.evaluate_seq, mode="default") if use_compile else pol.evaluate_seq
        opt = torch.optim.Adam(pol.parameters(), lr=3e-4, eps=1e-5)
        scaler = torch.amp.GradScaler("cuda", enabled=(device.type == "cuda" and prec == "fp16"))

        # Inference benchmark (B=384, matches 192 envs * 2 agents)
        B_act = 384
        obs_a = torch.randn(B_act, 1624, device=device)
        obs_a[:, 85] = torch.tensor(([1.0, 0.0] * (B_act // 2)), device=device)
        obs_a[:, 86] = 1.0 - obs_a[:, 85]
        obs_a[:, 472::48] = 1.0
        mask_a = torch.ones(B_act, 37, dtype=torch.uint8, device=device)
        h_a = pol.init_hidden(B_act, device)

        n_warm_a = 4 if preset == "quick" else 10
        n_it_a = 15 if preset == "quick" else 50
        pol.eval()
        with torch.no_grad():
            for _ in range(n_warm_a):
                with _autocast_ctx(device, prec):
                    _, _, _, h_a = fn_act(obs_a, mask_a, h_a)
            _sync_device(device)
            t0 = time.perf_counter()
            for _ in range(n_it_a):
                with _autocast_ctx(device, prec):
                    _, _, _, h_a = fn_act(obs_a, mask_a, h_a)
            _sync_device(device)
            dt_act = time.perf_counter() - t0

        # Update benchmark (L=16, B=512, 10% boundary-reset sequences)
        L_u, B_u = 16, 512
        obs_u = torch.randn(L_u, B_u, 1624, device=device)
        obs_u[:, :, 85] = torch.tensor(([1.0, 0.0] * (B_u // 2)), device=device)
        obs_u[:, :, 86] = 1.0 - obs_u[:, :, 85]
        obs_u[:, :, 472::48] = 1.0
        mask_u = torch.ones(L_u, B_u, 37, dtype=torch.uint8, device=device)
        act_u = torch.zeros(L_u, B_u, 4, dtype=torch.int64, device=device)
        act_u[:, :, 0] = torch.randint(0, 12, (L_u, B_u), device=device)
        act_u[:, :, 1] = torch.randint(0, 16, (L_u, B_u), device=device)
        act_u[:, :, 2] = torch.randint(0, 3, (L_u, B_u), device=device)
        done_u = torch.zeros(L_u, B_u, dtype=torch.bool, device=device)
        done_u[7, ::10] = True
        h0_u = pol.init_hidden(B_u, device)
        ret_u = torch.randn(L_u, B_u, device=device)
        adv_u = torch.randn(L_u, B_u, device=device)
        old_lp_u = torch.zeros(L_u, B_u, device=device)

        n_warm_u = 2 if preset == "quick" else 3
        n_it_u = 5 if preset == "quick" else 15
        pol.train()

        def _upd_step():
            with _autocast_ctx(device, prec):
                lp, ent, val, _ = fn_seq(obs_u, mask_u, act_u, h0_u, done_u)
                ratio = (lp - old_lp_u).exp()
                pg = -torch.min(adv_u * ratio, adv_u * ratio.clamp(0.8, 1.2)).mean()
                vl = 0.5 * (val - ret_u).square().mean()
                loss = pg + 0.5 * vl - 0.01 * ent.mean()
            opt.zero_grad()
            if scaler.is_enabled():
                scaler.scale(loss).backward()
                scaler.unscale_(opt)
                torch.nn.utils.clip_grad_norm_(pol.parameters(), 0.5)
                scaler.step(opt)
                scaler.update()
            else:
                loss.backward()
                torch.nn.utils.clip_grad_norm_(pol.parameters(), 0.5)
                opt.step()

        for _ in range(n_warm_u):
            _upd_step()
        _sync_device(device)
        t0 = time.perf_counter()
        for _ in range(n_it_u):
            _upd_step()
        _sync_device(device)
        dt_upd = time.perf_counter() - t0

        vram_mb = _vram_mb(device)
        ms_act = dt_act * 1000.0 / n_it_a
        act_sps = B_act * n_it_a / dt_act
        ms_mb = dt_upd * 1000.0 / n_it_u
        upd_tok_s = (L_u * B_u) * n_it_u / dt_upd
        return {
            "size": size_lbl,
            "params": n_params,
            "backend": backend_lbl,
            "ms_act": round(ms_act, 3),
            "act_sps": round(act_sps),
            "ms_mb": round(ms_mb, 2),
            "upd_tok_s": round(upd_tok_s),
            "vram_mb": vram_mb,
            "status": "ok",
        }
    except Exception as exc:
        if _is_oom(exc) or use_compile:
            st = "OOM" if _is_oom(exc) else "COMPILE_ERR"
            return {
                "size": size_lbl,
                "params": 0,
                "backend": backend_lbl,
                "ms_act": None,
                "act_sps": None,
                "ms_mb": None,
                "upd_tok_s": None,
                "vram_mb": None,
                "status": st,
            }
        raise
    finally:
        _cleanup_cuda()


def run_model_section(preset: str, sys_info: dict) -> list[dict]:
    print("\n=== Section B: PolicyV2 Microbenchmarks ===", flush=True)
    has_cuda = torch.cuda.is_available()
    backends: list[tuple[str, torch.device, str, bool]] = [
        (f"cpu-fp32({min(4, sys_info['cpu_cores'])}t)", torch.device("cpu"), "fp32", False),
    ]
    if _has_mps():
        backends.append(("mps-fp32", torch.device("mps"), "fp32", False))
    if has_cuda:
        cuda_dev = torch.device("cuda")
        backends.append(("cuda-fp32", cuda_dev, "fp32", False))
        backends.append(("cuda-fp16", cuda_dev, "fp16", False))
        if sys_info["bf16"]:
            backends.append(("cuda-bf16", cuda_dev, "bf16", False))
        cap = torch.cuda.get_device_capability(0)
        if platform.system() == "Linux" and cap[0] >= 7:
            backends.append(("cuda-compile", cuda_dev, "fp16" if not sys_info["bf16"] else "bf16", True))
        else:
            print(f"  [note] skipping torch.compile (OS={platform.system()}, sm={cap[0]}.{cap[1]}, requires Linux + sm>=7.0)", flush=True)

    sizes = ("S", "M") if preset == "quick" else ("S", "M", "L")
    rows = []
    for sz in sizes:
        for bl, dev, prec, comp in backends:
            if dev.type == "cpu" and sz == "L" and preset != "colab":
                continue
            r = _bench_model_one(sz, bl, dev, prec, comp, preset)
            rows.append(r)
            if r["status"] == "ok":
                print(
                    f"  {sz} ({r['params']:7,d}) {bl:14s} -> act={r['ms_act']:6.3f}ms ({r['act_sps']:7d}/s) | "
                    f"upd={r['ms_mb']:6.2f}ms/mb ({r['upd_tok_s']:7d} tok/s) | vram={r['vram_mb']:6.1f}MB",
                    flush=True,
                )
            else:
                print(f"  {sz} {bl:14s} -> {r['status']}", flush=True)
    return rows


def _bench_e2e_one(cfg: dict, sys_info: dict, n_upds: int) -> dict:
    name = cfg["name"]
    n_envs = cfg["envs"]
    h_dim, d_ent, n_heads = MODEL_SIZES[cfg["size"]]
    epochs = cfg["epochs"]
    mb_chunks = cfg["mb"]
    prec = cfg["prec"]
    dev_str = cfg["dev"]
    threads = cfg["threads"]
    pool_hist = cfg["hist"]
    rollout, seq_len = 128, 16
    chunks_per_env = rollout // seq_len

    device = torch.device(dev_str)
    if device.type == "cpu":
        torch.set_num_threads(min(4, sys_info["cpu_cores"]))
    elif device.type == "cuda":
        torch.cuda.reset_peak_memory_stats(device)

    envs = []
    try:
        envs, meta = _make_4pools(n_envs, threads, mirror_frac=0.67, seed=101)
        N = sum(m[3] for m in meta)
        E_tot = N // 2
        obs_n = envs[0].obs_size
        mask_n = envs[0].action_masks.shape[1]

        policy = PolicyV2(obs_n, envs[0].action_dims, h_dim=h_dim, d_ent=d_ent, n_heads=n_heads).to(device)
        hist_policy = copy.deepcopy(policy).to(device).eval()
        for p in hist_policy.parameters():
            p.requires_grad_(False)
        opt = torch.optim.Adam(policy.parameters(), lr=3e-4, eps=1e-5)
        scaler = torch.amp.GradScaler("cuda", enabled=(device.type == "cuda" and prec == "fp16"))

        opp_mode = torch.zeros(E_tot, dtype=torch.int64, device=device)
        if pool_hist > 0.0:
            opp_mode[E_tot // 2 :] = 1

        b_obs = torch.zeros((rollout, N, obs_n), dtype=torch.float32, device=device)
        b_mask = torch.zeros((rollout, N, mask_n), dtype=torch.uint8, device=device)
        b_act = torch.zeros((rollout, N, 4), dtype=torch.int64, device=device)
        b_logp = torch.zeros((rollout, N), dtype=torch.float32, device=device)
        b_val = torch.zeros((rollout, N), dtype=torch.float32, device=device)
        b_rew = torch.zeros((rollout, N), dtype=torch.float32, device=device)
        b_done = torch.zeros((rollout, N), dtype=torch.bool, device=device)
        b_learn = torch.zeros((rollout, N), dtype=torch.bool, device=device)
        b_h0 = torch.zeros((chunks_per_env, N, h_dim), dtype=torch.float32, device=device)

        obs_cur = torch.zeros((N, obs_n), dtype=torch.float32, device=device)
        mask_cur = torch.zeros((N, mask_n), dtype=torch.uint8, device=device)
        rew_cur = torch.zeros(N, dtype=torch.float32, device=device)
        done_cur = torch.zeros(N, dtype=torch.bool, device=device)
        h_latest = policy.init_hidden(N, device)
        h_opp = hist_policy.init_hidden(N, device)

        row_slices = []
        r_off, e_off = 0, 0
        for _, _, n_e, na_e, _ in meta:
            row_slices.append((r_off, r_off + na_e, e_off, e_off + n_e))
            r_off += na_e
            e_off += n_e

        def _sync_obs():
            for env_i, (r0, r1, _, _) in zip(envs, row_slices):
                obs_cur[r0:r1].copy_(torch.from_numpy(env_i.observations), non_blocking=True)
                mask_cur[r0:r1].copy_(torch.from_numpy(env_i.action_masks), non_blocking=True)

        _sync_obs()

        def _one_update(measure: bool):
            t_sim = 0.0
            t_act = 0.0
            t_copy = 0.0
            policy.eval()
            with torch.no_grad():
                for t in range(rollout):
                    tc0 = time.perf_counter()
                    b_obs[t].copy_(obs_cur)
                    b_mask[t].copy_(mask_cur)
                    learn_now = torch.ones(N, dtype=torch.bool, device=device)
                    if pool_hist > 0.0:
                        learn_now[1::2] = (opp_mode == 0)
                    b_learn[t].copy_(learn_now)
                    if t % seq_len == 0:
                        b_h0[t // seq_len].copy_(h_latest[0])
                    t_copy += time.perf_counter() - tc0

                    ta0 = time.perf_counter()
                    a_all = torch.zeros((N, 4), dtype=torch.int64, device=device)
                    lp_all = torch.zeros(N, dtype=torch.float32, device=device)
                    v_all = torch.zeros(N, dtype=torch.float32, device=device)
                    with _autocast_ctx(device, prec):
                        if pool_hist == 0.0 or learn_now.all():
                            al, lpl, vl, hl_next = policy.act(obs_cur, mask_cur, h_latest)
                            a_all, lp_all, v_all = al, lpl.float(), vl.float()
                            h_latest.copy_(hl_next)
                        else:
                            if learn_now.any():
                                al, lpl, vl, hl_next = policy.act(obs_cur[learn_now], mask_cur[learn_now], h_latest[:, learn_now])
                                a_all[learn_now], lp_all[learn_now], v_all[learn_now] = al, lpl.float(), vl.float()
                                h_latest[:, learn_now] = hl_next
                            if (~learn_now).any():
                                oi = ~learn_now
                                ah, _, _, ho_next = hist_policy.act(obs_cur[oi], mask_cur[oi], h_opp[:, oi])
                                a_all[oi] = ah
                                h_opp[:, oi] = ho_next
                    a_np = a_all.to(torch.int32).cpu().numpy()
                    t_act += time.perf_counter() - ta0

                    ts0 = time.perf_counter()
                    for env_i, (r0, r1, _, _) in zip(envs, row_slices):
                        env_i.send(a_np[r0:r1])
                    for env_i, (r0, r1, e0, e1) in zip(envs, row_slices):
                        _, r_i, term_i, trunc_i, info_i = env_i.recv()
                        d_i = term_i | trunc_i
                        rew_cur[r0:r1].copy_(torch.from_numpy(r_i), non_blocking=True)
                        done_cur[r0:r1].copy_(torch.from_numpy(d_i), non_blocking=True)
                        if pool_hist > 0.0 and info_i:
                            done_e = torch.from_numpy(d_i[0::2]).to(device)
                            if done_e.any():
                                k = int(done_e.sum().item())
                                opp_mode[e0:e1][done_e] = (torch.rand(k, device=device) >= 0.5).to(torch.int64)
                    t_sim += time.perf_counter() - ts0

                    tc1 = time.perf_counter()
                    b_act[t].copy_(a_all)
                    b_logp[t].copy_(lp_all)
                    b_val[t].copy_(v_all)
                    b_rew[t].copy_(rew_cur)
                    b_done[t].copy_(done_cur)
                    not_done = (~done_cur).to(h_latest.dtype).view(1, N, 1)
                    h_latest.mul_(not_done)
                    h_opp.mul_(not_done)
                    if pool_hist > 0.0:
                        h_latest[:, ~learn_now] = 0.0
                    _sync_obs()
                    t_copy += time.perf_counter() - tc1

                ta1 = time.perf_counter()
                with _autocast_ctx(device, prec):
                    _, _, nxt_v, _ = policy.act(obs_cur, mask_cur, h_latest)
                nxt_v = nxt_v.float()
                t_act += time.perf_counter() - ta1

            tu0 = time.perf_counter()
            adv = torch.zeros((rollout, N), dtype=torch.float32, device=device)
            last = torch.zeros(N, dtype=torch.float32, device=device)
            for t in reversed(range(rollout)):
                nv = nxt_v if t == rollout - 1 else b_val[t + 1]
                nonterm = (~b_done[t]).to(torch.float32)
                delta = b_rew[t] + 0.998 * nv * nonterm - b_val[t]
                last = delta + 0.998 * 0.95 * nonterm * last
                adv[t] = last
            ret = adv + b_val

            def _chunk(x):
                return x.view(chunks_per_env, seq_len, N, *x.shape[2:]).transpose(1, 2).reshape(chunks_per_env * N, seq_len, *x.shape[2:])

            c_obs = _chunk(b_obs)
            c_mask = _chunk(b_mask)
            c_act = _chunk(b_act)
            c_logp = _chunk(b_logp)
            c_ret = _chunk(ret)
            c_adv = _chunk(adv)
            c_done = _chunk(b_done)
            c_learn = _chunk(b_learn)
            c_h0 = b_h0.reshape(chunks_per_env * N, h_dim)

            valid_chunks = torch.nonzero(c_learn.any(dim=1), as_tuple=False).squeeze(1)
            n_chunks = valid_chunks.shape[0]
            policy.train()
            for _ in range(epochs):
                perm = valid_chunks[torch.randperm(n_chunks, device=device)]
                for i in range(0, n_chunks, mb_chunks):
                    ci = perm[i : i + mb_chunks]
                    mb_obs = c_obs[ci].transpose(0, 1)
                    mb_mask = c_mask[ci].transpose(0, 1)
                    mb_act = c_act[ci].transpose(0, 1)
                    mb_done = c_done[ci].transpose(0, 1)
                    mb_h0 = c_h0[ci].unsqueeze(0)
                    mb_lrn = c_learn[ci].transpose(0, 1).to(torch.float32)
                    mb_old_lp = c_logp[ci].transpose(0, 1)
                    mb_ret = c_ret[ci].transpose(0, 1)
                    mb_adv = c_adv[ci].transpose(0, 1)
                    lrn_sum = mb_lrn.sum().clamp_min(1.0)

                    with _autocast_ctx(device, prec):
                        lp, ent, val, _ = policy.evaluate_seq(mb_obs, mb_mask, mb_act, mb_h0, mb_done)
                        lp = lp.float()
                        ent = ent.float()
                        val = val.float()
                        is_riven = mb_obs[:, :, 85] > 0.5
                        m_sh = mb_lrn * is_riven.to(mb_lrn.dtype)
                        m_gr = mb_lrn * (~is_riven).to(mb_lrn.dtype)
                        n_sh, n_gr = m_sh.sum(), m_gr.sum()
                        ad = torch.zeros_like(mb_adv)
                        if n_sh >= 2.0:
                            mu_s = (mb_adv * m_sh).sum() / n_sh
                            var_s = ((mb_adv - mu_s).square() * m_sh).sum() / n_sh
                            ad = torch.where(is_riven, (mb_adv - mu_s) / torch.sqrt(var_s + 1e-8), ad)
                        if n_gr >= 2.0:
                            mu_g = (mb_adv * m_gr).sum() / n_gr
                            var_g = ((mb_adv - mu_g).square() * m_gr).sum() / n_gr
                            ad = torch.where(~is_riven, (mb_adv - mu_g) / torch.sqrt(var_g + 1e-8), ad)
                        ratio = (lp - mb_old_lp).exp()
                        pg_loss = (torch.max(-ad * ratio, -ad * ratio.clamp(0.8, 1.2)) * mb_lrn).sum() / lrn_sum
                        v_loss = 0.5 * ((val - mb_ret).square() * mb_lrn).sum() / lrn_sum
                        ent_m = (ent * mb_lrn).sum() / lrn_sum
                        loss = pg_loss + 0.5 * v_loss - 0.01 * ent_m

                    opt.zero_grad()
                    if scaler.is_enabled():
                        scaler.scale(loss).backward()
                        scaler.unscale_(opt)
                        torch.nn.utils.clip_grad_norm_(policy.parameters(), 0.5)
                        scaler.step(opt)
                        scaler.update()
                    else:
                        loss.backward()
                        torch.nn.utils.clip_grad_norm_(policy.parameters(), 0.5)
                        opt.step()
            _sync_device(device)
            t_upd = time.perf_counter() - tu0
            lrn_steps = int(b_learn.sum().item())
            return t_sim, t_act, t_copy, t_upd, lrn_steps

        # 1 warmup update + n_upds timed updates
        _one_update(False)
        _sync_device(device)
        sim_s = act_s = copy_s = upd_s = 0.0
        tot_lrn = 0
        t_all0 = time.perf_counter()
        for _ in range(n_upds):
            ts, ta, tc, tu, ls = _one_update(True)
            sim_s += ts
            act_s += ta
            copy_s += tc
            upd_s += tu
            tot_lrn += ls
        _sync_device(device)
        total_s = time.perf_counter() - t_all0

        agent_steps = N * rollout * n_upds
        vram_mb = _vram_mb(device)
        return {
            "name": name,
            "envs": n_envs,
            "size": cfg["size"],
            "epochs": epochs,
            "mb": mb_chunks,
            "prec": prec if dev_str == "cuda" else dev_str,
            "threads": threads if threads > 0 else sys_info["cpu_cores"],
            "hist": pool_hist,
            "agent_sps": round(agent_steps / total_s),
            "learner_sps": round(tot_lrn / total_s),
            "sim_s": round(sim_s / n_upds, 3),
            "act_s": round(act_s / n_upds, 3),
            "copy_s": round(copy_s / n_upds, 3),
            "upd_s": round(upd_s / n_upds, 3),
            "tot_s": round(total_s / n_upds, 3),
            "vram_mb": vram_mb,
            "status": "ok",
        }
    except Exception as exc:
        if _is_oom(exc):
            return {
                "name": name,
                "envs": n_envs,
                "size": cfg["size"],
                "epochs": epochs,
                "mb": mb_chunks,
                "prec": prec if dev_str == "cuda" else dev_str,
                "threads": threads if threads > 0 else sys_info["cpu_cores"],
                "hist": pool_hist,
                "agent_sps": None,
                "learner_sps": None,
                "sim_s": None,
                "act_s": None,
                "copy_s": None,
                "upd_s": None,
                "tot_s": None,
                "vram_mb": None,
                "status": "OOM",
            }
        raise
    finally:
        for e in envs:
            e.close()
        _cleanup_cuda()


def _build_e2e_matrix(preset: str, sys_info: dict) -> tuple[list[dict], int]:
    cpu_n = sys_info["cpu_cores"]
    has_cuda = torch.cuda.is_available()
    has_mps = _has_mps()
    vram = sys_info["vram_gb"]
    bf16 = sys_info["bf16"]

    if preset == "quick":
        if has_cuda:
            return [
                dict(name="base_ep3", envs=192, size="M", epochs=3, mb=512, prec="fp32", dev="cuda", threads=cpu_n, hist=0.5),
                dict(name="ep2_mb512", envs=192, size="M", epochs=2, mb=512, prec="fp32", dev="cuda", threads=cpu_n, hist=0.5),
            ], 2
        if has_mps:
            return [
                dict(name="cpu_ep3", envs=192, size="M", epochs=3, mb=512, prec="fp32", dev="cpu", threads=cpu_n, hist=0.5),
                dict(name="mps_ep3", envs=192, size="M", epochs=3, mb=512, prec="fp32", dev="mps", threads=cpu_n, hist=0.5),
                dict(name="mps_ep2", envs=192, size="M", epochs=2, mb=512, prec="fp32", dev="mps", threads=cpu_n, hist=0.5),
                dict(name="mps_S_e128", envs=128, size="S", epochs=3, mb=256, prec="fp32", dev="mps", threads=cpu_n, hist=0.5),
            ], 2
        return [
            dict(name="base_ep3", envs=192, size="M", epochs=3, mb=512, prec="fp32", dev="cpu", threads=cpu_n, hist=0.5),
            dict(name="ep2_mb512", envs=192, size="M", epochs=2, mb=512, prec="fp32", dev="cpu", threads=cpu_n, hist=0.5),
        ], 2

    if preset == "local":
        dev = "cuda" if has_cuda else ("mps" if has_mps else "cpu")
        cfgs = [
            dict(name="base_ep3", envs=192, size="M", epochs=3, mb=512, prec="fp32", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="ep2_mb512", envs=192, size="M", epochs=2, mb=512, prec="fp32", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="ep2_mb768", envs=192, size="M", epochs=2, mb=768, prec="fp32", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="e256_mb768", envs=256, size="M", epochs=2, mb=768, prec="fp32", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="e384_mb1024", envs=384, size="M", epochs=2, mb=1024, prec="fp32", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="S_e192", envs=192, size="S", epochs=2, mb=512, prec="fp32", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="S_e256", envs=256, size="S", epochs=2, mb=768, prec="fp32", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="L_e192", envs=192, size="L", epochs=2, mb=512, prec="fp32", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="fp16_e192", envs=192, size="M", epochs=2, mb=512, prec="fp16", dev=dev, threads=cpu_n, hist=0.5),
            dict(name="nohist_e192", envs=192, size="M", epochs=2, mb=512, prec="fp32", dev=dev, threads=cpu_n, hist=0.0),
            dict(name="cpu_S_e128", envs=128, size="S", epochs=2, mb=512, prec="fp32", dev="cpu", threads=cpu_n, hist=0.5),
        ]
        if cpu_n > 2:
            cfgs.append(dict(name="sim_t4_2c", envs=192, size="M", epochs=2, mb=512, prec="fp32", dev=dev, threads=2, hist=0.5))
        if cpu_n > 12:
            cfgs.append(dict(name="sim_l4_12c", envs=256, size="M", epochs=2, mb=768, prec="fp32", dev=dev, threads=12, hist=0.5))
        return cfgs, 3

    # colab preset: adapt cleanly to CPU / T4 / L4 / A100
    if not has_cuda:
        return [
            dict(name="cpu_S_e64", envs=64, size="S", epochs=2, mb=256, prec="fp32", dev="cpu", threads=cpu_n, hist=0.5),
            dict(name="cpu_S_e128", envs=128, size="S", epochs=2, mb=512, prec="fp32", dev="cpu", threads=cpu_n, hist=0.5),
            dict(name="cpu_M_e128", envs=128, size="M", epochs=2, mb=512, prec="fp32", dev="cpu", threads=cpu_n, hist=0.5),
            dict(name="cpu_M_e192", envs=192, size="M", epochs=2, mb=512, prec="fp32", dev="cpu", threads=cpu_n, hist=0.5),
        ], 3

    cap = torch.cuda.get_device_capability(0)
    amp = "bf16" if (bf16 and cap[0] >= 8) else ("fp16" if cap[0] >= 7 else "fp32")
    cfgs = [
        dict(name="e64_M_ep2", envs=64, size="M", epochs=2, mb=256, prec="fp32", dev="cuda", threads=cpu_n, hist=0.5),
        dict(name="e128_M_ep2", envs=128, size="M", epochs=2, mb=512, prec="fp32", dev="cuda", threads=cpu_n, hist=0.5),
        dict(name="e192_M_ep3", envs=192, size="M", epochs=3, mb=512, prec="fp32", dev="cuda", threads=cpu_n, hist=0.5),
        dict(name="e192_M_ep2", envs=192, size="M", epochs=2, mb=512, prec="fp32", dev="cuda", threads=cpu_n, hist=0.5),
    ]
    if amp != "fp32":
        cfgs.append(dict(name=f"e192_M_{amp}", envs=192, size="M", epochs=2, mb=512, prec=amp, dev="cuda", threads=cpu_n, hist=0.5))
    cfgs += [
        dict(name=f"e192_S_{amp}", envs=192, size="S", epochs=2, mb=512, prec=amp, dev="cuda", threads=cpu_n, hist=0.5),
        dict(name=f"e256_S_{amp}", envs=256, size="S", epochs=2, mb=768, prec=amp, dev="cuda", threads=cpu_n, hist=0.5),
        dict(name=f"e192_L_{amp}", envs=192, size="L", epochs=2, mb=512, prec=amp, dev="cuda", threads=cpu_n, hist=0.5),
        dict(name=f"e256_L_{amp}", envs=256, size="L", epochs=2, mb=768, prec=amp, dev="cuda", threads=cpu_n, hist=0.5),
        dict(name=f"e256_M_{amp}", envs=256, size="M", epochs=2, mb=768, prec=amp, dev="cuda", threads=cpu_n, hist=0.5),
        dict(name=f"e384_M_{amp}", envs=384, size="M", epochs=2, mb=1024, prec=amp, dev="cuda", threads=cpu_n, hist=0.5),
        dict(name=f"e256_nohist_{amp}", envs=256, size="M", epochs=2, mb=768, prec=amp, dev="cuda", threads=cpu_n, hist=0.0),
    ]
    if vram >= 20.0:
        cfgs.append(dict(name=f"e512_M_{amp}", envs=512, size="M", epochs=2, mb=1024, prec=amp, dev="cuda", threads=cpu_n, hist=0.5))
    return cfgs, 3


def run_e2e_section(preset: str, sys_info: dict) -> list[dict]:
    cfgs, n_upds = _build_e2e_matrix(preset, sys_info)
    print(f"\n=== Section C: End-to-End SOLO PPO Breakdown ({n_upds} timed updates/cfg) ===", flush=True)
    rows = []
    for cfg in cfgs:
        r = _bench_e2e_one(cfg, sys_info, n_upds)
        rows.append(r)
        if r["status"] == "ok":
            print(
                f"  {r['name']:15s} e={r['envs']:3d} {r['size']} ep={r['epochs']} mb={r['mb']:4d} {r['prec']:4s} t={r['threads']:2d} -> "
                f"agent={r['agent_sps']:6d} lrn={r['learner_sps']:6d} | "
                f"sim={r['sim_s']:.2f}s act={r['act_s']:.2f}s copy={r['copy_s']:.2f}s upd={r['upd_s']:.2f}s "
                f"tot={r['tot_s']:.2f}s vram={r['vram_mb']:.0f}MB",
                flush=True,
            )
        else:
            print(f"  {r['name']:15s} -> {r['status']}", flush=True)
    return rows


def format_markdown(data: dict) -> str:
    s = data["system"]
    lines = [
        f"## Hardware Summary",
        f"- OS: `{s['os']}` | CPU: `{s['cpu']}` (`{s['cpu_cores']}` logical cores)",
        f"- GPU: `{s['gpu']}` (VRAM `{s['vram_gb']} GB`, sm `{s['sm']}`, bf16=`{s['bf16']}`) | PyTorch `{s['torch']}` (CUDA `{s['cuda']}`)",
        f"- MOONRL_LIB: `{s['moonrl_lib']}`",
    ]
    if data.get("sim"):
        lines += [
            "",
            "### Section A: Pure MoonEnv SOLO Throughput",
            "| mode | envs | threads | pools | agent_sps | ticks/s | ms/step | episodes |",
            "| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |",
        ]
        for r in data["sim"]:
            lines.append(
                f"| {r['mode']} | {r['envs']} | {r['threads']} | {r['pools']} | {r['agent_sps']:,} | {r['ticks_s']:,} | {r['ms_step']:.3f} | {r['episodes']} |"
            )
    if data.get("model"):
        lines += [
            "",
            "### Section B: PolicyV2 Microbenchmarks",
            "| size | params | backend | act (ms/step) | act_sps | upd (ms/mb) | upd_tok/s | VRAM (MB) |",
            "| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: |",
        ]
        for r in data["model"]:
            if r["status"] != "ok":
                st = r["status"]
                lines.append(f"| {r['size']} | - | {r['backend']} | {st} | {st} | {st} | {st} | {st} |")
            else:
                lines.append(
                    f"| {r['size']} | {r['params']:,} | {r['backend']} | {r['ms_act']:.3f} | {r['act_sps']:,} | {r['ms_mb']:.2f} | {r['upd_tok_s']:,} | {r['vram_mb']:.1f} |"
                )
    if data.get("e2e"):
        lines += [
            "",
            "### Section C: End-to-End SOLO PPO Breakdown",
            "| name | envs | size | ep | mb | prec | th | hist | agent_sps | learner_sps | sim_s | act_s | copy_s | upd_s | tot_s | VRAM (MB) |",
            "| --- | ---: | --- | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
        ]
        for r in data["e2e"]:
            if r["status"] != "ok":
                st = r["status"]
                lines.append(f"| {r['name']} | {r['envs']} | {r['size']} | {r['epochs']} | {r['mb']} | {r['prec']} | {r['threads']} | {r['hist']} | {st} | {st} | - | - | - | - | - | {st} |")
            else:
                lines.append(
                    f"| {r['name']} | {r['envs']} | {r['size']} | {r['epochs']} | {r['mb']} | {r['prec']} | {r['threads']} | {r['hist']} | "
                    f"{r['agent_sps']:,} | {r['learner_sps']:,} | {r['sim_s']:.3f} | {r['act_s']:.3f} | {r['copy_s']:.3f} | {r['upd_s']:.3f} | {r['tot_s']:.3f} | {r['vram_mb']:.1f} |"
                )
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preset", default="local", choices=("local", "colab", "quick"))
    ap.add_argument("--sections", default="sim,model,e2e")
    ap.add_argument("--json", default="")
    args = ap.parse_args()

    secs = {s.strip() for s in args.sections.split(",") if s.strip()}
    sys_info = collect_sys_info()
    print("=== System Info ===", flush=True)
    for k, v in sys_info.items():
        print(f"  {k}: {v}", flush=True)

    result = {"preset": args.preset, "system": sys_info, "sim": [], "model": [], "e2e": []}
    if "sim" in secs:
        result["sim"] = run_sim_section(args.preset, sys_info["cpu_cores"])
    if "model" in secs:
        result["model"] = run_model_section(args.preset, sys_info)
    if "e2e" in secs:
        result["e2e"] = run_e2e_section(args.preset, sys_info)

    md = format_markdown(result)
    print("\n" + md, flush=True)
    if args.json:
        out_p = Path(args.json)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        out_p.write_text(json.dumps(result, indent=1), encoding="utf-8")
        print(f"\nSaved JSON report -> {out_p}", flush=True)


if __name__ == "__main__":
    main()

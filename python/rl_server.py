"""Low-latency TCP loopback inference server for live Human-vs-RL 1v1 duels."""

from __future__ import annotations

import argparse
import socket
import sys
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl.policy_v2 import load_v2  # noqa: E402

MASK_N = 37
SOLO_HERO_IDX = (0, 5)


def _resolve_device(spec: str) -> torch.device:
    if spec == "auto":
        if torch.cuda.is_available():
            return torch.device("cuda")
        if getattr(torch.backends, "mps", None) and torch.backends.mps.is_available():
            return torch.device("mps")
        return torch.device("cpu")
    return torch.device(spec)


def _recv_exact(conn: socket.socket, n: int) -> bytes | None:
    buf = bytearray()
    while len(buf) < n:
        chunk = conn.recv(n - len(buf))
        if not chunk:
            return None
        buf.extend(chunk)
    return bytes(buf)


def main() -> None:
    ap = argparse.ArgumentParser(description="TCP inference server for PolicyV2 human-vs-AI 1v1")
    ap.add_argument(
        "--ckpt",
        default=str(Path(__file__).resolve().parent / "runs/20261207-174043-scale-50m-h256-brush-s1/model.pt"),
    )
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=17777)
    ap.add_argument("--device", default="cpu", choices=("auto", "cpu", "cuda", "mps"))
    ap.add_argument("--stochastic", action="store_true", help="sample actions instead of argmax greedy")
    args = ap.parse_args()

    dev = _resolve_device(args.device)
    policy = load_v2(args.ckpt, dev)
    policy.eval()
    greedy = not args.stochastic
    obs_n = int(policy.obs_n)
    req_bytes = 1 + obs_n * 4 + MASK_N

    print(
        f"[rl_server] loaded {args.ckpt} (arch={getattr(policy, 'arch', 'v2')} obs_n={obs_n} h_dim={policy.h_dim} "
        f"terrain_ch={policy.terrain_ch} fs={policy.frameskip} greedy={greedy} dev={dev.type}) -> {args.host}:{args.port}",
        flush=True,
    )

    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as srv:
        srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        srv.bind((args.host, args.port))
        srv.listen(4)
        while True:
            conn, addr = srv.accept()
            print(f"[rl_server] client connected from {addr}", flush=True)
            conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            h = policy.init_hidden(1, dev)
            try:
                conn.sendall(bytes([max(1, min(255, int(getattr(policy, "frameskip", 4))))]))
                with torch.no_grad():
                    while True:
                        raw = _recv_exact(conn, req_bytes)
                        if raw is None:
                            break
                        if raw[0] != 0:
                            h = policy.init_hidden(1, dev)
                        obs_np = np.frombuffer(raw, dtype="<f4", count=obs_n, offset=1).reshape(1, obs_n).copy()
                        mask_np = np.frombuffer(raw, dtype=np.uint8, count=MASK_N, offset=1 + obs_n * 4).reshape(1, MASK_N).copy()
                        nz = np.flatnonzero((obs_np[:, 472:1624:48] > 0.5).any(axis=0))
                        k_step = int(nz[-1]) + 1 if nz.size else 1
                        obs_t = torch.from_numpy(obs_np).to(dev)
                        mask_t = torch.from_numpy(mask_np).to(dev)
                        a, _, _, h = policy.act(obs_t, mask_t, h, greedy=greedy, k_ent=k_step, hero_idx=SOLO_HERO_IDX)
                        conn.sendall(a[0].to(torch.int32).cpu().numpy().astype("<i4").tobytes())
            except (ConnectionResetError, BrokenPipeError):
                pass
            finally:
                conn.close()
                print(f"[rl_server] client disconnected ({addr})", flush=True)


if __name__ == "__main__":
    main()

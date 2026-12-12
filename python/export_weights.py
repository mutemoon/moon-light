"""Export PolicyV2 checkpoints to compact signed-ready .moonai binaries and parity fixtures."""

from __future__ import annotations

import argparse
import copy
import hashlib
import os
import struct
import sys
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from moonrl import MoonEnv  # noqa: E402
from moonrl.policy_v2 import load_v2  # noqa: E402

MAGIC = b"MOONAI01"
FORMAT_VERSION = 1
HEADER_STRUCT = struct.Struct("<8sIIIIIIIBBH32s8s")
assert HEADER_STRUCT.size == 80

TENSOR_SPECS: list[tuple[str, bool]] = [
    ("self_enc.0.weight", True),
    ("self_enc.0.bias", False),
    ("self_enc.1.weight", False),
    ("self_enc.1.bias", False),
    ("hero_mlp.0.weight", True),
    ("hero_mlp.0.bias", False),
    ("hero_proj.0.weight", True),
    ("hero_proj.0.bias", False),
    ("ent_enc.0.weight", True),
    ("ent_enc.0.bias", False),
    ("ent_enc.1.weight", False),
    ("ent_enc.1.bias", False),
    ("cross_q.weight", True),
    ("cross_q.bias", False),
    ("cross_k.weight", True),
    ("cross_k.bias", False),
    ("cross_v.weight", True),
    ("cross_v.bias", False),
    ("ent_mix.0.weight", True),
    ("ent_mix.0.bias", False),
    ("ent_mix.1.weight", False),
    ("ent_mix.1.bias", False),
    ("fuse.0.weight", True),
    ("fuse.0.bias", False),
    ("fuse.1.weight", False),
    ("fuse.1.bias", False),
    ("gru.weight_ih_l0", True),
    ("gru.bias_ih_l0", False),
    ("gru.weight_hh_l0", True),
    ("gru.bias_hh_l0", False),
    ("pi_type.weight", True),
    ("pi_type.bias", False),
    ("type_emb.weight", True),
    ("cond.0.weight", True),
    ("cond.0.bias", False),
    ("pi_dir.weight", True),
    ("pi_dir.bias", False),
    ("pi_dist.weight", True),
    ("pi_dist.bias", False),
    ("q_tgt.weight", True),
    ("q_tgt.bias", False),
    ("k_tgt.weight", True),
    ("k_tgt.bias", False),
    ("no_tgt_key", False),
]


def _encode_tag(tag: str) -> bytes:
    raw = tag.encode("utf-8")[:32]
    while len(raw) > 0:
        try:
            raw.decode("utf-8")
            break
        except UnicodeDecodeError:
            raw = raw[:-1]
    return raw.ljust(32, b"\x00")


def export_moonai(
    ckpt_path: str | os.PathLike,
    out_path: str | os.PathLike,
    version: int,
    tag: str,
    use_fp16: bool,
) -> tuple[object, bytes]:
    if version < 1:
        raise ValueError(f"version must be >= 1, got {version}")
    policy = load_v2(ckpt_path, torch.device("cpu"))
    policy.eval()
    if getattr(policy, "arch", "v2") != "v2":
        raise ValueError(f"unsupported arch {getattr(policy, 'arch', None)!r}; only 'v2' is supported")

    sd = policy.state_dict()
    chunks: list[bytes] = []
    for name, is_matrix in TENSOR_SPECS:
        t = sd[name].detach().cpu().numpy().astype("<f4", copy=False)
        if name == "no_tgt_key":
            t = t.reshape(-1)
        if use_fp16 and is_matrix:
            if t.ndim != 2:
                raise ValueError(f"expected 2D tensor for {name}, got {t.shape}")
            chunks.append(t.astype("<f2").tobytes(order="C"))
        else:
            chunks.append(t.astype("<f4").tobytes(order="C"))

    payload = b"".join(chunks)
    payload_hash = hashlib.sha256(payload).digest()[:8]
    flags = (
        (1 if policy.terrain_ch[0] else 0)
        | (2 if policy.terrain_ch[1] else 0)
        | (4 if policy.combat_vis else 0)
        | (8 if use_fp16 else 0)
    )
    frameskip = int(getattr(policy, "frameskip", 2))
    header = HEADER_STRUCT.pack(
        MAGIC,
        FORMAT_VERSION,
        int(version),
        int(policy.obs_n),
        int(policy.h_dim),
        int(policy.d_ent),
        flags,
        frameskip,
        0,
        5,
        int(policy.combat_in),
        _encode_tag(tag),
        payload_hash,
    )
    blob = header + payload
    out_p = Path(out_path)
    out_p.parent.mkdir(parents=True, exist_ok=True)
    tmp_p = out_p.with_suffix(out_p.suffix + ".tmp")
    tmp_p.write_bytes(blob)
    os.replace(tmp_p, out_p)
    return policy, blob


def write_fixture(policy, out_path: str | os.PathLike, steps: int, use_fp16: bool) -> None:
    p_eval = copy.deepcopy(policy)
    p_eval.eval()
    if use_fp16:
        with torch.no_grad():
            for par in p_eval.parameters():
                if par.ndim >= 2:
                    arr16 = par.detach().cpu().numpy().astype("<f4").astype("<f2")
                    par.copy_(torch.from_numpy(arr16.astype("<f4")))

    fs = int(getattr(policy, "frameskip", 2))
    env = MoonEnv(
        1,
        seed=42,
        threads=1,
        frameskip=fs,
        arena_radius=1000,
        start_level=6,
        spawn_mid=420,
        hero_pool_mask=0x7FC,
    )
    obs, _ = env.reset()
    dev = torch.device("cpu")
    h0 = p_eval.init_hidden(1, dev)
    h1 = p_eval.init_hidden(1, dev)
    done_before = 1

    obs_n = int(policy.obs_n)
    h_dim = int(policy.h_dim)
    parts: list[bytes] = [struct.pack("<III", steps, obs_n, h_dim)]

    with torch.no_grad():
        for _ in range(steps):
            if done_before:
                h0.zero_()
                h1.zero_()
            o0_np = obs[0:1].astype("<f4", copy=True)
            m0_np = env.action_masks[0:1].astype(np.uint8, copy=True)
            o1_np = obs[1:2].astype("<f4", copy=True)
            m1_np = env.action_masks[1:2].astype(np.uint8, copy=True)

            a0, _, _, h0 = p_eval.act(
                torch.from_numpy(o0_np),
                torch.from_numpy(m0_np),
                h0,
                greedy=True,
                hero_idx=(0, 5),
            )
            a1, _, _, h1 = p_eval.act(
                torch.from_numpy(o1_np),
                torch.from_numpy(m1_np),
                h1,
                greedy=True,
                hero_idx=(0, 5),
            )

            parts.append(struct.pack("<B", done_before))
            parts.append(o0_np.reshape(-1).tobytes())
            parts.append(m0_np.reshape(-1).tobytes())
            parts.append(a0[0].cpu().numpy().astype("<i4").tobytes())
            parts.append(h0[0, 0].cpu().numpy().astype("<f4").tobytes())

            acts = np.zeros((2, 4), np.int32)
            acts[0] = a0[0].cpu().numpy()
            acts[1] = a1[0].cpu().numpy()
            obs, _, term, trunc, _ = env.step(acts)
            done_before = 1 if (term[0] or trunc[0]) else 0

    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    Path(out_path).write_bytes(b"".join(parts))


def main() -> None:
    ap = argparse.ArgumentParser(description="Export PolicyV2 .pt checkpoint to .moonai binary")
    ap.add_argument("--ckpt", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--version", type=int, required=True)
    ap.add_argument("--tag", default="")
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--fp16", action="store_true", help="pack 2D matrices as fp16 (default)")
    mode.add_argument("--fp32", action="store_true", help="pack all tensors as fp32")
    ap.add_argument("--fixture", default="", help="optional parity fixture output path")
    ap.add_argument("--steps", type=int, default=100, help="fixture rollout steps")
    args = ap.parse_args()

    use_fp16 = not args.fp32
    policy, blob = export_moonai(args.ckpt, args.out, args.version, args.tag, use_fp16)
    print(
        f"exported {args.out}: {len(blob)} bytes, version={args.version}, "
        f"obs_n={policy.obs_n}, h_dim={policy.h_dim}, d_ent={policy.d_ent}, "
        f"fs={policy.frameskip}, fp16={use_fp16}, tag={args.tag!r}"
    )
    if args.fixture:
        write_fixture(policy, args.fixture, args.steps, use_fp16)
        print(f"wrote fixture {args.fixture}: steps={args.steps}")


if __name__ == "__main__":
    main()

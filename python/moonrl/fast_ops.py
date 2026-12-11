"""Hand-written custom operators for MoonRL (`PolicyV2 arch="v2"`):

1. `FastPolicyRunner`: C + Apple Accelerate AMX fused rollout/value operator (`fast_rollout.c`),
   eliminating 600+ per-step MPS kernel launches and H2D/D2H transfers during rollout.
2. `gru_reset_mps`: Hand-written Metal `simdgroup_float8x8` fused GRU forward+backward autograd
   operator with inline episode-boundary resets (`done_seq`).
3. `fused_logp_ent_mps`: Hand-written Metal fused multi-discrete masked logp/entropy forward+backward.
4. `fused_gae_mps`: Hand-written Metal GAE advantage/return kernel.
"""

from __future__ import annotations

import ctypes
import math
import subprocess
from pathlib import Path
from typing import Optional

import numpy as np
import torch
import torch.nn.functional as F

_HERE = Path(__file__).resolve().parent
_C_PATH = _HERE / "fast_rollout.c"
_LIB_PATH = _HERE / "libfast_rollout.dylib"

_C_LIB: Optional[ctypes.CDLL] = None
_MSL_LIB = None


class _PolicyV2WeightsC(ctypes.Structure):
    _fields_ = [
        ("obs_n", ctypes.c_int32),
        ("mask_n", ctypes.c_int32),
        ("h_dim", ctypes.c_int32),
        ("d_ent", ctypes.c_int32),
        ("self_in", ctypes.c_int32),
        ("terrain_brush", ctypes.c_int32),
        ("terrain_blink", ctypes.c_int32),
        ("combat_vis", ctypes.c_int32),
        ("combat_in", ctypes.c_int32),
        ("hero_i0", ctypes.c_int32),
        ("hero_i1", ctypes.c_int32),
        ("self_w", ctypes.c_void_p),
        ("self_b", ctypes.c_void_p),
        ("self_ln_w", ctypes.c_void_p),
        ("self_ln_b", ctypes.c_void_p),
        ("hero_mlp_w", ctypes.c_void_p),
        ("hero_mlp_b", ctypes.c_void_p),
        ("hero_proj_w", ctypes.c_void_p),
        ("hero_proj_b", ctypes.c_void_p),
        ("ent_enc_w", ctypes.c_void_p),
        ("ent_enc_b", ctypes.c_void_p),
        ("ent_ln_w", ctypes.c_void_p),
        ("ent_ln_b", ctypes.c_void_p),
        ("cross_q_w", ctypes.c_void_p),
        ("cross_q_b", ctypes.c_void_p),
        ("cross_k_w", ctypes.c_void_p),
        ("cross_k_b", ctypes.c_void_p),
        ("cross_v_w", ctypes.c_void_p),
        ("cross_v_b", ctypes.c_void_p),
        ("ent_mix_w", ctypes.c_void_p),
        ("ent_mix_b", ctypes.c_void_p),
        ("ent_mix_ln_w", ctypes.c_void_p),
        ("ent_mix_ln_b", ctypes.c_void_p),
        ("fuse_w", ctypes.c_void_p),
        ("fuse_b", ctypes.c_void_p),
        ("fuse_ln_w", ctypes.c_void_p),
        ("fuse_ln_b", ctypes.c_void_p),
        ("gru_w_ih", ctypes.c_void_p),
        ("gru_b_ih", ctypes.c_void_p),
        ("gru_w_hh", ctypes.c_void_p),
        ("gru_b_hh", ctypes.c_void_p),
        ("pi_type_w", ctypes.c_void_p),
        ("pi_type_b", ctypes.c_void_p),
        ("v_head_w", ctypes.c_void_p),
        ("v_head_b", ctypes.c_void_p),
        ("type_emb_w", ctypes.c_void_p),
        ("cond_w", ctypes.c_void_p),
        ("cond_b", ctypes.c_void_p),
        ("pi_dir_w", ctypes.c_void_p),
        ("pi_dir_b", ctypes.c_void_p),
        ("pi_dist_w", ctypes.c_void_p),
        ("pi_dist_b", ctypes.c_void_p),
        ("q_tgt_w", ctypes.c_void_p),
        ("q_tgt_b", ctypes.c_void_p),
        ("k_tgt_w", ctypes.c_void_p),
        ("k_tgt_b", ctypes.c_void_p),
        ("no_tgt_key", ctypes.c_void_p),
    ]


def _get_c_lib() -> ctypes.CDLL:
    global _C_LIB
    if _C_LIB is not None:
        return _C_LIB
    need_build = (not _LIB_PATH.exists()) or (_C_PATH.stat().st_mtime > _LIB_PATH.stat().st_mtime)
    if need_build:
        subprocess.check_call(
            [
                "clang",
                "-O3",
                "-mcpu=native",
                "-shared",
                "-fPIC",
                "-DACCELERATE_NEW_LAPACK",
                "-framework",
                "Accelerate",
                str(_C_PATH),
                "-o",
                str(_LIB_PATH),
            ]
        )
    lib = ctypes.CDLL(str(_LIB_PATH))
    vp = ctypes.c_void_p
    i32 = ctypes.c_int32
    u64 = ctypes.c_uint64
    lib.fast_ws_create.argtypes = [i32, i32, i32, i32]
    lib.fast_ws_create.restype = vp
    lib.fast_ws_destroy.argtypes = [vp]
    lib.fast_ws_destroy.restype = None
    lib.fast_pool_create.argtypes = [i32, i32, i32, i32, i32]
    lib.fast_pool_create.restype = vp
    lib.fast_pool_destroy.argtypes = [vp]
    lib.fast_pool_destroy.restype = None
    lib.fast_policy_act.argtypes = [
        vp, vp, vp, vp, vp, i32, i32, vp, vp, i32, u64, vp, vp, vp, vp, vp, vp, vp, vp, vp, vp
    ]
    lib.fast_policy_act.restype = None
    lib.fast_policy_value.argtypes = [vp, vp, vp, vp, i32, i32, vp, vp]
    lib.fast_policy_value.restype = None
    lib.fast_policy_act_pair_mt.argtypes = [
        vp, vp, vp, i32, vp, vp, vp, vp, vp, vp, vp, vp, vp, vp,
        vp, vp, vp, i32, vp, vp, vp, vp, i32, i32, u64, u64, vp, i32,
    ]
    lib.fast_policy_act_pair_mt.restype = None
    lib.fast_slice_ent.argtypes = [vp, vp, i32, i32]
    lib.fast_slice_ent.restype = None
    _C_LIB = lib
    return lib


_WEIGHT_KEY_MAP = (
    ("self_w", "self_enc.0.weight"),
    ("self_b", "self_enc.0.bias"),
    ("self_ln_w", "self_enc.1.weight"),
    ("self_ln_b", "self_enc.1.bias"),
    ("hero_mlp_w", "hero_mlp.0.weight"),
    ("hero_mlp_b", "hero_mlp.0.bias"),
    ("hero_proj_w", "hero_proj.0.weight"),
    ("hero_proj_b", "hero_proj.0.bias"),
    ("ent_enc_w", "ent_enc.0.weight"),
    ("ent_enc_b", "ent_enc.0.bias"),
    ("ent_ln_w", "ent_enc.1.weight"),
    ("ent_ln_b", "ent_enc.1.bias"),
    ("cross_q_w", "cross_q.weight"),
    ("cross_q_b", "cross_q.bias"),
    ("cross_k_w", "cross_k.weight"),
    ("cross_k_b", "cross_k.bias"),
    ("cross_v_w", "cross_v.weight"),
    ("cross_v_b", "cross_v.bias"),
    ("ent_mix_w", "ent_mix.0.weight"),
    ("ent_mix_b", "ent_mix.0.bias"),
    ("ent_mix_ln_w", "ent_mix.1.weight"),
    ("ent_mix_ln_b", "ent_mix.1.bias"),
    ("fuse_w", "fuse.0.weight"),
    ("fuse_b", "fuse.0.bias"),
    ("fuse_ln_w", "fuse.1.weight"),
    ("fuse_ln_b", "fuse.1.bias"),
    ("gru_w_ih", "gru.weight_ih_l0"),
    ("gru_b_ih", "gru.bias_ih_l0"),
    ("gru_w_hh", "gru.weight_hh_l0"),
    ("gru_b_hh", "gru.bias_hh_l0"),
    ("pi_type_w", "pi_type.weight"),
    ("pi_type_b", "pi_type.bias"),
    ("v_head_w", "v_head.weight"),
    ("v_head_b", "v_head.bias"),
    ("type_emb_w", "type_emb.weight"),
    ("cond_w", "cond.0.weight"),
    ("cond_b", "cond.0.bias"),
    ("pi_dir_w", "pi_dir.weight"),
    ("pi_dir_b", "pi_dir.bias"),
    ("pi_dist_w", "pi_dist.weight"),
    ("pi_dist_b", "pi_dist.bias"),
    ("q_tgt_w", "q_tgt.weight"),
    ("q_tgt_b", "q_tgt.bias"),
    ("k_tgt_w", "k_tgt.weight"),
    ("k_tgt_b", "k_tgt.bias"),
    ("no_tgt_key", "no_tgt_key"),
)


class FastPolicyRunner:
    """Reusable CPU/AMX rollout runner for `PolicyV2(arch='v2')`."""

    def __init__(self, policy, max_B: int, hero_idx: tuple[int, int] = (0, 5), n_slices: int = 3) -> None:
        assert getattr(policy, "arch", "v2") == "v2"
        self.lib = _get_c_lib()
        self.h_dim = int(policy.h_dim)
        self.d_ent = int(policy.d_ent)
        self.obs_n = int(policy.obs_n)
        self.mask_n = int(policy.dims[0] + policy.dims[3])
        tb, tk = int(policy.terrain_ch[0]), int(policy.terrain_ch[1])
        cv = int(bool(policy.combat_vis))
        ci = int(getattr(policy, "combat_in", 16 * cv))
        self.combat_in = ci
        self.self_in = 96 + 16 + 120 + 16 * (tb + tk) + ci
        self.n_slices = max(1, min(8, int(n_slices)))
        self.ws = self.lib.fast_ws_create(int(max_B), self.h_dim, self.d_ent, self.self_in)
        slice_B = int(max_B) if self.n_slices == 1 else ((int(max_B) + self.n_slices - 1) // self.n_slices + 1)
        self.pool = self.lib.fast_pool_create(self.n_slices, slice_B, self.h_dim, self.d_ent, self.self_in)
        if not self.ws or not self.pool:
            raise RuntimeError("fast_ws_create / fast_pool_create failed")

        self.c_weights = _PolicyV2WeightsC(
            obs_n=self.obs_n,
            mask_n=self.mask_n,
            h_dim=self.h_dim,
            d_ent=self.d_ent,
            self_in=self.self_in,
            terrain_brush=tb,
            terrain_blink=tk,
            combat_vis=cv,
            combat_in=ci,
            hero_i0=int(hero_idx[0]),
            hero_i1=int(hero_idx[1]),
        )
        self._bufs: dict[str, np.ndarray] = {}
        sd = policy.state_dict()
        for c_field, pt_key in _WEIGHT_KEY_MAP:
            arr = np.array(sd[pt_key].detach().to("cpu", dtype=torch.float32).contiguous().numpy(), copy=True)
            self._bufs[pt_key] = arr
            setattr(self.c_weights, c_field, arr.ctypes.data)
        self._w_ptr = ctypes.byref(self.c_weights)

    def sync_from_policy(self, policy) -> None:
        sd = policy.state_dict()
        for _, pt_key in _WEIGHT_KEY_MAP:
            np.copyto(self._bufs[pt_key], sd[pt_key].detach().to("cpu", dtype=torch.float32).numpy())

    def sync_from_state_dict(self, sd: dict[str, torch.Tensor]) -> None:
        for _, pt_key in _WEIGHT_KEY_MAP:
            np.copyto(self._bufs[pt_key], sd[pt_key].detach().to("cpu", dtype=torch.float32).numpy())

    def act(
        self,
        obs_all: np.ndarray,
        mask_all: np.ndarray,
        row_idx: Optional[np.ndarray],
        B: int,
        k_ent: int,
        h_in: np.ndarray,
        h_out: np.ndarray,
        greedy: bool = False,
        seed: int = 1,
        forced_act: Optional[np.ndarray] = None,
        act_all: Optional[np.ndarray] = None,
        out_act: Optional[np.ndarray] = None,
        out_logp: Optional[np.ndarray] = None,
        out_val: Optional[np.ndarray] = None,
        out_self: Optional[np.ndarray] = None,
        out_hero: Optional[np.ndarray] = None,
        out_ent: Optional[np.ndarray] = None,
        out_hid: Optional[np.ndarray] = None,
        out_mask: Optional[np.ndarray] = None,
    ) -> None:
        self.lib.fast_policy_act(
            self._w_ptr,
            self.ws,
            obs_all.ctypes.data,
            mask_all.ctypes.data,
            row_idx.ctypes.data if row_idx is not None else 0,
            B,
            k_ent,
            h_in.ctypes.data,
            h_out.ctypes.data,
            1 if greedy else 0,
            int(seed) & 0xFFFFFFFFFFFFFFFF,
            forced_act.ctypes.data if forced_act is not None else 0,
            act_all.ctypes.data if act_all is not None else 0,
            out_act.ctypes.data if out_act is not None else 0,
            out_logp.ctypes.data if out_logp is not None else 0,
            out_val.ctypes.data if out_val is not None else 0,
            out_self.ctypes.data if out_self is not None else 0,
            out_hero.ctypes.data if out_hero is not None else 0,
            out_ent.ctypes.data if out_ent is not None else 0,
            out_hid.ctypes.data if out_hid is not None else 0,
            out_mask.ctypes.data if out_mask is not None else 0,
        )

    def value(
        self,
        obs_all: np.ndarray,
        row_idx: Optional[np.ndarray],
        B: int,
        k_ent: int,
        h_in: np.ndarray,
        out_val: np.ndarray,
    ) -> None:
        self.lib.fast_policy_value(
            self._w_ptr,
            self.ws,
            obs_all.ctypes.data,
            row_idx.ctypes.data if row_idx is not None else 0,
            B,
            k_ent,
            h_in.ctypes.data,
            out_val.ctypes.data,
        )

    def close(self) -> None:
        if getattr(self, "ws", None):
            self.lib.fast_ws_destroy(self.ws)
            self.ws = None
        if getattr(self, "pool", None):
            self.lib.fast_pool_destroy(self.pool)
            self.pool = None

    def __del__(self) -> None:
        self.close()


def fast_act_pair(
    lrn: FastPolicyRunner,
    rows_lrn: np.ndarray,
    B_lrn: int,
    h_lrn_in: np.ndarray,
    h_lrn_out: np.ndarray,
    out_act_lrn: np.ndarray,
    out_logp_lrn: np.ndarray,
    out_val_lrn: np.ndarray,
    out_self: np.ndarray,
    out_hero: np.ndarray,
    out_ent: np.ndarray,
    out_hid: np.ndarray,
    out_mask: np.ndarray,
    hst: Optional[FastPolicyRunner],
    rows_hst: Optional[np.ndarray],
    B_hst: int,
    h_hst_in: Optional[np.ndarray],
    h_hst_out: Optional[np.ndarray],
    obs_all: np.ndarray,
    mask_all: np.ndarray,
    k_ent: int,
    greedy: bool,
    seed_lrn: int,
    seed_hst: int,
    act_all: np.ndarray,
    n_lrn_slices: int = 0,
) -> None:
    nl = int(n_lrn_slices) if int(n_lrn_slices) > 0 else lrn.n_slices
    lrn.lib.fast_policy_act_pair_mt(
        lrn._w_ptr,
        lrn.pool,
        rows_lrn.ctypes.data,
        B_lrn,
        h_lrn_in.ctypes.data,
        h_lrn_out.ctypes.data,
        out_act_lrn.ctypes.data,
        out_logp_lrn.ctypes.data,
        out_val_lrn.ctypes.data,
        out_self.ctypes.data,
        out_hero.ctypes.data,
        out_ent.ctypes.data,
        out_hid.ctypes.data,
        out_mask.ctypes.data,
        hst._w_ptr if (hst is not None and B_hst > 0) else 0,
        hst.pool if (hst is not None and B_hst > 0) else 0,
        rows_hst.ctypes.data if (rows_hst is not None and B_hst > 0) else 0,
        B_hst,
        h_hst_in.ctypes.data if (h_hst_in is not None and B_hst > 0) else 0,
        h_hst_out.ctypes.data if (h_hst_out is not None and B_hst > 0) else 0,
        obs_all.ctypes.data,
        mask_all.ctypes.data,
        k_ent,
        1 if greedy else 0,
        int(seed_lrn) & 0xFFFFFFFFFFFFFFFF,
        int(seed_hst) & 0xFFFFFFFFFFFFFFFF,
        act_all.ctypes.data,
        nl,
    )


def fast_slice_ent_np(src_ent_np: np.ndarray, k_out: int, dst_flat: np.ndarray) -> np.ndarray:
    """Copy `[T, N_lrn, 24, 48]` -> `[T, N_lrn, k_out, 48]` in parallel C into `dst_flat`."""
    T, N_lrn, k_src, d_ent = src_ent_np.shape
    if k_out >= k_src:
        return src_ent_np
    n_rows = T * N_lrn
    lib = _get_c_lib()
    lib.fast_slice_ent(src_ent_np.ctypes.data, dst_flat.ctypes.data, n_rows, int(k_out))
    return dst_flat[: n_rows * int(k_out) * d_ent].reshape(T, N_lrn, int(k_out), d_ent)


# ---------------------------------------------------------------------------
# Hand-written Metal MSL kernels (GRU_Reset fwd+bwd, LogP+Ent fwd+bwd, GAE)
# ---------------------------------------------------------------------------

_MSL_SRC = r"""
#include <metal_stdlib>
#include <metal_simdgroup_matrix>
using namespace metal;

// Specialized fused GRU_Reset forward & backward using simdgroup_float8x8.
// Supports H % 32 == 0: BM=16 for H <= 256, BM=8 for 256 < H <= 512.
template <int BM, int HMAX>
inline void gru_fwd_impl(
    device const float* x_gates,
    device const float* W_hh_t,
    device const float* b_hh,
    device const float* h0,
    device const uchar* done,
    device float* y_out,
    device float* cache4,
    device const int* params,
    uint3 tg_pos,
    uint tid,
    uint sg_id,
    threadgroup float* h_s,
    threadgroup float* out_s
) {
    const int L = params[0];
    const int B = params[1];
    const int H = params[2];
    const int H3 = 3 * H;
    const int H4 = 4 * H;
    const int b0 = int(tg_pos.x) * BM;
    constexpr int R_BLK = BM / 8;         // 2 for BM=16, 1 for BM=8
    constexpr int TILE_ELEMS = BM * 16;   // 256 for BM=16, 128 for BM=8
    constexpr int PER_LANE = TILE_ELEMS / 32; // 8 for BM=16, 4 for BM=8

    for (int idx = int(tid); idx < BM * H; idx += 256) {
        int lb = idx / H;
        int j = idx - lb * H;
        int gb = b0 + lb;
        h_s[idx] = (gb < B) ? h0[gb * H + j] : 0.0f;
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);

    const int col_per_sg = (H >= 128) ? (H / 8) : 16;
    const int c_base = int(sg_id) * col_per_sg;
    threadgroup float* sg_buf = out_s + int(sg_id) * TILE_ELEMS;
    const int lane = int(tid) & 31;

    for (int t = 0; t < L; ++t) {
        const int tb_off = t * B;
        if (c_base < H) {
        for (int cs = 0; cs < col_per_sg; cs += 16) {
            const int c0 = c_base + cs;
            simdgroup_float8x8 acc[3][R_BLK][2];
            for (int g = 0; g < 3; ++g)
                for (int i = 0; i < R_BLK; ++i)
                    for (int j = 0; j < 2; ++j)
                        acc[g][i][j] = make_filled_simdgroup_matrix<float, 8, 8>(0.0f);

            for (int k = 0; k < H; k += 8) {
                simdgroup_float8x8 am[R_BLK];
                for (int i = 0; i < R_BLK; ++i)
                    simdgroup_load(am[i], h_s + (i * 8) * H + k, H);
                for (int g = 0; g < 3; ++g) {
                    int g_col = g * H + c0;
                    simdgroup_float8x8 b0m, b1m;
                    simdgroup_load(b0m, W_hh_t + k * H3 + g_col + 0, H3);
                    simdgroup_load(b1m, W_hh_t + k * H3 + g_col + 8, H3);
                    for (int i = 0; i < R_BLK; ++i) {
                        simdgroup_multiply_accumulate(acc[g][i][0], am[i], b0m, acc[g][i][0]);
                        simdgroup_multiply_accumulate(acc[g][i][1], am[i], b1m, acc[g][i][1]);
                    }
                }
            }

            float rv[PER_LANE], zv[PER_LANE], nv[PER_LANE];
            for (int i = 0; i < R_BLK; ++i) {
                simdgroup_store(acc[0][i][0], sg_buf + (i * 8) * 16 + 0, 16);
                simdgroup_store(acc[0][i][1], sg_buf + (i * 8) * 16 + 8, 16);
            }
            simdgroup_barrier(mem_flags::mem_threadgroup);
            for (int m = 0; m < PER_LANE; ++m) rv[m] = sg_buf[lane + m * 32];
            simdgroup_barrier(mem_flags::mem_threadgroup);

            for (int i = 0; i < R_BLK; ++i) {
                simdgroup_store(acc[1][i][0], sg_buf + (i * 8) * 16 + 0, 16);
                simdgroup_store(acc[1][i][1], sg_buf + (i * 8) * 16 + 8, 16);
            }
            simdgroup_barrier(mem_flags::mem_threadgroup);
            for (int m = 0; m < PER_LANE; ++m) zv[m] = sg_buf[lane + m * 32];
            simdgroup_barrier(mem_flags::mem_threadgroup);

            for (int i = 0; i < R_BLK; ++i) {
                simdgroup_store(acc[2][i][0], sg_buf + (i * 8) * 16 + 0, 16);
                simdgroup_store(acc[2][i][1], sg_buf + (i * 8) * 16 + 8, 16);
            }
            simdgroup_barrier(mem_flags::mem_threadgroup);
            for (int m = 0; m < PER_LANE; ++m) nv[m] = sg_buf[lane + m * 32];

            for (int m = 0; m < PER_LANE; ++m) {
                int p = lane + m * 32;
                int lb = p >> 4;
                int lc = p & 15;
                int gb = b0 + lb;
                if (gb < B) {
                    int col = c0 + lc;
                    int tb = tb_off + gb;
                    int xg_base = tb * H3;
                    int c_base_i = tb * H4;
                    float hh_n = nv[m] + b_hh[2 * H + col];
                    float r = 1.0f / (1.0f + exp(-(x_gates[xg_base + col] + rv[m] + b_hh[col])));
                    float z = 1.0f / (1.0f + exp(-(x_gates[xg_base + H + col] + zv[m] + b_hh[H + col])));
                    float n = tanh(x_gates[xg_base + 2 * H + col] + r * hh_n);
                    float h_old = h_s[lb * H + col];
                    float h_new = (1.0f - z) * n + z * h_old;
                    y_out[tb * H + col] = h_new;
                    cache4[c_base_i + col] = r;
                    cache4[c_base_i + H + col] = z;
                    cache4[c_base_i + 2 * H + col] = n;
                    cache4[c_base_i + 3 * H + col] = hh_n;
                }
            }
        }
        }
        threadgroup_barrier(mem_flags::mem_threadgroup);
        if (t + 1 < L) {
            for (int idx = int(tid); idx < BM * H; idx += 256) {
                int lb = idx / H;
                int j = idx - lb * H;
                int gb = b0 + lb;
                if (gb < B) {
                    float keep = (done[tb_off + gb] == 0) ? 1.0f : 0.0f;
                    h_s[idx] = y_out[(tb_off + gb) * H + j] * keep;
                }
            }
            threadgroup_barrier(mem_flags::mem_threadgroup);
        }
    }
}

kernel void gru_reset_fwd_bm16(
    device const float* x_gates [[buffer(0)]],
    device const float* W_hh_t  [[buffer(1)]],
    device const float* b_hh    [[buffer(2)]],
    device const float* h0      [[buffer(3)]],
    device const uchar* done    [[buffer(4)]],
    device float* y_out         [[buffer(5)]],
    device float* cache4        [[buffer(6)]],
    device const int* params    [[buffer(7)]],
    uint3 tg_pos [[threadgroup_position_in_grid]],
    uint tid [[thread_index_in_threadgroup]],
    uint sg_id [[simdgroup_index_in_threadgroup]]
) {
    threadgroup float h_s[16 * 256];
    threadgroup float out_s[8 * 16 * 16];
    gru_fwd_impl<16, 256>(x_gates, W_hh_t, b_hh, h0, done, y_out, cache4, params, tg_pos, tid, sg_id, h_s, out_s);
}

kernel void gru_reset_fwd_bm8(
    device const float* x_gates [[buffer(0)]],
    device const float* W_hh_t  [[buffer(1)]],
    device const float* b_hh    [[buffer(2)]],
    device const float* h0      [[buffer(3)]],
    device const uchar* done    [[buffer(4)]],
    device float* y_out         [[buffer(5)]],
    device float* cache4        [[buffer(6)]],
    device const int* params    [[buffer(7)]],
    uint3 tg_pos [[threadgroup_position_in_grid]],
    uint tid [[thread_index_in_threadgroup]],
    uint sg_id [[simdgroup_index_in_threadgroup]]
) {
    threadgroup float h_s[8 * 512];
    threadgroup float out_s[8 * 8 * 16];
    gru_fwd_impl<8, 512>(x_gates, W_hh_t, b_hh, h0, done, y_out, cache4, params, tg_pos, tid, sg_id, h_s, out_s);
}

template <int BM, int HMAX>
inline void gru_bwd_impl(
    device const float* dy,
    device const float* y_out,
    device const float* h0,
    device const float* cache4,
    device const float* W_hh,
    device const uchar* done,
    device float* dx_gates,
    device float* d_hh_gates,
    device float* dh0,
    device const int* params,
    uint3 tg_pos,
    uint tid,
    uint sg_id,
    threadgroup float* dh_s,
    threadgroup float* out_s
) {
    const int L = params[0];
    const int B = params[1];
    const int H = params[2];
    const int H3 = 3 * H;
    const int H4 = 4 * H;
    const int b0 = int(tg_pos.x) * BM;
    constexpr int R_BLK = BM / 8;
    constexpr int TILE_ELEMS = BM * 16;
    constexpr int PER_LANE = TILE_ELEMS / 32;

    for (int idx = int(tid); idx < BM * H; idx += 256) {
        dh_s[idx] = 0.0f;
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);

    const int col_per_sg = (H >= 128) ? (H / 8) : 16;
    const int c_base = int(sg_id) * col_per_sg;
    threadgroup float* sg_buf = out_s + int(sg_id) * TILE_ELEMS;
    const int lane = int(tid) & 31;

    for (int t = L - 1; t >= 0; --t) {
        const int tb_off = t * B;
        const int prev_tb_off = (t - 1) * B;

        // Pass 1: pointwise gate gradients + store dh * z into dh_s
        for (int idx = int(tid); idx < BM * H; idx += 256) {
            int lb = idx / H;
            int col = idx - lb * H;
            int gb = b0 + lb;
            if (gb < B) {
                int tb = tb_off + gb;
                int c_base_i = tb * H4;
                int g_base = tb * H3;
                float r = cache4[c_base_i + col];
                float z = cache4[c_base_i + H + col];
                float n = cache4[c_base_i + 2 * H + col];
                float hh_n = cache4[c_base_i + 3 * H + col];

                float h_prev;
                if (t == 0) {
                    h_prev = h0[gb * H + col];
                } else {
                    int ptb = prev_tb_off + gb;
                    float keep_prev = (done[ptb] == 0) ? 1.0f : 0.0f;
                    h_prev = y_out[ptb * H + col] * keep_prev;
                }

                float dh = dy[tb * H + col] + dh_s[idx];
                float dn = dh * (1.0f - z);
                float dn_pre = dn * (1.0f - n * n);
                float d_hh_n = dn_pre * r;
                float dr_pre = dn_pre * hh_n * r * (1.0f - r);
                float dz_pre = dh * (h_prev - n) * z * (1.0f - z);

                dx_gates[g_base + col] = dr_pre;
                dx_gates[g_base + H + col] = dz_pre;
                dx_gates[g_base + 2 * H + col] = dn_pre;

                d_hh_gates[g_base + col] = dr_pre;
                d_hh_gates[g_base + H + col] = dz_pre;
                d_hh_gates[g_base + 2 * H + col] = d_hh_n;

                dh_s[idx] = dh * z;
            } else {
                // Keep unused padding rows zeroed for simdgroup GEMM A-matrix loads?
                // W_hh[3H, H] has finite weights, unused rows only write out-of-bounds gb >= B which are skipped.
            }
        }
        threadgroup_barrier(mem_flags::mem_device | mem_flags::mem_threadgroup);

        // Pass 2: dh_prev = dh_s + d_hh_gates[t] @ W_hh
        device const float* d_hh_t = d_hh_gates + tb_off * H3;
        if (c_base < H) {
        for (int cs = 0; cs < col_per_sg; cs += 16) {
            const int c0 = c_base + cs;
            simdgroup_float8x8 acc[R_BLK][2];
            for (int i = 0; i < R_BLK; ++i)
                for (int j = 0; j < 2; ++j)
                    acc[i][j] = make_filled_simdgroup_matrix<float, 8, 8>(0.0f);

            for (int k = 0; k < H3; k += 8) {
                simdgroup_float8x8 am[R_BLK];
                for (int i = 0; i < R_BLK; ++i) {
                    int row_i = b0 + i * 8;
                    // Guard partial tail tile? If B % 16 != 0, clamp row pointer safely to valid row < B
                    // Wait: row stride is H3; if B is tail, safe load per valid row? Better: handle clean or pad B to 16 in Python if needed,
                    // OR clamp rows: actually in practice B=512 or B=504; let's handle tail safely if b0 + BM > B!
                    if (b0 + BM <= B) {
                        simdgroup_load(am[i], d_hh_t + row_i * H3 + k, H3);
                    }
                }
                if (b0 + BM <= B) {
                    simdgroup_float8x8 b0m, b1m;
                    simdgroup_load(b0m, W_hh + k * H + c0 + 0, H);
                    simdgroup_load(b1m, W_hh + k * H + c0 + 8, H);
                    for (int i = 0; i < R_BLK; ++i) {
                        simdgroup_multiply_accumulate(acc[i][0], am[i], b0m, acc[i][0]);
                        simdgroup_multiply_accumulate(acc[i][1], am[i], b1m, acc[i][1]);
                    }
                }
            }

            if (b0 + BM <= B) {
                for (int i = 0; i < R_BLK; ++i) {
                    simdgroup_store(acc[i][0], sg_buf + (i * 8) * 16 + 0, 16);
                    simdgroup_store(acc[i][1], sg_buf + (i * 8) * 16 + 8, 16);
                }
                simdgroup_barrier(mem_flags::mem_threadgroup);
                for (int m = 0; m < PER_LANE; ++m) {
                    int p = lane + m * 32;
                    int lb = p >> 4;
                    int lc = p & 15;
                    int col = c0 + lc;
                    int gb = b0 + lb;
                    float dh_prev = dh_s[lb * H + col] + sg_buf[p];
                    if (t > 0) {
                        float keep_prev = (done[prev_tb_off + gb] == 0) ? 1.0f : 0.0f;
                        dh_s[lb * H + col] = dh_prev * keep_prev;
                    } else {
                        dh0[gb * H + col] = dh_prev;
                    }
                }
                simdgroup_barrier(mem_flags::mem_threadgroup);
            } else {
                // Tail fallback (scalar within lane for any partial last block B % BM != 0)
                for (int m = 0; m < PER_LANE; ++m) {
                    int p = lane + m * 32;
                    int lb = p >> 4;
                    int lc = p & 15;
                    int gb = b0 + lb;
                    if (gb < B) {
                        int col = c0 + lc;
                        device const float* row_ptr = d_hh_t + gb * H3;
                        float dot = 0.0f;
                        for (int k = 0; k < H3; ++k) dot += row_ptr[k] * W_hh[k * H + col];
                        float dh_prev = dh_s[lb * H + col] + dot;
                        if (t > 0) {
                            float keep_prev = (done[prev_tb_off + gb] == 0) ? 1.0f : 0.0f;
                            dh_s[lb * H + col] = dh_prev * keep_prev;
                        } else {
                            dh0[gb * H + col] = dh_prev;
                        }
                    }
                }
            }
        }
        }
        threadgroup_barrier(mem_flags::mem_threadgroup);
    }
}

kernel void gru_reset_bwd_bm16(
    device const float* dy         [[buffer(0)]],
    device const float* y_out      [[buffer(1)]],
    device const float* h0         [[buffer(2)]],
    device const float* cache4     [[buffer(3)]],
    device const float* W_hh       [[buffer(4)]],
    device const uchar* done       [[buffer(5)]],
    device float* dx_gates         [[buffer(6)]],
    device float* d_hh_gates       [[buffer(7)]],
    device float* dh0              [[buffer(8)]],
    device const int* params       [[buffer(9)]],
    uint3 tg_pos [[threadgroup_position_in_grid]],
    uint tid [[thread_index_in_threadgroup]],
    uint sg_id [[simdgroup_index_in_threadgroup]]
) {
    threadgroup float dh_s[16 * 256];
    threadgroup float out_s[8 * 16 * 16];
    gru_bwd_impl<16, 256>(dy, y_out, h0, cache4, W_hh, done, dx_gates, d_hh_gates, dh0, params, tg_pos, tid, sg_id, dh_s, out_s);
}

kernel void gru_reset_bwd_bm8(
    device const float* dy         [[buffer(0)]],
    device const float* y_out      [[buffer(1)]],
    device const float* h0         [[buffer(2)]],
    device const float* cache4     [[buffer(3)]],
    device const float* W_hh       [[buffer(4)]],
    device const uchar* done       [[buffer(5)]],
    device float* dx_gates         [[buffer(6)]],
    device float* d_hh_gates       [[buffer(7)]],
    device float* dh0              [[buffer(8)]],
    device const int* params       [[buffer(9)]],
    uint3 tg_pos [[threadgroup_position_in_grid]],
    uint tid [[thread_index_in_threadgroup]],
    uint sg_id [[simdgroup_index_in_threadgroup]]
) {
    threadgroup float dh_s[8 * 512];
    threadgroup float out_s[8 * 8 * 16];
    gru_bwd_impl<8, 512>(dy, y_out, h0, cache4, W_hh, done, dx_gates, d_hh_gates, dh0, params, tg_pos, tid, sg_id, dh_s, out_s);
}

// Wide-H (512 < H <= 2048, H % 128 == 0) GRU kernels using disjoint 8-row device state slice
kernel void gru_reset_fwd_bm8_wide(
    device const float* x_gates [[buffer(0)]],
    device const float* W_hh_t  [[buffer(1)]],
    device const float* b_hh    [[buffer(2)]],
    device const float* h0      [[buffer(3)]],
    device const uchar* done    [[buffer(4)]],
    device float* y_out         [[buffer(5)]],
    device float* cache4        [[buffer(6)]],
    device float* h_cur         [[buffer(7)]],
    device const int* params    [[buffer(8)]],
    uint3 tg_pos [[threadgroup_position_in_grid]],
    uint tid [[thread_index_in_threadgroup]],
    uint sg_id [[simdgroup_index_in_threadgroup]]
) {
    const int L = params[0];
    const int B = params[1];
    const int H = params[2];
    const int H3 = 3 * H;
    const int H4 = 4 * H;
    const int b0 = int(tg_pos.x) * 8;
    device float* h_tg = h_cur + b0 * H;
    threadgroup float out_s[8 * 8 * 16];

    for (int idx = int(tid); idx < 8 * H; idx += 256) {
        int lb = idx / H;
        int j = idx - lb * H;
        int gb = b0 + lb;
        h_tg[idx] = (gb < B) ? h0[gb * H + j] : 0.0f;
    }
    threadgroup_barrier(mem_flags::mem_device);

    const int col_per_sg = H / 8;
    const int c_base = int(sg_id) * col_per_sg;
    threadgroup float* sg_buf = out_s + int(sg_id) * 128;
    const int lane = int(tid) & 31;

    for (int t = 0; t < L; ++t) {
        const int tb_off = t * B;
        for (int cs = 0; cs < col_per_sg; cs += 16) {
            const int c0 = c_base + cs;
            simdgroup_float8x8 acc[3][2];
            for (int g = 0; g < 3; ++g)
                for (int j = 0; j < 2; ++j)
                    acc[g][j] = make_filled_simdgroup_matrix<float, 8, 8>(0.0f);

            for (int k = 0; k < H; k += 8) {
                simdgroup_float8x8 am;
                simdgroup_load(am, h_tg + k, H);
                for (int g = 0; g < 3; ++g) {
                    int g_col = g * H + c0;
                    simdgroup_float8x8 b0m, b1m;
                    simdgroup_load(b0m, W_hh_t + k * H3 + g_col + 0, H3);
                    simdgroup_load(b1m, W_hh_t + k * H3 + g_col + 8, H3);
                    simdgroup_multiply_accumulate(acc[g][0], am, b0m, acc[g][0]);
                    simdgroup_multiply_accumulate(acc[g][1], am, b1m, acc[g][1]);
                }
            }

            float rv[4], zv[4], nv[4];
            simdgroup_store(acc[0][0], sg_buf + 0, 16);
            simdgroup_store(acc[0][1], sg_buf + 8, 16);
            simdgroup_barrier(mem_flags::mem_threadgroup);
            for (int m = 0; m < 4; ++m) rv[m] = sg_buf[lane + m * 32];
            simdgroup_barrier(mem_flags::mem_threadgroup);

            simdgroup_store(acc[1][0], sg_buf + 0, 16);
            simdgroup_store(acc[1][1], sg_buf + 8, 16);
            simdgroup_barrier(mem_flags::mem_threadgroup);
            for (int m = 0; m < 4; ++m) zv[m] = sg_buf[lane + m * 32];
            simdgroup_barrier(mem_flags::mem_threadgroup);

            simdgroup_store(acc[2][0], sg_buf + 0, 16);
            simdgroup_store(acc[2][1], sg_buf + 8, 16);
            simdgroup_barrier(mem_flags::mem_threadgroup);
            for (int m = 0; m < 4; ++m) nv[m] = sg_buf[lane + m * 32];

            for (int m = 0; m < 4; ++m) {
                int p = lane + m * 32;
                int lb = p >> 4;
                int lc = p & 15;
                int gb = b0 + lb;
                if (gb < B) {
                    int col = c0 + lc;
                    int tb = tb_off + gb;
                    int xg_base = tb * H3;
                    int c_base_i = tb * H4;
                    float hh_n = nv[m] + b_hh[2 * H + col];
                    float r = 1.0f / (1.0f + exp(-(x_gates[xg_base + col] + rv[m] + b_hh[col])));
                    float z = 1.0f / (1.0f + exp(-(x_gates[xg_base + H + col] + zv[m] + b_hh[H + col])));
                    float n = tanh(x_gates[xg_base + 2 * H + col] + r * hh_n);
                    float h_old = h_tg[lb * H + col];
                    float h_new = (1.0f - z) * n + z * h_old;
                    y_out[tb * H + col] = h_new;
                    cache4[c_base_i + col] = r;
                    cache4[c_base_i + H + col] = z;
                    cache4[c_base_i + 2 * H + col] = n;
                    cache4[c_base_i + 3 * H + col] = hh_n;
                }
            }
        }
        threadgroup_barrier(mem_flags::mem_device);
        if (t + 1 < L) {
            for (int idx = int(tid); idx < 8 * H; idx += 256) {
                int lb = idx / H;
                int j = idx - lb * H;
                int gb = b0 + lb;
                if (gb < B) {
                    float keep = (done[tb_off + gb] == 0) ? 1.0f : 0.0f;
                    h_tg[idx] = y_out[(tb_off + gb) * H + j] * keep;
                }
            }
            threadgroup_barrier(mem_flags::mem_device);
        }
    }
}

kernel void gru_reset_bwd_bm8_wide(
    device const float* dy         [[buffer(0)]],
    device const float* y_out      [[buffer(1)]],
    device const float* h0         [[buffer(2)]],
    device const float* cache4     [[buffer(3)]],
    device const float* W_hh       [[buffer(4)]],
    device const uchar* done       [[buffer(5)]],
    device float* dx_gates         [[buffer(6)]],
    device float* d_hh_gates       [[buffer(7)]],
    device float* dh0              [[buffer(8)]],
    device float* dh_cur           [[buffer(9)]],
    device const int* params       [[buffer(10)]],
    uint3 tg_pos [[threadgroup_position_in_grid]],
    uint tid [[thread_index_in_threadgroup]],
    uint sg_id [[simdgroup_index_in_threadgroup]]
) {
    const int L = params[0];
    const int B = params[1];
    const int H = params[2];
    const int H3 = 3 * H;
    const int H4 = 4 * H;
    const int b0 = int(tg_pos.x) * 8;
    device float* dh_tg = dh_cur + b0 * H;
    threadgroup float out_s[8 * 8 * 16];

    for (int idx = int(tid); idx < 8 * H; idx += 256) {
        dh_tg[idx] = 0.0f;
    }
    threadgroup_barrier(mem_flags::mem_device);

    const int col_per_sg = H / 8;
    const int c_base = int(sg_id) * col_per_sg;
    threadgroup float* sg_buf = out_s + int(sg_id) * 128;
    const int lane = int(tid) & 31;

    for (int t = L - 1; t >= 0; --t) {
        const int tb_off = t * B;
        const int prev_tb_off = (t - 1) * B;

        for (int idx = int(tid); idx < 8 * H; idx += 256) {
            int lb = idx / H;
            int col = idx - lb * H;
            int gb = b0 + lb;
            if (gb < B) {
                int tb = tb_off + gb;
                int c_base_i = tb * H4;
                int g_base = tb * H3;
                float r = cache4[c_base_i + col];
                float z = cache4[c_base_i + H + col];
                float n = cache4[c_base_i + 2 * H + col];
                float hh_n = cache4[c_base_i + 3 * H + col];

                float h_prev;
                if (t == 0) {
                    h_prev = h0[gb * H + col];
                } else {
                    int ptb = prev_tb_off + gb;
                    float keep_prev = (done[ptb] == 0) ? 1.0f : 0.0f;
                    h_prev = y_out[ptb * H + col] * keep_prev;
                }

                float dh = dy[tb * H + col] + dh_tg[idx];
                float dn = dh * (1.0f - z);
                float dn_pre = dn * (1.0f - n * n);
                float d_hh_n = dn_pre * r;
                float dr_pre = dn_pre * hh_n * r * (1.0f - r);
                float dz_pre = dh * (h_prev - n) * z * (1.0f - z);

                dx_gates[g_base + col] = dr_pre;
                dx_gates[g_base + H + col] = dz_pre;
                dx_gates[g_base + 2 * H + col] = dn_pre;

                d_hh_gates[g_base + col] = dr_pre;
                d_hh_gates[g_base + H + col] = dz_pre;
                d_hh_gates[g_base + 2 * H + col] = d_hh_n;

                dh_tg[idx] = dh * z;
            }
        }
        threadgroup_barrier(mem_flags::mem_device);

        device const float* d_hh_t = d_hh_gates + tb_off * H3;
        for (int cs = 0; cs < col_per_sg; cs += 16) {
            const int c0 = c_base + cs;
            if (b0 + 8 <= B) {
                simdgroup_float8x8 acc[2];
                acc[0] = make_filled_simdgroup_matrix<float, 8, 8>(0.0f);
                acc[1] = make_filled_simdgroup_matrix<float, 8, 8>(0.0f);
                for (int k = 0; k < H3; k += 8) {
                    simdgroup_float8x8 am, b0m, b1m;
                    simdgroup_load(am, d_hh_t + b0 * H3 + k, H3);
                    simdgroup_load(b0m, W_hh + k * H + c0 + 0, H);
                    simdgroup_load(b1m, W_hh + k * H + c0 + 8, H);
                    simdgroup_multiply_accumulate(acc[0], am, b0m, acc[0]);
                    simdgroup_multiply_accumulate(acc[1], am, b1m, acc[1]);
                }
                simdgroup_store(acc[0], sg_buf + 0, 16);
                simdgroup_store(acc[1], sg_buf + 8, 16);
                simdgroup_barrier(mem_flags::mem_threadgroup);
                for (int m = 0; m < 4; ++m) {
                    int p = lane + m * 32;
                    int lb = p >> 4;
                    int lc = p & 15;
                    int col = c0 + lc;
                    int gb = b0 + lb;
                    float dh_prev = dh_tg[lb * H + col] + sg_buf[p];
                    if (t > 0) {
                        float keep_prev = (done[prev_tb_off + gb] == 0) ? 1.0f : 0.0f;
                        dh_tg[lb * H + col] = dh_prev * keep_prev;
                    } else {
                        dh0[gb * H + col] = dh_prev;
                    }
                }
                simdgroup_barrier(mem_flags::mem_threadgroup);
            } else {
                for (int m = 0; m < 4; ++m) {
                    int p = lane + m * 32;
                    int lb = p >> 4;
                    int lc = p & 15;
                    int gb = b0 + lb;
                    if (gb < B) {
                        int col = c0 + lc;
                        device const float* row_ptr = d_hh_t + gb * H3;
                        float dot = 0.0f;
                        for (int k = 0; k < H3; ++k) dot += row_ptr[k] * W_hh[k * H + col];
                        float dh_prev = dh_tg[lb * H + col] + dot;
                        if (t > 0) {
                            float keep_prev = (done[prev_tb_off + gb] == 0) ? 1.0f : 0.0f;
                            dh_tg[lb * H + col] = dh_prev * keep_prev;
                        } else {
                            dh0[gb * H + col] = dh_prev;
                        }
                    }
                }
            }
        }
        threadgroup_barrier(mem_flags::mem_device | mem_flags::mem_threadgroup);
    }
}

// ---------------------------------------------------------------------------
// Fused multi-discrete masked logp_ent forward & backward (1 thread per row)
// ---------------------------------------------------------------------------

inline void head_stats(
    const device float* lo,
    const device uchar* mask_row,
    int mask_zero_attack,
    int n,
    int chosen,
    thread float& out_lp,
    thread float& out_ent
) {
    float mx = -3.402823466e+38f;
    for (int i = 0; i < n; ++i) {
        bool ok = (!mask_row) || ((mask_row[i] != 0) && !(i == 0 && mask_zero_attack));
        float v = ok ? lo[i] : -3.402823466e+38f;
        if (v > mx) mx = v;
    }
    float sum_e = 0.0f;
    for (int i = 0; i < n; ++i) {
        bool ok = (!mask_row) || ((mask_row[i] != 0) && !(i == 0 && mask_zero_attack));
        if (ok) sum_e += exp(lo[i] - mx);
    }
    float lse = mx + log(sum_e);
    float ent = 0.0f;
    for (int i = 0; i < n; ++i) {
        bool ok = (!mask_row) || ((mask_row[i] != 0) && !(i == 0 && mask_zero_attack));
        if (ok) {
            float ls = lo[i] - lse;
            float p = exp(ls);
            float ls_c = ls < -1e4f ? -1e4f : ls;
            ent -= p * ls_c;
        }
    }
    out_lp = lo[chosen] - lse;
    out_ent = ent;
}

inline void head_grad(
    const device float* lo,
    const device uchar* mask_row,
    int mask_zero_attack,
    int n,
    int chosen,
    float w_lp,
    float w_ent,
    device float* d_lo
) {
    float mx = -3.402823466e+38f;
    for (int i = 0; i < n; ++i) {
        bool ok = (!mask_row) || ((mask_row[i] != 0) && !(i == 0 && mask_zero_attack));
        float v = ok ? lo[i] : -3.402823466e+38f;
        if (v > mx) mx = v;
    }
    float sum_e = 0.0f;
    for (int i = 0; i < n; ++i) {
        bool ok = (!mask_row) || ((mask_row[i] != 0) && !(i == 0 && mask_zero_attack));
        if (ok) sum_e += exp(lo[i] - mx);
    }
    float lse = mx + log(sum_e);
    float H_unclamped = 0.0f;
    for (int i = 0; i < n; ++i) {
        bool ok = (!mask_row) || ((mask_row[i] != 0) && !(i == 0 && mask_zero_attack));
        if (ok) {
            float ls = lo[i] - lse;
            float p = exp(ls);
            float ls_c = ls < -1e4f ? -1e4f : ls;
            H_unclamped -= p * ls_c;
        }
    }
    // Wait: d(-sum p_k * clamp(ls_k))/d(lo_j) = -p_j * (clamp(ls_j) + H_eff)
    // Check exact derivative with clamp_min(-1e4f): for normal logits ls > -1e4f, exact derivative is -p_j * (ls_j + H).
    // Include indicator I(ls >= -1e4) term cleanly: dL/d(ls_k) = -p_k * (clamp(ls_k) + I(ls_k >= -1e4)), wait:
    // H = -sum_k p_k * c_k; d(log p_k)/d(lo_j) = delta_kj - p_j; d(p_k)/d(lo_j) = p_k*(delta_kj - p_j)
    // => dH/d(lo_j) = -sum_k [p_k*(delta_kj - p_j)*c_k + p_k * mask_k * (delta_kj - p_j)]
    // = -p_j*(c_j + H) - p_j*(mask_j - sum_k p_k * mask_k). When all valid ls >= -1e4, mask_j=1 & sum_k p_k mask_k=1 -> cancels!
    float sum_pm = 0.0f;
    for (int i = 0; i < n; ++i) {
        bool ok = (!mask_row) || ((mask_row[i] != 0) && !(i == 0 && mask_zero_attack));
        if (ok) {
            float ls = lo[i] - lse;
            if (ls >= -1e4f) sum_pm += exp(ls);
        }
    }
    for (int i = 0; i < n; ++i) {
        bool ok = (!mask_row) || ((mask_row[i] != 0) && !(i == 0 && mask_zero_attack));
        if (!ok) {
            d_lo[i] = 0.0f;
        } else {
            float ls = lo[i] - lse;
            float p = exp(ls);
            float ls_c = ls < -1e4f ? -1e4f : ls;
            float m_j = (ls >= -1e4f) ? 1.0f : 0.0f;
            float dlp = ((i == chosen) ? 1.0f : 0.0f) - p;
            float dent = -p * (ls_c + H_unclamped + m_j - sum_pm);
            d_lo[i] = w_lp * dlp + w_ent * dent;
        }
    }
}

constant uchar HERO_ZERO_SUB[11][12] = {
    {0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0}, // 0 warden: W, R
    {0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0}, // 1 ash: Q, W
    {0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0}, // 2 aatrox: R
    {0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0}, // 3 riven: W
    {0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0}, // 4 fiora: E
    {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, // 5 irelia: none
    {0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0}, // 6 camille: Q
    {0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0}, // 7 darius: Q, W
    {0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0}, // 8 mordekaiser: W
    {0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0}, // 9 volibear: Q
    {0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0}  // 10 sett: Q
};

inline void hero_uses_f(int hid, int a0, thread float& u0, thread float& u1, thread float& u2) {
    int h = (hid >= 0 && hid < 11) ? hid : 0;
    if (HERO_ZERO_SUB[h][a0] != 0) {
        u0 = 0.0f; u1 = 0.0f; u2 = 0.0f;
        return;
    }
    if (a0 == 1 || a0 == 2 || a0 == 8) {
        u0 = 1.0f; u1 = 1.0f; u2 = 0.0f;
    } else if (a0 == 3) {
        u0 = 0.0f; u1 = 0.0f; u2 = 1.0f;
    } else if (a0 >= 4 && a0 <= 7) {
        u0 = 1.0f; u1 = 1.0f; u2 = 1.0f;
    } else {
        u0 = 0.0f; u1 = 0.0f; u2 = 0.0f;
    }
}

kernel void logp_ent_fwd(
    device const float* lt_raw    [[buffer(0)]],
    device const float* ld        [[buffer(1)]],
    device const float* lr        [[buffer(2)]],
    device const float* lg_sub    [[buffer(3)]],
    device const uchar* mask_all  [[buffer(4)]], // [N, mask_n] (12 + 25)
    device const int64_t* act     [[buffer(5)]], // [N, 4]
    device const int* hero_id     [[buffer(6)]], // [N]
    device float* out_logp        [[buffer(7)]],
    device float* out_ent         [[buffer(8)]],
    device float* out_tent        [[buffer(9)]],
    device const int* params      [[buffer(10)]], // [N, G, mask_n]
    uint idx [[thread_position_in_grid]]
) {
    const int N = params[0];
    if (int(idx) >= N) return;
    const int G = params[1];
    const int mask_n = params[2];
    int b = int(idx);

    int a0 = int(act[b * 4 + 0]);
    int a1 = int(act[b * 4 + 1]);
    int a2 = int(act[b * 4 + 2]);
    int a3 = int(act[b * 4 + 3]);

    const device uchar* mb = mask_all + b * mask_n;
    float lp0, e0, lp1, e1, lp2, e2, lp3, e3;
    head_stats(lt_raw + b * 12, mb, 0, 12, a0, lp0, e0);
    head_stats(ld + b * 16, nullptr, 0, 16, a1, lp1, e1);
    head_stats(lr + b * 3, nullptr, 0, 3, a2, lp2, e2);
    head_stats(lg_sub + b * G, mb + 12, (a0 == 3) ? 1 : 0, G, a3, lp3, e3);

    float u0, u1, u2;
    hero_uses_f(hero_id[b], a0, u0, u1, u2);
    out_logp[b] = lp0 + u0 * lp1 + u1 * lp2 + u2 * lp3;
    out_ent[b]  = e0 + 0.25f * (u0 * e1 + u1 * e2 + u2 * e3);
    out_tent[b] = e0;
}

kernel void logp_ent_bwd(
    device const float* d_logp    [[buffer(0)]],
    device const float* d_ent     [[buffer(1)]],
    device const float* d_tent    [[buffer(2)]],
    device const float* lt_raw    [[buffer(3)]],
    device const float* ld        [[buffer(4)]],
    device const float* lr        [[buffer(5)]],
    device const float* lg_sub    [[buffer(6)]],
    device const uchar* mask_all  [[buffer(7)]],
    device const int64_t* act     [[buffer(8)]],
    device const int* hero_id     [[buffer(9)]],
    device float* d_lt_raw        [[buffer(10)]],
    device float* d_ld            [[buffer(11)]],
    device float* d_lr            [[buffer(12)]],
    device float* d_lg_sub        [[buffer(13)]],
    device const int* params      [[buffer(14)]],
    uint idx [[thread_position_in_grid]]
) {
    const int N = params[0];
    if (int(idx) >= N) return;
    const int G = params[1];
    const int mask_n = params[2];
    int b = int(idx);

    int a0 = int(act[b * 4 + 0]);
    int a1 = int(act[b * 4 + 1]);
    int a2 = int(act[b * 4 + 2]);
    int a3 = int(act[b * 4 + 3]);

    float u0, u1, u2;
    hero_uses_f(hero_id[b], a0, u0, u1, u2);

    float glp = d_logp[b];
    float ge = d_ent[b];
    float gt = d_tent[b];
    const device uchar* mb = mask_all + b * mask_n;

    head_grad(lt_raw + b * 12, mb, 0, 12, a0, glp, ge + gt, d_lt_raw + b * 12);
    head_grad(ld + b * 16, nullptr, 0, 16, a1, glp * u0, ge * 0.25f * u0, d_ld + b * 16);
    head_grad(lr + b * 3, nullptr, 0, 3, a2, glp * u1, ge * 0.25f * u1, d_lr + b * 3);
    head_grad(lg_sub + b * G, mb + 12, (a0 == 3) ? 1 : 0, G, a3, glp * u2, ge * 0.25f * u2, d_lg_sub + b * G);
}

// ---------------------------------------------------------------------------
// Fused GAE kernel (1 thread per lane)
// ---------------------------------------------------------------------------
kernel void gae_fwd(
    device const float* b_rew  [[buffer(0)]], // [T, N]
    device const float* b_val  [[buffer(1)]], // [T, N]
    device const uchar* b_done [[buffer(2)]], // [T, N]
    device const float* nxt_v  [[buffer(3)]], // [N]
    device float* adv_out      [[buffer(4)]], // [T, N]
    device float* ret_out      [[buffer(5)]], // [T, N]
    device const float* fpar   [[buffer(6)]], // [gamma, lam]
    device const int* ipar     [[buffer(7)]], // [T, N]
    uint idx [[thread_position_in_grid]]
) {
    const int T = ipar[0];
    const int N = ipar[1];
    if (int(idx) >= N) return;
    const float gamma = fpar[0];
    const float lam = fpar[1];
    const float glam = gamma * lam;

    float last = 0.0f;
    float nv = nxt_v[idx];
    for (int t = T - 1; t >= 0; --t) {
        int off = t * N + int(idx);
        float nonterm = (b_done[off] == 0) ? 1.0f : 0.0f;
        float v_t = b_val[off];
        float delta = b_rew[off] + gamma * nv * nonterm - v_t;
        last = delta + glam * nonterm * last;
        adv_out[off] = last;
        ret_out[off] = last + v_t;
        nv = v_t;
    }
}

// ---------------------------------------------------------------------------
// Bucketed sentinel index compaction (avoids dynamic MPSGraph shapes)
// ---------------------------------------------------------------------------
kernel void compact_mask_idx(
    device const uchar* mask_u8   [[buffer(0)]],
    device int64_t* out_idx       [[buffer(1)]],
    device atomic_uint* counter   [[buffer(2)]],
    device const int* params      [[buffer(3)]], // [N_ent, M_pad]
    uint3 tg_pos                  [[threadgroup_position_in_grid]],
    uint tid                      [[thread_index_in_threadgroup]],
    uint sg_id                    [[simdgroup_index_in_threadgroup]],
    uint lane                     [[thread_index_in_simdgroup]]
) {
    const int N = params[0];
    const int M_pad = params[1];
    const int gid = int(tg_pos.x) * 256 + int(tid);
    const uint v = (gid < N && mask_u8[gid] != 0) ? 1u : 0u;
    const uint sg_off = simd_prefix_exclusive_sum(v);
    const uint sg_tot = simd_sum(v);

    threadgroup uint sg_totals[8];
    threadgroup uint tg_base_s;
    if (lane == 0) sg_totals[sg_id] = sg_tot;
    threadgroup_barrier(mem_flags::mem_threadgroup);

    if (tid == 0) {
        uint running = 0u;
        for (int s = 0; s < 8; ++s) {
            uint c = sg_totals[s];
            sg_totals[s] = running;
            running += c;
        }
        tg_base_s = (running > 0u) ? atomic_fetch_add_explicit(counter, running, memory_order_relaxed) : 0u;
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);

    if (v != 0u) {
        uint pos = tg_base_s + sg_totals[sg_id] + sg_off;
        if (int(pos) < M_pad) {
            out_idx[pos] = int64_t(gid);
        }
    }
}
"""


def _get_msl():
    global _MSL_LIB
    if _MSL_LIB is None:
        _MSL_LIB = torch.mps.compile_shader(_MSL_SRC)
    return _MSL_LIB


class _GRUResetMPSFn(torch.autograd.Function):
    @staticmethod
    def forward(ctx, x_seq: torch.Tensor, h0: torch.Tensor, done_seq: torch.Tensor, w_ih: torch.Tensor, b_ih: torch.Tensor, w_hh: torch.Tensor, b_hh: torch.Tensor):
        L, B, H = x_seq.shape
        valid_h = (H == 64) or (128 <= H <= 2048 and H % 128 == 0)
        assert valid_h and h0.shape == (1, B, H) and done_seq.shape == (L, B)
        dev = x_seq.device
        x_gates = F.linear(x_seq, w_ih, b_ih).contiguous()
        w_hh_t = w_hh.t().contiguous()
        h0_c = h0[0].contiguous()
        done_u8 = done_seq.to(torch.uint8).contiguous()

        y_out = torch.empty((L, B, H), dtype=torch.float32, device=dev)
        cache4 = torch.empty((L, B, 4 * H), dtype=torch.float32, device=dev)
        params = torch.tensor([L, B, H], dtype=torch.int32, device=dev)

        lib = _get_msl()
        bm = 16 if H <= 256 else 8
        n_tg = (B + bm - 1) // bm
        if H > 512:
            b_pad = n_tg * 8
            h_cur = torch.empty((b_pad, H), dtype=torch.float32, device=dev)
            lib.gru_reset_fwd_bm8_wide(
                x_gates, w_hh_t, b_hh.contiguous(), h0_c, done_u8,
                y_out, cache4, h_cur, params,
                threads=(n_tg * 256, 1, 1),
                group_size=(256, 1, 1),
            )
        else:
            fn = lib.gru_reset_fwd_bm16 if bm == 16 else lib.gru_reset_fwd_bm8
            fn(
                x_gates, w_hh_t, b_hh.contiguous(), h0_c, done_u8,
                y_out, cache4, params,
                threads=(n_tg * 256, 1, 1),
                group_size=(256, 1, 1),
            )
        ctx.save_for_backward(x_seq, y_out, h0_c, cache4, w_ih, w_hh, done_u8, params)
        ctx.bm = bm
        return y_out

    @staticmethod
    def backward(ctx, dy: torch.Tensor):
        x_seq, y_out, h0_c, cache4, w_ih, w_hh, done_u8, params = ctx.saved_tensors
        L, B, H = x_seq.shape
        dev = x_seq.device
        dy_c = dy.contiguous()

        dx_gates = torch.empty((L, B, 3 * H), dtype=torch.float32, device=dev)
        d_hh_gates = torch.empty((L, B, 3 * H), dtype=torch.float32, device=dev)
        dh0 = torch.empty((B, H), dtype=torch.float32, device=dev)

        lib = _get_msl()
        bm = ctx.bm
        n_tg = (B + bm - 1) // bm
        if H > 512:
            b_pad = n_tg * 8
            dh_cur = torch.empty((b_pad, H), dtype=torch.float32, device=dev)
            lib.gru_reset_bwd_bm8_wide(
                dy_c, y_out, h0_c, cache4, w_hh.contiguous(), done_u8,
                dx_gates, d_hh_gates, dh0, dh_cur, params,
                threads=(n_tg * 256, 1, 1),
                group_size=(256, 1, 1),
            )
        else:
            fn = lib.gru_reset_bwd_bm16 if bm == 16 else lib.gru_reset_bwd_bm8
            fn(
                dy_c, y_out, h0_c, cache4, w_hh.contiguous(), done_u8,
                dx_gates, d_hh_gates, dh0, params,
                threads=(n_tg * 256, 1, 1),
                group_size=(256, 1, 1),
            )

        # Compute GEMM weight/input grads on MPS
        dxg_2d = dx_gates.view(L * B, 3 * H)
        dhh_2d = d_hh_gates.view(L * B, 3 * H)
        x_2d = x_seq.reshape(L * B, H)

        dx = (dxg_2d @ w_ih).view(L, B, H)
        dw_ih = dxg_2d.t() @ x_2d
        db_ih = dxg_2d.sum(dim=0)

        if L > 1:
            keep = (done_u8[:-1] == 0).to(y_out.dtype).unsqueeze(-1)
            h_prev = torch.cat([h0_c.unsqueeze(0), y_out[:-1] * keep], dim=0).reshape(L * B, H)
        else:
            h_prev = h0_c
        dw_hh = dhh_2d.t() @ h_prev
        db_hh = dhh_2d.sum(dim=0)

        return dx, dh0.unsqueeze(0), None, dw_ih, db_ih, dw_hh, db_hh


def gru_reset_mps(x_seq: torch.Tensor, h0: torch.Tensor, done_seq: torch.Tensor, gru_mod) -> torch.Tensor:
    return _GRUResetMPSFn.apply(
        x_seq, h0, done_seq, gru_mod.weight_ih_l0, gru_mod.bias_ih_l0, gru_mod.weight_hh_l0, gru_mod.bias_hh_l0
    )


class _LogpEntMPSFn(torch.autograd.Function):
    @staticmethod
    def forward(
        ctx,
        lt_raw: torch.Tensor,
        ld: torch.Tensor,
        lr: torch.Tensor,
        lg_sub: torch.Tensor,
        mask_all: torch.Tensor,
        act: torch.Tensor,
        hero_id: torch.Tensor,
    ):
        N, G = lg_sub.shape
        mask_n = mask_all.shape[1]
        dev = lt_raw.device
        lt_c = lt_raw.contiguous()
        ld_c = ld.contiguous()
        lr_c = lr.contiguous()
        lg_c = lg_sub.contiguous()
        m_c = mask_all.to(torch.uint8).contiguous()
        a_c = act.to(torch.int64).contiguous()
        hid_c = hero_id.to(torch.int32).contiguous()

        out_lp = torch.empty(N, dtype=torch.float32, device=dev)
        out_ent = torch.empty(N, dtype=torch.float32, device=dev)
        out_tent = torch.empty(N, dtype=torch.float32, device=dev)
        params = torch.tensor([N, G, mask_n], dtype=torch.int32, device=dev)

        lib = _get_msl()
        tg = 128
        grid = ((N + tg - 1) // tg) * tg
        lib.logp_ent_fwd(
            lt_c, ld_c, lr_c, lg_c, m_c, a_c, hid_c,
            out_lp, out_ent, out_tent, params,
            threads=(grid, 1, 1),
            group_size=(tg, 1, 1),
        )
        ctx.save_for_backward(lt_c, ld_c, lr_c, lg_c, m_c, a_c, hid_c, params)
        return out_lp, out_ent, out_tent

    @staticmethod
    def backward(ctx, d_lp: torch.Tensor, d_ent: torch.Tensor, d_tent: torch.Tensor):
        lt_c, ld_c, lr_c, lg_c, m_c, a_c, hid_c, params = ctx.saved_tensors
        N = lt_c.shape[0]
        G = lg_c.shape[1]
        dev = lt_c.device
        d_lp_c = torch.zeros(N, dtype=torch.float32, device=dev) if d_lp is None else d_lp.contiguous()
        d_ent_c = torch.zeros(N, dtype=torch.float32, device=dev) if d_ent is None else d_ent.contiguous()
        d_tent_c = torch.zeros(N, dtype=torch.float32, device=dev) if d_tent is None else d_tent.contiguous()

        d_lt = torch.empty((N, 12), dtype=torch.float32, device=dev)
        d_ld = torch.empty((N, 16), dtype=torch.float32, device=dev)
        d_lr = torch.empty((N, 3), dtype=torch.float32, device=dev)
        d_lg = torch.empty((N, G), dtype=torch.float32, device=dev)

        lib = _get_msl()
        tg = 128
        grid = ((N + tg - 1) // tg) * tg
        lib.logp_ent_bwd(
            d_lp_c, d_ent_c, d_tent_c,
            lt_c, ld_c, lr_c, lg_c, m_c, a_c, hid_c,
            d_lt, d_ld, d_lr, d_lg, params,
            threads=(grid, 1, 1),
            group_size=(tg, 1, 1),
        )
        return d_lt, d_ld, d_lr, d_lg, None, None, None


def fused_logp_ent_mps(
    lt_raw: torch.Tensor,
    ld: torch.Tensor,
    lr: torch.Tensor,
    lg_sub: torch.Tensor,
    mask_all: torch.Tensor,
    act: torch.Tensor,
    hero_id: torch.Tensor,
) -> tuple[torch.Tensor, torch.Tensor, torch.Tensor]:
    return _LogpEntMPSFn.apply(lt_raw, ld, lr, lg_sub, mask_all, act, hero_id)


def fused_gae_mps(
    b_rew: torch.Tensor,
    b_val: torch.Tensor,
    b_done: torch.Tensor,
    nxt_v: torch.Tensor,
    gamma: float,
    lam: float,
) -> tuple[torch.Tensor, torch.Tensor]:
    T, N = b_rew.shape
    dev = b_rew.device
    adv = torch.empty((T, N), dtype=torch.float32, device=dev)
    ret = torch.empty((T, N), dtype=torch.float32, device=dev)
    fpar = torch.tensor([float(gamma), float(lam)], dtype=torch.float32, device=dev)
    ipar = torch.tensor([T, N], dtype=torch.int32, device=dev)
    lib = _get_msl()
    tg = 128
    grid = ((N + tg - 1) // tg) * tg
    lib.gae_fwd(
        b_rew.contiguous(), b_val.contiguous(), b_done.to(torch.uint8).contiguous(), nxt_v.contiguous(),
        adv, ret, fpar, ipar,
        threads=(grid, 1, 1),
        group_size=(tg, 1, 1),
    )
    return adv, ret


def compact_mask_idx_mps(ev: torch.Tensor) -> tuple[Optional[torch.Tensor], int]:
    """Compact boolean entity mask on MPS into bucket-padded indices (`tail == N_ent`)."""
    N_ent = int(ev.numel())
    m_valid = int(ev.sum().item())
    bkt = 4096 if N_ent >= 8192 else 256
    m_pad = ((m_valid + bkt - 1) // bkt) * bkt
    if m_valid <= 0 or m_pad >= int(0.75 * N_ent):
        return None, m_valid
    dev = ev.device
    ev_u8 = ev.reshape(-1).to(torch.uint8).contiguous()
    out_idx = torch.full((m_pad,), N_ent, dtype=torch.int64, device=dev)
    counter = torch.zeros(1, dtype=torch.int32, device=dev)
    params = torch.tensor([N_ent, m_pad], dtype=torch.int32, device=dev)
    lib = _get_msl()
    grid = ((N_ent + 255) // 256) * 256
    lib.compact_mask_idx(
        ev_u8,
        out_idx,
        counter,
        params,
        threads=(grid, 1, 1),
        group_size=(256, 1, 1),
    )
    return out_idx, m_valid


# ---------------------------------------------------------------------------
# Self-test: mathematical parity across C/AMX rollout + Metal autograd kernels
# ---------------------------------------------------------------------------
if __name__ == "__main__":
    import time
    from moonrl.policy_v2 import PolicyV2

    torch.manual_seed(7)
    assert torch.backends.mps.is_available()
    mps = torch.device("mps")

    # 1. C/AMX FastPolicyRunner vs PyTorch PolicyV2.act() parity (H=64, 128, 256, 512, 1024; k_ent=1, 4, 8)
    for H in (64, 128, 256, 512, 1024):
        pol = PolicyV2(1808, (12, 16, 3, 25), h_dim=H, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, frameskip=2, arch="v2").eval()
        runner = FastPolicyRunner(pol, max_B=64)
        for k_ent in (1, 4, 8):
            B = 27
            obs = torch.randn(B, 1808, dtype=torch.float32)
            # Populate hero one-hots across all 9 cross9 heroes (ids 2..10) & clear ent slots >= k_ent
            obs[:, 1672:1683] = 0.0
            for b_i in range(B):
                obs[b_i, 1672 + 2 + (b_i % 9)] = 1.0
            obs[:, 472:1624].view(B, 24, 48)[:, :, 0] = 0.0
            if k_ent > 1:
                obs[1:, 472:1624].view(B - 1, 24, 48)[:, : k_ent - 1, 0] = 1.0
            mask = torch.zeros(B, 37, dtype=torch.uint8)
            mask[:, :12] = 1
            mask[:, 12 : 13 + k_ent] = 1
            mask[2, 12] = 0
            h_in = torch.randn(1, B, H, dtype=torch.float32)

            a_pt, lp_pt, v_pt, h_pt = pol.act(obs, mask, h_in, greedy=True, k_ent=k_ent, hero_idx=(0, 5))

            obs_np = obs.numpy()
            mask_np = mask.numpy()
            h_in_np = h_in[0].numpy().copy()
            h_out_np = np.empty_like(h_in_np)
            act_out_np = np.empty((B, 4), dtype=np.int64)
            lp_out_np = np.empty(B, dtype=np.float32)
            v_out_np = np.empty(B, dtype=np.float32)
            self_np = np.empty((B, runner.self_in), dtype=np.float32)
            hero_np = np.empty((B, 2, 24), dtype=np.float32)
            ent_np = np.empty((B, 24, 48), dtype=np.float32)
            hid_np = np.empty(B, dtype=np.int32)
            m_out_np = np.empty((B, 37), dtype=np.uint8)

            runner.act(
                obs_np, mask_np, None, B, k_ent, h_in_np, h_out_np, greedy=True,
                out_act=act_out_np, out_logp=lp_out_np, out_val=v_out_np,
                out_self=self_np, out_hero=hero_np, out_ent=ent_np, out_hid=hid_np, out_mask=m_out_np,
            )
            assert np.array_equal(a_pt.numpy(), act_out_np), (H, k_ent, a_pt.numpy()[:4], act_out_np[:4])
            err_lp = float(np.max(np.abs(lp_pt.numpy() - lp_out_np)))
            err_v = float(np.max(np.abs(v_pt.numpy() - v_out_np)))
            err_h = float(np.max(np.abs(h_pt[0].numpy() - h_out_np)))
            assert err_lp < 1e-5 and err_v < 1e-5 and err_h < 1e-5, (H, k_ent, err_lp, err_v, err_h)

            # Check fast_policy_value
            v_only = np.empty(B, dtype=np.float32)
            runner.value(obs_np, None, B, k_ent, h_in_np, v_only)
            assert np.max(np.abs(v_pt.numpy() - v_only)) < 1e-5

            # Check stochastic action forced_act logp match across all 9 heroes
            a_st, lp_st, _, _ = pol.act(obs, mask, h_in, greedy=False, k_ent=k_ent, hero_idx=(0, 5))
            forced_i32 = a_st.to(torch.int32).numpy().copy()
            runner.act(
                obs_np, mask_np, None, B, k_ent, h_in_np, h_out_np, greedy=False, forced_act=forced_i32,
                out_act=act_out_np, out_logp=lp_out_np,
            )
            assert float(np.max(np.abs(lp_st.numpy() - lp_out_np))) < 1e-5
        runner.close()
        print(f"[PASS] FastPolicyRunner C/AMX parity H={H} (k=1,4,8, 9 heroes): greedy exact, max_err < 1e-5")

    # 2. gru_reset_mps fwd + all 6 backward grads vs PyTorch _run_gru (H=64, 128, 256, 512, 1024, B=504 non-multiple-of-16!)
    for H in (64, 128, 256, 512, 1024):
        L, B = 32, 504
        pol_ref = PolicyV2(1808, (12, 16, 3, 25), h_dim=H, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, arch="v2").to(mps)
        pol_tst = PolicyV2(1808, (12, 16, 3, 25), h_dim=H, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, arch="v2").to(mps)
        pol_tst.load_state_dict(pol_ref.state_dict())

        x = torch.randn(L, B, H, device=mps)
        x_ref = x.clone().requires_grad_(True)
        x_tst = x.clone().requires_grad_(True)
        h0 = torch.randn(1, B, H, device=mps)
        h0_ref = h0.clone().requires_grad_(True)
        h0_tst = h0.clone().requires_grad_(True)
        done = (torch.rand(L, B, device=mps) < 0.02)
        dy = torch.randn(L, B, H, device=mps) / math.sqrt(L * B)

        y_ref = pol_ref._run_gru(x_ref, h0_ref, done)
        y_ref.backward(dy)
        y_tst = gru_reset_mps(x_tst, h0_tst, done, pol_tst.gru)
        y_tst.backward(dy)

        errs = {
            "y": (y_ref - y_tst).abs().max().item(),
            "dx": (x_ref.grad - x_tst.grad).abs().max().item(),
            "dh0": (h0_ref.grad - h0_tst.grad).abs().max().item(),
            "dw_ih": ((pol_ref.gru.weight_ih_l0.grad - pol_tst.gru.weight_ih_l0.grad).abs().max() / pol_ref.gru.weight_ih_l0.grad.abs().max().clamp_min(1.0)).item(),
            "db_ih": ((pol_ref.gru.bias_ih_l0.grad - pol_tst.gru.bias_ih_l0.grad).abs().max() / pol_ref.gru.bias_ih_l0.grad.abs().max().clamp_min(1.0)).item(),
            "dw_hh": ((pol_ref.gru.weight_hh_l0.grad - pol_tst.gru.weight_hh_l0.grad).abs().max() / pol_ref.gru.weight_hh_l0.grad.abs().max().clamp_min(1.0)).item(),
            "db_hh": ((pol_ref.gru.bias_hh_l0.grad - pol_tst.gru.bias_hh_l0.grad).abs().max() / pol_ref.gru.bias_hh_l0.grad.abs().max().clamp_min(1.0)).item(),
        }
        assert max(errs.values()) < 2e-5, (H, errs)
        print(f"[PASS] gru_reset_mps H={H} B={B} fwd+bwd max_err=" + ", ".join(f"{k}:{v:.2e}" for k, v in errs.items()))

    # 3. fused_logp_ent_mps + fused_gae_mps parity across all 9 heroes
    N, k_ent = 16384, 6
    pol_le = PolicyV2(1808, (12, 16, 3, 25), h_dim=256, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, arch="v2").to(mps)
    obs_le = torch.randn(N, 1808, device=mps)
    obs_le[:, 1672:1683] = 0.0
    hero_id_le = (torch.arange(N, device=mps) % 9) + 2
    obs_le[torch.arange(N, device=mps), 1672 + hero_id_le] = 1.0
    mask_le = torch.ones(N, 37, dtype=torch.uint8, device=mps)
    mask_le[:, 12 + 1 + k_ent :] = 0
    mask_le[5, 11] = 0
    act_le = torch.stack([
        torch.randint(0, 11, (N,), device=mps),
        torch.randint(0, 16, (N,), device=mps),
        torch.randint(0, 3, (N,), device=mps),
        torch.randint(0, 1 + k_ent, (N,), device=mps),
    ], dim=1)
    act_le[torch.arange(N, device=mps) % 5 == 0, 0] = 3
    act_le[act_le[:, 0] == 3, 3] = 1

    lt0 = torch.randn(N, 12, device=mps)
    ld0 = torch.randn(N, 16, device=mps)
    lr0 = torch.randn(N, 3, device=mps)
    lg0 = torch.randn(N, 1 + k_ent, device=mps)

    lt_r = lt0.clone().requires_grad_(True)
    ld_r = ld0.clone().requires_grad_(True)
    lr_r = lr0.clone().requires_grad_(True)
    lg_r = lg0.clone().requires_grad_(True)
    neg = torch.finfo(torch.float32).min
    lt_m = lt_r.masked_fill(mask_le[:, :12] == 0, neg)
    tm = (mask_le[:, 12:] != 0).clone()
    tm[:, 0] &= (act_le[:, 0] != 3)
    lg_pad = torch.full((N, 25), neg, device=mps)
    lg_pad[:, : 1 + k_ent] = lg_r
    lg_m = lg_pad.masked_fill(~tm, neg)
    lp_r, ent_r = pol_le._logp_ent(obs_le, (lt_m, ld_r, lr_r, lg_m), act_le)
    ls_tr = torch.log_softmax(lt_m, dim=-1)
    tent_r = -(ls_tr.exp() * ls_tr.clamp_min(-1e4)).sum(dim=-1)
    (lp_r.mean() + 0.01 * ent_r.mean() + 0.005 * tent_r.mean()).backward()

    lt_t = lt0.clone().requires_grad_(True)
    ld_t = ld0.clone().requires_grad_(True)
    lr_t = lr0.clone().requires_grad_(True)
    lg_t = lg0.clone().requires_grad_(True)
    lp_t, ent_t, tent_t = fused_logp_ent_mps(lt_t, ld_t, lr_t, lg_t, mask_le, act_le, hero_id_le)
    (lp_t.mean() + 0.01 * ent_t.mean() + 0.005 * tent_t.mean()).backward()

    assert (lp_r - lp_t).abs().max().item() < 1e-5
    assert (ent_r - ent_t).abs().max().item() < 1e-5
    assert (tent_r - tent_t).abs().max().item() < 1e-5
    assert (lt_r.grad - lt_t.grad).abs().max().item() < 1e-6
    assert (ld_r.grad - ld_t.grad).abs().max().item() < 1e-6
    assert (lr_r.grad - lr_t.grad).abs().max().item() < 1e-6
    assert (lg_r.grad - lg_t.grad).abs().max().item() < 1e-6
    print("[PASS] fused_logp_ent_mps fwd+bwd max_err < 1e-5")

    # GAE parity
    b_rew = torch.randn(256, 378, device=mps)
    b_val = torch.randn(256, 378, device=mps)
    b_done = (torch.rand(256, 378, device=mps) < 0.02)
    nxt_v = torch.randn(378, device=mps)
    adv_ref = torch.zeros_like(b_rew)
    last = torch.zeros(378, device=mps)
    for t in reversed(range(256)):
        nv = nxt_v if t == 255 else b_val[t + 1]
        nt = (~b_done[t]).float()
        last = b_rew[t] + 0.995 * nv * nt - b_val[t] + 0.995 * 0.95 * nt * last
        adv_ref[t] = last
    ret_ref = adv_ref + b_val
    adv_t, ret_t = fused_gae_mps(b_rew, b_val, b_done, nxt_v, 0.995, 0.95)
    assert (adv_ref - adv_t).abs().max().item() < 1e-5 and (ret_ref - ret_t).abs().max().item() < 1e-5
    print("[PASS] fused_gae_mps max_err < 1e-5")

    # 3b. compact_mask_idx_mps bucketed sentinel compaction parity
    for n_test, m_test, exp_pad in (
        (131072, 33123, 36864),
        (4608, 960, 1024),
        (1001, 137, 256),
        (4608, 0, None),
        (4608, 4000, None),
    ):
        ev_t = torch.zeros(n_test, dtype=torch.bool, device=mps)
        if m_test > 0:
            perm_t = torch.randperm(n_test, device=mps)[:m_test]
            ev_t[perm_t] = True
        idx_p, mv = compact_mask_idx_mps(ev_t)
        assert mv == m_test, (n_test, m_test, mv)
        if exp_pad is None:
            assert idx_p is None, (n_test, m_test, idx_p)
        else:
            assert idx_p is not None and idx_p.shape == (exp_pad,), (n_test, m_test, None if idx_p is None else idx_p.shape, exp_pad)
            ref_idx = ev_t.nonzero(as_tuple=False).squeeze(-1)
            assert torch.equal(torch.sort(idx_p[:mv]).values, ref_idx)
            assert bool((idx_p[mv:] == n_test).all().item())
    print("[PASS] compact_mask_idx_mps bucketed sentinel parity")

    # 4. Benchmark GRU_Reset + logp_ent speed vs PyTorch
    pol_256 = PolicyV2(1672, (12, 16, 3, 25), h_dim=256, d_ent=64, n_heads=4, terrain_ch=(1, 0), combat_vis=True, arch="v2").to(mps)
    x_b = torch.randn(32, 512, 256, device=mps, requires_grad=True)
    h0_b = torch.randn(1, 512, 256, device=mps)
    done_b = (torch.rand(32, 512, device=mps) < 0.01)
    for _ in range(3):
        gru_reset_mps(x_b, h0_b, done_b, pol_256.gru).mean().backward()
        pol_256.zero_grad(); x_b.grad = None
    torch.mps.synchronize()
    t0 = time.perf_counter()
    for _ in range(12):
        gru_reset_mps(x_b, h0_b, done_b, pol_256.gru).mean().backward()
        pol_256.zero_grad(); x_b.grad = None
    torch.mps.synchronize()
    t1 = time.perf_counter()
    print(f"[BENCH] 12x gru_reset_mps(H=256, B=512, dirty!) fwd+bwd: {(t1-t0)*1000:.2f} ms (was 276.8 ms in PyTorch!)")

    pol_1024 = PolicyV2(1672, (12, 16, 3, 25), h_dim=1024, d_ent=64, n_heads=4, terrain_ch=(1, 0), combat_vis=True, arch="v2").to(mps)
    x_w = torch.randn(32, 512, 1024, device=mps, requires_grad=True)
    h0_w = torch.randn(1, 512, 1024, device=mps)
    for _ in range(2):
        gru_reset_mps(x_w, h0_w, done_b, pol_1024.gru).mean().backward()
        pol_1024.zero_grad(); x_w.grad = None
    torch.mps.synchronize()
    tw0 = time.perf_counter()
    for _ in range(12):
        gru_reset_mps(x_w, h0_w, done_b, pol_1024.gru).mean().backward()
        pol_1024.zero_grad(); x_w.grad = None
    torch.mps.synchronize()
    tw1 = time.perf_counter()
    print(f"[BENCH] 12x gru_reset_mps(H=1024, B=512, dirty!) fwd+bwd: {(tw1-tw0)*1000:.2f} ms")

    # 5. FastPolicyRunner 4-way GCD pair parity + fast_slice_ent_np + rollout speed
    pol_cpu = PolicyV2(1808, (12, 16, 3, 25), h_dim=256, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, arch="v2").eval()
    pol_hst = PolicyV2(1808, (12, 16, 3, 25), h_dim=256, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, arch="v2").eval()
    B_l, B_h, k_m = 378, 126, 9
    N_all = B_l + B_h
    obs_m = torch.randn(N_all, 1808, dtype=torch.float32)
    obs_m[:, 1672:1683] = 0.0
    obs_m[torch.arange(N_all), 1672 + 2 + (torch.arange(N_all) % 9)] = 1.0
    obs_m[:, 472:1624].view(N_all, 24, 48)[:, :, 0] = 0.0
    obs_m[1:, 472:1624].view(N_all - 1, 24, 48)[:, :2, 0] = 1.0
    mask_m = torch.ones(N_all, 37, dtype=torch.uint8)
    mask_m[:, 12 + 1 + k_m :] = 0
    rows_l = np.arange(0, B_l, dtype=np.int64)
    rows_h = np.arange(B_l, N_all, dtype=np.int64)
    h_li = torch.randn(1, B_l, 256); h_hi = torch.randn(1, B_h, 256)
    al_pt, lpl_pt, vl_pt, hl_pt = pol_cpu.act(obs_m[rows_l], mask_m[rows_l], h_li, greedy=True, k_ent=k_m, hero_idx=(0, 5))
    ah_pt, _, _, hh_pt = pol_hst.act(obs_m[rows_h], mask_m[rows_h], h_hi, greedy=True, k_ent=k_m, hero_idx=(0, 5))

    rl = FastPolicyRunner(pol_cpu, max_B=B_l, n_slices=3)
    rh = FastPolicyRunner(pol_hst, max_B=B_h, n_slices=1)
    h_lin = h_li[0].numpy().copy(); h_lout = np.empty_like(h_lin)
    h_hin = h_hi[0].numpy().copy(); h_hout = np.empty_like(h_hin)
    act_all = np.zeros((N_all, 4), dtype=np.int32)
    out_act = np.empty((B_l, 4), dtype=np.int64); out_lp = np.empty(B_l, dtype=np.float32); out_v = np.empty(B_l, dtype=np.float32)
    out_s = np.empty((B_l, rl.self_in), dtype=np.float32); out_h = np.empty((B_l, 2, 24), dtype=np.float32)
    out_e = np.empty((B_l, 24, 48), dtype=np.float32); out_hid = np.empty(B_l, dtype=np.int32); out_mk = np.empty((B_l, 37), dtype=np.uint8)

    fast_act_pair(
        rl, rows_l, B_l, h_lin, h_lout, out_act, out_lp, out_v, out_s, out_h, out_e, out_hid, out_mk,
        rh, rows_h, B_h, h_hin, h_hout, obs_m.numpy(), mask_m.numpy(), k_m, True, 1, 2, act_all,
    )
    assert np.array_equal(al_pt.numpy(), out_act) and np.array_equal(ah_pt.numpy(), act_all[rows_h])
    assert np.max(np.abs(lpl_pt.numpy() - out_lp)) < 1e-5
    assert np.max(np.abs(vl_pt.numpy() - out_v)) < 1e-5
    assert np.max(np.abs(hl_pt[0].numpy() - h_lout)) < 1e-5
    assert np.max(np.abs(hh_pt[0].numpy() - h_hout)) < 1e-5
    dst_e = np.empty(B_l * 24 * 48, dtype=np.float32)
    sliced = fast_slice_ent_np(out_e[None, :, :, :], k_m, dst_e)
    assert np.array_equal(sliced[0], out_e[:, :k_m])
    print("[PASS] fast_act_pair (4-way GCD) & fast_slice_ent_np exact parity!")

    t0 = time.perf_counter()
    for t in range(256):
        fast_act_pair(
            rl, rows_l, B_l, h_lin, h_lout, out_act, out_lp, out_v, out_s, out_h, out_e, out_hid, out_mk,
            rh, rows_h, B_h, h_hin, h_hout, obs_m.numpy(), mask_m.numpy(), k_m, False, t + 1, t + 2, act_all,
        )
    print(f"[BENCH] 256x fast_act_pair GCD (B={B_l}+{B_h}, k={k_m}, ~2 valid): {(time.perf_counter()-t0)*1000:.1f} ms (was 1194.8 ms!)")
    rl.close(); rh.close()

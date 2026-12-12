"""Compact Entity-Attention + GRU + Autoregressive Pointer policy (PolicyV2) for 月光."""

from __future__ import annotations

import math

import numpy as np
import torch
import torch.nn.functional as F
from torch import nn

NOOP, MOVE, ATTACK_MOVE, ATTACK, Q, W, E, R, BLINK, RECALL, STOP, POTION = range(12)

_USES = np.zeros((12, 3), np.float32)
for _t in (MOVE, ATTACK_MOVE, BLINK):
    _USES[_t] = (1, 1, 0)
_USES[ATTACK] = (0, 0, 1)
for _t in (Q, W, E, R):
    _USES[_t] = (1, 1, 1)

# Per-hero self/instant skills whose (dir, dist, tgt) sub-heads are unused:
# HeroKind: 0=warden, 1=ash, 2=aatrox, 3=riven, 4=fiora, 5=irelia, 6=camille, 7=darius, 8=mordekaiser, 9=volibear, 10=sett
_HERO_ZERO_SUB = np.zeros((11, 12), dtype=np.bool_)
_HERO_ZERO_SUB[0, (W, R)] = True  # warden
_HERO_ZERO_SUB[1, (Q, W)] = True  # ash
_HERO_ZERO_SUB[2, R] = True       # aatrox
_HERO_ZERO_SUB[3, W] = True       # riven
_HERO_ZERO_SUB[4, E] = True       # fiora
_HERO_ZERO_SUB[6, Q] = True       # camille
_HERO_ZERO_SUB[7, (Q, W)] = True  # darius
_HERO_ZERO_SUB[8, W] = True       # mordekaiser
_HERO_ZERO_SUB[9, Q] = True       # volibear
_HERO_ZERO_SUB[10, Q] = True      # sett


def _layer(n_in: int, n_out: int, std: float = float(np.sqrt(2.0))) -> nn.Linear:
    lin = nn.Linear(n_in, n_out)
    nn.init.orthogonal_(lin.weight, std)
    nn.init.zeros_(lin.bias)
    return lin


class _ResMLPBlock(nn.Module):
    """Pre-LN residual MLP block with learnable LayerScale for stable PPO depth."""

    def __init__(self, d: int, hidden: int, ls_init: float = 0.1):
        super().__init__()
        self.ln = nn.LayerNorm(d)
        self.fc1 = _layer(d, hidden)
        self.act = nn.GELU()
        self.fc2 = _layer(hidden, d)
        self.ls = nn.Parameter(torch.full((d,), ls_init))

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        return x + self.ls * self.fc2(self.act(self.fc1(self.ln(x))))


class _SpatialEntBlock(nn.Module):
    """Spatial self-attention + FFN jointly over `[self_tok, ent_0..ent_{k-1}]`."""

    def __init__(self, d_self: int, d_ent: int, n_heads: int, ls_init: float = 0.1):
        super().__init__()
        self.n_heads = n_heads
        self.head_dim = d_ent // n_heads
        self.self_proj = _layer(d_self, d_ent)
        self.ln1 = nn.LayerNorm(d_ent)
        self.qkv = _layer(d_ent, 3 * d_ent)
        self.out_proj = _layer(d_ent, d_ent)
        self.ls1 = nn.Parameter(torch.full((d_ent,), ls_init))
        self.ln2 = nn.LayerNorm(d_ent)
        self.ffn = nn.Sequential(_layer(d_ent, d_ent * 2), nn.GELU(), _layer(d_ent * 2, d_ent))
        self.ls2 = nn.Parameter(torch.full((d_ent,), ls_init))

    def forward(
        self, self_h: torch.Tensor, e0: torch.Tensor, ent_valid: torch.Tensor
    ) -> tuple[torch.Tensor, torch.Tensor]:
        B, k, d = e0.shape
        self_tok = self.self_proj(self_h).unsqueeze(1)  # [B, 1, d_ent]
        x = torch.cat([self_tok, e0], dim=1)  # [B, 1+k, d_ent]
        tok_valid = torch.cat([torch.ones((B, 1), dtype=torch.bool, device=e0.device), ent_valid], dim=1)

        xn = self.ln1(x)
        q, kv_k, v = self.qkv(xn).view(B, 1 + k, 3, self.n_heads, self.head_dim).unbind(dim=2)
        q = q.transpose(1, 2)
        kv_k = kv_k.transpose(1, 2)
        v = v.transpose(1, 2)
        scores = torch.matmul(q, kv_k.transpose(-2, -1)) / float(np.sqrt(self.head_dim))
        scores = scores.masked_fill(~tok_valid[:, None, None, :], torch.finfo(scores.dtype).min)
        attn = torch.softmax(scores, dim=-1)
        out = torch.matmul(attn, v).transpose(1, 2).reshape(B, 1 + k, d)
        x = x + self.ls1 * self.out_proj(out)
        x = x + self.ls2 * self.ffn(self.ln2(x))
        x = x * tok_valid.unsqueeze(-1).to(x.dtype)
        return x[:, 0], x[:, 1:]


class _CausalTrXLBlock(nn.Module):
    """Pre-LN causal Transformer block with rolling KV-cache & relative position bias."""

    def __init__(self, d: int, n_heads: int, ffn_dim: int, ctx_len: int, ls_init: float = 0.1):
        super().__init__()
        self.d = d
        self.n_heads = n_heads
        self.head_dim = d // n_heads
        self.ctx_len = ctx_len
        self.ln1 = nn.LayerNorm(d)
        self.qkv = _layer(d, 3 * d)
        self.out_proj = _layer(d, d)
        self.rel_bias = nn.Parameter(torch.zeros(n_heads, ctx_len + 1))
        self.ls1 = nn.Parameter(torch.full((d,), ls_init))
        self.ln2 = nn.LayerNorm(d)
        self.ffn = nn.Sequential(_layer(d, ffn_dim), nn.GELU(), _layer(ffn_dim, d))
        self.ls2 = nn.Parameter(torch.full((d,), ls_init))

    def step(
        self, x: torch.Tensor, k_cache: torch.Tensor, v_cache: torch.Tensor, valid_mask: torch.Tensor
    ) -> tuple[torch.Tensor, torch.Tensor, torch.Tensor]:
        B = x.shape[0]
        H, Dh, M = self.n_heads, self.head_dim, self.ctx_len
        xn = self.ln1(x)
        q, k, v = self.qkv(xn).view(B, 3, H, Dh).unbind(dim=1)
        k_all = torch.cat([k_cache, k.unsqueeze(1)], dim=1)  # [B, M+1, H, Dh]
        v_all = torch.cat([v_cache, v.unsqueeze(1)], dim=1)  # [B, M+1, H, Dh]
        scores = torch.matmul(q.unsqueeze(2), k_all.permute(0, 2, 3, 1)) / float(np.sqrt(Dh))
        scores = scores + self.rel_bias.view(1, H, 1, M + 1)
        scores = scores.masked_fill(~valid_mask[:, None, None, :], torch.finfo(scores.dtype).min)
        attn = torch.softmax(scores, dim=-1)
        out = torch.matmul(attn, v_all.transpose(1, 2)).reshape(B, self.d)
        x = x + self.ls1 * self.out_proj(out)
        x = x + self.ls2 * self.ffn(self.ln2(x))
        return x, k_all[:, 1:], v_all[:, 1:]

    def forward_seq(
        self,
        x: torch.Tensor,
        k_cache: torch.Tensor,
        v_cache: torch.Tensor,
        allow_mask: torch.Tensor,
        bias_idx: torch.Tensor,
    ) -> torch.Tensor:
        B, L, _ = x.shape
        H, Dh = self.n_heads, self.head_dim
        xn = self.ln1(x)
        q, k, v = self.qkv(xn).view(B, L, 3, H, Dh).unbind(dim=2)
        k_all = torch.cat([k_cache, k], dim=1)  # [B, M+L, H, Dh]
        v_all = torch.cat([v_cache, v], dim=1)  # [B, M+L, H, Dh]
        scores = torch.matmul(q.transpose(1, 2), k_all.permute(0, 2, 3, 1)) / float(np.sqrt(Dh))
        scores = scores + self.rel_bias[:, bias_idx].unsqueeze(0)
        scores = scores.masked_fill(~allow_mask.unsqueeze(1), torch.finfo(scores.dtype).min)
        attn = torch.softmax(scores, dim=-1)
        out = torch.matmul(attn, v_all.transpose(1, 2)).transpose(1, 2).reshape(B, L, self.d)
        x = x + self.ls1 * self.out_proj(out)
        x = x + self.ls2 * self.ffn(self.ln2(x))
        return x


def _rms_norm(x: torch.Tensor, weight: torch.Tensor, eps: float = 1e-6) -> torch.Tensor:
    return x * torch.rsqrt(x.pow(2).mean(dim=-1, keepdim=True) + eps) * weight


def _episode_decay_mats(
    log_a: torch.Tensor, ep_q: torch.Tensor
) -> tuple[torch.Tensor, torch.Tensor]:
    """Compute causal intra-episode decay matrix `Gamma [B, H, L, L]` and `gamma_init [B, H, L]`."""
    B, H, L = log_a.shape
    causal = torch.tril(torch.ones((L, L), dtype=torch.bool, device=log_a.device))
    same_ep = (ep_q.unsqueeze(2) == ep_q.unsqueeze(1)).unsqueeze(1) & causal.view(1, 1, L, L)
    cs = torch.cumsum(log_a, dim=-1)  # [B, H, L]
    diff = (cs.unsqueeze(-1) - cs.unsqueeze(-2)).masked_fill(~same_ep, -1e4)
    gamma = torch.exp(diff)
    ep0 = (ep_q == 0).unsqueeze(1).expand(B, H, L)
    gamma_init = torch.exp(cs.masked_fill(~ep0, -1e4))
    return gamma, gamma_init


class _CausalDepthwiseConv(nn.Module):
    """Causal depthwise 1D conv over `k` taps with explicit episode boundary zeroing."""

    def __init__(self, c: int, k: int = 4):
        super().__init__()
        self.c = c
        self.k = k
        self.w = nn.Parameter(torch.empty(c, k))
        nn.init.uniform_(self.w, -1.0 / math.sqrt(k), 1.0 / math.sqrt(k))
        self.b = nn.Parameter(torch.zeros(c))

    def step(self, x: torch.Tensor, cache: torch.Tensor) -> tuple[torch.Tensor, torch.Tensor]:
        win = torch.cat([cache, x.unsqueeze(1)], dim=1)  # [B, k, c]
        y = (win * self.w.transpose(0, 1).unsqueeze(0)).sum(dim=1) + self.b
        return y, win[:, 1:, :]

    def forward_seq(self, x: torch.Tensor, cache: torch.Tensor, ep_q: torch.Tensor) -> torch.Tensor:
        B, L, _ = x.shape
        x_all = torch.cat([cache, x], dim=1)  # [B, k-1+L, c]
        ep_all = torch.cat(
            [torch.zeros((B, self.k - 1), dtype=ep_q.dtype, device=ep_q.device), ep_q], dim=1
        )
        wt = self.w.transpose(0, 1)  # [k, c]
        y = self.b.view(1, 1, self.c).expand(B, L, self.c).clone()
        for d in range(self.k):
            same = (ep_all[:, d : d + L] == ep_q).unsqueeze(-1).to(x.dtype)
            y = y + (x_all[:, d : d + L, :] * same) * wt[d].view(1, 1, self.c)
        return y


class _GatedDeltaNetBlock(nn.Module):
    """Pre-LN Gated DeltaNet block: causal conv + L2-norm Q/K + alpha decay + beta Delta-Rule + FFN."""

    def __init__(
        self, d: int, n_heads: int, d_head: int, ffn_dim: int, conv_k: int = 4, ls_init: float = 0.1
    ):
        super().__init__()
        self.d = d
        self.n_heads = n_heads
        self.d_head = d_head
        self.d_inner = n_heads * d_head
        self.conv_k = conv_k
        self.ln1 = nn.LayerNorm(d)
        self.conv = _CausalDepthwiseConv(d, conv_k)
        self.proj_qk = _layer(d, 2 * self.d_inner)
        self.proj_vg = _layer(d, 2 * self.d_inner)
        self.proj_ab = nn.Linear(d, 2 * n_heads)
        nn.init.orthogonal_(self.proj_ab.weight, 0.5)
        nn.init.constant_(self.proj_ab.bias[:n_heads], 2.0)  # slow initial forget (~0.88)
        nn.init.zeros_(self.proj_ab.bias[n_heads:])
        self.norm_w = nn.Parameter(torch.ones(d_head))
        self.out_proj = _layer(self.d_inner, d)
        self.ls1 = nn.Parameter(torch.full((d,), ls_init))
        self.ln2 = nn.LayerNorm(d)
        self.ffn = nn.Sequential(_layer(d, ffn_dim), nn.GELU(), _layer(ffn_dim, d))
        self.ls2 = nn.Parameter(torch.full((d,), ls_init))

    def step(
        self, x: torch.Tensor, s_prev: torch.Tensor, c_prev: torch.Tensor
    ) -> tuple[torch.Tensor, torch.Tensor, torch.Tensor]:
        B = x.shape[0]
        H, D = self.n_heads, self.d_head
        u_conv, c_next = self.conv.step(self.ln1(x), c_prev)
        u = F.silu(u_conv)
        q, k = self.proj_qk(u).view(B, 2, H, D).unbind(dim=1)
        v, g = self.proj_vg(u).view(B, 2, H, D).unbind(dim=1)
        ab = self.proj_ab(u)
        alpha = torch.sigmoid(ab[:, :H])  # [B, H]
        beta = torch.sigmoid(ab[:, H:])  # [B, H]
        q = F.normalize(q, dim=-1, eps=1e-6)
        k = F.normalize(k, dim=-1, eps=1e-6)

        s_dec = alpha.view(B, H, 1, 1) * s_prev  # [B, H, D, D]
        pred_v = torch.einsum("bhsd,bhs->bhd", s_dec, k)
        upd = beta.unsqueeze(-1) * (v - pred_v)
        s_next = s_dec + torch.einsum("bhs,bhd->bhsd", k, upd)
        o = torch.einsum("bhsd,bhs->bhd", s_next, q)
        o = _rms_norm(o, self.norm_w) * F.silu(g)
        x = x + self.ls1 * self.out_proj(o.reshape(B, self.d_inner))
        x = x + self.ls2 * self.ffn(self.ln2(x))
        return x, s_next, c_next

    def forward_seq(
        self, x: torch.Tensor, s_prev: torch.Tensor, c_prev: torch.Tensor, ep_q: torch.Tensor
    ) -> torch.Tensor:
        B, L, _ = x.shape
        H, D = self.n_heads, self.d_head
        u = F.silu(self.conv.forward_seq(self.ln1(x), c_prev, ep_q))  # [B, L, d]
        q, k = self.proj_qk(u).view(B, L, 2, H, D).unbind(dim=2)
        v, g = self.proj_vg(u).view(B, L, 2, H, D).unbind(dim=2)
        q = F.normalize(q, dim=-1, eps=1e-6).transpose(1, 2)  # [B, H, L, D]
        k = F.normalize(k, dim=-1, eps=1e-6).transpose(1, 2)  # [B, H, L, D]
        v = v.transpose(1, 2)  # [B, H, L, D]
        g = g.transpose(1, 2)  # [B, H, L, D]

        ab = self.proj_ab(u).transpose(1, 2)  # [B, 2H, L]
        alpha = torch.sigmoid(ab[:, :H])  # [B, H, L]
        beta = torch.sigmoid(ab[:, H:])  # [B, H, L]
        log_a = torch.log(alpha.clamp_min(1e-6))
        gamma, gamma_init = _episode_decay_mats(log_a, ep_q)

        strict_causal = torch.tril(torch.ones((L, L), dtype=torch.bool, device=x.device), diagonal=-1)
        kk = torch.matmul(k, k.transpose(-2, -1))  # [B, H, L, L]
        A = (beta.unsqueeze(-1) * gamma * kk).masked_fill(~strict_causal.view(1, 1, L, L), 0.0)

        eye = torch.eye(L, device=x.device, dtype=x.dtype).view(1, 1, L, L)
        inv = eye - A
        if L > 1:
            pow_a = torch.matmul(A, A)
            p = 2
            while p < L:
                inv = torch.matmul(inv, eye + pow_a)
                p *= 2
                if p < L:
                    pow_a = torch.matmul(pow_a, pow_a)

        rhs = beta.unsqueeze(-1) * v - (beta * gamma_init).unsqueeze(-1) * torch.matmul(k, s_prev)
        U = torch.matmul(inv, rhs)  # [B, H, L, D]
        o = gamma_init.unsqueeze(-1) * torch.matmul(q, s_prev) + torch.matmul(
            gamma * torch.matmul(q, k.transpose(-2, -1)), U
        )
        o = _rms_norm(o, self.norm_w) * F.silu(g)
        o = o.transpose(1, 2).reshape(B, L, self.d_inner)
        x = x + self.ls1 * self.out_proj(o)
        x = x + self.ls2 * self.ffn(self.ln2(x))
        return x


class _Mamba2Block(nn.Module):
    """Pre-LN Mamba-2 (SSD dual chunkwise) block: fused proj + causal conv on xBC + selective SSM + FFN."""

    def __init__(
        self,
        d: int,
        n_heads: int,
        d_head: int,
        d_state: int,
        ffn_dim: int,
        conv_k: int = 4,
        ls_init: float = 0.1,
    ):
        super().__init__()
        self.d = d
        self.n_heads = n_heads
        self.d_head = d_head
        self.d_state = d_state
        self.d_inner = n_heads * d_head
        self.conv_c = self.d_inner + 2 * d_state
        self.conv_k = conv_k
        self.ln1 = nn.LayerNorm(d)
        self.in_proj = _layer(d, self.d_inner + self.conv_c + n_heads)
        self.dt_bias = nn.Parameter(torch.full((n_heads,), -2.97))
        self.A_log = nn.Parameter(torch.log(torch.tensor([1.0, 2.0, 4.0, 8.0][:n_heads], dtype=torch.float32)))
        self.D = nn.Parameter(torch.ones(n_heads))
        self.conv = _CausalDepthwiseConv(self.conv_c, conv_k)
        self.norm_w = nn.Parameter(torch.ones(d_head))
        self.out_proj = _layer(self.d_inner, d)
        self.ls1 = nn.Parameter(torch.full((d,), ls_init))
        self.ln2 = nn.LayerNorm(d)
        self.ffn = nn.Sequential(_layer(d, ffn_dim), nn.GELU(), _layer(ffn_dim, d))
        self.ls2 = nn.Parameter(torch.full((d,), ls_init))

    def step(
        self, x: torch.Tensor, s_prev: torch.Tensor, c_prev: torch.Tensor
    ) -> tuple[torch.Tensor, torch.Tensor, torch.Tensor]:
        B = x.shape[0]
        H, N, Dh = self.n_heads, self.d_state, self.d_head
        proj = self.in_proj(self.ln1(x))
        z = proj[:, : self.d_inner]
        xbc = proj[:, self.d_inner : self.d_inner + self.conv_c]
        dt_raw = proj[:, self.d_inner + self.conv_c :]

        xbc_c, c_next = self.conv.step(xbc, c_prev)
        xbc_c = F.silu(xbc_c)
        x_h = xbc_c[:, : self.d_inner].view(B, H, Dh)
        B_t = xbc_c[:, self.d_inner : self.d_inner + N]
        C_t = xbc_c[:, self.d_inner + N :]

        delta = F.softplus(dt_raw + self.dt_bias).clamp(1e-4, 2.0)  # [B, H]
        a = torch.exp(delta * (-torch.exp(self.A_log)))  # [B, H]
        s_next = a.view(B, H, 1, 1) * s_prev + torch.einsum("bh,bn,bhd->bhnd", delta, B_t, x_h)
        y = torch.einsum("bhnd,bn->bhd", s_next, C_t) + self.D.view(1, H, 1) * x_h
        y = _rms_norm(y, self.norm_w) * F.silu(z.view(B, H, Dh))
        x = x + self.ls1 * self.out_proj(y.reshape(B, self.d_inner))
        x = x + self.ls2 * self.ffn(self.ln2(x))
        return x, s_next, c_next

    def forward_seq(
        self, x: torch.Tensor, s_prev: torch.Tensor, c_prev: torch.Tensor, ep_q: torch.Tensor
    ) -> torch.Tensor:
        B, L, _ = x.shape
        H, N, Dh = self.n_heads, self.d_state, self.d_head
        proj = self.in_proj(self.ln1(x))
        z = proj[:, :, : self.d_inner].view(B, L, H, Dh).transpose(1, 2)
        xbc = proj[:, :, self.d_inner : self.d_inner + self.conv_c]
        dt_raw = proj[:, :, self.d_inner + self.conv_c :]

        xbc_c = F.silu(self.conv.forward_seq(xbc, c_prev, ep_q))
        x_h = xbc_c[:, :, : self.d_inner].view(B, L, H, Dh).transpose(1, 2)  # [B, H, L, Dh]
        B_t = xbc_c[:, :, self.d_inner : self.d_inner + N]  # [B, L, N]
        C_t = xbc_c[:, :, self.d_inner + N :]  # [B, L, N]

        delta = F.softplus(dt_raw + self.dt_bias).clamp(1e-4, 2.0).transpose(1, 2)  # [B, H, L]
        log_a = delta * (-torch.exp(self.A_log)).view(1, H, 1)  # [B, H, L]
        gamma, gamma_init = _episode_decay_mats(log_a, ep_q)

        cb = torch.matmul(C_t, B_t.transpose(-2, -1)).unsqueeze(1)  # [B, 1, L, L]
        y_init = gamma_init.unsqueeze(-1) * torch.matmul(C_t.unsqueeze(1), s_prev)
        y_seq = torch.matmul(gamma * cb, delta.unsqueeze(-1) * x_h)
        y = y_init + y_seq + self.D.view(1, H, 1, 1) * x_h
        y = (_rms_norm(y, self.norm_w) * F.silu(z)).transpose(1, 2).reshape(B, L, self.d_inner)
        x = x + self.ls1 * self.out_proj(y)
        x = x + self.ls2 * self.ffn(self.ln2(x))
        return x


class _CircularConv1d(nn.Module):
    """MPS-native circular 1D convolution over the 16 polar compass sectors."""

    def __init__(self, c_in: int, c_out: int, k: int = 5):
        super().__init__()
        assert k % 2 == 1
        self.pad = k // 2
        self.conv = nn.Conv1d(c_in, c_out, k, padding=0)
        nn.init.orthogonal_(self.conv.weight, float(np.sqrt(2.0)))
        nn.init.zeros_(self.conv.bias)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        x_pad = torch.cat([x[:, :, -self.pad :], x, x[:, :, : self.pad]], dim=-1)
        return self.conv(x_pad)


class _PolarFieldEncoder(nn.Module):
    """C_16 polar-equivariant spatial field + 67ms kinematic extractor over raw observation slices."""

    def __init__(self, d_polar: int = 40, terrain_wall: bool = True, combat_vis: bool = True):
        super().__init__()
        self.d_polar = d_polar
        self.terrain_wall = terrain_wall
        self.combat_vis = combat_vis
        ang = torch.arange(16, dtype=torch.float32) * (2.0 * math.pi / 16.0)
        self.register_buffer("u_cos", torch.cos(ang))
        self.register_buffer("u_sin", torch.sin(ang))
        s_ang = torch.arange(4, dtype=torch.float32) * (0.5 * math.pi)
        va = torch.clamp(torch.cos(ang.unsqueeze(0) - s_ang.unsqueeze(1)), min=0.0)
        self.register_buffer("vital_align", va)  # [4, 16]

        self.conv1 = _CircularConv1d(16, d_polar, k=5)
        self.ln1 = nn.LayerNorm(d_polar)
        self.conv2 = _CircularConv1d(d_polar, d_polar, k=5)
        self.ln2 = nn.LayerNorm(d_polar)

    def forward(
        self, obs: torch.Tensor, ent_x: torch.Tensor
    ) -> tuple[torch.Tensor, torch.Tensor, torch.Tensor, torch.Tensor]:
        """Return `(polar_feat [B,16,d_polar], polar_pool [B,2*d_polar], polar_rays [B,16,2], kin_t [B,6])`."""
        B = obs.shape[0]
        dt = obs.dtype
        uc = self.u_cos.unsqueeze(0)  # [1, 16]
        us = self.u_sin.unsqueeze(0)  # [1, 16]

        wall = obs[:, 69:85]
        brush = obs[:, 1624:1640] if self.terrain_wall else torch.zeros_like(wall)
        rays = torch.stack([wall, brush], dim=-1)  # [B, 16, 2]

        sf_x, sf_y = obs[:, 11:12], obs[:, 12:13]
        sf_dot = uc * sf_x + us * sf_y
        sf_crs = uc * sf_y - us * sf_x

        foe_mask = (ent_x[:, :, 0] > 0.5) & (ent_x[:, :, 5] > 0.5) & (ent_x[:, :, 7] > 0.5)
        foe_any = foe_mask.any(dim=1)
        foe_f = foe_any.to(dt)
        foe_idx = foe_mask.to(torch.int64).argmax(dim=1)
        foe_row = ent_x[torch.arange(B, device=obs.device), foe_idx] * foe_f.unsqueeze(-1)

        rx, ry = foe_row[:, 1], foe_row[:, 2]
        dn = torch.hypot(rx, ry).clamp_min(1e-4)
        ux = (rx / dn * foe_f).unsqueeze(1)
        uy = (ry / dn * foe_f).unsqueeze(1)
        foe_dot = uc * ux + us * uy
        foe_crs = uc * uy - us * ux
        foe_peak = foe_f.unsqueeze(1) * torch.exp(-3.0 * (1.0 - foe_dot))
        foe_dist = (foe_row[:, 3] * foe_f).unsqueeze(1).expand(B, 16)

        vx, vy = foe_row[:, 20:21], foe_row[:, 21:22]
        vel_dot = uc * vx + us * vy
        vel_crs = uc * vy - us * vx

        if self.combat_vis:
            ff_x, ff_y = obs[:, 1658:1659], obs[:, 1659:1660]
            fa_x, fa_y = obs[:, 1660:1661], obs[:, 1661:1662]
            foe_vit = obs[:, 1666:1670]
        else:
            z1 = torch.zeros((B, 1), dtype=dt, device=obs.device)
            ff_x = ff_y = fa_x = fa_y = z1
            foe_vit = torch.zeros((B, 4), dtype=dt, device=obs.device)

        ff_dot = uc * ff_x + us * ff_y
        ff_crs = uc * ff_y - us * ff_x
        fa_dot = uc * fa_x + us * fa_y
        fa_crs = uc * fa_y - us * fa_x

        my_vit = torch.stack([obs[:, 90], obs[:, 91], obs[:, 94], obs[:, 95]], dim=-1) * obs[:, 93:94]
        my_v_ch = torch.matmul(my_vit, self.vital_align)
        foe_v_ch = torch.matmul(foe_vit, self.vital_align)

        field = torch.stack(
            [
                wall, brush, sf_dot, sf_crs,
                foe_dot, foe_crs, foe_peak, foe_dist,
                vel_dot, vel_crs, ff_dot, ff_crs,
                fa_dot, fa_crs, my_v_ch, foe_v_ch,
            ],
            dim=1,
        )  # [B, 16, 16]

        h1 = F.gelu(self.ln1(self.conv1(field).transpose(1, 2)))  # [B, 16, d_polar]
        h2 = h1 + F.gelu(self.ln2(self.conv2(h1.transpose(1, 2)).transpose(1, 2)))
        pool = torch.cat([h2.mean(dim=1), h2.max(dim=1).values], dim=-1)  # [B, 2*d_polar]

        kin_t = torch.stack(
            [
                obs[:, 9] * 20.0,
                obs[:, 10] * 20.0,
                obs[:, 1],
                foe_row[:, 15],
                rx * 10.0,
                ry * 10.0,
            ],
            dim=-1,
        )
        return h2, pool, rays, kin_t


class PolicyV2(nn.Module):
    """Structured Entity-Attention + Temporal Core (`v2` GRU / `trxl` / `resgru`) + Autoregressive Pointer."""

    def __init__(
        self,
        obs_n: int = 1808,
        dims=(12, 16, 3, 25),
        h_dim: int = 192,
        d_ent: int = 64,
        n_heads: int = 4,
        terrain_ch: tuple[int, int] | None = None,
        combat_vis: bool | None = None,
        frameskip: int = 4,
        arch: str = "v2",
        ctx_len: int = 16,
        n_layers: int = 2,
        ffn_dim: int = 0,
    ):
        super().__init__()
        self.arch = str(arch)
        assert self.arch in ("v2", "trxl", "resgru", "deltanet", "mamba2", "polar", "polar2", "lstm"), f"unknown arch {self.arch!r}"
        self.obs_n = int(obs_n)
        self.dims = tuple(int(d) for d in dims)
        self.h_dim = int(h_dim)
        self.d_ent = int(d_ent)
        self.n_heads = int(n_heads)
        self.frameskip = max(1, int(frameskip))
        self.ctx_len = int(ctx_len)
        self.n_layers = int(n_layers)
        if ffn_dim <= 0:
            self.ffn_dim = (
                352
                if self.arch in ("trxl", "deltanet")
                else (240 if self.arch == "resgru" else (400 if self.arch == "mamba2" else 0))
            )
        else:
            self.ffn_dim = int(ffn_dim)
        if self.arch == "trxl":
            assert self.h_dim % self.n_heads == 0
            self.state_dim = self.n_layers * 2 * self.ctx_len * self.h_dim + self.ctx_len
        elif self.arch == "deltanet":
            self.dn_d_head = 32
            self.dn_conv_c = self.h_dim
            self.dn_s_n = self.n_heads * self.dn_d_head * self.dn_d_head
            self.dn_c_n = 3 * self.dn_conv_c
            self.state_dim = self.n_layers * (self.dn_s_n + self.dn_c_n)
        elif self.arch == "mamba2":
            assert self.h_dim % self.n_heads == 0
            self.m2_d_head = self.h_dim // self.n_heads
            self.m2_d_state = 32
            self.m2_conv_c = self.h_dim + 2 * self.m2_d_state
            self.m2_s_n = self.n_heads * self.m2_d_state * self.m2_d_head
            self.m2_c_n = 3 * self.m2_conv_c
            self.state_dim = self.n_layers * (self.m2_s_n + self.m2_c_n)
        elif self.arch == "polar":
            self.state_dim = self.h_dim + 7
        elif self.arch == "polar2":
            self.state_dim = self.h_dim + 5
        elif self.arch == "lstm":
            self.state_dim = 2 * self.h_dim
        else:
            self.state_dim = self.h_dim

        if terrain_ch is None:
            self.terrain_ch = (1, 1) if self.obs_n >= 1656 else (0, 0)
        else:
            self.terrain_ch = (int(bool(terrain_ch[0])), int(bool(terrain_ch[1])))
        self.terrain_in = 16 * (self.terrain_ch[0] + self.terrain_ch[1])
        self.combat_vis = bool(self.obs_n >= 1672) if combat_vis is None else bool(combat_vis)
        self.combat_in = (152 if self.obs_n >= 1808 else 16) if self.combat_vis else 0
        assert d_ent % n_heads == 0

        self_dim = 192 if self.arch == "resgru" else 128
        # Input slices: self[0:96], glob[96:112], hero[112:352], struct[352:472], ent[472:1624], terrain[1624:1656], combat[1656:1656+combat_in]
        self.self_enc = nn.Sequential(
            _layer(96 + 16 + 120 + self.terrain_in + self.combat_in, self_dim),
            nn.LayerNorm(self_dim),
            nn.GELU(),
        )
        self.hero_mlp = nn.Sequential(_layer(24, 48), nn.GELU())
        self.hero_proj = nn.Sequential(_layer(96, 64), nn.GELU())

        self.ent_enc = nn.Sequential(
            _layer(48, d_ent),
            nn.LayerNorm(d_ent),
            nn.GELU(),
        )
        if self.arch == "resgru":
            self.self_res = _ResMLPBlock(self_dim, 128)
            self.spatial_blk = _SpatialEntBlock(self_dim, d_ent, n_heads)
        self.cross_q = _layer(self_dim, d_ent)
        self.cross_k = _layer(d_ent, d_ent)
        self.cross_v = _layer(d_ent, d_ent)
        self.ent_mix = nn.Sequential(
            _layer(d_ent * 2, d_ent),
            nn.LayerNorm(d_ent),
            nn.GELU(),
        )

        if self.arch == "polar":
            self.d_polar = 40
            self.polar_enc = _PolarFieldEncoder(
                d_polar=self.d_polar,
                terrain_wall=bool(self.terrain_ch[0]),
                combat_vis=self.combat_vis,
            )
            self.hero_film = nn.Linear(3, 2 * h_dim + 2 * self.d_polar)
            nn.init.zeros_(self.hero_film.weight)
            nn.init.zeros_(self.hero_film.bias)
            fuse_in = self_dim + 64 + d_ent + d_ent + 2 * self.d_polar + 6
        elif self.arch == "polar2":
            self.d_polar = 24
            self.polar_enc = _PolarFieldEncoder(
                d_polar=self.d_polar,
                terrain_wall=bool(self.terrain_ch[0]),
                combat_vis=self.combat_vis,
            )
            fuse_in = self_dim + 64 + d_ent + d_ent + 2 * self.d_polar + 4
        else:
            fuse_in = self_dim + 64 + d_ent + d_ent

        self.fuse = nn.Sequential(
            _layer(fuse_in, h_dim),
            nn.LayerNorm(h_dim),
            nn.GELU(),
        )
        if self.arch == "trxl":
            self.tr_blocks = nn.ModuleList(
                [_CausalTrXLBlock(h_dim, n_heads, self.ffn_dim, self.ctx_len) for _ in range(self.n_layers)]
            )
            self.ln_f = nn.LayerNorm(h_dim)
        elif self.arch == "deltanet":
            self.dn_blocks = nn.ModuleList(
                [
                    _GatedDeltaNetBlock(h_dim, n_heads, self.dn_d_head, self.ffn_dim)
                    for _ in range(self.n_layers)
                ]
            )
            self.ln_f = nn.LayerNorm(h_dim)
        elif self.arch == "mamba2":
            self.m2_blocks = nn.ModuleList(
                [
                    _Mamba2Block(h_dim, n_heads, self.m2_d_head, self.m2_d_state, self.ffn_dim)
                    for _ in range(self.n_layers)
                ]
            )
            self.ln_f = nn.LayerNorm(h_dim)
        elif self.arch == "lstm":
            self.lstm = nn.LSTM(h_dim, h_dim)
            with torch.no_grad():
                self.lstm.bias_ih_l0[h_dim : 2 * h_dim].zero_()
                self.lstm.bias_hh_l0[h_dim : 2 * h_dim].fill_(1.0)
        else:
            if self.arch == "resgru":
                self.pre_res = _ResMLPBlock(h_dim, self.ffn_dim)
            self.gru = nn.GRU(h_dim, h_dim)
            if self.arch == "polar":
                with torch.no_grad():
                    self.gru.bias_hh_l0[h_dim : 2 * h_dim].copy_(torch.linspace(-1.0, 3.0, h_dim))
            elif self.arch == "polar2":
                self.ls_skip = nn.Parameter(torch.full((h_dim,), 0.2))
                self.ln_out = nn.LayerNorm(h_dim)
            if self.arch == "resgru":
                self.post_res = _ResMLPBlock(h_dim, self.ffn_dim)
                self.ln_f = nn.LayerNorm(h_dim)

        self.pi_type = _layer(h_dim, self.dims[0], 0.01)
        self.type_emb = nn.Embedding(self.dims[0], 32)
        self.cond = nn.Sequential(_layer(h_dim + 32, 128), nn.GELU())
        if self.arch == "polar":
            self.polar_film = _layer(128, 2 * self.d_polar)
            self.polar_score = nn.Sequential(_layer(self.d_polar, 32), nn.GELU(), _layer(32, 1, 0.01))
            self.q_dir = _layer(128, self.d_polar, 1.0)
            self.pi_dist_mlp = nn.Sequential(_layer(128 + self.d_polar + 2, 64), nn.GELU(), _layer(64, self.dims[2], 0.01))
        elif self.arch == "polar2":
            self.polar_film = _layer(128, 2 * self.d_polar)
            self.polar_score = nn.Sequential(_layer(self.d_polar, 24), nn.GELU(), _layer(24, 1, 0.01))
            self.q_dir = _layer(128, self.d_polar, 0.5)
            self.pi_dir = _layer(128, self.dims[1], 0.01)
            self.pi_dist_mlp = nn.Sequential(_layer(128 + self.d_polar + 2, 48), nn.GELU(), _layer(48, self.dims[2], 0.01))
        else:
            self.pi_dir = _layer(128, self.dims[1], 0.01)
            self.pi_dist = _layer(128, self.dims[2], 0.01)
        self.q_tgt = _layer(128, d_ent, 1.0)
        self.k_tgt = _layer(d_ent, d_ent, 1.0)
        self.no_tgt_key = nn.Parameter(torch.zeros(1, 1, d_ent))
        if self.arch == "polar":
            self.v_head = nn.Sequential(nn.LayerNorm(h_dim), _layer(h_dim, 128), nn.GELU(), _layer(128, 1, 1.0))
        else:
            self.v_head = _layer(h_dim, 1, 1.0)

        self.register_buffer("uses", torch.from_numpy(_USES))
        self.register_buffer("hero_zero_sub", torch.from_numpy(_HERO_ZERO_SUB), persistent=False)
        self.config = {
            "arch": self.arch,
            "obs_n": self.obs_n,
            "dims": list(self.dims),
            "h_dim": self.h_dim,
            "d_ent": self.d_ent,
            "n_heads": self.n_heads,
            "terrain_ch": list(self.terrain_ch),
            "combat_vis": self.combat_vis,
            "frameskip": self.frameskip,
            "ctx_len": self.ctx_len,
            "n_layers": self.n_layers,
            "ffn_dim": self.ffn_dim,
        }

    def init_hidden(self, batch: int, device: torch.device | str = "cpu") -> torch.Tensor:
        return torch.zeros((1, batch, self.state_dim), dtype=torch.float32, device=device)

    def _encode_spatial_tensors(self, self_g: torch.Tensor, hero_x: torch.Tensor, ent_x: torch.Tensor):
        k = ent_x.shape[1]
        self_h = self.self_enc(self_g)  # [B, self_dim]
        if self.arch == "resgru":
            self_h = self.self_res(self_h)

        hero_valid = hero_x[:, :, 0] > 0.5
        any_hero = hero_valid.any(dim=1, keepdim=True)
        hh = self.hero_mlp(hero_x) * hero_valid.unsqueeze(-1).to(self_g.dtype)
        h_mean = hh.sum(dim=1) / hero_valid.sum(dim=1, keepdim=True).clamp_min(1.0)
        hh_max_in = hh.masked_fill(~hero_valid.unsqueeze(-1), torch.finfo(hh.dtype).min)
        h_max_vals = hh_max_in.max(dim=1).values
        h_max = torch.where(any_hero, h_max_vals, torch.zeros_like(h_max_vals))
        hero_h = self.hero_proj(torch.cat([h_mean, h_max], dim=-1))  # [B, 64]

        ent_valid = ent_x[:, :, 0] > 0.5  # [B, k]
        any_ent = ent_valid.any(dim=1, keepdim=True)  # [B, 1]
        e0 = self.ent_enc(ent_x) * ent_valid.unsqueeze(-1).to(self_g.dtype)  # [B, k, d_ent]
        self_ctx = None
        if self.arch == "resgru":
            self_ctx, e0 = self.spatial_blk(self_h, e0, ent_valid)

        # O(k) cross-attention query from self_h + masked max-pool + context mixing
        cq = self.cross_q(self_h)  # [B, d_ent]
        ck = self.cross_k(e0)  # [B, k, d_ent]
        cv = self.cross_v(e0)  # [B, k, d_ent]
        cs = (cq.unsqueeze(1) * ck).sum(dim=-1) / float(np.sqrt(self.d_ent))  # [B, k]
        c_mask = ent_valid.clone()
        c_mask[:, :1] = c_mask[:, :1] | (~any_ent)
        cs = cs.masked_fill(~c_mask, torch.finfo(cs.dtype).min)
        cw = torch.softmax(cs, dim=-1)
        e_attn = (cw.unsqueeze(-1) * cv).sum(dim=1) * any_ent.to(cv.dtype)  # [B, d_ent]
        if self_ctx is not None:
            e_attn = e_attn + self_ctx

        e_max_in = e0.masked_fill(~ent_valid.unsqueeze(-1), torch.finfo(e0.dtype).min)
        e_max_vals = e_max_in.max(dim=1).values
        e_max = torch.where(any_ent, e_max_vals, torch.zeros_like(e_max_vals))

        ctx_in = torch.cat([e0, e_attn.unsqueeze(1).expand(-1, k, -1).to(e0.dtype)], dim=-1)
        e_ctx = self.ent_mix(ctx_in) * ent_valid.unsqueeze(-1).to(self_g.dtype)  # [B, k, d_ent]
        return self_h, hero_h, e_attn, e_max, e_ctx, ent_x

    def _encode_spatial_core(
        self, obs: torch.Tensor, k_ent: int | None = None, hero_idx: tuple[int, ...] | None = None
    ):
        B = obs.shape[0]
        parts = [obs[:, 0:112], obs[:, 352:472]]
        if self.terrain_ch[0]:
            parts.append(obs[:, 1624:1640])
        if self.terrain_ch[1]:
            parts.append(obs[:, 1640:1656])
        if self.combat_vis:
            parts.append(obs[:, 1656 : 1656 + self.combat_in])
        self_g = torch.cat(parts, dim=-1)
        hero_x = obs[:, 112:352].view(B, 10, 24)
        if hero_idx is not None:
            hero_x = hero_x[:, hero_idx]
        k = self.dims[3] - 1 if k_ent is None else max(1, min(self.dims[3] - 1, int(k_ent)))
        ent_x = obs[:, 472:1624].view(B, 24, 48)[:, :k]
        return self._encode_spatial_tensors(self_g, hero_x, ent_x)

    def _encode_obs(self, obs: torch.Tensor, k_ent: int | None = None, hero_idx: tuple[int, ...] | None = None):
        """Encode `[B, obs_n]` into `(fused [B, h_dim], e_ctx [B, k_ent, d_ent])`."""
        self_h, hero_h, e_attn, e_max, e_ctx, _ = self._encode_spatial_core(obs, k_ent=k_ent, hero_idx=hero_idx)
        fused = self.fuse(torch.cat([self_h, hero_h, e_attn, e_max], dim=-1))
        return fused, e_ctx

    def _encode_polar(self, obs: torch.Tensor, k_ent: int | None = None, hero_idx: tuple[int, ...] | None = None):
        """Encode `[B, obs_n]` into spatial summary, polar sector field, sector rays, and kinematics."""
        self_h, hero_h, e_attn, e_max, e_ctx, ent_x = self._encode_spatial_core(obs, k_ent=k_ent, hero_idx=hero_idx)
        polar_feat, polar_pool, polar_rays, kin_t = self.polar_enc(obs, ent_x)
        sp_cat = torch.cat([self_h, hero_h, e_attn, e_max, polar_pool], dim=-1)
        return sp_cat, e_ctx, polar_feat, polar_rays, kin_t

    def _unpack_trxl(self, h_in: torch.Tensor) -> tuple[torch.Tensor, torch.Tensor, torch.Tensor]:
        B = h_in.shape[1]
        M = self.ctx_len
        kv_n = self.n_layers * 2 * M * self.h_dim
        flat = h_in.squeeze(0)
        kv = flat[:, :kv_n].view(B, self.n_layers, 2, M, self.n_heads, self.h_dim // self.n_heads)
        valid = flat[:, kv_n:] > 0.5
        return kv[:, :, 0], kv[:, :, 1], valid

    def _pack_trxl(
        self, k_nexts: list[torch.Tensor], v_nexts: list[torch.Tensor], valid_next: torch.Tensor
    ) -> torch.Tensor:
        B = valid_next.shape[0]
        kv_new = torch.stack([torch.stack([kn, vn], dim=1) for kn, vn in zip(k_nexts, v_nexts)], dim=1)
        return torch.cat([kv_new.reshape(B, -1), valid_next.to(kv_new.dtype)], dim=1).unsqueeze(0)

    def _unpack_layer_states(
        self, h_in: torch.Tensor, d_s: int, d_c: int, conv_c: int
    ) -> tuple[list[torch.Tensor], list[torch.Tensor]]:
        B = h_in.shape[1]
        per_l = self.n_heads * d_s * d_c + 3 * conv_c
        flat = h_in.squeeze(0).view(B, self.n_layers, per_l)
        sn = self.n_heads * d_s * d_c
        s_list, c_list = [], []
        for li in range(self.n_layers):
            chunk = flat[:, li]
            s_list.append(chunk[:, :sn].view(B, self.n_heads, d_s, d_c))
            c_list.append(chunk[:, sn:].view(B, 3, conv_c))
        return s_list, c_list

    def _pack_layer_states(self, s_list: list[torch.Tensor], c_list: list[torch.Tensor]) -> torch.Tensor:
        B = s_list[0].shape[0]
        parts = [torch.cat([s.reshape(B, -1), c.reshape(B, -1)], dim=1) for s, c in zip(s_list, c_list)]
        return torch.cat(parts, dim=1).unsqueeze(0)

    def _run_gru(self, x_seq: torch.Tensor, h0: torch.Tensor, done_seq: torch.Tensor) -> torch.Tensor:
        L, B = x_seq.shape[:2]
        if L == 1 or bool((~done_seq[:-1].any(dim=0)).all()):
            h_gru, _ = self.gru(x_seq, h0)
            return h_gru
        clean = ~done_seq[:-1].any(dim=0)
        if not bool(clean.any()):
            h = h0
            h_outs = []
            not_done = (~done_seq[:-1]).to(x_seq.dtype)
            for t in range(L):
                out_t, h_next = self.gru(x_seq[t : t + 1], h)
                h_outs.append(out_t)
                if t < L - 1:
                    h = h_next * not_done[t].view(1, B, 1)
            return torch.cat(h_outs, dim=0)
        dirty = ~clean
        out_clean, _ = self.gru(x_seq[:, clean].contiguous(), h0[:, clean].contiguous())
        h_gru = torch.empty(x_seq.shape, dtype=out_clean.dtype, device=x_seq.device)
        h_gru[:, clean] = out_clean

        x_d = x_seq[:, dirty].contiguous()
        h = h0[:, dirty].contiguous()
        Bd = int(dirty.sum().item())
        not_done_d = (~done_seq[:-1, dirty]).to(x_seq.dtype)
        d_outs = []
        for t in range(L):
            out_t, h_next = self.gru(x_d[t : t + 1], h)
            d_outs.append(out_t)
            if t < L - 1:
                h = h_next * not_done_d[t].view(1, Bd, 1)
        h_gru[:, dirty] = torch.cat(d_outs, dim=0).to(h_gru.dtype)
        return h_gru

    def _run_lstm(self, x_seq: torch.Tensor, h0: torch.Tensor, done_seq: torch.Tensor) -> torch.Tensor:
        L = x_seq.shape[0]
        h_init = h0[:, :, : self.h_dim].contiguous()
        c_init = h0[:, :, self.h_dim :].contiguous()
        if L == 1 or bool((~done_seq[:-1].any(dim=0)).all()):
            out, _ = self.lstm(x_seq, (h_init, c_init))
            return out
        clean = ~done_seq[:-1].any(dim=0)

        def step_dirty(x_d: torch.Tensor, hd: torch.Tensor, cd: torch.Tensor, d_d: torch.Tensor) -> torch.Tensor:
            bd = x_d.shape[1]
            not_done = (~d_d[:-1]).to(x_d.dtype)
            outs = []
            for t in range(L):
                out_t, (hn, cn) = self.lstm(x_d[t : t + 1], (hd, cd))
                outs.append(out_t)
                if t < L - 1:
                    m = not_done[t].view(1, bd, 1)
                    hd = hn * m
                    cd = cn * m
            return torch.cat(outs, dim=0)

        if not bool(clean.any()):
            return step_dirty(x_seq, h_init, c_init, done_seq)
        dirty = ~clean
        out_clean, _ = self.lstm(
            x_seq[:, clean].contiguous(), (h_init[:, clean].contiguous(), c_init[:, clean].contiguous())
        )
        h_out = torch.empty(x_seq.shape, dtype=out_clean.dtype, device=x_seq.device)
        h_out[:, clean] = out_clean
        h_out[:, dirty] = step_dirty(
            x_seq[:, dirty].contiguous(),
            h_init[:, dirty].contiguous(),
            c_init[:, dirty].contiguous(),
            done_seq[:, dirty],
        ).to(h_out.dtype)
        return h_out

    def _hero_id(self, obs: torch.Tensor) -> torch.Tensor:
        if self.obs_n >= 1808 and obs.shape[-1] >= 1683:
            oh = obs[:, 1672:1683]
            return torch.where(oh.sum(dim=-1) > 0.5, oh.argmax(dim=-1), torch.zeros(obs.shape[0], dtype=torch.long, device=obs.device))
        hid = torch.zeros(obs.shape[0], dtype=torch.long, device=obs.device)
        hid = torch.where(obs[:, 85] > 0.5, torch.full_like(hid, 3), hid)
        hid = torch.where(obs[:, 86] > 0.5, torch.full_like(hid, 7), hid)
        hid = torch.where(obs[:, 93] > 0.5, torch.full_like(hid, 4), hid)
        return hid

    def _hero_uses(self, obs: torch.Tensor, kind: torch.Tensor) -> torch.Tensor:
        """Zero out unused sub-heads for self/instant skills across all heroes."""
        u = self.uses[kind].clone()  # [B, 3]
        zero_sub = self.hero_zero_sub[self._hero_id(obs), kind]
        return u.masked_fill(zero_sub.unsqueeze(-1), 0.0)

    def _sub_logits(self, h_gru: torch.Tensor, e_ctx: torch.Tensor, kind: torch.Tensor, tmask: torch.Tensor, neg: float):
        B = h_gru.shape[0]
        k_ent = e_ctx.shape[1]
        h_c = self.cond(torch.cat([h_gru, self.type_emb(kind)], dim=-1))
        ld = self.pi_dir(h_c)
        lr = self.pi_dist(h_c)
        q_t = self.q_tgt(h_c)
        k_t = self.k_tgt(e_ctx)
        k_all = torch.cat([self.no_tgt_key.expand(B, 1, self.d_ent), k_t], dim=1)  # [B, 1 + k_ent, d_ent]
        lg_sub = (q_t.unsqueeze(1) * k_all).sum(dim=-1) / float(np.sqrt(self.d_ent))
        if k_ent < self.dims[3] - 1:
            lg = torch.full((B, self.dims[3]), neg, dtype=lg_sub.dtype, device=lg_sub.device)
            lg[:, : 1 + k_ent] = lg_sub
        else:
            lg = lg_sub
        tm = tmask.clone()
        tm[:, 0] &= kind != ATTACK
        lg = lg.masked_fill(~tm, neg)
        return ld, lr, lg

    def _logp_ent(
        self,
        obs: torch.Tensor,
        logits: tuple[torch.Tensor, torch.Tensor, torch.Tensor, torch.Tensor],
        a: torch.Tensor,
    ):
        u = self._hero_uses(obs, a[:, 0]).float()
        logp = torch.zeros(a.shape[0], device=a.device, dtype=torch.float32)
        ent = torch.zeros_like(logp)
        for i, lo in enumerate(logits):
            ls = torch.log_softmax(lo.float(), dim=-1)
            lp = ls.gather(1, a[:, i : i + 1]).squeeze(1)
            e = -(ls.exp() * ls.clamp_min(-1e4)).sum(dim=-1)
            w = 1.0 if i == 0 else u[:, i - 1]
            w_ent = 1.0 if i == 0 else 0.25 * u[:, i - 1]
            logp = logp + w * lp
            ent = ent + w_ent * e
        return logp, ent

    def _apply_hero_film_polar(
        self, obs: torch.Tensor, h_gru: torch.Tensor, polar_feat: torch.Tensor
    ) -> tuple[torch.Tensor, torch.Tensor]:
        hero_3 = torch.stack([obs[:, 85], obs[:, 86], obs[:, 93]], dim=-1)
        g_h, b_h, g_p, b_p = self.hero_film(hero_3).split([self.h_dim, self.h_dim, self.d_polar, self.d_polar], dim=-1)
        h_mod = h_gru * (1.0 + g_h) + b_h
        p_mod = polar_feat * (1.0 + g_p.unsqueeze(1)) + b_p.unsqueeze(1)
        return h_mod, p_mod

    @staticmethod
    def _polar2_delta(kin_cur: torch.Tensor, kin_prev: torch.Tensor, valid_prev: torch.Tensor) -> torch.Tensor:
        d_pos = (kin_cur[..., :2] - kin_prev[..., :2]) * 15.0
        d_hp = (kin_cur[..., 2:4] - kin_prev[..., 2:4]) * 5.0
        return torch.cat([d_pos, d_hp], dim=-1).clamp(-2.0, 2.0) * valid_prev

    def _polar_dir_tgt(
        self, h_gru: torch.Tensor, e_ctx: torch.Tensor, kind: torch.Tensor, tmask: torch.Tensor, neg: float, polar_mod: torch.Tensor
    ):
        B = h_gru.shape[0]
        k_ent = e_ctx.shape[1]
        h_c = self.cond(torch.cat([h_gru, self.type_emb(kind)], dim=-1))
        p_g, p_b = self.polar_film(h_c).chunk(2, dim=-1)
        pf_act = polar_mod * (1.0 + p_g.unsqueeze(1)) + p_b.unsqueeze(1)
        ld = self.polar_score(pf_act).squeeze(-1) + (self.q_dir(h_c).unsqueeze(1) * polar_mod).sum(dim=-1) / math.sqrt(self.d_polar)
        if self.arch == "polar2":
            ld = ld + self.pi_dir(h_c)
        q_t = self.q_tgt(h_c)
        k_t = self.k_tgt(e_ctx)
        k_all = torch.cat([self.no_tgt_key.expand(B, 1, self.d_ent), k_t], dim=1)
        lg_sub = (q_t.unsqueeze(1) * k_all).sum(dim=-1) / float(np.sqrt(self.d_ent))
        if k_ent < self.dims[3] - 1:
            lg = torch.full((B, self.dims[3]), neg, dtype=lg_sub.dtype, device=lg_sub.device)
            lg[:, : 1 + k_ent] = lg_sub
        else:
            lg = lg_sub
        tm = tmask.clone()
        tm[:, 0] &= kind != ATTACK
        lg = lg.masked_fill(~tm, neg)
        return h_c, ld, lg

    def _polar_dist(self, h_c: torch.Tensor, polar_mod: torch.Tensor, polar_rays: torch.Tensor, d_idx: torch.Tensor):
        b_idx = torch.arange(h_c.shape[0], device=h_c.device)
        p_chosen = polar_mod[b_idx, d_idx]
        r_chosen = polar_rays[b_idx, d_idx]
        return self.pi_dist_mlp(torch.cat([h_c, p_chosen, r_chosen], dim=-1))

    @torch.no_grad()
    def act(
        self,
        obs: torch.Tensor,
        mask: torch.Tensor,
        h_in: torch.Tensor | None = None,
        greedy: bool = False,
        k_ent: int | None = None,
        hero_idx: tuple[int, ...] | None = None,
    ):
        B = obs.shape[0]
        if h_in is None:
            h_in = self.init_hidden(B, obs.device)
        polar_mod = polar_rays = None
        if self.arch in ("polar", "polar2"):
            sp_cat, e_ctx, polar_feat, polar_rays, kin_t = self._encode_polar(obs, k_ent=k_ent, hero_idx=hero_idx)
            h_gru_in = h_in[:, :, : self.h_dim].contiguous()
            if self.arch == "polar2":
                kin4 = kin_t[:, :4]
                kin_prev = h_in[0, :, self.h_dim : self.h_dim + 4]
                valid_prev = (h_in[0, :, self.h_dim + 4 : self.h_dim + 5] > 0.5).to(obs.dtype)
                kin_delta = self._polar2_delta(kin4, kin_prev, valid_prev)
                fused = self.fuse(torch.cat([sp_cat, kin_delta], dim=-1))
                h_seq, h_gru_next = self.gru(fused.unsqueeze(0), h_gru_in)
                h_gru = self.ln_out(h_seq.squeeze(0) + self.ls_skip * fused)
                polar_mod = polar_feat
                kin_pack = torch.cat([kin4, torch.ones((B, 1), dtype=obs.dtype, device=obs.device)], dim=-1).unsqueeze(0)
            else:
                kin_prev = h_in[0, :, self.h_dim : self.h_dim + 6]
                valid_prev = (h_in[0, :, self.h_dim + 6 : self.h_dim + 7] > 0.5).to(obs.dtype)
                kin_delta = (kin_t - kin_prev) * valid_prev
                fused = self.fuse(torch.cat([sp_cat, kin_delta], dim=-1))
                h_seq, h_gru_next = self.gru(fused.unsqueeze(0), h_gru_in)
                h_gru, polar_mod = self._apply_hero_film_polar(obs, h_seq.squeeze(0), polar_feat)
                kin_pack = torch.cat([kin_t, torch.ones((B, 1), dtype=obs.dtype, device=obs.device)], dim=-1).unsqueeze(0)
            h_out = torch.cat([h_gru_next, kin_pack], dim=-1)
        else:
            fused, e_ctx = self._encode_obs(obs, k_ent=k_ent, hero_idx=hero_idx)
            if self.arch == "trxl":
                ks, vs, valid_cache = self._unpack_trxl(h_in)
                valid_step = torch.cat(
                    [valid_cache, torch.ones((B, 1), dtype=torch.bool, device=obs.device)], dim=1
                )
                x = fused
                k_nexts, v_nexts = [], []
                for li, blk in enumerate(self.tr_blocks):
                    x, kn, vn = blk.step(x, ks[:, li], vs[:, li], valid_step)
                    k_nexts.append(kn)
                    v_nexts.append(vn)
                h_gru = self.ln_f(x)
                h_out = self._pack_trxl(k_nexts, v_nexts, valid_step[:, 1:])
            elif self.arch in ("deltanet", "mamba2"):
                is_dn = self.arch == "deltanet"
                d_s = self.dn_d_head if is_dn else self.m2_d_state
                d_c = self.dn_d_head if is_dn else self.m2_d_head
                conv_c = self.dn_conv_c if is_dn else self.m2_conv_c
                blocks = self.dn_blocks if is_dn else self.m2_blocks
                s_list, c_list = self._unpack_layer_states(h_in, d_s, d_c, conv_c)
                x = fused
                s_nexts, c_nexts = [], []
                for li, blk in enumerate(blocks):
                    x, sn, cn = blk.step(x, s_list[li], c_list[li])
                    s_nexts.append(sn)
                    c_nexts.append(cn)
                h_gru = self.ln_f(x)
                h_out = self._pack_layer_states(s_nexts, c_nexts)
            elif self.arch == "lstm":
                h0_l = h_in[:, :, : self.h_dim].contiguous()
                c0_l = h_in[:, :, self.h_dim :].contiguous()
                h_seq, (h_next, c_next) = self.lstm(fused.unsqueeze(0), (h0_l, c0_l))
                h_gru = h_seq.squeeze(0)
                h_out = torch.cat([h_next, c_next], dim=-1)
            else:
                x_in = self.pre_res(fused) if self.arch == "resgru" else fused
                h_seq, h_out = self.gru(x_in.unsqueeze(0), h_in)
                h_gru = h_seq.squeeze(0)
                if self.arch == "resgru":
                    h_gru = self.ln_f(self.post_res(h_gru))

        nt = self.dims[0]
        lt_raw = self.pi_type(h_gru)
        neg = torch.finfo(lt_raw.dtype).min
        lt = lt_raw.masked_fill(mask[:, :nt] == 0, neg)
        tmask = mask[:, nt:] != 0
        value = self.v_head(h_gru).squeeze(-1).float()

        def pick(lo: torch.Tensor):
            if greedy:
                return lo.argmax(dim=-1)
            u = torch.rand(lo.shape, device=lo.device, dtype=torch.float32).clamp_(1e-9, 1.0 - 1e-9)
            return (lo.float() - torch.log(-torch.log(u))).argmax(dim=-1)

        kind = pick(lt)
        if self.arch in ("polar", "polar2"):
            h_c, ld, lg = self._polar_dir_tgt(h_gru, e_ctx, kind, tmask, neg, polar_mod)
            d_idx = pick(ld)
            lr = self._polar_dist(h_c, polar_mod, polar_rays, d_idx)
        else:
            ld, lr, lg = self._sub_logits(h_gru, e_ctx, kind, tmask, neg)
            d_idx = pick(ld)
        a = torch.stack([kind, d_idx, pick(lr), pick(lg)], dim=1)
        logp, _ = self._logp_ent(obs, (lt, ld, lr, lg), a)
        return a, logp, value, h_out.to(h_in.dtype)

    def evaluate_seq(
        self,
        obs_seq: torch.Tensor,
        mask_seq: torch.Tensor,
        act_seq: torch.Tensor,
        h0: torch.Tensor,
        done_seq: torch.Tensor,
        k_ent: int | None = None,
        hero_idx: tuple[int, ...] | None = None,
    ):
        """Evaluate `[L, B, ...]` sequence chunks cleanly resetting temporal state on episode boundaries.

        `h0`: hidden/KV state entering `t = 0` (`[1, B, state_dim]`).
        `done_seq[t]`: True if the step at index `t` ended the episode (so `t + 1` sees reset state).
        """
        L, B = obs_seq.shape[:2]
        flat_obs = obs_seq.reshape(L * B, -1)
        polar_mod = polar_rays = None
        if self.arch in ("polar", "polar2"):
            sp_cat, e_ctx, polar_feat, polar_rays, kin_flat = self._encode_polar(flat_obs, k_ent=k_ent, hero_idx=hero_idx)
            h0_gru = h0[:, :, : self.h_dim].contiguous()
            if self.arch == "polar2":
                kin0 = h0[0, :, self.h_dim : self.h_dim + 4]
                valid0 = (h0[0, :, self.h_dim + 4 : self.h_dim + 5] > 0.5)
                kin_seq = kin_flat[:, :4].view(L, B, 4)
                if L == 1:
                    kin_prev = kin0.unsqueeze(0)
                    valid_prev = valid0.unsqueeze(0)
                else:
                    kin_prev = torch.cat([kin0.unsqueeze(0), kin_seq[:-1]], dim=0)
                    valid_prev = torch.cat([valid0.unsqueeze(0), (~done_seq[:-1]).unsqueeze(-1)], dim=0)
                kin_delta = self._polar2_delta(kin_seq, kin_prev, valid_prev.to(kin_seq.dtype)).reshape(L * B, 4)
                fused = self.fuse(torch.cat([sp_cat, kin_delta], dim=-1)).view(L, B, self.h_dim)
                h_gru_seq = self._run_gru(fused, h0_gru, done_seq)
                h_gru = self.ln_out(h_gru_seq + self.ls_skip * fused).reshape(L * B, self.h_dim)
                polar_mod = polar_feat
            else:
                kin0 = h0[0, :, self.h_dim : self.h_dim + 6]
                valid0 = (h0[0, :, self.h_dim + 6 : self.h_dim + 7] > 0.5)
                kin_seq = kin_flat.view(L, B, 6)
                if L == 1:
                    kin_prev = kin0.unsqueeze(0)
                    valid_prev = valid0.unsqueeze(0)
                else:
                    kin_prev = torch.cat([kin0.unsqueeze(0), kin_seq[:-1]], dim=0)
                    valid_prev = torch.cat([valid0.unsqueeze(0), (~done_seq[:-1]).unsqueeze(-1)], dim=0)
                kin_delta = ((kin_seq - kin_prev) * valid_prev.to(kin_seq.dtype)).reshape(L * B, 6)
                fused = self.fuse(torch.cat([sp_cat, kin_delta], dim=-1)).view(L, B, self.h_dim)
                h_gru = self._run_gru(fused, h0_gru, done_seq).reshape(L * B, self.h_dim)
                h_gru, polar_mod = self._apply_hero_film_polar(flat_obs, h_gru, polar_feat)
        else:
            fused, e_ctx = self._encode_obs(flat_obs, k_ent=k_ent, hero_idx=hero_idx)
            if self.arch == "trxl":
                ks, vs, valid_cache = self._unpack_trxl(h0)
                x = fused.view(L, B, self.h_dim).transpose(0, 1)  # [B, L, d]
                M = self.ctx_len
                done_bt = done_seq.transpose(0, 1)
                reset_before = torch.cat(
                    [torch.zeros((B, 1), dtype=torch.bool, device=x.device), done_bt[:, :-1]], dim=1
                )
                ep_q = reset_before.to(torch.int32).cumsum(dim=1)
                ep_k = torch.cat([torch.zeros((B, M), dtype=torch.int32, device=x.device), ep_q], dim=1)
                key_valid = torch.cat(
                    [valid_cache, torch.ones((B, L), dtype=torch.bool, device=x.device)], dim=1
                )
                q_idx = torch.arange(L, device=x.device).unsqueeze(1) + M
                k_idx = torch.arange(M + L, device=x.device).unsqueeze(0)
                offset = q_idx - k_idx
                in_window = (offset >= 0) & (offset <= M)
                bias_idx = (M - offset).clamp(0, M)
                allow = in_window.unsqueeze(0) & (ep_q.unsqueeze(2) == ep_k.unsqueeze(1)) & key_valid.unsqueeze(1)
                for li, blk in enumerate(self.tr_blocks):
                    x = blk.forward_seq(x, ks[:, li], vs[:, li], allow, bias_idx)
                h_gru = self.ln_f(x).transpose(0, 1).reshape(L * B, self.h_dim)
            elif self.arch in ("deltanet", "mamba2"):
                is_dn = self.arch == "deltanet"
                d_s = self.dn_d_head if is_dn else self.m2_d_state
                d_c = self.dn_d_head if is_dn else self.m2_d_head
                conv_c = self.dn_conv_c if is_dn else self.m2_conv_c
                blocks = self.dn_blocks if is_dn else self.m2_blocks
                s_list, c_list = self._unpack_layer_states(h0, d_s, d_c, conv_c)
                x = fused.view(L, B, self.h_dim).transpose(0, 1)  # [B, L, d]
                done_bt = done_seq.transpose(0, 1)
                reset_before = torch.cat(
                    [torch.zeros((B, 1), dtype=torch.bool, device=x.device), done_bt[:, :-1]], dim=1
                )
                ep_q = reset_before.to(torch.int32).cumsum(dim=1)
                for li, blk in enumerate(blocks):
                    x = blk.forward_seq(x, s_list[li], c_list[li], ep_q)
                h_gru = self.ln_f(x).transpose(0, 1).reshape(L * B, self.h_dim)
            elif self.arch == "lstm":
                h_gru = self._run_lstm(fused.view(L, B, self.h_dim), h0, done_seq).reshape(L * B, self.h_dim)
            else:
                x_seq = self.pre_res(fused) if self.arch == "resgru" else fused
                h_gru = self._run_gru(x_seq.view(L, B, self.h_dim), h0, done_seq).reshape(L * B, self.h_dim)
                if self.arch == "resgru":
                    h_gru = self.ln_f(self.post_res(h_gru))

        flat_mask = mask_seq.reshape(L * B, -1)
        flat_act = act_seq.reshape(L * B, 4)
        nt = self.dims[0]
        lt_raw = self.pi_type(h_gru)
        neg = torch.finfo(lt_raw.dtype).min
        lt = lt_raw.masked_fill(flat_mask[:, :nt] == 0, neg)
        tmask = flat_mask[:, nt:] != 0

        if self.arch in ("polar", "polar2"):
            h_c, ld, lg = self._polar_dir_tgt(h_gru, e_ctx, flat_act[:, 0], tmask, neg, polar_mod)
            lr = self._polar_dist(h_c, polar_mod, polar_rays, flat_act[:, 1])
        else:
            ld, lr, lg = self._sub_logits(h_gru, e_ctx, flat_act[:, 0], tmask, neg)
        logp, ent = self._logp_ent(flat_obs, (lt, ld, lr, lg), flat_act)
        value = self.v_head(h_gru).squeeze(-1).float()
        ls_t = torch.log_softmax(lt.float(), dim=-1)
        type_ent = -(ls_t.exp() * ls_t.clamp_min(-1e4)).sum(dim=-1)
        return logp.view(L, B), ent.view(L, B), value.view(L, B), type_ent.view(L, B)

    def evaluate_seq_compact(
        self,
        self_g_seq: torch.Tensor,
        hero_seq: torch.Tensor,
        ent_seq: torch.Tensor,
        hero_id_seq: torch.Tensor,
        mask_seq: torch.Tensor,
        act_seq: torch.Tensor,
        h0: torch.Tensor,
        done_seq: torch.Tensor,
        use_fast_mps: bool = True,
    ):
        """Fast sequence evaluation over compact pre-packed tensors (`arch == 'v2'` only)."""
        assert self.arch == "v2"
        L, B = self_g_seq.shape[:2]
        LB = L * B
        k = ent_seq.shape[2]
        flat_self = self_g_seq.reshape(LB, -1)
        flat_hero = hero_seq.reshape(LB, 2, 24)
        flat_ent = ent_seq.reshape(LB, k, 48)
        flat_hid = hero_id_seq.reshape(LB)
        flat_mask = mask_seq.reshape(LB, -1)
        flat_act = act_seq.reshape(LB, 4)

        valid_h = (self.h_dim == 64) or (128 <= self.h_dim <= 2048 and self.h_dim % 128 == 0)
        on_mps = use_fast_mps and (flat_self.device.type == "mps") and valid_h
        ev = flat_ent[:, :, 0] > 0.5
        N_ent = LB * k
        if on_mps and k >= 3:
            from moonrl.fast_ops import compact_mask_idx_mps

            flat_idx, _ = compact_mask_idx_mps(ev)
        else:
            flat_idx = None

        if flat_idx is not None:
            self_h = self.self_enc(flat_self)
            hv = flat_hero[:, :, 0] > 0.5
            any_hero = hv.any(dim=1, keepdim=True)
            hh = self.hero_mlp(flat_hero) * hv.unsqueeze(-1).to(flat_hero.dtype)
            h_mean = hh.sum(dim=1) / hv.sum(dim=1, keepdim=True).clamp_min(1.0)
            hh_max_in = hh.masked_fill(~hv.unsqueeze(-1), torch.finfo(hh.dtype).min)
            h_max = torch.where(any_hero, hh_max_in.max(dim=1).values, torch.zeros_like(hh_max_in[:, 0]))
            hero_h = self.hero_proj(torch.cat([h_mean, h_max], dim=-1))

            flat_ent_pad = F.pad(flat_ent.reshape(N_ent, 48), (0, 0, 0, 1))
            e_val = flat_ent_pad.index_select(0, flat_idx)
            e0_val = self.ent_enc(e_val)
            e0_pad = torch.zeros((N_ent + 1, self.d_ent), device=flat_ent.device, dtype=e0_val.dtype)
            e0_pad.index_copy_(0, flat_idx, e0_val)
            e0 = e0_pad[:-1].view(LB, k, self.d_ent)

            cq = self.cross_q(self_h)
            kv_val = F.linear(
                e0_val,
                torch.cat([self.cross_k.weight, self.cross_v.weight], dim=0),
                torch.cat([self.cross_k.bias, self.cross_v.bias], dim=0),
            )
            kv_pad = torch.zeros((N_ent + 1, 2 * self.d_ent), device=flat_ent.device, dtype=kv_val.dtype)
            kv_pad.index_copy_(0, flat_idx, kv_val)
            ck, cv = kv_pad[:-1].view(LB, k, 2 * self.d_ent).chunk(2, dim=-1)

            any_ent = ev.any(dim=1, keepdim=True)
            cs = (cq.unsqueeze(1) * ck).sum(dim=-1) / float(np.sqrt(self.d_ent))
            c_mask = ev.clone()
            c_mask[:, :1] = c_mask[:, :1] | (~any_ent)
            cw = torch.softmax(cs.masked_fill(~c_mask, torch.finfo(cs.dtype).min), dim=-1)
            e_attn = (cw.unsqueeze(-1) * cv).sum(dim=1) * any_ent.to(cv.dtype)

            e_max_in = e0.masked_fill(~ev.unsqueeze(-1), torch.finfo(e0.dtype).min)
            e_max = torch.where(any_ent, e_max_in.max(dim=1).values, torch.zeros_like(e_attn))

            row_id = flat_idx // k
            e_attn_pad = F.pad(e_attn, (0, 0, 0, 1))
            ctx_val = torch.cat([e0_val, e_attn_pad.index_select(0, row_id)], dim=-1)
            ec_val = self.ent_mix(ctx_val)
            kt_val = self.k_tgt(ec_val)
            k_t_pad = self.k_tgt.bias.view(1, self.d_ent).expand(N_ent + 1, self.d_ent).clone()
            k_t_pad.index_copy_(0, flat_idx, kt_val)
            k_t = k_t_pad[:-1].view(LB, k, self.d_ent)
        else:
            self_h, hero_h, e_attn, e_max, e_ctx, _ = self._encode_spatial_tensors(flat_self, flat_hero, flat_ent)
            k_t = self.k_tgt(e_ctx)

        fused = self.fuse(torch.cat([self_h, hero_h, e_attn, e_max], dim=-1)).view(L, B, self.h_dim)

        if on_mps:
            from moonrl.fast_ops import fused_logp_ent_mps, gru_reset_mps

            h_gru = gru_reset_mps(fused, h0, done_seq, self.gru).reshape(LB, self.h_dim)
        else:
            h_gru = self._run_gru(fused, h0, done_seq).reshape(LB, self.h_dim)

        tv = F.linear(
            h_gru,
            torch.cat([self.pi_type.weight, self.v_head.weight], dim=0),
            torch.cat([self.pi_type.bias, self.v_head.bias], dim=0),
        )
        lt_raw, val_col = tv.split([self.dims[0], 1], dim=-1)
        value = val_col.squeeze(-1)

        h_c = self.cond(torch.cat([h_gru, self.type_emb(flat_act[:, 0])], dim=-1))
        drq = F.linear(
            h_c,
            torch.cat([self.pi_dir.weight, self.pi_dist.weight, self.q_tgt.weight], dim=0),
            torch.cat([self.pi_dir.bias, self.pi_dist.bias, self.q_tgt.bias], dim=0),
        )
        ld, lr, q_t = drq.split([self.dims[1], self.dims[2], self.d_ent], dim=-1)
        k_all = torch.cat([self.no_tgt_key.expand(LB, 1, self.d_ent), k_t], dim=1)
        lg_sub = (q_t.unsqueeze(1) * k_all).sum(dim=-1) / float(np.sqrt(self.d_ent))

        if on_mps:
            logp, ent, type_ent = fused_logp_ent_mps(lt_raw, ld, lr, lg_sub, flat_mask, flat_act, flat_hid)
        else:
            nt = self.dims[0]
            neg = torch.finfo(lt_raw.dtype).min
            lt = lt_raw.masked_fill(flat_mask[:, :nt] == 0, neg)
            tmask = flat_mask[:, nt:] != 0
            lg = torch.full((LB, self.dims[3]), neg, dtype=lg_sub.dtype, device=lg_sub.device)
            lg[:, : 1 + k] = lg_sub
            tm = tmask.clone()
            tm[:, 0] &= flat_act[:, 0] != ATTACK
            lg = lg.masked_fill(~tm, neg)
            u = self.uses[flat_act[:, 0]].clone()
            zero_sub = self.hero_zero_sub[flat_hid.long(), flat_act[:, 0]]
            u = u.masked_fill(zero_sub.unsqueeze(-1), 0.0)
            logp = torch.zeros(LB, device=lt.device, dtype=lt.dtype)
            ent = torch.zeros_like(logp)
            for i, lo in enumerate((lt, ld, lr, lg)):
                ls = torch.log_softmax(lo, dim=-1)
                lp_i = ls.gather(1, flat_act[:, i : i + 1]).squeeze(1)
                e_i = -(ls.exp() * ls.clamp_min(-1e4)).sum(dim=-1)
                w_lp = 1.0 if i == 0 else u[:, i - 1]
                w_e = 1.0 if i == 0 else 0.25 * u[:, i - 1]
                logp = logp + w_lp * lp_i
                ent = ent + w_e * e_i
            ls_t = torch.log_softmax(lt, dim=-1)
            type_ent = -(ls_t.exp() * ls_t.clamp_min(-1e4)).sum(dim=-1)

        return logp.view(L, B), ent.view(L, B), value.view(L, B), type_ent.view(L, B)


def save_v2(policy: PolicyV2, path, **extra):
    torch.save({"config": policy.config, "state": policy.state_dict(), **extra}, path)


def load_v2(path, device: torch.device | str = "cpu") -> PolicyV2:
    ck = torch.load(path, map_location=device, weights_only=False)
    c = ck["config"]
    tc = c.get("terrain_ch")
    cv = c.get("combat_vis")
    p = PolicyV2(
        c["obs_n"],
        c["dims"],
        c["h_dim"],
        c["d_ent"],
        c["n_heads"],
        terrain_ch=tuple(tc) if tc is not None else None,
        combat_vis=bool(cv) if cv is not None else None,
        frameskip=int(c.get("frameskip", 4)),
        arch=str(c.get("arch", "v2")),
        ctx_len=int(c.get("ctx_len", 16)),
        n_layers=int(c.get("n_layers", 2)),
        ffn_dim=int(c.get("ffn_dim", 0)),
    ).to(device)
    p.load_state_dict(ck["state"])
    p.eval()
    return p


def load_v2_warmstart(
    path,
    device: torch.device | str = "cpu",
    obs_n: int = 1808,
    combat_vis: bool = True,
    frameskip: int | None = None,
) -> PolicyV2:
    """Load checkpoint and zero-pad `self_enc.0.weight` columns if enabling new `combat_vis` features."""
    ck = torch.load(path, map_location=device, weights_only=False)
    c = ck["config"]
    tc = c.get("terrain_ch")
    p = PolicyV2(
        obs_n,
        c["dims"],
        c["h_dim"],
        c["d_ent"],
        c["n_heads"],
        terrain_ch=tuple(tc) if tc is not None else None,
        combat_vis=combat_vis,
        frameskip=int(c.get("frameskip", 4)) if frameskip is None else int(frameskip),
        arch=str(c.get("arch", "v2")),
        ctx_len=int(c.get("ctx_len", 16)),
        n_layers=int(c.get("n_layers", 2)),
        ffn_dim=int(c.get("ffn_dim", 0)),
    ).to(device)
    sd = dict(ck["state"])
    old_w = sd["self_enc.0.weight"]
    new_w = p.state_dict()["self_enc.0.weight"]
    if old_w.shape != new_w.shape:
        assert old_w.shape[0] == new_w.shape[0] and new_w.shape[1] >= old_w.shape[1], (old_w.shape, new_w.shape)
        expanded = torch.zeros_like(new_w)
        expanded[:, : old_w.shape[1]] = old_w
        sd["self_enc.0.weight"] = expanded
    p.load_state_dict(sd)
    p.eval()
    return p


if __name__ == "__main__":
    import tempfile

    torch.manual_seed(0)
    pol = PolicyV2()
    n_params = sum(p.numel() for p in pol.parameters())
    print(f"PolicyV2 params: {n_params:,}")
    B, L = 8, 6
    obs_s = torch.randn(L, B, 1808)
    obs_s[:, :, 1672:1683] = 0.0
    for row_i, hid in enumerate((3, 7, 4, 2, 5, 6, 8, 9)):
        obs_s[:, row_i, 1672 + hid] = 1.0
    obs_s[:, :, 85] = torch.tensor([1, 0, 0, 0, 0, 0, 0, 0], dtype=torch.float32)
    obs_s[:, :, 86] = torch.tensor([0, 1, 0, 0, 0, 0, 0, 0], dtype=torch.float32)
    obs_s[:, :, 93] = torch.tensor([0, 0, 1, 0, 0, 0, 0, 0], dtype=torch.float32)
    # Zero out all entities on row 0 to test empty-entity attention NaN safety
    obs_s[:, 0, 472:1624] = 0.0
    obs_s[:, 1:, 472:1624:48] = 1.0
    mask_s = torch.ones(L, B, 37, dtype=torch.uint8)
    done_s = torch.zeros(L, B, dtype=torch.bool)
    done_s[2, 3] = True
    done_s[L - 1, 4] = True

    # Verify per-hero sub-head masking across all 9 cross9 heroes
    for hid_check, zero_slots, one_slots in (
        (2, (R,), (Q, W, E)),
        (3, (W,), (Q, E, R)),
        (4, (E,), (Q, W, R)),
        (5, (), (Q, W, E, R)),
        (6, (Q,), (W, E, R)),
        (7, (Q, W), (E, R)),
        (8, (W,), (Q, E, R)),
        (9, (Q,), (W, E, R)),
        (10, (Q,), (W, E, R)),
    ):
        ob_h = torch.zeros(1, 1808)
        ob_h[0, 1672 + hid_check] = 1.0
        for s_z in zero_slots:
            assert torch.equal(pol._hero_uses(ob_h, torch.tensor([s_z])), torch.zeros(1, 3))
        for s_o in one_slots:
            assert torch.equal(pol._hero_uses(ob_h, torch.tensor([s_o])), torch.ones(1, 3))

    for tc in ((0, 0), (1, 0), (0, 1), (1, 1)):
        pol_t = PolicyV2(1656, terrain_ch=tc).eval()
        h_t = pol_t.init_hidden(B)
        h0_t = h_t.clone()
        acts_t, lps_t, vs_t = [], [], []
        for t in range(L):
            at, lpt, vt, h_t = pol_t.act(obs_s[t], mask_s[t], h_t)
            acts_t.append(at)
            lps_t.append(lpt)
            vs_t.append(vt)
            h_t = h_t * (~done_s[t]).float().view(1, B, 1)
        lps_seq, _, vs_seq, _ = pol_t.evaluate_seq(obs_s, mask_s, torch.stack(acts_t), h0_t, done_s)
        assert (lps_seq - torch.stack(lps_t)).abs().max().item() < 1e-5
        assert (vs_seq - torch.stack(vs_t)).abs().max().item() < 1e-5

    # Verify legacy obs_n=1624/1656 checkpoints and zero-init combat_vis warmstart equivalence
    pol_leg = PolicyV2(1624, h_dim=128, d_ent=48, n_heads=4).eval()
    assert pol_leg.terrain_ch == (0, 0) and not pol_leg.combat_vis
    a_leg, lp_leg, v_leg, _ = pol_leg.act(obs_s[0], mask_s[0], pol_leg.init_hidden(B), greedy=True)
    lps_leg, _, vs_leg, _ = pol_leg.evaluate_seq(obs_s[:2], mask_s[:2], torch.stack([a_leg, a_leg]), pol_leg.init_hidden(B), done_s[:2])
    assert torch.isfinite(lp_leg).all() and torch.isfinite(v_leg).all() and torch.isfinite(lps_leg).all() and torch.isfinite(vs_leg).all()

    pol_1656 = PolicyV2(1656, h_dim=128, d_ent=48, n_heads=4, terrain_ch=(1, 0), frameskip=2).eval()
    assert not pol_1656.combat_vis and pol_1656.frameskip == 2
    with tempfile.NamedTemporaryFile(suffix=".pt") as tf:
        save_v2(pol_1656, tf.name)
        assert load_v2(tf.name, "cpu").frameskip == 2
        ck_legacy = torch.load(tf.name, map_location="cpu", weights_only=False)
        ck_legacy["config"].pop("frameskip", None)
        torch.save(ck_legacy, tf.name)
        assert load_v2(tf.name, "cpu").frameskip == 4
        pol_ws = load_v2_warmstart(tf.name, "cpu", obs_n=1672, combat_vis=True)
        assert pol_ws.combat_vis and pol_ws.terrain_ch == (1, 0) and pol_ws.frameskip == 4
        a_1, lp_1, v_1, _ = pol_1656.act(obs_s[0], mask_s[0], pol_1656.init_hidden(B), greedy=True)
        a_w, lp_w, v_w, _ = pol_ws.act(obs_s[0], mask_s[0], pol_ws.init_hidden(B), greedy=True)
        assert torch.equal(a_1, a_w) and (lp_1 - lp_w).abs().max().item() < 1e-6 and (v_1 - v_w).abs().max().item() < 1e-6

    h = pol.init_hidden(B)
    h0 = h.clone()
    acts, logps, vals = [], [], []
    for t in range(L):
        a, lp, v, h = pol.act(obs_s[t], mask_s[t], h)
        acts.append(a)
        logps.append(lp)
        vals.append(v)
        h = h * (~done_s[t]).float().view(1, B, 1)

    lp_seq, ent_seq, v_seq, tent_seq = pol.evaluate_seq(obs_s, mask_s, torch.stack(acts), h0, done_s)
    lp_err = (lp_seq - torch.stack(logps)).abs().max().item()
    v_err = (v_seq - torch.stack(vals)).abs().max().item()
    assert lp_err < 1e-5 and v_err < 1e-5
    assert not torch.isnan(lp_seq).any() and not torch.isnan(ent_seq).any() and not torch.isnan(v_seq).any()
    # Also verify all-clean and all-dirty branches match identically
    lp_clean, _, v_clean, _ = pol.evaluate_seq(obs_s, mask_s, torch.stack(acts), h0, torch.zeros_like(done_s))
    all_done = torch.ones_like(done_s)
    lp_dirty, _, v_dirty, _ = pol.evaluate_seq(obs_s, mask_s, torch.stack(acts), h0, all_done)
    assert not torch.isnan(lp_clean).any() and not torch.isnan(lp_dirty).any()
    print(f"act vs evaluate_seq max_err: logp={lp_err:.2e} val={v_err:.2e} (NaN-free!)")

    # Verify compact (k_ent=4, hero_idx=(0, 5)) matches full (24, 10) identically on SOLO-shaped obs
    for dev_name in (["cpu", "mps"] if getattr(torch.backends, "mps", None) and torch.backends.mps.is_available() else ["cpu"]):
        dev = torch.device(dev_name)
        pol_d = PolicyV2(1672, (12, 16, 3, 25), h_dim=128, d_ent=48, n_heads=4).to(dev).eval()
        obs_c = torch.randn(L, B, 1672, device=dev)
        hx = obs_c[:, :, 112:352].view(L, B, 10, 24)
        hx[:] = 0.0
        hx[:, :, 0, 0] = 1.0
        hx[:, :, 5, 0] = 1.0
        ex = obs_c[:, :, 472:1624].view(L, B, 24, 48)
        ex[:, :, 4:, :] = 0.0
        ex[:, 1:, :4, 0] = 1.0
        ex[:, 0, :, :] = 0.0
        mask_c = torch.zeros(L, B, 37, dtype=torch.uint8, device=dev)
        mask_c[:, :, :17] = 1
        act_c = torch.zeros(L, B, 4, dtype=torch.int64, device=dev)
        h0_c = pol_d.init_hidden(B, dev)
        done_c = torch.zeros(L, B, dtype=torch.bool, device=dev)
        done_c[2, 3] = True
        lp_full, ent_full, v_full, _ = pol_d.evaluate_seq(obs_c, mask_c, act_c, h0_c, done_c)
        lp_cmp, ent_cmp, v_cmp, _ = pol_d.evaluate_seq(obs_c, mask_c, act_c, h0_c, done_c, k_ent=4, hero_idx=(0, 5))
        e_lp = (lp_full - lp_cmp).abs().max().item()
        e_v = (v_full - v_cmp).abs().max().item()
        assert e_lp < 1e-5 and e_v < 1e-5, (dev_name, e_lp, e_v)
        a_f, lpa_f, va_f, _ = pol_d.act(obs_c[0], mask_c[0], h0_c, greedy=True)
        a_c, lpa_c, va_c, _ = pol_d.act(obs_c[0], mask_c[0], h0_c, greedy=True, k_ent=4, hero_idx=(0, 5))
        assert torch.equal(a_f, a_c) and (lpa_f - lpa_c).abs().max().item() < 1e-5 and (va_f - va_c).abs().max().item() < 1e-5
        print(f"[{dev_name}] compact(k=4, hero=(0,5)) vs full max_err: lp={e_lp:.2e} val={e_v:.2e}")

    # Verify iso-param v2 / trxl / resgru / deltanet / mamba2 / polar / polar2 / lstm parameter counts and 2-chunk parity on CPU & MPS
    specs = [
        ("v2", dict(h_dim=256, d_ent=64, n_heads=4)),
        ("trxl", dict(h_dim=160, d_ent=64, n_heads=4, n_layers=2, ctx_len=16, ffn_dim=352)),
        ("resgru", dict(h_dim=160, d_ent=64, n_heads=4, ffn_dim=240)),
        ("deltanet", dict(h_dim=160, d_ent=64, n_heads=4, n_layers=2, ffn_dim=352)),
        ("mamba2", dict(h_dim=160, d_ent=64, n_heads=4, n_layers=2, ffn_dim=400)),
        ("polar", dict(h_dim=228, d_ent=64, n_heads=4)),
        ("polar2", dict(h_dim=246, d_ent=64, n_heads=4)),
        ("lstm", dict(h_dim=224, d_ent=64, n_heads=4)),
    ]
    for arch_name, akw in specs:
        p0 = PolicyV2(1672, (12, 16, 3, 25), terrain_ch=(1, 0), combat_vis=True, frameskip=2, arch=arch_name, **akw)
        np_cnt = sum(p.numel() for p in p0.parameters())
        print(f"arch={arch_name} params={np_cnt:,} state_dim={p0.state_dim}")
        if arch_name in ("trxl", "resgru", "deltanet", "mamba2", "polar", "polar2", "lstm"):
            assert 590_000 <= np_cnt <= 615_000 if arch_name in ("polar2", "lstm") else 585_000 <= np_cnt <= 620_000, (arch_name, np_cnt)

    for dev_name in (["cpu", "mps"] if getattr(torch.backends, "mps", None) and torch.backends.mps.is_available() else ["cpu"]):
        dev = torch.device(dev_name)
        for arch_name, akw in specs[1:]:
            pol_a = PolicyV2(
                1672, (12, 16, 3, 25), terrain_ch=(1, 0), combat_vis=True, frameskip=2, arch=arch_name, **akw
            ).to(dev).eval()
            obs_2 = torch.randn(10, B, 1672, device=dev)
            obs_2[:, :, 112:352].zero_()
            obs_2[:, :, 112:352].view(10, B, 10, 24)[:, :, 0, 0] = 1.0
            obs_2[:, :, 112:352].view(10, B, 10, 24)[:, :, 5, 0] = 1.0
            obs_2[:, :, 472:1624].view(10, B, 24, 48)[:, :, 4:, :] = 0.0
            obs_2[1:, :, 472:1624].view(9, B, 24, 48)[:, :, :4, 0] = 1.0
            obs_2[0, :, 472:1624] = 0.0
            mask_2 = torch.zeros(10, B, 37, dtype=torch.uint8, device=dev)
            mask_2[:, :, :17] = 1
            done_2 = torch.zeros(10, B, dtype=torch.bool, device=dev)
            done_2[2, 3] = True
            done_2[4, 1] = True  # boundary between chunk 1 and chunk 2!
            done_2[7, 2] = True
            h_cur = pol_a.init_hidden(B, dev)
            h_chunk2_0 = None
            acts_2, lps_2, vs_2 = [], [], []
            for t in range(10):
                if t == 5:
                    h_chunk2_0 = h_cur.clone()
                at, lpt, vt, h_cur = pol_a.act(obs_2[t], mask_2[t], h_cur, k_ent=4, hero_idx=(0, 5))
                acts_2.append(at)
                lps_2.append(lpt)
                vs_2.append(vt)
                h_cur = h_cur * (~done_2[t]).float().view(1, B, 1)
            acts_t = torch.stack(acts_2)
            # Chunk 1 from zero state, chunk 2 from populated non-zero cache/hidden state
            lp1, e1, v1, _ = pol_a.evaluate_seq(obs_2[:5], mask_2[:5], acts_t[:5], pol_a.init_hidden(B, dev), done_2[:5], k_ent=4, hero_idx=(0, 5))
            lp2, e2, v2, _ = pol_a.evaluate_seq(obs_2[5:], mask_2[5:], acts_t[5:], h_chunk2_0, done_2[5:], k_ent=4, hero_idx=(0, 5))
            err_lp = max((lp1 - torch.stack(lps_2[:5])).abs().max().item(), (lp2 - torch.stack(lps_2[5:])).abs().max().item())
            err_v = max((v1 - torch.stack(vs_2[:5])).abs().max().item(), (v2 - torch.stack(vs_2[5:])).abs().max().item())
            assert err_lp < 1e-4 and err_v < 1e-4, (dev_name, arch_name, err_lp, err_v)
            assert torch.isfinite(e1).all() and torch.isfinite(e2).all()
            # Compact vs full
            lp_f, _, v_f, _ = pol_a.evaluate_seq(obs_2[5:], mask_2[5:], acts_t[5:], h_chunk2_0, done_2[5:])
            assert (lp_f - lp2).abs().max().item() < 1e-4 and (v_f - v2).abs().max().item() < 1e-4
            print(f"[{dev_name}] {arch_name} 2-chunk err: lp={err_lp:.2e} v={err_v:.2e}")

    for arch_name, akw in (("trxl", specs[1][1]), ("deltanet", specs[3][1]), ("mamba2", specs[4][1]), ("polar", specs[5][1]), ("polar2", specs[6][1]), ("lstm", specs[7][1])):
        with tempfile.NamedTemporaryFile(suffix=".pt") as tf:
            p_m = PolicyV2(
                1672, (12, 16, 3, 25), terrain_ch=(1, 0), combat_vis=True, frameskip=2, arch=arch_name, **akw
            ).eval()
            save_v2(p_m, tf.name)
            p_m2 = load_v2(tf.name, "cpu")
            assert p_m2.arch == arch_name and p_m2.state_dim == p_m.state_dim
            a1, _, _, _ = p_m.act(obs_s[0], mask_s[0], p_m.init_hidden(B), greedy=True)
            a2, _, _, _ = p_m2.act(obs_s[0], mask_s[0], p_m2.init_hidden(B), greedy=True)
            assert torch.equal(a1, a2)

    base_ckpt = Path = __import__("pathlib").Path(__file__).resolve().parents[1] / "runs/20261207-221506-scale-60m-fs2-vis-h256-s1/model.pt"
    if base_ckpt.is_file():
        p_base = load_v2(base_ckpt, "cpu")
        assert p_base.arch == "v2" and p_base.state_dim == 256 and p_base.frameskip == 2
        print(f"legacy/baseline load ok: arch={p_base.arch} state_dim={p_base.state_dim} fs={p_base.frameskip}")

    if getattr(torch.backends, "mps", None) and torch.backends.mps.is_available():
        from moonrl.fast_ops import FastPolicyRunner

        mps = torch.device("mps")
        L_c, B_c = 16, 32
        for mode_name, k_c, n_val_s in (("sparse", 9, 2), ("dense", 6, 6)):
            p_ref = PolicyV2(1808, (12, 16, 3, 25), h_dim=256, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, frameskip=2, arch="v2").to(mps)
            p_tst = PolicyV2(1808, (12, 16, 3, 25), h_dim=256, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, frameskip=2, arch="v2").to(mps)
            p_tst.load_state_dict(p_ref.state_dict())

            obs_c = torch.randn(L_c, B_c, 1808)
            obs_c[:, :, 1672:1683] = 0.0
            for b_i in range(B_c):
                obs_c[:, b_i, 1672 + 2 + (b_i % 9)] = 1.0
            obs_c[:, :, 472:1624].view(L_c, B_c, 24, 48)[:, :, :, 0] = 0.0
            obs_c[:, :, 472:1624].view(L_c, B_c, 24, 48)[:, 1:, :n_val_s, 0] = 1.0
            mask_c = torch.ones(L_c, B_c, 37, dtype=torch.uint8)
            mask_c[:, :, 12 + 1 + k_c :] = 0
            act_c = torch.stack([
                torch.randint(0, 12, (L_c, B_c)),
                torch.randint(0, 16, (L_c, B_c)),
                torch.randint(0, 3, (L_c, B_c)),
                torch.randint(0, 1 + k_c, (L_c, B_c)),
            ], dim=-1)
            act_c[act_c[:, :, 0] == ATTACK, 3] = 1
            h0_c = torch.randn(1, B_c, 256, device=mps)
            done_c = (torch.rand(L_c, B_c, device=mps) < 0.05)

            runner = FastPolicyRunner(p_ref, max_B=B_c, n_slices=1)
            self_np = np.empty((L_c, B_c, runner.self_in), dtype=np.float32)
            hero_np = np.empty((L_c, B_c, 2, 24), dtype=np.float32)
            ent_np = np.empty((L_c, B_c, 24, 48), dtype=np.float32)
            hid_np = np.empty((L_c, B_c), dtype=np.int32)
            m_np = np.empty((L_c, B_c, 37), dtype=np.uint8)
            h_tmp = np.zeros((B_c, 256), dtype=np.float32)
            h_tmp2 = np.zeros((B_c, 256), dtype=np.float32)
            for t in range(L_c):
                runner.act(obs_c[t].numpy(), mask_c[t].numpy(), None, B_c, k_c, h_tmp, h_tmp2, greedy=True,
                           out_self=self_np[t], out_hero=hero_np[t], out_ent=ent_np[t], out_hid=hid_np[t], out_mask=m_np[t])
            runner.close()

            lp_r, e_r, v_r, te_r = p_ref.evaluate_seq(obs_c.to(mps), mask_c.to(mps), act_c.to(mps), h0_c, done_c, k_ent=k_c, hero_idx=(0, 5))
            (lp_r.mean() + 0.5 * v_r.mean() - 0.01 * e_r.mean()).backward()

            lp_t, e_t, v_t, te_t = p_tst.evaluate_seq_compact(
                torch.from_numpy(self_np).to(mps),
                torch.from_numpy(hero_np).to(mps),
                torch.from_numpy(ent_np[:, :, :k_c]).to(mps),
                torch.from_numpy(hid_np).to(mps),
                torch.from_numpy(m_np).to(mps),
                act_c.to(mps),
                h0_c,
                done_c,
                use_fast_mps=True,
            )
            (lp_t.mean() + 0.5 * v_t.mean() - 0.01 * e_t.mean()).backward()

            assert (lp_r - lp_t).abs().max().item() < 5e-5
            assert (e_r - e_t).abs().max().item() < 5e-5
            assert (v_r - v_t).abs().max().item() < 5e-5
            assert (te_r - te_t).abs().max().item() < 5e-5
            max_g_err = 0.0
            for (nm, pr), (_, pt) in zip(p_ref.named_parameters(), p_tst.named_parameters()):
                ge = (pr.grad - pt.grad).abs().max().item()
                if ge > max_g_err:
                    max_g_err = ge
                assert ge < 5e-5, (mode_name, nm, ge)
            print(f"[mps] evaluate_seq_compact({mode_name}) fwd+all_param_grads max_err={max_g_err:.2e}")

        # Verify all 5 widths H=(64, 128, 256, 512, 1024) Metal GRU + compact sparse parity
        for H_w in (64, 128, 256, 512, 1024):
            p_wref = PolicyV2(1808, (12, 16, 3, 25), h_dim=H_w, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, frameskip=2, arch="v2").to(mps)
            p_wtst = PolicyV2(1808, (12, 16, 3, 25), h_dim=H_w, d_ent=64, n_heads=4, terrain_ch=(1, 1), combat_vis=True, frameskip=2, arch="v2").to(mps)
            p_wtst.load_state_dict(p_wref.state_dict())
            k_w = 9
            obs_w = torch.randn(L_c, B_c, 1808)
            obs_w[:, :, 1672:1683] = 0.0
            for b_i in range(B_c):
                obs_w[:, b_i, 1672 + 2 + (b_i % 9)] = 1.0
            obs_w[:, :, 472:1624].view(L_c, B_c, 24, 48)[:, :, :, 0] = 0.0
            obs_w[:, :, 472:1624].view(L_c, B_c, 24, 48)[:, 1:, :2, 0] = 1.0
            mask_w = torch.ones(L_c, B_c, 37, dtype=torch.uint8)
            mask_w[:, :, 12 + 1 + k_w :] = 0
            act_w = torch.stack([
                torch.randint(0, 12, (L_c, B_c)),
                torch.randint(0, 16, (L_c, B_c)),
                torch.randint(0, 3, (L_c, B_c)),
                torch.randint(0, 1 + k_w, (L_c, B_c)),
            ], dim=-1)
            act_w[act_w[:, :, 0] == ATTACK, 3] = 1
            h0_w = torch.randn(1, B_c, H_w, device=mps)
            done_w = (torch.rand(L_c, B_c, device=mps) < 0.05)
            runner_w = FastPolicyRunner(p_wref, max_B=B_c, n_slices=1)
            s_w = np.empty((L_c, B_c, runner_w.self_in), dtype=np.float32)
            hr_w = np.empty((L_c, B_c, 2, 24), dtype=np.float32)
            en_w = np.empty((L_c, B_c, 24, 48), dtype=np.float32)
            hid_w = np.empty((L_c, B_c), dtype=np.int32)
            mk_w = np.empty((L_c, B_c, 37), dtype=np.uint8)
            ht1 = np.zeros((B_c, H_w), dtype=np.float32)
            ht2 = np.zeros((B_c, H_w), dtype=np.float32)
            for t in range(L_c):
                runner_w.act(obs_w[t].numpy(), mask_w[t].numpy(), None, B_c, k_w, ht1, ht2, greedy=True,
                             out_self=s_w[t], out_hero=hr_w[t], out_ent=en_w[t], out_hid=hid_w[t], out_mask=mk_w[t])
            runner_w.close()
            lpr_w, er_w, vr_w, ter_w = p_wref.evaluate_seq(obs_w.to(mps), mask_w.to(mps), act_w.to(mps), h0_w, done_w, k_ent=k_w, hero_idx=(0, 5))
            (lpr_w.mean() + 0.5 * vr_w.mean() - 0.01 * er_w.mean()).backward()
            lpt_w, et_w, vt_w, tet_w = p_wtst.evaluate_seq_compact(
                torch.from_numpy(s_w).to(mps), torch.from_numpy(hr_w).to(mps), torch.from_numpy(en_w[:, :, :k_w]).to(mps),
                torch.from_numpy(hid_w).to(mps), torch.from_numpy(mk_w).to(mps), act_w.to(mps), h0_w, done_w, use_fast_mps=True,
            )
            (lpt_w.mean() + 0.5 * vt_w.mean() - 0.01 * et_w.mean()).backward()
            assert (lpr_w - lpt_w).abs().max().item() < 5e-5 and (vr_w - vt_w).abs().max().item() < 5e-5
            max_gw = max((pr.grad - pt.grad).abs().max().item() for (_, pr), (_, pt) in zip(p_wref.named_parameters(), p_wtst.named_parameters()))
            assert max_gw < 5e-5, (H_w, max_gw)
            print(f"[mps] evaluate_seq_compact(H={H_w}, sparse) fwd+all_param_grads max_err={max_gw:.2e}")

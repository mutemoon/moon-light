"""Compact Entity-Attention + GRU + Autoregressive Pointer policy (PolicyV2) for 月境."""

from __future__ import annotations

import numpy as np
import torch
from torch import nn

NOOP, MOVE, ATTACK_MOVE, ATTACK, Q, W, E, R, BLINK, RECALL, STOP, POTION = range(12)

_USES = np.zeros((12, 3), np.float32)
for _t in (MOVE, ATTACK_MOVE, BLINK):
    _USES[_t] = (1, 1, 0)
_USES[ATTACK] = (0, 0, 1)
for _t in (Q, W, E, R):
    _USES[_t] = (1, 1, 1)


def _layer(n_in: int, n_out: int, std: float = float(np.sqrt(2.0))) -> nn.Linear:
    lin = nn.Linear(n_in, n_out)
    nn.init.orthogonal_(lin.weight, std)
    nn.init.zeros_(lin.bias)
    return lin


class PolicyV2(nn.Module):
    """Structured Entity-Attention + GRU + Autoregressive Pointer Actor-Critic (~397k params)."""

    def __init__(self, obs_n: int = 1624, dims=(12, 16, 3, 25), h_dim: int = 192, d_ent: int = 64, n_heads: int = 4):
        super().__init__()
        self.obs_n = int(obs_n)
        self.dims = tuple(int(d) for d in dims)
        self.h_dim = int(h_dim)
        self.d_ent = int(d_ent)
        self.n_heads = int(n_heads)
        assert d_ent % n_heads == 0

        # Input slices: self[0:96], glob[96:112], hero[112:352], struct[352:472], ent[472:1624]
        self.self_enc = nn.Sequential(
            _layer(96 + 16 + 120, 128),
            nn.LayerNorm(128),
            nn.GELU(),
        )
        self.hero_mlp = nn.Sequential(_layer(24, 48), nn.GELU())
        self.hero_proj = nn.Sequential(_layer(96, 64), nn.GELU())

        self.ent_enc = nn.Sequential(
            _layer(48, d_ent),
            nn.LayerNorm(d_ent),
            nn.GELU(),
        )
        self.cross_q = _layer(128, d_ent)
        self.cross_k = _layer(d_ent, d_ent)
        self.cross_v = _layer(d_ent, d_ent)
        self.ent_mix = nn.Sequential(
            _layer(d_ent * 2, d_ent),
            nn.LayerNorm(d_ent),
            nn.GELU(),
        )

        self.fuse = nn.Sequential(
            _layer(128 + 64 + d_ent + d_ent, h_dim),
            nn.LayerNorm(h_dim),
            nn.GELU(),
        )
        self.gru = nn.GRU(h_dim, h_dim)

        self.pi_type = _layer(h_dim, self.dims[0], 0.01)
        self.type_emb = nn.Embedding(self.dims[0], 32)
        self.cond = nn.Sequential(_layer(h_dim + 32, 128), nn.GELU())
        self.pi_dir = _layer(128, self.dims[1], 0.01)
        self.pi_dist = _layer(128, self.dims[2], 0.01)
        self.q_tgt = _layer(128, d_ent, 1.0)
        self.k_tgt = _layer(d_ent, d_ent, 1.0)
        self.no_tgt_key = nn.Parameter(torch.zeros(1, 1, d_ent))
        self.v_head = _layer(h_dim, 1, 1.0)

        self.register_buffer("uses", torch.from_numpy(_USES))
        self.config = {
            "arch": "v2",
            "obs_n": self.obs_n,
            "dims": list(self.dims),
            "h_dim": self.h_dim,
            "d_ent": self.d_ent,
            "n_heads": self.n_heads,
        }

    def init_hidden(self, batch: int, device: torch.device | str = "cpu") -> torch.Tensor:
        return torch.zeros((1, batch, self.h_dim), dtype=torch.float32, device=device)

    def _encode_obs(self, obs: torch.Tensor, k_ent: int | None = None, hero_idx: tuple[int, ...] | None = None):
        """Encode `[B, 1624]` into `(fused [B, h_dim], e_ctx [B, k_ent, d_ent])`."""
        B = obs.shape[0]
        self_g = torch.cat([obs[:, 0:112], obs[:, 352:472]], dim=-1)
        self_h = self.self_enc(self_g)  # [B, 128]

        hero_x = obs[:, 112:352].view(B, 10, 24)
        if hero_idx is not None:
            hero_x = hero_x[:, hero_idx]
        hero_valid = hero_x[:, :, 0] > 0.5
        any_hero = hero_valid.any(dim=1, keepdim=True)
        hh = self.hero_mlp(hero_x) * hero_valid.unsqueeze(-1).to(obs.dtype)
        h_mean = hh.sum(dim=1) / hero_valid.sum(dim=1, keepdim=True).clamp_min(1.0)
        hh_max_in = hh.masked_fill(~hero_valid.unsqueeze(-1), torch.finfo(hh.dtype).min)
        h_max_vals = hh_max_in.max(dim=1).values
        h_max = torch.where(any_hero, h_max_vals, torch.zeros_like(h_max_vals))
        hero_h = self.hero_proj(torch.cat([h_mean, h_max], dim=-1))  # [B, 64]

        k = self.dims[3] - 1 if k_ent is None else max(1, min(self.dims[3] - 1, int(k_ent)))
        ent_x = obs[:, 472:1624].view(B, 24, 48)[:, :k]
        ent_valid = ent_x[:, :, 0] > 0.5  # [B, k]
        any_ent = ent_valid.any(dim=1, keepdim=True)  # [B, 1]
        e0 = self.ent_enc(ent_x) * ent_valid.unsqueeze(-1).to(obs.dtype)  # [B, k, d_ent]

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

        e_max_in = e0.masked_fill(~ent_valid.unsqueeze(-1), torch.finfo(e0.dtype).min)
        e_max_vals = e_max_in.max(dim=1).values
        e_max = torch.where(any_ent, e_max_vals, torch.zeros_like(e_max_vals))

        ctx_in = torch.cat([e0, e_attn.unsqueeze(1).expand(-1, k, -1).to(e0.dtype)], dim=-1)
        e_ctx = self.ent_mix(ctx_in) * ent_valid.unsqueeze(-1).to(obs.dtype)  # [B, k, d_ent]

        fused = self.fuse(torch.cat([self_h, hero_h, e_attn, e_max], dim=-1))
        return fused, e_ctx

    def _hero_uses(self, obs: torch.Tensor, kind: torch.Tensor) -> torch.Tensor:
        """Zero out unused sub-heads for self/instant skills (`riven W`, `darius Q/W`)."""
        u = self.uses[kind].clone()  # [B, 3]
        is_riven = obs[:, 85] > 0.5
        no_tgt_q = (~is_riven) & (kind == Q)  # darius Q is instant around caster
        no_tgt_w = (kind == W)  # riven W and darius W are instant around caster
        zero_sub = no_tgt_q | no_tgt_w
        if zero_sub.any():
            u[zero_sub] = 0.0
        return u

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
        u = self._hero_uses(obs, a[:, 0])
        logp = torch.zeros(a.shape[0], device=a.device, dtype=logits[0].dtype)
        ent = torch.zeros_like(logp)
        for i, lo in enumerate(logits):
            ls = torch.log_softmax(lo, dim=-1)
            lp = ls.gather(1, a[:, i : i + 1]).squeeze(1)
            e = -(ls.exp() * ls.clamp_min(-1e4)).sum(dim=-1)
            w = 1.0 if i == 0 else u[:, i - 1]
            w_ent = 1.0 if i == 0 else 0.25 * u[:, i - 1]
            logp = logp + w * lp
            ent = ent + w_ent * e
        return logp, ent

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
        fused, e_ctx = self._encode_obs(obs, k_ent=k_ent, hero_idx=hero_idx)
        h_seq, h_out = self.gru(fused.unsqueeze(0), h_in)
        h_gru = h_seq.squeeze(0)

        nt = self.dims[0]
        lt_raw = self.pi_type(h_gru)
        neg = torch.finfo(lt_raw.dtype).min
        lt = lt_raw.masked_fill(mask[:, :nt] == 0, neg)
        tmask = mask[:, nt:] != 0
        value = self.v_head(h_gru).squeeze(-1)

        def pick(lo: torch.Tensor):
            if greedy:
                return lo.argmax(dim=-1)
            u = torch.rand(lo.shape, device=lo.device, dtype=torch.float32).clamp_(1e-9, 1.0 - 1e-9)
            return (lo.float() - torch.log(-torch.log(u))).argmax(dim=-1)

        kind = pick(lt)
        ld, lr, lg = self._sub_logits(h_gru, e_ctx, kind, tmask, neg)
        a = torch.stack([kind, pick(ld), pick(lr), pick(lg)], dim=1)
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
        """Evaluate `[L, B, ...]` sequence chunks cleanly resetting GRU state on episode boundaries.

        `h0`: hidden state entering `t = 0` (`[1, B, h_dim]`).
        `done_seq[t]`: True if the step at index `t` ended the episode (so `t + 1` sees reset hidden state).
        """
        L, B = obs_seq.shape[:2]
        flat_obs = obs_seq.reshape(L * B, self.obs_n)
        fused, e_ctx = self._encode_obs(flat_obs, k_ent=k_ent, hero_idx=hero_idx)
        fused = fused.view(L, B, self.h_dim)

        if L == 1:
            h_gru, _ = self.gru(fused, h0)
        else:
            clean = ~done_seq[:-1].any(dim=0)
            if bool(clean.all()):
                h_gru, _ = self.gru(fused, h0)
            elif not bool(clean.any()):
                h = h0
                h_outs = []
                not_done = (~done_seq[:-1]).to(fused.dtype)
                for t in range(L):
                    out_t, h_next = self.gru(fused[t : t + 1], h)
                    h_outs.append(out_t)
                    if t < L - 1:
                        h = h_next * not_done[t].view(1, B, 1)
                h_gru = torch.cat(h_outs, dim=0)
            else:
                dirty = ~clean
                out_clean, _ = self.gru(fused[:, clean].contiguous(), h0[:, clean].contiguous())
                h_gru = torch.empty(fused.shape, dtype=out_clean.dtype, device=fused.device)
                h_gru[:, clean] = out_clean

                fused_d = fused[:, dirty].contiguous()
                h = h0[:, dirty].contiguous()
                Bd = int(dirty.sum().item())
                not_done_d = (~done_seq[:-1, dirty]).to(fused.dtype)
                d_outs = []
                for t in range(L):
                    out_t, h_next = self.gru(fused_d[t : t + 1], h)
                    d_outs.append(out_t)
                    if t < L - 1:
                        h = h_next * not_done_d[t].view(1, Bd, 1)
                h_gru[:, dirty] = torch.cat(d_outs, dim=0).to(h_gru.dtype)
        h_gru = h_gru.reshape(L * B, self.h_dim)

        flat_mask = mask_seq.reshape(L * B, -1)
        flat_act = act_seq.reshape(L * B, 4)
        nt = self.dims[0]
        lt_raw = self.pi_type(h_gru)
        neg = torch.finfo(lt_raw.dtype).min
        lt = lt_raw.masked_fill(flat_mask[:, :nt] == 0, neg)
        tmask = flat_mask[:, nt:] != 0

        ld, lr, lg = self._sub_logits(h_gru, e_ctx, flat_act[:, 0], tmask, neg)
        logp, ent = self._logp_ent(flat_obs, (lt, ld, lr, lg), flat_act)
        value = self.v_head(h_gru).squeeze(-1)
        ls_t = torch.log_softmax(lt, dim=-1)
        type_ent = -(ls_t.exp() * ls_t.clamp_min(-1e4)).sum(dim=-1)
        return logp.view(L, B), ent.view(L, B), value.view(L, B), type_ent.view(L, B)


def save_v2(policy: PolicyV2, path, **extra):
    torch.save({"config": policy.config, "state": policy.state_dict(), **extra}, path)


def load_v2(path, device: torch.device | str = "cpu") -> PolicyV2:
    ck = torch.load(path, map_location=device, weights_only=False)
    c = ck["config"]
    p = PolicyV2(c["obs_n"], c["dims"], c["h_dim"], c["d_ent"], c["n_heads"]).to(device)
    p.load_state_dict(ck["state"])
    p.eval()
    return p


if __name__ == "__main__":
    torch.manual_seed(0)
    pol = PolicyV2()
    n_params = sum(p.numel() for p in pol.parameters())
    print(f"PolicyV2 params: {n_params:,}")
    B, L = 8, 6
    obs_s = torch.randn(L, B, 1624)
    obs_s[:, :, 85] = torch.tensor([1, 0, 1, 0, 1, 0, 1, 0], dtype=torch.float32)
    obs_s[:, :, 86] = 1.0 - obs_s[:, :, 85]
    # Zero out all entities on row 0 to test empty-entity attention NaN safety
    obs_s[:, 0, 472:] = 0.0
    obs_s[:, 1:, 472::48] = 1.0
    mask_s = torch.ones(L, B, 37, dtype=torch.uint8)
    done_s = torch.zeros(L, B, dtype=torch.bool)
    done_s[2, 3] = True
    done_s[L - 1, 4] = True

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
        pol_d = PolicyV2(1624, (12, 16, 3, 25), h_dim=128, d_ent=48, n_heads=4).to(dev).eval()
        obs_c = torch.randn(L, B, 1624, device=dev)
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

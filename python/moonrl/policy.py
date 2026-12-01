"""Masked MultiDiscrete actor-critic for MoonEnv (torch).

Heads: type (12) · direction (16) · distance (3) · target (1 + ent_k). The type and target heads use
`env.action_masks`; the target is sampled after the type, so `attack` never picks "no target". A head the chosen
type ignores (direction for `attack`, target for `move`, everything for `noop`) adds nothing to the log-prob or
the entropy, so it gets no gradient noise.
"""

from __future__ import annotations

import numpy as np
import torch
from torch import nn

# action types, in env order
NOOP, MOVE, ATTACK_MOVE, ATTACK, Q, W, E, R, BLINK, RECALL, STOP, POTION = range(12)

# which heads matter for each type: (direction, distance, target)
_USES = np.zeros((12, 3), np.float32)
for _t in (MOVE, ATTACK_MOVE, BLINK):
    _USES[_t] = (1, 1, 0)
_USES[ATTACK] = (0, 0, 1)
for _t in (Q, W, E, R):
    _USES[_t] = (1, 1, 1)


def _layer(n_in, n_out, std=np.sqrt(2)):
    lin = nn.Linear(n_in, n_out)
    nn.init.orthogonal_(lin.weight, std)
    nn.init.zeros_(lin.bias)
    return lin


class Policy(nn.Module):
    def __init__(self, obs_n: int, dims=(12, 16, 3, 25), hidden: int = 256, layers: int = 2):
        super().__init__()
        self.dims = tuple(int(d) for d in dims)
        mods, n = [], obs_n
        for _ in range(layers):
            mods += [_layer(n, hidden), nn.ReLU()]
            n = hidden
        self.trunk = nn.Sequential(*mods)
        self.pi = _layer(n, sum(self.dims), 0.01)
        self.v = _layer(n, 1, 1.0)
        self.register_buffer("uses", torch.from_numpy(_USES))
        self.config = {"obs_n": obs_n, "dims": list(self.dims), "hidden": hidden, "layers": layers}

    def _heads(self, obs, mask):
        h = self.trunk(obs)
        logits = torch.split(self.pi(h), self.dims, dim=1)
        nt = self.dims[0]
        neg = torch.finfo(logits[0].dtype).min
        lt = logits[0].masked_fill(mask[:, :nt] == 0, neg)
        return lt, logits[1], logits[2], logits[3], mask[:, nt:] != 0, self.v(h).squeeze(1), neg

    @staticmethod
    def _target_mask(tmask, kind):
        tmask = tmask.clone()
        tmask[:, 0] &= kind != ATTACK
        return tmask

    @torch.no_grad()
    def act(self, obs, mask, greedy: bool = False):
        lt, ld, lr, lg, tmask, value, neg = self._heads(obs, mask)

        def pick(lo):
            if greedy:
                return lo.argmax(1)
            u = torch.rand_like(lo).clamp_(1e-9, 1 - 1e-9)
            return (lo - torch.log(-torch.log(u))).argmax(1)

        kind = pick(lt)
        lg = lg.masked_fill(~self._target_mask(tmask, kind), neg)
        a = torch.stack([kind, pick(ld), pick(lr), pick(lg)], 1)
        logp, _ = self._logp_ent((lt, ld, lr, lg), a)
        return a, logp, value

    def _logp_ent(self, logits, a):
        u = self.uses[a[:, 0]]
        logp = torch.zeros(a.shape[0], device=a.device)
        ent = torch.zeros_like(logp)
        for i, lo in enumerate(logits):
            ls = torch.log_softmax(lo, 1)
            lp = ls.gather(1, a[:, i : i + 1]).squeeze(1)
            p = ls.exp()
            e = -(p * ls.clamp_min(-1e4)).sum(1)
            w = 1.0 if i == 0 else u[:, i - 1]
            logp = logp + w * lp
            ent = ent + w * e
        return logp, ent

    def evaluate(self, obs, mask, a):
        lt, ld, lr, lg, tmask, value, neg = self._heads(obs, mask)
        lg = lg.masked_fill(~self._target_mask(tmask, a[:, 0]), neg)
        logp, ent = self._logp_ent((lt, ld, lr, lg), a)
        type_ent = -(torch.softmax(lt, 1) * torch.log_softmax(lt, 1).clamp_min(-1e4)).sum(1)
        return logp, ent, value, type_ent


def save(policy: Policy, path, **extra):
    torch.save({"config": policy.config, "state": policy.state_dict(), **extra}, path)


def load(path) -> Policy:
    ck = torch.load(path, map_location="cpu", weights_only=False)
    c = ck["config"]
    p = Policy(c["obs_n"], c["dims"], c["hidden"], c["layers"])
    p.load_state_dict(ck["state"])
    p.eval()
    return p

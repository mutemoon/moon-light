import { type Env, limiterOf } from "../env.ts";
import { DomainError } from "./errors.ts";

export interface Limit {
  burst: number;
  perMinute: number;
}

export class Limiter {
  private tokens: number | null = null;
  private at = 0;

  take(limit: Limit, now: number): number {
    const refill = ((now - this.at) / 60_000) * limit.perMinute;
    const tokens = this.tokens === null ? limit.burst : Math.min(limit.burst, this.tokens + refill);
    this.at = now;
    this.tokens = tokens >= 1 ? tokens - 1 : tokens;
    return tokens >= 1 ? 0 : Math.ceil(((1 - tokens) / limit.perMinute) * 60_000);
  }
}

export function enforce(env: Env, key: string, limit: Limit): void {
  const wait = limiterOf(env, key).take(limit, Date.now());
  if (wait > 0) throw new DomainError("rate_limited", wait);
}

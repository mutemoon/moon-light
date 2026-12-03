import type { ErrorCode } from "@moon/proto/gen";

const STATUS = {
  bad_request: 400,
  unauthorized: 401,
  forbidden: 403,
  not_found: 404,
  conflict: 409,
  rate_limited: 429,
  version_mismatch: 426,
  unavailable: 503,
} as const satisfies Record<ErrorCode, number>;

const PREFIX = "moon:";

export class DomainError extends Error {
  readonly code: ErrorCode;
  readonly retryAfterMs: number | null;

  constructor(code: ErrorCode, retryAfterMs: number | null = null) {
    super(`${PREFIX}${code}`);
    this.name = "DomainError";
    this.code = code;
    this.retryAfterMs = retryAfterMs;
  }

  get status() {
    return STATUS[this.code];
  }
}

const isCode = (code: string): code is ErrorCode => Object.hasOwn(STATUS, code);

export function domainErrorOf(error: unknown): DomainError | null {
  if (error instanceof DomainError) return error;
  if (!(error instanceof Error)) return null;
  const at = error.message.indexOf(PREFIX);
  if (at < 0) return null;
  const code = error.message.slice(at + PREFIX.length);
  return isCode(code) ? new DomainError(code) : null;
}

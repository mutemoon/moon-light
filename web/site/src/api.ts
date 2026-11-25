import { useCallback, useState } from "react";
import type { ErrorCode, Routes } from "@moon/proto/gen";
import { call, CallError } from "@moon/proto/runtime";

const BASE = import.meta.env.BASE_URL.replace(/\/$/, "");

export const api = <K extends keyof Routes>(name: K, req: Routes[K]["req"]) => call(BASE, name, req);

const TEXT: Record<ErrorCode, string> = {
  bad_request: "填写的内容不符合要求",
  unauthorized: "邮箱或密码不对，或者登录已过期",
  forbidden: "没有权限：密码不对，或邮箱还没验证",
  not_found: "找不到：可能已过期或不存在",
  conflict: "冲突了：名字被占用，或者你已经在房间、队列或对局里",
  rate_limited: "操作太频繁，稍等一会儿再试",
  version_mismatch: "版本不一致，请刷新页面",
  unavailable: "暂时没有可用的对局服务器",
};

const FIELD: Record<string, string> = { email: "邮箱格式不对", password: "密码至少 10 位", name: "名字 2 到 16 个字，只能用文字、数字和下划线", code: "房间码是 6 位" };

export function explain(error: unknown): string {
  if (!(error instanceof CallError)) return "连不上服务器";
  if (error.error !== null) return TEXT[error.error.code];
  const field = /request .*\$\.(\w+)/.exec(error.message)?.[1];
  return (field === undefined ? undefined : FIELD[field]) ?? "填写的内容不符合要求";
}

export function useAction(): { busy: boolean; error: string | null; run: (work: () => Promise<unknown>) => void } {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const run = useCallback((work: () => Promise<unknown>) => {
    setBusy(true);
    setError(null);
    work()
      .catch((e: unknown) => setError(explain(e)))
      .finally(() => setBusy(false));
  }, []);
  return { busy, error, run };
}

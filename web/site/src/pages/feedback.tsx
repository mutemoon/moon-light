import type { FeedbackCategory, FeedbackReceipt } from "@moon/proto/gen";
import { CheckCircle2, Send } from "lucide-react";
import { type FormEvent, useState } from "react";
import { api, useAction } from "../api.ts";
import { link } from "../router.ts";
import { ObsidianCard, SectionHeader } from "../ui/obsidian.tsx";

const CATEGORIES: readonly { id: FeedbackCategory; label: string }[] = [
  { id: "bug", label: "缺陷" },
  { id: "feel", label: "手感" },
  { id: "balance", label: "平衡" },
  { id: "idea", label: "建议" },
] as const;

export function Feedback() {
  const { busy, error, run } = useAction();
  const [category, setCategory] = useState<FeedbackCategory>("feel");
  const [message, setMessage] = useState("");
  const [contact, setContact] = useState("");
  const [receipt, setReceipt] = useState<FeedbackReceipt | null>(null);

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    run(async () => {
      const res = await api("feedback", {
        category,
        message: message.trim(),
        contact: contact.trim().length > 0 ? contact.trim() : null,
        context: "web:/feedback",
      });
      setReceipt(res);
    });
  }

  return (
    <div className="bg-obs-bg py-12 sm:py-16">
      <div className="mx-auto max-w-2xl px-4 sm:px-6 lg:px-8">
        <SectionHeader title="反馈" />

        {receipt !== null ? (
          <ObsidianCard className="mt-6" accent>
            <div className="p-8 text-center">
              <span className="mx-auto inline-flex h-12 w-12 items-center justify-center border border-good/55 bg-good/15 text-good">
                <CheckCircle2 className="h-6 w-6" />
              </span>
              <h2 className="mt-4 font-serif text-2xl font-bold text-text">已收到</h2>
              <p className="mt-2 font-mono text-xs text-obs-accent-hi">{receipt.id}</p>
              <div className="mt-6 flex flex-wrap justify-center gap-3">
                <button
                  type="button"
                  onClick={() => {
                    setReceipt(null);
                    setMessage("");
                  }}
                  className="cursor-pointer bg-gradient-to-b from-obs-accent-hi to-obs-accent px-5 py-2.5 text-xs font-bold text-obs-bg"
                >
                  继续反馈
                </button>
                <a
                  {...link("/")}
                  className="border border-obs-rim bg-obs-top px-5 py-2.5 text-xs font-medium text-text hover:border-obs-rim-hi"
                >
                  返回首页
                </a>
              </div>
            </div>
          </ObsidianCard>
        ) : (
          <ObsidianCard className="mt-6" accent>
            <form onSubmit={submit} className="p-6 sm:p-8" noValidate>
              <div className="grid grid-cols-4 gap-2">
                {CATEGORIES.map((item) => {
                  const active = category === item.id;
                  return (
                    <button
                      key={item.id}
                      type="button"
                      onClick={() => setCategory(item.id)}
                      className={`cursor-pointer border py-2.5 text-center text-sm font-medium transition ${
                        active
                          ? "border-obs-accent bg-obs-accent/15 text-obs-accent-hi"
                          : "border-obs-rim bg-obs-bg/75 text-dim hover:border-obs-rim-hi hover:text-text"
                      }`}
                    >
                      {item.label}
                    </button>
                  );
                })}
              </div>

              <label className="mt-6 block">
                <div className="mb-1.5 flex items-center justify-between text-xs">
                  <span className="font-medium text-text">内容</span>
                  <span className="font-mono text-dim">{message.length} / 400</span>
                </div>
                <textarea
                  value={message}
                  onChange={(event) => setMessage(event.target.value)}
                  rows={5}
                  maxLength={400}
                  required
                  placeholder="4 至 400 字"
                  className="w-full border border-obs-rim bg-obs-bg p-3.5 text-sm leading-relaxed text-text placeholder:text-dim/60 focus:border-obs-accent focus:outline-none"
                />
              </label>

              <label className="mt-5 block">
                <span className="mb-1.5 block text-xs font-medium text-text">联系方式（选填）</span>
                <input
                  type="text"
                  value={contact}
                  onChange={(event) => setContact(event.target.value)}
                  maxLength={80}
                  placeholder="邮箱 / QQ / 微信"
                  className="w-full border border-obs-rim bg-obs-bg px-3.5 py-2.5 text-sm text-text placeholder:text-dim/60 focus:border-obs-accent focus:outline-none"
                />
              </label>

              {error !== null && (
                <p role="alert" className="mt-4 border border-bad/50 bg-bad/10 px-4 py-2.5 text-xs text-bad">
                  {error}
                </p>
              )}

              <button
                type="submit"
                disabled={busy}
                className="mt-6 inline-flex w-full cursor-pointer items-center justify-center gap-2 bg-gradient-to-b from-obs-accent-hi to-obs-accent py-3 text-sm font-bold text-obs-bg transition [clip-path:polygon(10px_0,100%_0,100%_calc(100%-10px),calc(100%-10px)_100%,0_100%,0_10px)] hover:brightness-110 disabled:cursor-default disabled:opacity-50"
              >
                <Send className="h-4 w-4" />
                {busy ? "发送中..." : "提交"}
              </button>
            </form>
          </ObsidianCard>
        )}
      </div>
    </div>
  );
}

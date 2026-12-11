import { CheckCircle2, Eye, EyeOff, Lock, Mail, User, XCircle } from "lucide-react";
import { type FormEvent, type ReactNode, useEffect, useState } from "react";
import { api, useAction } from "../api.ts";
import { go, link } from "../router.ts";
import { ObsidianCard } from "../ui/obsidian.tsx";

const field = (form: FormData, name: string) => String(form.get(name) ?? "");

function AuthShell(props: { children: ReactNode }) {
  return (
    <div className="flex min-h-[calc(100vh-14rem)] items-center justify-center px-4 py-16">
      <div className="w-full max-w-md">{props.children}</div>
    </div>
  );
}

function Form(props: {
  title: string;
  action: string;
  submit: (form: FormData) => Promise<unknown>;
  children: ReactNode;
  foot?: ReactNode;
}) {
  const { busy, error, run } = useAction();
  const onSubmit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    run(() => props.submit(form));
  };
  return (
    <AuthShell>
      <ObsidianCard accent>
        <form onSubmit={onSubmit} noValidate className="p-7 sm:p-8">
          <h1 className="font-serif text-2xl font-bold text-text">{props.title}</h1>

          <div className="mt-6 space-y-4">{props.children}</div>

          {error !== null && (
            <p role="alert" className="mt-4 border border-bad/50 bg-bad/10 px-3.5 py-2.5 text-xs text-bad">
              {error}
            </p>
          )}

          <button
            disabled={busy}
            type="submit"
            className="mt-6 w-full cursor-pointer bg-gradient-to-b from-obs-accent-hi to-obs-accent py-3 text-sm font-bold text-obs-bg transition [clip-path:polygon(10px_0,100%_0,100%_calc(100%-10px),calc(100%-10px)_100%,0_100%,0_10px)] hover:brightness-110 disabled:cursor-default disabled:opacity-50"
          >
            {busy ? "处理中..." : props.action}
          </button>

          {props.foot !== undefined && (
            <div className="mt-5 border-t border-obs-rim/70 pt-4 text-xs text-dim">{props.foot}</div>
          )}
        </form>
      </ObsidianCard>
    </AuthShell>
  );
}

const Email = () => (
  <label className="block">
    <span className="mb-1.5 block text-xs font-medium text-text">邮箱</span>
    <div className="relative">
      <Mail className="pointer-events-none absolute top-1/2 left-3 h-4 w-4 -translate-y-1/2 text-dim" />
      <input
        name="email"
        type="email"
        autoComplete="email"
        required
        className="w-full border border-obs-rim bg-obs-bg py-2.5 pr-3 pl-9 text-sm text-text focus:border-obs-accent focus:outline-none"
      />
    </div>
  </label>
);

function Password(props: { fresh: boolean }) {
  const [visible, setVisible] = useState(false);
  return (
    <label className="block">
      <span className="mb-1.5 block text-xs font-medium text-text">密码</span>
      <div className="relative">
        <Lock className="pointer-events-none absolute top-1/2 left-3 h-4 w-4 -translate-y-1/2 text-dim" />
        <input
          name="password"
          type={visible ? "text" : "password"}
          autoComplete={props.fresh ? "new-password" : "current-password"}
          required
          className="w-full border border-obs-rim bg-obs-bg py-2.5 pr-10 pl-9 text-sm text-text focus:border-obs-accent focus:outline-none"
        />
        <button
          type="button"
          onClick={() => setVisible((prev) => !prev)}
          aria-label={visible ? "隐藏密码" : "显示密码"}
          className="absolute top-1/2 right-2.5 -translate-y-1/2 cursor-pointer text-dim hover:text-text"
        >
          {visible ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
        </button>
      </div>
      {props.fresh && <small className="mt-1.5 block text-xs text-dim">至少 10 位，一句话比一串符号好记</small>}
    </label>
  );
}

function Done(props: { title: string; failed?: boolean; children: ReactNode }) {
  return (
    <AuthShell>
      <ObsidianCard accent>
        <div className="p-8 text-center">
          <span
            className={`mx-auto inline-flex h-12 w-12 items-center justify-center border ${
              props.failed === true
                ? "border-bad/50 bg-bad/15 text-bad"
                : "border-good/50 bg-good/15 text-good"
            }`}
          >
            {props.failed === true ? <XCircle className="h-6 w-6" /> : <CheckCircle2 className="h-6 w-6" />}
          </span>
          <h1 className="mt-4 font-serif text-2xl font-bold text-text">{props.title}</h1>
          <p className="mt-2.5 text-sm leading-relaxed text-dim">{props.children}</p>
        </div>
      </ObsidianCard>
    </AuthShell>
  );
}

export function Login() {
  const submit = async (form: FormData) => {
    await api("login", { email: field(form, "email"), password: field(form, "password"), platform: "web" });
    go("/record");
  };
  return (
    <Form
      title="登录"
      action="登录"
      submit={submit}
      foot={
        <div className="flex items-center justify-between">
          <a {...link("/register")} className="text-sprout hover:text-obs-accent-hi">
            注册账号
          </a>
          <a {...link("/forgot")} className="hover:text-text">
            忘记密码
          </a>
        </div>
      }
    >
      <Email />
      <Password fresh={false} />
    </Form>
  );
}

export function Register() {
  const [sent, setSent] = useState(false);
  const submit = async (form: FormData) => {
    await api("register", { email: field(form, "email"), password: field(form, "password"), name: field(form, "name") });
    setSent(true);
  };
  if (sent) {
    return (
      <Done title="去邮箱看看">
        我们寄出了一封验证邮件。点开里面的链接，就可以在游戏里登录。
      </Done>
    );
  }
  return (
    <Form
      title="注册"
      action="注册"
      submit={submit}
      foot={
        <div className="flex items-center justify-between">
          <span>已有账号</span>
          <a {...link("/login")} className="text-sprout hover:text-obs-accent-hi">
            去登录
          </a>
        </div>
      }
    >
      <Email />
      <label className="block">
        <span className="mb-1.5 block text-xs font-medium text-text">名字</span>
        <div className="relative">
          <User className="pointer-events-none absolute top-1/2 left-3 h-4 w-4 -translate-y-1/2 text-dim" />
          <input
            name="name"
            autoComplete="nickname"
            required
            maxLength={16}
            className="w-full border border-obs-rim bg-obs-bg py-2.5 pr-3 pl-9 text-sm text-text focus:border-obs-accent focus:outline-none"
          />
        </div>
        <small className="mt-1.5 block text-xs text-dim">2 到 16 个字，朋友靠它找到你</small>
      </label>
      <Password fresh />
    </Form>
  );
}

export function Verify() {
  const [state, setState] = useState<"busy" | "done" | "failed">("busy");
  useEffect(() => {
    api("verifyEmail", { token: location.hash.slice(1) }).then(
      () => setState("done"),
      () => setState("failed"),
    );
  }, []);
  if (state === "busy") return <Done title="正在验证">稍等。</Done>;
  if (state === "failed") {
    return (
      <Done title="链接失效" failed>
        它可能用过了，或者超过了一天。登录后可以重新寄一封。
      </Done>
    );
  }
  return (
    <AuthShell>
      <ObsidianCard accent>
        <div className="p-8 text-center">
          <span className="mx-auto inline-flex h-12 w-12 items-center justify-center border border-good/50 bg-good/15 text-good">
            <CheckCircle2 className="h-6 w-6" />
          </span>
          <h1 className="mt-4 font-serif text-2xl font-bold text-text">验证好了</h1>
          <a
            {...link("/login")}
            className="mt-6 inline-block bg-gradient-to-b from-obs-accent-hi to-obs-accent px-6 py-2.5 text-sm font-bold text-obs-bg"
          >
            去登录
          </a>
        </div>
      </ObsidianCard>
    </AuthShell>
  );
}

export function Forgot() {
  const [sent, setSent] = useState(false);
  const submit = async (form: FormData) => {
    await api("forgotPassword", { email: field(form, "email") });
    setSent(true);
  };
  if (sent) {
    return <Done title="去邮箱看看">如果这个邮箱注册过，你会收到重设密码的链接，一小时内有效。</Done>;
  }
  return (
    <Form
      title="忘记密码"
      action="寄出链接"
      submit={submit}
      foot={
        <a {...link("/login")} className="text-sprout hover:text-obs-accent-hi">
          返回登录
        </a>
      }
    >
      <Email />
    </Form>
  );
}

export function Reset() {
  const submit = async (form: FormData) => {
    await api("resetPassword", { token: location.hash.slice(1), password: field(form, "password") });
    go("/login");
  };
  return (
    <Form title="重设密码" action="保存" submit={submit}>
      <Password fresh />
    </Form>
  );
}

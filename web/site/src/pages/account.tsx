import { type FormEvent, type ReactNode, useEffect, useState } from "react";
import { api, useAction } from "../api.ts";
import { go, link } from "../router.ts";

const field = (form: FormData, name: string) => String(form.get(name) ?? "");

function Form(props: { title: string; action: string; submit: (form: FormData) => Promise<unknown>; children: ReactNode; foot?: ReactNode }) {
  const { busy, error, run } = useAction();
  const onSubmit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    run(() => props.submit(form));
  };
  return (
    <form className="panel narrow" onSubmit={onSubmit} noValidate>
      <h1>{props.title}</h1>
      {props.children}
      {error !== null && (
        <p className="bad" role="alert">
          {error}
        </p>
      )}
      <button className="button" disabled={busy} type="submit">
        {props.action}
      </button>
      {props.foot}
    </form>
  );
}

const Email = () => (
  <label>
    邮箱
    <input name="email" type="email" autoComplete="email" required />
  </label>
);

const Password = (props: { fresh: boolean }) => (
  <label>
    密码
    <input name="password" type="password" autoComplete={props.fresh ? "new-password" : "current-password"} required />
    {props.fresh && <small>至少 10 位，一句话比一串符号好记</small>}
  </label>
);

const Done = (props: { title: string; children: ReactNode }) => (
  <section className="panel narrow">
    <h1>{props.title}</h1>
    <p>{props.children}</p>
  </section>
);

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
        <p className="foot">
          <a {...link("/register")}>注册账号</a>
          <a {...link("/forgot")}>忘记密码</a>
        </p>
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
  if (sent) return <Done title="去邮箱看看">我们寄出了一封验证邮件。点开里面的链接，就可以在游戏里登录。</Done>;
  return (
    <Form title="注册" action="注册" submit={submit}>
      <Email />
      <label>
        名字
        <input name="name" autoComplete="nickname" required maxLength={16} />
        <small>2 到 16 个字，朋友靠它找到你</small>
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
  if (state === "failed") return <Done title="链接失效">它可能用过了，或者超过了一天。登录后可以重新寄一封。</Done>;
  return (
    <section className="panel narrow">
      <h1>验证好了</h1>
      <a className="button" {...link("/login")}>
        去登录
      </a>
    </section>
  );
}

export function Forgot() {
  const [sent, setSent] = useState(false);
  const submit = async (form: FormData) => {
    await api("forgotPassword", { email: field(form, "email") });
    setSent(true);
  };
  if (sent) return <Done title="去邮箱看看">如果这个邮箱注册过，你会收到重设密码的链接，一小时内有效。</Done>;
  return (
    <Form title="忘记密码" action="寄出链接" submit={submit}>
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

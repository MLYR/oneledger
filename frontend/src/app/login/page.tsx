"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { ApiError } from "@/lib/api/client";
import { login, verifyTotpLogin } from "@/lib/api/auth";

export default function LoginPage() {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [pendingToken, setPendingToken] = useState<string | null>(null);
  const [totpCode, setTotpCode] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  function getRedirectTarget(): string {
    if (typeof window === "undefined") return "/";
    const next = new URLSearchParams(window.location.search).get("next");
    if (next && next.startsWith("/") && !next.startsWith("//") && !next.startsWith("/login")) {
      return next;
    }
    return "/";
  }

  async function handleLogin(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      const res = await login({ email, password });
      if (res.totp_required && res.pending_token) {
        setPendingToken(res.pending_token);
      } else {
        router.replace(getRedirectTarget());
      }
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "登录失败");
    } finally {
      setSubmitting(false);
    }
  }

  async function handleTotpVerify(e: React.FormEvent) {
    e.preventDefault();
    if (!pendingToken) return;
    setError(null);
    setSubmitting(true);
    try {
      await verifyTotpLogin({ pending_token: pendingToken, code: totpCode });
      router.replace(getRedirectTarget());
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "动态验证码无效");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <main className="mx-auto flex min-h-screen max-w-md flex-col justify-center px-4 py-12">
      <div
        className="border border-border bg-surface p-6 sm:p-8"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <p className="text-xs font-medium tracking-wider text-muted-foreground uppercase">
          OneLedger
        </p>
        <h1 className="mt-1.5 text-xl font-semibold text-foreground">
          {pendingToken ? "输入动态验证码 (2FA)" : "登录个人资产账本"}
        </h1>

        {!pendingToken ? (
          <form onSubmit={handleLogin} className="mt-6 space-y-4">
            <label className="block space-y-1.5 text-sm">
              <span className="text-muted-foreground">邮箱</span>
              <input
                type="email"
                required
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              />
            </label>

            <label className="block space-y-1.5 text-sm">
              <span className="text-muted-foreground">密码</span>
              <input
                type="password"
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              />
            </label>

            {error && (
              <p className="text-sm" style={{ color: "var(--pnl-down)" }}>
                {error}
              </p>
            )}

            <button
              type="submit"
              disabled={submitting}
              className="w-full bg-primary px-4 py-2.5 text-sm font-medium text-primary-foreground transition-opacity hover:opacity-90 disabled:opacity-50"
              style={{ borderRadius: "var(--radius)" }}
            >
              {submitting ? "正在登录..." : "登录"}
            </button>
          </form>
        ) : (
          <form onSubmit={handleTotpVerify} className="mt-6 space-y-4">
            <label className="block space-y-1.5 text-sm">
              <span className="text-muted-foreground">6 位 TOTP 验证码</span>
              <input
                type="text"
                inputMode="numeric"
                required
                maxLength={6}
                value={totpCode}
                onChange={(e) => setTotpCode(e.target.value)}
                placeholder="123456"
                className="w-full border border-border bg-background px-3 py-2 text-center font-mono text-lg tracking-widest text-foreground tabular-nums outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              />
            </label>

            {error && (
              <p className="text-sm" style={{ color: "var(--pnl-down)" }}>
                {error}
              </p>
            )}

            <button
              type="submit"
              disabled={submitting}
              className="w-full bg-primary px-4 py-2.5 text-sm font-medium text-primary-foreground transition-opacity hover:opacity-90 disabled:opacity-50"
              style={{ borderRadius: "var(--radius)" }}
            >
              {submitting ? "验证中..." : "确认登录"}
            </button>
          </form>
        )}
      </div>
    </main>
  );
}

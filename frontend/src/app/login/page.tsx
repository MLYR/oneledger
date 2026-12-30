"use client";
// 登录页：支持邮箱密码登录及开启 2FA 时的 6 位 TOTP 二次验证流程。

import { useState } from "react";
import { useRouter } from "next/navigation";
import { BrandMark } from "@/components/brand/brand-mark";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { login, verifyTotpLogin } from "@/lib/api/auth";
import { ApiError } from "@/lib/api/client";

export default function LoginPage() {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [pendingToken, setPendingToken] = useState<string | null>(null);
  const [totpCode, setTotpCode] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  // 仅允许站内相对路径回跳（拦截 // 协议相对地址），防止开放重定向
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
      <div className="ol-surface-card overflow-hidden">
        <div className="ol-hero-banner rounded-none border-0 border-b border-border px-6 py-5 sm:px-7">
          <div className="flex items-center gap-3.5">
            <BrandMark size="lg" />
            <div>
              <h1 className="text-xl font-bold tracking-[-0.02em] text-foreground">
                {pendingToken ? "输入动态验证码 (2FA)" : "登录 洞见账"}
              </h1>
              <p className="mt-0.5 text-xs text-muted-foreground">
                {pendingToken
                  ? "请从身份验证器输入 6 位动态码"
                  : "OneLedger · 个人全资产记账与跨市场投资工作台"}
              </p>
            </div>
          </div>
          {!pendingToken ? (
            <div className="mt-3.5 flex flex-wrap gap-1.5">
              <span className="ol-badge">多账户闭环</span>
              <span className="ol-badge">QDII 实时估值</span>
              <span className="ol-badge">AES-GCM 加密</span>
            </div>
          ) : null}
        </div>

        <div className="p-6 sm:p-7">
          {!pendingToken ? (
            <form onSubmit={handleLogin} className="space-y-4">
              <label className="block space-y-1.5 text-sm">
                <span className="text-xs font-medium text-secondary-foreground">邮箱</span>
                <input
                  type="email"
                  required
                  autoComplete="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  className="ol-input w-full px-3 py-2 text-sm"
                />
              </label>

              <label className="block space-y-1.5 text-sm">
                <span className="text-xs font-medium text-secondary-foreground">密码</span>
                <input
                  type="password"
                  required
                  autoComplete="current-password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  className="ol-input w-full px-3 py-2 text-sm"
                />
              </label>

              <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

              <button
                type="submit"
                disabled={submitting}
                className="ol-tool-btn-primary h-10 w-full text-sm"
              >
                {submitting ? "正在登录..." : "登录"}
              </button>
            </form>
          ) : (
            <form onSubmit={handleTotpVerify} className="space-y-4">
              <label className="block space-y-1.5 text-sm">
                <span className="text-xs font-medium text-secondary-foreground">
                  6 位 TOTP 验证码
                </span>
                <input
                  type="text"
                  inputMode="numeric"
                  autoComplete="one-time-code"
                  required
                  maxLength={6}
                  value={totpCode}
                  onChange={(e) => setTotpCode(e.target.value.replace(/\D/g, "").slice(0, 6))}
                  placeholder="123456"
                  className="ol-input w-full px-3 py-2.5 text-center font-mono text-lg tracking-widest tabular-nums"
                />
              </label>

              <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

              <button
                type="submit"
                disabled={submitting}
                className="ol-tool-btn-primary h-10 w-full text-sm"
              >
                {submitting ? "验证中..." : "确认登录"}
              </button>
            </form>
          )}
        </div>
      </div>
    </main>
  );
}

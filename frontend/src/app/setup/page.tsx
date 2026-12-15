"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { ApiError } from "@/lib/api/client";
import { setupAdmin } from "@/lib/api/auth";

export default function SetupPage() {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [baseCurrency, setBaseCurrency] = useState("CNY");
  const [timezone, setTimezone] = useState("Asia/Shanghai");
  const [error, setError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      await setupAdmin({
        email,
        password,
        base_currency: baseCurrency,
        timezone,
      });
      router.push("/settings");
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "初始化失败，请稍后重试");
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
          OneLedger · 首次初始化
        </p>
        <h1 className="mt-1.5 text-xl font-semibold text-foreground">创建个人账本管理员</h1>
        <p className="mt-2 text-sm text-muted-foreground">
          仅首次启动可执行一次，创建后即可配置账户、持仓、AI 记账与三主题外观。
        </p>

        <form onSubmit={handleSubmit} className="mt-6 space-y-4">
          <label className="block space-y-1.5 text-sm">
            <span className="text-muted-foreground">登录邮箱</span>
            <input
              type="email"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="you@example.com"
              className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            />
          </label>

          <label className="block space-y-1.5 text-sm">
            <span className="text-muted-foreground">密码（至少 8 位）</span>
            <input
              type="password"
              required
              minLength={8}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            />
          </label>

          <div className="grid grid-cols-2 gap-3">
            <label className="block space-y-1.5 text-sm">
              <span className="text-muted-foreground">主币种</span>
              <select
                value={baseCurrency}
                onChange={(e) => setBaseCurrency(e.target.value)}
                className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              >
                <option value="CNY">CNY (人民币)</option>
                <option value="USD">USD (美元)</option>
                <option value="HKD">HKD (港币)</option>
                <option value="JPY">JPY (日元)</option>
              </select>
            </label>

            <label className="block space-y-1.5 text-sm">
              <span className="text-muted-foreground">主时区</span>
              <select
                value={timezone}
                onChange={(e) => setTimezone(e.target.value)}
                className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              >
                <option value="Asia/Shanghai">Asia/Shanghai (UTC+8)</option>
                <option value="Asia/Tokyo">Asia/Tokyo (UTC+9)</option>
                <option value="America/New_York">America/New_York</option>
                <option value="UTC">UTC</option>
              </select>
            </label>
          </div>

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
            {submitting ? "正在初始化..." : "完成初始化并进入"}
          </button>
        </form>
      </div>
    </main>
  );
}

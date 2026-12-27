"use client";
// 首次启动管理员初始化页：设置登录账号、主币种与日切主时区。

import { useState } from "react";
import { useRouter } from "next/navigation";
import { BrandMark } from "@/components/brand/brand-mark";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { UiSelect } from "@/components/ui/ui-select";
import { setupAdmin } from "@/lib/api/auth";
import { ApiError } from "@/lib/api/client";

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
      router.replace("/");
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "初始化失败，请稍后重试");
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
                初始化 OneLedger 管理员
              </h1>
              <p className="mt-0.5 text-xs text-muted-foreground">
                仅首次启动执行一次，完成后即可配置账户、持仓与三主题外观
              </p>
            </div>
          </div>
          <div className="mt-3.5 flex flex-wrap gap-1.5">
            <span className="ol-badge">私有部署</span>
            <span className="ol-badge">Decimal 全精度</span>
            <span className="ol-badge">三主题系统</span>
          </div>
        </div>

        <form onSubmit={handleSubmit} className="space-y-4 p-6 sm:p-7">
          <label className="block space-y-1.5 text-sm">
            <span className="text-xs font-medium text-secondary-foreground">登录邮箱</span>
            <input
              type="email"
              required
              autoComplete="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="you@example.com"
              className="ol-input w-full px-3 py-2 text-sm"
            />
          </label>

          <label className="block space-y-1.5 text-sm">
            <span className="text-xs font-medium text-secondary-foreground">密码（至少 8 位）</span>
            <input
              type="password"
              required
              minLength={8}
              autoComplete="new-password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              className="ol-input w-full px-3 py-2 text-sm"
            />
          </label>

          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1.5 text-sm">
              <span className="block text-xs font-medium text-secondary-foreground">主币种</span>
              <UiSelect
                ariaLabel="主币种"
                value={baseCurrency}
                onValueChange={setBaseCurrency}
                options={[
                  { value: "CNY", label: "CNY (人民币)" },
                  { value: "USD", label: "USD (美元)" },
                  { value: "HKD", label: "HKD (港币)" },
                  { value: "JPY", label: "JPY (日元)" },
                ]}
              />
            </div>

            <div className="space-y-1.5 text-sm">
              <span className="block text-xs font-medium text-secondary-foreground">主时区</span>
              <UiSelect
                ariaLabel="主时区"
                value={timezone}
                onValueChange={setTimezone}
                options={[
                  { value: "Asia/Shanghai", label: "Asia/Shanghai (UTC+8)" },
                  { value: "Asia/Tokyo", label: "Asia/Tokyo (UTC+9)" },
                  { value: "America/New_York", label: "America/New_York" },
                  { value: "UTC", label: "UTC" },
                ]}
              />
            </div>
          </div>

          <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

          <button
            type="submit"
            disabled={submitting}
            className="ol-tool-btn-primary h-10 w-full text-sm"
          >
            {submitting ? "正在初始化..." : "完成初始化并进入"}
          </button>
        </form>
      </div>
    </main>
  );
}

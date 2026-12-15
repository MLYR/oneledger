"use client";

import { useState } from "react";
import { ApiError } from "@/lib/api/client";
import {
  confirmTotp,
  disableTotp,
  rotateShortcutToken,
  setupTotp,
  type TotpSetupResponse,
} from "@/lib/api/auth";

interface SecuritySectionProps {
  totpEnabled: boolean;
  totpIdleTimeoutMinutes: number;
  hasShortcutToken: boolean;
  onUpdateTotpIdleTimeout: (minutes: number) => Promise<void>;
  onRefresh: () => Promise<void>;
}

const IDLE_TIMEOUT_OPTIONS: Array<{ value: number; label: string }> = [
  { value: 0, label: "每次登录都需要验证（不开启空闲锁屏）" },
  { value: 15, label: "15 分钟无操作后需重新验证" },
  { value: 30, label: "30 分钟无操作后需重新验证（默认）" },
  { value: 60, label: "60 分钟无操作后需重新验证" },
  { value: 240, label: "4 小时无操作后需重新验证" },
  { value: 1440, label: "24 小时无操作后需重新验证" },
];

export function SecuritySection({
  totpEnabled,
  totpIdleTimeoutMinutes,
  hasShortcutToken,
  onUpdateTotpIdleTimeout,
  onRefresh,
}: SecuritySectionProps) {
  const [totpDraft, setTotpDraft] = useState<TotpSetupResponse | null>(null);
  const [totpCode, setTotpCode] = useState("");
  const [shortcutPlaintext, setShortcutPlaintext] = useState<string | null>(null);
  const [statusMsg, setStatusMsg] = useState<string | null>(null);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function handleStartTotp() {
    setErrorMsg(null);
    setStatusMsg(null);
    setBusy(true);
    try {
      const data = await setupTotp();
      setTotpDraft(data);
    } catch (err) {
      setErrorMsg(err instanceof ApiError ? err.message : "生成 TOTP 密钥失败");
    } finally {
      setBusy(false);
    }
  }

  async function handleConfirmTotp(e: React.FormEvent) {
    e.preventDefault();
    setErrorMsg(null);
    setBusy(true);
    try {
      const res = await confirmTotp(totpCode);
      setStatusMsg(res.message);
      setTotpDraft(null);
      setTotpCode("");
      await onRefresh();
    } catch (err) {
      setErrorMsg(err instanceof ApiError ? err.message : "验证码校验失败");
    } finally {
      setBusy(false);
    }
  }

  async function handleDisableTotp(e: React.FormEvent) {
    e.preventDefault();
    setErrorMsg(null);
    setBusy(true);
    try {
      const res = await disableTotp(totpCode);
      setStatusMsg(res.message);
      setTotpCode("");
      await onRefresh();
    } catch (err) {
      setErrorMsg(err instanceof ApiError ? err.message : "关闭失败");
    } finally {
      setBusy(false);
    }
  }

  async function handleRotateShortcut() {
    setErrorMsg(null);
    setStatusMsg(null);
    setBusy(true);
    try {
      const res = await rotateShortcutToken();
      setShortcutPlaintext(res.token);
      setStatusMsg(res.message);
      await onRefresh();
    } catch (err) {
      setErrorMsg(err instanceof ApiError ? err.message : "生成 Token 失败");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-6">
      <section
        className="border border-border bg-surface p-5 sm:p-6"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="text-base font-semibold text-foreground">TOTP 二次验证 (2FA)</h2>
            <p className="mt-1 text-xs text-muted-foreground">
              兼容 Google Authenticator / Bitwarden / 1Password，密钥在服务端 AES-GCM 加密存储。
            </p>
          </div>
          <span
            className="border border-border px-2.5 py-1 text-xs font-medium text-foreground"
            style={{ borderRadius: "var(--radius)" }}
          >
            {totpEnabled ? "已启用" : "未启用"}
          </span>
        </div>

        {!totpEnabled && !totpDraft && (
          <button
            type="button"
            disabled={busy}
            onClick={handleStartTotp}
            className="mt-4 bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            生成 2FA 绑定密钥
          </button>
        )}

        {totpDraft && (
          <form onSubmit={handleConfirmTotp} className="mt-4 space-y-3">
            <div
              className="border border-border bg-background p-3 text-xs break-all text-muted-foreground"
              style={{ borderRadius: "var(--radius)" }}
            >
              <p className="font-medium text-foreground">手动录入密钥：{totpDraft.secret}</p>
              <p className="mt-1">URI：{totpDraft.otpauth_uri}</p>
            </div>
            <div className="flex gap-2">
              <input
                type="text"
                inputMode="numeric"
                maxLength={6}
                required
                value={totpCode}
                onChange={(e) => setTotpCode(e.target.value)}
                placeholder="输入 6 位动态码确认"
                className="flex-1 border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              />
              <button
                type="submit"
                disabled={busy}
                className="bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
                style={{ borderRadius: "var(--radius)" }}
              >
                确认开启
              </button>
            </div>
          </form>
        )}

        {totpEnabled && (
          <div className="mt-4 space-y-4">
            <div className="space-y-1.5">
              <label className="block text-xs text-muted-foreground">
                2FA 免重复验证与空闲锁屏时长
              </label>
              <select
                value={totpIdleTimeoutMinutes}
                disabled={busy}
                onChange={async (e) => {
                  const mins = Number(e.target.value);
                  setErrorMsg(null);
                  setStatusMsg(null);
                  setBusy(true);
                  try {
                    await onUpdateTotpIdleTimeout(mins);
                    setStatusMsg(
                      mins === 0
                        ? "已切换为每次登录强制验证 2FA"
                        : `已更新为 ${mins} 分钟无操作后需重新验证 2FA`,
                    );
                  } catch (err) {
                    setErrorMsg(err instanceof ApiError ? err.message : "保存超时策略失败");
                  } finally {
                    setBusy(false);
                  }
                }}
                className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              >
                {IDLE_TIMEOUT_OPTIONS.map((opt) => (
                  <option key={opt.value} value={opt.value}>
                    {opt.label}
                  </option>
                ))}
              </select>
              <p className="text-xs text-muted-foreground">
                在设定时长内活跃使用或重新登录无需反复输入 2FA；超过该时长无操作后再访问页面时才需要验证。
              </p>
            </div>

            <form onSubmit={handleDisableTotp} className="flex flex-wrap gap-2">
              <input
                type="text"
                inputMode="numeric"
                maxLength={6}
                required
                value={totpCode}
                onChange={(e) => setTotpCode(e.target.value)}
                placeholder="输入当前 6 位动态码以关闭"
                className="min-w-0 flex-1 border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              />
              <button
                type="submit"
                disabled={busy}
                className="border border-border bg-background px-4 py-2 text-sm text-foreground hover:border-primary disabled:opacity-50"
                style={{ borderRadius: "var(--radius)" }}
              >
                关闭 2FA
              </button>
            </form>
          </div>
        )}
      </section>

      <section
        className="border border-border bg-surface p-5 sm:p-6"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="text-base font-semibold text-foreground">
              快捷记账 Webhook Token（安卓自动化）
            </h2>
            <p className="mt-1 text-xs text-muted-foreground">
              用于安卓 HTTP Shortcuts / Tasker / MacroDroid 直连 POST /api/v1/transactions/shortcut，仅授予记账写入权限。
            </p>
          </div>
          <span
            className="border border-border px-2.5 py-1 text-xs text-muted-foreground"
            style={{ borderRadius: "var(--radius)" }}
          >
            {hasShortcutToken ? "已配置" : "未生成"}
          </span>
        </div>

        <button
          type="button"
          disabled={busy}
          onClick={handleRotateShortcut}
          className="mt-4 bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
          style={{ borderRadius: "var(--radius)" }}
        >
          {hasShortcutToken ? "重置并生成新 Token" : "生成快捷记账 Token"}
        </button>

        {shortcutPlaintext && (
          <div
            className="mt-4 border border-border bg-background p-3 font-mono text-xs break-all text-foreground"
            style={{ borderRadius: "var(--radius)" }}
          >
            <p className="mb-1 text-muted-foreground">请立即复制保存（刷新后不再明文展示）：</p>
            <code>{shortcutPlaintext}</code>
          </div>
        )}
      </section>

      {statusMsg && (
        <p className="text-sm" style={{ color: "var(--pnl-up)" }}>
          {statusMsg}
        </p>
      )}
      {errorMsg && (
        <p className="text-sm" style={{ color: "var(--pnl-down)" }}>
          {errorMsg}
        </p>
      )}
    </div>
  );
}

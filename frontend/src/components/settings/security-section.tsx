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
  hasShortcutToken: boolean;
  onRefresh: () => Promise<void>;
}

export function SecuritySection({
  totpEnabled,
  hasShortcutToken,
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
          <form onSubmit={handleDisableTotp} className="mt-4 flex flex-wrap gap-2">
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

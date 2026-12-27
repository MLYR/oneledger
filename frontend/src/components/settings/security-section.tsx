"use client";
// 安全与自动化配置区：管理 TOTP 二次验证、空闲锁屏时长及仅展示一次的快捷记账 Webhook Token。

import { useState } from "react";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { UiSelect } from "@/components/ui/ui-select";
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
  const [confirmRotateOpen, setConfirmRotateOpen] = useState(false);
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
      setConfirmRotateOpen(false);
      await onRefresh();
    } catch (err) {
      setErrorMsg(err instanceof ApiError ? err.message : "生成 Token 失败");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-5">
      <section className="ol-surface-card p-5 sm:p-6">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="text-[15.5px] font-bold text-foreground">TOTP 二次验证 (2FA)</h2>
            <p className="mt-1 text-xs text-muted-foreground">
              兼容 Google Authenticator / Bitwarden / 1Password，密钥在服务端 AES-GCM 加密存储。
            </p>
          </div>
          <span className={totpEnabled ? "ol-badge ol-badge-ok" : "ol-badge ol-badge-warn"}>
            {totpEnabled ? "已启用" : "未启用 · 建议开启"}
          </span>
        </div>

        {!totpEnabled && !totpDraft && (
          <button
            type="button"
            disabled={busy}
            onClick={handleStartTotp}
            className="ol-tool-btn-primary mt-4 h-9 px-4 disabled:opacity-50"
          >
            生成 2FA 绑定密钥
          </button>
        )}

        {totpDraft && (
          <form onSubmit={handleConfirmTotp} className="mt-4 space-y-3">
            <div className="ol-metric-well break-all p-3.5 text-xs text-muted-foreground">
              <p className="font-mono font-semibold text-foreground">手动录入密钥：{totpDraft.secret}</p>
              <p className="mt-1 font-mono">URI：{totpDraft.otpauth_uri}</p>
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
                className="ol-input flex-1 px-3 py-2 text-sm tabular-nums"
              />
              <button
                type="submit"
                disabled={busy}
                className="ol-tool-btn-primary h-auto px-4 disabled:opacity-50"
              >
                确认开启
              </button>
            </div>
          </form>
        )}

        {totpEnabled && (
          <div className="mt-4 space-y-4">
            <div className="space-y-1.5">
              <label className="block text-xs font-medium text-muted-foreground">
                2FA 免重复验证与空闲锁屏时长
              </label>
              <UiSelect
                ariaLabel="2FA 空闲锁屏时长"
                value={String(totpIdleTimeoutMinutes)}
                disabled={busy}
                options={IDLE_TIMEOUT_OPTIONS.map((opt) => ({
                  value: String(opt.value),
                  label: opt.label,
                }))}
                onValueChange={async (val) => {
                  const mins = Number(val);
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
              />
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
                className="ol-input min-w-0 flex-1 px-3 py-2 text-sm tabular-nums"
              />
              <button
                type="submit"
                disabled={busy}
                className="ol-tool-btn h-auto px-4 text-danger hover:border-danger-border hover:bg-danger-soft disabled:opacity-50"
              >
                关闭 2FA
              </button>
            </form>
          </div>
        )}
      </section>

      <section className="ol-surface-card p-5 sm:p-6">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="text-[15.5px] font-bold text-foreground">
              快捷记账 Webhook Token（安卓自动化）
            </h2>
            <p className="mt-1 text-xs text-muted-foreground">
              用于安卓 HTTP Shortcuts / Tasker / MacroDroid 直连 POST /api/v1/transactions/shortcut，仅授予记账写入权限。
            </p>
          </div>
          <span className="rounded-full border border-border bg-surface-subtle px-2.5 py-0.5 text-xs text-secondary-foreground">
            {hasShortcutToken ? "已配置" : "未生成"}
          </span>
        </div>

        <button
          type="button"
          disabled={busy}
          onClick={() => {
            if (hasShortcutToken) {
              setConfirmRotateOpen(true);
            } else {
              void handleRotateShortcut();
            }
          }}
          className={`mt-4 h-9 px-4 disabled:opacity-50 ${
            hasShortcutToken ? "ol-tool-btn-danger-outline" : "ol-tool-btn-primary"
          }`}
        >
          {hasShortcutToken ? "重置并生成新 Token" : "生成快捷记账 Token"}
        </button>

        {shortcutPlaintext && (
          <div className="ol-metric-well mt-4 break-all p-3.5 font-mono text-xs text-foreground">
            <p className="mb-1 font-sans text-muted-foreground">
              请立即复制保存（刷新后不再明文展示）：
            </p>
            <code>{shortcutPlaintext}</code>
          </div>
        )}
      </section>

      <ConfirmDialog
        open={confirmRotateOpen}
        title="确认重置快捷记账 Token？"
        description="重置后原有 Token 将立即失效，正在使用旧 Token 的安卓 HTTP Shortcuts / Tasker / MacroDroid 自动化都会停止入账，直到你手动替换为新 Token。"
        confirmLabel="确认重置"
        variant="danger"
        busy={busy}
        onCancel={() => !busy && setConfirmRotateOpen(false)}
        onConfirm={() => void handleRotateShortcut()}
      />

      <NoticeBanner
        message={statusMsg}
        variant="success"
        autoHideMs={4500}
        onDismiss={() => setStatusMsg(null)}
      />
      <NoticeBanner message={errorMsg} variant="error" onDismiss={() => setErrorMsg(null)} />
    </div>
  );
}

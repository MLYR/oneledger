"use client";
// 全局 2FA 闲置超时锁屏守卫：定期检测本地最后活跃时间，超时弹出 TOTP 解锁层且不退出登录。

import { useCallback, useEffect, useRef, useState } from "react";
import { usePathname, useRouter } from "next/navigation";
import { ShieldCheck } from "lucide-react";
import { ApiError } from "@/lib/api/client";
import {
  LAST_ACTIVE_STORAGE_KEY,
  TOTP_GUARD_EVENT,
  TOTP_GUARD_STORAGE_KEY,
  type TotpGuardConfig,
  logout,
  touchUserActivity,
  unlockTotp,
} from "@/lib/api/auth";

const PUBLIC_PATHS = new Set(["/login", "/setup"]);

function readGuardConfig(): TotpGuardConfig | null {
  if (typeof window === "undefined") return null;
  try {
    const raw = localStorage.getItem(TOTP_GUARD_STORAGE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as Partial<TotpGuardConfig>;
    return {
      enabled: Boolean(parsed.enabled),
      timeoutMinutes: typeof parsed.timeoutMinutes === "number" ? parsed.timeoutMinutes : 30,
    };
  } catch {
    return null;
  }
}

function readLastActiveAt(): number {
  if (typeof window === "undefined") return Date.now();
  const raw = localStorage.getItem(LAST_ACTIVE_STORAGE_KEY);
  const parsed = raw ? Number(raw) : NaN;
  return Number.isFinite(parsed) ? parsed : Date.now();
}

export function TotpIdleLockGuard() {
  const pathname = usePathname();
  const router = useRouter();
  const [locked, setLocked] = useState(false);
  const [timeoutMinutes, setTimeoutMinutes] = useState(30);
  const [code, setCode] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const lastTouchRef = useRef(0);

  const isPublic = PUBLIC_PATHS.has(pathname);

  const evaluateLock = useCallback(() => {
    if (isPublic) {
      setLocked(false);
      return;
    }
    const cfg = readGuardConfig();
    if (!cfg || !cfg.enabled || cfg.timeoutMinutes <= 0) {
      setLocked(false);
      return;
    }
    setTimeoutMinutes(cfg.timeoutMinutes);
    const idleMs = Date.now() - readLastActiveAt();
    if (idleMs >= cfg.timeoutMinutes * 60 * 1000) {
      setLocked(true);
    }
  }, [isPublic]);

  useEffect(() => {
    evaluateLock();
  }, [evaluateLock, pathname]);

  // 监听交互事件并按 15s 节流刷新最后活跃时间，避免高频写 localStorage
  useEffect(() => {
    if (isPublic) return;

    const recordActivity = () => {
      if (locked) return;
      const now = Date.now();
      if (now - lastTouchRef.current < 15_000) return;
      lastTouchRef.current = now;
      touchUserActivity(now);
    };

    const onVisibilityOrFocus = () => {
      if (document.visibilityState === "visible") {
        evaluateLock();
      }
    };

    const events: Array<keyof WindowEventMap> = ["pointerdown", "keydown", "touchstart", "scroll"];
    for (const ev of events) {
      window.addEventListener(ev, recordActivity, { passive: true });
    }
    window.addEventListener("focus", onVisibilityOrFocus);
    document.addEventListener("visibilitychange", onVisibilityOrFocus);
    window.addEventListener(TOTP_GUARD_EVENT, evaluateLock);

    const interval = window.setInterval(evaluateLock, 30_000);
    return () => {
      for (const ev of events) {
        window.removeEventListener(ev, recordActivity);
      }
      window.removeEventListener("focus", onVisibilityOrFocus);
      document.removeEventListener("visibilitychange", onVisibilityOrFocus);
      window.removeEventListener(TOTP_GUARD_EVENT, evaluateLock);
      window.clearInterval(interval);
    };
  }, [evaluateLock, isPublic, locked]);

  async function handleUnlock(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      await unlockTotp(code);
      lastTouchRef.current = Date.now();
      setCode("");
      setLocked(false);
    } catch (err) {
      // 仅在非 INVALID_TOTP_CODE 的真实 401（会话失效）时跳转登录页；输错动态码留在弹窗内提示
      if (err instanceof ApiError && err.status === 401 && err.code !== "INVALID_TOTP_CODE") {
        setLocked(false);
        router.replace("/login");
        return;
      }
      setError(err instanceof ApiError ? err.message : "动态验证码错误，请重试");
    } finally {
      setSubmitting(false);
    }
  }

  async function handleSwitchAccount() {
    await logout();
    setLocked(false);
    router.replace("/login");
  }

  if (!locked || isPublic) return null;

  return (
    <div
      className="ol-overlay-backdrop-strong fixed inset-0 z-[60] flex items-center justify-center p-4"
      role="dialog"
      aria-modal="true"
      aria-label="空闲超时二次验证解锁"
    >
      <div className="ol-dialog-panel w-full max-w-sm p-6 text-foreground">
        <div className="flex items-center gap-2 text-accent-ink">
          <ShieldCheck className="h-5 w-5" />
          <h2 className="text-base font-bold text-foreground">需要二次验证 (2FA)</h2>
        </div>
        <p className="mt-2 text-xs leading-relaxed text-muted-foreground">
          已超过 <span className="tabular-nums font-medium text-foreground">{timeoutMinutes}</span>{" "}
          分钟无操作，请输入 6 位动态验证码以继续访问账本。
        </p>

        <form onSubmit={handleUnlock} className="mt-4 space-y-3">
          <input
            type="text"
            inputMode="numeric"
            autoFocus
            autoComplete="one-time-code"
            required
            maxLength={6}
            value={code}
            onChange={(e) => setCode(e.target.value.replace(/\D/g, "").slice(0, 6))}
            placeholder="输入 6 位动态码"
            className="ol-input tabular-nums w-full px-3 py-2.5 text-center font-mono text-lg tracking-widest"
          />

          {error && (
            <p className="ol-danger-box px-3 py-2 text-xs font-medium" role="alert">
              {error}
            </p>
          )}

          <button
            type="submit"
            disabled={submitting || code.length !== 6}
            className="ol-tool-btn-primary h-10 w-full text-sm disabled:opacity-50"
          >
            {submitting ? "验证中..." : "验证并解锁"}
          </button>

          <button
            type="button"
            onClick={() => void handleSwitchAccount()}
            className="ol-tool-btn w-full"
          >
            退出登录
          </button>
        </form>
      </div>
    </div>
  );
}

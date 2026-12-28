"use client";
// 浏览器端全局异常静默上报器：内置去重节流与防自环保护，仅在已登录态上报至服务端。

import { getAccessToken } from "@/lib/api/auth";
import { type ClientLogEntryIn, reportClientLogs } from "@/lib/api/logs";

const DEDUP_WINDOW_MS = 30_000;
const recentFingerprints = new Map<string, number>();

function shouldDropDuplicate(fingerprint: string): boolean {
  const now = Date.now();
  const last = recentFingerprints.get(fingerprint);
  if (last !== undefined && now - last < DEDUP_WINDOW_MS) {
    return true;
  }
  recentFingerprints.set(fingerprint, now);
  // 控制内存缓存上限，避免长驻页签增长。
  if (recentFingerprints.size > 80) {
    for (const [k, ts] of recentFingerprints.entries()) {
      if (now - ts >= DEDUP_WINDOW_MS) recentFingerprints.delete(k);
    }
  }
  return false;
}

/**
 * 静默上报单条 Web 前端异常至 `/api/v1/admin/logs/client`；未登录或上报失败时静默忽略。
 */
export function reportWebError(
  message: string,
  options: {
    level?: ClientLogEntryIn["level"];
    loggerName?: string;
    traceback?: string | null;
    context?: Record<string, unknown>;
    requestId?: string | null;
  } = {},
): void {
  if (typeof window === "undefined") return;
  if (!getAccessToken()) return;
  const cleanMsg = message.trim();
  if (!cleanMsg) return;

  const loggerName = options.loggerName ?? "web.runtime";
  const fp = `${loggerName}|${cleanMsg.slice(0, 160)}`;
  if (shouldDropDuplicate(fp)) return;

  const entry: ClientLogEntryIn = {
    level: options.level ?? "ERROR",
    source: "web",
    category: "client",
    logger_name: loggerName,
    request_id: options.requestId ?? null,
    message: cleanMsg.slice(0, 4000),
    traceback: options.traceback ? options.traceback.slice(0, 16000) : null,
    context: {
      pathname: window.location.pathname,
      user_agent: navigator.userAgent.slice(0, 200),
      ...(options.context ?? {}),
    },
    occurred_at: new Date().toISOString(),
  };

  void reportClientLogs([entry]).catch(() => {
    // 客户端日志上报自身失败时绝不再触发异常或打扰用户。
  });
}

/**
 * 在全局壳层注册 `window.error` 与 `unhandledrejection` 监听，返回卸载清理函数。
 */
export function installGlobalWebErrorHandlers(): () => void {
  if (typeof window === "undefined") return () => {};

  const onError = (event: ErrorEvent) => {
    const errObj = event.error instanceof Error ? event.error : null;
    const msg = event.message || errObj?.message || "未捕获的前端脚本异常";
    reportWebError(msg, {
      loggerName: "web.window.error",
      traceback: errObj?.stack ?? `${event.filename ?? ""}:${event.lineno ?? 0}:${event.colno ?? 0}`,
    });
  };

  const onRejection = (event: PromiseRejectionEvent) => {
    const reason = event.reason;
    const msg =
      reason instanceof Error
        ? reason.message || reason.name
        : typeof reason === "string"
          ? reason
          : "未处理的 Promise 拒绝异常";
    const tb = reason instanceof Error ? reason.stack : undefined;
    // 忽略常见的网络中断或主动取消，避免离线浏览制造大量噪声。
    if (msg.includes("AbortError") || msg.includes("无法连接后端服务")) return;
    reportWebError(msg, {
      loggerName: "web.unhandledrejection",
      traceback: tb ?? null,
    });
  };

  window.addEventListener("error", onError);
  window.addEventListener("unhandledrejection", onRejection);
  return () => {
    window.removeEventListener("error", onError);
    window.removeEventListener("unhandledrejection", onRejection);
  };
}

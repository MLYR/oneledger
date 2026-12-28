"use client";
// 浏览器端全量日志采集与静默上报器：覆盖全局渲染/运行时异常及每次前端 API 请求追踪。

import { getAccessToken } from "@/lib/api/auth";
import { type ClientLogEntryIn, reportClientLogs } from "@/lib/api/logs";

const DEDUP_WINDOW_MS = 30_000;
const BATCH_FLUSH_INTERVAL_MS = 4_000;
const MAX_QUEUE_SIZE = 40;
const SENSITIVE_KEY_TOKENS = [
  "password",
  "passphrase",
  "api_key",
  "api_secret",
  "totp_secret",
  "shortcut_token",
  "refresh_token",
  "access_token",
  "authorization",
  "cookie",
];

const recentFingerprints = new Map<string, number>();
let pendingQueue: ClientLogEntryIn[] = [];
let flushTimer: number | null = null;
let flushing = false;

function redactClientValue(input: unknown, depth = 0): unknown {
  if (depth > 5) return "[TRUNCATED]";
  if (input === null || input === undefined) return input;
  if (typeof input === "string") {
    return input.length > 2000 ? `${input.slice(0, 2000)}...` : input;
  }
  if (typeof input !== "object") return input;
  if (Array.isArray(input)) {
    return input.slice(0, 30).map((item) => redactClientValue(item, depth + 1));
  }
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(input as Record<string, unknown>).slice(0, 50)) {
    const lk = k.toLowerCase();
    if (SENSITIVE_KEY_TOKENS.some((tok) => lk.includes(tok))) {
      out[k] = "***";
    } else {
      out[k] = redactClientValue(v, depth + 1);
    }
  }
  return out;
}

function shouldDropDuplicate(fingerprint: string): boolean {
  const now = Date.now();
  const last = recentFingerprints.get(fingerprint);
  if (last !== undefined && now - last < DEDUP_WINDOW_MS) {
    return true;
  }
  recentFingerprints.set(fingerprint, now);
  if (recentFingerprints.size > 80) {
    for (const [k, ts] of recentFingerprints.entries()) {
      if (now - ts >= DEDUP_WINDOW_MS) recentFingerprints.delete(k);
    }
  }
  return false;
}

async function flushQueue(): Promise<void> {
  if (flushing || pendingQueue.length === 0) return;
  if (typeof window === "undefined" || !getAccessToken()) {
    pendingQueue = [];
    return;
  }
  flushing = true;
  const batch = pendingQueue.splice(0, 30);
  try {
    await reportClientLogs(batch);
  } catch {
    // 浏览器端日志上报失败时静默丢弃，避免循环触发网络请求或阻塞主界面。
  } finally {
    flushing = false;
  }
}

function scheduleFlush(immediate = false): void {
  if (typeof window === "undefined") return;
  if (immediate || pendingQueue.length >= 15) {
    if (flushTimer !== null) {
      window.clearTimeout(flushTimer);
      flushTimer = null;
    }
    void flushQueue();
    return;
  }
  if (flushTimer === null) {
    flushTimer = window.setTimeout(() => {
      flushTimer = null;
      void flushQueue();
    }, BATCH_FLUSH_INTERVAL_MS);
  }
}

/**
 * 采集 Web 端每次 API 请求的完整摘要（含脱敏请求体/响应体、耗时与 request_id），落入 `web.jsonl`。
 */
export function recordWebHttpLog(params: {
  method: string;
  path: string;
  statusCode: number;
  durationMs: number;
  requestId?: string | null;
  requestBody?: unknown;
  responseBody?: unknown;
  errorMessage?: string | null;
}): void {
  if (typeof window === "undefined" || !getAccessToken()) return;
  // 跳过日志控制台自身接口与健康探针，防止自激套娃循环。
  if (
    params.path.startsWith("/admin/logs") ||
    params.path === "/health" ||
    params.path === "/auth/refresh"
  ) {
    return;
  }

  const level: ClientLogEntryIn["level"] =
    params.statusCode >= 500 || params.statusCode === 0
      ? "ERROR"
      : params.statusCode >= 400 || params.durationMs >= 1500
        ? "WARNING"
        : "INFO";

  const [purePath, rawQuery] = params.path.split("?");
  const queryParams: Record<string, string> = {};
  if (rawQuery) {
    const sp = new URLSearchParams(rawQuery);
    sp.forEach((v, k) => {
      queryParams[k] = SENSITIVE_KEY_TOKENS.some((tok) => k.toLowerCase().includes(tok))
        ? "***"
        : v;
    });
  }

  const context: Record<string, unknown> = {
    method: params.method.toUpperCase(),
    path: purePath,
    status_code: params.statusCode,
    duration_ms: Math.round(params.durationMs * 10) / 10,
    page_route: window.location.pathname,
  };
  if (rawQuery) context.query = rawQuery;
  if (Object.keys(queryParams).length > 0) context.query_params = queryParams;
  if (params.requestBody !== undefined) {
    context.request_body = redactClientValue(params.requestBody);
  }
  if (params.responseBody !== undefined) {
    context.response_body = redactClientValue(params.responseBody);
  }
  if (params.errorMessage) context.error_message = params.errorMessage;

  const entry: ClientLogEntryIn = {
    level,
    source: "web",
    category: "http",
    logger_name: "web.fetch",
    request_id: params.requestId ?? null,
    message: `${params.method.toUpperCase()} ${params.path} -> ${params.statusCode} (${Math.round(params.durationMs)}ms)${params.errorMessage ? ` · ${params.errorMessage}` : ""}`,
    context,
    occurred_at: new Date().toISOString(),
    // 仅严重服务端 5xx/网络中断入库 DB，普通请求仅写入 web.jsonl 零 DB 压力。
    persist_db: level === "ERROR",
  };

  pendingQueue.push(entry);
  if (pendingQueue.length > MAX_QUEUE_SIZE) {
    pendingQueue = pendingQueue.slice(-MAX_QUEUE_SIZE);
  }
  scheduleFlush(level === "ERROR");
}

/**
 * 静默上报单条 Web 前端渲染/脚本异常至 `/api/v1/admin/logs/client`。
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
  if (typeof window === "undefined" || !getAccessToken()) return;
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
      page_route: window.location.pathname,
      user_agent: navigator.userAgent.slice(0, 200),
      ...(options.context ?? {}),
    },
    occurred_at: new Date().toISOString(),
    persist_db: true,
  };

  pendingQueue.push(entry);
  scheduleFlush(true);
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

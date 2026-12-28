"use client";
// 浏览器端轻量现场日志采集器：只记录后端看不到的 Web 独有现场（路由轨迹、断网/超时、JS/渲染崩溃与 console.error）。

import { getAccessToken } from "@/lib/api/auth";
import { type ClientLogEntryIn, reportClientLogs } from "@/lib/api/logs";

const DEDUP_WINDOW_MS = 20_000;
const BATCH_FLUSH_INTERVAL_MS = 4_000;
const MAX_QUEUE_SIZE = 40;
const SLOW_CLIENT_MS = 2_000;

const recentFingerprints = new Map<string, number>();
let pendingQueue: ClientLogEntryIn[] = [];
let flushTimer: number | null = null;
let flushing = false;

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
    // 浏览器端日志上报失败时静默丢弃，绝不循环触发网络请求。
  } finally {
    flushing = false;
  }
}

function enqueue(entry: ClientLogEntryIn, immediate = false): void {
  if (typeof window === "undefined" || !getAccessToken()) return;
  pendingQueue.push(entry);
  if (pendingQueue.length > MAX_QUEUE_SIZE) {
    pendingQueue = pendingQueue.slice(-MAX_QUEUE_SIZE);
  }
  if (immediate || pendingQueue.length >= 10) {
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
 * 记录 Web 页面路由切换面包屑（每条 ~180B，仅落 web.jsonl 零 DB 压力），便于还原异常前操作路径。
 */
export function recordWebRouteChange(fromPath: string | null, toPath: string): void {
  if (typeof window === "undefined" || !getAccessToken()) return;
  if (!toPath || fromPath === toPath) return;
  enqueue({
    level: "INFO",
    source: "web",
    category: "client",
    logger_name: "web.route",
    message: fromPath ? `页面切换：${fromPath} → ${toPath}` : `进入页面：${toPath}`,
    context: {
      from_route: fromPath,
      page_route: toPath,
      viewport: `${window.innerWidth}x${window.innerHeight}`,
    },
    occurred_at: new Date().toISOString(),
    persist_db: false,
  });
}

/**
 * 仅记录浏览器侧异常/断网/超时/前端视角慢请求（不再重复抄送正常 200 大 JSON，完整请求与 SQL 见 API 端）。
 */
export function recordWebHttpLog(params: {
  method: string;
  path: string;
  statusCode: number;
  durationMs: number;
  requestId?: string | null;
  errorMessage?: string | null;
}): void {
  if (typeof window === "undefined" || !getAccessToken()) return;
  if (
    params.path.startsWith("/admin/logs") ||
    params.path === "/health" ||
    params.path === "/auth/refresh"
  ) {
    return;
  }
  const isNetworkFail = params.statusCode === 0;
  const isHttpErr = params.statusCode >= 400;
  const isSlow = params.durationMs >= SLOW_CLIENT_MS;
  if (!isNetworkFail && !isHttpErr && !isSlow) {
    return;
  }

  const level: ClientLogEntryIn["level"] =
    isNetworkFail || params.statusCode >= 500 ? "ERROR" : "WARNING";
  const [purePath, rawQuery] = params.path.split("?");
  const reason = isNetworkFail
    ? "浏览器断网或请求超时"
    : isSlow && !isHttpErr
      ? "浏览器端响应偏慢"
      : params.errorMessage || `HTTP ${params.statusCode}`;

  enqueue(
    {
      level,
      source: "web",
      category: "http",
      logger_name: "web.fetch",
      request_id: params.requestId ?? null,
      message: `${reason}：${params.method.toUpperCase()} ${purePath} (${Math.round(params.durationMs)}ms)`,
      context: {
        method: params.method.toUpperCase(),
        path: purePath,
        ...(rawQuery ? { query: rawQuery } : {}),
        status_code: params.statusCode,
        duration_ms: Math.round(params.durationMs * 10) / 10,
        page_route: window.location.pathname,
        ...(params.errorMessage ? { error_message: params.errorMessage } : {}),
      },
      occurred_at: new Date().toISOString(),
      persist_db: level === "ERROR",
    },
    level === "ERROR",
  );
}

/**
 * 静默上报单条 Web 前端渲染/脚本异常至服务端。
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

  enqueue(
    {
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
    },
    true,
  );
}

/**
 * 注册全局 `window.error`、`unhandledrejection` 与 `console.error` 捕获，返回清理函数。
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

  const origConsoleError = console.error;
  console.error = (...args: unknown[]) => {
    origConsoleError.apply(console, args);
    try {
      const rendered = args
        .map((a) => (a instanceof Error ? a.message : typeof a === "string" ? a : JSON.stringify(a)))
        .join(" ")
        .trim();
      if (rendered && !rendered.includes("/admin/logs")) {
        const firstErr = args.find((a) => a instanceof Error) as Error | undefined;
        reportWebError(rendered.slice(0, 800), {
          loggerName: "web.console.error",
          traceback: firstErr?.stack ?? null,
        });
      }
    } catch {
      // 忽略序列化失败
    }
  };

  window.addEventListener("error", onError);
  window.addEventListener("unhandledrejection", onRejection);
  return () => {
    console.error = origConsoleError;
    window.removeEventListener("error", onError);
    window.removeEventListener("unhandledrejection", onRejection);
  };
}

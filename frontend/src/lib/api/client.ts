// 底层 HTTP 请求客户端：统一处理回环主机名对齐、默认 8s 超时、幂等键透传与结构化错误映射。
import type { components } from "./schema";

export type HealthResponse = components["schemas"]["HealthResponse"];

const RAW_API_BASE_URL =
  process.env.NEXT_PUBLIC_API_BASE_URL ?? "http://127.0.0.1:8000/api/v1";

const LOOPBACK_HOSTS = new Set(["localhost", "127.0.0.1"]);
const DEFAULT_REQUEST_TIMEOUT_MS = 8_000; // 常规请求默认 8s 超时；重型同步/导入/AI 接口由调用方显式传 30s/45s

/**
 * 将回环主机名（localhost 与 127.0.0.1）对齐到当前浏览器地址栏主机名，
 * 确保请求保持同站（Same-Site），防止刷新页面时 HttpOnly SameSite=Lax Refresh Cookie 丢失。
 */
export function getApiBaseUrl(): string {
  if (typeof window === "undefined") return RAW_API_BASE_URL;
  try {
    const parsed = new URL(RAW_API_BASE_URL);
    const pageHost = window.location.hostname;
    if (
      LOOPBACK_HOSTS.has(parsed.hostname) &&
      LOOPBACK_HOSTS.has(pageHost) &&
      parsed.hostname !== pageHost
    ) {
      parsed.hostname = pageHost;
      return parsed.toString().replace(/\/$/, "");
    }
  } catch {
    // 相对路径（如 /api/v1）或非标准 URL 时原样返回
  }
  return RAW_API_BASE_URL;
}

export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
    public readonly details: Record<string, unknown> = {},
    public readonly requestId: string | null = null,
  ) {
    super(message);
    this.name = "ApiError";
  }
}

/**
 * 格式化展示给用户的错误消息；若服务端返回了 `requestId`，自动附带短 `#id` 方便到系统日志检索。
 */
export function formatApiError(err: unknown, fallback: string): string {
  if (err instanceof ApiError) {
    return err.requestId ? `${err.message}（请求 #${err.requestId}）` : err.message;
  }
  if (err instanceof Error && err.message) {
    return err.message;
  }
  return fallback;
}

export class NetworkError extends Error {
  public readonly isNetworkError = true;
  constructor(
    message: string,
    public readonly isTimeout: boolean = false,
  ) {
    super(message);
    this.name = "NetworkError";
  }
}

export function isNetworkError(err: unknown): err is NetworkError {
  return err instanceof NetworkError || Boolean((err as { isNetworkError?: boolean })?.isNetworkError);
}

export async function apiFetch<T>(
  path: string,
  init: RequestInit & { idempotencyKey?: string; timeoutMs?: number } = {},
): Promise<T> {
  const { idempotencyKey, timeoutMs = DEFAULT_REQUEST_TIMEOUT_MS, headers, signal, ...rest } = init;
  const mergedHeaders = new Headers(headers);
  if (!mergedHeaders.has("Content-Type") && !(rest.body instanceof FormData)) {
    mergedHeaders.set("Content-Type", "application/json");
  }
  if (idempotencyKey) {
    mergedHeaders.set("Idempotency-Key", idempotencyKey);
  }

  const controller = new AbortController();
  let timedOut = false;
  const onExternalAbort = () => controller.abort();
  if (signal) {
    if (signal.aborted) controller.abort();
    else signal.addEventListener("abort", onExternalAbort, { once: true });
  }
  const timer =
    timeoutMs > 0
      ? globalThis.setTimeout(() => {
          timedOut = true;
          controller.abort();
        }, timeoutMs)
      : null;

  let res: Response;
  try {
    res = await fetch(`${getApiBaseUrl()}${path}`, {
      credentials: "include",
      headers: mergedHeaders,
      signal: controller.signal,
      ...rest,
    });
  } catch (err: unknown) {
    if (timedOut) {
      throw new NetworkError("请求超时，已保留本地缓存", true);
    }
    if (err instanceof DOMException && err.name === "AbortError") {
      throw new NetworkError("请求已取消或超时", true);
    }
    throw new NetworkError("无法连接后端服务，当前处于离线/断联状态", false);
  } finally {
    if (timer !== null) globalThis.clearTimeout(timer);
    if (signal) signal.removeEventListener("abort", onExternalAbort);
  }

  if (!res.ok) {
    let code = `HTTP_${res.status}`;
    let message = res.statusText;
    let details: Record<string, unknown> = {};
    let requestId: string | null = res.headers.get("X-Request-Id");
    try {
      const data = await res.json();
      if (data?.error) {
        code = data.error.code ?? code;
        message = data.error.message ?? message;
        details = data.error.details ?? details;
        if (typeof data.error.request_id === "string" && data.error.request_id.trim()) {
          requestId = data.error.request_id.trim();
        }
      }
    } catch {
      // 忽略非 JSON 格式的错误响应体
    }
    throw new ApiError(res.status, code, message, details, requestId);
  }

  if (res.status === 204) {
    return undefined as T;
  }
  return (await res.json()) as T;
}

export function fetchHealth(): Promise<HealthResponse> {
  return apiFetch<HealthResponse>("/health", { timeoutMs: 4_000 });
}

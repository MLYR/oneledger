import type { components } from "./schema";

export type HealthResponse = components["schemas"]["HealthResponse"];

const RAW_API_BASE_URL =
  process.env.NEXT_PUBLIC_API_BASE_URL ?? "http://127.0.0.1:8000/api/v1";

const LOOPBACK_HOSTS = new Set(["localhost", "127.0.0.1"]);
const DEFAULT_REQUEST_TIMEOUT_MS = 8_000;

/**
 * Align loopback hostname (localhost vs 127.0.0.1) with the current browser URL
 * so requests remain Same-Site and HttpOnly SameSite=Lax refresh cookies are sent on reload.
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
    // Relative path (e.g. /api/v1) or non-standard URL: use as-is
  }
  return RAW_API_BASE_URL;
}

export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
    public readonly details: Record<string, unknown> = {},
  ) {
    super(message);
    this.name = "ApiError";
  }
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
    try {
      const data = await res.json();
      if (data?.error) {
        code = data.error.code ?? code;
        message = data.error.message ?? message;
        details = data.error.details ?? details;
      }
    } catch {
      // ignore non-JSON error body
    }
    throw new ApiError(res.status, code, message, details);
  }

  if (res.status === 204) {
    return undefined as T;
  }
  return (await res.json()) as T;
}

export function fetchHealth(): Promise<HealthResponse> {
  return apiFetch<HealthResponse>("/health", { timeoutMs: 4_000 });
}

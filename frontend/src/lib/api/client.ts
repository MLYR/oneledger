import type { components } from "./schema";

export type HealthResponse = components["schemas"]["HealthResponse"];

const RAW_API_BASE_URL =
  process.env.NEXT_PUBLIC_API_BASE_URL ?? "http://127.0.0.1:8000/api/v1";

const LOOPBACK_HOSTS = new Set(["localhost", "127.0.0.1"]);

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

export async function apiFetch<T>(
  path: string,
  init: RequestInit & { idempotencyKey?: string } = {},
): Promise<T> {
  const { idempotencyKey, headers, ...rest } = init;
  const mergedHeaders = new Headers(headers);
  if (!mergedHeaders.has("Content-Type") && !(rest.body instanceof FormData)) {
    mergedHeaders.set("Content-Type", "application/json");
  }
  if (idempotencyKey) {
    mergedHeaders.set("Idempotency-Key", idempotencyKey);
  }

  const res = await fetch(`${getApiBaseUrl()}${path}`, {
    credentials: "include",
    headers: mergedHeaders,
    ...rest,
  });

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
  return apiFetch<HealthResponse>("/health");
}

// 系统日志与诊断接口层：复用 OpenAPI 生成契约，封装检索、摘要、已读、上报、临时 DEBUG 与安全下载。
import { authedFetch, getAccessToken, refreshSession } from "./auth";
import { ApiError, getApiBaseUrl } from "./client";
import type { components } from "./schema";

export type SystemLogItem = components["schemas"]["SystemLogItem"];
export type SystemLogListResponse = components["schemas"]["SystemLogListResponse"];
export type SystemLogsSummaryResponse = components["schemas"]["SystemLogsSummaryResponse"];
export type RecentJobStatusItem = components["schemas"]["RecentJobStatusItem"];
export type DownloadableLogFileItem = components["schemas"]["DownloadableLogFileItem"];
export type AcknowledgeLogsResponse = components["schemas"]["AcknowledgeLogsResponse"];
export type ClientLogEntryIn = components["schemas"]["ClientLogEntryIn"];
export type ClientLogBatchResponse = components["schemas"]["ClientLogBatchResponse"];
export type DebugModeResponse = components["schemas"]["DebugModeResponse"];

export const SYSTEM_LOGS_UPDATED_EVENT = "oneledger:system-logs-updated";

export function notifySystemLogsUpdated(): void {
  if (typeof window === "undefined") return;
  window.dispatchEvent(new CustomEvent(SYSTEM_LOGS_UPDATED_EVENT));
}

export type SystemLogScope = "all" | "events";

export interface ListSystemLogsParams {
  scope?: SystemLogScope;
  level?: string;
  source?: string;
  category?: string;
  request_id?: string;
  q?: string;
  include_health?: boolean;
  include_log_queries?: boolean;
  page?: number;
  page_size?: number;
}

export function listSystemLogs(params: ListSystemLogsParams = {}): Promise<SystemLogListResponse> {
  const qs = new URLSearchParams();
  if (params.scope) qs.set("scope", params.scope);
  if (params.level) qs.set("level", params.level);
  if (params.source) qs.set("source", params.source);
  if (params.category) qs.set("category", params.category);
  if (params.request_id) qs.set("request_id", params.request_id);
  if (params.q) qs.set("q", params.q);
  if (params.include_health) qs.set("include_health", "true");
  if (params.include_log_queries) qs.set("include_log_queries", "true");
  if (params.page) qs.set("page", String(params.page));
  if (params.page_size) qs.set("page_size", String(params.page_size));
  const suffix = qs.toString() ? `?${qs.toString()}` : "";
  return authedFetch<SystemLogListResponse>(`/admin/logs${suffix}`);
}

export function getSystemLogsSummary(): Promise<SystemLogsSummaryResponse> {
  return authedFetch<SystemLogsSummaryResponse>("/admin/logs/summary", { timeoutMs: 6_000 });
}

export async function acknowledgeSystemLogs(): Promise<AcknowledgeLogsResponse> {
  const res = await authedFetch<AcknowledgeLogsResponse>("/admin/logs/acknowledge", {
    method: "POST",
  });
  notifySystemLogsUpdated();
  return res;
}

export function reportClientLogs(items: ClientLogEntryIn[]): Promise<ClientLogBatchResponse> {
  return authedFetch<ClientLogBatchResponse>("/admin/logs/client", {
    method: "POST",
    body: JSON.stringify({ items }),
    timeoutMs: 6_000,
  });
}

export async function setSystemLogDebugMode(
  enabled: boolean,
  durationMinutes = 30,
): Promise<DebugModeResponse> {
  const res = await authedFetch<DebugModeResponse>("/admin/logs/debug-mode", {
    method: "POST",
    body: JSON.stringify({ enabled, duration_minutes: durationMinutes }),
  });
  notifySystemLogsUpdated();
  return res;
}

/**
 * 携带当前会话 Bearer Token 下载宿主机脱敏 JSONL 原始日志文件并触发浏览器保存。
 */
export async function downloadSystemLogFile(filename?: string): Promise<void> {
  let token = getAccessToken();
  if (!token) {
    const refreshed = await refreshSession();
    token = refreshed.access_token ?? getAccessToken();
  }
  const query = filename ? `?filename=${encodeURIComponent(filename)}` : "";
  const res = await fetch(`${getApiBaseUrl()}/admin/logs/download${query}`, {
    credentials: "include",
    headers: token ? { Authorization: `Bearer ${token}` } : {},
  });
  if (!res.ok) {
    const rid = res.headers.get("X-Request-Id");
    throw new ApiError(res.status, `HTTP_${res.status}`, "下载原始日志文件失败", {}, rid);
  }
  const blob = await res.blob();
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = filename || "api.jsonl";
  document.body.appendChild(link);
  link.click();
  link.remove();
  URL.revokeObjectURL(url);
}

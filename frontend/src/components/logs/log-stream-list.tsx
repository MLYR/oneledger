"use client";
// 日志控制台左侧高密度日志流列表：突出展示 HTTP 方法/状态/耗时、SQL 计数、来源与链路 ID。

import { Database } from "lucide-react";
import type { SystemLogItem } from "@/lib/api/logs";
import { formatLocalClockTime, formatLocalDate } from "@/lib/format";

const SOURCE_SHORT: Record<string, string> = {
  backend: "API",
  web: "WEB",
  mobile: "APP",
  scheduler: "JOB",
};

function levelDotClass(level: string): string {
  switch (level.toUpperCase()) {
    case "CRITICAL":
    case "ERROR":
      return "bg-danger";
    case "WARNING":
      return "bg-warning";
    case "DEBUG":
      return "bg-muted-foreground";
    default:
      return "bg-accent-ink";
  }
}

function statusPillClass(status: number): string {
  if (status >= 500) return "border-danger-border bg-danger-soft text-danger";
  if (status >= 400) return "border-warning-border bg-warning-soft text-warning";
  return "border-accent-border bg-accent-soft text-accent-ink";
}

export function LogStreamList({
  items,
  selectedId,
  loading,
  total,
  page,
  pageSize,
  onSelect,
  onPageChange,
}: {
  items: SystemLogItem[];
  selectedId: string | null;
  loading: boolean;
  total: number;
  page: number;
  pageSize: number;
  onSelect: (item: SystemLogItem) => void;
  onPageChange: (nextPage: number) => void;
}) {
  const totalPages = Math.max(1, Math.ceil(total / pageSize));

  return (
    <section className="ol-surface-card flex flex-col overflow-hidden lg:h-[calc(100vh-290px)] lg:min-h-[540px]">
      <div className="flex items-center justify-between border-b border-border px-3.5 py-2 text-xs text-muted-foreground">
        <span className="font-mono tabular-nums">
          命中 <strong className="text-foreground">{total}</strong> 条日志
        </span>
        <span className="font-mono text-[11px] tabular-nums">
          第 {page} / {totalPages} 页
        </span>
      </div>

      <div className="flex-1 divide-y divide-border overflow-y-auto">
        {loading && items.length === 0 ? (
          <div className="px-4 py-12 text-center text-xs text-muted-foreground">
            正在加载日志流...
          </div>
        ) : items.length === 0 ? (
          <div className="px-4 py-12 text-center text-xs text-muted-foreground">
            当前应用与筛选条件下暂无日志记录。
          </div>
        ) : (
          items.map((item) => {
            const active = item.id === selectedId;
            const ctx = item.context ?? {};
            const method = typeof ctx.method === "string" ? ctx.method : null;
            const path = typeof ctx.path === "string" ? ctx.path : null;
            const status = typeof ctx.status_code === "number" ? ctx.status_code : null;
            const durationMs = typeof ctx.duration_ms === "number" ? ctx.duration_ms : null;
            const sqlCount = typeof ctx.sql_count === "number" ? ctx.sql_count : 0;
            const sqlTotalMs = typeof ctx.sql_total_ms === "number" ? ctx.sql_total_ms : 0;
            const queryStr = typeof ctx.query === "string" && ctx.query ? `?${ctx.query}` : "";
            const headline = method && path ? `${path}${queryStr}` : item.message;

            return (
              <button
                key={item.id}
                type="button"
                onClick={() => onSelect(item)}
                className={`block w-full px-3.5 py-2.5 text-left transition-colors ${
                  active
                    ? "bg-accent-soft/75 ring-1 ring-inset ring-accent-border"
                    : "hover:bg-surface-hover/65"
                }`}
              >
                <div className="flex items-center justify-between gap-2">
                  <div className="flex min-w-0 items-center gap-1.5">
                    <span
                      className={`h-2 w-2 shrink-0 rounded-full ${levelDotClass(item.level)}`}
                      aria-hidden="true"
                    />
                    <span className="rounded-[var(--radius-sm)] border border-border bg-surface px-1 py-0.5 font-mono text-[10px] font-semibold text-secondary-foreground">
                      {SOURCE_SHORT[item.source] ?? item.source.toUpperCase()}
                    </span>
                    {method && status !== null ? (
                      <span
                        className={`rounded-[var(--radius-sm)] border px-1.5 py-0.5 font-mono text-[10px] font-semibold tabular-nums ${statusPillClass(status)}`}
                      >
                        {method} {status}
                      </span>
                    ) : (
                      <span className="font-mono text-[10.5px] font-semibold text-muted-foreground">
                        {item.level}
                      </span>
                    )}
                    {durationMs !== null ? (
                      <span
                        className={`font-mono text-[10.5px] tabular-nums ${
                          durationMs >= 1500
                            ? "font-semibold text-warning"
                            : "text-muted-foreground"
                        }`}
                      >
                        {Math.round(durationMs)}ms
                      </span>
                    ) : null}
                    {sqlCount > 0 ? (
                      <span className="inline-flex items-center gap-0.5 rounded-[var(--radius-sm)] border border-border bg-surface px-1 py-0.5 font-mono text-[10px] tabular-nums text-secondary-foreground">
                        <Database className="h-2.5 w-2.5" aria-hidden="true" />
                        {sqlCount} ({Math.round(sqlTotalMs)}ms)
                      </span>
                    ) : null}
                  </div>
                  <span className="shrink-0 font-mono text-[10.5px] tabular-nums text-muted-foreground">
                    {formatLocalClockTime(item.created_at, true)}
                  </span>
                </div>

                <div className="mt-1 truncate font-mono text-[12px] text-foreground">
                  {headline}
                </div>

                <div className="mt-1 flex items-center justify-between gap-2 text-[10.5px] text-muted-foreground">
                  <span className="truncate font-mono">
                    {formatLocalDate(item.created_at)} · {item.logger_name || item.category}
                  </span>
                  {item.request_id ? (
                    <span className="shrink-0 font-mono text-secondary-foreground">
                      #{item.request_id}
                    </span>
                  ) : null}
                </div>
              </button>
            );
          })
        )}
      </div>

      <div className="flex items-center justify-between border-t border-border bg-surface-subtle/50 px-3 py-2 text-xs">
        <button
          type="button"
          disabled={page <= 1 || loading}
          onClick={() => onPageChange(Math.max(1, page - 1))}
          className="ol-tool-btn h-7 px-2.5 text-xs disabled:opacity-45"
        >
          上一页
        </button>
        <span className="font-mono text-[11px] tabular-nums text-muted-foreground">
          {page} / {totalPages}
        </span>
        <button
          type="button"
          disabled={page >= totalPages || loading}
          onClick={() => onPageChange(Math.min(totalPages, page + 1))}
          className="ol-tool-btn h-7 px-2.5 text-xs disabled:opacity-45"
        >
          下一页
        </button>
      </div>
    </section>
  );
}

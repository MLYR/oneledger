"use client";
// 单条系统日志展开卡片：展示级别徽标、来源/分类、本地时间、可复制 request_id 及结构化堆栈详情。

import { useState } from "react";
import { Check, ChevronDown, ChevronRight, Copy } from "lucide-react";
import type { SystemLogItem } from "@/lib/api/logs";
import { formatLocalClockTime, formatLocalDate } from "@/lib/format";

const SOURCE_LABELS: Record<string, string> = {
  backend: "后端",
  scheduler: "定时任务",
  web: "Web 端",
  mobile: "移动端",
};

const CATEGORY_LABELS: Record<string, string> = {
  http: "HTTP 请求",
  exception: "服务异常",
  job: "定时任务",
  security: "安全审计",
  market: "行情估值",
  exchange: "交易所",
  ai: "AI 解析",
  backup: "备份运维",
  client: "客户端诊断",
};

function formatLocalTimestamp(iso: string): string {
  const datePart = formatLocalDate(iso);
  const timePart = formatLocalClockTime(iso, true);
  return datePart && timePart ? `${datePart} ${timePart}` : iso;
}

function levelBadgeClass(level: string): string {
  switch (level.toUpperCase()) {
    case "CRITICAL":
    case "ERROR":
      return "border-danger-border bg-danger-soft text-danger";
    case "WARNING":
      return "border-warning-border bg-warning-soft text-warning";
    case "DEBUG":
      return "border-border bg-surface-subtle text-muted-foreground";
    default:
      return "border-accent-border bg-accent-soft text-accent-ink";
  }
}

export function SystemLogRow({
  item,
  onSelectRequestId,
}: {
  item: SystemLogItem;
  onSelectRequestId?: (requestId: string) => void;
}) {
  const [expanded, setExpanded] = useState(false);
  const [copied, setCopied] = useState(false);

  const hasDetails =
    Boolean(item.traceback) ||
    (item.context && Object.keys(item.context).length > 0);
  const ctx = item.context ?? {};
  const httpMethod = typeof ctx.method === "string" ? ctx.method : null;
  const httpStatus = typeof ctx.status_code === "number" ? ctx.status_code : null;
  const durationMs = typeof ctx.duration_ms === "number" ? ctx.duration_ms : null;
  const clientIp = typeof ctx.client_ip === "string" ? ctx.client_ip : null;

  async function handleCopyRequestId(e: React.MouseEvent) {
    e.stopPropagation();
    if (!item.request_id) return;
    try {
      await navigator.clipboard.writeText(item.request_id);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1500);
    } catch {
      // 忽略剪贴板权限受限
    }
  }

  return (
    <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/60 transition-colors hover:border-border-strong">
      <div className="flex flex-wrap items-start justify-between gap-2 px-3 py-2.5">
        <button
          type="button"
          onClick={() => hasDetails && setExpanded((prev) => !prev)}
          disabled={!hasDetails}
          aria-expanded={expanded}
          className="flex min-w-0 flex-1 items-start gap-2 text-left disabled:cursor-default"
        >
          <span className="mt-0.5 text-muted-foreground">
            {hasDetails ? (
              expanded ? (
                <ChevronDown className="h-3.5 w-3.5" aria-hidden="true" />
              ) : (
                <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
              )
            ) : (
              <span className="inline-block h-3.5 w-3.5" />
            )}
          </span>
          <div className="min-w-0 flex-1 space-y-1">
            <div className="flex flex-wrap items-center gap-1.5 text-[11px]">
              <span
                className={`inline-flex items-center rounded-[var(--radius-sm)] border px-1.5 py-0.5 font-mono text-[10.5px] font-semibold ${levelBadgeClass(item.level)}`}
              >
                {item.level}
              </span>
              <span className="rounded-[var(--radius-sm)] border border-border bg-surface px-1.5 py-0.5 text-secondary-foreground">
                {SOURCE_LABELS[item.source] ?? item.source}
              </span>
              <span className="rounded-[var(--radius-sm)] border border-border bg-surface px-1.5 py-0.5 text-muted-foreground">
                {CATEGORY_LABELS[item.category] ?? item.category}
              </span>
              {httpMethod && httpStatus !== null ? (
                <span
                  className={`rounded-[var(--radius-sm)] border px-1.5 py-0.5 font-mono text-[10.5px] font-semibold tabular-nums ${
                    httpStatus >= 500
                      ? "border-danger-border bg-danger-soft text-danger"
                      : httpStatus >= 400
                        ? "border-warning-border bg-warning-soft text-warning"
                        : "border-accent-border bg-accent-soft text-accent-ink"
                  }`}
                >
                  {httpMethod} {httpStatus}
                </span>
              ) : null}
              {durationMs !== null ? (
                <span className="rounded-[var(--radius-sm)] border border-border bg-surface px-1.5 py-0.5 font-mono text-[10.5px] tabular-nums text-muted-foreground">
                  {Math.round(durationMs)}ms
                </span>
              ) : null}
              {clientIp ? (
                <span className="hidden rounded-[var(--radius-sm)] border border-border bg-surface px-1.5 py-0.5 font-mono text-[10.5px] text-muted-foreground sm:inline">
                  {clientIp}
                </span>
              ) : null}
              {item.logger_name ? (
                <span className="truncate font-mono text-[11px] text-muted-foreground">
                  {item.logger_name}
                </span>
              ) : null}
            </div>
            <p className="break-words text-xs leading-relaxed text-foreground">
              {item.message}
            </p>
          </div>
        </button>

        <div className="flex shrink-0 flex-col items-end gap-1">
          <span className="font-mono text-[11px] tabular-nums text-muted-foreground">
            {formatLocalTimestamp(item.created_at)}
          </span>
          {item.request_id ? (
            <div className="flex items-center gap-1">
              <button
                type="button"
                onClick={() => onSelectRequestId?.(item.request_id ?? "")}
                title="按此请求编号过滤关联日志"
                className="rounded-[var(--radius-sm)] border border-border bg-surface px-1.5 py-0.5 font-mono text-[10.5px] text-secondary-foreground transition-colors hover:border-accent-border hover:text-accent-ink"
              >
                #{item.request_id}
              </button>
              <button
                type="button"
                onClick={(e) => void handleCopyRequestId(e)}
                aria-label="复制请求编号"
                title="复制请求编号"
                className="rounded-[var(--radius-sm)] p-1 text-muted-foreground transition-colors hover:bg-surface-hover hover:text-foreground"
              >
                {copied ? (
                  <Check className="h-3 w-3 text-success" aria-hidden="true" />
                ) : (
                  <Copy className="h-3 w-3" aria-hidden="true" />
                )}
              </button>
            </div>
          ) : null}
        </div>
      </div>

      {expanded && hasDetails ? (
        <div className="space-y-2 border-t border-border bg-surface/75 px-3 py-2.5 text-[11.5px]">
          {item.context && Object.keys(item.context).length > 0 ? (
            <div>
              <div className="mb-1 text-[11px] font-medium text-muted-foreground">
                结构化上下文
              </div>
              <pre className="max-h-44 overflow-auto rounded-[var(--radius-sm)] border border-border bg-background/80 p-2 font-mono text-[11px] leading-relaxed text-foreground">
                {JSON.stringify(item.context, null, 2)}
              </pre>
            </div>
          ) : null}
          {item.traceback ? (
            <div>
              <div className="mb-1 text-[11px] font-medium text-danger">
                异常堆栈（已脱敏）
              </div>
              <pre className="max-h-64 overflow-auto rounded-[var(--radius-sm)] border border-danger-border bg-danger-soft/40 p-2 font-mono text-[11px] leading-relaxed text-foreground">
                {item.traceback}
              </pre>
            </div>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}

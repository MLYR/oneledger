"use client";
// 系统日志顶部概览指标卡与近期后台定时任务执行台账胶囊条。

import { Clock } from "lucide-react";
import type { SystemLogsSummaryResponse } from "@/lib/api/logs";

export function formatLogFileBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
}

function formatRemaining(seconds: number): string {
  const mins = Math.ceil(seconds / 60);
  return mins > 1 ? `约 ${mins} 分钟后自动恢复` : `${seconds} 秒后自动恢复`;
}

export function SystemLogsSummaryBar({
  summary,
}: {
  summary: SystemLogsSummaryResponse;
}) {
  return (
    <div className="space-y-3">
      <div className="grid gap-2.5 sm:grid-cols-4">
        <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/70 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">近 24h 错误（未读 / 总计）</div>
          <div className="mt-1 font-mono text-base font-bold tabular-nums text-foreground">
            <span className={summary.unread_errors_24h > 0 ? "text-danger" : ""}>
              {summary.unread_errors_24h}
            </span>
            <span className="mx-1 text-muted-foreground">/</span>
            <span>{summary.errors_24h}</span>
          </div>
        </div>

        <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/70 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">近 24h 警告 / 慢请求</div>
          <div className="mt-1 font-mono text-base font-bold tabular-nums text-foreground">
            {summary.warnings_24h}
          </div>
        </div>

        <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/70 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">当前后端日志级别</div>
          <div className="mt-1 flex items-center gap-1.5">
            <span className="font-mono text-sm font-bold text-foreground">
              {summary.effective_level}
            </span>
            {summary.debug_enabled && summary.debug_remaining_seconds > 0 ? (
              <span className="text-[11px] text-warning">
                {formatRemaining(summary.debug_remaining_seconds)}
              </span>
            ) : null}
          </div>
        </div>

        <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/70 px-3 py-2.5">
          <div className="text-[11px] text-muted-foreground">宿主机轮转日志文件</div>
          <div className="mt-1 font-mono text-sm font-semibold tabular-nums text-foreground">
            {summary.log_files.length > 0
              ? `${summary.log_files.length} 份（${formatLogFileBytes(summary.log_files[0].size_bytes)}）`
              : "仅 stdout"}
          </div>
        </div>
      </div>

      {summary.recent_jobs.length > 0 ? (
        <div className="space-y-1.5">
          <div className="flex items-center gap-1.5 text-xs font-medium text-muted-foreground">
            <Clock className="h-3.5 w-3.5" aria-hidden="true" />
            <span>最近后台定时任务台账</span>
          </div>
          <div className="flex flex-wrap gap-1.5">
            {summary.recent_jobs.slice(0, 8).map((job) => {
              const isFail = job.status === "failed" || job.level === "ERROR";
              const isPartial = job.status === "partial" || job.level === "WARNING";
              const cls = isFail
                ? "border-danger-border bg-danger-soft text-danger"
                : isPartial
                  ? "border-warning-border bg-warning-soft text-warning"
                  : "border-border bg-surface-subtle text-secondary-foreground";
              return (
                <span
                  key={job.job_id}
                  title={`${job.message} (${job.duration_ms ?? "--"}ms)`}
                  className={`inline-flex items-center gap-1.5 rounded-[var(--radius-sm)] border px-2 py-1 text-[11px] ${cls}`}
                >
                  <span className="font-mono font-medium">{job.job_id}</span>
                  <span className="font-mono tabular-nums opacity-80">
                    {job.duration_ms != null ? `${Math.round(job.duration_ms)}ms` : job.status}
                  </span>
                </span>
              );
            })}
          </div>
        </div>
      ) : null}
    </div>
  );
}

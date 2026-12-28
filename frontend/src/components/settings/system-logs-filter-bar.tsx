"use client";
// 系统日志筛选工具栏：视图切换（全量实时 vs 关键告警）、探针/自查降噪开关及多维检索表单。

import { Search } from "lucide-react";
import { UiSelect } from "@/components/ui/ui-select";
import type { SystemLogScope } from "@/lib/api/logs";

export interface SystemLogsFilterBarProps {
  scope: SystemLogScope;
  includeHealth: boolean;
  includeLogQueries: boolean;
  level: string;
  source: string;
  category: string;
  keyword: string;
  onScopeChange: (scope: SystemLogScope) => void;
  onIncludeHealthChange: (value: boolean) => void;
  onIncludeLogQueriesChange: (value: boolean) => void;
  onLevelChange: (value: string) => void;
  onSourceChange: (value: string) => void;
  onCategoryChange: (value: string) => void;
  onKeywordChange: (value: string) => void;
  onSubmitSearch: (e: React.FormEvent) => void;
}

export function SystemLogsFilterBar(props: SystemLogsFilterBarProps) {
  return (
    <div className="space-y-2.5">
      <div className="flex flex-wrap items-center justify-between gap-2 rounded-[var(--radius-sm)] border border-border bg-surface-subtle/60 px-3 py-2">
        <div className="flex flex-wrap items-center gap-1.5">
          {(
            [
              { id: "all", label: "全量实时日志（每一次请求 + 全部级别）" },
              { id: "events", label: "关键告警与台账（DB 30 天）" },
            ] as const
          ).map((tab) => {
            const active = props.scope === tab.id;
            return (
              <button
                key={tab.id}
                type="button"
                aria-pressed={active}
                onClick={() => props.onScopeChange(tab.id)}
                className={`rounded-[var(--radius-sm)] border px-2.5 py-1 text-xs font-medium transition-colors ${
                  active
                    ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                    : "border-transparent text-secondary-foreground hover:border-border hover:bg-surface"
                }`}
              >
                {tab.label}
              </button>
            );
          })}
        </div>

        {props.scope === "all" ? (
          <div className="flex flex-wrap items-center gap-3 text-xs text-muted-foreground">
            <label className="inline-flex cursor-pointer items-center gap-1.5">
              <input
                type="checkbox"
                checked={props.includeHealth}
                onChange={(e) => props.onIncludeHealthChange(e.target.checked)}
                className="accent-[var(--primary)]"
              />
              <span>含 /health 探针</span>
            </label>
            <label className="inline-flex cursor-pointer items-center gap-1.5">
              <input
                type="checkbox"
                checked={props.includeLogQueries}
                onChange={(e) => props.onIncludeLogQueriesChange(e.target.checked)}
                className="accent-[var(--primary)]"
              />
              <span>含日志页查询请求</span>
            </label>
          </div>
        ) : null}
      </div>

      <form
        onSubmit={props.onSubmitSearch}
        className="grid gap-2 sm:grid-cols-[130px_130px_140px_1fr_auto]"
      >
        <UiSelect
          ariaLabel="按日志级别筛选"
          value={props.level}
          onValueChange={props.onLevelChange}
          options={[
            { value: "", label: "全部级别" },
            { value: "ERROR,CRITICAL", label: "仅错误 (ERROR+)" },
            { value: "WARNING", label: "仅警告 (WARN)" },
            { value: "INFO", label: "信息 (INFO)" },
            { value: "DEBUG", label: "调试 (DEBUG)" },
          ]}
        />

        <UiSelect
          ariaLabel="按来源端筛选"
          value={props.source}
          onValueChange={props.onSourceChange}
          options={[
            { value: "", label: "全部来源" },
            { value: "backend", label: "后端 API" },
            { value: "scheduler", label: "定时任务" },
            { value: "web", label: "Web 端" },
            { value: "mobile", label: "移动端" },
          ]}
        />

        <UiSelect
          ariaLabel="按日志分类筛选"
          value={props.category}
          onValueChange={props.onCategoryChange}
          options={[
            { value: "", label: "全部分类" },
            { value: "http", label: "HTTP 请求" },
            { value: "exception", label: "服务异常" },
            { value: "job", label: "定时任务" },
            { value: "security", label: "安全审计" },
            { value: "market", label: "行情估值" },
            { value: "exchange", label: "交易所" },
            { value: "backup", label: "备份运维" },
            { value: "client", label: "客户端诊断" },
          ]}
        />

        <div className="relative">
          <Search
            className="pointer-events-none absolute left-2.5 top-1/2 h-3.5 w-3.5 -translate-y-1/2 text-muted-foreground"
            aria-hidden="true"
          />
          <input
            type="text"
            value={props.keyword}
            onChange={(e) => props.onKeywordChange(e.target.value)}
            placeholder="搜索路径、关键词、模块名或 #request_id..."
            className="ol-input h-9 w-full pl-8 pr-3 text-xs"
          />
        </div>

        <button type="submit" className="ol-tool-btn-primary h-9 px-3.5 text-xs">
          查询
        </button>
      </form>
    </div>
  );
}

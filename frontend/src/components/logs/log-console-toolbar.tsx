"use client";
// 独立日志控制台顶部操作栏：四应用物理分仓切换、24h 概览、实时跟踪、DEBUG 开关与多维筛选。

import {
  Bug,
  CheckCheck,
  Download,
  Radio,
  RefreshCw,
  Search,
} from "lucide-react";
import { formatBytes, LOG_APP_TABS } from "@/components/logs/log-console-meta";
import { UiSelect } from "@/components/ui/ui-select";
import {
  APP_SOURCE_LOG_FILE,
  type LogAppSource,
  type LogClientType,
  type SystemLogScope,
  type SystemLogsSummaryResponse,
} from "@/lib/api/logs";

export { formatBytes };

export interface LogConsoleToolbarProps {
  summary: SystemLogsSummaryResponse | null;
  appSource: LogAppSource;
  clientType: LogClientType;
  scope: SystemLogScope;
  liveTail: boolean;
  includeHealth: boolean;
  includeLogQueries: boolean;
  onlyWithSql: boolean;
  level: string;
  category: string;
  method: string;
  statusGroup: string;
  keyword: string;
  loading: boolean;
  busyAction: string | null;
  onAppSourceChange: (src: LogAppSource) => void;
  onClientTypeChange: (ct: LogClientType) => void;
  onScopeChange: (scope: SystemLogScope) => void;
  onToggleLiveTail: () => void;
  onIncludeHealthChange: (v: boolean) => void;
  onIncludeLogQueriesChange: (v: boolean) => void;
  onOnlyWithSqlChange: (v: boolean) => void;
  onLevelChange: (v: string) => void;
  onCategoryChange: (v: string) => void;
  onMethodChange: (v: string) => void;
  onStatusGroupChange: (v: string) => void;
  onKeywordChange: (v: string) => void;
  onSubmitSearch: (e: React.FormEvent) => void;
  onRefresh: () => void;
  onAcknowledge: () => void;
  onToggleDebug: () => void;
  onDownload: (filename: string) => void;
}

export function LogConsoleToolbar(props: LogConsoleToolbarProps) {
  const fileSizeMap = new Map<string, number>();
  for (const f of props.summary?.log_files ?? []) {
    fileSizeMap.set(f.filename, f.size_bytes);
  }
  const activeDownloadFile =
    props.appSource !== ""
      ? APP_SOURCE_LOG_FILE[props.appSource]
      : props.summary?.log_files[0]?.filename ?? "api.jsonl";
  const canDownloadActive = fileSizeMap.has(activeDownloadFile);
  const activeTabMeta = LOG_APP_TABS.find((t) => t.id === props.appSource) ?? LOG_APP_TABS[0];

  return (
    <section className="ol-surface-card space-y-3 p-4">
      {/* 第一行：应用分仓切换 + 核心运维动作 */}
      <div className="flex flex-wrap items-center justify-between gap-2.5">
        <div
          role="tablist"
          aria-label="应用日志分仓"
          className="flex flex-wrap items-center gap-1.5"
        >
          {LOG_APP_TABS.map((tab) => {
            const Icon = tab.icon;
            const active = props.appSource === tab.id;
            const size = tab.file ? fileSizeMap.get(tab.file) : undefined;
            return (
              <button
                key={tab.id || "all"}
                type="button"
                role="tab"
                aria-selected={active}
                onClick={() => props.onAppSourceChange(tab.id)}
                className={`inline-flex items-center gap-1.5 rounded-[var(--radius-sm)] border px-3 py-1.5 text-xs font-medium transition-colors ${
                  active
                    ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                    : "border-border bg-surface-subtle/60 text-secondary-foreground hover:border-border-strong hover:text-foreground"
                }`}
              >
                <Icon className="h-3.5 w-3.5" aria-hidden="true" />
                <span>{tab.label}</span>
                {size !== undefined ? (
                  <span className="font-mono text-[10.5px] tabular-nums opacity-75">
                    {formatBytes(size)}
                  </span>
                ) : null}
              </button>
            );
          })}
        </div>

        <div className="flex flex-wrap items-center gap-1.5">
          <button
            type="button"
            aria-pressed={props.liveTail}
            onClick={props.onToggleLiveTail}
            className={`ol-tool-btn h-8 px-2.5 text-xs ${
              props.liveTail
                ? "border-accent-border bg-accent-soft text-accent-ink"
                : ""
            }`}
          >
            <Radio
              className={`h-3.5 w-3.5 ${props.liveTail ? "animate-pulse" : ""}`}
              aria-hidden="true"
            />
            <span>{props.liveTail ? "实时跟踪 (3s)" : "实时跟踪"}</span>
          </button>

          <button
            type="button"
            disabled={props.busyAction !== null || !props.summary}
            onClick={props.onToggleDebug}
            className={`ol-tool-btn h-8 px-2.5 text-xs ${
              props.summary?.debug_enabled
                ? "border-warning-border bg-warning-soft text-warning"
                : ""
            }`}
            title="开启后放开后端 DEBUG 与 httpx 外网请求日志，30 分钟自动回落"
          >
            <Bug className="h-3.5 w-3.5" aria-hidden="true" />
            <span>
              {props.summary?.debug_enabled ? "关闭 DEBUG" : "开启 DEBUG (30m)"}
            </span>
          </button>

          <button
            type="button"
            disabled={
              props.busyAction !== null || (props.summary?.unread_errors_24h ?? 0) === 0
            }
            onClick={props.onAcknowledge}
            className="ol-tool-btn h-8 px-2.5 text-xs disabled:opacity-45"
          >
            <CheckCheck className="h-3.5 w-3.5" aria-hidden="true" />
            <span>
              标已读
              {props.summary && props.summary.unread_errors_24h > 0
                ? ` (${props.summary.unread_errors_24h})`
                : ""}
            </span>
          </button>

          <button
            type="button"
            disabled={props.busyAction !== null || !canDownloadActive}
            onClick={() => props.onDownload(activeDownloadFile)}
            title={`下载脱敏原始文件 ${activeDownloadFile}`}
            className="ol-tool-btn h-8 px-2.5 text-xs disabled:opacity-45"
          >
            <Download className="h-3.5 w-3.5" aria-hidden="true" />
            <span>下载 {activeDownloadFile}</span>
          </button>

          <button
            type="button"
            aria-label="立即刷新日志"
            disabled={props.loading}
            onClick={props.onRefresh}
            className="ol-tool-btn h-8 w-8 px-0"
          >
            <RefreshCw
              className={`h-3.5 w-3.5 ${props.loading ? "animate-spin" : ""}`}
              aria-hidden="true"
            />
          </button>
        </div>
      </div>

      {/* 当前分仓职责提示 + API 调用方快速筛选（全部 / 仅 Web / 仅移动端） */}
      <div className="flex flex-wrap items-center justify-between gap-2 rounded-[var(--radius-sm)] border border-border bg-surface-subtle/50 px-3 py-1.5 text-[11.5px] text-muted-foreground">
        <span>{activeTabMeta.hint}</span>
        {props.scope === "all" && (props.appSource === "backend" || props.appSource === "") ? (
          <div className="flex items-center gap-1">
            <span className="mr-1 text-[11px]">调用方：</span>
            {(
              [
                { id: "", label: "全部" },
                { id: "web", label: "仅 Web" },
                { id: "mobile", label: "仅移动端" },
              ] as const
            ).map((opt) => (
              <button
                key={opt.id || "all"}
                type="button"
                aria-pressed={props.clientType === opt.id}
                onClick={() => props.onClientTypeChange(opt.id)}
                className={`rounded-[var(--radius-sm)] border px-2 py-0.5 text-[11px] font-medium transition-colors ${
                  props.clientType === opt.id
                    ? "border-accent-border bg-accent-soft text-accent-ink"
                    : "border-transparent text-secondary-foreground hover:border-border hover:bg-surface"
                }`}
              >
                {opt.label}
              </button>
            ))}
          </div>
        ) : null}
      </div>

      {/* 第二行：数据源模式（全量实时文件 vs 30 天 DB 关键事件）+ 快捷过滤开关 */}
      <div className="flex flex-wrap items-center justify-between gap-2 border-t border-border pt-2.5 text-xs">
        <div className="flex flex-wrap items-center gap-2">
          <div className="inline-flex rounded-[var(--radius-sm)] border border-border bg-surface-subtle p-0.5">
            {(
              [
                { id: "all", label: "全量实时流" },
                { id: "events", label: "DB 关键告警 (30d)" },
              ] as const
            ).map((opt) => (
              <button
                key={opt.id}
                type="button"
                aria-pressed={props.scope === opt.id}
                onClick={() => props.onScopeChange(opt.id)}
                className={`rounded-[calc(var(--radius-sm)-2px)] px-2.5 py-1 text-[11.5px] font-medium transition-colors ${
                  props.scope === opt.id
                    ? "bg-surface text-foreground shadow-xs"
                    : "text-muted-foreground hover:text-foreground"
                }`}
              >
                {opt.label}
              </button>
            ))}
          </div>

          {props.summary ? (
            <div className="flex flex-wrap items-center gap-2 font-mono text-[11px] tabular-nums text-muted-foreground">
              <span>
                24h 错误{" "}
                <strong
                  className={
                    props.summary.errors_24h > 0 ? "text-danger" : "text-foreground"
                  }
                >
                  {props.summary.errors_24h}
                </strong>
              </span>
              <span>·</span>
              <span>
                警告 <strong className="text-foreground">{props.summary.warnings_24h}</strong>
              </span>
              <span>·</span>
              <span>
                级别{" "}
                <strong
                  className={
                    props.summary.debug_enabled ? "text-warning" : "text-foreground"
                  }
                >
                  {props.summary.effective_level}
                </strong>
              </span>
            </div>
          ) : null}
        </div>

        {props.scope === "all" ? (
          <div className="flex flex-wrap items-center gap-3 text-[11.5px] text-muted-foreground">
            {props.appSource === "backend" || props.appSource === "" ? (
              <label className="inline-flex cursor-pointer items-center gap-1.5">
                <input
                  type="checkbox"
                  checked={props.onlyWithSql}
                  onChange={(e) => props.onOnlyWithSqlChange(e.target.checked)}
                  className="accent-[var(--primary)]"
                />
                <span>仅看含 SQL 请求</span>
              </label>
            ) : null}
            <label className="inline-flex cursor-pointer items-center gap-1.5">
              <input
                type="checkbox"
                checked={props.includeHealth}
                onChange={(e) => props.onIncludeHealthChange(e.target.checked)}
                className="accent-[var(--primary)]"
              />
              <span>含 /health</span>
            </label>
            <label className="inline-flex cursor-pointer items-center gap-1.5">
              <input
                type="checkbox"
                checked={props.includeLogQueries}
                onChange={(e) => props.onIncludeLogQueriesChange(e.target.checked)}
                className="accent-[var(--primary)]"
              />
              <span>含日志查询自身</span>
            </label>
          </div>
        ) : null}
      </div>

      {/* 第三行：多维筛选与关键词/#request_id 搜索 */}
      <form
        onSubmit={props.onSubmitSearch}
        className="grid gap-2 md:grid-cols-[120px_115px_125px_125px_1fr_auto]"
      >
        <UiSelect
          ariaLabel="按日志级别筛选"
          value={props.level}
          onValueChange={props.onLevelChange}
          options={[
            { value: "", label: "全部级别" },
            { value: "ERROR,CRITICAL", label: "错误 (ERROR+)" },
            { value: "WARNING", label: "警告 (WARN)" },
            { value: "INFO", label: "信息 (INFO)" },
            { value: "DEBUG", label: "调试 (DEBUG)" },
          ]}
        />

        <UiSelect
          ariaLabel="按 HTTP 方法筛选"
          value={props.method}
          onValueChange={props.onMethodChange}
          options={[
            { value: "", label: "全部方法" },
            { value: "GET", label: "GET" },
            { value: "POST", label: "POST" },
            { value: "PATCH", label: "PATCH" },
            { value: "PUT", label: "PUT" },
            { value: "DELETE", label: "DELETE" },
          ]}
        />

        <UiSelect
          ariaLabel="按 HTTP 状态筛选"
          value={props.statusGroup}
          onValueChange={props.onStatusGroupChange}
          options={[
            { value: "", label: "全部状态" },
            { value: "2xx", label: "成功 (2xx)" },
            { value: "4xx", label: "客户端错 (4xx)" },
            { value: "5xx", label: "服务端错 (5xx)" },
            { value: "slow", label: "慢请求 (>1.5s)" },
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
            placeholder="搜接口路径、SQL、参数值、关键词或 #request_id..."
            className="ol-input h-9 w-full pl-8 pr-3 text-xs"
          />
        </div>

        <button type="submit" className="ol-tool-btn-primary h-9 px-3.5 text-xs">
          筛选
        </button>
      </form>
    </section>
  );
}

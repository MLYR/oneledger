"use client";
// 设置页「系统日志与诊断」分区：提供近 24h 告警摘要、临时 DEBUG 开关、任务台账、原始下载与多维日志检索。

import { useCallback, useEffect, useState } from "react";
import {
  Bug,
  CheckCheck,
  Download,
  Radio,
  RefreshCw,
  Terminal,
} from "lucide-react";
import { SystemLogRow } from "@/components/settings/system-log-row";
import { SystemLogsFilterBar } from "@/components/settings/system-logs-filter-bar";
import {
  formatLogFileBytes,
  SystemLogsSummaryBar,
} from "@/components/settings/system-logs-summary-bar";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { formatApiError } from "@/lib/api/client";
import {
  type SystemLogItem,
  type SystemLogScope,
  type SystemLogsSummaryResponse,
  acknowledgeSystemLogs,
  downloadSystemLogFile,
  getSystemLogsSummary,
  listSystemLogs,
  setSystemLogDebugMode,
} from "@/lib/api/logs";

const PAGE_SIZE = 50;

export function SystemLogsSection() {
  const [summary, setSummary] = useState<SystemLogsSummaryResponse | null>(null);
  const [items, setItems] = useState<SystemLogItem[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);

  const [scope, setScope] = useState<SystemLogScope>("all");
  const [includeHealth, setIncludeHealth] = useState(false);
  const [includeLogQueries, setIncludeLogQueries] = useState(false);
  const [liveTail, setLiveTail] = useState(false);
  const [level, setLevel] = useState("");
  const [source, setSource] = useState("");
  const [category, setCategory] = useState("");
  const [keyword, setKeyword] = useState("");
  const [appliedKeyword, setAppliedKeyword] = useState("");

  const [loading, setLoading] = useState(true);
  const [busyAction, setBusyAction] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const loadAll = useCallback(
    async (targetPage: number, queryKeyword: string, silent = false) => {
      if (!silent) setLoading(true);
      setError(null);
      try {
        const [sumRes, listRes] = await Promise.all([
          getSystemLogsSummary(),
          listSystemLogs({
            scope,
            level: level || undefined,
            source: source || undefined,
            category: category || undefined,
            q: queryKeyword.trim() || undefined,
            include_health: includeHealth,
            include_log_queries: includeLogQueries,
            page: targetPage,
            page_size: PAGE_SIZE,
          }),
        ]);
        setSummary(sumRes);
        setItems(listRes.items);
        setTotal(listRes.total);
      } catch (err) {
        if (!silent) setError(formatApiError(err, "加载系统日志失败"));
      } finally {
        if (!silent) setLoading(false);
      }
    },
    [scope, level, source, category, includeHealth, includeLogQueries],
  );

  useEffect(() => {
    void loadAll(page, appliedKeyword);
  }, [loadAll, page, appliedKeyword]);

  // 实时跟踪模式：开启后仅在第 1 页每 3 秒静默拉取最新日志。
  useEffect(() => {
    if (!liveTail || page !== 1) return;
    const timer = window.setInterval(() => {
      void loadAll(1, appliedKeyword, true);
    }, 3_000);
    return () => window.clearInterval(timer);
  }, [liveTail, page, appliedKeyword, loadAll]);

  async function handleAcknowledge() {
    setBusyAction("ack");
    setError(null);
    try {
      await acknowledgeSystemLogs();
      setNotice("已将近 24 小时错误标记为已读");
      await loadAll(page, appliedKeyword);
    } catch (err) {
      setError(formatApiError(err, "标记已读失败"));
    } finally {
      setBusyAction(null);
    }
  }

  async function handleToggleDebug() {
    if (!summary) return;
    setBusyAction("debug");
    setError(null);
    try {
      const nextEnabled = !summary.debug_enabled;
      await setSystemLogDebugMode(nextEnabled, 30);
      setNotice(
        nextEnabled
          ? "已临时开启后端 DEBUG 日志（30 分钟后自动恢复 INFO）"
          : "已关闭临时 DEBUG 日志模式",
      );
      await loadAll(page, appliedKeyword);
    } catch (err) {
      setError(formatApiError(err, "切换 DEBUG 模式失败"));
    } finally {
      setBusyAction(null);
    }
  }

  async function handleDownload(filename?: string) {
    setBusyAction("download");
    setError(null);
    try {
      await downloadSystemLogFile(filename);
      setNotice(`已开始下载脱敏日志文件 ${filename ?? "api.jsonl"}`);
    } catch (err) {
      setError(formatApiError(err, "下载原始日志文件失败"));
    } finally {
      setBusyAction(null);
    }
  }

  function handleSearchSubmit(e: React.FormEvent) {
    e.preventDefault();
    setPage(1);
    setAppliedKeyword(keyword);
  }

  function handleQuickFilterRequestId(rid: string) {
    setKeyword(rid);
    setAppliedKeyword(rid);
    setPage(1);
  }

  const totalPages = Math.max(1, Math.ceil(total / PAGE_SIZE));

  return (
    <section className="ol-surface-card space-y-4 p-5 sm:p-6">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="space-y-1">
          <div className="flex items-center gap-2">
            <Terminal className="h-4 w-4 text-accent-ink" aria-hidden="true" />
            <h2 className="text-[15.5px] font-bold text-foreground">系统日志与诊断</h2>
            {summary && summary.unread_errors_24h > 0 ? (
              <span className="rounded-[var(--radius-sm)] border border-danger-border bg-danger-soft px-2 py-0.5 font-mono text-[11px] font-semibold tabular-nums text-danger">
                {summary.unread_errors_24h} 条未读错误
              </span>
            ) : null}
          </div>
          <p className="text-xs text-muted-foreground">
            默认展示全量实时日志流（每一次 HTTP 请求、所有 DEBUG/INFO/WARN/ERROR、定时任务与客户端上报，全通道自动脱敏），也可切至 30 天关键告警表。
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            aria-pressed={liveTail}
            onClick={() => {
              setPage(1);
              setLiveTail((v) => !v);
            }}
            className={`ol-tool-btn h-8 px-2.5 text-xs ${
              liveTail ? "border-accent-border bg-accent-soft text-accent-ink" : ""
            }`}
          >
            <Radio
              className={`h-3.5 w-3.5 ${liveTail ? "animate-pulse" : ""}`}
              aria-hidden="true"
            />
            <span>{liveTail ? "实时刷新中 (3s)" : "实时刷新"}</span>
          </button>

          <button
            type="button"
            disabled={busyAction !== null || (summary?.unread_errors_24h ?? 0) === 0}
            onClick={() => void handleAcknowledge()}
            className="ol-tool-btn h-8 px-2.5 text-xs disabled:opacity-50"
          >
            <CheckCheck className="h-3.5 w-3.5" aria-hidden="true" />
            <span>全部标已读</span>
          </button>

          <button
            type="button"
            disabled={busyAction !== null || !summary}
            onClick={() => void handleToggleDebug()}
            className={`ol-tool-btn h-8 px-2.5 text-xs ${
              summary?.debug_enabled
                ? "border-warning-border bg-warning-soft text-warning"
                : ""
            }`}
          >
            <Bug className="h-3.5 w-3.5" aria-hidden="true" />
            <span>
              {summary?.debug_enabled ? "关闭临时 DEBUG" : "临时开启 DEBUG (30m)"}
            </span>
          </button>

          <button
            type="button"
            disabled={busyAction !== null || (summary?.log_files.length ?? 0) === 0}
            onClick={() => void handleDownload(summary?.log_files[0]?.filename)}
            className="ol-tool-btn h-8 px-2.5 text-xs disabled:opacity-50"
            title={
              summary?.log_files[0]
                ? `${summary.log_files[0].filename} (${formatLogFileBytes(summary.log_files[0].size_bytes)})`
                : "暂无原始日志文件"
            }
          >
            <Download className="h-3.5 w-3.5" aria-hidden="true" />
            <span>下载原始 JSONL</span>
          </button>

          <button
            type="button"
            aria-label="刷新系统日志"
            disabled={loading}
            onClick={() => void loadAll(page, appliedKeyword)}
            className="ol-tool-btn h-8 w-8 px-0"
          >
            <RefreshCw
              className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`}
              aria-hidden="true"
            />
          </button>
        </div>
      </div>

      {summary ? <SystemLogsSummaryBar summary={summary} /> : null}

      <SystemLogsFilterBar
        scope={scope}
        includeHealth={includeHealth}
        includeLogQueries={includeLogQueries}
        level={level}
        source={source}
        category={category}
        keyword={keyword}
        onScopeChange={(val) => {
          setScope(val);
          setPage(1);
        }}
        onIncludeHealthChange={(val) => {
          setIncludeHealth(val);
          setPage(1);
        }}
        onIncludeLogQueriesChange={(val) => {
          setIncludeLogQueries(val);
          setPage(1);
        }}
        onLevelChange={(val) => {
          setLevel(val);
          setPage(1);
        }}
        onSourceChange={(val) => {
          setSource(val);
          setPage(1);
        }}
        onCategoryChange={(val) => {
          setCategory(val);
          setPage(1);
        }}
        onKeywordChange={setKeyword}
        onSubmitSearch={handleSearchSubmit}
      />

      <NoticeBanner
        message={notice}
        variant="success"
        autoHideMs={4000}
        onDismiss={() => setNotice(null)}
      />
      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      {/* 日志明细列表 */}
      <div className="space-y-2">
        {loading && items.length === 0 ? (
          <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/50 px-4 py-8 text-center text-xs text-muted-foreground">
            正在加载系统日志...
          </div>
        ) : items.length === 0 ? (
          <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/50 px-4 py-8 text-center text-xs text-muted-foreground">
            当前筛选条件下暂无系统日志记录。
          </div>
        ) : (
          items.map((item) => (
            <SystemLogRow
              key={item.id}
              item={item}
              onSelectRequestId={handleQuickFilterRequestId}
            />
          ))
        )}
      </div>

      {/* 底部分页栏 */}
      <div className="flex flex-wrap items-center justify-between gap-2 border-t border-border pt-3 text-xs text-muted-foreground">
        <span className="font-mono tabular-nums">
          共 {total} 条 · 第 {page} / {totalPages} 页
        </span>
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            disabled={page <= 1 || loading}
            onClick={() => setPage((p) => Math.max(1, p - 1))}
            className="ol-tool-btn h-7 px-2.5 text-xs disabled:opacity-45"
          >
            上一页
          </button>
          <button
            type="button"
            disabled={page >= totalPages || loading}
            onClick={() => setPage((p) => Math.min(totalPages, p + 1))}
            className="ol-tool-btn h-7 px-2.5 text-xs disabled:opacity-45"
          >
            下一页
          </button>
        </div>
      </div>
    </section>
  );
}

"use client";
// 设置页「系统日志与诊断」分区：提供近 24h 告警摘要、临时 DEBUG 开关、任务台账、原始下载与多维日志检索。

import { useCallback, useEffect, useState } from "react";
import {
  Bug,
  CheckCheck,
  Download,
  RefreshCw,
  Search,
  Terminal,
} from "lucide-react";
import { SystemLogRow } from "@/components/settings/system-log-row";
import {
  formatLogFileBytes,
  SystemLogsSummaryBar,
} from "@/components/settings/system-logs-summary-bar";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { UiSelect } from "@/components/ui/ui-select";
import { formatApiError } from "@/lib/api/client";
import {
  type SystemLogItem,
  type SystemLogsSummaryResponse,
  acknowledgeSystemLogs,
  downloadSystemLogFile,
  getSystemLogsSummary,
  listSystemLogs,
  setSystemLogDebugMode,
} from "@/lib/api/logs";

const PAGE_SIZE = 25;

export function SystemLogsSection() {
  const [summary, setSummary] = useState<SystemLogsSummaryResponse | null>(null);
  const [items, setItems] = useState<SystemLogItem[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);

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
    async (targetPage: number, queryKeyword: string) => {
      setLoading(true);
      setError(null);
      try {
        const [sumRes, listRes] = await Promise.all([
          getSystemLogsSummary(),
          listSystemLogs({
            level: level || undefined,
            source: source || undefined,
            category: category || undefined,
            q: queryKeyword.trim() || undefined,
            page: targetPage,
            page_size: PAGE_SIZE,
          }),
        ]);
        setSummary(sumRes);
        setItems(listRes.items);
        setTotal(listRes.total);
      } catch (err) {
        setError(formatApiError(err, "加载系统日志失败"));
      } finally {
        setLoading(false);
      }
    },
    [level, source, category],
  );

  useEffect(() => {
    void loadAll(page, appliedKeyword);
  }, [loadAll, page, appliedKeyword]);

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
            聚合服务端异常堆栈、定时任务执行台账、安全运维审计及 Web/移动端上报诊断事件（全通道自动脱敏）。
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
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

      {/* 多维筛选工具栏 */}
      <form
        onSubmit={handleSearchSubmit}
        className="grid gap-2 sm:grid-cols-[130px_130px_140px_1fr_auto]"
      >
        <UiSelect
          ariaLabel="按日志级别筛选"
          value={level}
          onValueChange={(val) => {
            setLevel(val);
            setPage(1);
          }}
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
          value={source}
          onValueChange={(val) => {
            setSource(val);
            setPage(1);
          }}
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
          value={category}
          onValueChange={(val) => {
            setCategory(val);
            setPage(1);
          }}
          options={[
            { value: "", label: "全部分类" },
            { value: "exception", label: "服务异常" },
            { value: "http", label: "HTTP / 慢请求" },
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
            value={keyword}
            onChange={(e) => setKeyword(e.target.value)}
            placeholder="搜索关键词、模块名或 #request_id..."
            className="ol-input h-9 w-full pl-8 pr-3 text-xs"
          />
        </div>

        <button type="submit" className="ol-tool-btn-primary h-9 px-3.5 text-xs">
          查询
        </button>
      </form>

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

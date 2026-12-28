"use client";
// 独立日志控制台页面（/logs）：按 API/Web/移动端/后台任务物理分仓展示每次请求参数、响应体与执行 SQL。

import { useCallback, useEffect, useState } from "react";
import { Terminal } from "lucide-react";
import { LogConsoleToolbar } from "@/components/logs/log-console-toolbar";
import { LogDetailInspector } from "@/components/logs/log-detail-inspector";
import { LogStreamList } from "@/components/logs/log-stream-list";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { formatApiError } from "@/lib/api/client";
import {
  type LogAppSource,
  type LogClientType,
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

export default function LogsConsolePage() {
  const [summary, setSummary] = useState<SystemLogsSummaryResponse | null>(null);
  const [items, setItems] = useState<SystemLogItem[]>([]);
  const [selectedItem, setSelectedItem] = useState<SystemLogItem | null>(null);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);

  const [appSource, setAppSource] = useState<LogAppSource>("backend");
  const [clientType, setClientType] = useState<LogClientType>("");
  const [scope, setScope] = useState<SystemLogScope>("all");
  const [liveTail, setLiveTail] = useState(false);
  const [includeHealth, setIncludeHealth] = useState(false);
  const [includeLogQueries, setIncludeLogQueries] = useState(false);
  const [onlyWithSql, setOnlyWithSql] = useState(false);
  const [level, setLevel] = useState("");
  const [category, setCategory] = useState("");
  const [method, setMethod] = useState("");
  const [statusGroup, setStatusGroup] = useState("");
  const [keyword, setKeyword] = useState("");
  const [appliedKeyword, setAppliedKeyword] = useState("");

  const [loading, setLoading] = useState(true);
  const [busyAction, setBusyAction] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const loadLogs = useCallback(
    async (targetPage: number, queryKeyword: string, silent = false) => {
      if (!silent) setLoading(true);
      setError(null);
      try {
        const [sumRes, listRes] = await Promise.all([
          getSystemLogsSummary(),
          listSystemLogs({
            scope,
            source: appSource || undefined,
            client_type:
              appSource === "backend" || appSource === "" ? clientType || undefined : undefined,
            level: level || undefined,
            category: category || undefined,
            method: method || undefined,
            status_group: statusGroup || undefined,
            has_sql: onlyWithSql || undefined,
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
        setSelectedItem((prev) => {
          if (prev) {
            const stillPresent = listRes.items.find((it) => it.id === prev.id);
            if (stillPresent) return stillPresent;
          }
          return listRes.items[0] ?? null;
        });
      } catch (err) {
        if (!silent) setError(formatApiError(err, "加载系统日志失败"));
      } finally {
        if (!silent) setLoading(false);
      }
    },
    [
      scope,
      appSource,
      clientType,
      level,
      category,
      method,
      statusGroup,
      onlyWithSql,
      includeHealth,
      includeLogQueries,
    ],
  );

  useEffect(() => {
    void loadLogs(page, appliedKeyword);
  }, [loadLogs, page, appliedKeyword]);

  // 实时跟踪模式：开启后在第 1 页每 3 秒静默拉取最新分仓日志。
  useEffect(() => {
    if (!liveTail || page !== 1) return;
    const timer = window.setInterval(() => {
      void loadLogs(1, appliedKeyword, true);
    }, 3_000);
    return () => window.clearInterval(timer);
  }, [liveTail, page, appliedKeyword, loadLogs]);

  async function handleAcknowledge() {
    setBusyAction("ack");
    setError(null);
    try {
      await acknowledgeSystemLogs();
      setNotice("已将近 24 小时错误标记为已读");
      await loadLogs(page, appliedKeyword);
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
      const next = !summary.debug_enabled;
      await setSystemLogDebugMode(next, 30);
      setNotice(
        next
          ? "已临时开启后端 DEBUG 与 httpx 外网请求日志（30 分钟后自动恢复）"
          : "已关闭临时 DEBUG 模式",
      );
      await loadLogs(page, appliedKeyword);
    } catch (err) {
      setError(formatApiError(err, "切换 DEBUG 模式失败"));
    } finally {
      setBusyAction(null);
    }
  }

  async function handleDownload(filename: string) {
    setBusyAction("download");
    setError(null);
    try {
      await downloadSystemLogFile(filename);
      setNotice(`已开始下载脱敏原始日志 ${filename}`);
    } catch (err) {
      setError(formatApiError(err, "下载日志文件失败"));
    } finally {
      setBusyAction(null);
    }
  }

  function handleTraceRequestId(rid: string) {
    // 跨应用追踪同一条 Request ID 时自动切换到「全部应用」以便同时看到 Web/API/移动端链路。
    setAppSource("");
    setScope("all");
    setKeyword(rid);
    setAppliedKeyword(rid);
    setPage(1);
  }

  return (
    <main className="mx-auto max-w-[1440px] space-y-4 px-4 py-5 sm:px-6">
      <PageBanner
        title="系统日志控制台"
        description="按 API 端 / Web 端 / 移动端 / 后台任务分仓实时追踪每次请求参数、响应体与执行 SQL（全通道强制脱敏）"
        actions={
          <span className="inline-flex items-center gap-1.5 rounded-[var(--radius-sm)] border border-border bg-surface-subtle px-2.5 py-1 font-mono text-[11px] text-muted-foreground">
            <Terminal className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
            <span>/logs · Request & SQL Inspector</span>
          </span>
        }
      />

      <LogConsoleToolbar
        summary={summary}
        appSource={appSource}
        clientType={clientType}
        scope={scope}
        liveTail={liveTail}
        includeHealth={includeHealth}
        includeLogQueries={includeLogQueries}
        onlyWithSql={onlyWithSql}
        level={level}
        category={category}
        method={method}
        statusGroup={statusGroup}
        keyword={keyword}
        loading={loading}
        busyAction={busyAction}
        onAppSourceChange={(src) => {
          setAppSource(src);
          setPage(1);
        }}
        onClientTypeChange={(ct) => {
          setClientType(ct);
          setPage(1);
        }}
        onScopeChange={(nextScope) => {
          setScope(nextScope);
          setPage(1);
        }}
        onToggleLiveTail={() => {
          setPage(1);
          setLiveTail((v) => !v);
        }}
        onIncludeHealthChange={(v) => {
          setIncludeHealth(v);
          setPage(1);
        }}
        onIncludeLogQueriesChange={(v) => {
          setIncludeLogQueries(v);
          setPage(1);
        }}
        onOnlyWithSqlChange={(v) => {
          setOnlyWithSql(v);
          setPage(1);
        }}
        onLevelChange={(v) => {
          setLevel(v);
          setPage(1);
        }}
        onCategoryChange={(v) => {
          setCategory(v);
          setPage(1);
        }}
        onMethodChange={(v) => {
          setMethod(v);
          setPage(1);
        }}
        onStatusGroupChange={(v) => {
          setStatusGroup(v);
          setPage(1);
        }}
        onKeywordChange={setKeyword}
        onSubmitSearch={(e) => {
          e.preventDefault();
          setPage(1);
          setAppliedKeyword(keyword);
        }}
        onRefresh={() => void loadLogs(page, appliedKeyword)}
        onAcknowledge={() => void handleAcknowledge()}
        onToggleDebug={() => void handleToggleDebug()}
        onDownload={(fname) => void handleDownload(fname)}
      />

      <NoticeBanner
        message={notice}
        variant="success"
        autoHideMs={4000}
        onDismiss={() => setNotice(null)}
      />
      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      {/* 左右分栏主从检视工作台（桌面双栏，窄窗自动叠放） */}
      <div className="grid gap-4 lg:grid-cols-[minmax(380px,43%)_1fr]">
        <LogStreamList
          items={items}
          selectedId={selectedItem?.id ?? null}
          loading={loading}
          total={total}
          page={page}
          pageSize={PAGE_SIZE}
          onSelect={setSelectedItem}
          onPageChange={setPage}
        />

        <LogDetailInspector
          item={selectedItem}
          onTraceRequestId={handleTraceRequestId}
        />
      </div>
    </main>
  );
}

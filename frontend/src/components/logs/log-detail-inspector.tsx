"use client";
// 日志控制台右侧 4-Tab 专业详情检视器：概览、请求参数(Query/Headers/Body)、响应体与执行 SQL 列表。

import { useState } from "react";
import { Check, Copy, Database, Link2 } from "lucide-react";
import type { SystemLogItem } from "@/lib/api/logs";
import { formatLocalClockTime, formatLocalDate } from "@/lib/format";
import { formatBytes } from "@/components/logs/log-console-toolbar";

type InspectorTab = "overview" | "request" | "response" | "sql";

interface SqlQueryEntry {
  index?: number;
  sql?: string;
  params?: unknown;
  duration_ms?: number;
  rowcount?: number;
  executemany?: boolean;
  error?: string;
}

function prettyFormat(value: unknown): string {
  if (typeof value === "string") return value;
  try {
    return JSON.stringify(value, null, 2);
  } catch {
    return String(value);
  }
}

function CopyButton({ text, label = "复制" }: { text: string; label?: string }) {
  const [copied, setCopied] = useState(false);

  async function handleCopy() {
    try {
      await navigator.clipboard.writeText(text);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1500);
    } catch {
      // 忽略剪贴板受限
    }
  }

  return (
    <button
      type="button"
      onClick={() => void handleCopy()}
      className="inline-flex items-center gap-1 rounded-[var(--radius-sm)] border border-border bg-surface px-2 py-0.5 text-[11px] text-secondary-foreground transition-colors hover:border-accent-border hover:text-accent-ink"
    >
      {copied ? (
        <Check className="h-3 w-3 text-success" aria-hidden="true" />
      ) : (
        <Copy className="h-3 w-3" aria-hidden="true" />
      )}
      <span>{copied ? "已复制" : label}</span>
    </button>
  );
}

export function LogDetailInspector({
  item,
  onTraceRequestId,
}: {
  item: SystemLogItem | null;
  onTraceRequestId: (requestId: string) => void;
}) {
  const [tab, setTab] = useState<InspectorTab>("overview");

  if (!item) {
    return (
      <section className="ol-surface-card flex min-h-[320px] items-center justify-center p-8 text-center text-xs text-muted-foreground lg:h-[calc(100vh-290px)] lg:min-h-[540px]">
        点击左侧任意一条日志，即可查看完整请求参数、响应体与 SQL 执行明细。
      </section>
    );
  }

  const ctx = item.context ?? {};
  const method = typeof ctx.method === "string" ? ctx.method : null;
  const path = typeof ctx.path === "string" ? ctx.path : null;
  const status = typeof ctx.status_code === "number" ? ctx.status_code : null;
  const durationMs = typeof ctx.duration_ms === "number" ? ctx.duration_ms : null;
  const reqBytes = typeof ctx.request_bytes === "number" ? ctx.request_bytes : null;
  const respBytes = typeof ctx.response_bytes === "number" ? ctx.response_bytes : null;
  const queryParams =
    ctx.query_params && typeof ctx.query_params === "object"
      ? (ctx.query_params as Record<string, unknown>)
      : null;
  const reqHeaders =
    ctx.request_headers && typeof ctx.request_headers === "object"
      ? (ctx.request_headers as Record<string, unknown>)
      : null;
  const reqBody = ctx.request_body;
  const respBody = ctx.response_body;
  const sqlQueries: SqlQueryEntry[] = Array.isArray(ctx.sql_queries)
    ? (ctx.sql_queries as SqlQueryEntry[])
    : [];
  const sqlTotalMs = typeof ctx.sql_total_ms === "number" ? ctx.sql_total_ms : 0;
  const tracebackText =
    item.traceback || (typeof ctx.traceback === "string" ? ctx.traceback : null);

  const extraOverviewCtx: Record<string, unknown> = {};
  const reservedKeys = new Set([
    "query_params",
    "request_headers",
    "request_body",
    "response_body",
    "sql_queries",
    "traceback",
  ]);
  for (const [k, v] of Object.entries(ctx)) {
    if (!reservedKeys.has(k)) extraOverviewCtx[k] = v;
  }

  const hasReqData = Boolean(queryParams || reqHeaders || reqBody !== undefined);
  const hasRespData = respBody !== undefined;

  return (
    <section className="ol-surface-card flex flex-col overflow-hidden lg:h-[calc(100vh-290px)] lg:min-h-[540px]">
      {/* 头部摘要 */}
      <div className="space-y-2 border-b border-border px-4 py-3">
        <div className="flex flex-wrap items-start justify-between gap-2">
          <div className="min-w-0 flex-1">
            <div className="flex flex-wrap items-center gap-1.5">
              {method && status !== null ? (
                <span
                  className={`rounded-[var(--radius-sm)] border px-2 py-0.5 font-mono text-[11px] font-bold tabular-nums ${
                    status >= 500
                      ? "border-danger-border bg-danger-soft text-danger"
                      : status >= 400
                        ? "border-warning-border bg-warning-soft text-warning"
                        : "border-accent-border bg-accent-soft text-accent-ink"
                  }`}
                >
                  {method} {status}
                </span>
              ) : (
                <span className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle px-2 py-0.5 font-mono text-[11px] font-bold text-foreground">
                  {item.level}
                </span>
              )}
              <span className="font-mono text-xs font-semibold text-foreground">
                {path ?? item.logger_name ?? item.category}
              </span>
            </div>
            <p className="mt-1 break-words text-xs text-muted-foreground">{item.message}</p>
          </div>

          <div className="flex shrink-0 flex-wrap items-center gap-1.5">
            {item.request_id ? (
              <>
                <button
                  type="button"
                  onClick={() => onTraceRequestId(item.request_id ?? "")}
                  title="跨应用按此 Request ID 串联查看 Web/API/移动端整条链路"
                  className="inline-flex items-center gap-1 rounded-[var(--radius-sm)] border border-accent-border bg-accent-soft px-2 py-0.5 font-mono text-[11px] font-medium text-accent-ink transition-opacity hover:opacity-85"
                >
                  <Link2 className="h-3 w-3" aria-hidden="true" />
                  <span>追踪 #{item.request_id}</span>
                </button>
                <CopyButton text={item.request_id} label="ID" />
              </>
            ) : null}
          </div>
        </div>

        {/* 4 个详情检视子标签 */}
        <div className="flex flex-wrap items-center gap-1 pt-0.5">
          {(
            [
              { id: "overview", label: "概览" },
              { id: "request", label: hasReqData ? "请求参数 ●" : "请求参数" },
              { id: "response", label: hasRespData ? "响应体 ●" : "响应体" },
              { id: "sql", label: `执行 SQL (${sqlQueries.length})` },
            ] as const
          ).map((t) => (
            <button
              key={t.id}
              type="button"
              aria-pressed={tab === t.id}
              onClick={() => setTab(t.id)}
              className={`rounded-[var(--radius-sm)] border px-2.5 py-1 text-xs font-medium transition-colors ${
                tab === t.id
                  ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                  : "border-transparent text-secondary-foreground hover:border-border hover:bg-surface-subtle"
              }`}
            >
              {t.label}
            </button>
          ))}
        </div>
      </div>

      {/* 内容区 */}
      <div className="flex-1 space-y-3 overflow-y-auto p-4 text-xs">
        {tab === "overview" ? (
          <>
            <div className="grid gap-2 sm:grid-cols-4">
              <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/60 px-3 py-2">
                <div className="text-[10.5px] text-muted-foreground">发生时间</div>
                <div className="mt-0.5 font-mono text-[11.5px] tabular-nums text-foreground">
                  {formatLocalDate(item.created_at)} {formatLocalClockTime(item.created_at, true)}
                </div>
              </div>
              <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/60 px-3 py-2">
                <div className="text-[10.5px] text-muted-foreground">总耗时 / SQL 耗时</div>
                <div className="mt-0.5 font-mono text-[11.5px] tabular-nums text-foreground">
                  {durationMs !== null ? `${durationMs} ms` : "--"}
                  {sqlQueries.length > 0 ? ` / ${sqlTotalMs} ms` : ""}
                </div>
              </div>
              <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/60 px-3 py-2">
                <div className="text-[10.5px] text-muted-foreground">请求 / 响应体积</div>
                <div className="mt-0.5 font-mono text-[11.5px] tabular-nums text-foreground">
                  {reqBytes !== null ? formatBytes(reqBytes) : "--"} /{" "}
                  {respBytes !== null ? formatBytes(respBytes) : "--"}
                </div>
              </div>
              <div className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle/60 px-3 py-2">
                <div className="text-[10.5px] text-muted-foreground">来源 / 分类</div>
                <div className="mt-0.5 font-mono text-[11.5px] text-foreground">
                  {item.source} · {item.category}
                </div>
              </div>
            </div>

            {tracebackText ? (
              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <span className="font-semibold text-danger">异常堆栈（已脱敏）</span>
                  <CopyButton text={tracebackText} label="复制堆栈" />
                </div>
                <pre className="max-h-72 overflow-auto rounded-[var(--radius-sm)] border border-danger-border bg-danger-soft/35 p-3 font-mono text-[11px] leading-relaxed text-foreground">
                  {tracebackText}
                </pre>
              </div>
            ) : null}

            <div className="space-y-1.5">
              <div className="flex items-center justify-between">
                <span className="font-semibold text-secondary-foreground">基础元数据</span>
                <CopyButton text={prettyFormat(extraOverviewCtx)} label="复制 JSON" />
              </div>
              <pre className="overflow-auto rounded-[var(--radius-sm)] border border-border bg-background/75 p-3 font-mono text-[11px] leading-relaxed text-foreground">
                {prettyFormat(extraOverviewCtx)}
              </pre>
            </div>
          </>
        ) : null}

        {tab === "request" ? (
          hasReqData ? (
            <>
              {queryParams && Object.keys(queryParams).length > 0 ? (
                <div className="space-y-1.5">
                  <div className="flex items-center justify-between">
                    <span className="font-semibold text-secondary-foreground">
                      Query 查询参数
                    </span>
                    <CopyButton text={prettyFormat(queryParams)} label="复制" />
                  </div>
                  <div className="overflow-hidden rounded-[var(--radius-sm)] border border-border">
                    <table className="w-full text-left font-mono text-[11px]">
                      <tbody className="divide-y divide-border">
                        {Object.entries(queryParams).map(([k, v]) => (
                          <tr key={k} className="bg-surface-subtle/40">
                            <td className="w-40 px-3 py-1.5 font-semibold text-secondary-foreground">
                              {k}
                            </td>
                            <td className="break-all px-3 py-1.5 text-foreground">
                              {typeof v === "string" ? v : JSON.stringify(v)}
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                </div>
              ) : null}

              {reqBody !== undefined ? (
                <div className="space-y-1.5">
                  <div className="flex items-center justify-between">
                    <span className="font-semibold text-secondary-foreground">
                      Request Body（敏感字段已脱敏）
                    </span>
                    <CopyButton text={prettyFormat(reqBody)} label="复制 Body" />
                  </div>
                  <pre className="max-h-96 overflow-auto rounded-[var(--radius-sm)] border border-border bg-background/75 p-3 font-mono text-[11px] leading-relaxed text-foreground">
                    {prettyFormat(reqBody)}
                  </pre>
                </div>
              ) : null}

              {reqHeaders && Object.keys(reqHeaders).length > 0 ? (
                <div className="space-y-1.5">
                  <span className="block font-semibold text-secondary-foreground">
                    安全请求头（鉴权头已隐去）
                  </span>
                  <pre className="overflow-auto rounded-[var(--radius-sm)] border border-border bg-background/75 p-3 font-mono text-[11px] leading-relaxed text-foreground">
                    {prettyFormat(reqHeaders)}
                  </pre>
                </div>
              ) : null}
            </>
          ) : (
            <div className="py-12 text-center text-muted-foreground">
              该条日志无额外的 Query 或 Request Body 参数。
            </div>
          )
        ) : null}

        {tab === "response" ? (
          hasRespData ? (
            <div className="space-y-1.5">
              <div className="flex items-center justify-between">
                <span className="font-semibold text-secondary-foreground">
                  Response Body（敏感凭据已脱敏{respBytes ? ` · ${formatBytes(respBytes)}` : ""}）
                </span>
                <CopyButton text={prettyFormat(respBody)} label="复制响应体" />
              </div>
              <pre className="max-h-[520px] overflow-auto rounded-[var(--radius-sm)] border border-border bg-background/75 p-3 font-mono text-[11px] leading-relaxed text-foreground">
                {prettyFormat(respBody)}
              </pre>
            </div>
          ) : (
            <div className="py-12 text-center text-muted-foreground">
              该条日志未携带响应体（非 HTTP 请求、无正文或响应体已省略）。
            </div>
          )
        ) : null}

        {tab === "sql" ? (
          sqlQueries.length > 0 ? (
            <div className="space-y-2.5">
              <div className="flex items-center justify-between rounded-[var(--radius-sm)] border border-border bg-surface-subtle/60 px-3 py-2 text-[11.5px]">
                <span className="inline-flex items-center gap-1.5 font-medium text-foreground">
                  <Database className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
                  本次请求共执行 {sqlQueries.length} 条 SQL
                </span>
                <span className="font-mono tabular-nums text-muted-foreground">
                  累计数据库耗时 <strong className="text-foreground">{sqlTotalMs} ms</strong>
                </span>
              </div>

              {sqlQueries.map((q, idx) => {
                const dur = typeof q.duration_ms === "number" ? q.duration_ms : 0;
                const isSlowSql = dur >= 50;
                const sqlStr = q.sql ?? "";
                return (
                  <div
                    key={`${q.index ?? idx}-${idx}`}
                    className={`space-y-2 rounded-[var(--radius-sm)] border p-3 ${
                      q.error
                        ? "border-danger-border bg-danger-soft/25"
                        : "border-border bg-surface-subtle/40"
                    }`}
                  >
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <div className="flex items-center gap-2 font-mono text-[11px]">
                        <span className="font-bold text-secondary-foreground">
                          #{q.index ?? idx + 1}
                        </span>
                        <span
                          className={`rounded-[var(--radius-sm)] border px-1.5 py-0.5 tabular-nums ${
                            isSlowSql
                              ? "border-warning-border bg-warning-soft font-semibold text-warning"
                              : "border-border bg-surface text-muted-foreground"
                          }`}
                        >
                          {dur} ms
                        </span>
                        {typeof q.rowcount === "number" ? (
                          <span className="text-muted-foreground">rows={q.rowcount}</span>
                        ) : null}
                      </div>
                      <CopyButton text={sqlStr} label="复制 SQL" />
                    </div>

                    <pre className="overflow-x-auto whitespace-pre-wrap break-words rounded-[var(--radius-sm)] border border-border bg-background/80 p-2.5 font-mono text-[11px] leading-relaxed text-foreground">
                      {sqlStr}
                    </pre>

                    {q.params !== undefined ? (
                      <div className="space-y-1">
                        <span className="text-[10.5px] font-medium text-muted-foreground">
                          绑定参数（已脱敏）
                        </span>
                        <pre className="overflow-x-auto rounded-[var(--radius-sm)] border border-border bg-background/60 p-2 font-mono text-[10.5px] text-secondary-foreground">
                          {prettyFormat(q.params)}
                        </pre>
                      </div>
                    ) : null}

                    {q.error ? (
                      <div className="rounded-[var(--radius-sm)] border border-danger-border bg-danger-soft px-2.5 py-1.5 font-mono text-[11px] text-danger">
                        SQL Error: {q.error}
                      </div>
                    ) : null}
                  </div>
                );
              })}
            </div>
          ) : (
            <div className="py-12 text-center text-muted-foreground">
              该条日志未触发数据库 SQL 执行（纯缓存命中、非 API 日志或无 DB 查询）。
            </div>
          )
        ) : null}
      </div>
    </section>
  );
}

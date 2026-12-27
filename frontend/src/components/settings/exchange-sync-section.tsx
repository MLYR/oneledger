"use client";
// 交易所同步配置区：展示币安只读 API 连接状态、安全权限告警与测试/手动同步/编辑删除操作。

import { useCallback, useEffect, useState } from "react";
import { Plus, RefreshCw, ShieldAlert, ShieldCheck, SlidersHorizontal, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { ExchangeConnectionDialog } from "@/components/settings/exchange-connection-dialog";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { EmptyState } from "@/components/ui/empty-state";
import { ApiError, isNetworkError } from "@/lib/api/client";
import {
  type ExchangeConnectionOut,
  deleteExchangeConnection,
  listExchangeConnections,
  syncExchangeConnection,
  testExchangeConnection,
} from "@/lib/api/exchanges";
import { type AccountOut, listAccounts } from "@/lib/api/ledger";
import { formatLocalMonthDayTime } from "@/lib/format";

function syncBadge(status: ExchangeConnectionOut["last_sync_status"]) {
  if (status === "ok") return { text: "已同步", cls: "ol-badge ol-badge-ok" };
  if (status === "partial") return { text: "部分成功", cls: "ol-badge ol-badge-warn" };
  if (status === "error") return { text: "同步失败", cls: "ol-badge border-danger-border bg-danger-soft text-danger" };
  return { text: "未同步", cls: "ol-badge" };
}

export function ExchangeSyncSection() {
  const [connections, setConnections] = useState<ExchangeConnectionOut[]>([]);
  const [accounts, setAccounts] = useState<AccountOut[]>([]);
  const [loading, setLoading] = useState(true);
  const [dialogOpen, setDialogOpen] = useState(false);
  const [editing, setEditing] = useState<ExchangeConnectionOut | null>(null);
  const [deleting, setDeleting] = useState<ExchangeConnectionOut | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [deleteBusy, setDeleteBusy] = useState(false);

  const load = useCallback(async () => {
    try {
      const [conns, accs] = await Promise.all([listExchangeConnections(), listAccounts()]);
      setConnections(conns);
      setAccounts(accs);
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "加载币安连接失败");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  async function handleSync(conn: ExchangeConnectionOut) {
    setBusyId(conn.id);
    try {
      const res = await syncExchangeConnection(conn.id);
      if (res.status === "error") {
        toast.error(res.error_message ?? `「${conn.label}」同步失败`);
      } else {
        toast.success(
          `「${conn.label}」同步完成：现货变更 ${res.spot_synced_count} 项、归零 ${res.spot_zeroed_count} 项、合约净权益 $${res.actual_equity_usd}`,
        );
      }
      await load();
      window.dispatchEvent(new Event(DATA_CHANGED_EVENT));
    } catch (err) {
      toast.error(err instanceof ApiError || isNetworkError(err) ? err.message : "同步失败");
    } finally {
      setBusyId(null);
    }
  }

  async function handleTest(conn: ExchangeConnectionOut) {
    setBusyId(conn.id);
    try {
      const res = await testExchangeConnection(conn.id);
      if (res.ok) {
        toast.success(`${conn.label}：${res.message}`);
      } else {
        toast.error(`${conn.label}：${res.message}`);
      }
      await load();
    } catch (err) {
      toast.error(err instanceof ApiError || isNetworkError(err) ? err.message : "测试连接失败");
    } finally {
      setBusyId(null);
    }
  }

  async function confirmDelete() {
    if (!deleting) return;
    setDeleteBusy(true);
    try {
      await deleteExchangeConnection(deleting.id);
      toast.success(`已删除连接「${deleting.label}」（历史账户与现货流水已保留）`);
      setDeleting(null);
      await load();
      window.dispatchEvent(new Event(DATA_CHANGED_EVENT));
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "删除连接失败");
    } finally {
      setDeleteBusy(false);
    }
  }

  return (
    <section id="sec-exchanges" className="ol-surface-card scroll-mt-28 space-y-4 p-5 sm:p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-[15.5px] font-bold text-foreground">交易所同步（币安只读 API）</h2>
          <p className="mt-0.5 text-xs text-muted-foreground">
            支持统一账户 (Portfolio Margin) 与经典账户；现货/理财/资金防重算自动同步，合约净权益自动计入总净资产。
          </p>
        </div>
        <button
          type="button"
          onClick={() => { setEditing(null); setDialogOpen(true); }}
          className="ol-tool-btn-primary h-9 px-3.5 text-xs"
        >
          <Plus className="h-3.5 w-3.5" aria-hidden="true" />
          <span>添加币安连接</span>
        </button>
      </div>

      {loading ? (
        <div className="ol-shimmer-line h-20 w-full rounded-[var(--radius)]" />
      ) : connections.length === 0 ? (
        <EmptyState
          icon={ShieldCheck}
          title="尚未绑定币安账户"
          description="绑定只读 API Key 后，将自动同步现货、理财、资金及统一账户/合约仓位。"
          compact
        />
      ) : (
        <div className="space-y-3">
          {connections.map((conn) => {
            const badge = syncBadge(conn.last_sync_status);
            const warnings = conn.security_warnings ?? [];
            const hasDanger = warnings.some(
              (w) => w.startsWith("高危") || w.startsWith("警告"),
            );
            const isBusy = busyId === conn.id;
            return (
              <div
                key={conn.id}
                className="ol-metric-well space-y-2.5 p-4"
              >
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="space-y-1">
                    <div className="flex flex-wrap items-center gap-2">
                      <span className="text-sm font-bold text-foreground">{conn.label}</span>
                      <span className="ol-badge ol-badge-accent">
                        {conn.account_mode === "portfolio_margin" ? "统一账户 PM" : "经典账户"}
                      </span>
                      <span className={badge.cls}>{badge.text}</span>
                      {conn.account_status ? (
                        <span className="ol-badge">{conn.account_status}</span>
                      ) : null}
                    </div>
                    <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-[11.5px] text-muted-foreground tabular-nums">
                      <span>Key: <code className="font-mono">{conn.api_key_masked}</code></span>
                      <span>资金户：{conn.spot_account_name}</span>
                      <span>净权益：${conn.actual_equity_usd}</span>
                      <span>
                        {conn.last_synced_at
                          ? `上次同步 ${formatLocalMonthDayTime(conn.last_synced_at)}`
                          : "尚未同步"}
                      </span>
                    </div>
                  </div>

                  <div className="flex flex-wrap items-center gap-1.5">
                    <button
                      type="button"
                      disabled={isBusy}
                      onClick={() => void handleTest(conn)}
                      className="ol-tool-btn h-8 px-2.5 text-xs"
                    >
                      <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />
                      <span>测试</span>
                    </button>
                    <button
                      type="button"
                      disabled={isBusy}
                      onClick={() => void handleSync(conn)}
                      className="ol-tool-btn h-8 px-2.5 text-xs"
                    >
                      <RefreshCw className={`h-3.5 w-3.5 ${isBusy ? "animate-spin" : ""}`} aria-hidden="true" />
                      <span>立即同步</span>
                    </button>
                    <button
                      type="button"
                      aria-label={`编辑连接 ${conn.label}`}
                      onClick={() => { setEditing(conn); setDialogOpen(true); }}
                      className="ol-tool-btn h-8 w-8 px-0"
                    >
                      <SlidersHorizontal className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                    <button
                      type="button"
                      aria-label={`删除连接 ${conn.label}`}
                      onClick={() => setDeleting(conn)}
                      className="ol-tool-btn h-8 w-8 px-0 text-danger hover:border-danger-border hover:bg-danger-soft"
                    >
                      <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  </div>
                </div>

                {conn.last_sync_error ? (
                  <div className="rounded-[var(--radius-sm)] border border-danger-border bg-danger-soft px-3 py-1.5 text-[11.5px] text-danger">
                    最近提示：{conn.last_sync_error}
                  </div>
                ) : null}

                {warnings.length > 0 ? (
                  <div
                    className={`space-y-1 rounded-[var(--radius-sm)] border px-3 py-2 text-[11.5px] ${
                      hasDanger
                        ? "border-danger-border bg-danger-soft text-danger"
                        : "border-accent-border bg-accent-soft text-accent-ink"
                    }`}
                  >
                    {warnings.map((w) => (
                      <div key={w} className="flex items-start gap-1.5">
                        <ShieldAlert className="mt-0.5 h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                        <span>{w}</span>
                      </div>
                    ))}
                  </div>
                ) : null}
              </div>
            );
          })}
        </div>
      )}

      <ExchangeConnectionDialog
        open={dialogOpen}
        editing={editing}
        accounts={accounts}
        onClose={() => setDialogOpen(false)}
        onSaved={(conn, synced) => {
          toast.success(
            synced
              ? `已创建「${conn.label}」并完成首次同步`
              : `已更新「${conn.label}」配置`,
          );
          void load();
          window.dispatchEvent(new Event(DATA_CHANGED_EVENT));
        }}
      />

      <ConfirmDialog
        open={Boolean(deleting)}
        title="删除币安连接？"
        description={`将移除「${deleting?.label ?? ""}」的 API 配置及只读合约持仓缓存。已同步的资金账户与现货持仓流水会被保留。`}
        confirmLabel="确认删除"
        busy={deleteBusy}
        onConfirm={() => void confirmDelete()}
        onCancel={() => setDeleting(null)}
      />
    </section>
  );
}

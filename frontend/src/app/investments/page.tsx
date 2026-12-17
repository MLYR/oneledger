"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import {
  ChevronDown,
  ChevronUp,
  Pencil,
  Plus,
  RefreshCw,
  Trash2,
} from "lucide-react";
import { useThemePrefs } from "@/lib/theme";
import {
  InvestmentTxDrawer,
  type InvestmentDrawerPrefill,
} from "@/components/investments/investment-tx-drawer";
import { PositionMoveDialog } from "@/components/investments/position-move-dialog";
import {
  type GroupByMode,
  PositionsTable,
  formatSigned,
  maskAmount,
  pnlClass,
  trimTrailingZeros,
} from "@/components/investments/positions-table";
import { QdiiConfigDialog } from "@/components/investments/qdii-config-dialog";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError } from "@/lib/api/client";
import {
  type InvestmentTxOut,
  type PositionItemOut,
  type PositionsResponse,
  deleteInvestmentTransaction,
  deletePosition,
  fetchInvestmentTransactions,
  fetchPositions,
} from "@/lib/api/investments";
import { type AccountOut, listAccounts } from "@/lib/api/ledger";

const AUTO_REFRESH_MS = 60_000;

interface InvestmentsCachePayload {
  positionsRes: PositionsResponse;
  txList: InvestmentTxOut[];
  accounts: AccountOut[];
}

export default function InvestmentsPage() {
  const { privacyHidden } = useThemePrefs();
  const [includeClosed, setIncludeClosed] = useState(false);
  const cacheKey = `investments:${includeClosed ? "all" : "active"}`;
  const initialCache = getCached<InvestmentsCachePayload>("investments:active");

  const [positionsRes, setPositionsRes] = useState<PositionsResponse | null>(
    () => initialCache?.positionsRes ?? null,
  );
  const [txList, setTxList] = useState<InvestmentTxOut[]>(() => initialCache?.txList ?? []);
  const [accounts, setAccounts] = useState<AccountOut[]>(() => initialCache?.accounts ?? []);
  const [loading, setLoading] = useState(() => !initialCache);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [groupBy, setGroupBy] = useState<GroupByMode>("market");
  const [showFxBreakdown, setShowFxBreakdown] = useState(false);
  const [activeTab, setActiveTab] = useState<"positions" | "history">("positions");

  const [drawerOpen, setDrawerOpen] = useState(false);
  const [drawerPrefill, setDrawerPrefill] = useState<InvestmentDrawerPrefill | null>(null);
  const [editingTx, setEditingTx] = useState<InvestmentTxOut | null>(null);
  const [movingPosition, setMovingPosition] = useState<PositionItemOut | null>(null);
  const [historyFilter, setHistoryFilter] = useState<{
    accountId: string;
    assetId: string;
    label: string;
  } | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [qdiiAsset, setQdiiAsset] = useState<{ id: string; label: string } | null>(null);
  const [confirmState, setConfirmState] = useState<
    | { kind: "position"; item: PositionItemOut }
    | { kind: "tx"; tx: InvestmentTxOut }
    | null
  >(null);
  const [confirmBusy, setConfirmBusy] = useState(false);

  const loadAll = useCallback(
    async (forceRefresh = false) => {
      const cached = getCached<InvestmentsCachePayload>(cacheKey);
      if (cached && !forceRefresh) {
        setPositionsRes(cached.positionsRes);
        setTxList(cached.txList);
        setAccounts(cached.accounts);
        setLoading(false);
      }
      if (forceRefresh) setRefreshing(true);
      setError(null);
      try {
        const [posData, txData, accData] = await Promise.all([
          fetchPositions({ includeClosed, forceRefresh }),
          fetchInvestmentTransactions({ page: 1, pageSize: 50 }),
          listAccounts(),
        ]);
        const nextTxs = txData.items ?? [];
        setPositionsRes(posData);
        setTxList(nextTxs);
        setAccounts(accData);
        setCached<InvestmentsCachePayload>(cacheKey, {
          positionsRes: posData,
          txList: nextTxs,
          accounts: accData,
        });
      } catch (err: unknown) {
        if (err instanceof ApiError && err.status === 401) {
          setError("请先登录后查看投资持仓。");
        } else {
          setError(err instanceof ApiError ? err.message : "加载投资持仓失败");
        }
      } finally {
        setLoading(false);
        setRefreshing(false);
      }
    },
    [includeClosed, cacheKey],
  );

  useEffect(() => {
    void loadAll(false);
  }, [loadAll]);

  useEffect(() => {
    const onDataChanged = () => void loadAll(false);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    return () => window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
  }, [loadAll]);

  useEffect(() => {
    const timer = window.setInterval(() => {
      if (document.visibilityState === "visible") {
        void loadAll(false);
      }
    }, AUTO_REFRESH_MS);
    return () => window.clearInterval(timer);
  }, [loadAll]);

  function openNewDrawer(prefill: InvestmentDrawerPrefill | null = null) {
    setEditingTx(null);
    setDrawerPrefill(prefill);
    setDrawerOpen(true);
  }

  function openEditTxDrawer(tx: InvestmentTxOut) {
    setDrawerPrefill(null);
    setEditingTx(tx);
    setDrawerOpen(true);
  }

  function handleQuickTrade(item: PositionItemOut) {
    openNewDrawer({
      accountId: item.account_id,
      assetId: item.asset_id,
      assetClass: item.asset_class,
      symbol: item.symbol,
      assetName: item.name,
      currency: item.currency,
      eventType: "BUY",
    });
  }

  function handleInspectHistory(item: PositionItemOut) {
    const matched = txList.filter(
      (tx) => tx.account_id === item.account_id && tx.asset_id === item.asset_id,
    );
    if (matched.length === 1) {
      openEditTxDrawer(matched[0]);
      return;
    }
    setHistoryFilter({
      accountId: item.account_id,
      assetId: item.asset_id,
      label: `${item.name} (${item.symbol}) · ${item.account_name}`,
    });
    setActiveTab("history");
  }

  async function executeConfirmedAction() {
    if (!confirmState) return;
    setConfirmBusy(true);
    setError(null);
    setNotice(null);
    try {
      if (confirmState.kind === "position") {
        const res = await deletePosition(confirmState.item.position_id);
        setNotice(
          `已删除持仓「${confirmState.item.name}」（清理 ${res.deleted_tx_count} 笔投资流水，回滚 ${res.reverted_cash_tx_count} 笔关联资金变动）`,
        );
      } else {
        await deleteInvestmentTransaction(confirmState.tx.id);
        setNotice(`已删除 ${confirmState.tx.asset_name} 的一笔投资流水并重新计算持仓。`);
      }
      setConfirmState(null);
      await loadAll(false);
    } catch (err: unknown) {
      setError(
        err instanceof ApiError
          ? err.message
          : confirmState.kind === "position"
            ? "删除持仓失败"
            : "删除投资流水失败",
      );
      setConfirmState(null);
    } finally {
      setConfirmBusy(false);
    }
  }

  const summary = positionsRes?.summary;
  const baseCcy = summary?.base_currency ?? "CNY";

  return (
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      {/* 顶栏 */}
      <header className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <h1 className="text-[22px] font-bold tracking-[-0.02em] text-foreground">
            多市场投资持仓
          </h1>
          <p className="mt-1 text-[13px] text-muted-foreground">
            实时聚合 A/港/美股、公募基金、QDII 三级估值与加密货币，支持标的涨跌与汇率损益拆解
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            disabled={refreshing}
            onClick={() => void loadAll(true)}
            aria-label="强制刷新实时行情"
            className="ol-tool-btn disabled:opacity-50"
          >
            <RefreshCw
              className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`}
              aria-hidden="true"
            />
            <span>刷新行情</span>
          </button>

          <button
            type="button"
            onClick={() => openNewDrawer(null)}
            className="ol-tool-btn-primary"
          >
            <Plus className="h-4 w-4" aria-hidden="true" />
            <span>录入持仓</span>
          </button>
        </div>
      </header>

      <NoticeBanner
        message={error}
        variant="error"
        onDismiss={() => setError(null)}
        action={
          error?.includes("登录") ? (
            <Link href="/login" className="underline">
              前往登录
            </Link>
          ) : undefined
        }
      />
      <NoticeBanner
        message={notice}
        variant="success"
        autoHideMs={4500}
        onDismiss={() => setNotice(null)}
      />

      {/* 顶部汇总条 */}
      <section className="grid grid-cols-2 gap-4 lg:grid-cols-4">
        <div className="ol-surface-card p-5">
          <div className="text-xs text-muted-foreground">总市值 ({baseCcy})</div>
          <div className="mt-1.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {maskAmount(summary?.total_market_value ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            持仓成本 {maskAmount(summary?.total_cost_basis ?? "0.00", privacyHidden)}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="text-xs text-muted-foreground">当日盈亏 ({baseCcy})</div>
          <div
            className={`mt-1.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(summary?.total_today_pnl)}`}
          >
            {maskAmount(formatSigned(summary?.total_today_pnl ?? "0.00"), privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground">
            {summary?.has_estimated ? "含 QDII 盘中估算净值" : "每 60 秒自动刷新"}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center justify-between gap-2">
            <span className="text-xs text-muted-foreground">总浮动盈亏</span>
            <button
              type="button"
              onClick={() => setShowFxBreakdown((prev) => !prev)}
              className="inline-flex items-center gap-0.5 text-[11.5px] font-semibold text-accent-ink hover:underline"
            >
              <span>{showFxBreakdown ? "收起拆解" : "标的/汇率"}</span>
              {showFxBreakdown ? (
                <ChevronUp className="h-3 w-3" aria-hidden="true" />
              ) : (
                <ChevronDown className="h-3 w-3" aria-hidden="true" />
              )}
            </button>
          </div>
          <div
            className={`mt-1.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(summary?.total_unrealized_pnl)}`}
          >
            {maskAmount(formatSigned(summary?.total_unrealized_pnl ?? "0.00"), privacyHidden)}
          </div>
          <div className={`mt-1.5 text-[11.5px] font-medium tabular-nums ${pnlClass(summary?.total_unrealized_pnl_pct)}`}>
            {summary?.total_unrealized_pnl_pct
              ? `${formatSigned(summary.total_unrealized_pnl_pct)}%`
              : "--"}
          </div>
          {showFxBreakdown && summary ? (
            <div className="ol-metric-well mt-2.5 space-y-1 px-3 py-2 text-[11.5px] text-muted-foreground">
              <div className="flex justify-between">
                <span>标的涨跌</span>
                <span className={`font-semibold tabular-nums ${pnlClass(summary.total_asset_pnl)}`}>
                  {maskAmount(formatSigned(summary.total_asset_pnl), privacyHidden)}
                </span>
              </div>
              <div className="flex justify-between">
                <span>汇率波动</span>
                <span className={`font-semibold tabular-nums ${pnlClass(summary.total_fx_pnl)}`}>
                  {maskAmount(formatSigned(summary.total_fx_pnl), privacyHidden)}
                </span>
              </div>
            </div>
          ) : null}
        </div>

        <div className="ol-surface-card p-5">
          <div className="text-xs text-muted-foreground">累计已实现 / 分红</div>
          <div
            className={`mt-1.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(summary?.total_realized_pnl)}`}
          >
            {maskAmount(formatSigned(summary?.total_realized_pnl ?? "0.00"), privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            现金分红 {maskAmount(summary?.total_dividend ?? "0.00", privacyHidden)}
          </div>
        </div>
      </section>

      {/* 工具条：视图切换 + 分组切换 */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            onClick={() => setActiveTab("positions")}
            className={`border px-3 py-1.5 text-xs font-medium ${
              activeTab === "positions"
                ? "border-primary bg-primary/10 text-primary"
                : "border-border bg-surface text-muted-foreground hover:text-foreground"
            }`}
            style={{ borderRadius: "var(--radius)" }}
          >
            当前持仓 ({positionsRes?.items?.length ?? 0})
          </button>
          <button
            type="button"
            onClick={() => setActiveTab("history")}
            className={`border px-3 py-1.5 text-xs font-medium ${
              activeTab === "history"
                ? "border-primary bg-primary/10 text-primary"
                : "border-border bg-surface text-muted-foreground hover:text-foreground"
            }`}
            style={{ borderRadius: "var(--radius)" }}
          >
            投资流水 ({txList.length})
          </button>
        </div>

        {activeTab === "positions" ? (
          <div className="flex flex-wrap items-center gap-2 text-xs">
            <div className="inline-flex overflow-hidden border border-border bg-surface" style={{ borderRadius: "var(--radius)" }}>
              <button
                type="button"
                onClick={() => setGroupBy("market")}
                className={`px-3 py-1.5 font-medium ${
                  groupBy === "market"
                    ? "bg-primary text-primary-foreground"
                    : "text-muted-foreground hover:text-foreground"
                }`}
              >
                按市场
              </button>
              <button
                type="button"
                onClick={() => setGroupBy("account")}
                className={`px-3 py-1.5 font-medium ${
                  groupBy === "account"
                    ? "bg-primary text-primary-foreground"
                    : "text-muted-foreground hover:text-foreground"
                }`}
              >
                按账户
              </button>
            </div>

            <label className="inline-flex cursor-pointer items-center gap-1.5 text-muted-foreground">
              <input
                type="checkbox"
                checked={includeClosed}
                onChange={(e) => setIncludeClosed(e.target.checked)}
              />
              <span>含已清仓</span>
            </label>
          </div>
        ) : null}
      </div>

      {/* 主体内容 */}
      {loading ? (
        <div
          className="border border-border bg-surface p-10 text-center text-sm text-muted-foreground"
          style={{ borderRadius: "var(--radius)" }}
        >
          正在加载投资持仓与实时行情...
        </div>
      ) : activeTab === "positions" ? (
        <PositionsTable
          items={positionsRes?.items ?? []}
          groupBy={groupBy}
          privacyHidden={privacyHidden}
          showFxBreakdown={showFxBreakdown}
          onQuickTrade={handleQuickTrade}
          onConfigureQdii={(item) =>
            setQdiiAsset({ id: item.asset_id, label: `${item.name} (${item.symbol})` })
          }
          onMoveAccount={(item) => setMovingPosition(item)}
          onInspectHistory={handleInspectHistory}
          onDeletePosition={(item) => setConfirmState({ kind: "position", item })}
        />
      ) : (() => {
        const displayedTxs = historyFilter
          ? txList.filter(
              (tx) =>
                tx.account_id === historyFilter.accountId &&
                tx.asset_id === historyFilter.assetId,
            )
          : txList;
        return (
          <section className="ol-surface-card overflow-hidden">
            {historyFilter ? (
              <div className="flex flex-wrap items-center justify-between gap-2 border-b border-border bg-surface-subtle/70 px-4 py-2.5 text-xs">
                <span className="text-muted-foreground">
                  当前仅显示：<strong className="text-foreground">{historyFilter.label}</strong>
                </span>
                <button
                  type="button"
                  onClick={() => setHistoryFilter(null)}
                  className="font-semibold text-accent-ink hover:underline"
                >
                  显示全部流水
                </button>
              </div>
            ) : null}
            {displayedTxs.length === 0 ? (
              <div className="p-8 text-center text-sm text-muted-foreground">暂无投资变动流水。</div>
            ) : (
              <div className="overflow-x-auto">
                <table className="w-full min-w-[640px] border-collapse text-left text-xs">
                  <thead>
                    <tr className="border-b border-border bg-surface-subtle/50 text-[11px] font-semibold text-muted-foreground">
                      <th className="px-4 py-2.5">时间</th>
                      <th className="px-3 py-2.5">标的 / 账户</th>
                      <th className="px-3 py-2.5">事件</th>
                      <th className="px-3 py-2.5 text-right">数量</th>
                      <th className="px-3 py-2.5 text-right">单价 / 费用</th>
                      <th className="px-4 py-2.5 text-right">操作</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-border">
                    {displayedTxs.map((tx) => (
                      <tr key={tx.id} className="hover:bg-surface-subtle/40">
                        <td className="px-4 py-2.5 text-muted-foreground tabular-nums">
                          {new Date(tx.occurred_at).toLocaleString("zh-CN", {
                            month: "2-digit",
                            day: "2-digit",
                            hour: "2-digit",
                            minute: "2-digit",
                            hour12: false,
                          })}
                        </td>
                        <td className="px-3 py-2.5">
                          <div className="font-semibold text-foreground">
                            {tx.asset_name}{" "}
                            <span className="font-mono font-normal text-muted-foreground tabular-nums">
                              ({tx.symbol})
                            </span>
                          </div>
                          <div className="text-[11px] text-muted-foreground">{tx.account_name}</div>
                        </td>
                        <td className="px-3 py-2.5">
                          <span className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle px-2 py-0.5 text-[11px] font-medium text-foreground">
                            {tx.event_type}
                          </span>
                        </td>
                        <td className="px-3 py-2.5 text-right tabular-nums">
                          {maskAmount(trimTrailingZeros(tx.quantity_delta, 0), privacyHidden)}
                        </td>
                        <td className="px-3 py-2.5 text-right tabular-nums">
                          <div>
                            {trimTrailingZeros(tx.unit_price, 2)} {tx.currency}
                          </div>
                          <div className="text-[11px] text-muted-foreground">
                            费 {trimTrailingZeros(tx.fee, 2)}
                          </div>
                        </td>
                        <td className="px-4 py-2.5 text-right">
                          <div className="inline-flex items-center justify-end gap-1.5">
                            <button
                              type="button"
                              onClick={() => openEditTxDrawer(tx)}
                              aria-label={`编辑 ${tx.symbol} 投资流水`}
                              title="编辑该笔流水（可修改所属账户、数量、单价）"
                              className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink sm:h-7 sm:w-7"
                            >
                              <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                            </button>
                            <button
                              type="button"
                              onClick={() => setConfirmState({ kind: "tx", tx })}
                              aria-label={`删除 ${tx.symbol} 投资流水`}
                              title="删除该笔流水"
                              className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-danger-border hover:bg-danger-soft hover:text-danger sm:h-7 sm:w-7"
                            >
                              <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                            </button>
                          </div>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </section>
        );
      })()}

      <InvestmentTxDrawer
        open={drawerOpen}
        accounts={accounts}
        prefill={drawerPrefill}
        editingTx={editingTx}
        onClose={() => {
          setDrawerOpen(false);
          setEditingTx(null);
        }}
        onCreated={() => void loadAll(false)}
        onUpdated={() => {
          setNotice("投资流水已更新并重新计算持仓。");
          void loadAll(false);
        }}
      />

      <PositionMoveDialog
        position={movingPosition}
        accounts={accounts}
        existingPositions={positionsRes?.items ?? []}
        onClose={() => setMovingPosition(null)}
        onMoved={(res) => {
          setNotice(
            `已迁移 ${res.moved_tx_count} 笔投资流水至目标账户（同步搬迁 ${res.moved_cash_tx_count} 笔资金变动）`,
          );
          void loadAll(false);
        }}
      />

      <QdiiConfigDialog
        open={Boolean(qdiiAsset)}
        assetId={qdiiAsset?.id ?? null}
        assetLabel={qdiiAsset?.label}
        onClose={() => setQdiiAsset(null)}
        onSaved={() => void loadAll(true)}
      />

      <ConfirmDialog
        open={Boolean(confirmState)}
        title={
          confirmState?.kind === "position"
            ? `撤销并删除持仓「${confirmState.item.name}」`
            : "确认删除该笔投资流水"
        }
        description={
          confirmState?.kind === "position"
            ? "该操作用于撤销误录持仓，将彻底移除对应记录（不会保留在已清仓列表中）。"
            : "删除后系统将按时间顺序自动重放剩余流水，重新计算该持仓的加权均价与盈亏。"
        }
        details={
          confirmState?.kind === "position"
            ? [
                `标的：${confirmState.item.name} (${confirmState.item.symbol}) · 账户：${confirmState.item.account_name}`,
                "同事务删除该持仓名下的全部历史投资流水",
                "自动回滚此前关联扣减或入账的资金账户余额",
              ]
            : confirmState?.kind === "tx"
              ? [
                  `标的：${confirmState.tx.asset_name} (${confirmState.tx.symbol}) · 事件：${confirmState.tx.event_type}`,
                  confirmState.tx.linked_tx_id
                    ? "该笔流水已关联资金账户，删除将同步回滚账户余额"
                    : "该笔流水未联动资金账户，不影响现金余额",
                ]
              : undefined
        }
        confirmLabel={confirmState?.kind === "position" ? "确认删除持仓" : "确认删除流水"}
        variant="danger"
        busy={confirmBusy}
        onConfirm={() => void executeConfirmedAction()}
        onCancel={() => setConfirmState(null)}
      />
    </main>
  );
}

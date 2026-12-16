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

  async function handleDeletePosition(item: PositionItemOut) {
    if (
      !window.confirm(
        `确认撤销并删除持仓「${item.name} (${item.symbol})」？\n将删除该持仓下的全部投资流水并回滚关联资金户余额，且不会保留在已清仓记录中。`,
      )
    ) {
      return;
    }
    setError(null);
    setNotice(null);
    try {
      const res = await deletePosition(item.position_id);
      setNotice(
        `已删除持仓「${item.name}」（清理 ${res.deleted_tx_count} 笔投资流水，回滚 ${res.reverted_cash_tx_count} 笔关联资金变动）`,
      );
      await loadAll(false);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "删除持仓失败");
    }
  }

  async function handleDeleteTx(txId: string) {
    if (!window.confirm("确认删除该笔投资流水？系统将按时间顺序自动重放重算该持仓均价与盈亏。")) {
      return;
    }
    try {
      await deleteInvestmentTransaction(txId);
      await loadAll(false);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "删除投资流水失败");
    }
  }

  const summary = positionsRes?.summary;
  const baseCcy = summary?.base_currency ?? "CNY";

  return (
    <main className="mx-auto max-w-6xl space-y-5 px-3 py-5 sm:px-6 sm:py-8">
      {/* 顶栏 */}
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2 text-xs text-muted-foreground">
            <Link href="/" className="hover:text-primary">
              首页
            </Link>
            <span>/</span>
            <Link href="/ledger" className="hover:text-primary">
              消费账本
            </Link>
            <span>/</span>
            <span className="font-medium text-foreground">投资持仓</span>
          </div>
          <h1 className="mt-1 text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            多市场投资持仓
          </h1>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            disabled={refreshing}
            onClick={() => void loadAll(true)}
            aria-label="强制刷新实时行情"
            className="inline-flex items-center gap-1.5 border border-border bg-surface px-3 py-2 text-xs font-medium text-foreground hover:border-primary disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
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
            className="inline-flex items-center gap-1.5 bg-primary px-3.5 py-2 text-xs font-medium text-primary-foreground hover:opacity-90"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Plus className="h-4 w-4" aria-hidden="true" />
            <span>录入持仓</span>
          </button>
        </div>
      </header>

      {error ? (
        <div
          className="flex flex-wrap items-center justify-between gap-2 border border-pnl-up/40 bg-surface px-4 py-3 text-sm text-pnl-up"
          style={{ borderRadius: "var(--radius)" }}
        >
          <span>{error}</span>
          <Link href="/login" className="underline">
            前往登录
          </Link>
        </div>
      ) : null}

      {notice ? (
        <div
          className="border border-primary/30 bg-primary/10 px-4 py-2.5 text-xs text-primary"
          style={{ borderRadius: "var(--radius)" }}
        >
          {notice}
        </div>
      ) : null}

      {/* 顶部汇总条 */}
      <section className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">总市值 ({baseCcy})</div>
          <div className="mt-1.5 text-xl font-semibold text-foreground tabular-nums">
            {maskAmount(summary?.total_market_value ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
            成本 {maskAmount(summary?.total_cost_basis ?? "0.00", privacyHidden)}
          </div>
        </div>

        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">当日盈亏 ({baseCcy})</div>
          <div
            className={`mt-1.5 text-xl font-semibold tabular-nums ${pnlClass(summary?.total_today_pnl)}`}
          >
            {maskAmount(formatSigned(summary?.total_today_pnl ?? "0.00"), privacyHidden)}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground">
            {summary?.has_estimated ? "含 QDII 盘中估算净值" : "每 60 秒自动刷新"}
          </div>
        </div>

        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="flex items-center justify-between gap-2">
            <span className="text-xs text-muted-foreground">总浮动盈亏</span>
            <button
              type="button"
              onClick={() => setShowFxBreakdown((prev) => !prev)}
              className="inline-flex items-center gap-0.5 text-[11px] font-medium text-primary hover:underline"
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
            className={`mt-1.5 text-xl font-semibold tabular-nums ${pnlClass(summary?.total_unrealized_pnl)}`}
          >
            {maskAmount(formatSigned(summary?.total_unrealized_pnl ?? "0.00"), privacyHidden)}
          </div>
          <div className={`mt-1 text-[11px] tabular-nums ${pnlClass(summary?.total_unrealized_pnl_pct)}`}>
            {summary?.total_unrealized_pnl_pct
              ? `${formatSigned(summary.total_unrealized_pnl_pct)}%`
              : "--"}
          </div>
          {showFxBreakdown && summary ? (
            <div className="mt-2 space-y-0.5 border-t border-border pt-2 text-[11px] text-muted-foreground">
              <div className="flex justify-between">
                <span>标的涨跌</span>
                <span className={`tabular-nums ${pnlClass(summary.total_asset_pnl)}`}>
                  {maskAmount(formatSigned(summary.total_asset_pnl), privacyHidden)}
                </span>
              </div>
              <div className="flex justify-between">
                <span>汇率波动</span>
                <span className={`tabular-nums ${pnlClass(summary.total_fx_pnl)}`}>
                  {maskAmount(formatSigned(summary.total_fx_pnl), privacyHidden)}
                </span>
              </div>
            </div>
          ) : null}
        </div>

        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">累计已实现 / 分红</div>
          <div
            className={`mt-1.5 text-xl font-semibold tabular-nums ${pnlClass(summary?.total_realized_pnl)}`}
          >
            {maskAmount(formatSigned(summary?.total_realized_pnl ?? "0.00"), privacyHidden)}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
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
          onDeletePosition={(item) => void handleDeletePosition(item)}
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
          <section
            className="overflow-hidden border border-border bg-surface"
            style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
          >
            {historyFilter ? (
              <div className="flex flex-wrap items-center justify-between gap-2 border-b border-border bg-background/60 px-4 py-2.5 text-xs">
                <span className="text-muted-foreground">
                  当前仅显示：<strong className="text-foreground">{historyFilter.label}</strong>
                </span>
                <button
                  type="button"
                  onClick={() => setHistoryFilter(null)}
                  className="text-primary hover:underline"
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
                    <tr className="border-b border-border text-[11px] font-medium text-muted-foreground">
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
                      <tr key={tx.id} className="hover:bg-background/50">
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
                          <div className="font-medium text-foreground">
                            {tx.asset_name}{" "}
                            <span className="text-muted-foreground tabular-nums">({tx.symbol})</span>
                          </div>
                          <div className="text-[11px] text-muted-foreground">{tx.account_name}</div>
                        </td>
                        <td className="px-3 py-2.5">
                          <span
                            className="border border-border bg-background px-1.5 py-0.5 text-[11px] font-medium text-foreground"
                            style={{ borderRadius: "calc(var(--radius) * 0.6)" }}
                          >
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
                          <div className="inline-flex items-center justify-end gap-1">
                            <button
                              type="button"
                              onClick={() => openEditTxDrawer(tx)}
                              aria-label={`编辑 ${tx.symbol} 投资流水`}
                              title="编辑该笔流水（可修改所属账户、数量、单价）"
                              className="border border-border bg-background p-1.5 text-muted-foreground hover:border-primary hover:text-primary"
                              style={{ borderRadius: "calc(var(--radius) * 0.7)" }}
                            >
                              <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                            </button>
                            <button
                              type="button"
                              onClick={() => void handleDeleteTx(tx.id)}
                              aria-label={`删除 ${tx.symbol} 投资流水`}
                              title="删除该笔流水"
                              className="border border-border bg-background p-1.5 text-muted-foreground hover:border-pnl-up hover:text-pnl-up"
                              style={{ borderRadius: "calc(var(--radius) * 0.7)" }}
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
    </main>
  );
}

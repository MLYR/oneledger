"use client";
// 投资持仓工作台：聚合当前持仓、币安合约仓位与投资流水，支持盘中估值开关及 60s 自动刷新。

import Link from "next/link";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Plus, RefreshCw } from "lucide-react";
import { animatePanelReveal, animateRefreshSettle, useGsapStagger } from "@/lib/motion";
import { useThemePrefs } from "@/lib/theme";
import { ClosedPositionsSection } from "@/components/investments/closed-positions-section";
import { FuturesPositionsPanel } from "@/components/investments/futures-positions-panel";
import type { InvestmentConfirmState } from "@/components/investments/investment-delete-dialog";
import { InvestmentHistoryTable } from "@/components/investments/investment-history-table";
import type { InvestmentDrawerPrefill } from "@/components/investments/investment-tx-drawer";
import { InvestmentsModals } from "@/components/investments/investments-modals";
import { InvestmentsSummary } from "@/components/investments/investments-summary";
import {
  type PositionMarketFilter,
  type PositionPnlFilter,
  type PositionSortKey,
  PositionsFilterBar,
  filterAndSortPositions,
} from "@/components/investments/positions-filter-bar";
import { type GroupByMode, PositionsTable } from "@/components/investments/positions-table";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { toast } from "sonner";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError, isNetworkError } from "@/lib/api/client";
import {
  type ExchangeFuturesOverviewResponse,
  fetchExchangeFutures,
  syncAllExchanges,
} from "@/lib/api/exchanges";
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
import { formatLocalClockTime } from "@/lib/format";
import {
  GLOBAL_REFRESH_EVENT,
  beginGlobalRefreshActivity,
  endGlobalRefreshActivity,
  reportMarketHealth,
  reportMarketHealthFromMeta,
} from "@/lib/market-status";
import { applyFundEstimateMode } from "@/lib/positions-valuation";

const AUTO_REFRESH_MS = 60_000;

interface InvestmentsCachePayload {
  positionsRes: PositionsResponse;
  txList: InvestmentTxOut[];
  accounts: AccountOut[];
  futuresData: ExchangeFuturesOverviewResponse | null;
}

export default function InvestmentsPage() {
  const { prefs, privacyHidden } = useThemePrefs();
  const isManualOnly = prefs.market_refresh_mode === "manual_only";
  const cacheKey = "investments:all";
  const initialCache = getCached<InvestmentsCachePayload>(cacheKey);

  const [positionsRes, setPositionsRes] = useState<PositionsResponse | null>(
    () => initialCache?.positionsRes ?? null,
  );
  const [txList, setTxList] = useState<InvestmentTxOut[]>(() => initialCache?.txList ?? []);
  const [accounts, setAccounts] = useState<AccountOut[]>(() => initialCache?.accounts ?? []);
  const [futuresData, setFuturesData] = useState<ExchangeFuturesOverviewResponse | null>(
    () => initialCache?.futuresData ?? null,
  );
  const [syncingBinance, setSyncingBinance] = useState(false);
  const [loading, setLoading] = useState(() => !initialCache);
  const [refreshing, setRefreshing] = useState(false);
  const [updatedAt, setUpdatedAt] = useState<Date | null>(null);
  const [error, setError] = useState<string | null>(null);

  const [groupBy, setGroupBy] = useState<GroupByMode>("market");
  const [includeFundEstimate, setIncludeFundEstimate] = useState(true);
  const [showFxBreakdown, setShowFxBreakdown] = useState(false);
  const [activeTab, setActiveTab] = useState<"positions" | "futures" | "history">("positions");

  const [query, setQuery] = useState("");
  const [marketFilter, setMarketFilter] = useState<PositionMarketFilter>("all");
  const [pnlFilter, setPnlFilter] = useState<PositionPnlFilter>("all");
  const [sortKey, setSortKey] = useState<PositionSortKey>("default");
  const [sortDesc, setSortDesc] = useState(true);

  const [selectedPositionId, setSelectedPositionId] = useState<string | null>(null);
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [drawerPrefill, setDrawerPrefill] = useState<InvestmentDrawerPrefill | null>(null);
  const [editingTx, setEditingTx] = useState<InvestmentTxOut | null>(null);
  const [movingPosition, setMovingPosition] = useState<PositionItemOut | null>(null);
  const [historyFilter, setHistoryFilter] = useState<{ accountId: string; assetId: string; label: string } | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [qdiiAsset, setQdiiAsset] = useState<{ id: string; label: string } | null>(null);
  const [confirmState, setConfirmState] = useState<InvestmentConfirmState>(null);
  const [confirmBusy, setConfirmBusy] = useState(false);
  const mainRef = useRef<HTMLElement | null>(null);
  const tablePanelRef = useRef<HTMLDivElement | null>(null);

  useGsapStagger(mainRef, "[data-inv-section]", [!loading], { y: 14, duration: 0.44, stagger: 0.055 });
  useEffect(() => { animatePanelReveal(tablePanelRef.current); }, [activeTab, groupBy]);

  const loadAll = useCallback(
    async (forceRefresh = false) => {
      const cached = getCached<InvestmentsCachePayload>(cacheKey);
      if (cached && !forceRefresh) {
        setPositionsRes(cached.positionsRes);
        setTxList(cached.txList);
        setAccounts(cached.accounts);
        setFuturesData(cached.futuresData ?? null);
        setLoading(false);
      }
      if (forceRefresh) {
        setRefreshing(true);
        beginGlobalRefreshActivity();
      }
      setError(null);
      try {
        const [posData, txData, accData, futData] = await Promise.all([
          fetchPositions({ includeClosed: true, forceRefresh }),
          fetchInvestmentTransactions({ page: 1, pageSize: 50 }),
          listAccounts(),
          fetchExchangeFutures().catch(() => null),
        ]);
        const nextTxs = txData.items ?? [];
        const quoteTime = posData.quotes_updated_at ? new Date(posData.quotes_updated_at) : new Date();
        setPositionsRes(posData); setTxList(nextTxs); setAccounts(accData); setFuturesData(futData); setUpdatedAt(quoteTime);
        setCached<InvestmentsCachePayload>(cacheKey, {
          positionsRes: posData, txList: nextTxs, accounts: accData, futuresData: futData,
        });
        reportMarketHealthFromMeta(posData);
        if (forceRefresh) {
          if (posData.refresh_timed_out) toast.warning("部分行情源超时，已保留本地缓存");
          else toast.success("投资行情已更新");
          animateRefreshSettle(tablePanelRef.current);
        }
      } catch (err: unknown) {
        if (err instanceof ApiError && err.status === 401) setError("请先登录后查看投资持仓。");
        else if (isNetworkError(err)) {
          reportMarketHealth({ status: "offline", message: err.message });
          if (forceRefresh) toast.warning("网络暂不可达，当前展示本地缓存");
          if (!cached) setError(err.message);
        } else {
          const msg = err instanceof ApiError ? err.message : "加载投资持仓失败";
          setError(msg);
          reportMarketHealth({ status: "error", message: msg });
        }
      } finally {
        setLoading(false);
        setRefreshing(false);
        if (forceRefresh) endGlobalRefreshActivity();
      }
    },
    [cacheKey],
  );

  useEffect(() => { void loadAll(false); }, [loadAll]);

  useEffect(() => {
    const onDataChanged = () => void loadAll(false);
    const onGlobalRefresh = () => void loadAll(true);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    window.addEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    return () => {
      window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
      window.removeEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    };
  }, [loadAll]);

  // 离线/仅手动刷新模式下跳过 60s 静默轮询，保证 0 后台外网请求
  useEffect(() => {
    if (isManualOnly) return;
    const timer = window.setInterval(() => {
      if (document.visibilityState === "visible") void loadAll(false);
    }, AUTO_REFRESH_MS);
    return () => window.clearInterval(timer);
  }, [loadAll, isManualOnly]);

  // 前端通过 BigInt 动态切换基金盘中估值口径，并拆分活跃与已清仓持仓。
  const adjustedView = useMemo(
    () => applyFundEstimateMode(positionsRes, includeFundEstimate),
    [positionsRes, includeFundEstimate],
  );

  const activeRawItems = useMemo(
    () => adjustedView.items.filter((it) => !it.is_closed),
    [adjustedView.items],
  );

  const closedRawItems = useMemo(
    () => adjustedView.items.filter((it) => Boolean(it.is_closed)),
    [adjustedView.items],
  );

  const filteredItems = useMemo(
    () =>
      filterAndSortPositions(activeRawItems, {
        query, marketFilter, pnlFilter, sortKey, sortDesc,
      }),
    [activeRawItems, query, marketFilter, pnlFilter, sortKey, sortDesc],
  );

  const filteredClosedItems = useMemo(
    () =>
      filterAndSortPositions(closedRawItems, {
        query, marketFilter, pnlFilter: "all", sortKey: "default", sortDesc: true,
      }),
    [closedRawItems, query, marketFilter],
  );

  function handleSortChange(nextKey: PositionSortKey) {
    if (nextKey === "default") {
      setSortKey("default");
      setSortDesc(true);
    } else if (nextKey === sortKey) {
      setSortDesc((prev) => !prev);
    } else {
      setSortKey(nextKey);
      setSortDesc(nextKey !== "name");
    }
  }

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
      availableQuantity: item.is_closed ? undefined : item.quantity,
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
        if (selectedPositionId === confirmState.item.position_id) setSelectedPositionId(null);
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
      setError(err instanceof ApiError ? err.message : "删除操作失败");
      setConfirmState(null);
    } finally {
      setConfirmBusy(false);
    }
  }

  async function handleSyncBinance() {
    setSyncingBinance(true);
    try {
      const results = await syncAllExchanges();
      const errs = results.filter((r) => r.status === "error");
      if (errs.length > 0) toast.error(`部分币安连接同步失败：${errs[0].error_message ?? errs[0].label}`);
      else toast.success(`已同步 ${results.length} 个币安连接`);
      await loadAll(false);
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "同步币安失败");
    } finally {
      setSyncingBinance(false);
    }
  }

  const summary = adjustedView.summary;
  const baseCcy = summary?.base_currency ?? "CNY";
  const fundEstimateExcluded = !includeFundEstimate && adjustedView.hasEstimatedFunds;
  const hasExchangeConn = (futuresData?.connections_count ?? 0) > 0;

  return (
    <main ref={mainRef} className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <PageBanner
        title="投资"
        description="最新已结算与今日盘中分开统计，点击任意持仓查看成本走势与单标的月历"
        actions={
          <>
            {updatedAt ? (
              <span className="font-mono text-[11px] text-muted-foreground tabular-nums">
                更新于 {formatLocalClockTime(updatedAt, true)}
              </span>
            ) : null}
            {hasExchangeConn ? (
              <button
                type="button"
                disabled={syncingBinance}
                onClick={() => void handleSyncBinance()}
                className="ol-tool-btn"
              >
                <RefreshCw
                  className={`h-3.5 w-3.5 ${syncingBinance ? "animate-spin" : ""}`}
                  aria-hidden="true"
                />
                <span>同步币安</span>
              </button>
            ) : null}
            <button
              type="button"
              disabled={refreshing}
              onClick={() => void loadAll(true)}
              aria-label="刷新实时行情"
              className="ol-tool-btn"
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
          </>
        }
      />

      <NoticeBanner
        message={error}
        variant="error"
        onDismiss={() => setError(null)}
        action={error?.includes("登录") ? <Link href="/login" className="underline">前往登录</Link> : undefined}
      />
      <NoticeBanner message={notice} variant="success" autoHideMs={4500} onDismiss={() => setNotice(null)} />

      <InvestmentsSummary
        summary={summary}
        baseCcy={baseCcy}
        privacyHidden={privacyHidden}
        showFxBreakdown={showFxBreakdown}
        fundEstimateExcluded={fundEstimateExcluded}
        onToggleFxBreakdown={() => setShowFxBreakdown((prev) => !prev)}
      />

      <div className="flex flex-wrap items-center justify-between gap-3">
        <SegmentedControl
          ariaLabel="切换持仓、合约与投资流水视图"
          value={activeTab}
          onChange={setActiveTab}
          options={[
            { value: "positions", label: "当前持仓", count: activeRawItems.length },
            { value: "futures", label: "合约持仓", count: futuresData?.total_open_positions ?? 0 },
            { value: "history", label: "投资流水", count: txList.length },
          ]}
        />

        {activeTab === "positions" ? (
          <div className="flex flex-wrap items-center gap-3 text-xs">
            <SegmentedControl
              ariaLabel="选择持仓分组维度"
              value={groupBy}
              onChange={setGroupBy}
              options={[
                { value: "market", label: "按市场" },
                { value: "account", label: "按账户" },
              ]}
            />
          </div>
        ) : null}
      </div>

      {activeTab === "positions" && !loading ? (
        <PositionsFilterBar
          query={query} onQueryChange={setQuery}
          marketFilter={marketFilter} onMarketFilterChange={setMarketFilter}
          pnlFilter={pnlFilter} onPnlFilterChange={setPnlFilter}
          sortKey={sortKey} sortDesc={sortDesc} onSortChange={handleSortChange}
        />
      ) : null}

      {loading ? (
        <div className="ol-surface-card p-10 text-center text-sm text-muted-foreground">
          正在加载投资持仓与实时行情...
        </div>
      ) : (
        <div
          ref={tablePanelRef}
          data-inv-section
          className={`transition-opacity duration-200 ${refreshing && !loading ? "opacity-80" : "opacity-100"}`}
        >
          {activeTab === "positions" ? (
            <>
              <PositionsTable
                items={filteredItems} groupBy={groupBy} sortKey={sortKey} sortDesc={sortDesc}
                totalPortfolioMv={summary?.total_market_value}
                isFiltered={Boolean(query.trim()) || marketFilter !== "all" || pnlFilter !== "all"}
                includeFundEstimate={includeFundEstimate} hasEstimatedFunds={adjustedView.hasEstimatedFunds}
                excludedEstimatePnlById={adjustedView.excludedEstimatePnlById} privacyHidden={privacyHidden}
                onSortChange={handleSortChange} onToggleFundEstimate={() => setIncludeFundEstimate((p) => !p)}
                onSelectPosition={(item) => setSelectedPositionId(item.position_id)}
                onQuickTrade={handleQuickTrade}
                onConfigureQdii={(item) => setQdiiAsset({ id: item.asset_id, label: `${item.name} (${item.symbol})` })}
                onMoveAccount={(item) => setMovingPosition(item)}
                onInspectHistory={handleInspectHistory}
                onDeletePosition={(item) => setConfirmState({ kind: "position", item })}
              />
              <ClosedPositionsSection
                items={filteredClosedItems}
                privacyHidden={privacyHidden}
                onSelectPosition={(item) => setSelectedPositionId(item.position_id)}
                onRebuy={handleQuickTrade}
                onDeletePosition={(item) => setConfirmState({ kind: "position", item })}
              />
            </>
          ) : activeTab === "futures" ? (
            <FuturesPositionsPanel
              data={futuresData}
              privacyHidden={privacyHidden}
              syncing={syncingBinance}
              onSyncAll={() => void handleSyncBinance()}
            />
          ) : (
            <InvestmentHistoryTable
              txList={txList}
              historyFilter={historyFilter}
              privacyHidden={privacyHidden}
              onClearFilter={() => setHistoryFilter(null)}
              onEditTx={openEditTxDrawer}
              onDeleteTx={(tx) => setConfirmState({ kind: "tx", tx })}
            />
          )}
        </div>
      )}

      <InvestmentsModals
        selectedPositionId={selectedPositionId} onCloseDetail={() => setSelectedPositionId(null)}
        drawerOpen={drawerOpen} accounts={accounts} drawerPrefill={drawerPrefill} editingTx={editingTx}
        onCloseTxDrawer={() => { setDrawerOpen(false); setEditingTx(null); }}
        movingPosition={movingPosition} existingPositions={positionsRes?.items ?? []}
        onCloseMove={() => setMovingPosition(null)}
        qdiiAsset={qdiiAsset} onCloseQdii={() => setQdiiAsset(null)}
        confirmState={confirmState} confirmBusy={confirmBusy}
        onConfirmAction={() => void executeConfirmedAction()} onCancelConfirm={() => setConfirmState(null)}
        onQuickTrade={handleQuickTrade}
        onConfigureQdii={(item) => setQdiiAsset({ id: item.asset_id, label: `${item.name} (${item.symbol})` })}
        onMoveAccount={(item) => setMovingPosition(item)}
        onEditTx={openEditTxDrawer} onDeleteTx={(tx) => setConfirmState({ kind: "tx", tx })}
        onReload={(force) => void loadAll(force)} onNotice={setNotice}
      />
    </main>
  );
}

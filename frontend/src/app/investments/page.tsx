"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import { Plus, RefreshCw } from "lucide-react";
import { useThemePrefs } from "@/lib/theme";
import {
  type InvestmentConfirmState,
  InvestmentDeleteDialog,
} from "@/components/investments/investment-delete-dialog";
import { InvestmentHistoryTable } from "@/components/investments/investment-history-table";
import { InvestmentsSummary } from "@/components/investments/investments-summary";
import {
  InvestmentTxDrawer,
  type InvestmentDrawerPrefill,
} from "@/components/investments/investment-tx-drawer";
import { PositionMoveDialog } from "@/components/investments/position-move-dialog";
import {
  type GroupByMode,
  PositionsTable,
} from "@/components/investments/positions-table";
import { QdiiConfigDialog } from "@/components/investments/qdii-config-dialog";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { SegmentedControl } from "@/components/ui/segmented-control";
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
  const [confirmState, setConfirmState] = useState<InvestmentConfirmState>(null);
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
      <PageBanner
        title="多市场投资持仓"
        description="实时聚合 A/港/美股、公募基金、QDII 三级估值与加密货币，支持标的涨跌与汇率损益拆解"
        actions={
          <>
            <button
              type="button"
              disabled={refreshing}
              onClick={() => void loadAll(true)}
              aria-label="强制刷新实时行情"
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

      {/* Top 4 KPI Summary Cards */}
      <InvestmentsSummary
        summary={summary}
        baseCcy={baseCcy}
        privacyHidden={privacyHidden}
        showFxBreakdown={showFxBreakdown}
        onToggleFxBreakdown={() => setShowFxBreakdown((prev) => !prev)}
      />

      {/* Toolbar: View Tabs + Group Mode */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <SegmentedControl
          ariaLabel="切换持仓与投资流水视图"
          value={activeTab}
          onChange={setActiveTab}
          options={[
            { value: "positions", label: "当前持仓", count: positionsRes?.items?.length ?? 0 },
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

      {/* Main Content */}
      {loading ? (
        <div className="ol-surface-card p-10 text-center text-sm text-muted-foreground">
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

      <InvestmentDeleteDialog
        confirmState={confirmState}
        busy={confirmBusy}
        onConfirm={() => void executeConfirmedAction()}
        onCancel={() => setConfirmState(null)}
      />
    </main>
  );
}

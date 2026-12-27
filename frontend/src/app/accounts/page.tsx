"use client";
// 账户总览页：分组展示投资/日常资金/信用卡账户，支持快捷记账、划转还款、排序与币安同步。

import Link from "next/link";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Archive, ArrowLeftRight, Plus, RefreshCw } from "lucide-react";
import { toast } from "sonner";
import { AccountGroupSection } from "@/components/accounts/account-group-section";
import { AccountsKpiStrip } from "@/components/accounts/accounts-kpi-strip";
import { AccountsModals, type TransferModalState } from "@/components/accounts/accounts-modals";
import type { InvestmentDrawerPrefill } from "@/components/investments/investment-tx-drawer";
import { DATA_CHANGED_EVENT, openQuickEntryModal } from "@/components/layout/app-shell";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError, isNetworkError } from "@/lib/api/client";
import { listExchangeConnections, syncAllExchanges } from "@/lib/api/exchanges";
import {
  type AccountOut,
  type AccountSummaryItem,
  type AccountsSummaryResponse,
  type CategoryTreeOut,
  type TransactionOut,
  archiveAccount,
  fetchAccountsSummary,
  listCategories,
  updateAccount,
} from "@/lib/api/ledger";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatLocalClockTime, isZeroAmount } from "@/lib/format";
import {
  GLOBAL_REFRESH_EVENT,
  beginGlobalRefreshActivity,
  endGlobalRefreshActivity,
  reportMarketHealth,
  reportMarketHealthFromMeta,
} from "@/lib/market-status";
import { animateRefreshSettle } from "@/lib/motion";
import { useThemePrefs } from "@/lib/theme";

type GroupFilter = "all" | "investment" | "cash" | "liability";

export default function AccountsPage() {
  const { privacyHidden } = useThemePrefs();
  const [includeArchived, setIncludeArchived] = useState(false);
  const [groupFilter, setGroupFilter] = useState<GroupFilter>("all");
  const cacheKey = `accounts:summary:${includeArchived ? "all" : "active"}`;
  const [summary, setSummary] = useState<AccountsSummaryResponse | null>(() =>
    getCached<AccountsSummaryResponse>("accounts:summary:active"),
  );
  const [categories, setCategories] = useState<CategoryTreeOut[]>([]);
  const [exchangeCount, setExchangeCount] = useState(0);
  const [syncingBinance, setSyncingBinance] = useState(false);
  const [loading, setLoading] = useState(() => !getCached<AccountsSummaryResponse>("accounts:summary:active"));
  const [refreshing, setRefreshing] = useState(false);
  const [updatedAt, setUpdatedAt] = useState<Date | null>(null);
  const [error, setError] = useState<string | null>(null);

  const [formOpen, setFormOpen] = useState(false);
  const [editingAccount, setEditingAccount] = useState<AccountSummaryItem | null>(null);
  const [transferState, setTransferState] = useState<TransferModalState>({
    open: false, fromId: null, toId: null, amount: null, note: null,
  });
  const [selectedAccountId, setSelectedAccountId] = useState<string | null>(null);
  const [editingTx, setEditingTx] = useState<TransactionOut | null>(null);
  const [invDrawerOpen, setInvDrawerOpen] = useState(false);
  const [invPrefill, setInvPrefill] = useState<InvestmentDrawerPrefill | null>(null);
  const [archivingAccount, setArchivingAccount] = useState<AccountSummaryItem | null>(null);
  const [archiveBusy, setArchiveBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const contentRef = useRef<HTMLDivElement | null>(null);

  // 按当前筛选条件拉取账户汇总与交易所连接数，优先展示缓存并在强刷时反馈行情状态
  const loadAll = useCallback(async (forceRefresh = false) => {
    const cached = getCached<AccountsSummaryResponse>(cacheKey);
    if (cached && !forceRefresh) { setSummary(cached); setLoading(false); }
    if (forceRefresh) {
      setRefreshing(true);
      beginGlobalRefreshActivity();
    }
    setError(null);
    try {
      const [sumData, exConns] = await Promise.all([
        fetchAccountsSummary({ includeArchived, forceRefresh }),
        listExchangeConnections().catch(() => null),
      ]);
      setSummary(sumData);
      if (exConns) setExchangeCount(exConns.length);
      setUpdatedAt(sumData.quotes_updated_at ? new Date(sumData.quotes_updated_at) : new Date());
      setCached(cacheKey, sumData);
      reportMarketHealthFromMeta(sumData);
      if (forceRefresh) {
        if (sumData.refresh_timed_out) toast.warning("部分行情源超时，已保留本地缓存");
        else toast.success("账户资产已更新");
        animateRefreshSettle(contentRef.current);
      }
    } catch (err: unknown) {
      if (err instanceof ApiError && err.status === 401) setError("请先登录后管理资金与投资账户。");
      else if (isNetworkError(err)) {
        reportMarketHealth({ status: "offline", message: err.message });
        if (forceRefresh) toast.warning("网络暂不可达，当前展示本地缓存");
        if (!cached) setError(err.message);
      } else {
        const msg = err instanceof ApiError ? err.message : "加载账户资产失败";
        setError(msg);
        reportMarketHealth({ status: "error", message: msg });
      }
    } finally {
      setLoading(false);
      setRefreshing(false);
      if (forceRefresh) endGlobalRefreshActivity();
    }
  }, [includeArchived, cacheKey]);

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

  const items = useMemo(() => summary?.items ?? [], [summary]);
  const rawAccounts = useMemo<AccountOut[]>(
    () => items.filter((a) => !a.is_archived).map((a) => ({
      id: a.id, name: a.name, account_type: a.account_type, currency: a.currency,
      initial_balance: a.initial_balance, current_balance: a.current_balance,
      credit_limit: a.credit_limit ?? null, is_archived: a.is_archived,
      sort_order: a.sort_order, created_at: a.created_at,
    })),
    [items],
  );
  const selectedAccount = useMemo(() => items.find((a) => a.id === selectedAccountId) ?? null, [items, selectedAccountId]);
  const grouped = useMemo(() => ({
    cash: items.filter((a) => a.group === "cash"),
    investment: items.filter((a) => a.group === "investment"),
    liability: items.filter((a) => a.group === "liability"),
  }), [items]);
  const totalAssetsBase = useMemo(() => {
    const cash = parseDecimalScaled(summary?.total_cash_base) ?? 0n;
    const inv = parseDecimalScaled(summary?.total_invest_base) ?? 0n;
    return formatScaledDecimal((cash > 0n ? cash : 0n) + (inv > 0n ? inv : 0n), 2);
  }, [summary]);

  const openTransfer = (opts: Partial<Omit<TransferModalState, "open">>) =>
    setTransferState({ open: true, fromId: opts.fromId ?? null, toId: opts.toId ?? null, amount: opts.amount ?? null, note: opts.note ?? null });

  const handleRepay = (acc: AccountSummaryItem) =>
    openTransfer({ toId: acc.id, amount: acc.current_balance.replace("-", ""), note: "信用卡还款" });

  async function handleEditTx(tx: TransactionOut) {
    if (categories.length === 0) {
      try { setCategories(await listCategories()); } catch { /* ignore */ }
    }
    setEditingTx(tx);
  }

  async function handleRestore(acc: AccountSummaryItem) {
    try {
      await updateAccount(acc.id, { is_archived: false });
      toast.success(`已恢复启用账户「${acc.name}」`);
      await loadAll(false);
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "恢复账户失败");
    }
  }

  async function handleReorder(list: AccountSummaryItem[], index: number, direction: -1 | 1) {
    const targetIdx = index + direction;
    if (targetIdx < 0 || targetIdx >= list.length) return;
    const reordered = [...list];
    const [moved] = reordered.splice(index, 1);
    reordered.splice(targetIdx, 0, moved);
    try {
      await Promise.all(reordered.map((a, i) => updateAccount(a.id, { sort_order: i * 10 })));
      toast.success(`已调整「${moved.name}」排序`);
      await loadAll(false);
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "调整排序失败");
    }
  }

  async function confirmArchive() {
    if (!archivingAccount) return;
    setArchiveBusy(true); setError(null);
    try {
      await archiveAccount(archivingAccount.id);
      if (selectedAccountId === archivingAccount.id) setSelectedAccountId(null);
      setNotice(`已归档账户「${archivingAccount.name}」，历史流水已保留。`);
      setArchivingAccount(null);
      await loadAll(false);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "归档账户失败");
      setArchivingAccount(null);
    } finally {
      setArchiveBusy(false);
    }
  }

  async function handleSyncBinance() {
    setSyncingBinance(true);
    try {
      const res = await syncAllExchanges();
      const errs = res.filter((r) => r.status === "error");
      if (errs.length > 0) toast.error(`部分币安连接同步失败：${errs[0].error_message ?? errs[0].label}`);
      else toast.success(`已同步 ${res.length} 个币安连接`);
      await loadAll(false);
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "同步币安失败");
    } finally {
      setSyncingBinance(false);
    }
  }

  const baseCcy = summary?.base_currency ?? "CNY";
  const sectionProps = {
    baseCcy, totalAssetsBase, privacyHidden,
    onSelect: (acc: AccountSummaryItem) => setSelectedAccountId(acc.id),
    onArchive: (acc: AccountSummaryItem) => setArchivingAccount(acc),
    onRestore: (acc: AccountSummaryItem) => void handleRestore(acc),
    onQuickEntry: (acc: AccountSummaryItem) => openQuickEntryModal({ mode: "ledger", accountId: acc.id }),
    onTransfer: (acc: AccountSummaryItem) => openTransfer({ fromId: acc.id }),
    onRepay: handleRepay,
    onEdit: (acc: AccountSummaryItem) => { setEditingAccount(acc); setFormOpen(true); },
    onAddInvestment: (acc: AccountSummaryItem) => {
      setInvPrefill({ accountId: acc.id, currency: acc.currency, eventType: "BUY" });
      setInvDrawerOpen(true);
    },
    onReorder: (list: AccountSummaryItem[], idx: number, dir: -1 | 1) => void handleReorder(list, idx, dir),
  };

  return (
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <PageBanner
        title="账户"
        description="资金户、证券/交易所投资账户与信用卡负债总览，支持快捷记账、一键还款与排序"
        actions={
          <>
            {updatedAt ? (
              <span className="font-mono text-[11px] text-muted-foreground tabular-nums">
                更新于 {formatLocalClockTime(updatedAt, true)}
              </span>
            ) : null}
            {exchangeCount > 0 ? (
              <button
                type="button"
                disabled={syncingBinance}
                onClick={() => void handleSyncBinance()}
                className="ol-tool-btn"
              >
                <RefreshCw className={`h-3.5 w-3.5 ${syncingBinance ? "animate-spin" : ""}`} aria-hidden="true" />
                <span>同步币安</span>
              </button>
            ) : (
              <Link href="/settings#sec-exchanges" className="ol-tool-btn">
                绑定币安
              </Link>
            )}
            <button type="button" disabled={items.length < 2} onClick={() => openTransfer({})} className="ol-tool-btn">
              <ArrowLeftRight className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
              <span>账户划转</span>
            </button>
            <button type="button" onClick={() => { setEditingAccount(null); setFormOpen(true); }} className="ol-tool-btn-primary">
              <Plus className="h-4 w-4" aria-hidden="true" />
              <span>新建账户</span>
            </button>
            <button type="button" disabled={refreshing} onClick={() => void loadAll(true)} aria-label="刷新行情" title="刷新行情" className="ol-tool-btn w-[34px] px-0">
              <RefreshCw className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`} aria-hidden="true" />
            </button>
          </>
        }
      />

      <NoticeBanner
        message={error} variant="error" onDismiss={() => setError(null)}
        action={error?.includes("登录") ? <Link href="/login" className="underline">前往登录</Link> : undefined}
      />
      <NoticeBanner message={notice} variant="success" autoHideMs={4500} onDismiss={() => setNotice(null)} />

      <AccountsKpiStrip summary={summary} baseCcy={baseCcy} hasLiability={!isZeroAmount(summary?.total_liability_base)} privacyHidden={privacyHidden} />

      <div className="flex flex-wrap items-center justify-between gap-3">
        <SegmentedControl
          ariaLabel="筛选账户分组" value={groupFilter} onChange={setGroupFilter}
          options={[
            { value: "all", label: "全部账户", count: items.length },
            { value: "investment", label: "投资账户", count: grouped.investment.length },
            { value: "cash", label: "日常资金", count: grouped.cash.length },
            { value: "liability", label: "信用卡负债", count: grouped.liability.length },
          ]}
        />
        <button
          type="button" aria-pressed={includeArchived} onClick={() => setIncludeArchived((p) => !p)}
          className={`ol-tool-btn h-8 px-3 text-xs ${includeArchived ? "border-accent-border bg-accent-soft text-accent-ink" : ""}`}
        >
          <Archive className="h-3.5 w-3.5" aria-hidden="true" />
          <span>{includeArchived ? "隐藏已归档" : "显示已归档"}</span>
        </button>
      </div>

      {loading ? (
        <div className="grid grid-cols-1 gap-4 md:grid-cols-2 lg:grid-cols-3" aria-label="正在加载账户">
          {Array.from({ length: 3 }).map((_, i) => (
            <div key={i} className="ol-surface-card space-y-3 p-5">
              <div className="ol-shimmer-line h-5 w-32 rounded-[var(--radius-sm)]" />
              <div className="ol-shimmer-line h-8 w-40 rounded-[var(--radius-sm)]" />
              <div className="ol-shimmer-line h-20 w-full rounded-[var(--radius)]" />
            </div>
          ))}
        </div>
      ) : (
        <div
          ref={contentRef}
          className={`space-y-6 transition-opacity duration-200 ${refreshing ? "opacity-80" : "opacity-100"}`}
        >
          {(groupFilter === "all" || groupFilter === "investment") ? (
            <AccountGroupSection title="证券 / 投资账户与交易所" subtitle="自动合并账户可用资金与名下全部活跃持仓市值，点击查看持仓与银证转账" list={grouped.investment} kind="investment" {...sectionProps} />
          ) : null}
          {(groupFilter === "all" || groupFilter === "cash") ? (
            <AccountGroupSection title="日常资金账户" subtitle="支付宝、微信零钱、银行卡与现金；亦可直接持有基金并联动扣款" list={grouped.cash} kind="cash" {...sectionProps} />
          ) : null}
          {(groupFilter === "all" || groupFilter === "liability") ? (
            <AccountGroupSection title="信用卡与负债账户" subtitle="欠款记负数，自动抵减个人总净资产；支持信用额度占用追踪与一键还款" list={grouped.liability} kind="liability" {...sectionProps} />
          ) : null}
        </div>
      )}

      <AccountsModals
        items={items} rawAccounts={rawAccounts} categories={categories} baseCcy={baseCcy} privacyHidden={privacyHidden}
        selectedAccount={selectedAccount} onCloseDetail={() => setSelectedAccountId(null)}
        formOpen={formOpen} editingAccount={editingAccount} onCloseForm={() => setFormOpen(false)}
        transferState={transferState} onCloseTransfer={() => setTransferState((s) => ({ ...s, open: false }))}
        invDrawerOpen={invDrawerOpen} invPrefill={invPrefill} onCloseInvDrawer={() => setInvDrawerOpen(false)}
        editingTx={editingTx} onCloseEditTx={() => setEditingTx(null)}
        archivingAccount={archivingAccount} archiveBusy={archiveBusy}
        onConfirmArchive={() => void confirmArchive()} onCancelArchive={() => setArchivingAccount(null)}
        onEditAccount={sectionProps.onEdit} onTransfer={sectionProps.onTransfer} onRepay={handleRepay}
        onQuickEntry={sectionProps.onQuickEntry} onAddInvestment={sectionProps.onAddInvestment}
        onRestore={sectionProps.onRestore} onEditTx={(tx) => void handleEditTx(tx)}
        onReload={(force) => void loadAll(force)}
      />
    </main>
  );
}

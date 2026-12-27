"use client";
// 记账工作台：集成按月流水时间线、预算进度、周期规则、AI 预填与账单 CSV 导入。

import Link from "next/link";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { FileSpreadsheet, Plus, RefreshCw, Sparkles } from "lucide-react";
import { toast } from "sonner";
import { DATA_CHANGED_EVENT, openQuickEntryModal } from "@/components/layout/app-shell";
import { ExpenseSummaryPanel } from "@/components/ledger/expense-summary-panel";
import { type LedgerFilters, LedgerFilterBar } from "@/components/ledger/ledger-filter-bar";
import { LedgerModals } from "@/components/ledger/ledger-modals";
import { getLocalMonthStr, monthDateBounds } from "@/components/ledger/ledger-month-utils";
import { LedgerPulseStrip } from "@/components/ledger/ledger-pulse-strip";
import { LedgerRecurringPanel } from "@/components/ledger/ledger-recurring-panel";
import { LedgerSidebar } from "@/components/ledger/ledger-sidebar";
import { LedgerTimeline } from "@/components/ledger/ledger-timeline";
import { LedgerToolbar } from "@/components/ledger/ledger-toolbar";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { ApiError } from "@/lib/api/client";
import { type DashboardExpensesResponse, fetchDashboardExpenses } from "@/lib/api/dashboard";
import {
  type AccountOut,
  type CategoryTreeOut,
  type RecurringRuleOut,
  type TransactionOut,
  createAccount,
  deleteTransaction,
  listAccounts,
  listCategories,
  listRecurringRules,
  listTransactions,
} from "@/lib/api/ledger";
import {
  GLOBAL_REFRESH_EVENT,
  beginGlobalRefreshActivity,
  endGlobalRefreshActivity,
} from "@/lib/market-status";
import { animatePanelReveal, animateRefreshSettle, useGsapStagger } from "@/lib/motion";
import { useThemePrefs } from "@/lib/theme";

const DEFAULT_ACCOUNTS_SEED = [
  { name: "支付宝", account_type: "alipay" as const, currency: "CNY", initial_balance: "0.00", sort_order: 1 },
  { name: "微信零钱", account_type: "wechat" as const, currency: "CNY", initial_balance: "0.00", sort_order: 2 },
  { name: "招商银行", account_type: "bank" as const, currency: "CNY", initial_balance: "0.00", sort_order: 3 },
];

export default function LedgerPage() {
  const { privacyHidden } = useThemePrefs();
  const [tab, setTab] = useState<"timeline" | "budgets" | "recurring">("timeline");
  const [accounts, setAccounts] = useState<AccountOut[]>([]);
  const [categories, setCategories] = useState<CategoryTreeOut[]>([]);
  const [recurringRules, setRecurringRules] = useState<RecurringRuleOut[]>([]);
  const [transactions, setTransactions] = useState<TransactionOut[]>([]);
  const [txTotal, setTxTotal] = useState(0);
  const [filteredSummary, setFilteredSummary] = useState({
    baseCurrency: "CNY",
    expense: "0.00",
    income: "0.00",
    net: "0.00",
    tags: [] as string[],
  });
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(20);

  const [selectedMonth, setSelectedMonth] = useState(() => getLocalMonthStr());
  const [scopeMode, setScopeMode] = useState<"month" | "all">("month");
  const [filters, setFilters] = useState<LedgerFilters>({
    q: "", startDate: "", endDate: "", accountId: "", categoryId: "", txType: "", tag: "",
  });

  const [expenseStats, setExpenseStats] = useState<DashboardExpensesResponse | null>(null);
  const [hasLoadedOnce, setHasLoadedOnce] = useState(false);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [aiDialogOpen, setAiDialogOpen] = useState(false);
  const [csvSheetOpen, setCsvSheetOpen] = useState(false);
  const [viewingTx, setViewingTx] = useState<TransactionOut | null>(null);
  const [editingTx, setEditingTx] = useState<TransactionOut | null>(null);
  const [deletingTx, setDeletingTx] = useState<TransactionOut | null>(null);
  const [deleteBusy, setDeleteBusy] = useState(false);
  const [creatingDefaultAcc, setCreatingDefaultAcc] = useState(false);

  const mainRef = useRef<HTMLElement | null>(null);
  const panelRef = useRef<HTMLDivElement | null>(null);

  useGsapStagger(mainRef, "[data-ledger-section]", [hasLoadedOnce], { y: 12, duration: 0.4, stagger: 0.05 });

  const loadAll = useCallback(
    async (
      monthParam = selectedMonth,
      pageParam = page,
      pageSizeParam = pageSize,
      activeFilters = filters,
      modeParam = scopeMode,
      manualRefresh = false,
    ) => {
      setRefreshing(true);
      if (manualRefresh) beginGlobalRefreshActivity();
      setError(null);
      try {
        let effectiveStart = activeFilters.startDate;
        let effectiveEnd = activeFilters.endDate;
        if (!effectiveStart && !effectiveEnd && modeParam === "month") {
          const bounds = monthDateBounds(monthParam);
          effectiveStart = bounds.start;
          effectiveEnd = bounds.end;
        }
        const startIso = effectiveStart ? new Date(`${effectiveStart}T00:00:00`).toISOString() : undefined;
        const endIso = effectiveEnd ? new Date(`${effectiveEnd}T23:59:59.999`).toISOString() : undefined;

        const [accs, cats, txPage, stats, rules] = await Promise.all([
          listAccounts(),
          listCategories(),
          listTransactions({
            page: pageParam,
            page_size: pageSizeParam,
            q: activeFilters.q.trim() || undefined,
            account_id: activeFilters.accountId || undefined,
            category_id: activeFilters.categoryId || undefined,
            tx_type: activeFilters.txType || undefined,
            tag: activeFilters.tag || undefined,
            start: startIso,
            end: endIso,
          }),
          fetchDashboardExpenses({ month: monthParam }),
          listRecurringRules().catch(() => [] as RecurringRuleOut[]),
        ]);
        setAccounts(accs);
        setCategories(cats);
        setTransactions(txPage.items);
        setTxTotal(txPage.total);
        setFilteredSummary({
          baseCurrency: txPage.base_currency ?? stats?.base_currency ?? "CNY",
          expense: txPage.filtered_expense_base ?? "0.00",
          income: txPage.filtered_income_base ?? "0.00",
          net: txPage.filtered_net_base ?? "0.00",
          tags: txPage.available_tags ?? [],
        });
        setExpenseStats(stats);
        setRecurringRules(rules);
        setHasLoadedOnce(true);
        if (manualRefresh) {
          toast.success("账单数据已更新");
          animateRefreshSettle(panelRef.current);
        }
      } catch (err) {
        if (err instanceof ApiError && err.status === 401) setError("请先登录后再访问记账工作台。");
        else setError(err instanceof ApiError ? err.message : "加载记账数据失败");
      } finally {
        setRefreshing(false);
        if (manualRefresh) endGlobalRefreshActivity();
      }
    },
    [selectedMonth, page, pageSize, filters, scopeMode],
  );

  useEffect(() => { void loadAll(); }, [loadAll]);
  useEffect(() => {
    const onDataChanged = () => void loadAll();
    const onGlobalRefresh = () => void loadAll(selectedMonth, page, pageSize, filters, scopeMode, true);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    window.addEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    return () => {
      window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
      window.removeEventListener(GLOBAL_REFRESH_EVENT, onGlobalRefresh);
    };
  }, [loadAll, selectedMonth, page, pageSize, filters, scopeMode]);

  useEffect(() => { animatePanelReveal(panelRef.current); }, [tab]);
  // 监听快捷键 N（非输入控件焦点下）弹出极速记账弹窗
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      const tag = (e.target as HTMLElement | null)?.tagName?.toLowerCase();
      if (!e.metaKey && !e.ctrlKey && !e.altKey && e.key.toLowerCase() === "n" && tag !== "input" && tag !== "textarea" && tag !== "select") {
        e.preventDefault();
        openQuickEntryModal({ mode: "ledger" });
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const accountNameMap = useMemo(() => new Map(accounts.map((a) => [a.id, a.name])), [accounts]);
  const isAllHistory = scopeMode === "all" && !filters.startDate && !filters.endDate;

  function handleMonthChange(nextMonth: string) {
    setSelectedMonth(nextMonth);
    setScopeMode("month");
    setFilters((prev) => ({ ...prev, startDate: "", endDate: "" }));
    setPage(1);
  }

  function handleFilterChange(next: LedgerFilters) {
    if (next.startDate || next.endDate) setScopeMode("all");
    setFilters(next);
    setPage(1);
  }

  async function handleQuickSeedAccounts() {
    setCreatingDefaultAcc(true);
    try {
      await Promise.all(DEFAULT_ACCOUNTS_SEED.map((item) => createAccount(item)));
      toast.success("已初始化支付宝、微信零钱与招商银行账户");
      await loadAll();
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "创建常用账户失败");
    } finally {
      setCreatingDefaultAcc(false);
    }
  }

  async function confirmDeleteTx() {
    if (!deletingTx) return;
    setDeleteBusy(true);
    try {
      await deleteTransaction(deletingTx.id);
      toast.success("已删除流水并同步回滚账户余额");
      setDeletingTx(null);
      await loadAll();
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "删除流水失败");
      setDeletingTx(null);
    } finally {
      setDeleteBusy(false);
    }
  }

  return (
    <main ref={mainRef} className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <PageBanner
        title="记账"
        description="双栏工作台：按月流水、预算进度、周期账单与标签体系一体化管理"
        actions={
          <>
            <button type="button" onClick={() => setAiDialogOpen(true)} className="ol-tool-btn">
              <Sparkles className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
              <span>AI 记账</span>
            </button>
            <button type="button" onClick={() => setCsvSheetOpen(true)} className="ol-tool-btn">
              <FileSpreadsheet className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
              <span>导入账单</span>
            </button>
            <button type="button" onClick={() => openQuickEntryModal({ mode: "ledger" })} className="ol-tool-btn-primary">
              <Plus className="h-4 w-4" aria-hidden="true" />
              <span>记一笔</span>
            </button>
            <button
              type="button"
              disabled={refreshing}
              onClick={() => void loadAll(selectedMonth, page, pageSize, filters, scopeMode, true)}
              aria-label="刷新账单"
              title="刷新账单"
              className="ol-tool-btn w-[34px] px-0"
            >
              <RefreshCw className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`} aria-hidden="true" />
            </button>
          </>
        }
      />

      <NoticeBanner
        message={error} variant="error" onDismiss={() => setError(null)}
        action={error?.includes("登录") ? <Link href="/login" className="underline">前往登录</Link> : undefined}
      />

      {hasLoadedOnce && !error && accounts.length === 0 ? (
        <div className="ol-surface-card flex flex-wrap items-center justify-between gap-3 p-4 text-sm">
          <span className="text-muted-foreground">
            当前尚未创建任何账户，可一键初始化常用账户（支付宝 / 微信零钱 / 招商银行）以开始记账。
          </span>
          <button type="button" disabled={creatingDefaultAcc} onClick={handleQuickSeedAccounts} className="ol-tool-btn-primary">
            {creatingDefaultAcc ? "创建中..." : "一键创建常用账户"}
          </button>
        </div>
      ) : null}

      <LedgerToolbar
        tab={tab} onTabChange={setTab} txTotal={txTotal}
        budgetCount={expenseStats?.budgets?.length ?? 0}
        activeRecurringCount={recurringRules.filter((r) => r.is_active).length}
        selectedMonth={selectedMonth} onMonthChange={handleMonthChange}
        isAllHistory={isAllHistory}
        onToggleAllHistory={() => {
          setScopeMode(isAllHistory ? "month" : "all");
          setFilters((prev) => ({ ...prev, startDate: "", endDate: "" }));
          setPage(1);
        }}
      />

      {tab === "timeline" ? (
        <div data-ledger-section>
          <LedgerPulseStrip
            monthLabel={`${Number(selectedMonth.split("-")[1])}月`}
            stats={expenseStats}
            privacyHidden={privacyHidden}
            onManageBudget={() => setTab("budgets")}
          />
        </div>
      ) : null}

      <div
        ref={panelRef}
        data-ledger-section
        className={`transition-opacity duration-200 ${refreshing && hasLoadedOnce ? "opacity-75" : "opacity-100"}`}
      >
        {tab === "timeline" ? (
          <div className="grid grid-cols-1 items-stretch gap-4 lg:min-h-[640px] lg:grid-cols-12">
            <div className="lg:relative lg:col-span-8">
              <div className="flex flex-col gap-4 lg:absolute lg:inset-0">
                <div className="shrink-0">
                  <LedgerFilterBar
                    filters={filters} onChange={handleFilterChange}
                    accounts={accounts} categories={categories} availableTags={filteredSummary.tags}
                    totalCount={txTotal} filteredExpense={filteredSummary.expense}
                    filteredIncome={filteredSummary.income} filteredNet={filteredSummary.net}
                    baseCurrency={filteredSummary.baseCurrency} privacyHidden={privacyHidden}
                  />
                </div>
                <LedgerTimeline
                  className="lg:min-h-0 lg:flex-1"
                  transactions={transactions} loading={!hasLoadedOnce && refreshing}
                  page={page} pageSize={pageSize} total={txTotal}
                  scopeIsMonth={scopeMode === "month" && !filters.startDate && !filters.endDate}
                  onShowAllHistory={() => { setScopeMode("all"); setPage(1); }}
                  onPageChange={setPage}
                  onPageSizeChange={(nextSize) => { setPageSize(nextSize); setPage(1); }}
                  accountNameMap={accountNameMap} categories={categories}
                  onSelectTx={setViewingTx} onEditTx={setEditingTx} onDeleteTx={setDeletingTx}
                  onSelectTag={(tag) => handleFilterChange({ ...filters, tag: filters.tag === tag ? "" : tag })}
                  privacyHidden={privacyHidden}
                />
              </div>
            </div>

            <div className="lg:col-span-4">
              <LedgerSidebar
                stats={expenseStats} categories={categories} recurringRules={recurringRules}
                activeCategoryId={filters.categoryId} privacyHidden={privacyHidden}
                onSelectCategory={(categoryId) => handleFilterChange({ ...filters, categoryId })}
                onSwitchTab={setTab}
              />
            </div>
          </div>
        ) : tab === "budgets" ? (
          <ExpenseSummaryPanel
            month={selectedMonth} onMonthChange={handleMonthChange}
            stats={expenseStats} categories={categories} onBudgetSaved={() => void loadAll()}
          />
        ) : (
          <LedgerRecurringPanel
            accounts={accounts} categories={categories}
            privacyHidden={privacyHidden} onChanged={() => void loadAll()}
          />
        )}
      </div>

      <LedgerModals
        accounts={accounts} categories={categories} privacyHidden={privacyHidden}
        aiDialogOpen={aiDialogOpen} onAiOpenChange={setAiDialogOpen}
        csvSheetOpen={csvSheetOpen} onCsvOpenChange={setCsvSheetOpen}
        viewingTx={viewingTx} onCloseView={() => setViewingTx(null)}
        onEditFromDetail={setEditingTx} onDeleteFromDetail={setDeletingTx}
        onSelectTagFromDetail={(tag) => handleFilterChange({ ...filters, tag: filters.tag === tag ? "" : tag })}
        editingTx={editingTx} onCloseEdit={() => setEditingTx(null)}
        deletingTx={deletingTx} deleteBusy={deleteBusy}
        onCancelDelete={() => !deleteBusy && setDeletingTx(null)}
        onConfirmDelete={() => void confirmDeleteTx()}
        onReload={() => void loadAll()}
      />
    </main>
  );
}

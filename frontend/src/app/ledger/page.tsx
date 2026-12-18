"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { FileSpreadsheet, Plus, RefreshCw, Sparkles } from "lucide-react";
import { toast } from "sonner";
import { DATA_CHANGED_EVENT, openQuickEntryModal } from "@/components/layout/app-shell";
import { ExpenseSummaryPanel } from "@/components/ledger/expense-summary-panel";
import { type LedgerFilters, LedgerFilterBar } from "@/components/ledger/ledger-filter-bar";
import { LedgerModals } from "@/components/ledger/ledger-modals";
import { LedgerRecurringPanel } from "@/components/ledger/ledger-recurring-panel";
import { LedgerTimeline } from "@/components/ledger/ledger-timeline";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { ApiError } from "@/lib/api/client";
import { type DashboardExpensesResponse, fetchDashboardExpenses } from "@/lib/api/dashboard";
import {
  type AccountOut,
  type CategoryTreeOut,
  type TransactionOut,
  createAccount,
  deleteTransaction,
  listAccounts,
  listCategories,
  listTransactions,
} from "@/lib/api/ledger";
import { animatePanelReveal, useGsapStagger } from "@/lib/motion";
import { useThemePrefs } from "@/lib/theme";

const PAGE_SIZE = 30;

export default function LedgerPage() {
  const { privacyHidden } = useThemePrefs();
  const [tab, setTab] = useState<"timeline" | "budgets" | "recurring">("timeline");
  const [accounts, setAccounts] = useState<AccountOut[]>([]);
  const [categories, setCategories] = useState<CategoryTreeOut[]>([]);
  const [transactions, setTransactions] = useState<TransactionOut[]>([]);
  const [txTotal, setTxTotal] = useState(0);
  const [page, setPage] = useState(1);

  const [filters, setFilters] = useState<LedgerFilters>({
    q: "",
    startDate: "",
    endDate: "",
    accountId: "",
    categoryId: "",
    txType: "",
  });

  const [expenseStats, setExpenseStats] = useState<DashboardExpensesResponse | null>(null);
  const [selectedMonth, setSelectedMonth] = useState(() => new Date().toISOString().slice(0, 7));
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [aiDialogOpen, setAiDialogOpen] = useState(false);
  const [csvSheetOpen, setCsvSheetOpen] = useState(false);
  const [editingTx, setEditingTx] = useState<TransactionOut | null>(null);
  const [deletingTx, setDeletingTx] = useState<TransactionOut | null>(null);
  const [deleteBusy, setDeleteBusy] = useState(false);
  const [creatingDefaultAcc, setCreatingDefaultAcc] = useState(false);

  const mainRef = useRef<HTMLElement | null>(null);
  const panelRef = useRef<HTMLDivElement | null>(null);

  useGsapStagger(mainRef, "[data-ledger-section]", [!loading], {
    y: 12,
    duration: 0.4,
    stagger: 0.05,
  });

  const loadAll = useCallback(
    async (monthParam = selectedMonth, pageParam = page, activeFilters = filters) => {
      setLoading(true);
      setError(null);
      try {
        const startIso = activeFilters.startDate
          ? new Date(`${activeFilters.startDate}T00:00:00`).toISOString()
          : undefined;
        const endIso = activeFilters.endDate
          ? new Date(`${activeFilters.endDate}T23:59:59.999`).toISOString()
          : undefined;

        const [accs, cats, txPage, stats] = await Promise.all([
          listAccounts(),
          listCategories(),
          listTransactions({
            page: pageParam,
            page_size: PAGE_SIZE,
            q: activeFilters.q.trim() || undefined,
            account_id: activeFilters.accountId || undefined,
            category_id: activeFilters.categoryId || undefined,
            tx_type: activeFilters.txType || undefined,
            start: startIso,
            end: endIso,
          }),
          fetchDashboardExpenses({ month: monthParam }),
        ]);
        setAccounts(accs);
        setCategories(cats);
        setTransactions(txPage.items);
        setTxTotal(txPage.total);
        setExpenseStats(stats);
      } catch (err) {
        if (err instanceof ApiError && err.status === 401) {
          setError("请先登录后再访问记账工作台。");
        } else {
          setError(err instanceof ApiError ? err.message : "加载记账数据失败");
        }
      } finally {
        setLoading(false);
      }
    },
    [selectedMonth, page, filters],
  );

  useEffect(() => {
    void loadAll();
  }, [loadAll]);

  useEffect(() => {
    const onDataChanged = () => void loadAll();
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    return () => window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
  }, [loadAll]);

  useEffect(() => {
    animatePanelReveal(panelRef.current);
  }, [tab]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      const tag = (e.target as HTMLElement | null)?.tagName?.toLowerCase();
      if (
        !e.metaKey &&
        !e.ctrlKey &&
        !e.altKey &&
        e.key.toLowerCase() === "n" &&
        tag !== "input" &&
        tag !== "textarea" &&
        tag !== "select"
      ) {
        e.preventDefault();
        openQuickEntryModal({ mode: "ledger" });
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const accountNameMap = useMemo(
    () => new Map(accounts.map((a) => [a.id, a.name])),
    [accounts],
  );

  async function handleQuickSeedAccounts() {
    setCreatingDefaultAcc(true);
    try {
      await Promise.all([
        createAccount({
          name: "支付宝",
          account_type: "alipay",
          currency: "CNY",
          initial_balance: "0.00",
          sort_order: 1,
        }),
        createAccount({
          name: "微信零钱",
          account_type: "wechat",
          currency: "CNY",
          initial_balance: "0.00",
          sort_order: 2,
        }),
        createAccount({
          name: "招商银行",
          account_type: "bank",
          currency: "CNY",
          initial_balance: "0.00",
          sort_order: 3,
        }),
      ]);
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
        description="按日分组账单时间轴、多维筛选与实时合计、AI 一句话/截图识别、CSV 去重导入、预算与周期账单"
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
            <button
              type="button"
              onClick={() => openQuickEntryModal({ mode: "ledger" })}
              className="ol-tool-btn-primary"
            >
              <Plus className="h-4 w-4" aria-hidden="true" />
              <span>记一笔 (N)</span>
            </button>
            <button
              type="button"
              onClick={() => void loadAll()}
              aria-label="刷新记账数据"
              className="ol-tool-btn w-[34px] px-0"
            >
              <RefreshCw
                className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`}
                aria-hidden="true"
              />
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

      {!loading && !error && accounts.length === 0 ? (
        <div className="ol-surface-card flex flex-wrap items-center justify-between gap-3 p-4 text-sm">
          <span className="text-muted-foreground">
            当前尚未创建任何账户，可一键初始化常用账户（支付宝 / 微信零钱 / 招商银行）以开始记账。
          </span>
          <button
            type="button"
            disabled={creatingDefaultAcc}
            onClick={handleQuickSeedAccounts}
            className="ol-tool-btn-primary"
          >
            {creatingDefaultAcc ? "创建中..." : "一键创建常用账户"}
          </button>
        </div>
      ) : null}

      <div data-ledger-section className="flex flex-wrap items-center justify-between gap-3">
        <SegmentedControl
          ariaLabel="切换记账功能模块"
          value={tab}
          onChange={setTab}
          options={[
            { value: "timeline", label: "账单流水", count: txTotal },
            { value: "budgets", label: "月度预算" },
            { value: "recurring", label: "周期账单" },
          ]}
        />
        <Link href="/settings" className="text-xs font-semibold text-accent-ink hover:underline">
          管理记账分类 →
        </Link>
      </div>

      <div ref={panelRef} data-ledger-section className="space-y-4">
        {tab === "timeline" ? (
          <>
            <LedgerFilterBar
              filters={filters}
              onChange={(next) => {
                setFilters(next);
                setPage(1);
              }}
              accounts={accounts}
              categories={categories}
              transactions={transactions}
              totalCount={txTotal}
              baseCurrency={expenseStats?.base_currency ?? "CNY"}
              privacyHidden={privacyHidden}
            />
            <LedgerTimeline
              transactions={transactions}
              loading={loading}
              page={page}
              pageSize={PAGE_SIZE}
              total={txTotal}
              onPageChange={setPage}
              accountNameMap={accountNameMap}
              categories={categories}
              onEditTx={(tx) => setEditingTx(tx)}
              onDeleteTx={(tx) => setDeletingTx(tx)}
              privacyHidden={privacyHidden}
            />
          </>
        ) : tab === "budgets" ? (
          <ExpenseSummaryPanel
            month={selectedMonth}
            onMonthChange={(m) => {
              setSelectedMonth(m);
              void loadAll(m);
            }}
            stats={expenseStats}
            accounts={accounts}
            onBudgetSaved={() => void loadAll(selectedMonth)}
          />
        ) : (
          <LedgerRecurringPanel
            accounts={accounts}
            categories={categories}
            privacyHidden={privacyHidden}
          />
        )}
      </div>

      <LedgerModals
        accounts={accounts}
        categories={categories}
        aiDialogOpen={aiDialogOpen}
        onAiOpenChange={setAiDialogOpen}
        csvSheetOpen={csvSheetOpen}
        onCsvOpenChange={setCsvSheetOpen}
        editingTx={editingTx}
        onCloseEdit={() => setEditingTx(null)}
        deletingTx={deletingTx}
        deleteBusy={deleteBusy}
        onCancelDelete={() => !deleteBusy && setDeletingTx(null)}
        onConfirmDelete={() => void confirmDeleteTx()}
        onReload={() => void loadAll()}
      />
    </main>
  );
}

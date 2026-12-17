"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { Plus, RefreshCw, Trash2 } from "lucide-react";
import { CsvImportWizard } from "@/components/import/csv-import-wizard";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { ExpenseSummaryPanel } from "@/components/ledger/expense-summary-panel";
import { AiEntryPanel } from "@/components/quick-entry/ai-entry-panel";
import { QuickEntryDialog } from "@/components/quick-entry/quick-entry-dialog";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { NoticeBanner } from "@/components/ui/notice-banner";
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

export default function LedgerPage() {
  const [accounts, setAccounts] = useState<AccountOut[]>([]);
  const [categories, setCategories] = useState<CategoryTreeOut[]>([]);
  const [transactions, setTransactions] = useState<TransactionOut[]>([]);
  const [expenseStats, setExpenseStats] = useState<DashboardExpensesResponse | null>(null);
  const [selectedMonth, setSelectedMonth] = useState(() => new Date().toISOString().slice(0, 7));
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [quickOpen, setQuickOpen] = useState(false);
  const [creatingDefaultAcc, setCreatingDefaultAcc] = useState(false);
  const [deletingTx, setDeletingTx] = useState<TransactionOut | null>(null);
  const [deleteBusy, setDeleteBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);

  const loadAll = useCallback(async (monthParam = selectedMonth) => {
    setLoading(true);
    setError(null);
    try {
      const [accs, cats, txPage, stats] = await Promise.all([
        listAccounts(),
        listCategories(),
        listTransactions({ page: 1, page_size: 30 }),
        fetchDashboardExpenses(monthParam),
      ]);
      setAccounts(accs);
      setCategories(cats);
      setTransactions(txPage.items);
      setExpenseStats(stats);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        setError("请先登录后再访问消费账本。");
      } else {
        setError(err instanceof ApiError ? err.message : "加载账本数据失败");
      }
    } finally {
      setLoading(false);
    }
  }, [selectedMonth]);

  useEffect(() => {
    void loadAll();
  }, [loadAll]);

  useEffect(() => {
    const onDataChanged = () => void loadAll();
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    return () => window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
  }, [loadAll]);

  // Global shortcut: N (outside inputs) or Cmd/Ctrl + J
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "j") {
        e.preventDefault();
        setQuickOpen(true);
        return;
      }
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
        setQuickOpen(true);
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const accountNameMap = useMemo(
    () => new Map(accounts.map((a) => [a.id, a.name])),
    [accounts],
  );
  const categoryNameMap = useMemo(() => {
    const map = new Map<string, string>();
    for (const p of categories) {
      map.set(p.id, p.name);
      for (const c of p.children ?? []) {
        map.set(c.id, `${p.name} / ${c.name}`);
      }
    }
    return map;
  }, [categories]);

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
      await loadAll();
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "创建常用账户失败");
    } finally {
      setCreatingDefaultAcc(false);
    }
  }

  async function confirmDeleteTx() {
    if (!deletingTx) return;
    setDeleteBusy(true);
    setError(null);
    try {
      await deleteTransaction(deletingTx.id);
      setNotice("已删除该笔消费流水并同步回滚账户余额。");
      setDeletingTx(null);
      await loadAll();
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "删除流水失败");
      setDeletingTx(null);
    } finally {
      setDeleteBusy(false);
    }
  }

  return (
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <header className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <h1 className="text-[22px] font-bold tracking-[-0.02em] text-foreground">
            消费账本工作台
          </h1>
          <p className="mt-1 text-[13px] text-muted-foreground">
            3 秒极速记账、AI 一句话/截图识别、支付宝与微信 CSV 去重导入与月度预算追踪
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            onClick={() => setQuickOpen(true)}
            className="ol-tool-btn-primary"
          >
            <Plus className="h-4 w-4" aria-hidden="true" />
            <span>3 秒记一笔 (N)</span>
          </button>
          <button
            type="button"
            onClick={() => void loadAll()}
            aria-label="刷新账本数据"
            className="ol-tool-btn w-[34px] px-0"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`} aria-hidden="true" />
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
        autoHideMs={4000}
        onDismiss={() => setNotice(null)}
      />

      {!loading && !error && accounts.length === 0 && (
        <div className="ol-surface-card flex flex-wrap items-center justify-between gap-3 p-4 text-sm">
          <span className="text-muted-foreground">
            当前尚未创建任何账户，可一键初始化常用账户（支付宝 / 微信零钱 / 招商银行）以开始记账。
          </span>
          <button
            type="button"
            disabled={creatingDefaultAcc}
            onClick={handleQuickSeedAccounts}
            className="ol-tool-btn-primary disabled:opacity-50"
          >
            {creatingDefaultAcc ? "创建中..." : "一键创建常用账户"}
          </button>
        </div>
      )}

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

      <AiEntryPanel
        accounts={accounts}
        categories={categories}
        onCommitted={() => void loadAll()}
      />

      <CsvImportWizard
        accounts={accounts}
        categories={categories}
        onImported={() => void loadAll()}
      />

      <section className="ol-surface-card p-5">
        <div className="flex items-center justify-between gap-2">
          <h2 className="text-[15.5px] font-bold text-foreground">最近流水</h2>
          <span className="tabular-nums rounded-full border border-border bg-surface-subtle px-2.5 py-0.5 text-xs text-muted-foreground">
            共 {transactions.length} 条
          </span>
        </div>

        {transactions.length === 0 ? (
          <p className="mt-4 text-sm text-muted-foreground">
            暂无消费流水。按 <kbd className="rounded border border-border bg-surface-subtle px-1.5 py-0.5 font-mono text-xs">N</kbd>{" "}
            立即记录第一笔，或使用上方 AI 记账 / CSV 导入。
          </p>
        ) : (
          <div className="mt-3 divide-y divide-border">
            {transactions.map((tx) => (
              <div
                key={tx.id}
                className="flex items-center justify-between gap-3 py-3 text-sm"
              >
                <div className="min-w-0 flex-1">
                  <div className="truncate font-medium text-foreground">
                    {tx.note || (tx.category_id ? categoryNameMap.get(tx.category_id) : "未命名流水")}
                  </div>
                  <div className="tabular-nums mt-0.5 flex flex-wrap gap-x-2 text-xs text-muted-foreground">
                    <span>{new Date(tx.occurred_at).toLocaleString("zh-CN")}</span>
                    <span>· {accountNameMap.get(tx.account_id) ?? "未知账户"}</span>
                    {tx.category_id && <span>· {categoryNameMap.get(tx.category_id)}</span>}
                    <span>· 来源:{tx.source}</span>
                  </div>
                </div>
                <div className="flex items-center gap-3">
                  <span
                    className={`tabular-nums font-semibold ${
                      tx.tx_type === "income"
                        ? "text-success"
                        : tx.tx_type === "transfer"
                          ? "text-muted-foreground"
                          : "text-foreground"
                    }`}
                  >
                    {tx.tx_type === "income" ? "+" : tx.tx_type === "expense" ? "-" : ""}
                    {tx.amount} {tx.currency}
                  </span>
                  <button
                    type="button"
                    aria-label="删除该条流水"
                    onClick={() => setDeletingTx(tx)}
                    className="rounded-md p-1.5 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                  >
                    <Trash2 className="h-4 w-4" aria-hidden="true" />
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </section>

      <QuickEntryDialog
        open={quickOpen}
        onClose={() => setQuickOpen(false)}
        accounts={accounts}
        categories={categories}
        onCreated={() => void loadAll()}
      />

      <ConfirmDialog
        open={Boolean(deletingTx)}
        title="确认删除该笔流水"
        description="删除后系统将在同一事务中自动回滚对应资金账户的余额变动。"
        details={
          deletingTx
            ? [
                `金额：${deletingTx.amount} ${deletingTx.currency} · 账户：${accountNameMap.get(deletingTx.account_id) ?? "未知账户"}`,
                deletingTx.note ? `备注：${deletingTx.note}` : "无备注",
              ]
            : undefined
        }
        confirmLabel="确认删除"
        variant="danger"
        busy={deleteBusy}
        onConfirm={() => void confirmDeleteTx()}
        onCancel={() => setDeletingTx(null)}
      />
    </main>
  );
}

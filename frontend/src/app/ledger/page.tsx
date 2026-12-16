"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { Plus, RefreshCw, Settings, Trash2 } from "lucide-react";
import { CsvImportWizard } from "@/components/import/csv-import-wizard";
import { ExpenseSummaryPanel } from "@/components/ledger/expense-summary-panel";
import { AiEntryPanel } from "@/components/quick-entry/ai-entry-panel";
import { QuickEntryDialog } from "@/components/quick-entry/quick-entry-dialog";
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

  async function handleDeleteTx(id: string) {
    try {
      await deleteTransaction(id);
      await loadAll();
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "删除流水失败");
    }
  }

  return (
    <main className="mx-auto min-h-screen max-w-5xl space-y-5 px-4 py-6 sm:px-6">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2 text-xs text-muted-foreground">
            <Link href="/" className="hover:text-primary">
              今日总览
            </Link>
            <span>/</span>
            <Link href="/trends" className="hover:text-primary">
              每日统计
            </Link>
            <span>/</span>
            <Link href="/investments" className="hover:text-primary">
              投资持仓
            </Link>
            <span>/</span>
            <span className="font-medium text-foreground">消费账本</span>
          </div>
          <h1 className="mt-1 text-2xl font-semibold tracking-tight text-foreground">
            消费账本工作台
          </h1>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            onClick={() => setQuickOpen(true)}
            className="inline-flex items-center gap-1.5 bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Plus className="h-4 w-4" />
            <span>3 秒记一笔 (N)</span>
          </button>
          <button
            type="button"
            onClick={() => void loadAll()}
            aria-label="刷新账本数据"
            className="border border-border bg-surface p-2 text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            <RefreshCw className={`h-4 w-4 ${loading ? "animate-spin" : ""}`} />
          </button>
          <Link
            href="/settings"
            aria-label="前往系统设置"
            className="border border-border bg-surface p-2 text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Settings className="h-4 w-4" />
          </Link>
        </div>
      </header>

      {error && (
        <div
          className="flex flex-wrap items-center justify-between gap-2 border border-border bg-surface p-4 text-sm text-pnl-up"
          style={{ borderRadius: "var(--radius)" }}
          role="alert"
        >
          <span>{error}</span>
          <Link
            href="/login"
            className="border border-border bg-background px-3 py-1 text-xs text-foreground hover:border-primary"
            style={{ borderRadius: "var(--radius)" }}
          >
            前往登录
          </Link>
        </div>
      )}

      {!loading && !error && accounts.length === 0 && (
        <div
          className="flex flex-wrap items-center justify-between gap-3 border border-border bg-surface p-4 text-sm"
          style={{ borderRadius: "var(--radius)" }}
        >
          <span className="text-muted-foreground">
            当前尚未创建任何账户，可一键初始化常用账户（支付宝 / 微信零钱 / 招商银行）以开始记账。
          </span>
          <button
            type="button"
            disabled={creatingDefaultAcc}
            onClick={handleQuickSeedAccounts}
            className="bg-primary px-3.5 py-1.5 text-xs font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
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

      <section
        className="border border-border bg-surface p-4 sm:p-5"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <div className="flex items-center justify-between gap-2">
          <h2 className="text-base font-semibold text-foreground">最近流水</h2>
          <span className="tabular-nums text-xs text-muted-foreground">
            共 {transactions.length} 条
          </span>
        </div>

        {transactions.length === 0 ? (
          <p className="mt-4 text-sm text-muted-foreground">
            暂无消费流水。按 <kbd className="border border-border px-1.5 py-0.5 text-xs">N</kbd>{" "}
            立即记录第一笔，或使用上方 AI 记账 / CSV 导入。
          </p>
        ) : (
          <div className="mt-3 divide-y divide-border">
            {transactions.map((tx) => (
              <div
                key={tx.id}
                className="flex items-center justify-between gap-3 py-2.5 text-sm"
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
                        ? "text-pnl-up"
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
                    onClick={() => void handleDeleteTx(tx.id)}
                    className="text-muted-foreground hover:text-pnl-up"
                  >
                    <Trash2 className="h-4 w-4" />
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
    </main>
  );
}

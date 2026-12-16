"use client";

import Link from "next/link";
import { useState } from "react";
import { CreditCard, PiggyBank, Wallet } from "lucide-react";
import { maskAmount } from "@/components/investments/positions-table";
import { CategoryIcon } from "@/components/ui/category-icon";
import { ApiError } from "@/lib/api/client";
import {
  type DashboardExpensesResponse,
  upsertBudget,
} from "@/lib/api/dashboard";
import type { AccountOut } from "@/lib/api/ledger";
import { useThemePrefs } from "@/lib/theme";

interface ExpenseSummaryPanelProps {
  month: string;
  onMonthChange: (nextMonth: string) => void;
  stats: DashboardExpensesResponse | null;
  accounts: AccountOut[];
  onBudgetSaved: () => void;
}

export function ExpenseSummaryPanel({
  month,
  onMonthChange,
  stats,
  accounts,
  onBudgetSaved,
}: ExpenseSummaryPanelProps) {
  const { privacyHidden } = useThemePrefs();
  const [editingTotalBudget, setEditingTotalBudget] = useState(false);
  const [budgetInput, setBudgetInput] = useState("");
  const [savingBudget, setSavingBudget] = useState(false);
  const [budgetError, setBudgetError] = useState<string | null>(null);

  const activeAccounts = accounts.filter((a) => !a.is_archived);
  const creditCards = activeAccounts.filter((a) => a.account_type === "credit_card");
  const cashAccounts = activeAccounts.filter((a) => a.account_type !== "credit_card");

  async function handleSaveTotalBudget(e: React.FormEvent) {
    e.preventDefault();
    setBudgetError(null);
    if (!/^\d+(\.\d{1,2})?$/.test(budgetInput.trim()) || Number(budgetInput) <= 0) {
      setBudgetError("请输入大于 0 的月度预算金额");
      return;
    }
    setSavingBudget(true);
    try {
      await upsertBudget({
        year_month: month,
        category_id: null,
        amount_limit: budgetInput.trim(),
        currency: stats?.base_currency ?? "CNY",
      });
      setEditingTotalBudget(false);
      setBudgetInput("");
      onBudgetSaved();
    } catch (err: unknown) {
      setBudgetError(err instanceof ApiError ? err.message : "保存月度预算失败");
    } finally {
      setSavingBudget(false);
    }
  }

  return (
    <section className="space-y-4">
      {/* 月度收支汇总 + 月份切换 */}
      <div
        className="border border-border bg-surface p-4 sm:p-5"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-sm font-semibold text-foreground">月度收支与预算执行</h2>
            <p className="mt-0.5 text-xs text-muted-foreground">
              按一级分类统计占比，支持快速设定本月总预算
            </p>
          </div>
          <div className="flex items-center gap-2">
            <input
              type="month"
              value={month}
              onChange={(e) => onMonthChange(e.target.value)}
              aria-label="选择统计月份"
              className="border border-border bg-background px-2.5 py-1.5 text-xs text-foreground tabular-nums focus:border-primary focus:outline-none"
              style={{ borderRadius: "var(--radius)" }}
            />
            <button
              type="button"
              onClick={() => setEditingTotalBudget((v) => !v)}
              className="inline-flex items-center gap-1 border border-border bg-background px-2.5 py-1.5 text-xs font-medium text-foreground hover:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              <PiggyBank className="h-3.5 w-3.5 text-primary" aria-hidden="true" />
              <span>设月预算</span>
            </button>
          </div>
        </div>

        {editingTotalBudget ? (
          <form onSubmit={handleSaveTotalBudget} className="mt-3 flex flex-wrap items-center gap-2">
            <input
              type="text"
              inputMode="decimal"
              value={budgetInput}
              onChange={(e) => setBudgetInput(e.target.value)}
              placeholder="输入本月总预算，如 5000"
              className="w-48 border border-border bg-background px-3 py-1.5 text-xs text-foreground tabular-nums focus:border-primary focus:outline-none"
              style={{ borderRadius: "var(--radius)" }}
            />
            <button
              type="submit"
              disabled={savingBudget}
              className="bg-primary px-3 py-1.5 text-xs font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
              style={{ borderRadius: "var(--radius)" }}
            >
              {savingBudget ? "保存中..." : "保存"}
            </button>
            {budgetError ? <span className="text-xs text-pnl-up">{budgetError}</span> : null}
          </form>
        ) : null}

        <div className="mt-4 grid grid-cols-3 gap-3">
          <div
            className="border border-border bg-background p-3"
            style={{ borderRadius: "calc(var(--radius) * 0.85)" }}
          >
            <div className="text-[11px] text-muted-foreground">本月支出</div>
            <div className="mt-1 text-base font-semibold text-foreground tabular-nums">
              {maskAmount(stats?.total_expense ?? "0.00", privacyHidden)}
            </div>
          </div>
          <div
            className="border border-border bg-background p-3"
            style={{ borderRadius: "calc(var(--radius) * 0.85)" }}
          >
            <div className="text-[11px] text-muted-foreground">本月收入</div>
            <div className="mt-1 text-base font-semibold text-pnl-up tabular-nums">
              {maskAmount(stats?.total_income ?? "0.00", privacyHidden)}
            </div>
          </div>
          <div
            className="border border-border bg-background p-3"
            style={{ borderRadius: "calc(var(--radius) * 0.85)" }}
          >
            <div className="text-[11px] text-muted-foreground">本月结余</div>
            <div className="mt-1 text-base font-semibold text-foreground tabular-nums">
              {maskAmount(stats?.net_cashflow ?? "0.00", privacyHidden)}
            </div>
          </div>
        </div>

        {/* 预算进度条 */}
        {stats?.budgets && stats.budgets.length > 0 ? (
          <div className="mt-4 space-y-2.5 border-t border-border pt-3">
            {stats.budgets.map((b) => {
              const pct = Math.min(100, Math.max(0, Number(b.usage_ratio) * 100));
              const over = Number(b.usage_ratio) > 1;
              return (
                <div key={b.id} className="text-xs">
                  <div className="flex items-center justify-between gap-2">
                    <span className="font-medium text-foreground">
                      {b.category_name ?? "本月总预算"}
                    </span>
                    <span className="text-muted-foreground tabular-nums">
                      已用 {b.spent_amount} / {b.amount_limit} ({pct.toFixed(1)}%)
                    </span>
                  </div>
                  <div
                    className="mt-1 h-2 w-full overflow-hidden bg-background"
                    style={{ borderRadius: "4px" }}
                  >
                    <div
                      className="h-full transition-all"
                      style={{
                        width: `${pct}%`,
                        backgroundColor: over ? "var(--pnl-up)" : "var(--primary)",
                      }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        ) : null}
      </div>

      {/* 分类占比 + 账户与信用卡欠款卡片 */}
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <div
          className="border border-border bg-surface p-4 sm:p-5"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <h3 className="text-sm font-semibold text-foreground">分类支出占比</h3>
          {!stats?.by_category || stats.by_category.length === 0 ? (
            <p className="mt-3 text-xs text-muted-foreground">本月暂无消费分类数据。</p>
          ) : (
            <div className="mt-3 space-y-2.5">
              {stats.by_category.slice(0, 8).map((c) => {
                const pct = Math.min(100, Math.max(0, Number(c.ratio) * 100));
                return (
                  <div key={c.category_id ?? c.category_name} className="text-xs">
                    <div className="flex items-center justify-between gap-2">
                      <span className="inline-flex min-w-0 items-center gap-1.5 font-medium text-foreground">
                        <CategoryIcon icon={null} className="h-3.5 w-3.5 shrink-0 text-primary" />
                        <span className="truncate">{c.category_name}</span>
                        <span className="shrink-0 font-normal text-muted-foreground">
                          ({c.tx_count} 笔)
                        </span>
                      </span>
                      <span className="shrink-0 text-muted-foreground tabular-nums">
                        {maskAmount(c.amount, privacyHidden)} ({pct.toFixed(1)}%)
                      </span>
                    </div>
                    <div
                      className="mt-1 h-1.5 w-full overflow-hidden bg-background"
                      style={{ borderRadius: "4px" }}
                    >
                      <div className="h-full bg-primary" style={{ width: `${pct}%` }} />
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        <div
          className="border border-border bg-surface p-4 sm:p-5"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="flex items-center justify-between gap-2">
            <h3 className="text-sm font-semibold text-foreground">账户余额与信用卡欠款</h3>
            <Link href="/accounts" className="text-xs font-medium text-primary hover:underline">
              管理全部账户 →
            </Link>
          </div>
          {activeAccounts.length === 0 ? (
            <p className="mt-3 text-xs text-muted-foreground">暂无活跃账户。</p>
          ) : (
            <div className="mt-3 space-y-2">
              {cashAccounts.map((acc) => (
                <div
                  key={acc.id}
                  className="flex items-center justify-between gap-2 border border-border bg-background px-3 py-2 text-xs"
                  style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
                >
                  <span className="inline-flex items-center gap-1.5 font-medium text-foreground">
                    <Wallet className="h-3.5 w-3.5 text-primary" aria-hidden="true" />
                    <span>{acc.name}</span>
                  </span>
                  <span className="font-semibold text-foreground tabular-nums">
                    {maskAmount(acc.current_balance, privacyHidden)} {acc.currency}
                  </span>
                </div>
              ))}
              {creditCards.map((cc) => {
                const isDebt = Number(cc.current_balance) < 0;
                return (
                  <div
                    key={cc.id}
                    className="flex items-center justify-between gap-2 border border-border bg-background px-3 py-2 text-xs"
                    style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
                  >
                    <span className="inline-flex items-center gap-1.5 font-medium text-foreground">
                      <CreditCard className="h-3.5 w-3.5 text-pnl-up" aria-hidden="true" />
                      <span>{cc.name}</span>
                    </span>
                    <span
                      className={`font-semibold tabular-nums ${
                        isDebt ? "text-pnl-up" : "text-foreground"
                      }`}
                    >
                      {isDebt
                        ? `待还 ${maskAmount(cc.current_balance.replace("-", ""), privacyHidden)}`
                        : maskAmount(cc.current_balance, privacyHidden)}{" "}
                      {cc.currency}
                    </span>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      </div>
    </section>
  );
}

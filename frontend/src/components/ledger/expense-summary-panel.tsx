"use client";

import Link from "next/link";
import { useEffect, useRef, useState } from "react";
import { CreditCard, PieChart, PiggyBank, Wallet } from "lucide-react";
import { CategoryIcon } from "@/components/ui/category-icon";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { MonthPicker } from "@/components/ui/date-picker";
import { EmptyState } from "@/components/ui/empty-state";
import { RollingNumber } from "@/components/ui/rolling-number";
import { ApiError } from "@/lib/api/client";
import {
  type DashboardExpensesResponse,
  upsertBudget,
} from "@/lib/api/dashboard";
import type { AccountOut } from "@/lib/api/ledger";
import { formatMaskedMoney, isZeroAmount } from "@/lib/format";
import { animateProgressBars, useGsapStagger } from "@/lib/motion";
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
  const sectionRef = useRef<HTMLElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();
  const [savingBudget, setSavingBudget] = useState(false);
  const [budgetError, setBudgetError] = useState<string | null>(null);

  useGsapStagger(sectionRef, "[data-budget-kpi]", [Boolean(stats)], {
    y: 12,
    duration: 0.4,
    stagger: 0.05,
  });

  useEffect(() => {
    animateProgressBars(sectionRef.current, "[data-progress-fill]");
  }, [stats]);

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
    <section ref={sectionRef} className="space-y-4" onMouseLeave={hideTooltip}>
      {/* 月度收支汇总 + 月份切换 */}
      <div className="ol-surface-card p-5">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-[15.5px] font-bold text-foreground">月度收支与预算执行</h2>
            <p className="mt-0.5 text-xs text-muted-foreground">
              按一级分类统计占比，支持快速设定本月总预算
            </p>
          </div>
          <div className="flex items-center gap-2">
            <MonthPicker
              value={month}
              onChange={onMonthChange}
              ariaLabel="选择统计月份"
            />
            <button
              type="button"
              onClick={() => setEditingTotalBudget((v) => !v)}
              className="ol-tool-btn"
            >
              <PiggyBank className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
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
              className="ol-input h-[34px] w-48 px-3 text-xs tabular-nums"
            />
            <button
              type="submit"
              disabled={savingBudget}
              className="ol-tool-btn-primary disabled:opacity-50"
            >
              {savingBudget ? "保存中..." : "保存"}
            </button>
            {budgetError ? (
              <span className="text-xs font-medium text-danger" role="alert">
                {budgetError}
              </span>
            ) : null}
          </form>
        ) : null}

        <div className="mt-4 grid grid-cols-1 gap-3 sm:grid-cols-3">
          <div data-budget-kpi className="ol-metric-well p-3.5">
            <div className="text-[11px] text-muted-foreground">本月支出</div>
            <div className="mt-1 text-lg font-bold text-foreground">
              <RollingNumber
                value={stats?.total_expense ?? "0.00"}
                hidden={privacyHidden}
                animateOnMount
              />
            </div>
          </div>
          <div data-budget-kpi className="ol-metric-well p-3.5">
            <div className="text-[11px] text-muted-foreground">本月收入</div>
            <div
              className={`mt-1 text-lg font-bold ${
                isZeroAmount(stats?.total_income) ? "text-foreground" : "text-success"
              }`}
            >
              <RollingNumber
                value={stats?.total_income ?? "0.00"}
                hidden={privacyHidden}
                animateOnMount
              />
            </div>
          </div>
          <div data-budget-kpi className="ol-metric-well p-3.5">
            <div className="text-[11px] text-muted-foreground">本月结余</div>
            <div className="mt-1 text-lg font-bold text-foreground">
              <RollingNumber
                value={stats?.net_cashflow ?? "0.00"}
                hidden={privacyHidden}
                animateOnMount
                signed
              />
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
                    <span className={`tabular-nums ${over ? "font-semibold text-danger" : "text-muted-foreground"}`}>
                      已用 {formatMaskedMoney(b.spent_amount, privacyHidden)} /{" "}
                      {formatMaskedMoney(b.amount_limit, privacyHidden)} ({pct.toFixed(1)}%)
                    </span>
                  </div>
                  <div className="mt-1.5 h-2 w-full overflow-hidden rounded-full bg-surface-subtle">
                    <div
                      data-progress-fill
                      className="h-full rounded-full"
                      style={{
                        width: `${pct}%`,
                        backgroundColor: over ? "var(--danger)" : "var(--primary)",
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
        <div className="ol-surface-card p-5">
          <h3 className="text-[15px] font-bold text-foreground">分类支出占比</h3>
          {!stats?.by_category || stats.by_category.length === 0 ? (
            <div className="mt-3">
              <EmptyState
                icon={PieChart}
                title="本月暂无消费分类数据"
                description="记入支出流水后，将在此展示按一级分类聚合的消费结构。"
                compact
              />
            </div>
          ) : (
            <div className="mt-3 space-y-2.5">
              {stats.by_category.slice(0, 8).map((c) => {
                const pct = Math.min(100, Math.max(0, Number(c.ratio) * 100));
                return (
                  <div
                    key={c.category_id ?? c.category_name}
                    className="rounded-[var(--radius-sm)] p-1 text-xs transition-colors hover:bg-surface-subtle/50"
                    onMouseEnter={(e) =>
                      showTooltip(
                        {
                          title: c.category_name,
                          subtitle: `${c.tx_count} 笔支出`,
                          rows: [
                            {
                              label: "金额",
                              value: formatMaskedMoney(c.amount, privacyHidden),
                              color: "var(--primary)",
                              emphasis: true,
                            },
                            { label: "占比", value: `${pct.toFixed(1)}%` },
                          ],
                        },
                        e.clientX,
                        e.clientY,
                      )
                    }
                    onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="inline-flex min-w-0 items-center gap-1.5 font-medium text-foreground">
                        <CategoryIcon icon={c.icon} className="h-3.5 w-3.5 shrink-0 text-accent-ink" />
                        <span className="truncate">{c.category_name}</span>
                        <span className="shrink-0 font-normal text-muted-foreground">
                          ({c.tx_count} 笔)
                        </span>
                      </span>
                      <span className="shrink-0 text-muted-foreground tabular-nums">
                        {formatMaskedMoney(c.amount, privacyHidden)} ({pct.toFixed(1)}%)
                      </span>
                    </div>
                    <div className="mt-1 h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
                      <div data-progress-fill className="h-full rounded-full bg-primary" style={{ width: `${pct}%` }} />
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center justify-between gap-2">
            <h3 className="text-[15px] font-bold text-foreground">账户余额与信用卡欠款</h3>
            <Link href="/accounts" className="text-xs font-semibold text-accent-ink hover:underline">
              管理全部账户 →
            </Link>
          </div>
          {activeAccounts.length === 0 ? (
            <div className="mt-3">
              <EmptyState icon={Wallet} title="暂无活跃账户" compact />
            </div>
          ) : (
            <div className="mt-3 space-y-2">
              {cashAccounts.map((acc) => (
                <div
                  key={acc.id}
                  className="ol-metric-well flex items-center justify-between gap-2 px-3 py-2 text-xs"
                >
                  <span className="inline-flex items-center gap-1.5 font-medium text-foreground">
                    <Wallet className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
                    <span>{acc.name}</span>
                  </span>
                  <span className="font-semibold text-foreground tabular-nums">
                    {formatMaskedMoney(acc.current_balance, privacyHidden)} {acc.currency}
                  </span>
                </div>
              ))}
              {creditCards.map((cc) => {
                const isDebt = Number(cc.current_balance) < 0;
                return (
                  <div
                    key={cc.id}
                    className="ol-metric-well flex items-center justify-between gap-2 px-3 py-2 text-xs"
                  >
                    <span className="inline-flex items-center gap-1.5 font-medium text-foreground">
                      <CreditCard className="h-3.5 w-3.5 text-danger" aria-hidden="true" />
                      <span>{cc.name}</span>
                    </span>
                    <span
                      className={`font-semibold tabular-nums ${
                        isDebt ? "text-danger" : "text-foreground"
                      }`}
                    >
                      {isDebt
                        ? `待还 ${formatMaskedMoney(cc.current_balance.replace("-", ""), privacyHidden)}`
                        : formatMaskedMoney(cc.current_balance, privacyHidden)}{" "}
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

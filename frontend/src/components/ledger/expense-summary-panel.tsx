"use client";
// 月度总预算与分类预算管理面板：展示执行进度、日均可用额度并支持增删改。

import { useEffect, useMemo, useRef, useState } from "react";
import { PiggyBank, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { BudgetCategorySection } from "@/components/ledger/budget-category-section";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { MonthPicker } from "@/components/ui/date-picker";
import { EmptyState } from "@/components/ui/empty-state";
import { ApiError } from "@/lib/api/client";
import type { BudgetOut, DashboardExpensesResponse } from "@/lib/api/dashboard";
import { type CategoryTreeOut, deleteBudget, upsertBudget } from "@/lib/api/ledger";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatMaskedMoney } from "@/lib/format";
import { animateProgressBars } from "@/lib/motion";
import { useThemePrefs } from "@/lib/theme";

interface ExpenseSummaryPanelProps {
  month: string;
  onMonthChange: (nextMonth: string) => void;
  stats: DashboardExpensesResponse | null;
  categories: CategoryTreeOut[];
  onBudgetSaved: () => void;
}

// 使用 BigInt 做整数除法四舍五入，计算剩余日均可用金额避免浮点误差
function divScaledByInt(amountStr: string, divisor: number): string {
  const scaled = parseDecimalScaled(amountStr);
  if (scaled === null || scaled <= 0n || divisor <= 0) return "0.00";
  const d = BigInt(divisor);
  return formatScaledDecimal((scaled + d / 2n) / d, 2);
}

export function ExpenseSummaryPanel({
  month,
  onMonthChange,
  stats,
  categories,
  onBudgetSaved,
}: ExpenseSummaryPanelProps) {
  const { privacyHidden } = useThemePrefs();
  const sectionRef = useRef<HTMLElement | null>(null);

  const [editingTotal, setEditingTotal] = useState(false);
  const [totalInput, setTotalInput] = useState("");
  const [savingTotal, setSavingTotal] = useState(false);

  const [catFormOpen, setCatFormOpen] = useState(false);
  const [selectedCatId, setSelectedCatId] = useState("");
  const [catAmount, setCatAmount] = useState("");
  const [savingCat, setSavingCat] = useState(false);

  const [deletingBudget, setDeletingBudget] = useState<BudgetOut | null>(null);
  const [deleteBusy, setDeleteBusy] = useState(false);

  const budgets = useMemo(() => stats?.budgets ?? [], [stats]);
  // category_id 为 null 代表当月全局总预算，否则归属对应一级支出分类
  const totalBudget = useMemo(() => budgets.find((b) => b.category_id === null) ?? null, [budgets]);
  const categoryBudgets = useMemo(() => budgets.filter((b) => b.category_id !== null), [budgets]);
  const budgetedCatIds = useMemo(
    () => new Set(categoryBudgets.map((b) => b.category_id).filter(Boolean) as string[]),
    [categoryBudgets],
  );
  const expenseRoots = useMemo(() => categories.filter((c) => c.flow_type === "expense"), [categories]);
  const unbudgetedSpentCats = useMemo(
    () => (stats?.by_category ?? []).filter((c) => c.category_id && !budgetedCatIds.has(c.category_id)),
    [stats, budgetedCatIds],
  );

  useEffect(() => {
    animateProgressBars(sectionRef.current, "[data-progress-fill]");
  }, [budgets]);

  async function saveBudgetItem(categoryId: string | null, rawAmt: string): Promise<boolean> {
    const trimmed = rawAmt.trim();
    if (!/^\d+(\.\d{1,2})?$/.test(trimmed) || (parseDecimalScaled(trimmed) ?? 0n) <= 0n) {
      toast.error("请输入大于 0 的预算金额（最多两位小数）");
      return false;
    }
    try {
      await upsertBudget({
        year_month: month,
        category_id: categoryId,
        amount_limit: trimmed,
        currency: stats?.base_currency ?? "CNY",
      });
      toast.success(categoryId ? "分类预算已保存" : "本月总预算已保存");
      onBudgetSaved();
      return true;
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "保存预算失败");
      return false;
    }
  }

  async function handleSaveTotal(e: React.FormEvent) {
    e.preventDefault();
    setSavingTotal(true);
    const ok = await saveBudgetItem(null, totalInput);
    setSavingTotal(false);
    if (ok) {
      setEditingTotal(false);
      setTotalInput("");
    }
  }

  async function handleSaveCategory(e: React.FormEvent) {
    e.preventDefault();
    if (!selectedCatId) {
      toast.error("请先选择一个一级支出分类");
      return;
    }
    setSavingCat(true);
    const ok = await saveBudgetItem(selectedCatId, catAmount);
    setSavingCat(false);
    if (ok) {
      setCatFormOpen(false);
      setCatAmount("");
      setSelectedCatId("");
    }
  }

  async function confirmDeleteBudget() {
    if (!deletingBudget) return;
    setDeleteBusy(true);
    try {
      await deleteBudget(deletingBudget.id);
      toast.success(`已删除「${deletingBudget.category_name ?? "本月总预算"}」`);
      setDeletingBudget(null);
      onBudgetSaved();
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "删除预算失败");
      setDeletingBudget(null);
    } finally {
      setDeleteBusy(false);
    }
  }

  const remainingDays = stats?.remaining_days_in_month ?? 0;

  return (
    <section ref={sectionRef} className="space-y-4">
      <div className="ol-surface-card p-5">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-[15.5px] font-bold text-foreground">本月总预算</h2>
            <p className="mt-0.5 text-xs text-muted-foreground">
              剩余 {remainingDays} 天 · 超支自动标红预警，支持按一级分类递归统计子类支出
            </p>
          </div>
          <div className="flex items-center gap-2">
            <MonthPicker value={month} onChange={onMonthChange} ariaLabel="选择预算月份" />
            <button
              type="button"
              onClick={() => {
                setTotalInput(totalBudget?.amount_limit ?? "");
                setEditingTotal((v) => !v);
              }}
              className="ol-tool-btn"
            >
              <PiggyBank className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
              <span>{totalBudget ? "修改总预算" : "设总预算"}</span>
            </button>
          </div>
        </div>

        {editingTotal ? (
          <form onSubmit={handleSaveTotal} className="mt-3 flex flex-wrap items-center gap-2">
            <input
              type="text"
              inputMode="decimal"
              value={totalInput}
              onChange={(e) => setTotalInput(e.target.value)}
              placeholder="输入本月总预算，如 5000"
              className="ol-input h-9 w-52 px-3 text-xs tabular-nums"
            />
            <button type="submit" disabled={savingTotal} className="ol-tool-btn-primary h-9">
              {savingTotal ? "保存中..." : "保存"}
            </button>
            <button type="button" onClick={() => setEditingTotal(false)} className="ol-tool-btn h-9">
              取消
            </button>
          </form>
        ) : null}

        {totalBudget ? (() => {
          const pct = Math.max(0, Number(totalBudget.usage_ratio) * 100);
          const over = Number(totalBudget.usage_ratio) > 1;
          const remScaled = parseDecimalScaled(totalBudget.remaining_amount) ?? 0n;
          const dailyAvail = !over && remainingDays > 0 && remScaled > 0n
            ? divScaledByInt(totalBudget.remaining_amount, remainingDays)
            : "0.00";
          return (
            <div className="ol-metric-well mt-4 space-y-2 p-4 text-xs">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div className="flex items-center gap-2">
                  <span className="text-sm font-bold text-foreground">总预算执行</span>
                  {over ? <span className="ol-badge ol-badge-danger py-0 text-[10px]">已超支</span> : null}
                </div>
                <div className="flex items-center gap-2">
                  <span className={`font-semibold tabular-nums ${over ? "text-danger" : "text-foreground"}`}>
                    {formatMaskedMoney(totalBudget.spent_amount, privacyHidden)} / {formatMaskedMoney(totalBudget.amount_limit, privacyHidden)} {totalBudget.currency} ({pct.toFixed(1)}%)
                  </span>
                  <button
                    type="button"
                    aria-label="删除总预算"
                    onClick={() => setDeletingBudget(totalBudget)}
                    className="rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                  >
                    <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                  </button>
                </div>
              </div>
              <div className="h-2.5 w-full overflow-hidden rounded-full bg-surface">
                <div
                  data-progress-fill
                  className="h-full rounded-full"
                  style={{
                    width: `${Math.min(100, Math.max(pct > 0 ? 2 : 0, pct))}%`,
                    backgroundColor: over ? "var(--danger)" : "var(--primary)",
                  }}
                />
              </div>
              <div className="flex flex-wrap justify-between gap-2 text-[11.5px] text-muted-foreground tabular-nums">
                <span>
                  {over
                    ? `超支 ${formatMaskedMoney(totalBudget.remaining_amount.replace("-", ""), privacyHidden)} ${totalBudget.currency}`
                    : `剩余可用 ${formatMaskedMoney(totalBudget.remaining_amount, privacyHidden)} ${totalBudget.currency}`}
                </span>
                {!over && remainingDays > 0 ? (
                  <span>
                    剩余 {remainingDays} 天 · 日均可用{" "}
                    <strong className="text-foreground">{formatMaskedMoney(dailyAvail, privacyHidden)}</strong>{" "}
                    {totalBudget.currency}
                  </span>
                ) : null}
              </div>
            </div>
          );
        })() : (
          <div className="mt-4">
            <EmptyState
              icon={PiggyBank}
              title="本月尚未设置总预算"
              description="点击上方「设总预算」即可实时跟踪本月剩余额度与日均可用金额。"
              compact
            />
          </div>
        )}
      </div>

      <BudgetCategorySection
        baseCurrency={stats?.base_currency ?? "CNY"}
        expenseRoots={expenseRoots}
        categoryBudgets={categoryBudgets}
        unbudgetedSpentCats={unbudgetedSpentCats}
        privacyHidden={privacyHidden}
        catFormOpen={catFormOpen}
        selectedCatId={selectedCatId}
        catAmount={catAmount}
        savingCat={savingCat}
        onSelectCatId={setSelectedCatId}
        onCatAmountChange={setCatAmount}
        onOpenEditor={(catId, limit = "") => {
          setSelectedCatId(catId);
          setCatAmount(limit);
          setCatFormOpen(true);
        }}
        onCloseEditor={() => setCatFormOpen(false)}
        onSaveCategory={handleSaveCategory}
        onDeleteBudget={setDeletingBudget}
      />

      <ConfirmDialog
        open={Boolean(deletingBudget)}
        title="确认删除该预算？"
        description={
          deletingBudget
            ? `删除「${deletingBudget.category_name ?? "本月总预算"}」（${deletingBudget.year_month}）后将不再跟踪其进度预警，历史流水不受影响。`
            : ""
        }
        confirmLabel="确认删除"
        variant="danger"
        busy={deleteBusy}
        onCancel={() => !deleteBusy && setDeletingBudget(null)}
        onConfirm={() => void confirmDeleteBudget()}
      />
    </section>
  );
}

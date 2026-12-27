"use client";
// 一级分类预算配置与未设预算高消费分类推荐区，支持按支出大类递归汇总子类流水。

import { useRef } from "react";
import { Pencil, PiggyBank, Plus, Trash2 } from "lucide-react";
import { CategoryIcon } from "@/components/ui/category-icon";
import { EmptyState } from "@/components/ui/empty-state";
import { UiSelect, type UiSelectOption } from "@/components/ui/ui-select";
import type { BudgetOut, CategoryExpenseItem } from "@/lib/api/dashboard";
import type { CategoryTreeOut } from "@/lib/api/ledger";
import { formatMaskedMoney } from "@/lib/format";

interface BudgetCategorySectionProps {
  baseCurrency: string;
  expenseRoots: CategoryTreeOut[];
  categoryBudgets: BudgetOut[];
  unbudgetedSpentCats: CategoryExpenseItem[];
  privacyHidden: boolean;
  catFormOpen: boolean;
  selectedCatId: string;
  catAmount: string;
  savingCat: boolean;
  onSelectCatId: (v: string) => void;
  onCatAmountChange: (v: string) => void;
  onOpenEditor: (catId: string, existingLimit?: string) => void;
  onCloseEditor: () => void;
  onSaveCategory: (e: React.FormEvent) => void;
  onDeleteBudget: (b: BudgetOut) => void;
}

export function BudgetCategorySection({
  baseCurrency,
  expenseRoots,
  categoryBudgets,
  unbudgetedSpentCats,
  privacyHidden,
  catFormOpen,
  selectedCatId,
  catAmount,
  savingCat,
  onSelectCatId,
  onCatAmountChange,
  onOpenEditor,
  onCloseEditor,
  onSaveCategory,
  onDeleteBudget,
}: BudgetCategorySectionProps) {
  const catAmountRef = useRef<HTMLInputElement | null>(null);
  const catMetaMap = new Map(expenseRoots.map((c) => [c.id, c]));
  const catSelectOptions: UiSelectOption[] = expenseRoots.map((c) => ({ value: c.id, label: c.name }));

  function handleOpen(catId: string, existingLimit = "") {
    onOpenEditor(catId, existingLimit);
    // 等行内编辑表单挂载后再聚焦金额框
    window.setTimeout(() => catAmountRef.current?.focus(), 60);
  }

  return (
    <div className="grid grid-cols-1 gap-4 lg:grid-cols-12">
      <div className="ol-surface-card space-y-3 p-5 lg:col-span-7">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h3 className="text-[15px] font-bold text-foreground">一级分类预算</h3>
            <p className="text-xs text-muted-foreground">
              按大类控制开销，自动包含其下所有二级子分类流水
            </p>
          </div>
          <button
            type="button"
            onClick={() => handleOpen(selectedCatId || expenseRoots[0]?.id || "", "")}
            className="ol-tool-btn-primary h-8 px-3 text-xs"
          >
            <Plus className="h-3.5 w-3.5" aria-hidden="true" />
            <span>新增分类预算</span>
          </button>
        </div>

        {catFormOpen ? (
          <form onSubmit={onSaveCategory} className="ol-metric-well flex flex-wrap items-end gap-2 p-3">
            <div className="min-w-[140px] flex-1">
              <label className="mb-1 block text-[11px] text-muted-foreground">支出大类</label>
              <UiSelect
                ariaLabel="选择预算分类"
                value={selectedCatId}
                onValueChange={onSelectCatId}
                options={catSelectOptions}
              />
            </div>
            <div className="w-36">
              <label className="mb-1 block text-[11px] text-muted-foreground">
                预算金额 ({baseCurrency})
              </label>
              <input
                ref={catAmountRef}
                type="text"
                inputMode="decimal"
                value={catAmount}
                onChange={(e) => onCatAmountChange(e.target.value)}
                placeholder="如 1500"
                className="ol-input h-9 w-full px-3 text-xs tabular-nums"
              />
            </div>
            <button type="submit" disabled={savingCat} className="ol-tool-btn-primary h-9 px-3 text-xs">
              {savingCat ? "保存..." : "保存"}
            </button>
            <button type="button" onClick={onCloseEditor} className="ol-tool-btn h-9 px-3 text-xs">
              取消
            </button>
          </form>
        ) : null}

        {categoryBudgets.length === 0 ? (
          <EmptyState
            icon={PiggyBank}
            title="尚未配置分类预算"
            description="可点击右上角「新增分类预算」或从右侧高消费分类一键添加。"
            compact
          />
        ) : (
          <div className="space-y-2.5">
            {categoryBudgets.map((b) => {
              const pct = Math.max(0, Number(b.usage_ratio) * 100);
              const over = Number(b.usage_ratio) > 1;
              const catMeta = b.category_id ? catMetaMap.get(b.category_id) : null;
              return (
                <div key={b.id} className="ol-metric-well space-y-1.5 p-3 text-xs">
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <span className="inline-flex min-w-0 items-center gap-1.5 font-semibold text-foreground">
                      <CategoryIcon icon={catMeta?.icon} className="h-3.5 w-3.5 shrink-0 text-accent-ink" />
                      <span className="truncate">{b.category_name ?? "已删分类"}</span>
                      {over ? <span className="ol-badge ol-badge-danger py-0 text-[10px]">超支</span> : null}
                    </span>
                    <div className="flex items-center gap-1.5">
                      <span className={`tabular-nums ${over ? "font-semibold text-danger" : "text-muted-foreground"}`}>
                        {formatMaskedMoney(b.spent_amount, privacyHidden)} / {formatMaskedMoney(b.amount_limit, privacyHidden)} ({pct.toFixed(0)}%)
                      </span>
                      {b.category_id ? (
                        <button
                          type="button"
                          aria-label={`编辑 ${b.category_name ?? "分类"} 预算`}
                          onClick={() => handleOpen(b.category_id!, b.amount_limit)}
                          className="rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-surface hover:text-foreground"
                        >
                          <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                        </button>
                      ) : null}
                      <button
                        type="button"
                        aria-label={`删除 ${b.category_name ?? "分类"} 预算`}
                        onClick={() => onDeleteBudget(b)}
                        className="rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                      >
                        <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                      </button>
                    </div>
                  </div>
                  <div className="h-1.5 w-full overflow-hidden rounded-full bg-surface">
                    <div
                      data-progress-fill
                      className="h-full rounded-full"
                      style={{
                        width: `${Math.min(100, Math.max(pct > 0 ? 2 : 0, pct))}%`,
                        backgroundColor: over ? "var(--danger)" : "var(--primary)",
                      }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      <div className="ol-surface-card space-y-3 p-5 lg:col-span-5">
        <div>
          <h3 className="text-[15px] font-bold text-foreground">未设预算的高消费分类</h3>
          <p className="text-xs text-muted-foreground">点击右侧按钮可一键为本月消费较多的分类设定上限</p>
        </div>
        {unbudgetedSpentCats.length === 0 ? (
          <EmptyState icon={PiggyBank} title="暂无待设预算的消费分类" compact />
        ) : (
          <div className="space-y-2">
            {unbudgetedSpentCats.map((c) => {
              const pct = Math.min(100, Math.max(0, Number(c.ratio) * 100));
              return (
                <div
                  key={c.category_id ?? c.category_name}
                  className="ol-metric-well flex items-center justify-between gap-2 px-3 py-2.5 text-xs"
                >
                  <div className="min-w-0">
                    <div className="flex items-center gap-1.5 font-medium text-foreground">
                      <CategoryIcon icon={c.icon} className="h-3.5 w-3.5 shrink-0 text-accent-ink" />
                      <span className="truncate">{c.category_name}</span>
                      <span className="text-[11px] text-muted-foreground">({c.tx_count} 笔)</span>
                    </div>
                    <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                      本月已花 {formatMaskedMoney(c.amount, privacyHidden)} ({pct.toFixed(1)}%)
                    </div>
                  </div>
                  {c.category_id ? (
                    <button
                      type="button"
                      onClick={() => handleOpen(c.category_id!, "")}
                      className="ol-tool-btn h-7 shrink-0 px-2.5 text-[11px] text-accent-ink"
                    >
                      <Plus className="h-3 w-3" aria-hidden="true" />
                      <span>设预算</span>
                    </button>
                  ) : null}
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}

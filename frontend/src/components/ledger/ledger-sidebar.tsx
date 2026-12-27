"use client";
// 记账页桌面端 8:4 伴随侧栏：集成高频快捷记账、当月预算仪表盘、分类 Top 5 筛选及到期周期提醒。

import { useEffect, useMemo, useRef } from "react";
import { CalendarClock, PieChart, PiggyBank, Plus, Sparkles } from "lucide-react";
import { openQuickEntryModal } from "@/components/layout/app-shell";
import { CategoryIcon } from "@/components/ui/category-icon";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import type { DashboardExpensesResponse } from "@/lib/api/dashboard";
import type { CategoryTreeOut, RecurringRuleOut } from "@/lib/api/ledger";
import { formatMaskedMoney, isZeroAmount } from "@/lib/format";
import { animateProgressBars } from "@/lib/motion";

interface LedgerSidebarProps {
  stats: DashboardExpensesResponse | null;
  categories: CategoryTreeOut[];
  recurringRules: RecurringRuleOut[];
  activeCategoryId: string;
  privacyHidden: boolean;
  onSelectCategory: (categoryId: string) => void;
  onSwitchTab: (tab: "timeline" | "budgets" | "recurring") => void;
}

function daysUntilLabel(iso: string): string {
  const now = new Date();
  const target = new Date(iso);
  if (Number.isNaN(target.getTime())) return "";
  const startToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  const startTarget = new Date(target.getFullYear(), target.getMonth(), target.getDate()).getTime();
  const diffDays = Math.round((startTarget - startToday) / 86_400_000);
  if (diffDays <= 0) return "今天";
  if (diffDays === 1) return "明天";
  return `${diffDays} 天后`;
}

export function LedgerSidebar({
  stats,
  categories,
  recurringRules,
  activeCategoryId,
  privacyHidden,
  onSelectCategory,
  onSwitchTab,
}: LedgerSidebarProps) {
  const wrapRef = useRef<HTMLElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const frequentCats = useMemo(() => {
    const expRoots = categories.filter((c) => c.flow_type === "expense");
    return [...expRoots].sort((a, b) => (b.tx_count ?? 0) - (a.tx_count ?? 0)).slice(0, 8);
  }, [categories]);

  const upcomingRules = useMemo(
    () =>
      recurringRules
        .filter((r) => r.is_active)
        .sort((a, b) => new Date(a.next_run_at).getTime() - new Date(b.next_run_at).getTime())
        .slice(0, 3),
    [recurringRules],
  );

  const topCategories = useMemo(() => (stats?.by_category ?? []).slice(0, 5), [stats]);
  const budgets = useMemo(() => {
    const list = stats?.budgets ?? [];
    const total = list.filter((b) => b.category_id === null);
    const catOnes = list.filter((b) => b.category_id !== null).slice(0, 4);
    return [...total, ...catOnes];
  }, [stats]);

  useEffect(() => {
    animateProgressBars(wrapRef.current, "[data-progress-fill]");
  }, [budgets, topCategories]);

  return (
    <aside ref={wrapRef} className="flex h-full flex-col gap-4" onMouseLeave={hideTooltip}>
      {/* 高频快捷记一笔（2×4 网格） */}
      <section className="ol-surface-card p-4">
        <div className="mb-3 flex items-center justify-between gap-2">
          <div className="flex items-center gap-1.5">
            <Sparkles className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
            <h3 className="text-[13.5px] font-bold text-foreground">快捷记一笔</h3>
          </div>
          <span className="font-mono text-[10px] text-muted-foreground">按 N</span>
        </div>
        {frequentCats.length === 0 ? (
          <p className="text-xs text-muted-foreground">暂无分类，点击右上角「记一笔」录入。</p>
        ) : (
          <div className="grid grid-cols-2 gap-2">
            {frequentCats.map((cat) => (
              <button
                key={cat.id}
                type="button"
                onClick={() => openQuickEntryModal({ mode: "ledger", categoryId: cat.id })}
                className="flex items-center justify-between gap-1.5 rounded-[var(--radius-sm)] border border-border bg-surface-subtle/75 px-2.5 py-2 text-xs font-medium text-foreground transition-colors hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink"
              >
                <span className="flex min-w-0 items-center gap-1.5">
                  <CategoryIcon icon={cat.icon} className="h-3.5 w-3.5 shrink-0 text-accent-ink" />
                  <span className="truncate">{cat.name}</span>
                </span>
                <Plus className="h-3 w-3 shrink-0 opacity-50" aria-hidden="true" />
              </button>
            ))}
          </div>
        )}
      </section>

      {/* 当月预算仪表盘 */}
      <section className="ol-surface-card p-4">
        <div className="mb-3 flex items-center justify-between gap-2">
          <div className="flex items-center gap-1.5">
            <PiggyBank className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
            <h3 className="text-[13.5px] font-bold text-foreground">当月预算执行</h3>
          </div>
          <button
            type="button"
            onClick={() => onSwitchTab("budgets")}
            className="text-[11.5px] font-semibold text-accent-ink hover:underline"
          >
            管理 →
          </button>
        </div>
        {budgets.length === 0 ? (
          <button
            type="button"
            onClick={() => onSwitchTab("budgets")}
            className="ol-metric-well w-full px-3 py-3 text-center text-xs text-muted-foreground transition-colors hover:border-accent-border hover:text-accent-ink"
          >
            尚未设置预算，点击添加总预算或分类预算
          </button>
        ) : (
          <div className="space-y-3">
            {budgets.map((b) => {
              const pct = Math.max(0, Number(b.usage_ratio) * 100);
              const over = Number(b.usage_ratio) > 1;
              return (
                <div
                  key={b.id}
                  className="text-xs"
                  onMouseEnter={(e) =>
                    showTooltip(
                      {
                        title: b.category_name ?? "本月总预算",
                        rows: [
                          {
                            label: "已使用",
                            value: `${formatMaskedMoney(b.spent_amount, privacyHidden)} ${b.currency}`,
                            color: over ? "var(--danger)" : "var(--primary)",
                            emphasis: true,
                          },
                          {
                            label: "预算上限",
                            value: `${formatMaskedMoney(b.amount_limit, privacyHidden)} ${b.currency}`,
                          },
                        ],
                      },
                      e.clientX,
                      e.clientY,
                    )
                  }
                  onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="truncate font-medium text-foreground">
                      {b.category_name ?? "本月总预算"}
                    </span>
                    <span className={`shrink-0 text-[11px] tabular-nums ${over ? "font-semibold text-danger" : "text-muted-foreground"}`}>
                      {pct.toFixed(0)}%
                    </span>
                  </div>
                  <div className="mt-1 h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
                    <div
                      data-progress-fill
                      className="h-full rounded-full"
                      style={{
                        width: `${Math.min(100, Math.max(pct > 0 ? 2 : 0, pct))}%`,
                        backgroundColor: over ? "var(--danger)" : "var(--primary)",
                      }}
                    />
                  </div>
                  <div className="mt-1 flex justify-between text-[10.5px] text-muted-foreground tabular-nums">
                    <span>{formatMaskedMoney(b.spent_amount, privacyHidden)}</span>
                    <span>/ {formatMaskedMoney(b.amount_limit, privacyHidden)}</span>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* 本月分类支出 Top 5（点击直接联动筛选） */}
      <section className="ol-surface-card p-4">
        <div className="mb-3 flex items-center justify-between gap-2">
          <div className="flex items-center gap-1.5">
            <PieChart className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
            <h3 className="text-[13.5px] font-bold text-foreground">分类支出 Top 5</h3>
          </div>
          {activeCategoryId ? (
            <button
              type="button"
              onClick={() => onSelectCategory("")}
              className="text-[11px] font-medium text-muted-foreground hover:text-foreground"
            >
              取消筛选
            </button>
          ) : (
            <span className="text-[10.5px] text-muted-foreground">点击筛选</span>
          )}
        </div>
        {topCategories.length === 0 ? (
          <p className="py-2 text-center text-xs text-muted-foreground">当月暂无消费分类分布</p>
        ) : (
          <div className="space-y-2">
            {topCategories.map((c) => {
              const pct = Math.min(100, Math.max(0, Number(c.ratio) * 100));
              const isActive = Boolean(c.category_id && activeCategoryId === c.category_id);
              return (
                <button
                  key={c.category_id ?? c.category_name}
                  type="button"
                  disabled={!c.category_id}
                  onClick={() => {
                    if (!c.category_id) return;
                    onSelectCategory(isActive ? "" : c.category_id);
                  }}
                  className={`w-full rounded-[var(--radius-sm)] border px-2.5 py-2 text-left text-xs transition-colors ${
                    isActive
                      ? "border-accent-border bg-accent-soft"
                      : "border-transparent hover:border-border hover:bg-surface-subtle/60"
                  }`}
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="inline-flex min-w-0 items-center gap-1.5 font-medium text-foreground">
                      <CategoryIcon icon={c.icon} className="h-3.5 w-3.5 shrink-0 text-accent-ink" />
                      <span className="truncate">{c.category_name}</span>
                    </span>
                    <span className="shrink-0 text-[11px] text-muted-foreground tabular-nums">
                      {formatMaskedMoney(c.amount, privacyHidden)} ({pct.toFixed(0)}%)
                    </span>
                  </div>
                  <div className="mt-1 h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
                    <div
                      data-progress-fill
                      className="h-full rounded-full bg-primary"
                      style={{ width: `${Math.max(2, pct)}%` }}
                    />
                  </div>
                </button>
              );
            })}
          </div>
        )}
      </section>

      {/* 即将到期周期账单 */}
      <section className="ol-surface-card flex-1 p-4">
        <div className="mb-3 flex items-center justify-between gap-2">
          <div className="flex items-center gap-1.5">
            <CalendarClock className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
            <h3 className="text-[13.5px] font-bold text-foreground">即将到期周期账单</h3>
          </div>
          <button
            type="button"
            onClick={() => onSwitchTab("recurring")}
            className="text-[11.5px] font-semibold text-accent-ink hover:underline"
          >
            全部 →
          </button>
        </div>
        {upcomingRules.length === 0 ? (
          <p className="py-2 text-center text-xs text-muted-foreground">暂无启用中的周期规则</p>
        ) : (
          <div className="space-y-2">
            {upcomingRules.map((r) => {
              const isInc = r.tx_type === "income";
              const isTransfer = r.tx_type === "transfer";
              const dueLabel = daysUntilLabel(r.next_run_at);
              return (
                <div
                  key={r.id}
                  className="ol-metric-well flex items-center justify-between gap-2 px-3 py-2 text-xs"
                >
                  <div className="min-w-0">
                    <div className="truncate font-medium text-foreground">{r.name}</div>
                    <div className="mt-0.5 flex items-center gap-1.5 text-[10.5px] text-muted-foreground">
                      <span className={dueLabel === "今天" || dueLabel === "明天" ? "ol-badge ol-badge-warn py-0 text-[10px]" : ""}>
                        {dueLabel}
                      </span>
                    </div>
                  </div>
                  <span
                    className={`shrink-0 font-semibold tabular-nums ${
                      isInc && !isZeroAmount(r.amount)
                        ? "text-income"
                        : isTransfer
                          ? "text-accent-ink"
                          : "text-foreground"
                    }`}
                  >
                    {isInc ? "+" : isTransfer ? "" : "-"}
                    {formatMaskedMoney(r.amount, privacyHidden)}
                  </span>
                </div>
              );
            })}
          </div>
        )}
      </section>
    </aside>
  );
}

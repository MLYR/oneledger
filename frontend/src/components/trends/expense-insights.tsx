"use client";
// 收支分析洞察组件集：包含预算执行与日均可用额度、消费习惯画像及大额消费 Top 10。

import Link from "next/link";
import { useEffect, useRef } from "react";
import { Flame, PiggyBank, Sparkles } from "lucide-react";
import { CategoryIcon } from "@/components/ui/category-icon";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import type {
  BudgetOut,
  ExpenseHabitInsights,
  RecentTxItem,
} from "@/lib/api/dashboard";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatLocalDate, formatMaskedMoney } from "@/lib/format";
import { animateProgressBars } from "@/lib/motion";

// 基于 BigInt 定点缩放与半步四舍五入计算日均可用额度，避免 JS 浮点除法误差。
function divScaledByInt(amountStr: string, divisor: number): string {
  const scaled = parseDecimalScaled(amountStr);
  if (scaled === null || scaled <= 0n || divisor <= 0) return "0.00";
  const d = BigInt(divisor);
  const daily = (scaled + d / 2n) / d;
  return formatScaledDecimal(daily, 2);
}

export function ExpenseBudgetCard({
  budgets,
  remainingDaysInMonth,
  privacyHidden,
}: {
  budgets: BudgetOut[];
  remainingDaysInMonth: number;
  privacyHidden: boolean;
}) {
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  useEffect(() => {
    animateProgressBars(wrapRef.current, "[data-progress-fill]");
  }, [budgets]);

  return (
    <div ref={wrapRef} className="ol-surface-card flex h-full flex-col p-5" onMouseLeave={hideTooltip}>
      <div className="flex items-center justify-between gap-2">
        <div>
          <h2 className="text-[15.5px] font-bold text-foreground">预算执行与日均可用额度</h2>
          <p className="text-[11.5px] text-muted-foreground">
            本月剩余 {remainingDaysInMonth} 天 · 超支自动标红预警
          </p>
        </div>
        <Link href="/ledger" className="text-xs font-semibold text-accent-ink hover:underline">
          调整预算 →
        </Link>
      </div>

      {budgets.length === 0 ? (
        <div className="mt-4">
          <EmptyState
            icon={PiggyBank}
            title="本月尚未设置消费预算"
            description="在「记账 → 月度预算」设置总预算或分类预算，即可实时测算日均可用额度。"
            compact
          />
        </div>
      ) : (
        <div className="mt-4 space-y-3">
          {budgets.map((b) => {
            const ratio = Number(b.usage_ratio) * 100;
            // 超支态切换为 --danger 语义预警色，并隐藏剩余天数日均可用额度。
            const over = Number(b.usage_ratio) > 1;
            const remainingScaled = parseDecimalScaled(b.remaining_amount) ?? 0n;
            const dailyAvail =
              remainingDaysInMonth > 0 && remainingScaled > 0n
                ? divScaledByInt(b.remaining_amount, remainingDaysInMonth)
                : "0.00";
            return (
              <div
                key={b.id}
                className="rounded-[var(--radius-sm)] p-2 text-xs transition-colors hover:bg-surface-subtle/50"
                onMouseEnter={(e) =>
                  showTooltip(
                    {
                      title: b.category_name ?? "本月总预算",
                      subtitle: b.year_month,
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
                        {
                          label: over ? "已超支" : "剩余可用",
                          value: `${formatMaskedMoney(
                            b.remaining_amount.replace("-", ""),
                            privacyHidden,
                          )} ${b.currency}`,
                        },
                        ...(!over && remainingDaysInMonth > 0
                          ? [
                              {
                                label: `剩余${remainingDaysInMonth}天日均`,
                                value: `${formatMaskedMoney(dailyAvail, privacyHidden)} ${b.currency}`,
                              },
                            ]
                          : []),
                      ],
                    },
                    e.clientX,
                    e.clientY,
                  )
                }
                onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
              >
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="font-semibold text-foreground">
                    {b.category_name ?? "本月总预算"}
                    {over ? (
                      <span className="ol-badge ol-badge-danger ml-2 px-1.5 py-0 text-[10px]">
                        已超支
                      </span>
                    ) : null}
                  </span>
                  <span
                    className={`tabular-nums ${over ? "font-semibold text-danger" : "text-muted-foreground"}`}
                  >
                    {formatMaskedMoney(b.spent_amount, privacyHidden)} /{" "}
                    {formatMaskedMoney(b.amount_limit, privacyHidden)} ({ratio.toFixed(1)}%)
                  </span>
                </div>
                <div className="mt-1.5 h-2 w-full overflow-hidden rounded-full bg-surface-subtle">
                  <div
                    data-progress-fill
                    className="h-full rounded-full"
                    style={{
                      width: `${Math.min(100, Math.max(2, ratio))}%`,
                      backgroundColor: over ? "var(--danger)" : "var(--primary)",
                    }}
                  />
                </div>
                <div className="mt-1 flex items-center justify-between text-[11px] text-muted-foreground tabular-nums">
                  <span>
                    {over
                      ? `超预算 ${formatMaskedMoney(b.remaining_amount.replace("-", ""), privacyHidden)}`
                      : `剩余 ${formatMaskedMoney(b.remaining_amount, privacyHidden)}`}
                  </span>
                  {!over && remainingDaysInMonth > 0 ? (
                    <span>
                      日均可用{" "}
                      <strong className="text-foreground">
                        {formatMaskedMoney(dailyAvail, privacyHidden)}
                      </strong>{" "}
                      {b.currency}
                    </span>
                  ) : null}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}

export function ExpenseHabitsCard({
  habits,
  baseCurrency,
  privacyHidden,
}: {
  habits?: ExpenseHabitInsights;
  baseCurrency: string;
  privacyHidden: boolean;
}) {
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  useEffect(() => {
    animateProgressBars(wrapRef.current, "[data-progress-fill]");
  }, [habits]);

  // 对比工作日与周末日均消费，并展示零消费天数、笔均支出及最高频分类画像。
  const weekdayAvg = Number(habits?.weekday_avg_expense ?? 0);
  const weekendAvg = Number(habits?.weekend_avg_expense ?? 0);
  const habitMax = Math.max(weekdayAvg, weekendAvg, 1);

  return (
    <div ref={wrapRef} className="ol-surface-card flex h-full flex-col justify-between p-5" onMouseLeave={hideTooltip}>
      <div>
        <div className="flex items-center justify-between gap-2">
          <div>
            <h2 className="text-[15.5px] font-bold text-foreground">消费习惯画像</h2>
            <p className="text-[11.5px] text-muted-foreground">
              工作日与周末日均对比 · 消费频次特征
            </p>
          </div>
          <span className="ol-icon-badge ol-icon-badge-teal h-7 w-7" aria-hidden="true">
            <Sparkles className="h-3.5 w-3.5" />
          </span>
        </div>

        <div className="mt-4 space-y-3">
          {[
            {
              label: `工作日日均 (${habits?.weekday_days ?? 0} 天)`,
              value: habits?.weekday_avg_expense ?? "0.00",
              num: weekdayAvg,
              color: "var(--chart-1)",
            },
            {
              label: `周末日均 (${habits?.weekend_days ?? 0} 天)`,
              value: habits?.weekend_avg_expense ?? "0.00",
              num: weekendAvg,
              color: "var(--chart-2)",
            },
          ].map((row) => {
            const pct = Math.min(100, Math.max(4, (row.num / habitMax) * 100));
            return (
              <div
                key={row.label}
                className="rounded-[var(--radius-sm)] p-1.5 text-xs hover:bg-surface-subtle/50"
                onMouseEnter={(e) =>
                  showTooltip(
                    {
                      title: row.label,
                      rows: [
                        {
                          label: "日均消费",
                          value: `${formatMaskedMoney(row.value, privacyHidden)} ${baseCurrency}`,
                          color: row.color,
                          emphasis: true,
                        },
                      ],
                    },
                    e.clientX,
                    e.clientY,
                  )
                }
                onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
              >
                <div className="flex items-center justify-between">
                  <span className="text-muted-foreground">{row.label}</span>
                  <span className="font-semibold text-foreground tabular-nums">
                    {formatMaskedMoney(row.value, privacyHidden)} {baseCurrency}
                  </span>
                </div>
                <div className="mt-1.5 h-2 w-full overflow-hidden rounded-full bg-surface-subtle">
                  <div
                    data-progress-fill
                    className="h-full rounded-full"
                    style={{ width: `${pct}%`, backgroundColor: row.color }}
                  />
                </div>
              </div>
            );
          })}
        </div>
      </div>

      <div className="mt-4 grid grid-cols-3 divide-x divide-border rounded-[var(--radius)] border border-border bg-surface-subtle/40 text-center">
        <div className="px-2 py-2.5">
          <div className="text-[11px] text-muted-foreground">零消费天数</div>
          <div className="mt-0.5 text-sm font-bold text-income tabular-nums">
            {habits?.zero_expense_days ?? 0} 天
          </div>
        </div>
        <div className="px-2 py-2.5">
          <div className="text-[11px] text-muted-foreground">笔均支出</div>
          <div className="mt-0.5 text-sm font-bold text-foreground tabular-nums">
            {formatMaskedMoney(habits?.avg_per_tx ?? "0.00", privacyHidden)}
          </div>
        </div>
        <div className="px-2 py-2.5">
          <div className="text-[11px] text-muted-foreground">最高频分类</div>
          <div className="mt-0.5 truncate text-xs font-bold text-accent-ink">
            {habits?.top_frequency_category
              ? `${habits.top_frequency_category} (${habits.top_frequency_count})`
              : "--"}
          </div>
        </div>
      </div>
    </div>
  );
}

export function ExpenseTopExpensesCard({
  topExpenses,
  baseCurrency,
  privacyHidden,
}: {
  topExpenses: RecentTxItem[];
  baseCurrency: string;
  privacyHidden: boolean;
}) {
  return (
    <div className="ol-surface-card flex h-full flex-col p-5">
      <div className="flex items-center justify-between gap-2">
        <h2 className="text-[15.5px] font-bold text-foreground">大额消费 Top 10</h2>
        <span className="ol-icon-badge ol-icon-badge-warn h-7 w-7" aria-hidden="true">
          <Flame className="h-3.5 w-3.5" />
        </span>
      </div>

      {topExpenses.length === 0 ? (
        <div className="mt-4">
          <EmptyState icon={Flame} title="该区间暂无消费支出排行" compact />
        </div>
      ) : (
        <div className="mt-3 max-h-[300px] divide-y divide-border overflow-y-auto pr-1">
          {topExpenses.map((tx, idx) => (
            <div
              key={tx.id}
              className="flex items-center justify-between gap-3 py-2.5 text-xs transition-colors hover:bg-surface-subtle/40"
            >
              <div className="flex min-w-0 items-center gap-2.5">
                <span
                  className={`grid h-5 w-5 shrink-0 place-items-center rounded-full text-[11px] font-bold tabular-nums ${
                    idx < 3
                      ? "bg-primary text-primary-foreground"
                      : "bg-surface-subtle text-muted-foreground"
                  }`}
                >
                  {idx + 1}
                </span>
                <span className="grid h-7 w-7 shrink-0 place-items-center rounded-[var(--radius-sm)] border border-border bg-surface-subtle text-accent-ink">
                  <CategoryIcon icon={tx.category_icon} className="h-3.5 w-3.5" />
                </span>
                <div className="min-w-0">
                  <div className="truncate font-semibold text-foreground">
                    {tx.note || tx.category_name || "日常支出"}
                  </div>
                  <div className="mt-0.5 truncate text-[11px] text-muted-foreground tabular-nums">
                    {tx.category_name ?? "未分类"} · {tx.account_name} · {formatLocalDate(tx.occurred_at)}
                  </div>
                </div>
              </div>
              <div className="shrink-0 text-right">
                {/* 主显折算主币种后的金额，外币交易附带原币金额供核对 */}
                <div className="font-bold text-foreground tabular-nums">
                  -{formatMaskedMoney(tx.amount_base, privacyHidden)} {baseCurrency}
                </div>
                {tx.currency !== baseCurrency ? (
                  <div className="text-[11px] text-muted-foreground tabular-nums">
                    原币 {formatMaskedMoney(tx.amount, privacyHidden)} {tx.currency}
                  </div>
                ) : null}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

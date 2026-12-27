"use client";
// 记账页顶部四宫格脉搏指标卡：汇总当月支出/收入、预算剩余及剩余日均可用额度。

import { useEffect, useMemo, useRef } from "react";
import { CalendarCheck2, PiggyBank, ReceiptText, Wallet } from "lucide-react";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import type { DashboardExpensesResponse } from "@/lib/api/dashboard";
import { divRatioPct, formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatMaskedMoney, isZeroAmount } from "@/lib/format";
import { animateProgressBars, useGsapStagger } from "@/lib/motion";

interface LedgerPulseStripProps {
  monthLabel: string;
  stats: DashboardExpensesResponse | null;
  privacyHidden: boolean;
  onManageBudget: () => void;
}

// 使用 BigInt 定点四舍五入，确保日均可用预算无 JS 浮点偏差
function divScaledByInt(amountStr: string, divisor: number): string {
  const scaled = parseDecimalScaled(amountStr);
  if (scaled === null || scaled <= 0n || divisor <= 0) return "0.00";
  const d = BigInt(divisor);
  return formatScaledDecimal((scaled + d / 2n) / d, 2);
}

export function LedgerPulseStrip({
  monthLabel,
  stats,
  privacyHidden,
  onManageBudget,
}: LedgerPulseStripProps) {
  const ref = useRef<HTMLElement | null>(null);

  useGsapStagger(ref, "[data-ledger-kpi]", [Boolean(stats)], {
    y: 12,
    duration: 0.4,
    stagger: 0.045,
  });

  const budgetInfo = useMemo(() => {
    const budgets = stats?.budgets ?? [];
    if (budgets.length === 0) return null;
    const totalBudget = budgets.find((b) => b.category_id === null);
    let limitScaled = 0n;
    let spentScaled = 0n;
    if (totalBudget) {
      limitScaled = parseDecimalScaled(totalBudget.amount_limit) ?? 0n;
      spentScaled = parseDecimalScaled(totalBudget.spent_amount) ?? 0n;
    } else {
      // 未设全局总预算时退化为各分类预算上限之和，支出按当月主币种总支出口径衡量
      for (const b of budgets) {
        limitScaled += parseDecimalScaled(b.amount_limit) ?? 0n;
      }
      spentScaled = parseDecimalScaled(stats?.total_expense) ?? 0n;
    }
    const remScaled = limitScaled - spentScaled;
    const ratioPctStr = limitScaled > 0n ? divRatioPct(spentScaled, limitScaled) ?? "0.00" : "0.00";
    const remainingDays = stats?.remaining_days_in_month ?? 0;
    const over = remScaled < 0n;
    const remAbsStr = formatScaledDecimal(over ? -remScaled : remScaled, 2);
    const dailyAvailStr =
      !over && remainingDays > 0 && remScaled > 0n
        ? divScaledByInt(formatScaledDecimal(remScaled, 2), remainingDays)
        : null;
    return {
      isTotal: Boolean(totalBudget),
      limitStr: formatScaledDecimal(limitScaled, 2),
      spentStr: formatScaledDecimal(spentScaled, 2),
      remAbsStr,
      over,
      ratioPctStr,
      ratioPctNum: Number(ratioPctStr),
      remainingDays,
      dailyAvailStr,
    };
  }, [stats]);

  useEffect(() => {
    animateProgressBars(ref.current, "[data-progress-fill]");
  }, [budgetInfo]);

  const ccy = stats?.base_currency ?? "CNY";
  const expPct = stats?.expense_change_pct;
  const expPctNum = expPct ? Number(expPct) : null;

  return (
    <section ref={ref} className="grid grid-cols-1 gap-3.5 sm:grid-cols-2 lg:grid-cols-4">
      <SpotlightCard data-ledger-kpi className="p-4">
        <div className="flex items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <div className="ol-icon-badge ol-icon-badge-warn h-7 w-7" aria-hidden="true">
              <ReceiptText className="h-3.5 w-3.5" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">{monthLabel}支出</span>
          </div>
          {expPctNum !== null ? (
            <span className={`${expPctNum <= 0 ? "ol-badge ol-badge-ok" : "ol-badge ol-badge-danger"} py-0 text-[10px] tabular-nums`}>
              环比 {expPctNum > 0 ? "+" : ""}{expPct}%
            </span>
          ) : null}
        </div>
        <div className="mt-2 text-xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
          <RollingNumber value={stats?.total_expense ?? "0.00"} hidden={privacyHidden} animateOnMount />
        </div>
        <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
          共 {stats?.tx_count ?? 0} 笔 · {ccy}
        </div>
      </SpotlightCard>

      <SpotlightCard data-ledger-kpi className="p-4">
        <div className="flex items-center gap-2">
          <div className="ol-icon-badge ol-icon-badge-ok h-7 w-7" aria-hidden="true">
            <Wallet className="h-3.5 w-3.5" />
          </div>
          <span className="text-xs font-medium text-muted-foreground">{monthLabel}收入</span>
        </div>
        <div
          className={`mt-2 text-xl font-bold tracking-[-0.02em] tabular-nums ${
            isZeroAmount(stats?.total_income) ? "text-foreground" : "text-income"
          }`}
        >
          <RollingNumber value={stats?.total_income ?? "0.00"} hidden={privacyHidden} animateOnMount />
        </div>
        <div className="mt-1 flex items-center justify-between text-[11px] text-muted-foreground tabular-nums">
          <span>净结余 {formatMaskedMoney(stats?.net_cashflow ?? "0.00", privacyHidden)}</span>
          <span>储蓄率 {stats?.saving_rate_pct ? `${stats.saving_rate_pct}%` : "--"}</span>
        </div>
      </SpotlightCard>

      <SpotlightCard data-ledger-kpi className="p-4">
        <div className="flex items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <div className="ol-icon-badge h-7 w-7" aria-hidden="true">
              <PiggyBank className="h-3.5 w-3.5" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">
              {budgetInfo?.over ? "预算已超支" : "预算剩余"}
            </span>
          </div>
          <button
            type="button"
            onClick={onManageBudget}
            className="text-[11px] font-semibold text-accent-ink hover:underline"
          >
            {budgetInfo ? "调整" : "设预算"}
          </button>
        </div>
        {budgetInfo ? (
          <>
            <div
              className={`mt-2 text-xl font-bold tracking-[-0.02em] tabular-nums ${
                budgetInfo.over ? "text-danger" : "text-foreground"
              }`}
            >
              {budgetInfo.over && !privacyHidden ? "−" : ""}
              <RollingNumber value={budgetInfo.remAbsStr} hidden={privacyHidden} animateOnMount />
            </div>
            <div className="mt-1.5 h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
              <div
                data-progress-fill
                className="h-full rounded-full"
                style={{
                  width: `${Math.min(100, Math.max(2, budgetInfo.ratioPctNum))}%`,
                  backgroundColor: budgetInfo.over ? "var(--danger)" : "var(--primary)",
                }}
              />
            </div>
          </>
        ) : (
          <div className="mt-2">
            <button
              type="button"
              onClick={onManageBudget}
              className="text-xs font-medium text-muted-foreground hover:text-accent-ink"
            >
              尚未设置月度预算，点击配置 →
            </button>
          </div>
        )}
      </SpotlightCard>

      <SpotlightCard data-ledger-kpi className="p-4">
        <div className="flex items-center gap-2">
          <div className="ol-icon-badge ol-icon-badge-teal h-7 w-7" aria-hidden="true">
            <CalendarCheck2 className="h-3.5 w-3.5" />
          </div>
          <span className="text-xs font-medium text-muted-foreground">
            {budgetInfo?.dailyAvailStr ? "剩余日均可用" : "日均消费"}
          </span>
        </div>
        <div className="mt-2 text-xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
          <RollingNumber
            value={budgetInfo?.dailyAvailStr ?? stats?.avg_daily_expense ?? "0.00"}
            hidden={privacyHidden}
            animateOnMount
          />
        </div>
        <div className="mt-1 flex items-center justify-between text-[11px] text-muted-foreground tabular-nums">
          {budgetInfo?.dailyAvailStr ? (
            <>
              <span>日均已花 {formatMaskedMoney(stats?.avg_daily_expense ?? "0.00", privacyHidden)}</span>
              <span>余 {budgetInfo.remainingDays} 天</span>
            </>
          ) : (
            <>
              <span>峰值 {stats?.max_expense_date ? String(stats.max_expense_date).slice(5) : "--"}</span>
              <span>{formatMaskedMoney(stats?.max_expense_amount ?? "0.00", privacyHidden)}</span>
            </>
          )}
        </div>
      </SpotlightCard>
    </section>
  );
}

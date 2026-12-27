"use client";
// 深度收支统计主面板：整合时间范围工具栏、4 项 KPI 环比、趋势图、分类环图、热力日历与习惯洞察。

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { PiggyBank, ReceiptText, TrendingDown, Wallet } from "lucide-react";
import {
  AccountExpenseBars,
  CategoryExpenseDonut,
  ExpenseTrendChart,
} from "@/components/trends/expense-charts";
import { ExpenseDayDrilldown } from "@/components/trends/expense-day-drilldown";
import {
  ExpenseBudgetCard,
  ExpenseHabitsCard,
  ExpenseTopExpensesCard,
} from "@/components/trends/expense-insights";
import { MonthlyPnlCalendar } from "@/components/trends/monthly-pnl-calendar";
import {
  DATE_RANGE_PRESETS,
  type DateRangePresetId,
  DateRangePicker,
  MonthPicker,
  formatIsoDate,
  getPresetRange,
} from "@/components/ui/date-picker";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import { ApiError } from "@/lib/api/client";
import { type DashboardExpensesResponse, fetchDashboardExpenses } from "@/lib/api/dashboard";
import { type TransactionOut, listTransactions } from "@/lib/api/ledger";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatMaskedMoney, formatSignedMaskedMoney, isZeroAmount } from "@/lib/format";
import { useGsapStagger } from "@/lib/motion";

interface ExpenseStatsPanelProps {
  privacyHidden: boolean;
}

// 环比徽标：支出类指标传入 favorableWhenNegative=true，使负增长呈正向省钱语义。
function ChangeBadge({
  pct,
  favorableWhenNegative = false,
}: {
  pct?: string | null;
  favorableWhenNegative?: boolean;
}) {
  if (!pct) {
    return <span className="text-[11px] text-muted-foreground">环比暂无基期</span>;
  }
  const num = Number(pct);
  const favorable = favorableWhenNegative ? num <= 0 : num >= 0;
  const cls = favorable ? "ol-badge ol-badge-ok" : "ol-badge ol-badge-danger";
  const prefix = num > 0 ? "+" : "";
  return (
    <span className={`${cls} tabular-nums`}>
      环比 {prefix}
      {pct}%
    </span>
  );
}

export function ExpenseStatsPanel({ privacyHidden }: ExpenseStatsPanelProps) {
  const initialRange = useMemo(() => getPresetRange("thisMonth"), []);
  const [activePreset, setActivePreset] = useState<DateRangePresetId | "custom" | "month">("thisMonth");
  const [startDate, setStartDate] = useState(initialRange.start);
  const [endDate, setEndDate] = useState(initialRange.end);
  const [month, setMonth] = useState(() => new Date().toISOString().slice(0, 7));

  const [stats, setStats] = useState<DashboardExpensesResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [selectedDay, setSelectedDay] = useState<string | null>(null);
  const [dayTxs, setDayTxs] = useState<TransactionOut[]>([]);
  const [loadingDay, setLoadingDay] = useState(false);

  const kpiRef = useRef<HTMLDivElement | null>(null);

  const loadDayTxs = useCallback(async (dateStr: string) => {
    setSelectedDay(dateStr);
    setLoadingDay(true);
    try {
      // 按本地时区当日起止时间转为 ISO 查询，并排除 investment_link 投资联动流水。
      const startIso = new Date(`${dateStr}T00:00:00`).toISOString();
      const endIso = new Date(`${dateStr}T23:59:59.999`).toISOString();
      const res = await listTransactions({
        start: startIso,
        end: endIso,
        page: 1,
        page_size: 50,
      });
      setDayTxs((res.items ?? []).filter((t) => t.source !== "investment_link"));
    } catch {
      setDayTxs([]);
    } finally {
      setLoadingDay(false);
    }
  }, []);

  const loadRange = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res =
        activePreset === "month"
          ? await fetchDashboardExpenses({ month })
          : await fetchDashboardExpenses({ start_date: startDate, end_date: endDate });
      setStats(res);

      // 自动选中单日查询日期或最新有收支记录的日期，使下钻面板初始即有数据。
      const series = res.daily_series ?? [];
      const activeDay =
        [...series]
          .reverse()
          .find((d) => Number(d.amount) > 0 || Number(d.income_amount ?? 0) > 0)?.date ??
        res.max_expense_date ??
        (startDate === endDate ? startDate : null);
      if (activeDay) {
        void loadDayTxs(activeDay);
      } else {
        setSelectedDay(null);
        setDayTxs([]);
      }
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "加载收支统计失败");
    } finally {
      setLoading(false);
    }
  }, [activePreset, month, startDate, endDate, loadDayTxs]);

  useEffect(() => {
    void loadRange();
  }, [loadRange]);

  useGsapStagger(kpiRef, "[data-exp-kpi]", [stats?.total_expense, stats?.total_income], {
    y: 12,
    duration: 0.42,
    stagger: 0.05,
  });

  const calendarMonth = useMemo(() => {
    if (activePreset === "month") return month;
    return (endDate || startDate || new Date().toISOString().slice(0, 10)).slice(0, 7);
  }, [activePreset, month, startDate, endDate]);

  const calendarEntries = useMemo(
    () =>
      (stats?.daily_series ?? []).map((d) => ({
        date: d.date,
        value: d.amount,
        status: "settled",
      })),
    [stats],
  );

  // 使用 BigInt 缩放计算净结余较上期差额，避免 JS 浮点数相减产生精度尾巴。
  const netDiffStr = useMemo(() => {
    const cur = parseDecimalScaled(stats?.net_cashflow) ?? 0n;
    const prev = parseDecimalScaled(stats?.prev_period_net_cashflow) ?? 0n;
    return formatScaledDecimal(cur - prev, 2);
  }, [stats]);

  const ccy = stats?.base_currency ?? "CNY";

  return (
    <div className="space-y-5">
      {/* 时间范围工具栏 */}
      <div className="ol-surface-card flex flex-wrap items-center justify-between gap-3 px-4 py-3">
        <div className="flex flex-wrap items-center gap-1.5">
          {DATE_RANGE_PRESETS.slice(0, 7).map((p) => {
            const active = activePreset === p.id;
            return (
              <button
                key={p.id}
                type="button"
                onClick={() => {
                  const r = getPresetRange(p.id);
                  setActivePreset(p.id);
                  setStartDate(r.start);
                  setEndDate(r.end);
                  setMonth(r.end.slice(0, 7));
                }}
                className={`rounded-full border px-2.5 py-1 text-xs font-medium transition-colors ${
                  active
                    ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                    : "border-border bg-surface-subtle text-muted-foreground hover:text-foreground"
                }`}
              >
                {p.label}
              </button>
            );
          })}
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <DateRangePicker
            startDate={startDate}
            endDate={endDate}
            ariaLabel="自定义收支统计日期区间"
            onChange={(next) => {
              if (!next.start) return;
              setActivePreset("custom");
              setStartDate(next.start);
              setEndDate(next.end || next.start);
              setMonth((next.end || next.start).slice(0, 7));
            }}
          />
          <MonthPicker
            value={month}
            ariaLabel="按整月切换统计"
            onChange={(m) => {
              setActivePreset("month");
              setMonth(m);
              const s = `${m}-01`;
              const [y, mo] = m.split("-").map(Number);
              const lastDay = new Date(y, mo, 0).getDate();
              const monthEndStr = `${m}-${String(lastDay).padStart(2, "0")}`;
              const todayStr = formatIsoDate(new Date());
              setStartDate(s);
              // 选中当前自然月时截断结束日到今日，避免请求未来空白日期。
              setEndDate(monthEndStr > todayStr && s <= todayStr ? todayStr : monthEndStr);
            }}
          />
        </div>
      </div>

      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      {/* 4 项核心 KPI 指标带 */}
      <section ref={kpiRef} className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <SpotlightCard data-exp-kpi className="p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
                <ReceiptText className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">区间总支出 ({ccy})</span>
            </div>
            <ChangeBadge pct={stats?.expense_change_pct} favorableWhenNegative />
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
            <RollingNumber value={stats?.total_expense ?? "0.00"} hidden={privacyHidden} animateOnMount />
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            共 {stats?.tx_count ?? 0} 笔 · 上期 {formatMaskedMoney(stats?.prev_period_expense ?? "0.00", privacyHidden)}
          </div>
        </SpotlightCard>

        <SpotlightCard data-exp-kpi className="p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
                <Wallet className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">区间总收入 ({ccy})</span>
            </div>
            <ChangeBadge pct={stats?.income_change_pct} />
          </div>
          <div
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] ${
              isZeroAmount(stats?.total_income) ? "text-foreground" : "text-income"
            }`}
          >
            <RollingNumber value={stats?.total_income ?? "0.00"} hidden={privacyHidden} animateOnMount />
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            上期收入 {formatMaskedMoney(stats?.prev_period_income ?? "0.00", privacyHidden)}
          </div>
        </SpotlightCard>

        <SpotlightCard data-exp-kpi className="p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
                <PiggyBank className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">净结余 / 储蓄率</span>
            </div>
            <span className="ol-badge tabular-nums">
              较上期 {formatSignedMaskedMoney(netDiffStr, privacyHidden)}
            </span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
            <RollingNumber value={stats?.net_cashflow ?? "0.00"} hidden={privacyHidden} animateOnMount />
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            储蓄率 {stats?.saving_rate_pct ? `${stats.saving_rate_pct}%` : "--"} · 跨度 {stats?.span_days ?? 0} 天
          </div>
        </SpotlightCard>

        <SpotlightCard data-exp-kpi className="p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
              <TrendingDown className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">日均与单日峰值</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
            <RollingNumber value={stats?.avg_daily_expense ?? "0.00"} hidden={privacyHidden} animateOnMount />
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            峰值 {stats?.max_expense_date ? String(stats.max_expense_date).slice(5) : "--"} ·{" "}
            {formatMaskedMoney(stats?.max_expense_amount ?? "0.00", privacyHidden)}
          </div>
        </SpotlightCard>
      </section>

      {loading && !stats ? (
        <div className="ol-surface-card flex items-center justify-center gap-3 p-10 text-sm text-muted-foreground">
          <span className="uif-loader-glow" aria-hidden="true" />
          <span>正在加载深度收支统计...</span>
        </div>
      ) : (
        <>
          {/* 7 : 5 非对称布局：收支趋势图 + 分类占比环图 */}
          <section className="grid grid-cols-1 gap-4 lg:grid-cols-12">
            <div className="ol-surface-card p-5 lg:col-span-7">
              <ExpenseTrendChart
                dailySeries={stats?.daily_series ?? []}
                avgDailyExpense={stats?.avg_daily_expense ?? "0.00"}
                baseCurrency={ccy}
                selectedDay={selectedDay}
                onSelectDay={(d) => void loadDayTxs(d)}
                privacyHidden={privacyHidden}
              />
            </div>

            <div className="ol-surface-card p-5 lg:col-span-5">
              <CategoryExpenseDonut
                categories={stats?.by_category ?? []}
                totalExpense={stats?.total_expense ?? "0.00"}
                baseCurrency={ccy}
                privacyHidden={privacyHidden}
              />
            </div>
          </section>

          {/* 8 : 4 布局：消费热力日历 + 单日明细下钻 */}
          <section className="grid grid-cols-1 gap-4 lg:grid-cols-12">
            <div className="ol-surface-card p-5 lg:col-span-8">
              <h2 className="mb-3 text-[15.5px] font-bold text-foreground">消费热力日历与下钻</h2>
              <MonthlyPnlCalendar
                entries={calendarEntries}
                mode="expense"
                selectedDate={selectedDay}
                onSelectDate={(d) => void loadDayTxs(d)}
                privacyHidden={privacyHidden}
                initialMonth={calendarMonth}
                hideMonthSwitcher
              />
            </div>

            <ExpenseDayDrilldown
              selectedDay={selectedDay}
              loading={loadingDay}
              dayTxs={dayTxs}
              privacyHidden={privacyHidden}
            />
          </section>

          {/* 6 : 6 布局：预算执行 + 支付账户分布 */}
          <section className="grid grid-cols-1 gap-4 lg:grid-cols-12">
            <div className="lg:col-span-6">
              <ExpenseBudgetCard
                budgets={stats?.budgets ?? []}
                remainingDaysInMonth={stats?.remaining_days_in_month ?? 0}
                privacyHidden={privacyHidden}
              />
            </div>

            <div className="ol-surface-card p-5 lg:col-span-6">
              <AccountExpenseBars
                accounts={stats?.by_account ?? []}
                baseCurrency={ccy}
                privacyHidden={privacyHidden}
              />
            </div>
          </section>

          {/* 5 : 7 布局：消费习惯画像 + 大额消费 Top 10 */}
          <section className="grid grid-cols-1 gap-4 lg:grid-cols-12">
            <div className="lg:col-span-5">
              <ExpenseHabitsCard
                habits={stats?.habits}
                baseCurrency={ccy}
                privacyHidden={privacyHidden}
              />
            </div>

            <div className="lg:col-span-7">
              <ExpenseTopExpensesCard
                topExpenses={stats?.top_expenses ?? []}
                baseCurrency={ccy}
                privacyHidden={privacyHidden}
              />
            </div>
          </section>
        </>
      )}
    </div>
  );
}

"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { PiggyBank, ReceiptText, TrendingDown, Wallet } from "lucide-react";
import { MonthlyPnlCalendar } from "@/components/trends/monthly-pnl-calendar";
import { CategoryIcon } from "@/components/ui/category-icon";
import { EmptyState } from "@/components/ui/empty-state";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { ApiError } from "@/lib/api/client";
import { type DashboardExpensesResponse, fetchDashboardExpenses } from "@/lib/api/dashboard";
import { type TransactionOut, listTransactions } from "@/lib/api/ledger";
import { formatMaskedMoney, isZeroAmount } from "@/lib/format";

interface ExpenseStatsPanelProps {
  privacyHidden: boolean;
}

export function ExpenseStatsPanel({ privacyHidden }: ExpenseStatsPanelProps) {
  const [month, setMonth] = useState(() => new Date().toISOString().slice(0, 7));
  const [stats, setStats] = useState<DashboardExpensesResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [selectedDay, setSelectedDay] = useState<string | null>(null);
  const [dayTxs, setDayTxs] = useState<TransactionOut[]>([]);
  const [loadingDay, setLoadingDay] = useState(false);

  const loadMonth = useCallback(async (m: string) => {
    setLoading(true);
    setError(null);
    try {
      const res = await fetchDashboardExpenses(m);
      setStats(res);
      setSelectedDay(null);
      setDayTxs([]);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "加载收支统计失败");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadMonth(month);
  }, [month, loadMonth]);

  const loadDayTxs = useCallback(async (dateStr: string) => {
    setSelectedDay(dateStr);
    setLoadingDay(true);
    try {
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

  const calendarEntries = useMemo(
    () =>
      (stats?.daily_series ?? []).map((d) => ({
        date: d.date,
        value: d.amount,
        status: "settled",
      })),
    [stats],
  );

  const maxHistoryVal = useMemo(
    () =>
      Math.max(
        ...(stats?.monthly_history ?? []).flatMap((m) => [
          Number(m.expense_total),
          Number(m.income_total),
        ]),
        1,
      ),
    [stats],
  );

  const ccy = stats?.base_currency ?? "CNY";

  return (
    <div className="space-y-5">
      <div className="ol-surface-card flex flex-wrap items-center justify-between gap-3 px-4 py-3">
        <div className="text-xs text-muted-foreground">
          纯记账收支维度统计（已自动剔除投资买卖联动资金，不混入股市/基金净值波动）
        </div>
        <div className="flex items-center gap-2">
          <input
            type="month"
            value={month}
            onChange={(e) => setMonth(e.target.value)}
            aria-label="选择收支统计月份"
            className="ol-input h-8 px-2.5 text-xs tabular-nums"
          />
        </div>
      </div>

      <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

      {/* 4 Expense KPI Cards */}
      <section className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
              <ReceiptText className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">本月总支出 ({ccy})</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {formatMaskedMoney(stats?.total_expense ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            共 {stats?.tx_count ?? 0} 笔消费支出
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
              <Wallet className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">本月总收入 ({ccy})</span>
          </div>
          <div
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${
              isZeroAmount(stats?.total_income) ? "text-foreground" : "text-success"
            }`}
          >
            {formatMaskedMoney(stats?.total_income ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground">不含卖出回款/分红转账</div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
              <PiggyBank className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">本月净结余 / 储蓄率</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {formatMaskedMoney(stats?.net_cashflow ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            储蓄率 {stats?.saving_rate_pct ? `${stats.saving_rate_pct}%` : "--"}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
              <TrendingDown className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">日均与单日峰值</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {formatMaskedMoney(stats?.avg_daily_expense ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            峰值 {stats?.max_expense_date ? String(stats.max_expense_date).slice(5) : "--"} ·{" "}
            {formatMaskedMoney(stats?.max_expense_amount ?? "0.00", privacyHidden)}
          </div>
        </div>
      </section>

      {loading && !stats ? (
        <div className="ol-surface-card p-8 text-center text-sm text-muted-foreground">
          正在加载收支日历...
        </div>
      ) : (
        <>
          {/* Expense Calendar + Day Drilldown */}
          <section className="grid grid-cols-1 gap-4 lg:grid-cols-12">
            <div className="ol-surface-card p-5 lg:col-span-8">
              <h2 className="mb-3 text-[15.5px] font-bold text-foreground">每日消费热力日历</h2>
              <MonthlyPnlCalendar
                entries={calendarEntries}
                mode="expense"
                selectedDate={selectedDay}
                onSelectDate={(d) => void loadDayTxs(d)}
                privacyHidden={privacyHidden}
                initialMonth={month}
                hideMonthSwitcher
              />
            </div>

            <div className="ol-surface-card p-5 lg:col-span-4">
              <h2 className="text-[15.5px] font-bold text-foreground">
                {selectedDay ? `${selectedDay} 消费明细` : "选中日期下钻"}
              </h2>
              <p className="mt-0.5 text-xs text-muted-foreground">
                点击左侧任意日期格子查看当日收支流水
              </p>

              {loadingDay ? (
                <p className="mt-4 text-xs text-muted-foreground">正在加载当日流水...</p>
              ) : !selectedDay ? (
                <div className="mt-4">
                  <EmptyState icon={ReceiptText} title="未选中日期" compact />
                </div>
              ) : dayTxs.length === 0 ? (
                <div className="mt-4">
                  <EmptyState icon={ReceiptText} title={`${selectedDay} 无日常消费记录`} compact />
                </div>
              ) : (
                <div className="mt-3 max-h-[340px] divide-y divide-border overflow-y-auto">
                  {dayTxs.map((tx) => (
                    <div key={tx.id} className="flex items-center justify-between gap-2 py-2.5 text-xs">
                      <div className="min-w-0">
                        <div className="truncate font-medium text-foreground">
                          {tx.note || tx.tx_type}
                        </div>
                        <div className="mt-0.5 text-[10.5px] text-muted-foreground tabular-nums">
                          {new Date(tx.occurred_at).toLocaleTimeString("zh-CN", {
                            hour: "2-digit",
                            minute: "2-digit",
                            hour12: false,
                          })}{" "}
                          · {tx.source}
                        </div>
                      </div>
                      <div
                        className={`shrink-0 font-semibold tabular-nums ${
                          tx.tx_type === "income" ? "text-success" : "text-foreground"
                        }`}
                      >
                        {tx.tx_type === "income" ? "+" : "-"}
                        {formatMaskedMoney(tx.amount, privacyHidden)} {tx.currency}
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </section>

          {/* Category Breakdown + 6-Month Income vs Expense */}
          <section className="grid grid-cols-1 gap-4 lg:grid-cols-2">
            <div className="ol-surface-card p-5">
              <h2 className="text-[15.5px] font-bold text-foreground">本月分类支出排行</h2>
              {!stats?.by_category || stats.by_category.length === 0 ? (
                <div className="mt-4">
                  <EmptyState icon={ReceiptText} title="本月暂无消费分类记录" compact />
                </div>
              ) : (
                <div className="mt-3 space-y-2.5">
                  {stats.by_category.slice(0, 8).map((c) => {
                    const pct = Math.min(100, Math.max(0, Number(c.ratio) * 100));
                    return (
                      <div key={c.category_id ?? c.category_name} className="text-xs">
                        <div className="flex items-center justify-between gap-2">
                          <span className="inline-flex min-w-0 items-center gap-1.5 font-medium text-foreground">
                            <CategoryIcon icon={null} className="h-3.5 w-3.5 shrink-0 text-accent-ink" />
                            <span className="truncate">{c.category_name}</span>
                            <span className="text-muted-foreground">({c.tx_count} 笔)</span>
                          </span>
                          <span className="shrink-0 text-muted-foreground tabular-nums">
                            {formatMaskedMoney(c.amount, privacyHidden)} ({pct.toFixed(1)}%)
                          </span>
                        </div>
                        <div className="mt-1 h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
                          <div className="h-full rounded-full bg-primary" style={{ width: `${pct}%` }} />
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>

            <div className="ol-surface-card p-5">
              <h2 className="text-[15.5px] font-bold text-foreground">近 6 个月收入 vs 支出对比</h2>
              <div className="mt-3 space-y-3">
                {(stats?.monthly_history ?? []).map((mh) => {
                  const incPct = Math.min(100, (Number(mh.income_total) / maxHistoryVal) * 100);
                  const expPct = Math.min(100, (Number(mh.expense_total) / maxHistoryVal) * 100);
                  return (
                    <div key={mh.year_month} className="space-y-1 text-xs">
                      <div className="flex items-center justify-between gap-2 tabular-nums">
                        <span className="font-mono font-semibold text-foreground">{mh.year_month}</span>
                        <span className="text-[11px] text-muted-foreground">
                          收入 {formatMaskedMoney(mh.income_total, privacyHidden)} · 支出{" "}
                          {formatMaskedMoney(mh.expense_total, privacyHidden)}
                        </span>
                      </div>
                      <div className="space-y-1">
                        <div className="h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
                          <div
                            className="h-full rounded-full"
                            style={{ width: `${incPct}%`, backgroundColor: "var(--success)" }}
                          />
                        </div>
                        <div className="h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
                          <div className="h-full rounded-full bg-primary" style={{ width: `${expPct}%` }} />
                        </div>
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          </section>
        </>
      )}
    </div>
  );
}

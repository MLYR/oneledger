"use client";

import { useMemo, useState } from "react";
import { ChevronLeft, ChevronRight, TrendingUp } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import { DailyLedgerTable } from "@/components/trends/daily-ledger-table";
import { DaySettlementCard } from "@/components/trends/day-settlement-card";
import { InvestmentPeriodCharts } from "@/components/trends/investment-period-charts";
import { MonthlyPnlCalendar } from "@/components/trends/monthly-pnl-calendar";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type { DashboardTrendsResponse, TrendRange } from "@/lib/api/dashboard";
import { formatSignedMaskedMoney } from "@/lib/format";

interface InvestmentStatsPanelProps {
  data: DashboardTrendsResponse | null;
  loading: boolean;
  range: TrendRange;
  onRangeChange: (r: TrendRange) => void;
  selectedDate: string | null;
  onSelectDate: (d: string) => void;
  onOpenPositionDetail: (positionId: string) => void;
  symbolToPositionId: Record<string, string>;
  privacyHidden: boolean;
}

const RANGES: Array<{ value: TrendRange; label: string }> = [
  { value: "7d", label: "7D" },
  { value: "30d", label: "30D" },
  { value: "90d", label: "90D" },
  { value: "ytd", label: "YTD" },
  { value: "all", label: "ALL" },
];

export function InvestmentStatsPanel({
  data,
  loading,
  range,
  onRangeChange,
  selectedDate,
  onSelectDate,
  onOpenPositionDetail,
  symbolToPositionId,
  privacyHidden,
}: InvestmentStatsPanelProps) {
  const [subTab, setSubTab] = useState<"charts" | "calendar" | "ledger" | "attribution">("charts");

  const points = useMemo(() => data?.points ?? [], [data]);
  const selectedIdx = useMemo(
    () => (selectedDate ? points.findIndex((p) => p.date === selectedDate) : -1),
    [points, selectedDate],
  );
  const selectedPoint = selectedIdx >= 0 ? points[selectedIdx] : (points[points.length - 1] ?? null);

  const calendarEntries = useMemo(
    () =>
      points.map((p) => ({
        date: p.date,
        value: p.daily_pnl,
        pct: p.daily_pnl_pct ?? null,
        status: p.settlement_status,
      })),
    [points],
  );

  const maxAttrAbs = useMemo(
    () =>
      Math.max(
        ...(data?.holding_attribution ?? []).map((h) => Math.abs(Number(h.cumulative_pnl))),
        1,
      ),
    [data],
  );

  const ccy = data?.base_currency ?? "CNY";
  const settledDate = data?.latest_settled_date;

  if (loading && !data) {
    return (
      <div className="ol-surface-card p-8 text-center text-sm text-muted-foreground">
        正在加载投资统计与每日交割数据...
      </div>
    );
  }

  return (
    <div className="space-y-5">
      <div className="ol-surface-card flex flex-wrap items-center justify-between gap-3 px-4 py-3">
        <SegmentedControl
          ariaLabel="选择投资统计时间区间"
          options={RANGES}
          value={range}
          onChange={onRangeChange}
        />

        <div className="flex flex-wrap items-center gap-1.5 text-xs">
          <button
            type="button"
            disabled={selectedIdx <= 0}
            onClick={() => selectedIdx > 0 && onSelectDate(points[selectedIdx - 1].date)}
            className="ol-tool-btn h-8 px-2"
          >
            <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
            <span>上一日</span>
          </button>

          <select
            value={selectedPoint?.date ?? ""}
            onChange={(e) => onSelectDate(e.target.value)}
            aria-label="选择交割日期"
            className="ol-input h-8 px-2.5 font-mono text-xs tabular-nums"
          >
            {[...points].reverse().map((p) => (
              <option key={p.date} value={p.date}>
                {p.date} ({p.settlement_status === "pending_qdii" ? "待公布" : p.daily_pnl})
              </option>
            ))}
          </select>

          <button
            type="button"
            disabled={selectedIdx < 0 || selectedIdx >= points.length - 1}
            onClick={() =>
              selectedIdx >= 0 &&
              selectedIdx < points.length - 1 &&
              onSelectDate(points[selectedIdx + 1].date)
            }
            className="ol-tool-btn h-8 px-2"
          >
            <span>下一日</span>
            <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
          </button>

          {settledDate ? (
            <button
              type="button"
              onClick={() => onSelectDate(settledDate)}
              className="ol-tool-btn h-8 px-2.5 text-accent-ink"
            >
              最近已结算 ({String(settledDate).slice(5)})
            </button>
          ) : null}
        </div>
      </div>

      {selectedPoint ? (
        <DaySettlementCard
          selectedPoint={selectedPoint}
          baseCurrency={ccy}
          symbolToPositionId={symbolToPositionId}
          onOpenPositionDetail={onOpenPositionDetail}
          privacyHidden={privacyHidden}
        />
      ) : null}

      <section className="ol-surface-card min-w-0 space-y-4 p-5">
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border pb-3">
          <SegmentedControl
            ariaLabel="投资统计子模块切换"
            value={subTab}
            onChange={setSubTab}
            options={[
              { value: "charts", label: "走势与周期统计" },
              { value: "calendar", label: "自然月收益日历" },
              { value: "ledger", label: "每日台账", count: points.length },
              {
                value: "attribution",
                label: "品种累计归因",
                count: data?.holding_attribution?.length ?? 0,
              },
            ]}
          />
          <span className="text-xs text-muted-foreground">
            统计严格分离投资收益，不含日常消费流水
          </span>
        </div>

        {subTab === "charts" && data ? (
          <InvestmentPeriodCharts
            points={points}
            analytics={data.analytics}
            weeklySummaries={data.weekly_summaries ?? []}
            monthlySummaries={data.monthly_summaries ?? []}
            yearlySummaries={data.yearly_summaries ?? []}
            selectedDate={selectedPoint?.date ?? null}
            onSelectDate={onSelectDate}
            baseCurrency={ccy}
            privacyHidden={privacyHidden}
          />
        ) : subTab === "calendar" ? (
          <MonthlyPnlCalendar
            entries={calendarEntries}
            mode="investment"
            selectedDate={selectedPoint?.date ?? null}
            onSelectDate={onSelectDate}
            privacyHidden={privacyHidden}
          />
        ) : subTab === "ledger" ? (
          <DailyLedgerTable
            points={points}
            selectedDate={selectedPoint?.date ?? null}
            onSelectDate={onSelectDate}
            privacyHidden={privacyHidden}
          />
        ) : (
          <div className="space-y-2.5">
            {(data?.holding_attribution ?? []).length === 0 ? (
              <EmptyState icon={TrendingUp} title="当前区间暂无品种累计归因" compact />
            ) : (
              (data?.holding_attribution ?? []).map((h) => {
                const posId = h.position_id ?? symbolToPositionId[h.symbol.toUpperCase()];
                const num = Number(h.cumulative_pnl);
                const pct = Math.min(100, (Math.abs(num) / maxAttrAbs) * 100);
                return (
                  <button
                    key={h.symbol}
                    type="button"
                    disabled={!posId}
                    onClick={() => posId && onOpenPositionDetail(posId)}
                    className={`ol-metric-well flex w-full items-center justify-between gap-4 px-3.5 py-2.5 text-left text-xs ${
                      posId ? "cursor-pointer hover:border-accent-border" : "cursor-default"
                    }`}
                  >
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="font-semibold text-foreground">{h.name}</span>
                        <span className="font-mono text-[11px] text-muted-foreground">
                          {h.symbol}
                        </span>
                        <span className="text-[11px] text-muted-foreground tabular-nums">
                          {h.win_days ?? 0} 盈 / {h.loss_days ?? 0} 亏
                        </span>
                      </div>
                      <div className="mt-1.5 h-1.5 w-full overflow-hidden rounded-full bg-surface">
                        <div
                          className="h-full rounded-full"
                          style={{
                            width: `${Math.max(3, pct)}%`,
                            backgroundColor: num >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
                          }}
                        />
                      </div>
                    </div>
                    <div className="shrink-0 text-right tabular-nums">
                      <div className={`text-sm font-bold ${pnlClass(h.cumulative_pnl)}`}>
                        {formatSignedMaskedMoney(h.cumulative_pnl, privacyHidden)}
                      </div>
                      <div className={`text-[10.5px] ${pnlClass(h.latest_pnl)}`}>
                        最近 {formatSignedMaskedMoney(h.latest_pnl ?? "0.00", privacyHidden)}
                      </div>
                    </div>
                  </button>
                );
              })
            )}
          </div>
        )}
      </section>
    </div>
  );
}

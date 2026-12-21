"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { ChevronLeft, ChevronRight, History, RefreshCw, TrendingUp } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import { DailyLedgerTable } from "@/components/trends/daily-ledger-table";
import { DaySettlementCard } from "@/components/trends/day-settlement-card";
import { InvestmentKpiStrip } from "@/components/trends/investment-kpi-strip";
import { InvestmentPeriodCharts } from "@/components/trends/investment-period-charts";
import { MonthlyPnlCalendar } from "@/components/trends/monthly-pnl-calendar";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { UiSelect } from "@/components/ui/ui-select";
import type { DashboardTrendsResponse, TrendRange } from "@/lib/api/dashboard";
import type { PositionsSummaryOut } from "@/lib/api/investments";
import { formatSignedMaskedMoney } from "@/lib/format";
import { animatePanelReveal, animateProgressBars } from "@/lib/motion";

interface InvestmentStatsPanelProps {
  data: DashboardTrendsResponse | null;
  positionsSummary: PositionsSummaryOut | null;
  loading: boolean;
  backfilling: boolean;
  onBackfill30d: () => void;
  onRefresh: () => void;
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
  positionsSummary,
  loading,
  backfilling,
  onBackfill30d,
  onRefresh,
  range,
  onRangeChange,
  selectedDate,
  onSelectDate,
  onOpenPositionDetail,
  symbolToPositionId,
  privacyHidden,
}: InvestmentStatsPanelProps) {
  const [subTab, setSubTab] = useState<"charts" | "calendar" | "ledger" | "attribution">("charts");
  const workbenchRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const points = useMemo(() => data?.points ?? [], [data]);
  const tradingPointsCount = useMemo(
    () => points.filter((p) => p.settlement_status !== "non_trading").length,
    [points],
  );
  const selectedIdx = useMemo(
    () => (selectedDate ? points.findIndex((p) => p.date === selectedDate) : -1),
    [points, selectedDate],
  );
  const selectedPoint = selectedIdx >= 0 ? points[selectedIdx] : (points[points.length - 1] ?? null);
  const latestPoint = points[points.length - 1] ?? null;

  useEffect(() => {
    animatePanelReveal(workbenchRef.current);
    if (subTab === "attribution") {
      animateProgressBars(workbenchRef.current, "[data-progress-fill]");
    }
  }, [subTab]);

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

  const dateOptions = useMemo(
    () =>
      [...points].reverse().map((p) => ({
        value: p.date,
        label: `${p.date} (${
          p.settlement_status === "pending_qdii"
            ? "待公布"
            : formatSignedMaskedMoney(p.daily_pnl, privacyHidden)
        })`,
      })),
    [points, privacyHidden],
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
      <div className="ol-surface-card flex items-center justify-center gap-3 p-10 text-sm text-muted-foreground">
        <span className="uif-loader-glow" aria-hidden="true" />
        <span>正在加载投资统计与每日交割数据...</span>
      </div>
    );
  }

  return (
    <div className="space-y-5">
      {/* Toolbar: Range + Date Nav + Sync/Refresh Actions */}
      <div className="ol-surface-card flex flex-wrap items-center justify-between gap-3 px-4 py-3">
        <SegmentedControl
          ariaLabel="选择投资统计时间区间"
          options={RANGES}
          value={range}
          onChange={onRangeChange}
        />

        <div className="flex flex-wrap items-center gap-2 text-xs">
          <div className="inline-flex items-center gap-1">
            <button
              type="button"
              disabled={selectedIdx <= 0}
              onClick={() => selectedIdx > 0 && onSelectDate(points[selectedIdx - 1].date)}
              aria-label="上一交易日"
              title="上一交易日"
              className="ol-tool-btn h-8 w-8 px-0"
            >
              <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
            </button>

            <UiSelect
              ariaLabel="选择交割日期"
              size="sm"
              value={selectedPoint?.date ?? ""}
              onValueChange={onSelectDate}
              options={dateOptions}
              className="min-w-[178px]"
              triggerClassName="font-mono tabular-nums"
            />

            <button
              type="button"
              disabled={selectedIdx < 0 || selectedIdx >= points.length - 1}
              onClick={() =>
                selectedIdx >= 0 &&
                selectedIdx < points.length - 1 &&
                onSelectDate(points[selectedIdx + 1].date)
              }
              aria-label="下一交易日"
              title="下一交易日"
              className="ol-tool-btn h-8 w-8 px-0"
            >
              <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
            </button>
          </div>

          {settledDate ? (
            <button
              type="button"
              onClick={() => onSelectDate(settledDate)}
              className="ol-tool-btn h-8 px-2.5 text-accent-ink"
            >
              最近已结算 ({String(settledDate).slice(5)})
            </button>
          ) : null}

          <span className="mx-0.5 hidden h-4 w-px bg-border sm:inline-block" aria-hidden="true" />

          <button
            type="button"
            disabled={backfilling}
            onClick={onBackfill30d}
            title="拉取近 30 日官方净值并重算历史收益快照"
            className="ol-tool-btn h-8"
          >
            <History
              className={`h-3.5 w-3.5 ${backfilling ? "animate-spin" : ""}`}
              aria-hidden="true"
            />
            <span>{backfilling ? "重算中..." : "同步重算"}</span>
          </button>

          <button
            type="button"
            onClick={onRefresh}
            aria-label="刷新行情"
            title="刷新行情"
            className="ol-tool-btn h-8 w-8 px-0"
          >
            <RefreshCw
              className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`}
              aria-hidden="true"
            />
          </button>
        </div>
      </div>

      {/* 4-Column Portfolio KPI Strip */}
      <InvestmentKpiStrip
        baseCurrency={ccy}
        latestPoint={latestPoint}
        analytics={data?.analytics}
        positionsSummary={positionsSummary}
        privacyHidden={privacyHidden}
      />

      {/* 1.25fr : 1fr Day Settlement Spotlight + Waterfall */}
      {selectedPoint ? (
        <DaySettlementCard
          selectedPoint={selectedPoint}
          recentPoints={points}
          onSelectDate={onSelectDate}
          baseCurrency={ccy}
          symbolToPositionId={symbolToPositionId}
          onOpenPositionDetail={onOpenPositionDetail}
          privacyHidden={privacyHidden}
        />
      ) : null}

      {/* Bottom 4-Tab Analytics Workbench */}
      <section className="ol-surface-card min-w-0 space-y-4 p-5">
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border pb-3">
          <SegmentedControl
            ariaLabel="投资统计子模块切换"
            value={subTab}
            onChange={setSubTab}
            options={[
              { value: "charts", label: "走势与周期" },
              { value: "calendar", label: "月度日历" },
              { value: "ledger", label: "每日台账", count: tradingPointsCount },
              {
                value: "attribution",
                label: "按品种累计",
                count: data?.holding_attribution?.length ?? 0,
              },
            ]}
          />
        </div>

        <div ref={workbenchRef}>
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
            <div className="space-y-2.5" onMouseLeave={hideTooltip}>
              {(data?.holding_attribution ?? []).length === 0 ? (
                <EmptyState icon={TrendingUp} title="当前区间暂无品种累计归因" compact />
              ) : (
                (data?.holding_attribution ?? []).map((h) => {
                  const posId = h.position_id ?? symbolToPositionId[h.symbol.toUpperCase()];
                  const num = Number(h.cumulative_pnl);
                  const pct = Math.min(100, (Math.abs(num) / maxAttrAbs) * 100);
                  const col = num >= 0 ? "var(--pnl-up)" : "var(--pnl-down)";
                  return (
                    <button
                      key={h.symbol}
                      type="button"
                      disabled={!posId}
                      onClick={() => posId && onOpenPositionDetail(posId)}
                      onMouseEnter={(e) =>
                        showTooltip(
                          {
                            title: h.name,
                            subtitle: `${h.symbol} · ${h.win_days ?? 0}盈 / ${h.loss_days ?? 0}亏`,
                            rows: [
                              {
                                label: "区间累计",
                                value: formatSignedMaskedMoney(h.cumulative_pnl, privacyHidden),
                                color: col,
                                emphasis: true,
                              },
                              {
                                label: "最近一日",
                                value: formatSignedMaskedMoney(h.latest_pnl ?? "0.00", privacyHidden),
                              },
                            ],
                            footer: posId ? "点击查看持仓详情" : undefined,
                          },
                          e.clientX,
                          e.clientY,
                        )
                      }
                      onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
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
                            data-progress-fill
                            className="h-full rounded-full"
                            style={{
                              width: `${Math.max(3, pct)}%`,
                              backgroundColor: col,
                            }}
                          />
                        </div>
                      </div>
                      <div className="shrink-0 text-right tabular-nums">
                        <div className={`text-sm font-bold ${pnlClass(h.cumulative_pnl)}`}>
                          {formatSignedMaskedMoney(h.cumulative_pnl, privacyHidden)}
                        </div>
                        <div className={`text-[11px] ${pnlClass(h.latest_pnl)}`}>
                          最近 {formatSignedMaskedMoney(h.latest_pnl ?? "0.00", privacyHidden)}
                        </div>
                      </div>
                    </button>
                  );
                })
              )}
            </div>
          )}
        </div>
      </section>
    </div>
  );
}

"use client";
// 投资统计主面板：统管时间范围查询、KPI 带、单日交割卡，以及走势/日历/台账/按品种累计子页签。

import { useEffect, useMemo, useRef, useState } from "react";
import { History, RefreshCw, TrendingUp } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import { DailyLedgerTable } from "@/components/trends/daily-ledger-table";
import { DaySettlementCard } from "@/components/trends/day-settlement-card";
import { InvestmentKpiStrip } from "@/components/trends/investment-kpi-strip";
import { InvestmentPeriodCharts } from "@/components/trends/investment-period-charts";
import { MonthlyPnlCalendar } from "@/components/trends/monthly-pnl-calendar";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import {
  DATE_RANGE_PRESETS,
  type DateRangePresetId,
  DateRangePicker,
  MonthPicker,
  formatIsoDate,
  getPresetRange,
} from "@/components/ui/date-picker";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type { DashboardTrendsResponse } from "@/lib/api/dashboard";
import type { PositionsSummaryOut } from "@/lib/api/investments";
import { formatSignedMaskedMoney } from "@/lib/format";
import { animatePanelReveal, animateProgressBars } from "@/lib/motion";

export interface InvestmentDateQuery {
  preset: "all" | DateRangePresetId | "custom" | "month";
  startDate: string;
  endDate: string;
  month: string;
}

interface InvestmentStatsPanelProps {
  data: DashboardTrendsResponse | null;
  positionsSummary: PositionsSummaryOut | null;
  loading: boolean;
  backfilling: boolean;
  onBackfill30d: () => void;
  onRefresh: () => void;
  dateQuery: InvestmentDateQuery;
  onDateQueryChange: (next: InvestmentDateQuery) => void;
  selectedDate: string | null;
  onSelectDate: (d: string) => void;
  onOpenPositionDetail: (positionId: string) => void;
  symbolToPositionId: Record<string, string>;
  privacyHidden: boolean;
}

export function InvestmentStatsPanel({
  data,
  positionsSummary,
  loading,
  backfilling,
  onBackfill30d,
  onRefresh,
  dateQuery,
  onDateQueryChange,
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
  // 每日台账默认隐藏休市日，页签角标同步剔除 non_trading 以对齐实际展示行数。
  const tradingPointsCount = useMemo(
    () => points.filter((p) => p.settlement_status !== "non_trading").length,
    [points],
  );
  const selectedIdx = useMemo(
    () => (selectedDate ? points.findIndex((p) => p.date === selectedDate) : -1),
    [points, selectedDate],
  );
  // 当前选中日超出新筛选区间时回落到最后一日，避免交割卡出现空态。
  const selectedPoint = selectedIdx >= 0 ? points[selectedIdx] : (points[points.length - 1] ?? null);
  const latestPoint = points[points.length - 1] ?? null;

  useEffect(() => {
    animatePanelReveal(workbenchRef.current);
    if (subTab === "attribution") {
      animateProgressBars(workbenchRef.current, "[data-progress-fill]");
    }
  }, [subTab]);

  // 透传 settlement_status 给月度收益日历，用于休市过滤与 QDII 待公布虚线隔离。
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
    () => Math.max(...(data?.holding_attribution ?? []).map((h) => Math.abs(Number(h.cumulative_pnl))), 1),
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
      {/* 与收支统计一致的时间范围工具栏 */}
      <div className="ol-surface-card flex flex-wrap items-center justify-between gap-3 px-4 py-3">
        <div className="flex flex-wrap items-center gap-1.5">
          <button
            type="button"
            onClick={() =>
              onDateQueryChange({
                preset: "all",
                startDate: "",
                endDate: "",
                month: dateQuery.month,
              })
            }
            className={`rounded-full border px-2.5 py-1 text-xs font-medium transition-colors ${
              dateQuery.preset === "all"
                ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                : "border-border bg-surface-subtle text-muted-foreground hover:text-foreground"
            }`}
          >
            全部
          </button>
          {DATE_RANGE_PRESETS.slice(0, 7).map((p) => {
            const active = dateQuery.preset === p.id;
            return (
              <button
                key={p.id}
                type="button"
                onClick={() => {
                  const r = getPresetRange(p.id);
                  onDateQueryChange({
                    preset: p.id,
                    startDate: r.start,
                    endDate: r.end,
                    month: r.end.slice(0, 7),
                  });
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

        <div className="flex flex-wrap items-center gap-2 text-xs">
          <DateRangePicker
            startDate={dateQuery.startDate}
            endDate={dateQuery.endDate}
            allowClear
            ariaLabel="自定义投资统计日期区间"
            placeholder="全部日期"
            onChange={(next) => {
              if (!next.start) {
                onDateQueryChange({ preset: "all", startDate: "", endDate: "", month: dateQuery.month });
                return;
              }
              const endStr = next.end || next.start;
              onDateQueryChange({
                preset: "custom",
                startDate: next.start,
                endDate: endStr,
                month: endStr.slice(0, 7),
              });
            }}
          />
          <MonthPicker
            value={dateQuery.month}
            ariaLabel="按整月切换投资统计"
            onChange={(m) => {
              const s = `${m}-01`;
              const [y, mo] = m.split("-").map(Number);
              const lastDay = new Date(y, mo, 0).getDate();
              const monthEndStr = `${m}-${String(lastDay).padStart(2, "0")}`;
              const todayStr = formatIsoDate(new Date());
              onDateQueryChange({
                preset: "month",
                startDate: s,
                // 选中当前自然月时结束日截断至今日，防止拉取未来无快照日期。
                endDate: monthEndStr > todayStr && s <= todayStr ? todayStr : monthEndStr,
                month: m,
              });
            }}
          />
          <span className="mx-0.5 hidden h-4 w-px bg-border sm:inline-block" aria-hidden="true" />
          <button
            type="button"
            disabled={backfilling}
            onClick={onBackfill30d}
            title="拉取近 30 日官方净值并重算历史收益快照"
            className="ol-tool-btn h-8"
          >
            <History className={`h-3.5 w-3.5 ${backfilling ? "animate-spin" : ""}`} aria-hidden="true" />
            <span>{backfilling ? "重算中..." : "同步重算"}</span>
          </button>
          <button
            type="button"
            onClick={onRefresh}
            aria-label="刷新行情"
            title="刷新行情"
            className="ol-tool-btn h-8 w-8 px-0"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`} aria-hidden="true" />
          </button>
        </div>
      </div>

      <InvestmentKpiStrip
        baseCurrency={ccy}
        latestPoint={latestPoint}
        analytics={data?.analytics}
        positionsSummary={positionsSummary}
        privacyHidden={privacyHidden}
      />

      {selectedPoint ? (
        <DaySettlementCard
          selectedPoint={selectedPoint}
          recentPoints={points}
          latestSettledDate={settledDate}
          onSelectDate={onSelectDate}
          baseCurrency={ccy}
          symbolToPositionId={symbolToPositionId}
          onOpenPositionDetail={onOpenPositionDetail}
          privacyHidden={privacyHidden}
        />
      ) : (
        <div className="ol-surface-card p-8">
          <EmptyState
            icon={TrendingUp}
            title="当前时间范围内暂无投资收益记录"
            description="可切换「全部」或选择其他月份/区间查看。"
            compact
          />
        </div>
      )}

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
              { value: "attribution", label: "按品种累计", count: data?.holding_attribution?.length ?? 0 },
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
                              { label: "区间累计", value: formatSignedMaskedMoney(h.cumulative_pnl, privacyHidden), color: col, emphasis: true },
                              { label: "最近一日", value: formatSignedMaskedMoney(h.latest_pnl ?? "0.00", privacyHidden) },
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
                          <span className="font-mono text-[11px] text-muted-foreground">{h.symbol}</span>
                          <span className="text-[11px] text-muted-foreground tabular-nums">
                            {h.win_days ?? 0} 盈 / {h.loss_days ?? 0} 亏
                          </span>
                        </div>
                        <div className="mt-1.5 h-1.5 w-full overflow-hidden rounded-full bg-surface">
                          <div data-progress-fill className="h-full rounded-full" style={{ width: `${Math.max(3, pct)}%`, backgroundColor: col }} />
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

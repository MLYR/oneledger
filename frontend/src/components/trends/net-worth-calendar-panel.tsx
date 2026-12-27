"use client";
// 总资产日历与走势面板：整合顶部月度 4 项 KPI、日历/三维走势切换与底部选中日明细。

import { useEffect, useMemo, useRef, useState } from "react";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import {
  NetWorthCalendarGrid,
  shiftMonth,
} from "@/components/trends/net-worth-calendar-grid";
import { NetWorthDayDetail } from "@/components/trends/net-worth-day-detail";
import { NetWorthTrendChart } from "@/components/trends/net-worth-trend-chart";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { type DashboardTrendsResponse } from "@/lib/api/dashboard";
import { divRatioPct, formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import {
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";
import { animatePanelReveal } from "@/lib/motion";

interface NetWorthCalendarPanelProps {
  data: DashboardTrendsResponse | null;
  loading: boolean;
  selectedDate: string | null;
  onSelectDate: (date: string) => void;
  onOpenPositionDetail: (positionId: string) => void;
  symbolToPositionId: Record<string, string>;
  privacyHidden: boolean;
}

export function NetWorthCalendarPanel({
  data,
  loading,
  selectedDate,
  onSelectDate,
  onOpenPositionDetail,
  symbolToPositionId,
  privacyHidden,
}: NetWorthCalendarPanelProps) {
  const [viewMode, setViewMode] = useState<"calendar" | "trend">("calendar");
  const viewRef = useRef<HTMLDivElement | null>(null);

  const points = useMemo(() => data?.points ?? [], [data]);
  const pointMap = useMemo(() => new Map(points.map((p) => [p.date, p])), [points]);

  const monthsAvailable = useMemo(() => {
    const s = new Set<string>();
    for (const p of points) s.add(p.date.slice(0, 7));
    return Array.from(s).sort();
  }, [points]);

  const latestMonth =
    monthsAvailable.length > 0
      ? monthsAvailable[monthsAvailable.length - 1]
      : new Date().toISOString().slice(0, 7);

  const [month, setMonth] = useState(latestMonth);

  useEffect(() => {
    animatePanelReveal(viewRef.current);
  }, [viewMode]);

  const monthPoints = useMemo(
    () => points.filter((p) => p.date.startsWith(`${month}-`)),
    [points, month],
  );

  const monthSummary = useMemo(() => {
    const fullPts = monthPoints.filter((p) => p.has_full_net_worth);
    const latestFull = fullPts.length > 0 ? fullPts[fullPts.length - 1] : null;
    const firstFull = fullPts.length > 0 ? fullPts[0] : null;

    // 优先取上月最后一个完整净资产日作为月度变动基准，无前月记录时退回本月首日。
    const priorFullPts = points.filter(
      (p) => p.has_full_net_worth && p.date < `${month}-01`,
    );
    const baselinePt =
      priorFullPts.length > 0 ? priorFullPts[priorFullPts.length - 1] : firstFull;

    let monthDelta: string | null = null;
    let monthDeltaPct: string | null = null;
    if (latestFull && baselinePt) {
      const latestScaled = parseDecimalScaled(latestFull.net_worth) ?? 0n;
      const baseScaled = parseDecimalScaled(baselinePt.net_worth) ?? 0n;
      const deltaScaled = latestScaled - baseScaled;
      monthDelta = formatScaledDecimal(deltaScaled, 2);
      monthDeltaPct = baseScaled > 0n ? divRatioPct(deltaScaled, baseScaled) : null;
    }

    // 使用 BigInt 定点缩放汇总本月指标，并过滤 non_trading 休市日避免混入空值。
    let pnlSum = 0n;
    let incSum = 0n;
    let expSum = 0n;
    for (const p of monthPoints) {
      if (p.settlement_status !== "non_trading") {
        pnlSum += parseDecimalScaled(p.daily_pnl) ?? 0n;
      }
      incSum += parseDecimalScaled(p.daily_income) ?? 0n;
      expSum += parseDecimalScaled(p.daily_expense) ?? 0n;
    }

    return {
      latestNetWorth: latestFull?.net_worth ?? null,
      monthDelta,
      monthDeltaPct,
      pnlSum: formatScaledDecimal(pnlSum, 2),
      incSum: formatScaledDecimal(incSum, 2),
      expSum: formatScaledDecimal(expSum, 2),
    };
  }, [monthPoints, points, month]);

  const activePoint = useMemo(() => {
    if (selectedDate && pointMap.has(selectedDate)) {
      return pointMap.get(selectedDate) ?? null;
    }
    if (monthPoints.length > 0) return monthPoints[monthPoints.length - 1];
    return points.length > 0 ? points[points.length - 1] : null;
  }, [selectedDate, pointMap, monthPoints, points]);

  if (loading && !data) {
    return (
      <div className="space-y-4">
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
          {[0, 1, 2, 3].map((i) => (
            <div key={i} className="ol-surface-card h-24 p-4">
              <div className="ol-shimmer-line h-4 w-20 rounded-[var(--radius-sm)]" />
              <div className="ol-shimmer-line mt-3 h-7 w-32 rounded-[var(--radius-sm)]" />
            </div>
          ))}
        </div>
        <div className="ol-surface-card h-[460px] p-5">
          <div className="ol-shimmer-line h-full w-full rounded-[var(--radius)]" />
        </div>
      </div>
    );
  }

  const [yrDisp, moDisp] = month.split("-");
  const baseCcy = data?.base_currency ?? "CNY";

  return (
    <div className="space-y-4">
      {/* 顶部月度 4 项核心 KPI 指标带 */}
      <section className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div className="ol-surface-card p-4">
          <div className="text-xs text-muted-foreground">
            {Number(moDisp)} 月最新总净资产 ({baseCcy})
          </div>
          <div className="mt-1.5 text-2xl font-bold tracking-tight text-foreground tabular-nums">
            {monthSummary.latestNetWorth
              ? formatMaskedMoney(monthSummary.latestNetWorth, privacyHidden)
              : "--"}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
            {monthSummary.monthDelta !== null ? (
              <>
                本月变动{" "}
                <span className={`font-semibold ${pnlClass(monthSummary.monthDelta)}`}>
                  {formatSignedMaskedMoney(monthSummary.monthDelta, privacyHidden)}
                </span>
                {monthSummary.monthDeltaPct ? (
                  <span className="ml-1">
                    ({Number(monthSummary.monthDeltaPct) > 0
                      ? `+${monthSummary.monthDeltaPct}%`
                      : `${monthSummary.monthDeltaPct}%`})
                  </span>
                ) : null}
              </>
            ) : (
              "暂无完整净资产基准"
            )}
          </div>
        </div>

        <div className="ol-surface-card p-4">
          <div className="text-xs text-muted-foreground">{Number(moDisp)} 月投资盈亏</div>
          <div
            className={`mt-1.5 text-2xl font-bold tracking-tight tabular-nums ${
              isZeroAmount(monthSummary.pnlSum) ? "text-foreground" : pnlClass(monthSummary.pnlSum)
            }`}
          >
            {isZeroAmount(monthSummary.pnlSum)
              ? "0.00"
              : formatSignedMaskedMoney(monthSummary.pnlSum, privacyHidden)}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground">股票与基金月度累计</div>
        </div>

        <div className="ol-surface-card p-4">
          <div className="text-xs text-muted-foreground">{Number(moDisp)} 月总收入</div>
          <div
            className={`mt-1.5 text-2xl font-bold tracking-tight tabular-nums ${
              isZeroAmount(monthSummary.incSum) ? "text-foreground" : "text-income"
            }`}
          >
            {isZeroAmount(monthSummary.incSum)
              ? "0.00"
              : `+${formatMaskedMoney(monthSummary.incSum, privacyHidden)}`}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground">不含投资卖出回款</div>
        </div>

        <div className="ol-surface-card p-4">
          <div className="text-xs text-muted-foreground">{Number(moDisp)} 月总支出</div>
          <div className="mt-1.5 text-2xl font-bold tracking-tight text-foreground tabular-nums">
            {isZeroAmount(monthSummary.expSum)
              ? "0.00"
              : `-${formatMaskedMoney(monthSummary.expSum, privacyHidden)}`}
          </div>
          <div className="mt-1 text-[11px] text-muted-foreground">日常记账消费合计</div>
        </div>
      </section>

      {/* 主体卡片：总资产日历与三维走势曲线切换 */}
      <section className="ol-surface-card space-y-3.5 p-5">
        <div className="flex flex-wrap items-center justify-between gap-2.5">
          <div className="flex flex-wrap items-center gap-3">
            <h2 className="text-[15px] font-bold text-foreground tabular-nums">
              {viewMode === "calendar"
                ? `${yrDisp} 年 ${Number(moDisp)} 月总资产日历`
                : `总资产走势曲线 (${baseCcy})`}
            </h2>
            <span className="text-xs text-muted-foreground">
              {viewMode === "calendar"
                ? "主数字为当日总净资产，底部显示当日盈亏 / 收入 / 支出"
                : "对比总资产、投资总资产与资金账户总资产变化"}
            </span>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            {viewMode === "calendar" ? (
              <div className="flex items-center gap-1.5">
                <button
                  type="button"
                  onClick={() => setMonth((m) => shiftMonth(m, -1))}
                  aria-label="上一月"
                  className="ol-tool-btn h-8 px-2"
                >
                  <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>上一月</span>
                </button>
                <button
                  type="button"
                  onClick={() => setMonth(latestMonth)}
                  className="ol-tool-btn h-8 px-2.5"
                >
                  最新月
                </button>
                <button
                  type="button"
                  onClick={() => setMonth((m) => shiftMonth(m, 1))}
                  aria-label="下一月"
                  className="ol-tool-btn h-8 px-2"
                >
                  <span>下一月</span>
                  <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
                </button>
              </div>
            ) : null}

            <SegmentedControl
              ariaLabel="切换总资产日历与走势视图"
              value={viewMode}
              onChange={setViewMode}
              options={[
                { value: "calendar", label: "日历视图" },
                { value: "trend", label: "走势曲线" },
              ]}
            />
          </div>
        </div>

        <div ref={viewRef}>
          {viewMode === "calendar" ? (
            <NetWorthCalendarGrid
              month={month}
              monthPoints={monthPoints}
              pointMap={pointMap}
              selectedDate={activePoint?.date ?? null}
              onSelectDate={onSelectDate}
              privacyHidden={privacyHidden}
            />
          ) : (
            <NetWorthTrendChart
              points={points}
              activeMonth={month}
              selectedDate={activePoint?.date ?? null}
              onSelectDate={onSelectDate}
              baseCurrency={baseCcy}
              privacyHidden={privacyHidden}
            />
          )}
        </div>
      </section>

      {/* 底部选中日期全资产明细 */}
      <NetWorthDayDetail
        point={activePoint}
        baseCurrency={baseCcy}
        privacyHidden={privacyHidden}
        symbolToPositionId={symbolToPositionId}
        onOpenPositionDetail={onOpenPositionDetail}
      />
    </div>
  );
}

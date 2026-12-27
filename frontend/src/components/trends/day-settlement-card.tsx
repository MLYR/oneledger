"use client";
// 单日结算概览卡片：聚合当日盈亏滚动数值、交割日切换、区间堆叠柱图与持仓瀑布图。

import { useMemo, useState } from "react";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { DayHoldingWaterfall } from "@/components/trends/day-holding-waterfall";
import { DayStackedPnlChart } from "@/components/trends/day-stacked-pnl-chart";
import { RollingNumber } from "@/components/ui/rolling-number";
import { UiSelect } from "@/components/ui/ui-select";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";

interface DaySettlementCardProps {
  selectedPoint: TrendPointOut;
  recentPoints: TrendPointOut[];
  latestSettledDate?: string | null;
  onSelectDate: (d: string) => void;
  baseCurrency: string;
  symbolToPositionId: Record<string, string>;
  onOpenPositionDetail: (positionId: string) => void;
  privacyHidden: boolean;
}

export function DaySettlementCard({
  selectedPoint,
  recentPoints,
  latestSettledDate,
  onSelectDate,
  baseCurrency,
  symbolToPositionId,
  onOpenPositionDetail,
  privacyHidden,
}: DaySettlementCardProps) {
  const [showFullNote, setShowFullNote] = useState(false);

  const selectedIdx = useMemo(
    () => recentPoints.findIndex((p) => p.date === selectedPoint.date),
    [recentPoints, selectedPoint.date],
  );
  // 倒序供下拉优先展示最近交易日，QDII 待公布日隐藏未确定盈亏金额。
  const dateOptions = useMemo(
    () =>
      [...recentPoints].reverse().map((p) => ({
        value: p.date,
        label: `${p.date} (${
          p.settlement_status === "pending_qdii"
            ? "待公布"
            : formatSignedMaskedMoney(p.daily_pnl, privacyHidden)
        })`,
      })),
    [recentPoints, privacyHidden],
  );

  // 显式补齐正号，确保 RollingNumber 滚轮字符与涨跌色展示口径一致。
  const signedDailyPnl =
    !selectedPoint.daily_pnl.startsWith("-") && Number(selectedPoint.daily_pnl) > 0
      ? `+${selectedPoint.daily_pnl}`
      : selectedPoint.daily_pnl;

  return (
    <section className="grid grid-cols-1 gap-4 lg:grid-cols-[1.25fr_1fr]">
      <div className="ol-surface-card flex min-w-0 flex-col justify-between gap-4 p-5">
        <div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="flex flex-wrap items-center gap-2">
              <h2 className="text-[15.5px] font-bold text-foreground">
                当日收益 ({selectedPoint.date})
              </h2>
              <span
                className={
                  selectedPoint.settlement_status === "pending_qdii"
                    ? "ol-badge ol-badge-warn"
                    : selectedPoint.settlement_status === "intraday"
                      ? "ol-badge ol-badge-accent"
                      : "ol-badge ol-badge-ok"
                }
              >
                {selectedPoint.settlement_status === "pending_qdii"
                  ? "QDII 净值待公布"
                  : selectedPoint.settlement_status === "intraday"
                    ? "盘中估算"
                    : "已完整结算"}
              </span>
            </div>

            <div className="flex flex-wrap items-center gap-1.5 text-xs">
              <button
                type="button"
                disabled={selectedIdx <= 0}
                onClick={() => selectedIdx > 0 && onSelectDate(recentPoints[selectedIdx - 1].date)}
                aria-label="上一交易日"
                className="ol-tool-btn h-7 w-7 px-0 disabled:opacity-40"
              >
                <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
              </button>
              <UiSelect
                ariaLabel="切换交割日期"
                size="sm"
                value={selectedPoint.date}
                onValueChange={onSelectDate}
                options={dateOptions}
                className="min-w-[162px]"
                triggerClassName="h-7 font-mono tabular-nums"
              />
              <button
                type="button"
                disabled={selectedIdx < 0 || selectedIdx >= recentPoints.length - 1}
                onClick={() =>
                  selectedIdx >= 0 &&
                  selectedIdx < recentPoints.length - 1 &&
                  onSelectDate(recentPoints[selectedIdx + 1].date)
                }
                aria-label="下一交易日"
                className="ol-tool-btn h-7 w-7 px-0 disabled:opacity-40"
              >
                <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
              </button>
              {latestSettledDate && recentPoints.some((p) => p.date === latestSettledDate) ? (
                <button
                  type="button"
                  onClick={() => onSelectDate(latestSettledDate)}
                  className="ol-tool-btn h-7 px-2 text-[11px] text-accent-ink"
                >
                  最近结算
                </button>
              ) : null}
            </div>
          </div>

          <div className="mt-3 flex flex-wrap items-baseline gap-3">
            <span className={`text-3xl font-bold tracking-[-0.025em] tabular-nums ${pnlClass(selectedPoint.daily_pnl)}`}>
              <RollingNumber value={signedDailyPnl} hidden={privacyHidden} animateOnMount />
            </span>
            {selectedPoint.daily_pnl_pct ? (
              <span className={`ol-badge font-semibold tabular-nums ${pnlClass(selectedPoint.daily_pnl_pct)}`}>
                {formatSigned(selectedPoint.daily_pnl_pct)}%
              </span>
            ) : null}
            <span className="text-xs text-muted-foreground tabular-nums">
              组合市值 {formatMaskedMoney(selectedPoint.invest_total, privacyHidden)} {baseCurrency}
            </span>
            {selectedPoint.net_value_index ? (
              <span className="font-mono text-[11px] text-muted-foreground tabular-nums">
                指数 {formatGroupedDecimal(selectedPoint.net_value_index)}
              </span>
            ) : null}
          </div>

          {selectedPoint.note ? (
            <div className="ol-metric-well mt-3 p-3 text-xs leading-relaxed text-secondary-foreground">
              <p className={showFullNote ? "" : "line-clamp-2"}>{selectedPoint.note}</p>
              {selectedPoint.note.length > 90 ? (
                <button
                  type="button"
                  onClick={() => setShowFullNote((v) => !v)}
                  className="mt-1 font-semibold text-accent-ink hover:underline"
                >
                  {showFullNote ? "收起明细" : "展开完整交割说明"}
                </button>
              ) : null}
            </div>
          ) : null}
        </div>

        <DayStackedPnlChart
          points={recentPoints}
          selectedDate={selectedPoint.date}
          onSelectDate={onSelectDate}
          baseCurrency={baseCurrency}
          privacyHidden={privacyHidden}
        />
      </div>

      <DayHoldingWaterfall
        items={selectedPoint.items ?? []}
        settlementStatus={selectedPoint.settlement_status}
        symbolToPositionId={symbolToPositionId}
        onOpenPositionDetail={onOpenPositionDetail}
        privacyHidden={privacyHidden}
      />
    </section>
  );
}

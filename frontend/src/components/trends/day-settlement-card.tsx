"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { DayHoldingWaterfall } from "@/components/trends/day-holding-waterfall";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { RollingNumber } from "@/components/ui/rolling-number";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";
import { animateSvgBars } from "@/lib/motion";

interface DaySettlementCardProps {
  selectedPoint: TrendPointOut;
  recentPoints: TrendPointOut[];
  onSelectDate: (d: string) => void;
  baseCurrency: string;
  symbolToPositionId: Record<string, string>;
  onOpenPositionDetail: (positionId: string) => void;
  privacyHidden: boolean;
}

export function DaySettlementCard({
  selectedPoint,
  recentPoints,
  onSelectDate,
  baseCurrency,
  symbolToPositionId,
  onOpenPositionDetail,
  privacyHidden,
}: DaySettlementCardProps) {
  const [showFullNote, setShowFullNote] = useState(false);
  const leftRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const ribbonPoints = useMemo(() => recentPoints.slice(-20), [recentPoints]);
  const ribbonMaxAbs = useMemo(
    () => Math.max(...ribbonPoints.map((p) => Math.abs(Number(p.daily_pnl))), 1),
    [ribbonPoints],
  );

  const stockNum = Number(selectedPoint.stock_pnl ?? 0);
  const fundNum = Number(selectedPoint.fund_pnl ?? 0);
  const tugMax = Math.max(Math.abs(stockNum), Math.abs(fundNum), 1);

  useEffect(() => {
    animateSvgBars(leftRef.current, "[data-tug-bar]", "x");
    animateSvgBars(leftRef.current, "[data-ribbon-bar]", "y");
  }, [selectedPoint.date, ribbonPoints.length]);

  const signedDailyPnl =
    !selectedPoint.daily_pnl.startsWith("-") && Number(selectedPoint.daily_pnl) > 0
      ? `+${selectedPoint.daily_pnl}`
      : selectedPoint.daily_pnl;

  return (
    <section className="grid grid-cols-1 gap-4 lg:grid-cols-[1.25fr_1fr]">
      <div
        ref={leftRef}
        className="ol-surface-card flex flex-col justify-between gap-4 p-5"
        onMouseLeave={hideTooltip}
      >
        <div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <h2 className="text-[15.5px] font-bold text-foreground">
                {selectedPoint.date} 收益交割聚光灯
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
            {selectedPoint.net_value_index ? (
              <span className="font-mono text-xs text-muted-foreground tabular-nums">
                净值指数 {formatGroupedDecimal(selectedPoint.net_value_index)}
              </span>
            ) : null}
          </div>

          <div className="mt-3 flex flex-wrap items-baseline gap-3">
            <span
              className={`text-3xl font-bold tracking-[-0.025em] tabular-nums ${pnlClass(selectedPoint.daily_pnl)}`}
            >
              <RollingNumber value={signedDailyPnl} hidden={privacyHidden} animateOnMount />
            </span>
            {selectedPoint.daily_pnl_pct ? (
              <span
                className={`ol-badge font-semibold tabular-nums ${pnlClass(selectedPoint.daily_pnl_pct)}`}
              >
                {formatSigned(selectedPoint.daily_pnl_pct)}%
              </span>
            ) : null}
            <span className="text-xs text-muted-foreground tabular-nums">
              组合市值 {formatMaskedMoney(selectedPoint.invest_total, privacyHidden)} {baseCurrency}
            </span>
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

        {/* Bidirectional Stock vs Fund Tug-of-War */}
        <div className="space-y-2 border-t border-border pt-3 text-xs">
          <div className="flex items-center justify-between text-[11px] text-muted-foreground">
            <span className="font-semibold text-foreground">股 / 基盈亏拔河</span>
            <span>左亏 / 右盈</span>
          </div>
          {[
            { label: "A 股 / 股票", val: stockNum, str: selectedPoint.stock_pnl ?? "0.00" },
            { label: "QDII / 基金", val: fundNum, str: selectedPoint.fund_pnl ?? "0.00" },
          ].map((row) => {
            const pct = Math.min(48, (Math.abs(row.val) / tugMax) * 48);
            const isUp = row.val >= 0;
            const col = isUp ? "var(--pnl-up)" : "var(--pnl-down)";
            return (
              <div
                key={row.label}
                className="grid grid-cols-[84px_1fr_88px] items-center gap-2 rounded-[var(--radius-sm)] px-1 py-0.5 hover:bg-surface-subtle/50"
                onMouseEnter={(e) =>
                  showTooltip(
                    {
                      title: `${selectedPoint.date} · ${row.label}`,
                      rows: [
                        {
                          label: "类别贡献",
                          value: `${formatSignedMaskedMoney(row.str, privacyHidden)} ${baseCurrency}`,
                          color: col,
                          emphasis: true,
                        },
                      ],
                    },
                    e.clientX,
                    e.clientY,
                  )
                }
                onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                onMouseLeave={hideTooltip}
              >
                <span className="text-[11px] font-medium text-muted-foreground">{row.label}</span>
                <div className="relative h-2.5 rounded-full bg-surface-subtle">
                  <div className="absolute inset-y-0 left-1/2 w-px bg-border-strong" />
                  {row.val !== 0 ? (
                    <div
                      data-tug-bar
                      className="absolute inset-y-0 rounded-full"
                      style={{
                        left: isUp ? "50%" : `${50 - pct}%`,
                        width: `${Math.max(2, pct)}%`,
                        backgroundColor: col,
                        transformOrigin: isUp ? "left center" : "right center",
                      }}
                    />
                  ) : null}
                </div>
                <span className={`text-right font-semibold tabular-nums ${pnlClass(row.str)}`}>
                  {formatSignedMaskedMoney(row.str, privacyHidden)}
                </span>
              </div>
            );
          })}
        </div>

        {/* Trading Day Ribbon (Last 20 Days Proportional Mini Bars) */}
        {ribbonPoints.length > 0 ? (
          <div className="space-y-1.5 border-t border-border pt-3">
            <div className="flex items-center justify-between text-[11px] text-muted-foreground">
              <span className="font-semibold text-foreground">近 {ribbonPoints.length} 交易日快切色带</span>
              <span className="tabular-nums">点击柱条切换复盘日期</span>
            </div>
            <div className="flex h-12 items-end gap-1 rounded-[var(--radius-sm)] bg-surface-subtle/60 px-2 py-1.5">
              {ribbonPoints.map((pt) => {
                const vNum = Number(pt.daily_pnl);
                const hPct = Math.max(16, Math.round((Math.abs(vNum) / ribbonMaxAbs) * 100));
                const isSel = pt.date === selectedPoint.date;
                const isUp = vNum >= 0;
                const fill =
                  pt.settlement_status === "non_trading"
                    ? "var(--border-strong)"
                    : isUp
                      ? "var(--pnl-up)"
                      : "var(--pnl-down)";
                return (
                  <button
                    key={pt.date}
                    type="button"
                    aria-label={`切换至 ${pt.date}`}
                    onClick={() => onSelectDate(pt.date)}
                    onMouseEnter={(e) =>
                      showTooltip(
                        {
                          title: pt.date,
                          subtitle:
                            pt.settlement_status === "pending_qdii"
                              ? "QDII 待公布"
                              : pt.settlement_status === "intraday"
                                ? "盘中估算"
                                : "已结算",
                          rows: [
                            {
                              label: "当日盈亏",
                              value: formatSignedMaskedMoney(pt.daily_pnl, privacyHidden),
                              color: fill,
                              emphasis: true,
                            },
                            ...(pt.daily_pnl_pct
                              ? [{ label: "日收益率", value: `${formatSigned(pt.daily_pnl_pct)}%` }]
                              : []),
                          ],
                          footer: "点击立即切换",
                        },
                        e.clientX,
                        e.clientY,
                      )
                    }
                    onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                    onMouseLeave={hideTooltip}
                    className={`group flex h-full flex-1 items-end justify-center rounded-[2px] px-[1px] transition-opacity ${
                      isSel ? "bg-accent-soft ring-1 ring-primary" : "hover:opacity-80"
                    }`}
                  >
                    <span
                      data-ribbon-bar
                      className="block w-full rounded-[2px]"
                      style={{
                        height: `${hPct}%`,
                        backgroundColor: fill,
                        opacity: isSel ? 1 : 0.72,
                        transformOrigin: "bottom center",
                      }}
                    />
                  </button>
                );
              })}
            </div>
          </div>
        ) : null}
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

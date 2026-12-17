"use client";

import { useState } from "react";
import { BarChart3 } from "lucide-react";
import { trimTrailingZeros } from "@/components/investments/positions-table";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type { PositionDailyPnlPoint, PositionPricePoint } from "@/lib/api/investments";
import { formatGroupedDecimal, formatSignedMaskedMoney } from "@/lib/format";

interface PositionPriceChartProps {
  priceSeries: PositionPricePoint[];
  dailyPnlSeries: PositionDailyPnlPoint[];
  avgCost: string;
  currency: string;
  privacyHidden: boolean;
}

export function PositionPriceChart({
  priceSeries,
  dailyPnlSeries,
  avgCost,
  currency,
  privacyHidden,
}: PositionPriceChartProps) {
  const [tab, setTab] = useState<"price" | "pnl">("price");
  const costNum = Number(avgCost);

  const renderPriceChart = () => {
    if (priceSeries.length < 2) {
      return (
        <EmptyState
          icon={BarChart3}
          title="暂无足够历史价格曲线"
          description="可点击右上角或每日统计页「回补行情」拉取历史日线。"
          compact
        />
      );
    }

    const width = 620;
    const height = 210;
    const padLeft = 64;
    const padRight = 20;
    const padTop = 18;
    const padBottom = 26;
    const plotW = width - padLeft - padRight;
    const plotH = height - padTop - padBottom;

    const vals = priceSeries.map((p) => Number(p.close_price));
    const allNums = Number.isFinite(costNum) && costNum > 0 ? [...vals, costNum] : vals;
    const minVal = Math.min(...allNums);
    const maxVal = Math.max(...allNums);
    const span = maxVal - minVal || 1;

    const coords = priceSeries.map((p, idx) => {
      const x = padLeft + (idx / (priceSeries.length - 1)) * plotW;
      const y = padTop + plotH - ((Number(p.close_price) - minVal) / span) * plotH;
      return { x, y, pt: p };
    });

    const linePath = coords
      .map((c, idx) => `${idx === 0 ? "M" : "L"} ${c.x.toFixed(1)} ${c.y.toFixed(1)}`)
      .join(" ");
    const baselineY = (padTop + plotH).toFixed(1);
    const areaPath = `${linePath} L ${coords[coords.length - 1].x.toFixed(1)} ${baselineY} L ${coords[0].x.toFixed(1)} ${baselineY} Z`;

    const showCostLine = Number.isFinite(costNum) && costNum > 0;
    const costY = showCostLine
      ? padTop + plotH - ((costNum - minVal) / span) * plotH
      : null;

    const lastPrice = vals[vals.length - 1];
    const strokeCol =
      showCostLine && lastPrice >= costNum
        ? "var(--pnl-up)"
        : showCostLine
          ? "var(--pnl-down)"
          : "var(--primary)";

    return (
      <div className="space-y-1.5">
        <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground">
          <span className="tabular-nums">
            {priceSeries.length} 个交易日收盘 ({currency}) · 虚线为持仓成本线{" "}
            {formatGroupedDecimal(trimTrailingZeros(avgCost, 2))}
          </span>
        </div>

        <svg viewBox={`0 0 ${width} ${height}`} className="h-48 w-full" role="img" aria-label="价格与成本线走势">
          <defs>
            <linearGradient id="ol-pos-price-area" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor={strokeCol} stopOpacity="0.20" />
              <stop offset="100%" stopColor={strokeCol} stopOpacity="0.01" />
            </linearGradient>
          </defs>

          {[maxVal, (maxVal + minVal) / 2, minVal].map((tick, idx) => {
            const ty = padTop + (idx * plotH) / 2;
            return (
              <g key={idx}>
                <line
                  x1={padLeft}
                  y1={ty}
                  x2={width - padRight}
                  y2={ty}
                  stroke="var(--border)"
                  strokeWidth="1"
                  strokeDasharray="3 3"
                />
                <text
                  x={padLeft - 8}
                  y={ty + 4}
                  textAnchor="end"
                  fill="var(--muted-foreground)"
                  fontSize="10.5"
                  className="tabular-nums"
                >
                  {tick.toFixed(tick >= 10 ? 2 : 4)}
                </text>
              </g>
            );
          })}

          <path d={areaPath} fill="url(#ol-pos-price-area)" />
          <path d={linePath} fill="none" stroke={strokeCol} strokeWidth="2.1" />

          {costY !== null ? (
            <g>
              <line
                x1={padLeft}
                y1={costY}
                x2={width - padRight}
                y2={costY}
                stroke="var(--warning)"
                strokeWidth="1.4"
                strokeDasharray="5 4"
              />
              <text
                x={width - padRight}
                y={Math.max(padTop + 10, costY - 4)}
                textAnchor="end"
                fill="var(--warning)"
                fontSize="10"
                fontWeight="600"
                className="tabular-nums"
              >
                成本 {trimTrailingZeros(avgCost, 2)}
              </text>
            </g>
          ) : null}

          <text
            x={padLeft}
            y={height - 5}
            textAnchor="start"
            fill="var(--muted-foreground)"
            fontSize="10.5"
            className="tabular-nums"
          >
            {priceSeries[0].trade_date}
          </text>
          <text
            x={width - padRight}
            y={height - 5}
            textAnchor="end"
            fill="var(--muted-foreground)"
            fontSize="10.5"
            className="tabular-nums"
          >
            {priceSeries[priceSeries.length - 1].trade_date}
          </text>
        </svg>
      </div>
    );
  };

  const renderPnlChart = () => {
    if (dailyPnlSeries.length === 0) {
      return (
        <EmptyState
          icon={BarChart3}
          title="暂无逐日盈亏归因数据"
          description="累计真实结算天数或导入历史后将显示单日盈亏柱与累计收益曲线。"
          compact
        />
      );
    }

    const width = 620;
    const height = 210;
    const padLeft = 64;
    const padRight = 20;
    const padTop = 18;
    const padBottom = 26;
    const plotW = width - padLeft - padRight;
    const plotH = height - padTop - padBottom;

    const pnls = dailyPnlSeries.map((d) => Number(d.daily_pnl));
    const maxAbs = Math.max(...pnls.map((v) => Math.abs(v)), 1);
    const zeroY = padTop + plotH / 2;
    const barW = Math.max(4, Math.min(22, plotW / dailyPnlSeries.length - 3));

    return (
      <div className="space-y-1.5">
        <div className="text-[11px] text-muted-foreground">
          零轴以上盈利，零轴以下亏损（最新累计{" "}
          <strong className="text-foreground tabular-nums">
            {formatSignedMaskedMoney(
              dailyPnlSeries[dailyPnlSeries.length - 1].cumulative_pnl,
              privacyHidden,
            )}
          </strong>
          ）
        </div>
        <svg viewBox={`0 0 ${width} ${height}`} className="h-48 w-full" role="img" aria-label="单日盈亏分布">
          <line
            x1={padLeft}
            y1={zeroY}
            x2={width - padRight}
            y2={zeroY}
            stroke="var(--border-strong)"
            strokeWidth="1"
          />
          <text
            x={padLeft - 8}
            y={padTop + 6}
            textAnchor="end"
            fill="var(--muted-foreground)"
            fontSize="10"
            className="tabular-nums"
          >
            {privacyHidden ? "****" : `+${maxAbs.toFixed(0)}`}
          </text>
          <text
            x={padLeft - 8}
            y={zeroY + 4}
            textAnchor="end"
            fill="var(--muted-foreground)"
            fontSize="10"
          >
            0
          </text>
          <text
            x={padLeft - 8}
            y={padTop + plotH}
            textAnchor="end"
            fill="var(--muted-foreground)"
            fontSize="10"
            className="tabular-nums"
          >
            {privacyHidden ? "****" : `-${maxAbs.toFixed(0)}`}
          </text>

          {dailyPnlSeries.map((pt, idx) => {
            const val = Number(pt.daily_pnl);
            const h = (Math.abs(val) / maxAbs) * (plotH / 2 - 4);
            const x =
              dailyPnlSeries.length === 1
                ? padLeft + plotW / 2 - barW / 2
                : padLeft + (idx / (dailyPnlSeries.length - 1)) * (plotW - barW);
            const y = val >= 0 ? zeroY - h : zeroY;
            const fill = val >= 0 ? "var(--pnl-up)" : "var(--pnl-down)";
            return (
              <rect
                key={pt.date}
                x={x}
                y={y}
                width={barW}
                height={Math.max(2, h)}
                rx="2"
                fill={fill}
              >
                <title>{`${pt.date}: ${formatSignedMaskedMoney(pt.daily_pnl, privacyHidden)}`}</title>
              </rect>
            );
          })}

          <text
            x={padLeft}
            y={height - 5}
            textAnchor="start"
            fill="var(--muted-foreground)"
            fontSize="10.5"
            className="tabular-nums"
          >
            {dailyPnlSeries[0].date}
          </text>
          <text
            x={width - padRight}
            y={height - 5}
            textAnchor="end"
            fill="var(--muted-foreground)"
            fontSize="10.5"
            className="tabular-nums"
          >
            {dailyPnlSeries[dailyPnlSeries.length - 1].date}
          </text>
        </svg>
      </div>
    );
  };

  return (
    <div className="space-y-3">
      <div className="flex items-center justify-between gap-2">
        <span className="text-xs font-bold text-foreground">走势分析</span>
        <SegmentedControl
          ariaLabel="单持仓图表模式"
          value={tab}
          onChange={setTab}
          options={[
            { value: "price", label: "价格/成本线" },
            { value: "pnl", label: "单日盈亏柱" },
          ]}
        />
      </div>
      {tab === "price" ? renderPriceChart() : renderPnlChart()}
    </div>
  );
}

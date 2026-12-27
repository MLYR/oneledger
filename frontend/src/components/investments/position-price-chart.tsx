"use client";
// 单持仓走势图表：支持纯 SVG 价格/成本均线图与零轴双向单日盈亏柱状图，附 GSAP 动效与十字提示。

import { useEffect, useRef, useState } from "react";
import { BarChart3 } from "lucide-react";
import { trimTrailingZeros } from "@/components/investments/positions-table";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type { PositionDailyPnlPoint, PositionPricePoint } from "@/lib/api/investments";
import { formatGroupedDecimal, formatSignedMaskedMoney } from "@/lib/format";
import { animateSvgBars, animateSvgLineDraw } from "@/lib/motion";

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
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const pricePathRef = useRef<SVGPathElement | null>(null);
  const priceAreaRef = useRef<SVGPathElement | null>(null);
  const pnlSvgRef = useRef<SVGSVGElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();
  const costNum = Number(avgCost);

  useEffect(() => {
    setHoverIdx(null);
    hideTooltip();
    if (tab === "price" && priceSeries.length >= 2) {
      animateSvgLineDraw(pricePathRef.current, priceAreaRef.current, 0.72);
    } else if (tab === "pnl" && dailyPnlSeries.length > 0) {
      animateSvgBars(pnlSvgRef.current, "[data-pos-pnl-bar]", "y");
    }
  }, [tab, priceSeries, dailyPnlSeries, hideTooltip]);

  const renderPriceChart = () => {
    if (priceSeries.length < 2) {
      return (
        <EmptyState
          icon={BarChart3}
          title="暂无足够历史价格曲线"
          description="可点击右上角或统计页「回补行情」拉取历史日线。"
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

    const hovered = hoverIdx !== null ? coords[hoverIdx] : null;

    function handlePriceHover(clientX: number, clientY: number, svgEl: SVGSVGElement) {
      // 按 viewBox 宽度比例反算 SVG 横坐标，兼容响应式缩放后的鼠标吸附索引
      const rect = svgEl.getBoundingClientRect();
      if (!rect.width) return;
      const svgX = ((clientX - rect.left) / rect.width) * width;
      const ratio = Math.min(1, Math.max(0, (svgX - padLeft) / plotW));
      const idx = Math.round(ratio * (coords.length - 1));
      const item = coords[idx];
      if (!item) return;
      setHoverIdx(idx);
      const diffPct =
        showCostLine && costNum > 0
          ? (((Number(item.pt.close_price) - costNum) / costNum) * 100).toFixed(2)
          : null;
      showTooltip(
        {
          title: item.pt.trade_date,
          subtitle: `收盘走势 (${currency})`,
          rows: [
            {
              label: "收盘净值/股价",
              value: `${formatGroupedDecimal(trimTrailingZeros(item.pt.close_price, 4))} ${currency}`,
              color: strokeCol,
              emphasis: true,
            },
            ...(showCostLine
              ? [
                  {
                    label: "持仓均价",
                    value: `${formatGroupedDecimal(trimTrailingZeros(avgCost, 4))} ${currency}`,
                    color: "var(--warning)",
                  },
                ]
              : []),
            ...(diffPct !== null
              ? [
                  {
                    label: "相对成本",
                    value: `${Number(diffPct) > 0 ? `+${diffPct}` : diffPct}%`,
                    color: Number(diffPct) >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
                  },
                ]
              : []),
          ],
        },
        clientX,
        clientY,
      );
      moveTooltip(clientX, clientY);
    }

    return (
      <div className="space-y-1.5">
        <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground">
          <span className="tabular-nums">
            {priceSeries.length} 个交易日收盘 ({currency}) · 虚线为持仓成本线{" "}
            {formatGroupedDecimal(trimTrailingZeros(avgCost, 2))}
          </span>
        </div>

        <svg
          viewBox={`0 0 ${width} ${height}`}
          className="h-48 w-full cursor-crosshair"
          role="img"
          aria-label="价格与成本线走势"
          onMouseMove={(e) => handlePriceHover(e.clientX, e.clientY, e.currentTarget)}
          onMouseLeave={() => {
            setHoverIdx(null);
            hideTooltip();
          }}
        >
          <defs>
            <linearGradient id="ol-pos-price-area" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor={strokeCol} stopOpacity="0.22" />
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

          <path ref={priceAreaRef} d={areaPath} fill="url(#ol-pos-price-area)" />
          <path ref={pricePathRef} d={linePath} fill="none" stroke={strokeCol} strokeWidth="2.1" />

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

          {hovered ? (
            <g className="pointer-events-none">
              <line
                x1={hovered.x}
                y1={padTop}
                x2={hovered.x}
                y2={padTop + plotH}
                stroke="var(--border-strong)"
                strokeWidth="1"
                strokeDasharray="3 3"
              />
              <circle
                cx={hovered.x}
                cy={hovered.y}
                r={4.5}
                fill={strokeCol}
                stroke="var(--surface)"
                strokeWidth="2"
              />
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
        <svg
          ref={pnlSvgRef}
          viewBox={`0 0 ${width} ${height}`}
          className="h-48 w-full"
          role="img"
          aria-label="单日盈亏分布"
          onMouseLeave={() => {
            setHoverIdx(null);
            hideTooltip();
          }}
        >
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
            const slotW = plotW / Math.max(dailyPnlSeries.length, 1);
            const slotX = padLeft + idx * slotW;
            const x = slotX + (slotW - barW) / 2;
            const y = val >= 0 ? zeroY - h : zeroY;
            const fill = val >= 0 ? "var(--pnl-up)" : "var(--pnl-down)";
            const isHovered = hoverIdx === idx;
            return (
              <g
                key={pt.date}
                className="cursor-pointer"
                onMouseEnter={(e) => {
                  setHoverIdx(idx);
                  showTooltip(
                    {
                      title: pt.date,
                      subtitle: "单标的每日盈亏",
                      rows: [
                        {
                          label: "当日盈亏",
                          value: formatSignedMaskedMoney(pt.daily_pnl, privacyHidden),
                          color: fill,
                          emphasis: true,
                        },
                        {
                          label: "累计盈亏",
                          value: formatSignedMaskedMoney(pt.cumulative_pnl, privacyHidden),
                        },
                      ],
                    },
                    e.clientX,
                    e.clientY,
                  );
                }}
                onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                onMouseLeave={() => {
                  setHoverIdx(null);
                  hideTooltip();
                }}
              >
                {/* 整列全高透明热区，确保极矮柱体也能稳定触发悬浮提示 */}
                <rect
                  x={slotX}
                  y={padTop}
                  width={slotW}
                  height={plotH}
                  rx="2"
                  pointerEvents="all"
                  fill={isHovered ? "var(--accent-soft)" : "transparent"}
                  opacity={isHovered ? 0.45 : 0}
                />
                <rect
                  data-pos-pnl-bar
                  x={x}
                  y={y}
                  width={barW}
                  height={Math.max(2, h)}
                  rx="2"
                  fill={fill}
                  opacity={hoverIdx === null || isHovered ? 1 : 0.45}
                  style={{ transformOrigin: `${x + barW / 2}px ${zeroY}px` }}
                  className="pointer-events-none transition-opacity"
                />
              </g>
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

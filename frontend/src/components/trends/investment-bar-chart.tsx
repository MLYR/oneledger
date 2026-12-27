"use client";
// 投资单日净盈亏/收益率双向柱图：按零轴分色并支持整列点击切换交割日，同时透出周期分组柱图。

import { useEffect, useRef, useState } from "react";
import gsap from "gsap";
import { BarChart3 } from "lucide-react";
import { formatSigned } from "@/components/investments/positions-table";
import {
  InvestmentGroupedPeriodBarChart,
  niceHalfStep,
} from "@/components/trends/investment-grouped-bar-chart";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatSignedMaskedMoney } from "@/lib/format";
import { prefersReducedMotion } from "@/lib/motion";

export { InvestmentGroupedPeriodBarChart };

export function InvestmentDailyBarChart({
  points,
  isRate,
  selectedDate,
  onSelectDate,
  privacyHidden,
}: {
  points: TrendPointOut[];
  isRate: boolean;
  selectedDate: string | null;
  onSelectDate: (d: string) => void;
  privacyHidden: boolean;
}) {
  const svgRef = useRef<SVGSVGElement | null>(null);
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  useEffect(() => {
    setHoverIdx(null);
    const svg = svgRef.current;
    if (!svg || points.length === 0 || prefersReducedMotion()) return;
    const ctx = gsap.context(() => {
      const bars = svg.querySelectorAll<SVGRectElement>("[data-daily-bar]");
      if (!bars.length) return;
      // 正收益柱从底边、负收益柱从顶边以 scaleY=0 展开，保持从零轴生长的视觉锚点。
      gsap.from(bars, {
        scaleY: 0,
        transformOrigin: (_i: number, el: SVGElement) =>
          el.getAttribute("data-dir") === "up" ? "50% 100%" : "50% 0%",
        duration: 0.42,
        stagger: 0.024,
        ease: "power3.out",
        clearProps: "transform",
      });
    }, svg);
    return () => ctx.revert();
  }, [points, isRate]);

  if (points.length === 0) {
    return <EmptyState icon={BarChart3} title="暂无单日盈亏分布" compact />;
  }

  const W = 560;
  const H = 250;
  const padL = 58;
  const padR = 18;
  const padT = 22;
  const padB = 34;
  const plotW = W - padL - padR;
  const plotH = H - padT - padB;
  const zeroY = padT + plotH / 2;

  const vals = points.map((d) =>
    isRate ? Number(d.daily_pnl_pct ?? 0) : Number(d.daily_pnl),
  );
  const rawMax = Math.max(...vals.map(Math.abs), isRate ? 1.5 : 200) * 1.15;
  const maxAbs = niceHalfStep(rawMax);
  const slotW = plotW / Math.max(points.length, 1);
  const barW = Math.min(28, Math.max(8, slotW * 0.58));
  const maxTicks = 6;
  const stepLabel = Math.max(1, Math.ceil(points.length / maxTicks));

  return (
    <svg
      ref={svgRef}
      viewBox={`0 0 ${W} ${H}`}
      className="h-[240px] w-full overflow-visible"
      role="img"
      aria-label="单日盈亏分布图"
      onMouseLeave={() => {
        setHoverIdx(null);
        hideTooltip();
      }}
    >
      {[-1, -0.5, 0, 0.5, 1].map((r) => {
        const y = zeroY - r * (plotH / 2);
        const v = r * maxAbs;
        const lbl =
          privacyHidden && !isRate && r !== 0
            ? "****"
            : isRate
              ? `${v > 0 ? "+" : ""}${v.toFixed(1)}%`
              : `${v > 0 ? "+" : ""}${formatGroupedDecimal(Math.round(v).toString())}`;
        return (
          <g key={r}>
            <line
              x1={padL}
              y1={y}
              x2={W - padR}
              y2={y}
              stroke={r === 0 ? "var(--border-strong)" : "var(--border)"}
              strokeWidth={r === 0 ? 1.2 : 1}
              strokeDasharray={r === 0 ? undefined : "3 3"}
            />
            <text
              x={padL - 8}
              y={y + 4}
              textAnchor="end"
              fill="var(--muted-foreground)"
              fontSize="11"
              className="font-mono tabular-nums"
            >
              {lbl}
            </text>
          </g>
        );
      })}

      {points.map((d, i) => {
        const val = vals[i];
        const cx = padL + slotW * (i + 0.5);
        const h = Math.max(3, (Math.abs(val) / maxAbs) * (plotH / 2));
        const isGain = val >= 0;
        const y = isGain ? zeroY - h : zeroY;
        const color = isGain ? "var(--pnl-up)" : "var(--pnl-down)";
        const isSel = d.date === selectedDate;
        const isHover = hoverIdx === i;
        // 末尾前若距离最后一个日期标签过近则跳过，避免横轴文字重叠。
        const showLabel =
          (i === 0 || i === points.length - 1 || i % stepLabel === 0) &&
          !(i > 0 && i < points.length - 1 && points.length - 1 - i < stepLabel * 0.55);

        return (
          <g
            key={d.date}
            className="cursor-pointer"
            onClick={() => {
              hideTooltip();
              onSelectDate(d.date);
            }}
            onMouseEnter={(e) => {
              setHoverIdx(i);
              showTooltip(
                {
                  title: d.date,
                  subtitle:
                    d.settlement_status === "pending_qdii"
                      ? "QDII 待公布"
                      : d.settlement_status === "intraday"
                        ? "盘中估算"
                        : "已结算交易日",
                  rows: [
                    {
                      label: "总盈亏",
                      value: `${formatSignedMaskedMoney(d.daily_pnl, privacyHidden)}${
                        d.daily_pnl_pct ? ` (${formatSigned(d.daily_pnl_pct)}%)` : ""
                      }`,
                      color,
                      emphasis: true,
                    },
                    {
                      label: "A股/股票",
                      value: formatSignedMaskedMoney(d.stock_pnl, privacyHidden),
                      color: "var(--chart-1)",
                    },
                    {
                      label: "QDII/基金",
                      value: formatSignedMaskedMoney(d.fund_pnl, privacyHidden),
                      color: "var(--chart-2)",
                    },
                    {
                      label: "加密资产",
                      value: formatSignedMaskedMoney(d.crypto_pnl ?? "0.00", privacyHidden),
                      color: "var(--chart-6)",
                    },
                  ],
                  footer: "点击选中该交易日",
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
            {/* 整列全高透明热区接收悬停与点击，避免小幅度矮柱难以选中 */}
            <rect
              x={padL + slotW * i}
              y={padT}
              width={slotW}
              height={plotH}
              rx={4}
              pointerEvents="all"
              fill={isHover || isSel ? "var(--accent-soft)" : "transparent"}
              opacity={isHover ? 0.5 : isSel ? 0.3 : 0}
            />
            <rect
              data-daily-bar
              data-dir={isGain ? "up" : "down"}
              x={cx - barW / 2}
              y={y}
              width={barW}
              height={h}
              rx={3}
              fill={color}
              opacity={hoverIdx === null || isHover || isSel ? 1 : 0.45}
              stroke={isSel ? "var(--primary)" : "none"}
              strokeWidth={isSel ? 2 : 0}
              className="pointer-events-none transition-opacity"
            />
            {showLabel ? (
              <text
                x={cx}
                y={H - 8}
                textAnchor="middle"
                fill={isSel ? "var(--accent-ink)" : "var(--muted-foreground)"}
                fontWeight={isSel ? 700 : 500}
                fontSize="11"
                className="pointer-events-none font-mono tabular-nums"
              >
                {d.date.slice(5)}
              </text>
            ) : null}
          </g>
        );
      })}
    </svg>
  );
}

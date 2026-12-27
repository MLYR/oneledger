"use client";
// 投资周期汇总分组柱图：按周/月/年并列展示总盈亏、A股、QDII 与加密资产四柱对比。

import { useEffect, useRef, useState } from "react";
import gsap from "gsap";
import { BarChart3 } from "lucide-react";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import type { PeriodSummaryItem } from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatSignedMaskedMoney } from "@/lib/format";
import { prefersReducedMotion } from "@/lib/motion";

// 为对称正负双半轴计算 1/2/5 倍数规整上限，确保 [-1, -0.5, 0, 0.5, 1] 五档刻度整洁。
export function niceHalfStep(rawMax: number): number {
  const rough = Math.max(rawMax, 1e-6) / 2;
  const pow10 = Math.pow(10, Math.floor(Math.log10(rough)));
  const frac = rough / pow10;
  let m = 10;
  if (frac <= 1.2) m = 1;
  else if (frac <= 2.2) m = 2;
  else if (frac <= 5.2) m = 5;
  return m * pow10 * 2;
}

export function InvestmentGroupedPeriodBarChart({
  summaries,
  privacyHidden,
}: {
  summaries: PeriodSummaryItem[];
  privacyHidden: boolean;
}) {
  const svgRef = useRef<SVGSVGElement | null>(null);
  const [hoverGroup, setHoverGroup] = useState<number | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  // 接口返回周期列表默认为新到旧，绘图前反转为从左到右的时间正序。
  const buckets = [...summaries].reverse();

  useEffect(() => {
    setHoverGroup(null);
    const svg = svgRef.current;
    if (!svg || buckets.length === 0 || prefersReducedMotion()) return;
    const ctx = gsap.context(() => {
      const bars = svg.querySelectorAll<SVGRectElement>("[data-period-bar]");
      if (!bars.length) return;
      gsap.from(bars, {
        scaleY: 0,
        transformOrigin: (_i: number, el: SVGElement) =>
          el.getAttribute("data-dir") === "up" ? "50% 100%" : "50% 0%",
        duration: 0.42,
        stagger: 0.03,
        ease: "power3.out",
        clearProps: "transform",
      });
    }, svg);
    return () => ctx.revert();
  }, [buckets.length, summaries]);

  if (buckets.length === 0) {
    return <EmptyState icon={BarChart3} title="暂无周期对比数据" compact />;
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

  const groups = buckets.map((b) => ({
    period: b.period,
    days: b.trading_days,
    winRate: b.win_rate_pct,
    series: [
      { name: "总盈亏", val: Number(b.total_pnl), raw: b.total_pnl, color: "var(--foreground)" },
      { name: "A股", val: Number(b.stock_pnl), raw: b.stock_pnl, color: "var(--chart-1)" },
      { name: "QDII", val: Number(b.fund_pnl), raw: b.fund_pnl, color: "var(--chart-2)" },
      {
        name: "加密资产",
        val: Number(b.crypto_pnl ?? "0"),
        raw: b.crypto_pnl ?? "0.00",
        color: "var(--chart-6)",
      },
    ],
  }));

  const allVals = groups.flatMap((g) => g.series.map((s) => Math.abs(s.val)));
  const maxAbs = niceHalfStep(Math.max(...allVals, 200) * 1.15);
  const slotW = plotW / Math.max(groups.length, 1);
  const barW = Math.min(20, Math.max(6, (slotW - 26) / 4));

  return (
    <svg
      ref={svgRef}
      viewBox={`0 0 ${W} ${H}`}
      className="h-[240px] w-full overflow-visible"
      role="img"
      aria-label="周期盈亏三柱分组图"
      onMouseLeave={() => {
        setHoverGroup(null);
        hideTooltip();
      }}
    >
      {[-1, -0.5, 0, 0.5, 1].map((r) => {
        const y = zeroY - r * (plotH / 2);
        const v = r * maxAbs;
        const lbl =
          privacyHidden && r !== 0
            ? "****"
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

      {groups.map((g, gi) => {
        const cx = padL + slotW * (gi + 0.5);
        const gap = 3;
        const totalW = barW * g.series.length + gap * (g.series.length - 1);
        const startX = cx - totalW / 2;
        const isHover = hoverGroup === gi;

        return (
          <g
            key={g.period}
            className="cursor-pointer"
            onMouseEnter={(e) => {
              setHoverGroup(gi);
              showTooltip(
                {
                  title: g.period,
                  subtitle: `包含 ${g.days} 个交易日${g.winRate ? ` · 胜率 ${g.winRate}%` : ""}`,
                  rows: g.series.map((s) => ({
                    label: s.name,
                    value: formatSignedMaskedMoney(s.raw, privacyHidden),
                    color: s.color,
                    emphasis: s.name === "总盈亏",
                  })),
                },
                e.clientX,
                e.clientY,
              );
            }}
            onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
            onMouseLeave={() => {
              setHoverGroup(null);
              hideTooltip();
            }}
          >
            {/* 整组全高透明热区覆盖四柱及间隙，避免鼠标在柱间移动时 Tooltip 频繁闪烁 */}
            <rect
              x={padL + slotW * gi}
              y={padT}
              width={slotW}
              height={plotH}
              pointerEvents="all"
              fill="var(--accent-soft)"
              opacity={isHover ? 0.35 : 0}
              rx={4}
            />
            {g.series.map((s, si) => {
              const x = startX + si * (barW + gap);
              const h = Math.max(3, (Math.abs(s.val) / maxAbs) * (plotH / 2));
              const isUp = s.val >= 0;
              const y = isUp ? zeroY - h : zeroY;
              return (
                <rect
                  key={s.name}
                  data-period-bar
                  data-dir={isUp ? "up" : "down"}
                  x={x}
                  y={y}
                  width={barW}
                  height={h}
                  rx={3}
                  fill={s.color}
                  opacity={hoverGroup === null || isHover ? 1 : 0.45}
                  className="pointer-events-none"
                />
              );
            })}
            <text
              x={cx}
              y={H - 8}
              textAnchor="middle"
              fill="var(--secondary-foreground)"
              fontSize="11"
              fontWeight="600"
              className="pointer-events-none tabular-nums"
            >
              {g.period}
            </text>
          </g>
        );
      })}
    </svg>
  );
}

"use client";

import { useEffect, useRef, useState } from "react";
import { PieChart } from "lucide-react";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import {
  ASSET_CLASS_PALETTE,
  ASSET_STRUCTURE_COLORS,
  CHART_SERIES_COLORS,
  type KnownAssetClass,
} from "@/lib/chart-palette";
import { formatMaskedMoney, isZeroAmount } from "@/lib/format";
import { animateDonutSweep } from "@/lib/motion";

interface AllocationSlice {
  category: string;
  label: string;
  amount: string;
  ratio: string;
}

interface AllocationDonutProps {
  items: AllocationSlice[];
  totalAssets: string;
  liabilityTotal?: string;
  baseCurrency: string;
  privacyHidden: boolean;
}

const CHART_COLORS = CHART_SERIES_COLORS;

/**
 * Theme-aware SVG Donut Chart bound dynamically to --chart-1..5 CSS variables,
 * enhanced with GSAP radial sweep and floating pointer tooltip.
 */
export function AllocationDonut({
  items,
  totalAssets,
  liabilityTotal,
  baseCurrency,
  privacyHidden,
}: AllocationDonutProps) {
  const svgRef = useRef<SVGSVGElement | null>(null);
  const [hoveredCat, setHoveredCat] = useState<string | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  useEffect(() => {
    animateDonutSweep(svgRef.current, "[data-donut-arc]");
  }, [items]);

  if (items.length === 0) {
    return (
      <div className="mt-4">
        <EmptyState
          icon={PieChart}
          title="暂无资产分布数据"
          description="添加账户余额或持仓后将自动生成大类配置环形图。"
          compact
        />
      </div>
    );
  }

  const radius = 54;
  const circumference = 2 * Math.PI * radius;
  let offset = 0;

  function resolveSliceColor(category: string, idx: number): string {
    if (category === "cash") return ASSET_STRUCTURE_COLORS.cash;
    const key = category.toUpperCase() as KnownAssetClass;
    if (key in ASSET_CLASS_PALETTE) {
      return ASSET_CLASS_PALETTE[key].color;
    }
    return CHART_COLORS[idx % CHART_COLORS.length];
  }

  const segments = items.map((item, idx) => {
    const ratio = Math.min(1, Math.max(0, Number(item.ratio)));
    const dash = ratio * circumference;
    const seg = {
      ...item,
      color: resolveSliceColor(item.category, idx),
      dash,
      offset,
      pct: ratio * 100,
    };
    offset += dash;
    return seg;
  });

  function emitTooltip(seg: (typeof segments)[number], clientX: number, clientY: number) {
    showTooltip(
      {
        title: seg.label,
        subtitle: `资产配置占比 (${baseCurrency})`,
        rows: [
          {
            label: "折合市值",
            value: `${formatMaskedMoney(seg.amount, privacyHidden)} ${baseCurrency}`,
            color: seg.color,
            emphasis: true,
          },
          {
            label: "占总资产",
            value: `${seg.pct.toFixed(1)}%`,
          },
        ],
      },
      clientX,
      clientY,
    );
  }

  const topSegment = segments.reduce(
    (best, cur) => (cur.pct > best.pct ? cur : best),
    segments[0],
  );
  const activeSegment = hoveredCat
    ? (segments.find((s) => s.category === hoveredCat) ?? topSegment)
    : topSegment;
  const hasLiability = !isZeroAmount(liabilityTotal);

  return (
    <div className="mt-4 flex flex-1 flex-col justify-center gap-5 sm:flex-row sm:items-center">
      <div className="relative h-40 w-40 shrink-0">
        <svg
          ref={svgRef}
          viewBox="0 0 140 140"
          className="h-full w-full -rotate-90"
          role="img"
          aria-label="资产大类环形图"
          onMouseLeave={() => {
            setHoveredCat(null);
            hideTooltip();
          }}
        >
          <circle
            cx="70"
            cy="70"
            r={radius}
            fill="none"
            stroke="var(--surface-subtle)"
            strokeWidth="13"
          />
          {segments.map((seg) => {
            const active = hoveredCat === seg.category;
            const dimmed = hoveredCat !== null && !active;
            return (
              <circle
                key={seg.category}
                data-donut-arc
                cx="70"
                cy="70"
                r={radius}
                fill="none"
                stroke={seg.color}
                strokeWidth={active ? 16 : 13}
                strokeDasharray={`${seg.dash} ${circumference - seg.dash}`}
                strokeDashoffset={-seg.offset}
                className="cursor-pointer transition-[stroke-width,opacity] duration-150"
                style={{ opacity: dimmed ? 0.38 : 1 }}
                onMouseEnter={(e) => {
                  setHoveredCat(seg.category);
                  emitTooltip(seg, e.clientX, e.clientY);
                }}
                onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                onMouseLeave={() => {
                  setHoveredCat(null);
                  hideTooltip();
                }}
              />
            );
          })}
        </svg>
        <div className="pointer-events-none absolute inset-0 flex flex-col items-center justify-center px-3 text-center">
          <span className="max-w-[100px] truncate text-[11px] text-muted-foreground">
            {activeSegment ? activeSegment.label : `总资产 (${baseCurrency})`}
          </span>
          <span className="mt-0.5 text-[16px] font-bold text-foreground tabular-nums">
            {activeSegment ? `${activeSegment.pct.toFixed(1)}%` : formatMaskedMoney(totalAssets, privacyHidden)}
          </span>
        </div>
      </div>

      <div className="w-full min-w-0 flex-1 space-y-1.5">
        {segments.map((seg) => {
          const active = hoveredCat === seg.category;
          return (
            <div
              key={seg.category}
              onMouseEnter={(e) => {
                setHoveredCat(seg.category);
                emitTooltip(seg, e.clientX, e.clientY);
              }}
              onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
              onMouseLeave={() => {
                setHoveredCat(null);
                hideTooltip();
              }}
              className={`flex cursor-pointer items-center justify-between gap-2 rounded-[var(--radius-sm)] px-2 py-1.5 text-xs transition-colors ${
                active ? "bg-surface-subtle" : "hover:bg-surface-subtle/60"
              }`}
            >
              <span className="flex min-w-0 items-center gap-2">
                <span
                  className="h-2.5 w-2.5 shrink-0 rounded-full"
                  style={{ backgroundColor: seg.color }}
                  aria-hidden="true"
                />
                <span className="truncate font-medium text-foreground">{seg.label}</span>
              </span>
              <span className="shrink-0 text-muted-foreground tabular-nums">
                {formatMaskedMoney(seg.amount, privacyHidden)} ({seg.pct.toFixed(1)}%)
              </span>
            </div>
          );
        })}
        {hasLiability && liabilityTotal ? (
          <div className="mt-1 flex items-center justify-between gap-2 border-t border-border px-2 pt-2 text-xs text-muted-foreground">
            <span className="inline-flex items-center gap-2">
              <span
                className="h-2.5 w-2.5 shrink-0 rounded-full"
                style={{ backgroundColor: "var(--warning)" }}
                aria-hidden="true"
              />
              <span>待还负债</span>
            </span>
            <span className="font-medium text-foreground tabular-nums">
              {!privacyHidden ? "−" : ""}
              {formatMaskedMoney(liabilityTotal, privacyHidden)} {baseCurrency}
            </span>
          </div>
        ) : null}
      </div>
    </div>
  );
}

"use client";

import { maskAmount } from "@/components/investments/positions-table";

interface AllocationSlice {
  category: string;
  label: string;
  amount: string;
  ratio: string;
}

interface AllocationDonutProps {
  items: AllocationSlice[];
  totalAssets: string;
  baseCurrency: string;
  privacyHidden: boolean;
}

const CHART_COLORS = [
  "var(--chart-1)",
  "var(--chart-2)",
  "var(--chart-3)",
  "var(--chart-4)",
  "var(--chart-5)",
];

/**
 * Theme-aware SVG Donut Chart bound dynamically to --chart-1..5 CSS variables.
 */
export function AllocationDonut({
  items,
  totalAssets,
  baseCurrency,
  privacyHidden,
}: AllocationDonutProps) {
  if (items.length === 0) {
    return <p className="mt-4 text-xs text-muted-foreground">暂无资产分布数据。</p>;
  }

  const radius = 55;
  const circumference = 2 * Math.PI * radius;
  let offset = 0;

  const segments = items.map((item, idx) => {
    const ratio = Math.min(1, Math.max(0, Number(item.ratio)));
    const dash = ratio * circumference;
    const seg = {
      ...item,
      color: CHART_COLORS[idx % CHART_COLORS.length],
      dash,
      offset,
      pct: ratio * 100,
    };
    offset += dash;
    return seg;
  });

  return (
    <div className="mt-4 flex flex-col items-center gap-4 sm:flex-row sm:items-start">
      <div className="relative h-40 w-40 shrink-0">
        <svg viewBox="0 0 140 140" className="h-full w-full -rotate-90" role="img" aria-label="资产大类环形图">
          <circle
            cx="70"
            cy="70"
            r={radius}
            fill="none"
            stroke="var(--surface-subtle)"
            strokeWidth="13"
          />
          {segments.map((seg) => (
            <circle
              key={seg.category}
              cx="70"
              cy="70"
              r={radius}
              fill="none"
              stroke={seg.color}
              strokeWidth="13"
              strokeDasharray={`${seg.dash} ${circumference - seg.dash}`}
              strokeDashoffset={-seg.offset}
            >
              <title>{`${seg.label}: ${maskAmount(seg.amount, privacyHidden)} (${seg.pct.toFixed(1)}%)`}</title>
            </circle>
          ))}
        </svg>
        <div className="pointer-events-none absolute inset-0 flex flex-col items-center justify-center text-center">
          <span className="text-[10px] text-muted-foreground">总资产 ({baseCurrency})</span>
          <span className="mt-0.5 max-w-[104px] truncate text-[11.5px] font-bold text-foreground tabular-nums">
            {maskAmount(totalAssets, privacyHidden)}
          </span>
        </div>
      </div>

      <div className="w-full min-w-0 flex-1 space-y-2">
        {segments.map((seg) => (
          <div key={seg.category} className="flex items-center justify-between gap-2 text-xs">
            <span className="flex min-w-0 items-center gap-2">
              <span
                className="h-2.5 w-2.5 shrink-0 rounded-full"
                style={{ backgroundColor: seg.color }}
                aria-hidden="true"
              />
              <span className="truncate font-medium text-foreground">{seg.label}</span>
            </span>
            <span className="shrink-0 text-muted-foreground tabular-nums">
              {maskAmount(seg.amount, privacyHidden)} ({seg.pct.toFixed(1)}%)
            </span>
          </div>
        ))}
      </div>
    </div>
  );
}

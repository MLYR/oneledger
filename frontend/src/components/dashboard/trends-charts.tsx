"use client";

import type { MonthlyCompareItem, TrendPointOut } from "@/lib/api/dashboard";
import { formatSigned, maskAmount, pnlClass } from "@/components/investments/positions-table";

interface NetWorthCurveProps {
  points: TrendPointOut[];
  selectedDate: string | null;
  onSelectDate: (date: string) => void;
  privacyHidden: boolean;
}

export function NetWorthCurveChart({
  points,
  selectedDate,
  onSelectDate,
  privacyHidden,
}: NetWorthCurveProps) {
  if (points.length === 0) {
    return (
      <div className="py-10 text-center text-xs text-muted-foreground">
        暂无历史快照数据。可点击右上角“回补近 30 天快照”立即生成净资产曲线。
      </div>
    );
  }

  const width = 720;
  const height = 220;
  const padX = 28;
  const padY = 20;

  const values = points.map((p) => Number(p.net_worth));
  const minVal = Math.min(...values);
  const maxVal = Math.max(...values);
  const span = maxVal - minVal || 1;

  const coords = points.map((p, idx) => {
    const x =
      points.length === 1
        ? width / 2
        : padX + (idx / (points.length - 1)) * (width - padX * 2);
    const y = height - padY - ((Number(p.net_worth) - minVal) / span) * (height - padY * 2);
    return { x, y, point: p };
  });

  const linePath = coords
    .map((c, idx) => `${idx === 0 ? "M" : "L"} ${c.x.toFixed(1)} ${c.y.toFixed(1)}`)
    .join(" ");
  const areaPath = `${linePath} L ${coords[coords.length - 1].x.toFixed(1)} ${(height - padY).toFixed(1)} L ${coords[0].x.toFixed(1)} ${(height - padY).toFixed(1)} Z`;

  return (
    <div className="space-y-2">
      <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground">
        <span className="tabular-nums">
          区间低点 {maskAmount(minVal.toFixed(2), privacyHidden)} · 高点{" "}
          {maskAmount(maxVal.toFixed(2), privacyHidden)}
        </span>
        <span>空心圆点表示含 QDII 估算净值，点击任意节点下钻</span>
      </div>

      <svg
        viewBox={`0 0 ${width} ${height}`}
        className="h-52 w-full overflow-visible"
        role="img"
        aria-label="净资产历史面积曲线"
      >
        <defs>
          <linearGradient id="ol-nw-area" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="var(--primary)" stopOpacity="0.24" />
            <stop offset="100%" stopColor="var(--primary)" stopOpacity="0.02" />
          </linearGradient>
        </defs>

        <line
          x1={padX}
          y1={height - padY}
          x2={width - padX}
          y2={height - padY}
          stroke="var(--border)"
          strokeWidth="1"
        />
        <path d={areaPath} fill="url(#ol-nw-area)" />
        <path d={linePath} fill="none" stroke="var(--primary)" strokeWidth="2.2" />

        {coords.map(({ x, y, point }) => {
          const isSelected = selectedDate === point.date;
          return (
            <g
              key={point.date}
              className="cursor-pointer"
              onClick={() => onSelectDate(point.date)}
            >
              <circle cx={x} cy={y} r={10} fill="transparent" />
              <circle
                cx={x}
                cy={y}
                r={isSelected ? 5 : point.has_estimated ? 3.8 : 2.8}
                fill={point.has_estimated ? "var(--surface)" : "var(--primary)"}
                stroke="var(--primary)"
                strokeWidth={isSelected ? 2.5 : 1.6}
              >
                <title>
                  {`${point.date} 净资产 ${maskAmount(point.net_worth, privacyHidden)}${
                    point.has_estimated ? " (含估)" : ""
                  }`}
                </title>
              </circle>
            </g>
          );
        })}
      </svg>

      <div className="flex items-center justify-between text-[11px] text-muted-foreground tabular-nums">
        <span>{points[0].date}</span>
        <span>{points[Math.floor(points.length / 2)].date}</span>
        <span>{points[points.length - 1].date}</span>
      </div>
    </div>
  );
}

interface DailyPnlCalendarProps {
  points: TrendPointOut[];
  selectedDate: string | null;
  onSelectDate: (date: string) => void;
  privacyHidden: boolean;
}

export function DailyPnlHeatmap({
  points,
  selectedDate,
  onSelectDate,
  privacyHidden,
}: DailyPnlCalendarProps) {
  if (points.length === 0) {
    return <p className="py-6 text-center text-xs text-muted-foreground">暂无每日盈亏数据。</p>;
  }

  const maxAbs = Math.max(...points.map((p) => Math.abs(Number(p.daily_pnl))), 1);

  return (
    <div className="grid grid-cols-7 gap-1.5 sm:grid-cols-10">
      {points.map((p) => {
        const val = Number(p.daily_pnl);
        const intensity = Math.min(1, Math.max(0.18, Math.abs(val) / maxAbs));
        const isSelected = selectedDate === p.date;
        const bgColor =
          val > 0
            ? `color-mix(in srgb, var(--pnl-up) ${Math.round(intensity * 35)}%, var(--surface))`
            : val < 0
              ? `color-mix(in srgb, var(--pnl-down) ${Math.round(intensity * 35)}%, var(--surface))`
              : "var(--background)";

        return (
          <button
            key={p.date}
            type="button"
            onClick={() => onSelectDate(p.date)}
            className={`border p-2 text-left transition-transform hover:-translate-y-0.5 ${
              isSelected ? "border-primary ring-1 ring-primary" : "border-border"
            }`}
            style={{
              backgroundColor: bgColor,
              borderRadius: "calc(var(--radius) * 0.75)",
            }}
          >
            <div className="flex items-center justify-between text-[10px] text-muted-foreground tabular-nums">
              <span>{p.date.slice(5)}</span>
              {p.has_estimated ? <span className="text-primary">估</span> : null}
            </div>
            <div className={`mt-1 truncate text-[11px] font-semibold tabular-nums ${pnlClass(p.daily_pnl)}`}>
              {maskAmount(formatSigned(p.daily_pnl), privacyHidden)}
            </div>
          </button>
        );
      })}
    </div>
  );
}

interface MonthlyCompareProps {
  items: MonthlyCompareItem[];
  privacyHidden: boolean;
}

export function MonthlyCompareBars({ items, privacyHidden }: MonthlyCompareProps) {
  if (items.length === 0) {
    return <p className="py-6 text-center text-xs text-muted-foreground">暂无月度对比数据。</p>;
  }

  const maxVal = Math.max(
    ...items.flatMap((i) => [Math.abs(Number(i.invest_pnl)), Number(i.expense_total)]),
    1,
  );

  return (
    <div className="space-y-3">
      {items.map((item) => {
        const pnlVal = Number(item.invest_pnl);
        const expVal = Number(item.expense_total);
        const pnlPct = Math.min(100, (Math.abs(pnlVal) / maxVal) * 100);
        const expPct = Math.min(100, (expVal / maxVal) * 100);

        return (
          <div key={item.year_month} className="space-y-1 text-xs">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <span className="font-medium text-foreground tabular-nums">{item.year_month}</span>
              <span className="text-[11px] text-muted-foreground tabular-nums">
                投资盈亏{" "}
                <strong className={pnlClass(item.invest_pnl)}>
                  {maskAmount(formatSigned(item.invest_pnl), privacyHidden)}
                </strong>{" "}
                · 消费 {maskAmount(item.expense_total, privacyHidden)}
              </span>
            </div>
            <div className="grid grid-cols-1 gap-1">
              <div className="h-2 w-full overflow-hidden bg-background" style={{ borderRadius: "4px" }}>
                <div
                  className="h-full"
                  style={{
                    width: `${pnlPct}%`,
                    backgroundColor: pnlVal >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
                  }}
                />
              </div>
              <div className="h-2 w-full overflow-hidden bg-background" style={{ borderRadius: "4px" }}>
                <div className="h-full bg-primary/70" style={{ width: `${expPct}%` }} />
              </div>
            </div>
          </div>
        );
      })}
    </div>
  );
}

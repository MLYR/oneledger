"use client";

import { BarChart3 } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import { EmptyState } from "@/components/ui/empty-state";
import type { MonthlyCompareItem, TrendPointOut } from "@/lib/api/dashboard";
import {
  formatCompactPnl,
  formatGroupedDecimal,
  formatMaskedMoney,
  formatSignedMaskedMoney,
} from "@/lib/format";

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
      <EmptyState
        icon={BarChart3}
        title="暂无历史快照数据"
        description="点击右上角「回补近 30 天快照」即可立即生成日切净资产历史曲线。"
        compact
      />
    );
  }

  const width = 960;
  const height = 240;
  const padLeft = 72;
  const padRight = 24;
  const padTop = 20;
  const padBottom = 30;
  const plotW = width - padLeft - padRight;
  const plotH = height - padTop - padBottom;

  const values = points.map((p) => Number(p.net_worth));
  const minVal = Math.min(...values);
  const maxVal = Math.max(...values);
  const midVal = (minVal + maxVal) / 2;
  const span = maxVal - minVal || 1;

  const coords = points.map((p, idx) => {
    const x = points.length === 1 ? padLeft + plotW / 2 : padLeft + (idx / (points.length - 1)) * plotW;
    const y = padTop + plotH - ((Number(p.net_worth) - minVal) / span) * plotH;
    return { x, y, point: p };
  });

  const linePath = coords
    .map((c, idx) => `${idx === 0 ? "M" : "L"} ${c.x.toFixed(1)} ${c.y.toFixed(1)}`)
    .join(" ");
  const baselineY = (padTop + plotH).toFixed(1);
  const areaPath = `${linePath} L ${coords[coords.length - 1].x.toFixed(1)} ${baselineY} L ${coords[0].x.toFixed(1)} ${baselineY} Z`;

  const selectedCoord = coords.find((c) => c.point.date === selectedDate) ?? null;

  const gridTicks = [
    { val: maxVal, y: padTop },
    { val: midVal, y: padTop + plotH / 2 },
    { val: minVal, y: padTop + plotH },
  ];

  const formatAxisVal = (val: number): string => {
    if (privacyHidden) return "****";
    return formatGroupedDecimal(Math.round(val).toString());
  };

  return (
    <div className="space-y-2">
      <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground">
        <span className="tabular-nums">
          区间低点 {formatMaskedMoney(minVal.toFixed(2), privacyHidden)} · 高点{" "}
          {formatMaskedMoney(maxVal.toFixed(2), privacyHidden)}
        </span>
        <span>空心圆点表示含 QDII 估算净值，点击节点下钻当日明细</span>
      </div>

      <svg
        viewBox={`0 0 ${width} ${height}`}
        className="h-56 w-full"
        role="img"
        aria-label="净资产历史面积曲线"
      >
        <defs>
          <linearGradient id="ol-nw-area" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="var(--primary)" stopOpacity="0.24" />
            <stop offset="100%" stopColor="var(--primary)" stopOpacity="0.02" />
          </linearGradient>
        </defs>

        {gridTicks.map((tick, i) => (
          <g key={i}>
            <line
              x1={padLeft}
              y1={tick.y}
              x2={width - padRight}
              y2={tick.y}
              stroke="var(--border)"
              strokeWidth="1"
              strokeDasharray={i === 2 ? undefined : "4 4"}
            />
            <text
              x={padLeft - 10}
              y={tick.y + 4}
              textAnchor="end"
              fill="var(--muted-foreground)"
              fontSize="11"
              className="tabular-nums"
            >
              {formatAxisVal(tick.val)}
            </text>
          </g>
        ))}

        {selectedCoord ? (
          <line
            x1={selectedCoord.x}
            y1={padTop}
            x2={selectedCoord.x}
            y2={padTop + plotH}
            stroke="var(--accent-border)"
            strokeWidth="1.2"
            strokeDasharray="3 3"
          />
        ) : null}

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
              <circle cx={x} cy={y} r={12} fill="transparent" />
              <circle
                cx={x}
                cy={y}
                r={isSelected ? 5.5 : point.has_estimated ? 4 : 3}
                fill={point.has_estimated ? "var(--surface)" : "var(--primary)"}
                stroke="var(--primary)"
                strokeWidth={isSelected ? 2.5 : 1.8}
              >
                <title>
                  {`${point.date} 净资产 ${formatMaskedMoney(point.net_worth, privacyHidden)}${
                    point.has_estimated ? " (含估)" : ""
                  }`}
                </title>
              </circle>
            </g>
          );
        })}

        <text
          x={padLeft}
          y={height - 6}
          textAnchor="start"
          fill="var(--muted-foreground)"
          fontSize="11"
          className="tabular-nums"
        >
          {points[0].date}
        </text>
        <text
          x={padLeft + plotW / 2}
          y={height - 6}
          textAnchor="middle"
          fill="var(--muted-foreground)"
          fontSize="11"
          className="tabular-nums"
        >
          {points[Math.floor(points.length / 2)].date}
        </text>
        <text
          x={width - padRight}
          y={height - 6}
          textAnchor="end"
          fill="var(--muted-foreground)"
          fontSize="11"
          className="tabular-nums"
        >
          {points[points.length - 1].date}
        </text>
      </svg>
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
    return (
      <EmptyState
        icon={BarChart3}
        title="暂无每日盈亏日历"
        description="生成历史日切快照后即可按日历查看红绿收益分布。"
        compact
      />
    );
  }

  const maxAbs = Math.max(...points.map((p) => Math.abs(Number(p.daily_pnl))), 1);

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground">
        <div className="flex flex-wrap items-center gap-3">
          <span className="inline-flex items-center gap-1.5">
            <span className="h-2.5 w-2.5 rounded-full bg-pnl-up" aria-hidden="true" />
            <span>盈利</span>
          </span>
          <span className="inline-flex items-center gap-1.5">
            <span className="h-2.5 w-2.5 rounded-full bg-pnl-down" aria-hidden="true" />
            <span>亏损</span>
          </span>
          <span className="inline-flex items-center gap-1.5">
            <span
              className="h-2.5 w-2.5 rounded-full border border-border bg-surface-subtle"
              aria-hidden="true"
            />
            <span>持平</span>
          </span>
        </div>
        <span>点击方块下钻当日快照</span>
      </div>

      <div className="grid grid-cols-3 gap-2 sm:grid-cols-5 lg:grid-cols-7">
        {points.map((p) => {
          const val = Number(p.daily_pnl);
          const intensity = Math.min(1, Math.max(0.18, Math.abs(val) / maxAbs));
          const isSelected = selectedDate === p.date;
          const bgColor =
            val > 0
              ? `color-mix(in srgb, var(--pnl-up) ${Math.round(intensity * 30)}%, var(--surface))`
              : val < 0
                ? `color-mix(in srgb, var(--pnl-down) ${Math.round(intensity * 30)}%, var(--surface))`
                : "var(--surface-subtle)";

          return (
            <button
              key={p.date}
              type="button"
              onClick={() => onSelectDate(p.date)}
              title={`${p.date} · 当日盈亏 ${formatSignedMaskedMoney(p.daily_pnl, privacyHidden)}`}
              className={`rounded-[var(--radius-sm)] border px-2.5 py-2 text-left transition-transform hover:-translate-y-0.5 ${
                isSelected ? "border-primary ring-1 ring-primary" : "border-border"
              }`}
              style={{ backgroundColor: bgColor }}
            >
              <div className="flex items-center justify-between text-[10.5px] text-muted-foreground tabular-nums">
                <span>{p.date.slice(5)}</span>
                {p.has_estimated ? <span className="font-semibold text-accent-ink">估</span> : null}
              </div>
              <div className={`mt-1 text-[11.5px] font-semibold tabular-nums ${pnlClass(p.daily_pnl)}`}>
                {formatCompactPnl(p.daily_pnl, privacyHidden)}
              </div>
            </button>
          );
        })}
      </div>
    </div>
  );
}

interface MonthlyCompareProps {
  items: MonthlyCompareItem[];
  privacyHidden: boolean;
}

export function MonthlyCompareBars({ items, privacyHidden }: MonthlyCompareProps) {
  if (items.length === 0) {
    return (
      <EmptyState
        icon={BarChart3}
        title="暂无月度对比数据"
        description="持续记录消费与持仓收益后将自动汇总各月对比。"
        compact
      />
    );
  }

  const maxVal = Math.max(
    ...items.flatMap((i) => [Math.abs(Number(i.invest_pnl)), Number(i.expense_total)]),
    1,
  );

  return (
    <div className="space-y-3.5">
      <div className="flex flex-wrap items-center gap-3 text-[11px] text-muted-foreground">
        <span className="inline-flex items-center gap-1.5">
          <span className="h-2.5 w-2.5 rounded-full bg-pnl-up" aria-hidden="true" />
          <span>投资盈亏</span>
        </span>
        <span className="inline-flex items-center gap-1.5">
          <span className="h-2.5 w-2.5 rounded-full bg-primary/75" aria-hidden="true" />
          <span>消费支出</span>
        </span>
      </div>

      {items.map((item) => {
        const pnlVal = Number(item.invest_pnl);
        const expVal = Number(item.expense_total);
        const pnlPct = Math.min(100, (Math.abs(pnlVal) / maxVal) * 100);
        const expPct = Math.min(100, (expVal / maxVal) * 100);

        return (
          <div key={item.year_month} className="space-y-1.5 text-xs">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <span className="font-medium text-foreground tabular-nums">{item.year_month}</span>
              <span className="text-[11px] text-muted-foreground tabular-nums">
                投资{" "}
                <strong className={pnlClass(item.invest_pnl)}>
                  {formatSignedMaskedMoney(item.invest_pnl, privacyHidden)}
                </strong>{" "}
                · 消费 {formatMaskedMoney(item.expense_total, privacyHidden)}
              </span>
            </div>
            <div className="grid grid-cols-1 gap-1.5">
              <div className="h-2 w-full overflow-hidden rounded-full bg-surface-subtle">
                <div
                  className="h-full rounded-full"
                  style={{
                    width: `${pnlPct}%`,
                    backgroundColor: pnlVal >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
                  }}
                />
              </div>
              <div className="h-2 w-full overflow-hidden rounded-full bg-surface-subtle">
                <div className="h-full rounded-full bg-primary/75" style={{ width: `${expPct}%` }} />
              </div>
            </div>
          </div>
        );
      })}
    </div>
  );
}

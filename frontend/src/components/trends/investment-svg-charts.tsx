"use client";

import { BarChart3 } from "lucide-react";
import { EmptyState } from "@/components/ui/empty-state";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatSignedMaskedMoney } from "@/lib/format";

export type CurveMetric = "cumulative_pnl" | "net_value_index" | "net_worth";

export function InvestmentSvgCurve({
  curvePoints,
  metric,
  selectedDate,
  onSelectDate,
  privacyHidden,
}: {
  curvePoints: TrendPointOut[];
  metric: CurveMetric;
  selectedDate: string | null;
  onSelectDate: (d: string) => void;
  privacyHidden: boolean;
}) {
  if (curvePoints.length === 0) {
    return (
      <EmptyState
        icon={BarChart3}
        title="暂无可绘制曲线数据"
        description={
          metric === "net_worth"
            ? "全账户净资产自建档日起记录，当前区间暂无完整快照。"
            : "点击上方「同步行情并重算」即可生成收益曲线。"
        }
        compact
      />
    );
  }

  const width = 560;
  const height = 220;
  const padLeft = 64;
  const padRight = 18;
  const padTop = 18;
  const padBottom = 28;
  const plotW = width - padLeft - padRight;
  const plotH = height - padTop - padBottom;

  const values = curvePoints.map((p) =>
    Number(
      metric === "cumulative_pnl"
        ? (p.cumulative_pnl ?? "0")
        : metric === "net_value_index"
          ? (p.net_value_index ?? "1000")
          : p.net_worth,
    ),
  );
  const minVal = Math.min(...values);
  const maxVal = Math.max(...values);
  const span = maxVal - minVal || 1;

  const coords = curvePoints.map((p, idx) => {
    const x =
      curvePoints.length === 1
        ? padLeft + plotW / 2
        : padLeft + (idx / (curvePoints.length - 1)) * plotW;
    const y = padTop + plotH - ((values[idx] - minVal) / span) * plotH;
    return { x, y, pt: p, val: values[idx] };
  });

  const linePath = coords
    .map((c, idx) => `${idx === 0 ? "M" : "L"} ${c.x.toFixed(1)} ${c.y.toFixed(1)}`)
    .join(" ");
  const baseY = (padTop + plotH).toFixed(1);
  const areaPath = `${linePath} L ${coords[coords.length - 1].x.toFixed(1)} ${baseY} L ${coords[0].x.toFixed(1)} ${baseY} Z`;
  const sel = coords.find((c) => c.pt.date === selectedDate);

  return (
    <svg viewBox={`0 0 ${width} ${height}`} className="h-52 w-full" role="img" aria-label="投资曲线">
      <defs>
        <linearGradient id="ol-inv-curve-fill" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="var(--primary)" stopOpacity="0.24" />
          <stop offset="100%" stopColor="var(--primary)" stopOpacity="0.02" />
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
              {privacyHidden && metric !== "net_value_index"
                ? "****"
                : formatGroupedDecimal(Math.round(tick).toString())}
            </text>
          </g>
        );
      })}

      {sel ? (
        <line
          x1={sel.x}
          y1={padTop}
          x2={sel.x}
          y2={padTop + plotH}
          stroke="var(--accent-border)"
          strokeWidth="1.2"
          strokeDasharray="3 3"
        />
      ) : null}

      <path d={areaPath} fill="url(#ol-inv-curve-fill)" />
      <path d={linePath} fill="none" stroke="var(--primary)" strokeWidth="2.1" />

      {coords.map(({ x, y, pt, val }) => {
        const isSel = selectedDate === pt.date;
        return (
          <g key={pt.date} className="cursor-pointer" onClick={() => onSelectDate(pt.date)}>
            <circle cx={x} cy={y} r={10} fill="transparent" />
            <circle
              cx={x}
              cy={y}
              r={isSel ? 5 : 2.8}
              fill={pt.settlement_status === "pending_qdii" ? "var(--surface)" : "var(--primary)"}
              stroke="var(--primary)"
              strokeWidth={isSel ? 2.4 : 1.5}
            >
              <title>
                {`${pt.date}: ${
                  privacyHidden && metric !== "net_value_index"
                    ? "****"
                    : formatGroupedDecimal(val.toFixed(2))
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
        fontSize="10.5"
        className="tabular-nums"
      >
        {curvePoints[0].date}
      </text>
      <text
        x={width - padRight}
        y={height - 6}
        textAnchor="end"
        fill="var(--muted-foreground)"
        fontSize="10.5"
        className="tabular-nums"
      >
        {curvePoints[curvePoints.length - 1].date}
      </text>
    </svg>
  );
}

export interface PeriodBarItem {
  key: string;
  label: string;
  pnl: number;
  rawPnl: string;
  clickable: boolean;
}

export function InvestmentSvgBars({
  barItems,
  selectedDate,
  onSelectDate,
  privacyHidden,
}: {
  barItems: PeriodBarItem[];
  selectedDate: string | null;
  onSelectDate: (d: string) => void;
  privacyHidden: boolean;
}) {
  if (barItems.length === 0) {
    return <EmptyState icon={BarChart3} title="暂无盈亏柱状数据" compact />;
  }
  const width = 540;
  const height = 220;
  const padLeft = 58;
  const padRight = 18;
  const padTop = 18;
  const padBottom = 28;
  const plotW = width - padLeft - padRight;
  const plotH = height - padTop - padBottom;
  const zeroY = padTop + plotH / 2;
  const maxAbs = Math.max(...barItems.map((b) => Math.abs(b.pnl)), 1);
  const barW = Math.max(5, Math.min(26, plotW / barItems.length - 4));

  return (
    <svg viewBox={`0 0 ${width} ${height}`} className="h-52 w-full" role="img" aria-label="周期盈亏柱状图">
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
        {privacyHidden ? "****" : `+${formatGroupedDecimal(Math.round(maxAbs).toString())}`}
      </text>
      <text x={padLeft - 8} y={zeroY + 4} textAnchor="end" fill="var(--muted-foreground)" fontSize="10">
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
        {privacyHidden ? "****" : `-${formatGroupedDecimal(Math.round(maxAbs).toString())}`}
      </text>

      {barItems.map((b, idx) => {
        const h = (Math.abs(b.pnl) / maxAbs) * (plotH / 2 - 4);
        const x =
          barItems.length === 1
            ? padLeft + plotW / 2 - barW / 2
            : padLeft + (idx / (barItems.length - 1)) * (plotW - barW);
        const y = b.pnl >= 0 ? zeroY - h : zeroY;
        const isSel = b.clickable && selectedDate === b.key;
        return (
          <rect
            key={b.key}
            x={x}
            y={y}
            width={barW}
            height={Math.max(2, h)}
            rx="2"
            fill={b.pnl >= 0 ? "var(--pnl-up)" : "var(--pnl-down)"}
            stroke={isSel ? "var(--foreground)" : "none"}
            strokeWidth={isSel ? 1.5 : 0}
            className={b.clickable ? "cursor-pointer" : undefined}
            onClick={() => b.clickable && onSelectDate(b.key)}
          >
            <title>{`${b.key}: ${formatSignedMaskedMoney(b.rawPnl, privacyHidden)}`}</title>
          </rect>
        );
      })}

      <text
        x={padLeft}
        y={height - 6}
        textAnchor="start"
        fill="var(--muted-foreground)"
        fontSize="10.5"
        className="tabular-nums"
      >
        {barItems[0].label}
      </text>
      <text
        x={width - padRight}
        y={height - 6}
        textAnchor="end"
        fill="var(--muted-foreground)"
        fontSize="10.5"
        className="tabular-nums"
      >
        {barItems[barItems.length - 1].label}
      </text>
    </svg>
  );
}

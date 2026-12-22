"use client";

import Link from "next/link";
import { useEffect, useMemo, useRef, useState } from "react";
import { ArrowUpRight, BarChart3 } from "lucide-react";
import { niceStep } from "@/components/trends/investment-curve-helpers";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type { MiniTrendPoint } from "@/lib/api/dashboard";
import { formatGroupedDecimal, formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";
import { animateSvgBars, animateSvgLineDraw } from "@/lib/motion";

interface OverviewTrendCardProps {
  points: MiniTrendPoint[];
  baseCurrency: string;
  privacyHidden: boolean;
}

type OverviewMetric = "net_worth" | "cumulative_pnl" | "daily_pnl";

export function OverviewTrendCard({
  points,
  baseCurrency,
  privacyHidden,
}: OverviewTrendCardProps) {
  const fullNwPoints = useMemo(() => points.filter((p) => p.has_full_net_worth), [points]);
  // Default to rich 21d cumulative PnL curve until full net worth history accumulates >= 4 points
  const [metric, setMetric] = useState<OverviewMetric>(() =>
    fullNwPoints.length < 4 && points.length >= 2 ? "cumulative_pnl" : "net_worth",
  );
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const svgRef = useRef<SVGSVGElement | null>(null);
  const pathRef = useRef<SVGPathElement | null>(null);
  const pathDownRef = useRef<SVGPathElement | null>(null);
  const areaRef = useRef<SVGPathElement | null>(null);
  const areaDownRef = useRef<SVGPathElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const activePoints = useMemo(() => {
    if (metric === "net_worth") {
      return fullNwPoints.length > 0 ? fullNwPoints : points;
    }
    return points;
  }, [points, fullNwPoints, metric]);

  useEffect(() => {
    setHoverIdx(null);
    if (metric === "daily_pnl") {
      animateSvgBars(svgRef.current, "[data-ov-bar]", "y");
    } else if (activePoints.length >= 2) {
      animateSvgLineDraw(pathRef.current, areaRef.current, 0.72);
      if (metric === "cumulative_pnl") {
        animateSvgLineDraw(pathDownRef.current, areaDownRef.current, 0.72);
      }
    }
  }, [metric, activePoints]);

  const W = 640;
  const H = 220;
  const padL = 56;
  const padR = 16;
  const padT = 16;
  const padB = 26;
  const plotW = W - padL - padR;
  const plotH = H - padT - padB;

  const renderChart = () => {
    if (activePoints.length === 0) {
      return (
        <EmptyState
          icon={BarChart3}
          title="暂无近 30 日快照走势"
          description="前往「统计」同步历史行情与快照后即可查看完整曲线。"
          compact
        />
      );
    }

    if (metric === "daily_pnl") {
      const pnls = activePoints.map((p) => Number(p.daily_pnl));
      const rawMax = Math.max(...pnls.map(Math.abs), 200) * 1.15;
      const stepHalf = niceStep(rawMax / 2, 1);
      const maxAbs = stepHalf * 2;
      const zeroY = padT + plotH / 2;
      const slotW = plotW / Math.max(activePoints.length, 1);
      const barW = Math.min(24, Math.max(6, slotW * 0.6));
      const labelStep = Math.max(1, Math.ceil(activePoints.length / 5));

      return (
        <svg
          ref={svgRef}
          viewBox={`0 0 ${W} ${H}`}
          className="h-[220px] w-full"
          role="img"
          aria-label="近30日每日盈亏柱图"
          onMouseLeave={() => {
            setHoverIdx(null);
            hideTooltip();
          }}
        >
          {[-1, -0.5, 0, 0.5, 1].map((r) => {
            const y = zeroY - r * (plotH / 2);
            const v = r * maxAbs;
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
                  {privacyHidden && r !== 0
                    ? "****"
                    : `${v > 0 ? "+" : ""}${formatGroupedDecimal(Math.round(v).toString())}`}
                </text>
              </g>
            );
          })}

          {activePoints.map((p, idx) => {
            const val = pnls[idx];
            const h = Math.max(2, (Math.abs(val) / maxAbs) * (plotH / 2));
            const cx = padL + slotW * (idx + 0.5);
            const y = val >= 0 ? zeroY - h : zeroY;
            const fill = val >= 0 ? "var(--pnl-up)" : "var(--pnl-down)";
            const showLbl =
              (idx === 0 || idx === activePoints.length - 1 || idx % labelStep === 0) &&
              !(idx > 0 && idx < activePoints.length - 1 && activePoints.length - 1 - idx < labelStep * 0.55);

            return (
              <g
                key={p.date}
                className="cursor-pointer"
                onMouseEnter={(e) => {
                  setHoverIdx(idx);
                  showTooltip(
                    {
                      title: p.date,
                      subtitle: `主币种 ${baseCurrency}`,
                      rows: [
                        {
                          label: "当日盈亏",
                          value: formatSignedMaskedMoney(p.daily_pnl, privacyHidden),
                          color: fill,
                          emphasis: true,
                        },
                        { label: "累计收益", value: formatSignedMaskedMoney(p.cumulative_pnl, privacyHidden) },
                        { label: "总净资产", value: formatMaskedMoney(p.net_worth, privacyHidden) },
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
                <rect
                  x={padL + slotW * idx}
                  y={padT}
                  width={slotW}
                  height={plotH}
                  rx="3"
                  pointerEvents="all"
                  fill={hoverIdx === idx ? "var(--accent-soft)" : "transparent"}
                  opacity={hoverIdx === idx ? 0.45 : 0}
                />
                <rect
                  data-ov-bar
                  x={cx - barW / 2}
                  y={y}
                  width={barW}
                  height={h}
                  rx="2.5"
                  fill={fill}
                  opacity={hoverIdx === null || hoverIdx === idx ? 1 : 0.45}
                  style={{ transformOrigin: `${cx}px ${zeroY}px` }}
                  className="pointer-events-none transition-opacity"
                />
                {showLbl ? (
                  <text
                    x={cx}
                    y={H - 6}
                    textAnchor="middle"
                    fill="var(--muted-foreground)"
                    fontSize="11"
                    className="pointer-events-none font-mono tabular-nums"
                  >
                    {p.date.slice(5)}
                  </text>
                ) : null}
              </g>
            );
          })}
        </svg>
      );
    }

    const vals = activePoints.map((p) =>
      Number(metric === "net_worth" ? p.net_worth : p.cumulative_pnl),
    );
    let minVal = metric === "cumulative_pnl" ? Math.min(0, ...vals) : Math.min(...vals);
    let maxVal = metric === "cumulative_pnl" ? Math.max(0, ...vals) : Math.max(...vals);
    const rawSpan = Math.max(maxVal - minVal, 200);
    minVal -= rawSpan * 0.14;
    maxVal += rawSpan * 0.14;
    const stepTick = niceStep(maxVal - minVal, 3);
    minVal = Math.floor(minVal / stepTick) * stepTick;
    maxVal = Math.ceil(maxVal / stepTick) * stepTick;

    const yTicks: number[] = [];
    for (let v = minVal; v <= maxVal + stepTick * 0.001; v += stepTick) {
      yTicks.push(Math.abs(v) < stepTick * 0.01 ? 0 : v);
    }

    const yOf = (v: number) => padT + ((maxVal - v) / (maxVal - minVal || 1)) * plotH;
    const xOf = (i: number) =>
      padL + (activePoints.length > 1 ? (i / (activePoints.length - 1)) * plotW : plotW / 2);

    const coords = activePoints.map((p, idx) => ({ x: xOf(idx), y: yOf(vals[idx]), pt: p, val: vals[idx] }));
    const linePath = coords
      .map((c, idx) => `${idx === 0 ? "M" : "L"}${c.x.toFixed(1)},${c.y.toFixed(1)}`)
      .join(" ");
    const zeroAnchor = metric === "cumulative_pnl" ? yOf(0) : padT + plotH;
    const areaPath = `${linePath} L${coords[coords.length - 1].x.toFixed(1)},${zeroAnchor.toFixed(1)} L${coords[0].x.toFixed(1)},${zeroAnchor.toFixed(1)} Z`;
    const hovered = hoverIdx !== null ? coords[hoverIdx] : null;
    const isPnlSplit = metric === "cumulative_pnl";
    const colorOfVal = (v: number) =>
      isPnlSplit ? (v >= 0 ? "var(--pnl-up)" : "var(--pnl-down)") : "var(--primary)";
    const strokeCol = colorOfVal(vals[vals.length - 1] ?? 0);
    const labelStep = Math.max(1, Math.ceil((coords.length - 1) / 5));

    const findClosest = (clientX: number) => {
      const svgEl = svgRef.current;
      if (!svgEl) return 0;
      const rect = svgEl.getBoundingClientRect();
      const svgX = ((clientX - rect.left) / (rect.width || 1)) * W;
      const ratio = Math.min(1, Math.max(0, (svgX - padL) / plotW));
      return coords.length === 1 ? 0 : Math.round(ratio * (coords.length - 1));
    };

    return (
      <svg
        ref={svgRef}
        viewBox={`0 0 ${W} ${H}`}
        className="h-[220px] w-full cursor-crosshair"
        role="img"
        aria-label="近30日资产趋势"
        onMouseMove={(e) => {
          const idx = findClosest(e.clientX);
          const item = coords[idx];
          if (!item) return;
          setHoverIdx(idx);
          const p = item.pt;
          showTooltip(
            {
              title: p.date,
              subtitle: `主币种 ${baseCurrency}`,
              rows: [
                {
                  label: metric === "net_worth" ? "总净资产" : "累计投资收益",
                  value:
                    metric === "net_worth"
                      ? formatMaskedMoney(p.net_worth, privacyHidden)
                      : formatSignedMaskedMoney(p.cumulative_pnl, privacyHidden),
                  color: colorOfVal(item.val),
                  emphasis: true,
                },
                {
                  label: "当日盈亏",
                  value: formatSignedMaskedMoney(p.daily_pnl, privacyHidden),
                  color: Number(p.daily_pnl) >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
                },
              ],
            },
            e.clientX,
            e.clientY,
          );
          moveTooltip(e.clientX, e.clientY);
        }}
        onMouseLeave={() => {
          setHoverIdx(null);
          hideTooltip();
        }}
      >
        <defs>
          {isPnlSplit ? (
            <>
              <linearGradient id="ol-ov-up" x1="0" y1="0" x2="0" y2="1">
                <stop offset="0%" stopColor="var(--pnl-up)" stopOpacity="0.22" />
                <stop offset="100%" stopColor="var(--pnl-up)" stopOpacity="0.02" />
              </linearGradient>
              <linearGradient id="ol-ov-down" x1="0" y1="0" x2="0" y2="1">
                <stop offset="0%" stopColor="var(--pnl-down)" stopOpacity="0.02" />
                <stop offset="100%" stopColor="var(--pnl-down)" stopOpacity="0.22" />
              </linearGradient>
              <clipPath id="ol-ov-clip-up"><rect x={0} y={0} width={W} height={Math.max(0, zeroAnchor)} /></clipPath>
              <clipPath id="ol-ov-clip-down"><rect x={0} y={zeroAnchor} width={W} height={Math.max(0, H - zeroAnchor)} /></clipPath>
            </>
          ) : (
            <linearGradient id="ol-ov-curve" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor={strokeCol} stopOpacity="0.22" />
              <stop offset="100%" stopColor={strokeCol} stopOpacity="0.01" />
            </linearGradient>
          )}
        </defs>

        {yTicks.map((cleanVal) => {
          const ty = yOf(cleanVal);
          const isZero = cleanVal === 0 && metric === "cumulative_pnl";
          return (
            <g key={cleanVal}>
              <line x1={padL} y1={ty} x2={W - padR} y2={ty} stroke={isZero ? "var(--border-strong)" : "var(--border)"} strokeWidth={isZero ? 1.2 : 1} strokeDasharray={isZero ? undefined : "3 3"} />
              <text x={padL - 8} y={ty + 4} textAnchor="end" fill="var(--muted-foreground)" fontSize="11" className="font-mono tabular-nums">
                {privacyHidden ? "****" : `${metric === "cumulative_pnl" && cleanVal > 0 ? "+" : ""}${formatGroupedDecimal(Math.round(cleanVal).toString())}`}
              </text>
            </g>
          );
        })}

        {isPnlSplit ? (
          <>
            <path ref={areaRef} d={areaPath} fill="url(#ol-ov-up)" clipPath="url(#ol-ov-clip-up)" />
            <path ref={areaDownRef} d={areaPath} fill="url(#ol-ov-down)" clipPath="url(#ol-ov-clip-down)" />
            <path ref={pathRef} d={linePath} fill="none" stroke="var(--pnl-up)" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" clipPath="url(#ol-ov-clip-up)" />
            <path ref={pathDownRef} d={linePath} fill="none" stroke="var(--pnl-down)" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" clipPath="url(#ol-ov-clip-down)" />
          </>
        ) : (
          <>
            <path ref={areaRef} d={areaPath} fill="url(#ol-ov-curve)" />
            <path ref={pathRef} d={linePath} fill="none" stroke={strokeCol} strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" />
          </>
        )}

        {coords.map((c, idx) => (
          <circle
            key={c.pt.date}
            cx={c.x}
            cy={c.y}
            r={hoverIdx === idx ? 4.5 : coords.length <= 25 ? 2.4 : 0}
            fill={colorOfVal(c.val)}
            stroke="var(--surface)"
            strokeWidth={1.6}
          />
        ))}

        {hovered ? (
          <g className="pointer-events-none">
            <line x1={hovered.x} y1={padT} x2={hovered.x} y2={padT + plotH} stroke="var(--border-strong)" strokeDasharray="3 3" />
            <circle cx={hovered.x} cy={hovered.y} r={5} fill={colorOfVal(hovered.val)} stroke="var(--surface)" strokeWidth="2" />
          </g>
        ) : null}

      {coords.map((c, idx) => {
        if (idx !== 0 && idx !== coords.length - 1 && idx % labelStep !== 0) return null;
        if (idx > 0 && idx < coords.length - 1 && coords.length - 1 - idx < labelStep * 0.55) return null;
        return (
          <text key={c.pt.date} x={c.x} y={H - 6} textAnchor="middle" fill="var(--muted-foreground)" fontSize="11" className="font-mono tabular-nums">
            {c.pt.date.slice(5)}
          </text>
        );
      })}
      </svg>
    );
  };

  return (
    <section className="ol-surface-card flex h-full flex-col justify-between p-5">
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <div>
          <h2 className="text-[15.5px] font-bold text-foreground">近 30 日核心走势</h2>
          {metric === "net_worth" && fullNwPoints.length < 4 ? (
            <p className="mt-0.5 text-xs text-muted-foreground">
              总净资产自建档日起记录，可切「累计收益」看完整曲线
            </p>
          ) : null}
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <SegmentedControl
            ariaLabel="切换总览走势维度"
            value={metric}
            onChange={setMetric}
            options={[
              { value: "cumulative_pnl", label: "累计收益" },
              { value: "daily_pnl", label: "每日盈亏" },
              { value: "net_worth", label: "总净资产" },
            ]}
          />
          <Link href="/trends" className="inline-flex items-center gap-0.5 text-xs font-semibold text-accent-ink hover:underline">
            <span>完整统计</span>
            <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
          </Link>
        </div>
      </div>

      {renderChart()}
    </section>
  );
}

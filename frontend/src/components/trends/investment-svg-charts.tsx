"use client";
// 投资累计四线 SVG 走势曲线图：支持金额/收益率/净资产三口径、零轴上下分色裁剪与十字准星交互。

import { useEffect, useMemo, useRef, useState } from "react";
import gsap from "gsap";
import { BarChart3 } from "lucide-react";
import {
  type CurveMetric,
  buildCurvePlotPoints,
  buildCurveTooltipPayload,
  niceStep,
} from "@/components/trends/investment-curve-helpers";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { formatGroupedDecimal } from "@/lib/format";
import { prefersReducedMotion } from "@/lib/motion";

export type { CurveMetric };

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
  const svgRef = useRef<SVGSVGElement | null>(null);
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const pts = useMemo(
    () => buildCurvePlotPoints(curvePoints, metric),
    [curvePoints, metric],
  );

  // 按 path 总长度执行 GSAP 描线动画；完成后恢复原始虚线 data-dash，避免破坏分资产线型。
  useEffect(() => {
    setHoverIdx(null);
    const svg = svgRef.current;
    if (!svg || pts.length < 2 || prefersReducedMotion()) return;
    const ctx = gsap.context(() => {
      const lines = svg.querySelectorAll<SVGPathElement>("[data-curve-line]");
      lines.forEach((path) => {
        let len = 0;
        try {
          len = path.getTotalLength();
        } catch {
          len = 0;
        }
        if (len <= 0) return;
        const dashRestore = path.getAttribute("data-dash") ?? "";
        gsap.set(path, { strokeDasharray: len, strokeDashoffset: len });
        gsap.to(path, {
          strokeDashoffset: 0,
          duration: 0.55,
          ease: "power2.out",
          onComplete: () => {
            path.style.strokeDashoffset = "";
            path.style.strokeDasharray = dashRestore;
          },
        });
      });
      const areas = svg.querySelectorAll("[data-curve-area]");
      if (areas.length > 0) {
        gsap.fromTo(areas, { opacity: 0 }, { opacity: 1, duration: 0.55, ease: "power2.out" });
      }
    }, svg);
    return () => ctx.revert();
  }, [pts, metric]);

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

  const W = 640;
  const H = 250;
  const padL = 62;
  const padR = 22;
  const padT = 22;
  const padB = 34;
  const plotW = W - padL - padR;
  const plotH = H - padT - padB;

  const seriesVals: number[] = [];
  for (const p of pts) {
    seriesVals.push(p.total);
    if (metric === "money") {
      seriesVals.push(p.stock, p.fund, p.crypto);
    }
  }

  let minVal = metric === "net_worth" ? Math.min(...seriesVals) : Math.min(0, ...seriesVals);
  let maxVal = metric === "net_worth" ? Math.max(...seriesVals) : Math.max(0, ...seriesVals);
  const rawSpan = Math.max(maxVal - minVal, metric === "rate" ? 2 : 300);
  minVal -= rawSpan * 0.14;
  maxVal += rawSpan * 0.14;

  const stepTick = niceStep(maxVal - minVal, 4);
  minVal = Math.floor(minVal / stepTick) * stepTick;
  maxVal = Math.ceil(maxVal / stepTick) * stepTick;

  const yTicks: number[] = [];
  for (let v = minVal; v <= maxVal + stepTick * 0.001; v += stepTick) {
    yTicks.push(Math.abs(v) < stepTick * 0.01 ? 0 : v);
  }

  const yOf = (v: number) => padT + ((maxVal - v) / (maxVal - minVal || 1)) * plotH;
  const xOf = (i: number) => padL + (pts.length > 1 ? (i / (pts.length - 1)) * plotW : plotW / 2);
  const zeroAnchor = metric === "net_worth" ? padT + plotH : yOf(0);

  const buildPath = (pick: (p: (typeof pts)[number]) => number) =>
    pts.map((p, i) => `${i === 0 ? "M" : "L"}${xOf(i).toFixed(1)},${yOf(pick(p)).toFixed(1)}`).join(" ");

  const mainLine = buildPath((p) => p.total);
  const areaPath = `${mainLine} L${xOf(pts.length - 1).toFixed(1)},${zeroAnchor.toFixed(1)} L${xOf(0).toFixed(1)},${zeroAnchor.toFixed(1)} Z`;

  const maxTicks = 6;
  const stepLabel = Math.max(1, Math.ceil((pts.length - 1) / (maxTicks - 1)));
  const selIdx = pts.findIndex((p) => p.date && p.date === selectedDate);
  const hovered = hoverIdx !== null ? pts[hoverIdx] : null;
  // 非净资产口径沿零轴切分红绿渐变与裁剪区（适配 CN/Global 涨跌色语义变量）。
  const isPnlSplit = metric !== "net_worth";
  const colorOfVal = (v: number) =>
    isPnlSplit ? (v >= 0 ? "var(--pnl-up)" : "var(--pnl-down)") : "var(--primary)";
  const mainColor = colorOfVal(pts[pts.length - 1]?.total ?? 0);

  // 将鼠标屏幕 X 坐标按缩放比例映射回 viewBox 坐标系，定位距离最近的采样点。
  const findClosest = (clientX: number) => {
    const svgEl = svgRef.current;
    if (!svgEl) return { idx: 0, pt: pts[0] };
    const rect = svgEl.getBoundingClientRect();
    const svgX = ((clientX - rect.left) / (rect.width || 1)) * W;
    let bestIdx = 0;
    let bestDist = Infinity;
    pts.forEach((_p, i) => {
      const dist = Math.abs(xOf(i) - svgX);
      if (dist < bestDist) {
        bestDist = dist;
        bestIdx = i;
      }
    });
    return { idx: bestIdx, pt: pts[bestIdx] };
  };

  return (
    <svg
      ref={svgRef}
      viewBox={`0 0 ${W} ${H}`}
      className="h-[240px] w-full overflow-visible"
      role="img"
      aria-label="累计收益走势曲线图"
    >
      <defs>
        {isPnlSplit ? (
          <>
            <linearGradient id="ol-curve-up-grad" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="var(--pnl-up)" stopOpacity="0.20" />
              <stop offset="100%" stopColor="var(--pnl-up)" stopOpacity="0.02" />
            </linearGradient>
            <linearGradient id="ol-curve-down-grad" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="var(--pnl-down)" stopOpacity="0.02" />
              <stop offset="100%" stopColor="var(--pnl-down)" stopOpacity="0.20" />
            </linearGradient>
            <clipPath id="ol-curve-clip-up">
              <rect x={0} y={0} width={W} height={Math.max(0, zeroAnchor)} />
            </clipPath>
            <clipPath id="ol-curve-clip-down">
              <rect x={0} y={zeroAnchor} width={W} height={Math.max(0, H - zeroAnchor)} />
            </clipPath>
          </>
        ) : (
          <linearGradient id="ol-curve-area-grad" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor={mainColor} stopOpacity="0.20" />
            <stop offset="100%" stopColor={mainColor} stopOpacity="0.01" />
          </linearGradient>
        )}
      </defs>

      {yTicks.map((cleanVal) => {
        const y = yOf(cleanVal);
        const isZero = cleanVal === 0 && metric !== "net_worth";
        const lbl =
          privacyHidden && metric !== "rate"
            ? "****"
            : metric === "rate"
              ? `${cleanVal > 0 ? "+" : ""}${cleanVal.toFixed(1)}%`
              : `${cleanVal > 0 ? "+" : ""}${formatGroupedDecimal(Math.round(cleanVal).toString())}`;
        return (
          <g key={cleanVal}>
            <line
              x1={padL}
              y1={y}
              x2={W - padR}
              y2={y}
              stroke={isZero ? "var(--border-strong)" : "var(--border)"}
              strokeWidth={isZero ? 1.2 : 1}
              strokeDasharray={isZero ? undefined : "3 3"}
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

      {/* 零轴以上与零轴以下分别使用 clipPath 裁剪主线和面积渐变，避免跨零点颜色跳变 */}
      {isPnlSplit ? (
        <>
          <path data-curve-area d={areaPath} fill="url(#ol-curve-up-grad)" clipPath="url(#ol-curve-clip-up)" />
          <path data-curve-area d={areaPath} fill="url(#ol-curve-down-grad)" clipPath="url(#ol-curve-clip-down)" />
        </>
      ) : (
        <path data-curve-area d={areaPath} fill="url(#ol-curve-area-grad)" />
      )}

      {metric === "money" ? (
        <>
          <path
            data-curve-line
            data-dash="5 4"
            d={buildPath((p) => p.stock)}
            fill="none"
            stroke="var(--chart-1)"
            strokeWidth="1.75"
            strokeDasharray="5 4"
          />
          <path
            data-curve-line
            data-dash="3 3"
            d={buildPath((p) => p.fund)}
            fill="none"
            stroke="var(--chart-2)"
            strokeWidth="1.75"
            strokeDasharray="3 3"
          />
          <path
            data-curve-line
            data-dash="2 3"
            d={buildPath((p) => p.crypto)}
            fill="none"
            stroke="var(--chart-6)"
            strokeWidth="1.75"
            strokeDasharray="2 3"
          />
        </>
      ) : null}

      {isPnlSplit ? (
        <>
          <path
            data-curve-line
            data-dash=""
            d={mainLine}
            fill="none"
            stroke="var(--pnl-up)"
            strokeWidth="2.4"
            strokeLinecap="round"
            strokeLinejoin="round"
            clipPath="url(#ol-curve-clip-up)"
          />
          <path
            data-curve-line
            data-dash=""
            d={mainLine}
            fill="none"
            stroke="var(--pnl-down)"
            strokeWidth="2.4"
            strokeLinecap="round"
            strokeLinejoin="round"
            clipPath="url(#ol-curve-clip-down)"
          />
        </>
      ) : (
        <path
          data-curve-line
          data-dash=""
          d={mainLine}
          fill="none"
          stroke={mainColor}
          strokeWidth="2.4"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      )}

      {pts.map((p, i) => {
        if (i !== 0 && i !== pts.length - 1 && i % stepLabel !== 0) return null;
        if (i > 0 && i < pts.length - 1 && pts.length - 1 - i < stepLabel * 0.55) return null;
        return (
          <text
            key={`${p.label}-${i}`}
            x={xOf(i)}
            y={H - 8}
            textAnchor="middle"
            fill="var(--muted-foreground)"
            fontSize="11"
            className="font-mono tabular-nums"
          >
            {p.label}
          </text>
        );
      })}

      {selIdx >= 0 ? (
        <circle
          cx={xOf(selIdx)}
          cy={yOf(pts[selIdx].total)}
          r={4.5}
          fill="var(--primary)"
          stroke="var(--surface)"
          strokeWidth={2}
        />
      ) : null}

      {hoverIdx !== null && hovered ? (
        <g className="pointer-events-none">
          <line
            x1={xOf(hoverIdx)}
            y1={padT}
            x2={xOf(hoverIdx)}
            y2={H - padB}
            stroke="var(--primary)"
            strokeWidth="1"
            strokeDasharray="3 3"
          />
          <circle
            cx={xOf(hoverIdx)}
            cy={yOf(hovered.total)}
            r={5}
            fill={colorOfVal(hovered.total)}
            stroke="var(--surface)"
            strokeWidth="2"
          />
        </g>
      ) : null}

      <rect
        x={padL}
        y={padT}
        width={plotW}
        height={plotH}
        fill="transparent"
        className="cursor-crosshair"
        onMouseMove={(e) => {
          const { idx, pt } = findClosest(e.clientX);
          setHoverIdx(idx);
          showTooltip(buildCurveTooltipPayload(pt, metric, privacyHidden), e.clientX, e.clientY);
          moveTooltip(e.clientX, e.clientY);
        }}
        onMouseLeave={() => {
          setHoverIdx(null);
          hideTooltip();
        }}
        onClick={(e) => {
          const { pt } = findClosest(e.clientX);
          if (pt.date) {
            hideTooltip();
            onSelectDate(pt.date);
          }
        }}
      />
    </svg>
  );
}

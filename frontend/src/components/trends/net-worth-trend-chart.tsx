"use client";
// 总资产三维走势 SVG 曲线图：通过 ResizeObserver 自适应缩放，支持维度切换、图例显隐与十字准星交互。

import { useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import gsap from "gsap";
import { LineChart } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import {
  type AssetDimension,
  type AssetSeriesKey,
  type ChartRange,
  SERIES_KEYS,
  SERIES_META,
  type SeriesSummary,
  buildAssetTrendTooltip,
  computeAssetYAxis,
  computeSeriesSummary,
  filterAssetTrendPoints,
} from "@/components/trends/net-worth-trend-helpers";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { type TrendPointOut } from "@/lib/api/dashboard";
import {
  formatGroupedDecimal,
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";
import { prefersReducedMotion } from "@/lib/motion";

interface NetWorthTrendChartProps {
  points: TrendPointOut[];
  activeMonth: string;
  selectedDate: string | null;
  onSelectDate: (date: string) => void;
  baseCurrency: string;
  privacyHidden: boolean;
}

function TrendSummaryStrip({
  dimension,
  plotPoints,
  seriesSummaries,
  privacyHidden,
}: {
  dimension: AssetDimension;
  plotPoints: TrendPointOut[];
  seriesSummaries: Record<AssetSeriesKey, SeriesSummary | null>;
  privacyHidden: boolean;
}) {
  if (plotPoints.length === 0) return null;
  if (dimension === "all") {
    return (
      <div className="grid grid-cols-1 gap-2.5 sm:grid-cols-3">
        {SERIES_KEYS.map((key) => {
          const s = seriesSummaries[key];
          if (!s) return null;
          return (
            <div key={key} className="ol-metric-well flex items-center justify-between gap-2 px-3.5 py-2.5">
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[11px] text-muted-foreground">
                  <span className="h-2 w-2 shrink-0 rounded-full" style={{ backgroundColor: SERIES_META[key].color }} />
                  <span className="truncate">{SERIES_META[key].label}</span>
                </div>
                <div className="mt-0.5 text-sm font-bold text-foreground tabular-nums">
                  {formatMaskedMoney(s.last, privacyHidden)}
                </div>
              </div>
              <div className="shrink-0 text-right text-[11px] tabular-nums">
                <div className={`font-semibold ${isZeroAmount(s.delta) ? "text-muted-foreground" : pnlClass(s.delta)}`}>
                  {isZeroAmount(s.delta) ? "0.00" : formatSignedMaskedMoney(s.delta, privacyHidden)}
                </div>
                {s.pct ? (
                  <div className="text-muted-foreground">
                    {Number(s.pct) > 0 ? `+${s.pct}%` : `${s.pct}%`}
                  </div>
                ) : null}
              </div>
            </div>
          );
        })}
      </div>
    );
  }
  const s = seriesSummaries[dimension];
  if (!s) return null;
  return (
    <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-4">
      <div className="ol-metric-well px-3.5 py-2.5">
        <div className="text-[11px] text-muted-foreground">期初 ({plotPoints[0].date.slice(5)})</div>
        <div className="mt-0.5 text-sm font-bold text-foreground tabular-nums">{formatMaskedMoney(s.first, privacyHidden)}</div>
      </div>
      <div className="ol-metric-well px-3.5 py-2.5">
        <div className="text-[11px] text-muted-foreground">期末 ({plotPoints[plotPoints.length - 1].date.slice(5)})</div>
        <div className="mt-0.5 text-sm font-bold text-foreground tabular-nums">{formatMaskedMoney(s.last, privacyHidden)}</div>
      </div>
      <div className="ol-metric-well px-3.5 py-2.5">
        <div className="text-[11px] text-muted-foreground">区间变动</div>
        <div className={`mt-0.5 text-sm font-bold tabular-nums ${isZeroAmount(s.delta) ? "text-foreground" : pnlClass(s.delta)}`}>
          {isZeroAmount(s.delta) ? "0.00" : formatSignedMaskedMoney(s.delta, privacyHidden)}
          {s.pct ? (
            <span className="ml-1 text-[11px] font-medium">
              ({Number(s.pct) > 0 ? `+${s.pct}%` : `${s.pct}%`})
            </span>
          ) : null}
        </div>
      </div>
      <div className="ol-metric-well px-3.5 py-2.5">
        <div className="text-[11px] text-muted-foreground">最高 / 最低</div>
        <div className="mt-0.5 truncate text-xs font-semibold text-foreground tabular-nums">{formatMaskedMoney(s.max, privacyHidden)} / {formatMaskedMoney(s.min, privacyHidden)}</div>
      </div>
    </div>
  );
}

export function NetWorthTrendChart({
  points,
  activeMonth,
  selectedDate,
  onSelectDate,
  baseCurrency,
  privacyHidden,
}: NetWorthTrendChartProps) {
  const [dimension, setDimension] = useState<AssetDimension>("all");
  const [chartRange, setChartRange] = useState<ChartRange>("all");
  const [visibleSeries, setVisibleSeries] = useState<Record<AssetSeriesKey, boolean>>({
    net_worth: true,
    invest_total: true,
    cash_total: true,
  });
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const [chartWidth, setChartWidth] = useState(1060);
  const plotWrapRef = useRef<HTMLDivElement | null>(null);
  const svgRef = useRef<SVGSVGElement | null>(null);
  const hoverIdxRef = useRef<number | null>(null);
  const { showTooltip, moveTooltip, hideTooltip, isTooltipVisible } = useChartTooltip();

  // 监听容器真实宽度并同步 SVG viewBox（下限 420px），防止宽窄屏切换时文字与线宽拉伸畸变。
  useLayoutEffect(() => {
    const el = plotWrapRef.current;
    if (!el) return;
    const sync = () => { if (el.clientWidth > 0) setChartWidth(Math.max(420, Math.round(el.clientWidth))); };
    sync();
    if (typeof ResizeObserver === "undefined") return;
    const ro = new ResizeObserver(sync);
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  const { plotPoints, excludedEarlyCount } = useMemo(
    () => filterAssetTrendPoints(points, dimension, chartRange, activeMonth),
    [points, dimension, chartRange, activeMonth],
  );
  const activeSeriesKeys = useMemo<AssetSeriesKey[]>(
    () => (dimension !== "all" ? [dimension] : SERIES_KEYS.filter((k) => visibleSeries[k])),
    [dimension, visibleSeries],
  );
  const seriesSummaries = useMemo(() => ({
    net_worth: computeSeriesSummary(plotPoints, "net_worth"),
    invest_total: computeSeriesSummary(plotPoints, "invest_total"),
    cash_total: computeSeriesSummary(plotPoints, "cash_total"),
  }), [plotPoints]);

  // 按路径长度执行 GSAP 描线动画；完成后清除内联 dash 属性，避免宽度自适应缩放时被旧长度裁剪。
  useEffect(() => {
    hoverIdxRef.current = null;
    setHoverIdx(null);
    const svg = svgRef.current;
    if (!svg || plotPoints.length < 2 || prefersReducedMotion()) return;
    const ctx = gsap.context(() => {
      svg.querySelectorAll<SVGPathElement>("[data-nw-curve-line]").forEach((path) => {
        let len = 0;
        try { len = path.getTotalLength(); } catch { len = 0; }
        if (len <= 0) return;
        gsap.set(path, { strokeDasharray: len, strokeDashoffset: len });
        gsap.to(path, {
          strokeDashoffset: 0,
          duration: 0.55,
          ease: "power2.out",
          onComplete: () => {
            path.style.strokeDashoffset = "";
            path.style.strokeDasharray = "";
          },
        });
      });
      const area = svg.querySelector("[data-nw-curve-area]");
      if (area) gsap.fromTo(area, { opacity: 0 }, { opacity: 1, duration: 0.55, ease: "power2.out" });
    }, svg);
    return () => ctx.revert();
  }, [plotPoints, dimension, visibleSeries]);

  // 至少保留一条可见曲线，防止全部关闭后出现空坐标轴。
  function toggleSeries(key: AssetSeriesKey) {
    setVisibleSeries((prev) => {
      const next = { ...prev, [key]: !prev[key] };
      return SERIES_KEYS.some((k) => next[k]) ? next : prev;
    });
  }

  const W = chartWidth, H = 340, padL = 62, padR = 16, padT = 16, padB = 28;
  const plotW = Math.max(120, W - padL - padR), plotH = H - padT - padB;

  const renderChart = () => {
    if (plotPoints.length === 0) {
      return (
        <EmptyState
          icon={LineChart}
          title="当前范围暂无完整资产快照"
          description="总资产与资金账户曲线自全资产建账日起记录，可切换「投资总资产」或「全部」时间范围查看。"
          compact
        />
      );
    }

    const { minVal, maxVal, yTicks } = computeAssetYAxis(plotPoints, activeSeriesKeys);

    const yOf = (v: number) => padT + ((maxVal - v) / (maxVal - minVal || 1)) * plotH;
    const xOf = (i: number) =>
      padL + (plotPoints.length > 1 ? (i / (plotPoints.length - 1)) * plotW : plotW / 2);
    const buildLine = (key: AssetSeriesKey) =>
      plotPoints.map((p, i) => `${i === 0 ? "M" : "L"}${xOf(i).toFixed(1)},${yOf(Number(p[key])).toFixed(1)}`).join(" ");

    const areaKey: AssetSeriesKey | null =
      dimension !== "all" ? dimension : visibleSeries.net_worth ? "net_worth" : null;
    const areaPath =
      areaKey && plotPoints.length >= 2
        ? `${buildLine(areaKey)} L${xOf(plotPoints.length - 1).toFixed(1)},${(padT + plotH).toFixed(1)} L${xOf(0).toFixed(1)},${(padT + plotH).toFixed(1)} Z`
        : null;
    const areaColor = areaKey ? SERIES_META[areaKey].color : "var(--chart-1)";
    const labelStep = Math.max(1, Math.ceil((plotPoints.length - 1) / 8));
    const selIdx = plotPoints.findIndex((p) => p.date === selectedDate);
    const hovered = hoverIdx !== null ? plotPoints[hoverIdx] : null;

    // 将鼠标屏幕 X 映射回绘图区 [padL, W - padR] 线性反推最近点位索引。
    const findClosest = (clientX: number) => {
      const svgEl = svgRef.current;
      if (!svgEl || plotPoints.length === 1) return { idx: 0, pt: plotPoints[0] };
      const rect = svgEl.getBoundingClientRect();
      const rawSvgX = ((clientX - rect.left) / (rect.width || 1)) * W;
      const clampedX = Math.max(padL, Math.min(W - padR, rawSvgX));
      const ratio = (clampedX - padL) / (plotW || 1);
      const idx = Math.max(0, Math.min(plotPoints.length - 1, Math.round(ratio * (plotPoints.length - 1))));
      return { idx, pt: plotPoints[idx] };
    };

    return (
      <svg
        ref={svgRef}
        viewBox={`0 0 ${W} ${H}`}
        width={W}
        height={H}
        className="block w-full overflow-visible"
        style={{ height: H }}
        role="img"
        aria-label="总资产多维走势曲线图"
      >
        <defs>
          <linearGradient id="ol-nw-area-grad" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor={areaColor} stopOpacity="0.22" />
            <stop offset="100%" stopColor={areaColor} stopOpacity="0.01" />
          </linearGradient>
        </defs>
        {yTicks.map((tv) => (
          <g key={tv}>
            <line x1={padL} y1={yOf(tv)} x2={W - padR} y2={yOf(tv)} stroke="var(--border-strong)" strokeOpacity="0.5" strokeWidth="1" strokeDasharray="3 3" />
            <text x={padL - 8} y={yOf(tv) + 4} textAnchor="end" fill="var(--muted-foreground)" fontSize="11" className="font-mono tabular-nums">
              {privacyHidden ? "****" : formatGroupedDecimal(Math.round(tv).toString())}
            </text>
          </g>
        ))}
        {areaPath ? <path data-nw-curve-area d={areaPath} fill="url(#ol-nw-area-grad)" /> : null}
        {activeSeriesKeys.map((key) =>
          plotPoints.length === 1 ? (
            <line key={key} x1={padL} y1={yOf(Number(plotPoints[0][key]))} x2={W - padR} y2={yOf(Number(plotPoints[0][key]))} stroke={SERIES_META[key].color} strokeOpacity="0.4" strokeDasharray="4 4" />
          ) : (
            <path key={key} data-nw-curve-line d={buildLine(key)} fill="none" stroke={SERIES_META[key].color} strokeWidth={SERIES_META[key].strokeWidth} strokeLinecap="round" strokeLinejoin="round" />
          ),
        )}
        {plotPoints.length <= 24
          ? plotPoints.map((p, i) =>
              activeSeriesKeys.map((key) => (
                <circle key={`${key}-${p.date}`} cx={xOf(i)} cy={yOf(Number(p[key]))} r={plotPoints.length === 1 ? 5 : 2.6} fill={SERIES_META[key].color} stroke="var(--surface)" strokeWidth={1.5} />
              )),
            )
          : null}
        {plotPoints.map((p, i) => {
          if (i !== 0 && i !== plotPoints.length - 1 && i % labelStep !== 0) return null;
          if (i > 0 && i < plotPoints.length - 1 && plotPoints.length - 1 - i < labelStep * 0.55) return null;
          return (
            <text key={p.date} x={xOf(i)} y={H - 8} textAnchor="middle" fill="var(--muted-foreground)" fontSize="11" className="font-mono tabular-nums">
              {p.date.slice(5)}
            </text>
          );
        })}
        {selIdx >= 0
          ? activeSeriesKeys.map((key) => (
              <circle key={`sel-${key}`} cx={xOf(selIdx)} cy={yOf(Number(plotPoints[selIdx][key]))} r={5.5} fill="none" stroke={SERIES_META[key].color} strokeWidth={2} className="pointer-events-none" />
            ))
          : null}
        {hoverIdx !== null && hovered ? (
          <g className="pointer-events-none">
            <line x1={xOf(hoverIdx)} y1={padT} x2={xOf(hoverIdx)} y2={H - padB} stroke="var(--primary)" strokeWidth="1" strokeDasharray="3 3" />
            {activeSeriesKeys.map((key) => (
              <circle key={`hov-${key}`} cx={xOf(hoverIdx)} cy={yOf(Number(hovered[key]))} r={5} fill={SERIES_META[key].color} stroke="var(--surface)" strokeWidth={2} />
            ))}
          </g>
        ) : null}
        <rect
          x={0} y={0} width={W} height={H} fill="transparent" className="cursor-crosshair"
          onMouseMove={(e) => {
            const { idx, pt } = findClosest(e.clientX);
            // 仅在索引切换或悬浮卡被隐藏时才更新 React 状态，降低十字准星拖动重绘开销。
            if (hoverIdxRef.current !== idx || !isTooltipVisible()) {
              hoverIdxRef.current = idx;
              setHoverIdx(idx);
              showTooltip(buildAssetTrendTooltip(pt, baseCurrency, privacyHidden), e.clientX, e.clientY);
            } else {
              moveTooltip(e.clientX, e.clientY);
            }
          }}
          onMouseLeave={() => {
            hoverIdxRef.current = null;
            setHoverIdx(null);
            hideTooltip();
          }}
          onClick={(e) => {
            const { pt } = findClosest(e.clientX);
            hoverIdxRef.current = null;
            setHoverIdx(null);
            hideTooltip();
            onSelectDate(pt.date);
          }}
        />
      </svg>
    );
  };

  return (
    <div className="space-y-3.5">
      <div className="flex flex-wrap items-center justify-between gap-2.5">
        <SegmentedControl
          ariaLabel="选择总资产统计维度"
          value={dimension}
          onChange={setDimension}
          options={[
            { value: "all", label: "全部对比" },
            { value: "net_worth", label: "总资产" },
            { value: "invest_total", label: "投资总资产" },
            { value: "cash_total", label: "资金账户" },
          ]}
        />
        <div className="flex flex-wrap items-center gap-2">
          {dimension === "all" ? (
            <div className="flex flex-wrap items-center gap-1.5">
              {SERIES_KEYS.map((key) => {
                const active = visibleSeries[key];
                return (
                  <button
                    key={key}
                    type="button"
                    aria-pressed={active}
                    onClick={() => toggleSeries(key)}
                    className={`inline-flex cursor-pointer items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px] font-medium transition-colors ${
                      active ? "border-border-strong bg-surface text-foreground" : "border-border/50 bg-transparent text-muted-foreground opacity-55"
                    }`}
                  >
                    <span className="h-2 w-2 rounded-full" style={{ backgroundColor: SERIES_META[key].color }} />
                    <span>{SERIES_META[key].label}</span>
                  </button>
                );
              })}
            </div>
          ) : null}
          <SegmentedControl
            ariaLabel="选择走势时间范围"
            value={chartRange}
            onChange={setChartRange}
            options={[
              { value: "all", label: "全部" },
              { value: "30d", label: "近30日" },
              { value: "month", label: "当前月" },
            ]}
          />
        </div>
      </div>

      <TrendSummaryStrip
        dimension={dimension}
        plotPoints={plotPoints}
        seriesSummaries={seriesSummaries}
        privacyHidden={privacyHidden}
      />

      <div className="ol-metric-well px-2.5 pt-3 pb-2.5">
        <div ref={plotWrapRef} className="w-full">{renderChart()}</div>
        {excludedEarlyCount > 0 ? (
          <p className="mt-1.5 px-1.5 text-[11px] text-muted-foreground">
            全资产与资金账户曲线自建账日起记录（共 {plotPoints.length} 个完整采样日，已排除 {excludedEarlyCount} 日早期纯投资记录）。
          </p>
        ) : null}
      </div>
    </div>
  );
}

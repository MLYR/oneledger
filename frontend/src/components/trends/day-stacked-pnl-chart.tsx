"use client";
// 区间每日多资产双向堆叠柱图：按股票/基金/加密现货/合约分色切片，固定左轴并支持自适应横滑。

import { useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import { BarChart3, ChevronLeft, ChevronRight } from "lucide-react";
import { formatSigned } from "@/components/investments/positions-table";
import { niceHalfStep } from "@/components/trends/investment-grouped-bar-chart";
import { type ChartTooltipPayload, useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import type { TrendPointOut } from "@/lib/api/dashboard";
import {
  ASSET_CLASS_ORDER,
  ASSET_CLASS_PALETTE,
  type KnownAssetClass,
  normalizeAssetClass,
} from "@/lib/chart-palette";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatGroupedDecimal, formatSignedMaskedMoney } from "@/lib/format";
import { animateSvgBars } from "@/lib/motion";

interface StackedDayColumn {
  point: TrendPointOut;
  byClass: Map<KnownAssetClass, bigint>;
  posTotal: bigint;
  negTotal: bigint;
}

interface DayStackedPnlChartProps {
  points: TrendPointOut[];
  selectedDate: string;
  onSelectDate: (d: string) => void;
  baseCurrency: string;
  privacyHidden: boolean;
}

export function DayStackedPnlChart({
  points,
  selectedDate,
  onSelectDate,
  baseCurrency,
  privacyHidden,
}: DayStackedPnlChartProps) {
  const scrollWrapRef = useRef<HTMLDivElement | null>(null);
  const svgRef = useRef<SVGSVGElement | null>(null);
  const [viewportW, setViewportW] = useState(540);
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const { columns, presentClasses, maxAbsNum } = useMemo(() => {
    // 排除休市日，避免空柱占用槽位；按 BigInt 定点缩放汇总正负堆叠高度杜绝浮点误差。
    const trading = points.filter((p) => p.settlement_status !== "non_trading");
    const seen = new Set<KnownAssetClass>();
    const cols: StackedDayColumn[] = [];
    let maxAbs = 0;

    for (const pt of trading) {
      const byClass = new Map<KnownAssetClass, bigint>();
      // 优先按当日持仓明细精确拆分资产类别（如加密现货/合约）；无明细时回退为股/基汇总。
      if (pt.items && pt.items.length > 0) {
        for (const it of pt.items) {
          const val = parseDecimalScaled(it.pnl_base) ?? 0n;
          if (val === 0n) continue;
          const cls = normalizeAssetClass(String(it.asset_class), it.category);
          byClass.set(cls, (byClass.get(cls) ?? 0n) + val);
          seen.add(cls);
        }
      } else {
        const sVal = parseDecimalScaled(pt.stock_pnl) ?? 0n;
        const fVal = parseDecimalScaled(pt.fund_pnl) ?? 0n;
        if (sVal !== 0n) {
          byClass.set("CN_STOCK", sVal);
          seen.add("CN_STOCK");
        }
        if (fVal !== 0n) {
          byClass.set("CN_QDII", fVal);
          seen.add("CN_QDII");
        }
      }

      let posTotal = 0n;
      let negTotal = 0n;
      for (const v of byClass.values()) {
        if (v > 0n) posTotal += v;
        else if (v < 0n) negTotal += v;
      }
      const posNum = Number(formatScaledDecimal(posTotal, 2));
      const negNum = Math.abs(Number(formatScaledDecimal(negTotal, 2)));
      maxAbs = Math.max(maxAbs, posNum, negNum);
      cols.push({ point: pt, byClass, posTotal, negTotal });
    }

    return {
      columns: cols,
      presentClasses: ASSET_CLASS_ORDER.filter((c) => seen.has(c)),
      maxAbsNum: niceHalfStep(Math.max(maxAbs, 100) * 1.15),
    };
  }, [points]);

  // 借助 ResizeObserver 动态跟踪可视容器宽度，窄窗下自动切换横滑模式。
  useLayoutEffect(() => {
    const el = scrollWrapRef.current;
    if (!el) return;
    const sync = () => {
      if (el.clientWidth > 0) setViewportW(Math.round(el.clientWidth));
    };
    sync();
    if (typeof ResizeObserver === "undefined") return;
    const ro = new ResizeObserver(sync);
    ro.observe(el);
    return () => ro.disconnect();
  }, [columns.length]);

  // 时间区间变更后自动滚到最新交易日，并重播堆叠柱条纵向缩放动画。
  useEffect(() => {
    const el = scrollWrapRef.current;
    if (el) el.scrollLeft = el.scrollWidth;
    setHoverIdx(null);
    animateSvgBars(svgRef.current, "[data-stack-seg]", "y");
  }, [columns.length, points]);

  if (columns.length === 0) {
    return (
      <div className="border-t border-border pt-3">
        <EmptyState
          icon={BarChart3}
          title="当前区间暂无交易日收益柱图"
          description="切换上方时间范围或同步行情后将展示各持仓种类每日收益分布。"
          compact
        />
      </div>
    );
  }

  const minSlotW = 36;
  const needScroll = columns.length * minSlotW > viewportW;
  const chartW = needScroll ? columns.length * minSlotW : Math.max(viewportW, 240);
  const slotW = chartW / columns.length;
  const barW = Math.min(26, Math.max(12, slotW * 0.62));
  const labelStep = needScroll ? Math.max(1, Math.ceil(46 / slotW)) : Math.max(1, Math.ceil(columns.length / 8));

  const H = 196;
  const padT = 12;
  const padB = 26;
  const plotH = H - padT - padB;
  const zeroY = padT + plotH / 2;
  const halfH = plotH / 2;
  const axisW = 54;

  function scrollByDir(dir: -1 | 1) {
    const el = scrollWrapRef.current;
    if (!el) return;
    el.scrollBy({ left: dir * Math.max(180, el.clientWidth * 0.7), behavior: "smooth" });
  }

  function buildTooltip(col: StackedDayColumn): ChartTooltipPayload {
    const pt = col.point;
    const statusLabel =
      pt.settlement_status === "pending_qdii"
        ? "QDII 待公布"
        : pt.settlement_status === "intraday"
          ? "盘中估算"
          : "已完整结算";
    const rows: ChartTooltipPayload["rows"] = [
      {
        label: "当日总盈亏",
        value: `${formatSignedMaskedMoney(pt.daily_pnl, privacyHidden)}${
          pt.daily_pnl_pct ? ` (${formatSigned(pt.daily_pnl_pct)}%)` : ""
        }`,
        color: Number(pt.daily_pnl) >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
        emphasis: true,
      },
    ];
    for (const cls of ASSET_CLASS_ORDER) {
      const val = col.byClass.get(cls);
      if (!val || val === 0n) continue;
      rows.push({
        label: ASSET_CLASS_PALETTE[cls].label,
        value: `${formatSignedMaskedMoney(formatScaledDecimal(val, 2), privacyHidden)} ${baseCurrency}`,
        color: ASSET_CLASS_PALETTE[cls].color,
      });
    }
    return {
      title: pt.date,
      subtitle: statusLabel,
      rows,
      footer: "点击查看当日持仓归因",
    };
  }

  return (
    <div className="space-y-2 border-t border-border pt-3">
      <div className="flex flex-wrap items-center justify-between gap-2 text-[11px]">
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-muted-foreground">
          <span className="font-semibold text-foreground">区间收益分布 ({columns.length} 日)</span>
          {presentClasses.map((cls) => (
            <span key={cls} className="inline-flex items-center gap-1">
              <span
                className="inline-block h-2 w-2 rounded-[2px]"
                style={{ backgroundColor: ASSET_CLASS_PALETTE[cls].color }}
                aria-hidden="true"
              />
              <span>{ASSET_CLASS_PALETTE[cls].label}</span>
            </span>
          ))}
        </div>

        {needScroll ? (
          <div className="flex items-center gap-1">
            <button
              type="button"
              aria-label="向左滚动柱图"
              onClick={() => scrollByDir(-1)}
              className="ol-tool-btn h-6 w-6 px-0"
            >
              <ChevronLeft className="h-3 w-3" aria-hidden="true" />
            </button>
            <button
              type="button"
              aria-label="向右滚动柱图"
              onClick={() => scrollByDir(1)}
              className="ol-tool-btn h-6 w-6 px-0"
            >
              <ChevronRight className="h-3 w-3" aria-hidden="true" />
            </button>
          </div>
        ) : null}
      </div>

      <div className="flex w-full rounded-[var(--radius-sm)] bg-surface-subtle/50 px-1 py-1.5" onMouseLeave={() => { setHoverIdx(null); hideTooltip(); }}>
        {/* 固定左侧 Y 轴 */}
        <svg width={axisW} height={H} className="shrink-0" aria-hidden="true">
          {[-1, -0.5, 0, 0.5, 1].map((r) => {
            const y = zeroY - r * halfH;
            const v = r * maxAbsNum;
            const lbl =
              privacyHidden && r !== 0
                ? "****"
                : `${v > 0 ? "+" : ""}${formatGroupedDecimal(Math.round(v).toString())}`;
            return (
              <text
                key={r}
                x={axisW - 6}
                y={y + 4}
                textAnchor="end"
                fill="var(--muted-foreground)"
                fontSize="10"
                className="font-mono tabular-nums"
              >
                {lbl}
              </text>
            );
          })}
        </svg>

        {/* 右侧可横移堆叠柱图 */}
        <div ref={scrollWrapRef} className="min-w-0 flex-1 overflow-x-auto pb-1">
          <svg
            ref={svgRef}
            width={chartW}
            height={H}
            viewBox={`0 0 ${chartW} ${H}`}
            className="block"
            role="img"
            aria-label="各持仓种类每日收益堆叠柱状图"
          >
            {[-1, -0.5, 0, 0.5, 1].map((r) => {
              const y = zeroY - r * halfH;
              return (
                <line
                  key={r}
                  x1={0}
                  y1={y}
                  x2={chartW}
                  y2={y}
                  stroke={r === 0 ? "var(--border-strong)" : "var(--border)"}
                  strokeWidth={r === 0 ? 1.2 : 1}
                  strokeDasharray={r === 0 ? undefined : "3 3"}
                  className="pointer-events-none"
                />
              );
            })}

            {columns.map((col, idx) => {
              const slotX = idx * slotW;
              const cx = slotX + slotW / 2;
              const isSel = col.point.date === selectedDate;
              const isHover = hoverIdx === idx;
              const showLabel =
                idx === 0 || idx === columns.length - 1 || idx % labelStep === 0;

              // 从零轴分别向上累加盈利切片、向下累加亏损切片，保证双向堆叠不重叠。
              let posCursor = zeroY;
              let negCursor = zeroY;
              const segs: Array<{ key: string; y: number; h: number; color: string; isUp: boolean }> = [];

              for (const cls of ASSET_CLASS_ORDER) {
                const rawVal = col.byClass.get(cls);
                if (!rawVal || rawVal === 0n) continue;
                const valNum = Number(formatScaledDecimal(rawVal, 2));
                const segH = Math.max(2, (Math.abs(valNum) / maxAbsNum) * halfH);
                if (rawVal > 0n) {
                  posCursor -= segH;
                  segs.push({ key: cls, y: posCursor, h: segH, color: ASSET_CLASS_PALETTE[cls].color, isUp: true });
                } else {
                  segs.push({ key: cls, y: negCursor, h: segH, color: ASSET_CLASS_PALETTE[cls].color, isUp: false });
                  negCursor += segH;
                }
              }

              return (
                <g
                  key={col.point.date}
                  className="cursor-pointer"
                  onClick={() => {
                    hideTooltip();
                    onSelectDate(col.point.date);
                  }}
                  onMouseEnter={(e) => {
                    setHoverIdx(idx);
                    showTooltip(buildTooltip(col), e.clientX, e.clientY);
                  }}
                  onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                  onMouseLeave={() => {
                    setHoverIdx(null);
                    hideTooltip();
                  }}
                >
                  {/* 整列全高透明热区接收交互，柱体禁用指针事件防细切片闪烁失焦 */}
                  <rect
                    x={slotX}
                    y={padT}
                    width={slotW}
                    height={plotH}
                    rx={4}
                    pointerEvents="all"
                    fill={isHover || isSel ? "var(--accent-soft)" : "transparent"}
                    opacity={isHover ? 0.55 : isSel ? 0.35 : 0}
                  />
                  {segs.map((s) => (
                    <rect
                      key={s.key}
                      data-stack-seg
                      x={cx - barW / 2}
                      y={s.y}
                      width={barW}
                      height={s.h}
                      rx={2}
                      fill={s.color}
                      opacity={hoverIdx === null || isHover || isSel ? 1 : 0.45}
                      style={{ transformOrigin: `${cx}px ${zeroY}px` }}
                      className="pointer-events-none transition-opacity"
                    />
                  ))}
                  {isSel ? (
                    <rect
                      x={slotX + 1}
                      y={padT}
                      width={Math.max(2, slotW - 2)}
                      height={plotH}
                      rx={4}
                      fill="none"
                      stroke="var(--primary)"
                      strokeWidth={1.2}
                      className="pointer-events-none"
                    />
                  ) : null}
                  {showLabel ? (
                    <text
                      x={cx}
                      y={H - 7}
                      textAnchor="middle"
                      fill={isSel ? "var(--accent-ink)" : "var(--muted-foreground)"}
                      fontWeight={isSel ? 700 : 500}
                      fontSize="10"
                      className="pointer-events-none font-mono tabular-nums"
                    >
                      {col.point.date.slice(5)}
                    </text>
                  ) : null}
                </g>
              );
            })}
          </svg>
        </div>
      </div>
    </div>
  );
}

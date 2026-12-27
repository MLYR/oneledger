"use client";
// 区间收支双向对比柱图：支持按日/按周粒度切换、日均支出基线与整列悬停下钻流水。

import { useEffect, useMemo, useRef, useState } from "react";
import { BarChart3 } from "lucide-react";
import { niceStep } from "@/components/trends/investment-curve-helpers";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type { DailyExpensePoint } from "@/lib/api/dashboard";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatGroupedDecimal, formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";
import { animateSvgBars } from "@/lib/motion";

export {
  AccountExpenseBars,
  CategoryExpenseDonut,
} from "@/components/trends/expense-category-account-charts";

// 按 UTC 计算 ISO 周一日期作为周桶键，防止跨时区导致周归属偏移。
function getIsoWeekKey(isoDate: string): string {
  const dt = new Date(`${isoDate}T00:00:00Z`);
  const dow = (dt.getUTCDay() + 6) % 7;
  const monday = new Date(dt);
  monday.setUTCDate(dt.getUTCDate() - dow);
  return monday.toISOString().slice(0, 10);
}

interface ExpenseTrendChartProps {
  dailySeries: DailyExpensePoint[];
  avgDailyExpense: string;
  baseCurrency: string;
  selectedDay: string | null;
  onSelectDay: (d: string) => void;
  privacyHidden: boolean;
}

export function ExpenseTrendChart({
  dailySeries,
  avgDailyExpense,
  baseCurrency,
  selectedDay,
  onSelectDay,
  privacyHidden,
}: ExpenseTrendChartProps) {
  const [granularity, setGranularity] = useState<"day" | "week">("day");
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const svgRef = useRef<SVGSVGElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const buckets = useMemo(() => {
    if (granularity === "day") {
      return dailySeries.map((d) => ({
        key: d.date,
        label: d.date.slice(5),
        expense: Number(d.amount),
        income: Number(d.income_amount ?? 0),
        rawExpense: d.amount,
        rawIncome: d.income_amount ?? "0.00",
        rawNet: d.net_amount ?? "0.00",
        txCount: d.tx_count ?? 0,
        clickable: true,
      }));
    }
    // 按周聚合使用 BigInt 缩放累加避免浮点误差，且按周柱条不支持下钻单日流水。
    const groups = new Map<
      string,
      { exp: bigint; inc: bigint; net: bigint; count: number }
    >();
    for (const d of dailySeries) {
      const wk = getIsoWeekKey(d.date);
      const cur = groups.get(wk) ?? { exp: 0n, inc: 0n, net: 0n, count: 0 };
      cur.exp += parseDecimalScaled(d.amount) ?? 0n;
      cur.inc += parseDecimalScaled(d.income_amount) ?? 0n;
      cur.net += parseDecimalScaled(d.net_amount) ?? 0n;
      cur.count += d.tx_count ?? 0;
      groups.set(wk, cur);
    }
    return Array.from(groups.entries()).map(([wk, g]) => {
      const rawExpense = formatScaledDecimal(g.exp, 2);
      const rawIncome = formatScaledDecimal(g.inc, 2);
      const rawNet = formatScaledDecimal(g.net, 2);
      return {
        key: `${wk} 周`,
        label: `${wk.slice(5)}周`,
        expense: Number(rawExpense),
        income: Number(rawIncome),
        rawExpense,
        rawIncome,
        rawNet,
        txCount: g.count,
        clickable: false,
      };
    });
  }, [dailySeries, granularity]);

  useEffect(() => {
    setHoverIdx(null);
    if (buckets.length > 0) {
      animateSvgBars(svgRef.current, "[data-exp-bar]", "y");
    }
  }, [buckets]);

  if (buckets.length === 0) {
    return (
      <EmptyState
        icon={BarChart3}
        title="当前区间暂无收支走势数据"
        description="新增记账流水或扩大时间区间后将自动绘制每日支出与收入对比柱图。"
        compact
      />
    );
  }

  const W = 640;
  const H = 228;
  const padL = 52;
  const padR = 14;
  const padT = 16;
  const padB = 28;
  const plotW = W - padL - padR;
  const plotH = H - padT - padB;
  const baselineY = padT + plotH;

  // 仅按日视图纳入日均支出虚线并参与纵轴上限估算，避免按周尺度被单日均值干扰。
  const avgNum = Number(avgDailyExpense) || 0;
  const rawMax = Math.max(
    ...buckets.flatMap((b) => [b.expense, b.income]),
    granularity === "day" ? avgNum : 0,
    10,
  );
  const stepTick = niceStep(rawMax * 1.15, 3);
  const maxVal = Math.max(stepTick, Math.ceil((rawMax * 1.12) / stepTick) * stepTick);
  const yTicks: number[] = [];
  for (let v = 0; v <= maxVal + stepTick * 0.001; v += stepTick) {
    yTicks.push(v);
  }

  const slotW = plotW / Math.max(buckets.length, 1);
  const pairW = Math.min(26, Math.max(7, slotW * 0.68));
  const barW = Math.max(3.5, pairW / 2 - 1);
  const avgY =
    granularity === "day" && avgNum > 0 ? baselineY - (avgNum / maxVal) * plotH : null;
  const labelStep = Math.max(1, Math.ceil(buckets.length / 5));

  return (
    <div className="flex h-full flex-col justify-between space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h2 className="text-[15.5px] font-bold text-foreground">区间收支趋势 ({baseCurrency})</h2>
          <p className="text-[11.5px] text-muted-foreground">
            悬浮柱条看详情；按日视图点击任意日期下钻流水
          </p>
        </div>
        <SegmentedControl
          ariaLabel="切换收支趋势粒度"
          value={granularity}
          onChange={setGranularity}
          options={[
            { value: "day", label: "按日" },
            { value: "week", label: "按周" },
          ]}
        />
      </div>

      <svg
        ref={svgRef}
        viewBox={`0 0 ${W} ${H}`}
        className="h-[228px] w-full"
        role="img"
        aria-label="收支双向趋势图"
        onMouseLeave={() => {
          setHoverIdx(null);
          hideTooltip();
        }}
      >
        {yTicks.map((tick) => {
          const ty = baselineY - (tick / maxVal) * plotH;
          const isZero = tick === 0;
          return (
            <g key={tick}>
              <line
                x1={padL}
                y1={ty}
                x2={W - padR}
                y2={ty}
                stroke={isZero ? "var(--border-strong)" : "var(--border)"}
                strokeWidth={isZero ? 1.2 : 1}
                strokeDasharray={isZero ? undefined : "3 3"}
              />
              <text
                x={padL - 8}
                y={ty + 4}
                textAnchor="end"
                fill="var(--muted-foreground)"
                fontSize="10.5"
                className="font-mono tabular-nums"
              >
                {privacyHidden && tick > 0
                  ? "****"
                  : formatGroupedDecimal(Math.round(tick).toString())}
              </text>
            </g>
          );
        })}

        {avgY !== null ? (
          <line
            x1={padL}
            y1={avgY}
            x2={W - padR}
            y2={avgY}
            stroke="var(--chart-3)"
            strokeWidth="1.35"
            strokeDasharray="5 4"
            className="pointer-events-none"
          />
        ) : null}

        {buckets.map((b, idx) => {
          const cx = padL + idx * slotW + slotW / 2;
          const expH = (b.expense / maxVal) * plotH;
          const incH = (b.income / maxVal) * plotH;
          const isSel = b.clickable && selectedDay === b.key;
          const isHover = hoverIdx === idx;
          const showLbl =
            (idx === 0 || idx === buckets.length - 1 || idx % labelStep === 0) &&
            !(idx > 0 && idx < buckets.length - 1 && buckets.length - 1 - idx < labelStep * 0.55);

          return (
            <g
              key={b.key}
              className={b.clickable ? "cursor-pointer" : "cursor-default"}
              onClick={() => b.clickable && onSelectDay(b.key)}
              onMouseEnter={(e) => {
                setHoverIdx(idx);
                showTooltip(
                  {
                    title: b.key,
                    subtitle: `共 ${b.txCount} 笔收支`,
                    rows: [
                      {
                        label: "支出",
                        value: formatMaskedMoney(b.rawExpense, privacyHidden),
                        color: "var(--chart-1)",
                        emphasis: true,
                      },
                      {
                        label: "收入",
                        value: formatMaskedMoney(b.rawIncome, privacyHidden),
                        color: "var(--income)",
                      },
                      {
                        label: "净结余",
                        value: formatSignedMaskedMoney(b.rawNet, privacyHidden),
                      },
                    ],
                    footer: b.clickable ? "点击查看当日流水明细" : undefined,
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
              {/* 整列全高透明热区覆盖支出/收入双柱，解决低金额细柱难以悬停与点击问题 */}
              <rect
                x={cx - slotW / 2}
                y={padT}
                width={slotW}
                height={plotH}
                pointerEvents="all"
                fill={isHover || isSel ? "var(--accent-soft)" : "transparent"}
                opacity={isHover || isSel ? 0.35 : 0}
                rx="3"
              />
              {b.expense > 0 ? (
                <rect
                  data-exp-bar
                  x={b.income > 0 ? cx - barW - 0.5 : cx - barW / 2}
                  y={baselineY - Math.max(2, expH)}
                  width={barW}
                  height={Math.max(2, expH)}
                  rx="2.5"
                  fill="var(--chart-1)"
                  opacity={hoverIdx === null || isHover || isSel ? 1 : 0.45}
                  style={{ transformOrigin: `${cx}px ${baselineY}px` }}
                  className="pointer-events-none"
                />
              ) : null}
              {b.income > 0 ? (
                <rect
                  data-exp-bar
                  x={b.expense > 0 ? cx + 0.5 : cx - barW / 2}
                  y={baselineY - Math.max(2, incH)}
                  width={barW}
                  height={Math.max(2, incH)}
                  rx="2.5"
                  fill="var(--income)"
                  opacity={hoverIdx === null || isHover || isSel ? 1 : 0.45}
                  style={{ transformOrigin: `${cx}px ${baselineY}px` }}
                  className="pointer-events-none"
                />
              ) : null}
              {showLbl ? (
                <text
                  x={cx}
                  y={H - 6}
                  textAnchor="middle"
                  fill={isSel ? "var(--accent-ink)" : "var(--muted-foreground)"}
                  fontWeight={isSel ? 700 : 500}
                  fontSize="10.5"
                  className="pointer-events-none font-mono tabular-nums"
                >
                  {b.label}
                </text>
              ) : null}
            </g>
          );
        })}
      </svg>

      {/* 图例与日均支出指示置于 SVG 绘图区外，避免与高柱条遮挡重叠 */}
      <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground">
        <div className="flex flex-wrap items-center gap-4">
          <span className="inline-flex items-center gap-1.5">
            <span className="h-2.5 w-2.5 rounded-sm" style={{ backgroundColor: "var(--chart-1)" }} aria-hidden="true" />
            <span>日常支出</span>
          </span>
          <span className="inline-flex items-center gap-1.5">
            <span className="h-2.5 w-2.5 rounded-sm" style={{ backgroundColor: "var(--income)" }} aria-hidden="true" />
            <span>日常收入</span>
          </span>
        </div>
        {granularity === "day" && avgNum > 0 ? (
          <span className="inline-flex items-center gap-1.5 tabular-nums">
            <span className="inline-block w-3.5 border-t-2 border-dashed" style={{ borderColor: "var(--chart-3)" }} aria-hidden="true" />
            <span>日均支出 {formatMaskedMoney(avgDailyExpense, privacyHidden)}</span>
          </span>
        ) : null}
      </div>
    </div>
  );
}

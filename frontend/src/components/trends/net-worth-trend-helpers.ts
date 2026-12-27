// 总资产走势曲线纯计算工具：提供序列元数据、区间过滤、BigInt 汇总统计、Y 轴刻度与悬浮卡组装。
import type { ChartTooltipPayload } from "@/components/ui/chart-tooltip";
import { niceStep } from "@/components/trends/investment-curve-helpers";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { divRatioPct, formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import {
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";

export type AssetDimension = "all" | "net_worth" | "invest_total" | "cash_total";
export type AssetSeriesKey = "net_worth" | "invest_total" | "cash_total";
export type ChartRange = "all" | "30d" | "month";

export interface SeriesSummary {
  first: string;
  last: string;
  delta: string;
  pct: string | null;
  min: string;
  max: string;
}

export const SERIES_META: Record<
  AssetSeriesKey,
  { label: string; color: string; strokeWidth: number }
> = {
  net_worth: { label: "总资产", color: "var(--chart-1)", strokeWidth: 2.5 },
  invest_total: { label: "投资总资产", color: "var(--chart-2)", strokeWidth: 2.0 },
  cash_total: { label: "资金账户总资产", color: "var(--chart-3)", strokeWidth: 2.0 },
};

export const SERIES_KEYS: AssetSeriesKey[] = ["net_worth", "invest_total", "cash_total"];

// 使用 BigInt 缩放计算期初、期末、变动额、最值及涨跌幅（期初为 0 时置 null 防除零）。
export function computeSeriesSummary(
  pts: TrendPointOut[],
  key: AssetSeriesKey,
): SeriesSummary | null {
  if (pts.length === 0) return null;
  const first = parseDecimalScaled(pts[0][key]) ?? 0n;
  const last = parseDecimalScaled(pts[pts.length - 1][key]) ?? 0n;
  let minVal = first;
  let maxVal = first;
  for (const p of pts) {
    const v = parseDecimalScaled(p[key]) ?? 0n;
    if (v < minVal) minVal = v;
    if (v > maxVal) maxVal = v;
  }
  const delta = last - first;
  const pct = first > 0n ? divRatioPct(delta, first) : null;
  return {
    first: formatScaledDecimal(first, 2),
    last: formatScaledDecimal(last, 2),
    delta: formatScaledDecimal(delta, 2),
    pct,
    min: formatScaledDecimal(minVal, 2),
    max: formatScaledDecimal(maxVal, 2),
  };
}

export function buildAssetTrendTooltip(
  p: TrendPointOut,
  baseCurrency: string,
  privacyHidden: boolean,
): ChartTooltipPayload {
  const badge = !p.has_full_net_worth
    ? "仅投资"
    : p.settlement_status === "pending_qdii"
      ? "待公布"
      : p.settlement_status === "intraday"
        ? "盘中"
        : p.settlement_status === "non_trading"
          ? "休市"
          : "已结算";
  const rows: ChartTooltipPayload["rows"] = [];
  if (p.has_full_net_worth) {
    rows.push({
      label: "总资产",
      value: formatMaskedMoney(p.net_worth, privacyHidden),
      color: SERIES_META.net_worth.color,
      emphasis: true,
    });
  }
  rows.push({
    label: "投资总资产",
    value: formatMaskedMoney(p.invest_total, privacyHidden),
    color: SERIES_META.invest_total.color,
    emphasis: !p.has_full_net_worth,
  });
  if (p.has_full_net_worth) {
    rows.push({
      label: "资金账户总资产",
      value: formatMaskedMoney(p.cash_total, privacyHidden),
      color: SERIES_META.cash_total.color,
    });
    if (!isZeroAmount(p.liability_total)) {
      rows.push({
        label: "负债合计",
        value: `-${formatMaskedMoney(p.liability_total, privacyHidden)}`,
      });
    }
    if (p.net_worth_delta !== null && p.net_worth_delta !== undefined) {
      rows.push({
        label: "较前日变动",
        value: formatSignedMaskedMoney(p.net_worth_delta, privacyHidden),
        color: Number(p.net_worth_delta) >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
      });
    }
  }
  return {
    title: p.date,
    subtitle: `主币种 ${baseCurrency}`,
    badge,
    rows,
    footer: "点击查看当日全资产明细",
  };
}

// 按日期正序裁剪时间范围；除单一“投资总资产”维度外，过滤早期无完整净资产快照的日期。
export function filterAssetTrendPoints(
  points: TrendPointOut[],
  dimension: AssetDimension,
  chartRange: ChartRange,
  activeMonth: string,
): { plotPoints: TrendPointOut[]; excludedEarlyCount: number } {
  const sorted = [...points].sort((a, b) => a.date.localeCompare(b.date));
  const ranged =
    chartRange === "month"
      ? sorted.filter((p) => p.date.startsWith(`${activeMonth}-`))
      : chartRange === "30d"
        ? sorted.slice(-30)
        : sorted;

  if (dimension === "invest_total") {
    return { plotPoints: ranged, excludedEarlyCount: 0 };
  }
  const full = ranged.filter((p) => p.has_full_net_worth);
  return {
    plotPoints: full,
    excludedEarlyCount: Math.max(0, ranged.length - full.length),
  };
}

// 结合最小波动跨度与 niceStep 计算 5 档规整纵轴刻度，防止资产平稳期 Y 轴过度放大抖动。
export function computeAssetYAxis(
  plotPoints: TrendPointOut[],
  activeSeriesKeys: AssetSeriesKey[],
): { minVal: number; maxVal: number; yTicks: number[] } {
  const allVals = plotPoints.flatMap((p) => activeSeriesKeys.map((k) => Number(p[k])));
  const rawMin = Math.min(...allVals);
  const rawMax = Math.max(...allVals);
  const span = Math.max(rawMax - rawMin, Math.abs(rawMax) * 0.03, 100);
  const stepTick = niceStep(span * 1.12, 5);
  const minVal = Math.floor((rawMin - span * 0.06) / stepTick) * stepTick;
  const maxVal = Math.ceil((rawMax + span * 0.06) / stepTick) * stepTick;

  const yTicks: number[] = [];
  for (let v = minVal; v <= maxVal + stepTick * 0.001; v += stepTick) {
    yTicks.push(Math.abs(v) < stepTick * 0.01 ? 0 : v);
  }
  return { minVal, maxVal, yTicks };
}

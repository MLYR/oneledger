"use client";

import {
  Briefcase,
  CalendarCheck2,
  ChevronDown,
  ChevronUp,
  Layers,
  TrendingUp,
} from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import type { PositionsSummaryOut } from "@/lib/api/investments";
import { formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";

interface InvestmentsSummaryProps {
  summary: PositionsSummaryOut | undefined;
  baseCcy: string;
  privacyHidden: boolean;
  showFxBreakdown: boolean;
  fundEstimateExcluded?: boolean;
  onToggleFxBreakdown: () => void;
}

const BAR_COLORS = [
  "var(--chart-1)",
  "var(--chart-2)",
  "var(--chart-3)",
  "var(--chart-4)",
  "var(--chart-5)",
];

export function InvestmentsSummary({
  summary,
  baseCcy,
  privacyHidden,
  showFxBreakdown,
  fundEstimateExcluded = false,
  onToggleFxBreakdown,
}: InvestmentsSummaryProps) {
  const slices = summary?.allocation_by_class ?? [];
  const pendingCnt = summary?.pending_nav_count ?? 0;

  return (
    <section className="space-y-4">
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
              <Briefcase className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">总市值 ({baseCcy})</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {formatMaskedMoney(summary?.total_market_value ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            持仓总成本 {formatMaskedMoney(summary?.total_cost_basis ?? "0.00", privacyHidden)}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5">
              <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
                <CalendarCheck2 className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">
                昨日已结算 ({summary?.latest_settled_date ?? "--"})
              </span>
            </div>
            {summary?.yesterday_settled_pct ? (
              <span
                className={`text-[11px] font-semibold tabular-nums ${pnlClass(summary.yesterday_settled_pct)}`}
              >
                {formatSigned(summary.yesterday_settled_pct)}%
              </span>
            ) : null}
          </div>
          <div
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(summary?.yesterday_settled_pnl)}`}
          >
            {summary?.yesterday_settled_pnl !== null && summary?.yesterday_settled_pnl !== undefined
              ? formatSignedMaskedMoney(summary.yesterday_settled_pnl, privacyHidden)
              : "--"}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            A股 {formatSignedMaskedMoney(summary?.yesterday_stock_pnl ?? "0.00", privacyHidden)} ·
            基金 {formatSignedMaskedMoney(summary?.yesterday_fund_pnl ?? "0.00", privacyHidden)}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5">
              <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
                <TrendingUp className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">今日实时 / 估算</span>
            </div>
            {pendingCnt > 0 ? (
              <span className={`ol-badge ${fundEstimateExcluded ? "" : "ol-badge-warn"}`}>
                {fundEstimateExcluded ? `${pendingCnt} 只未计估` : `${pendingCnt} 只待公布`}
              </span>
            ) : summary?.has_estimated ? (
              <span className="ol-badge ol-badge-accent">含 QDII 估</span>
            ) : null}
          </div>
          <div
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(summary?.today_live_pnl)}`}
          >
            {summary?.today_live_pnl !== null && summary?.today_live_pnl !== undefined
              ? formatSignedMaskedMoney(summary.today_live_pnl, privacyHidden)
              : "--"}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground">
            {fundEstimateExcluded
              ? `已切为仅官方净值（不含 ${pendingCnt} 只基金今日估值）`
              : pendingCnt > 0
                ? `仅统计 ${summary?.today_live_count ?? 0} 只实时标的（QDII T+1 晚间公布）`
                : summary?.has_estimated
                  ? "含 QDII 重仓/指数实时估值 · 晚间官方净值自动回补"
                  : "全部标的实时对齐 · 每 60 秒刷新"}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5">
              <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
                <Layers className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">累计底仓浮盈亏</span>
            </div>
            <button
              type="button"
              onClick={onToggleFxBreakdown}
              className="inline-flex items-center gap-0.5 text-[11.5px] font-semibold text-accent-ink hover:underline"
            >
              <span>{showFxBreakdown ? "收起拆解" : "标的/汇率"}</span>
              {showFxBreakdown ? (
                <ChevronUp className="h-3 w-3" aria-hidden="true" />
              ) : (
                <ChevronDown className="h-3 w-3" aria-hidden="true" />
              )}
            </button>
          </div>
          <div
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(summary?.total_unrealized_pnl)}`}
          >
            {formatSignedMaskedMoney(summary?.total_unrealized_pnl ?? "0.00", privacyHidden)}
          </div>
          <div className="mt-1.5 flex items-center justify-between text-[11.5px] tabular-nums">
            <span className={`font-medium ${pnlClass(summary?.total_unrealized_pnl_pct)}`}>
              {summary?.total_unrealized_pnl_pct
                ? `${formatSigned(summary.total_unrealized_pnl_pct)}%`
                : "--"}
            </span>
            <span className="text-muted-foreground">
              已实现 {formatSignedMaskedMoney(summary?.total_realized_pnl ?? "0.00", privacyHidden)}
            </span>
          </div>
          {showFxBreakdown && summary ? (
            <div className="ol-metric-well mt-2.5 space-y-1 px-3 py-2 text-[11.5px] text-muted-foreground">
              <div className="flex justify-between">
                <span>标的涨跌</span>
                <span className={`font-semibold tabular-nums ${pnlClass(summary.total_asset_pnl)}`}>
                  {formatSignedMaskedMoney(summary.total_asset_pnl, privacyHidden)}
                </span>
              </div>
              <div className="flex justify-between">
                <span>汇率波动</span>
                <span className={`font-semibold tabular-nums ${pnlClass(summary.total_fx_pnl)}`}>
                  {formatSignedMaskedMoney(summary.total_fx_pnl, privacyHidden)}
                </span>
              </div>
            </div>
          ) : null}
        </div>
      </div>

      {/* Horizontal Allocation Bar */}
      {slices.length > 0 ? (
        <div className="ol-surface-card px-5 py-3.5">
          <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
            <span className="font-semibold text-foreground">持仓资产结构分布</span>
            <div className="flex flex-wrap items-center gap-3">
              {slices.map((sl, idx) => (
                <span
                  key={sl.asset_class}
                  className="inline-flex items-center gap-1.5 text-[11.5px] text-muted-foreground tabular-nums"
                >
                  <span
                    className="h-2.5 w-2.5 rounded-full"
                    style={{ backgroundColor: BAR_COLORS[idx % BAR_COLORS.length] }}
                    aria-hidden="true"
                  />
                  <span className="font-medium text-foreground">{sl.label}</span>
                  <span>
                    {formatMaskedMoney(sl.market_value_base, privacyHidden)} ({sl.weight_pct}%)
                  </span>
                </span>
              ))}
            </div>
          </div>
          <div className="mt-2.5 flex h-2.5 w-full overflow-hidden rounded-full bg-surface-subtle">
            {slices.map((sl, idx) => (
              <div
                key={sl.asset_class}
                style={{
                  width: `${Math.max(1, Number(sl.weight_pct))}%`,
                  backgroundColor: BAR_COLORS[idx % BAR_COLORS.length],
                }}
                title={`${sl.label}: ${sl.weight_pct}%`}
              />
            ))}
          </div>
        </div>
      ) : null}
    </section>
  );
}

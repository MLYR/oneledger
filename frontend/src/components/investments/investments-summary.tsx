"use client";

import {
  Briefcase,
  ChevronDown,
  ChevronUp,
  Coins,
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
  onToggleFxBreakdown: () => void;
}

export function InvestmentsSummary({
  summary,
  baseCcy,
  privacyHidden,
  showFxBreakdown,
  onToggleFxBreakdown,
}: InvestmentsSummaryProps) {
  return (
    <section className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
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
          持仓成本 {formatMaskedMoney(summary?.total_cost_basis ?? "0.00", privacyHidden)}
        </div>
      </div>

      <div className="ol-surface-card p-5">
        <div className="flex items-center gap-2.5">
          <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
            <TrendingUp className="h-4 w-4" />
          </div>
          <span className="text-xs font-medium text-muted-foreground">当日盈亏 ({baseCcy})</span>
        </div>
        <div
          className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(summary?.total_today_pnl)}`}
        >
          {formatSignedMaskedMoney(summary?.total_today_pnl ?? "0.00", privacyHidden)}
        </div>
        <div className="mt-1.5 text-[11.5px] text-muted-foreground">
          {summary?.has_estimated ? "含 QDII 盘中估算净值" : "每 60 秒自动刷新"}
        </div>
      </div>

      <div className="ol-surface-card p-5">
        <div className="flex items-center justify-between gap-2">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
              <Layers className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">总浮动盈亏</span>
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
        <div
          className={`mt-1.5 text-[11.5px] font-medium tabular-nums ${pnlClass(summary?.total_unrealized_pnl_pct)}`}
        >
          {summary?.total_unrealized_pnl_pct
            ? `${formatSigned(summary.total_unrealized_pnl_pct)}%`
            : "--"}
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

      <div className="ol-surface-card p-5">
        <div className="flex items-center gap-2.5">
          <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
            <Coins className="h-4 w-4" />
          </div>
          <span className="text-xs font-medium text-muted-foreground">累计已实现 / 分红</span>
        </div>
        <div
          className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${pnlClass(summary?.total_realized_pnl)}`}
        >
          {formatSignedMaskedMoney(summary?.total_realized_pnl ?? "0.00", privacyHidden)}
        </div>
        <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
          现金分红 {formatMaskedMoney(summary?.total_dividend ?? "0.00", privacyHidden)}
        </div>
      </div>
    </section>
  );
}

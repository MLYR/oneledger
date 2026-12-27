"use client";
// 投资页顶部 KPI 卡片与横向资产结构条：展示总市值、已结算/今日实时盈亏及标的/汇率损益拆解。

import { useEffect, useRef } from "react";
import {
  Briefcase,
  CalendarCheck2,
  ChevronDown,
  ChevronUp,
  Layers,
  TrendingUp,
} from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import type { PositionsSummaryOut } from "@/lib/api/investments";
import { getAssetClassColor } from "@/lib/chart-palette";
import { formatLocalDate, formatMaskedMoney, formatSignedMaskedMoney, isZeroAmount } from "@/lib/format";
import { animateProgressBars, useGsapStagger } from "@/lib/motion";

interface InvestmentsSummaryProps {
  summary: PositionsSummaryOut | undefined;
  baseCcy: string;
  privacyHidden: boolean;
  showFxBreakdown: boolean;
  fundEstimateExcluded?: boolean;
  onToggleFxBreakdown: () => void;
}

export function InvestmentsSummary({
  summary,
  baseCcy,
  privacyHidden,
  showFxBreakdown,
  fundEstimateExcluded = false,
  onToggleFxBreakdown,
}: InvestmentsSummaryProps) {
  const sectionRef = useRef<HTMLElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();
  const slices = summary?.allocation_by_class ?? [];
  const pendingCnt = summary?.pending_nav_count ?? 0;
  // 按用户本地日期判断最新已结算归属「今日」还是「昨日」（例如 7×24 加密或盘后结算场景）
  const todayLocalStr = formatLocalDate(new Date().toISOString());
  const settledLabel =
    summary?.latest_settled_date === todayLocalStr ? "今日已结算" : "昨日已结算";

  useGsapStagger(sectionRef, "[data-inv-kpi]", [Boolean(summary)], {
    y: 14,
    duration: 0.44,
    stagger: 0.05,
  });

  useEffect(() => {
    animateProgressBars(sectionRef.current, "[data-progress-fill]");
  }, [summary?.allocation_by_class]);

  return (
    <section ref={sectionRef} className="space-y-4">
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <SpotlightCard data-inv-kpi className="p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
              <Briefcase className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">总市值 ({baseCcy})</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
            <RollingNumber
              value={summary?.total_market_value ?? "0.00"}
              hidden={privacyHidden}
              animateOnMount
            />
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            持仓总成本 {formatMaskedMoney(summary?.total_cost_basis ?? "0.00", privacyHidden)}
            {summary?.futures_equity_base && !isZeroAmount(summary.futures_equity_base) ? (
              <span className="block text-[11px] text-accent-ink">
                含合约净权益 {formatMaskedMoney(summary.futures_equity_base, privacyHidden)}
              </span>
            ) : null}
          </div>
        </SpotlightCard>

        <SpotlightCard data-inv-kpi className="p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5">
              <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
                <CalendarCheck2 className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">
                {settledLabel} ({summary?.latest_settled_date ?? "--"})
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
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] ${pnlClass(summary?.yesterday_settled_pnl)}`}
          >
            {summary?.yesterday_settled_pnl !== null && summary?.yesterday_settled_pnl !== undefined ? (
              <RollingNumber
                value={summary.yesterday_settled_pnl}
                hidden={privacyHidden}
                animateOnMount
                signed
              />
            ) : (
              "--"
            )}
          </div>
          <div className="mt-1.5 text-[11.5px] text-muted-foreground tabular-nums">
            A股 {formatSignedMaskedMoney(summary?.yesterday_stock_pnl ?? "0.00", privacyHidden)} ·
            基金 {formatSignedMaskedMoney(summary?.yesterday_fund_pnl ?? "0.00", privacyHidden)}
          </div>
        </SpotlightCard>

        <SpotlightCard data-inv-kpi className="p-5">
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
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] ${pnlClass(summary?.today_live_pnl)}`}
          >
            {summary?.today_live_pnl !== null && summary?.today_live_pnl !== undefined ? (
              <RollingNumber
                value={summary.today_live_pnl}
                hidden={privacyHidden}
                animateOnMount
                signed
              />
            ) : (
              "--"
            )}
          </div>
          <div className="mt-1.5 text-xs text-muted-foreground">
            {fundEstimateExcluded
              ? `已切为仅官方净值（不含 ${pendingCnt} 只基金今日估值）`
              : (summary?.today_live_count ?? 0) === 0
                ? "当前交易日市场待开盘或暂未产生今日新波动"
                : pendingCnt > 0
                  ? `仅统计 ${summary?.today_live_count ?? 0} 只实时标的（QDII T+1 晚间公布）`
                  : summary?.has_estimated
                    ? "含 QDII 重仓/指数实时估值 · 晚间官方净值自动回补"
                    : "全部标的实时对齐 · 每 60 秒刷新"}
          </div>
        </SpotlightCard>

        <SpotlightCard data-inv-kpi className="p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5">
              <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
                <Layers className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">持仓浮动盈亏</span>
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
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] ${pnlClass(summary?.total_unrealized_pnl)}`}
          >
            <RollingNumber
              value={summary?.total_unrealized_pnl ?? "0.00"}
              hidden={privacyHidden}
              animateOnMount
              signed
            />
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
        </SpotlightCard>
      </div>

      {/* 持仓资产结构横向占比条 */}
      {slices.length > 0 ? (
        <div className="ol-surface-card px-5 py-3.5" onMouseLeave={hideTooltip}>
          <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
            <span className="font-semibold text-foreground">持仓资产结构分布</span>
            <div className="flex flex-wrap items-center gap-3">
              {slices.map((sl) => (
                <span
                  key={sl.asset_class}
                  className="inline-flex items-center gap-1.5 text-[11.5px] text-muted-foreground tabular-nums"
                >
                  <span
                    className="h-2.5 w-2.5 rounded-full"
                    style={{ backgroundColor: getAssetClassColor(sl.asset_class) }}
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
            {slices.map((sl) => {
              const col = getAssetClassColor(sl.asset_class);
              return (
                <div
                  key={sl.asset_class}
                  data-progress-fill
                  className="h-full cursor-pointer transition-opacity hover:opacity-85"
                  style={{
                    width: `${Math.max(1, Number(sl.weight_pct))}%`,
                    backgroundColor: col,
                  }}
                  onMouseEnter={(e) =>
                    showTooltip(
                      {
                        title: sl.label,
                        subtitle: `主币种 ${baseCcy}`,
                        rows: [
                          {
                            label: "持仓市值",
                            value: `${formatMaskedMoney(sl.market_value_base, privacyHidden)} ${baseCcy}`,
                            color: col,
                            emphasis: true,
                          },
                          { label: "资产占比", value: `${sl.weight_pct}%` },
                        ],
                      },
                      e.clientX,
                      e.clientY,
                    )
                  }
                  onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                  onMouseLeave={hideTooltip}
                />
              );
            })}
          </div>
        </div>
      ) : null}
    </section>
  );
}

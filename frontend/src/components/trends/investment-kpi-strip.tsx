"use client";
// 投资统计顶部 4 项 KPI 卡片带：汇总实际持仓市值、区间累计收益、浮动盈亏与复权净值指数/最大回撤。

import { useEffect, useMemo, useRef } from "react";
import { Briefcase, Gauge, HelpCircle, ShieldAlert, TrendingUp } from "lucide-react";
import { formatSigned, pnlClass } from "@/components/investments/positions-table";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import type { InvestmentPeriodAnalytics, TrendPointOut } from "@/lib/api/dashboard";
import type { PositionsSummaryOut } from "@/lib/api/investments";
import { divRatioPct, formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import {
  formatGroupedDecimal,
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";
import { animateProgressBars, useGsapStagger } from "@/lib/motion";

interface InvestmentKpiStripProps {
  baseCurrency: string;
  latestPoint: TrendPointOut | null;
  analytics?: InvestmentPeriodAnalytics;
  positionsSummary: PositionsSummaryOut | null;
  privacyHidden: boolean;
}

export function InvestmentKpiStrip({
  baseCurrency,
  latestPoint,
  analytics,
  positionsSummary,
  privacyHidden,
}: InvestmentKpiStripProps) {
  const stripRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const mix = useMemo(() => {
    // 优先采用已结算实际市值分布，避免盘中/QDII 估算波动拉偏股基占比；金额与占比均走 BigInt 计算。
    const slices =
      positionsSummary?.settled_allocation_by_class &&
      positionsSummary.settled_allocation_by_class.length > 0
        ? positionsSummary.settled_allocation_by_class
        : (positionsSummary?.allocation_by_class ?? []);
    let stockScaled = 0n;
    let fundScaled = 0n;
    for (const sl of slices) {
      const val = parseDecimalScaled(sl.market_value_base) ?? 0n;
      if (sl.asset_class === "CN_FUND" || sl.asset_class === "CN_QDII") {
        fundScaled += val;
      } else {
        stockScaled += val;
      }
    }
    const actualInvestStr =
      positionsSummary?.settled_market_value ??
      latestPoint?.invest_total ??
      positionsSummary?.total_market_value ??
      "0.00";
    const investScaled = parseDecimalScaled(actualInvestStr) ?? 0n;
    const holdingsTotal = stockScaled + fundScaled;
    const denom = holdingsTotal > 0n ? holdingsTotal : investScaled > 0n ? investScaled : 1n;

    return {
      stockStr: formatScaledDecimal(stockScaled, 2),
      fundStr: formatScaledDecimal(fundScaled, 2),
      stockPct: Number(divRatioPct(stockScaled, denom) ?? "0"),
      fundPct: Number(divRatioPct(fundScaled, denom) ?? "0"),
      investTotalStr: actualInvestStr,
    };
  }, [positionsSummary, latestPoint]);

  // 存在未结算估算持仓时，主值保持实际已结算口径，副行单独透出含估算总额与估算差额。
  const hasEstimated = Boolean(positionsSummary?.has_estimated);
  const estInvestStr = positionsSummary?.total_market_value ?? null;
  const estDelta = positionsSummary?.estimated_fund_delta ?? "0.00";

  useGsapStagger(stripRef, "[data-kpi-card]", [mix.investTotalStr, analytics?.cumulative_pnl], {
    y: 14,
    duration: 0.42,
    stagger: 0.055,
  });

  useEffect(() => {
    animateProgressBars(stripRef.current, "[data-progress-fill]");
  }, [mix.stockPct, mix.fundPct]);

  const segments = [
    { key: "stock", label: "股票/加密", amount: mix.stockStr, pct: mix.stockPct, color: "var(--chart-1)" },
    { key: "fund", label: "QDII/基金", amount: mix.fundStr, pct: mix.fundPct, color: "var(--chart-2)" },
  ];

  return (
    <section
      ref={stripRef}
      className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4"
      onMouseLeave={hideTooltip}
    >
      <SpotlightCard data-kpi-card className="p-4 sm:p-5">
        <div className="flex items-center justify-between gap-2">
          <span className="text-xs font-medium text-muted-foreground">
            总持仓市值 · 实际 ({baseCurrency})
          </span>
          <span className="ol-icon-badge h-7 w-7" aria-hidden="true">
            <Briefcase className="h-3.5 w-3.5" />
          </span>
        </div>
        <div className="mt-2 text-2xl font-bold tracking-[-0.02em] text-foreground">
          <RollingNumber value={mix.investTotalStr} hidden={privacyHidden} animateOnMount />
        </div>
        {hasEstimated && estInvestStr ? (
          <div className="mt-1 flex flex-wrap items-center justify-between gap-1 text-[11px] text-muted-foreground tabular-nums">
            <span>
              含估算{" "}
              <strong className="font-medium text-foreground/85">
                {formatMaskedMoney(estInvestStr, privacyHidden)}
              </strong>
            </span>
            {!isZeroAmount(estDelta) ? (
              <span className={`font-medium ${pnlClass(estDelta)}`}>
                {formatSignedMaskedMoney(estDelta, privacyHidden)}
              </span>
            ) : null}
          </div>
        ) : null}
        <div className="mt-3 flex h-2 w-full overflow-hidden rounded-full bg-surface-subtle">
          {segments.map((seg) =>
            seg.pct > 0 ? (
              <div
                key={seg.key}
                data-progress-fill
                className="h-full cursor-pointer transition-opacity hover:opacity-85"
                style={{ width: `${Math.max(2, seg.pct)}%`, backgroundColor: seg.color }}
                onMouseEnter={(e) =>
                  showTooltip(
                    {
                      title: seg.label,
                      subtitle: "持仓股 / 基结构",
                      rows: [
                        {
                          label: "持仓市值",
                          value: `${formatMaskedMoney(seg.amount, privacyHidden)} ${baseCurrency}`,
                          color: seg.color,
                          emphasis: true,
                        },
                        { label: "占总持仓", value: `${seg.pct.toFixed(1)}%` },
                      ],
                    },
                    e.clientX,
                    e.clientY,
                  )
                }
                onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                onMouseLeave={hideTooltip}
              />
            ) : null,
          )}
        </div>
        <div className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-[11px] text-muted-foreground tabular-nums">
          {segments.map((seg) => (
            <span key={seg.key} className="inline-flex items-center gap-1">
              <span className="h-1.5 w-1.5 rounded-full" style={{ backgroundColor: seg.color }} />
              <span>
                {seg.label} {seg.pct.toFixed(0)}%
              </span>
            </span>
          ))}
        </div>
      </SpotlightCard>

      <SpotlightCard data-kpi-card className="p-4 sm:p-5">
        <div className="flex items-center justify-between gap-2">
          <span className="text-xs font-medium text-muted-foreground">区间累计收益</span>
          <span className="ol-icon-badge ol-icon-badge-ok h-7 w-7" aria-hidden="true">
            <TrendingUp className="h-3.5 w-3.5" />
          </span>
        </div>
        <div
          className={`mt-2 text-2xl font-bold tracking-[-0.02em] ${pnlClass(analytics?.cumulative_pnl)}`}
        >
          <RollingNumber
            value={
              analytics?.cumulative_pnl && !analytics.cumulative_pnl.startsWith("-") && Number(analytics.cumulative_pnl) > 0
                ? `+${analytics.cumulative_pnl}`
                : (analytics?.cumulative_pnl ?? "0.00")
            }
            hidden={privacyHidden}
            animateOnMount
          />
        </div>
        <div className="mt-2.5 flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground tabular-nums">
          <span>
            累计率{" "}
            <strong className={pnlClass(analytics?.cumulative_rate_pct)}>
              {analytics?.cumulative_rate_pct ? `${formatSigned(analytics.cumulative_rate_pct)}%` : "--"}
            </strong>
          </span>
          <span>
            胜率{" "}
            <strong className="text-foreground">
              {analytics?.win_rate_pct ? `${analytics.win_rate_pct}%` : "--"}
            </strong>
          </span>
        </div>
      </SpotlightCard>

      <SpotlightCard data-kpi-card className="p-4 sm:p-5">
        <div className="flex items-center justify-between gap-2">
          <span className="text-xs font-medium text-muted-foreground">持仓浮动盈亏</span>
          <span className="ol-icon-badge ol-icon-badge-teal h-7 w-7" aria-hidden="true">
            <Gauge className="h-3.5 w-3.5" />
          </span>
        </div>
        <div
          className={`mt-2 text-2xl font-bold tracking-[-0.02em] ${pnlClass(positionsSummary?.total_unrealized_pnl)}`}
        >
          {formatSignedMaskedMoney(positionsSummary?.total_unrealized_pnl ?? "0.00", privacyHidden)}
        </div>
        <div className="mt-2.5 flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground tabular-nums">
          <span>
            收益率{" "}
            <strong className={pnlClass(positionsSummary?.total_unrealized_pnl_pct)}>
              {positionsSummary?.total_unrealized_pnl_pct
                ? `${formatSigned(positionsSummary.total_unrealized_pnl_pct)}%`
                : "--"}
            </strong>
          </span>
          <span>
            已结算股{" "}
            <strong className={pnlClass(latestPoint?.stock_pnl)}>
              {formatSignedMaskedMoney(latestPoint?.stock_pnl ?? "0.00", privacyHidden)}
            </strong>
          </span>
        </div>
      </SpotlightCard>

      <SpotlightCard data-kpi-card className="p-4 sm:p-5">
        <div className="flex items-center justify-between gap-2">
          <span className="inline-flex items-center gap-1 text-xs font-medium text-muted-foreground">
            <span>净值指数 & 最大回撤</span>
            <Tooltip>
              <TooltipTrigger asChild>
                <button
                  type="button"
                  aria-label="净值指数口径说明"
                  className="inline-flex h-4 w-4 items-center justify-center rounded-full text-muted-foreground hover:text-foreground"
                >
                  <HelpCircle className="h-3 w-3" aria-hidden="true" />
                </button>
              </TooltipTrigger>
              <TooltipContent>
                以区间起始日 1000 为基准复权计算，用于剔除出入金干扰、直观衡量组合收益率与最大回撤。
              </TooltipContent>
            </Tooltip>
          </span>
          <span className="ol-icon-badge ol-icon-badge-warn h-7 w-7" aria-hidden="true">
            <ShieldAlert className="h-3.5 w-3.5" />
          </span>
        </div>
        <div className="mt-2 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
          {formatGroupedDecimal(analytics?.net_value_index ?? "1000.00")}
        </div>
        <div className="mt-2.5 flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground tabular-nums">
          <span>
            最大回撤{" "}
            <strong className="text-pnl-down">-{analytics?.max_drawdown_pct ?? "0.00"}%</strong>
          </span>
          <span>
            {analytics?.win_days ?? 0}盈 / {analytics?.loss_days ?? 0}亏 ({analytics?.trading_days ?? 0}天)
          </span>
        </div>
      </SpotlightCard>
    </section>
  );
}

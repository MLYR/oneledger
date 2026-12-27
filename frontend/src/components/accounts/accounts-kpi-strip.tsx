"use client";
// 账户页顶部 KPI 汇总与资产负债结构条：使用 BigInt 定点缩放汇总，零浮点误差。

import { useEffect, useMemo, useRef } from "react";
import { Briefcase, CreditCard, Landmark, Wallet } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import type { AccountsSummaryResponse } from "@/lib/api/ledger";
import { ASSET_STRUCTURE_COLORS } from "@/lib/chart-palette";
import { divRatioPct, formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";
import { animateProgressBars, useGsapStagger } from "@/lib/motion";

interface AccountsKpiStripProps {
  summary: AccountsSummaryResponse | null;
  baseCcy: string;
  hasLiability: boolean;
  privacyHidden: boolean;
}

export function AccountsKpiStrip({
  summary,
  baseCcy,
  hasLiability,
  privacyHidden,
}: AccountsKpiStripProps) {
  const wrapRef = useRef<HTMLElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  useGsapStagger(wrapRef, "[data-acc-kpi]", [Boolean(summary)], {
    y: 14,
    duration: 0.44,
    stagger: 0.05,
  });

  const metrics = useMemo(() => {
    const items = (summary?.items ?? []).filter((a) => !a.is_archived);
    const cashCount = items.filter((a) => a.group === "cash").length;
    const investCount = items.filter((a) => a.group === "investment").length;
    const liabCount = items.filter((a) => a.group === "liability").length;
    const totalPositions = items.reduce((acc, a) => acc + (a.position_count ?? 0), 0);

    let totalUnrealized = 0n;
    let totalCreditLimitBase = 0n;
    let hasAnyLimit = false;
    for (const a of items) {
      totalUnrealized += parseDecimalScaled(a.unrealized_pnl_base) ?? 0n;
      if (a.group === "liability" && a.credit_limit) {
        // 信用额度按 10^10 缩放比例折算回主币种，避免多币种额度直接相加
        const limitScaled = parseDecimalScaled(a.credit_limit) ?? 0n;
        const fxScaled = parseDecimalScaled(a.fx_rate_to_base) ?? 10_000_000_000n;
        if (limitScaled > 0n) {
          totalCreditLimitBase += (limitScaled * fxScaled) / 10_000_000_000n;
          hasAnyLimit = true;
        }
      }
    }

    const cash = parseDecimalScaled(summary?.total_cash_base) ?? 0n;
    const inv = parseDecimalScaled(summary?.total_invest_base) ?? 0n;
    const liab = parseDecimalScaled(summary?.total_liability_base) ?? 0n;
    const safeCash = cash > 0n ? cash : 0n;
    const safeInv = inv > 0n ? inv : 0n;
    const safeLiab = liab > 0n ? liab : 0n;
    const grossAssets = safeCash + safeInv;
    const structureTotal = safeCash + safeInv + safeLiab;

    return {
      activeCount: items.length,
      cashCount,
      investCount,
      liabCount,
      totalPositions,
      totalUnrealizedStr: formatScaledDecimal(totalUnrealized, 2),
      cashAssetSharePct: grossAssets > 0n ? divRatioPct(safeCash, grossAssets) ?? "0.00" : "0.00",
      invAssetSharePct: grossAssets > 0n ? divRatioPct(safeInv, grossAssets) ?? "0.00" : "0.00",
      cashBarPct: structureTotal > 0n ? divRatioPct(safeCash, structureTotal) ?? "0.00" : "0.00",
      invBarPct: structureTotal > 0n ? divRatioPct(safeInv, structureTotal) ?? "0.00" : "0.00",
      liabBarPct: structureTotal > 0n ? divRatioPct(safeLiab, structureTotal) ?? "0.00" : "0.00",
      hasAnyLimit,
      creditUsagePct:
        hasAnyLimit && totalCreditLimitBase > 0n
          ? divRatioPct(safeLiab, totalCreditLimitBase) ?? "0.00"
          : null,
      totalCreditLimitStr: formatScaledDecimal(totalCreditLimitBase, 2),
    };
  }, [summary]);

  useEffect(() => {
    animateProgressBars(wrapRef.current, "[data-progress-fill]");
  }, [metrics]);

  const segments = [
    {
      key: "cash",
      label: "可用资金",
      value: summary?.total_cash_base ?? "0.00",
      pct: metrics.cashBarPct,
      color: ASSET_STRUCTURE_COLORS.cash,
    },
    {
      key: "invest",
      label: "投资持仓",
      value: summary?.total_invest_base ?? "0.00",
      pct: metrics.invBarPct,
      color: ASSET_STRUCTURE_COLORS.invest,
    },
    {
      key: "liability",
      label: "待还负债",
      value: summary?.total_liability_base ?? "0.00",
      pct: metrics.liabBarPct,
      color: ASSET_STRUCTURE_COLORS.liability,
    },
  ];

  const hasStructure = segments.some((s) => (parseDecimalScaled(s.value) ?? 0n) > 0n);

  return (
    <section ref={wrapRef} className="space-y-4" onMouseLeave={hideTooltip}>
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <SpotlightCard data-acc-kpi className="p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5">
              <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
                <Landmark className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">净资产 ({baseCcy})</span>
            </div>
            <span className="ol-badge tabular-nums">{metrics.activeCount} 个活跃</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
            <RollingNumber value={summary?.net_worth_base ?? "0.00"} hidden={privacyHidden} animateOnMount />
          </div>
          <div className="mt-1.5 flex items-center justify-between text-[11.5px] text-muted-foreground tabular-nums">
            <span>今日持仓盈亏</span>
            <span className={`font-semibold ${pnlClass(summary?.total_today_pnl_base)}`}>
              {formatSignedMaskedMoney(summary?.total_today_pnl_base ?? "0.00", privacyHidden)}
            </span>
          </div>
        </SpotlightCard>

        <SpotlightCard data-acc-kpi className="p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
              <Wallet className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">总可用资金 ({baseCcy})</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
            <RollingNumber value={summary?.total_cash_base ?? "0.00"} hidden={privacyHidden} animateOnMount />
          </div>
          <div className="mt-1.5 flex items-center justify-between text-[11.5px] text-muted-foreground tabular-nums">
            <span>{metrics.cashCount + metrics.investCount} 个资金户</span>
            <span>占总资产 {metrics.cashAssetSharePct}%</span>
          </div>
        </SpotlightCard>

        <SpotlightCard data-acc-kpi className="p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
              <Briefcase className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">投资持仓市值 ({baseCcy})</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
            <RollingNumber value={summary?.total_invest_base ?? "0.00"} hidden={privacyHidden} animateOnMount />
          </div>
          <div className="mt-1.5 flex items-center justify-between text-[11.5px] text-muted-foreground tabular-nums">
            <span>{metrics.totalPositions} 项活跃持仓</span>
            <span className={`font-semibold ${pnlClass(metrics.totalUnrealizedStr)}`}>
              浮盈 {formatSignedMaskedMoney(metrics.totalUnrealizedStr, privacyHidden)}
            </span>
          </div>
        </SpotlightCard>

        <SpotlightCard data-acc-kpi className="p-5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5">
              <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
                <CreditCard className="h-4 w-4" />
              </div>
              <span className="text-xs font-medium text-muted-foreground">信用卡与负债 ({baseCcy})</span>
            </div>
            {hasLiability ? <span className="ol-badge ol-badge-warn">待还</span> : null}
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {hasLiability && !privacyHidden ? "−" : ""}
            <RollingNumber value={summary?.total_liability_base ?? "0.00"} hidden={privacyHidden} animateOnMount />
          </div>
          <div className="mt-1.5 flex items-center justify-between text-[11.5px] text-muted-foreground tabular-nums">
            <span>{metrics.liabCount} 个负债账户</span>
            <span>
              {metrics.creditUsagePct
                ? `额度占用 ${metrics.creditUsagePct}%`
                : hasLiability
                  ? "可补充信用额度"
                  : "当前无欠款"}
            </span>
          </div>
        </SpotlightCard>
      </div>

      {hasStructure ? (
        <div className="ol-surface-card px-5 py-3.5">
          <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
            <span className="font-semibold text-foreground">全账户资产与负债结构</span>
            <div className="flex flex-wrap items-center gap-4">
              {segments.map((seg) => (
                <span
                  key={seg.key}
                  className="inline-flex items-center gap-1.5 text-[11.5px] text-muted-foreground tabular-nums"
                >
                  <span
                    className="h-2.5 w-2.5 rounded-full"
                    style={{ backgroundColor: seg.color }}
                    aria-hidden="true"
                  />
                  <span className="font-medium text-foreground">{seg.label}</span>
                  <span>
                    {formatMaskedMoney(seg.value, privacyHidden)} ({seg.pct}%)
                  </span>
                </span>
              ))}
            </div>
          </div>
          <div className="mt-2.5 flex h-2.5 w-full overflow-hidden rounded-full bg-surface-subtle">
            {segments.map((seg) => {
              const numPct = parseDecimalScaled(seg.pct) ?? 0n;
              if (numPct <= 0n) return null;
              return (
                <div
                  key={seg.key}
                  data-progress-fill
                  className="h-full cursor-pointer transition-opacity hover:opacity-85"
                  style={{
                    width: `${Math.max(1.5, Number(seg.pct))}%`,
                    backgroundColor: seg.color,
                  }}
                  onMouseEnter={(e) =>
                    showTooltip(
                      {
                        title: seg.label,
                        subtitle: `折算主币种 ${baseCcy}`,
                        rows: [
                          {
                            label: "金额",
                            value: `${formatMaskedMoney(seg.value, privacyHidden)} ${baseCcy}`,
                            color: seg.color,
                            emphasis: true,
                          },
                          { label: "结构占比", value: `${seg.pct}%` },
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

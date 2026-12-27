"use client";
// 总览页核心账户与负债快照卡：使用 BigInt 计算现金/持仓/负债三段结构占比并展示前 6 个账户。

import Link from "next/link";
import { useEffect, useMemo, useRef } from "react";
import { ArrowUpRight, CreditCard, Wallet } from "lucide-react";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import type { AccountSnapshotItem } from "@/lib/api/dashboard";
import { ASSET_STRUCTURE_COLORS } from "@/lib/chart-palette";
import { divRatioPct, formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatMaskedMoney } from "@/lib/format";
import { animateProgressBars } from "@/lib/motion";

interface OverviewAccountsCardProps {
  accounts: AccountSnapshotItem[];
  cashTotal: string;
  investTotal: string;
  liabilityTotal: string;
  baseCurrency: string;
  privacyHidden: boolean;
}

export function OverviewAccountsCard({
  accounts,
  cashTotal,
  investTotal,
  liabilityTotal,
  baseCurrency,
  privacyHidden,
}: OverviewAccountsCardProps) {
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const structure = useMemo(() => {
    const cash = parseDecimalScaled(cashTotal) ?? 0n;
    const inv = parseDecimalScaled(investTotal) ?? 0n;
    const liab = parseDecimalScaled(liabilityTotal) ?? 0n;
    const safeCash = cash > 0n ? cash : 0n;
    const safeInv = inv > 0n ? inv : 0n;
    const safeLiab = liab > 0n ? liab : 0n;
    const gross = safeCash + safeInv + safeLiab;
    const denom = gross > 0n ? gross : 1n;
    return {
      cashPct: Number(divRatioPct(safeCash, denom) ?? "0"),
      invPct: Number(divRatioPct(safeInv, denom) ?? "0"),
      liabPct: Number(divRatioPct(safeLiab, denom) ?? "0"),
      cashStr: formatScaledDecimal(safeCash, 2),
      invStr: formatScaledDecimal(safeInv, 2),
      liabStr: formatScaledDecimal(safeLiab, 2),
    };
  }, [cashTotal, investTotal, liabilityTotal]);

  useEffect(() => {
    animateProgressBars(wrapRef.current, "[data-progress-fill]");
  }, [structure, accounts.length]);

  return (
    <div ref={wrapRef} className="ol-surface-card flex h-full flex-col p-5" onMouseLeave={hideTooltip}>
      <div className="flex items-center justify-between gap-2">
        <h2 className="text-[15.5px] font-bold text-foreground">核心账户与负债快照</h2>
        <Link
          href="/accounts"
          className="inline-flex items-center gap-0.5 text-xs font-semibold text-accent-ink hover:underline"
        >
          <span>全部账户</span>
          <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
        </Link>
      </div>

      {/* 现金流动性 / 投资持仓 / 待还负债三段结构占比条 */}
      <div className="mt-3 space-y-1.5">
        <div className="flex h-2.5 w-full overflow-hidden rounded-full bg-surface-subtle">
          {[
            { key: "cash", label: "现金流动性", val: structure.cashStr, pct: structure.cashPct, col: ASSET_STRUCTURE_COLORS.cash },
            { key: "inv", label: "投资持仓", val: structure.invStr, pct: structure.invPct, col: ASSET_STRUCTURE_COLORS.invest },
            { key: "liab", label: "待还负债", val: structure.liabStr, pct: structure.liabPct, col: ASSET_STRUCTURE_COLORS.liability },
          ].map((seg) =>
            seg.pct > 0 ? (
              <div
                key={seg.key}
                data-progress-fill
                className="h-full cursor-pointer transition-opacity hover:opacity-85"
                style={{ width: `${Math.max(2, seg.pct)}%`, backgroundColor: seg.col }}
                onMouseEnter={(e) =>
                  showTooltip(
                    {
                      title: seg.label,
                      rows: [
                        {
                          label: "金额",
                          value: `${formatMaskedMoney(seg.val, privacyHidden)} ${baseCurrency}`,
                          color: seg.col,
                          emphasis: true,
                        },
                        { label: "结构占比", value: `${seg.pct.toFixed(1)}%` },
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
        <div className="flex flex-wrap items-center gap-x-4 gap-y-1 text-[11px] text-muted-foreground tabular-nums">
          <span className="inline-flex items-center gap-1">
            <span className="h-2 w-2 rounded-full" style={{ backgroundColor: ASSET_STRUCTURE_COLORS.cash }} />
            流动性 {structure.cashPct.toFixed(1)}%
          </span>
          <span className="inline-flex items-center gap-1">
            <span className="h-2 w-2 rounded-full" style={{ backgroundColor: ASSET_STRUCTURE_COLORS.invest }} />
            持仓 {structure.invPct.toFixed(1)}%
          </span>
          <span className="inline-flex items-center gap-1">
            <span className="h-2 w-2 rounded-full" style={{ backgroundColor: ASSET_STRUCTURE_COLORS.liability }} />
            负债 {structure.liabPct.toFixed(1)}%
          </span>
        </div>
      </div>

      {accounts.length === 0 ? (
        <div className="mt-4">
          <EmptyState icon={Wallet} title="暂无活跃账户" compact />
        </div>
      ) : (
        <div className="mt-4 flex flex-1 flex-col justify-between gap-2">
          {accounts.slice(0, 6).map((acc) => {
            const isCredit = acc.account_type === "credit_card";
            const totalScaled = parseDecimalScaled(acc.total_value_base) ?? 0n;
            const isNeg = totalScaled < 0n;
            return (
              <div
                key={acc.id}
                className="ol-metric-well flex items-center justify-between gap-2 px-3 py-2 text-xs transition-colors hover:border-accent-border"
                onMouseEnter={(e) =>
                  showTooltip(
                    {
                      title: acc.name,
                      subtitle: `${acc.account_type} · ${acc.currency}`,
                      rows: [
                        {
                          label: "账户资金",
                          value: `${formatMaskedMoney(acc.cash_balance_base, privacyHidden)} ${baseCurrency}`,
                        },
                        {
                          label: "持仓市值",
                          value: `${formatMaskedMoney(acc.invest_value_base, privacyHidden)} ${baseCurrency}`,
                        },
                        {
                          label: "合计折算",
                          value: `${formatMaskedMoney(acc.total_value_base, privacyHidden)} ${baseCurrency}`,
                          emphasis: true,
                        },
                      ],
                    },
                    e.clientX,
                    e.clientY,
                  )
                }
                onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
              >
                <span className="flex min-w-0 items-center gap-2">
                  {isCredit ? (
                    <CreditCard className="h-3.5 w-3.5 shrink-0 text-warning" aria-hidden="true" />
                  ) : (
                    <Wallet className="h-3.5 w-3.5 shrink-0 text-accent-ink" aria-hidden="true" />
                  )}
                  <span className="truncate font-medium text-foreground">{acc.name}</span>
                  <span className="text-[11px] text-muted-foreground">{acc.currency}</span>
                </span>
                <span
                  className={`shrink-0 font-semibold tabular-nums ${
                    isNeg && !isCredit ? "text-danger" : "text-foreground"
                  }`}
                >
                  {formatMaskedMoney(acc.total_value_base, privacyHidden)} {baseCurrency}
                </span>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}

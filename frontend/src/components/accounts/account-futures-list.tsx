"use client";
// 账户详情抽屉内嵌的币安统一账户/合约持仓列表：展示绑定连接的净权益与 UM/CM 头寸摘要。

import Link from "next/link";
import { ArrowUpRight } from "lucide-react";
import { pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import type { FuturesPositionOut } from "@/lib/api/exchanges";
import { formatGroupedDecimal, formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";

interface AccountFuturesListProps {
  equityBase: string;
  positions: FuturesPositionOut[];
  baseCurrency: string;
  privacyHidden: boolean;
  hasSpotPositions: boolean;
}

export function AccountFuturesList({
  equityBase,
  positions,
  baseCurrency,
  privacyHidden,
  hasSpotPositions,
}: AccountFuturesListProps) {
  return (
    <div className={hasSpotPositions ? "mt-3 border-t border-border pt-3" : ""}>
      <div className="mb-2 flex items-center justify-between gap-2 text-xs">
        <div className="flex items-center gap-2">
          <span className="font-semibold text-foreground">币安统一账户 / 合约持仓</span>
          <span className="ol-badge ol-badge-accent py-0 text-[10px]">
            净权益 {formatMaskedMoney(equityBase, privacyHidden)} {baseCurrency}
          </span>
        </div>
        <Link
          href="/investments"
          className="inline-flex items-center gap-0.5 text-[11px] font-medium text-accent-ink hover:underline"
        >
          <span>投资页详情</span>
          <ArrowUpRight className="h-3 w-3" aria-hidden="true" />
        </Link>
      </div>

      {positions.length === 0 ? (
        <div className="py-2 text-xs text-muted-foreground">当前无开仓合约头寸</div>
      ) : (
        <div className="divide-y divide-border">
          {positions.map((p) => {
            const isLong = p.position_side === "LONG";
            return (
              <div
                key={p.id}
                className="flex items-center justify-between gap-2 py-2.5 text-xs"
              >
                <div className="min-w-0">
                  <div className="flex flex-wrap items-center gap-1.5">
                    <span className="font-mono font-semibold text-foreground">{p.symbol}</span>
                    <span className="ol-badge py-0 text-[10px]">
                      {p.market_type === "UM" ? "U本位" : "币本位"}
                    </span>
                    <span
                      className={`ol-badge py-0 text-[10px] font-semibold ${
                        isLong ? "text-pnl-up" : "text-pnl-down"
                      }`}
                    >
                      {isLong ? "做多" : "做空"} {p.leverage}x
                    </span>
                  </div>
                  <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                    数量 {formatMaskedMoney(trimTrailingZeros(p.position_amt, 2), privacyHidden)} ·
                    标记价 {formatGroupedDecimal(trimTrailingZeros(p.mark_price, 2))} · 均价{" "}
                    {formatGroupedDecimal(trimTrailingZeros(p.entry_price, 2))}
                  </div>
                </div>
                <div className="shrink-0 text-right tabular-nums">
                  <div className={`font-semibold ${pnlClass(p.unrealized_pnl_base)}`}>
                    {formatSignedMaskedMoney(p.unrealized_pnl_base, privacyHidden)}
                  </div>
                  <div className="text-[11px] text-muted-foreground">
                    ${formatSignedMaskedMoney(p.unrealized_pnl_usd, privacyHidden)}
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}

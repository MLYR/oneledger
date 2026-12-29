"use client";
// 已清仓持仓默认折叠区：展示清仓标的战绩（轮次/清仓日/已实现/分红/总盈亏）并提供复买与删除入口。

import { useMemo, useState } from "react";
import { ChevronDown, ChevronRight, History, Plus, Trash2 } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import type { PositionItemOut } from "@/lib/api/investments";
import type { AssetClass } from "@/lib/api/market";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";

interface ClosedPositionsSectionProps {
  items: PositionItemOut[];
  privacyHidden: boolean;
  onSelectPosition: (item: PositionItemOut) => void;
  onRebuy: (item: PositionItemOut) => void;
  onDeletePosition: (item: PositionItemOut) => void;
}

const MARKET_SHORT: Record<AssetClass, string> = {
  CN_STOCK: "A股/ETF",
  HK_STOCK: "港股",
  US_STOCK: "美股",
  CN_FUND: "公募",
  CN_QDII: "QDII",
  CRYPTO: "加密",
};

function sumTwoScaled(a?: string | null, b?: string | null): bigint {
  return (parseDecimalScaled(a) ?? 0n) + (parseDecimalScaled(b) ?? 0n);
}

export function ClosedPositionsSection({
  items,
  privacyHidden,
  onSelectPosition,
  onRebuy,
  onDeletePosition,
}: ClosedPositionsSectionProps) {
  const [expanded, setExpanded] = useState(false);

  const summaryTotalStr = useMemo(() => {
    let total = 0n;
    for (const it of items) {
      total += sumTwoScaled(it.realized_pnl_base, it.dividend_total_base);
    }
    return formatScaledDecimal(total, 2);
  }, [items]);

  if (items.length === 0) return null;

  return (
    <section className="ol-surface-card mt-4">
      <button
        type="button"
        aria-expanded={expanded}
        onClick={() => setExpanded((prev) => !prev)}
        className="flex w-full flex-wrap items-center justify-between gap-2 px-4 py-3 text-left transition-colors hover:bg-surface-subtle/50"
      >
        <div className="flex items-center gap-2">
          {expanded ? (
            <ChevronDown className="h-4 w-4 text-muted-foreground" aria-hidden="true" />
          ) : (
            <ChevronRight className="h-4 w-4 text-muted-foreground" aria-hidden="true" />
          )}
          <History className="h-3.5 w-3.5 text-muted-foreground" aria-hidden="true" />
          <span className="text-[13px] font-bold tracking-wide text-foreground">
            已清仓持仓
          </span>
          <span className="ol-badge tabular-nums">{items.length}</span>
        </div>

        <div className="flex items-center gap-2 text-xs">
          <span className="text-muted-foreground">累计战绩（含分红）</span>
          <span className={`font-semibold tabular-nums ${pnlClass(summaryTotalStr)}`}>
            {formatSignedMaskedMoney(summaryTotalStr, privacyHidden)}
          </span>
        </div>
      </button>

      {expanded ? (
        <div className="overflow-x-auto border-t border-border">
          <table className="w-full min-w-[760px] border-collapse text-left text-xs">
            <thead>
              <tr className="border-b border-border bg-surface-subtle/60 text-[11px] font-semibold text-muted-foreground">
                <th className="px-4 py-2.5">标的 / 账户</th>
                <th className="px-2.5 py-2.5 text-right">轮次</th>
                <th className="px-2.5 py-2.5 text-right">清仓日期</th>
                <th className="px-2.5 py-2.5 text-right">已实现盈亏</th>
                <th className="px-2.5 py-2.5 text-right">现金分红</th>
                <th className="px-2.5 py-2.5 text-right">历史总盈亏</th>
                <th className="px-4 py-2.5 text-right">操作</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-border">
              {items.map((row) => {
                const totalStr = formatScaledDecimal(
                  sumTwoScaled(row.realized_pnl_base, row.dividend_total_base),
                  2,
                );
                const rounds = row.round_count ?? 1;
                return (
                  <tr
                    key={row.position_id}
                    onClick={() => onSelectPosition(row)}
                    className="cursor-pointer transition-colors hover:bg-surface-subtle/40"
                  >
                    <td className="px-4 py-3">
                      <div className="flex items-center gap-1.5">
                        <span className="font-semibold text-foreground">{row.name}</span>
                        <span className="ol-badge">
                          {MARKET_SHORT[row.asset_class] ?? row.asset_class}
                        </span>
                      </div>
                      <div className="mt-0.5 text-[11px] text-muted-foreground">
                        <span className="font-mono tabular-nums">{row.symbol}</span> ·{" "}
                        {row.account_name}
                      </div>
                    </td>
                    <td className="px-2.5 py-3 text-right tabular-nums text-muted-foreground">
                      {rounds} 轮
                    </td>
                    <td className="px-2.5 py-3 text-right tabular-nums text-muted-foreground">
                      {row.closed_at ?? "--"}
                    </td>
                    <td
                      className={`px-2.5 py-3 text-right font-medium tabular-nums ${pnlClass(row.realized_pnl_base)}`}
                    >
                      {formatSignedMaskedMoney(row.realized_pnl_base, privacyHidden)}
                    </td>
                    <td className="px-2.5 py-3 text-right tabular-nums text-foreground">
                      {formatMaskedMoney(row.dividend_total_base, privacyHidden)}
                    </td>
                    <td
                      className={`px-2.5 py-3 text-right font-semibold tabular-nums ${pnlClass(totalStr)}`}
                    >
                      {formatSignedMaskedMoney(totalStr, privacyHidden)}
                    </td>
                    <td
                      className="px-4 py-3 text-right"
                      onClick={(e) => e.stopPropagation()}
                    >
                      <div className="inline-flex items-center gap-1.5">
                        <button
                          type="button"
                          onClick={() => onRebuy(row)}
                          className="ol-tool-btn h-7 px-2.5 text-[11px]"
                        >
                          <Plus className="h-3 w-3" aria-hidden="true" />
                          <span>再次买入</span>
                        </button>
                        <button
                          type="button"
                          aria-label={`删除已清仓持仓 ${row.name}`}
                          onClick={() => onDeletePosition(row)}
                          className="rounded-[var(--radius-sm)] p-1.5 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                        >
                          <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                        </button>
                      </div>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      ) : null}
    </section>
  );
}

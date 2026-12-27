"use client";
// 投资事件历史流水表：支持按单持仓过滤、本地时间展示以及行内编辑/删除触发重放。

import { History, Pencil, Trash2 } from "lucide-react";
import { trimTrailingZeros } from "@/components/investments/positions-table";
import { EmptyState } from "@/components/ui/empty-state";
import type { InvestmentTxOut } from "@/lib/api/investments";
import {
  formatGroupedDecimal,
  formatInvestmentEventType,
  formatMaskedMoney,
} from "@/lib/format";

interface HistoryFilter {
  accountId: string;
  assetId: string;
  label: string;
}

interface InvestmentHistoryTableProps {
  txList: InvestmentTxOut[];
  historyFilter: HistoryFilter | null;
  privacyHidden: boolean;
  onClearFilter: () => void;
  onEditTx: (tx: InvestmentTxOut) => void;
  onDeleteTx: (tx: InvestmentTxOut) => void;
}

export function InvestmentHistoryTable({
  txList,
  historyFilter,
  privacyHidden,
  onClearFilter,
  onEditTx,
  onDeleteTx,
}: InvestmentHistoryTableProps) {
  const displayedTxs = historyFilter
    ? txList.filter(
        (tx) =>
          tx.account_id === historyFilter.accountId && tx.asset_id === historyFilter.assetId,
      )
    : txList;

  return (
    <section className="ol-surface-card overflow-hidden">
      {historyFilter ? (
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-border bg-surface-subtle/70 px-4 py-2.5 text-xs">
          <span className="text-muted-foreground">
            当前仅显示：<strong className="text-foreground">{historyFilter.label}</strong>
          </span>
          <button
            type="button"
            onClick={onClearFilter}
            className="font-semibold text-accent-ink hover:underline"
          >
            显示全部流水
          </button>
        </div>
      ) : null}

      {displayedTxs.length === 0 ? (
        <div className="p-5">
          <EmptyState
            icon={History}
            title="暂无投资变动流水"
            description="点击右上角「录入持仓」记录买入、卖出、分红或初始化快照。"
            compact
          />
        </div>
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full min-w-[640px] border-collapse text-left text-xs">
            <thead>
              <tr className="border-b border-border bg-surface-subtle/50 text-[11px] font-semibold text-muted-foreground">
                <th className="px-4 py-2.5">时间</th>
                <th className="px-3 py-2.5">标的 / 账户</th>
                <th className="px-3 py-2.5">事件</th>
                <th className="px-3 py-2.5 text-right">数量</th>
                <th className="px-3 py-2.5 text-right">单价 / 费用</th>
                <th className="px-4 py-2.5 text-right">操作</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-border">
              {displayedTxs.map((tx) => (
                <tr key={tx.id} className="hover:bg-surface-subtle/40">
                  <td className="px-4 py-2.5 text-muted-foreground tabular-nums">
                    {new Date(tx.occurred_at).toLocaleString("zh-CN", {
                      month: "2-digit",
                      day: "2-digit",
                      hour: "2-digit",
                      minute: "2-digit",
                      hour12: false,
                    })}
                  </td>
                  <td className="px-3 py-2.5">
                    <div className="font-semibold text-foreground">
                      {tx.asset_name}{" "}
                      <span className="font-mono font-normal text-muted-foreground tabular-nums">
                        ({tx.symbol})
                      </span>
                    </div>
                    <div className="text-[11px] text-muted-foreground">{tx.account_name}</div>
                  </td>
                  <td className="px-3 py-2.5">
                    <span className="rounded-[var(--radius-sm)] border border-border bg-surface-subtle px-2 py-0.5 text-[11px] font-medium text-foreground">
                      {formatInvestmentEventType(tx.event_type)}
                    </span>
                  </td>
                  <td className="px-3 py-2.5 text-right tabular-nums">
                    {formatMaskedMoney(trimTrailingZeros(tx.quantity_delta, 0), privacyHidden)}
                  </td>
                  <td className="px-3 py-2.5 text-right tabular-nums">
                    <div>
                      {formatGroupedDecimal(trimTrailingZeros(tx.unit_price, 2))} {tx.currency}
                    </div>
                    <div className="text-[11px] text-muted-foreground">
                      费 {formatGroupedDecimal(trimTrailingZeros(tx.fee, 2))}
                    </div>
                  </td>
                  <td className="px-4 py-2.5 text-right">
                    <div className="inline-flex items-center justify-end gap-1.5">
                      <button
                        type="button"
                        onClick={() => onEditTx(tx)}
                        aria-label={`编辑 ${tx.symbol} 投资流水`}
                        title="编辑该笔流水（可修改所属账户、数量、单价）"
                        className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink sm:h-7 sm:w-7"
                      >
                        <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                      </button>
                      <button
                        type="button"
                        onClick={() => onDeleteTx(tx)}
                        aria-label={`删除 ${tx.symbol} 投资流水`}
                        title="删除该笔流水"
                        className="inline-flex h-8 w-8 items-center justify-center rounded-[var(--radius-sm)] border border-border-strong bg-surface text-secondary-foreground hover:border-danger-border hover:bg-danger-soft hover:text-danger sm:h-7 sm:w-7"
                      >
                        <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                      </button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

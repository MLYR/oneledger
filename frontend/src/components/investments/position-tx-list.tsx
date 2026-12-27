"use client";
// 持仓详情抽屉内的交易流水列表：展示单标的历次事件并挂载编辑/删除回调。

import { Pencil, Trash2 } from "lucide-react";
import { trimTrailingZeros } from "@/components/investments/positions-table";
import type { InvestmentTxOut } from "@/lib/api/investments";
import {
  formatGroupedDecimal,
  formatInvestmentEventType,
  formatMaskedMoney,
} from "@/lib/format";

interface PositionTxListProps {
  transactions: InvestmentTxOut[];
  privacyHidden: boolean;
  onEditTx?: (tx: InvestmentTxOut) => void;
  onDeleteTx?: (tx: InvestmentTxOut) => void;
}

export function PositionTxList({
  transactions,
  privacyHidden,
  onEditTx,
  onDeleteTx,
}: PositionTxListProps) {
  return (
    <div className="ol-surface-card p-4">
      <div className="mb-2 flex items-center justify-between">
        <h3 className="text-xs font-bold text-foreground">
          该持仓交易流水 ({transactions.length})
        </h3>
      </div>
      <div className="divide-y divide-border">
        {transactions.map((tx) => (
          <div key={tx.id} className="flex items-center justify-between gap-2 py-2.5 text-xs">
            <div className="min-w-0">
              <div className="flex items-center gap-1.5">
                <span className="ol-badge">{formatInvestmentEventType(tx.event_type)}</span>
                <span className="text-muted-foreground tabular-nums">
                  {new Date(tx.occurred_at).toLocaleString("zh-CN", {
                    year: "numeric",
                    month: "2-digit",
                    day: "2-digit",
                    hour: "2-digit",
                    minute: "2-digit",
                    hour12: false,
                  })}
                </span>
              </div>
              <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
                数量 {formatMaskedMoney(trimTrailingZeros(tx.quantity_delta, 0), privacyHidden)} · 单价{" "}
                {formatGroupedDecimal(trimTrailingZeros(tx.unit_price, 2))} {tx.currency}
                {Number(tx.fee) > 0 ? ` · 费 ${trimTrailingZeros(tx.fee, 2)}` : ""}
              </div>
            </div>
            {onEditTx || onDeleteTx ? (
              <div className="flex shrink-0 items-center gap-1">
                {onEditTx ? (
                  <button
                    type="button"
                    onClick={() => onEditTx(tx)}
                    aria-label="编辑该笔流水"
                    className="rounded-[var(--radius-sm)] p-1.5 text-muted-foreground hover:bg-accent-soft hover:text-accent-ink"
                  >
                    <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                  </button>
                ) : null}
                {onDeleteTx ? (
                  <button
                    type="button"
                    onClick={() => onDeleteTx(tx)}
                    aria-label="删除该笔流水"
                    className="rounded-[var(--radius-sm)] p-1.5 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                  >
                    <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                  </button>
                ) : null}
              </div>
            ) : null}
          </div>
        ))}
      </div>
    </div>
  );
}

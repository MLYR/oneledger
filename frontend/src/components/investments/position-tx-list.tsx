"use client";
// 持仓详情抽屉内的分轮交易流水列表：按清仓/复买轮次分组展示每轮战绩与历次事件。

import { Pencil, Trash2 } from "lucide-react";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import type { InvestmentTxOut, PositionRoundOut } from "@/lib/api/investments";
import {
  formatGroupedDecimal,
  formatInvestmentEventType,
  formatMaskedMoney,
  formatSignedMaskedMoney,
} from "@/lib/format";

interface PositionTxListProps {
  transactions: InvestmentTxOut[];
  rounds?: PositionRoundOut[];
  baseCurrency?: string;
  privacyHidden: boolean;
  onEditTx?: (tx: InvestmentTxOut) => void;
  onDeleteTx?: (tx: InvestmentTxOut) => void;
}

export function PositionTxList({
  transactions,
  rounds = [],
  privacyHidden,
  onEditTx,
  onDeleteTx,
}: PositionTxListProps) {
  const txById = new Map(transactions.map((t) => [t.id, t]));
  const hasRounds = rounds.length > 0;

  function renderTxRow(tx: InvestmentTxOut) {
    return (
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
    );
  }

  return (
    <div className="ol-surface-card p-4">
      <div className="mb-2 flex items-center justify-between">
        <h3 className="text-xs font-bold text-foreground">
          {hasRounds
            ? `分轮交易流水（共 ${rounds.length} 轮 · ${transactions.length} 笔）`
            : `该持仓交易流水 (${transactions.length})`}
        </h3>
      </div>

      {hasRounds ? (
        <div className="space-y-3">
          {rounds.map((r) => {
            const roundTxs = (r.tx_ids ?? [])
              .map((id) => txById.get(id))
              .filter((t): t is InvestmentTxOut => Boolean(t))
              .sort(
                (a, b) =>
                  new Date(b.occurred_at).getTime() - new Date(a.occurred_at).getTime(),
              );
            return (
              <div
                key={r.round_no}
                className="rounded-[var(--radius)] border border-border bg-surface-subtle/30 px-3 py-2"
              >
                <div className="mb-1 flex flex-wrap items-center justify-between gap-2 border-b border-border pb-2 text-xs">
                  <div className="flex flex-wrap items-center gap-1.5">
                    <span className="font-bold text-foreground">第 {r.round_no} 轮</span>
                    <span
                      className={`ol-badge ${r.status === "open" ? "ol-badge-ok" : ""}`}
                    >
                      {r.status === "open" ? "持仓中" : "已清仓"}
                    </span>
                    <span className="text-[11px] text-muted-foreground tabular-nums">
                      {r.started_at}
                      {r.ended_at ? ` ~ ${r.ended_at}` : " 至今"} · {r.holding_days}天
                    </span>
                  </div>
                  <div className="flex items-center gap-1.5 text-[11px] font-semibold tabular-nums">
                    <span className={pnlClass(r.total_pnl_base)}>
                      {formatSignedMaskedMoney(r.total_pnl_base, privacyHidden)}
                    </span>
                    {r.return_pct ? (
                      <span className={pnlClass(r.return_pct)}>
                        ({formatSigned(r.return_pct)}%)
                      </span>
                    ) : null}
                  </div>
                </div>
                <div className="divide-y divide-border">{roundTxs.map(renderTxRow)}</div>
              </div>
            );
          })}
        </div>
      ) : (
        <div className="divide-y divide-border">{transactions.map(renderTxRow)}</div>
      )}
    </div>
  );
}

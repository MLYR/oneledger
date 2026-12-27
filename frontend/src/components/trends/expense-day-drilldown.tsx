"use client";
// 单日消费明细下钻侧栏：展示趋势柱图或热力日历选中日期的日常收支流水。

import { ReceiptText } from "lucide-react";
import { EmptyState } from "@/components/ui/empty-state";
import type { TransactionOut } from "@/lib/api/ledger";
import { formatMaskedMoney, formatTxSource } from "@/lib/format";

interface ExpenseDayDrilldownProps {
  selectedDay: string | null;
  loading: boolean;
  dayTxs: TransactionOut[];
  privacyHidden: boolean;
}

export function ExpenseDayDrilldown({
  selectedDay,
  loading,
  dayTxs,
  privacyHidden,
}: ExpenseDayDrilldownProps) {
  return (
    <div className="ol-surface-card p-5 lg:col-span-4">
      <h2 className="text-[15.5px] font-bold text-foreground">
        {selectedDay ? `${selectedDay} 消费明细` : "选中日期下钻"}
      </h2>
      <p className="mt-0.5 text-xs text-muted-foreground">
        点击趋势柱条或日历格子查看当日流水
      </p>

      {loading ? (
        <p className="mt-4 text-xs text-muted-foreground">正在加载当日流水...</p>
      ) : !selectedDay ? (
        <div className="mt-4">
          <EmptyState icon={ReceiptText} title="未选中日期" compact />
        </div>
      ) : dayTxs.length === 0 ? (
        <div className="mt-4">
          <EmptyState icon={ReceiptText} title={`${selectedDay} 无日常消费记录`} compact />
        </div>
      ) : (
        <div className="mt-3 max-h-[340px] divide-y divide-border overflow-y-auto">
          {dayTxs.map((tx) => {
            const sourceLabel = formatTxSource(tx.source);
            return (
              <div key={tx.id} className="flex items-center justify-between gap-2 py-2.5 text-xs">
                <div className="min-w-0">
                  <div className="truncate font-medium text-foreground">
                    {tx.note || (tx.tx_type === "income" ? "日常收入" : "日常支出")}
                  </div>
                  {/* 经本地时区格式化显示时分，严禁对 ISO 字符串直接 .slice() */}
                  <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                    {new Date(tx.occurred_at).toLocaleTimeString("zh-CN", {
                      hour: "2-digit",
                      minute: "2-digit",
                      hour12: false,
                    })}
                    {sourceLabel ? ` · ${sourceLabel}` : ""}
                  </div>
                </div>
                <div
                  className={`shrink-0 font-semibold tabular-nums ${
                    tx.tx_type === "income" ? "text-income" : "text-foreground"
                  }`}
                >
                  {tx.tx_type === "income" ? "+" : "-"}
                  {formatMaskedMoney(tx.amount, privacyHidden)} {tx.currency}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}

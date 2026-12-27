"use client";
// 投资持仓与流水删除确认弹窗：区分彻底撤销误录持仓（连带回滚资金）与删除单笔流水（触发重放）。

import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import type { InvestmentTxOut, PositionItemOut } from "@/lib/api/investments";
import { formatInvestmentEventType } from "@/lib/format";

export type InvestmentConfirmState =
  | { kind: "position"; item: PositionItemOut }
  | { kind: "tx"; tx: InvestmentTxOut }
  | null;

interface InvestmentDeleteDialogProps {
  confirmState: InvestmentConfirmState;
  busy: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}

export function InvestmentDeleteDialog({
  confirmState,
  busy,
  onConfirm,
  onCancel,
}: InvestmentDeleteDialogProps) {
  const isPos = confirmState?.kind === "position";
  return (
    <ConfirmDialog
      open={Boolean(confirmState)}
      title={
        isPos
          ? `撤销并删除持仓「${confirmState.item.name}」`
          : "确认删除该笔投资流水"
      }
      description={
        isPos
          ? "该操作用于撤销误录持仓，将彻底移除对应记录（不会保留在已清仓列表中）。"
          : "删除后系统将按时间顺序自动重放剩余流水，重新计算该持仓的加权均价与盈亏。"
      }
      details={
        isPos
          ? [
              `标的：${confirmState.item.name} (${confirmState.item.symbol}) · 账户：${confirmState.item.account_name}`,
              "同事务删除该持仓名下的全部历史投资流水",
              "自动回滚此前关联扣减或入账的资金账户余额",
            ]
          : confirmState?.kind === "tx"
            ? [
                `标的：${confirmState.tx.asset_name} (${confirmState.tx.symbol}) · 事件：${formatInvestmentEventType(confirmState.tx.event_type)}`,
                confirmState.tx.linked_tx_id
                  ? "该笔流水已关联资金账户，删除将同步回滚账户余额"
                  : "该笔流水未联动资金账户，不影响现金余额",
              ]
            : undefined
      }
      confirmLabel={isPos ? "确认删除持仓" : "确认删除流水"}
      variant="danger"
      busy={busy}
      onConfirm={onConfirm}
      onCancel={onCancel}
    />
  );
}

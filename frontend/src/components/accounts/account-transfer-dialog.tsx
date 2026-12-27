"use client";
// 账户划转、银证转账与信用卡一键还款弹窗：支持同币种直转与跨币种实到金额录入。

import { useEffect, useRef, useState } from "react";
import { ArrowLeftRight, Check } from "lucide-react";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { UiSelect } from "@/components/ui/ui-select";
import { ApiError } from "@/lib/api/client";
import {
  type AccountSummaryItem,
  createTransaction,
  generateIdempotencyKey,
} from "@/lib/api/ledger";

interface AccountTransferDialogProps {
  open: boolean;
  accounts: AccountSummaryItem[];
  defaultFromId?: string | null;
  defaultToId?: string | null;
  defaultAmount?: string | null;
  defaultNote?: string | null;
  onClose: () => void;
  onTransferred: () => void;
}

export function AccountTransferDialog({
  open,
  accounts,
  defaultFromId,
  defaultToId,
  defaultAmount,
  defaultNote,
  onClose,
  onTransferred,
}: AccountTransferDialogProps) {
  const activeAccounts = accounts.filter((a) => !a.is_archived);
  const [fromId, setFromId] = useState("");
  const [toId, setToId] = useState("");
  const [amount, setAmount] = useState("");
  const [toAmount, setToAmount] = useState("");
  const [note, setNote] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const wasOpenRef = useRef(false);
  const activeAccountsRef = useRef(activeAccounts);
  activeAccountsRef.current = activeAccounts;

  useEffect(() => {
    // 仅在弹窗由关闭变为打开时重置表单，避免后台刷新 accounts 时清空用户输入
    const justOpened = open && !wasOpenRef.current;
    wasOpenRef.current = open;
    if (!justOpened) return;

    const currentAccounts = activeAccountsRef.current;
    setError(null);
    setAmount(defaultAmount ?? "");
    setToAmount("");
    setNote(defaultNote ?? "");

    if (defaultToId && !defaultFromId) {
      // 仅预填转入账户（如信用卡还款）时，默认挑选首个日常资金户作为付款账户
      const cashCandidate =
        currentAccounts.find((a) => a.id !== defaultToId && a.group === "cash") ??
        currentAccounts.find((a) => a.id !== defaultToId);
      setFromId(cashCandidate?.id ?? "");
      setToId(defaultToId);
    } else {
      const initialFrom = defaultFromId ?? currentAccounts[0]?.id ?? "";
      const initialTo =
        defaultToId ?? currentAccounts.find((a) => a.id !== initialFrom)?.id ?? "";
      setFromId(initialFrom);
      setToId(initialTo);
    }
  }, [open, defaultFromId, defaultToId, defaultAmount, defaultNote]);

  const fromAcc = activeAccounts.find((a) => a.id === fromId);
  const toAcc = activeAccounts.find((a) => a.id === toId);
  const isCrossCurrency = Boolean(fromAcc && toAcc && fromAcc.currency !== toAcc.currency);

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    if (!fromId || !toId || fromId === toId) {
      setError("请选择两个不同的转出与转入账户");
      return;
    }
    if (!/^\d+(\.\d{1,2})?$/.test(amount.trim()) || Number(amount) <= 0) {
      setError("请输入大于 0 的转出金额");
      return;
    }
    if (isCrossCurrency && (!/^\d+(\.\d{1,2})?$/.test(toAmount.trim()) || Number(toAmount) <= 0)) {
      setError("跨币种划转请填写实际入账金额");
      return;
    }

    setSubmitting(true);
    try {
      await createTransaction(
        {
          tx_type: "transfer",
          account_id: fromId,
          to_account_id: toId,
          amount: amount.trim(),
          currency: fromAcc?.currency ?? "CNY",
          to_amount: isCrossCurrency ? toAmount.trim() : null,
          occurred_at: new Date().toISOString(),
          note:
            note.trim() ||
            (fromAcc && toAcc ? `${fromAcc.name} → ${toAcc.name}` : "账户划转"),
          tags: ["transfer"],
          source: "manual",
        },
        generateIdempotencyKey(),
      );
      onTransferred();
      onClose();
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "资金划转失败");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <ArrowLeftRight className="h-4 w-4 text-accent-ink" aria-hidden="true" />
            <span>{defaultNote === "信用卡还款" ? "信用卡还款划转" : "账户划转 / 银证转账"}</span>
          </DialogTitle>
          <DialogDescription>
            支持同币种直转、跨币种按实际入账额划转及信用卡一键还款
          </DialogDescription>
        </DialogHeader>

        <form onSubmit={handleSubmit} className="mt-3 space-y-4">
          {error ? (
            <div className="ol-danger-box px-3 py-2 text-xs font-medium" role="alert">
              {error}
            </div>
          ) : null}

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label className="block text-xs font-medium text-muted-foreground">转出账户</label>
              <UiSelect
                ariaLabel="转出账户"
                value={fromId}
                onValueChange={setFromId}
                className="mt-1"
                options={activeAccounts.map((a) => ({
                  value: a.id,
                  label: `${a.name} (${a.current_balance} ${a.currency})`,
                }))}
              />
            </div>
            <div>
              <label className="block text-xs font-medium text-muted-foreground">转入账户</label>
              <UiSelect
                ariaLabel="转入账户"
                value={toId}
                onValueChange={setToId}
                className="mt-1"
                options={activeAccounts.map((a) => ({
                  value: a.id,
                  label: `${a.name} (${a.current_balance} ${a.currency})`,
                }))}
              />
            </div>
          </div>

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label htmlFor="tr-amt" className="block text-xs font-medium text-muted-foreground">
                转出金额 ({fromAcc?.currency ?? "CNY"})
              </label>
              <input
                id="tr-amt"
                type="text"
                inputMode="decimal"
                value={amount}
                onChange={(e) => setAmount(e.target.value)}
                placeholder="0.00"
                className="ol-input mt-1 h-9 w-full px-3 text-sm tabular-nums"
              />
            </div>

            {isCrossCurrency ? (
              <div>
                <label htmlFor="tr-to-amt" className="block text-xs font-medium text-muted-foreground">
                  入账金额 ({toAcc?.currency})
                </label>
                <input
                  id="tr-to-amt"
                  type="text"
                  inputMode="decimal"
                  value={toAmount}
                  onChange={(e) => setToAmount(e.target.value)}
                  placeholder="实际到账额"
                  className="ol-input mt-1 h-9 w-full px-3 text-sm tabular-nums"
                />
              </div>
            ) : null}
          </div>

          <div>
            <label htmlFor="tr-note" className="block text-xs font-medium text-muted-foreground">
              备注（可选）
            </label>
            <input
              id="tr-note"
              type="text"
              value={note}
              onChange={(e) => setNote(e.target.value)}
              placeholder="如 银证转入 / 信用卡还款"
              className="ol-input mt-1 h-9 w-full px-3 text-sm"
            />
          </div>

          <DialogFooter>
            <button type="button" onClick={onClose} className="ol-tool-btn">
              取消
            </button>
            <button type="submit" disabled={submitting} className="ol-tool-btn-primary">
              <Check className="h-3.5 w-3.5" aria-hidden="true" />
              <span>{submitting ? "划转中..." : "确认划转"}</span>
            </button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}

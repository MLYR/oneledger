"use client";

import { useEffect, useRef, useState } from "react";
import { ArrowLeftRight, Check, X } from "lucide-react";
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
  onClose: () => void;
  onTransferred: () => void;
}

export function AccountTransferDialog({
  open,
  accounts,
  defaultFromId,
  defaultToId,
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
    const justOpened = open && !wasOpenRef.current;
    wasOpenRef.current = open;
    if (!justOpened) return;

    const currentAccounts = activeAccountsRef.current;
    setError(null);
    setAmount("");
    setToAmount("");
    setNote("");
    const initialFrom = defaultFromId ?? currentAccounts[0]?.id ?? "";
    const initialTo =
      defaultToId ??
      currentAccounts.find((a) => a.id !== initialFrom)?.id ??
      "";
    setFromId(initialFrom);
    setToId(initialTo);
  }, [open, defaultFromId, defaultToId]);

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, onClose]);

  if (!open) return null;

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
    <div
      className="fixed inset-0 z-[60] flex items-center justify-center bg-foreground/30 p-3 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-labelledby="transfer-dialog-title"
      onClick={onClose}
    >
      <div
        className="w-full max-w-md border border-border bg-surface p-5 text-foreground"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <ArrowLeftRight className="h-4 w-4 text-primary" aria-hidden="true" />
            <h2 id="transfer-dialog-title" className="text-base font-semibold">
              账户划转 / 银证转账
            </h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭划转弹窗"
            className="border border-border bg-background p-1.5 text-muted-foreground hover:border-primary hover:text-foreground"
            style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="mt-4 space-y-4">
          {error ? (
            <div
              className="border border-pnl-up/40 bg-background px-3 py-2 text-xs text-pnl-up"
              style={{ borderRadius: "var(--radius)" }}
            >
              {error}
            </div>
          ) : null}

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label htmlFor="tr-from" className="block text-xs font-medium text-muted-foreground">
                转出账户
              </label>
              <select
                id="tr-from"
                value={fromId}
                onChange={(e) => setFromId(e.target.value)}
                className="mt-1 w-full border border-border bg-background px-2.5 py-2 text-xs text-foreground focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              >
                {activeAccounts.map((a) => (
                  <option key={a.id} value={a.id}>
                    {a.name} ({a.current_balance} {a.currency})
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label htmlFor="tr-to" className="block text-xs font-medium text-muted-foreground">
                转入账户
              </label>
              <select
                id="tr-to"
                value={toId}
                onChange={(e) => setToId(e.target.value)}
                className="mt-1 w-full border border-border bg-background px-2.5 py-2 text-xs text-foreground focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              >
                {activeAccounts.map((a) => (
                  <option key={a.id} value={a.id}>
                    {a.name} ({a.current_balance} {a.currency})
                  </option>
                ))}
              </select>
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
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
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
                  className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                  style={{ borderRadius: "var(--radius)" }}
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
              className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground focus:border-primary focus:outline-none"
              style={{ borderRadius: "var(--radius)" }}
            />
          </div>

          <div className="flex items-center justify-end gap-2 pt-2">
            <button
              type="button"
              onClick={onClose}
              className="border border-border bg-background px-4 py-2 text-sm text-foreground hover:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              取消
            </button>
            <button
              type="submit"
              disabled={submitting}
              className="inline-flex items-center gap-1.5 bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
              style={{ borderRadius: "var(--radius)" }}
            >
              <Check className="h-4 w-4" aria-hidden="true" />
              <span>{submitting ? "划转中..." : "确认划转"}</span>
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

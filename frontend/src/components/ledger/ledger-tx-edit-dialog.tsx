"use client";

import { useEffect, useMemo, useState } from "react";
import { Check } from "lucide-react";
import { toast } from "sonner";
import { DateTimePicker } from "@/components/ui/date-picker";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { UiSelect, type UiSelectOption } from "@/components/ui/ui-select";
import { ApiError } from "@/lib/api/client";
import {
  type AccountOut,
  type CategoryTreeOut,
  type TransactionOut,
  updateTransaction,
} from "@/lib/api/ledger";

interface LedgerTxEditDialogProps {
  transaction: TransactionOut | null;
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  onClose: () => void;
  onUpdated: () => void;
}

function toLocalDateTime(isoStr: string): string {
  const d = new Date(isoStr);
  if (Number.isNaN(d.getTime())) return isoStr.slice(0, 16);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(
    d.getHours(),
  )}:${pad(d.getMinutes())}`;
}

export function LedgerTxEditDialog({
  transaction,
  accounts,
  categories,
  onClose,
  onUpdated,
}: LedgerTxEditDialogProps) {
  const activeAccounts = useMemo(() => accounts.filter((a) => !a.is_archived), [accounts]);
  const [txType, setTxType] = useState<"expense" | "income" | "transfer">("expense");
  const [amount, setAmount] = useState("");
  const [accountId, setAccountId] = useState("");
  const [toAccountId, setToAccountId] = useState("");
  const [categoryId, setCategoryId] = useState("");
  const [occurredAt, setOccurredAt] = useState("");
  const [note, setNote] = useState("");
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!transaction) return;
    const t = transaction.tx_type === "income" || transaction.tx_type === "transfer"
      ? transaction.tx_type
      : "expense";
    setTxType(t);
    setAmount(transaction.amount);
    setAccountId(transaction.account_id);
    setToAccountId(transaction.to_account_id ?? "");
    setCategoryId(transaction.category_id ?? "");
    setOccurredAt(toLocalDateTime(transaction.occurred_at));
    setNote(transaction.note ?? "");
  }, [transaction]);

  const categoryOptions = useMemo<UiSelectOption[]>(() => {
    const flow = txType === "income" ? "income" : "expense";
    const opts: UiSelectOption[] = [{ value: "", label: "未分类" }];
    for (const p of categories) {
      if (p.flow_type !== flow) continue;
      opts.push({ value: p.id, label: p.name, group: p.name });
      for (const ch of p.children ?? []) {
        opts.push({ value: ch.id, label: `${p.name} / ${ch.name}`, group: p.name });
      }
    }
    return opts;
  }, [categories, txType]);

  const accountOptions = useMemo<UiSelectOption[]>(
    () => activeAccounts.map((a) => ({ value: a.id, label: `${a.name} (${a.currency})` })),
    [activeAccounts],
  );

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (!transaction) return;
    if (!amount || Number(amount) <= 0) {
      toast.error("请输入大于 0 的有效金额");
      return;
    }
    if (txType === "transfer" && (!toAccountId || toAccountId === accountId)) {
      toast.error("转账请选择不同的转入账户");
      return;
    }
    setSaving(true);
    try {
      await updateTransaction(transaction.id, {
        tx_type: txType,
        account_id: accountId,
        to_account_id: txType === "transfer" ? toAccountId : null,
        category_id: txType !== "transfer" ? categoryId || null : null,
        amount: amount.trim(),
        occurred_at: new Date(occurredAt).toISOString(),
        note: note.trim() || null,
      });
      toast.success("流水已更新并重新校准账户余额");
      onUpdated();
      onClose();
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "修改流水失败");
    } finally {
      setSaving(false);
    }
  }

  return (
    <Dialog open={Boolean(transaction)} onOpenChange={(next) => !next && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle>编辑记账流水</DialogTitle>
          <DialogDescription>保存后将自动调整对应账户的可用余额</DialogDescription>
        </DialogHeader>

        <form onSubmit={handleSubmit} className="space-y-3">
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">类型</label>
              <UiSelect
                ariaLabel="流水类型"
                value={txType}
                onValueChange={(v) => setTxType(v as "expense" | "income" | "transfer")}
                options={[
                  { value: "expense", label: "支出" },
                  { value: "income", label: "收入" },
                  { value: "transfer", label: "转账" },
                ]}
              />
            </div>
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">金额</label>
              <input
                type="text"
                inputMode="decimal"
                value={amount}
                onChange={(e) => setAmount(e.target.value)}
                className="ol-input h-9 w-full px-3 text-sm font-bold tabular-nums"
              />
            </div>
          </div>

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">
                {txType === "transfer" ? "转出账户" : "账户"}
              </label>
              <UiSelect
                ariaLabel="所属账户"
                value={accountId}
                onValueChange={setAccountId}
                options={accountOptions}
              />
            </div>
            {txType === "transfer" ? (
              <div>
                <label className="mb-1 block text-xs text-muted-foreground">转入账户</label>
                <UiSelect
                  ariaLabel="转入账户"
                  value={toAccountId}
                  onValueChange={setToAccountId}
                  options={accountOptions}
                />
              </div>
            ) : (
              <div>
                <label className="mb-1 block text-xs text-muted-foreground">分类</label>
                <UiSelect
                  ariaLabel="所属分类"
                  value={categoryId}
                  onValueChange={setCategoryId}
                  options={categoryOptions}
                />
              </div>
            )}
          </div>

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">时间</label>
              <DateTimePicker value={occurredAt} onChange={setOccurredAt} ariaLabel="发生时间" />
            </div>
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">备注</label>
              <input
                type="text"
                value={note}
                onChange={(e) => setNote(e.target.value)}
                placeholder="备注说明"
                className="ol-input h-9 w-full px-3 text-xs"
              />
            </div>
          </div>

          <DialogFooter>
            <button type="button" onClick={onClose} className="ol-tool-btn">
              取消
            </button>
            <button type="submit" disabled={saving} className="ol-tool-btn-primary">
              <Check className="h-3.5 w-3.5" aria-hidden="true" />
              <span>{saving ? "保存中..." : "保存修改"}</span>
            </button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}

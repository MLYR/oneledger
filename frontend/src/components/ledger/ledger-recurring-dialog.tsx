"use client";

import { useEffect, useMemo, useState } from "react";
import { Check } from "lucide-react";
import { toast } from "sonner";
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
  type RecurringRuleOut,
  createRecurringRule,
  updateRecurringRule,
} from "@/lib/api/ledger";

export const CRON_PRESETS = [
  { label: "每月1日", cron: "0 9 1 * *" },
  { label: "每月15日", cron: "0 9 15 * *" },
  { label: "每周一", cron: "0 9 * * 1" },
  { label: "每天", cron: "0 9 * * *" },
];

const DOW_LABELS: Record<string, string> = {
  "0": "周日",
  "1": "周一",
  "2": "周二",
  "3": "周三",
  "4": "周四",
  "5": "周五",
  "6": "周六",
  "7": "周日",
  sun: "周日",
  mon: "周一",
  tue: "周二",
  wed: "周三",
  thu: "周四",
  fri: "周五",
  sat: "周六",
};

export function describeCron(expr: string): string {
  const parts = expr.trim().split(/\s+/);
  if (parts.length !== 5) return expr;
  const [min, hr, dom, , dow] = parts;
  const timeStr = `${hr.padStart(2, "0")}:${min.padStart(2, "0")}`;
  if (dom !== "*" && dow === "*") return `每月 ${dom} 日 ${timeStr}`;
  if (dom === "*" && dow !== "*") {
    const dLabel = DOW_LABELS[dow.toLowerCase()];
    return dLabel ? `每${dLabel} ${timeStr}` : expr;
  }
  if (dom === "*" && dow === "*") return `每日 ${timeStr}`;
  return expr;
}

interface LedgerRecurringDialogProps {
  open: boolean;
  editingRule: RecurringRuleOut | null;
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  onClose: () => void;
  onSaved: () => void;
}

export function LedgerRecurringDialog({
  open,
  editingRule,
  accounts,
  categories,
  onClose,
  onSaved,
}: LedgerRecurringDialogProps) {
  const activeAccounts = useMemo(() => accounts.filter((a) => !a.is_archived), [accounts]);
  const [name, setName] = useState("");
  const [txType, setTxType] = useState<"expense" | "income" | "transfer">("expense");
  const [accountId, setAccountId] = useState("");
  const [toAccountId, setToAccountId] = useState("");
  const [categoryId, setCategoryId] = useState("");
  const [amount, setAmount] = useState("");
  const [cronExpr, setCronExpr] = useState("0 9 1 * *");
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!open) return;
    if (editingRule) {
      setName(editingRule.name);
      const nextType = (editingRule.tx_type as "expense" | "income" | "transfer") ?? "expense";
      setTxType(nextType);
      setAccountId(editingRule.account_id);
      setToAccountId(
        editingRule.to_account_id ??
          activeAccounts.find((a) => a.id !== editingRule.account_id)?.id ??
          "",
      );
      setCategoryId(editingRule.category_id ?? "");
      setAmount(editingRule.amount);
      setCronExpr(editingRule.cron_expr);
    } else {
      setName("");
      setTxType("expense");
      setAccountId(activeAccounts[0]?.id ?? "");
      setToAccountId(activeAccounts[1]?.id ?? "");
      setCategoryId("");
      setAmount("");
      setCronExpr("0 9 1 * *");
    }
  }, [open, editingRule, activeAccounts]);

  const accountOptions = useMemo<UiSelectOption[]>(() => {
    const list = [...activeAccounts];
    const existingIds = new Set(list.map((a) => a.id));
    for (const id of [editingRule?.account_id, editingRule?.to_account_id]) {
      if (!id || existingIds.has(id)) continue;
      const archived = accounts.find((a) => a.id === id);
      if (archived) {
        list.push(archived);
        existingIds.add(archived.id);
      }
    }
    return list.map((a) => ({
      value: a.id,
      label: a.is_archived ? `${a.name} (${a.currency} · 已归档)` : `${a.name} (${a.currency})`,
    }));
  }, [accounts, activeAccounts, editingRule]);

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

  function handleTxTypeChange(next: "expense" | "income" | "transfer") {
    setTxType(next);
    if (next === "transfer") {
      setCategoryId("");
      if (!toAccountId || toAccountId === accountId) {
        setToAccountId(activeAccounts.find((a) => a.id !== accountId)?.id ?? "");
      }
    } else if (next !== txType) {
      setCategoryId("");
    }
  }

  async function handleSave(e: React.FormEvent) {
    e.preventDefault();
    if (!name.trim()) {
      toast.error("请输入规则名称，如房租或会员订阅");
      return;
    }
    if (!amount.trim() || Number(amount) <= 0) {
      toast.error("请输入大于 0 的金额");
      return;
    }
    if (!accountId) {
      toast.error("请先创建并选择入账账户");
      return;
    }
    if (txType === "transfer" && (!toAccountId || toAccountId === accountId)) {
      toast.error("转账规则请选择不同的转入账户");
      return;
    }
    const acc = accounts.find((a) => a.id === accountId);
    setSaving(true);
    try {
      if (editingRule) {
        await updateRecurringRule(editingRule.id, {
          name: name.trim(),
          tx_type: txType,
          account_id: accountId,
          to_account_id: txType === "transfer" ? toAccountId || null : null,
          category_id: txType !== "transfer" ? categoryId || null : null,
          amount: amount.trim(),
          currency: acc?.currency ?? editingRule.currency ?? "CNY",
          cron_expr: cronExpr.trim(),
        });
        toast.success(`已更新周期规则「${name.trim()}」`);
      } else {
        await createRecurringRule({
          name: name.trim(),
          tx_type: txType,
          account_id: accountId,
          to_account_id: txType === "transfer" ? toAccountId || null : null,
          category_id: txType !== "transfer" ? categoryId || null : null,
          amount: amount.trim(),
          currency: acc?.currency ?? "CNY",
          cron_expr: cronExpr.trim(),
          is_active: true,
        });
        toast.success(`已创建周期规则「${name.trim()}」`);
      }
      onClose();
      onSaved();
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "保存周期规则失败");
    } finally {
      setSaving(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle>{editingRule ? "编辑周期账单" : "新增周期账单"}</DialogTitle>
          <DialogDescription>按预设或标准 5 段 Cron 表达式自动定期生成流水</DialogDescription>
        </DialogHeader>

        <form onSubmit={handleSave} className="space-y-3">
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">规则名称</label>
              <input
                type="text"
                required
                value={name}
                onChange={(e) => setName(e.target.value)}
                placeholder="如 房租 / iCloud 订阅"
                className="ol-input h-9 w-full px-3 text-xs"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">金额</label>
              <input
                type="text"
                inputMode="decimal"
                required
                value={amount}
                onChange={(e) => setAmount(e.target.value)}
                placeholder="0.00"
                className="ol-input h-9 w-full px-3 text-sm font-bold tabular-nums"
              />
            </div>
          </div>

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">类型</label>
              <UiSelect
                ariaLabel="周期流水类型"
                value={txType}
                onValueChange={(v) => handleTxTypeChange(v as "expense" | "income" | "transfer")}
                options={[
                  { value: "expense", label: "支出" },
                  { value: "income", label: "收入" },
                  { value: "transfer", label: "转账" },
                ]}
              />
            </div>
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">账户</label>
              <UiSelect
                ariaLabel="周期入账账户"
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

          <div className="space-y-2">
            <label className="block text-xs text-muted-foreground">执行周期 (Cron)</label>
            <div className="flex flex-wrap gap-1.5">
              {CRON_PRESETS.map((p) => (
                <button
                  key={p.cron}
                  type="button"
                  onClick={() => setCronExpr(p.cron)}
                  className={`rounded-full border px-2.5 py-1 text-[11px] transition-colors ${
                    cronExpr === p.cron
                      ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                      : "border-border bg-surface-subtle text-muted-foreground hover:text-foreground"
                  }`}
                >
                  {p.label}
                </button>
              ))}
            </div>
            <input
              type="text"
              value={cronExpr}
              onChange={(e) => setCronExpr(e.target.value)}
              placeholder="0 9 1 * *"
              className="ol-input h-9 w-full px-3 font-mono text-xs tabular-nums"
            />
            <p className="text-[11px] text-muted-foreground">预览：{describeCron(cronExpr)}</p>
          </div>

          <DialogFooter>
            <button type="button" onClick={onClose} className="ol-tool-btn">
              取消
            </button>
            <button type="submit" disabled={saving} className="ol-tool-btn-primary">
              <Check className="h-3.5 w-3.5" aria-hidden="true" />
              <span>{saving ? "保存中..." : "保存规则"}</span>
            </button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}

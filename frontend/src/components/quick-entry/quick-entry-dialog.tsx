"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { ArrowLeftRight, Check } from "lucide-react";
import { toast } from "sonner";
import { QuickInvestmentForm } from "@/components/quick-entry/quick-investment-form";
import { DateTimePicker } from "@/components/ui/date-picker";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { UiSelect, type UiSelectOption } from "@/components/ui/ui-select";
import { ApiError } from "@/lib/api/client";
import {
  type AccountOut,
  type CategoryTreeOut,
  type TransactionOut,
  createTransaction,
  generateIdempotencyKey,
} from "@/lib/api/ledger";

const LAST_PREF_KEY = "oneledger_quick_entry_last";

interface QuickEntryDialogProps {
  open: boolean;
  onClose: () => void;
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  onCreated: (tx?: TransactionOut) => void;
  defaultMode?: "ledger" | "investment";
  prefillCategoryId?: string | null;
}

type TxType = "expense" | "income" | "transfer";

function toLocalInputValue(date = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(
    date.getHours(),
  )}:${pad(date.getMinutes())}`;
}

export function QuickEntryDialog({
  open,
  onClose,
  accounts,
  categories,
  onCreated,
  defaultMode = "ledger",
  prefillCategoryId = null,
}: QuickEntryDialogProps) {
  const activeAccounts = useMemo(() => accounts.filter((a) => !a.is_archived), [accounts]);
  const [entryMode, setEntryMode] = useState<"ledger" | "investment">(defaultMode);
  const [txType, setTxType] = useState<TxType>("expense");
  const [amount, setAmount] = useState("");
  const [accountId, setAccountId] = useState("");
  const [toAccountId, setToAccountId] = useState("");
  const [categoryId, setCategoryId] = useState("");
  const [occurredAt, setOccurredAt] = useState(() => toLocalInputValue());
  const [note, setNote] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const amountRef = useRef<HTMLInputElement | null>(null);
  const wasOpenRef = useRef(false);
  const activeAccountsRef = useRef(activeAccounts);
  activeAccountsRef.current = activeAccounts;

  const categoryOptions = useMemo<UiSelectOption[]>(() => {
    const flow = txType === "income" ? "income" : "expense";
    const opts: UiSelectOption[] = [{ value: "", label: "未分类" }];
    for (const parent of categories) {
      if (parent.flow_type !== flow) continue;
      opts.push({ value: parent.id, label: parent.name, group: parent.name });
      for (const child of parent.children ?? []) {
        opts.push({
          value: child.id,
          label: `${parent.name} / ${child.name}`,
          group: parent.name,
        });
      }
    }
    return opts;
  }, [categories, txType]);

  const accountOptions = useMemo<UiSelectOption[]>(
    () => activeAccounts.map((a) => ({ value: a.id, label: `${a.name} (${a.currency})` })),
    [activeAccounts],
  );

  // Sync open -> init state & remembered preferences
  useEffect(() => {
    const justOpened = open && !wasOpenRef.current;
    wasOpenRef.current = open;
    if (!justOpened) return;

    const currentAccounts = activeAccountsRef.current;
    setEntryMode(defaultMode);
    setError(null);
    setAmount("");
    setNote("");
    setOccurredAt(toLocalInputValue());

    if (prefillCategoryId) {
      const match = categories.find(
        (p) =>
          p.id === prefillCategoryId ||
          (p.children ?? []).some((c) => c.id === prefillCategoryId),
      );
      if (match?.flow_type === "income") {
        setTxType("income");
      } else {
        setTxType("expense");
      }
      setCategoryId(prefillCategoryId);
    } else {
      try {
        const saved = JSON.parse(localStorage.getItem(LAST_PREF_KEY) || "{}") as Record<
          string,
          string
        >;
        if (saved.categoryId) setCategoryId(saved.categoryId);
      } catch {
        // ignore
      }
    }

    try {
      const saved = JSON.parse(localStorage.getItem(LAST_PREF_KEY) || "{}") as Record<
        string,
        string
      >;
      if (saved.accountId && currentAccounts.some((a) => a.id === saved.accountId)) {
        setAccountId(saved.accountId);
      } else if (currentAccounts[0]) {
        setAccountId(currentAccounts[0].id);
      }
    } catch {
      if (currentAccounts[0]) setAccountId(currentAccounts[0].id);
    }

    if (currentAccounts.length > 1) {
      setToAccountId(currentAccounts[1].id);
    }

    if (defaultMode === "ledger") {
      const timer = window.setTimeout(() => amountRef.current?.focus(), 60);
      return () => window.clearTimeout(timer);
    }
  }, [open, defaultMode, prefillCategoryId, categories]);

  const sanitizeAmount = (val: string) => {
    const cleaned = val.replace(/[^\d.]/g, "");
    const parts = cleaned.split(".");
    if (parts.length > 2) return `${parts[0]}.${parts.slice(1).join("")}`;
    if (parts[1] && parts[1].length > 2) return `${parts[0]}.${parts[1].slice(0, 2)}`;
    return cleaned;
  };

  async function handleLedgerSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    if (!amount || !/^\d+(\.\d{1,2})?$/.test(amount) || /^0+(\.0+)?$/.test(amount)) {
      setError("请输入大于 0 的有效金额（最多两位小数）");
      return;
    }
    if (!accountId) {
      setError("请先选择一个账户");
      return;
    }
    if (txType === "transfer" && (!toAccountId || toAccountId === accountId)) {
      setError("转账请选择不同的转入账户");
      return;
    }

    setSubmitting(true);
    try {
      const selectedAcc = activeAccounts.find((a) => a.id === accountId);
      const tx = await createTransaction(
        {
          tx_type: txType,
          account_id: accountId,
          to_account_id: txType === "transfer" ? toAccountId : null,
          category_id: txType !== "transfer" && categoryId ? categoryId : null,
          amount,
          currency: selectedAcc?.currency ?? "CNY",
          occurred_at: new Date(occurredAt).toISOString(),
          note: note.trim() || null,
          tags: [],
          source: "manual",
        },
        generateIdempotencyKey(),
      );
      try {
        localStorage.setItem(
          LAST_PREF_KEY,
          JSON.stringify({ accountId, categoryId: txType !== "transfer" ? categoryId : "" }),
        );
      } catch {
        // ignore storage quota
      }
      toast.success(
        `${txType === "income" ? "收入" : txType === "transfer" ? "转账" : "支出"}已入账：${amount} ${
          selectedAcc?.currency ?? "CNY"
        }`,
      );
      onCreated(tx);
      onClose();
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "记账失败，请稍后重试");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle>极速记一笔</DialogTitle>
          <DialogDescription>快捷键 ⌘J 任意页面呼出，支持日常收支记账与投资持仓录入</DialogDescription>
        </DialogHeader>

        <div className="mt-1">
          <SegmentedControl
            ariaLabel="切换记一笔模式"
            value={entryMode}
            onChange={setEntryMode}
            options={[
              { value: "ledger", label: "日常记账" },
              { value: "investment", label: "投资持仓" },
            ]}
            className="w-full"
          />
        </div>

        {entryMode === "investment" ? (
          <QuickInvestmentForm
            activeAccounts={activeAccounts}
            onClose={onClose}
            onCreated={() => onCreated()}
          />
        ) : (
          <>
            <div className="grid grid-cols-3 gap-1.5">
              {(
                [
                  ["expense", "支出"],
                  ["income", "收入"],
                  ["transfer", "转账"],
                ] as const
              ).map(([val, label]) => (
                <button
                  key={val}
                  type="button"
                  onClick={() => setTxType(val)}
                  className={`rounded-[var(--radius-sm)] border px-3 py-1.5 text-xs font-medium transition-colors ${
                    txType === val
                      ? "border-primary bg-primary text-primary-foreground"
                      : "border-border bg-surface-subtle text-foreground hover:border-accent-border"
                  }`}
                >
                  {label}
                </button>
              ))}
            </div>

            <form onSubmit={handleLedgerSubmit} className="space-y-3">
              <div>
                <label className="mb-1 block text-xs text-muted-foreground">金额</label>
                <input
                  ref={amountRef}
                  type="text"
                  inputMode="decimal"
                  placeholder="0.00"
                  value={amount}
                  onChange={(e) => setAmount(sanitizeAmount(e.target.value))}
                  className="ol-input w-full px-3 py-2 text-2xl font-bold tabular-nums"
                />
              </div>

              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <div>
                  <label className="mb-1 block text-xs text-muted-foreground">
                    {txType === "transfer" ? "转出账户" : "账户"}
                  </label>
                  <UiSelect
                    ariaLabel={txType === "transfer" ? "转出账户" : "消费账户"}
                    value={accountId}
                    onValueChange={setAccountId}
                    options={accountOptions}
                  />
                </div>

                {txType === "transfer" ? (
                  <div>
                    <label className="mb-1 flex items-center gap-1 text-xs text-muted-foreground">
                      <ArrowLeftRight className="h-3 w-3" aria-hidden="true" />
                      转入账户
                    </label>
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
                      ariaLabel="消费分类"
                      value={categoryId}
                      onValueChange={setCategoryId}
                      options={categoryOptions}
                    />
                  </div>
                )}
              </div>

              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <div>
                  <label className="mb-1 block text-xs text-muted-foreground">备注</label>
                  <input
                    type="text"
                    placeholder="例如：瑞幸拿铁 / 地铁"
                    value={note}
                    onChange={(e) => setNote(e.target.value)}
                    className="ol-input h-9 w-full px-3 text-xs"
                  />
                </div>
                <div>
                  <label className="mb-1 block text-xs text-muted-foreground">时间</label>
                  <DateTimePicker value={occurredAt} onChange={setOccurredAt} ariaLabel="发生时间" />
                </div>
              </div>

              {error ? (
                <p className="ol-danger-box px-3 py-2 text-xs font-medium" role="alert">
                  {error}
                </p>
              ) : null}

              <div className="flex items-center justify-end gap-2 pt-1">
                <button type="button" onClick={onClose} className="ol-tool-btn">
                  取消
                </button>
                <button
                  type="submit"
                  disabled={submitting || activeAccounts.length === 0}
                  className="ol-tool-btn-primary"
                >
                  <Check className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>{submitting ? "入账中..." : "立即入账"}</span>
                </button>
              </div>
            </form>
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}

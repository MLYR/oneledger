"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { ArrowLeftRight, Check, X } from "lucide-react";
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
  onCreated: (tx: TransactionOut) => void;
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
}: QuickEntryDialogProps) {
  const activeAccounts = useMemo(() => accounts.filter((a) => !a.is_archived), [accounts]);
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

  const flatCategories = useMemo(() => {
    const flow = txType === "income" ? "income" : "expense";
    const list: { id: string; label: string }[] = [];
    for (const parent of categories) {
      if (parent.flow_type !== flow) continue;
      list.push({ id: parent.id, label: parent.name });
      for (const child of parent.children ?? []) {
        list.push({ id: child.id, label: `${parent.name} / ${child.name}` });
      }
    }
    return list;
  }, [categories, txType]);

  // Load remembered account/category only when dialog transitions from closed -> open
  useEffect(() => {
    const justOpened = open && !wasOpenRef.current;
    wasOpenRef.current = open;
    if (!justOpened) return;

    const currentAccounts = activeAccountsRef.current;
    setError(null);
    setAmount("");
    setNote("");
    setOccurredAt(toLocalInputValue());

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
      if (saved.categoryId) {
        setCategoryId(saved.categoryId);
      }
    } catch {
      if (currentAccounts[0]) setAccountId(currentAccounts[0].id);
    }

    if (currentAccounts.length > 1) {
      setToAccountId(currentAccounts[1].id);
    }

    const timer = window.setTimeout(() => amountRef.current?.focus(), 40);
    return () => window.clearTimeout(timer);
  }, [open]);

  // Close on Escape
  useEffect(() => {
    if (!open) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, onClose]);

  if (!open) return null;

  const sanitizeAmount = (val: string) => {
    const cleaned = val.replace(/[^\d.]/g, "");
    const parts = cleaned.split(".");
    if (parts.length > 2) return `${parts[0]}.${parts.slice(1).join("")}`;
    if (parts[1] && parts[1].length > 2) return `${parts[0]}.${parts[1].slice(0, 2)}`;
    return cleaned;
  };

  async function handleSubmit(e: React.FormEvent) {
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
        // ignore storage quota errors
      }
      onCreated(tx);
      onClose();
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "记账失败，请稍后重试");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div
      className="ol-overlay-backdrop fixed inset-0 z-50 flex items-end justify-center p-3 sm:items-center"
      role="dialog"
      aria-modal="true"
      aria-label="3 秒极速记账"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        className="w-full max-w-md border border-border bg-surface p-5 text-foreground"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
      >
        <div className="flex items-center justify-between gap-2">
          <div>
            <h2 className="text-base font-semibold">3 秒极速记账</h2>
            <p className="text-xs text-muted-foreground">快捷键 N / Cmd+J 呼出，Enter 直接入账</p>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭极速记账弹窗"
            className="border border-border bg-background p-1.5 text-muted-foreground hover:text-foreground"
            style={{ borderRadius: "var(--radius)" }}
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="mt-4 grid grid-cols-3 gap-1.5">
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
              className={`border px-3 py-1.5 text-sm font-medium transition-colors ${
                txType === val
                  ? "border-primary bg-primary text-primary-foreground"
                  : "border-border bg-background text-foreground hover:border-primary"
              }`}
              style={{ borderRadius: "var(--radius)" }}
            >
              {label}
            </button>
          ))}
        </div>

        <form onSubmit={handleSubmit} className="mt-4 space-y-3">
          <div>
            <label className="mb-1 block text-xs text-muted-foreground">金额</label>
            <input
              ref={amountRef}
              type="text"
              inputMode="decimal"
              placeholder="0.00"
              value={amount}
              onChange={(e) => setAmount(sanitizeAmount(e.target.value))}
              className="tabular-nums w-full border border-border bg-background px-3 py-2.5 text-2xl font-semibold text-foreground outline-none focus:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            />
          </div>

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">
                {txType === "transfer" ? "转出账户" : "账户"}
              </label>
              <select
                value={accountId}
                onChange={(e) => setAccountId(e.target.value)}
                className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              >
                {activeAccounts.map((acc) => (
                  <option key={acc.id} value={acc.id}>
                    {acc.name} ({acc.currency})
                  </option>
                ))}
              </select>
            </div>

            {txType === "transfer" ? (
              <div>
                <label className="mb-1 flex items-center gap-1 text-xs text-muted-foreground">
                  <ArrowLeftRight className="h-3 w-3" />
                  转入账户
                </label>
                <select
                  value={toAccountId}
                  onChange={(e) => setToAccountId(e.target.value)}
                  className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                  style={{ borderRadius: "var(--radius)" }}
                >
                  {activeAccounts.map((acc) => (
                    <option key={acc.id} value={acc.id}>
                      {acc.name} ({acc.currency})
                    </option>
                  ))}
                </select>
              </div>
            ) : (
              <div>
                <label className="mb-1 block text-xs text-muted-foreground">分类</label>
                <select
                  value={categoryId}
                  onChange={(e) => setCategoryId(e.target.value)}
                  className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                  style={{ borderRadius: "var(--radius)" }}
                >
                  <option value="">未分类</option>
                  {flatCategories.map((cat) => (
                    <option key={cat.id} value={cat.id}>
                      {cat.label}
                    </option>
                  ))}
                </select>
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
                className="w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
            <div>
              <label className="mb-1 block text-xs text-muted-foreground">时间</label>
              <input
                type="datetime-local"
                value={occurredAt}
                onChange={(e) => setOccurredAt(e.target.value)}
                className="tabular-nums w-full border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:border-primary"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
          </div>

          {error && (
            <p className="ol-danger-box px-3 py-2 text-xs font-medium" role="alert">
              {error}
            </p>
          )}

          <div className="flex items-center justify-end gap-2 pt-2">
            <button
              type="button"
              onClick={onClose}
              className="border border-border bg-background px-3.5 py-2 text-sm text-foreground hover:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              取消
            </button>
            <button
              type="submit"
              disabled={submitting || activeAccounts.length === 0}
              className="inline-flex items-center gap-1.5 bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
              style={{ borderRadius: "var(--radius)" }}
            >
              <Check className="h-4 w-4" />
              {submitting ? "入账中..." : "立即入账"}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

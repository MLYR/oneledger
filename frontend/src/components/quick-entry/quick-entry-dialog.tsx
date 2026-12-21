"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { ArrowLeftRight, Check } from "lucide-react";
import { toast } from "sonner";
import { QuickInvestmentForm } from "@/components/quick-entry/quick-investment-form";
import { CategoryCascader } from "@/components/ui/category-cascader";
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

const CURRENCY_SYMBOLS: Record<string, string> = {
  CNY: "¥",
  USD: "$",
  HKD: "HK$",
  EUR: "€",
  GBP: "£",
  JPY: "¥",
};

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
        if (saved.categoryId) {
          const match = categories.find(
            (p) =>
              p.id === saved.categoryId ||
              (p.children ?? []).some((c) => c.id === saved.categoryId),
          );
          if (match && match.flow_type === (txType === "income" ? "income" : "expense")) {
            setCategoryId(saved.categoryId);
          } else {
            setCategoryId("");
          }
        }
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
  }, [open, defaultMode, prefillCategoryId, categories, txType]);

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

  const selectedAcc = activeAccounts.find((a) => a.id === accountId);
  const selectedCurrency = selectedAcc?.currency ?? "CNY";
  const currencySymbol = CURRENCY_SYMBOLS[selectedCurrency] ?? selectedCurrency;

  function handleTxTypeChange(val: TxType) {
    if (val !== txType) {
      if (val === "transfer") {
        setCategoryId("");
      } else {
        const match = categories.find(
          (p) =>
            p.id === categoryId ||
            (p.children ?? []).some((c) => c.id === categoryId),
        );
        if (match && match.flow_type !== val) {
          setCategoryId("");
        }
      }
    }
    setTxType(val);
  }

  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent className="max-w-[468px] p-5 sm:p-6">
        <DialogHeader className="flex-row flex-wrap items-center justify-between gap-2 space-y-0 pr-9">
          <DialogTitle className="flex items-center gap-2">
            <span>极速记一笔</span>
            <kbd className="ol-badge px-1.5 py-0.5 font-mono text-[10px]">⌘J</kbd>
          </DialogTitle>
          <SegmentedControl
            ariaLabel="切换记一笔模式"
            value={entryMode}
            onChange={setEntryMode}
            options={[
              { value: "ledger", label: "日常记账" },
              { value: "investment", label: "投资持仓" },
            ]}
          />
          <DialogDescription className="sr-only">
            快捷键 ⌘J 任意页面呼出，支持日常收支记账与投资持仓录入
          </DialogDescription>
        </DialogHeader>

        {entryMode === "investment" ? (
          <div className="mt-4">
            <QuickInvestmentForm
              activeAccounts={activeAccounts}
              onClose={onClose}
              onCreated={() => onCreated()}
            />
          </div>
        ) : (
          <form onSubmit={handleLedgerSubmit} className="mt-4 space-y-4">
            {/* Zone 1: Focal Flow & Amount Stage */}
            <div className="space-y-3 rounded-[var(--radius)] border border-border-strong bg-surface-subtle/60 p-3.5">
              <SegmentedControl
                fullWidth
                ariaLabel="选择交易类型"
                value={txType}
                onChange={handleTxTypeChange}
                options={[
                  { value: "expense", label: "支出" },
                  { value: "income", label: "收入" },
                  { value: "transfer", label: "转账" },
                ]}
              />

              <div
                onClick={() => amountRef.current?.focus()}
                className="ol-input flex cursor-text items-center gap-2 px-3.5 py-2.5 focus-within:border-primary focus-within:shadow-[var(--input-focus-ring)]"
              >
                <span
                  className={`inline-flex shrink-0 items-center gap-1 text-lg font-semibold select-none tabular-nums ${
                    txType === "income"
                      ? "text-income"
                      : txType === "transfer"
                        ? "text-accent-ink"
                        : "text-foreground"
                  }`}
                  aria-hidden="true"
                >
                  {txType === "income" ? (
                    "+"
                  ) : txType === "transfer" ? (
                    <ArrowLeftRight className="h-4 w-4" />
                  ) : (
                    "−"
                  )}
                  <span>{currencySymbol}</span>
                </span>
                <input
                  id="quick-entry-amount"
                  ref={amountRef}
                  type="text"
                  inputMode="decimal"
                  aria-label="金额"
                  placeholder="0.00"
                  value={amount}
                  onChange={(e) => setAmount(sanitizeAmount(e.target.value))}
                  className={`min-w-0 flex-1 bg-transparent text-[28px] leading-none font-bold tracking-[-0.02em] outline-none placeholder:text-muted-foreground/55 tabular-nums ${
                    txType === "income" ? "text-income" : "text-foreground"
                  }`}
                />
                <span className="shrink-0 font-mono text-[11px] font-medium text-muted-foreground">
                  {selectedCurrency}
                </span>
              </div>
            </div>

            {/* Zone 2: Core Classification */}
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div className="space-y-1.5">
                <label className="block text-xs font-medium text-muted-foreground">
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
                <div className="space-y-1.5">
                  <label className="block text-xs font-medium text-muted-foreground">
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
                <div className="space-y-1.5">
                  <label className="block text-xs font-medium text-muted-foreground">分类</label>
                  <CategoryCascader
                    ariaLabel="消费分类"
                    value={categoryId}
                    onValueChange={setCategoryId}
                    categories={categories}
                    flowType={txType === "income" ? "income" : "expense"}
                    align="end"
                  />
                </div>
              )}
            </div>

            {/* Zone 3: Full-width Note */}
            <div className="space-y-1.5">
              <label
                htmlFor="quick-entry-note"
                className="block text-xs font-medium text-muted-foreground"
              >
                备注
              </label>
              <input
                id="quick-entry-note"
                type="text"
                placeholder="添加备注（例如：瑞幸拿铁 / 地铁）"
                value={note}
                onChange={(e) => setNote(e.target.value)}
                className="ol-input h-9 w-full px-3 text-xs"
              />
            </div>

            {error ? (
              <p className="ol-danger-box px-3 py-2 text-xs font-medium" role="alert">
                {error}
              </p>
            ) : null}

            {/* Zone 4: Utility & Action Footer */}
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-border pt-3.5">
              <DateTimePicker
                value={occurredAt}
                onChange={setOccurredAt}
                ariaLabel="发生时间"
                compact
                align="start"
              />
              <div className="ml-auto flex items-center gap-2">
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
            </div>
          </form>
        )}
      </DialogContent>
    </Dialog>
  );
}

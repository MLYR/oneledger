"use client";
// 全局极速记一笔弹窗（⌘J）：支持日常记账与投资持仓双模式切换，兼顾预设回填与记忆上次账户分类。

import { useEffect, useMemo, useRef, useState } from "react";
import { ArrowLeftRight, Check } from "lucide-react";
import { toast } from "sonner";
import type { OpenQuickEntryDetail } from "@/components/layout/app-shell";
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
import { TagInput } from "@/components/ui/tag-input";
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
const CURRENCY_SYMBOLS: Record<string, string> = {
  CNY: "¥", USD: "$", HKD: "HK$", EUR: "€", GBP: "£", JPY: "¥",
};
type TxType = "expense" | "income" | "transfer";

interface QuickEntryDialogProps {
  open: boolean;
  onClose: () => void;
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  onCreated: (tx?: TransactionOut) => void;
  defaultMode?: "ledger" | "investment";
  prefill?: OpenQuickEntryDetail | null;
}

function toLocalInputValue(date = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

function sanitizeAmount(val: string): string {
  const cleaned = val.replace(/[^\d.]/g, "");
  const parts = cleaned.split(".");
  if (parts.length > 2) return `${parts[0]}.${parts.slice(1).join("")}`;
  if (parts[1] && parts[1].length > 2) return `${parts[0]}.${parts[1].slice(0, 2)}`;
  return cleaned;
}

export function QuickEntryDialog({
  open,
  onClose,
  accounts,
  categories,
  onCreated,
  defaultMode = "ledger",
  prefill = null,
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
  const [tags, setTags] = useState<string[]>([]);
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

  // 仅在 open 从 false -> true 的上升沿重置表单，防止异步刷新账户列表时覆盖用户已输入草稿
  useEffect(() => {
    const justOpened = open && !wasOpenRef.current;
    wasOpenRef.current = open;
    if (!justOpened) return;

    const currentAccounts = activeAccountsRef.current;
    let saved: Record<string, string> = {};
    try {
      saved = JSON.parse(localStorage.getItem(LAST_PREF_KEY) || "{}") as Record<string, string>;
    } catch {
      saved = {};
    }

    const nextMode = prefill?.mode ?? defaultMode;
    setEntryMode(nextMode);
    setError(null);
    setAmount(prefill?.amount ? sanitizeAmount(prefill.amount) : "");
    setNote(prefill?.note ?? "");
    setTags(
      prefill?.tags
        ? Array.from(new Set(prefill.tags.filter((t) => t && t !== "transfer")))
        : [],
    );
    setOccurredAt(toLocalInputValue());

    let nextType: TxType = prefill?.txType ?? "expense";
    if (!prefill?.txType && prefill?.categoryId) {
      const catMatch = categories.find(
        (p) => p.id === prefill.categoryId || (p.children ?? []).some((c) => c.id === prefill.categoryId),
      );
      if (catMatch?.flow_type === "income") nextType = "income";
    }
    setTxType(nextType);

    if (nextType === "transfer") {
      setCategoryId("");
    } else if (prefill?.categoryId) {
      setCategoryId(prefill.categoryId);
    } else if (prefill) {
      setCategoryId("");
    } else if (saved.categoryId) {
      const match = categories.find(
        (p) => p.id === saved.categoryId || (p.children ?? []).some((c) => c.id === saved.categoryId),
      );
      setCategoryId(match && match.flow_type === nextType ? saved.categoryId : "");
    } else {
      setCategoryId("");
    }

    const preferredAccId =
      prefill?.accountId && currentAccounts.some((a) => a.id === prefill.accountId)
        ? prefill.accountId
        : saved.accountId && currentAccounts.some((a) => a.id === saved.accountId)
          ? saved.accountId
          : currentAccounts[0]?.id ?? "";
    setAccountId(preferredAccId);

    const preferredToId =
      prefill?.toAccountId &&
      prefill.toAccountId !== preferredAccId &&
      currentAccounts.some((a) => a.id === prefill.toAccountId)
        ? prefill.toAccountId
        : currentAccounts.find((a) => a.id !== preferredAccId)?.id ?? "";
    setToAccountId(preferredToId);

    if (nextMode === "ledger") {
      const timer = window.setTimeout(() => amountRef.current?.focus(), 60);
      return () => window.clearTimeout(timer);
    }
  }, [open, defaultMode, prefill, categories]);

  useEffect(() => {
    if (!open || accountId || activeAccounts.length === 0) return;
    setAccountId(activeAccounts[0].id);
    if (!toAccountId && activeAccounts.length > 1) setToAccountId(activeAccounts[1].id);
  }, [open, accountId, toAccountId, activeAccounts]);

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
          tags,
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
        // 忽略 localStorage 配额异常，不影响记账主流程
      }
      toast.success(
        `${txType === "income" ? "收入" : txType === "transfer" ? "转账" : "支出"}已入账：${amount} ${selectedAcc?.currency ?? "CNY"}`,
      );
      onCreated(tx);
      onClose();
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "记账失败，请稍后重试");
    } finally {
      setSubmitting(false);
    }
  }

  const selectedCurrency = activeAccounts.find((a) => a.id === accountId)?.currency ?? "CNY";
  const currencySymbol = CURRENCY_SYMBOLS[selectedCurrency] ?? selectedCurrency;

  function handleTxTypeChange(val: TxType) {
    if (val !== txType) {
      if (val === "transfer") {
        setCategoryId("");
      } else {
        const match = categories.find(
          (p) => p.id === categoryId || (p.children ?? []).some((c) => c.id === categoryId),
        );
        if (match && match.flow_type !== val) setCategoryId("");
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
            <QuickInvestmentForm activeAccounts={activeAccounts} onClose={onClose} onCreated={() => onCreated()} />
          </div>
        ) : (
          <form onSubmit={handleLedgerSubmit} className="mt-4 space-y-3.5">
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
                    txType === "income" ? "text-income" : txType === "transfer" ? "text-accent-ink" : "text-foreground"
                  }`}
                  aria-hidden="true"
                >
                  {txType === "income" ? "+" : txType === "transfer" ? <ArrowLeftRight className="h-4 w-4" /> : "−"}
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
                  <label className="block text-xs font-medium text-muted-foreground">转入账户</label>
                  <UiSelect ariaLabel="转入账户" value={toAccountId} onValueChange={setToAccountId} options={accountOptions} />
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

            <div className="space-y-1.5">
              <label htmlFor="quick-entry-note" className="block text-xs font-medium text-muted-foreground">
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

            <div className="space-y-1.5">
              <label className="block text-xs font-medium text-muted-foreground">标签（可选）</label>
              <TagInput value={tags} onChange={setTags} compact />
            </div>

            {error ? (
              <p className="ol-danger-box px-3 py-2 text-xs font-medium" role="alert">
                {error}
              </p>
            ) : null}

            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-border pt-3.5">
              <DateTimePicker value={occurredAt} onChange={setOccurredAt} ariaLabel="发生时间" compact align="start" />
              <div className="ml-auto flex items-center gap-2">
                <button type="button" onClick={onClose} className="ol-tool-btn">
                  取消
                </button>
                <button type="submit" disabled={submitting || activeAccounts.length === 0} className="ol-tool-btn-primary">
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

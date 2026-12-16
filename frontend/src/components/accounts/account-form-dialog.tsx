"use client";

import { useEffect, useState } from "react";
import { Check, X } from "lucide-react";
import { ApiError } from "@/lib/api/client";
import {
  type AccountCreate,
  type AccountOut,
  type AccountSummaryItem,
  createAccount,
  updateAccount,
} from "@/lib/api/ledger";

type AccountType = AccountCreate["account_type"];

export const ACCOUNT_TYPE_OPTIONS: {
  value: AccountType;
  label: string;
  groupLabel: string;
  placeholder: string;
}[] = [
  { value: "alipay", label: "支付宝", groupLabel: "日常资金", placeholder: "如 支付宝" },
  { value: "wechat", label: "微信零钱", groupLabel: "日常资金", placeholder: "如 微信零钱" },
  { value: "bank", label: "银行卡", groupLabel: "日常资金", placeholder: "如 招商银行储蓄卡" },
  { value: "cash", label: "现金", groupLabel: "日常资金", placeholder: "如 钱包现金" },
  {
    value: "brokerage_cash",
    label: "证券 / 投资账户",
    groupLabel: "投资资金",
    placeholder: "如 招商投资账户 / 盈透 USD",
  },
  {
    value: "exchange_cash",
    label: "交易所资金户",
    groupLabel: "投资资金",
    placeholder: "如 Binance / OKX",
  },
  {
    value: "credit_card",
    label: "信用卡",
    groupLabel: "负债账户",
    placeholder: "如 招行信用卡（欠款填负数）",
  },
];

const CURRENCY_OPTIONS = ["CNY", "USD", "HKD", "JPY", "EUR", "GBP", "USDT"];

interface AccountFormDialogProps {
  open: boolean;
  editingAccount?: AccountSummaryItem | null;
  onClose: () => void;
  onSaved: (acc: AccountOut) => void;
}

export function AccountFormDialog({
  open,
  editingAccount,
  onClose,
  onSaved,
}: AccountFormDialogProps) {
  const isEdit = Boolean(editingAccount);
  const [name, setName] = useState("");
  const [accountType, setAccountType] = useState<AccountType>("bank");
  const [currency, setCurrency] = useState("CNY");
  const [balance, setBalance] = useState("0.00");
  const [creditLimit, setCreditLimit] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (!open) return;
    setError(null);
    if (editingAccount) {
      setName(editingAccount.name);
      setAccountType(editingAccount.account_type as AccountType);
      setCurrency(editingAccount.currency);
      setBalance(editingAccount.current_balance);
      setCreditLimit(editingAccount.credit_limit ?? "");
    } else {
      setName("");
      setAccountType("bank");
      setCurrency("CNY");
      setBalance("0.00");
      setCreditLimit("");
    }
  }, [open, editingAccount]);

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, onClose]);

  if (!open) return null;

  const isCreditCard = accountType === "credit_card";
  const selectedTypeMeta = ACCOUNT_TYPE_OPTIONS.find((o) => o.value === accountType);

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    if (!name.trim()) {
      setError("请输入账户名称");
      return;
    }
    const balStr = balance.trim() || "0.00";
    if (!/^-?\d+(\.\d{1,2})?$/.test(balStr)) {
      setError("余额格式无效（最多两位小数，信用卡欠款可填负数）");
      return;
    }
    const limitStr = creditLimit.trim();
    if (isCreditCard && limitStr && !/^\d+(\.\d{1,2})?$/.test(limitStr)) {
      setError("信用额度格式无效");
      return;
    }

    setSubmitting(true);
    try {
      let saved: AccountOut;
      if (editingAccount) {
        saved = await updateAccount(editingAccount.id, {
          name: name.trim(),
          credit_limit: isCreditCard && limitStr ? limitStr : null,
          calibrated_balance:
            balStr !== editingAccount.current_balance ? balStr : null,
        });
      } else {
        saved = await createAccount({
          name: name.trim(),
          account_type: accountType,
          currency: currency.trim().toUpperCase() || "CNY",
          initial_balance: balStr,
          credit_limit: isCreditCard && limitStr ? limitStr : null,
          sort_order: 0,
        });
      }
      onSaved(saved);
      onClose();
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "保存账户失败");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div
      className="fixed inset-0 z-[60] flex items-center justify-center bg-foreground/30 p-3 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-labelledby="account-form-title"
      onClick={onClose}
    >
      <div
        className="w-full max-w-md border border-border bg-surface p-5 text-foreground"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between gap-2">
          <h2 id="account-form-title" className="text-base font-semibold">
            {isEdit ? "编辑账户 / 校准余额" : "新建资金 / 投资账户"}
          </h2>
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭账户弹窗"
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

          {!isEdit ? (
            <div>
              <label className="block text-xs font-medium text-muted-foreground">账户类型</label>
              <div className="mt-1.5 grid grid-cols-2 gap-1.5 sm:grid-cols-3">
                {ACCOUNT_TYPE_OPTIONS.map((opt) => (
                  <button
                    key={opt.value}
                    type="button"
                    onClick={() => setAccountType(opt.value)}
                    className={`border px-2.5 py-2 text-left text-xs transition-colors ${
                      accountType === opt.value
                        ? "border-primary bg-primary/10 font-semibold text-primary"
                        : "border-border bg-background text-foreground hover:border-primary/50"
                    }`}
                    style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
                  >
                    <div>{opt.label}</div>
                    <div className="mt-0.5 text-[10px] font-normal text-muted-foreground">
                      {opt.groupLabel}
                    </div>
                  </button>
                ))}
              </div>
            </div>
          ) : null}

          <div>
            <label htmlFor="acc-name" className="block text-xs font-medium text-muted-foreground">
              账户名称
            </label>
            <input
              id="acc-name"
              type="text"
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder={selectedTypeMeta?.placeholder ?? "输入账户名称"}
              className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground focus:border-primary focus:outline-none"
              style={{ borderRadius: "var(--radius)" }}
            />
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label htmlFor="acc-ccy" className="block text-xs font-medium text-muted-foreground">
                币种
              </label>
              <select
                id="acc-ccy"
                value={currency}
                disabled={isEdit}
                onChange={(e) => setCurrency(e.target.value)}
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground disabled:opacity-60 focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              >
                {CURRENCY_OPTIONS.map((c) => (
                  <option key={c} value={c}>
                    {c}
                  </option>
                ))}
              </select>
            </div>

            <div>
              <label htmlFor="acc-bal" className="block text-xs font-medium text-muted-foreground">
                {isEdit ? "校准当前余额" : isCreditCard ? "当前余额（欠款填负数）" : "初始可用余额"}
              </label>
              <input
                id="acc-bal"
                type="text"
                inputMode="decimal"
                value={balance}
                onChange={(e) => setBalance(e.target.value)}
                placeholder="0.00"
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
          </div>

          {isCreditCard ? (
            <div>
              <label htmlFor="acc-limit" className="block text-xs font-medium text-muted-foreground">
                信用额度（可选）
              </label>
              <input
                id="acc-limit"
                type="text"
                inputMode="decimal"
                value={creditLimit}
                onChange={(e) => setCreditLimit(e.target.value)}
                placeholder="如 50000.00"
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
          ) : null}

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
              <span>{submitting ? "保存中..." : "保存账户"}</span>
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

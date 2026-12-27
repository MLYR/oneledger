"use client";
// 新建/编辑账户与余额校准弹窗：支持多币种资金户、投资账户及信用卡额度配置。

import { useEffect, useState } from "react";
import { Check } from "lucide-react";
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
        // 仅在余额发生变化时传 calibrated_balance，服务端按差额反调 initial_balance 以保对账一致
        saved = await updateAccount(editingAccount.id, {
          name: name.trim(),
          credit_limit: isCreditCard && limitStr ? limitStr : null,
          calibrated_balance: balStr !== editingAccount.current_balance ? balStr : null,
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
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle>{isEdit ? "编辑账户 / 校准余额" : "新建资金 / 投资账户"}</DialogTitle>
          <DialogDescription>
            {isEdit
              ? "修改当前账面余额将自动按差额调整初始余额，保持历史流水对账一致"
              : "支持日常资金户、证券/交易所账户及信用卡负债账户"}
          </DialogDescription>
        </DialogHeader>

        <form onSubmit={handleSubmit} className="mt-3 space-y-4">
          {error ? (
            <div className="ol-danger-box px-3 py-2 text-xs font-medium" role="alert">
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
                    className={`rounded-[var(--radius-sm)] border px-2.5 py-2 text-left text-xs transition-colors ${
                      accountType === opt.value
                        ? "border-accent-border bg-accent-soft font-semibold text-accent-ink"
                        : "border-border bg-surface-subtle/60 text-foreground hover:border-accent-border"
                    }`}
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
              className="ol-input mt-1 h-9 w-full px-3 text-sm"
            />
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="block text-xs font-medium text-muted-foreground">币种</label>
              <UiSelect
                ariaLabel="账户币种"
                value={currency}
                disabled={isEdit}
                onValueChange={setCurrency}
                className="mt-1"
                options={CURRENCY_OPTIONS.map((c) => ({ value: c, label: c }))}
              />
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
                className="ol-input mt-1 h-9 w-full px-3 text-sm tabular-nums"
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
                className="ol-input mt-1 h-9 w-full px-3 text-sm tabular-nums"
              />
            </div>
          ) : null}

          <DialogFooter>
            <button type="button" onClick={onClose} className="ol-tool-btn">
              取消
            </button>
            <button type="submit" disabled={submitting} className="ol-tool-btn-primary">
              <Check className="h-3.5 w-3.5" aria-hidden="true" />
              <span>{submitting ? "保存中..." : "保存账户"}</span>
            </button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}

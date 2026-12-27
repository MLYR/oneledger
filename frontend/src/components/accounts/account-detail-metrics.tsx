"use client";
// 账户详情抽屉顶部的四宫格指标区：按投资、负债（中性待还语义）和日常资金三类视图切换。

import { pnlClass } from "@/components/investments/positions-table";
import type { AccountSummaryItem } from "@/lib/api/ledger";
import {
  divRatioPct,
  formatScaledDecimal,
  isNegativeDecimal,
  isPositiveDecimal,
  parseDecimalScaled,
} from "@/lib/decimal";
import { formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";

interface AccountDetailMetricsProps {
  account: AccountSummaryItem;
  baseCurrency: string;
  privacyHidden: boolean;
}

export function AccountDetailMetrics({
  account,
  baseCurrency,
  privacyHidden,
}: AccountDetailMetricsProps) {
  const isDebt = account.group === "liability" && isNegativeDecimal(account.current_balance);
  const isInvestView = account.position_count > 0 || account.group === "investment";
  const limitScaled = parseDecimalScaled(account.credit_limit) ?? 0n;
  const debtAbsScaled = isDebt ? -(parseDecimalScaled(account.current_balance) ?? 0n) : 0n;
  const availLimitStr =
    limitScaled > 0n
      ? formatScaledDecimal(limitScaled - debtAbsScaled > 0n ? limitScaled - debtAbsScaled : 0n, 2)
      : null;
  const usedPctStr = limitScaled > 0n ? divRatioPct(debtAbsScaled, limitScaled) ?? "0.00" : null;

  if (isInvestView) {
    return (
      <div className="grid grid-cols-2 gap-2.5 text-xs">
        <div className="ol-metric-well p-3.5">
          <div className="text-[11px] text-muted-foreground">可用资金 ({account.currency})</div>
          <div className={`mt-1 text-base font-bold tabular-nums ${account.is_negative_cash ? "text-danger" : "text-foreground"}`}>
            {formatMaskedMoney(account.current_balance, privacyHidden)}
          </div>
        </div>
        <div className="ol-metric-well p-3.5">
          <div className="text-[11px] text-muted-foreground">持仓市值 ({baseCurrency})</div>
          <div className="mt-1 text-base font-bold text-foreground tabular-nums">
            {formatMaskedMoney(account.invest_market_value_base, privacyHidden)}
          </div>
        </div>
        <div className="ol-metric-well p-3.5">
          <div className="text-[11px] text-muted-foreground">账户总资产 ({baseCurrency})</div>
          <div className="mt-1 text-base font-bold text-foreground tabular-nums">
            {formatMaskedMoney(account.total_asset_base, privacyHidden)}
          </div>
        </div>
        <div className="ol-metric-well p-3.5">
          <div className="text-[11px] text-muted-foreground">今日持仓盈亏</div>
          <div className={`mt-1 text-base font-bold tabular-nums ${pnlClass(account.today_pnl_base)}`}>
            {formatSignedMaskedMoney(account.today_pnl_base, privacyHidden)}
          </div>
        </div>
      </div>
    );
  }

  // 负债账户欠款保留中性前景色与负号前缀，避免误读为投资亏损色
  if (account.group === "liability") {
    return (
      <div className="grid grid-cols-2 gap-2.5 text-xs">
        <div className="ol-metric-well p-3.5">
          <div className="text-[11px] text-muted-foreground">当前待还 ({account.currency})</div>
          <div className="mt-1 text-base font-bold text-foreground tabular-nums">
            {isDebt && !privacyHidden ? "−" : ""}
            {formatMaskedMoney(account.current_balance.replace("-", ""), privacyHidden)}
          </div>
        </div>
        <div className="ol-metric-well p-3.5">
          <div className="text-[11px] text-muted-foreground">信用额度 ({account.currency})</div>
          <div className="mt-1 text-base font-bold text-foreground tabular-nums">
            {account.credit_limit ? formatMaskedMoney(account.credit_limit, privacyHidden) : "未设置"}
          </div>
        </div>
        <div className="ol-metric-well p-3.5">
          <div className="text-[11px] text-muted-foreground">剩余可用额度</div>
          <div className="mt-1 text-base font-bold text-foreground tabular-nums">
            {availLimitStr ? formatMaskedMoney(availLimitStr, privacyHidden) : "—"}
          </div>
        </div>
        <div className="ol-metric-well p-3.5">
          <div className="text-[11px] text-muted-foreground">额度占用率</div>
          <div className={`mt-1 text-base font-bold tabular-nums ${usedPctStr && Number(usedPctStr) >= 80 ? "text-danger" : "text-foreground"}`}>
            {usedPctStr ? `${usedPctStr}%` : "—"}
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="grid grid-cols-2 gap-2.5 text-xs">
      <div className="ol-metric-well p-3.5">
        <div className="text-[11px] text-muted-foreground">可用资金 ({account.currency})</div>
        <div className={`mt-1 text-base font-bold tabular-nums ${account.is_negative_cash ? "text-danger" : "text-foreground"}`}>
          {formatMaskedMoney(account.current_balance, privacyHidden)}
        </div>
      </div>
      <div className="ol-metric-well p-3.5">
        <div className="text-[11px] text-muted-foreground">折算本币 ({baseCurrency})</div>
        <div className="mt-1 text-base font-bold text-foreground tabular-nums">
          {formatMaskedMoney(account.total_asset_base, privacyHidden)}
        </div>
      </div>
      <div className="ol-metric-well p-3.5">
        <div className="text-[11px] text-muted-foreground">本月流出 ({baseCurrency})</div>
        <div className="mt-1 text-base font-bold text-foreground tabular-nums">
          {formatMaskedMoney(account.month_expense_base, privacyHidden)}
        </div>
      </div>
      <div className="ol-metric-well p-3.5">
        <div className="text-[11px] text-muted-foreground">本月流入 ({baseCurrency})</div>
        <div className={`mt-1 text-base font-bold tabular-nums ${isPositiveDecimal(account.month_income_base) ? "text-income" : "text-foreground"}`}>
          {formatMaskedMoney(account.month_income_base, privacyHidden)}
        </div>
      </div>
    </div>
  );
}

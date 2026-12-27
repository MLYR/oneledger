"use client";
// 单个账户卡片：区分资金/投资与负债中性语义，提供排序、快捷记账、划转、校准及详情入口。

import {
  Archive,
  ArchiveRestore,
  ArrowDown,
  ArrowLeftRight,
  ArrowUp,
  Briefcase,
  Plus,
  RotateCcw,
  SlidersHorizontal,
} from "lucide-react";
import { ACCOUNT_TYPE_OPTIONS } from "@/components/accounts/account-form-dialog";
import { AccountChannelBadge } from "@/components/accounts/account-icon";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { RollingNumber } from "@/components/ui/rolling-number";
import type { AccountSummaryItem } from "@/lib/api/ledger";
import { ASSET_STRUCTURE_COLORS } from "@/lib/chart-palette";
import {
  divRatioPct,
  formatScaledDecimal,
  isNegativeDecimal,
  isPositiveDecimal,
  parseDecimalScaled,
} from "@/lib/decimal";
import { formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";

const TYPE_LABEL_MAP = Object.fromEntries(
  ACCOUNT_TYPE_OPTIONS.map((o) => [o.value, o.label]),
) as Record<string, string>;

export interface AccountCardProps {
  acc: AccountSummaryItem;
  kind: "cash" | "investment" | "liability";
  baseCcy: string;
  grossAssetsScaled: bigint;
  privacyHidden: boolean;
  canReorder: boolean;
  disableUp: boolean;
  disableDown: boolean;
  onSelect: (acc: AccountSummaryItem) => void;
  onArchive: (acc: AccountSummaryItem) => void;
  onRestore: (acc: AccountSummaryItem) => void;
  onQuickEntry: (acc: AccountSummaryItem) => void;
  onTransfer: (acc: AccountSummaryItem) => void;
  onRepay: (acc: AccountSummaryItem) => void;
  onEdit: (acc: AccountSummaryItem) => void;
  onAddInvestment: (acc: AccountSummaryItem) => void;
  onMove: (direction: -1 | 1) => void;
}

export function AccountCard({
  acc,
  kind,
  baseCcy,
  grossAssetsScaled,
  privacyHidden,
  canReorder,
  disableUp,
  disableDown,
  onSelect,
  onArchive,
  onRestore,
  onQuickEntry,
  onTransfer,
  onRepay,
  onEdit,
  onAddInvestment,
  onMove,
}: AccountCardProps) {
  const hasPositions = acc.position_count > 0 || kind === "investment";
  // 负债账户欠款采用中性色 + "−" + 「待还」徽标，避免与投资涨跌语义色混用
  const isDebt = kind === "liability" && isNegativeDecimal(acc.current_balance);
  const isForeign = acc.currency !== baseCcy;
  const totalScaled = parseDecimalScaled(acc.total_asset_base) ?? 0n;
  const sharePct =
    kind !== "liability" && grossAssetsScaled > 0n && totalScaled > 0n
      ? divRatioPct(totalScaled, grossAssetsScaled) ?? "0.00"
      : "0.00";
  const limitScaled = parseDecimalScaled(acc.credit_limit) ?? 0n;
  const debtAbsScaled = isDebt ? -(parseDecimalScaled(acc.current_balance) ?? 0n) : 0n;
  const hasLimit = kind === "liability" && limitScaled > 0n;
  const usedPctStr = hasLimit ? divRatioPct(debtAbsScaled, limitScaled) ?? "0.00" : null;
  const usedPctNum = usedPctStr ? Number(usedPctStr) : 0;
  const availLimitStr = hasLimit
    ? formatScaledDecimal(limitScaled - debtAbsScaled > 0n ? limitScaled - debtAbsScaled : 0n, 2)
    : null;
  // 信用卡额度使用率达到 80% 时切为危险告警色
  const barColor =
    kind === "liability" && usedPctNum >= 80
      ? "var(--danger)"
      : kind === "liability"
        ? ASSET_STRUCTURE_COLORS.liability
        : kind === "investment"
          ? ASSET_STRUCTURE_COLORS.invest
          : ASSET_STRUCTURE_COLORS.cash;

  return (
    <div
      data-acc-card
      role="button"
      tabIndex={0}
      onClick={() => onSelect(acc)}
      onKeyDown={(e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          onSelect(acc);
        }
      }}
      aria-label={`查看账户 ${acc.name} 详情`}
      className={`group ol-surface-card ol-surface-card-interactive flex h-full cursor-pointer flex-col justify-between p-5 ${
        acc.is_archived ? "opacity-70" : ""
      }`}
    >
      <div>
        <div className="flex items-start justify-between gap-2">
          <div className="flex min-w-0 items-center gap-3">
            <AccountChannelBadge accountType={acc.account_type} />
            <div className="min-w-0">
              <div className="truncate text-[15px] font-bold text-foreground">{acc.name}</div>
              <div className="mt-0.5 flex flex-wrap items-center gap-1.5 text-[11.5px] text-muted-foreground">
                <span>{TYPE_LABEL_MAP[acc.account_type] ?? acc.account_type}</span>
                <span>·</span>
                <span>{acc.currency}</span>
                {acc.position_count > 0 ? (
                  <>
                    <span>·</span>
                    <span className="font-medium text-accent-ink">{acc.position_count} 项持仓</span>
                  </>
                ) : null}
                {acc.is_archived ? <span className="ol-badge py-0 text-[10px]">已归档</span> : null}
              </div>
            </div>
          </div>

          {/* 卡片右上角操作按钮均阻止冒泡，防止误触整卡打开详情抽屉 */}
          <div className="flex shrink-0 items-center gap-0.5 opacity-60 transition-opacity group-hover:opacity-100 focus-within:opacity-100">
            {canReorder ? (
              <>
                <button
                  type="button"
                  disabled={disableUp}
                  onClick={(e) => { e.stopPropagation(); onMove(-1); }}
                  aria-label={`前移 ${acc.name}`}
                  title="向前排序"
                  className="rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-surface-hover hover:text-foreground disabled:opacity-30"
                >
                  <ArrowUp className="h-3.5 w-3.5" aria-hidden="true" />
                </button>
                <button
                  type="button"
                  disabled={disableDown}
                  onClick={(e) => { e.stopPropagation(); onMove(1); }}
                  aria-label={`后移 ${acc.name}`}
                  title="向后排序"
                  className="rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-surface-hover hover:text-foreground disabled:opacity-30"
                >
                  <ArrowDown className="h-3.5 w-3.5" aria-hidden="true" />
                </button>
              </>
            ) : null}
            {acc.is_archived ? (
              <button
                type="button"
                onClick={(e) => { e.stopPropagation(); onRestore(acc); }}
                aria-label={`恢复启用 ${acc.name}`}
                title="恢复启用"
                className="rounded-[var(--radius-sm)] p-1 text-accent-ink hover:bg-accent-soft"
              >
                <ArchiveRestore className="h-3.5 w-3.5" aria-hidden="true" />
              </button>
            ) : (
              <button
                type="button"
                onClick={(e) => { e.stopPropagation(); onArchive(acc); }}
                aria-label={`归档 ${acc.name}`}
                title="归档账户"
                className="rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-danger-soft hover:text-danger"
              >
                <Archive className="h-3.5 w-3.5" aria-hidden="true" />
              </button>
            )}
          </div>
        </div>

        <div className="mt-4">
          <div className="flex items-center justify-between gap-2 text-[11.5px] text-muted-foreground">
            <span className="inline-flex items-center gap-1.5">
              <span>
                {hasPositions ? `账户总资产 (${baseCcy})` : isDebt ? "当前待还" : `当前余额 (${acc.currency})`}
              </span>
              {isDebt ? <span className="ol-badge ol-badge-warn py-0 text-[10px]">待还</span> : null}
            </span>
            {kind !== "liability" ? (
              <span className="tabular-nums">占总资产 {sharePct}%</span>
            ) : hasLimit && usedPctStr ? (
              <span className={`tabular-nums ${usedPctNum >= 80 ? "font-semibold text-danger" : ""}`}>
                额度已用 {usedPctStr}%
              </span>
            ) : null}
          </div>
          <div
            className={`mt-0.5 text-[24px] font-bold leading-tight tracking-[-0.02em] tabular-nums ${
              !isDebt && acc.is_negative_cash ? "text-danger" : "text-foreground"
            }`}
          >
            {isDebt && !privacyHidden ? "−" : ""}
            <RollingNumber
              value={hasPositions ? acc.total_asset_base : isDebt ? acc.current_balance.replace("-", "") : acc.current_balance}
              hidden={privacyHidden}
              animateOnMount
            />
          </div>
          <div className="mt-2 h-1.5 w-full overflow-hidden rounded-full bg-surface-subtle">
            <div
              data-progress-fill
              className="h-full rounded-full"
              style={{
                width: `${
                  kind === "liability"
                    ? Math.min(100, Math.max(0, usedPctNum))
                    : Math.min(100, Math.max(isPositiveDecimal(sharePct) ? 2 : 0, Number(sharePct)))
                }%`,
                backgroundColor: barColor,
              }}
            />
          </div>
        </div>
      </div>

      <div className="mt-4 space-y-2.5">
        {hasPositions ? (
          <div className="ol-metric-well grid grid-cols-2 gap-2.5 px-3.5 py-2.5 text-xs">
            <div>
              <div className="text-[11px] text-muted-foreground">可用资金 ({acc.currency})</div>
              <div className={`mt-0.5 font-semibold tabular-nums ${acc.is_negative_cash ? "text-danger" : "text-foreground"}`}>
                {formatMaskedMoney(acc.current_balance, privacyHidden)}
              </div>
            </div>
            <div>
              <div className="text-[11px] text-muted-foreground">持仓市值 ({baseCcy})</div>
              <div className="mt-0.5 font-semibold text-foreground tabular-nums">
                {formatMaskedMoney(acc.invest_market_value_base, privacyHidden)}
              </div>
            </div>
            <div className="col-span-2 flex items-center justify-between border-t border-border pt-2 text-[11px] tabular-nums">
              <span>今日 <strong className={pnlClass(acc.today_pnl_base)}>{formatSignedMaskedMoney(acc.today_pnl_base, privacyHidden)}</strong></span>
              <span>浮盈 <strong className={pnlClass(acc.unrealized_pnl_base)}>{formatMaskedMoney(formatSigned(acc.unrealized_pnl_base), privacyHidden)}</strong></span>
            </div>
          </div>
        ) : kind === "liability" ? (
          <div className="ol-metric-well grid grid-cols-2 gap-2.5 px-3.5 py-2.5 text-xs">
            <div>
              <div className="text-[11px] text-muted-foreground">信用额度</div>
              <div className="mt-0.5 font-semibold text-foreground tabular-nums">
                {hasLimit && acc.credit_limit ? `${formatMaskedMoney(acc.credit_limit, privacyHidden)} ${acc.currency}` : "未设置"}
              </div>
            </div>
            <div>
              <div className="text-[11px] text-muted-foreground">剩余可用额度</div>
              <div className="mt-0.5 font-semibold text-foreground tabular-nums">
                {availLimitStr ? `${formatMaskedMoney(availLimitStr, privacyHidden)} ${acc.currency}` : "—"}
              </div>
            </div>
            <div className="col-span-2 flex items-center justify-between border-t border-border pt-2 text-[11px] text-muted-foreground tabular-nums">
              <span>本月刷卡 {acc.month_tx_count} 笔</span>
              <span>{hasLimit ? `支出 ${formatMaskedMoney(acc.month_expense_base, privacyHidden)}` : "点击校准可设置额度"}</span>
            </div>
          </div>
        ) : (
          <div className="ol-metric-well grid grid-cols-2 gap-2.5 px-3.5 py-2.5 text-xs">
            <div>
              <div className="text-[11px] text-muted-foreground">本月流出 ({baseCcy})</div>
              <div className="mt-0.5 font-semibold text-foreground tabular-nums">
                {formatMaskedMoney(acc.month_expense_base, privacyHidden)}
              </div>
            </div>
            <div>
              <div className="text-[11px] text-muted-foreground">本月流入 ({baseCcy})</div>
              <div className={`mt-0.5 font-semibold tabular-nums ${isPositiveDecimal(acc.month_income_base) ? "text-income" : "text-foreground"}`}>
                {formatMaskedMoney(acc.month_income_base, privacyHidden)}
              </div>
            </div>
            <div className="col-span-2 flex items-center justify-between border-t border-border pt-2 text-[11px] text-muted-foreground tabular-nums">
              <span>本月 {acc.month_tx_count} 笔流水</span>
              <span>
                {isForeign
                  ? `≈ ${formatMaskedMoney(acc.total_asset_base, privacyHidden)} ${baseCcy} (汇率 ${trimTrailingZeros(acc.fx_rate_to_base, 4)})`
                  : "资金流动正常"}
              </span>
            </div>
          </div>
        )}

        {acc.is_negative_cash ? (
          <p className="text-[11px] font-medium text-danger">可用资金为负，建议补录转入或校准余额</p>
        ) : null}

        <div className="flex flex-wrap items-center gap-1.5 pt-0.5">
          {acc.is_archived ? (
            <button type="button" onClick={(e) => { e.stopPropagation(); onRestore(acc); }} className="ol-tool-btn h-7 flex-1 justify-center text-[11.5px] text-accent-ink">
              <RotateCcw className="h-3 w-3" aria-hidden="true" />
              <span>恢复启用</span>
            </button>
          ) : (
            <>
              {kind === "liability" && isDebt ? (
                <button type="button" onClick={(e) => { e.stopPropagation(); onRepay(acc); }} className="ol-tool-btn-primary h-7 px-2.5 text-[11.5px]">
                  <ArrowLeftRight className="h-3 w-3" aria-hidden="true" />
                  <span>一键还款</span>
                </button>
              ) : hasPositions ? (
                <button type="button" onClick={(e) => { e.stopPropagation(); onAddInvestment(acc); }} className="ol-tool-btn h-7 px-2.5 text-[11.5px]">
                  <Briefcase className="h-3 w-3 text-accent-ink" aria-hidden="true" />
                  <span>录持仓</span>
                </button>
              ) : null}
              <button type="button" onClick={(e) => { e.stopPropagation(); onQuickEntry(acc); }} className="ol-tool-btn h-7 px-2.5 text-[11.5px]">
                <Plus className="h-3 w-3 text-accent-ink" aria-hidden="true" />
                <span>记一笔</span>
              </button>
              {kind !== "liability" ? (
                <button type="button" onClick={(e) => { e.stopPropagation(); onTransfer(acc); }} className="ol-tool-btn h-7 px-2.5 text-[11.5px]">
                  <ArrowLeftRight className="h-3 w-3" aria-hidden="true" />
                  <span>划转</span>
                </button>
              ) : null}
              {!hasPositions ? (
                <button type="button" onClick={(e) => { e.stopPropagation(); onEdit(acc); }} className="ol-tool-btn h-7 px-2.5 text-[11.5px]">
                  <SlidersHorizontal className="h-3 w-3" aria-hidden="true" />
                  <span>校准</span>
                </button>
              ) : null}
            </>
          )}
        </div>
      </div>
    </div>
  );
}

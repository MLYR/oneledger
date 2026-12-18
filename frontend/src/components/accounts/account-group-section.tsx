"use client";

import { useRef } from "react";
import { Archive, Briefcase, CreditCard, Wallet } from "lucide-react";
import { ACCOUNT_TYPE_OPTIONS } from "@/components/accounts/account-form-dialog";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { EmptyState } from "@/components/ui/empty-state";
import { RollingNumber } from "@/components/ui/rolling-number";
import type { AccountSummaryItem } from "@/lib/api/ledger";
import { formatMaskedMoney, isZeroAmount } from "@/lib/format";
import { useGsapStagger } from "@/lib/motion";

const TYPE_LABEL_MAP = Object.fromEntries(
  ACCOUNT_TYPE_OPTIONS.map((o) => [o.value, o.label]),
) as Record<string, string>;

interface AccountGroupSectionProps {
  title: string;
  subtitle: string;
  list: AccountSummaryItem[];
  kind: "cash" | "investment" | "liability";
  baseCcy: string;
  privacyHidden: boolean;
  onSelect: (acc: AccountSummaryItem) => void;
  onArchive: (acc: AccountSummaryItem) => void;
}

export function AccountGroupSection({
  title,
  subtitle,
  list,
  kind,
  baseCcy,
  privacyHidden,
  onSelect,
  onArchive,
}: AccountGroupSectionProps) {
  const gridRef = useRef<HTMLDivElement | null>(null);
  const EmptyIcon = kind === "investment" ? Briefcase : kind === "liability" ? CreditCard : Wallet;

  useGsapStagger(gridRef, "[data-acc-card]", [list.length, kind], {
    y: 12,
    duration: 0.4,
    stagger: 0.045,
  });

  return (
    <section className="space-y-2.5">
      <div className="flex items-center justify-between gap-2">
        <div>
          <h2 className="text-sm font-semibold text-foreground">{title}</h2>
          <p className="text-[11px] text-muted-foreground">{subtitle}</p>
        </div>
        <span className="ol-badge tabular-nums">{list.length} 个账户</span>
      </div>

      {list.length === 0 ? (
        <EmptyState
          icon={EmptyIcon}
          title={`暂无${title}`}
          description="点击右上角「新建账户」即可添加并统一统计资产。"
          compact
        />
      ) : (
        <div ref={gridRef} className="grid grid-cols-1 gap-3 md:grid-cols-2 lg:grid-cols-3">
          {list.map((acc) => {
            const hasPositions = acc.position_count > 0 || kind === "investment";
            const isDebt = kind === "liability" && Number(acc.current_balance) < 0;
            const isForeign = acc.currency !== baseCcy;

            return (
              <div
                key={acc.id}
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
                className="ol-surface-card ol-surface-card-interactive flex h-full cursor-pointer flex-col justify-between p-5"
              >
                <div className="flex items-start justify-between gap-2">
                  <div className="flex min-w-0 items-center gap-3">
                    <div
                      className={`ol-icon-badge ${
                        kind === "investment"
                          ? "ol-icon-badge-teal"
                          : kind === "liability"
                            ? "ol-icon-badge-warn"
                            : ""
                      }`}
                      aria-hidden="true"
                    >
                      {kind === "investment" ? (
                        <Briefcase className="h-[18px] w-[18px]" />
                      ) : kind === "liability" ? (
                        <CreditCard className="h-[18px] w-[18px]" />
                      ) : (
                        <Wallet className="h-[18px] w-[18px]" />
                      )}
                    </div>
                    <div className="min-w-0">
                      <div className="truncate text-[15px] font-bold text-foreground">
                        {acc.name}
                      </div>
                      <div className="mt-0.5 flex flex-wrap items-center gap-1.5 text-[11.5px] text-muted-foreground">
                        <span>{TYPE_LABEL_MAP[acc.account_type] ?? acc.account_type}</span>
                        <span>·</span>
                        <span>{acc.currency}</span>
                        {acc.position_count > 0 ? (
                          <>
                            <span>·</span>
                            <span className="font-medium text-accent-ink">
                              {acc.position_count} 项持仓
                            </span>
                          </>
                        ) : null}
                        {acc.is_archived ? <span>· 已归档</span> : null}
                      </div>
                    </div>
                  </div>

                  {!acc.is_archived ? (
                    <button
                      type="button"
                      onClick={(e) => {
                        e.stopPropagation();
                        onArchive(acc);
                      }}
                      aria-label={`归档 ${acc.name}`}
                      className="rounded-[var(--radius-sm)] p-1.5 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                    >
                      <Archive className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  ) : null}
                </div>

                {hasPositions ? (
                  <div className="mt-4 space-y-3">
                    <div>
                      <div className="text-[11.5px] text-muted-foreground">
                        账户总资产 ({baseCcy})
                      </div>
                      <div className="mt-0.5 text-[24px] font-bold leading-tight tracking-[-0.02em] text-foreground tabular-nums">
                        <RollingNumber
                          value={acc.total_asset_base}
                          hidden={privacyHidden}
                          animateOnMount
                        />
                      </div>
                    </div>
                    <div className="ol-metric-well grid grid-cols-2 gap-2.5 px-3.5 py-2.5 text-xs">
                      <div>
                        <div className="text-[11px] text-muted-foreground">
                          可用资金 ({acc.currency})
                        </div>
                        <div
                          className={`mt-0.5 text-[13px] font-semibold tabular-nums ${
                            acc.is_negative_cash ? "text-danger" : "text-foreground"
                          }`}
                        >
                          {formatMaskedMoney(acc.current_balance, privacyHidden)}
                        </div>
                      </div>
                      <div>
                        <div className="text-[11px] text-muted-foreground">持仓市值</div>
                        <div className="mt-0.5 text-[13px] font-semibold text-foreground tabular-nums">
                          {formatMaskedMoney(acc.invest_market_value_base, privacyHidden)}
                        </div>
                      </div>
                      <div className="col-span-2 flex items-center justify-between border-t border-border pt-2 text-[11.5px]">
                        <span className="text-muted-foreground">今日持仓盈亏</span>
                        <span className={`font-semibold tabular-nums ${pnlClass(acc.today_pnl_base)}`}>
                          {formatMaskedMoney(formatSigned(acc.today_pnl_base), privacyHidden)}
                        </span>
                      </div>
                    </div>
                  </div>
                ) : (
                  <div className="mt-4 space-y-3">
                    <div>
                      <div className="text-[11.5px] text-muted-foreground">
                        {isDebt ? "当前待还" : "当前余额"}
                      </div>
                      <div
                        className={`mt-0.5 text-[24px] font-bold leading-tight tracking-[-0.02em] tabular-nums ${
                          isDebt || acc.is_negative_cash ? "text-danger" : "text-foreground"
                        }`}
                      >
                        <RollingNumber
                          value={isDebt ? acc.current_balance.replace("-", "") : acc.current_balance}
                          hidden={privacyHidden}
                          animateOnMount
                        />{" "}
                        <span className="text-xs font-medium text-muted-foreground">
                          {acc.currency}
                        </span>
                      </div>
                    </div>
                    <div className="ol-metric-well flex items-center justify-between px-3.5 py-2.5 text-[11.5px] text-muted-foreground tabular-nums">
                      {acc.credit_limit ? (
                        <>
                          <span>信用额度</span>
                          <span className="font-semibold text-foreground">
                            {formatMaskedMoney(acc.credit_limit, privacyHidden)} {acc.currency}
                          </span>
                        </>
                      ) : isForeign ? (
                        <>
                          <span>折算 {baseCcy}</span>
                          <span className="font-semibold text-foreground">
                            {formatMaskedMoney(acc.total_asset_base, privacyHidden)} (汇率{" "}
                            {trimTrailingZeros(acc.fx_rate_to_base, 4)})
                          </span>
                        </>
                      ) : (
                        <>
                          <span>账户状态</span>
                          <span
                            className={`font-medium ${
                              isZeroAmount(acc.current_balance)
                                ? "text-muted-foreground"
                                : "text-accent-ink"
                            }`}
                          >
                            点击查看明细与对账 →
                          </span>
                        </>
                      )}
                    </div>
                  </div>
                )}

                {acc.is_negative_cash ? (
                  <p className="mt-2.5 text-[11.5px] font-medium text-danger">
                    可用资金为负，点击可补录转入或校准余额
                  </p>
                ) : null}
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}

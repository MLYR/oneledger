"use client";

import Link from "next/link";
import { useEffect, useRef } from "react";
import {
  AlertTriangle,
  BellRing,
  Briefcase,
  Plus,
  RefreshCw,
  TrendingUp,
  Wallet,
} from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import { openQuickEntryModal } from "@/components/layout/app-shell";
import { RollingNumber } from "@/components/ui/rolling-number";
import type { DashboardTodayResponse } from "@/lib/api/dashboard";
import { formatMaskedMoney, formatSignedMaskedMoney } from "@/lib/format";
import { animateProgressBars } from "@/lib/motion";

interface OverviewPulseStripProps {
  data: DashboardTodayResponse;
  baseCurrency: string;
  privacyHidden: boolean;
  refreshing: boolean;
  onRefresh: () => void;
}

export function OverviewPulseStrip({
  data,
  baseCurrency,
  privacyHidden,
  refreshing,
  onRefresh,
}: OverviewPulseStripProps) {
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const pulse = data.month_pulse;
  const upcoming = data.upcoming_recurring ?? [];
  const overBudgetCount = data.over_budget_count ?? 0;
  const pendingCount = data.pending_nav_count ?? 0;

  const budgetRatioPct = pulse?.month_budget_ratio
    ? Math.min(100, Math.max(0, Number(pulse.month_budget_ratio) * 100))
    : 0;
  const budgetOver = pulse?.month_budget_ratio ? Number(pulse.month_budget_ratio) > 1 : false;

  useEffect(() => {
    animateProgressBars(wrapRef.current, "[data-progress-fill]");
  }, [pulse?.month_budget_used, pulse?.month_budget_limit]);

  return (
    <section ref={wrapRef} className="ol-surface-card overflow-hidden">
      {/* Unified Header: Month Title + Live Status Alerts + Quick Actions */}
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border px-5 py-3.5">
        <div className="flex flex-wrap items-center gap-2.5">
          <h2 className="text-[15.5px] font-bold text-foreground">
            本月财务脉搏{pulse ? ` (${pulse.month})` : ""}
          </h2>
          {overBudgetCount > 0 ? (
            <Link href="/ledger" className="ol-badge ol-badge-danger gap-1 hover:opacity-85">
              <AlertTriangle className="h-3 w-3" aria-hidden="true" />
              <span>{overBudgetCount} 项预算超支</span>
            </Link>
          ) : null}
          {upcoming.length > 0 ? (
            <Link href="/ledger" className="ol-badge ol-badge-warn gap-1 hover:opacity-85">
              <BellRing className="h-3 w-3" aria-hidden="true" />
              <span>
                待扣：{upcoming[0].name}
                {upcoming.length > 1 ? ` 等${upcoming.length}笔` : ""}
              </span>
            </Link>
          ) : null}
          {pendingCount > 0 ? (
            <Link href="/investments" className="ol-badge ol-badge-accent gap-1 hover:opacity-85">
              <TrendingUp className="h-3 w-3" aria-hidden="true" />
              <span>{pendingCount} 只 QDII 待公布</span>
            </Link>
          ) : null}
          {overBudgetCount === 0 && upcoming.length === 0 && pendingCount === 0 ? (
            <span className="text-xs text-muted-foreground">主币种 {baseCurrency} · 账户与预算状态正常</span>
          ) : null}
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            onClick={() => openQuickEntryModal({ mode: "ledger" })}
            className="ol-tool-btn-primary h-8"
          >
            <Plus className="h-3.5 w-3.5" aria-hidden="true" />
            <span>记消费</span>
          </button>
          <button
            type="button"
            onClick={() => openQuickEntryModal({ mode: "investment" })}
            className="ol-tool-btn h-8"
          >
            <Briefcase className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
            <span>录持仓</span>
          </button>
          <button
            type="button"
            disabled={refreshing}
            onClick={onRefresh}
            className="ol-tool-btn h-8"
          >
            <RefreshCw
              className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`}
              aria-hidden="true"
            />
            <span>同步行情</span>
          </button>
        </div>
      </div>

      {/* Flat Border-Divided 4-Column Pulse Strip (Zero Nested Cards) */}
      {pulse ? (
        <div className="grid grid-cols-1 divide-y divide-border sm:grid-cols-2 sm:divide-y-0 lg:grid-cols-4 lg:divide-x">
          <div className="px-5 py-4">
            <div className="text-[11px] text-muted-foreground">本月投资净盈亏</div>
            <div className={`mt-1.5 text-xl font-bold ${pnlClass(pulse.month_invest_pnl)}`}>
              <RollingNumber
                value={pulse.month_invest_pnl}
                hidden={privacyHidden}
                animateOnMount
                signed
              />
            </div>
            <div className="mt-1 text-[11px] text-muted-foreground">按日频结算快照累加</div>
          </div>

          <div className="px-5 py-4">
            <div className="text-[11px] text-muted-foreground">本月日常收入</div>
            <div className="mt-1.5 text-xl font-bold text-success">
              <RollingNumber value={pulse.month_income} hidden={privacyHidden} animateOnMount />
            </div>
            <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
              净结余 {formatSignedMaskedMoney(pulse.month_net_cashflow, privacyHidden)}
            </div>
          </div>

          <div className="px-5 py-4">
            <div className="text-[11px] text-muted-foreground">本月日常支出</div>
            <div className="mt-1.5 text-xl font-bold text-foreground">
              <RollingNumber value={pulse.month_expense} hidden={privacyHidden} animateOnMount />
            </div>
            <div className="mt-1 text-[11px] text-muted-foreground tabular-nums">
              储蓄率 {pulse.month_saving_rate_pct ? `${pulse.month_saving_rate_pct}%` : "--"}
            </div>
          </div>

          <div className="px-5 py-4">
            <div className="flex items-center justify-between gap-2 text-[11px] text-muted-foreground">
              <span className="inline-flex items-center gap-1">
                <Wallet className="h-3 w-3" aria-hidden="true" />
                <span>本月预算进度</span>
              </span>
              {pulse.month_budget_limit ? (
                <span
                  className={`font-semibold tabular-nums ${
                    budgetOver ? "text-danger" : "text-foreground"
                  }`}
                >
                  {(Number(pulse.month_budget_ratio ?? 0) * 100).toFixed(0)}%
                </span>
              ) : null}
            </div>
            {pulse.month_budget_limit ? (
              <>
                <div className="mt-1.5 text-sm font-bold text-foreground tabular-nums">
                  <RollingNumber
                    value={pulse.month_budget_used}
                    hidden={privacyHidden}
                    animateOnMount
                  />{" "}
                  <span className="text-xs font-normal text-muted-foreground">
                    / {formatMaskedMoney(pulse.month_budget_limit, privacyHidden)}
                  </span>
                </div>
                <div className="mt-2.5 h-2 w-full overflow-hidden rounded-full bg-surface-subtle">
                  <div
                    data-progress-fill
                    className="h-full rounded-full"
                    style={{
                      width: `${Math.max(3, budgetRatioPct)}%`,
                      backgroundColor: budgetOver ? "var(--danger)" : "var(--primary)",
                    }}
                  />
                </div>
              </>
            ) : (
              <div className="mt-2 text-xs text-muted-foreground">
                暂未设定总预算，
                <Link href="/ledger" className="font-semibold text-accent-ink hover:underline">
                  去设置
                </Link>
              </div>
            )}
          </div>
        </div>
      ) : null}
    </section>
  );
}

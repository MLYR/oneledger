"use client";

import { useRef } from "react";
import { Briefcase, CreditCard, Landmark, Wallet } from "lucide-react";
import { RollingNumber } from "@/components/ui/rolling-number";
import { SpotlightCard } from "@/components/ui/spotlight-card";
import type { AccountsSummaryResponse } from "@/lib/api/ledger";
import { useGsapStagger } from "@/lib/motion";

interface AccountsKpiStripProps {
  summary: AccountsSummaryResponse | null;
  baseCcy: string;
  hasLiability: boolean;
  privacyHidden: boolean;
}

export function AccountsKpiStrip({
  summary,
  baseCcy,
  hasLiability,
  privacyHidden,
}: AccountsKpiStripProps) {
  const stripRef = useRef<HTMLElement | null>(null);

  useGsapStagger(stripRef, "[data-acc-kpi]", [Boolean(summary)], {
    y: 14,
    duration: 0.44,
    stagger: 0.05,
  });

  return (
    <section ref={stripRef} className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
      <SpotlightCard data-acc-kpi className="p-5">
        <div className="flex items-center gap-2.5">
          <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
            <Landmark className="h-4 w-4" />
          </div>
          <span className="text-xs font-medium text-muted-foreground">净资产 ({baseCcy})</span>
        </div>
        <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
          <RollingNumber
            value={summary?.net_worth_base ?? "0.00"}
            hidden={privacyHidden}
            animateOnMount
          />
        </div>
      </SpotlightCard>

      <SpotlightCard data-acc-kpi className="p-5">
        <div className="flex items-center gap-2.5">
          <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
            <Wallet className="h-4 w-4" />
          </div>
          <span className="text-xs font-medium text-muted-foreground">总可用资金 ({baseCcy})</span>
        </div>
        <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
          <RollingNumber
            value={summary?.total_cash_base ?? "0.00"}
            hidden={privacyHidden}
            animateOnMount
          />
        </div>
      </SpotlightCard>

      <SpotlightCard data-acc-kpi className="p-5">
        <div className="flex items-center gap-2.5">
          <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
            <Briefcase className="h-4 w-4" />
          </div>
          <span className="text-xs font-medium text-muted-foreground">投资持仓市值 ({baseCcy})</span>
        </div>
        <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground">
          <RollingNumber
            value={summary?.total_invest_base ?? "0.00"}
            hidden={privacyHidden}
            animateOnMount
          />
        </div>
      </SpotlightCard>

      <SpotlightCard data-acc-kpi className="p-5">
        <div className="flex items-center justify-between gap-2">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
              <CreditCard className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">信用卡与负债 ({baseCcy})</span>
          </div>
          {hasLiability ? <span className="ol-badge ol-badge-warn">待还</span> : null}
        </div>
        <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
          {hasLiability && !privacyHidden ? "−" : ""}
          <RollingNumber
            value={summary?.total_liability_base ?? "0.00"}
            hidden={privacyHidden}
            animateOnMount
          />
        </div>
      </SpotlightCard>
    </section>
  );
}

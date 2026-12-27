"use client";
// 账户分组网格区块：按资金/投资/负债分组渲染账户卡片，编排 GSAP 入场与进度条动效。

import { useEffect, useRef } from "react";
import { Briefcase, CreditCard, Wallet } from "lucide-react";
import { AccountCard } from "@/components/accounts/account-card";
import { EmptyState } from "@/components/ui/empty-state";
import type { AccountSummaryItem } from "@/lib/api/ledger";
import { parseDecimalScaled } from "@/lib/decimal";
import { animateProgressBars, useGsapStagger } from "@/lib/motion";

interface AccountGroupSectionProps {
  title: string;
  subtitle: string;
  list: AccountSummaryItem[];
  kind: "cash" | "investment" | "liability";
  baseCcy: string;
  totalAssetsBase: string;
  privacyHidden: boolean;
  onSelect: (acc: AccountSummaryItem) => void;
  onArchive: (acc: AccountSummaryItem) => void;
  onRestore: (acc: AccountSummaryItem) => void;
  onQuickEntry: (acc: AccountSummaryItem) => void;
  onTransfer: (acc: AccountSummaryItem) => void;
  onRepay: (acc: AccountSummaryItem) => void;
  onEdit: (acc: AccountSummaryItem) => void;
  onAddInvestment: (acc: AccountSummaryItem) => void;
  onReorder: (list: AccountSummaryItem[], index: number, direction: -1 | 1) => void;
}

export function AccountGroupSection({
  title,
  subtitle,
  list,
  kind,
  baseCcy,
  totalAssetsBase,
  privacyHidden,
  onSelect,
  onArchive,
  onRestore,
  onQuickEntry,
  onTransfer,
  onRepay,
  onEdit,
  onAddInvestment,
  onReorder,
}: AccountGroupSectionProps) {
  const gridRef = useRef<HTMLDivElement | null>(null);
  const EmptyIcon = kind === "investment" ? Briefcase : kind === "liability" ? CreditCard : Wallet;
  const grossAssetsScaled = parseDecimalScaled(totalAssetsBase) ?? 0n;

  useGsapStagger(gridRef, "[data-acc-card]", [list.length, kind], {
    y: 12,
    duration: 0.4,
    stagger: 0.045,
  });

  useEffect(() => {
    animateProgressBars(gridRef.current, "[data-progress-fill]");
  }, [list, totalAssetsBase]);

  return (
    <section className="space-y-2.5">
      <div className="flex items-center justify-between gap-2">
        <div>
          <h2 className="text-sm font-semibold text-foreground">{title}</h2>
          <p className="text-xs text-muted-foreground">{subtitle}</p>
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
        <div ref={gridRef} className="grid grid-cols-1 items-stretch gap-3 md:grid-cols-2 lg:grid-cols-3">
          {list.map((acc, idx) => (
            <AccountCard
              key={acc.id}
              acc={acc}
              kind={kind}
              baseCcy={baseCcy}
              grossAssetsScaled={grossAssetsScaled}
              privacyHidden={privacyHidden}
              canReorder={list.length > 1 && !acc.is_archived}
              disableUp={idx === 0}
              // 禁止活跃账户向后跨越已归档账户，维持排序边界清晰
              disableDown={idx === list.length - 1 || Boolean(list[idx + 1]?.is_archived)}
              onSelect={onSelect}
              onArchive={onArchive}
              onRestore={onRestore}
              onQuickEntry={onQuickEntry}
              onTransfer={onTransfer}
              onRepay={onRepay}
              onEdit={onEdit}
              onAddInvestment={onAddInvestment}
              onMove={(dir) => onReorder(list, idx, dir)}
            />
          ))}
        </div>
      )}
    </section>
  );
}

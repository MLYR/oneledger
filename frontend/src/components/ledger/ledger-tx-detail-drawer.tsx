"use client";
// 单笔交易流水详情抽屉：展示完整字段、跨币种汇率、标签筛选及联动编辑/删除/复制入口。

import Link from "next/link";
import { useMemo } from "react";
import { ArrowRight, CopyPlus, Hash, Pencil, Trash2 } from "lucide-react";
import { trimTrailingZeros } from "@/components/investments/positions-table";
import { openQuickEntryModal } from "@/components/layout/app-shell";
import { CategoryIcon } from "@/components/ui/category-icon";
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
} from "@/components/ui/sheet";
import type { AccountOut, CategoryTreeOut, TransactionOut } from "@/lib/api/ledger";
import { formatLocalDateTime, formatMaskedMoney, formatTxSource } from "@/lib/format";

const INTERNAL_TAGS = new Set(["transfer", "recurring"]);

interface LedgerTxDetailDrawerProps {
  transaction: TransactionOut | null;
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  privacyHidden: boolean;
  onClose: () => void;
  onEdit: (tx: TransactionOut) => void;
  onDelete: (tx: TransactionOut) => void;
  onSelectTag: (tag: string) => void;
}

function cleanFullNote(note: string | null | undefined, isRecurring: boolean): string | null {
  if (!note) return null;
  const trimmed = isRecurring ? note.replace(/^\[周期账单\]\s*/, "").trim() : note.trim();
  return trimmed || null;
}

export function LedgerTxDetailDrawer({
  transaction,
  accounts,
  categories,
  privacyHidden,
  onClose,
  onEdit,
  onDelete,
  onSelectTag,
}: LedgerTxDetailDrawerProps) {
  const accountMap = useMemo(() => new Map(accounts.map((a) => [a.id, a])), [accounts]);
  const catMap = useMemo(() => {
    const map = new Map<string, { label: string; icon: string | null }>();
    for (const p of categories) {
      map.set(p.id, { label: p.name, icon: p.icon });
      for (const ch of p.children ?? []) {
        map.set(ch.id, { label: `${p.name} / ${ch.name}`, icon: ch.icon ?? p.icon });
      }
    }
    return map;
  }, [categories]);

  const tx = transaction;
  const isInc = tx?.tx_type === "income";
  const isTransfer = tx?.tx_type === "transfer";
  const isInvLinked = tx?.source === "investment_link";
  const isRecurring = tx?.source === "recurring";
  const srcAcc = tx ? accountMap.get(tx.account_id) : undefined;
  const dstAcc = tx?.to_account_id ? accountMap.get(tx.to_account_id) : undefined;
  const catInfo = tx?.category_id ? catMap.get(tx.category_id) : undefined;
  const sourceLabel = tx ? (formatTxSource(tx.source) ?? "手动记账") : "";
  const fullNote = tx ? cleanFullNote(tx.note, isRecurring) : null;
  const visibleTags = tx ? (tx.tags ?? []).filter((t) => t && !INTERNAL_TAGS.has(t)) : [];
  const typeTitle = isTransfer ? "转账详情" : isInc ? "收入详情" : "支出详情";

  return (
    <Sheet open={Boolean(tx)} onOpenChange={(next) => !next && onClose()}>
      <SheetContent side="right" className="max-w-md overflow-y-auto">
        {tx ? (
          <>
            <SheetHeader>
              <div className="flex items-center gap-2">
                <SheetTitle>{typeTitle}</SheetTitle>
                <span className={isInvLinked ? "ol-badge ol-badge-accent py-0 text-[10px]" : "ol-badge py-0 text-[10px]"}>
                  {sourceLabel}
                </span>
              </div>
              <SheetDescription>查看流水完整字段、跨币种汇率与快捷操作</SheetDescription>
            </SheetHeader>

            <div className="mt-5 flex-1 space-y-4">
              {/* 主金额卡片 */}
              <div className="ol-metric-well space-y-2 p-4">
                <div className="flex items-center justify-between gap-2 text-xs text-muted-foreground">
                  <span>{isTransfer ? "划转金额" : isInc ? "收入金额" : "支出金额"}</span>
                  <span className="font-mono">{tx.currency}</span>
                </div>
                <div
                  className={`text-3xl font-bold tracking-[-0.02em] tabular-nums ${
                    isInc ? "text-income" : isTransfer ? "text-accent-ink" : "text-foreground"
                  }`}
                >
                  {isInc ? "+" : isTransfer ? "" : "−"}
                  {formatMaskedMoney(tx.amount, privacyHidden)}
                </div>
                {isTransfer && tx.to_amount ? (
                  <div className="space-y-1 border-t border-border pt-2 text-xs tabular-nums">
                    <div className="flex justify-between text-muted-foreground">
                      <span>实际入账 ({dstAcc?.currency ?? tx.currency})</span>
                      <span className="font-semibold text-foreground">
                        {formatMaskedMoney(tx.to_amount, privacyHidden)}
                      </span>
                    </div>
                    {tx.fx_rate_used && tx.fx_rate_used !== "1" && tx.fx_rate_used !== "1.00000000" ? (
                      <div className="flex justify-between text-muted-foreground">
                        <span>折算汇率</span>
                        <span className="font-mono text-foreground">
                          {trimTrailingZeros(tx.fx_rate_used, 6)}
                        </span>
                      </div>
                    ) : null}
                  </div>
                ) : null}
              </div>

              {/* 结构化明细 */}
              <div className="ol-metric-well divide-y divide-border px-4 text-xs">
                <div className="flex items-center justify-between gap-3 py-3">
                  <span className="shrink-0 text-muted-foreground">分类</span>
                  <span className="inline-flex min-w-0 items-center gap-1.5 font-medium text-foreground">
                    {!isTransfer ? (
                      <CategoryIcon icon={catInfo?.icon} className="h-3.5 w-3.5 shrink-0 text-accent-ink" />
                    ) : null}
                    <span className="truncate">
                      {isTransfer ? "账户划转" : (catInfo?.label ?? "未分类")}
                    </span>
                  </span>
                </div>

                <div className="flex items-center justify-between gap-3 py-3">
                  <span className="shrink-0 text-muted-foreground">{isTransfer ? "资金路径" : "账户"}</span>
                  <span className="truncate font-medium text-foreground">
                    {isTransfer
                      ? `${srcAcc?.name ?? "未知账户"} → ${dstAcc?.name ?? "目标账户"}`
                      : `${srcAcc?.name ?? "未知账户"} (${tx.currency})`}
                  </span>
                </div>

                <div className="flex items-center justify-between gap-3 py-3">
                  <span className="shrink-0 text-muted-foreground">发生时间</span>
                  <span className="font-mono text-foreground tabular-nums">
                    {formatLocalDateTime(tx.occurred_at)}
                  </span>
                </div>

                <div className="flex items-center justify-between gap-3 py-3">
                  <span className="shrink-0 text-muted-foreground">记录时间</span>
                  <span className="font-mono text-muted-foreground tabular-nums">
                    {formatLocalDateTime(tx.created_at)}
                  </span>
                </div>

                <div className="flex items-center justify-between gap-3 py-3">
                  <span className="shrink-0 text-muted-foreground">流水来源</span>
                  <span className="font-medium text-foreground">{sourceLabel}</span>
                </div>
              </div>

              {/* 完整备注 */}
              <div className="space-y-1.5">
                <div className="text-xs font-medium text-muted-foreground">备注</div>
                <div className="ol-metric-well min-h-[56px] whitespace-pre-wrap break-words px-3.5 py-2.5 text-xs leading-relaxed text-foreground">
                  {fullNote ?? <span className="text-muted-foreground">无备注说明</span>}
                </div>
              </div>

              {/* 标签 */}
              <div className="space-y-1.5">
                <div className="text-xs font-medium text-muted-foreground">标签（点击可筛选同类流水）</div>
                {visibleTags.length === 0 ? (
                  <p className="text-xs text-muted-foreground">未添加自定义标签</p>
                ) : (
                  <div className="flex flex-wrap gap-1.5">
                    {visibleTags.map((tag) => (
                      <button
                        key={tag}
                        type="button"
                        onClick={() => {
                          onClose();
                          onSelectTag(tag);
                        }}
                        className="ol-badge ol-badge-accent inline-flex items-center gap-1 py-1 text-xs transition-opacity hover:opacity-85"
                      >
                        <Hash className="h-3 w-3" aria-hidden="true" />
                        <span>{tag}</span>
                      </button>
                    ))}
                  </div>
                )}
              </div>

              {/* 投资联动流水禁止行内改删金额账户，引导前往投资页通过交易事件重放维护 */}
              {isInvLinked ? (
                <div className="ol-metric-well space-y-2 border-accent-border bg-accent-soft/50 p-3.5 text-xs">
                  <p className="leading-relaxed text-foreground">
                    此流水由投资事件自动联动生成，如需修改金额或账户请前往投资页编辑对应交易流水。
                  </p>
                  <Link
                    href="/investments"
                    onClick={onClose}
                    className="inline-flex items-center gap-1 font-semibold text-accent-ink hover:underline"
                  >
                    <span>前往投资持仓</span>
                    <ArrowRight className="h-3.5 w-3.5" aria-hidden="true" />
                  </Link>
                </div>
              ) : null}
            </div>

            {/* 底部操作栏：先关闭抽屉再弹出弹窗，避免嵌套 FocusTrap 冲突 */}
            <div className="mt-5 flex flex-wrap items-center justify-between gap-2 border-t border-border pt-4">
              <button
                type="button"
                onClick={() => {
                  const target = tx;
                  onClose();
                  onDelete(target);
                }}
                className="ol-tool-btn text-danger hover:border-danger-border hover:bg-danger-soft"
              >
                <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                <span>删除</span>
              </button>

              {!isInvLinked ? (
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={() => {
                      const target = tx;
                      onClose();
                      openQuickEntryModal({
                        mode: "ledger",
                        txType:
                          target.tx_type === "income" || target.tx_type === "transfer"
                            ? target.tx_type
                            : "expense",
                        accountId: target.account_id,
                        toAccountId: target.to_account_id,
                        categoryId: target.category_id,
                        amount: target.amount,
                        note: fullNote,
                        tags: visibleTags,
                      });
                    }}
                    className="ol-tool-btn"
                  >
                    <CopyPlus className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
                    <span>再来一笔</span>
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      const target = tx;
                      onClose();
                      onEdit(target);
                    }}
                    className="ol-tool-btn-primary"
                  >
                    <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>编辑</span>
                  </button>
                </div>
              ) : null}
            </div>
          </>
        ) : null}
      </SheetContent>
    </Sheet>
  );
}

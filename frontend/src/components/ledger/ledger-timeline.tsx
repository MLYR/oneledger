"use client";

import { useMemo, useRef } from "react";
import { ChevronLeft, ChevronRight, Pencil, Plus, ReceiptText, Trash2 } from "lucide-react";
import { openQuickEntryModal } from "@/components/layout/app-shell";
import { CategoryIcon } from "@/components/ui/category-icon";
import { EmptyState } from "@/components/ui/empty-state";
import type { CategoryTreeOut, TransactionOut } from "@/lib/api/ledger";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatMaskedMoney, formatTxSource } from "@/lib/format";
import { useGsapStagger } from "@/lib/motion";

const WEEKDAYS = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];

interface CategoryMeta {
  label: string;
  icon: string | null;
}

interface LedgerTimelineProps {
  transactions: TransactionOut[];
  loading: boolean;
  page: number;
  pageSize: number;
  total: number;
  onPageChange: (next: number) => void;
  accountNameMap: Map<string, string>;
  categories: CategoryTreeOut[];
  onEditTx: (tx: TransactionOut) => void;
  onDeleteTx: (tx: TransactionOut) => void;
  privacyHidden: boolean;
}

function formatLocalDay(iso: string): string {
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso.slice(0, 10);
  const y = dt.getFullYear();
  const m = String(dt.getMonth() + 1).padStart(2, "0");
  const d = String(dt.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

export function LedgerTimeline({
  transactions,
  loading,
  page,
  pageSize,
  total,
  onPageChange,
  accountNameMap,
  categories,
  onEditTx,
  onDeleteTx,
  privacyHidden,
}: LedgerTimelineProps) {
  const listRef = useRef<HTMLDivElement | null>(null);

  const catMap = useMemo(() => {
    const map = new Map<string, CategoryMeta>();
    for (const p of categories) {
      map.set(p.id, { label: p.name, icon: p.icon });
      for (const ch of p.children ?? []) {
        map.set(ch.id, { label: `${p.name} / ${ch.name}`, icon: ch.icon ?? p.icon });
      }
    }
    return map;
  }, [categories]);

  const frequentCats = useMemo(() => {
    const expRoots = categories.filter((c) => c.flow_type === "expense");
    const sorted = [...expRoots].sort((a, b) => (b.tx_count ?? 0) - (a.tx_count ?? 0));
    return sorted.slice(0, 8);
  }, [categories]);

  const dayGroups = useMemo(() => {
    const groups = new Map<string, { items: TransactionOut[]; exp: bigint; inc: bigint }>();
    for (const tx of transactions) {
      const day = formatLocalDay(tx.occurred_at);
      const entry = groups.get(day) ?? { items: [], exp: 0n, inc: 0n };
      entry.items.push(tx);
      if (tx.source !== "investment_link") {
        const amt = parseDecimalScaled(tx.amount) ?? 0n;
        if (tx.tx_type === "expense") entry.exp += amt;
        else if (tx.tx_type === "income") entry.inc += amt;
      }
      groups.set(day, entry);
    }
    return Array.from(groups.entries()).map(([day, val]) => {
      const dt = new Date(`${day}T00:00:00`);
      const wd = WEEKDAYS[dt.getDay()] ?? "";
      return {
        day,
        weekday: wd,
        items: val.items,
        expStr: formatScaledDecimal(val.exp, 2),
        incStr: formatScaledDecimal(val.inc, 2),
        hasExp: val.exp > 0n,
        hasInc: val.inc > 0n,
      };
    });
  }, [transactions]);

  useGsapStagger(listRef, "[data-day-group]", [transactions, page], {
    y: 12,
    duration: 0.38,
    stagger: 0.04,
  });

  const totalPages = Math.max(1, Math.ceil(total / pageSize));

  return (
    <div className="space-y-4">
      {/* Frequent Categories Quick-Entry Strip */}
      {frequentCats.length > 0 ? (
        <section className="ol-surface-card flex flex-wrap items-center gap-2 px-4 py-3">
          <span className="text-xs font-medium text-muted-foreground">高频快捷记一笔：</span>
          {frequentCats.map((cat) => (
            <button
              key={cat.id}
              type="button"
              onClick={() => openQuickEntryModal({ mode: "ledger", categoryId: cat.id })}
              className="inline-flex items-center gap-1.5 rounded-full border border-border bg-surface-subtle px-2.5 py-1 text-xs font-medium text-foreground transition-colors hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink"
            >
              <CategoryIcon icon={cat.icon} className="h-3.5 w-3.5 text-accent-ink" />
              <span>{cat.name}</span>
              <Plus className="h-3 w-3 opacity-60" aria-hidden="true" />
            </button>
          ))}
        </section>
      ) : null}

      {/* Daily-Grouped Timeline */}
      <section className="ol-surface-card p-5">
        <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
          <h2 className="text-[15.5px] font-bold text-foreground">账单时间轴</h2>
          {total > pageSize ? (
            <div className="flex items-center gap-1.5 text-xs tabular-nums">
              <button
                type="button"
                disabled={page <= 1}
                onClick={() => onPageChange(page - 1)}
                className="ol-tool-btn h-8 px-2"
              >
                <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
                <span>上一页</span>
              </button>
              <span className="px-2 text-muted-foreground">
                第 {page} / {totalPages} 页
              </span>
              <button
                type="button"
                disabled={page >= totalPages}
                onClick={() => onPageChange(page + 1)}
                className="ol-tool-btn h-8 px-2"
              >
                <span>下一页</span>
                <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
              </button>
            </div>
          ) : null}
        </div>

        {loading && transactions.length === 0 ? (
          <div className="flex items-center justify-center gap-3 py-10 text-xs text-muted-foreground">
            <span className="uif-loader-glow" aria-hidden="true" />
            <span>正在加载账单流水...</span>
          </div>
        ) : dayGroups.length === 0 ? (
          <EmptyState
            icon={ReceiptText}
            title="暂无符合条件的流水"
            description="点击右上角「记一笔」或调整上方筛选条件查看历史记录。"
            compact
          />
        ) : (
          <div ref={listRef} className="space-y-4">
            {dayGroups.map((grp) => (
              <div key={grp.day} data-day-group className="overflow-hidden rounded-[var(--radius)] border border-border">
                <div className="flex flex-wrap items-center justify-between gap-2 bg-surface-subtle/80 px-4 py-2 text-xs tabular-nums">
                  <div className="flex items-center gap-2">
                    <span className="font-mono font-bold text-foreground">{grp.day}</span>
                    <span className="text-muted-foreground">{grp.weekday}</span>
                    <span className="ol-badge">{grp.items.length} 笔</span>
                  </div>
                  <div className="flex items-center gap-3 text-[11.5px]">
                    {grp.hasExp ? (
                      <span className="text-muted-foreground">
                        支出{" "}
                        <strong className="text-foreground">
                          {formatMaskedMoney(grp.expStr, privacyHidden)}
                        </strong>
                      </span>
                    ) : null}
                    {grp.hasInc ? (
                      <span className="text-muted-foreground">
                        收入{" "}
                        <strong className="text-income">
                          {formatMaskedMoney(grp.incStr, privacyHidden)}
                        </strong>
                      </span>
                    ) : null}
                  </div>
                </div>

                <div className="divide-y divide-border bg-surface">
                  {grp.items.map((tx) => {
                    const accName = accountNameMap.get(tx.account_id) ?? "未知账户";
                    const toAccName = tx.to_account_id ? accountNameMap.get(tx.to_account_id) : null;
                    const catInfo = tx.category_id ? catMap.get(tx.category_id) : null;
                    const isInc = tx.tx_type === "income";
                    const isTransfer = tx.tx_type === "transfer";
                    const isInvLinked = tx.source === "investment_link";
                    const sourceLabel = formatTxSource(tx.source);

                    return (
                      <div
                        key={tx.id}
                        className="group flex flex-wrap items-center justify-between gap-3 px-4 py-2.5 text-xs transition-colors hover:bg-surface-subtle/40"
                      >
                        <div className="flex min-w-0 items-center gap-2.5">
                          <span className="grid h-8 w-8 shrink-0 place-items-center rounded-[var(--radius-sm)] border border-border bg-surface-subtle text-accent-ink">
                            <CategoryIcon icon={catInfo?.icon} className="h-4 w-4" />
                          </span>
                          <div className="min-w-0">
                            <div className="flex flex-wrap items-center gap-1.5">
                              <span className="truncate font-semibold text-foreground">
                                {isTransfer
                                  ? `${accName} → ${toAccName ?? "目标账户"}`
                                  : (catInfo?.label ?? "未分类")}
                              </span>
                              {isInvLinked ? (
                                <span className="ol-badge ol-badge-accent">投资联动</span>
                              ) : null}
                              {tx.note ? (
                                <span className="truncate text-muted-foreground">· {tx.note}</span>
                              ) : null}
                            </div>
                            <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                              {accName} ·{" "}
                              {new Date(tx.occurred_at).toLocaleTimeString("zh-CN", {
                                hour: "2-digit",
                                minute: "2-digit",
                                hour12: false,
                              })}
                              {sourceLabel && !isInvLinked ? ` · ${sourceLabel}` : ""}
                            </div>
                          </div>
                        </div>

                        <div className="flex shrink-0 items-center gap-2">
                          <span
                            className={`text-sm font-bold tabular-nums ${
                              isInc
                                ? "text-income"
                                : isTransfer
                                  ? "text-accent-ink"
                                  : "text-foreground"
                            }`}
                          >
                            {isInc ? "+" : isTransfer ? "" : "-"}
                            {formatMaskedMoney(tx.amount, privacyHidden)} {tx.currency}
                          </span>
                          <div className="flex items-center gap-1 opacity-0 transition-opacity group-hover:opacity-100 group-focus-within:opacity-100">
                            {!isInvLinked ? (
                              <button
                                type="button"
                                aria-label="编辑流水"
                                title="编辑流水"
                                onClick={() => onEditTx(tx)}
                                className="inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] text-muted-foreground transition-colors hover:bg-surface-subtle hover:text-foreground"
                              >
                                <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                              </button>
                            ) : null}
                            <button
                              type="button"
                              aria-label="删除流水"
                              title="删除流水"
                              onClick={() => onDeleteTx(tx)}
                              className="inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] text-muted-foreground transition-colors hover:bg-danger-soft hover:text-danger"
                            >
                              <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                            </button>
                          </div>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}

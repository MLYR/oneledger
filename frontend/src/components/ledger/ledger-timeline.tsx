"use client";
// 账单时间轴面板：按本地自然日分组展示流水、支持内部独立滚动、单日汇总、快捷操作及分页回顶。

import { useEffect, useMemo, useRef } from "react";
import {
  ChevronLeft,
  ChevronRight,
  ChevronsLeft,
  ChevronsRight,
  CopyPlus,
  Hash,
  Pencil,
  ReceiptText,
  Trash2,
} from "lucide-react";
import { openQuickEntryModal } from "@/components/layout/app-shell";
import { CategoryIcon } from "@/components/ui/category-icon";
import { EmptyState } from "@/components/ui/empty-state";
import type { CategoryTreeOut, TransactionOut } from "@/lib/api/ledger";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatLocalDate, formatMaskedMoney, formatTxSource } from "@/lib/format";
import { animatePanelReveal } from "@/lib/motion";
import { cn } from "@/lib/utils";

const WEEKDAYS = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];
const INTERNAL_TAGS = new Set(["transfer", "recurring"]);
const PAGE_SIZE_OPTIONS = [20, 30, 50] as const;

interface CategoryMeta {
  label: string;
  leafName: string;
  icon: string | null;
}

interface LedgerTimelineProps {
  className?: string;
  transactions: TransactionOut[];
  loading: boolean;
  page: number;
  pageSize: number;
  total: number;
  scopeIsMonth: boolean;
  onShowAllHistory: () => void;
  onPageChange: (next: number) => void;
  onPageSizeChange: (nextSize: number) => void;
  accountNameMap: Map<string, string>;
  categories: CategoryTreeOut[];
  onSelectTx: (tx: TransactionOut) => void;
  onEditTx: (tx: TransactionOut) => void;
  onDeleteTx: (tx: TransactionOut) => void;
  onSelectTag: (tag: string) => void;
  privacyHidden: boolean;
}

// 清理周期账单固定前缀及与叶子分类完全重复的备注，减少时间轴视觉噪声
function cleanDisplayNote(
  note: string | null | undefined,
  leafName: string | undefined,
  isRecurring: boolean,
): string | null {
  if (!note) return null;
  let cleaned = note.trim();
  if (isRecurring && cleaned.startsWith("[周期账单]")) {
    cleaned = cleaned.replace(/^\[周期账单\]\s*/, "").trim();
  }
  if (!cleaned || (leafName && cleaned === leafName.trim())) return null;
  return cleaned;
}

function buildPageNumbers(current: number, totalPages: number): (number | "...")[] {
  if (totalPages <= 7) return Array.from({ length: totalPages }, (_, i) => i + 1);
  const pages = new Set<number>([1, totalPages, current - 1, current, current + 1]);
  const sorted = Array.from(pages).filter((p) => p >= 1 && p <= totalPages).sort((a, b) => a - b);
  const out: (number | "...")[] = [];
  for (let i = 0; i < sorted.length; i += 1) {
    if (i > 0 && sorted[i] - sorted[i - 1] > 1) out.push("...");
    out.push(sorted[i]);
  }
  return out;
}

export function LedgerTimeline({
  className,
  transactions,
  loading,
  page,
  pageSize,
  total,
  scopeIsMonth,
  onShowAllHistory,
  onPageChange,
  onPageSizeChange,
  accountNameMap,
  categories,
  onSelectTx,
  onEditTx,
  onDeleteTx,
  onSelectTag,
  privacyHidden,
}: LedgerTimelineProps) {
  const sectionRef = useRef<HTMLElement | null>(null);
  const listRef = useRef<HTMLDivElement | null>(null);

  const catMap = useMemo(() => {
    const map = new Map<string, CategoryMeta>();
    for (const p of categories) {
      map.set(p.id, { label: p.name, leafName: p.name, icon: p.icon });
      for (const ch of p.children ?? []) {
        map.set(ch.id, { label: `${p.name} / ${ch.name}`, leafName: ch.name, icon: ch.icon ?? p.icon });
      }
    }
    return map;
  }, [categories]);

  const dayGroups = useMemo(() => {
    const groups = new Map<string, { items: TransactionOut[]; exp: bigint; inc: bigint }>();
    for (const tx of transactions) {
      const day = formatLocalDate(tx.occurred_at);
      const entry = groups.get(day) ?? { items: [], exp: 0n, inc: 0n };
      entry.items.push(tx);
      // 排除投资联动流水（investment_link），避免买卖扣款污染每日消费/收入汇总
      if (tx.source !== "investment_link") {
        const amt = parseDecimalScaled(tx.amount) ?? 0n;
        if (tx.tx_type === "expense") entry.exp += amt;
        else if (tx.tx_type === "income") entry.inc += amt;
      }
      groups.set(day, entry);
    }
    return Array.from(groups.entries()).map(([day, val]) => ({
      day,
      weekday: WEEKDAYS[new Date(`${day}T00:00:00`).getDay()] ?? "",
      items: val.items,
      expStr: formatScaledDecimal(val.exp, 2),
      incStr: formatScaledDecimal(val.inc, 2),
      hasExp: val.exp > 0n,
      hasInc: val.inc > 0n,
    }));
  }, [transactions]);

  useEffect(() => {
    animatePanelReveal(listRef.current);
  }, [transactions, page]);

  const totalPages = Math.max(1, Math.ceil(total / pageSize));
  const startIdx = total === 0 ? 0 : (page - 1) * pageSize + 1;
  const endIdx = Math.min(total, page * pageSize);
  const pageNumbers = useMemo(() => buildPageNumbers(page, totalPages), [page, totalPages]);

  function handleJumpPage(next: number) {
    const bounded = Math.max(1, Math.min(totalPages, next));
    if (bounded === page) return;
    onPageChange(bounded);
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const listEl = listRef.current;
    // 桌面端等高双栏启用内部独立滚动时仅滚动列表容器；窄窗回退至整卡回顶
    if (listEl && listEl.scrollHeight > listEl.clientHeight) {
      listEl.scrollTo({ top: 0, behavior: reduced ? "auto" : "smooth" });
    } else {
      sectionRef.current?.scrollIntoView({ behavior: reduced ? "auto" : "smooth", block: "start" });
    }
  }

  return (
    <section ref={sectionRef} className={cn("ol-surface-card flex flex-col p-5", className)}>
      <div className="mb-3 flex shrink-0 flex-wrap items-center justify-between gap-2">
        <div className="flex flex-wrap items-center gap-2">
          <h2 className="text-[15.5px] font-bold text-foreground">账单时间轴</h2>
          {total > 0 ? (
            <span className="text-xs text-muted-foreground tabular-nums">
              第 {startIdx}–{endIdx} / 共 {total} 笔
            </span>
          ) : null}
        </div>
        <div className="flex items-center gap-1 text-[11px]">
          <span className="mr-1 text-muted-foreground">每页</span>
          {PAGE_SIZE_OPTIONS.map((sz) => (
            <button
              key={sz}
              type="button"
              aria-pressed={pageSize === sz}
              onClick={() => onPageSizeChange(sz)}
              className={`rounded-full border px-2 py-0.5 font-medium tabular-nums transition-colors ${
                pageSize === sz
                  ? "border-accent-border bg-accent-soft text-accent-ink"
                  : "border-border bg-surface-subtle text-muted-foreground hover:text-foreground"
              }`}
            >
              {sz}
            </button>
          ))}
        </div>
      </div>

      {loading && transactions.length === 0 ? (
        <div className="flex flex-1 items-center justify-center gap-3 py-10 text-xs text-muted-foreground">
          <span className="uif-loader-glow" aria-hidden="true" />
          <span>正在加载账单流水...</span>
        </div>
      ) : dayGroups.length === 0 ? (
        <div className="flex flex-1 items-center justify-center">
          <EmptyState
            icon={ReceiptText}
            title={scopeIsMonth ? "该月份暂无符合条件的流水" : "暂无符合条件的流水"}
            description={
              scopeIsMonth
                ? "可以切换月份、重置筛选，或点击下方按钮查看全部历史记录。"
                : "点击右上角「记一笔」或调整上方筛选条件。"
            }
            action={
              scopeIsMonth ? (
                <button type="button" onClick={onShowAllHistory} className="ol-tool-btn">
                  查看全部历史
                </button>
              ) : undefined
            }
            compact
          />
        </div>
      ) : (
        <div ref={listRef} className="space-y-3.5 lg:min-h-0 lg:flex-1 lg:overflow-y-auto lg:pr-1">
          {/* 桌面端配合 8:4 等高双栏开启内部独立滚动条（lg:min-h-0 防止 flex 子项撑爆父高度） */}
          {dayGroups.map((grp) => (
            <div key={grp.day} data-day-group className="overflow-hidden rounded-[var(--radius)] border border-border">
              <div className="flex flex-wrap items-center justify-between gap-2 bg-surface-subtle/80 px-4 py-2 text-xs tabular-nums">
                <div className="flex items-center gap-2">
                  <span className="font-mono font-bold text-foreground">{grp.day}</span>
                  <span className="text-muted-foreground">{grp.weekday}</span>
                  <span className="ol-badge py-0 text-[10px]">{grp.items.length} 笔</span>
                </div>
                <div className="flex items-center gap-3 text-[11.5px]">
                  {grp.hasExp ? (
                    <span className="text-muted-foreground">
                      支出 <strong className="text-foreground">{formatMaskedMoney(grp.expStr, privacyHidden)}</strong>
                    </span>
                  ) : null}
                  {grp.hasInc ? (
                    <span className="text-muted-foreground">
                      收入 <strong className="text-income">{formatMaskedMoney(grp.incStr, privacyHidden)}</strong>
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
                  const isRecurring = tx.source === "recurring";
                  const sourceLabel = formatTxSource(tx.source);
                  const displayNote = cleanDisplayNote(tx.note, catInfo?.leafName, isRecurring);
                  const visibleTags = (tx.tags ?? []).filter((t) => t && !INTERNAL_TAGS.has(t));

                  return (
                    <div
                      key={tx.id}
                      role="button"
                      tabIndex={0}
                      onClick={() => onSelectTx(tx)}
                      onKeyDown={(e) => {
                        if (e.key === "Enter" || e.key === " ") {
                          e.preventDefault();
                          onSelectTx(tx);
                        }
                      }}
                      aria-label={`查看 ${isTransfer ? "转账" : catInfo?.label ?? "未分类"} ${tx.amount} ${tx.currency} 详情`}
                      className="group flex cursor-pointer items-center justify-between gap-3 px-4 py-2.5 text-xs transition-colors hover:bg-surface-subtle/50 focus-visible:bg-surface-subtle/50"
                    >
                      <div className="flex min-w-0 items-center gap-2.5">
                        <span className="grid h-8 w-8 shrink-0 place-items-center rounded-[var(--radius-sm)] border border-border bg-surface-subtle text-accent-ink">
                          <CategoryIcon icon={catInfo?.icon} className="h-4 w-4" />
                        </span>
                        <div className="min-w-0">
                          <div className="flex flex-wrap items-center gap-1.5">
                            <span className="truncate font-semibold text-foreground">
                              {isTransfer ? `${accName} → ${toAccName ?? "目标账户"}` : (catInfo?.label ?? "未分类")}
                            </span>
                            {isInvLinked ? (
                              <span className="ol-badge ol-badge-accent py-0 text-[10px]">投资联动</span>
                            ) : isRecurring ? (
                              <span className="ol-badge py-0 text-[10px]">周期</span>
                            ) : null}
                            {displayNote ? <span className="truncate text-muted-foreground">· {displayNote}</span> : null}
                          </div>
                          <div className="mt-0.5 flex flex-wrap items-center gap-1.5 text-[11px] text-muted-foreground tabular-nums">
                            <span>
                              {accName} ·{" "}
                              {new Date(tx.occurred_at).toLocaleTimeString("zh-CN", {
                                hour: "2-digit",
                                minute: "2-digit",
                                hour12: false,
                              })}
                              {sourceLabel && !isInvLinked && !isRecurring ? ` · ${sourceLabel}` : ""}
                            </span>
                            {visibleTags.map((tag) => (
                              <button
                                key={tag}
                                type="button"
                                onClick={(e) => { e.stopPropagation(); onSelectTag(tag); }}
                                className="inline-flex items-center gap-0.5 rounded-full border border-border bg-surface-subtle px-1.5 py-0 text-[10px] text-muted-foreground transition-colors hover:border-accent-border hover:bg-accent-soft hover:text-accent-ink"
                              >
                                <Hash className="h-2.5 w-2.5" aria-hidden="true" />
                                <span>{tag}</span>
                              </button>
                            ))}
                          </div>
                        </div>
                      </div>

                      <div className="flex shrink-0 items-center gap-2">
                        <div className="hidden items-center gap-0.5 group-hover:inline-flex group-focus-within:inline-flex">
                          {!isInvLinked ? (
                            <>
                              <button
                                type="button"
                                aria-label="再来一笔"
                                title="复制此笔再记一笔"
                                onClick={(e) => {
                                  e.stopPropagation();
                                  openQuickEntryModal({
                                    mode: "ledger",
                                    txType: tx.tx_type === "income" || tx.tx_type === "transfer" ? tx.tx_type : "expense",
                                    accountId: tx.account_id,
                                    toAccountId: tx.to_account_id,
                                    categoryId: tx.category_id,
                                    amount: tx.amount,
                                    note: displayNote,
                                    tags: visibleTags,
                                  });
                                }}
                                className="inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] text-muted-foreground transition-colors hover:bg-surface-hover hover:text-accent-ink"
                              >
                                <CopyPlus className="h-3.5 w-3.5" aria-hidden="true" />
                              </button>
                              <button
                                type="button"
                                aria-label="编辑流水"
                                title="编辑流水"
                                onClick={(e) => { e.stopPropagation(); onEditTx(tx); }}
                                className="inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] text-muted-foreground transition-colors hover:bg-surface-hover hover:text-foreground"
                              >
                                <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                              </button>
                            </>
                          ) : null}
                          <button
                            type="button"
                            aria-label="删除流水"
                            title="删除流水"
                            onClick={(e) => { e.stopPropagation(); onDeleteTx(tx); }}
                            className="inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] text-muted-foreground transition-colors hover:bg-danger-soft hover:text-danger"
                          >
                            <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                          </button>
                        </div>

                        <span className={`text-sm font-bold tabular-nums ${isInc ? "text-income" : isTransfer ? "text-accent-ink" : "text-foreground"}`}>
                          {isInc ? "+" : isTransfer ? "" : "-"}
                          {formatMaskedMoney(tx.amount, privacyHidden)} {tx.currency}
                        </span>
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          ))}
        </div>
      )}

      {totalPages > 1 ? (
        <nav aria-label="账单分页" className="mt-4 flex shrink-0 flex-wrap items-center justify-between gap-3 border-t border-border pt-4 text-xs tabular-nums">
          <span className="text-muted-foreground">
            显示第 <strong className="text-foreground">{startIdx}–{endIdx}</strong> 笔，共{" "}
            <strong className="text-foreground">{total}</strong> 笔
          </span>
          <div className="flex flex-wrap items-center gap-1">
            <button type="button" disabled={page <= 1} aria-label="首页" onClick={() => handleJumpPage(1)} className="ol-tool-btn h-8 w-8 px-0 disabled:opacity-40">
              <ChevronsLeft className="h-3.5 w-3.5" aria-hidden="true" />
            </button>
            <button type="button" disabled={page <= 1} aria-label="上一页" onClick={() => handleJumpPage(page - 1)} className="ol-tool-btn h-8 px-2 disabled:opacity-40">
              <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
              <span>上一页</span>
            </button>
            {pageNumbers.map((item, idx) =>
              item === "..." ? (
                <span key={`el-${idx}`} className="px-1.5 text-muted-foreground">…</span>
              ) : (
                <button
                  key={item}
                  type="button"
                  aria-current={item === page ? "page" : undefined}
                  onClick={() => handleJumpPage(item)}
                  className={`inline-flex h-8 min-w-[32px] items-center justify-center rounded-full border px-2 text-xs font-medium transition-colors ${
                    item === page
                      ? "border-accent-border bg-accent-soft font-bold text-accent-ink"
                      : "border-border bg-surface text-muted-foreground hover:bg-surface-hover hover:text-foreground"
                  }`}
                >
                  {item}
                </button>
              ),
            )}
            <button type="button" disabled={page >= totalPages} aria-label="下一页" onClick={() => handleJumpPage(page + 1)} className="ol-tool-btn h-8 px-2 disabled:opacity-40">
              <span>下一页</span>
              <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
            </button>
            <button type="button" disabled={page >= totalPages} aria-label="末页" onClick={() => handleJumpPage(totalPages)} className="ol-tool-btn h-8 w-8 px-0 disabled:opacity-40">
              <ChevronsRight className="h-3.5 w-3.5" aria-hidden="true" />
            </button>
          </div>
        </nav>
      ) : null}
    </section>
  );
}

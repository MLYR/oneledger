"use client";
// 周期自动记账规则管理面板：汇总固定现金流估算，支持启停、编辑、删除与手动触发记一笔。

import { useCallback, useEffect, useMemo, useState } from "react";
import { CalendarClock, Pencil, Play, Plus, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { openQuickEntryModal } from "@/components/layout/app-shell";
import {
  LedgerRecurringDialog,
  describeCron,
} from "@/components/ledger/ledger-recurring-dialog";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { EmptyState } from "@/components/ui/empty-state";
import { ApiError } from "@/lib/api/client";
import {
  type AccountOut,
  type CategoryTreeOut,
  type RecurringRuleOut,
  deleteRecurringRule,
  listRecurringRules,
  updateRecurringRule,
} from "@/lib/api/ledger";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import { formatLocalDateTime, formatMaskedMoney, isZeroAmount } from "@/lib/format";

interface LedgerRecurringPanelProps {
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  privacyHidden: boolean;
  onChanged?: () => void;
}

// 粗略折算 Cron 表达式的月度触发次数（每日按 30 次、每周按 4 次、每月按 1 次）
function estimateMonthlyMultiplier(cronExpr: string): bigint {
  const parts = cronExpr.trim().split(/\s+/);
  if (parts.length !== 5) return 1n;
  const [, , dom, , dow] = parts;
  if (dom === "*" && dow === "*") return 30n;
  if (dom === "*" && dow !== "*") return 4n;
  return 1n;
}

function computeDueDays(iso: string): number | null {
  const now = new Date();
  const target = new Date(iso);
  if (Number.isNaN(target.getTime())) return null;
  const startToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  const startTarget = new Date(target.getFullYear(), target.getMonth(), target.getDate()).getTime();
  return Math.round((startTarget - startToday) / 86_400_000);
}

export function LedgerRecurringPanel({
  accounts,
  categories,
  privacyHidden,
  onChanged,
}: LedgerRecurringPanelProps) {
  const [rules, setRules] = useState<RecurringRuleOut[]>([]);
  const [loading, setLoading] = useState(true);
  const [modalOpen, setModalOpen] = useState(false);
  const [editingRule, setEditingRule] = useState<RecurringRuleOut | null>(null);
  const [deletingRule, setDeletingRule] = useState<RecurringRuleOut | null>(null);
  const [deleteBusy, setDeleteBusy] = useState(false);

  const loadRules = useCallback(async () => {
    setLoading(true);
    try {
      setRules(await listRecurringRules());
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "加载周期账单失败");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadRules();
  }, [loadRules]);

  const accountNameMap = useMemo(
    () => new Map(accounts.map((a) => [a.id, a.name])),
    [accounts],
  );
  const catNameMap = useMemo(() => {
    const map = new Map<string, string>();
    for (const p of categories) {
      map.set(p.id, p.name);
      for (const ch of p.children ?? []) map.set(ch.id, `${p.name} / ${ch.name}`);
    }
    return map;
  }, [categories]);

  const summary = useMemo(() => {
    let activeCount = 0;
    let dueSoonCount = 0;
    let monthlyExpense = 0n;
    let monthlyIncome = 0n;
    for (const r of rules) {
      if (!r.is_active) continue;
      activeCount += 1;
      const dueDays = computeDueDays(r.next_run_at);
      if (dueDays !== null && dueDays <= 7) dueSoonCount += 1;
      const amt = parseDecimalScaled(r.amount) ?? 0n;
      const mult = estimateMonthlyMultiplier(r.cron_expr);
      if (r.tx_type === "expense") monthlyExpense += amt * mult;
      else if (r.tx_type === "income") monthlyIncome += amt * mult;
    }
    return {
      activeCount,
      dueSoonCount,
      monthlyExpenseStr: formatScaledDecimal(monthlyExpense, 2),
      monthlyIncomeStr: formatScaledDecimal(monthlyIncome, 2),
    };
  }, [rules]);

  async function toggleActive(rule: RecurringRuleOut) {
    try {
      await updateRecurringRule(rule.id, { is_active: !rule.is_active });
      toast.success(!rule.is_active ? `已启用「${rule.name}」` : `已暂停「${rule.name}」`);
      await loadRules();
      onChanged?.();
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "切换状态失败");
    }
  }

  async function confirmDelete() {
    if (!deletingRule) return;
    setDeleteBusy(true);
    try {
      await deleteRecurringRule(deletingRule.id);
      toast.success(`已删除周期规则「${deletingRule.name}」`);
      setDeletingRule(null);
      await loadRules();
      onChanged?.();
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "删除周期规则失败");
      setDeletingRule(null);
    } finally {
      setDeleteBusy(false);
    }
  }

  return (
    <section className="space-y-4">
      {/* 固定现金流摘要 */}
      <div className="grid grid-cols-1 gap-3.5 sm:grid-cols-3">
        <div className="ol-surface-card p-4">
          <div className="text-xs text-muted-foreground">启用规则 / 近 7 日待执行</div>
          <div className="mt-1.5 flex items-baseline gap-2 tabular-nums">
            <span className="text-xl font-bold text-foreground">{summary.activeCount} 条</span>
            {summary.dueSoonCount > 0 ? (
              <span className="ol-badge ol-badge-warn py-0 text-[10px]">
                {summary.dueSoonCount} 笔即将执行
              </span>
            ) : (
              <span className="text-xs text-muted-foreground">近期无待执行</span>
            )}
          </div>
        </div>
        <div className="ol-surface-card p-4">
          <div className="text-xs text-muted-foreground">月度固定支出估算</div>
          <div className="mt-1.5 text-xl font-bold text-foreground tabular-nums">
            {isZeroAmount(summary.monthlyExpenseStr) || privacyHidden ? "" : "−"}
            {formatMaskedMoney(summary.monthlyExpenseStr, privacyHidden)}
          </div>
        </div>
        <div className="ol-surface-card p-4">
          <div className="text-xs text-muted-foreground">月度固定收入估算</div>
          <div
            className={`mt-1.5 text-xl font-bold tabular-nums ${
              isZeroAmount(summary.monthlyIncomeStr) ? "text-foreground" : "text-income"
            }`}
          >
            {isZeroAmount(summary.monthlyIncomeStr) || privacyHidden ? "" : "+"}
            {formatMaskedMoney(summary.monthlyIncomeStr, privacyHidden)}
          </div>
        </div>
      </div>

      <div className="ol-surface-card space-y-4 p-5">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-[15.5px] font-bold text-foreground">周期自动记账规则</h2>
            <p className="mt-0.5 text-xs text-muted-foreground">
              管理房租、水电、会员订阅、固定转账与发薪规则；支持手动「立即记一笔」安全核对入账
            </p>
          </div>
          <button
            type="button"
            onClick={() => {
              setEditingRule(null);
              setModalOpen(true);
            }}
            className="ol-tool-btn-primary"
          >
            <Plus className="h-3.5 w-3.5" aria-hidden="true" />
            <span>新增周期账单</span>
          </button>
        </div>

        {loading ? (
          <div className="py-8 text-center text-xs text-muted-foreground">正在加载周期规则...</div>
        ) : rules.length === 0 ? (
          <EmptyState
            icon={CalendarClock}
            title="尚未设置任何周期账单"
            description="添加每月房租、话费或固定发薪规则，系统将按 Cron 周期自动执行并提前预警。"
            compact
          />
        ) : (
          <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
            {rules.map((r) => {
              const isInc = r.tx_type === "income";
              const isTransfer = r.tx_type === "transfer";
              const dueDays = computeDueDays(r.next_run_at);
              const dueLabel =
                dueDays === null
                  ? ""
                  : dueDays <= 0
                    ? "今天"
                    : dueDays === 1
                      ? "明天"
                      : `${dueDays} 天后`;
              const fromName = accountNameMap.get(r.account_id) ?? "未知账户";
              const toName = r.to_account_id ? accountNameMap.get(r.to_account_id) : null;

              return (
                <div
                  key={r.id}
                  className={`ol-metric-well flex flex-col justify-between gap-3 p-4 text-xs ${
                    r.is_active ? "" : "opacity-65"
                  }`}
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0 space-y-1">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="truncate text-sm font-bold text-foreground">{r.name}</span>
                        <span className="ol-badge py-0 text-[10px]">
                          {isTransfer ? "转账" : isInc ? "收入" : "支出"}
                        </span>
                        <span className={r.is_active ? "ol-badge ol-badge-ok py-0 text-[10px]" : "ol-badge py-0 text-[10px]"}>
                          {r.is_active ? "启用中" : "已暂停"}
                        </span>
                      </div>
                      <div className="text-muted-foreground">
                        {isTransfer ? `${fromName} → ${toName ?? "目标账户"}` : fromName}
                        {!isTransfer && r.category_id ? ` · ${catNameMap.get(r.category_id) ?? "未分类"}` : ""} ·{" "}
                        {describeCron(r.cron_expr)}
                      </div>
                      <div className="flex flex-wrap items-center gap-2 text-[11px] text-muted-foreground tabular-nums">
                        <span>下次：{formatLocalDateTime(r.next_run_at)}</span>
                        {r.is_active && dueLabel ? (
                          <span className={dueDays !== null && dueDays <= 3 ? "ol-badge ol-badge-warn py-0 text-[10px]" : "ol-badge py-0 text-[10px]"}>
                            {dueLabel}
                          </span>
                        ) : null}
                      </div>
                    </div>

                    <span
                      className={`shrink-0 text-sm font-bold tabular-nums ${
                        isInc ? "text-income" : isTransfer ? "text-accent-ink" : "text-foreground"
                      }`}
                    >
                      {isInc ? "+" : isTransfer ? "" : "-"}
                      {formatMaskedMoney(r.amount, privacyHidden)} {r.currency}
                    </span>
                  </div>

                  <div className="flex flex-wrap items-center justify-end gap-1.5 border-t border-border pt-2.5">
                    <button
                      type="button"
                      // 唤起预填极速记账弹窗供人工核对后入账，避免直接绕过确认写库
                      onClick={() =>
                        openQuickEntryModal({
                          mode: "ledger",
                          txType:
                            r.tx_type === "income" || r.tx_type === "transfer"
                              ? r.tx_type
                              : "expense",
                          accountId: r.account_id,
                          toAccountId: r.to_account_id,
                          categoryId: r.category_id,
                          amount: r.amount,
                          note: r.name,
                          tags: ["recurring"],
                        })
                      }
                      className="ol-tool-btn h-7 px-2.5 text-[11px] text-accent-ink"
                    >
                      <Play className="h-3 w-3" aria-hidden="true" />
                      <span>立即记一笔</span>
                    </button>
                    <button
                      type="button"
                      onClick={() => void toggleActive(r)}
                      className="ol-tool-btn h-7 px-2.5 text-[11px]"
                    >
                      {r.is_active ? "暂停" : "启用"}
                    </button>
                    <button
                      type="button"
                      aria-label={`编辑规则 ${r.name}`}
                      onClick={() => {
                        setEditingRule(r);
                        setModalOpen(true);
                      }}
                      className="rounded-[var(--radius-sm)] p-1.5 text-muted-foreground hover:bg-surface hover:text-foreground"
                    >
                      <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                    <button
                      type="button"
                      aria-label={`删除规则 ${r.name}`}
                      onClick={() => setDeletingRule(r)}
                      className="rounded-[var(--radius-sm)] p-1.5 text-muted-foreground hover:bg-danger-soft hover:text-danger"
                    >
                      <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      <LedgerRecurringDialog
        open={modalOpen}
        editingRule={editingRule}
        accounts={accounts}
        categories={categories}
        onClose={() => setModalOpen(false)}
        onSaved={() => {
          void loadRules();
          onChanged?.();
        }}
      />

      <ConfirmDialog
        open={Boolean(deletingRule)}
        title="确认删除该周期规则？"
        description={
          deletingRule
            ? `删除「${deletingRule.name}」后将不再按周期自动生成记账流水，历史已生成流水保留。`
            : ""
        }
        confirmLabel="确认删除"
        variant="danger"
        busy={deleteBusy}
        onCancel={() => !deleteBusy && setDeletingRule(null)}
        onConfirm={() => void confirmDelete()}
      />
    </section>
  );
}

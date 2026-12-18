"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { CalendarClock, Pencil, Plus, Trash2 } from "lucide-react";
import { toast } from "sonner";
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
import { formatLocalDateTime, formatMaskedMoney } from "@/lib/format";

interface LedgerRecurringPanelProps {
  accounts: AccountOut[];
  categories: CategoryTreeOut[];
  privacyHidden: boolean;
}

export function LedgerRecurringPanel({
  accounts,
  categories,
  privacyHidden,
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
      const res = await listRecurringRules();
      setRules(res);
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

  async function toggleActive(rule: RecurringRuleOut) {
    try {
      await updateRecurringRule(rule.id, { is_active: !rule.is_active });
      toast.success(!rule.is_active ? `已启用「${rule.name}」` : `已暂停「${rule.name}」`);
      await loadRules();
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
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : "删除周期规则失败");
      setDeletingRule(null);
    } finally {
      setDeleteBusy(false);
    }
  }

  return (
    <section className="ol-surface-card space-y-4 p-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-[15.5px] font-bold text-foreground">周期自动记账规则</h2>
          <p className="mt-0.5 text-xs text-muted-foreground">
            管理房租、水电、会员订阅与固定工资等周期性收支，到期自动记账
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
          description="添加每月房租、话费或固定发薪规则，系统将按 Cron 周期自动执行并提前 3 天在总览预警。"
          compact
        />
      ) : (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
          {rules.map((r) => {
            const isInc = r.tx_type === "income";
            return (
              <div
                key={r.id}
                className={`ol-metric-well flex items-center justify-between gap-3 p-3.5 text-xs ${
                  r.is_active ? "" : "opacity-65"
                }`}
              >
                <div className="min-w-0 space-y-1">
                  <div className="flex flex-wrap items-center gap-1.5">
                    <span className="truncate text-sm font-bold text-foreground">{r.name}</span>
                    <span className={r.is_active ? "ol-badge ol-badge-ok" : "ol-badge"}>
                      {r.is_active ? "启用中" : "已暂停"}
                    </span>
                  </div>
                  <div className="text-muted-foreground">
                    {accountNameMap.get(r.account_id) ?? "未知账户"}
                    {r.category_id ? ` · ${catNameMap.get(r.category_id) ?? "未分类"}` : ""} ·{" "}
                    {describeCron(r.cron_expr)}
                  </div>
                  <div className="text-[11px] text-muted-foreground tabular-nums">
                    下次执行：{formatLocalDateTime(r.next_run_at)}
                  </div>
                </div>

                <div className="flex shrink-0 flex-col items-end gap-2">
                  <span
                    className={`text-sm font-bold tabular-nums ${
                      isInc ? "text-income" : "text-foreground"
                    }`}
                  >
                    {isInc ? "+" : "-"}
                    {formatMaskedMoney(r.amount, privacyHidden)} {r.currency}
                  </span>
                  <div className="flex items-center gap-1">
                    <button
                      type="button"
                      onClick={() => void toggleActive(r)}
                      className="ol-tool-btn h-7 px-2 text-[11px]"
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
              </div>
            );
          })}
        </div>
      )}

      <LedgerRecurringDialog
        open={modalOpen}
        editingRule={editingRule}
        accounts={accounts}
        categories={categories}
        onClose={() => setModalOpen(false)}
        onSaved={() => void loadRules()}
      />

      <ConfirmDialog
        open={Boolean(deletingRule)}
        title="确认删除该周期规则？"
        description={
          deletingRule ? `删除「${deletingRule.name}」后将不再按周期自动生成记账流水，历史已生成流水保留。` : ""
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

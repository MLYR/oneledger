"use client";

import { useEffect, useRef, useState } from "react";
import { ArrowRightLeft, Check, X } from "lucide-react";
import { trimTrailingZeros } from "@/components/investments/positions-table";
import { ApiError } from "@/lib/api/client";
import {
  type PositionItemOut,
  type PositionMoveAccountResponse,
  movePositionAccount,
} from "@/lib/api/investments";
import type { AccountOut } from "@/lib/api/ledger";

interface PositionMoveDialogProps {
  position: PositionItemOut | null;
  accounts: AccountOut[];
  existingPositions: PositionItemOut[];
  onClose: () => void;
  onMoved: (res: PositionMoveAccountResponse) => void;
}

export function PositionMoveDialog({
  position,
  accounts,
  existingPositions,
  onClose,
  onMoved,
}: PositionMoveDialogProps) {
  const candidateAccounts = accounts.filter(
    (a) => !a.is_archived && a.id !== position?.account_id,
  );
  const [targetAccountId, setTargetAccountId] = useState("");
  const [moveLinkedCash, setMoveLinkedCash] = useState(true);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const lastPosIdRef = useRef<string | null>(null);

  useEffect(() => {
    if (!position) {
      lastPosIdRef.current = null;
      return;
    }
    if (lastPosIdRef.current === position.position_id) return;
    lastPosIdRef.current = position.position_id;

    setError(null);
    setMoveLinkedCash(true);
    const candidates = accounts.filter(
      (a) => !a.is_archived && a.id !== position.account_id,
    );
    const preferred =
      candidates.find(
        (a) => a.account_type === "brokerage_cash" || a.account_type === "exchange_cash",
      )?.id ??
      candidates[0]?.id ??
      "";
    setTargetAccountId(preferred);
  }, [position, accounts]);

  useEffect(() => {
    if (!position) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [position, onClose]);

  if (!position) return null;

  const willMergeExisting = Boolean(
    targetAccountId &&
      existingPositions.some(
        (p) => p.account_id === targetAccountId && p.asset_id === position.asset_id,
      ),
  );

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (!position) return;
    setError(null);
    if (!targetAccountId) {
      setError("请选择要迁移到的目标账户");
      return;
    }
    setSubmitting(true);
    try {
      const res = await movePositionAccount(position.position_id, {
        target_account_id: targetAccountId,
        move_linked_cash_txs: moveLinkedCash,
      });
      onMoved(res);
      onClose();
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "迁移持仓账户失败");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-foreground/30 p-3 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-labelledby="move-pos-title"
      onClick={onClose}
    >
      <div
        className="w-full max-w-md border border-border bg-surface p-5 text-foreground"
        style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <ArrowRightLeft className="h-4 w-4 text-primary" aria-hidden="true" />
            <h2 id="move-pos-title" className="text-base font-semibold">
              迁移持仓到其他账户
            </h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭迁移弹窗"
            className="border border-border bg-background p-1.5 text-muted-foreground hover:border-primary hover:text-foreground"
            style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="mt-4 space-y-4">
          {error ? (
            <div
              className="border border-pnl-up/40 bg-background px-3 py-2 text-xs text-pnl-up"
              style={{ borderRadius: "var(--radius)" }}
            >
              {error}
            </div>
          ) : null}

          <div
            className="space-y-1 border border-border bg-background p-3 text-xs"
            style={{ borderRadius: "var(--radius)" }}
          >
            <div className="font-semibold text-foreground">
              {position.name}{" "}
              <span className="font-normal text-muted-foreground tabular-nums">
                ({position.symbol})
              </span>
            </div>
            <div className="text-muted-foreground tabular-nums">
              当前账户：{position.account_name} · 持仓{" "}
              {trimTrailingZeros(position.quantity, 0)} · 均价{" "}
              {trimTrailingZeros(position.avg_cost, 2)} {position.currency}
            </div>
          </div>

          <div>
            <label htmlFor="move-target-acc" className="block text-xs font-medium text-muted-foreground">
              目标账户
            </label>
            {candidateAccounts.length === 0 ? (
              <p className="mt-1.5 text-xs text-pnl-up">
                暂无其他可用账户，请先在「账户资产」页面新建目标账户（如同花顺）。
              </p>
            ) : (
              <select
                id="move-target-acc"
                value={targetAccountId}
                onChange={(e) => setTargetAccountId(e.target.value)}
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              >
                {candidateAccounts.map((acc) => (
                  <option key={acc.id} value={acc.id}>
                    {acc.name} ({acc.currency})
                  </option>
                ))}
              </select>
            )}
          </div>

          {willMergeExisting ? (
            <div
              className="border border-primary/30 bg-primary/10 px-3 py-2 text-xs text-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              目标账户已持有该标的，迁移后将自动合并全部历史流水并重算加权均价。
            </div>
          ) : null}

          <label className="flex cursor-pointer items-start gap-2 text-xs text-foreground">
            <input
              type="checkbox"
              className="mt-0.5"
              checked={moveLinkedCash}
              onChange={(e) => setMoveLinkedCash(e.target.checked)}
            />
            <span>
              同步把关联的资金扣款 / 回款流水搬迁至目标账户（推荐用于录错账户纠错；跨币种自动按原汇率折算）
            </span>
          </label>

          <div className="flex items-center justify-end gap-2 pt-2">
            <button
              type="button"
              onClick={onClose}
              className="border border-border bg-background px-4 py-2 text-sm text-foreground hover:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              取消
            </button>
            <button
              type="submit"
              disabled={submitting || candidateAccounts.length === 0}
              className="inline-flex items-center gap-1.5 bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
              style={{ borderRadius: "var(--radius)" }}
            >
              <Check className="h-4 w-4" aria-hidden="true" />
              <span>{submitting ? "迁移中..." : "确认迁移"}</span>
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

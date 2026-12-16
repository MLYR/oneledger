"use client";

import { useCallback, useEffect, useState } from "react";
import {
  ArrowLeftRight,
  CheckCircle2,
  Pencil,
  Plus,
  Scale,
  X,
} from "lucide-react";
import {
  formatSigned,
  maskAmount,
  pnlClass,
  trimTrailingZeros,
} from "@/components/investments/positions-table";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { ApiError } from "@/lib/api/client";
import {
  type InvestmentTxOut,
  type PositionItemOut,
  fetchInvestmentTransactions,
  fetchPositions,
} from "@/lib/api/investments";
import {
  type AccountSummaryItem,
  type TransactionOut,
  listTransactions,
  reconcileAccount,
} from "@/lib/api/ledger";
import { useThemePrefs } from "@/lib/theme";

interface AccountDetailDrawerProps {
  account: AccountSummaryItem | null;
  baseCurrency: string;
  suspended?: boolean;
  onClose: () => void;
  onEdit: (acc: AccountSummaryItem) => void;
  onTransfer: (acc: AccountSummaryItem) => void;
  onAddInvestment: (acc: AccountSummaryItem) => void;
  onDataChanged: () => void;
}

export function AccountDetailDrawer({
  account,
  baseCurrency,
  suspended = false,
  onClose,
  onEdit,
  onTransfer,
  onAddInvestment,
  onDataChanged,
}: AccountDetailDrawerProps) {
  const { privacyHidden } = useThemePrefs();
  const [tab, setTab] = useState<"positions" | "cash_tx" | "inv_tx">("positions");
  const [positions, setPositions] = useState<PositionItemOut[]>([]);
  const [cashTxs, setCashTxs] = useState<TransactionOut[]>([]);
  const [invTxs, setInvTxs] = useState<InvestmentTxOut[]>([]);
  const [loading, setLoading] = useState(false);
  const [reconciling, setReconciling] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);

  const loadDetail = useCallback(async (acc: AccountSummaryItem) => {
    setLoading(true);
    setNotice(null);
    try {
      const [posRes, txRes, invRes] = await Promise.all([
        fetchPositions({ includeClosed: false }),
        listTransactions({ account_id: acc.id, page: 1, page_size: 30 }),
        fetchInvestmentTransactions({ accountId: acc.id, page: 1, pageSize: 30 }),
      ]);
      const accPositions = (posRes.items ?? []).filter((p) => p.account_id === acc.id);
      setPositions(accPositions);
      setCashTxs(txRes.items ?? []);
      setInvTxs(invRes.items ?? []);
      setTab(accPositions.length > 0 || acc.group === "investment" ? "positions" : "cash_tx");
    } catch {
      // ignore transient error
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    if (!account) return;
    void loadDetail(account);
  }, [account, loadDetail]);

  useEffect(() => {
    if (!account || suspended) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [account, suspended, onClose]);

  if (!account) return null;

  async function handleReconcile() {
    if (!account) return;
    setReconciling(true);
    setNotice(null);
    try {
      const res = await reconcileAccount(account.id, true);
      setNotice(
        res.is_balanced
          ? `对账通过：账面余额 ${res.recorded_balance} 与流水计算完全一致。`
          : `已自动修复差额 ${res.diff}（校正为 ${res.computed_balance}）。`,
      );
      if (!res.is_balanced) onDataChanged();
    } catch (err: unknown) {
      setNotice(err instanceof ApiError ? err.message : "对账失败");
    } finally {
      setReconciling(false);
    }
  }

  return (
    <div
      className="fixed inset-0 z-40 flex justify-end bg-foreground/30 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-labelledby="acc-detail-title"
      onClick={onClose}
    >
      <div
        className="flex h-full w-full max-w-xl flex-col border-l border-border bg-surface text-foreground"
        style={{ boxShadow: "var(--card-shadow)" }}
        onClick={(e) => e.stopPropagation()}
      >
        {/* 顶栏 */}
        <div className="flex items-start justify-between gap-3 border-b border-border px-5 py-4">
          <div className="min-w-0">
            <h2 id="acc-detail-title" className="truncate text-base font-semibold">
              {account.name}
            </h2>
            <p className="mt-0.5 text-xs text-muted-foreground">
              原币种 {account.currency} · 折算汇率 {trimTrailingZeros(account.fx_rate_to_base, 4)}
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭账户详情抽屉"
            className="border border-border bg-background p-1.5 text-muted-foreground hover:border-primary hover:text-foreground"
            style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <div className="flex-1 space-y-4 overflow-y-auto px-5 py-4">
          {/* 资产拆解卡 */}
          <div className="grid grid-cols-2 gap-2.5 text-xs">
            <div
              className="border border-border bg-background p-3"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="text-[11px] text-muted-foreground">
                可用资金 ({account.currency})
              </div>
              <div
                className={`mt-1 text-base font-semibold tabular-nums ${
                  account.is_negative_cash ? "text-pnl-up" : "text-foreground"
                }`}
              >
                {maskAmount(account.current_balance, privacyHidden)}
              </div>
            </div>

            <div
              className="border border-border bg-background p-3"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="text-[11px] text-muted-foreground">持仓市值 ({baseCurrency})</div>
              <div className="mt-1 text-base font-semibold text-foreground tabular-nums">
                {maskAmount(account.invest_market_value_base, privacyHidden)}
              </div>
            </div>

            <div
              className="border border-border bg-background p-3"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="text-[11px] text-muted-foreground">账户总资产 ({baseCurrency})</div>
              <div className="mt-1 text-base font-semibold text-foreground tabular-nums">
                {maskAmount(account.total_asset_base, privacyHidden)}
              </div>
            </div>

            <div
              className="border border-border bg-background p-3"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="text-[11px] text-muted-foreground">今日持仓盈亏</div>
              <div className={`mt-1 text-base font-semibold tabular-nums ${pnlClass(account.today_pnl_base)}`}>
                {maskAmount(formatSigned(account.today_pnl_base), privacyHidden)}
              </div>
            </div>
          </div>

          {account.is_negative_cash ? (
            <div
              className="border border-border bg-background px-3 py-2 text-xs text-muted-foreground"
              style={{ borderRadius: "var(--radius)" }}
            >
              当前可用资金为负，建议点击下方「划转」补录一笔银证转入，或点击「校准」修正当前余额。
            </div>
          ) : null}

          {notice ? (
            <div
              className="flex items-center gap-1.5 border border-primary/30 bg-primary/10 px-3 py-2 text-xs text-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              <CheckCircle2 className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
              <span>{notice}</span>
            </div>
          ) : null}

          {/* 快捷操作条 */}
          <div className="flex flex-wrap gap-2">
            <button
              type="button"
              onClick={() => onTransfer(account)}
              className="inline-flex items-center gap-1.5 bg-primary px-3 py-1.5 text-xs font-medium text-primary-foreground hover:opacity-90"
              style={{ borderRadius: "var(--radius)" }}
            >
              <ArrowLeftRight className="h-3.5 w-3.5" aria-hidden="true" />
              <span>划转 / 银证转账</span>
            </button>
            <button
              type="button"
              onClick={() => onAddInvestment(account)}
              className="inline-flex items-center gap-1.5 border border-border bg-background px-3 py-1.5 text-xs font-medium text-foreground hover:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              <Plus className="h-3.5 w-3.5" aria-hidden="true" />
              <span>录一笔持仓</span>
            </button>
            <button
              type="button"
              onClick={() => onEdit(account)}
              className="inline-flex items-center gap-1.5 border border-border bg-background px-3 py-1.5 text-xs font-medium text-foreground hover:border-primary"
              style={{ borderRadius: "var(--radius)" }}
            >
              <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
              <span>编辑 / 校准余额</span>
            </button>
            <button
              type="button"
              disabled={reconciling}
              onClick={() => void handleReconcile()}
              className="inline-flex items-center gap-1.5 border border-border bg-background px-3 py-1.5 text-xs font-medium text-foreground hover:border-primary disabled:opacity-50"
              style={{ borderRadius: "var(--radius)" }}
            >
              <Scale className="h-3.5 w-3.5" aria-hidden="true" />
              <span>{reconciling ? "对账中..." : "一键对账"}</span>
            </button>
          </div>

          {/* 详情 Tab */}
          <div className="flex items-center gap-1.5 border-b border-border pb-2 text-xs">
            <button
              type="button"
              onClick={() => setTab("positions")}
              className={`border px-2.5 py-1 font-medium ${
                tab === "positions"
                  ? "border-primary bg-primary/10 text-primary"
                  : "border-border bg-background text-muted-foreground hover:text-foreground"
              }`}
              style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
            >
              持仓明细 ({positions.length})
            </button>
            <button
              type="button"
              onClick={() => setTab("cash_tx")}
              className={`border px-2.5 py-1 font-medium ${
                tab === "cash_tx"
                  ? "border-primary bg-primary/10 text-primary"
                  : "border-border bg-background text-muted-foreground hover:text-foreground"
              }`}
              style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
            >
              资金与转账 ({cashTxs.length})
            </button>
            <button
              type="button"
              onClick={() => setTab("inv_tx")}
              className={`border px-2.5 py-1 font-medium ${
                tab === "inv_tx"
                  ? "border-primary bg-primary/10 text-primary"
                  : "border-border bg-background text-muted-foreground hover:text-foreground"
              }`}
              style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
            >
              投资流水 ({invTxs.length})
            </button>
          </div>

          {loading ? (
            <div className="py-8 text-center text-xs text-muted-foreground">正在加载明细...</div>
          ) : tab === "positions" ? (
            positions.length === 0 ? (
              <p className="py-6 text-center text-xs text-muted-foreground">
                该账户下暂无活跃投资持仓。
              </p>
            ) : (
              <div className="divide-y divide-border">
                {positions.map((p) => (
                  <div key={p.position_id} className="flex items-center justify-between gap-2 py-2.5 text-xs">
                    <div className="min-w-0">
                      <div className="flex items-center gap-1.5">
                        <span className="truncate font-semibold text-foreground">{p.name}</span>
                        <QdiiEstimateBadge
                          isEstimated={p.is_estimated}
                          valuationTier={p.valuation_tier}
                          valuationDetail={p.valuation_detail}
                          navDate={p.nav_date}
                        />
                      </div>
                      <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                        {p.symbol} · {maskAmount(trimTrailingZeros(p.quantity, 0), privacyHidden)} 股/份 · 现价{" "}
                        {trimTrailingZeros(p.latest_price, 2)}
                      </div>
                    </div>
                    <div className="shrink-0 text-right tabular-nums">
                      <div className="font-semibold text-foreground">
                        {maskAmount(p.market_value_base, privacyHidden)}
                      </div>
                      <div className={`text-[11px] ${pnlClass(p.unrealized_pnl_base)}`}>
                        {maskAmount(formatSigned(p.unrealized_pnl_base), privacyHidden)}
                      </div>
                    </div>
                  </div>
                ))}
              </div>
            )
          ) : tab === "cash_tx" ? (
            cashTxs.length === 0 ? (
              <p className="py-6 text-center text-xs text-muted-foreground">暂无资金或转账流水。</p>
            ) : (
              <div className="divide-y divide-border">
                {cashTxs.map((tx) => {
                  const isIn =
                    tx.tx_type === "income" ||
                    (tx.tx_type === "transfer" && tx.to_account_id === account.id);
                  const amtDisplay =
                    tx.tx_type === "transfer" && tx.to_account_id === account.id && tx.to_amount
                      ? tx.to_amount
                      : tx.amount;
                  return (
                    <div key={tx.id} className="flex items-center justify-between gap-2 py-2.5 text-xs">
                      <div className="min-w-0">
                        <div className="truncate font-medium text-foreground">
                          {tx.note || tx.tx_type}
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                          {new Date(tx.occurred_at).toLocaleString("zh-CN", {
                            month: "2-digit",
                            day: "2-digit",
                            hour: "2-digit",
                            minute: "2-digit",
                            hour12: false,
                          })}{" "}
                          · {tx.source}
                        </div>
                      </div>
                      <div
                        className={`shrink-0 font-semibold tabular-nums ${
                          isIn ? "text-pnl-up" : "text-foreground"
                        }`}
                      >
                        {isIn ? "+" : "-"}
                        {maskAmount(amtDisplay, privacyHidden)}
                      </div>
                    </div>
                  );
                })}
              </div>
            )
          ) : invTxs.length === 0 ? (
            <p className="py-6 text-center text-xs text-muted-foreground">暂无投资事件流水。</p>
          ) : (
            <div className="divide-y divide-border">
              {invTxs.map((tx) => (
                <div key={tx.id} className="flex items-center justify-between gap-2 py-2.5 text-xs">
                  <div className="min-w-0">
                    <div className="truncate font-medium text-foreground">
                      <span className="mr-1.5 border border-border bg-background px-1 py-0.5 text-[10px]">
                        {tx.event_type}
                      </span>
                      {tx.asset_name} ({tx.symbol})
                    </div>
                    <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                      {new Date(tx.occurred_at).toLocaleDateString("zh-CN")} · 数量{" "}
                      {trimTrailingZeros(tx.quantity_delta, 0)} · 单价{" "}
                      {trimTrailingZeros(tx.unit_price, 2)} {tx.currency}
                    </div>
                  </div>
                  <div className="shrink-0 text-[11px] text-muted-foreground">
                    {tx.linked_tx_id ? "已联动资金" : "未联动"}
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

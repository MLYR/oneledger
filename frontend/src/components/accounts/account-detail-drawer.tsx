"use client";
// 账户全景详情抽屉：展示指标、持仓与绑定币安合约仓位、资金转账及投资流水，并支持一键对账。

import { useCallback, useEffect, useState } from "react";
import {
  ArchiveRestore,
  ArrowLeftRight,
  Briefcase,
  History,
  Pencil,
  Plus,
  ReceiptText,
  Scale,
  X,
} from "lucide-react";
import { AccountDetailMetrics } from "@/components/accounts/account-detail-metrics";
import { AccountFuturesList } from "@/components/accounts/account-futures-list";
import { AccountChannelBadge } from "@/components/accounts/account-icon";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { EmptyState } from "@/components/ui/empty-state";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { ApiError } from "@/lib/api/client";
import { type FuturesPositionOut, fetchExchangeFutures } from "@/lib/api/exchanges";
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
import { formatScaledDecimal, isNegativeDecimal, parseDecimalScaled } from "@/lib/decimal";
import {
  formatGroupedDecimal,
  formatInvestmentEventType,
  formatLocalDate,
  formatLocalMonthDayTime,
  formatMaskedMoney,
  formatTxSource,
} from "@/lib/format";
import { useThemePrefs } from "@/lib/theme";

interface AccountDetailDrawerProps {
  account: AccountSummaryItem | null;
  baseCurrency: string;
  suspended?: boolean;
  onClose: () => void;
  onEdit: (acc: AccountSummaryItem) => void;
  onTransfer: (acc: AccountSummaryItem) => void;
  onRepay: (acc: AccountSummaryItem) => void;
  onQuickEntry: (acc: AccountSummaryItem) => void;
  onAddInvestment: (acc: AccountSummaryItem) => void;
  onRestore: (acc: AccountSummaryItem) => void;
  onEditTx: (tx: TransactionOut) => void;
  onDataChanged: () => void;
}

export function AccountDetailDrawer({
  account,
  baseCurrency,
  suspended = false,
  onClose,
  onEdit,
  onTransfer,
  onRepay,
  onQuickEntry,
  onAddInvestment,
  onRestore,
  onEditTx,
  onDataChanged,
}: AccountDetailDrawerProps) {
  const { privacyHidden } = useThemePrefs();
  const [tab, setTab] = useState<"positions" | "cash_tx" | "inv_tx">("positions");
  const [positions, setPositions] = useState<PositionItemOut[]>([]);
  const [futuresPositions, setFuturesPositions] = useState<FuturesPositionOut[]>([]);
  const [boundFuturesEquityBase, setBoundFuturesEquityBase] = useState<string | null>(null);
  const [cashTxs, setCashTxs] = useState<TransactionOut[]>([]);
  const [invTxs, setInvTxs] = useState<InvestmentTxOut[]>([]);
  const [loading, setLoading] = useState(false);
  const [reconciling, setReconciling] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);

  const loadDetail = useCallback(async (acc: AccountSummaryItem) => {
    setLoading(true);
    setNotice(null);
    try {
      const [posRes, txRes, invRes, futRes] = await Promise.all([
        fetchPositions({ includeClosed: false }),
        listTransactions({ account_id: acc.id, page: 1, page_size: 30 }),
        fetchInvestmentTransactions({ accountId: acc.id, page: 1, pageSize: 30 }),
        fetchExchangeFutures().catch(() => null),
      ]);
      const accPositions = (posRes.items ?? []).filter((p) => p.account_id === acc.id);
      // 通过 spot_account_id 关联该资金账户绑定的币安统一账户/合约连接，同步汇总其净权益与仓位
      const boundConns = (futRes?.connections ?? []).filter((c) => c.spot_account_id === acc.id);
      const boundConnIds = new Set(boundConns.map((c) => c.id));
      const accFutures = (futRes?.positions ?? []).filter((p) => boundConnIds.has(p.connection_id));
      const eqScaled = boundConns.reduce(
        (sum, c) => sum + (parseDecimalScaled(c.actual_equity_base) ?? 0n),
        0n,
      );
      setPositions(accPositions);
      setFuturesPositions(accFutures);
      setBoundFuturesEquityBase(boundConns.length > 0 ? formatScaledDecimal(eqScaled, 2) : null);
      setCashTxs(txRes.items ?? []);
      setInvTxs(invRes.items ?? []);
      setTab(
        accPositions.length > 0 || accFutures.length > 0 || acc.group === "investment"
          ? "positions"
          : "cash_tx",
      );
    } catch {
      // 忽略瞬时加载异常，避免打断抽屉打开
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    if (!account) return;
    void loadDetail(account);
  }, [account, loadDetail]);

  useEffect(() => {
    // 顶部打开子弹窗（如划转/编辑）时暂停监听 Esc，避免一次按键同时关闭两层浮层
    if (!account || suspended) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [account, suspended, onClose]);

  if (!account) return null;
  const isDebt = account.group === "liability" && isNegativeDecimal(account.current_balance);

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
    // 使用 z-40，确保低于划转/编辑/投资等子弹窗层级（z-50 及 z-[60]），防止遮挡上层弹窗
    <div
      className="ol-overlay-backdrop fixed inset-0 z-40 flex justify-end"
      role="dialog"
      aria-modal="true"
      aria-labelledby="acc-detail-title"
      onClick={onClose}
    >
      <div
        className="ol-drawer-panel flex h-full w-full max-w-xl flex-col border-l border-border-strong text-foreground"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-3 border-b border-border px-5 py-4">
          <div className="flex min-w-0 items-center gap-3">
            <AccountChannelBadge accountType={account.account_type} size="sm" />
            <div className="min-w-0">
              <div className="flex items-center gap-2">
                <h2 id="acc-detail-title" className="truncate text-base font-bold">{account.name}</h2>
                {account.is_archived ? <span className="ol-badge py-0 text-[10px]">已归档</span> : null}
              </div>
              <p className="mt-0.5 text-xs text-muted-foreground tabular-nums">
                原币种 {account.currency} · 折算汇率 {trimTrailingZeros(account.fx_rate_to_base, 4)}
              </p>
            </div>
          </div>
          <button type="button" onClick={onClose} aria-label="关闭账户详情抽屉" className="ol-tool-btn w-[34px] px-0">
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <div className="flex-1 space-y-4 overflow-y-auto px-5 py-4">
          <AccountDetailMetrics account={account} baseCurrency={baseCurrency} privacyHidden={privacyHidden} />

          {account.is_negative_cash ? (
            <div className="ol-danger-box px-3.5 py-2.5 text-xs font-medium">
              当前可用资金为负，建议点击下方「划转」补录一笔银证转入，或点击「校准」修正当前余额。
            </div>
          ) : null}

          <NoticeBanner message={notice} variant="info" autoHideMs={5000} onDismiss={() => setNotice(null)} />

          <div className="flex flex-wrap gap-2">
            {account.is_archived ? (
              <button type="button" onClick={() => onRestore(account)} className="ol-tool-btn-primary">
                <ArchiveRestore className="h-3.5 w-3.5" aria-hidden="true" />
                <span>恢复启用账户</span>
              </button>
            ) : (
              <>
                {isDebt ? (
                  <button type="button" onClick={() => onRepay(account)} className="ol-tool-btn-primary">
                    <ArrowLeftRight className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>一键还款</span>
                  </button>
                ) : (
                  <button type="button" onClick={() => onQuickEntry(account)} className="ol-tool-btn-primary">
                    <Plus className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>记一笔</span>
                  </button>
                )}
                <button type="button" onClick={() => onTransfer(account)} className="ol-tool-btn">
                  <ArrowLeftRight className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>划转 / 银证转账</span>
                </button>
                <button type="button" onClick={() => onAddInvestment(account)} className="ol-tool-btn">
                  <Briefcase className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>录持仓</span>
                </button>
                <button type="button" onClick={() => onEdit(account)} className="ol-tool-btn">
                  <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>编辑 / 校准</span>
                </button>
                <button type="button" disabled={reconciling} onClick={() => void handleReconcile()} className="ol-tool-btn disabled:opacity-50">
                  <Scale className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>{reconciling ? "对账中..." : "一键对账"}</span>
                </button>
              </>
            )}
          </div>

          <div className="border-b border-border pb-3">
            <SegmentedControl
              ariaLabel="账户详情明细分类"
              value={tab}
              onChange={setTab}
              options={[
                { value: "positions", label: "持仓明细", count: positions.length + futuresPositions.length },
                { value: "cash_tx", label: "资金与转账", count: cashTxs.length },
                { value: "inv_tx", label: "投资流水", count: invTxs.length },
              ]}
            />
          </div>

          {loading ? (
            <div className="py-8 text-center text-xs text-muted-foreground">正在加载明细...</div>
          ) : tab === "positions" ? (
            positions.length === 0 && futuresPositions.length === 0 && boundFuturesEquityBase === null ? (
              <EmptyState icon={Briefcase} title="该账户下暂无活跃投资持仓" compact />
            ) : (
              <div>
                {positions.length > 0 ? (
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
                            {p.symbol} · {formatMaskedMoney(trimTrailingZeros(p.quantity, 0), privacyHidden)} 股/份 · 现价 {formatGroupedDecimal(trimTrailingZeros(p.latest_price, 2))}
                          </div>
                        </div>
                        <div className="shrink-0 text-right tabular-nums">
                          <div className="font-semibold text-foreground">{formatMaskedMoney(p.market_value_base, privacyHidden)}</div>
                          <div className={`text-[11px] ${pnlClass(p.unrealized_pnl_base)}`}>
                            {formatMaskedMoney(formatSigned(p.unrealized_pnl_base), privacyHidden)}
                          </div>
                        </div>
                      </div>
                    ))}
                  </div>
                ) : null}
                {boundFuturesEquityBase !== null ? (
                  <AccountFuturesList
                    equityBase={boundFuturesEquityBase}
                    positions={futuresPositions}
                    baseCurrency={baseCurrency}
                    privacyHidden={privacyHidden}
                    hasSpotPositions={positions.length > 0}
                  />
                ) : null}
              </div>
            )
          ) : tab === "cash_tx" ? (
            cashTxs.length === 0 ? (
              <EmptyState icon={ReceiptText} title="暂无资金或转账流水" compact />
            ) : (
              <div className="divide-y divide-border">
                {cashTxs.map((tx) => {
                  const isIn = tx.tx_type === "income" || (tx.tx_type === "transfer" && tx.to_account_id === account.id);
                  const isInvLinked = tx.source === "investment_link";
                  const amtDisplay = tx.tx_type === "transfer" && tx.to_account_id === account.id && tx.to_amount ? tx.to_amount : tx.amount;
                  const srcLabel = formatTxSource(tx.source);
                  return (
                    <div key={tx.id} className="group flex items-center justify-between gap-2 py-2.5 text-xs">
                      <div className="min-w-0">
                        <div className="truncate font-medium text-foreground">
                          {tx.note || (tx.tx_type === "transfer" ? "账户划转" : tx.tx_type === "income" ? "日常收入" : "日常支出")}
                        </div>
                        <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                          {formatLocalMonthDayTime(tx.occurred_at)}{srcLabel ? ` · ${srcLabel}` : ""}
                        </div>
                      </div>
                      <div className="flex shrink-0 items-center gap-1.5">
                        {!isInvLinked ? (
                          <button
                            type="button"
                            onClick={() => onEditTx(tx)}
                            aria-label="编辑此笔流水"
                            title="编辑流水"
                            className="hidden rounded-[var(--radius-sm)] p-1 text-muted-foreground hover:bg-surface-hover hover:text-foreground group-hover:inline-flex group-focus-within:inline-flex"
                          >
                            <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                          </button>
                        ) : null}
                        <span className={`font-semibold tabular-nums ${isIn ? "text-income" : "text-foreground"}`}>
                          {isIn ? "+" : "-"}{formatMaskedMoney(amtDisplay, privacyHidden)}
                        </span>
                      </div>
                    </div>
                  );
                })}
              </div>
            )
          ) : invTxs.length === 0 ? (
            <EmptyState icon={History} title="暂无投资事件流水" compact />
          ) : (
            <div className="divide-y divide-border">
              {invTxs.map((tx) => (
                <div key={tx.id} className="flex items-center justify-between gap-2 py-2.5 text-xs">
                  <div className="min-w-0">
                    <div className="truncate font-medium text-foreground">
                      <span className="mr-1.5 rounded-[var(--radius-sm)] border border-border bg-background px-1.5 py-0.5 text-[11px]">
                        {formatInvestmentEventType(tx.event_type)}
                      </span>
                      {tx.asset_name} ({tx.symbol})
                    </div>
                    <div className="mt-0.5 text-[11px] text-muted-foreground tabular-nums">
                      {formatLocalDate(tx.occurred_at)} · 数量 {formatMaskedMoney(trimTrailingZeros(tx.quantity_delta, 0), privacyHidden)} · 单价 {formatGroupedDecimal(trimTrailingZeros(tx.unit_price, 2))} {tx.currency}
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

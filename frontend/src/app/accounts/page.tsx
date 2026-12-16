"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useState } from "react";
import {
  Archive,
  ArrowLeftRight,
  Briefcase,
  CreditCard,
  Plus,
  RefreshCw,
  Wallet,
} from "lucide-react";
import { AccountDetailDrawer } from "@/components/accounts/account-detail-drawer";
import {
  ACCOUNT_TYPE_OPTIONS,
  AccountFormDialog,
} from "@/components/accounts/account-form-dialog";
import { AccountTransferDialog } from "@/components/accounts/account-transfer-dialog";
import {
  InvestmentTxDrawer,
  type InvestmentDrawerPrefill,
} from "@/components/investments/investment-tx-drawer";
import {
  formatSigned,
  maskAmount,
  pnlClass,
} from "@/components/investments/positions-table";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError } from "@/lib/api/client";
import {
  type AccountOut,
  type AccountSummaryItem,
  type AccountsSummaryResponse,
  archiveAccount,
  fetchAccountsSummary,
} from "@/lib/api/ledger";
import { useThemePrefs } from "@/lib/theme";

const TYPE_LABEL_MAP = Object.fromEntries(
  ACCOUNT_TYPE_OPTIONS.map((o) => [o.value, o.label]),
) as Record<string, string>;

export default function AccountsPage() {
  const { privacyHidden } = useThemePrefs();
  const [includeArchived, setIncludeArchived] = useState(false);
  const cacheKey = `accounts:summary:${includeArchived ? "all" : "active"}`;
  const [summary, setSummary] = useState<AccountsSummaryResponse | null>(() =>
    getCached<AccountsSummaryResponse>("accounts:summary:active"),
  );
  const [loading, setLoading] = useState(
    () => !getCached<AccountsSummaryResponse>("accounts:summary:active"),
  );
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [formOpen, setFormOpen] = useState(false);
  const [editingAccount, setEditingAccount] = useState<AccountSummaryItem | null>(null);
  const [transferOpen, setTransferOpen] = useState(false);
  const [transferFromId, setTransferFromId] = useState<string | null>(null);
  const [selectedAccountId, setSelectedAccountId] = useState<string | null>(null);

  const [invDrawerOpen, setInvDrawerOpen] = useState(false);
  const [invPrefill, setInvPrefill] = useState<InvestmentDrawerPrefill | null>(null);

  const loadAll = useCallback(
    async (forceRefresh = false) => {
      const cached = getCached<AccountsSummaryResponse>(cacheKey);
      if (cached && !forceRefresh) {
        setSummary(cached);
        setLoading(false);
      }
      if (forceRefresh) setRefreshing(true);
      setError(null);
      try {
        const sumData = await fetchAccountsSummary({ includeArchived, forceRefresh });
        setSummary(sumData);
        setCached(cacheKey, sumData);
      } catch (err: unknown) {
        if (err instanceof ApiError && err.status === 401) {
          setError("请先登录后管理资金与投资账户。");
        } else {
          setError(err instanceof ApiError ? err.message : "加载账户资产失败");
        }
      } finally {
        setLoading(false);
        setRefreshing(false);
      }
    },
    [includeArchived, cacheKey],
  );

  useEffect(() => {
    void loadAll(false);
  }, [loadAll]);

  const items = useMemo(() => summary?.items ?? [], [summary]);
  const rawAccounts = useMemo<AccountOut[]>(
    () =>
      items
        .filter((a) => !a.is_archived)
        .map((a) => ({
          id: a.id,
          name: a.name,
          account_type: a.account_type,
          currency: a.currency,
          initial_balance: a.initial_balance,
          current_balance: a.current_balance,
          credit_limit: a.credit_limit ?? null,
          is_archived: a.is_archived,
          sort_order: a.sort_order,
          created_at: a.created_at,
        })),
    [items],
  );
  const selectedAccount = useMemo(
    () => items.find((a) => a.id === selectedAccountId) ?? null,
    [items, selectedAccountId],
  );

  const grouped = useMemo(() => {
    return {
      cash: items.filter((a) => a.group === "cash"),
      investment: items.filter((a) => a.group === "investment"),
      liability: items.filter((a) => a.group === "liability"),
    };
  }, [items]);

  async function handleArchive(acc: AccountSummaryItem) {
    if (!window.confirm(`确认归档账户「${acc.name}」？归档后历史流水保留，不再计入活跃账户列表。`)) {
      return;
    }
    try {
      await archiveAccount(acc.id);
      if (selectedAccountId === acc.id) setSelectedAccountId(null);
      await loadAll(false);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "归档账户失败");
    }
  }

  const baseCcy = summary?.base_currency ?? "CNY";

  const renderGroup = (
    title: string,
    subtitle: string,
    list: AccountSummaryItem[],
    kind: "cash" | "investment" | "liability",
  ) => (
    <section className="space-y-2.5">
      <div className="flex items-center justify-between gap-2">
        <div>
          <h2 className="text-sm font-semibold text-foreground">{title}</h2>
          <p className="text-[11px] text-muted-foreground">{subtitle}</p>
        </div>
        <span className="text-xs text-muted-foreground tabular-nums">{list.length} 个账户</span>
      </div>

      {list.length === 0 ? (
        <div
          className="border border-border bg-surface px-4 py-5 text-xs text-muted-foreground"
          style={{ borderRadius: "var(--radius)" }}
        >
          暂无此类账户，点击右上角「新建账户」即可添加。
        </div>
      ) : (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2 lg:grid-cols-3">
          {list.map((acc) => {
            const hasPositions = acc.position_count > 0 || kind === "investment";
            const isDebt = kind === "liability" && Number(acc.current_balance) < 0;
            return (
              <div
                key={acc.id}
                onClick={() => setSelectedAccountId(acc.id)}
                className="cursor-pointer border border-border bg-surface p-4 transition-colors hover:border-primary"
                style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
              >
                <div className="flex items-start justify-between gap-2">
                  <div className="min-w-0">
                    <div className="flex items-center gap-1.5">
                      {kind === "investment" ? (
                        <Briefcase className="h-3.5 w-3.5 shrink-0 text-primary" aria-hidden="true" />
                      ) : kind === "liability" ? (
                        <CreditCard className="h-3.5 w-3.5 shrink-0 text-pnl-up" aria-hidden="true" />
                      ) : (
                        <Wallet className="h-3.5 w-3.5 shrink-0 text-primary" aria-hidden="true" />
                      )}
                      <span className="truncate text-sm font-semibold text-foreground">
                        {acc.name}
                      </span>
                    </div>
                    <div className="mt-0.5 flex flex-wrap items-center gap-1.5 text-[11px] text-muted-foreground">
                      <span>{TYPE_LABEL_MAP[acc.account_type] ?? acc.account_type}</span>
                      <span>·</span>
                      <span>{acc.currency}</span>
                      {acc.position_count > 0 ? (
                        <>
                          <span>·</span>
                          <span className="text-primary">{acc.position_count} 项持仓</span>
                        </>
                      ) : null}
                      {acc.is_archived ? <span>· 已归档</span> : null}
                    </div>
                  </div>

                  {!acc.is_archived ? (
                    <button
                      type="button"
                      onClick={(e) => {
                        e.stopPropagation();
                        void handleArchive(acc);
                      }}
                      aria-label={`归档 ${acc.name}`}
                      className="p-1 text-muted-foreground hover:text-pnl-up"
                    >
                      <Archive className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  ) : null}
                </div>

                {/* 金额展示：投资类合并可用资金 + 持仓市值 */}
                {hasPositions ? (
                  <div className="mt-3 space-y-1.5 border-t border-border pt-2.5 text-xs">
                    <div className="flex items-baseline justify-between gap-2">
                      <span className="text-[11px] text-muted-foreground">
                        账户总资产 ({baseCcy})
                      </span>
                      <span className="text-base font-semibold text-foreground tabular-nums">
                        {maskAmount(acc.total_asset_base, privacyHidden)}
                      </span>
                    </div>
                    <div className="flex items-center justify-between gap-2 text-[11px]">
                      <span className="text-muted-foreground">可用资金 ({acc.currency})</span>
                      <span
                        className={`tabular-nums ${
                          acc.is_negative_cash ? "font-medium text-pnl-up" : "text-foreground"
                        }`}
                      >
                        {maskAmount(acc.current_balance, privacyHidden)}
                      </span>
                    </div>
                    <div className="flex items-center justify-between gap-2 text-[11px]">
                      <span className="text-muted-foreground">持仓市值 ({baseCcy})</span>
                      <span className="text-foreground tabular-nums">
                        {maskAmount(acc.invest_market_value_base, privacyHidden)}
                      </span>
                    </div>
                    <div className="flex items-center justify-between gap-2 text-[11px]">
                      <span className="text-muted-foreground">今日持仓盈亏</span>
                      <span className={`font-medium tabular-nums ${pnlClass(acc.today_pnl_base)}`}>
                        {maskAmount(formatSigned(acc.today_pnl_base), privacyHidden)}
                      </span>
                    </div>
                  </div>
                ) : (
                  <div className="mt-3 border-t border-border pt-2.5">
                    <div className="flex items-baseline justify-between gap-2">
                      <span className="text-[11px] text-muted-foreground">
                        {isDebt ? "当前待还" : "当前余额"}
                      </span>
                      <span
                        className={`text-base font-semibold tabular-nums ${
                          isDebt || acc.is_negative_cash ? "text-pnl-up" : "text-foreground"
                        }`}
                      >
                        {isDebt
                          ? maskAmount(acc.current_balance.replace("-", ""), privacyHidden)
                          : maskAmount(acc.current_balance, privacyHidden)}{" "}
                        <span className="text-xs font-normal text-muted-foreground">
                          {acc.currency}
                        </span>
                      </span>
                    </div>
                    {acc.credit_limit ? (
                      <div className="mt-1 text-right text-[11px] text-muted-foreground tabular-nums">
                        总额度 {maskAmount(acc.credit_limit, privacyHidden)} {acc.currency}
                      </div>
                    ) : null}
                  </div>
                )}

                {acc.is_negative_cash ? (
                  <p className="mt-2 text-[11px] text-pnl-up">
                    可用资金为负，点击可补录转入或校准余额
                  </p>
                ) : null}
              </div>
            );
          })}
        </div>
      )}
    </section>
  );

  return (
    <main className="mx-auto max-w-6xl space-y-5 px-3 py-5 sm:px-6 sm:py-8">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="flex items-center gap-2 text-xs text-muted-foreground">
            <Link href="/" className="hover:text-primary">
              今日总览
            </Link>
            <span>/</span>
            <span className="font-medium text-foreground">账户资产</span>
          </div>
          <h1 className="mt-1 text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            多账户与投资资金管理
          </h1>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            disabled={items.length < 2}
            onClick={() => {
              setTransferFromId(null);
              setTransferOpen(true);
            }}
            className="inline-flex items-center gap-1.5 border border-border bg-surface px-3 py-2 text-xs font-medium text-foreground hover:border-primary disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            <ArrowLeftRight className="h-3.5 w-3.5 text-primary" aria-hidden="true" />
            <span>账户划转</span>
          </button>

          <button
            type="button"
            onClick={() => {
              setEditingAccount(null);
              setFormOpen(true);
            }}
            className="inline-flex items-center gap-1.5 bg-primary px-3.5 py-2 text-xs font-medium text-primary-foreground hover:opacity-90"
            style={{ borderRadius: "var(--radius)" }}
          >
            <Plus className="h-4 w-4" aria-hidden="true" />
            <span>新建账户</span>
          </button>

          <button
            type="button"
            disabled={refreshing}
            onClick={() => void loadAll(true)}
            aria-label="刷新账户资产"
            className="border border-border bg-surface p-2 text-foreground hover:border-primary disabled:opacity-50"
            style={{ borderRadius: "var(--radius)" }}
          >
            <RefreshCw className={`h-4 w-4 ${refreshing ? "animate-spin" : ""}`} aria-hidden="true" />
          </button>
        </div>
      </header>

      {error ? (
        <div
          className="flex flex-wrap items-center justify-between gap-2 border border-pnl-up/40 bg-surface px-4 py-3 text-sm text-pnl-up"
          style={{ borderRadius: "var(--radius)" }}
        >
          <span>{error}</span>
          <Link href="/login" className="underline">
            前往登录
          </Link>
        </div>
      ) : null}

      {/* 顶部汇总 4 卡 */}
      <section className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">净资产 ({baseCcy})</div>
          <div className="mt-1.5 text-xl font-semibold text-foreground tabular-nums">
            {maskAmount(summary?.net_worth_base ?? "0.00", privacyHidden)}
          </div>
        </div>
        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">总可用资金 ({baseCcy})</div>
          <div className="mt-1.5 text-xl font-semibold text-foreground tabular-nums">
            {maskAmount(summary?.total_cash_base ?? "0.00", privacyHidden)}
          </div>
        </div>
        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">投资持仓市值 ({baseCcy})</div>
          <div className="mt-1.5 text-xl font-semibold text-foreground tabular-nums">
            {maskAmount(summary?.total_invest_base ?? "0.00", privacyHidden)}
          </div>
        </div>
        <div
          className="border border-border bg-surface p-4"
          style={{ borderRadius: "var(--radius)", boxShadow: "var(--card-shadow)" }}
        >
          <div className="text-xs text-muted-foreground">信用卡与负债 ({baseCcy})</div>
          <div className="mt-1.5 text-xl font-semibold text-pnl-up tabular-nums">
            {maskAmount(summary?.total_liability_base ?? "0.00", privacyHidden)}
          </div>
        </div>
      </section>

      <div className="flex items-center justify-end">
        <label className="inline-flex cursor-pointer items-center gap-1.5 text-xs text-muted-foreground">
          <input
            type="checkbox"
            checked={includeArchived}
            onChange={(e) => setIncludeArchived(e.target.checked)}
          />
          <span>显示已归档账户</span>
        </label>
      </div>

      {loading ? (
        <div
          className="border border-border bg-surface p-10 text-center text-sm text-muted-foreground"
          style={{ borderRadius: "var(--radius)" }}
        >
          正在聚合账户余额与投资持仓...
        </div>
      ) : (
        <div className="space-y-6">
          {renderGroup(
            "证券 / 投资账户与交易所",
            "自动合并账户可用资金与名下全部活跃持仓市值，点击查看持仓与银证转账",
            grouped.investment,
            "investment",
          )}
          {renderGroup(
            "日常资金账户",
            "支付宝、微信零钱、银行卡与现金；亦可直接持有基金并联动扣款",
            grouped.cash,
            "cash",
          )}
          {renderGroup(
            "信用卡与负债账户",
            "欠款记负数，自动抵减个人总净资产",
            grouped.liability,
            "liability",
          )}
        </div>
      )}

      <AccountDetailDrawer
        account={selectedAccount}
        baseCurrency={baseCcy}
        suspended={formOpen || transferOpen || invDrawerOpen}
        onClose={() => setSelectedAccountId(null)}
        onEdit={(acc) => {
          setEditingAccount(acc);
          setFormOpen(true);
        }}
        onTransfer={(acc) => {
          setTransferFromId(acc.id);
          setTransferOpen(true);
        }}
        onAddInvestment={(acc) => {
          setInvPrefill({
            accountId: acc.id,
            currency: acc.currency,
            eventType: "BUY",
          });
          setInvDrawerOpen(true);
        }}
        onDataChanged={() => void loadAll(false)}
      />

      <AccountFormDialog
        open={formOpen}
        editingAccount={editingAccount}
        onClose={() => setFormOpen(false)}
        onSaved={() => void loadAll(false)}
      />

      <AccountTransferDialog
        open={transferOpen}
        accounts={items}
        defaultFromId={transferFromId}
        onClose={() => setTransferOpen(false)}
        onTransferred={() => void loadAll(false)}
      />

      <InvestmentTxDrawer
        open={invDrawerOpen}
        accounts={rawAccounts}
        prefill={invPrefill}
        onClose={() => setInvDrawerOpen(false)}
        onCreated={() => void loadAll(true)}
      />
    </main>
  );
}

"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useState } from "react";
import {
  ArrowLeftRight,
  Briefcase,
  CreditCard,
  Landmark,
  Plus,
  RefreshCw,
  Wallet,
} from "lucide-react";
import { AccountDetailDrawer } from "@/components/accounts/account-detail-drawer";
import { AccountFormDialog } from "@/components/accounts/account-form-dialog";
import { AccountGroupSection } from "@/components/accounts/account-group-section";
import { AccountTransferDialog } from "@/components/accounts/account-transfer-dialog";
import {
  InvestmentTxDrawer,
  type InvestmentDrawerPrefill,
} from "@/components/investments/investment-tx-drawer";
import { DATA_CHANGED_EVENT } from "@/components/layout/app-shell";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { PageBanner } from "@/components/ui/page-banner";
import { getCached, setCached } from "@/lib/api/cache";
import { ApiError } from "@/lib/api/client";
import {
  type AccountOut,
  type AccountSummaryItem,
  type AccountsSummaryResponse,
  archiveAccount,
  fetchAccountsSummary,
} from "@/lib/api/ledger";
import { formatMaskedMoney, isZeroAmount } from "@/lib/format";
import { useThemePrefs } from "@/lib/theme";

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
  const [archivingAccount, setArchivingAccount] = useState<AccountSummaryItem | null>(null);
  const [archiveBusy, setArchiveBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);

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

  useEffect(() => {
    const onDataChanged = () => void loadAll(false);
    window.addEventListener(DATA_CHANGED_EVENT, onDataChanged);
    return () => window.removeEventListener(DATA_CHANGED_EVENT, onDataChanged);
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

  async function confirmArchiveAccount() {
    if (!archivingAccount) return;
    setArchiveBusy(true);
    setError(null);
    try {
      await archiveAccount(archivingAccount.id);
      if (selectedAccountId === archivingAccount.id) setSelectedAccountId(null);
      setNotice(`已归档账户「${archivingAccount.name}」，历史流水已保留。`);
      setArchivingAccount(null);
      await loadAll(false);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "归档账户失败");
      setArchivingAccount(null);
    } finally {
      setArchiveBusy(false);
    }
  }

  const baseCcy = summary?.base_currency ?? "CNY";
  const hasLiability = !isZeroAmount(summary?.total_liability_base);

  return (
    <main className="mx-auto max-w-[1220px] space-y-5 px-4 py-6 sm:px-6 sm:py-7">
      <PageBanner
        title="多账户与投资资金管理"
        description="统一管理日常资金户、证券/交易所投资账户与信用卡负债，点击任意卡片查看持仓与流水明细"
        actions={
          <>
            <button
              type="button"
              disabled={items.length < 2}
              onClick={() => {
                setTransferFromId(null);
                setTransferOpen(true);
              }}
              className="ol-tool-btn"
            >
              <ArrowLeftRight className="h-3.5 w-3.5 text-accent-ink" aria-hidden="true" />
              <span>账户划转</span>
            </button>

            <button
              type="button"
              onClick={() => {
                setEditingAccount(null);
                setFormOpen(true);
              }}
              className="ol-tool-btn-primary"
            >
              <Plus className="h-4 w-4" aria-hidden="true" />
              <span>新建账户</span>
            </button>

            <button
              type="button"
              disabled={refreshing}
              onClick={() => void loadAll(true)}
              aria-label="刷新账户资产"
              className="ol-tool-btn w-[34px] px-0"
            >
              <RefreshCw
                className={`h-3.5 w-3.5 ${refreshing ? "animate-spin" : ""}`}
                aria-hidden="true"
              />
            </button>
          </>
        }
      />

      <NoticeBanner
        message={error}
        variant="error"
        onDismiss={() => setError(null)}
        action={
          error?.includes("登录") ? (
            <Link href="/login" className="underline">
              前往登录
            </Link>
          ) : undefined
        }
      />
      <NoticeBanner
        message={notice}
        variant="success"
        autoHideMs={4500}
        onDismiss={() => setNotice(null)}
      />

      {/* Top 4 KPI Summary Cards */}
      <section className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge h-8 w-8" aria-hidden="true">
              <Landmark className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">净资产 ({baseCcy})</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {formatMaskedMoney(summary?.net_worth_base ?? "0.00", privacyHidden)}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-ok h-8 w-8" aria-hidden="true">
              <Wallet className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">总可用资金 ({baseCcy})</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {formatMaskedMoney(summary?.total_cash_base ?? "0.00", privacyHidden)}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-teal h-8 w-8" aria-hidden="true">
              <Briefcase className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">投资持仓市值 ({baseCcy})</span>
          </div>
          <div className="mt-2.5 text-2xl font-bold tracking-[-0.02em] text-foreground tabular-nums">
            {formatMaskedMoney(summary?.total_invest_base ?? "0.00", privacyHidden)}
          </div>
        </div>

        <div className="ol-surface-card p-5">
          <div className="flex items-center gap-2.5">
            <div className="ol-icon-badge ol-icon-badge-warn h-8 w-8" aria-hidden="true">
              <CreditCard className="h-4 w-4" />
            </div>
            <span className="text-xs font-medium text-muted-foreground">信用卡与负债 ({baseCcy})</span>
          </div>
          <div
            className={`mt-2.5 text-2xl font-bold tracking-[-0.02em] tabular-nums ${
              hasLiability ? "text-danger" : "text-foreground"
            }`}
          >
            {formatMaskedMoney(summary?.total_liability_base ?? "0.00", privacyHidden)}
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
        <div className="ol-surface-card p-10 text-center text-sm text-muted-foreground">
          正在聚合账户余额与投资持仓...
        </div>
      ) : (
        <div className="space-y-6">
          <AccountGroupSection
            title="证券 / 投资账户与交易所"
            subtitle="自动合并账户可用资金与名下全部活跃持仓市值，点击查看持仓与银证转账"
            list={grouped.investment}
            kind="investment"
            baseCcy={baseCcy}
            privacyHidden={privacyHidden}
            onSelect={(acc) => setSelectedAccountId(acc.id)}
            onArchive={(acc) => setArchivingAccount(acc)}
          />
          <AccountGroupSection
            title="日常资金账户"
            subtitle="支付宝、微信零钱、银行卡与现金；亦可直接持有基金并联动扣款"
            list={grouped.cash}
            kind="cash"
            baseCcy={baseCcy}
            privacyHidden={privacyHidden}
            onSelect={(acc) => setSelectedAccountId(acc.id)}
            onArchive={(acc) => setArchivingAccount(acc)}
          />
          <AccountGroupSection
            title="信用卡与负债账户"
            subtitle="欠款记负数，自动抵减个人总净资产"
            list={grouped.liability}
            kind="liability"
            baseCcy={baseCcy}
            privacyHidden={privacyHidden}
            onSelect={(acc) => setSelectedAccountId(acc.id)}
            onArchive={(acc) => setArchivingAccount(acc)}
          />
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

      <ConfirmDialog
        open={Boolean(archivingAccount)}
        title={archivingAccount ? `归档账户「${archivingAccount.name}」` : "归档账户"}
        description="归档后历史收支与投资流水仍完整保留，但该账户不会再出现在日常记账与活跃账户列表中。"
        details={
          archivingAccount
            ? [
                `当前余额：${formatMaskedMoney(archivingAccount.current_balance, privacyHidden)} ${archivingAccount.currency}`,
                "随时可勾选「显示已归档账户」查看历史记录",
              ]
            : undefined
        }
        confirmLabel="确认归档"
        variant="danger"
        busy={archiveBusy}
        onConfirm={() => void confirmArchiveAccount()}
        onCancel={() => setArchivingAccount(null)}
      />
    </main>
  );
}

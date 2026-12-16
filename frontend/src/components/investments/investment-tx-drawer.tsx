"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { Check, Search, X } from "lucide-react";
import { ApiError } from "@/lib/api/client";
import {
  type InvestmentEventType,
  type InvestmentTxOut,
  createInvestmentTransaction,
  updateInvestmentTransaction,
} from "@/lib/api/investments";
import { type AccountOut, generateIdempotencyKey } from "@/lib/api/ledger";
import { type AssetClass, type AssetSearchItem, searchAssets } from "@/lib/api/market";

export interface InvestmentDrawerPrefill {
  accountId?: string;
  assetId?: string;
  assetClass?: AssetClass;
  symbol?: string;
  assetName?: string;
  currency?: string;
  eventType?: InvestmentEventType;
}

interface InvestmentTxDrawerProps {
  open: boolean;
  accounts: AccountOut[];
  prefill?: InvestmentDrawerPrefill | null;
  editingTx?: InvestmentTxOut | null;
  onClose: () => void;
  onCreated: (tx: InvestmentTxOut) => void;
  onUpdated?: (tx: InvestmentTxOut) => void;
}

const EVENT_OPTIONS: { value: InvestmentEventType; label: string }[] = [
  { value: "INITIAL", label: "快速建档" },
  { value: "BUY", label: "买入" },
  { value: "SELL", label: "卖出" },
  { value: "DIVIDEND_CASH", label: "现金分红" },
  { value: "DIVIDEND_REINVEST", label: "红利再投" },
  { value: "SPLIT", label: "拆/合股" },
  { value: "AIRDROP", label: "空投" },
  { value: "ADJUST", label: "手工调整" },
];

const ASSET_CLASS_OPTIONS: { value: AssetClass; label: string; defaultCcy: string }[] = [
  { value: "CN_STOCK", label: "A 股 / 场内 ETF", defaultCcy: "CNY" },
  { value: "HK_STOCK", label: "港股", defaultCcy: "HKD" },
  { value: "US_STOCK", label: "美股", defaultCcy: "USD" },
  { value: "CN_FUND", label: "公募基金", defaultCcy: "CNY" },
  { value: "CN_QDII", label: "QDII 基金", defaultCcy: "CNY" },
  { value: "CRYPTO", label: "加密货币", defaultCcy: "USD" },
];

function toLocalDateTimeInput(d = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(
    d.getHours(),
  )}:${pad(d.getMinutes())}`;
}

export function InvestmentTxDrawer({
  open,
  accounts,
  prefill,
  editingTx,
  onClose,
  onCreated,
  onUpdated,
}: InvestmentTxDrawerProps) {
  const activeAccounts = useMemo(() => accounts.filter((a) => !a.is_archived), [accounts]);
  const isEditMode = Boolean(editingTx);

  const [eventType, setEventType] = useState<InvestmentEventType>("BUY");
  const [accountId, setAccountId] = useState("");
  const [assetId, setAssetId] = useState<string | null>(null);
  const [assetClass, setAssetClass] = useState<AssetClass>("US_STOCK");
  const [symbol, setSymbol] = useState("");
  const [assetName, setAssetName] = useState("");
  const [currency, setCurrency] = useState("USD");

  const [quantityDelta, setQuantityDelta] = useState("");
  const [unitPrice, setUnitPrice] = useState("");
  const [fee, setFee] = useState("0");
  const [fxRateUsed, setFxRateUsed] = useState("");
  const [occurredAt, setOccurredAt] = useState(() => toLocalDateTimeInput());
  const [note, setNote] = useState("");
  const [linkCash, setLinkCash] = useState(true);
  const [cashAccountId, setCashAccountId] = useState("");
  const [syncLinkedCashOnEdit, setSyncLinkedCashOnEdit] = useState(true);

  const [searchQuery, setSearchQuery] = useState("");
  const [searching, setSearching] = useState(false);
  const [searchResults, setSearchResults] = useState<AssetSearchItem[]>([]);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const wasOpenRef = useRef(false);
  const activeAccountsRef = useRef(activeAccounts);
  activeAccountsRef.current = activeAccounts;

  // Only reset form fields on closed -> open transition (never on background accounts refresh)
  useEffect(() => {
    const justOpened = open && !wasOpenRef.current;
    wasOpenRef.current = open;
    if (!justOpened) return;

    const currentAccounts = activeAccountsRef.current;
    setError(null);
    setSearchQuery("");
    setSearchResults([]);
    setSyncLinkedCashOnEdit(true);

    if (editingTx) {
      setEventType(editingTx.event_type);
      setAccountId(editingTx.account_id);
      setCashAccountId(editingTx.account_id);
      setAssetId(editingTx.asset_id);
      setAssetClass(editingTx.asset_class);
      setSymbol(editingTx.symbol);
      setAssetName(editingTx.asset_name);
      setCurrency(editingTx.currency);
      setQuantityDelta(editingTx.quantity_delta);
      setUnitPrice(editingTx.unit_price);
      setFee(editingTx.fee);
      setFxRateUsed(editingTx.fx_rate_used);
      setOccurredAt(toLocalDateTimeInput(new Date(editingTx.occurred_at)));
      setNote(editingTx.note ?? "");
      setLinkCash(Boolean(editingTx.linked_tx_id));
      return;
    }

    setOccurredAt(toLocalDateTimeInput());
    setQuantityDelta("");
    setUnitPrice("");
    setFee("0");
    setFxRateUsed("");
    setNote("");
    const initialEvent = prefill?.eventType ?? "BUY";
    setLinkCash(
      initialEvent === "BUY" || initialEvent === "SELL" || initialEvent === "DIVIDEND_CASH",
    );

    const preferredAccount =
      prefill?.accountId ??
      currentAccounts.find(
        (a) => a.account_type === "brokerage_cash" || a.account_type === "exchange_cash",
      )?.id ??
      currentAccounts[0]?.id ??
      "";
    setAccountId(preferredAccount);
    setCashAccountId(preferredAccount);
    setEventType(initialEvent);
    setAssetId(prefill?.assetId ?? null);
    setAssetClass(prefill?.assetClass ?? "US_STOCK");
    setSymbol(prefill?.symbol ?? "");
    setAssetName(prefill?.assetName ?? "");
    setCurrency(prefill?.currency ?? "USD");
  }, [open, prefill, editingTx]);

  // If drawer opened before accounts finished loading, fill empty accountId without wiping user input
  useEffect(() => {
    if (!open || activeAccounts.length === 0) return;
    if (!accountId) {
      const fallback =
        prefill?.accountId ??
        activeAccounts.find(
          (a) => a.account_type === "brokerage_cash" || a.account_type === "exchange_cash",
        )?.id ??
        activeAccounts[0].id;
      setAccountId(fallback);
      if (!cashAccountId) setCashAccountId(fallback);
    }
  }, [open, activeAccounts, accountId, cashAccountId, prefill]);

  useEffect(() => {
    if (!open) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, onClose]);

  if (!open) return null;

  const canLinkCash =
    eventType === "BUY" || eventType === "SELL" || eventType === "DIVIDEND_CASH";
  const isSplit = eventType === "SPLIT";
  const isDividendCash = eventType === "DIVIDEND_CASH";

  async function handleSearch() {
    const q = searchQuery.trim();
    if (!q) return;
    setSearching(true);
    setError(null);
    try {
      const res = await searchAssets(q);
      setSearchResults(res.items ?? []);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "标的搜索失败");
    } finally {
      setSearching(false);
    }
  }

  function pickSearchResult(item: AssetSearchItem) {
    setAssetId(item.asset_id ?? null);
    setAssetClass(item.asset_class);
    setSymbol(item.symbol);
    setAssetName(item.name);
    setCurrency(item.currency);
    setSearchResults([]);
    setSearchQuery(`${item.symbol} ${item.name}`);
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    if (!accountId) {
      setError("请先在消费账本或设置中创建至少一个账户");
      return;
    }
    if (!assetId && !symbol.trim()) {
      setError("请搜索选择标的，或手动输入标的代码");
      return;
    }

    const qtyStr = quantityDelta.trim() || "0";
    const priceStr = unitPrice.trim() || "0";
    const feeStr = fee.trim() || "0";
    if (!/^-?\d+(\.\d+)?$/.test(qtyStr) || !/^\d+(\.\d+)?$/.test(priceStr)) {
      setError("数量或价格格式无效");
      return;
    }
    if (fxRateUsed.trim() && !/^\d+(\.\d+)?$/.test(fxRateUsed.trim())) {
      setError("汇率格式无效");
      return;
    }

    setSubmitting(true);
    try {
      if (editingTx) {
        const updated = await updateInvestmentTransaction(editingTx.id, {
          account_id: accountId,
          event_type: eventType,
          quantity_delta: qtyStr,
          unit_price: priceStr,
          fee: feeStr,
          fx_rate_used: fxRateUsed.trim() || null,
          occurred_at: new Date(occurredAt).toISOString(),
          note: note.trim() || null,
          sync_linked_cash_account: syncLinkedCashOnEdit,
        });
        onUpdated?.(updated);
        onClose();
        return;
      }

      const created = await createInvestmentTransaction(
        {
          account_id: accountId,
          asset_id: assetId,
          asset_class: assetId ? null : assetClass,
          symbol: assetId ? null : symbol.trim().toUpperCase(),
          asset_name: assetId ? null : (assetName.trim() || symbol.trim().toUpperCase()),
          event_type: eventType,
          quantity_delta: qtyStr,
          unit_price: priceStr,
          fee: feeStr,
          currency: currency.trim().toUpperCase() || null,
          fx_rate_used: fxRateUsed.trim() || null,
          occurred_at: new Date(occurredAt).toISOString(),
          note: note.trim() || null,
          link_cash_account: canLinkCash ? linkCash : false,
          cash_account_id: canLinkCash && linkCash && cashAccountId ? cashAccountId : null,
        },
        generateIdempotencyKey(),
      );
      onCreated(created);
      onClose();
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "录入投资事件失败");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div
      className="fixed inset-0 z-50 flex justify-end bg-foreground/30 backdrop-blur-[2px]"
      role="dialog"
      aria-modal="true"
      aria-labelledby="inv-drawer-title"
      onClick={onClose}
    >
      <div
        className="flex h-full w-full max-w-md flex-col border-l border-border bg-surface text-foreground"
        style={{ boxShadow: "var(--card-shadow)" }}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between border-b border-border px-5 py-4">
          <h2 id="inv-drawer-title" className="text-base font-semibold">
            {isEditMode ? "编辑投资流水" : "录入持仓 / 投资事件"}
          </h2>
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭持仓录入抽屉"
            className="border border-border bg-background p-1.5 text-muted-foreground hover:border-primary hover:text-foreground"
            style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="flex-1 space-y-4 overflow-y-auto px-5 py-4">
          {error ? (
            <div
              className="border border-pnl-up/40 bg-background px-3 py-2 text-xs text-pnl-up"
              style={{ borderRadius: "var(--radius)" }}
            >
              {error}
            </div>
          ) : null}

          {/* 事件类型 */}
          <div>
            <label className="block text-xs font-medium text-muted-foreground">事件类型</label>
            <div className="mt-1.5 grid grid-cols-4 gap-1.5">
              {EVENT_OPTIONS.map((opt) => (
                <button
                  key={opt.value}
                  type="button"
                  onClick={() => {
                    setEventType(opt.value);
                    setLinkCash(
                      opt.value === "BUY" ||
                        opt.value === "SELL" ||
                        opt.value === "DIVIDEND_CASH",
                    );
                  }}
                  className={`border px-2 py-1.5 text-xs font-medium transition-colors ${
                    eventType === opt.value
                      ? "border-primary bg-primary/10 text-primary"
                      : "border-border bg-background text-muted-foreground hover:border-primary/50"
                  }`}
                  style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
                >
                  {opt.label}
                </button>
              ))}
            </div>
          </div>

          {/* 标的搜索补全（新建模式）或只读标的卡片（编辑模式） */}
          {isEditMode && editingTx ? (
            <div
              className="border border-border bg-background px-3 py-2.5 text-xs"
              style={{ borderRadius: "var(--radius)" }}
            >
              <div className="font-semibold text-foreground">
                {editingTx.asset_name}{" "}
                <span className="font-normal text-muted-foreground tabular-nums">
                  ({editingTx.symbol})
                </span>
              </div>
              <div className="mt-0.5 text-[11px] text-muted-foreground">
                {editingTx.asset_class} · 交易币种 {editingTx.currency}
              </div>
            </div>
          ) : (
            <>
              <div>
                <label htmlFor="inv-asset-search" className="block text-xs font-medium text-muted-foreground">
                  搜索跨市场标的（代码或名称）
                </label>
                <div className="mt-1 flex gap-2">
                  <input
                    id="inv-asset-search"
                    type="text"
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === "Enter") {
                        e.preventDefault();
                        void handleSearch();
                      }
                    }}
                    placeholder="如 AAPL / 600519 / 00700 / 270042 / BTCUSDT"
                    className="min-w-0 flex-1 border border-border bg-background px-3 py-2 text-sm text-foreground focus:border-primary focus:outline-none"
                    style={{ borderRadius: "var(--radius)" }}
                  />
                  <button
                    type="button"
                    disabled={searching}
                    onClick={handleSearch}
                    aria-label="搜索标的"
                    className="inline-flex items-center gap-1 border border-border bg-background px-3 py-2 text-xs font-medium text-foreground hover:border-primary disabled:opacity-50"
                    style={{ borderRadius: "var(--radius)" }}
                  >
                    <Search className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>{searching ? "搜索中" : "搜索"}</span>
                  </button>
                </div>
                {searchResults.length > 0 ? (
                  <div
                    className="mt-1.5 max-h-40 overflow-y-auto border border-border bg-background"
                    style={{ borderRadius: "var(--radius)" }}
                  >
                    {searchResults.map((item) => (
                      <button
                        key={`${item.asset_class}:${item.symbol}`}
                        type="button"
                        onClick={() => pickSearchResult(item)}
                        className="flex w-full items-center justify-between gap-2 border-b border-border px-3 py-2 text-left text-xs last:border-b-0 hover:bg-primary/10"
                      >
                        <span className="min-w-0 truncate">
                          <span className="font-semibold tabular-nums">{item.symbol}</span>
                          <span className="ml-2 text-muted-foreground">{item.name}</span>
                        </span>
                        <span className="shrink-0 text-[10px] text-muted-foreground">
                          {item.asset_class} · {item.currency}
                        </span>
                      </button>
                    ))}
                  </div>
                ) : null}
              </div>

              {/* 标的明细 */}
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label htmlFor="inv-asset-class" className="block text-xs font-medium text-muted-foreground">
                    市场类别
                  </label>
                  <select
                    id="inv-asset-class"
                    value={assetClass}
                    onChange={(e) => {
                      const next = e.target.value as AssetClass;
                      setAssetId(null);
                      setAssetClass(next);
                      const found = ASSET_CLASS_OPTIONS.find((o) => o.value === next);
                      if (found) setCurrency(found.defaultCcy);
                    }}
                    className="mt-1 w-full border border-border bg-background px-2.5 py-2 text-sm text-foreground focus:border-primary focus:outline-none"
                    style={{ borderRadius: "var(--radius)" }}
                  >
                    {ASSET_CLASS_OPTIONS.map((o) => (
                      <option key={o.value} value={o.value}>
                        {o.label}
                      </option>
                    ))}
                  </select>
                </div>
                <div>
                  <label htmlFor="inv-symbol" className="block text-xs font-medium text-muted-foreground">
                    标的代码
                  </label>
                  <input
                    id="inv-symbol"
                    type="text"
                    value={symbol}
                    onChange={(e) => {
                      setAssetId(null);
                      setSymbol(e.target.value.toUpperCase());
                    }}
                    placeholder="如 AAPL / 270042"
                    className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                    style={{ borderRadius: "var(--radius)" }}
                  />
                </div>
              </div>

              <div className="grid grid-cols-3 gap-3">
                <div className="col-span-2">
                  <label htmlFor="inv-name" className="block text-xs font-medium text-muted-foreground">
                    标的名称
                  </label>
                  <input
                    id="inv-name"
                    type="text"
                    value={assetName}
                    onChange={(e) => setAssetName(e.target.value)}
                    placeholder="可选，留空默认使用代码"
                    className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground focus:border-primary focus:outline-none"
                    style={{ borderRadius: "var(--radius)" }}
                  />
                </div>
                <div>
                  <label htmlFor="inv-ccy" className="block text-xs font-medium text-muted-foreground">
                    交易币种
                  </label>
                  <input
                    id="inv-ccy"
                    type="text"
                    value={currency}
                    onChange={(e) => setCurrency(e.target.value.toUpperCase())}
                    className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                    style={{ borderRadius: "var(--radius)" }}
                  />
                </div>
              </div>
            </>
          )}

          {/* 所属账户 */}
          <div>
            <label htmlFor="inv-account" className="block text-xs font-medium text-muted-foreground">
              持仓账户
            </label>
            <select
              id="inv-account"
              value={accountId}
              onChange={(e) => {
                const nextId = e.target.value;
                setAccountId(nextId);
                setCashAccountId(nextId);
              }}
              className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground focus:border-primary focus:outline-none"
              style={{ borderRadius: "var(--radius)" }}
            >
              {activeAccounts.map((acc) => (
                <option key={acc.id} value={acc.id}>
                  {acc.name} ({acc.currency})
                </option>
              ))}
            </select>
          </div>

          {/* 数量与价格 */}
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label htmlFor="inv-qty" className="block text-xs font-medium text-muted-foreground">
                {isSplit
                  ? "拆合比例（如 2 或 0.5）"
                  : isDividendCash
                    ? "分红股数（可选）"
                    : "数量 / 份额"}
              </label>
              <input
                id="inv-qty"
                type="text"
                inputMode="decimal"
                value={quantityDelta}
                onChange={(e) => setQuantityDelta(e.target.value)}
                placeholder={isSplit ? "2" : "100"}
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
            <div>
              <label htmlFor="inv-price" className="block text-xs font-medium text-muted-foreground">
                {isDividendCash ? "每股分红 / 总分红额" : "成交单价 / 均价"}
              </label>
              <input
                id="inv-price"
                type="text"
                inputMode="decimal"
                value={unitPrice}
                onChange={(e) => setUnitPrice(e.target.value)}
                placeholder={isSplit ? "0" : "0.00"}
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label htmlFor="inv-fee" className="block text-xs font-medium text-muted-foreground">
                手续费 / 税费
              </label>
              <input
                id="inv-fee"
                type="text"
                inputMode="decimal"
                value={fee}
                onChange={(e) => setFee(e.target.value)}
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
            <div>
              <label htmlFor="inv-fx" className="block text-xs font-medium text-muted-foreground">
                折算汇率（留空自动取实时）
              </label>
              <input
                id="inv-fx"
                type="text"
                inputMode="decimal"
                value={fxRateUsed}
                onChange={(e) => setFxRateUsed(e.target.value)}
                placeholder="如 7.25"
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
          </div>

          {/* 联动资金户 */}
          {isEditMode ? (
            editingTx?.linked_tx_id && accountId !== editingTx.account_id ? (
              <div
                className="border border-border bg-background p-3"
                style={{ borderRadius: "var(--radius)" }}
              >
                <label className="flex cursor-pointer items-center gap-2 text-xs font-medium text-foreground">
                  <input
                    type="checkbox"
                    checked={syncLinkedCashOnEdit}
                    onChange={(e) => setSyncLinkedCashOnEdit(e.target.checked)}
                  />
                  <span>同步将原账户扣款/回款流水搬迁至新持仓账户</span>
                </label>
              </div>
            ) : null
          ) : canLinkCash ? (() => {
            const selectedCashAcc = activeAccounts.find((a) => a.id === (cashAccountId || accountId));
            const qtyNum = Number(quantityDelta) || 0;
            const priceNum = Number(unitPrice) || 0;
            const feeNum = Number(fee) || 0;
            const fxNum = Number(fxRateUsed) || 1;
            const nativeTotal =
              eventType === "BUY"
                ? Math.abs(qtyNum) * priceNum + feeNum
                : eventType === "SELL"
                  ? Math.max(0, Math.abs(qtyNum) * priceNum - feeNum)
                  : qtyNum > 0 && priceNum > 0
                    ? qtyNum * priceNum - feeNum
                    : priceNum - feeNum;
            const isCrossCcy = Boolean(
              selectedCashAcc &&
                currency &&
                selectedCashAcc.currency.toUpperCase() !== currency.toUpperCase(),
            );
            const estCashImpact = isCrossCcy ? nativeTotal * fxNum : nativeTotal;
            const cashBalNum = Number(selectedCashAcc?.current_balance ?? 0);
            const willGoNegative =
              linkCash &&
              eventType === "BUY" &&
              selectedCashAcc &&
              selectedCashAcc.account_type !== "credit_card" &&
              estCashImpact > 0 &&
              cashBalNum < estCashImpact;

            return (
              <div
                className="space-y-2 border border-border bg-background p-3"
                style={{ borderRadius: "var(--radius)" }}
              >
                <label className="flex cursor-pointer items-center gap-2 text-xs font-medium text-foreground">
                  <input
                    type="checkbox"
                    checked={linkCash}
                    onChange={(e) => setLinkCash(e.target.checked)}
                  />
                  <span>
                    {eventType === "BUY"
                      ? "同步扣减对应资金账户余额（默认开启）"
                      : "同步增加对应资金账户余额（默认开启）"}
                  </span>
                </label>
                {linkCash ? (
                  <>
                    <select
                      value={cashAccountId}
                      onChange={(e) => setCashAccountId(e.target.value)}
                      className="w-full border border-border bg-surface px-2.5 py-1.5 text-xs text-foreground focus:border-primary focus:outline-none"
                      style={{ borderRadius: "calc(var(--radius) * 0.75)" }}
                    >
                      {activeAccounts.map((acc) => (
                        <option key={acc.id} value={acc.id}>
                          {acc.name}（余额 {acc.current_balance} {acc.currency}）
                        </option>
                      ))}
                    </select>
                    {isCrossCcy && nativeTotal > 0 ? (
                      <p className="text-[11px] text-muted-foreground tabular-nums">
                        跨币种联动：按汇率自动折算为 {selectedCashAcc?.currency}
                        {fxRateUsed.trim()
                          ? `（预计 ${estCashImpact.toFixed(2)} ${selectedCashAcc?.currency}）`
                          : "（留空汇率将按实时汇率折算）"}
                      </p>
                    ) : null}
                    {willGoNegative ? (
                      <p className="text-[11px] text-pnl-up">
                        提示：当前资金户余额不足，提交后余额将暂时变为负数，可稍后补录转账或校准余额。
                      </p>
                    ) : null}
                  </>
                ) : null}
              </div>
            );
          })() : null}

          <div className="grid grid-cols-1 gap-3">
            <div>
              <label htmlFor="inv-occurred" className="block text-xs font-medium text-muted-foreground">
                发生时间
              </label>
              <input
                id="inv-occurred"
                type="datetime-local"
                value={occurredAt}
                onChange={(e) => setOccurredAt(e.target.value)}
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground tabular-nums focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
            <div>
              <label htmlFor="inv-note" className="block text-xs font-medium text-muted-foreground">
                备注
              </label>
              <input
                id="inv-note"
                type="text"
                value={note}
                onChange={(e) => setNote(e.target.value)}
                placeholder="可选备注"
                className="mt-1 w-full border border-border bg-background px-3 py-2 text-sm text-foreground focus:border-primary focus:outline-none"
                style={{ borderRadius: "var(--radius)" }}
              />
            </div>
          </div>

          <div className="flex items-center justify-end gap-2 border-t border-border pt-4">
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
              disabled={submitting}
              className="inline-flex items-center gap-1.5 bg-primary px-4 py-2 text-sm font-medium text-primary-foreground hover:opacity-90 disabled:opacity-50"
              style={{ borderRadius: "var(--radius)" }}
            >
              <Check className="h-4 w-4" aria-hidden="true" />
              <span>{submitting ? "提交中..." : isEditMode ? "保存修改" : "确认录入"}</span>
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

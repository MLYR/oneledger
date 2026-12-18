"use client";

import { useEffect, useMemo, useState } from "react";
import { Check, Search } from "lucide-react";
import { toast } from "sonner";
import { DateTimePicker } from "@/components/ui/date-picker";
import { UiSelect } from "@/components/ui/ui-select";
import { ApiError } from "@/lib/api/client";
import {
  type InvestmentEventType,
  createInvestmentTransaction,
} from "@/lib/api/investments";
import { type AccountOut, generateIdempotencyKey } from "@/lib/api/ledger";
import { type AssetClass, type AssetSearchItem, searchAssets } from "@/lib/api/market";

interface QuickInvestmentFormProps {
  activeAccounts: AccountOut[];
  onClose: () => void;
  onCreated: () => void;
}

const INV_MODES: Array<{ value: InvestmentEventType; label: string }> = [
  { value: "INITIAL", label: "建仓" },
  { value: "BUY", label: "买入" },
  { value: "SELL", label: "卖出" },
  { value: "DIVIDEND_CASH", label: "现金分红" },
];

const ASSET_CLASSES: Array<{ value: AssetClass; label: string; ccy: string }> = [
  { value: "CN_STOCK", label: "A股/ETF", ccy: "CNY" },
  { value: "HK_STOCK", label: "港股", ccy: "HKD" },
  { value: "US_STOCK", label: "美股", ccy: "USD" },
  { value: "CN_FUND", label: "公募基金", ccy: "CNY" },
  { value: "CN_QDII", label: "QDII基金", ccy: "CNY" },
  { value: "CRYPTO", label: "加密货币", ccy: "USD" },
];

function toLocalDateTime(d = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(
    d.getHours(),
  )}:${pad(d.getMinutes())}`;
}

export function QuickInvestmentForm({
  activeAccounts,
  onClose,
  onCreated,
}: QuickInvestmentFormProps) {
  const preferredAccount = useMemo(
    () =>
      activeAccounts.find(
        (a) => a.account_type === "brokerage_cash" || a.account_type === "exchange_cash",
      ) ?? activeAccounts[0],
    [activeAccounts],
  );

  const [eventType, setEventType] = useState<InvestmentEventType>("BUY");
  const [accountId, setAccountId] = useState(() => preferredAccount?.id ?? "");
  const [cashAccountId, setCashAccountId] = useState(() => preferredAccount?.id ?? "");
  const [linkCash, setLinkCash] = useState(true);
  const [assetId, setAssetId] = useState<string | null>(null);
  const [assetClass, setAssetClass] = useState<AssetClass>("CN_STOCK");
  const [symbol, setSymbol] = useState("");
  const [assetName, setAssetName] = useState("");
  const [currency, setCurrency] = useState("CNY");
  const [quantity, setQuantity] = useState("");
  const [unitPrice, setUnitPrice] = useState("");
  const [fee, setFee] = useState("0");
  const [occurredAt, setOccurredAt] = useState(() => toLocalDateTime());
  const [note, setNote] = useState("");

  const [searchQuery, setSearchQuery] = useState("");
  const [searching, setSearching] = useState(false);
  const [hits, setHits] = useState<AssetSearchItem[]>([]);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (!accountId && preferredAccount) {
      setAccountId(preferredAccount.id);
      setCashAccountId(preferredAccount.id);
    }
  }, [accountId, preferredAccount]);

  useEffect(() => {
    const q = searchQuery.trim();
    if (q.length < 2) {
      setHits([]);
      return;
    }
    let cancelled = false;
    const t = window.setTimeout(() => {
      setSearching(true);
      searchAssets(q)
        .then((res) => {
          if (!cancelled) setHits((res.items ?? []).slice(0, 6));
        })
        .catch(() => {
          if (!cancelled) setHits([]);
        })
        .finally(() => {
          if (!cancelled) setSearching(false);
        });
    }, 260);
    return () => {
      cancelled = true;
      window.clearTimeout(t);
    };
  }, [searchQuery]);

  const canLinkCash = eventType === "BUY" || eventType === "SELL" || eventType === "DIVIDEND_CASH";
  const isDividend = eventType === "DIVIDEND_CASH";

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError(null);
    if (!accountId) {
      setError("请先在「账户」创建持仓账户");
      return;
    }
    if (!symbol.trim()) {
      setError("请输入或搜索标的代码（如 AAPL / 600519 / 012922）");
      return;
    }
    if (!isDividend && (!quantity.trim() || Number(quantity) <= 0)) {
      setError("请输入大于 0 的数量或份额");
      return;
    }
    if (!unitPrice.trim() || Number(unitPrice) < 0) {
      setError(isDividend ? "请输入分红金额" : "请输入有效成交单价");
      return;
    }

    setSubmitting(true);
    try {
      await createInvestmentTransaction(
        {
          account_id: accountId,
          event_type: eventType,
          asset_id: assetId,
          asset_class: assetClass,
          symbol: symbol.trim().toUpperCase(),
          asset_name: assetName.trim() || symbol.trim().toUpperCase(),
          currency: currency.trim().toUpperCase() || "CNY",
          quantity_delta: isDividend ? quantity.trim() || "0" : quantity.trim(),
          unit_price: unitPrice.trim(),
          fee: fee.trim() || "0",
          occurred_at: new Date(occurredAt).toISOString(),
          note: note.trim() || null,
          link_cash_account: canLinkCash ? linkCash : false,
          cash_account_id: canLinkCash && linkCash ? cashAccountId || accountId : null,
        },
        generateIdempotencyKey(),
      );
      toast.success(`投资记录已入账：${assetName.trim() || symbol.trim().toUpperCase()}`);
      onCreated();
      onClose();
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "录入投资记录失败");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <form onSubmit={handleSubmit} className="space-y-3">
      {/* Event Type Switch */}
      <div className="grid grid-cols-4 gap-1.5">
        {INV_MODES.map((m) => (
          <button
            key={m.value}
            type="button"
            onClick={() => setEventType(m.value)}
            className={`rounded-[var(--radius-sm)] border px-2 py-1.5 text-xs font-medium transition-colors ${
              eventType === m.value
                ? "border-primary bg-primary text-primary-foreground"
                : "border-border bg-surface-subtle text-foreground hover:border-accent-border"
            }`}
          >
            {m.label}
          </button>
        ))}
      </div>

      {/* Asset Live Search */}
      <div className="relative">
        <div className="relative flex items-center">
          <Search className="pointer-events-none absolute left-2.5 h-3.5 w-3.5 text-muted-foreground" />
          <input
            type="text"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="搜索股票/基金/ETF 代码或名称..."
            className="ol-input h-9 w-full pr-8 pl-8 text-xs"
          />
          {searching ? (
            <span className="ol-ring-arc absolute right-2.5 text-primary" aria-hidden="true" />
          ) : null}
        </div>
        {hits.length > 0 ? (
          <div className="ol-dialog-panel absolute right-0 left-0 z-20 mt-1 max-h-44 overflow-y-auto p-1 text-xs">
            {hits.map((h) => (
              <button
                key={`${h.asset_class}:${h.symbol}`}
                type="button"
                onClick={() => {
                  setAssetId(h.asset_id ?? null);
                  setAssetClass(h.asset_class);
                  setSymbol(h.symbol);
                  setAssetName(h.name);
                  setCurrency(h.currency);
                  setHits([]);
                  setSearchQuery("");
                }}
                className="flex w-full items-center justify-between gap-2 rounded-[var(--radius-sm)] px-2.5 py-1.5 text-left hover:bg-accent-soft"
              >
                <span className="truncate font-medium text-foreground">
                  <strong className="font-mono">{h.symbol}</strong> {h.name}
                </span>
                <span className="shrink-0 text-[10.5px] text-muted-foreground">
                  {h.asset_class} · {h.currency}
                </span>
              </button>
            ))}
          </div>
        ) : null}
      </div>

      <div className="grid grid-cols-3 gap-2">
        <div>
          <span className="mb-1 block text-[11px] text-muted-foreground">市场</span>
          <UiSelect
            ariaLabel="市场类别"
            size="sm"
            value={assetClass}
            onValueChange={(v) => {
              const next = v as AssetClass;
              setAssetId(null);
              setAssetClass(next);
              const meta = ASSET_CLASSES.find((c) => c.value === next);
              if (meta) setCurrency(meta.ccy);
            }}
            options={ASSET_CLASSES.map((c) => ({ value: c.value, label: c.label }))}
          />
        </div>
        <div>
          <span className="mb-1 block text-[11px] text-muted-foreground">代码</span>
          <input
            type="text"
            value={symbol}
            onChange={(e) => {
              setAssetId(null);
              setSymbol(e.target.value.toUpperCase());
            }}
            placeholder="012922 / AAPL"
            className="ol-input h-8 w-full px-2.5 text-xs font-mono uppercase"
          />
        </div>
        <div>
          <span className="mb-1 block text-[11px] text-muted-foreground">名称</span>
          <input
            type="text"
            value={assetName}
            onChange={(e) => setAssetName(e.target.value)}
            placeholder="选填"
            className="ol-input h-8 w-full px-2.5 text-xs"
          />
        </div>
      </div>

      <div className="grid grid-cols-3 gap-2">
        <div>
          <span className="mb-1 block text-[11px] text-muted-foreground">
            {isDividend ? "分红股数" : "数量/份额"}
          </span>
          <input
            type="text"
            inputMode="decimal"
            value={quantity}
            onChange={(e) => setQuantity(e.target.value)}
            placeholder={isDividend ? "可选" : "100"}
            className="ol-input h-8 w-full px-2.5 text-xs tabular-nums"
          />
        </div>
        <div>
          <span className="mb-1 block text-[11px] text-muted-foreground">
            {isDividend ? `分红(${currency})` : `单价(${currency})`}
          </span>
          <input
            type="text"
            inputMode="decimal"
            value={unitPrice}
            onChange={(e) => setUnitPrice(e.target.value)}
            placeholder="0.00"
            className="ol-input h-8 w-full px-2.5 text-xs tabular-nums"
          />
        </div>
        <div>
          <span className="mb-1 block text-[11px] text-muted-foreground">手续费</span>
          <input
            type="text"
            inputMode="decimal"
            value={fee}
            onChange={(e) => setFee(e.target.value)}
            className="ol-input h-8 w-full px-2.5 text-xs tabular-nums"
          />
        </div>
      </div>

      <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
        <div>
          <span className="mb-1 block text-[11px] text-muted-foreground">持仓账户</span>
          <UiSelect
            ariaLabel="持仓账户"
            size="sm"
            value={accountId}
            onValueChange={(id) => {
              setAccountId(id);
              setCashAccountId(id);
            }}
            options={activeAccounts.map((a) => ({
              value: a.id,
              label: `${a.name} (${a.currency})`,
            }))}
          />
        </div>
        <div>
          <span className="mb-1 block text-[11px] text-muted-foreground">发生时间</span>
          <DateTimePicker value={occurredAt} onChange={setOccurredAt} ariaLabel="发生时间" className="h-8" />
        </div>
      </div>

      {canLinkCash ? (
        <div className="ol-metric-well space-y-2 p-2.5 text-xs">
          <label className="flex cursor-pointer items-center gap-2">
            <input
              type="checkbox"
              checked={linkCash}
              onChange={(e) => setLinkCash(e.target.checked)}
            />
            <span>
              {eventType === "BUY" ? "同步扣减资金账户余额" : "同步回款至资金账户"}
            </span>
          </label>
          {linkCash ? (
            <UiSelect
              ariaLabel="联动资金账户"
              size="sm"
              value={cashAccountId}
              onValueChange={setCashAccountId}
              options={activeAccounts.map((a) => ({
                value: a.id,
                label: `${a.name} (余额 ${a.current_balance} ${a.currency})`,
              }))}
            />
          ) : null}
        </div>
      ) : null}

      <input
        type="text"
        value={note}
        onChange={(e) => setNote(e.target.value)}
        placeholder="备注（可选）"
        className="ol-input h-8 w-full px-2.5 text-xs"
      />

      {error ? (
        <p className="ol-danger-box px-3 py-2 text-xs font-medium" role="alert">
          {error}
        </p>
      ) : null}

      <div className="flex items-center justify-end gap-2 pt-1">
        <button type="button" onClick={onClose} className="ol-tool-btn">
          取消
        </button>
        <button
          type="submit"
          disabled={submitting || activeAccounts.length === 0}
          className="ol-tool-btn-primary"
        >
          <Check className="h-3.5 w-3.5" aria-hidden="true" />
          <span>{submitting ? "提交中..." : "录入持仓"}</span>
        </button>
      </div>
    </form>
  );
}

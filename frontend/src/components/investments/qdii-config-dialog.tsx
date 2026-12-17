"use client";

import { useEffect, useState } from "react";
import { Save, SlidersHorizontal, X } from "lucide-react";
import { formatSigned } from "@/components/investments/positions-table";
import { QdiiTop10Table } from "@/components/investments/qdii-top10-table";
import { ApiError } from "@/lib/api/client";
import {
  type QdiiPresetItem,
  type QdiiValuationConfigOut,
  fetchQdiiConfig,
  refreshQdiiTop10,
  updateQdiiConfig,
} from "@/lib/api/market";

interface QdiiConfigDialogProps {
  open: boolean;
  assetId: string | null;
  assetLabel?: string;
  onClose: () => void;
  onSaved?: (config: QdiiValuationConfigOut) => void;
}

type QdiiMode = QdiiValuationConfigOut["mode"];
type ProxyMarket = NonNullable<QdiiValuationConfigOut["proxy_market"]>;

const MODE_OPTIONS: { value: QdiiMode; label: string; desc: string }[] = [
  { value: "auto", label: "自动三级估值", desc: "优先指数映射，缺失时降级季报重仓或官方净值" },
  { value: "proxy_index", label: "指数 / ETF 映射", desc: "按指定海外标的涨跌幅 × 仓位系数 + 汇率变动" },
  { value: "top10_holdings", label: "季报前十大重仓", desc: "按季报重仓股权重实时穿透加权计算" },
];

const MARKET_OPTIONS: { value: ProxyMarket; label: string }[] = [
  { value: "US_STOCK", label: "美股 / ETF (US_STOCK)" },
  { value: "HK_STOCK", label: "港股 / ETF (HK_STOCK)" },
  { value: "INDEX", label: "海外指数 (INDEX)" },
  { value: "CN_STOCK", label: "A 股 / 场内 ETF (CN_STOCK)" },
];

const COMMON_FX_PAIRS = ["USDCNY", "HKDCNY", "JPYCNY", "EURCNY", "GBPCNY"];

export function QdiiConfigDialog({ open, assetId, assetLabel, onClose, onSaved }: QdiiConfigDialogProps) {
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [refreshingTop10, setRefreshingTop10] = useState(false);
  const [refreshingQuotes, setRefreshingQuotes] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  const [config, setConfig] = useState<QdiiValuationConfigOut | null>(null);
  const [mode, setMode] = useState<QdiiMode>("auto");
  const [proxySymbol, setProxySymbol] = useState("");
  const [proxyMarket, setProxyMarket] = useState<ProxyMarket>("US_STOCK");
  const [equityRatio, setEquityRatio] = useState("0.9300");
  const [fxPair, setFxPair] = useState("USDCNY");

  useEffect(() => {
    if (!open || !assetId) return;
    let cancelled = false;
    setLoading(true);
    setError(null);
    setNotice(null);
    fetchQdiiConfig(assetId)
      .then((data) => {
        if (cancelled) return;
        setConfig(data);
        setMode(data.mode);
        setProxySymbol(data.proxy_symbol ?? "");
        setProxyMarket(data.proxy_market ?? "US_STOCK");
        setEquityRatio(data.equity_ratio ?? "0.9000");
        setFxPair(data.fx_pair ?? "USDCNY");
      })
      .catch((err: unknown) => {
        if (!cancelled) setError(err instanceof ApiError ? err.message : "加载 QDII 估值配置失败");
      })
      .finally(() => {
        if (!cancelled) setLoading(false);
      });
    return () => {
      cancelled = true;
    };
  }, [open, assetId]);

  useEffect(() => {
    if (!open) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, onClose]);

  if (!open || !assetId) return null;

  const applyPreset = (preset: QdiiPresetItem) => {
    setProxySymbol(preset.proxy_symbol);
    setProxyMarket(preset.proxy_market);
    setEquityRatio(preset.equity_ratio);
    setFxPair(preset.fx_pair);
    if (mode === "top10_holdings") setMode("proxy_index");
    setNotice(`已套用预设：${preset.label}`);
  };

  const ratioNumber = Number(equityRatio);
  const ratioPctLabel = Number.isFinite(ratioNumber) && ratioNumber > 0 ? `${(ratioNumber * 100).toFixed(1)}%` : "--";

  async function handleRefreshTop10() {
    if (!assetId) return;
    setRefreshingTop10(true);
    setError(null);
    setNotice(null);
    try {
      const updated = await refreshQdiiTop10(assetId);
      setConfig(updated);
      const count = updated.top10_holdings?.length ?? 0;
      setNotice(
        count > 0
          ? `已拉取最新季报前十大重仓（共 ${count} 只${updated.report_quarter ? `，${updated.report_quarter}` : ""}）`
          : "未查询到公开季报重仓股，可继续使用指数/ETF 映射模式",
      );
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "拉取季报重仓股失败");
    } finally {
      setRefreshingTop10(false);
    }
  }

  async function handleRefreshQuotes() {
    if (!assetId) return;
    setRefreshingQuotes(true);
    setError(null);
    setNotice(null);
    try {
      const updated = await fetchQdiiConfig(assetId, true);
      setConfig(updated);
      const total = updated.top10_holdings?.length ?? 0;
      const covered = updated.top10_covered_count ?? 0;
      const avgPct = updated.top10_weighted_change_pct;
      setNotice(
        total > 0
          ? `已刷新重仓实时报价（覆盖 ${covered}/${total} 只${avgPct ? `，加权 ${formatSigned(avgPct)}%` : ""}）`
          : "当前暂无重仓成分股可刷新报价",
      );
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "刷新重仓成分股报价失败");
    } finally {
      setRefreshingQuotes(false);
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (!assetId) return;
    setError(null);
    setNotice(null);

    if (!/^\d+(\.\d{1,4})?$/.test(equityRatio.trim())) {
      return setError("仓位系数格式无效，请输入 0.01 ~ 1.50 之间的小数（如 0.9300）");
    }
    const parsedRatio = Number(equityRatio);
    if (!Number.isFinite(parsedRatio) || parsedRatio <= 0 || parsedRatio > 1.5) {
      return setError("仓位系数须大于 0 且不超过 1.50");
    }
    if (mode === "proxy_index" && !proxySymbol.trim()) {
      return setError("指数映射模式下必须填写海外映射标的代码（如 QQQ / SPY / 03033）");
    }
    const normalizedFx = fxPair.trim().toUpperCase().replace("/", "");
    if (normalizedFx.length < 6) {
      return setError("请输入有效汇率对（如 USDCNY、HKDCNY、JPYCNY）");
    }

    setSaving(true);
    try {
      const updated = await updateQdiiConfig(assetId, {
        mode,
        proxy_symbol: proxySymbol.trim() ? proxySymbol.trim().toUpperCase() : null,
        proxy_market: proxySymbol.trim() ? proxyMarket : null,
        equity_ratio: equityRatio.trim(),
        fx_pair: normalizedFx,
      });
      setConfig(updated);
      onSaved?.(updated);
      onClose();
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "保存 QDII 估值配置失败");
    } finally {
      setSaving(false);
    }
  }

  return (
    <div
      className="ol-overlay-backdrop fixed inset-0 z-50 flex items-center justify-center p-3 sm:p-4"
      role="dialog"
      aria-modal="true"
      aria-labelledby="qdii-config-dialog-title"
      onClick={onClose}
    >
      <div
        className="ol-dialog-panel max-h-[90vh] w-full max-w-2xl overflow-y-auto p-5 text-foreground sm:p-6"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-3">
          <div className="min-w-0">
            <div className="flex items-center gap-2 text-xs font-medium text-muted-foreground">
              <SlidersHorizontal className="h-3.5 w-3.5 text-primary" aria-hidden="true" />
              <span>QDII 三级实时估值配置</span>
            </div>
            <h2 id="qdii-config-dialog-title" className="mt-1 truncate text-base font-semibold text-foreground">
              {config ? `${config.name} (${config.symbol})` : (assetLabel ?? "加载中...")}
            </h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭 QDII 估值配置弹窗"
            className="ol-tool-btn w-[34px] px-0"
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        {loading ? (
          <div className="py-10 text-center text-sm text-muted-foreground">正在读取估值配置...</div>
        ) : (
          <form onSubmit={handleSubmit} className="mt-4 space-y-4">
            {error ? (
              <div className="ol-danger-box px-3 py-2 text-xs">{error}</div>
            ) : null}
            {notice ? (
              <div
                className="border border-accent-border bg-accent-soft px-3 py-2 text-xs text-accent-ink"
                style={{ borderRadius: "var(--radius)" }}
              >
                {notice}
              </div>
            ) : null}

            {/* 估值模式 */}
            <div>
              <label className="block text-xs font-medium text-muted-foreground">估值模式</label>
              <div className="mt-1.5 grid grid-cols-1 gap-2 sm:grid-cols-3">
                {MODE_OPTIONS.map((opt) => (
                  <button
                    key={opt.value}
                    type="button"
                    onClick={() => setMode(opt.value)}
                    className={`border p-2.5 text-left transition-colors ${
                      mode === opt.value
                        ? "border-primary bg-primary/10 text-foreground"
                        : "border-border bg-background text-muted-foreground hover:border-primary/50"
                    }`}
                    style={{ borderRadius: "var(--radius)" }}
                  >
                    <div className="text-xs font-semibold text-foreground">{opt.label}</div>
                    <div className="mt-0.5 text-[11px] leading-snug text-muted-foreground">{opt.desc}</div>
                  </button>
                ))}
              </div>
            </div>

            {/* 常见指数预设 */}
            {config?.presets && config.presets.length > 0 ? (
              <div>
                <div className="flex items-center justify-between">
                  <span className="text-xs font-medium text-muted-foreground">快速套用常见海外指数预设</span>
                  {config.is_preset_default ? (
                    <span className="text-[11px] text-primary">当前为内置自动匹配</span>
                  ) : null}
                </div>
                <div className="mt-1.5 flex flex-wrap gap-1.5">
                  {config.presets.map((preset) => (
                    <button
                      key={preset.key}
                      type="button"
                      onClick={() => applyPreset(preset)}
                      className="border border-border bg-background px-2 py-1 text-[11px] text-foreground transition-colors hover:border-primary hover:text-primary"
                      style={{ borderRadius: "var(--radius-sm)" }}
                    >
                      {preset.label}
                    </button>
                  ))}
                </div>
              </div>
            ) : null}

            {/* 映射标的与市场 */}
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div>
                <label htmlFor="qdii-proxy-symbol" className="block text-xs font-medium text-muted-foreground">
                  映射标的代码
                </label>
                <input
                  id="qdii-proxy-symbol"
                  type="text"
                  value={proxySymbol}
                  onChange={(e) => setProxySymbol(e.target.value.toUpperCase())}
                  placeholder="如 QQQ / SPY / 03033"
                  className="ol-input mt-1 w-full px-3 py-2 text-sm tabular-nums"
                />
              </div>
              <div>
                <label htmlFor="qdii-proxy-market" className="block text-xs font-medium text-muted-foreground">
                  映射市场
                </label>
                <select
                  id="qdii-proxy-market"
                  value={proxyMarket}
                  onChange={(e) => setProxyMarket(e.target.value as ProxyMarket)}
                  className="ol-input mt-1 w-full px-3 py-2 text-sm"
                >
                  {MARKET_OPTIONS.map((m) => (
                    <option key={m.value} value={m.value}>
                      {m.label}
                    </option>
                  ))}
                </select>
              </div>
            </div>

            {/* 仓位系数与汇率对 */}
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div>
                <div className="flex items-center justify-between">
                  <label htmlFor="qdii-equity-ratio" className="block text-xs font-medium text-muted-foreground">
                    股票仓位系数
                  </label>
                  <span className="text-xs font-semibold text-primary tabular-nums">
                    {ratioPctLabel}
                  </span>
                </div>
                <input
                  id="qdii-equity-ratio"
                  type="text"
                  inputMode="decimal"
                  value={equityRatio}
                  onChange={(e) => setEquityRatio(e.target.value)}
                  placeholder="0.9300"
                  className="ol-input mt-1 w-full px-3 py-2 text-sm tabular-nums"
                />
              </div>
              <div>
                <label htmlFor="qdii-fx-pair" className="block text-xs font-medium text-muted-foreground">
                  折算汇率对
                </label>
                <input
                  id="qdii-fx-pair"
                  type="text"
                  list="qdii-fx-pair-list"
                  value={fxPair}
                  onChange={(e) => setFxPair(e.target.value.toUpperCase())}
                  placeholder="USDCNY"
                  className="ol-input mt-1 w-full px-3 py-2 text-sm tabular-nums"
                />
                <datalist id="qdii-fx-pair-list">
                  {COMMON_FX_PAIRS.map((pair) => (
                    <option key={pair} value={pair} />
                  ))}
                </datalist>
              </div>
            </div>

            {/* Tier 2 季报重仓股实时行情与贡献表 */}
            <QdiiTop10Table
              holdings={config?.top10_holdings ?? []}
              reportQuarter={config?.report_quarter}
              weightSum={config?.top10_weight_sum}
              coveredCount={config?.top10_covered_count ?? 0}
              weightedChangePct={config?.top10_weighted_change_pct}
              estimatedEquityPct={config?.top10_estimated_equity_pct}
              equityRatioLabel={ratioPctLabel}
              refreshingQuotes={refreshingQuotes}
              refreshingTop10={refreshingTop10}
              onRefreshQuotes={() => void handleRefreshQuotes()}
              onRefreshTop10={() => void handleRefreshTop10()}
            />

            <div className="flex flex-wrap items-center justify-end gap-2 pt-2">
              <button type="button" onClick={onClose} className="ol-tool-btn">
                取消
              </button>
              <button type="submit" disabled={saving} className="ol-tool-btn-primary">
                <Save className="h-4 w-4" aria-hidden="true" />
                <span>{saving ? "保存中..." : "保存估值配置"}</span>
              </button>
            </div>
          </form>
        )}
      </div>
    </div>
  );
}

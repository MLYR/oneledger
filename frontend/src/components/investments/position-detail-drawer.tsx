"use client";
// 单标的持仓全景详情抽屉：通过 Portal 渲染隔离毛玻璃闪烁，整合独立状态文案、价格走势、月度日历与交易流水。

import { useCallback, useEffect, useMemo, useState } from "react";
import { createPortal } from "react-dom";
import { ArrowRightLeft, Plus, SlidersHorizontal, X } from "lucide-react";
import { PositionPriceChart } from "@/components/investments/position-price-chart";
import { PositionTxList } from "@/components/investments/position-tx-list";
import { formatSigned, pnlClass, trimTrailingZeros } from "@/components/investments/positions-table";
import { QdiiEstimateBadge } from "@/components/investments/qdii-estimate-badge";
import { MonthlyPnlCalendar } from "@/components/trends/monthly-pnl-calendar";
import { NoticeBanner } from "@/components/ui/notice-banner";
import { ApiError } from "@/lib/api/client";
import {
  type InvestmentTxOut,
  type PositionDetailResponse,
  type PositionItemOut,
  fetchPositionDetail,
} from "@/lib/api/investments";
import {
  formatGroupedDecimal,
  formatLocalDate,
  formatMaskedMoney,
  formatSignedMaskedMoney,
} from "@/lib/format";
import { useThemePrefs } from "@/lib/theme";

interface PositionDetailDrawerProps {
  positionId: string | null;
  suspended?: boolean;
  onClose: () => void;
  onQuickTrade?: (item: PositionItemOut) => void;
  onConfigureQdii?: (item: PositionItemOut) => void;
  onMoveAccount?: (item: PositionItemOut) => void;
  onEditTx?: (tx: InvestmentTxOut) => void;
  onDeleteTx?: (tx: InvestmentTxOut) => void;
}

export function PositionDetailDrawer({
  positionId,
  suspended = false,
  onClose,
  onQuickTrade,
  onConfigureQdii,
  onMoveAccount,
  onEditTx,
  onDeleteTx,
}: PositionDetailDrawerProps) {
  const { privacyHidden } = useThemePrefs();
  const [detail, setDetail] = useState<PositionDetailResponse | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [selectedCalDate, setSelectedCalDate] = useState<string | null>(null);

  const load = useCallback(async (pid: string) => {
    setLoading(true);
    setError(null);
    try {
      const res = await fetchPositionDetail(pid);
      setDetail(res);
      const pnlList = res.daily_pnl_series ?? [];
      const lastPnl = pnlList[pnlList.length - 1];
      setSelectedCalDate(lastPnl ? lastPnl.date : null);
    } catch (err: unknown) {
      setError(err instanceof ApiError ? err.message : "加载持仓详情失败");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    if (!positionId) {
      setDetail(null);
      return;
    }
    void load(positionId);
  }, [positionId, load]);

  useEffect(() => {
    if (!positionId || suspended) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [positionId, suspended, onClose]);

  useEffect(() => {
    // 抽屉开启时锁定页面滚动并打标 data-drawer-open，配合 CSS 防止背景穿透滚动
    if (!positionId || typeof document === "undefined") return;
    const prevOverflow = document.body.style.overflow;
    document.body.dataset.drawerOpen = "true";
    document.body.style.overflow = "hidden";
    return () => {
      document.body.style.overflow = prevOverflow;
      delete document.body.dataset.drawerOpen;
    };
  }, [positionId]);

  const priceSeries = useMemo(() => detail?.price_series ?? [], [detail]);
  const dailyPnlSeries = useMemo(() => detail?.daily_pnl_series ?? [], [detail]);
  const transactions = useMemo(() => detail?.transactions ?? [], [detail]);
  const rounds = useMemo(() => detail?.rounds ?? [], [detail]);
  const calendarEntries = useMemo(
    () =>
      dailyPnlSeries.map((d) => ({
        date: d.date,
        value: d.daily_pnl,
        pct: d.change_pct ?? null,
        status: d.settlement_status,
      })),
    [dailyPnlSeries],
  );

  if (!positionId || typeof document === "undefined") return null;

  const pos = detail?.position;
  const m = detail?.metrics;
  const isForeign = pos ? pos.currency !== pos.base_currency : false;

  // 通过 createPortal 挂到 document.body 并拆分独立 .ol-drawer-scrim，避免全屏 backdrop-blur 闪烁
  return createPortal(
    <div
      className="fixed inset-0 z-40 flex justify-end"
      role="dialog"
      aria-modal="true"
      aria-labelledby="pos-detail-title"
    >
      <div aria-hidden="true" className="ol-drawer-scrim fixed inset-0" onClick={onClose} />
      <div className="ol-drawer-panel relative z-10 flex h-full w-full max-w-2xl flex-col border-l border-border-strong text-foreground">
        {/* 顶部标题栏 */}
        <div className="flex items-start justify-between gap-3 border-b border-border px-5 py-4">
          <div className="min-w-0">
            <div className="flex flex-wrap items-center gap-2">
              <h2 id="pos-detail-title" className="truncate text-base font-bold text-foreground">
                {pos ? pos.name : "持仓全景详情"}
              </h2>
              {pos ? (
                <>
                  <span className="ol-badge font-mono tabular-nums">{pos.symbol}</span>
                  {pos.is_closed ? (
                    <span className="ol-badge ol-badge-warn">已清仓</span>
                  ) : null}
                  {(m?.round_count ?? pos.round_count ?? 1) > 1 ? (
                    <span className="ol-badge tabular-nums">
                      {pos.is_closed
                        ? `共${m?.round_count ?? pos.round_count}轮`
                        : `第${m?.round_count ?? pos.round_count}轮`}
                    </span>
                  ) : null}
                  <QdiiEstimateBadge
                    isEstimated={pos.is_estimated}
                    valuationTier={pos.valuation_tier}
                    valuationDetail={pos.valuation_detail}
                    navDate={pos.nav_date}
                    stale={pos.stale}
                    asOf={pos.as_of}
                  />
                </>
              ) : null}
            </div>
            {pos ? (
              <p className="mt-1 text-xs text-muted-foreground">
                账户 {pos.account_name} · 币种 {pos.currency} ·{" "}
                {pos.is_closed
                  ? `累计 ${m?.round_count ?? pos.round_count ?? 1} 轮${pos.closed_at ? ` · 末次清仓 ${pos.closed_at}` : ""}`
                  : `本轮持仓 ${m?.current_round_holding_days || m?.holding_days || 0} 天${
                      m?.current_round_start_date
                        ? `（起 ${m.current_round_start_date}）`
                        : m?.first_tx_date
                          ? `（建仓 ${m.first_tx_date}）`
                          : ""
                    }`}
              </p>
            ) : null}
          </div>

          <button
            type="button"
            onClick={onClose}
            aria-label="关闭持仓详情抽屉"
            className="ol-tool-btn w-[34px] px-0"
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        {/* 可滚动主体区域 */}
        <div className="flex-1 space-y-5 overflow-y-auto overscroll-contain px-5 py-4">
          <NoticeBanner message={error} variant="error" onDismiss={() => setError(null)} />

          {loading || !pos || !m ? (
            <div className="space-y-3">
              <div className="ol-shimmer-line h-28 w-full rounded-[var(--radius)]" />
              <div className="ol-shimmer-line h-48 w-full rounded-[var(--radius)]" />
              <div className="ol-shimmer-line h-48 w-full rounded-[var(--radius)]" />
            </div>
          ) : (
            <>
              {/* 快捷操作按钮组 */}
              {onQuickTrade || onMoveAccount || onConfigureQdii ? (
                <div className="flex flex-wrap gap-2">
                  {onQuickTrade ? (
                    <button
                      type="button"
                      onClick={() => onQuickTrade(pos)}
                      className="ol-tool-btn-primary"
                    >
                      <Plus className="h-3.5 w-3.5" aria-hidden="true" />
                      <span>{pos.is_closed ? "再次买入" : "加仓 / 卖出 / 分红"}</span>
                    </button>
                  ) : null}
                  {onMoveAccount ? (
                    <button type="button" onClick={() => onMoveAccount(pos)} className="ol-tool-btn">
                      <ArrowRightLeft className="h-3.5 w-3.5" aria-hidden="true" />
                      <span>迁移账户</span>
                    </button>
                  ) : null}
                  {onConfigureQdii && pos.asset_class === "CN_QDII" ? (
                    <button
                      type="button"
                      onClick={() => onConfigureQdii(pos)}
                      className="ol-tool-btn"
                    >
                      <SlidersHorizontal className="h-3.5 w-3.5" aria-hidden="true" />
                      <span>QDII 估值配置</span>
                    </button>
                  ) : null}
                </div>
              ) : null}

              {/* 核心市值与回本安全垫卡片（已清仓态切换为最终累计战绩） */}
              <div className="ol-hero-banner p-4">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div>
                    <div className="text-[11px] text-muted-foreground">
                      {pos.is_closed
                        ? `已清仓 · 最终累计盈亏 (${pos.base_currency})`
                        : `当前市值 (${pos.base_currency})`}
                    </div>
                    <div
                      className={`mt-1 text-2xl font-bold tracking-[-0.02em] tabular-nums ${
                        pos.is_closed ? pnlClass(m.total_return_base) : "text-foreground"
                      }`}
                    >
                      {pos.is_closed
                        ? formatSignedMaskedMoney(m.total_return_base, privacyHidden)
                        : formatMaskedMoney(pos.market_value_base, privacyHidden)}
                    </div>
                    <div className="mt-1 flex flex-wrap items-center gap-2 text-xs tabular-nums">
                      {pos.is_closed ? (
                        <span className="text-muted-foreground">
                          已实现 {formatSignedMaskedMoney(pos.realized_pnl_base, privacyHidden)} ·
                          分红 {formatMaskedMoney(pos.dividend_total_base, privacyHidden)}
                          {m.total_return_pct ? ` · 收益率 ${formatSigned(m.total_return_pct)}%` : ""}
                        </span>
                      ) : (
                        <>
                          <span className={`font-bold ${pnlClass(pos.unrealized_pnl_base)}`}>
                            {(m.round_count ?? 1) > 1 ? "本轮浮盈" : "浮盈亏"}{" "}
                            {formatSignedMaskedMoney(pos.unrealized_pnl_base, privacyHidden)}
                          </span>
                          {pos.unrealized_pnl_pct ? (
                            <span className={`font-semibold ${pnlClass(pos.unrealized_pnl_pct)}`}>
                              ({formatSigned(pos.unrealized_pnl_pct)}%)
                            </span>
                          ) : null}
                          {(m.round_count ?? 1) > 1 ? (
                            <span className={`text-[11px] ${pnlClass(m.total_return_base)}`}>
                              历史总累计 {formatSignedMaskedMoney(m.total_return_base, privacyHidden)}
                            </span>
                          ) : null}
                        </>
                      )}
                    </div>
                  </div>

                  <div className="text-right">
                    {m.breakeven_gain_pct ? (
                      <div className="ol-badge ol-badge-warn text-xs font-semibold tabular-nums">
                        距回本需涨 +{m.breakeven_gain_pct}%
                      </div>
                    ) : m.profit_cushion_pct ? (
                      <div className="ol-badge ol-badge-ok text-xs font-semibold tabular-nums">
                        盈利安全垫 {m.profit_cushion_pct}%
                      </div>
                    ) : null}
                    <div className="mt-2 text-[11px] text-muted-foreground tabular-nums">
                      组合占比 {m.portfolio_weight_pct}% · 全资产 {m.total_asset_weight_pct}%
                    </div>
                  </div>
                </div>

                {/* 基础持仓指标九宫格（按单标的自身 live_status 展示，不透传组合级 pending_qdii） */}
                <div className="mt-4 grid grid-cols-2 gap-2.5 sm:grid-cols-3">
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">持有数量</div>
                    <div className="mt-0.5 text-xs font-semibold text-foreground tabular-nums">
                      {formatMaskedMoney(trimTrailingZeros(pos.quantity, 0), privacyHidden)}
                    </div>
                  </div>
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">持仓均价 / 现价</div>
                    <div className="mt-0.5 text-xs font-semibold text-foreground tabular-nums">
                      {formatGroupedDecimal(trimTrailingZeros(pos.avg_cost, 2))} →{" "}
                      {formatGroupedDecimal(trimTrailingZeros(pos.latest_price, 2))}
                    </div>
                  </div>
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">持仓总成本</div>
                    <div className="mt-0.5 text-xs font-semibold text-foreground tabular-nums">
                      {formatMaskedMoney(pos.cost_basis_base, privacyHidden)}
                    </div>
                  </div>
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">
                      {pos.settled_date === formatLocalDate(new Date().toISOString())
                        ? "今日结算"
                        : "昨日结算"}{" "}
                      ({pos.settled_date ?? "--"})
                    </div>
                    <div
                      className={`mt-0.5 text-xs font-semibold tabular-nums ${pnlClass(pos.yesterday_pnl_base)}`}
                    >
                      {pos.yesterday_pnl_base !== null && pos.yesterday_pnl_base !== undefined
                        ? `${formatSignedMaskedMoney(pos.yesterday_pnl_base, privacyHidden)}${
                            pos.yesterday_change_pct ? ` (${formatSigned(pos.yesterday_change_pct)}%)` : ""
                          }`
                        : "--"}
                    </div>
                  </div>
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">
                      {pos.live_status === "closed" &&
                      pos.live_pnl_base !== null &&
                      pos.live_pnl_base !== undefined
                        ? "今日收盘收益"
                        : pos.live_status === "estimated"
                          ? "今日估算收益"
                          : "今日实时 / 状态"}
                    </div>
                    <div
                      className={`mt-0.5 text-xs font-semibold tabular-nums ${
                        pos.live_status === "pending_nav"
                          ? "text-warning"
                          : pos.live_status === "closed" &&
                              (pos.live_pnl_base === null || pos.live_pnl_base === undefined)
                            ? "text-muted-foreground"
                            : pnlClass(pos.live_pnl_base)
                      }`}
                    >
                      {pos.live_status === "pending_nav"
                        ? "T+1 待公布"
                        : pos.live_status === "closed" &&
                            (pos.live_pnl_base === null || pos.live_pnl_base === undefined)
                          ? "待开盘"
                          : pos.live_pnl_base !== null && pos.live_pnl_base !== undefined
                            ? `${formatSignedMaskedMoney(pos.live_pnl_base, privacyHidden)}${
                                pos.live_change_pct ? ` (${formatSigned(pos.live_change_pct)}%)` : ""
                              }`
                            : "--"}
                    </div>
                  </div>
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">综合总收益 (含分红)</div>
                    <div
                      className={`mt-0.5 text-xs font-semibold tabular-nums ${pnlClass(m.total_return_base)}`}
                    >
                      {formatSignedMaskedMoney(m.total_return_base, privacyHidden)}
                      {m.total_return_pct ? ` (${formatSigned(m.total_return_pct)}%)` : ""}
                    </div>
                  </div>
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">区间高 / 低价</div>
                    <div className="mt-0.5 text-xs font-semibold text-foreground tabular-nums">
                      {m.period_high_price ? trimTrailingZeros(m.period_high_price, 2) : "--"} /{" "}
                      {m.period_low_price ? trimTrailingZeros(m.period_low_price, 2) : "--"}
                    </div>
                  </div>
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">统计胜率</div>
                    <div className="mt-0.5 text-xs font-semibold text-foreground tabular-nums">
                      {m.win_rate_pct ? `${m.win_rate_pct}%` : "--"} ({m.win_days}胜/{m.loss_days}负)
                    </div>
                  </div>
                  <div className="ol-metric-well px-3 py-2">
                    <div className="text-[11px] text-muted-foreground">
                      {isForeign ? "标的 vs 汇率贡献" : "已实现 / 分红"}
                    </div>
                    <div className="mt-0.5 text-xs font-semibold text-foreground tabular-nums">
                      {isForeign
                        ? `${formatSignedMaskedMoney(pos.asset_pnl_base, privacyHidden)} / ${formatSignedMaskedMoney(pos.fx_pnl_base, privacyHidden)}`
                        : `${formatSignedMaskedMoney(pos.realized_pnl_base, privacyHidden)} / ${formatMaskedMoney(pos.dividend_total_base, privacyHidden)}`}
                    </div>
                  </div>
                </div>
              </div>

              {/* 价格与成本均线 / 单日盈亏柱状图 */}
              <div className="ol-surface-card p-4">
                <PositionPriceChart
                  priceSeries={priceSeries}
                  dailyPnlSeries={dailyPnlSeries}
                  avgCost={pos.avg_cost}
                  currency={pos.currency}
                  privacyHidden={privacyHidden}
                />
              </div>

              {/* 单标的月度收益日历 */}
              <div className="ol-surface-card p-4">
                <div className="mb-2 flex items-center justify-between gap-2">
                  <h3 className="text-xs font-bold text-foreground">单标的月度收益日历</h3>
                  {m.best_day_pnl || m.worst_day_pnl ? (
                    <span className="text-[11px] text-muted-foreground tabular-nums">
                      最佳 {m.best_day_date?.slice(5)}{" "}
                      <strong className="text-pnl-up">
                        {formatSignedMaskedMoney(m.best_day_pnl ?? "0", privacyHidden)}
                      </strong>{" "}
                      · 最差 {m.worst_day_date?.slice(5)}{" "}
                      <strong className="text-pnl-down">
                        {formatSignedMaskedMoney(m.worst_day_pnl ?? "0", privacyHidden)}
                      </strong>
                    </span>
                  ) : null}
                </div>
                <MonthlyPnlCalendar
                  entries={calendarEntries}
                  mode="investment"
                  selectedDate={selectedCalDate}
                  onSelectDate={setSelectedCalDate}
                  privacyHidden={privacyHidden}
                />
              </div>

              {/* 该持仓分轮交易流水列表 */}
              <PositionTxList
                transactions={transactions}
                rounds={rounds}
                baseCurrency={pos.base_currency}
                privacyHidden={privacyHidden}
                onEditTx={onEditTx}
                onDeleteTx={onDeleteTx}
              />
            </>
          )}
        </div>
      </div>
    </div>,
    document.body,
  );
}

/**
 * 基金盘中估值开关的纯前端 BigInt 重算工具。
 * 切换“含估值/仅官方净值”时克隆行与汇总数据，避免直接篡改接口缓存。
 */
import type {
  PositionClassSlice,
  PositionItemOut,
  PositionsResponse,
  PositionsSummaryOut,
} from "@/lib/api/investments";
import { divRatioPct, formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";

const CLASS_LABEL_FALLBACK: Record<string, string> = {
  CN_STOCK: "A 股 / ETF",
  HK_STOCK: "港股",
  US_STOCK: "美股",
  CN_FUND: "公募基金",
  CN_QDII: "QDII 基金",
  CRYPTO: "加密货币",
  CRYPTO_FUTURES: "加密合约 / 统一账户",
};

export interface AdjustedPositionsView {
  items: PositionItemOut[];
  summary: PositionsSummaryOut | undefined;
  excludedEstimatePnlById: Record<string, string>;
  hasEstimatedFunds: boolean;
}

export function isEstimatedFundItem(item: PositionItemOut): boolean {
  return (
    item.is_estimated &&
    (item.asset_class === "CN_QDII" || item.asset_class === "CN_FUND") &&
    Boolean(item.prev_close)
  );
}

/**
 * 在开关基金盘中估值时，基于 BigInt 精确重算持仓行与顶部汇总指标。
 * 返回全新克隆对象，不原地修改已缓存的 API 响应。
 */
export function applyFundEstimateMode(
  res: PositionsResponse | null,
  includeFundEstimate: boolean,
): AdjustedPositionsView {
  const rawItems = res?.items ?? [];
  const hasEstimatedFunds = rawItems.some(isEstimatedFundItem);

  if (!res || includeFundEstimate || !hasEstimatedFunds) {
    return {
      items: rawItems,
      summary: res?.summary,
      excludedEstimatePnlById: {},
      hasEstimatedFunds,
    };
  }

  const excludedEstimatePnlById: Record<string, string> = {};
  const labelByClass = new Map<string, string>();
  for (const sl of res.summary.allocation_by_class ?? []) {
    labelByClass.set(sl.asset_class, sl.label);
  }

  let totalMv = 0n;
  let totalCost = 0n;
  let totalUnrealized = 0n;
  let totalAssetPnl = 0n;
  let totalFxPnl = 0n;
  let totalRealized = 0n;
  let totalDividend = 0n;
  let totalLivePnl = 0n;
  let liveCount = 0;
  let pendingCount = 0;
  const mvByClass = new Map<string, bigint>();

  const draftItems: PositionItemOut[] = rawItems.map((item) => {
    const qty = parseDecimalScaled(item.quantity) ?? 0n;
    const isActive = qty > 0n;

    if (!isEstimatedFundItem(item)) {
      const mv = parseDecimalScaled(item.market_value_base) ?? 0n;
      const cost = parseDecimalScaled(item.cost_basis_base) ?? 0n;
      const unr = parseDecimalScaled(item.unrealized_pnl_base) ?? 0n;
      const apnl = parseDecimalScaled(item.asset_pnl_base) ?? 0n;
      const fpnl = parseDecimalScaled(item.fx_pnl_base) ?? 0n;
      const rpnl = parseDecimalScaled(item.realized_pnl_base) ?? 0n;
      const div = parseDecimalScaled(item.dividend_total_base) ?? 0n;

      totalMv += mv;
      totalCost += cost;
      totalUnrealized += unr;
      totalAssetPnl += apnl;
      totalFxPnl += fpnl;
      totalRealized += rpnl;
      totalDividend += div;

      if (mv > 0n) {
        mvByClass.set(item.asset_class, (mvByClass.get(item.asset_class) ?? 0n) + mv);
      }
      if (isActive) {
        if (
          item.live_status !== "pending_nav" &&
          item.live_pnl_base !== null &&
          item.live_pnl_base !== undefined
        ) {
          liveCount += 1;
          totalLivePnl += parseDecimalScaled(item.live_pnl_base) ?? 0n;
        } else if (item.live_status === "pending_nav") {
          pendingCount += 1;
        }
      }
      return item;
    }

    const estPnlStr = item.live_pnl_base ?? item.today_pnl_base;
    excludedEstimatePnlById[item.position_id] = estPnlStr;

    const delta = parseDecimalScaled(estPnlStr) ?? 0n;
    const rawMv = (parseDecimalScaled(item.market_value_base) ?? 0n) - delta;
    const newMv = rawMv < 0n ? 0n : rawMv;
    const newUnr = (parseDecimalScaled(item.unrealized_pnl_base) ?? 0n) - delta;
    const newAssetPnl = (parseDecimalScaled(item.asset_pnl_base) ?? 0n) - delta;
    const cost = parseDecimalScaled(item.cost_basis_base) ?? 0n;
    const fpnl = parseDecimalScaled(item.fx_pnl_base) ?? 0n;
    const rpnl = parseDecimalScaled(item.realized_pnl_base) ?? 0n;
    const div = parseDecimalScaled(item.dividend_total_base) ?? 0n;

    totalMv += newMv;
    totalCost += cost;
    totalUnrealized += newUnr;
    totalAssetPnl += newAssetPnl;
    totalFxPnl += fpnl;
    totalRealized += rpnl;
    totalDividend += div;

    if (newMv > 0n) {
      mvByClass.set(item.asset_class, (mvByClass.get(item.asset_class) ?? 0n) + newMv);
    }
    if (isActive) {
      pendingCount += 1;
    }

    return {
      ...item,
      latest_price: item.prev_close ?? item.latest_price,
      price_date: item.nav_date ?? item.price_date,
      is_estimated: false,
      live_status: isActive ? "pending_nav" : item.live_status,
      live_pnl_base: null,
      live_change_pct: null,
      today_pnl_base: "0.00",
      market_value_base: formatScaledDecimal(newMv, 2),
      unrealized_pnl_base: formatScaledDecimal(newUnr, 2),
      unrealized_pnl_pct: divRatioPct(newUnr, cost),
      asset_pnl_base: formatScaledDecimal(newAssetPnl, 2),
      breakeven_gain_pct: newUnr < 0n && newMv > 0n ? divRatioPct(-newUnr, newMv) : null,
      profit_cushion_pct: newUnr > 0n && newMv > 0n ? divRatioPct(newUnr, newMv) : null,
    };
  });

  // 加密合约/统一账户独立于现货持仓列表，需额外并入总市值、未实现盈亏与今日盈亏
  const futEq = parseDecimalScaled(res.summary.futures_equity_base) ?? 0n;
  const futUnr = parseDecimalScaled(res.summary.futures_unrealized_pnl_base) ?? 0n;
  const futToday = parseDecimalScaled(res.summary.futures_today_pnl_base) ?? 0n;
  const futCount = res.summary.futures_position_count ?? 0;
  if (futEq > 0n || futUnr !== 0n) {
    totalMv += futEq;
    totalUnrealized += futUnr;
    const futCost = futEq - futUnr;
    totalCost += futCost > 0n ? futCost : 0n;
  }
  if (futEq > 0n) {
    mvByClass.set("CRYPTO_FUTURES", (mvByClass.get("CRYPTO_FUTURES") ?? 0n) + futEq);
  }
  if (futEq > 0n || futCount > 0 || futToday !== 0n) {
    totalLivePnl += futToday;
    liveCount += 1;
  }

  const adjustedItems: PositionItemOut[] = draftItems.map((it) => {
    if (totalMv <= 0n) return it;
    const rowMv = parseDecimalScaled(it.market_value_base) ?? 0n;
    return {
      ...it,
      weight_pct: divRatioPct(rowMv, totalMv) ?? "0.00",
    };
  });

  const allocationByClass: PositionClassSlice[] = Array.from(mvByClass.entries())
    .sort(([, a], [, b]) => (b > a ? 1 : b < a ? -1 : 0))
    .map(([cls, mv]) => ({
      asset_class: cls as PositionClassSlice["asset_class"],
      label: labelByClass.get(cls) ?? CLASS_LABEL_FALLBACK[cls] ?? cls,
      market_value_base: formatScaledDecimal(mv, 2),
      weight_pct: totalMv > 0n ? (divRatioPct(mv, totalMv) ?? "0.00") : "0.00",
    }));

  const adjustedSummary: PositionsSummaryOut = {
    ...res.summary,
    total_market_value: formatScaledDecimal(totalMv, 2),
    total_cost_basis: formatScaledDecimal(totalCost, 2),
    total_unrealized_pnl: formatScaledDecimal(totalUnrealized, 2),
    total_unrealized_pnl_pct: divRatioPct(totalUnrealized, totalCost),
    total_asset_pnl: formatScaledDecimal(totalAssetPnl, 2),
    total_fx_pnl: formatScaledDecimal(totalFxPnl, 2),
    total_today_pnl: formatScaledDecimal(totalLivePnl, 2),
    total_realized_pnl: formatScaledDecimal(totalRealized, 2),
    total_dividend: formatScaledDecimal(totalDividend, 2),
    has_estimated: false,
    today_live_pnl: liveCount > 0 ? formatScaledDecimal(totalLivePnl, 2) : null,
    today_live_count: liveCount,
    pending_nav_count: pendingCount,
    allocation_by_class: allocationByClass,
  };

  return {
    items: adjustedItems,
    summary: adjustedSummary,
    excludedEstimatePnlById,
    hasEstimatedFunds,
  };
}

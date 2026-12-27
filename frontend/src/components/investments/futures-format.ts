"use client";
// 币安合约动作与流水类型格式化工具：映射双向持仓开平仓文案、资金流水徽标与本地日期范围。

// 结合订单方向 side 与双向持仓方向 positionSide 解析为开多/平多/开空/平空
export function formatFuturesAction(side: string, positionSide: string): {
  label: string;
  isLongBias: boolean;
} {
  const s = side.toUpperCase();
  const ps = positionSide.toUpperCase();
  if (ps === "LONG" && s === "BUY") return { label: "开多", isLongBias: true };
  if (ps === "LONG" && s === "SELL") return { label: "平多", isLongBias: false };
  if (ps === "SHORT" && s === "SELL") return { label: "开空", isLongBias: false };
  if (ps === "SHORT" && s === "BUY") return { label: "平空", isLongBias: true };
  return s === "BUY" ? { label: "买入", isLongBias: true } : { label: "卖出", isLongBias: false };
}

export function formatIncomeType(incomeType: string): { label: string; cls: string } {
  switch (incomeType.toUpperCase()) {
    case "REALIZED_PNL":
      return { label: "已实现盈亏", cls: "ol-badge ol-badge-accent py-0 text-[10px]" };
    case "FUNDING_FEE":
      return { label: "资金费率", cls: "ol-badge ol-badge-warn py-0 text-[10px]" };
    case "COMMISSION":
      return { label: "手续费", cls: "ol-badge py-0 text-[10px]" };
    case "TRANSFER":
    case "INTERNAL_TRANSFER":
      return { label: "划转", cls: "ol-badge py-0 text-[10px]" };
    default:
      return { label: incomeType, cls: "ol-badge py-0 text-[10px]" };
  }
}

export function rangeDaysToStartDate(days: number | null): string | undefined {
  if (days === null) return undefined;
  const d = new Date();
  d.setDate(d.getDate() - (days - 1));
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

// 投资累计走势曲线纯计算工具：提供刻度规整、三口径（金额/收益率/净资产）点位构建与 Tooltip 组装。
import type { ChartTooltipPayload } from "@/components/ui/chart-tooltip";
import type { TrendPointOut } from "@/lib/api/dashboard";
import { formatScaledDecimal, parseDecimalScaled } from "@/lib/decimal";
import {
  formatGroupedDecimal,
  formatMaskedMoney,
  formatSignedMaskedMoney,
} from "@/lib/format";

export type CurveMetric = "money" | "rate" | "net_worth";

export interface CurvePlotPoint {
  label: string;
  date: string | null;
  total: number;
  stock: number;
  fund: number;
  crypto: number;
  rawTotal: string;
  rawStock: string;
  rawFund: string;
  rawCrypto: string;
  dayRef: TrendPointOut | null;
}

// 按 1 / 2 / 5 / 10 倍数序列计算规整的坐标轴刻度步长，确保网格线间距均匀易读。
export function niceStep(range: number, targetTicks: number): number {
  const safeRange = Math.max(range, 1e-6);
  const rough = safeRange / targetTicks;
  const pow10 = Math.pow(10, Math.floor(Math.log10(rough)));
  const frac = rough / pow10;
  let mult = 10;
  if (frac <= 1.2) mult = 1;
  else if (frac <= 2.2) mult = 2;
  else if (frac <= 5.5) mult = 5;
  return mult * pow10;
}

export function buildCurvePlotPoints(
  curvePoints: TrendPointOut[],
  metric: CurveMetric,
): CurvePlotPoint[] {
  if (curvePoints.length === 0) return [];
  // 净资产口径直接映射历史快照绝对值，不额外插入“起点”零点锚点。
  if (metric === "net_worth") {
    return curvePoints.map((d) => ({
      label: d.date.slice(5),
      date: d.date,
      total: Number(d.net_worth),
      stock: 0,
      fund: 0,
      crypto: 0,
      rawTotal: d.net_worth,
      rawStock: "0.00",
      rawFund: "0.00",
      rawCrypto: "0.00",
      dayRef: d,
    }));
  }

  const basePt: CurvePlotPoint = {
    label: "起点",
    date: null,
    total: 0,
    stock: 0,
    fund: 0,
    crypto: 0,
    rawTotal: "0.00",
    rawStock: "0.00",
    rawFund: "0.00",
    rawCrypto: "0.00",
    dayRef: null,
  };

  if (metric === "rate") {
    return [
      basePt,
      ...curvePoints.map((d) => {
        const idxVal = Number(d.net_value_index ?? "1000");
        const pct = (idxVal - 1000) / 10;
        return {
          label: d.date.slice(5),
          date: d.date,
          total: pct,
          stock: 0,
          fund: 0,
          crypto: 0,
          rawTotal: pct.toFixed(2),
          rawStock: "0.00",
          rawFund: "0.00",
          rawCrypto: "0.00",
          dayRef: d,
        };
      }),
    ];
  }

  // 金额口径补齐零点起点，并以 BigInt 定点缩放分别累计总/A股/QDII/加密四条曲线。
  let cTot = 0n;
  let cStk = 0n;
  let cFnd = 0n;
  let cCry = 0n;
  return [
    basePt,
    ...curvePoints.map((d) => {
      cTot += parseDecimalScaled(d.daily_pnl) ?? 0n;
      cStk += parseDecimalScaled(d.stock_pnl) ?? 0n;
      cFnd += parseDecimalScaled(d.fund_pnl) ?? 0n;
      cCry += parseDecimalScaled(d.crypto_pnl) ?? 0n;
      const totStr = formatScaledDecimal(cTot, 2);
      const stkStr = formatScaledDecimal(cStk, 2);
      const fndStr = formatScaledDecimal(cFnd, 2);
      const cryStr = formatScaledDecimal(cCry, 2);
      return {
        label: d.date.slice(5),
        date: d.date,
        total: Number(totStr),
        stock: Number(stkStr),
        fund: Number(fndStr),
        crypto: Number(cryStr),
        rawTotal: totStr,
        rawStock: stkStr,
        rawFund: fndStr,
        rawCrypto: cryStr,
        dayRef: d,
      };
    }),
  ];
}

// 按当前曲线口径组装悬浮提示内容，区分区间基准起点、四线累计拆解、收益率指数与总净资产。
export function buildCurveTooltipPayload(
  pt: CurvePlotPoint,
  metric: CurveMetric,
  privacyHidden: boolean,
): ChartTooltipPayload {
  const d = pt.dayRef;
  if (!d) {
    return {
      title: "统计区间基准起点",
      subtitle: "累计归因初始零点",
      rows: [
        {
          label: metric === "rate" ? "起始收益率" : "起始累计值",
          value: metric === "rate" ? "0.00%" : "0.00",
        },
      ],
    };
  }
  if (metric === "money") {
    return {
      title: d.date,
      subtitle:
        d.settlement_status === "pending_qdii"
          ? "QDII 待公布"
          : d.settlement_status === "intraday"
            ? "盘中估算"
            : "已完整结算",
      rows: [
        {
          label: "累计总盈亏",
          value: formatSignedMaskedMoney(pt.rawTotal, privacyHidden),
          color: pt.total >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
          emphasis: true,
        },
        {
          label: "A股累计",
          value: formatSignedMaskedMoney(pt.rawStock, privacyHidden),
          color: "var(--chart-1)",
        },
        {
          label: "QDII累计",
          value: formatSignedMaskedMoney(pt.rawFund, privacyHidden),
          color: "var(--chart-2)",
        },
        {
          label: "加密累计",
          value: formatSignedMaskedMoney(pt.rawCrypto, privacyHidden),
          color: "var(--chart-6)",
        },
        {
          label: "当日盈亏",
          value: `${formatSignedMaskedMoney(d.daily_pnl, privacyHidden)}${
            d.daily_pnl_pct ? ` (${d.daily_pnl_pct}%)` : ""
          }`,
        },
      ],
      footer: "点击跳转至该交易日",
    };
  }
  if (metric === "rate") {
    return {
      title: d.date,
      subtitle: `净值指数 ${formatGroupedDecimal(d.net_value_index ?? "1000.00")}`,
      rows: [
        {
          label: "本组合累计",
          value: `${pt.total > 0 ? "+" : ""}${pt.rawTotal}%`,
          color: pt.total >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
          emphasis: true,
        },
        {
          label: "当日收益率",
          value: d.daily_pnl_pct ? `${d.daily_pnl_pct}%` : "--",
        },
      ],
      footer: "点击跳转至该交易日",
    };
  }
  return {
    title: d.date,
    rows: [
      {
        label: "总净资产",
        value: formatMaskedMoney(d.net_worth, privacyHidden),
        color: "var(--primary)",
        emphasis: true,
      },
      {
        label: "投资市值",
        value: formatMaskedMoney(d.invest_total, privacyHidden),
      },
    ],
    footer: "点击跳转至该交易日",
  };
}

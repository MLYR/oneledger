/**
 * Pure-string decimal formatting utilities for financial values.
 * Zero Number() arithmetic is used to avoid IEEE-754 precision drift.
 */

export function isZeroAmount(value?: string | null): boolean {
  if (!value) return true;
  return /^[+-]?0+(?:\.0+)?$/.test(value.trim());
}

export function formatGroupedDecimal(value?: string | null): string {
  if (value === undefined || value === null) return "";
  const trimmed = value.trim();
  if (!trimmed) return "";

  const match = /^([+-]?)(\d+)(?:\.(\d+))?$/.exec(trimmed);
  if (!match) return trimmed;

  const [, sign, intPart, fracPart] = match;
  const groupedInt = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  return fracPart !== undefined ? `${sign}${groupedInt}.${fracPart}` : `${sign}${groupedInt}`;
}

export function formatSignedString(value?: string | null): string {
  if (!value) return "0.00";
  const trimmed = value.trim();
  if (!trimmed || trimmed.startsWith("-") || isZeroAmount(trimmed)) return trimmed;
  if (trimmed.startsWith("+")) return trimmed;
  return `+${trimmed}`;
}

export function formatMaskedMoney(value?: string | null, hidden = false): string {
  if (hidden) return "****";
  if (!value) return "0.00";
  return formatGroupedDecimal(value);
}

export function formatSignedMaskedMoney(value?: string | null, hidden = false): string {
  if (hidden) return "****";
  if (!value) return "0.00";
  return formatGroupedDecimal(formatSignedString(value));
}

/**
 * Compact display formatter for tight cells (e.g., 7-column daily PnL calendar).
 * Uses pure string slicing — zero floating-point conversion.
 */
export function formatCompactPnl(value?: string | null, hidden = false): string {
  if (hidden) return "****";
  if (!value) return "0.00";
  const trimmed = value.trim();
  if (isZeroAmount(trimmed)) return "0.00";

  const match = /^([+-]?)(\d+)(?:\.(\d+))?$/.exec(trimmed);
  if (!match) return trimmed;

  const [, sign, intPart, fracPart] = match;
  const explicitSign = sign === "-" ? "-" : "+";

  if (intPart.length >= 5) {
    const wanInt = intPart.slice(0, intPart.length - 4);
    const decDigits =
      wanInt.length >= 3
        ? intPart.slice(intPart.length - 4, intPart.length - 3)
        : intPart.slice(intPart.length - 4, intPart.length - 2);
    const groupedWan = wanInt.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    return `${explicitSign}${groupedWan}.${decDigits}万`;
  }

  const groupedInt = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  if (intPart.length === 4) {
    return fracPart ? `${explicitSign}${groupedInt}.${fracPart.slice(0, 1)}` : `${explicitSign}${groupedInt}`;
  }
  return fracPart ? `${explicitSign}${groupedInt}.${fracPart.slice(0, 2)}` : `${explicitSign}${groupedInt}`;
}

/**
 * Timezone-safe local display formatters for ISO timestamps.
 */
export function formatLocalDate(iso?: string | null): string {
  if (!iso) return "";
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso.slice(0, 10);
  const y = dt.getFullYear();
  const m = String(dt.getMonth() + 1).padStart(2, "0");
  const d = String(dt.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

export function formatLocalMonthDayTime(iso?: string | null): string {
  if (!iso) return "";
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso.slice(5, 16).replace("T", " ");
  const m = String(dt.getMonth() + 1).padStart(2, "0");
  const d = String(dt.getDate()).padStart(2, "0");
  const hh = String(dt.getHours()).padStart(2, "0");
  const mm = String(dt.getMinutes()).padStart(2, "0");
  return `${m}-${d} ${hh}:${mm}`;
}

export function formatLocalDateTime(iso?: string | null): string {
  if (!iso) return "";
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso.slice(0, 16).replace("T", " ");
  const hh = String(dt.getHours()).padStart(2, "0");
  const mm = String(dt.getMinutes()).padStart(2, "0");
  return `${formatLocalDate(iso)} ${hh}:${mm}`;
}

export function formatLocalClockTime(dt?: Date | string | null, withSeconds = false): string {
  if (!dt) return "";
  const parsed = typeof dt === "string" ? new Date(dt) : dt;
  if (Number.isNaN(parsed.getTime())) return "";
  const hh = String(parsed.getHours()).padStart(2, "0");
  const mm = String(parsed.getMinutes()).padStart(2, "0");
  if (!withSeconds) return `${hh}:${mm}`;
  const ss = String(parsed.getSeconds()).padStart(2, "0");
  return `${hh}:${mm}:${ss}`;
}

const TX_SOURCE_LABEL_MAP: Record<string, string> = {
  manual: "",
  ai: "AI 记账",
  ai_text: "AI 记账",
  ai_image: "AI 识图",
  csv: "账单导入",
  csv_import: "账单导入",
  shortcut: "快捷指令",
  recurring: "周期账单",
  investment_link: "投资联动",
};

export function formatTxSource(source?: string | null): string | null {
  if (!source) return null;
  const key = source.trim().toLowerCase();
  if (key in TX_SOURCE_LABEL_MAP) {
    return TX_SOURCE_LABEL_MAP[key] || null;
  }
  return source;
}

const INVESTMENT_EVENT_LABEL_MAP: Record<string, string> = {
  INITIAL: "快速建档",
  BUY: "买入",
  SELL: "卖出",
  DIVIDEND_CASH: "现金分红",
  DIVIDEND_REINVEST: "红利再投",
  SPLIT: "拆/合股",
  AIRDROP: "空投",
  ADJUST: "手工调整",
};

export function formatInvestmentEventType(eventType?: string | null): string {
  if (!eventType) return "";
  const key = eventType.trim().toUpperCase();
  return INVESTMENT_EVENT_LABEL_MAP[key] ?? eventType;
}

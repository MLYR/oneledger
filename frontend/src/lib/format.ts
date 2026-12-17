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

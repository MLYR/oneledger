/**
 * Exact BigInt-backed fixed-point decimal helpers for financial UI calculations.
 * Zero JS Number() arithmetic is used to avoid IEEE-754 floating-point drift.
 */

export const DECIMAL_SCALE = 10;
const SCALE_FACTOR = 10_000_000_000n; // 10^10
const DECIMAL_RE = /^([+-]?)(\d+)(?:\.(\d+))?$/;

/**
 * Parse a decimal string into a fixed-point bigint scaled by 10^10 (half-up).
 * Returns null for empty, null, or malformed inputs.
 */
export function parseDecimalScaled(raw?: string | null): bigint | null {
  if (raw === undefined || raw === null) return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;

  const match = DECIMAL_RE.exec(trimmed);
  if (!match) return null;

  const [, sign, intPart, fracPart = ""] = match;
  const padded = fracPart.padEnd(DECIMAL_SCALE + 1, "0");
  const kept = padded.slice(0, DECIMAL_SCALE);
  const roundUp = padded.charAt(DECIMAL_SCALE) >= "5" ? 1n : 0n;

  const mag = BigInt(intPart) * SCALE_FACTOR + BigInt(kept) + roundUp;
  if (mag === 0n) return 0n;
  return sign === "-" ? -mag : mag;
}

/**
 * Format a 10^10-scaled bigint into a fixed-decimal string (half-up).
 * Normalizes -0.00 cleanly to 0.00.
 */
export function formatScaledDecimal(value: bigint, decimals = 2): string {
  const safeDec = Math.max(0, Math.min(DECIMAL_SCALE, decimals));
  const neg = value < 0n;
  const absVal = neg ? -value : value;
  const dropDigits = DECIMAL_SCALE - safeDec;

  let roundedUnits = absVal;
  if (dropDigits > 0) {
    const divisor = 10n ** BigInt(dropDigits);
    roundedUnits = (absVal + divisor / 2n) / divisor;
  }

  if (roundedUnits === 0n) {
    return safeDec > 0 ? `0.${"0".repeat(safeDec)}` : "0";
  }

  const unitFactor = 10n ** BigInt(safeDec);
  const intStr = (roundedUnits / unitFactor).toString();
  if (safeDec === 0) {
    return `${neg ? "-" : ""}${intStr}`;
  }
  const fracStr = (roundedUnits % unitFactor).toString().padStart(safeDec, "0");
  return `${neg ? "-" : ""}${intStr}.${fracStr}`;
}

/**
 * Exact numeric comparison between two decimal strings (-1, 0, 1).
 */
export function compareDecimalStrings(a?: string | null, b?: string | null): number {
  const va = parseDecimalScaled(a);
  const vb = parseDecimalScaled(b);
  if (va === null && vb === null) return 0;
  if (va === null) return -1;
  if (vb === null) return 1;
  if (va < vb) return -1;
  if (va > vb) return 1;
  return 0;
}

export function isPositiveDecimal(raw?: string | null): boolean {
  const v = parseDecimalScaled(raw);
  return v !== null && v > 0n;
}

export function isNegativeDecimal(raw?: string | null): boolean {
  const v = parseDecimalScaled(raw);
  return v !== null && v < 0n;
}

/**
 * Compute (numerator / denominator) * 100 rounded to 2 decimal places using BigInt.
 * Returns null if denominator <= 0.
 */
export function divRatioPct(numerator: bigint, denominator: bigint): string | null {
  if (denominator <= 0n) return null;
  const neg = numerator < 0n;
  const absNum = neg ? -numerator : numerator;
  const bp = (absNum * 10_000n + denominator / 2n) / denominator;
  if (bp === 0n) return "0.00";
  const intStr = (bp / 100n).toString();
  const fracStr = (bp % 100n).toString().padStart(2, "0");
  return `${neg ? "-" : ""}${intStr}.${fracStr}`;
}

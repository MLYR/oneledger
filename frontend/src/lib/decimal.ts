/**
 * 财务 UI 专用定点十进制运算工具（基于 BigInt 缩放实现）。
 * 全程禁用 JS Number() 参与计算，彻底避免 IEEE-754 浮点精度漂移。
 */

export const DECIMAL_SCALE = 10;
const SCALE_FACTOR = 10_000_000_000n; // 10^10
const DECIMAL_RE = /^([+-]?)(\d+)(?:\.(\d+))?$/;

/**
 * 将十进制字符串按 10^10 倍率解析为定点 BigInt（四舍五入 half-up）。
 * 空值或非法格式统一返回 null，避免误转成 0 掩盖脏数据。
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
 * 将 10^10 定点 BigInt 格式化为指定小数位字符串（half-up 四舍五入）。
 * 归零时统一输出正值（如 0.00），避免出现 -0.00。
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
 * 对两个十进制字符串做精确数值比较，返回 -1 / 0 / 1。
 * 空值统一排在有效数值之前，便于表格排序稳定。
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
 * 使用 BigInt 计算 (numerator / denominator) * 100 并保留 2 位小数。
 * 分母 <= 0 时返回 null，避免出现 NaN 或 Infinity。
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

// 记账页月份工具：基于本地时区计算自然月字符串、偏移与起止边界，避免 UTC 跨日偏差。
export function getLocalMonthStr(d = new Date()): string {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}`;
}

export function shiftMonth(monthStr: string, delta: number): string {
  const [y, m] = monthStr.split("-").map(Number);
  return getLocalMonthStr(new Date(y, m - 1 + delta, 1));
}

export function monthDateBounds(monthStr: string): { start: string; end: string } {
  const [y, m] = monthStr.split("-").map(Number);
  const lastDay = new Date(y, m, 0).getDate();
  return {
    start: `${monthStr}-01`,
    end: `${monthStr}-${String(lastDay).padStart(2, "0")}`,
  };
}

export function formatMonthCn(monthStr: string): string {
  const [y, m] = monthStr.split("-").map(Number);
  return `${y}年${m}月`;
}

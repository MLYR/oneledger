// 日期区间预设配置及 ISO 日期（YYYY-MM-DD）本地时区安全解析/格式化工具。
export interface IsoDateRange {
  start: string;
  end: string;
}

export type DateRangePresetId =
  | "today"
  | "yesterday"
  | "last7"
  | "thisWeek"
  | "thisMonth"
  | "lastMonth"
  | "last30"
  | "thisYear";

export interface DateRangePreset {
  id: DateRangePresetId;
  label: string;
}

export const DATE_RANGE_PRESETS: DateRangePreset[] = [
  { id: "today", label: "今日" },
  { id: "yesterday", label: "昨日" },
  { id: "last7", label: "近7天" },
  { id: "thisWeek", label: "本周" },
  { id: "thisMonth", label: "本月" },
  { id: "lastMonth", label: "上月" },
  { id: "last30", label: "近30天" },
  { id: "thisYear", label: "今年" },
];

export function formatIsoDate(date: Date): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, "0");
  const d = String(date.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

export function parseIsoDate(raw?: string | null): Date | undefined {
  if (!raw) return undefined;
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(raw.trim());
  if (!m) return undefined;
  const year = Number(m[1]);
  const month = Number(m[2]);
  const day = Number(m[3]);
  const dt = new Date(year, month - 1, day);
  if (Number.isNaN(dt.getTime())) return undefined;
  return dt;
}

export function getPresetRange(preset: DateRangePresetId, now = new Date()): IsoDateRange {
  const base = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  switch (preset) {
    case "today": {
      const iso = formatIsoDate(base);
      return { start: iso, end: iso };
    }
    case "yesterday": {
      const d = new Date(base);
      d.setDate(d.getDate() - 1);
      const iso = formatIsoDate(d);
      return { start: iso, end: iso };
    }
    case "last7": {
      const s = new Date(base);
      s.setDate(s.getDate() - 6);
      return { start: formatIsoDate(s), end: formatIsoDate(base) };
    }
    case "thisWeek": {
      const dow = base.getDay();
      const diff = dow === 0 ? 6 : dow - 1;
      const s = new Date(base);
      s.setDate(s.getDate() - diff);
      return { start: formatIsoDate(s), end: formatIsoDate(base) };
    }
    case "thisMonth": {
      const s = new Date(base.getFullYear(), base.getMonth(), 1);
      return { start: formatIsoDate(s), end: formatIsoDate(base) };
    }
    case "lastMonth": {
      const s = new Date(base.getFullYear(), base.getMonth() - 1, 1);
      const e = new Date(base.getFullYear(), base.getMonth(), 0);
      return { start: formatIsoDate(s), end: formatIsoDate(e) };
    }
    case "last30": {
      const s = new Date(base);
      s.setDate(s.getDate() - 29);
      return { start: formatIsoDate(s), end: formatIsoDate(base) };
    }
    case "thisYear": {
      const s = new Date(base.getFullYear(), 0, 1);
      return { start: formatIsoDate(s), end: formatIsoDate(base) };
    }
  }
}

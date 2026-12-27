"use client";
// 自然月收益与消费热力日历：按周一至周日 7 列排布，支持休市过滤、待公布隔离与悬浮自恢复。

import { type CSSProperties, useMemo, useRef, useState } from "react";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { pnlClass } from "@/components/investments/positions-table";
import { type ChartTooltipPayload, useChartTooltip } from "@/components/ui/chart-tooltip";
import {
  formatCompactPnl,
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";
import { useGsapStagger } from "@/lib/motion";

export interface CalendarDayEntry {
  date: string; // YYYY-MM-DD 日期字符串
  value: string; // 当日盈亏（daily_pnl）或当日支出（daily_expense）
  pct?: string | null;
  status?: string; // 结算状态：settled / pending_qdii / intraday / non_trading
}

interface MonthlyPnlCalendarProps {
  entries: CalendarDayEntry[];
  mode?: "investment" | "expense";
  selectedDate: string | null;
  onSelectDate: (date: string) => void;
  privacyHidden: boolean;
  initialMonth?: string;
  hideMonthSwitcher?: boolean;
}

const WEEKDAYS = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"];

// 以 UTC 构造月初与月末避免跨时区/夏令时偏移，按周一首列补齐前后空槽。
function buildMonthGrid(yearMonth: string): Array<string | null> {
  const [yrStr, moStr] = yearMonth.split("-");
  const yr = Number(yrStr);
  const mo = Number(moStr);
  if (!Number.isFinite(yr) || !Number.isFinite(mo)) return [];
  const firstDate = new Date(Date.UTC(yr, mo - 1, 1));
  const daysInMonth = new Date(Date.UTC(yr, mo, 0)).getUTCDate();
  const startOffset = (firstDate.getUTCDay() + 6) % 7;
  const cells: Array<string | null> = Array.from({ length: startOffset }, () => null);
  for (let d = 1; d <= daysInMonth; d++) {
    cells.push(`${yrStr}-${moStr.padStart(2, "0")}-${String(d).padStart(2, "0")}`);
  }
  while (cells.length % 7 !== 0) {
    cells.push(null);
  }
  return cells;
}

function shiftMonth(ym: string, delta: number): string {
  const [yrStr, moStr] = ym.split("-");
  let yr = Number(yrStr);
  let mo = Number(moStr) + delta;
  while (mo <= 0) {
    mo += 12;
    yr -= 1;
  }
  while (mo > 12) {
    mo -= 12;
    yr += 1;
  }
  return `${yr}-${String(mo).padStart(2, "0")}`;
}

export function MonthlyPnlCalendar({
  entries,
  mode = "investment",
  selectedDate,
  onSelectDate,
  privacyHidden,
  initialMonth,
  hideMonthSwitcher = false,
}: MonthlyPnlCalendarProps) {
  const gridRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip, isTooltipVisible } = useChartTooltip();
  const entryMap = useMemo(() => new Map(entries.map((e) => [e.date, e])), [entries]);

  const monthsAvailable = useMemo(() => {
    const s = new Set<string>();
    for (const e of entries) s.add(e.date.slice(0, 7));
    return Array.from(s).sort();
  }, [entries]);

  const latestMonth =
    initialMonth ??
    (monthsAvailable.length > 0
      ? monthsAvailable[monthsAvailable.length - 1]
      : new Date().toISOString().slice(0, 7));

  const [month, setMonth] = useState(latestMonth);
  const activeMonth = hideMonthSwitcher && initialMonth ? initialMonth : month;

  const cells = useMemo(() => buildMonthGrid(activeMonth), [activeMonth]);
  const monthEntries = useMemo(
    () => entries.filter((e) => e.date.startsWith(`${activeMonth}-`)),
    [entries, activeMonth],
  );

  useGsapStagger(gridRef, "[data-cal-cell]", [activeMonth], {
    y: 8,
    scale: 0.96,
    duration: 0.34,
    stagger: 0.012,
  });

  const maxAbs = useMemo(() => {
    const vals = monthEntries.map((e) => Math.abs(Number(e.value))).filter(Number.isFinite);
    return Math.max(...vals, 1);
  }, [monthEntries]);

  const monthStats = useMemo(() => {
    // 跳过 non_trading 休市日防止稀释月度胜率；投资口径仅 settled 零值日计入活跃交易日。
    let sum = 0;
    let wins = 0;
    let losses = 0;
    let activeDays = 0;
    for (const e of monthEntries) {
      if (e.status === "non_trading") continue;
      const v = Number(e.value);
      if (!Number.isFinite(v)) continue;
      if (mode === "expense") {
        sum += v;
        if (v > 0) activeDays += 1;
      } else {
        sum += v;
        if (v > 0) {
          wins += 1;
          activeDays += 1;
        } else if (v < 0) {
          losses += 1;
          activeDays += 1;
        } else if (e.status === "settled") {
          activeDays += 1;
        }
      }
    }
    const winRate = activeDays > 0 ? ((wins / activeDays) * 100).toFixed(1) : null;
    return { sumStr: sum.toFixed(2), wins, losses, activeDays, winRate };
  }, [monthEntries, mode]);

  const [yrDisp, moDisp] = activeMonth.split("-");

  function buildCellTooltip(dateStr: string, entry: CalendarDayEntry): ChartTooltipPayload {
    const isPending = entry.status === "pending_qdii";
    const isNonTrading = entry.status === "non_trading";
    const numVal = Number(entry.value);
    const subtitle =
      mode === "expense"
        ? "单日消费支出"
        : isPending
          ? "QDII 待公布"
          : isNonTrading
            ? "休市日"
            : entry.status === "intraday"
              ? "盘中估算"
              : "已结算交易日";
    return {
      title: dateStr,
      subtitle,
      rows: [
        {
          label: mode === "expense" ? "支出金额" : "当日盈亏",
          value:
            mode === "expense"
              ? formatMaskedMoney(entry.value, privacyHidden)
              : formatSignedMaskedMoney(entry.value, privacyHidden),
          color: mode === "expense" ? "var(--primary)" : numVal >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
          emphasis: true,
        },
        ...(entry.pct
          ? [{ label: "日收益率", value: `${Number(entry.pct) > 0 ? `+${entry.pct}` : entry.pct}%` }]
          : []),
      ],
      footer: "点击下钻查看当日明细",
    };
  }

  return (
    <div className="space-y-3">
      {/* 头部月度汇总与月份切换 */}
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex flex-wrap items-center gap-3 text-xs">
          <span className="text-[14px] font-bold text-foreground tabular-nums">
            {yrDisp} 年 {Number(moDisp)} 月
          </span>
          {mode === "investment" ? (
            <div className="flex flex-wrap items-center gap-2 text-xs text-muted-foreground tabular-nums">
              <span>
                月度净盈亏{" "}
                <strong className={pnlClass(monthStats.sumStr)}>
                  {formatSignedMaskedMoney(monthStats.sumStr, privacyHidden)}
                </strong>
              </span>
              <span>· 盈 {monthStats.wins} / 亏 {monthStats.losses}</span>
              {monthStats.winRate !== null ? <span>· 胜率 {monthStats.winRate}%</span> : null}
            </div>
          ) : (
            <div className="text-xs text-muted-foreground tabular-nums">
              消费合计{" "}
              <strong className="text-foreground">
                {formatMaskedMoney(monthStats.sumStr, privacyHidden)}
              </strong>{" "}
              · 有消费 {monthStats.activeDays} 天
            </div>
          )}
        </div>

        {!hideMonthSwitcher ? (
          <div className="flex items-center gap-1.5">
            <button
              type="button"
              onClick={() => setMonth((m) => shiftMonth(m, -1))}
              aria-label="上一月"
              className="ol-tool-btn h-8 px-2"
            >
              <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
              <span>上一月</span>
            </button>
            <button
              type="button"
              onClick={() => setMonth(latestMonth)}
              className="ol-tool-btn h-8 px-2.5"
            >
              最新月
            </button>
            <button
              type="button"
              onClick={() => setMonth((m) => shiftMonth(m, 1))}
              aria-label="下一月"
              className="ol-tool-btn h-8 px-2"
            >
              <span>下一月</span>
              <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
            </button>
          </div>
        ) : null}
      </div>

      {/* 周一至周日 7 列自然月日历 */}
      <div className="overflow-x-auto pb-1">
        <div className="min-w-[560px] space-y-2">
          <div className="grid grid-cols-7 gap-2">
            {WEEKDAYS.map((wd) => (
              <div
                key={wd}
                className="py-1 text-center text-[11px] font-semibold text-muted-foreground"
              >
                {wd}
              </div>
            ))}
          </div>

          <div ref={gridRef} className="grid grid-cols-7 gap-2" onMouseLeave={hideTooltip}>
            {cells.map((dateStr, idx) => {
              if (!dateStr) {
                return (
                  <div
                    key={`blank-${idx}`}
                    onMouseEnter={hideTooltip}
                    className="ol-nw-cell-blank min-h-[74px] rounded-[var(--radius-sm)]"
                  />
                );
              }

              const dayNum = Number(dateStr.slice(8, 10));
              const entry = entryMap.get(dateStr);
              if (!entry) {
                return (
                  <div
                    key={dateStr}
                    aria-disabled="true"
                    onMouseEnter={hideTooltip}
                    className="ol-nw-cell-empty flex min-h-[74px] cursor-default flex-col justify-between rounded-[var(--radius-sm)] p-2 text-left opacity-70"
                  >
                    <div className="text-[11px] font-semibold text-muted-foreground tabular-nums">
                      {dayNum}
                    </div>
                    <div className="text-[11px] text-muted-foreground/60">--</div>
                  </div>
                );
              }

              const isSelected = selectedDate === dateStr;
              const isPending = entry.status === "pending_qdii";
              const isNonTrading = entry.status === "non_trading";
              const numVal = Number(entry.value);
              const intensity = Math.min(1, Math.max(0.2, Math.abs(numVal) / maxAbs));

              const cellStyle: CSSProperties = {};
              if (!isNonTrading) {
                if (mode === "expense" && numVal > 0) {
                  cellStyle.backgroundColor = `color-mix(in srgb, var(--primary) ${Math.round(12 + intensity * 22)}%, var(--surface-hover))`;
                  if (!isSelected) cellStyle.borderColor = "color-mix(in srgb, var(--primary) 34%, var(--border-strong))";
                } else if (mode === "investment" && numVal !== 0) {
                  const toneVar = numVal > 0 ? "var(--pnl-up)" : "var(--pnl-down)";
                  cellStyle.backgroundColor = `color-mix(in srgb, ${toneVar} ${Math.round(12 + intensity * 20)}%, var(--surface-hover))`;
                  if (!isSelected && !isPending) cellStyle.borderColor = `color-mix(in srgb, ${toneVar} 32%, var(--border-strong))`;
                }
              }

              return (
                <button
                  key={dateStr}
                  data-cal-cell
                  type="button"
                  data-selected={isSelected ? "true" : "false"}
                  onClick={() => {
                    hideTooltip();
                    onSelectDate(dateStr);
                  }}
                  onMouseEnter={(e) => showTooltip(buildCellTooltip(dateStr, entry), e.clientX, e.clientY)}
                  // 悬浮自恢复：点击关闭或跨过空槽移回同格微移时，若悬浮卡不可见则立即重建。
                  onMouseMove={(e) => {
                    if (!isTooltipVisible()) {
                      showTooltip(buildCellTooltip(dateStr, entry), e.clientX, e.clientY);
                    } else {
                      moveTooltip(e.clientX, e.clientY);
                    }
                  }}
                  className={`ol-nw-cell flex min-h-[74px] cursor-pointer flex-col justify-between rounded-[var(--radius-sm)] p-2 text-left ${
                    isPending && !isSelected ? "border-dashed !border-warning" : ""
                  }`}
                  style={cellStyle}
                >
                  <div className="flex items-center justify-between gap-1 text-[11px] tabular-nums">
                    <span className={`font-semibold ${isSelected ? "text-primary" : "text-muted-foreground"}`}>
                      {dayNum}
                    </span>
                    {isPending ? (
                      <span className="font-semibold text-warning">待公布</span>
                    ) : entry.status === "intraday" ? (
                      <span className="font-semibold text-accent-ink">盘中</span>
                    ) : null}
                  </div>

                  {!isNonTrading ? (
                    <div>
                      <div
                        className={`text-[11.5px] font-bold leading-tight tabular-nums ${
                          mode === "expense"
                            ? isZeroAmount(entry.value)
                              ? "text-muted-foreground"
                              : "text-foreground"
                            : pnlClass(entry.value)
                        }`}
                      >
                        {mode === "expense"
                          ? isZeroAmount(entry.value)
                            ? "--"
                            : formatMaskedMoney(entry.value, privacyHidden)
                          : formatCompactPnl(entry.value, privacyHidden)}
                      </div>
                      {entry.pct ? (
                        <div className={`mt-0.5 text-[11px] tabular-nums ${pnlClass(entry.pct)}`}>
                          {Number(entry.pct) > 0 ? `+${entry.pct}%` : `${entry.pct}%`}
                        </div>
                      ) : null}
                    </div>
                  ) : (
                    <span className="text-[11px] text-muted-foreground/70">休市</span>
                  )}
                </button>
              );
            })}
          </div>
        </div>
      </div>

      {/* 图例说明 */}
      <div className="flex flex-wrap items-center gap-3 text-[11px] text-muted-foreground">
        {mode === "investment" ? (
          <>
            <span className="inline-flex items-center gap-1.5">
              <span className="h-2.5 w-2.5 rounded-full bg-pnl-up" aria-hidden="true" />
              <span>盈利（深浅按幅度）</span>
            </span>
            <span className="inline-flex items-center gap-1.5">
              <span className="h-2.5 w-2.5 rounded-full bg-pnl-down" aria-hidden="true" />
              <span>亏损（深浅按幅度）</span>
            </span>
            <span className="inline-flex items-center gap-1.5">
              <span
                className="h-2.5 w-2.5 rounded-[3px] border border-dashed border-warning"
                aria-hidden="true"
              />
              <span>QDII 待公布</span>
            </span>
          </>
        ) : (
          <span className="inline-flex items-center gap-1.5">
            <span className="h-2.5 w-2.5 rounded-full bg-primary/60" aria-hidden="true" />
            <span>点击有消费日期下钻当日明细</span>
          </span>
        )}
      </div>
    </div>
  );
}

"use client";
// 总资产自然月日历网格：主显当日总净资产与涨跌底色强度，底栏汇总当日盈亏、收入与支出。

import { type CSSProperties, useMemo, useRef } from "react";
import { pnlClass } from "@/components/investments/positions-table";
import { type ChartTooltipPayload, useChartTooltip } from "@/components/ui/chart-tooltip";
import { type TrendPointOut } from "@/lib/api/dashboard";
import {
  formatCompactPnl,
  formatMaskedMoney,
  formatSignedMaskedMoney,
  isZeroAmount,
} from "@/lib/format";
import { useGsapStagger } from "@/lib/motion";

const WEEKDAYS = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"];

export function shiftMonth(ym: string, delta: number): string {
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

export function formatCompactUnsigned(value: string, hidden: boolean): string {
  if (hidden) return "****";
  return formatCompactPnl(value, false).replace(/^[+-]/, "");
}

// 按 UTC 计算自然月 7 列网格（周一为首列），避免本地时区偏移引起日期错位。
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

interface NetWorthCalendarGridProps {
  month: string;
  monthPoints: TrendPointOut[];
  pointMap: Map<string, TrendPointOut>;
  selectedDate: string | null;
  onSelectDate: (date: string) => void;
  privacyHidden: boolean;
}

export function NetWorthCalendarGrid({
  month,
  monthPoints,
  pointMap,
  selectedDate,
  onSelectDate,
  privacyHidden,
}: NetWorthCalendarGridProps) {
  const gridRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip, isTooltipVisible } = useChartTooltip();

  const cells = useMemo(() => buildMonthGrid(month), [month]);

  useGsapStagger(gridRef, "[data-nw-cell]", [month], {
    y: 8,
    scale: 0.97,
    duration: 0.32,
    stagger: 0.01,
  });

  // 仅取含完整净资产且有较前日变动的采样日作为热力底色归一化基准。
  const maxAbsDelta = useMemo(() => {
    const vals = monthPoints
      .filter((p) => p.has_full_net_worth && p.net_worth_delta !== null && p.net_worth_delta !== undefined)
      .map((p) => Math.abs(Number(p.net_worth_delta)))
      .filter(Number.isFinite);
    return Math.max(...vals, 1);
  }, [monthPoints]);

  function buildTooltip(p: TrendPointOut): ChartTooltipPayload {
    const subtitle = !p.has_full_net_worth
      ? "早期导入（仅含投资收益）"
      : p.settlement_status === "pending_qdii"
        ? "QDII 净值待公布"
        : p.settlement_status === "intraday"
          ? "含盘中估算"
          : p.settlement_status === "non_trading"
            ? "休市日"
            : "已完整结算";

    const rows: ChartTooltipPayload["rows"] = [];
    if (p.has_full_net_worth) {
      rows.push({
        label: "总净资产",
        value: formatMaskedMoney(p.net_worth, privacyHidden),
        emphasis: true,
      });
      if (p.net_worth_delta !== null && p.net_worth_delta !== undefined) {
        const dNum = Number(p.net_worth_delta);
        rows.push({
          label: "较前日变动",
          value: formatSignedMaskedMoney(p.net_worth_delta, privacyHidden),
          color: dNum >= 0 ? "var(--pnl-up)" : "var(--pnl-down)",
        });
      }
      rows.push(
        {
          label: "现金及账户",
          value: formatMaskedMoney(p.cash_total, privacyHidden),
          color: "var(--chart-3)",
        },
        {
          label: "投资总资产",
          value: formatMaskedMoney(p.invest_total, privacyHidden),
          color: "var(--chart-2)",
        },
        {
          label: "负债合计",
          value: isZeroAmount(p.liability_total)
            ? "0.00"
            : `-${formatMaskedMoney(p.liability_total, privacyHidden)}`,
        },
      );
    }
    rows.push({
      label: "投资盈亏",
      value: isZeroAmount(p.daily_pnl)
        ? "0.00"
        : formatSignedMaskedMoney(p.daily_pnl, privacyHidden),
      color: isZeroAmount(p.daily_pnl)
        ? undefined
        : Number(p.daily_pnl) >= 0
          ? "var(--pnl-up)"
          : "var(--pnl-down)",
    });
    rows.push({
      label: "当日收入",
      value: isZeroAmount(p.daily_income)
        ? "0.00"
        : `+${formatMaskedMoney(p.daily_income, privacyHidden)}`,
      color: isZeroAmount(p.daily_income) ? undefined : "var(--income)",
    });
    rows.push({
      label: "当日支出",
      value: isZeroAmount(p.daily_expense)
        ? "0.00"
        : `-${formatMaskedMoney(p.daily_expense, privacyHidden)}`,
    });

    return {
      title: p.date,
      subtitle,
      rows,
      footer: "点击查看当日流水与持仓明细",
    };
  }

  return (
    <div className="space-y-3">
      <div className="grid grid-cols-7 gap-2 text-center text-[11px] font-medium text-muted-foreground">
        {WEEKDAYS.map((w) => (
          <div key={w} className="py-1">
            {w}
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
                className="ol-nw-cell-blank min-h-[92px] rounded-[var(--radius-sm)]"
              />
            );
          }

          const pt = pointMap.get(dateStr);
          const dayNum = Number(dateStr.slice(8, 10));

          if (!pt) {
            return (
              <div
                key={dateStr}
                aria-disabled="true"
                onMouseEnter={hideTooltip}
                className="ol-nw-cell-empty flex min-h-[92px] cursor-default flex-col justify-between rounded-[var(--radius-sm)] p-2 text-left opacity-70"
              >
                <div className="text-[11px] font-semibold text-muted-foreground tabular-nums">
                  {dayNum}
                </div>
                <div className="text-[11px] text-muted-foreground/60">--</div>
                <div className="h-[15px]" />
              </div>
            );
          }

          const isSelected = selectedDate === dateStr;
          const hasFull = Boolean(pt.has_full_net_worth);
          const deltaNum =
            hasFull && pt.net_worth_delta !== null && pt.net_worth_delta !== undefined
              ? Number(pt.net_worth_delta)
              : 0;
          const intensity =
            hasFull && deltaNum !== 0
              ? Math.min(1, Math.max(0.16, Math.abs(deltaNum) / maxAbsDelta))
              : 0;

          const cellStyle: CSSProperties = {};
          if (hasFull && deltaNum !== 0) {
            const toneVar = deltaNum > 0 ? "var(--pnl-up)" : "var(--pnl-down)";
            cellStyle.backgroundColor = `color-mix(in srgb, ${toneVar} ${Math.round(12 + intensity * 20)}%, var(--surface-hover))`;
            if (!isSelected) {
              cellStyle.borderColor = `color-mix(in srgb, ${toneVar} 32%, var(--border-strong))`;
            }
          }

          const hasPnl = !isZeroAmount(pt.daily_pnl);
          const hasInc = !isZeroAmount(pt.daily_income);
          const hasExp = !isZeroAmount(pt.daily_expense);

          // 早期仅含投资收益的日期隔离标记“仅投资”，待公布与盘中估算分别打标提示。
          const statusChip = !pt.has_full_net_worth
            ? { text: "仅投资", cls: "text-muted-foreground" }
            : pt.settlement_status === "pending_qdii"
              ? { text: "待公布", cls: "text-warning" }
              : pt.settlement_status === "intraday"
                ? { text: "盘中", cls: "text-accent-ink" }
                : null;

          return (
            <button
              key={dateStr}
              type="button"
              data-nw-cell=""
              data-selected={isSelected ? "true" : "false"}
              onClick={() => {
                hideTooltip();
                onSelectDate(dateStr);
              }}
              onMouseEnter={(e) => showTooltip(buildTooltip(pt), e.clientX, e.clientY)}
              // 悬浮自恢复：点击收起或自空槽滑回后微移鼠标时，重新唤起悬浮详情。
              onMouseMove={(e) => {
                if (!isTooltipVisible()) {
                  showTooltip(buildTooltip(pt), e.clientX, e.clientY);
                } else {
                  moveTooltip(e.clientX, e.clientY);
                }
              }}
              style={cellStyle}
              className="ol-nw-cell flex min-h-[92px] cursor-pointer flex-col justify-between rounded-[var(--radius-sm)] p-2 text-left"
            >
              <div className="flex items-center justify-between gap-1 text-[11px] tabular-nums">
                <span
                  className={`font-semibold ${
                    isSelected ? "text-primary" : "text-muted-foreground"
                  }`}
                >
                  {dayNum}
                </span>
                {statusChip ? (
                  <span className={`text-[11px] font-semibold ${statusChip.cls}`}>
                    {statusChip.text}
                  </span>
                ) : null}
              </div>

              <div className="my-0.5 tabular-nums">
                {hasFull ? (
                  <div className="truncate text-[13px] font-bold tracking-tight text-foreground">
                    {formatMaskedMoney(pt.net_worth, privacyHidden)}
                  </div>
                ) : (
                  <div className="truncate text-[12px] font-medium text-muted-foreground">
                    {hasPnl ? formatCompactPnl(pt.daily_pnl, privacyHidden) : "--"}
                  </div>
                )}
              </div>

              <div className="flex flex-wrap items-center gap-x-1.5 gap-y-0.5 text-[11px] leading-tight tabular-nums">
                {hasPnl ? (
                  <span className={`font-medium ${pnlClass(pt.daily_pnl)}`}>
                    盈{formatCompactPnl(pt.daily_pnl, privacyHidden)}
                  </span>
                ) : null}
                {hasInc ? (
                  <span className="font-medium text-income">
                    收+{formatCompactUnsigned(pt.daily_income ?? "0", privacyHidden)}
                  </span>
                ) : null}
                {hasExp ? (
                  <span className="font-medium text-muted-foreground">
                    支-{formatCompactUnsigned(pt.daily_expense, privacyHidden)}
                  </span>
                ) : null}
                {!hasPnl && !hasInc && !hasExp ? (
                  <span className="text-muted-foreground/60">无变动</span>
                ) : null}
              </div>
            </button>
          );
        })}
      </div>

      <div className="flex flex-wrap items-center gap-4 pt-1 text-[11px] text-muted-foreground">
        <span className="inline-flex items-center gap-1.5">
          <span
            className="h-2.5 w-2.5 rounded-full"
            style={{ backgroundColor: "var(--pnl-up)" }}
          />
          净资产增长（深浅按变动幅度）
        </span>
        <span className="inline-flex items-center gap-1.5">
          <span
            className="h-2.5 w-2.5 rounded-full"
            style={{ backgroundColor: "var(--pnl-down)" }}
          />
          净资产减少（深浅按变动幅度）
        </span>
        <span className="inline-flex items-center gap-1.5">
          <span
            className="h-2.5 w-2.5 rounded-full"
            style={{ backgroundColor: "var(--income)" }}
          />
          收：当日收入
        </span>
        <span className="inline-flex items-center gap-1.5">
          <span className="h-2.5 w-2.5 rounded-full bg-muted-foreground/60" />
          支：当日支出
        </span>
      </div>
    </div>
  );
}

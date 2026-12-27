"use client";
// 收支分类占比环形图（支持一级下钻二级分类）与支付账户/渠道支出分布条形图。

import { useEffect, useMemo, useRef, useState } from "react";
import { ArrowLeft, PieChart, Wallet } from "lucide-react";
import { CategoryIcon } from "@/components/ui/category-icon";
import { useChartTooltip } from "@/components/ui/chart-tooltip";
import { EmptyState } from "@/components/ui/empty-state";
import type { AccountExpenseItem, CategoryExpenseItem } from "@/lib/api/dashboard";
import { CHART_SERIES_COLORS } from "@/lib/chart-palette";
import { formatMaskedMoney } from "@/lib/format";
import { animateDonutSweep, animatePanelReveal, animateProgressBars } from "@/lib/motion";

const DONUT_COLORS = CHART_SERIES_COLORS;

interface CategoryExpenseDonutProps {
  categories: CategoryExpenseItem[];
  totalExpense: string;
  baseCurrency: string;
  privacyHidden: boolean;
}

export function CategoryExpenseDonut({
  categories,
  totalExpense,
  baseCurrency,
  privacyHidden,
}: CategoryExpenseDonutProps) {
  const [drillCatId, setDrillCatId] = useState<string | null>(null);
  const [hoveredKey, setHoveredKey] = useState<string | null>(null);
  const svgRef = useRef<SVGSVGElement | null>(null);
  const listRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  const drillParent = useMemo(
    () =>
      drillCatId
        ? categories.find((c) => (c.category_id ?? c.category_name) === drillCatId) ?? null
        : null,
    [categories, drillCatId],
  );

  const activeSlices = useMemo(() => {
    // 二级下钻态复用父级分类图标，避免子分类无独立图标时显示空白占位。
    if (drillParent && (drillParent.children?.length ?? 0) > 0) {
      return (drillParent.children ?? []).map((sub, idx) => ({
        key: sub.category_id ?? sub.category_name,
        label: sub.category_name,
        icon: drillParent.icon ?? null,
        amount: sub.amount,
        ratio: Number(sub.ratio),
        txCount: sub.tx_count,
        color: DONUT_COLORS[idx % DONUT_COLORS.length],
        canDrill: false,
      }));
    }
    return categories.map((c, idx) => ({
      key: c.category_id ?? c.category_name,
      label: c.category_name,
      icon: c.icon ?? null,
      amount: c.amount,
      ratio: Number(c.ratio),
      txCount: c.tx_count,
      color: DONUT_COLORS[idx % DONUT_COLORS.length],
      canDrill: (c.children?.length ?? 0) > 0,
    }));
  }, [categories, drillParent]);

  useEffect(() => {
    animateDonutSweep(svgRef.current, "[data-donut-arc]");
    animatePanelReveal(listRef.current);
  }, [drillCatId, categories]);

  if (categories.length === 0) {
    return (
      <div className="mt-4">
        <EmptyState icon={PieChart} title="该区间暂无分类支出记录" compact />
      </div>
    );
  }

  // 配合 SVG -rotate-90 让首段从 12 点钟起绘，通过累计 strokeDashoffset 顺序拼接各扇区。
  const radius = 52;
  const circumference = 2 * Math.PI * radius;
  let offset = 0;
  const segments = activeSlices.map((s) => {
    const clamped = Math.min(1, Math.max(0, s.ratio));
    const dash = clamped * circumference;
    const item = { ...s, dash, offset, pct: clamped * 100 };
    offset += dash;
    return item;
  });

  const hasDrillable = !drillParent && segments.some((s) => s.canDrill);

  return (
    <div className="space-y-3">
      <div className="flex items-center justify-between gap-2">
        <div>
          <div className="flex items-center gap-2">
            <h2 className="text-[15.5px] font-bold text-foreground">
              {drillParent ? `${drillParent.category_name} · 二级分类明细` : "分类支出占比"}
            </h2>
            {hasDrillable ? (
              <span className="ol-badge ol-badge-accent px-2 py-0 text-[11px]">可下钻</span>
            ) : null}
          </div>
          <p className="text-[11.5px] text-muted-foreground">
            {drillParent ? "查看大类下子分类消费结构" : "点击含子分类的扇区或列表可下钻"}
          </p>
        </div>
        {drillParent ? (
          <button
            type="button"
            onClick={() => setDrillCatId(null)}
            className="ol-tool-btn h-7 px-2.5 text-[11px]"
          >
            <ArrowLeft className="h-3 w-3" aria-hidden="true" />
            <span>返回一级分类</span>
          </button>
        ) : null}
      </div>

      <div className="flex flex-col items-center gap-5 sm:flex-row">
        <div className="relative h-36 w-36 shrink-0">
          <svg
            ref={svgRef}
            viewBox="0 0 132 132"
            className="h-full w-full -rotate-90"
            role="img"
            aria-label="分类支出环形图"
            onMouseLeave={() => {
              setHoveredKey(null);
              hideTooltip();
            }}
          >
            <circle cx="66" cy="66" r={radius} fill="none" stroke="var(--surface-subtle)" strokeWidth="13" />
            {segments.map((seg) => {
              const active = hoveredKey === seg.key;
              return (
                <circle
                  key={seg.key}
                  data-donut-arc
                  cx="66"
                  cy="66"
                  r={radius}
                  fill="none"
                  stroke={seg.color}
                  strokeWidth={active ? 16 : 13}
                  strokeDasharray={`${seg.dash} ${circumference - seg.dash}`}
                  strokeDashoffset={-seg.offset}
                  className={seg.canDrill ? "cursor-pointer transition-[stroke-width,opacity]" : "transition-[stroke-width,opacity]"}
                  style={{ opacity: hoveredKey && !active ? 0.35 : 1 }}
                  onClick={() => seg.canDrill && setDrillCatId(seg.key)}
                  onMouseEnter={(e) => {
                    setHoveredKey(seg.key);
                    showTooltip(
                      {
                        title: seg.label,
                        subtitle: `${seg.txCount} 笔交易`,
                        rows: [
                          {
                            label: "消费金额",
                            value: `${formatMaskedMoney(seg.amount, privacyHidden)} ${baseCurrency}`,
                            color: seg.color,
                            emphasis: true,
                          },
                          { label: "占比", value: `${seg.pct.toFixed(1)}%` },
                        ],
                        footer: seg.canDrill ? "点击下钻二级分类" : undefined,
                      },
                      e.clientX,
                      e.clientY,
                    );
                  }}
                  onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
                />
              );
            })}
          </svg>
          <div className="pointer-events-none absolute inset-0 flex flex-col items-center justify-center px-2 text-center">
            <span className="text-[11px] text-muted-foreground">
              {drillParent ? drillParent.category_name : "区间支出"}
            </span>
            <span className="mt-0.5 max-w-[96px] truncate text-[12px] font-bold text-foreground tabular-nums">
              {formatMaskedMoney(drillParent ? drillParent.amount : totalExpense, privacyHidden)}
            </span>
          </div>
        </div>

        <div ref={listRef} className="w-full min-w-0 flex-1 space-y-1.5" onMouseLeave={hideTooltip}>
          {segments.slice(0, 8).map((seg) => (
            <button
              key={seg.key}
              type="button"
              disabled={!seg.canDrill}
              onClick={() => seg.canDrill && setDrillCatId(seg.key)}
              onMouseEnter={(e) => {
                setHoveredKey(seg.key);
                showTooltip(
                  {
                    title: seg.label,
                    subtitle: `${seg.txCount} 笔交易`,
                    rows: [
                      {
                        label: "金额",
                        value: `${formatMaskedMoney(seg.amount, privacyHidden)} ${baseCurrency}`,
                        color: seg.color,
                        emphasis: true,
                      },
                      { label: "占比", value: `${seg.pct.toFixed(1)}%` },
                    ],
                    footer: seg.canDrill ? "点击下钻子分类" : undefined,
                  },
                  e.clientX,
                  e.clientY,
                );
              }}
              onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
              className={`flex w-full items-center justify-between gap-2 rounded-[var(--radius-sm)] px-2 py-1 text-left text-xs transition-colors ${
                hoveredKey === seg.key ? "bg-surface-subtle" : ""
              } ${seg.canDrill ? "cursor-pointer hover:bg-surface-subtle" : "cursor-default"}`}
            >
              <span className="inline-flex min-w-0 items-center gap-1.5">
                <span className="h-2 w-2 shrink-0 rounded-full" style={{ backgroundColor: seg.color }} />
                <CategoryIcon icon={seg.icon} className="h-3.5 w-3.5 shrink-0 text-muted-foreground" />
                <span className="truncate font-medium text-foreground">{seg.label}</span>
              </span>
              <span className="shrink-0 text-muted-foreground tabular-nums">
                {formatMaskedMoney(seg.amount, privacyHidden)} ({seg.pct.toFixed(1)}%)
              </span>
            </button>
          ))}
        </div>
      </div>
    </div>
  );
}

export function AccountExpenseBars({
  accounts,
  baseCurrency,
  privacyHidden,
}: {
  accounts: AccountExpenseItem[];
  baseCurrency: string;
  privacyHidden: boolean;
}) {
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const { showTooltip, moveTooltip, hideTooltip } = useChartTooltip();

  useEffect(() => {
    animateProgressBars(wrapRef.current, "[data-progress-fill]");
  }, [accounts]);

  return (
    <div ref={wrapRef} className="space-y-3" onMouseLeave={hideTooltip}>
      <div className="flex items-center justify-between gap-2">
        <div>
          <h2 className="text-[15.5px] font-bold text-foreground">支付账户 / 渠道分布</h2>
          <p className="text-[11.5px] text-muted-foreground">按实际付款账户统计资金流出占比</p>
        </div>
        <span className="ol-icon-badge h-7 w-7" aria-hidden="true">
          <Wallet className="h-3.5 w-3.5" />
        </span>
      </div>

      {accounts.length === 0 ? (
        <EmptyState icon={Wallet} title="该区间暂无支付账户流水" compact />
      ) : (
        <div className="space-y-2.5">
          {accounts.map((acc, idx) => {
            const pct = Math.min(100, Math.max(0, Number(acc.ratio) * 100));
            const col = DONUT_COLORS[idx % DONUT_COLORS.length];
            return (
              <div
                key={acc.account_id}
                className="rounded-[var(--radius-sm)] p-1.5 text-xs transition-colors hover:bg-surface-subtle/50"
                onMouseEnter={(e) =>
                  showTooltip(
                    {
                      title: acc.account_name,
                      subtitle: `${acc.account_type} · ${acc.tx_count} 笔`,
                      rows: [
                        {
                          label: "支出金额",
                          value: `${formatMaskedMoney(acc.amount, privacyHidden)} ${baseCurrency}`,
                          color: col,
                          emphasis: true,
                        },
                        { label: "渠道占比", value: `${pct.toFixed(1)}%` },
                      ],
                    },
                    e.clientX,
                    e.clientY,
                  )
                }
                onMouseMove={(e) => moveTooltip(e.clientX, e.clientY)}
              >
                <div className="flex items-center justify-between gap-2">
                  <span className="font-medium text-foreground">
                    {acc.account_name}{" "}
                    <span className="text-[11px] text-muted-foreground">({acc.tx_count} 笔)</span>
                  </span>
                  <span className="text-muted-foreground tabular-nums">
                    {formatMaskedMoney(acc.amount, privacyHidden)} ({pct.toFixed(1)}%)
                  </span>
                </div>
                <div className="mt-1.5 h-2 w-full overflow-hidden rounded-full bg-surface-subtle">
                  {/* 极小占比保留 2% 最小条宽，保证微额渠道仍具视觉可读性 */}
                  <div
                    data-progress-fill
                    className="h-full rounded-full"
                    style={{ width: `${Math.max(2, pct)}%`, backgroundColor: col }}
                  />
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}

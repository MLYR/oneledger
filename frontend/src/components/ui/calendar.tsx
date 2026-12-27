"use client";
// 通用日历组件（基于 react-day-picker）：统一封装中文星期、翻月按钮及连续区间胶囊带样式类名。

import * as React from "react";
import { ChevronDown, ChevronLeft, ChevronRight, ChevronUp } from "lucide-react";
import { DayPicker } from "react-day-picker";
import { zhCN } from "date-fns/locale";
import { cn } from "@/lib/utils";

export type CalendarProps = React.ComponentProps<typeof DayPicker>;

export function Calendar({
  className,
  classNames,
  showOutsideDays = true,
  locale = zhCN,
  ...props
}: CalendarProps) {
  return (
    <DayPicker
      showOutsideDays={showOutsideDays}
      locale={locale}
      className={cn("p-1 select-none", className)}
      classNames={{
        root: "w-fit",
        months: "relative flex flex-col gap-4 sm:flex-row",
        month: "flex w-full flex-col gap-2",
        month_caption: "pointer-events-none relative flex h-8 items-center justify-center px-9",
        caption_label: "text-[13px] font-semibold text-foreground tabular-nums",
        nav: "absolute inset-x-0 top-0 z-10 flex h-8 items-center justify-between px-0.5 pointer-events-none",
        button_previous:
          "pointer-events-auto inline-flex h-7 w-7 cursor-pointer items-center justify-center rounded-full border border-border-strong bg-surface text-secondary-foreground transition-colors hover:border-accent-border hover:bg-surface-hover hover:text-foreground disabled:opacity-35",
        button_next:
          "pointer-events-auto inline-flex h-7 w-7 cursor-pointer items-center justify-center rounded-full border border-border-strong bg-surface text-secondary-foreground transition-colors hover:border-accent-border hover:bg-surface-hover hover:text-foreground disabled:opacity-35",
        month_grid: "w-full border-collapse",
        weekdays: "grid grid-cols-7",
        weekday:
          "flex h-7 w-9 items-center justify-center text-[11px] font-medium text-muted-foreground",
        weeks: "mt-0.5 flex flex-col gap-1",
        week: "grid grid-cols-7",
        day: "ol-cal-day",
        day_button: "ol-cal-btn focus-visible:outline-none",
        selected: "ol-cal-selected",
        // 区间起点/中段/终点与今日态类名映射至 globals.css 的连续胶囊带视觉规则
        range_start: "ol-cal-range-start",
        range_middle: "ol-cal-range-middle",
        range_end: "ol-cal-range-end",
        today: "ol-cal-today",
        outside: "ol-cal-outside",
        disabled: "ol-cal-disabled",
        hidden: "invisible",
        ...classNames,
      }}
      components={{
        Chevron: ({ orientation, className: iconClass }) => {
          if (orientation === "left") {
            return <ChevronLeft className={cn("h-3.5 w-3.5", iconClass)} aria-hidden="true" />;
          }
          if (orientation === "right") {
            return <ChevronRight className={cn("h-3.5 w-3.5", iconClass)} aria-hidden="true" />;
          }
          if (orientation === "up") {
            return <ChevronUp className={cn("h-3.5 w-3.5", iconClass)} aria-hidden="true" />;
          }
          return <ChevronDown className={cn("h-3.5 w-3.5", iconClass)} aria-hidden="true" />;
        },
      }}
      {...props}
    />
  );
}

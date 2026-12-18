"use client";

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
      className={cn("p-1.5 select-none", className)}
      classNames={{
        root: "w-fit",
        months: "relative flex flex-col gap-4 sm:flex-row",
        month: "flex w-full flex-col gap-2.5",
        month_caption: "relative flex h-8 items-center justify-center px-8",
        caption_label: "text-xs font-semibold text-foreground",
        nav: "absolute inset-x-0 top-0 flex h-8 items-center justify-between px-0.5 pointer-events-none",
        button_previous:
          "pointer-events-auto inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] border border-border bg-surface text-secondary-foreground transition-colors hover:border-accent-border hover:bg-surface-hover hover:text-foreground disabled:opacity-40",
        button_next:
          "pointer-events-auto inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] border border-border bg-surface text-secondary-foreground transition-colors hover:border-accent-border hover:bg-surface-hover hover:text-foreground disabled:opacity-40",
        month_grid: "w-full border-collapse",
        weekdays: "grid grid-cols-7",
        weekday:
          "flex h-7 w-8 items-center justify-center text-[11px] font-medium text-muted-foreground",
        weeks: "mt-1 flex flex-col gap-1",
        week: "grid grid-cols-7",
        day: "relative flex h-8 w-8 items-center justify-center p-0 text-center text-xs [&[data-range-middle=true]]:bg-accent-soft [&[data-range-start=true]]:rounded-l-[var(--radius-sm)] [&[data-range-start=true]]:bg-accent-soft [&[data-range-end=true]]:rounded-r-[var(--radius-sm)] [&[data-range-end=true]]:bg-accent-soft",
        day_button:
          "inline-flex h-8 w-8 cursor-pointer items-center justify-center rounded-[var(--radius-sm)] text-xs font-normal text-foreground tabular-nums transition-colors hover:bg-surface-hover focus-visible:outline-none [[data-selected=true]_&]:bg-primary [[data-selected=true]_&]:font-semibold [[data-selected=true]_&]:text-primary-foreground [[data-selected=true]_&]:hover:bg-primary [[data-range-middle=true]_&]:bg-transparent [[data-range-middle=true]_&]:text-accent-ink [[data-range-middle=true]_&]:hover:bg-accent-soft [[data-today=true]_&]:border [[data-today=true]_&]:border-accent-border [[data-outside=true]_&]:text-muted-foreground/50 [[data-disabled=true]_&]:pointer-events-none [[data-disabled=true]_&]:opacity-35",
        selected: "data-selected",
        range_start: "data-range-start",
        range_middle: "data-range-middle",
        range_end: "data-range-end",
        today: "data-today",
        outside: "data-outside",
        disabled: "data-disabled",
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

"use client";
// 月份选择器（MonthPicker）与日期时间选择器（DateTimePicker）：统一复用 Radix Popover 与 UiSelect。

import { useMemo, useState } from "react";
import { CalendarDays, ChevronLeft, ChevronRight, Clock } from "lucide-react";
import { Calendar } from "@/components/ui/calendar";
import { formatIsoDate, parseIsoDate } from "@/components/ui/date-picker-presets";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { UiSelect } from "@/components/ui/ui-select";
import { cn } from "@/lib/utils";

interface MonthPickerProps {
  value: string; // YYYY-MM
  onChange: (month: string) => void;
  ariaLabel?: string;
  className?: string;
}

export function MonthPicker({
  value,
  onChange,
  ariaLabel = "选择月份",
  className,
}: MonthPickerProps) {
  const [open, setOpen] = useState(false);
  const currentYear = new Date().getFullYear();
  const currentMonth = new Date().getMonth() + 1;

  const parsedYear = Number(value.slice(0, 4)) || currentYear;
  const parsedMonth = Number(value.slice(5, 7)) || currentMonth;
  const [panelYear, setPanelYear] = useState(parsedYear);

  return (
    <Popover
      open={open}
      onOpenChange={(next) => {
        if (next) setPanelYear(parsedYear);
        setOpen(next);
      }}
    >
      <PopoverTrigger asChild>
        <button
          type="button"
          aria-label={ariaLabel}
          className={cn(
            "ol-input flex h-9 items-center gap-2 px-3 font-mono text-xs tabular-nums",
            className,
          )}
        >
          <CalendarDays className="h-3.5 w-3.5 shrink-0 text-muted-foreground" aria-hidden="true" />
          <span>{value || `${currentYear}-${String(currentMonth).padStart(2, "0")}`}</span>
        </button>
      </PopoverTrigger>
      <PopoverContent align="start" className="w-[244px] p-3">
        <div className="flex items-center justify-between pb-2.5">
          <button
            type="button"
            aria-label="上一年"
            onClick={() => setPanelYear((y) => y - 1)}
            className="inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] border border-border bg-surface text-secondary-foreground hover:border-accent-border hover:text-foreground"
          >
            <ChevronLeft className="h-3.5 w-3.5" aria-hidden="true" />
          </button>
          <span className="font-mono text-xs font-bold text-foreground tabular-nums">
            {panelYear} 年
          </span>
          <button
            type="button"
            aria-label="下一年"
            onClick={() => setPanelYear((y) => y + 1)}
            className="inline-flex h-7 w-7 items-center justify-center rounded-[var(--radius-sm)] border border-border bg-surface text-secondary-foreground hover:border-accent-border hover:text-foreground"
          >
            <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
          </button>
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {Array.from({ length: 12 }, (_, idx) => idx + 1).map((m) => {
            const active = panelYear === parsedYear && m === parsedMonth;
            const isNow = panelYear === currentYear && m === currentMonth;
            const nextStr = `${panelYear}-${String(m).padStart(2, "0")}`;
            return (
              <button
                key={m}
                type="button"
                onClick={() => {
                  onChange(nextStr);
                  setOpen(false);
                }}
                className={cn(
                  "rounded-[var(--radius-sm)] py-1.5 text-xs font-medium tabular-nums transition-colors",
                  active
                    ? "bg-primary font-semibold text-primary-foreground"
                    : isNow
                      ? "border border-accent-border bg-accent-soft text-accent-ink"
                      : "bg-surface-subtle text-foreground hover:bg-surface-hover",
                )}
              >
                {m}月
              </button>
            );
          })}
        </div>
        <div className="mt-2.5 flex justify-end border-t border-border pt-2">
          <button
            type="button"
            onClick={() => {
              onChange(`${currentYear}-${String(currentMonth).padStart(2, "0")}`);
              setOpen(false);
            }}
            className="text-[11px] font-semibold text-accent-ink hover:underline"
          >
            回到本月
          </button>
        </div>
      </PopoverContent>
    </Popover>
  );
}

interface DateTimePickerProps {
  value: string; // YYYY-MM-DDTHH:mm
  onChange: (value: string) => void;
  ariaLabel?: string;
  className?: string;
  compact?: boolean;
  align?: "start" | "center" | "end";
}

const HOUR_OPTIONS = Array.from({ length: 24 }, (_, i) => {
  const s = String(i).padStart(2, "0");
  return { value: s, label: `${s} 时` };
});

const MINUTE_OPTIONS = Array.from({ length: 60 }, (_, i) => {
  const s = String(i).padStart(2, "0");
  return { value: s, label: `${s} 分` };
});

export function DateTimePicker({
  value,
  onChange,
  ariaLabel = "选择日期与时间",
  className,
  compact = false,
  align = "start",
}: DateTimePickerProps) {
  const [open, setOpen] = useState(false);

  const datePart = value ? value.slice(0, 10) : formatIsoDate(new Date());
  const timePart = value && value.includes("T") ? value.slice(11, 16) : "12:00";
  const [hour = "12", minute = "00"] = timePart.split(":");
  const selectedDate = useMemo(() => parseIsoDate(datePart), [datePart]);

  function updateParts(nextDate: string, nextHour: string, nextMinute: string) {
    onChange(`${nextDate}T${nextHour}:${nextMinute}`);
  }

  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        {compact ? (
          <button
            type="button"
            aria-label={ariaLabel}
            className={cn(
              "ol-tool-btn h-[34px] px-3 font-mono text-xs tabular-nums",
              className,
            )}
          >
            <CalendarDays className="h-3.5 w-3.5 shrink-0 text-muted-foreground" aria-hidden="true" />
            <span>{value ? value.replace("T", " ") : "选择时间"}</span>
          </button>
        ) : (
          <button
            type="button"
            aria-label={ariaLabel}
            className={cn(
              "ol-input flex h-9 w-full items-center justify-between gap-2 px-3 text-left text-xs tabular-nums",
              className,
            )}
          >
            <span className="inline-flex items-center gap-1.5 font-mono">
              <CalendarDays className="h-3.5 w-3.5 shrink-0 text-muted-foreground" aria-hidden="true" />
              <span>{value ? value.replace("T", " ") : "选择时间"}</span>
            </span>
            <Clock className="h-3.5 w-3.5 shrink-0 text-muted-foreground" aria-hidden="true" />
          </button>
        )}
      </PopoverTrigger>
      <PopoverContent align={align} className="w-auto p-2.5">
        <Calendar
          mode="single"
          selected={selectedDate}
          defaultMonth={selectedDate}
          onSelect={(day) => {
            if (!day) return;
            updateParts(formatIsoDate(day), hour, minute);
          }}
        />
        <div className="mt-2 flex items-center justify-between gap-2 border-t border-border pt-2.5">
          <div className="flex items-center gap-1.5">
            <UiSelect
              value={hour}
              onValueChange={(h) => updateParts(datePart, h, minute)}
              options={HOUR_OPTIONS}
              ariaLabel="选择小时"
              size="sm"
              className="w-[88px]"
              triggerClassName="px-2.5 gap-1 tabular-nums"
            />
            <span className="text-xs text-muted-foreground">:</span>
            <UiSelect
              value={minute}
              onValueChange={(m) => updateParts(datePart, hour, m)}
              options={MINUTE_OPTIONS}
              ariaLabel="选择分钟"
              size="sm"
              className="w-[88px]"
              triggerClassName="px-2.5 gap-1 tabular-nums"
            />
          </div>
          <button
            type="button"
            onClick={() => {
              const now = new Date();
              updateParts(
                formatIsoDate(now),
                String(now.getHours()).padStart(2, "0"),
                String(now.getMinutes()).padStart(2, "0"),
              );
              setOpen(false);
            }}
            className="shrink-0 text-[11px] font-semibold text-accent-ink hover:underline"
          >
            此刻
          </button>
        </div>
      </PopoverContent>
    </Popover>
  );
}

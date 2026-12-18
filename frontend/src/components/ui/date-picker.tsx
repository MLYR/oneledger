"use client";

import { useMemo, useState } from "react";
import type { DateRange } from "react-day-picker";
import { CalendarDays, X } from "lucide-react";
import { Calendar } from "@/components/ui/calendar";
import {
  DATE_RANGE_PRESETS,
  type IsoDateRange,
  formatIsoDate,
  getPresetRange,
  parseIsoDate,
} from "@/components/ui/date-picker-presets";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { cn } from "@/lib/utils";

export {
  DATE_RANGE_PRESETS,
  type DateRangePresetId,
  type IsoDateRange,
  formatIsoDate,
  getPresetRange,
  parseIsoDate,
} from "@/components/ui/date-picker-presets";
export { DateTimePicker, MonthPicker } from "@/components/ui/month-datetime-picker";

interface DatePickerProps {
  value: string;
  onChange: (isoDate: string) => void;
  placeholder?: string;
  ariaLabel?: string;
  disabled?: boolean;
  allowClear?: boolean;
  className?: string;
  triggerClassName?: string;
}

export function DatePicker({
  value,
  onChange,
  placeholder = "选择日期",
  ariaLabel = "选择日期",
  disabled = false,
  allowClear = false,
  className,
  triggerClassName,
}: DatePickerProps) {
  const [open, setOpen] = useState(false);
  const selectedDate = useMemo(() => parseIsoDate(value), [value]);

  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        <button
          type="button"
          disabled={disabled}
          aria-label={ariaLabel}
          className={cn(
            "ol-input flex h-9 items-center justify-between gap-2 px-3 text-left text-xs tabular-nums",
            !value && "text-muted-foreground",
            triggerClassName ?? className,
          )}
        >
          <span className="inline-flex items-center gap-1.5 truncate">
            <CalendarDays className="h-3.5 w-3.5 shrink-0 text-muted-foreground" aria-hidden="true" />
            <span className="font-mono">{value || placeholder}</span>
          </span>
          {allowClear && value ? (
            <span
              role="button"
              tabIndex={-1}
              aria-label="清空日期"
              onClick={(e) => {
                e.stopPropagation();
                onChange("");
              }}
              className="rounded p-0.5 text-muted-foreground hover:bg-surface-hover hover:text-foreground"
            >
              <X className="h-3 w-3" aria-hidden="true" />
            </span>
          ) : null}
        </button>
      </PopoverTrigger>
      <PopoverContent align="start" className="w-auto p-2">
        <Calendar
          mode="single"
          selected={selectedDate}
          defaultMonth={selectedDate}
          onSelect={(day) => {
            if (!day) return;
            onChange(formatIsoDate(day));
            setOpen(false);
          }}
        />
      </PopoverContent>
    </Popover>
  );
}

interface DateRangePickerProps {
  startDate: string;
  endDate: string;
  onChange: (range: IsoDateRange) => void;
  placeholder?: string;
  ariaLabel?: string;
  allowClear?: boolean;
  className?: string;
}

export function DateRangePicker({
  startDate,
  endDate,
  onChange,
  placeholder = "选择日期区间",
  ariaLabel = "选择日期区间",
  allowClear = false,
  className,
}: DateRangePickerProps) {
  const [open, setOpen] = useState(false);

  const rangeValue = useMemo<DateRange | undefined>(() => {
    const from = parseIsoDate(startDate);
    const to = parseIsoDate(endDate);
    if (!from && !to) return undefined;
    return { from, to: to ?? from };
  }, [startDate, endDate]);

  const label =
    startDate && endDate
      ? startDate === endDate
        ? startDate
        : `${startDate} ~ ${endDate}`
      : startDate
        ? `${startDate} ~`
        : placeholder;

  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        <button
          type="button"
          aria-label={ariaLabel}
          className={cn(
            "ol-input flex h-9 items-center justify-between gap-2 px-3 text-left text-xs tabular-nums",
            !startDate && !endDate && "text-muted-foreground",
            className,
          )}
        >
          <span className="inline-flex items-center gap-1.5 truncate">
            <CalendarDays className="h-3.5 w-3.5 shrink-0 text-muted-foreground" aria-hidden="true" />
            <span className="font-mono">{label}</span>
          </span>
          {allowClear && (startDate || endDate) ? (
            <span
              role="button"
              tabIndex={-1}
              aria-label="清空区间"
              onClick={(e) => {
                e.stopPropagation();
                onChange({ start: "", end: "" });
              }}
              className="rounded p-0.5 text-muted-foreground hover:bg-surface-hover hover:text-foreground"
            >
              <X className="h-3 w-3" aria-hidden="true" />
            </span>
          ) : null}
        </button>
      </PopoverTrigger>
      <PopoverContent align="start" className="w-auto p-2.5">
        <div className="flex flex-col gap-3 sm:flex-row">
          <div className="flex flex-wrap gap-1 sm:w-24 sm:flex-col sm:border-r sm:border-border sm:pr-2.5">
            {DATE_RANGE_PRESETS.map((preset) => (
              <button
                key={preset.id}
                type="button"
                onClick={() => {
                  onChange(getPresetRange(preset.id));
                  setOpen(false);
                }}
                className="rounded-[var(--radius-sm)] px-2.5 py-1.5 text-left text-xs text-secondary-foreground transition-colors hover:bg-accent-soft hover:text-accent-ink"
              >
                {preset.label}
              </button>
            ))}
          </div>
          <Calendar
            mode="range"
            selected={rangeValue}
            defaultMonth={rangeValue?.from}
            onSelect={(next) => {
              if (!next?.from) {
                onChange({ start: "", end: "" });
                return;
              }
              const s = formatIsoDate(next.from);
              const e = next.to ? formatIsoDate(next.to) : s;
              onChange({ start: s, end: e });
            }}
          />
        </div>
      </PopoverContent>
    </Popover>
  );
}

"use client";
// 单日与日期区间选择器：支持预设快捷区间、两击（2-click）起止草稿流与悬停连续胶囊带预览。

import { useMemo, useState } from "react";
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

function startOfDayTime(d: Date): number {
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
}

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
  const [displayMonth, setDisplayMonth] = useState<Date>(() => selectedDate ?? new Date());

  return (
    <Popover
      open={open}
      onOpenChange={(next) => {
        if (next) setDisplayMonth(selectedDate ?? new Date());
        setOpen(next);
      }}
    >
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
      <PopoverContent align="start" className="w-auto p-2.5">
        <Calendar
          mode="single"
          selected={selectedDate}
          month={displayMonth}
          onMonthChange={setDisplayMonth}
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
  const propFrom = useMemo(() => parseIsoDate(startDate), [startDate]);
  const propTo = useMemo(() => parseIsoDate(endDate), [endDate]);

  const [draftFrom, setDraftFrom] = useState<Date | undefined>(propFrom);
  const [draftTo, setDraftTo] = useState<Date | undefined>(propTo);
  const [hoverDay, setHoverDay] = useState<Date | undefined>(undefined);
  const [displayMonth, setDisplayMonth] = useState<Date>(() => propFrom ?? new Date());

  const activePresetId = useMemo(() => {
    if (!startDate || !endDate) return null;
    for (const preset of DATE_RANGE_PRESETS) {
      const r = getPresetRange(preset.id);
      if (r.start === startDate && r.end === endDate) return preset.id;
    }
    return null;
  }, [startDate, endDate]);

  const rangeModifiers = useMemo(() => {
    const mods: Record<string, (day: Date) => boolean> = {};
    const tFrom = draftFrom ? startOfDayTime(draftFrom) : null;
    const tTo = draftTo ? startOfDayTime(draftTo) : null;
    const tHover = hoverDay ? startOfDayTime(hoverDay) : null;

    if (tFrom !== null && tTo !== null) {
      const minT = Math.min(tFrom, tTo);
      const maxT = Math.max(tFrom, tTo);
      mods.rangeStart = (d) => startOfDayTime(d) === minT;
      mods.rangeEnd = (d) => startOfDayTime(d) === maxT;
      mods.rangeMiddle = (d) => {
        const t = startOfDayTime(d);
        return t > minT && t < maxT;
      };
    } else if (tFrom !== null) {
      mods.rangeStart = (d) => startOfDayTime(d) === tFrom;
      if (tHover !== null && tHover !== tFrom) {
        const minT = Math.min(tFrom, tHover);
        const maxT = Math.max(tFrom, tHover);
        mods.rangeStart = (d) => startOfDayTime(d) === minT;
        mods.rangeEnd = (d) => startOfDayTime(d) === maxT;
        mods.preview = (d) => {
          const t = startOfDayTime(d);
          return t > minT && t < maxT;
        };
      }
    }
    return mods;
  }, [draftFrom, draftTo, hoverDay]);

  const label =
    startDate && endDate
      ? startDate === endDate
        ? startDate
        : `${startDate} ~ ${endDate}`
      : startDate
        ? `${startDate} ~`
        : placeholder;

  const draftHint =
    draftFrom && draftTo
      ? `${formatIsoDate(draftFrom)} ~ ${formatIsoDate(draftTo)}`
      : draftFrom
        ? `起点 ${formatIsoDate(draftFrom)} · 请点结束日`
        : "点击选择开始日期";

  // 两击草稿流：先点起点再悬停预览终点，第二次点击自动按先后排序并提交区间
  function handleDayClick(day: Date) {
    if (draftFrom && !draftTo) {
      const [sDate, eDate] =
        startOfDayTime(day) < startOfDayTime(draftFrom) ? [day, draftFrom] : [draftFrom, day];
      const s = formatIsoDate(sDate);
      const e = formatIsoDate(eDate);
      setDraftFrom(sDate);
      setDraftTo(eDate);
      setHoverDay(undefined);
      onChange({ start: s, end: e });
      setOpen(false);
    } else {
      setDraftFrom(day);
      setDraftTo(undefined);
      setHoverDay(undefined);
    }
  }

  return (
    <Popover
      open={open}
      onOpenChange={(next) => {
        if (next) {
          setDraftFrom(propFrom);
          setDraftTo(propTo);
          setHoverDay(undefined);
          setDisplayMonth(propFrom ?? new Date());
        } else {
          setHoverDay(undefined);
        }
        setOpen(next);
      }}
    >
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
      <PopoverContent align="start" className="w-auto p-3">
        <div className="flex flex-col gap-3 sm:flex-row">
          <div className="flex flex-wrap gap-1 sm:w-[88px] sm:flex-col sm:border-r sm:border-border sm:pr-2.5">
            {DATE_RANGE_PRESETS.map((preset) => {
              const isPresetActive = activePresetId === preset.id;
              return (
                <button
                  key={preset.id}
                  type="button"
                  onClick={() => {
                    onChange(getPresetRange(preset.id));
                    setOpen(false);
                  }}
                  className={cn(
                    "cursor-pointer rounded-[var(--radius-sm)] px-2.5 py-1.5 text-left text-xs transition-colors",
                    isPresetActive
                      ? "bg-accent-soft font-semibold text-accent-ink"
                      : "text-secondary-foreground hover:bg-surface-hover hover:text-foreground",
                  )}
                >
                  {preset.label}
                </button>
              );
            })}
          </div>

          <div className="flex flex-col justify-between gap-2" onMouseLeave={() => setHoverDay(undefined)}>
            <Calendar
              month={displayMonth}
              onMonthChange={setDisplayMonth}
              onDayClick={handleDayClick}
              onDayMouseEnter={(day) => {
                if (draftFrom && !draftTo) setHoverDay(day);
              }}
              modifiers={rangeModifiers}
              modifiersClassNames={{
                rangeStart: "ol-cal-range-start",
                rangeMiddle: "ol-cal-range-middle",
                rangeEnd: "ol-cal-range-end",
                preview: "ol-cal-preview",
              }}
            />

            <div className="flex items-center justify-between gap-2 border-t border-border pt-2 text-[11px]">
              <span className="font-mono text-muted-foreground tabular-nums">{draftHint}</span>
              <div className="flex items-center gap-1.5">
                {allowClear && (draftFrom || draftTo) ? (
                  <button
                    type="button"
                    onClick={() => {
                      onChange({ start: "", end: "" });
                      setOpen(false);
                    }}
                    className="cursor-pointer rounded px-2 py-1 text-muted-foreground hover:bg-surface-hover hover:text-foreground"
                  >
                    清空
                  </button>
                ) : null}
                {draftFrom && !draftTo ? (
                  <button
                    type="button"
                    onClick={() => {
                      const s = formatIsoDate(draftFrom);
                      onChange({ start: s, end: s });
                      setOpen(false);
                    }}
                    className="ol-tool-btn-primary h-6 px-2.5 text-[11px]"
                  >
                    仅选当日
                  </button>
                ) : null}
              </div>
            </div>
          </div>
        </div>
      </PopoverContent>
    </Popover>
  );
}
